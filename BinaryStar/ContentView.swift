//
//  ContentView.swift
//  BinaryStar
//
//  Created by Matthew Lonis on 12/22/26.
//

import SwiftUI

struct ContentView: View {
    @Bindable var player: Player
    let favorites: Favorites
    let ageCheck: AgeCheck

    static let margin = 24.0
    /// The widest that the controls get.
    private static let controlsWidth = 560.0
    private static let verticalPadding = 8.0
    private static let spacing = 12.0

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// What the rows have room for. Nil until they've been measured.
    @State private var measuredFit: ScreenLayout.Fit?
    /// Kept here, so that the waves go on from the same place in another layout.
    @State private var waveScroller = WaveDisplay.Scroller()
    /// Not private, so that tests can begin with a sheet open.
    @State var openSheet: Sheet?
    /// True until a sheet has finished closing. An alert shown before that gets lost.
    @State private var isBehindSheet = false

    enum Sheet: Identifiable, CaseIterable {
        case favorites, layers, timer, settings
        var id: Self { self }
    }

    /// Whether iOS can show a sheet of its own without hiding or losing one of the app's.
    private var isInFront: Bool {
        scenePhase == .active && openSheet == nil && !isBehindSheet && !player.isShowingAudioAlert
    }

    /// Anyone who chose larger text should get it, so those sizes scroll instead.
    private var canCompact: Bool { dynamicTypeSize <= .large }

