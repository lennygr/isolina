"""Pet rig (Fase 2): pets built from parts, animations generated from poses.

Prototype and reference for the Swift rig in `Packages/PetCore/Sources/PetCore/Rig`.
Every shape uses integer geometry in sub-pixel units (1/8 px), so the Swift
port draws exactly the same pixels; `make_rig_goldens.py` writes reference
frames that the Swift tests compare against.

Coordinates: a 32x32 frame, x to the right, y down. A pixel (x, y) is inside a
shape when its centre (8x+4, 8y+4) is.
"""
from __future__ import annotations

from dataclasses import dataclass, field, replace

SU = 8
W = H = 32

# ------------------------------------------------------------------ palette slots

CLEAR, OUT, FUR, FURS, SEC, SECS, ACC, BLUSH, EYE, SHINE, NOSE = range(11)
FEAT, FEATS, ITEM, ITEMS, HEART, SPARK, ZZZ, FOOD, FOODS = range(11, 20)
SLOTS = 20


def mix(a: int, b: int, num: int, den: int) -> int:
    """Mixes two 0xRRGGBB colours: num/den of b. Integer, like the Swift port."""
    out = 0
    for shift in (16, 8, 0):
        ca = (a >> shift) & 0xFF
        cb = (b >> shift) & 0xFF
        out |= ((ca * (den - num) + cb * num) // den) << shift
    return out


# ------------------------------------------------------------------ grid and shapes

class Grid:
    def __init__(self, w: int = W, h: int = H) -> None:
        self.w, self.h = w, h
        self.px = [0] * (w * h)

    def copy(self) -> "Grid":
        g = Grid(self.w, self.h)
        g.px = self.px[:]
        return g

    def get(self, x: int, y: int) -> int:
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.px[y * self.w + x]
        return 0

    def set(self, x: int, y: int, c: int) -> None:
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[y * self.w + x] = c

    def paint(self, mask: set, c: int) -> None:
        for x, y in mask:
            self.set(x, y, c)

    def paint_where(self, mask: set, c: int, only: tuple[int, ...]) -> None:
        for x, y in mask:
            if self.get(x, y) in only:
                self.set(x, y, c)

    def stamp(self, rows: list[str], x0: int, y0: int, table: dict[str, int]) -> None:
        for dy, row in enumerate(rows):
            for dx, ch in enumerate(row):
                if ch in table:
                    self.set(x0 + dx, y0 + dy, table[ch])

    def shifted(self, dx: int, dy: int) -> "Grid":
        g = Grid(self.w, self.h)
        for y in range(self.h):
            for x in range(self.w):
                c = self.px[y * self.w + x]
                if c:
                    g.set(x + dx, y + dy, c)
        return g

    def mirrored(self) -> "Grid":
        g = Grid(self.w, self.h)
        for y in range(self.h):
            for x in range(self.w):
                g.set(self.w - 1 - x, y, self.px[y * self.w + x])
        return g


def _span(lo: int, hi: int) -> range:
    """Pixels whose centres may fall in [lo, hi] sub-units."""
    return range(lo // SU - 1, hi // SU + 2)


def ellipse(cx: int, cy: int, rx: int, ry: int) -> set:
    out = set()
    lim = rx * rx * ry * ry
    for y in _span(cy - ry, cy + ry):
        for x in _span(cx - rx, cx + rx):
            dx = x * SU + 4 - cx
            dy = y * SU + 4 - cy
            if dx * dx * ry * ry + dy * dy * rx * rx <= lim:
                out.add((x, y))
    return out


def rect(x0: int, y0: int, x1: int, y1: int) -> set:
    """Pixels with centres in [x0, x1) x [y0, y1) sub-units."""
    out = set()
    for y in _span(y0, y1):
        for x in _span(x0, x1):
            px, py = x * SU + 4, y * SU + 4
            if x0 <= px < x1 and y0 <= py < y1:
                out.add((x, y))
    return out


def polygon(pts: list[tuple[int, int]]) -> set:
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    out = set()
    for y in _span(min(ys), max(ys)):
        for x in _span(min(xs), max(xs)):
            if _inside(x * SU + 4, y * SU + 4, pts):
                out.add((x, y))
    return out


def _inside(px: int, py: int, pts: list[tuple[int, int]]) -> bool:
    inside = False
    n = len(pts)
    j = n - 1
    for i in range(n):
        xi, yi = pts[i]
        xj, yj = pts[j]
        if (yi > py) != (yj > py):
            d = yj - yi
            lhs = (px - xi) * d
            rhs = (xj - xi) * (py - yi)
            if (d > 0 and lhs < rhs) or (d < 0 and lhs > rhs):
                inside = not inside
        j = i
    return inside


def capsule(pts: list[tuple[int, int]], r: int) -> set:
    """Pixels within r of a polyline."""
    out = set()
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    for y in _span(min(ys) - r, max(ys) + r):
        for x in _span(min(xs) - r, max(xs) + r):
            px, py = x * SU + 4, y * SU + 4
            for (ax, ay), (bx, by) in zip(pts, pts[1:]):
                if _near(px, py, ax, ay, bx, by, r):
                    out.add((x, y))
                    break
    return out


def _near(px: int, py: int, ax: int, ay: int, bx: int, by: int, r: int) -> bool:
    abx, aby = bx - ax, by - ay
    apx, apy = px - ax, py - ay
    ab2 = abx * abx + aby * aby
    dot = apx * abx + apy * aby
    if ab2 == 0 or dot <= 0:
        return apx * apx + apy * apy <= r * r
    if dot >= ab2:
        bpx, bpy = px - bx, py - by
        return bpx * bpx + bpy * bpy <= r * r
    return (apx * apx + apy * apy) * ab2 - dot * dot <= r * r * ab2


def ring(mask: set) -> set:
    """Outer 1px outline (4-neighbourhood)."""
    out = set()
    for x, y in mask:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            p = (x + dx, y + dy)
            if p not in mask:
                out.add(p)
    return out


def part(g: Grid, mask: set, fill: int, outline: int = OUT) -> None:
    """Draws a part with its own outer outline on top of what is there."""
    g.paint(ring(mask), outline)
    g.paint(mask, fill)


def shade_bottom(g: Grid, mask: set, fill: int, shade: int, depth: int = 1) -> None:
    cols: dict[int, list[int]] = {}
    for x, y in mask:
        cols.setdefault(x, []).append(y)
    for x, ys in cols.items():
        for y in sorted(ys)[-depth:]:
            if g.get(x, y) == fill:
                g.set(x, y, shade)


def bottom_of(mask: set) -> int:
    return max(y for _, y in mask)


def mirror_pts(pts: list[tuple[int, int]], cx: int = 128) -> list[tuple[int, int]]:
    return [(2 * cx - x, y) for x, y in pts]


# ------------------------------------------------------------------ recipe

BODIES = ("round", "chubby", "slim", "egg", "ghost", "blob", "long")
EARS = ("none", "cat", "fox", "bunny", "bear", "mouse", "puppy", "unicorn", "dragon", "frog", "lop")
TAILS = ("none", "cat", "puff", "fluffy", "dragon", "curl")
EYES = ("sparkle", "dot", "big", "oval")
CHEEKS = ("none", "blush", "round", "heart", "jowls")
MOUTHS = ("cat", "smile", "beak", "fang", "wide", "tiny")
PATTERNS = ("plain", "belly", "spots", "stripes", "mask", "socks", "patch", "mane")
WINGS = ("none", "dragon", "angel")
ACCESSORIES = ("bow", "cap", "crown", "heartGlasses", "scarf", "headphones")
FOODS_BY_SPECIES = {"cat": "fish", "penguin": "fish", "bunny": "carrot", "hamster": "seed",
                    "dog": "cookie", "bear": "cookie", "redPanda": "berry", "frog": "berry",
                    "unicorn": "cookie", "dragon": "berry", "ghost": "cookie", "mochi": "berry"}


@dataclass(frozen=True)
class Recipe:
    name: str
    species: str
    body: str = "round"
    ears: str = "cat"
    tail: str = "cat"
    eyes: str = "sparkle"
    cheeks: str = "blush"
    mouth: str = "cat"
    pattern: str = "plain"
    wings: str = "none"
    fur: int = 0xFFF8F3
    secondary: int = 0xFFFFFF
    accent: int = 0xFFB8CD
    eye: int = 0x3A2A4C
    feature: int = 0xFFD36E
    accessories: tuple[str, ...] = ()
    item: int = 0xC9A8F8

    def palette(self) -> list[int]:
        """0xRRGGBBAA per slot."""
        outline = mix(mix(self.fur, 0x2E1F3A, 3, 4), self.eye, 1, 4)
        rgb = [0] * SLOTS
        rgb[OUT] = outline
        rgb[FUR] = self.fur
        rgb[FURS] = mix(self.fur, outline, 1, 6)
        rgb[SEC] = self.secondary
        rgb[SECS] = mix(self.secondary, outline, 1, 6)
        rgb[ACC] = self.accent
        rgb[BLUSH] = mix(self.accent, 0xFF5C93, 1, 2)
        rgb[EYE] = self.eye
        rgb[SHINE] = 0xFFFFFF
        rgb[NOSE] = 0xEA6F92
        rgb[FEAT] = self.feature
        rgb[FEATS] = mix(self.feature, outline, 1, 4)
        rgb[ITEM] = self.item
        rgb[ITEMS] = mix(self.item, outline, 1, 4)
        rgb[HEART] = 0xFF6FA0
        rgb[SPARK] = 0xFFE28A
        rgb[ZZZ] = 0xA9D8FF
        rgb[FOOD] = 0xFFB570
        rgb[FOODS] = 0xE07B5A
        out = [(c << 8) | 0xFF for c in rgb]
        out[CLEAR] = 0
        return out


# ------------------------------------------------------------------ pose

@dataclass(frozen=True)
class Pose:
    dy: int = 0              # whole pet, pixels (negative = up)
    dx: int = 0
    head_dx: int = 0         # head relative to body, pixels
    head_dy: int = 0
    squash: int = 0          # body: +1 wider and lower, -1 taller
    eyes: str = "open"       # open, closed, happy, sleepy, half, wink, heart
    mouth: str = ""          # "" = recipe mouth; open, chomp, yawn, smile
    ears: str = "normal"     # normal, perk, droop, twitch
    tail: int = 0            # tail sway phase 0..2
    paws: str = "down"       # down, up, left, right, wave1, wave2, run1, run2, hold
    fx: tuple = ()           # (glyph, x, y)
    lying: bool = False      # sleep pose


# ------------------------------------------------------------------ body geometry (sub-units)

@dataclass(frozen=True)
class Frame:
    hx: int
    hy: int
    hrx: int
    hry: int
    bx: int
    by: int
    brx: int
    bry: int


def geometry(r: Recipe, p: Pose) -> Frame:
    ox, oy = p.dx * SU, p.dy * SU
    hx, hy = 128 + ox + p.head_dx * SU, 108 + oy + p.head_dy * SU
    hrx, hry = 85, 63
    bx, by = 128 + ox, 205 + oy
    brx, bry = 50, 37
    if r.body == "chubby":
        hrx, hry, brx, bry, by = 87, 64, 62, 40, 204 + oy
    elif r.body == "slim":
        hrx, hry, brx, bry = 82, 62, 44, 38
    elif r.body == "egg":
        hry, hy, brx, bry, by = 66, 112 + oy + p.head_dy * SU, 72, 52, 192 + oy
    elif r.body == "ghost":
        hrx, hry, by, brx, bry = 84, 70, 196 + oy, 70, 44
    elif r.body == "blob":
        hrx, hry, hy, brx, bry, by = 96, 72, 150 + oy + p.head_dy * SU, 96, 40, 196 + oy
    elif r.body == "long":
        hrx, hry, brx, bry, by = 83, 62, 98, 30, 212 + oy
    if p.squash > 0:
        brx += 4
        bry -= 4
        by += 4
    elif p.squash < 0:
        brx -= 3
        bry += 5
        by -= 5
        hy -= 6
    return Frame(hx, hy, hrx, hry, bx, by, brx, bry)


# ------------------------------------------------------------------ glyphs (stamps)

GLYPH_TABLE = {"o": OUT, "e": EYE, "l": SHINE, "h": HEART, "y": SPARK, "z": ZZZ, "c": BLUSH,
               "n": NOSE, "w": FUR, "s": FURS, "f": FEAT, "F": FEATS, "i": ITEM, "I": ITEMS,
               "k": FOOD, "K": FOODS, "a": ACC, "b": SEC, "B": SECS, "g": SHINE, "N": NOSE}

EYE_SHAPES = {
    "sparkle": ["lee", "eee", "eee"],
    "dot": ["ee", "ee"],
    "big": ["lee", "eee", "eee", "eee"],
    "oval": ["le", "ee", "ee"],
}
EYE_STATES = {
    "closed": ["...", "...", "eee"],
    "happy": ["...", ".e.", "e.e"],
    "sleepy": ["...", "eee", ".e."],
    "half": ["...", "eee", "eee"],
    "heart": ["h.h", "hhh", ".h."],
}

HEART_S = ["hh.hh", "hhhhh", ".hhh.", "..h.."]
HEART_XS = ["h.h", "hhh", ".h."]
SPARK_S = [".y.", "yyy", ".y."]
SPARK_L = ["..y..", "..y..", "yyyyy", "..y..", "..y.."]
Z_S = ["zzzz", "...z", "..z.", ".z..", "zzzz"]
Z_L = ["zzzzz", "...z.", "..z..", ".z...", "zzzzz"]
NOTE = ["..zz", "..zz", "..z.", "zzz.", "zz.."]
DUST = [".ll.", "llll"]
SWEAT = [".z", "zz"]
FX = {"heart": HEART_S, "heart_xs": HEART_XS, "spark": SPARK_S, "spark_l": SPARK_L, "z_s": Z_S,
      "z_l": Z_L, "note": NOTE, "dust": DUST, "sweat": SWEAT}

# Food held while eating: drawn with an outline of its own.
FOOD_GLYPHS = {
    "fish": [".ii..i", "iiiiii", "ilii.i", ".ii..."],
    "carrot": ["...ff", "..kf.", ".kk..", "kK...", "k...."],
    "seed": [".k.", "kKk", "kkk", ".k."],
    "cookie": [".kk.", "kKkk", "kkKk", ".kk."],
    "berry": [".ff.", "kkkk", "kKkk", ".kk."],
}


# ------------------------------------------------------------------ drawing

def lift(r: Recipe) -> int:
    """Pixels the whole pet moves down to make room for tall ears."""
    return 1 if r.ears in ("bunny", "unicorn") else 0


def draw(r: Recipe, p: Pose) -> Grid:
    p = replace(p, dy=p.dy + lift(r))
    g = Grid()
    f = geometry(r, p)
    draw_wings(g, r, p, f)
    draw_tail(g, r, p, f)
    draw_body(g, r, p, f)
    hanging = r.ears in ("puppy", "lop")
    if not hanging:
        draw_ears(g, r, p, f)
    draw_head(g, r, p, f)
    if r.cheeks == "jowls":
        for side in (-1, 1):
            part(g, ellipse(f.hx + side * 44, f.hy + 40, 24, 16), FUR)
    if hanging:
        draw_ears(g, r, p, f)
    draw_face(g, r, p, f)
    draw_arms(g, r, p, f)
    draw_accessories(g, r, p, f)
    for name, x, y in p.fx:
        if name in FOOD_GLYPHS:
            stamp_outlined(g, FOOD_GLYPHS[name], x, y)
        else:
            g.stamp(FX[name], x, y, GLYPH_TABLE)
    return g


def stamp_outlined(g: Grid, rows: list[str], x0: int, y0: int) -> None:
    cells = {(x0 + dx, y0 + dy) for dy, row in enumerate(rows) for dx, ch in enumerate(row) if ch != "."}
    g.paint(ring(cells), OUT)
    g.stamp(rows, x0, y0, GLYPH_TABLE)


def draw_wings(g: Grid, r: Recipe, p: Pose, f: Frame) -> None:
    if r.wings == "none":
        return
    flap = -8 if p.paws in ("up", "run1", "wave1") else 0
    for side in (-1, 1):
        if r.wings == "dragon":
            pts = [(f.bx + side * 30, f.by - 30), (f.bx + side * 78, f.by - 66 + flap),
                   (f.bx + side * 86, f.by - 30 + flap), (f.bx + side * 70, f.by - 22),
                   (f.bx + side * 62, f.by - 8)]
            m = polygon(pts)
            part(g, m, FEAT)
            ribs = capsule([(f.bx + side * 40, f.by - 28), (f.bx + side * 76, f.by - 56 + flap)], 1)
            g.paint_where(ribs, FEATS, (FEAT,))
        else:
            m = ellipse(f.bx + side * 64, f.by - 34 + flap, 30, 20) | ellipse(f.bx + side * 50, f.by - 18, 22, 14)
            part(g, m, SHINE)
            shade_bottom(g, m, SHINE, ZZZ, 1)


def draw_tail(g: Grid, r: Recipe, p: Pose, f: Frame) -> None:
    bx, by = f.bx, f.by
    sway = (0, 6, 12)[p.tail % 3]
    if r.tail == "cat":
        pts = [(bx + 36, by + 19), (bx + 68, by + 15), (bx + 84, by - 5),
               (bx + 86 + sway // 2, by - 33), (bx + 78 + sway, by - 49)]
        m = capsule(pts, 10)
        part(g, m, FUR)
        top = min(y for _, y in m)
        g.paint_where({q for q in m if q[1] <= top + 1}, SEC if r.pattern != "plain" else ACC, (FUR,))
    elif r.tail == "puff":
        m = ellipse(bx + 50, by + 14 - sway // 3, 13, 12)
        part(g, m, SEC)
    elif r.tail == "fluffy":
        pts = [(bx + 30, by + 22), (bx + 70, by + 16), (bx + 92, by - 10), (bx + 92 + sway // 2, by - 44)]
        m = capsule(pts, 16)
        part(g, m, FUR)
        for k, y in enumerate(range(by - 40, by + 30, 18)):
            band = {q for q in m if y <= q[1] * SU + 4 < y + 8}
            g.paint_where(band, SECS, (FUR,))
    elif r.tail == "dragon":
        pts = [(bx + 36, by + 22), (bx + 70, by + 20), (bx + 92, by + 2 - sway // 2)]
        m = capsule(pts, 9)
        spikes = polygon([(bx + 60, by + 12), (bx + 68, by - 2), (bx + 76, by + 12)]) | \
            polygon([(bx + 80, by + 4), (bx + 92, by - 12 - sway // 2), (bx + 94, by + 4)])
        part(g, spikes, FEAT)
        part(g, m, FUR)
    elif r.tail == "curl":
        pts = [(bx + 40, by + 10), (bx + 62, by + 2), (bx + 66, by - 16 - sway // 2), (bx + 54, by - 22)]
        m = capsule(pts, 8)
        part(g, m, FUR)


def silhouette(r: Recipe, f: Frame) -> tuple[set, set, bool]:
    """Body mask, head mask, and whether they merge into one shape."""
    head = ellipse(f.hx, f.hy, f.hrx, f.hry)
    if r.body == "ghost":
        skirt = rect(f.bx - f.brx, f.hy, f.bx + f.brx, f.by + 24)
        skirt |= ellipse(f.bx, f.by - 6, f.brx, f.bry)
        bumps = set()
        for k in range(4):
            bumps |= ellipse(f.bx - f.brx + 18 + k * 35, f.by + 24, 18, 12)
        return (skirt | bumps), head, True
    if r.body == "blob":
        return ellipse(f.bx, f.by - 4, f.brx, f.bry + 4), head, True
    return ellipse(f.bx, f.by, f.brx, f.bry), head, False


def draw_body(g: Grid, r: Recipe, p: Pose, f: Frame) -> None:
    body, head, merged = silhouette(r, f)
    if merged:
        return  # drawn with the head
    part(g, body, FUR)
    paint_body_pattern(g, r, f, body)
    shade_bottom(g, body, FUR, FURS, 1)
    draw_legs(g, r, p, f, body)


def paint_body_pattern(g: Grid, r: Recipe, f: Frame, body: set) -> None:
    if r.pattern in ("belly", "mask") or r.body == "egg":
        g.paint_where(ellipse(f.bx, f.by + 6, f.brx - 16, f.bry - 8), SEC, (FUR,))
    elif r.pattern == "spots":
        for sx, sy in ((-20, -10), (16, 8)):
            g.paint_where(ellipse(f.bx + sx, f.by + sy, 10, 8), SEC, (FUR,))
    elif r.pattern == "stripes":
        for sx in (-34, 34):
            g.paint_where(rect(f.bx + sx - 4, f.by - 20, f.bx + sx + 4, f.by + 4), FURS, (FUR,))


def draw_legs(g: Grid, r: Recipe, p: Pose, f: Frame, body: set) -> None:
    """Two legs hinted by a short line between them; coloured feet for socks."""
    bottom = bottom_of(body)
    cx = f.bx // SU
    if r.body == "egg":
        for side in (-1, 1):
            g.stamp(["ff", "FF"], cx - 3 if side < 0 else cx + 1, bottom, GLYPH_TABLE)
        return
    run = {"run1": -1, "run2": 1}.get(p.paws, 0)
    for y in range(bottom - 1, bottom + 1):
        g.set(cx - 1, y, OUT)
    if r.pattern in ("socks", "mask"):
        for x, y in body:
            if y >= bottom - 1 and g.get(x, y) in (FUR, FURS):
                g.set(x, y, SECS if r.pattern == "mask" else SEC)
    if run:
        # The lifted foot: a gap under one leg.
        lx = cx - 3 if run < 0 else cx + 2
        for x in range(lx, lx + 2):
            g.set(x, bottom + 1, 0)
            g.set(x, bottom, OUT)


def draw_ears(g: Grid, r: Recipe, p: Pose, f: Frame) -> None:
    hx, hy = f.hx, f.hy
    e = r.ears
    droop = p.ears == "droop"
    perk = -6 if p.ears == "perk" else 0
    for side in (-1, 1):
        twitch = p.ears == "twitch" and side < 0

        def P(pts: list[tuple[int, int]]) -> list[tuple[int, int]]:
            return [(hx + side * x, hy + y) for x, y in pts]

        if e in ("cat", "unicorn"):
            outer = [(77, -20), (62, -87 + perk), (20, -54)]
            inner = [(66, -41), (59, -70 + perk), (37, -52)]
            if e == "unicorn":
                outer = [(70, -30), (58, -82 + perk), (26, -56)]
                inner = [(60, -44), (56, -68 + perk), (38, -54)]
            if droop:
                outer = [(80, -16), (78, -70), (24, -50)]
                inner = [(70, -34), (72, -56), (40, -48)]
            if twitch:
                outer = [(80, -20), (86, -84), (22, -54)]
                inner = [(68, -40), (76, -66), (38, -52)]
            part(g, polygon(P(outer)), FUR)
            g.paint(polygon(P(inner)), ACC)
        elif e == "fox":
            outer = [(84, -10), (80, -76 + perk), (60, -90 + perk), (24, -56)]
            inner = [(70, -34), (68, -70 + perk), (58, -76 + perk), (38, -54)]
            if droop:
                outer = [(88, -6), (92, -60), (76, -72), (28, -50)]
                inner = [(74, -26), (80, -56), (70, -60), (42, -48)]
            part(g, polygon(P(outer)), FUR)
            g.paint(polygon(P(inner)), SEC)
        elif e == "bunny":
            top = -100 + perk if not droop else -60
            tip_x = 40 if not droop else 86
            m = capsule(P([(26, -40), (tip_x, top)]), 12)
            part(g, m, FUR)
            g.paint(capsule(P([(28, -46), (tip_x, top + 4)]), 4), ACC)
        elif e in ("bear", "mouse"):
            rad = 18 if e == "bear" else 15
            cx, cy = (60, -50) if e == "bear" else (62, -46)
            if droop:
                cy += 6
            part(g, ellipse(hx + side * cx, hy + cy + perk, rad, rad), FUR)
            g.paint(ellipse(hx + side * cx, hy + cy + perk, rad - 8, rad - 8), ACC)
        elif e == "puppy":
            flap = -6 if p.ears == "perk" else (6 if droop else 0)
            pts = [(62, -54), (88, -44 + flap), (100, -6 + flap), (94, 20 + flap), (78, 22 + flap), (66, -14)]
            part(g, polygon(P(pts)), SEC)
        elif e == "lop":
            flap = -6 if p.ears == "perk" else (6 if droop else 0)
            pts = [(58, -52), (88, -40 + flap), (102, 14 + flap), (98, 72 + flap), (76, 80 + flap), (64, -4)]
            part(g, polygon(P(pts)), SEC)
        elif e == "dragon":
            pts = [(40, -50), (58, -92 + perk), (62, -48)]
            part(g, polygon(P(pts)), FEAT)
        elif e == "frog":
            part(g, ellipse(hx + side * 44, hy - 50, 24, 22), FUR)


def draw_head(g: Grid, r: Recipe, p: Pose, f: Frame) -> None:
    body, m, merged = silhouette(r, f)
    if merged:
        part(g, body | m, FUR)
        shade_bottom(g, body | m, FUR, FURS, 1)
        if r.body == "blob":
            g.paint_where(ellipse(f.hx - 40, f.hy - 34, 10, 6), SHINE, (FUR,))
    else:
        part(g, m, FUR)
    hx, hy = f.hx, f.hy
    if r.pattern == "mask":
        g.paint_where(ellipse(hx, hy + 30, 44, 26), SEC, (FUR,))
        for side in (-1, 1):
            g.paint_where(ellipse(hx + side * 30, hy - 14, 8, 6), SEC, (FUR,))
    elif r.pattern == "belly" and r.body != "egg":
        g.paint_where(ellipse(hx, hy + 18, 30, 17), SEC, (FUR,))
    elif r.pattern == "stripes":
        for sx in (-12, 0, 12):
            g.paint_where(rect(hx + sx - 4, hy - 62, hx + sx + 4, hy - 38), FURS, (FUR,))
    elif r.pattern == "spots":
        g.paint_where(ellipse(hx + 44, hy - 28, 18, 14), SEC, (FUR,))
    elif r.pattern == "patch":
        g.paint_where(ellipse(hx + 44, hy - 38, 26, 20), SEC, (FUR,))
    elif r.pattern == "mane":
        mane = ellipse(hx - 4, hy - 52, 46, 15) | ellipse(hx + 74, hy - 30, 12, 26) \
            | ellipse(hx - 34, hy - 42, 18, 12)
        part(g, mane, SEC)
        g.paint_where(ellipse(hx + 14, hy - 58, 18, 5), SECS, (SEC,))
    if r.ears == "unicorn":
        horn = polygon([(hx - 14, hy - 50), (hx + 2, hy - 110), (hx + 14, hy - 50)])
        part(g, horn, FEAT)
        for y in range(hy - 96, hy - 56, 14):
            g.paint_where({q for q in horn if y <= q[1] * SU + 4 < y + 5}, FEATS, (FEAT,))
    if r.body == "egg":
        face = ellipse(hx, hy + 12, 62, 46)
        g.paint_where(face, SEC, (FUR,))
    if not merged:
        shade_bottom(g, m, FUR, FURS, 1)


def eye_rows(r: Recipe, state: str) -> list[str]:
    if state in EYE_STATES:
        return EYE_STATES[state]
    return EYE_SHAPES[r.eyes]


def draw_face(g: Grid, r: Recipe, p: Pose, f: Frame) -> None:
    cx = f.hx // SU          # face centre column (16 for the default head)
    top = f.hy // SU - 2     # eye row
    if r.ears == "frog":
        top -= 5
    if r.body == "blob":
        top += 1
    states = (p.eyes, p.eyes)
    if p.eyes == "wink":
        states = ("open", "happy")
    for side, state in zip((-1, 1), states):
        rows = eye_rows(r, state)
        w = len(rows[0])
        x = cx - 6 if side < 0 else cx + 3
        if w == 2:
            x = cx - 5 if side < 0 else cx + 3
        if w == 4:
            x = cx - 7 if side < 0 else cx + 3
        if r.ears == "frog":
            x = cx - 7 if side < 0 else cx + 4
        y = top - (1 if len(rows) == 4 else 0)
        g.stamp(rows, x, y, GLYPH_TABLE)
    cheeks_y = top + 3
    if r.cheeks != "none" and r.ears != "frog":
        glyph = {"blush": ["cc"], "round": ["cc", "cc"], "heart": ["c.c", ".c."], "jowls": ["cc"]}[r.cheeks]
        gw = len(glyph[0])
        g.stamp(glyph, cx - 9 - (gw - 2), cheeks_y, GLYPH_TABLE)
        g.stamp(glyph, cx + 7, cheeks_y, GLYPH_TABLE)
    elif r.ears == "frog" and r.cheeks != "none":
        g.stamp(["cc"], cx - 9, top + 7, GLYPH_TABLE)
        g.stamp(["cc"], cx + 7, top + 7, GLYPH_TABLE)
    draw_mouth(g, r, p, cx, top + 2 if r.ears != "frog" else top + 7)


def draw_mouth(g: Grid, r: Recipe, p: Pose, cx: int, y: int) -> None:
    m = p.mouth or r.mouth
    t = GLYPH_TABLE
    if r.mouth == "beak":
        rows = [".ff.", "fFFf"] if m not in ("open", "yawn", "chomp") else [".ff.", "f..f", ".FF."]
        g.stamp(rows, cx - 2, y, t)
        return
    if m == "cat":
        g.stamp([".nn.", "o..o", ".oo."], cx - 2, y, t)
    elif m == "smile":
        g.stamp([".nn.", "....", "o..o", ".oo."] if r.mouth == "cat" else ["o..o", ".oo."], cx - 2, y, t)
    elif m == "fang":
        g.stamp(["o..o", ".oo.", ".g.."], cx - 2, y + 1, t)
    elif m == "wide":
        g.stamp(["o......o", ".oooooo."], cx - 4, y, t)
    elif m == "tiny":
        g.stamp(["o.o", ".o."], cx - 2, y + 1, t)
    elif m == "open":
        g.stamp([".nn.", "oNNo", ".oo."] if r.mouth == "cat" else ["oNNo", ".oo."], cx - 2, y, t)
    elif m == "chomp":
        g.stamp([".nn.", ".oo."] if r.mouth == "cat" else ["oooo"], cx - 2, y + 1, t)
    elif m == "yawn":
        g.stamp([".oo.", "oNNo", "oNNo", ".oo."], cx - 2, y, t)


ARM_HANDS = {
    "up": ((-64, -70), (64, -70)),
    "left": ((-64, -70), None),
    "right": (None, (64, -70)),
    "wave1": (None, (74, -78)),
    "wave2": (None, (90, -58)),
    "hold": ((-18, -32), (18, -32)),
    "cheer1": ((-72, -50), (72, -50)),
    "cheer2": ((-60, -90), (60, -90)),
    "run1": ((-62, -34), (54, 4)),
    "run2": ((-54, 4), (62, -34)),
}


def draw_arms(g: Grid, r: Recipe, p: Pose, f: Frame) -> None:
    """Arms show only when they leave the body: a capsule from the shoulder."""
    if r.body == "blob" or p.paws == "down" or (r.body == "ghost" and p.paws == "hold"):
        return
    col = SEC if r.pattern in ("socks", "mask") else FUR
    bx, by = f.bx, f.by
    for side, hand in zip((-1, 1), ARM_HANDS[p.paws]):
        if hand is None:
            continue
        shoulder = (bx + side * 34, by - 22)
        m = capsule([shoulder, (bx + hand[0], by + hand[1])], 8)
        part(g, m, col)


def draw_accessories(g: Grid, r: Recipe, p: Pose, f: Frame) -> None:
    hx, hy = f.hx, f.hy
    t = GLYPH_TABLE
    cx, top = hx // SU, hy // SU
    for a in r.accessories:
        if a == "bow":
            g.stamp([".o...o.", "oio.oio", "oiiIiio", "oio.oio", ".o...o."], cx + 4, top - 9, t)
        elif a == "crown":
            stamp_outlined(g, ["y.y.y", "yyyyy", "yhyhy", "yyyyy"], cx - 2, top - 10)
        elif a == "cap":
            m = ellipse(hx, hy - 50, 56, 22) & rect(hx - 60, hy - 80, hx + 60, hy - 46)
            part(g, m, ITEM)
            brim = rect(hx - 8, hy - 50, hx + 70, hy - 42)
            part(g, brim, ITEMS)
            g.set(cx, top - 9, SHINE)
        elif a == "heartGlasses":
            ey = top - 2
            for x0 in (cx - 7, cx + 2):
                g.stamp(["hh.hh", "hhhhh", ".hhh.", "..h.."], x0, ey - 1, t)
            for x in range(cx - 2, cx + 2):
                g.set(x, ey, OUT)
        elif a == "scarf":
            m = rect(f.bx - 46, f.by - 36, f.bx + 46, f.by - 22) & ellipse(f.bx, f.by - 28, 48, 14)
            part(g, m, ITEM)
            tail = rect(f.bx + 14, f.by - 26, f.bx + 30, f.by + 6)
            part(g, tail, ITEM)
            for x in range(f.bx - 40, f.bx + 46, 16):
                g.paint_where(rect(x, f.by - 36, x + 6, f.by - 22), ITEMS, (ITEM,))
        elif a == "headphones":
            band = capsule([(hx - 80, hy - 10), (hx - 60, hy - 58), (hx, hy - 72), (hx + 60, hy - 58),
                            (hx + 80, hy - 10)], 4)
            part(g, band, ITEMS)
            for side in (-1, 1):
                part(g, ellipse(hx + side * 82, hy - 2, 11, 18), ITEM)


# ------------------------------------------------------------------ animations

def z_drift(i: int) -> tuple:
    """Two z's drifting up-right on a 5-frame loop (as in Nuvola's sleep)."""
    path = [("z_s", 23, 12), ("z_s", 25, 7), ("z_l", 26, 2), ("z_l", 27, 0)]
    return tuple(path[a] for a in (i % 5, (i + 3) % 5) if a < len(path))


def clips(r: Recipe) -> dict[str, list[Pose]]:
    """One pose per second; cycles of 2, 5 or 10 seconds (the timer masks)."""
    food = FOODS_BY_SPECIES.get(r.species, "cookie")
    fw = len(FOOD_GLYPHS[food][0])
    fpos = (16 - fw // 2, 18)
    a = Pose()
    b = Pose(squash=1, tail=1)
    blink = Pose(eyes="closed")
    twitch = Pose(ears="twitch", tail=2)
    out: dict[str, list[Pose]] = {}
    out["idle"] = [a, a, b, b, a, blink, a, b, b, twitch]
    out["blink"] = [a, a, b, b, blink]
    out["sleep"] = [Pose(eyes="closed", ears="droop", head_dy=1, squash=(i % 2), tail=1, fx=z_drift(i))
                    for i in range(5)]
    hold = dict(paws="hold", ears="perk")
    out["eat"] = [
        Pose(mouth="open", fx=((food, *fpos),), **hold),
        Pose(mouth="chomp", squash=1, fx=((food, *fpos),), **hold),
        Pose(mouth="open", fx=((food, *fpos),), **hold),
        Pose(mouth="chomp", squash=1, eyes="happy", fx=((food, *fpos),), **hold),
        Pose(eyes="happy", mouth="smile", fx=(("spark", 26, 12),)),
    ]
    out["run"] = [
        Pose(dy=-1, paws="run1", ears="perk", tail=2, fx=(("dust", 1, 28),)),
        Pose(dy=0, paws="run2", ears="perk", tail=0, squash=1, fx=(("dust", 28, 28), ("sweat", 26, 6))),
    ]
    out["happy"] = [
        Pose(eyes="happy", mouth="open", tail=1, fx=(("spark", 1, 12), ("spark_l", 26, 9))),
        Pose(dy=-2, eyes="happy", mouth="open", paws="up", fx=(("spark_l", 0, 8), ("spark", 27, 14))),
    ]
    out["love"] = [
        Pose(eyes="happy", paws="hold", fx=(("heart", 2, 14),)),
        Pose(eyes="happy", paws="hold", head_dx=-1, fx=(("heart", 2, 10), ("heart_xs", 27, 13))),
        Pose(eyes="heart", paws="hold", squash=1, fx=(("heart_xs", 1, 6), ("heart", 26, 9))),
        Pose(eyes="happy", paws="hold", head_dx=1, fx=(("heart", 2, 3), ("heart_xs", 27, 5), ("heart_xs", 1, 14))),
        Pose(eyes="heart", paws="hold", squash=1, fx=(("heart_xs", 28, 1), ("heart", 1, 10))),
    ]
    out["tired"] = [
        Pose(eyes="half", ears="droop", head_dy=1),
        Pose(eyes="half", ears="droop", head_dy=1, squash=1),
        Pose(eyes="closed", ears="droop", head_dy=1, mouth="yawn", paws="hold"),
        Pose(eyes="half", ears="droop", head_dy=1, squash=1, fx=(("sweat", 25, 6),)),
        Pose(eyes="closed", ears="droop", head_dy=2, squash=1),
    ]
    out["dance"] = [
        Pose(dx=-1, head_dx=-1, eyes="happy", mouth="open", paws="left", tail=2, fx=(("note", 26, 4),)),
        Pose(dx=1, head_dx=1, eyes="happy", mouth="open", paws="right", tail=0, fx=(("note", 2, 4),)),
    ]
    out["wave"] = [
        Pose(eyes="happy", mouth="smile", paws="wave1", ears="perk"),
        Pose(eyes="happy", mouth="smile", paws="wave2", tail=1),
    ]
    out["stretch"] = [
        a,
        Pose(squash=-1, paws="cheer1", eyes="closed", ears="perk"),
        Pose(squash=-1, dy=-1, paws="cheer2", eyes="closed", mouth="yawn", ears="perk"),
        Pose(squash=1, eyes="happy", mouth="smile", tail=1),
        a,
    ]
    return out


def clips_fast(r: Recipe) -> dict[str, list[Pose]]:
    """Four poses per second: the quarter-second timer masks. Lively animations
    loop over 8 frames (2 s), calm ones (idle, blink, sleep, tired, stretch) over 20 (5 s)."""
    food = FOODS_BY_SPECIES.get(r.species, "cookie")
    fw = len(FOOD_GLYPHS[food][0])
    fpos = (16 - fw // 2, 18)
    out: dict[str, list[Pose]] = {}
    out["run"] = [
        Pose(dy=-1, paws="run1", ears="perk", tail=2, fx=(("dust", 1, 28),)),
        Pose(dy=0, paws="run1", tail=1, squash=1, fx=(("dust", 0, 27),)),
        Pose(dy=-1, paws="run2", ears="perk", tail=0, fx=(("dust", 27, 28),)),
        Pose(dy=0, paws="run2", tail=1, squash=1, fx=(("dust", 28, 27), ("sweat", 26, 6))),
    ] * 2
    sp = [("spark", 1, 12), ("spark_l", 26, 9), ("spark_l", 0, 8), ("spark", 27, 14)]
    out["happy"] = [
        Pose(squash=1, eyes="happy", mouth="smile", tail=0, fx=(sp[0],)),
        Pose(dy=-1, squash=-1, eyes="happy", mouth="open", paws="up", tail=1, fx=(sp[0], sp[1])),
        Pose(dy=-2, eyes="happy", mouth="open", paws="up", tail=2, fx=(sp[1],)),
        Pose(dy=-1, eyes="happy", mouth="open", paws="cheer1", tail=1, fx=(sp[2],)),
        Pose(squash=1, eyes="happy", mouth="smile", tail=0, fx=(sp[2], sp[3])),
        Pose(dy=-1, squash=-1, eyes="happy", mouth="open", paws="up", tail=1, fx=(sp[3],)),
        Pose(dy=-2, eyes="happy", mouth="open", paws="up", tail=2, fx=(sp[0],)),
        Pose(dy=-1, eyes="happy", mouth="open", paws="cheer1", tail=1, fx=(sp[1],)),
    ]
    out["dance"] = [
        Pose(dx=-1, head_dx=-1, eyes="happy", mouth="open", paws="left", tail=2, fx=(("note", 26, 5),)),
        Pose(dx=0, eyes="happy", mouth="smile", paws="up", squash=1, tail=1, fx=(("note", 26, 3),)),
        Pose(dx=1, head_dx=1, eyes="happy", mouth="open", paws="right", tail=0, fx=(("note", 2, 5),)),
        Pose(dx=0, eyes="wink", mouth="smile", paws="up", squash=1, tail=1, fx=(("note", 2, 3),)),
    ] * 2
    out["wave"] = [
        Pose(eyes="happy", mouth="smile", paws="wave1", ears="perk"),
        Pose(eyes="happy", mouth="smile", paws="wave2", tail=1),
        Pose(eyes="happy", mouth="open", paws="wave1", ears="perk", tail=2),
        Pose(eyes="happy", mouth="smile", paws="wave2", tail=1),
        Pose(mouth="smile", paws="wave1"),
        Pose(mouth="smile", paws="wave2", tail=1),
        Pose(eyes="wink", mouth="smile", paws="wave1", tail=2),
        Pose(mouth="smile", paws="wave2", tail=1),
    ]
    hold = dict(paws="hold", ears="perk")
    crumbs = (("dust", 21, 24),)
    out["eat"] = [
        Pose(mouth="open", fx=((food, *fpos),), **hold),
        Pose(mouth="chomp", squash=1, fx=((food, *fpos),), **hold),
        Pose(mouth="open", fx=((food, *fpos),), **hold),
        Pose(mouth="chomp", squash=1, eyes="happy", fx=((food, *fpos),) + crumbs, **hold),
        Pose(mouth="open", fx=((food, *fpos),), **hold),
        Pose(mouth="chomp", squash=1, fx=((food, *fpos),), **hold),
        Pose(eyes="happy", mouth="chomp", fx=crumbs, tail=1),
        Pose(eyes="happy", mouth="smile", tail=2, fx=(("spark", 26, 12),)),
    ]
    hearts = [(("heart", 2, 14),), (("heart", 2, 12),), (("heart", 2, 10), ("heart_xs", 27, 14)),
              (("heart", 2, 8), ("heart_xs", 27, 12)), (("heart", 2, 6), ("heart_xs", 27, 10)),
              (("heart", 2, 4), ("heart_xs", 27, 8)), (("heart", 2, 2), ("heart_xs", 27, 6)),
              (("heart_xs", 27, 4), ("heart_xs", 1, 15))]
    out["love"] = [
        Pose(eyes="happy" if i % 4 < 2 else "heart", paws="hold", squash=(i % 2),
             head_dx=(-1 if i % 4 == 1 else (1 if i % 4 == 3 else 0)), fx=hearts[i])
        for i in range(8)
    ]
    out.update(calm_fast())
    return out


def z_drift_fast(i: int) -> tuple:
    """Two z's rising every half second on a 2.5 s loop (frame `i` at 4 fps)."""
    path = [("z_s", 23, 12), ("z_s", 24, 10), ("z_s", 25, 7), ("z_s", 25, 5), ("z_l", 26, 2), ("z_l", 26, 1),
            ("z_l", 27, 0)]
    s = (i // 2) % 10
    return tuple(path[a] for a in (s, (s + 5) % 10) if a < len(path))


def calm_fast() -> dict[str, list[Pose]]:
    """The calm animations at four poses per second, 20 frames (5 s): slow breath
    (2.5 s), tail sway, quarter-second blinks."""
    breath = [0, 0, 0, 0, 0, 1, 1, 1, 1, 1] * 2
    sway = [0, 0, 1, 1, 2, 2, 2, 1, 1, 0] * 2
    base = [Pose(squash=breath[i], tail=sway[i]) for i in range(20)]
    out: dict[str, list[Pose]] = {}
    idle = list(base)
    idle[7] = Pose(squash=1, tail=1, eyes="closed")
    idle[15] = idle[16] = Pose(squash=1, tail=2, ears="twitch")
    out["idle"] = idle
    blink = list(base)
    for i in (4, 12, 14):
        blink[i] = Pose(squash=breath[i], tail=sway[i], eyes="closed")
    out["blink"] = blink
    out["sleep"] = [Pose(eyes="closed", ears="droop", head_dy=1, squash=breath[i], tail=1, fx=z_drift_fast(i))
                    for i in range(20)]
    half = dict(eyes="half", ears="droop", head_dy=1)
    nod = Pose(eyes="closed", ears="droop", head_dy=2, squash=1)
    yawn = Pose(eyes="closed", ears="droop", head_dy=1, mouth="yawn", paws="hold")
    out["tired"] = [
        Pose(**half), Pose(**half), Pose(squash=1, **half), Pose(squash=1, **half),
        Pose(**half), Pose(eyes="closed", ears="droop", head_dy=1), nod, nod,
        nod, Pose(**half), Pose(**half), yawn,
        yawn, yawn, Pose(squash=1, fx=(("sweat", 25, 6),), **half), Pose(squash=1, fx=(("sweat", 25, 6),), **half),
        Pose(squash=1, fx=(("sweat", 25, 7),), **half), Pose(fx=(("sweat", 25, 8),), **half), Pose(**half),
        Pose(**half),
    ]
    a = Pose()
    reach = Pose(squash=-1, paws="cheer1", eyes="closed", ears="perk")
    top = Pose(squash=-1, dy=-1, paws="cheer2", eyes="closed", mouth="yawn", ears="perk")
    out["stretch"] = [
        a, a, a, Pose(squash=1), reach, reach, top, top,
        top, top, reach, Pose(squash=1, eyes="happy", mouth="smile", tail=1),
        Pose(eyes="happy", mouth="smile", tail=2), Pose(squash=1, eyes="happy", mouth="smile", tail=1),
        Pose(eyes="happy", mouth="smile"), a, a, Pose(eyes="closed"), a, a,
    ]
    return out


# ------------------------------------------------------------------ starter pets

STARTERS = [
    Recipe("Miele", "cat", ears="cat", tail="cat", eyes="sparkle", mouth="cat", pattern="stripes",
           fur=0xFFD29A, secondary=0xF6A96A, accent=0xFFB8B0, accessories=("bow",), item=0x9FD8C8),
    Recipe("Batuffolo", "bunny", body="slim", ears="bunny", tail="puff", eyes="oval", mouth="tiny",
           fur=0xFFFFFF, secondary=0xFFFFFF, accent=0xFFC2D6, accessories=("scarf",), item=0xA9C8FF),
    Recipe("Nocciola", "hamster", body="chubby", ears="mouse", tail="none", eyes="dot", cheeks="round",
           mouth="cat", pattern="belly", fur=0xF7C98B, secondary=0xFFF4E2, accent=0xFFB3A7),
    Recipe("Biscotto", "dog", ears="puppy", tail="curl", eyes="sparkle", mouth="smile", pattern="patch",
           fur=0xFFF1DC, secondary=0xC99067, accent=0xFFB8CD, accessories=("cap",), item=0x7FC4FF),
    Recipe("Cannella", "redPanda", ears="fox", tail="fluffy", eyes="sparkle", mouth="cat", pattern="mask",
           fur=0xE9824C, secondary=0xFFF6EC, accent=0xFFB8B0),
    Recipe("Pallino", "penguin", body="egg", ears="none", tail="none", eyes="dot", mouth="beak",
           pattern="belly", fur=0x4A5C8C, secondary=0xFFFFFF, accent=0xFFB8CD, feature=0xFFB648,
           accessories=("scarf",), item=0xFF8DA8),
    Recipe("Cacao", "bear", body="chubby", ears="bear", tail="none", eyes="dot", mouth="cat", pattern="belly",
           fur=0xB98361, secondary=0xF1D3B5, accent=0xE9A08A, accessories=("headphones",), item=0xA6E3C8),
    Recipe("Pistacchio", "frog", body="round", ears="frog", tail="none", eyes="sparkle", mouth="wide",
           pattern="belly", fur=0x9EDC8A, secondary=0xEFF8C9, accent=0xFFB8CD, accessories=("crown",)),
    Recipe("Stellina", "unicorn", ears="unicorn", tail="cat", eyes="big", mouth="smile", pattern="mane",
           fur=0xFFFBFF, secondary=0xF7A8D8, accent=0xFFC6E0, feature=0xFFD86E),
    Recipe("Scintilla", "dragon", ears="dragon", tail="dragon", eyes="sparkle", mouth="fang", pattern="belly",
           wings="dragon", fur=0xA8E6CF, secondary=0xFFF2C2, accent=0xFFB8CD, feature=0xC6A8F2),
    Recipe("Bubù", "ghost", body="ghost", ears="none", tail="none", eyes="oval", cheeks="blush", mouth="tiny",
           fur=0xF6F3FF, secondary=0xF6F3FF, accent=0xFFC2D6, accessories=("heartGlasses",)),
    Recipe("Mochi", "mochi", body="blob", ears="none", tail="none", eyes="dot", cheeks="round", mouth="tiny",
           fur=0xFFE3EC, secondary=0xFFFFFF, accent=0xFFB0C8),
]


# ------------------------------------------------------------------ render styles
#
# Styles are modes of the renderer, not separate art: they work on any
# palette-indexed frame (rig pets, Nuvola, photo pets). Output: RGBA bytes.

def scale2x(px: list[int], w: int, h: int) -> list[int]:
    """EPX / Scale2x on palette indices: rounds the diagonal staircases."""
    out = [0] * (4 * w * h)
    ow = 2 * w

    def at(x: int, y: int) -> int:
        x = min(max(x, 0), w - 1)
        y = min(max(y, 0), h - 1)
        return px[y * w + x]

    for y in range(h):
        for x in range(w):
            p = px[y * w + x]
            a, b, c, d = at(x, y - 1), at(x + 1, y), at(x - 1, y), at(x, y + 1)
            e0 = a if (c == a and c != d and a != b) else p
            e1 = b if (a == b and a != c and b != d) else p
            e2 = c if (d == c and d != b and c != a) else p
            e3 = d if (b == d and b != a and d != c) else p
            o = (2 * y) * ow + 2 * x
            out[o], out[o + 1], out[o + ow], out[o + ow + 1] = e0, e1, e2, e3
    return out


# Which palette index plays which role (outline, fur, eyes, eye shine).
RIG_ROLES = {"outline": OUT, "fur": FUR, "eye": EYE, "shine": SHINE}
NUVOLA_ROLES = {"outline": 1, "fur": 2, "eye": 7, "shine": 8}


def style_palette(palette: list[int], style: str, roles: dict[str, int]) -> list[int]:
    if style != "softPastel":
        return palette[:]
    out = palette[:]
    fi = roles["fur"]
    fur = palette[fi] >> 8 if fi < len(palette) else 0xFFFFFF
    for i, v in enumerate(palette):
        if i == 0 or (v & 0xFF) == 0:
            continue
        rgb = v >> 8
        if i == roles["outline"]:
            rgb = mix(mix(rgb, fur, 2, 5), 0xFFFFFF, 1, 6)
        elif i == roles["eye"]:
            rgb = mix(rgb, 0x8A7A9A, 1, 4)
        elif i != roles["shine"]:
            rgb = mix(rgb, 0xFFFFFF, 1, 3)
        out[i] = (rgb << 8) | (v & 0xFF)
    return out


def render_style(g: Grid, palette: list[int], style: str,
                 roles: dict[str, int] = RIG_ROLES) -> tuple[int, int, bytes]:
    """(width, height, RGBA bytes, not premultiplied) of a frame drawn in `style`."""
    pal = style_palette(palette, style, roles)
    flat = (roles["outline"], roles["eye"], roles["shine"])
    if style == "pixelKawaii":
        w, h, idx = g.w, g.h, g.px
        margin = 0
    else:
        idx = scale2x(scale2x(g.px, g.w, g.h), 2 * g.w, 2 * g.h)
        w, h = 4 * g.w, 4 * g.h
        margin = 4 if style == "claySticker" else 0
    ow, oh = w + 2 * margin, h + 2 * margin
    rgba = bytearray(ow * oh * 4)

    def put(x: int, y: int, rgb: int, a: int) -> None:
        o = (y * ow + x) * 4
        rgba[o], rgba[o + 1], rgba[o + 2], rgba[o + 3] = (rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255, a

    def idx_at(x: int, y: int) -> int:
        if 0 <= x < w and 0 <= y < h:
            return idx[y * w + x]
        return 0

    if style == "claySticker":
        # Shadow, then the white die-cut border: the silhouette grown by 4 px.
        solid = [idx_at(x, y) != 0 for y in range(h) for x in range(w)]
        grown = [False] * (ow * oh)
        for y in range(h):
            for x in range(w):
                if not solid[y * w + x]:
                    continue
                for dy in range(-4, 5):
                    for dx in range(-4, 5):
                        if dx * dx + dy * dy <= 18:
                            gx, gy = x + margin + dx, y + margin + dy
                            if 0 <= gx < ow and 0 <= gy < oh:
                                grown[gy * ow + gx] = True
        for y in range(oh):
            for x in range(ow):
                sx, sy = x - 3, y - 4
                if 0 <= sx < ow and 0 <= sy < oh and grown[sy * ow + sx] and not grown[y * ow + x]:
                    put(x, y, 0x2E1F3A, 70)
        for y in range(oh):
            for x in range(ow):
                if grown[y * ow + x]:
                    put(x, y, 0xFFFFFF, 255)
    for y in range(h):
        for x in range(w):
            i = idx[y * w + x]
            if i == 0 or i >= len(pal) or (pal[i] & 0xFF) == 0:
                continue
            rgb = pal[i] >> 8
            if style == "claySticker" and i not in flat:
                # Clay: light from the top left, a darker lower right rim.
                up = idx_at(x - 2, y - 2)
                down = idx_at(x + 2, y + 2)
                if up == 0 or up == roles["outline"]:
                    rgb = mix(rgb, 0xFFFFFF, 2, 5)
                elif down == 0 or down == roles["outline"]:
                    rgb = mix(rgb, 0x2E1F3A, 1, 6)
            put(x + margin, y + margin, rgb, pal[i] & 0xFF)
    return ow, oh, bytes(rgba)


def to_rgba(g: Grid, palette: list[int]):
    from PIL import Image
    img = Image.new("RGBA", (g.w, g.h), (0, 0, 0, 0))
    for y in range(g.h):
        for x in range(g.w):
            c = g.px[y * g.w + x]
            if c:
                v = palette[c]
                img.putpixel((x, y), ((v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255))
    return img


def sheet(rows: list[list[tuple[Grid, list[int]]]], scale: int = 6, bg=(34, 30, 46, 255)):
    from PIL import Image
    cell = 34
    cols = max(len(r) for r in rows)
    out = Image.new("RGBA", (cols * cell * scale, len(rows) * cell * scale), bg)
    for j, row in enumerate(rows):
        for i, (g, pal) in enumerate(row):
            im = to_rgba(g, pal).resize((32 * scale, 32 * scale), Image.NEAREST)
            out.alpha_composite(im, ((i * cell + 1) * scale, (j * cell + 1) * scale))
    return out


if __name__ == "__main__":
    import sys
    out = sys.argv[1] if len(sys.argv) > 1 else "rig.png"
    kind = sys.argv[2] if len(sys.argv) > 2 else ""
    if kind == "styles":
        from PIL import Image
        cell = 140
        out_img = Image.new("RGBA", (cell * 12, cell * 3), (34, 30, 46, 255))
        for j, st in enumerate(("pixelKawaii", "softPastel", "claySticker")):
            for i, r in enumerate(STARTERS):
                w_, h_, data = render_style(draw(r, Pose()), r.palette(), st)
                im = Image.frombytes("RGBA", (w_, h_), data)
                im = im.resize((128, 128 * h_ // w_), Image.NEAREST if st == "pixelKawaii" else Image.LANCZOS)
                out_img.alpha_composite(im, (i * cell + 6, j * cell + 6))
        out_img.save(out)
        print("wrote", out)
        sys.exit(0)
    if kind.startswith("gif-"):
        from PIL import Image
        k = kind[4:]
        frames = []
        n = len(clips_fast(STARTERS[0]).get(k) or clips(STARTERS[0])[k])
        fast_kind = k in clips_fast(STARTERS[0])
        for i in range(n):
            canvas = Image.new("RGBA", (6 * 34 * 4, 2 * 34 * 4), (20, 18, 28, 255))
            for j, r in enumerate(STARTERS):
                seq = clips_fast(r)[k] if fast_kind else clips(r)[k]
                im = to_rgba(draw(r, seq[i % len(seq)]), r.palette()).resize((128, 128), Image.NEAREST)
                canvas.alpha_composite(im, ((j % 6) * 136 + 4, (j // 6) * 136 + 4))
            frames.append(canvas.convert("P", palette=Image.ADAPTIVE))
        frames[0].save(out, save_all=True, append_images=frames[1:], duration=250 if fast_kind else 1000, loop=0)
        print("wrote", out)
        sys.exit(0)
    if kind.endswith("-fast"):
        k = kind[:-5]
        rows = [[(draw(r, p), r.palette()) for p in clips_fast(r)[k]] for r in STARTERS]
    elif kind:
        rows = [[(draw(r, p), r.palette()) for p in clips(r)[kind]] for r in STARTERS]
    else:
        rows = [[(draw(r, Pose()), r.palette()) for r in STARTERS[:6]],
                [(draw(r, Pose()), r.palette()) for r in STARTERS[6:]]]
    sheet(rows, scale=4 if kind else 6).save(out)
    print("wrote", out)
