import FlintKit
import SwiftUI
import UIKit

enum OnboardingStep: Int, CaseIterable {
    case welcome = 0
    case setup = 1
    case tryIt = 2
}

struct OnboardingFlowView: View {
    @Bindable var status: KeyboardSetupStatus
    var initialStep: OnboardingStep = .welcome
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: OnboardingStep
    @State private var tryDraft: String = ""
    @State private var selectedStarter: AppStarter = .late
    @State private var starterSession = FlintSession(engine: .replay())
    @State private var starterInsertedHighlight: Bool = false
    @FocusState private var isTryFieldFocused: Bool

    init(status: KeyboardSetupStatus, initialStep: OnboardingStep = .welcome, onFinish: @escaping () -> Void) {
        self.status = status
        self.initialStep = initialStep
        self.onFinish = onFinish
        self._step = State(initialValue: initialStep)
    }

    var body: some View {
        VStack(spacing: 0) {
            topHeader

            Group {
                switch step {
                case .welcome:
                    welcomeStep
                case .setup:
                    setupStep
                case .tryIt:
                    tryItStep
                }
            }
            .transition(reduceMotion ? .opacity : .asymmetric(
                insertion: .opacity.combined(with: .offset(x: 16)),
                removal: .opacity.combined(with: .offset(x: -16))
            ))
        }
        .background(step == .welcome ? Color(.systemBackground) : Color(.systemGroupedBackground))
        .onAppear {
            status.refresh()
            if step == .tryIt {
                openSelectedStarter()
            }
        }
        .onChange(of: step) { _, newStep in
            if newStep == .tryIt {
                openSelectedStarter()
            }
        }
    }

    // MARK: - Header & Step Progress

    private var topHeader: some View {
        HStack {
            if step == .welcome {
                Brand.Lockup(fontSize: 18)
                    .frame(minHeight: 44)
            } else {
                Button {
                    moveTo(OnboardingStep(rawValue: step.rawValue - 1) ?? .welcome)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                        Text("Back")
                            .font(.subheadline)
                    }
                    .foregroundStyle(.secondary)
                    .frame(minHeight: 44)
                }
                .buttonStyle(FlintPressButtonStyle())
            }

            Spacer()

            Button("Skip") {
                onFinish()
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
            .buttonStyle(FlintPressButtonStyle())
        }
        .overlay(alignment: .center) {
            HStack(spacing: 6) {
                ForEach(OnboardingStep.allCases, id: \.rawValue) { item in
                    Capsule()
                        .fill(item.rawValue <= step.rawValue ? AppTheme.accent : Color(.systemFill))
                        .frame(width: item == step ? 20 : 6, height: 6)
                }
            }
            .animation(AppTheme.quickSpring, value: step)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    // MARK: - Step 1: Welcome + Live Demo

    private var welcomeStep: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    LiveKeyboardDemoView()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("The keyboard is the app.")
                            .font(.title2.weight(.bold))
                            .tracking(-0.4)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("Switch to Flint in WhatsApp or Messages. Tap the spark to pick places, split a bill, or run a poll — the reply writes itself in the text field.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)

            bottomBar {
                primaryButton("Set up keyboard") {
                    moveTo(.setup)
                }
            }
        }
    }

    // MARK: - Step 2: Enable Keyboard & Full Access Explainer

    private var setupStep: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Enable Flint keyboard")
                            .font(.title2.weight(.bold))
                            .tracking(-0.4)
                        Text("Two toggles in iOS Settings, under a minute.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    // Live detection card
                    VStack(spacing: 0) {
                        statusRow(
                            title: "Flint keyboard",
                            detail: status.isKeyboardEnabled ? "Enabled" : "Not added yet",
                            isComplete: status.isKeyboardEnabled
                        )
                        Divider().padding(.leading, 16)
                        statusRow(
                            title: "Allow Full Access",
                            detail: status.hasFullAccess ? "Allowed" : "Needed to reach Claude and Monid",
                            isComplete: status.hasFullAccess
                        )
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(.secondarySystemGroupedBackground))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color(.separator).opacity(0.35), lineWidth: 0.75)
                    )

