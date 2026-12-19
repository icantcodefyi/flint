import UIKit

/// The 3-slot top bar above the keys, drawn as Apple's iOS 26 predictive bar is (measured in
/// the iOS 27.2 simulator): SF 17 pt regular in muted ink, slots a third of the keyboard wide,
/// 1 × 24 pt dividers ending on the thirds, and a pending autocorrection as a full-slot
/// capsule with the dividers beside it hidden. On an iPhone the strip is Apple's whole 44 pt
/// bar (`KeyboardMetrics.appleBar`): words, dividers and the cell-wide 38 pt bubble on Apple's
/// line, 25 pt below the keyboard's top edge (`KeyboardMetrics.stripTextCenter`). Before it was
/// measured (iOS 18) it is the bar from its pill's top down (38 pt), with a small chip around a
/// word instead of the capsule. The centred
/// `Undo dictation` chip or a status message replaces the slots when needed.
@MainActor
final class KeyboardStripView: UIView {
    var palette = FullKeyboardPalette(isDark: false) { didSet { if palette != oldValue { applyPalette() } } }
    /// Hosted in iOS's platter (not a snapshot scene's own backdrop).
    var inSystemPlatter = true {
        didSet {
            guard inSystemPlatter != oldValue else { return }
            for button in slotButtons { button.inSystemPlatter = inSystemPlatter }
            setNeedsLayout()
        }
    }
    /// Each slot's frame in this view, from `KeyboardLayout.stripSlotFrames`; thirds of the
    /// view until the keyboard lays it out.
    var slotFrames: [CGRect]? { didSet { if slotFrames != oldValue { setNeedsLayout(); setNeedsDisplay() } } }
    /// Where the words and dividers centre, from the strip's top (`KeyboardMetrics.stripTextCenter`).
    var textCenterY: CGFloat? {
        didSet {
            guard textCenterY != oldValue else { return }
            for button in slotButtons { button.textCenterY = textCenterY }
            setNeedsLayout()
        }
    }
    /// A suggestion's chip and the dividers' height (`KeyboardMetrics.stripChipHeight`).
    var chipHeight: CGFloat? {
        didSet {
            guard chipHeight != oldValue else { return }
            for button in slotButtons { button.chipHeight = chipHeight }
            setNeedsLayout()
        }
    }
    /// The strip is Apple's bar (`KeyboardMetrics.appleBar`): a pending word gets Apple's bubble,
    /// its cell's width, and the dividers beside it hide, as Apple's do.
    var appleBar = false {
        didSet {
            guard appleBar != oldValue else { return }
            for button in slotButtons { button.fillsCell = appleBar }
            setNeedsLayout()
        }
    }
    /// The Hex key has a cell of its own at the strip's end (Apple's bar): a divider stands
    /// between it and the slot beside it, as between Apple's icon and its first cell.
    var dividerBesideHex = false { didSet { if dividerBesideHex != oldValue { setNeedsLayout() } } }
    /// How far the pills sit in from the strip's top and bottom (`KeyboardMetrics.stripInset`).
    var pillInset: CGFloat = 0.5 {
        didSet {
            guard pillInset != oldValue else { return }
            for button in slotButtons { button.pillInset = pillInset }
            setNeedsLayout()
        }
    }
    var onSelectSuggestion: ((KeyboardSuggestion) -> Void)?

    private let slotButtons = [SlotButton(), SlotButton(), SlotButton()]
    private var currentSuggestions: [KeyboardSuggestion] = []
    var hexOnLeading = false
    var appearing = true
    private var animates: Bool { window != nil && !appearing }
    /// Between slots 0 and 1, slots 1 and 2, and beside the Hex key.
    private let dividers: [CALayer] = [CALayer(), CALayer(), CALayer()]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw

