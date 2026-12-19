import OpenUI
import SwiftUI

/// Renders a live Flint OpenUI screen from `FlintSession`, syncing `Reply` state and handling Send,
/// follow-ups, external links, streaming placeholders, and failures.
public struct FlintCanvas: View {
    // MARK: - Tool Provider Hook
    // Engine lane hook: set `FlintCanvas.toolProviderFactory` (or install `FlintTools` here once landed in Monid/).
    @MainActor
    public static var toolProviderFactory: ((FlintSession) -> (any OpenUIToolProvider)?)? = nil

    @Bindable var session: FlintSession
    let onSend: (FlintOutgoing) -> Void

    @Environment(\.openURL) private var openURL
    @State private var bridgeHolder = BridgeHolder()
    @State private var shimmerPhase = false

    public init(session: FlintSession, onSend: @escaping (FlintOutgoing) -> Void) {
        self.session = session
        self.onSend = onSend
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
        let bridge = bridgeHolder.bridge(session: session, onSend: onSend, openURL: openURL)

        ZStack(alignment: .top) {
            FlintTheme.canvasBackground.ignoresSafeArea()

            if shouldShowPlaceholder {
                emptyOrWaitingView
            } else {
                liveProgramView(bridge: bridge)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var shouldShowPlaceholder: Bool {
        let trimmed = session.program.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        // While streaming, keep the calm thinking skeleton until a root Screen statement begins arriving
        // so there is never an empty flash when a model emits $state declarations before root.
        if session.isStreaming && !trimmed.contains("Screen(") {
            return true
        }
        return false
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
    private func liveProgramView(bridge: FlintCanvasBridge) -> some View {
        let provider = Self.toolProviderFactory?(session) ?? FlintTools.provider(for: session)

        OpenUIView(session.program, isStreaming: session.isStreaming, state: $session.state) { scope in
            VStack(spacing: 0) {
                if session.isStreaming || scope.query.isLoading {
                    FlintStreamingBar()
                }

                if !scope.query.errors.isEmpty {
                    queryErrorBanner(scope.query)
                }

                if case .failed(let message) = session.phase {
                    inlineFailureBanner(plainFailureText(message))
                }

                scope.content
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .openUILibrary(FlintLibrary.library)
        .openUITools(provider)
        .environment(\.flintBridge, bridge)
        .onOpenUIAction { event in
            switch event {
            case .continueConversation(let message, _, _):
                let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    session.followUp(trimmed)
                }
            case .openURL(let url, _):
                openURL(url)
            case .custom:
                break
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
            Button(query.isRetrying ? "Retrying…" : "Retry") {
                FlintHaptics.lightTap()
                query.retry()
            }
            .font(FlintTheme.Typography.caption.weight(.semibold))
            .foregroundStyle(FlintTheme.accent)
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
        return trimmed.isEmpty ? "Couldn't build this screen right now." : trimmed
    }
}

// MARK: - Stable Bridge Holder

@MainActor
private final class BridgeHolder {
    private var cachedBridge: FlintCanvasBridge?
    private weak var currentSession: FlintSession?
    private var currentOnSend: ((FlintOutgoing) -> Void)?
    private var currentOpenURL: OpenURLAction?

    func bridge(
        session: FlintSession,
        onSend: @escaping (FlintOutgoing) -> Void,
        openURL: OpenURLAction
    ) -> FlintCanvasBridge {
        currentSession = session
        currentOnSend = onSend
        currentOpenURL = openURL

        if let cachedBridge { return cachedBridge }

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
            }
        )
        cachedBridge = made
        return made
    }
}

// MARK: - Quiet Thinking Placeholder

/// Calm skeleton matching the exact geometry of a Flint Screen + pinned Reply dock so components
/// arrive in place without layout jumps or noisy spinners.
struct FlintThinkingPlaceholder: View {
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: FlintTheme.Spacing.md) {
                HStack(spacing: 8) {
                    SparkMark(insetToVisualBounds: true)
                        .fill(FlintTheme.accent)
                        .frame(width: 15, height: 13.5)
                        .opacity(pulse ? 1.0 : 0.45)

                    skeletonBar(width: 148, height: 16, radius: 6)
                }

                // Horizontal option rail skeleton
                HStack(spacing: 10) {
                    skeletonCard(width: 196, height: 92)
                    skeletonCard(width: 150, height: 92)
                }

                // Chip row skeleton
                HStack(spacing: 8) {
                    skeletonBar(width: 72, height: 34, radius: 17)
                    skeletonBar(width: 80, height: 34, radius: 17)
                    skeletonBar(width: 68, height: 34, radius: 17)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, FlintTheme.Spacing.canvasInset)
            .padding(.top, FlintTheme.Spacing.md)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            // Pinned Reply dock placeholder
            VStack(spacing: 0) {
                Divider()
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        skeletonBar(width: 36, height: 9, radius: 4)
                        skeletonBar(width: 210, height: 13, radius: 5)
                    }
                    Spacer()
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(FlintTheme.accent.opacity(0.28))
                        .frame(width: 72, height: 36)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.dock, style: .continuous))
                .padding(.horizontal, FlintTheme.Spacing.canvasInset)
                .padding(.top, 8)
                .padding(.bottom, 10)
            }
            .background(.regularMaterial)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.95).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }

    private func skeletonBar(width: CGFloat, height: CGFloat, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(FlintTheme.surfaceTertiary)
            .frame(width: width, height: height)
            .opacity(pulse ? 0.55 : 1.0)
    }

    private func skeletonCard(width: CGFloat, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            skeletonBar(width: width * 0.62, height: 13, radius: 5)
            skeletonBar(width: width * 0.44, height: 10, radius: 4)
            Spacer(minLength: 0)
            skeletonBar(width: width * 0.36, height: 10, radius: 4)
        }
        .padding(11)
        .frame(width: width, height: height, alignment: .topLeading)
        .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: FlintTheme.Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: FlintTheme.Radius.card, style: .continuous)
                .strokeBorder(FlintTheme.separator.opacity(0.3), lineWidth: 0.5)
        }
    }
}

// MARK: - Subtle Streaming Progress Hairline

struct FlintStreamingBar: View {
    @State private var offset: CGFloat = -0.35
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                FlintTheme.accent.opacity(0.14)
                RoundedRectangle(cornerRadius: 1)
                    .fill(FlintTheme.accent)
                    .frame(width: geo.size.width * 0.34)
                    .offset(x: reduceMotion ? geo.size.width * 0.33 : geo.size.width * offset)
            }
        }
        .frame(height: 2)
        .clipped()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.05).repeatForever(autoreverses: true)) {
                offset = 0.72
            }
        }
    }
}

// MARK: - Plain Failure View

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
                .buttonStyle(FlintPressButtonStyle())
            }
        }
        .padding(.horizontal, FlintTheme.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
