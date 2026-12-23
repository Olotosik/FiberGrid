#!/usr/bin/env python3
"""Przetwarza dane OpenStreetMap (osm.pkl) i EGiB (dzialki.json) na pliki gry w data/map/.

Uzycie: python3 tools/build_map.py <katalog_z_danymi_zrodlowymi>
Jednostka we wszystkich plikach wynikowych: decymetr, x rosnie na wschod, y na poludnie.
"""
import collections, gzip, json, math, os, pickle, random, sys
import numpy as np
from shapely import STRtree, make_valid
from shapely.geometry import LineString, MultiLineString, Point, Polygon, box
from shapely.ops import polygonize, unary_union

SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "map")
LON0, LAT0, LON1, LAT1 = 21.30, 49.77, 21.52, 49.715
KX = 111320.0 * math.cos(math.radians(49.7425))
KY = 111226.0
CH = 512.0
WX, WY = (LON1 - LON0) * KX, (LAT0 - LAT1) * KY
NX, NY = math.ceil(WX / CH), math.ceil(WY / CH)
WORLD = box(0, 0, WX, WY)
rnd = random.Random(38242)

REGIONS = [
    ("skolyszyn", "Skołyszyn", 0, ["180509_2.0012"]),
    ("slawecin", "Sławęcin i Siedliska", 50000, ["180509_2.0013", "180509_2.0010"]),
    ("przysieki", "Przysieki i Pusta Wola", 120000, ["180509_2.0008", "180509_2.0009"]),
    ("kunowa", "Kunowa, Lisów, Harklowa", 200000,
     ["180509_2.0005", "180509_2.0007", "180509_2.0003", "180509_2.0014", "180509_2.0011",
      "120502_5.0003", "120502_5.0004", "120502_4.0001", "120505_2.0006"]),
    ("trzcinica", "Trzcinica i Opacie", 400000,
     ["180504_2.0015", "180504_2.0011", "180509_2.0001", "180509_2.0002", "180504_2.0006",
      "180504_2.0003", "180504_2.0012", "180502_2.0003"]),
    ("jaslo_zachod", "Jasło Zachód", 1000000,
     ["180501_1.0017", "180501_1.0018", "180501_1.0019", "180501_1.0016", "180501_1.0020",
      "180501_1.0012", "180501_1.0013", "180501_1.0014"]),
    ("jaslo_centrum", "Jasło Centrum", 1500000,
     ["180501_1.0004", "180501_1.0006", "180501_1.0007", "180501_1.0008", "180501_1.0009"]),
    ("jaslo_polnoc", "Jasło Północ", 2000000,
     ["180501_1.0001", "180501_1.0002", "180501_1.0003", "180501_1.0033", "180501_1.0021",
      "180501_1.0022", "180501_1.0023", "180501_1.0005", "180504_2.0002", "180504_2.0005",
      "180504_2.0007", "180504_2.0016"]),
    ("jaslo_poludnie", "Jasło Południe", 3000000,
     ["180501_1.0010", "180501_1.0011", "180501_1.0015", "180504_2.0008", "180504_2.0013",
      "180504_2.0017", "180504_2.0019", "180504_2.0020", "180504_2.0021", "180511_2.0002",
      "180511_2.0004"]),
]
OB2REG = {o: i for i, r in enumerate(REGIONS) for o in r[3]}

N, W, R = pickle.load(open(os.path.join(SRC, "osm.pkl"), "rb"))
E = json.load(open(os.path.join(SRC, "dzialki.json"), encoding="utf-8"))


def xy(lon, lat):
    return ((lon - LON0) * KX, (LAT0 - lat) * KY)


def dm(coords):
    out = []
    for x, y in coords:
        q = (round(x * 10), round(y * 10))
        if len(out) < 2 or (out[-2], out[-1]) != q:
            out += q
    return out


def way_pts(w):
    return [xy(*N[i][:2]) for i in W[w][0] if i in N]


def polys(g):
    if g.is_empty:
        return []
    if g.geom_type == "Polygon":
        return [g]
    if hasattr(g, "geoms"):
        return [p for q in g.geoms for p in polys(q)]
    return []


def liness(g):
    if g.is_empty:
        return []
    if g.geom_type == "LineString":
        return [g]
    if hasattr(g, "geoms"):
        return [p for q in g.geoms for p in liness(q)]
    return []


