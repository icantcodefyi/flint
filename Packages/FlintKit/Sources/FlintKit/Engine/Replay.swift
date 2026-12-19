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
            ("split", ["split", "goa", "fuel", "stays"]),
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
    func call(_ name: String, arguments: OpenUIValue) async throws -> OpenUIValue {
        guard let json = try tools[toolID(name, arguments)] else { throw EngineFailure.replay }
        return try OpenUIValue(json: json)
    }
}
