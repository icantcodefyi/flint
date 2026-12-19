#!/usr/bin/env swift
// Generates all Flint brand assets from one mathematical source of truth:
// - Wordmark & lockup (outlined SF Pro Semibold SVGs + PNGs + clear space spec)
// - iOS 17/18 App Icons (1024x1024, RGB opaque, no alpha: default, dark, tinted)
// - iMessage App Icon stickersiconset (all Xcode sizes, RGB opaque, no alpha + Contents.json)
// - Social card (1200x630) & YouTube thumbnail (1280x720)

import AppKit
import CoreGraphics
import CoreText
import Foundation

// MARK: - Palette (Flint orange, warm near-black, off-white; nothing else)

struct RGB {
    let r: CGFloat, g: CGFloat, b: CGFloat
    let hex: String
    var cgColor: CGColor {
        CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [r, g, b, 1.0])!
    }
    var nsColor: NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }
}

let kFlintOrange = RGB(r: 1.0, g: 0x5A / 255.0, b: 0x1F / 255.0, hex: "#FF5A1F")
let kWarmBlack   = RGB(r: 0x14 / 255.0, g: 0x13 / 255.0, b: 0x11 / 255.0, hex: "#141311")
let kOffWhite    = RGB(r: 0xF6 / 255.0, g: 0xF5 / 255.0, b: 0xF3 / 255.0, hex: "#F6F5F3")
// Pure neutral luminance tones for iOS 18 Tinted App Icon only (per Apple HIG grayscale spec)
let kTintedBg    = RGB(r: 0x12 / 255.0, g: 0x12 / 255.0, b: 0x12 / 255.0, hex: "#121212")
let kTintedFg    = RGB(r: 0xF4 / 255.0, g: 0xF4 / 255.0, b: 0xF4 / 255.0, hex: "#F4F4F4")

// MARK: - Canonical Flint Mark (64x64 integer grid — exact match to SparkMark.swift & flint-mark.svg)
// Visual bbox: x in [6, 58] (w=52), y in [9, 55] (h=46). Symmetric margins: 6 horiz, 9 vert.

let kMarkShards: [[(CGFloat, CGFloat)]] = [
    [(17, 46), (6, 21), (19, 21), (21, 44)],
    [(25, 44), (34, 9), (50, 9), (30, 46)],
    [(32, 50), (51, 35), (58, 46), (34, 55)],
]

func drawMark(in ctx: CGContext, rect: CGRect, color: RGB) {
    // Note: CGContext has origin at bottom-left, whereas SVG 64x64 has origin at top-left.
    // Fit uniformly into rect preserving 1:1 aspect ratio.
    let s = min(rect.width, rect.height)
    let ox = rect.minX + (rect.width - s) * 0.5
    let oy = rect.minY + (rect.height - s) * 0.5

    ctx.saveGState()
    ctx.setFillColor(color.cgColor)
    for shard in kMarkShards {
        ctx.beginPath()
        for (idx, pt) in shard.enumerated() {
            let x = ox + (pt.0 / 64.0) * s
            let y = oy + ((64.0 - pt.1) / 64.0) * s
            if idx == 0 {
                ctx.move(to: CGPoint(x: x, y: y))
            } else {
                ctx.addLine(to: CGPoint(x: x, y: y))
            }
        }
        ctx.closePath()
        ctx.fillPath()
    }
    ctx.restoreGState()
}

func markSVGPaths(offsetX: CGFloat, offsetY: CGFloat, size: CGFloat, fillHex: String) -> String {
    var lines: [String] = []
    for shard in kMarkShards {
        let coords = shard.map { pt -> String in
            let x = offsetX + (pt.0 / 64.0) * size
            let y = offsetY + (pt.1 / 64.0) * size
            return String(format: "%.2f %.2f", x, y)
        }
        lines.append("  <path fill=\"\(fillHex)\" d=\"M \(coords.joined(separator: " L ")) Z\"/>")
    }
    return lines.joined(separator: "\n")
}

