#!/usr/bin/env python3
"""Otoczenie domow i slupy w Skolyszynie. Uruchamiac po tools/build_map.py.

Uzycie: detail_sk.py <kafle zrodlowe> <kafle wynikowe> [kafel_x kafel_y ...]
Wymaga ortofotomap (.tif) i modulow /tmp/orto.py, /tmp/pav.py -> tools/orto.py, tools/paving.py.

Dopisuje do kafli:
  "v": [[klasa, obrys dm...]]  nawierzchnie: 0 asfalt, 1 kostka, 2 zwir, 3 bieznia, 4 kort czerwony, 5 boisko zielone,
                               6 piasek, 7 murawa, 8 murawa ciemniejsza, 9 niebieska
  "l": [[polowa szerokosci dm, punkty]]  biale linie boisk
  "f": [[styl, punkty dm]]     ogrodzenia: 0 siatka, 1 sztachety, 2 zywoplot, 3 murek ze slupkami, 4 panele
  "g": [[rodzaj, obrys dm]]    ogrodki: 0 warzywnik, 1 kwiaty
i usuwa zdublowane slupy.
"""
import gzip, json, math, os, random, sys
import numpy as np, cv2
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from shapely.geometry import Polygon, LineString, Point, MultiPolygon, box
from shapely.ops import unary_union, linemerge
from shapely.affinity import rotate, translate
from shapely.strtree import STRtree
import paving as PV

