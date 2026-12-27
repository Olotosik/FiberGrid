"""Wazne miejsca Skolyszyna: wlasne modele na wymiar z pomiarow. Uklad: x, y budynku (y w dol mapy), z w gore.
Kamera widzi sciany od strony +x i +y. Korzysta z narzedzi z domy.py (G, mat, dachowka, height, faces)."""
import math


class Loc:
    def __init__(s, b, env):
        s.g = env['G']('dom'); s.mat = env['mat']; s.env = env; s.h = env['height']; s.fc = env['faces']
        ca, sa = math.cos(b['a']), math.sin(b['a'])
        s.W = lambda x, y, z: (x*ca-y*sa, -(x*sa+y*ca), z)
        m = s.mat
        s.dach = env['dachowka'](); s.szyba = m('szyba', '3f6784', .12, .1); s.rama = m('rama', 'f7f7f2', .5); s.papa = m('papa', '7c8288', .8, 0, 0, .08, 2)
        s.kamien = m('cokol', 'a39a8c', .9, 0, 0, .14, 5, .3); s.stal = m('stal', 'b9c0c6', .4, .6); s.drzwi = m('drewno', '7a4b2c', .6, 0, 0, .15, 4)

    def poly(s, pts, z0, z1, m):
        """Graniastoslup; z0, z1: liczba albo funkcja (x, y)."""
        f = lambda z, p: z(*p) if callable(z) else z
        k = len(pts); v = [s.W(*p, f(z0, p)) for p in pts]+[s.W(*p, f(z1, p)) for p in pts]
        return s.g.mesh(v, [tuple(range(k)), tuple(range(k, 2*k))]+[(i, (i+1) % k, k+(i+1) % k, k+i) for i in range(k)], m)

    def box(s, x0, y0, x1, y1, z0, z1, m):
        return s.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1, m)

    def tri(s, pts, m, grub=.2):
        """Plaska polac z punktow 3D."""
        k = len(pts); v = [s.W(x, y, z-grub) for x, y, z in pts]+[s.W(*p) for p in pts]
        s.g.mesh(v, [tuple(range(k)), tuple(range(k, 2*k))]+[(i, (i+1) % k, k+(i+1) % k, k+i) for i in range(k)], m)

    def okno(s, side, c, at, z, w, h, m=None, fr=True, gleb=.09):
        """Okno na scianie: side 'x' (sciana wschodnia, x=c) albo 'y' (poludniowa, y=c); at: polozenie wzdluz sciany."""
        def q(w_, h_, d, z_, m_):
            if side == 'y': s.box(at-w_/2, c-.05, at+w_/2, c+d, z_, z_+h_, m_)
            else: s.box(c-.05, at-w_/2, c+d, at+w_/2, z_, z_+h_, m_)
        if fr: q(w+.22, h+.2, .05, z-.1, s.rama)
        q(w, h, gleb, z, m or s.szyba)
        if fr and w > .8: q(.07, h, gleb+.03, z, s.rama)

    def bryla(s, x0, y0, x1, y1, n, p, sciana, dach=None, o=.5, z0=0):
        """Zwykla bryla z dachem jak w domach."""
        cx, cy, a, b = (x0+x1)/2, (y0+y1)/2, (x1-x0)/2, (y1-y0)/2; f = s.h(n, p, a, b); c = p[3] if n in ('gx', 'gy') else p[2] if n == 'hip' else 0
        sh = lambda k: (lambda x, y: f(x-cx, y-cy)+k)
        for q in s.fc(n, a, b, 0, c): s.poly([(cx+u, cy+v) for u, v in q], z0, sh(-.05), sciana)
        for q in s.fc(n, a, b, o, c): s.poly([(cx+u, cy+v) for u, v in q], sh(-.14), sh(.08), dach or s.dach)
        return lambda x, y: f(x-cx, y-cy)

    def komin(s, x, y, z0, z1, m, w=.45):
        s.box(x-w, y-w, x+w, y+w, z0, z1, m); s.box(x-w-.1, y-w-.1, x+w+.1, y+w+.1, z1, z1+.13, s.kamien)

    def maszt(s, x, y, z0, z1, w=.35, m=None):
        m = m or s.stal
        for dx in (-w, w):
            for dy in (-w, w): s.box(x+dx-.05, y+dy-.05, x+dx+.05, y+dy+.05, z0, z1, m)
        z = z0; k = 0
        while z < z1-.8:
            for a, b in (((-w, -w), (w, -w)), ((w, -w), (w, w)), ((w, w), (-w, w)), ((-w, w), (-w, -w))):
                a, b = (a, b) if k % 2 else (b, a)
                s.tri([(x+a[0], y+a[1], z), (x+b[0], y+b[1], z+.9), (x+b[0], y+b[1], z+1.02), (x+a[0], y+a[1], z+.12)], m, .05)
            z += .9; k += 1
        s.box(x-.05, y-.05, x+.05, y+.05, z1, z1+2.2, m)


