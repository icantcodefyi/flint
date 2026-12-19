import OpenUI
import SwiftUI

// MARK: - PlaceCard

/// Compact Apple Maps–style place card for restaurants, cafes, or venues. Tap selects it (via onSelect or enclosing PlaceRail $selected).
@OpenUIComponent
struct PlaceCard: View {
    var name: String
    var area: String?
    var rating: Double?
    var price: String?
    var openNow: Bool?
    var distance: String?
    var mapsUrl: String?
    var selected: Bool?
    var onSelect: OpenUIActionPlan?

    @Environment(\.flintPlaceRailContext) private var railContext
    @Environment(\.flintBridge) private var bridge
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isSelected: Bool {
        if let selected { return selected }
        if let railSelected = railContext?.selectedName, !railSelected.isEmpty {
            return railSelected == name
        }
        return false
    }

    private var isInRail: Bool { railContext != nil }

    var body: some View {
        Button {
            FlintHaptics.selection()
            let apply = {
                railContext?.select(name)
                onSelect?()
            }
            if reduceMotion {
                apply()
            } else {
                withAnimation(FlintTheme.Motion.snappy) { apply() }
            }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .top, spacing: 6) {
                    SwiftUI.Text(name)
                        .font(FlintTheme.Typography.cardTitle)
                        .foregroundStyle(FlintTheme.labelPrimary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isSelected ? FlintTheme.accent : FlintTheme.labelTertiary.opacity(0.65))
                }

                // Rating · Price
                HStack(spacing: 4) {
                    if let rating {
                        HStack(spacing: 2) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(FlintTheme.warning)
                            SwiftUI.Text(String(format: "%.1f", rating))
                                .font(FlintTheme.Typography.caption)
                                .monospacedDigit()
                                .foregroundStyle(FlintTheme.labelPrimary)
                        }
                    }

                    if let price, !price.isEmpty {
                        if rating != nil { dot }
                        SwiftUI.Text(price)
                            .font(FlintTheme.Typography.caption)
                            .monospacedDigit()
                            .foregroundStyle(FlintTheme.labelSecondary)
                            .lineLimit(1)
                    }
                }

                if let area, !area.isEmpty {
                    SwiftUI.Text(area)
                        .font(FlintTheme.Typography.caption)
                        .foregroundStyle(FlintTheme.labelSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                // Open status · Distance · Maps shortcut
                HStack(spacing: 6) {
                    if let openNow {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(openNow ? FlintTheme.positive : FlintTheme.destructive)
                                .frame(width: 6, height: 6)
                            SwiftUI.Text(openNow ? "Open" : "Closed")
                                .font(FlintTheme.Typography.badge)
                                .foregroundStyle(openNow ? FlintTheme.positive : FlintTheme.destructive)
                        }
                    }

                    if let distance, !distance.isEmpty {
                        if openNow != nil { dot }
                        SwiftUI.Text(distance)
                            .font(FlintTheme.Typography.badge)
                            .monospacedDigit()
                            .foregroundStyle(FlintTheme.labelTertiary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 2)

                    if let mapsUrl, let url = validWebURL(mapsUrl) {
                        Button {
                            FlintHaptics.lightTap()
                            bridge?.openURL(url)
                        } label: {
                            Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(FlintTheme.accent)
                                .frame(width: 26, height: 26)
                                .background(FlintTheme.accentSoft, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Open \(name) in Maps")
                    }
                }
            }
            .frame(width: isInRail ? 204 : nil, alignment: .leading)
            .frame(maxWidth: isInRail ? 204 : .infinity, minHeight: 84, alignment: .topLeading)
            .flintCard(selected: isSelected, radius: FlintTheme.Radius.card, padding: 10)
            .contentShape(RoundedRectangle(cornerRadius: FlintTheme.Radius.card, style: .continuous))
        }
        .buttonStyle(FlintPressButtonStyle(pressedScale: 0.98))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var dot: some View {
        SwiftUI.Text("·")
            .font(FlintTheme.Typography.caption)
            .foregroundStyle(FlintTheme.labelTertiary)
    }

    private func validWebURL(_ raw: String) -> URL? {
        guard let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http"
        else { return nil }
        return url
    }
}

// MARK: - PlaceRail

/// Horizontal snapping rail of PlaceCard items. Pass optional $selected (string) to bind the tapped place name automatically, or use @Each over a Query result.
@OpenUIComponent
struct PlaceRail: View {
    var cards: [PlaceCard]
    @OpenUIBinding var selected: String?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(cards.indices, id: \.self) { index in
                    cards[index]
                        .environment(\.flintPlaceRailContext, FlintPlaceRailContext(
                            selectedName: selected,
                            select: { name in selected = name }
                        ))
                }
            }
            .scrollTargetLayout()
            .padding(.vertical, 2)
        }
        .contentMargins(.horizontal, FlintTheme.Spacing.canvasInset, for: .scrollContent)
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
    }
}

