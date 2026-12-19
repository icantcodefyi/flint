#if MESSAGES_TEST
// From the project root (no simulator, Xcode target, API keys or network needed):
// swiftc -D MESSAGES_TEST Packages/FlintKit/Sources/FlintKit/API/FlintOutgoing.swift Messages/*.swift -o /tmp/flint-card-tests && /tmp/flint-card-tests
import Foundation

@main
enum CardTests {
    static func main() throws {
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
        print("Card URL and vote merge tests passed.")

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
