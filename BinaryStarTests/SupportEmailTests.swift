//
//  SupportEmailTests.swift
//  BinaryStarTests
//

import AVFAudio
import SwiftUI
import Testing
import UIKit
@testable import BinaryStar

struct SupportEmailTests {
    private static let intro = """
        What happened, and when:



        These details help me find the cause. Delete anything you'd rather not share.


        """

    private func email(_ settings: Settings = Settings(), outputs: [AVAudioSession.Port] = [.bluetoothA2DP], isOn: Bool = false,
                       systemName: String = "iOS") -> SupportEmail {
        SupportEmail(device: SupportEmail.Device(
            model: "iPhone18,1", systemName: systemName, systemVersion: "27.3", appVersion: "1.0.0", appBuild: "1",
            outputs: outputs, sampleRate: 48_000, isSpatialAudioOn: isOn, isMonoAudioOn: isOn
        ), settings: settings)
    }

    private var everythingOn: Settings {
        var settings = Settings()
        settings.secondPair = ExtraPair(TonePair(left: 300, right: 310), isOn: true)
        settings.thirdPair = ExtraPair(TonePair(left: 500.5, right: 503), isOn: true)
        settings.toneVolume = 0.7
        settings.noiseType = .oceanSwells
        settings.noiseLevel = 0.4
        settings.timerMinutes = 20
        settings.ending = .wake
        settings.easesIn = true
        settings.startsWithBell = true
        settings.endsWithBell = true
        settings.bellSound = .templeBell
        return settings
    }

    @Test func everythingOnIsListed() {
        #expect(email(everythingOn, isOn: true).body == Self.intro + """
            Device: iPhone18,1
            System: iOS 27.3
            App: 1.0.0 (1)
            Output: Bluetooth
            Sample rate: 48000 Hz
            Spatial Audio: On
            Mono Audio: On
            Tones: Left 200 · Right 206
            Second pair: Left 300 · Right 310
            Third pair: Left 500.5 · Right 503
            Tone volume: 70%
            Noise: Ocean swells, 40%
            Timer: 20 min, Wake
            Ease-in: On
            Start bell: On
            End bell: On
            Bell sound: Temple bell
            """)
    }

    /// Only the timer is on, so that the lines after it are there.
    @Test func everythingOffIsListed() {
        var settings = Settings()
        // Off, but with frequencies it remembers.
        settings.secondPair = ExtraPair(TonePair(left: 300, right: 310), isOn: false)
        settings.noiseLevel = 0
        settings.timerMinutes = 20
        #expect(email(settings).body == Self.intro + """
            Device: iPhone18,1
            System: iOS 27.3
            App: 1.0.0 (1)
            Output: Bluetooth
            Sample rate: 48000 Hz
            Spatial Audio: Off
            Mono Audio: Off
            Tones: Left 200 · Right 206
            Second pair: Off
            Third pair: Off
            Tone volume: 100%
            Noise: Pink noise, 0%
            Timer: 20 min, Sleep
            Ease-in: Off
            Start bell: Off
            End bell: Off
            """)
    }

    @Test func theSystemHasItsOwnName() {
        #expect(email(systemName: "iPadOS").body.contains("\nSystem: iPadOS 27.3\n"))
    }

    @Test func aTimerThatIsOffEndsTheList() {
        var settings = everythingOn
        settings.timerMinutes = 0
        #expect(email(settings).body.hasSuffix("\nNoise: Ocean swells, 40%\nTimer: Off"))
    }

    @Test(arguments: [(true, false), (false, true)])
    func eitherBellHasItsSound(start: Bool, end: Bool) {
        var settings = everythingOn
        settings.startsWithBell = start
        settings.endsWithBell = end
        #expect(email(settings).body.hasSuffix("Start bell: \(start ? "On" : "Off")\nEnd bell: \(end ? "On" : "Off")\nBell sound: Temple bell"))
    }

    @Test func itSaysNothingAboutAppleHealth() {
        var settings = everythingOn
        let body = email(settings).body
        settings.savesToHealth = true
        #expect(email(settings).body == body && !body.contains("Health"))
    }

    @Test(arguments: [
        ([.bluetoothA2DP], "Bluetooth"), ([.bluetoothLE], "Bluetooth"), ([.bluetoothHFP], "Bluetooth"),
        ([.headphones], "Wired headphones"), ([.usbAudio], "USB"), ([.builtInSpeaker], "Built-in speaker"),
        ([.airPlay], "AirPlay"), ([.carAudio], "Car"), ([.HDMI], AVAudioSession.Port.HDMI.rawValue),
        ([AVAudioSession.Port(rawValue: "Something new")], "Something new"),
        ([.headphones, .airPlay], "Wired headphones, AirPlay"), ([], "None"),
    ] as [([AVAudioSession.Port], String)])
    func theKindOfOutputIsNamed(outputs: [AVAudioSession.Port], name: String) {
        #expect(email(outputs: outputs).body.contains("\nOutput: \(name)\n"))
    }

    @Test func theLinkDecodesToTheSameText() throws {
        let email = email(everythingOn, outputs: [AVAudioSession.Port(rawValue: "A+B & C=D? #1 100%")])
        let link = email.url.absoluteString
        let start = "mailto:mrlonis.apps@gmail.com?subject=Binary%20Star%20problem&body="
        try #require(link.hasPrefix(start))
        let body = link.dropFirst(start.count)
        #expect(body.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "%") })
        #expect(body.contains("A%2BB%20%26%20C%3DD") && body.contains("Left%20200%20%C2%B7%20Right%20206"))
        #expect(body.removingPercentEncoding == email.body.replacingOccurrences(of: "\n", with: "\r\n"))
        #expect(email.body.contains("·") && email.body.contains("+"))
    }
}

/// The real Settings sheet, over another view as in the app.
@MainActor
@Suite(.serialized)
struct EmailAlertTests {
    /// Audio can fail while this alert is open, and then its alert takes over at once.
    /// The one about Apple Health comes up after this one is closed.
    @Test(arguments: ["Audio couldn’t start", "Can’t save to Apple Health"])
    func itDoesNotLoseTheOtherAlerts(title: String) async throws {
        let defaults = try #require(UserDefaults(suiteName: "EmailAlertTests-\(UUID().uuidString)"))
        let player = Player(defaults: defaults, health: FakeHealth())
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(
            rootView: Color.black.sheet(isPresented: .constant(true)) {
                SettingsSheet(player: player, isShowingEmailAlert: true).audioAlert(for: player, isInFront: true)
            }
        )
        window.isHidden = false
        defer { window.isHidden = true }

        var alert: UIAlertController? {
            var top = window.rootViewController
            while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
            return top as? UIAlertController
        }
        func eventually(_ condition: () -> Bool) async throws -> Bool {
            for _ in 0..<250 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
            return condition()
        }
        try #require(await eventually { alert?.title == "Can’t open an email app" })
        #expect(alert?.message == "You can write to mrlonis.apps@gmail.com from any email app.")
        #expect(Set(alert?.actions.map(\.title) ?? []) == ["Copy Address", "OK"])
        try await Task.sleep(for: .milliseconds(700))

        if title.hasPrefix("Audio") {
            player.isShowingAudioAlert = true
        } else {
            alert?.dismiss(animated: true)
            try #require(await eventually { alert == nil })
            player.isShowingHealthAlert = true
        }
        #expect(try await eventually { alert?.title == title })
    }
}
