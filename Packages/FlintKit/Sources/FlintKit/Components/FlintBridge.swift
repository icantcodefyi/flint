import OpenUI
import SwiftUI

/// Internal bridge installed by `FlintCanvas` so `Screen` and `Reply` sync reply text and trigger `onSend`.
@MainActor
final class FlintCanvasBridge {
    private let onReplyChange: (String) -> Void
    private let onSendRequest: (_ text: String, _ title: String, _ subtitle: String?) -> Void
    private let onOpenExternalURL: (URL) -> Void

    private(set) var screenTitle: String = "Flint"
    private(set) var screenSubtitle: String?
    private var lastSyncedReply: String?

    init(
        onReplyChange: @escaping (String) -> Void,
        onSendRequest: @escaping (_ text: String, _ title: String, _ subtitle: String?) -> Void,
        onOpenExternalURL: @escaping (URL) -> Void
    ) {
        self.onReplyChange = onReplyChange
        self.onSendRequest = onSendRequest
        self.onOpenExternalURL = onOpenExternalURL
    }

    func updateScreen(title: String, subtitle: String?) {
        screenTitle = title
        screenSubtitle = subtitle
    }

    func syncReply(_ text: String) {
        guard lastSyncedReply != text else { return }
        lastSyncedReply = text
        onReplyChange(text)
    }

    func send(text: String, cardTitle: String?, cardSubtitle: String?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let title = (cardTitle?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? screenTitle
        let subtitle = cardSubtitle ?? screenSubtitle
        onSendRequest(trimmed, title, subtitle)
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

private struct FlintCanvasBridgeKey: EnvironmentKey {
    static let defaultValue: FlintCanvasBridge? = nil
}

private struct FlintPlaceRailContextKey: EnvironmentKey {
    static let defaultValue: FlintPlaceRailContext? = nil
}

private struct FlintInsidePinnedDockKey: EnvironmentKey {
    static let defaultValue: Bool = false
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
}
