#!/usr/bin/env python3
"""Szuka pustych dzialek, na ktorych w grze moga stanac nowe domy.

Uzycie: lots.py <kafle mapy> <data/map/lots.bin> <domy do renderu.json>
Wynik (JSON gzip): [[id, x dm, y dm, dzialka, region, kolor dachu, [obrys dm], [podjazd dm], rodzaj, grupa]...].
Rodzaj: 0 dom, 1 blok. Grupa: 0 albo numer osiedla (domy z ta sama grupa buduja sie razem).
Kazda dzialka ma trzy obrazki: id (gotowy dom), id+1 (fundamenty), id+2 (mury). Numer wynika z polozenia,
a dzialki z poprzedniego pliku zostaja na swoich miejscach, zeby zapisy graczy pasowaly.
"""
import gzip, json, math, os, random, sys
import numpy as np
from shapely.geometry import Polygon, LineString, Point, box
from shapely.affinity import rotate, translate
from shapely.ops import unary_union
from shapely.strtree import STRtree
SRC, OUT, HOUSES = sys.argv[1:4]
PER_REGION, GAP = 40, 110
RW = [9, 8, 7, 5.6, 3.6, 2.6, 3.2]
pts = lambda a: [(a[i]/10, a[i+1]/10) for i in range(0, len(a), 2)]
DESIGNS = [
    [[0, 0, 6.6, 4.1, 'gx', [7.7, 3.4, 3.4, 0], 0]],
    [[-1.6, 0, 5.3, 4.5, 'gx', [7.8, 3.6, 3.6, 0], 0], [5.4, .9, 1.9, 3.3, 'flat', [3.1], 0]],
    [[0, 0, 5.0, 4.8, 'hip', [8.2, 6.0, 4.5], 0]],
    [[0, 0, 7.4, 5.0, 'hip', [5.7, 2.9, 5.0], 0]],
    [[0, -.6, 6.2, 4.2, 'gx', [7.8, 3.5, 3.5, 0], 0], [1.8, 1.6, 2.3, 3.4, 'gy', [6.9, 3.5, 3.5, 0], 0]],
    [[-1.4, 0, 4.6, 4.5, 'flat', [6.3], 0], [5.0, .6, 2.2, 3.6, 'flat', [3.3], 0]],
    [[-3.0, -.6, 3.3, 5.8, 'gy', [7.2, 3.3, 3.3, 0], 0], [3.2, 1.0, 3.2, 4.2, 'gy', [6.2, 3.2, 3.2, 0], 0]],
    [[1.6, 0, 5.2, 4.7, 'hip', [7.9, 5.8, 4.7], 0], [-5.2, .8, 1.9, 3.4, 'flat', [3.1], 0]],
]
COLORS = [0x3a3f45, 0x4a4f55, 0x2f3338, 0x55504c, 0x6e3d30, 0x434a52]
W = json.loads(gzip.open(os.path.join(SRC, "../world.bin")).read()); CH = W["chunk"]/10
REG = [unary_union([Polygon(pts(q)).buffer(0) for q in r["polys"]]) for r in W["regions"]]
B, R, WET, POLE, YARD, TREES, PAR = [], [], [], [], [], [], {}
seen = set()
for f in sorted(os.listdir(SRC)):
    d = json.loads(gzip.open(f"{SRC}/{f}").read())
    for b in d["b"]:
        if len(b[4]) >= 6 and b[0] not in seen: seen.add(b[0]); B.append((b[1], Polygon(pts(b[4])).buffer(0)))
    R += [(r[0], LineString(pts(r[1]))) for r in d["r"] if len(r[1]) >= 4]
    WET += [Polygon(pts(a[1])).buffer(4) for a in d["a"] if a[0] in (0, 2, 5) and len(a[1]) >= 6]+[LineString(pts(w[1])).buffer(w[0]*.05+7) for w in d["w"] if len(w[1]) >= 4]
    POLE += [Point(d["s"][i]/10, d["s"][i+1]/10) for i in range(0, len(d["s"]), 3)]
    YARD += [Polygon(pts(v[1:])).buffer(0) for v in d.get("v", []) if len(v) >= 7]
    TREES += [Point(d["t"][i]/10, d["t"][i+1]/10) for i in range(0, len(d["t"]), 3)]
    for p in d["p"]:
        if not int(p[1]) & 2 and len(p[3]) >= 6 and int(p[1]) & 1: PAR[p[0]] = Polygon(pts(p[3])).buffer(0)