def kosciol(b, env):
    s = Loc(b, env); m = s.mat
    bialy = m('bialy', 'f3f2ec', .8, 0, 0, .02, 3); nieb = m('szyba', '2f6fae', .12, .1); roz = m('cokolr', 'c9a598', .9, 0, 0, .2, 4, .3); beton = m('beton', 'c9c6bf', .9, 0, 0, .08, 3)
    H = lambda y: 7.6+(y+16)*4.6/28.6            # polowa szerokosci nawy
    R = lambda y: 14.2+(y+16)*7.2/28.6           # kalenica
    E = lambda y: 10.2+(y+16)*2.3/28.6           # okap
    N, S = -16.0, 12.6
    s.poly([(-H(N), N), (H(N), N), (H(S), S), (-H(S), S)], 0, lambda x, y: E(y)-.1, bialy)
    # Szczyt frontowy i tylny.
    for y in (S, N):
        d = .35 if y == N else -.35
        s.g.mesh([s.W(-H(y), y, E(y)-.2), s.W(H(y), y, E(y)-.2), s.W(0, y, R(y)-.1), s.W(-H(y), y+d, E(y)-.2), s.W(H(y), y+d, E(y)-.2), s.W(0, y+d, R(y)-.1)], [(0, 1, 2), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)], bialy)
    o = 1.0
    for q in (-1, 1):
        k = (R(S)-E(S))/H(S)*o; y0, y1 = N-.2, S+.7
        s.tri([(0, y0, R(y0)+.1), (q*(H(y0)+o), y0, E(y0)-k+.1), (q*(H(y1)+o), y1, E(y1)-k+.1), (0, y1, R(y1)+.1)], s.dach, .28)
    # Prezbiterium.
    ap = [(-7.4, -16), (-6.2, -18.4), (-3.5, -21.1), (3.6, -21.1), (6.5, -18.4), (7.4, -16)]; s.poly(ap, 0, 9.8, bialy)
    ex = [(-8.3, -16), (-7, -18.9), (-3.9, -22), (4, -22), (7.3, -18.9), (8.3, -16)]
    for p, q in zip(ex, ex[1:]): s.tri([(0, -15.6, 14.4), (*p, 9.7), (*q, 9.7)], s.dach, .25)
    # Boki: zebra i wysokie niebieskie okna.
    for i in range(6):
        y = N+2.2+i*4.5; x = H(y); h = E(y)-1.1
        s.box(x-.1, y-.25, x+1.0, y+.25, 0, h+.5, bialy)
        if i < 5: s.okno('x', H(y+2.2)+.02, y+2.25, 2.2, .85, h-3.0, nieb, False, .25)
    s.poly([(-H(S)-.1, S-.1), (H(S)+.1, S-.1), (H(S)+.1, S+.12), (-H(S)-.1, S+.12)], 0, 2.2, roz)
    for q in (-1, 1):
        for x, z1 in ((4.9, 16.3), (8.6, 13.2)): s.okno('y', S+.02, q*x, 3.0, .85, z1-3.0-.9, nieb, False)
    # Wieza.
    x0, x1, y0, y1 = -2.7, 2.9, 10.2, 16.2; t = 31.5
    s.poly([(x0, y0), (x1, y0), (x1, y1-.9), (1.0, y1), (-.8, y1), (x0, y1-.9)], 0, t, bialy)
    s.box(-.75, y1-.3, .95, y1+.35, 0, t+.2, bialy)
    for q in (-1.72, 1.92): s.box(q-.38, y1-.9, q+.38, y1-.28, 8.2, 28.5, nieb)
    s.okno('x', x1, 12.6, 9.5, 1.0, 18.5, nieb, False)
    s.box(x0-.35, y0-.35, x1+.35, y1+.1, t, t+.35, s.dach)
    for a, c in (((x0-.45, y0-.4), (x0-.45, y1-.4)), ((x1+.45, y1-.4), (x1+.45, y0-.4)), ((x0-.45, y1-.4), (.1, y1+.7)), ((.1, y1+.7), (x1+.45, y1-.4)), ((x1+.45, y0-.4), (x0-.45, y0-.4))): s.tri([(*a, t+.25), (*c, t+.25), (.1, 13.4, t+4.2)], s.dach, .2)
    s.box(0, 13.3, .2, 13.5, t+3.5, t+8.6, s.stal); s.box(-1.2, 13.3, 1.4, 13.5, t+6.8, t+7.05, s.stal)
    # Kruchta i schody.
    s.box(-5.6, S, 5.6, 17.6, 0, 1.2, beton); s.box(-4.6, S, 4.6, 16.4, 1.2, 5.0, bialy)
    for q in (-1, 1): s.tri([(0, S, 7.2), (0, 18.3, 7.2), (q*5.9, 18.3, 4.7), (q*5.9, S, 4.7)], s.dach, .2)
    s.g.mesh([s.W(-4.6, 16.4, 5), s.W(4.6, 16.4, 5), s.W(0, 16.4, 6.8)], [(0, 1, 2)], bialy)
    for x in (-5, -1.6, 1.6, 5): s.box(x-.18, 17.3, x+.18, 17.66, 1.2, 5.1, bialy)
    for x, w in ((0, 2.2), (-3.2, 1.4), (3.2, 1.4)): s.okno('y', 16.4, x, 1.2, w, 2.8, s.drzwi, False)
    for i in range(5): s.box(-6.2-i*.1, 17.6+i*.55, 6.2+i*.1, 18.2+i*.55, 0, 1.0-i*.2, beton)
    return s.g


def remiza(b, env):
    s = Loc(b, env); m = s.mat
    krem = m('krem', 'eddcae', .85, 0, 0, .03, 3); czer = m('czerwony', 'b3202a', .5); cok = m('cokolc', 'a5524a', .9); 
    # Garaze z lekko wygietym dachem.
    pr = [(-10.3, -2.5), (4.4, -2.5), (4.4, 20.4), (-9.9, 20.4)]; f = lambda x, y: 6.85-((y-4)/16.4)**2*.95
    n = 10
    for i in range(n):
        y0, y1 = -2.5+22.9*i/n, -2.5+22.9*(i+1)/n
        s.poly([(-10, y0), (4.4, y0), (4.4, y1), (-10, y1)], 0, lambda x, y: f(x, y)-.05, krem)
        s.poly([(-11.2, y0-(.8 if i == 0 else 0)), (5.0, y0-(.8 if i == 0 else 0)), (5.0, y1+(.9 if i == n-1 else 0)), (-11.2, y1+(.9 if i == n-1 else 0))], lambda x, y: f(x, y)-.12, lambda x, y: f(x, y)+.12, s.dach)
    s.box(-10.05, -2.5, 4.5, 20.5, 0, .7, cok)
    for i in range(5): s.okno('x', 4.4, 5.5+i*3.1, 3.4, 1.7, 1.2, None)
    s.okno('x', 4.4, 3.2, .1, 1.2, 2.3, czer, False)
    for i in range(4): s.okno('y', 20.4, -7.6+i*3.2, 2.2, 1.6, 1.5, None)
    # Czesc wysoka z lukiem.
    luk = [(-5.4, -2.6), (-5.5, -8), (-6.5, -12), (-3.6, -15), (0, -19.3), (2.1, -20.7), (6.8, -20.2), (11.2, -18.1), (12.0, -14.4), (11.9, -10.5), (11.4, -7.3), (10.2, -3.8), (8.6, -1.1), (6.2, 1.6), (4.1, 3.3), (-5, 3.3)]
    z = lambda x, y: 9.0+(3.3-y)*.062-max(0, -14-y)*.12
    s.poly(luk, 0, lambda x, y: z(x, y)-.05, krem); s.poly([(x*1.06, (y+8.5)*1.06-8.5) for x, y in luk], lambda x, y: z(x, y)-.14, lambda x, y: z(x, y)+.14, s.dach)
    for (ax, ay), (bx, by) in zip(luk[7:14], luk[8:15]):
        L = math.dist((ax, ay), (bx, by)); t = ((bx-ax)/L, (by-ay)/L); nn = (-t[1], t[0]); cx, cy = (ax+bx)/2, (ay+by)/2
        for zz in (1.5, 5.6):
            for w, d, mm, e in ((1.9, .05, czer, .14), (1.6, .1, s.szyba, 0)):
                q = [(cx+t[0]*w/2*u-nn[0]*0+(-nn[0]*0)+(nn[0]*0), cy+t[1]*w/2*u) for u in (-1, 1)]
                k = -1 if nn[0]*cx+nn[1]*(cy+8) < 0 else 1; o = [(x+nn[0]*k*d, y+nn[1]*k*d) for x, y in q]
                s.poly([q[0], q[1], o[1], o[0]], zz-e, zz+1.6+e, mm)
    s.g.cyl(s.W(-5.6, -12.4, 5.4), 1.9, 10.8, krem, 'z', 24); s.g.cyl(s.W(-5.6, -12.4, 10.9), 2.15, .25, s.papa, 'z', 24)
    s.maszt(-5.6, -12.4, 11, 20, .55, m('maszt', 'd8dcdf', .5, .4))
    return s.g