// MARK: - SF Pro Typography Helpers (CoreText native)

func sfProFont(size: CGFloat, weight: NSFont.Weight) -> CTFont {
    let nsFont = NSFont.systemFont(ofSize: size, weight: weight)
    return nsFont as CTFont
}

struct OutlinedText {
    let cgPath: CGPath      // in CoreGraphics coordinates (origin at baseline, y up)
    let tightBounds: CGRect // exact inked glyph bounding box
    let capHeight: CGFloat
    let advanceWidth: CGFloat
}

func outlineSFPro(text: String, size: CGFloat, weight: NSFont.Weight, trackingEm: CGFloat) -> OutlinedText {
    let font = sfProFont(size: size, weight: weight)
    let kern = size * trackingEm
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .kern: kern,
    ]
    let attrStr = NSAttributedString(string: text, attributes: attrs)
    let line = CTLineCreateWithAttributedString(attrStr)
    let runs = CTLineGetGlyphRuns(line) as! [CTRun]

    let combined = CGMutablePath()
    for run in runs {
        let runAttrs = CTRunGetAttributes(run) as NSDictionary
        let runFont = runAttrs[kCTFontAttributeName as NSString] as! CTFont
        let count = CTRunGetGlyphCount(run)
        var glyphs = [CGGlyph](repeating: 0, count: count)
        var positions = [CGPoint](repeating: .zero, count: count)
        CTRunGetGlyphs(run, CFRangeMake(0, count), &glyphs)
        CTRunGetPositions(run, CFRangeMake(0, count), &positions)

        for i in 0..<count {
            if let gPath = CTFontCreatePathForGlyph(runFont, glyphs[i], nil) {
                let transform = CGAffineTransform(translationX: positions[i].x, y: positions[i].y)
                combined.addPath(gPath, transform: transform)
            }
        }
    }
    let bounds = combined.boundingBoxOfPath
    let adv = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    return OutlinedText(cgPath: combined, tightBounds: bounds, capHeight: CTFontGetCapHeight(font), advanceWidth: adv)
}

func cgPathToSVGData(_ path: CGPath, translateX: CGFloat, baselineYInSVG: CGFloat) -> String {
    // Converts CGPath (y-up) to SVG path string (y-down) with x' = x + translateX, y' = baselineYInSVG - y
    var chunks: [String] = []
    path.applyWithBlock { elemPtr in
        let elem = elemPtr.pointee
        let pts = elem.points
        func fmt(_ p: CGPoint) -> String {
            String(format: "%.2f %.2f", p.x + translateX, baselineYInSVG - p.y)
        }
        switch elem.type {
        case .moveToPoint:
            chunks.append("M \(fmt(pts[0]))")
        case .addLineToPoint:
            chunks.append("L \(fmt(pts[0]))")
        case .addQuadCurveToPoint:
            chunks.append("Q \(fmt(pts[0])) \(fmt(pts[1]))")
        case .addCurveToPoint:
            chunks.append("C \(fmt(pts[0])) \(fmt(pts[1])) \(fmt(pts[2]))")
        case .closeSubpath:
            chunks.append("Z")
        @unknown default:
            break
        }
    }
    return chunks.joined(separator: " ")
}

func drawOutlinedText(_ outlined: OutlinedText, in ctx: CGContext, originX: CGFloat, baselineY: CGFloat, color: RGB) {
    ctx.saveGState()
    ctx.translateBy(x: originX, y: baselineY)
    ctx.addPath(outlined.cgPath)
    ctx.setFillColor(color.cgColor)
    ctx.fillPath()
    ctx.restoreGState()
}

// MARK: - PNG Writers (Opaque RGB — NO Alpha Channel! & Optional RGBA)

