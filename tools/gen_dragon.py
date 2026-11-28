#!/usr/bin/env python3
"""Genera visual/share/dragon.txt (silueta rellena) rasterizando formas simples. Uso: gen_dragon.py [salida]"""
import math, sys
from PIL import Image, ImageDraw
COLS, ROWS, SS = 80, 30, 8           # celdas; supermuestreo
W, H = COLS * SS, ROWS * 2 * SS      # celda = 1 x 2 unidades
RAMP = " .:-=+*#%@"
img = Image.new("L", (W, H), 0)
d = ImageDraw.Draw(img)
def P(*pts): return [(x * SS, y * SS) for x, y in pts]
def bez(p0, p1, p2, n=40):
    return [((1-t)**2*p0[0]+2*(1-t)*t*p1[0]+t*t*p2[0], (1-t)**2*p0[1]+2*(1-t)*t*p1[1]+t*t*p2[1]) for t in [i/n for i in range(n+1)]]
def stroke(pts, w0, w1, v=255):
    n = len(pts)
    for i, (x, y) in enumerate(pts):
        r = (w0 + (w1 - w0) * i / max(1, n - 1)) * SS / 2
        d.ellipse((x*SS-r, y*SS-r, x*SS+r, y*SS+r), fill=v)
# cola -> cuerpo -> cuello -> cabeza (perfil mirando a la derecha)
stroke(bez((4, 52), (22, 58), (30, 42)), 1.5, 9)
stroke(bez((30, 42), (40, 30), (52, 40)), 9, 13)      # lomo/torso
stroke(bez((52, 38), (62, 40), (58, 26)), 12, 6)      # pecho a cuello
stroke(bez((58, 26), (56, 18), (66, 17)), 6, 6)       # cuello
d.ellipse(P((62, 12), (74, 22)), fill=255)             # cráneo
d.polygon(P((70, 14), (79, 18), (78, 22), (68, 22)), fill=255)   # hocico
d.polygon(P((63, 13), (54, 4), (58, 2), (66, 11)), fill=255)     # cuerno
d.polygon(P((66, 11), (60, 1), (64, 0), (69, 10)), fill=255)
# ala
wing = P((38, 34), (30, 18), (22, 6), (34, 12), (38, 2), (46, 12), (54, 6), (52, 22), (48, 34))
d.polygon(wing, fill=235)
for a, b in [((38, 34), (22, 6)), ((40, 34), (38, 2)), ((44, 34), (54, 6))]:
    d.line(P(a, b), fill=40, width=SS)                 # varillas (huecos oscuros)
# patas
stroke([(44, 44), (42, 52), (38, 58)], 4, 2)
stroke([(52, 44), (54, 52), (58, 58)], 4, 2)
# espinas del lomo
for x in range(34, 54, 4):
    d.polygon(P((x, 31 - (x-34)*0.1), (x+1.5, 26 - (x-34)*0.1), (x+3, 31)), fill=255)
small = img.resize((COLS, ROWS * 2), Image.BOX).resize((COLS, ROWS), Image.BOX)
px = small.load()
rows = []
for y in range(ROWS):
    row = ""
    for x in range(COLS):
        v = px[x, y] / 255
        row += RAMP[min(9, int(v * 10 ** 0.9 + 0.2))] if v > 0.06 else " "
    rows.append(row)
# ojo y fosa nasal
def put(x, y, c):
    r = list(rows[y]); r[x] = c; rows[y] = "".join(r)
put(70, 7, "O"); put(77, 9, "~")
open(sys.argv[1] if len(sys.argv) > 1 else "visual/share/dragon.txt", "w").write("\n".join(l.rstrip() for l in rows) + "\n")
