import FlintKit
import SwiftUI

/// Live animated preview for Onboarding Screen 1 ("See it"):
/// Designed at 353 × 520 pt (chat 112, bar 44, canvas/keys 364) and scaled uniformly by its parent.
/// Replays the genuine `FlintCanvas` dinner stream on a 9.0 s loop.
struct LiveKeyboardDemoView: View {
    static let designSize = CGSize(width: 353, height: 520)
    static let chatHeight: CGFloat = 112
    static let barHeight: CGFloat = 44
    static let canvasHeight: CGFloat = 364

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var session = FlintLaneAdapter.makeDemoSession()
    @State private var stage: DemoStage = .keyboard
    @State private var fieldText: String = ""
    @State private var isShowingReplyInField: Bool = false
    @State private var sparkPressed: Bool = false
    @State private var strikeProgress: CGFloat = 0
    @State private var sentReply: String?

    @State private var sparkTapTrigger: Int = 0
    @State private var cardTapTrigger: Int = 0
    @State private var sendTapTrigger: Int = 0

    @State private var isPausedByUser = false
    @State private var loopGeneration: Int = 0

    private enum DemoStage: Equatable {
        case keyboard
        case canvas
    }

    private let samplePrompt = "dinner saturday?"
    static let fallbackReply = "Saturday 8:30 at Toit, Indiranagar. 4 of us so far, in?"

