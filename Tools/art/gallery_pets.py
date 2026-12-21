"""Galleria di Isolina: 12 pet disegnati a mano in 4 categorie, ognuno con una posa vera
per ogni animazione (come Nuvola, Achille e Leo).

    python3 Tools/art/gallery_pets.py                 # scrive BuiltIn/Gallery/*.generated.swift
    python3 Tools/art/gallery_pets.py --preview DIR   # + anteprime GIF (serve Pillow)

Ogni pet: 32 x 32, al massimo 15 colori più il trasparente. Clip a 1 fps con cicli di
1, 2, 5 o 10 passi; a 4 fps 8 passi per le animazioni vivaci e 20 per quelle calme.
"""
from __future__ import annotations

import os
import sys
from dataclasses import dataclass, replace

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from rig import Grid, part, ring, shade_bottom  # noqa: E402
from house_dogs import (C, DROP, DUST, E, HEART, HEART_5, NOTE, POLY, SPARK, SPARK_L, Z_L, Z_S,  # noqa: E402
                        fx)

KINDS = ("idle", "blink", "sleep", "eat", "run", "happy", "love", "tired", "dance", "wave", "stretch")
LIVELY = ("eat", "run", "happy", "love", "dance", "wave")
CATEGORIES = [("dogsCats", "Cani e gatti"), ("cuddly", "Animali teneri"), ("fantasy", "Fantasy"),
              ("food", "Cibo kawaii")]
FX_COLORS = {"h": 0xFF6FA0, "y": 0xFFE28A, "z": 0xA9D8FF, "q": 0xC9A8F8, "k": 0xC98A5A}


@dataclass(frozen=True)
class Pose:
    dy: int = 0           # tutto il pet (salto: negativo = su)
    breathe: bool = False  # espira: testa giù di 1
    eyes: str = "open"     # open, closed, happy, half, heart
    mouth: str = "shut"    # shut, open, yawn, chew, tongue
    arm: str = ""          # "", r1, r2, r3 (zampa destra alzata), l1..l3 (sinistra), up (tutte e due)
    sway: int = 0          # testa e busto spostati di lato (ballo)
    lie: bool = False      # sdraiato (dorme, stanco)
    head_dy: int = 0       # testa più in basso (mangia)
    lean: int = 0          # corsa: testa in avanti


class Pet:
    key = ""
    name = ""
    category = ""
    species = ""
    base: list[tuple[str, int]] = []
    fx_alias: dict[str, str] = {}
    eye_xs = (10, 20)
    eye_y = 10
    eye_w = 2
    eye_h = 3
    mouth_xy = (15, 17)    # angolo in alto a sinistra di una bocca larga 2
    lie_head = (0, 7)      # spostamento della testa da sdraiato
    paw_y = 19.0           # altezza della zampa alzata (r1)
    has_body_paws = True

    # -- palette
    def __init__(self) -> None:
        syms = [s for s, _ in self.base]
        pal = list(self.base)
        for s, c in FX_COLORS.items():
            if s in self.fx_alias or s in syms:
                continue
            pal.append((s, c))
        assert len(pal) <= 15, f"{self.key}: {len(pal)} colori"
        self.palette = pal
        self.T = {s: i + 1 for i, (s, _) in enumerate(pal)}
        for s, alias in self.fx_alias.items():
            self.T[s] = self.T[alias]

    def c(self, sym: str) -> int:
        return self.T[sym]

    # -- da ridefinire
    def body_sit(self, g: Grid, p: Pose) -> None: ...
    def body_lie(self, g: Grid, p: Pose) -> None: ...
    def head(self, g: Grid, ox: int, oy: int, p: Pose) -> None: ...
    def front(self, g: Grid, ox: int, oy: int, p: Pose) -> None: ...  # dopo occhi/bocca (oggetti in mano)

    @property
    def lid(self) -> int:
        return self.c("f")

    @property
    def mouth_bg(self) -> int:
        return self.c("f")

    # -- disegno
    def draw(self, p: Pose = Pose()) -> Grid:
        g = Grid()
        if p.lie:
            self.body_lie(g, p)
            ox, oy = self.lie_head
        else:
            self.body_sit(g, p)
            ox, oy = p.sway + p.lean, (1 if p.breathe else 0) + p.head_dy
        self.head(g, ox, oy, p)
        self.eyes(g, ox, oy, p.eyes)
        if p.mouth != "shut":
            self.mouth(g, ox, oy, p.mouth)
        if p.arm and not p.lie:
            self.arms(g, p.arm, ox, oy)
        self.front(g, ox, oy, p)
        return g.shifted(0, p.dy) if p.dy else g

    def eyes(self, g: Grid, ox: int, oy: int, state: str) -> None:
        if state == "open":
            return
        e, l, h = self.c("e"), self.c("l"), self.c("h")
        w, hh = self.eye_w, self.eye_h
        for i, x0 in enumerate(self.eye_xs):
            x, y = x0 + ox, self.eye_y + oy
            for dy in range(hh):
                for dx in range(w):
                    g.set(x + dx, y + dy, self.lid)
            low = y + hh - 1
            if state == "closed":
                g.set(x - (1 if i == 0 else 0), low, e)
                for dx in range(w):
                    g.set(x + dx, low, e)
                if i == 1:
                    g.set(x + w, low, e)
            elif state == "half":
                for dx in range(w):
                    g.set(x + dx, low, e)
                    g.set(x + dx, low - 1, e)
            elif state == "happy":
                g.set(x - 1, low, e)
                g.set(x, low - 1, e)
                g.set(x + 1, low - 1, e)
                g.set(x + 2, low, e)
            elif state == "heart":
                hx = x - 1 if i == 0 else x
                for dy, row in enumerate(("h.h", "hhh", ".h.")):
                    for dx, ch in enumerate(row):
                        if ch == "h":
                            g.set(hx + dx, low - 2 + dy, h)

    def mouth(self, g: Grid, ox: int, oy: int, state: str) -> None:
        o, t = self.c("o"), self.c("b")
        mx, my = self.mouth_xy[0] + ox, self.mouth_xy[1] + oy
        for dy in range(3):
            for dx in range(-1, 3):
                if g.get(mx + dx, my + dy) not in (0, o) or dy == 0:
                    g.set(mx + dx, my + dy, self.mouth_bg)
        pats = {
            "open": ["oo", "tt"],
            "tongue": ["oo", ".t"],
            "chew": [".o", "o."],
            "yawn": [".oo.", "otto", ".oo."],
        }
        rows = pats[state]
        x0 = mx - 1 if state == "yawn" else mx
        for dy, row in enumerate(rows):
            for dx, ch in enumerate(row):
                if ch == "o":
                    g.set(x0 + dx, my + dy, o)
                elif ch == "t":
                    g.set(x0 + dx, my + dy, t)

    shoulder = (6.0, 21.0)  # spalla destra rispetto al centro (dx, y)

    def arms(self, g: Grid, arm: str, ox: int, oy: int) -> None:
        f = self.c("f")
        s = self.c("s") if "s" in self.T else f
        levels = {"1": 0.0, "2": -3.0, "3": -6.0}
        todo = [("r", "3"), ("l", "3")] if arm == "up" else [(arm[0], arm[1])]
        for side, lv in todo:
            k = 1 if side == "r" else -1
            x = 16 + k * (9.0 + (0.6 if lv == "3" else 0.0)) + ox
            y = self.paw_y + levels[lv] + oy
            sx, sy = 16 + k * self.shoulder[0] + ox, self.shoulder[1] + oy
            limb = C([(sx, sy), (x, y)], 1.1)
            paw = E(x, y, 1.7, 1.6)
            part(g, limb | paw, f)
            shade_bottom(g, paw, f, s)


