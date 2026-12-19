import Foundation

/// Where Flint is running. Each surface gets its own prompt notes and its own way to deliver a reply.
public enum FlintSurface: String, Sendable, Codable {
    case keyboard   // custom keyboard inside any app: reply is inserted into the text field
    case messages   // iMessage app: reply is a live MSMessage card
    case app        // the containing app's playground
}

/// What kind of text field the keyboard is typing into. A search field wants a bare query, not a message.
public enum FlintFieldKind: String, Sendable, Codable {
    case message    // a chat or compose field: reply is a message to a person
    case search     // a search box (returnKeyType .search / .google / .yahoo, or webSearch keyboard): reply is a short query
    case url        // an address bar: reply is a query or URL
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
    /// The host field's kind (keyboard surface only). Defaults to `.message`.
    public var field: FlintFieldKind

    public init(surface: FlintSurface, draft: String = "", quoted: String? = nil, hostApp: String? = nil,
                localeIdentifier: String = Locale.current.identifier,
                timeZoneIdentifier: String = TimeZone.current.identifier,
                now: Date = Date(), place: String? = nil, field: FlintFieldKind = .message) {
        self.surface = surface; self.draft = draft; self.quoted = quoted; self.hostApp = hostApp
        self.localeIdentifier = localeIdentifier; self.timeZoneIdentifier = timeZoneIdentifier
        self.now = now; self.place = place; self.field = field
    }

    private enum CodingKeys: String, CodingKey {
        case surface, draft, quoted, hostApp, localeIdentifier, timeZoneIdentifier, now, place, field
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        surface = try c.decode(FlintSurface.self, forKey: .surface)
        draft = try c.decodeIfPresent(String.self, forKey: .draft) ?? ""
        quoted = try c.decodeIfPresent(String.self, forKey: .quoted)
        hostApp = try c.decodeIfPresent(String.self, forKey: .hostApp)
        localeIdentifier = try c.decodeIfPresent(String.self, forKey: .localeIdentifier) ?? Locale.current.identifier
        timeZoneIdentifier = try c.decodeIfPresent(String.self, forKey: .timeZoneIdentifier) ?? TimeZone.current.identifier
        now = try c.decodeIfPresent(Date.self, forKey: .now) ?? Date()
        place = try c.decodeIfPresent(String.self, forKey: .place)
        field = try c.decodeIfPresent(FlintFieldKind.self, forKey: .field) ?? .message
    }
}
