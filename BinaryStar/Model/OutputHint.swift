//
//  OutputHint.swift
//  BinaryStar
//

import AVFAudio

/// A reason the beat may be weak or missing on the current output.
nonisolated enum OutputHint: Equatable, Sendable {
    case speaker
    case airPlay
    case monoAudio
    case spatialAudio

    var message: String {
        switch self {
        case .speaker: "Use headphones to hear the beat."
        case .airPlay: "AirPlay blends the tones. Use headphones."
        case .monoAudio: "Mono Audio is on, which blends both ears and removes the beat. You can turn it off in Settings, under Accessibility."
        case .spatialAudio: "Spatial Audio is on. If the beat sounds weak, turn it off in Control Center."
        }
    }

    /// Bluetooth never gets a hint by itself, because iOS can't tell
    /// headphones from a Bluetooth speaker.
    static func hints(for outputs: [Output], isMonoAudioOn: Bool) -> [OutputHint] {
        var hints: [OutputHint] = []
        if outputs.contains(where: { $0.port == .builtInSpeaker || $0.port == .builtInReceiver }) {
            hints.append(.speaker)
        } else if outputs.contains(where: { $0.port == .airPlay }) {
            hints.append(.airPlay)
        } else if outputs.contains(where: \.isSpatialAudioEnabled) {
            // The phone's own speaker reports this too, but there it doesn't matter.
            hints.append(.spatialAudio)
        }
        if isMonoAudioOn { hints.append(.monoAudio) }
        return hints
    }

    struct Output {
        let port: AVAudioSession.Port
        let isSpatialAudioEnabled: Bool
    }
}
