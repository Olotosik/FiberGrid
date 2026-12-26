#!/usr/bin/env python3
"""Drzewa z probki: cztery atlasy (pora roku) o jednym ukladzie. pack_drzewa.py <katalog obrazkow> <data/art> [skala]"""
import cv2, glob, json, os, sys
import numpy as np
from PIL import Image
SRC, OUT = sys.argv[1:3]; K = float(sys.argv[3]) if len(sys.argv) > 3 else 1.0; PAD = 6
PORY = ["wiosna", "lato", "jesien", "zima"]
names = sorted(os.path.basename(f)[:-9] for f in glob.glob(SRC+"/*_lato.png"))
names = [n for n in names if all(os.path.exists(f"{SRC}/{n}_{p}.png") for p in PORY)]
it = []
for n in names:
    im = [cv2.imread(f"{SRC}/{n}_{p}.png", -1) for p in PORY]; units, px = json.load(open(f"{SRC}/{n}_lato.json"))
    for a in im: a[..., 3] = np.clip((a[..., 3].astype(np.float32)-10)*255/245, 0, 255).astype(np.uint8)
    ys, xs = np.nonzero(np.max([a[..., 3] for a in im], 0) > 6); y0, y1, x0, x1 = ys.min(), ys.max()+1, xs.min(), xs.max()+1
    h0, w0 = im[0].shape[:2]; w, h = round((x1-x0)*K), round((y1-y0)*K); out = []
    for a in im:
        a = a[y0:y1, x0:x1].astype(np.float32); al = a[..., 3:]/255
        pm = cv2.resize(np.dstack([a[..., :3]*al, al]), (w, h), interpolation=cv2.INTER_AREA)
        s = np.dstack([pm[..., :3]/np.maximum(pm[..., 3:], 1e-3), pm[..., 3:]*255]).clip(0, 255).astype(np.uint8)
        hole = (s[..., 3] < 8).astype(np.uint8)
        if hole.any() and not hole.all():
            idx = cv2.distanceTransformWithLabels(hole, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)[1]
            lut = np.zeros((idx.max()+1, 3), np.uint8); lut[idx[hole == 0]] = s[..., :3][hole == 0]; s[..., :3] = lut[idx]
        out.append(s)
    # Wysokosc samego drzewa (bez cienia) nad punktem podstawy.
    it.append((n, out, (x0-w0/2)/px, (y0-(h0/2+units*.25*px))/px, w/((x1-x0)/px)))
it.sort(key=lambda t: -t[1][0].shape[0]); W = 2048; x = y = PAD; hh = 0; J = {}; pos = []
for t in it:
    h, w = t[1][0].shape[:2]
    if x+w+PAD > W: x, y, hh = PAD, y+hh+PAD, 0
    pos.append((x, y)); J[t[0]] = [x, y, w, h, round(t[2], 3), round(t[3], 3), round(t[4], 4)]; x += w+PAD; hh = max(hh, h)
H = (y+hh+PAD+3)//4*4
for k, p in enumerate(PORY):
    A = np.zeros((H, W, 4), np.uint8)
    for t, (x, y) in zip(it, pos): h, w = t[1][k].shape[:2]; A[y:y+h, x:x+w] = t[1][k]
    Image.fromarray(cv2.cvtColor(A, cv2.COLOR_BGRA2RGBA)).save(f"{OUT}/drzewa_{p}.webp", quality=88, exact=True)
json.dump({"size": [W, H], "s": J}, open(f"{OUT}/drzewa.json", "w"), separators=(",", ":")); print(len(J), W, H, {k: (round(v[4], 1), round(v[5], 1)) for k, v in J.items()})
