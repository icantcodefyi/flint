import OpenUI
import SwiftUI

/// Interactive gallery rendering all bundled `FlintFixtures` at keyboard size (390×420pt) or full screen,
/// with a streaming simulator and live outgoing message readout. Embeddable by the App lane.
public struct FlintGallery: View {
    @State private var selectedIndex: Int
    @State private var keyboardFrame: Bool
    @State private var session = FlintSession(engine: .replay())
    @State private var lastSent: FlintOutgoing?
    @State private var streamTask: Task<Void, Never>?
    @State private var isSimulatingStream = false

    private let fixtures: [FlintFixture]
    private let initialStreamRatio: Double?

    public init(
        fixtures: [FlintFixture] = FlintFixtures.all,
        initialIndex: Int = 0,
        keyboardFrame: Bool = true,
        initialStreamRatio: Double? = nil
    ) {
        self.fixtures = fixtures
        _selectedIndex = State(initialValue: max(0, min(initialIndex, max(0, fixtures.count - 1))))
        _keyboardFrame = State(initialValue: keyboardFrame)
        self.initialStreamRatio = initialStreamRatio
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
                            loadFixture(fixture, ratio: nil)
                        } label: {
                            SwiftUI.Text(fixture.name)
                                .font(FlintTheme.Typography.caption.weight(active ? .semibold : .medium))
                                .foregroundStyle(active ? .white : FlintTheme.labelPrimary)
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

            // Controls bar: prompt preview + streaming simulator + size toggle
            HStack(spacing: 8) {
                SwiftUI.Text("\"\(currentFixture.prompt)\"")
                    .font(FlintTheme.Typography.caption)
                    .foregroundStyle(FlintTheme.labelSecondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Button {
                    FlintHaptics.lightTap()
                    simulateStreaming()
                } label: {
                    Label(isSimulatingStream ? "Streaming…" : "Stream", systemImage: "waveform")
                        .font(FlintTheme.Typography.badge)
                        .foregroundStyle(FlintTheme.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(FlintTheme.accentSoft, in: Capsule())
                }
                .buttonStyle(FlintPressButtonStyle())

                Button {
                    FlintHaptics.lightTap()
                    keyboardFrame.toggle()
                } label: {
                    SwiftUI.Text(keyboardFrame ? "390×420" : "Full")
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
                    VStack(spacing: 12) {
                        Spacer(minLength: 8)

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
                                SwiftUI.Text(lastSent.text)
                                    .font(FlintTheme.Typography.body)
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(FlintTheme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .padding(.horizontal, 14)
                            .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .trailing)))
                        }

                        Spacer(minLength: 0)

                        // Keyboard-sized canvas dock (~390x420pt)
                        FlintCanvas(session: session) { outgoing in
                            withAnimation(FlintTheme.Motion.snappy) {
                                lastSent = outgoing
                            }
                        }
                        .frame(maxWidth: 393)
                        .frame(height: 420)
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
                }
            }
        }
        .onAppear {
            loadFixture(currentFixture, ratio: initialStreamRatio)
        }
        .onDisappear {
            streamTask?.cancel()
        }
    }

    private func loadFixture(_ fixture: FlintFixture, ratio: Double?) {
        streamTask?.cancel()
        isSimulatingStream = false
        lastSent = nil
        session.state = OpenUIState([:])
        session.replyText = ""
        session.request = fixture.prompt

        if let ratio {
            if ratio <= 0 {
                session.program = ""
                session.phase = .thinking
            } else if ratio < 1.0 {
                let count = max(1, Int(Double(fixture.program.count) * ratio))
                session.program = String(fixture.program.prefix(count))
                session.phase = .streaming
            } else {
                session.program = fixture.program
                session.phase = .done
            }
        } else {
            session.program = fixture.program
            session.phase = .done
        }
    }

    private func simulateStreaming() {
        streamTask?.cancel()
        let full = currentFixture.program
        session.state = OpenUIState([:])
        session.replyText = ""
        session.program = ""
        session.phase = .thinking
        isSimulatingStream = true

        streamTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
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

    private var keyboardFrame: Bool {
        !ProcessInfo.processInfo.arguments.contains("-flint-full")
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
            initialStreamRatio: streamRatio
        )
        .preferredColorScheme(forcedColorScheme)
    }
}
#endif
