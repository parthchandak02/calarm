#!/usr/bin/env python3
"""Generate CALarm's bundled alarm sounds, so every one is original and MIT like the repo.

Writes each sound twice from the same samples:

  Calarm/calarm-<id>.caf                        iOS: AlarmKit `.named("calarm-<id>.caf")`
  android/app/src/main/res/raw/calarm_<id>.wav  Android: R.raw.calarm_<id>

iOS plays custom alert sounds through the system sound facility: linear PCM in an aiff, wav
or caf file, under 30 seconds, in the main bundle or Library/Sounds
(https://developer.apple.com/documentation/usernotifications/unnotificationsound). AlarmKit
custom sounds are reported to work from a bundled .caf and not from Library/Sounds (see
RESEARCH.md § Alarm sound and vibration), so the iOS copies are .caf in the bundle, laid out
like calarm-silence.caf: 16-bit little-endian linear PCM, mono. The CAF container is written
here by hand; `afconvert` is not needed.

Every sound is 44.1 kHz 16-bit mono, 12-16 s, peaks at -1 dBFS, and loops without a click:
the pattern repeats a whole number of times, and any tail that runs past the end wraps
round to the start. Pure standard library (math, struct, wave), deterministic output.

    python3 scripts/generate-alarm-sounds.py
"""

import math
import os
import struct
import wave

RATE = 44_100
PEAK = 0.89  # -1 dBFS
RAMP = 0.005  # seconds of fade at each tone edge, so tones do not click

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IOS_DIR = os.path.join(ROOT, "Calarm")
ANDROID_DIR = os.path.join(ROOT, "android", "app", "src", "main", "res", "raw")


def frames(seconds):
    return int(round(seconds * RATE))


def edge(i, n):
    """Linear fade in and out over RAMP at both ends of an n-sample tone."""
    ramp = frames(RAMP)
    k = min(i, n - 1 - i)
    return k / ramp if k < ramp else 1.0


def add(buf, start, samples):
    """Mix samples into buf from start, wrapping past the end so the loop is seamless."""
    n = len(buf)
    for i, s in enumerate(samples):
        buf[(start + i) % n] += s


def tone(freq, seconds, partials=((1, 1.0),)):
    n = frames(seconds)
    w = [2 * math.pi * freq * h / RATE for h, _ in partials]
    return [edge(i, n) * sum(a * math.sin(wh * i) for wh, (_, a) in zip(w, partials)) for i in range(n)]


def square(freq, seconds, top_hz=7_000):
    """A band-limited square wave: odd harmonics up to top_hz, so it is harsh without aliasing."""
    odd = [h for h in range(1, int(top_hz / freq) + 1, 2)]
    return tone(freq, seconds, tuple((h, 1.0 / h) for h in odd))


def beacon():
    """Rising two-tone: a low note, a high note, a pause."""
    period = 1.0
    buf = [0.0] * frames(period * 15)
    rich = ((1, 1.0), (2, 0.35), (3, 0.2))
    low, high = tone(659.25, 0.3, rich), tone(987.77, 0.3, rich)
    for k in range(15):
        add(buf, frames(k * period), low)
        add(buf, frames(k * period + 0.32), high)
    return buf


def klaxon():
    """Harsh square pulse, like a buzzer."""
    period = 0.6
    buf = [0.0] * frames(period * 25)
    pulse = square(415.3, 0.38)
    for k in range(25):
        add(buf, frames(k * period), pulse)
    return buf


def bell(freq, seconds):
    """Struck bell: inharmonic partials, the higher ones dying faster."""
    partials = ((1.0, 1.0, 1.6), (2.0, 0.6, 2.4), (2.76, 0.45, 3.4), (5.4, 0.25, 5.0), (8.93, 0.12, 7.0))
    n = frames(seconds)
    attack = frames(0.004)
    out = []
    for i in range(n):
        t = i / RATE
        s = sum(a * math.exp(-d * t) * math.sin(2 * math.pi * freq * r * t) for r, a, d in partials)
        out.append(s * min(1.0, i / attack))
    return out


def chime():
    """Three descending bell strikes, then a rest."""
    period = 2.4
    buf = [0.0] * frames(period * 6)
    strikes = [(0.0, bell(1318.5, 2.4)), (0.45, bell(1046.5, 2.4)), (0.9, bell(783.99, 2.4))]
    for k in range(6):
        for offset, samples in strikes:
            add(buf, frames(k * period + offset), samples)
    return buf


def pulse():
    """Fast beeps: four quick ones, a short gap."""
    period = 0.9
    buf = [0.0] * frames(period * 16)
    beep = tone(1046.5, 0.07, ((1, 1.0), (3, 0.25)))
    for k in range(16):
        for b in range(4):
            add(buf, frames(k * period + b * 0.12), beep)
    return buf


def sweep(f0, f1, seconds):
    """Exponential sweep from f0 to f1, phase-continuous."""
    n = frames(seconds)
    out, phase = [], 0.0
    for i in range(n):
        f = f0 * (f1 / f0) ** (i / n)
        phase += 2 * math.pi * f / RATE
        out.append(edge(i, n) * (math.sin(phase) + 0.3 * math.sin(2 * phase) + 0.15 * math.sin(3 * phase)))
    return out


def rise():
    """A siren-like sweep upward, a short gap, again."""
    period = 1.75
    buf = [0.0] * frames(period * 8)
    up = sweep(440.0, 1320.0, 1.5)
    for k in range(8):
        add(buf, frames(k * period), up)
    return buf


SOUNDS = {
    "beacon": beacon,
    "klaxon": klaxon,
    "chime": chime,
    "pulse": pulse,
    "rise": rise,
}


def pcm16(samples):
    peak = max(abs(s) for s in samples) or 1.0
    scale = PEAK * 32767 / peak
    return [max(-32768, min(32767, int(round(s * scale)))) for s in samples]


def write_wav(path, ints):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(struct.pack("<%dh" % len(ints), *ints))


def write_caf(path, ints):
    """Core Audio Format: big-endian chunk headers; samples little-endian, flagged as such."""
    data = struct.pack("<%dh" % len(ints), *ints)
    k_little_endian = 2
    desc = struct.pack(">d4sIIIII", float(RATE), b"lpcm", k_little_endian, 2, 1, 1, 16)
    with open(path, "wb") as f:
        f.write(b"caff" + struct.pack(">HH", 1, 0))
        f.write(b"desc" + struct.pack(">q", len(desc)) + desc)
        f.write(b"data" + struct.pack(">q", 4 + len(data)) + struct.pack(">I", 0) + data)


def main():
    os.makedirs(ANDROID_DIR, exist_ok=True)
    for sound_id, make in SOUNDS.items():
        ints = pcm16(make())
        seconds = len(ints) / RATE
        assert 10 <= seconds < 30, (sound_id, seconds)
        write_caf(os.path.join(IOS_DIR, "calarm-%s.caf" % sound_id), ints)
        write_wav(os.path.join(ANDROID_DIR, "calarm_%s.wav" % sound_id), ints)
        print("%-7s %.1f s" % (sound_id, seconds))


if __name__ == "__main__":
    main()
