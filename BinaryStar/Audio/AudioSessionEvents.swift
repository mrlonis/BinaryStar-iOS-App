//
//  AudioSessionEvents.swift
//  BinaryStar
//

import AVFAudio
import UIKit

nonisolated enum AudioSessionEvent: Equatable, Sendable {
    case interruptionBegan
    case interruptionEnded(shouldResume: Bool)
    /// The output, or an accessibility or Spatial Audio setting that affects it, changed.
    case outputChanged(mustPause: Bool)
    /// The engine stopped itself because the output's sample rate or channels changed.
    case engineConfigurationChanged
    /// The system's audio service restarted, so existing audio objects are dead.
    case mediaServicesReset
}

/// Turns the system's audio notifications into `AudioSessionEvent`s.
nonisolated final class AudioSessionEvents {
    typealias Handler = @Sendable (AudioSessionEvent) -> Void

    private let handler: Handler
    private var observers: [any NSObjectProtocol] = []

    /// The handler runs on whichever thread posts the notification.
    init(handler: @escaping Handler) {
        self.handler = handler
        observeInterruptions()
        observe(AVAudioSession.routeChangeNotification, Self.routeChange)
        for name in [
            AVAudioSession.spatialPlaybackCapabilitiesChangedNotification,
            UIAccessibility.monoAudioStatusDidChangeNotification,
        ] {
            observe(name) { _ in .outputChanged(mustPause: false) }
        }
        observe(.AVAudioEngineConfigurationChange) { _ in .engineConfigurationChanged }
        observe(AVAudioSession.mediaServicesWereResetNotification) { _ in .mediaServicesReset }
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    private func observe(
        _ name: Notification.Name,
        _ makeEvent: @escaping @Sendable (Notification) -> AudioSessionEvent?
    ) {
        observers.append(
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [handler] notification in
                if let event = makeEvent(notification) { handler(event) }
            }
        )
    }

    // MARK: - Interruptions

    private func observeInterruptions() {
        if #available(iOS 27, *) {
            observe(AVAudioSession.didBecomeInactiveNotification) { notification in
                guard let context = notification.userInfo?[AVAudioSession.deactivationContextKey]
                        as? AVAudioSession.DeactivationContext,
                      context.source == .system
                else { return nil }
                return Self.interruptionBegan(reason: context.interruptionContext?.reason)
            }
            observe(AVAudioSession.resumptionRecommendationNotification) { notification in
                guard let context = notification.userInfo?[AVAudioSession.resumptionContextKey]
                        as? AVAudioSession.ResumptionContext
                else { return nil }
                return .interruptionEnded(shouldResume: context.recommendation == .shouldResume)
            }
        } else {
            // Replaced by the notifications above in iOS 27.
            observe(AVAudioSession.interruptionNotification, Self.interruption)
        }
    }

    private static func interruption(_ notification: Notification) -> AudioSessionEvent? {
        guard let info = notification.userInfo,
              let type = (info[AVAudioSessionInterruptionTypeKey] as? UInt)
                .flatMap(AVAudioSession.InterruptionType.init)
        else { return nil }

        if type == .began {
            let reason = (info[AVAudioSessionInterruptionReasonKey] as? UInt)
                .flatMap(AVAudioSession.InterruptionReason.init)
            return interruptionBegan(reason: reason)
        }
        let options = AVAudioSession.InterruptionOptions(
            rawValue: info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
        )
        return .interruptionEnded(shouldResume: options.contains(.shouldResume))
    }

    /// iOS can report unplugged headphones as an interruption. That must not
    /// count as one, because an interruption can resume by itself.
    private static func interruptionBegan(reason: AVAudioSession.InterruptionReason?) -> AudioSessionEvent {
        reason == .routeDisconnected ? .outputChanged(mustPause: true) : .interruptionBegan
    }

    // MARK: - Output changes

    private static func routeChange(_ notification: Notification) -> AudioSessionEvent? {
        let reason = (notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt)
            .flatMap(AVAudioSession.RouteChangeReason.init)
        let previous = notification.userInfo?[AVAudioSessionRouteChangePreviousRouteKey]
            as? AVAudioSessionRouteDescription
        let mustPause = reason == .oldDeviceUnavailable || OutputRoute.fellBackToPhone(
            from: previous?.outputs.map(\.portType) ?? [],
            to: OutputRoute.currentPorts
        )
        return .outputChanged(mustPause: mustPause)
    }
}

nonisolated enum OutputRoute {
    static var currentPorts: [AVAudioSession.Port] {
        AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portType)
    }

    /// Whether sound that was going somewhere else would now come out of the phone itself.
    static func fellBackToPhone(from previous: [AVAudioSession.Port], to current: [AVAudioSession.Port]) -> Bool {
        !previous.isEmpty && !usesPhone(previous) && usesPhone(current)
    }

    private static func usesPhone(_ ports: [AVAudioSession.Port]) -> Bool {
        ports.contains { $0 == .builtInSpeaker || $0 == .builtInReceiver }
    }
}
