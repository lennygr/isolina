#!/usr/bin/env python3
"""Summary of the memory lab: per variant, the widget process's lifetime peak
(logged by MemLab a few seconds after drawing) and the drawing cost."""
import re
import sys
from collections import defaultdict

lab = defaultdict(list)
renders = defaultdict(list)
mixed = []
steps = []
for line in open(sys.argv[1], errors="replace"):
    m = re.search(r"lab-step variant=(\S+) footprintMB=([\d.]+) peakMB=([\d.]+)", line)
    if m:
        steps.append(f"{line[11:23]} {m.group(1)} footprint {m.group(2)} peak {m.group(3)}")
        continue
    if "lab-mixed" in line:
        mixed.append(line.strip()[-80:])
        continue
    m = re.search(r"lab variant=(\S+) startMB=([\d.]+) footprintMB=([\d.]+) peakMB=([\d.]+)", line)
    if m:
        lab[m.group(1)].append((float(m.group(2)), float(m.group(3)), float(m.group(4))))
        continue
    m = re.search(r"render slot=(\S+) clip=(\S+) style=(\S+) fps=(\d+) frames=(\d+) unique=(\d+) ms=([\d.]+)"
                  r" footprintMB=([\d.]+) peakMB=([\d.]+) lab=(\S+)", line)
    if m:
        renders[m.group(10)].append(m.groups())

print("# Memory lab\n")
print("| variant | samples | start MB | footprint MB | peak MB (min / max) | renders | clip | fps | frames |")
print("|---|---|---|---|---|---|---|---|---|")
for variant, rows in lab.items():
    peaks = [r[2] for r in rows]
    r = renders.get(variant, [])
    clip = r[0][1] if r else "-"
    fps = r[0][3] if r else "-"
    frames = r[0][4] if r else "-"
    print(f"| {variant} | {len(rows)} | {min(x[0] for x in rows):.1f} | {max(x[1] for x in rows):.1f} "
          f"| {min(peaks):.1f} / {max(peaks):.1f} | {len(r)} | {clip} | {fps} | {frames} |")
missing = [v for v in renders if v not in lab]
if missing:
    print("\nRendered but never reported (process killed or suspended?):", ", ".join(missing))
if mixed:
    print("\nProcesses that drew two variants (their peak mixes both):")
    for m in mixed:
        print("-", m)
if steps:
    print("\nSequences (one process, several updates):")
    for s in steps:
        print("-", s)
