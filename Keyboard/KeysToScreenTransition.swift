import FlintKit
import UIKit

/// Lightweight geometric description of a single keycap taken from `QWERTYBoardView`.
/// Contains no bitmaps or UIView snapshots so transition memory stays near zero (< 50 KB).
struct KeycapGeometrySnapshot {
    let kind: KeyKind
    let row: Int
    let column: Int
    let frameInBoard: CGRect
    let cornerRadius: CGFloat
    let isShiftActive: Bool
    let returnStyle: ReturnVisualStyle
}

/// Pure transition overlay that morphs the 31–33 solid QWERTY keycaps into the exact skeleton
/// shapes of `FlintThinkingPlaceholder` (`FlintCanvas.swift`) on expand, and breaks the screen
/// back into QWERTY keycaps on `Done` / `Keys` / `Cancel`.
///
/// Design invariants:
/// - Solid `CALayer`-backed views only (no `snapshotView`, no `UIGraphicsImageRenderer`, zero pixel backing stores).
/// - Opaque resolved fills so adjacent welded slices never double-blend in dark mode.
/// - Bottom-aligned coordinate math guarantees 0pt screen-space jump across iOS custom keyboard
///   height transitions (`260pt` ↔ `430pt`).
/// - Interruptible at any millisecond via `cancel()`; releases all overlay layers immediately on finish.
/// - Respects `UIAccessibility.isReduceMotionEnabled` and independent static kill switch `isEnabled`.
@MainActor
final class KeysToScreenTransition {
    /// Independent kill switch (decoupled from `FlintSettings`).
    /// Flip to `false` to revert instantly to the classic crossfade.
    static let isEnabled: Bool = true

    static var shouldAnimate: Bool {
        isEnabled && !UIAccessibility.isReduceMotionEnabled
    }

    private(set) var isAnimating: Bool = false

    private weak var overlayView: UIView?
    private var animators: [UIViewPropertyAnimator] = []
    private var scheduledWorkItems: [DispatchWorkItem] = []
    private var generation: Int = 0

    deinit {
        MainActor.assumeIsolated {
            cancel()
        }
    }

    /// Cancels any in-flight morph and immediately tears down and releases the overlay.
    func cancel() {
        generation += 1
        scheduledWorkItems.forEach { $0.cancel() }
        scheduledWorkItems.removeAll()

        for animator in animators {
            if animator.state == .active {
                animator.stopAnimation(true)
            }
        }
        animators.removeAll()

        overlayView?.removeFromSuperview()
        overlayView = nil
        isAnimating = false
    }

    // MARK: - Forward: Keys Become The Screen

    struct ExpandContext {
        let container: UIView
        let boardView: QWERTYBoardView
        let sparkBarView: UIView
        let expandedView: UIView
        let isDark: Bool
        let isCompact: Bool
        let collapsedHeight: CGFloat
        let expandedHeight: CGFloat
        let sparkBarHeight: CGFloat
        /// Sets the keyboard's `heightConstraint` to `expandedHeight` and lays out immediately.
        let growHeightImmediate: () -> Void
        /// Hands off the orange strike hairline across the top edge.
        let beginCanvasHairline: (_ duration: TimeInterval) -> Void
        /// Called once the real `expandedView` has taken over and the overlay is released.
        let onComplete: () -> Void
    }

