"""Achille (bulldog inglese) e Leo (bassotto a pelo lungo): pet integrati disegnati a mano,
con una posa vera per ogni animazione (come Nuvola, `nuvola.py`).

    python3 Tools/art/house_dogs.py            # scrive HouseDogsArt.generated.swift
    python3 Tools/art/house_dogs.py --preview DIR   # + anteprime PNG/GIF (serve Pillow)

Ogni pet: 32 x 32, al massimo 16 colori (indice 0 trasparente). Le clip a 1 fps hanno
cicli di 2, 5 o 10 passi; quelle a 4 fps 8 passi (2 s) per le animazioni vivaci e
20 passi (5 s) per quelle calme.
"""
from __future__ import annotations

import os
import sys
from dataclasses import dataclass, replace

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from rig import Grid, SU, capsule, ellipse, part, polygon, rect, ring, shade_bottom  # noqa: E402


# ------------------------------------------------------------------ helpers (pixel units)

def P(x: float, y: float) -> tuple[int, int]:
    return int(round(x * SU + 4)), int(round(y * SU + 4))


def E(cx: float, cy: float, rx: float, ry: float) -> set:
    return ellipse(int(round(cx * SU + 4)), int(round(cy * SU + 4)), int(round(rx * SU)), int(round(ry * SU)))


def C(pts: list[tuple[float, float]], r: float) -> set:
    return capsule([P(x, y) for x, y in pts], int(round(r * SU)))


def POLY(pts: list[tuple[float, float]]) -> set:
    return polygon([P(x, y) for x, y in pts])


def stamp(g: Grid, rows: list[str], x0: int, y0: int, table: dict[str, int], only_clear: bool = False) -> None:
    for dy, row in enumerate(rows):
        for dx, ch in enumerate(row):
            if ch in table and (not only_clear or g.get(x0 + dx, y0 + dy) == 0):
                g.set(x0 + dx, y0 + dy, table[ch])


def outlined(g: Grid, rows: list[str], x0: int, y0: int, table: dict[str, int], out: int = 1) -> None:
    cells = {(x0 + dx, y0 + dy) for dy, row in enumerate(rows) for dx, ch in enumerate(row) if ch in table}
    for p in ring(cells):
        if g.get(*p) == 0:
            g.set(*p, out)
    stamp(g, rows, x0, y0, table)


HEART = ["h.h", "hhh", ".h."]
HEART_5 = ["hh.hh", "hhhhh", ".hhh.", "..h.."]
SPARK = [".y.", "yyy", ".y."]
SPARK_L = ["..y..", "..y..", "yyyyy", "..y..", "..y.."]
Z_S = ["zzz", "..z", ".z.", "zzz"]
Z_L = ["zzzz", "..z.", ".z..", "zzzz"]
NOTE = [".zz", ".z.", ".z.", "zz."]
DUST = [".zz.", "zzzz"]
DROP = [".z", "zz"]


# ================================================================== Achille

A_PALETTE = [
    ("o", 0x4A3230),  # 1 contorno
    ("f", 0xDE9C5E),  # 2 pelo fulvo
    ("s", 0xBE7D45),  # 3 pelo in ombra
    ("w", 0xFFF7EE),  # 4 bianco
    ("W", 0xEADFD3),  # 5 bianco in ombra
    ("m", 0x5A4A4F),  # 6 muso scuro
    ("g", 0x86767A),  # 7 guance grigie
    ("p", 0xF2A2AA),  # 8 rosa: mento, lingua, guance
    ("r", 0x8A5638),  # 9 orecchie
    ("e", 0x2A1E24),  # 10 occhi, naso
    ("l", 0xFFFFFF),  # 11 luce degli occhi
    ("h", 0xFF6FA0),  # 12 cuori
    ("y", 0xFFE28A),  # 13 stelline
    ("z", 0xA9D8FF),  # 14 zeta, note, polvere
    ("b", 0xC9A8F8),  # 15 ciotola
]
A = {s: i + 1 for i, (s, _) in enumerate(A_PALETTE)}
AO, AF, AS, AW, AWS, AM, AG, AP, AR, AE, AL, AH, AY, AZ, AB = range(1, 16)


@dataclass(frozen=True)
class AP_:  # posa di Achille
    dy: int = 0            # tutto il cane (negativo = su)
    breathe: bool = False  # espira: testa giù di 1, petto più largo
    tilt: int = 0          # testa inclinata: -1 sinistra, 1 destra
    head_dy: int = 0       # testa più in basso (mangia)
    eyes: str = "open"     # open, closed, happy, half, heart, look
    mouth: str = "shut"    # shut, tongue, open, yawn, chew
    ears: str = "rose"     # rose, perk
    paw: str = ""          # "", "r1", "r2", "r3" (zampa destra alzata), "both"


def a_eyes(g: Grid, xs: tuple[int, int], y: int, state: str, lid: int = AF) -> None:
    for i, x in enumerate(xs):
        for dy in range(3):
            for dx in range(2):
                g.set(x + dx, y + dy, lid)
        if state == "open":
            for dy in range(3):
                for dx in range(2):
                    g.set(x + dx, y + dy, AE)
            g.set(x, y, AL)
        elif state == "look":  # guarda in su (seduto, implora)
            for dy in range(3):
                for dx in range(2):
                    g.set(x + dx, y + dy, AE)
            g.set(x + (1 if i == 0 else 0), y, AL)
        elif state == "closed":
            g.set(x - (1 if i == 0 else 0), y + 2, AE)
            g.set(x, y + 2, AE); g.set(x + 1, y + 2, AE)
            g.set(x + (2 if i == 1 else 0), y + 2, AE)
        elif state == "half":
            for dx in range(2):
                g.set(x + dx, y + 1, AO); g.set(x + dx, y + 2, AE)
        elif state == "happy":
            g.set(x - 1 if i == 0 else x, y + 2, AE)
            g.set(x if i == 0 else x + 1, y + 1, AE)
            g.set(x + 1 if i == 0 else x + 2, y + 2, AE)
        elif state == "heart":
            stamp(g, HEART, x - (1 if i == 0 else 0), y, A)


