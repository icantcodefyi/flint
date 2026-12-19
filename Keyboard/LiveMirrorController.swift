import Foundation
import OSLog
import UIKit

private let mirrorLog = Logger(subsystem: "dev.aniruddhdubge.flint.keyboard", category: "LiveMirror")

/// Mirrors `FlintSession.replyText` live into the host app's `UITextDocumentProxy` as the user taps.
///
/// Follows love-plan §2.3:
/// - Keeps the last inserted string (`committedText`) and the original pre-strike draft (`originalDraft`).
/// - Debounces incoming `replyText` updates by 80 ms.
/// - Computes the common prefix with `committedText`, calls `deleteBackward()` for the differing suffix,
///   then inserts the new tail in smooth chunks over at most 300 ms so it reads as natural typing.
/// - Verifies `documentContextBeforeInput` after each edit; on any mismatch (cursor moved, host truncated
///   context, or external edit) immediately stops mirroring and falls back to the Reply `Insert` button.
/// - Preserves `originalDraft` so returning to keys can offer a 10-second `Undo` chip.
@MainActor
final class LiveMirrorController {
    var onActiveStateChange: ((Bool) -> Void)?

    /// True while live mirroring is healthy (Reply button shows "Done").
    /// Flips to `false` on any proxy mismatch (Reply button falls back to "Insert").
    private(set) var isActive: Bool = true {
        didSet {
            if oldValue != isActive {
                onActiveStateChange?(isActive)
            }
        }
    }

    /// Original draft captured when the screen was opened (used by Undo and Cancel).
    private(set) var originalDraft: String = ""

    /// What we currently believe is at the end of the host text field.
    private(set) var committedText: String = ""

    /// True once we have modified the host field away from `originalDraft`.
    private(set) var didModifyHostField: Bool = false

    /// True once at least one non-empty reply was mirrored cleanly into the host field.
    private(set) var hasSuccessfullyMirrored: Bool = false

    /// True while we are actively calling `deleteBackward`/`insertText` or waiting for proxy settle.
    private(set) var isMutatingProxy: Bool = false

    private var pendingTargetText: String?
    private var debounceTask: Task<Void, Never>?
    private var typingTask: Task<Void, Never>?
    private var verifyTask: Task<Void, Never>?

    private let debounceNanos: UInt64 = 80_000_000 // 80 ms
    private let maxTypingDurationSeconds: Double = 0.28 // ≤ 300 ms budget

    // MARK: - Session Lifecycle

    /// Begin a new mirroring session from the current host draft (does NOT mutate the field yet).
    func beginSession(originalDraft: String) {
        cancelPendingTasks()
        self.originalDraft = originalDraft
        self.committedText = originalDraft
        self.didModifyHostField = false
        self.hasSuccessfullyMirrored = false
        self.isMutatingProxy = false
        self.pendingTargetText = nil
        self.isActive = true
    }

    /// Keep current `originalDraft` and `committedText` when reopening/refining a paused screen.
    func resumeSession(currentFieldText: String, preserveOriginalDraft: Bool) {
        cancelPendingTasks()
        if !preserveOriginalDraft {
            originalDraft = currentFieldText
            didModifyHostField = false
            hasSuccessfullyMirrored = false
        }
        committedText = currentFieldText
        isMutatingProxy = false
        pendingTargetText = nil
        isActive = true
    }

    /// Stop all in-flight timers/chunks (called on collapse or deinit).
    func pauseForCollapse() {
        cancelPendingTasks()
        isMutatingProxy = false
        pendingTargetText = nil
    }

    /// Fully clear undo/mirror state (after Undo, Cancel, or host send).
    func resetAll() {
        cancelPendingTasks()
        originalDraft = ""
        committedText = ""
        didModifyHostField = false
        hasSuccessfullyMirrored = false
        isMutatingProxy = false
        pendingTargetText = nil
        isActive = true
    }

    // MARK: - Debounced Live Update

