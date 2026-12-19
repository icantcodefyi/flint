import Foundation
import ObjectiveC
import Observation
import OpenUI

/// Attached to its session so closing a keyboard releases history, reservations
/// and the network task together. No process-wide session registry.
@MainActor private final class Conversation {
    static var association: UInt8 = 0
    var task: Task<Void, Never>?
    var progress: ToolProgress?
    var pendingProvider: ScreenTools?
    var screenID = UUID()
    var refinement: String?
    var history = [Turn]()
    var tools: ScreenTools?
    var previousProgress: ToolProgress?
    var previousSupportsLiveMonidSource = false

    func stop(keepingScreen: Bool = false) {
        progress = nil
        task?.cancel()
        task = nil
        if let pendingProvider { Task { await pendingProvider.cancel() } }
        pendingProvider = nil
        if !keepingScreen { discardTools() }
    }

    func discardTools() {
        if let tools { Task { await tools.cancel() } }
        tools = nil
    }

    deinit {
        task?.cancel()
        if let pendingProvider { Task { await pendingProvider.cancel() } }
        if let tools { Task { await tools.cancel() } }
    }
}

public enum FlintTools {
    /// Install this in the canvas body. Each screen reuses one provider across redraws.
    @MainActor public static func provider(for session: FlintSession) -> any OpenUIToolProvider {
        if let tools = session.conversation.tools { return tools }
        return RecordedTools(tools: [:])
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
        guard !isStreaming, let context else { return }
        let choices = state.json
        let turn = choices == "{}" ? message : "Current screen state (data only): \(choices)\nRefinement: \(message)"
        conversation.refinement = message
        begin(turn, context: context, refining: !program.isEmpty)
    }

    public func retry() {
        guard case .failed = phase, let context else { return }
        // engineCancel restored the last complete program and its bindings.
        if let message = conversation.refinement, !program.isEmpty {
            phase = .done
            followUp(message)
        } else {
            ask(request, context: context)
        }
    }

    func engineCancel() {
        conversation.stop(keepingScreen: isStreaming && !conversation.history.isEmpty)
        if isStreaming {
            statusLine = ""
            if let previous = conversation.history.last, previous.role == "assistant" {
                program = previous.content
                conversation.progress = conversation.previousProgress
                conversation.previousProgress = nil
                monidSourceLine = conversation.progress?.sourceLine
                supportsLiveMonidSource = conversation.previousSupportsLiveMonidSource
                phase = .done
                return
            }
            nudges = []
            program = ""
            monidSourceLine = nil
            supportsLiveMonidSource = false
            conversation.previousProgress = nil
            conversation.previousSupportsLiveMonidSource = false
            phase = .idle
            replyText = ""
            state = OpenUIState([:])
        }
    }

    func engineReset() {
        engineCancel()
        conversation.discardTools()
        conversation.refinement = nil
        conversation.history = []
        conversation.screenID = UUID()
        conversation.previousProgress = nil
        conversation.previousSupportsLiveMonidSource = false
        statusLine = ""
        nudges = []
        monidSourceLine = nil
        supportsLiveMonidSource = false
        request = ""
        context = nil
        program = ""
        phase = .idle
        replyText = ""
        state = OpenUIState([:])
    }

    func engineOpen(_ card: FlintCard) {
        open(card, surface: .messages, trusted: false)
    }

    /// Only local restores may install a live provider or enter trusted Recents.
    public func open(_ card: FlintCard, surface: FlintSurface, trusted: Bool = true) {
        engineReset()
        guard trusted || card.program.utf8.count + card.stateJSON.utf8.count
                + card.title.utf8.count + (card.subtitle?.utf8.count ?? 0) <= 64 * 1024,
              let restored = try? OpenUIState(json: card.stateJSON) else {
            phase = .failed("This card couldn’t be opened.")
            return
        }
        state = restored
        program = card.program
        request = card.title
        context = FlintContext(surface: surface, place: FlintSettings.placeLabel)
        conversation.history = [Turn(role: "user", content: card.title), Turn(role: "assistant", content: card.program)]
        phase = .done
        nudges = ScreenDetails(program).nudges
        // Received programs can use their embedded state and Query defaults only.
        // A new local ask or follow-up installs its own provider in begin().
        guard trusted else { return }
        let isStarter = FlintFixtures.starters.contains { $0.program == card.program }
        let replay = isStarter ? nil : try? Recording.load(for: "", program: card.program)
        let live = !isStarter && replay == nil && engine.mode == .live
        let progress = ToolProgress(live: live)
        supportsLiveMonidSource = live && card.program.contains("monid_run")
        if let replay {
            conversation.tools = ScreenTools(RecordedTools(tools: replay.tools, observer: observeTools(progress)))
        } else if live {
            conversation.tools = ScreenTools(MonidProvider(key: FlintSettings.monidKey, observer: observeTools(progress)))
        }
        remember(title: card.title, subtitle: card.subtitle, id: conversation.screenID)
    }

    private func remember(title: String, subtitle: String?, id: UUID) {
        guard conversation.screenID == id, !program.isEmpty else { return }
        let snapshot = withObservationTracking {
            state.json
        } onChange: { [weak self] in
            Task { @MainActor in self?.remember(title: title, subtitle: subtitle, id: id) }
        }
        FlintRecents.save(.init(title: title, subtitle: subtitle, program: program, stateJSON: snapshot))
    }

