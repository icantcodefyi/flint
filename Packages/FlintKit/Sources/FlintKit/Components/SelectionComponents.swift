import OpenUI
import SwiftUI

// MARK: - Choice Binding Union

@OpenUIName("ChoiceValue")
@OpenUIModel
enum ChoiceValue {
    case single(String)
    case multi([String])
}

// MARK: - Choices

/// Single or multi-select chips bound to a $variable (string for single, string[] for multiple: true). Great for times, cuisines, headcount, or tags.
@OpenUIComponent
struct Choices: View {
    var options: [String]
    @OpenUIBinding var selected: ChoiceValue
    var multiple: Bool = false
    var label: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selectedSet: Set<String> {
        switch selected {
        case .single(let value):
            return value.isEmpty ? [] : [value]
        case .multi(let values):
            return Set(values)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: FlintTheme.Spacing.xs) {
            if let label, !label.isEmpty {
                Caption(text: label, trailing: multiple && !selectedSet.isEmpty ? "\(selectedSet.count) selected" : nil)
            }

            FlintFlowLayout(horizontalSpacing: 6, verticalSpacing: 0) {
                ForEach(options, id: \.self) { option in
                    let isSelected = selectedSet.contains(option)
                    Button {
                        toggle(option)
                    } label: {
                        HStack(spacing: 4) {
                            if multiple && isSelected {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.bold))
                            }
                            SwiftUI.Text(option)
                                .font(.body.weight(isSelected ? .bold : .medium))
                                .dynamicTypeSize(.large...)
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6.5)
                        .frame(minHeight: 34)
                        .foregroundStyle(isSelected ? FlintTheme.onAccent : FlintTheme.labelPrimary)
                        .background(
                            isSelected ? FlintTheme.accent : FlintTheme.surface,
                            in: Capsule()
                        )
                        .overlay {
                            if !isSelected {
                                Capsule().strokeBorder(FlintTheme.separator.opacity(0.45), lineWidth: 0.5)
                            }
                        }
                        .frame(minWidth: FlintTheme.Spacing.minTouchTarget, minHeight: FlintTheme.Spacing.minTouchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(FlintPressButtonStyle())
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    private func toggle(_ option: String) {
        FlintHaptics.selection()
        let update = {
            if multiple {
                var current: [String]
                switch selected {
                case .multi(let arr): current = arr
                case .single(let single): current = single.isEmpty ? [] : [single]
                }
                if let idx = current.firstIndex(of: option) {
                    current.remove(at: idx)
                } else {
                    current.append(option)
                }
                selected = .multi(current)
            } else {
                selected = .single(option)
            }
        }
        if reduceMotion {
            update()
        } else {
            withAnimation(FlintTheme.Motion.snappy) { update() }
        }
    }
}

// MARK: - TimePicker

/// Horizontal time chips bound to $selected (string) with an optional inline Custom +/-15m adjuster.
@OpenUIComponent
struct TimePicker: View {
    var options: [String]
    @OpenUIBinding var selected: String
    var label: String?
    var allowCustom: Bool = true

    @State private var showingCustom = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isCustomActive: Bool {
        !selected.isEmpty && !options.contains(selected)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: FlintTheme.Spacing.xs) {
            if let label, !label.isEmpty {
                Caption(text: label, trailing: selected.isEmpty ? nil : selected)
                    .padding(.horizontal, FlintTheme.Spacing.canvasInset)
            }

            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(options, id: \.self) { option in
                        let isSelected = selected == option
                        Button {
                            FlintHaptics.selection()
                            withAnimation(reduceMotion ? nil : FlintTheme.Motion.snappy) {
                                selected = option
                                showingCustom = false
                            }
                        } label: {
                            SwiftUI.Text(option)
                                .font(.body.weight(.bold).monospacedDigit())
                                .dynamicTypeSize(.large...)
                                .lineLimit(1)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6.5)
                                .frame(minHeight: 34)
                                .foregroundStyle(isSelected ? FlintTheme.onAccent : FlintTheme.labelPrimary)
                                .background(
                                    isSelected ? FlintTheme.accent : FlintTheme.surface,
                                    in: Capsule()
                                )
                                .overlay {
                                    if !isSelected {
                                        Capsule().strokeBorder(FlintTheme.separator.opacity(0.45), lineWidth: 0.5)
                                    }
                                }
                                .frame(minWidth: FlintTheme.Spacing.minTouchTarget, minHeight: FlintTheme.Spacing.minTouchTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(FlintPressButtonStyle())
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }

                    if allowCustom {
                        Button {
                            FlintHaptics.lightTap()
                            withAnimation(reduceMotion ? nil : FlintTheme.Motion.snappy) {
                                showingCustom.toggle()
                                if selected.isEmpty, let first = options.first {
                                    selected = first
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "clock")
                                    .font(.caption.weight(.semibold))
                                SwiftUI.Text(isCustomActive ? selected : "Custom")
                                    .font(.system(.footnote, design: .default, weight: .semibold).monospacedDigit())
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6.5)
                            .frame(minHeight: 34)
                            .foregroundStyle(isCustomActive || showingCustom ? FlintTheme.accentText : FlintTheme.labelSecondary)
                            .background(
                                (isCustomActive || showingCustom) ? FlintTheme.accentSoft : FlintTheme.surfaceSecondary,
                                in: Capsule()
                            )
                            .overlay {
                                if isCustomActive || showingCustom {
                                    Capsule().strokeBorder(FlintTheme.accentStroke, lineWidth: 1)
                                }
                            }
                            .frame(minWidth: FlintTheme.Spacing.minTouchTarget, minHeight: FlintTheme.Spacing.minTouchTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(FlintPressButtonStyle())
                    }
                }
            }
            .contentMargins(.horizontal, FlintTheme.Spacing.canvasInset, for: .scrollContent)
            .scrollIndicators(.hidden)

            if allowCustom && showingCustom {
                HStack(spacing: FlintTheme.Spacing.sm) {
                    adjustButton(label: "-15m", minutes: -15)
                    adjustButton(label: "-5m", minutes: -5)
                    Spacer(minLength: 4)
                    SwiftUI.Text(selected.isEmpty ? "6:00 PM" : selected)
                        .font(FlintTheme.Typography.numeric)
                        .foregroundStyle(FlintTheme.labelPrimary)
                        .contentTransition(.numericText())
                    Spacer(minLength: 4)
                    adjustButton(label: "+5m", minutes: 5)
                    adjustButton(label: "+15m", minutes: 15)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous)
                        .strokeBorder(FlintTheme.separator.opacity(0.4), lineWidth: 0.5)
                }
                .padding(.horizontal, FlintTheme.Spacing.canvasInset)
                .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
            }
        }
    }

    private func adjustButton(label: String, minutes: Int) -> some View {
        Button {
            FlintHaptics.lightTap()
            let updated = Self.shiftTime(selected.isEmpty ? (options.first ?? "6:00 PM") : selected, byMinutes: minutes)
            withAnimation(reduceMotion ? nil : FlintTheme.Motion.snappy) {
                selected = updated
            }
        } label: {
            SwiftUI.Text(label)
                .font(FlintTheme.Typography.caption)
                .monospacedDigit()
                .foregroundStyle(FlintTheme.labelPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .frame(minHeight: 32)
                .background(FlintTheme.surfaceSecondary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .frame(minWidth: FlintTheme.Spacing.minTouchTarget, minHeight: FlintTheme.Spacing.minTouchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(FlintPressButtonStyle())
    }

    nonisolated static func shiftTime(_ text: String, byMinutes delta: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let formatters: [DateFormatter] = ["h:mm a", "h a", "H:mm"].map { fmt in
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = fmt
            return df
        }
        var parsed: Date?
        var use24h = false
        for (idx, df) in formatters.enumerated() {
            if let date = df.date(from: trimmed) {
                parsed = date
                use24h = (idx == 2)
                break
            }
        }
        let base = parsed ?? formatters[0].date(from: "6:00 PM") ?? Date()
        let next = Calendar(identifier: .gregorian).date(byAdding: .minute, value: delta, to: base) ?? base
        let out = DateFormatter()
        out.locale = Locale(identifier: "en_US_POSIX")
        out.dateFormat = use24h ? "HH:mm" : "h:mm a"
        return out.string(from: next)
    }
}

// MARK: - Stepper

/// Compact numeric stepper row bound to $value (number), e.g. Stepper("People", $guests, 1, 12, 1, "people").
@OpenUIName("Stepper")
@OpenUIComponent
struct FlintStepper: View {
    var label: String
    @OpenUIBinding var value: Int
    var min: Int = 1
    var max: Int = 20
    var step: Int = 1
    var unit: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var canDecrement: Bool { value - Swift.max(1, step) >= min }
    private var canIncrement: Bool { value + Swift.max(1, step) <= max }

    private var formattedValue: String {
        guard let unit, !unit.isEmpty else { return "\(value)" }
        let trimmed = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        if ["₹", "$", "€", "£", "¥", "INR", "USD", "EUR", "GBP"].contains(trimmed) {
            return FlintSplitMath.formatCurrency(Double(value), currency: trimmed)
        }
        return "\(value) \(trimmed)"
    }

    var body: some View {
        HStack(spacing: FlintTheme.Spacing.md) {
            SwiftUI.Text(label)
                .font(FlintTheme.Typography.bodyMedium)
                .foregroundStyle(FlintTheme.labelPrimary)

            Spacer(minLength: FlintTheme.Spacing.sm)

            SwiftUI.Text(formattedValue)
                .font(FlintTheme.Typography.numeric)
                .foregroundStyle(FlintTheme.labelSecondary)
                .contentTransition(.numericText())

            HStack(spacing: 1) {
                stepperButton(
                    systemName: "minus",
                    accessibilityLabel: "Decrease \(label)",
                    enabled: canDecrement
                ) {
                    apply(Swift.max(min, value - Swift.max(1, step)))
                }
                Rectangle()
                    .fill(FlintTheme.separator.opacity(0.45))
                    .frame(width: 0.5, height: 18)
                stepperButton(
                    systemName: "plus",
                    accessibilityLabel: "Increase \(label)",
                    enabled: canIncrement
                ) {
                    apply(Swift.min(max, value + Swift.max(1, step)))
                }
            }
            .background {
                Capsule()
                    .fill(FlintTheme.surfaceSecondary)
                    .frame(height: 36)
            }
        }
        .padding(.leading, FlintTheme.Spacing.md)
        .padding(.trailing, FlintTheme.Spacing.xs)
        .padding(.vertical, 2)
        .frame(minHeight: FlintTheme.Spacing.minTouchTarget)
        .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous)
                .strokeBorder(FlintTheme.separator.opacity(0.35), lineWidth: 0.5)
        }
    }

    private func stepperButton(
        systemName: String,
        accessibilityLabel: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(enabled ? FlintTheme.labelPrimary : FlintTheme.labelTertiary)
                .frame(minWidth: FlintTheme.Spacing.minTouchTarget, minHeight: FlintTheme.Spacing.minTouchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(FlintPressButtonStyle(pressedScale: 0.92))
        .disabled(!enabled)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(formattedValue)
    }

    private func apply(_ next: Int) {
        FlintHaptics.lightTap()
        if reduceMotion {
            value = next
        } else {
            withAnimation(FlintTheme.Motion.snappy) { value = next }
        }
    }
}

// MARK: - Toggle

/// Native switch row bound to $checked (boolean). Use for binary options like "Include UPI link" or "Split evenly".
@OpenUIName("Toggle")
@OpenUIComponent
struct FlintToggle: View {
    var label: String
    @OpenUIBinding var checked: Bool
    var detail: String?

    var body: some View {
        SwiftUI.Toggle(isOn: Binding(
            get: { checked },
            set: { next in
                FlintHaptics.lightTap()
                checked = next
            }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                SwiftUI.Text(label)
                    .font(FlintTheme.Typography.bodyMedium)
                    .foregroundStyle(FlintTheme.labelPrimary)
                if let detail, !detail.isEmpty {
                    SwiftUI.Text(detail)
                        .font(FlintTheme.Typography.caption)
                        .foregroundStyle(FlintTheme.labelSecondary)
                }
            }
        }
        .tint(FlintTheme.accent)
        .padding(.horizontal, FlintTheme.Spacing.md)
        .padding(.vertical, 8)
        .frame(minHeight: FlintTheme.Spacing.minTouchTarget)
        .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous)
                .strokeBorder(FlintTheme.separator.opacity(0.35), lineWidth: 0.5)
        }
    }
}

// MARK: - Checklist

/// Interactive checklist of items bound to $checked (string[] of checked item names). Use @Join($checked, ", ") in Reply.
@OpenUIComponent
struct Checklist: View {
    var items: [String]
    @OpenUIBinding var checked: [String]
    var title: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: FlintTheme.Spacing.xs) {
            if let title, !title.isEmpty {
                Caption(text: title, trailing: "\(checked.count)/\(items.count)")
            }

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    let isChecked = checked.contains(item)
                    Button {
                        toggle(item)
                    } label: {
                        HStack(spacing: FlintTheme.Spacing.sm + 2) {
                            Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                .font(.body.weight(.semibold))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(isChecked ? FlintTheme.onAccent : FlintTheme.labelTertiary, FlintTheme.accent)

                            SwiftUI.Text(item)
                                .font(FlintTheme.Typography.body)
                                .foregroundStyle(isChecked ? FlintTheme.labelSecondary : FlintTheme.labelPrimary)
                                .strikethrough(isChecked, color: FlintTheme.labelTertiary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, FlintTheme.Spacing.md)
                        .padding(.vertical, 10)
                        .frame(minHeight: FlintTheme.Spacing.minTouchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(FlintPressButtonStyle(pressedScale: 0.99))

                    if index < items.count - 1 {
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
    }

    private func toggle(_ item: String) {
        FlintHaptics.lightTap()
        let update = {
            if let idx = checked.firstIndex(of: item) {
                checked.remove(at: idx)
            } else {
                checked.append(item)
            }
        }
        if reduceMotion {
            update()
        } else {
            withAnimation(FlintTheme.Motion.snappy) { update() }
        }
    }
}

// MARK: - Nudges

/// Up to three short follow-up refinement chips written for this screen (e.g. Nudges(["Cheaper", "Closer", "Later"])).
/// Tapping a chip sends @ToAssistant to refine the current screen in place while preserving chosen bindings.
@OpenUIComponent
struct Nudges: View {
    var options: [String]

    @Environment(\.flintBridge) private var bridge
    @Environment(\.openUIIsStreaming) private var isStreaming

    private var clampedOptions: [String] {
        Array(
            options
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .prefix(3)
        )
    }

    var body: some View {
        if !clampedOptions.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(clampedOptions, id: \.self) { option in
                        Button {
                            FlintHaptics.selection()
                            bridge?.triggerNudge(option)
                        } label: {
                            HStack(spacing: 4) {
                                SwiftUI.Text(option)
                                    .font(FlintTheme.Typography.caption)
                                    .foregroundStyle(FlintTheme.labelSecondary)
                                    .lineLimit(1)
                                Image(systemName: "arrow.up.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(FlintTheme.labelTertiary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .frame(minHeight: 32)
                            .background(FlintTheme.surfaceSecondary, in: Capsule())
                            .overlay {
                                Capsule()
                                    .strokeBorder(FlintTheme.separator.opacity(0.38), lineWidth: 0.5)
                            }
                            .frame(minWidth: FlintTheme.Spacing.minTouchTarget, minHeight: FlintTheme.Spacing.minTouchTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(FlintPressButtonStyle(pressedScale: 0.96))
                        .disabled(isStreaming)
                        .accessibilityLabel("Refine: \(option)")
                    }
                }
            }
            .contentMargins(.horizontal, FlintTheme.Spacing.canvasInset, for: .scrollContent)
            .scrollIndicators(.hidden)
        }
    }
}

// MARK: - Wrapping Flow Layout for Chips

struct FlintFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 8
    var verticalSpacing: CGFloat = 8

    init(spacing: CGFloat = 8) {
        self.horizontalSpacing = spacing
        self.verticalSpacing = spacing
    }

    init(horizontalSpacing: CGFloat = 8, verticalSpacing: CGFloat = 8) {
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
            totalWidth = max(totalWidth, min(maxWidth, x - horizontalSpacing))
        }
        return CGSize(width: totalWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