# ------------------------------------------------------------------ helpers

def at(ox: float, oy: float):
    def e(cx, cy, rx, ry):
        return E(cx + ox, cy + oy, rx, ry)

    def poly(pts):
        return POLY([(x + ox, y + oy) for x, y in pts])

    def cap(pts, r):
        return C([(x + ox, y + oy) for x, y in pts], r)
    return e, poly, cap


def eyes_open(g: Grid, xs, y: int, eye: int, shine: int, h: int = 3, w: int = 2, dark: int | None = None) -> None:
    for x in xs:
        for dy in range(h):
            for dx in range(w):
                g.set(x + dx, y + dy, eye)
        g.set(x, y, shine)
        if dark is not None:
            g.set(x + w - 1, y + h - 1, dark)


def loaf(pet: Pet, g: Grid, wide: float = 10.0) -> None:
    f, s = pet.c("f"), pet.c("s")
    body = E(16, 25.6, wide, 4.4)
    part(g, body, f)
    shade_bottom(g, body, f, s)
    for x in (10.6, 14.2):
        paw = E(x, 29.4, 1.9, 1.1)
        part(g, paw, f)
        shade_bottom(g, paw, f, s)


# ================================================================== Cani e gatti

class Bao(Pet):
    key, name, category, species = "bao", "Bao", "dogsCats", "carlino"
    base = [("o", 0x4A3530), ("f", 0xEDCFA4), ("s", 0xCFA977), ("m", 0x3E3331), ("M", 0x5E4F4B),
            ("t", 0xF28A9A), ("e", 0x231A1E), ("l", 0xFFFFFF), ("b", 0xFF9DB6)]
    eye_xs, eye_y = (9, 21), 10
    mouth_xy = (15, 17)
    lie_head = (0, 7)

    @property
    def mouth_bg(self):
        return self.c("m")

    def body_sit(self, g, p):
        f, s = self.c("f"), self.c("s")
        body = E(16, 23.8, 7.4, 6.0)
        part(g, body, f)
        shade_bottom(g, body, f, s)
        for k in (-1, 1):
            paw = E(16 + k * 3.4, 29.0, 2.2, 1.4)
            part(g, paw, f)
            shade_bottom(g, paw, f, s)

    def body_lie(self, g, p):
        loaf(self, g, 10.4)

    def head(self, g, ox, oy, p):
        e, poly, _ = at(ox, oy)
        f, s, m, mm, o = self.c("f"), self.c("s"), self.c("m"), self.c("M"), self.c("o")
        for k in (-1, 1):
            part(g, poly([(16 + k * 5.6, 5.6), (16 + k * 9.8, 5.4), (16 + k * 9.2, 10.0)]), m)
        head = e(16, 12.6, 9.2, 7.2)
        part(g, head, f)
        shade_bottom(g, head, f, s)
        for x in (13, 14, 17, 18):
            g.set(x + ox, 8 + oy, s)
        for x in (14, 15, 16, 17):
            g.set(x + ox, 9 + oy, s)
        g.paint(e(16, 15.6, 4.6, 3.0), m)
        g.paint_where(e(16, 14.6, 3.2, 1.2), mm, (m,))
        g.set(15 + ox, 14 + oy, o)
        g.set(16 + ox, 14 + oy, o)
        t = self.c("t")
        g.set(15 + ox, 17 + oy, t)
        g.set(16 + ox, 17 + oy, t)
        g.set(16 + ox, 18 + oy, t)
        eyes_open(g, (9 + ox, 21 + ox), 10 + oy, self.c("e"), self.c("l"))
        g.set(8 + ox, 14 + oy, self.c("b"))
        g.set(23 + ox, 14 + oy, self.c("b"))


class Kiko(Pet):
    key, name, category, species = "kiko", "Kiko", "dogsCats", "shiba inu"
    base = [("o", 0x5A3426), ("f", 0xEC9A5C), ("s", 0xCC7A42), ("w", 0xFFF4E6), ("W", 0xEADCCB),
            ("i", 0xF7B9A4), ("n", 0x2A1E24), ("e", 0x2A1E24), ("l", 0xFFFFFF), ("b", 0xFF9DB6)]
    eye_xs, eye_y = (10, 20), 10
    mouth_xy = (15, 17)

    @property
    def mouth_bg(self):
        return self.c("w")

    def tail(self, g, oy=0.0):
        f, w = self.c("f"), self.c("w")
        tail = C([(22.5, 24.0 + oy), (26.2, 22.0 + oy), (26.4, 17.8 + oy), (23.8, 17.2 + oy), (22.6, 19.4 + oy)], 1.5)
        part(g, tail, f)
        g.paint_where(C([(25.2, 19.6 + oy), (24.2, 18.8 + oy)], 0.8), w, (f,))

    def body_sit(self, g, p):
        f, s, w, ws = self.c("f"), self.c("s"), self.c("w"), self.c("W")
        self.tail(g)
        body = E(16, 24.0, 6.8, 5.8)
        part(g, body, f)
        shade_bottom(g, body, f, s)
        g.paint_where(E(16, 23.4, 3.6, 4.2), w, (f,))
        for k in (-1, 1):
            paw = E(16 + k * 3.0, 29.0, 2.0, 1.4)
            part(g, paw, w)
            shade_bottom(g, paw, w, ws)

    def body_lie(self, g, p):
        f, s, w = self.c("f"), self.c("s"), self.c("w")
        tail = C([(24.0, 27.0), (27.6, 26.0), (28.4, 23.0)], 1.5)
        part(g, tail, f)
        g.paint_where(E(28.2, 23.4, 1.2, 1.2), w, (f,))
        loaf(self, g, 10.2)
        for x in (10.6, 14.2):
            g.paint_where(E(x, 29.4, 1.9, 1.1), w, (f, s))

    def head(self, g, ox, oy, p):
        e, poly, _ = at(ox, oy)
        f, s, w, ws, i, n, o = (self.c(k) for k in ("f", "s", "w", "W", "i", "n", "o"))
        for k in (-1, 1):
            part(g, poly([(16 + k * 3.2, 6.4), (16 + k * 7.8, 1.6), (16 + k * 8.6, 8.6)]), f)
            g.paint_where(poly([(16 + k * 5.0, 6.6), (16 + k * 7.6, 3.6), (16 + k * 7.9, 7.8)]), i, (f,))
        head = e(16, 12.8, 8.6, 7.0)
        part(g, head, f)
        g.paint_where(e(16, 16.0, 7.0, 3.4), w, (f,))
        g.paint_where(e(16, 15.0, 3.0, 2.2), w, (f,))
        shade_bottom(g, head, w, ws)
        for x in (10, 11, 20, 21):
            g.set(x + ox, 8 + oy, w)
        for x, y in ((15, 15), (16, 15), (15, 16), (16, 16)):
            g.set(x + ox, y + oy, n)
        for x, y in ((14, 17), (17, 17), (15, 18), (16, 18)):
            g.set(x + ox, y + oy, o)
        eyes_open(g, (10 + ox, 20 + ox), 10 + oy, self.c("e"), self.c("l"))
        g.set(8 + ox, 14 + oy, self.c("b"))
        g.set(23 + ox, 14 + oy, self.c("b"))


