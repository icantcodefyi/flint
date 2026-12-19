import Foundation
import OpenUI
import OpenUILang
import Testing
@testable import FlintKit

@Suite("Flint engine")
struct EngineTests {
    @Test func eventFraming() throws {
        let sse = """
        : hello
        event: ping
        data: {"type":"ping"}

        event: content_block_delta
        data: {"type":"content_block_delta",
        data: "delta":{"type":"text_delta","text":"₹🍴"}}

        event: message_stop
        data: {"type":"message_stop"}


        """
        for ending in ["\r\n", "\r", "\n"] {
            let bytes = Array(sse.replacingOccurrences(of: "\n", with: ending).utf8)
            for split in [1, 7, 32, bytes.count - 1] {
                var parser = MessagesSSE()
                var events = [MessagesSSE.Event]()
                for start in stride(from: 0, to: bytes.count, by: split) {
                    for byte in bytes[start...].prefix(split) {
                        if let event = try parser.push(byte) { events.append(event) }
                    }
                }
                #expect(events == [.text("₹🍴"), .stop])
            }
        }
    }

    @Test func failures() {
        func parse(_ json: String) throws {
            var parser = MessagesSSE()
            for byte in "data: \(json)\n\n".utf8 { _ = try parser.push(byte) }
        }
        #expect(throws: EngineFailure.busy) {
            try parse(#"{"type":"error","error":{"type":"overloaded_error"}}"#)
        }
        #expect(throws: EngineFailure.refusal) {
            try parse(#"{"type":"message_delta","delta":{"stop_sequence":null,"stop_reason":"refusal"}}"#)
        }
        #expect(throws: EngineFailure.length) {
            try parse(#"{"type":"message_delta","delta":{"stop_reason":"max_tokens"}}"#)
        }
        #expect(EngineFailure.http(401) == .key)
        #expect(EngineFailure.http(429) == .rate)
        #expect(EngineFailure.http(529) == .busy)
    }

