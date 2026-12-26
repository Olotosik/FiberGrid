#!/usr/bin/env python3
"""Dopisuje do kafli mapy to, czego nie bylo w danych: wieze, waly, brame i schody Karpackiej Troi oraz sciezki.
Usuwa drzewa, ktore staly w modelach albo je zaslanialy. Mozna puszczac wielokrotnie."""
import gzip, json, math, os, sys
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "art"))
from miejsca4 import NOWE, punkty, TRZCINICA
OUT = "data/map/chunks/%d_%d.bin"
SCIEZKI = [[(9476.6, 4121.2), (9477.5, 4114.2), (9485.4, 4109.1), (9490, 4108.6), (9490.9, 4090.9), (9488.9, 4068.1), (9486.7, 4065.7), (9480.9, 4063.2), (9469.3, 4063.3), (9446.5, 4066.8), (9438.5, 4069.8), (9433.9, 4074), (9432.1, 4078.5), (9435.4, 4095.8), (9433.3, 4103.2), (9420.8, 4110.6), (9405.2, 4118.6)],
    [(9316.6, 4133), (9322.9, 4141.6), (9325.6, 4146.3), (9328.2, 4147.2), (9338.4, 4139.3), (9341.5, 4135.6), (9341.5, 4131.1), (9340.1, 4123.4), (9340.1, 4118), (9344.9, 4106), (9353.9, 4100.1), (9362.5, 4100.7), (9371.3, 4108.8), (9388.3, 4121), (9396.6, 4122.3), (9405.2, 4118.6)],
    [(9316.6, 4133), (9290, 4141), (9262, 4160), (9240, 4180), (9211, 4184)],
    [(9476.6, 4121.2), (9474.8, 4137.6), (9476.3, 4146.7), (9482.9, 4148.1)], [(9493.7, 4201.8), (9500.7, 4208.1), (9516.8, 4196.7), (9520.9, 4187.1), (9524, 4179.7), (9533.2, 4182.6), (9546.9, 4186.6)]]
T = {}


def kafel(x, y):
    k = (int(x//512), int(y//512))
    if k not in T: T[k] = json.loads(gzip.open(OUT % k).read())
    return k, T[k]


def dm(g): return [round(v*10) for p in list(g.exterior.coords)[:-1] for v in p]


teren = []
for i, (fn, c, r, h, w) in NOWE.items():
    P = punkty(i); g = Point(P[0]).buffer(w, cap_style=3) if len(P) == 1 else LineString(P).buffer(w, cap_style=2, join_style=2)
    g = max(getattr(g, "geoms", [g]), key=lambda q: q.area).simplify(.2); teren.append((g, h)); m = g.centroid; k, d = kafel((min(p[0] for p in P)+max(p[0] for p in P))/2, (min(p[1] for p in P)+max(p[1] for p in P))/2)
    d["b"] = [b for b in d["b"] if b[0] != i]+[[i, -1, 1, [], dm(g), 0x8a7a62]]
sc = unary_union([LineString(p).buffer(.9, cap_style=1, join_style=1) for p in SCIEZKI])
for k in ((13, 7), (17, 8), (18, 7), (18, 8)): kafel(k[0]*512+1, k[1]*512+1)
for k, d in T.items():
    kw = Polygon([(k[0]*512, k[1]*512), (k[0]*512+512, k[1]*512), (k[0]*512+512, k[1]*512+512), (k[0]*512, k[1]*512+512)])
    # Sciezka jako krotkie czworokaty, bo wielokat z dziurami nie da sie narysowac.
    old = {tuple(v) for v in d["v"]}
    for p in SCIEZKI:
        for a, b in zip(p, p[1:]):
            g = LineString([a, b]).buffer(.9, cap_style=1, quad_segs=3); m = ((a[0]+b[0])/2, (a[1]+b[1])/2)
            if kw.contains(Point(m)) and tuple([2]+dm(g)) not in old: d["v"].append([2]+dm(g))
# Budynki przerobione na modele tez nie moga byc zasloniete.
for k, d in T.items():
    for b in d["b"]:
        if str(b[0]) in TRZCINICA: q = b[4]; teren.append((Polygon([(q[i]/10, q[i+1]/10) for i in range(0, len(q), 2)]).buffer(0), 4 if TRZCINICA[str(b[0])][0].__name__ == "chata" else 9))
# Na wzgorzu jest laka, nie zboze.
wz = Polygon([(9330, 4050), (9540, 4050), (9540, 4200), (9330, 4200)])
for d in T.values():
    for p in d["p"]:
        q = p[3]; g = Polygon([(q[i]/10, q[i+1]/10) for i in range(0, len(q), 2)]).buffer(0)
        if int(p[1]) & 3 == 1 and g.intersection(wz).area > .4*g.area: p[1] = int(p[1]) | 4
    for a in d["a"]:
        q = a[1]; g = Polygon([(q[i]/10, q[i+1]/10) for i in range(0, len(q), 2)]).buffer(0)
        if a[0] in (0, 1) and g.intersection(wz).area > .4*g.area: a[0] = 2
n = 0
for k, d in T.items():
    t = d["t"]; keep = []
    for j in range(0, len(t), 3):
        x, y = t[j]/10, t[j+1]/10; p = Point(x, y); H = 9*(t[j+2]//10*.1 if t[j+2] >= 10 else 1); bad = sc.distance(p) < 1.2
        for g, h in teren:
            if bad: break
            if g.distance(p) > 24: continue
            # Drzewo przed modelem (blizej kamery) zaslania go, gdy stoi w odleglosci mniejszej niz jego wysokosc na ekranie.
            ray = LineString([(x, y), (x-min(H, 12)*1.05, y-min(H, 12)*1.05)]); bad = g.distance(p) < 2.6 or ray.distance(g) < 2.2
        if bad: n += 1
        else: keep += t[j:j+3]
    d["t"] = keep; raw = json.dumps(d, separators=(",", ":")).encode()
    with open(OUT % k, "wb") as f, gzip.GzipFile(fileobj=f, mode="wb", mtime=0, filename="") as z: z.write(raw)
print("kafle", sorted(T), "usuniete drzewa", n)
