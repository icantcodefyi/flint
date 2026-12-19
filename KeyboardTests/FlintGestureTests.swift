import UIKit
import XCTest
@MainActor
private final class SpyTrackpadHapticDriver: TrackpadHapticDriver {
    enum Call: Equatable {
        case impact(CGFloat)
        case prepareImpact
        case selection
        case prepareSelection
        case tearDown
    }

    private(set) var hasAllocatedImpactGenerator = false
    private(set) var calls: [Call] = []

    var triggers: [Call] {
        calls.filter {
            switch $0 {
            case .impact, .selection: true
            case .prepareImpact, .prepareSelection, .tearDown: false
            }
        }
    }

    var prepareCount: Int {
        calls.filter {
            switch $0 {
            case .prepareImpact, .prepareSelection: true
            case .impact, .selection, .tearDown: false
            }
        }.count
    }

    func impact(intensity: CGFloat) {
        hasAllocatedImpactGenerator = true
        calls.append(.impact(intensity))
    }

    func prepareImpact() {
        calls.append(.prepareImpact)
    }

    func selectionChanged() {
        calls.append(.selection)
    }

    func prepareSelection() {
        calls.append(.prepareSelection)
    }

    func tearDownImpact() {
        hasAllocatedImpactGenerator = false
        calls.append(.tearDown)
    }
}

extension FullKeyboardEngineTests {
    func testFlintSwipeSequence() throws {
        let (field, plane) = try swipeKeyboard()
        for word in ["hello", "dinner", "saturday", "tonight", "running"] {
            swipe(word, on: plane)
            XCTAssertEqual(field.text.lowercased().split(separator: " ").last.map(String.init), word)
            XCTAssertFalse(plane.engine.suggestions.isEmpty)
            XCTAssertTrue(plane.engine.suggestions.allSatisfy { $0.kind == .swiped })
        }
    }

    func testTrackpadLatchAndFullAccessGate() throws {
        let (_, plane) = try swipeKeyboard("hello ")
        let spy = SpyTrackpadHapticDriver()
        let feedback = TrackpadHapticFeedback(driver: spy)
        let space = try XCTUnwrap(plane.engine.layout.key(.space))
        let point = CGPoint(x: space.frame.midX, y: space.frame.midY)
        plane.engine.trackpadSelectionState.onHaptic = { feedback.handle($0) }
        for id in [1, 2] {
            feedback.allowsHaptics = { id == 2 }
            plane.began(id: id, sample: sample(point))
            XCTAssertTrue(spy.triggers.isEmpty)
            plane.engine.holdSpace(forTouch: id)
            plane.engine.holdSpace(forTouch: id)
            XCTAssertTrue(plane.engine.isTrackpadActive)
            XCTAssertEqual(spy.triggers, id == 2 ? [.impact(0.55)] : [])
            plane.ended(id: id, sample: sample(point))
            XCTAssertFalse(plane.engine.isTrackpadActive)
        }
        XCTAssertEqual(CoreHapticsKeyTickDriver.profile(for: .light), .init(intensity: 0.45, sharpness: 0.85))
    }

    func testSecureFieldExcludesSwipeAndLearning() throws {
        let (field, plane) = try swipeKeyboard()
        field.isSecureTextEntry = true
        plane.engine.journal = TypingJournal()
        XCTAssertNil(plane.engine.learning)
        XCTAssertFalse(plane.engine.allowsSwipes)
    }

    func deleteSample(_ keys: FullKeyboardEngine, dx: CGFloat = 0) -> KeyTouchSample {
        let key = keys.layout.key(.delete)!
        return KeyTouchSample(point: CGPoint(x: key.frame.midX + dx, y: key.frame.midY), timestamp: 0)
    }

    func testDeleteSwipeDeletesWordByWordRestoresAndCommitsOnLift() {
        let (field, keys) = swipeEngine("one two, three. four")
        let plane = KeyboardKeyPlaneView(engine: keys)
        var ticks = 0
        keys.onSelectionStep = { ticks += 1 }
        let step = keys.layout.letterWidth

        plane.began(id: 1, sample: deleteSample(keys))
        XCTAssertEqual(field.text, "one two, three. fou", "going down deletes a letter, as a tap does")
        plane.moved(id: 1, sample: deleteSample(keys, dx: -step * 0.6))
        XCTAssertEqual(field.text, "one two, three. fou", "less than a key width deletes nothing more")
        XCTAssertEqual(plane.deleteSwipe?.isActive, false)

        plane.moved(id: 1, sample: deleteSample(keys, dx: -step * 1.2))
        XCTAssertEqual(field.text, "one two, three. ")
        plane.moved(id: 1, sample: deleteSample(keys, dx: -step * 2.2))
        XCTAssertEqual(field.text, "one two, ", "punctuation and spaces go with the word before them")
        plane.moved(id: 1, sample: deleteSample(keys, dx: -step * 3.2))
        XCTAssertEqual(field.text, "one ")
        XCTAssertEqual(ticks, 3, "a tick per word")

        plane.moved(id: 1, sample: deleteSample(keys, dx: -step * 1.5))
        XCTAssertEqual(field.text, "one two, three. ", "sliding back types the words back")
        XCTAssertEqual(ticks, 5)

        plane.ended(id: 1, sample: deleteSample(keys, dx: -step * 1.5))
        XCTAssertEqual(field.text, "one two, three. ", "lifting keeps what is deleted")
        XCTAssertNil(plane.deleteSwipe)

        plane.began(id: 2, sample: deleteSample(keys))
        plane.ended(id: 2, sample: deleteSample(keys))
        XCTAssertEqual(field.text, "one two, three.", "a tap after it deletes one character")
    }

    func testDeleteSwipeStopsAtTheStartAndRestoresOnlyItsWords() {
        let (field, keys) = swipeEngine("hi there")
        let plane = KeyboardKeyPlaneView(engine: keys)
        let step = keys.layout.letterWidth
        plane.began(id: 1, sample: deleteSample(keys))
        plane.moved(id: 1, sample: deleteSample(keys, dx: -step * 6))
        XCTAssertEqual(field.text, "")
        plane.moved(id: 1, sample: deleteSample(keys))
        XCTAssertEqual(field.text, "hi ther", "the letter the press deleted stays deleted")
        plane.cancelled(id: 1, sample: deleteSample(keys))
        XCTAssertEqual(field.text, "hi ther")
    }
}