class Luna(Pet):
    key, name, category, species = "luna", "Luna", "dogsCats", "gatto siamese"
    base = [("o", 0x4A3530), ("f", 0xF7EEE2), ("s", 0xE6D5C0), ("d", 0x6B4A3A), ("D", 0x8D6A55),
            ("n", 0xE79AA5), ("e", 0x4FA2E8), ("E", 0x2A5E9E), ("l", 0xFFFFFF), ("b", 0xFF9DB6)]
    eye_xs, eye_y = (10, 20), 10
    mouth_xy = (15, 17)

    @property
    def mouth_bg(self):
        return self.c("d")

    def eyes(self, g, ox, oy, state):
        if state == "open":
            return
        # occhi chiusi/felici scuri, non azzurri
        saved = self.T["e"]
        self.T["e"] = self.c("o")
        super().eyes(g, ox, oy, state)
        self.T["e"] = saved

    def body_sit(self, g, p):
        f, s, d = self.c("f"), self.c("s"), self.c("d")
        part(g, C([(21.5, 27.0), (26.0, 26.0), (27.4, 22.0), (26.6, 18.0)], 1.3), d)
        body = E(16, 24.2, 6.4, 5.6)
        part(g, body, f)
        shade_bottom(g, body, f, s)
        for k in (-1, 1):
            part(g, E(16 + k * 2.8, 29.0, 1.9, 1.4), d)

    def body_lie(self, g, p):
        f, s, d = self.c("f"), self.c("s"), self.c("d")
        part(g, C([(24.0, 28.0), (28.0, 27.4), (29.4, 24.6)], 1.3), d)
        body = E(16, 25.6, 10.0, 4.4)
        part(g, body, f)
        shade_bottom(g, body, f, s)
        for x in (10.6, 14.2):
            part(g, E(x, 29.4, 1.9, 1.1), d)

    def head(self, g, ox, oy, p):
        e, poly, _ = at(ox, oy)
        f, s, d, dl, n, o = (self.c(k) for k in ("f", "s", "d", "D", "n", "o"))
        for k in (-1, 1):
            part(g, poly([(16 + k * 3.0, 6.8), (16 + k * 8.0, 1.8), (16 + k * 8.6, 9.0)]), d)
            g.paint_where(poly([(16 + k * 5.0, 6.8), (16 + k * 7.4, 4.2), (16 + k * 7.6, 8.0)]), dl, (d,))
        head = e(16, 13.0, 8.4, 6.8)
        part(g, head, f)
        shade_bottom(g, head, f, s)
        g.paint_where(e(16, 15.6, 4.0, 3.0), dl, (f, s))
        g.paint_where(e(16, 16.2, 2.8, 2.2), d, (f, s, dl))
        g.set(15 + ox, 15 + oy, n)
        g.set(16 + ox, 15 + oy, n)
        g.set(15 + ox, 17 + oy, o)
        g.set(16 + ox, 17 + oy, o)
        eyes_open(g, (10 + ox, 20 + ox), 10 + oy, self.c("e"), self.c("l"), dark=self.c("E"))
        g.set(8 + ox, 14 + oy, self.c("b"))
        g.set(23 + ox, 14 + oy, self.c("b"))


# ================================================================== Animali teneri

class Capi(Pet):
    key, name, category, species = "capi", "Capi", "cuddly", "capibara"
    base = [("o", 0x4A3428), ("f", 0xBF9064), ("s", 0x9E7249), ("m", 0x8A623F), ("n", 0x4A3428),
            ("u", 0xFFB43C), ("U", 0xF29424), ("g", 0x7CC56B), ("e", 0x2A1E24), ("l", 0xFFFFFF), ("b", 0xFF9DB6)]
    fx_alias = {"y": "u"}
    eye_xs, eye_y, eye_h = (10, 20), 10, 2
    mouth_xy = (15, 18)

    @property
    def mouth_bg(self):
        return self.c("m")

    def body_sit(self, g, p):
        f, s = self.c("f"), self.c("s")
        body = E(16, 23.8, 9.0, 6.2)
        part(g, body, f)
        shade_bottom(g, body, f, s)
        for k in (-1, 1):
            paw = E(16 + k * 4.0, 29.0, 2.0, 1.3)
            part(g, paw, f)
            shade_bottom(g, paw, f, s)

    def body_lie(self, g, p):
        loaf(self, g, 11.0)

    def head(self, g, ox, oy, p):
        e, _, _ = at(ox, oy)
        f, s, m, n, o, u, us, gr = (self.c(k) for k in ("f", "s", "m", "n", "o", "u", "U", "g"))
        for k in (-1, 1):
            part(g, e(16 + k * 6.4, 7.4, 1.7, 1.5), s)
        head = e(16, 12.8, 8.4, 6.4) | e(16, 15.2, 6.4, 4.6)
        part(g, head, f)
        shade_bottom(g, head, f, s)
        g.paint_where(e(16, 16.4, 4.6, 2.6), m, (f, s))
        g.set(14 + ox, 15 + oy, n)
        g.set(17 + ox, 15 + oy, n)
        g.set(15 + ox, 18 + oy, o)
        g.set(16 + ox, 18 + oy, o)
        eyes_open(g, (10 + ox, 20 + ox), 10 + oy, self.c("e"), self.c("l"), h=2)
        g.set(8 + ox, 13 + oy, self.c("b"))
        g.set(23 + ox, 13 + oy, self.c("b"))
        yz = e(16, 4.6, 2.4, 2.2)
        part(g, yz, u)
        shade_bottom(g, yz, u, us)
        for x, y in ((17, 2), (18, 1), (18, 2)):
            g.set(x + ox, y + oy, gr)


class Koko(Pet):
    key, name, category, species = "koko", "Koko", "cuddly", "koala"
    base = [("o", 0x45404F), ("f", 0xB0B0C0), ("s", 0x8F8FA4), ("w", 0xEEEEF4), ("W", 0xD8D8E4),
            ("n", 0x3C3440), ("N", 0x5A5260), ("e", 0x2A1E24), ("l", 0xFFFFFF), ("b", 0xFF9DB6)]
    eye_xs, eye_y, eye_h = (10, 20), 11, 2
    mouth_xy = (15, 18)

    def body_sit(self, g, p):
        f, s, w = self.c("f"), self.c("s"), self.c("w")
        body = E(16, 24.2, 6.6, 5.6)
        part(g, body, f)
        shade_bottom(g, body, f, s)
        g.paint_where(E(16, 24.6, 3.8, 4.0), w, (f,))
        for k in (-1, 1):
            paw = E(16 + k * 3.2, 29.0, 2.0, 1.4)
            part(g, paw, f)
            shade_bottom(g, paw, f, s)

    def body_lie(self, g, p):
        loaf(self, g, 10.2)

    def head(self, g, ox, oy, p):
        e, _, _ = at(ox, oy)
        f, s, w, n, nl, o = (self.c(k) for k in ("f", "s", "w", "n", "N", "o"))
        for k in (-1, 1):
            part(g, e(16 + k * 8.4, 8.2, 4.0, 3.8), f)
            g.paint_where(e(16 + k * 8.6, 8.6, 2.4, 2.2), w, (f,))
        head = e(16, 13.4, 8.2, 6.8)
        part(g, head, f)
        shade_bottom(g, head, f, s)
        part(g, e(16, 14.6, 1.9, 2.6), n, o)
        g.set(15 + ox, 13 + oy, nl)
        eyes_open(g, (10 + ox, 20 + ox), 11 + oy, self.c("e"), self.c("l"), h=2)
        g.set(9 + ox, 15 + oy, self.c("b"))
        g.set(22 + ox, 15 + oy, self.c("b"))


