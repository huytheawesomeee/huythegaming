#!/usr/bin/env python3
"""Generates the placeholder sound effects in audio/.

Simple synthesized tones, so the game has feedback before real sound is made.
Replace the WAV files with final audio later; the game looks them up by name.

Usage:
    python3 scripts/make_sounds.py
Requires only the standard library.
"""

import math
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "audio"
RATE = 22050


def tone_sequence(notes, note_length, decay=6.0, volume=0.35):
    """notes: list of (frequency_hz, relative_length). Each note decays exponentially."""
    samples = []
    for freq, length in notes:
        count = int(RATE * note_length * length)
        for i in range(count):
            t = i / RATE
            envelope = math.exp(-decay * t / note_length)
            samples.append(volume * envelope * math.sin(2 * math.pi * freq * t))
    return samples


def sweep(start_hz, end_hz, seconds, volume=0.35):
    samples = []
    count = int(RATE * seconds)
    phase = 0.0
    for i in range(count):
        progress = i / count
        freq = start_hz + (end_hz - start_hz) * progress
        phase += 2 * math.pi * freq / RATE
        envelope = (1 - progress) ** 2
        samples.append(volume * envelope * math.sin(phase))
    return samples


def write_wav(path, samples):
    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(RATE)
        frames = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s)) * 32767)) for s in samples)
        wav.writeframes(frames)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    sounds = {
        # Short click for buying a generator.
        "buy.wav": tone_sequence([(880, 1.0)], 0.12, decay=10.0),
        # Two rising notes for an upgrade.
        "upgrade.wav": tone_sequence([(660, 1.0), (990, 1.0)], 0.1, decay=8.0),
        # Bright arpeggio for a milestone.
        "milestone.wav": tone_sequence([(523, 1.0), (659, 1.0), (784, 1.0), (1047, 1.6)], 0.11, decay=5.0),
        # Falling sweep for a collapse into a black hole.
        "collapse.wav": sweep(600, 60, 1.2, volume=0.4),
    }
    for name, samples in sounds.items():
        write_wav(OUT / name, samples)
        print(f"wrote {OUT / name} ({len(samples) / RATE:.2f} s)")


if __name__ == "__main__":
    main()
