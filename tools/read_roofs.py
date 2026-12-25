#!/usr/bin/env python3
"""Odczytuje wysokosci i ksztalty dachow z chmury punktow ALS (GUGiK, pliki LAZ, EPSG:2180).

Uzycie: python3 tools/read_roofs.py <katalog_zrodlowy> <plik.laz> [...]
Wynik: <katalog_zrodlowy>/roofs3d.json. Kazdy budynek to kilka prostokatnych czesci, kazda z wlasnym dachem.
Obrysy bierze z gry (data/map/chunks), zeby numery budynkow sie zgadzaly.
"""
import glob, gzip, json, math, os, sys
import cv2
import laspy
import numpy as np
from pyproj import Transformer
from shapely import STRtree, contains_xy
from shapely.geometry import Point, Polygon, box
from shapely.affinity import rotate, translate

LON0, LAT0 = 21.30, 49.77
KX = 111320.0 * math.cos(math.radians(49.7425))
KY = 111226.0
HERE = os.path.dirname(os.path.abspath(__file__))


DEBUG = {} if os.environ.get('DEBUG') else None


def footprints():
    out = {}
    for f in glob.glob(os.path.join(HERE, "..", "data", "map", "chunks", "*.bin")):
        for b in json.loads(gzip.decompress(open(f, "rb").read()))["b"]:
            c = [(b[4][i] / 10, b[4][i + 1] / 10) for i in range(0, len(b[4]), 2)]
            p = Polygon(c).buffer(0)
            if p.geom_type == "Polygon" and p.area > 6:
                out[b[0]] = (p, b[1], b[2])
    return out


def frame(p):
    """Kat glownego kierunku scian (radiany, w ukladzie gry) wazony dlugoscia bokow."""
    c = list(p.exterior.coords)
    s = k = 0.0
    for a, b in zip(c, c[1:]):
        l = math.dist(a, b)
        t = math.atan2(b[1] - a[1], b[0] - a[0])
        s += l * l * math.sin(4 * t)
        k += l * l * math.cos(4 * t)
    return math.atan2(s, k) / 4


def cover(q):
    """Pokrywa obrys (juz obrocony do osi) najwiekszymi prostokatami, ktore mieszcza sie w srodku."""
    def lines(v):
        v = sorted(v)
        o = [v[0]]
        for a in v[1:]:
            if a - o[-1] > 0.6:
                o.append(a)
        o[-1] = v[-1]
        return o
    c = list(q.exterior.coords)
    X, Y = lines([a[0] for a in c]), lines([a[1] for a in c])
    if len(X) > 12 or len(Y) > 12:
        X = list(np.linspace(X[0], X[-1], 12))
        Y = list(np.linspace(Y[0], Y[-1], 12))
    ins = np.array([[q.intersection(box(X[i], Y[j], X[i + 1], Y[j + 1])).area / max(1e-6, (X[i + 1] - X[i]) * (Y[j + 1] - Y[j]))
                     for j in range(len(Y) - 1)] for i in range(len(X) - 1)])
    w = np.diff(X)[:, None] * np.diff(Y)[None, :]
    left = w * (ins > 0.6)
    total = left.sum()
    out = []
    while len(out) < 5 and total > 0 and left.sum() > max(0.05 * total, 5.0):
        best = None
        for i0 in range(len(X) - 1):
            for i1 in range(i0 + 1, len(X)):
                for j0 in range(len(Y) - 1):
                    for j1 in range(j0 + 1, len(Y)):
                        cell = (slice(i0, i1), slice(j0, j1))
                        full = w[cell].sum()
                        if (w[cell] * ins[cell]).sum() < (0.93 if out else 0.88) * full:
                            continue
                        new = left[cell].sum()
                        score = new + 0.02 * full
                        if new > 0 and (best is None or score > best[0]):
                            best = (score, i0, i1, j0, j1, new)
        if best is None or best[5] < 4.0:
            break
        _, i0, i1, j0, j1, _ = best
        left[i0:i1, j0:j1] = 0
        if min(X[i1] - X[i0], Y[j1] - Y[j0]) > 1.2:
            out.append((X[i0], Y[j0], X[i1], Y[j1]))
    return out


