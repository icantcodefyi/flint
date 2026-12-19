import Foundation

/// Where Flint is running. Each surface gets its own prompt notes and its own way to deliver a reply.
public enum FlintSurface: String, Sendable, Codable {
    case keyboard   // custom keyboard inside any app: reply is inserted into the text field
    case messages   // iMessage app: reply is a live MSMessage card
    case app        // the containing app's playground
}

/// What Flint knows about the moment it is asked.
public struct FlintContext: Sendable, Codable, Equatable {
    public var surface: FlintSurface
    /// Text already in the host app's text field (keyboard: documentContextBeforeInput + after).
    public var draft: String
    /// A message the user chose to answer (pasted/copied text, or the selected iMessage).
    public var quoted: String?
    /// Name of the host app when known, e.g. "Messages", "WhatsApp".
    public var hostApp: String?
    public var localeIdentifier: String
    public var timeZoneIdentifier: String
    public var now: Date
    /// Rough location label the user set in Settings (e.g. "Indiranagar, Bengaluru"). Never GPS.
    public var place: String?

    public init(surface: FlintSurface, draft: String = "", quoted: String? = nil, hostApp: String? = nil,
                localeIdentifier: String = Locale.current.identifier,
                timeZoneIdentifier: String = TimeZone.current.identifier,
                now: Date = Date(), place: String? = nil) {
        self.surface = surface; self.draft = draft; self.quoted = quoted; self.hostApp = hostApp
        self.localeIdentifier = localeIdentifier; self.timeZoneIdentifier = timeZoneIdentifier
        self.now = now; self.place = place
    }
}
