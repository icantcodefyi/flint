#if MESSAGES_TEST
// From the project root (no simulator, Xcode target, API keys or network needed):
// swiftc -D MESSAGES_TEST Packages/FlintKit/Sources/FlintKit/API/FlintOutgoing.swift Messages/*.swift -o /tmp/flint-card-tests && /tmp/flint-card-tests
import Foundation

@main
enum CardTests {
    static func main() throws {
        precondition(MessageAction.bottom(nativePoll: false).rawValue == "Add reply")
        precondition(MessageAction.bottom(nativePoll: true).rawValue == "Add poll")
        precondition(MessageAction.vote.rawValue == "Add vote")
        precondition(MessageAction.timePoll.rawValue == "Create time poll")

        // MSConversation isn't available to the host test. Guard the actual transport
        // boundary as well as the value semantics of the proposed updates below.
        let source = try String(contentsOfFile: "Messages/MessagesViewController.swift", encoding: .utf8)
        precondition(source.range(of: #"\.\s*send\b"#, options: .regularExpression) == nil)
        let update = source.components(separatedBy: "private func update(").last!
            .components(separatedBy: "private func insert(").first!
        precondition(update.contains("model.votes.proposing("))
        precondition(update.contains("deliver(card, caption: caption, summary: summary, votes: votes)"))
        precondition(source.contains("try await conversation.insert(message)"))
        precondition(source.contains("MSMessage(session: model.selected?.session ?? MSSession())"))
        precondition(source.contains("open(restored, surface: .messages, trusted: false)"))

        let card = FlintCard(title: "Dinner 🌶️", subtitle: "₹1,400 for two",
                             program: #"root = Screen("Saturday", [])"#, stateJSON: #"{"$time":"8:30"}"#)
        let url = try CardURL.encode(card)
        let decoded = try CardURL.decode(url)
        precondition(decoded == card)
        precondition(url.absoluteString.hasPrefix("https://flint.app/c?d=eN"))
        let payload = url.absoluteString.split(separator: "=").last!
        precondition(payload.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
        for bad in [url.absoluteString.replacingOccurrences(of: "flint.app", with: "example.org"),
                    String(url.absoluteString.dropLast(4)), url.absoluteString + "&extra=1",
                    "https://flint.app/c?d=eNxx", "https://flint.app/c?d=" + String(repeating: "a", count: 5001)] {
            precondition((try? CardURL.decode(URL(string: bad)!)) == nil)
        }
        var large = card
        large.program = String(repeating: "x", count: 65_537)
        precondition((try? CardURL.encode(large)) == nil)
        large.program = (0..<200).map { _ in UUID().uuidString }.joined()
        precondition((try? CardURL.encode(large)) == nil)
        var invalid = card
        invalid.stateJSON = "[]"
        precondition((try? CardURL.decode(CardURL.encode(invalid))) == nil)

        let first = UUID(), second = UUID()
        var a = CardVotes(), b = CardVotes()
        a.record("7:00", for: first)
        b.record("8:30", for: second)
        let incoming = try CardURL.decode(CardURL.encode(b.applying(to: card)))
        try a.merge(incoming)
        try a.merge(incoming)
        precondition(a.byParticipant == [first.uuidString: "7:00", second.uuidString: "8:30"])
        let stale = try a.applying(to: card)
        a.record("8:30", for: first)
        try a.merge(stale)
        precondition(CardVotes.choice(in: ["$vote": "", "$time": "7:00"]) == nil)
        precondition(CardVotes.choice(in: ["$vote": "Up", "$time": "7:00"]) == "Up")
        precondition(CardVotes.choice(in: ["$time": "7:00"]) == "7:00")
        precondition(a.totals.count == 1 && a.totals[0] == ("8:30", 2))
        let result = try CardURL.decode(CardURL.encode(a.applying(to: card)))
        var reopened = CardVotes()
        try reopened.merge(result)
        precondition(reopened.byParticipant == a.byParticipant)
        let clean = try CardVotes().applying(to: result)
        precondition(clean == card)
        let poll = PollInfo(author: first, people: 2, options: ["7:00", "8:30"],
                            maps: "https://maps.apple.com/?q=Toit", isTime: true)
        var sender = CardVotes(poll: poll)
        let invitation = try CardURL.decode(CardURL.encode(sender.applying(to: card)))
        var recipient = CardVotes()
        try recipient.merge(invitation)
        precondition(recipient.byParticipant.isEmpty && recipient.poll == poll)
        precondition(!recipient.record("9:00", for: second))
        precondition(recipient.record("7:00", for: second))
        let old = try recipient.applying(to: card)
        precondition(recipient.record("8:30", for: second))
        precondition(!recipient.lock("8:30", by: second))
        let vote = try CardURL.decode(CardURL.encode(recipient.applying(to: card)))
        try sender.merge(vote)
        try sender.merge(old)
        let mine = try CardVotes.state(sender.applying(to: card, for: first))
        let theirs = try CardVotes.state(sender.applying(to: card, for: second))
        precondition(mine["$vote"] as? String == "" && theirs["$vote"] as? String == "8:30")
        precondition(mine.keys.sorted() == ["$time", "$vote"])
        precondition(!sender.lock("7:00", by: first))
        let proposedVote = sender.proposing("7:00", by: first, locking: false, selection: nil)
        precondition(proposedVote?.byParticipant[first.uuidString] == "7:00")
        let proposedPlan = sender.proposing("8:30", by: first, locking: true, selection: "8:30")
        precondition(proposedPlan?.locked == "8:30")
        precondition(sender.proposing("8:30", by: second, locking: true, selection: nil) == nil)
        precondition(sender.locked == nil && sender.byParticipant[first.uuidString] == nil)
        precondition(sender.record("8:30", for: first))
        precondition(sender.lock("8:30", by: first))
        precondition(!sender.lock("8:30", by: first))
        let locked = try CardURL.decode(CardURL.encode(sender.applying(to: card)))
        try recipient.merge(locked)
        try recipient.merge(old)
        precondition(!recipient.record("7:00", for: second))
        precondition(recipient.locked == "8:30" && recipient.totals.first?.1 == 2)
        var badMap = poll
        badMap.maps = "https://maps.apple.com.evil.com/"
        precondition(badMap.mapsURL == nil && poll.mapsURL != nil)
        var mismatched = CardVotes(poll: badMap)
        precondition((try? mismatched.merge(locked)) == nil)
        print("Card URL, participant isolation, vote merge, draft isolation, insert-only transport and action label tests passed.")

        for path in CommandLine.arguments.dropFirst() {
            let data = try Data(contentsOf: URL(fileURLWithPath: path))
            let fixture = try JSONDecoder().decode(FlintCard.self, from: data)
            let encoded = try CardURL.encode(fixture)
            let restored = try CardURL.decode(encoded)
            precondition(restored.program == fixture.program.trimmingCharacters(in: .whitespacesAndNewlines))
            precondition(restored.stateJSON == fixture.stateJSON)
            print("\(fixture.title) — \(encoded.absoluteString.utf8.count) bytes")
        }
    }
}
#endif

#if MESSAGES_LOOPBACK && DEBUG && targetEnvironment(simulator)
import Messages

// iOS 18.5 simulator may reject the native Send arrow with “via satellite”.
// Opt-in test transport only. Launch Flint in the opposite test conversation
// after staging a draft. Transfer the session and URL, never synthetic votes.
// The production build doesn't contain this relay or store message payloads.
@MainActor
enum SimulatorRelay {
    private static let key = "FlintMessagesLoopback"

    static func stage(_ message: MSMessage) throws {
        guard let session = message.session, let url = message.url else { return }
        let data = try NSKeyedArchiver.archivedData(withRootObject: session, requiringSecureCoding: true)
        UserDefaults.standard.set([data, Data(url.absoluteString.utf8)], forKey: key)
    }

    static func take() -> MSMessage? {
        guard let data = UserDefaults.standard.array(forKey: key) as? [Data], data.count == 2,
              let session = try? NSKeyedUnarchiver.unarchivedObject(ofClass: MSSession.self, from: data[0]),
              let url = URL(string: String(decoding: data[1], as: UTF8.self)) else { return nil }
        UserDefaults.standard.removeObject(forKey: key)
        let message = MSMessage(session: session)
        message.url = url
        return message
    }
}
#endif