def models(u, v, a, b):
    """Ksztalty dachow: nazwa -> macierz zaleznosci wysokosci od parametrow. a, b: polowy bokow."""
    U, V, o = np.abs(u) / a, np.abs(v) / b, np.ones_like(u)
    m = {"flat": np.c_[o]}
    m["sx"] = np.c_[(1 + u / a) / 2, (1 - u / a) / 2]   # jednospadowy
    m["sy"] = np.c_[(1 + v / b) / 2, (1 - v / b) / 2]
    s = min(a, b)
    if a >= b:                           # naczolkowy: szczyt sciety w polowie
        e = np.minimum(1 - V, 0.5 + (a - np.abs(u)) / s * 0.5)
    else:
        e = np.minimum(1 - U, 0.5 + (b - np.abs(v)) / s * 0.5)
    m["half"] = np.c_[e, 1 - e]
    for n, T in (("mx", V), ("my", U)):  # lamany
        k = 0.62
        m[n] = np.c_[np.clip(1 - T / k, 0, 1), np.where(T < k, T / k, (1 - T) / (1 - k)), np.clip((T - k) / (1 - k), 0, 1)]
    return m


def solve(M, z):
    w = np.ones(len(z))
    for _ in range(12):
        s = np.sqrt(w)[:, None]
        p = np.linalg.lstsq(M * s, z * s[:, 0], rcond=None)[0]
        r = np.abs(z - M @ p)
        w = 1 / np.maximum(r, 0.08) * (r < 3.0) + 0.02
    return p, float(np.mean(np.minimum(r, 1.6)))


def hip(u, v, a, b, k):
    """Czterospadowy: polac szczytowa ma dlugosc k (w rzucie), boczna polowe szerokosci."""
    x, y = (a - np.abs(u), b - np.abs(v)) if a >= b else (b - np.abs(v), a - np.abs(u))
    d = np.minimum(np.minimum(x / k, y / min(a, b)), 1)
    return np.c_[d, 1 - d]


def tent(t, h, c):
    """Dwuspadowy z kalenica w c: wysokosc kalenicy, okapu po stronie ujemnej i dodatniej."""
    k = np.where(t < c, (c - t) / (h + c), (t - c) / (h - c))
    return np.c_[1 - k, k * (t < c), k * (t >= c)]


