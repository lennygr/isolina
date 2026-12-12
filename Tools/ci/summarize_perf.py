#!/usr/bin/env python3
"""Summarises the widget's `perf` log lines (Widgets/WidgetPerf.swift).

Usage: summarize_perf.py widget-perf.txt > widget-perf.md
The first output line is a one-line verdict for the CI README.
"""
from __future__ import annotations

import re
import statistics
import sys

LINE = re.compile(r"render slot=(\S+) clip=(\S+) style=(\S+) fps=(\d+) frames=(\d+) unique=(\d+) "
                  r"ms=([\d.]+) footprintMB=([\d.]+) peakMB=([\d.]+)")


def main() -> None:
    rows = []
    with open(sys.argv[1], encoding="utf-8", errors="replace") as f:
        for line in f:
            m = LINE.search(line)
            if m:
                slot, clip, style, fps, frames, unique, ms, mb, peak = m.groups()
                rows.append((style, clip, int(fps), int(frames), int(unique), float(ms), float(mb), float(peak)))
    if not rows:
        print("widget: no perf lines (the widget did not render, or the log was not collected)")
        return
    print(f"widget: {len(rows)} renders, max {max(r[5] for r in rows):.1f} ms, "
          f"footprint max {max(r[6] for r in rows):.1f} MB (peak {max(r[7] for r in rows):.1f} MB)")
    print()
    print("| style | clip | fps | frames | unique | renders | ms median | ms max | MB max | peak MB |")
    print("|---|---|---|---|---|---|---|---|---|---|")
    groups: dict[tuple, list] = {}
    for r in rows:
        groups.setdefault((r[0], r[1], r[2], r[3], r[4]), []).append(r)
    for key in sorted(groups):
        g = groups[key]
        ms = [r[5] for r in g]
        print(f"| {key[0]} | {key[1]} | {key[2]} | {key[3]} | {key[4]} | {len(g)} | {statistics.median(ms):.1f} | "
              f"{max(ms):.1f} | {max(r[6] for r in g):.1f} | {max(r[7] for r in g):.1f} |")


if __name__ == "__main__":
    main()
