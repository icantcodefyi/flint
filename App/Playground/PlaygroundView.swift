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
        var base: [ChatMessage] = []
        switch selectedScenario {
        case .dinner:
            base.append(ChatMessage(
                sender: "You",
                text: "Free this weekend if you want to catch up",
                time: "7:11 PM",
                isOutgoing: true
            ))
        case .goaSplit:
            base.append(ChatMessage(
                sender: "You",
                text: "Just uploaded the receipts from the trip",
                time: "8:59 PM",
                isOutgoing: true
            ))
        case .movie:
            base.append(ChatMessage(
                sender: "You",
                text: "Done with work around 7:30 today",
                time: "6:35 PM",
                isOutgoing: true
            ))
        case .airport:
            base.append(ChatMessage(
                sender: "You",
                text: "Send your landing time once you board",
                time: "5:41 PM",
                isOutgoing: true
            ))
        }
        let prompt = ChatMessage(
            sender: selectedScenario.contactName,
            text: selectedScenario.friendMessage,
            time: selectedScenario.timestamp,
            isOutgoing: false
        )
        return base + [prompt] + (repliesByScenario[selectedScenario] ?? [])
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 0) {
                scenarioPickerStrip

                if !status.isFullyReady {
                    setupNoticeRow
                }

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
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
                ToolbarItem(placement: .topBarLeading) {
                    Brand.Lockup(fontSize: 18)
                }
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
                    FlintLaneAdapter.openFixture(selectedScenario.fixture, in: playgroundSession)
                }
            }
        }
    }

    // MARK: - Top Strips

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
                            .foregroundStyle(isSelected ? Color(.systemBackground) : .primary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(
                                Capsule()
                                    .fill(isSelected ? Color(.label) : Color(.secondarySystemGroupedBackground))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        isSelected ? .clear : Color(.separator).opacity(0.35),
                                        lineWidth: 0.75
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(Color(.systemGroupedBackground))
        .overlay(alignment: .bottom) {
            Divider().opacity(0.5)
        }
    }

    private var setupNoticeRow: some View {
        Button {
            onOpenSetup()
        } label: {
            HStack(spacing: 10) {
                AppSparkMark(size: 13)
                Text(status.isKeyboardEnabled ? "Allow Full Access for Flint keyboard" : "Enable Flint keyboard in Settings")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer()
                Text("Set up")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(AppTheme.accent)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 42)
            .background(Color(.secondarySystemGroupedBackground))
            .overlay(alignment: .bottom) {
                Divider().opacity(0.5)
            }
        }
        .buttonStyle(.plain)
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
                Text("Playground thread · tap below to try the Flint keyboard")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.bottom, 4)
    }

    // MARK: - Chat Bubbles (Our Own Style — Not an iMessage Copy)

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
                    Text(message.text)
                        .font(.body)
                        .foregroundStyle(message.isOutgoing ? Color(.systemBackground) : .primary)
                        .fixedSize(horizontal: false, vertical: true)

                    if !message.isOutgoing {
                        HStack(spacing: 12) {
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
                            }
                            .buttonStyle(.plain)

                            Button {
                                openInlineCanvas(for: message.text)
                            } label: {
                                HStack(spacing: 4) {
                                    AppSparkMark(size: 11)
                                    Text("Open Flint")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppTheme.accent)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(bubbleShape(isOutgoing: message.isOutgoing).fill(
                    message.isOutgoing ? Color(.label) : Color(.secondarySystemGroupedBackground)
                ))
                .overlay(
                    bubbleShape(isOutgoing: message.isOutgoing).strokeBorder(
                        message.isOutgoing ? .clear : Color(.separator).opacity(0.35),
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
                .buttonStyle(.plain)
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
                AppSparkMark(size: 16, color: isCanvasOpen ? .white : AppTheme.accent)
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
            .buttonStyle(.plain)
            .accessibilityLabel(isCanvasOpen ? "Close Flint" : "Open Flint screen")

            TextField("Message \(selectedScenario.contactName)...", text: $draft, axis: .vertical)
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
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(canSend ? .white : Color(.tertiaryLabel))
                    .frame(width: 38, height: 38)
                    .background(
                        Circle().fill(canSend ? AppTheme.accent : Color(.tertiarySystemGroupedBackground))
                    )
            }
            .buttonStyle(.plain)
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
