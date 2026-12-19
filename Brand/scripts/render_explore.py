#!/usr/bin/env python3
"""Render all Brand/explore/*.svg marks at 1024, 180, 60, 29, 16 px in light and dark,
plus comparison contact sheets for visual review."""

import os
import glob
import subprocess
import tempfile
from PIL import Image, ImageDraw, ImageFont

ROOT = "/Users/aniruddhdubge/Desktop/flint/Brand"
EXPLORE_DIR = os.path.join(ROOT, "explore")
RENDERS_DIR = os.path.join(EXPLORE_DIR, "renders")
os.makedirs(RENDERS_DIR, exist_ok=True)

SIZES = [1024, 180, 60, 29, 16]
LIGHT_BG = "#F6F5F3"
DARK_BG = "#141311"
ACCENT = "#FF5A1F"

def hex_to_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i+2], 16) for i in (0, 2, 4))

def render_svg_to_pil(svg_text, size, fg_hex, bg_hex):
    colored_svg = svg_text.replace("#141311", fg_hex)
    with tempfile.NamedTemporaryFile(suffix=".svg", mode="w", delete=False) as tf:
        tf.write(colored_svg)
        svg_path = tf.name
    png_path = svg_path + ".png"
    try:
        subprocess.run(
            ["rsvg-convert", "-w", str(size), "-h", str(size), "-o", png_path, svg_path],
            check=True,
        )
        fg_img = Image.open(png_path).convert("RGBA")
        bg_img = Image.new("RGBA", (size, size), hex_to_rgb(bg_hex) + (255,))
        bg_img.alpha_composite(fg_img)
        return bg_img.convert("RGB")
    finally:
        for p in (svg_path, png_path):
            if os.path.exists(p):
                os.unlink(p)

def main():
    svg_paths = sorted(glob.glob(os.path.join(EXPLORE_DIR, "*.svg")))
    print(f"Found {len(svg_paths)} exploration SVGs")

    # Render individual PNGs for all sizes in light and dark
    for sp in svg_paths:
        name = os.path.splitext(os.path.basename(sp))[0]
        with open(sp) as f:
            svg_text = f.read()
        for size in SIZES:
            light_img = render_svg_to_pil(svg_text, size, DARK_BG, LIGHT_BG)
            light_img.save(os.path.join(RENDERS_DIR, f"{name}-light-{size}.png"))
            dark_img = render_svg_to_pil(svg_text, size, LIGHT_BG, DARK_BG)
            dark_img.save(os.path.join(RENDERS_DIR, f"{name}-dark-{size}.png"))

    # Build contact sheets (light & dark, monochrome + flint orange accent)
    try:
        font = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", 18)
        small_font = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", 13)
    except Exception:
        font = ImageFont.load_default()
        small_font = font

    for mode, bg_hex, fg_hex in [
        ("light", LIGHT_BG, DARK_BG),
        ("dark", DARK_BG, LIGHT_BG),
    ]:
        row_h = 220
        header_h = 54
        sheet_w = 1320
        sheet_h = header_h + len(svg_paths) * row_h + 24
        sheet = Image.new("RGB", (sheet_w, sheet_h), hex_to_rgb(bg_hex))
        draw = ImageDraw.Draw(sheet)
        fg_rgb = hex_to_rgb(fg_hex)
        muted_rgb = (128, 124, 118)

        draw.text((28, 18), f"Flint Mark Exploration — {mode.title()}  (1024 preview | Orange | 180 | 60 | 29 | 16 | 16px @4x)", fill=fg_rgb, font=font)

        for idx, sp in enumerate(svg_paths):
            name = os.path.splitext(os.path.basename(sp))[0]
            with open(sp) as f:
                svg_text = f.read()
            y0 = header_h + idx * row_h

            # Label
            draw.text((28, y0 + 10), name, fill=fg_rgb, font=font)

            # 1024 rendered down to 160 for crisp high-res preview
            img1024 = render_svg_to_pil(svg_text, 1024, fg_hex, bg_hex)
            prev1024 = img1024.resize((160, 160), Image.Resampling.LANCZOS)
            sheet.paste(prev1024, (28, y0 + 40))

            # Flint orange preview (160px) on same ground
            img_orange = render_svg_to_pil(svg_text, 512, ACCENT, bg_hex).resize((160, 160), Image.Resampling.LANCZOS)
            sheet.paste(img_orange, (216, y0 + 40))

            # Orange on dark app-icon tile (or white on orange tile)
            tile_bg = ACCENT if mode == "light" else DARK_BG
            tile_fg = LIGHT_BG if mode == "light" else ACCENT
            # Wait: let's show orange tile with off-white mark on light sheet, and near-black tile with orange mark on dark sheet
            img_tile = render_svg_to_pil(svg_text, 512, tile_fg, tile_bg).resize((160, 160), Image.Resampling.LANCZOS)
            sheet.paste(img_tile, (404, y0 + 40))

            # True 180px
            img180 = render_svg_to_pil(svg_text, 180, fg_hex, bg_hex)
            sheet.paste(img180, (600, y0 + 28))

            # True 60px
            img60 = render_svg_to_pil(svg_text, 60, fg_hex, bg_hex)
            sheet.paste(img60, (820, y0 + 88))
            draw.text((820, y0 + 158), "60", fill=muted_rgb, font=small_font)

            # True 29px (ink + orange)
            img29 = render_svg_to_pil(svg_text, 29, fg_hex, bg_hex)
            img29_o = render_svg_to_pil(svg_text, 29, ACCENT, bg_hex)
            sheet.paste(img29, (930, y0 + 104))
            sheet.paste(img29_o, (974, y0 + 104))
            draw.text((930, y0 + 144), "29", fill=muted_rgb, font=small_font)

            # True 16px (ink + orange)
            img16 = render_svg_to_pil(svg_text, 16, fg_hex, bg_hex)
            img16_o = render_svg_to_pil(svg_text, 16, ACCENT, bg_hex)
            sheet.paste(img16, (1055, y0 + 110))
            sheet.paste(img16_o, (1085, y0 + 110))
            draw.text((1055, y0 + 138), "16", fill=muted_rgb, font=small_font)

            # 16px magnified 4x with NEAREST neighbor to inspect exact raster pixel crispness!
            img16_zoom = img16.resize((64, 64), Image.Resampling.NEAREST)
            img16_o_zoom = img16_o.resize((64, 64), Image.Resampling.NEAREST)
            sheet.paste(img16_zoom, (1145, y0 + 86))
            sheet.paste(img16_o_zoom, (1222, y0 + 86))
            draw.text((1145, y0 + 158), "16px @4x", fill=muted_rgb, font=small_font)

        out_path = os.path.join(EXPLORE_DIR, f"contact-sheet-{mode}.png")
        sheet.save(out_path)
        print(f"Saved {out_path}")

if __name__ == "__main__":
    main()
