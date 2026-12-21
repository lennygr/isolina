"""Pet da foto 2.0, "Modello + colori della foto": un modello pixel disegnato a mano per
ogni specie (e famiglia), con una posa vera per ogni animazione, come Achille e Leo
(`house_dogs.py`). Dalla foto arrivano solo i colori: per questo la palette è a zone,
uguale per tutti i modelli, e l'app la ricolora (`PhotoModels.swift`).

    python3 Tools/art/photo_models.py                 # scrive PhotoModelsArt.generated.swift
    python3 Tools/art/photo_models.py --preview DIR   # + un GIF e un PNG per modello (Pillow)

Zone della palette (indice: simbolo):
    1 o contorno       2 f pelo          3 s pelo in ombra   4 w pancia, muso, zampe
    5 W pancia ombra   6 a orecchie dentro, becco, pinne     7 A accento in ombra
    8 h macchia sulla testa (pelo se spenta)   9 b macchia sul corpo (pelo se spenta)
    10 n naso, bocca   11 p rosa: lingua, guance   12 e occhi   13 l luce degli occhi
    14 H cuori         15 z effetti: zeta, note, polvere, ciotola
"""
from __future__ import annotations

import os
import sys
from dataclasses import dataclass, replace

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from rig import Grid, SU, capsule, ellipse, part, polygon, ring, shade_bottom  # noqa: E402
from house_dogs import (BADGE, DROP, DUST, HEART, HEART_5, HOP, KINDS, LIVELY, NOTE, SPARK, SPARK_L,  # noqa: E402
                        SWAY, WAVE, Z_L, Z_S, rows_of)

O, F, S, W, WS, A, AS, HP, BP, N, PK, EY, EL, HT, FX = range(1, 16)
SYMBOLS = ".ofswWaAhbnpelHz"
T = {ch: i for i, ch in enumerate(SYMBOLS) if i}

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Packages", "PetCore", "Sources",
                   "PetCore", "BuiltIn", "PhotoModelsArt.generated.swift")


def P(x: float, y: float) -> tuple[int, int]:
    return int(round(x * SU + 4)), int(round(y * SU + 4))


def E(cx: float, cy: float, rx: float, ry: float) -> set:
    return ellipse(int(round(cx * SU + 4)), int(round(cy * SU + 4)), int(round(rx * SU)), int(round(ry * SU)))


def C(pts: list[tuple[float, float]], r: float) -> set:
    return capsule([P(x, y) for x, y in pts], int(round(r * SU)))


def POLY(pts: list[tuple[float, float]]) -> set:
    return polygon([P(x, y) for x, y in pts])


def stamp(g: Grid, rows: list[str], x0: int, y0: int) -> None:
    for dy, row in enumerate(rows):
        for dx, ch in enumerate(row):
            if ch != "." and ch in TABLE_FX:
                g.set(x0 + dx, y0 + dy, TABLE_FX[ch])


TABLE_FX = {"h": HT, "y": FX, "z": FX}


def with_fx(g: Grid, items: list[tuple[list[str], int, int]]) -> Grid:
    """Cuori col contorno, il resto solo sui pixel vuoti (come Achille)."""
    g = g.copy()
    for rows, x0, y0 in items:
        cells = {(x0 + dx, y0 + dy) for dy, row in enumerate(rows) for dx, ch in enumerate(row) if ch != "."}
        if any(ch == "h" for row in rows for ch in row):
            for p in ring(cells):
                if g.get(*p) == 0:
                    g.set(*p, O)
            stamp(g, rows, x0, y0)
        else:
            for dy, row in enumerate(rows):
                for dx, ch in enumerate(row):
                    if ch != "." and g.get(x0 + dx, y0 + dy) == 0:
                        g.set(x0 + dx, y0 + dy, TABLE_FX[ch])
    return g


@dataclass(frozen=True)
class Pose:
    dy: int = 0            # tutto il corpo (negativo = su)
    breathe: bool = False
    eyes: str = "open"     # open, closed, happy, half, heart, look
    mouth: str = "shut"    # shut, tongue, open, yawn, chew
    paw: str = ""          # "", r1, r2, r3 (zampa/ala destra alzata), both
    head_dy: int = 0       # testa giù (mangia)
    tilt: int = 0          # testa di lato
    sway: int = 0          # balla
    lie: bool = False      # sdraiato (dorme, stanco)
    run: int = -1          # 0..3: corre (di fronte, saltellando)
    bow: bool = False      # si stiracchia


# ------------------------------------------------------------------ occhi e bocca, per tutti

def eyes(g: Grid, xs: tuple[int, int], y: int, state: str, tall: int = 2, lid: int = F) -> None:
    for i, x in enumerate(xs):
        for dy in range(tall):
            for dx in range(2):
                g.set(x + dx, y + dy, lid)
        bottom = y + tall - 1
        if state in ("open", "look"):
            for dy in range(tall):
                for dx in range(2):
                    g.set(x + dx, y + dy, EY)
            g.set(x + (1 if state == "look" and i == 0 else 0), y, EL)
        elif state == "closed":
            g.set(x - (1 if i == 0 else 0), bottom, EY)
            g.set(x, bottom, EY); g.set(x + 1, bottom, EY)
            g.set(x + (2 if i == 1 else 0), bottom, EY)
        elif state == "half":
            for dx in range(2):
                g.set(x + dx, bottom - 1, O); g.set(x + dx, bottom, EY)
        elif state == "happy":
            g.set(x - 1 if i == 0 else x, bottom, EY)
            g.set(x if i == 0 else x + 1, bottom - 1, EY)
            g.set(x + 1 if i == 0 else x + 2, bottom, EY)
        elif state == "heart":
            for dx, dy in ((0, 0), (2, 0), (0, 1), (1, 1), (2, 1), (1, 2)):
                g.set(x - (1 if i == 0 else 0) + dx, y + dy - (1 if tall == 2 else 0), HT)


def mouth(g: Grid, ix: int, y: int, state: str) -> None:
    """Bocca sotto il naso: ix è la colonna a sinistra del centro."""
    if state in ("shut", "tongue", "chew"):
        for x, yy in ((ix - 1, y), (ix, y + 1), (ix + 1, y + 1), (ix + 2, y)):
            g.set(x, yy, N)
        if state == "tongue":
            g.set(ix, y + 2, PK); g.set(ix + 1, y + 2, PK); g.set(ix + 1, y + 3, PK); g.set(ix, y + 3, O)
            g.set(ix + 2, y + 2, O)
        if state == "chew":
            g.set(ix, y + 2, N); g.set(ix + 1, y + 2, N)
    elif state == "open":
        for x in range(ix - 1, ix + 3):
            g.set(x, y, N)
        for x in range(ix, ix + 2):
            g.set(x, y + 1, PK)
        g.set(ix - 1, y + 1, N); g.set(ix + 2, y + 1, N)
    elif state == "yawn":
        for yy in range(y, y + 3):
            for x in range(ix - 1, ix + 3):
                g.set(x, yy, N)
        g.set(ix, y + 2, PK); g.set(ix + 1, y + 2, PK)


