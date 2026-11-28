#!/usr/bin/env python3
"""Reconstruye el ASCII REAL de una captura de arte ASCII (240x108): para cada celda elige, por comparación de
plantillas, el carácter de la rampa cuya forma se parece más a la captura.
Genera: dragon.txt (texto), dragon-charmap.png (R = índice en la rampa) y dragon-atlas.png (glifos 2x).
Uso: img2ascii_real.py captura.jpg directorio_salida [izq=82.4 arr=26.05]   (233x94 celdas de 11.42x16.04 px)"""
import sys, os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

RAMP = " .'`^\",:;Il!i><~+_-?][}{1)(|\\/tfjrxnuvczXYUJCLQ0OZmwqpdbkhao*#S%MW&8%B@$"
COLS, ROWS, CW, CH = 233, 94, 12, 17           # rejilla visible de la captura de referencia y celda de trabajo
PITCH_X, PITCH_Y = 11.42, 16.04                  # tamaño de celda medido en la captura (px)
FONT = "/usr/share/fonts/truetype/liberation/LiberationMono-Bold.ttf"
ATL_COLS = 10

def glyph(ch, scale=1):
    """Glifo negrita que ocupa toda la celda (como en la captura, donde los caracteres casi se tocan)."""
    f = ImageFont.truetype(FONT, 20 * scale)
    big = Image.new("L", (CW * scale, 24 * scale), 0)
    ImageDraw.Draw(big).text((0, 0), ch, fill=255, font=f)
    im = big.resize((CW * scale, CH * scale), Image.LANCZOS)
    return im.filter(ImageFilter.MaxFilter(3)) if scale > 1 else im

def main():
    src, outdir = sys.argv[1], sys.argv[2]
    left = float(sys.argv[3]) if len(sys.argv) > 3 else 82.4
    top = float(sys.argv[4]) if len(sys.argv) > 4 else 26.05
    os.makedirs(outdir, exist_ok=True)
    im = Image.open(src).convert("L")
    im = im.resize((COLS * CW, ROWS * CH), Image.LANCZOS, box=(left, top, left + COLS * PITCH_X, top + ROWS * PITCH_Y))
    A = np.asarray(im, dtype=np.float32) / 255.0
    T = np.stack([np.asarray(glyph(c), dtype=np.float32).ravel() / 255.0 for c in RAMP])      # (L, CW*CH)
    t2 = (T ** 2).sum(1)

    def cells(dx, dy, sel=None):
        B = np.roll(np.roll(A, -dy, 0), -dx, 1)
        C = B.reshape(ROWS, CH, COLS, CW).transpose(0, 2, 1, 3).reshape(ROWS * COLS, CH * CW)
        return C if sel is None else C[sel]

    # 1) celdas alineadas con la rejilla medida (la comparación de plantillas pura no converge: fuente distinta)
    C = (A.reshape(ROWS, CH, COLS, CW).transpose(0, 2, 1, 3).reshape(ROWS * COLS, CH * CW))
    ink_t = T.mean(1)                                   # tinta media de cada glifo de la rampa
    lum = C.mean(1)
    white = np.percentile(lum[lum > 0.05], 98)          # "blanco" de la captura
    target = ink_t.max() * np.minimum(lum / max(white, 1e-3), 1.0) ** 0.7
    # 2) por celda: glifos con tinta parecida, y entre ellos el de forma más cercana (da el aspecto de texto real)
    dist = (C ** 2).sum(1)[:, None] + t2[None, :] - 2 * C @ T.T
    ok = np.abs(ink_t[None, :] - target[:, None]) <= (0.025 + 0.12 * target[:, None])
    dist = np.where(ok, dist, np.inf)
    nearest = np.abs(ink_t[None, :] - target[:, None]).argmin(1)
    idx = np.where(np.isfinite(dist).any(1), dist.argmin(1), nearest)
    idx[target < 0.02] = 0
    idx = idx.reshape(ROWS, COLS)
    open(os.path.join(outdir, "dragon.txt"), "w", encoding="utf-8").write(
        "\n".join("".join(RAMP[i] for i in row) for row in idx) + "\n")
    Image.fromarray(idx.astype(np.uint8), "L").save(os.path.join(outdir, "dragon-charmap.png"))

    # 3) atlas 2x (10 columnas)
    rows = (len(RAMP) + ATL_COLS - 1) // ATL_COLS
    atlas = Image.new("L", (ATL_COLS * CW * 2, rows * CH * 2), 0)
    for i, c in enumerate(RAMP):
        atlas.paste(glyph(c, 2), ((i % ATL_COLS) * CW * 2, (i // ATL_COLS) * CH * 2))
    atlas.save(os.path.join(outdir, "dragon-atlas.png"))
    print("ok", COLS, "x", ROWS, "| rampa", len(RAMP), "| atlas", atlas.size)

if __name__ == "__main__":
    main()
