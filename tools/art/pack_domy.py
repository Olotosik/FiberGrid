#!/usr/bin/env python3
"""Sklada obrazki budynkow (tools/art/domy.py) w strony atlasu: data/art/domy<N>.png, domy<N>_m.png i domy.json.

Uzycie: pack_domy.py <sk.json> <katalog obrazkow> <data/art>
"""
import cv2, glob, json, os, sys
import numpy as np
D, SRC, OUT = json.load(open(sys.argv[1])), sys.argv[2], sys.argv[3]
W, PAD = 4096, 4
it = []
for i, b in D.items():
    if not os.path.exists(f"{SRC}/{i}_m.png"):
        continue
    a, m = cv2.imread(f"{SRC}/{i}.png", -1), cv2.imread(f"{SRC}/{i}_m.png", -1)
    if a is None or m is None:
        continue
    units, px = json.load(open(f"{SRC}/{i}.json"))
    m = m[..., :3].astype(np.float32)
    win = np.minimum(m[..., 2], m[..., 1])           # zolty = szyba
    k = np.dstack([np.zeros_like(win), m[..., 1] - win, m[..., 2] - win, 255 - win]).clip(0, 255).astype(np.uint8)
    a[..., 3] = np.clip((a[..., 3].astype(np.float32) - 16) * 255 / 239, 0, 255).astype(np.uint8)
    ys, xs = np.nonzero(a[..., 3] > 6)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    if x0 == 0 or y0 == 0 or x1 == a.shape[1] or y1 == a.shape[0]:
        print("uciety", i, a.shape, x0, y0, x1, y1)
    c, k = a[y0:y1, x0:x1].copy(), k[y0:y1, x0:x1]
    hole = (c[..., 3] < 8).astype(np.uint8)
    if hole.any():
        idx = cv2.distanceTransformWithLabels(hole, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)[1]
        lut = np.zeros((idx.max() + 1, 3), np.uint8)
        lut[idx[hole == 0]] = c[..., :3][hole == 0]
        c[..., :3] = lut[idx]
    ax, ay = a.shape[1] / 2, a.shape[0] / 2 + units * 0.25 * px
    it.append((i, c, k, (x0 - ax) / px, (y0 - ay) / px, px, b["o"]))
it.sort(key=lambda t: -t[1].shape[0])
pages, x, y, h, J = [[]], PAD, PAD, 0, {}
for t in it:
    hh, ww = t[1].shape[:2]
    if x + ww + PAD > W:
        x, y, h = PAD, y + (h + 1) // 2 * 2 + PAD, 0
    if y + hh + PAD > W:
        pages.append([])
        x = y = PAD
        h = 0
    pages[-1].append((t, x, y))
    x += (ww + PAD + 1) // 2 * 2
    h = max(h, hh)
for f in glob.glob(f"{OUT}/domy[0-9]*.png"):
    os.remove(f)
sizes = []
for n, pg in enumerate(pages):
    H = min(W, (max(y + t[1].shape[0] for t, x, y in pg) + PAD + 63) // 64 * 64)
    A, K = np.zeros((H, W, 4), np.uint8), np.zeros((H, W, 4), np.uint8)
    K[..., 3] = 255
    for t, x, y in pg:
        hh, ww = t[1].shape[:2]
        A[y:y + hh, x:x + ww] = t[1]
        K[y:y + hh, x:x + ww] = t[2]
        J[t[0]] = [n, x, y, ww, hh, round(t[3], 3), round(t[4], 3), t[5], t[6][0], t[6][1]]
    cv2.imwrite(f"{OUT}/domy{n + 1}.png", A)
    cv2.imwrite(f"{OUT}/domy{n + 1}_m.png", cv2.resize(K, (W // 2, H // 2), interpolation=cv2.INTER_AREA))
    sizes.append([W, H])
json.dump({"sizes": sizes, "s": J}, open(f"{OUT}/domy.json", "w"), separators=(",", ":"))
print("strony", sizes, "budynkow", len(J))