    func animateExpand(_ ctx: ExpandContext) {
        cancel()

        ctx.boardView.layoutIfNeeded()
        let snapshots = ctx.boardView.keycapSnapshots()
        let width = ctx.container.bounds.width
        guard width > 10, !snapshots.isEmpty else {
            ctx.growHeightImmediate()
            ctx.beginCanvasHairline(0.35)
            ctx.expandedView.isHidden = false
            ctx.expandedView.alpha = 1
            ctx.boardView.alpha = 0
            ctx.sparkBarView.alpha = 0
            ctx.onComplete()
            return
        }

        isAnimating = true
        generation += 1
        let activeGen = generation

        let palette = ctx.boardView.palette
        let colors = MorphColors(isDark: ctx.isDark, palette: palette)
        let targetLayout = SkeletonTargetLayout(
            width: width,
            height: ctx.expandedHeight,
            isCompact: ctx.isCompact,
            screenScale: ctx.container.window?.screen.scale ?? 3.0
        )

        let yOffsetToExpanded = ctx.expandedHeight - ctx.collapsedHeight
        let boardOriginYInExpanded = yOffsetToExpanded + ctx.sparkBarHeight

        let assignments = buildKeyAssignments(
            snapshots: snapshots,
            boardOriginYInExpanded: boardOriginYInExpanded,
            targetLayout: targetLayout,
            colors: colors
        )

        var overlayRef: UIView!
        var backdropRef: UIView!
        var keyViews: [(view: UIView, assignment: KeyAssignment)] = []
        var borderViews: [UIView] = []

        // Atomically resize container to `expandedHeight` and mount the overlay with every keycap
        // positioned at its exact pre-expand screen-space Y (bottom-anchored: 0pt visual jump).
        UIView.performWithoutAnimation {
            ctx.sparkBarView.alpha = 0
            ctx.boardView.alpha = 0
            ctx.expandedView.isHidden = false
            ctx.expandedView.alpha = 0

            ctx.growHeightImmediate()

            let finalWidth = ctx.container.bounds.width > 10 ? ctx.container.bounds.width : width
            let overlay = UIView(frame: CGRect(x: 0, y: 0, width: finalWidth, height: ctx.expandedHeight))
            overlay.backgroundColor = .clear
            overlay.isUserInteractionEnabled = false
            overlay.clipsToBounds = true
            overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            ctx.container.addSubview(overlay)
            overlayRef = overlay

            let backdrop = makeCanvasBackdrop(
                width: finalWidth,
                height: ctx.expandedHeight,
                canvasTop: targetLayout.canvasTop,
                colors: colors,
                includeHeaderTint: false
            )
            backdrop.alpha = 0
            overlay.addSubview(backdrop)
            backdropRef = backdrop

            keyViews.reserveCapacity(assignments.count)
            for item in assignments {
                let v = makeKeyView(
                    frame: item.keyFrame,
                    cornerRadius: item.keyCornerRadius,
                    fillColor: item.keyFillColor,
                    shadowOpacity: colors.keyShadowOpacity,
                    zPosition: item.zPosition
                )
                overlay.addSubview(v)
                keyViews.append((v, item))
            }

            borderViews = makeGroupBorderViews(for: targetLayout, colors: colors)
            for bv in borderViews {
                bv.alpha = 0
                overlay.addSubview(bv)
            }
        }

        overlayView = overlayRef
        ctx.beginCanvasHairline(0.36)

        // Smoothly bring in the canvas background behind the travelling keycaps (completes at 0.18s).
        let backdropFade = UIViewPropertyAnimator(duration: 0.16, curve: .easeOut) {
            backdropRef.alpha = 1
        }
        track(backdropFade)
        backdropFade.startAnimation(afterDelay: 0.02)

        // Animate every keycap with Apple-style spring physics + left-to-right wave following the orange line.
        let springDuration: TimeInterval = 0.38
        let springBounce: CGFloat = 0.03
        var maxDelay: TimeInterval = 0

        for (v, item) in keyViews {
            let normX = min(1, max(0, item.keyFrame.midX / max(1, width)))
            let delay = TimeInterval(normX) * 0.038 + TimeInterval(item.row) * 0.012
            maxDelay = max(maxDelay, delay)

            animateShadowOpacity(of: v.layer, from: colors.keyShadowOpacity, to: 0, duration: 0.12, delay: delay)

            // Unify fill color quickly so modifier keys blend seamlessly before the weld finishes.
            let colorAnim = UIViewPropertyAnimator(duration: 0.20, curve: .easeOut) {
                v.backgroundColor = item.targetFillColor
            }
            track(colorAnim)
            colorAnim.startAnimation(afterDelay: delay)

            let timing = UISpringTimingParameters(duration: springDuration, bounce: springBounce)
            let geomAnim = UIViewPropertyAnimator(duration: springDuration, timingParameters: timing)
            geomAnim.addAnimations {
                v.frame = item.targetFrame
                v.layer.cornerRadius = item.targetCornerRadius
            }
            track(geomAnim)
            geomAnim.startAnimation(afterDelay: delay)
        }

        // Crisp 0.5pt skeleton outlines appear as the welded shapes settle.
        let borderFade = UIViewPropertyAnimator(duration: 0.13, curve: .easeOut) {
            for bv in borderViews { bv.alpha = 1 }
        }
        track(borderFade)
        borderFade.startAnimation(afterDelay: 0.22)

        // Hand-off step 1: once `backdropRef` is 100% opaque below `canvasTop` (0.19s), bring
        // real `ExpandedFlintView` to alpha 1 underneath. Because `0..<canvasTop` is clear in the
        // overlay, the top header and 2pt orange strike hairline arrive live alongside the keys,
        // while the skeleton stays hidden behind the opaque backdrop until dissolve (zero bleed).
        schedule(after: 0.19, generation: activeGen) { [weak self] in
            guard let self else { return }
            let revealExpanded = UIViewPropertyAnimator(duration: 0.14, curve: .easeOut) {
                ctx.expandedView.alpha = 1
            }
            self.track(revealExpanded)
            revealExpanded.startAnimation()
        }

        // Hand-off step 2: dissolve the overlay gently once ExpandedFlintView is solid beneath it.
        let dissolveDelay = max(0.36, maxDelay + 0.30)
        schedule(after: dissolveDelay, generation: activeGen) { [weak self] in
            guard let self else { return }
            let dissolve = UIViewPropertyAnimator(duration: 0.12, curve: .easeOut) {
                overlayRef.alpha = 0
            }
            dissolve.addCompletion { [weak self] _ in
                guard let self, self.generation == activeGen else { return }
                self.finishOverlayCleanup()
                ctx.onComplete()
            }
            self.track(dissolve)
            dissolve.startAnimation()
        }
    }