    var body: some View {
        GeometryReader { screen in
            let safeArea = screen.safeAreaInsets
            let window = CGSize(
                width: screen.size.width + safeArea.leading + safeArea.trailing,
                height: screen.size.height + safeArea.top + safeArea.bottom
            )
            let layout = ScreenLayout(window: window, textSize: dynamicTypeSize)
            let isSideBySide = layout.isSideBySide
            let panel = Panel(window: window, safeArea: safeArea)
            let controls = WindowControls(over: screen)
            let fit = fit(in: layout)
            // Always measured with the largest Play button. Otherwise shrinking
            // the button would make room for it to grow back.
            let height = screen.size.height - controls.top
                - layout.largestFit.playSize - 4 * Self.verticalPadding

            // One scroll view for every layout, and always with the controls in it.
            // Otherwise, a change of layout would close the alert for typing a
            // frequency, and lose what was typed.
            ScrollView {
                rows(in: layout, fit: fit, filling: isSideBySide ? panel.contentHeight : height)
                    .onGeometryChange(for: ScreenLayout.Fit?.self) {
                        isSideBySide ? nil : layout.fit(overflow: $0.size.height - height)
                    } action: {
                        if let new = $0 { measuredFit = new }
                    }
                    .frame(minHeight: isSideBySide ? panel.contentHeight : nil)
                    .padding(.horizontal, isSideBySide ? Panel.padding : Self.margin)
                    .padding(.vertical, isSideBySide ? Panel.padding : Self.verticalPadding)
            }
            .scrollBounceBehavior(.basedOnSize)
            // Keeps the scroll bar off the panel's round corners.
            .contentMargins(.vertical, isSideBySide ? Panel.cornerRadius : nil, for: .scrollIndicators)
            // It would blur the panel's top edge.
            .statusBarBlurHidden(isSideBySide)
            .safeAreaPadding(.top, isSideBySide ? 0 : controls.top)
            // Stays in reach at every text size while the rest scrolls.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !isSideBySide { playBar(in: layout, fit: fit) }
            }
            .background {
                if isSideBySide {
                    RoundedRectangle(cornerRadius: Panel.cornerRadius, style: .continuous).fill(.panel)
                }
            }
            // A scroll view also draws in the safe area, which is outside of the panel.
            .clipShape(PanelClip(isOn: isSideBySide))
            .padding(isSideBySide ? panel.margins : EdgeInsets())
            .overlay(alignment: .topLeading) {
                if isSideBySide {
                    leftSide(in: layout, fit: fit, filling: height)
                        .padding(.top, controls.top)
                        .frame(width: panel.margins.leading, height: screen.size.height, alignment: .top)
                        // VoiceOver reads it before the panel.
                        .accessibilityElement(children: .contain)
                        .accessibilitySortPriority(1)
                }
            }
        }
        // Typing happens in an alert, so the waves needn't shrink for the keyboard.
        .ignoresSafeArea(.keyboard)
        .background(.black)
        .preferredColorScheme(.dark)
        .audioAlert(for: player, isInFront: !isBehindSheet && !ageCheck.isAsking)
        .onChange(of: openSheet, initial: true) {
            if openSheet != nil { isBehindSheet = true }
        }
        .sheet(item: $openSheet) {
            isBehindSheet = openSheet != nil
        } content: { sheet in
            Group {
                switch sheet {
                case .favorites: FavoritesList(player: player, favorites: favorites)
                case .layers: LayersSheet(player: player)
                case .timer: TimerSheet(player: player)
                case .settings: SettingsSheet(player: player)
                }
            }
            .audioAlert(for: player, isInFront: openSheet != nil && !ageCheck.isAsking)
        }
        .ageCheck(ageCheck, canAsk: isInFront)
        // Catches anything that changed while the app was suspended.
        .onChange(of: scenePhase) {
            guard scenePhase == .active else { return }
            player.refreshHints()
            player.refreshHealthPermission()
        }
    }

    private func fit(in layout: ScreenLayout) -> ScreenLayout.Fit {
        let fit = measuredFit ?? layout.largestFit
        if fit == .compact, !canCompact, !layout.isSideBySide { return .regular }
        return fit == .large ? layout.largestFit : fit
    }

    /// Where the panel goes in a side by side layout, from the edges of the safe area.
    private struct Panel {
        nonisolated static let cornerRadius = 28.0
        static let padding = 32.0

        /// Outside of it. Its left edge is where the left side ends.
        let margins: EdgeInsets
        /// What the controls have to fill.
        let contentHeight: Double

        init(window: CGSize, safeArea: EdgeInsets) {
            let margin = ScreenLayout.panelMargin
            // The unfolded iPhone Duo has its clock on that side.
            let trailing = max(margin, safeArea.trailing)
            margins = EdgeInsets(
                top: margin - safeArea.top,
                leading: window.width - safeArea.leading - trailing - ScreenLayout.panelWidth(inWindow: window.width),
                bottom: margin - safeArea.bottom,
                trailing: trailing - safeArea.trailing
            )
            contentHeight = max(window.height - 2 * margin - 2 * Self.padding, 0)
        }
    }

    /// The outline of the panel, or nothing that cuts anything off. A shape for both
    /// keeps the scroll view the same view in every layout.
    private nonisolated struct PanelClip: Shape {
        let isOn: Bool

        func path(in rect: CGRect) -> Path {
            isOn
                ? Path(roundedRect: rect, cornerRadius: Panel.cornerRadius, style: .continuous)
                : Path(rect.insetBy(dx: -10_000, dy: -10_000))
        }
    }

    /// The rows that scroll: all of them, or only the controls when the rest is beside them.
    ///
    /// The waves grow into spare height, and then the rows move apart. When even
    /// the smallest waves don't fit, larger windows go back to a phone's sizes.
    /// When those don't fit, the spacing, the beat text, and the Play button shrink
    /// a little, and the waves lose their labels if that still isn't enough.
    private func rows(in layout: ScreenLayout, fit: ScreenLayout.Fit, filling height: CGFloat) -> some View {
        let largest = layout.largestFit.playSize
        // In the panel, nothing can shrink, and the Play button is somewhere else.
        let isPanel = layout.isSideBySide
        return GrowingStack(
            spacing: Self.spacing,
            maxSpacing: layout.isPhone ? nil : 28,
            height: height,
            medium: layout.isPhone || isPanel ? nil : mediumFit(from: largest),
            compact: canCompact && !isPanel ? compactFit(from: largest) : nil
        ) {
            if !isPanel { beatAndWaves(in: layout) }
            controls(isCompact: fit == .compact && !isPanel)
        }
    }

    private func mediumFit(from playSize: Double) -> GrowingStack.Compact {
        .init(spacing: Self.spacing, extraHeight: playSize - PlayButton.regularSize)
    }

    private func compactFit(from playSize: Double) -> GrowingStack.Compact {
        .init(spacing: 8, extraHeight: playSize - PlayButton.compactSize)
    }

    private func leftSide(in layout: ScreenLayout, fit: ScreenLayout.Fit, filling height: CGFloat) -> some View {
        let largest = layout.largestFit.playSize
        return VStack(spacing: 0) {
            // It can't scroll, so here larger text is compacted too. With no limit on the
            // spacing, the waves are midway between the beat and the Play button.
            GrowingStack(
                spacing: Self.spacing,
                maxSpacing: .infinity,
                height: height,
                medium: mediumFit(from: largest),
                compact: compactFit(from: largest)
            ) {
                beatAndWaves(in: layout)
            }
                .onGeometryChange(for: ScreenLayout.Fit.self) {
                    layout.fit(overflow: $0.size.height - height)
                } action: {
                    measuredFit = $0
                }
                .padding(.horizontal, Self.margin)
                .padding(.vertical, Self.verticalPadding)
            Spacer(minLength: 0)
            playBar(in: layout, fit: fit)
        }
    }

    private func playBar(in layout: ScreenLayout, fit: ScreenLayout.Fit) -> some View {
        PlayButton(isPlaying: player.isPlaying, size: fit.playSize, action: player.togglePlayback)
            .frame(maxWidth: .infinity)
            // Beside the Play button, below the star. As an overlay, it can't
            // move the button or make the bar taller.
            .overlay(alignment: .trailing) {
                SettingsButton { openSheet = .settings }
                    .padding(.trailing, layout.buttonMargin)
            }
            .padding(.vertical, Self.verticalPadding)
            .background(.black)
    }

    @ViewBuilder private func beatAndWaves(in layout: ScreenLayout) -> some View {
        beatRow(in: layout)

        WaveDisplay(
            traces: WaveTraces(left: player.liveTones.left, right: player.liveTones.right),
            isPlaying: player.isPlaying,
            heights: layout.waveHeights,
            scroller: waveScroller
        )
        .padding(.horizontal, -Self.margin)
    }

    private func controls(isCompact: Bool) -> some View {
        Group {
            FrequencySelector(title: "Left ear", color: .leftEar, frequency: $player.settings.leftFrequency)
            FrequencySelector(title: "Right ear", color: .rightEar, frequency: $player.settings.rightFrequency)
            ToneSlider(volume: $player.settings.toneVolume)
            NoiseSlider(
                type: $player.settings.noiseType,
                level: $player.settings.noiseLevel,
                isCompact: isCompact
            )
            TimerControl(player: player) { openSheet = .timer }

            ForEach(player.hints, id: \.self) { hint in
                note(hint.message, symbol: hint == .monoAudio ? "ear" : "headphones")
            }
        }
        // Keeps text from being cut short when space is tight.
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: Self.controlsWidth)
        .frame(maxWidth: .infinity)
    }

    /// The buttons float beside the number, so that they add no height. At the
    /// largest text sizes there's no room beside it, so they go above.
    @ViewBuilder private func beatRow(in layout: ScreenLayout) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 0) {
                HStack {
                    layers(in: layout)
                    Spacer()
                    star(in: layout)
                }
                BeatReadout(beats: player.beats, canBeLarge: !layout.isPhone)
            }
        } else {
            BeatReadout(
                beats: player.beats,
                numberInset: layout.buttonMargin + TapTarget.minimumSize - Self.margin,
                canBeLarge: !layout.isPhone
            )
            .overlay(alignment: Alignment(horizontal: .leading, vertical: .beatNumber)) { layers(in: layout) }
            .overlay(alignment: Alignment(horizontal: .trailing, vertical: .beatNumber)) { star(in: layout) }
        }
    }

    private func layers(in layout: ScreenLayout) -> some View {
        // The settings, as in the sheet, which shows the same warnings.
        LayersButton(
            count: player.settings.extraTones.count,
            hasCloseTones: player.settings.hasAnyCloseTones
        ) {
            openSheet = .layers
        }
        .padding(.leading, layout.buttonMargin - Self.margin)
    }

    private func star(in layout: ScreenLayout) -> some View {
        // The settings, not the live tones, which drift during an ease-in and a
        // Wake ending.
        FavoritesButton(savedName: favorites.match(for: player.settings.sound)?.name) {
            openSheet = .favorites
        }
        .padding(.trailing, layout.buttonMargin - Self.margin)
    }

    private func note(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension View {
    /// Hides what iOS 26 draws where a scroll view reaches under the status bar.
    @ViewBuilder func statusBarBlurHidden(_ isHidden: Bool) -> some View {
        if #available(iOS 26, *) { scrollEdgeEffectHidden(isHidden, for: .top) } else { self }
    }
}

#Preview {
    ContentView(player: Player(), favorites: Favorites(), ageCheck: AgeCheck())
}
