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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var bridgeHolder = BridgeHolder()
    @State private var isQueryLoading = false
    @State private var wasWorking = false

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
        if session.isStreaming && !trimmed.contains("Screen(") {
            return false
        }
        return true
    }

    private var isRefiningInPlace: Bool {
        dimmedPreviousProgram != nil && session.isStreaming && !hasRenderableLiveProgram
    }

    private var isWorking: Bool {
        session.isStreaming || isQueryLoading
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
            onNudge: { option in
                beginNudgeRefinement(option)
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
                    liveProgramView(program: previous, isStreaming: false, bridge: bridge)
                        .opacity(0.60)
                        .allowsHitTesting(false)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isRefiningInPlace)
                } else if !hasRenderableLiveProgram {
                    emptyOrWaitingView
                } else {
                    liveProgramView(program: session.program, isStreaming: session.isStreaming, bridge: bridge)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(FlintTheme.canvasBackground)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: session.phase) { oldPhase, newPhase in
            handlePhaseChange(from: oldPhase, to: newPhase, bridge: bridge)
        }
        .onChange(of: session.program) { _, newProgram in
            if !session.isStreaming, !newProgram.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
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

    @ViewBuilder
    private var emptyOrWaitingView: some View {
        switch session.phase {
        case .thinking, .streaming:
            FlintThinkingPlaceholder()
                .transition(.opacity)
        case .failed(let message):
            FlintFailureView(
                message: plainFailureText(message),
                canRetry: !session.request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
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
        bridge: FlintCanvasBridge
    ) -> some View {
        let provider = Self.toolProviderFactory?(session) ?? FlintTools.provider(for: session)

        OpenUIView(program, isStreaming: isStreaming, state: $session.state) { scope in
            VStack(spacing: 0) {
                if !scope.query.errors.isEmpty {
                    queryErrorBanner(scope.query)
                }

                if case .failed(let message) = session.phase {
                    inlineFailureBanner(plainFailureText(message))
                }

                scope.content
                    .environment(\.flintQueryLoading, scope.query.isLoading)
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

    private func beginNudgeRefinement(_ message: String) {
        let current = session.program.trimmingCharacters(in: .whitespacesAndNewlines)
        if !current.isEmpty {
            dimmedPreviousProgram = session.program
            preservedStateJSON = session.state.json
        } else if !lastCompletedProgram.isEmpty {
            dimmedPreviousProgram = lastCompletedProgram
            preservedStateJSON = session.state.json
        }
        session.followUp(message)
    }

    private func handlePhaseChange(
        from oldPhase: FlintSession.Phase,
        to newPhase: FlintSession.Phase,
        bridge: FlintCanvasBridge
    ) {
        switch newPhase {
        case .idle:
            dimmedPreviousProgram = nil
            preservedStateJSON = nil
            lastCompletedProgram = ""
            lastCompletedRequest = ""
            bridge.resetLastSyncedReply()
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
            // Keep previous screen dimmed at 60% only for follow-ups on the same request;
            // brand-new requests transition cleanly to the calm skeleton placeholder.
            if oldPhase == .done,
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
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(FlintTheme.warning)
            SwiftUI.Text("Couldn't load live details.")
                .font(FlintTheme.Typography.caption)
                .foregroundStyle(FlintTheme.labelSecondary)
            Spacer(minLength: 4)
            Button(query.isRetrying ? "Retrying" : "Retry") {
                FlintHaptics.lightTap()
                query.retry()
            }
            .font(FlintTheme.Typography.caption.weight(.semibold))
            .foregroundStyle(FlintTheme.accent)
            .buttonStyle(FlintPressButtonStyle(pressedScale: 0.94))
            .disabled(query.isLoading)
        }
        .padding(.horizontal, FlintTheme.Spacing.canvasInset)
        .padding(.vertical, 8)
        .background(FlintTheme.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func inlineFailureBanner(_ message: String) -> some View {
        HStack(spacing: FlintTheme.Spacing.sm) {
            SwiftUI.Text(message)
                .font(FlintTheme.Typography.caption)
                .foregroundStyle(FlintTheme.labelSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            if !session.request.isEmpty {
                Button("Retry") {
                    FlintHaptics.lightTap()
                    retrySession()
                }
                .font(FlintTheme.Typography.caption.weight(.semibold))
                .foregroundStyle(FlintTheme.accent)
                .buttonStyle(FlintPressButtonStyle(pressedScale: 0.94))
            }
        }
        .padding(.horizontal, FlintTheme.Spacing.canvasInset)
        .padding(.vertical, 8)
        .background(FlintTheme.surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func retrySession() {
        let req = session.request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !req.isEmpty else { return }
        session.ask(req, context: session.context ?? FlintContext(surface: .app))
    }

    private func plainFailureText(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Couldn't reach Flint. Your draft is untouched." : trimmed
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

// MARK: - Stable Bridge Holder

@MainActor
private final class BridgeHolder {
    private var cachedBridge: FlintCanvasBridge?
    private weak var currentSession: FlintSession?
    private var currentOnSend: ((FlintOutgoing) -> Void)?
    private var currentOpenURL: OpenURLAction?
    private var currentOnNudge: ((String) -> Void)?

    func bridge(
        session: FlintSession,
        onSend: @escaping (FlintOutgoing) -> Void,
        openURL: OpenURLAction,
        onNudge: @escaping (String) -> Void
    ) -> FlintCanvasBridge {
        currentSession = session
        currentOnSend = onSend
        currentOpenURL = openURL
        currentOnNudge = onNudge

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

// MARK: - Skeleton-First Thinking Placeholder (Zero Shimmer, Exact Final Positions)

/// Calm, static layout skeleton matching the exact final geometry of a Flint screen at 390×430:
/// title line, three card outlines, chip row, stepper row, and pinned Reply dock.
/// No shimmer, no spinners, no bouncing — content fills in place with zero layout jumps.
struct FlintThinkingPlaceholder: View {
    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                // Title outline
                skeletonBar(width: 146, height: 17, radius: 5)
                    .padding(.horizontal, FlintTheme.Spacing.canvasInset)

                // Three place card outlines at final horizontal rail positions
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 10) {
                        FlintSkeletonPlaceCard(width: 196, height: 102)
                        FlintSkeletonPlaceCard(width: 196, height: 102)
                        FlintSkeletonPlaceCard(width: 196, height: 102)
                    }
                    .padding(.vertical, 2)
                }
                .contentMargins(.horizontal, FlintTheme.Spacing.canvasInset, for: .scrollContent)
                .scrollIndicators(.hidden)
                .allowsHitTesting(false)

                // Chip row outline
                VStack(alignment: .leading, spacing: 6) {
                    skeletonBar(width: 42, height: 10, radius: 4)
                    HStack(spacing: 6) {
                        skeletonBar(width: 64, height: 34, radius: 17)
                        skeletonBar(width: 68, height: 34, radius: 17)
                        skeletonBar(width: 64, height: 34, radius: 17)
                        skeletonBar(width: 64, height: 34, radius: 17)
                    }
                }
                .padding(.horizontal, FlintTheme.Spacing.canvasInset)

                // Stepper bar outline
                HStack {
                    skeletonBar(width: 68, height: 13, radius: 4)
                    Spacer()
                    skeletonBar(width: 78, height: 30, radius: 15)
                }
                .padding(.horizontal, FlintTheme.Spacing.md)
                .frame(height: FlintTheme.Spacing.minTouchTarget)
                .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: FlintTheme.Radius.control, style: .continuous)
                        .strokeBorder(FlintTheme.separator.opacity(0.32), lineWidth: 0.5)
                }
                .padding(.horizontal, FlintTheme.Spacing.canvasInset)

                Spacer(minLength: 0)
            }
            .padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            // Pinned Reply dock outline at exact bottom geometry
            VStack(spacing: 0) {
                Divider()
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        skeletonBar(width: 34, height: 9, radius: 3)
                        skeletonBar(width: 214, height: 12, radius: 4)
                    }
                    Spacer()
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(FlintTheme.accent.opacity(0.22))
                        .frame(width: 74, height: 36)
                }
                .padding(.leading, 12)
                .padding(.trailing, 7)
                .padding(.vertical, 9)
                .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.dock, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: FlintTheme.Radius.dock, style: .continuous)
                        .strokeBorder(FlintTheme.separator.opacity(0.32), lineWidth: 0.5)
                }
                .padding(.horizontal, FlintTheme.Spacing.canvasInset)
                .padding(.top, 6)
                .padding(.bottom, 8)
            }
            .background(.regularMaterial)
        }
    }

    private func skeletonBar(width: CGFloat, height: CGFloat, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(FlintTheme.surfaceTertiary)
            .frame(width: width, height: height)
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
                        .font(FlintTheme.Typography.bodyMedium)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 38)
                        .background(FlintTheme.accent, in: Capsule())
                }
                .buttonStyle(FlintPressButtonStyle(pressedScale: 0.96))
            }
        }
        .padding(.horizontal, FlintTheme.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