# ================================================================== quadrupedi

@dataclass(frozen=True)
class Quad:
    head: tuple[float, float] = (8.4, 6.4)   # raggi della testa
    head_y: float = 12.6
    ears: str = "erect"     # erect, floppy, long, cat, rabbit, round, horse, none
    muzzle: str = "dog"     # dog, cat, rabbit, rodent, long, flat
    body: tuple[float, float] = (7.0, 5.6)
    body_y: float = 23.2
    hips: float = 3.6
    tail: str = "wag"       # wag, long, puff, none, horn
    eye_dx: float = 4.6
    eye_tall: int = 2
    cheeks: bool = True


def q_ears(g: Grid, q: Quad, cx: float, hy: float, p: Pose, behind: bool) -> None:
    rx, ry = q.head
    for s in (-1, 1):
        if q.ears == "erect" and behind:
            pts = [(cx + s * (rx * 0.25), hy - ry * 0.75), (cx + s * (rx * 0.95), hy - ry * 1.75),
                   (cx + s * (rx * 0.95), hy - ry * 0.3)]
            ear = POLY(pts)
            part(g, ear, F)
            inner = POLY([(cx + s * (rx * 0.45), hy - ry * 0.8), (cx + s * (rx * 0.85), hy - ry * 1.45),
                          (cx + s * (rx * 0.85), hy - ry * 0.55)])
            g.paint_where(inner, A, (F,))
        elif q.ears == "cat" and behind:
            ear = POLY([(cx + s * (rx * 0.2), hy - ry * 0.8), (cx + s * (rx * 0.85), hy - ry * 1.55),
                        (cx + s * (rx * 0.95), hy - ry * 0.25)])
            part(g, ear, F)
            g.paint_where(POLY([(cx + s * (rx * 0.42), hy - ry * 0.8), (cx + s * (rx * 0.8), hy - ry * 1.25),
                                (cx + s * (rx * 0.82), hy - ry * 0.5)]), A, (F,))
        elif q.ears == "rabbit" and behind:
            lean = 0.6 if p.eyes in ("happy", "heart") else 0.0
            top = hy - ry - 9.0 + (2.0 if p.lie else 0.0)
            ear = C([(cx + s * 2.6, hy - ry * 0.6), (cx + s * (3.2 + lean), top)], 1.9)
            part(g, ear, F)
            g.paint_where(C([(cx + s * 2.6, hy - ry * 0.8), (cx + s * (3.2 + lean), top + 1.2)], 0.8), A, (F,))
        elif q.ears == "round" and behind:
            ear = E(cx + s * rx * 0.72, hy - ry * 0.82, 2.4, 2.2)
            part(g, ear, F)
            g.paint_where(E(cx + s * rx * 0.72, hy - ry * 0.78, 1.2, 1.1), A, (F,))
        elif q.ears == "horse" and behind:
            ear = POLY([(cx + s * 1.6, hy - ry * 0.8), (cx + s * 3.6, hy - ry * 1.6), (cx + s * 4.4, hy - ry * 0.6)])
            part(g, ear, F)
            g.paint_where(POLY([(cx + s * 2.4, hy - ry * 0.85), (cx + s * 3.6, hy - ry * 1.35),
                                (cx + s * 3.9, hy - ry * 0.75)]), A, (F,))
        elif q.ears == "floppy" and not behind:
            lift = -0.8 if p.eyes == "look" else 0.0
            ear = POLY([(cx + s * (rx * 0.45), hy - ry * 0.95 + lift), (cx + s * (rx * 1.12), hy - ry * 0.75 + lift),
                        (cx + s * (rx * 1.18), hy + ry * 0.05), (cx + s * (rx * 0.92), hy + ry * 0.2)])
            part(g, ear, A)
            shade_bottom(g, ear, A, AS)
        elif q.ears == "long" and not behind:
            ear = C([(cx + s * (rx * 0.82), hy - ry * 0.55), (cx + s * (rx * 1.05), hy + ry * 0.75)], 2.1)
            part(g, ear, A)
            shade_bottom(g, ear, A, AS)


def q_head(g: Grid, q: Quad, cx: float, hy: float, p: Pose) -> None:
    rx, ry = q.head
    q_ears(g, q, cx, hy, p, behind=True)
    head = E(cx, hy, rx, ry)
    part(g, head, F)
    shade_bottom(g, head, F, S)
    ix, iy = int(round(cx - 0.5)), int(round(hy))
    # macchia sulla testa: intorno all'occhio sinistro, fino all'orecchio
    g.paint_where(E(cx - q.eye_dx - 0.4, hy - 1.4, 3.0, 2.8), HP, (F,))
    if q.ears in ("erect", "cat", "horse"):
        g.paint_where(POLY([(cx - rx * 0.25, hy - ry * 0.7), (cx - rx * 0.95, hy - ry * 1.75),
                            (cx - rx * 0.95, hy - ry * 0.3)]), HP, (F,))
    ny = iy + 1
    if q.muzzle == "dog":
        muz = E(cx, hy + 2.4, 3.6, 2.4)
        g.paint_where(muz, W, (F, S, HP))
        g.paint(E(cx, hy + 1.1, 1.6, 0.9), N)
        mouth(g, ix, ny + 2, p.mouth)
    elif q.muzzle == "long":
        muz = E(cx, hy + 3.0, 4.2, 3.0)
        part(g, muz, W)
        shade_bottom(g, muz, W, WS)
        g.set(ix - 1, iy + 3, N); g.set(ix + 2, iy + 3, N)
        mouth(g, ix, iy + 5, p.mouth if p.mouth != "tongue" else "shut")
    elif q.muzzle in ("cat", "rabbit"):
        g.paint_where(E(cx, hy + 2.0, 3.0, 1.8), W, (F, S, HP))
        g.set(ix, iy + 1, PK); g.set(ix + 1, iy + 1, PK)
        mouth(g, ix, iy + 2, p.mouth)
        if q.muzzle == "cat" and p.mouth == "shut":
            for s, x0 in ((-1, ix - 4), (1, ix + 5)):
                g.set(x0, iy + 2, O)
    elif q.muzzle == "rodent":
        for s in (-1, 1):
            g.paint_where(E(cx + s * 3.2, hy + 2.2, 2.8, 2.2), W, (F, S, HP))
        g.set(ix, iy + 1, PK); g.set(ix + 1, iy + 1, PK)
        mouth(g, ix, iy + 2, p.mouth)
    elif q.muzzle == "flat":
        g.paint(E(cx, hy + 1.2, 1.4, 0.8), N)
        mouth(g, ix, iy + 2, p.mouth)
    ex = int(round(q.eye_dx))
    eyes(g, (ix - ex, ix + ex), iy - 2 - (q.eye_tall - 2), p.eyes, q.eye_tall)
    if q.cheeks and p.eyes in ("happy", "heart", "closed"):
        g.set(ix - ex - 1, iy + 2, PK); g.set(ix + ex + 2, iy + 2, PK)
    q_ears(g, q, cx, hy, p, behind=False)


