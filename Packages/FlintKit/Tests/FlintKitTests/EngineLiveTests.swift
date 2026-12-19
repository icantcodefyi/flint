import Foundation
import OpenUI
import OpenUILang
import Testing
@testable import FlintKit

#if os(macOS)
enum DevKeys {
    static func read(_ name: String) throws -> String {
        let path = ResourcePaths.package.deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Config/Secrets.xcconfig")
        let secrets = try String(contentsOf: path, encoding: .utf8)
        for line in secrets.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "=", maxSplits: 1)
            if parts.count == 2 && parts[0].trimmingCharacters(in: .whitespaces) == name {
                return parts[1].trimmingCharacters(in: .whitespaces)
            }
        }
        throw EngineFailure.key
    }
}

actor Recorder {
    let start = ContinuousClock.now
    var chunks = [ReplayChunk]()
    func append(_ text: String) {
        let elapsed = start.duration(to: .now).components
        chunks.append(ReplayChunk(ms: Int(elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000), text: text))
    }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["FLINT_LIVE_CHECK"] == "1"))
func liveMessages() async throws {
    let request = try Claude.request(key: DevKeys.read("FLINT_ANTHROPIC_API_KEY"),
        model: FlintSettings.defaultModel, system: "Only output a line of OpenUI code root = Screen(\"title\").",
        turns: [Turn(role: "user", content: "A short title for dinner Saturday")])
    let recorder = Recorder()
    try await Claude.stream(request) { await recorder.append($0) }
    let chunks = await recorder.chunks
    let first = try #require(chunks.first)
    print("Claude first delta \(first.ms) ms, \(chunks.map(\.text).joined())")
}
#endif

#if os(macOS)
@Test(.enabled(if: ProcessInfo.processInfo.environment["FLINT_RECORD"] == "1"))
@MainActor func recordScenarios() async throws {
    let prompts = [
        ("dinner", "dinner saturday? somewhere near indiranagar, not too pricey"),
        ("split", "split the goa trip: 18,400 for stays, 6,200 fuel, 4 of us, sam didn't come on day 2"),
        ("movie", "movie tonight? something funny"),
        ("airport", "can you pick me up from the airport, landing 6:40")
    ]
    let filter = ProcessInfo.processInfo.environment["FLINT_SCENARIO"] ?? ""
    let library = try Library(json: LangText(FlintLibrary.library.specJSON))
    let monid = MonidProvider(key: try DevKeys.read("FLINT_MONID_API_KEY"), limit: 0.004)
    let directory = ResourcePaths.resources.appending(path: "Replays")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    for (name, prompt) in prompts where filter.isEmpty || name == filter {
        let context = FlintContext(surface: name == "movie" ? .messages : .keyboard,
                                   draft: name == "airport" ? "" : prompt, quoted: name == "airport" ? prompt : nil,
                                   localeIdentifier: "en_IN", timeZoneIdentifier: "Asia/Kolkata",
                                   place: "Indiranagar, Bengaluru")
        let request = try Claude.request(key: DevKeys.read("FLINT_ANTHROPIC_API_KEY"),
                                         model: FlintSettings.defaultModel,
                                         system: FlintPrompt.system(for: context),
                                         turns: [Turn(role: "user", content: prompt)])
        let recorder = Recorder()
        try await Claude.stream(request) { await recorder.append($0) }
        let chunks = await recorder.chunks
        let source = Claude.unfenced(chunks.map(\.text).joined())
        let first = try #require(chunks.first)
        print("\(name): first delta \(first.ms)ms, total \(chunks.last?.ms ?? 0)ms\n\(source)")
        let result = library.parse(LangText(source))
        try #require(result.meta.errors.isEmpty, "Parse errors: \(result.meta.errors)")
        try #require(!result.meta.incomplete && result.meta.unresolved.isEmpty)
        try #require(source.components(separatedBy: "Reply(").count == 2)
        var tools: [String: String] = [:]
        var ctx = EvaluationContext(state: result.stateDeclarations)
        for query in result.queryStatements {
            let node = result.toQueryNode(query, ctx)
            let id = try toolID(node.toolName, node.args)
            let value = try await monid.call(node.toolName, arguments: node.args)
            print("Monid \(node.statementId), \(value[key: "cost"]?.displayString ?? "free"), \(value[key: "count"]?.displayString ?? "0") rows")
            ctx.queryResults[node.statementId] = value
            // Retain exactly the public projection used by these screens.
            var projected = try MonidRows.object(value)
            for key in ["runId", "output", "receipt"] { projected[key] = nil }
            if let rows = projected["rows"] as? [JSONObject] {
                try #require(!rows.isEmpty)
                projected["rows"] = rows.map { row in
                    row.filter { !["phone", "website", "cid"].contains($0.key) }
                }
            }
            tools[id] = try MonidRows.encode(projected)
        }
        let recording = Recording(request: prompt, chunks: chunks, tools: tools)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(recording).write(to: directory.appending(path: name + ".json"), options: .atomic)
    }
}
#endif

#if os(macOS)
@Test(.enabled(if: ProcessInfo.processInfo.environment["FLINT_MONID_CHECK"] == "1"))
func liveMonid() async throws {
    let provider = MonidProvider(key: try DevKeys.read("FLINT_MONID_API_KEY"), limit: 0.002)
    let results = try await provider.call("monid_discover", arguments: OpenUIValue(json:
        #"{"query":"google maps reviews","limit":6}"#))
    #expect((results[key: "count"]?.numberValue ?? 0) > 0)
    for input in [
        #"{"provider":"crawl4ai","endpoint":"/google/maps-reviews","input":{"place":"ChIJPWMyqg0XrjsRxmWxcREYSZY","limit":2}}"#,
        #"{"provider":"crawl4ai","endpoint":"/open-meteo/forecast","input":{"place":"Bengaluru","days":3}}"#
    ] {
        let arguments = try OpenUIValue(json: input)
        let fields = try await provider.call("monid_inspect", arguments: arguments)
        #expect(fields[key: "readOnly"]?.boolValue == true)
        let value = try await provider.call("monid_run", arguments: arguments)
        let row = try #require(value[key: "rows"]?.arrayValue?.first)
        let columns = try MonidRows.object(row).keys.sorted()
        print("Monid \(value[key: "cost"]?.displayString ?? "unknown"), fields \(columns)")
    }
}
#endif
