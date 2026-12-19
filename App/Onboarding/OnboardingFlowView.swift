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
    var setupStateOverride: SetupStateOverride? = nil
    var tryStateOverride: TryStateOverride? = nil
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @State private var step: OnboardingStep

    init(
        status: KeyboardSetupStatus,
        initialStep: OnboardingStep = .welcome,
        setupStateOverride: SetupStateOverride? = nil,
        tryStateOverride: TryStateOverride? = nil,
        onFinish: @escaping () -> Void
    ) {
        self.status = status
        self.initialStep = initialStep
        self.setupStateOverride = setupStateOverride
        self.tryStateOverride = tryStateOverride
        self.onFinish = onFinish
        let skipSetup = initialStep == .setup && setupStateOverride == nil && status.isFullyReady
        self._step = State(initialValue: skipSetup ? .tryIt : initialStep)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar

            ZStack {
                switch step {
                case .welcome:
                    SeeItScreen(
                        onContinue: {
                            moveTo(status.isFullyReady ? .tryIt : .setup)
                        }
                    )
                    .transition(stepTransition)

                case .setup:
                    TurnItOnScreen(
                        status: status,
                        stateOverride: setupStateOverride,
                        onAdvanceToTryIt: {
                            moveTo(.tryIt)
                        }
                    )
                    .transition(stepTransition)

                case .tryIt:
                    TryItScreen(
                        status: status,
                        stateOverride: tryStateOverride,
                        onFinish: onFinish
                    )
                    .transition(stepTransition)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(.systemBackground).ignoresSafeArea())
        .onAppear {
            status.refresh()
        }
        // Poll every 0.5 s while screen 2 or 3 is visible and the scene is active.
        .task(id: "\(step.rawValue)-\(scenePhase == .active)") {
            guard scenePhase == .active, step == .setup || step == .tryIt else { return }
            while !Task.isCancelled {
                status.refresh()
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    private var stepTransition: AnyTransition {
        if reduceMotion {
            return .opacity.animation(.easeOut(duration: 0.2))
        }
        return .asymmetric(
            insertion: .identity,
            removal: .opacity.combined(with: .offset(x: -16)).animation(AppTheme.exit)
        )
    }

    // MARK: - Shared Top Bar

    private var topBar: some View {
        HStack {
            Brand.Lockup(fontSize: 18)
                .fixedSize()
                .frame(minHeight: 44, alignment: .leading)

            Spacer(minLength: 8)

            if step == .setup || step == .tryIt {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    status.endOnboardingPractice()
                    onFinish()
                } label: {
                    Text("Skip")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(FlintPressButtonStyle())
            } else {
                Color.clear
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .center) {
            HStack(spacing: 6) {
                ForEach(OnboardingStep.allCases, id: \.rawValue) { item in
                    Capsule()
                        .fill(item.rawValue <= step.rawValue ? AppTheme.accent : Color(.systemFill))
                        .frame(width: item == step ? 20 : 6, height: 6)
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.2) : AppTheme.quickSpring, value: step)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(step.rawValue + 1) of \(OnboardingStep.allCases.count)")
        }
        .frame(height: 44)
        .padding(.horizontal, 20)
        .padding(.top, 4)
    }

    private func moveTo(_ next: OnboardingStep) {
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : AppTheme.exit) {
            step = next
        }
    }
}

// MARK: - Shared Staggered Entrance & Primary CTA

private struct StaggeredEntrance: ViewModifier {
    let index: Int
    let appeared: Bool
    let isFrozen: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let visible = isFrozen || appeared
        content
            .opacity(visible ? 1 : 0)
            .offset(y: (visible || reduceMotion || isFrozen) ? 0 : 8)
            .animation(
                isFrozen
                    ? nil
                    : (reduceMotion
                        ? .easeOut(duration: 0.2)
                        : AppTheme.enter.delay(Double(index) * AppTheme.staggerInterval)),
                value: appeared
            )
    }
}

private extension View {
    func onboardingEntrance(index: Int, appeared: Bool, isFrozen: Bool = false) -> some View {
        modifier(StaggeredEntrance(index: index, appeared: appeared, isFrozen: isFrozen))
    }
}

private struct OnboardingPrimaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Text(title)
                .font(.headline.weight(.bold))
                .dynamicTypeSize(.large...)
                .foregroundStyle(FlintTheme.onAccent)
                .frame(maxWidth: .infinity)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(minHeight: 50)
                .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(FlintPressButtonStyle())
    }
}

private let onboardingPrivacyCopy =
    "Nothing is sent until you tap the spark. Then your draft and picks go to Claude, and place lookups go through Monid."

// MARK: - Screen 1: See It

private struct SeeItScreen: View {
    let onContinue: () -> Void

    @State private var appeared: Bool = false
    @State private var hideSubline: Bool = false