        for divider in dividers {
            divider.opacity = 0
            layer.addSublayer(divider)
        }
        for (index, button) in slotButtons.enumerated() {
            button.tag = index
            button.addTarget(self, action: #selector(handleSlotTap(_:)), for: .touchUpInside)
            addSubview(button)
        }
        applyPalette()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func update(_ suggestions: [KeyboardSuggestion]) {
        currentSuggestions = Array(suggestions.prefix(3))
        applyPalette()
    }
    private func applyPalette() {
        let slots = Self.slots(for: currentSuggestions)
        for (idx, button) in slotButtons.enumerated() {
            let item = slots.firstIndex(of: idx).map { currentSuggestions[$0] }
            button.configure(with: item, palette: palette, animated: animates)
        }
        setNeedsLayout()
        updateDividers(animated: animates)
    }
    /// Which slot shows each suggestion: in order, except a lone emoji, swiped word or reading
    /// of one, which takes the centre. A revert keeps the left slot.
    static func slots(for suggestions: [KeyboardSuggestion]) -> [Int] {
        if suggestions.count == 1, ![.keepLiteral, .secondary, .revert].contains(suggestions[0].kind) { return [1] }
        return Array(suggestions.indices.prefix(3))
    }
    private var contentCenterY: CGFloat {
        textCenterY ?? bounds.height * 0.5
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let slots = currentSlotFrames
        for (idx, button) in slotButtons.enumerated() {
            button.inSystemPlatter = inSystemPlatter
            button.frame = slots[idx]
        }
        updateDividers(animated: false)
    }
    private var currentSlotFrames: [CGRect] {
        if let slotFrames, slotFrames.count == 3 { return slotFrames }
        let slotW = bounds.width / 3
        return (0..<3).map { CGRect(x: CGFloat($0) * slotW, y: 0, width: slotW, height: bounds.height) }
    }

    /// Apple's dividers: 1 pt wide, ending on the slot boundary, centred on the words' line, no
    /// taller than a chip (24 pt where there's room), and only between two filled slots (nothing
    /// to show, no dividers, as Apple's bar in a field it offers nothing for). Apple's bar hides
    /// both beside its bubble, and the one beside a revert. The last stands beside the Hex key.
    private var dividerFrames: [CGRect?] {
        let none: [CGRect?] = [nil, nil, nil]
        guard bounds.width > 60 else { return none }
        let reverting = currentSuggestions.first?.kind == .revert
        let lineH: CGFloat = min(24, bounds.height - 2, chipHeight ?? .infinity, 2 * contentCenterY)
        let y = contentCenterY - lineH / 2
        let slots = Self.slots(for: currentSuggestions)
        let filled = Set(slots)
        let bubbled: Set<Int> = appleBar ? Set(zip(currentSuggestions, slots).filter { $0.0.willAutoReplace || $0.0.kind == .revert }.map(\.1)) : []
        var frames = none
        for (index, slot) in currentSlotFrames.prefix(2).enumerated()
        where slot.maxX < bounds.width - 1 && filled.contains(index) && filled.contains(index + 1) && !(reverting && index == 0)
            && !bubbled.contains(index) && !bubbled.contains(index + 1) {
            frames[index] = CGRect(x: slot.maxX - 1, y: y, width: 1, height: lineH)
        }
        let besideHex = hexOnLeading ? 0 : 2
        if dividerBesideHex, filled.contains(besideHex), !bubbled.contains(besideHex) {
            frames[2] = CGRect(x: hexOnLeading ? 0 : bounds.width - 1, y: y, width: 1, height: lineH)
        }
        return frames
    }

    /// Each divider fades in and out with the words beside it (at once at first paint).
    private func updateDividers(animated: Bool) {
        let frames = dividerFrames
        let fades = animated && animates
        for (layer, frame) in zip(dividers, frames) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if let frame { layer.frame = frame }
            layer.backgroundColor = palette.stripDivider.cgColor
            CATransaction.commit()
            let target: Float = frame == nil ? 0 : 1
            guard layer.opacity != target else { continue }
            if fades {
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = (layer.presentation() ?? layer).opacity
                fade.toValue = target
                fade.duration = UIAccessibility.isReduceMotionEnabled ? 0.12 : (target == 1 ? SlotButton.letterIn : SlotButton.letterOut)
                fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
                layer.add(fade, forKey: "opacity")
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.opacity = target
            CATransaction.commit()
        }
    }
    @objc private func handleSlotTap(_ sender: SlotButton) {
        guard let item = Self.slots(for: currentSuggestions).firstIndex(of: sender.tag) else { return }
        onSelectSuggestion?(currentSuggestions[item])
    }

    /// One suggestion slot backed by a crisp static `UILabel` and capsule `UIView` (zero
    /// `CADisplayLink`s or per-frame CoreGraphics glyph layout).
    private final class SlotButton: UIControl {
        var inSystemPlatter = true { didSet { if inSystemPlatter != oldValue { updateVisuals() } } }
        var pillInset: CGFloat = 0.5 { didSet { if pillInset != oldValue { setNeedsLayout() } } }
        var textCenterY: CGFloat? { didSet { if textCenterY != oldValue { setNeedsLayout() } } }
        var chipHeight: CGFloat? { didSet { if chipHeight != oldValue { setNeedsLayout() } } }
        /// Apple's bar: the bubble fills the slot across, from `pillInset` down `chipHeight`.
        var fillsCell = false { didSet { if fillsCell != oldValue { setNeedsLayout() } } }

        static let letterIn: CFTimeInterval = 0.25
        static let letterOut: CFTimeInterval = 0.2
        private static let chipPadding: CGFloat = 12
        private static let revertArrowSize: CGFloat = 13
        private static let revertArrowGap: CGFloat = 5
        private static let wordFont = UIFont.systemFont(ofSize: 17, weight: .regular)
        private static let smallWordFont = UIFont.systemFont(ofSize: 15, weight: .regular)
        private static let emojiFont = UIFont.systemFont(ofSize: 22, weight: .regular)
        private static let revertArrowImage = UIImage(
            systemName: "arrow.uturn.backward",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: revertArrowSize, weight: .medium)
        )?.withRenderingMode(.alwaysTemplate)

        private var suggestion: KeyboardSuggestion?
        private var palette = FullKeyboardPalette(isDark: false)
        private let pillView = UIView()
        private let label = UILabel()
        private var revertArrowView: UIImageView?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isOpaque = false
            backgroundColor = .clear
            isAccessibilityElement = false
            isUserInteractionEnabled = false
            accessibilityTraits = .button

            pillView.isUserInteractionEnabled = false
            pillView.isHidden = true
            pillView.layer.cornerCurve = .circular
            addSubview(pillView)

            label.isUserInteractionEnabled = false
            label.textAlignment = .center
            label.lineBreakMode = .byTruncatingTail
            label.isHidden = true
            addSubview(label)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override var isHighlighted: Bool {
            didSet {
                guard isHighlighted != oldValue else { return }
                updateVisuals()
                setNeedsLayout()
            }
        }

        func configure(with suggestion: KeyboardSuggestion?, palette: FullKeyboardPalette, animated _: Bool) {
            self.suggestion = suggestion
            self.palette = palette
            isAccessibilityElement = suggestion != nil
            isUserInteractionEnabled = suggestion != nil
            accessibilityLabel = suggestion?.displayText
            accessibilityHint = suggestion?.kind == .revert ? String(localized: "Undoes the autocorrection") : nil
            label.text = suggestion?.displayText
            label.isHidden = suggestion == nil
            if suggestion?.kind == .revert, revertArrowView == nil {
                let arrow = UIImageView(image: Self.revertArrowImage)
                arrow.isUserInteractionEnabled = false
                addSubview(arrow)
                revertArrowView = arrow
            }
            revertArrowView?.isHidden = suggestion?.kind != .revert
            updateVisuals()
            setNeedsLayout()
        }

        private static func bubbled(_ suggestion: KeyboardSuggestion) -> Bool {
            suggestion.willAutoReplace || suggestion.kind == .revert
        }

        private func updateVisuals() {
            guard let suggestion else {
                pillView.isHidden = true
                revertArrowView?.isHidden = true
                return
            }
            let showsPill = Self.bubbled(suggestion) || isHighlighted
            pillView.isHidden = !showsPill
            if showsPill {
                pillView.backgroundColor = isHighlighted ? palette.stripPillPressedFill : palette.stripPillFill
            }
            let ink = showsPill ? palette.stripPillText : palette.stripText
            label.textColor = ink
            revertArrowView?.tintColor = ink
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let suggestion, bounds.width > 0 else { return }
            let midY = textCenterY ?? bounds.height * 0.5
            let isRevert = suggestion.kind == .revert
            let arrowRoom = isRevert ? Self.revertArrowSize + Self.revertArrowGap : 0
            let textMidX = (bounds.width - arrowRoom) / 2
            let maxTextW = max(20, bounds.width - 12 - arrowRoom)

            let primaryFont = suggestion.kind == .emoji ? Self.emojiFont : Self.wordFont
            label.font = primaryFont
            var measured = label.sizeThatFits(CGSize(width: .greatestFiniteMagnitude, height: bounds.height))
            if suggestion.kind != .emoji, measured.width > maxTextW {
                label.font = Self.smallWordFont
                measured = label.sizeThatFits(CGSize(width: .greatestFiniteMagnitude, height: bounds.height))
            }
            let wordW = min(maxTextW, ceil(measured.width))
            let wordH = ceil(measured.height)
            let wordX = textMidX - wordW / 2
            label.frame = CGRect(x: wordX, y: midY - wordH / 2, width: wordW, height: wordH)

            if isRevert, let arrow = revertArrowView {
                let size = arrow.intrinsicContentSize
                arrow.frame = CGRect(
                    x: wordX + wordW + Self.revertArrowGap,
                    y: midY - size.height / 2,
                    width: size.width,
                    height: size.height
                )
            }

            if !pillView.isHidden {
                let chipH = chipHeight ?? max(22, bounds.height - 2 * pillInset)
                let chipW = min(bounds.width, wordW + arrowRoom + 2 * Self.chipPadding)
                let chip = fillsCell
                    ? CGRect(x: 0, y: midY - chipH / 2, width: bounds.width, height: chipH)
                    : CGRect(
                        x: max(0, min(bounds.width - chipW, wordX - (chipW - wordW - arrowRoom) / 2)),
                        y: midY - chipH / 2,
                        width: chipW,
                        height: chipH
                    )
                pillView.frame = chip
                pillView.layer.cornerRadius = chip.height / 2
            }
        }

        func debugSample() -> (Double, Double) {
            let x = suggestion == nil ? -1 : Double(label.frame.minX + frame.minX)
            return (1, x)
        }
    }
}
nonisolated extension KeyboardMetrics {
    /// The suggestion strip is Apple's predictive bar from the top of its suggestion pill down.
    /// Apple's bar is 44 pt from its panel's edge, the pill around a suggested word starts 6 pt
    /// down, and row 1's keycaps start about 8 pt under the bar (51.7 pt down, iPhone 17 Pro,
    /// iOS 27.2). So the strip is 38 pt, then the same 8 pt gap, and row 1 starts 46 pt down.
    /// iOS 26 and later draw about 17 pt of their own panel above a third-party keyboard in some
    /// presentations and nothing in others (Hex, Gboard and SwiftKey alike on an iPhone 17 Pro,
    /// iOS 27.2: Notes has it, a Safari form's first focus doesn't), and a keyboard can't tell
    /// which, so the strip carries its own room above the words. It was 27 pt, the part of
    /// Apple's bar below that band: without the band the words sat 9 pt under the keyboard's top
    /// edge and a chip touched it. Everything the strip shows (suggestions, Undo dictation, the
    /// Full Access hint, the recording bar, the emoji panel's top row) lives in those 38 pt,
    /// centred on the words' line (`stripTextCenter`).
    static let stripBarHeight: CGFloat = 38
    static let stripGap: CGFloat = 8
    /// On the iPhone Duo iOS sets the keyboard in a platter with its own band above, and the
    /// strip is Apple's whole 44 pt bar, right on the keys.
    static let insetStripHeight: CGFloat = 44
    /// The Duo folded and upright: iOS's band there is 8.7 pt and Apple's keycaps start 48.7 pt
    /// below the panel's edge (iOS 27.2), so the strip is 32 pt with the iPhone's 8 pt gap.
    static let coverStripHeight: CGFloat = 32

    /// How far below the strip's top its pills (the Hex key, the recording bar) start: they
    /// centre on the words' line, 6 pt down in the phone's portrait strip, in the Duo's 44 pt
    /// bar 4 pt.
    var stripInset: CGFloat { stripTextCenter - stripPillHeight / 2 }
    /// Apple's pill starts 6 pt below its panel's edge (iOS 27.2, iPhone 17 Pro); Hex's pills
    /// start as far below the keyboard's own top edge, which is the panel's edge whenever iOS
    /// draws nothing above the keyboard.
    static let barPillTop: CGFloat = 6
    /// The pills' height. In the phone's portrait strip, even above and below the words' line
    /// from `barPillTop` down (28 pt), inside the strip. Elsewhere it's the strip less half a
    /// point above and below, at most 36 pt.
    var stripPillHeight: CGFloat {
        if appleBar { return min(Self.appleBubbleHeight, 2 * min(stripTextCenter, stripHeight - stripTextCenter)) }
        guard stripHeight == Self.stripBarHeight else { return min(stripHeight - 1, 36) }
        return 2 * min(stripTextCenter - Self.barPillTop, stripHeight - stripTextCenter)
    }

    /// Where the strip's words, dividers, chips and Hex mark centre. Apple's words sit midway
    /// between the panel's edge and row 1's keycaps (25.3 pt down, keycaps at 52 pt, iPhone 17
    /// Pro, iOS 27.2), so in the phone's portrait strip they're 26 pt above row 1, 20 pt below
    /// the keyboard's top edge. Elsewhere the strip is Apple's bar and they centre in it.
    static let barTextAboveKeys: CGFloat = 26
    var stripTextCenter: CGFloat {
        if appleBar { return stripHeight - Self.appleBarTextAboveBottom }
        return stripHeight == Self.stripBarHeight ? stripHeight + stripBottom - Self.barTextAboveKeys : stripHeight / 2
    }
    /// A suggestion's chip (an autocorrection, a pressed word, a revert) and the dividers: in
    /// the phone's portrait strip a small chip around the word, 18 pt, even above and below the
    /// words' line (not Apple's slot-wide 38 pt pill). Elsewhere the pill height.
    static let barChipHeight: CGFloat = 18
    var stripChipHeight: CGFloat {
        !appleBar && stripHeight == Self.stripBarHeight ? Self.barChipHeight : stripPillHeight
    }

    /// Apple's prediction bar, measured beside Hex on iOS 26.5 and 27.2 (iPhone 17 Pro, Air, 17 Pro
    /// Max and SE, upright and turned, light and dark, black box): 44 pt from the keyboard's top
    /// edge on every iPhone, row 1's keycaps 8 pt under it upright and 6 pt turned. Its words, its
    /// dividers and the bubble behind a pending autocorrection all centre 25 pt down (19 pt above
    /// the bar's bottom); the bubble fills its cell from 6 pt down to the bar's bottom, a 38 pt
    /// capsule, and the dividers are 1 × 24 pt, hidden beside the bubble.
    static let appleBarHeight: CGFloat = 44
    static let appleBarTurnedGap: CGFloat = 6
    static let appleBarTextAboveBottom: CGFloat = 19
    static let appleBubbleHeight: CGFloat = 38
    /// Apple's bar leads with a 59 pt cell for its writing tools icon, then a divider, then three
    /// equal cells (iPhone 17 Pro Max, iOS 27.2.1, a TestFlight tester's screenshot; the simulator
    /// shows no icon). Hex's key takes that cell at its own end of the bar.
    static let appleIconCellWidth: CGFloat = 59
    /// Hex's key in Apple's 59 pt cell: a 48 × 34 pt capsule with a 4 pt buffer beside the words.
    static let barHexKeyWidth: CGFloat = 48
    static let barHexKeyHeight: CGFloat = 34
    static let stripHexDeadBuffer: CGFloat = 4
    /// Apple's bar was measured on iOS 26 and 27 (`KeyboardLanguage.systemMajorVersion`); iOS 18
    /// is unmeasured (no simulator runtime) and keeps the 38 pt strip it always had.
    static var appleBarIsMeasured: Bool { KeyboardLanguage.systemMajorVersion >= 26 }

    /// These metrics with Apple's prediction bar for a strip: 44 pt, then 8 pt to row 1 upright or
    /// 6 pt turned. Upright the keyboard grows 6 pt upward (rows stay put) and its top edge is
    /// Apple's; turned it was already Apple's height (42 + 8 pt), and only the strip changes.
    func withAppleBar(turned: Bool) -> KeyboardMetrics {
        var m = rebuilt(stripHeight: Self.appleBarHeight, stripBottom: turned ? Self.appleBarTurnedGap : Self.stripGap)
        m.appleBar = true
        return m
    }
    /// The tallest band of the strip that is even above and below the words' line, from the
    /// strip's top: what fills the strip (the Full Access hint, the emoji panel's top row, the
    /// emoji search field) centres in it, so it sits on the line too. The whole strip where the
    /// words centre in it.
    var stripLineBand: (top: CGFloat, height: CGFloat) {
        let half = min(stripTextCenter, stripHeight - stripTextCenter)
        return (stripTextCenter - half, 2 * half)
    }
}
