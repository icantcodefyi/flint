import FlintKit
import SwiftUI
import UIKit

@main
struct FlintApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("flint.hasCompletedOnboarding") private var hasCompletedOnboarding: Bool = false
    @AppStorage("flint.hasSeenLaunchIntro") private var hasSeenLaunchIntro: Bool = false

    @State private var keyboardStatus = KeyboardSetupStatus()
    @State private var showSetupSheet: Bool = false
    @State private var isPlayingFirstLaunchIntro: Bool = false

    private let returningFromSettings: Bool
    private let launchScreenOverride: String?
    private let introStageOverride: Int?
    private let setupStateOverride: SetupStateOverride?
    private let tryStateOverride: TryStateOverride?

    init() {
        FlintSettings.seedFromInfoPlistIfNeeded()
        FlintLaneAdapter.installToolsIfNeeded()

        let args = ProcessInfo.processInfo.arguments
        if args.contains("-flint-reset-first-launch") {
            UserDefaults.standard.removeObject(forKey: KeyboardSetupStatus.resumeKey)
            UserDefaults.standard.set(false, forKey: "flint.hasCompletedOnboarding")
            UserDefaults.standard.set(false, forKey: "flint.hasSeenLaunchIntro")
        }

        if let index = args.firstIndex(of: "-flint-screen"), args.indices.contains(index + 1) {
            self.launchScreenOverride = args[index + 1]
        } else {
            self.launchScreenOverride = nil
        }

        if let index = args.firstIndex(of: "-flint-intro-stage"),
           args.indices.contains(index + 1),
           let stage = Int(args[index + 1]) {
            self.introStageOverride = stage
        } else {
            self.introStageOverride = nil
        }

        if let index = args.firstIndex(of: "-flint-setup-state"),
           args.indices.contains(index + 1),
           let override = SetupStateOverride(rawValue: args[index + 1]) {
            self.setupStateOverride = override
        } else {
            self.setupStateOverride = nil
        }

        if let index = args.firstIndex(of: "-flint-try-state"),
           args.indices.contains(index + 1),
           let override = TryStateOverride(rawValue: args[index + 1].lowercased()) {
            self.tryStateOverride = override
        } else {
            self.tryStateOverride = nil
        }

        let seenIntro = UserDefaults.standard.bool(forKey: "flint.hasSeenLaunchIntro")
        let doneOnboarding = UserDefaults.standard.bool(forKey: "flint.hasCompletedOnboarding")
        let resuming = launchScreenOverride == nil && UserDefaults.standard.bool(forKey: KeyboardSetupStatus.resumeKey)
        self.returningFromSettings = resuming
        self._showSetupSheet = State(initialValue: doneOnboarding && resuming)
        self._isPlayingFirstLaunchIntro = State(initialValue: !seenIntro && !doneOnboarding)
    }

    var body: some Scene {
        WindowGroup {
            rootContent
                .tint(AppTheme.accent)
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        keyboardStatus.refresh()
                        UserDefaults.standard.removeObject(forKey: KeyboardSetupStatus.resumeKey)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UITextInputMode.currentInputModeDidChangeNotification)) { _ in
                    keyboardStatus.refresh()
                }
                .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
                    keyboardStatus.refresh()
                }
                .fullScreenCover(isPresented: $showSetupSheet) {
                    OnboardingFlowView(
                        status: keyboardStatus,
                        initialStep: keyboardStatus.isKeyboardEnabled ? .tryIt : .setup
                    ) {
                        hasCompletedOnboarding = true
                        showSetupSheet = false
                    }
                    .tint(AppTheme.accent)
                }
        }
    }

    @ViewBuilder
    private var rootContent: some View {
        switch launchScreenOverride {
        case "launch":
            ZStack {
                Color("LaunchBackground")
                Image("LaunchMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 96)
            }
            .ignoresSafeArea()
        case "intro":
            LaunchIntroView(frozenStage: introStageOverride) {
                hasSeenLaunchIntro = true
            }
        case "onboarding":
            OnboardingFlowView(
                status: keyboardStatus,
                initialStep: .welcome,
                setupStateOverride: setupStateOverride,
                tryStateOverride: tryStateOverride
            ) {
                hasCompletedOnboarding = true
            }
        case "setup":
            OnboardingFlowView(
                status: keyboardStatus,
                initialStep: .setup,
                setupStateOverride: setupStateOverride,
                tryStateOverride: tryStateOverride
            ) {
                hasCompletedOnboarding = true
            }
        case "tryit":
            OnboardingFlowView(
                status: keyboardStatus,
                initialStep: .tryIt,
                setupStateOverride: setupStateOverride,
                tryStateOverride: tryStateOverride
            ) {
                hasCompletedOnboarding = true
            }
        case "playground":
            PlaygroundView(status: keyboardStatus, onOpenSetup: { showSetupSheet = true })
        case "settings":
            PlaygroundView(status: keyboardStatus, onOpenSetup: { showSetupSheet = true }, startWithSettings: true)
        case "gallery":
            PlaygroundView(status: keyboardStatus, onOpenSetup: { showSetupSheet = true }, startWithGallery: true)
        default:
            ZStack {
                if hasCompletedOnboarding {
                    PlaygroundView(status: keyboardStatus, onOpenSetup: { showSetupSheet = true })
                        .transition(.opacity)
                } else {
                    OnboardingFlowView(
                        status: keyboardStatus,
                        initialStep: returningFromSettings ? .setup : .welcome,
                        setupStateOverride: setupStateOverride,
                        tryStateOverride: tryStateOverride
                    ) {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            hasCompletedOnboarding = true
                        }
                    }
                    .transition(.opacity)
                }

                if isPlayingFirstLaunchIntro && !hasCompletedOnboarding {
                    LaunchIntroView {
                        hasSeenLaunchIntro = true
                        withAnimation(.easeOut(duration: 0.24)) {
                            isPlayingFirstLaunchIntro = false
                        }
                    }
                    .transition(.opacity)
                    .zIndex(1)
                }
            }
        }
    }
}
