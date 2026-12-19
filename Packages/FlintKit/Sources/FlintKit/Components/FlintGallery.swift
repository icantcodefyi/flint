import OpenUI
import SwiftUI

/// Interactive gallery rendering all bundled `FlintFixtures` at keyboard size (390×430pt) or full screen,
/// with a streaming simulator, skeleton/empty/failure/live-mirror states, and live outgoing message readout.
public struct FlintGallery: View {
    public enum PreviewMode: String, CaseIterable, Sendable {
        case rest = "Rest"
        case skeleton = "Skeleton"
        case midStream = "Stream"
        case empty = "Empty"
        case failure = "Error"
    }

    @State private var selectedIndex: Int
    @State private var keyboardFrame: Bool
    @State private var previewMode: PreviewMode
    @State private var mirroredLive: Bool
    @State private var pendingLink: Bool
    @State private var session = FlintSession(engine: .replay())
    @State private var lastSent: FlintOutgoing?
    @State private var streamTask: Task<Void, Never>?
    @State private var isSimulatingStream = false

    private let fixtures: [FlintFixture]
    private let initialStreamRatio: Double?
    private let forceLockedPoll: Bool
    private let quickSplitPeopleOverride: Int?

    public init(
        fixtures: [FlintFixture] = FlintFixtures.all,
        initialIndex: Int = 0,
        keyboardFrame: Bool = true,
        initialStreamRatio: Double? = nil,
        initialMode: PreviewMode = .rest,
        mirroredLive: Bool = false,
        pendingLink: Bool = false,
        forceLockedPoll: Bool = false,
        quickSplitPeopleOverride: Int? = nil
    ) {
        self.fixtures = fixtures
        _selectedIndex = State(initialValue: max(0, min(initialIndex, max(0, fixtures.count - 1))))
        _keyboardFrame = State(initialValue: keyboardFrame)
        _previewMode = State(initialValue: initialMode)
        _mirroredLive = State(initialValue: mirroredLive)
        _pendingLink = State(initialValue: pendingLink)
        self.initialStreamRatio = initialStreamRatio
        self.forceLockedPoll = forceLockedPoll
        self.quickSplitPeopleOverride = quickSplitPeopleOverride
    }

