#!/usr/bin/env python3
"""Drzewa stojace w wodzie: przesuwa na najblizszy brzeg albo usuwa, gdy brzeg daleko. Mozna uruchamiac wielokrotnie.

Uzycie: drzewa_woda.py <data/map/chunks> [--zapisz]
"""
import glob, gzip, json, math, os, sys
import numpy as np
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import nearest_points, unary_union
CH = sys.argv[1]; Z = '--zapisz' in sys.argv; F = {}
for f in sorted(glob.glob(CH+'/*.bin')): F[f] = json.loads(gzip.open(f).read())
W = []
for d in F.values():
    for w in d['w']:
        p = np.array(w[1]).reshape(-1, 2)/10
        if len(p) > 1: W.append(LineString(p).buffer(w[0]*.05+.7))      # d.w: szerokosc w decymetrach
    for a in d['a']:
        if a[0] == 5: W.append(Polygon(np.array(a[1]).reshape(-1, 2)/10).buffer(.9))
woda = unary_union([w for w in W if not w.is_empty]); G = list(getattr(woda, 'geoms', [woda])); T = STRtree(G); prz = us = n = 0; zm = []
for f, d in F.items():
    t = np.array(d['t']).reshape(-1, 3)
    if not len(t): continue
    n += len(t); P = [Point(x/10, y/10) for x, y, _ in t]; hit = T.query(P, predicate='intersects'); zly = dict(zip(hit[0], hit[1])); out = []
    for i, (x, y, v) in enumerate(t.tolist()):
        if i not in zly: out += [x, y, v]; continue
        b = nearest_points(G[zly[i]].exterior if G[zly[i]].geom_type == 'Polygon' else G[zly[i]].boundary, P[i])[0]; r = b.distance(P[i])
        if G[zly[i]].interiors: b = nearest_points(G[zly[i]].boundary, P[i])[0]; r = b.distance(P[i])
        if r > 5: us += 1; continue
        k = (r+.6)/max(r, .05); out += [round((P[i].x+(b.x-P[i].x)*k)*10), round((P[i].y+(b.y-P[i].y)*k)*10), v]; prz += 1
    if zly:
        d['t'] = out; zm.append(os.path.basename(f)[:-4])
        if Z: open(f, 'wb').write(gzip.compress(json.dumps(d, separators=(',', ':'), ensure_ascii=False).encode(), 9, mtime=0))
print('drzew', n, 'przesuniete', prz, 'usuniete', us, 'kafli', len(zm))
