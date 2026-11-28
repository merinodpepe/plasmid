#!/usr/bin/env python3
"""Convierte una imagen (captura de un ASCII en blanco y negro) a dragon.txt con rampa de densidad + dithering Bayer.
Uso: img2ascii.py entrada.jpg salida.txt [cols=240] [filas=108] [izq=84 arr=30]   (recorta cabecera y números de línea)"""
import sys
from PIL import Image, ImageFilter
RAMP = " .'`^\",:;Il!i><~+_-?][}{1)(|\\/tfjrxnuvczXYUJCLQ0OZmwqpdbkhao*#S%MW&8%B@$"
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

def main():
    src, dst = sys.argv[1], sys.argv[2]
    cols = int(sys.argv[3]) if len(sys.argv) > 3 else 240
    rows = int(sys.argv[4]) if len(sys.argv) > 4 else 108
    left = int(sys.argv[5]) if len(sys.argv) > 5 else 84
    top = int(sys.argv[6]) if len(sys.argv) > 6 else 30
    im = Image.open(src).convert("L")
    im = im.crop((left, top, im.width, im.height)).filter(ImageFilter.GaussianBlur(0.8))
    im = im.resize((cols, rows), Image.BOX)
    px = im.load()
    out = []
    for y in range(rows):
        row = ""
        for x in range(cols):
            v = px[x, y] / 255
            v = max(0.0, min(1.0, (v - 0.04) / 0.50)) ** 0.8       # ganancia: la tinta de un carácter ≈ 50 % del área, se trata como blanco
            if v < 0.045:
                row += " "; continue
            v = max(0.05, min(1.0, v + (BAYER[y & 3][x & 3] / 16 - 0.5) * 0.10))
            row += RAMP[int(v * (len(RAMP) - 1))]
        out.append(row)
    open(dst, "w", encoding="utf-8").write("\n".join(out) + "\n")
    print(f"{dst}: {cols}x{rows}")

if __name__ == "__main__":
    main()
