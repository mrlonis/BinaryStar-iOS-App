//
//  ToneRenderer.swift
//  BinaryStar
//

import AVFAudio

/// Connects the generator to `AVAudioEngine`.
///
/// After setup, only the audio thread uses a renderer, so it isn't `Sendable`.
/// This type must stay `nonisolated`. The app defaults to the main actor, and a
/// render closure that inherited that would crash on the audio thread.
nonisolated final class ToneRenderer {
    private let controls: ToneControls
    private var generator: BinauralGenerator

    private init(controls: ToneControls, sampleRate: Double) {
        self.controls = controls
        generator = BinauralGenerator(sampleRate: sampleRate)
    }

    /// A stereo source that starts silent and follows `controls`.
    static func makeSourceNode(controls: ToneControls, format: AVAudioFormat) -> AVAudioSourceNode {
        let renderer = ToneRenderer(controls: controls, sampleRate: format.sampleRate)
        return AVAudioSourceNode(format: format) { isSilence, _, frameCount, bufferList in
            renderer.render(isSilence: isSilence, frameCount: Int(frameCount), bufferList: bufferList)
        }
    }

    /// Runs on the audio thread: no locks, allocation, logging, or Objective-C.
    private func render(
        isSilence: UnsafeMutablePointer<ObjCBool>,
        frameCount: Int,
        bufferList: UnsafeMutablePointer<AudioBufferList>
    ) -> OSStatus {
        // The standard format keeps each channel in its own buffer: left, then right.
        // This reads them directly because UnsafeMutableAudioBufferListPointer makes
        // system calls that aren't guaranteed not to allocate.
        guard bufferList.pointee.mNumberBuffers == 2 else { return kAudioUnitErr_FormatNotSupported }
        let (leftData, rightData) = withUnsafeMutablePointer(to: &bufferList.pointee.mBuffers) { buffers in
            (buffers[0].mData, buffers[1].mData)
        }
        guard let left = leftData?.assumingMemoryBound(to: Float.self),
              let right = rightData?.assumingMemoryBound(to: Float.self)
        else { return kAudioUnitErr_FormatNotSupported }

        let command = controls.command
        if command.action == .cut { generator.cut() }
        generator.render(controls.targets(for: command), left: left, right: right, frameCount: frameCount)

        if generator.isSilent {
            isSilence.pointee = true
            if command.action != .play { controls.reportSilence(after: command) }
        }
        return noErr
    }
}
