import UIKit
import XCTest

@MainActor
final class FullKeyboardEngineTests: XCTestCase {
    var target: FixtureTextTarget!

    var engine: FullKeyboardEngine!

    var now: TimeInterval = 100

    var suiteName: String!

    var defaults: UserDefaults!

    /// The layouts are Apple's iOS 27 keyboard; CI's newest simulator runtime is iOS 26.5, so the
    /// version these tests describe is pinned (the before-27 Ukrainian test sets 26 itself).
    var runningSystemMajorVersion = 0

    override func setUp() async throws {
        runningSystemMajorVersion = KeyboardLanguage.systemMajorVersion
        KeyboardLanguage.systemMajorVersion = 27
        suiteName = "FullKeyboardEngineTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        target = FixtureTextTarget()
        target.autocapitalizationType = UITextAutocapitalizationType.none
        let ac = AutocorrectEngine(learnedWords: LearnedWordsStore(defaults: defaults))
        engine = FullKeyboardEngine(suggestionExecution: .immediate, target: target, autocorrect: ac)
        engine.width = 393
        engine.clock = { [unowned self] in self.now }
        engine.configureForField()
    }

    override func tearDown() async throws {
        KeyboardLanguage.systemMajorVersion = runningSystemMajorVersion
        defaults.removePersistentDomain(forName: suiteName)
    }

    func point(_ kind: KeyKind) -> CGPoint {
        let key = engine.layout.key(kind)!
        return CGPoint(x: key.frame.midX, y: key.frame.midY)
    }

    func down(_ id: Int, _ kind: KeyKind) { engine.touchBegan(id: id, at: point(kind)) }

    func up(_ id: Int, _ kind: KeyKind) { engine.touchEnded(id: id, at: point(kind)) }

    func tap(_ kind: KeyKind) {
        let at = point(kind)
        engine.touchBegan(id: 1, at: at)
        engine.touchEnded(id: 1, at: at)
    }

    func type(_ text: String) {
        for ch in text {
            tap(ch == " " ? .space : .character(String(ch)))
            now += 0.5
        }
    }

    func tapAt(_ point: CGPoint, id: Int = 1) {
        engine.touchBegan(id: id, at: point)
        engine.touchEnded(id: id, at: point)
        now += 0.5
    }

    func suggestion(_ text: String, _ kind: KeyboardSuggestion.Kind = .secondary) -> KeyboardSuggestion {
        KeyboardSuggestion(displayText: kind == .keepLiteral ? "“\(text)”" : text, replacement: text, kind: kind)
    }

    /// "brown" in "the quick brown fox" selected and typed over: the cursor sits between the
    /// space before it and the space after it.
    func typeOverBrown() {
        type("the quick  fox")
        target.adjustTextPosition(byCharacterOffset: -4)
        engine.textDidChange()
    }

    func swipeEngine(_ text: String) -> (FixtureTextTarget, FullKeyboardEngine) {
        let field = FixtureTextTarget(text: text)
        field.autocapitalizationType = UITextAutocapitalizationType.none
        let keys = FullKeyboardEngine(
            suggestionExecution: .immediate,
            target: field,
            autocorrect: AutocorrectEngine(learnedWords: LearnedWordsStore(defaults: defaults))
        )
        keys.width = 393
        keys.configureForField()
        return (field, keys)
    }

    func swipeKeyboard(
        _ text: String = "", language: KeyboardLanguage = .english, target: FixtureTextTarget? = nil
    ) throws -> (FixtureTextTarget, KeyboardKeyPlaneView) {
        let field = target ?? FixtureTextTarget(text: text)
        field.autocapitalizationType = UITextAutocapitalizationType.none
        let keys = FullKeyboardEngine(
            suggestionExecution: .immediate,
            target: field,
            autocorrect: AutocorrectEngine(learnedWords: LearnedWordsStore(defaults: defaults))
        )
        keys.width = 390
        keys.language = language
        keys.configureForField()
        let plane = KeyboardKeyPlaneView(engine: keys)
        plane.swipe = SwipeTyping(engine: keys, model: try XCTUnwrap(TypingDecoderModel.bundled(language.rawValue)))
        return (field, plane)
    }

    func sample(_ point: CGPoint) -> KeyTouchSample {
        KeyTouchSample(point: point, timestamp: 0)
    }

    /// Swipes `word` through its keys' centres; `lift` false leaves the finger down.
    func swipe(_ word: String, on plane: KeyboardKeyPlaneView, id: Int = 50, lift: Bool = true) {
        swipe(points: SwipePath.through(word, keys: plane.engine.swipeKeys), on: plane, id: id, lift: lift)
    }

    func swipe(points: [CGPoint], on plane: KeyboardKeyPlaneView, id: Int = 50, lift: Bool = true) {
        plane.began(id: id, sample: sample(points[0]))
        for point in points.dropFirst() {
            plane.moved(id: id, sample: sample(point))
        }
        if lift { plane.ended(id: id, sample: sample(points[points.count - 1])) }
    }

    func tap(_ kind: KeyKind, on plane: KeyboardKeyPlaneView, id: Int = 60) {
        let key = plane.engine.layout.key(kind)!
        let centre = CGPoint(x: key.frame.midX, y: key.frame.midY)
        plane.began(id: id, sample: sample(centre))
        plane.ended(id: id, sample: sample(centre))
    }
}

@MainActor
class FixtureTextTarget: KeyboardTextTarget {
    private(set) var text: String
    private(set) var cursorIndex: Int
    let keyboardAppearance: UIKeyboardAppearance?
    var autocapitalizationType: UITextAutocapitalizationType? = .sentences
    var autocorrectionType: UITextAutocorrectionType? = .default
    var keyboardType: UIKeyboardType? = .default
    var returnKeyType: UIReturnKeyType? = .default
    var enablesReturnKeyAutomatically: Bool? = false
    var smartQuotesType: UITextSmartQuotesType?
    var smartDashesType: UITextSmartDashesType?
    var isSecureTextEntry: Bool?
    var textContentType: UITextContentType?
    var selectedText: String?
    var documentIdentifier: UUID?
    /// Simulates a host whose window reports no text after the cursor.
    var hidesAfterText = false
    /// Optional per-edit callback simulating UIKit's `UIInputViewController.textDidChange`.
    var onTextDidChange: (() -> Void)?

    init(text: String = "", appearance: UIKeyboardAppearance? = nil) {
        self.text = text
        self.cursorIndex = text.count
        keyboardAppearance = appearance
    }

    var documentContextBeforeInput: String? {
        let clamped = max(0, min(text.count, cursorIndex))
        let idx = text.index(text.startIndex, offsetBy: clamped)
        return String(text[..<idx])
    }

    var documentContextAfterInput: String? {
        hidesAfterText ? nil : String(text.dropFirst(max(0, min(text.count, cursorIndex))))
    }

    var hasText: Bool { !text.isEmpty }

    func insertText(_ inserted: String) {
        let clamped = max(0, min(text.count, cursorIndex))
        let idx = text.index(text.startIndex, offsetBy: clamped)
        text.insert(contentsOf: inserted, at: idx)
        cursorIndex = clamped + inserted.count
        onTextDidChange?()
    }

    func deleteBackward() {
        let clamped = max(0, min(text.count, cursorIndex))
        guard clamped > 0 else { return }
        let removeIdx = text.index(text.startIndex, offsetBy: clamped - 1)
        text.remove(at: removeIdx)
        cursorIndex = clamped - 1
        onTextDidChange?()
    }

    func adjustTextPosition(byCharacterOffset offset: Int) {
        cursorIndex = max(0, min(text.count, cursorIndex + offset))
    }
}
