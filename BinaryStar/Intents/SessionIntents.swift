//
//  SessionIntents.swift
//  BinaryStar
//

import AppIntents

// Actions run in the background, and also while the phone is locked.
//
// They can't be marked `nonisolated`, because Swift doesn't allow it with these
// property wrappers. They already are, though: the app's default of the main actor
// doesn't reach types whose protocol is `Sendable`. The same goes for the queries.

struct StartSessionIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Start Session"
    static let description = IntentDescription(
        "Starts playing. An empty Favorite plays the current sound, and an empty Length uses the app’s timer."
    )

    @Parameter(title: "Favorite") var favorite: FavoriteEntity?
    @Parameter(title: "Length") var length: LengthEntity?

    @Dependency private var player: Player

    static var parameterSummary: some ParameterSummary {
        Summary("Start \(\.$favorite) for \(\.$length)")
    }

    @MainActor func perform() async throws -> some IntentResult {
        try await player.startSession(sound: favorite?.sound, minutes: length?.id)
        return .result()
    }
}

struct StopSessionIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Stop Session"
    static let description = IntentDescription("Fades out and ends the session, so that the next one starts from the full time.")

    @Dependency private var player: Player

    @MainActor func perform() async throws -> some IntentResult {
        await player.stopSession()
        return .result()
    }
}

/// What Siri says when audio can't start.
nonisolated struct AudioStartError: Error, CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource {
        "Audio couldn’t start. A phone call or another app may be using it."
    }
}
