#!/usr/bin/env python3
"""Sklada dachy z prostych bryl dopasowanych do pomiaru (bez poszarpanej siatki). Brakujace domy buduje z obrysu mapy.

Uzycie: python3 tools/clean_roofs.py <punkty.pkl> <budynki.json> <wynik.json>
punkty.pkl powstaje z tools/read_roofs.py uruchomionego z DEBUG=1 (numer -> U, V, Z, obrys).
"""
import json, math, os, pickle, sys
import shapely
from multiprocessing import Pool
HERE = os.path.dirname(os.path.abspath(__file__))
exec(open(os.path.join(HERE, "read_roofs.py")).read().split("\nclass Cut")[0])


def err(r):
    return float(np.mean(np.minimum(np.abs(r), 1.2)))


def top_of(U, V, parts):
    return surface(U, V, [p[:6] + [0] for p in parts])


def tidy(part):
    """Rowna kalenice i okapy, gdy sa prawie rowne."""
    cx, cy, a, b, n, p = part[:6]
    p = list(p)
    if n in ("gx", "gy"):
        h = b if n == "gx" else a
        if abs(p[3]) < 0.14 * h:
            p[3] = 0.0
        if abs(p[1] - p[2]) < 0.55 and p[3] == 0:
            p[1] = p[2] = round((p[1] + p[2]) / 2, 2)
        p[1], p[2] = min(p[1], p[0] - 0.3), min(p[2], p[0] - 0.3)
    if n in ("sx", "sy") and abs(p[0] - p[1]) < 0.35:
        n, p = "flat", [round((p[0] + p[1]) / 2, 2)]
    return [cx, cy, a, b, n, p]


def fit_rect(U, V, Z, r, use):
    cx, cy, a, b = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2, (r[2] - r[0]) / 2, (r[3] - r[1]) / 2
    if use.sum() < 8:
        return None
    f = fit(U[use] - cx, V[use] - cy, Z[use], a, b)
    return tidy([round(cx, 2), round(cy, 2), round(a, 2), round(b, 2), f[1], f[2]]) if f else None


def compose(U, V, Z, rects):
    """Dopasowuje bryly na zmiane: kazda do punktow, ktorych nie tlumacza pozostale."""
    inr = [(U > r[0] - .05) & (U < r[2] + .05) & (V > r[1] - .05) & (V < r[3] + .05) for r in rects]
    parts, done = [], np.zeros(len(U), bool)
    for r, m in zip(rects, inr):
        own = m & ~done
        parts.append(fit_rect(U, V, Z, r, own if own.sum() >= 12 else m))
        done |= m
    best = (9, None)
    for _ in range(4):
        live = [p for p in parts if p]
        if not live:
            return best
        e = err(Z - top_of(U, V, live)) + 0.03 * len(live)
        if e < best[0] - 0.003:
            best = (e, [list(p) for p in live])
        elif _:
            break
        if len(live) == 1:
            break
        for i in range(len(parts)):
            rest = [p for j, p in enumerate(parts) if p and j != i]
            if not rest:
                continue
            o = top_of(U, V, rest)
            use = inr[i] & (np.abs(Z - o) > 0.22) & (Z > o - 0.3)
            if use.sum() < max(10, 0.12 * inr[i].sum()):
                # Czesc niczego nie wnosi.
                if parts[i] and err(Z - o) < err(Z - top_of(U, V, rest + [parts[i]])) + 0.03:
                    parts[i] = None
                continue
            parts[i] = fit_rect(U, V, Z, rects[i], use) or parts[i]
    return best


def over(p, rest, n=9):
    """Siatka punktow czesci: jej wysokosc i wysokosc pozostalych."""
    u, v = np.meshgrid(np.linspace(-.94, .94, n) * p[2] + p[0], np.linspace(-.94, .94, n) * p[3] + p[1])
    return top_of(u.ravel(), v.ravel(), [p]), top_of(u.ravel(), v.ravel(), rest)


def prune(parts):
    """Usuwa czesci, ktore leza niemal na innych (cienkie warstwy) albo chowaja sie w srodku."""
    parts = sorted(parts, key=lambda p: -p[2] * p[3])
    i = len(parts) - 1
    while i > 0:
        rest = parts[:i] + parts[i + 1:]
        a, o = over(parts[i], rest)
        new = (o < 0).mean()
        up = np.maximum(a - o, 0)[o >= 0]
        if new < 0.12 and (not len(up) or up.max() < 0.9 or (up > 0.3).mean() < 0.12):
            parts = rest
        elif new < 0.5 and parts[i][4][0] == "s" and min(parts[i][5][:2]) < 2.0:
            parts = rest
        i -= 1
    return parts


