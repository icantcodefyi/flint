import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Native iOS visual tokens for Flint.
/// One accent (#FF5A1F); everything else defers to Apple system colors, typography, and spacing.
public enum FlintTheme {
    // MARK: - Colors

    /// The single Flint accent: spark orange (#FF5A1F), sourced from Brand.spark.
    public static let accent = Brand.spark

    /// High-contrast dark ink (#141311) for text and icons placed directly on bright `#FF5A1F` fills (~5.95:1 WCAG AA).
    public static let onAccent = Brand.stone

    /// Accessible text-link orange: darkened in light mode (#B8380B, #8F2804 in Increase Contrast)
    /// and lifted in dark mode (#FF7A47, #FF9466 in Increase Contrast) for ≥4.5:1 on surfaces and `accentSoft`.
    public static var accentText: Color {
        #if canImport(UIKit)
        Color(uiColor: UIColor { traits in
            let highContrast = traits.accessibilityContrast == .high
            if traits.userInterfaceStyle == .dark {
                return highContrast
                    ? UIColor(red: 1.0, green: 148.0 / 255.0, blue: 102.0 / 255.0, alpha: 1.0)
                    : UIColor(red: 1.0, green: 122.0 / 255.0, blue: 71.0 / 255.0, alpha: 1.0)
            }
            return highContrast
                ? UIColor(red: 143.0 / 255.0, green: 40.0 / 255.0, blue: 4.0 / 255.0, alpha: 1.0)
                : UIColor(red: 184.0 / 255.0, green: 56.0 / 255.0, blue: 11.0 / 255.0, alpha: 1.0)
        })
        #elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let highContrast = appearance.bestMatch(from: [.accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua]) != nil
            if isDark {
                return highContrast
                    ? NSColor(srgbRed: 1.0, green: 148.0 / 255.0, blue: 102.0 / 255.0, alpha: 1.0)
                    : NSColor(srgbRed: 1.0, green: 122.0 / 255.0, blue: 71.0 / 255.0, alpha: 1.0)
            }
            return highContrast
                ? NSColor(srgbRed: 143.0 / 255.0, green: 40.0 / 255.0, blue: 4.0 / 255.0, alpha: 1.0)
                : NSColor(srgbRed: 184.0 / 255.0, green: 56.0 / 255.0, blue: 11.0 / 255.0, alpha: 1.0)
        })
        #else
        Color(.sRGB, red: 184.0 / 255.0, green: 56.0 / 255.0, blue: 11.0 / 255.0, opacity: 1.0)
        #endif
    }

    /// Subtle accent fill for selected chips and active highlights.
    public static let accentSoft = accent.opacity(0.13)

    /// Barely-there warm wash on selected cards so active state is immediately obvious in light and dark.
    public static let accentWash = accent.opacity(0.055)

    /// Subtle accent hairline for selected cards.
    public static let accentStroke = accent.opacity(0.42)

    /// Grouped canvas backdrop (matches iOS sheet / keyboard surface).
    public static var canvasBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .systemGroupedBackground)
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }

    /// Elevated card surface (Apple Maps / Wallet card fill).
    public static var surface: Color {
        #if canImport(UIKit)
        Color(uiColor: .secondarySystemGroupedBackground)
        #else
        Color(nsColor: .controlBackgroundColor)
        #endif
    }

    /// Secondary fill for unselected chips, pills, and compact wells.
    public static var surfaceSecondary: Color {
        #if canImport(UIKit)
        Color(uiColor: .tertiarySystemFill)
        #else
        Color(nsColor: .quaternaryLabelColor).opacity(0.25)
        #endif
    }

    /// Subtle quaternary fill for skeletons and recessed progress tracks.
    public static var surfaceTertiary: Color {
        #if canImport(UIKit)
        Color(uiColor: .quaternarySystemFill)
        #else
        Color(nsColor: .quaternaryLabelColor).opacity(0.16)
        #endif
    }

    /// Elevated control background (e.g. Reply dock and active chips).
    public static var surfaceElevated: Color {
        #if canImport(UIKit)
        Color(uiColor: .systemBackground)
        #else
        Color(nsColor: .textBackgroundColor)
        #endif
    }

    /// Primary text label.
    public static var labelPrimary: Color {
        #if canImport(UIKit)
        Color(uiColor: .label)
        #else
        Color(nsColor: .labelColor)
        #endif
    }

    /// Secondary metadata label (lifted in dark mode & Increase Contrast for comfortable WCAG AA contrast).
    public static var labelSecondary: Color {
        #if canImport(UIKit)
        Color(uiColor: UIColor { traits in
            let highContrast = traits.accessibilityContrast == .high
            if traits.userInterfaceStyle == .dark {
                return UIColor(red: 235.0 / 255.0, green: 235.0 / 255.0, blue: 245.0 / 255.0, alpha: highContrast ? 0.86 : 0.72)
            }
            return UIColor(red: 60.0 / 255.0, green: 60.0 / 255.0, blue: 67.0 / 255.0, alpha: highContrast ? 0.86 : 0.68)
        })
        #else
        Color(nsColor: .secondaryLabelColor)
        #endif
    }

    /// Tertiary hint / quiet metadata label (legible in dark mode and Increase Contrast).
    public static var labelTertiary: Color {
        #if canImport(UIKit)
        Color(uiColor: UIColor { traits in
            let highContrast = traits.accessibilityContrast == .high
            if traits.userInterfaceStyle == .dark {
                return UIColor(red: 235.0 / 255.0, green: 235.0 / 255.0, blue: 245.0 / 255.0, alpha: highContrast ? 0.74 : 0.56)
            }
            return UIColor(red: 60.0 / 255.0, green: 60.0 / 255.0, blue: 67.0 / 255.0, alpha: highContrast ? 0.74 : 0.58)
        })
        #else
        Color(nsColor: .tertiaryLabelColor)
        #endif
    }

    /// Hairline separator color.
    public static var separator: Color {
        #if canImport(UIKit)
        Color(uiColor: .separator)
        #else
        Color(nsColor: .separatorColor)
        #endif
    }

    /// Semantic status colors (native system palette).
    public static let positive = Color.green
    public static let warning = Color.orange
    public static let destructive = Color.red

    // MARK: - Spacing

    public enum Spacing {
        public static let xxs: CGFloat = 4
        public static let xs: CGFloat = 6
        public static let sm: CGFloat = 8
        public static let md: CGFloat = 12
        public static let lg: CGFloat = 14
        public static let xl: CGFloat = 18

        /// Horizontal canvas inset for keyboard-sized screens.
        public static let canvasInset: CGFloat = 14
        /// Minimum interactive hit target per Apple HIG.
        public static let minTouchTarget: CGFloat = 44
    }

    // MARK: - Corner Radii (Continuous)

    public enum Radius {
        public static let chip: CGFloat = 10
        public static let control: CGFloat = 12
        public static let card: CGFloat = 14
        public static let dock: CGFloat = 18
    }

    // MARK: - Typography

    /// Dynamic Type–aware SF Pro scale with optical sizing and tabular digits where numbers update live.
    public enum Typography {
        public static let screenTitle = Font.system(.headline, design: .default, weight: .semibold)
        public static let screenSubtitle = Font.system(.footnote, design: .default, weight: .regular)
        public static let sectionHeader = Font.system(.footnote, design: .default, weight: .semibold)
        public static let cardTitle = Font.system(.subheadline, design: .default, weight: .semibold)
        public static let body = Font.system(.subheadline, design: .default, weight: .regular)
        public static let bodyMedium = Font.system(.subheadline, design: .default, weight: .medium)
        public static let meta = Font.system(.footnote, design: .default, weight: .regular)
        public static let caption = Font.system(.caption, design: .default, weight: .medium)
        public static let badge = Font.system(.caption2, design: .default, weight: .semibold)
        public static let numeric = Font.system(.subheadline, design: .default, weight: .semibold).monospacedDigit()
        public static let numericLarge = Font.system(.title3, design: .rounded, weight: .semibold).monospacedDigit()
        public static let reply = Font.system(.footnote, design: .default, weight: .regular)
    }

    // MARK: - Motion

    /// Critically damped, interruptible springs under 300ms (zero gratuitous bounce).
    public enum Motion {
        /// Default UI state change (chips, toggles, card selection).
        public static let snappy = Animation.spring(response: 0.28, dampingFraction: 1.0)
        /// Slightly crisper response for press feedback.
        public static let press = Animation.easeOut(duration: 0.12)
        /// Streaming element appearance.
        public static let appear = Animation.easeOut(duration: 0.20)
        /// Progress bar and subtle value transitions.
        public static let subtle = Animation.easeOut(duration: 0.18)
    }
}
