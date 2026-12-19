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

    private var totalAmount: Double {
        expenses.reduce(0) { $0 + max(0, $1.amount) }
    }

    private var computedShares: [FlintSplitMath.PersonShare] {
        FlintSplitMath.compute(total: totalAmount, people: people, shares: shares)
    }

    private var includedCount: Int {
        computedShares.filter(\.included).count
    }

    private var usesDayUnit: Bool {
        guard let unit else { return false }
        let u = unit.lowercased()
        return u.hasPrefix("day") || u == "d" || u.hasPrefix("night")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header: Total + expense pills
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    SwiftUI.Text(FlintSplitMath.formatCurrency(totalAmount, currency: currency))
                        .font(FlintTheme.Typography.numericLarge)
                        .foregroundStyle(FlintTheme.labelPrimary)

                    Spacer()

                    SwiftUI.Text("\(includedCount) of \(people.count) splitting")
                        .font(FlintTheme.Typography.caption)
                        .monospacedDigit()
                        .foregroundStyle(FlintTheme.labelTertiary)
                }

                if !expenses.isEmpty {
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
            .padding(.vertical, 9)

            Divider()

            // Per-person rows
            ForEach(Array(computedShares.enumerated()), id: \.element.name) { index, person in
                HStack(spacing: 10) {
                    Button {
                        togglePerson(person.name, currentWeight: person.weight)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: person.included ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 19, weight: .medium))
                                .foregroundStyle(person.included ? FlintTheme.accent : FlintTheme.labelTertiary)

                            SwiftUI.Text(person.name)
                                .font(FlintTheme.Typography.bodyMedium)
                                .foregroundStyle(person.included ? FlintTheme.labelPrimary : FlintTheme.labelTertiary)
                                .strikethrough(!person.included, color: FlintTheme.labelTertiary)
                        }
                        .frame(minHeight: 40, alignment: .leading)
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
                                .foregroundStyle(isReducedWeight(person.weight) ? FlintTheme.accent : FlintTheme.labelSecondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    isReducedWeight(person.weight) ? FlintTheme.accentSoft : FlintTheme.surfaceSecondary,
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(FlintPressButtonStyle(pressedScale: 0.95))
                        .accessibilityLabel("Adjust share for \(person.name)")
                    }

                    SwiftUI.Text(person.included ? FlintSplitMath.formatCurrency(Double(person.amount), currency: currency) : "—")
                        .font(FlintTheme.Typography.numeric)
                        .foregroundStyle(person.included ? FlintTheme.labelPrimary : FlintTheme.labelTertiary)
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
    }

    private func togglePerson(_ name: String, currentWeight: Double) {
        FlintHaptics.selection()
        let update = {
            var next = shares
            if currentWeight > 0 {
                rememberedWeights[name] = currentWeight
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
        if let idx = steps.firstIndex(where: { abs($0 - current) < 0.05 }) {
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
        if usesDayUnit {
            let shortUnit = (unit?.lowercased().hasPrefix("night") == true) ? "n" : "d"
            if abs(weight - weight.rounded()) < 0.05 {
                return "\(Int(weight.rounded()))\(shortUnit)"
            }
            return String(format: "%.1f%@", weight, shortUnit)
        }
        if abs(weight - 0.5) < 0.05 { return "½×" }
        if abs(weight - weight.rounded()) < 0.05 { return "\(Int(weight.rounded()))×" }
        return String(format: "%.1f×", weight)
    }

    private func isReducedWeight(_ weight: Double) -> Bool {
        let maxW = shares.values.max() ?? 1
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
        case .accent: return FlintTheme.accent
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
                .font(.system(size: 15, weight: .semibold))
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
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(FlintTheme.accent)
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
                        .foregroundStyle(FlintTheme.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(FlintTheme.accentSoft, in: Capsule())
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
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

// MARK: - Reply (Hero Component)

/// Required final child of every Screen. Shows the exact chat message as it updates live from $variables (compose text using + and @SplitSummary/@Join/@FormatPrice) and holds the Send button.
@OpenUIComponent
struct Reply: View {
    var text: String
    var sendLabel: String = "Send"
    var cardTitle: String?
    var cardSubtitle: String?

    @Environment(\.flintBridge) private var bridge
    @Environment(\.flintInsidePinnedDock) private var isPinnedDock
    @Environment(\.openUIIsStreaming) private var isStreaming
    @Environment(\.colorScheme) private var colorScheme

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSend: Bool {
        !trimmedText.isEmpty && !isStreaming
    }

    var body: some View {
        let bubble = HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                SwiftUI.Text("Reply")
                    .font(FlintTheme.Typography.badge)
                    .foregroundStyle(FlintTheme.labelTertiary)

                SwiftUI.Text(trimmedText.isEmpty ? "Choose options above…" : trimmedText)
                    .font(FlintTheme.Typography.reply)
                    .foregroundStyle(trimmedText.isEmpty ? FlintTheme.labelTertiary : FlintTheme.labelPrimary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                guard canSend else { return }
                FlintHaptics.send()
                bridge?.send(text: trimmedText, cardTitle: cardTitle, cardSubtitle: cardSubtitle)
            } label: {
                HStack(spacing: 4) {
                    SwiftUI.Text(sendLabel.isEmpty ? "Send" : sendLabel)
                        .font(.system(.subheadline, design: .default, weight: .semibold))
                    Image(systemName: "arrow.up")
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(canSend ? FlintTheme.accent : FlintTheme.accent.opacity(0.38), in: Capsule())
                .frame(minHeight: FlintTheme.Spacing.minTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(FlintPressButtonStyle(pressedScale: 0.96))
            .disabled(!canSend)
            .accessibilityLabel("\(sendLabel): \(trimmedText)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 7)
        .padding(.vertical, 5)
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
                        .padding(.bottom, 8)
                }
                .background(.regularMaterial)
            } else {
                bubble
            }
        }
        .onChange(of: trimmedText, initial: true) { _, next in
            bridge?.syncReply(next)
        }
    }
}
