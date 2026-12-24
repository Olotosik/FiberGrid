#!/usr/bin/env python3
"""Sklada obrazki z Blendera (tools/art/atlas.py) w atlas gry: data/art/atlas.png, mask.png i atlas.json."""
import cv2, glob, json, os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
SRC, OUT = sys.argv[1], sys.argv[2]
SPEC = json.load(open(os.path.join(SRC, "spec.json")))
W, PAD = 4096, 6
it = []
for name, (units, px) in SPEC.items():
    a = cv2.imread(f"{SRC}/{name}.png", -1)
    m = cv2.imread(f"{SRC}/{name}_m.png", -1)
    al = np.clip((a[..., 3].astype(np.float32) - 14) * 255 / 241, 0, 255).astype(np.uint8)
    a[..., 3] = al
    m = m[..., :3].copy()
    if name[0] == "c":
        m[..., 0] //= 2
    # Okna: niebieskawe szyby poza dachem, scianami i liscmi. Kanal alfa maski: 0 = okno.
    b, g, r = (a[..., i].astype(np.float32) for i in range(3))
    win = np.zeros(al.shape, np.uint8)
    if name[0] == "h" or name == "pop":
        q = (al > 200) & (m.max(axis=2) < 40) & (b > r * 1.35) & (b > 45) & (b < 215) & (g < b)
        win = cv2.morphologyEx(q.astype(np.uint8) * 255, cv2.MORPH_CLOSE, np.ones((2, 2), np.uint8))
    m = np.dstack([m, 255 - win])
    ys, xs = np.nonzero(al > 3)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    if (x0 == 0 or y0 == 0 or x1 == a.shape[1]) and name[0] != "v":
        print("uciety", name, x0, y0, x1, y1, a.shape)
    ax, ay = a.shape[1] / 2, a.shape[0] / 2 + units * 0.25 * px
    # Kolor pod przezroczystymi pikselami: bez jasnych obwodek przy pomniejszaniu.
    c = a[y0:y1, x0:x1].copy()
    hole = (c[..., 3] < 8).astype(np.uint8)
    if hole.any() and not hole.all():
        idx = cv2.distanceTransformWithLabels(hole, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)[1]
        lut = np.zeros((idx.max() + 1, 3), np.uint8)
        lut[idx[hole == 0]] = c[..., :3][hole == 0]
        c[..., :3] = lut[idx]
    it.append((name, c, m[y0:y1, x0:x1], (x0 - ax) / px, (y0 - ay) / px, px))
it.sort(key=lambda t: -t[1].shape[0])
x = y = PAD
h = 0
pos = []
for t in it:
    hh, ww = t[1].shape[:2]
    if x + ww + PAD > W:
        x, y, h = PAD, y + h + PAD, 0
    pos.append((x, y))
    x += (ww + PAD + 1) // 2 * 2
    h = max(h, (hh + 1) // 2 * 2)
H = (y + h + PAD + 63) // 64 * 64
A = np.zeros((H, W, 4), np.uint8)
K = np.zeros((H, W, 4), np.uint8)
K[..., 3] = 255
J = {}
for t, (x, y) in zip(it, pos):
    hh, ww = t[1].shape[:2]
    A[y:y + hh, x:x + ww] = t[1]
    K[y:y + hh, x:x + ww] = t[2]
    J[t[0]] = [x, y, ww, hh, round(t[3], 3), round(t[4], 3), t[5]]
cv2.imwrite(f"{OUT}/atlas.png", A)
cv2.imwrite(f"{OUT}/mask.png", cv2.resize(K, (W // 2, H // 2), interpolation=cv2.INTER_AREA))
json.dump({"size": [W, H], "s": J}, open(f"{OUT}/atlas.json", "w"), separators=(",", ":"))
print("atlas", W, H, "obrazkow", len(J))
