#!/usr/bin/env python3
"""Generates the generic "pulse" mask fonts used by TimerMaskAnimator.

How the trick works
-------------------
A Live Activity cannot run code, but `Text(timerInterval:)` is re-rendered by
the system every second. We render that timer with one of these fonts and use
the text as a *mask* over a pet frame:

* every digit has the same advance (1 em) and every other character
  (separators, spaces) is empty with zero advance;
* the view only shows the LAST digit (the units of the seconds);
* in font IsolinaPulseP, digit d is a full 1x1 em square when d % P == 0 and
  empty otherwise.

So a timer shifted by `s` seconds is opaque for exactly one second every P
seconds. Stacking N frames, each masked by its own shifted timer, plays an N
step animation at 1 fps with no code running. P must divide 10 (2, 5, 10) so
that cycles never glitch when the minutes change. The fonts know nothing
about pets: they work with any sprite.

IsolinaPulseNotP is the inverse: digit d is a full square when d % P != 0.
A frame masked by IsolinaPulseP started at t and, inside that, by
IsolinaPulseNotP started at t + 1/4 s is visible for a quarter of a second
every P seconds: 4 x P frames play at 4 fps.

Usage: python3 make_pulse_fonts.py --out Shared/Fonts
"""
from __future__ import annotations

import argparse
import os

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

PERIODS = (2, 5, 10)
UPM = 1000
ASC = 800
DESC = -200

# Every digit system a timer might be localised into.
DIGIT_BLOCKS = [0x30, 0x660, 0x6F0, 0x7C0, 0x966, 0x9E6, 0xA66, 0xAE6, 0xB66, 0xBE6,
                0xC66, 0xCE6, 0xD66, 0xE50, 0xED0, 0xF20, 0x1040, 0x17E0, 0x1810, 0xFF10]
# Separators / spaces / marks that may appear in a timer string: empty, zero width.
BLANKS = [0x20, 0xA0, 0x2007, 0x2008, 0x2009, 0x200A, 0x202F, 0x205F, 0x3000,
          0x200B, 0x200C, 0x200D, 0x200E, 0x200F, 0x2060, 0x2066, 0x2067, 0x2068, 0x2069,
          0xFEFF, 0x061C, 0x3A, 0x2236, 0xFF1A, 0x2E, 0x2C, 0x66B, 0x66C, 0x2D, 0x2212,
          0x2B, 0x2F, 0x27, 0x2BC, 0x2019]


def square() -> object:
    pen = TTGlyphPen(None)
    pen.moveTo((0, DESC))
    pen.lineTo((0, ASC))
    pen.lineTo((UPM, ASC))
    pen.lineTo((UPM, DESC))
    pen.closePath()
    return pen.glyph()


def empty() -> object:
    return TTGlyphPen(None).glyph()


def build(period: int, out_dir: str, inverted: bool = False) -> str:
    family = f"IsolinaPulse{'Not' if inverted else ''}{period}"
    order = [".notdef", "blank"] + [f"d{i}" for i in range(10)]
    fb = FontBuilder(UPM, isTTF=True)
    fb.setupGlyphOrder(order)
    cmap = {cp: "blank" for cp in BLANKS}
    for base in DIGIT_BLOCKS:
        for i in range(10):
            cmap[base + i] = f"d{i}"
    fb.setupCharacterMap(cmap)
    glyphs = {".notdef": empty(), "blank": empty()}
    metrics = {".notdef": (0, 0), "blank": (0, 0)}
    for i in range(10):
        on = (i % period == 0) != inverted
        glyphs[f"d{i}"] = square() if on else empty()
        metrics[f"d{i}"] = (UPM, 0)
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=ASC, descent=DESC, lineGap=0)
    fb.setupNameTable({
        "familyName": family,
        "styleName": "Regular",
        "uniqueFontIdentifier": f"Isolina:{family}-Regular:1.0",
        "fullName": f"{family} Regular",
        "psName": f"{family}-Regular",
        "version": "Version 1.000",
    })
    fb.setupOS2(version=4, sTypoAscender=ASC, sTypoDescender=DESC, sTypoLineGap=0,
                usWinAscent=ASC, usWinDescent=-DESC, fsSelection=0x0040 | 0x0080,
                achVendID="ISLN", sxHeight=500, sCapHeight=700)
    fb.setupPost(isFixedPitch=1)
    fb.setupHead(unitsPerEm=UPM)
    path = os.path.join(out_dir, f"{family}.ttf")
    fb.save(path)
    return path


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    for inverted in (False, True):
        for p in PERIODS:
            print("wrote", build(p, args.out, inverted))


if __name__ == "__main__":
    main()