def q_tail(g: Grid, q: Quad, x: float, y: float, wag: int) -> None:
    if q.tail == "wag":
        t = C([(x, y), (x + 3.0 + wag * 0.6, y - 4.0), (x + 2.0 + wag, y - 7.0)], 1.3)
        part(g, t, F)
    elif q.tail == "long":
        t = C([(x, y + 2.0), (x + 4.0, y + 1.0), (x + 5.0 + wag * 0.5, y - 3.0), (x + 4.0 + wag, y - 6.0)], 1.2)
        part(g, t, F)
        g.paint_where(E(x + 4.0 + wag, y - 6.0, 1.4, 1.4), HP, (F,))
    elif q.tail == "puff":
        t = E(x + 1.6, y + 1.0, 2.0, 2.0)
        part(g, t, W)
    elif q.tail == "horn":
        t = C([(x, y - 1.0), (x + 2.6 + wag * 0.4, y + 3.0)], 1.0)
        part(g, t, F)
        g.paint(E(x + 2.8 + wag * 0.4, y + 4.4, 1.2, 1.4), A)


def q_draw(q: Quad, p: Pose) -> Grid:
    g = Grid()
    cx = 15.5
    rx, ry = q.body
    if p.lie or p.bow:
        b = 0.4 if p.breathe else 0.0
        q_tail(g, q, cx + rx + 1.0, 26.0, 0)
        for s in (-1, 1):
            hip = E(cx + s * (rx + 2.6), 27.4, q.hips + 0.4, 2.6 + b)
            part(g, hip, F)
            shade_bottom(g, hip, F, S)
        body = E(cx, 26.6 - b, rx + 3.0, 3.6 + b)
        part(g, body, F)
        shade_bottom(g, body, F, S)
        g.paint_where(E(cx + rx * 0.6, 25.4, 3.0, 2.0), BP, (F,))
        hy = q.head_y + 8.4 + (0.6 if p.breathe else 0) - (3.0 if p.bow else 0.0) + p.head_dy
        q_head(g, q, cx + p.tilt, hy, p)
        for s in (-1, 1):
            paw = E(cx + s * 4.4, 29.4, 2.6, 1.4)
            part(g, paw, W)
            shade_bottom(g, paw, W, WS)
        return g
    dy = p.dy
    lift = (0, 0)
    if p.run >= 0:
        dy += (0, -1, -2, -1)[p.run % 4]
        lift = ((1, 0), (2, 0), (0, 1), (0, 2))[p.run % 4]
    bb = 1 if p.breathe else 0
    sway = p.sway
    q_tail(g, q, cx + rx - 1.0 + sway * 0.4, q.body_y + 2.0 + dy, (1 if sway > 0 or p.run % 2 == 1 else -1)
           if (sway or p.run >= 0 or p.eyes in ("happy", "heart")) else 0)
    for s in (-1, 1):
        hip = E(cx + s * (rx - 0.4), q.body_y + 3.6 + dy, q.hips, q.hips * 0.85)
        part(g, hip, F)
        shade_bottom(g, hip, F, S)
    body = E(cx + sway * 0.6, q.body_y + dy + bb * 0.3, rx + bb * 0.4, ry - bb * 0.3)
    part(g, body, F)
    shade_bottom(g, body, F, S)
    g.paint_where(E(cx + rx * 0.55 + sway * 0.6, q.body_y - 0.8 + dy, 2.6, 2.4), BP, (F,))
    g.paint_where(E(cx + sway * 0.6, q.body_y + 1.0 + dy, rx * 0.55, ry * 0.85), W, (F, S, BP))
    raised = {1} if p.paw.startswith("r") else ({-1, 1} if p.paw == "both" else set())
    for i, s in enumerate((-1, 1)):
        if s in raised:
            continue
        up = lift[i] if p.run >= 0 else 0
        paw = E(cx + s * 2.9 + sway * 0.4, q.body_y + 5.6 + dy - up, 2.1, 1.5)
        part(g, paw, W)
        shade_bottom(g, paw, W, WS)
    hx = cx + p.tilt + sway
    q_head(g, q, hx, q.head_y + dy + bb + p.head_dy, p)
    for s in sorted(raised):
        lvl = {"r1": 0, "r2": 1, "r3": 2, "both": 1}[p.paw]
        px, py = cx + s * (rx + 1.2 + lvl * 0.5), q.body_y - 2.0 + dy - lvl * 2.0
        leg = C([(cx + s * 3.6, q.body_y + 1.6 + dy), (px, py + 0.8)], 1.6)
        part(g, leg, W)
        part(g, E(px, py, 1.9, 1.7), W)
    return g


# ================================================================== uccelli

@dataclass(frozen=True)
class Bird:
    body: tuple[float, float] = (7.0, 8.0)
    beak: str = "small"     # small, hook, flat, comb
    crest: bool = False


