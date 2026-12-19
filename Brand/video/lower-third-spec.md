# Flint video kit — lower-third & caption specification

Visual reference: [`lower-third-style-sheet.png`](./lower-third-style-sheet.png)  
Transparent overlay samples: [`lower-third-sample-1920x1080.png`](./lower-third-sample-1920x1080.png), [`caption-bar-sample-1080x1350.png`](./caption-bar-sample-1080x1350.png)

## 1. Typography (SF Pro)

Sentence case everywhere. No ALL CAPS, no italic emphasis, no text shadows.

| Element | Font | Size (1920×1080) | Size (1080×1350) | Tracking | Line height |
|---|---|---|---|---|---|
| Lower-third headline | SF Pro Display Semibold | 40 px | 36 px | `-0.020 em` | 1.10 |
| Lower-third descriptor | SF Pro Text Regular | 24 px | 22 px | `-0.005 em` | 1.25 |
| Top caption bar (4:5 master) | SF Pro Display Bold | 40 px | 36 px | `-0.012 em` | 1.15 |
| Feature pill / source tag | SF Pro Text Medium | 24 px | 22 px | `-0.008 em` | 1.15 |

*(Note: `docs/video-script.md` also notes IBM Plex Sans Bold if matching the existing caption renderer pipeline; use the exact same color tokens, box radius, and top-safe placement in either font.)*

## 2. Color Tokens (sRGB)

| Token | Hex | Opacity | Usage |
|---|---|---|---|
| Flint orange | `#FF5A1F` | 100% | 4 px vertical strike accent bar, active spoken word in captions, spark mark |
| Flint stone | `#141311` | 92% (surface) / 100% (ink) | Caption bar fill, dark lower-third fill (over light footage), light-mode text |
| Flint chalk | `#F6F5F3` | 95% (surface) / 100% (ink) | Light lower-third fill (over dark footage), dark-mode text |
| Muted stone (light bg) | `#6B665F` | 100% | Descriptor / secondary ink on `#F6F5F3` |
| Muted stone (dark bg) | `#A39E96` | 100% | Descriptor / secondary ink on `#141311` |
| Hairline border | `#F6F5F3` / `#141311` | 10–12% | 1 px pill/card border for clean separation over mixed video |

## 3. Component Geometry & Safe Insets

- **Standard Lower-Third (16:9 widescreen):**
  - Position: bottom-left `x = 96 px`, `bottom = 84 px`.
  - Container: corner radius `16 px`, padding `22 px` vertical / `28 px` left / `32 px` right.
  - Accent bar: `4 px` wide (`2 pt @2x`), corner radius `2 px`, height matched to text stack, `18 px` gap to text, `#FF5A1F`.
- **Top Caption Bar (4:5 master `1080×1350`):**
  - Position: top-center, `top = 108 px` (sits over the cropped-out chat header so the bottom two-thirds keyboard and live text field remain completely unobstructed).
  - Container: `#141311` at 92% opacity, corner radius `14 px`, padding `18 px` vertical / `28 px` horizontal.
  - Spoken-word highlight: `#FF5A1F` on the active phrase; surrounding words `#F6F5F3`.
- **Feature Pill:**
  - Full pill (`radius = height / 2`), `28 px` spark mark + `12 px` gap + single short phrase, padding `14 px` vertical / `20 px` horizontal.

## 4. Motion Rules

- **In:** `220 ms` cubic ease-out (`0.16, 1.0, 0.3, 1.0`). Text rises `6 px` + opacity `0 → 1`; vertical `#FF5A1F` strike bar draws top-to-bottom over `180 ms`.
- **Out:** `160 ms` ease-in opacity `1 → 0` (no slide-out).
- **Never:** bounce/overshoot, glow/blur halos, shimmer, or animated ellipses.
