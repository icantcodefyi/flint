#!/usr/bin/env swift
// Renders Flint's 12-second transparent Strike Loop (1080x1080, 60 fps, 720 frames)
// into Apple ProRes 4444 with full alpha (Brand/video/strike-loop-12s.mov),
// plus a visual inspection contact sheet (Brand/video/strike-loop-contact-sheet.png)
// verified on checkerboard, light (#F6F5F3), and dark (#141311) grounds.
//
// Motion choreography (3 seamless 4.0s cycles = 12.000s exact loop):
//   0.00 - 0.34s : Three canonical shards strike outward from the unseen strike origin
//                  (26, 48) on the 64x64 grid, staggered 60 ms each (cubic ease-out, zero overshoot).
//   0.14 - 0.56s : 2pt-equivalent (6 px @ 1080p) Flint orange strike line draws left -> right.
//   0.56 - 2.40s : Streaming hairline progression along a subtle 18% track (clean architectural fill,
//                  no glow, no particles, no shimmer, no spinner).
//   2.40 - 2.90s : Hairline retracts cleanly left -> right into the trailing edge; mark gives
//                  a quiet 1.0 -> 1.028 -> 1.0 completion pulse (matches the light haptic).
//   2.90 - 3.45s : Settled hold.
//   3.45 - 3.82s : Shards retract cleanly back toward strike origin and fade out (0.18s clean rest).

import CoreGraphics
import CoreText
import AppKit
import Foundation

let kWidth = 1080
let kHeight = 1080
let kFPS = 60
let kDurationSec = 12.0
let kCycleSec = 4.0
let kTotalFrames = Int(kDurationSec * Double(kFPS)) // 720

let kOrangeR: CGFloat = 1.0
let kOrangeG: CGFloat = 0x5A / 255.0
let kOrangeB: CGFloat = 0x1F / 255.0

// Canonical 64x64 Flint mark shards (exact match to SparkMark.swift & flint-mark.svg)
let kMarkShards: [[(CGFloat, CGFloat)]] = [
    [(17, 46), (6, 21), (19, 21), (21, 44)],   // Left shard
    [(25, 44), (34, 9), (50, 9), (30, 46)],    // Center hero shard
    [(32, 50), (51, 35), (58, 46), (34, 55)],  // Lower-right forward shard
]
// Unseen strike origin in 64x64 SVG coordinates (y-down)
let kStrikeOrigin: (CGFloat, CGFloat) = (25.5, 49.0)

// Easing functions (Apple-style crisp ease-out, zero bounce/overshoot)
func clamp01(_ x: Double) -> Double { max(0.0, min(1.0, x)) }

func easeOutExpoish(_ t: Double) -> Double {
    let x = clamp01(t)
    return 1.0 - pow(1.0 - x, 3.6)
}

func easeInOutCubic(_ t: Double) -> Double {
    let x = clamp01(t)
    return x < 0.5 ? 4.0 * x * x * x : 1.0 - pow(-2.0 * x + 2.0, 3.0) / 2.0
}

func easeInCubic(_ t: Double) -> Double {
    let x = clamp01(t)
    return x * x * x
}

