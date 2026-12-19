import Foundation
import zlib
#if !MESSAGES_TEST
import FlintKit
import Messages
import OpenUI
import OpenUILang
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

// Only the originating device's local identifier travels as the author.
// Remote identifiers are scoped to the *viewer's* device, so never compare them.
struct PollInfo: Codable, Equatable {
    let author: UUID
    let people: Int
    let options: [String]
    var maps: String?
    var isTime = false

    var mapsURL: URL? {
        guard let maps, let url = URL(string: maps), url.scheme == "https",
              let host = url.host?.lowercased(),
              ["maps.apple.com", "maps.google.com", "maps.app.goo.gl"].contains(host)
                || (["google.com", "www.google.com"].contains(host) && url.path.hasPrefix("/maps"))
        else { return nil }
        return url
    }

    static func day(in title: String) -> String? {
        ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday", "Tonight", "Tomorrow"]
            .first { title.localizedCaseInsensitiveContains($0) }
    }

    func plan(_ choice: String, card: FlintCard) -> String {
        let detail = card.subtitle ?? ""
        let day = Self.day(in: card.title)
        let title = isTime ? "\(day ?? card.title) \(choice)" : choice
        return detail.isEmpty || title.contains(detail) ? title : "\(title) · \(detail)"
    }
}

// The program receives only its own bindings. In particular, $vote is always
// local, even when the last writer of the shared card was someone else.
struct CardVotes {
    private static let key = "_flintVotes"
    private static let pollKey = "_flintPoll"
    private static let lockKey = "_flintLock"
    private struct Vote: Codable {
        let choice: String
        let written: Int64
    }
    private var entries: [String: Vote] = [:]
    private(set) var poll: PollInfo?
    private(set) var locked: String?
    var byParticipant: [String: String] { entries.mapValues(\.choice) }

    init(poll: PollInfo? = nil) { self.poll = poll }

    static func state(_ card: FlintCard) throws -> [String: Any] {
        guard let object = try JSONSerialization.jsonObject(with: Data(card.stateJSON.utf8)) as? [String: Any]
        else { throw CardURL.Failure.malformed }
        return object
    }

    static func choice(in state: [String: Any]) -> String? {
        if let vote = (state["$vote"] ?? state["vote"]) as? String {
            return vote.isEmpty ? nil : vote
        }
        let keys = ["movie", "choice", "time", "pick", "selection", "showtime", "selected", "eta", "leaveAt"]
        return keys.lazy.compactMap { key in
            (state["$" + key] ?? state[key]) as? String
        }.first { !$0.isEmpty }
    }

