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
    static let enter = Animation.spring(duration: 0.34, bounce: 0)
    static let exit = Animation.spring(duration: 0.26, bounce: 0)
    static let staggerInterval: TimeInterval = 0.05

    /// Warm light outgoing bubble (`#EEEAE5`) with primary text in light mode;
    /// warm elevated Flint stone (`#2E2C29`) with primary text in dark mode.
    static var outgoingBubbleFill: Color {
        Color(uiColor: UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                return UIColor(red: 46.0 / 255.0, green: 44.0 / 255.0, blue: 41.0 / 255.0, alpha: 1.0)
            }
            return UIColor(red: 238.0 / 255.0, green: 234.0 / 255.0, blue: 229.0 / 255.0, alpha: 1.0)
        })
    }

    /// Outgoing bubble text: adaptive primary ink (dark on light `#EEEAE5`, light on dark `#2E2C29`).
    static let outgoingBubbleText = Color.primary

    /// Subtle hairline border for outgoing bubbles in light and dark modes.
    static var outgoingBubbleStroke: Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(white: 1.0, alpha: 0.08)
                : UIColor(red: 20.0 / 255.0, green: 19.0 / 255.0, blue: 17.0 / 255.0, alpha: 0.06)
        })
    }

    /// Selected chip styling (scenario / starter selector pills), split from bubble fill so labels stay high-contrast.
    static var selectedChipFill: Color {
        Color(uiColor: UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                return UIColor(red: 46.0 / 255.0, green: 44.0 / 255.0, blue: 41.0 / 255.0, alpha: 1.0)
            }
            return UIColor(red: 20.0 / 255.0, green: 19.0 / 255.0, blue: 17.0 / 255.0, alpha: 0.92)
        })
    }

    /// High-contrast label on `selectedChipFill` in both appearances.
    static let selectedChipText = Brand.chalk

    /// Subtle hairline border for selected chips in dark mode.
    static var selectedChipStroke: Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(white: 1.0, alpha: 0.12)
                : UIColor.clear
        })
    }
}

// MARK: - Pressed State Style (Visible in Screen Recordings)

struct FlintPressButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var pressedScale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressedScale : 1.0)
            .opacity(configuration.isPressed ? 0.86 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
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

// MARK: - Link-Chip Message Parsing & View (Never Show Raw URLs)

struct ParsedChatLink: Identifiable, Equatable {
    let id: String
    let url: URL
    let label: String
    let iconName: String
}

enum ChatMessageParser {
    struct Parsed {
        let cleanText: String
        let links: [ParsedChatLink]
    }

    private static let linkDetector: NSDataDetector? = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.link.rawValue
    )

    static func parse(_ raw: String) -> Parsed {
        guard let detector = linkDetector else {
            return Parsed(cleanText: raw, links: [])
        }
        let nsRange = NSRange(raw.startIndex..<raw.endIndex, in: raw)
        let matches = detector.matches(in: raw, options: [], range: nsRange)
        guard !matches.isEmpty else {
            return Parsed(cleanText: raw, links: [])
        }

        var links: [ParsedChatLink] = []
        var stripped = raw
        var seenURLs = Set<String>()

        for match in matches.reversed() {
            guard let url = match.url,
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https",
                  let range = Range(match.range, in: stripped) else { continue }

            stripped.removeSubrange(range)

            if seenURLs.insert(url.absoluteString).inserted {
                let (label, icon) = chipPresentation(for: url)
                links.insert(ParsedChatLink(id: url.absoluteString, url: url, label: label, iconName: icon), at: 0)
            }
        }

        // Clean up extra spaces and orphan dashes left behind after removing URLs
        let cleaned = stripped
            .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+[—–-]\s*$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+([?.!,])"#, with: "$1", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return Parsed(cleanText: cleaned, links: links)
    }

    private static func chipPresentation(for url: URL) -> (String, String) {
        let host = (url.host ?? "").lowercased()
        let path = url.path.lowercased()
        if host.contains("maps.google") || host.contains("maps.app.goo.gl") || host.contains("maps.apple") || path.hasPrefix("/maps") {
            return ("Maps", "map.fill")
        }
        let shortHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        return (shortHost.isEmpty ? "Link" : shortHost, "link")
    }
}

struct ChatBubbleBody: View {
    let text: String
    let isOutgoing: Bool
    var lineLimit: Int? = nil

    @Environment(\.openURL) private var openURL