BT, RT, WT, PT, YT, TT = STRtree([b for _, b in B]), STRtree([l for _, l in R]), STRtree(WET), STRtree(POLE), STRtree(YARD), STRtree(TREES)
old = json.loads(gzip.open(OUT).read()) if os.path.exists(OUT) else []
D = json.load(open(HOUSES)) if os.path.exists(HOUSES) and old else {}
found = [[] for _ in REG]
for pid in sorted(PAR):
    P = PAR[pid]
    if P.geom_type != "Polygon" or not 450 < P.area < 9000 or len(BT.query(P, "intersects")): continue
    inner = P.buffer(-3.2)
    if inner.is_empty or inner.area < 160: continue
    rnd = random.Random(pid); c = P.representative_point()
    reg = next((i for i, q in enumerate(REG) if q.contains(P)), -1)
    if reg < 0: continue
    near = [i for i in RT.query(P, "dwithin", 7) if R[i][0] <= 4]
    if not near or not any(B[i][0] == 0 for i in BT.query(c, "dwithin", 75)): continue
    road = min((R[i] for i in near), key=lambda r: r[1].distance(P)); line = road[1]; half = RW[road[0]]/2
    k = rnd.randrange(len(DESIGNS)); dom = DESIGNS[k]; flip = rnd.random() < .5
    if flip: dom = [[-q[0], *q[1:4], q[4], ([q[5][0], q[5][2], q[5][1], q[5][3]] if q[4] == 'gy' else q[5]), 0] for q in dom]
    foot = unary_union([box(q[0]-q[2], q[1]-q[3], q[0]+q[2], q[1]+q[3]) for q in dom])
    best = None; b = inner.bounds
    for _ in range(70):
        o = Point(rnd.uniform(b[0], b[2]), rnd.uniform(b[1], b[3]))
        if not inner.contains(o): continue
        s = line.project(o); n = line.interpolate(s); a, z = line.interpolate(max(0, s-4)), line.interpolate(min(line.length, s+4)); dist = o.distance(n)
        if not half+9 < dist < half+34: continue
        ang = math.atan2(z.y-a.y, z.x-a.x)
        # Przod domu (+y) patrzy na droge.
        if (n.x-o.x)*-math.sin(ang)+(n.y-o.y)*math.cos(ang) < 0: ang += math.pi
        g = translate(rotate(foot, math.degrees(ang), origin=(0, 0)), o.x, o.y)
        if not inner.contains(g) or len(WT.query(g, "intersects")) or len(PT.query(g, "dwithin", 4)) or len(YT.query(g.buffer(1), "intersects")): continue
        way = LineString([o, n]).buffer(1.7, cap_style=2).difference(g)
        way = way if way.geom_type == "Polygon" else max(way.geoms, key=lambda q: q.area)
        if len(TT.query(g.buffer(2), "contains")) > 2 or len(PT.query(way, "intersects")): continue
        sc = abs(dist-half-14)+3*len(TT.query(g.buffer(4), "contains"))
        if best is None or sc < best[0]: best = (sc, o, ang, g, way)
    if best: found[reg].append((best, pid, reg, dom, rnd.choice(COLORS), rnd.random()))