    // MARK: - Reverse: The Screen Breaks Back Into Keys

    struct CollapseContext {
        let container: UIView
        let boardView: QWERTYBoardView
        let sparkBarView: UIView
        let expandedView: UIView?
        let isDark: Bool
        let isCompact: Bool
        let collapsedHeight: CGFloat
        let expandedHeight: CGFloat
        let sparkBarHeight: CGFloat
        /// Sets the keyboard's `heightConstraint` to `collapsedHeight` and lays out immediately.
        let shrinkHeightImmediate: () -> Void
        /// Called once QWERTY is live and the overlay has been released.
        let onComplete: () -> Void
    }

    func animateCollapse(_ ctx: CollapseContext) {
        cancel()

        ctx.boardView.layoutIfNeeded()
        let snapshots = ctx.boardView.keycapSnapshots()
        let width = ctx.container.bounds.width
        guard width > 10, !snapshots.isEmpty, ctx.container.window != nil else {
            ctx.sparkBarView.isHidden = false
            ctx.boardView.isHidden = false
            ctx.boardView.setGlyphsAlpha(1.0)
            ctx.sparkBarView.alpha = 1
            ctx.boardView.alpha = 1
            ctx.expandedView?.alpha = 0
            ctx.expandedView?.isHidden = true
            ctx.shrinkHeightImmediate()
            ctx.onComplete()
            return
        }

        isAnimating = true
        generation += 1
        let activeGen = generation

        let palette = ctx.boardView.palette
        let colors = MorphColors(isDark: ctx.isDark, palette: palette)
        let targetLayout = SkeletonTargetLayout(
            width: width,
            height: ctx.expandedHeight,
            isCompact: ctx.isCompact,
            screenScale: ctx.container.window?.screen.scale ?? 3.0
        )

        let yOffsetToExpanded = ctx.expandedHeight - ctx.collapsedHeight
        let boardOriginYInExpanded = yOffsetToExpanded + ctx.sparkBarHeight

        let assignments = buildKeyAssignments(
            snapshots: snapshots,
            boardOriginYInExpanded: boardOriginYInExpanded,
            targetLayout: targetLayout,
            colors: colors
        )

        var overlayRef: UIView!
        var backdropRef: UIView!
        var keyViews: [(view: UIView, assignment: KeyAssignment)] = []
        var borderViews: [UIView] = []

        UIView.performWithoutAnimation {
            let overlay = UIView(frame: CGRect(x: 0, y: 0, width: width, height: ctx.expandedHeight))
            overlay.backgroundColor = .clear
            overlay.isUserInteractionEnabled = false
            overlay.clipsToBounds = true
            overlay.alpha = 0
            ctx.container.addSubview(overlay)
            overlayRef = overlay

            let backdrop = makeCanvasBackdrop(
                width: width,
                height: ctx.expandedHeight,
                canvasTop: targetLayout.headerHeight,
                colors: colors,
                includeHeaderTint: true
            )
            backdrop.alpha = 1
            overlay.addSubview(backdrop)
            backdropRef = backdrop

            keyViews.reserveCapacity(assignments.count)
            for item in assignments {
                let v = makeKeyView(
                    frame: item.targetFrame,
                    cornerRadius: item.targetCornerRadius,
                    fillColor: item.targetFillColor,
                    shadowOpacity: 0,
                    zPosition: item.zPosition
                )
                overlay.addSubview(v)
                keyViews.append((v, item))
            }

            borderViews = makeGroupBorderViews(for: targetLayout, colors: colors)
            for bv in borderViews {
                bv.alpha = 1
                overlay.addSubview(bv)
            }

            // Prepare real board & spark bar underneath (hidden until landing).
            ctx.sparkBarView.isHidden = false
            ctx.sparkBarView.alpha = 0
            ctx.boardView.isHidden = false
            ctx.boardView.alpha = 0
            ctx.boardView.setGlyphsAlpha(0)
        }

        overlayView = overlayRef

        // Step 1 (0.00 -> 0.06s): Crisp veil from live screen content into the solid welded shapes.
        let veilIn = UIViewPropertyAnimator(duration: 0.06, curve: .easeOut) {
            overlayRef.alpha = 1
        }
        track(veilIn)
        veilIn.startAnimation()

        // Step 2 (0.05s): Hide real expanded canvas and break the shapes apart into QWERTY keys!
        // Row 0 drops FIRST so the top cards clear the 430→260 boundary completely before height shrinks.
        schedule(after: 0.05, generation: activeGen) { [weak self] in
            guard let self else { return }
            ctx.expandedView?.alpha = 0
            ctx.expandedView?.isHidden = true

            let borderOut = UIViewPropertyAnimator(duration: 0.06, curve: .easeOut) {
                for bv in borderViews { bv.alpha = 0 }
            }
            self.track(borderOut)
            borderOut.startAnimation()

            let backdropOut = UIViewPropertyAnimator(duration: 0.22, curve: .easeOut) {
                backdropRef.alpha = 0
            }
            self.track(backdropOut)
            backdropOut.startAnimation()

            let springDuration: TimeInterval = 0.33
            let springBounce: CGFloat = 0.03

            for (v, item) in keyViews {
                let normX = min(1, max(0, item.keyFrame.midX / max(1, width)))
                // Top cards lead the drop (row 0 = 0ms) so nothing clips when the keyboard shrinks.
                let delay = TimeInterval(item.row) * 0.010 + TimeInterval(1.0 - normX) * 0.022

                self.animateShadowOpacity(
                    of: v.layer,
                    from: 0,
                    to: colors.keyShadowOpacity,
                    duration: 0.13,
                    delay: delay + 0.15
                )

                let colorAnim = UIViewPropertyAnimator(duration: 0.22, curve: .easeOut) {
                    v.backgroundColor = item.keyFillColor
                }
                self.track(colorAnim)
                colorAnim.startAnimation(afterDelay: delay)

                let timing = UISpringTimingParameters(duration: springDuration, bounce: springBounce)
                let geomAnim = UIViewPropertyAnimator(duration: springDuration, timingParameters: timing)
                geomAnim.addAnimations {
                    v.frame = item.keyFrame
                    v.layer.cornerRadius = item.keyCornerRadius
                }
                self.track(geomAnim)
                geomAnim.startAnimation(afterDelay: delay)
            }
        }

        // Step 3 (0.26s): Every keycap is now inside the bottom 260pt zone below the spark bar.
        // Atomically shrink container to `collapsedHeight` while shifting overlay by `-yOffsetToExpanded`
        // so the landing keycaps stay at the exact same screen pixel (0pt jump, zero top clipping).
        schedule(after: 0.26, generation: activeGen) { [weak self] in
            guard let self else { return }
            UIView.performWithoutAnimation {
                ctx.shrinkHeightImmediate()
                overlayRef.frame = CGRect(
                    x: 0,
                    y: -yOffsetToExpanded,
                    width: ctx.container.bounds.width > 10 ? ctx.container.bounds.width : width,
                    height: ctx.expandedHeight
                )
                ctx.container.bringSubviewToFront(ctx.sparkBarView)
            }

            let sparkIn = UIViewPropertyAnimator(duration: 0.13, curve: .easeOut) {
                ctx.sparkBarView.alpha = 1
            }
            self.track(sparkIn)
            sparkIn.startAnimation()
        }

        // Step 4 (0.33s): Reveal real QWERTY board (with glyphs at 0) underneath, dissolve overlay,
        // and fade key glyphs smoothly back onto the settled keycaps.
        schedule(after: 0.33, generation: activeGen) { [weak self] in
            guard let self else { return }
            ctx.boardView.alpha = 1

            let dissolveOverlay = UIViewPropertyAnimator(duration: 0.07, curve: .easeOut) {
                overlayRef.alpha = 0
            }
            dissolveOverlay.addCompletion { [weak self] _ in
                guard let self, self.generation == activeGen else { return }
                self.finishOverlayCleanup()
                ctx.onComplete()
            }
            self.track(dissolveOverlay)
            dissolveOverlay.startAnimation()

            let glyphsIn = UIViewPropertyAnimator(duration: 0.11, curve: .easeOut) {
                ctx.boardView.setGlyphsAlpha(1.0)
            }
            self.track(glyphsIn)
            glyphsIn.startAnimation()
        }
    }