// MARK: - OptionRail

@OpenUIName("OptionItem")
@OpenUIModel(.inline)
struct OptionItem {
    var title: String
    var subtitle: String?
    var detail: String?
    var badge: String?
    var imageUrl: String?
    var rating: Double?
}

/// Horizontal snapping rail of selectable option cards (movies, events, gifts) with optional small cached thumbnails. Binds selected title to $selected.
@OpenUIComponent
struct OptionRail: View {
    var items: [OptionItem]
    @OpenUIBinding var selected: String?
    var onSelect: OpenUIActionPlan?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var hasAnyImage: Bool {
        items.contains { item in
            if let url = item.imageUrl?.trimmingCharacters(in: .whitespacesAndNewlines) {
                return !url.isEmpty
            }
            return false
        }
    }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    optionCard(item)
                }
            }
            .scrollTargetLayout()
            .padding(.vertical, 2)
        }
        .contentMargins(.horizontal, FlintTheme.Spacing.canvasInset, for: .scrollContent)
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
    }

    private func optionCard(_ item: OptionItem) -> some View {
        let isSelected = selected == item.title
        let cardWidth: CGFloat = hasAnyImage ? 156 : 184

        return Button {
            FlintHaptics.selection()
            let apply = {
                selected = item.title
                onSelect?()
            }
            if reduceMotion {
                apply()
            } else {
                withAnimation(FlintTheme.Motion.snappy) { apply() }
            }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                if hasAnyImage {
                    ZStack(alignment: .topTrailing) {
                        FlintThumbnail(
                            urlString: item.imageUrl,
                            fallbackSymbol: "film",
                            width: cardWidth - 16,
                            height: 86,
                            cornerRadius: 9
                        )

                        if let rating = item.rating {
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(FlintTheme.warning)
                                SwiftUI.Text(String(format: "%.1f", rating))
                                    .font(FlintTheme.Typography.badge)
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.68), in: Capsule())
                            .padding(5)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .top, spacing: 4) {
                        SwiftUI.Text(item.title)
                            .font(FlintTheme.Typography.cardTitle)
                            .foregroundStyle(FlintTheme.labelPrimary)
                            .lineLimit(1)

                        Spacer(minLength: 2)

                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(FlintTheme.accent)
                        }
                    }

                    if let subtitle = item.subtitle, !subtitle.isEmpty {
                        SwiftUI.Text(subtitle)
                            .font(FlintTheme.Typography.caption)
                            .foregroundStyle(FlintTheme.labelSecondary)
                            .lineLimit(1)
                    }

                    if !hasAnyImage, let rating = item.rating {
                        HStack(spacing: 3) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(FlintTheme.warning)
                            SwiftUI.Text(String(format: "%.1f", rating))
                                .font(FlintTheme.Typography.caption)
                                .monospacedDigit()
                                .foregroundStyle(FlintTheme.labelPrimary)
                        }
                    }

                    if let badge = item.badge, !badge.isEmpty {
                        SwiftUI.Text(badge)
                            .font(FlintTheme.Typography.badge)
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? FlintTheme.accent : FlintTheme.labelSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                isSelected ? FlintTheme.accentSoft : FlintTheme.surfaceSecondary,
                                in: Capsule()
                            )
                            .padding(.top, 2)
                    } else if let detail = item.detail, !detail.isEmpty {
                        SwiftUI.Text(detail)
                            .font(FlintTheme.Typography.badge)
                            .monospacedDigit()
                            .foregroundStyle(FlintTheme.labelTertiary)
                            .lineLimit(1)
                    }
                }
            }
            .frame(width: cardWidth - 16, alignment: .leading)
            .flintCard(selected: isSelected, radius: FlintTheme.Radius.card, padding: 8)
            .contentShape(RoundedRectangle(cornerRadius: FlintTheme.Radius.card, style: .continuous))
        }
        .buttonStyle(FlintPressButtonStyle(pressedScale: 0.98))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Poll

