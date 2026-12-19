import OpenUI
import SwiftUI

/// Renders a live Flint OpenUI screen from `FlintSession`, syncing `Reply` state and handling Send/Done,
/// nudges & follow-ups, external links, skeleton-first streaming, hairline hand-off, and calm failures.
public struct FlintCanvas: View {
    // MARK: - Tool Provider Hook
    // Engine lane hook: set `FlintCanvas.toolProviderFactory` (or install `FlintTools` here once landed in Monid/).
    @MainActor
    public static var toolProviderFactory: ((FlintSession) -> (any OpenUIToolProvider)?)? = nil

    @Bindable var session: FlintSession
    let explicitStrikeProgress: CGFloat?
    let onSend: (FlintOutgoing) -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.flintStrikeProgress) private var envStrikeProgress
    @Environment(\.flintHideStatusLine) private var hideStatusLine
    @Environment(\.flintReplyMirroredLive) private var isMirroredLive
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var bridgeHolder = BridgeHolder()
    @State private var isQueryLoading = false
    @State private var wasWorking = false
    @State private var hasMountedScreen = false
    @State private var isSplitInvalid = false

    // Nudge / follow-up in-place refinement state: keep previous screen at 60% opacity while new program streams
    @State private var dimmedPreviousProgram: String?
    @State private var preservedStateJSON: String?
    @State private var lastCompletedProgram: String = ""
    @State private var lastCompletedRequest: String = ""

    public init(
        session: FlintSession,
        strikeProgress: CGFloat? = nil,
        onSend: @escaping (FlintOutgoing) -> Void
    ) {
        self.session = session
        self.explicitStrikeProgress = strikeProgress
        self.onSend = onSend
    }

    private var effectiveStrikeProgress: CGFloat? {
        explicitStrikeProgress ?? envStrikeProgress
    }

    private var cleanStatusLine: String {
        let trimmed = session.statusLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        // Status is always true — never show a generic "Thinking" placeholder.
        let lower = trimmed.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".… "))
        if lower == "thinking" { return "" }
        return trimmed
    }

    private var hasRenderableLiveProgram: Bool {
        let trimmed = session.program.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return false }
        if !session.isStreaming { return true }
        return FlintStreamingLayout.hasScreenHeader(in: trimmed)
    }

    private var expectedBodySlotCount: Int {
        FlintStreamingLayout.expectedBodySlotCount(in: session.program)
    }

    private var canRetrySession: Bool {
        guard session.context != nil else { return false }
        return !session.request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !session.program.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var isRefiningInPlace: Bool {
        dimmedPreviousProgram != nil && session.isStreaming && !hasRenderableLiveProgram
    }

    private var isWorking: Bool {
        session.isStreaming || isQueryLoading
    }

    private var shouldReserveMonidSourceFooter: Bool {
        session.supportsLiveMonidSource || session.monidSourceLine != nil
    }

    private var visibleMonidSourceLine: FlintMonidSourceLine? {
        guard session.phase == .done,
              !isWorking,
              !isRefiningInPlace,
              hasRenderableLiveProgram
        else { return nil }
        return session.monidSourceLine
    }

    public var body: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-flint-gallery") {
            FlintGalleryLaunchView()
        } else {
            canvasBody
        }
        #else
        canvasBody
        #endif
    }

    @ViewBuilder
    private var canvasBody: some View {
        let bridge = bridgeHolder.bridge(
            session: session,
            onSend: onSend,
            openURL: openURL,
            // The holder retains these callbacks. Capture individual bindings,
            // never the canvas (which also owns the holder).
            onNudge: beginNudgeRefinement,
            onSplitValidityChange: { [invalid = $isSplitInvalid] valid in
                if invalid.wrappedValue == valid { invalid.wrappedValue = !valid }
            },
            onScreenMounted: { [mounted = $hasMountedScreen] in
                if !mounted.wrappedValue { mounted.wrappedValue = true }
            }
        )

        VStack(spacing: 0) {
            FlintStrikeHairline(
                active: isWorking,
                strikeProgress: effectiveStrikeProgress
            )

            if !hideStatusLine && !cleanStatusLine.isEmpty {
                quietStatusHeader(cleanStatusLine, active: isWorking)
                    .transition(.opacity)
            }

            ZStack(alignment: .top) {
                FlintTheme.canvasBackground.ignoresSafeArea()

                if isRefiningInPlace, let previous = dimmedPreviousProgram {
                    liveProgramView(program: previous, isStreaming: false, syncReplyEnabled: false, bridge: bridge)
                        .opacity(0.60)
                        .allowsHitTesting(false)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isRefiningInPlace)
                } else if !hasRenderableLiveProgram {
                    emptyOrWaitingView
                } else {
                    liveProgramView(program: session.program, isStreaming: session.isStreaming, syncReplyEnabled: true, bridge: bridge)
                }
            }
            .environment(\.flintReserveSourceFooter, shouldReserveMonidSourceFooter)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if shouldReserveMonidSourceFooter {
                quietMonidSourceFooter(visibleMonidSourceLine)
            }
        }
        .background(FlintTheme.canvasBackground)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: session.phase) { oldPhase, newPhase in
            handlePhaseChange(from: oldPhase, to: newPhase)
        }
        .onChange(of: session.program) { _, newProgram in
            let trimmed = newProgram.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                hasMountedScreen = false
                isSplitInvalid = false
            } else if !session.isStreaming {
                lastCompletedProgram = newProgram
            }
            if hasRenderableLiveProgram && dimmedPreviousProgram != nil {
                dimmedPreviousProgram = nil
            }
        }
        .onChange(of: isWorking) { oldVal, newVal in
            if oldVal && !newVal && hasRenderableLiveProgram {
                FlintHaptics.lightTap()
            }
            wasWorking = newVal
        }
    }

    private func quietStatusHeader(_ text: String, active: Bool) -> some View {
        HStack(spacing: 6) {
            if active {
                Circle()
                    .fill(FlintTheme.accent)
                    .frame(width: 5, height: 5)
            }
            SwiftUI.Text(text)
                .font(FlintTheme.Typography.caption)
                .foregroundStyle(FlintTheme.labelSecondary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, FlintTheme.Spacing.canvasInset)
        .padding(.top, 6)
        .padding(.bottom, 2)
        .background(FlintTheme.canvasBackground)
    }

    private func quietMonidSourceFooter(_ sourceLine: FlintMonidSourceLine?) -> some View {
        ZStack(alignment: .leading) {
            // Reserve one Dynamic Type caption line from the start of a live screen
            // so revealing the settled Monid source never shifts the canvas layout.
            SwiftUI.Text(" ")
                .font(.caption)
                .lineLimit(1)
                .hidden()
                .accessibilityHidden(true)

            if let sourceLine {
                HStack(spacing: 0) {
                    SwiftUI.Text(sourceLine.sourceText)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if let costText = sourceLine.costText {
                        SwiftUI.Text(" · \(costText)")
                            .lineLimit(1)
                            .fixedSize()
                            .layoutPriority(1)
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(FlintTheme.labelSecondary)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(sourceLine.accessibilityLabel)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, FlintTheme.Spacing.canvasInset)
        .padding(.bottom, 6)
        .background(FlintTheme.canvasBackground)
        .animation(reduceMotion ? nil : FlintTheme.Motion.subtle, value: sourceLine)
    }

    @ViewBuilder
    private var emptyOrWaitingView: some View {
        switch session.phase {
        case .thinking, .streaming:
            FlintThinkingPlaceholder()
                .transition(.opacity)
        case .failed(let message):
            FlintFailureView(
                message: plainFailureText(message, isUpdateFailure: isMirroredLive),
                canRetry: canRetrySession,
                onRetry: retrySession
            )
            .transition(.opacity)
        case .idle, .done:
            Color.clear
        }
    }

    @ViewBuilder
    private func liveProgramView(
        program: String,
        isStreaming: Bool,
        syncReplyEnabled: Bool,
        bridge: FlintCanvasBridge
    ) -> some View {
        let provider = Self.toolProviderFactory?(session) ?? FlintTools.provider(for: session)

        OpenUIView(program, isStreaming: isStreaming, state: $session.state) { scope in
            VStack(spacing: 0) {
                if !scope.query.errors.isEmpty {
                    queryErrorBanner(scope.query)
                }

                if case .failed(let message) = session.phase {
                    inlineFailureBanner(plainFailureText(message, isUpdateFailure: true))
                }

                ZStack(alignment: .topLeading) {
                    if isStreaming && !hasMountedScreen {
                        FlintThinkingPlaceholder(bodySlotCount: expectedBodySlotCount)
                    }
                    scope.content
                        .environment(\.flintQueryLoading, scope.query.isLoading)
                        .environment(\.flintSessionReplyText, session.replyText)
                        .environment(\.flintExpectedBodySlotCount, expectedBodySlotCount)
                        .environment(\.flintSplitInvalid, isSplitInvalid)
                        .environment(\.flintSyncReplyEnabled, syncReplyEnabled)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .onChange(of: scope.query.isLoading, initial: true) { _, loading in
                if isQueryLoading != loading {
                    isQueryLoading = loading
                }
                bridge.isQueryLoading = loading
            }
        }
        .openUILibrary(FlintLibrary.library)
        .openUITools(provider)
        .environment(\.flintBridge, bridge)
        .onOpenUIAction { event in
            switch event {
            case .continueConversation(let message, _, _):
                let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    beginNudgeRefinement(trimmed)
                }
            case .openURL(let url, _):
                openURL(url)
            case .custom:
                break
            }
        }
    }

    private var beginNudgeRefinement: (String) -> Void {
        { [session, lastCompletedProgram, previous = $dimmedPreviousProgram, saved = $preservedStateJSON] message in
            let current = session.program.trimmingCharacters(in: .whitespacesAndNewlines)
            let program = current.isEmpty ? lastCompletedProgram : session.program
            if !program.isEmpty {
                previous.wrappedValue = program
                saved.wrappedValue = session.state.json
            }
            session.followUp(message)
        }
    }

    private func handlePhaseChange(
        from oldPhase: FlintSession.Phase,
        to newPhase: FlintSession.Phase
    ) {
        switch newPhase {
        case .idle:
            dimmedPreviousProgram = nil
            preservedStateJSON = nil
            lastCompletedProgram = ""
            lastCompletedRequest = ""
            hasMountedScreen = false
            isSplitInvalid = false
        case .done:
            dimmedPreviousProgram = nil
            if !session.program.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lastCompletedProgram = session.program
                lastCompletedRequest = session.request
            }
            if let savedJSON = preservedStateJSON {
                preservedStateJSON = nil
                if let merged = FlintStatePreserver.merge(previousJSON: savedJSON, into: session.state) {
                    session.state = merged
                }
            }
        case .failed:
            dimmedPreviousProgram = nil
            preservedStateJSON = nil
        case .thinking, .streaming:
            // Keep previous screen dimmed at 60% only for follow-ups (or retried follow-ups) on the same request;
            // brand-new requests transition cleanly to the calm skeleton placeholder.
            let wasShowingCompletedScreen: Bool
            switch oldPhase {
            case .done, .failed:
                wasShowingCompletedScreen = true
            default:
                wasShowingCompletedScreen = false
            }
            if wasShowingCompletedScreen,
               dimmedPreviousProgram == nil,
               !lastCompletedProgram.isEmpty,
               !session.request.isEmpty,
               session.request == lastCompletedRequest {
                dimmedPreviousProgram = lastCompletedProgram
                preservedStateJSON = session.state.json
            } else if session.request != lastCompletedRequest {
                dimmedPreviousProgram = nil
                preservedStateJSON = nil
            }
        }
    }

    private func queryErrorBanner(_ query: OpenUIQueryState) -> some View {
        HStack(spacing: FlintTheme.Spacing.sm) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(FlintTheme.warning)
            SwiftUI.Text("Couldn’t load live details.")
                .font(FlintTheme.Typography.caption)
                .foregroundStyle(FlintTheme.labelSecondary)
            Spacer(minLength: 4)
            Button(query.isRetrying ? "Retrying" : "Retry") {
                FlintHaptics.lightTap()
                query.retry()
            }
            .font(FlintTheme.Typography.caption.weight(.semibold))
            .foregroundStyle(FlintTheme.accentText)
            .frame(minWidth: FlintTheme.Spacing.minTouchTarget, minHeight: FlintTheme.Spacing.minTouchTarget)
            .contentShape(Rectangle())
            .buttonStyle(FlintPressButtonStyle(pressedScale: 0.94))
            .disabled(query.isLoading)
        }
        .padding(.leading, FlintTheme.Spacing.canvasInset)
        .padding(.trailing, FlintTheme.Spacing.xs)
        .background(FlintTheme.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func inlineFailureBanner(_ message: String) -> some View {
        HStack(spacing: FlintTheme.Spacing.sm) {
            SwiftUI.Text(message)
                .font(FlintTheme.Typography.caption)
                .foregroundStyle(FlintTheme.labelSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if canRetrySession {
                Button("Retry") {
                    FlintHaptics.lightTap()
                    retrySession()
                }
                .font(FlintTheme.Typography.caption.weight(.semibold))
                .foregroundStyle(FlintTheme.accentText)
                .frame(minWidth: FlintTheme.Spacing.minTouchTarget, minHeight: FlintTheme.Spacing.minTouchTarget)
                .contentShape(Rectangle())
                .buttonStyle(FlintPressButtonStyle(pressedScale: 0.94))
            }
        }
        .padding(.leading, FlintTheme.Spacing.canvasInset)
        .padding(.trailing, FlintTheme.Spacing.xs)
        .background(FlintTheme.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func retrySession() {
        session.retry()
    }

    private func plainFailureText(_ raw: String, isUpdateFailure: Bool) -> String {
        Self.resolveFailureCopy(raw, isUpdateFailure: isUpdateFailure)
    }

    nonisolated static func resolveFailureCopy(_ raw: String, isUpdateFailure: Bool) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let claimsUntouched = trimmed.localizedCaseInsensitiveContains("draft is untouched")
        if isUpdateFailure {
            if trimmed.isEmpty || claimsUntouched {
                return "Couldn’t update this plan."
            }
            if trimmed.localizedCaseInsensitiveContains("couldn’t update")
                || trimmed.localizedCaseInsensitiveContains("couldn't update") {
                return trimmed
            }
            return "Couldn’t update this plan. \(trimmed)"
        }
        return trimmed.isEmpty ? "Couldn’t reach Flint. Your draft is untouched." : trimmed
    }
}

// MARK: - Same-Named Binding Preservation Across Nudges / Follow-ups

public enum FlintStatePreserver {
    /// Merges matching same-named bindings from `previousJSON` into `current` state when types match
    /// and the previous value is non-empty, so chosen time and headcount survive follow-up refinements.
    public static func merge(previousJSON: String, into current: OpenUIState) -> OpenUIState? {
        guard let prevData = previousJSON.data(using: .utf8),
              let curData = current.json.data(using: .utf8),
              let prevDict = try? JSONSerialization.jsonObject(with: prevData) as? [String: Any],
              var curDict = try? JSONSerialization.jsonObject(with: curData) as? [String: Any]
        else { return nil }

        var changed = false
        for (key, curVal) in curDict {
            guard let prevVal = prevDict[key] else { continue }
            if isCompatibleNonEmpty(previous: prevVal, current: curVal) {
                curDict[key] = prevVal
                changed = true
            }
        }

        guard changed,
              let mergedData = try? JSONSerialization.data(withJSONObject: curDict, options: [.sortedKeys]),
              let mergedJSON = String(data: mergedData, encoding: .utf8),
              let restored = try? OpenUIState(json: mergedJSON)
        else { return nil }
        return restored
    }

    private static func isCompatibleNonEmpty(previous: Any, current: Any) -> Bool {
        if let prevStr = previous as? String, current is String {
            return !prevStr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if let prevNum = previous as? NSNumber, let curNum = current as? NSNumber {
            // Distinguish Bool from numeric NSNumber via CFGetTypeID
            let prevIsBool = CFGetTypeID(prevNum) == CFBooleanGetTypeID()
            let curIsBool = CFGetTypeID(curNum) == CFBooleanGetTypeID()
            return prevIsBool == curIsBool
        }
        if let prevArr = previous as? [Any], current is [Any] {
            return !prevArr.isEmpty
        }
        if let prevObj = previous as? [String: Any], current is [String: Any] {
            return !prevObj.isEmpty
        }
        return false
    }
}

// MARK: - Streaming Layout Inspection (Skeleton Slot Preservation)

enum FlintStreamingLayout {
    /// Returns true once the streamed program contains `Screen("..."` with a complete non-empty title literal.
    static func hasScreenHeader(in program: String) -> Bool {
        guard let screenRange = program.range(of: "Screen(") else { return false }
        let after = program[screenRange.upperBound...].drop { $0.isWhitespace }
        guard after.first == "\"" else { return false }
        var idx = after.index(after: after.startIndex)
        var escaped = false
        var hasContent = false
        while idx < after.endIndex {
            let ch = after[idx]
            if escaped {
                escaped = false
                hasContent = true
            } else if ch == "\\" {
                escaped = true
            } else if ch == "\"" {
                return hasContent
            } else {
                if !ch.isWhitespace { hasContent = true }
            }
            idx = after.index(after: idx)
        }
        return false
    }

    /// Infers how many body skeleton slots (excluding Reply) to preserve while `Screen` streams children.
    /// Defaults to 3 until the `Screen("...", [...])` child array closes.
    static func expectedBodySlotCount(in program: String) -> Int {
        guard let screenRange = program.range(of: "Screen(") else { return 3 }
        let after = program[screenRange.upperBound...]
        guard let openBracket = after.firstIndex(of: "[") else { return 3 }
        let insideStart = after.index(after: openBracket)
        var depth = 1
        var inString = false
        var escaped = false
        var topLevelCommas = 0
        var hasToken = false
        var idx = insideStart
        while idx < after.endIndex {
            let ch = after[idx]
            if inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == "\"" { inString = false }
            } else {
                switch ch {
                case "\"":
                    inString = true
                    hasToken = true
                case "[":
                    depth += 1
                    hasToken = true
                case "]":
                    depth -= 1
                    if depth == 0 {
                        let totalEntries = hasToken ? (topLevelCommas + 1) : 0
                        guard totalEntries > 0 else { return 3 }
                        // Every Screen ends with a Reply entry; reserve up to 3 body slots for the rest.
                        let bodyCount = max(1, totalEntries - 1)
                        return min(3, bodyCount)
                    }
                case "," where depth == 1:
                    topLevelCommas += 1
                default:
                    if !ch.isWhitespace { hasToken = true }
                }
            }
            idx = after.index(after: idx)
        }
        return 3
    }
}

// MARK: - Stable Bridge Holder

@MainActor
private final class BridgeHolder {
    private var cachedBridge: FlintCanvasBridge?
    private weak var currentSession: FlintSession?
    private var currentOnSend: ((FlintOutgoing) -> Void)?
    private var currentOpenURL: OpenURLAction?
    private var currentOnNudge: ((String) -> Void)?
    private var currentOnSplitValidityChange: ((Bool) -> Void)?
    private var currentOnScreenMounted: (() -> Void)?

    func bridge(
        session: FlintSession,
        onSend: @escaping (FlintOutgoing) -> Void,
        openURL: OpenURLAction,
        onNudge: @escaping (String) -> Void,
        onSplitValidityChange: @escaping (Bool) -> Void,
        onScreenMounted: @escaping () -> Void
    ) -> FlintCanvasBridge {
        currentSession = session
        currentOnSend = onSend
        currentOpenURL = openURL
        currentOnNudge = onNudge
        currentOnSplitValidityChange = onSplitValidityChange
        currentOnScreenMounted = onScreenMounted

        let bridge: FlintCanvasBridge
        if let cachedBridge {
            bridge = cachedBridge
        } else {
            let made = FlintCanvasBridge(
                onReplyChange: { [weak self] text in
                    guard let session = self?.currentSession else { return }
                    if session.replyText != text {
                        session.replyText = text
                    }
                },
                onSendRequest: { [weak self] text, title, subtitle in
                    guard let self, let session = self.currentSession else { return }
                    let card = FlintCard(
                        title: title,
                        subtitle: subtitle,
                        program: session.program,
                        stateJSON: session.state.json
                    )
                    self.currentOnSend?(FlintOutgoing(text: text, card: card))
                },
                onOpenExternalURL: { [weak self] url in
                    self?.currentOpenURL?(url)
                },
                onNudgeRequest: { [weak self] option in
                    self?.currentOnNudge?(option)
                },
                onSplitValidityChange: { [weak self] valid in
                    self?.currentOnSplitValidityChange?(valid)
                },
                onScreenMounted: { [weak self] in
                    self?.currentOnScreenMounted?()
                }
            )
            cachedBridge = made
            bridge = made
        }

        bridge.surface = session.context?.surface ?? .app
        bridge.contextPlace = session.context?.place
        return bridge
    }
}

// MARK: - Shared Skeleton Slots (Zero Shimmer, Exact Final Positions)

/// Shared static skeleton building blocks used by `FlintThinkingPlaceholder`, `Screen`, and `PlaceRail`
/// so every slot holds its exact position from initial thinking through mid-stream and query loading.
enum FlintSkeletonSlots {
    @ViewBuilder
    static func bar(width: CGFloat, height: CGFloat, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(FlintTheme.surfaceTertiary)
            .frame(width: width, height: height)
    }

    @ViewBuilder
    static func titleSlot() -> some View {
        bar(width: 146, height: 17, radius: 5)
            .frame(height: 22, alignment: .leading)
    }

    @ViewBuilder
    static func railSlot(cardWidth: CGFloat = 210, cardHeight: CGFloat = 102) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 10) {
                FlintSkeletonPlaceCard(width: cardWidth, height: cardHeight)
                FlintSkeletonPlaceCard(width: cardWidth, height: cardHeight)
                FlintSkeletonPlaceCard(width: cardWidth, height: cardHeight)
            }
            .padding(.vertical, 2)
        }
        .contentMargins(.horizontal, FlintTheme.Spacing.canvasInset, for: .scrollContent)
        .scrollIndicators(.hidden)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    static func chipsSlot() -> some View {
        VStack(alignment: .leading, spacing: 6) {
            bar(width: 42, height: 10, radius: 4)
            HStack(spacing: 6) {
                bar(width: 64, height: 34, radius: 17).frame(height: 44)
                bar(width: 68, height: 34, radius: 17).frame(height: 44)
                bar(width: 64, height: 34, radius: 17).frame(height: 44)
                bar(width: 64, height: 34, radius: 17).frame(height: 44)
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    static func stepperSlot() -> some View {
        HStack {
            bar(width: 68, height: 13, radius: 4)
            Spacer()
            bar(width: 88, height: 34, radius: 17)
        }
        .padding(.horizontal, FlintTheme.Spacing.md)
        .frame(height: FlintTheme.Spacing.minTouchTarget)
        .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous)
                .strokeBorder(FlintTheme.separator.opacity(0.32), lineWidth: 0.5)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    static func bodySlot(at index: Int) -> some View {
        switch index {
        case 0:
            railSlot()
        case 1:
            chipsSlot()
                .padding(.horizontal, FlintTheme.Spacing.canvasInset)
        default:
            stepperSlot()
                .padding(.horizontal, FlintTheme.Spacing.canvasInset)
        }
    }

    @ViewBuilder
    static func replyDockSlot(reserveSourceFooter: Bool = false) -> some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    bar(width: 34, height: 9, radius: 3)
                    bar(width: 214, height: 12, radius: 4)
                }
                Spacer()
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(FlintTheme.accent.opacity(0.22))
                    .frame(width: 78, height: 40)
            }
            .padding(.leading, 12)
            .padding(.trailing, 7)
            .padding(.vertical, 7)
            .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.dock, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: FlintTheme.Radius.dock, style: .continuous)
                    .strokeBorder(FlintTheme.separator.opacity(0.32), lineWidth: 0.5)
            }
            .padding(.horizontal, FlintTheme.Spacing.canvasInset)
            .padding(.top, 6)
            .padding(.bottom, reserveSourceFooter ? 4 : 8)
        }
        .background(FlintTheme.canvasBackground)
        .allowsHitTesting(false)
    }
}

/// Calm, static layout skeleton matching the exact final geometry of a Flint screen at 390×430:
/// title line, three card outlines, chip row, stepper row, and pinned Reply dock.
/// No shimmer, no spinners, no bouncing — content fills in place with zero layout jumps.
struct FlintThinkingPlaceholder: View {
    var bodySlotCount: Int = 3
    @Environment(\.flintReserveSourceFooter) private var reserveSourceFooter

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                FlintSkeletonSlots.titleSlot()
                    .padding(.horizontal, FlintTheme.Spacing.canvasInset)

                ForEach(0..<max(1, min(3, bodySlotCount)), id: \.self) { slot in
                    FlintSkeletonSlots.bodySlot(at: slot)
                }

                Spacer(minLength: 0)
            }
            .padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            FlintSkeletonSlots.replyDockSlot(reserveSourceFooter: reserveSourceFooter)
        }
    }
}

