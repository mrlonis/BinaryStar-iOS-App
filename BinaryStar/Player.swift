//
//  Player.swift
//  BinaryStar
//

import AVFAudio
import Observation
import OSLog
import UIKit

/// Playback state for the interface, and the app's response to audio events.
@Observable
final class Player {
    var settings: Settings {
        didSet {
            guard settings != oldValue else { return }
            controls.apply(settings)
            if settings.timerMinutes != oldValue.timerMinutes {
                restartTimer()
            }
            settings.save(to: defaults)
            refreshProgress()
            updateNowPlayingSoon()
        }
    }

    /// What the person asked for. The sound follows it with a short fade.
    private(set) var isPlaying = false
    private(set) var hints: [OutputHint] = []
    /// Whether to say that audio couldn't start.
    var isShowingAudioAlert = false
    /// Whether to explain that Apple Health doesn't allow saving.
    var isShowingHealthAlert = false

    /// Rounded up, so the display reaches zero exactly at the end. Nil when the timer is off.
    private(set) var secondsRemaining: Int?
    /// The tones being heard. They differ from the settings only during an ease-in
    /// and near a Wake ending.
    private(set) var liveTones: TonePair
    /// The same for the extra pairs that are on.
    private(set) var liveExtraTones: [TonePair]

    /// The first pair's beat, which the waves show.
    var beat: Beat { Beat(liveTones) }
    /// Every pair's beat.
    var beats: Beats { Beats([beat] + liveExtraTones.map(Beat.init)) }

    /// Whether a countdown is under way, including while it's paused.
    var isTimerRunning: Bool {
        guard let secondsRemaining else { return false }
        return isPlaying || Double(secondsRemaining) < settings.sessionLength
    }

    @ObservationIgnored let controls: ToneControls
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let engine: AudioEngineHost
    @ObservationIgnored private var events: AudioSessionEvents?
    @ObservationIgnored private var nowPlaying: NowPlaying?
    /// Nil on a device without Apple Health.
    @ObservationIgnored private let health: (any MindfulMinutesStore)?
    @ObservationIgnored private let now: () -> Date
    /// When the current stretch of listening began. Nil unless playing.
    @ObservationIgnored private var listeningStart: Date?
    /// How far `liveTones` have moved away from the settings.
    @ObservationIgnored private var beatAmounts = (wake: 0.0, easeIn: 0.0)
    @ObservationIgnored private var isOnLockScreen = false
    @ObservationIgnored private var resumesAfterInterruption = false
    /// The latest stop without a fade. A new start waits for it, or a late stop
    /// would silence the new sound.
    @ObservationIgnored private var engineStop: Task<Void, Never>?
    @ObservationIgnored private var progressTask: Task<Void, Never>?
    @ObservationIgnored private var nowPlayingTask: Task<Void, Never>?

    init(
        defaults: UserDefaults = .standard,
        health: (any MindfulMinutesStore)? = HealthStore(),
        now: @escaping () -> Date = { .now }
    ) {
        let settings = Settings(from: defaults)
        let controls = ToneControls(settings)
        self.defaults = defaults
        self.health = health
        self.now = now
        self.settings = settings
        self.controls = controls
        liveTones = settings.tones
        liveExtraTones = settings.extraTones
        engine = AudioEngineHost(controls: controls)
        events = AudioSessionEvents { [weak self] event in
            // Silence the output right here on the notification's own thread.
            // Waiting for the main actor could let the phone speaker sound.
            if event == .outputChanged(mustPause: true) { controls.send(.cut) }
            Task { @MainActor in self?.handle(event) }
        }
        nowPlaying = NowPlaying(
            play: { [weak self] in self?.play() },
            pause: { [weak self] in self?.pause() },
            toggle: { [weak self] in self?.togglePlayback() }
        )
        refreshProgress()
        refreshHints()
    }

    // MARK: - Playback

    func togglePlayback() {
        if isPlaying { pause() } else { play() }
    }

    func play() {
        guard !isPlaying else { return }
        start(automatic: false)
    }

    func pause() {
        resumesAfterInterruption = false
        guard isPlaying else { return }
        let command = beginFadeOut()
        Task { await completeFadeOut(command, endsSession: false) }
    }

    func resetTimer() {
        restartTimer()
        refreshProgress()
        updateNowPlaying()
    }

    private func beginFadeOut() -> ToneControls.Command {
        isPlaying = false
        endListening()
        let command = controls.send(.stop)
        progressTask?.cancel()
        updateNowPlaying()
        return command
    }

    /// Returns once the sound is off, or playing again.
    private func completeFadeOut(_ command: ToneControls.Command, endsSession: Bool) async {
        await engine.stopAfterFade()
        // Unless play was pressed since. Losing headphones cuts the fade short.
        let isStillPaused = controls.command == command || controls.command.action == .cut
        // After the end bell, there's nothing to go back to.
        if isStillPaused, endsSession || isTimeUp {
            await finishSession().value
        } else {
            refreshProgress()
        }
    }

