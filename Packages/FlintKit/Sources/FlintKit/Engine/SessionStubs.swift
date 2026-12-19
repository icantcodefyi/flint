import Foundation

// Engine agent replaces these with the real implementation.
extension FlintSession {
    func engineAsk(_ request: String, context: FlintContext) {}
    func engineFollowUp(_ message: String) {}
    func engineCancel() {}
    func engineReset() {}
    func engineOpen(_ card: FlintCard) {}
}