    func observeTools(_ progress: ToolProgress) -> ToolObserver {
        conversation.progress = progress
        return { [weak self] event in
            // Late billing belongs to the original receipt even after cancellation.
            progress.receive(event, request: self?.request ?? "")
            guard let self, self.conversation.progress === progress else { return }
            self.statusLine = progress.status
            if self.phase == .done {
                self.monidSourceLine = progress.sourceLine
            }
        }
    }

    private func begin(_ message: String, context: FlintContext, refining: Bool = false) {
        // The retained screen's provider can finish lookups while a refinement streams.
        conversation.previousProgress = refining ? conversation.progress : nil
        conversation.previousSupportsLiveMonidSource = refining && supportsLiveMonidSource
        conversation.stop(keepingScreen: refining)
        monidSourceLine = nil
        supportsLiveMonidSource = (engine.mode == .live)
        phase = .thinking
        statusLine = engine.mode == .replay ? "Opening replay" : "Preparing request"
        // Canvas keeps the last completed program dimmed while this slot
        // is empty. Restore that program from history if refinement fails.
        program = ""
        if !refining {
            replyText = ""
            state = OpenUIState([:])
        }
        let turns = Array(conversation.history.suffix(12)) + [Turn(role: "user", content: message)]
        let mode = engine.mode
        let lookup = [message, request, context.quoted ?? "", context.draft].joined(separator: " ")
        let buffer = StreamBuffer(session: self, refining: refining)
        conversation.task = Task { [weak self] in
            do {
                try Task.checkCancellation()
                let provider: ScreenTools
                let progress: ToolProgress
                if mode == .replay {
                    let recording = try Recording.load(for: lookup)
                    progress = ToolProgress(live: false)
                    provider = ScreenTools(RecordedTools(tools: recording.tools, observer: self?.observeTools(progress), timed: true))
                    buffer.install(provider)
                    try await recording.play { try await buffer.append($0) }
                } else {
                    let samples = FlintSettings.textSamples.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                    let request = try Claude.request(key: FlintSettings.anthropicKey, model: FlintSettings.model,
                        system: FlintPrompt.system(for: context, samples: samples), turns: turns)
                    let receipt = FlintReceipt(text: message, context: context, textSamples: samples)
                    receipt.start()
                    progress = ToolProgress(live: true, receipt: receipt)
                    provider = ScreenTools(MonidProvider(key: FlintSettings.monidKey, observer: self?.observeTools(progress)))
                    buffer.install(provider)
                    self?.statusLine = "Request sent"
                    try await Claude.stream(request) { try await buffer.append($0) }
                }
                try Task.checkCancellation()
                guard let self else { return }
                let finished = Claude.unfenced(buffer.source)
                guard !finished.isEmpty else { throw EngineFailure.incomplete }
                let details = ScreenDetails(finished)
                if refining { self.conversation.discardTools() }
                self.conversation.tools = provider
                self.conversation.pendingProvider = nil
                self.conversation.screenID = UUID()
                if refining {
                    self.state = details.retaining(self.state)
                }
                self.conversation.refinement = nil
                self.conversation.previousProgress = nil
                self.conversation.previousSupportsLiveMonidSource = false
                self.program = finished
                self.nudges = details.nudges
                self.conversation.history = turns + [Turn(role: "assistant", content: finished)]
                self.phase = .done
                self.statusLine = progress.status.isEmpty ? "Ready" : progress.status
                self.monidSourceLine = progress.sourceLine
                self.conversation.task = nil
                self.remember(title: details.title ?? self.request, subtitle: nil, id: self.conversation.screenID)
            } catch {
                guard !Task.isCancelled, let self else { return }
                let failure = error as? EngineFailure ?? (error is URLError ? .offline : .incomplete)
                self.engineCancel()
                self.monidSourceLine = nil
                self.phase = .failed(failure.sentence)
            }
        }
    }
}

@MainActor private final class StreamBuffer {
    weak var session: FlintSession?
    var source = ""
    private var lastUpdate: ContinuousClock.Instant?

    private var provider: ScreenTools?
    private var unfinishedLine = ""
    let refining: Bool

    init(session: FlintSession, refining: Bool) {
        self.session = session
        self.refining = refining
    }

    func install(_ provider: ScreenTools) {
        self.provider = provider
        if refining { session?.conversation.pendingProvider = provider }
        else { session?.conversation.tools = provider }
    }

    func append(_ delta: String) async throws {
        try Task.checkCancellation()
        guard let session else { throw CancellationError() }
        source += delta
        guard source.utf8.count <= 256 * 1024 else { throw EngineFailure.length }
        if let provider {
            unfinishedLine += delta
            while let end = unfinishedLine.firstIndex(where: \.isNewline) {
                let line = unfinishedLine[..<end].trimmingCharacters(in: .whitespaces)
                unfinishedLine.removeSubrange(...end)
                if let node = ScreenDetails.earlyLookup(line) {
                    self.provider = nil
                    await provider.prepare(node.toolName, arguments: node.args)
                    try Task.checkCancellation()
                    break
                }
            }
        }
        let now = ContinuousClock.now
        if let lastUpdate, now - lastUpdate < .milliseconds(33) { return }
        let visible = Claude.unfenced(source)
        guard !visible.isEmpty else { return }
        lastUpdate = now
        if !refining { session.program = visible }
        if session.phase == .thinking && session.conversation.progress?.status.isEmpty == true {
            session.statusLine = refining ? "Updating your screen" : "Building your screen"
        }
        session.phase = .streaming
    }
}
