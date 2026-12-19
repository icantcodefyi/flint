#!/usr/bin/env python3
"""Refinement bake-off for Flint mark candidates, with optical centroid calculation
and iOS squircle icon preview at 1024, 180, 60, 29, 16 px."""

import math
import os
import subprocess
import tempfile
from PIL import Image, ImageDraw, ImageFont

OUT_DIR = "/Users/aniruddhdubge/Desktop/flint/Brand/explore/refine"
os.makedirs(OUT_DIR, exist_ok=True)

LIGHT_BG = "#F6F5F3"
DARK_BG = "#141311"
ACCENT = "#FF5A1F"

def hex_to_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i+2], 16) for i in (0, 2, 4))

def poly_area_centroid(pts):
    """Return (signed_area, cx, cy) for polygon."""
    a = 0.0
    cx = 0.0
    cy = 0.0
    n = len(pts)
    for i in range(n):
        x0, y0 = pts[i]
        x1, y1 = pts[(i + 1) % n]
        cross = x0 * y1 - x1 * y0
        a += cross
        cx += (x0 + x1) * cross
        cy += (y0 + y1) * cross
    a *= 0.5
    if abs(a) < 1e-9:
        return 0.0, 0.0, 0.0
    return abs(a), cx / (6.0 * a), cy / (6.0 * a)

def combined_centroid(polys):
    tot_a = 0.0
    sx = 0.0
    sy = 0.0
    for p in polys:
        a, cx, cy = poly_area_centroid(p)
        tot_a += a
        sx += a * cx
        sy += a * cy
    return sx / tot_a, sy / tot_a

def make_radial_shard(origin, angle_deg, r_inner, r_outer, half_w_inner, half_w_outer, tip_skew=0.0):
    """Construct a crisp 4-point faceted flint shard radiating from origin.
    angle_deg: 0 = right, 90 = up (screen y goes down, so we invert sin)."""
    rad = math.radians(angle_deg)
    ux, uy = math.cos(rad), -math.sin(rad)
    # perpendicular (left of ray)
    px, py = -uy, ux
    ox, oy = origin

    # Inner base left & right
    p1 = (ox + ux * r_inner + px * half_w_inner, oy + uy * r_inner + py * half_w_inner)
    p4 = (ox + ux * r_inner - px * half_w_inner, oy + uy * r_inner - py * half_w_inner)
    # Outer beveled tip left & right (skew tilts the flint chisel edge)
    p2 = (ox + ux * (r_outer + tip_skew) + px * half_w_outer, oy + uy * (r_outer + tip_skew) + py * half_w_outer)
    p3 = (ox + ux * (r_outer - tip_skew) - px * half_w_outer, oy + uy * (r_outer - tip_skew) - py * half_w_outer)
    return [p1, p2, p3, p4]

def make_pointed_shard(origin, angle_deg, r_inner, r_mid, r_tip, half_w_inner, half_w_mid):
    """5-point faceted crystal/spark shard tapering at base and coming to a sharp point at tip."""
    rad = math.radians(angle_deg)
    ux, uy = math.cos(rad), -math.sin(rad)
    px, py = -uy, ux
    ox, oy = origin
    p1 = (ox + ux * r_inner + px * half_w_inner, oy + uy * r_inner + py * half_w_inner)
    p2 = (ox + ux * r_mid + px * half_w_mid, oy + uy * r_mid + py * half_w_mid)
    p3 = (ox + ux * r_tip, oy + uy * r_tip)
    p4 = (ox + ux * r_mid - px * half_w_mid, oy + uy * r_mid - py * half_w_mid)
    p5 = (ox + ux * r_inner - px * half_w_inner, oy + uy * r_inner - py * half_w_inner)
    return [p1, p2, p3, p4, p5]

def snap_and_center(polys, target_cx=32.0, target_cy=32.0, snap=0.5):
    cx, cy = combined_centroid(polys)
    dx, dy = target_cx - cx, target_cy - cy
    out = []
    for p in polys:
        out.append([(round((x + dx) / snap) * snap, round((y + dy) / snap) * snap) for x, y in p])
    return out

