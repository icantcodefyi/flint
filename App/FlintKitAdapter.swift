import FlintKit
import Observation
import SwiftUI
import UIKit

// MARK: - Design Tokens (Aligned with FlintTheme from FlintKit)

enum AppTheme {
    /// Flint spark orange (#FF5A1F), shared with FlintKit.
    static let accent = FlintTheme.accent

    /// Critically damped Apple springs (no gratuitous bounce).
    static let spring = Animation.spring(response: 0.30, dampingFraction: 1.0)
    static let quickSpring = Animation.spring(response: 0.22, dampingFraction: 1.0)
}

// MARK: - Canonical Brand Spark Mark (from FlintKit / Brand lane)

struct AppSparkMark: View {
    var size: CGFloat = 18
    var color: Color = Brand.spark

    var body: some View {
        SparkMark(insetToVisualBounds: true)
            .fill(color)
            .frame(width: size * SparkMark.visualAspectRatio, height: size)
            .accessibilityHidden(true)
    }
}

// MARK: - Keyboard Enablement & Full Access Detection

@MainActor
@Observable
final class KeyboardSetupStatus {
    static let keyboardBundleID = "dev.aniruddhdubge.flint.keyboard"
    static let appGroupID = "group.dev.aniruddhdubge.flint"
    static let fullAccessKey = "flint.keyboard.lastSeenFullAccess"

    private(set) var isKeyboardEnabled: Bool = false
    private(set) var hasFullAccess: Bool = false
    private(set) var lastSeenFullAccess: Date?
    private(set) var isFlintActiveNow: Bool = false

    init() {
        refresh()
    }

    var isFullyReady: Bool {
        isKeyboardEnabled && hasFullAccess
    }

    func refresh() {
        isKeyboardEnabled = detectKeyboardEnabled()
        let fullAccessDate = readFullAccessTimestamp()
        lastSeenFullAccess = fullAccessDate
        hasFullAccess = fullAccessDate != nil
        isFlintActiveNow = detectCurrentlyActiveKeyboard()
    }

    func openKeyboardSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func detectKeyboardEnabled() -> Bool {
        for mode in UITextInputMode.activeInputModes {
            if modeMatchesFlint(mode) {
                return true
            }
        }
        if let keyboards = UserDefaults.standard.object(forKey: "AppleKeyboards") as? [String],
           keyboards.contains(where: { $0.contains(Self.keyboardBundleID) }) {
            return true
        }
        return false
    }

    private func detectCurrentlyActiveKeyboard() -> Bool {
        guard let active = UITextInputMode.activeInputModes.first else { return false }
        return modeMatchesFlint(active)
    }

    private func modeMatchesFlint(_ mode: UITextInputMode) -> Bool {
        let selector = NSSelectorFromString("identifier")
        if mode.responds(to: selector),
           let identifier = mode.perform(selector)?.takeUnretainedValue() as? String,
           identifier.contains(Self.keyboardBundleID) {
            return true
        }
        return mode.description.contains(Self.keyboardBundleID)
    }

    private func readFullAccessTimestamp() -> Date? {
        guard let defaults = UserDefaults(suiteName: Self.appGroupID),
              let raw = defaults.object(forKey: Self.fullAccessKey) else {
            return nil
        }
        if let date = raw as? Date {
            return date
        }
        if let interval = raw as? TimeInterval, interval > 0 {
            return Date(timeIntervalSince1970: interval)
        }
        if let number = raw as? NSNumber, number.doubleValue > 0 {
            return Date(timeIntervalSince1970: number.doubleValue)
        }
        if let text = raw as? String, !text.isEmpty {
            if let interval = TimeInterval(text), interval > 0 {
                return Date(timeIntervalSince1970: interval)
            }
            return ISO8601DateFormatter().date(from: text) ?? Date()
        }
        return nil
    }
}

// MARK: - Engine & Components Integration

enum FlintLaneAdapter {
    @MainActor
    static func installToolsIfNeeded() {
        if FlintCanvas.toolProviderFactory == nil {
            FlintCanvas.toolProviderFactory = { session in
                FlintTools.provider(for: session)
            }
        }
    }

    /// Creates a session honoring `FlintSettings.replayMode` (or falling back to replay when no API key is configured).
    @MainActor
    static func makePlaygroundSession() -> FlintSession {
        let useReplay = FlintSettings.replayMode || FlintSettings.anthropicKey.isEmpty
        return FlintSession(engine: useReplay ? .replay() : .live())
    }

    /// Creates a replay session for the onboarding live demo.
    @MainActor
    static func makeDemoSession() -> FlintSession {
        FlintSession(engine: .replay())
    }

    /// Opens a Components-lane `FlintFixture` directly into a `FlintSession` so `FlintCanvas`
    /// renders the genuine OpenUI Swift SDK components even if a replay recording isn't matched.
    @MainActor
    static func openFixture(_ fixture: FlintFixture, in session: FlintSession) {
        let card = FlintCard(
            title: fixture.name,
            subtitle: nil,
            program: fixture.program,
            stateJSON: "{}"
        )
        session.open(card)
    }
}

/// Hosts Components lane's `FlintGallery` inside the app's navigation stack.
struct AppGalleryEntryView: View {
    var body: some View {
        FlintGallery()
            .navigationTitle("Component Gallery")
            .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Shared Demo Scenarios (matching BRIEF.md & FlintFixtures)

enum DemoScenario: String, CaseIterable, Identifiable {
    case dinner
    case goaSplit
    case movie
    case airport

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .dinner: "Dinner"
        case .goaSplit: "Goa split"
        case .movie: "Movie"
        case .airport: "Airport"
        }
    }

    var contactName: String {
        switch self {
        case .dinner: "Riya"
        case .goaSplit: "Kabir"
        case .movie: "Meera"
        case .airport: "Dev"
        }
    }

    var contactInitials: String {
        String(contactName.prefix(1))
    }

    var timestamp: String {
        switch self {
        case .dinner: "7:14 PM"
        case .goaSplit: "9:02 PM"
        case .movie: "6:38 PM"
        case .airport: "5:45 PM"
        }
    }

    var friendMessage: String {
        fixture.prompt
    }

    var fixture: FlintFixture {
        switch self {
        case .dinner: FlintFixtures.dinnerIndiranagar
        case .goaSplit: FlintFixtures.goaTripSplit
        case .movie: FlintFixtures.movieTonight
        case .airport: FlintFixtures.airportPickup
        }
    }
}