class Lilo(Pet):
    key, name, category, species = "lilo", "Lilo", "cuddly", "lontra"
    base = [("o", 0x4A3022), ("f", 0xA36E49), ("s", 0x845535), ("c", 0xF4DFC0), ("C", 0xE2C49F),
            ("n", 0x3A2A26), ("p", 0xFFB9C9), ("P", 0xF58DAF), ("e", 0x2A1E24), ("l", 0xFFFFFF), ("b", 0xFF9DB6)]
    fx_alias = {"h": "P"}
    eye_xs, eye_y, eye_h = (10, 20), 8, 2
    mouth_xy = (15, 15)
    lie_head = (-6, 9)
    paw_y = 18.0

    @property
    def lid(self):
        return self.c("f")

    @property
    def mouth_bg(self):
        return self.c("c")

    def shell(self, g, x, y):
        pk, ps = self.c("p"), self.c("P")
        part(g, E(x, y, 2.8, 2.2), pk)
        for px, py in ((x - 1, y), (x + 1, y), (x, y + 1)):
            g.set(int(px), int(py), ps)

    def body_sit(self, g, p):
        f, s, cr = self.c("f"), self.c("s"), self.c("c")
        part(g, C([(20.5, 28.0), (25.0, 28.6), (27.6, 27.0)], 1.4), f)
        body = C([(16, 18.6), (16, 25.4)], 6.2)
        part(g, body, f)
        shade_bottom(g, body, f, s)
        g.paint_where(C([(16, 19.6), (16, 25.6)], 3.8), cr, (f,))
        for k in (-1, 1):
            part(g, E(16 + k * 3.4, 30.0, 2.0, 1.2), f)

    def body_lie(self, g, p):
        # galleggia a pancia in su, con la conchiglia sulla pancia
        f, s, cr = self.c("f"), self.c("s"), self.c("c")
        body = C([(12.0, 24.0), (25.0, 24.0)], 4.6)
        part(g, body, f)
        shade_bottom(g, body, f, s)
        g.paint_where(C([(13.0, 22.6), (24.0, 22.6)], 2.6), cr, (f,))
        for x in (20.0, 24.0):
            part(g, E(x, 19.6, 1.3, 1.6), f)
        part(g, C([(28.0, 24.6), (30.6, 22.6)], 1.3), f)
        self.shell(g, 18, 21)

    def head(self, g, ox, oy, p):
        e, _, _ = at(ox, oy)
        f, s, cr, cs, n, o = (self.c(k) for k in ("f", "s", "c", "C", "n", "o"))
        for k in (-1, 1):
            part(g, e(16 + k * 6.2, 6.6, 1.6, 1.4), s)
        head = e(16, 11.0, 7.6, 6.0)
        part(g, head, f)
        shade_bottom(g, head, f, s)
        g.paint_where(e(16, 13.6, 5.2, 3.0), cr, (f, s))
        for x, y in ((15, 12), (16, 12), (15, 13), (16, 13)):
            g.set(x + ox, y + oy, n)
        g.set(15 + ox, 15 + oy, o)
        g.set(16 + ox, 15 + oy, o)
        for x in (11, 12, 19, 20):
            g.set(x + ox, 14 + oy, cs)
        eyes_open(g, (10 + ox, 20 + ox), 8 + oy, self.c("e"), self.c("l"), h=2)
        g.set(9 + ox, 12 + oy, self.c("b"))
        g.set(22 + ox, 12 + oy, self.c("b"))

    def front(self, g, ox, oy, p):
        if p.lie or p.arm:
            return
        if p.head_dy:  # mangia: niente conchiglia
            return
        self.shell(g, 16 + p.sway, 21 + (1 if p.breathe else 0))
        f = self.c("f")
        for k in (-1, 1):
            part(g, E(16 + p.sway + k * 2.6, 21.8 + (1 if p.breathe else 0), 1.3, 1.1), f)


class Food(Pet):
    """Il cibo non si sdraia: per dormire si abbassa un poco e chiude gli occhi."""
    lie_head = (0, 1)

    def body_sit(self, g, p):
        pass

    def body_lie(self, g, p):
        pass

    def draw(self, p=Pose()):
        g = Grid()
        ox = p.sway + p.lean if not p.lie else 0
        oy = (1 if p.breathe else 0) if not p.lie else getattr(self, "lie_oy", 1)
        self.shape(g, ox, oy, p)
        self.eyes(g, ox, oy, p.eyes)
        if p.mouth != "shut":
            self.mouth(g, ox, oy, p.mouth)
        if p.arm and not p.lie:
            self.arms(g, p.arm, ox, oy)
        return g.shifted(0, p.dy) if p.dy else g



# ================================================================== Fantasy

class Gelly(Food):
    key, name, category, species = "gelly", "Gelly", "fantasy", "slime"
    base = [("o", 0x3B8A70), ("f", 0xA4EBCD), ("s", 0x79D3AE), ("H", 0xEDFFF7), ("e", 0x2A1E24),
            ("l", 0xFFFFFF), ("b", 0xFF9DB6), ("y", 0xFFD66B), ("Y", 0xF2B33F)]
    eye_xs, eye_y = (11, 19), 18
    mouth_xy = (15, 22)
    paw_y = 22.0
    lie_oy = 4

    def shape(self, g, ox, oy, p):
        e, poly, _ = at(ox, oy)
        f, s, hl, y, ys, o = (self.c(k) for k in ("f", "s", "H", "y", "Y", "o"))
        if p.lie:
            blob = E(16, 25.0, 12.6, 5.2) | E(16, 21.0, 8.6, 4.4) | E(16, 17.4, 3.0, 2.4)
            crown_dy = 14.0
        else:
            blob = e(16, 22.6, 11.0, 7.6) | e(16, 17.0, 8.0, 7.0) | e(16, 11.0, 3.6, 4.0) | e(16, 8.2, 1.6, 2.0)
            crown_dy = oy
        part(g, blob, f)
        shade_bottom(g, blob, f, s, depth=2)
        if p.lie:
            g.paint_where(E(9.4, 22.6, 1.6, 1.2), hl, (f,))
        else:
            g.paint_where(e(10.6, 15.6, 1.8, 2.4), hl, (f,))
            g.set(12 + ox, 12 + oy, hl)
            g.set(13 + ox, 11 + oy, hl)
        cx = 0 if p.lie else ox
        crown = POLY([(12.6 + cx, 3.6 + crown_dy), (13.4 + cx, 0.6 + crown_dy), (14.8 + cx, 2.6 + crown_dy),
                      (16.0 + cx, 0.2 + crown_dy), (17.2 + cx, 2.6 + crown_dy), (18.6 + cx, 0.6 + crown_dy),
                      (19.4 + cx, 3.6 + crown_dy)])
        part(g, crown, y)
        shade_bottom(g, crown, y, ys)
        eyes_open(g, (11 + ox, 19 + ox), 18 + oy, self.c("e"), self.c("l"))
        if p.mouth == "shut":
            for x, yy in ((15, 22), (16, 23), (17, 22)):
                g.set(x + ox, yy + oy, o)
        g.set(9 + ox, 22 + oy, self.c("b"))
        g.set(23 + ox, 22 + oy, self.c("b"))