    private func start(automatic: Bool) {
        let command = beginPlaying()
        Task {
            do {
                try await startEngine(for: command, automatic: automatic)
            } catch {
                isShowingAudioAlert = true
            }
        }
    }

    /// - Parameter prepare: Changes to make first, such as to the settings.
    private func beginPlaying(after prepare: () -> Void = {}) -> ToneControls.Command {
        resumesAfterInterruption = false
        // Read first, because the changes can restart the timer.
        let isFadingOut = isFadingOut
        let heardAmounts = controls.beatAmounts ?? beatAmounts
        prepare()
        if !isPlaying {
            // Playing again before a fade-out is over carries on with what's still
            // being heard. Otherwise an ease-in begins at 12 Hz, and the screen
            // goes there right away.
            // The end bell was paused and has just gone silent, so this is a new session.
            if isTimeUp, !isFadingOut { restartTimer() }
            beatAmounts = isFadingOut ? heardAmounts : startingAmounts
            listeningStart = now()
        }
        isPlaying = true
        let command = controls.send(.play)
        refreshProgress()
        followProgress()
        isOnLockScreen = true
        updateNowPlaying()
        return command
    }

    /// Returns once the engine is running. Throws if it can't, unless the command
    /// has changed since, such as to a pause.
    private func startEngine(for command: ToneControls.Command, automatic: Bool) async throws {
        defer { refreshHints() }
        await engineStop?.value
        do {
            let result = try await engine.start(automatic: automatic)
            isShowingAudioAlert = false
            if result == .headphonesGone, controls.command == command { stopImmediately() }
        } catch {
            guard controls.command == command else { return }
            stopImmediately()
            throw error
        }
    }

    /// Whether a pause is still fading out.
    private var isFadingOut: Bool {
        let last = controls.command
        return last.action == .stop && !controls.isSilent(after: last)
    }

    /// For when the sound has already stopped or must not continue.
    private func stopImmediately() {
        if isTimeUp {
            finishSession()
            return
        }
        isPlaying = false
        endListening()
        controls.send(.cut)
        progressTask?.cancel()
        refreshProgress()
        updateNowPlaying()
        engineStop = Task { await engine.stopNow() }
    }

    // MARK: - Siri and Shortcuts

    /// Starts a new session with this sound or length, which become the settings.
    /// With neither, it's the same as pressing play.
    ///
    /// Returns once the engine is running, because iOS may suspend the app right
    /// after an action. If audio can't start, it throws instead of showing the alert.
    func startSession(sound: Sound? = nil, minutes: Int? = nil) async throws {
        // Usually noticed within 200 milliseconds, but this may come first.
        if isPlaying, controls.hasFinishedSession { finishSession() }

        let command: ToneControls.Command
        if sound != nil || minutes != nil {
            command = beginPlaying {
                var settings = settings
                if let sound { settings.sound = sound }
                if let minutes { settings.timerMinutes = minutes }
                self.settings = settings
                // Always, and not with `restartTimer`, which leaves a paused end bell alone.
                // It comes before the play command, so that the old countdown is never heard.
                controls.restartTimer(length: settings.sessionLength)
            }
        } else {
            command = isPlaying ? controls.command : beginPlaying()
        }
        do {
            try await startEngine(for: command, automatic: false)
        } catch {
            Self.log(error, while: "starting for an action", category: "Audio")
            throw AudioStartError()
        }
    }

    /// Fades out and ends the session, so that the next one starts from the full
    /// time. Playing again during the fade keeps the session. Returns once the sound is off.
    func stopSession() async {
        // Siri interrupts the sound while it listens, and it must not come back.
        resumesAfterInterruption = false
        if isPlaying { _ = beginFadeOut() }
        if isFadingOut {
            // The timer restarts only after the fade, or a Sleep ending would get louder again.
            await completeFadeOut(controls.command, endsSession: true)
        } else {
            await finishSession().value
        }
    }

    // MARK: - Timer

    /// Whether the countdown is over. The end bell may still be ringing.
    private var isTimeUp: Bool { controls.timeRemaining == 0 }

    private func restartTimer() {
        // While a paused end bell fades out, this would bring the tones back.
        // `finishSession` does it once the fade is over.
        if isTimeUp, isFadingOut { return }
        controls.restartTimer(length: settings.sessionLength)
    }