    private var currentFixture: FlintFixture {
        fixtures[selectedIndex]
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Scenario selector bar
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Array(fixtures.enumerated()), id: \.element.id) { idx, fixture in
                        let active = idx == selectedIndex
                        Button {
                            FlintHaptics.selection()
                            selectedIndex = idx
                            previewMode = .rest
                            loadFixture(fixture, mode: .rest, ratio: nil)
                        } label: {
                            SwiftUI.Text(fixture.name)
                                .font(.body.weight(active ? .bold : .medium))
                                .dynamicTypeSize(.large...)
                                .foregroundStyle(active ? FlintTheme.onAccent : FlintTheme.labelPrimary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(active ? FlintTheme.accent : FlintTheme.surfaceSecondary, in: Capsule())
                        }
                        .buttonStyle(FlintPressButtonStyle())
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            .scrollIndicators(.hidden)
            .background(FlintTheme.surface)

            // Controls bar: streaming simulator + state toggles + frame size
            HStack(spacing: 6) {
                Button {
                    FlintHaptics.lightTap()
                    simulateStreaming()
                } label: {
                    Label(isSimulatingStream ? "Streaming" : "Stream", systemImage: "waveform")
                        .font(FlintTheme.Typography.badge)
                        .foregroundStyle(FlintTheme.accentText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(FlintTheme.accentSoft, in: Capsule())
                }
                .buttonStyle(FlintPressButtonStyle())

                Button {
                    FlintHaptics.lightTap()
                    let order: [PreviewMode] = [.rest, .skeleton, .midStream, .empty, .failure]
                    let idx = order.firstIndex(of: previewMode) ?? 0
                    let next = order[(idx + 1) % order.count]
                    previewMode = next
                    loadFixture(currentFixture, mode: next, ratio: nil)
                } label: {
                    SwiftUI.Text(previewMode.rawValue)
                        .font(FlintTheme.Typography.badge)
                        .foregroundStyle(previewMode == .rest ? FlintTheme.labelSecondary : FlintTheme.accentText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(previewMode == .rest ? FlintTheme.surfaceSecondary : FlintTheme.accentSoft, in: Capsule())
                }
                .buttonStyle(FlintPressButtonStyle())

                Button {
                    FlintHaptics.lightTap()
                    mirroredLive.toggle()
                } label: {
                    SwiftUI.Text(mirroredLive ? "Done" : "Insert")
                        .font(FlintTheme.Typography.badge)
                        .foregroundStyle(mirroredLive ? FlintTheme.accentText : FlintTheme.labelSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(mirroredLive ? FlintTheme.accentSoft : FlintTheme.surfaceSecondary, in: Capsule())
                }
                .buttonStyle(FlintPressButtonStyle())

                Spacer(minLength: 4)

                Button {
                    FlintHaptics.lightTap()
                    keyboardFrame.toggle()
                } label: {
                    SwiftUI.Text(keyboardFrame ? "390×430" : "Full")
                        .font(FlintTheme.Typography.badge)
                        .monospacedDigit()
                        .foregroundStyle(FlintTheme.labelSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(FlintTheme.surfaceSecondary, in: Capsule())
                }
                .buttonStyle(FlintPressButtonStyle())
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
            .background(FlintTheme.surface)
            .overlay(alignment: .bottom) { Divider() }

            // Canvas container
            ZStack {
                FlintTheme.canvasBackground.ignoresSafeArea()

                if keyboardFrame {
                    VStack(spacing: 10) {
                        Spacer(minLength: 6)

                        // Simulated chat bubble header showing the incoming prompt
                        HStack {
                            SwiftUI.Text(currentFixture.prompt)
                                .font(FlintTheme.Typography.body)
                                .foregroundStyle(FlintTheme.labelPrimary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(FlintTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            Spacer(minLength: 44)
                        }
                        .padding(.horizontal, 14)

                        if let lastSent {
                            HStack {
                                Spacer(minLength: 44)
                                SwiftUI.Text(FlintReplyParser.parse(lastSent.text).displayBody)
                                    .font(.body.weight(.bold))
                                    .dynamicTypeSize(.large...)
                                    .foregroundStyle(FlintTheme.onAccent)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(FlintTheme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .padding(.horizontal, 14)
                            .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .trailing)))
                        }

                        Spacer(minLength: 0)

                        // Keyboard-sized canvas dock (390×430pt)
                        FlintCanvas(session: session) { outgoing in
                            withAnimation(FlintTheme.Motion.snappy) {
                                lastSent = outgoing
                            }
                        }
                        .flintReplyMirroredLive(mirroredLive)
                        .flintReplyPendingLink(pendingLink)
                        .frame(maxWidth: 390)
                        .frame(height: 430)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(FlintTheme.separator.opacity(0.4), lineWidth: 0.5)
                        }
                        .shadow(color: .black.opacity(0.08), radius: 14, x: 0, y: 4)
                        .padding(.horizontal, 6)
                        .padding(.bottom, 8)
                    }
                } else {
                    FlintCanvas(session: session) { outgoing in
                        withAnimation(FlintTheme.Motion.snappy) {
                            lastSent = outgoing
                        }
                    }
                    .flintReplyMirroredLive(mirroredLive)
                    .flintReplyPendingLink(pendingLink)
                }
            }
        }
        .onAppear {
            loadFixture(currentFixture, mode: previewMode, ratio: initialStreamRatio)
        }
        .onDisappear {
            streamTask?.cancel()
        }
    }

    private func loadFixture(_ fixture: FlintFixture, mode: PreviewMode, ratio: Double?) {
        streamTask?.cancel()
        isSimulatingStream = false
        lastSent = nil
        session.state = OpenUIState([:])
        session.replyText = ""
        session.request = fixture.prompt
        session.context = FlintContext(
            surface: fixture.id == "dinner-poll" || fixture.id == "movie-tonight" ? .messages : .keyboard,
            draft: fixture.prompt,
            place: "Indiranagar, Bengaluru"
        )

        if let ratio {
            if ratio <= 0 {
                session.program = ""
                session.statusLine = "Looking near Indiranagar"
                session.phase = .thinking
            } else if ratio < 1.0 {
                let count = max(1, Int(Double(fixture.program.count) * ratio))
                session.program = String(fixture.program.prefix(count))
                session.statusLine = "Looking near Indiranagar"
                session.phase = .streaming
            } else {
                session.program = fixture.program
                session.statusLine = fixture.statusLine
                session.phase = .done
            }
            return
        }

        switch mode {
        case .rest:
            var program = fixture.program
            if forceLockedPoll && fixture.id == "dinner-poll" {
                program = program.replacingOccurrences(of: "$locked = \"\"", with: "$locked = \"8:30\"")
            }
            if let people = quickSplitPeopleOverride, fixture.id == "starter-split" {
                program = program.replacingOccurrences(of: "$people = 4", with: "$people = \(people)")
            }
            session.program = program
            session.statusLine = fixture.statusLine
            session.phase = .done
        case .skeleton:
            session.reset()
            session.request = "skeleton-preview"
            session.context = FlintContext(surface: .keyboard, draft: fixture.prompt, place: "Indiranagar, Bengaluru")
            session.program = ""
            session.statusLine = "Looking near Indiranagar"
            session.phase = .thinking
        case .midStream:
            session.reset()
            session.request = "midstream-preview"
            session.context = FlintContext(surface: .keyboard, draft: fixture.prompt, place: "Indiranagar, Bengaluru")
            // Mid-stream Moment 1: Screen title parsed, rail query still loading, remaining controls + Reply still streaming
            // (verifies every skeleton slot stays visible at its final position instead of vanishing mid-stream).
            session.program = #"""
            root = Screen("Dinner Saturday", [rail, timeRow, guestsRow, reply])
            $place = ""
            $time = "8:00"
            rail = PlaceRail([], $place)
            timeRow = Choices(["7:30", "8:00", "8:30", "9:00"], $time, false, "Time")
            """#
            session.statusLine = "Looking near Indiranagar"
            session.phase = .streaming
        case .empty:
            session.program = FlintFixtures.emptyPlaces.program
            session.statusLine = FlintFixtures.emptyPlaces.statusLine
            session.phase = .done
        case .failure:
            session.program = ""
            session.statusLine = ""
            session.phase = .failed("Couldn’t reach Flint. Your draft is untouched.")
        }
    }

    private func simulateStreaming() {
        streamTask?.cancel()
        let full = currentFixture.program
        session.state = OpenUIState([:])
        session.replyText = ""
        session.program = ""
        session.statusLine = "Looking near Indiranagar"
        session.phase = .thinking
        isSimulatingStream = true

        streamTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }

            session.phase = .streaming
            let chunkSize = max(18, full.count / 16)
            var index = full.startIndex
            while index < full.endIndex {
                guard !Task.isCancelled else { return }
                let next = full.index(index, offsetBy: chunkSize, limitedBy: full.endIndex) ?? full.endIndex
                session.program = String(full[..<next])
                index = next
                try? await Task.sleep(for: .milliseconds(75))
            }
            guard !Task.isCancelled else { return }
            session.program = full
            session.statusLine = currentFixture.statusLine
            session.phase = .done
            isSimulatingStream = false
        }
    }
}

#if DEBUG
/// Launch-argument wrapper used for simulator visual inspection without modifying App/.
struct FlintGalleryLaunchView: View {
    private var initialIndex: Int {
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-flint-fixture"), idx + 1 < args.count,
           let parsed = Int(args[idx + 1]) {
            return parsed
        }
        return 0
    }

    private var streamRatio: Double? {
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-flint-stream-ratio"), idx + 1 < args.count,
           let parsed = Double(args[idx + 1]) {
            return parsed
        }
        return nil
    }

    private var initialMode: FlintGallery.PreviewMode {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-flint-skeleton") { return .skeleton }
        if args.contains("-flint-empty") { return .empty }
        if args.contains("-flint-fail") { return .failure }
        if args.contains("-flint-midstream") { return .midStream }
        return .rest
    }

    private var keyboardFrame: Bool {
        !ProcessInfo.processInfo.arguments.contains("-flint-full")
    }

    private var mirroredLive: Bool {
        ProcessInfo.processInfo.arguments.contains("-flint-mirrored")
    }

    private var pendingLink: Bool {
        ProcessInfo.processInfo.arguments.contains("-flint-pending-link")
    }

    private var quickSplitPeopleOverride: Int? {
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-flint-people"), idx + 1 < args.count,
           let parsed = Int(args[idx + 1]) {
            return parsed
        }
        return nil
    }

    private var forceLockedPoll: Bool {
        ProcessInfo.processInfo.arguments.contains("-flint-locked")
    }

    private var forcedColorScheme: ColorScheme? {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-flint-dark") { return .dark }
        if args.contains("-flint-light") { return .light }
        return nil
    }

    var body: some View {
        FlintGallery(
            initialIndex: initialIndex,
            keyboardFrame: keyboardFrame,
            initialStreamRatio: streamRatio,
            initialMode: initialMode,
            mirroredLive: mirroredLive,
            pendingLink: pendingLink,
            forceLockedPoll: forceLockedPoll,
            quickSplitPeopleOverride: quickSplitPeopleOverride
        )
        .preferredColorScheme(forcedColorScheme)
    }
}
#endif
