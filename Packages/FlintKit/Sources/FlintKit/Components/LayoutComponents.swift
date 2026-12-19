import OpenUI
import SwiftUI

// MARK: - Enums

enum FlintSpacing: String, OpenUIChoice {
    case xs
    case sm
    case md
    case lg

    var points: CGFloat {
        switch self {
        case .xs: return FlintTheme.Spacing.xs
        case .sm: return FlintTheme.Spacing.sm
        case .md: return FlintTheme.Spacing.md
        case .lg: return FlintTheme.Spacing.lg
        }
    }
}

enum FlintRowAlign: String, OpenUIChoice {
    case top
    case center
    case bottom

    var verticalAlignment: VerticalAlignment {
        switch self {
        case .top: return .top
        case .center: return .center
        case .bottom: return .bottom
        }
    }
}

enum FlintTextStyle: String, OpenUIChoice {
    case title
    case headline
    case body
    case muted
    case accent
}

// MARK: - Screen (Root)

/// Root container for every Flint keyboard screen. Put concise header title, body components, and end with one Reply child (pinned at the bottom).
@OpenUIComponent
struct Screen: View {
    var title: String
    var children: OpenUIChildren
    var subtitle: String?

    @Environment(\.flintBridge) private var bridge
    @Environment(\.openUIIsStreaming) private var isStreaming
    @Environment(\.flintExpectedBodySlotCount) private var expectedBodySlots
    @Environment(\.flintReserveSourceFooter) private var reserveSourceFooter

    private var bodyChildren: [OpenUIEntry] {
        children.filter { entry in
            if case .child(let child) = entry, child.typeName == "Reply" {
                return false
            }
            return true
        }
    }

    private var pinnedReply: OpenUIEntry? {
        children.last { entry in
            if case .child(let child) = entry, child.typeName == "Reply" {
                return true
            }
            return false
        }
    }

    private var remainingSkeletonSlotIndices: Range<Int> {
        let target = max(1, min(3, expectedBodySlots))
        let filled = bodyChildren.count
        guard isStreaming, filled < target else { return 0..<0 }
        return filled..<target
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 8) {
                    header
                        .padding(.horizontal, FlintTheme.Spacing.canvasInset)

                    ForEach(bodyChildren.indices, id: \.self) { index in
                        let entry = bodyChildren[index]
                        if isRail(entry) {
                            // Rails own their own skeleton-to-card hand-off so they never blink out on mount.
                            entry
                        } else if isEdgeToEdge(entry) {
                            entry
                                .flintStreamingReveal(staggerIndex: index)
                        } else {
                            entry
                                .padding(.horizontal, FlintTheme.Spacing.canvasInset)
                                .flintStreamingReveal(staggerIndex: index)
                        }
                    }

                    ForEach(remainingSkeletonSlotIndices, id: \.self) { slot in
                        FlintSkeletonSlots.bodySlot(at: slot)
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let pinnedReply {
                pinnedReply
                    .environment(\.flintInsidePinnedDock, true)
                    .flintStreamingReveal()
            } else if isStreaming {
                FlintSkeletonSlots.replyDockSlot(reserveSourceFooter: reserveSourceFooter)
            }
        }
        .background(FlintTheme.canvasBackground)
        .onAppear {
            bridge?.markScreenMounted()
        }
        .onChange(of: title, initial: true) { _, newTitle in
            bridge?.updateScreen(title: newTitle, subtitle: subtitle)
        }
        .onChange(of: subtitle) { _, newSubtitle in
            bridge?.updateScreen(title: title, subtitle: newSubtitle)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(FlintTheme.Typography.screenTitle)
                .tracking(-0.2)
                .foregroundStyle(FlintTheme.labelPrimary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            if let subtitle, !subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(subtitle)
                    .font(FlintTheme.Typography.screenSubtitle)
                    .foregroundStyle(FlintTheme.labelSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func isRail(_ entry: OpenUIEntry) -> Bool {
        guard case .child(let child) = entry else { return false }
        return child.typeName == "PlaceRail" || child.typeName == "OptionRail"
    }

    private func isEdgeToEdge(_ entry: OpenUIEntry) -> Bool {
        guard case .child(let child) = entry else { return false }
        return child.typeName == "PlaceRail"
            || child.typeName == "OptionRail"
            || child.typeName == "TimePicker"
            || child.typeName == "Nudges"
    }
}

// MARK: - Stack

/// Vertical group of components. Set card to true to wrap children in an Apple grouped card surface.
@OpenUIComponent
struct Stack: View {
    var children: OpenUIChildren
    var spacing: FlintSpacing = .md
    var card: Bool = false

    var body: some View {
        let stack = VStack(alignment: .leading, spacing: spacing.points) {
            ForEach(children.indices, id: \.self) { index in
                children[index]
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        if card {
            stack.flintCard()
        } else {
            stack
        }
    }
}

// MARK: - Row

/// Horizontal row of components with balanced spacing.
@OpenUIComponent
struct Row: View {
    var children: OpenUIChildren
    var spacing: FlintSpacing = .sm
    var align: FlintRowAlign = .center

    var body: some View {
        HStack(alignment: align.verticalAlignment, spacing: spacing.points) {
            ForEach(children.indices, id: \.self) { index in
                children[index]
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Text

/// Plain text line. style: title, headline, body (default), muted, or accent.
@OpenUIName("Text")
@OpenUIComponent
struct FlintText: View {
    var text: String
    var style: FlintTextStyle = .body

    var body: some View {
        SwiftUI.Text(text)
            .font(font)
            .foregroundStyle(foreground)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var font: Font {
        switch style {
        case .title: return FlintTheme.Typography.screenTitle
        case .headline: return FlintTheme.Typography.cardTitle
        case .body: return FlintTheme.Typography.body
        case .muted: return FlintTheme.Typography.meta
        case .accent: return FlintTheme.Typography.bodyMedium
        }
    }

    private var foreground: Color {
        switch style {
        case .title, .headline, .body: return FlintTheme.labelPrimary
        case .muted: return FlintTheme.labelSecondary
        case .accent: return FlintTheme.accentText
        }
    }
}

// MARK: - Caption

/// Compact section label with optional right-aligned detail (e.g. Caption("Time", "Saturday")).
@OpenUIComponent
struct Caption: View {
    var text: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: FlintTheme.Spacing.sm) {
            SwiftUI.Text(text)
                .font(FlintTheme.Typography.sectionHeader)
                .foregroundStyle(FlintTheme.labelSecondary)

            Spacer(minLength: FlintTheme.Spacing.xs)

            if let trailing, !trailing.isEmpty {
                SwiftUI.Text(trailing)
                    .font(FlintTheme.Typography.caption)
                    .foregroundStyle(FlintTheme.labelTertiary)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }
}
