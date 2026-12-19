#!/usr/bin/env python3
"""Final precision grid tuning for the chosen Flint mark (Chisel Triad).
Tests 3 exact-integer 64x64 grid tunings side by side with construction grid overlay."""

import math
import os
import subprocess
import tempfile
from PIL import Image, ImageDraw, ImageFont

OUT_DIR = "/Users/aniruddhdubge/Desktop/flint/Brand/explore/final-tune"
os.makedirs(OUT_DIR, exist_ok=True)

LIGHT_BG = "#F6F5F3"
DARK_BG = "#141311"
ACCENT = "#FF5A1F"

def hex_to_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i+2], 16) for i in (0, 2, 4))

def poly_area_centroid(pts):
    a = cx = cy = 0.0
    n = len(pts)
    for i in range(n):
        x0, y0 = pts[i]
        x1, y1 = pts[(i + 1) % n]
        c = x0 * y1 - x1 * y0
        a += c
        cx += (x0 + x1) * c
        cy += (y0 + y1) * c
    a *= 0.5
    return abs(a), cx / (6 * a), cy / (6 * a)

def bbox_and_centroid(polys):
    xs = [x for p in polys for x, _ in p]
    ys = [y for p in polys for _, y in p]
    ta = sx = sy = 0.0
    for p in polys:
        a, cx, cy = poly_area_centroid(p)
        ta += a; sx += a * cx; sy += a * cy
    return (min(xs), min(ys), max(xs), max(ys)), (sx / ta, sy / ta)

def make_grid_triad(origin, r_in, a1, r1, w1_in, w1_out, a2, r2, w2_in, w2_out, a3, r3, w3_in, w3_out, horiz_top1=True, horiz_top2=True):
    """Build 3 crisp shards radiating from origin, with optional exact horizontal chisel cuts on shards 1 & 2."""
    ox, oy = origin
    def shard(ang, ri, ro, wi, wo, horiz_y=None, slant_k=None):
        rad = math.radians(ang)
        ux, uy = math.cos(rad), -math.sin(rad)
        px, py = -uy, ux
        # Inner base points
        bL = (ox + ux * ri + px * wi, oy + uy * ri + py * wi)
        bR = (ox + ux * ri - px * wi, oy + uy * ri - py * wi)
        # Outer points along edges from inner base with slight outward flare
        oL = (ox + ux * ro + px * wo, oy + uy * ro + py * wo)
        oR = (ox + ux * ro - px * wo, oy + uy * ro - py * wo)
        if horiz_y is not None:
            # Intersect rays bL->oL and bR->oR with horizontal line y = horiz_y
            def ix_y(p0, p1, ty):
                t = (ty - p0[1]) / (p1[1] - p0[1])
                return (p0[0] + t * (p1[0] - p0[0]), ty)
            oL = ix_y(bL, oL, horiz_y)
            oR = ix_y(bR, oR, horiz_y)
        elif slant_k is not None:
            # Skew outer tip slightly along ray
            oL = (ox + ux * (ro - slant_k) + px * wo, oy + uy * (ro - slant_k) + py * wo)
            oR = (ox + ux * (ro + slant_k) - px * wo, oy + uy * (ro + slant_k) - py * wo)
        return [bL, oL, oR, bR]

    s1 = shard(a1, r_in, r1, w1_in, w1_out, horiz_y=(oy - r1 * math.sin(math.radians(a1))) if horiz_top1 else None)
    s2 = shard(a2, r_in, r2, w2_in, w2_out, horiz_y=(oy - r2 * math.sin(math.radians(a2))) if horiz_top2 else None)
    s3 = shard(a3, r_in, r3, w3_in, w3_out, slant_k=2.2)
    return [s1, s2, s3]

def center_and_snap(polys, tcx=32.0, tcy=33.0, snap=1.0):
    _, (cx, cy) = bbox_and_centroid(polys)
    dx, dy = tcx - cx, tcy - cy
    return [[(round((x + dx) / snap) * snap, round((y + dy) / snap) * snap) for x, y in p] for p in polys]

# Tune 1: Clean integer grid, taller stature (height ~44, width ~50), 44° equal angular steps (110°, 66°, 22°)
t1 = center_and_snap(
    make_grid_triad((22, 52), r_in=9.5,
                    a1=110, r1=33, w1_in=2.4, w1_out=6.5,
                    a2=66,  r2=47, w2_in=2.9, w2_out=8.0,
                    a3=22,  r3=35, w3_in=2.5, w3_out=6.6),
    tcx=31.5, tcy=33.5, snap=1.0
)

# Tune 2: Slightly tighter spread (108°, 65°, 22°), bolder inner gap (r_in=10.5) for ultra-clean 16px
t2 = center_and_snap(
    make_grid_triad((22, 53), r_in=10.5,
                    a1=108, r1=34, w1_in=2.3, w1_out=6.5,
                    a2=65,  r2=48, w2_in=2.8, w2_out=8.0,
                    a3=22,  r3=36, w3_in=2.4, w3_out=6.6),
    tcx=31.5, tcy=33.5, snap=1.0
)

# Tune 3: Hand-crafted pure integer 64x64 architectural geometry (every angle & gap verified by hand)
# Strike origin at (22, 54). Three shards radiating at ~110°, 66°, 22° with crisp horizontal top cuts on 1 & 2,
# and matching diagonal bevel on 3. Height = 46 (y: 9..55), Width = 52 (x: 6..58).
t3 = [
    # Left rebounding shard: crisp horizontal top y=21
    [(18, 46), (6, 21), (19, 21), (22, 44)],
    # Primary ascending flint spark: crisp horizontal top y=9
    [(25, 44), (34, 9), (50, 9), (30, 47)],
    # Right kinetic spark: clean forward bevel
    [(31, 49), (50, 35), (58, 46), (33, 54)],
]

