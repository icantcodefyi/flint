import Foundation

enum EngineFailure: Error, Equatable {
    case key, busy, rate, refusal, length, offline, incomplete, replay, rejected

    var sentence: String {
        switch self {
        case .key: "Check your Anthropic key in Flint settings."
        case .busy: "Claude is busy, please try again shortly."
        case .rate: "Too many requests, try again in a minute."
        case .refusal: "Claude couldn’t help with that request."
        case .length: "That screen was too long, try a simpler request."
        case .offline: "Check your connection and try again."
        case .incomplete: "The screen was interrupted, please try again."
        case .replay: "No recording is available for this request."
        case .rejected: "Check the model in Flint settings and try again."
        }
    }

    static func http(_ status: Int) -> Self {
        switch status {
        case 401, 403: .key
        case 429: .rate
        case 500...599: .busy
        default: .rejected
        }
    }
}

/// Frame bytes before decoding so a split UTF-8 scalar is never replaced.
/// A blank line dispatches the joined data fields, including across CRLF boundaries.
struct MessagesSSE {
    enum Event: Equatable { case text(String), stop }
    private var line = Data()
    private var fields = [String]()
    private var name = ""
    private var afterCR = false
    private var size = 0

    mutating func push(_ byte: UInt8) throws -> Event? {
        defer { afterCR = byte == 13 }
        if byte == 10 && afterCR { return nil }
        size += 1
        guard size <= 512 * 1024 else { throw EngineFailure.length }
        guard byte == 10 || byte == 13 else {
            line.append(byte)
            return nil
        }
        if !line.isEmpty {
            let field = String(decoding: line, as: UTF8.self)
            line.removeAll(keepingCapacity: true)
            let parts = field.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            let raw = parts.count > 1 ? parts[1] : ""
            let value = String(raw.first == " " ? raw.dropFirst() : raw)
            if parts.first == "event" { name = value }
            if parts.first == "data" { fields.append(value) }
            return nil
        }

        defer { fields.removeAll(keepingCapacity: true); name = ""; size = 0 }
        guard !fields.isEmpty, name != "ping" else { return nil }
        let data = Data(fields.joined(separator: "\n").utf8)
        guard let event = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw EngineFailure.incomplete
        }
        let delta = event["delta"] as? [String: Any] ?? [:]
        switch event["type"] as? String ?? name {
        case "content_block_delta":
            if delta["type"] as? String == "text_delta", let text = delta["text"] as? String { return .text(text) }
        case "message_delta":
            switch delta["stop_reason"] as? String {
            case "refusal": throw EngineFailure.refusal
            case "max_tokens", "model_context_window_exceeded": throw EngineFailure.length
            default: break
            }
        case "message_stop": return .stop
        case "error":
            let error = event["error"] as? [String: Any]
            switch error?["type"] as? String {
            case "authentication_error", "permission_error": throw EngineFailure.key
            case "rate_limit_error": throw EngineFailure.rate
            case "overloaded_error", "api_error": throw EngineFailure.busy
            default: throw EngineFailure.incomplete
            }
        default: break
        }
        return nil
    }
}

struct Turn: Codable, Sendable {
    let role: String
    let content: String
}

/// Reject redirects on authenticated requests. Keep chat text out of disk caches.
final class FlintTransport: NSObject, URLSessionTaskDelegate {
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 40
        config.timeoutIntervalForResource = 120
        return URLSession(configuration: config, delegate: FlintTransport(), delegateQueue: nil)
    }()

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}

enum Claude {
    static func request(key: String, model: String, system: String, turns: [Turn]) throws -> URLRequest {
        guard !key.isEmpty else { throw EngineFailure.key }
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.allHTTPHeaderFields = [
            "Content-Type": "application/json", "Accept": "text/event-stream",
            "x-api-key": key, "anthropic-version": "2026-10-21",
            "anthropic-beta": "server-side-fallback-2026-07-01"
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model, "max_tokens": 8000, "stream": true,
            "fallbacks": "default", "output_config": ["effort": "low"],
            "system": system, "messages": turns.map { ["role": $0.role, "content": $0.content] }
        ])
        return request
    }

    static func stream(_ request: URLRequest, emit: @Sendable (String) async throws -> Void) async throws {
        let (bytes, response) = try await FlintTransport.session.bytes(for: request)
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse else { throw EngineFailure.incomplete }
        guard http.statusCode == 200 else { throw EngineFailure.http(http.statusCode) }
        var parser = MessagesSSE()
        for try await byte in bytes {
            guard let event = try parser.push(byte) else { continue }
            try Task.checkCancellation()
            switch event {
            case .text(let text): try await emit(text)
            case .stop: return
            }
        }
        throw EngineFailure.incomplete
    }

    static func unfenced(_ text: String) -> String {
        var source = text[...].drop(while: { $0.isWhitespace })
        if source.hasPrefix("```") {
            guard let end = source.firstIndex(where: { $0.isNewline }) else { return "" }
            source = source[source.index(after: end)...]
        }
        while source.last?.isWhitespace == true || source.last == "`" { source.removeLast() }
        return String(source)
    }
}
