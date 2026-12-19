import Foundation
import Observation
import OpenUI

/// One Flint conversation: ask, stream a screen, follow up. Owned by the Engine module.
@MainActor @Observable
public final class FlintSession {
    public enum Phase: Equatable, Sendable {
        case idle
        case thinking          // request sent, nothing streamed yet
        case streaming         // OpenUI Lang arriving
        case done
        case failed(String)    // human-readable, already written for the user
    }

    /// OpenUI Lang so far for the current screen.
    public internal(set) var program: String = ""
    public internal(set) var phase: Phase = .idle
    /// State of the current screen (two-way bound into OpenUIView).
    public var state = OpenUIState([:])
    /// The latest reply text composed by the screen's Reply component (live as the user taps).
    public var replyText: String = ""
    /// The request that produced the current screen.
    public internal(set) var request: String = ""
    /// One short, true line about what is happening now ("Looking near Indiranagar",
    /// "3 places open Saturday"). Never "Thinking". Empty when there is nothing to say.
    public internal(set) var statusLine: String = ""
    /// Model-written follow-up chips for the current screen ("Cheaper", "Later"), at most three.
    public internal(set) var nudges: [String] = []
    /// Compact attribution for live Monid runs that settled on this screen ("Google Maps via Monid · $0.004").
    /// Always `nil` in Replay mode, for bundled starters, while streaming/loading, or when no live run settled.
    public internal(set) var monidSourceLine: FlintMonidSourceLine?
    /// True when the current screen can settle a live Monid run (false in Replay mode, starters, and offline cards),
    /// allowing surfaces to reserve 1-line footer height upfront with zero layout shift.
    public internal(set) var supportsLiveMonidSource: Bool = false
    public internal(set) var context: FlintContext?

    public var isStreaming: Bool { phase == .thinking || phase == .streaming }

    let engine: FlintEngine

    public init(engine: FlintEngine = .live()) { self.engine = engine }

    /// Start a new screen for `request`. Cancels any screen in flight.
    public func ask(_ request: String, context: FlintContext) { engineAsk(request, context: context) }

    /// A follow-up from the screen itself (an @ToAssistant action) or the user typing a refinement.
    public func followUp(_ message: String) { engineFollowUp(message) }

    public func cancel() { engineCancel() }
    public func reset() { engineReset() }

    /// Restore a received card (iMessage recipient).
    public func open(_ card: FlintCard) { engineOpen(card) }
}
