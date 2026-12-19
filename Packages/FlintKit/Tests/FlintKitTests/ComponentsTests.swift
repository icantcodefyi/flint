import Foundation
import OpenUI
import OpenUILang
import Testing
@testable import FlintKit

private final class ErrorBox: @unchecked Sendable {
    var errors: [OpenUIError] = []
    func append(_ error: OpenUIError) { errors.append(error) }
}

@Suite("Flint Components & Fixtures")
struct ComponentsTests {
    @Test("FlintLibrary builds with expected components including Nudges and valid spec")
    func libraryIsValidAndCompact() throws {
        let names = FlintLibrary.library.componentNames
        #expect(names.count == 19)
        #expect(names.contains("Screen"))
        #expect(names.contains("Reply"))
        #expect(names.contains("PlaceRail"))
        #expect(names.contains("PlaceCard"))
        #expect(names.contains("OptionRail"))
        #expect(names.contains("Split"))
        #expect(names.contains("Poll"))
        #expect(names.contains("Choices"))
        #expect(names.contains("TimePicker"))
        #expect(names.contains("Stepper"))
        #expect(names.contains("Toggle"))
        #expect(names.contains("Checklist"))
        #expect(names.contains("Nudges"))
        #expect(names.contains("Callout"))
        #expect(names.contains("MapLink"))

        // Verify specJSON parses cleanly into OpenUILang's Library
        let langLibrary = try makeLangLibrary()
        #expect(langLibrary.componentNames.count == names.count)
    }