func drawStrikeFrame(in ctx: CGContext, width: CGFloat, height: CGFloat, cycleTime t: Double) {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let markBox: CGFloat = width * 0.34 // 367.2 px box
    let markCenterX = width * 0.5
    let markCenterY = height * 0.565

    // Completion micro-pulse when hairline finishes retracting (2.68s .. 2.98s)
    var globalPulse: CGFloat = 1.0
    if t >= 2.68 && t <= 2.98 {
        let u = (t - 2.68) / 0.30
        globalPulse = 1.0 + 0.028 * CGFloat(sin(u * Double.pi))
    }

    // Retract / exit phase (3.45s .. 3.82s)
    let exitU = clamp01((t - 3.45) / 0.37)
    let exitEase = easeInCubic(exitU)

    // 1. Draw the 3 shards with 60 ms stagger (0.00s, 0.06s, 0.12s)
    for (idx, shard) in kMarkShards.enumerated() {
        let onset = Double(idx) * 0.060
        let inU = clamp01((t - onset) / 0.220)
        if inU <= 0.0 || exitU >= 1.0 { continue }

        let inEase = easeOutExpoish(inU)
        // Radial strike distance factor from unseen strike origin
        let reach = CGFloat(inEase) * (1.0 - 0.35 * CGFloat(exitEase)) * globalPulse
        let alpha = CGFloat(min(1.0, inU * 3.2)) * CGFloat(1.0 - exitEase)
        if alpha <= 0.001 { continue }

        let s = markBox
        let ox = markCenterX - s * 0.5
        let oy = markCenterY - s * 0.5

        ctx.saveGState()
        ctx.setFillColor(CGColor(colorSpace: cs, components: [kOrangeR, kOrangeG, kOrangeB, alpha])!)
        ctx.beginPath()
        for (pIdx, pt) in shard.enumerated() {
            // Interpolate each vertex radially from kStrikeOrigin -> canonical position
            let vx = kStrikeOrigin.0 + (pt.0 - kStrikeOrigin.0) * reach
            let vy = kStrikeOrigin.1 + (pt.1 - kStrikeOrigin.1) * reach
            let px = ox + (vx / 64.0) * s
            let py = oy + ((64.0 - vy) / 64.0) * s
            if pIdx == 0 { ctx.move(to: CGPoint(x: px, y: py)) }
            else { ctx.addLine(to: CGPoint(x: px, y: py)) }
        }
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()
    }

    // 2. The Strike Line (Moment 1 choreography):
    //    - 0.14 -> 0.54s: draws left-to-right under the mark (the draft burn underline)
    //    - 0.54 -> 2.40s: acts as the quiet progress hairline (subtle 18% track + crisp active lead)
    //    - 2.40 -> 2.86s: retracts cleanly left-to-right into the right edge (0 -> 1 tail chase)
    let lineW: CGFloat = width * 0.64  // 691.2 px
    let lineH: CGFloat = 6.0           // crisp 2pt @3x hairline
    let lineLeft = (width - lineW) * 0.5
    let lineY = height * 0.335

    let drawIn = easeOutExpoish(clamp01((t - 0.14) / 0.40))
    let retract = easeInOutCubic(clamp01((t - 2.40) / 0.46))

    if drawIn > 0.001 && retract < 0.999 {
        // Subtle 18% full-width guide track visible during streaming window (0.50 -> 2.45s)
        let trackIn = clamp01((t - 0.44) / 0.18)
        let trackOut = 1.0 - clamp01((t - 2.38) / 0.22)
        let trackAlpha = 0.18 * CGFloat(min(trackIn, trackOut))
        if trackAlpha > 0.002 {
            let trackRect = CGRect(x: lineLeft, y: lineY, width: lineW, height: lineH)
            let tPath = CGPath(roundedRect: trackRect, cornerWidth: lineH * 0.5, cornerHeight: lineH * 0.5, transform: nil)
            ctx.saveGState()
            ctx.addPath(tPath)
            ctx.setFillColor(CGColor(colorSpace: cs, components: [kOrangeR, kOrangeG, kOrangeB, trackAlpha])!)
            ctx.fillPath()
            ctx.restoreGState()
        }

        // Active crisp 100% Flint orange strike bar
        var segStart: Double = 0.0
        var segEnd: Double = drawIn

        if t > 0.54 && t < 2.40 {
            // Streaming phase: two quiet architectural sweeps that settle at full 0..1 width by 2.35s
            let streamU = (t - 0.54) / (2.40 - 0.54) // 0..1 over 1.86s
            if streamU < 0.48 {
                // First pass tightens into a crisp streaming head gliding left -> right
                let p = easeInOutCubic(streamU / 0.48)
                segStart = p * 0.68
                segEnd = min(1.0, segStart + (1.0 - 0.62 * p))
            } else {
                // Second pass fills cleanly from 0 -> 100% completion
                let p = easeOutExpoish((streamU - 0.48) / 0.52)
                segStart = (1.0 - p) * 0.68 * (1.0 - p)
                segEnd = 1.0
            }
        } else if t >= 2.40 {
            // Retract left -> right into the trailing edge
            segStart = retract
            segEnd = 1.0
        }

        let x0 = lineLeft + CGFloat(segStart) * lineW
        let wSeg = max(0.0, CGFloat(segEnd - segStart) * lineW)
        if wSeg > 1.0 {
            let barAlpha = CGFloat(1.0 - pow(retract, 3.0))
            let rect = CGRect(x: x0, y: lineY, width: wSeg, height: lineH)
            let r = min(lineH * 0.5, wSeg * 0.5)
            let path = CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
            ctx.saveGState()
            ctx.addPath(path)
            ctx.setFillColor(CGColor(colorSpace: cs, components: [kOrangeR, kOrangeG, kOrangeB, barAlpha])!)
            ctx.fillPath()
            ctx.restoreGState()
        }
    }
}

