import FlintKit
import SwiftUI

/// Live animated preview for Onboarding Screen 1: a chat bubble ("dinner saturday?")
/// above a keyboard that transforms into a genuine `FlintCanvas` using `FlintEngine.replay()`.
struct LiveKeyboardDemoView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var session = FlintLaneAdapter.makeDemoSession()
    @State private var stage: DemoStage = .keyboard
    @State private var sparkPressed: Bool = false
    @State private var strikeProgress: CGFloat = 0
    @State private var sentReply: String?
    @State private var userInteracted: Bool = false

    private enum DemoStage: Equatable {
        case keyboard
        case canvas
        case sent
    }

    private let samplePrompt = "dinner saturday?"
    private let fallbackReply = "saturday 8:30 at toit, indiranagar. 4 of us so far, in? https://maps.google.com/?q=Toit+Indiranagar"

    var body: some View {
        VStack(spacing: 0) {
            // Compact chat area
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text("Riya")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(stageCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                // Incoming friend bubble
                Text(samplePrompt)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        UnevenRoundedRectangle(
                            topLeadingRadius: 5,
                            bottomLeadingRadius: 14,
                            bottomTrailingRadius: 14,
                            topTrailingRadius: 14,
                            style: .continuous
                        )
                        .fill(Color(.secondarySystemGroupedBackground))
                    )
                    .overlay(
                        UnevenRoundedRectangle(
                            topLeadingRadius: 5,
                            bottomLeadingRadius: 14,
                            bottomTrailingRadius: 14,
                            topTrailingRadius: 14,
                            style: .continuous
                        )
                        .strokeBorder(Color(.separator).opacity(0.35), lineWidth: 0.75)
                    )

                // Outgoing reply bubble once chosen (lighter ink fill + Maps link chip)
                if let reply = sentReply {
                    HStack {
                        Spacer(minLength: 24)
                        ChatBubbleBody(text: reply, isOutgoing: true, lineLimit: 3)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                UnevenRoundedRectangle(
                                    topLeadingRadius: 14,
                                    bottomLeadingRadius: 14,
                                    bottomTrailingRadius: 5,
                                    topTrailingRadius: 14,
                                    style: .continuous
                                )
                                .fill(AppTheme.outgoingBubbleFill)
                            )
                            .overlay(
                                UnevenRoundedRectangle(
                                    topLeadingRadius: 14,
                                    bottomLeadingRadius: 14,
                                    bottomTrailingRadius: 5,
                                    topTrailingRadius: 14,
                                    style: .continuous
                                )
                                .strokeBorder(AppTheme.outgoingBubbleStroke, lineWidth: 0.75)
                            )
                    }
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.systemGroupedBackground))

            Divider()

            // Keyboard surface that transforms into the live FlintCanvas
            VStack(spacing: 0) {
                sparkBar

                if stage == .canvas {
                    FlintCanvas(session: session) { outgoing in
                        userInteracted = true
                        deliverReply(outgoing.text)
                    }
                    .frame(height: 364)
                    .clipped()
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                } else {
                    miniKeyGrid
                        .padding(.horizontal, 8)
                        .padding(.top, 8)
                        .padding(.bottom, 10)
                        .transition(.opacity)
                }
            }
            .background(Color(.secondarySystemGroupedBackground))
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 0.75)
        )
        .onChange(of: session.phase) { _, newPhase in
            if case .failed = newPhase {
                FlintLaneAdapter.openFixture(FlintFixtures.dinnerIndiranagar, in: session)
            }
        }
        .task {
            startDemoSession()
            await runAnimationLoop()
        }
    }

    private var stageCaption: String {
        switch stage {
        case .keyboard: "Tap spark to preview"
        case .canvas: "Live OpenUI screen"
        case .sent: "Reply ready to send"
        }
    }

    private var sparkBar: some View {
        HStack(spacing: 8) {
            Text("\"\(samplePrompt)\"")
                .font(.caption)
                .foregroundStyle(strikeProgress > 0 ? Color(.tertiaryLabel) : .secondary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 0)

            Button {
                userInteracted = true
                toggleStageManually()
            } label: {
                HStack(spacing: 5) {
                    AppSparkMark(size: 13, color: stage == .canvas ? .white : AppTheme.accent)
                    Text(stage == .canvas ? "Keys" : "Flint")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(stage == .canvas ? .white : .primary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(stage == .canvas ? AppTheme.accent : Color(.tertiarySystemGroupedBackground))
                )
                .scaleEffect(sparkPressed ? 0.94 : 1.0)
            }
            .buttonStyle(FlintPressButtonStyle(pressedScale: 0.94))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(.secondarySystemGroupedBackground))
        .overlay(alignment: .bottomLeading) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color(.separator).opacity(0.45))
                        .frame(height: 0.5)
                    if strikeProgress > 0 {
                        Rectangle()
                            .fill(AppTheme.accent)
                            .frame(width: geo.size.width * strikeProgress, height: 2)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .frame(height: 2)
        }
    }

    private var miniKeyGrid: some View {
        let rows: [[String]] = [
            ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"],
            ["A", "S", "D", "F", "G", "H", "J", "K", "L"],
            ["Z", "X", "C", "V", "B", "N", "M"],
        ]
        return VStack(spacing: 6) {
            ForEach(rows.indices, id: \.self) { rowIndex in
                HStack(spacing: 4) {
                    ForEach(rows[rowIndex], id: \.self) { key in
                        Text(key)
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color(.tertiarySystemGroupedBackground))
                            )
                    }
                }
                .padding(.horizontal, rowIndex == 1 ? 12 : (rowIndex == 2 ? 32 : 0))
            }

            HStack(spacing: 6) {
                Text("123")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color(.tertiarySystemGroupedBackground))
                    )
                Text("space")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color(.tertiarySystemGroupedBackground))
                    )
                Text("return")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 56, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color(.tertiarySystemGroupedBackground))
                    )
            }
        }
        .accessibilityHidden(true)
    }

    private func startDemoSession() {
        session.ask(
            DemoScenario.dinner.friendMessage,
            context: FlintContext(
                surface: .keyboard,
                draft: "",
                quoted: DemoScenario.dinner.friendMessage,
                hostApp: "Flint",
                place: FlintSettings.placeLabel.isEmpty ? "Indiranagar, Bengaluru" : FlintSettings.placeLabel
            )
        )
    }

    private func ensureProgramReady() {
        if session.program.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !session.isStreaming {
            FlintLaneAdapter.openFixture(FlintFixtures.dinnerIndiranagar, in: session)
        }
    }

    private func toggleStageManually() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if stage != .canvas {
            ensureProgramReady()
        }
        withAnimation(AppTheme.spring) {
            if stage == .canvas {
                stage = .keyboard
                strikeProgress = 0
            } else {
                sentReply = nil
                stage = .canvas
                strikeProgress = 0
            }
        }
    }

    private func deliverReply(_ text: String) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(AppTheme.spring) {
            sentReply = text
            stage = .sent
            strikeProgress = 0
        }
    }

    private func runAnimationLoop() async {
        while !Task.isCancelled && !userInteracted {
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled && !userInteracted else { break }

            ensureProgramReady()
            withAnimation(AppTheme.quickSpring) { sparkPressed = true }
            withAnimation(.easeOut(duration: 0.25)) { strikeProgress = 1 }
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled && !userInteracted else { break }

            withAnimation(AppTheme.spring) {
                sparkPressed = false
                sentReply = nil
                stage = .canvas
            }
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.easeOut(duration: 0.18)) { strikeProgress = 0 }

            try? await Task.sleep(for: .seconds(4.2))
            guard !Task.isCancelled && !userInteracted else { break }

            withAnimation(AppTheme.spring) {
                let liveReply = session.replyText.trimmingCharacters(in: .whitespacesAndNewlines)
                sentReply = liveReply.isEmpty ? fallbackReply : liveReply
                stage = .sent
            }

            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled && !userInteracted else { break }

            withAnimation(AppTheme.spring) {
                sentReply = nil
                stage = .keyboard
            }
        }
    }
}
