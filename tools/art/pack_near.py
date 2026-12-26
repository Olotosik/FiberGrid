#!/usr/bin/env python3
"""Pakuje domy po dwa pliki na kafel mapy: data/art/near/<x>_<y>.bin (lato) i <x>_<y>z.bin (zima, ten sam uklad).

Uzycie: pack_near.py <domy.json> <katalog obrazkow> <kafle mapy> <data/art/near> [piksele na metr] [jakosc] [x_y ...]
Plik: dlugosc JSON (uint32), JSON {size: [w, h], s: {id: [x, y, w, h, ox, oy, px, wx, wy]}}, obraz WebP.
Obraz: gorne 2/3 to domy, dolna 1/3 to maska w polowie rozmiaru (R dach, G sciana, alfa 0 okno).
"""
import cv2, glob, gzip, io, json, os, struct, sys
import numpy as np
from PIL import Image
from multiprocessing import Pool
D, SRC, CH, OUT = json.load(open(sys.argv[1])), *sys.argv[2:5]
PXM = float(sys.argv[5]) if len(sys.argv) > 5 else 8
Q = int(sys.argv[6]) if len(sys.argv) > 6 else 80
PAD = 4
CAP = 9.5e6


# Budowy nowych domow (tools/lots.py) nie sa w kaflach mapy, tylko w pliku domow.
EXTRA = {}
for _i, _b in D.items():
    if "kafel" in _b: EXTRA.setdefault(_b["kafel"], []).append(_i)


def ostrosc(b):
    """Ile pikseli na metr: Skolyszyn najostrzej, wazne miejsca posrednio, reszta zwyczajnie."""
    return 12 if b.get("ostre") and b.get("r") != 4 else 10 if b.get("miejsce") and "budowa" not in b["miejsce"] else PXM


def _czytaj(i):
    a, m = cv2.imread(f"{SRC}/{i}.png", -1), cv2.imread(f"{SRC}/{i}_m.png", -1)
    if a is None or m is None: return None
    m = m[..., :3].astype(np.float32); win = np.minimum(m[..., 2], m[..., 1])
    k = np.dstack([np.zeros_like(win), m[..., 1]-win, m[..., 2]-win, 255-win]).clip(0, 255).astype(np.uint8)
    a[..., 3] = np.clip((a[..., 3].astype(np.float32)-16)*255/239, 0, 255).astype(np.uint8)
    return a, k, json.load(open(f"{SRC}/{i}.json"))


def load(i, K):
    """Obrazek letni i zimowy przyciete do wspolnej ramki, zeby kafel mial jeden uklad na obie pory."""
    L = _czytaj(i); Z = _czytaj(i+"z")
    if L is None: return None
    if Z is None: print("brak zimy", i); Z = L
    units, px = L[2]; h0 = max(L[0].shape[0], Z[0].shape[0]); w0 = max(L[0].shape[1], Z[0].shape[1])

    def srodek(t):      # wieksza ramka zimowa ma ten sam punkt podstawy: srodek w poziomie, jednostki/4 w dol
        a, k, (u, p) = t; oy = round(h0/2+max(L[2][0], Z[2][0])*.25*px-(a.shape[0]/2+u*.25*p)); ox = (w0-a.shape[1])//2; H = max(h0, oy+a.shape[0])
        A = np.zeros((H, w0, 4), np.uint8); M = np.zeros((H, w0, 4), np.uint8); M[..., 3] = 255; A[oy:oy+a.shape[0], ox:ox+a.shape[1]] = a; M[oy:oy+a.shape[0], ox:ox+a.shape[1]] = k; return A, M
    U = max(L[2][0], Z[2][0]); T = [srodek(L), srodek(Z)]; H = max(t[0].shape[0] for t in T); T = [tuple(cv2.copyMakeBorder(q, 0, H-q.shape[0], 0, 0, cv2.BORDER_CONSTANT) for q in t) for t in T]
    ys, xs = np.nonzero(np.maximum(T[0][0][..., 3], T[1][0][..., 3]) > 6)
    if not len(ys): return None
    y0, y1, x0, x1 = ys.min(), ys.max()+1, xs.min(), xs.max()+1; ox, oy = (x0-w0/2)/px, (y0-(h0/2+U*.25*px))/px
    k_ = min(1.0, ostrosc(D[i])*K/px); w, h = max(2, round((x1-x0)*k_)), max(2, round((y1-y0)*k_)); out = []
    for z, (a, k) in enumerate(T):
        c, k = a[y0:y1, x0:x1], k[y0:y1, x0:x1].copy(); al = c[..., 3:].astype(np.float32)/255
        # Kolor pod przezroczystoscia rozlany z brzegu, zeby pomniejszanie nie robilo ciemnych obwodek.
        pm = cv2.resize(np.dstack([c[..., :3]*al, al]).astype(np.float32), (w, h), interpolation=cv2.INTER_AREA)
        s = np.dstack([pm[..., :3]/np.maximum(pm[..., 3:], 1e-3), pm[..., 3:]*255]).clip(0, 255).astype(np.uint8); hole = (s[..., 3] < 8).astype(np.uint8)
        if hole.any() and not hole.all():
            idx = cv2.distanceTransformWithLabels(hole, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)[1]
            lut = np.zeros((idx.max()+1, 3), np.uint8); lut[idx[hole == 0]] = s[..., :3][hole == 0]; s[..., :3] = lut[idx]
        k = cv2.resize(k, (w, h), interpolation=cv2.INTER_AREA)
        if z: k[..., 0] = 255      # niebieski: snieg jest juz namalowany, gra go nie doklada
        out.append((s, k))
    return i, out, round(ox, 3), round(oy, 3), round(w/((x1-x0)/px), 4), D[i]["o"]