    @Test("Every bundled fixture and starter parses with zero errors, neutral names, and one Reply")
    func allFixturesParseCleanlyWithOneReply() throws {
        let allFixtures = FlintFixtures.all + [FlintFixtures.emptyPlaces]
        #expect(FlintFixtures.all.count == 9)
        #expect(FlintFixtures.starters.count == 3)
        let langLibrary = try makeLangLibrary()

        for fixture in allFixtures {
            // Neutral demo data check: never leak real personal names or real UPI IDs
            #expect(!fixture.program.localizedCaseInsensitiveContains("aniruddh"))
            #expect(!fixture.program.localizedCaseInsensitiveContains("okicici"))

            var stream = langLibrary.stream()
            _ = stream.push(LangText(fixture.program))
            let result = stream.finish()

            var store = Store()
            store.initialize(defaults: result.stateDeclarations, persisted: .empty)

            let evalErrors = ErrorBox()
            let ctx = EvaluationContext(state: store.snapshot) { err in
                evalErrors.append(err)
            }
            let root = result.evaluateRoot(ctx)

            #expect(result.meta.errors.isEmpty, "Fixture \(fixture.id) had parse errors: \(result.meta.errors)")
            #expect(evalErrors.errors.isEmpty, "Fixture \(fixture.id) had eval errors: \(evalErrors.errors)")
            #expect(root != nil, "Fixture \(fixture.id) produced nil root")
            #expect(root?.typeName == "Screen", "Fixture \(fixture.id) root must be Screen, got \(root?.typeName ?? "nil")")

            let replies = collectElements(named: "Reply", in: root)
            #expect(replies.count == 1, "Fixture \(fixture.id) must have exactly 1 Reply, got \(replies.count)")

            let replyText = replies.first?.props["text"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            #expect(!replyText.isEmpty, "Fixture \(fixture.id) Reply.text evaluated empty")
            #expect(!replyText.contains("null"), "Fixture \(fixture.id) Reply.text leaked null: \(replyText)")
        }
    }

    @Test("Three instant starters evaluate to exact expected default replies")
    func instantStartersProduceExpectedReplies() throws {
        let langLibrary = try makeLangLibrary()

        func evalReply(_ fixture: FlintFixture) -> String {
            var stream = langLibrary.stream()
            _ = stream.push(LangText(fixture.program))
            let result = stream.finish()
            var store = Store()
            store.initialize(defaults: result.stateDeclarations, persisted: .empty)
            let ctx = EvaluationContext(state: store.snapshot, reportError: { _ in })
            let root = result.evaluateRoot(ctx)
            return collectElements(named: "Reply", in: root).first?.props["text"]?.stringValue ?? ""
        }

        #expect(evalReply(FlintFixtures.starterLate) == "running 10 late, sorry")
        #expect(evalReply(FlintFixtures.starterWhen) == "i can do thu or sat after 7")
        #expect(evalReply(FlintFixtures.starterSplit) == "₹1,200 each")
    }

    @Test("Streaming chunk-by-chunk matches full parse on every fixture with zero errors")
    func streamingMatchesBatchParse() throws {
        let langLibrary = try makeLangLibrary()

        for fixture in FlintFixtures.all {
            var stream = langLibrary.stream()
            let chars = Array(fixture.program)
            let step = max(12, chars.count / 12)
            var idx = 0
            while idx < chars.count {
                let end = min(chars.count, idx + step)
                let chunk = String(chars[idx..<end])
                _ = stream.push(LangText(chunk))
                idx = end
            }
            let finalResult = stream.finish()
            #expect(finalResult.meta.errors.isEmpty, "Streaming fixture \(fixture.id) had errors: \(finalResult.meta.errors)")

            var store = Store()
            store.initialize(defaults: finalResult.stateDeclarations, persisted: .empty)
            let ctx = EvaluationContext(state: store.snapshot, reportError: { _ in })
            let root = finalResult.evaluateRoot(ctx)
            let replies = collectElements(named: "Reply", in: root)
            #expect(replies.count == 1, "Streamed fixture \(fixture.id) expected 1 Reply")
        }
    }

    @Test("Split math uses largest-remainder rounding and sums exactly to total (Villa & Goa)")
    func splitMathBalancesRemainderAndExclusions() throws {
        // Villa scenario: 18,400 for 2 nights, 4 people, Sam left after night 1 (weights 2,2,2,1)
        let villaShares = ["You": 2.0, "Riya": 2.0, "Dev": 2.0, "Sam": 1.0]
        let people = ["You", "Riya", "Dev", "Sam"]
        let villaComputed = FlintSplitMath.compute(total: 18400, people: people, shares: villaShares)
        #expect(villaComputed.reduce(0) { $0 + $1.amount } == 18400)
        #expect(villaComputed.first(where: { $0.name == "You" })?.amount == 5257)
        #expect(villaComputed.first(where: { $0.name == "Riya" })?.amount == 5257)
        #expect(villaComputed.first(where: { $0.name == "Dev" })?.amount == 5257)
        #expect(villaComputed.first(where: { $0.name == "Sam" })?.amount == 2629)

        // Order-independent remainder assignment
        let reversed = FlintSplitMath.compute(total: 18400, people: people.reversed(), shares: villaShares)
        for person in villaComputed {
            #expect(reversed.first(where: { $0.name == person.name })?.amount == person.amount)
        }

        // Excluding Sam redistributes to 3 shares summing to 18,400 (6134 + 6133 + 6133)
        let excluded = FlintSplitMath.compute(
            total: 18400,
            people: people,
            shares: ["You": 2.0, "Riya": 2.0, "Dev": 2.0, "Sam": 0.0]
        )
        #expect(excluded.reduce(0) { $0 + $1.amount } == 18400)
        #expect(excluded.first(where: { $0.name == "Sam" })?.amount == 0)

        // Verify Villa fixture Reply uses @SplitSummary cleanly and places "You" first
        let langLibrary = try makeLangLibrary()
        var stream = langLibrary.stream()
        _ = stream.push(LangText(FlintFixtures.villaSplit.program))
        let result = stream.finish()
        var store = Store()
        store.initialize(defaults: result.stateDeclarations, persisted: .empty)
        let ctx = EvaluationContext(state: store.snapshot, reportError: { _ in })
        let root = result.evaluateRoot(ctx)
        let replyText = collectElements(named: "Reply", in: root).first?.props["text"]?.stringValue ?? ""
        #expect(replyText.contains("₹18,400"))
        #expect(replyText.contains("You ₹5,257"))
        #expect(replyText.contains("Sam ₹2,629"))
    }

    @Test("Reply URL parser strips raw URLs into Maps chips while preserving body copy")
    func replyParserExtractsMapsLinksCleanly() {
        let raw = "dinner saturday? 8:00 at Toit, indiranagar. 4 of us so far, in? https://maps.google.com/?q=Toit+Indiranagar"
        let parsed = FlintReplyParser.parse(raw)
        #expect(parsed.displayBody == "dinner saturday? 8:00 at Toit, indiranagar. 4 of us so far, in?")
        #expect(!parsed.displayBody.contains("https://"))
        #expect(parsed.links.count == 1)
        #expect(parsed.links.first?.label == "Maps")
        #expect(parsed.links.first?.isMaps == true)

        let googlePlaceRaw = "Saturday 8:30 at Toit https://www.google.com/maps/place/?q=place_id:ChIJ123"
        let parsedPlace = FlintReplyParser.parse(googlePlaceRaw)
        #expect(parsedPlace.displayBody == "Saturday 8:30 at Toit")
        #expect(parsedPlace.links.first?.label == "Maps")
        #expect(parsedPlace.links.first?.isMaps == true)

        let noLink = FlintReplyParser.parse("running 10 late, sorry")
        #expect(noLink.displayBody == "running 10 late, sorry")
        #expect(noLink.links.isEmpty)
    }

    @Test("State preserver keeps same-named compatible bindings across nudge refinements")
    func statePreserverRetainsChosenBindings() throws {
        let previous = #"{"$time":"8:30","$guests":5,"$place":"Toit"}"#
        let next = try OpenUIState(json: #"{"$time":"8:00","$guests":2,"$budget":"low"}"#)
        let merged = try #require(FlintStatePreserver.merge(previousJSON: previous, into: next))
        #expect(merged["$time"]?.stringValue == "8:30")
        #expect(merged["$guests"]?.numberValue == 5)
        #expect(merged["$budget"]?.stringValue == "low")
        // Unrelated keys not present in the new screen are not injected
        #expect(merged["$place"] == nil)
    }

    @Test("Currency formatting and time shifting helpers")
    func helpersFormatCleanly() {
        #expect(FlintSplitMath.formatCurrency(1400, currency: "₹") == "₹1,400")
        #expect(FlintSplitMath.formatCurrency(18400, currency: "₹") == "₹18,400")
        #expect(FlintSplitMath.formatCurrency(125000, currency: "₹") == "₹1,25,000")
        #expect(FlintSplitMath.formatCurrency(42.5, currency: "$") == "$42.50")
        #expect(TimePicker.shiftTime("6:10 PM", byMinutes: 15) == "6:25 PM")
        #expect(TimePicker.shiftTime("6:10 PM", byMinutes: -15) == "5:55 PM")
    }

    // MARK: - Helpers

    private func makeLangLibrary() throws -> Library {
        let functions: [String: LibraryFunction] = [
            "FormatPrice": LibraryFunction { args in
                let amount = args["amount"]?.numberValue ?? 0
                let currency = args["currency"]?.stringValue ?? "₹"
                return .string(FlintSplitMath.formatCurrency(amount, currency: currency))
            },
            "SplitSummary": LibraryFunction { args in
                let total = args["total"]?.numberValue ?? 0
                let currency = args["currency"]?.stringValue ?? "₹"
                var map: [String: Double] = [:]
                if case .object(let obj) = args["shares"]?.kind {
                    for (k, v) in obj.entries {
                        map[k] = v.numberValue ?? 0
                    }
                }
                let ordered = map.keys.sorted { a, b in
                    let wa = map[a] ?? 0
                    let wb = map[b] ?? 0
                    if abs(wa - wb) > 1e-9 { return wa > wb }
                    let aIsYou = a.caseInsensitiveCompare("You") == .orderedSame
                    let bIsYou = b.caseInsensitiveCompare("You") == .orderedSame
                    if aIsYou != bIsYou { return aIsYou }
                    return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
                }
                return .string(FlintSplitMath.summary(total: total, shares: map, orderedPeople: ordered, currency: currency))
            },
            "Join": LibraryFunction { args in
                let sep = args["separator"]?.stringValue ?? ", "
                let items = args["items"]?.arrayValue?.compactMap(\.stringValue) ?? []
                let joined = items
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .joined(separator: sep)
                return .string(joined)
            },
        ]
        return try Library(json: LangText(FlintLibrary.library.specJSON), functions: functions)
    }

    private func collectElements(named target: String, in element: ElementNode?) -> [ElementNode] {
        guard let element else { return [] }
        var found: [ElementNode] = []
        if element.typeName == target {
            found.append(element)
        }
        for (_, value) in element.props.entries {
            collectElements(named: target, inValue: value, into: &found)
        }
        return found
    }

    private func collectElements(named target: String, inValue value: PropValue, into found: inout [ElementNode]) {
        switch value.kind {
        case .element(let el):
            found.append(contentsOf: collectElements(named: target, in: el))
        case .array(let arr):
            for item in arr.items {
                collectElements(named: target, inValue: item, into: &found)
            }
        case .object(let obj):
            for (_, v) in obj.entries {
                collectElements(named: target, inValue: v, into: &found)
            }
        default:
            break
        }
    }
}