    mutating func merge(_ card: FlintCard) throws {
        guard locked == nil else { return }
        let state = try Self.state(card)
        func decode<T: Decodable>(_ type: T.Type, key: String) throws -> T? {
            guard let raw = state[key] else { return nil }
            guard let object = raw as? [String: Any] else { throw CardURL.Failure.malformed }
            return try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: object))
        }
        let incoming = try decode(PollInfo.self, key: Self.pollKey)
        if let incoming {
            guard poll == nil || poll == incoming,
                  incoming.people > 0, incoming.options.count >= 2,
                  Set(incoming.options).count == incoming.options.count,
                  incoming.options.allSatisfy({ !$0.isEmpty })
            else { throw CardURL.Failure.malformed }
        } else if poll != nil { throw CardURL.Failure.malformed }
        let latest = try decode([String: Vote].self, key: Self.key) ?? [:]
        guard latest.allSatisfy({ id, vote in
            UUID(uuidString: id)?.uuidString == id && !vote.choice.isEmpty &&
                (incoming?.options.contains(vote.choice) ?? true)
        }) else { throw CardURL.Failure.malformed }
        if let lock = state[Self.lockKey] {
            guard incoming != nil, let winner = lock as? String,
                  latest.values.contains(where: { $0.choice == winner }) else { throw CardURL.Failure.malformed }
            // A lock freezes the exact tally the sender confirmed.
            entries = latest
            locked = winner
        } else {
            entries.merge(latest) { old, new in
                (old.written, old.choice) > (new.written, new.choice) ? old : new
            }
        }
        poll = incoming
    }

    @discardableResult
    mutating func record(_ choice: String, for participant: UUID) -> Bool {
        guard locked == nil, !choice.isEmpty,
              poll?.options.contains(choice) ?? true else { return false }
        let id = participant.uuidString
        let now = Int64(Date().timeIntervalSince1970 * 1_000)
        let last = entries[id]?.written ?? 0
        entries[id] = Vote(choice: choice, written: max(now, last == .max ? last : last + 1))
        return true
    }

    mutating func lock(_ choice: String, by participant: UUID) -> Bool {
        guard locked == nil, poll?.author == participant, byParticipant.values.contains(choice) else { return false }
        locked = choice
        return true
    }

    // Staging a session update must never commit a vote or lock to the original.
    func proposing(_ choice: String, by participant: UUID, locking: Bool, selection: String?) -> Self? {
        var draft = self
        if locking {
            if let selection, poll?.options.contains(selection) == true {
                draft.record(selection, for: participant)
            }
            guard draft.lock(choice, by: participant) else { return nil }
        } else if !draft.record(choice, for: participant) { return nil }
        return draft
    }

    var totals: [(String, Int)] {
        Dictionary(grouping: byParticipant.values, by: { $0 }).map { ($0.key, $0.value.count) }
            .sorted { $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 > $1.1 }
    }

    func applying(to card: FlintCard, for reader: UUID? = nil) throws -> FlintCard {
        var result = card
        var state = try Self.state(card)
        let exporting = reader == nil
        state[Self.key] = !exporting || entries.isEmpty ? nil : try JSONSerialization.jsonObject(with: JSONEncoder().encode(entries))
        state[Self.pollKey] = try exporting ? poll.map { try JSONSerialization.jsonObject(with: JSONEncoder().encode($0)) } : nil
        state[Self.lockKey] = exporting ? locked : nil
        if poll != nil {
            state["$vote"] = reader.flatMap { byParticipant[$0.uuidString] } ?? ""
        }
        let json = try JSONSerialization.data(withJSONObject: state, options: [.sortedKeys, .withoutEscapingSlashes])
        result.stateJSON = String(decoding: json, as: UTF8.self)
        return result
    }
}

enum MessageAction: String {
    case timePoll = "Create time poll"
    case vote = "Add vote"
    case reply = "Add reply"
    case invitation = "Add poll"

    static func bottom(nativePoll: Bool) -> Self {
        nativePoll ? .invitation : .reply
    }
}

#if !MESSAGES_TEST
private let accent = FlintTheme.accent

// Capture the already-paid results for the lifetime of a single composer.
// A shared poll needs the actual option labels even for Query + @Each.
// Do not run a second request or transmit the rest of a Monid response.
private struct CapturingTools: OpenUIToolProvider {
    let tools: any OpenUIToolProvider
    let remember: @MainActor @Sendable (String, OpenUIValue) -> Void

    func call(_ name: String, arguments: OpenUIValue) async throws -> OpenUIValue {
        let value = try await tools.call(name, arguments: arguments)
        await remember(name + arguments.jsonString, value)
        return value
    }
}

private struct ScreenPoll {
    private static let library = try? Library(json: LangText(FlintLibrary.library.specJSON))
    let title: String
    let subtitle: String
    let labels: [String]
    let maps: String?
    let isTime: Bool
    let nativePoll: Bool
    let senderChoice: String?

