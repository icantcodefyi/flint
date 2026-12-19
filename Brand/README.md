Three chiseled shards erupt asymmetrically from one unseen strike point, capturing the instant flint meets steel without touching a single AI-sparkle or flame cliché.
Every vertex sits on a 64×64 integer grid with symmetric bounding margins (6u horizontal, 9u vertical) and matched 4u inner channels so all three rays stay distinct down to 16pt in the keyboard spark bar.
The horizontal chisel cuts on the upper shards anchor the mark against SF Pro typography while the lower-right ray drives forward in reading direction.
The palette uses exactly three flat tones: Flint orange (#FF5A1F) as the single spark accent, warm near-black (#141311) for flint stone, and neutral off-white (#F6F5F3).
The same three-polygon path powers every vector export, the iOS and iMessage icons, and the native SwiftUI `SparkMark` shape.

## Round 2 deliverables

- **Strike sound (`Brand/export/sound/`):** 100% synthesized dry flint-on-steel strike (`strike.caf` + `strike.wav`), 58.0 ms (<80 ms), 48 kHz mono 16-bit LPCM, active loudness -16.0 LUFS, peak -3.5 dBFS, 12 ms Hann fade-out + 2 ms zero tail (zero click). Visual verification in `strike-waveform.png`. Script: `Brand/scripts/generate_strike_sound.py`.
- **Launch screen vector (`Brand/export/launch/`):** Pure vector `LaunchMark.pdf` and `LaunchMark.svg` (96×96 pt, sRGB `#FF5A1F`), ready-to-drop Xcode asset catalog folders `LaunchMark.imageset/` (single-scale PDF, `preserves-vector-representation: true`) and `LaunchBackground.colorset/` (light `#F6F5F3` / dark `#141311`), plus `launch-preview.png`. Script: `Brand/scripts/generate_launch_assets.swift`.
- **Video kit (`Brand/video/`):**
  - End cards (`1080×1350` 4:5 master and `1920×1080` 16:9, light and dark): `end-card-1080x1350.png`, `end-card-1080x1350-dark.png`, `end-card-1920x1080.png`, `end-card-1920x1080-dark.png`.
  - Title cards: `title-card-1920x1080.png`, `title-card-1920x1080-light.png`, `title-card-1080x1350.png`.
  - Lower-third & caption style sheet: `lower-third-style-sheet.png`, `lower-third-spec.md`, plus transparent overlay samples `lower-third-sample-1920x1080.png` and `caption-bar-sample-1080x1350.png`. Script: `Brand/scripts/generate_video_kit.swift`.
  - 12-second transparent strike loop: `strike-loop-12s.mov` (Apple ProRes 4444 with alpha, `1080×1080`, 60 fps, 720 frames, 3 seamless 4.0s strike cycles) + `strike-loop-contact-sheet.png`. Script: `Brand/scripts/render_strike_loop.swift`.