def b_draw(m: Bird, p: Pose) -> Grid:
    g = Grid()
    cx = 15.5
    rx, ry = m.body
    dy = p.dy + (1 if p.lie else 0)
    if p.run >= 0:
        dy += (0, -2, -3, -1)[p.run % 4]
    bb = 0.4 if p.breathe else 0.0
    cy = 19.0 + dy + (2.0 if p.lie else 0.0)
    sx = cx + p.sway * 0.8
    # zampe
    if not p.lie:
        for s in (-1, 1):
            for k in (-1, 0, 1):
                g.set(int(round(sx + s * 2.5)) + k, int(round(cy + ry)) + 1, A)
            g.set(int(round(sx + s * 2.5)), int(round(cy + ry)), A)
    if m.beak == "flat":  # papera: coda a punta
        part(g, POLY([(sx + rx - 2, cy + 2), (sx + rx + 3.0, cy - 1.0), (sx + rx, cy + 4)]), F)
    body = E(sx, cy + bb * 0.5, rx + (1.4 if p.lie else 0) + bb * 0.4, ry - (1.6 if p.lie else 0))
    part(g, body, F)
    shade_bottom(g, body, F, S)
    g.paint_where(E(sx, cy + 2.6, rx * 0.6, ry * 0.55), W, (F, S))
    if m.crest:
        crest = POLY([(sx - 1, cy - ry + 1), (sx + 0.6, cy - ry - 3.4), (sx + 2.2, cy - ry + 0.6)])
        part(g, crest, HP)
    if m.beak == "comb":
        part(g, E(sx, cy - ry + 0.2, 2.0, 1.6), PK)
    # macchia della testa: un cappuccio
    g.paint_where(E(sx, cy - ry + 2.4, rx * 0.75, 2.6), HP, (F,))
    # ali (macchia del corpo), quella destra si alza per salutare o correre
    up = {"r1": 1, "r2": 2, "r3": 3, "both": 2}.get(p.paw, 0)
    flap = (0, 2, 3, 1)[p.run % 4] if p.run >= 0 else 0
    for s in (-1, 1):
        lift = max(up if s == 1 or p.paw == "both" else 0, flap)
        if lift:
            wing = POLY([(sx + s * (rx - 1.0), cy - 0.5), (sx + s * (rx + 3.6), cy - 1.0 - lift * 1.8),
                         (sx + s * (rx + 2.0), cy + 2.5)])
        else:
            wing = E(sx + s * (rx - 0.6), cy + 1.0, 2.2, 4.0)
        part(g, wing, BP)
        shade_bottom(g, wing, BP, S)
    ix, iy = int(round(sx - 0.5)), int(round(cy - ry * 0.35 + p.head_dy + (1 if p.lie else 0)))
    eyes(g, (ix - 3, ix + 3), iy - 1, p.eyes, 2)
    # becco
    by = iy + 2
    if m.beak == "hook":
        part(g, POLY([(ix - 0.6, by - 0.4), (ix + 2.6, by - 0.4), (ix + 2.0, by + 2.6), (ix + 1.0, by + 1.6)]), A)
    elif m.beak == "flat":
        part(g, E(sx, by + 0.6, 2.6, 1.2), A)
        shade_bottom(g, E(sx, by + 0.6, 2.6, 1.2), A, AS)
    else:
        part(g, POLY([(ix - 0.4, by), (ix + 2.4, by), (ix + 1.0, by + 2.2)]), A)
    if p.mouth in ("open", "yawn", "chew"):
        g.set(ix, by + 1, N); g.set(ix + 1, by + 1, N)
    if p.eyes in ("happy", "heart", "closed"):
        g.set(ix - 4, iy + 2, PK); g.set(ix + 5, iy + 2, PK)
    return g


# ================================================================== pesci

@dataclass(frozen=True)
class Fish:
    body: tuple[float, float] = (8.0, 6.0)


def f_draw(m: Fish, p: Pose) -> Grid:
    g = Grid()
    rx, ry = m.body
    swim = (0, 1, 0, -1)[p.run % 4] if p.run >= 0 else 0
    cx = 14.5 + p.sway * 0.8 + swim
    cy = 17.0 + p.dy + (3.0 if p.lie else 0.0) + (0.4 if p.breathe else 0.0)
    wag = (1 if p.run % 2 else -1) if p.run >= 0 else p.sway
    tail = POLY([(cx + rx - 1.5, cy), (cx + rx + 5.0, cy - 4.2 + wag), (cx + rx + 3.6, cy),
                 (cx + rx + 5.0, cy + 4.2 + wag)])
    part(g, tail, A)
    shade_bottom(g, tail, A, AS)
    top = POLY([(cx - 2.0, cy - ry + 0.6), (cx + 1.6, cy - ry - 2.6), (cx + 4.2, cy - ry + 1.0)])
    part(g, top, A)
    body = E(cx, cy, rx, ry - (0.8 if p.lie else 0))
    part(g, body, F)
    shade_bottom(g, body, F, S)
    g.paint_where(E(cx - 0.6, cy + 2.4, rx * 0.7, ry * 0.45), W, (F, S))
    g.paint_where(E(cx - rx * 0.55, cy - 1.0, 2.6, 3.6), HP, (F,))
    for k in (-1, 1):  # strisce del corpo
        g.paint_where(E(cx + 2.4 + k * 2.4, cy - 0.6, 0.8, ry - 1.4), BP, (F,))
    up = {"r1": 1, "r2": 2, "r3": 3, "both": 2}.get(p.paw, 0)
    fin = POLY([(cx + 2.4, cy + 2.0), (cx + 5.6, cy + 3.0 - up * 1.6), (cx + 4.6, cy + 4.6)])
    part(g, fin, A)
    ix, iy = int(round(cx - rx * 0.3)), int(round(cy - 2.0 + p.head_dy))
    g.paint_where(E(ix + 0.5, iy + 1.6, 4.2, 2.6), F, (HP, BP))  # muso pulito
    eyes(g, (ix - 3, ix + 3), iy, p.eyes, 2)
    my = iy + 3
    if p.mouth in ("open", "yawn", "chew", "tongue"):
        g.set(ix, my, N); g.set(ix + 1, my, N); g.set(ix, my + 1, PK); g.set(ix + 1, my + 1, N)
    else:
        g.set(ix, my, N); g.set(ix + 1, my, N)
    if p.eyes in ("happy", "heart", "closed"):
        g.set(ix - 4, iy + 2, PK); g.set(ix + 5, iy + 2, PK)
    return g


# ================================================================== tartaruga, lucertola, rana, insetto

def turtle_draw(p: Pose) -> Grid:
    g = Grid()
    cx = 15.5
    dy = p.dy + ((0, -1, -1, 0)[p.run % 4] if p.run >= 0 else 0)
    cy = 22.0 + dy + (1.0 if p.lie else 0.0)
    sx = cx + p.sway * 0.6
    step = (p.run % 2) if p.run >= 0 else 0
    for i, s in enumerate((-1, 1)):
        up = 1 if (p.run >= 0 and i == step) else 0
        if s == 1 and p.paw:
            lvl = {"r1": 0, "r2": 1, "r3": 2, "both": 1}[p.paw]
            leg = C([(sx + 6.0, cy + 1.0), (sx + 10.0, cy - 2.0 - lvl * 2.0)], 1.6)
        else:
            leg = E(sx + s * 7.4, cy + 4.0 - up, 2.4, 1.8)
        part(g, leg, A)
        shade_bottom(g, leg, A, AS)
    part(g, E(sx + 9.6, cy + 2.0, 1.4, 0.9), A)  # coda
    shell = E(sx, cy, 9.2, 6.6 - (0.6 if p.lie else 0))
    part(g, shell, F)
    shade_bottom(g, shell, F, S)
    # piastre (macchia del corpo) e bordo
    for x, y in ((-3.6, -1.6), (0.0, -2.6), (3.6, -1.6), (-1.8, 1.4), (1.8, 1.4)):
        g.paint_where(E(sx + x, cy + y, 1.5, 1.2), BP, (F,))
    g.paint_where({(x, y) for x, y in shell if y >= int(cy) + 4}, W, (F, S, BP))
    hx = sx - 0.2 + p.tilt
    hy = cy - 7.6 + (3.0 if p.lie else 0.0) + p.head_dy + (0.6 if p.breathe else 0)
    head = E(hx, hy, 4.6, 4.0)
    part(g, head, A)
    shade_bottom(g, head, A, AS)
    g.paint_where(E(hx, hy - 2.0, 3.0, 1.4), HP, (A,))
    ix, iy = int(round(hx - 0.5)), int(round(hy))
    eyes(g, (ix - 2, ix + 2), iy - 1, p.eyes, 2, lid=A)
    mouth(g, ix, iy + 2, p.mouth if p.mouth != "tongue" else "shut")
    if p.eyes in ("happy", "heart", "closed"):
        g.set(ix - 3, iy + 1, PK); g.set(ix + 4, iy + 1, PK)
    return g


