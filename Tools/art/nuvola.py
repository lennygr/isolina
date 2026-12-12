"""Nuvola: the first built-in pet (a white kitten with a lilac bow)."""
from __future__ import annotations

from pixelkit import Canvas, ellipse, polygon, thick_path, part, shade_bottom, ring

W = H = 32

# symbol -> RGBA hex. Index order matters (index 0 = transparent).
PALETTE = [
    (".", "00000000"),  # transparent
    ("o", "5B3F66FF"),  # outline (deep plum, readable on black and on pastel)
    ("w", "FFF8F3FF"),  # fur
    ("s", "F1DCE8FF"),  # fur shade
    ("d", "D9BCD0FF"),  # deep shade
    ("p", "FFB8CDFF"),  # inner ear pink
    ("c", "FF8DB4FF"),  # blush
    ("e", "3A2A4CFF"),  # eyes
    ("l", "FFFFFFFF"),  # eye sparkle
    ("m", "EA6F92FF"),  # nose / tongue
    ("b", "C9A8F8FF"),  # bow
    ("B", "9C7BE2FF"),  # bow shade
    ("z", "A9D8FFFF"),  # zzz / cool accent
    ("h", "FF6FA0FF"),  # hearts
    ("y", "FFE28AFF"),  # sparkles
    ("t", "FFD3B4FF"),  # tail tip / peach
]

PAWS = "legs"
PAW_RX = 6.3
EYES = {
    "open": ["lee", "eee", "eee"],
    "closed": ["...", "eee", "..."],
    "happy": [".e.", "e.e", "..."],
    "sleepy": ["...", "eee", ".e."],
}


def sitting(eyes: str = "open", tail: str = "a", dy: int = 0, squash: bool = False,
            ear: str = "normal", mouth: str = "smile", blush: int = 2) -> Canvas:
    c = Canvas(W, H)
    hy = 13.5 + dy + (1 if squash else 0)          # head centre y
    by = 25.0 + dy                                   # body centre y
    # tail (behind the body)
    ta = [(20.5, 28.0), (24.5, 27.5), (26.5, 25.0), (26.8, 21.5), (25.8, 19.5)]
    tb = [(20.5, 28.0), (24.8, 27.8), (27.3, 25.6), (28.3, 22.4), (28.4, 20.0)]
    if tail == "a":
        tpts = ta
    elif tail == "m":  # halfway: smoother sway at 4 fps
        tpts = [((xa + xb) / 2, (ya + yb) / 2) for (xa, ya), (xb, yb) in zip(ta, tb)]
    else:
        tpts = tb
    tpts = [(x, y + dy) for x, y in tpts]
    tmask = thick_path(tpts, 1.25)
    part(c, tmask, "w")
    tip = {p for p in tmask if p[1] <= min(y for _, y in tmask) + 1}
    c.paint(tip, "t")
    # body
    bmask = ellipse(16.0, by + 0.6 + (0.4 if squash else 0), PAW_RX, 4.6 - (0.4 if squash else 0))
    part(c, bmask, "w")
    shade_bottom(c, bmask, "w", "s", 1)
    bottom = max(y for _, y in bmask)
    if PAWS == "ovals":
        for px in (13.5, 18.5):
            pm = ellipse(px, bottom - 0.4, 1.6, 1.15)
            part(c, pm, "w")
    elif PAWS == "lines":
        for px in (13, 18):
            c.set(px, bottom, "o")
    elif PAWS == "legs":
        for y in range(bottom - 2, bottom + 1):
            c.set(15, y, "o") if y > bottom - 2 else None
        for px in (12, 19):
            c.set(px, bottom - 1, "s")
    # ears (behind the head)
    if ear == "twitch":
        left = [(6.0, 11.0), (5.4, 3.2), (13.0, 6.6)]
    else:
        left = [(6.4, 11.0), (8.2, 2.6), (13.5, 6.8)]
    right = [(25.6, 11.0), (23.8, 2.6), (18.5, 6.8)]
    for tri in (left, right):
        tri = [(x, y + hy - 13.5) for x, y in tri]
        part(c, polygon(tri), "w")
    # inner ears
    if ear == "twitch":
        li = [(7.4, 8.6), (6.9, 5.0), (10.6, 7.0)]
    else:
        li = [(7.7, 8.4), (8.6, 4.8), (11.4, 7.0)]
    ri = [(24.3, 8.4), (23.4, 4.8), (20.6, 7.0)]
    for tri in (li, ri):
        tri = [(x, y + hy - 13.5) for x, y in tri]
        c.paint(polygon(tri), "p")
    # head
    hmask = ellipse(16.0, hy, 10.6, 7.9)
    part(c, hmask, "w")
    shade_bottom(c, hmask, "w", "s", 1)
    # bow on the right ear
    bx, byy = 20, int(round(hy - 13.5)) + 4
    c.stamp([".o...o.",
             "obo.obo",
             "obbBbbo",
             "obo.obo",
             ".o...o."], bx, byy)
    # face
    ey = int(round(hy - 13.5)) + 12
    for ex in (10, 19):
        rows = EYES[eyes]
        c.stamp(rows, ex, ey)
    cy = ey + 3
    if blush:
        c.stamp(["cc"], 7, cy)
        c.stamp(["cc"], 23, cy)
    ny = ey + 2
    c.set(15, ny, "m")
    c.set(16, ny, "m")
    if mouth == "smile":
        c.set(14, ny + 1, "o"); c.set(17, ny + 1, "o")
        c.set(15, ny + 2, "o"); c.set(16, ny + 2, "o")
    elif mouth == "open":
        c.stamp(["o..o", ".mm.", "..."], 14, ny + 1)
        c.set(15, ny + 1, "o"); c.set(16, ny + 1, "o")
        c.stamp(["omm o"], 14, ny + 2)
    return c