def thin(u, v, z):
    """Jedna wysokosc na kratke 0.5 m, bo gestosc punktow jest nierowna."""
    k = np.floor(u / 0.5).astype(np.int64) * 100003 + np.floor(v / 0.5).astype(np.int64)
    o = np.lexsort((z, k))
    _, st, n = np.unique(k[o], return_index=True, return_counts=True)
    m = o[st + n // 2]
    return u[m], v[m], z[m]


def fit(u, v, z, a, b):
    """Zwraca (ocena, nazwa, parametry, blad)."""
    u, v, z = thin(u, v, z)
    if len(z) < 6:
        return None
    c = []
    for n, M in models(u, v, a, b).items():
        p, e = solve(M, z)
        if n != "flat" and n[0] != "s" and p[0] - p[-1] < 0.5:
            continue
        if n[0] == "s" and abs(p[0] - p[1]) < 0.5:
            continue
        if n[0] == "m" and not (p[0] > p[1] + 0.3 and p[1] - p[2] > 1.1 * (p[0] - p[1]) * 0.38 / 0.62):
            continue
        c.append((e + {"flat": 0.02, "half": 0.05}.get(n, 0.06), n, [float(q) for q in p], e))
    for k in (0.6, 0.8, 1.0, 1.25, 1.6):
        k = min(k * min(a, b), max(a, b))
        p, e = solve(hip(u, v, a, b, k), z)
        if p[0] - p[1] > 0.5:
            c.append((e + 0.015, "hip", [float(x) for x in p] + [round(k, 2)], e))
    for n, t, h, l in (("gx", v, b, a), ("gy", u, a, b)):
        for q in np.arange(-0.6, 0.61, 0.1):
            p, e = solve(tent(t, h, q * h), z)
            if p[0] - max(p[1], p[2]) < 0.35:
                continue
            c.append((e + 0.01 * abs(q) + (0.0 if l >= h else 0.015), n, [float(x) for x in p] + [round(float(q * h), 2)], e))
    if not c:
        return None
    s, n, p, e = min(c)
    k = 3 if n in ("gx", "gy") else 2 if n == "hip" else len(p)
    return s, n, [round(max(1.7, x), 2) for x in p[:k]] + p[k:], e


def surface(U, V, parts):
    """Wysokosc zlozonego dachu w punktach (najwyzsza z czesci)."""
    top = np.full(len(U), -9.0)
    for cx, cy, a, b, n, p, _ in parts:
        u, v = U - cx, V - cy
        m = (np.abs(u) <= a) & (np.abs(v) <= b)
        if m.any():
            M = tent(v[m], b, p[3]) if n == "gx" else tent(u[m], a, p[3]) if n == "gy" else hip(u[m], v[m], a, b, p[2]) if n == "hip" else models(u[m], v[m], a, b)[n]
            top[m] = np.maximum(top[m], M @ np.array(p[:M.shape[1]]))
    return top


def details(U, V, Z, parts):
    """Lukarny i kominy: skupiska punktow wystajacych ponad dach."""
    d = Z - surface(U, V, parts)
    k = np.nonzero((d > 0.45) & (d < 3.5))[0]
    out, used = [], set()
    P = np.c_[U[k], V[k]]
    for s in np.argsort(-d[k]):
        if s in used:
            continue
        grp, todo = [], [int(s)]
        used.add(int(s))
        while todo:
            q = todo.pop()
            grp.append(q)
            for n in np.nonzero(np.hypot(*(P - P[q]).T) < 0.85)[0]:
                if int(n) not in used:
                    used.add(int(n))
                    todo.append(int(n))
        g = np.array(grp)
        lo, hi = P[g].min(0), P[g].max(0)
        w = hi - lo
        z = float(np.median(Z[k][g]))
        c = (lo + hi) / 2
        if len(g) >= 8 and w.min() > 1.1 and w.max() < 7 and w.min() * w.max() < 26:
            out.append(["d", round(float(c[0]), 2), round(float(c[1]), 2), round(float(w[0] / 2 + 0.2), 2), round(float(w[1] / 2 + 0.2), 2), round(z, 2)])
        elif len(g) >= 2 and w.max() < 1.5 and d[k][g].max() > 0.7:
            out.append(["k", round(float(c[0]), 2), round(float(c[1]), 2), round(float(Z[k][g].max()), 2)])
    return out[:6]


STEP = 0.25


def planar(F, ins, cx, cy):
    """Zamienia siatke na plaskie polacie: rozrost z lokalnych plaszczyzn, etykiety najblizszej polaci, okap z przedluzenia."""
    rng = np.random.default_rng(7)
    k = 5
    gx = cv2.Sobel(F, cv2.CV_32F, 1, 0, ksize=k, scale=1 / 128.0) / STEP
    gy = cv2.Sobel(F, cv2.CV_32F, 0, 1, ksize=k, scale=1 / 128.0) / STEP
    free = ins.copy()
    lab = np.full(F.shape, -1)
    planes = []
    for _ in range(26):
        yy, xx = np.nonzero(free)
        if len(yy) < 10:
            break
        best = None
        for s in rng.choice(len(yy), min(60, len(yy)), replace=False):
            y, x = yy[s], xx[s]
            a, b = float(gx[y, x]), float(gy[y, x])
            c = F[y, x] - a * cx[y, x] - b * cy[y, x]
            m = free & (np.abs(F - a * cx - b * cy - c) < 0.16)
            n = int(m.sum())
            if best is None or n > best[0]:
                best = (n, m)
        m = best[1]
        for _r in range(4):
            if m.sum() < 8:
                break
            A = np.c_[cx[m], cy[m], np.ones(int(m.sum()))]
            p = np.linalg.lstsq(A, F[m], rcond=None)[0]
            m = free & (np.abs(F - p[0] * cx - p[1] * cy - p[2]) < 0.14)
        if m.sum() < 8:
            free[best[1]] = False
            continue
        num, lb, stt, _c = cv2.connectedComponentsWithStats(cv2.morphologyEx(m.astype(np.uint8), cv2.MORPH_OPEN, np.ones((2, 2), np.uint8)))
        big = [i for i in range(1, num) if stt[i, 4] >= 14]
        if not big:
            free[m] = False
            continue
        for i in big[:4]:
            w = lb == i
            A = np.c_[cx[w], cy[w], np.ones(int(w.sum()))]
            p = np.linalg.lstsq(A, F[w], rcond=None)[0]
            # Spadek rownolegly do scian, gdy jest prawie rownolegly.
            g, t = math.hypot(p[0], p[1]), math.atan2(p[1], p[0])
            q = round(t / (math.pi / 2)) * math.pi / 2
            if g < 0.06:
                p[0] = p[1] = 0
            elif abs(t - q) < 0.17:
                p[0], p[1] = g * math.cos(q), g * math.sin(q)
            p[2] = float(np.median(F[w] - p[0] * cx[w] - p[1] * cy[w]))
            lab[w] = len(planes)
            planes.append(p)
            free[w] = False
        free[m & (lab < 0)] = True
        free &= ~cv2.erode(np.zeros_like(lb, np.uint8), None).astype(bool)
    if not planes:
        return cv2.bilateralFilter(F, 7, 0.35, 2.0)
    H = np.stack([p[0] * cx + p[1] * cy + p[2] for p in planes])
    # Kazda kratka wybiera polac: zgodnosc wysokosci usredniona w sasiedztwie, tylko sposrod polaci w poblizu.
    cost = np.empty_like(H, np.float32)
    for i in range(len(planes)):
        e = np.minimum(np.abs(H[i] - F), 0.8).astype(np.float32)
        e[~ins] = 0.4
        d = cv2.distanceTransform((lab != i).astype(np.uint8), cv2.DIST_L2, 5)
        cost[i] = cv2.blur(e, (3, 3)) + 0.05 * np.minimum(d, 12)
    L = np.argmin(cost, 0).astype(np.uint8)
    L = cv2.medianBlur(L, 3) if len(planes) < 3 else L
    nl = cv2.distanceTransformWithLabels((~ins).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)[1]
    lut = np.zeros(nl.max() + 1, np.uint8)
    lut[nl[ins]] = L[ins]
    L = np.where(ins, L, lut[nl])
    return np.take_along_axis(H, L[None].astype(int), 0)[0].astype(np.float32)


def raster(U, V, Z, q):
    """Dach wprost z pomiaru: siatka wysokosci co 25 cm z okapem. Zwraca (siatka, kominy) albo None, gdy punktow jest za malo."""
    x0, y0, x1, y1 = q.buffer(0.75).bounds
    nx, ny = int((x1 - x0) / STEP) + 2, int((y1 - y0) / STEP) + 2
    if nx * ny > 90000:
        return None
    i, j = ((U - x0) / STEP).astype(int), ((V - y0) / STEP).astype(int)
    k = (i >= 0) & (j >= 0) & (i < nx) & (j < ny)
    key = j[k] * nx + i[k]
    o = np.lexsort((Z[k], key))
    c, st, n = np.unique(key[o], return_index=True, return_counts=True)
    G = np.full(nx * ny, np.nan, np.float32)
    G[c] = Z[k][o][st + (n * 0.6).astype(int)]
    G = G.reshape(ny, nx)
    cx, cy = np.meshgrid(x0 + (np.arange(nx) + 0.5) * STEP, y0 + (np.arange(ny) + 0.5) * STEP)
    ins = contains_xy(q.buffer(-0.1), cx, cy)
    has = ~np.isnan(G)
    if ins.sum() < 20 or cv2.dilate(has.astype(np.uint8), np.ones((3, 3), np.uint8))[ins].mean() < 0.72:
        return None
    lab = cv2.distanceTransformWithLabels((~has).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)[1]
    lut = np.zeros(lab.max() + 1, np.float32)
    lut[lab[has]] = G[has]
    F = lut[lab]
    op = cv2.morphologyEx(F, cv2.MORPH_OPEN, np.ones((7, 7), np.uint8))
    deep = contains_xy(q.buffer(-1.3), cx, cy)
    num, lb, stt, cen = cv2.connectedComponentsWithStats(((F - op > 0.65) & deep).astype(np.uint8))
    ch = []
    for a in range(1, num):
        if stt[a, 2] <= 9 and stt[a, 3] <= 9:
            m = lb == a
            ch.append(["k", round(float(x0 + (cen[a][0] + 0.5) * STEP), 2), round(float(y0 + (cen[a][1] + 0.5) * STEP), 2), round(float(F[m].max()), 2)])
            m = cv2.dilate(m.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
            F[m] = op[m]
    F = cv2.medianBlur(F, 5)
    raw = F
    F = np.maximum(planar(F, ins, cx, cy), 1.6)
    if np.mean(np.minimum(np.abs(F - raw)[ins], 1.5)) > 0.27:
        return None, None
    return {"x": round(x0, 2), "y": round(y0, 2), "nx": nx, "ny": ny, "z": [int(round(v * 100)) for v in F.ravel()],
            "poly": [[round(a, 2), round(b, 2)] for a, b in q.simplify(0.3).exterior.coords[:-1]]}, sorted(ch, key=lambda t: -t[3])[:3]


class Cut:
    """Skrocony plik z przegladarki (tools/laz_cut.js): tylko punkty przy budynkach. Kolumny bajtow: x, y, z, klasa."""

    def __init__(self, raw):
        n = int.from_bytes(raw[:4], "little")
        h = json.loads(raw[4:4 + n])
        k = h["n"]
        self.name, self.size = h.get("name", ""), 4 + n + 7 * k
        o = np.frombuffer(raw, np.uint8, 7 * k, 4 + n).reshape(7, k)
        v = lambda i: (o[2 * i].astype(np.int32) + o[2 * i + 1].astype(np.int32) * 256)
        self.x, self.y, self.z = v(0) / h["u"] + h["x0"], v(1) / h["u"] + h["y0"], v(2) / 100 + h["z0"]
        self.classification = o[6]
        self.header = type("H", (), {"mins": (h["x0"], h["y0"], 0), "maxs": (h["x1"], h["y1"], 0)})


def clouds(files):
    """Pliki LAZ wprost albo paczki .bin z wieloma skroconymi arkuszami (kazdy osobno spakowany gzipem)."""
    import zlib
    for f in files:
        if f.endswith(".laz"):
            yield os.path.basename(f), laspy.read(f)
            continue
        data = open(f, "rb").read()
        while data:
            d = zlib.decompressobj(31)
            c = Cut(d.decompress(data))
            data = d.unused_data
            yield c.name, c


def main():
    src, files = sys.argv[1], sys.argv[2:]
    F = footprints()
    ids = list(F)
    tree = STRtree([F[i][0] for i in ids])
    inv = Transformer.from_crs(2180, 4326, always_xy=True)
    fwd = Transformer.from_crs(4326, 2180, always_xy=True)
    pts = {i: [] for i in ids}
    gnd = {i: [] for i in ids}
    for f, l in clouds(files):
        c = np.asarray(l.classification)
        x, y, z = np.asarray(l.x), np.asarray(l.y), np.asarray(l.z)
        h = l.header
        print(f, len(x), "klasy", dict(zip(*[a.tolist() for a in np.unique(c, return_counts=True)])), flush=True)
        lon, lat = inv.transform([h.mins[0], h.maxs[0], h.mins[0], h.maxs[0]], [h.mins[1], h.maxs[1], h.maxs[1], h.mins[1]])
        gx, gy = (np.array(lon) - LON0) * KX, (LAT0 - np.array(lat)) * KY
        near = tree.query(box(gx.min(), gy.min(), gx.max(), gy.max()))
        if not len(near):
            continue
        # Kubelki 8 m, zeby nie przegladac calej chmury dla kazdego domu.
        keep = (c == 2) | (c == 6) | (c == 1) | (c == 3) | (c == 4) | (c == 5)
        x, y, z, c = x[keep], y[keep], z[keep], c[keep]
        nx = int((h.maxs[0] - h.mins[0]) / 8) + 1
        key = ((y - h.mins[1]) // 8).astype(np.int64) * nx + ((x - h.mins[0]) // 8).astype(np.int64)
        o = np.argsort(key, kind="stable")
        x, y, z, c, key = x[o], y[o], z[o], c[o], key[o]
        for j in near:
            i = ids[j]
            p = F[i][0].buffer(4)
            b = p.bounds
            lo, la = [LON0 + v / KX for v in (b[0], b[2], b[0], b[2])], [LAT0 - v / KY for v in (b[1], b[1], b[3], b[3])]
            ex, ey = fwd.transform(lo, la)
            x0, x1 = int((min(ex) - h.mins[0]) // 8), int((max(ex) - h.mins[0]) // 8)
            y0, y1 = int((min(ey) - h.mins[1]) // 8), int((max(ey) - h.mins[1]) // 8)
            sel = []
            for r in range(max(0, y0), y1 + 1):
                q0, q1 = r * nx + max(0, x0), r * nx + min(nx - 1, x1)
                if q1 >= q0:
                    sel.append(np.arange(np.searchsorted(key, q0), np.searchsorted(key, q1, "right")))
            if not sel:
                continue
            s = np.concatenate(sel)
            if not len(s):
                continue
            lon, lat = inv.transform(x[s], y[s])
            X, Y = (lon - LON0) * KX, (LAT0 - lat) * KY
            ing = contains_xy(F[i][0], X, Y)
            m = contains_xy(F[i][0].buffer(1.3), X, Y) & (c[s] != 2)
            pts[i].append(np.c_[X[m], Y[m], z[s][m], c[s][m]])
            m = contains_xy(p, X, Y) & ~ing & (c[s] == 2)
            gnd[i].append(z[s][m])
    out, bad, kinds = {}, 0, {}
    for i in ids:
        P = np.concatenate(pts[i]) if pts[i] else np.zeros((0, 4))
        G = np.concatenate(gnd[i]) if gnd[i] else np.zeros(0)
        if len(G) < 5 or len(P) < 12:
            bad += len(P) > 0 or len(G) > 0
            continue
        g = float(np.percentile(G, 25))
        # Obrys z mapy bywa przesuniety wzgledem pomiaru: szukamy polozenia, w ktorym obejmuje najwiecej dachu.
        six = P[P[:, 3] == 6]
        if len(six) > 20:
            best = (-1, 0, 0)
            for dx in np.arange(-1.2, 1.21, 0.4):
                for dy in np.arange(-1.2, 1.21, 0.4):
                    k = contains_xy(F[i][0], six[:, 0] + dx, six[:, 1] + dy).sum() * (1 - 0.02 * math.hypot(dx, dy))
                    if k > best[0]:
                        best = (k, dx, dy)
            P[:, 0] += best[1]
            P[:, 1] += best[2]
        A = P[P[:, 3] == 6]
        P = P[contains_xy(F[i][0], P[:, 0], P[:, 1])]
        B = P[P[:, 3] == 6]
        if len(B) < max(12, F[i][0].area * 0.8):
            B = P[(P[:, 2] - g > 1.8) & (P[:, 2] - g < 25)] if F[i][0].area < 60 and len(B) < 8 else B
            if len(B) < max(10, F[i][0].area * 0.6):
                bad += 1
                continue
        p = F[i][0]
        a = frame(p)
        ca, sa = math.cos(-a), math.sin(-a)
        o = p.centroid
        turn = lambda X, Y: ((X - o.x) * ca - (Y - o.y) * sa, (X - o.x) * sa + (Y - o.y) * ca)
        q = Polygon([turn(*c) for c in p.exterior.coords]).buffer(0)
        U, V = turn(B[:, 0], B[:, 1])
        Z = B[:, 2] - g
        if DEBUG is not None:
            DEBUG[str(i)] = (U, V, Z, q)
        parts = []
        done = np.zeros(len(U), bool)
        for x0, y0, x1, y1 in cover(q):
            m = (U > x0) & (U < x1) & (V > y0) & (V < y1)
            # Zachodzaca czesc dopasowuje sie do punktow, ktorych nie zajal glowny dach.
            own = m & ~done
            use = own if own.sum() >= 10 else m
            if use.sum() < 8:
                continue
            cx, cy, ha, hb = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2
            r = fit(U[use] - cx, V[use] - cy, Z[use], ha, hb)
            done |= m
            if r is None:
                continue
            parts.append([round(cx, 2), round(cy, 2), round(ha, 2), round(hb, 2), r[1], r[2], round(r[3], 2)])
            kinds[r[1]] = kinds.get(r[1], 0) + 1
        # Prosty dach zostaje czysta bryla. Zlozony bierzemy wprost z pomiaru.
        rough = raster(*turn(A[:, 0], A[:, 1]), A[:, 2] - g, q)
        ragged = rough is not None and rough[0] is None
        if ragged:
            rough = None
        if rough is None and F[i][1] == 0 and not ragged:
            bad += 1
            continue
        off = np.abs(Z - surface(U, V, parts)) if parts else np.array([9.0])
        off = float(np.mean(np.minimum(off, 1.5)))
        extra = details(U, V, Z, parts) if parts and F[i][1] in (0, 1, 2, 4, 5) else []
        if ragged and off > 0.5:
            bad += 1
            continue
        extra = [e for e in extra if e[0] == "d"] + sorted([e for e in extra if e[0] == "k"], key=lambda t: -t[3])[:2]
        grid = None
        if rough is not None and (off > 0.13 or not parts):
            grid, extra = rough
            kinds["siatka"] = kinds.get("siatka", 0) + 1
        if parts or grid:
            out[str(i)] = {"o": [round(o.x, 2), round(o.y, 2)], "a": round(a, 4), "kind": F[i][1], "floors": F[i][2], "h": round(float(np.percentile(Z, 98)), 2), "n": len(B), "parts": parts, "extra": extra}
            if grid:
                out[str(i)]["grid"] = grid
    json.dump(out, open(os.path.join(src, os.environ.get("WYNIK", "roofs3d.json")), "w"), separators=(",", ":"))
    e = [q[6] for b in out.values() for q in b["parts"]]
    print("budynki", len(out), "bez danych", bad, "dachy", kinds, "blad mediana %.2f, 90%% %.2f" % (np.median(e), np.percentile(e, 90)))


main()
if DEBUG is not None:
    import pickle
    pickle.dump(DEBUG, open(os.environ.get('PUNKTY', '/tmp/pts.pkl'), 'wb'))
