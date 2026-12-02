#!/usr/bin/env python3
"""Generate the procedural music loops used by King Queen.

Run from the project root:
    python3 audio/generate_music.py

The tracks are original, synthesised compositions (no samples), written as
16-bit stereo WAV files so Godot can stream them without runtime cost.
"""

from __future__ import annotations

import math
import wave
from pathlib import Path

import numpy as np
from scipy.signal import fftconvolve

SR = 32000
RNG = np.random.default_rng(20261109)
OUT = Path(__file__).resolve().parent


def midi(note: int) -> float:
    return 440.0 * 2.0 ** ((note - 69) / 12.0)


def smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def adsr(t: np.ndarray, attack: float, decay: float, sustain: float, release: float) -> np.ndarray:
    env = np.ones_like(t) * sustain
    env = np.where(t < attack, t / max(attack, 1e-5), env)
    after = t - attack
    env = np.where(
        (t >= attack) & (after < decay),
        sustain + (1.0 - sustain) * np.exp(-after * 5.0 / max(decay, 1e-5)),
        env,
    )
    return env


def add_note(
    left: np.ndarray,
    right: np.ndarray,
    start: float,
    duration: float,
    freq: float,
    gain: float,
    pan: float = 0.0,
    harmonics: tuple[float, ...] = (1.0, 0.28, 0.12),
    attack: float = 0.006,
    decay: float = 0.9,
) -> None:
    begin = int(start * SR)
    end = min(len(left), begin + int(duration * SR))
    if begin >= end:
        return

    t = np.arange(end - begin) / SR
    env = np.exp(-decay * t) * smoothstep(0.0, attack, t)
    wave = np.zeros_like(t)
    for i, level in enumerate(harmonics):
        wave += level * np.sin(2.0 * np.pi * freq * (i + 1) * t + i * 0.31)
    wave *= env * gain

    l_gain = math.cos((pan + 1.0) * math.pi / 4.0)
    r_gain = math.sin((pan + 1.0) * math.pi / 4.0)
    left[begin:end] += wave * l_gain
    right[begin:end] += wave * r_gain


def add_kick(buf_l: np.ndarray, buf_r: np.ndarray, start: float, gain: float) -> None:
    begin = int(start * SR)
    end = min(len(buf_l), begin + int(0.32 * SR))
    if begin >= end:
        return
    t = np.arange(end - begin) / SR
    freq = 48.0 + 90.0 * np.exp(-32.0 * t)
    phase = 2.0 * np.pi * np.cumsum(freq) / SR
    wave = np.sin(phase) * np.exp(-12.0 * t) * smoothstep(0.0, 0.004, t) * gain
    buf_l[begin:end] += wave
    buf_r[begin:end] += wave


def add_shaker(buf_l: np.ndarray, buf_r: np.ndarray, start: float, gain: float, pan: float = 0.3) -> None:
    begin = int(start * SR)
    end = min(len(buf_l), begin + int(0.11 * SR))
    if begin >= end:
        return
    t = np.arange(end - begin) / SR
    noise = RNG.normal(0.0, 1.0, len(t))
    # Cheap one-pole high-pass so the shaker sits above the pad.
    noise = np.diff(np.concatenate(([0.0], noise)))
    env = np.exp(-32.0 * t) * smoothstep(0.0, 0.002, t)
    wave = noise * env * gain
    l_gain = math.cos((pan + 1.0) * math.pi / 4.0)
    r_gain = math.sin((pan + 1.0) * math.pi / 4.0)
    buf_l[begin:end] += wave * l_gain
    buf_r[begin:end] += wave * r_gain


def add_tick(buf_l: np.ndarray, buf_r: np.ndarray, start: float, gain: float, pan: float = -0.35) -> None:
    begin = int(start * SR)
    end = min(len(buf_l), begin + int(0.06 * SR))
    if begin >= end:
        return
    t = np.arange(end - begin) / SR
    env = np.exp(-90.0 * t) * smoothstep(0.0, 0.002, t)
    wave = np.sin(2.0 * np.pi * 1900.0 * t) * env * gain
    l_gain = math.cos((pan + 1.0) * math.pi / 4.0)
    r_gain = math.sin((pan + 1.0) * math.pi / 4.0)
    buf_l[begin:end] += wave * l_gain
    buf_r[begin:end] += wave * r_gain


def reverb(left: np.ndarray, right: np.ndarray, duration: float = 1.7, decay: float = 4.0, wet: float = 0.32) -> tuple[np.ndarray, np.ndarray]:
    def impulse(seed: int) -> np.ndarray:
        rng = np.random.default_rng(seed)
        n = int(duration * SR)
        t = np.arange(n) / SR
        ir = rng.normal(0.0, 1.0, n) * np.exp(-decay * t)
        ir[:160] *= np.linspace(0.0, 1.0, 160)
        ir[-200:] *= np.linspace(1.0, 0.0, 200)
        return ir / max(np.sqrt(np.sum(ir * ir)), 1e-6)

    wet_l = fftconvolve(left, impulse(11), mode="full")[: len(left)]
    wet_r = fftconvolve(right, impulse(29), mode="full")[: len(right)]
    return left * (1.0 - wet) + wet_l * wet, right * (1.0 - wet) + wet_r * wet


