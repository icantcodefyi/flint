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
    }
}

// MARK: - KeyboardViewController

final class KeyboardViewController: UIInputViewController {
    private let rootContainer = FlintInputRootView()
    private let chromeModel = KeyboardChromeModel()
    private let liveMirror = LiveMirrorController()
    private let strikeSound = StrikeSoundPlayer()
    private let keysTransition = KeysToScreenTransition()

    private let boardView = QWERTYBoardView()
    private var sparkBarHost: UIHostingController<SparkBarView>!
    private var expandedHost: UIHostingController<ExpandedFlintView>?

    // Height & layout constraints
    private var heightConstraint: NSLayoutConstraint!
    private var sparkBarHeightConstraint: NSLayoutConstraint!
    private var boardTopToSparkConstraint: NSLayoutConstraint!
    private var boardHeightConstraint: NSLayoutConstraint!

    // Haptics (fired only when hasFullAccess == true)
    private let keyHaptic = UIImpactFeedbackGenerator(style: .light)
    private let rigidHaptic = UIImpactFeedbackGenerator(style: .rigid)
    private let selectionHaptic = UISelectionFeedbackGenerator()
    private let successHaptic = UINotificationFeedbackGenerator()

    // Typing ergonomics state
    private var lastSpaceTapTime: TimeInterval = 0
    private var lastTypedCharacterWasNonSpace: Bool = false
    private var draftRefreshWorkItem: DispatchWorkItem?

    // Strike choreography, Undo, Follow-up & Observation state
    private var strikeTasks: [Task<Void, Never>] = []
    private var undoDismissTask: Task<Void, Never>?
    private var hostSendCheckTask: Task<Void, Never>?
    private var sessionObservationGeneration: Int = 0
    private var wasSessionStreaming: Bool = false
    private var lastScreenCompletedAt: Date?
    private var lastPausedMirroredReply: String?
    private var lastSubmittedRequest: String?

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        // Keep URLCache at zero in the memory-constrained keyboard extension (< 40MB budget).
        URLCache.shared.memoryCapacity = 0
        URLCache.shared.diskCapacity = 0
        URLCache.shared.removeAllCachedResponses()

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

        liveMirror.onActiveStateChange = { [weak self] active in
            self?.chromeModel.isLiveMirrorActive = active
        }

        setupSparkBar()
        setupBoardView()
        setupConstraints()

        syncAppearanceAndCapabilities(forceHeartbeat: true)
        chromeModel.refreshRecents()
        syncAutoCapitalization()
        syncReturnKey()
        refreshDraftAndPasteboard(immediate: true)
        startObservingSession()

        if hasFullAccess {
            keyHaptic.prepare()
            rigidHaptic.prepare()
            selectionHaptic.prepare()
        }

