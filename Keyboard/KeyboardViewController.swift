import FlintKit
import Observation
import OSLog
import SwiftUI
import UIKit

// MARK: - Logging & Memory Diagnostics

private let keyboardLog = Logger(subsystem: "dev.aniruddhdubge.flint.keyboard", category: "Keyboard")

private enum KeyboardMemory {
    static func logFootprint(_ event: String) {
        #if DEBUG
        let availableMB = Double(os_proc_available_memory()) / (1024.0 * 1024.0)
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size) / 4
        let kerr = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), intPtr, &count)
            }
        }
        let footprintMB: Double = kerr == KERN_SUCCESS ? Double(info.phys_footprint) / (1024.0 * 1024.0) : -1
        keyboardLog.notice("[\(event, privacy: .public)] phys_footprint=\(footprintMB, format: .fixed(precision: 2))MB available=\(availableMB, format: .fixed(precision: 2))MB")
        #endif
    }
}

// MARK: - Full Access Heartbeat

private enum FullAccessHeartbeat {
    static let suiteName = "group.dev.aniruddhdubge.flint"
    static let key = "flint.keyboard.lastSeenFullAccess"
    private static var lastWriteTime: TimeInterval = 0

    static func recordIfAvailable(hasFullAccess: Bool, force: Bool = false) {
        guard hasFullAccess else { return }
        let now = Date().timeIntervalSince1970
        guard force || (now - lastWriteTime) >= 2.0 else { return }
        lastWriteTime = now
        let defaults = UserDefaults(suiteName: suiteName)
        defaults?.set(now, forKey: key)
        #if DEBUG
        keyboardLog.notice("[heartbeat] wrote \(key, privacy: .public)=\(now, format: .fixed(precision: 0)) suiteAvailable=\(defaults != nil)")
        #endif
    }
}

// MARK: - Keyboard Theme & Appearance

private struct KeyboardPalette: Equatable {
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

    var sparkAccentFill: UIColor {
        UIColor(red: 1.0, green: 90.0 / 255.0, blue: 31.0 / 255.0, alpha: 1.0)
    }