def trim(U, V, Z, parts):
    """Skrzydlo przecinajace glowny dach skraca do tego, co z niego wystaje, i wpuszcza jego kalenice w polac."""
    out = [parts[0]]
    for p in parts[1:]:
        r = [p[0] - p[2], p[1] - p[3], p[0] + p[2], p[1] + p[3]]
        full, ext, host = list(r), None, None
        for m in out:
            b = [m[0] - m[2], m[1] - m[3], m[0] + m[2], m[1] + m[3]]
            for i in range(4):
                if abs(r[i] - b[i]) < 0.4:
                    r[i] = b[i]
            if min(r[2], b[2]) - max(r[0], b[0]) < 0.5 or min(r[3], b[3]) - max(r[1], b[1]) < 0.5:
                continue
            for ax in (1, 0):       # wystaje w y albo w x, a w poprzek miesci sie w glownej bryle
                o = 1 - ax
                if r[o] >= b[o] - 0.6 and r[o + 2] <= b[o + 2] + 0.6:
                    lo, hi = b[ax] - r[ax], r[ax + 2] - b[ax + 2]
                    if max(lo, hi) > 1.0 and min(lo, hi) < 1.0:
                        if lo > hi:
                            r[ax + 2] = b[ax]
                        else:
                            r[ax] = b[ax + 2]
                        ext, host = (ax, 1 if lo > hi else -1), m
                        break
            if ext:
                break
        if not ext:
            out.append(p)
            continue
        m = (U > r[0]) & (U < r[2]) & (V > r[1]) & (V < r[3])
        q = fit_rect(U, V, Z, r, m)
        if not q:
            continue
        ax, way = ext
        if q[4] == ("gy" if ax else "gx"):
            for d in np.arange(0.25, full[ax + 2] - full[ax], 0.25):
                x = [q[0], q[1]]
                x[ax] += way * (q[2 + ax] + d)
                if top_of(np.array([x[0]]), np.array([x[1]]), [host])[0] >= q[5][0]:
                    break
            q[2 + ax] = round(q[2 + ax] + d / 2, 2)
            q[ax] = round(q[ax] + way * d / 2, 2)
        out.append(q)
    return out


def dormers(U, V, Z, parts):
    """Lukarny: zwarte skupiska punktow ponad dachem, kazde dostaje wlasny maly dach."""
    d = Z - top_of(U, V, parts)
    x0, y0 = U.min() - 1, V.min() - 1
    nx, ny = int((U.max() - x0) / .4) + 3, int((V.max() - y0) / .4) + 3
    g = np.zeros((ny, nx), np.uint8)
    k = (d > 0.4) & (d < 3.2)
    g[((V[k] - y0) / .4).astype(int), ((U[k] - x0) / .4).astype(int)] = 1
    g = cv2.morphologyEx(cv2.morphologyEx(g, cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8)), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    num, lb, st, _ = cv2.connectedComponentsWithStats(g)
    out = []
    for i in sorted(range(1, num), key=lambda i: -st[i, 4])[:4]:
        a = x0 + st[i, 0] * .4, y0 + st[i, 1] * .4, x0 + (st[i, 0] + st[i, 2]) * .4, y0 + (st[i, 1] + st[i, 3]) * .4
        w, h = a[2] - a[0], a[3] - a[1]
        if min(w, h) < 1.3 or max(w, h) > 9 or st[i, 4] * .16 < 0.55 * w * h:
            continue
        m = (U > a[0]) & (U < a[2]) & (V > a[1]) & (V < a[3])
        p = fit_rect(U, V, Z, a, m & (d > 0.15))
        if not p:
            continue
        a_, o_ = over(p, parts + out)
        up = np.maximum(a_ - o_, 0)
        if (o_ < 0).any() or up.max() < 0.95 or w * h > 18 or (up > 0.25).mean() < 0.3:
            continue
        if err(Z - top_of(U, V, parts + out + [p])) < err(Z - top_of(U, V, parts + out)) - 0.01:
            out.append(p)
    return out


def chimneys(U, V, Z, parts):
    d = Z - top_of(U, V, parts)
    k = np.nonzero((d > 0.55) & (d < 3))[0]
    out = []
    for s in k[np.argsort(-d[k])]:
        near = np.hypot(U[k] - U[s], V[k] - V[s]) < 0.9
        if near.sum() < 2 or any(math.hypot(U[s] - c[1], V[s] - c[2]) < 1.8 for c in out):
            continue
        ring = np.hypot(U - U[s], V - V[s])
        ring = (ring > 1.1) & (ring < 2.0)
        if ring.sum() and np.median(np.abs(d[ring])) > 0.45:
            continue
        out.append(["k", round(float(np.mean(U[k][near])), 2), round(float(np.mean(V[k][near])), 2), round(float(Z[s]), 2)])
        if len(out) == 2:
            break
    return out


