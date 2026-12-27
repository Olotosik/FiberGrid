#!/usr/bin/env python3
"""Dachy o trudnym obrysie: polacie dopasowane do pomiarow laserowych, siatka na dokladnym obrysie budynku.

Uzycie: polacie.py <pkl: (obrysy, punkty)> <domy.json> <katalog zdjec lotniczych: modul orto> <wyjscie.json>
Wynik: {id: {v: [[x,y,z]], f: [[i,j,k,kolor]], k: [kolory], s: [obrys scian], w: [wysokosc sciany przy kazdym boku]}}
"""
import json, math, pickle, sys
import cv2, numpy as np
from scipy.interpolate import griddata
from scipy.ndimage import median_filter, label
from scipy.spatial import Delaunay, cKDTree
from shapely import contains_xy, wkt
from shapely.geometry import Polygon
sys.path.insert(0, sys.argv[3]); from orto import crop
(P, PT), B = pickle.load(open(sys.argv[1], 'rb')), json.load(open(sys.argv[2])); K = .4; OUT = {}


def plaszczyzny(X, Y, Z, W, tol, rng, minp):
    """Kolejne plaszczyzny z najwieksza zgodnoscia; punkty na siatce."""
    lab = -np.ones(Z.shape, int); pl = []; wolne = W.copy()
    for _ in range(24):
        I = np.argwhere(wolne)
        if len(I) < minp: break
        best = (0,)
        for _ in range(500):
            c = I[rng.integers(len(I))]; r = 7; J = I[(abs(I-c) <= r).all(1)]
            if len(J) < 12: continue
            J = J[rng.integers(len(J), size=20)]; A = np.c_[X[tuple(J.T)], Y[tuple(J.T)], np.ones(len(J))]
            try: q = np.linalg.lstsq(A, Z[tuple(J.T)], rcond=None)[0]
            except Exception: continue
            if math.hypot(q[0], q[1]) > 2.2: continue
            z = (abs(Z-(X*q[0]+Y*q[1]+q[2])) < tol) & wolne; n = z.sum()
            if n > best[0]: best = (n, z)
        if best[0] < minp: break
        L, k = label(best[1], np.ones((3, 3))); s = np.bincount(L.ravel()); s[0] = 0; m = L == s.argmax()
        if m.sum() < minp: wolne &= ~m; continue
        q = np.linalg.lstsq(np.c_[X[m], Y[m], np.ones(m.sum())], Z[m], rcond=None)[0]
        if math.hypot(q[0], q[1]) < .05: q = np.array([0, 0, np.median(Z[m])])
        lab[m] = len(pl); pl.append(q); wolne &= ~m
    return lab, pl


