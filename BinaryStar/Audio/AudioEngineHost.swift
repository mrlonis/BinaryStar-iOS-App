//
//  AudioEngineHost.swift
//  BinaryStar
//

import AVFAudio

/// Owns the audio engine and session.
///
/// Activating a session can block for a noticeable time, so this work runs on
/// its own queue and not on the main thread. Each method checks the latest
/// command first, so late or repeated calls are harmless.
actor AudioEngineHost {
    enum StartResult {
        case started
        /// The command changed before the engine started.
        case noLongerWanted
        /// Starting would have played through the phone after headphones went away.
        case headphonesGone
    }

    private let queue = DispatchSerialQueue(label: "com.mrlonis.BinaryStar.audio-engine")
    private let controls: ToneControls
    private var engine: AVAudioEngine?
    /// Where the sound was last going.
    private var outputPorts: [AVAudioSession.Port] = []

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        queue.asUnownedSerialExecutor()
    }

    init(controls: ToneControls) {
        self.controls = controls
    }

    /// Starts the engine if it's wanted and isn't already running.
    ///
    /// Every start builds a new engine at the current hardware sample rate, and
    /// its generator starts silent. So after an interruption, a new output
    /// device, or a system audio reset, the pitch is right and the sound fades in.
    ///
    /// - Parameter automatic: True when the app is restarting by itself and the
    ///   person didn't just press play. It then won't move to the phone speaker.
    func start(automatic: Bool = false) throws -> StartResult {
        guard controls.command.action == .play else { return .noLongerWanted }
        if engine?.isRunning == true { return .started }
        stopNow()

        // Playback without mixing: other audio stops, and the ring/silent
        // switch and screen lock don't stop ours. This is only set on play, so
        // that opening the app doesn't interrupt anything.
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)

        let ports = OutputRoute.currentPorts
        if automatic, OutputRoute.fellBackToPhone(from: outputPorts, to: ports) {
            return .headphonesGone
        }
        outputPorts = ports

        let engine = AVAudioEngine()
        let sampleRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        guard let format = AVAudioFormat(
            standardFormatWithSampleRate: sampleRate > 0 ? sampleRate : session.sampleRate,
            channels: 2
        ) else { throw CocoaError(.featureUnsupported) }

        let source = ToneRenderer.makeSourceNode(controls: controls, format: format)
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        try engine.start()
        self.engine = engine
        return .started
    }

    /// Stops the engine once the fade-out has finished, unless play is pressed first.
    func stopAfterFade() async {
        let command = controls.command
        guard command.action != .play, engine != nil else { return }

        // The limit is only for an engine that has stopped asking for audio.
        let deadline = ContinuousClock.now + .seconds(2)
        while !controls.isSilent(after: command), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(20))
            guard controls.command == command else { return }
        }

        // The end of the fade still has to travel to the headphones, which
        // takes a moment on Bluetooth. Stopping too soon would cut it off.
        let session = AVAudioSession.sharedInstance()
        try? await Task.sleep(for: .seconds(session.outputLatency + session.ioBufferDuration + 0.1))
        guard controls.command == command else { return }
        stopNow()
    }

    func stopNow() {
        engine?.stop()
        engine = nil
    }

    /// Ends the session for good after the timer runs out.
    func finish() {
        guard controls.command.action != .play else { return }
        stopNow()
        // Leaves out `notifyOthersOnDeactivation` on purpose. That would let
        // music start again after someone has fallen asleep.
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    func noteOutputChange() {
        outputPorts = OutputRoute.currentPorts
    }
}