def lizard_draw(p: Pose) -> Grid:
    g = Grid()
    cx = 15.5
    dy = p.dy + ((0, -1, -2, -1)[p.run % 4] if p.run >= 0 else 0)
    sx = cx + p.sway * 0.6
    cy = 22.0 + dy + (1.6 if p.lie else 0.0)
    wag = p.sway if p.sway else ((1 if p.run % 2 else -1) if p.run >= 0 else 0)
    tail = C([(sx + 3.0, cy + 3.0), (sx + 8.0, cy + 5.0), (sx + 11.0 + wag, cy + 1.0), (sx + 9.0 + wag, cy - 2.0)],
             1.2)
    part(g, tail, F)
    for i, s in enumerate((-1, 1)):
        for k, fy in enumerate((-1.6, 3.4)):
            up = 1 if (p.run >= 0 and (i + k + p.run) % 2 == 0) else 0
            if s == 1 and k == 0 and p.paw:
                lvl = {"r1": 0, "r2": 1, "r3": 2, "both": 1}[p.paw]
                leg = C([(sx + 3.0, cy - 1.0), (sx + 7.6, cy - 4.4 - lvl * 1.8)], 1.1)
            else:
                leg = C([(sx + s * 3.0, cy + fy), (sx + s * 6.6, cy + fy + 1.6 - up)], 1.1)
            part(g, leg, F)
            g.set(int(round(sx + s * 7.2)), int(round(cy + fy + 2.4 - up)), O)
    body = E(sx, cy + 1.0, 4.6, 5.6 - (0.8 if p.lie else 0))
    part(g, body, F)
    shade_bottom(g, body, F, S)
    g.paint_where(E(sx, cy + 1.6, 2.4, 3.8), W, (F, S))
    for y in (-2.0, 1.0, 4.0):
        g.paint_where(E(sx + 3.0, cy + y, 1.0, 0.8), BP, (F, S))
        g.paint_where(E(sx - 3.0, cy + y, 1.0, 0.8), BP, (F, S))
    hx = sx + p.tilt
    hy = cy - 7.0 + (2.6 if p.lie else 0.0) + p.head_dy + (0.6 if p.breathe else 0)
    head = E(hx, hy, 6.0, 4.2)
    part(g, head, F)
    shade_bottom(g, head, F, S)
    g.paint_where(E(hx, hy - 2.4, 3.6, 1.2), HP, (F,))
    ix, iy = int(round(hx - 0.5)), int(round(hy))
    eyes(g, (ix - 4, ix + 4), iy - 2, p.eyes, 2)
    g.paint_where(E(hx, hy + 2.0, 3.6, 1.2), W, (F, S))
    if p.mouth in ("open", "yawn", "tongue"):
        mouth(g, ix, iy + 2, "open")
    else:
        for x in range(ix - 2, ix + 4):
            g.set(x, iy + 2, N)
    if p.eyes in ("happy", "heart", "closed"):
        g.set(ix - 5, iy + 1, PK); g.set(ix + 6, iy + 1, PK)
    return g


def frog_draw(p: Pose) -> Grid:
    g = Grid()
    cx = 15.5
    dy = p.dy + ((0, -2, -4, -2)[p.run % 4] if p.run >= 0 else 0)
    sx = cx + p.sway * 0.8
    cy = 21.6 + dy + (1.4 if p.lie else 0.0)
    bb = 0.5 if p.breathe else 0.0
    for s in (-1, 1):
        leg = E(sx + s * 7.6, cy + 4.6, 3.6, 2.4)
        part(g, leg, F)
        shade_bottom(g, leg, F, S)
        g.paint_where(E(sx + s * 9.0, cy + 6.4, 2.0, 0.8), W, (F, S, O))
    body = E(sx, cy + 1.6, 8.6 + bb, 5.8 - (0.8 if p.lie else 0))
    part(g, body, F)
    shade_bottom(g, body, F, S)
    g.paint_where(E(sx, cy + 3.0, 5.6, 3.6), W, (F, S))
    for x, y in ((-5.0, -0.6), (5.2, 0.4), (3.4, -2.2)):
        g.paint_where(E(sx + x, cy + y, 1.2, 1.0), BP, (F,))
    raised = p.paw
    for s in (-1, 1):
        if s == 1 and raised:
            lvl = {"r1": 0, "r2": 1, "r3": 2, "both": 1}[raised]
            arm = C([(sx + 4.6, cy + 2.6), (sx + 9.6, cy - 2.4 - lvl * 1.8)], 1.2)
        else:
            arm = C([(sx + s * 3.4, cy + 3.4), (sx + s * 4.0, cy + 6.6)], 1.2)
        part(g, arm, F)
    hy = cy - 3.6 + p.head_dy
    ix = int(round(sx - 0.5))
    for s in (-1, 1):
        bump = E(sx + s * 4.6, hy - 1.6, 3.0, 2.8)
        part(g, bump, F)
    g.paint_where(E(sx - 4.6, hy - 2.6, 2.6, 1.4), HP, (F,))
    eyes(g, (ix - 5, ix + 5), int(round(hy - 2.6)), p.eyes, 2)
    my = int(round(hy + 1.4))
    if p.mouth in ("open", "yawn", "tongue"):
        mouth(g, ix, my, "open")
    else:
        for x in range(ix - 3, ix + 5):
            g.set(x, my, N)
        g.set(ix - 4, my - 1, N); g.set(ix + 5, my - 1, N)
    if p.eyes in ("happy", "heart", "closed"):
        g.set(ix - 6, my, PK); g.set(ix + 7, my, PK)
    return g


