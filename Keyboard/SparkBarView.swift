import FlintKit
import SwiftUI

// MARK: - Canonical SparkMark Helper (from Brand lane in FlintKit)

struct KeyboardSparkIcon: View {
    var height: CGFloat
    var color: Color

    var body: some View {
        SparkMark(insetToVisualBounds: true)
            .fill(color)
            .frame(width: height * SparkMark.visualAspectRatio, height: height)
            .accessibilityHidden(true)
    }
}

// MARK: - Press Styles (Visible in Screen Recordings)

/// Moment 1 t = 0.00: Thumb lands on the spark; button scales to 0.94.
struct SparkStrikeButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1.0)
            .brightness(configuration.isPressed ? (colorScheme == .dark ? 0.06 : -0.06) : 0)
            .animation(.easeOut(duration: 0.09), value: configuration.isPressed)
    }
}

/// Crisp pressed state for spark-bar chips (starters, recents, copied, undo).
struct SparkChipPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1.0)
            .opacity(configuration.isPressed ? 0.80 : 1.0)
            .brightness(configuration.isPressed ? (colorScheme == .dark ? 0.06 : -0.04) : 0)
            .animation(.easeOut(duration: 0.09), value: configuration.isPressed)
    }
}

// MARK: - Quoted Draft With Moment 1 Orange Strike Line

/// Renders the quoted draft (`“dinner saturday?”`). During Moment 1 (0.00 -> 0.25s), a 2pt
/// Flint-orange line sweeps left-to-right underneath it while letters behind the line drop to
/// tertiary grey.
private struct StrikeableDraftView: View {
    let text: String
    let strikeProgress: CGFloat

