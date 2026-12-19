import FlintKit
import Foundation
import Observation
import SwiftUI

/// Bundled instant starters shown in the spark bar when draft is empty and nothing is copied.
/// Delegates to Engine's `FlintStarters` once landed; falls back to identical local OpenUI programs until then.
enum KeyboardStarter: String, CaseIterable, Identifiable {
    case late
    case when
    case split

    var id: String { rawValue }

    var label: String {
        switch self {
        case .late: return "Late"
        case .when: return "When"
        case .split: return "Split"
        }
    }

    var card: FlintCard {
        let engineCard: FlintCard
        switch self {
        case .late: engineCard = FlintStarters.late
        case .when: engineCard = FlintStarters.when
        case .split: engineCard = FlintStarters.split
        }
        if !engineCard.program.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return engineCard
        }
        return fallbackCard
    }

    private var fallbackCard: FlintCard {
        switch self {
        case .late:
            return FlintCard(
                title: "Running late",
                subtitle: "Quick heads-up",
                program: #"""
                root = Screen("Running late", [minsRow, reasonRow, reply])
                $mins = "10"
                $reason = "none"

                minsRow = Choices(["5", "10", "15", "20"], $mins, false, "Minutes")
                reasonRow = Choices(["none", "traffic", "cab", "wrapping up"], $reason, false, "Reason")
                reply = Reply(
                  "running " + $mins + " late" + ($reason == "none" ? ", sorry" : " (" + $reason + "), sorry"),
                  "Insert",
                  "Running late",
                  $mins + " min"
                )
                """#,
                stateJSON: "{}"
            )
        case .when:
            return FlintCard(
                title: "When I'm free",
                subtitle: "Pick days and time",
                program: #"""
                root = Screen("When I'm free", [daysRow, timeRow, reply])
                $days = ["thu", "sat"]
                $after = "7"

                daysRow = Choices(["thu", "fri", "sat", "sun"], $days, true, "Days")
                timeRow = Choices(["6", "7", "8", "9"], $after, false, "After")
                reply = Reply(
                  "i can do " + @Join($days, " or ") + " after " + $after,
                  "Insert",
                  "When I'm free",
                  @Join($days, ", ") + " after " + $after
                )
                """#,
                stateJSON: "{}"
            )
        case .split:
            return FlintCard(
                title: "Quick split",
                subtitle: "Equal split",
                program: #"""
                root = Screen("Quick split", [amountStep, peopleStep, reply])
                $amount = 4800
                $people = 4

                amountStep = Stepper("Total (₹)", $amount, 200, 50000, 200, "")
                peopleStep = Stepper("People", $people, 2, 12, 1, "people")
                reply = Reply(
                  @FormatPrice($amount / $people, "₹") + " each",
                  "Insert",
                  "Quick split",
                  @FormatPrice($amount, "₹") + " ÷ " + $people
                )
                """#,
                stateJSON: "{}"
            )
        }
    }
}

/// Shared observable state bridging `KeyboardViewController` to `SparkBarView` and `ExpandedFlintView`.
@MainActor
@Observable
final class KeyboardChromeModel {
    private static let appGroupSuite = "group.dev.aniruddhdubge.flint"
    private static let privacyLineSeenKey = "flint.keyboard.didSeePrivacyLine"

    var hasFullAccess: Bool = false
    var isDark: Bool = false
    var isExpanded: Bool = false

    /// Draft currently visible in the host text field.
    var suggestions: [KeyboardSuggestion] = []
    var draftPreview: String = ""
    /// Metadata-only flag (`UIPasteboard.general.hasStrings`). Never reads string until tapped.
    var pasteboardHasStrings: Bool = false
    /// Populated only after explicit user tap on the Copied chip.
    var quotedText: String? = nil

    // MARK: - First-Run Privacy Line

    var showFirstRunPrivacyLine: Bool

    // MARK: - Strike Choreography (Moment 1)

    /// True while the 0.00 -> 0.55s strike choreography is actively running.
    var isStriking: Bool = false
    /// 0...1 sweep of the 2pt orange line under the quoted draft (0.00 -> 0.25s).
    /// Also masks the draft text so letters behind the line drop to tertiary grey.
    var strikeDraftProgress: CGFloat = 0
    /// Passed to `FlintCanvas.flintStrikeProgress(...)` during hand-off (0.20 -> 0.55s),
    /// then set to `nil` at 0.55s so `FlintCanvas` owns the live streaming hairline & retraction.
    var canvasStrikeProgress: CGFloat? = nil

    // MARK: - Live Mirror & 10-Second Undo

    /// True while `LiveMirrorController` is actively mirroring `session.replyText` into the host field.
    /// Passed to `FlintCanvas.flintReplyMirroredLive(...)` so Reply shows `Done` vs `Insert`.
    var isLiveMirrorActive: Bool = true
    /// True for 10 seconds after returning to keys with a mirrored/inserted reply.
    var showUndoChip: Bool = false

    // MARK: - Recents

    var recentCards: [FlintCard] = []
    var showingRecentsStrip: Bool = false

    // MARK: - Session

    var session: FlintSession
    private var sessionReplayMode: Bool

    init() {
        let replay = Self.shouldReplay
        self.sessionReplayMode = replay
        self.session = FlintSession(engine: replay ? .replay() : .live())

        let defaults = UserDefaults(suiteName: Self.appGroupSuite) ?? .standard
        self.showFirstRunPrivacyLine = !defaults.bool(forKey: Self.privacyLineSeenKey)
    }

    func markPrivacyLineSeen() {
        guard showFirstRunPrivacyLine else { return }
        showFirstRunPrivacyLine = false
        let defaults = UserDefaults(suiteName: Self.appGroupSuite) ?? .standard
        defaults.set(true, forKey: Self.privacyLineSeenKey)
    }

    func refreshRecents() {
        let cards = hasFullAccess ? FlintRecents.cards : []
        if recentCards != cards {
            recentCards = cards
        }
        if cards.isEmpty && showingRecentsStrip {
            showingRecentsStrip = false
        }
    }

    // The host can start or finish practice while this extension stays resident.
    private static var shouldReplay: Bool {
        let until = UserDefaults(suiteName: appGroupSuite)?.object(forKey: "flint.onboarding.practiceUntil") as? Date
        return (until ?? .distantPast) > Date() || FlintSettings.replayMode
    }

    func ensureSessionMatchesSettings() {
        let replay = Self.shouldReplay
        if replay != sessionReplayMode {
            session.cancel()
            sessionReplayMode = replay
            session = FlintSession(engine: replay ? .replay() : .live())
        }
    }

    /// True status text for the expanded top bar (never "Thinking").
    var topBarStatusLine: String {
        let liveStatus = session.statusLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if !liveStatus.isEmpty {
            return liveStatus
        }

        switch session.phase {
        case .thinking:
            let place = FlintSettings.placeLabel
                .split(separator: ",")
                .first
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            if !place.isEmpty {
                return "Looking near \(place)"
            }
            return "Preparing request"
        case .streaming:
            return "Building your screen"
        case .done, .idle:
            return shortTitle
        case .failed:
            return "Couldn't reach Flint"
        }
    }

    var shortTitle: String {
        let req = session.request.trimmingCharacters(in: .whitespacesAndNewlines)
        if !req.isEmpty, req.lowercased() != "reply to this" {
            return req
        }
        if let q = quotedText?.trimmingCharacters(in: .whitespacesAndNewlines), !q.isEmpty {
            return q
        }
        return "Flint"
    }
}
