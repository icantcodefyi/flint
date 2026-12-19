import Foundation
import OpenUI
import OpenUILang

/// Parse with the same schema as the renderer. A quoted "Nudges(...)" in a
/// message, an unused statement or a comment must never become an action.
struct ScreenDetails {
    private static let library = try? Library(json: LangText(FlintLibrary.library.specJSON))
    private(set) var title: String?
    private(set) var nudges: [String] = []
    private var defaults = OpenUIState([:])

    /// OpenUI defers queries until the stream ends. Overlap one self-contained
    /// read with the rest of the answer, only after the user has sent a request.
    /// Parsing the statement alone rules out references to later declarations.
    static func earlyLookup(_ line: String) -> QueryNode? {
        guard line.utf8.count <= 8192, line.contains("Query("), line.hasSuffix(")"),
              !line.contains("$"), !line.contains("@"),
              let parsed = library?.parse(LangText("root = Screen(\"Lookup\", [])\n" + line)),
              parsed.meta.errors.isEmpty, parsed.meta.unresolved.isEmpty, !parsed.meta.incomplete,
              parsed.queryStatements.count == 1, let query = parsed.queryStatements.first,
              query.complete, query.refreshAST == nil else { return nil }
        let node = parsed.toQueryNode(query, EvaluationContext(state: .empty))
        guard node.toolName == "monid_run", node.deps == nil, node.waitFor?.isEmpty != false,
              let provider = node.args[key: "provider"]?.stringValue,
              let endpoint = node.args[key: "endpoint"]?.stringValue else { return nil }
        switch (provider, endpoint) {
        case ("crawl4ai", "/google/maps-places"), ("crawl4ai", "/open-meteo/forecast"),
             ("litescrape", "/google-play/movies"): return node
        default: return nil
        }
    }

    init(_ program: String) {
        guard let result = Self.library?.parse(LangText(program)) else { return }
        let declarations = result.stateDeclarations
        let record = OpenUIValue.record(declarations.keys.map { ($0, declarations[$0] ?? .null) })
        if let initial = try? OpenUIState(json: record.jsonString) { defaults = initial }
        guard let root = result.evaluateRoot(EvaluationContext(state: result.stateDeclarations)) else { return }
        title = root.props["title"]?.stringValue
        for child in root.props["children"]?.arrayValue ?? [] {
            guard case .element(let element) = child.kind, element.typeName == "Nudges" else { continue }
            for value in element.props["options"]?.arrayValue ?? [] {
                guard let label = value.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !label.isEmpty, label.count <= 40, !label.contains(where: \.isNewline),
                      !nudges.contains(label) else { continue }
                nudges.append(label)
                if nudges.count == 3 { return }
            }
        }
    }

    func retaining(_ state: OpenUIState) -> OpenUIState {
        FlintStatePreserver.merge(previousJSON: state.json, into: defaults) ?? defaults
    }
}
