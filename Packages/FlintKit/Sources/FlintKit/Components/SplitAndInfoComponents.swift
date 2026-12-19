import OpenUI
import SwiftUI

// MARK: - Split

@OpenUIName("SplitExpense")
@OpenUIModel(.inline)
struct SplitExpense {
    var label: String
    var amount: Double
}

/// Interactive bill splitter with include/exclude toggles, tappable share weights, and live per-person totals. Bind $shares (Record<string, number>, 0 = excluded, 1 = full share, 0.5 = half, or days like 1, 2) and use @SplitSummary(total, $shares, currency) in Reply.
@OpenUIComponent
struct Split: View {
    var expenses: [SplitExpense]
    var people: [String]
    @OpenUIBinding var shares: [String: Double]
    var currency: String = "₹"
    var unit: String?

    @State private var rememberedWeights: [String: Double] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.flintBridge) private var bridge

    private var hasValidExpenses: Bool {
        guard !expenses.isEmpty else { return false }
        var sum = 0.0
        for expense in expenses {
            guard FlintSplitMath.isValidAmount(expense.amount) else { return false }
            sum += expense.amount
            guard sum.isFinite, sum <= FlintSplitMath.maxSupportedTotal else { return false }
        }
        return sum > 0
    }

    private var totalAmount: Double {
        guard hasValidExpenses else { return 0 }
        return expenses.reduce(0) { $0 + $1.amount }
    }

    private var isSplitValid: Bool {
        FlintSplitMath.isValidSplit(
            expenses: expenses.map(\.amount),
            people: people,
            shares: shares
        )
    }

    private var computedShares: [FlintSplitMath.PersonShare] {
        FlintSplitMath.compute(total: totalAmount, people: people, shares: shares)
    }

    private var includedCount: Int {
        computedShares.filter(\.included).count
    }

    private var invalidReason: String? {
        guard !isSplitValid else { return nil }
        if !hasValidExpenses || shares.values.contains(where: { !FlintSplitMath.isValidWeight($0) }) {
            return "Split amounts are out of range."
        }
        return "Select at least one person to split."
    }

    private var usesDayUnit: Bool {
        guard let unit else { return false }
        let u = unit.lowercased()
        return u.hasPrefix("day") || u == "d" || u.hasPrefix("night")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header: Total + expense summary
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    SwiftUI.Text(hasValidExpenses ? FlintSplitMath.formatCurrency(totalAmount, currency: currency) : "—")
                        .font(FlintTheme.Typography.numericLarge)
                        .foregroundStyle(FlintTheme.labelPrimary)

                    if expenses.count == 1, let only = expenses.first {
                        SwiftUI.Text("· \(only.label)")
                            .font(FlintTheme.Typography.caption)
                            .foregroundStyle(FlintTheme.labelSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    SwiftUI.Text("\(includedCount) of \(people.count) splitting")
                        .font(FlintTheme.Typography.caption)
                        .monospacedDigit()
                        .foregroundStyle(FlintTheme.labelSecondary)
                }

                if let invalidReason {
                    SwiftUI.Text(invalidReason)
                        .font(FlintTheme.Typography.caption)
                        .foregroundStyle(FlintTheme.destructive)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if expenses.count > 1 {
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(Array(expenses.enumerated()), id: \.offset) { _, expense in
                                HStack(spacing: 4) {
                                    SwiftUI.Text(expense.label)
                                        .foregroundStyle(FlintTheme.labelSecondary)
                                    SwiftUI.Text(FlintSplitMath.formatCurrency(expense.amount, currency: currency))
                                        .foregroundStyle(FlintTheme.labelPrimary)
                                        .monospacedDigit()
                                }
                                .font(FlintTheme.Typography.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(FlintTheme.surfaceSecondary, in: Capsule())
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .padding(.horizontal, FlintTheme.Spacing.md)
            .padding(.vertical, 8)

            Divider()

            // Per-person rows
            ForEach(Array(computedShares.enumerated()), id: \.element.name) { index, person in
                HStack(spacing: 10) {
                    Button {
                        togglePerson(person.name, currentWeight: person.weight)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: person.included ? "checkmark.circle.fill" : "circle")
                                .font(.body.weight(.semibold))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(person.included ? FlintTheme.onAccent : FlintTheme.labelTertiary, FlintTheme.accent)

                            SwiftUI.Text(person.name)
                                .font(FlintTheme.Typography.bodyMedium)
                                .foregroundStyle(person.included ? FlintTheme.labelPrimary : FlintTheme.labelTertiary)
                                .strikethrough(!person.included, color: FlintTheme.labelTertiary)
                        }
                        .frame(minHeight: FlintTheme.Spacing.minTouchTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(FlintPressButtonStyle(pressedScale: 0.98))

                    Spacer(minLength: 6)

                    if person.included {
                        Button {
                            cycleWeight(for: person.name, current: person.weight)
                        } label: {
                            SwiftUI.Text(weightBadge(person.weight))
                                .font(FlintTheme.Typography.badge)
                                .monospacedDigit()
                                .foregroundStyle(isReducedWeight(person.weight) ? FlintTheme.accentText : FlintTheme.labelSecondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(
                                    isReducedWeight(person.weight) ? FlintTheme.accentSoft : FlintTheme.surfaceSecondary,
                                    in: Capsule()
                                )
                                .frame(minWidth: FlintTheme.Spacing.minTouchTarget, minHeight: FlintTheme.Spacing.minTouchTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(FlintPressButtonStyle(pressedScale: 0.95))
                        .accessibilityLabel("Adjust share for \(person.name)")
                        .accessibilityValue(weightBadge(person.weight))
                    }

                    SwiftUI.Text(person.included && isSplitValid ? FlintSplitMath.formatCurrency(person.exactAmount, currency: currency) : "—")
                        .font(FlintTheme.Typography.numeric)
                        .foregroundStyle(person.included && isSplitValid ? FlintTheme.labelPrimary : FlintTheme.labelTertiary)
                        .contentTransition(.numericText())
                        .frame(minWidth: 64, alignment: .trailing)
                }
                .padding(.horizontal, FlintTheme.Spacing.md)

                if index < computedShares.count - 1 {
                    Divider()
                        .padding(.leading, FlintTheme.Spacing.md + 29)
                }
            }
        }
        .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: FlintTheme.Radius.card, style: .continuous)
                .strokeBorder(FlintTheme.separator.opacity(0.35), lineWidth: 0.5)
        }
        .onChange(of: isSplitValid, initial: true) { _, valid in
            bridge?.setSplitValid(valid)
        }
        .onDisappear {
            bridge?.setSplitValid(true)
        }
    }

    private func togglePerson(_ name: String, currentWeight: Double) {
        FlintHaptics.selection()
        let update = {
            var next = shares
            if currentWeight > 0 {
                if FlintSplitMath.isValidWeight(currentWeight) {
                    rememberedWeights[name] = currentWeight
                }
                next[name] = 0
            } else {
                next[name] = rememberedWeights[name] ?? (usesDayUnit ? 2 : 1)
            }
            shares = next
        }
        if reduceMotion {
            update()
        } else {
            withAnimation(FlintTheme.Motion.snappy) { update() }
        }
    }

    private func cycleWeight(for name: String, current: Double) {
        FlintHaptics.lightTap()
        let steps: [Double] = usesDayUnit ? [1, 2, 3] : [0.5, 1, 1.5, 2]
        let nextWeight: Double
        if current.isFinite, let idx = steps.firstIndex(where: { abs($0 - current) < 0.05 }) {
            nextWeight = steps[(idx + 1) % steps.count]
        } else {
            nextWeight = steps[1]
        }
        let update = {
            var next = shares
            next[name] = nextWeight
            shares = next
        }
        if reduceMotion {
            update()
        } else {
            withAnimation(FlintTheme.Motion.snappy) { update() }
        }
    }

    private func weightBadge(_ weight: Double) -> String {
        guard FlintSplitMath.isValidWeight(weight) else { return "—" }
        let rounded = weight.rounded()
        if usesDayUnit {
            let isNight = unit?.lowercased().hasPrefix("night") == true
            let singular = isNight ? "night" : "day"
            let plural = isNight ? "nights" : "days"
            if abs(weight - rounded) < 0.05 {
                let n = Int(rounded)
                return "\(n) \(n == 1 ? singular : plural)"
            }
            return String(format: "%.1f %@", weight, plural)
        }
        if abs(weight - 0.5) < 0.05 { return "½×" }
        if abs(weight - rounded) < 0.05 { return "\(Int(rounded))×" }
        return String(format: "%.1f×", weight)
    }

    private func isReducedWeight(_ weight: Double) -> Bool {
        guard FlintSplitMath.isValidWeight(weight) else { return false }
        let maxW = shares.values.filter { FlintSplitMath.isValidWeight($0) }.max() ?? 1
        return weight > 0 && weight < maxW - 0.05
    }
}

// MARK: - Callout

enum CalloutTone: String, OpenUIChoice {
    case neutral
    case positive
    case warning
    case accent
}

/// Compact Apple-style status, ETA, or flight info banner. tone: neutral (default), positive, warning, or accent.
@OpenUIComponent
struct Callout: View {
    var title: String
    var detail: String?
    var tone: CalloutTone = .neutral
    var icon: String?

    private var symbolName: String {
        if let icon, !icon.isEmpty { return icon }
        switch tone {
        case .neutral: return "info.circle.fill"
        case .positive: return "checkmark.circle.fill"
        case .warning: return "clock.fill"
        case .accent: return "location.fill"
        }
    }

    private var tintColor: Color {
        switch tone {
        case .neutral: return FlintTheme.labelSecondary
        case .positive: return FlintTheme.positive
        case .warning: return FlintTheme.warning
        case .accent: return FlintTheme.accentText
        }
    }

    private var fillColor: Color {
        switch tone {
        case .neutral: return FlintTheme.surface
        case .positive: return FlintTheme.positive.opacity(0.10)
        case .warning: return FlintTheme.warning.opacity(0.11)
        case .accent: return FlintTheme.accentSoft
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbolName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tintColor)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                SwiftUI.Text(title)
                    .font(FlintTheme.Typography.cardTitle)
                    .foregroundStyle(FlintTheme.labelPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if let detail, !detail.isEmpty {
                    SwiftUI.Text(detail)
                        .font(FlintTheme.Typography.caption)
                        .foregroundStyle(FlintTheme.labelSecondary)
                        .monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, FlintTheme.Spacing.md)
        .padding(.vertical, 10)
        .background(fillColor, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous)
                .strokeBorder(
                    tone == .neutral ? FlintTheme.separator.opacity(0.35) : tintColor.opacity(0.25),
                    lineWidth: 0.5
                )
        }
    }
}

// MARK: - MapLink

/// Tappable Apple Maps destination row with distance/ETA pill. Opens url when tapped.
@OpenUIComponent
struct MapLink: View {
    var name: String
    var url: String
    var address: String?
    var distance: String?
    var eta: String?

    @Environment(\.flintBridge) private var bridge

    var body: some View {
        Button {
            FlintHaptics.lightTap()
            if let parsed = validWebURL(url) {
                bridge?.openURL(parsed)
            }
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(FlintTheme.accentSoft)
                        .frame(width: 34, height: 34)
                    Image(systemName: "map.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FlintTheme.accentText)
                }

                VStack(alignment: .leading, spacing: 2) {
                    SwiftUI.Text(name)
                        .font(FlintTheme.Typography.cardTitle)
                        .foregroundStyle(FlintTheme.labelPrimary)
                        .lineLimit(1)

                    if let subtitleText {
                        SwiftUI.Text(subtitleText)
                            .font(FlintTheme.Typography.caption)
                            .monospacedDigit()
                            .foregroundStyle(FlintTheme.labelSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                if let eta, !eta.isEmpty {
                    SwiftUI.Text(eta)
                        .font(FlintTheme.Typography.badge)
                        .monospacedDigit()
                        .foregroundStyle(FlintTheme.accentText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(FlintTheme.accentSoft, in: Capsule())
                }

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(FlintTheme.labelTertiary)
            }
            .padding(.horizontal, FlintTheme.Spacing.md)
            .padding(.vertical, 9)
            .frame(minHeight: FlintTheme.Spacing.minTouchTarget)
            .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous)
                    .strokeBorder(FlintTheme.separator.opacity(0.35), lineWidth: 0.5)
            }
        }
        .buttonStyle(FlintPressButtonStyle(pressedScale: 0.99))
    }

    private var subtitleText: String? {
        let parts = [address, distance].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func validWebURL(_ raw: String) -> URL? {
        guard let parsed = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = parsed.scheme?.lowercased(),
              scheme == "https" || scheme == "http"
        else { return nil }
        return parsed
    }
}

// MARK: - Reply URL Extraction (Never Render Raw URLs)

public struct FlintReplyLink: Equatable, Sendable, Identifiable {
    public let id: String
    public let label: String
    public let url: URL
    public let isMaps: Bool
}

public enum FlintReplyParser {
    public struct Parsed: Equatable, Sendable {
        public let displayBody: String
        public let links: [FlintReplyLink]
    }

    /// Splits raw reply text into human display copy (with raw http/https URLs stripped cleanly)
    /// plus tappable link chips. The full original string is still sent to the chat app unchanged.
    public static func parse(_ raw: String) -> Parsed {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return Parsed(displayBody: "", links: []) }

        let pattern = #"https?://[^\s<>"]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return Parsed(displayBody: trimmed, links: [])
        }

        let ns = trimmed as NSString
        let matches = regex.matches(in: trimmed, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return Parsed(displayBody: trimmed, links: []) }

        var links: [FlintReplyLink] = []
        var cleaned = trimmed
        for match in matches.reversed() {
            var token = ns.substring(with: match.range)
            // Trim trailing sentence punctuation that is not part of the URL
            var trailingPunct = ""
            while let last = token.last, ".,;!?)".contains(last) {
                trailingPunct.insert(last, at: trailingPunct.startIndex)
                token.removeLast()
            }
            if let url = URL(string: token),
               let scheme = url.scheme?.lowercased(),
               scheme == "https" || scheme == "http" {
                let host = (url.host ?? "").lowercased()
                let path = url.path.lowercased()
                let isMaps = host.contains("maps.google")
                    || host == "maps.app.goo.gl"
                    || host.contains("maps.apple")
                    || (host.contains("google.") && path.contains("/maps"))
                let label: String
                if isMaps {
                    label = "Maps"
                } else {
                    let shortHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
                    label = shortHost.isEmpty ? "Link" : shortHost
                }
                links.insert(FlintReplyLink(id: token, label: label, url: url, isMaps: isMaps), at: 0)
            }
            if let range = Range(match.range, in: cleaned) {
                cleaned.replaceSubrange(range, with: trailingPunct)
            }
        }

        // Collapse double spaces and remove orphaned separator/pin markers right before a stripped URL.
        while cleaned.contains("  ") {
            cleaned = cleaned.replacingOccurrences(of: "  ", with: " ")
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        for trailingMarker in ["📍", "—", "–", "-", "·"] {
            if cleaned.hasSuffix(" " + trailingMarker) {
                cleaned = String(cleaned.dropLast(trailingMarker.count + 1))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            } else if cleaned.hasSuffix(trailingMarker) {
                cleaned = String(cleaned.dropLast(trailingMarker.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        // Clean awkward " — In?" -> " In?" when URL sat between "—" and "In?"
        cleaned = cleaned.replacingOccurrences(of: " — ", with: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return Parsed(displayBody: cleaned, links: links)
    }
}

// MARK: - Reply (Hero Component)

/// Required final child of every Screen. Shows the exact chat message as it updates live from $variables (compose text using + and @SplitSummary/@Join/@FormatPrice) and holds the Send/Insert/Done button. Put any Maps URL last — Reply renders it as a compact Maps chip, never a raw URL.
@OpenUIComponent
struct Reply: View {
    var text: String
    var sendLabel: String = "Send"
    var cardTitle: String?
    var cardSubtitle: String?

    @Environment(\.flintBridge) private var bridge
    @Environment(\.flintInsidePinnedDock) private var isPinnedDock
    @Environment(\.flintReplyMirroredLive) private var isMirroredLive
    @Environment(\.flintReplyLabel) private var overrideLabel
    @Environment(\.flintReplyPendingLink) private var hasPendingLink
    @Environment(\.flintSessionReplyText) private var sessionReplyText
    @Environment(\.flintSyncReplyEnabled) private var syncReplyEnabled
    @Environment(\.flintSplitInvalid) private var isSplitInvalid
    @Environment(\.flintReserveSourceFooter) private var reserveSourceFooter
    @Environment(\.openUIIsStreaming) private var isStreaming
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var effectiveSyncText: String {
        isSplitInvalid ? "" : trimmedText
    }

    private var parsed: FlintReplyParser.Parsed {
        FlintReplyParser.parse(trimmedText)
    }

    private var canSend: Bool {
        !trimmedText.isEmpty && !isStreaming && !isSplitInvalid
    }

    private var resolvedButtonLabel: String {
        Self.resolveButtonLabel(
            overrideLabel: overrideLabel,
            surface: bridge?.surface,
            isMirroredLive: isMirroredLive,
            hasPendingLink: hasPendingLink
        )
    }

    /// Resolves the primary Reply button label from caller environment and surface — never from generated copy.
    nonisolated static func resolveButtonLabel(
        overrideLabel: String?,
        surface: FlintSurface?,
        isMirroredLive: Bool,
        hasPendingLink: Bool
    ) -> String {
        if let explicit = overrideLabel?.trimmingCharacters(in: .whitespacesAndNewlines), !explicit.isEmpty {
            return explicit
        }
        if isMirroredLive {
            return hasPendingLink ? "Done · Add Maps" : "Done"
        }
        switch surface {
        case .keyboard:
            return "Insert"
        case .messages:
            return "Add reply"
        case .app, nil:
            return "Send"
        }
    }

    private var resolvedButtonIcon: String {
        isMirroredLive ? "checkmark" : "arrow.up"
    }

    var body: some View {
        let parsedReply = parsed
        let bubble = Group {
            if dynamicTypeSize > .xLarge {
                VStack(alignment: .leading, spacing: 10) {
                    replyHeader(parsedReply)

                    ScrollView(.vertical) {
                        SwiftUI.Text(parsedReply.displayBody.isEmpty ? "Choose options above…" : parsedReply.displayBody)
                            .font(FlintTheme.Typography.reply)
                            .foregroundStyle(parsedReply.displayBody.isEmpty ? FlintTheme.labelSecondary : FlintTheme.labelPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .contentTransition(bridge?.surface == .keyboard ? .identity : .numericText())
                    }
                    .frame(maxHeight: 140)

                    primaryActionButton(parsedReply, fullWidth: true)
                }
            } else {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        replyHeader(parsedReply)

                        SwiftUI.Text(parsedReply.displayBody.isEmpty ? "Choose options above…" : parsedReply.displayBody)
                            .font(FlintTheme.Typography.reply)
                            .foregroundStyle(parsedReply.displayBody.isEmpty ? FlintTheme.labelSecondary : FlintTheme.labelPrimary)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                            .contentTransition(bridge?.surface == .keyboard ? .identity : .numericText())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    primaryActionButton(parsedReply, fullWidth: false)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 7)
        .padding(.vertical, 6)
        .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.dock, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: FlintTheme.Radius.dock, style: .continuous)
                .strokeBorder(FlintTheme.separator.opacity(colorScheme == .dark ? 0.6 : 0.35), lineWidth: 0.5)
        }

        Group {
            if isPinnedDock {
                VStack(spacing: 0) {
                    Divider()
                    bubble
                        .padding(.horizontal, FlintTheme.Spacing.canvasInset)
                        .padding(.top, 6)
                        .padding(.bottom, reserveSourceFooter ? 4 : 8)
                }
                .background {
                    if bridge?.surface == .keyboard {
                        FlintTheme.canvasBackground
                    } else {
                        Rectangle().fill(.regularMaterial)
                    }
                }
            } else {
                bubble
            }
        }
        .onChange(of: effectiveSyncText, initial: true) { _, next in
            guard syncReplyEnabled else { return }
            bridge?.syncReply(next)
        }
        .onChange(of: sessionReplyText) { _, currentSessionReply in
            guard syncReplyEnabled else { return }
            if currentSessionReply != effectiveSyncText {
                bridge?.syncReply(effectiveSyncText)
            }
        }
    }

    @ViewBuilder
    private func replyHeader(_ parsedReply: FlintReplyParser.Parsed) -> some View {
        HStack(spacing: 6) {
            SwiftUI.Text("Reply")
                .font(FlintTheme.Typography.caption)
                .foregroundStyle(FlintTheme.labelSecondary)

            if !parsedReply.links.isEmpty {
                ForEach(parsedReply.links) { link in
                    Button {
                        FlintHaptics.lightTap()
                        bridge?.openURL(link.url)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: link.isMaps ? "map.fill" : "link")
                                .font(FlintTheme.Typography.caption.weight(.semibold))
                            SwiftUI.Text(link.label)
                                .font(FlintTheme.Typography.caption.weight(.semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(FlintTheme.accentText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(FlintTheme.accentSoft, in: Capsule())
                        .frame(minWidth: FlintTheme.Spacing.minTouchTarget, minHeight: FlintTheme.Spacing.minTouchTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(FlintPressButtonStyle(pressedScale: 0.94))
                    .accessibilityLabel("Open \(link.label)")
                }
            }
        }
    }

    private func primaryActionButton(_ parsedReply: FlintReplyParser.Parsed, fullWidth: Bool) -> some View {
        Button {
            guard canSend else { return }
            if isMirroredLive {
                FlintHaptics.success()
            } else {
                FlintHaptics.send()
            }
            bridge?.send(text: trimmedText, cardTitle: cardTitle, cardSubtitle: cardSubtitle)
        } label: {
            HStack(spacing: 5) {
                SwiftUI.Text(resolvedButtonLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(fullWidth ? 0.5 : 1)
                Image(systemName: resolvedButtonIcon)
            }
            .font(.body.weight(.bold))
            .dynamicTypeSize(.large...)
            .foregroundStyle(canSend ? FlintTheme.onAccent : FlintTheme.labelSecondary)
            .padding(.horizontal, 14)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(minWidth: FlintTheme.Spacing.minTouchTarget, minHeight: FlintTheme.Spacing.minTouchTarget)
            .background(canSend ? FlintTheme.accent : FlintTheme.surfaceSecondary, in: Capsule())
            .contentShape(Rectangle())
        }
        .buttonStyle(FlintPressButtonStyle(pressedScale: 0.95))
        .disabled(!canSend)
        .accessibilityLabel("\(resolvedButtonLabel): \(parsedReply.displayBody)")
    }
}