    @Test func messagesRequest() throws {
        let request = try Claude.request(key: "test", model: FlintSettings.defaultModel, system: "system",
            turns: [Turn(role: "user", content: "ask"), Turn(role: "assistant", content: "answer"),
                    Turn(role: "user", content: "change")])
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "test")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        #expect(request.value(forHTTPHeaderField: "anthropic-beta") == "server-side-fallback-2026-07-01")
        let data = try #require(request.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? JSONObject)
        #expect(json["model"] as? String == "claude-opus-5-5")
        #expect(json["max_tokens"] as? Int == 8000)
        #expect(json["fallbacks"] as? String == "default")
        #expect(json["stream"] as? Bool == true)
        #expect((json["output_config"] as? [String: String]) == ["effort": "low"])
        #expect(json["temperature"] == nil && json["thinking"] == nil)
        let turns = try #require(json["messages"] as? [[String: String]])
        #expect(turns.compactMap { $0["role"] } == ["user", "assistant", "user"])
    }

    @Test func fences() {
        #expect(Claude.unfenced("  ```openui-lang\nroot = Screen()\n```\n") == "root = Screen()")
        #expect(Claude.unfenced("```ope") == "")
        #expect(Claude.unfenced("x = \"a`b\"") == "x = \"a`b\"")
        #expect(Claude.unfenced("root\n``") == "root")
    }

    @Test func pricingAndReservations() throws {
        let rate: JSONObject = ["type": "PER_CALL", "amount": ["value": 0.00013]]
        let tier: JSONObject = ["type": "TIERED", "default": rate, "tiers": [
            ["when": ["price": true], "price": ["type": "PER_CALL", "amount": ["value": 0.00073]]]
        ]]
        let byResult: JSONObject = ["type": "PER_RESULT", "amount": ["value": 0.0002], "flatFee": ["value": 0.00005]]
        #expect(try Pricing.quote(tier, input: ["price": true]) == Decimal(string: "0.00086"))
        #expect(try Pricing.quote(tier, input: [:]) == 0.00013)
        #expect(try Pricing.quote(byResult, input: ["limit": 3]) == 0.00065)
        #expect(throws: MonidFailure.costLimit) { try Pricing.quote(byResult, input: [:]) }
        #expect(Pricing.billed(["billing": ["actualCost": ["value": 140, "unit": "MICRO_DOLLAR"]]]) == 0.00014)
        var budget = ScreenBudget()
        let cap = try budget.reserve(0.04)
        #expect(cap == 0.05)
        #expect(throws: MonidFailure.costLimit) { try budget.reserve(0.001) }
        budget.settle(cap: cap, cost: 0.04)
        #expect(throws: MonidFailure.costLimit) { try budget.reserve(0.01001) }
        #expect(try budget.reserve(0.01) == 0.01)
    }

    @Test func rowsAndReadOnly() throws {
        #expect(MonidRows.weekday("2026-12-20") == "Sunday")
        #expect(MonidRows.weekday("2026-02-30") == nil)
        let input: JSONObject = ["reviews": [["author": ["name": "Pat"], "tags": ["a", "b"],
            "detail": String(repeating: "a", count: 500), "rating": 4] as JSONObject]]
        let row = try #require(MonidRows.rows(input)?.first)
        #expect(row["author_name"] as? String == "Pat")
        #expect(row["tags"] as? String == "a, b")
        #expect(row["rating"] as? Int == 4)
        #expect((row["detail"] as? String)?.count == 400)
        let safe: JSONObject = ["method": "POST", "provider": "crawl4ai", "endpoint": "/google/maps-places"]
        #expect(MonidRows.readOnly(safe))
        for change: JSONObject in [["method": "DELETE"], ["endpoint": "/payments/send"], ["tags": ["payments"]],
                                   ["readOnly": false], ["sideEffects": true], ["endpoint": "/unknown"]] {
            let changed = safe.merging(change) { _, new in new }
            #expect(!MonidRows.readOnly(changed))
        }
    }

    @Test func replayClock() async throws {
        let stream = Recording(request: "test", chunks: [.init(ms: 10, text: "a"), .init(ms: 45, text: "b")], tools: [:])
        let start = ContinuousClock.now
        try await stream.play { value in
            if value == "b" { #expect(ContinuousClock.now - start >= .milliseconds(44)) }
        }
        #expect(stream.program == "ab")
    }

    @MainActor @Test func cancelAndRestore() async throws {
        let session = FlintSession(engine: .replay())
        session.ask("dinner", context: .init(surface: .keyboard))
        #expect(session.phase == .thinking)
        session.cancel()
        #expect(session.phase == .idle)
        let card = FlintCard(title: "Movie", program: "root = Screen(\"Vote\", [])", stateJSON: #"{"$vote":"Bob"}"#)
        session.open(card)
        await Task.yield()
        #expect(session.phase == .done)
        #expect(session.state["$vote"]?.stringValue == "Bob")
        #expect(session.program == card.program)
        session.reset()
        #expect(session.program.isEmpty && session.context == nil && session.state.keys.isEmpty)
    }
}

@Suite("Recorded screens")
struct RecordedScreens {
    @Test(arguments: ["dinner", "movie", "split", "rain", "airport"])
    func rendersWithRecordedQueries(_ name: String) async throws {
        let library = try Library(json: LangText(FlintLibrary.library.specJSON), functions: [
            "FormatPrice": LibraryFunction { args in
                .string(FlintSplitMath.formatCurrency(args["amount"]?.numberValue ?? 0,
                                                       currency: args["currency"]?.stringValue ?? "₹"))
            },
            "SplitSummary": LibraryFunction { args in
                let shares = try args["shares"]?.decode([String: Double].self) ?? [:]
                return .string(FlintSplitMath.summary(total: args["total"]?.numberValue ?? 0, shares: shares))
            }
        ])
        let recording = try Recording.load(for: name)
        #expect(recording.chunks.map(\.ms) == recording.chunks.map(\.ms).sorted())
        if name != "airport" {
            let details = ScreenDetails(recording.program)
            #expect((1...3).contains(details.nudges.count))
            #expect(!recording.program.contains("@upi"))
            #expect(try Recording.load(for: recording.request).program == recording.program)
        }
        let result = library.parse(LangText(recording.program))
        #expect(result.meta.errors.isEmpty)
        #expect(!result.meta.incomplete && result.meta.unresolved.isEmpty)
        var store = Store()
        store.initialize(defaults: result.stateDeclarations, persisted: .empty)
        var ctx = EvaluationContext(state: store.snapshot) { error in
            Issue.record("Evaluation failed: \(error.message)")
        }
        let provider = RecordedTools(tools: recording.tools)
        for query in result.queryStatements {
            let node = result.toQueryNode(query, ctx)
            let data = try await provider.call(node.toolName, arguments: node.args)
            #expect((data[key: "rows"]?.arrayValue?.count ?? 0) >= 3)
            ctx.queryResults[node.statementId] = data
        }

        func reply(_ context: EvaluationContext) throws -> String {
            let root = try #require(result.evaluateRoot(context))
            #expect(root.typeName == "Screen")
            let items = root.props["children"]?.arrayValue ?? []
            let children = items.compactMap { item -> ElementNode? in
                if case .element(let node) = item.kind { return node }
                return nil
            }
            #expect(children.filter { $0.typeName == "Reply" }.count == 1)
            let last = try #require(children.last)
            #expect(last.typeName == "Reply")
            let text = try #require(last.props["text"]?.stringValue)
            #expect(!text.isEmpty && !text.contains("undefined") && !text.contains("null"))
            return text
        }

        let initial = try reply(ctx)
        if name == "dinner" {
            var toit = ctx
            let id = try #require(ctx.queryResults.keys.first)
            toit.queryResults[id] = try OpenUIValue(json: #"{"rows":[{"name":"Toit, Indiranagar","display_name":"Toit","reply_name":"Toit, Indiranagar","area":"Indiranagar","url":"https://maps.google.com/?q=Toit"}]}"#)
            #expect(try reply(toit).contains("at Toit, Indiranagar"))
            #expect(initial.contains("at Kota Kachori, Indira Nagar"))
            let first = try #require(ctx.queryResults[id]?[key: "rows"]?.arrayValue?.first)
            #expect(initial.hasSuffix(try #require(first[key: "url"]?.stringValue)))
            var empty = ctx
            empty.queryResults = [:]
            let pending = try reply(empty)
            #expect(!pending.contains("https://") && !pending.contains(" at "))
        }
        if name == "movie" {
            let value = try #require(recording.tools.values.first)
            let row = try #require(try OpenUIValue(json: value)[key: "rows"]?.arrayValue?.first)
            let title = try #require(row[key: "title"]?.stringValue)
            _ = store.set("$vote", .string(title))
            ctx.state = store.snapshot
            let voted = try reply(ctx)
            #expect(voted.contains(title))
        }
        if name == "split" {
            #expect(initial == "₹5,257 each, Sam ₹2,629")
            let variable = try #require(store.snapshot.keys.first { store.snapshot[$0]?[key: "Sam"] != nil })
            _ = store.set(variable, .object(["You": .number(2), "Riya": .number(2),
                                             "Dev": .number(2), "Sam": .number(2)]))
        } else {
            let time = try #require(store.snapshot.keys.first { $0 == "$time" || store.snapshot[$0]?.stringValue?.contains(":") == true })
            _ = store.set(time, .string("11:45"))
        }
        ctx.state = store.snapshot
        let updated = try reply(ctx)
        #expect(initial != updated)
        if name == "split" { #expect(updated.contains("₹4,600")) }
        if name == "rain" {
            #expect(initial.contains("%") && !initial.contains("undefined"))
            #expect(initial.contains("sunday"))
            let data = try #require(recording.tools.values.first)
            let rows = try #require(try OpenUIValue(json: data)[key: "rows"]?.arrayValue)
            for row in rows {
                let day = try #require(row[key: "weekday"]?.stringValue)
                let rain = try #require(row[key: "precipitation_chance"]?.displayString)
                _ = store.set("$day", .string(day))
                ctx.state = store.snapshot
                let message = try reply(ctx)
                #expect(message.contains(day.lowercased()) && message.contains(rain + "%"))
            }
        }
        if name == "dinner" {
            let data = try #require(recording.tools.values.first)
            let rows = try #require(try OpenUIValue(json: data)[key: "rows"]?.arrayValue)
            for row in rows {
                let place = try #require(row[key: "name"]?.stringValue)
                let replyName = try #require(row[key: "reply_name"]?.stringValue)
                let url = try #require(row[key: "url"]?.stringValue)
                _ = store.set("$place", .string(place))
                ctx.state = store.snapshot
                let message = try reply(ctx)
                #expect(message.hasSuffix(url) && message.contains(replyName))
                #expect(!message.contains("₹") && message.count <= 200)
                let prose = String(message.dropLast(url.count))
                #expect(prose.hasPrefix("dinner saturday?"))
                #expect(prose.filter(ReplyTone.isEmoji).isEmpty)
            }
        }
    }

    @MainActor @Test func bundledSession() async throws {
        let session = FlintSession(engine: .replay())
        session.ask("airport", context: .init(surface: .keyboard))
        let timeout = ContinuousClock.now + .seconds(15)
        var streamed = false
        while session.isStreaming && ContinuousClock.now < timeout {
            if session.phase == .streaming { streamed = true }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(streamed && session.phase == .done)
        #expect(try session.program == Recording.load(for: "airport").program)
    }
}
