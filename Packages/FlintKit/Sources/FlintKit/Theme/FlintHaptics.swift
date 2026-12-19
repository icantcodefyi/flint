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
    private static let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    private static let notificationGenerator = UINotificationFeedbackGenerator()
    #endif

    /// Crisp tick for choosing a chip, place, movie, poll option, or time.
    public static func selection() {
        #if os(iOS)
        selectionGenerator.selectionChanged()
        #endif
    }

    /// Rigid strike impact when igniting a Flint screen.
    public static func rigid() {
        #if os(iOS)
        rigidImpact.impactOccurred(intensity: 0.9)
        #endif
    }

    /// Light tap for steppers, checklist rows, weight toggles, and content landing.
    public static func lightTap() {
        #if os(iOS)
        lightImpact.impactOccurred()
        #endif
    }

    /// Deliberate confirmation pulse when committing the Reply via Send/Insert.
    public static func send() {
        #if os(iOS)
        mediumImpact.impactOccurred(intensity: 0.85)
        #endif
    }

    /// Crisp success tick on Done (live-mirrored reply) or locking a poll.
    public static func success() {
        #if os(iOS)
        notificationGenerator.notificationOccurred(.success)
        #endif
    }

    /// Error notification when a screen or query fails.
    public static func error() {
        #if os(iOS)
        notificationGenerator.notificationOccurred(.error)
        #endif
    }
}
