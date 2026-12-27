//
//  SheetStyle.swift
//  BinaryStar
//

import SwiftUI

// What the Layers and Favorites sheets have in common.

extension TonePair {
    /// Such as "Left 200 · Right 206", with each ear in its own color.
    var coloredText: Text {
        Text("\(Text(leftText).foregroundStyle(.leftEar)) · \(Text(rightText).foregroundStyle(.rightEar))")
    }
}

extension View {
    /// Before iOS 26, toolbar text uses the accent color, which is too dim
    /// against a sheet. Later versions already draw it in white.
    @ViewBuilder func sheetToolbarTint() -> some View {
        if #available(iOS 26, *) { self } else { tint(.primary) }
    }
}

/// Has VoiceOver say something, such as what a button just did.
func announce(_ text: String) {
    var announcement = AttributedString(text)
    // Keeps VoiceOver from cutting it off to describe the sheet as an alert
    // closes, or as the button that was tapped goes away.
    announcement.accessibilitySpeechAnnouncementPriority = .high
    AccessibilityNotification.Announcement(announcement).post()
}
