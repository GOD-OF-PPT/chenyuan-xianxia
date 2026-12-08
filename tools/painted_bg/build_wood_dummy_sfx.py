#!/usr/bin/env python3
"""Deterministic wood-on-wood training dummy hit SFX synthesizer.

Synthesizes an acoustic seasoned cedar/ash wooden dummy strike (`sfx_wood_dummy_hit`)
with zero external downloads:
  1. Initial mallet/wooden-blade knock transient (~3.5 ms filtered noise burst + high click)
  2. Hollow cedar body modal resonances (fundamental ~265 Hz, wood block modes 540/910/1480 Hz)
  3. Rope-wrap damping & short hinged cross-arm settling clack (~42 ms later)
Saves the canonical source WAV under `assets_src/audio/sfx_wood_dummy_hit.wav` and
encodes `project/assets/audio/sfx/sfx_wood_dummy_hit.ogg` via libvorbis.
"""

from __future__ import annotations

import argparse
from pathlib import Path
import subprocess
import sys
import wave

import numpy as np
from scipy import signal

REPO_ROOT = Path(__file__).resolve().parents[2]
SR = 44100


def synthesize_wood_dummy_hit(seed: int = 20261208) -> np.ndarray:
    rng = np.random.default_rng(seed)
    dur_s = 0.28
    n = int(SR * dur_s)
    t = np.arange(n, dtype=np.float64) / SR

    # 1. Crispy wood-on-wood impact transient (short click + dry fiber burst)
    noise = rng.normal(0.0, 1.0, n)
    b_bp, a_bp = signal.butter(3, [850.0 / (0.5 * SR), 4200.0 / (0.5 * SR)], btype="band")
    wood_click = signal.lfilter(b_bp, a_bp, noise) * np.exp(-t / 0.008)

    # 2. Cedar post + rope target pad modal resonances
    modes = [
        (235.0, 0.55, 0.048),
        (415.0, 0.70, 0.032),
        (695.0, 0.42, 0.021),
        (1140.0, 0.24, 0.013),
        (1780.0, 0.14, 0.007),
    ]
    body = np.zeros(n, dtype=np.float64)
    for freq, amp, tau in modes:
        phase = float(rng.uniform(0.0, 0.4))
        body += amp * np.sin(2.0 * np.pi * freq * t + phase) * np.exp(-t / tau)

    # Slight pitch drop on attack (280 -> 215 Hz) for solid mass weight
    sweep_f = 215.0 + 75.0 * np.exp(-t / 0.012)
    sweep_phase = 2.0 * np.pi * np.cumsum(sweep_f) / SR
    thud = 0.62 * np.sin(sweep_phase) * np.exp(-t / 0.034)

    # 3. Secondary hinged wooden cross-arm clack at +38 ms
    delay_idx = int(0.038 * SR)
    rattle = np.zeros(n, dtype=np.float64)
    t_sub = np.arange(max(0, n - delay_idx), dtype=np.float64) / SR
    if len(t_sub) > 0:
        rattle[delay_idx:] = (
            0.22 * np.sin(2.0 * np.pi * 590.0 * t_sub) * np.exp(-t_sub / 0.016)
            + 0.14 * np.sin(2.0 * np.pi * 1030.0 * t_sub) * np.exp(-t_sub / 0.010)
        )

    raw = 0.48 * wood_click + 0.52 * body + thud + rattle
    # Soft tanh saturation + clickless edge fade
    sat = np.tanh(raw * 1.15)
    fade_in = np.minimum(1.0, np.arange(n, dtype=np.float64) / max(1.0, 0.0015 * SR))
    fade_out_len = int(0.045 * SR)
    fade_out = np.ones(n, dtype=np.float64)
    if fade_out_len > 0:
        fade_out[-fade_out_len:] = np.linspace(1.0, 0.0, fade_out_len)
    shaped = sat * fade_in * fade_out

    peak = float(np.max(np.abs(shaped)))
    if peak > 1e-6:
        shaped = shaped * (0.88 / peak)
    return np.clip(shaped, -0.99, 0.99)


def main() -> int:
    ap = argparse.ArgumentParser(description="Generate sfx_wood_dummy_hit WAV source & OGG runtime asset.")
    ap.add_argument(
        "--wav-out",
        default=str(REPO_ROOT / "assets_src" / "audio" / "sfx_wood_dummy_hit.wav"),
    )
    ap.add_argument(
        "--ogg-out",
        default=str(REPO_ROOT / "project" / "assets" / "audio" / "sfx" / "sfx_wood_dummy_hit.ogg"),
    )
    args = ap.parse_args()

    wav_path = Path(args.wav_out).resolve()
    ogg_path = Path(args.ogg_out).resolve()
    wav_path.parent.mkdir(parents=True, exist_ok=True)
    ogg_path.parent.mkdir(parents=True, exist_ok=True)

    samples = synthesize_wood_dummy_hit()
    pcm16 = (samples * 32767.0).astype(np.int16)
    with wave.open(str(wav_path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm16.tobytes())

    subprocess.run(
        ["ffmpeg", "-y", "-i", str(wav_path), "-c:a", "libvorbis", "-q:a", "5", str(ogg_path)],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    print(f"[build_wood_dummy_sfx] Wrote {wav_path} ({wav_path.stat().st_size} B) and {ogg_path} ({ogg_path.stat().st_size} B)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