def polys_to_svg(polys, fg="#141311"):
    paths = []
    for p in polys:
        d = "M " + " L ".join(f"{x:g} {y:g}" for x, y in p) + " Z"
        paths.append(f'  <path fill="{fg}" d="{d}"/>')
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" fill="none">\n' + "\n".join(paths) + "\n</svg>\n"

# Candidate A: Chiseled Triad (3 clean radial flint chisels radiating from one unseen strike point)
oA = (20.0, 48.0)
cand_A = snap_and_center([
    make_radial_shard(oA, 110, 8.5, 31.5, 2.2, 6.2, tip_skew=-2.0),   # upper-left chip
    make_radial_shard(oA, 66,  8.5, 44.5, 2.8, 7.6, tip_skew=3.2),    # primary ascending spark
    make_radial_shard(oA, 22,  8.5, 34.0, 2.4, 6.4, tip_skew=2.0),    # right kinetic spark
], target_cx=32.0, target_cy=32.5, snap=0.5)

# Candidate B: Sharp Kite Triad (3 crisp tapered pointed flint sparks erupting from strike point)
oB = (19.0, 47.0)
cand_B = snap_and_center([
    make_pointed_shard(oB, 112, 7.5, 22.0, 33.0, 1.8, 5.6),
    make_pointed_shard(oB, 66,  7.5, 30.0, 46.5, 2.2, 7.2),
    make_pointed_shard(oB, 20,  7.5, 24.0, 36.5, 1.8, 5.8),
], target_cx=32.0, target_cy=32.5, snap=0.5)

# Candidate C: Struck Flint + Twin Sparks (grounded triangular flint base + 2 sharp leaping sparks)
cand_C = snap_and_center([
    # Grounded knapped flint wedge (lower-left)
    [(10, 48), (18, 28), (34, 44), (24, 54), (10, 54)],
    # Primary tall struck spark (up-right)
    [(27, 29), (42, 6), (52, 16), (34, 34)],
    # Secondary forward spark (right)
    [(39, 39), (56, 30), (54, 44), (40, 46)],
], target_cx=32.0, target_cy=32.0, snap=0.5)

# Candidate D: Bold Sheared Prism (180° point-symmetric cleaved flint crystal — thicker mass for 16px)
cand_D = [
    [(18, 30), (42, 6), (54, 22), (18, 30)],
    [(46, 34), (22, 58), (10, 42), (46, 34)],
]

# Candidate E: Bold Sheared Rhombus (faceted 4-sided twin shards, fuller architectural body, 180° symmetric)
cand_E = [
    [(14, 31), (34, 6), (52, 14), (46, 25)],
    [(50, 33), (30, 58), (12, 50), (18, 39)],
]

candidates = [
    ("ref-a-chisel-triad", cand_A),
    ("ref-b-kite-triad", cand_B),
    ("ref-c-flint-sparks", cand_C),
    ("ref-d-sheared-prism", cand_D),
    ("ref-e-sheared-rhombus", cand_E),
]

def render_svg(svg_text, size, fg_hex, bg_hex):
    s = svg_text.replace("#141311", fg_hex)
    with tempfile.NamedTemporaryFile(suffix=".svg", mode="w", delete=False) as tf:
        tf.write(s)
        sp = tf.name
    pp = sp + ".png"
    try:
        subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), "-o", pp, sp], check=True)
        fg = Image.open(pp).convert("RGBA")
        bg = Image.new("RGBA", (size, size), hex_to_rgb(bg_hex) + (255,))
        bg.alpha_composite(fg)
        return bg.convert("RGB")
    finally:
        for p in (sp, pp):
            if os.path.exists(p):
                os.unlink(p)

