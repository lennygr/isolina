#!/usr/bin/env python3
"""Summarises the widget's `perf` log lines (Widgets/WidgetPerf.swift).

Usage: summarize_perf.py [--budget MB] widget-perf.txt > widget-perf.md
The first output line is a one-line verdict for the CI README. With
`--budget`, exits with 1 when the widget's memory peak goes over it (or when
there are no measurements).
"""
from __future__ import annotations

import re
import statistics
import sys

LINE = re.compile(r"render slot=(\S+) clip=(\S+) style=(\S+) fps=(\d+) frames=(\d+) unique=(\d+) "
                  r"ms=([\d.]+) footprintMB=([\d.]+) peakMB=([\d.]+)")
# A moment after the last render: the peak then includes SwiftUI's drawing.
AFTER = re.compile(r"after footprintMB=([\d.]+) peakMB=([\d.]+)")
PID = re.compile(r"IsolinaWidgets\[(\d+)")
PET = re.compile(r" pet=(\S+)")


def main() -> int:
    args = sys.argv[1:]
    budget = None
    if args[:1] == ["--budget"]:
        budget = float(args[1])
        args = args[2:]
    rows = []
    after = []
    # Widget process -> [first style/clip, renders, footprint max, peak max]
    processes: dict[str, list] = {}
    pets: dict[str, set] = {}
    with open(args[0], encoding="utf-8", errors="replace") as f:
        for line in f:
            p = PID.search(line)
            pid = p.group(1) if p else "?"
            m = LINE.search(line)
            if m:
                slot, clip, style, fps, frames, unique, ms, mb, peak = m.groups()
                rows.append((style, clip, int(fps), int(frames), int(unique), float(ms), float(mb), float(peak)))
                proc = processes.setdefault(pid, [f"{style} {clip}", 0, 0.0, 0.0])
                proc[1] += 1
                proc[2] = max(proc[2], float(mb))
                proc[3] = max(proc[3], float(peak))
                pet = PET.search(line)
                pets.setdefault(pid, set()).add(pet.group(1) if pet else "?")
                continue
            m = AFTER.search(line)
            if m:
                after.append((float(m.group(1)), float(m.group(2))))
                if pid in processes:
                    processes[pid][2] = max(processes[pid][2], float(m.group(1)))
                    processes[pid][3] = max(processes[pid][3], float(m.group(2)))
    if not rows:
        print("widget: no perf lines (the widget did not render, or the log was not collected)")
        return 1 if budget is not None else 0
    peak = max([r[7] for r in rows] + [a[1] for a in after])
    verdict = ""
    # The budget is for one pet per widget process: a process that also drew
    # another pet (the app's first launch in CI can show the saved pet before
    # the test's) is listed below but not judged.
    mixed = [pid for pid, s in pets.items() if len(s) > 1]
    judged = [v[3] for pid, v in processes.items() if pid not in mixed]
    if budget is not None:
        judged_peak = max(judged) if judged else peak
        verdict = f", budget {budget:.0f} MB: {'OK' if judged_peak <= budget else 'OVER'}"
        if mixed:
            verdict += f" (one-pet processes: peak {judged_peak:.1f} MB; not judged, more than one pet: {', '.join(mixed)})"
        peak_for_exit = judged_peak
    print(f"widget: {len(rows)} renders, max {max(r[5] for r in rows):.1f} ms, "
          f"footprint max {max(r[6] for r in rows):.1f} MB (peak {peak:.1f} MB){verdict}")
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
    if after:
        print()
        print(f"After the renders ({len(after)}): footprint max {max(a[0] for a in after):.1f} MB, "
              f"peak max {max(a[1] for a in after):.1f} MB")
    print()
    print("| widget process | first drawing | renders | footprint max MB | peak MB |")
    print("|---|---|---|---|---|")
    for pid, (first, count, mb, peak_mb) in processes.items():
        print(f"| {pid} | {first} | {count} | {mb:.1f} | {peak_mb:.1f} |")
    return 1 if budget is not None and peak_for_exit > budget else 0


if __name__ == "__main__":
    sys.exit(main())