SRC, DST = sys.argv[1:3]
CH = 512
only = [tuple(map(int, sys.argv[i:i+2])) for i in range(3, len(sys.argv)-1, 2)]
WORLD = json.loads(gzip.open(os.path.join(DST, "../world.bin")).read())
# Obszary do opracowania: zmienna REGIONY, np. "0,1" (Skolyszyn i Slawecin).
REG = unary_union([Polygon(PV.pts(q)).buffer(0) for i in map(int, os.environ.get("REGIONY", "0").split(",")) for q in WORLD["regions"][i]["polys"]])
sq = lambda x0, y0, x1, y1: [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def polys(g):
    return [] if g.is_empty else [g] if g.geom_type == "Polygon" else [p for q in getattr(g, "geoms", []) for p in polys(q)]


def lines(g):
    return [] if g.is_empty else [g] if g.geom_type == "LineString" else [p for q in getattr(g, "geoms", []) for p in lines(q)]


def solid(p):
    """Dzieli wielokat z dziurami na kawalki bez dziur."""
    if not p.interiors:
        return [p]
    c = Polygon(p.interiors[0]).centroid
    b = p.bounds
    cut = (box(b[0]-1, b[1]-1, c.x, b[3]+1), box(c.x, b[1]-1, b[2]+1, b[3]+1)) if b[2]-b[0] > b[3]-b[1] else (box(b[0]-1, b[1]-1, b[2]+1, c.y), box(b[0]-1, c.y, b[2]+1, b[3]+1))
    return [s for h in cut for q in polys(p.intersection(h)) if q.area > .3 for s in solid(q)]


# ---------- stadion i place zabaw (polozenie z ortofotomapy) ----------
def chaikin(p, n=3):
    for _ in range(n):
        p = [q for a, b in zip(p, p[1:]+p[:1]) for q in ((a[0]*.75+b[0]*.25, a[1]*.75+b[1]*.25), (a[0]*.25+b[0]*.75, a[1]*.25+b[1]*.75))]
    return p


px = lambda a: [(2270+x/5, 2260+y/5) for x, y in a]
TRACK = chaikin(px([(505, 205), (560, 195), (610, 205), (660, 235), (690, 275), (705, 320), (740, 440), (775, 580), (810, 690), (828, 760), (825, 815), (795, 870), (740, 910), (680, 930), (610, 937), (545, 915), (500, 880), (470, 820), (440, 700), (418, 590), (395, 480), (365, 390), (358, 340), (370, 290), (410, 245), (455, 220)]))
C0, A0 = (2389.3, 2372.4), -.245
S = lambda x, y: (C0[0]+x*math.cos(A0)-y*math.sin(A0), C0[1]+x*math.sin(A0)+y*math.cos(A0))
HX, HY = 31.5, 50.0
ZONES, WHITE, HEDGE = [], [], []
oval = Polygon(TRACK)
ZONES.append((7, oval))
for i in range(5):
    y = -HY+20*i
    ZONES.append((8, Polygon([S(*p) for p in sq(-HX, y, HX, y+10)])))
ring = Polygon(TRACK).buffer(2.4).difference(Polygon(TRACK).buffer(-2.4))
ZONES += [(3, ring), (6, Polygon(px([(600, 812), (715, 800), (720, 885), (616, 897)]))), (4, Polygon(px([(222, 262), (302, 255), (317, 418), (232, 422)]))),
          (5, Polygon(px([(280, 745), (425, 705), (490, 905), (338, 960)])))]
W = lambda pts, w=.8: WHITE.append((w, [S(*p) for p in pts]))
W(sq(-HX, -HY, HX, HY)+[(-HX, -HY)]); W([(-HX, 0), (HX, 0)])
W([(9.15*math.cos(t/24*math.tau), 9.15*math.sin(t/24*math.tau)) for t in range(25)])
for q in (-1, 1):
    W([(-20, q*HY), (-20, q*(HY-16.5)), (20, q*(HY-16.5)), (20, q*HY)]); W([(-9.2, q*HY), (-9.2, q*(HY-5.5)), (9.2, q*(HY-5.5)), (9.2, q*HY)])
    W([(9.15*math.sin(t/8*1.85-.925), q*(HY-11-9.15*math.cos(t/8*1.85-.925))) for t in range(9)])


def court(corners, parts):
    a, b, c, d = map(np.array, corners)
    f = lambda u, v: tuple((a*(1-u)+b*u)*(1-v)+(d*(1-u)+c*u)*v)
    for p in parts:
        WHITE.append((.6, [f(*q) for q in p]))


court(px([(222, 262), (302, 255), (317, 418), (232, 422)]), [[(.18, .13), (.82, .13), (.82, .87), (.18, .87), (.18, .13)], [(.27, .13), (.27, .87)], [(.73, .13), (.73, .87)], [(.18, .5), (.82, .5)], [(.27, .32), (.73, .32)], [(.27, .68), (.73, .68)], [(.5, .32), (.5, .68)]])
court(px([(280, 745), (425, 705), (490, 905), (338, 960)]), [[(.06, .05), (.94, .05), (.94, .95), (.06, .95), (.06, .05)], [(.06, .5), (.94, .5)], [(.3, .05), (.3, .2), (.7, .2), (.7, .05)], [(.3, .95), (.3, .8), (.7, .8), (.7, .95)]])
HEDGE += [LineString(px([(700, 175), (735, 320), (775, 480), (815, 640), (850, 750), (882, 845)])), LineString(px([(470, 186), (580, 160), (685, 135)])), LineString(px([(805, 890), (870, 855)]))]
ZONES += [(4, Polygon([(2280.5, 2180), (2308, 2182), (2303.5, 2194.5), (2284, 2192.3), (2283, 2195), (2275.5, 2194), (2277, 2190.5), (2280, 2190)])), (6, Polygon([(2390, 2191), (2412, 2192.7), (2410, 2209), (2388, 2206)])),
          (4, Polygon([(2372, 2192), (2374.6, 2192.3), (2373, 2207), (2370.4, 2206.7)])), (4, Polygon([(2378, 2192.6), (2380.6, 2193), (2379, 2207.6), (2376.4, 2207.3)])), (9, Polygon([(2374, 2214.3), (2378, 2214.8), (2377.6, 2219.6), (2373.6, 2219)])),
          (9, Polygon([(2736.2+10, 2307.2), (2752.2, 2309), (2751.3, 2312.3), (2745.4, 2310.6)])), (6, Polygon(Point(2507, 2546.5).buffer(8.5).exterior.coords))]
ZONE_ALL = unary_union([z for _, z in ZONES])
# Nowe "budynki" z obrazkow: trybuna, bramki, przyrzady na placach zabaw.
EXTRA = [(99000001, 2351.7, 2383.8, -.24, 3.6, 14.5, 0xc9474f), (99000010, 2571, 1984.3, .09, 1.9, 2.3, 0x3a4047)]+[(i, x, y, a, 1.4, 1.0, 0xffffff) for i, x, y, a in
         ((99000002, 2375.6, 2322.8, 0), (99000003, 2401.9, 2420.6, 0), (99000004, 2283, 2185, 0), (99000005, 2299, 2184, 0), (99000006, 2395, 2203, 0), (99000007, 2405, 2196, 0), (99000008, 2509, 2549, 0), (99000009, 2505.5, 2543, 0))]
# Kolory dachow waznych miejsc ze zdjec (kosciol, remiza, policja, szkola, kaplica...).
ROOF = {372317852: 0x363c43, 372318620: 0x7a4540, 405660917: 0x5d6b78, 239530769: 0xa9afb4, 405659441: 0x5b626c, 1540855439: 0x5b626c, 372327455: 0x8f5a55, 372327664: 0x84525a, 906576764: 0x59616a, 313584590: 0x6d5a50, 372327654: 0x98503f}


def thin(P, near):
    """near: promien laczenia. Kolejnosc nie zalezy od kafla, wiec sasiednie kafle daja ten sam wynik."""
    P = sorted(set(P), key=lambda p: (-p[2], p[0], p[1]))
    T = STRtree([Point(p[:2]) for p in P]); dead = set(); keep = []
    # Grupy slupow stojacych blizej niz near.
    par = list(range(len(P)))
    def root(i):
        while par[i] != i: par[i] = par[par[i]]; i = par[i]
        return i
    for i, p in enumerate(P):
        for j in T.query(Point(p[:2]).buffer(near)):
            if j > i and math.dist(p[:2], P[j][:2]) < near: par[root(i)] = root(int(j))
    G = {}
    for i in range(len(P)): G.setdefault(root(i), []).append(P[i])
    for g in G.values():
        while g:
            # Srodek najwiekszego skupienia zostaje, reszta w zasiegu znika.
            best = max(g, key=lambda p: (p[2], sum(math.dist(p[:2], q[:2]) < near for q in g), -sum(min(near, math.dist(p[:2], q[:2])) for q in g), p[0], p[1]))
            keep.append(best); g = [q for q in g if math.dist(q[:2], best[:2]) >= near]
    return keep


def one(cx, cy, keep):
    d = json.loads(gzip.open(f"{SRC}/{cx}_{cy}.bin").read()); X, Y = cx*CH, cy*CH; B = box(X, Y, X+CH, Y+CH); rnd = random.Random(cx*1000+cy)
    a, h, rd_, bl, ox, oy, f = PV.paving(X, Y, CH); PXM = .25
    D = PV.chunkset(X-60, Y-60, X+CH+60, Y+CH+60)
    # --- nawierzchnie ---
    k = np.ones((7, 7), np.uint8); lab_all = cv2.morphologyEx(h, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9)))
    n, lab, st, _ = cv2.connectedComponentsWithStats(lab_all); m = np.zeros_like(h); nearhouse = cv2.dilate(bl, np.ones((13, 13), np.uint8)) > 0; nearroad = cv2.dilate(rd_, np.ones((9, 9), np.uint8)) > 0
    tn = np.bincount(lab[nearhouse], minlength=n); tr = np.bincount(lab[nearroad], minlength=n)
    for i in range(1, n):
        if st[i, 4]*PXM**2 > 14 and (tn[i] or tr[i] and st[i, 4]*PXM**2 > 40): m[lab == i] = 255
    grow = cv2.dilate(m, k); m = np.where((rd_ > 0) & (grow > 0) | (bl > 0) & (grow > 0), 255, m).astype(np.uint8)
    m = cv2.GaussianBlur(m, (9, 9), 0); m = (m > 127).astype(np.uint8)
    cs, hi = cv2.findContours(m, cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE); pv = []; cen = []
    for i, c in enumerate(cs):
        if hi[0][i][3] >= 0 or len(c) < 8: continue
        holes = []; j = hi[0][i][2]
        while j >= 0:
            if len(cs[j]) >= 8 and cv2.contourArea(cs[j])*PXM**2 > 9: holes.append(cs[j][:, 0]*PXM+[ox, oy]+PXM/2)
            j = hi[0][j][0]
        p = Polygon(c[:, 0]*PXM+[ox, oy]+PXM/2, holes).buffer(0).simplify(.4)
        t = np.zeros(m.shape, np.uint8); x, y, w, hh = cv2.boundingRect(c); sub = m[y:y+hh, x:x+w] > 0; col = f[y:y+hh, x:x+w][sub]; md = np.median(col, 0); lum = md.mean(); warm = (md[0]-md[2])/(md.sum()+1)
        kl = 2 if warm > .035 else 1 if lum > 168 else 0
        for q in polys(p.difference(ZONE_ALL).intersection(B)):
            if q.area > 5: pv += [(kl, s) for s in solid(q)]; cen.append(q)
    PAVE = unary_union(cen) if cen else Polygon()
    V = [[kl]+dm(q) for kl, q in pv]
    for kl, z in ZONES:
        for q in polys(z.intersection(B)): V += [[kl]+dm(s) for s in solid(q)]
    L = [[max(1, round(w*1.5))]+[round(v*10) for p in g.coords for v in p] for w, pp in WHITE for g in lines(LineString(pp).intersection(B))]
    # --- ogrodzenia i ogrodki ---
    bd = {}; 
    for e in D:
        for b in e["b"]:
            if len(b[4]) >= 6: bd[b[0]] = (b[1], Polygon(PV.pts(b[4])).buffer(0))
    BT = list(bd.values()); T = STRtree([p for _, p in BT]); ALLB = unary_union([p.buffer(1.0) for _, p in BT if p.distance(B) < 40]) if BT else Polygon()
    RO = unary_union([LineString(PV.pts(r[1])).buffer(PV.RW[r[0]]/2+(1.4 if r[0] <= 3 else .5)) for e in D for r in e["r"] if len(r[1]) >= 4] or [Polygon()])
    WA = unary_union([Polygon(PV.pts(q[1])).buffer(0) for e in D for q in e["a"] if q[0] == 5 and len(q[1]) >= 6]+[LineString(PV.pts(w[1])).buffer(w[0]*.05+.8) for e in D for w in e["w"] if len(w[1]) >= 4] or [Polygon()])
    parcels = {}
    for e in D:
        for p in e["p"]:
            if not int(p[1]) & 2 and len(p[3]) >= 6: parcels[p[0]] = Polygon(PV.pts(p[3])).buffer(0)
    seen = []; F = []; GA = []; trees = np.array([(e["t"][i]/10, e["t"][i+1]/10) for e in D for i in range(0, len(e["t"]), 3)] or [(0, 0)])
    lum = f.sum(2)/3; exg = (2*f[..., 1]-f[..., 0]-f[..., 2])/(f.sum(2)+1)
    for pid in sorted(parcels):
        P = parcels[pid]
        if P.is_empty or P.area < 180 or not P.intersects(B): continue
        ins = [(BT[i][0], BT[i][1]) for i in T.query(P) if P.contains(BT[i][1].centroid)]; hs = [q for kd, q in ins if kd == 0]
        if not hs: continue
        r = random.Random(str(pid)); 
        if r.random() < .12: continue
        zone = unary_union([q.buffer(24, join_style=2) for q in hs]); yard = P.intersection(zone.envelope if P.area > 2600 else P.buffer(1))
        big = max(polys(yard), key=lambda q: q.area, default=None)
        if big is None: continue
        rim = LineString(big.buffer(-.25).exterior.coords) if big.buffer(-.25).geom_type == "Polygon" and not big.buffer(-.25).is_empty else None
        if rim is None: continue
        # Tylko wzdluz granicy dzialki, nie w poprzek pola.
        g = rim.intersection(P.exterior.buffer(.6)).difference(ALLB).difference(PAVE.buffer(.4)).difference(RO).difference(WA.buffer(.6)).difference(ZONE_ALL)
        # Sasiad postawil juz plot na tej granicy.
        if seen:
            cand = [s for s in seen if s.distance(g) < 1.2]
            if cand: g = g.difference(unary_union(cand).buffer(1.2))
        style = r.choices((0, 1, 3, 4), (4, 2, 2, 4))[0]
        g = linemerge(g) if g.geom_type == "MultiLineString" else g
        for q in lines(g):
            if q.length < 2.5: continue
            q = q.simplify(.25); seen.append(q)
            if not B.contains(Point(q.interpolate(.5, normalized=True))): continue
            s = np.array([q.interpolate(t).coords[0] for t in np.arange(.5, q.length, 1)]); ix = np.clip(((s-[ox, oy])/PXM).astype(int), 0, f.shape[0]-1)
            green = ((lum[ix[:, 1], ix[:, 0]] < 105) & (exg[ix[:, 1], ix[:, 0]] > .05)).mean()
            F.append([2 if green > .6 and q.length < 60 else style]+[round(v*10) for p in q.coords for v in p])
        # Ogrodek: warzywnik z tylu i kwiaty przy domu.
        hh = max(hs, key=lambda q: q.area); free = big.buffer(-1.5).difference(ALLB.buffer(.8)).difference(PAVE.buffer(.6)).difference(RO)
        rr = hh.minimum_rotated_rectangle; c = list(rr.exterior.coords); ang = math.degrees(math.atan2(c[1][1]-c[0][1], c[1][0]-c[0][0]))
        for kind_, (w, l), pr in ((0, (r.uniform(4, 7), r.uniform(5, 9)), .4), (1, (1.3, r.uniform(3.5, 6)), .55), (1, (1.2, r.uniform(2.5, 5)), .35)):
            if r.random() > pr: continue
            for _ in range(24):
                dd = r.uniform(9, 24) if kind_ == 0 else r.uniform(5, 13); t = r.uniform(0, math.tau); o = hh.centroid
                q = translate(rotate(box(-w/2, -l/2, w/2, l/2), ang+r.choice((0, 90))), o.x+dd*math.cos(t), o.y+dd*math.sin(t))
                qc = q.centroid
                if free.contains(q) and B.contains(q) and (np.hypot(trees[:, 0]-qc.x, trees[:, 1]-qc.y) > (4.5 if kind_ == 0 else 2.6)).all():
                    GA.append([kind_]+dm(q)); free = free.difference(q.buffer(1)); break
    for z in HEDGE:
        for q in lines(z.intersection(B)): F.append([2]+[round(v*10) for p in q.coords for v in p])
    # --- zapis ---
    d["v"], d["l"], d["f"], d["g"] = V, L, F, GA
    bigz = unary_union([oval.buffer(3)]+[z for kk, z in ZONES if kk in (4, 5, 6)]); t = d["t"]
    d["t"] = [v for i in range(0, len(t), 3) if not bigz.contains(Point(t[i]/10, t[i+1]/10)) for v in t[i:i+3]]
    d["a"] = [q for q in d["a"] if not (q[0] == 8 and len(q[1]) >= 6 and Polygon(PV.pts(q[1])).buffer(0).intersects(oval.buffer(-5)))]
    for i, x, y, an, u, v, col in EXTRA:
        if B.contains(Point(x, y)):
            q = [(x+p*math.cos(an)-w*math.sin(an), y+p*math.sin(an)+w*math.cos(an)) for p, w in sq(-u, -v, u, v)]
            d["b"].append([i, -1, 1, [], [round(c*10) for p in q for c in p], col])
    for b in d["b"]:
        if len(b) > 5 and b[5] >= 0 and not 99000000 <= b[0] < 100000000: b[5] = clean_color(b[5])
    for b in d["b"]:
        if b[0] in ROOF: b[5:] = [ROOF[b[0]]]
        elif b[0] in NEW and len(b) > 5 and b[5] >= 0 and (b[5] >> 8 & 255) >= (b[5] >> 16) and (b[5] >> 8 & 255) > (b[5] & 255)+12:
            b[5] = (0x5c636b, 0x8a4b3c, 0x7d848a)[b[0] % 3]   # na zdjeciu jest jeszcze trawa, bo dom stanal pozniej
    # Dzialki z domem to trawnik, a nie pole uprawne (bit 4).
    for p in d["p"]:
        if int(p[1]) == 1 and len(p[3]) >= 6:
            q = Polygon(PV.pts(p[3])).buffer(0)
            if q.area < 15000 and any(BT[i][0] >= 0 and q.contains(BT[i][1].centroid) for i in T.query(q)) or q.area < 7000 and any(BT[i][0] >= 0 and q.distance(BT[i][1]) < 12 for i in T.query(q.buffer(12))): p[1] = 5
    if keep is not None:
        d["s"] = [v for p in keep if X <= p[0] < X+CH and Y <= p[1] < Y+CH for v in (round(p[0]*10), round(p[1]*10), p[2])]
    raw = json.dumps(d, ensure_ascii=False, separators=(",", ":")).encode()
    open(f"{DST}/{cx}_{cy}.bin", "wb").write(gzip.compress(raw, 9, mtime=0))
    return len(V), len(F), len(GA), len(raw)