def osm_areas(test):
    res = []
    for w, (n, t) in W.items():
        if len(n) > 3 and n[0] == n[-1] and test(t):
            p = way_pts(w)
            if len(p) > 3:
                res += polys(make_valid(Polygon(p)))
    for ms, t in R.values():
        if test(t):
            out = [LineString(way_pts(r)) for ty, r, ro in ms if ty == "way" and r in W and ro != "inner" and len(way_pts(r)) > 1]
            inn = [LineString(way_pts(r)) for ty, r, ro in ms if ty == "way" and r in W and ro == "inner" and len(way_pts(r)) > 1]
            if out:
                a = unary_union(list(polygonize(unary_union(out))))
                if inn:
                    a = a.difference(unary_union(list(polygonize(unary_union(inn)))))
                res += polys(a)
    return res


# ---------- dzialki ----------
print("dzialki")
parcels = []
for pid, g in E["parcels"]:
    gs = [g] if isinstance(g[0][0][0], (int, float)) else g
    for part in gs:
        try:
            p = Polygon([xy(*c) for c in part[0]])
        except ValueError:
            continue
        if not p.is_valid:
            q = polys(make_valid(p))
            if not q:
                continue
            p = max(q, key=lambda a: a.area)
        parcels.append([pid, p, OB2REG.get(pid.rsplit(".", 1)[0], -1)])
ptree = STRtree([p[1] for p in parcels])
print(len(parcels), "bez regionu:", sum(p[2] < 0 for p in parcels),
      collections.Counter(p[0].rsplit(".", 1)[0] for p in parcels if p[2] < 0))

ROADCLS = {"primary": 0, "primary_link": 0, "secondary": 1, "tertiary": 2, "tertiary_link": 2,
           "residential": 3, "unclassified": 3, "living_street": 3, "service": 4, "track": 5}
road_ways = [(w, ROADCLS[t["highway"]], n) for w, (n, t) in W.items()
             if t.get("highway") in ROADCLS and t.get("area") != "yes"]
rail = [LineString(way_pts(w)) for w, (n, t) in W.items() if t.get("railway") == "rail" and len(way_pts(w)) > 1]
rivers = [(LineString(way_pts(w)), {"river": 18, "stream": 2.5, "ditch": 1.6, "drain": 1.6}[t["waterway"]])
          for w, (n, t) in W.items() if t.get("waterway") in ("river", "stream", "ditch", "drain")
          and len(way_pts(w)) > 1 and t.get("tunnel") is None]

print("dzialki publiczne")
plen = np.zeros(len(parcels))
pubsrc = [LineString(way_pts(w)) for w, c, n in road_ways if c <= 3 and len(way_pts(w)) > 1] + rail + \
         [l for l, wd in rivers if wd > 10]
for l in pubsrc:
    for i in ptree.query(l, predicate="intersects"):
        plen[i] += parcels[i][1].intersection(l).length
public = [bool(plen[i] > 0.32 * parcels[i][1].length / 2 and plen[i] > 8) for i in range(len(parcels))]
print("publicznych:", sum(public))

print("regiony")
regpoly = []
for i in range(len(REGIONS)):
    u = unary_union([p[1].buffer(1.5, join_style=2) for p in parcels if p[2] == i]).intersection(WORLD)
    u = u.buffer(6).buffer(-6).simplify(6)
    u = unary_union([Polygon(q.exterior) for q in polys(u) if q.area > 20000])
    regpoly.append(u)
regtree = STRtree(regpoly)


def region_at(x, y):
    p = Point(x, y)
    for i in regtree.query(p):
        if regpoly[i].contains(p):
            return int(i)
    return -1


chunks = collections.defaultdict(lambda: {"a": [], "p": [], "r": [], "w": [], "b": [], "t": [], "s": []})


