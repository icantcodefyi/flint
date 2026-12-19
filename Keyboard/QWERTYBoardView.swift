import UIKit

// MARK: - Keyboard Theme & Appearance

struct KeyboardPalette: Equatable {
    let isDark: Bool

    var letterKeyFill: UIColor {
        isDark ? UIColor(white: 1.0, alpha: 0.30) : .white
    }

    var letterKeyHighlightFill: UIColor {
        isDark ? UIColor(white: 1.0, alpha: 0.18) : UIColor(red: 0.675, green: 0.702, blue: 0.741, alpha: 1.0)
    }

    var modifierKeyFill: UIColor {
        isDark ? UIColor(white: 1.0, alpha: 0.14) : UIColor(red: 0.671, green: 0.694, blue: 0.729, alpha: 1.0)
    }

    var modifierKeyHighlightFill: UIColor {
        isDark ? UIColor(white: 1.0, alpha: 0.30) : .white
    }

    var shiftActiveFill: UIColor {
        isDark ? UIColor(red: 0.835, green: 0.835, blue: 0.835, alpha: 1.0) : .white
    }

    var shiftActiveIcon: UIColor {
        .black
    }

    var blueActionFill: UIColor {
        .systemBlue
    }

    var blueActionHighlightFill: UIColor {
        UIColor(red: 0.0, green: 0.38, blue: 0.85, alpha: 1.0)
    }

    var labelColor: UIColor {
        isDark ? .white : .black
    }

    var shadowColor: UIColor {
        isDark ? UIColor(white: 0.0, alpha: 0.48) : UIColor(white: 0.0, alpha: 0.30)
    }

    var calloutFill: UIColor {
        isDark ? UIColor(red: 0.37, green: 0.37, blue: 0.37, alpha: 1.0) : .white
    }

    var calloutStroke: UIColor {
        isDark ? UIColor(white: 1.0, alpha: 0.12) : UIColor(white: 0.0, alpha: 0.08)
    }
}

// MARK: - Key Model & Layouts

enum KeyboardLayer: Equatable {
    case letters
    case numbers
    case symbols
}

enum ShiftState: Equatable {
    case off
    case shifted
    case capsLock
}

enum ReturnVisualStyle: Equatable {
    case standard
    case blueAction
}

enum KeyKind: Equatable {
    case character(String)
    case shift
    case delete
    case layerSwitch(KeyboardLayer, title: String)
    case globe
    case space
    case returnKey

    var showsCallout: Bool {
        if case .character = self { return true }
        return false
    }

    var isModifier: Bool {
        switch self {
        case .character, .space: return false
        case .shift, .delete, .layerSwitch, .globe, .returnKey: return true
        }
    }
}

struct KeySpec {
    let kind: KeyKind
    let frame: CGRect
    let hitFrame: CGRect
}

enum KeyboardLayouts {
    static let lettersRows: [[String]] = [
        ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
        ["a", "s", "d", "f", "g", "h", "j", "k", "l"],
        ["z", "x", "c", "v", "b", "n", "m"],
    ]

    static let numbersRows: [[String]] = [
        ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
        ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""],
        [".", ",", "?", "!", "'"],
    ]

    static let symbolsRows: [[String]] = [
        ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="],
        ["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"],
        [".", ",", "?", "!", "'"],
    ]
}

// MARK: - UIInputViewAudioFeedback Container

final class FlintInputRootView: UIView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
    var onAppearanceTraitChange: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: FlintInputRootView, _) in
            self.onAppearanceTraitChange?()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - Keycap View (Pure UIKit, Zero SwiftUI Overhead)

final class KeycapView: UIView {
    private let bgView = UIView()
    private let shadowLayer = CALayer()
    private let label = UILabel()
    private let iconView = UIImageView()

    private(set) var kind: KeyKind = .character("")
    private var currentCornerRadius: CGFloat = 4.6

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = false

        shadowLayer.cornerCurve = .continuous
        shadowLayer.cornerRadius = currentCornerRadius
        layer.addSublayer(shadowLayer)

        bgView.layer.cornerCurve = .continuous
        bgView.layer.cornerRadius = currentCornerRadius
        bgView.clipsToBounds = true
        addSubview(bgView)

        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.72
        label.baselineAdjustment = .alignCenters
        bgView.addSubview(label)