    var sparkAccentHighlightFill: UIColor {
        UIColor(red: 0.86, green: 72.0 / 255.0, blue: 20.0 / 255.0, alpha: 1.0)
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

private enum KeyboardLayer: Equatable {
    case letters
    case numbers
    case symbols
}

private enum ShiftState: Equatable {
    case off
    case shifted
    case capsLock
}

private enum KeyKind: Equatable {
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

private struct KeySpec {
    let kind: KeyKind
    let frame: CGRect
    let hitFrame: CGRect
}

private enum KeyboardLayouts {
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

private final class FlintInputRootView: UIView, UIInputViewAudioFeedback {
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

private final class KeycapView: UIView {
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
            fillColor = palette.letterKeyFill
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
            case .sparkAction:
                fillColor = isHighlighted ? palette.sparkAccentHighlightFill : palette.sparkAccentFill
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

private enum ReturnVisualStyle: Equatable {
    case standard
    case blueAction
    case sparkAction
}

// MARK: - Key Press Callout Popup (iOS 18 Unified Teardrop)

private final class KeyCalloutView: UIView {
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

        // Clamp top bubble horizontally within board bounds (so Q and P never clip).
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
        let hr: CGFloat = 10.0 // top bubble corner radius
        let sr: CGFloat = 4.6  // bottom keycap corner radius
        let neckY = head.maxY
        let stemTopY = stem.minY

        let p = UIBezierPath()
        // Start top-left of head after radius
        p.move(to: CGPoint(x: head.minX + hr, y: head.minY))
        // Top edge
        p.addLine(to: CGPoint(x: head.maxX - hr, y: head.minY))
        // Top-right corner
        p.addArc(withCenter: CGPoint(x: head.maxX - hr, y: head.minY + hr), radius: hr, startAngle: -.pi / 2, endAngle: 0, clockwise: true)
        // Right edge of head down to curve transition
        p.addLine(to: CGPoint(x: head.maxX, y: neckY - 3))
        // Smooth S-curve into right edge of stem
        p.addCurve(
            to: CGPoint(x: stem.maxX, y: stemTopY + 3),
            controlPoint1: CGPoint(x: head.maxX, y: neckY + 5),
            controlPoint2: CGPoint(x: stem.maxX, y: stemTopY - 5)
        )
        // Right edge of stem
        p.addLine(to: CGPoint(x: stem.maxX, y: stem.maxY - sr))
        // Bottom-right corner of stem
        p.addArc(withCenter: CGPoint(x: stem.maxX - sr, y: stem.maxY - sr), radius: sr, startAngle: 0, endAngle: .pi / 2, clockwise: true)
        // Bottom edge of stem
        p.addLine(to: CGPoint(x: stem.minX + sr, y: stem.maxY))
        // Bottom-left corner of stem
        p.addArc(withCenter: CGPoint(x: stem.minX + sr, y: stem.maxY - sr), radius: sr, startAngle: .pi / 2, endAngle: .pi, clockwise: true)
        // Left edge of stem up to neck
        p.addLine(to: CGPoint(x: stem.minX, y: stemTopY + 3))
        // Smooth S-curve out to left edge of head
        p.addCurve(
            to: CGPoint(x: head.minX, y: neckY - 3),
            controlPoint1: CGPoint(x: stem.minX, y: stemTopY - 5),
            controlPoint2: CGPoint(x: head.minX, y: neckY + 5)
        )
        // Left edge of head
        p.addLine(to: CGPoint(x: head.minX, y: head.minY + hr))
        // Top-left corner
        p.addArc(withCenter: CGPoint(x: head.minX + hr, y: head.minY + hr), radius: hr, startAngle: .pi, endAngle: -.pi / 2, clockwise: true)
        p.close()
        return p
    }
}

// MARK: - QWERTY Board Delegate

@MainActor
private protocol QWERTYBoardDelegate: AnyObject {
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

private final class QWERTYBoardView: UIView {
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

    /// Compact mode used for landscape or inline refinement keyboard.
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

    @objc private func globeTouchEvent(_ sender: UIButton, forEvent event: UIEvent) {
        delegate?.boardHandleGlobeEvent(sender, event: event)
    }

    // MARK: - Layout Computation (Exact iOS 18 Proportions)

    private func rebuildKeySpecs() {
        guard bounds.width > 10, bounds.height > 10 else { return }

        let width = bounds.width
        let topPad: CGFloat = isCompact ? 5 : 9
        let bottomPad: CGFloat = isCompact ? 4 : 4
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
            insertSubview(kv, belowSubview: calloutView)
            keyViews.append(kv)
        }
        for (i, kv) in keyViews.enumerated() {
            if i < keySpecs.count {
                kv.isHidden = false
                kv.frame = keySpecs[i].frame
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

            // Two-thumb roll-over: commit previous active character key immediately!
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

        // Allow cancel-by-dragging far above/below the keyboard
        if point.y < -38 || point.y > bounds.height + 38 {
            if let idx = activeKeyIndex {
                setHighlighted(index: idx, highlighted: false)
                activeKeyIndex = nil
            }
            calloutView.hide()
            stopDeleteTimers()
            return
        }

        // Slide-to-retarget for character keys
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
                break // Already deleted on touch-down / repeat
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
        // Nearest key fallback inside board bounds (zero dead taps)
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
                    // Accelerate to word-by-word deletion like iOS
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

// MARK: - SwiftUI Observable Bridge for Spark Bar & Expanded Canvas

@MainActor
@Observable
private final class KeyboardChromeModel {
    var hasFullAccess: Bool = false
    var isDark: Bool = false
    var isExpanded: Bool = false
    var isRefining: Bool = false

    /// What Flint sees in the host field (updated cleanly without rebuilding the UIKit key grid).
    var draftPreview: String = ""
    /// True when `UIPasteboard.general.hasStrings` is true (never reads the string until tapped!).
    var pasteboardHasStrings: Bool = false
    /// Only populated when the user explicitly taps the "Copied: ..." chip.
    var quotedText: String? = nil

    /// Text typed into our own refinement field (never touches textDocumentProxy).
    var refinementText: String = ""

    /// Active Flint session (recreated when replayMode changes across fresh asks).
    var session: FlintSession
    private var sessionReplayMode: Bool

    init() {
        let replay = FlintSettings.replayMode
        self.sessionReplayMode = replay
        self.session = FlintSession(engine: replay ? .replay() : .live())
    }

    func ensureSessionMatchesSettings() {
        let replay = FlintSettings.replayMode
        if replay != sessionReplayMode {
            session.cancel()
            sessionReplayMode = replay
            session = FlintSession(engine: replay ? .replay() : .live())
        }
    }

    var shortTitle: String {
        let req = session.request.trimmingCharacters(in: .whitespacesAndNewlines)
        if !req.isEmpty, req.lowercased() != "reply to this" {
            return req
        }
        if let q = quotedText?.trimmingCharacters(in: .whitespacesAndNewlines), !q.isEmpty {
            return q
        }
        return "Flint"
    }
}

// MARK: - Canonical SparkMark Helper (from Brand lane in FlintKit)

private struct KeyboardSparkIcon: View {
    var height: CGFloat
    var color: Color

    var body: some View {
        SparkMark(insetToVisualBounds: true)
            .fill(color)
            .frame(width: height * SparkMark.visualAspectRatio, height: height)
            .accessibilityHidden(true)
    }
}

// MARK: - SwiftUI Spark Bar (Compact Top Bar, Suggestion-Bar Height)

private struct SparkBarView: View {
    @Bindable var model: KeyboardChromeModel
    let onTapCopiedChip: () -> Void
    let onClearCopied: () -> Void
    let onTapSpark: () -> Void

    @State private var fullAccessPulse = false

    private var cleanDraft: String {
        model.draftPreview
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        HStack(spacing: 8) {
            leftContent
                .frame(maxWidth: .infinity, alignment: .leading)

            sparkButton
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .preferredColorScheme(model.isDark ? .dark : .light)
    }

    @ViewBuilder
    private var leftContent: some View {
        if !model.hasFullAccess {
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
        } else {
            HStack(spacing: 6) {
                if let quoted = model.quotedText, !quoted.isEmpty {
                    activeCopiedChip(quoted)
                } else if model.pasteboardHasStrings {
                    unloadedCopiedChip
                }

                if !cleanDraft.isEmpty {
                    Text(cleanDraft)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(FlintTheme.labelPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(0)
                } else if model.quotedText == nil && !model.pasteboardHasStrings {
                    Text("Type a message, then tap Flint")
                        .font(.system(size: 13.5, weight: .regular))
                        .foregroundStyle(FlintTheme.labelSecondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private var unloadedCopiedChip: some View {
        Button(action: onTapCopiedChip) {
            HStack(spacing: 4) {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 11, weight: .medium))
                Text("Copied: …")
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(FlintTheme.labelPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(model.isDark ? Color.white.opacity(0.14) : Color.white.opacity(0.75))
            )
            .fixedSize(horizontal: true, vertical: false)
            .contentShape(Rectangle())
        }
        .buttonStyle(SparkPressStyle())
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(2)
        .accessibilityLabel("Attach copied message")
    }

    private func activeCopiedChip(_ text: String) -> some View {
        let compact = text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return HStack(spacing: 4) {
            Text("Copied: \(compact)")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Brand.spark)
                .lineLimit(1)
                .truncationMode(.tail)

            Button(action: onClearCopied) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Brand.spark.opacity(0.78))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove copied message")
        }
        .padding(.leading, 9)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(model.isDark ? FlintTheme.accentSoft : Color.white.opacity(0.85))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(FlintTheme.accentStroke, lineWidth: 0.85)
        )
        .frame(minWidth: cleanDraft.isEmpty ? nil : 128, maxWidth: cleanDraft.isEmpty ? .infinity : 175, alignment: .leading)
        .layoutPriority(2)
    }

    private var sparkButton: some View {
        let enabled = model.hasFullAccess
        let hasInput = !cleanDraft.isEmpty || (model.quotedText?.isEmpty == false)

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
                    height: 12.5,
                    color: enabled ? Brand.onSpark : FlintTheme.labelSecondary
                )

                if hasInput || !enabled {
                    Text("Flint")
                        .font(.system(size: 13, weight: .semibold))
                        .tracking(13 * Brand.wordmarkTrackingRatio)
                        .foregroundStyle(enabled ? Brand.onSpark : FlintTheme.labelSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, (hasInput || !enabled) ? 11 : 12)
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
            .frame(minHeight: 44, alignment: .center)
            .contentShape(Rectangle())
        }
        .buttonStyle(SparkPressStyle())
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(enabled ? "Open Flint" : "Flint requires Full Access")
    }
}

// MARK: - Expanded Flint Sheet View (Top Header + FlintCanvas + Refinement Bar)

private struct ExpandedFlintView: View {
    @Bindable var model: KeyboardChromeModel
    let onBackToKeys: () -> Void
    let onCancel: () -> Void
    let onSend: (FlintOutgoing) -> Void
    let onTapRefinementField: () -> Void
    let onSubmitRefinement: () -> Void
    let onDismissRefinementKeys: () -> Void
    let onRetry: () -> Void

    @State private var pulseOpacity: Double = 0.45

    var body: some View {
        VStack(spacing: 0) {
            topHeader
            Divider().opacity(0.45)

            canvasBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().opacity(0.45)
            refinementBar
        }
        .background(model.isDark ? Color(uiColor: .secondarySystemGroupedBackground).opacity(0.25) : Color.clear)
        .preferredColorScheme(model.isDark ? .dark : .light)
    }

    private var topHeader: some View {
        HStack(spacing: 8) {
            Button(action: onBackToKeys) {
                HStack(spacing: 4) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 13, weight: .medium))
                    Text("Keys")
                        .font(.system(size: 14, weight: .medium))
                }
                .foregroundStyle(FlintTheme.labelPrimary)
                .frame(minWidth: 58, minHeight: 42, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(SparkPressStyle())

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                KeyboardSparkIcon(height: 11.5, color: Brand.spark)
                    .opacity(model.session.isStreaming ? pulseOpacity : 1.0)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                            pulseOpacity = 1.0
                        }
                    }

                Text(model.shortTitle)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(FlintTheme.labelPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: 195)

            Spacer(minLength: 4)

            Button(action: onCancel) {
                Text(model.session.isStreaming ? "Stop" : "Cancel")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(FlintTheme.labelSecondary)
                    .frame(minWidth: 52, minHeight: 42, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SparkPressStyle())
        }
        .padding(.horizontal, 12)
        .frame(height: 42)
    }

    @ViewBuilder
    private var canvasBody: some View {
        // FlintCanvas natively handles thinking skeleton, streaming bar, error retry, and live Reply dock.
        FlintCanvas(session: model.session, onSend: onSend)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var refinementBar: some View {
        let trimmed = model.refinementText.trimmingCharacters(in: .whitespacesAndNewlines)
        let canSend = !trimmed.isEmpty

        return HStack(spacing: 8) {
            Button(action: onTapRefinementField) {
                HStack(spacing: 0) {
                    if model.refinementText.isEmpty {
                        if model.isRefining {
                            BlinkingCaretView()
                        }
                        Text("Make it cheaper, earlier, closer…")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(FlintTheme.labelSecondary)
                            .lineLimit(1)
                    } else {
                        Text(model.refinementText)
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(FlintTheme.labelPrimary)
                            .lineLimit(1)
                            .truncationMode(.head)
                        if model.isRefining {
                            BlinkingCaretView()
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(
                    Capsule(style: .continuous)
                        .fill(model.isDark ? Color.white.opacity(0.12) : Color.white.opacity(0.78))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(model.isRefining ? FlintTheme.accentStroke : (model.isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)), lineWidth: model.isRefining ? 1.1 : 0.5)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if canSend {
                Button(action: onSubmitRefinement) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 27, weight: .medium))
                        .foregroundStyle(FlintTheme.accent)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SparkPressStyle())
                .accessibilityLabel("Send refinement")
            } else if model.isRefining {
                Button(action: onDismissRefinementKeys) {
                    Image(systemName: "keyboard.chevron.compact.down")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(FlintTheme.labelSecondary)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SparkPressStyle())
                .accessibilityLabel("Hide refinement keys")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(height: 46)
    }
}

private struct BlinkingCaretView: View {
    @State private var visible = true

    var body: some View {
        Rectangle()
            .fill(FlintTheme.accent)
            .frame(width: 1.8, height: 16)
            .opacity(visible ? 1 : 0)
            .padding(.horizontal, 1)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.48).repeatForever(autoreverses: true)) {
                    visible = false
                }
            }
    }
}

private struct SparkPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - KeyboardViewController

final class KeyboardViewController: UIInputViewController {
    private let rootContainer = FlintInputRootView()
    private let chromeModel = KeyboardChromeModel()

    private let boardView = QWERTYBoardView()
    private var sparkBarHost: UIHostingController<SparkBarView>!
    private var expandedHost: UIHostingController<ExpandedFlintView>?

    // Height & layout constraints
    private var heightConstraint: NSLayoutConstraint!
    private var sparkBarHeightConstraint: NSLayoutConstraint!
    private var boardTopToSparkConstraint: NSLayoutConstraint!
    private var boardTopToExpandedConstraint: NSLayoutConstraint?
    private var boardHeightConstraint: NSLayoutConstraint!
    private var expandedBottomToRootConstraint: NSLayoutConstraint?
    private var expandedBottomToBoardConstraint: NSLayoutConstraint?

    // Haptics (only fired when hasFullAccess == true)
    private let keyHaptic = UIImpactFeedbackGenerator(style: .light)
    private let successHaptic = UINotificationFeedbackGenerator()

    // Typing ergonomics state
    private var lastSpaceTapTime: TimeInterval = 0
    private var lastTypedCharacterWasNonSpace: Bool = false
    private var didUserManuallyToggleShift: Bool = false
    private var draftRefreshWorkItem: DispatchWorkItem?
    private var lastContextForRetry: (request: String, context: FlintContext)?

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = .clear
        rootContainer.backgroundColor = .clear
        rootContainer.translatesAutoresizingMaskIntoConstraints = false
        rootContainer.onAppearanceTraitChange = { [weak self] in
            self?.syncAppearanceAndCapabilities(forceHeartbeat: false)
        }
        view.addSubview(rootContainer)

        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitVerticalSizeClass.self]) { (self: KeyboardViewController, _) in
            self.syncAppearanceAndCapabilities(forceHeartbeat: false)
            self.updateLayoutHeights(animated: false)
        }

        setupSparkBar()
        setupBoardView()
        setupConstraints()

        syncAppearanceAndCapabilities(forceHeartbeat: true)
        syncAutoCapitalization()
        syncReturnKey()
        refreshDraftAndPasteboard(immediate: true)

        if hasFullAccess {
            keyHaptic.prepare()
        }

        KeyboardMemory.logFootprint("viewDidLoad")
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        syncAppearanceAndCapabilities(forceHeartbeat: true)
        syncReturnKey()
        syncAutoCapitalization()
        refreshDraftAndPasteboard(immediate: true)
        updateLayoutHeights(animated: false)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Only query needsInputModeSwitchKey once connected to the host window.
        boardView.showGlobeKey = needsInputModeSwitchKey
        FullAccessHeartbeat.recordIfAvailable(hasFullAccess: hasFullAccess, force: true)
        KeyboardMemory.logFootprint("viewDidAppear")
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let desiredHeight = targetKeyboardHeight()
        if abs(heightConstraint.constant - desiredHeight) > 0.5 {
            heightConstraint.constant = desiredHeight
        }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { _ in
            self.updateLayoutHeights(animated: false)
            self.view.layoutIfNeeded()
        })
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        syncAppearanceAndCapabilities(forceHeartbeat: false)
        updateLayoutHeights(animated: false)
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        syncAppearanceAndCapabilities(forceHeartbeat: false)
        syncReturnKey()
        if !chromeModel.isRefining {
            syncAutoCapitalization()
        }
        refreshDraftAndPasteboard(immediate: false)
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        KeyboardMemory.logFootprint("didReceiveMemoryWarning")
        if !chromeModel.isExpanded {
            chromeModel.session.reset()
        }
    }

    // MARK: - View Construction

    private func setupSparkBar() {
        let sparkView = SparkBarView(
            model: chromeModel,
            onTapCopiedChip: { [weak self] in self?.handleTapCopiedChip() },
            onClearCopied: { [weak self] in self?.handleClearCopiedChip() },
            onTapSpark: { [weak self] in self?.handleTapSpark() }
        )
        let host = UIHostingController(rootView: sparkView)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(host)
        rootContainer.addSubview(host.view)
        host.didMove(toParent: self)
        sparkBarHost = host
    }

    @discardableResult
    private func ensureExpandedViewLoaded() -> UIHostingController<ExpandedFlintView> {
        if let existing = expandedHost { return existing }
        let expandedView = ExpandedFlintView(
            model: chromeModel,
            onBackToKeys: { [weak self] in self?.collapseToKeys(cancelSession: false) },
            onCancel: { [weak self] in self?.collapseToKeys(cancelSession: true) },
            onSend: { [weak self] outgoing in self?.handleSend(outgoing) },
            onTapRefinementField: { [weak self] in self?.setRefining(true) },
            onSubmitRefinement: { [weak self] in self?.submitRefinement() },
            onDismissRefinementKeys: { [weak self] in self?.setRefining(false) },
            onRetry: { [weak self] in self?.retryLastAsk() }
        )
        let host = UIHostingController(rootView: expandedView)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        host.view.isHidden = true
        host.view.alpha = 0
        addChild(host)
        rootContainer.insertSubview(host.view, belowSubview: boardView)
        host.didMove(toParent: self)

        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: rootContainer.topAnchor),
        ])

        boardTopToExpandedConstraint = boardView.topAnchor.constraint(equalTo: host.view.bottomAnchor)
        expandedBottomToRootConstraint = host.view.bottomAnchor.constraint(equalTo: rootContainer.bottomAnchor)
        expandedBottomToBoardConstraint = host.view.bottomAnchor.constraint(equalTo: boardView.topAnchor)

        expandedHost = host
        return host
    }

    private func setupBoardView() {
        boardView.delegate = self
        boardView.translatesAutoresizingMaskIntoConstraints = false
        rootContainer.addSubview(boardView)
    }

    private func setupConstraints() {
        heightConstraint = rootContainer.heightAnchor.constraint(equalToConstant: targetKeyboardHeight())
        heightConstraint.priority = UILayoutPriority(999)

        sparkBarHeightConstraint = sparkBarHost.view.heightAnchor.constraint(equalToConstant: sparkBarHeight())

        boardTopToSparkConstraint = boardView.topAnchor.constraint(equalTo: sparkBarHost.view.bottomAnchor)
        boardHeightConstraint = boardView.heightAnchor.constraint(equalToConstant: 168)

        NSLayoutConstraint.activate([
            rootContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            rootContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            rootContainer.topAnchor.constraint(equalTo: view.topAnchor),
            rootContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            heightConstraint,

            sparkBarHost.view.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            sparkBarHost.view.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),
            sparkBarHost.view.topAnchor.constraint(equalTo: rootContainer.topAnchor),
            sparkBarHeightConstraint,

            boardView.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            boardView.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),
            boardView.bottomAnchor.constraint(equalTo: rootContainer.bottomAnchor),
        ])

        applyModeConstraints()
    }

    private func applyModeConstraints() {
        boardTopToSparkConstraint.isActive = false
        boardTopToExpandedConstraint?.isActive = false
        boardHeightConstraint.isActive = false
        expandedBottomToRootConstraint?.isActive = false
        expandedBottomToBoardConstraint?.isActive = false

        if chromeModel.isExpanded {
            if chromeModel.isRefining {
                expandedBottomToBoardConstraint?.isActive = true
                boardTopToExpandedConstraint?.isActive = true
                boardHeightConstraint.constant = isLandscape ? 148 : 168
                boardHeightConstraint.isActive = true
                boardView.isCompact = true
            } else {
                expandedBottomToRootConstraint?.isActive = true
                boardTopToSparkConstraint.isActive = true
                boardView.isCompact = isLandscape
            }
        } else {
            expandedBottomToRootConstraint?.isActive = true
            boardTopToSparkConstraint.isActive = true
            boardView.isCompact = isLandscape
        }
    }

    // MARK: - Height Calculations

    private var isLandscape: Bool {
        if traitCollection.verticalSizeClass == .compact { return true }
        return view.bounds.width > 500
    }

    private func sparkBarHeight() -> CGFloat {
        isLandscape ? 36 : 44
    }

    private func targetKeyboardHeight() -> CGFloat {
        if chromeModel.isExpanded {
            return isLandscape ? 276 : 430
        }
        // Portrait: 44 spark bar + 8 top + 4*42 keys + 3*12 gaps + 4 bottom = 260pt (matches iOS 18 258pt)
        // Landscape: 36 spark bar + 5 top + 4*32 keys + 3*7 gaps + 4 bottom = 194pt
        return isLandscape ? 194 : 260
    }

    private func updateLayoutHeights(animated: Bool) {
        sparkBarHeightConstraint.constant = sparkBarHeight()
        applyModeConstraints()
        let newHeight = targetKeyboardHeight()

        let applyChanges = {
            self.heightConstraint.constant = newHeight
            self.view.layoutIfNeeded()
        }

        if animated {
            if UIAccessibility.isReduceMotionEnabled {
                UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseOut, .allowUserInteraction], animations: applyChanges)
            } else {
                UIView.animate(
                    withDuration: 0.34,
                    delay: 0,
                    usingSpringWithDamping: 0.94,
                    initialSpringVelocity: 0.35,
                    options: [.allowUserInteraction, .beginFromCurrentState],
                    animations: applyChanges
                )
            }
        } else {
            applyChanges()
        }
    }

    // MARK: - Appearance, Capabilities & Draft Sync

    private func syncAppearanceAndCapabilities(forceHeartbeat: Bool) {
        let appearance = textDocumentProxy.keyboardAppearance ?? .default
        let traitDark = (view.traitCollection.userInterfaceStyle == .dark)
            || (traitCollection.userInterfaceStyle == .dark)
        let dark: Bool
        switch appearance {
        case .dark:
            dark = true
        case .light:
            // Note: Some iOS host apps (e.g. Messages) report `.default` or keep `.light` until textDidChange;
            // respect `.light` unless the extension's own view trait collection explicitly resolved to dark.
            dark = traitDark
        default:
            dark = traitDark
        }

        #if DEBUG
        keyboardLog.debug("[appearance] proxy=\(appearance.rawValue) vcTrait=\(self.traitCollection.userInterfaceStyle.rawValue) viewTrait=\(self.view.traitCollection.userInterfaceStyle.rawValue) -> isDark=\(dark)")
        #endif

        boardView.palette = KeyboardPalette(isDark: dark)
        if view.window != nil {
            boardView.showGlobeKey = needsInputModeSwitchKey
        }

        if chromeModel.isDark != dark {
            chromeModel.isDark = dark
        }

        let access = hasFullAccess
        if chromeModel.hasFullAccess != access {
            chromeModel.hasFullAccess = access
        }
        FullAccessHeartbeat.recordIfAvailable(hasFullAccess: access, force: forceHeartbeat)
    }

    private func readFullDraft() -> String {
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let after = textDocumentProxy.documentContextAfterInput ?? ""
        return before + after
    }

    private func refreshDraftAndPasteboard(immediate: Bool) {
        draftRefreshWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let draft = self.readFullDraft()
            if self.chromeModel.draftPreview != draft {
                self.chromeModel.draftPreview = draft
            }
            if self.hasFullAccess {
                // Only checks metadata flag (`hasStrings`), never reads the string!
                let hasStrings = UIPasteboard.general.hasStrings
                if self.chromeModel.pasteboardHasStrings != hasStrings {
                    self.chromeModel.pasteboardHasStrings = hasStrings
                }
            } else if self.chromeModel.pasteboardHasStrings {
                self.chromeModel.pasteboardHasStrings = false
            }
        }
        draftRefreshWorkItem = work
        if immediate {
            work.perform()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04, execute: work)
        }
    }

    private func syncReturnKey() {
        if chromeModel.isExpanded && chromeModel.isRefining {
            boardView.returnTitle = "Ask"
            boardView.returnStyle = .sparkAction
            return
        }

        let rkt = textDocumentProxy.returnKeyType ?? .default
        let hasText = !(textDocumentProxy.documentContextBeforeInput ?? "").isEmpty
            || !(textDocumentProxy.documentContextAfterInput ?? "").isEmpty

        let (title, isBlueAction): (String, Bool) = {
            switch rkt {
            case .go: return ("Go", true)
            case .google: return ("Search", true)
            case .join: return ("Join", true)
            case .next: return ("next", false)
            case .route: return ("Route", true)
            case .search: return ("search", true)
            case .send: return ("Send", true)
            case .yahoo: return ("Search", true)
            case .done: return ("done", true)
            case .emergencyCall: return ("Emergency", false)
            case .continue: return ("continue", false)
            default: return ("return", false)
            }
        }()

        boardView.returnTitle = title
        boardView.returnStyle = (isBlueAction && hasText) ? .blueAction : .standard
    }

    private func syncAutoCapitalization() {
        guard boardView.shiftState != .capsLock else { return }

        if chromeModel.isExpanded && chromeModel.isRefining {
            let shouldCap = chromeModel.refinementText.isEmpty
                || chromeModel.refinementText.hasSuffix(". ")
                || chromeModel.refinementText.hasSuffix("? ")
                || chromeModel.refinementText.hasSuffix("! ")
            boardView.shiftState = shouldCap ? .shifted : .off
            return
        }

        let capType = textDocumentProxy.autocapitalizationType ?? .sentences
        let before = textDocumentProxy.documentContextBeforeInput ?? ""

        let shouldCap: Bool
        switch capType {
        case .none:
            shouldCap = false
        case .allCharacters:
            shouldCap = true
        case .words:
            shouldCap = before.isEmpty || before.last?.isWhitespace == true || before.last?.isNewline == true
        case .sentences:
            shouldCap = shouldCapitalizeSentence(before: before)
        @unknown default:
            shouldCap = shouldCapitalizeSentence(before: before)
        }

        boardView.shiftState = shouldCap ? .shifted : .off
    }

    private func shouldCapitalizeSentence(before: String) -> Bool {
        if before.isEmpty { return true }
        if before.last?.isNewline == true { return true }
        // Check for sentence-ending punctuation followed by whitespace (e.g. ". ", "? ", "! ")
        guard before.last == " " else { return false }
        let trimmed = before.dropLast(while: { $0 == " " })
        guard let prev = trimmed.last else { return true }
        return prev == "." || prev == "!" || prev == "?"
    }

    // MARK: - Spark Bar & Expanded Flow

    private func handleTapCopiedChip() {
        guard hasFullAccess else { return }
        keyHaptic.impactOccurred()
        // Read pasteboard string ONLY on explicit user tap.
        if let raw = UIPasteboard.general.string {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                chromeModel.quotedText = trimmed
            }
        }
    }

    private func handleClearCopiedChip() {
        if hasFullAccess { keyHaptic.impactOccurred() }
        chromeModel.quotedText = nil
    }

    private func handleTapSpark() {
        guard hasFullAccess else { return }
        keyHaptic.impactOccurred()
        boardView.cancelActiveTouch()

        let fullDraft = readFullDraft()
        chromeModel.draftPreview = fullDraft
        let trimmedDraft = fullDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let place = FlintSettings.placeLabel.trimmingCharacters(in: .whitespacesAndNewlines)

        let context = FlintContext(
            surface: .keyboard,
            draft: fullDraft,
            quoted: chromeModel.quotedText,
            hostApp: nil,
            place: place.isEmpty ? nil : place
        )
        let request = trimmedDraft.isEmpty ? "reply to this" : trimmedDraft

        chromeModel.ensureSessionMatchesSettings()
        lastContextForRetry = (request, context)
        chromeModel.session.ask(request, context: context)

        expandToCanvas()
        KeyboardMemory.logFootprint("sparkExpanded")
    }

    private func retryLastAsk() {
        guard let last = lastContextForRetry else { return }
        if hasFullAccess { keyHaptic.impactOccurred() }
        chromeModel.ensureSessionMatchesSettings()
        chromeModel.session.ask(last.request, context: last.context)
    }

    private func expandToCanvas() {
        guard !chromeModel.isExpanded else { return }
        let expanded = ensureExpandedViewLoaded()
        chromeModel.isExpanded = true
        chromeModel.isRefining = false
        syncReturnKey()

        expanded.view.isHidden = false
        expanded.view.alpha = 0

        updateLayoutHeights(animated: true)

        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.sparkBarHost.view.alpha = 0
            self.boardView.alpha = 0
            expanded.view.alpha = 1
        } completion: { _ in
            guard self.chromeModel.isExpanded else { return }
            self.sparkBarHost.view.isHidden = true
            self.boardView.isHidden = !self.chromeModel.isRefining
        }
    }

    private func collapseToKeys(cancelSession: Bool) {
        if hasFullAccess { keyHaptic.impactOccurred() }
        boardView.cancelActiveTouch()

        if cancelSession {
            chromeModel.session.cancel()
            chromeModel.session.reset()
        }

        chromeModel.isExpanded = false
        chromeModel.isRefining = false
        chromeModel.refinementText = ""
        syncReturnKey()
        syncAutoCapitalization()

        sparkBarHost.view.isHidden = false
        boardView.isHidden = false
        sparkBarHost.view.alpha = 0
        boardView.alpha = 0

        updateLayoutHeights(animated: true)

        UIView.animate(withDuration: 0.20, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.expandedHost?.view.alpha = 0
            self.sparkBarHost.view.alpha = 1
            self.boardView.alpha = 1
        } completion: { _ in
            guard !self.chromeModel.isExpanded else { return }
            self.expandedHost?.view.isHidden = true
            KeyboardMemory.logFootprint("collapsedToKeys")
        }
    }

    private func setRefining(_ refining: Bool) {
        guard chromeModel.isExpanded, chromeModel.isRefining != refining else { return }
        if hasFullAccess { keyHaptic.impactOccurred() }
        boardView.cancelActiveTouch()

        chromeModel.isRefining = refining
        syncReturnKey()
        syncAutoCapitalization()

        if refining {
            boardView.isHidden = false
            boardView.alpha = 0
            applyModeConstraints()
            UIView.animate(
                withDuration: 0.28,
                delay: 0,
                usingSpringWithDamping: 0.94,
                initialSpringVelocity: 0.3,
                options: [.allowUserInteraction, .beginFromCurrentState]
            ) {
                self.boardView.alpha = 1
                self.view.layoutIfNeeded()
            }
        } else {
            applyModeConstraints()
            UIView.animate(withDuration: 0.20, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                self.boardView.alpha = 0
                self.view.layoutIfNeeded()
            } completion: { _ in
                if self.chromeModel.isExpanded && !self.chromeModel.isRefining {
                    self.boardView.isHidden = true
                }
            }
        }
    }

    private func submitRefinement() {
        let text = chromeModel.refinementText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            setRefining(false)
            return
        }
        if hasFullAccess { keyHaptic.impactOccurred() }
        chromeModel.refinementText = ""
        setRefining(false)
        chromeModel.session.followUp(text)
    }

    // MARK: - Send (Replace Draft Safely, Never Auto-Send)

    private func handleSend(_ outgoing: FlintOutgoing) {
        let reply = outgoing.text
        replaceHostDraft(with: reply)
        chromeModel.quotedText = nil

        if hasFullAccess {
            successHaptic.notificationOccurred(.success)
        }

        collapseToKeys(cancelSession: false)
        refreshDraftAndPasteboard(immediate: true)
        syncAutoCapitalization()
        syncReturnKey()
    }

    private func replaceHostDraft(with replacement: String) {
        // 1. Move cursor to end of any text after cursor.
        if let after = textDocumentProxy.documentContextAfterInput, !after.isEmpty {
            textDocumentProxy.adjustTextPosition(byCharacterOffset: after.count)
        }

        // 2. Delete existing draft cleanly using deleteBackward() with safety bounds.
        var deletedTotal = 0
        let maxDeletes = 2000
        while deletedTotal < maxDeletes {
            guard let before = textDocumentProxy.documentContextBeforeInput, !before.isEmpty else {
                break
            }
            let chunkCount = min(before.count, maxDeletes - deletedTotal)
            for _ in 0..<chunkCount {
                textDocumentProxy.deleteBackward()
            }
            deletedTotal += chunkCount
            // Guard against host fields that refuse deletion or return static context.
            if textDocumentProxy.documentContextBeforeInput == before {
                break
            }
        }

        // 3. Insert the composed reply (never auto-send).
        if !replacement.isEmpty {
            textDocumentProxy.insertText(replacement)
        }
    }
}

