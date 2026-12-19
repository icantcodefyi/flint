#!/usr/bin/env python3
"""
Synthesizes the Flint strike sound from scratch (100% procedural, zero external samples).

Design brief:
- Dry flint-on-steel spark strike, < 80 ms (58 ms total).
- Fuses physically with UIImpactFeedbackGenerator(.rigid) on iPhone 16 speakers.
- Mono, 48 kHz, 16-bit Linear PCM: exported as both WAV and Apple CAF.
- Active-window K-weighted loudness normalized to -16.0 LUFS (peak <= -1.5 dBFS).
- Zero DC offset, smooth raised-cosine fade to exact zero (no end-of-buffer click).
- Generates a diagnostic waveform + spectrum PNG for visual listen-check.
"""

import math
import os
import subprocess
import wave
import numpy as np
from scipy import signal
from PIL import Image, ImageDraw, ImageFont

OUT_DIR = "/Users/aniruddhdubge/Desktop/flint/Brand/export/sound"
WAV_PATH = os.path.join(OUT_DIR, "strike.wav")
CAF_PATH = os.path.join(OUT_DIR, "strike.caf")
PLOT_PATH = os.path.join(OUT_DIR, "strike-waveform.png")

SR = 48000
DURATION_MS = 58.0  # Strictly < 80 ms
N = int(round(SR * DURATION_MS / 1000.0))  # 2784 samples


def synthesize_strike():
    rng = np.random.default_rng(seed=20261220)  # deterministic
    t = np.arange(N, dtype=np.float64) / SR
    y = np.zeros(N, dtype=np.float64)

    # 1. Tactile stone-contact body (fuses with iPhone rigid haptic, audible on small speakers)
    # Tight pitch-drop 880 Hz -> 290 Hz over 5.5 ms
    f_body = 290.0 + 590.0 * np.exp(-t / 0.0018)
    phase_body = 2.0 * np.pi * np.cumsum(f_body) / SR
    env_body = (1.0 - np.exp(-t / 0.00022)) * np.exp(-t / 0.0036)
    y += 0.48 * np.sin(phase_body) * env_body

    # 2. Primary flint/mineral hard strike transient (0 - 6 ms)
    # Broadband crisp click across 1.6 kHz - 10.5 kHz so it sounds like dry stone + steel, not a synth ping
    raw_click = rng.standard_normal(N)
    sos_click = signal.butter(4, [1600, 10500], btype="bandpass", fs=SR, output="sos")
    click_band = signal.sosfilt(sos_click, raw_click)
    env_click = (1.0 - np.exp(-t / 0.00018)) * np.exp(-t / 0.0022)
    y += 1.25 * click_band * env_click

    # 3. Subtle damped mineral/steel resonances (balanced with broadband click — dry, never bell-like)
    modes = [
        # (freq_hz, amp, decay_sec, phase)
        (1720.0, 0.14, 0.0050, 0.2),
        (2960.0, 0.15, 0.0062, 1.1),
        (4680.0, 0.12, 0.0082, 0.6),
        (6840.0, 0.09, 0.0075, 2.3),
        (9420.0, 0.06, 0.0055, 0.9),
    ]
    attack_modes = 1.0 - np.exp(-t / 0.00020)
    for freq, amp, tau, ph in modes:
        y += amp * attack_modes * np.exp(-t / tau) * np.sin(2.0 * np.pi * freq * t + ph)

    # 4. Dry spark shear / flint scrape (1.4 ms - 24 ms)
    # High-passed textured grit + three tiny spark micro-grains
    raw_spark = rng.standard_normal(N)
    sos_spark = signal.butter(4, [3800, 13000], btype="bandpass", fs=SR, output="sos")
    spark_band = signal.sosfilt(sos_spark, raw_spark)
    t_shift = np.maximum(0.0, t - 0.0014)
    env_spark = (t >= 0.0014) * (1.0 - np.exp(-t_shift / 0.0007)) * np.exp(-t_shift / 0.0065)
    y += 0.68 * spark_band * env_spark

    for onset_ms, gain, width_ms in [(4.8, 0.26, 0.8), (10.2, 0.14, 0.9), (16.4, 0.07, 1.0)]:
        t0 = onset_ms / 1000.0
        w = width_ms / 1000.0
        grain_env = np.exp(-0.5 * ((t - t0) / w) ** 2) * (t >= t0 - 2.0 * w)
        y += gain * spark_band * grain_env

    # 5. High-pass at 140 Hz (zero DC / sub-bass rumble)
    sos_hp = signal.butter(2, 140.0, btype="highpass", fs=SR, output="sos")
    y = signal.sosfilt(sos_hp, y)
    y -= np.mean(y)

    # Gentle transparent transient saturation so micro-spikes tame naturally without harsh clipping
    peak_pre = np.max(np.abs(y))
    if peak_pre > 0:
        y = np.tanh(1.55 * (y / peak_pre))

    # 6. Strict zero-click start and end:
    # 0.25 ms fade-in + 12 ms smooth Hann fade-out + 2 ms exact digital zero tail
    fade_in_n = int(round(SR * 0.00025))
    fade_out_n = int(round(SR * 0.012))
    zero_tail_n = int(round(SR * 0.002))

    fade_in = 0.5 * (1.0 - np.cos(np.pi * np.arange(fade_in_n) / fade_in_n))
    y[:fade_in_n] *= fade_in

    fade_end = N - zero_tail_n
    fade_start = fade_end - fade_out_n
    fade_out = 0.5 * (1.0 + np.cos(np.pi * np.arange(fade_out_n) / fade_out_n))
    y[fade_start:fade_end] *= fade_out
    y[fade_end:] = 0.0

    # 7. ITU-R BS.1770-4 K-weighted active-window normalization to -16.0 LUFS
    b_shelf = np.array([1.53512485958697, -2.69169618940638, 1.19839281085285])
    a_shelf = np.array([1.0, -1.69065929318241, 0.73248077421585])
    b_rlb = np.array([1.0, -2.0, 1.0])
    a_rlb = np.array([1.0, -1.99004745483398, 0.99007225036621])

    def measure_k_lufs(sig: np.ndarray, active_len: int) -> float:
        yk = signal.lfilter(b_rlb, a_rlb, signal.lfilter(b_shelf, a_shelf, sig))
        return -0.691 + 10.0 * math.log10(max(np.mean(yk[:active_len] ** 2), 1e-18))

    active_end = N - zero_tail_n
    cur_lufs = measure_k_lufs(y, active_end)
    target_lufs = -16.0
    y *= 10.0 ** ((target_lufs - cur_lufs) / 20.0)

    # Verify true-peak headroom ceiling <= -1.5 dBFS
    peak_ceiling = 10.0 ** (-1.5 / 20.0)
    max_peak = np.max(np.abs(y))
    if max_peak > peak_ceiling:
        y *= peak_ceiling / max_peak

    final_lufs = measure_k_lufs(y, active_end)
    final_rms_db = 20.0 * math.log10(max(np.sqrt(np.mean(y[:active_end] ** 2)), 1e-18))
    final_peak_db = 20.0 * math.log10(max(np.max(np.abs(y)), 1e-18))
    print(f"Duration:       {DURATION_MS:.1f} ms ({N} samples @ {SR} Hz mono)")
    print(f"Active K-LUFS:  {final_lufs:.2f} LUFS (target -16.0 LUFS)")
    print(f"Active RMS:     {final_rms_db:.2f} dBFS")
    print(f"Sample Peak:    {final_peak_db:.2f} dBFS")
    print(f"First sample:   {y[0]:.6f}, Last {zero_tail_n} samples max abs: {np.max(np.abs(y[-zero_tail_n:])):.6f}")
    return y, final_lufs, final_rms_db, final_peak_db


