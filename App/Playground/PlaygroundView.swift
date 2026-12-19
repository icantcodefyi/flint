import FlintKit
import SwiftUI
import UIKit

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let sender: String
    let text: String
    let time: String
    let isOutgoing: Bool
}

struct PlaygroundView: View {
    @Bindable var status: KeyboardSetupStatus
    var onOpenSetup: () -> Void
    var startWithSettings: Bool = false
    var startWithGallery: Bool = false

    @State private var selectedScenario: DemoScenario = .dinner
    @State private var repliesByScenario: [DemoScenario: [ChatMessage]] = [:]
    @State private var draft: String = ""
    @State private var copiedMessageID: UUID?
    @State private var isCanvasOpen: Bool = false
    @State private var playgroundSession = FlintLaneAdapter.makePlaygroundSession()
    @State private var navigationPath = NavigationPath()
    @FocusState private var isComposerFocused: Bool

    enum Route: Hashable {
        case settings
        case gallery
    }

    private var activeMessages: [ChatMessage] {
        let preceding = ChatMessage(
            sender: "You",
            text: selectedScenario.precedingOutgoingMessage,
            time: selectedScenario.precedingTimestamp,
            isOutgoing: true
        )
        let prompt = ChatMessage(
            sender: selectedScenario.contactName,
            text: selectedScenario.friendMessage,
            time: selectedScenario.timestamp,
            isOutgoing: false
        )
        return [preceding, prompt] + (repliesByScenario[selectedScenario] ?? [])
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 0) {
                scenarioPickerStrip

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            if !status.isFullyReady {
                                setupInsetRow
                            }

                            threadHeader

                            ForEach(activeMessages) { message in
                                messageRow(message)
                                    .id(message.id)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        .padding(.bottom, 20)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: activeMessages.count) { _, _ in
                        if let lastID = activeMessages.last?.id {
                            withAnimation(AppTheme.spring) {
                                proxy.scrollTo(lastID, anchor: .bottom)
                            }
                        }
                    }
                }
            }
            .background(Color(.systemGroupedBackground))
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    if isCanvasOpen {
                        inlineCanvasPanel
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    composerBar
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                leadingBrandToolbarItem
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        navigationPath.append(Route.gallery)
                    } label: {
                        Image(systemName: "square.grid.2x2")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                    }
                    .tint(.primary)
                    .accessibilityLabel("Component Gallery")

                    Button {
                        navigationPath.append(Route.settings)
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                    }
                    .tint(.primary)
                    .accessibilityLabel("Settings")
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .settings:
                    SettingsView(status: status, onOpenSetup: onOpenSetup)
                case .gallery:
                    AppGalleryEntryView()
                }
            }
            .onAppear {
                status.refresh()
                if navigationPath.isEmpty {
                    if startWithSettings {
                        navigationPath.append(Route.settings)
                    } else if startWithGallery {
                        navigationPath.append(Route.gallery)
                    }
                }
            }
            .onChange(of: selectedScenario) { _, _ in
                withAnimation(AppTheme.quickSpring) {
                    isCanvasOpen = false
                }
                playgroundSession.reset()
            }
            .onChange(of: playgroundSession.phase) { _, newPhase in
                if case .failed = newPhase,
                   FlintSettings.replayMode || FlintSettings.anthropicKey.isEmpty {
                    playgroundSession.open(FlintLaneAdapter.fallbackCard(for: selectedScenario))
                }
            }
        }
    }

    // MARK: - Top Strips

    @ToolbarContentBuilder
    private var leadingBrandToolbarItem: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarLeading) {
                Brand.Lockup(fontSize: 18)
                    .fixedSize()
                    .accessibilityAddTraits(.isHeader)
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarLeading) {
                Brand.Lockup(fontSize: 18)
                    .fixedSize()
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }

    private var scenarioPickerStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(DemoScenario.allCases) { scenario in
                    let isSelected = scenario == selectedScenario
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(AppTheme.quickSpring) {
                            selectedScenario = scenario
                        }
                    } label: {
                        Text(scenario.shortTitle)
                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? AppTheme.selectedChipText : .primary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(
                                Capsule()
                                    .fill(isSelected ? AppTheme.selectedChipFill : Color(.secondarySystemGroupedBackground))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        isSelected ? AppTheme.selectedChipStroke : Color(.separator).opacity(0.35),
                                        lineWidth: 0.75
                                    )
                            )
                    }
                    .buttonStyle(FlintPressButtonStyle())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(Color(.systemGroupedBackground))
        .overlay(alignment: .bottom) {
            Divider().opacity(0.45)
        }
    }

    /// One clean inset setup row (replaces the old edge-to-edge stacked banner).
    private var setupInsetRow: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onOpenSetup()
        } label: {
            HStack(spacing: 10) {
                AppSparkMark(size: 14)
                Text(status.isKeyboardEnabled ? "Allow Full Access in Settings" : "Turn on Flint keyboard")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text("Set up")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(AppTheme.accent)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color(.separator).opacity(0.35), lineWidth: 0.75)
            )
        }
        .buttonStyle(FlintPressButtonStyle())
    }

    private var threadHeader: some View {
        HStack(spacing: 10) {
            Text(selectedScenario.contactInitials)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 32, height: 32)
                .background(Color(.secondarySystemGroupedBackground), in: Circle())
                .overlay(Circle().strokeBorder(Color(.separator).opacity(0.35), lineWidth: 0.75))

            VStack(alignment: .leading, spacing: 1) {
                Text(selectedScenario.contactName)
                    .font(.subheadline.weight(.semibold))
                Text(selectedScenario.isInstantStarter
                     ? "Instant starter · works offline"
                     : "Playground thread · tap below to try Flint")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.bottom, 2)
    }

    // MARK: - Chat Bubbles (Warm Stone on Light, Elevated Stone on Dark, Link Chips)

    private func messageRow(_ message: ChatMessage) -> some View {
        VStack(alignment: message.isOutgoing ? .trailing : .leading, spacing: 5) {
            HStack(spacing: 6) {
                if message.isOutgoing { Spacer() }
                Text(message.isOutgoing ? "You · \(message.time)" : message.time)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !message.isOutgoing { Spacer() }
            }
            .padding(.horizontal, 4)

            HStack {
                if message.isOutgoing { Spacer(minLength: 48) }

                VStack(alignment: .leading, spacing: 8) {
                    ChatBubbleBody(text: message.text, isOutgoing: message.isOutgoing)

                    if !message.isOutgoing {
                        HStack(spacing: 14) {
                            Button {
                                UIPasteboard.general.string = message.text
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(AppTheme.quickSpring) {
                                    copiedMessageID = message.id
                                }
                            } label: {
                                Text(copiedMessageID == message.id ? "Copied" : "Copy for keyboard")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.vertical, 4)
                            }
                            .buttonStyle(FlintPressButtonStyle())

                            Button {
                                openInlineCanvas(for: message.text)
                            } label: {
                                HStack(spacing: 4) {
                                    AppSparkMark(size: 11)
                                    Text(selectedScenario.isInstantStarter ? "Open starter" : "Open Flint")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppTheme.accent)
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(FlintPressButtonStyle())
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(
                    bubbleShape(isOutgoing: message.isOutgoing)
                        .fill(message.isOutgoing ? AppTheme.outgoingBubbleFill : Color(.secondarySystemGroupedBackground))
                )
                .overlay(
                    bubbleShape(isOutgoing: message.isOutgoing)
                        .strokeBorder(
                            message.isOutgoing ? AppTheme.outgoingBubbleStroke : Color(.separator).opacity(0.35),
                            lineWidth: 0.75
                        )
                )

                if !message.isOutgoing { Spacer(minLength: 36) }
            }
        }
    }

    private func bubbleShape(isOutgoing: Bool) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: isOutgoing ? 18 : 6,
            bottomLeadingRadius: 18,
            bottomTrailingRadius: isOutgoing ? 6 : 18,
            topTrailingRadius: 18,
            style: .continuous
        )
    }

    // MARK: - Inline Flint Canvas Panel

    private var inlineCanvasPanel: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                AppSparkMark(size: 14)
                Text("Flint")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Button {
                    withAnimation(AppTheme.spring) {
                        isCanvasOpen = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Color(.tertiarySystemGroupedBackground), in: Circle())
                }
                .buttonStyle(FlintPressButtonStyle())
                .accessibilityLabel("Close Flint screen")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemGroupedBackground))
            .overlay(alignment: .bottom) {
                Divider().opacity(0.5)
            }

            FlintCanvas(session: playgroundSession) { outgoing in
                sendOutgoingText(outgoing.text)
            }
            .frame(height: 360)
            .clipped()
        }
        .overlay(alignment: .top) {
            Divider().opacity(0.6)
        }
    }

    // MARK: - Composer Bar

    private var composerBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            Button {
                if isCanvasOpen {
                    withAnimation(AppTheme.spring) { isCanvasOpen = false }
                } else {
                    openInlineCanvas(for: selectedScenario.friendMessage)
                }
            } label: {
                AppSparkMark(size: 17, color: isCanvasOpen ? FlintTheme.onAccent : AppTheme.accent)
                    .frame(width: 38, height: 38)
                    .background(
                        Circle().fill(isCanvasOpen ? AppTheme.accent : Color(.secondarySystemGroupedBackground))
                    )
                    .overlay(
                        Circle().strokeBorder(
                            isCanvasOpen ? .clear : Color(.separator).opacity(0.4),
                            lineWidth: 0.75
                        )
                    )
            }
            .buttonStyle(FlintPressButtonStyle(pressedScale: 0.94))
            .accessibilityLabel(isCanvasOpen ? "Close Flint" : "Open Flint screen")

            TextField("Message \(selectedScenario.contactName)", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .focused($isComposerFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 0.75)
                )

            let canSend = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            Button {
                sendOutgoingText(draft)
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(canSend ? FlintTheme.onAccent : Color(.tertiaryLabel))
                    .frame(width: 38, height: 38)
                    .background(
                        Circle().fill(canSend ? AppTheme.accent : Color(.tertiarySystemGroupedBackground))
                    )
            }
            .buttonStyle(FlintPressButtonStyle(pressedScale: 0.94))
            .disabled(!canSend)
            .accessibilityLabel("Send message")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
        .overlay(alignment: .top) {
            Divider().opacity(0.5)
        }
    }

    // MARK: - Actions

    private func openInlineCanvas(for quotedText: String) {
        isComposerFocused = false
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        playgroundSession = FlintLaneAdapter.makePlaygroundSession()

        if selectedScenario.isInstantStarter && draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            FlintLaneAdapter.openStarter(.late, in: playgroundSession)
        } else {
            let requestText = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? quotedText
                : draft.trimmingCharacters(in: .whitespacesAndNewlines)
            playgroundSession.ask(
                requestText,
                context: FlintContext(
                    surface: .app,
                    draft: draft,
                    quoted: quotedText,
                    hostApp: "Flint",
                    place: FlintSettings.placeLabel.isEmpty ? nil : FlintSettings.placeLabel
                )
            )
        }
        withAnimation(AppTheme.spring) {
            isCanvasOpen = true
        }
    }

    private func sendOutgoingText(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        let message = ChatMessage(
            sender: "You",
            text: trimmed,
            time: formatter.string(from: Date()),
            isOutgoing: true
        )
        withAnimation(AppTheme.spring) {
            repliesByScenario[selectedScenario, default: []].append(message)
            draft = ""
            isCanvasOpen = false
        }
    }
}