def tile(f):
    n = os.path.basename(f)[:-4]
    ids = [str(b[0]) for b in json.loads(gzip.open(f).read())["b"] if str(b[0]) in D and os.path.exists(f"{SRC}/{b[0]}_m.png")]
    ids += [i for i in EXTRA.get(n, []) if os.path.exists(f"{SRC}/{i}_m.png") and i not in ids]
    it = [t for t in (load(i, 1.0) for i in ids) if t]; pole = lambda it: sum((t[1][0][0].shape[0]+PAD)*(t[1][0][0].shape[1]+PAD) for t in it)
    # Gesta zabudowa: mniejsza skala, zeby jeden obraz nie zajal pol pamieci telefonu.
    if pole(it) > CAP: it = [t for t in (load(i, (CAP/pole(it))**.5) for i in ids) if t]
    if not it: return n, 0, 0
    it.sort(key=lambda t: -t[1][0][0].shape[0]); area = pole(it)
    W = 1024 if area < 1.1e6 else 2048 if area < 5e6 else 4096; W = max(W, (max(t[1][0][0].shape[1] for t in it)+2*PAD+3)//4*4); x = y = PAD; hh = 0; pos = []
    for t in it:
        h, w = t[1][0][0].shape[:2]
        if x+w+PAD > W: x, y, hh = PAD, y+(hh+1)//2*2+PAD, 0
        pos.append((x, y)); x += (w+PAD+1)//2*2; hh = max(hh, h)
    H = (y+hh+PAD+7)//8*8; T = H//2*3; J = {t[0]: [x, y, t[1][0][0].shape[1], t[1][0][0].shape[0], t[2], t[3], t[4], *t[5]] for t, (x, y) in zip(it, pos)}; razem = 0
    for z in (0, 1):
        A = np.zeros((T, W, 4), np.uint8); M = np.zeros((H, W, 4), np.uint8); M[..., 3] = 255
        for t, (x, y) in zip(it, pos): s, k = t[1][z]; h, w = s.shape[:2]; A[y:y+h, x:x+w] = s; M[y:y+h, x:x+w] = k
        A[H:, :] = (0, 0, 0, 255); A[H:, :W//2] = cv2.resize(M, (W//2, H//2), interpolation=cv2.INTER_AREA)
        b = io.BytesIO(); Image.fromarray(cv2.cvtColor(A, cv2.COLOR_BGRA2RGBA)).save(b, "WEBP", quality=Q, method=4, exact=True, alpha_quality=90)
        j = json.dumps({"size": [W, T], "s": {} if z else J}, separators=(",", ":")).encode(); open(f"{OUT}/{n}{'z' if z else ''}.bin", "wb").write(struct.pack("<I", len(j))+j+b.getvalue()); razem += len(j)+b.tell()
    return n, len(it), razem, W, T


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