def a_face(g: Grid, cx: float, hy: float, p: AP_, lying: bool = False) -> None:
    """Testa da bulldog vista di fronte: centro (cx, hy)."""
    # orecchie a rosa
    for s in (-1, 1):
        lift = -1.0 if p.ears == "perk" else 0.0
        ear = POLY([(cx + s * 6.0, hy - 5.8 + lift), (cx + s * 10.8, hy - 6.4 + lift * 1.5), (cx + s * 10.6, hy - 2.0)])
        part(g, ear, AR)
    head = E(cx, hy, 10.2, 7.0)
    part(g, head, AF)
    shade_bottom(g, head, AF, AS)
    ix, iy = int(round(cx - 0.5)), int(round(hy))
    # rughe sulla fronte
    for dx in (-3, -2, 3, 4):
        g.set(ix + dx, iy - 4, AS)
    # lista bianca fino al naso
    for y in range(iy - 6, iy):
        g.set(ix, y, AW); g.set(ix + 1, y, AW)
    # guance cadenti
    muzzle = E(cx, hy + 3.6, 6.0, 2.4) | E(cx - 4.4, hy + 4.2, 2.4, 2.2) | E(cx + 4.4, hy + 4.2, 2.4, 2.2)
    part(g, muzzle, AG)
    shade_bottom(g, muzzle, AG, AM)
    g.paint_where(E(cx, hy + 0.4, 3.6, 1.7), AW, (AF, AS, AO))
    g.paint(E(cx, hy + 1.1, 2.0, 1.1), AO)  # naso
    ny = iy + 1
    if p.mouth in ("shut", "tongue", "chew"):
        for x, y in ((ix, ny + 1), (ix + 1, ny + 1), (ix - 1, ny + 2), (ix + 2, ny + 2)):
            g.set(x, y, AO)
        if p.mouth == "chew":
            g.set(ix - 1, ny + 2, AG); g.set(ix + 2, ny + 2, AG)
            g.set(ix, ny + 2, AO); g.set(ix + 1, ny + 2, AO)
        chin = E(cx, hy + 5.8, 1.9, 1.1)
        part(g, chin, AP)
        if p.mouth == "tongue":
            t = E(cx + 0.5, hy + 7.2, 1.4, 1.6)
            part(g, t, AP)
            g.set(ix + 1, iy + 7, AO)
    elif p.mouth == "open":
        mouth = E(cx, hy + 5.0, 2.6, 1.9)
        part(g, mouth, AM)
        g.paint_where(E(cx, hy + 6.0, 2.0, 1.0), AP, (AM,))
    elif p.mouth == "yawn":
        mouth = E(cx, hy + 5.4, 2.8, 2.8)
        part(g, mouth, AM)
        g.paint_where(E(cx, hy + 6.8, 2.0, 1.2), AP, (AM,))
        g.set(ix - 2, iy + 3, AW); g.set(ix + 3, iy + 3, AW)  # dentini
    a_eyes(g, (ix - 6, ix + 6), iy - 2, p.eyes)
    # guance rosa
    g.set(ix - 7, iy + 2, AP); g.set(ix + 8, iy + 2, AP)


def achille_sit(p: AP_ = AP_()) -> Grid:
    g = Grid()
    dy = p.dy
    b = 1 if p.breathe else 0
    # fianchi
    for s in (-1, 1):
        hip = E(15.5 + s * 8.4, 26.8 + dy, 4.0, 3.4)
        part(g, hip, AF)
        shade_bottom(g, hip, AF, AS)
    body = E(15.5, 23.0 + dy + b * 0.3, 8.2 + b * 0.4, 6.0 - b * 0.3)
    part(g, body, AF)
    g.paint_where(E(15.5, 24.0 + dy, 5.0, 5.0), AW, (AF,))
    # zampe anteriori (quella alzata si disegna dopo la testa)
    raised_sides = {1} if p.paw.startswith("r") else ({-1, 1} if p.paw == "both" else set())
    for s in (-1, 1):
        if s not in raised_sides:
            paw = E(15.5 + s * 3.3, 28.7 + dy, 2.4, 1.6)
            part(g, paw, AW)
            shade_bottom(g, paw, AW, AWS)
    a_face(g, 15.5 + p.tilt, 13.4 + dy + b + p.head_dy, p)
    for s in sorted(raised_sides):
        lvl = {"r1": 0, "r2": 1, "r3": 2, "both": 1}[p.paw]
        hx, hy = 15.5 + s * (8.6 + lvl * 0.5), 21.0 + dy - lvl * 2.0
        leg = C([(15.5 + s * 4.0, 25.0 + dy), (hx, hy + 0.8)], 1.8)
        part(g, leg, AW)
        pw = E(hx, hy, 2.0, 1.8)
        part(g, pw, AW)
        for k in (-1, 1):
            g.set(int(round(hx + k * 0.8)), int(round(hy - 1.6)), AO)
    return g


def achille_lie(p: AP_ = AP_(eyes="closed")) -> Grid:
    """A pancia in giù, testa appoggiata sulle zampe (dorme, stanco)."""
    g = Grid()
    b = 0.4 if p.breathe else 0.0
    for s in (-1, 1):
        hip = E(15.5 + s * 10.0, 27.6, 4.2, 2.8 + b)
        part(g, hip, AF)
        shade_bottom(g, hip, AF, AS)
    body = E(15.5, 26.6 - b, 10.4, 3.8 + b)
    part(g, body, AF)
    shade_bottom(g, body, AF, AS)
    hy = 20.8 + (0.6 if p.breathe else 0) + p.head_dy
    a_face(g, 15.5 + p.tilt, hy, p, lying=True)
    for s in (-1, 1):
        paw = E(15.5 + s * 5.6, 29.2, 3.0, 1.6)
        part(g, paw, AW)
        shade_bottom(g, paw, AW, AWS)
        g.set(int(round(15.5 + s * 5.6 - 0.5)), 30, AO)
    return g


GALLOP = [  # (spostamento piede anteriore, posteriore, sollevamento, su/giu del corpo)
    (-2.6, 2.6, 0.0, 0),
    (-1.0, 1.0, 0.8, -1),
    (1.2, -1.6, 0.4, -1),
    (0.0, 0.2, 0.0, 0),
]


