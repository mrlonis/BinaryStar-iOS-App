//
//  EmailSupportButton.swift
//  BinaryStar
//

import AVFAudio
import SwiftUI

/// Opens an email with the details of the device and the sound filled in.
///
/// The sheet that holds it also needs `emailSupportAlert`.
struct EmailSupportButton: View {
    let player: Player
    /// Becomes true if there's no email app to open.
    @Binding var isShowingAlert: Bool

    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            // Gathered only now, and not kept.
            openURL(SupportEmail(device: .current, settings: player.settings).url) { accepted in
                if !accepted { isShowingAlert = true }
            }
        } label: {
            LinkRowLabel(title: "Email Support", symbol: "envelope")
        }
        .linkRowStyle()
        .accessibilityAddTraits(.isLink)
    }
}

extension View {
    /// Says that no email app could be opened. Goes on the content of the sheet
    /// and not on the row, which a list can remove.
    func emailSupportAlert(isPresented: Binding<Bool>) -> some View {
        alert("Can’t open an email app", isPresented: isPresented) {
            Button("Copy Address") { UIPasteboard.general.string = SupportEmail.address }
            Button("OK", role: .cancel) {}
        } message: {
            Text("You can write to \(SupportEmail.address) from any email app.")
        }
    }
}

private extension SupportEmail.Device {
    /// Only reads from the audio session, because activating or configuring it
    /// could interrupt what's playing.
    @MainActor static var current: Self {
        let session = AVAudioSession.sharedInstance()
        let outputs = session.currentRoute.outputs
        return Self(
            model: modelCode,
            systemName: UIDevice.current.systemName,
            systemVersion: UIDevice.current.systemVersion,
            appVersion: Bundle.main.version,
            appBuild: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "",
            outputs: outputs.map(\.portType),
            sampleRate: session.sampleRate,
            isSpatialAudioOn: outputs.contains(where: \.isSpatialAudioEnabled),
            isMonoAudioOn: UIAccessibility.isMonoAudioEnabled
        )
    }

    /// `UIDevice.model` only says "iPhone" or "iPad".
    private static var modelCode: String {
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
}
