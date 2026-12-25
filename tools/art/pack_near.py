#!/usr/bin/env python3
"""Pakuje domy z dalszych okolic (Jaslo) po jednym pliku na kafel mapy: data/art/near/<x>_<y>.bin.

Uzycie: pack_near.py <domy.json> <katalog obrazkow> <kafle mapy> <data/art/near> [skala] [jakosc] [x_y ...]
Plik: dlugosc JSON (uint32), JSON {size: [w, h], s: {id: [x, y, w, h, ox, oy, px, wx, wy]}}, obraz WebP.
Obraz: gorne 2/3 to domy, dolna 1/3 to maska w polowie rozmiaru (R dach, G sciana, alfa 0 okno).
"""
import cv2, glob, gzip, io, json, os, struct, sys
import numpy as np
from PIL import Image
from multiprocessing import Pool
D, SRC, CH, OUT = json.load(open(sys.argv[1])), *sys.argv[2:5]
K = float(sys.argv[5]) if len(sys.argv) > 5 else .75
Q = int(sys.argv[6]) if len(sys.argv) > 6 else 80
PAD = 4
CAP = 7.5e6


# Budowy nowych domow (tools/lots.py) nie sa w kaflach mapy, tylko w pliku domow.
EXTRA = {}
for _i, _b in D.items():
    if "kafel" in _b: EXTRA.setdefault(_b["kafel"], []).append(_i)


def load(i, K):
    if D[i].get("ostre"): K = min(1.0, K/.75)   # Skolyszyn w pelnej ostrosci
    a, m = cv2.imread(f"{SRC}/{i}.png", -1), cv2.imread(f"{SRC}/{i}_m.png", -1)
    if a is None or m is None:
        return None
    units, px = json.load(open(f"{SRC}/{i}.json"))
    m = m[..., :3].astype(np.float32)
    win = np.minimum(m[..., 2], m[..., 1])
    k = np.dstack([np.zeros_like(win), m[..., 1]-win, m[..., 2]-win, 255-win]).clip(0, 255).astype(np.uint8)
    a[..., 3] = np.clip((a[..., 3].astype(np.float32)-16)*255/239, 0, 255).astype(np.uint8)
    ys, xs = np.nonzero(a[..., 3] > 6)
    if not len(ys):
        return None
    y0, y1, x0, x1 = ys.min(), ys.max()+1, xs.min(), xs.max()+1
    c, k = a[y0:y1, x0:x1].copy(), k[y0:y1, x0:x1]
    ax, ay = a.shape[1]/2, a.shape[0]/2+units*.25*px
    ox, oy = (x0-ax)/px, (y0-ay)/px
    # Kolor pod przezroczystoscia rozlany z brzegu, zeby pomniejszanie nie robilo ciemnych obwodek.
    al = c[..., 3:].astype(np.float32)/255
    w, h = max(2, round(c.shape[1]*K)), max(2, round(c.shape[0]*K))
    pm = cv2.resize(np.dstack([c[..., :3]*al, al]).astype(np.float32), (w, h), interpolation=cv2.INTER_AREA)
    s = np.dstack([pm[..., :3]/np.maximum(pm[..., 3:], 1e-3), pm[..., 3:]*255]).clip(0, 255).astype(np.uint8)
    hole = (s[..., 3] < 8).astype(np.uint8)
    if hole.any() and not hole.all():
        idx = cv2.distanceTransformWithLabels(hole, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)[1]
        lut = np.zeros((idx.max()+1, 3), np.uint8); lut[idx[hole == 0]] = s[..., :3][hole == 0]; s[..., :3] = lut[idx]
    k = cv2.resize(k, (w, h), interpolation=cv2.INTER_AREA)
    b = D[i]["o"]
    return i, s, k, round(ox, 3), round(oy, 3), round(w/(c.shape[1]/px), 4), b


def tile(f):
    n = os.path.basename(f)[:-4]
    ids = [str(b[0]) for b in json.loads(gzip.open(f).read())["b"] if str(b[0]) in D and os.path.exists(f"{SRC}/{b[0]}_m.png")]
    ids += [i for i in EXTRA.get(n, []) if os.path.exists(f"{SRC}/{i}_m.png")]
    it = [t for t in (load(i, K) for i in ids) if t]
    # Gesta zabudowa: mniejsza skala, zeby jeden obraz nie zajal pol pamieci telefonu.
    area = sum((t[1].shape[0]+PAD)*(t[1].shape[1]+PAD) for t in it)
    if area > CAP: it = [t for t in (load(i, K*(CAP/area)**.5) for i in ids) if t]
    if not it:
        return n, 0, 0
    it.sort(key=lambda t: -t[1].shape[0])
    area = sum((t[1].shape[0]+PAD)*(t[1].shape[1]+PAD) for t in it)
    W = 1024 if area < 1.1e6 else 2048 if area < 5e6 else 4096
    W = max(W, (max(t[1].shape[1] for t in it)+2*PAD+3)//4*4)
    x = y = PAD; hh = 0; pos = []
    for t in it:
        h, w = t[1].shape[:2]
        if x+w+PAD > W: x, y, hh = PAD, y+(hh+1)//2*2+PAD, 0
        pos.append((x, y)); x += (w+PAD+1)//2*2; hh = max(hh, h)
    H = (y+hh+PAD+7)//8*8; T = H//2*3
    A = np.zeros((T, W, 4), np.uint8); M = np.zeros((H, W, 4), np.uint8); M[..., 3] = 255; J = {}
    for t, (x, y) in zip(it, pos):
        h, w = t[1].shape[:2]; A[y:y+h, x:x+w] = t[1]; M[y:y+h, x:x+w] = t[2]
        J[t[0]] = [x, y, w, h, t[3], t[4], t[5], t[6][0], t[6][1]]
    A[H:, :] = (0, 0, 0, 255); A[H:, :W//2] = cv2.resize(M, (W//2, H//2), interpolation=cv2.INTER_AREA)
    b = io.BytesIO(); Image.fromarray(cv2.cvtColor(A, cv2.COLOR_BGRA2RGBA)).save(b, "WEBP", quality=Q, method=4, exact=True, alpha_quality=90)
    j = json.dumps({"size": [W, T], "s": J}, separators=(",", ":")).encode()
    open(f"{OUT}/{n}.bin", "wb").write(struct.pack("<I", len(j))+j+b.getvalue())
    return n, len(it), len(j)+b.tell(), W, T


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True); only = sys.argv[7:]
    fs = [f for f in sorted(glob.glob(CH+"/*.bin")) if not only or os.path.basename(f)[:-4] in only]
    if not only:
        for f in glob.glob(OUT+"/*.bin"): os.remove(f)
    n = s = px = 0; big = (0,)
    with Pool() as pool:
        for r in pool.imap_unordered(tile, fs):
            if r[1]: n += r[1]; s += r[2]; px += r[3]*r[4]; big = max(big, (r[3]*r[4], *r))
    print("domow", n, "MB %.1f" % (s/1e6), "Mpx %.0f" % (px/1e6), "najwiekszy", big)