func makeOpaqueContext(width: Int, height: Int, fill: RGB) -> CGContext {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    // noneSkipLast produces an opaque 32bpp buffer, and we encode via ImageIO with hasAlpha = false (24-bit RGB PNG!)
    let ctx = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    ctx.setFillColor(fill.cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return ctx
}

func saveOpaquePNG(ctx: CGContext, to path: String) {
    guard let cgImg = ctx.makeImage() else { fatalError("Failed to make CGImage for \(path)") }
    // Ensure strictly 24-bit RGB (no alpha channel) via NSBitmapImageRep / ImageIO
    let url = URL(fileURLWithPath: path)
    let dir = url.deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
        fatalError("Failed to create PNG destination \(path)")
    }
    CGImageDestinationAddImage(dest, cgImg, nil)
    guard CGImageDestinationFinalize(dest) else {
        fatalError("Failed to write PNG \(path)")
    }
}

func writeString(_ text: String, to path: String) {
    let url = URL(fileURLWithPath: path)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! text.write(to: url, atomically: true, encoding: .utf8)
}

// MARK: - Paths

let root = "/Users/aniruddhdubge/Desktop/flint/Brand"
let wordmarkDir = "\(root)/wordmark"
let exportDir = "\(root)/export"
let imessageDir = "\(exportDir)/imessage"

// MARK: - 1. Wordmark & Lockup (SF Pro Semibold, -0.03em tracking)