        KeyboardMemory.logFootprint("viewDidLoad")
    }

    private var activeDocument: UUID?

    @discardableResult
    private func syncDocument() -> Bool {
        let current = textDocumentProxy.documentIdentifier
        guard current != activeDocument else { return true }
        if activeDocument != nil { clearDocument() }
        activeDocument = current
        return false
    }

    private func clearDocument() {
        activeDocument = nil
        lastSpaceTapTime = 0
        lastTypedCharacterWasNonSpace = false
        liveMirror.resetAll()
        wasSessionStreaming = false
        lastScreenCompletedAt = nil
        lastPausedMirroredReply = nil
        lastSubmittedRequest = nil
        chromeModel.quotedText = nil
        chromeModel.showingRecentsStrip = false
        collapseToKeys(cancelSession: true, showUndo: false, animated: false)
        draftRefreshWorkItem?.cancel()
        chromeModel.draftPreview = ""
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        clearDocument()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        guard activeDocument != nil, syncDocument(), !liveMirror.isMutatingProxy else { return }
        if chromeModel.isExpanded || chromeModel.showUndoChip {
            if !liveMirror.verify(textDocumentProxy) { dismissUndoChip() }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        syncDocument()
        syncAppearanceAndCapabilities(forceHeartbeat: true)
        chromeModel.refreshRecents()
        syncReturnKey()
        syncAutoCapitalization()
        refreshDraftAndPasteboard(immediate: true)
        updateLayoutHeights(animated: false)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        boardView.showGlobeKey = needsInputModeSwitchKey
        FullAccessHeartbeat.recordIfAvailable(hasFullAccess: hasFullAccess, force: true)
        KeyboardMemory.logFootprint("viewDidAppear")
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard !chromeModel.isStriking, !keysTransition.isAnimating else { return }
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
        guard activeDocument != nil else { return }
        syncDocument()
        syncAppearanceAndCapabilities(forceHeartbeat: false)
        syncReturnKey()
        syncAutoCapitalization()

        // Ignore proxy notifications caused by our own live-mirror mutations.
        if liveMirror.isMutatingProxy { return }
        if chromeModel.isExpanded || chromeModel.showUndoChip {
            liveMirror.verify(textDocumentProxy)
        }

        // Moment 2 t = 5.0: If the user tapped the host app's own Send button while Flint is expanded,
        // the host clears its field. Detect that cleanly and shrink back to keys.
        if chromeModel.isExpanded,
           !liveMirror.committedText.isEmpty,
           chromeModel.session.phase == .done {
            let current = readFullDraft().trimmingCharacters(in: .whitespacesAndNewlines)
            if current.isEmpty {
                scheduleHostSendAutoShrink()
                return
            } else {
                hostSendCheckTask?.cancel()
            }
        }

        // If the user sent or cleared the field while Undo was visible, hide Undo immediately.
        if !chromeModel.isExpanded && chromeModel.showUndoChip {
            let current = readFullDraft().trimmingCharacters(in: .whitespacesAndNewlines)
            if current.isEmpty || !liveMirror.isActive {
                dismissUndoChip()
                liveMirror.resetAll()
                lastScreenCompletedAt = nil
                lastPausedMirroredReply = nil
            }
        }

        if !chromeModel.isExpanded { refreshDraftAndPasteboard(immediate: false) }
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        KeyboardMemory.logFootprint("didReceiveMemoryWarning")
        if !chromeModel.isExpanded {
            chromeModel.session.reset()
            releaseExpandedHostIfCollapsed()
        }
    }

    deinit {
        strikeTasks.forEach { $0.cancel() }
        undoDismissTask?.cancel()
        hostSendCheckTask?.cancel()
    }

    // MARK: - View Construction

    private func setupSparkBar() {
        let sparkView = SparkBarView(
            model: chromeModel,
            onTapCopiedChip: { [weak self] in self?.handleTapCopiedChip() },
            onClearCopied: { [weak self] in self?.handleClearCopiedChip() },
            onTapSpark: { [weak self] in self?.handleTapSpark() },
            onTapStarter: { [weak self] starter in self?.handleTapStarter(starter) },
            onTapUndo: { [weak self] in self?.handleTapUndo() },
            onToggleRecents: { [weak self] in self?.handleToggleRecents() },
            onTapRecent: { [weak self] card in self?.handleTapRecent(card) },
            onDismissPrivacyLine: { [weak self] in self?.handleDismissPrivacyLine() }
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
            onBackToKeys: { [weak self] in self?.handleBackToKeys() },
            onCancel: { [weak self] in self?.handleCancel() },
            onSend: { [weak self] outgoing, insertOnly in self?.handleSend(outgoing, insertOnly: insertOnly) }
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
            host.view.bottomAnchor.constraint(equalTo: rootContainer.bottomAnchor),
        ])

        expandedHost = host
        return host
    }

    private func releaseExpandedHostIfCollapsed() {
        guard !chromeModel.isExpanded, let host = expandedHost else { return }
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
        expandedHost = nil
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
        boardHeightConstraint = boardView.heightAnchor.constraint(equalToConstant: collapsedBoardHeight)
        boardTopToSparkConstraint = boardView.topAnchor.constraint(equalTo: sparkBarHost.view.bottomAnchor)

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
            boardTopToSparkConstraint,
            boardHeightConstraint,
        ])

        boardView.isCompact = isLandscape
    }

    // MARK: - Height Calculations

    private var isLandscape: Bool {
        if traitCollection.verticalSizeClass == .compact { return true }
        return view.bounds.width > 500
    }

    private func sparkBarHeight() -> CGFloat {
        44
    }

    // Keep the fading keys at their normal size during canvas expansion.
    private var collapsedBoardHeight: CGFloat { (isLandscape ? 194 : 260) - sparkBarHeight() }

    private func targetKeyboardHeight() -> CGFloat {
        if chromeModel.isExpanded {
            return isLandscape ? 276 : 430
        }
        return isLandscape ? 194 : 260
    }

    private func updateLayoutHeights(animated: Bool, springDuration: TimeInterval = 0.35) {
        sparkBarHeightConstraint.constant = sparkBarHeight()
        boardView.isCompact = isLandscape
        boardHeightConstraint.constant = collapsedBoardHeight
        let newHeight = targetKeyboardHeight()

        let applyChanges = {
            self.heightConstraint.constant = newHeight
            self.view.layoutIfNeeded()
        }

        if animated {
            if UIAccessibility.isReduceMotionEnabled {
                UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseOut, .allowUserInteraction], animations: applyChanges)
            } else {
                // Critically damped spring (bounce: 0.0 -> zero overshoot, response 0.35s per Moment 1).
                UIView.animate(
                    springDuration: springDuration,
                    bounce: 0.0,
                    options: [.allowUserInteraction, .beginFromCurrentState],
                    animations: applyChanges
                )
            }
        } else {
            applyChanges()
        }
    }

    // MARK: - Session Observation (Live Mirror + Content-Landed Haptic + Recents)

    private func startObservingSession() {
        sessionObservationGeneration += 1
        let generation = sessionObservationGeneration
        observeSessionTick(generation: generation)
    }

    private func observeSessionTick(generation: Int) {
        guard generation == sessionObservationGeneration else { return }
        if activeDocument != nil { syncDocument() }
        let session = chromeModel.session

        let (phase, replyText) = withObservationTracking {
            (session.phase, session.replyText)
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observeSessionTick(generation: generation)
            }
        }

        // Detect completion of a stream -> record timestamp for 2-min follow-up window and refresh recents.
        // Note: FlintCanvas fires the single light haptic when streaming + Monid queries finish.
        let streamingNow = (phase == .thinking || phase == .streaming)
        if wasSessionStreaming && phase == .done {
            // Return unused pages from the stream/parser to the system in this small extension.
            malloc_zone_pressure_relief(nil, 0)
            KeyboardMemory.logFootprint("streamCompleted")
            lastScreenCompletedAt = Date()
            chromeModel.refreshRecents()
        }
        wasSessionStreaming = streamingNow

        // Mirror live reply into host field whenever the screen is expanded and settled (.done).
        // Never mutate the host draft while streaming/thinking or on failure so "Your draft is untouched" holds true.
        if chromeModel.isExpanded, phase == .done {
            liveMirror.scheduleMirror(replyText: replyText) { [weak self] in
                self?.currentProxy()
            }
        } else {
            liveMirror.pauseForCollapse()
        }
    }

    private func currentProxy() -> UITextDocumentProxy? {
        guard activeDocument != nil, syncDocument() else { return nil }
        return textDocumentProxy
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
            dark = traitDark
        default:
            dark = traitDark
        }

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
            chromeModel.refreshRecents()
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
                // Checks metadata flag only (`hasStrings`); never reads pasteboard contents until user taps.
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
        guard before.last == " " else { return false }
        let trimmed = before.dropLast(while: { $0 == " " })
        guard let prev = trimmed.last else { return true }
        return prev == "." || prev == "!" || prev == "?"
    }

    // MARK: - Spark Bar Actions

    private func handleDismissPrivacyLine() {
        if hasFullAccess { selectionHaptic.selectionChanged() }
        withAnimation(.easeOut(duration: 0.18)) {
            chromeModel.markPrivacyLineSeen()
        }
    }

    private func handleTapCopiedChip() {
        guard currentProxy() != nil else { return }
        guard hasFullAccess else { return }
        selectionHaptic.selectionChanged()
        // Read pasteboard string ONLY on explicit user tap.
        if let raw = UIPasteboard.general.string {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                chromeModel.quotedText = trimmed
            }
        }
    }

    private func handleClearCopiedChip() {
        if hasFullAccess { selectionHaptic.selectionChanged() }
        chromeModel.quotedText = nil
    }

    private func handleToggleRecents() {
        if hasFullAccess { selectionHaptic.selectionChanged() }
        chromeModel.refreshRecents()
        withAnimation(.easeOut(duration: 0.16)) {
            chromeModel.showingRecentsStrip.toggle()
        }
    }

    private func handleTapUndo() {
        guard currentProxy() != nil else { return }
        dismissUndoChip()
        if liveMirror.restoreOriginalDraft(proxy: textDocumentProxy), hasFullAccess { keyHaptic.impactOccurred() }
        lastPausedMirroredReply = nil
        refreshDraftAndPasteboard(immediate: true)
        syncAutoCapitalization()
        syncReturnKey()
    }

    private func handleTapStarter(_ starter: KeyboardStarter) {
        guard currentProxy() != nil else { return }
        guard hasFullAccess else { return }
        selectionHaptic.selectionChanged()
        boardView.cancelActiveTouch()
        chromeModel.markPrivacyLineSeen()
        chromeModel.showingRecentsStrip = false
        dismissUndoChip()

        let currentDraft = readFullDraft()
        chromeModel.draftPreview = currentDraft
        liveMirror.beginSession(originalDraft: currentDraft, proxy: textDocumentProxy)

        ensureSessionObserverBound()
        wasSessionStreaming = false
        chromeModel.session.open(starter.card, surface: .keyboard)
        lastScreenCompletedAt = Date()
        lastSubmittedRequest = starter.card.title
        chromeModel.refreshRecents()

        expandInstant()
        KeyboardMemory.logFootprint("starterOpened-\(starter.rawValue)")
    }

    private func handleTapRecent(_ card: FlintCard) {
        guard currentProxy() != nil else { return }
        guard hasFullAccess else { return }
        selectionHaptic.selectionChanged()
        boardView.cancelActiveTouch()
        chromeModel.markPrivacyLineSeen()
        chromeModel.showingRecentsStrip = false
        dismissUndoChip()

        let currentDraft = readFullDraft()
        chromeModel.draftPreview = currentDraft
        liveMirror.beginSession(originalDraft: currentDraft, proxy: textDocumentProxy)

        ensureSessionObserverBound()
        wasSessionStreaming = false
        chromeModel.session.open(card, surface: .keyboard)
        lastScreenCompletedAt = Date()
        lastSubmittedRequest = card.title

        expandInstant()
        KeyboardMemory.logFootprint("recentOpened")
    }

    private func handleTapSpark() {
        guard currentProxy() != nil else { return }
        guard hasFullAccess else { return }
        guard !chromeModel.isStriking else { return }

        // Moment 1 t = 0.00: one rigid haptic, one short strike sound (spark tap only).
        rigidHaptic.impactOccurred(intensity: 0.9)
        strikeSound.play(hasFullAccess: hasFullAccess)

        boardView.cancelActiveTouch()
        chromeModel.markPrivacyLineSeen()
        chromeModel.showingRecentsStrip = false
        dismissUndoChip()

        let fullDraft = readFullDraft()
        chromeModel.draftPreview = fullDraft
        let trimmedDraft = fullDraft.trimmingCharacters(in: .whitespacesAndNewlines)

        ensureSessionObserverBound()

        // Shared Decision 1 / §2.6: If there is a paused screen < 2 minutes old and the user
        // went back to keys and typed a refinement in the host field, treat this spark as a followUp.
        let field = textDocumentProxy.flintFieldKind
        let screenAge = lastScreenCompletedAt.map { Date().timeIntervalSince($0) }
        let hasRecentActiveScreen = !chromeModel.session.program.isEmpty
            && chromeModel.session.context?.field == field
            && (screenAge ?? .infinity) < 120.0

        if hasRecentActiveScreen && chromeModel.quotedText == nil {
            if let pausedReply = lastPausedMirroredReply, trimmedDraft == pausedReply {
                // User didn't alter the mirrored reply; simply reopen the active screen.
                liveMirror.verify(textDocumentProxy)
                expandInstant()
                return
            }
            if !trimmedDraft.isEmpty && trimmedDraft != lastSubmittedRequest {
                liveMirror.beginSession(originalDraft: fullDraft, proxy: textDocumentProxy)
                wasSessionStreaming = true
                lastSubmittedRequest = trimmedDraft
                chromeModel.session.followUp(trimmedDraft)
                performStrikeChoreography(hasDraftToUnderline: true)
                KeyboardMemory.logFootprint("sparkFollowUp")
                return
            }
        }

        // Fresh ask.
        let place = FlintSettings.placeLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let context = FlintContext(
            surface: .keyboard,
            draft: fullDraft,
            quoted: chromeModel.quotedText,
            hostApp: nil,
            place: place.isEmpty ? nil : place,
            field: field
        )
        let request = trimmedDraft.isEmpty ? "reply to this" : trimmedDraft

        liveMirror.beginSession(originalDraft: fullDraft, proxy: textDocumentProxy)
        wasSessionStreaming = true
        lastSubmittedRequest = request
        lastPausedMirroredReply = nil
        chromeModel.session.ask(request, context: context)

        performStrikeChoreography(hasDraftToUnderline: !trimmedDraft.isEmpty || (chromeModel.quotedText?.isEmpty == false))
        KeyboardMemory.logFootprint("sparkExpanded")
    }

    private func ensureSessionObserverBound() {
        let before = ObjectIdentifier(chromeModel.session)
        chromeModel.ensureSessionMatchesSettings()
        let after = ObjectIdentifier(chromeModel.session)
        if before != after {
            startObservingSession()
        }
    }

    // MARK: - Moment 1: The Strike Choreography (Exact Timings)

    private func performStrikeChoreography(hasDraftToUnderline: Bool) {
        guard !chromeModel.isExpanded else { return }
        cancelStrikeTasks()
        let expanded = ensureExpandedViewLoaded()

        if UIAccessibility.isReduceMotionEnabled {
            chromeModel.isExpanded = true
            chromeModel.isStriking = false
            chromeModel.strikeDraftProgress = 0
            chromeModel.canvasStrikeProgress = nil
            expanded.view.isHidden = false
            expanded.view.alpha = 0
            updateLayoutHeights(animated: true)
            UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                self.sparkBarHost.view.alpha = 0
                self.boardView.alpha = 0
                expanded.view.alpha = 1
            } completion: { _ in
                guard self.chromeModel.isExpanded else { return }
                self.sparkBarHost.view.isHidden = true
                self.boardView.isHidden = true
            }
            return
        }

        chromeModel.isStriking = true
        chromeModel.strikeDraftProgress = 0
        chromeModel.canvasStrikeProgress = hasDraftToUnderline ? 0.35 : 0.0

        // 0.00 to 0.25s: 2pt orange line runs under the quoted draft, left to right;
        // letters behind it drop to tertiary grey.
        if hasDraftToUnderline {
            withAnimation(.easeInOut(duration: 0.25)) {
                chromeModel.strikeDraftProgress = 1.0
            }
        }

        if KeysToScreenTransition.shouldAnimate {
            let glyphDelayNs: UInt64 = hasDraftToUnderline ? 40_000_000 : 0
            let morphDelayNs: UInt64 = hasDraftToUnderline ? 160_000_000 : 50_000_000

            let glyphTask = Task { [weak self] in
                if glyphDelayNs > 0 { try? await Task.sleep(nanoseconds: glyphDelayNs) }
                guard !Task.isCancelled, let self, self.chromeModel.isStriking else { return }
                UIView.animate(withDuration: 0.11, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                    self.boardView.setGlyphsAlpha(0)
                }
            }
            strikeTasks.append(glyphTask)

            if hasDraftToUnderline {
                let sparkFadeTask = Task { [weak self] in
                    try? await Task.sleep(nanoseconds: 100_000_000)
                    guard !Task.isCancelled, let self, self.chromeModel.isStriking else { return }
                    UIView.animate(withDuration: 0.06, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                        self.sparkBarHost.view.alpha = 0
                    }
                }
                strikeTasks.append(sparkFadeTask)
            }

            let morphTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: morphDelayNs)
                guard !Task.isCancelled, let self, self.chromeModel.isStriking else { return }
                let collapsedH = self.isLandscape ? CGFloat(194) : CGFloat(260)
                let expandedH = self.isLandscape ? CGFloat(276) : CGFloat(430)
                self.chromeModel.isExpanded = true

                self.keysTransition.animateExpand(.init(
                    container: self.rootContainer,
                    boardView: self.boardView,
                    sparkBarView: self.sparkBarHost.view,
                    expandedView: expanded.view,
                    isDark: self.chromeModel.isDark,
                    isCompact: self.isLandscape,
                    collapsedHeight: collapsedH,
                    expandedHeight: expandedH,
                    sparkBarHeight: self.sparkBarHeight(),
                    growHeightImmediate: { [weak self] in
                        self?.updateLayoutHeights(animated: false)
                    },
                    beginCanvasHairline: { [weak self] duration in
                        withAnimation(.easeOut(duration: duration)) {
                            self?.chromeModel.canvasStrikeProgress = 1.0
                        }
                    },
                    onComplete: { [weak self] in
                        guard let self else { return }
                        self.chromeModel.isStriking = false
                        self.chromeModel.strikeDraftProgress = 0
                        self.chromeModel.canvasStrikeProgress = nil
                        guard self.chromeModel.isExpanded else { return }
                        self.sparkBarHost.view.isHidden = true
                        self.boardView.isHidden = true
                        self.boardView.setGlyphsAlpha(1.0)
                        KeyboardMemory.logFootprint("morphExpanded")
                    }
                ))
            }
            strikeTasks.append(morphTask)
            return
        }

        // 0.10 to 0.30s: Key glyphs fade out. Keycaps stay visible for a beat.
        let glyphTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 100_000_000) // 0.10s
            guard !Task.isCancelled, let self, self.chromeModel.isStriking else { return }
            UIView.animate(withDuration: 0.20, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                self.boardView.setGlyphsAlpha(0)
            }
        }
        strikeTasks.append(glyphTask)

        // 0.20 to 0.55s: Keyboard height springs from keys to 430pt (response 0.35, no overshoot).
        // Keycaps crossfade into the skeleton at final positions; orange hairline reaches right edge.
        let expandTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 200_000_000) // 0.20s
            guard !Task.isCancelled, let self, self.chromeModel.isStriking else { return }

            self.chromeModel.isExpanded = true
            expanded.view.isHidden = false
            expanded.view.alpha = 0

            self.updateLayoutHeights(animated: true, springDuration: 0.35)

            withAnimation(.easeOut(duration: 0.35)) {
                self.chromeModel.canvasStrikeProgress = 1.0
            }

            UIView.animate(withDuration: 0.35, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) {
                self.sparkBarHost.view.alpha = 0
                self.boardView.alpha = 0
                expanded.view.alpha = 1
            }
        }
        strikeTasks.append(expandTask)

        // 0.55s: Line reaches right edge and hands off to FlintCanvas's top progress hairline;
        // quote is replaced by the real statusLine.
        let handoffTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 550_000_000) // 0.55s
            guard !Task.isCancelled, let self else { return }
            self.chromeModel.isStriking = false
            self.chromeModel.strikeDraftProgress = 0
            self.chromeModel.canvasStrikeProgress = nil

            guard self.chromeModel.isExpanded else { return }
            self.sparkBarHost.view.isHidden = true
            self.boardView.isHidden = true
            self.boardView.setGlyphsAlpha(1.0)
        }
        strikeTasks.append(handoffTask)
    }

    /// Clean spring expansion used for instant starters, recents, and resuming a paused screen.
    private func expandInstant() {
        guard !chromeModel.isExpanded else { return }
        cancelStrikeTasks()
        let expanded = ensureExpandedViewLoaded()
        chromeModel.isStriking = false
        chromeModel.strikeDraftProgress = 0
        chromeModel.canvasStrikeProgress = nil
        chromeModel.isExpanded = true

        let existingReply = chromeModel.session.replyText.trimmingCharacters(in: .whitespacesAndNewlines)
        if chromeModel.session.phase == .done, !existingReply.isEmpty {
            liveMirror.scheduleMirror(replyText: existingReply) { [weak self] in
                self?.currentProxy()
            }
        }

        if KeysToScreenTransition.shouldAnimate {
            let collapsedH = isLandscape ? CGFloat(194) : CGFloat(260)
            let expandedH = isLandscape ? CGFloat(276) : CGFloat(430)
            UIView.animate(withDuration: 0.07, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                self.boardView.setGlyphsAlpha(0)
            }
            let instantMorphTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 45_000_000)
                guard !Task.isCancelled, let self, self.chromeModel.isExpanded else { return }
                self.keysTransition.animateExpand(.init(
                    container: self.rootContainer,
                    boardView: self.boardView,
                    sparkBarView: self.sparkBarHost.view,
                    expandedView: expanded.view,
                    isDark: self.chromeModel.isDark,
                    isCompact: self.isLandscape,
                    collapsedHeight: collapsedH,
                    expandedHeight: expandedH,
                    sparkBarHeight: self.sparkBarHeight(),
                    growHeightImmediate: { [weak self] in
                        self?.updateLayoutHeights(animated: false)
                    },
                    beginCanvasHairline: { _ in },
                    onComplete: { [weak self] in
                        guard let self, self.chromeModel.isExpanded else { return }
                        self.sparkBarHost.view.isHidden = true
                        self.boardView.isHidden = true
                        self.boardView.setGlyphsAlpha(1.0)
                        KeyboardMemory.logFootprint("morphInstantExpanded")
                    }
                ))
            }
            strikeTasks.append(instantMorphTask)
            return
        }

        expanded.view.isHidden = false
        expanded.view.alpha = 0

        updateLayoutHeights(animated: true, springDuration: 0.30)

        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.sparkBarHost.view.alpha = 0
            self.boardView.alpha = 0
            expanded.view.alpha = 1
        } completion: { _ in
            guard self.chromeModel.isExpanded else { return }
            self.sparkBarHost.view.isHidden = true
            self.boardView.isHidden = true
            self.boardView.setGlyphsAlpha(1.0)
        }
    }

    private func cancelStrikeTasks() {
        strikeTasks.forEach { $0.cancel() }
        strikeTasks.removeAll()
        keysTransition.cancel()
    }

    // MARK: - Collapse, Done/Insert, Cancel & Host-Send Auto-Shrink

    private func handleBackToKeys() {
        guard currentProxy() != nil else { return }
        if hasFullAccess { keyHaptic.impactOccurred() }
        if chromeModel.session.phase == .done {
            liveMirror.flushHumanReply(chromeModel.session.replyText, proxy: textDocumentProxy)
        } else {
            liveMirror.pauseForCollapse()
        }
        let shouldShowUndo = liveMirror.didModifyHostField
        if liveMirror.isActive && liveMirror.hasSuccessfullyMirrored {
            lastPausedMirroredReply = liveMirror.committedText
        }
        collapseToKeys(cancelSession: false, showUndo: shouldShowUndo)
    }

    private func handleCancel() {
        guard currentProxy() != nil else { return }
        if hasFullAccess { keyHaptic.impactOccurred() }
        let wasModified = liveMirror.didModifyHostField
        liveMirror.pauseForCollapse()

        // If live mirror already wrote into the host field, Cancel restores the original draft.
        if wasModified {
            liveMirror.restoreOriginalDraft(proxy: textDocumentProxy)
        }
        liveMirror.resetAll()
        lastScreenCompletedAt = nil
        lastPausedMirroredReply = nil
        collapseToKeys(cancelSession: true, showUndo: false)
    }

    private func handleSend(_ outgoing: FlintOutgoing, insertOnly: Bool) {
        guard currentProxy() != nil else { return }
        guard chromeModel.isExpanded, chromeModel.session.phase == .done,
              liveMirror.commitFinalReply(outgoing.text, insertOnly: insertOnly, proxy: textDocumentProxy)
        else { return }
        chromeModel.quotedText = nil

        if let card = outgoing.card {
            FlintRecents.save(card)
            chromeModel.refreshRecents()
        }

        if hasFullAccess {
            successHaptic.notificationOccurred(.success)
        }

        let shouldShowUndo = liveMirror.didModifyHostField
        lastPausedMirroredReply = insertOnly ? nil : liveMirror.committedText
        lastScreenCompletedAt = Date()
        collapseToKeys(cancelSession: false, showUndo: shouldShowUndo)
        refreshDraftAndPasteboard(immediate: true)
        syncAutoCapitalization()
        syncReturnKey()
    }

    private func scheduleHostSendAutoShrink() {
        hostSendCheckTask?.cancel()
        hostSendCheckTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 70_000_000) // 70 ms settle
            guard !Task.isCancelled, let self else { return }
            guard self.currentProxy() != nil, self.chromeModel.isExpanded,
                  !self.liveMirror.isMutatingProxy,
                  !self.liveMirror.committedText.isEmpty else { return }
            let remaining = self.readFullDraft().trimmingCharacters(in: .whitespacesAndNewlines)
            guard remaining.isEmpty else { return }

            self.liveMirror.resetAll()
            self.chromeModel.quotedText = nil
            self.lastScreenCompletedAt = nil
            self.lastPausedMirroredReply = nil
            self.collapseToKeys(cancelSession: false, showUndo: false)
        }
    }

    private func collapseToKeys(cancelSession: Bool, showUndo: Bool, animated: Bool = true) {
        let wasExpanded = chromeModel.isExpanded
        cancelStrikeTasks()
        hostSendCheckTask?.cancel()
        boardView.cancelActiveTouch()

        if cancelSession {
            chromeModel.session.cancel()
            chromeModel.session.reset()
        }

        chromeModel.isStriking = false
        chromeModel.strikeDraftProgress = 0
        chromeModel.canvasStrikeProgress = nil
        chromeModel.isExpanded = false
        chromeModel.refreshRecents()

        if showUndo {
            presentUndoChip()
        } else {
            dismissUndoChip()
        }

        syncReturnKey()
        syncAutoCapitalization()
        refreshDraftAndPasteboard(immediate: true)

        let finishCollapseCleanup: () -> Void = { [weak self] in
            guard let self, !self.chromeModel.isExpanded else { return }
            self.expandedHost?.view.isHidden = true
            // Release the SwiftUI canvas hosting controller + its backing render buffers while collapsed.
            // `chromeModel.session` retains program + state (~KB) for 2-minute follow-ups.
            self.releaseExpandedHostIfCollapsed()
            URLCache.shared.removeAllCachedResponses()
            // Let UIKit release the transition buffers before reclaiming free pages.
            DispatchQueue.main.async {
                malloc_zone_pressure_relief(nil, 0)
                KeyboardMemory.logFootprint("collapsedToKeys")
            }
        }

        if wasExpanded && animated && KeysToScreenTransition.shouldAnimate && view.window != nil {
            let collapsedH = isLandscape ? CGFloat(194) : CGFloat(260)
            let expandedH = isLandscape ? CGFloat(276) : CGFloat(430)
            keysTransition.animateCollapse(.init(
                container: rootContainer,
                boardView: boardView,
                sparkBarView: sparkBarHost.view,
                expandedView: expandedHost?.view,
                isDark: chromeModel.isDark,
                isCompact: isLandscape,
                collapsedHeight: collapsedH,
                expandedHeight: expandedH,
                sparkBarHeight: sparkBarHeight(),
                shrinkHeightImmediate: { [weak self] in
                    self?.updateLayoutHeights(animated: false)
                },
                onComplete: finishCollapseCleanup
            ))
            return
        }

        sparkBarHost.view.isHidden = false
        boardView.isHidden = false
        boardView.setGlyphsAlpha(1.0)
        sparkBarHost.view.alpha = animated ? 0 : 1
        boardView.alpha = animated ? 0 : 1

        updateLayoutHeights(animated: animated, springDuration: 0.30)

        if animated {
            UIView.animate(withDuration: 0.20, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                self.expandedHost?.view.alpha = 0
                self.sparkBarHost.view.alpha = 1
                self.boardView.alpha = 1
            } completion: { _ in
                finishCollapseCleanup()
            }
        } else {
            expandedHost?.view.alpha = 0
            finishCollapseCleanup()
        }
    }

    private func presentUndoChip() {
        undoDismissTask?.cancel()
        chromeModel.showUndoChip = true
        undoDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 10_000_000_000) // 10 seconds (§2.3)
            guard !Task.isCancelled, let self else { return }
            withAnimation(.easeOut(duration: 0.20)) {
                self.chromeModel.showUndoChip = false
            }
        }
    }

    private func dismissUndoChip() {
        undoDismissTask?.cancel()
        undoDismissTask = nil
        if chromeModel.showUndoChip {
            chromeModel.showUndoChip = false
        }
    }
}

// MARK: - QWERTYBoardDelegate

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

    func boardDidToggleShift(to newState: ShiftState) {}

    func boardDidChangeLayer(to layer: KeyboardLayer) {
        if layer == .letters {
            syncAutoCapitalization()
        }
    }

    func boardDidInsertCharacter(_ text: String) {
        lastTypedCharacterWasNonSpace = true
        dismissUndoChip()
        if chromeModel.showingRecentsStrip {
            chromeModel.showingRecentsStrip = false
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
        dismissUndoChip()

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
        lastTypedCharacterWasNonSpace = false
        dismissUndoChip()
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
        dismissUndoChip()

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
