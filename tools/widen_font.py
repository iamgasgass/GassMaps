#!/usr/bin/env python3
"""Allarga orizzontalmente un font CFF (OTF) e gli dà un nome nuovo.

Uso:  pip install fonttools
      python3 tools/widen_font.py
Crea GassMaps/Fonts/GassMapsNoir.otf da tools/fonts/VelvendaMegablack.otf (Ray Larabie, CC0: modificabile liberamente),
largo 1.55 volte: le proporzioni misurate sulla foto di riferimento del tema Vice Noir.
Scala contorni, avanzamenti, crenatura (GPOS) e riquadri; altezze invariate.
"""
import os

from fontTools.pens.t2CharStringPen import T2CharStringPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "tools", "fonts", "VelvendaMegablack.otf")
DST = os.path.join(ROOT, "GassMaps", "Fonts", "GassMapsNoir.otf")
SCALE_X = 1.55
FAMILY, STYLE, PS = "GassMaps Noir", "Regular", "GassMapsNoir-Regular"


def scale_gpos(obj, seen):
    if id(obj) in seen or obj is None or isinstance(obj, (int, float, str, bytes)):
        return
    seen.add(id(obj))
    for attr in ("XAdvance", "XPlacement"):
        v = getattr(obj, attr, None)
        if isinstance(v, int):
            setattr(obj, attr, round(v * SCALE_X))
    if isinstance(obj, (list, tuple)):
        for o in obj:
            scale_gpos(o, seen)
        return
    for v in getattr(obj, "__dict__", {}).values():
        if isinstance(v, (list, tuple)) or hasattr(v, "__dict__"):
            scale_gpos(v, seen)


def main():
    font = TTFont(SRC)
    cff = font["CFF "].cff
    top = cff.topDictIndex[0]
    private = top.Private
    nominal = getattr(private, "nominalWidthX", 0)
    glyphs = font.getGlyphSet()
    hmtx = font["hmtx"].metrics
    new = {}
    for name in font.getGlyphOrder():
        width, lsb = hmtx[name]
        nw = round(width * SCALE_X)
        pen = T2CharStringPen(nw - nominal, None)
        glyphs[name].draw(TransformPen(pen, (SCALE_X, 0, 0, 1, 0, 0)))
        new[name] = (pen.getCharString(private=private, globalSubrs=cff.GlobalSubrs), nw, round(lsb * SCALE_X))
    for name, (cs, nw, lsb) in new.items():
        top.CharStrings[name] = cs
        hmtx[name] = (nw, lsb)
    # i vecchi sottoprogrammi non servono più (contorni riscritti per intero)
    if hasattr(private, "Subrs"):
        del private.Subrs
    cff.GlobalSubrs.items = []
    x0, y0, x1, y1 = top.FontBBox
    top.FontBBox = [round(x0 * SCALE_X), y0, round(x1 * SCALE_X), y1]
    font["hhea"].advanceWidthMax = round(font["hhea"].advanceWidthMax * SCALE_X)
    font["OS/2"].xAvgCharWidth = round(font["OS/2"].xAvgCharWidth * SCALE_X)
    if "GPOS" in font:
        scale_gpos(font["GPOS"].table, set())
    if "DSIG" in font:
        del font["DSIG"]   # la firma non vale più dopo la modifica
    # nome nuovo (font modificato)
    cff.fontNames = [PS]
    top.FullName, top.FamilyName = FAMILY, FAMILY
    for rec in font["name"].names:
        nid = rec.nameID
        if nid in (1, 16):
            rec.string = FAMILY
        elif nid in (2, 17):
            rec.string = STYLE
        elif nid == 3:
            rec.string = f"{PS};derived from Velvenda Megablack (CC0)"
        elif nid == 4:
            rec.string = f"{FAMILY} {STYLE}"
        elif nid == 6:
            rec.string = PS
    font.save(DST)
    print("scritto", DST)


if __name__ == "__main__":
    main()