def achille_side(legs: int = 0, dy: int = 0, eyes: str = "open", mouth: str = "tongue", bow: bool = False,
                 walk: bool = False) -> Grid:
    """Di lato, verso sinistra, con la testa girata verso di te (corre, si stiracchia)."""
    g = Grid()
    if bow:
        body = C([(12.4, 23.6), (22.6, 18.6)], 4.3)
        far = [([(23.0, 20.0), (23.6, 28.6)], AS)]
        near = [([(24.6, 20.6), (25.0, 28.6)], AF)]
        front_far = [([(12.0, 26.0), (5.6, 28.4)], AWS)]
        front_near = [([(13.0, 26.6), (7.0, 29.0)], AW)]
        tail = E(27.0, 15.4, 1.4, 1.2)
        chest = E(11.6, 25.0, 3.4, 2.4)
        hx, hy = 9.4, 18.6
    else:
        fdx, rdx, lift, bob = GALLOP[legs % 4]
        if walk:
            fdx, rdx, lift, bob = fdx * 0.5, rdx * 0.5, 0.0, 0
        y0 = 20.6 + dy + bob
        body = C([(12.8, y0), (22.2, y0)], 4.3)
        foot = 28.8 + dy
        far = [([(21.0, y0 + 2.0), (21.0 + rdx + 0.8, foot - lift)], AS)]
        near = [([(23.2, y0 + 2.0), (23.2 + rdx, foot)], AF)]
        front_far = [([(14.6, y0 + 2.4), (14.6 + fdx + 0.8, foot - lift)], AWS)]
        front_near = [([(12.4, y0 + 2.4), (12.4 + fdx, foot)], AW)]
        tail = E(27.0, y0 - 2.6, 1.4, 1.2)
        chest = E(11.4, y0 + 1.6, 3.6, 3.0)
        hx, hy = 9.2, 13.2 + dy + bob
    for pts, col in far + front_far:
        leg = C(pts, 1.6)
        part(g, leg, col)
    part(g, tail, AF)
    part(g, body, AF)
    shade_bottom(g, body, AF, AS)
    g.paint_where(chest, AW, (AF, AS))
    for pts, col in near + front_near:
        leg = C(pts, 1.6)
        part(g, leg, col)
        shade_bottom(g, leg, col, AWS if col == AW else AS)
    # testa (0.8, girata verso di te)
    sub = Grid()
    a_face(sub, 15.5, 13.4, AP_(eyes=eyes, mouth=mouth))
    sc = 0.8
    for y in range(32):
        for x in range(32):
            v = sub.get(int(round(15.5 + (x - hx) / sc)), int(round(13.4 + (y - hy) / sc)))
            if v:
                g.set(x, y, v)
    return g


def achille_stand(sway: int = 0, paws: int = 0, eyes: str = "happy", mouth: str = "open", dy: int = 0) -> Grid:
    """In piedi sulle zampe posteriori (balla)."""
    g = Grid()
    for s in (-1, 1):
        leg = E(15.5 + s * 4.6, 28.2 + dy, 3.0, 2.0)
        part(g, leg, AF)
        shade_bottom(g, leg, AF, AS)
        foot = E(15.5 + s * 5.2, 29.8 + dy, 2.2, 1.0)
        part(g, foot, AW)
    body = E(15.5 + sway * 0.6, 23.4 + dy, 6.6, 6.0)
    part(g, body, AF)
    g.paint_where(E(15.5 + sway * 0.6, 24.2 + dy, 4.2, 4.8), AW, (AF,))
    shade_bottom(g, body, AF, AS)
    for s in (-1, 1):
        up = (paws if s == 1 else -paws)
        hx, hy = 15.5 + sway + s * 6.4, 20.6 + dy - (1.6 if up > 0 else 0.4)
        leg = C([(15.5 + sway * 0.8 + s * 3.6, 21.6 + dy), (hx, hy)], 1.6)
        part(g, leg, AW)
        part(g, E(hx, hy - 0.3, 1.8, 1.6), AW)
    a_face(g, 15.5 + sway, 13.0 + dy, AP_(eyes=eyes, mouth=mouth))
    return g


def bowl(g: Grid, cx: float, y: float, table: dict[str, int], food: int, full: int = 3, half: float = 5.2) -> None:
    """Ciotola lilla vista di fronte, con i croccantini (full: 0..3)."""
    o, b = table["o"], table["b"]
    if full:
        top = E(cx, y - 0.2, half - 1.2, 1.0 + full * 0.3)
        g.paint(ring(top), o)
        g.paint(top, food)
    d = 3.4 if half <= 5.2 else 4.0
    m = POLY([(cx - half, y), (cx + half, y), (cx + half - 1.4, y + d), (cx - half + 1.4, y + d)])
    part(g, m, b, o)
    for x in range(int(cx - 4), int(cx + 5), 3):
        g.set(x, int(y + 1), table["l"] if "l" in table else b)


def fx(g: Grid, items: list[tuple[list[str], int, int]], table: dict[str, int]) -> Grid:
    """Effetti intorno al pet: i cuori col contorno, il resto solo sui pixel vuoti."""
    g = g.copy()
    for rows, x, y in items:
        if rows in (HEART, HEART_5):
            outlined(g, rows, x, y, table)
        else:
            stamp(g, rows, x, y, table, only_clear=True)
    return g


# ================================================================== Leo

L_PALETTE = [
    ("o", 0x5A3B2C),  # 1 contorno
    ("f", 0xF6DDB0),  # 2 pelo crema
    ("s", 0xE6C28C),  # 3 pelo in ombra
    ("w", 0xFFF3DE),  # 4 muso, petto
    ("r", 0xEDBE84),  # 5 orecchie e frange
    ("R", 0xD9A36A),  # 6 orecchie in ombra, croccantini
    ("e", 0x2A1E24),  # 7 occhi, naso
    ("l", 0xFFFFFF),  # 8 luce degli occhi
    ("c", 0xFF9DB6),  # 9 guance, lingua
    ("h", 0xFF6FA0),  # 10 cuori
    ("y", 0xFFE28A),  # 11 stelline
    ("z", 0xA9D8FF),  # 12 zeta, note, polvere
    ("b", 0xC9A8F8),  # 13 ciotola
]
L = {s: i + 1 for i, (s, _) in enumerate(L_PALETTE)}
LO, LF, LS, LW, LR, LRS, LE, LL, LC, LH, LY, LZ, LB = range(1, 14)


