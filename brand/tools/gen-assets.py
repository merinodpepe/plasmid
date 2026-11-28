#!/usr/bin/env python3
"""Genera los PNG mínimos de la marca (solo biblioteca estándar: zlib + struct).

  python3 brand/tools/gen-assets.py [DIR_RAIZ_BRAND]

Salida: plymouth/plasmid/{dotA-1..5,dotB-1..5,bar}.png y grub/plasmid/background.png.
Paleta oscura: fondo #0b0d14 -> #14121f, cian #7dcfff, violeta #bb9af7, azul #7aa2f7.
"""
import math
import os
import struct
import sys
import zlib


def png(path, w, h, rows, alpha):
    ct = 6 if alpha else 2
    raw = b"".join(b"\x00" + bytes(r) for r in rows)

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    data = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, ct, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def dot(path, size, rgb):
    r = size / 2.0
    rows = []
    for y in range(size):
        row = []
        for x in range(size):
            d = math.hypot(x + 0.5 - r, y + 0.5 - r)
            a = max(0.0, min(1.0, (r - d) / 1.2 + 0.5))
            row += [rgb[0], rgb[1], rgb[2], int(255 * a)]
        rows.append(row)
    png(path, size, size, rows, True)


def background(path, w=1280, h=720):
    top, bot = (11, 13, 20), (20, 18, 31)
    buf = [bytearray(w * 3) for _ in range(h)]
    for y in range(h):
        t = y / (h - 1)
        px = bytes(int(top[i] + (bot[i] - top[i]) * t) for i in range(3))
        buf[y][:] = px * w
    cx, amp = int(w * 0.80), int(w * 0.07)
    for y in range(0, h, 3):
        for k, col in ((0, (125, 207, 255)), (math.pi, (187, 154, 247))):
            ph = y / 38.0 + k
            x = cx + int(amp * math.sin(ph))
            depth = 0.5 + 0.5 * math.cos(ph)
            rad = 2 + int(3 * depth)
            fade = 0.10 + 0.14 * depth
            for yy in range(max(0, y - rad), min(h, y + rad + 1)):
                for xx in range(max(0, x - rad), min(w, x + rad + 1)):
                    if (xx - x) ** 2 + (yy - y) ** 2 <= rad * rad:
                        p = xx * 3
                        for c in range(3):
                            buf[yy][p + c] = int(buf[yy][p + c] * (1 - fade) + col[c] * fade)
    png(path, w, h, buf, False)


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
    ply = os.path.join(root, "plymouth", "plasmid")
    for i, size in enumerate((8, 12, 16, 20, 24), 1):
        dot(os.path.join(ply, "dotA-%d.png" % i), size, (125, 207, 255))
        dot(os.path.join(ply, "dotB-%d.png" % i), size, (187, 154, 247))
    png(os.path.join(ply, "bar.png"), 2, 2, [[122, 162, 247, 255] * 2] * 2, True)
    background(os.path.join(root, "grub", "plasmid", "background.png"))


if __name__ == "__main__":
    main()
