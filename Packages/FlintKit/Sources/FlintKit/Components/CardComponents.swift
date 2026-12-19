import OpenUI
import SwiftUI

// MARK: - PlaceCard

/// Compact Apple Maps–style place card for restaurants, cafes, or venues.
/// Pass clean display name, short category (no street address clutter), rating, relative price tier (never a rupee figure),
/// optional distance, Maps URL, Saturday/day hours, and optional locality `area`. Tap selects via onSelect or enclosing PlaceRail $selected.
@OpenUIComponent
struct PlaceCard: View {
    var name: String
    var category: String?
    var rating: Double?
    var price: String?
    var openNow: Bool?
    var distance: String?
    var mapsUrl: String?
    var selected: Bool?
    var onSelect: OpenUIActionPlan?
    var hours: String?
    var area: String?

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

    private var cleanArea: String? {
        guard let raw = area?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        return raw
    }

    /// Strips noisy raw street addresses and trims a redundant trailing "restaurant" suffix so categories stay crisp.
    private var cleanCategory: String? {
        Self.cleanedCategory(category)
    }

    nonisolated static func cleanedCategory(_ category: String?) -> String? {
        guard let raw = category?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let lower = raw.lowercased()
        let commaCount = raw.filter { $0 == "," }.count
        let looksLikeStreetAddress = commaCount >= 2
            || raw.count > 34
            || lower.contains("ground floor")
            || lower.contains("shop no")
            || lower.contains("apartments")
            || lower.contains("rd,")
            || lower.contains("road,")
            || lower.contains("stage")
            || lower.contains("main,")
        if looksLikeStreetAddress { return nil }

        // Trim redundant trailing "restaurant" / "restaurants" when a cuisine or style precedes it
        // (e.g. "South Indian restaurant" -> "South Indian", "Rajasthani restaurant" -> "Rajasthani").
        for suffix in [" restaurants", " restaurant"] {
            if lower.hasSuffix(suffix) {
                let prefix = String(raw.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !prefix.isEmpty {
                    return prefix
                }
            }
        }
        return raw
    }

    /// Secondary line leading metadata: shows verified locality `area` when provided (e.g. "Indira Nagar · ★ 4.5"),
    /// falling back to the cleaned category (e.g. "South Indian · ★ 4.4").
    private var primaryMeta: String? {
        cleanArea ?? cleanCategory
    }

    private var cleanHours: String? {
        guard let raw = hours?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        // Keep the first concise range if Monid returns split lunch/dinner hours.
        if raw.count > 26, let comma = raw.firstIndex(of: ",") {
            return String(raw[..<comma]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return raw
    }

    var body: some View {
        Button {
            FlintHaptics.selection()
            let apply = {
                railContext?.select(name)
                onSelect?()
            }
            // Avoid animating the entire reply dock when changing venues
            // inside a memory-constrained keyboard. Keep the local button press.
            if reduceMotion || bridge?.surface == .keyboard {
                apply()
            } else {
                withAnimation(FlintTheme.Motion.snappy) { apply() }
            }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                // Title (up to 2 lines, zero ellipsis on short names) + unmistakable selection check
                HStack(alignment: .top, spacing: 6) {
                    SwiftUI.Text(name)
                        .font(FlintTheme.Typography.cardTitle)
                        .foregroundStyle(FlintTheme.labelPrimary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .minimumScaleFactor(0.65)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 4)

                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.body.weight(.semibold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(isSelected ? FlintTheme.onAccent : FlintTheme.labelTertiary.opacity(0.75), FlintTheme.accent)
                        .padding(.top, 1)
                }

                // Area or Category · Rating · Price tier (rating & price keep priority; category shortens gracefully)
                HStack(spacing: 4) {
                    if let primaryMeta {
                        SwiftUI.Text(primaryMeta)
                            .font(FlintTheme.Typography.caption)
                            .foregroundStyle(FlintTheme.labelSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.88)
                            .truncationMode(.tail)
                    }

                    if let rating {
                        if primaryMeta != nil { dot }
                        HStack(spacing: 2) {
                            Image(systemName: "star.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(FlintTheme.warning)
                            SwiftUI.Text(String(format: "%.1f", rating))
                                .font(FlintTheme.Typography.caption)
                                .monospacedDigit()
                                .foregroundStyle(FlintTheme.labelPrimary)
                        }
                        .fixedSize()
                        .layoutPriority(1)
                    }

                    if let price, !price.isEmpty {
                        if primaryMeta != nil || rating != nil { dot }
                        SwiftUI.Text(price)
                            .font(FlintTheme.Typography.caption)
                            .monospacedDigit()
                            .foregroundStyle(FlintTheme.labelSecondary)
                            .lineLimit(1)
                            .fixedSize()
                            .layoutPriority(1)
                    }
                }

                Spacer(minLength: 0)

                // Hours / Open status · Distance · Maps shortcut
                HStack(spacing: 5) {
                    if let cleanHours {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(openNow == false ? FlintTheme.destructive : FlintTheme.positive)
                                .frame(width: 5.5, height: 5.5)
                            SwiftUI.Text(cleanHours)
                                .font(FlintTheme.Typography.badge)
                                .monospacedDigit()
                                .foregroundStyle(FlintTheme.labelSecondary)
                                .lineLimit(1)
                        }
                    } else if let openNow {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(openNow ? FlintTheme.positive : FlintTheme.destructive)
                                .frame(width: 5.5, height: 5.5)
                            SwiftUI.Text(openNow ? "Open" : "Closed")
                                .font(FlintTheme.Typography.badge)
                                .foregroundStyle(openNow ? FlintTheme.positive : FlintTheme.destructive)
                        }
                    }

                    if let distance, !distance.isEmpty {
                        if cleanHours != nil || openNow != nil { dot }
                        SwiftUI.Text(distance)
                            .font(FlintTheme.Typography.badge)
                            .monospacedDigit()
                            .foregroundStyle(FlintTheme.labelSecondary)
                            .lineLimit(1)
                            .fixedSize()
                    }

                    Spacer(minLength: 2)

                    if let mapsUrl, let url = validWebURL(mapsUrl) {
                        Button {
                            FlintHaptics.lightTap()
                            bridge?.openURL(url)
                        } label: {
                            Image(systemName: "map.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FlintTheme.accentText)
                                .frame(width: 26, height: 26)
                                .background(FlintTheme.accentSoft, in: Circle())
                                .frame(minWidth: FlintTheme.Spacing.minTouchTarget, minHeight: 32, alignment: .trailing)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(FlintPressButtonStyle(pressedScale: 0.90))
                        .padding(.vertical, -4)
                        .accessibilityLabel("Open \(name) in Maps")
                    }
                }
            }
            .frame(width: isInRail ? 210 : nil, alignment: .leading)
            .frame(maxWidth: isInRail ? 210 : .infinity, minHeight: 82, alignment: .topLeading)
            .flintCard(selected: isSelected, radius: FlintTheme.Radius.card, padding: 10)
            .contentShape(RoundedRectangle(cornerRadius: FlintTheme.Radius.card, style: .continuous))
        }
        .buttonStyle(FlintPressButtonStyle(pressedScale: 0.975))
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
/// Shows calm skeleton card outlines while loading, an empty-result state with a "Wider" nudge if 0 places match, and a quiet source line underneath.
@OpenUIComponent
struct PlaceRail: View {
    var cards: [PlaceCard]
    @OpenUIBinding var selected: String?
    var emptyMessage: String?
    var source: String? = "Google Maps via Monid"

    @Environment(\.openUIIsStreaming) private var isStreaming
    @Environment(\.openUIQueryLoading) private var openUIQueryLoading
    @Environment(\.flintQueryLoading) private var isQueryLoading
    @Environment(\.flintBridge) private var bridge

    static func inlineSource(_ source: String?, inCanvas: Bool) -> String? {
        guard let source, !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        // The canvas attributes live runs from settlements, including for older programs
        // that explicitly requested this caption. Replay and offline cards have no live run.
        if inCanvas && source.localizedCaseInsensitiveContains("via Monid") { return nil }
        return source
    }

    private var isLoadingPlaces: Bool {
        isStreaming || isQueryLoading || openUIQueryLoading
    }

    private var resolvedEmptyMessage: String {
        if let emptyMessage, !emptyMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return emptyMessage
        }
        if let place = bridge?.contextPlace?.trimmingCharacters(in: .whitespacesAndNewlines), !place.isEmpty {
            let shortPlace = place.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? place
            return "Nothing open near \(shortPlace) right now."
        }
        return "Nothing open nearby right now."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if cards.isEmpty {
                if isLoadingPlaces {
                    FlintSkeletonSlots.railSlot(cardWidth: 210, cardHeight: 102)
                } else {
                    FlintEmptyResultCard(
                        message: resolvedEmptyMessage,
                        nudgeLabel: "Wider"
                    ) {
                        bridge?.triggerNudge("Wider")
                    }
                    .padding(.horizontal, FlintTheme.Spacing.canvasInset)
                }
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(cards.indices, id: \.self) { index in
                            cards[index]
                                .environment(\.flintPlaceRailContext, FlintPlaceRailContext(
                                    selectedName: selected,
                                    select: { name in selected = name }
                                ))
                                .flintStreamingReveal(staggerIndex: index)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.vertical, 2)
                }
                .contentMargins(.horizontal, FlintTheme.Spacing.canvasInset, for: .scrollContent)
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned)

                if let source = Self.inlineSource(source, inCanvas: bridge != nil) {
                    SwiftUI.Text(source)
                        .font(.caption2)
                        .foregroundStyle(FlintTheme.labelTertiary)
                        .padding(.horizontal, FlintTheme.Spacing.canvasInset)
                }
            }
        }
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
    @Environment(\.openUIIsStreaming) private var isStreaming
    @Environment(\.openUIQueryLoading) private var openUIQueryLoading
    @Environment(\.flintQueryLoading) private var isQueryLoading
    @Environment(\.flintBridge) private var bridge

    private var isLoadingItems: Bool {
        isStreaming || isQueryLoading || openUIQueryLoading
    }

    private var hasAnyImage: Bool {
        items.contains { item in
            if let url = item.imageUrl?.trimmingCharacters(in: .whitespacesAndNewlines) {
                return !url.isEmpty
            }
            return false
        }
    }

    var body: some View {
        if items.isEmpty {
            if isLoadingItems {
                FlintSkeletonSlots.railSlot(cardWidth: 164, cardHeight: 102)
            } else {
                FlintEmptyResultCard(
                    message: "No matching options found.",
                    nudgeLabel: "Wider"
                ) {
                    bridge?.triggerNudge("Wider")
                }
                .padding(.horizontal, FlintTheme.Spacing.canvasInset)
            }
        } else {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                        optionCard(item)
                            .flintStreamingReveal(staggerIndex: index)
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
                            height: 82,
                            cornerRadius: 9
                        )

                        if let rating = item.rating {
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(FlintTheme.warning)
                                SwiftUI.Text(String(format: "%.1f", rating))
                                    .font(FlintTheme.Typography.badge)
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.72), in: Capsule())
                            .padding(5)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .top, spacing: 4) {
                        SwiftUI.Text(item.title)
                            .font(FlintTheme.Typography.cardTitle)
                            .foregroundStyle(FlintTheme.labelPrimary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 2)

                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.body.weight(.semibold))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(FlintTheme.onAccent, FlintTheme.accent)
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
                                .font(.caption2.weight(.semibold))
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
                            .foregroundStyle(isSelected ? FlintTheme.accentText : FlintTheme.labelSecondary)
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
                            .foregroundStyle(FlintTheme.labelSecondary)
                            .lineLimit(1)
                    }
                }
            }
            .frame(width: cardWidth - 16, alignment: .leading)
            .flintCard(selected: isSelected, radius: FlintTheme.Radius.card, padding: 8)
            .contentShape(RoundedRectangle(cornerRadius: FlintTheme.Radius.card, style: .continuous))
        }
        .buttonStyle(FlintPressButtonStyle(pressedScale: 0.975))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Poll (Live Tally + Sender Lock → Plan Card)

