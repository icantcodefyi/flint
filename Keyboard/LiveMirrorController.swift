import FlintKit
import Foundation
import UIKit

extension UITextDocumentProxy {
    // UIKit can return nil from this nonnull getter while the host detaches.
    // Retrieve the public selector's object before Swift bridges it to UUID.
    var flintDocumentIdentifier: UUID? {
        perform(#selector(getter: UITextDocumentProxy.documentIdentifier))?.takeUnretainedValue() as? UUID
    }

    var flintFieldKind: FlintFieldKind {
        switch returnKeyType {
        case .search, .google, .yahoo: return .search
        default:
            switch keyboardType {
            case .webSearch: return .search
            case .URL: return .url
            default: return .message
            }
        }
    }
}

@MainActor
final class LiveMirrorController {
    var onActiveStateChange: ((Bool) -> Void)?
    private(set) var isActive = true {
        didSet { if oldValue != isActive { onActiveStateChange?(isActive) } }
    }
    private var document: UUID?
    private var field: FlintFieldKind = .message
    private var originalDraft = ""
    private(set) var committedText = ""
    private var fullReply = ""
    private(set) var hasSuccessfullyMirrored = false
    private(set) var isMutatingProxy = false
    var didModifyHostField: Bool { isActive && committedText != originalDraft }
    private var revision: UInt64 = 0
    private var pending: Task<Void, Never>?

    func beginSession(originalDraft: String, proxy: UITextDocumentProxy) {
        resetAll()
        document = proxy.flintDocumentIdentifier
        field = proxy.flintFieldKind
        self.originalDraft = originalDraft
        committedText = originalDraft
        _ = verify(proxy)
    }

    func pauseForCollapse() {
        revision &+= 1
        pending?.cancel()
        pending = nil
    }

    func resetAll() {
        pauseForCollapse()
        document = nil
        originalDraft = ""
        committedText = ""
        fullReply = ""
        hasSuccessfullyMirrored = false
        isActive = true
    }

    // The proxy exposes no atomic range replacement. Only claim the captured
    // context at its end. Never move the caret or chase truncated context.
    @discardableResult
    func verify(_ proxy: UITextDocumentProxy) -> Bool {
        guard isActive, let document, document == proxy.flintDocumentIdentifier,
              proxy.selectedText?.isEmpty != false,
              proxy.documentContextAfterInput?.isEmpty != false,
              (proxy.documentContextBeforeInput ?? "") == committedText,
              !committedText.isEmpty || !proxy.hasText else {
            pauseForCollapse()
            isActive = false
            return false
        }
        return true
    }

    static func humanText(_ fullReply: String) -> String {
        let parsed = FlintReplyParser.parse(fullReply)
        guard let link = parsed.links.last, link.isMaps, fullReply.hasSuffix(link.id) else {
            return fullReply
        }
        return parsed.displayBody
    }

    func scheduleMirror(replyText: String, proxyProvider: @escaping @MainActor () -> UITextDocumentProxy?) {
        pauseForCollapse()
        fullReply = field.insertionText(Self.normalizeReply(replyText))
        let target = Self.humanText(fullReply)
        guard isActive, !target.isEmpty else { return }
        guard target != committedText else {
            if let proxy = proxyProvider() { hasSuccessfullyMirrored = verify(proxy) }
            return
        }

        let ticket = revision
        pending = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 80_000_000)
            guard let self, self.revision == ticket, !Task.isCancelled else { return }
            defer { if self.revision == ticket { self.pending = nil } }
            let diff = Self.diff(from: self.committedText, to: target)
            let chunks = Self.chunkText(diff.insertTail, reduceMotion: UIAccessibility.isReduceMotionEnabled)
            var next = diff.commonPrefix
            for (index, chunk) in chunks.enumerated() {
                if index > 0 { try? await Task.sleep(nanoseconds: 30_000_000) }
                next.append(chunk)
                guard !Task.isCancelled, self.revision == ticket,
                      let proxy = proxyProvider(), self.revision == ticket,
                      self.replace(with: next, proxy: proxy) else { return }
            }
            self.hasSuccessfullyMirrored = true
        }
    }

    func flushHumanReply(_ reply: String, proxy: UITextDocumentProxy) {
        pauseForCollapse()
        guard isActive else { return }
        fullReply = field.insertionText(Self.normalizeReply(reply))
        let target = Self.humanText(fullReply)
        if !target.isEmpty { hasSuccessfullyMirrored = replace(with: target, proxy: proxy) }
    }

    func commitFinalReply(_ reply: String, insertOnly: Bool, proxy: UITextDocumentProxy) -> Bool {
        pauseForCollapse()
        fullReply = field.insertionText(Self.normalizeReply(reply))
        guard !fullReply.isEmpty, let document, document == proxy.flintDocumentIdentifier else { return false }
        if insertOnly {
            guard !isActive, proxy.selectedText?.isEmpty != false else { return false }
            let before = proxy.documentContextBeforeInput ?? ""
            let after = proxy.documentContextAfterInput ?? ""
            proxy.insertText(fullReply)
            return document == proxy.flintDocumentIdentifier &&
                (proxy.documentContextBeforeInput ?? "") == before + fullReply &&
                (proxy.documentContextAfterInput ?? "") == after
        }
        return replace(with: fullReply, proxy: proxy)
    }

    @discardableResult
    func restoreOriginalDraft(proxy: UITextDocumentProxy) -> Bool {
        pauseForCollapse()
        return didModifyHostField && replace(with: originalDraft, proxy: proxy)
    }

    private func replace(with target: String, proxy: UITextDocumentProxy) -> Bool {
        guard verify(proxy) else { return false }
        let diff = Self.diff(from: committedText, to: target)
        isMutatingProxy = true
        defer { isMutatingProxy = false }
        for _ in 0..<diff.deleteCount {
            let valid = autoreleasepool {
                proxy.deleteBackward()
                committedText.removeLast()
                return verify(proxy)
            }
            guard valid else { return false }
        }
        if !diff.insertTail.isEmpty {
            proxy.insertText(diff.insertTail)
            committedText = target
        }
        return verify(proxy)
    }

    // MARK: - Pure Helpers

    /// Keyboard replies stay on a single line so `documentContextBeforeInput` stays reliable across host apps.
    static func normalizeReply(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func diff(from old: String, to new: String) -> (commonPrefix: String, deleteCount: Int, insertTail: String) {
        let oldChars = Array(old)
        let newChars = Array(new)
        var common = 0
        let limit = min(oldChars.count, newChars.count)
        while common < limit && oldChars[common] == newChars[common] {
            common += 1
        }
        let prefix = String(oldChars[..<common])
        let deleteCount = oldChars.count - common
        let insertTail = String(newChars[common...])
        return (prefix, deleteCount, insertTail)
    }

    static func chunkText(_ text: String, reduceMotion: Bool) -> [String] {
        let chars = Array(text)
        if reduceMotion || chars.count <= 4 {
            return [text]
        }
        // Aim for 6 to 9 chunks so typing finishes smoothly in ~200–280 ms.
        let targetChunks = min(9, max(4, Int(ceil(Double(chars.count) / 6.0))))
        let chunkSize = max(1, Int(ceil(Double(chars.count) / Double(targetChunks))))
        var result: [String] = []
        result.reserveCapacity(targetChunks)
        var idx = 0
        while idx < chars.count {
            let end = min(chars.count, idx + chunkSize)
            result.append(String(chars[idx..<end]))
            idx = end
        }
        return result
    }
}