    var body: some View {
        let parsed = ChatMessageParser.parse(text)
        VStack(alignment: .leading, spacing: 8) {
            if !parsed.cleanText.isEmpty {
                Text(parsed.cleanText)
                    .font(.body)
                    .foregroundStyle(isOutgoing ? AppTheme.outgoingBubbleText : .primary)
                    .lineLimit(lineLimit)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !parsed.links.isEmpty {
                HStack(spacing: 6) {
                    ForEach(parsed.links) { link in
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            openURL(link.url)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: link.iconName)
                                    .font(.caption.weight(.semibold))
                                Text(link.label)
                                    .font(.caption.weight(.semibold))
                                Image(systemName: "arrow.up.right")
                                    .font(.caption2.weight(.semibold))
                                    .opacity(0.7)
                            }
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(Color(.tertiarySystemFill))
                            )
                        }
                        .buttonStyle(FlintPressButtonStyle())
                        .accessibilityLabel(link.label == "Maps" ? "Open Maps" : "Open \(link.label)")
                    }
                }
            }
        }
    }
}

// MARK: - Onboarding Screenshot Overrides

enum SetupStateOverride: String {
    case notAdded
    case added
}

enum TryStateOverride: String {
    case a
    case b
    case c
    case d
    case f
}

// MARK: - Simulated Finger Tap Dot (Shared Between Screen 1 & Screen 2 Loops)

struct TapDotView: View {
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var scale: CGFloat = 0.6
    @State private var opacity: Double = 0

    var body: some View {
        Circle()
            .fill(Color.primary.opacity(0.18))
            .frame(width: 28, height: 28)
            .scaleEffect(reduceMotion ? 1.0 : scale)
            .opacity(reduceMotion ? 0 : opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: trigger) {
                guard trigger > 0, !reduceMotion else {
                    opacity = 0
                    return
                }
                scale = 0.6
                opacity = 1
                withAnimation(.easeOut(duration: 0.12)) {
                    scale = 1.0
                }
                try? await Task.sleep(for: .milliseconds(220)) // 0.12 s grow + 0.10 s hold
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.20)) {
                    opacity = 0
                }
            }
    }
}

// MARK: - Keyboard Enablement & Full Access Detection

@MainActor
@Observable
final class KeyboardSetupStatus {
    static let keyboardBundleID = "dev.aniruddhdubge.flint.keyboard"
    static let appGroupID = "group.dev.aniruddhdubge.flint"
    static let fullAccessKey = "flint.keyboard.lastSeenFullAccess"
    static let practiceUntilKey = "flint.onboarding.practiceUntil"
    nonisolated static let heartbeatDarwinName = "dev.aniruddhdubge.flint.keyboard.heartbeat"

    private(set) var isKeyboardEnabled: Bool = false
    private(set) var hasFullAccess: Bool = false
    private(set) var lastSeenFullAccess: Date?

    init() {
        refresh()
        registerDarwinHeartbeatObserver()
    }

    deinit {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterRemoveObserver(
            center,
            Unmanaged.passUnretained(self).toOpaque(),
            CFNotificationName(Self.heartbeatDarwinName as CFString),
            nil
        )
    }

    var isFullyReady: Bool {
        isKeyboardEnabled && hasFullAccess
    }

    func refresh() {
        isKeyboardEnabled = detectKeyboardEnabled()
        let fullAccessDate = readFullAccessTimestamp()
        lastSeenFullAccess = fullAccessDate
        hasFullAccess = fullAccessDate != nil
    }

    static let resumeKey = "flint.onboarding.returningFromSettings"

    func openKeyboardSettings(fromOnboarding: Bool = false) {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        // Changing Full Access can terminate the containing app in Settings.
        if fromOnboarding { UserDefaults.standard.set(true, forKey: Self.resumeKey) }
        UIApplication.shared.open(url)
    }

    /// Marks onboarding try-it practice mode active in the shared App Group so the keyboard
    /// plays the bundled dinner recording with zero API calls or network traffic.
    func beginOnboardingPractice(duration: TimeInterval = 600) {
        guard let defaults = UserDefaults(suiteName: Self.appGroupID) else { return }
        defaults.set(Date().addingTimeInterval(duration), forKey: Self.practiceUntilKey)
    }

    /// Clears the onboarding practice flag from the shared App Group.
    func endOnboardingPractice() {
        guard let defaults = UserDefaults(suiteName: Self.appGroupID) else { return }
        defaults.removeObject(forKey: Self.practiceUntilKey)
    }

