#!/usr/bin/env python3
"""Genera i glifi SDF (formato PBF di MapLibre) di un font TTF, da includere nell'app.

Uso:  pip install freetype-py numpy scipy
      python3 tools/generate_glyphs.py
Scrive GassMaps/Glyphs/glyphs_<fontstack>_<start>-<end>.pbf per tutti i 256 intervalli Unicode
(anche quelli vuoti: MapLibre aspetta una risposta per ogni intervallo richiesto).
Gli stili li leggono dal bundle con  "glyphs": "asset://glyphs_{fontstack}_{range}.pbf".

Stessi parametri di fontnik/node-fontnik (usati dai glifi di OpenFreeMap e MapLibre):
24 px, bordo 3 px, raggio 8 px, soglia 0.25, top = yMax - ascender.
"""
import os
import sys

import freetype
import numpy as np
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "GassMaps", "Glyphs")
FONTS = [
    # (nome dello stack negli stili, file del font, larghezza dello spazio in em: None = quella del font)
    ("BarlowCondensed-SemiBold", os.path.join(ROOT, "GassMaps", "Fonts", "BarlowCondensed-SemiBold.ttf"), None),
    # Storm Isle: lo spazio di Luckiest Guy (0.21 em) è la metà di quello tra le parole nella foto di riferimento
    ("LuckiestGuy-Regular", os.path.join(ROOT, "GassMaps", "Fonts", "LuckiestGuy-Regular.ttf"), 0.42),
    ("GassMapsNoir-Regular", os.path.join(ROOT, "GassMaps", "Fonts", "GassMapsNoir.otf"), None),   # Vice Noir, Palm Coast
    ("GassMapsDust-Regular", os.path.join(ROOT, "GassMaps", "Fonts", "GassMapsDust.ttf"), None),   # Dust Valley
    ("PixelifySans-Regular", os.path.join(ROOT, "GassMaps", "Fonts", "PixelifySans-Regular.ttf"), None),   # Pixel Land
    ("NK57Monospace-ScBd", os.path.join(ROOT, "GassMaps", "Fonts", "NK57Monospace-ScBd.otf"), None),   # Bunker OS
]

SIZE = 24
BUFFER = 3
RADIUS = 8.0
CUTOFF = 0.25
SS = 16  # sovracampionamento per la distanza


# --- protobuf minimale (glyphs.proto di MapLibre) ---
def _varint(v):
    o = bytearray()
    while True:
        c = v & 0x7F
        v >>= 7
        if v:
            o.append(c | 0x80)
        else:
            o.append(c)
            return bytes(o)


def _key(f, t):
    return _varint((f << 3) | t)


def _bytes(f, b):
    return _key(f, 2) + _varint(len(b)) + b


def _uint(f, v):
    return _key(f, 0) + _varint(v)


def _sint(f, v):
    return _key(f, 0) + _varint((v << 1) ^ (v >> 31) if v >= 0 else ((-v) << 1) - 1)


def encode(name, rng, glyphs):
    body = _bytes(1, name.encode()) + _bytes(2, rng.encode())
    for g in glyphs:
        gb = _uint(1, g["id"])
        if g["bitmap"]:
            gb += _bytes(2, g["bitmap"])
        gb += _uint(3, g["width"]) + _uint(4, g["height"]) + _sint(5, g["left"]) + _sint(6, g["top"]) + _uint(7, g["advance"])
        body += _bytes(3, gb)
    return _bytes(1, body)


# --- glifi ---
class Font:
    def __init__(self, path, space=None):
        self.space = None if space is None else int(round(space * SIZE))
        self.lo = freetype.Face(path)
        self.lo.set_pixel_sizes(0, SIZE)
        self.hi = freetype.Face(path)
        self.hi.set_pixel_sizes(0, SIZE * SS)
        self.ascender = (self.lo.size.ascender + 63) // 64
        self.cmap = {c for c, _ in self.lo.get_chars()}

    def glyph(self, cp):
        flags = freetype.FT_LOAD_NO_HINTING | freetype.FT_LOAD_RENDER
        self.lo.load_char(cp, flags)
        s = self.lo.glyph
        advance = int(round(s.advance.x / 64.0))
        if cp in (0x20, 0xA0) and self.space is not None:
            advance = self.space
        w, h = s.bitmap.width, s.bitmap.rows
        left, ytop = s.bitmap_left, s.bitmap_top
        if w == 0 or h == 0:
            return {"id": cp, "bitmap": b"", "width": 0, "height": 0, "left": 0,
                    "top": -self.ascender, "advance": advance}
        self.hi.load_char(cp, flags)
        hs = self.hi.glyph
        hb = hs.bitmap
        mask = np.array(hb.buffer, dtype=np.uint8).reshape(hb.rows, hb.pitch)[:, :hb.width] >= 128
        pad = int((BUFFER + RADIUS + 2) * SS)
        m = np.pad(mask, pad)
        outside = ndimage.distance_transform_edt(~m)
        inside = ndimage.distance_transform_edt(m)
        dist = (outside - inside) / SS  # >0 fuori dal glifo, in pixel a 24 px
        W, H = w + 2 * BUFFER, h + 2 * BUFFER
        out = bytearray(W * H)
        for j in range(H):
            y = ytop + BUFFER - j - 0.5
            row = int(round(hs.bitmap_top - y * SS)) + pad
            for i in range(W):
                x = left - BUFFER + i + 0.5
                col = int(round(x * SS - hs.bitmap_left)) + pad
                if 0 <= row < dist.shape[0] and 0 <= col < dist.shape[1]:
                    d = dist[row, col]
                else:
                    d = RADIUS
                v = 255 - 255 * (d / RADIUS + CUTOFF)
                out[j * W + i] = max(0, min(255, int(round(v))))
        return {"id": cp, "bitmap": bytes(out), "width": w, "height": h, "left": left,
                "top": ytop - self.ascender, "advance": advance}


def main():
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[1:]   # facoltativo: genera solo questi stack
    for name, path, space in FONTS:
        if only and name not in only:
            continue
        font = Font(path, space)
        total = 0
        for start in range(0, 65536, 256):
            rng = f"{start}-{start + 255}"
            glyphs = [font.glyph(cp) for cp in range(start, start + 256) if cp in font.cmap]
            total += len(glyphs)
            with open(os.path.join(OUT, f"glyphs_{name}_{rng}.pbf"), "wb") as f:
                f.write(encode(name, rng, glyphs))
        print(name, total, "glifi in", OUT, file=sys.stderr)


if __name__ == "__main__":
    main()
