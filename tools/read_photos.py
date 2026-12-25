#!/usr/bin/env python3
"""Odczytuje z ortofotomapy (GUGiK, arkusze GeoTIFF) kolory dachow i polozenie drzew.

Uzycie: python3 tools/read_photos.py <katalog_zrodlowy> <arkusz.tif> [...]
Wynik: <katalog_zrodlowy>/photos.json (nazwe zmienia zmienna FOTO). Same zdjecia nie trafiaja do gry.
"""
import json, math, os, pickle, sys
import cv2
import numpy as np
import rasterio
from pyproj import Transformer
from rasterio.features import rasterize
from shapely import STRtree
from shapely.affinity import affine_transform
from shapely.geometry import LineString, Polygon, Point

SRC, SHEETS = sys.argv[1], sys.argv[2:]
LON0, LAT0 = 21.30, 49.77
KX = 111320.0 * math.cos(math.radians(49.7425))
KY = 111226.0
fwd = Transformer.from_crs(4326, 2180, always_xy=True)
inv = Transformer.from_crs(2180, 4326, always_xy=True)
N, W, R = pickle.load(open(os.path.join(SRC, "osm.pkl"), "rb"))
E = json.load(open(os.path.join(SRC, "budynki.json"), encoding="utf-8"))["buildings"]


def ring(c):
    x, y = fwd.transform([p[0] for p in c], [p[1] for p in c])
    return list(zip(x, y))


blds = []
for typ, g in E:
    while isinstance(g[0][0][0], list):
        g = g[0]
    if len(g[0]) > 3:
        p = Polygon(ring(g[0]))
        if p.is_valid and p.area > 8:
            blds.append(p)
osm = {}
for w, (n, t) in W.items():
    if "building" in t and len(n) > 3 and n[0] == n[-1]:
        c = [N[i][:2] for i in n if i in N]
        if len(c) > 3:
            p = Polygon(ring(c))
            if p.is_valid and p.area > 8:
                osm[w] = p
roads = []
ROADW = {"primary": 5.5, "secondary": 5, "tertiary": 4.5, "residential": 3.6, "unclassified": 3.6, "service": 2.6}
woods = []
for w, (n, t) in W.items():
    c = [N[i][:2] for i in n if i in N]
    if t.get("highway") in ROADW and len(c) > 1:
        roads.append(LineString(ring(c)).buffer(ROADW[t["highway"]]))
    if (t.get("landuse") == "forest" or t.get("natural") == "wood") and len(c) > 3 and n[0] == n[-1]:
        p = Polygon(ring(c))
        if p.is_valid:
            woods.append(p)
allb = list(osm.values()) + blds
roofs, trees, covers = {}, [], []


def game(x, y):
    lon, lat = inv.transform(x, y)
    return (np.asarray(lon) - LON0) * KX, (LAT0 - np.asarray(lat)) * KY


