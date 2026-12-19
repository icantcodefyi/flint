import Foundation
import zlib
#if !MESSAGES_TEST
import FlintKit
import Messages
import SwiftUI
#endif

// MARK: - Card transport

enum CardURL {
    enum Failure: Error { case tooLarge, malformed }
    private static let prefix = "https://flint.app/c?d="
    private static let maxURL = 5_000
    // The URL is untrusted. Limit the inflated JSON even for highly repetitive programs.
    private static let maxJSON = 64 * 1024

    static func encode(_ card: FlintCard) throws -> URL {
        var compact = card
        compact.program = card.program.trimmingCharacters(in: .whitespacesAndNewlines)
        if compact.subtitle == "" { compact.subtitle = nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let bytes = [UInt8](try encoder.encode(compact))
        guard bytes.count <= maxJSON else { throw Failure.tooLarge }
        var length = compressBound(UInt(bytes.count))
        var compressed = [UInt8](repeating: 0, count: Int(length))
        guard compress2(&compressed, &length, bytes, UInt(bytes.count), Z_BEST_COMPRESSION) == Z_OK
        else { throw Failure.malformed }
        let payload = Data(compressed.prefix(Int(length))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let string = prefix + payload
        guard string.utf8.count <= maxURL, let url = URL(string: string) else { throw Failure.tooLarge }
        return url
    }

    static func decode(_ url: URL) throws -> FlintCard {
        let string = url.absoluteString
        guard string.utf8.count <= maxURL, string.hasPrefix(prefix) else { throw Failure.malformed }
        let payload = string.dropFirst(prefix.count)
        guard !payload.isEmpty, payload.utf8.allSatisfy({
            (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
        }) else { throw Failure.malformed }
        let base64 = payload.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
            .padding(toLength: (payload.count + 3) / 4 * 4, withPad: "=", startingAt: 0)
        guard let data = Data(base64Encoded: base64) else { throw Failure.malformed }
        var output = [UInt8](repeating: 0, count: maxJSON)
        var length = UInt(maxJSON)
        var consumed = UInt(data.count)
        guard uncompress2(&output, &length, [UInt8](data), &consumed) == Z_OK, consumed == data.count
        else { throw Failure.malformed }
        let card = try JSONDecoder().decode(FlintCard.self, from: Data(output.prefix(Int(length))))
        guard !card.program.isEmpty else { throw Failure.malformed }
        _ = try CardVotes.state(card)
        return card
    }
}

// Keep transport metadata out of the runtime. A regenerated card may only contain
// the program's own state, so the controller retains the original votes separately.
struct CardVotes {
    private static let key = "_flintVotes"
    private struct Vote: Codable {
        let choice: String
        let written: Int64
    }
    private var entries: [String: Vote] = [:]
    var byParticipant: [String: String] { entries.mapValues(\.choice) }

    static func state(_ card: FlintCard) throws -> [String: Any] {
        guard let object = try JSONSerialization.jsonObject(with: Data(card.stateJSON.utf8)) as? [String: Any]
        else { throw CardURL.Failure.malformed }
        return object
    }

    static func choice(in state: [String: Any]) -> String? {
        // An unchosen poll must not count its time picker as a movie vote.
        if let vote = (state["$vote"] ?? state["vote"]) as? String {
            return vote.isEmpty ? nil : vote
        }
        let keys = ["movie", "choice", "time", "pick", "selection", "showtime", "selected", "eta", "leaveAt"]
        return keys.lazy.compactMap { key in
            (state["$" + key] ?? state[key]) as? String
        }.first { !$0.isEmpty }
    }

    mutating func merge(_ card: FlintCard) throws {
        guard let object = try Self.state(card)[Self.key] as? [String: Any] else { return }
        let data = try JSONSerialization.data(withJSONObject: object)
        let latest = try JSONDecoder().decode([String: Vote].self, from: data)
        // A later envelope can contain an older vote for someone else.
        entries.merge(latest) { old, new in old.written > new.written ? old : new }
    }

    mutating func record(_ choice: String, for participant: UUID) {
        let id = participant.uuidString
        let now = Int64(Date().timeIntervalSince1970 * 1_000)
        let last = entries[id]?.written ?? 0
        entries[id] = Vote(choice: choice, written: max(now, last == .max ? last : last + 1))
    }

    var totals: [(String, Int)] {
        Dictionary(grouping: byParticipant.values, by: { $0 }).map { ($0.key, $0.value.count) }
            .sorted { $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 > $1.1 }
    }

    func applying(to card: FlintCard) throws -> FlintCard {
        var result = card
        var state = try Self.state(card)
        state[Self.key] = entries.isEmpty ? nil : try JSONSerialization.jsonObject(with: JSONEncoder().encode(entries))
        let json = try JSONSerialization.data(withJSONObject: state, options: [.sortedKeys, .withoutEscapingSlashes])
        result.stateJSON = String(decoding: json, as: UTF8.self)
        return result
    }
}

#if !MESSAGES_TEST
// MARK: - Composer

private let accent = FlintTheme.accent

@MainActor @Observable
private final class Composer {
    var session = FlintSession()
    var prompt = ""
    var expanded = false
    var editing = false
    var showingCard = false
    var inserting = false
    var error: String?
    var votes = CardVotes()
    var selected: MSMessage?
}

private enum Suggestion: String {
    case dinner = "Dinner tonight"
    case split = "Split a bill"
    case movie = "Movie poll"

    static var current: [Self] {
        switch Calendar.current.component(.hour, from: Date()) {
        case 6..<14: [.split, .dinner, .movie]
        case 14..<20: [.dinner, .movie, .split]
        default: [.movie, .split, .dinner]
        }
    }

    var icon: String {
        switch self {
        case .dinner: "fork.knife"
        case .split: "receipt"
        case .movie: "popcorn"
        }
    }

    var prompt: String {
        switch self {
        case .dinner: "Dinner tonight? Somewhere nearby, not too pricey."
        case .split: "Split the Goa trip: ₹18,400 for stays, ₹6,200 fuel, 4 of us, Sam didn't come on day 2."
        case .movie: "Movie tonight? Poll the group on three funny movies."
        }
    }
}

private struct ComposerView: View {
    @Bindable var model: Composer
    let expand: () -> Void
    let ask: (String) -> Void
    let reset: () -> Void
    let insert: (FlintOutgoing) -> Void
    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            if model.showingCard {
                HStack {
                    Button(action: reset) {
                        Label("New", systemImage: "chevron.left").frame(minHeight: 44)
                    }
                    Spacer()
                    if !model.votes.byParticipant.isEmpty {
                        Menu {
                            ForEach(model.votes.totals, id: \.0) { name, count in
                                Text("\(name) · \(count)")
                            }
                        } label: {
                            let count = model.votes.byParticipant.count
                            Label(count == 1 ? "1 vote" : "\(count) votes", systemImage: "chart.bar.fill")
                                .frame(minHeight: 44)
                        }
                    }
                }
                .overlay {
                    if typeSize < .xxLarge {
                        Brand.Lockup(fontSize: 18, textColor: .primary)
                    }
                }
                .padding(.horizontal, 18)
                FlintCanvas(session: model.session, onSend: insert)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .disabled(model.inserting)
            } else {
                ScrollView {
                    VStack(spacing: 18) {
                        field
                        suggestions
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 18)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .animation(reduceMotion ? nil : FlintTheme.Motion.snappy, value: model.showingCard)
        .tint(accent)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .onChange(of: model.expanded) { _, expanded in
            focused = expanded && model.editing && !model.showingCard
        }
        .alert("Flint", isPresented: Binding(get: { model.error != nil },
                                            set: { if !$0 { model.error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.error ?? "") }
    }

    private var field: some View {
        HStack(spacing: 0) {
            let placeholder = "What should this chat decide?"
            if model.expanded {
                TextField(placeholder, text: $model.prompt)
                    .focused($focused)
                    .submitLabel(.go)
                    .onSubmit { submit(model.prompt) }
            } else {
                Button {
                    model.editing = true
                    expand()
                } label: {
                    Text(model.prompt.isEmpty ? placeholder : model.prompt)
                        .foregroundStyle(model.prompt.isEmpty ? .secondary : .primary)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Button { submit(model.prompt) } label: {
                Image(systemName: "arrow.up.circle.fill").font(.title)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Create card")
            .disabled(model.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26))
    }

    private var suggestions: some View {
        let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            ForEach(Suggestion.current, id: \.self) { item in
                Button { submit(item.prompt) } label: {
                    VStack(spacing: 10) {
                        Image(systemName: item.icon)
                            .font(.title2.weight(.medium))
                            .foregroundStyle(accent)
                        Text(item.rawValue)
                            .font(.subheadline.weight(.medium))
                            .minimumScaleFactor(0.9)
                            .lineLimit(2, reservesSpace: true)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 22)
                    .padding(.bottom, 6)
                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func submit(_ text: String) {
        let request = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !request.isEmpty else { return }
        focused = false
        FlintHaptics.selection()
        ask(request)
    }
}

// OpenUIView binds its runtime on appearance. A synchronous offscreen render
// would miss that lifecycle, so render the committed result without controls.
private struct CardPreview: View {
    let card: FlintCard
    let reply: String
    let votes: CardVotes

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            let count = votes.byParticipant.count
            // Messages overlays the app badge and remove button on the top corners.
            Text(card.subtitle ?? card.title)
                .font(.headline).lineLimit(2)
                .padding(.horizontal, 22)
            if count == 0 {
                Text(reply).font(.subheadline).lineLimit(4)
            } else {
                ForEach(votes.totals.prefix(3), id: \.0) { name, count in
                    HStack {
                        Text(name).lineLimit(1)
                        Spacer()
                        Text("\(count)").monospacedDigit().bold()
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(alignment: .leading) {
                        GeometryReader { geo in
                            RoundedRectangle(cornerRadius: 9)
                                .fill(FlintTheme.accentSoft)
                                .frame(width: geo.size.width * CGFloat(count) / CGFloat(votes.byParticipant.count))
                        }
                    }
                    .background(FlintTheme.surfaceTertiary, in: RoundedRectangle(cornerRadius: 9))
                }
                Label(count == 1 ? "1 vote" : "\(count) votes", systemImage: "chart.bar.fill")
                    .font(.footnote.weight(.medium)).foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FlintTheme.canvasBackground)
    }
}

// MARK: - Messages lifecycle

final class MessagesViewController: MSMessagesAppViewController {
    private let model = Composer()

    override func viewDidLoad() {
        super.viewDidLoad()
        let root = ComposerView(model: model, expand: { [weak self] in
            self?.requestPresentationStyle(.expanded)
        }, ask: { [weak self] in self?.ask($0) }, reset: { [weak self] in
            self?.reset()
            self?.requestPresentationStyle(.compact)
        }, insert: { [weak self] in self?.insert($0) })
        let host = UIHostingController(rootView: root)
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        model.expanded = presentationStyle == .expanded
        if let message = conversation.selectedMessage {
            restore(message)
        } else {
            reset()
        }
    }

    override func didSelect(_ message: MSMessage, conversation: MSConversation) {
        super.didSelect(message, conversation: conversation)
        if !model.inserting { restore(message) }
    }

    override func didReceive(_ message: MSMessage, conversation: MSConversation) {
        super.didReceive(message, conversation: conversation)
        guard let session = model.selected?.session, session == message.session,
              let url = message.url, let card = try? CardURL.decode(url) else { return }
        // Preserve the user's in-progress selection when a new vote arrives.
        try? model.votes.merge(card)
    }

    override func didTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.didTransition(to: presentationStyle)
        model.expanded = presentationStyle == .expanded
    }

    private func reset() {
        model.session.reset()
        model.prompt = ""
        model.editing = false
        model.showingCard = false
        model.votes = CardVotes()
        model.selected = nil
        model.error = nil
    }

    private func restore(_ message: MSMessage) {
        reset()
        do {
            guard let url = message.url else { throw CardURL.Failure.malformed }
            let card = try CardURL.decode(url)
            try model.votes.merge(card)
            // Opening a message must never start a paid query on the recipient's key.
            model.session = FlintSession(engine: .replay())
            model.session.open(try CardVotes().applying(to: card))
            model.selected = message
            model.showingCard = true
            if !model.expanded { requestPresentationStyle(.expanded) }
        } catch {
            model.error = "This card couldn’t be opened. Ask for a new one."
        }
    }

    private func ask(_ request: String) {
        if !model.expanded { requestPresentationStyle(.expanded) }
        model.editing = false
        model.showingCard = true
        model.session = FlintSession(engine: (FlintSettings.replayMode || FlintSettings.anthropicKey.isEmpty) ? .replay() : .live())
        let place = FlintSettings.placeLabel
        model.session.ask(request, context: FlintContext(surface: .messages, draft: request,
                          hostApp: "Messages", place: place.isEmpty ? nil : place))
    }

    private func insert(_ outgoing: FlintOutgoing) {
        guard !model.inserting, let conversation = activeConversation else { return }
        model.inserting = true
        Task {
            defer { model.inserting = false }
            do {
                if let card = outgoing.card {
                    let message = try makeMessage(card, reply: outgoing.text, participant: conversation.localParticipantIdentifier)
                    try await conversation.insert(message)
                } else {
                    try await conversation.insertText(outgoing.text)
                }
                dismiss()
            } catch CardURL.Failure.tooLarge {
                model.error = "This card is too large for Messages. Try a shorter request."
            } catch {
                model.error = "Couldn’t add this reply to Messages. Try again."
            }
        }
    }

    private func makeMessage(_ card: FlintCard, reply: String, participant: UUID) throws -> MSMessage {
        var votes = model.votes
        let layout = MSMessageTemplateLayout()
        layout.caption = card.title
        let state = try CardVotes.state(card)
        if let choice = CardVotes.choice(in: state) {
            votes.record(choice, for: participant)
            if model.selected != nil {
                layout.caption = "$\(participant.uuidString) voted \(choice)"
            }
        }
        let words = reply.split(whereSeparator: \.isWhitespace).prefix { !$0.hasPrefix("https://") }
        let summary = String((words.isEmpty ? reply : words.joined(separator: " ")).prefix(140))
        layout.subcaption = summary
        let preview = CardPreview(card: card, reply: summary, votes: votes)
            .environment(\.colorScheme, traitCollection.userInterfaceStyle == .dark ? .dark : .light)
        let renderer = ImageRenderer(content: preview.frame(width: 300))
        renderer.scale = 3
        layout.image = renderer.uiImage
        let message = MSMessage(session: model.selected?.session ?? MSSession())
        message.url = try CardURL.encode(votes.applying(to: card))
        message.layout = layout
        message.summaryText = layout.caption
        message.accessibilityLabel = "\(card.title). \(summary)"
        return message
    }
}
#endif