    /// The audio thread runs the timer. This only copies its progress to the
    /// screen, and tidies up after the sound has ended by itself.
    private func followProgress() {
        progressTask?.cancel()
        progressTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled, let self else { return }
                if controls.hasFinishedSession {
                    finishSession()
                    return
                }
                refreshProgress()
            }
        }
    }

    /// The task is done once the engine has stopped.
    @discardableResult
    private func finishSession() -> Task<Void, Never> {
        isPlaying = false
        endListening()
        resumesAfterInterruption = false
        progressTask?.cancel()
        controls.send(.cut)
        controls.restartTimer(length: settings.sessionLength)
        refreshProgress()
        isOnLockScreen = false
        nowPlayingTask?.cancel()
        nowPlaying?.clear()
        return Task { await engine.finish() }
    }

    private func refreshProgress() {
        let remaining = controls.timeRemaining
        let seconds = remaining.isFinite ? Int(remaining.rounded(.up)) : nil
        if isPlaying {
            // The audio thread knows best, because it may be gliding. Until it has
            // caught up, such as just after the timer restarts, the tones being
            // heard are still where they were.
            if let amounts = controls.beatAmounts { beatAmounts = amounts }
        } else {
            beatAmounts = startingAmounts
            // Before a session, the screen shows the chosen beat.
            if remaining == controls.timer.length { beatAmounts.easeIn = 0 }
        }
        func live(_ pair: TonePair) -> TonePair {
            pair.moved(toWakeBy: beatAmounts.wake, toEaseInBy: beatAmounts.easeIn)
        }
        let tones = live(settings.tones)
        let extraTones = settings.extraTones.map(live)
        if secondsRemaining != seconds { secondsRemaining = seconds }
        if liveTones != tones { liveTones = tones }
        if liveExtraTones != extraTones { liveExtraTones = extraTones }
    }

    /// Where the tones would begin if playing started now.
    private var startingAmounts: (wake: Double, easeIn: Double) {
        let remaining = controls.timeRemaining
        return (
            settings.ending.wakeAmount(remaining: remaining),
            settings.easesIn ? EaseIn.amount(sessionLength: controls.timer.length, remaining: remaining) : 0
        )
    }

    // MARK: - Apple Health

    private static let shortestListening: TimeInterval = 60

    var canSaveToHealth: Bool { health != nil }

    /// Turning it on asks for permission, and it stays off without it.
    func setSavesToHealth(_ isOn: Bool) async {
        guard isOn else {
            settings.savesToHealth = false
            return
        }
        guard let health else { return }
        do {
            try await health.requestPermission()
            settings.savesToHealth = health.permission == .allowed
        } catch {
            Self.log(error, while: "asking for permission", category: "Health")
            settings.savesToHealth = false
        }
        isShowingHealthAlert = !settings.savesToHealth
    }

    /// Turns saving off if the permission has been taken away.
    func refreshHealthPermission() {
        guard settings.savesToHealth, health?.permission != .allowed else { return }
        settings.savesToHealth = false
    }

    /// Saves the stretch that has just ended, once at most. Call this before the
    /// engine stops, because iOS may then suspend the app before the save is done.
    private func endListening() {
        guard let start = listeningStart else { return }
        listeningStart = nil
        let end = now()
        // Also rules out an end before the start, after the clock was set back.
        guard end.timeIntervalSince(start) >= Self.shortestListening, settings.savesToHealth, let health else { return }
        let backgroundTask = BackgroundTask(name: "Save to Apple Health")
        Task {
            do {
                try await health.save(from: start, to: end)
            } catch {
                Self.log(error, while: "saving", category: "Health")
            }
            backgroundTask.end()
        }
    }

    /// Only the kind of error, because its text could include health data.
    private static func log(_ error: any Error, while action: String, category: String) {
        let error = error as NSError
        Logger(subsystem: "com.mrlonis.BinaryStar", category: category)
            .error("Failed \(action, privacy: .public): \(error.domain, privacy: .public) \(error.code)")
    }

    // MARK: - Lock screen

    private func updateNowPlaying() {
        nowPlayingTask?.cancel()
        guard isOnLockScreen else { return }
        let remaining = controls.timeRemaining
        nowPlaying?.show(
            NowPlaying.Info(
                beats: Beats(settings.allTones),
                isPlaying: isPlaying,
                timer: remaining.isFinite ? (settings.sessionLength, remaining) : nil
            )
        )
    }

    /// Waits for a slider to settle, so that dragging doesn't flood the system with updates.
    private func updateNowPlayingSoon() {
        nowPlayingTask?.cancel()
        nowPlayingTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            self?.updateNowPlaying()
        }
    }

    // MARK: - Audio events

    func refreshHints() {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs.map {
            OutputHint.Output(port: $0.portType, isSpatialAudioEnabled: $0.isSpatialAudioEnabled)
        }
        let newHints = OutputHint.hints(for: outputs, isMonoAudioOn: UIAccessibility.isMonoAudioEnabled)
        if hints != newHints { hints = newHints }
    }

    func handle(_ event: AudioSessionEvent) {
        switch event {
        case .interruptionBegan:
            guard isPlaying else { return }
            // Set first, because it won't resume if this finishes the session.
            resumesAfterInterruption = true
            stopImmediately()

        case .interruptionEnded(let shouldResume):
            guard resumesAfterInterruption else { return }
            resumesAfterInterruption = false
            if shouldResume { start(automatic: true) }

        case .outputChanged(let mustPause):
            refreshHints()
            guard isPlaying else { return }
            if mustPause {
                stopImmediately()
            } else {
                Task { await engine.noteOutputChange() }
            }

        case .engineConfigurationChanged:
            if isPlaying { start(automatic: true) }

        case .mediaServicesReset:
            Task {
                await engine.stopNow()
                if isPlaying { start(automatic: true) }
            }
        }
    }
}
