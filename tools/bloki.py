"""Rozpoznaje bloki i kamienice po zmierzonej wysokosci (skan LiDAR), bo w OSM malo ktory jest podpisany.
Uzycie: bloki.py <data/map> <budynki.json z EGiB> <domy ze zmierzona wysokoscia.json...> [--zapisz]
Blok: dom z mapy (rodzaj 0), obrys od 200 m2, okap od 8 m (trzy pietra), tylko Jaslo. Takze mieszkalne z firma na parterze. Zmienia clients.bin i liczbe lokali w world.bin."""
import sys, json, gzip, collections, math
from shapely.geometry import Point, Polygon
from shapely.strtree import STRtree
MAP, EGIB = sys.argv[1:3]; SAVE = '--zapisz' in sys.argv; H = {}
for f in sys.argv[3:]:
    if f != '--zapisz': H.update(json.load(open(f)))
def rd(p):
    b = open(p, 'rb').read(); return json.loads(gzip.decompress(b) if b[:2] == b'\x1f\x8b' else b), b[:2] == b'\x1f\x8b'
def wr(p, d, gz):
    b = json.dumps(d, ensure_ascii=False, separators=(',', ':')).encode(); open(p, 'wb').write(gzip.compress(b, 9, mtime=0) if gz else b)
cl, gz = rd(f'{MAP}/clients.bin'); w, gw = rd(f'{MAP}/world.bin')
def area(b): return sum(4*p[2]*p[3] for p in b['parts'])
def eave(b):
    p = max(b['parts'], key=lambda p: p[2]*p[3]); v = p[5]
    return v[0] if p[4] == 'flat' else v[1] if p[4][0] == 'g' else min(v[:2])
def flats(b): return max(6, min(128, round(max(3, min(11, round((eave(b)-.9)/2.85)))*area(b)/78)))
KX, KY = 111320*math.cos(math.radians(49.7425)), 111226.0; E = []; JASLO = (5, 6, 7, 8)
for t, g in json.load(open(EGIB))["buildings"]:
    while isinstance(g[0][0][0], list): g = g[0]
    if t == 'm' and len(g[0]) > 3: E.append(Polygon([((x-21.30)*KX, (49.77-y)*KY) for x, y in g[0]]))
T = STRtree(E)
def lived(c):
    """Czy ewidencja mowi, ze to budynek mieszkalny (sklep moze byc na parterze)."""
    return len(T.query(Point(c[1]/10, c[2]/10), predicate='dwithin', distance=2)) > 0
new = []; shops = []
for c in cl:
    b = H.get(str(c[0]))
    if not b or 'miejsce' in b or c[5] not in JASLO or area(b) < 200 or eave(b) < 8: continue
    if c[3] == 0: new.append((c, b))
    elif c[3] == 2 and lived(c): shops.append((c, b))
print('nowe bloki', len(new), 'mieszkan', sum(flats(b) for _, b in new), dict(collections.Counter(c[5] for c, _ in new)))
print('bloki ze sklepem na parterze', len(shops), dict(collections.Counter(c[5] for c, _ in shops)))
if SAVE:
    for c, b in new+shops: c[3], c[4] = 1, flats(b)
    for i, r in enumerate(w['regions']): r['units'] = sum(c[4] for c in cl if c[5] == i)
    wr(f'{MAP}/clients.bin', cl, gz); wr(f'{MAP}/world.bin', w, gw)
