import UIKit

/// A transient input sample. No logging or persistence.
struct KeyTouchSample {
    let point: CGPoint
    let timestamp: TimeInterval

    init(point: CGPoint, timestamp: TimeInterval) {
        self.point = point
        self.timestamp = timestamp
    }

    @MainActor init(_ touch: UITouch, in view: UIView) {
        self.init(point: touch.location(in: view), timestamp: touch.timestamp)
    }
}
