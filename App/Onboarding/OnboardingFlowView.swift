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
    @State private var copiedSample: Bool = false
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
                .buttonStyle(.plain)
            }

            Spacer()

            Button("Skip") {
                onFinish()
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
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
                        Text("Answers with an interface, inside any chat.")
                            .font(.title2.weight(.bold))
                            .tracking(-0.4)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("Switch to Flint in Messages or WhatsApp. Tap the spark to pick places, split a bill, or run a poll, then drop the reply straight into the text field.")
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

    // MARK: - Step 2: Enable Keyboard & Full Access

    private var setupStep: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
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
                            detail: status.hasFullAccess ? "Allowed" : "Needed to reach Claude",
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
                    VStack(alignment: .leading, spacing: 14) {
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
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(.secondarySystemGroupedBackground))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color(.separator).opacity(0.35), lineWidth: 0.75)
                    )

                    Text("Only the text you send when you tap the spark leaves your iPhone. Keystrokes are never logged or sent.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)

            bottomBar {
                if status.isFullyReady {
                    primaryButton("Try the keyboard") {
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
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Step 3: Try It Right Here

    private var tryItStep: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Try it right here")
                            .font(.title2.weight(.bold))
                            .tracking(-0.4)
                        Text("Tap the field below, hold the globe key, and switch to Flint.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    // Sample incoming prompt with one-tap copy for testing pasteboard quote
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Sample message from Riya")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                UIPasteboard.general.string = DemoScenario.dinner.friendMessage
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(AppTheme.quickSpring) { copiedSample = true }
                            } label: {
                                Text(copiedSample ? "Copied" : "Copy")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(copiedSample ? .secondary : AppTheme.accent)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color(.tertiarySystemGroupedBackground), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        Text(DemoScenario.dinner.friendMessage)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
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

                    // Live text input field
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your reply")
                            .font(.subheadline.weight(.medium))

                        TextField("Tap here, then switch to the Flint keyboard...", text: $tryDraft, axis: .vertical)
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
                                        isTryFieldFocused ? AppTheme.accent : Color(.separator).opacity(0.55),
                                        lineWidth: isTryFieldFocused ? 1.5 : 0.75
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
        return "You can finish setup later in Settings anytime."
    }

    // MARK: - Reusable Pieces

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
        .buttonStyle(.plain)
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
