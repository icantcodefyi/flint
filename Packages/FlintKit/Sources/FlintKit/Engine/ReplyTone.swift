import Foundation

/// Only the draft and explicitly shared quote can authorize an emoji.
/// Digits have the Emoji Unicode property, but "7am" isn't an emoji.
struct ReplyTone {
    let source: String
    let allowsEmoji: Bool
    let casing: String
    let finalStop: Bool

    init(_ context: FlintContext) {
        let draft = context.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let quote = (context.quoted ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        source = draft.isEmpty ? quote : draft
        allowsEmoji = (draft + quote).contains(where: Self.isEmoji)
        finalStop = source.hasSuffix(".")
        if source.contains(where: \.isLowercase) && !source.contains(where: \.isUppercase) {
            casing = "Use all lowercase for surrounding prose and weekdays."
        } else if source.contains(where: \.isUppercase) && !source.contains(where: \.isLowercase) {
            casing = "Use ALL CAPS for surrounding prose like the draft."
        } else {
            casing = "Match the draft’s capitalization, for surrounding prose."
        }
    }

    static func isEmoji(_ character: Character) -> Bool {
        let scalars = character.unicodeScalars
        return scalars.contains { $0.properties.isEmojiPresentation || $0.value == 0xFE0F || $0.value == 0x20E3 }
    }

    var instructions: String {
        """
        Mirror the draft’s voice in Reply. If empty, take cues from the quote. Never translate or switch script.
        Preserve code-switching, including Hinglish ("sat ko dinner?" → "sat 8:30 chalein?").
        \(casing)
        Always preserve canonical capitalization for people (Sam), venues, areas (Toit, Indiranagar)
        and movie titles, even in lowercase or uppercase drafts. Preserve case-sensitive URLs verbatim.
        Mirror punctuation. \(finalStop ? "End the prose with a full stop." : "No trailing full stop, even before a link.")
        \(allowsEmoji ? "At most one emoji in the entire reply." : "No emoji in the reply.")
        On the keyboard write one paragraph, no line breaks, at most 200 characters including links.
        """
    }
}