@dataclass(frozen=True)
class LP:  # posa di Leo
    dy: int = 0
    breathe: bool = False
    hx: float = 9.5          # centro della testa
    hy: float = 12.8
    eyes: str = "open"       # open, closed, happy, half, heart
    mouth: str = "shut"      # shut, tongue, open, yawn, chew
    ears: str = "down"       # down, flap (al vento), up (sollevate, salto)
    tail: int = 0            # 0 alta, 1 in mezzo, 2 giu (scodinzola)
    legs: int = -1           # -1 fermo, 0..3 corsa
    paw: int = 0             # zampa anteriore alzata (0 no, 1, 2)


def l_eyes(g: Grid, xs: tuple[int, int], y: int, state: str) -> None:
    for i, x in enumerate(xs):
        for dy in range(3):
            for dx in range(2):
                g.set(x + dx, y + dy, LF)
        if state == "open":
            for dy in range(3):
                for dx in range(2):
                    g.set(x + dx, y + dy, LE)
            g.set(x, y, LL)
        elif state == "closed":
            for dx in range(2):
                g.set(x + dx, y + 2, LE)
        elif state == "half":
            for dx in range(2):
                g.set(x + dx, y + 1, LO); g.set(x + dx, y + 2, LE)
        elif state == "heart":
            stamp(g, HEART, x - (1 if i == 0 else 0), y, L)


def l_happy(g: Grid, xs: tuple[int, int], y: int) -> None:
    for x in xs:
        for dy in range(3):
            for dx in range(2):
                g.set(x + dx, y + dy, LF)
        g.set(x - 1 if x == xs[0] else x, y + 2, LE)
        g.set(x if x == xs[0] else x + 1, y + 1, LE)
        g.set(x + 1 if x == xs[0] else x + 2, y + 2, LE)


def l_head(g: Grid, p: LP) -> None:
    hx, hy = p.hx, p.hy + p.dy
    head = E(hx, hy, 6.2, 5.4)
    part(g, head, LF)
    # orecchie lunghe
    for s in ((-1, 1) if p.ears != "none_" else ()):
        if p.ears == "flap":
            pts = [(hx + s * 4.6, hy - 3.0), (hx + s * 6.6, hy - 1.6), (hx + s * 7.6, hy + 0.8)]
        elif p.ears == "up":
            pts = [(hx + s * 4.6, hy - 3.0), (hx + s * 7.0, hy - 0.2), (hx + s * 7.6, hy + 4.0)]
        else:
            pts = [(hx + s * 4.6, hy - 3.0), (hx + s * 6.3, hy + 1.6), (hx + s * 6.1, hy + 6.8)]
        ear = C(pts, 2.0)
        part(g, ear, LR)
        lo = pts[-1]
        g.paint_where(C([(lo[0] + s * 0.8, lo[1] - 4.0), (lo[0] + s * 0.7, lo[1] + 0.2)], 0.7), LRS, (LR,))
    ix, iy = int(round(hx - 0.5)), int(round(hy))
    g.paint_where(E(hx, hy + 2.8, 2.8, 2.0), LW, (LF, LS))
    for x, y in ((ix, iy + 1), (ix + 1, iy + 1), (ix, iy + 2), (ix + 1, iy + 2)):
        g.set(x, y, LE)
    if p.mouth in ("shut", "chew"):
        g.set(ix, iy + 4, LO); g.set(ix + 1, iy + 4, LO)
        if p.mouth == "chew":
            g.set(ix - 1, iy + 4, LO); g.set(ix + 2, iy + 4, LO)
    elif p.mouth == "tongue":
        g.set(ix, iy + 4, LO); g.set(ix + 1, iy + 4, LO)
        t = E(hx + 0.4, iy + 5.6, 1.1, 1.3)
        part(g, t, LC)
    elif p.mouth in ("open", "yawn"):
        r = 1.5 if p.mouth == "open" else 2.0
        m = E(hx, iy + 4.6, r, r * 0.9)
        part(g, m, LE)
        g.paint_where(E(hx, iy + 5.2, r - 0.5, 0.8), LC, (LE,))
    xs = (ix - 3, ix + 3)
    if p.eyes == "happy":
        l_happy(g, xs, iy - 2)
    else:
        l_eyes(g, xs, iy - 2, p.eyes)
    g.set(ix - 4, iy + 2, LC); g.set(ix + 5, iy + 2, LC)


RUN = [  # (piede anteriore, posteriore, sollevamento, corpo)
    (-2.4, 2.4, 0.0, 0),
    (-0.8, 0.8, 0.8, -1),
    (1.0, -1.4, 0.4, -1),
    (0.0, 0.0, 0.0, 0),
]


def leo_stand(p: LP = LP()) -> Grid:
    g = Grid()
    fdx, rdx, lift, bob = RUN[p.legs % 4] if p.legs >= 0 else (0.0, 0.0, 0.0, 0)
    dy = p.dy + bob
    b = 0.3 if p.breathe else 0.0
    y0 = 21.6 + dy
    foot = 28.8 + p.dy
    # coda con frangia
    tails = [[(25.0, y0 - 1.8), (27.4, y0 - 3.6), (28.6, y0 - 6.8)],
             [(25.0, y0 - 1.8), (27.6, y0 - 1.8), (29.0, y0 - 3.4)],
             [(25.0, y0 - 1.8), (27.4, y0 - 1.8), (28.8, y0 + 0.4)]]
    tpts = tails[p.tail % 3] if p.legs < 0 else [(25.0, y0 - 1.6), (27.6, y0 - 1.4), (29.4, y0 - 0.6)]
    tail = C(tpts, 1.4)
    part(g, tail, LF)
    tip = tpts[-1]
    g.paint_where(E(tip[0], tip[1], 1.8, 1.8), LR, (LF,))
    # zampe dietro (lontane)
    for x, d in ((20.8, rdx + 0.6), (12.2, fdx + 0.6)):
        leg = C([(x, y0 + 1.6), (x + d, foot - lift)], 1.15)
        part(g, leg, LS)
    body = C([(10.6, y0), (23.2, y0)], 3.7 + b)
    part(g, body, LF)
    shade_bottom(g, body, LF, LS)
    fr = E(17.0, y0 + 3.7, 2.6, 1.1) - body
    g.paint(ring(fr) - body, LO)
    g.paint(fr, LR)
    # zampe vicine
    for x, d, col in ((23.8, rdx, LS), (9.8, fdx, LF)):
        if col == LF and p.paw:
            leg = C([(x, y0 + 1.6), (x - 2.2, y0 + 3.4 - p.paw * 1.4)], 1.15)
        else:
            leg = C([(x, y0 + 1.6), (x + d, foot)], 1.15)
        part(g, leg, col)
        shade_bottom(g, leg, col, LS)
    l_head(g, replace(p, dy=dy + (1 if p.breathe else 0) * 0))
    return g