    // MARK: - Overlay Construction & Cleanup

    private func makeCanvasBackdrop(
        width: CGFloat,
        height: CGFloat,
        canvasTop: CGFloat,
        colors: MorphColors,
        includeHeaderTint: Bool
    ) -> UIView {
        let wrapper = UIView(frame: CGRect(x: 0, y: 0, width: width, height: height))
        wrapper.backgroundColor = includeHeaderTint ? colors.headerTint : .clear
        wrapper.isUserInteractionEnabled = false

        let canvasBg = UIView(frame: CGRect(x: 0, y: canvasTop, width: width, height: max(0, height - canvasTop)))
        canvasBg.backgroundColor = colors.canvasBackground
        canvasBg.isUserInteractionEnabled = false
        wrapper.addSubview(canvasBg)
        return wrapper
    }

    private func makeKeyView(
        frame: CGRect,
        cornerRadius: CGFloat,
        fillColor: UIColor,
        shadowOpacity: Float,
        zPosition: CGFloat
    ) -> UIView {
        let v = UIView(frame: frame)
        v.isUserInteractionEnabled = false
        v.backgroundColor = fillColor
        v.clipsToBounds = false
        v.layer.cornerCurve = .continuous
        v.layer.cornerRadius = cornerRadius
        v.layer.zPosition = zPosition
        v.layer.shadowColor = UIColor.black.cgColor
        v.layer.shadowOffset = CGSize(width: 0, height: 1.0)
        v.layer.shadowRadius = 0
        v.layer.shadowOpacity = shadowOpacity
        return v
    }

