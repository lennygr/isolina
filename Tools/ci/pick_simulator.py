#!/usr/bin/env python3
"""Prints the UDID of an iPhone simulator on the newest iOS runtime.

--device-type T  create a simulator of type T (e.g. iPhone-17-Pro) on the
                 newest iOS runtime that supports it (some runtimes serve a
                 single model); if that fails, fall back to the best existing
                 iPhone (newest iOS, "Pro" preferred).
--strict         with --device-type: no fallback, exit 1 instead."""
import json
import re
import subprocess
import sys

TYPE_PREFIX = "com.apple.CoreSimulator.SimDeviceType."


def simctl_json(*args):
    return json.loads(subprocess.check_output(["xcrun", "simctl", "list", *args, "-j"]))


def ios_runtimes():
    found = []
    for r in simctl_json("runtimes").get("runtimes", []):
        if r.get("platform") != "iOS" or not r.get("isAvailable", True):
            continue
        version = tuple(int(x) for x in re.findall(r"\d+", r.get("version", "0")))
        types = {t.get("identifier") for t in r.get("supportedDeviceTypes", [])}
        found.append((version, r["identifier"], types))
    return sorted(found, reverse=True)


def create(device_type):
    identifier = device_type if device_type.startswith(TYPE_PREFIX) else TYPE_PREFIX + device_type
    errors = []
    for version, runtime, types in ios_runtimes():
        if types and identifier not in types:
            continue
        name = f"Isolina {identifier[len(TYPE_PREFIX):]}"
        try:
            udid = subprocess.check_output(["xcrun", "simctl", "create", name, identifier, runtime],
                                           stderr=subprocess.PIPE).decode().strip()
        except subprocess.CalledProcessError as error:
            errors.append(f"{runtime}: {error.stderr.decode(errors='replace').strip()[-200:]}")
            continue
        if udid:
            print(f"created {name} ({runtime})", file=sys.stderr)
            return udid
    raise RuntimeError(f"no iOS runtime can host {identifier}: {errors}")


def best_existing():
    data = simctl_json("devices", "available")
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
    return best[1]


if __name__ == "__main__":
    args = sys.argv[1:]
    if args[:1] == ["--device-type"] and len(args) > 1:
        try:
            print(create(args[1]))
        except Exception as error:
            print(f"cannot create {args[1]}: {error}", file=sys.stderr)
            if "--strict" in args:
                sys.exit(1)
            print(best_existing())
    else:
        print(best_existing())