def cells(b):
    for cx in range(max(0, int(b[0] // CH)), min(NX - 1, int(b[2] // CH)) + 1):
        for cy in range(max(0, int(b[1] // CH)), min(NY - 1, int(b[3] // CH)) + 1):
            yield cx, cy


def cbox(cx, cy):
    return box(cx * CH, cy * CH, (cx + 1) * CH, (cy + 1) * CH)


print("tereny")
T = lambda k, *v: (lambda t: t.get(k) in v)
AREAS = [
    (0, T("landuse", "farmland")), (1, T("landuse", "orchard")), (2, T("landuse", "residential")),
    (3, T("landuse", "industrial", "commercial", "retail", "railway")),
    (4, lambda t: t.get("landuse") == "forest" or t.get("natural") == "wood"),
    (5, lambda t: t.get("natural") == "water" or t.get("waterway") == "riverbank"),
    (6, lambda t: t.get("leisure") in ("park", "pitch", "garden", "playground") or t.get("landuse") == "cemetery"),
]
forest_c, orchard_c = {}, {}
for cls, test in AREAS:
    al = osm_areas(test)
    if cls in (4, 5):
        al = polys(unary_union(al))
    for a in al:
        a = a.simplify(1.2 if cls != 4 else 2.0)
        for c in cells(a.bounds):
            for q in polys(a.intersection(cbox(*c))):
                if q.area < 30:
                    continue
                if cls == 4:
                    forest_c.setdefault(c, []).append(q)
                if cls == 1:
                    orchard_c.setdefault(c, []).append(q)
                if q.interiors:
                    # dzieli wielokat z dziurami na czesci bez dziur
                    cuts = [q]
                    done = []
                    while cuts:
                        z = cuts.pop()
                        if not z.interiors:
                            done.append(z)
                            continue
                        hx = Polygon(z.interiors[0]).centroid.x
                        b = z.bounds
                        cuts += polys(z.intersection(box(b[0] - 1, b[1] - 1, hx, b[3] + 1)))
                        cuts += polys(z.intersection(box(hx, b[1] - 1, b[2] + 1, b[3] + 1)))
                    parts = done
                else:
                    parts = [q]
                for z in parts:
                    if z.area > 20:
                        chunks[c]["a"].append([cls, dm(z.exterior.coords[:-1])])

for i, (pid, p, reg) in enumerate(parcels):
    if not p.intersects(WORLD):
        continue
    s = p.simplify(0.4)
    co = dm(s.exterior.coords[:-1])
    if len(co) < 6:
        continue
    cen = p.representative_point()
    home = (int(cen.x // CH), int(cen.y // CH))
    for c in cells(p.bounds):
        if p.intersects(cbox(*c)):
            chunks[c]["p"].append([pid, (1 if c == home else 0) | (2 if public[i] else 0), reg, co])

print("drogi i wody")
for w, c, n in road_ways:
    p = way_pts(w)
    if len(p) < 2:
        continue
    l = LineString(p).simplify(0.5)
    for q in cells(l.bounds):
        for s in liness(l.intersection(cbox(*q))):
            if s.length > 0.5:
                chunks[q]["r"].append([c, dm(s.coords)])
for l in rail:
    for q in cells(l.bounds):
        for s in liness(l.simplify(0.5).intersection(cbox(*q))):
            chunks[q]["r"].append([6, dm(s.coords)])
for l, wd in rivers:
    for q in cells(l.bounds):
        for s in liness(l.simplify(1).intersection(cbox(*q))):
            chunks[q]["w"].append([round(wd * 10), dm(s.coords)])

# ---------- budynki ----------
print("budynki")
SKIP = {"garage", "garages", "outbuilding", "construction", "farm_auxiliary", "roof", "greenhouse", "shed", "hut",
        "abandoned", "service", "no", "ruins", "barn", "chimney", "cowshed", "carport", "stable", "guardhouse",
        "transformer_tower", "chapel", "transportation"}
KIND = {"apartments": 1, "retail": 2, "commercial": 2, "office": 2, "kiosk": 2, "industrial": 3, "warehouse": 3,
        "school": 4, "kindergarten": 4, "hospital": 4, "civic": 4, "public": 4, "fire_station": 4, "police": 4,
        "train_station": 4, "church": 5}
B = []
for w, (n, t) in W.items():
    b = t.get("building")
    if not b or b == "no" or len(n) < 4 or n[0] != n[-1]:
        continue
    p = way_pts(w)
    if len(p) < 4:
        continue
    g = Polygon(p)
    if not g.is_valid:
        q = polys(make_valid(g))
        if not q:
            continue
        g = max(q, key=lambda a: a.area)
    c = g.centroid
    if g.area < 8 or not WORLD.contains(c):
        continue
    hit = ptree.query(c, predicate="within")
    pi = int(hit[0]) if len(hit) else -1
    B.append([w, g, b, t, pi])
addr_pts = STRtree([Point(xy(*n[:2])) for n in N.values() if "addr:housenumber" in n[2]])
best = {}
for i, (w, g, b, t, pi) in enumerate(B):
    if b == "yes" and pi >= 0 and (pi not in best or B[best[pi]][1].area < g.area):
        best[pi] = i
clients = []
cnt = collections.Counter()
for i, (w, g, b, t, pi) in enumerate(B):
    has = "addr:housenumber" in t or len(addr_pts.query(g, predicate="contains")) > 0
    if b in SKIP:
        kind = -1
    elif b == "yes":
        if t.get("amenity") == "place_of_worship":
            kind = 5
        elif t.get("shop") or t.get("office"):
            kind = 2
        elif has or (best.get(pi) == i and 55 < g.area < 420):
            kind = 0
        else:
            kind = -1
    else:
        kind = KIND.get(b, 0)
    try:
        lv = max(1, min(11, int(float(t.get("building:levels", "0")))))
    except ValueError:
        lv = 1
    if "building:levels" not in t:
        lv = {1: 4, 4: 2, 5: 3, 3: 2, 2: 1}.get(kind, 1)
    if kind == 0 and g.area > 700:
        kind = 3
    units = 0
    if kind >= 0:
        units = {0: 1, 1: max(4, round(lv * g.area / 95)), 2: 2, 3: 3, 4: 4, 5: 1}[kind]
    s = g.simplify(0.35)
    co = list(s.exterior.coords[:-1])
    if len(co) < 3:
        continue
    if Polygon(co).exterior.is_ccw:
        co.reverse()
    cen = g.centroid
    c = (int(cen.x // CH), int(cen.y // CH))
    rect = g.minimum_rotated_rectangle
    gable = kind in (-1, 0, 5) and g.area < 420 and rect.area > 0 and g.area / rect.area > 0.62
    shape = []
    if gable:
        rc = list(rect.exterior.coords)[:4]
        if Polygon(rc).exterior.is_ccw:
            rc.reverse()
        if math.dist(rc[0], rc[1]) < math.dist(rc[1], rc[2]):
            rc = rc[1:] + rc[:1]
        shape = dm(rc)
        if len(shape) != 8:
            shape = []
    chunks[c]["b"].append([int(w), kind, lv, shape, dm(co)])
    if kind >= 0:
        reg = region_at(cen.x, cen.y)
        if reg < 0 and pi >= 0:
            reg = parcels[pi][2]
        if reg >= 0:
            clients.append([int(w), round(cen.x * 10), round(cen.y * 10), kind, units, reg, parcels[pi][0] if pi >= 0 else ""])
            cnt[reg] += units
print("odbiorcy", len(clients), "lokali", {REGIONS[k][1]: v for k, v in sorted(cnt.items())})

# ---------- drzewa ----------
print("drzewa")
btree = STRtree([b[1].buffer(3) for b in B])
rlines = [LineString(way_pts(w)).buffer(5 if c < 4 else 3) for w, c, n in road_ways if len(way_pts(w)) > 1]
rtree = STRtree(rlines)
wtree = STRtree([l.buffer(wd / 2 + 2) for l, wd in rivers])


def free(p):
    return not len(btree.query(p, predicate="within")) and not len(rtree.query(p, predicate="within")) and \
        not len(wtree.query(p, predicate="within"))


nt = 0
for cx in range(NX):
    for cy in range(NY):
        c = (cx, cy)
        out = chunks[c]["t"]
        for q in forest_c.get(c, []):
            k = int(q.area / 330) + (rnd.random() < 0.5)
            b = q.bounds
            for _ in range(k):
                p = Point(rnd.uniform(b[0], b[2]), rnd.uniform(b[1], b[3]))
                if q.contains(p) and free(p):
                    out += [round(p.x * 10), round(p.y * 10), rnd.choice((0, 0, 1))]
        for q in orchard_c.get(c, []):
            b = q.bounds
            x = b[0] + 4
            while x < b[2]:
                y = b[1] + 4
                while y < b[3]:
                    p = Point(x, y)
                    if q.contains(p) and free(p):
                        out += [round(x * 10), round(y * 10), 2]
                    y += 9
                x += 9
for w, g, b, t, pi in B:
    if pi < 0 or b in ("garage", "garages"):
        continue
    pp = parcels[pi][1]
    for _ in range(4):
        c = g.centroid
        p = Point(c.x + rnd.uniform(-26, 26), c.y + rnd.uniform(-26, 26))
        if pp.buffer(-1.5).contains(p) and free(p) and WORLD.contains(p):
            chunks[(int(p.x // CH), int(p.y // CH))]["t"] += [round(p.x * 10), round(p.y * 10), rnd.choice((0, 1, 2, 0))]
print("drzew", sum(len(c["t"]) for c in chunks.values()) // 3)

# ---------- slupy i graf drog ----------
print("slupy")
poles = [xy(*n[:2]) for n in N.values() if n[2].get("power") == "pole"]
poles = [p for p in poles if 0 < p[0] < WX and 0 < p[1] < WY]
real_tree = STRtree([Point(p) for p in poles])
cl_tree = STRtree([Point(c[1] / 10, c[2] / 10) for c in clients])
for x, y in poles:
    chunks[(int(x // CH), int(y // CH))]["s"] += [round(x * 10), round(y * 10), 1]

use = collections.Counter()
for w, c, n in road_ways:
    for i in set(n):
        use[i] += 1
    use[n[0]] += 1
    use[n[-1]] += 1
nid, nodes, edges = {}, [], []


def node(i):
    if i not in nid:
        x, y = xy(*N[i][:2])
        nid[i] = len(nodes)
        nodes.append([round(x * 10), round(y * 10)])
    return nid[i]


ngen = 0
for w, c, n in road_ways:
    seg = [n[0]]
    for i in n[1:]:
        if i not in N or seg[-1] not in N:
            seg = [i]
            continue
        seg.append(i)
        if use[i] > 1:
            pts = [xy(*N[j][:2]) for j in seg]
            l = LineString(pts)
            if l.length > 0.5 and WORLD.contains(l):
                s = l.simplify(0.5)
                miss = 0
                steps = max(1, round(l.length / 40))
                if c <= 4:
                    for k in range(steps):
                        d = (k + 0.5) * l.length / steps
                        a = l.interpolate(d)
                        b2 = l.interpolate(min(l.length, d + 1))
                        a0 = l.interpolate(max(0, d - 1))
                        dx, dy = b2.x - a0.x, b2.y - a0.y
                        q = math.hypot(dx, dy) or 1
                        off = 4.0 if c > 2 else 6.5
                        px, py = a.x - dy / q * off, a.y + dx / q * off
                        if len(real_tree.query(Point(px, py), predicate="dwithin", distance=22)):
                            continue
                        built = len(cl_tree.query(a, predicate="dwithin", distance=75))
                        if built and (c < 4 or l.length > 60):
                            if not len(btree.query(Point(px, py), predicate="within")) and 0 < px < WX and 0 < py < WY:
                                chunks[(int(px // CH), int(py // CH))]["s"] += [round(px * 10), round(py * 10), 0]
                                ngen += 1
                        else:
                            miss += 1
                else:
                    miss = steps
                mid = l.interpolate(0.5, normalized=True)
                edges.append([node(seg[0]), node(seg[-1]), c, round(l.length * 10), miss, region_at(mid.x, mid.y), dm(s.coords)])
            seg = [i]
print("slupow rzeczywistych", len(poles), "uzupelnionych", ngen, "wezly", len(nodes), "krawedzie", len(edges))

# ---------- zapis ----------
os.makedirs(os.path.join(OUT, "chunks"), exist_ok=True)
for f in os.listdir(os.path.join(OUT, "chunks")):
    os.remove(os.path.join(OUT, "chunks", f))


def save(name, obj):
    raw = json.dumps(obj, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    with open(os.path.join(OUT, name), "wb") as f:
        f.write(gzip.compress(raw, 9, mtime=0))
    return len(raw)


tot = big = 0
for (cx, cy), c in chunks.items():
    if 0 <= cx < NX and 0 <= cy < NY:
        z = save("chunks/%d_%d.bin" % (cx, cy), c)
        tot += z
        big = max(big, z)
save("roads.bin", {"n": nodes, "e": edges})
save("clients.bin", clients)
regs = []
for i, r in enumerate(REGIONS):
    ps = [q.simplify(8) for q in polys(regpoly[i])]
    big1 = max(ps, key=lambda q: q.area)
    cp = [c for c in clients if c[5] == i]
    cx = sorted(c[1] for c in cp)[len(cp) // 2] if cp else round(big1.centroid.x * 10)
    cy = sorted(c[2] for c in cp)[len(cp) // 2] if cp else round(big1.centroid.y * 10)
    regs.append({"id": r[0], "name": r[1], "cost": r[2], "units": cnt[i], "center": [cx, cy],
                 "polys": [dm(q.exterior.coords[:-1]) for q in ps]})
places = [[t["name"], *map(lambda v: round(v * 10), xy(a, b)), t["place"]] for a, b, t in N.values()
          if t.get("place") in ("village", "town", "city") and LON0 < a < LON1 and LAT1 < b < LAT0]
save("world.bin", {"size": [round(WX * 10), round(WY * 10)], "chunk": round(CH * 10), "nx": NX, "ny": NY,
                   "regions": regs, "places": places,
                   "attribution": "© autorzy OpenStreetMap (ODbL) · GUGiK EGiB"})
print("surowe MB", tot / 1e6, "najwiekszy kafel kB", big / 1e3)
