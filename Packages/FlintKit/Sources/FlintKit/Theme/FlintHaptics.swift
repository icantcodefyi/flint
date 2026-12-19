import Foundation
#if os(iOS)
import UIKit
#endif

/// Multimodal haptic feedback synchronized to user interaction frames.
/// Fires only on meaningful state transitions (selection, increment, commit, error).
@MainActor
public enum FlintHaptics {
    #if os(iOS)
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private static let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private static let notificationGenerator = UINotificationFeedbackGenerator()
    #endif

    /// Crisp tick for choosing a chip, place, movie, poll option, or time.
    public static func selection() {
        #if os(iOS)
        selectionGenerator.selectionChanged()
        #endif
    }

    /// Light tap for steppers, checklist rows, and weight toggles.
    public static func lightTap() {
        #if os(iOS)
        lightImpact.impactOccurred()
        #endif
    }

    /// Deliberate confirmation pulse when committing the Reply via Send.
    public static func send() {
        #if os(iOS)
        mediumImpact.impactOccurred(intensity: 0.85)
        #endif
    }

    /// Error notification when a screen or query fails.
    public static func error() {
        #if os(iOS)
        notificationGenerator.notificationOccurred(.error)
        #endif
    }
}
