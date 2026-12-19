import Foundation

/// Where screens come from: Claude live, or a recorded replay (demo/offline/tests).
public struct FlintEngine: Sendable {
    public enum Mode: Sendable, Equatable { case live, replay }
    public var mode: Mode
    public init(mode: Mode) { self.mode = mode }
    public static func live() -> FlintEngine { FlintEngine(mode: .live) }
    public static func replay() -> FlintEngine { FlintEngine(mode: .replay) }
}
