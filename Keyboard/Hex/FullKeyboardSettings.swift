import Foundation

/// How hard the keys' haptic tap is (Settings › Keyboard › Strength). Light by default: testers
/// found Medium, the default until TestFlight in November 2026, too strong.
nonisolated enum KeyHapticStrength: String, CaseIterable, Sendable {
    case light
    case medium
    case strong
}