// MARK: - 2pt Flint Orange Strike Hairline (Hand-off + Retract)

/// One 2pt Flint-orange line along the canvas's top edge:
/// - When `strikeProgress` is provided (0...1), expands left-to-right to hand off from the keyboard's underline.
/// - While `active` (streaming/loading), stays crisp across the top edge.
/// - When finished, retracts smoothly to the trailing edge. No shimmer, no spinner.
struct FlintStrikeHairline: View {
    let active: Bool
    let strikeProgress: CGFloat?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var clampedExternal: CGFloat? {
        guard let strikeProgress else { return nil }
        return min(1, max(0, strikeProgress))
    }

    private var fillFraction: CGFloat {
        if let external = clampedExternal {
            if external < 1 { return external }
            return active ? 1 : 0
        }
        return active ? 1 : 0
    }

    private var isRetracting: Bool {
        fillFraction == 0
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: isRetracting ? .trailing : .leading) {
                Color.clear
                if active || (clampedExternal ?? 0) > 0 {
                    FlintTheme.accent.opacity(0.12)
                }
                Rectangle()
                    .fill(FlintTheme.accent)
                    .frame(width: geo.size.width * fillFraction)
            }
        }
        .frame(height: 2)
        .clipped()
        .animation(reduceMotion ? .easeOut(duration: 0.12) : .easeOut(duration: 0.24), value: fillFraction)
    }
}

// MARK: - Calm Failure View

struct FlintFailureView: View {
    let message: String
    let canRetry: Bool
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: FlintTheme.Spacing.md) {
            SwiftUI.Text(message)
                .font(FlintTheme.Typography.body)
                .foregroundStyle(FlintTheme.labelSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if canRetry {
                Button {
                    FlintHaptics.lightTap()
                    onRetry()
                } label: {
                    SwiftUI.Text("Retry")
                        .font(.body.weight(.bold))
                        .dynamicTypeSize(.large...)
                        .foregroundStyle(FlintTheme.onAccent)
                        .padding(.horizontal, 20)
                        .frame(minWidth: FlintTheme.Spacing.minTouchTarget, minHeight: FlintTheme.Spacing.minTouchTarget)
                        .background(FlintTheme.accent, in: Capsule())
                }
                .buttonStyle(FlintPressButtonStyle(pressedScale: 0.96))
            }
        }
        .padding(.horizontal, FlintTheme.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
