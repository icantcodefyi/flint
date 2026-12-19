import FlintKit
import SwiftUI
import UIKit

@main
struct FlintApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("flint.hasCompletedOnboarding") private var hasCompletedOnboarding: Bool = false

    @State private var keyboardStatus = KeyboardSetupStatus()
    @State private var showSetupSheet: Bool = false

    private let launchScreenOverride: String?

    init() {
        FlintSettings.seedFromInfoPlistIfNeeded()
        FlintLaneAdapter.installToolsIfNeeded()
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-flint-screen"), args.indices.contains(index + 1) {
            self.launchScreenOverride = args[index + 1]
        } else {
            self.launchScreenOverride = nil
        }
    }

    var body: some Scene {
        WindowGroup {
            rootContent
                .tint(AppTheme.accent)
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        keyboardStatus.refresh()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UITextInputMode.currentInputModeDidChangeNotification)) { _ in
                    keyboardStatus.refresh()
                }
                .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
                    keyboardStatus.refresh()
                }
                .fullScreenCover(isPresented: $showSetupSheet) {
                    OnboardingFlowView(status: keyboardStatus, initialStep: .setup) {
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
        case "onboarding":
            OnboardingFlowView(status: keyboardStatus, initialStep: .welcome) {
                hasCompletedOnboarding = true
            }
        case "setup":
            OnboardingFlowView(status: keyboardStatus, initialStep: .setup) {
                hasCompletedOnboarding = true
            }
        case "tryit":
            OnboardingFlowView(status: keyboardStatus, initialStep: .tryIt) {
                hasCompletedOnboarding = true
            }
        case "playground":
            PlaygroundView(status: keyboardStatus, onOpenSetup: { showSetupSheet = true })
        case "settings":
            PlaygroundView(status: keyboardStatus, onOpenSetup: { showSetupSheet = true }, startWithSettings: true)
        case "gallery":
            PlaygroundView(status: keyboardStatus, onOpenSetup: { showSetupSheet = true }, startWithGallery: true)
        default:
            if hasCompletedOnboarding {
                PlaygroundView(status: keyboardStatus, onOpenSetup: { showSetupSheet = true })
            } else {
                OnboardingFlowView(status: keyboardStatus, initialStep: .welcome) {
                    withAnimation(AppTheme.spring) {
                        hasCompletedOnboarding = true
                    }
                }
            }
        }
    }
}