def rect_sets(q):
    x0, y0, x1, y1 = q.bounds
    sets = [cover(q)]
    if q.area > 0.66 * (x1 - x0) * (y1 - y0):
        sets.append([(x0, y0, x1, y1)])
        sets.append([(x0, y0, x1, y1)] + [r for r in cover(q) if (r[2] - r[0]) * (r[3] - r[1]) < 0.7 * q.area][:3])
    c = sets[0]
    if len(c) > 2:
        sets.append(c[:2])
        sets.append(c[:3])
    return [s for s in sets if s]


def misfit(parts, q):
    """Jaka czesc obrysu bryly przykrywaja na wyrost albo zostawiaja pusta."""
    g = shapely.unary_union([shapely.box(p[0] - p[2], p[1] - p[3], p[0] + p[2], p[1] + p[3]) for p in parts])
    return g.symmetric_difference(q).area / q.area


def one(job):
    k, b, data = job
    if data is None:
        return k, guess(b)
    U, V, Z, q = data
    best = (9, None)
    for r in rect_sets(q):
        e, live = compose(U, V, Z, r)
        if not live:
            continue
        parts = trim(U, V, Z, prune(live))
        score = e + 1.0 * max(0, misfit(parts, q) - 0.08)
        if score < best[0]:
            best = (score, parts)
    parts = best[1]
    if not parts:
        return k, None
    dm = dormers(U, V, Z, parts) if b["kind"] in (0, 1, 2, 3, 4) else []
    ch = chimneys(U, V, Z, parts + dm) if b["kind"] in (0, 1, 4) else []
    e = err(Z - top_of(U, V, parts + dm))
    out = {x: b[x] for x in ("o", "a", "kind", "floors", "h", "n")}
    out.update(parts=[p + [0] for p in parts], dorm=len(dm), extra=ch, e=round(e, 3))
    out["parts"] += [p + [0] for p in dm]
    return k, out


def guess(b):
    """Dom bez pomiaru: dwuspadowy dach nad kazda czescia obrysu, najwyzszy nad glowna."""
    q = b["q"]
    if q.area > 400 and b["kind"] in (0, 1):
        b = dict(b, kind=2, floors=1)
    eave = 0.6 + 2.8 * max(1, b["floors"] - 0.4)
    parts = []
    for i, r in enumerate(cover(q)[:3] or [q.bounds]):
        a, c = (r[2] - r[0]) / 2, (r[3] - r[1]) / 2
        low = eave if i == 0 or a * c > 14 else 2.7
        s = min(a, c)
        p = [round(low + min(4.2, 0.75 * s), 2), round(low, 2), round(low, 2), 0.0]
        parts.append([round((r[0] + r[2]) / 2, 2), round((r[1] + r[3]) / 2, 2), round(a, 2), round(c, 2), "gx" if a >= c else "gy", p, 0])
    return {"o": b["o"], "a": b["a"], "kind": b["kind"], "floors": b["floors"], "h": max(p[5][0] for p in parts), "n": 0, "parts": parts, "dorm": 0, "extra": [], "e": 0}


if __name__ == "__main__":
    D, SK = pickle.load(open(sys.argv[1], "rb")), json.load(open(sys.argv[2]))
    only = sys.argv[4:]
    jobs = [(k, b, D.get(k)) for k, b in SK.items() if k in D]
    F = footprints()
    REGIONS = set(map(int, os.environ.get("REGIONY", "0").split(",")))
    clients = json.loads(gzip.decompress(open(os.path.join(HERE, "..", "data", "map", "clients.bin"), "rb").read()))
    for r in clients:
        k = str(r[0])
        if r[5] in REGIONS and k not in SK and r[0] in F:
            p, kind, floors = F[r[0]]
            a, o = frame(p), p.centroid
            q = translate(rotate(p, -math.degrees(a), origin=(o.x, o.y)), -o.x, -o.y)
            jobs.append((k, {"q": q, "o": [round(o.x, 2), round(o.y, 2)], "a": round(a, 4), "kind": kind, "floors": floors}, None))
    if only:
        jobs = [j for j in jobs if j[0] in only]
    with Pool() as pool:
        out = {}
        for i, (k, v) in enumerate(pool.imap_unordered(one, jobs, 8), 1):
            if v:
                out[k] = v
            if i % 200 == 0:
                print(i, "z", len(jobs), flush=True)
    json.dump(out, open(sys.argv[3], "w"), separators=(",", ":"))
    e = [v["e"] for v in out.values() if v["n"]]
    print("budynki", len(out), "bez pomiaru", sum(not v["n"] for v in out.values()), "blad: mediana %.2f, 75%% %.2f, 90%% %.2f" % tuple(np.percentile(e, [50, 75, 90])), "lukarny", sum(v["dorm"] for v in out.values()))
