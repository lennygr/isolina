"""PNG/GIF previews of pixel frames (for authoring only)."""
from __future__ import annotations

from PIL import Image, ImageDraw

BGS = [(0, 0, 0, 255), (253, 232, 240, 255), (40, 40, 48, 255)]


def to_image(canvas, palette, scale=10, bg=(0, 0, 0, 255)):
    pal = {sym: tuple(int(hexa[i:i + 2], 16) for i in (0, 2, 4, 6)) for sym, hexa in palette}
    img = Image.new("RGBA", (canvas.w * scale, canvas.h * scale), bg)
    d = ImageDraw.Draw(img)
    for y, row in enumerate(canvas.px):
        for x, ch in enumerate(row):
            if ch == ".":
                continue
            d.rectangle([x * scale, y * scale, x * scale + scale - 1, y * scale + scale - 1], fill=pal[ch])
    return img


def save_sheet(frames: dict, path: str, palette, scale=10):
    names = list(frames)
    w = frames[names[0]].w * scale
    h = frames[names[0]].h * scale
    sheet = Image.new("RGBA", (len(names) * (w + 8), len(BGS) * (h + 8)), (120, 120, 120, 255))
    for i, n in enumerate(names):
        for j, bg in enumerate(BGS):
            sheet.paste(to_image(frames[n], palette, scale, bg), (i * (w + 8), j * (h + 8)))
    sheet.save(path)
