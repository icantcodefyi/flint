import Foundation
import OpenUI

/// Providers emit once per executed query, after coalescing identical requests.
/// Billing is separate because even an unsuccessful run can be billed.
enum ToolEvent: Sendable {
    case started(UUID, Lookup)
    case billed(Decimal)
    case settled(UUID, FlintMonidRun)
    case finished(UUID, OpenUIValue?)
}

typealias ToolObserver = @MainActor @Sendable (ToolEvent) -> Void

struct Lookup: Sendable {
    let name: String
    let provider: String
    let endpoint: String
    let area: String?
    let arguments: String

    init(_ name: String, _ args: OpenUIValue) {
        self.name = name
        provider = args[key: "provider"]?.stringValue ?? ""
        endpoint = args[key: "endpoint"]?.stringValue ?? ""
        let input = args[key: "input"]
        let fields = input?[key: "body"] ?? input
        area = fields?[key: "location"]?.stringValue?.split(separator: ",").first
            .map { String($0.prefix(35)).trimmingCharacters(in: .whitespacesAndNewlines) }
        arguments = args.jsonString
    }

    var label: String {
        if name == "monid_discover" { return "Finding sources" }
        if name == "monid_inspect" { return "Checking lookup details" }
        switch endpoint {
        case "/google/maps-places":
            if let area, !area.isEmpty { return "Looking near \(area)" }
            return "Finding places"
        case "/google/maps-reviews": return "Reading reviews"
        case "/open-meteo/forecast": return "Checking the forecast"
        case "/google-play/movies": return "Finding movies"
        case "/google/news": return "Checking the news"
        case "/coingecko/markets": return "Checking prices"
        default: return "Looking up details"
        }
    }

    func summary(_ value: OpenUIValue, request: String) -> String {
        let rows = value[key: "rows"]?.arrayValue ?? []
        let count = rows.count
        func counted(_ noun: String, _ plural: String? = nil) -> String {
            "\(count) " + (count == 1 ? noun : plural ?? noun + "s")
        }
        if name == "monid_discover" { return counted("source") }
        if name == "monid_inspect" { return counted("field") }
        switch endpoint {
        case "/google/maps-places":
            // Only claim opening days for which every displayed result has hours.
            for day in ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
            where count > 0 && request.localizedCaseInsensitiveContains(day) {
                if rows.allSatisfy({ row in
                    guard let hours = row[key: "hours_" + day]?.stringValue else { return false }
                    return hours.contains(where: \.isNumber) && !hours.localizedCaseInsensitiveContains("closed")
                }) { return counted("place") + " open " + day }
            }
            return counted("place") + (area.map { " near " + $0 } ?? "")
        case "/open-meteo/forecast": return count == 0 ? "No forecast available" : "\(count)-day forecast"
        case "/google/maps-reviews": return counted("review")
        case "/google-play/movies": return counted("movie")
        default: return counted("result")
        }
    }
}

@MainActor
final class ToolProgress {
    private var pending: [(id: UUID, lookup: Lookup, run: FlintMonidRun?)] = []
    private(set) var settledRuns: [FlintMonidRun] = []
    private(set) var summary = ""
    var status: String { pending.last?.lookup.label ?? summary }
    var isIdle: Bool { pending.isEmpty }
    var sourceLine: FlintMonidSourceLine? {
        guard live, pending.isEmpty else { return nil }
        return FlintMonidSourceLine.make(runs: settledRuns, isLive: live)
    }
    private var receipt: FlintReceipt?
    private let live: Bool

    init(live: Bool, receipt: FlintReceipt? = nil) {
        self.live = live
        self.receipt = receipt
    }

    func receive(_ event: ToolEvent, request: String) {
        switch event {
        case let .started(id, lookup):
            pending.append((id, lookup, nil))
            if live && receipt == nil {
                // A reopened card can make a lookup without calling Claude.
                receipt = FlintReceipt(text: lookup.arguments, context: nil)
                receipt?.start()
            }
            receipt?.record(tool: [lookup.name, lookup.endpoint].filter { !$0.isEmpty }.joined(separator: " "))
        case let .billed(cost):
            receipt?.record(cost: cost)
        case let .settled(id, run):
            // Encoding the tool result can still fail after the gateway settles.
            guard live, let i = pending.firstIndex(where: { $0.id == id }),
                  pending[i].lookup.name == "monid_run" else { return }
            pending[i].run = run
        case let .finished(id, result):
            guard let i = pending.firstIndex(where: { $0.id == id }) else { return }
            let (_, lookup, run) = pending.remove(at: i)
            if result != nil, let run { settledRuns.append(run) }
            summary = result.map { lookup.summary($0, request: request) } ?? "Couldn’t load live details"
        }
    }
}

/// Overlap a complete, static query with the stream. Renderer calls for the
/// same query share the task, including a failure, until the first retry.
actor ScreenTools: OpenUIToolProvider {
    private let base: any OpenUIToolProvider
    private var prepared: (id: String, task: Task<OpenUIValue, Error>)?
    private var cancelled = false

    init(_ provider: any OpenUIToolProvider) { base = provider }

    func prepare(_ name: String, arguments: OpenUIValue) {
        guard !cancelled, prepared == nil, let id = try? toolID(name, arguments) else { return }
        prepared = (id, Task { [base] in try await base.call(name, arguments: arguments) })
    }

    func call(_ name: String, arguments: OpenUIValue) async throws -> OpenUIValue {
        guard !cancelled else { throw CancellationError() }
        if let initial = prepared, try initial.id == toolID(name, arguments) {
            do { return try await initial.task.value }
            catch {
                prepared = nil
                throw error
            }
        }
        return try await base.call(name, arguments: arguments)
    }

    func cancel() async {
        cancelled = true
        prepared?.task.cancel()
        prepared = nil
        if let provider = base as? MonidProvider { await provider.cancel() }
    }
}
