#!/usr/bin/env python3
"""Synthesize clean Chinese pentatonic BGM & UI/alchemy SFX WAVs (no external quota used)."""
import math
import random
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
AUDIO_DIR = ROOT / "assets" / "audio"
SR = 22050  # Compact, crisp, and standard PCM WAV


def write_wav(path: Path, samples):
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        buf = bytearray(len(samples) * 2)
        for i, s in enumerate(samples):
            v = max(-1.0, min(1.0, s))
            struct.pack_into("<h", buf, i * 2, int(v * 32767))
        wf.writeframes(bytes(buf))


def synth_guzheng_note(freq, dur, amp=0.35):
    n = int(SR * dur)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        env = math.exp(-t * 3.8) * min(1.0, t / 0.008)
        # Plucked string harmonics with warm decay
        v = (
            1.0 * math.sin(2 * math.pi * freq * t)
            + 0.45 * math.sin(2 * math.pi * freq * 2 * t) * math.exp(-t * 2.5)
            + 0.18 * math.sin(2 * math.pi * freq * 3 * t) * math.exp(-t * 5.0)
        )
        out[i] = v * env * amp
    return out


def synth_xiao_note(freq, dur, amp=0.22):
    n = int(SR * dur)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        attack = min(1.0, t / 0.18)
        release = min(1.0, (dur - t) / 0.22)
        env = attack * max(0.0, release)
        vib = 1.0 + 0.003 * math.sin(2 * math.pi * 5.2 * t)
        v = math.sin(2 * math.pi * freq * vib * t) + 0.15 * math.sin(2 * math.pi * freq * 2 * vib * t)
        out[i] = v * env * amp
    return out


def make_bgm(filename, tempo_s, melody_notes, pad_freqs):
    total_dur = len(melody_notes) * tempo_s
    n = int(SR * total_dur)
    buf = [0.0] * n
    # Soft xiao drone pad
    for pf in pad_freqs:
        xiao = synth_xiao_note(pf, total_dur, 0.07)
        for i in range(min(n, len(xiao))):
            buf[i] += xiao[i]
    # Pentatonic guzheng notes
    for idx, freq in enumerate(melody_notes):
        if freq <= 0:
            continue
        start = int(idx * tempo_s * SR)
        note = synth_guzheng_note(freq, tempo_s * 1.9, 0.26)
        for j, v in enumerate(note):
            pos = (start + j) % n  # wrap around for seamless loop
            buf[pos] += v
    # Soft limiter & loop crossfade edges
    fade = int(0.05 * SR)
    for i in range(fade):
        k = i / fade
        buf[i] *= k
        buf[n - 1 - i] *= k
    write_wav(AUDIO_DIR / filename, buf)