variants = [("tune-1-tall-44deg", t1), ("tune-2-wider-gap", t2), ("tune-3-hand-grid", t3)]

def polys_to_svg(polys, fg="#141311"):
    paths = [f'  <path fill="{fg}" d="M ' + " L ".join(f"{x:g} {y:g}" for x, y in p) + ' Z"/>' for p in polys]
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" fill="none">\n' + "\n".join(paths) + "\n</svg>\n"

def render_svg(svg_text, size, fg_hex, bg_hex):
    s = svg_text.replace("#141311", fg_hex)
    with tempfile.NamedTemporaryFile(suffix=".svg", mode="w", delete=False) as tf:
        tf.write(s); sp = tf.name
    pp = sp + ".png"
    try:
        subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), "-o", pp, sp], check=True)
        fg = Image.open(pp).convert("RGBA")
        bg = Image.new("RGBA", (size, size), hex_to_rgb(bg_hex) + (255,))
        bg.alpha_composite(fg)
        return bg.convert("RGB")
    finally:
        for p in (sp, pp):
            if os.path.exists(p): os.unlink(p)

def render_squircle(svg_text, size, bg_hex, fg_hex, mark_scale=0.64):
    tile = Image.new("RGBA", (size, size), hex_to_rgb(bg_hex) + (255,))
    msize = int(round(size * mark_scale))
    s = svg_text.replace("#141311", fg_hex)
    with tempfile.NamedTemporaryFile(suffix=".svg", mode="w", delete=False) as tf:
        tf.write(s); sp = tf.name
    pp = sp + ".png"
    try:
        subprocess.run(["rsvg-convert", "-w", str(msize), "-h", str(msize), "-o", pp, sp], check=True)
        fg = Image.open(pp).convert("RGBA")
        off = (size - msize) // 2
        tile.alpha_composite(fg, (off, off))
    finally:
        for p in (sp, pp):
            if os.path.exists(p): os.unlink(p)
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, size - 1, size - 1], radius=int(round(size * 0.224)), fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(tile, (0, 0), mask)
    return out

font = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", 17)
small = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", 13)

sheet = Image.new("RGB", (1320, 740), hex_to_rgb(LIGHT_BG))
draw = ImageDraw.Draw(sheet)
draw.text((28, 18), "Flint Mark Precision Grid Tune (Light | Dark | Squircle Light | Squircle Dark | 60 | 29 | 16 | 16@4x)", fill=hex_to_rgb(DARK_BG), font=font)

for idx, (name, polys) in enumerate(variants):
    bb, cent = bbox_and_centroid(polys)
    print(f"{name}: bbox={bb}, w={bb[2]-bb[0]:.1f}, h={bb[3]-bb[1]:.1f}, centroid=({cent[0]:.2f},{cent[1]:.2f})")
    svg_text = polys_to_svg(polys)
    with open(os.path.join(OUT_DIR, f"{name}.svg"), "w") as f:
        f.write(svg_text)

    y0 = 60 + idx * 220
    draw.text((28, y0), f"{name}  (w={bb[2]-bb[0]:.0f} h={bb[3]-bb[1]:.0f} cx={cent[0]:.1f} cy={cent[1]:.1f})", fill=hex_to_rgb(DARK_BG), font=font)

    # Light tile
    sheet.paste(render_svg(svg_text, 512, DARK_BG, LIGHT_BG).resize((156, 156), Image.Resampling.LANCZOS), (28, y0 + 32))
    # Dark tile
    sheet.paste(render_svg(svg_text, 512, LIGHT_BG, DARK_BG).resize((156, 156), Image.Resampling.LANCZOS), (204, y0 + 32))
    # Squircle Light
    sl = render_squircle(svg_text, 312, ACCENT, LIGHT_BG, 0.64).resize((156, 156), Image.Resampling.LANCZOS)
    sheet.paste(sl, (384, y0 + 32), sl)
    # Squircle Dark
    sd = render_squircle(svg_text, 312, DARK_BG, ACCENT, 0.64).resize((156, 156), Image.Resampling.LANCZOS)
    sheet.paste(sd, (564, y0 + 32), sd)

    # 60, 29, 16 on light & dark chips
    sheet.paste(render_svg(svg_text, 60, ACCENT, LIGHT_BG), (750, y0 + 78))
    sheet.paste(render_svg(svg_text, 60, ACCENT, DARK_BG), (824, y0 + 78))

    sheet.paste(render_svg(svg_text, 29, DARK_BG, LIGHT_BG), (916, y0 + 94))
    sheet.paste(render_svg(svg_text, 29, ACCENT, LIGHT_BG), (954, y0 + 94))

    i16l = render_svg(svg_text, 16, ACCENT, LIGHT_BG)
    i16d = render_svg(svg_text, 16, ACCENT, DARK_BG)
    sheet.paste(i16l, (1016, y0 + 100))
    sheet.paste(i16d, (1044, y0 + 100))

    sheet.paste(i16l.resize((64, 64), Image.Resampling.NEAREST), (1096, y0 + 76))
    sheet.paste(i16d.resize((64, 64), Image.Resampling.NEAREST), (1176, y0 + 76))

out_p = os.path.join(OUT_DIR, "tune-compare.png")
sheet.save(out_p)
print("Saved", out_p)