# ------------------------------------------------------------------ effects

HEART_S = ["hh.hh", "hhhhh", ".hhh.", "..h.."]
HEART_M = [".hh.hh.", "hhhhhhh", "hhhhhhh", ".hhhhh.", "..hhh..", "...h..."]
HEART_5 = ["hh.hh", "hhhhh", ".hhh.", "..h.."]
SPARK = [".y.", "yyy", ".y."]
SPARK_L = ["..y..", "..y..", "yyyyy", "..y..", "..y.."]
Z_S = ["zzzz", "...z", "..z.", ".z..", "zzzz"]
Z_L = ["zzzzz", "...z.", "..z..", ".z...", "zzzzz"]


Z_PATH = [(Z_S, 21, 14), (Z_S, 25, 8), (Z_L, 26, 2), (Z_L, 27, 0)]
# 4 fps: the same rise in half-second steps (two z's, 2.5 s loop).
Z_PATH_FAST = [(Z_S, 21, 14), (Z_S, 21, 11), (Z_S, 25, 8), (Z_S, 25, 6), (Z_L, 26, 2), (Z_L, 26, 1), (Z_L, 27, 0)]


def loaf(z: int = 0, breathe: bool = False, zs: list | None = None) -> Canvas:
    """Sleeping pose: a loaf with the head resting on the left."""
    c = Canvas(W, H)
    sq = 0.4 if breathe else 0.0
    # tail curling in front, right side
    tmask = thick_path([(27.5, 27.0), (28.6, 29.2), (25.0, 30.2), (19.5, 30.0)], 1.2)
    # body
    bmask = ellipse(18.0, 25.6 + sq, 10.6, 4.9 - sq)
    part(c, bmask, "w")
    shade_bottom(c, bmask, "w", "s", 1)
    part(c, tmask, "w")
    tip = {p for p in tmask if p[0] <= min(x for x, _ in tmask) + 1}
    c.paint(tip, "t")
    # ears (flatter, sleepy)
    hy = 20.6 + sq
    for tri in ([(4.0, hy - 2.0), (4.4, hy - 9.0), (9.6, hy - 5.6)],
                [(17.8, hy - 2.0), (16.9, hy - 9.0), (12.2, hy - 5.6)]):
        part(c, polygon(tri), "w")
    for tri in ([(5.3, hy - 4.2), (5.4, hy - 7.0), (8.0, hy - 5.4)],
                [(16.5, hy - 4.2), (15.9, hy - 7.0), (13.6, hy - 5.4)]):
        c.paint(polygon(tri), "p")
    # head
    hmask = ellipse(11.0, hy, 8.2, 6.2)
    part(c, hmask, "w")
    shade_bottom(c, hmask, "w", "s", 1)
    # bow
    c.stamp([".o...o.", "obo.obo", "obbBbbo", "obo.obo", ".o...o."], 13, int(hy) - 8)
    # sleeping face
    ey = int(round(hy)) + 0
    for ex in (6, 13):
        c.stamp(["e.e", ".e."], ex, ey)   # closed, curved down (sleepy)
    c.stamp(["cc"], 4, ey + 2)
    c.stamp(["cc"], 16, ey + 2)
    c.set(10, ey + 2, "m"); c.set(11, ey + 2, "m")
    c.set(10, ey + 3, "o"); c.set(11, ey + 3, "o")
    # zzz
    # Two z's drift up-right on a 5-frame loop, spawned two frames apart, so the
    # clip loops seamlessly. Each one is either fully inside LOAF_CROP or fully
    # outside it, so the face crop never shows stray strokes.
    if zs is None:
        zs = [Z_PATH[a] for a in ((z, (z + 3) % 5)) if a < len(Z_PATH)]
    for g, x, y in zs:
        c.stamp(g, x, y)
    return c


