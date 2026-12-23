//
//  Player.swift
//  BinaryStar
//

import Observation

/// Playback state for the interface, and the app's response to audio events.
@Observable
final class Player {
    let leftFrequency = 200.0
    let rightFrequency = 206.0
    let noiseLevel = 0.2

    /// What the person asked for. The sound follows it with a short fade.
    private(set) var isPlaying = false
    private(set) var errorMessage: String?

    @ObservationIgnored private let controls: ToneControls
    @ObservationIgnored private let engine: AudioEngineHost
    @ObservationIgnored private var events: AudioSessionEvents?
    @ObservationIgnored private var resumesAfterInterruption = false

    init() {
        let controls = ToneControls(
            leftFrequency: leftFrequency,
            rightFrequency: rightFrequency,
            noiseLevel: noiseLevel
        )
        self.controls = controls
        engine = AudioEngineHost(controls: controls)
        events = AudioSessionEvents { [weak self] event in
            // Silence the output right here on the notification's own thread.
            // Waiting for the main actor could let the phone speaker sound.
            if event == .outputChanged(mustPause: true) { controls.send(.cut) }
            Task { @MainActor in self?.handle(event) }
        }
    }

    func togglePlayback() {
        if isPlaying { pause() } else { play() }
    }

    func play() {
        start(automatic: false)
    }

    func pause() {
        resumesAfterInterruption = false
        guard isPlaying else { return }
        isPlaying = false
        controls.send(.stop)
        Task { await engine.stopAfterFade() }
    }

    private func start(automatic: Bool) {
        resumesAfterInterruption = false
        errorMessage = nil
        isPlaying = true
        let command = controls.send(.play)
        Task {
            do {
                if try await engine.start(automatic: automatic) == .headphonesGone,
                   controls.command == command {
                    stopImmediately()
                }
            } catch {
                guard controls.command == command else { return }
                stopImmediately()
                errorMessage = "Audio couldn’t start. Another app may be using it, such as a phone call."
            }
        }
    }

    /// For when the sound has already stopped or must not continue.
    private func stopImmediately() {
        isPlaying = false
        controls.send(.cut)
        Task { await engine.stopNow() }
    }

    func handle(_ event: AudioSessionEvent) {
        switch event {
        case .interruptionBegan:
            guard isPlaying else { return }
            stopImmediately()
            resumesAfterInterruption = true

        case .interruptionEnded(let shouldResume):
            guard resumesAfterInterruption else { return }
            resumesAfterInterruption = false
            if shouldResume { start(automatic: true) }

        case .outputChanged(mustPause: true):
            if isPlaying { stopImmediately() }

        case .outputChanged(mustPause: false):
            if isPlaying { Task { await engine.noteOutputChange() } }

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
