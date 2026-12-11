#!/usr/bin/env python3
"""Synthesises the soft "plin" played when the pet comes back to the island.

    python3 Tools/audio/make_plin.py   # standard library only
"""
from __future__ import annotations

import math
import os
import struct
import wave

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "App", "Resources", "isolina-plin.wav")
RATE = 44_100


def note(freq: float, start: float, length: float, t: float) -> float:
    if t < start:
        return 0.0
    dt = t - start
    if dt > length:
        return 0.0
    attack = min(1.0, dt / 0.006)
    env = attack * math.exp(-dt * 7.5)
    # A bell: fundamental + a soft octave + a touch of the fifth above.
    return env * (math.sin(2 * math.pi * freq * dt) + 0.35 * math.sin(4 * math.pi * freq * dt)
                  + 0.12 * math.sin(6 * math.pi * freq * dt))


def main() -> None:
    duration = 0.9
    frames = bytearray()
    for i in range(int(RATE * duration)):
        t = i / RATE
        v = note(1318.5, 0.0, 0.8, t) + 0.8 * note(1975.5, 0.11, 0.78, t)
        frames += struct.pack("<h", max(-32767, min(32767, int(v * 0.22 * 32767))))
    with wave.open(OUT, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(bytes(frames))
    print("wrote", os.path.normpath(OUT), len(frames), "bytes")


if __name__ == "__main__":
    main()