@OpenUIName("PollOption")
@OpenUIModel(.inline)
struct PollOption {
    var label: String
    var detail: String?
    var votes: Int?
}

/// Interactive voting card bound to $vote (string) with live tally bars, "2 of 3 voted", "You" marker,
/// optional sender "Lock <choice>" action, and locked plan view ("Saturday 8:30 · Toit, Indiranagar" + "Open in Maps").
/// Locked polls ignore further votes. Never invent votes that were not cast.
@OpenUIComponent
struct Poll: View {
    var options: [PollOption]
    @OpenUIBinding var vote: String?
    var question: String?
    @OpenUIBinding var locked: String?
    var canLock: Bool = false
    var planPlace: String?
    var planDay: String?
    var mapsUrl: String?
    var expectedVoters: Int?

    @State private var localLockedChoice: String? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.flintPollContext) private var pollContext
    @Environment(\.flintPollLockHandler) private var lockHandler
    @Environment(\.flintBridge) private var bridge

    private var effectiveLockedChoice: String? {
        if let ext = pollContext?.lockedChoice?.trimmingCharacters(in: .whitespacesAndNewlines), !ext.isEmpty {
            return ext
        }
        if let bound = locked?.trimmingCharacters(in: .whitespacesAndNewlines), !bound.isEmpty {
            return bound
        }
        if let local = localLockedChoice?.trimmingCharacters(in: .whitespacesAndNewlines), !local.isEmpty {
            return local
        }
        return nil
    }

    private var isLocked: Bool {
        effectiveLockedChoice != nil
    }

    private var effectiveCanLock: Bool {
        (pollContext?.canLock ?? canLock) && !isLocked
    }

    private var effectiveExpectedVoters: Int? {
        pollContext?.participantCount ?? expectedVoters
    }

    private func otherVotes(for option: PollOption) -> Int {
        if let externalMap = pollContext?.otherVotesByOption {
            return max(0, externalMap[option.label] ?? 0)
        }
        return max(0, option.votes ?? 0)
    }

    private func voteCount(for option: PollOption) -> Int {
        otherVotes(for: option) + (vote == option.label ? 1 : 0)
    }

    private var totalVotes: Int {
        options.reduce(0) { $0 + voteCount(for: $1) }
    }

    private var tallyCaption: String? {
        guard totalVotes > 0 else { return nil }
        if let totalVoters = effectiveExpectedVoters, totalVoters > 0 {
            let cappedTotal = max(totalVoters, totalVotes)
            return "\(totalVotes) of \(cappedTotal) voted"
        }
        return "\(totalVotes) voted"
    }

    private var leadingOption: PollOption? {
        guard totalVotes > 0 else { return nil }
        return options.max { a, b in
            let ca = voteCount(for: a)
            let cb = voteCount(for: b)
            if ca != cb { return ca < cb }
            // Break ties in favor of the sender's own vote
            let aIsYou = vote == a.label
            let bIsYou = vote == b.label
            if aIsYou != bIsYou { return !aIsYou }
            return false
        }
    }

    var body: some View {
        if let lockedChoice = effectiveLockedChoice {
            lockedPlanView(choice: lockedChoice)
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
        } else {
            votingView
        }
    }

    // MARK: Voting State

    private var votingView: some View {
        VStack(alignment: .leading, spacing: FlintTheme.Spacing.xs) {
            if let question, !question.isEmpty {
                Caption(text: question, trailing: tallyCaption)
            } else if let tallyCaption {
                Caption(text: "Poll", trailing: tallyCaption)
            }

            VStack(spacing: 5) {
                ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                    let isSelected = vote == option.label
                    let count = voteCount(for: option)
                    let fraction = totalVotes > 0 ? CGFloat(count) / CGFloat(totalVotes) : 0

                    Button {
                        guard !isLocked else { return }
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
                                    .fill(isSelected ? FlintTheme.accentSoft : FlintTheme.surfaceSecondary.opacity(0.75))
                                    .frame(width: max(0, geo.size.width * fraction))
                                    .animation(reduceMotion ? nil : FlintTheme.Motion.snappy, value: fraction)
                            }

                            HStack(spacing: 10) {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.body.weight(.semibold))
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(isSelected ? FlintTheme.onAccent : FlintTheme.labelTertiary, FlintTheme.accent)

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

                                if isSelected {
                                    SwiftUI.Text("You")
                                        .font(FlintTheme.Typography.badge)
                                        .foregroundStyle(FlintTheme.accentText)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(FlintTheme.accentSoft, in: Capsule())
                                }

                                if count > 0 {
                                    SwiftUI.Text("\(count)")
                                        .font(FlintTheme.Typography.numeric)
                                        .foregroundStyle(isSelected ? FlintTheme.accentText : FlintTheme.labelSecondary)
                                        .contentTransition(.numericText())
                                        .frame(minWidth: 16, alignment: .trailing)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .frame(minHeight: FlintTheme.Spacing.minTouchTarget)
                        }
                        .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous))
                        .clipShape(RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous)
                                .strokeBorder(
                                    isSelected ? FlintTheme.accent : FlintTheme.separator.opacity(0.35),
                                    lineWidth: isSelected ? 1.35 : 0.5
                                )
                        }
                    }
                    .buttonStyle(FlintPressButtonStyle(pressedScale: 0.985))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }

            // Sender Lock Action
            if effectiveCanLock, let winner = leadingOption {
                Button {
                    FlintHaptics.success()
                    let apply = {
                        locked = winner.label
                        localLockedChoice = winner.label
                    }
                    if reduceMotion {
                        apply()
                    } else {
                        withAnimation(FlintTheme.Motion.snappy) { apply() }
                    }
                    lockHandler?.perform(winner.label)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "lock.fill")
                            .font(.caption.weight(.semibold))
                        SwiftUI.Text("Lock \(winner.label)")
                            .font(.system(.subheadline, design: .default, weight: .semibold))
                    }
                    .foregroundStyle(FlintTheme.accentText)
                    .frame(maxWidth: .infinity, minHeight: FlintTheme.Spacing.minTouchTarget)
                    .background(FlintTheme.accentSoft, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous)
                            .strokeBorder(FlintTheme.accentStroke, lineWidth: 1)
                    }
                }
                .buttonStyle(FlintPressButtonStyle(pressedScale: 0.97))
                .padding(.top, 2)
                .accessibilityLabel("Lock \(winner.label)")
            }
        }
    }

    // MARK: Locked Plan Card

    private func lockedPlanView(choice: String) -> some View {
        let matchedOption = options.first { $0.label == choice }
        let headline = buildPlanHeadline(choice: choice)
        let subline = matchedOption?.detail

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: "lock.fill")
                        .font(.caption2.weight(.bold))
                    SwiftUI.Text("Plan locked")
                        .font(FlintTheme.Typography.badge)
                }
                .foregroundStyle(FlintTheme.accentText)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(FlintTheme.accentSoft, in: Capsule())

                Spacer(minLength: 4)

                if let tallyCaption {
                    SwiftUI.Text(tallyCaption)
                        .font(FlintTheme.Typography.caption)
                        .monospacedDigit()
                        .foregroundStyle(FlintTheme.labelSecondary)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                SwiftUI.Text(headline)
                    .font(.system(.headline, design: .default, weight: .semibold))
                    .foregroundStyle(FlintTheme.labelPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if let subline, !subline.isEmpty, !headline.contains(subline) {
                    SwiftUI.Text(subline)
                        .font(FlintTheme.Typography.meta)
                        .foregroundStyle(FlintTheme.labelSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let mapsUrl, let url = validWebURL(mapsUrl) {
                Divider()
                Button {
                    FlintHaptics.lightTap()
                    bridge?.openURL(url)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "map.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(FlintTheme.accentText)
                        SwiftUI.Text("Open in Maps")
                            .font(FlintTheme.Typography.bodyMedium)
                            .foregroundStyle(FlintTheme.accentText)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FlintTheme.labelTertiary)
                    }
                    .frame(minHeight: FlintTheme.Spacing.minTouchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(FlintPressButtonStyle(pressedScale: 0.985))
                .accessibilityLabel("Open in Maps")
            }
        }
        .flintCard(selected: true, radius: FlintTheme.Radius.card, padding: 12)
    }

    private func buildPlanHeadline(choice: String) -> String {
        let dayPart = planDay?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let placePart = planPlace?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let timeSegment: String
        if !dayPart.isEmpty && !choice.lowercased().contains(dayPart.lowercased()) {
            timeSegment = "\(dayPart) \(choice)"
        } else {
            timeSegment = choice
        }

        if !placePart.isEmpty {
            return "\(timeSegment) · \(placePart)"
        }
        return timeSegment
    }

    private func validWebURL(_ raw: String) -> URL? {
        guard let parsed = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = parsed.scheme?.lowercased(),
              scheme == "https" || scheme == "http"
        else { return nil }
        return parsed
    }
}

// MARK: - Shared Empty Result & Skeleton Helpers

/// Calm, non-error empty-result card with a single refinement nudge pill (e.g. "Wider").
struct FlintEmptyResultCard: View {
    let message: String
    let nudgeLabel: String
    let onNudge: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            SwiftUI.Text(message)
                .font(FlintTheme.Typography.meta)
                .foregroundStyle(FlintTheme.labelSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                FlintHaptics.selection()
                onNudge()
            } label: {
                HStack(spacing: 4) {
                    SwiftUI.Text(nudgeLabel)
                        .font(.system(.caption, design: .default, weight: .semibold))
                    Image(systemName: "arrow.up.right")
                        .font(.caption2.weight(.bold))
                }
                .foregroundStyle(FlintTheme.accentText)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(minHeight: 34)
                .background(FlintTheme.accentSoft, in: Capsule())
                .frame(minWidth: FlintTheme.Spacing.minTouchTarget, minHeight: FlintTheme.Spacing.minTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(FlintPressButtonStyle(pressedScale: 0.95))
            .accessibilityLabel("Refine: \(nudgeLabel)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: FlintTheme.Radius.card, style: .continuous)
                .strokeBorder(FlintTheme.separator.opacity(0.35), lineWidth: 0.5)
        }
    }
}

/// Static, shimmer-free place card outline matching the exact geometry of `PlaceCard` in a rail.
struct FlintSkeletonPlaceCard: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(FlintTheme.surfaceTertiary)
                    .frame(width: width * 0.58, height: 13)
                Spacer()
                Circle()
                    .strokeBorder(FlintTheme.separator.opacity(0.35), lineWidth: 1)
                    .frame(width: 15, height: 15)
            }
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(FlintTheme.surfaceTertiary)
                .frame(width: width * 0.44, height: 10)
            Spacer(minLength: 0)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(FlintTheme.surfaceTertiary)
                .frame(width: width * 0.38, height: 10)
        }
        .padding(10)
        .frame(width: width, height: height, alignment: .topLeading)
        .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: FlintTheme.Radius.card, style: .continuous)
                .strokeBorder(FlintTheme.separator.opacity(0.32), lineWidth: 0.5)
        }
    }
}