def render_track(spec: dict) -> tuple[np.ndarray, np.ndarray]:
    bpm = spec["bpm"]
    bars = spec["bars"]
    beat = 60.0 / bpm
    bar_seconds = beat * 4.0
    loop_seconds = bar_seconds * bars
    overlap = 2.0
    total_seconds = loop_seconds + overlap

    n = int(total_seconds * SR)
    t = np.arange(n) / SR
    beat_pos = t / beat
    bar_pos = np.mod(beat_pos, 4.0)
    bar_index = np.floor(beat_pos / 4.0).astype(int)

    chords = spec["chords"]
    bass_notes = spec["bass"]
    chord_count = len(chords)

    pad_l = np.zeros(n)
    pad_r = np.zeros(n)
    current_chords: dict[int, tuple[np.ndarray, np.ndarray]] = {}

    # Build each chord as a wide, slowly-moving stereo pad.
    for ci, chord in enumerate(chords):
        cur_l = np.zeros(n)
        cur_r = np.zeros(n)
        for ni, note in enumerate(chord):
            f = midi(note)
            lfo = 0.86 + 0.14 * np.sin(2.0 * np.pi * (0.035 + ni * 0.004) * t + ni)
            tone = (
                np.sin(2.0 * np.pi * f * t + ni * 0.37)
                + 0.34 * np.sin(2.0 * np.pi * f * 1.0031 * t + 1.1)
                + 0.22 * np.sin(2.0 * np.pi * f * 0.9972 * t + 2.3)
            )
            tone *= lfo
            pan = (-0.55 + 1.1 * ni / max(len(chord) - 1, 1))
            l_gain = math.cos((pan + 1.0) * math.pi / 4.0)
            r_gain = math.sin((pan + 1.0) * math.pi / 4.0)
            cur_l += tone * l_gain
            cur_r += tone * r_gain
        current_chords[ci] = (cur_l / len(chord), cur_r / len(chord))

    # Crossfade from the previous chord at each bar boundary.
    for bar in range(int(np.max(bar_index)) + 1):
        mask = bar_index == bar
        blend = smoothstep(0.0, 0.9, bar_pos[mask])
        cur_l, cur_r = current_chords[bar % chord_count]
        prev_l, prev_r = current_chords[(bar - 1) % chord_count]
        pad_l[mask] = prev_l[mask] * (1.0 - blend) + cur_l[mask] * blend
        pad_r[mask] = prev_r[mask] * (1.0 - blend) + cur_r[mask] * blend

    pad_l *= spec["pad"]
    pad_r *= spec["pad"]

    # Gentle breathing of the whole pad.
    breath = 0.82 + 0.18 * np.sin(2.0 * np.pi * 0.045 * t - math.pi / 2.0)
    pad_l *= breath
    pad_r *= breath

    left = pad_l
    right = pad_r

    # Bass: one warm note per bar with a soft attack and decay.
    for bar in range(int(np.max(bar_index)) + 1):
        start = bar * bar_seconds
        begin = int(start * SR)
        end = min(n, begin + int(bar_seconds * 1.12 * SR))
        if begin >= end:
            continue
        tt = np.arange(end - begin) / SR
        root = midi(bass_notes[bar % len(bass_notes)])
        env = np.exp(-1.25 * tt) * (1.0 - np.exp(-24.0 * tt))
        wave = np.sin(2.0 * np.pi * root * tt) + 0.23 * np.sin(2.0 * np.pi * root * 2.0 * tt)
        wave *= env * spec["bass_gain"]
        left[begin:end] += wave
        right[begin:end] += wave * 0.96

    # Arpeggio.
    arp_notes = spec.get("arp_notes", 8)
    arp_step = 4.0 / arp_notes
    step = 0
    while step * arp_step < total_seconds:
        start = step * arp_step
        bar = int(start / bar_seconds) % chord_count
        chord = chords[bar]
        note = chord[step % len(chord)] + 12
        if spec.get("arp_turn") and step % arp_notes == arp_notes - 1:
            note += 3
        pan = -0.55 if step % 2 == 0 else 0.55
        add_note(
            left,
            right,
            start,
            duration=min(1.6, arp_step * 2.4),
            freq=midi(note),
            gain=spec["arp"],
            pan=pan,
            harmonics=(1.0, 0.30, 0.10, 0.05),
            attack=0.004,
            decay=spec.get("arp_decay", 5.4),
        )
        step += 1

    # Sparkle: a high, distant counter-melody on selected bars.
    for bar in spec.get("sparkle_bars", []):
        start = bar * bar_seconds + bar_seconds * 0.5
        note = chords[bar % chord_count][0] + 36
        add_note(
            left,
            right,
            start,
            duration=2.2,
            freq=midi(note),
            gain=spec.get("sparkle", 0.0),
            pan=0.35 if bar % 2 == 0 else -0.35,
            harmonics=(1.0, 0.16, 0.07),
            attack=0.01,
            decay=2.0,
        )

    # Percussion.
    for bar in range(int(math.ceil(total_seconds / bar_seconds))):
        base = bar * bar_seconds
        for offset, gain in spec.get("kicks", []):
            add_kick(left, right, base + offset * beat, gain)
        for offset, gain in spec.get("shakers", []):
            add_shaker(left, right, base + offset * beat, gain)
        for offset, gain in spec.get("ticks", []):
            add_tick(left, right, base + offset * beat, gain)

    # A little stereo width.
    left, right = reverb(left, right, wet=spec.get("wet", 0.3))

    # Seamless loop: crossfade the first 2 seconds from the extra tail into the
    # loop start. The playback head then wraps without a click.
    loop_n = int(loop_seconds * SR)
    overlap_n = int(overlap * SR)
    fade = smoothstep(0.0, 1.0, np.linspace(0.0, 1.0, overlap_n))
    out_l = left[:loop_n].copy()
    out_r = right[:loop_n].copy()
    out_l[:overlap_n] = left[loop_n : loop_n + overlap_n] * (1.0 - fade) + left[:overlap_n] * fade
    out_r[:overlap_n] = right[loop_n : loop_n + overlap_n] * (1.0 - fade) + right[:overlap_n] * fade

    # Normalise with a little headroom.
    peak = max(np.max(np.abs(out_l)), np.max(np.abs(out_r)), 1e-9)
    gain = 0.86 / peak
    return out_l * gain, out_r * gain


