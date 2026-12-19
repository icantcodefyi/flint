import FlintKit
import SwiftUI
import UIKit

/// 600ms first-launch strike intro: keeps the launch silhouette continuously visible
/// through the hand-off from `UILaunchScreen`, settles the three shards with a short
/// staggered pulse, reveals the wordmark underneath, and hands off to onboarding.
/// Respects Reduce Motion with a pure opacity crossfade.
struct LaunchIntroView: View {
    var frozenStage: Int? = nil
    let onComplete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var shardImpulsed: [Bool] = [false, false, false]
    @State private var wordmarkVisible: Bool = false
    @State private var hasTriggeredCompletion: Bool = false

    private static let markSize: CGFloat = 96
    private static let wordmarkSlotHeight: CGFloat = 48

    /// Subtle radial strike-settle offsets (in points) along each shard's natural axis.
    private static let shardImpulseOffsets: [CGSize] = [
        CGSize(width: -2.5, height: -2.0), // Shard 0: upper-left rebounding chip
        CGSize(width: 1.5, height: -3.0),  // Shard 1: primary ascending flint spark
        CGSize(width: 3.0, height: 1.5),   // Shard 2: lower-right kinetic spark
    ]

    var body: some View {
        ZStack {
            Color("LaunchBackground")

            // Match `UILaunchScreen` (`UIImageRespectsSafeAreaInsets: false`) by centering
            // the 96×96 mark inside the full-screen ZStack, keeping the silhouette solid
            // at full opacity through the hand-off.
            ZStack {
                ForEach(0..<3, id: \.self) { index in
                    LaunchShardShape(shardIndex: index)
                        .fill(Brand.spark)
                        .scaleEffect(reduceMotion ? 1.0 : (shardImpulsed[index] ? 1.03 : 1.0))
                        .offset(reduceMotion ? .zero : (shardImpulsed[index] ? Self.shardImpulseOffsets[index] : .zero))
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
        .ignoresSafeArea()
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
            shardImpulsed = [false, false, false]
            wordmarkVisible = false
        case 1:
            shardImpulsed = [true, false, false]
            wordmarkVisible = false
        case 2:
            shardImpulsed = [false, true, false]
            wordmarkVisible = false
        case 3:
            shardImpulsed = [false, false, true]
            wordmarkVisible = false
        default:
            shardImpulsed = [false, false, false]
            wordmarkVisible = true
        }
    }

    @MainActor
    private func runIntroSequence() async {
        if reduceMotion {
            // Silhouette stays seamlessly visible; only crossfade the wordmark in.
            withAnimation(.easeOut(duration: 0.24)) {
                wordmarkVisible = true
            }
            try? await Task.sleep(for: .milliseconds(560))
            guard !Task.isCancelled else { return }
            finishIfNeeded()
            return
        }

        let impulseCurve = Animation.easeOut(duration: 0.08)
        let settleSpring = Animation.spring(response: 0.24, dampingFraction: 1.0)
        let wordmarkCurve = Animation.easeOut(duration: 0.20)

        let haptic = UIImpactFeedbackGenerator(style: .light)
        haptic.prepare()
        haptic.impactOccurred(intensity: 0.7)

        // Short staggered shard settlement (opacity stays 1.0 throughout hand-off).
        for index in 0..<3 {
            if index > 0 {
                try? await Task.sleep(for: .milliseconds(45))
                guard !Task.isCancelled else { return }
            }
            withAnimation(impulseCurve) {
                shardImpulsed[index] = true
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(70))
                withAnimation(settleSpring) {
                    shardImpulsed[index] = false
                }
            }
        }

        // t ≈ 160ms: Wordmark settles in underneath
        try? await Task.sleep(for: .milliseconds(70))
        guard !Task.isCancelled else { return }
        withAnimation(wordmarkCurve) {
            wordmarkVisible = true
        }

        // t ≈ 600ms total: hand off to onboarding
        try? await Task.sleep(for: .milliseconds(440))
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