    private static let minimumVisualScale: CGFloat = 0.62

    var body: some View {
        VStack(spacing: 0) {
            // Flexible visual area: scales the 353 × 520 demo uniformly to fit.
            GeometryReader { geo in
                let maxW = max(1, geo.size.width - 40)
                let maxH = max(1, geo.size.height - 8)
                let fitScale = min(
                    1.0,
                    maxW / LiveKeyboardDemoView.designSize.width,
                    maxH / LiveKeyboardDemoView.designSize.height
                )
                let scaledW = LiveKeyboardDemoView.designSize.width * fitScale
                let scaledH = LiveKeyboardDemoView.designSize.height * fitScale

                LiveKeyboardDemoView()
                    .dynamicTypeSize(...DynamicTypeSize.large)
                    .frame(
                        width: LiveKeyboardDemoView.designSize.width,
                        height: LiveKeyboardDemoView.designSize.height
                    )
                    .scaleEffect(fitScale)
                    .frame(width: scaledW, height: scaledH)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .onChange(of: fitScale, initial: true) { _, newScale in
                        if newScale < Self.minimumVisualScale && !hideSubline {
                            hideSubline = true
                        }
                    }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onboardingEntrance(index: 0, appeared: appeared)

            VStack(spacing: 8) {
                Text("Type it. Tap the spark.")
                    .font(.title.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                    .tracking(-0.4)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .onboardingEntrance(index: 1, appeared: appeared)

                if !hideSubline {
                    Text("Your keyboard turns into real places and times.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.55)
                        .fixedSize(horizontal: false, vertical: true)
                        .onboardingEntrance(index: 2, appeared: appeared)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 20)

            OnboardingPrimaryButton(title: "Turn on Flint", action: onContinue)
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
                .onboardingEntrance(index: 3, appeared: appeared)
        }
        .onAppear {
            appeared = true
        }
    }
}

// MARK: - Screen 2: Turn It On

private struct TurnItOnScreen: View {
    @Bindable var status: KeyboardSetupStatus
    var stateOverride: SetupStateOverride? = nil
    let onAdvanceToTryIt: () -> Void

    @Environment(\.scenePhase) private var scenePhase

    @State private var appeared: Bool = false
    @State private var didVisitSettings: Bool = false
    @State private var showFallbackPath: Bool = false
    @State private var didTriggerAdvance = false

    private var isFrozen: Bool {
        stateOverride != nil
    }

    private var effectiveEnabled: Bool {
        switch stateOverride {
        case .notAdded: return false
        case .added: return true
        case nil: return status.isKeyboardEnabled
        }
    }

    private var effectiveFullyReady: Bool {
        switch stateOverride {
        case .notAdded, .added: return false
        case nil: return status.isFullyReady
        }
    }

    private var guideMode: SettingsGuideMode {
        if effectiveFullyReady {
            return .allSet
        }
        if effectiveEnabled {
            return .addedUnconfirmed
        }
        return .allSteps
    }

    private var headlineText: String {
        effectiveEnabled ? "Flint is added" : "Turn on Flint"
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 12)

            SettingsGuideView(mode: guideMode, isFrozen: isFrozen)
                .frame(maxHeight: 216)
                .onboardingEntrance(index: 0, appeared: appeared, isFrozen: isFrozen)

            VStack(spacing: 8) {
                Text(headlineText)
                    .font(.title.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                    .tracking(-0.4)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(headlineText)
                    .transition(.opacity)
                    .onboardingEntrance(index: 1, appeared: appeared, isFrozen: isFrozen)

                Text("Three taps in Settings.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .onboardingEntrance(index: 2, appeared: appeared, isFrozen: isFrozen)

                if showFallbackPath && !effectiveEnabled {
                    Text("No Keyboards row? General › Keyboard › Keyboards › Add New Keyboard › Flint")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.5)
                        .padding(.top, 4)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .animation(.easeInOut(duration: 0.2), value: headlineText)
            .animation(.easeInOut(duration: 0.2), value: showFallbackPath)

            Spacer(minLength: 16)

            Text(onboardingPrivacyCopy)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(6)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, 24)
                .layoutPriority(1)
                .padding(.bottom, 12)
                .onboardingEntrance(index: 3, appeared: appeared, isFrozen: isFrozen)

            OnboardingPrimaryButton(title: "Open Settings") {
                didVisitSettings = true
                status.openKeyboardSettings(fromOnboarding: true)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
            .onboardingEntrance(index: 3, appeared: appeared, isFrozen: isFrozen)
        }
        .onAppear {
            appeared = true
            status.refresh()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active, !isFrozen else { return }
            status.refresh()
            showFallbackPath = didVisitSettings && !status.isKeyboardEnabled
        }
        .task(id: scenePhase == .active && effectiveEnabled) {
            guard !isFrozen, scenePhase == .active, effectiveEnabled else { return }
            if !didTriggerAdvance {
                didTriggerAdvance = true
                FlintHaptics.success()
            }
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled, status.isKeyboardEnabled else { return }
            onAdvanceToTryIt()
        }
    }
}

// MARK: - SettingsGuideView (Screen 2 & Screen 3 State F Visual)

enum SettingsGuideMode: Equatable {
    case allSteps
    case addedUnconfirmed
    case allSet
    case fullAccessOnly

    func baseCardSize(reduceMotion: Bool) -> CGSize {
        let isStacked = reduceMotion || self == .addedUnconfirmed || self == .allSet
        return CGSize(width: 300, height: isStacked ? 216 : 196)
    }
}

struct SettingsGuideView: View {
    let mode: SettingsGuideMode
    var isFrozen: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var currentStep: Int = 1 // 1, 2, or 3
    @State private var rowHighlighted: Bool = false
    @State private var switchOn: Bool = false
    @State private var showAlert: Bool = false
    @State private var rowVisible: Bool = true
    @State private var completedSteps: Set<Int> = []

    @State private var rowTapTrigger: Int = 0
    @State private var switchTapTrigger: Int = 0
    @State private var allowTapTrigger: Int = 0

    private var showsStackedStaticCard: Bool {
        reduceMotion || mode == .addedUnconfirmed || mode == .allSet || (isFrozen && mode == .allSteps)
    }

    var body: some View {
        GeometryReader { geo in
            let size = mode.baseCardSize(reduceMotion: showsStackedStaticCard)
            let scale = max(0, min(1, (geo.size.width - 40) / size.width, geo.size.height / size.height))
            Group {
                if showsStackedStaticCard {
                    stackedCard
                } else {
                    animatedCard
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.large)
            .scaleEffect(scale)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("In Settings: tap Keyboards, turn on Flint, then turn on Allow Full Access and tap Allow.")
    }

    // MARK: - Stacked Card (300 × 216 pt: Reduce Motion, Added, All Set, or Frozen Still Frame)

    private var stackedCard: some View {
        let step1Done = mode == .addedUnconfirmed || mode == .allSet || mode == .fullAccessOnly
        let step2Done = mode == .addedUnconfirmed || mode == .allSet || mode == .fullAccessOnly
        let step3Done = mode == .allSet

        let switch2On = true
        let switch3On = mode != .addedUnconfirmed

        return VStack(spacing: 0) {
            stackedRow(number: 1, title: "Keyboards", isDone: step1Done) {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            Divider().padding(.leading, 50)
            stackedRow(number: 2, title: "Flint", isDone: step2Done) {
                drawnSwitch(isOn: switch2On)
            }
            Divider().padding(.leading, 50)
            stackedRow(number: 3, title: "Allow Full Access", isDone: step3Done) {
                drawnSwitch(isOn: switch3On)
            }
        }
        .padding(.vertical, 6)
        .frame(width: 300, height: 216)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 0.75)
        )
    }

    private func stackedRow<Trailing: View>(
        number: Int,
        title: String,
        isDone: Bool,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 12) {
            stepBadge(number: number, isDone: isDone)
            Text(title)
                .font(.body)
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Animated Single-Row Card (300 × 196 pt)

    private var animatedCard: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                // Header: Title line + top-right step indicator(s)
                HStack(spacing: 6) {
                    Text(currentStep == 1 ? "Flint" : "Keyboards")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .id(currentStep == 1 ? "title-flint" : "title-keyboards")
                        .transition(.opacity)

                    Spacer(minLength: 8)

                    HStack(spacing: 5) {
                        ForEach(1...3, id: \.self) { num in
                            stepBadge(
                                number: num,
                                isDone: completedSteps.contains(num),
                                isActive: num == currentStep
                            )
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)

                if !showAlert {
                    Spacer(minLength: 0)
                }

                // Active list row (48 pt high, centred vertically; rises cleanly above the Step 3 alert)
                if rowVisible {
                    activeRowView
                        .padding(.top, showAlert ? 10 : 0)
                        .id("row-\(currentStep)")
                        .transition(
                            .asymmetric(
                                insertion: .opacity.combined(with: .offset(x: 12)),
                                removal: .opacity.combined(with: .offset(x: -12))
                            )
                        )
                }

                Spacer(minLength: 0)
            }

            // Step 3 system confirmation alert overlay over lower half
            if showAlert {
                permissionAlertCard
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(width: 300, height: 196)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 0.75)
        )
        .task(id: "\(mode)-\(isFrozen)") {
            if isFrozen && mode == .fullAccessOnly {
                applyFrozenFullAccessFrame()
            } else {
                await runLoop()
            }
        }
    }

    private var activeRowView: some View {
        HStack(spacing: 12) {
            Text(rowTitle)
                .font(.body)
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 8)

            if currentStep == 1 {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            } else {
                drawnSwitch(isOn: switchOn)
                    .overlay {
                        TapDotView(trigger: switchTapTrigger)
                    }
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(rowHighlighted ? Color(.systemFill) : Color(.tertiarySystemGroupedBackground))
        )
        .overlay {
            if currentStep == 1 {
                TapDotView(trigger: rowTapTrigger)
            }
        }
        .padding(.horizontal, 12)
    }

    private var rowTitle: String {
        switch currentStep {
        case 1: "Keyboards"
        case 2: "Flint"
        default: "Allow Full Access"
        }
    }

    private var permissionAlertCard: some View {
        VStack(spacing: 0) {
            Text("Allow Full Access for “Flint”?")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .padding(.vertical, 10)
                .padding(.horizontal, 12)

            Divider()

            HStack(spacing: 0) {
                Text("Don't Allow")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 34)

                Divider()
                    .frame(height: 34)

                Text("Allow")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(AppTheme.accent)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .overlay {
                        TapDotView(trigger: allowTapTrigger)
                    }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(.systemBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 0.75)
        )
    }

    private func stepBadge(number: Int, isDone: Bool, isActive: Bool = false) -> some View {
        ZStack {
            Circle()
                .fill(isDone ? AppTheme.accent : Color(.tertiarySystemFill))
                .frame(width: 22, height: 22)

            if isDone {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(FlintTheme.onAccent)
            } else {
                Text("\(number)")
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(isActive ? .primary : .secondary)
            }
        }
        .animation(AppTheme.quickSpring, value: isDone)
    }

    private func drawnSwitch(isOn: Bool) -> some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(isOn ? Color(.systemGreen) : Color(.systemFill))
                .frame(width: 51, height: 31)
            Circle()
                .fill(Color.white)
                .frame(width: 27, height: 27)
                .padding(2)
        }
        .animation(AppTheme.quickSpring, value: isOn)
    }

    private func applyFrozenFullAccessFrame() {
        completedSteps = [1, 2]
        currentStep = 3
        rowVisible = true
        switchOn = true
        showAlert = true
    }

    @MainActor
    private func runLoop() async {
        while !Task.isCancelled {
            if mode == .fullAccessOnly {
                // Play only step 3 (3.2 s to 5.4 s of the timeline, on repeat), steps 1 & 2 already checked.
                completedSteps = [1, 2]
                currentStep = 3
                switchOn = false
                showAlert = false
                rowHighlighted = false
                withAnimation(.easeInOut(duration: 0.2)) {
                    rowVisible = true
                }

                // 3.2 -> 3.9 (0.7 s)
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled else { break }

                switchTapTrigger += 1
                withAnimation(AppTheme.quickSpring) {
                    switchOn = true
                }

                // 3.9 -> 4.4 (0.5 s)
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { break }

                withAnimation(AppTheme.spring) {
                    showAlert = true
                }

                // 4.4 -> 4.9 (0.5 s)
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { break }

                allowTapTrigger += 1
                completedSteps = [1, 2, 3]

                // 4.9 -> 5.4 (0.5 s)
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { break }

                continue
            }

            // Full 6.0 s loop for .allSteps
            // 0.0 to 1.6: Title "Flint", Row "Keyboards" + chevron, Step 1.
            completedSteps = []
            currentStep = 1
            switchOn = false
            showAlert = false
            rowHighlighted = false
            withAnimation(.easeInOut(duration: 0.2)) {
                rowVisible = true
            }

            // 0.0 -> 0.7
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { break }

            // 0.7: Tap dot on row; row background flashes Color(.systemFill) for 0.15 s
            rowTapTrigger += 1
            withAnimation(.easeOut(duration: 0.08)) {
                rowHighlighted = true
            }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { break }
            withAnimation(.easeOut(duration: 0.12)) {
                rowHighlighted = false
            }
            completedSteps.insert(1)

            // 0.85 -> 1.6 (0.75 s)
            try? await Task.sleep(for: .milliseconds(750))
            guard !Task.isCancelled else { break }

            // 1.6 to 3.2: Title "Keyboards", Row "Flint" with switch off, Step 2.
            switchOn = false
            withAnimation(.easeInOut(duration: 0.2)) {
                currentStep = 2
            }

            // 1.6 -> 2.3 (0.7 s)
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { break }

            // 2.3: Tap dot on switch; knob slides on quickSpring, track turns green
            switchTapTrigger += 1
            withAnimation(AppTheme.quickSpring) {
                switchOn = true
            }
            completedSteps.insert(2)

            // 2.3 -> 3.2 (0.9 s)
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { break }

            // 3.2 to 5.4: Title "Keyboards", Row "Allow Full Access" with switch off, Step 3.
            switchOn = false
            withAnimation(.easeInOut(duration: 0.2)) {
                currentStep = 3
            }

            // 3.2 -> 3.9 (0.7 s)
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { break }

            // 3.9: Tap dot; switch turns on
            switchTapTrigger += 1
            withAnimation(AppTheme.quickSpring) {
                switchOn = true
            }

            // 3.9 -> 4.4 (0.5 s)
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { break }

            // 4.4: Small alert slides up over lower half
            withAnimation(AppTheme.spring) {
                showAlert = true
            }

            // 4.4 -> 4.9 (0.5 s)
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { break }

            // 4.9: Tap dot on Allow
            allowTapTrigger += 1
            completedSteps.insert(3)

            // 4.9 -> 5.4 (0.5 s)
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { break }

            // 5.4 to 6.0: Alert and row fade out; restart
            withAnimation(.easeOut(duration: 0.25)) {
                showAlert = false
                rowVisible = false
            }
            try? await Task.sleep(for: .milliseconds(600))
        }
    }
}

// MARK: - Screen 3: Try It

private enum TryItState: Equatable {
    case wrongKeyboard   // A
    case flintUp         // B
    case screenOpen      // C
    case replyWritten    // D
    case sent            // E
    case fullAccessOff   // F
}

private struct TryItScreen: View {
    @Bindable var status: KeyboardSetupStatus
    var stateOverride: TryStateOverride? = nil
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private static let initialDraft = "dinner saturday?"

    @State private var appeared: Bool = false
    @State private var tryState: TryItState = .wrongKeyboard
    @State private var text: String = TryItScreen.initialDraft
    @State private var isFieldFocused: Bool = false
    @State private var isFieldUsingFlint: Bool = false
    @State private var flintBecameActiveAt: Date? = nil
    @State private var keyboardHeight: CGFloat = 0
    @State private var isStuckInA: Bool = false
    @State private var sentMessage: String? = nil

    private var isFrozen: Bool {
        stateOverride != nil
    }

    private var isReplyWritten: Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed != Self.initialDraft && trimmed.count > 20
    }

    private var canSend: Bool {
        if stateOverride == .d { return true }
        return isReplyWritten && tryState != .sent
    }

    var body: some View {
        GeometryReader { space in
            // Keep the same UITextView mounted as the keyboard expands.
            let compact = space.size.height < 260 && tryState != .fullAccessOff
            let inlinePointer = space.size.height < 225 && tryState == .replyWritten
            VStack(spacing: 0) {
                headerCopy
                    .dynamicTypeSize(...(compact ? .xLarge : .accessibility3))
                    .padding(.horizontal, 20)
                    .padding(.top, compact ? 4 : 12)
                    .overlay(alignment: .topTrailing) {
                        if inlinePointer {
                            TryItPointerCapsule(kind: .sendArrow, isFrozen: isFrozen)
                                .padding(.trailing, 10)
                        }
                    }
                    .onboardingEntrance(index: 0, appeared: appeared, isFrozen: isFrozen)

                if tryState == .fullAccessOff {
                    fullAccessRecoveryBody
                        .transition(.opacity)
                } else {
                    interactiveComposerBody(pointer: inlinePointer ? nil : currentPointer)
                        .transition(.opacity)
                }
            }
            .frame(width: space.size.width, height: space.size.height)
        }
        .animation(.easeInOut(duration: 0.2), value: tryState)
        .onChange(of: tryState) { _, state in
            guard !isFrozen, UIAccessibility.isVoiceOverRunning else { return }
            let announcement = state == .sent ? "Message sent" : headlineText
            UIAccessibility.post(notification: .announcement, argument: announcement)
        }
        .onAppear {
            appeared = true
            applyInitialState()
        }
        .task(id: scenePhase == .active && tryState != .sent) {
            guard !isFrozen, scenePhase == .active, tryState != .sent else { return }
            // Renew during long practice sessions, but allow expiry after a crash.
            while !Task.isCancelled {
                status.beginOnboardingPractice()
                try? await Task.sleep(for: .seconds(540))
            }
        }
        .onDisappear {
            if !isFrozen { status.endOnboardingPractice() }
        }
        .task(id: scenePhase == .active) {
            guard !isFrozen, scenePhase == .active, tryState != .sent else { return }
            if tryState == .fullAccessOff {
                tryState = .wrongKeyboard
                isFieldUsingFlint = false
                flintBecameActiveAt = nil
            }
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, tryState != .sent, tryState != .fullAccessOff else { return }
            isFieldFocused = true
        }
        .task(id: tryState == .sent) {
            guard !isFrozen, tryState == .sent else { return }
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            onFinish()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            updateKeyboardHeight(from: note)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardHeight = 0
            evaluateState()
        }
        .onChange(of: text) { _, _ in
            evaluateState()
        }
        .onChange(of: status.lastSeenFullAccess) { _, _ in
            evaluateState()
        }
        .onChange(of: isFieldUsingFlint) { _, active in
            flintBecameActiveAt = active ? Date() : nil
            evaluateState()
        }
        // One deadline per switch. The parent already polls while active.
        .task(id: scenePhase == .active ? flintBecameActiveAt : nil) {
            guard !isFrozen, scenePhase == .active, let switched = flintBecameActiveAt else { return }
            try? await Task.sleep(for: .seconds(max(0, 1.5 + switched.timeIntervalSinceNow)))
            guard !Task.isCancelled, switched == flintBecameActiveAt else { return }
            status.refresh()
            evaluateState()
        }
        // Stuck in state A for 20 s -> show emoji key hint.
        .task(id: tryState == .wrongKeyboard && scenePhase == .active && isFieldFocused) {
            guard !isFrozen, scenePhase == .active, isFieldFocused, tryState == .wrongKeyboard else {
                isStuckInA = false
                return
            }
            isStuckInA = false
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled, tryState == .wrongKeyboard else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                isStuckInA = true
            }
        }
    }

    // MARK: - Header Copy (Cross-fades in 0.2 s)

    @ViewBuilder
    private var headerCopy: some View {
        VStack(spacing: 8) {
            if let headline = headlineText {
                Text(headline)
                    .font(.title.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                    .tracking(-0.4)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .id("h-\(headline)")
                    .transition(.opacity)
            }

            if let subline = sublineTextView {
                subline
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .id("s-\(sublineIdentity)")
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 0.2), value: headlineText)
        .animation(.easeInOut(duration: 0.2), value: sublineIdentity)
    }

    private var headlineText: String? {
        switch tryState {
        case .wrongKeyboard: "Switch to Flint"
        case .flintUp: "Tap the spark"
        case .screenOpen: "Pick a place"
        case .replyWritten: "Now press send"
        case .sent: nil
        case .fullAccessOff: "One switch left"
        }
    }

    private var sublineIdentity: String {
        switch tryState {
        case .wrongKeyboard: isStuckInA ? "a-stuck" : "a"
        case .replyWritten: "d"
        case .fullAccessOff: "f"
        default: "none"
        }
    }

    private var sublineTextView: Text? {
        switch tryState {
        case .wrongKeyboard:
            if isStuckInA {
                return Text("No globe? Hold the emoji key, then pick Flint.")
            }
            return Text("Tap \(Image(systemName: "globe")) until the spark appears.")
        case .replyWritten:
            return Text("You press send. Flint never does.")
        case .fullAccessOff:
            return Text("Turn on Allow Full Access.")
        case .flintUp, .screenOpen, .sent:
            return nil
        }
    }

    // MARK: - States A–E Body (Thread + Pointer + Composer)

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private func interactiveComposerBody(pointer: PointerConfig?) -> some View {
        GeometryReader { geo in
            let showIncomingBubble = geo.size.height >= (dynamicTypeSize.isAccessibilitySize ? 350 : 220)
            let compact = geo.size.height < 150
            let pointerHeight: CGFloat = pointer == nil ? 0 : 38

            VStack(spacing: 0) {
                Spacer(minLength: 0)

                // Thread area (incoming Riya bubble + outgoing sent reply)
                if showIncomingBubble || sentMessage != nil {
                    VStack(alignment: .leading, spacing: 10) {
                        if showIncomingBubble {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Riya")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 4)

                                Text(Self.initialDraft)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(
                                        incomingBubbleShape
                                            .fill(Color(.secondarySystemGroupedBackground))
                                    )
                                    .overlay(
                                        incomingBubbleShape
                                            .strokeBorder(Color(.separator).opacity(0.35), lineWidth: 0.75)
                                    )
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if let reply = sentMessage {
                            HStack {
                                Spacer(minLength: 44)
                                ChatBubbleBody(text: reply, isOutgoing: true)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(
                                        outgoingBubbleShape
                                            .fill(AppTheme.outgoingBubbleFill)
                                    )
                                    .overlay(
                                        outgoingBubbleShape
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
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                    .onboardingEntrance(index: 1, appeared: appeared, isFrozen: isFrozen)
                }

                // Bobbing pointer capsule 8 pt above composer
                if let pointer {
                    HStack {
                        if pointer.alignment == .trailing {
                            Spacer(minLength: 0)
                        }
                        TryItPointerCapsule(kind: pointer.kind, isFrozen: isFrozen)
                        if pointer.alignment == .leading {
                            Spacer(minLength: 0)
                        }
                    }
                    .padding(.horizontal, pointer.horizontalPadding)
                    .padding(.bottom, 8)
                    .transition(.opacity)
                }

                // Composer bar directly above keyboard (PlaygroundView composer without spark button)
                if tryState != .sent {
                    composerBar(maxFieldHeight: geo.size.height - pointerHeight - (compact ? 8 : 20))
                        .padding(.vertical, compact ? 4 : 10)
                        .onboardingEntrance(index: 2, appeared: appeared, isFrozen: isFrozen)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
    }

    private func composerBar(maxFieldHeight: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            ZStack(alignment: .leading) {
                if text.isEmpty {
                    Text("Message")
                        .font(.body)
                        .foregroundStyle(Color(.placeholderText))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .allowsHitTesting(false)
                }

                TryItTextView(
                    maxFieldHeight: maxFieldHeight,
                    text: $text,
                    isFocused: $isFieldFocused,
                    onInputModeChanged: { mode in
                        isFieldUsingFlint = mode.map(status.modeMatchesFlint) ?? false
                    }
                )
            }
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 0.75)
            )

            Button {
                handleSend()
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(canSend ? FlintTheme.onAccent : Color(.tertiaryLabel))
                    .frame(width: 38, height: 38)
                    .background(
                        Circle().fill(canSend ? AppTheme.accent : Color(.tertiarySystemGroupedBackground))
                    )
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(FlintPressButtonStyle(pressedScale: 0.94))
            .disabled(!canSend)
            .accessibilityLabel("Send message")
        }
        .padding(.horizontal, 14)
        .background(Color(.systemBackground))
    }

    // MARK: - State F Body (Full Access Is Off)

    private var fullAccessRecoveryBody: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 16)

            SettingsGuideView(mode: .fullAccessOnly, isFrozen: isFrozen)
                .frame(maxHeight: 216)
                .onboardingEntrance(index: 1, appeared: appeared, isFrozen: isFrozen)

            Spacer(minLength: 16)

            Text(onboardingPrivacyCopy)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(6)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, 24)
                .layoutPriority(1)
                .padding(.bottom, 12)

            OnboardingPrimaryButton(title: "Open Settings") {
                status.openKeyboardSettings(fromOnboarding: true)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
    }

    // MARK: - Pointer Configuration

    private struct PointerConfig {
        let kind: TryItPointerKind
        let alignment: HorizontalAlignment
        let horizontalPadding: CGFloat
    }

    private var currentPointer: PointerConfig? {
        switch tryState {
        case .wrongKeyboard:
            return PointerConfig(kind: .globe, alignment: .leading, horizontalPadding: 20)
        case .flintUp:
            return PointerConfig(kind: .spark, alignment: .trailing, horizontalPadding: 20)
        case .replyWritten:
            return PointerConfig(kind: .sendArrow, alignment: .trailing, horizontalPadding: 14)
        case .screenOpen, .sent, .fullAccessOff:
            return nil
        }
    }

    private var incomingBubbleShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 6,
            bottomLeadingRadius: 18,
            bottomTrailingRadius: 18,
            topTrailingRadius: 18,
            style: .continuous
        )
    }

    private var outgoingBubbleShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 18,
            bottomLeadingRadius: 18,
            bottomTrailingRadius: 6,
            topTrailingRadius: 18,
            style: .continuous
        )
    }

    // MARK: - State Machine & Actions

    private func applyInitialState() {
        guard let stateOverride else { return }
        switch stateOverride {
        case .a: tryState = .wrongKeyboard
        case .b: tryState = .flintUp
        case .c: tryState = .screenOpen
        case .d:
            tryState = .replyWritten
            text = LiveKeyboardDemoView.fallbackReply
        case .f: tryState = .fullAccessOff
        }
    }

    private func updateKeyboardHeight(from note: Notification) {
        guard let endFrame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        let screenHeight = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.screen.bounds.height }
            .first ?? UIScreen.main.bounds.height
        let visibleHeight = max(0, screenHeight - endFrame.origin.y)
        keyboardHeight = visibleHeight
        evaluateState()
    }

    private func evaluateState() {
        guard !isFrozen else { return }
        guard tryState != .sent else { return }
        if tryState == .fullAccessOff { return }

        if isReplyWritten {
            tryState = .replyWritten
            return
        }

        if isFieldUsingFlint, let switchedAt = flintBecameActiveAt {
            if let lastHeartbeat = status.lastSeenFullAccess,
               lastHeartbeat >= switchedAt.addingTimeInterval(-1.0) {
                tryState = keyboardHeight >= 380 ? .screenOpen : .flintUp
            } else if scenePhase == .active, Date().timeIntervalSince(switchedAt) >= 1.5 {
                isFieldFocused = false
                isFieldUsingFlint = false
                tryState = .fullAccessOff
            } else {
                tryState = .wrongKeyboard
            }
            return
        }

        tryState = .wrongKeyboard
    }

    private func handleSend() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isFrozen, canSend else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        status.endOnboardingPractice()

        isFieldFocused = false
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : AppTheme.spring) {
            sentMessage = trimmed
            text = ""
            tryState = .sent
        }
        FlintHaptics.success()
    }
}