    private func makeGroupBorderViews(for layout: SkeletonTargetLayout, colors: MorphColors) -> [UIView] {
        var rects: [(CGRect, CGFloat)] = []
        for card in layout.visibleCards {
            rects.append((card, FlintTheme.Radius.card))
        }
        if let stepper = layout.stepperRect {
            rects.append((stepper, FlintTheme.Radius.control))
        }
        rects.append((layout.replyDockRect, FlintTheme.Radius.dock))

        return rects.map { rect, radius in
            let v = UIView(frame: rect)
            v.isUserInteractionEnabled = false
            v.backgroundColor = .clear
            v.layer.cornerCurve = .continuous
            v.layer.cornerRadius = radius
            v.layer.borderColor = colors.surfaceBorder.cgColor
            v.layer.borderWidth = 0.5
            v.layer.zPosition = 4
            return v
        }
    }

    private func animateShadowOpacity(
        of layer: CALayer,
        from: Float,
        to: Float,
        duration: TimeInterval,
        delay: TimeInterval
    ) {
        let anim = CABasicAnimation(keyPath: "shadowOpacity")
        anim.fromValue = from
        anim.toValue = to
        anim.duration = duration
        anim.beginTime = CACurrentMediaTime() + delay
        anim.fillMode = .backwards
        anim.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(anim, forKey: "flintKeyShadow")
        layer.shadowOpacity = to
    }

    private func track(_ animator: UIViewPropertyAnimator) {
        animators.append(animator)
    }