    func scheduleMirror(replyText: String, proxyProvider: @escaping @MainActor () -> UITextDocumentProxy?) {
        let target = Self.normalizeReply(replyText)
        guard !target.isEmpty else { return }
        guard isActive else { return }

        // Skip redundant work if we already committed or queued this exact text.
        if target == committedText && typingTask == nil {
            pendingTargetText = nil
            return
        }

        pendingTargetText = target
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: self?.debounceNanos ?? 80_000_000)
            guard !Task.isCancelled, let self, let proxy = proxyProvider() else { return }
            self.executeMirror(to: target, proxy: proxy)
        }
    }

    // MARK: - Synchronous Flush (User Tapped "Done" or "Insert")

    /// Ensures the host field contains `replyText` when the user taps `Done` or `Insert`.
    /// Returns `true` if the field was updated or already matched cleanly.
    @discardableResult
    func commitFinalReply(_ replyText: String, proxy: UITextDocumentProxy) -> Bool {
        let target = Self.normalizeReply(replyText)
        guard !target.isEmpty else { return false }

        cancelPendingTasks()

        if isActive && hasSuccessfullyMirrored && committedText == target {
            let before = proxy.documentContextBeforeInput ?? ""
            let after = proxy.documentContextAfterInput ?? ""
            if after.isEmpty && before.hasSuffix(target) {
                return true
            }
        }

        // If we were mid-typing or in fallback mode, finish cleanly and synchronously.
        if isActive && didModifyHostField {
            let before = proxy.documentContextBeforeInput ?? ""
            let after = proxy.documentContextAfterInput ?? ""
            if after.isEmpty && before.hasSuffix(committedText) {
                let (prefixLen, deleteCount, insertTail) = Self.diff(from: committedText, to: target)
                _ = prefixLen
                isMutatingProxy = true
                deleteCharacters(count: deleteCount, proxy: proxy)
                if !insertTail.isEmpty {
                    proxy.insertText(insertTail)
                }
                isMutatingProxy = false
                committedText = target
                didModifyHostField = (target != originalDraft)
                hasSuccessfullyMirrored = true
                return true
            }
        }

        // Safe full draft replacement (proven Round 1 fallback).
        replaceDraftDirectly(with: target, proxy: proxy)
        committedText = target
        didModifyHostField = (target != originalDraft)
        hasSuccessfullyMirrored = true
        return true
    }

    // MARK: - Undo / Restore Original Draft

    /// Restores the original draft captured before mirroring/inserting.
    func restoreOriginalDraft(proxy: UITextDocumentProxy) {
        cancelPendingTasks()
        let draftToRestore = originalDraft
        replaceDraftDirectly(with: draftToRestore, proxy: proxy)
        committedText = draftToRestore
        didModifyHostField = false
        hasSuccessfullyMirrored = false
    }

    /// Safe full replacement of whatever is currently in the host field.
    func replaceDraftDirectly(with replacement: String, proxy: UITextDocumentProxy) {
        isMutatingProxy = true
        defer { isMutatingProxy = false }

        if let after = proxy.documentContextAfterInput, !after.isEmpty {
            proxy.adjustTextPosition(byCharacterOffset: after.count)
        }

        var deletedTotal = 0
        let maxDeletes = 2000
        while deletedTotal < maxDeletes {
            guard let before = proxy.documentContextBeforeInput, !before.isEmpty else {
                break
            }
            let chunkCount = min(before.count, maxDeletes - deletedTotal)
            for _ in 0..<chunkCount {
                proxy.deleteBackward()
            }
            deletedTotal += chunkCount
            if proxy.documentContextBeforeInput == before {
                break
            }
        }

        if !replacement.isEmpty {
            proxy.insertText(replacement)
        }
    }

    // MARK: - Core Diff + Chunked Typing + Verification

    private func executeMirror(to target: String, proxy: UITextDocumentProxy) {
        guard isActive else { return }

        // Cancel any in-progress chunked insertion cleanly; `committedText` already reflects
        // every chunk inserted so far!
        typingTask?.cancel()
        typingTask = nil
        verifyTask?.cancel()
        verifyTask = nil

        // 1. Pre-edit proxy verification.
        if !didModifyHostField {
            // First mirror edit: move cursor to end if user had cursor mid-draft.
            if let after = proxy.documentContextAfterInput, !after.isEmpty {
                isMutatingProxy = true
                proxy.adjustTextPosition(byCharacterOffset: after.count)
                isMutatingProxy = false
            }
            let before = proxy.documentContextBeforeInput ?? ""
            let after = proxy.documentContextAfterInput ?? ""
            guard after.isEmpty else {
                fallbackToInsert(reason: "non-empty afterInput before first edit")
                return
            }
            if !originalDraft.isEmpty && !before.hasSuffix(originalDraft) {
                // Host truncated or altered the draft before we started.
                fallbackToInsert(reason: "host context mismatch before first edit")
                return
            }
            committedText = originalDraft
        } else {
            let before = proxy.documentContextBeforeInput ?? ""
            let after = proxy.documentContextAfterInput ?? ""
            guard after.isEmpty, before.hasSuffix(committedText) else {
                fallbackToInsert(reason: "cursor moved or host context changed before edit")
                return
            }
        }

        if committedText == target {
            hasSuccessfullyMirrored = true
            return
        }

        // 2. Common-prefix diff on Swift grapheme clusters.
        let (commonPrefix, deleteCount, insertTail) = Self.diff(from: committedText, to: target)

        // 3. Delete differing suffix synchronously.
        isMutatingProxy = true
        if deleteCount > 0 {
            deleteCharacters(count: deleteCount, proxy: proxy)
            committedText = commonPrefix
            didModifyHostField = true

            // Guard against hosts where a multi-scalar emoji required extra deleteBackward or refused deletion.
            let afterDeleteBefore = proxy.documentContextBeforeInput ?? ""
            if !commonPrefix.isEmpty && !afterDeleteBefore.hasSuffix(commonPrefix) {
                // Try at most 2 corrective deletes if an emoji decomposed weirdly, else bail cleanly.
                var fixed = false
                for _ in 0..<2 {
                    proxy.deleteBackward()
                    if (proxy.documentContextBeforeInput ?? "").hasSuffix(commonPrefix) {
                        fixed = true
                        break
                    }
                }
                if !fixed {
                    isMutatingProxy = false
                    fallbackToInsert(reason: "deleteBackward post-check mismatch")
                    return
                }
            }
        }

        // 4. Insert the new tail in chunks over ≤ 300 ms so it reads as typing.
        if insertTail.isEmpty {
            isMutatingProxy = false
            committedText = target
            didModifyHostField = (target != originalDraft)
            hasSuccessfullyMirrored = true
            schedulePostEditVerification(expected: target, proxy: proxy)
            return
        }

        let chunks = Self.chunkText(insertTail, reduceMotion: UIAccessibility.isReduceMotionEnabled)
        if chunks.count <= 1 {
            proxy.insertText(insertTail)
            committedText = target
            didModifyHostField = (target != originalDraft)
            hasSuccessfullyMirrored = true
            isMutatingProxy = false
            schedulePostEditVerification(expected: target, proxy: proxy)
            return
        }

        let stepSeconds = min(0.032, maxTypingDurationSeconds / Double(chunks.count))
        let stepNanos = UInt64(stepSeconds * 1_000_000_000)

        typingTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isMutatingProxy = false
                self.typingTask = nil
            }
            for (idx, chunk) in chunks.enumerated() {
                if Task.isCancelled { return }
                proxy.insertText(chunk)
                self.committedText.append(chunk)
                self.didModifyHostField = true
                if idx < chunks.count - 1 {
                    try? await Task.sleep(nanoseconds: stepNanos)
                }
            }
            guard !Task.isCancelled else { return }
            self.hasSuccessfullyMirrored = true
            self.didModifyHostField = (self.committedText != self.originalDraft)
            self.schedulePostEditVerification(expected: self.committedText, proxy: proxy)
        }
    }

    private func schedulePostEditVerification(expected: String, proxy: UITextDocumentProxy) {
        verifyTask?.cancel()
        verifyTask = Task { [weak self] in
            // Allow one brief runloop/IPC turn for the host UITextView to commit proxy changes.
            try? await Task.sleep(nanoseconds: 35_000_000)
            guard !Task.isCancelled, let self, self.isActive, !self.isMutatingProxy else { return }
            let before = proxy.documentContextBeforeInput ?? ""
            let after = proxy.documentContextAfterInput ?? ""
            if !after.isEmpty || !before.hasSuffix(expected) {
                self.fallbackToInsert(reason: "post-edit verification mismatch (beforeLen=\(before.count), expectedLen=\(expected.count))")
            }
        }
    }

    private func fallbackToInsert(reason: String) {
        #if DEBUG
        mirrorLog.notice("[fallback] disabling live mirror: \(reason, privacy: .public)")
        #endif
        cancelPendingTasks()
        isMutatingProxy = false
        isActive = false
    }

    private func cancelPendingTasks() {
        debounceTask?.cancel()
        debounceTask = nil
        typingTask?.cancel()
        typingTask = nil
        verifyTask?.cancel()
        verifyTask = nil
    }

    private func deleteCharacters(count: Int, proxy: UITextDocumentProxy) {
        guard count > 0 else { return }
        for _ in 0..<count {
            proxy.deleteBackward()
        }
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
