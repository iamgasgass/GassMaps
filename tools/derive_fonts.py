#!/usr/bin/env python3
"""Crea i font statici delle scritte di Dust Valley e Pixel Land dai font variabili in tools/fonts (OFL).

Uso:  pip install fonttools
      python3 tools/derive_fonts.py

- GassMaps/Fonts/PixelifySans-Regular.ttf: Pixelify Sans (OFL) al peso 400, come le scritte della foto di Pixel Land.
- GassMaps/Fonts/GassMapsDust.ttf: Big Shoulders (OFL) al peso 650 e dimensione ottica 72, con ogni lettera
  leggermente ruotata e spostata in verticale (sempre la stessa per lettera) come le scritte "ritagliate a mano"
  della foto di Dust Valley. Modificato, quindi con un nome nuovo; nessun nome riservato nella licenza.
"""
import math
import os
import zlib

from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "tools", "fonts")
DST = os.path.join(ROOT, "GassMaps", "Fonts")

ROT_DEG = 2.6      # rotazione massima di una lettera
SHIFT_EM = 0.028   # spostamento verticale massimo (frazione dell'em)


def rename(font, family, style, ps, note):
    for rec in list(font["name"].names):
        nid = rec.nameID
        if nid in (1, 16):
            rec.string = family
        elif nid in (2, 17):
            rec.string = style
        elif nid == 3:
            rec.string = f"{ps};{note}"
        elif nid == 4:
            rec.string = f"{family} {style}" if style != "Regular" else family
        elif nid == 6:
            rec.string = ps
    # le famiglie tipografiche e i nomi delle istanze variabili non servono più
    font["name"].names = [r for r in font["name"].names if r.nameID < 256 and r.nameID not in (16, 17, 25)]


def static(path, axes):
    vf = TTFont(path)
    return instancer.instantiateVariableFont(vf, axes, updateFontNames=False)


def jitter(font):
    """Ruota e sposta ogni contorno semplice di una quantità fissa, ricavata dal nome del glifo."""
    glyf, hmtx = font["glyf"], font["hmtx"]
    upm = font["head"].unitsPerEm
    cap = getattr(font["OS/2"], "sCapHeight", 0) or int(upm * 0.7)
    for name in font.getGlyphOrder():
        g = glyf[name]
        if g.isComposite() or g.numberOfContours <= 0:
            continue
        h = zlib.crc32(name.encode())
        r1 = ((h & 0xFFFF) / 0xFFFF) * 2 - 1
        r2 = (((h >> 16) & 0xFFFF) / 0xFFFF) * 2 - 1
        a = math.radians(ROT_DEG * r1)
        dy = SHIFT_EM * upm * r2
        cx, cy = hmtx[name][0] / 2.0, cap / 2.0
        ca, sa = math.cos(a), math.sin(a)
        coords = g.coordinates
        for i, (x, y) in enumerate(coords):
            x0, y0 = x - cx, y - cy
            coords[i] = (round(cx + x0 * ca - y0 * sa), round(cy + x0 * sa + y0 * ca + dy))
        g.recalcBounds(glyf)
    for name in font.getGlyphOrder():
        g = glyf[name]
        if g.isComposite():
            g.recalcBounds(glyf)
        if g.numberOfContours != 0:
            adv, _ = hmtx[name]
            hmtx[name] = (adv, getattr(g, "xMin", 0))


def main():
    f = static(os.path.join(SRC, "PixelifySans-VF.ttf"), {"wght": 400})
    rename(f, "Pixelify Sans", "Regular", "PixelifySans-Regular", "static instance wght 400")
    out = os.path.join(DST, "PixelifySans-Regular.ttf"); f.save(out); print("scritto", out)

    f = static(os.path.join(SRC, "BigShoulders-VF.ttf"), {"wght": 650, "opsz": 72})
    jitter(f)
    rename(f, "GassMaps Dust", "Regular", "GassMapsDust-Regular", "derived from Big Shoulders (OFL)")
    out = os.path.join(DST, "GassMapsDust.ttf"); f.save(out); print("scritto", out)


if __name__ == "__main__":
    main()