class Fiammy(Pet):
    key, name, category, species = "fiammy", "Fiammy", "fantasy", "fenice"
    base = [("o", 0x7A2E2A), ("f", 0xFF6E5A), ("s", 0xE04B45), ("r", 0xFFA24C), ("Y", 0xFFE07A),
            ("k", 0xFFC34D), ("e", 0x2A1E24), ("l", 0xFFFFFF), ("b", 0xFF9DB6)]
    fx_alias = {"y": "Y", "q": "r"}
    eye_xs, eye_y = (11, 19), 13
    mouth_xy = (15, 17)
    paw_y = 19.0

    def body_sit(self, g, p):
        pass

    def body_lie(self, g, p):
        pass

    def bird(self, g, ox, oy, flat, p):
        e, poly, _ = at(ox, oy)
        f, s, r, ye, bk = (self.c(k) for k in ("f", "s", "r", "Y", "k"))
        for pts in ([(13.4, 8.0), (11.8, 2.4), (15.4, 5.6)], [(15.0, 7.0), (16.2, 0.4), (17.4, 7.0)],
                    [(16.6, 5.6), (20.4, 2.0), (18.8, 8.0)]):
            part(g, poly(pts), r)
        g.paint_where(poly([(15.4, 6.0), (16.2, 2.4), (17.0, 6.0)]), ye, (r,))
        for k in (-1, 1):
            part(g, POLY([(16 + k * 6.0, 24.0), (16 + k * 12.0, 27.6), (16 + k * 8.0, 28.6)]), r)
        body = e(16, 18.6, 8.6, 8.8) if not flat else e(16, 19.4, 9.4, 8.0)
        part(g, body, f)
        shade_bottom(g, body, f, s)
        g.paint_where(e(16, 22.6, 5.0, 4.6), ye, (f, s))
        if not p.arm:
            for k in (-1, 1):
                part(g, e(16 + k * 7.4, 18.6, 1.0, 1.0) | POLY([(16 + k * 7.4 + ox, 15.6 + oy),
                                                                  (16 + k * 11.0 + ox, 19.4 + oy),
                                                                  (16 + k * 7.4 + ox, 22.4 + oy)]), r)
        part(g, poly([(14.6, 16.6), (17.4, 16.6), (16.0, 18.6)]), bk)
        for k in (-1, 1):
            part(g, E(16 + k * 2.6, 28.4, 1.4, 0.9), bk)
        eyes_open(g, (11 + ox, 19 + ox), 13 + oy, self.c("e"), self.c("l"))
        g.set(9 + ox, 17 + oy, self.c("b"))
        g.set(23 + ox, 17 + oy, self.c("b"))

    def head(self, g, ox, oy, p):
        self.bird(g, ox, oy if not p.lie else 1, p.lie, p)

    def draw(self, p=Pose()):
        g = Grid()
        ox, oy = (p.sway + p.lean, (1 if p.breathe else 0) + p.head_dy) if not p.lie else (0, 1)
        self.head(g, ox, oy, p)
        self.eyes(g, ox, oy, p.eyes)
        if p.mouth != "shut":
            self.beak_open(g, ox, oy, p.mouth)
        if p.arm and not p.lie:
            self.wings(g, p.arm, ox, oy)
        return g.shifted(0, p.dy) if p.dy else g

    def beak_open(self, g, ox, oy, state):
        bk, o, t = self.c("k"), self.c("o"), self.c("b")
        part(g, POLY([(14.4 + ox, 16.4 + oy), (17.6 + ox, 16.4 + oy), (16.0 + ox, 17.6 + oy)]), bk)
        part(g, POLY([(14.8 + ox, 18.4 + oy), (17.2 + ox, 18.4 + oy), (16.0 + ox, 19.8 + oy)]), bk)
        if state in ("open", "yawn", "tongue"):
            g.set(15 + ox, 18 + oy, t)
            g.set(16 + ox, 18 + oy, t)
        del o

    def wings(self, g, arm, ox, oy):
        r = self.c("r")
        sides = ["r", "l"] if arm == "up" else [arm[0]]
        lv = 3 if arm == "up" else int(arm[1])
        for side in sides:
            k = 1 if side == "r" else -1
            up = {1: 0.0, 2: -3.0, 3: -5.6}[lv]
            part(g, POLY([(16 + k * 7.0 + ox, 17.6 + oy), (16 + k * 12.4 + ox, 13.0 + oy + up),
                          (16 + k * 8.0 + ox, 21.0 + oy)]), r)


class Kitsu(Pet):
    key, name, category, species = "kitsu", "Kitsu", "fantasy", "kitsune"
    base = [("o", 0x5B4A6B), ("f", 0xFBF7FF), ("s", 0xE2DAF0), ("p", 0xFF8FB8), ("P", 0xFFC2D6),
            ("e", 0x2A1E24), ("l", 0xFFFFFF), ("b", 0xFF9DB6), ("r", 0xE0567A)]
    fx_alias = {"h": "p"}
    eye_xs, eye_y, eye_h = (10, 20), 13, 2
    mouth_xy = (15, 17)
    paw_y = 21.0

    def tails(self, g, lie=False):
        f, s, pk = self.c("f"), self.c("s"), self.c("p")
        if lie:
            sets = (([(18.0, 27.6), (25.0, 28.0), (29.4, 25.0)], 2.2), ([(18.0, 26.6), (24.6, 23.8), (28.0, 19.6)], 2.4))
        else:
            sets = (([(19.0, 26.4), (25.6, 26.0), (29.4, 22.6)], 2.4), ([(19.0, 25.4), (25.4, 21.4), (28.4, 16.4)], 2.6),
                    ([(18.6, 24.0), (23.6, 17.0), (25.6, 11.4)], 2.4))
        for pts, r in sets:
            tl = C(pts, r)
            part(g, tl, f)
            shade_bottom(g, tl, f, s)
            ex, ey = pts[-1]
            g.paint_where(E(ex, ey, 2.4, 2.4) & tl, pk, (f, s))

    def body_sit(self, g, p):
        f, s = self.c("f"), self.c("s")
        self.tails(g)
        body = E(16, 24.6, 5.6, 5.2)
        part(g, body, f)
        shade_bottom(g, body, f, s)
        for k in (-1, 1):
            paw = E(16 + k * 2.6, 29.2, 1.8, 1.3)
            part(g, paw, f)
            shade_bottom(g, paw, f, s)

    def body_lie(self, g, p):
        self.tails(g, lie=True)
        loaf(self, g, 9.6)

    def head(self, g, ox, oy, p):
        e, poly, _ = at(ox, oy)
        f, s, pk, pl, r, o = (self.c(k) for k in ("f", "s", "p", "P", "r", "o"))
        for k in (-1, 1):
            part(g, poly([(16 + k * 2.4, 9.0), (16 + k * 7.6, 3.2), (16 + k * 8.8, 11.0)]), f)
            g.paint_where(poly([(16 + k * 4.4, 9.2), (16 + k * 7.2, 5.6), (16 + k * 7.8, 10.0)]), pl, (f,))
        head = e(16, 14.0, 7.6, 6.0) | poly([(8.2, 14.6), (5.6, 17.0), (10.6, 18.2)]) | \
            poly([(23.8, 14.6), (26.4, 17.0), (21.4, 18.2)])
        part(g, head, f)
        shade_bottom(g, head, f, s)
        for x, y, c in ((15, 10, r), (16, 10, r), (15, 9, pk), (16, 9, pk)):
            g.set(x + ox, y + oy, c)
        eyes_open(g, (10 + ox, 20 + ox), 13 + oy, self.c("e"), self.c("l"), h=2)
        g.set(9 + ox, 13 + oy, r)
        g.set(22 + ox, 13 + oy, r)
        g.set(15 + ox, 17 + oy, o)
        g.set(16 + ox, 17 + oy, o)
        g.set(9 + ox, 16 + oy, self.c("b"))
        g.set(22 + ox, 16 + oy, self.c("b"))


