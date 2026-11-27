#!/usr/bin/env python3
"""Genera visual/share/dragon.txt: cabeza y cuello GIGANTES de dragón saliendo por la derecha, boca abierta
hacia la izquierda (de ahí sale el fuego, animado en el shader). Rejilla 256x72 celdas = pantalla 16:9.
Uso: gen_dragon.py [salida]   (necesita Pillow solo para regenerar el arte)"""
import math, sys
from PIL import Image, ImageDraw, ImageFilter
COLS, ROWS, SS = 256, 72, 4
W, H = COLS * SS, ROWS * 2 * SS      # unidades físicas: celda = 1 x 2
RAMP = " .:-=+*#%@"

def new(): return Image.new("L", (W, H), 0)
def P(*pts): return [(x * SS, y * SS) for x, y in pts]
def bez(p0, p1, p2, n=60):
    return [((1-t)**2*p0[0]+2*(1-t)*t*p1[0]+t*t*p2[0], (1-t)**2*p0[1]+2*(1-t)*t*p1[1]+t*t*p2[1]) for t in [i/n for i in range(n+1)]]
def stroke(d, pts, w0, w1, v=255):
    n = len(pts)
    for i, (x, y) in enumerate(pts):
        r = (w0 + (w1 - w0) * i / max(1, n - 1)) * SS / 2
        d.ellipse((x*SS-r, y*SS-r, x*SS+r, y*SS+r), fill=v)

body = new(); b = ImageDraw.Draw(body)
# cuello largo y grueso saliendo del borde derecho (arco en S)
stroke(b, bez((140, 84), (200, 122), (264, 92)), 40, 78)
stroke(b, bez((150, 70), (200, 58), (264, 40)), 30, 56)
# cráneo y hocico (mirando a la izquierda)
b.ellipse(P((108, 44), (168, 98)), fill=255)
b.polygon(P((120, 42), (70, 46), (40, 55), (36, 64), (60, 68), (118, 72)), fill=255)          # mandíbula superior
b.polygon(P((140, 84), (100, 92), (62, 100), (46, 112), (52, 118), (86, 112), (136, 108), (160, 98)), fill=255)  # inferior (abierta)
# cuernos largos hacia atrás
for base, ctrl, tip, w in [((150, 46), (185, 18), (236, 4), 14), ((136, 42), (160, 12), (206, 0), 11), ((158, 58), (205, 40), (252, 34), 10)]:
    stroke(b, bez(base, ctrl, tip), w, 1)
# abanico de cresta (como en la referencia): púas radiando desde la nuca, hacia arriba
for i in range(11):
    ang = -2.7 + i * 0.22
    L = 70 + 26 * math.sin(i / 10 * math.pi)
    cx, cy = 150, 56
    tip = (cx + L * math.cos(ang), cy + L * 0.9 * math.sin(ang))
    b.polygon(P((cx - 8 * math.sin(ang), cy + 8 * math.cos(ang)), tip, (cx + 8 * math.sin(ang), cy - 8 * math.cos(ang))), fill=255)
# espinas del cuello
for i in range(9):
    x = 165 + i * 11; y = 48 + i * 1.5 - (i * i) * 0.45
    b.polygon(P((x, y + 6), (x + 5, y - 16), (x + 11, y + 4)), fill=255)
# aletas de la mejilla
for k in range(5):
    ang = -0.6 + k * 0.3
    b.line(P((150, 70), (150 + 60 * math.cos(ang), 70 + 55 * math.sin(ang))), fill=200, width=2 * SS)

# interior de la boca: hueco oscuro con fondo tenue
mouth = new(); m = ImageDraw.Draw(mouth)
m.polygon(P((50, 70), (118, 73), (150, 86), (120, 92), (66, 90)), fill=255)
# dientes (blancos) arriba y abajo
teeth = new(); t = ImageDraw.Draw(teeth)
for i in range(9):
    x = 52 + i * 9
    t.polygon(P((x, 68 + i * 0.35), (x + 4, 82 - i * 0.2), (x + 8, 69 + i * 0.35)), fill=255)
for i in range(8):
    x = 58 + i * 9
    t.polygon(P((x, 91 - i * 0.1), (x + 4, 79 + i * 0.2), (x + 8, 90 - i * 0.1)), fill=255)

# sombreado: altura = silueta difuminada; luz desde arriba-izquierda
S = body.filter(ImageFilter.GaussianBlur(14 * SS / 2))
sp, bp = S.load(), body.load()
lit = new(); lp = lit.load()
for y in range(1, H - 1):
    for x in range(1, W - 1):
        if bp[x, y] < 128: continue
        gx = sp[x + 1, y] - sp[x - 1, y]; gy = sp[x, y + 1] - sp[x, y - 1]
        l = 0.5 + (-gx * 0.9 - gy * 0.9) * 0.04
        # escamas: bandas suaves que siguen el cuello
        l *= 0.9 + 0.1 * math.sin((x + y * 0.7) / SS * 0.9)
        lp[x, y] = max(30, min(255, int(l * 255)))
img = lit
# contorno brillante (rim) para que la silueta se lea
er = body.filter(ImageFilter.MinFilter(2 * int(1.8 * SS) + 1))
ep = er.load(); ip0 = img.load()
for y in range(H):
    for x in range(W):
        if bp[x, y] >= 128 and ep[x, y] < 128: ip0[x, y] = 255
# huecos: interior de la boca y ojo
d = ImageDraw.Draw(img)
d.bitmap((0, 0), mouth.point(lambda v: 255 if v else 0), fill=0)
mp = mouth.load(); ip = img.load()
for y in range(H):
    for x in range(W):
        if mp[x, y]: ip[x, y] = 55          # garganta tenue
tp = teeth.load()
for y in range(H):
    for x in range(W):
        if tp[x, y] and bp[x, y]: ip[x, y] = 255
# fosa nasal y ceja
d.ellipse(P((44, 54), (48, 58)), fill=0)
d.line(P((92, 52), (126, 62)), fill=0, width=3 * SS)   # ceja
d.line(P((60, 66), (118, 70)), fill=255, width=SS)      # labio

small = img.resize((COLS, ROWS * 2), Image.BOX).resize((COLS, ROWS), Image.BOX)
px = small.load()
rows = []
for y in range(ROWS):
    row = ""
    for x in range(COLS):
        v = px[x, y] / 255
        row += RAMP[min(9, int(v * 9.4 + 0.3))] if v > 0.07 else " "
    rows.append(row)
SHIFT = 36   # cabeza desplazada a la derecha para dejar sitio al fuego
rows = [(" " * SHIFT + r)[:COLS] for r in rows]
def put(x, y, c):
    x += SHIFT
    r = list(rows[y]); r[x] = c; rows[y] = "".join(r)
for dx in range(7):
    for dy in (29, 30, 31): put(108 + dx, dy, "O")                      # ojo
for y in range(36, 47): put(44, y, "~")                                  # emisor de fuego (frente de la boca)
open(sys.argv[1] if len(sys.argv) > 1 else "visual/share/dragon.txt", "w").write("\n".join(l.rstrip() for l in rows) + "\n")
