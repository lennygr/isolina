#!/usr/bin/env python3
"""Measures how often the frame-rate probe changes in a screen recording.

Input: a recording of the simulator (`xcrun simctl io <udid> recordVideo`)
taken while the compact Dynamic Island shows the probe of
`Widgets/FpsProbeViews.swift`:
* leading: a stopwatch with tenths (white text);
* trailing: five pure-colour cells. Red is masked by the stopwatch tenths;
  green, cyan, yellow and magenta by whole-second timers started a quarter of
  a second apart.

The video is resampled at 60 samples per second. For each cell the script
records when it appears or disappears, for the text when its pixels change.

Output in --out:
* fps.json: changes per second of each signal, and for the quarter cells the
  phase of their changes inside the second (0, 0.25, 0.5, 0.75 if the system
  honours fractions of a second; all equal if it does not);
* band.mp4: the top of the screen at full resolution, to look at by eye;
* strip.png: 30 consecutive samples (half a second) of the island.

Needs imageio-ffmpeg (bundles ffmpeg), numpy and Pillow.
Usage: measure_fps.py VIDEO --out DIR
"""
from __future__ import annotations

import argparse
import json
import math
import os
import subprocess

import imageio_ffmpeg
import numpy as np
from PIL import Image

RATE = 60          # samples per second
BAND = 300         # top band of the screen, in pixels (island + margin)
HI, LO = 170, 90   # colour thresholds
COLORS = {
    "red": lambda r, g, b: (r > HI) & (g < LO) & (b < LO),
    "green": lambda r, g, b: (g > HI) & (r < LO) & (b < LO),
    "cyan": lambda r, g, b: (g > HI) & (b > HI) & (r < LO),
    "yellow": lambda r, g, b: (r > HI) & (g > HI) & (b < LO),
    "magenta": lambda r, g, b: (r > HI) & (b > HI) & (g < LO),
}
QUARTERS = ["green", "cyan", "yellow", "magenta"]
MIN_PIXELS = 20    # a visible cell covers ~150 pixels


def video_size(path: str) -> tuple[int, int, float]:
    gen = imageio_ffmpeg.read_frames(path)
    meta = next(gen)
    gen.close()
    w, h = meta["size"]
    return int(w), int(h), float(meta.get("duration") or 0)


def samples(path: str, w: int, band: int, from_second: float = 0):
    """Top band of every sample, as an RGB array."""
    gen = imageio_ffmpeg.read_frames(
        path, input_params=["-ss", f"{from_second:.3f}"] if from_second else None,
        output_params=["-vf", f"crop={w}:{band}:0:0,fps={RATE}"])
    next(gen)
    for raw in gen:
        yield np.frombuffer(raw, dtype=np.uint8).reshape(band, w, 3)


