#!/usr/bin/env python3
"""Prints the UDID of an available iPhone simulator on the newest iOS runtime."""
import json
import re
import subprocess
import sys

data = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))
best = None
for runtime, devices in data.get("devices", {}).items():
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not m:
        continue
    version = (int(m.group(1)), int(m.group(2)))
    for d in devices:
        if not d.get("isAvailable", True) or not d.get("name", "").startswith("iPhone"):
            continue
        score = (version, "Pro" in d["name"], d["name"])
        if best is None or score > best[0]:
            best = (score, d["udid"], d["name"], runtime)
if best is None:
    sys.exit("no iPhone simulator available")
print(f"{best[2]} ({best[3]})", file=sys.stderr)
print(best[1])