def with_fx(c: Canvas, fx: list[tuple[list[str], int, int]]) -> Canvas:
    c = c.copy()
    for g, x, y in fx:
        c.stamp(g, x, y)
    return c


def frames() -> dict[str, Canvas]:
    f: dict[str, Canvas] = {}
    f["idle_a"] = sitting()
    f["idle_b"] = sitting(squash=True, tail="b")
    f["blink"] = sitting(eyes="closed")
    f["twitch"] = sitting(ear="twitch", tail="b")
    happy = sitting(eyes="happy", mouth="open", tail="b")
    f["happy_a"] = with_fx(happy, [(SPARK, 1, 12), (SPARK_L, 26, 9)])
    hop = sitting(eyes="happy", mouth="open", tail="a").shifted(0, -2)
    f["happy_b"] = with_fx(hop, [(SPARK_L, 0, 8), (SPARK, 27, 14)])
    love = sitting(eyes="happy", tail="a")
    f["love_0"] = with_fx(love, [(HEART_S, 2, 14)])
    f["love_1"] = with_fx(love, [(HEART_S, 2, 10), (HEART_5, 26, 13)])
    f["love_2"] = with_fx(sitting(eyes="happy", tail="b", squash=True), [(HEART_5, 1, 6), (HEART_5, 26, 9)])
    f["love_3"] = with_fx(love, [(HEART_S, 2, 3), (HEART_5, 27, 5), (HEART_S, 1, 14)])
    f["love_4"] = with_fx(sitting(eyes="happy", tail="b", squash=True), [(HEART_S, 28, 1), (HEART_5, 1, 10)])
    for i in range(5):
        f[f"sleep_{i}"] = loaf(z=i, breathe=(i % 2 == 1))
    # 4 fps in-betweens: tail halfway, breathing with either tail, quick blinks.
    f["idle_am"] = sitting(tail="m")
    f["idle_ab"] = sitting(tail="b")
    f["idle_bm"] = sitting(squash=True, tail="m")
    f["idle_ba"] = sitting(squash=True, tail="a")
    f["blink_bm"] = sitting(eyes="closed", squash=True, tail="m")
    f["blink_am"] = sitting(eyes="closed", tail="m")
    f["blink_ab"] = sitting(eyes="closed", tail="b")
    f["twitch_b"] = sitting(ear="twitch", squash=True, tail="b")
    for i in range(10):
        s = i // 2
        zs = [Z_PATH_FAST[a] for a in (s, (s + 5) % 10) if a < len(Z_PATH_FAST)]
        f[f"sleepf_{i}"] = loaf(breathe=(i % 10 >= 5), zs=zs)
    return f


# (frame names, cycle seconds). Every clip runs at 1 frame per second and its
# cycle must divide 10 s so that it never glitches at minute boundaries.
CLIPS = {
    "idle": ["idle_a", "idle_a", "idle_b", "idle_b", "idle_a", "blink", "idle_a", "idle_b", "idle_b", "twitch"],
    "blink": ["idle_a", "idle_a", "idle_b", "idle_b", "blink"],
    "happy": ["happy_a", "happy_b"],
    "love": ["love_0", "love_1", "love_2", "love_3", "love_4"],
    "sleep": ["sleep_0", "sleep_1", "sleep_2", "sleep_3", "sleep_4"],
}