    @MainActor
    init?(session: FlintSession, results: [String: OpenUIValue]) {
        guard let parsed = Self.library?.parse(LangText(session.program)),
              case .object(let state) = try? PropValue(json: session.state.json).kind else { return nil }
        var context = EvaluationContext(state: state)
        for query in parsed.queryStatements {
            let node = parsed.toQueryNode(query, context)
            context.queryResults[node.statementId] = results[node.toolName + node.args.jsonString]
        }
        guard let screen = parsed.evaluateRoot(context),
              let title = screen.props["title"]?.stringValue else { return nil }
        let children = screen.props["children"]?.arrayValue?.compactMap { value -> ElementNode? in
            if case .element(let child) = value.kind { return child }
            return nil
        } ?? []
        let poll = children.first { $0.typeName == "Poll" }
        let placeRail = children.first { $0.typeName == "PlaceRail" }
        let time = children.first { $0.typeName == "TimePicker" || $0.typeName == "Choices" }
        var place: String?
        var placeArea: String?
        var link: String?
        if let rail = placeRail {
            let cards = rail.props["cards"]?.arrayValue?.compactMap { value -> ElementNode? in
                if case .element(let child) = value.kind { return child }
                return nil
            } ?? []
            let selected = cards.first { $0.props["selected"]?.boolValue == true }
                ?? cards.first { $0.props["name"]?.stringValue == rail.props["selected"]?.stringValue }
                ?? cards.first
            place = selected?.props["name"]?.stringValue
            placeArea = selected?.props["area"]?.stringValue
            link = selected?.props["mapsUrl"]?.stringValue
        }
        var names: [String] = []
        if let poll {
            names = poll.props["options"]?.arrayValue?.compactMap { $0[key: "label"]?.stringValue } ?? []
            nativePoll = true
        } else if let time, place != nil {
            names = time.props["options"]?.arrayValue?.compactMap(\.stringValue) ?? []
            if let custom = session.state["$time"]?.stringValue, !custom.isEmpty, !names.contains(custom) {
                names.append(custom)
            }
            nativePoll = false
        } else { return nil }
        var seen = Set<String>()
        labels = names.filter { !$0.isEmpty && seen.insert($0).inserted }
        guard labels.count >= 2 else { return nil }
        isTime = labels.allSatisfy { $0.first?.isNumber == true && $0.contains(":") }
        guard poll != nil || isTime else { return nil }
        self.title = title
        // Never interpret a model-supplied default (or dinner time picker)
        // as consent to vote. Only carry a changed, valid poll binding.
        let selection = session.state["$vote"]?.stringValue
        senderChoice = nativePoll && selection != parsed.stateDeclarations["$vote"]?.stringValue
            ? selection.flatMap { seen.contains($0) ? $0 : nil } : nil
        if let place {
            let area = placeArea ?? session.context?.place?.components(separatedBy: ",").first ?? ""
            subtitle = area.isEmpty || place.localizedCaseInsensitiveContains(area) ? place : "\(place), \(area)"
        } else {
            subtitle = poll?.props["planPlace"]?.stringValue ??
                (isTime ? nil : session.state["$time"]?.stringValue) ?? screen.props["subtitle"]?.stringValue ?? ""
        }
        maps = link ?? poll?.props["mapsUrl"]?.stringValue ?? session.replyText.split(whereSeparator: \.isWhitespace)
            .last(where: { $0.hasPrefix("https://") }).map(String.init)
    }