def insect_draw(p: Pose) -> Grid:
    g = Grid()
    cx = 15.5
    dy = p.dy + ((0, -1, -2, -1)[p.run % 4] if p.run >= 0 else 0)
    sx = cx + p.sway * 0.8
    cy = 21.0 + dy + (1.6 if p.lie else 0.0)
    for k, fy in enumerate((-2.0, 1.0, 4.0)):
        for i, s in enumerate((-1, 1)):
            up = 1 if (p.run >= 0 and (i + k + p.run) % 2 == 0) else 0
            if s == 1 and k == 0 and p.paw:
                lvl = {"r1": 0, "r2": 1, "r3": 2, "both": 1}[p.paw]
                leg = C([(sx + 5.0, cy - 1.0), (sx + 9.4, cy - 4.0 - lvl * 1.8)], 0.7)
            else:
                leg = C([(sx + s * 5.0, cy + fy), (sx + s * 9.0, cy + fy + 2.0 - up)], 0.7)
            g.paint(leg, O)
    shell = E(sx, cy + 1.0, 7.4, 6.6 - (0.6 if p.lie else 0))
    part(g, shell, F)
    shade_bottom(g, shell, F, S)
    for x in range(int(round(sx - 0.5)), int(round(sx + 0.5)) + 1):
        for y in range(int(cy - 5), int(cy + 8)):
            if g.get(x, y) in (F, S):
                g.set(x, y, O)
    for x, y in ((-3.6, -1.4), (3.4, -1.0), (-3.0, 3.0), (3.2, 3.4), (0.0, 5.6)):
        g.paint_where(E(sx + x, cy + y, 1.3, 1.2), BP, (F, S))
    hx = sx + p.tilt
    hy = cy - 6.6 + p.head_dy + (2.0 if p.lie else 0.0) + (0.5 if p.breathe else 0)
    for s in (-1, 1):  # antenne
        g.paint(C([(hx + s * 1.6, hy - 3.0), (hx + s * 3.6, hy - 6.4)], 0.5), O)
        g.set(int(round(hx + s * 3.6 - 0.5)), int(round(hy - 7.2)), A)
    head = E(hx, hy, 4.4, 3.6)
    part(g, head, W)
    g.paint_where(E(hx, hy - 2.2, 3.0, 1.0), HP, (W,))
    g.paint_where(E(hx, hy + 0.4, 3.4, 2.2), A, (W,))  # musetto chiaro: gli occhi si vedono
    ix, iy = int(round(hx - 0.5)), int(round(hy))
    eyes(g, (ix - 2, ix + 2), iy - 1, p.eyes, 2, lid=A)
    if p.mouth in ("open", "yawn", "tongue"):
        mouth(g, ix, iy + 1, "open")
    else:
        g.set(ix, iy + 2, N); g.set(ix + 1, iy + 2, N)
    if p.eyes in ("happy", "heart", "closed"):
        g.set(ix - 3, iy + 1, PK); g.set(ix + 4, iy + 1, PK)
    return g


# ================================================================== modelli

def quad(**kw) -> tuple:
    q = Quad(**kw)
    return (lambda p: q_draw(q, p), True)


def dog(size: str, ears: str) -> Quad:
    head = {"small": (8.8, 6.8), "medium": (8.0, 6.2), "large": (7.4, 5.8)}[size]
    body = {"small": (6.2, 5.0), "medium": (7.2, 5.8), "large": (8.2, 6.6)}[size]
    head_y = {"small": 12.4, "medium": 12.0, "large": 11.6}[size]
    body_y = {"small": 23.6, "medium": 23.0, "large": 22.4}[size]
    eye_dx = {"small": 4.6, "medium": 4.2, "large": 3.8}[size]
    return Quad(head=head, head_y=head_y, ears=ears, muzzle="dog", body=body, body_y=body_y,
                hips={"small": 3.2, "medium": 3.6, "large": 4.0}[size], tail="wag", eye_dx=eye_dx,
                eye_tall=3 if size == "small" else 2)


MODELS: dict[str, tuple] = {}
for _size in ("small", "medium", "large"):
    for _ears in ("erect", "floppy", "long"):
        _q = dog(_size, _ears)
        MODELS[f"dog_{_size}_{_ears}"] = ((lambda q: (lambda p: q_draw(q, p)))(_q), "quad")
MODELS["cat"] = ((lambda q: (lambda p: q_draw(q, p)))(
    Quad(head=(8.2, 6.4), head_y=12.6, ears="cat", muzzle="cat", body=(6.4, 5.6), tail="long", eye_dx=4.2,
         eye_tall=3)), "quad")
MODELS["rabbit"] = ((lambda q: (lambda p: q_draw(q, p)))(
    Quad(head=(7.4, 6.0), head_y=14.4, ears="rabbit", muzzle="rabbit", body=(7.0, 6.0), body_y=24.0, tail="puff",
         eye_dx=3.8, eye_tall=3)), "quad")
MODELS["rodent"] = ((lambda q: (lambda p: q_draw(q, p)))(
    Quad(head=(8.6, 6.8), head_y=14.6, ears="round", muzzle="rodent", body=(8.2, 6.6), body_y=23.6, tail="none",
         eye_dx=3.8, eye_tall=2)), "quad")
MODELS["small_quad"] = ((lambda q: (lambda p: q_draw(q, p)))(
    Quad(head=(7.8, 6.2), head_y=13.0, ears="round", muzzle="dog", body=(6.6, 5.6), tail="long", eye_dx=4.0,
         eye_tall=3)), "quad")
MODELS["large_quad"] = ((lambda q: (lambda p: q_draw(q, p)))(
    Quad(head=(6.4, 7.0), head_y=12.0, ears="horse", muzzle="long", body=(8.4, 6.4), body_y=22.6, hips=4.0,
         tail="horn", eye_dx=3.6, eye_tall=2)), "quad")
MODELS["bird"] = ((lambda m: (lambda p: b_draw(m, p)))(Bird()), "bird")
MODELS["parrot"] = ((lambda m: (lambda p: b_draw(m, p)))(Bird(body=(6.6, 8.4), beak="hook", crest=True)), "bird")
MODELS["fowl"] = ((lambda m: (lambda p: b_draw(m, p)))(Bird(body=(7.6, 8.0), beak="comb")), "bird")
MODELS["duck"] = ((lambda m: (lambda p: b_draw(m, p)))(Bird(body=(7.4, 7.6), beak="flat")), "bird")
MODELS["fish"] = ((lambda m: (lambda p: f_draw(m, p)))(Fish()), "fish")
MODELS["turtle"] = (turtle_draw, "low")
MODELS["lizard"] = (lizard_draw, "low")
MODELS["frog"] = (frog_draw, "low")
MODELS["insect"] = (insect_draw, "low")

# Colori di partenza (anteprime, e se la foto non ne dà): pelo, pancia, accento, macchie, occhi.
BASE = {
    "dog": (0xD9A066, 0xFFF3E0, 0xA86B3C, 0x6B4A35, 0x2A1E24),
    "cat": (0xF0B070, 0xFFF4E4, 0xF6A8B4, 0xC9783E, 0x2A1E24),
    "rabbit": (0xEDE3DA, 0xFFFFFF, 0xF6A8B4, 0xB49A8A, 0x2A1E24),
    "rodent": (0xE8B070, 0xFFF4E4, 0xF6A8B4, 0x9A6A44, 0x2A1E24),
    "small_quad": (0xB98A6A, 0xF4E6DA, 0xE09A8A, 0x6F5040, 0x2A1E24),
    "large_quad": (0xA0703F, 0xF1DCC2, 0xE3A08C, 0x5A3A26, 0x2A1E24),
    "bird": (0x8FD06A, 0xFFF5C2, 0xF2A33A, 0x4F9AD8, 0x2A1E24),
    "parrot": (0x4FBF6A, 0xFFE07A, 0xF7C14A, 0xE85A4F, 0x2A1E24),
    "fowl": (0xF7EFE2, 0xFFFFFF, 0xF2B03A, 0xE85A4F, 0x2A1E24),
    "duck": (0xFFF3C4, 0xFFFFFF, 0xF2A33A, 0xFFD36B, 0x2A1E24),
    "fish": (0xF59A3A, 0xFFE6C2, 0xFFC47A, 0xFFFFFF, 0x2A1E24),
    "turtle": (0x7FAE5A, 0xF0E0A0, 0xB7D98A, 0x5E8A3E, 0x2A1E24),
    "lizard": (0x8CCB5A, 0xF0F4B0, 0xF2A33A, 0x4F8A3A, 0x2A1E24),
    "frog": (0x6FCB5A, 0xF4F8C8, 0xF6A8B4, 0x3F8A3A, 0x2A1E24),
    "insect": (0xE8453C, 0x3A2E3A, 0xFFD36B, 0x2A1E24, 0x2A1E24),
}


