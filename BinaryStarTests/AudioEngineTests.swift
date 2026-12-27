//
//  AudioEngineTests.swift
//  BinaryStarTests
//

import AVFAudio
import Testing
@testable import BinaryStar

private func makeControls(noise: Double = 0) -> ToneControls {
    var settings = Settings()
    settings.noiseLevel = noise
    return ToneControls(settings)
}

/// Runs the app's real source node through a real `AVAudioEngine` that renders
/// into memory instead of to a speaker.
private struct OfflineEngine {
    let engine = AVAudioEngine()
    let buffer: AVAudioPCMBuffer

    init(controls: ToneControls, sampleRate: Double) throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 512)
        let source = ToneRenderer.makeSourceNode(controls: controls, format: format)
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        try engine.start()
        buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512))
    }

    func render(seconds: Double) throws -> (left: [Float], right: [Float]) {
        var left: [Float] = []
        var right: [Float] = []
        var remaining = Int((seconds * buffer.format.sampleRate).rounded())
        while remaining > 0 {
            let status = try engine.renderOffline(AVAudioFrameCount(min(remaining, 512)), to: buffer)
            try #require(status == .success)
            let channels = try #require(buffer.floatChannelData)
            let count = Int(buffer.frameLength)
            left.append(contentsOf: UnsafeBufferPointer(start: channels[0], count: count))
            right.append(contentsOf: UnsafeBufferPointer(start: channels[1], count: count))
            remaining -= count
        }
        return (left, right)
    }
}

struct AudioEngineTests {
    /// Renders off the main thread, as the hardware does. If the render closure
    /// ever became main-actor isolated, this would crash.
    @Test(arguments: [44_100.0, 48_000.0])
    func engineRendersOffTheMainThreadWithEarsSeparate(sampleRate: Double) async throws {
        try await Task.detached {
            try Self.checkEars(sampleRate: sampleRate)
        }.value
    }

    private static func checkEars(sampleRate: Double) throws {
        #expect(!Thread.isMainThread)
        let controls = makeControls()
        let offline = try OfflineEngine(controls: controls, sampleRate: sampleRate)
        #expect(try peak(offline.render(seconds: 0.1).left) == 0, "Silent until told to play")

        controls.send(.play)
        _ = try offline.render(seconds: 2)
        let (left, right) = try offline.render(seconds: 2)

        #expect(abs(measuredFrequency(of: left, sampleRate: sampleRate) - 200) < 0.1)
        #expect(abs(measuredFrequency(of: right, sampleRate: sampleRate) - 206) < 0.1)
        // The engine's own mixer mustn't change the level or blend the ears.
        #expect(abs(amplitude(of: 200, in: left, sampleRate: sampleRate) - 0.25) < 0.0001)
        #expect(amplitude(of: 206, in: left, sampleRate: sampleRate) < 0.000_001)
        #expect(amplitude(of: 200, in: right, sampleRate: sampleRate) < 0.000_001)
    }

    @Test func silenceIsReportedOnlyForTheLatestStop() throws {
        let controls = makeControls()
        let offline = try OfflineEngine(controls: controls, sampleRate: 48_000)
        controls.send(.play)
        _ = try offline.render(seconds: 2)

        let firstStop = controls.send(.stop)
        _ = try offline.render(seconds: 0.4)
        #expect(!controls.isSilent(after: firstStop), "Still fading")
        _ = try offline.render(seconds: 0.2)
        #expect(controls.isSilent(after: firstStop))

        // An old report must not count after playing again, or a quick
        // play-then-stop could switch the engine off mid-sound.
        controls.send(.play)
        let secondStop = controls.send(.stop)
        #expect(!controls.isSilent(after: secondStop))
        _ = try offline.render(seconds: 0.1)
        #expect(controls.isSilent(after: secondStop))
    }

    @Test func cutSilencesTheVeryNextBuffer() throws {
        let controls = makeControls(noise: 1)
        let offline = try OfflineEngine(controls: controls, sampleRate: 48_000)
        controls.send(.play)
        #expect(try peak(offline.render(seconds: 2).left) > 0.25)
        controls.send(.cut)
        let (left, right) = try offline.render(seconds: 0.1)
        #expect(peak(left) == 0 && peak(right) == 0)
    }