// MARK: - QWERTYBoardDelegate (Host Field & Refinement Buffer Routing)

extension KeyboardViewController: QWERTYBoardDelegate {
    func boardPlayClickAndHaptic(heavy: Bool) {
        UIDevice.current.playInputClick()
        if hasFullAccess {
            keyHaptic.impactOccurred(intensity: heavy ? 0.85 : 0.55)
        }
    }

    func boardHandleGlobeEvent(_ sender: UIView, event: UIEvent) {
        handleInputModeList(from: sender, with: event)
    }

    fileprivate func boardDidToggleShift(to newState: ShiftState) {
        didUserManuallyToggleShift = true
    }

    fileprivate func boardDidChangeLayer(to layer: KeyboardLayer) {
        if layer == .letters {
            syncAutoCapitalization()
        }
    }

    func boardDidInsertCharacter(_ text: String) {
        didUserManuallyToggleShift = false
        lastTypedCharacterWasNonSpace = true

        if chromeModel.isExpanded && chromeModel.isRefining {
            chromeModel.refinementText.append(text)
            if boardView.shiftState == .shifted {
                boardView.shiftState = .off
            }
            return
        }

        textDocumentProxy.insertText(text)
        if boardView.shiftState == .shifted {
            boardView.shiftState = .off
        }
        syncReturnKey()
        refreshDraftAndPasteboard(immediate: false)
    }

