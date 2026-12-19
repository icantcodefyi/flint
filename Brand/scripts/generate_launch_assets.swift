#!/usr/bin/env swift
// Generates Flint's iOS UILaunchScreen vector assets:
// - Brand/export/launch/LaunchMark.pdf (96x96pt pure vector PDF, sRGB #FF5A1F)
// - Brand/export/launch/LaunchMark.svg (96x96pt pure vector SVG, viewBox 0 0 64 64)
// - Brand/export/launch/LaunchMark.imageset/ (ready-to-drop Xcode asset catalog imageset)
// - Brand/export/launch/LaunchBackground.colorset/ (light #F6F5F3 / dark #141311)
// - Brand/export/launch/launch-preview.png (side-by-side iPhone 16 light & dark proof)

import AppKit
import CoreGraphics
import CoreText
import Foundation

struct RGB {
    let r: CGFloat, g: CGFloat, b: CGFloat
    let hex: String
    var cgColor: CGColor {
        CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [r, g, b, 1.0])!
    }
}

let kFlintOrange = RGB(r: 1.0, g: 0x5A / 255.0, b: 0x1F / 255.0, hex: "#FF5A1F")
let kWarmBlack   = RGB(r: 0x14 / 255.0, g: 0x13 / 255.0, b: 0x11 / 255.0, hex: "#141311")
let kOffWhite    = RGB(r: 0xF6 / 255.0, g: 0xF5 / 255.0, b: 0xF3 / 255.0, hex: "#F6F5F3")

let kMarkShards: [[(CGFloat, CGFloat)]] = [
    [(17, 46), (6, 21), (19, 21), (21, 44)],
    [(25, 44), (34, 9), (50, 9), (30, 46)],
    [(32, 50), (51, 35), (58, 46), (34, 55)],
]

func drawMark(in ctx: CGContext, rect: CGRect, color: RGB) {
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

func writeString(_ text: String, to path: String) {
    let url = URL(fileURLWithPath: path)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! text.write(to: url, atomically: true, encoding: .utf8)
}

func writeVectorPDF(sizePt: CGFloat, to path: String) {
    let url = URL(fileURLWithPath: path)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    var mediaBox = CGRect(x: 0, y: 0, width: sizePt, height: sizePt)
    guard let pdfCtx = CGContext(url as CFURL, mediaBox: &mediaBox, nil) else {
        fatalError("Failed to create PDF context at \(path)")
    }
    pdfCtx.beginPDFPage(nil)
    drawMark(in: pdfCtx, rect: mediaBox, color: kFlintOrange)
    pdfCtx.endPDFPage()
    pdfCtx.closePDF()
}

func drawText(_ string: String, size: CGFloat, weight: NSFont.Weight, color: RGB, in ctx: CGContext, x: CGFloat, y: CGFloat) {
    let font = NSFont.systemFont(ofSize: size, weight: weight) as CTFont
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color.cgColor,
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attrs))
    ctx.saveGState()
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(x: x, y: y)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