NEW = set(map(int, json.load(open("/home/claude/raw/nowe.json")))) if os.path.exists("/home/claude/raw/nowe.json") else set()


def clean_color(v):
    """Zdjecie lotnicze jest zamglone i sinieje w cieniach (asfalt wychodzi neutralny, a cien i dachowka niebieskawe).
    Przywraca glebie, a czerwonym i brazowym dachom odejmuje naddatek niebieskiego."""
    r, g, b = v >> 16, v >> 8 & 255, v & 255
    if r > g+1 and b > g*.82 and r > b-8: b = g*.82
    if r - g > 4: b = max(g*.72, min(b-.5*(r-g), g*.92-.1*(r-g)))
    r, g, b = (255*(q/255)**1.35 for q in (r, g, b))
    return int(r)*65536+int(g)*256+int(b)


def dm(p):
    return [round(v*10) for q in list(p.exterior.coords)[:-1] for v in q]


if __name__ == "__main__":
    names = [tuple(map(int, f[:-4].split("_"))) for f in os.listdir(SRC)]
    todo = [c for c in names if REG.intersects(box(c[0]*CH, c[1]*CH, c[0]*CH+CH, c[1]*CH+CH))]
    P = [(e["s"][i]/10, e["s"][i+1]/10, e["s"][i+2]) for c in names for e in [json.loads(gzip.open(f"{SRC}/{c[0]}_{c[1]}.bin").read())] for i in range(0, len(e["s"]), 3)]
    inside = [p for p in P if REG.contains(Point(p[:2]))]; real = thin([p for p in inside if p[2]], 6.0); T_ = STRtree([Point(p[:2]) for p in real])
    # Slupy zgadywane wzdluz drog zostaja tylko tam, gdzie w poblizu nie ma prawdziwego ani innego zgadywanego.
    keep = real+thin([p for p in inside if not p[2] and not ZONE_ALL.buffer(4).contains(Point(p[:2])) and not len(T_.query(Point(p[:2]), predicate="dwithin", distance=26))], 26.0)+[p for p in P if not REG.contains(Point(p[:2]))]
    print("kafli", len(todo), "slupow", len(inside), "->", len(keep)-len(P)+len(inside), flush=True)
    for c in sorted(only or todo):
        print(c, one(*c, keep), flush=True)
    # Kafle poza Skolyszynem dostaja tylko poprawione kolory dachow.
    for c in ([] if only else [c for c in names if c not in todo]):
        d = json.loads(gzip.open(f"{SRC}/{c[0]}_{c[1]}.bin").read())
        for b in d["b"]:
            if len(b) > 5 and b[5] >= 0: b[5] = clean_color(b[5])
        open(f"{DST}/{c[0]}_{c[1]}.bin", "wb").write(gzip.compress(json.dumps(d, ensure_ascii=False, separators=(",", ":")).encode(), 9, mtime=0))