# Four frames per second, 20 frames (5 s) for the calm clips: breath 2.5 s,
# tail sway, quarter-second blinks (as the rig pets). The embedded sprite pack
# keeps the 1 fps CLIPS (its format has no frame rate).
_BREATH = ["idle_a", "idle_am", "idle_ab", "idle_b", "idle_bm", "idle_ba"]
_SWAY = [0, 0, 1, 1, 2, 2, 2, 1, 1, 0]


def _calm(i: int) -> str:
    squash = (i % 10) >= 5
    tail = _SWAY[i % 10]
    if not squash:
        return ("idle_a", "idle_am", "idle_ab")[tail]
    return ("idle_ba", "idle_bm", "idle_b")[tail]


_IDLE_FAST = [_calm(i) for i in range(20)]
_IDLE_FAST[7] = "blink_bm"
_IDLE_FAST[15] = _IDLE_FAST[16] = "twitch_b"
_BLINK_FAST = [_calm(i) for i in range(20)]
for _i in (4, 12, 14):
    _BLINK_FAST[_i] = {"idle_ab": "blink_ab", "idle_am": "blink_am"}[_BLINK_FAST[_i]]
CLIPS_FAST = {
    "idle": _IDLE_FAST,
    "blink": _BLINK_FAST,
    "sleep": [f"sleepf_{i % 10}" for i in range(20)],
}


# 12x12 badges for the compact trailing slot.
def badge(rows: list[str], ox: int, oy: int, outline: bool = True) -> Canvas:
    c = Canvas(12, 12)
    mask = set()
    for dy, row in enumerate(rows):
        for dx, ch in enumerate(row):
            if ch not in ". ":
                mask.add((ox + dx, oy + dy))
    if outline:
        c.paint(ring(mask), "o")
    c.stamp(rows, ox, oy)
    return c


def badges() -> tuple[dict[str, Canvas], dict[str, list[str]]]:
    b: dict[str, Canvas] = {}
    b["heart_s"] = badge(HEART_5, 4, 4)
    b["heart_l"] = badge(HEART_M, 3, 3)
    # Same two-z drift as the sleep frames, shrunk to the badge.
    zpath = [(Z_S, 1, 7), (Z_S, 2, 5), (Z_L, 6, 1), (Z_L, 7, 0)]
    for i in range(5):
        zb = Canvas(12, 12)
        for a in (i, (i + 3) % 5):
            if a < len(zpath):
                zb.stamp(*zpath[a])
        b[f"z_{i}"] = zb
    b["spark_0"] = badge(SPARK_L, 1, 1, outline=False)
    b["spark_0"].stamp(SPARK, 7, 7)
    b["spark_1"] = badge(SPARK, 2, 7, outline=False)
    b["spark_1"].stamp(SPARK_L, 6, 1)
    b["hearts_0"] = badge(HEART_5, 1, 7)
    b["hearts_1"] = badge(HEART_5, 2, 4)
    b["hearts_1"].stamp(HEART_5, 6, 7)
    b["hearts_2"] = badge(HEART_5, 3, 1)
    b["hearts_2"].stamp(HEART_5, 6, 6)
    b["hearts_3"] = badge(HEART_5, 6, 1)
    b["hearts_3"].stamp(HEART_5, 1, 7)
    b["hearts_4"] = badge(HEART_5, 2, 3)
    b["hearts_4"].stamp(HEART_5, 6, 8)
    clips = {
        "heart": ["heart_s", "heart_l"],
        "zzz": ["z_0", "z_1", "z_2", "z_3", "z_4"],
        "sparkle": ["spark_0", "spark_1"],
        "hearts": ["hearts_0", "hearts_1", "hearts_2", "hearts_3", "hearts_4"],
    }
    return b, clips


# Face crops (x, y, w, h) used by the minimal / limited-width presentations.
SIT_CROP = (4, 1, 24, 22)
LOAF_CROP = (1, 8, 24, 22)
CLIP_CROPS = {"idle": SIT_CROP, "blink": SIT_CROP, "happy": SIT_CROP, "love": SIT_CROP, "sleep": LOAF_CROP}
BADGE_FOR_CLIP = {"idle": "heart", "blink": "heart", "happy": "sparkle", "love": "hearts", "sleep": "zzz"}