func renderPreview(to path: String) {
    let W = 1280, H = 1040
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
        space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    // Neutral studio backdrop so both light and dark phone frames read distinctly
    ctx.setFillColor(CGColor(colorSpace: cs, components: [0.90, 0.895, 0.885, 1.0])!)
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

    drawText("Flint UILaunchScreen — vector mark (96×96 pt) on LaunchBackground", size: 28, weight: .semibold, color: kWarmBlack, in: ctx, x: 72, y: CGFloat(H) - 72)

    // Two iPhone 16 aspect mockups (393x852 scaled to 393x852 -> 0.96x = 377x818)
    let phoneW: CGFloat = 377
    let phoneH: CGFloat = 818
    let cornerR: CGFloat = 54
    let gap: CGFloat = 120
    let startX = (CGFloat(W) - (phoneW * 2 + gap)) * 0.5
    let phoneY: CGFloat = 86

    let modes: [(String, RGB, CGFloat)] = [
        ("Light (#F6F5F3)", kOffWhite, startX),
        ("Dark (#141311)", kWarmBlack, startX + phoneW + gap),
    ]

    for (label, bg, px) in modes {
        let rect = CGRect(x: px, y: phoneY, width: phoneW, height: phoneH)
        let rpath = CGPath(roundedRect: rect, cornerWidth: cornerR, cornerHeight: cornerR, transform: nil)

        // Subtle bezel shadow
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: CGColor(colorSpace: cs, components: [0, 0, 0, 0.16])!)
        ctx.addPath(rpath)
        ctx.setFillColor(bg.cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        // Hairline frame stroke
        ctx.saveGState()
        ctx.addPath(rpath)
        ctx.setStrokeColor(CGColor(colorSpace: cs, components: [0.08, 0.075, 0.067, 0.14])!)
        ctx.setLineWidth(1.5)
        ctx.strokePath()
        ctx.restoreGState()

        // Centered 96pt LaunchMark scaled at same 0.96 ratio -> 92.16px
        let markSize: CGFloat = 96.0 * (phoneW / 393.0)
        let markRect = CGRect(
            x: rect.midX - markSize * 0.5,
            y: rect.midY - markSize * 0.5,
            width: markSize,
            height: markSize
        )
        drawMark(in: ctx, rect: markRect, color: kFlintOrange)

        drawText(label, size: 18, weight: .medium, color: kWarmBlack, in: ctx, x: px, y: phoneY - 36)
    }

    let url = URL(fileURLWithPath: path)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
}

let launchDir = "/Users/aniruddhdubge/Desktop/flint/Brand/export/launch"
let imagesetDir = "\(launchDir)/LaunchMark.imageset"
let colorsetDir = "\(launchDir)/LaunchBackground.colorset"

// 1. Standalone 96x96pt PDF & SVG
writeVectorPDF(sizePt: 96.0, to: "\(launchDir)/LaunchMark.pdf")

let svg = """
<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 64 64" fill="none">
  <path fill="#FF5A1F" d="M 17 46 L 6 21 L 19 21 L 21 44 Z"/>
  <path fill="#FF5A1F" d="M 25 44 L 34 9 L 50 9 L 30 46 Z"/>
  <path fill="#FF5A1F" d="M 32 50 L 51 35 L 58 46 L 34 55 Z"/>
</svg>
"""
writeString(svg, to: "\(launchDir)/LaunchMark.svg")

// 2. Ready-to-drop Xcode LaunchMark.imageset (single-scale PDF vector)
writeVectorPDF(sizePt: 96.0, to: "\(imagesetDir)/LaunchMark.pdf")
let imagesetJSON = """
{
  "images" : [
    {
      "filename" : "LaunchMark.pdf",
      "idiom" : "universal"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  },
  "properties" : {
    "preserves-vector-representation" : true
  }
}
"""
writeString(imagesetJSON, to: "\(imagesetDir)/Contents.json")

// 3. Ready-to-drop Xcode LaunchBackground.colorset (Light #F6F5F3, Dark #141311)
let colorsetJSON = """
{
  "colors" : [
    {
      "color" : {
        "color-space" : "srgb",
        "components" : {
          "alpha" : "1.000",
          "blue" : "0.953",
          "green" : "0.961",
          "red" : "0.965"
        }
      },
      "idiom" : "universal"
    },
    {
      "appearances" : [
        {
          "appearance" : "luminosity",
          "value" : "dark"
        }
      ],
      "color" : {
        "color-space" : "srgb",
        "components" : {
          "alpha" : "1.000",
          "blue" : "0.067",
          "green" : "0.075",
          "red" : "0.078"
        }
      },
      "idiom" : "universal"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
"""
writeString(colorsetJSON, to: "\(colorsetDir)/Contents.json")

// 4. Visual proof
renderPreview(to: "\(launchDir)/launch-preview.png")

print("Generated launch screen vector assets in \(launchDir)")
