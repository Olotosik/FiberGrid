#!/usr/bin/env python3
"""Wpisuje do gotowych kafli kolory dachow i drzewa z nowych zdjec lotniczych (tools/read_photos.py), bez przebudowy calej mapy.

Uzycie: photo_patch.py <photos.json> <kafle zrodlowe> <kafle wynikowe>
Drzewa zmieniaja sie tylko tam, gdzie siega zdjecie.
"""
import gzip, json, math, os, sys
import numpy as np
from shapely.geometry import Polygon, LineString, Point, box
from shapely.ops import unary_union
from shapely.prepared import prep
from shapely.strtree import STRtree
PH, SRC, DST = json.load(open(sys.argv[1])), sys.argv[2], sys.argv[3]
CH = 512
RW = [9, 8, 7, 5.6, 3.6, 2.6, 3.2]
pts = lambda a: np.array(a, float).reshape(-1, 2)/10
AREA = unary_union([Polygon(c) for c in PH["covers"]])
RP = [tuple(map(float, k.split(","))) for k in PH["roofs"]]; RC = list(PH["roofs"].values()); RT = STRtree([Point(p) for p in RP])
TR = {}
for t in PH["trees"]: TR.setdefault((int(t[0]//CH), int(t[1]//CH)), []).append(t)


def color(p):
    i = RT.query(p, predicate="dwithin", distance=3.0)
    if not len(i): return -1
    c = np.array(RC[min(i, key=lambda q: math.dist((p.x, p.y), RP[q]))], float); m = c.mean(); c = (m+(c-m)*1.75)*.8
    r, g, b = (int(max(28, min(235, v))) for v in c)
    return r*65536+g*256+b


os.makedirs(DST, exist_ok=True); nr = nt = 0
for f in sorted(os.listdir(SRC)):
    raw = open(f"{SRC}/{f}", "rb").read(); cx, cy = map(int, f[:-4].split("_")); B = box(cx*CH, cy*CH, cx*CH+CH, cy*CH+CH)
    if AREA.intersects(B):
        d = json.loads(gzip.decompress(raw)); A = prep(AREA)
        for b in d["b"]:
            if len(b[4]) >= 6:
                c = Polygon(pts(b[4])).centroid
                if A.contains(c):
                    v = color(c)
                    if v >= 0: b[5:] = [v]; nr += 1
        no = [Polygon(pts(b[4])).buffer(1.2) for b in d["b"] if len(b[4]) >= 6]+[LineString(pts(r[1])).buffer(RW[r[0]]/2+1.5) for r in d["r"] if len(r[1]) >= 4]
        no += [Polygon(pts(a[1])).buffer(0) for a in d["a"] if a[0] == 5 and len(a[1]) >= 6]+[LineString(pts(w[1])).buffer(w[0]*.05+2) for w in d["w"] if len(w[1]) >= 4]
        T = STRtree(no or [Point(-1e6, 0).buffer(1)]); t = d["t"]
        out = [v for i in range(0, len(t), 3) if not A.contains(Point(t[i]/10, t[i+1]/10)) for v in t[i:i+3]]
        for x, y, typ, size in TR.get((cx, cy), []):
            if not len(T.query(Point(x, y), predicate="within")): out += [round(x*10), round(y*10), typ+10*round(size*10)]; nt += 1
        d["t"] = out; raw = gzip.compress(json.dumps(d, ensure_ascii=False, separators=(",", ":")).encode(), 9, mtime=0)
    open(f"{DST}/{f}", "wb").write(raw)
print("dachy", nr, "drzewa", nt)