func generateWordmarksAndLockups() {
    let fontSize: CGFloat = 160.0
    let tracking: CGFloat = -0.022
    let flint = outlineSFPro(text: "Flint", size: fontSize, weight: .semibold, trackingEm: tracking)

    let textW = flint.tightBounds.width
    let textH = flint.tightBounds.height // "Flint" has no descenders; tightBounds is pure ascender/cap band

    // --- Wordmark standalone ---
    let wmPadX: CGFloat = 80
    let wmPadY: CGFloat = 72
    let wmW = ceil(textW + wmPadX * 2)
    let wmH = ceil(textH + wmPadY * 2)

    for (suffix, bg, fg) in [("light", kOffWhite, kWarmBlack), ("dark", kWarmBlack, kOffWhite)] {
        // SVG (transparent background, crisp outlined SF Pro)
        let tx = wmPadX - flint.tightBounds.minX
        let baselineSVG = wmPadY + flint.tightBounds.maxY
        let pathD = cgPathToSVGData(flint.cgPath, translateX: tx, baselineYInSVG: baselineSVG)
        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 \(Int(wmW)) \(Int(wmH))" fill="none">
          <!-- Flint Wordmark: SF Pro Display Semibold, tracking -0.022em -->
          <path fill="\(fg.hex)" d="\(pathD)"/>
        </svg>
        """
        writeString(svg, to: "\(wordmarkDir)/flint-wordmark-\(suffix).svg")

        // PNG (2x resolution for retina clarity)
        let scale = 2
        let ctx = makeOpaqueContext(width: Int(wmW) * scale, height: Int(wmH) * scale, fill: bg)
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        let baselineCG = wmPadY - flint.tightBounds.minY
        drawOutlinedText(flint, in: ctx, originX: tx, baselineY: baselineCG, color: fg)
        saveOpaquePNG(ctx: ctx, to: "\(wordmarkDir)/flint-wordmark-\(suffix).png")
    }

    // --- Lockup: Mark + Wordmark ---
    // Visual mark height inside 64x64 grid is 46/64 = 0.71875 of markBoxSize.
    // Match mark visual height M to 1.06 * textH (slightly taller than cap height for optical parity).
    let M = round(textH * 1.06)          // visual height of the 3 shards
    let markBox = M / (46.0 / 64.0)      // full 64x64 grid size
    let markVisW = markBox * (52.0 / 64.0)
    let markLeftInset = markBox * (6.0 / 64.0)
    let markTopInset = markBox * (9.0 / 64.0)

    let gap = round(M * 0.30)            // crisp studio lockup spacing (0.30 M)
    let clearSpace = round(M * 0.50)     // clear space rule: 0.50 M on all 4 sides

    let contentW = markVisW + gap + textW
    let contentH = M
    let lockW = ceil(contentW + clearSpace * 2)
    let lockH = ceil(contentH + clearSpace * 2)

    // Coordinates in SVG (y-down):
    let markBoxX = clearSpace - markLeftInset
    let markBoxY = clearSpace - markTopInset
    let textLeftX = clearSpace + markVisW + gap
    let textTx = textLeftX - flint.tightBounds.minX
    // Optically align wordmark vertically centered within visual mark band [clearSpace .. clearSpace + M],
    // nudged +2px downward so the heavier bottom of "Flint" balances the upward-reaching center shard.
    let textTopSVG = clearSpace + (M - textH) * 0.5 + 2.0
    let textBaselineSVG = textTopSVG + flint.tightBounds.maxY

    for (suffix, bg, ink) in [("light", kOffWhite, kWarmBlack), ("dark", kWarmBlack, kOffWhite)] {
        let markPaths = markSVGPaths(offsetX: markBoxX, offsetY: markBoxY, size: markBox, fillHex: kFlintOrange.hex)
        let textD = cgPathToSVGData(flint.cgPath, translateX: textTx, baselineYInSVG: textBaselineSVG)
        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 \(Int(lockW)) \(Int(lockH))" fill="none">
          <!-- Flint Lockup: Mark (M=\(Int(M))) + gap (0.30M) + SF Pro Semibold (-0.022em), clear space 0.50M -->
        \(markPaths)
          <path fill="\(ink.hex)" d="\(textD)"/>
        </svg>
        """
        writeString(svg, to: "\(wordmarkDir)/flint-lockup-\(suffix).svg")

        let scale = 2
        let ctx = makeOpaqueContext(width: Int(lockW) * scale, height: Int(lockH) * scale, fill: bg)
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        // Convert SVG rect to CG rect (y-up)
        let markRectCG = CGRect(x: markBoxX, y: lockH - (markBoxY + markBox), width: markBox, height: markBox)
        drawMark(in: ctx, rect: markRectCG, color: kFlintOrange)
        let textBaselineCG = lockH - textBaselineSVG
        drawOutlinedText(flint, in: ctx, originX: textTx, baselineY: textBaselineCG, color: ink)
        saveOpaquePNG(ctx: ctx, to: "\(wordmarkDir)/flint-lockup-\(suffix).png")
    }

    // --- Lockup & Clear Space Spec Sheet (Clean visual reference, light) ---
    let specW = 1400
    let specH = 900
    let sctx = makeOpaqueContext(width: specW, height: specH, fill: kOffWhite)

    // Draw centered lockup inside spec at 1.15x scale
    let sScale: CGFloat = 1.15
    let drawW = lockW * sScale
    let drawH = lockH * sScale
    let sx0 = (CGFloat(specW) - drawW) * 0.5
    let sy0 = 330.0 // bottom of lockup frame in CG coords

    // Subtle shaded clear-space outer band (pure off-white vs slightly darker warm tint — using alpha of warm black)
    sctx.saveGState()
    sctx.setFillColor(CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [0.08, 0.075, 0.067, 0.055])!)
    sctx.fill(CGRect(x: sx0, y: sy0, width: drawW, height: drawH))
    // Inner content safe rect
    let innerX = sx0 + clearSpace * sScale
    let innerY = sy0 + clearSpace * sScale
    let innerW = contentW * sScale
    let innerH = contentH * sScale
    sctx.setFillColor(kOffWhite.cgColor)
    sctx.fill(CGRect(x: innerX, y: innerY, width: innerW, height: innerH))

    // Dashed perimeter & gap indicators
    sctx.setStrokeColor(CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [1.0, 0.353, 0.122, 0.65])!)
    sctx.setLineWidth(1.5)
    sctx.setLineDash(phase: 0, lengths: [6, 5])
    sctx.stroke(CGRect(x: sx0, y: sy0, width: drawW, height: drawH))
    sctx.stroke(CGRect(x: innerX, y: innerY, width: innerW, height: innerH))

    // Gap highlight band
    let gapX = innerX + markVisW * sScale
    let gapW = gap * sScale
    sctx.setFillColor(CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [1.0, 0.353, 0.122, 0.14])!)
    sctx.fill(CGRect(x: gapX, y: innerY, width: gapW, height: innerH))
    sctx.restoreGState()

    // Draw lockup on top
    sctx.saveGState()
    sctx.translateBy(x: sx0, y: sy0)
    sctx.scaleBy(x: sScale, y: sScale)
    let markRectCG = CGRect(x: markBoxX, y: lockH - (markBoxY + markBox), width: markBox, height: markBox)
    drawMark(in: sctx, rect: markRectCG, color: kFlintOrange)
    drawOutlinedText(flint, in: sctx, originX: textTx, baselineY: lockH - textBaselineSVG, color: kWarmBlack)
    sctx.restoreGState()

    // Clean SF Pro annotations (sentence case, no ALL CAPS)
    let titleOut = outlineSFPro(text: "Flint lockup and clear space", size: 34, weight: .semibold, trackingEm: -0.025)
    drawOutlinedText(titleOut, in: sctx, originX: 88, baselineY: CGFloat(specH) - 92, color: kWarmBlack)

    let notes: [(String, CGFloat)] = [
        ("Wordmark: SF Pro Display Semibold, tracking -0.022em, optically aligned to mark visual height (M).", 205),
        ("Spacing: 0.30 M between mark and wordmark. Minimum clear space: 0.50 M on all four sides.", 165),
        ("Minimum size: 16pt standalone mark (keyboard spark bar), 20pt cap height for full lockup.", 125),
        ("Colors: Flint orange #FF5A1F, warm near-black #141311, off-white #F6F5F3.", 85),
    ]
    for (line, yPos) in notes {
        let out = outlineSFPro(text: line, size: 22, weight: .regular, trackingEm: -0.005)
        drawOutlinedText(out, in: sctx, originX: 88, baselineY: yPos, color: kWarmBlack)
    }

    // Small dimension labels on the diagram (centered cleanly inside their bands)
    let lblClear = outlineSFPro(text: "0.50 M", size: 17, weight: .medium, trackingEm: 0)
    let leftBandCenterX = sx0 + clearSpace * sScale * 0.5 - lblClear.tightBounds.width * 0.5 - lblClear.tightBounds.minX
    drawOutlinedText(lblClear, in: sctx, originX: leftBandCenterX, baselineY: sy0 + drawH * 0.5 - lblClear.tightBounds.height * 0.5, color: kFlintOrange)
    let topBandCenterX = sx0 + drawW * 0.5 - lblClear.tightBounds.width * 0.5 - lblClear.tightBounds.minX
    let topBandCenterY = innerY + innerH + clearSpace * sScale * 0.5 - lblClear.tightBounds.height * 0.5
    drawOutlinedText(lblClear, in: sctx, originX: topBandCenterX, baselineY: topBandCenterY, color: kFlintOrange)
    let lblGap = outlineSFPro(text: "0.30 M", size: 16, weight: .medium, trackingEm: 0)
    drawOutlinedText(lblGap, in: sctx, originX: gapX + (gapW - lblGap.tightBounds.width) * 0.5 - lblGap.tightBounds.minX, baselineY: innerY - 28, color: kFlintOrange)

    saveOpaquePNG(ctx: sctx, to: "\(wordmarkDir)/flint-lockup-clearspace.png")
    print("Generated wordmarks & lockups in \(wordmarkDir)")
}