    private var quoted: String {
        "“\(text)”"
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            ZStack(alignment: .leading) {
                // Burned layer (tertiary grey) revealed behind the sweeping line.
                Text(quoted)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(FlintTheme.labelTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                // Unburned layer (primary label) masked to the right of `strikeProgress`.
                Text(quoted)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(FlintTheme.labelPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .mask(
                        GeometryReader { geo in
                            let clamped = min(max(strikeProgress, 0), 1)
                            let startX = geo.size.width * clamped
                            Rectangle()
                                .frame(width: max(0, geo.size.width - startX), height: geo.size.height + 4)
                                .offset(x: startX, y: -2)
                        }
                    )
            }
            .padding(.bottom, 3)

            // The 2pt Flint-orange strike line running under the quoted draft.
            if strikeProgress > 0.001 {
                GeometryReader { geo in
                    let clamped = min(max(strikeProgress, 0), 1)
                    Rectangle()
                        .fill(Brand.spark)
                        .frame(width: geo.size.width * clamped, height: 2)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
                .allowsHitTesting(false)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - SwiftUI Spark Bar (Compact Top Bar, Suggestion-Bar Height)

struct SparkBarView: View {
    @Bindable var model: KeyboardChromeModel
    let onPickWord: (KeyboardSuggestion) -> Void
    let onTapCopiedChip: () -> Void
    let onClearCopied: () -> Void
    let onTapSpark: () -> Void
    let onTapStarter: (KeyboardStarter) -> Void
    let onTapUndo: () -> Void
    let onToggleRecents: () -> Void
    let onTapRecent: (FlintCard) -> Void
    let onDismissPrivacyLine: () -> Void

    @State private var fullAccessPulse = false

    private var cleanDraft: String {
        model.draftPreview
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasInput: Bool {
        !cleanDraft.isEmpty || (model.quotedText?.isEmpty == false)
    }

    private var chipFill: Color {
        model.isDark ? Color.white.opacity(0.14) : Color.white.opacity(0.82)
    }

    private var chipBorder: Color {
        model.isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)
    }

    var body: some View {
        HStack(spacing: 8) {
            leftContent
                .frame(maxWidth: .infinity, alignment: .leading)

            sparkButton
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, model.isDark ? .dark : .light)
    }

    @ViewBuilder
    private var leftContent: some View {
        if model.isExpanded && !model.isStriking {
            // Release the hidden chip scroll views and draft masks after the strike.
            Color.clear
        } else if !model.hasFullAccess && !hasInput && !model.suggestions.contains(where: { $0.willAutoReplace }) {
            fullAccessBanner
        } else if model.showingRecentsStrip && !model.recentCards.isEmpty {
            recentsStrip
        } else if model.showUndoChip {
            undoRow
        } else if !hasInput && model.showFirstRunPrivacyLine {
            firstRunPrivacyRow
        } else if !model.isStriking && model.quotedText == nil && !model.suggestions.isEmpty &&
                    (hasInput || model.suggestions.contains { $0.kind == .swiped || $0.willAutoReplace }) {
            HStack(spacing: 0) {
                if model.hasFullAccess && model.pasteboardHasStrings {
                    Button(action: onTapCopiedChip) {
                        Image(systemName: "doc.on.clipboard").frame(width: 44, height: 44)
                    }
                    .buttonStyle(SparkChipPressStyle())
                    .accessibilityLabel("Attach copied message")
                }
                WordStrip(words: model.suggestions, isDark: model.isDark, pick: onPickWord)
            }
        } else if hasInput || model.pasteboardHasStrings {
            draftAndCopiedRow
        } else {
            startersAndClockRow
        }
    }

    // MARK: - Full Access Notice

    private var fullAccessBanner: some View {
        HStack(spacing: 5) {
            Image(systemName: "lock.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(fullAccessPulse ? Brand.spark : FlintTheme.labelSecondary)
            Text("Allow Full Access in Settings to use Flint")
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(fullAccessPulse ? FlintTheme.labelPrimary : FlintTheme.labelSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .animation(.easeOut(duration: 0.18), value: fullAccessPulse)
    }

    // MARK: - First-Run Privacy Line (§2.2)

    private var firstRunPrivacyRow: some View {
        Button(action: onDismissPrivacyLine) {
            Text("Flint reads your draft only when you tap the spark.")
                .font(.system(size: 12.5, weight: .regular))
                .foregroundStyle(FlintTheme.labelSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(SparkChipPressStyle())
        .accessibilityLabel("Flint reads your draft only when you tap the spark. Tap to see quick starters.")
    }

    // MARK: - Undo Row (10s After Returning to Keys With Mirrored Reply)

    private var undoRow: some View {
        HStack(spacing: 7) {
            Button(action: onTapUndo) {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Undo")
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(Brand.spark)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule(style: .continuous)
                        .fill(model.isDark ? FlintTheme.accentSoft : Color.white.opacity(0.90))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(FlintTheme.accentStroke, lineWidth: 0.85)
                )
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(SparkChipPressStyle())
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(2)
            .accessibilityLabel("Undo Flint reply and restore original draft")

            if !cleanDraft.isEmpty {
                StrikeableDraftView(text: cleanDraft, strikeProgress: model.strikeDraftProgress)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(0)
            }
        }
    }

    // MARK: - Quoted Draft + Copied Message Chip (§2.2)

    private var draftAndCopiedRow: some View {
        HStack(spacing: 6) {
            if let quoted = model.quotedText, !quoted.isEmpty {
                activeCopiedChip(quoted)
            } else if model.pasteboardHasStrings {
                unloadedCopiedChip
            }

            if !cleanDraft.isEmpty {
                StrikeableDraftView(text: cleanDraft, strikeProgress: model.strikeDraftProgress)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(0)
            } else if model.quotedText == nil && model.pasteboardHasStrings {
                // Pasteboard has text but draft is empty: keep starters and recents accessible beside the Copied chip.
                compactStarterHint
            }
        }
    }

    private var compactStarterHint: some View {
        starterStrip(compact: true)
    }

    /// Never reads pasteboard contents until explicitly tapped.
    private var unloadedCopiedChip: some View {
        Button(action: onTapCopiedChip) {
            HStack(spacing: 4) {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 11, weight: .medium))
                Text("Copied")
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(FlintTheme.labelPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule(style: .continuous).fill(chipFill))
            .overlay(Capsule(style: .continuous).strokeBorder(chipBorder, lineWidth: 0.5))
            .fixedSize(horizontal: true, vertical: false)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(SparkChipPressStyle())
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(2)
        .accessibilityLabel("Attach copied message")
    }

    /// Shows the first 40 characters of the copied message once tapped (love-plan §2.2).
    private func activeCopiedChip(_ text: String) -> some View {
        let compact = text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let preview40 = compact.count > 40 ? String(compact.prefix(40)) + "…" : compact

        return HStack(spacing: 4) {
            Text("“\(preview40)”")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Brand.spark)
                .lineLimit(1)
                .truncationMode(.tail)

            Button(action: onClearCopied) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13.5))
                    .foregroundStyle(Brand.spark.opacity(0.8))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SparkChipPressStyle())
            .accessibilityLabel("Remove copied message")
        }
        .padding(.leading, 9)
        .background(
            Capsule(style: .continuous)
                .fill(model.isDark ? FlintTheme.accentSoft : Color.white.opacity(0.88))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(FlintTheme.accentStroke, lineWidth: 0.85)
        )
        .frame(minWidth: cleanDraft.isEmpty ? nil : 120, maxWidth: cleanDraft.isEmpty ? .infinity : 176, alignment: .leading)
        .overlay(alignment: .bottomLeading) {
            if cleanDraft.isEmpty && model.strikeDraftProgress > 0.001 {
                GeometryReader { geo in
                    let clamped = min(max(model.strikeDraftProgress, 0), 1)
                    Rectangle()
                        .fill(Brand.spark)
                        .frame(width: geo.size.width * clamped, height: 2)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
                .allowsHitTesting(false)
            }
        }
        .layoutPriority(2)
    }

    // MARK: - Instant Starter Chips + Recents Clock Chip (§2.4 & §2.8)

    private var startersAndClockRow: some View {
        starterStrip(compact: false)
    }

    private func starterStrip(compact: Bool) -> some View {
        HStack(spacing: 0) {
            WordStrip(words: KeyboardStarter.allCases.map {
                KeyboardSuggestion(displayText: $0.label, replacement: $0.rawValue, kind: .secondary)
            }, isDark: model.isDark) { word in
                if let starter = KeyboardStarter(rawValue: word.replacement) { onTapStarter(starter) }
            }
            .frame(minWidth: compact ? 175 : 200, maxWidth: .infinity, minHeight: 44)
            if !model.recentCards.isEmpty { clockChip }
        }
    }

    private var clockChip: some View {
        Button(action: onToggleRecents) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(FlintTheme.labelPrimary)
                .frame(width: 30, height: 28)
                .background(Capsule(style: .continuous).fill(chipFill))
                .overlay(Capsule(style: .continuous).strokeBorder(chipBorder, lineWidth: 0.5))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SparkChipPressStyle())
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("Recent Flint screens")
    }

    // MARK: - Recents Horizontal Strip (§2.8)

    private var recentsStrip: some View {
        HStack(spacing: 6) {
            Button(action: onToggleRecents) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(FlintTheme.labelSecondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(chipFill))
                    .overlay(Circle().strokeBorder(chipBorder, lineWidth: 0.5))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SparkChipPressStyle())
            .accessibilityLabel("Close recents")

            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Array(model.recentCards.prefix(3).enumerated()), id: \.offset) { _, card in
                        Button {
                            onTapRecent(card)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "clock")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(Brand.spark)
                                Text(card.title)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(FlintTheme.labelPrimary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule(style: .continuous).fill(chipFill))
                            .overlay(Capsule(style: .continuous).strokeBorder(chipBorder, lineWidth: 0.5))
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(SparkChipPressStyle())
                    }
                }
            }
            .scrollIndicators(.hidden)
            .withoutKeyboardScrollEffects()
        }
    }

    // MARK: - Spark Button (Moment 1 t = 0.00 -> scales to 0.94)

    private var sparkButton: some View {
        let enabled = model.hasFullAccess
        let showWordmark = !enabled && !hasInput

        return Button {
            if enabled {
                onTapSpark()
            } else {
                fullAccessPulse = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                    fullAccessPulse = false
                }
            }
        } label: {
            HStack(spacing: 5) {
                KeyboardSparkIcon(
                    height: 17,
                    color: enabled ? Brand.onSpark : FlintTheme.labelSecondary
                )

                if showWordmark {
                    Text("Flint")
                        .font(.system(size: 17, weight: .bold))
                        .tracking(17 * Brand.wordmarkTrackingRatio)
                        .foregroundStyle(enabled ? Brand.onSpark : FlintTheme.labelSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, showWordmark ? 11 : 12)
            .frame(minWidth: 38, minHeight: 30)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        enabled
                            ? Brand.spark
                            : (model.isDark ? Color.white.opacity(0.13) : Color.black.opacity(0.08))
                    )
            )
            .fixedSize(horizontal: true, vertical: false)
            .frame(minWidth: 44, minHeight: 44, alignment: .center)
            .contentShape(Rectangle())
        }
        .buttonStyle(SparkStrikeButtonStyle())
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(enabled ? "Open Flint" : "Flint requires Full Access")
    }
}

private extension View {
    @ViewBuilder
    func withoutKeyboardScrollEffects() -> some View {
        if #available(iOS 26, *) {
            scrollEdgeEffectHidden()
        } else {
            self
        }
    }
}

private struct WordStrip: UIViewRepresentable {
    let words: [KeyboardSuggestion]
    let isDark: Bool
    let pick: (KeyboardSuggestion) -> Void

    func makeUIView(context: Context) -> KeyboardStripView { KeyboardStripView() }
    func updateUIView(_ view: KeyboardStripView, context: Context) {
        view.palette = FullKeyboardPalette(isDark: isDark)
        view.onSelectSuggestion = pick
        view.appleBar = true
        view.pillInset = 3
        view.chipHeight = 38
        view.dividerBesideHex = true
        view.update(words)
        view.appearing = false
    }
}