// MARK: - Screen 3 Bobbing Pointer Capsule

private enum TryItPointerKind {
    case globe
    case spark
    case sendArrow
}

private struct TryItPointerCapsule: View {
    let kind: TryItPointerKind
    let isFrozen: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bobDown: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            switch kind {
            case .globe:
                Image(systemName: "globe")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
            case .spark:
                AppSparkMark(size: 13, color: AppTheme.accent)
            case .sendArrow:
                Image(systemName: "arrow.up")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AppTheme.accent)
            }

            Image(systemName: "arrow.down")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(
            Capsule()
                .fill(Color(.secondarySystemGroupedBackground))
        )
        .overlay(
            Capsule()
                .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 0.75)
        )
        .offset(y: (reduceMotion || isFrozen) ? 0 : (bobDown ? 4 : 0))
        .onChange(of: reduceMotion, initial: true) { _, reduced in
            guard !isFrozen else { return }
            if reduced {
                bobDown = false
            } else {
                withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                    bobDown = true
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - UIKit TextView Wrapper (Exposes Live `textInputMode`, 1–4 Lines Self-Sizing)

private struct TryItTextView: UIViewRepresentable {
    let maxFieldHeight: CGFloat
    @Binding var text: String
    @Binding var isFocused: Bool
    let onInputModeChanged: (UITextInputMode?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.delegate = context.coordinator
        textView.font = UIFont.preferredFont(forTextStyle: .body)
        textView.adjustsFontForContentSizeCategory = true
        // The practice reply contains venue names that iOS may flag or replace.
        textView.spellCheckingType = .no
        textView.autocorrectionType = .no
        textView.backgroundColor = .clear
        textView.textColor = .label
        textView.tintColor = UIColor(AppTheme.accent)
        textView.alwaysBounceVertical = false
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainerInset = UIEdgeInsets(top: 9, left: 14, bottom: 9, right: 14)
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textView.text = text
        textView.accessibilityLabel = "Reply"

        context.coordinator.textView = textView
        context.coordinator.observeInputMode()
        return textView
    }

    static func dismantleUIView(_ uiView: UITextView, coordinator: Coordinator) {
        uiView.delegate = nil
        uiView.resignFirstResponder()
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        context.coordinator.parent = self

        if uiView.text != text {
            uiView.text = text
            let end = (text as NSString).length
            uiView.selectedRange = NSRange(location: end, length: 0)
            uiView.invalidateIntrinsicContentSize()
        }

        if isFocused && !uiView.isFirstResponder {
            DispatchQueue.main.async {
                if context.coordinator.parent.isFocused, uiView.window != nil, !uiView.isFirstResponder {
                    uiView.becomeFirstResponder()
                    let end = (uiView.text as NSString).length
                    uiView.selectedRange = NSRange(location: end, length: 0)
                    context.coordinator.reportInputMode()
                }
            }
        } else if !isFocused && uiView.isFirstResponder {
            DispatchQueue.main.async {
                if !context.coordinator.parent.isFocused, uiView.isFirstResponder {
                    uiView.resignFirstResponder()
                }
            }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? uiView.bounds.width
        guard width > 0 else { return nil }

        let font = uiView.font ?? UIFont.preferredFont(forTextStyle: .body)
        let insets = uiView.textContainerInset
        let lineHeight = font.lineHeight
        let minHeight = ceil(lineHeight + insets.top + insets.bottom)
        let lines = max(1, min(4, floor((maxFieldHeight - insets.top - insets.bottom) / lineHeight)))
        let maxHeight = ceil(lineHeight * lines + insets.top + insets.bottom)

        let fitting = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        let clamped = min(max(fitting.height, minHeight), maxHeight)
        return CGSize(width: width, height: clamped)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: TryItTextView
        weak var textView: UITextView?
        private var inputModeObserver: NSObjectProtocol?

        init(_ parent: TryItTextView) {
            self.parent = parent
        }

        deinit {
            if let observer = inputModeObserver {
                NotificationCenter.default.removeObserver(observer)
            }
        }

        func observeInputMode() {
            inputModeObserver = NotificationCenter.default.addObserver(
                forName: UITextInputMode.currentInputModeDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.reportInputMode()
            }
        }

        func reportInputMode() {
            guard let textView, textView.isFirstResponder else { return }
            parent.onInputModeChanged(textView.textInputMode)
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            if !parent.isFocused {
                parent.isFocused = true
            }
            let end = (textView.text as NSString).length
            textView.selectedRange = NSRange(location: end, length: 0)
            reportInputMode()
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            parent.onInputModeChanged(nil)
            if parent.isFocused {
                parent.isFocused = false
            }
        }

        func textViewDidChange(_ textView: UITextView) {
            textView.invalidateIntrinsicContentSize()
            if parent.text != textView.text {
                parent.text = textView.text ?? ""
            }
            reportInputMode()
        }
    }
}
