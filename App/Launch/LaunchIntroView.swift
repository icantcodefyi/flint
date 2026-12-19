import FlintKit
import SwiftUI
import UIKit

/// 600ms first-launch strike intro: three flint shards strike in staggered by 60ms,
/// the wordmark settles underneath, and then onboarding appears.
/// Respects Reduce Motion with a pure opacity crossfade.
struct LaunchIntroView: View {
    var frozenStage: Int? = nil
    let onComplete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var shardVisible: [Bool] = [false, false, false]
    @State private var wordmarkVisible: Bool = false
    @State private var hasTriggeredCompletion: Bool = false

    private static let markSize: CGFloat = 96
    private static let wordmarkSlotHeight: CGFloat = 48

    private static let shardOffsets: [CGSize] = [
        CGSize(width: 5, height: 7),   // Shard 0: upper-left rebounding chip
        CGSize(width: -4, height: 9),  // Shard 1: primary ascending flint spark
        CGSize(width: -7, height: -2), // Shard 2: lower-right kinetic spark
    ]

    var body: some View {
        ZStack {
            Brand.ground
                .ignoresSafeArea()

            // Pin the 72×72 spark mark to exact screen center (matching UILaunchScreen)
            // and place the wordmark in an overlay below so the mark never shifts vertically.
            ZStack {
                ForEach(0..<3, id: \.self) { index in
                    LaunchShardShape(shardIndex: index)
                        .fill(Brand.spark)
                        .opacity(shardVisible[index] ? 1 : 0)
                        .scaleEffect(reduceMotion ? 1.0 : (shardVisible[index] ? 1.0 : 0.90))
                        .offset(reduceMotion ? .zero : (shardVisible[index] ? .zero : Self.shardOffsets[index]))
                }
            }
            .frame(width: Self.markSize, height: Self.markSize)
            .overlay(alignment: .bottom) {
                Brand.Wordmark(size: 28, color: Brand.ink)
                    .opacity(wordmarkVisible ? 1 : 0)
                    .offset(y: reduceMotion ? 0 : (wordmarkVisible ? 0 : 6))
                    .frame(height: Self.wordmarkSlotHeight)
                    .offset(y: Self.wordmarkSlotHeight + 6)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Flint")
        }
        .onAppear {
            if let frozenStage {
                applyFrozenStage(frozenStage)
            }
        }
        .task {
            guard frozenStage == nil else { return }
            await runIntroSequence()
        }
    }

    private func applyFrozenStage(_ stage: Int) {
        switch stage {
        case 0:
            shardVisible = [true, true, true]
            wordmarkVisible = false
        case 1:
            shardVisible = [true, false, false]
            wordmarkVisible = false
        case 2:
            shardVisible = [true, true, false]
            wordmarkVisible = false
        case 3:
            shardVisible = [true, true, true]
            wordmarkVisible = false
        default:
            shardVisible = [true, true, true]
            wordmarkVisible = true
        }
    }

    @MainActor
    private func runIntroSequence() async {
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.24)) {
                shardVisible = [true, true, true]
                wordmarkVisible = true
            }
            try? await Task.sleep(for: .milliseconds(600))
            finishIfNeeded()
            return
        }

        let shardSpring = Animation.spring(response: 0.24, dampingFraction: 1.0)
        let wordmarkCurve = Animation.easeOut(duration: 0.20)

        // Subtle crisp haptic as the strike begins
        let haptic = UIImpactFeedbackGenerator(style: .light)
        haptic.prepare()

        // t = 0ms: Shard 0
        haptic.impactOccurred(intensity: 0.7)
        withAnimation(shardSpring) {
            shardVisible[0] = true
        }

        // t = 60ms: Shard 1
        try? await Task.sleep(for: .milliseconds(60))
        guard !Task.isCancelled else { return }
        withAnimation(shardSpring) {
            shardVisible[1] = true
        }

        // t = 120ms: Shard 2
        try? await Task.sleep(for: .milliseconds(60))
        guard !Task.isCancelled else { return }
        withAnimation(shardSpring) {
            shardVisible[2] = true
        }

        // t = 220ms: Wordmark settles
        try? await Task.sleep(for: .milliseconds(100))
        guard !Task.isCancelled else { return }
        withAnimation(wordmarkCurve) {
            wordmarkVisible = true
        }

        // t = 600ms total: hand off to onboarding
        try? await Task.sleep(for: .milliseconds(380))
        guard !Task.isCancelled else { return }
        finishIfNeeded()
    }

    private func finishIfNeeded() {
        guard !hasTriggeredCompletion else { return }
        hasTriggeredCompletion = true
        onComplete()
    }
}

/// Draws a single shard of the canonical 64×64 Flint `SparkMark` so each shard can strike in independently.
private struct LaunchShardShape: Shape {
    let shardIndex: Int

    private static let gridSize: CGFloat = 64
    private static let shards: [[(CGFloat, CGFloat)]] = [
        [(17, 46), (6, 21), (19, 21), (21, 44)],
        [(25, 44), (34, 9), (50, 9), (30, 46)],
        [(32, 50), (51, 35), (58, 46), (34, 55)],
    ]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 0, rect.height > 0, Self.shards.indices.contains(shardIndex) else {
            return path
        }
        let scale = min(rect.width, rect.height) / Self.gridSize
        let drawn = Self.gridSize * scale
        let ox = rect.minX + (rect.width - drawn) * 0.5
        let oy = rect.minY + (rect.height - drawn) * 0.5

        let vertices = Self.shards[shardIndex]
        guard let first = vertices.first else { return path }
        path.move(to: CGPoint(x: ox + first.0 * scale, y: oy + first.1 * scale))
        for vertex in vertices.dropFirst() {
            path.addLine(to: CGPoint(x: ox + vertex.0 * scale, y: oy + vertex.1 * scale))
        }
        path.closeSubpath()
        return path
    }
}
