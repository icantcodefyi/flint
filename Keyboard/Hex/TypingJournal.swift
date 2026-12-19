import CoreGraphics
import Foundation
import UIKit

struct TypingJournalSettings {
    private enum Key {
        static let enabled = "experiments.typingJournal"
        static let erasedAt = "typingJournal.erasedAt"
    }

    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = UserDefaults.standard) {
        self.defaults = defaults
    }

    /// Learn how I type: on until you turn it off. Only a switch you turned off is saved as
    /// off, so an iPhone that never touched it learns.
    var isEnabled: Bool {
        get { defaults.map { $0.object(forKey: Key.enabled) as? Bool ?? true } ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.enabled) }
    }
    /// When Delete what Hex learned last ran, so another process drops what it still holds.
    var erasedAt: TimeInterval {
        get { defaults?.double(forKey: Key.erasedAt) ?? 0 }
        nonmutating set { defaults?.set(newValue, forKey: Key.erasedAt) }
    }
}

nonisolated struct TypingJournalKeyStats: Codable, Equatable, Sendable {
    var count = 0
    /// Sums of the tap's offset from the keycap centre, in keycap widths and heights.
    var dx = 0.0
    var dy = 0.0

    var meanOffset: CGVector { count == 0 ? .zero : CGVector(dx: dx / Double(count), dy: dy / Double(count)) }
}

nonisolated struct TypingJournalCorrection: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        /// You erased a word and typed another.
        case retyped
        /// Autocorrect replaced it on space.
        case autocorrected
        /// You undid autocorrect with one backspace.
        case undone
        /// You tapped a suggestion.
        case picked
        /// You tapped what you typed instead of the autocorrection space would apply.
        case keptTyped
    }

    var kind: Kind
    var typed: String
    var final: String
    var at: TimeInterval
    /// The keyboard language it was typed in (`KeyboardLanguage.rawValue`); nil for a
    /// journal written before corrections carried one. It marks the language either way
    /// (`Learn each language separately`).
    var language: String? = nil
}

nonisolated struct TypingJournalSnapshot: Codable, Equatable, Sendable {
    static let correctionLimit = 2000

    var keys: [String: TypingJournalKeyStats] = [:]
    var corrections: [TypingJournalCorrection] = []

    var tapCount: Int { keys.values.reduce(0) { $0 + $1.count } }
}

/// Bounded in-memory aggregates only. No app-group journal, serialized typing
/// history, background writers or cross-process sharing.
@MainActor
final class TypingJournal {
    private(set) var current = TypingJournalSnapshot()
    private var learned: TypingLearning?
    private var erasedWord: String?

    /// Fields a journal may learn from: plain text or web search that allows autocorrect,
    /// never addresses, codes, or anything credential-shaped.
    static func allows(field: KeyboardFieldKind, target: KeyboardTextTarget) -> Bool {
        guard target.isSecureTextEntry != true, field.takesWords, target.autocorrectionType != .no else { return false }
        let blocked: Set<UITextContentType> = [
            .password, .newPassword, .oneTimeCode, .username, .emailAddress, .URL,
            .creditCardNumber, .telephoneNumber,
        ]
        if let type = target.textContentType, blocked.contains(type) { return false }
        return true
    }

    func typingLearning(for language: KeyboardLanguage?) -> TypingLearning {
        if let learned { return learned }
        let value = TypingLearning.derive(from: current.corrections, language: language?.rawValue)
        learned = value
        return value
    }

    func recordTap(on key: KeyboardKey, at point: CGPoint) {
        guard let character = key.character?.lowercased(), character.count == 1,
              key.frame.width > 0, key.frame.height > 0 else { return }
        var stats = current.keys[character] ?? TypingJournalKeyStats()
        stats.count += 1
        stats.dx += Double((point.x - key.frame.midX) / key.frame.width)
        stats.dy += Double((point.y - key.frame.midY) / key.frame.height)
        current.keys[character] = stats
    }

    /// Called before a backspace removes part of the word being typed.
    func willErase(word: String?) {
        guard erasedWord == nil, let word, !word.isEmpty else { return }
        erasedWord = word
    }

    /// Called when a word is finished; a retyped word the erased one was a slip of is a fix
    /// (`TypingLearning.isSlip`), never a change of mind.
    func didFinish(word: String?, language: String? = nil) {
        defer { erasedWord = nil }
        guard let erased = erasedWord, let word, !word.isEmpty,
              erased.lowercased() != word.lowercased(),
              TypingLearning.isSlip(typed: erased, final: word, language: language)
        else { return }
        record(.retyped, typed: erased, final: word, language: language)
    }

    func record(_ kind: TypingJournalCorrection.Kind, typed: String, final: String, language: String? = nil) {
        guard !typed.isEmpty, !final.isEmpty, typed != final else { return }
        if kind != .retyped { erasedWord = nil }
        current.corrections.append(
            TypingJournalCorrection(
                kind: kind, typed: typed, final: final, at: Date().timeIntervalSince1970, language: language
            )
        )
        if current.corrections.count > TypingJournalSnapshot.correctionLimit {
            current.corrections.removeFirst(current.corrections.count - TypingJournalSnapshot.correctionLimit)
        }
        learned = nil
    }
}