taken = []
for f in SHEETS:
    with rasterio.open(f) as r:
        img = r.read([1, 2, 3])
        tr = r.transform
        b = r.bounds
    rgb = np.transpose(img, (1, 2, 0))
    h, wd = rgb.shape[:2]
    frame = (b.left, b.bottom, b.right, b.top)

    def inside(p):
        q = p.bounds
        return q[0] > frame[0] and q[1] > frame[1] and q[2] < frame[2] and q[3] < frame[3]

    done = 0
    for p in allb:
        if not inside(p):
            continue
        s = p.buffer(-0.9)
        if s.is_empty or s.area < 4:
            s = p
        x0, y0, x1, y1 = s.bounds
        c0, r0 = int((x0 - tr.c) / tr.a), int((y1 - tr.f) / tr.e)
        c1, r1 = int((x1 - tr.c) / tr.a) + 1, int((y0 - tr.f) / tr.e) + 1
        sub = rgb[r0:r1, c0:c1]
        if sub.size == 0:
            continue
        m = rasterize([s], out_shape=sub.shape[:2], transform=rasterio.transform.from_origin(tr.c + c0 * tr.a, tr.f + r0 * tr.e, tr.a, -tr.e))
        px = sub[m > 0].astype(np.float32)
        if len(px) < 12:
            continue
        l = px @ np.array([0.3, 0.59, 0.11], np.float32)
        # polac oswietlona: srodkowy zakres jasnosci bez cienia, kominow i paneli
        k = (l >= np.percentile(l, 45)) & (l <= np.percentile(l, 88))
        col = np.median(px[k], axis=0)
        cx, cy = game(p.centroid.x, p.centroid.y)
        roofs["%d,%d" % (round(float(cx)), round(float(cy)))] = [int(v) for v in col]
        done += 1
    # drzewa w siatce 0.5 m
    im = cv2.resize(rgb, (wd // 2, h // 2), interpolation=cv2.INTER_AREA)
    fl = cv2.GaussianBlur(im, (0, 0), 2.2).astype(np.float32)
    R_, G_, B_ = fl[..., 0], fl[..., 1], fl[..., 2]
    lum = 0.3 * R_ + 0.59 * G_ + 0.11 * B_
    exg = (2 * G_ - R_ - B_) / (R_ + G_ + B_ + 1)
    gray = cv2.cvtColor(im, cv2.COLOR_RGB2GRAY).astype(np.float32)
    var = cv2.GaussianBlur(gray * gray, (0, 0), 3) - cv2.GaussianBlur(gray, (0, 0), 3) ** 2
    can = (((lum < 118) & (exg > 0.045) | (lum < 136) & (exg > 0.085)) & (G_ > R_ * 1.03) & (var > 45)).astype(np.uint8)
    t2 = rasterio.transform.from_origin(tr.c, tr.f, tr.a * 2, -tr.e * 2)
    block = rasterize([p.buffer(1.0) for p in allb if inside(p)] + [q for q in roads if q.intersects(Polygon.from_bounds(*frame))],
                      out_shape=can.shape, transform=t2)
    can[block > 0] = 0
    # Kontrast w promieniu kilku metrow: korona rzuca cien, a pole czy laka sa rowne.
    soft = cv2.GaussianBlur(gray, (0, 0), 1.2)
    con = np.sqrt(np.maximum(cv2.GaussianBlur(soft * soft, (0, 0), 7) - cv2.GaussianBlur(soft, (0, 0), 7) ** 2, 0))
    k5 = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5))
    can = cv2.morphologyEx(can, cv2.MORPH_OPEN, k5)
    can = cv2.morphologyEx(can, cv2.MORPH_CLOSE, k5)
    dist = cv2.distanceTransform(can, cv2.DIST_L2, 5)
    wood = rasterize([q for q in woods if q.intersects(Polygon.from_bounds(*frame))] or [Point(0, 0).buffer(1)], out_shape=can.shape, transform=t2)
    score = cv2.GaussianBlur(np.minimum(dist, 8), (0, 0), 1.5)
    ys, xs = np.nonzero(score > 1.7)
    order = np.argsort(-score[ys, xs], kind="stable")
    used = np.zeros(can.shape, np.uint8)
    cnt = 0
    for i in order:
        y, x = int(ys[i]), int(xs[i])
        if used[y, x]:
            continue
        if not wood[y, x] and con[y, x] < 12.5:
            continue
        rad = 38 if wood[y, x] else 14
        cv2.circle(used, (x, y), rad, 1, -1)
        dark = lum[y, x] < 74 and B_[y, x] > R_[y, x] * 0.98
        size = float(np.clip(dist[y, x] * 0.5 / 2.6, 0.55, 1.5))
        gx, gy = game(t2.c + x * t2.a, t2.f + y * t2.e)
        trees.append([round(float(gx), 1), round(float(gy), 1), 1 if dark else 0, round(size, 2)])
        cnt += 1
    corners = [game(x, y) for x, y in ((frame[0], frame[3]), (frame[2], frame[3]), (frame[2], frame[1]), (frame[0], frame[1]))]
    covers.append([[round(float(a), 1), round(float(c), 1)] for a, c in corners])
    print(os.path.basename(f), "dachy", done, "drzewa", cnt, "korony %.1f%%" % (100 * can.mean()))
# drzewa z zakladek arkuszy
uniq, seen = [], set()
for t in trees:
    k = (round(t[0] / 3), round(t[1] / 3))
    if k not in seen:
        seen.add(k)
        uniq.append(t)
json.dump({"roofs": roofs, "trees": uniq, "covers": covers}, open(os.path.join(SRC, os.environ.get("FOTO", "photos.json")), "w"))
print("razem dachy", len(roofs), "drzewa", len(uniq))
