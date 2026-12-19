import Foundation
import OpenUI
import OpenUILang
import Testing
@testable import FlintKit

@Suite("Flint screen lifecycle")
struct EngineRoundTwoTests {
    @Test func earlyLookupOnlyForCompleteStaticQueries() throws {
        let source = #"places = Query("monid_run", {provider: "crawl4ai", endpoint: "/google/maps-places", input: {location: "Bengaluru", limit: 3}}, {rows: []})"#
        let node = try #require(ScreenDetails.earlyLookup(source))
        #expect(node.args[key: "input"]?[key: "limit"]?.numberValue == 3)
        #expect(ScreenDetails.earlyLookup(String(source.dropLast())) == nil)
        #expect(ScreenDetails.earlyLookup(source.replacingOccurrences(of: "3", with: "$n")) == nil)
        #expect(ScreenDetails.earlyLookup(source.replacingOccurrences(of: "maps-places", with: "unknown")) == nil)
    }

    @MainActor @Test func receivedCardsStayOffline() throws {
        let session = FlintSession(engine: .live())
        var card = FlintCard(title: "Shared", program: #"""
        root = Screen("Shared", [reply])
        places = Query("monid_run", {provider: "crawl4ai", endpoint: "/google/maps-places"}, {rows: []})
        reply = Reply("Ready")
        """#, stateJSON: "{}")
        session.open(card, surface: .messages, trusted: false)
        #expect(session.phase == .done && session.program == card.program)
        #expect(FlintTools.provider(for: session) is RecordedTools)
        session.open(card)
        #expect(FlintTools.provider(for: session) is RecordedTools)
        card.program = String(repeating: "a", count: 65537)
        session.open(card, surface: .messages, trusted: false)
        #expect(session.program.isEmpty && session.context == nil)
    }

    @MainActor @Test func retryRetainsRefinementState() async {
        let session = FlintSession(engine: .replay())
        let card = FlintCard(title: "Plan", program: #"root = Screen("Plan", [])"#,
                             stateJSON: #"{"$time":"8:30"}"#)
        session.open(card, surface: .messages, trusted: false)
        session.followUp("Cheaper")
        for _ in 0..<2 {
            while session.isStreaming { await Task.yield() }
            #expect(session.phase == .failed(EngineFailure.replay.sentence))
            #expect(session.program == card.program)
            session.retry()
            #expect(session.isStreaming && session.state["$time"]?.stringValue == "8:30")
        }
        session.cancel()
        #expect(session.program == card.program && session.phase == .done)
        session.ask("Unknown", context: .init(surface: .app))
        while session.isStreaming { await Task.yield() }
        session.retry()
        #expect(session.isStreaming && session.request == "Unknown" && session.context?.surface == .app)
        session.cancel()
    }

    @Test func placeDisplayRequiresVerifiedSuffix() throws {
        let recording = try Recording.load(for: "dinner")
        let json = try #require(recording.tools.values.first)
        let rows = try #require(try OpenUIValue(json: json)[key: "rows"]?.arrayValue)
        for row in rows {
            var source = try MonidRows.object(row)
            source["display_name"] = nil
            source["reply_name"] = nil
            source["area"] = nil
            let display = MonidRows.place(source, location: "Indiranagar, Bengaluru")
            #expect(try MonidRows.encode(display) == MonidRows.encode(MonidRows.object(row)))
        }
        #expect(rows.first?[key: "display_name"]?.stringValue == "Kota Kachori")
        #expect(rows.first?[key: "area"]?.stringValue == "Indira Nagar")
        for name in ["House - Kitchen", "House - Nagar", "House Indiranagar", "House - Main St"] {
            let row = MonidRows.place(["name": name, "address": "House, Main St, Indiranagar, Bengaluru"],
                                      location: "Indiranagar, Bengaluru")
            #expect(row["display_name"] as? String == name && row["area"] == nil)
            #expect(row["reply_name"] as? String == name)
        }
    }

    @Test(arguments: [FlintFieldKind.message, .search, .url])
    func fieldAwareReplies(field: FlintFieldKind) {
        let context = FlintContext(surface: .keyboard, draft: "dinner saturday?", field: field)
        let prompt = FlintPrompt.system(for: context, samples: [])
        #expect(prompt.contains("Search field: Reply is a bare query") == (field != .message))
        #expect(prompt.contains("LAST token of Reply") == (field == .message))
        #expect(prompt.contains("PlaceCard(p.display_name"))
        #expect(prompt.contains("reply = Reply(sel ? sel.reply_name :") == (field != .message))

        let reply = "Toit, Indiranagar? https://maps.apple.com/?q=Toit"
        #expect(field.insertionText(reply) == (field == .message ? reply : "Toit, Indiranagar"))
    }

    @Test func tone() {
        let examples = [
            ("dinner saturday?", "all lowercase", false, false),
            ("I can be there at 7.", "capitalization", true, false),
            ("WHAT TIME? 👋🏽", "ALL CAPS", false, true),
            ("sat ko dinner? indiranagar side", "all lowercase", false, false)
        ]
        for (draft, casing, stop, emoji) in examples {
            let context = FlintContext(surface: .keyboard, draft: draft)
            let prompt = FlintPrompt.system(for: context, samples: ["hey", "free?", "ok", "unused sample"])
            #expect(prompt.contains(casing))
            #expect(prompt.contains(stop ? "End the prose with a full stop" : "No trailing full stop"))
            #expect(prompt.contains(emoji ? "At most one emoji" : "No emoji"))
            #expect(prompt.contains("Never translate") && prompt.contains("Hinglish"))
            #expect(prompt.contains("one paragraph") && prompt.contains("200 characters"))
            #expect(prompt.contains("LAST token") && prompt.contains("No restaurant amounts"))
            #expect(prompt.contains("Nudges(") && prompt.contains("hey") && !prompt.contains("unused sample"))
        }
        let context = FlintContext(surface: .keyboard, draft: "go?", quoted: "❤️")
        #expect(ReplyTone(context).allowsEmoji)
        #expect(!ReplyTone(.init(surface: .keyboard, draft: "7:45 #1 ₹500")).allowsEmoji)
        #expect(ReplyTone(.init(surface: .keyboard, quoted: "hello.")).finalStop)
    }

    @MainActor @Test func overlappingQuerySharesOneResult() async throws {
        let progress = ToolProgress(live: false)
        let args = try OpenUIValue(json: #"{"endpoint":"/open-meteo/forecast"}"#)
        let id = try toolID("monid_run", args)
        var calls = 0
        let base = RecordedTools(tools: [id: #"{"ms":50,"rows":[{},{},{}]}"#], observer: { event in
            if case .started = event { calls += 1 }
            progress.receive(event, request: "rain")
        }, timed: true)
        let tools = ScreenTools(base)
        let start = ContinuousClock.now
        await tools.prepare("monid_run", arguments: args)
        async let first = tools.call("monid_run", arguments: args)
        async let second = tools.call("monid_run", arguments: args)
        let values = try await [first, second]
        #expect(values.first == values.last)
        #expect(calls == 1 && progress.status == "3-day forecast")
        #expect(ContinuousClock.now - start >= .milliseconds(49))
        await tools.cancel()
        await #expect(throws: CancellationError.self) { try await tools.call("monid_run", arguments: args) }
    }

    @MainActor @Test func dinnerReplayLifecycle() async throws {
        let session = FlintSession(engine: .replay())
        session.ask("dinner saturday?", context: .init(surface: .keyboard, draft: "dinner saturday?"))
        let deadline = ContinuousClock.now + .seconds(20)
        var looking = false
        while ContinuousClock.now < deadline {
            if session.statusLine == "Looking near Indiranagar" { looking = true }
            if session.phase == .done && session.statusLine == "3 places open Saturday" { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(looking)
        #expect(session.phase == .done && session.statusLine == "3 places open Saturday")
        #expect(session.nudges.count == 3)
        session.reset()
        #expect(session.statusLine.isEmpty && session.nudges.isEmpty)
    }

    @Test func storage() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storage = HistoryFile<[FlintRecents.Entry]>("cards", directory: directory)
        let start = Date(timeIntervalSince1970: 1000)
        func cards(_ index: Int? = nil, seconds: Double = 0) -> [FlintCard] {
            let card = index.map { FlintCard(title: "Test", program: "screen \($0)", stateJSON: "{\"v\":\(seconds)}") }
            return FlintRecents.refresh(card, now: start.addingTimeInterval(seconds), in: storage)
        }
        for i in 1...4 { _ = cards(i) }
        #expect(cards().map(\.program) == ["screen 4", "screen 3", "screen 2"])
        _ = cards(3, seconds: 1)
        #expect(cards(seconds: 1).first?.stateJSON == "{\"v\":1.0}")
        #expect(cards(seconds: 86400).map(\.program) == ["screen 3"])
        #expect(cards(seconds: 86401).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: try #require(storage.url).path))

        let receiptFile = HistoryFile<FlintReceipt>("receipt", directory: directory)
        let first = FlintReceipt(text: "first", context: nil)
        first.start(in: receiptFile)
        let receipt = FlintReceipt(text: "  kal?\n👋  ", context: nil)
        receipt.start(in: receiptFile)
        receipt.record(tool: "monid_run /google/maps-places", in: receiptFile)
        receipt.record(cost: 0.00086, in: receiptFile)
        first.record(cost: 0.05, in: receiptFile)
        let stored = try #require(receiptFile.update { _ in })
        #expect(stored.text == receipt.text)
        #expect(stored.tools == ["monid_run /google/maps-places"])
        #expect(stored.costUSD == 0.00086)
        receiptFile.update { $0 = nil }
        receipt.record(cost: 0.01, in: receiptFile)
        #expect(receiptFile.update { _ in } == nil)
    }

    @MainActor @Test func toolStatus() throws {
        let progress = ToolProgress(live: false)
        let places = Lookup("monid_run", try OpenUIValue(json:
            #"{"endpoint":"/google/maps-places","input":{"location":"Indiranagar, Bengaluru"}}"#))
        let weather = Lookup("monid_run", .object(["endpoint": .string("/open-meteo/forecast")]))
        let a = UUID(), b = UUID()
        func send(_ event: ToolEvent) { progress.receive(event, request: "dinner saturday?") }
        send(.started(a, places))
        #expect(progress.status == "Looking near Indiranagar")
        send(.started(b, weather))
        #expect(progress.status == "Checking the forecast")
        send(.finished(b, nil))
        #expect(progress.status == places.label)
        let rows = [OpenUIValue](repeating: .object(["hours_Saturday": .string("8 AM–10 PM")]), count: 3)
        send(.finished(a, .object(["rows": .array(rows)])))
        #expect(progress.status == "3 places open Saturday")
        let unknown = OpenUIValue.object(["rows": .array([.object(["hours_Saturday": .string("Closed")])])])
        #expect(places.summary(unknown, request: "Saturday") == "1 place near Indiranagar")
        #expect(places.summary(unknown, request: "Friday") == "1 place near Indiranagar")
    }

    @MainActor @Test func parsedNudgesAndRetainedBindings() throws {
        let program = #"""
        root = Screen("Dinner", [times, picks, reply])
        $time = "8:00"
        times = Choices(["8:00","8:30"], $time)
        labels = [" Later ", "Later", "", "Closer", "Cheaper", "Overflow"]
        picks = Nudges(labels)
        reply = Reply("Nudges(ignored) " + $time)
        """#
        let details = ScreenDetails(program)
        #expect(details.nudges == ["Later", "Closer", "Cheaper"])
        let state = OpenUIState(["$time": .string("8:30"), "$stale": .number(1)])
        let kept = details.retaining(state)
        #expect(kept.keys == ["$time"] && kept["$time"]?.stringValue == "8:30")
        let session = FlintSession(engine: .replay())
        session.open(.init(title: "Dinner", program: program, stateJSON: state.json), surface: .keyboard)
        #expect(session.nudges == details.nudges && session.context?.surface == .keyboard)
        session.followUp("Closer")
        #expect(session.isStreaming && session.program.isEmpty && session.state == state)
        session.cancel()
        #expect(session.phase == .done && session.program == program && session.state == state)
        session.reset()
        #expect(session.statusLine.isEmpty && session.nudges.isEmpty)
    }

    @MainActor @Test func offlineStarters() throws {
        let library = try Library(json: LangText(FlintLibrary.library.specJSON), functions: [
            "Join": LibraryFunction { args in
                .string((args["items"]?.arrayValue ?? []).compactMap(\.stringValue)
                    .joined(separator: args["separator"]?.stringValue ?? ", "))
            },
            "FormatPrice": LibraryFunction { args in
                .string(FlintSplitMath.formatCurrency(args["amount"]?.numberValue ?? 0))
            }
        ])
        let session = FlintSession(engine: .live())
        let starters = [(FlintStarters.late, "running 10 late, sorry"),
                        (FlintStarters.when, "i can do thu or sat after 7"),
                        (FlintStarters.split, "₹1,200 each")]
        for (starter, expected) in starters {
            let parsed = library.parse(LangText(starter.program))
            #expect(parsed.queryStatements.isEmpty && parsed.mutationStatements.isEmpty)
            #expect(parsed.meta.errors.isEmpty && !parsed.meta.incomplete && parsed.meta.unresolved.isEmpty)
            let root = try #require(parsed.evaluateRoot(EvaluationContext(state: parsed.stateDeclarations)))
            let child = try #require(root.props["children"]?.arrayValue?.last)
            guard case .element(let reply) = child.kind else { Issue.record("Missing reply"); continue }
            #expect(reply.props["text"]?.stringValue == expected)
            session.open(starter)
            #expect(FlintTools.provider(for: session) is RecordedTools)
            #expect(session.phase == .done && session.program == starter.program)
        }
    }
}