def base_of(name: str) -> tuple:
    return BASE.get(name, BASE["dog"] if name.startswith("dog") else BASE["small_quad"])


def darker(c: int, k: float = 0.82) -> int:
    return (int((c >> 16) * k) << 16) | (int(((c >> 8) & 255) * k) << 8) | int((c & 255) * k)


def outline_for(fur: int) -> int:
    r, g, b = fur >> 16, (fur >> 8) & 255, fur & 255
    return (int(r * 0.32 + 0x30 * 0.3) << 16) | (int(g * 0.28 + 0x22 * 0.3) << 8) | int(b * 0.3 + 0x2A * 0.3)


def palette_of(name: str) -> list[tuple[str, int]]:
    fur, belly, accent, patch, eye = base_of(name)
    cols = [outline_for(fur), fur, darker(fur), belly, darker(belly, 0.88), accent, darker(accent),
            fur, fur, 0x3A2A30, 0xF59AB0, eye, 0xFFFFFF, 0xFF6FA0, 0xA9D8FF]
    if name == "insect":
        cols[8] = patch
    return list(zip(SYMBOLS[1:], cols))


# ------------------------------------------------------------------ frame e clip (come Achille)

Z_PATH = [(Z_S, 22, 12), (Z_S, 24, 8), (Z_L, 25, 3), (Z_L, 26, 0)]
Z_PATH_FAST = [(Z_S, 22, 12), (Z_S, 22, 10), (Z_S, 24, 8), (Z_S, 24, 6), (Z_L, 25, 3), (Z_L, 25, 2), (Z_L, 26, 0)]
BUBBLES = [[".z.", "z.z", ".z."], ["z"]]


def _zs(i: int, path: list, period: int, gap: int) -> list:
    return [path[a] for a in (i % period, (i + gap) % period) if a < len(path)]


def bowl(g: Grid, cx: float, y: float, full: int) -> Grid:
    g = g.copy()
    if full:
        top = E(cx, y - 0.2, 4.0, 1.0 + full * 0.3)
        g.paint(ring(top), O)
        g.paint(top, A)
    m = POLY([(cx - 5.2, y), (cx + 5.2, y), (cx + 3.8, y + 3.4), (cx - 3.8, y + 3.4)])
    part(g, m, FX)
    return g


