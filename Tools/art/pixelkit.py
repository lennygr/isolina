"""Tiny pixel-art toolkit used to author the built-in pets.

The art is authored procedurally (shapes + automatic 1px outlines) and then
exported as text grids into Swift source, so that the iOS code only has to
decode palette-indexed grids. Run `python3 Tools/art/make_builtin_pets.py`.
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field

TRANSPARENT = "."


@dataclass
class Canvas:
    w: int
    h: int
    px: list[list[str]] = field(default_factory=list)

    def __post_init__(self) -> None:
        if not self.px:
            self.px = [[TRANSPARENT] * self.w for _ in range(self.h)]

    def copy(self) -> "Canvas":
        return Canvas(self.w, self.h, [row[:] for row in self.px])

    def get(self, x: int, y: int) -> str:
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.px[y][x]
        return TRANSPARENT

    def set(self, x: int, y: int, c: str) -> None:
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[y][x] = c

    def paint(self, mask: set[tuple[int, int]], c: str) -> None:
        for x, y in mask:
            self.set(x, y, c)

    def stamp(self, rows: list[str], x0: int, y0: int) -> None:
        """Paints a small hand-drawn glyph; '.' and ' ' are transparent."""
        for dy, row in enumerate(rows):
            for dx, c in enumerate(row):
                if c not in (".", " "):
                    self.set(x0 + dx, y0 + dy, c)

    def shifted(self, dx: int, dy: int) -> "Canvas":
        out = Canvas(self.w, self.h)
        for y in range(self.h):
            for x in range(self.w):
                c = self.px[y][x]
                if c != TRANSPARENT:
                    out.set(x + dx, y + dy, c)
        return out

    def rows(self) -> list[str]:
        return ["".join(r) for r in self.px]


# ---------------------------------------------------------------- shapes

def ellipse(cx: float, cy: float, rx: float, ry: float) -> set[tuple[int, int]]:
    out = set()
    for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
        for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
            dx = (x + 0.5 - cx) / rx
            dy = (y + 0.5 - cy) / ry
            if dx * dx + dy * dy <= 1.0:
                out.add((x, y))
    return out


def polygon(pts: list[tuple[float, float]]) -> set[tuple[int, int]]:
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    out = set()
    for y in range(int(min(ys)) - 1, int(max(ys)) + 2):
        for x in range(int(min(xs)) - 1, int(max(xs)) + 2):
            if _inside(x + 0.5, y + 0.5, pts):
                out.add((x, y))
    return out


def _inside(x: float, y: float, pts: list[tuple[float, float]]) -> bool:
    inside = False
    n = len(pts)
    j = n - 1
    for i in range(n):
        xi, yi = pts[i]
        xj, yj = pts[j]
        if (yi > y) != (yj > y):
            xc = (xj - xi) * (y - yi) / (yj - yi) + xi
            if x < xc:
                inside = not inside
        j = i
    return inside


def thick_path(pts: list[tuple[float, float]], r: float) -> set[tuple[int, int]]:
    """Union of discs along a polyline (for tails)."""
    out: set[tuple[int, int]] = set()
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        steps = max(1, int(math.hypot(x1 - x0, y1 - y0) * 3))
        for i in range(steps + 1):
            t = i / steps
            out |= ellipse(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, r, r)
    return out


def ring(mask: set[tuple[int, int]]) -> set[tuple[int, int]]:
    """Outer 1px outline (4-neighbourhood) of a mask."""
    out = set()
    for x, y in mask:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            p = (x + dx, y + dy)
            if p not in mask:
                out.add(p)
    return out


def part(c: Canvas, mask: set[tuple[int, int]], fill: str, outline: str = "o") -> None:
    """Draws a part with its own outer outline on top of what is there."""
    c.paint(ring(mask), outline)
    c.paint(mask, fill)


def shade_bottom(c: Canvas, mask: set[tuple[int, int]], fill: str, shade: str, depth: int = 2) -> None:
    """Shades the lowest `depth` pixels of every column of a mask."""
    cols: dict[int, list[int]] = {}
    for x, y in mask:
        cols.setdefault(x, []).append(y)
    for x, ys in cols.items():
        for y in sorted(ys)[-depth:]:
            if c.get(x, y) == fill:
                c.set(x, y, shade)


def bbox(c: Canvas) -> tuple[int, int, int, int]:
    xs, ys = [], []
    for y in range(c.h):
        for x in range(c.w):
            if c.px[y][x] != TRANSPARENT:
                xs.append(x)
                ys.append(y)
    return min(xs), min(ys), max(xs) - min(xs) + 1, max(ys) - min(ys) + 1