    private func schedule(after delay: TimeInterval, generation activeGen: Int, _ block: @escaping @MainActor () -> Void) {
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.generation == activeGen else { return }
                block()
            }
        }
        scheduledWorkItems.append(item)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func finishOverlayCleanup() {
        scheduledWorkItems.forEach { $0.cancel() }
        scheduledWorkItems.removeAll()
        animators.removeAll()
        overlayView?.removeFromSuperview()
        overlayView = nil
        isAnimating = false
    }

    // MARK: - Key-to-Skeleton Assignment & Seamless Weld Geometry

    private struct KeyAssignment {
        let row: Int
        let keyFrame: CGRect
        let keyCornerRadius: CGFloat
        let keyFillColor: UIColor
        let targetFrame: CGRect
        let targetCornerRadius: CGFloat
        let targetFillColor: UIColor
        let zPosition: CGFloat
    }

    private func buildKeyAssignments(
        snapshots: [KeycapGeometrySnapshot],
        boardOriginYInExpanded: CGFloat,
        targetLayout: SkeletonTargetLayout,
        colors: MorphColors
    ) -> [KeyAssignment] {
        var byRow: [Int: [KeycapGeometrySnapshot]] = [:]
        for snap in snapshots {
            byRow[snap.row, default: []].append(snap)
        }
        for row in byRow.keys {
            byRow[row]?.sort { $0.column < $1.column }
        }

        var result: [KeyAssignment] = []
        result.reserveCapacity(snapshots.count)

        func keyFrameInOverlay(_ snap: KeycapGeometrySnapshot) -> CGRect {
            snap.frameInBoard.offsetBy(dx: 0, dy: boardOriginYInExpanded)
        }

        func appendGroup(
            _ group: [KeycapGeometrySnapshot],
            into targetRect: CGRect,
            targetRadius: CGFloat,
            targetColor: UIColor,
            zPosition: CGFloat = 1
        ) {
            guard !group.isEmpty else { return }
            let slices = weldedSlices(
                count: group.count,
                in: targetRect,
                cornerRadius: targetRadius,
                sourceWidths: group.map { $0.frameInBoard.width }
            )
            for (idx, snap) in group.enumerated() {
                let slice = slices[idx]
                result.append(KeyAssignment(
                    row: snap.row,
                    keyFrame: keyFrameInOverlay(snap),
                    keyCornerRadius: snap.cornerRadius,
                    keyFillColor: colors.keyFill(for: snap),
                    targetFrame: slice.frame,
                    targetCornerRadius: slice.cornerRadius,
                    targetFillColor: targetColor,
                    zPosition: zPosition
                ))
            }
        }

        // Row 0 (10 keys: Q W E R T Y U I O P) -> Card Rail outlines.
        let row0 = byRow[0] ?? []
        if !row0.isEmpty {
            let cards = targetLayout.tilingCards
            let partitions = partition(row0, into: cards.count)
            for (cardIdx, group) in partitions.enumerated() {
                appendGroup(
                    group,
                    into: cards[cardIdx],
                    targetRadius: FlintTheme.Radius.card,
                    targetColor: colors.surfaceFill,
                    zPosition: 2
                )
            }
        }

        // Row 1 (9 keys: A..L, or 10 on numbers/symbols) -> 4 skeleton chips in `chipsSlot`.
        let row1 = byRow[1] ?? []
        if !row1.isEmpty {
            if !targetLayout.chipRects.isEmpty {
                let partitions = partition(row1, into: targetLayout.chipRects.count)
                for (chipIdx, group) in partitions.enumerated() {
                    appendGroup(
                        group,
                        into: targetLayout.chipRects[chipIdx],
                        targetRadius: 17,
                        targetColor: colors.chipFill,
                        zPosition: 2
                    )
                }
            } else {
                appendGroup(
                    row1,
                    into: targetLayout.replyDockRect,
                    targetRadius: FlintTheme.Radius.dock,
                    targetColor: colors.surfaceFill,
                    zPosition: 1
                )
            }
        }

        // Row 2 (Shift, Z..M, Delete) -> Stepper control bar (`stepperSlot`).
        let row2 = byRow[2] ?? []
        if !row2.isEmpty {
            if let stepperRect = targetLayout.stepperRect {
                appendGroup(
                    row2,
                    into: stepperRect,
                    targetRadius: FlintTheme.Radius.control,
                    targetColor: colors.surfaceFill,
                    zPosition: 2
                )
            } else {
                appendGroup(
                    row2,
                    into: targetLayout.replyDockRect,
                    targetRadius: FlintTheme.Radius.dock,
                    targetColor: colors.surfaceFill,
                    zPosition: 1
                )
            }
        }

        // Row 3 (123, [Globe], Space, Return) -> Space (+ left modifiers) stretch into Reply Dock,
        // while Return glides on top into the pill-shaped Done button.
        let row3 = byRow[3] ?? []
        if !row3.isEmpty {
            let returnKeys = row3.filter { $0.kind == .returnKey }
            let dockKeys = row3.filter { $0.kind != .returnKey }

            appendGroup(
                dockKeys,
                into: targetLayout.replyDockRect,
                targetRadius: FlintTheme.Radius.dock,
                targetColor: colors.surfaceFill,
                zPosition: 3
            )

            for ret in returnKeys {
                result.append(KeyAssignment(
                    row: ret.row,
                    keyFrame: keyFrameInOverlay(ret),
                    keyCornerRadius: ret.cornerRadius,
                    keyFillColor: colors.keyFill(for: ret),
                    targetFrame: targetLayout.donePillRect,
                    targetCornerRadius: 20,
                    targetFillColor: colors.donePillFill,
                    zPosition: 6
                ))
            }
        }

        return result
    }

    /// Computes opaque, mathematically seamless slices whose union equals `RoundedRectangle(rect, cornerRadius)`.
    private func weldedSlices(
        count: Int,
        in rect: CGRect,
        cornerRadius r: CGFloat,
        sourceWidths: [CGFloat]
    ) -> [(frame: CGRect, cornerRadius: CGFloat)] {
        guard count > 0 else { return [] }
        let safeR = min(r, rect.height / 2, rect.width / 2)

        if count == 1 {
            return [(rect, safeR)]
        }

        if count == 2 {
            let totalSrc = max(1, sourceWidths.reduce(0, +))
            let leftRatio = min(0.70, max(0.30, (sourceWidths.first ?? 1) / totalSrc))
            let splitX = rect.minX + rect.width * leftRatio
            let leftW = min(rect.width, max(safeR * 2, (splitX - rect.minX) + safeR))
            let rightW = min(rect.width, max(safeR * 2, (rect.maxX - splitX) + safeR))
            let leftRect = CGRect(x: rect.minX, y: rect.minY, width: leftW, height: rect.height)
            let rightRect = CGRect(x: rect.maxX - rightW, y: rect.minY, width: rightW, height: rect.height)
            return [(leftRect, safeR), (rightRect, safeR)]
        }

        let endW = min(rect.width, max(safeR * 2 + 2, rect.width / CGFloat(count) + safeR))
        let leftRect = CGRect(x: rect.minX, y: rect.minY, width: endW, height: rect.height)
        let rightRect = CGRect(x: rect.maxX - endW, y: rect.minY, width: endW, height: rect.height)

        let innerMinX = rect.minX + safeR
        let innerMaxX = rect.maxX - safeR
        let innerSpan = max(2, innerMaxX - innerMinX)
        let middleCount = count - 2
        let step = innerSpan / CGFloat(middleCount)

        var slices: [(CGRect, CGFloat)] = []
        slices.reserveCapacity(count)
        slices.append((leftRect, safeR))
        for j in 0..<middleCount {
            let x0 = max(innerMinX, innerMinX + CGFloat(j) * step - 1.0)
            let x1 = min(innerMaxX, innerMinX + CGFloat(j + 1) * step + 1.0)
            let midRect = CGRect(x: x0, y: rect.minY, width: max(2, x1 - x0), height: rect.height)
            slices.append((midRect, 0))
        }
        slices.append((rightRect, safeR))
        return slices
    }

    private func partition<T>(_ items: [T], into groups: Int) -> [[T]] {
        guard groups > 0 else { return [] }
        if groups == 1 { return [items] }

        if groups == 3 && items.count == 10 {
            return [
                Array(items[0..<3]),
                Array(items[3..<7]),
                Array(items[7..<10]),
            ]
        }

        if groups == 4 && items.count == 9 {
            return [
                Array(items[0..<2]),
                Array(items[2..<4]),
                Array(items[4..<6]),
                Array(items[6..<9]),
            ]
        }

        var result: [[T]] = []
        result.reserveCapacity(groups)
        let base = items.count / groups
        let rem = items.count % groups
        var start = 0
        for g in 0..<groups {
            let size = base + (g < rem ? 1 : 0)
            let end = min(items.count, start + size)
            result.append(Array(items[start..<end]))
            start = end
        }
        return result
    }
}