def make_sfx():
    # 1. click: crisp wood tap
    n = int(SR * 0.08)
    write_wav(AUDIO_DIR / "sfx_click.wav", [
        math.sin(2 * math.pi * (920 - 400 * (i / SR / 0.08)) * (i / SR)) * math.exp(-(i / SR) * 55) * 0.45
        for i in range(n)
    ])

    # 2. ding: bronze cauldron chime
    n = int(SR * 0.9)
    write_wav(AUDIO_DIR / "sfx_ding.wav", [
        (math.sin(2 * math.pi * 528 * (i / SR)) + 0.5 * math.sin(2 * math.pi * 1056 * (i / SR)) * math.exp(-(i / SR) * 4))
        * math.exp(-(i / SR) * 3.5) * min(1.0, (i / SR) / 0.004) * 0.45
        for i in range(n)
    ])

    # 3. bellows: filtered air whoosh
    random.seed(42)
    n = int(SR * 0.35)
    lp = 0.0
    bellows = []
    for i in range(n):
        t = i / SR
        env = math.sin(math.pi * t / 0.35)
        noise = random.uniform(-1, 1)
        lp = lp * 0.88 + noise * 0.12
        bellows.append(lp * env * 0.65)
    write_wav(AUDIO_DIR / "sfx_bellows.wav", bellows)

    # 4. fire: warm crackle
    n = int(SR * 0.4)
    fire = []
    lp = 0.0
    for i in range(n):
        t = i / SR
        pop = 0.7 if random.random() < 0.015 else 0.0
        lp = lp * 0.92 + random.uniform(-0.3, 0.3) * 0.08
        fire.append((lp + pop * math.sin(2 * math.pi * 1400 * t)) * math.sin(math.pi * t / 0.4) * 0.45)
    write_wav(AUDIO_DIR / "sfx_fire.wav", fire)

    # 5. success: ascending pentatonic chime (C5 E5 G5 A5 C6)
    notes = [523.25, 659.25, 783.99, 880.0, 1046.5]
    n = int(SR * 1.4)
    buf = [0.0] * n
    for idx, f in enumerate(notes):
        st = int(idx * 0.14 * SR)
        seg = synth_guzheng_note(f, 0.75, 0.32)
        for j, v in enumerate(seg):
            if st + j < n:
                buf[st + j] += v
    write_wav(AUDIO_DIR / "sfx_success.wav", buf)

    # 6. fail: dull low thud
    n = int(SR * 0.45)
    write_wav(AUDIO_DIR / "sfx_fail.wav", [
        (math.sin(2 * math.pi * (160 - 90 * (i / SR / 0.45)) * (i / SR)) + 0.15 * random.uniform(-1, 1))
        * math.exp(-(i / SR) * 7.5) * 0.55
        for i in range(n)
    ])

    # 7. thunder: deep rumble + crack
    n = int(SR * 0.85)
    lp = 0.0
    th = []
    for i in range(n):
        t = i / SR
        crack = math.exp(-t * 28) * random.uniform(-1, 1) * 0.7
        lp = lp * 0.96 + random.uniform(-1, 1) * 0.04
        rumble = lp * math.exp(-t * 2.5) * 1.6
        th.append((crack + rumble) * 0.55)
    write_wav(AUDIO_DIR / "sfx_thunder.wav", th)

    # 8. cat: gentle purr-meow chirp
    n = int(SR * 0.42)
    cat = []
    for i in range(n):
        t = i / SR
        f = 540 + 220 * math.sin(math.pi * t / 0.42)
        env = math.sin(math.pi * t / 0.42) ** 0.8
        cat.append((math.sin(2 * math.pi * f * t) + 0.25 * math.sin(4 * math.pi * f * t)) * env * 0.32)
    write_wav(AUDIO_DIR / "sfx_cat.wav", cat)

    # 9. breakthrough: grand bell + ascending chord
    n = int(SR * 1.6)
    buf = [0.0] * n
    for idx, f in enumerate([261.63, 329.63, 392.0, 523.25, 659.25]):
        st = int(idx * 0.10 * SR)
        seg = synth_guzheng_note(f, 1.1, 0.28)
        for j, v in enumerate(seg):
            if st + j < n:
                buf[st + j] += v
    write_wav(AUDIO_DIR / "sfx_breakthrough.wav", buf)


def main():
    # Pentatonic scale frequencies (C D E G A)
    C4, D4, E4, G4, A4 = 261.63, 293.66, 329.63, 392.00, 440.00
    C5, D5, E5, G5, A5 = 523.25, 587.33, 659.25, 783.99, 880.00

    make_bgm("bgm_room.wav", 0.55,
             [E4, G4, A4, C5, A4, G4, E4, 0, D4, E4, G4, E4, D4, C4, D4, 0],
             [C4 * 0.5, G4 * 0.5])
    make_bgm("bgm_garden.wav", 0.48,
             [C5, A4, G4, E4, G4, A4, C5, D5, E5, D5, C5, A4, G4, E4, G4, 0],
             [C4, G4])
    make_bgm("bgm_travel.wav", 0.52,
             [A4, C5, D5, E5, D5, C5, A4, G4, E4, G4, A4, C5, A4, G4, E4, 0],
             [A4 * 0.5, E4])
    make_sfx()
    print(f"Generated 3 BGM + 9 SFX WAVs in {AUDIO_DIR}")


if __name__ == "__main__":
    main()