@OpenUIName("PollOption")
@OpenUIModel(.inline)
struct PollOption {
    var label: String
    var detail: String?
    var votes: Int?
}

/// Interactive voting card bound to $vote (string). Tap an option to vote; counts and share bars update live.
@OpenUIComponent
struct Poll: View {
    var options: [PollOption]
    @OpenUIBinding var vote: String?
    var question: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func voteCount(for option: PollOption) -> Int {
        let base = max(0, option.votes ?? 0)
        return base + (vote == option.label ? 1 : 0)
    }

    private var totalVotes: Int {
        options.reduce(0) { $0 + voteCount(for: $1) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: FlintTheme.Spacing.xs) {
            if let question, !question.isEmpty {
                Caption(text: question, trailing: totalVotes > 0 ? "\(totalVotes) \(totalVotes == 1 ? "vote" : "votes")" : nil)
            }

            VStack(spacing: 6) {
                ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                    let isSelected = vote == option.label
                    let count = voteCount(for: option)
                    let fraction = totalVotes > 0 ? CGFloat(count) / CGFloat(totalVotes) : 0

                    Button {
                        FlintHaptics.selection()
                        let apply = { vote = option.label }
                        if reduceMotion {
                            apply()
                        } else {
                            withAnimation(FlintTheme.Motion.snappy) { apply() }
                        }
                    } label: {
                        ZStack(alignment: .leading) {
                            GeometryReader { geo in
                                RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous)
                                    .fill(isSelected ? FlintTheme.accentSoft : FlintTheme.surfaceSecondary.opacity(0.65))
                                    .frame(width: max(0, geo.size.width * fraction))
                                    .animation(reduceMotion ? nil : FlintTheme.Motion.snappy, value: fraction)
                            }

                            HStack(spacing: 10) {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundStyle(isSelected ? FlintTheme.accent : FlintTheme.labelTertiary)

                                VStack(alignment: .leading, spacing: 1) {
                                    SwiftUI.Text(option.label)
                                        .font(FlintTheme.Typography.bodyMedium)
                                        .foregroundStyle(FlintTheme.labelPrimary)
                                        .lineLimit(1)

                                    if let detail = option.detail, !detail.isEmpty {
                                        SwiftUI.Text(detail)
                                            .font(FlintTheme.Typography.caption)
                                            .foregroundStyle(FlintTheme.labelSecondary)
                                            .lineLimit(1)
                                    }
                                }

                                Spacer(minLength: 6)

                                if totalVotes > 0 {
                                    SwiftUI.Text("\(count)")
                                        .font(FlintTheme.Typography.numeric)
                                        .foregroundStyle(isSelected ? FlintTheme.accent : FlintTheme.labelSecondary)
                                        .contentTransition(.numericText())
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .frame(minHeight: FlintTheme.Spacing.minTouchTarget)
                        }
                        .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous))
                        .clipShape(RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous)
                                .strokeBorder(
                                    isSelected ? FlintTheme.accent : FlintTheme.separator.opacity(0.35),
                                    lineWidth: isSelected ? 1.25 : 0.5
                                )
                        }
                    }
                    .buttonStyle(FlintPressButtonStyle(pressedScale: 0.99))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }
}
