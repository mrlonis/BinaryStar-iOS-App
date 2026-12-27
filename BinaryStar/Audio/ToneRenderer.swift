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
    // Swift normally checks at run time that nothing else is using a property.
    // Only one thread uses these, and that check may allocate on its first use.
    @exclusivity(unchecked) private var generator: BinauralGenerator
    @exclusivity(unchecked) private var timerNumber: UInt64

    private init(controls: ToneControls, sampleRate: Double) {
        self.controls = controls
        generator = BinauralGenerator(sampleRate: sampleRate, waveSeed: .random(in: 1 ... .max))
        // Carries on a countdown that an earlier engine began. The number comes
        // first, so that a restart between these lines is noticed later.
        let timer = controls.timer
        timerNumber = timer.number
        generator.sessionLength = timer.length
        generator.timeRemaining = controls.timeRemaining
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

        let timer = controls.timer
        if timer.number != timerNumber {
            timerNumber = timer.number
            generator.sessionLength = timer.length
            generator.timeRemaining = timer.length
        }

        let command = controls.command
        if command.action == .cut { generator.cut() }
        generator.render(controls.targets(for: command), left: left, right: right, frameCount: frameCount)

        controls.reportProgress(
            timeRemaining: generator.timeRemaining,
            wakeAmount: generator.wakeAmount,
            easeInAmount: generator.easeInAmount,
            command: command,
            timerNumber: timerNumber
        )
        // While playing, this only happens once a timed session has finished.
        if generator.isSilent {
            isSilence.pointee = true
            controls.reportSilence(after: command)
        }
        return noErr
    }
}
