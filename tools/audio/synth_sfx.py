#!/usr/bin/env python3
"""Synthesizes every sound in Pen Fight. All audio is original, no samples.

Usage:
    python3 tools/audio/synth_sfx.py            # everything
    python3 tools/audio/synth_sfx.py hit_ coin  # only files whose name starts with these

Then run tools/import.sh. To change a sound, edit its recipe in SOUNDS below. To add
one, write a recipe, and add an entry to data/feel/sfx_library.tres.
Needs numpy only. Output: assets/audio/sfx/*.wav and assets/audio/music/*.wav.
"""
import sys
import wave
from pathlib import Path

import numpy as np

SR = 44100
OUT = Path(__file__).resolve().parents[2] / "assets" / "audio"
rng = np.random.default_rng(7)


# --- Building blocks ---------------------------------------------------------------

def t_axis(dur):
    return np.arange(int(dur * SR)) / SR


def sweep(f0, f1, dur, shape="sine", curve=6.0):
    """Tone gliding from f0 to f1 Hz. Higher curve = faster drop at the start."""
    t = t_axis(dur)
    freq = f1 + (f0 - f1) * np.exp(-curve * t / dur)
    phase = np.cumsum(freq) / SR
    if shape == "sine":
        return np.sin(2 * np.pi * phase)
    if shape == "square":
        return np.tanh(6 * np.sin(2 * np.pi * phase)) * 0.7
    if shape == "saw":
        return bandlimited_saw(phase, max(f0, f1))
    return 2 * np.abs(2 * (phase % 1) - 1) - 1  # triangle


def bandlimited_saw(phase, top_freq):
    harmonics = int(np.clip(9000 / max(top_freq, 1), 2, 24))
    return sum(np.sin(2 * np.pi * phase * k) / k for k in range(1, harmonics + 1)) * 0.6


def decay(dur, speed, attack=0.001):
    t = t_axis(dur)
    return np.minimum(t / attack, 1.0) * np.exp(-t * speed)


def noise(dur, low=0.0, high=20000.0):
    """White noise restricted to a frequency band."""
    n = int(dur * SR)
    return band(rng.standard_normal(n), low, high) if n else np.zeros(0)


def band(x, low, high):
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    gain = 1 / (1 + (f / max(high, 1)) ** 6)
    if low > 0:
        gain *= 1 - 1 / (1 + (f / low) ** 6)
    y = np.fft.irfft(spec * gain, len(x))
    peak = np.max(np.abs(y))
    return y / peak if peak > 0 else y


def mix(*layers):
    """Sum of (signal, gain, start_seconds) layers."""
    total = max(int(s * SR) + len(x) for x, _, s in layers)
    out = np.zeros(total)
    for x, gain, start in layers:
        i = int(start * SR)
        out[i:i + len(x)] += x * gain
    return out


def clip(x, drive=2.0):
    """Soft clipping: the arcade crunch."""
    return np.tanh(x * drive) / np.tanh(drive)


def ring(freqs, dur, speed):
    """Struck-object body: decaying inharmonic partials."""
    t = t_axis(dur)
    return sum(np.sin(2 * np.pi * f * t) * np.exp(-t * speed * (1 + i * 0.5))
               for i, f in enumerate(freqs)) / len(freqs)