// MARK: - Pipe Unpremultiplied RGBA frames directly to FFmpeg ProRes 4444

let outDir = "/Users/aniruddhdubge/Desktop/flint/Brand/video"
let movPath = "\(outDir)/strike-loop-12s.mov"
let sheetPath = "\(outDir)/strike-loop-contact-sheet.png"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

let ffmpeg = Process()
ffmpeg.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/ffmpeg")
ffmpeg.arguments = [
    "-y",
    "-loglevel", "error",
    "-f", "rawvideo",
    "-pix_fmt", "rgba",
    "-s", "\(kWidth)x\(kHeight)",
    "-r", "\(kFPS)",
    "-i", "-",
    "-c:v", "prores_ks",
    "-profile:v", "4444",
    "-qscale:v", "12",
    "-pix_fmt", "yuva444p10le",
    "-alpha_bits", "16",
    "-vendor", "apl0",
    "-color_primaries", "bt709",
    "-color_trc", "iec61966-2-1",
    "-colorspace", "bt709",
    "-movflags", "+faststart",
    movPath,
]

let stdinPipe = Pipe()
ffmpeg.standardInput = stdinPipe
try ffmpeg.run()

let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let bytesPerRow = kWidth * 4
let byteCount = bytesPerRow * kHeight
var premulBuf = [UInt8](repeating: 0, count: byteCount)
var straightBuf = [UInt8](repeating: 0, count: byteCount)

// Render one canonical 4.0s cycle (240 frames) and write it 3x for exact 12.0s seamless loop!
let cycleFrames = Int(kCycleSec * Double(kFPS)) // 240
var cachedCycle: [Data] = []
cachedCycle.reserveCapacity(cycleFrames)

