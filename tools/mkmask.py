#!/usr/bin/env python3
"""dragon.txt -> máscara PNG RGBA (1 píxel = 1 celda). R=densidad, G=ojos, B=fuego (filas de solo "\\" o "~"). Sin dependencias."""
import struct, sys, zlib

RAMP = " .:-=+*#%@"

def density(ch):
    if ch == " ":
        return 0
    if ch in RAMP:
        return int(RAMP.index(ch) / (len(RAMP) - 1) * 255)
    if ch in "O0o":
        return 200
    if ch == "~":
        return 90
    return 190  # trazos de línea (/ \ _ | ( ) ' ` , - etc.)

PAD_TOP, PAD_RIGHT = 0, 0   # la rejilla ya cubre toda la pantalla

def build(lines):
    lines = [""] * PAD_TOP + lines
    w = max(len(l) for l in lines) + PAD_RIGHT
    h = len(lines)
    rows = []
    for l in lines:
        fire_row = bool(l.strip()) and set(l.replace(" ", "")) == {"\\"}   # filas solo de "\": el abanico de fuego
        l = l.ljust(w)
        row = bytearray([0])  # filtro PNG: none
        for ch in l:
            row += bytes((density(ch), 255 if ch in "O0o" else 0, 255 if (ch == "~" or fire_row and ch == "\\") else 0, 255 if ch != " " else 0))
        rows.append(bytes(row))
    return w, h, b"".join(rows)

def png(w, h, raw):
    def chunk(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))

def main(src, dst):
    lines = open(src, encoding="utf-8").read().split("\n")
    if lines and lines[-1] == "":
        lines.pop()   # solo el salto final; las filas vacías cuentan (la rejilla cubre la pantalla)
    w, h, raw = build(lines)
    open(dst, "wb").write(png(w, h, raw))
    print(f"{dst}: {w}x{h}")

if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("uso: mkmask.py dragon.txt salida.png")
    main(sys.argv[1], sys.argv[2])
