import OpenUI
import SwiftUI

// MARK: - Public Cross-Lane Integration Types

/// External poll state provided by the Messages surface so `Poll` renders live multi-participant tallies,
/// "2 of 3 voted", `You` marker, sender `Lock` action, and locked plan view without inventing any votes.
public struct FlintPollContext: Sendable, Equatable {
    /// Vote counts per option label cast by OTHER participants (excluding the local user's current `$vote`).
    public var otherVotesByOption: [String: Int]
    /// Total expected participants in the thread (for "2 of 3 voted"). Nil shows "2 voted".
    public var participantCount: Int?
    /// True when the local user is the sender who can lock the poll.
    public var canLock: Bool
    /// Winning choice once locked externally (e.g. from the received message card).
    public var lockedChoice: String?

    public init(
        otherVotesByOption: [String: Int] = [:],
        participantCount: Int? = nil,
        canLock: Bool = false,
        lockedChoice: String? = nil
    ) {
        self.otherVotesByOption = otherVotesByOption
        self.participantCount = participantCount
        self.canLock = canLock
        self.lockedChoice = lockedChoice
    }
}

/// Optional callback invoked when the sender taps `Lock <choice>` inside `Poll`.
public struct FlintPollLockHandler: Sendable {
    let perform: @MainActor @Sendable (String) -> Void
    public init(_ perform: @escaping @MainActor @Sendable (String) -> Void) {
        self.perform = perform
    }
}

// MARK: - Internal Canvas Bridge

/// Internal bridge installed by `FlintCanvas` so `Screen`, `Reply`, `Nudges`, `PlaceRail`, `Split`, and `Poll`
/// coordinate reply text syncing, Send/Done actions, split validity, nudge follow-ups, and external URL opening.
@MainActor
final class FlintCanvasBridge {
    private let onReplyChange: (String) -> Void
    private let onSendRequest: (_ text: String, _ title: String, _ subtitle: String?) -> Void
    private let onOpenExternalURL: (URL) -> Void
    private let onNudgeRequest: (String) -> Void
    private let onSplitValidityChange: (Bool) -> Void
    private let onScreenMounted: () -> Void

    private(set) var screenTitle: String = "Flint"
    private(set) var screenSubtitle: String?
    var surface: FlintSurface = .app
    var contextPlace: String?
    var isQueryLoading: Bool = false

    init(
        onReplyChange: @escaping (String) -> Void,
        onSendRequest: @escaping (_ text: String, _ title: String, _ subtitle: String?) -> Void,
        onOpenExternalURL: @escaping (URL) -> Void,
        onNudgeRequest: @escaping (String) -> Void,
        onSplitValidityChange: @escaping (Bool) -> Void = { _ in },
        onScreenMounted: @escaping () -> Void = {}
    ) {
        self.onReplyChange = onReplyChange
        self.onSendRequest = onSendRequest
        self.onOpenExternalURL = onOpenExternalURL
        self.onNudgeRequest = onNudgeRequest
        self.onSplitValidityChange = onSplitValidityChange
        self.onScreenMounted = onScreenMounted
    }

    func updateScreen(title: String, subtitle: String?) {
        screenTitle = title
        screenSubtitle = subtitle
    }

    func markScreenMounted() {
        onScreenMounted()
    }

    func setSplitValid(_ valid: Bool) {
        onSplitValidityChange(valid)
    }

    func syncReply(_ text: String) {
        onReplyChange(text)
    }

    func send(text: String, cardTitle: String?, cardSubtitle: String?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let title = (cardTitle?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? screenTitle
        let subtitle = cardSubtitle ?? screenSubtitle
        onSendRequest(trimmed, title, subtitle)
    }

    func triggerNudge(_ option: String) {
        let trimmed = option.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onNudgeRequest(trimmed)
    }

    func openURL(_ url: URL) {
        onOpenExternalURL(url)
    }
}

/// Optional selection context passed from `PlaceRail` down to each `PlaceCard`.
struct FlintPlaceRailContext {
    let selectedName: String?
    let select: @MainActor (String) -> Void
}

// MARK: - Environment Keys

private struct FlintCanvasBridgeKey: EnvironmentKey {
    static let defaultValue: FlintCanvasBridge? = nil
}

private struct FlintPlaceRailContextKey: EnvironmentKey {
    static let defaultValue: FlintPlaceRailContext? = nil
}

private struct FlintInsidePinnedDockKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct FlintQueryLoadingKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct FlintSessionReplyTextKey: EnvironmentKey {
    static let defaultValue: String = ""
}

private struct FlintExpectedBodySlotCountKey: EnvironmentKey {
    static let defaultValue: Int = 3
}

private struct FlintSplitInvalidKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct FlintSyncReplyEnabledKey: EnvironmentKey {
    static let defaultValue: Bool = true
}

private struct FlintReserveSourceFooterKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct FlintStrikeProgressKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

private struct FlintReplyMirroredLiveKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct FlintReplyLabelKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

private struct FlintReplyPendingLinkKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct FlintHideStatusLineKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct FlintPollContextKey: EnvironmentKey {
    static let defaultValue: FlintPollContext? = nil
}

private struct FlintPollLockHandlerKey: EnvironmentKey {
    static let defaultValue: FlintPollLockHandler? = nil
}

extension EnvironmentValues {
    var flintBridge: FlintCanvasBridge? {
        get { self[FlintCanvasBridgeKey.self] }
        set { self[FlintCanvasBridgeKey.self] = newValue }
    }