def note(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def pluck(midi, dur, shape="square", speed=7.0):
    f = note(midi)
    return sweep(f, f, dur, shape) * decay(dur, speed, 0.003)


def stab(midis, dur, speed=6.0):
    """Brassy chord: two slightly detuned saws per note."""
    out = np.zeros(int(dur * SR))
    for m in midis:
        for detune in (0.996, 1.004):
            f = note(m) * detune
            out += sweep(f, f, dur, "saw")
    return clip(out / len(midis) * decay(dur, speed, 0.004), 1.8)


def tune(notes, step, dur=0.22, shape="square", speed=8.0):
    return mix(*[(pluck(m, dur, shape, speed), 0.6, i * step)
                 for i, m in enumerate(notes) if m is not None])


# --- Hits --------------------------------------------------------------------------

def hit(size, pitch):
    """size 0..1. click (contact) + knock (plastic) + thump (weight) + crunch (noise)."""
    dur = 0.16 + 0.42 * size
    layers = [
        (noise(0.012, 2500, 12000) * decay(0.012, 200), 0.9, 0),
        (ring([900 * pitch, 1480 * pitch, 2310 * pitch], dur * 0.6, 60 - 30 * size), 0.9, 0),
        (sweep((260 + 160 * size) * pitch, (110 - 65 * size) * pitch, dur) * decay(dur, 22 - 14 * size), 0.6 + 0.9 * size, 0),
        (noise(dur, 300, 5000 - 1500 * size) * decay(dur, 45 - 25 * size), 0.35 + 0.5 * size, 0),
    ]
    if size > 0.6:  # second crack plus a sub drop: the "KABOOM" tail
        layers.append((noise(0.09, 900, 7000) * decay(0.09, 40), 0.7, 0.035))
        layers.append((sweep(120 * pitch, 34, 0.6, curve=4) * decay(0.6, 6), 1.0, 0.02))
    return clip(mix(*layers), 1.6 + 1.8 * size)


def hit_tip(pitch):
    """Sharper than a normal hit: a blade-like zing over a tight punch."""
    return clip(mix(
        (hit(0.75, 1.15 * pitch), 0.8, 0),
        (sweep(5200 * pitch, 1500 * pitch, 0.28, "tri") * decay(0.28, 14), 0.6, 0),
        (ring([3100 * pitch, 4270 * pitch, 5630 * pitch], 0.4, 9), 0.7, 0.004)), 2.2)


def hit_prop(pitch):
    return clip(mix(
        (ring([240 * pitch, 410 * pitch, 730 * pitch], 0.22, 28), 1.2, 0),
        (sweep(210 * pitch, 80, 0.18) * decay(0.18, 22), 0.9, 0),
        (noise(0.06, 500, 4000) * decay(0.06, 60), 0.5, 0)), 1.8)


# --- Moves -------------------------------------------------------------------------

def whoosh(pitch):
    n = noise(0.42, 300, 1400 * pitch)
    bright = noise(0.42, 1800, 7000 * pitch)
    t = t_axis(0.42) / 0.42
    env = np.sin(np.pi * t ** 0.45) ** 2
    return clip(mix((n * env, 0.9, 0), (bright * env * (1 - t), 0.6, 0),
                    (sweep(500 * pitch, 130, 0.3) * decay(0.3, 12), 0.6, 0)), 1.7)


def charge_loop():
    """Exactly 1 s with whole cycles only, so it loops without a click. Pitch it up in code."""
    t = t_axis(1.0)
    trem = 0.65 + 0.35 * np.sin(2 * np.pi * 12 * t)
    body = sum(np.sin(2 * np.pi * 110 * k * t) / k for k in range(1, 9))
    fifth = sum(np.sin(2 * np.pi * 165 * k * t) / k for k in range(1, 6))
    return clip((body + 0.6 * fifth) * trem * 0.4, 1.5) * 0.6


def boing():
    """Springy cartoon bounce: pitch wobbles hard, settling as it fades."""
    t = t_axis(0.55)
    freq = 230 + 260 * t / 0.55 + 150 * np.sin(2 * np.pi * 13 * t) * np.exp(-4 * t)
    phase = np.cumsum(freq) / SR
    tone = np.sin(2 * np.pi * phase) + 0.45 * np.sin(4 * np.pi * phase) + 0.2 * np.sin(6 * np.pi * phase)
    return clip(mix((tone * decay(0.55, 6, 0.004), 0.7, 0), (hit(0.2, 1.2), 0.5, 0)), 1.6)


def fall_whistle():
    t = t_axis(0.95)
    freq = 2100 * np.exp(-1.5 * t) + 25 * np.sin(2 * np.pi * 7 * t)
    tone = np.sin(2 * np.pi * np.cumsum(freq) / SR)
    return tone * np.minimum(t / 0.03, 1) * np.minimum((0.95 - t) / 0.08, 1) * 0.7


def floor_crash():
    bits = [(ring([f, f * 1.51, f * 2.3], 0.14, 38), 0.6, s)
            for f, s in ((820, 0.13), (1130, 0.22), (690, 0.29), (980, 0.35))]
    return clip(mix((hit(1.0, 0.85), 1.0, 0), (noise(0.5, 150, 3500) * decay(0.5, 9), 0.6, 0), *bits), 2.2)


# --- Stingers ----------------------------------------------------------------------

def riser(dur, f0, f1):
    t = t_axis(dur)
    freq = f0 * (f1 / f0) ** (t / dur)
    return bandlimited_saw(np.cumsum(freq) / SR, f1) * (t / dur) ** 1.5


def ring_out_stinger():
    return clip(mix((hit(1.0, 0.8), 0.9, 0), (stab([50, 57, 62, 65], 0.5, 5), 0.9, 0.05),
                    (stab([51, 58, 63, 66], 0.35, 7), 0.8, 0.27), (stab([53, 60, 65, 69, 72], 1.0, 3), 1.0, 0.42),
                    (noise(0.9, 4000, 14000) * decay(0.9, 5), 0.35, 0.42)), 1.6)


def round_start():
    return clip(mix((riser(0.3, 200, 900), 0.5, 0), (hit(0.8, 1.0), 0.8, 0.3),
                    (stab([57, 60, 64, 69], 0.6, 5), 1.0, 0.3)), 1.5)


def round_win():
    return clip(mix((tune([69, 72, 76], 0.09), 0.9, 0), (stab([69, 73, 76, 81], 0.7, 4), 0.9, 0.28)), 1.4)


def match_win():
    line = tune([64, 64, 64, 69, None, 67, 69, 73], 0.115, 0.26)
    return clip(mix((line, 0.8, 0), (stab([57, 64, 69, 73], 0.35, 6), 0.7, 0.345),
                    (stab([57, 64, 69, 73, 76, 81], 1.3, 2.6), 1.0, 0.93),
                    (noise(1.0, 5000, 14000) * decay(1.0, 4), 0.3, 0.93)), 1.5)


def match_lose():
    line = [(sweep(note(m) * 1.02, note(m) * 0.96, 0.3, "saw") * decay(0.3, 5, 0.01), 0.7, i * 0.24)
            for i, m in enumerate([64, 63, 62])]
    return clip(mix(*line, (sweep(note(61), note(49), 1.0, "saw", 3) * decay(1.0, 2.5, 0.01), 0.8, 0.72)), 1.4)


def alarm():
    one = mix((sweep(520, 980, 0.3, "square", 1.5), 0.5, 0), (sweep(260, 490, 0.3, "saw", 1.5), 0.5, 0))
    one *= np.minimum(1, np.minimum(t_axis(0.3) / 0.01, (0.3 - t_axis(0.3)) / 0.03))
    return clip(mix((one, 0.8, 0), (one, 0.8, 0.36), (one, 0.8, 0.72), (hit(1, 0.8), 0.9, 1.08)), 1.6)


# --- Music -------------------------------------------------------------------------

def kick():
    return clip(sweep(170, 46, 0.28, curve=9) * decay(0.28, 11), 2.4)


def snare():
    return clip(mix((noise(0.2, 900, 9000) * decay(0.2, 20), 0.8, 0),
                    (sweep(330, 180, 0.12) * decay(0.12, 25), 0.7, 0)), 1.8)


def hat(is_open=False):
    d = 0.18 if is_open else 0.05
    return noise(d, 7000, 16000) * decay(d, 18 if is_open else 75)


def bass_note(midi, dur):
    f = note(midi)
    x = mix((sweep(f * 1.02, f, dur, "square"), 0.55, 0), (sweep(f, f, dur), 0.7, 0))
    return clip(x * decay(dur, 3.5, 0.004) * np.minimum(1, (dur - t_axis(dur)) / 0.012), 1.8)


def song(bpm, bars, swing, kicks, snares, ghosts, bassline, chords, stabs, lead):
    """Renders a loop on a 16-step grid. Note tails wrap around to the start, so it is seamless.

    bassline: per bar, {step: (semitones above root, length in steps)}; chords: per bar (root, notes).
    lead: per bar, {step: midi}. Bars cycle through whatever lists are shorter than the song.
    """
    step = 60.0 / bpm / 4
    total = int(round(bars * 16 * step * SR))
    out = np.zeros(total)

    def put(x, bar, s, gain):
        at = (bar * 16 + s + (swing if s % 2 else 0.0)) * step
        idx = (int(at * SR) + np.arange(len(x))) % total
        np.add.at(out, idx, x * gain)

    k, sn, hc, ho = kick(), snare(), hat(), hat(True)
    for bar in range(bars):
        fill = bar % 4 == 3
        for s in kicks[bar % len(kicks)]:
            put(k, bar, s, 0.95)
        for s in snares:
            put(sn, bar, s, 0.7)
        for s in ghosts:
            put(sn, bar, s, 0.2)
        if fill:
            for i, s in enumerate((13, 14, 15)):
                put(sn, bar, s, 0.35 + 0.12 * i)
        for s in range(0, 16, 1 if bar >= bars // 2 else 2):
            put(ho if s % 8 == 6 else hc, bar, s, 0.28 if s % 4 == 2 else 0.17)
        root, chord = chords[bar % len(chords)]
        for s, (semi, length) in bassline[bar % len(bassline)].items():
            put(bass_note(root + semi, length * step), bar, s, 0.62)
        for s in stabs[bar % len(stabs)]:
            put(stab(chord, 0.2, 15), bar, s, 0.3)
        if bar >= bars // 2:  # the hook joins halfway
            for s, m in lead[bar % len(lead)].items():
                put(pluck(m, 0.24, "square", 9), bar, s, 0.26)
    return clip(out, 1.25)


def music_menu():
    """110 bpm, laid-back strut in D minor."""
    return song(
        110, 8, 0.22,
        kicks=[[0, 7, 10], [0, 3, 10]], snares=[4, 12], ghosts=[9],
        bassline=[{0: (0, 2), 3: (0, 1), 6: (12, 1), 7: (10, 1), 10: (7, 2), 14: (10, 1)},
                  {0: (0, 2), 3: (0, 1), 6: (7, 1), 8: (5, 2), 11: (3, 1), 14: (-2, 2)}],
        chords=[(38, [62, 65, 69, 72]), (38, [62, 65, 69, 72]), (43, [62, 65, 67, 71]), (36, [60, 64, 67, 70])],
        stabs=[[2, 5], [2, 11], [2, 5], [2, 5, 10]],
        lead=[{0: 74, 3: 77, 6: 74, 8: 72, 11: 69}, {2: 69, 4: 72, 7: 74}, {0: 79, 3: 77, 6: 74, 10: 77}, {0: 76, 3: 72, 6: 70, 8: 67}])


def music_battle():
    """128 bpm, driving breakbeat in E minor."""
    return song(
        128, 8, 0.06,
        kicks=[[0, 2, 10, 11], [0, 6, 10]], snares=[4, 12], ghosts=[7, 9, 15],
        bassline=[{0: (0, 1), 2: (0, 1), 3: (12, 1), 6: (0, 1), 8: (10, 1), 10: (12, 1), 11: (7, 1), 14: (10, 1)},
                  {0: (0, 1), 2: (0, 1), 5: (3, 1), 6: (5, 1), 7: (6, 1), 8: (7, 2), 11: (10, 1), 13: (12, 1), 14: (10, 1)}],
        chords=[(40, [64, 67, 71, 74]), (40, [64, 67, 71, 74]), (36, [64, 67, 72, 76]), (38, [66, 69, 74, 78])],
        stabs=[[0, 3, 6], [4, 7, 10], [0, 3, 6], [0, 3, 6, 10, 12]],
        lead=[{0: 76, 2: 79, 3: 81, 6: 79, 8: 76, 11: 74}, {0: 76, 3: 74, 6: 71, 10: 74, 12: 76},
              {0: 79, 2: 81, 3: 83, 6: 81, 8: 79, 11: 76}, {0: 78, 3: 81, 6: 86, 10: 85, 12: 81}])


# --- The list: file name -> recipe ---------------------------------------------------

SOUNDS = {
    **{f"sfx/hit_light_{i+1}": (lambda p=p: hit(0.12, p)) for i, p in enumerate((1.25, 1.4, 1.12))},
    **{f"sfx/hit_medium_{i+1}": (lambda p=p: hit(0.5, p)) for i, p in enumerate((1.0, 1.1, 0.9))},
    **{f"sfx/hit_heavy_{i+1}": (lambda p=p: hit(1.0, p)) for i, p in enumerate((0.85, 0.94, 0.76))},
    **{f"sfx/hit_tip_{i+1}": (lambda p=p: hit_tip(p)) for i, p in enumerate((1.0, 1.12))},
    **{f"sfx/hit_prop_{i+1}": (lambda p=p: hit_prop(p)) for i, p in enumerate((1.0, 1.3))},
    **{f"sfx/launch_whoosh_{i+1}": (lambda p=p: whoosh(p)) for i, p in enumerate((1.0, 1.25))},
    "sfx/charge_loop": charge_loop,
    "sfx/charge_tick": lambda: ring([1900, 2900], 0.05, 90),
    "sfx/reposition_pick": lambda: clip(sweep(260, 780, 0.13, "tri", 2) * decay(0.13, 14), 1.8),
    "sfx/reposition_drop": lambda: clip(mix((sweep(520, 170, 0.12, "tri") * decay(0.12, 18), 0.7, 0), (hit(0.3, 0.9), 0.9, 0.05)), 1.6),
    "sfx/ring_out_stinger": ring_out_stinger,
    "sfx/rescue_boing": boing,
    "sfx/fall_whistle": fall_whistle,
    "sfx/floor_crash": floor_crash,
    "sfx/turn_start": lambda: tune([76, 83], 0.07, 0.2),
    "sfx/round_start": round_start,
    "sfx/round_win": round_win,
    "sfx/match_win": match_win,
    "sfx/match_lose": match_lose,
    "sfx/sudden_death_alarm": alarm,
    "sfx/countdown_beep": lambda: pluck(81, 0.16, "square", 12),
    "sfx/ui_click": lambda: clip(mix((ring([1200, 1900], 0.05, 70), 0.9, 0), (sweep(420, 200, 0.05) * decay(0.05, 40), 0.8, 0)), 1.6),
    "sfx/ui_confirm": lambda: tune([72, 79, 84], 0.05, 0.16, speed=13),
    "sfx/ui_back": lambda: tune([76, 69], 0.06, 0.14, speed=14),
    "sfx/ui_error": lambda: tune([51, 50], 0.1, 0.16, "saw", 8),
    "sfx/coin": lambda: tune([83, 88], 0.065, 0.32, speed=9),
    "sfx/unlock": lambda: clip(mix((tune([67, 71, 74, 79, 83], 0.07, 0.25), 0.8, 0), (stab([67, 74, 79, 83], 0.9, 3.5), 0.8, 0.36)), 1.4),
    "music/music_menu": music_menu,
    "music/music_battle": music_battle,
}
LOOPS = ("sfx/charge_loop", "music/music_menu", "music/music_battle")


def save(name, x):
    x = np.asarray(x, dtype=float)
    if name not in LOOPS:  # short fade so nothing ends on a click
        n = min(len(x), int(0.008 * SR))
        x[-n:] *= np.linspace(1, 0, n)
    peak = 0.75 if name in LOOPS else 0.92
    x = x / max(np.max(np.abs(x)), 1e-9) * peak
    path = OUT / f"{name}.wav"
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    print(f"{name:28s} {len(x) / SR:6.2f}s {path.stat().st_size / 1024:8.0f} KB")


if __name__ == "__main__":
    wanted = tuple(sys.argv[1:])
    for sound_name, recipe in SOUNDS.items():
        if not wanted or sound_name.split("/")[1].startswith(wanted):
            save(sound_name, recipe())
