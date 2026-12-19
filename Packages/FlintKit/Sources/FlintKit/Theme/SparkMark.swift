import SwiftUI

/// The canonical Flint spark mark: three chiseled shards radiating asymmetrically from
/// an unseen strike point on a 64x64 integer grid.
///
/// Exact shared geometry with `Brand/mark/flint-mark.svg`.
/// Scales cleanly from 16pt (keyboard spark bar) to 1024px (App Store icon) while
/// preserving its 1:1 aspect ratio and optical centering inside any frame.
public struct SparkMark: Shape, Sendable {
    /// When `false` (default), draws within the canonical 64x64 coordinate square
    /// (symmetric 6u horizontal / 9u vertical breathing margins).
    /// When `true`, maps the mark's tight visual bounding box (`52x46`) edge-to-edge.
    public var insetToVisualBounds: Bool

    public init(insetToVisualBounds: Bool = false) {
        self.insetToVisualBounds = insetToVisualBounds
    }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 0, rect.height > 0 else { return path }

        let sourceOriginX: CGFloat
        let sourceOriginY: CGFloat
        let sourceWidth: CGFloat
        let sourceHeight: CGFloat

        if insetToVisualBounds {
            sourceOriginX = Self.visualBounds.minX
            sourceOriginY = Self.visualBounds.minY
            sourceWidth = Self.visualBounds.width
            sourceHeight = Self.visualBounds.height
        } else {
            sourceOriginX = 0
            sourceOriginY = 0
            sourceWidth = Self.gridSize
            sourceHeight = Self.gridSize
        }

        let scale = min(rect.width / sourceWidth, rect.height / sourceHeight)
        let drawnWidth = sourceWidth * scale
        let drawnHeight = sourceHeight * scale
        let offsetX = rect.minX + (rect.width - drawnWidth) * 0.5
        let offsetY = rect.minY + (rect.height - drawnHeight) * 0.5

        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(
                x: offsetX + (x - sourceOriginX) * scale,
                y: offsetY + (y - sourceOriginY) * scale
            )
        }

        for shard in Self.shards {
            guard let first = shard.first else { continue }
            path.move(to: point(first.0, first.1))
            for vertex in shard.dropFirst() {
                path.addLine(to: point(vertex.0, vertex.1))
            }
            path.closeSubpath()
        }

        return path
    }

    // MARK: - Canonical 64x64 Grid Geometry

    public static let gridSize: CGFloat = 64
    public static let visualBounds = CGRect(x: 6, y: 9, width: 52, height: 46)

    /// Aspect ratio (`width / height`) of the mark's tight visual bounds (`52 / 46`).
    public static let visualAspectRatio: CGFloat = 52.0 / 46.0

    private static let shards: [[(CGFloat, CGFloat)]] = [
        // Upper-left rebounding chip
        [(17, 46), (6, 21), (19, 21), (21, 44)],
        // Primary ascending flint spark
        [(25, 44), (34, 9), (50, 9), (30, 46)],
        // Lower-right kinetic spark
        [(32, 50), (51, 35), (58, 46), (34, 55)],
    ]
}

#Preview("SparkMark Sizes") {
    VStack(spacing: 24) {
        HStack(spacing: 20) {
            SparkMark().fill(Brand.spark).frame(width: 16, height: 16)
            SparkMark().fill(Brand.spark).frame(width: 24, height: 24)
            SparkMark().fill(Brand.spark).frame(width: 44, height: 44)
            SparkMark().fill(Brand.spark).frame(width: 64, height: 64)
        }
        SparkMark()
            .fill(Brand.onSpark)
            .frame(width: 64, height: 64)
            .padding(18)
            .background(Brand.spark, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
    .padding(32)
    .background(Brand.ground)
}
