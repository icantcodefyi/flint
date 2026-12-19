import UIKit

/// The proxy changes between fields. Resolve it on each operation without retaining
/// the input controller or delivering late callbacks to a dismissed document.
@MainActor
final class FlintBoardView: UIView {
    let engine: FullKeyboardEngine
    private let plane: KeyboardKeyPlaneView
    private let callout = KeyCalloutView()
    private let accentCallout = AccentCalloutView()
    private let selectionStrip = TrackpadSelectionStripView()
    private let globe = UIButton(type: .custom)
    private let ticks = CoreHapticsKeyTickDriver()
    private let selection = UISelectionFeedbackGenerator()
    private lazy var trackpad = TrackpadHapticFeedback(driver: UIKitTrackpadHapticDriver(selectionGenerator: selection))
    var fullAccess = false {
        didSet {
            guard oldValue != fullAccess else { return }
            engine.adaptiveTouch = AdaptiveTouch.sharedIfEnabled(persistent: fullAccess)
            if fullAccess {
                ticks.prepare()
                selection.prepare()
            } else {
                ticks.tearDown()
            }
        }
    }
    var onEdit: (() -> Void)?
    var onSuggestions: (([KeyboardSuggestion]) -> Void)?
    var palette = FullKeyboardPalette(isDark: false) {
        didSet {
            guard oldValue != palette else { return }
            plane.palette = palette
            callout.palette = palette
            accentCallout.palette = palette
            selectionStrip.palette = palette
        }
    }
    var showGlobeKey: Bool {
        get { engine.showsGlobe }
        set { engine.showsGlobe = newValue }
    }
    var isCompact = false { didSet { if oldValue != isCompact { setNeedsLayout() } } }

