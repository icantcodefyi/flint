import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Flint brand identity: three flat colors (Flint orange, warm near-black, neutral off-white),
/// SF Pro Semibold wordmark, and canonical mark + wordmark lockup.
public enum Brand {
    // MARK: - Fixed Brand Palette (sRGB)

    /// Flint orange (`#FF5A1F`) — the single brand accent.
    public static let spark = Color(.sRGB, red: 1.0, green: 90.0 / 255.0, blue: 31.0 / 255.0, opacity: 1.0)

    /// Convenience alias for `Brand.spark`.
    public static let accent = spark

    /// Warm near-black (`#141311`) — flint stone dark tone.
    public static let stone = Color(.sRGB, red: 20.0 / 255.0, green: 19.0 / 255.0, blue: 17.0 / 255.0, opacity: 1.0)

    /// Neutral off-white (`#F6F5F3`) — light surface and high-contrast mark on spark orange.
    public static let chalk = Color(.sRGB, red: 246.0 / 255.0, green: 245.0 / 255.0, blue: 243.0 / 255.0, opacity: 1.0)

    /// High-contrast foreground placed directly on `Brand.spark`.
    public static let onSpark = chalk

    // MARK: - Light / Dark Adaptive Colors

    /// Primary brand ink: `#141311` in light mode, `#F6F5F3` in dark mode.
    public static var ink: Color {
        dynamicColor(
            light: (20.0 / 255.0, 19.0 / 255.0, 17.0 / 255.0),
            dark: (246.0 / 255.0, 245.0 / 255.0, 243.0 / 255.0)
        )
    }

    /// Primary brand ground: `#F6F5F3` in light mode, `#141311` in dark mode.
    public static var ground: Color {
        dynamicColor(
            light: (246.0 / 255.0, 245.0 / 255.0, 243.0 / 255.0),
            dark: (20.0 / 255.0, 19.0 / 255.0, 17.0 / 255.0)
        )
    }

    // MARK: - Lockup Proportions

    /// Display tracking multiplier (`-0.022em`) for SF Pro Semibold "Flint".
    public static let wordmarkTrackingRatio: CGFloat = -0.022

    /// Horizontal gap between mark and wordmark as a multiple of visual mark height `M`.
    public static let lockupGapRatio: CGFloat = 0.30

    /// Minimum clear space on all four sides as a multiple of visual mark height `M`.
    public static let clearSpaceRatio: CGFloat = 0.50

    // MARK: - Wordmark View

    /// The "Flint" wordmark set in SF Pro Semibold with tuned optical tracking (`-0.022em`).
    public struct Wordmark: View {
        public var size: CGFloat
        public var color: Color

        public init(size: CGFloat = 24, color: Color = Brand.ink) {
            self.size = size
            self.color = color
        }

        public var body: some View {
            Text("Flint")
                .font(.system(size: size, weight: .semibold, design: .default))
                .tracking(size * Brand.wordmarkTrackingRatio)
                .foregroundStyle(color)
                .accessibilityLabel("Flint")
        }
    }

    // MARK: - Mark + Wordmark Lockup

    /// Horizontal Flint lockup: `SparkMark` paired with `Brand.Wordmark` using exact studio spacing
    /// (`0.30 M` gap, optional `0.50 M` clear space).
    public struct Lockup: View {
        public var fontSize: CGFloat
        public var markColor: Color
        public var textColor: Color
        public var includeClearSpace: Bool

        public init(
            fontSize: CGFloat = 28,
            markColor: Color = Brand.spark,
            textColor: Color = Brand.ink,
            includeClearSpace: Bool = false
        ) {
            self.fontSize = fontSize
            self.markColor = markColor
            self.textColor = textColor
            self.includeClearSpace = includeClearSpace
        }

        /// Visual mark height `M`, optically matched to `1.06 ×` SF Pro cap height (`~0.72 × fontSize`).
        private var markVisualHeight: CGFloat {
            fontSize * 0.72 * 1.06
        }

        private var markVisualWidth: CGFloat {
            markVisualHeight * SparkMark.visualAspectRatio
        }

        public var body: some View {
            HStack(alignment: .center, spacing: markVisualHeight * Brand.lockupGapRatio) {
                SparkMark(insetToVisualBounds: true)
                    .fill(markColor)
                    .frame(width: markVisualWidth, height: markVisualHeight)
                Wordmark(size: fontSize, color: textColor)
            }
            .padding(includeClearSpace ? markVisualHeight * Brand.clearSpaceRatio : 0)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Flint")
        }
    }

    // MARK: - Platform Dynamic Color Helper

    private static func dynamicColor(
        light: (CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat)
    ) -> Color {
        #if canImport(UIKit)
        Color(uiColor: UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1.0)
        })
        #elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let c = isDark ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1.0)
        })
        #else
        Color(.sRGB, red: light.0, green: light.1, blue: light.2, opacity: 1.0)
        #endif
    }
}

public typealias FlintWordmark = Brand.Wordmark
public typealias FlintLockup = Brand.Lockup

#Preview("Brand Lockup Light & Dark") {
    VStack(spacing: 32) {
        Brand.Lockup(fontSize: 36, includeClearSpace: true)
            .background(Brand.ground)
            .environment(\.colorScheme, .light)

        Brand.Lockup(fontSize: 36, includeClearSpace: true)
            .background(Brand.ground)
            .environment(\.colorScheme, .dark)
    }
    .padding()
}