    func boardDidTapSpace() {
        let now = CACurrentMediaTime()
        let isDoubleSpace = (now - lastSpaceTapTime) < 0.42 && lastTypedCharacterWasNonSpace

        if chromeModel.isExpanded && chromeModel.isRefining {
            if isDoubleSpace, chromeModel.refinementText.hasSuffix(" ") {
                let withoutSpace = chromeModel.refinementText.dropLast()
                if let prev = withoutSpace.last, prev.isLetter || prev.isNumber {
                    chromeModel.refinementText.removeLast()
                    chromeModel.refinementText.append(". ")
                    lastSpaceTapTime = 0
                    lastTypedCharacterWasNonSpace = false
                    if boardView.layerMode != .letters { boardView.layerMode = .letters }
                    syncAutoCapitalization()
                    return
                }
            }
            chromeModel.refinementText.append(" ")
            lastSpaceTapTime = now
            if boardView.layerMode != .letters { boardView.layerMode = .letters }
            syncAutoCapitalization()
            return
        }

        // Double-space period shortcut in host field
        if isDoubleSpace, let before = textDocumentProxy.documentContextBeforeInput, before.hasSuffix(" ") {
            let trimmed = before.dropLast()
            if let prev = trimmed.last, prev.isLetter || prev.isNumber {
                textDocumentProxy.deleteBackward()
                textDocumentProxy.insertText(". ")
                lastSpaceTapTime = 0
                lastTypedCharacterWasNonSpace = false
                if boardView.layerMode != .letters { boardView.layerMode = .letters }
                syncAutoCapitalization()
                refreshDraftAndPasteboard(immediate: false)
                return
            }
        }

        textDocumentProxy.insertText(" ")
        lastSpaceTapTime = now
        if boardView.layerMode != .letters {
            boardView.layerMode = .letters
        }
        syncAutoCapitalization()
        syncReturnKey()
        refreshDraftAndPasteboard(immediate: false)
    }