                    // Clear iOS path steps
                    VStack(alignment: .leading, spacing: 12) {
                        stepInstruction(
                            number: "1",
                            title: "Add the keyboard",
                            detail: "Settings > General > Keyboard > Keyboards > Add New Keyboard > Flint"
                        )
                        stepInstruction(
                            number: "2",
                            title: "Allow Full Access",
                            detail: "Tap Flint in the Keyboards list, then turn on Allow Full Access."
                        )
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(.secondarySystemGroupedBackground))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color(.separator).opacity(0.35), lineWidth: 0.75)
                    )

                    // Full Access plain-language explainer (3 lines for / 3 lines never)
                    VStack(alignment: .leading, spacing: 11) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("What Full Access is for")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)

                            explainerLine("Reaching Claude and Monid when you tap the spark.")
                            explainerLine("Haptics and the strike sound.")
                            explainerLine("Reading a copied message only when you tap it.")
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 5) {
                            Text("What never happens")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)

                            explainerLine("Nothing is sent while you type.")
                            explainerLine("Nothing is stored off your iPhone.")
                            explainerLine("Flint never presses send.")
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(.secondarySystemGroupedBackground))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color(.separator).opacity(0.35), lineWidth: 0.75)
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)

            bottomBar {
                if status.isFullyReady {
                    primaryButton("Try a starter") {
                        moveTo(.tryIt)
                    }
                } else {
                    VStack(spacing: 10) {
                        primaryButton("Open Settings") {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            status.openKeyboardSettings()
                        }
                        Button {
                            moveTo(.tryIt)
                        } label: {
                            Text("Continue to Try It")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(FlintPressButtonStyle())
                    }
                }
            }
        }
    }

    // MARK: - Step 3: Try It with Instant Starters

    private var tryItStep: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Try a starter right here")
                            .font(.title2.weight(.bold))
                            .tracking(-0.4)
                        Text("Starters run offline with zero wait. Tap options below to write a reply, or tap the field and switch to the Flint keyboard.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    // Starter selector chips (Late / When / Split)
                    HStack(spacing: 8) {
                        ForEach(AppStarter.allCases) { starter in
                            let isSelected = starter == selectedStarter
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(AppTheme.quickSpring) {
                                    selectedStarter = starter
                                }
                                openSelectedStarter()
                            } label: {
                                Text(starter.title)
                                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                    .foregroundStyle(isSelected ? Brand.chalk : .primary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(
                                        Capsule()
                                            .fill(isSelected ? AppTheme.outgoingBubbleFill : Color(.secondarySystemGroupedBackground))
                                    )
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(
                                                isSelected ? AppTheme.outgoingBubbleStroke : Color(.separator).opacity(0.35),
                                                lineWidth: 0.75
                                            )
                                    )
                            }
                            .buttonStyle(FlintPressButtonStyle())
                        }
                        Spacer()
                    }

                    // Live instant starter screen rendered with FlintCanvas
                    VStack(spacing: 0) {
                        FlintCanvas(session: starterSession) { outgoing in
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(AppTheme.quickSpring) {
                                tryDraft = outgoing.text
                                starterInsertedHighlight = true
                            }
                            Task {
                                try? await Task.sleep(for: .seconds(1.2))
                                withAnimation(.easeOut(duration: 0.25)) {
                                    starterInsertedHighlight = false
                                }
                            }
                        }
                        .frame(height: 256)
                        .clipped()
                    }
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color(.separator).opacity(0.4), lineWidth: 0.75)
                    )

                    // Live text input field (works with both the starter above and the real Flint keyboard)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Your reply")
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            if !tryDraft.isEmpty {
                                Button("Clear") {
                                    withAnimation(AppTheme.quickSpring) {
                                        tryDraft = ""
                                    }
                                }
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .buttonStyle(FlintPressButtonStyle())
                            }
                        }

                        TextField("Tap Insert above, or switch to the Flint keyboard...", text: $tryDraft, axis: .vertical)
                            .lineLimit(2...4)
                            .focused($isTryFieldFocused)
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color(.secondarySystemGroupedBackground))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(
                                        (isTryFieldFocused || starterInsertedHighlight) ? AppTheme.accent : Color(.separator).opacity(0.55),
                                        lineWidth: (isTryFieldFocused || starterInsertedHighlight) ? 1.5 : 0.75
                                    )
                            )

                        HStack(spacing: 8) {
                            Circle()
                                .fill(tryStatusColor)
                                .frame(width: 7, height: 7)
                            Text(tryStatusText)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)

            bottomBar {
                primaryButton("Open Playground") {
                    isTryFieldFocused = false
                    onFinish()
                }
            }
        }
    }

    private func openSelectedStarter() {
        FlintLaneAdapter.openStarter(selectedStarter, in: starterSession)
    }

    private var tryStatusColor: Color {
        if status.isFlintActiveNow || status.isFullyReady {
            return .green
        }
        return status.isKeyboardEnabled ? .orange : Color(.tertiaryLabel)
    }

    private var tryStatusText: String {
        if status.isFlintActiveNow {
            return "Flint keyboard is active."
        }
        if status.isFullyReady {
            return "Flint is enabled with Full Access. Use the globe key to switch."
        }
        if status.isKeyboardEnabled {
            return "Flint is enabled. Open the Flint keyboard once after allowing Full Access."
        }
        return "You can finish keyboard setup later in Settings anytime."
    }

    // MARK: - Reusable Pieces

    private func explainerLine(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle()
                .fill(Color(.tertiaryLabel))
                .frame(width: 4, height: 4)
                .offset(y: -2)
            Text(text)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func statusRow(title: String, detail: String, isComplete: Bool) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: isComplete ? "checkmark.circle.fill" : "circle")
                .font(.body.weight(.medium))
                .foregroundStyle(isComplete ? Color.green : Color(.tertiaryLabel))
                .accessibilityLabel(isComplete ? "Done" : "Not done")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func stepInstruction(number: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .background(Color(.tertiarySystemGroupedBackground), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(FlintPressButtonStyle())
    }

    private func bottomBar<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            Divider().opacity(0.6)
            content()
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 16)
        }
        .background(step == .welcome ? Color(.systemBackground) : Color(.systemGroupedBackground))
    }

    private func moveTo(_ next: OnboardingStep) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(AppTheme.spring) {
            step = next
        }
    }
}
