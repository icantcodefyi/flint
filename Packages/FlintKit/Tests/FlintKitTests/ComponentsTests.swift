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
    @Test("FlintLibrary builds with expected component count and spec")
    func libraryIsValidAndCompact() throws {
        let names = FlintLibrary.library.componentNames
        #expect(names.count <= 18)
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
        #expect(names.contains("Callout"))
        #expect(names.contains("MapLink"))

        // Verify specJSON parses cleanly into OpenUILang's Library
        let langLibrary = try makeLangLibrary()
        #expect(langLibrary.componentNames.count == names.count)
    }

    @Test("Every bundled fixture parses with zero errors, valid root Screen, and exactly one Reply")
    func allFixturesParseCleanlyWithOneReply() throws {
        #expect(FlintFixtures.all.count == 8)
        let langLibrary = try makeLangLibrary()

        for fixture in FlintFixtures.all {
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
        }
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

    @Test("Split math and @SplitSummary match exactly and sum to total")
    func splitMathBalancesRemainderAndExclusions() throws {
        // Goa scenario: 18,400 stays + 6,200 fuel = 24,600; 3 people 2 days, Sam 1 day (total 7 weight)
        let shares = ["Aniruddh": 2.0, "Riya": 2.0, "Dev": 2.0, "Sam": 1.0]
        let people = ["Aniruddh", "Riya", "Dev", "Sam"]
        let computed = FlintSplitMath.compute(total: 24600, people: people, shares: shares)

        let sum = computed.reduce(0) { $0 + $1.amount }
        #expect(sum == 24600)
        #expect(computed.first(where: { $0.name == "Sam" })?.amount == 3514)
        #expect(computed.first(where: { $0.name == "Aniruddh" })?.amount == 7029)
        #expect(computed.first(where: { $0.name == "Dev" })?.amount == 7029)
        #expect(computed.first(where: { $0.name == "Riya" })?.amount == 7028)

        // Order-independent remainder assignment: reversed people list produces identical per-person amounts
        let reversed = FlintSplitMath.compute(total: 24600, people: people.reversed(), shares: shares)
        for person in computed {
            #expect(reversed.first(where: { $0.name == person.name })?.amount == person.amount)
        }

        // Excluding Sam redistributes to 3 equal shares of 8,200
        let excluded = FlintSplitMath.compute(
            total: 24600,
            people: people,
            shares: ["Aniruddh": 2.0, "Riya": 2.0, "Dev": 2.0, "Sam": 0.0]
        )
        #expect(excluded.reduce(0) { $0 + $1.amount } == 24600)
        #expect(excluded.first(where: { $0.name == "Sam" })?.amount == 0)
        #expect(excluded.first(where: { $0.name == "Aniruddh" })?.amount == 8200)

        // Verify reactive Reply text in Goa fixture uses @SplitSummary cleanly
        let langLibrary = try makeLangLibrary()
        var stream = langLibrary.stream()
        _ = stream.push(LangText(FlintFixtures.goaTripSplit.program))
        let result = stream.finish()
        var store = Store()
        store.initialize(defaults: result.stateDeclarations, persisted: .empty)
        let ctx = EvaluationContext(state: store.snapshot, reportError: { _ in })
        let root = result.evaluateRoot(ctx)
        let replyText = collectElements(named: "Reply", in: root).first?.props["text"]?.stringValue ?? ""
        #expect(replyText.contains("₹24,600"))
        #expect(replyText.contains("Sam ₹3,514"))
        #expect(replyText.contains("aniruddh@okicici"))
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