    func boardDidTapReturn() {
        if chromeModel.isExpanded && chromeModel.isRefining {
            submitRefinement()
            return
        }

        lastTypedCharacterWasNonSpace = false
        textDocumentProxy.insertText("\n")
        if boardView.layerMode != .letters {
            boardView.layerMode = .letters
        }
        syncAutoCapitalization()
        syncReturnKey()
        refreshDraftAndPasteboard(immediate: false)
    }

    func boardDidDeleteBackward(word: Bool) {
        lastTypedCharacterWasNonSpace = false

        if chromeModel.isExpanded && chromeModel.isRefining {
            guard !chromeModel.refinementText.isEmpty else { return }
            if word {
                deleteLastWord(from: &chromeModel.refinementText)
            } else {
                chromeModel.refinementText.removeLast()
            }
            syncAutoCapitalization()
            return
        }

        if word, let before = textDocumentProxy.documentContextBeforeInput, !before.isEmpty {
            let count = wordDeleteLength(in: before)
            for _ in 0..<count {
                textDocumentProxy.deleteBackward()
            }
        } else {
            textDocumentProxy.deleteBackward()
        }

        syncAutoCapitalization()
        syncReturnKey()
        refreshDraftAndPasteboard(immediate: false)
    }

    private func deleteLastWord(from buffer: inout String) {
        while let last = buffer.last, last.isWhitespace {
            buffer.removeLast()
        }
        while let last = buffer.last, !last.isWhitespace {
            buffer.removeLast()
        }
    }

    private func wordDeleteLength(in text: String) -> Int {
        var idx = text.endIndex
        var count = 0
        while idx > text.startIndex {
            let prev = text.index(before: idx)
            if text[prev].isWhitespace {
                idx = prev
                count += 1
            } else {
                break
            }
        }
        while idx > text.startIndex {
            let prev = text.index(before: idx)
            if !text[prev].isWhitespace {
                idx = prev
                count += 1
            } else {
                break
            }
        }
        return max(1, count)
    }
}

private extension Substring {
    func dropLast(while predicate: (Character) -> Bool) -> Substring {
        var end = endIndex
        while end > startIndex {
            let prev = index(before: end)
            if predicate(self[prev]) {
                end = prev
            } else {
                break
            }
        }
        return self[startIndex..<end]
    }
}

private extension String {
    func dropLast(while predicate: (Character) -> Bool) -> Substring {
        self[...].dropLast(while: predicate)
    }
}