    /// From settings to samples: a favorite with another sound and level glides
    /// both for a second. White and pink are the same in every engine, but
    /// oceans aren't.
    @Test func aFavoriteGlidesItsLevelWhileTheSoundSwitches() throws {
        func record(from first: Sound, to second: Sound) throws -> [Float] {
            var settings = Settings()
            settings.sound = first
            let controls = ToneControls(settings)
            let offline = try OfflineEngine(controls: controls, sampleRate: 48_000)
            controls.send(.play)
            _ = try offline.render(seconds: 1.6)
            settings.sound = second
            controls.apply(settings)
            return try offline.render(seconds: 1.2).left
        }
        func sound(_ type: NoiseType, _ level: Double) -> Sound {
            Sound(left: 200, right: 206, noiseLevel: level, noiseType: type)
        }
        let tone = try record(from: sound(.pink, 0), to: sound(.pink, 0))
        let steady = try difference(record(from: sound(.pink, 1), to: sound(.white, 1)), tone)
        let favorite = try difference(record(from: sound(.pink, 0.2), to: sound(.white, 1)), tone)
        var largestError = 0.0
        for index in favorite.indices {
            let level = 0.2 + 0.8 * min(1, Double(index + 1) / 48_000)
            largestError = max(largestError, abs(Double(favorite[index]) - Double(steady[index]) * level))
        }
        #expect(rms(favorite) > 0.02)
        #expect(largestError < 0.000_001)
    }
}