def leo_lie(p: LP = LP(eyes="closed")) -> Grid:
    """Sdraiato lungo, testa appoggiata sulle zampe, orecchie a terra."""
    g = Grid()
    b = 0.4 if p.breathe else 0.0
    tail = C([(25.6, 26.4), (28.0, 27.8), (29.6, 28.8)], 1.3)
    part(g, tail, LF)
    g.paint_where(E(29.2, 28.6, 1.8, 1.4), LR, (LF,))
    body = C([(13.0, 25.2 - b), (24.6, 25.2 - b)], 3.6 + b)
    part(g, body, LF)
    shade_bottom(g, body, LF, LS)
    # zampa posteriore raccolta
    hip = E(22.8, 26.4, 3.0, 2.4)
    part(g, hip, LF)
    shade_bottom(g, hip, LF, LS)
    hp = replace(p, hx=10.4, hy=21.4 + (0.4 if p.breathe else 0))
    hx, hy = hp.hx, hp.hy
    # orecchie distese a terra
    head = E(hx, hy, 6.2, 5.4)
    for s in (-1, 1):
        ear = C([(hx + s * 4.6, hy - 2.6), (hx + s * 7.0, hy + 2.6), (hx + s * 7.2, hy + 6.2)], 2.0)
        part(g, ear, LR)
        g.paint_where(C([(hx + s * 8.0, hy + 2.6), (hx + s * 8.0, hy + 6.4)], 0.7), LRS, (LR,))
    sub = Grid()
    l_head(sub, replace(hp, ears="none_"))
    for y in range(32):
        for x in range(32):
            v = sub.get(x, y)
            if v and (x, y) in head | ring(head):
                g.set(x, y, v)
    # zampe davanti sotto il mento
    for x in (7.8, 12.8):
        pw = E(x, 28.8, 2.4, 1.3)
        part(g, pw, LF)
        shade_bottom(g, pw, LF, LS)
    return g


def leo_beg(p: LP = LP(eyes="happy", mouth="tongue"), sway: int = 0, paws: tuple[int, int] = (1, 1)) -> Grid:
    """Seduto dritto a chiedere, zampe davanti alzate (balla, saluta)."""
    g = Grid()
    dy = p.dy
    tail = C([(19.0, 29.0), (23.6, 29.4), (27.0, 28.4)], 1.3)
    part(g, tail, LF)
    g.paint_where(E(26.8, 28.4, 1.9, 1.6), LR, (LF,))
    # cosce e piedi
    hip = E(15.6, 27.0 + dy, 4.6, 3.0)
    part(g, hip, LF)
    shade_bottom(g, hip, LF, LS)
    for x in (12.6, 18.0):
        ft = E(x, 29.6 + dy, 2.0, 1.0)
        part(g, ft, LF)
    body = C([(15.6 + sway * 0.4, 25.4 + dy), (15.6 + sway, 18.6 + dy)], 3.6)
    part(g, body, LF)
    g.paint_where(E(15.6 + sway, 22.6 + dy, 2.2, 2.6), LW, (LF,))
    shade_bottom(g, body, LF, LS)
    hp = replace(p, hx=15.6 + sway * 1.2, hy=11.6, dy=dy)
    l_head(g, hp)
    # zampe davanti piegate (sopra le orecchie)
    for s, lv in zip((-1, 1), paws):
        sx, sy = 15.6 + sway + s * 2.2, 21.4 + dy
        px = 15.6 + sway + s * (3.4 + max(0, lv - 1) * 0.9)
        py = 21.2 + dy - lv * 1.6 - max(0, lv - 1) * 0.6
        leg = C([(sx, sy), (px, py)], 1.2)
        part(g, leg, LF)
        part(g, E(px, py - 0.3, 1.4, 1.2), LF)
    return g


def leo_bow(p: LP = LP(eyes="happy", mouth="tongue", tail=0)) -> Grid:
    """Si stiracchia: zampe davanti distese, sedere in su, coda alta."""
    g = Grid()
    tail = C([(25.2, 15.8), (27.0, 12.8), (27.6, 9.6)], 1.3)
    part(g, tail, LF)
    g.paint_where(E(27.6, 9.8, 1.8, 1.8), LR, (LF,))
    for x in (21.6, 24.4):
        leg = C([(x, 19.0), (x, 28.8)], 1.15)
        part(g, leg, LS if x < 23 else LF)
        shade_bottom(g, leg, LS, LS)
    body = C([(11.6, 24.0), (23.6, 17.6)], 3.6)
    part(g, body, LF)
    shade_bottom(g, body, LF, LS)
    for y, x1 in ((27.4, 2.6), (28.6, 4.2)):
        leg = C([(11.0, y - 1.0), (x1, y)], 1.15)
        part(g, leg, LF)
        shade_bottom(g, leg, LF, LS)
    l_head(g, replace(p, hx=9.0, hy=18.4))
    return g


# ================================================================== frames and clips

def with_fx(g: Grid, items: list[tuple[list[str], int, int]], table: dict[str, int]) -> Grid:
    return fx(g, items, table)


HOP = [0, -1, -3, -4, -3, -1, 0, 0]
SWAY = [0, 1, 1, 0, 0, -1, -1, 0]
WAVE = ["r1", "r2", "r3", "r2", "r1", "r2", "r3", "r2"]
# Two z's rising on a 5-step loop, two steps apart (as Nuvola's sleep).
Z_PATH_A = [(Z_S, 22, 12), (Z_S, 24, 8), (Z_L, 25, 3), (Z_L, 26, 0)]
Z_PATH_A_FAST = [(Z_S, 22, 12), (Z_S, 22, 10), (Z_S, 24, 8), (Z_S, 24, 6), (Z_L, 25, 3), (Z_L, 25, 2), (Z_L, 26, 0)]