out, keep = list(old), [Point(q[1]/10, q[2]/10) for q in old]
for reg, L in enumerate(found):
    n = sum(q[4] == reg for q in out); L.sort(key=lambda t: t[5]); free = len(L)
    for (sc, o, ang, g, way), pid, _, dom, col, _ in L:
        if n >= PER_REGION or any(o.distance(q) < GAP for q in keep): continue
        i = 98000000000+int(o.x/2)*100000+int(o.y/2)*10; keep.append(o); n += 1
        out.append([i, round(o.x*10), round(o.y*10), pid, reg, col, [round(v*10) for p in list(g.simplify(.05).exterior.coords)[:-1] for v in p], [round(v*10) for p in list(way.exterior.coords)[:-1] for v in p]])
        base = {"o": [round(o.x, 2), round(o.y, 2)], "a": round(ang, 4), "kind": 0, "floors": 1, "extra": [], "n": 0, "dorm": 0, "e": 0, "r": reg, "kafel": "%d_%d" % (o.x//CH, o.y//CH)}
        D[str(i)] = {**base, "h": max(q[5][0] for q in dom), "parts": dom}
        ex = max(max(abs(q[0])+q[2], abs(q[1])+q[3]) for q in dom)+2.6
        for e in (1, 2): D[str(i+e)] = {**base, "miejsce": "budowa%d" % (e-1), "dom": dom, "nr": i % 997, "h": 8, "parts": [[0, 0, ex, ex, "flat", [1], 0]]}
    print(W["regions"][reg]["name"], "kandydatow", free, "wybranych", n)
# --- osiedla (4-5 takich samych domow przy drodze) i bloki ---
ESTATES, BLOCKS = 6, {0: 3, 5: 4, 6: 3, 7: 4, 8: 4}
PT_ = list(PAR.items()); PP = STRtree([p for _, p in PT_])
ESTATE_HOUSES = [0, 1, 2, 5]
BLOCK = [[0, 0, 12.0, 5.6, "flat", [11.6], 0]]
prep_reg = [q.buffer(-6) for q in REG]


def parcel_of(p):
    for i in PP.query(p, "within"):
        if PT_[i][1].area > 300: return PT_[i][0]
    return None


def free_spot(g, gap):
    return not (len(BT.query(g, "dwithin", 6)) or len(WT.query(g, "intersects")) or len(PT.query(g, "dwithin", 4)) or len(YT.query(g.buffer(1), "intersects")) or len(RT.query(g, "dwithin", 6))
                or len(TT.query(g.buffer(2), "contains")) > 3 or any(g.distance(q) < gap for q in keep))


def put(o, ang, dom, line, w=1.7):
    foot = unary_union([box(q[0]-q[2], q[1]-q[3], q[0]+q[2], q[1]+q[3]) for q in dom]); g = translate(rotate(foot, math.degrees(ang), origin=(0, 0)), o.x, o.y)
    way = LineString([o, line.interpolate(line.project(o))]).buffer(w, cap_style=2).difference(g); way = way if way.geom_type == "Polygon" else max(way.geoms, key=lambda q: q.area)
    return g, way


def emit(o, ang, g, way, pid, reg, col, dom, kind, floors, group):
    i = 98000000000+int(o.x/2)*100000+int(o.y/2)*10; group = i if group < 0 else group
    out.append([i, round(o.x*10), round(o.y*10), pid, reg, col, [round(v*10) for p in list(g.simplify(.05).exterior.coords)[:-1] for v in p], [round(v*10) for p in list(way.exterior.coords)[:-1] for v in p], kind, group])
    base = {"o": [round(o.x, 2), round(o.y, 2)], "a": round(ang, 4), "kind": kind, "floors": floors, "extra": [], "n": 0, "dorm": 0, "e": 0, "r": reg, "kafel": "%d_%d" % (o.x//CH, o.y//CH)}
    D[str(i)] = {**base, "h": max(q[5][0] for q in dom), "parts": dom}; ex = max(max(abs(q[0])+q[2], abs(q[1])+q[3]) for q in dom)+2.6
    for e in (1, 2): D[str(i+e)] = {**base, "miejsce": "budowa%d" % (e-1), "dom": dom, "nr": i % 997, "h": 8 if kind == 0 else 13, "parts": [[0, 0, ex, ex, "flat", [1], 0]]}
    return i


if not any(len(q) > 9 and (q[8] or q[9]) for q in out):
    out = [q if len(q) > 9 else q+[0, 0] for q in out]; rnd = random.Random(77); keep = [Point(q[1]/10, q[2]/10).buffer(14) for q in out]
    segs = [(r[0], r[1]) for r in R if r[0] <= 4 and r[1].length > 40]; rnd.shuffle(segs); have, blocks = [0]*len(REG), [0]*len(REG)
    for cls, line in segs:
        reg = next((i for i, q in enumerate(prep_reg) if q.contains(line.centroid)), -1)
        if reg < 0: continue
        for side in (1, -1):
            for t in range(3):
                s0 = rnd.uniform(0, line.length); a, z = line.interpolate(max(0, s0-6)), line.interpolate(min(line.length, s0+6)); L = a.distance(z)
                if L < 4: continue
                dx, dy = (z.x-a.x)/L, (z.y-a.y)/L; nx, ny = -dy*side, dx*side; c = line.interpolate(s0); half = RW[cls]/2; ang = math.atan2(dy, dx)
                if nx*-math.sin(ang)+ny*math.cos(ang) > 0: ang += math.pi    # przod (+y) do drogi
                if blocks[reg] < BLOCKS.get(reg, 0) and t == 0:
                    o = Point(c.x+nx*(half+17), c.y+ny*(half+17)); g, way = put(o, ang, BLOCK, line, 2.6); pid = parcel_of(o)
                    if pid and REG[reg].contains(g) and len(BT.query(o, "dwithin", 70)) > 4 and free_spot(g.buffer(4), 26) and parcel_of(g.centroid) and not len(PT.query(way, "intersects")) and all(o.distance(Point(q[1]/10, q[2]/10)) > 300 for q in out if q[8]):
                        emit(o, ang, g, way, pid, reg, 0x7a8087, BLOCK, 1, 4, 0); keep.append(g); blocks[reg] += 1; continue
                if have[reg] >= ESTATES: continue
                n = rnd.choice((4, 5, 5)); k = rnd.choice(ESTATE_HOUSES); wd = max(abs(q[0])+q[2] for q in DESIGNS[k])*2+7.5; H = []
                for j in range(n):
                    u = (j-(n-1)/2)*wd; o = Point(c.x+dx*u+nx*(half+15), c.y+dy*u+ny*(half+15)); m = line.interpolate(line.project(o)); far = o.distance(m)
                    if not half+10 < far < half+24: break
                    dom = DESIGNS[k] if j % 2 == 0 else [[-q[0], *q[1:]] for q in DESIGNS[k]]
                    g, way = put(o, ang, dom, line); pid = parcel_of(o)
                    if not pid or not REG[reg].contains(g) or not free_spot(g, 22) or len(PT.query(way, "intersects")): break
                    H.append((o, g, way, pid, dom))
                if len(H) < n or not any(B[i][0] == 0 for i in BT.query(c, "dwithin", 140)): continue
                col = rnd.choice(COLORS); grp = -1
                for o, g, way, pid, dom in H: i = emit(o, ang, g, way, pid, reg, col, dom, 0, 1, grp); grp = i if grp < 0 else grp
                keep += [h[1] for h in H]; have[reg] += 1
    print("osiedla", have, "bloki", blocks)
open(OUT, "wb").write(gzip.compress(json.dumps(out, separators=(",", ":")).encode(), 9, mtime=0)); json.dump(D, open(HOUSES, "w"))
print("razem", len(out))