    var flintPlaceRailContext: FlintPlaceRailContext? {
        get { self[FlintPlaceRailContextKey.self] }
        set { self[FlintPlaceRailContextKey.self] = newValue }
    }

    var flintInsidePinnedDock: Bool {
        get { self[FlintInsidePinnedDockKey.self] }
        set { self[FlintInsidePinnedDockKey.self] = newValue }
    }

    var flintQueryLoading: Bool {
        get { self[FlintQueryLoadingKey.self] }
        set { self[FlintQueryLoadingKey.self] = newValue }
    }

    var flintSessionReplyText: String {
        get { self[FlintSessionReplyTextKey.self] }
        set { self[FlintSessionReplyTextKey.self] = newValue }
    }

    var flintExpectedBodySlotCount: Int {
        get { self[FlintExpectedBodySlotCountKey.self] }
        set { self[FlintExpectedBodySlotCountKey.self] = newValue }
    }

    var flintSplitInvalid: Bool {
        get { self[FlintSplitInvalidKey.self] }
        set { self[FlintSplitInvalidKey.self] = newValue }
    }

    var flintSyncReplyEnabled: Bool {
        get { self[FlintSyncReplyEnabledKey.self] }
        set { self[FlintSyncReplyEnabledKey.self] = newValue }
    }

    var flintReserveSourceFooter: Bool {
        get { self[FlintReserveSourceFooterKey.self] }
        set { self[FlintReserveSourceFooterKey.self] = newValue }
    }

    public var flintStrikeProgress: CGFloat? {
        get { self[FlintStrikeProgressKey.self] }
        set { self[FlintStrikeProgressKey.self] = newValue }
    }

    public var flintReplyMirroredLive: Bool {
        get { self[FlintReplyMirroredLiveKey.self] }
        set { self[FlintReplyMirroredLiveKey.self] = newValue }
    }

    public var flintReplyLabel: String? {
        get { self[FlintReplyLabelKey.self] }
        set { self[FlintReplyLabelKey.self] = newValue }
    }

    public var flintReplyPendingLink: Bool {
        get { self[FlintReplyPendingLinkKey.self] }
        set { self[FlintReplyPendingLinkKey.self] = newValue }
    }

    public var flintHideStatusLine: Bool {
        get { self[FlintHideStatusLineKey.self] }
        set { self[FlintHideStatusLineKey.self] = newValue }
    }

    public var flintPollContext: FlintPollContext? {
        get { self[FlintPollContextKey.self] }
        set { self[FlintPollContextKey.self] = newValue }
    }

    public var flintPollLockHandler: FlintPollLockHandler? {
        get { self[FlintPollLockHandlerKey.self] }
        set { self[FlintPollLockHandlerKey.self] = newValue }
    }
}

// MARK: - Public View Modifiers

public extension View {
    /// Drives the top 2pt Flint-orange strike hairline hand-off from the keyboard (0...1).
    /// Pass `nil` to let `FlintCanvas` manage streaming progress and retraction automatically.
    func flintStrikeProgress(_ progress: CGFloat?) -> some View {
        environment(\.flintStrikeProgress, progress)
    }

    /// Tells `Reply` on the keyboard surface that text is already live-mirrored into the host field,
    /// switching its primary button from `Insert` to `Done`.
    func flintReplyMirroredLive(_ isMirrored: Bool) -> some View {
        environment(\.flintReplyMirroredLive, isMirrored)
    }

    /// Overrides the `Reply` component's primary button label (taking precedence over generated `sendLabel`
    /// and surface defaults), e.g. `"Add reply"` or `"Add poll"` on Messages.
    func flintReplyLabel(_ label: String?) -> some View {
        environment(\.flintReplyLabel, label)
    }

    /// Signals to `Reply` on the keyboard surface that a trailing Maps link is pending explicit commit,
    /// updating the live-mirrored primary button from `"Done"` to `"Done · Add Maps"`.
    func flintReplyPendingLink(_ pending: Bool) -> some View {
        environment(\.flintReplyPendingLink, pending)
    }

    /// Hides the canvas's internal quiet status header when the host surface (e.g. Keyboard top bar)
    /// already displays `session.statusLine`.
    func flintHideStatusLine(_ hidden: Bool) -> some View {
        environment(\.flintHideStatusLine, hidden)
    }

    /// Injects live multi-participant vote state and lock permissions for `Poll` (used by Messages).
    func flintPollContext(_ context: FlintPollContext?) -> some View {
        environment(\.flintPollContext, context)
    }

    /// Called when the sender taps `Lock <choice>` inside `Poll`.
    func onFlintPollLock(_ action: @escaping @MainActor @Sendable (String) -> Void) -> some View {
        environment(\.flintPollLockHandler, FlintPollLockHandler(action))
    }
}
