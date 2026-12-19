import Foundation

/// Coordinate read/modify/write across the app and both extension processes.
/// No fallback to a private container when a keyboard lacks Full Access.
struct HistoryFile<Value: Codable>: Sendable {
    let url: URL?

    init(_ name: String, directory: URL? = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: FlintSettings.group
    )) {
        url = directory?.appending(path: name + ".json")
    }

    @discardableResult
    func update(_ edit: (inout Value?) -> Void) -> Value? {
        guard let url else { return nil }
        var value: Value?
        var error: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &error) { file in
            let original = try? Data(contentsOf: file)
            value = original.flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
            edit(&value)
            guard let value else {
                if original != nil { try? FileManager.default.removeItem(at: file) }
                return
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            guard let data = try? encoder.encode(value), data != original else { return }
            try? data.write(to: file, options: [.atomic, .completeFileProtection])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var path = file
            try? path.setResourceValues(values)
        }
        return value
    }
}

public enum FlintRecents {
    struct Entry: Codable {
        let date: Date
        let card: FlintCard
    }

    static let file = HistoryFile<[Entry]>("flint-recents")

    /// Most recently used first. Reading also removes expired cards.
    public static var cards: [FlintCard] { refresh() }

    public static func clear() { file.update { $0 = nil } }

    public static func save(_ card: FlintCard) { refresh(card) }

    @discardableResult
    static func refresh(_ card: FlintCard? = nil, now: Date = Date(),
                        in storage: HistoryFile<[Entry]> = file) -> [FlintCard] {
        let entries = storage.update { saved in
            var valid = (saved ?? []).filter {
                (0..<86400).contains(now.timeIntervalSince($0.date)) && $0.card.program != card?.program
            }
            if let card, !card.program.isEmpty,
               card.program.utf8.count + card.stateJSON.utf8.count <= 256 * 1024 {
                valid.insert(Entry(date: now, card: card), at: 0)
            }
            saved = valid.isEmpty ? nil : Array(valid.prefix(3))
        }
        return entries?.map(\.card) ?? []
    }
}

/// The latest live request, including the verbatim user turn (which may
/// contain current bindings on refinement). No keys, headers or tool outputs.
public struct FlintReceipt: Codable, Equatable, Sendable {
    let id: UUID
    public let date: Date
    public let text: String
    public let context: FlintContext?
    public let textSamples: [String]
    public private(set) var tools: [String] = []
    public private(set) var costUSD: Decimal = 0

    static let file = HistoryFile<FlintReceipt>("flint-last-request")
    public static var latest: Self? { file.update { _ in } }
    public static func clear() { file.update { $0 = nil } }

    init(text: String, context: FlintContext?, textSamples: [String] = []) {
        id = UUID()
        date = Date()
        self.text = text
        self.context = context
        self.textSamples = textSamples
    }

    func start(in storage: HistoryFile<Self> = file) {
        storage.update { $0 = self }
    }

    func record(tool: String? = nil, cost: Decimal = 0, in storage: HistoryFile<Self> = file) {
        storage.update { latest in
            guard latest?.id == id else { return }
            if let tool { latest?.tools.append(tool) }
            latest?.costUSD += cost
        }
    }
}
