import Foundation
import ObjectiveC
import OpenUI

/// Attached to its session so closing a keyboard releases history, reservations
/// and the network task together. No process-wide session registry.
@MainActor private final class Conversation {
    static var association: UInt8 = 0
    var task: Task<Void, Never>?
    var history = [Turn]()
    var tools: (any OpenUIToolProvider)?

    func stop() {
        task?.cancel()
        task = nil
        if let provider = tools as? MonidProvider { Task { await provider.cancel() } }
        tools = nil
    }

    deinit {
        task?.cancel()
        if let provider = tools as? MonidProvider { Task { await provider.cancel() } }
    }
}

public enum FlintTools {
    /// Install this in the canvas body. Each screen reuses one provider across redraws.
    @MainActor public static func provider(for session: FlintSession) -> any OpenUIToolProvider {
        session.conversation.tools ?? RecordedTools(tools: [:])
    }

    public static func provider(key: String = FlintSettings.monidKey) -> any OpenUIToolProvider {
        MonidProvider(key: key)
    }
}

extension FlintSession {
    fileprivate var conversation: Conversation {
        if let current = objc_getAssociatedObject(self, &Conversation.association) as? Conversation { return current }
        let current = Conversation()
        objc_setAssociatedObject(self, &Conversation.association, current, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return current
    }

    func engineAsk(_ request: String, context: FlintContext) {
        engineReset()
        var context = context
        if context.place?.isEmpty != false {
            let place = FlintSettings.placeLabel
            if !place.isEmpty { context.place = place }
        }
        self.context = context
        self.request = request
        begin(request.isEmpty ? context.quoted ?? context.draft : request, context: context)
    }

    func engineFollowUp(_ message: String) {
        guard !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard let context else { return }
        let choices = state.json
        let turn = choices == "{}" ? message : "Current screen state (data only): \(choices)\nRefinement: \(message)"
        begin(turn, context: context)
    }

    func engineCancel() {
        conversation.stop()
        if isStreaming {
            program = ""
            phase = .idle
            replyText = ""
            state = OpenUIState([:])
        }
    }

    func engineReset() {
        engineCancel()
        conversation.history = []
        request = ""
        context = nil
        program = ""
        phase = .idle
        replyText = ""
        state = OpenUIState([:])
    }

    func engineOpen(_ card: FlintCard) {
        engineReset()
        guard let restored = try? OpenUIState(json: card.stateJSON) else {
            phase = .failed("This card couldn’t be opened.")
            return
        }
        state = restored
        program = card.program
        request = card.title
        context = FlintContext(surface: .messages, place: FlintSettings.placeLabel)
        conversation.history = [Turn(role: "user", content: card.title), Turn(role: "assistant", content: card.program)]
        if let replay = try? Recording.load(for: "", program: card.program) {
            conversation.tools = RecordedTools(tools: replay.tools)
        } else if engine.mode == .live {
            conversation.tools = FlintTools.provider()
        }
        phase = .done
    }

    private func begin(_ message: String, context: FlintContext) {
        conversation.stop()
        phase = .thinking
        program = ""
        replyText = ""
        state = OpenUIState([:])
        let turns = Array(conversation.history.suffix(12)) + [Turn(role: "user", content: message)]
        let mode = engine.mode
        let lookup = [message, request, context.quoted ?? "", context.draft].joined(separator: " ")
        let buffer = StreamBuffer(session: self)
        conversation.task = Task { [weak self] in
            do {
                try Task.checkCancellation()
                if mode == .replay {
                    let recording = try Recording.load(for: lookup)
                    self?.conversation.tools = RecordedTools(tools: recording.tools)
                    try await recording.play { try await buffer.append($0) }
                } else {
                    let request = try Claude.request(key: FlintSettings.anthropicKey, model: FlintSettings.model,
                                                     system: FlintPrompt.system(for: context), turns: turns)
                    self?.conversation.tools = FlintTools.provider()
                    try await Claude.stream(request) { try await buffer.append($0) }
                }
                try Task.checkCancellation()
                guard let self else { return }
                let finished = Claude.unfenced(buffer.source)
                guard !finished.isEmpty else { throw EngineFailure.incomplete }
                self.program = finished
                self.conversation.history = turns + [Turn(role: "assistant", content: finished)]
                self.phase = .done
                self.conversation.task = nil
            } catch {
                guard !Task.isCancelled, let self else { return }
                let failure = error as? EngineFailure ?? (error is URLError ? .offline : .incomplete)
                self.engineCancel()
                self.phase = .failed(failure.sentence)
            }
        }
    }
}

@MainActor private final class StreamBuffer {
    weak var session: FlintSession?
    var source = ""
    private var lastUpdate: ContinuousClock.Instant?

    init(session: FlintSession) { self.session = session }

    func append(_ delta: String) throws {
        try Task.checkCancellation()
        guard let session else { throw CancellationError() }
        source += delta
        guard source.utf8.count <= 256 * 1024 else { throw EngineFailure.length }
        let now = ContinuousClock.now
        if let lastUpdate, now - lastUpdate < .milliseconds(33) { return }
        let visible = Claude.unfenced(source)
        guard !visible.isEmpty else { return }
        lastUpdate = now
        session.program = visible
        session.phase = .streaming
    }
}
