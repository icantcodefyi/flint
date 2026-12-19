#!/usr/bin/env swift
// Generates the Flint Round 2 Video Kit stills & style sheet using native Apple SF Pro (CoreText):
// - Brand/video/end-card-1080x1350.png (+ -dark.png)
// - Brand/video/end-card-1920x1080.png (+ -dark.png)
// - Brand/video/title-card-1920x1080.png (+ -light.png)
// - Brand/video/title-card-1080x1350.png
// - Brand/video/lower-third-style-sheet.png (2160x1440 studio spec sheet)
// - Brand/video/lower-third-sample-1920x1080.png (transparent RGBA overlay sample)
// - Brand/video/caption-bar-sample-1080x1350.png (transparent RGBA 4:5 top-caption overlay sample)

import AppKit
import CoreGraphics
import CoreText
import Foundation

// MARK: - Palette

struct RGBA {
    let r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat
    init(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }
    init(hex: UInt32, alpha: CGFloat = 1.0) {
        self.r = CGFloat((hex >> 16) & 0xFF) / 255.0
        self.g = CGFloat((hex >> 8) & 0xFF) / 255.0
        self.b = CGFloat(hex & 0xFF) / 255.0
        self.a = alpha
    }
    var cgColor: CGColor {
        CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [r, g, b, a])!
    }
}

let kOrange      = RGBA(hex: 0xFF5A1F)
let kStone       = RGBA(hex: 0x141311)
let kChalk       = RGBA(hex: 0xF6F5F3)
let kMutedLight  = RGBA(hex: 0x6B665F) // Secondary ink on #F6F5F3 (WCAG AA+ contrast)
let kMutedDark   = RGBA(hex: 0xA39E96) // Secondary ink on #141311
let kFaintLight  = RGBA(hex: 0x918B83) // Tertiary ink on #F6F5F3
let kFaintDark   = RGBA(hex: 0x736E67) // Tertiary ink on #141311
let kRuleLight   = RGBA(hex: 0xDFDCD6)
let kRuleDark    = RGBA(hex: 0x2A2825)
let kCardLight   = RGBA(hex: 0xFFFFFF)

// Canonical Flint Mark (64x64 integer grid — exact match to SparkMark.swift & flint-mark.svg)
let kMarkShards: [[(CGFloat, CGFloat)]] = [
    [(17, 46), (6, 21), (19, 21), (21, 44)],
    [(25, 44), (34, 9), (50, 9), (30, 46)],
    [(32, 50), (51, 35), (58, 46), (34, 55)],
]

func drawMark(in ctx: CGContext, rect: CGRect, color: RGBA) {
    let s = min(rect.width, rect.height)
    let ox = rect.minX + (rect.width - s) * 0.5
    let oy = rect.minY + (rect.height - s) * 0.5
    ctx.saveGState()
    ctx.setFillColor(color.cgColor)
    for shard in kMarkShards {
        ctx.beginPath()
        for (i, pt) in shard.enumerated() {
            let x = ox + (pt.0 / 64.0) * s
            let y = oy + ((64.0 - pt.1) / 64.0) * s
            if i == 0 { ctx.move(to: CGPoint(x: x, y: y)) }
            else { ctx.addLine(to: CGPoint(x: x, y: y)) }
        }
        ctx.closePath()
        ctx.fillPath()
    }
    ctx.restoreGState()
}

// MARK: - SF Pro Typography Helpers (CoreText Outlined for crisp optical metrics)

struct TextRun {
    let line: CTLine
    let tightBounds: CGRect
    let advance: CGFloat
    let capHeight: CGFloat
}

func makeTextRun(_ text: String, size: CGFloat, weight: NSFont.Weight, trackingEm: CGFloat, color: RGBA) -> TextRun {
    let font = NSFont.systemFont(ofSize: size, weight: weight) as CTFont
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .kern: size * trackingEm,
        .foregroundColor: color.cgColor,
    ]
    let attr = NSAttributedString(string: text, attributes: attrs)
    let line = CTLineCreateWithAttributedString(attr)
    let tight = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    let adv = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    return TextRun(line: line, tightBounds: tight, advance: adv, capHeight: CTFontGetCapHeight(font))
}

func drawTextLeft(_ run: TextRun, in ctx: CGContext, x: CGFloat, baselineY: CGFloat) {
    ctx.saveGState()
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(x: x - run.tightBounds.minX, y: baselineY)
    CTLineDraw(run.line, ctx)
    ctx.restoreGState()
}