def frames_of(draw) -> dict[str, Grid]:
    f: dict[str, Grid] = {}
    f["sit"] = draw(Pose())
    f["sit_b"] = draw(Pose(breathe=True))
    f["blink"] = draw(Pose(eyes="closed"))
    f["blink_b"] = draw(Pose(eyes="closed", breathe=True))
    f["lick"] = draw(Pose(breathe=True, mouth="tongue"))
    f["perk"] = draw(Pose(tilt=1, eyes="look"))
    f["perk_b"] = draw(Pose(tilt=1, eyes="look", breathe=True))
    for i in range(5):
        f[f"sleep_{i}"] = with_fx(draw(Pose(lie=True, eyes="closed", breathe=i % 2 == 1)), _zs(i, Z_PATH, 5, 3))
    for i in range(10):
        st = i // 2
        zs = [Z_PATH_FAST[a] for a in (st, (st + 5) % 10) if a < len(Z_PATH_FAST)]
        f[f"sleepf_{i}"] = with_fx(draw(Pose(lie=True, eyes="closed", breathe=i >= 5)), zs)
    f["tired_0"] = with_fx(draw(Pose(lie=True, eyes="half")), [(DROP, 25, 13)])
    f["tired_1"] = draw(Pose(lie=True, eyes="closed", mouth="yawn", breathe=True))
    f["bow"] = with_fx(draw(Pose(bow=True, eyes="happy", mouth="tongue")), [(SPARK, 26, 8)])
    f["yawn"] = draw(Pose(eyes="closed", mouth="yawn"))
    for i, dy in enumerate(HOP):
        g = draw(Pose(eyes="happy", mouth="open", dy=dy, breathe=(i == 6)))
        if 2 <= i <= 4:
            g = with_fx(g, [(SPARK, 1, 9 + dy), (SPARK_L, 26, 10 + dy)])
        f[f"happy_{i}"] = g
    hearts = [[(HEART, 25, 8)], [(HEART, 25, 6)], [(HEART_5, 25, 4), (HEART, 3, 9)], [(HEART_5, 25, 2), (HEART, 3, 7)],
              [(HEART, 26, 0), (HEART_5, 2, 5)], [(HEART_5, 2, 3)], [(HEART, 3, 1), (HEART, 25, 9)], [(HEART, 25, 8)]]
    for i in range(8):
        e = "heart" if 2 <= i <= 5 else "happy"
        g = draw(Pose(eyes=e, mouth="tongue", tilt=(1 if i < 4 else -1), breathe=i % 4 == 3))
        f[f"love_{i}"] = with_fx(g, hearts[i])
    for i, sw in enumerate(SWAY):
        g = draw(Pose(eyes="happy", mouth="open", sway=sw, paw="both" if i % 4 in (1, 2) else "",
                      dy=(-1 if i % 4 == 0 else 0)))
        note = (NOTE, 26, 9 - (i % 4)) if i < 4 else (NOTE, 3, 9 - (i % 4))
        f[f"dance_{i}"] = with_fx(g, [note])
    for i, pw in enumerate(WAVE):
        f[f"wave_{i}"] = draw(Pose(eyes="happy", mouth="open", paw=pw))
    for i in range(8):
        down = i % 2 == 0
        g = draw(Pose(eyes="closed" if down else "happy", mouth="chew", head_dy=3 if down else 1))
        f[f"eat_{i}"] = bowl(g, 15.5, 27.0, 3 - i // 3)
    for i in range(8):
        g = draw(Pose(run=i % 4, mouth="tongue" if i % 4 < 2 else "open"))
        if i % 4 in (0, 1):
            g = with_fx(g, [(DUST, 3 + 22 * (i % 2), 28)])
        f[f"run_{i}"] = g
    return f


CLIPS = {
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
_IDLE_F = (["sit"] * 5 + ["sit_b"] * 5) * 2
_IDLE_F[7] = "blink_b"
_IDLE_F[12] = _IDLE_F[13] = "lick"
_IDLE_F[16] = _IDLE_F[17] = "perk_b"
_BLINK_F = (["sit"] * 5 + ["sit_b"] * 5) * 2
for _i in (4, 12, 14):
    _BLINK_F[_i] = "blink" if _BLINK_F[_i] == "sit" else "blink_b"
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
CROPS = {k: (4, 2, 24, 22) for k in CLIPS}
CROPS.update({"sleep": (4, 10, 24, 22), "tired": (4, 10, 24, 22), "stretch": (4, 6, 24, 22)})


def swift_name(model: str) -> str:
    head, *rest = model.split("_")
    return "model" + head.capitalize() + "".join(r.capitalize() for r in rest)


def check(model: str, frames: dict[str, Grid]) -> None:
    for k, steps in CLIPS.items():
        assert 10 % len(steps) == 0 and all(s in frames for s in steps), f"{model}/{k}"
    for k, steps in CLIPS_FAST.items():
        assert len(steps) == (8 if k in LIVELY else 20) and all(s in frames for s in steps), f"{model}/{k} veloce"
    for n, g in frames.items():
        assert any(g.px), f"{model}/{n} vuoto"
        assert max(g.px) <= 15, f"{model}/{n}: colore fuori palette"


def rle(seq: list[str]) -> str:
    out, i = [], 0
    while i < len(seq):
        j = i
        while j < len(seq) and seq[j] == seq[i]:
            j += 1
        out.append(seq[i] + (str(j - i) if j - i > 1 else ""))
        i = j
    return "".join(out)


def packed(frames: dict[str, Grid], used: list[str]) -> list[tuple[str, str, str]]:
    """Each frame as runs ("f12" = 12 pixels of f), "~" where it equals an
    earlier frame (the one that makes it shortest): `PixelArtSheet(packed:)`."""
    text = {n: [SYMBOLS[v] for v in frames[n].px] for n in used}
    out: list[tuple[str, str, str]] = []
    for n in used:
        best = ("", rle(text[n]))
        for ref, _, _ in out:
            d = rle(["~" if c == r else c for c, r in zip(text[n], text[ref])])
            if len(d) < len(best[1]):
                best = (ref, d)
        out.append((n, best[0], best[1]))
    return out


def export_swift(path: str) -> None:
    lines = ["// GENERATED by Tools/art/photo_models.py. Do not edit by hand.", "// swiftlint:disable all", "",
             "extension BuiltInArt {"]
    for model, (draw, _) in MODELS.items():
        frames = frames_of(draw)
        check(model, frames)
        used = [n for n in frames if any(n in s for s in list(CLIPS.values()) + list(CLIPS_FAST.values()))]
        pal = ", ".join(["0x00000000"] + [f"0x{c:06X}FF" for _, c in palette_of(model)])
        lines += [f"    static let {swift_name(model)} = PixelArtSheet(", f'        symbols: "{SYMBOLS}",',
                  f"        palette: [{pal}],", "        frameSize: PixelSize(width: 32, height: 32),",
                  "        packed: ["]
        for n, ref, data in packed(frames, used):
            lines.append(f'            ("{n}", "{ref}", "{data}"),')
        lines += ["        ],", "        clips: ["]
        for k in KINDS:
            x, y, w, h = CROPS[k]
            st = ", ".join(f'"{s}"' for s in CLIPS[k])
            lines.append(f'            "{k}": .init(steps: [{st}], face: PixelRect(x: {x}, y: {y}, width: {w}, '
                         f'height: {h}), badge: "{BADGE[k]}"),')
        lines += ["        ],", "        fastClips: ["]
        for k in KINDS:
            if k not in CLIPS_FAST:
                continue
            x, y, w, h = CROPS[k]
            st = ", ".join(f'"{s}"' for s in CLIPS_FAST[k])
            lines.append(f'            "{k}": .init(steps: [{st}],')
            lines.append(f"                         face: PixelRect(x: {x}, y: {y}, width: {w}, height: {h}), "
                         f'badge: "{BADGE[k]}"),')
        lines += ["        ]", "    )", ""]
    lines.append("    /// Every model by id (`PhotoModel.id`): built only when asked for.")
    lines.append("    static func photoModel(_ id: String) -> PixelArtSheet? {")
    lines.append("        switch id {")
    for model in MODELS:
        lines.append(f'        case "{model}": {swift_name(model)}')
    lines += ["        default: nil", "        }", "    }", "", "    static let photoModelIDs = ["]
    lines += [f'        "{m}",' for m in MODELS]
    lines += ["    ]", "}"]
    with open(path, "w") as fh:
        fh.write("\n".join(lines) + "\n")


def export_previews(out: str) -> None:
    """Per modello: un GIF con le 11 animazioni (4 passi al secondo) e un PNG con le pose."""
    from PIL import Image, ImageDraw
    os.makedirs(out, exist_ok=True)
    cell = 112
    for model, (draw, _) in MODELS.items():
        frames = frames_of(draw)
        pal = dict(enumerate([c for _, c in palette_of(model)], start=1))
        cache: dict[str, Image.Image] = {}

        def img(n: str) -> Image.Image:
            if n not in cache:
                im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
                for y in range(32):
                    for x in range(32):
                        v = frames[n].get(x, y)
                        if v:
                            c = pal[v]
                            im.putpixel((x, y), (c >> 16, c >> 8 & 255, c & 255, 255))
                cache[n] = im.resize((cell - 12, cell - 12), Image.NEAREST)
            return cache[n]

        shots = []
        for t in range(40):
            c = Image.new("RGB", (4 * cell, 3 * (cell + 14)), (24, 20, 30))
            d = ImageDraw.Draw(c)
            for k, kind in enumerate(KINDS):
                steps = CLIPS_FAST.get(kind)
                n = steps[t % len(steps)] if steps else CLIPS[kind][(t // 4) % len(CLIPS[kind])]
                ox, oy = (k % 4) * cell, (k // 4) * (cell + 14)
                c.paste(img(n), (ox + 6, oy + 2), img(n))
                d.text((ox + 8, oy + cell - 4), kind, fill=(240, 215, 230))
            shots.append(c.convert("P", palette=Image.ADAPTIVE, colors=96))
        shots[0].save(os.path.join(out, f"{model}.gif"), save_all=True, append_images=shots[1:], duration=250,
                      loop=0)
        names = ["sit", "blink", "perk", "sleep_0", "tired_0", "bow", "happy_3", "love_3", "dance_1", "wave_2",
                 "eat_0", "run_1"]
        sheet = Image.new("RGB", (6 * cell, 2 * cell), (40, 34, 50))
        for i, n in enumerate(names):
            sheet.paste(img(n), ((i % 6) * cell + 6, (i // 6) * cell + 6), img(n))
        sheet.save(os.path.join(out, f"{model}.png"))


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