for i in PT:
    b = B[i]; x, y, z, pw = PT[i]; ca, sa = math.cos(b['a']), math.sin(b['a']); d = P[i][0]-np.array(b['o']); Q = Polygon(np.c_[d[:, 0]*ca+d[:, 1]*sa, -d[:, 0]*sa+d[:, 1]*ca]).buffer(0).simplify(.12)
    x0, y0, x1, y1 = Q.buffer(1).bounds; gx, gy = np.arange(x0, x1, K), np.arange(y0, y1, K); X, Y = np.meshgrid(gx, gy); inn = contains_xy(Q.buffer(-.35), X, Y); ok = contains_xy(Q, x, y) & (z > max(2., np.median(z)*.35)); T = cKDTree(np.c_[x[ok], y[ok]])
    D = np.full(X.shape, np.nan); nb = T.query_ball_point(np.c_[X[inn], Y[inn]], .45); zz = z[ok]; D[inn] = [np.median(zz[n]) if n else np.nan for n in nb]; h = np.isnan(D) & inn
    if h.any(): D[h] = griddata((X[inn & ~h], Y[inn & ~h]), D[inn & ~h], (X[h], Y[h]), 'nearest')
    rng = np.random.default_rng(1); lab, pl = plaszczyzny(X, Y, np.nan_to_num(D, nan=-99), inn, .22, rng, max(24, int(inn.sum()*.012)))
    ma = lab >= 0; full = contains_xy(Q.buffer(1), X, Y); idx = cKDTree(np.c_[X[ma], Y[ma]]).query(np.c_[X.ravel(), Y.ravel()])[1]; L = lab[ma][idx].reshape(X.shape)
    for _ in range(3):          # wygladzenie granic: w okolicy wygrywa polac, ktora najlepiej pasuje do pomiaru
        cost = np.stack([cv2.blur((np.where(inn, np.minimum(abs(D-(X*q[0]+Y*q[1]+q[2])), .8), .4)).astype(np.float32), (3, 3))-.5*cv2.blur((L == k).astype(np.float32), (5, 5)) for k, q in enumerate(pl)]); cost[:, :, :] += np.stack([np.where(cv2.dilate((L == k).astype(np.uint8), np.ones((5, 5))) > 0, 0, 9) for k in range(len(pl))]); L = np.where(inn, cost.argmin(0), L)
    # Granice polaci prostowane rozmyciem, zeby uskoki nie byly poszarpane.
    m1 = np.stack([cv2.GaussianBlur((L == k).astype(np.float32), (0, 0), 2.2) for k in range(len(pl))]); wag = cv2.GaussianBlur(np.ones(L.shape, np.float32), (0, 0), 2.2); L = (m1/wag).argmax(0)
    Hz = lambda k, u, v: pl[k][0]*u+pl[k][1]*v+pl[k][2]
    G = cKDTree(np.c_[X[inn], Y[inn]]); Li = L[inn]; nach = np.median([math.hypot(*q[:2]) for q in pl]) > .08 or max((L[inn] == k).mean() for k, q in enumerate(pl) if math.hypot(*q[:2]) > .1) > .3 if any(math.hypot(*q[:2]) > .1 for q in pl) else False
    O = Q.buffer(.4 if nach else .02, join_style=2)
    if O.geom_type != 'Polygon': O = max(O.geoms, key=lambda g: g.area)
    br = np.array([O.exterior.interpolate(t).coords[0] for t in np.arange(0, O.length, K)]+list(O.exterior.coords)[:-1]); mid = contains_xy(O.buffer(-K*.5), X, Y); V = np.r_[np.c_[X[mid], Y[mid]], br]
    near = G.query(V, k=5)[1]; lk = np.array([np.bincount(Li[n]).argmax() for n in near]); zv = np.array([Hz(k, *p) for k, p in zip(lk, V)])
    # Na styku dwoch polaci bierze sie wspolna krawedz: kalenica to nizsza, kosz to wyzsza z dwoch wartosci.
    zD = D[inn][near[:, 0]]; nb = G.query(V, k=21)[1]; wyp = {}; XI, YI = X[inn], Y[inn]
    for k in range(len(pl)):
        m = Li == k
        if m.any():
            for t in range(len(pl)): wyp[k, t] = float(np.median(Hz(t, XI[m], YI[m])-Hz(k, XI[m], YI[m])))
    for a in range(len(V)):
        k = lk[a]
        for t in set(Li[nb[a]])-{k}:
            z = Hz(t, *V[a])
            if abs(z-zv[a]) < .45 and (k, t) in wyp: zv[a] = min(z, zv[a]) if wyp[k, t] > 0 else max(z, zv[a])
    tr = Delaunay(V).simplices; c = V[tr].mean(1); tr = tr[contains_xy(O, c[:, 0], c[:, 1])]
    # Kolory polaci ze zdjecia lotniczego.
    R = max(np.ptp(P[i][0][:, 0]), np.ptp(P[i][0][:, 1]))/2+4; cc = (P[i][0].min(0)+P[i][0].max(0))/2; im = crop(cc[0]-1.5, cc[1]+1.2, R, 5); kol = []
    wx, wy = X*ca-Y*sa+b['o'][0], X*sa+Y*ca+b['o'][1]
    for k in range(len(pl)):
        m = inn & (L == k)
        if im is None or not m.any(): kol.append('8b9198'); continue
        u, v = ((wx[m]-cc[0]+R)*5).astype(int).clip(0, im.shape[1]-1), ((wy[m]-cc[1]+R)*5).astype(int).clip(0, im.shape[0]-1); kol.append('%02x%02x%02x' % tuple(int(t) for t in np.median(im[v, u], 0)[::-1]))
    fk = lk[tr]; f = [[*map(int, t), int(np.bincount(fk[n]).argmax())] for n, t in enumerate(tr)]
    zt = zv[tr]; n_ = np.cross(np.c_[V[tr[:, 1]]-V[tr[:, 0]], zt[:, 1]-zt[:, 0]], np.c_[V[tr[:, 2]]-V[tr[:, 0]], zt[:, 2]-zt[:, 0]]); st = abs(n_[:, 2])/np.linalg.norm(n_, axis=1) < .38
    for n in np.nonzero(st)[0]: f[n][3] = -1
    q = np.array(Q.exterior.coords)[:-1]; q = q[::-1] if Polygon(q).exterior.is_ccw is False else q
    W = [[round(float(Hz(np.bincount(Li[G.query(p, k=3)[1]]).argmax(), *p)), 2) for p in (q[j], q[(j+1) % len(q)])] for j in range(len(q))]
    OUT[i] = {'v': [[round(float(a), 2), round(float(e), 2), round(float(t), 2)] for (a, e), t in zip(V, zv)], 'f': f, 'k': kol, 'nach': [round(math.hypot(*t[:2]), 2) for t in pl], 's': [[round(float(a), 2), round(float(e), 2)] for a, e in q], 'w': W}
    r = zv[:mid.sum()]-zD[:mid.sum()]; print(i, 'polaci', len(pl), 'blad med %.2f p90 %.2f' % (np.median(abs(r)), np.percentile(abs(r), 90)), len(V), len(f), kol, nach, flush=True)
json.dump(OUT, open(sys.argv[4], 'w'), separators=(',', ':'))