# ================================================================== Cibo kawaii

class Boba(Food):
    key, name, category, species = "boba", "Boba", "food", "bubble tea"
    base = [("o", 0x6B4A3A), ("f", 0xEBC9A6), ("s", 0xD4A87F), ("w", 0xFFFFFF), ("c", 0xE6F0FA),
            ("k", 0x4A3434), ("K", 0x6E5050), ("p", 0xFF8FB8), ("e", 0x2A1E24), ("l", 0xFFFFFF), ("b", 0xFF9DB6)]
    fx_alias = {"h": "p", "q": "c"}
    eye_xs, eye_y = (11, 19), 15
    mouth_xy = (15, 19)
    paw_y = 20.0

    def shape(self, g, ox, oy, p):
        e, poly, cap = at(ox, oy)
        f, s, w, lid, pe, pel, st, o = (self.c(k) for k in ("f", "s", "w", "c", "k", "K", "p", "o"))
        part(g, cap([(18.4, 7.6), (21.0, 1.4)], 1.0), st)
        part(g, e(16, 8.6, 8.0, 2.6) | e(16, 7.0, 5.6, 2.6), lid)
        cup = POLY([(8.0 + ox, 9.6 + oy), (24.0 + ox, 9.6 + oy), (22.2 + ox, 29.6), (9.8 + ox, 29.6)])
        part(g, cup, f)
        shade_bottom(g, cup, f, s)
        for x in range(8, 25):
            if g.get(x + ox, 10 + oy) == f:
                g.set(x + ox, 10 + oy, w)
        for x, y in ((11, 26), (14, 27), (17, 26), (20, 27), (12, 28), (16, 28), (19, 28), (15, 25)):
            g.set(x + ox, y, pe)
            g.set(x + ox + 1, y, pe)
            if g.get(x + ox, y - 1) == f:
                g.set(x + ox, y - 1, pel)
        eyes_open(g, (11 + ox, 19 + ox), 15 + oy, self.c("e"), self.c("l"))
        if p.mouth == "shut":
            for x, y in ((15, 19), (16, 20), (17, 19)):
                g.set(x + ox, y + oy, o)
        g.set(10 + ox, 19 + oy, self.c("b"))
        g.set(21 + ox, 19 + oy, self.c("b"))


class Riso(Food):
    key, name, category, species = "riso", "Riso", "food", "onigiri"
    base = [("o", 0x5A5550), ("f", 0xFFFFFF), ("s", 0xE8E3DA), ("n", 0x2F3B36), ("N", 0x46564E),
            ("u", 0xF27A8E), ("e", 0x2A1E24), ("l", 0xFFFFFF), ("b", 0xFF9DB6)]
    eye_xs, eye_y = (11, 19), 13
    mouth_xy = (15, 17)
    paw_y = 21.0

    def shape(self, g, ox, oy, p):
        e, poly, _ = at(ox, oy)
        f, s, no, nl, um, o = (self.c(k) for k in ("f", "s", "n", "N", "u", "o"))
        # triangolo vero, con gli angoli appena arrotondati
        tri = (poly([(14.6, 3.2), (17.4, 3.2), (29.2, 26.6), (2.8, 26.6)])
               | e(4.8, 25.4, 2.2, 2.0) | e(27.2, 25.4, 2.2, 2.0))
        part(g, tri, f)
        shade_bottom(g, tri, f, s, depth=2)
        g.paint_where(poly([(11.6, 21.0), (20.4, 21.0), (20.4, 29.4), (11.6, 29.4)]), no, (f, s, o))
        for x in range(12, 21):
            g.set(x + ox, 21 + oy, nl)
        part(g, e(16, 9.6, 1.6, 1.4), um)
        eyes_open(g, (11 + ox, 19 + ox), 13 + oy, self.c("e"), self.c("l"))
        if p.mouth == "shut":
            for x, y in ((15, 17), (16, 18), (17, 17)):
                g.set(x + ox, y + oy, o)
        g.set(9 + ox, 17 + oy, self.c("b"))
        g.set(22 + ox, 17 + oy, self.c("b"))


class Cupi(Food):
    key, name, category, species = "cupi", "Cupi", "food", "cupcake"
    base = [("o", 0x6B3F5A), ("f", 0xFFB6D0), ("s", 0xF58DB3), ("w", 0xC9A8F8), ("W", 0xA98AE0),
            ("r", 0xFF5A6E), ("g", 0x6B8E4E), ("y", 0xFFE07A), ("c", 0x9FE0FF), ("e", 0x2A1E24), ("l", 0xFFFFFF),
            ("b", 0xFF9DB6)]
    fx_alias = {"h": "r", "z": "c", "q": "w"}
    eye_xs, eye_y = (12, 18), 21
    mouth_xy = (15, 25)
    paw_y = 23.0

    @property
    def lid(self):
        return self.c("w")

    @property
    def mouth_bg(self):
        return self.c("w")

    def shape(self, g, ox, oy, p):
        e, poly, _ = at(ox, oy)
        f, s, wr, ws, r, gr, y, cy, o = (self.c(k) for k in ("f", "s", "w", "W", "r", "g", "y", "c", "o"))
        wrap = POLY([(7.6 + ox, 18.0 + oy), (24.4 + ox, 18.0 + oy), (22.0 + ox, 29.6), (10.0 + ox, 29.6)])
        part(g, wrap, wr)
        for x in (10, 13, 16, 19, 22):
            for yy in range(19 + oy, 30):
                if g.get(x + ox, yy) == wr:
                    g.set(x + ox, yy, ws)
        fro = e(16, 16.4, 10.4, 4.2) | e(16, 12.4, 7.6, 4.0) | e(16, 8.8, 4.4, 3.2)
        part(g, fro, f)
        shade_bottom(g, fro, f, s)
        for x, yy, c in ((10, 13, y), (21, 12, cy), (14, 9, cy), (19, 16, y), (12, 17, cy), (23, 16, y)):
            g.set(x + ox, yy + oy, c)
        part(g, e(16, 4.4, 2.2, 2.0), r)
        g.set(15 + ox, 3 + oy, self.c("l"))
        g.set(17 + ox, 1 + oy, gr)
        g.set(18 + ox, 0 + oy, gr)
        for xx in (12, 18):
            for dy in range(3):
                for dx in range(2):
                    g.set(xx + ox + dx, 21 + oy + dy, wr)
        eyes_open(g, (12 + ox, 18 + ox), 21 + oy, self.c("e"), self.c("l"))
        if p.mouth == "shut":
            for x, yy in ((15, 25), (16, 26), (17, 25)):
                g.set(x + ox, yy + oy, o)
        g.set(11 + ox, 25 + oy, self.c("b"))
        g.set(21 + ox, 25 + oy, self.c("b"))