// MARK: - 2. App Icons (1024x1024, RGB opaque, NO alpha)

func renderIcon(width: Int, height: Int, bg: RGB, fg: RGB, markRatio: CGFloat, path: String) {
    let ctx = makeOpaqueContext(width: width, height: height, fill: bg)
    let shortSide = CGFloat(min(width, height))
    let mSize = shortSide * markRatio
    // Mark bbox on 64x64 grid is already symmetric (x: 6..58, y: 9..55), so exact centering is balanced.
    let rx = (CGFloat(width) - mSize) * 0.5
    let ry = (CGFloat(height) - mSize) * 0.5
    drawMark(in: ctx, rect: CGRect(x: rx, y: ry, width: mSize, height: mSize), color: fg)
    saveOpaquePNG(ctx: ctx, to: path)
}

func generateAppIcons() {
    // Default / Light: Flint orange ground + off-white spark
    renderIcon(width: 1024, height: 1024, bg: kFlintOrange, fg: kOffWhite, markRatio: 0.66, path: "\(exportDir)/AppIcon-1024.png")
    // iOS 18 Dark: Warm near-black ground + Flint orange spark
    renderIcon(width: 1024, height: 1024, bg: kWarmBlack, fg: kFlintOrange, markRatio: 0.66, path: "\(exportDir)/AppIcon-dark-1024.png")
    // iOS 18 Tinted: Neutral grayscale luminance (dark ground + bright neutral mark) so iOS tint maps cleanly
    renderIcon(width: 1024, height: 1024, bg: kTintedBg, fg: kTintedFg, markRatio: 0.66, path: "\(exportDir)/AppIcon-tinted-1024.png")

    // Also write ready-to-use AppIcon Contents.json reference
    let appIconContents = """
    {
      "images" : [
        {
          "filename" : "AppIcon-1024.png",
          "idiom" : "universal",
          "platform" : "ios",
          "size" : "1024x1024"
        },
        {
          "appearances" : [
            {
              "appearance" : "luminosity",
              "value" : "dark"
            }
          ],
          "filename" : "AppIcon-dark-1024.png",
          "idiom" : "universal",
          "platform" : "ios",
          "size" : "1024x1024"
        },
        {
          "appearances" : [
            {
              "appearance" : "luminosity",
              "value" : "tinted"
            }
          ],
          "filename" : "AppIcon-tinted-1024.png",
          "idiom" : "universal",
          "platform" : "ios",
          "size" : "1024x1024"
        }
      ],
      "info" : {
        "author" : "xcode",
        "version" : 1
      }
    }
    """
    writeString(appIconContents, to: "\(exportDir)/AppIcon-Contents.json")
    print("Generated iOS 17/18 App Icons in \(exportDir)")
}