        iconView.contentMode = .center
        bgView.addSubview(iconView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Fades only the key glyph/icon while keeping the keycap shell intact (Moment 1 strike choreography).
    func setGlyphAlpha(_ alpha: CGFloat) {
        label.alpha = alpha
        iconView.alpha = alpha
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shadowLayer.frame = CGRect(x: 0, y: 1.0, width: bounds.width, height: bounds.height)
        CATransaction.commit()

        bgView.frame = bounds
        iconView.frame = bounds

        // Optical vertical centering: lowercase letters sit ~1pt higher on iOS 18.
        let yOffset: CGFloat
        if case .character(let ch) = kind, ch.count == 1, ch.first?.isLowercase == true {
            yOffset = -1.2
        } else {
            yOffset = -0.3
        }
        label.frame = CGRect(x: 2, y: yOffset, width: max(0, bounds.width - 4), height: bounds.height)
    }

    func configure(
        kind: KeyKind,
        displayText: String?,
        symbolName: String?,
        symbolPointSize: CGFloat = 19,
        palette: KeyboardPalette,
        shiftState: ShiftState,
        isHighlighted: Bool,
        returnStyle: ReturnVisualStyle,
        compactMetrics: Bool
    ) {
        self.kind = kind

        let radius: CGFloat = compactMetrics ? 4.2 : 4.6
        if currentCornerRadius != radius {
            currentCornerRadius = radius
            bgView.layer.cornerRadius = radius
            shadowLayer.cornerRadius = radius
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shadowLayer.backgroundColor = palette.shadowColor.cgColor
        CATransaction.commit()

        let fillColor: UIColor
        let contentColor: UIColor

        switch kind {
        case .character:
            fillColor = isHighlighted ? palette.letterKeyHighlightFill : palette.letterKeyFill
            contentColor = palette.labelColor
        case .space:
            fillColor = isHighlighted ? palette.letterKeyHighlightFill : palette.letterKeyFill
            contentColor = palette.labelColor
        case .shift:
            if isHighlighted {
                fillColor = palette.modifierKeyHighlightFill
                contentColor = palette.isDark ? .white : .black
            } else if shiftState != .off {
                fillColor = palette.shiftActiveFill
                contentColor = palette.shiftActiveIcon
            } else {
                fillColor = palette.modifierKeyFill
                contentColor = palette.labelColor
            }
        case .delete, .layerSwitch, .globe:
            fillColor = isHighlighted ? palette.modifierKeyHighlightFill : palette.modifierKeyFill
            contentColor = palette.labelColor
        case .returnKey:
            switch returnStyle {
            case .standard:
                fillColor = isHighlighted ? palette.modifierKeyHighlightFill : palette.modifierKeyFill
                contentColor = palette.labelColor
            case .blueAction:
                fillColor = isHighlighted ? palette.blueActionHighlightFill : palette.blueActionFill
                contentColor = .white
            }
        }

        bgView.backgroundColor = fillColor

        if let symbolName {
            label.isHidden = true
            iconView.isHidden = false
            let weight: UIImage.SymbolWeight = (kind == .globe) ? .regular : .medium
            let config = UIImage.SymbolConfiguration(pointSize: compactMetrics ? symbolPointSize - 2 : symbolPointSize, weight: weight)
            iconView.image = UIImage(systemName: symbolName, withConfiguration: config)
            iconView.tintColor = contentColor
        } else {
            iconView.isHidden = true
            label.isHidden = false
            label.text = displayText
            label.textColor = contentColor

            switch kind {
            case .character(let ch):
                let isLower = ch.first?.isLowercase == true && ch.count == 1
                let size: CGFloat = compactMetrics ? (isLower ? 19.5 : 18.5) : (isLower ? 23.5 : 22.0)
                label.font = .systemFont(ofSize: size, weight: .regular)
            case .space, .layerSwitch, .returnKey:
                let size: CGFloat = compactMetrics ? 14.5 : 16.0
                let weight: UIFont.Weight = (kind == .returnKey && returnStyle != .standard) ? .medium : .regular
                label.font = .systemFont(ofSize: size, weight: weight)
            default:
                label.font = .systemFont(ofSize: compactMetrics ? 14.5 : 16.0, weight: .regular)
            }
        }

        setNeedsLayout()
    }
}

// MARK: - Key Press Callout Popup (iOS 18 Unified Teardrop)

final class KeyCalloutView: UIView {
    private let shapeLayer = CAShapeLayer()
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isHidden = true

        shapeLayer.shadowColor = UIColor.black.cgColor
        shapeLayer.shadowOpacity = 0.22
        shapeLayer.shadowRadius = 4.5
        shapeLayer.shadowOffset = CGSize(width: 0, height: 1.5)
        layer.addSublayer(shapeLayer)

        label.textAlignment = .center
        label.font = .systemFont(ofSize: 34, weight: .regular)
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func show(character: String, keyFrame: CGRect, boardWidth: CGFloat, palette: KeyboardPalette) {
        let headWidth = max(keyFrame.width + 22, 54)
        let headHeight: CGFloat = 52
        let neckHeight: CGFloat = 10
        let totalHeight = headHeight + neckHeight + keyFrame.height

        let idealHeadMinX = keyFrame.midX - headWidth / 2
        let clampedHeadMinX = min(max(3, idealHeadMinX), max(3, boardWidth - headWidth - 3))
        let unionMinX = min(clampedHeadMinX, keyFrame.minX)
        let unionMaxX = max(clampedHeadMinX + headWidth, keyFrame.maxX)
        let containerWidth = unionMaxX - unionMinX

        frame = CGRect(
            x: unionMinX,
            y: keyFrame.minY - headHeight - neckHeight,
            width: containerWidth,
            height: totalHeight
        )

        let headRect = CGRect(x: clampedHeadMinX - unionMinX, y: 0, width: headWidth, height: headHeight)
        let stemRect = CGRect(x: keyFrame.minX - unionMinX, y: headHeight + neckHeight, width: keyFrame.width, height: keyFrame.height)

        let path = Self.makeTeardropPath(head: headRect, stem: stemRect)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shapeLayer.path = path.cgPath
        shapeLayer.shadowPath = path.cgPath
        shapeLayer.fillColor = palette.calloutFill.cgColor
        shapeLayer.strokeColor = palette.calloutStroke.cgColor
        shapeLayer.lineWidth = 0.5
        CATransaction.commit()

        label.text = character
        label.textColor = palette.labelColor
        let isLower = character.first?.isLowercase == true
        label.font = .systemFont(ofSize: isLower ? 35 : 33, weight: .regular)
        label.frame = CGRect(x: headRect.minX, y: headRect.minY + (isLower ? -2 : 0), width: headRect.width, height: headRect.height)

        isHidden = false
    }

    func hide() {
        isHidden = true
    }

    private static func makeTeardropPath(head: CGRect, stem: CGRect) -> UIBezierPath {
        let hr: CGFloat = 10.0
        let sr: CGFloat = 4.6
        let neckY = head.maxY
        let stemTopY = stem.minY

        let p = UIBezierPath()
        p.move(to: CGPoint(x: head.minX + hr, y: head.minY))
        p.addLine(to: CGPoint(x: head.maxX - hr, y: head.minY))
        p.addArc(withCenter: CGPoint(x: head.maxX - hr, y: head.minY + hr), radius: hr, startAngle: -.pi / 2, endAngle: 0, clockwise: true)
        p.addLine(to: CGPoint(x: head.maxX, y: neckY - 3))
        p.addCurve(
            to: CGPoint(x: stem.maxX, y: stemTopY + 3),
            controlPoint1: CGPoint(x: head.maxX, y: neckY + 5),
            controlPoint2: CGPoint(x: stem.maxX, y: stemTopY - 5)
        )
        p.addLine(to: CGPoint(x: stem.maxX, y: stem.maxY - sr))
        p.addArc(withCenter: CGPoint(x: stem.maxX - sr, y: stem.maxY - sr), radius: sr, startAngle: 0, endAngle: .pi / 2, clockwise: true)
        p.addLine(to: CGPoint(x: stem.minX + sr, y: stem.maxY))
        p.addArc(withCenter: CGPoint(x: stem.minX + sr, y: stem.maxY - sr), radius: sr, startAngle: .pi / 2, endAngle: .pi, clockwise: true)
        p.addLine(to: CGPoint(x: stem.minX, y: stemTopY + 3))
        p.addCurve(
            to: CGPoint(x: head.minX, y: neckY - 3),
            controlPoint1: CGPoint(x: stem.minX, y: stemTopY - 5),
            controlPoint2: CGPoint(x: head.minX, y: neckY + 5)
        )
        p.addLine(to: CGPoint(x: head.minX, y: head.minY + hr))
        p.addArc(withCenter: CGPoint(x: head.minX + hr, y: head.minY + hr), radius: hr, startAngle: .pi, endAngle: -.pi / 2, clockwise: true)
        p.close()
        return p
    }
}

// MARK: - QWERTY Board Delegate

@MainActor
protocol QWERTYBoardDelegate: AnyObject {
    func boardDidInsertCharacter(_ text: String)
    func boardDidTapSpace()
    func boardDidTapReturn()
    func boardDidDeleteBackward(word: Bool)
    func boardDidToggleShift(to newState: ShiftState)
    func boardDidChangeLayer(to layer: KeyboardLayer)
    func boardPlayClickAndHaptic(heavy: Bool)
    func boardHandleGlobeEvent(_ sender: UIView, event: UIEvent)
}

// MARK: - QWERTY Board View (Pure UIKit, Instant Latency)

final class QWERTYBoardView: UIView {
    weak var delegate: QWERTYBoardDelegate?

    var palette = KeyboardPalette(isDark: false) {
        didSet {
            if oldValue != palette { refreshAllKeycaps() }
        }
    }

    var layerMode: KeyboardLayer = .letters {
        didSet {
            if oldValue != layerMode {
                cancelActiveTouch()
                rebuildKeySpecs()
            }
        }
    }

    var shiftState: ShiftState = .off {
        didSet {
            if oldValue != shiftState { refreshAllKeycaps() }
        }
    }

    var showGlobeKey: Bool = false {
        didSet {
            if oldValue != showGlobeKey { rebuildKeySpecs() }
        }
    }

    var returnTitle: String = "return" {
        didSet {
            if oldValue != returnTitle { refreshReturnKey() }
        }
    }

    var returnStyle: ReturnVisualStyle = .standard {
        didSet {
            if oldValue != returnStyle { refreshReturnKey() }
        }
    }

    /// Compact mode used for landscape.
    var isCompact: Bool = false {
        didSet {
            if oldValue != isCompact {
                setNeedsLayout()
                rebuildKeySpecs()
            }
        }
    }

    private var keySpecs: [KeySpec] = []
    private var keyViews: [KeycapView] = []
    private let calloutView = KeyCalloutView()
    private let globeButton = UIButton(type: .custom)

    private var activeTouch: UITouch?
    private var activeKeyIndex: Int?
    private var calloutHideWorkItem: DispatchWorkItem?
    private var currentGlyphAlpha: CGFloat = 1.0

    // Shift double-tap detection
    private var lastShiftTapTime: TimeInterval = 0

    // Delete hold-to-repeat acceleration
    private var deleteInitialTimer: Timer?
    private var deleteRepeatTimer: Timer?
    private var deleteHoldStart: TimeInterval = 0
    private var deleteRepeatCount: Int = 0

    private var lastLaidOutSize: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = true
        clipsToBounds = false

        globeButton.backgroundColor = .clear
        globeButton.isHidden = true
        globeButton.addTarget(self, action: #selector(globeTouchEvent(_:forEvent:)), for: .allTouchEvents)
        addSubview(globeButton)

        addSubview(calloutView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != lastLaidOutSize, bounds.width > 10, bounds.height > 10 {
            lastLaidOutSize = bounds.size
            rebuildKeySpecs()
        }
    }

    /// Animatable helper for Moment 1 (0.10 to 0.30s): fade key glyphs while keycaps remain for a beat.
    func setGlyphsAlpha(_ alpha: CGFloat) {
        currentGlyphAlpha = alpha
        for kv in keyViews {
            kv.setGlyphAlpha(alpha)
        }
    }

    /// Lightweight geometric snapshot of every active keycap for `KeysToScreenTransition` (no bitmaps).
    func keycapSnapshots() -> [KeycapGeometrySnapshot] {
        guard !keySpecs.isEmpty else { return [] }
        let radius: CGFloat = isCompact ? 4.2 : 4.6
        let shiftActive = (shiftState != .off)

        // Group specs into visual rows by quantized Y position, then sort left-to-right within each row.
        var rowBuckets: [Int: [KeySpec]] = [:]
        for spec in keySpecs {
            let bucket = Int(round(spec.frame.minY / 10.0))
            rowBuckets[bucket, default: []].append(spec)
        }
        let sortedBuckets = rowBuckets.keys.sorted()

        var snapshots: [KeycapGeometrySnapshot] = []
        snapshots.reserveCapacity(keySpecs.count)
        for (rowIdx, bucket) in sortedBuckets.enumerated() {
            let specsInRow = (rowBuckets[bucket] ?? []).sorted { $0.frame.minX < $1.frame.minX }
            for (colIdx, spec) in specsInRow.enumerated() {
                snapshots.append(KeycapGeometrySnapshot(
                    kind: spec.kind,
                    row: rowIdx,
                    column: colIdx,
                    frameInBoard: spec.frame,
                    cornerRadius: radius,
                    isShiftActive: shiftActive,
                    returnStyle: returnStyle
                ))
            }
        }
        return snapshots
    }

    @objc private func globeTouchEvent(_ sender: UIButton, forEvent event: UIEvent) {
        delegate?.boardHandleGlobeEvent(sender, event: event)
    }

    // MARK: - Layout Computation (Exact iOS 18 Proportions)

    private func rebuildKeySpecs() {
        guard bounds.width > 10, bounds.height > 10 else { return }

        let width = bounds.width
        let topPad: CGFloat = isCompact ? 5 : 9
        let bottomPad: CGFloat = 4
        let vGap: CGFloat = isCompact ? 7 : 12
        let availableForRows = bounds.height - topPad - bottomPad - (vGap * 3)
        let rowH = max(28, floor(availableForRows / 4.0))

        let outerMargin: CGFloat = 3.0
        let hGap: CGFloat = width < 350 ? 4.5 : 6.0
        let letterW = (width - outerMargin * 2 - hGap * 9) / 10.0

        var specs: [KeySpec] = []
        specs.reserveCapacity(34)

        func rowY(_ rowIndex: Int) -> CGFloat {
            topPad + CGFloat(rowIndex) * (rowH + vGap)
        }

        // Row 1 (10 keys in every layer)
        let row1Chars: [String]
        switch layerMode {
        case .letters: row1Chars = KeyboardLayouts.lettersRows[0]
        case .numbers: row1Chars = KeyboardLayouts.numbersRows[0]
        case .symbols: row1Chars = KeyboardLayouts.symbolsRows[0]
        }
        let y0 = rowY(0)
        for (idx, ch) in row1Chars.enumerated() {
            let x = outerMargin + CGFloat(idx) * (letterW + hGap)
            let rect = CGRect(x: x, y: y0, width: letterW, height: rowH)
            specs.append(makeSpec(.character(ch), rect: rect, hGap: hGap, vGap: vGap, isFirst: idx == 0, isLast: idx == row1Chars.count - 1, width: width))
        }

        // Row 2 (9 keys centered for letters; 10 keys for numbers/symbols)
        let y1 = rowY(1)
        switch layerMode {
        case .letters:
            let chars = KeyboardLayouts.lettersRows[1]
            let rowWidth = CGFloat(chars.count) * letterW + CGFloat(chars.count - 1) * hGap
            let startX = (width - rowWidth) / 2.0
            for (idx, ch) in chars.enumerated() {
                let x = startX + CGFloat(idx) * (letterW + hGap)
                let rect = CGRect(x: x, y: y1, width: letterW, height: rowH)
                specs.append(makeSpec(.character(ch), rect: rect, hGap: hGap, vGap: vGap, isFirst: idx == 0, isLast: idx == chars.count - 1, width: width))
            }
        case .numbers, .symbols:
            let chars = (layerMode == .numbers) ? KeyboardLayouts.numbersRows[1] : KeyboardLayouts.symbolsRows[1]
            for (idx, ch) in chars.enumerated() {
                let x = outerMargin + CGFloat(idx) * (letterW + hGap)
                let rect = CGRect(x: x, y: y1, width: letterW, height: rowH)
                specs.append(makeSpec(.character(ch), rect: rect, hGap: hGap, vGap: vGap, isFirst: idx == 0, isLast: idx == chars.count - 1, width: width))
            }
        }

        // Row 3 (Left modifier + middle characters + Delete)
        let y2 = rowY(2)
        let sideKeyW = min(max(40, letterW * 1.335), 48)
        let leftRect = CGRect(x: outerMargin, y: y2, width: sideKeyW, height: rowH)
        let rightRect = CGRect(x: width - outerMargin - sideKeyW, y: y2, width: sideKeyW, height: rowH)

        let leftKind: KeyKind
        switch layerMode {
        case .letters: leftKind = .shift
        case .numbers: leftKind = .layerSwitch(.symbols, title: "#+=")
        case .symbols: leftKind = .layerSwitch(.numbers, title: "123")
        }
        specs.append(KeySpec(
            kind: leftKind,
            frame: leftRect,
            hitFrame: CGRect(x: 0, y: y2 - vGap / 2, width: leftRect.maxX + hGap, height: rowH + vGap)
        ))

        switch layerMode {
        case .letters:
            let chars = KeyboardLayouts.lettersRows[2]
            let rowWidth = CGFloat(chars.count) * letterW + CGFloat(chars.count - 1) * hGap
            let startX = (width - rowWidth) / 2.0
            for (idx, ch) in chars.enumerated() {
                let x = startX + CGFloat(idx) * (letterW + hGap)
                let rect = CGRect(x: x, y: y2, width: letterW, height: rowH)
                specs.append(makeSpec(.character(ch), rect: rect, hGap: hGap, vGap: vGap, isFirst: false, isLast: false, width: width))
            }
        case .numbers, .symbols:
            let chars = (layerMode == .numbers) ? KeyboardLayouts.numbersRows[2] : KeyboardLayouts.symbolsRows[2]
            let midGap: CGFloat = 12
            let midStart = leftRect.maxX + midGap
            let midEnd = rightRect.minX - midGap
            let midAvail = midEnd - midStart
            let punctW = (midAvail - hGap * CGFloat(chars.count - 1)) / CGFloat(chars.count)
            for (idx, ch) in chars.enumerated() {
                let x = midStart + CGFloat(idx) * (punctW + hGap)
                let rect = CGRect(x: x, y: y2, width: punctW, height: rowH)
                specs.append(makeSpec(.character(ch), rect: rect, hGap: hGap, vGap: vGap, isFirst: false, isLast: false, width: width))
            }
        }

        specs.append(KeySpec(
            kind: .delete,
            frame: rightRect,
            hitFrame: CGRect(x: rightRect.minX - hGap, y: y2 - vGap / 2, width: width - (rightRect.minX - hGap), height: rowH + vGap)
        ))

        // Row 4 (123/ABC, optional Globe, Space, Return)
        let y3 = rowY(3)
        let innerW = width - outerMargin * 2
        let returnW = floor(innerW * 0.238)
        let switchKind: KeyKind = (layerMode == .letters)
            ? .layerSwitch(.numbers, title: "123")
            : .layerSwitch(.letters, title: "ABC")

        if showGlobeKey {
            let leftTotal = returnW
            let modW = floor((leftTotal - hGap) / 2.0)
            let switchRect = CGRect(x: outerMargin, y: y3, width: modW, height: rowH)
            let globeRect = CGRect(x: switchRect.maxX + hGap, y: y3, width: leftTotal - modW - hGap, height: rowH)
            let spaceMinX = globeRect.maxX + hGap
            let returnRect = CGRect(x: width - outerMargin - returnW, y: y3, width: returnW, height: rowH)
            let spaceRect = CGRect(x: spaceMinX, y: y3, width: max(40, returnRect.minX - hGap - spaceMinX), height: rowH)

            specs.append(KeySpec(kind: switchKind, frame: switchRect, hitFrame: switchRect.insetBy(dx: -3, dy: -vGap / 2)))
            specs.append(KeySpec(kind: .globe, frame: globeRect, hitFrame: globeRect.insetBy(dx: -3, dy: -vGap / 2)))
            specs.append(KeySpec(kind: .space, frame: spaceRect, hitFrame: spaceRect.insetBy(dx: -3, dy: -vGap / 2)))
            specs.append(KeySpec(kind: .returnKey, frame: returnRect, hitFrame: CGRect(x: returnRect.minX - 3, y: y3 - vGap / 2, width: width - returnRect.minX + 3, height: rowH + vGap)))

            globeButton.frame = globeRect.insetBy(dx: -2, dy: -4)
            globeButton.isHidden = false
        } else {
            let switchRect = CGRect(x: outerMargin, y: y3, width: returnW, height: rowH)
            let returnRect = CGRect(x: width - outerMargin - returnW, y: y3, width: returnW, height: rowH)
            let spaceMinX = switchRect.maxX + hGap
            let spaceRect = CGRect(x: spaceMinX, y: y3, width: max(40, returnRect.minX - hGap - spaceMinX), height: rowH)

            specs.append(KeySpec(kind: switchKind, frame: switchRect, hitFrame: CGRect(x: 0, y: y3 - vGap / 2, width: switchRect.maxX + 3, height: rowH + vGap)))
            specs.append(KeySpec(kind: .space, frame: spaceRect, hitFrame: spaceRect.insetBy(dx: -3, dy: -vGap / 2)))
            specs.append(KeySpec(kind: .returnKey, frame: returnRect, hitFrame: CGRect(x: returnRect.minX - 3, y: y3 - vGap / 2, width: width - returnRect.minX + 3, height: rowH + vGap)))

            globeButton.isHidden = true
        }

        self.keySpecs = specs
        syncKeyViewsPool()
        refreshAllKeycaps()
        bringSubviewToFront(globeButton)
        bringSubviewToFront(calloutView)
    }

    private func makeSpec(_ kind: KeyKind, rect: CGRect, hGap: CGFloat, vGap: CGFloat, isFirst: Bool, isLast: Bool, width: CGFloat) -> KeySpec {
        let minX = isFirst ? 0 : rect.minX - hGap / 2
        let maxX = isLast ? width : rect.maxX + hGap / 2
        let hit = CGRect(x: minX, y: rect.minY - vGap / 2, width: maxX - minX, height: rect.height + vGap)
        return KeySpec(kind: kind, frame: rect, hitFrame: hit)
    }

    private func syncKeyViewsPool() {
        while keyViews.count < keySpecs.count {
            let kv = KeycapView()
            kv.setGlyphAlpha(currentGlyphAlpha)
            insertSubview(kv, belowSubview: calloutView)
            keyViews.append(kv)
        }
        for (i, kv) in keyViews.enumerated() {
            if i < keySpecs.count {
                kv.isHidden = false
                kv.frame = keySpecs[i].frame
                kv.setGlyphAlpha(currentGlyphAlpha)
            } else {
                kv.isHidden = true
            }
        }
    }

    private func refreshAllKeycaps() {
        for index in keySpecs.indices {
            configureKeycap(at: index, isHighlighted: index == activeKeyIndex)
        }
    }

    private func refreshReturnKey() {
        guard let idx = keySpecs.firstIndex(where: { $0.kind == .returnKey }) else { return }
        configureKeycap(at: idx, isHighlighted: idx == activeKeyIndex)
    }

    private func configureKeycap(at index: Int, isHighlighted: Bool) {
        guard index < keySpecs.count, index < keyViews.count else { return }
        let spec = keySpecs[index]
        let kv = keyViews[index]

        var text: String?
        var symbol: String?
        var symbolSize: CGFloat = 19

        switch spec.kind {
        case .character(let raw):
            text = effectiveCharacter(raw)
        case .shift:
            switch shiftState {
            case .off: symbol = "shift"
            case .shifted: symbol = "shift.fill"
            case .capsLock: symbol = "capslock.fill"
            }
            symbolSize = 18
        case .delete:
            symbol = isHighlighted ? "delete.left.fill" : "delete.left"
            symbolSize = 19
        case .layerSwitch(_, let title):
            text = title
        case .globe:
            symbol = "globe"
            symbolSize = 19
        case .space:
            text = "space"
        case .returnKey:
            text = returnTitle
        }

        kv.configure(
            kind: spec.kind,
            displayText: text,
            symbolName: symbol,
            symbolPointSize: symbolSize,
            palette: palette,
            shiftState: shiftState,
            isHighlighted: isHighlighted,
            returnStyle: returnStyle,
            compactMetrics: isCompact
        )
    }

    private func effectiveCharacter(_ raw: String) -> String {
        guard layerMode == .letters else { return raw }
        return shiftState == .off ? raw : raw.uppercased()
    }

    // MARK: - Touch Handling (Zero-Latency + Two-Thumb Rollover)

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let point = touch.location(in: self)
            guard let newIndex = keyIndex(at: point) else { continue }
            if keySpecs[newIndex].kind == .globe { continue }

            // Two-thumb roll-over: commit previous active character key immediately.
            if activeTouch != nil, let prevIndex = activeKeyIndex {
                let prevKind = keySpecs[prevIndex].kind
                stopDeleteTimers()
                if case .character(let raw) = prevKind {
                    delegate?.boardDidInsertCharacter(effectiveCharacter(raw))
                }
                setHighlighted(index: prevIndex, highlighted: false)
                calloutView.hide()
            }

            calloutHideWorkItem?.cancel()
            activeTouch = touch
            activeKeyIndex = newIndex
            setHighlighted(index: newIndex, highlighted: true)

            let spec = keySpecs[newIndex]
            switch spec.kind {
            case .character(let raw):
                delegate?.boardPlayClickAndHaptic(heavy: false)
                calloutView.show(
                    character: effectiveCharacter(raw),
                    keyFrame: spec.frame,
                    boardWidth: bounds.width,
                    palette: palette
                )
            case .delete:
                delegate?.boardPlayClickAndHaptic(heavy: false)
                delegate?.boardDidDeleteBackward(word: false)
                startDeleteHoldRepeat()
            case .shift, .layerSwitch, .space, .returnKey:
                delegate?.boardPlayClickAndHaptic(heavy: false)
            case .globe:
                break
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        let point = touch.location(in: self)

        if point.y < -38 || point.y > bounds.height + 38 {
            if let idx = activeKeyIndex {
                setHighlighted(index: idx, highlighted: false)
                activeKeyIndex = nil
            }
            calloutView.hide()
            stopDeleteTimers()
            return
        }

        guard let currentIndex = activeKeyIndex else { return }
        let currentKind = keySpecs[currentIndex].kind
        guard case .character = currentKind else { return }

        if let hitIdx = keyIndex(at: point), hitIdx != currentIndex, case .character(let raw) = keySpecs[hitIdx].kind {
            setHighlighted(index: currentIndex, highlighted: false)
            activeKeyIndex = hitIdx
            setHighlighted(index: hitIdx, highlighted: true)
            calloutView.show(
                character: effectiveCharacter(raw),
                keyFrame: keySpecs[hitIdx].frame,
                boardWidth: bounds.width,
                palette: palette
            )
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        stopDeleteTimers()

        if let idx = activeKeyIndex {
            let spec = keySpecs[idx]
            setHighlighted(index: idx, highlighted: false)

            switch spec.kind {
            case .character(let raw):
                delegate?.boardDidInsertCharacter(effectiveCharacter(raw))
                scheduleCalloutHide()
            case .shift:
                handleShiftTap()
            case .delete:
                break
            case .layerSwitch(let targetLayer, _):
                layerMode = targetLayer
                delegate?.boardDidChangeLayer(to: targetLayer)
            case .space:
                delegate?.boardDidTapSpace()
            case .returnKey:
                delegate?.boardDidTapReturn()
            case .globe:
                break
            }
        } else {
            calloutView.hide()
        }

        activeTouch = nil
        activeKeyIndex = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        cancelActiveTouch()
    }

    func cancelActiveTouch() {
        stopDeleteTimers()
        if let idx = activeKeyIndex {
            setHighlighted(index: idx, highlighted: false)
        }
        activeTouch = nil
        activeKeyIndex = nil
        calloutHideWorkItem?.cancel()
        calloutView.hide()
    }

    private func setHighlighted(index: Int, highlighted: Bool) {
        configureKeycap(at: index, isHighlighted: highlighted)
    }

    private func scheduleCalloutHide() {
        calloutHideWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.calloutView.hide()
        }
        calloutHideWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.045, execute: item)
    }

    private func keyIndex(at point: CGPoint) -> Int? {
        for (i, spec) in keySpecs.enumerated() where spec.hitFrame.contains(point) {
            return i
        }
        guard bounds.insetBy(dx: -8, dy: -8).contains(point) else { return nil }
        var bestIdx: Int?
        var bestDist = CGFloat.greatestFiniteMagnitude
        for (i, spec) in keySpecs.enumerated() {
            let dx = max(spec.frame.minX - point.x, 0, point.x - spec.frame.maxX)
            let dy = max(spec.frame.minY - point.y, 0, point.y - spec.frame.maxY)
            let dist = dx * dx + dy * dy
            if dist < bestDist {
                bestDist = dist
                bestIdx = i
            }
        }
        return bestIdx
    }

    private func handleShiftTap() {
        let now = CACurrentMediaTime()
        let newState: ShiftState
        switch shiftState {
        case .off:
            newState = .shifted
        case .shifted:
            if (now - lastShiftTapTime) < 0.36 {
                newState = .capsLock
            } else {
                newState = .off
            }
        case .capsLock:
            newState = .off
        }
        lastShiftTapTime = now
        shiftState = newState
        delegate?.boardDidToggleShift(to: newState)
    }

    // MARK: - Accelerating Hold-to-Delete

    private func startDeleteHoldRepeat() {
        stopDeleteTimers()
        deleteHoldStart = CACurrentMediaTime()
        deleteRepeatCount = 0

        deleteInitialTimer = Timer.scheduledTimer(withTimeInterval: 0.40, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.beginFastDeleteLoop(interval: 0.095)
            }
        }
    }

    private func beginFastDeleteLoop(interval: TimeInterval) {
        deleteRepeatTimer?.invalidate()
        deleteRepeatTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let elapsed = CACurrentMediaTime() - self.deleteHoldStart
                self.deleteRepeatCount += 1

                if elapsed > 1.35 {
                    self.delegate?.boardDidDeleteBackward(word: true)
                    self.delegate?.boardPlayClickAndHaptic(heavy: false)
                    if interval > 0.08 {
                        self.beginFastDeleteLoop(interval: 0.075)
                    }
                } else {
                    self.delegate?.boardDidDeleteBackward(word: false)
                    self.delegate?.boardPlayClickAndHaptic(heavy: false)
                }
            }
        }
    }

    private func stopDeleteTimers() {
        deleteInitialTimer?.invalidate()
        deleteInitialTimer = nil
        deleteRepeatTimer?.invalidate()
        deleteRepeatTimer = nil
    }
}
