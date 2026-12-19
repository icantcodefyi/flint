import Foundation
extension TypingLearning {
    /// `derive(from:)` over the corrections typed in `language` and the ones never tagged;
    /// nil derives from all of them, as before.
    static func derive(from corrections: [TypingJournalCorrection], language: String?) -> TypingLearning {
        guard let language else { return derive(from: corrections) }
        return derive(from: corrections.filter { $0.language == nil || $0.language == language })
    }
}