    func modeMatchesFlint(_ mode: UITextInputMode) -> Bool {
        let selector = NSSelectorFromString("identifier")
        if mode.responds(to: selector),
           let identifier = mode.perform(selector)?.takeUnretainedValue() as? String,
           identifier.contains(Self.keyboardBundleID) {
            return true
        }
        return mode.description.contains(Self.keyboardBundleID)
    }

    private func registerDarwinHeartbeatObserver() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(
            center,
            observer,
            { _, observer, _, _, _ in
                guard let observer else { return }
                let status = Unmanaged<KeyboardSetupStatus>.fromOpaque(observer).takeUnretainedValue()
                Task { @MainActor in
                    status.refresh()
                }
            },
            Self.heartbeatDarwinName as CFString,
            nil,
            .deliverImmediately
        )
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
            return ISO8601DateFormatter().date(from: text)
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

    /// Opens an instant bundled starter (`Late`, `When`, `Split`) directly with zero network calls.
    @MainActor
    static func openStarter(_ starter: AppStarter, in session: FlintSession) {
        session.open(starter.card)
    }

    /// Canonical Components-lane fixtures for Round 2 scenarios (used as offline fallback if a replay recording is absent).
    static func fallbackCard(for scenario: DemoScenario) -> FlintCard {
        switch scenario {
        case .dinner:
            return FlintCard(
                title: FlintFixtures.dinnerIndiranagar.name,
                subtitle: nil,
                program: FlintFixtures.dinnerIndiranagar.program,
                stateJSON: "{}"
            )
        case .villaSplit:
            return FlintCard(
                title: FlintFixtures.villaSplit.name,
                subtitle: nil,
                program: FlintFixtures.villaSplit.program,
                stateJSON: "{}"
            )
        case .rainCheck:
            return FlintCard(
                title: FlintFixtures.rainCheck.name,
                subtitle: nil,
                program: FlintFixtures.rainCheck.program,
                stateJSON: "{}"
            )
        case .late:
            return AppStarter.late.card
        }
    }
}

/// Instant bundled starters (zero network, zero wait, drawn by the same native OpenUI renderer).
enum AppStarter: String, CaseIterable, Identifiable {
    case late
    case when
    case split

    var id: String { rawValue }

    var title: String {
        switch self {
        case .late: "Late"
        case .when: "When"
        case .split: "Split"
        }
    }

    var card: FlintCard {
        let engineCard: FlintCard = switch self {
        case .late: FlintStarters.late
        case .when: FlintStarters.when
        case .split: FlintStarters.split
        }
        if !engineCard.program.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return engineCard
        }
        let fixture: FlintFixture = switch self {
        case .late: FlintFixtures.starterLate
        case .when: FlintFixtures.starterWhen
        case .split: FlintFixtures.starterSplit
        }
        return FlintCard(title: fixture.name, subtitle: nil, program: fixture.program, stateJSON: "{}")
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

// MARK: - Round 2 Demo Scenarios (Neutral Names: You, Riya, Dev, Sam)

enum DemoScenario: String, CaseIterable, Identifiable {
    case dinner
    case villaSplit
    case rainCheck
    case late

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .dinner: "Dinner"
        case .villaSplit: "Villa split"
        case .rainCheck: "Rain check"
        case .late: "Late"
        }
    }

    var contactName: String {
        switch self {
        case .dinner: "Riya"
        case .villaSplit: "Dev"
        case .rainCheck: "Sam"
        case .late: "Riya"
        }
    }

    var contactInitials: String {
        String(contactName.prefix(1))
    }

    var timestamp: String {
        switch self {
        case .dinner: "7:14 PM"
        case .villaSplit: "9:02 PM"
        case .rainCheck: "6:18 PM"
        case .late: "8:05 PM"
        }
    }

    var precedingOutgoingMessage: String {
        switch self {
        case .dinner: "Free this weekend if you want to catch up"
        case .villaSplit: "Got the final bill from the villa host"
        case .rainCheck: "Turf has slots open Saturday and Sunday morning"
        case .late: "Left home, traffic on 100ft road"
        }
    }

    var precedingTimestamp: String {
        switch self {
        case .dinner: "7:11 PM"
        case .villaSplit: "8:59 PM"
        case .rainCheck: "6:15 PM"
        case .late: "7:52 PM"
        }
    }

    var friendMessage: String {
        switch self {
        case .dinner:
            "dinner saturday?"
        case .villaSplit:
            "what do i owe for the villa? 18,400 for 2 nights, 4 of us, sam left after night 1"
        case .rainCheck:
            "football sunday 7am?"
        case .late:
            "where are you? we're already inside"
        }
    }

    var isInstantStarter: Bool {
        self == .late
    }
}