// MARK: - Exact Skeleton Target Geometry (Matches FlintThinkingPlaceholder / FlintSkeletonSlots)

private struct SkeletonTargetLayout {
    let headerHeight: CGFloat
    let canvasTop: CGFloat
    let visibleCards: [CGRect]
    let tilingCards: [CGRect]
    let chipRects: [CGRect]
    let stepperRect: CGRect?
    let replyDockRect: CGRect
    let donePillRect: CGRect

    init(width: CGFloat, height: CGFloat, isCompact: Bool, screenScale: CGFloat) {
        let hairlineDivider = 1.0 / max(1.0, screenScale)
        let topBar: CGFloat = 42.0 + hairlineDivider
        let strikeHairline: CGFloat = 2.0
        let canvasTop = topBar + strikeHairline
        self.headerHeight = topBar
        self.canvasTop = canvasTop

        let inset = FlintTheme.Spacing.canvasInset // 14
        let contentTop = canvasTop + 8.0
        let titleSlotBottom = contentTop + 22.0

        // Card Rail (`FlintSkeletonSlots.railSlot(cardWidth: 210, cardHeight: 102)`):
        let railTop = titleSlotBottom + 8.0 + 2.0
        let cardW: CGFloat = 210
        let cardH: CGFloat = 102
        let cardGap: CGFloat = 10

        let card0 = CGRect(x: inset, y: railTop, width: cardW, height: cardH)
        let card1 = CGRect(x: card0.maxX + cardGap, y: railTop, width: cardW, height: cardH)
        let card2 = CGRect(x: card1.maxX + cardGap, y: railTop, width: cardW, height: cardH)

        if width >= card2.minX + 36 {
            self.visibleCards = [card0, card1, card2]
            let clippedCard2W = max(60, min(cardW, width - card2.minX + 18))
            self.tilingCards = [
                card0,
                card1,
                CGRect(x: card2.minX, y: railTop, width: clippedCard2W, height: cardH),
            ]
        } else {
            self.visibleCards = [card0, card1]
            let clippedCard1W = max(80, min(cardW, width - card1.minX + 18))
            self.tilingCards = [
                card0,
                CGRect(x: card1.minX, y: railTop, width: clippedCard1W, height: cardH),
            ]
        }

        // Reply Dock (`FlintSkeletonSlots.replyDockSlot()`): pinned at bottom of `height`.
        let dockH: CGFloat = 54
        let dockBottomPad: CGFloat = 8
        let dockY = height - dockBottomPad - dockH
        let dockW = max(100, width - inset * 2)
        self.replyDockRect = CGRect(x: inset, y: dockY, width: dockW, height: dockH)

        let doneW: CGFloat = 78
        let doneH: CGFloat = 40
        let doneX = width - inset - 7 - doneW
        let doneY = dockY + 7
        self.donePillRect = CGRect(x: doneX, y: doneY, width: doneW, height: doneH)

        // Chips Row (`FlintSkeletonSlots.chipsSlot()`): label (10) + spacing (6) + centered 34pt pills in 44pt row.
        let railBottom = railTop + cardH + 2.0
        let chipsTop = railBottom + 8.0
        let chipY = chipsTop + 10.0 + 6.0 + 5.0
        let chipH: CGFloat = 34.0
        let chipWidths: [CGFloat] = [64, 68, 64, 64]

        if !isCompact && chipY + chipH < dockY - 8 {
            var chips: [CGRect] = []
            var x = inset
            for cw in chipWidths {
                chips.append(CGRect(x: x, y: chipY, width: cw, height: chipH))
                x += cw + 6.0
            }
            self.chipRects = chips
        } else {
            self.chipRects = []
        }

        // Stepper Row (`FlintSkeletonSlots.stepperSlot()`): 44pt control bar below chips.
        let chipsBottom = chipsTop + 10.0 + 6.0 + 44.0
        let stepperY = chipsBottom + 8.0
        let stepperH = FlintTheme.Spacing.minTouchTarget // 44
        if !isCompact && stepperY + stepperH < dockY - 4 {
            self.stepperRect = CGRect(x: inset, y: stepperY, width: dockW, height: stepperH)
        } else {
            self.stepperRect = nil
        }
    }
}