// MARK: - 3. iMessage App Icon stickersiconset (all sizes, NO alpha + Contents.json)

func generateIMessageIcons() {
    struct Slot {
        let filename: String
        let w: Int
        let h: Int
        let sizeStr: String
        let scaleStr: String
        let idiom: String
        let platform: String?
    }

    // Exact match to Xcode's official iMessage App Icon.stickersiconset template
    let slots: [Slot] = [
        Slot(filename: "Icon-29x29@2x.png",  w: 58,   h: 58,  sizeStr: "29x29",    scaleStr: "2x", idiom: "iphone",        platform: nil),
        Slot(filename: "Icon-29x29@3x.png",  w: 87,   h: 87,  sizeStr: "29x29",    scaleStr: "3x", idiom: "iphone",        platform: nil),
        Slot(filename: "Icon-60x45@2x.png",  w: 120,  h: 90,  sizeStr: "60x45",    scaleStr: "2x", idiom: "iphone",        platform: nil),
        Slot(filename: "Icon-60x45@3x.png",  w: 180,  h: 135, sizeStr: "60x45",    scaleStr: "3x", idiom: "iphone",        platform: nil),
        Slot(filename: "Icon-29x29@2x.png",  w: 58,   h: 58,  sizeStr: "29x29",    scaleStr: "2x", idiom: "ipad",          platform: nil),
        Slot(filename: "Icon-67x50@2x.png",  w: 134,  h: 100, sizeStr: "67x50",    scaleStr: "2x", idiom: "ipad",          platform: nil),
        Slot(filename: "Icon-74x55@2x.png",  w: 148,  h: 110, sizeStr: "74x55",    scaleStr: "2x", idiom: "ipad",          platform: nil),
        Slot(filename: "Icon-27x20@2x.png",  w: 54,   h: 40,  sizeStr: "27x20",    scaleStr: "2x", idiom: "universal",     platform: "ios"),
        Slot(filename: "Icon-27x20@3x.png",  w: 81,   h: 60,  sizeStr: "27x20",    scaleStr: "3x", idiom: "universal",     platform: "ios"),
        Slot(filename: "Icon-32x24@2x.png",  w: 64,   h: 48,  sizeStr: "32x24",    scaleStr: "2x", idiom: "universal",     platform: "ios"),
        Slot(filename: "Icon-32x24@3x.png",  w: 96,   h: 72,  sizeStr: "32x24",    scaleStr: "3x", idiom: "universal",     platform: "ios"),
        Slot(filename: "Icon-1024x768.png",  w: 1024, h: 768, sizeStr: "1024x768", scaleStr: "1x", idiom: "ios-marketing", platform: "ios"),
    ]

    var rendered = Set<String>()
    var entries: [String] = []
    for s in slots {
        if !rendered.contains(s.filename) {
            // In 4:3 iMessage capsules, markRatio 0.72 of height gives strong legibility down to 27x20pt
            let ratio: CGFloat = (s.w == s.h) ? 0.66 : 0.72
            renderIcon(width: s.w, height: s.h, bg: kFlintOrange, fg: kOffWhite, markRatio: ratio, path: "\(imessageDir)/\(s.filename)")
            rendered.insert(s.filename)
        }
        var fields = [
            "      \"filename\" : \"\(s.filename)\"",
            "      \"idiom\" : \"\(s.idiom)\"",
        ]
        if let plat = s.platform {
            fields.append("      \"platform\" : \"\(plat)\"")
        }
        fields.append("      \"scale\" : \"\(s.scaleStr)\"")
        fields.append("      \"size\" : \"\(s.sizeStr)\"")
        entries.append("    {\n" + fields.joined(separator: ",\n") + "\n    }")
    }

    let contentsJSON = """
    {
      "images" : [
    \(entries.joined(separator: ",\n"))
      ],
      "info" : {
        "author" : "xcode",
        "version" : 1
      }
    }
    """
    writeString(contentsJSON, to: "\(imessageDir)/Contents.json")
    print("Generated \(rendered.count) iMessage icon PNGs + Contents.json in \(imessageDir)")
}