for f in 0..<cycleFrames {
    let t = Double(f) / Double(kFPS)
    premulBuf.withUnsafeMutableBytes { rawPtr in
        memset(rawPtr.baseAddress!, 0, byteCount)
        let ctx = CGContext(
            data: rawPtr.baseAddress!,
            width: kWidth,
            height: kHeight,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        drawStrikeFrame(in: ctx, width: CGFloat(kWidth), height: CGFloat(kHeight), cycleTime: t)
    }

    // Unpremultiply alpha cleanly so FFmpeg yuva444p10le has zero dark fringing on light backgrounds
    for i in stride(from: 0, to: byteCount, by: 4) {
        let a = premulBuf[i + 3]
        if a == 0 {
            straightBuf[i] = 0
            straightBuf[i + 1] = 0
            straightBuf[i + 2] = 0
            straightBuf[i + 3] = 0
        } else if a == 255 {
            straightBuf[i] = premulBuf[i]
            straightBuf[i + 1] = premulBuf[i + 1]
            straightBuf[i + 2] = premulBuf[i + 2]
            straightBuf[i + 3] = 255
        } else {
            let af = Int(a)
            straightBuf[i]     = UInt8(min(255, (Int(premulBuf[i]) * 255 + af / 2) / af))
            straightBuf[i + 1] = UInt8(min(255, (Int(premulBuf[i + 1]) * 255 + af / 2) / af))
            straightBuf[i + 2] = UInt8(min(255, (Int(premulBuf[i + 2]) * 255 + af / 2) / af))
            straightBuf[i + 3] = a
        }
    }
    cachedCycle.append(Data(straightBuf))
}

let writeHandle = stdinPipe.fileHandleForWriting
for _ in 0..<3 {
    for frameData in cachedCycle {
        writeHandle.write(frameData)
    }
}
writeHandle.closeFile()
ffmpeg.waitUntilExit()
guard ffmpeg.terminationStatus == 0 else {
    fatalError("FFmpeg exited with status \(ffmpeg.terminationStatus)")
}
print("Rendered \(kTotalFrames) frames (12.0s @ 60fps ProRes 4444 alpha) -> \(movPath)")

// MARK: - Render Visual Inspection Contact Sheet (8 key timestamps on light, dark & checkerboard)

func drawCheckerboard(in ctx: CGContext, rect: CGRect, cell: CGFloat = 14) {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let c1 = CGColor(colorSpace: cs, components: [0.89, 0.88, 0.86, 1.0])!
    let c2 = CGColor(colorSpace: cs, components: [0.81, 0.80, 0.78, 1.0])!
    ctx.saveGState()
    ctx.clip(to: rect)
    var y = rect.minY
    var row = 0
    while y < rect.maxY {
        var x = rect.minX
        var col = row % 2
        while x < rect.maxX {
            ctx.setFillColor(col % 2 == 0 ? c1 : c2)
            ctx.fill(CGRect(x: x, y: y, width: cell, height: cell))
            x += cell
            col += 1
        }
        y += cell
        row += 1
    }
    ctx.restoreGState()
}

func drawLabel(_ text: String, size: CGFloat, weight: NSFont.Weight, r: CGFloat, g: CGFloat, b: CGFloat, in ctx: CGContext, x: CGFloat, y: CGFloat) {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let font = NSFont.systemFont(ofSize: size, weight: weight) as CTFont
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: CGColor(colorSpace: cs, components: [r, g, b, 1.0])!,
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
    ctx.saveGState()
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(x: x, y: y)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

do {
    let W = 1920, H = 1140
    let ctx = CGContext(
        data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
        space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.setFillColor(CGColor(colorSpace: cs, components: [0xF6/255.0, 0xF5/255.0, 0xF3/255.0, 1.0])!)
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

    drawLabel("Flint 12s strike loop (ProRes 4444 transparent, 1080×1080 @ 60 fps) — keyframe proof", size: 30, weight: .semibold, r: 0.08, g: 0.075, b: 0.067, in: ctx, x: 64, y: CGFloat(H) - 66)
    drawLabel("3 seamless 4.0s cycles · shown over transparency checkerboard (top row) and warm near-black #141311 (bottom row)", size: 18, weight: .regular, r: 0.42, g: 0.40, b: 0.37, in: ctx, x: 64, y: CGFloat(H) - 100)

    let stamps: [(Double, String)] = [
        (0.08, "0.08s · Shard 1–2 strike"),
        (0.24, "0.24s · Line burn sweep"),
        (0.55, "0.55s · Hairline hand-off"),
        (1.30, "1.30s · Streaming glide"),
        (2.25, "2.25s · Full lock"),
        (2.68, "2.68s · Hairline retract"),
        (3.20, "3.20s · Settled mark"),
        (3.64, "3.64s · Clean reset"),
    ]

    let tile: CGFloat = 416
    let gapX: CGFloat = 42
    let gapY: CGFloat = 58
    let startX: CGFloat = (CGFloat(W) - (tile * 4 + gapX * 3)) * 0.5
    let topRowY: CGFloat = CGFloat(H) - 140 - tile
    let botRowY: CGFloat = topRowY - tile - gapY

    for (idx, (ts, caption)) in stamps.enumerated() {
        let col = idx % 4
        let row = idx / 4
        let tx = startX + CGFloat(col) * (tile + gapX)
        let ty = row == 0 ? topRowY : botRowY
        let rect = CGRect(x: tx, y: ty, width: tile, height: tile)

        if row == 0 {
            drawCheckerboard(in: ctx, rect: rect, cell: 16)
        } else {
            ctx.setFillColor(CGColor(colorSpace: cs, components: [0x14/255.0, 0x13/255.0, 0x11/255.0, 1.0])!)
            ctx.fill(rect)
        }

        // Draw frame scaled cleanly into tile
        ctx.saveGState()
        ctx.translateBy(x: tx, y: ty)
        drawStrikeFrame(in: ctx, width: tile, height: tile, cycleTime: ts)
        ctx.restoreGState()

        // Hairline border
        ctx.setStrokeColor(CGColor(colorSpace: cs, components: [0.08, 0.075, 0.067, 0.18])!)
        ctx.setLineWidth(1.0)
        ctx.stroke(rect)

        drawLabel(caption, size: 16, weight: .medium, r: 0.08, g: 0.075, b: 0.067, in: ctx, x: tx, y: ty - 26)
    }

    let url = URL(fileURLWithPath: sheetPath)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    print("Wrote keyframe proof contact sheet -> \(sheetPath)")
}
