#!/usr/bin/env python3
"""Swiateczne lampki na okapach i szczytach czesci domow. Uzycie: lampki.py <domy.json> <data/art/lampki.bin>
Wynik (gzip JSON): {id: [styl, x1, y1, x2, y2, ...]} w dm na ekranie wzgledem srodka domu (jak kominy)."""
import gzip, json, math, os, sys
SRC = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "jaslo/domy.py")).read()
ns = {"math": math}; exec(SRC[SRC.index("def height("):SRC.index("def faces(")], ns); height = ns["height"]
from shapely import STRtree
from shapely.geometry import LineString, Polygon
D = json.load(open(sys.argv[1])); O = {}


def rzut(b, q):
    c, s = math.cos(b["a"]), math.sin(b["a"]); return Polygon([(b["o"][0]+x*c-y*s, b["o"][1]+x*s+y*c) for x, y in ((q[0]-q[2], q[1]-q[3]), (q[0]+q[2], q[1]-q[3]), (q[0]+q[2], q[1]+q[3]), (q[0]-q[2], q[1]+q[3]))])


OB = [(i, rzut(b, q)) for i, b in D.items() for q in b["parts"]]; T = STRtree([g for _, g in OB])
for i, b in D.items():
    h = (int(i)*2654435761) % 2**32
    if b["kind"] not in (0, 1) or "miejsce" in b or "grid" in b or (h >> 8) % 100 >= 36: continue
    c, s = math.cos(b["a"]), math.sin(b["a"]); E = lambda x, y, z: (round(((x*c-y*s)-(x*s+y*c))*8.660254), round((((x*c-y*s)+(x*s+y*c))*.5-z)*10))
    P = [q for q in b["parts"][:len(b["parts"])-b.get("dorm", 0)] if min(q[2], q[3]) > 1.6]; bok = lambda x, y: any(abs(x-q[0]) < q[2]-.1 and abs(y-q[1]) < q[3]-.1 for q in P); L = []
    for q in sorted(P, key=lambda q: -q[2]*q[3])[:2]:
        x, y, a, d, n = q[:5]; f = height(n, q[5], a, d); ov = .5
        if n == "flat" or n[0] == "s": continue
        for sx, sy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if (sx*c-sy*s)+(sx*s+sy*c) < .1: continue          # tylko sciany widoczne z kamery
            dl, gl = (d, a) if sx else (a, d); wx, wy = x+sx*(gl+ov+.1), y+sy*(gl+ov+.1)
            if bok(x+sx*(gl+.8), y+sy*(gl+.8)): continue
            # Domy w zwartej zabudowie: sznur nie moze wchodzic w sasiada.
            kr = [(wx, y-d), (wx, y+d)] if sx else [(x-a, wy), (x+a, wy)]; lin = LineString([(b["o"][0]+u*c-v*s, b["o"][1]+u*s+v*c) for u, v in kr])
            if any(OB[k][0] != i for k in T.query(lin.buffer(.3), predicate="intersects")): continue
            szczyt = n in ("gx", "mx") and sx or n in ("gy", "my") and sy
            if szczyt:
                p = lambda t: (wx, y+t*(d+ov), f(sx*a, t*(d+ov))-.1) if sx else (x+t*(a+ov), wy, f(t*(a+ov), sy*d)-.1)
                for u, v in ((-1, 0), (0, 1)): L += [*E(*p(u)), *E(*p(v))]
            else:
                z = f(sx*(gl+ov), sy*(gl+ov))-.22
                if z < 1.9: continue
                u = ((wx, y-d-ov), (wx, y+d+ov)) if sx else ((x-a-ov, wy), (x+a+ov, wy)); L += [*E(*u[0], z), *E(*u[1], z)]
    if L: O[i] = [(h >> 20) % 10, *L]
raw = json.dumps(O, separators=(",", ":")).encode(); open(sys.argv[2], "wb").write(gzip.compress(raw, 9, mtime=0)); print("domow", len(O), "odcinkow", sum(len(v)//4 for v in O.values()), os.path.getsize(sys.argv[2]))