PET_CLASSES = [Bao, Kiko, Luna, Capi, Koko, Lilo, Gelly, Fiammy, Kitsu, Boba, Riso, Cupi]


# ================================================================== pose e clip

HOP = [0, -1, -3, -4, -3, -1, 0, 0]
SWAY = [0, 1, 1, 0, 0, -1, -1, 0]
Z_PATH = [(Z_S, 22, 13), (Z_S, 24, 9), (Z_L, 25, 4), (Z_L, 26, 1)]
Z_PATH_FAST = [(Z_S, 22, 13), (Z_S, 22, 11), (Z_S, 24, 9), (Z_S, 24, 7), (Z_L, 25, 4), (Z_L, 25, 3), (Z_L, 26, 1)]


def _zs(i: int, path: list, period: int, gap: int) -> list:
    return [path[a] for a in (i % period, (i + gap) % period) if a < len(path)]


def bowl(pet: Pet, g: Grid, full: int) -> None:
    o, q, k = pet.c("o"), pet.c("q"), pet.c("k")
    cx, y, half = 16.0, 27.2, 5.0
    if full:
        top = E(cx, y - 0.2, half - 1.2, 1.0 + full * 0.3)
        g.paint(ring(top), o)
        g.paint(top, k)
    m = POLY([(cx - half, y), (cx + half, y), (cx + half - 1.4, y + 3.2), (cx - half + 1.4, y + 3.2)])
    part(g, m, q, o)


def frames_of(pet: Pet) -> dict[str, Grid]:
    T = pet.T
    f: dict[str, Grid] = {}
    f["sit"] = pet.draw(Pose())
    f["sit_b"] = pet.draw(Pose(breathe=True))
    f["blink"] = pet.draw(Pose(eyes="closed"))
    f["blink_b"] = pet.draw(Pose(eyes="closed", breathe=True))
    f["happy_sit"] = pet.draw(Pose(eyes="happy"))
    for i in range(5):
        f[f"sleep_{i}"] = fx(pet.draw(Pose(eyes="closed", lie=True, breathe=i % 2 == 1)), _zs(i, Z_PATH, 5, 2), T)
    for i in range(10):
        st = i // 2
        zs = [Z_PATH_FAST[a] for a in (st, (st + 5) % 10) if a < len(Z_PATH_FAST)]
        f[f"sleepf_{i}"] = fx(pet.draw(Pose(eyes="closed", lie=True, breathe=i >= 5)), zs, T)
    f["tired_0"] = fx(pet.draw(Pose(eyes="half", lie=True)), [(DROP, 24, 12)], T)
    f["tired_1"] = pet.draw(Pose(eyes="closed", mouth="yawn", lie=True, breathe=True))
    f["stretch"] = fx(pet.draw(Pose(eyes="closed", arm="up", dy=-1)), [(SPARK, 25, 3)], T)
    f["yawn"] = pet.draw(Pose(eyes="closed", mouth="yawn", breathe=True))
    top = min(y for y in range(32) if any(f["sit"].get(x, y) for x in range(32)))
    room = min(4, top)
    for i, dy in enumerate(HOP):
        hop = -min(-dy, room)
        up = room < 3 and 2 <= i <= 4
        g = pet.draw(Pose(eyes="happy", mouth="open", dy=hop, arm="up" if up else ""))
        if 2 <= i <= 4:
            g = fx(g, [(SPARK, 2, 8 + hop), (SPARK_L, 26, 9 + hop)], T)
        f[f"happy_{i}"] = g
    hearts = [[(HEART, 24, 6)], [(HEART, 24, 4)], [(HEART_5, 24, 2), (HEART, 4, 8)], [(HEART_5, 24, 0), (HEART, 4, 6)],
              [(HEART, 25, 0), (HEART_5, 3, 4)], [(HEART_5, 3, 2)], [(HEART, 4, 0), (HEART, 25, 6)], [(HEART, 25, 6)]]
    for i in range(8):
        eyes = "heart" if 2 <= i <= 5 else "happy"
        g = pet.draw(Pose(eyes=eyes, mouth="tongue" if i % 2 else "shut", breathe=i % 4 == 3))
        f[f"love_{i}"] = fx(g, hearts[i], T)
    for i, sw in enumerate(SWAY):
        g = pet.draw(Pose(eyes="happy", mouth="open", sway=sw, arm="r3" if i < 4 else "l3", dy=-1 if i % 4 == 0 else 0))
        note = (NOTE, 26, 8 - (i % 4)) if i >= 4 else (NOTE, 3, 8 - (i % 4))
        f[f"dance_{i}"] = fx(g, [note], T)
    for i, lv in enumerate([1, 2, 3, 2, 1, 2, 3, 2]):
        f[f"wave_{i}"] = pet.draw(Pose(eyes="happy", mouth="open", arm=f"r{lv}"))
    for i in range(8):
        down = i % 2 == 0
        g = pet.draw(Pose(eyes="closed" if down else "happy", mouth="chew", head_dy=2 if down else 0))
        bowl(pet, g, full=3 - i // 3)
        f[f"eat_{i}"] = g
    SPEED = ["zzz", "...", ".zz"]
    for i in range(8):
        g = pet.draw(Pose(eyes="open", mouth="tongue" if i % 2 else "open", dy=-1 if i % 2 else 0,
                          lean=1 if i % 4 < 2 else 0, arm="r1" if i % 4 in (1, 2) else "l1"))
        items = [(SPEED, 1, 15 + (i % 2)), (SPEED, 0, 21 - (i % 2))]
        if i % 4 in (0, 1):
            items.append((DUST, 3, 28 + (i % 2)))
        f[f"run_{i}"] = fx(g, items, T)
    return f


CLIPS = {
    "idle": ["sit", "sit", "sit_b", "sit_b", "sit", "blink", "sit", "sit_b", "sit_b", "happy_sit"],
    "blink": ["sit", "sit", "sit_b", "sit_b", "blink"],
    "sleep": [f"sleep_{i}" for i in range(5)],
    "tired": ["tired_0", "tired_1"],
    "stretch": ["stretch", "yawn"],
    "happy": ["happy_0", "happy_3"],
    "love": ["love_0", "love_2", "love_3", "love_5", "love_6"],
    "dance": ["dance_1", "dance_5"],
    "wave": ["wave_0", "wave_2"],
    "eat": ["eat_0", "eat_1"],
    "run": ["run_0", "run_2"],
}
_IDLE_F = [("sit_b" if (i % 10) >= 5 else "sit") for i in range(20)]
_IDLE_F[7] = "blink_b"
_IDLE_F[13] = "happy_sit"
_BLINK_F = [("sit_b" if (i % 10) >= 5 else "sit") for i in range(20)]
_BLINK_F[4] = "blink"
_BLINK_F[14] = "blink"
CLIPS_FAST = {
    "idle": _IDLE_F,
    "blink": _BLINK_F,
    "sleep": [f"sleepf_{i % 10}" for i in range(20)],
    "happy": [f"happy_{i}" for i in range(8)],
    "love": [f"love_{i}" for i in range(8)],
    "dance": [f"dance_{i}" for i in range(8)],
    "wave": [f"wave_{i}" for i in range(8)],
    "eat": [f"eat_{i}" for i in range(8)],
    "run": [f"run_{i}" for i in range(8)],
}
SIT = (4, 1, 24, 22)
LIE = (4, 8, 24, 22)
CROPS = {k: SIT for k in KINDS}
CROPS.update({"sleep": LIE, "tired": LIE})
BADGE = {"idle": "heart", "blink": "heart", "eat": "heart", "sleep": "zzz", "tired": "zzz", "love": "hearts",
         "happy": "sparkle", "dance": "sparkle", "wave": "sparkle", "stretch": "sparkle", "run": "sparkle"}
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Packages", "PetCore", "Sources",
                   "PetCore", "BuiltIn", "Gallery")


