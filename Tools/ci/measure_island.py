#!/usr/bin/env python3
"""Measures the Dynamic Island in simulator screenshots (PNG, any size).

The island is the pure black pill at the top centre of the screen. Prints one
JSON object per file: screen size and island rect, in pixels. With
`--crop DIR`, also saves the top band of each screenshot (island included) as
DIR/<name>-top.png. Standard library only (runs on the CI runner as is)."""
import os
import json
import struct
import sys
import zlib


def read_png(path):
    data = open(path, "rb").read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG")
    pos, idat, w = 8, [], None
    while pos < len(data):
        length, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b"IHDR":
            w, h, depth, ctype, _, _, interlace = struct.unpack(">IIBBBBB", body)
            if depth != 8 or ctype not in (2, 6) or interlace:
                raise ValueError(f"unsupported PNG: depth {depth} type {ctype} interlace {interlace}")
            bpp = 3 if ctype == 2 else 4
        elif kind == b"IDAT":
            idat.append(body)
        elif kind == b"IEND":
            break
    raw = zlib.decompress(b"".join(idat))
    stride = w * bpp
    rows, prev = [], bytearray(stride)
    for y in range(h):
        f = raw[y * (stride + 1)]
        line = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a = line[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            if f == 1:
                line[i] = (line[i] + a) & 255
            elif f == 2:
                line[i] = (line[i] + b) & 255
            elif f == 3:
                line[i] = (line[i] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(line)
        prev = line
    return w, h, bpp, rows


def write_png(path, w, h, bpp, rows):
    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
    ctype = 2 if bpp == 3 else 6
    raw = b"".join(b"\x00" + bytes(row) for row in rows[:h])
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, ctype, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


def measure(path, crop_dir=None):
    w, h, bpp, rows = read_png(path)
    if crop_dir:
        name = os.path.splitext(os.path.basename(path))[0]
        write_png(os.path.join(crop_dir, name + "-top.png"), w, min(h, h // 7), bpp, rows)

    def black(x, y):
        p = rows[y][x * bpp:x * bpp + 3]
        return max(p) <= 12

    cx = w // 2
    limit = h // 8
    y0 = next((y for y in range(limit) if black(cx, y)), None)
    if y0 is None:
        return {"file": path, "screen": [w, h], "island": None}
    y1 = y0
    while y1 + 1 < limit and black(cx, y1 + 1):
        y1 += 1
    ym = (y0 + y1) // 2
    x0 = cx
    while x0 > 0 and black(x0 - 1, ym):
        x0 -= 1
    x1 = cx
    while x1 + 1 < w and black(x1 + 1, ym):
        x1 += 1
    # With content inside the island (a compact activity) the run from the
    # centre stops at the first sprite: also report the outermost black pixels
    # of the row (sprites are never pure black, the wallpaper rarely is).
    blacks = [x for x in range(w) if black(x, ym)]
    return {"file": path, "screen": [w, h],
            "island": {"x": x0, "y": y0, "width": x1 - x0 + 1, "height": y1 - y0 + 1},
            "row_extent": {"x": blacks[0], "width": blacks[-1] - blacks[0] + 1}}


if __name__ == "__main__":
    args = sys.argv[1:]
    crop = None
    if args[:1] == ["--crop"]:
        crop, args = args[1], args[2:]
        os.makedirs(crop, exist_ok=True)
    for arg in args:
        try:
            print(json.dumps(measure(arg, crop)))
        except Exception as error:  # keep measuring the other files
            print(json.dumps({"file": arg, "error": str(error)}))