    init(proxy: @escaping () -> UITextDocumentProxy?) {
        engine = FullKeyboardEngine(target: DocumentProxyTextTarget(proxy))
        plane = KeyboardKeyPlaneView(engine: engine)
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        addSubview(plane)
        addSubview(globe)
        addSubview(selectionStrip)
        addSubview(callout)
        addSubview(accentCallout)
        globe.accessibilityLabel = "Next keyboard"
        accentCallout.isHidden = true
        engine.trackpadSelectionState.enabled = false
        engine.trackpadSelectionState.hapticsEnabled = true
        trackpad.allowsHaptics = { [weak self] in self?.fullAccess == true }
        trackpad.boundaryHapticsEnabled = { true }
        engine.trackpadSelectionState.onHaptic = { [weak self] in self?.trackpad.handle($0) }
        engine.trackpadSelectionState.onMovementKeepWarm = { [weak self] in self?.trackpad.keepWarmDuringMovement(at: $0) }
        selectionStrip.onAction = { [weak self] action in
            guard let self else { return }
            _ = self.engine.performTrackpadSelectionAction(action) {
                if self.fullAccess { UIPasteboard.general.string = $0 }
            }
        }
        plane.onKeyDown = { [weak self] _ in self?.keyFeedback() }
        plane.onAccentMenuOpened = { [weak self] in self?.selectionFeedback() }
        engine.onSelectionStep = { [weak self] in self?.selectionFeedback() }
        engine.onEdit = { [weak self] in
            self?.refreshReturnKey()
            self?.syncTapOffsets()
            self?.onEdit?()
        }
        engine.onChange = { [weak self] in self?.engineChanged() }
        // Keep tap averages and correction pairs in this extension's memory only.
        engine.journal = TypingJournal()
        engine.adaptiveHitTest = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(syncSwipeTyping), name: UIAccessibility.voiceOverStatusDidChangeNotification, object: nil
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func bindGlobe(to controller: UIInputViewController) {
        globe.addTarget(controller, action: #selector(UIInputViewController.handleInputModeList(from:with:)), for: .allTouchEvents)
    }

    func prepareForField() {
        cancelActiveTouch()
        trackpad.tearDown()
        engine.adaptiveTouch = AdaptiveTouch.sharedIfEnabled(persistent: fullAccess)
        let words = TypingDecoderModel.bundled("en")
        engine.performBatchUpdates {
            if engine.letterOdds !== words {
                engine.letterOdds = words
                engine.refreshSuggestions()
            }
            if engine.autocorrect.decoder?.model !== words {
                engine.autocorrect.decoder = words.map { TypingDecoder(model: $0) }
                engine.refreshSuggestions()
            }
        }
        syncSwipeTyping()
        engine.configureForField()
        syncTapOffsets()
        refreshReturnKey()
        engineChanged()
        if fullAccess {
            ticks.prepare()
            selection.prepare()
        }
    }

    @objc private func syncSwipeTyping() {
        let model = UIAccessibility.isVoiceOverRunning ? nil : TypingDecoderModel.bundled("en")
        if plane.swipe?.model !== model {
            plane.swipe = model.map { SwipeTyping(engine: engine, model: $0) }
        } else {
            plane.swipe?.syncWords()
        }
        updateAccessibleKeys()
    }

    private func syncTapOffsets() {
        guard let journal = engine.learning else {
            engine.tapOffsets = [:]
            return
        }
        engine.tapOffsets = TypingDecoder.offsets(from: journal.current.keys, layout: engine.layout)
    }

    func pauseTyping() {
        cancelActiveTouch()
        engine.suggestionWorker.invalidate()
        plane.swipe?.trail.clear()
        ticks.tearDown()
        trackpad.tearDown()
    }

    func disappear() {
        pauseTyping()
        engine.adaptiveTouch?.save()
        engine.forgetTextAroundKeys()
    }

    func cancelActiveTouch() {
        plane.cancelAllTouches()
        endCalloutLinger()
    }

    func accept(_ suggestion: KeyboardSuggestion) {
        guard engine.suggestions.contains(suggestion) else { return }
        keyFeedback()
        engine.acceptSuggestion(suggestion)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        engine.performBatchUpdates {
            engine.orientation = isCompact ? .landscape : .portrait
            engine.horizontalInset = isCompact ? max(safeAreaInsets.left, safeAreaInsets.right) : 0
            engine.width = bounds.width
            engine.availableHeight = bounds.height
        }
        syncTapOffsets()
        plane.frame = bounds
        callout.frame = bounds
        accentCallout.frame = bounds
        globe.isHidden = engine.layout.key(.globe) == nil
        globe.frame = engine.layout.key(.globe)?.hitFrame ?? .zero
        selectionStrip.frame = engine.layout.stripFrame
        updateAccessibleKeys()
    }

    // The SwiftUI spark bar sits behind the plane. Preserve Hex's row-one reach
    // and its brief guard against accidental strip taps during fast typing.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }

    private func engineChanged() {
        plane.invalidateChanges()
        updateCallout()
        if !engine.isTrackpadActive { trackpad.tearDown() }
        selectionStrip.update(engine.selectionPresentation, canUseClipboard: fullAccess)
        onSuggestions?(engine.suggestions)
        if globe.isHidden == (engine.layout.key(.globe) != nil) { setNeedsLayout() }
        updateAccessibleKeys()
    }

    func refreshReturnKey() {
        plane.returnStyle = ReturnKeyStyle(engine.target.returnKeyType)
        plane.returnIsEnabled = ReturnKeyStyle.isEnabled(
            automatically: engine.target.enablesReturnKeyAutomatically, hasText: engine.target.hasText
        )
    }

    private func keyFeedback() {
        UIDevice.current.playInputClick()
        if fullAccess { ticks.tick(strength: .light) }
    }

    private func selectionFeedback() {
        if fullAccess {
            selection.selectionChanged()
            selection.prepare()
        }
    }

    func setGlyphsAlpha(_ alpha: CGFloat) {
        plane.transitionGlyphAlpha = alpha
    }

    func keycapSnapshots() -> [KeycapGeometrySnapshot] {
        let layout = engine.layout
        return layout.keys.enumerated().compactMap { index, key in
            guard key.row >= 0, key.kind != .hex else { return nil }
            return KeycapGeometrySnapshot(
                kind: key.kind, row: key.row, column: index,
                frameInBoard: plane.pixelAligned(key.frame), cornerRadius: layout.metrics.cornerRadius,
                isAction: plane.returnStyle.isAction && plane.returnIsEnabled
            )
        }
    }

    private var accessibleRevision = -1
    private var accessibleUppercase = false
    private func updateAccessibleKeys() {
        guard UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning else { return }
        guard engine.layoutRevision != accessibleRevision || engine.isUppercase != accessibleUppercase else { return }
        accessibleRevision = engine.layoutRevision
        accessibleUppercase = engine.isUppercase
        plane.accessibilityElements = engine.layout.keys.compactMap { key -> UIAccessibilityElement? in
            guard key.kind != .globe, key.kind != .hex else { return nil }
            let element = AccessibleKey(accessibilityContainer: plane)
            element.accessibilityFrameInContainerSpace = key.frame
            element.accessibilityTraits = .keyboardKey
            element.accessibilityLabel = switch key.kind {
            case .shift: "Shift"
            case .delete: "Delete"
            case .space: "Space"
            case .returnKey: plane.returnStyle.accessibilityLabel
            default: engine.displayLabel(for: key)
            }
            element.activate = { [weak self] in
                guard let self else { return }
                let at = CGPoint(x: key.frame.midX, y: key.frame.midY)
                self.keyFeedback()
                self.engine.touchBegan(id: -1, at: at)
                self.engine.touchEnded(id: -1, at: at)
            }
            return element
        }
    }

    private func updateCallout() {
        if let menu = engine.activeAccentMenu {
            endCalloutLinger()
            callout.show(nil, label: "")
            accentCallout.show(menu)
            return
        }
        accentCallout.show(nil)
        let layout = engine.layout
        if engine.showsKeyPopups, let key = engine.previewKey, let balloon = layout.balloon(for: key) {
            endCalloutLinger()
            let label = KeyboardKeyPlaneView.keycapLabel(engine.displayLabel(for: key))
            callout.show(balloon, label: label, style: KeyCalloutView.style(for: label))
            shownPreviewKind = key.kind
        } else if let kind = shownPreviewKind, calloutLingerWork == nil, engine.touches.isEmpty {
            // The finger lifted: Apple's pop-up and its grey key stay up 3 frames more (about
            // 50 ms after the letter lands, iOS 27.2 at 60 fps), then go in one frame.
            plane.lingeringKind = kind
            let work = DispatchWorkItem { [weak self] in self?.endCalloutLinger() }
            calloutLingerWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + KeyCalloutView.linger, execute: work)
        } else if calloutLingerWork == nil {
            shownPreviewKind = nil
            callout.show(nil, label: "")
        }
    }

    /// The key whose pop-up is up, or lingering after the finger lifted.
    private var shownPreviewKind: KeyKind?
    private var calloutLingerWork: DispatchWorkItem?

    private func endCalloutLinger() {
        calloutLingerWork?.cancel()
        calloutLingerWork = nil
        guard plane.lingeringKind != nil || shownPreviewKind != nil else { return }
        plane.lingeringKind = nil
        if engine.previewKey == nil {
            shownPreviewKind = nil
            callout.show(nil, label: "")
        }
    }
}

private final class AccessibleKey: UIAccessibilityElement {
    var activate: (() -> Void)?
    override func accessibilityActivate() -> Bool {
        activate?()
        return activate != nil
    }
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