// MARK: - Resolved Opaque Colors (Zero Dark-Mode Alpha Stacking)

private struct MorphColors {
    let isDark: Bool
    let keyShadowOpacity: Float
    let headerTint: UIColor
    let canvasBackground: UIColor
    let surfaceFill: UIColor
    let surfaceBorder: UIColor
    let chipFill: UIColor
    let donePillFill: UIColor

    private let letterKeyOpaque: UIColor
    private let modifierKeyOpaque: UIColor
    private let shiftActiveOpaque: UIColor
    private let blueActionOpaque: UIColor

    init(isDark: Bool, palette: KeyboardPalette) {
        self.isDark = isDark
        self.keyShadowOpacity = isDark ? 0.48 : 0.30

        let traits = UITraitCollection(userInterfaceStyle: isDark ? .dark : .light)
        let canvasBg = UIColor.systemGroupedBackground.resolvedColor(with: traits)
        let surface = UIColor.secondarySystemGroupedBackground.resolvedColor(with: traits)
        let separator = UIColor.separator.resolvedColor(with: traits)
        let quaternary = UIColor.quaternarySystemFill.resolvedColor(with: traits)

        self.canvasBackground = canvasBg
        self.surfaceFill = surface
        self.surfaceBorder = separator.withAlphaComponent(0.32)
        self.headerTint = isDark ? surface.withAlphaComponent(0.25) : .clear

        // Composite translucent fills over their exact backing surface so every morphing slice is opaque.
        self.chipFill = Self.composite(foreground: quaternary, over: canvasBg)
        let brandSpark = UIColor(red: 1.0, green: 90.0 / 255.0, blue: 31.0 / 255.0, alpha: 0.22)
        self.donePillFill = Self.composite(foreground: brandSpark, over: surface)

        // Resolved opaque keycap fills matching `QWERTYBoardView` over the iOS keyboard material
        // (dark-mode values calibrated to exact iOS 18 system dark keyboard RGB: 90/255 letters, 53/255 modifiers).
        if isDark {
            self.letterKeyOpaque = UIColor(white: 90.0 / 255.0, alpha: 1.0)
            self.modifierKeyOpaque = UIColor(white: 53.0 / 255.0, alpha: 1.0)
            self.shiftActiveOpaque = palette.shiftActiveFill
        } else {
            let lightBackdrop = UIColor(red: 0.82, green: 0.835, blue: 0.855, alpha: 1.0)
            self.letterKeyOpaque = Self.composite(foreground: palette.letterKeyFill, over: lightBackdrop)
            self.modifierKeyOpaque = Self.composite(foreground: palette.modifierKeyFill, over: lightBackdrop)
            self.shiftActiveOpaque = Self.composite(foreground: palette.shiftActiveFill, over: lightBackdrop)
        }
        self.blueActionOpaque = palette.blueActionFill.resolvedColor(with: traits)
    }

    func keyFill(for snap: KeycapGeometrySnapshot) -> UIColor {
        switch snap.kind {
        case .character, .space:
            return letterKeyOpaque
        case .shift:
            return snap.isShiftActive ? shiftActiveOpaque : modifierKeyOpaque
        case .delete, .layerSwitch, .globe:
            return modifierKeyOpaque
        case .returnKey:
            return snap.returnStyle == .blueAction ? blueActionOpaque : modifierKeyOpaque
        }
    }

    private static func composite(foreground: UIColor, over background: UIColor) -> UIColor {
        var fr: CGFloat = 0, fg: CGFloat = 0, fb: CGFloat = 0, fa: CGFloat = 0
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        foreground.getRed(&fr, green: &fg, blue: &fb, alpha: &fa)
        background.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        let inv = 1.0 - fa
        return UIColor(
            red: fr * fa + br * inv,
            green: fg * fa + bg * inv,
            blue: fb * fa + bb * inv,
            alpha: 1.0
        )
    }
}