    var body: some View {
        VStack(spacing: 0) {
            chatArea
                .frame(height: Self.chatHeight)

            Divider()

            VStack(spacing: 0) {
                sparkBar
                    .frame(height: Self.barHeight)

                ZStack {
                    if stage == .canvas {
                        FlintCanvas(session: session) { outgoing in
                            pauseLoopTemporarily()
                            deliverReplyManually(outgoing.text)
                        }
                        .frame(width: Self.designSize.width, height: Self.canvasHeight)
                        .clipped()
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .opacity.combined(with: .scale(scale: 0.98, anchor: .top))
                        )
                    } else {
                        miniKeyGrid
                            .frame(width: Self.designSize.width, height: Self.canvasHeight)
                            .transition(.opacity)
                    }

                    // Cosmetic tap dot on the first place card: centred horizontally, 30% down the canvas.
                    TapDotView(trigger: cardTapTrigger)
                        .position(x: Self.designSize.width * 0.5, y: Self.canvasHeight * 0.30)
                }
                .frame(width: Self.designSize.width, height: Self.canvasHeight)
                .clipped()
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            guard !reduceMotion else { return }
                            pauseLoopTemporarily()
                        }
                )
            }
            .background(Color(.secondarySystemGroupedBackground))
        }
        .frame(width: Self.designSize.width, height: Self.designSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 0.75)
        )
        .allowsHitTesting(!reduceMotion)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Demo. A draft, dinner saturday, becomes a screen of restaurants. Picking one writes the reply.")
        .onChange(of: session.phase) { _, newPhase in
            if case .failed = newPhase {
                FlintLaneAdapter.openFixture(FlintFixtures.dinnerIndiranagar, in: session)
            }
        }
        .task(id: "\(reduceMotion)-\(loopGeneration)") {
            if isPausedByUser {
                try? await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled else { return }
                isPausedByUser = false
            }
            if reduceMotion {
                applyReduceMotionStillFrame()
            } else {
                await runAnimationLoop()
            }
        }
        .onDisappear {
            session.cancel()
        }
    }

    // MARK: - Chat Area (112 pt)

    private var chatArea: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(samplePrompt)
                .font(.footnote)
                .foregroundStyle(.primary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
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

            Spacer(minLength: 0)

            if let reply = sentReply {
                HStack {
                    Spacer(minLength: 28)
                    Text(cleanReplyText(reply))
                        .font(.footnote)
                        .foregroundStyle(AppTheme.outgoingBubbleText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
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
                .transition(
                    reduceMotion
                        ? .opacity
                        : .move(edge: .bottom).combined(with: .opacity)
                )
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(.systemGroupedBackground))
        .clipped()
    }

    // MARK: - Spark Bar (44 pt)

    private var sparkBar: some View {
        HStack(spacing: 8) {
            // Mini text field: capsule, tertiarySystemGroupedBackground, height 30
            HStack(spacing: 6) {
                Text(fieldText)
                    .font(.footnote)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .id(isShowingReplyInField ? "reply-\(fieldText)" : "draft")
                    .transition(.opacity)

                Spacer(minLength: 0)

                if isShowingReplyInField {
                    ZStack {
                        Circle()
                            .fill(AppTheme.accent)
                            .frame(width: 22, height: 22)
                        Image(systemName: "arrow.up")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(FlintTheme.onAccent)
                    }
                    .overlay {
                        TapDotView(trigger: sendTapTrigger)
                    }
                    .transition(.opacity)
                }
            }
            .padding(.leading, 11)
            .padding(.trailing, isShowingReplyInField ? 4 : 11)
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .background(
                Capsule()
                    .fill(Color(.tertiarySystemGroupedBackground))
            )

            // Spark alone in a 30 pt circle
            Button {
                pauseLoopTemporarily()
                toggleStageManually()
            } label: {
                ZStack {
                    Circle()
                        .fill(stage == .canvas ? AppTheme.accent : Color(.tertiarySystemGroupedBackground))
                        .frame(width: 30, height: 30)
                    AppSparkMark(
                        size: 17,
                        color: stage == .canvas ? FlintTheme.onAccent : AppTheme.accent
                    )
                }
                .scaleEffect(sparkPressed ? 0.94 : 1.0)
                .overlay {
                    TapDotView(trigger: sparkTapTrigger)
                }
            }
            .buttonStyle(FlintPressButtonStyle(pressedScale: 0.94))
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    // MARK: - Mini Key Grid (364 pt)

    private var miniKeyGrid: some View {
        let rows: [[String]] = [
            ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
            ["a", "s", "d", "f", "g", "h", "j", "k", "l"],
            ["z", "x", "c", "v", "b", "n", "m"],
        ]
        return VStack(spacing: 0) {
            Spacer(minLength: 16)

            VStack(spacing: 11) {
                ForEach(rows.indices, id: \.self) { rowIndex in
                    HStack(spacing: 5) {
                        if rowIndex == 2 {
                            keyCap(systemName: "shift", width: 38, secondary: true)
                        }
                        ForEach(rows[rowIndex], id: \.self) { key in
                            Text(key)
                                .font(.system(size: 18, weight: .regular))
                                .foregroundStyle(.primary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 40)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color(.tertiarySystemGroupedBackground))
                                )
                        }
                        if rowIndex == 2 {
                            keyCap(systemName: "delete.left", width: 38, secondary: true)
                        }
                    }
                    .padding(.horizontal, rowIndex == 1 ? 16 : 0)
                }

                HStack(spacing: 6) {
                    Text("123")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 40)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color(.tertiarySystemGroupedBackground))
                        )
                    keyCap(systemName: "globe", width: 40, secondary: true)
                    Text("space")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color(.tertiarySystemGroupedBackground))
                        )
                    Text("return")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 78, height: 40)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color(.tertiarySystemGroupedBackground))
                        )
                }
            }
            .padding(.horizontal, 6)

            Spacer(minLength: 24)
        }
        .accessibilityHidden(true)
    }

    private func keyCap(systemName: String, width: CGFloat, secondary: Bool) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .regular))
            .foregroundStyle(secondary ? .secondary : .primary)
            .frame(width: width, height: 40)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(.tertiarySystemGroupedBackground))
            )
    }

    // MARK: - Demo Session & Loop

    private func startDemoSession() {
        session.reset()
        session.ask(
            DemoScenario.dinner.friendMessage,
            context: FlintContext(
                surface: .keyboard,
                draft: samplePrompt,
                quoted: samplePrompt,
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

    private func currentReplyText() -> String {
        let liveReply = session.replyText.trimmingCharacters(in: .whitespacesAndNewlines)
        return liveReply.isEmpty ? Self.fallbackReply : cleanReplyText(liveReply)
    }

    private func cleanReplyText(_ raw: String) -> String {
        let parsed = ChatMessageParser.parse(raw)
        return parsed.cleanText.isEmpty ? raw : parsed.cleanText
    }

    private func applyReduceMotionStillFrame() {
        FlintLaneAdapter.openFixture(FlintFixtures.dinnerIndiranagar, in: session)
        stage = .canvas
        let reply = currentReplyText()
        fieldText = reply
        isShowingReplyInField = true
        sentReply = reply
        strikeProgress = 0
        sparkPressed = false
    }

    private func pauseLoopTemporarily() {
        guard !reduceMotion else { return }
        isPausedByUser = true
        loopGeneration += 1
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

    private func deliverReplyManually(_ text: String) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let cleaned = cleanReplyText(text)
        withAnimation(AppTheme.spring) {
            sentReply = cleaned
            fieldText = ""
            isShowingReplyInField = false
            stage = .keyboard
            strikeProgress = 0
        }
    }

    @MainActor
    private func runAnimationLoop() async {
        let characters = Array(samplePrompt)

        while !Task.isCancelled && !isPausedByUser {
            // t = 0.0: Incoming bubble showing, field empty, keys showing.
            fieldText = ""
            isShowingReplyInField = false
            sentReply = nil
            strikeProgress = 0
            sparkPressed = false
            stage = .keyboard

            // Begin replay streaming at t = 0.0 so chunks stream visibly as the canvas opens at t = 2.1.
            startDemoSession()

            // t = 0.0 -> 0.4
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled && !isPausedByUser else { break }

            // t = 0.4 -> 1.52: Type "dinner saturday?" at 0.07 s per character
            for index in characters.indices {
                fieldText.append(characters[index])
                try? await Task.sleep(for: .milliseconds(70))
                guard !Task.isCancelled && !isPausedByUser else { break }
            }
            guard !Task.isCancelled && !isPausedByUser else { break }

            // t = 1.52 -> 1.90
            try? await Task.sleep(for: .milliseconds(380))
            guard !Task.isCancelled && !isPausedByUser else { break }

            // t = 1.9: Tap dot on spark, spark scales to 0.94 and back on quickSpring, strike line crosses bar in 0.25 s easeOut
            sparkTapTrigger += 1
            withAnimation(AppTheme.quickSpring) {
                sparkPressed = true
            }
            withAnimation(.easeOut(duration: 0.25)) {
                strikeProgress = 1
            }

            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled && !isPausedByUser else { break }

            withAnimation(AppTheme.quickSpring) {
                sparkPressed = false
            }

            // t = 2.02 -> 2.10
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled && !isPausedByUser else { break }

            // t = 2.1: Keys fade out, canvas appears on spring
            ensureProgramReady()
            withAnimation(AppTheme.spring) {
                stage = .canvas
            }

            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled && !isPausedByUser else { break }
            withAnimation(.easeOut(duration: 0.18)) {
                strikeProgress = 0
            }

            // t = 2.4 -> 5.0: Recorded dinner screen streams in (2.1 -> 4.6)
            try? await Task.sleep(for: .milliseconds(2600))
            guard !Task.isCancelled && !isPausedByUser else { break }

            // t = 5.0: Tap dot on first place card (cosmetic: centred horizontally, 30% down)
            cardTapTrigger += 1

            // t = 5.0 -> 5.3
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled && !isPausedByUser else { break }

            // t = 5.3: Mini field text replaced by reply, cross-fading over 0.2 s + send arrow appears
            let reply = currentReplyText()
            withAnimation(.easeInOut(duration: 0.2)) {
                fieldText = reply
                isShowingReplyInField = true
            }

            // t = 5.3 -> 6.3
            try? await Task.sleep(for: .milliseconds(1000))
            guard !Task.isCancelled && !isPausedByUser else { break }

            // t = 6.3: Tap dot on send arrow
            sendTapTrigger += 1

            // t = 6.3 -> 6.5
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled && !isPausedByUser else { break }

            // t = 6.5: Outgoing bubble rises from bottom with opacity on spring; field clears; canvas returns to keys
            withAnimation(AppTheme.spring) {
                sentReply = reply
                fieldText = ""
                isShowingReplyInField = false
                stage = .keyboard
            }

            // t = 6.5 -> 8.7: Hold (2.2 s)
            try? await Task.sleep(for: .milliseconds(2200))
            guard !Task.isCancelled && !isPausedByUser else { break }

            // t = 8.7 -> 9.0: Outgoing bubble fades out in 0.3 s, then restart
            withAnimation(.easeOut(duration: 0.3)) {
                sentReply = nil
            }
            try? await Task.sleep(for: .milliseconds(300))
        }
    }
}
