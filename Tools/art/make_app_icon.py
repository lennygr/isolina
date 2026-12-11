#!/usr/bin/env python3
"""Draws the app icon (1024x1024, opaque) from Nuvola's pixel art.

    python3 Tools/art/make_app_icon.py   # needs Pillow
"""
from __future__ import annotations

import os
import sys

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import nuvola  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "App", "Resources", "Assets.xcassets", "AppIcon.appiconset", "AppIcon.png")
S = 1024


def hex_rgba(h: str) -> tuple[int, int, int, int]:
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4, 6))  # type: ignore[return-value]


def sparkle(draw: ImageDraw.ImageDraw, cx: float, cy: float, r: float, color: tuple) -> None:
    w = r * 0.28
    draw.polygon([(cx, cy - r), (cx + w, cy - w), (cx + r, cy), (cx + w, cy + w),
                  (cx, cy + r), (cx - w, cy + w), (cx - r, cy), (cx - w, cy - w)], fill=color)


def main() -> None:
    top, bottom = (255, 220, 235), (228, 214, 255)
    img = Image.new("RGBA", (S, S))
    px = img.load()
    for y in range(S):
        t = y / (S - 1)
        c = tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,)
        for x in range(S):
            px[x, y] = c
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((170, 260, 854, 944), fill=(255, 255, 255, 170))
    img = Image.alpha_composite(img, glow.filter(ImageFilter.GaussianBlur(70)))

    draw = ImageDraw.Draw(img)
    # The Dynamic Island the pet lives in.
    draw.rounded_rectangle((322, 70, 702, 180), radius=55, fill=(0, 0, 0, 255))
    draw.ellipse((612, 106, 650, 144), fill=(38, 38, 46, 255))

    # Nuvola, crisp pixels.
    rows = nuvola.frames()["idle_a"].rows()
    palette = {s: hex_rgba(h) for s, h in nuvola.PALETTE}
    sprite = Image.new("RGBA", (len(rows[0]), len(rows)), (0, 0, 0, 0))
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != ".":
                sprite.putpixel((x, y), palette[ch])
    box = sprite.getbbox()
    sprite = sprite.crop(box)
    scale = 25
    big = sprite.resize((sprite.width * scale, sprite.height * scale), Image.NEAREST)
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).ellipse((262, 880, 762, 960), fill=(120, 80, 150, 70))
    img = Image.alpha_composite(img, shadow.filter(ImageFilter.GaussianBlur(14)))
    x0 = (S - big.width) // 2
    y0 = 930 - big.height
    img.alpha_composite(big, (x0, y0))

    draw = ImageDraw.Draw(img)
    sparkle(draw, 175, 300, 46, (255, 226, 138, 255))
    sparkle(draw, 860, 420, 34, (255, 255, 255, 255))
    sparkle(draw, 830, 250, 22, (255, 182, 210, 255))
    sparkle(draw, 140, 520, 20, (255, 255, 255, 255))

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.convert("RGB").save(OUT, optimize=True)
    print("wrote", os.path.normpath(OUT), img.size, "sprite bbox", box)


if __name__ == "__main__":
    main()
