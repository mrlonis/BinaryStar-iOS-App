//
//  SupportEmail.swift
//  BinaryStar
//

import AVFAudio

/// The email that Email Support opens, with the details that help to find a problem.
/// The person reads it first, and the app never sends it.
///
/// It must never include names, such as those of the headphones or of favorites,
/// identifiers, or anything about Apple Health.
nonisolated struct SupportEmail {
    static let address = "mrlonis.apps@gmail.com"
    static let subject = "Binary Star problem"

    /// Everything that isn't a setting in the app.
    struct Device {
        /// Apple's code for it, such as "iPhone18,1".
        var model: String
        /// Such as "iPadOS".
        var systemName: String
        var systemVersion: String
        var appVersion: String
        var appBuild: String
        var outputs: [AVAudioSession.Port]
        var sampleRate: Double
        var isSpatialAudioOn: Bool
        var isMonoAudioOn: Bool
    }

    let device: Device
    let settings: Settings

    var body: String {
        """
        What happened, and when:



        These details help me find the cause. Delete anything you'd rather not share.

        \((deviceLines + soundLines + timerLines).joined(separator: "\n"))
        """
    }

    var url: URL {
        URL(string: "mailto:\(Self.address)?subject=\(Self.encoded(Self.subject))&body=\(Self.encoded(body))")!
    }

    // MARK: - Parts

    private var deviceLines: [String] {
        let outputs = device.outputs.map(Self.name)
        return [
            "Device: \(device.model)",
            "System: \(device.systemName) \(device.systemVersion)",
            "App: \(device.appVersion) (\(device.appBuild))",
            "Output: \(outputs.isEmpty ? "None" : outputs.joined(separator: ", "))",
            "Sample rate: \(String(format: "%.0f", device.sampleRate)) Hz",
            "Spatial Audio: \(Self.onOrOff(device.isSpatialAudioOn))",
            "Mono Audio: \(Self.onOrOff(device.isMonoAudioOn))",
        ]
    }

    private var soundLines: [String] {
        ["Tones: \(settings.tones.text)"]
            + ExtraPair.Position.allCases.map { "\($0.name): \(settings[$0].playing?.text ?? "Off")" }
            + ["Tone volume: \(settings.toneVolume.percentText)",
               "Noise: \(settings.noiseType.name), \(settings.noiseLevel.percentText)"]
    }

    /// Leaves out what does nothing at the moment.
    private var timerLines: [String] {
        guard settings.timerMinutes > 0 else { return ["Timer: Off"] }
        var lines = [
            "Timer: \(settings.timerMinutes) min, \(settings.ending.name)",
            "Ease-in: \(Self.onOrOff(settings.easesIn))",
            "Start bell: \(Self.onOrOff(settings.startsWithBell))",
            "End bell: \(Self.onOrOff(settings.endsWithBell))",
        ]
        if settings.startsWithBell || settings.endsWithBell {
            lines.append("Bell sound: \(settings.bellSound.name)")
        }
        return lines
    }

    private static func onOrOff(_ isOn: Bool) -> String { isOn ? "On" : "Off" }

    /// The kind of output. Its own name often has the owner's name in it.
    private static func name(of port: AVAudioSession.Port) -> String {
        switch port {
        case .bluetoothA2DP, .bluetoothLE, .bluetoothHFP: "Bluetooth"
        case .headphones: "Wired headphones"
        case .usbAudio: "USB"
        case .builtInSpeaker: "Built-in speaker"
        case .airPlay: "AirPlay"
        case .carAudio: "Car"
        default: port.rawValue
        }
    }

    /// Encodes everything but plain letters and digits. `URLComponents` would
    /// leave "+" alone, and some email apps read that as a space.
    private static func encoded(_ text: String) -> String {
        let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        return text.replacing("\n", with: "\r\n").addingPercentEncoding(withAllowedCharacters: plain) ?? ""
    }
}