    // Pass data as state, never interpolate untrusted labels into Lang source.
    func card(for poll: PollInfo) throws -> FlintCard {
        let state: [String: Any] = ["$title": title, "$detail": subtitle, "$vote": "",
                                    "$day": isTime ? PollInfo.day(in: title) ?? title : "",
                                    "$maps": poll.mapsURL?.absoluteString ?? "",
                                    "$options": labels.map { ["label": $0] },
                                    "$question": isTime ? "What time works?" : "Which one?"]
        let json = try JSONSerialization.data(withJSONObject: state, options: [.sortedKeys])
        return FlintCard(title: title, subtitle: subtitle, program: #"""
        root = Screen($title, [poll], $detail)
        $title = ""
        $detail = ""
        $options = []
        $question = ""
        $vote = ""
        $day = ""
        $maps = ""
        $locked = ""
        poll = Poll($options, $vote, $question, $locked, false, $detail, $day, $maps)
        """#, stateJSON: String(decoding: json, as: UTF8.self))
    }
}

// MARK: - Composer

@MainActor @Observable
private final class Composer {
    var session = FlintSession()
    var prompt = ""
    var expanded = false
    var editing = false
    var showingCard = false
    var isStarter = false
    var inserting = false
    var error: String?
    var votes = CardVotes()
    var selected: MSMessage?
    var card: FlintCard?
    var participant: UUID?
    var results: [String: OpenUIValue] = [:]
    var screenPoll: ScreenPoll?
    #if MESSAGES_LOOPBACK && DEBUG && targetEnvironment(simulator)
    var openTestPoll: (() -> Void)?
    #endif

    var bottomAction: MessageAction {
        .bottom(nativePoll: screenPoll?.nativePoll == true)
    }

    func updatePoll() {
        guard selected == nil, session.phase == .done,
              session.program.contains("Poll") || session.program.contains("PlaceRail") else {
            screenPoll = nil
            return
        }
        screenPoll = ScreenPoll(session: session, results: results)
    }
}

private enum Starter: String, CaseIterable {
    case late = "Late", when = "When", split = "Split"

    var icon: String {
        switch self {
        case .late: "clock"
        case .when: "calendar"
        case .split: "divide.circle"
        }
    }

    var card: FlintCard {
        switch self {
        case .late: FlintStarters.late
        case .when: FlintStarters.when
        case .split: FlintStarters.split
        }
    }
}

private struct ComposerView: View {
    @Bindable var model: Composer
    let expand: () -> Void
    let ask: (String) -> Void
    let start: (FlintCard) -> Void
    let reset: () -> Void
    let insert: (FlintOutgoing) -> Void
    let invite: (ScreenPoll) -> Void
    let vote: (String) -> Void
    let lock: (String) -> Void
    @ScaledMetric(relativeTo: .body) private var starterHeight: CGFloat = 254
    @ScaledMetric(relativeTo: .body) private var dinnerHeight: CGFloat = 534
    @ScaledMetric(relativeTo: .body) private var movieHeight: CGFloat = 590
    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            if model.showingCard {
                if !model.isStarter || model.expanded { header }
                FlintCanvas(session: model.session, onSend: insert)
                    .flintReplyLabel(model.bottomAction.rawValue)
                    .flintPollContext(pollContext)
                    .onFlintPollLock(lock)
                    .id(ObjectIdentifier(model.session))
                    .onChange(of: model.session.phase, initial: true) { model.updatePoll() }
                    .onChange(of: model.session.state) { model.updatePoll() }
                    .frame(maxHeight: canvasHeight, alignment: .top)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .background(FlintTheme.canvasBackground.ignoresSafeArea())
                    .overlay(alignment: .topTrailing) {
                        if model.isStarter && !model.expanded {
                            Button(action: reset) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityLabel("Back to starters")
                            .buttonStyle(FlintPressButtonStyle())
                        }
                    }
            } else {
                ScrollView {
                    VStack(spacing: 14) {
                        field
                        suggestions
                        #if MESSAGES_LOOPBACK && DEBUG && targetEnvironment(simulator)
                        Button("Open staged poll · Relay test") { model.openTestPoll?() }.frame(minHeight: 44)
                        #endif
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 16)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .disabled(model.inserting)
        .animation(reduceMotion ? nil : FlintTheme.Motion.snappy, value: model.showingCard)
        .tint(accent)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .alert("Flint", isPresented: Binding(get: { model.error != nil },
                                            set: { if !$0 { model.error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.error ?? "") }
    }

    private var canvasHeight: CGFloat {
        guard model.expanded, !typeSize.isAccessibilitySize else { return .infinity }
        if model.isStarter { return starterHeight }
        if let screen = model.screenPoll { return screen.nativePoll ? movieHeight : dinnerHeight }
        return .infinity
    }

    private var pollContext: FlintPollContext? {
        // A generated program must never supply its own tally or lock permissions.
        guard let poll = model.votes.poll, let participant = model.participant else { return FlintPollContext() }
        let others = model.votes.byParticipant.filter { $0.key != participant.uuidString }
        let counts = Dictionary(grouping: others.values, by: { $0 }).mapValues(\.count)
        return FlintPollContext(otherVotesByOption: counts, participantCount: poll.people,
                                canLock: poll.author == participant, lockedChoice: model.votes.locked)
    }

    private var header: some View {
        HStack {
            Button(action: reset) {
                Label("New", systemImage: "chevron.left").frame(minHeight: 44)
            }
            Spacer()
            if let screen = model.screenPoll, screen.isTime {
                Button(MessageAction.timePoll.rawValue) { invite(screen) }.frame(minHeight: 44)
            } else if model.votes.poll != nil, model.votes.locked == nil {
                let selection = model.session.state["$vote"]?.stringValue ?? ""
                let previous = model.participant.flatMap { model.votes.byParticipant[$0.uuidString] }
                Button(MessageAction.vote.rawValue) { vote(selection) }
                    .frame(minHeight: 44)
                    .disabled(selection.isEmpty || selection == previous)
                    .opacity(selection.isEmpty || selection == previous ? 0.4 : 1)
            }
        }
        .buttonStyle(FlintPressButtonStyle())
        .foregroundStyle(accent)
        .overlay {
            if typeSize < .xxLarge {
                #if MESSAGES_LOOPBACK && DEBUG && targetEnvironment(simulator)
                Text("Relay test").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                #else
                Brand.Lockup(fontSize: 18, textColor: .primary)
                #endif
            }
        }
        .padding(.horizontal, 16)
    }

    private var field: some View {
        HStack(spacing: 0) {
            let placeholder = "What should this chat decide?"
            let isEmpty = model.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if model.expanded {
                TextField(placeholder, text: $model.prompt)
                    .focused($focused)
                    .task {
                        // The compact button and expanded text field are distinct
                        // controls. Request focus only after the field is mounted.
                        await Task.yield()
                        if model.editing && !Task.isCancelled { focused = true }
                    }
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
                .buttonStyle(FlintPressButtonStyle())
            }
            Button { submit(model.prompt) } label: {
                Image(systemName: "arrow.up.circle.fill").font(.title)
                    .foregroundStyle(isEmpty ? Color(uiColor: .tertiaryLabel) : accent)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(FlintPressButtonStyle())
            .accessibilityLabel("Create card")
            .disabled(isEmpty)
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26))
    }

    private var suggestions: some View {
        let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            ForEach(Starter.allCases, id: \.self) { item in
                Button {
                    focused = false
                    FlintHaptics.selection()
                    start(item.card)
                } label: {
                    VStack(spacing: 10) {
                        Image(systemName: item.icon)
                            .font(.title2.weight(.medium))
                            .foregroundStyle(accent)
                        Text(item.rawValue)
                            .font(.subheadline.weight(.medium))
                            .minimumScaleFactor(0.9)
                            .foregroundStyle(.primary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(FlintPressButtonStyle())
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

// ImageRenderer does not run OpenUIView's lifecycle. Draw the committed
// snapshot from the same immutable vote set that we encode in the URL.
private struct CardPreview: View {
    @Environment(\.colorScheme) private var scheme
    let card: FlintCard
    let reply: String
    let votes: CardVotes

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let poll = votes.poll, let winner = votes.locked {
                Label("Locked in", systemImage: "lock.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 23)
                Text(poll.plan(winner, card: card))
                    .font(.title3.weight(.semibold)).lineLimit(4)
                if poll.mapsURL != nil {
                    Label("Open in Maps", systemImage: "map.fill")
                        .font(.subheadline.weight(.medium)).foregroundStyle(accent)
                }
            } else if let poll = votes.poll {
                let count = votes.byParticipant.count
                let tally = Dictionary(uniqueKeysWithValues: votes.totals)
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.title).font(.headline).lineLimit(2)
                    if let detail = card.subtitle, !detail.isEmpty, detail != card.title {
                        Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                .padding(.horizontal, 23)
                ForEach(poll.options.prefix(5), id: \.self) { label in
                    let number = tally[label, default: 0]
                    HStack {
                        Text(label).lineLimit(1)
                        Spacer()
                        Text("\(number)").monospacedDigit().bold()
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 12)
                    .frame(height: 31)
                    .background(alignment: .leading) {
                        GeometryReader { geo in
                            RoundedRectangle(cornerRadius: 9)
                                .fill(accent.opacity(0.23))
                                .frame(width: geo.size.width * CGFloat(number) / CGFloat(max(1, count)))
                        }
                    }
                    .background(FlintTheme.surfaceTertiary, in: RoundedRectangle(cornerRadius: 9))
                }
                Label("\(count) of \(max(poll.people, count)) voted", systemImage: "chart.bar.fill")
                    .font(.footnote.weight(.medium)).foregroundStyle(.secondary)
            } else {
                Text(card.subtitle ?? card.title).font(.headline).lineLimit(2).padding(.horizontal, 23)
                Text(reply).font(.subheadline).lineLimit(4)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(scheme == .dark ? Color(white: 0.11) : Color(white: 0.95))
    }
}

// MARK: - Messages lifecycle

final class MessagesViewController: MSMessagesAppViewController {
    private let model = Composer()

    override func viewDidLoad() {
        super.viewDidLoad()
        FlintCanvas.toolProviderFactory = { [weak model] session in
            CapturingTools(tools: FlintTools.provider(for: session)) { [weak model, weak session] key, value in
                guard let model, model.session === session else { return }
                model.results[key] = value
                model.updatePoll()
            }
        }
        #if MESSAGES_LOOPBACK && DEBUG && targetEnvironment(simulator)
        model.openTestPoll = { [weak self] in
            guard let staged = SimulatorRelay.take() else {
                self?.model.error = "No staged poll"
                return
            }
            self?.restore(staged)
        }
        #endif
        let root = ComposerView(model: model, expand: { [weak self] in
            self?.requestPresentationStyle(.expanded)
        }, ask: { [weak self] in self?.ask($0) }, start: { [weak self] in self?.start($0) }, reset: { [weak self] in
            self?.reset()
            self?.requestPresentationStyle(.compact)
        }, insert: { [weak self] in self?.insert($0) },
           invite: { [weak self] in self?.invite($0) },
           vote: { [weak self] in self?.update($0, locking: false) },
           lock: { [weak self] in self?.update($0, locking: true) })
        let host = UIHostingController(rootView: root)
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        model.participant = conversation.localParticipantIdentifier
        model.expanded = presentationStyle == .expanded
        if let message = conversation.selectedMessage {
            restore(message)
        } else {
            reset()
        }
    }

    override func didSelect(_ message: MSMessage, conversation: MSConversation) {
        super.didSelect(message, conversation: conversation)
        model.participant = conversation.localParticipantIdentifier
        if !model.inserting { restore(message) }
    }

    override func didReceive(_ message: MSMessage, conversation: MSConversation) {
        super.didReceive(message, conversation: conversation)
        guard let session = model.selected?.session, session == message.session,
              let url = message.url, let card = try? CardURL.decode(url) else { return }
        // Preserve the user's in-progress selection when a new vote arrives.
        try? model.votes.merge(card)
        if model.votes.locked != nil, model.expanded {
            requestPresentationStyle(.compact)
        }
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
        model.isStarter = false
        model.votes = CardVotes()
        model.selected = nil
        model.card = nil
        model.screenPoll = nil
        model.results = [:]
        model.error = nil
    }

    private func restore(_ message: MSMessage, present: Bool = true) {
        let sameSession = message.session != nil && model.selected?.session == message.session
        let previous = sameSession ? model.votes : CardVotes()
        reset()
        model.votes = previous
        do {
            guard let url = message.url else { throw CardURL.Failure.malformed }
            let card = try CardURL.decode(url)
            try model.votes.merge(card)
            // Opening a message must never start a paid query on the recipient's key.
            model.session = FlintSession(engine: .replay())
            model.card = card
            // A participant identifier does not prove this device created a URL.
            let restored = try model.votes.applying(to: card, for: model.participant)
            model.session.open(restored, surface: .messages, trusted: false)
            model.selected = message
            model.showingCard = true
            guard present else { return }
            if model.votes.locked != nil {
                if model.expanded { requestPresentationStyle(.compact) }
            } else if !model.expanded {
                requestPresentationStyle(.expanded)
            }
        } catch {
            model.error = "This card couldn’t be opened. Ask for a new one."
        }
    }

    private func ask(_ request: String) {
        if !model.expanded { requestPresentationStyle(.expanded) }
        model.editing = false
        model.showingCard = true
        #if MESSAGES_LOOPBACK && DEBUG && targetEnvironment(simulator)
        model.session = FlintSession(engine: .replay())
        #else
        model.session = FlintSession(engine: (FlintSettings.replayMode || FlintSettings.anthropicKey.isEmpty) ? .replay() : .live())
        #endif
        let place = FlintSettings.placeLabel
        model.session.ask(request, context: FlintContext(surface: .messages, draft: request,
                          hostApp: "Messages", place: place.isEmpty ? nil : place))
    }

    private func start(_ card: FlintCard) {
        guard !card.program.isEmpty else {
            model.error = "This starter isn’t available."
            return
        }
        // Leave the transcript visible when a short starter fits in the drawer.
        let needsSpace = traitCollection.preferredContentSizeCategory > .large ||
            traitCollection.verticalSizeClass == .compact || view.bounds.height < 234
        if needsSpace && !model.expanded { requestPresentationStyle(.expanded) }
        model.isStarter = true
        model.editing = false
        model.showingCard = true
        model.session = FlintSession(engine: .replay())
        model.session.open(card, surface: .messages, trusted: true)
    }

    private func invite(_ screen: ScreenPoll) {
        guard let conversation = activeConversation else { return }
        do {
            let poll = PollInfo(author: conversation.localParticipantIdentifier,
                                people: conversation.remoteParticipantIdentifiers.count + 1,
                                options: screen.labels, maps: screen.maps, isTime: screen.isTime)
            let card = try screen.card(for: poll)
            var votes = CardVotes(poll: poll)
            if let choice = screen.senderChoice { votes.record(choice, for: poll.author) }
            let instruction = screen.isTime ? "Vote for a time" : "Tap to vote"
            deliver(card, caption: card.title, summary: instruction, votes: votes)
        } catch {
            model.error = "Couldn’t create this poll. Try again."
        }
    }

    private func update(_ choice: String, locking: Bool) {
        guard let card = model.card, let participant = model.participant,
              let poll = model.votes.poll, model.votes.locked == nil,
              poll.options.contains(choice), model.selected?.session != nil else { return }
        let selection = model.session.state["$vote"]?.stringValue
        guard let votes = model.votes.proposing(choice, by: participant, locking: locking,
                                                selection: selection) else { return }
        let action = locking ? "locked" : "voted"
        let caption = "$\(participant.uuidString) \(action) \(choice)"
        let summary = locking ? poll.plan(choice, card: card) : "\(votes.byParticipant.count) of \(poll.people) voted"
        deliver(card, caption: caption, summary: summary, votes: votes)
    }

    private func insert(_ outgoing: FlintOutgoing) {
        if model.bottomAction == .invitation, let screen = model.screenPoll {
            invite(screen)
            return
        }
        let words = outgoing.text.split(whereSeparator: \.isWhitespace)
            .filter { !$0.hasPrefix("https://") && !$0.hasPrefix("http://") }
        let summary = String(words.joined(separator: " ").prefix(140))
        deliver(outgoing.card, caption: outgoing.card?.title ?? "", summary: summary,
                votes: CardVotes(), plainText: outgoing.text)
    }

    private func deliver(_ card: FlintCard?, caption: String, summary: String, votes: CardVotes,
                         plainText: String = "") {
        guard !model.inserting, let conversation = activeConversation else { return }
        model.inserting = true
        let original = model.selected
        Task {
            defer {
                // Poll locks optimistically. Even a successful insert is only a draft.
                // Keep the transcript editable until a committed update arrives.
                if votes.locked != nil, let selected = original, model.selected === selected,
                   model.votes.locked == nil {
                    let error = model.error
                    restore(selected, present: false)
                    model.error = error
                }
                model.inserting = false
            }
            do {
                if let card {
                    let message = try makeMessage(card, caption: caption, summary: summary, votes: votes)
                    try await conversation.insert(message)
                    #if MESSAGES_LOOPBACK && DEBUG && targetEnvironment(simulator)
                    if votes.poll != nil { try SimulatorRelay.stage(message) }
                    #endif
                } else {
                    try await conversation.insertText(plainText)
                }
                dismiss()
            } catch CardURL.Failure.tooLarge {
                model.error = "This card is too large for Messages. Try a shorter request."
            } catch {
                model.error = "Couldn’t add this reply to Messages. Try again."
            }
        }
    }

    private func makeMessage(_ card: FlintCard, caption: String, summary: String, votes: CardVotes) throws -> MSMessage {
        let layout = MSMessageTemplateLayout()
        layout.caption = caption
        layout.subcaption = summary
        let preview = CardPreview(card: card, reply: summary, votes: votes)
            .frame(width: 300)
            .environment(\.colorScheme, traitCollection.userInterfaceStyle == .dark ? .dark : .light)
        let renderer = ImageRenderer(content: preview)
        renderer.scale = 3
        guard let image = renderer.uiImage else { throw CardURL.Failure.malformed }
        layout.image = image
        let message = MSMessage(session: model.selected?.session ?? MSSession())
        message.url = try CardURL.encode(votes.applying(to: card))
        message.layout = layout
        message.summaryText = caption
        message.accessibilityLabel = "\(card.title). \(summary)"
        return message
    }
}
#endif
