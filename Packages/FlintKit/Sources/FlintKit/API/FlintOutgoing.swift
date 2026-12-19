import Foundation

/// What the user sends when they tap Send on a Flint screen.
public struct FlintOutgoing: Sendable, Codable, Equatable {
    /// Plain text for any chat app. Always present.
    public var text: String
    /// A card for surfaces that can show one (iMessage). Nil when the screen has no card.
    public var card: FlintCard?
    public init(text: String, card: FlintCard? = nil) { self.text = text; self.card = card }
}

/// A shareable, re-openable screen: the program plus its state, so a recipient sees the same live UI.
public struct FlintCard: Sendable, Codable, Equatable {
    public var title: String
    public var subtitle: String?
    /// The full OpenUI Lang program.
    public var program: String
    /// OpenUIState JSON (`state.json`).
    public var stateJSON: String
    public init(title: String, subtitle: String? = nil, program: String, stateJSON: String) {
        self.title = title; self.subtitle = subtitle; self.program = program; self.stateJSON = stateJSON
    }
}