def island_box(frame: np.ndarray) -> tuple[int, int, int, int] | None:
    """Black pill around the top centre: (x0, x1, y0, y1)."""
    h, w, _ = frame.shape
    black = frame.max(axis=2) < 16
    cx = w // 2
    col = black[:, cx]
    ys = np.nonzero(col[: h // 2 + 60])[0]
    if len(ys) < 20:
        return None
    y0, y1 = int(ys.min()), int(ys.max())
    row = black[y0 + 6]
    if not row[cx]:
        return None
    x0 = cx
    while x0 > 0 and row[x0 - 1]:
        x0 -= 1
    x1 = cx
    while x1 < w - 1 and row[x1 + 1]:
        x1 += 1
    return x0, x1, y0, y1


def transitions(states: list[bool], start: int, end: int) -> list[int]:
    return [i for i in range(max(start, 1), end) if states[i] != states[i - 1]]


def phase(times: list[float]) -> float | None:
    """Circular mean of the times inside the second."""
    if not times:
        return None
    s = sum(math.sin(2 * math.pi * t) for t in times)
    c = sum(math.cos(2 * math.pi * t) for t in times)
    return round((math.atan2(s, c) / (2 * math.pi)) % 1, 3) % 1


def encode_band(ffmpeg: str, path: str, w: int, band: int, out: str) -> None:
    for codec in (["-c:v", "libx264", "-crf", "20", "-pix_fmt", "yuv420p"], ["-c:v", "mpeg4", "-q:v", "3"]):
        cmd = [ffmpeg, "-y", "-loglevel", "error", "-i", path, "-vf", f"crop={w}:{band}:0:0", *codec, out]
        if subprocess.run(cmd).returncode == 0:
            return


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)

    w, h, duration = video_size(args.video)
    band = min(BAND, h)
    encode_band(imageio_ffmpeg.get_ffmpeg_exe(), args.video, w, band, os.path.join(args.out, "band.mp4"))

    counts: dict[str, list[int]] = {c: [] for c in COLORS}
    text_changes: list[int] = []
    prev_text = None
    box = None
    for i, frame in enumerate(samples(args.video, w, band)):
        r = frame[:, :, 0].astype(np.int16)
        g = frame[:, :, 1].astype(np.int16)
        b = frame[:, :, 2].astype(np.int16)
        for name, test in COLORS.items():
            counts[name].append(int(test(r, g, b).sum()))
        found = island_box(frame)
        if found and (box is None or found[1] - found[0] >= box[1] - box[0] - 4):
            box = found
        text = None
        if found:
            x0, x1, y0, y1 = found
            left = frame[y0 + 4:y1 - 4, x0 + 4:(x0 + x1) // 2]
            text = left.min(axis=2) > 160
            if prev_text is not None and prev_text.shape == text.shape and (prev_text ^ text).sum() > 3:
                text_changes.append(i)
        prev_text = text
    n = len(counts["red"])
    visible = {c: [v >= MIN_PIXELS for v in counts[c]] for c in COLORS}
    # Window: while the probe is on screen (any colour seen), minus a margin.
    seen = [i for i in range(n) if any(visible[c][i] for c in COLORS) or (i in text_changes)]
    start = (seen[0] + RATE) if seen else 0
    end = (seen[-1] - RATE // 2) if seen else n
    span = max(end - start, 1) / RATE

    report: dict[str, object] = {
        "video": {"width": w, "height": h, "duration": duration, "samples": n, "rate": RATE},
        "window": {"start": round(start / RATE, 2), "end": round(end / RATE, 2), "seconds": round(span, 2)},
        "island": box,
        "signals": {},
    }
    for name in COLORS:
        t = transitions(visible[name], start, end)
        times = [i / RATE for i in t]
        report["signals"][name] = {
            "changes_per_second": round(len(t) / span, 2),
            "visible_share": round(sum(visible[name][start:end]) / max(end - start, 1), 2),
            "phase": phase(times),
            "first_changes": [round(x, 3) for x in times[:24]],
        }
    tc = [i for i in text_changes if start <= i < end]
    report["signals"]["stopwatch_text"] = {
        "changes_per_second": round(len(tc) / span, 2),
        "first_changes": [round(i / RATE, 3) for i in tc[:40]],
    }
    phases = [report["signals"][c]["phase"] for c in QUARTERS]
    if all(p is not None for p in phases):
        report["quarter_phase_offsets"] = [round((p - phases[0]) % 1, 3) for p in phases]
    with open(os.path.join(args.out, "fps.json"), "w") as f:
        json.dump(report, f, indent=2)
    print(json.dumps(report, indent=2))

    # Half a second from the middle of the window.
    pieces = []
    for frame in samples(args.video, w, band, from_second=(start + end) / 2 / RATE):
        pieces.append(frame)
        if len(pieces) == 30:
            break
    if box and pieces:
        x0, x1, y0, y1 = box
        tiles = [Image.fromarray(np.ascontiguousarray(p[max(y0 - 4, 0):y1 + 4, max(x0 - 4, 0):x1 + 4])) for p in pieces]
        tw, th = tiles[0].size
        sheet = Image.new("RGB", (tw, th * len(tiles)), (40, 40, 40))
        for k, tile in enumerate(tiles):
            sheet.paste(tile, (0, k * th))
        sheet.save(os.path.join(args.out, "strip.png"))


if __name__ == "__main__":
    main()