def rows_of(g: Grid, symbols: str) -> list[str]:
    return ["".join(symbols[g.get(x, y)] for x in range(32)) for y in range(32)]


def check(pet: Pet, frames: dict[str, Grid]) -> None:
    assert len(pet.palette) + 1 <= 16, f"{pet.key}: troppi colori"
    for k, steps in CLIPS.items():
        assert 10 % len(steps) == 0, f"{pet.key}/{k}: ciclo {len(steps)} non divide 10"
        assert all(s in frames for s in steps), f"{pet.key}/{k}"
    for k, steps in CLIPS_FAST.items():
        assert len(steps) == (8 if k in LIVELY else 20), f"{pet.key}/{k}: 8 o 20 passi"
        assert all(s in frames for s in steps), f"{pet.key}/{k} veloce"
    for name, g in frames.items():
        assert any(g.px), f"{pet.key}/{name}: frame vuoto"


HEADER = ["// GENERATED by Tools/art/gallery_pets.py. Do not edit by hand.", "// swiftlint:disable all", ""]


def export_swift(out_dir: str) -> None:
    """Un file per pet (compila più in fretta) più il catalogo."""
    os.makedirs(out_dir, exist_ok=True)
    pets = [cls() for cls in PET_CLASSES]
    cat = HEADER + ["extension BuiltInArt {",
                    "    /// La galleria: id, nome, categoria (dogsCats, cuddly, fantasy, food), specie e foglio.",
                    "    static var galleryCatalog: [(id: String, name: String, category: String, species: String,",
                    "                                 sheet: PixelArtSheet, roles: StyleRoles)] {", "        ["]
    for pet in pets:
        n = "gallery" + pet.key.capitalize()
        cat.append(f'            ("gallery-{pet.key}", "{pet.name}", "{pet.category}", "{pet.species}", {n}, {n}Roles),')
    cat += ["        ]", "    }", "}"]
    with open(os.path.join(out_dir, "GalleryCatalog.generated.swift"), "w") as fh:
        fh.write("\n".join(cat) + "\n")
    for pet in pets:
        frames = frames_of(pet)
        check(pet, frames)
        used = [n for n in frames if any(n in s for s in list(CLIPS.values()) + list(CLIPS_FAST.values()))]
        symbols = "." + "".join(sym for sym, _ in pet.palette)
        assert len(set(symbols)) == len(symbols), f"{pet.key}: simboli doppi"
        pal = ", ".join(["0x00000000"] + [f"0x{c:06X}FF" for _, c in pet.palette])
        o, f, e, l = pet.T["o"], pet.T["f"], pet.T["e"], pet.T["l"]
        name = "gallery" + pet.key.capitalize()
        lines = HEADER + ["extension BuiltInArt {",
                          f"    /// {pet.name} ({pet.species}). Ruoli degli stili: contorno {o}, pelo {f}, occhi {e}, luce {l}.",
                          f"    static let {name}Roles = StyleRoles(outline: {o}, fur: {f}, eye: {e}, shine: {l})", "",
                          f"    static let {name} = PixelArtSheet(", f'        symbols: "{symbols}",',
                          f"        palette: [{pal}],", "        frameSize: PixelSize(width: 32, height: 32),",
                          "        frames: ["]
        for n in used:
            lines.append(f'            "{n}": [')
            lines.append(",\n".join(f'                "{r}"' for r in rows_of(frames[n], symbols)))
            lines.append("            ],")
        lines += ["        ],", "        clips: ["]
        for k in KINDS:
            x, y, w, h = CROPS[k]
            st = ", ".join(f'"{s}"' for s in CLIPS[k])
            lines.append(f'            "{k}": .init(steps: [{st}], face: PixelRect(x: {x}, y: {y}, width: {w}, height: {h}), '
                         f'badge: "{BADGE[k]}"),')
        lines += ["        ],", "        fastClips: ["]
        for k in KINDS:
            if k not in CLIPS_FAST:
                continue
            x, y, w, h = CROPS[k]
            st = ", ".join(f'"{s}"' for s in CLIPS_FAST[k])
            lines.append(f'            "{k}": .init(steps: [{st}],')
            lines.append(f"                         face: PixelRect(x: {x}, y: {y}, width: {w}, height: {h}), "
                         f'badge: "{BADGE[k]}"),')
        lines += ["        ]", "    )", "}"]
        with open(os.path.join(out_dir, f"GalleryArt+{pet.name}.generated.swift"), "w") as fh:
            fh.write("\n".join(lines) + "\n")


def export_previews(out: str) -> None:
    """Un GIF per pet con le 11 animazioni insieme, a 4 passi al secondo (10 s)."""
    from PIL import Image, ImageDraw
    os.makedirs(out, exist_ok=True)
    cell = 140
    for cls in PET_CLASSES:
        pet = cls()
        frames = frames_of(pet)
        cache: dict[str, Image.Image] = {}

        def img(n: str) -> Image.Image:
            if n not in cache:
                im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
                for y in range(32):
                    for x in range(32):
                        v = frames[n].get(x, y)
                        if v:
                            c = pet.palette[v - 1][1]
                            im.putpixel((x, y), (c >> 16, c >> 8 & 255, c & 255, 255))
                cache[n] = im.resize((cell - 12, cell - 12), Image.NEAREST)
            return cache[n]

        shots = []
        for t in range(40):
            c = Image.new("RGB", (4 * cell, 3 * (cell + 16)), (24, 20, 30))
            d = ImageDraw.Draw(c)
            for k, kind in enumerate(KINDS):
                steps = CLIPS_FAST.get(kind)
                n = steps[t % len(steps)] if steps else CLIPS[kind][(t // 4) % len(CLIPS[kind])]
                ox, oy = (k % 4) * cell, (k // 4) * (cell + 16)
                c.paste(img(n), (ox + 6, oy + 2), img(n))
                d.text((ox + 8, oy + cell), kind, fill=(240, 215, 230))
            shots.append(c.convert("P", palette=Image.ADAPTIVE, colors=96))
        shots[0].save(os.path.join(out, f"{pet.name}.gif"), save_all=True, append_images=shots[1:], duration=250,
                      loop=0)


if __name__ == "__main__":
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("--preview", metavar="DIR")
    ap.add_argument("--out", default=OUT)
    a = ap.parse_args()
    export_swift(a.out)
    print("wrote", os.path.normpath(a.out))
    if a.preview:
        export_previews(a.preview)
        print("previews in", a.preview)