def write_wav(path: str, y: np.ndarray):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    pcm = np.clip(np.round(y * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def convert_to_caf(wav_path: str, caf_path: str):
    subprocess.run(
        ["afconvert", "-f", "caff", "-d", "LEI16@48000", "-c", "1", wav_path, caf_path],
        check=True,
    )


def render_diagnostic_png(y: np.ndarray, lufs: float, rms_db: float, peak_db: float, path: str):
    W, H = 1600, 920
    BG = (0xF6, 0xF5, 0xF3)
    INK = (0x14, 0x13, 0x11)
    MUTED = (0x78, 0x74, 0x6E)
    GRID = (0xE2, 0xDF, 0xDA)
    ORANGE = (0xFF, 0x5A, 0x1F)

    img = Image.new("RGB", (W, H), BG)
    draw = ImageDraw.Draw(img)

    try:
        font_title = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", 34)
        font_meta = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", 19)
        font_small = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", 15)
    except Exception:
        font_title = ImageFont.load_default()
        font_meta = ImageFont.load_default()
        font_small = ImageFont.load_default()

    draw.text((64, 42), "Flint strike sound — waveform & spectrum", fill=INK, font=font_title)
    meta = (
        f"{DURATION_MS:.1f} ms (<80 ms)  ·  48 kHz mono 16-bit LPCM (WAV + CAF)  ·  "
        f"Active {lufs:.1f} LUFS  ·  RMS {rms_db:.1f} dBFS  ·  Peak {peak_db:.1f} dBFS  ·  Zero-tail clean"
    )
    draw.text((64, 90), meta, fill=MUTED, font=font_meta)

    # Panel 1: Waveform
    p1 = (64, 145, W - 64, 485)
    draw.rectangle(p1, fill=(0xFF, 0xFF, 0xFF), outline=GRID, width=1)
    x0, y0, x1, y1 = p1
    pw, ph = x1 - x0, y1 - y0
    mid_y = y0 + ph * 0.5

    for val, lbl in [(1.0, "+1.0"), (0.5, "+0.5"), (0.0, "0.0"), (-0.5, "-0.5"), (-1.0, "-1.0")]:
        gy = int(round(mid_y - val * (ph * 0.44)))
        draw.line([(x0, gy), (x1, gy)], fill=GRID if val != 0 else (0xCC, 0xC8, 0xC2), width=1)
        draw.text((x0 + 10, gy - 18), lbl, fill=MUTED, font=font_small)

    for ms in [0, 10, 20, 30, 40, 50, 58]:
        gx = int(round(x0 + (ms / DURATION_MS) * pw))
        draw.line([(gx, y0), (gx, y1)], fill=GRID, width=1)
        lx = gx - 46 if ms == 58 else gx + 6
        draw.text((lx, y1 - 24), f"{ms} ms", fill=MUTED, font=font_small)

    pts = [(x0 + (i / (N - 1)) * pw, mid_y - y[i] * (ph * 0.44)) for i in range(N)]
    draw.line(pts, fill=ORANGE, width=2)

    fade_x = int(round(x0 + ((DURATION_MS - 14.0) / DURATION_MS) * pw))
    zero_x = int(round(x0 + ((DURATION_MS - 2.0) / DURATION_MS) * pw))
    draw.line([(fade_x, y0), (fade_x, y1)], fill=INK, width=1)
    draw.text((fade_x + 8, y0 + 10), "12 ms Hann fade-out", fill=INK, font=font_small)
    draw.line([(zero_x, y0), (zero_x, y1)], fill=ORANGE, width=1)
    draw.text((zero_x - 84, y0 + 32), "2 ms zero", fill=ORANGE, font=font_small)

    # Panel 2: Magnitude Spectrum
    p2 = (64, 520, 1060, 860)
    draw.rectangle(p2, fill=(0xFF, 0xFF, 0xFF), outline=GRID, width=1)
    sx0, sy0, sx1, sy1 = p2
    spw, sph = sx1 - sx0, sy1 - sy0
    draw.text((sx0 + 14, sy0 + 10), "Frequency spectrum (0 - 16 kHz, normalized dB)", fill=INK, font=font_small)

    win = np.hanning(N)
    fft_mag = np.abs(np.fft.rfft(y * win, n=8192))
    freqs = np.fft.rfftfreq(8192, d=1.0 / SR)
    mag_db = 20.0 * np.log10(np.maximum(fft_mag / np.max(fft_mag), 1e-6))

    max_f = 16000.0
    for f_khz in [0, 2, 4, 6, 8, 10, 12, 14, 16]:
        gx = int(round(sx0 + (f_khz * 1000.0 / max_f) * spw))
        draw.line([(gx, sy0 + 34), (gx, sy1 - 26)], fill=GRID, width=1)
        lx = gx - 30 if f_khz == 16 else gx + 4
        draw.text((lx, sy1 - 22), f"{f_khz}k", fill=MUTED, font=font_small)

    s_pts = []
    for f, db in zip(freqs, mag_db):
        if f > max_f:
            break
        px = sx0 + (f / max_f) * spw
        db_clamped = max(-70.0, min(0.0, db))
        py = (sy0 + 38) + (-db_clamped / 70.0) * (sph - 68)
        s_pts.append((px, py))
    draw.line(s_pts, fill=INK, width=2)

    # Panel 3: Zoomed tail (last 16 ms)
    p3 = (1092, 520, W - 64, 860)
    draw.rectangle(p3, fill=(0xFF, 0xFF, 0xFF), outline=GRID, width=1)
    tx0, ty0, tx1, ty1 = p3
    tpw, tph = tx1 - tx0, ty1 - ty0
    t_mid = ty0 + tph * 0.54
    draw.text((tx0 + 14, ty0 + 10), "Tail zoom (42 - 58 ms, 8x gain)", fill=INK, font=font_small)
    draw.line([(tx0, int(t_mid)), (tx1, int(t_mid))], fill=GRID, width=1)

    start_i = int(round(SR * 0.042))
    tail = y[start_i:]
    t_pts = [
        (tx0 + (idx / max(len(tail) - 1, 1)) * tpw, t_mid - np.clip(val * 8.0, -1.0, 1.0) * (tph * 0.36))
        for idx, val in enumerate(tail)
    ]
    draw.line(t_pts, fill=ORANGE, width=2)
    draw.text((tx0 + 14, ty1 - 24), "42 ms", fill=MUTED, font=font_small)
    draw.text((tx1 - 54, ty1 - 24), "58 ms", fill=MUTED, font=font_small)

    img.save(path)


def main():
    y, lufs, rms_db, peak_db = synthesize_strike()
    write_wav(WAV_PATH, y)
    convert_to_caf(WAV_PATH, CAF_PATH)
    render_diagnostic_png(y, lufs, rms_db, peak_db, PLOT_PATH)
    print(f"Wrote: {WAV_PATH}")
    print(f"Wrote: {CAF_PATH}")
    print(f"Wrote: {PLOT_PATH}")


if __name__ == "__main__":
    main()