struct LayeredAudioEngineTests {
    /// From settings to samples: a favorite's three pairs all reach the right ears.
    @Test(arguments: [44_100.0, 48_000.0], [false, true])
    func aFavoriteWithThreePairsPlaysAllOfThem(sampleRate: Double, whilePlaying: Bool) throws {
        var settings = Settings()
        settings.noiseLevel = 0
        let controls = ToneControls(settings)
        let offline = try OfflineEngine(controls: controls, sampleRate: sampleRate)
        if whilePlaying {
            controls.send(.play)
            _ = try offline.render(seconds: 2)
        }
        settings.sound = Sound(
            left: 100, right: 104, noiseLevel: 0, noiseType: .pink,
            extraPairs: [TonePair(left: 300, right: 310), TonePair(left: 500, right: 497)]
        )
        controls.apply(settings)
        controls.send(.play)
        _ = try offline.render(seconds: 2)
        let (left, right) = try offline.render(seconds: 1)
        for (ear, own, other) in [(left, [100.0, 300, 500], [104.0, 310, 497]), (right, [104, 310, 497], [100, 300, 500])] {
            for tone in own { #expect(abs(amplitude(of: tone, in: ear, sampleRate: sampleRate) - 0.25 / 3) < 0.0001) }
            for tone in other { #expect(amplitude(of: tone, in: ear, sampleRate: sampleRate) < 0.000_001) }
            #expect(largestResidual(afterRemoving: own[0], own[1], own[2], from: ear, sampleRate: sampleRate) < 0.000_001)
        }
    }
}

struct TimerAcrossEnginesTests {
    /// A new output device means a new engine, often at another sample rate.
    @Test func countdownCarriesOnInANewEngine() throws {
        var settings = Settings()
        settings.timerMinutes = 10
        let controls = ToneControls(settings)
        controls.send(.play)

        let first = try OfflineEngine(controls: controls, sampleRate: 48_000)
        _ = try first.render(seconds: 3)
        #expect(abs(controls.timeRemaining - 597) < 0.001)

        let second = try OfflineEngine(controls: controls, sampleRate: 44_100)
        _ = try second.render(seconds: 3)
        #expect(abs(controls.timeRemaining - 594) < 0.001)

        controls.restartTimer(length: 1_200)
        #expect(controls.timeRemaining == 1_200)
        _ = try second.render(seconds: 1)
        #expect(abs(controls.timeRemaining - 1_199) < 0.001)
    }

    /// The new engine only gets the time that's left from the old one, and has to
    /// work out the same point in the slide from that.
    @Test(arguments: [(48_000.0, 44_100.0), (44_100, 48_000)])
    func anEaseInCarriesOnInANewEngine(oldRate: Double, newRate: Double) throws {
        var settings = Settings()
        settings.noiseLevel = 0
        settings.timerMinutes = 10
        settings.easesIn = true
        let controls = ToneControls(settings)
        controls.send(.play)

        /// The last second's frequencies, and what they should be halfway through it.
        func check(_ sound: (left: [Float], right: [Float]), sampleRate: Double, played: Double) {
            let amount = EaseIn.amount(sessionLength: 600, remaining: 600 - played + 0.5)
            let count = Int(sampleRate)
            #expect(abs(measuredFrequency(of: sound.left.suffix(count), sampleRate: sampleRate) - 200) < 0.05)
            #expect(abs(measuredFrequency(of: sound.right.suffix(count), sampleRate: sampleRate) - (206 + 6 * amount)) < 0.05)
        }
        let first = try OfflineEngine(controls: controls, sampleRate: oldRate)
        try check(first.render(seconds: 75), sampleRate: oldRate, played: 75)
        let before = try #require(controls.beatAmounts)
        #expect(abs(before.easeIn - 0.5) < 0.001)

        let second = try OfflineEngine(controls: controls, sampleRate: newRate)
        // From its very first moment, and then on to the end of the slide.
        try check(second.render(seconds: 1), sampleRate: newRate, played: 76)
        #expect(abs(controls.timeRemaining - 524) < 0.001)
        try check(second.render(seconds: 24), sampleRate: newRate, played: 100)
        _ = try second.render(seconds: 50.1)
        #expect(try #require(controls.beatAmounts).easeIn == 0)
        try check(second.render(seconds: 1), sampleRate: newRate, played: 151.1)
    }

    /// What the audio thread reported earlier may be out of date after a new
    /// countdown or a new command, so it doesn't count until there's a new report.
    @Test func oldAmountsNeverPassForNewOnes() throws {
        var settings = Settings()
        settings.timerMinutes = 10
        settings.easesIn = true
        let controls = ToneControls(settings)
        #expect(controls.beatAmounts == nil)
        controls.send(.play)
        let offline = try OfflineEngine(controls: controls, sampleRate: 48_000)
        for change in [{ controls.restartTimer(length: 1_200) }, { controls.send(.stop) }, { controls.send(.play) }] as [() -> Void] {
            _ = try offline.render(seconds: 0.1)
            #expect(controls.beatAmounts != nil)
            change()
            #expect(controls.beatAmounts == nil)
        }
        _ = try offline.render(seconds: 0.1)
        #expect(controls.beatAmounts.map { $0.easeIn > 0.999 && $0.wake == 0 } == true)
    }

    @Test func finishingIsReportedOnlyWhenTheTimerRunsOut() throws {
        let controls = makeControls()
        let offline = try OfflineEngine(controls: controls, sampleRate: 48_000)
        controls.restartTimer(length: 1)
        controls.send(.play)
        _ = try offline.render(seconds: 0.9)
        #expect(!controls.hasFinishedSession)
        _ = try offline.render(seconds: 0.2)
        #expect(controls.hasFinishedSession && controls.timeRemaining == 0)
        #expect(try peak(offline.render(seconds: 1).left) == 0)

        controls.restartTimer(length: 5)
        controls.send(.play)
        #expect(!controls.hasFinishedSession)
        _ = try offline.render(seconds: 2)
        #expect(!controls.hasFinishedSession)
    }
}

struct OutputHintTests {
    private func hints(_ port: AVAudioSession.Port, spatial: Bool = false, mono: Bool = false) -> [OutputHint] {
        OutputHint.hints(for: [.init(port: port, isSpatialAudioEnabled: spatial)], isMonoAudioOn: mono)
    }

    @Test func hintsMatchTheOutput() {
        #expect(hints(.builtInSpeaker) == [.speaker])
        #expect(hints(.builtInSpeaker, spatial: true) == [.speaker])
        #expect(hints(.airPlay) == [.airPlay])
        #expect(hints(.headphones) == [])
        #expect(hints(.bluetoothA2DP) == [], "It could be a speaker, but iOS can't tell")
        #expect(hints(.bluetoothA2DP, spatial: true) == [.spatialAudio])
        #expect(hints(.headphones, mono: true) == [.monoAudio])
        #expect(hints(.builtInSpeaker, mono: true) == [.speaker, .monoAudio])
    }
}

struct OutputRouteTests {
    @Test func losingHeadphonesFallsBackToThePhone() {
        for output in [AVAudioSession.Port.headphones, .bluetoothA2DP, .bluetoothLE, .usbAudio, .airPlay] {
            #expect(OutputRoute.fellBackToPhone(from: [output], to: [.builtInSpeaker]))
            #expect(!OutputRoute.fellBackToPhone(from: [.builtInSpeaker], to: [output]))
            #expect(!OutputRoute.fellBackToPhone(from: [output], to: [.headphones]))
        }
        #expect(!OutputRoute.fellBackToPhone(from: [.builtInSpeaker], to: [.builtInSpeaker]))
        #expect(!OutputRoute.fellBackToPhone(from: [], to: [.builtInSpeaker]))
    }
}