// MARK: - 4. Social Card (1200x630) & YouTube Thumbnail (1280x720)

func generateSocialAndThumbnail() {
    // --- Social Card: 1200x630 (Warm off-white studio poster, balanced left/right margins) ---
    // Left column: "Flint" + "Your keyboard answers with apps."
    // Right anchor: large sculpted Flint orange spark mark closing the composition with generous open space.
    do {
        let w = 1200, h = 630
        let ctx = makeOpaqueContext(width: w, height: h, fill: kOffWhite)

        let marginX: CGFloat = 104
        let titleOut = outlineSFPro(text: "Flint", size: 152, weight: .semibold, trackingEm: -0.022)
        let subOut   = outlineSFPro(text: "Your keyboard answers with apps.", size: 38, weight: .regular, trackingEm: -0.012)

        let stackGap: CGFloat = 34
        let stackH = titleOut.tightBounds.height + stackGap + subOut.tightBounds.height
        let stackBottomY = (CGFloat(h) - stackH) * 0.5 + 4

        let subBaselineY = stackBottomY - subOut.tightBounds.minY
        drawOutlinedText(subOut, in: ctx, originX: marginX - subOut.tightBounds.minX, baselineY: subBaselineY, color: kWarmBlack)

        let titleBottomY = stackBottomY + subOut.tightBounds.height + stackGap
        let titleBaselineY = titleBottomY - titleOut.tightBounds.minY
        drawOutlinedText(titleOut, in: ctx, originX: marginX - titleOut.tightBounds.minX, baselineY: titleBaselineY, color: kWarmBlack)

        // Large sculpted mark on the right, flush to the matching right margin (104px), optically centered vertically
        let markVisH: CGFloat = 228
        let markBox = markVisH / (46.0 / 64.0)
        let markRightInset = markBox * (6.0 / 64.0)
        let markBoxX = CGFloat(w) - marginX - (markBox - markRightInset)
        let markBoxY = (CGFloat(h) - markBox) * 0.5 + 4
        drawMark(in: ctx, rect: CGRect(x: markBoxX, y: markBoxY, width: markBox, height: markBox), color: kFlintOrange)

        saveOpaquePNG(ctx: ctx, to: "\(exportDir)/social-card-1200x630.png")
    }

    // --- YouTube Thumbnail: 1280x720 (Warm near-black ground, centered lockup + tagline, clear bottom-right for timestamp) ---
    do {
        let w = 1280, h = 720
        let ctx = makeOpaqueContext(width: w, height: h, fill: kWarmBlack)

        let titleOut = outlineSFPro(text: "Flint", size: 184, weight: .semibold, trackingEm: -0.022)
        let subOut   = outlineSFPro(text: "Your keyboard answers with apps.", size: 52, weight: .medium, trackingEm: -0.012)

        let textH = titleOut.tightBounds.height
        let M = round(textH * 1.06)
        let markBox = M / (46.0 / 64.0)
        let markVisW = markBox * (52.0 / 64.0)
        let markLeftInset = markBox * (6.0 / 64.0)
        let markTopInset = markBox * (9.0 / 64.0)
        let lockGap = round(M * 0.30)

        let lockupW = markVisW + lockGap + titleOut.tightBounds.width
        let rowGap: CGFloat = 56
        let totalBlockH = M + rowGap + subOut.tightBounds.height
        // Optically centered with slight upward lift (+18px) so YouTube's bottom-right duration pill never crowds it
        let blockBottomY = (CGFloat(h) - totalBlockH) * 0.5 + 18

        // Centered tagline
        let subX = (CGFloat(w) - subOut.tightBounds.width) * 0.5 - subOut.tightBounds.minX
        let subBaselineY = blockBottomY - subOut.tightBounds.minY
        drawOutlinedText(subOut, in: ctx, originX: subX, baselineY: subBaselineY, color: kOffWhite)

        // Centered mark + "Flint" lockup
        let lockLeftX = (CGFloat(w) - lockupW) * 0.5
        let markVisBottomY = blockBottomY + subOut.tightBounds.height + rowGap
        let markBoxBottomY = markVisBottomY - (markBox - markTopInset - M)
        let markBoxX = lockLeftX - markLeftInset
        drawMark(in: ctx, rect: CGRect(x: markBoxX, y: markBoxBottomY, width: markBox, height: markBox), color: kFlintOrange)

        let titleX = lockLeftX + markVisW + lockGap - titleOut.tightBounds.minX
        let titleBottomY = markVisBottomY + (M - textH) * 0.5 - 2.0
        let titleBaselineY = titleBottomY - titleOut.tightBounds.minY
        drawOutlinedText(titleOut, in: ctx, originX: titleX, baselineY: titleBaselineY, color: kOffWhite)

        saveOpaquePNG(ctx: ctx, to: "\(exportDir)/youtube-thumbnail-1280x720.png")
    }

    print("Generated social card & YouTube thumbnail in \(exportDir)")
}

generateWordmarksAndLockups()
generateAppIcons()
generateIMessageIcons()
generateSocialAndThumbnail()
print("All brand assets generated successfully.")
