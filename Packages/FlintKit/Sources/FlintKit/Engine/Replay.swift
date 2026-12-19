import Foundation
import OpenUI

struct ReplayChunk: Codable, Sendable {
    let ms: Int
    let text: String
}

struct Recording: Codable, Sendable {
    let request: String
    let chunks: [ReplayChunk]
    let tools: [String: String]

    var program: String { Claude.unfenced(chunks.map(\.text).joined()) }

    static func load(for request: String, program: String? = nil) throws -> Recording {
        let scenarios = [
            ("dinner", ["dinner", "indiranagar", "restaurant"]),
            ("split", ["split", "villa", "owe", "nights"]),
            ("rain", ["rain", "football", "forecast", "weather"]),
            ("movie", ["movie", "film", "funny", "comedy"]),
            ("airport", ["airport", "pick me up", "landing", "flight"])
        ]
        for (file, words) in scenarios where program != nil || words.contains(where: request.lowercased().contains) {
            guard let url = Bundle.module.url(forResource: file, withExtension: "json"),
                  let recording = try? JSONDecoder().decode(Self.self, from: Data(contentsOf: url)) else { continue }
            if program == nil || recording.program == program { return recording }
        }
        throw EngineFailure.replay
    }

    func play(emit: @Sendable (String) async throws -> Void) async throws {
        let start = ContinuousClock.now
        for chunk in chunks {
            try await Task.sleep(until: start.advanced(by: .milliseconds(chunk.ms)), clock: .continuous)
            try Task.checkCancellation()
            try await emit(chunk.text)
        }
    }
}

struct RecordedTools: OpenUIToolProvider {
    let tools: [String: String]
    var observer: ToolObserver? = nil
    var timed = false
    func call(_ name: String, arguments: OpenUIValue) async throws -> OpenUIValue {
        let token = UUID()
        await observer?(.started(token, Lookup(name, arguments)))
        do {
            guard let json = try tools[toolID(name, arguments)] else { throw EngineFailure.replay }
            let result = try OpenUIValue(json: json)
            if timed, let ms = result[key: "ms"]?.numberValue, (0...120_000).contains(ms) {
                try await Task.sleep(for: .milliseconds(Int(ms)))
            }
            await observer?(.finished(token, result))
            return result
        } catch {
            await observer?(.finished(token, nil))
            throw error
        }
    }
}