def render_squircle_icon(svg_text, size, bg_hex, fg_hex, mark_scale=0.66):
    """Render an iOS app icon tile with squircle preview mask on neutral canvas."""
    tile = Image.new("RGBA", (size, size), hex_to_rgb(bg_hex) + (255,))
    msize = int(round(size * mark_scale))
    s = svg_text.replace("#141311", fg_hex)
    with tempfile.NamedTemporaryFile(suffix=".svg", mode="w", delete=False) as tf:
        tf.write(s)
        sp = tf.name
    pp = sp + ".png"
    try:
        subprocess.run(["rsvg-convert", "-w", str(msize), "-h", str(msize), "-o", pp, sp], check=True)
        fg = Image.open(pp).convert("RGBA")
        off = (size - msize) // 2
        tile.alpha_composite(fg, (off, off))
    finally:
        for p in (sp, pp):
            if os.path.exists(p):
                os.unlink(p)
    # Apply rounded rect mask (iOS icon radius ~ 22.37% of size)
    mask = Image.new("L", (size, size), 0)
    md = ImageDraw.Draw(mask)
    r = int(round(size * 0.224))
    md.rounded_rectangle([0, 0, size - 1, size - 1], radius=r, fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(tile, (0, 0), mask)
    return out

font = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", 17)
small = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", 13)

for mode, bg_hex, fg_hex in [("light", LIGHT_BG, DARK_BG), ("dark", DARK_BG, LIGHT_BG)]:
    row_h = 210
    sheet = Image.new("RGB", (1340, 56 + len(candidates) * row_h + 20), hex_to_rgb(bg_hex))
    draw = ImageDraw.Draw(sheet)
    fg_rgb = hex_to_rgb(fg_hex)
    draw.text((28, 18), f"Flint Mark Refinement Bake-Off — {mode.title()} (Ink | Orange | Icon Light | Icon Dark | 60 | 29 | 16 | 16px@4x)", fill=fg_rgb, font=font)

    for idx, (name, polys) in enumerate(candidates):
        svg_text = polys_to_svg(polys)
        with open(os.path.join(OUT_DIR, f"{name}.svg"), "w") as f:
            f.write(svg_text)
        y0 = 56 + idx * row_h
        draw.text((28, y0 + 8), name, fill=fg_rgb, font=font)

        # Ink mark 150px
        sheet.paste(render_svg(svg_text, 512, fg_hex, bg_hex).resize((150, 150), Image.Resampling.LANCZOS), (28, y0 + 38))
        # Orange mark 150px
        sheet.paste(render_svg(svg_text, 512, ACCENT, bg_hex).resize((150, 150), Image.Resampling.LANCZOS), (200, y0 + 38))
        # iOS Icon Light (Flint orange tile, off-white mark)
        ic_light = render_squircle_icon(svg_text, 300, ACCENT, LIGHT_BG, 0.64).resize((150, 150), Image.Resampling.LANCZOS)
        sheet.paste(ic_light, (376, y0 + 38), ic_light)
        # iOS Icon Dark (Warm obsidian tile, Flint orange mark)
        ic_dark = render_squircle_icon(svg_text, 300, "#1C1A18" if mode == "dark" else DARK_BG, ACCENT, 0.64).resize((150, 150), Image.Resampling.LANCZOS)
        sheet.paste(ic_dark, (552, y0 + 38), ic_dark)

        # 60px
        sheet.paste(render_svg(svg_text, 60, fg_hex, bg_hex), (740, y0 + 84))
        sheet.paste(render_svg(svg_text, 60, ACCENT, bg_hex), (814, y0 + 84))
        draw.text((740, y0 + 154), "60", fill=(128, 124, 118), font=small)

        # 29px
        sheet.paste(render_svg(svg_text, 29, fg_hex, bg_hex), (910, y0 + 100))
        sheet.paste(render_svg(svg_text, 29, ACCENT, bg_hex), (952, y0 + 100))
        draw.text((910, y0 + 138), "29", fill=(128, 124, 118), font=small)

        # 16px
        i16 = render_svg(svg_text, 16, fg_hex, bg_hex)
        i16o = render_svg(svg_text, 16, ACCENT, bg_hex)
        sheet.paste(i16, (1030, y0 + 106))
        sheet.paste(i16o, (1058, y0 + 106))
        draw.text((1030, y0 + 132), "16", fill=(128, 124, 118), font=small)

        # 16px @4x
        sheet.paste(i16.resize((64, 64), Image.Resampling.NEAREST), (1120, y0 + 82))
        sheet.paste(i16o.resize((64, 64), Image.Resampling.NEAREST), (1200, y0 + 82))
        draw.text((1120, y0 + 154), "16px @4x", fill=(128, 124, 118), font=small)

    out_p = os.path.join(OUT_DIR, f"refine-{mode}.png")
    sheet.save(out_p)
    print("Saved", out_p)
