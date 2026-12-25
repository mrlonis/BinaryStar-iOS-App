//
//  FavoritesList.swift
//  BinaryStar
//

import Combine
import SwiftUI

/// Saves the current sound, and brings back, renames, reorders, or deletes saved ones.
struct FavoritesList: View {
    let player: Player
    let favorites: Favorites

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var editMode = EditMode.inactive
    @State private var isNaming = false
    /// The favorite to rename. Nil when saving a new one.
    @State private var renaming: Favorite?
    @State private var typedName = ""

    private var sound: Sound { player.settings.sound }
    private var match: Favorite? { favorites.match(for: sound) }
    private var isEditing: Bool { editMode.isEditing }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    saveRow
                        .disabled(isEditing)
                        .opacity(isEditing ? 0.4 : 1)
                }
                Section {
                    ForEach(favorites.all) { favorite in
                        row(for: favorite)
                    }
                    .onDelete { $0.map { favorites.all[$0] }.forEach(delete) }
                    .onMove(perform: favorites.move)

                    if favorites.all.isEmpty {
                        ContentUnavailableView(
                            "No favorites yet",
                            systemImage: "star",
                            description: Text("Save the tones and noise you like, then come back to them here.")
                        )
                    }
                }
            }
            .navigationTitle("Favorites")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !favorites.all.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        EditButton().sheetToolbarTint()
                    }
                }
                if !isEditing {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Close") { dismiss() }.sheetToolbarTint()
                    }
                }
            }
            .environment(\.editMode, $editMode)
        }
        .preferredColorScheme(.dark)
        .alert(renaming == nil ? "Save favorite" : "Rename favorite", isPresented: $isNaming) {
            TextField("Name", text: $typedName)
            Button("Cancel", role: .cancel) {}
            Button("Save", action: saveName)
        } message: {
            Text((renaming?.sound ?? sound).text)
        }
        // Selects the whole name, so that typing replaces it. SwiftUI's own way
        // of selecting text has no effect inside an alert.
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) {
            ($0.object as? UITextField)?.selectAll(nil)
        }
    }

    // MARK: - Rows

    @ViewBuilder private var saveRow: some View {
        if let match {
            saveLabel("Current settings are saved", symbol: "star.fill") {
                Text(verbatim: "as \(match.name)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        } else {
            Button(action: nameNew) {
                saveLabel("Save current settings", symbol: "plus") { SoundText(sound: sound) }
            }
            .accessibilityLabel("Save current settings, \(sound.spokenText)")
        }
    }

    private func saveLabel(_ title: String, symbol: String, @ViewBuilder detail: () -> some View) -> some View {
        // A `Label` would wrap its text around the symbol at the largest sizes.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text(title).foregroundStyle(Color.primary)
                detail()
            }
        }
    }

    private func row(for favorite: Favorite) -> some View {
        let isMatch = favorite.sound == sound
        return Button {
            guard !isEditing else { return }
            // One assignment, so the player reacts once.
            if !isMatch { player.settings.sound = favorite.sound }
            dismiss()
        } label: {
            FavoriteRow(favorite: favorite, isMatch: isMatch)
        }
        .accessibilityLabel("\(favorite.name), \(favorite.sound.spokenText), \(favorite.sound.spokenBeatText)")
        .accessibilityAddTraits(isMatch ? .isSelected : [])
        // No full swipe, because a delete can't be undone.
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Delete", role: .destructive) { delete(favorite) }
            Button("Rename") { rename(favorite) }
        }
        // On iOS 18, a row doesn't offer its swipe actions to VoiceOver by itself.
        .accessibilityAction(named: "Rename") { rename(favorite) }
        .accessibilityAction(named: "Delete") { delete(favorite) }
    }

    // MARK: - Actions

    private func nameNew() {
        renaming = nil
        typedName = favorites.suggestedName(for: sound)
        isNaming = true
    }

    private func rename(_ favorite: Favorite) {
        renaming = favorite
        typedName = favorite.name
        isNaming = true
    }

    private func saveName() {
        if let renaming {
            favorites.rename(renaming.id, to: typedName)
        } else {
            let favorite = favorites.add(sound, name: typedName)
            announce("Saved as \(favorite.name)")
        }
    }

    private func delete(_ favorite: Favorite) {
        withAnimation(reduceMotion ? nil : .default) {
            favorites.delete(favorite.id)
            if favorites.all.isEmpty { editMode = .inactive }
        }
    }

    private func announce(_ text: String) {
        var announcement = AttributedString(text)
        // Keeps VoiceOver from cutting it off to describe the list as the alert closes.
        announcement.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(announcement).post()
    }
}

/// A favorite's name, values, and beat, with a checkmark if it's in use.
private struct FavoriteRow: View {
    let favorite: Favorite
    let isMatch: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if favorite.sound.extraPairs.isEmpty {
            // Side by side at ordinary text sizes, and stacked at large ones.
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                VStack(alignment: .leading) {
                    name
                    SoundText(sound: favorite.sound)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 12) {
                    beat
                    checkmark
                }
                .fixedSize()
            }
        } else {
            // Several beats can be too long to go beside the values.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading) {
                        // A name can wrap, so it doesn't count toward the width.
                        name.frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
                        SoundText(sound: favorite.sound).fixedSize()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    beat.fixedSize()
                    checkmark
                }
                VStack(alignment: .leading) {
                    name
                    SoundText(sound: favorite.sound)
                    HStack(spacing: 12) {
                        beat.frame(maxWidth: .infinity, alignment: .leading)
                        checkmark
                    }
                }
            }
        }
    }

    private var name: some View {
        Text(favorite.name).foregroundStyle(Color.primary)
    }

    private var beat: some View {
        Text(favorite.sound.beatText)
            .foregroundStyle(.beat)
            .monospacedDigit()
    }

    /// Always takes up its space, so that the beats line up.
    private var checkmark: some View {
        Image(systemName: "checkmark")
            .fontWeight(.semibold)
            .opacity(isMatch ? 1 : 0)
    }
}

/// A sound's values, with each ear in its own color.
///
/// One pair shares a line with the noise. Several pairs get a line each, and so
/// does the noise.
private struct SoundText: View {
    let sound: Sound

    var body: some View {
        let separator = sound.extraPairs.isEmpty ? " · " : "\n"
        let tones = sound.extraPairs.reduce(sound.pairs[0].coloredText) { text, pair in
            Text("\(text)\(separator)\(pair.coloredText)")
        }
        Text("\(tones)\(separator)\(sound.noiseText)")
            .font(.subheadline)
            .foregroundStyle(Color.secondary)
    }
}

#Preview {
    FavoritesList(player: Player(), favorites: Favorites())
}
