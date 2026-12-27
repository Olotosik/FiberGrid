#!/usr/bin/env python3
"""Puste dzialki pod centrale HUB: kwadrat 26 x 26 m bez budynkow, drog, wody, lasu i slupow, blisko drogi.
Uzycie: dzialki_hub.py <data/map>   ->   <data/map>/hub.bin: [[x, y (dm), obszar, cena, [dzialki]]]"""
import glob, gzip, json, math, os, sys
import numpy as np
from shapely import STRtree, box, points
from shapely.geometry import LineString, Point, Polygon
DIR = sys.argv[1]; H = 13.0; ROAD_W = [9.0, 8.0, 7.0, 5.6, 3.6, 2.6, 3.2]; rd = lambda n: json.loads(gzip.open(f'{DIR}/{n}').read())
W = rd('world.bin'); BU, RO, WO, LA, PA, PI, RP = [], [], [], [], {}, [], []


def pol(v):
    p = np.array(v, float).reshape(-1, 2)/10
    if len(p) < 3: return None
    q = Polygon(p).buffer(0); return q if not q.is_empty else None


for f in glob.glob(DIR+'/chunks/*.bin'):
    d = json.loads(gzip.open(f).read())
    BU += [q for b in d['b'] if (q := pol(b[4]))]; PI += [Point(d['s'][i]/10, d['s'][i+1]/10) for i in range(0, len(d['s']), 3)]
    for r in d['r']:
        p = np.array(r[1]).reshape(-1, 2)/10
        if len(p) > 1: (RO if r[0] < 5 else WO).append(LineString(p).buffer(ROAD_W[r[0]]/2+(1.5 if r[0] < 5 else 3)))
        if len(p) > 1 and r[0] < 4: RP.append(LineString(p))
    WO += [LineString(np.array(w[1]).reshape(-1, 2)/10).buffer(w[0]*.05+4) for w in d['w'] if len(w[1]) >= 4]
    for a in d['a']:
        if a[0] in (3, 4, 5, 6, 7, 8) and (q := pol(a[1])): (WO if a[0] == 5 else LA).append(q)          # las, woda, parki, boiska
    for v in d['v']:
        if v[0] in (0, 3, 4, 5, 7, 8, 9) and (q := pol(v[1:])): LA.append(q)
    for p in d['p']:
        if (q := pol(p[3])): PA[p[0]] = (q, bool(p[1] & 2))
for l in rd('lots.bin'): BU.append(pol(l[6]).buffer(4))
T = {k: STRtree(v) for k, v in dict(b=BU, r=RO, w=WO, l=LA, s=PI, d=RP).items()}; ids = list(PA); TP = STRtree([PA[i][0] for i in ids]); zab = set()
for n, i in enumerate(ids):          # dzialka zajeta, gdy stoi na niej budynek
    q = PA[i][0]
    if any(BU[k].intersection(q).area > 6 for k in T['b'].query(q, predicate='intersects')): zab.add(i)
print('dzialek', len(ids), 'pustych', len(ids)-len(zab)); reg = [(r, i) for i, r in enumerate(W['regions'])]; print({k: str(v)[:80] for k, v in W['regions'][0].items()})
kand = set()
for l in RP:
    for t in np.arange(0, l.length, 6):
        a = l.interpolate(t); b = l.interpolate(min(l.length, t+1)); ux, uy = b.x-a.x, b.y-a.y; n = math.hypot(ux, uy) or 1
        for e in (20, 25, 30, 36):
            for s in (-1, 1): kand.add((round((a.x-uy/n*e*s)/3)*3, round((a.y+ux/n*e*s)/3)*3))
kand = np.array(sorted(kand), float); print('kandydatow', len(kand)); ok = np.ones(len(kand), bool); kw = lambda m0, m1: box(kand[:, 0]-m0, kand[:, 1]-m0, kand[:, 0]+m1, kand[:, 1]+m1)
# Od strony kamery wiecej miejsca, zeby centrala nie zaslaniala dachu sasiada.
for key, m0, m1 in (('b', H+3, H+9), ('r', H, H), ('w', H+1, H+1), ('l', H-1, H-1), ('s', H+1, H+1)):
    I = np.nonzero(ok)[0]; hit = T[key].query(kw(m0, m1)[I], predicate='intersects')[0]; ok[I[np.unique(hit)]] = False; print(key, ok.sum())
C = kand[ok]; odl = T['d'].query_nearest(points(C), return_distance=True, all_matches=False)[1]; R = W['regions']
from shapely.ops import unary_union
wiel = [unary_union([pol(q) for q in r['polys']]) for r in R]
CENA = [6.0, 5.0, 4.5, 4.0, 5.5, 22.0, 22.0, 22.0, 22.0]; wyn = []; zaj = {}
for i in np.argsort(odl+np.hypot(C[:, 0] % 7, C[:, 1] % 7)*.01):
    x, y = C[i]; g = (int(x//34), int(y//34))
    if any(abs(x-u) < 32 and abs(y-v) < 32 for a in (-1, 0, 1) for b in (-1, 0, 1) for u, v in zaj.get((g[0]+a, g[1]+b), [])): continue
    k = box(x-H, y-H, x+H, y+H); D = [(ids[j], PA[ids[j]][0].intersection(k).area, PA[ids[j]][1]) for j in TP.query(k, predicate='intersects')]; D = [d for d in D if d[1] > 12]
    if not D or len(D) > 2 or any(d[0] in zab or d[2] for d in D) or sum(d[1] for d in D) < .93*4*H*H: continue
    r = next((n for n, w in enumerate(wiel) if w is not None and w.contains(Point(x, y))), -1)
    if r < 0: continue
    ile = len(T['b'].query(Point(x, y).buffer(180))); cena = CENA[r]*4*H*H*(.75+min(1, ile/60)*.75); zaj.setdefault(g, []).append((x, y)); wyn.append([round(x*10), round(y*10), r, int(round(cena/100)*100), [d[0] for d in sorted(D, key=lambda d: -d[1])]])
open(DIR+'/hub.bin', 'wb').write(gzip.compress(json.dumps(wyn, separators=(',', ':')).encode(), 9, mtime=0))
for n, r in enumerate(R):
    q = [w for w in wyn if w[2] == n]; print(n, r['name'], len(q), 'cena', min((w[3] for w in q), default=0), max((w[3] for w in q), default=0))
print(os.path.getsize(DIR+'/hub.bin'))