def urzad(b, env):
    s = Loc(b, env); m = s.mat
    bez = m('bez', 'd9c9a6', .9, 0, 0, .05, 3); pil = m('pilaster', 'c9b184', .9, 0, 0, .05, 3); szary = m('beton', 'c9c6bf', .9, 0, 0, .08, 3)
    f = lambda x, y: 11.55+y*.085
    s.box(-12.7, -5.3, 12.7, 5.3, 0, 11.0, bez); s.box(-12.75, -5.35, 12.75, 5.35, 0, .9, s.kamien)
    s.poly([(-13, -5.6), (13, -5.6), (13, 5.6), (-13, 5.6)], 11.0, lambda x, y: f(x, y)+.35, bez); s.poly([(-12.6, -5.2), (12.6, -5.2), (12.6, 5.2), (-12.6, 5.2)], 11.2, lambda x, y: f(x, y)+.45, s.papa)
    for i in range(13): s.box(-5.2+i*1.49-.14, 5.25, -5.2+i*1.49+.14, 5.62, .9, 11.3, pil)
    for r in range(3):
        for i in range(12):
            if r == 0 and i < 2: continue
            s.okno('y', 5.3, -4.45+i*1.49, 1.7+r*3.25, 1.05, 1.65)
        for y in (-2.6, 2.6): s.okno('x', 12.7, y, 1.7+r*3.25, 1.3, 1.6)
    s.box(-5.4, 5.3, -2.2, 8.3, 0, 1.3, szary); s.okno('y', 5.3, -3.8, 1.3, 2.4, 2.5, None); s.box(-5.6, 5.2, -2.0, 8.4, 4.1, 4.4, s.papa)
    for x in (-5.4, -2.2): s.box(x-.08, 8.1, x+.08, 8.26, 1.3, 4.1, s.stal)
    for i in range(6): s.box(-5.2, 8.3+i*.35, -2.4, 8.7+i*.35, 0, 1.1-i*.2, szary)
    tab = m('tablica', 'b5262e', .5)
    s.okno('y', 5.3, -8.4, 2.4, .9, 2.4, tab, False)
    for i, (h, c) in enumerate((('ec', '2f4fa5'), ('pl', 'e8e8ea'))): s.box(-11.2+i*.8, 5.3, -10.6+i*.8, 5.5, 3.6, 4.9, m('flaga'+h, c, .8))
    s.box(-10.4, 5.3, -9.8, 5.51, 3.6, 4.25, m('flagacz', 'cf2030', .8))
    # Maszt i bocianie gniazdo.
    s.box(-.1, -.4, .1, -.2, 12, 20, s.stal)
    for a in range(4): s.box(4.2+1.1*(a % 2), -1.0+1.1*(a//2), 4.32+1.1*(a % 2), -.88+1.1*(a//2), 11.6, 14.0, s.stal)
    gn = m('gniazdo', '6b5236', .95, 0, 0, .35, 9, .8); s.g.cyl(s.W(4.8, -.4, 14.2), 1.25, .55, gn, 'z', 18)
    bc = m('bialy', 'f3f2ec', .8, 0, 0, .02, 3); cz = m('czarny', '26282b', .7); cr = m('dziob', 'd8452a', .6)
    s.box(4.4, -.6, 5.1, -.2, 15.1, 15.55, bc); s.box(4.15, -.55, 4.6, -.25, 15.15, 15.45, cz); s.box(5.0, -.48, 5.14, -.32, 15.4, 16.1, bc); s.box(5.1, -.44, 5.65, -.36, 15.95, 16.05, cr)
    for x in (4.65, 4.85): s.box(x-.03, -.43, x+.03, -.37, 14.4, 15.1, cr)
    return s.g


def policja(b, env):
    s = Loc(b, env); bi = s.mat('bialy', 'f3f2ec', .8, 0, 0, .02, 3); nb = s.mat('niebieski', '2536a8', .5)
    s.bryla(-4.6, -7.0, 3.4, 6.2, 'hip', [6.9, 4.4, 4.0], bi, o=.6); s.bryla(-1.5, -1.2, 5.4, 6.2, 'hip', [6.7, 4.4, 3.6], bi, o=.6)
    s.box(-4.65, -7.05, 3.45, 6.25, 0, .5, s.kamien); s.box(0, -1.25, 5.45, 6.25, 0, .5, s.kamien)
    for x in (-3.2, 3.9): s.okno('y', 6.2, x, 1.4, 1.3, 1.5)
    s.okno('y', 6.2, -.4, .5, 1.2, 2.3, s.mat('drzwic', '3c4149', .5), False); s.box(-1.4, 6.2, .6, 7.4, 2.95, 3.12, s.stal)
    s.box(-1.8, 6.2, 1.0, 7.8, 0, .5, s.kamien); s.box(1.0, 6.9, 5.2, 7.8, 0, .28, s.kamien)
    s.okno('y', 6.2, 1.75, 3.05, 1.7, .5, nb, False)
    for y in (1.0, 4.2): s.okno('x', 5.4, y, 1.4, 1.2, 1.5)
    for y in (-5.2, -3): s.okno('x', 3.4, y, 1.4, 1.1, 1.5)
    s.komin(-1.8, -1, 5.5, 8.2, bi); s.komin(.6, 1.6, 5.5, 8.0, bi); s.maszt(-.4, 3.4, 6.2, 14.5, .22)
    return s.g


def policja_garaz(b, env):
    s = Loc(b, env); bi = s.mat('bialy', 'f3f2ec', .8, 0, 0, .02, 3); p = b['parts'][0]; a, c = max(p[2], 3.2), max(p[3], 3.2)
    s.bryla(-a, -c, a, c, 'hip', [4.7, 2.7, min(a, c)], bi, o=.6); s.box(-a-.05, -c-.05, a+.05, c+.05, 0, .4, s.kamien)
    for x in (-1.6, 1.6): s.okno('y', c, x, 1.2, .9, .9)
    s.okno('x', a, 0, 1.2, .9, .9)
    return s.g


def szkola(b, env):
    s = Loc(b, env); m = s.mat
    jas = m('jasny', 'dcd8d0', .85, 0, 0, .04, 2); cie = m('ciemny', 'a6a39d', .9, 0, 0, .08, 3); beton = m('beton', 'c9c6bf', .9, 0, 0, .08, 3); cz = m('cegla', 'a8583f', .85, 0, 0, .14, 7, .2)
    s.bryla(-14.8, -5.6, 27.3, 7.3, 'gx', [13.8, 10.2, 11.2, .6], jas, o=.6); s.bryla(-28.3, -10, -15.4, 3.0, 'gx', [14.1, 10.6, 11.2, .6], cie, o=.6)
    s.bryla(-18.9, -5.5, -14.6, 1.6, 'flat', [9.6], jas, s.papa, .2)
    s.box(-14.85, -5.65, 27.35, 7.35, 0, 1.5, s.kamien); s.box(-28.35, -10.05, -15.35, 3.05, 0, 1.3, s.kamien)
    for i in range(14):
        x = -12.9+i*2.93
        for z in (2.9, 6.6): s.okno('y', 7.3, x, z, 1.45, 2.0)
        s.okno('y', 7.35, x, .55, 1.0, .6, None, False)
    for x in (-26.2, -21.9, -17.6):
        for z in (2.6, 6.2): s.okno('y', 3.0, x, z, 1.7, 1.9)
        s.okno('y', 3.0, x, 9.5, 1.3, .8)
    for y in (-3, 1.2, 4.6):
        for z in (2.9, 6.6): s.okno('x', 27.3, y, z, 1.4, 2.0)
    s.okno('y', 1.6, -16.6, .2, 1.9, 2.7, None); s.box(-18.8, 1.5, -14.8, 4.4, 3.3, 3.55, s.papa); s.okno('y', 1.6, -16.6, 5.6, 2.6, 1.8)
    for i in range(3): s.box(-18.4, 1.6+i*.5, -15, 2.3+i*.5, 0, .55-i*.18, beton)
    for x in (-10, 1, 11, 21): s.komin(x, -.4, 12, 15, cz, .5)
    for x in (-25, -19): s.komin(x, -3, 12, 15.2, cz, .5)
    return s.g


def przedszkole(b, env):
    s = Loc(b, env); m = s.mat
    krem = m('krem2', 'ece6cf', .85, 0, 0, .03, 3); zie = m('zielpas', 'b9bf3a', .7); nie = m('niebpas', 'a9b9c4', .7); beton = m('beton', 'c9c6bf', .9, 0, 0, .08, 3)
    f = lambda x, y: 5.75-abs(y+1)*.07
    s.box(-16.2, -6.2, 16.3, 6.2, 0, 5.2, krem); s.poly([(-16.6, -6.6), (16.7, -6.6), (16.7, 6.6), (-16.6, 6.6)], 5.1, lambda x, y: f(x, y)+.12, s.papa)
    s.box(-16.25, -6.25, 16.35, 6.25, 0, .7, s.kamien)
    def pasy(side, c, a0, a1):
        x = a0; k = 0
        while x < a1-.3: s.okno(side, c, x+.3, 1.7, .6, 1.9, (zie, nie, zie, krem)[k % 4], False, .03); x += .62; k += 1
    pasy('y', 6.2, -15.8, 16); pasy('x', 16.3, -5.8, 5.8)
    for x in (-13.6, -11, -8.4, -3.6, -1, 1.6, 6.4, 9, 11.6): s.okno('y', 6.2, x, 1.65, 1.9, 2.0)
    for y in (-3.6, 0, 3.6): s.okno('x', 16.3, y, 1.65, 1.8, 2.0)
    s.okno('y', 6.2, 14.4, .7, 1.4, 2.6, None); s.box(13.2, 6.2, 15.8, 8, 0, .7, beton); s.box(13, 6.1, 16, 8, 3.6, 3.8, s.papa)
    for i in range(4): s.box(13.3, 8+i*.35, 15.7, 8.4+i*.35, 0, .6-i*.15, beton)
    s.komin(-6, -1, 5, 7.3, m('ceglaj', 'c98a4e', .85, 0, 0, .14, 7, .2), .55)
    return s.g


def kaplica(b, env):
    s = Loc(b, env); kr = s.mat('kremj', 'f0ead6', .85, 0, 0, .02, 3)
    s.bryla(-9.2, -4.6, 7.4, 4.9, 'gx', [9.6, 4.6, 4.6, 0], kr, o=.7); s.bryla(-7.2, -8.0, -1.6, 8.2, 'gy', [8.6, 5.0, 5.0, 0], kr, o=.7)
    s.box(-9.25, -4.65, 7.45, 4.95, 0, .4, s.kamien); s.box(-7.25, -8.05, -1.55, 8.25, 0, .4, s.kamien)
    s.bryla(8.0, -4.6, 11.6, 5.0, 'hip', [5.6, 3.6, 2.2], s.stal, o=.5, z0=3.4)
    for y in (-4, 0, 4.4): s.box(11, y-.18, 11.36, y+.18, 0, 3.6, kr)
    s.okno('x', 7.4, .1, .2, 2.0, 2.8, s.drzwi, False)
    for x in (0, 2.6, 5.2): s.okno('y', 4.9, x, 1.5, .9, 2.6)
    s.okno('y', 8.2, -4.4, 1.5, 1.2, 4.2); s.okno('x', 7.4, .1, 6.2, .9, 1.2)
    s.box(-1.2, -.35, -.5, .35, 9.4, 11.0, s.stal); s.tri([(-1.4, -.5, 11), (-.3, -.5, 11), (-.85, 0, 13)], s.stal, .1); s.tri([(-.3, -.5, 11), (-.3, .6, 11), (-.85, 0, 13)], s.stal, .1); s.tri([(-.3, .6, 11), (-1.4, .6, 11), (-.85, 0, 13)], s.stal, .1)
    s.box(-.9, -.05, -.8, .05, 12.8, 14.4, s.stal); s.box(-1.25, -.05, -.45, .05, 13.7, 13.8, s.stal)
    return s.g


def dworzec(b, env):
    s = Loc(b, env); zo = s.mat('zolty', 'e3c377', .85, 0, 0, .05, 3); cz = s.mat('cegla', 'a8583f', .85, 0, 0, .14, 7, .2)
    p = max(b['parts'], key=lambda q: q[2]*q[3]); a, c = p[2], p[3]; x, y = p[0], p[1]; lo = min(a, c)
    s.bryla(x-a, y-c, x+a, y+c, 'hip', [max(8.6, p[5][0]), 6.1, lo*.9], zo, o=.8); s.box(x-a-.06, y-c-.06, x+a+.06, y+c+.06, 0, .8, s.kamien)
    for side, e, h, w in (('y', y+c, a, x), ('x', x+a, c, y)):
        n = max(2, int(2*h/2.7))
        for i in range(n):
            t = w-h+(i+.5)*2*h/n
            if side == 'y' and i == n//2: s.okno(side, e, t, .3, 1.5, 2.6, s.drzwi, False)
            else: s.okno(side, e, t, 1.3, 1.2, 1.8)
            s.okno(side, e, t, 4.1, 1.0, 1.3)
    s.komin(x-a*.35, y, 7, 10.6, cz, .6); s.komin(x+a*.35, y, 7, 10.4, cz, .6)
    return s.g


def trybuna(b, env):
    """Zadaszona trybuna stadionu: rzedy siedzen pod czerwonym dachem, otwarta w strone boiska (+x)."""
    s = Loc(b, env); be = s.mat('beton', 'c9c6bf', .9, 0, 0, .08, 3); si = s.mat('siedzenia', '3f79b5', .6); wa = s.mat('jasny', 'dcd8d0', .85, 0, 0, .04, 2)
    a, c = b['parts'][0][2], b['parts'][0][3]
    s.box(-a, -c, -a+2.6, c, 0, 3.4, wa)
    for i in range(4):
        x = -a+2.6+i*.95; s.box(x, -c, x+.95, c, 0, 2.3-i*.55, be); s.box(x+.2, -c+.3, x+.65, c-.3, 2.3-i*.55, 2.65-i*.55, si)
    s.poly([(-a-.4, -c-.4), (a+.3, -c-.4), (a+.3, c+.4), (-a-.4, c+.4)], lambda x, y: 4.2+x*.07, lambda x, y: 4.42+x*.07, s.dach)
    for i in range(6): s.box(a-.3, -c+i*2*c/5-.07, a-.16, -c+i*2*c/5+.07, 0, 4.4, s.stal)
    return s.g


def dom296(b, env):
    """Dom ze zdjec od wlasciciela: kremowy tynk, brazowe okna, czerwony cokol, granitowe schody od wschodu."""
    s = Loc(b, env); m = s.mat
    tynk = m('kremt', 'e8d3a6', .9, 0, 0, .03, 4); cok = m('cokolcz', '9c4a4a', .9, 0, 0, .3, 5, .5); br = m('braz', '3f2721', .5); jas = m('opaska', 'efe6cf', .85); gr = m('granit', 'b9b5b8', .7, 0, 0, .18, 14); cz = m('czarny', '26282b', .5)
    a, c = 5.42, 5.07
    f = s.bryla(-a, -c, a, c, 'hip', [9.6, 6.6, 5.07], tynk, o=.75)
    s.box(-a-.07, -c-.07, a+.07, c+.07, 0, .75, cok)
    for x, y in ((a+.07, -c-.07), (a+.07, c+.07), (-a-.07, c+.07)): s.box(x-.35 if x > 0 else x, y if y < 0 else y-.35, x if x > 0 else x+.35, y+.35 if y < 0 else y, 0, 1.15, cok)

    def okno(side, e, t, z, w=1.35, h=1.4):
        s.okno(side, e, t, z-.12, w+.34, h+.26, jas, False, .04); s.okno(side, e, t, z-.03, w+.08, h+.06, br, False, .07); s.okno(side, e, t, z+.03, w-.06, h-.26, s.szyba, False, .1); s.okno(side, e, t, z, .09, h-.2, br, False, .13)
    okno('x', a, -.1, 1.25); okno('x', a, -.1, 4.15)
    for x in (-2.6, 2.6):
        okno('y', c, x, 1.25); okno('y', c, x, 4.15)
    # Drzwi, schody i daszek od wschodu, blisko polnocnego rogu.
    y = -2.7
    s.okno('x', a, y, 1.42, 1.3, 2.3, jas, False, .04); s.okno('x', a, y, 1.42, 1.0, 2.1, br, False, .08); s.okno('x', a, y+.12, 1.65, .16, 1.6, s.szyba, False, .1)
    s.box(a, y-.95, a+1.1, y+.95, 1.25, 1.42, gr)
    for i in range(8): s.box(a+1.0+i*.29, y-.8, a+1.32+i*.29, y+.8, 0, 1.42-(i+1)*.158, gr)
    for q in (-.88, .88):
        s.tri([(a+1.05, y+q-.03, 2.4), (a+3.4, y+q-.03, 1.05), (a+3.4, y+q+.03, 1.05), (a+1.05, y+q+.03, 2.4)], s.stal, .07); s.box(a+.05, y+q-.03, a+1.05, y+q+.03, 2.34, 2.4, s.stal)
        for k in range(3): s.tri([(a+1.05, y+q-.015, 2.15-k*.25), (a+3.4, y+q-.015, .8-k*.25), (a+3.4, y+q+.015, .8-k*.25), (a+1.05, y+q+.015, 2.15-k*.25)], s.stal, .03)
        for x, z0, z1 in ((a+.1, 1.42, 2.4), (a+1.05, 1.4, 2.4), (a+2.2, .7, 1.75), (a+3.35, 0, 1.08)): s.box(x-.03, y+q-.03, x+.03, y+q+.03, z0, z1, s.stal)
    s.poly([(a, y-1.5), (a+1.5, y-1.5), (a+1.5, y+1.5), (a, y+1.5)], lambda x, y_: 3.95-(x-a)*.12, lambda x, y_: 4.3-(x-a)*.24, s.dach)
    s.box(a, y-1.45, a+1.42, y+1.45, 3.76, 3.86, cz)
    # Rynny i rury spustowe.
    for x, y_ in ((a+.06, -c+.25), (a+.06, c-.2), (-a+.2, c+.06)): s.box(x-.06, y_-.06, x+.06, y_+.06, 0, 6.5, cz)
    # Piec okien dachowych: trzy od poludnia, po jednym od wschodu i zachodu.
    def dachowe(x, y_, bok, w=.78, h=1.2):
        for e, up, mm in ((.09, .13, br), (0, .17, s.szyba)):
            u, v = w/2+e, h/2+e
            q = [(x-u, y_-v), (x+u, y_-v), (x+u, y_+v), (x-u, y_+v)] if bok == 'y' else [(x-v, y_-u), (x+v, y_-u), (x+v, y_+u), (x-v, y_+u)]
            s.tri([(X, Y, f(X, Y)+up) for X, Y in q], mm, .1)
    dachowe(.45, 3.1, 'y'); dachowe(1.5, 3.1, 'y'); dachowe(-1.6, 2.4, 'y'); dachowe(3.2, .6, 'x'); dachowe(-3.3, -.2, 'x')
    k = m('kominj', 'd8cdb6', .85, 0, 0, .05, 4)
    for x, y_ in ((2.14, -.6), (-1.0, -2.4)): s.komin(x, y_, 7.6, 10.3, k, .38)
    return s.g


def garaz296(b, env):
    s = Loc(b, env); t = s.mat('kremt', 'e8d3a6', .9, 0, 0, .03, 4); pv = s.mat('fotowolt', '1d2c4d', .15, .3); al = s.mat('stal', 'b9c0c6', .4, .6)
    f = s.bryla(-4.34, -2.62, 4.34, 2.62, 'gx', [4.9, 3.1, 3.1, 0], t, o=.4); s.box(-4.4, -2.7, 4.4, 2.7, 0, .4, s.kamien)
    for i in range(6):
        for j in range(2):
            x, y = -3.4+i*1.2, .35+j*1.1; q = [(x, y), (x+1.12, y), (x+1.12, y+1.02), (x, y+1.02)]
            s.tri([(X, Y, f(X, Y)+.16) for X, Y in q], al, .06); s.tri([(X+(.04 if X == x else -.04), Y+(.04 if Y == y else -.04), f(X, Y)+.2) for X, Y in q], pv, .05)
    s.okno('x', 4.34, 0, .05, 2.5, 2.2, s.mat('brama', '8a9299', .5, .2), False); s.okno('y', 2.62, -2, 1.1, 1.0, .9); s.okno('y', 2.62, 1.6, .05, .95, 2.1, s.drzwi, False)
    return s.g


def wiata296(b, env):
    s = Loc(b, env); w = s.mat('drewno', '7a4b2c', .6, 0, 0, .15, 4)
    s.bryla(-1.9, -2.3, 1.9, 2.3, 'gy', [3.6, 2.5, 2.5, 0], w, o=.45, z0=2.2)
    for x in (-1.8, 0, 1.8):
        for y in (-2.2, 2.2): s.box(x-.08, y-.08, x+.08, y+.08, 0, 2.3, w)
    s.box(-1.85, -2.25, -1.75, 2.25, 0, 2.2, w); s.box(-1.85, -2.25, 1.85, -2.15, 0, 2.2, w); s.box(1.76, -2.2, 1.84, 2.2, 0, .95, w); s.box(-.9, -1.1, .9, 1.1, .68, .76, w)
    return s.g


def bramka(b, env):
    """Bramka pilkarska, slupki wzdluz x, siatka w strone -y."""
    s = Loc(b, env); w = s.mat('biel', 'fbfaf4', .5); si = s.mat('siatka', 'e4e8ea', .8); g = .09
    for x in (-3.7, 3.7):
        s.box(x-g, -g, x+g, g, 0, 2.5, w); s.box(x-.05, -1.8, x+.05, 0, .02, .12, w); s.tri([(x, 0, 2.5), (x, -1.8, .1), (x+.08, -1.8, .1), (x+.08, 0, 2.5)], w, .06)
    s.box(-3.7-g, -g, 3.7+g, g, 2.4, 2.58, w); s.box(-3.7, -1.85, 3.7, -1.75, .02, .12, w)
    for i in range(1, 15):
        x = -3.7+i*7.4/15; s.tri([(x, 0, 2.45), (x, -1.8, .1), (x+.035, -1.8, .1), (x+.035, 0, 2.45)], si, .03)
    for i in range(1, 6): z = 2.45-i*.4; y = -1.8*i/6; s.box(-3.7, y-.02, 3.7, y+.02, z, z+.035, si)
    return s.g


def zjezdzalnia(b, env):
    s = Loc(b, env); w = s.mat('drewno', '7a4b2c', .6, 0, 0, .15, 4); zo = s.mat('zolty', 'f0b92b', .5); ni = s.mat('niebieski', '2a6fc4', .5); cz = s.mat('czerwony', 'cc3a30', .5)
    for x in (-.8, .8):
        for y in (-.8, .8): s.box(x-.08, y-.08, x+.08, y+.08, 0, 3.2, w)
    s.box(-.9, -.9, .9, .9, 1.4, 1.52, w)
    for q in (-1, 1): s.tri([(0, -1.2, 4.0), (0, 1.2, 4.0), (q*1.2, 1.2, 3.0), (q*1.2, -1.2, 3.0)], cz, .1)
    s.tri([(.85, -.35, 1.55), (.85, .35, 1.55), (3.6, .35, .25), (3.6, -.35, .25)], zo, .08)
    for y in (-.4, .4): s.tri([(.85, y-.05, 1.85), (.85, y+.05, 1.85), (3.6, y+.05, .5), (3.6, y-.05, .5)], zo, .3)
    for i in range(5): s.box(-1.7+i*.17, -.35, -1.5+i*.17, .35, .28*i, .28*i+.1, ni)
    return s.g


def hustawka(b, env):
    s = Loc(b, env); ni = s.mat('niebieski', '2a6fc4', .5); cz = s.mat('czerwony', 'cc3a30', .5)
    for x in (-2, 2):
        for y in (-1, 1): s.tri([(x-.07, 0, 2.6), (x+.07, 0, 2.6), (x+.07, y, .05), (x-.07, y, .05)], ni, .14)
    s.box(-2.1, -.07, 2.1, .07, 2.52, 2.66, ni)
    for x in (-.9, .9):
        for d in (-.25, .25): s.box(x+d-.02, -.02, x+d+.02, .02, .55, 2.55, s.stal)
        s.box(x-.32, -.16, x+.32, .16, .5, .57, cz)
    return s.g


def _belka(s, p, q, w, m, h=None):
    """Ukosna belka od p do q (x, y, z) o szerokosci w i wysokosci h, w plaszczyznie pionowej przez obie kropki."""
    h = h or w; d = [q[i]-p[i] for i in range(3)]; l = math.hypot(d[0], d[1]) or 1e-6; L = math.sqrt(sum(v*v for v in d))
    n = (-d[1]/l*w/2, d[0]/l*w/2, 0); u = (-d[0]/l*d[2]/L*h/2, -d[1]/l*d[2]/L*h/2, l/L*h/2)
    v = [s.W(*(c[i]+a*n[i]+b*u[i] for i in range(3))) for c in (p, q) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    s.g.mesh(v, [(0, 1, 2, 3), (7, 6, 5, 4)]+[(i, (i+1) % 4, 4+(i+1) % 4, 4+i) for i in range(4)], m)


def _kopiec(s, x, y, r, h, m, seed=1, n=22):
    import random
    q = random.Random(seed); v = [s.W(x, y, h)]; f = []
    for k, (rr, hh) in enumerate(((.45, .72), (.8, .3), (1.0, 0))):
        for i in range(n):
            a = i/n*math.tau; j = r*rr*(1+q.uniform(-.12, .12)); v.append(s.W(x+j*math.cos(a), y+j*math.sin(a), h*hh*(1+q.uniform(-.2, .2))))
    f += [(0, 1+i, 1+(i+1) % n) for i in range(n)]
    for k in range(2): f += [(1+k*n+i, 1+(k+1)*n+i, 1+(k+1)*n+(i+1) % n, 1+k*n+(i+1) % n) for i in range(n)]
    s.g.mesh(v, f, m, smooth=True)


def koparka(b, env):
    """Koparka gasienicowa przy wykopie. poz 0-3: lyzka coraz glebiej. Skala 1.35, zeby byla czytelna na mapie."""
    s = Loc(b, env); m = s.mat; K = 1.35; W0 = s.W; s.W = lambda x, y, z: W0(x*K, y*K, z*K)
    zol = m('kzolty', 'f0ab1c', .45, 0, 0, .04, 5); cza = m('kczarny', '25282c', .7); sza = m('kszary', '6b7278', .5, .3); zie = m('ziemia', '6b4a30', .95, 0, 0, .3, 7, .8); dol = m('dol', '38261a', 1); szk = m('szyba', '3f6784', .12, .1); cz = m('kczerw', 'd8402c', .5)
    s.poly([(3.6, -1.5), (7.6, -1.3), (7.8, 1.2), (3.7, 1.4)], -.02, .06, dol); _kopiec(s, 5.6, -3.4, 2.1, 1.5, zie, 3); _kopiec(s, 3.4, 2.4, .9, .45, zie, 5)
    for y in (-1.25, 1.25):
        s.box(-1.9, y-.34, 1.9, y+.34, .18, .82, cza); s.box(-1.6, y-.36, 1.6, y+.36, .36, .64, sza)
        for x in (-1.9, 1.9): s.g.cyl(s.W(x, y, .5), .43, .92, cza, 'y', 18)
    s.box(-1.0, -.9, 1.0, .9, .55, .95, sza)
    s.box(-2.3, -1.25, 1.2, 1.25, .95, 1.95, zol); s.box(-2.45, -1.15, -1.5, 1.15, 1.0, 2.15, cza); s.box(-1.5, -1.2, -.2, .1, 1.95, 2.25, zol)
    s.box(-.2, .1, 1.35, 1.22, 1.3, 3.0, zol); s.box(-.05, 1.2, 1.2, 1.27, 1.95, 2.85, szk); s.box(1.33, .22, 1.41, 1.1, 1.6, 2.85, szk); s.box(-.3, 0, 1.5, 1.32, 3.0, 3.12, zol); s.g.cyl(s.W(.1, .4, 3.25), .12, .2, cz, 'z', 12)
    k = b.get('poz', 0)/3; e = (3.4+.35*k, -.35, 4.3-.55*k); w = (5.2-.25*k, -.35, 2.3-1.55*k)
    _belka(s, (1.0, -.35, 1.9), (2.1, -.35, 3.9-.25*k), .42, zol, .6); _belka(s, (2.0, -.35, 3.85-.25*k), e, .4, zol, .52); _belka(s, (1.4, -.35, 2.0), (2.2, -.35, 3.4-.25*k), .16, sza)
    _belka(s, (e[0]-.4, -.35, e[2]+.1), w, .32, zol, .42); _belka(s, (2.5, -.35, 4.3-.35*k), (e[0]-.1, -.35, e[2]+.35), .14, sza)
    x, z = w[0], w[2]; q = [(x+.15, z+.1), (x+.5, z-.55), (x+.1, z-1.0), (x-.6, z-.85), (x-.75, z-.35)]
    v = [s.W(a, y, max(c, -.3)) for y in (-.85, .15) for a, c in q]; s.g.mesh(v, [tuple(range(5)), tuple(range(9, 4, -1))]+[(i, (i+1) % 5, 5+(i+1) % 5, 5+i) for i in range(5)], sza)
    if b.get('poz', 0) < 2: _kopiec(s, x-.2, -.35, .001, .001, zie)
    return s.g


def kuna(b, env):
    """Kuna domowa: brazowe futro, kremowy krawat, puszysty ogon. Powiekszona, zeby bylo ja widac. poz 0/1: ruch glowy i ogona."""
    s = Loc(b, env); m = s.mat; fu = m('futro', '6e4327', .95, 0, 0, .2, 12, .6); ci = m('futroc', '4a2b19', .95, 0, 0, .2, 12, .6); kr = m('krawat', 'f4e6bd', .9); no = m('nos', '2a1712', .4); ok = m('oko', '0c0a0a', .1); uc = m('ucho', 'd9a98c', .9); ka = m('kabel', '15181b', .5); sw = m('swiatlo', '3fd8ff', .3, 0, 2.5)
    k = b.get('poz', 0); I = lambda x, y, z, r, mm, sq=1: s.g.ico(s.W(x, y, z), r, mm, 3, sq)
    for i in range(9): t = i/8; I(-2.2+3.6*t, 0, 1.75+.35*math.sin(t*math.pi), .92-.18*abs(t-.4), fu)
    for i in range(8): t = i/7; I(-2.6-2.7*t, .5*math.sin(t*2.6)*(1 if k else -.6), 1.7+1.5*t*t+.3*k*t, .52+.34*math.sin(t*math.pi), ci if t > .55 else fu)
    for x, y in ((-1.7, .5), (-1.7, -.5), (1.2, .5), (1.2, -.5)):
        I(x, y, 1.1, .5, fu); I(x+.05, y, .55, .32, ci); I(x+.25, y, .2, .3, ci, .7)
    hz = 2.55-.55*k; hx = 2.5
    for i in range(4): t = i/3; I(1.4+(hx-1.4)*t, 0, 2.0+(hz-2.0)*t, .74, fu)
    I(1.75, 0, 1.5, .62, kr); I(2.15, 0, hz-.62, .5, kr)
    I(hx, 0, hz, .86, fu); I(hx+.75, 0, hz-.2, .46, fu); I(hx+1.05, 0, hz-.26, .3, kr); I(hx+1.33, 0, hz-.15, .15, no)
    for y in (-.55, .55): I(hx-.2, y, hz+.72, .33, ci); I(hx-.08, y*1.02, hz+.72, .21, uc); I(hx+.62, y*.62, hz+.2, .14, ok)
    # Przegryziony kabel z urwanym koncem.
    for a, c in (((5.6, -1.8, .15), (4.5, -.7, .3)), ((4.5, -.7, .3), (3.75, -.05, hz-.45)), ((2.6, 1.5, .15), (4.4, 2.3, .15))): _belka(s, a, c, .2, ka)
    I(2.55, 1.45, .2, .17, sw); I(3.75, -.02, hz-.42, .15, sw)
    return s.g


def _plac(s, dom, seed):
    """Rozjezdzona ziemia pod budowa i zapas materialow. Zwraca skrajne wymiary domu."""
    import random
    q = random.Random(seed); x0, x1 = min(c[0]-c[2] for c in dom), max(c[0]+c[2] for c in dom); y0, y1 = min(c[1]-c[3] for c in dom), max(c[1]+c[3] for c in dom)
    m = s.mat; zi = m('grunt', '9a7a52', .95, 0, 0, .22, 1.2, .8); n = 26; w = []
    for i in range(n):
        a = i/n*math.tau; c, d = math.cos(a), math.sin(a); k = (abs(c)**4+abs(d)**4)**-.25*q.uniform(.93, 1.05); w.append(((x0+x1)/2+c*k*((x1-x0)/2+2.1), (y0+y1)/2+d*k*((y1-y0)/2+2.1)))
    s.poly(w, -.03, .05, zi)
    _kopiec(s, x0-1.0, y0+.8, 1.7, 1.3, m('ziemia', '6b4a30', .95, 0, 0, .3, 7, .8), seed); _kopiec(s, x1+1.1, y1-1.2, 1.15, .8, m('piasek', 'dcc58e', .95, 0, 0, .1, 6, .5), seed+1)
    pal = m('paleta', 'b08a55', .85); pus = m('pustak', 'c9653f', .9, 0, 0, .1, 4)
    for i in range(3):
        x = x0+1.0+i*1.5; y = y1+1.15; s.box(x-.55, y-.45, x+.55, y+.45, .05, .18, pal)
        if i < 2: s.box(x-.5, y-.4, x+.5, y+.4, .18, .18+.35*(3-i), pus)
    for i in range(5): s.box(x1-3.2, y1+.8+i*.17, x1-.2, y1+.93+i*.17, .06, .24+.05*(i % 2), pal)
    return x0, x1, y0, y1


def budowa0(b, env):
    """Etap 1: ziemia, lawy fundamentowe i zbrojenie."""
    s = Loc(b, env); m = s.mat; _plac(s, b['dom'], b.get('nr', 1)); be = m('beton', 'b9bbb8', .9, 0, 0, .08, 5, .2); pr = m('pret', '8a4a30', .7, .4); dn = m('chudziak', '9b9c98', .95, 0, 0, .1, 3)
    for i, (cx, cy, a, c, *_) in enumerate(b['dom']):
        e = .015*i; s.box(cx-a+.05, cy-c+.05, cx+a-.05, cy+c-.05, .02, .2+e, dn)
        for q in ((cx-a, cy-c, cx+a, cy-c+.4), (cx-a, cy+c-.4, cx+a, cy+c), (cx-a, cy-c+.4, cx-a+.4, cy+c-.4), (cx+a-.4, cy-c+.4, cx+a, cy+c-.4)): s.box(*q, 0, .62+e, be)
        if a > 3: s.box(cx-.2, cy-c, cx+.2, cy+c, 0, .6, be)
        for x in (-1, 1):
            for y in (-1, 1): s.box(cx+x*(a-.2)-.06, cy+y*(c-.2)-.06, cx+x*(a-.2)+.06, cy+y*(c-.2)+.06, .6, 1.5, pr)
    return s.g


def budowa1(b, env):
    """Etap 2: mury z pustakow, otwory okienne, strop i wiezba dachowa."""
    s = Loc(b, env); m = s.mat; _plac(s, b['dom'], b.get('nr', 1)); mur = m('mur', 'cf7449', .9, 0, 0, .12, 5, .3); be = m('beton', 'b9bbb8', .9, 0, 0, .08, 5, .2); ot = m('otwor', '2c2522', 1); dr = m('krokiew', 'd2a566', .8, 0, 0, .1, 4)
    for i, (cx, cy, a, c, n, p, *_) in enumerate(b['dom']):
        eav = (p[0] if n == 'flat' else p[1])-.02*i
        for q in ((cx-a, cy-c, cx+a, cy-c+.3), (cx-a, cy+c-.3, cx+a, cy+c), (cx-a, cy-c+.3, cx-a+.3, cy+c-.3), (cx+a-.3, cy-c+.3, cx+a, cy+c-.3)): s.box(*q, 0, eav-.12, mur)
        s.box(cx-a-.02, cy-c-.02, cx+a+.02, cy+c+.02, 0, .5, be); s.box(cx-a+.1, cy-c+.1, cx+a-.1, cy+c-.1, eav-.45, eav-.2, be)
        for f in range(max(1, int((eav+.4)/2.9))):
            z = 1.2+f*2.85
            if f: s.box(cx-a-.03, cy-c-.03, cx+a+.03, cy+c+.03, z-1.45, z-1.2, be)
            for side, L, o in (('y', a, cx), ('x', c, cy)):
                k = max(1, int(2*L/3.1))
                for j in range(k):
                    # Otwor na wylot: widac go na obu przeciwleglych scianach.
                    dz = side == 'y' and j == k//2 and f == 0; q = o+(j-(k-1)/2)*2*L/k; w = .55 if dz else .65; z0, z1 = (.52, 2.6) if dz else (z, z+1.35)
                    s.box(*((q-w, cy-c-.02, q+w, cy+c+.02) if side == 'y' else (cx-a-.02, q-w, cx+a+.02, q+w)), z0, z1, ot)
        if n in ('gx', 'gy'):
            L, H = (a, c) if n == 'gx' else (c, a); P = (lambda u, v, z: (cx+u, cy+v, z)) if n == 'gx' else (lambda u, v, z: (cx+v, cy+u, z)); k = int(2*L/1.0)
            for j in range(k+1):
                u = -L+.1+j*(2*L-.2)/k
                for d in (-1, 1): _belka(s, P(u, d*(H+.45), eav-.3), P(u, 0, p[0]), .13, dr, .2)
                _belka(s, P(u, -H*.5, (eav+p[0])/2-.1), P(u, H*.5, (eav+p[0])/2-.1), .1, dr, .16)
            _belka(s, P(-L, 0, p[0]-.05), P(L, 0, p[0]-.05), .16, dr, .22)
        elif n == 'hip':
            r = p[2]; al = a >= c; R = max(a, c)-r; ends = [((-R, 0) if al else (0, -R)), ((R, 0) if al else (0, R))]
            _belka(s, (cx+ends[0][0]-.01, cy+ends[0][1], p[0]), (cx+ends[1][0]+.01, cy+ends[1][1], p[0]), .16, dr, .22)
            for x in (-1, 1):
                for y in (-1, 1): e = ends[(x if al else y) > 0]; _belka(s, (cx+x*(a+.4), cy+y*(c+.4), eav-.25), (cx+e[0], cy+e[1], p[0]), .16, dr, .22)
            for t in [i/6 for i in range(1, 6)]:
                for d in (-1, 1):
                    for w, ln in ((0, a), (1, c)):
                        u = -ln+2*ln*t; k = (max(a, c) if (w == 0) == al else 0); q = min(1, (ln-abs(u))/r) if (w == 0) == al else (1-abs(u)/ln)
                        g_ = c if w == 0 else a; run = g_ if (w == 0) == al else r
                        A = (cx+u, cy+d*g_) if w == 0 else (cx+d*g_, cy+u); B_ = (cx+u, cy+d*(g_-run*q)) if w == 0 else (cx+d*(g_-run*q), cy+u)
                        _belka(s, (*A, eav-.1), (*B_, eav+(p[0]-eav)*q), .12, dr, .18)
    return s.g


MIEJSCA = {'405660917': kosciol, '239530769': remiza, '405659285': urzad, '405659441': policja, '1540855439': policja_garaz, '372327455': szkola, '372327442': przedszkole, '906576764': kaplica, 'trybuna': trybuna}


from miejsca2 import *
from miejsca3 import *
from miejsca4 import *
from miejsca5 import *
from miejsca6 import *