def _zs(i: int, path: list, period: int, gap: int) -> list:
    return [path[a] for a in (i % period, (i + gap) % period) if a < len(path)]


def achille_frames() -> dict[str, Grid]:
    T = A
    f: dict[str, Grid] = {}
    f["sit"] = achille_sit()
    f["sit_b"] = achille_sit(AP_(breathe=True))
    f["blink"] = achille_sit(AP_(eyes="closed"))
    f["blink_b"] = achille_sit(AP_(eyes="closed", breathe=True))
    f["lick"] = achille_sit(AP_(breathe=True, mouth="tongue"))
    f["perk"] = achille_sit(AP_(ears="perk", tilt=1, eyes="look"))
    f["perk_b"] = achille_sit(AP_(ears="perk", tilt=1, eyes="look", breathe=True))
    for i in range(5):
        f[f"sleep_{i}"] = with_fx(achille_lie(AP_(eyes="closed", breathe=i % 2 == 1)), _zs(i, Z_PATH_A, 5, 3), T)
    for i in range(10):
        st = i // 2
        zs = [Z_PATH_A_FAST[a] for a in (st, (st + 5) % 10) if a < len(Z_PATH_A_FAST)]
        f[f"sleepf_{i}"] = with_fx(achille_lie(AP_(eyes="closed", breathe=i >= 5)), zs, T)
    f["tired_0"] = with_fx(achille_lie(AP_(eyes="half")), [(DROP, 25, 13)], T)
    f["tired_1"] = achille_lie(AP_(eyes="closed", mouth="yawn", breathe=True))
    f["bow"] = with_fx(achille_side(bow=True, eyes="happy"), [(SPARK, 26, 8)], T)
    f["yawn"] = achille_sit(AP_(eyes="closed", mouth="yawn", ears="perk"))
    for i, dy in enumerate(HOP):
        g = achille_sit(AP_(eyes="happy", mouth="open", dy=dy, breathe=(i == 6)))
        if 2 <= i <= 4:
            g = with_fx(g, [(SPARK, 1, 9 + dy), (SPARK_L, 26, 10 + dy)], T)
        f[f"happy_{i}"] = g
    hearts = [[(HEART, 25, 8)], [(HEART, 25, 6)], [(HEART_5, 25, 4), (HEART, 3, 9)], [(HEART_5, 25, 2), (HEART, 3, 7)],
              [(HEART, 26, 0), (HEART_5, 2, 5)], [(HEART_5, 2, 3)], [(HEART, 3, 1), (HEART, 25, 9)], [(HEART, 25, 8)]]
    for i in range(8):
        eyes = "heart" if 2 <= i <= 5 else "happy"
        g = achille_sit(AP_(eyes=eyes, mouth="tongue", tilt=(1 if i < 4 else -1), breathe=i % 4 == 3))
        f[f"love_{i}"] = with_fx(g, hearts[i], T)
    for i, sw in enumerate(SWAY):
        g = achille_stand(sw, 1 if i < 4 else -1, dy=(-1 if i % 4 == 0 else 0))
        note = (NOTE, 26, 9 - (i % 4)) if i < 4 else (NOTE, 3, 9 - (i % 4))
        f[f"dance_{i}"] = with_fx(g, [note], T)
    for i, pw in enumerate(WAVE):
        f[f"wave_{i}"] = achille_sit(AP_(eyes="happy", mouth="open", paw=pw))
    for i in range(8):
        down = i % 2 == 0
        g = achille_sit(AP_(eyes="closed" if down else "happy", mouth="chew", head_dy=4 if down else 1))
        bowl(g, 15.5, 25.0, T, AR, full=3 - i // 3, half=6.4)
        f[f"eat_{i}"] = g
    for i in range(8):
        g = achille_side(i % 4, mouth="tongue")
        if i % 4 in (0, 1):
            g = with_fx(g, [(DUST, 27, 26 + (i % 2))], T)
        f[f"run_{i}"] = g
    return f


A_CLIPS = {
    "idle": ["sit", "sit", "sit_b", "sit_b", "sit", "blink", "sit", "lick", "sit_b", "perk"],
    "blink": ["sit", "sit", "sit_b", "sit_b", "blink"],
    "sleep": [f"sleep_{i}" for i in range(5)],
    "tired": ["tired_0", "tired_1"],
    "stretch": ["bow", "yawn"],
    "happy": ["happy_0", "happy_3"],
    "love": ["love_0", "love_2", "love_3", "love_5", "love_6"],
    "dance": ["dance_1", "dance_5"],
    "wave": ["wave_0", "wave_2"],
    "eat": ["eat_0", "eat_1"],
    "run": ["run_0", "run_2"],
}
_A_IDLE_F = (["sit"] * 5 + ["sit_b"] * 5) * 2
_A_IDLE_F[7] = "blink_b"
_A_IDLE_F[12] = "lick"; _A_IDLE_F[13] = "lick"
_A_IDLE_F[16] = _A_IDLE_F[17] = "perk_b"
_A_BLINK_F = (["sit"] * 5 + ["sit_b"] * 5) * 2
for _i in (4, 12, 14):
    _A_BLINK_F[_i] = "blink" if _A_BLINK_F[_i] == "sit" else "blink_b"
A_CLIPS_FAST = {
    "idle": _A_IDLE_F,
    "blink": _A_BLINK_F,
    "sleep": [f"sleepf_{i % 10}" for i in range(20)],
    "happy": [f"happy_{i}" for i in range(8)],
    "love": [f"love_{i}" for i in range(8)],
    "dance": [f"dance_{i}" for i in range(8)],
    "wave": [f"wave_{i}" for i in range(8)],
    "eat": [f"eat_{i}" for i in range(8)],
    "run": [f"run_{i}" for i in range(8)],
}
A_SIT = (4, 2, 24, 22)
A_LIE = (4, 10, 24, 22)
A_SIDE = (0, 3, 24, 22)
A_CROPS = {k: A_SIT for k in A_CLIPS}
A_CROPS.update({"sleep": A_LIE, "tired": A_LIE, "run": A_SIDE, "stretch": (2, 6, 24, 22)})


Z_PATH_L = [(Z_S, 23, 13), (Z_S, 25, 9), (Z_L, 26, 4), (Z_L, 27, 1)]
Z_PATH_L_FAST = [(Z_S, 23, 13), (Z_S, 23, 11), (Z_S, 25, 9), (Z_S, 25, 7), (Z_L, 26, 4), (Z_L, 26, 3), (Z_L, 27, 1)]


def leo_frames() -> dict[str, Grid]:
    T = L
    f: dict[str, Grid] = {}
    for t in range(3):
        f[f"stand_{t}"] = leo_stand(LP(tail=t))
        f[f"stand_b{t}"] = leo_stand(LP(tail=t, breathe=True))
    f["blink"] = leo_stand(LP(eyes="closed", tail=1))
    f["blink_b"] = leo_stand(LP(eyes="closed", tail=1, breathe=True))
    f["lick"] = leo_stand(LP(mouth="tongue", tail=2, breathe=True))
    f["perk"] = leo_stand(LP(ears="up", tail=0))
    for i in range(5):
        f[f"sleep_{i}"] = with_fx(leo_lie(LP(eyes="closed", breathe=i % 2 == 1)), _zs(i, Z_PATH_L, 5, 3), T)
    for i in range(10):
        st = i // 2
        zs = [Z_PATH_L_FAST[a] for a in (st, (st + 5) % 10) if a < len(Z_PATH_L_FAST)]
        f[f"sleepf_{i}"] = with_fx(leo_lie(LP(eyes="closed", breathe=i >= 5)), zs, T)
    f["tired_0"] = with_fx(leo_lie(LP(eyes="half")), [(DROP, 24, 14)], T)
    f["tired_1"] = leo_lie(LP(eyes="closed", mouth="yawn", breathe=True))
    f["bow"] = with_fx(leo_bow(), [(SPARK, 22, 5)], T)
    f["yawn"] = leo_stand(LP(eyes="closed", mouth="yawn", tail=1))
    for i, dy in enumerate(HOP):
        g = leo_stand(LP(eyes="happy", mouth="open", dy=dy, ears="up" if dy < -1 else "down", tail=i % 3))
        if 2 <= i <= 4:
            g = with_fx(g, [(SPARK, 19, 4 + dy), (SPARK_L, 25, 6 + dy)], T)
        f[f"happy_{i}"] = g
    hearts = [[(HEART, 19, 6)], [(HEART, 19, 4)], [(HEART_5, 19, 2), (HEART, 25, 9)], [(HEART_5, 19, 0), (HEART, 25, 7)],
              [(HEART, 20, 0), (HEART_5, 24, 4)], [(HEART_5, 24, 2)], [(HEART, 25, 0), (HEART, 19, 6)], [(HEART, 19, 6)]]
    for i in range(8):
        eyes = "heart" if 2 <= i <= 5 else "happy"
        g = leo_stand(LP(eyes=eyes, mouth="tongue", tail=(0, 1, 2, 1)[i % 4], breathe=i % 4 == 3))
        f[f"love_{i}"] = with_fx(g, hearts[i], T)
    for i, sw in enumerate(SWAY):
        g = leo_beg(LP(eyes="happy", mouth="open", dy=(-1 if i % 4 == 0 else 0)), sway=sw,
                    paws=(2, 0) if i < 4 else (0, 2))
        note = (NOTE, 24, 8 - (i % 4)) if i < 4 else (NOTE, 4, 8 - (i % 4))
        f[f"dance_{i}"] = with_fx(g, [note], T)
    for i, lv in enumerate([0, 1, 2, 1, 0, 1, 2, 1]):
        f[f"wave_{i}"] = leo_beg(LP(eyes="happy", mouth="open"), paws=(0, lv + 1))
    for i in range(8):
        down = i % 2 == 0
        g = leo_stand(LP(eyes="closed" if down else "happy", mouth="chew", hy=18.6 if down else 15.4, tail=i % 3))
        bowl(g, 9.6, 25.8, T, LRS, full=3 - i // 3)
        f[f"eat_{i}"] = g
    for i in range(8):
        g = leo_stand(LP(legs=i % 4, ears="flap", mouth="tongue"))
        if i % 4 in (0, 1):
            g = with_fx(g, [(DUST, 27, 26 + (i % 2))], T)
        f[f"run_{i}"] = g
    return f


L_CLIPS = {
    "idle": ["stand_0", "stand_1", "stand_b2", "stand_b1", "stand_0", "blink", "stand_1", "lick", "stand_b1", "perk"],
    "blink": ["stand_0", "stand_1", "stand_b2", "stand_b1", "blink"],
    "sleep": [f"sleep_{i}" for i in range(5)],
    "tired": ["tired_0", "tired_1"],
    "stretch": ["bow", "yawn"],
    "happy": ["happy_0", "happy_3"],
    "love": ["love_0", "love_2", "love_3", "love_5", "love_6"],
    "dance": ["dance_1", "dance_5"],
    "wave": ["wave_0", "wave_2"],
    "eat": ["eat_0", "eat_1"],
    "run": ["run_0", "run_2"],
}
# Calm clips at 4 fps: the tail wags (0 1 2 1), breathing every 2.5 s.
_WAG = [0, 1, 2, 1]
_L_IDLE_F = [("stand_b" if (i % 10) >= 5 else "stand_") + str(_WAG[i % 4]) for i in range(20)]
_L_IDLE_F[7] = "blink_b"
_L_IDLE_F[12] = _L_IDLE_F[13] = "lick"
_L_IDLE_F[17] = "perk"
_L_BLINK_F = list(_L_IDLE_F[:7]) + [_L_IDLE_F[7]] + [("stand_b" if (i % 10) >= 5 else "stand_") + str(_WAG[i % 4]) for i in range(8, 20)]
for _i in (4, 14):
    _L_BLINK_F[_i] = "blink" if (_i % 10) < 5 else "blink_b"
L_CLIPS_FAST = {
    "idle": _L_IDLE_F,
    "blink": _L_BLINK_F,
    "sleep": [f"sleepf_{i % 10}" for i in range(20)],
    "happy": [f"happy_{i}" for i in range(8)],
    "love": [f"love_{i}" for i in range(8)],
    "dance": [f"dance_{i}" for i in range(8)],
    "wave": [f"wave_{i}" for i in range(8)],
    "eat": [f"eat_{i}" for i in range(8)],
    "run": [f"run_{i}" for i in range(8)],
}
L_STAND = (0, 3, 24, 22)
L_LIE = (0, 10, 24, 22)
L_BEG = (4, 1, 24, 22)
L_CROPS = {k: L_STAND for k in L_CLIPS}
L_CROPS.update({"sleep": L_LIE, "tired": L_LIE, "dance": L_BEG, "wave": L_BEG, "stretch": (0, 7, 24, 22)})

BADGE = {"idle": "heart", "blink": "heart", "eat": "heart", "sleep": "zzz", "tired": "zzz", "love": "hearts",
         "happy": "sparkle", "dance": "sparkle", "wave": "sparkle", "stretch": "sparkle", "run": "sparkle"}


# ================================================================== export

PETS = {
    # nome Swift: (frame, clip 1 fps, clip 4 fps, ritagli del muso, palette, ruoli degli stili)
    "achille": (achille_frames, A_CLIPS, A_CLIPS_FAST, A_CROPS, A_PALETTE, (AO, AF, AE, AL)),
    "leo": (leo_frames, L_CLIPS, L_CLIPS_FAST, L_CROPS, L_PALETTE, (LO, LF, LE, LL)),
}
KINDS = ("idle", "blink", "sleep", "eat", "run", "happy", "love", "tired", "dance", "wave", "stretch")
LIVELY = ("eat", "run", "happy", "love", "dance", "wave")
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Packages", "PetCore", "Sources",
                   "PetCore", "BuiltIn", "HouseDogsArt.generated.swift")


def rows_of(g: Grid, symbols: str) -> list[str]:
    return ["".join(symbols[g.get(x, y)] for x in range(32)) for y in range(32)]


def check(name: str) -> None:
    frames_fn, clips, fast, crops, palette, _ = PETS[name]
    frames = frames_fn()
    assert len(palette) + 1 <= 16, f"{name}: troppi colori"
    assert set(clips) == set(KINDS), f"{name}: mancano animazioni"
    for k, steps in clips.items():
        assert 10 % len(steps) == 0, f"{name}/{k}: ciclo {len(steps)} non divide 10"
        assert all(s in frames for s in steps), f"{name}/{k}"
    for k, steps in fast.items():
        assert k in clips and len(steps) % 4 == 0 and 10 % (len(steps) // 4) == 0, f"{name}/{k} veloce"
        assert all(s in frames for s in steps), f"{name}/{k} veloce"
        assert len(steps) == (8 if k in LIVELY else 20), f"{name}/{k}: 8 passi (vivaci) o 20 (calme)"
    for k, (x, y, w, h) in crops.items():
        assert 0 <= x and 0 <= y and x + w <= 32 and y + h <= 32, f"{name}/{k}: ritaglio fuori"


def export_swift(path: str) -> None:
    lines = ["// GENERATED by Tools/art/house_dogs.py. Do not edit by hand.", "// swiftlint:disable all", "",
             "extension BuiltInArt {"]
    for name, (frames_fn, clips, fast, crops, palette, roles) in PETS.items():
        check(name)
        frames = frames_fn()
        used = [n for n in frames if any(n in s for s in list(clips.values()) + list(fast.values()))]
        symbols = "." + "".join(sym for sym, _ in palette)
        pal = ", ".join(["0x00000000"] + [f"0x{c:06X}FF" for _, c in palette])
        o, f, e, l = roles
        lines += [f"    /// Ruoli degli stili: contorno {o}, pelo {f}, occhi {e}, luce {l}.",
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
            x, y, w, h = crops[k]
            st = ", ".join(f'"{s}"' for s in clips[k])
            lines.append(f'            "{k}": .init(steps: [{st}], face: PixelRect(x: {x}, y: {y}, width: {w}, height: {h}), '
                         f'badge: "{BADGE[k]}"),')
        lines += ["        ],", "        fastClips: ["]
        for k in KINDS:
            if k not in fast:
                continue
            x, y, w, h = crops[k]
            st = ", ".join(f'"{s}"' for s in fast[k])
            lines.append(f'            "{k}": .init(steps: [{st}],')
            lines.append(f"                         face: PixelRect(x: {x}, y: {y}, width: {w}, height: {h}), "
                         f'badge: "{BADGE[k]}"),')
        lines += ["        ]", "    )", ""]
    lines.append("}")
    with open(path, "w") as fh:
        fh.write("\n".join(lines) + "\n")


def export_previews(out: str) -> None:
    """Un GIF per pet con le 11 animazioni insieme, a 4 passi al secondo (10 s)."""
    from PIL import Image, ImageDraw
    os.makedirs(out, exist_ok=True)
    cell = 140
    for name, (frames_fn, clips, fast, _, palette, _) in PETS.items():
        frames = frames_fn()
        cache: dict[str, Image.Image] = {}

        def img(n: str) -> Image.Image:
            if n not in cache:
                im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
                for y in range(32):
                    for x in range(32):
                        v = frames[n].get(x, y)
                        if v:
                            c = palette[v - 1][1]
                            im.putpixel((x, y), (c >> 16, c >> 8 & 255, c & 255, 255))
                cache[n] = im.resize((cell - 12, cell - 12), Image.NEAREST)
            return cache[n]

        shots = []
        for t in range(40):
            c = Image.new("RGB", (4 * cell, 3 * (cell + 16)), (24, 20, 30))
            d = ImageDraw.Draw(c)
            for k, kind in enumerate(KINDS):
                steps = fast.get(kind)
                n = steps[t % len(steps)] if steps else clips[kind][(t // 4) % len(clips[kind])]
                ox, oy = (k % 4) * cell, (k // 4) * (cell + 16)
                c.paste(img(n), (ox + 6, oy + 2), img(n))
                d.text((ox + 8, oy + cell), kind, fill=(240, 215, 230))
            shots.append(c.convert("P", palette=Image.ADAPTIVE, colors=96))
        shots[0].save(os.path.join(out, f"{name}.gif"), save_all=True, append_images=shots[1:], duration=250, loop=0)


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