def write_wav(path: Path, left: np.ndarray, right: np.ndarray) -> None:
    stereo = np.empty(len(left) * 2, dtype=np.int16)
    stereo[0::2] = np.clip(left * 32767.0, -32768, 32767).astype(np.int16)
    stereo[1::2] = np.clip(right * 32767.0, -32768, 32767).astype(np.int16)
    with wave.open(str(path), "wb") as handle:
        handle.setnchannels(2)
        handle.setsampwidth(2)
        handle.setframerate(SR)
        handle.writeframes(stereo.tobytes())
    print(f"wrote {path.name}: {len(left) / SR:.2f}s, {path.stat().st_size / 1024 / 1024:.2f} MiB")


def main() -> None:
    tracks = {
        "music_lobby.wav": {
            "bpm": 76.0,
            "bars": 8,
            "chords": [
                [60, 64, 67, 71],
                [57, 60, 64, 67],
                [53, 57, 60, 64],
                [55, 59, 62, 65],
                [60, 64, 67, 71],
                [57, 60, 64, 67],
                [53, 57, 60, 64],
                [55, 59, 62, 65],
            ],
            "bass": [48, 45, 41, 43, 48, 45, 41, 43],
            "pad": 0.095,
            "bass_gain": 0.16,
            "arp": 0.045,
            "arp_notes": 4,
            "arp_decay": 4.2,
            "sparkle": 0.020,
            "sparkle_bars": [0, 3, 6],
            "kicks": [(0.0, 0.08)],
            "shakers": [(1.5, 0.012), (3.5, 0.012)],
            "wet": 0.34,
        },
        "music_game.wav": {
            "bpm": 84.0,
            "bars": 8,
            "chords": [
                [57, 60, 64, 67],
                [53, 57, 60, 64],
                [48, 60, 64, 67],
                [55, 59, 62, 65],
                [57, 60, 64, 67],
                [50, 53, 57, 60],
                [52, 56, 59, 62],
                [57, 60, 64, 67],
            ],
            "bass": [45, 41, 36, 43, 45, 38, 40, 45],
            "pad": 0.10,
            "bass_gain": 0.165,
            "arp": 0.042,
            "arp_notes": 8,
            "arp_decay": 5.6,
            "sparkle": 0.012,
            "sparkle_bars": [1, 5],
            "kicks": [(0.0, 0.10), (2.0, 0.055)],
            "shakers": [(1.0, 0.012), (3.0, 0.012)],
            "wet": 0.36,
        },
        "music_tension.wav": {
            "bpm": 120.0,
            "bars": 8,
            "chords": [
                [57, 60, 64],
                [57, 60, 65],
                [56, 59, 63],
                [55, 58, 62],
                [53, 56, 60],
                [52, 55, 59],
                [51, 54, 58],
                [52, 55, 59],
            ],
            "bass": [45, 45, 44, 43, 41, 40, 39, 40],
            "pad": 0.075,
            "bass_gain": 0.19,
            "arp": 0.050,
            "arp_notes": 8,
            "arp_decay": 6.5,
            "arp_turn": True,
            "sparkle": 0.0,
            "sparkle_bars": [],
            "kicks": [(0.0, 0.15), (1.0, 0.10), (2.0, 0.15), (3.0, 0.10)],
            "shakers": [(0.5, 0.016), (1.5, 0.016), (2.5, 0.016), (3.5, 0.016)],
            "ticks": [(0.0, 0.014), (1.0, 0.010), (2.0, 0.014), (3.0, 0.010)],
            "wet": 0.30,
        },
    }

    for filename, spec in tracks.items():
        left, right = render_track(spec)
        write_wav(OUT / filename, left, right)


if __name__ == "__main__":
    main()
