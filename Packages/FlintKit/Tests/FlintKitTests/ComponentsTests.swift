import Foundation
import ImageIO
import OpenUI
import OpenUILang
import SwiftUI
import Testing
import UniformTypeIdentifiers
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif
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
        let raw = "dinner saturday? 8:00 at Toit, Indiranagar. 4 of us so far, in? https://maps.google.com/?q=Toit+Indiranagar"
        let parsed = FlintReplyParser.parse(raw)
        #expect(parsed.displayBody == "dinner saturday? 8:00 at Toit, Indiranagar. 4 of us so far, in?")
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

    @Test("Quick Split starter uses quotient/remainder and reserves 'each' for exact division")
    func quickSplitUsesQuotientAndRemainder() throws {
        let langLibrary = try makeLangLibrary()

        func evalQuickSplit(total: Double, people: Double) -> String {
            var stream = langLibrary.stream()
            _ = stream.push(LangText(FlintFixtures.starterSplit.program))
            let result = stream.finish()
            var store = Store()
            store.initialize(defaults: result.stateDeclarations, persisted: .empty)
            _ = store.set("$total", .number(total))
            _ = store.set("$people", .number(people))
            let ctx = EvaluationContext(state: store.snapshot, reportError: { _ in })
            let root = result.evaluateRoot(ctx)
            return collectElements(named: "Reply", in: root).first?.props["text"]?.stringValue ?? ""
        }

        #expect(evalQuickSplit(total: 4800, people: 4) == "₹1,200 each")
        let sevenWay = evalQuickSplit(total: 4800, people: 7)
        #expect(sevenWay == "5 pay ₹686, 2 pay ₹685")
        #expect(!sevenWay.contains("each"))
        #expect(evalQuickSplit(total: 1000, people: 3) == "1 pays ₹334, 2 pay ₹333")
    }

    @Test("Fixture replies keep canonical case for venue, area, and person names")
    func fixturesPreserveCanonicalNames() throws {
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

        let dinner = evalReply(FlintFixtures.dinnerIndiranagar)
        #expect(dinner.contains("at Toit, Indiranagar"))
        #expect(dinner.hasPrefix("dinner saturday?"))

        let villa = evalReply(FlintFixtures.villaSplit)
        #expect(villa.contains("Sam ₹2,629"))
    }

    @Test("PlaceCard accepts trailing optional area without breaking legacy 10-arg programs and trims redundant restaurant suffix")
    func placeCardAreaAndCategoryCleanup() throws {
        #expect(PlaceCard.cleanedCategory("South Indian restaurant") == "South Indian")
        #expect(PlaceCard.cleanedCategory("Rajasthani restaurant") == "Rajasthani")
        #expect(PlaceCard.cleanedCategory("North Indian restaurants") == "North Indian")
        #expect(PlaceCard.cleanedCategory("Restaurant") == "Restaurant")
        #expect(PlaceCard.cleanedCategory("JMJ Apartments, Shop no. 4, Ground floor, 100 Feet Rd") == nil)

        let langLibrary = try makeLangLibrary()
        let bothForms = #"""
        root = Screen("Dinner", [rail, reply])
        $place = "Kota Kachori"
        c1 = PlaceCard("Kota Kachori", "Rajasthani restaurant", 4.5, "$", true, null, "https://maps.google.com/?q=Kota", true, @Set($place, "Kota Kachori"), "8:30 AM–10:30 PM", "Indira Nagar")
        c2 = PlaceCard("The Srirangam Cafe", "South Indian restaurant", 4.4, "$", true, null, "https://maps.google.com/?q=Srirangam", false, @Set($place, "The Srirangam Cafe"), "6:30 AM–12 AM")
        rail = PlaceRail([c1, c2], $place)
        reply = Reply("dinner at " + $place)
        """#
        let parsed = langLibrary.parse(LangText(bothForms))
        #expect(parsed.meta.errors.isEmpty, "Unexpected parse errors: \(parsed.meta.errors)")
        var store = Store()
        store.initialize(defaults: parsed.stateDeclarations, persisted: .empty)
        let root = parsed.evaluateRoot(EvaluationContext(state: store.snapshot, reportError: { _ in }))
        let cards = collectElements(named: "PlaceCard", in: root)
        #expect(cards.count == 2)
        #expect(cards[0].props["area"]?.stringValue == "Indira Nagar")
        #expect(cards[1].props["area"]?.stringValue == nil)
    }

    @Test("Split validation rejects non-finite/oversized values safely and preserves fractional minor units")
    func splitValidationAndMinorUnits() {
        let people = ["You", "Riya", "Dev"]

        // Non-finite and oversized inputs never trap and are rejected as invalid.
        #expect(!FlintSplitMath.isValidSplit(total: .nan, people: people, shares: ["You": 1]))
        #expect(!FlintSplitMath.isValidSplit(total: .infinity, people: people, shares: ["You": 1]))
        #expect(!FlintSplitMath.isValidSplit(total: 1e20, people: people, shares: ["You": 1]))
        #expect(!FlintSplitMath.isValidSplit(total: -50, people: people, shares: ["You": 1]))
        #expect(!FlintSplitMath.isValidSplit(total: 100, people: people, shares: ["You": .infinity]))
        #expect(!FlintSplitMath.isValidSplit(total: 100, people: people, shares: ["You": .nan]))
        #expect(!FlintSplitMath.isValidSplit(total: 100, people: people, shares: ["You": 1e9]))
        #expect(!FlintSplitMath.isValidSplit(total: 100, people: people, shares: ["You": 0, "Riya": 0, "Dev": 0]))

        #expect(FlintSplitMath.summary(total: .infinity, shares: ["You": 1]) == "")
        #expect(FlintSplitMath.summary(total: 1e20, shares: ["You": 1]) == "")
        #expect(FlintSplitMath.compute(total: .nan, people: people, shares: ["You": .infinity]).allSatisfy { $0.minorUnits == 0 })
        #expect(FlintSplitMath.formatCurrency(.nan) == "—")
        #expect(FlintSplitMath.formatCurrency(.infinity) == "—")

        // Fractional currency is apportioned in minor units and sums to the exact total.
        let halfDollar = FlintSplitMath.compute(total: 10.50, people: ["You", "Riya"], shares: ["You": 1, "Riya": 1])
        #expect(halfDollar.map(\.minorUnits) == [525, 525])
        #expect(FlintSplitMath.summary(total: 10.50, shares: ["You": 1, "Riya": 1], orderedPeople: ["You", "Riya"], currency: "$") == "You $5.25 · Riya $5.25")

        let centsSplit = FlintSplitMath.compute(total: 10.01, people: people, shares: ["You": 1, "Riya": 1, "Dev": 1])
        #expect(centsSplit.reduce(0) { $0 + $1.minorUnits } == 1001)
        #expect(centsSplit.map(\.minorUnits).sorted() == [333, 334, 334])
    }

    @Test("Streaming layout inspection preserves skeleton slots through mid-stream hand-off")
    func streamingLayoutPreservesSkeletonSlots() {
        #expect(!FlintStreamingLayout.hasScreenHeader(in: #"root = Screen("Din"#))
        #expect(FlintStreamingLayout.hasScreenHeader(in: #"root = Screen("Dinner Saturday", [r"#))
        #expect(FlintStreamingLayout.expectedBodySlotCount(in: #"root = Screen("Dinner Saturday", [r"#) == 3)
        #expect(FlintStreamingLayout.expectedBodySlotCount(in: #"root = Screen("Dinner Saturday", [rail, timePick, peopleStep, nudges, reply])"#) == 3)
        #expect(FlintStreamingLayout.expectedBodySlotCount(in: #"root = Screen("Dinner Saturday", [pollCard, reply])"#) == 1)
    }

    @Test("Failure copy uses honest update wording after mirroring and Reply resolves surface/override labels")
    func failureCopyAndReplyLabelResolution() {
        #expect(
            FlintCanvas.resolveFailureCopy("Couldn't reach Flint. Your draft is untouched.", isUpdateFailure: true)
            == "Couldn’t update this plan."
        )
        #expect(
            FlintCanvas.resolveFailureCopy("", isUpdateFailure: false)
            == "Couldn’t reach Flint. Your draft is untouched."
        )

        #expect(Reply.resolveButtonLabel(overrideLabel: "Add poll", surface: .messages, isMirroredLive: false, hasPendingLink: false) == "Add poll")
        #expect(Reply.resolveButtonLabel(overrideLabel: "Add reply", surface: .messages, isMirroredLive: true, hasPendingLink: true) == "Add reply")
        #expect(Reply.resolveButtonLabel(overrideLabel: nil, surface: .keyboard, isMirroredLive: true, hasPendingLink: true) == "Done · Add Maps")
        #expect(Reply.resolveButtonLabel(overrideLabel: nil, surface: .keyboard, isMirroredLive: true, hasPendingLink: false) == "Done")
        #expect(Reply.resolveButtonLabel(overrideLabel: nil, surface: .keyboard, isMirroredLive: false, hasPendingLink: false) == "Insert")
        #expect(Reply.resolveButtonLabel(overrideLabel: nil, surface: .messages, isMirroredLive: false, hasPendingLink: false) == "Add reply")
        #expect(Reply.resolveButtonLabel(overrideLabel: nil, surface: .app, isMirroredLive: false, hasPendingLink: false) == "Send")
    }

    @Test("Remote image loader enforces hard streaming byte cap, ImageIO downsampling, and decode concurrency cap")
    func remoteImageLoaderBoundsMemoryAndConcurrency() async throws {
        // 1. ImageIO downsampling shrinks a 1000x800 image to <= 160px without decoding full size into a canvas.
        let pngData = try #require(makeSyntheticPNG(width: 1000, height: 800))
        let thumb = try await FlintRemoteImageLoader.decodeThumbnail(data: pngData, maxPixelSize: 160)
        #expect(thumb.width <= 160 && thumb.height <= 160)
        #expect(thumb.width > 0 && thumb.height > 0)

        // 2. Hard byte cap rejects oversized streamed payloads.
        let oversized = Data(repeating: 0xAB, count: 4096)
        MockImageURLProtocol.payload = oversized
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockImageURLProtocol.self]
        let mockSession = URLSession(configuration: config)
        let req = URLRequest(url: URL(string: "https://flint.test/poster.png")!)
        await #expect(throws: FlintRemoteImageLoader.LoadError.payloadTooLarge) {
            _ = try await FlintRemoteImageLoader.fetchBoundedData(for: req, maxBytes: 1024, urlSession: mockSession)
        }
        let okData = try await FlintRemoteImageLoader.fetchBoundedData(for: req, maxBytes: 8192, urlSession: mockSession)
        #expect(okData.count == 4096)

        // 3. Concurrency limiter caps simultaneous decodes to maxConcurrent (2).
        let limiter = FlintImageDecodeLimiter(maxConcurrent: 2)
        let tracker = ConcurrencyTracker()
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<6 {
                group.addTask {
                    try await limiter.withPermit {
                        await tracker.enter()
                        try await Task.sleep(for: .milliseconds(25))
                        await tracker.leave()
                    }
                }
            }
            try await group.waitForAll()
        }
        #expect(await tracker.peak <= 2)
    }

    @MainActor
    @Test("Opening the Late starter twice syncs session.replyText both times without recreating FlintCanvas")
    func openingLateStarterTwiceSyncsReplyBothTimes() async throws {
        let session = FlintSession(engine: .replay())
        let canvas = FlintCanvas(session: session, onSend: { _ in })

        #if canImport(AppKit)
        let host = NSHostingView(rootView: canvas)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 390, height: 430),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.frame = NSRect(x: 0, y: 0, width: 390, height: 430)
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        #elseif canImport(UIKit)
        let host = UIHostingController(rootView: canvas)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 430))
        window.rootViewController = host
        window.makeKeyAndVisible()
        #endif

        func pumpUntilReplyEquals(_ expected: String, timeoutSeconds: Double = 3.0) async -> Bool {
            let deadline = ContinuousClock.now + .seconds(timeoutSeconds)
            while ContinuousClock.now < deadline {
                #if canImport(AppKit)
                host.layoutSubtreeIfNeeded()
                #elseif canImport(UIKit)
                host.view.setNeedsLayout()
                host.view.layoutIfNeeded()
                #endif
                if session.replyText == expected { return true }
                try? await Task.sleep(for: .milliseconds(20))
            }
            return session.replyText == expected
        }

        // First open of Late starter
        session.open(FlintStarters.late, surface: .keyboard)
        #expect(await pumpUntilReplyEquals("running 10 late, sorry"))

        // Second immediate open (done -> done skipping idle in SwiftUI) clears replyText and must resync!
        session.open(FlintStarters.late, surface: .keyboard)
        #expect(session.replyText == "")
        #expect(await pumpUntilReplyEquals("running 10 late, sorry"))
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

    private func makeSyntheticPNG(width: Int, height: Int) -> Data? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.setFillColor(red: 1.0, green: 0.35, blue: 0.12, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let cgImage = ctx.makeImage() else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }
}

private actor ConcurrencyTracker {
    private var current = 0
    private(set) var peak = 0

    func enter() {
        current += 1
        if current > peak { peak = current }
    }

    func leave() {
        current -= 1
    }
}

private final class MockImageURLProtocol: URLProtocol {
    nonisolated(unsafe) static var payload = Data()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: nil
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        // Deliver in chunks without Content-Length so the streaming byte cap is exercised directly.
        let data = Self.payload
        let chunkSize = 512
        var offset = 0
        while offset < data.count {
            let end = min(data.count, offset + chunkSize)
            client?.urlProtocol(self, didLoad: data[offset..<end])
            offset = end
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
