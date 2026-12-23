//
//  AudioEngineTests.swift
//  BinaryStarTests
//

import AVFAudio
import Testing
@testable import BinaryStar

private func makeControls(noise: Double = 0) -> ToneControls {
    ToneControls(leftFrequency: 200, rightFrequency: 206, noiseLevel: noise)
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
