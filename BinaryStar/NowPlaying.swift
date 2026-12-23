//
//  NowPlaying.swift
//  BinaryStar
//

import MediaPlayer

/// The lock screen display, and play and pause from there or from headphones.
final class NowPlaying {
    struct Info {
        var beat: Beat
        var isPlaying: Bool
        /// The timer's full length and what's left of it, in seconds.
        var timer: (length: Double, remaining: Double)?
    }

    typealias Action = @MainActor @Sendable () -> Void

    init(play: @escaping Action, pause: @escaping Action, toggle: @escaping Action) {
        let center = MPRemoteCommandCenter.shared()
        Self.connect(center.playCommand, to: play)
        Self.connect(center.pauseCommand, to: pause)
        Self.connect(center.togglePlayPauseCommand, to: toggle)
    }

    /// `nonisolated`, so the system may call the handler on any thread.
    private nonisolated static func connect(_ command: MPRemoteCommand, to action: @escaping Action) {
        command.addTarget { _ in
            Task { @MainActor in action() }
            return .success
        }
    }

    func show(_ info: Info) {
        var values: [String: Any] = [
            MPMediaItemPropertyTitle: "\(Frequency.text(info.beat.frequency)) Hz beat",
            MPMediaItemPropertyArtist: "Binary Star",
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyPlaybackRate: info.isPlaying ? 1.0 : 0.0,
        ]
        if let timer = info.timer {
            // The system moves the progress bar along by itself from here.
            values[MPMediaItemPropertyPlaybackDuration] = timer.length
            values[MPNowPlayingInfoPropertyElapsedPlaybackTime] = timer.length - timer.remaining
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = values
    }

    func clear() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
}