func drawTextCentered(_ run: TextRun, in ctx: CGContext, centerX: CGFloat, baselineY: CGFloat) {
    let x = centerX - run.tightBounds.width * 0.5 - run.tightBounds.minX
    ctx.saveGState()
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(x: x, y: baselineY)
    CTLineDraw(run.line, ctx)
    ctx.restoreGState()
}

func drawAttributedCentered(_ attr: NSAttributedString, in ctx: CGContext, centerX: CGFloat, baselineY: CGFloat) {
    let line = CTLineCreateWithAttributedString(attr)
    let tight = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    let x = centerX - tight.width * 0.5 - tight.minX
    ctx.saveGState()
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(x: x, y: baselineY)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

// MARK: - Context & PNG Export Helpers

func makeOpaqueContext(width: Int, height: Int, fill: RGBA) -> CGContext {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.setAllowsFontSmoothing(true)
    ctx.setShouldSmoothFonts(false)
    ctx.interpolationQuality = .high
    ctx.setFillColor(fill.cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return ctx
}

func makeTransparentContext(width: Int, height: Int) -> CGContext {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.setShouldSmoothFonts(false)
    ctx.interpolationQuality = .high
    ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
    return ctx
}

func savePNG(ctx: CGContext, to path: String) {
    let url = URL(fileURLWithPath: path)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let img = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
        fatalError("Failed to save PNG \(path)")
    }
    CGImageDestinationAddImage(dest, img, nil)
    guard CGImageDestinationFinalize(dest) else {
        fatalError("Failed to finalize PNG \(path)")
    }
}

func fillRoundedRect(in ctx: CGContext, rect: CGRect, radius: CGFloat, color: RGBA) {
    ctx.saveGState()
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.addPath(path)
    ctx.setFillColor(color.cgColor)
    ctx.fillPath()
    ctx.restoreGState()
}

func strokeRoundedRect(in ctx: CGContext, rect: CGRect, radius: CGFloat, color: RGBA, width: CGFloat) {
    ctx.saveGState()
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.addPath(path)
    ctx.setStrokeColor(color.cgColor)
    ctx.setLineWidth(width)
    ctx.strokePath()
    ctx.restoreGState()
}

let outDir = "/Users/aniruddhdubge/Desktop/flint/Brand/video"

// MARK: - 1. End Cards (1080x1350 & 1920x1080, Light & Dark)

func generateEndCard(width: Int, height: Int, dark: Bool, filename: String) {
    let bg     = dark ? kStone : kChalk
    let ink    = dark ? kChalk : kStone
    let muted  = dark ? kMutedDark : kMutedLight
    let faint  = dark ? kFaintDark : kFaintLight
    let rule   = dark ? kRuleDark : kRuleLight

    let ctx = makeOpaqueContext(width: width, height: height, fill: bg)
    let w = CGFloat(width)
    let h = CGFloat(height)
    let cx = w * 0.5
    let isPortrait = height > width

    // Scale system cleanly for 4:5 (1080x1350) vs 16:9 (1920x1080)
    let markBox: CGFloat      = isPortrait ? 132 : 124
    let wordmarkSize: CGFloat = isPortrait ? 104 : 98
    let taglineSize: CGFloat  = isPortrait ? 44 : 42
    let subSize: CGFloat      = isPortrait ? 27 : 26
    let stackSize: CGFloat    = isPortrait ? 22 : 21
    let urlSize: CGFloat      = isPortrait ? 26 : 25
    let noteSize: CGFloat     = isPortrait ? 20 : 19

    let wordmark = makeTextRun("Flint", size: wordmarkSize, weight: .semibold, trackingEm: -0.022, color: ink)
    let tagline  = makeTextRun("The keyboard is the app.", size: taglineSize, weight: .medium, trackingEm: -0.015, color: ink)
    let sub      = makeTextRun("Burn the chat, inside the chat.", size: subSize, weight: .regular, trackingEm: -0.008, color: muted)
    let stack    = makeTextRun("An iPhone keyboard and iMessage app · OpenUI Lang · Claude · Monid", size: stackSize, weight: .regular, trackingEm: -0.004, color: faint)
    let repoURL  = makeTextRun("github.com/icantcodefyi/flint", size: urlSize, weight: .medium, trackingEm: -0.006, color: ink)
    let lbNote   = makeTextRun("On the Burn The Chat leaderboard until Dec 21", size: noteSize, weight: .regular, trackingEm: 0.0, color: faint)

    // Hero block (optically centered slightly above midpoint so footer breathes)
    let markVisH = markBox * (46.0 / 64.0)
    let gMarkWord: CGFloat = isPortrait ? 34 : 28
    let gWordTag: CGFloat  = isPortrait ? 28 : 24
    let gTagRule: CGFloat  = isPortrait ? 42 : 34
    let ruleH: CGFloat     = 3.0
    let gRuleSub: CGFloat  = isPortrait ? 38 : 30
    let gSubStack: CGFloat = isPortrait ? 18 : 16

    let heroH = markVisH + gMarkWord + wordmark.tightBounds.height + gWordTag + tagline.tightBounds.height
              + gTagRule + ruleH + gRuleSub + sub.tightBounds.height + gSubStack + stack.tightBounds.height

    let heroCenterY = h * (isPortrait ? 0.56 : 0.565)
    var curY = heroCenterY + heroH * 0.5

    // 1. Mark (Flint orange)
    let markTopInset = markBox * (9.0 / 64.0)
    let markBoxTopY = curY + markTopInset
    let markRect = CGRect(x: cx - markBox * 0.5, y: markBoxTopY - markBox, width: markBox, height: markBox)
    drawMark(in: ctx, rect: markRect, color: kOrange)
    curY -= (markVisH + gMarkWord)

    // 2. "Flint" wordmark
    let wmBaseline = curY - wordmark.tightBounds.maxY
    drawTextCentered(wordmark, in: ctx, centerX: cx, baselineY: wmBaseline)
    curY -= (wordmark.tightBounds.height + gWordTag)

    // 3. "The keyboard is the app."
    let tagBaseline = curY - tagline.tightBounds.maxY
    drawTextCentered(tagline, in: ctx, centerX: cx, baselineY: tagBaseline)
    curY -= (tagline.tightBounds.height + gTagRule)

    // 4. Short 2pt/3px Flint orange strike rule (echoes the strike gesture)
    let strikeW: CGFloat = 56
    fillRoundedRect(in: ctx, rect: CGRect(x: cx - strikeW * 0.5, y: curY - ruleH, width: strikeW, height: ruleH), radius: 1.5, color: kOrange)
    curY -= (ruleH + gRuleSub)

    // 5. "Burn the chat, inside the chat."
    let subBaseline = curY - sub.tightBounds.maxY
    drawTextCentered(sub, in: ctx, centerX: cx, baselineY: subBaseline)
    curY -= (sub.tightBounds.height + gSubStack)

    // 6. Stack line
    let stackBaseline = curY - stack.tightBounds.maxY
    drawTextCentered(stack, in: ctx, centerX: cx, baselineY: stackBaseline)

    // Footer block (clean hairline divider + repo URL + leaderboard date)
    let footerBottom: CGFloat = isPortrait ? 116 : 86
    let dividerY = footerBottom + 92
    let divW: CGFloat = isPortrait ? 220 : 260
    ctx.setFillColor(rule.cgColor)
    ctx.fill(CGRect(x: cx - divW * 0.5, y: dividerY, width: divW, height: 1.0))

    drawTextCentered(repoURL, in: ctx, centerX: cx, baselineY: footerBottom + 38)
    drawTextCentered(lbNote, in: ctx, centerX: cx, baselineY: footerBottom)

    savePNG(ctx: ctx, to: "\(outDir)/\(filename)")
}

// MARK: - 2. Title Cards (1920x1080 dark & light, 1080x1350 dark)

func generateTitleCard(width: Int, height: Int, dark: Bool, filename: String) {
    let bg    = dark ? kStone : kChalk
    let ink   = dark ? kChalk : kStone
    let muted = dark ? kMutedDark : kMutedLight
    let faint = dark ? kFaintDark : kFaintLight

    let ctx = makeOpaqueContext(width: width, height: height, fill: bg)
    let w = CGFloat(width)
    let h = CGFloat(height)
    let cx = w * 0.5
    let isPortrait = height > width

    // Horizontal studio lockup (Mark + "Flint") centered above positioning line + strike underline
    let wmSize: CGFloat = isPortrait ? 132 : 164
    let wordmark = makeTextRun("Flint", size: wmSize, weight: .semibold, trackingEm: -0.022, color: ink)
    let textH = wordmark.tightBounds.height
    let M = round(textH * 1.06)
    let markBox = M / (46.0 / 64.0)
    let markVisW = markBox * (52.0 / 64.0)
    let markLeftInset = markBox * (6.0 / 64.0)
    let markBottomInset = markBox * (9.0 / 64.0)
    let lockGap = round(M * 0.30)
    let lockupW = markVisW + lockGap + wordmark.tightBounds.width

    let tagSize: CGFloat = isPortrait ? 46 : 52
    let tagline = makeTextRun("The keyboard is the app.", size: tagSize, weight: .regular, trackingEm: -0.014, color: muted)

    let rowGap: CGFloat = isPortrait ? 46 : 52
    let strikeGap: CGFloat = 28
    let strikeH: CGFloat = 3.0
    let totalH = M + rowGap + tagline.tightBounds.height + strikeGap + strikeH

    let blockBottom = (h - totalH) * 0.5 + (isPortrait ? 32 : 24)

    // Strike underline centered below tagline (same width as tagline, 3px Flint orange)
    let strikeW = min(tagline.tightBounds.width * 0.42, 220)
    fillRoundedRect(in: ctx, rect: CGRect(x: cx - strikeW * 0.5, y: blockBottom, width: strikeW, height: strikeH), radius: 1.5, color: kOrange)

    // Tagline
    let tagBottom = blockBottom + strikeH + strikeGap
    drawTextCentered(tagline, in: ctx, centerX: cx, baselineY: tagBottom - tagline.tightBounds.minY)

    // Lockup
    let lockLeft = cx - lockupW * 0.5
    let markVisBottom = tagBottom + tagline.tightBounds.height + rowGap
    let markRect = CGRect(x: lockLeft - markLeftInset, y: markVisBottom - markBottomInset, width: markBox, height: markBox)
    drawMark(in: ctx, rect: markRect, color: kOrange)

    let wmBottom = markVisBottom + (M - textH) * 0.5 - 2.0
    drawTextLeft(wordmark, in: ctx, x: lockLeft + markVisW + lockGap, baselineY: wmBottom - wordmark.tightBounds.minY)

    // Quiet bottom-center descriptor
    let meta = makeTextRun("iPhone keyboard  ·  iMessage app  ·  OpenUI Lang", size: isPortrait ? 22 : 23, weight: .regular, trackingEm: 0.0, color: faint)
    drawTextCentered(meta, in: ctx, centerX: cx, baselineY: isPortrait ? 92 : 72)

    savePNG(ctx: ctx, to: "\(outDir)/\(filename)")
}

// MARK: - 3. Lower-Third Style Sheet (2160x1440) + Transparent Overlay Samples

func drawLowerThirdComponent(
    in ctx: CGContext,
    origin: CGPoint,
    title: String,
    subtitle: String,
    darkSurface: Bool
) {
    let pillBg = darkSurface ? RGBA(hex: 0x141311, alpha: 0.92) : RGBA(hex: 0xF6F5F3, alpha: 0.95)
    let titleColor = darkSurface ? kChalk : kStone
    let subColor = darkSurface ? kMutedDark : kMutedLight
    let border = darkSurface ? RGBA(hex: 0xF6F5F3, alpha: 0.12) : RGBA(hex: 0x141311, alpha: 0.10)

    let tRun = makeTextRun(title, size: 36, weight: .semibold, trackingEm: -0.020, color: titleColor)
    let sRun = makeTextRun(subtitle, size: 22, weight: .regular, trackingEm: -0.005, color: subColor)

    let padL: CGFloat = 28
    let padR: CGFloat = 32
    let padV: CGFloat = 22
    let barW: CGFloat = 4
    let barGap: CGFloat = 18
    let textGap: CGFloat = 10

    let contentW = max(tRun.tightBounds.width, sRun.tightBounds.width)
    let contentH = tRun.tightBounds.height + textGap + sRun.tightBounds.height
    let pillW = padL + barW + barGap + contentW + padR
    let pillH = contentH + padV * 2

    let rect = CGRect(x: origin.x, y: origin.y, width: pillW, height: pillH)
    fillRoundedRect(in: ctx, rect: rect, radius: 16, color: pillBg)
    strokeRoundedRect(in: ctx, rect: rect, radius: 16, color: border, width: 1.0)

    // Flint orange 4px (2pt @2x) vertical strike accent bar
    let barRect = CGRect(x: origin.x + padL, y: origin.y + padV, width: barW, height: contentH)
    fillRoundedRect(in: ctx, rect: barRect, radius: 2.0, color: kOrange)

    let textX = origin.x + padL + barW + barGap
    let subBase = origin.y + padV - sRun.tightBounds.minY
    let titleBase = origin.y + padV + sRun.tightBounds.height + textGap - tRun.tightBounds.minY
    drawTextLeft(sRun, in: ctx, x: textX, baselineY: subBase)
    drawTextLeft(tRun, in: ctx, x: textX, baselineY: titleBase)
}

func drawCaptionBarComponent(in ctx: CGContext, centerX: CGFloat, bottomY: CGFloat, fontSize: CGFloat = 34) {
    let font = NSFont.systemFont(ofSize: fontSize, weight: .bold) as CTFont
    let kern = fontSize * -0.012
    let full = NSMutableAttributedString()
    func add(_ str: String, color: RGBA) {
        full.append(NSAttributedString(string: str, attributes: [
            .font: font, .kern: kern, .foregroundColor: color.cgColor
        ]))
    }
    add("My keyboard ", color: kChalk)
    add("doesn't type", color: kOrange)
    add(" any more.", color: kChalk)

    let line = CTLineCreateWithAttributedString(full)
    let tight = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    let padX: CGFloat = 28
    let padY: CGFloat = 18
    let pillW = tight.width + padX * 2
    let pillH = tight.height + padY * 2
    let rect = CGRect(x: centerX - pillW * 0.5, y: bottomY, width: pillW, height: pillH)

    fillRoundedRect(in: ctx, rect: rect, radius: 14, color: RGBA(hex: 0x141311, alpha: 0.92))
    strokeRoundedRect(in: ctx, rect: rect, radius: 14, color: RGBA(hex: 0xF6F5F3, alpha: 0.10), width: 1.0)
    drawAttributedCentered(full, in: ctx, centerX: centerX, baselineY: bottomY + padY - tight.minY)
}

func drawFeaturePillComponent(in ctx: CGContext, origin: CGPoint, text: String, darkSurface: Bool) {
    let pillBg = darkSurface ? RGBA(hex: 0x141311, alpha: 0.92) : RGBA(hex: 0xF6F5F3, alpha: 0.95)
    let ink = darkSurface ? kChalk : kStone
    let border = darkSurface ? RGBA(hex: 0xF6F5F3, alpha: 0.12) : RGBA(hex: 0x141311, alpha: 0.10)

    let run = makeTextRun(text, size: 24, weight: .medium, trackingEm: -0.010, color: ink)
    let markBox: CGFloat = 28
    let padX: CGFloat = 20
    let padY: CGFloat = 14
    let gap: CGFloat = 12

    let pillW = padX + markBox + gap + run.tightBounds.width + padX
    let pillH = max(markBox, run.tightBounds.height) + padY * 2
    let rect = CGRect(x: origin.x, y: origin.y, width: pillW, height: pillH)

    fillRoundedRect(in: ctx, rect: rect, radius: pillH * 0.5, color: pillBg)
    strokeRoundedRect(in: ctx, rect: rect, radius: pillH * 0.5, color: border, width: 1.0)

    let markRect = CGRect(x: origin.x + padX, y: rect.midY - markBox * 0.5, width: markBox, height: markBox)
    drawMark(in: ctx, rect: markRect, color: kOrange)

    let textBase = rect.midY - run.tightBounds.height * 0.5 - run.tightBounds.minY
    drawTextLeft(run, in: ctx, x: origin.x + padX + markBox + gap, baselineY: textBase)
}

func generateLowerThirdStyleSheet() {
    let W = 2160, H = 1440
    let ctx = makeOpaqueContext(width: W, height: H, fill: kChalk)

    // Header
    let mX: CGFloat = 88
    let hdrMark = CGRect(x: mX, y: CGFloat(H) - 122, width: 48, height: 48)
    drawMark(in: ctx, rect: hdrMark, color: kOrange)

    let title = makeTextRun("Flint video kit — lower-third & caption style sheet", size: 42, weight: .semibold, trackingEm: -0.022, color: kStone)
    drawTextLeft(title, in: ctx, x: mX + 64, baselineY: CGFloat(H) - 110)

    let subtitle = makeTextRun("SF Pro Display & SF Pro Text  ·  Sentence case only  ·  Zero gradients  ·  Master 1080×1350 (4:5) & 1920×1080 (16:9)", size: 22, weight: .regular, trackingEm: -0.005, color: kMutedLight)
    drawTextLeft(subtitle, in: ctx, x: mX, baselineY: CGFloat(H) - 156)

    // Top divider
    ctx.setFillColor(kRuleLight.cgColor)
    ctx.fill(CGRect(x: mX, y: CGFloat(H) - 186, width: CGFloat(W) - mX * 2, height: 1.5))

    // Left Column: Typography Scale + Color Tokens (x: 88..980)
    let col1X: CGFloat = mX
    let col2X: CGFloat = 1040
    let col2W: CGFloat = CGFloat(W) - col2X - mX

    // Section 1: Typography Scale
    let sec1 = makeTextRun("1. Typography scale (SF Pro)", size: 24, weight: .semibold, trackingEm: -0.015, color: kStone)
    drawTextLeft(sec1, in: ctx, x: col1X, baselineY: 1185)

    let typeSpecs: [(String, CGFloat, NSFont.Weight, CGFloat, String)] = [
        ("Lower-third headline", 40, .semibold, -0.020, "SF Pro Display Semibold · 40px (16:9) / 36px (4:5) · -0.02em"),
        ("4:5 top caption bar", 34, .bold, -0.012, "SF Pro Display Bold · 36px · -0.012em · #FF5A1F active word"),
        ("Lower-third descriptor", 24, .regular, -0.005, "SF Pro Text Regular · 24px · -0.005em · muted ink"),
        ("Feature pill / source tag", 22, .medium, -0.008, "SF Pro Text Medium · 22px · -0.008em · pill radius 999px"),
    ]

    var ty: CGFloat = 1110
    for (sample, sz, wt, tr, spec) in typeSpecs {
        let sRun = makeTextRun(sample, size: sz, weight: wt, trackingEm: tr, color: kStone)
        drawTextLeft(sRun, in: ctx, x: col1X, baselineY: ty)
        let dRun = makeTextRun(spec, size: 17, weight: .regular, trackingEm: 0, color: kMutedLight)
        drawTextLeft(dRun, in: ctx, x: col1X, baselineY: ty - 30)
        ty -= 118
    }

    // Section 2: Color Tokens
    let sec2 = makeTextRun("2. Color tokens", size: 24, weight: .semibold, trackingEm: -0.015, color: kStone)
    drawTextLeft(sec2, in: ctx, x: col1X, baselineY: 600)

    let swatches: [(String, String, RGBA, Bool)] = [
        ("Flint orange", "#FF5A1F · strike bar & active word", kOrange, false),
        ("Flint stone", "#141311 · 92% caption/card fill", kStone, false),
        ("Flint chalk", "#F6F5F3 · light ink & light card", kChalk, true),
        ("Muted stone", "#6B665F (light) / #A39E96 (dark)", kMutedLight, false),
    ]

    var sy: CGFloat = 524
    for (name, hexDesc, col, needsBorder) in swatches {
        let box = CGRect(x: col1X, y: sy, width: 52, height: 52)
        fillRoundedRect(in: ctx, rect: box, radius: 12, color: col)
        if needsBorder {
            strokeRoundedRect(in: ctx, rect: box, radius: 12, color: kRuleLight, width: 1.5)
        }
        let nRun = makeTextRun(name, size: 21, weight: .semibold, trackingEm: -0.010, color: kStone)
        let hRun = makeTextRun(hexDesc, size: 17, weight: .regular, trackingEm: 0, color: kMutedLight)
        drawTextLeft(nRun, in: ctx, x: col1X + 70, baselineY: sy + 28)
        drawTextLeft(hRun, in: ctx, x: col1X + 70, baselineY: sy + 4)
        sy -= 74
    }

    // Section 3: Motion & Safe Margins
    let sec3 = makeTextRun("3. Placement & motion rules", size: 24, weight: .semibold, trackingEm: -0.015, color: kStone)
    drawTextLeft(sec3, in: ctx, x: col1X, baselineY: 215)
    let rules = [
        "4:5 master (1080×1350): captions pinned top-center at y = 108 px (above cropped chat).",
        "16:9 widescreen (1920×1080): lower-thirds at x = 96 px, bottom = 84 px safe inset.",
        "Entry: 220 ms ease-out (6 px rise + opacity, 2 pt orange bar draws top→bottom). Exit: 160 ms fade.",
        "Restraint: never use ALL CAPS, drop shadows over light UI, glow, or animated bounce.",
    ]
    var ry: CGFloat = 176
    for r in rules {
        let rRun = makeTextRun(r, size: 17, weight: .regular, trackingEm: 0, color: kMutedLight)
        drawTextLeft(rRun, in: ctx, x: col1X, baselineY: ry)
        ry -= 30
    }

    // Right Column: Live Component Specimens (over dark & light video frames)
    let sec4 = makeTextRun("4. Component specimens (1:1 proportions)", size: 24, weight: .semibold, trackingEm: -0.015, color: kStone)
    drawTextLeft(sec4, in: ctx, x: col2X, baselineY: 1185)

    // Panel A: Over Light App Footage (WhatsApp light mode)
    let panelA = CGRect(x: col2X, y: 785, width: col2W, height: 370)
    fillRoundedRect(in: ctx, rect: panelA, radius: 20, color: RGBA(hex: 0xECE9E3))
    strokeRoundedRect(in: ctx, rect: panelA, radius: 20, color: kRuleLight, width: 1.5)
    let lblA = makeTextRun("Over light footage (WhatsApp / iMessage light)", size: 17, weight: .medium, trackingEm: 0, color: kMutedLight)
    drawTextLeft(lblA, in: ctx, x: panelA.minX + 28, baselineY: panelA.maxY - 36)

    // Top caption bar specimen inside Panel A
    drawCaptionBarComponent(in: ctx, centerX: panelA.midX, bottomY: panelA.maxY - 146, fontSize: 30)
    // Dark lower-third over light footage
    drawLowerThirdComponent(
        in: ctx,
        origin: CGPoint(x: panelA.minX + 36, y: panelA.minY + 42),
        title: "Dinner Saturday",
        subtitle: "Real places via Monid · WhatsApp",
        darkSurface: true
    )

    // Panel B: Over Dark App Footage (Slack dark mode / real camera)
    let panelB = CGRect(x: col2X, y: 380, width: col2W, height: 370)
    fillRoundedRect(in: ctx, rect: panelB, radius: 20, color: RGBA(hex: 0x22201D))
    let lblB = makeTextRun("Over dark footage (Slack dark / camera shot)", size: 17, weight: .medium, trackingEm: 0, color: kMutedDark)
    drawTextLeft(lblB, in: ctx, x: panelB.minX + 28, baselineY: panelB.maxY - 36)

    // Light lower-third over dark footage
    drawLowerThirdComponent(
        in: ctx,
        origin: CGPoint(x: panelB.minX + 36, y: panelB.minY + 150),
        title: "Rain check",
        subtitle: "Live forecast via Monid · Slack dark mode",
        darkSurface: false
    )
    // Feature pills (light & dark)
    drawFeaturePillComponent(in: ctx, origin: CGPoint(x: panelB.minX + 36, y: panelB.minY + 44), text: "Every tap rewrites the message", darkSurface: false)
    drawFeaturePillComponent(in: ctx, origin: CGPoint(x: panelB.minX + 495, y: panelB.minY + 44), text: "Reads only on tap", darkSurface: true)

    // Panel C: Safe-Zone Diagram (4:5 vs 16:9 mini blueprints)
    let panelC = CGRect(x: col2X, y: 86, width: col2W, height: 260)
    fillRoundedRect(in: ctx, rect: panelC, radius: 20, color: kCardLight)
    strokeRoundedRect(in: ctx, rect: panelC, radius: 20, color: kRuleLight, width: 1.5)
    let lblC = makeTextRun("Frame placement blueprints", size: 17, weight: .semibold, trackingEm: -0.005, color: kStone)
    drawTextLeft(lblC, in: ctx, x: panelC.minX + 28, baselineY: panelC.maxY - 36)

    // 4:5 mini frame
    let f45 = CGRect(x: panelC.minX + 44, y: panelC.minY + 32, width: 140, height: 175)
    fillRoundedRect(in: ctx, rect: f45, radius: 10, color: kChalk)
    strokeRoundedRect(in: ctx, rect: f45, radius: 10, color: kStone, width: 1.5)
    // Keyboard zone (bottom 60%)
    fillRoundedRect(in: ctx, rect: CGRect(x: f45.minX + 6, y: f45.minY + 6, width: f45.width - 12, height: 96), radius: 6, color: RGBA(hex: 0xDFDCD6))
    // Top caption pill
    fillRoundedRect(in: ctx, rect: CGRect(x: f45.minX + 18, y: f45.maxY - 34, width: f45.width - 36, height: 18), radius: 5, color: kStone)
    fillRoundedRect(in: ctx, rect: CGRect(x: f45.midX - 18, y: f45.maxY - 29, width: 36, height: 8), radius: 2, color: kOrange)
    let l45a = makeTextRun("1080×1350 (4:5 Master)", size: 18, weight: .semibold, trackingEm: -0.01, color: kStone)
    let l45b = makeTextRun("Caption pinned top (y = 108 px)", size: 16, weight: .regular, trackingEm: 0, color: kMutedLight)
    let l45c = makeTextRun("Keyboard unobstructed below", size: 16, weight: .regular, trackingEm: 0, color: kMutedLight)
    drawTextLeft(l45a, in: ctx, x: f45.maxX + 24, baselineY: f45.maxY - 46)
    drawTextLeft(l45b, in: ctx, x: f45.maxX + 24, baselineY: f45.maxY - 76)
    drawTextLeft(l45c, in: ctx, x: f45.maxX + 24, baselineY: f45.maxY - 102)

    // 16:9 mini frame
    let f169 = CGRect(x: panelC.minX + 520, y: panelC.minY + 46, width: 224, height: 126)
    fillRoundedRect(in: ctx, rect: f169, radius: 10, color: kStone)
    fillRoundedRect(in: ctx, rect: CGRect(x: f169.minX + 16, y: f169.minY + 14, width: 112, height: 32), radius: 5, color: kChalk)
    fillRoundedRect(in: ctx, rect: CGRect(x: f169.minX + 22, y: f169.minY + 20, width: 3, height: 20), radius: 1, color: kOrange)
    let l169a = makeTextRun("1920×1080 (16:9)", size: 18, weight: .semibold, trackingEm: -0.01, color: kStone)
    let l169b = makeTextRun("Bottom-left safe (96 / 84 px)", size: 16, weight: .regular, trackingEm: 0, color: kMutedLight)
    drawTextLeft(l169a, in: ctx, x: f169.maxX + 24, baselineY: f169.maxY - 38)
    drawTextLeft(l169b, in: ctx, x: f169.maxX + 24, baselineY: f169.maxY - 68)

    savePNG(ctx: ctx, to: "\(outDir)/lower-third-style-sheet.png")

    // Also export ready-to-composite transparent overlays
    let ltCtx = makeTransparentContext(width: 1920, height: 1080)
    drawLowerThirdComponent(
        in: ltCtx,
        origin: CGPoint(x: 96, y: 84),
        title: "Dinner Saturday",
        subtitle: "Real places via Monid · WhatsApp",
        darkSurface: true
    )
    savePNG(ctx: ltCtx, to: "\(outDir)/lower-third-sample-1920x1080.png")

    let capCtx = makeTransparentContext(width: 1080, height: 1350)
    // y=108px from top -> bottomY = 1350 - 108 - pillH (~76) = 1166
    drawCaptionBarComponent(in: capCtx, centerX: 540, bottomY: 1166, fontSize: 36)
    savePNG(ctx: capCtx, to: "\(outDir)/caption-bar-sample-1080x1350.png")
}

// Execute all
generateEndCard(width: 1080, height: 1350, dark: false, filename: "end-card-1080x1350.png")
generateEndCard(width: 1080, height: 1350, dark: true,  filename: "end-card-1080x1350-dark.png")
generateEndCard(width: 1920, height: 1080, dark: false, filename: "end-card-1920x1080.png")
generateEndCard(width: 1920, height: 1080, dark: true,  filename: "end-card-1920x1080-dark.png")

generateTitleCard(width: 1920, height: 1080, dark: true,  filename: "title-card-1920x1080.png")
generateTitleCard(width: 1920, height: 1080, dark: false, filename: "title-card-1920x1080-light.png")
generateTitleCard(width: 1080, height: 1350, dark: true,  filename: "title-card-1080x1350.png")

generateLowerThirdStyleSheet()

print("Generated Flint video kit stills & style sheet in \(outDir)")
