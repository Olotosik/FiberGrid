"""Wazne miejsca wsi wokol Skolyszyna (obrysy z mapy, wysokosci z pomiarow, wyglad na podstawie zdjec na wolnej licencji)."""
import math
from miejsca import Loc, _belka


class Sak(Loc):
    """Loc z narzedziami do kosciolow."""
    def mur(s, p, q, t, z, w, h, m, luk='o', d=.06, ram=None):
        """Okno w murze p->q (obrys zgodnie z ruchem wskazowek na mapie, czyli wnetrze po prawej): t 0..1, luk: o okragly, s ostry, '' prosty."""
        L = math.dist(p, q); ux, uy = (q[0]-p[0])/L, (q[1]-p[1])/L; nx, ny = uy, -ux; cx, cy = p[0]+ux*L*t, p[1]+uy*L*t
        if ram: s.mur(p, q, t, z-.15, w+.4, h+.35, ram, luk, d*.6)
        if luk == 'o': top = [(w/2*math.cos(a), h-w/2+w/2*math.sin(a)) for a in [math.pi*i/8 for i in range(9)]]
        elif luk == 's': top = [(w/2, h-w*.95), (w*.36, h-w*.45), (0, h), (-w*.36, h-w*.45), (-w/2, h-w*.95)]
        elif luk == 'k': top = [(w/2*math.cos(a), h/2+w/2*math.sin(a)) for a in [math.tau*i/16 for i in range(16)]]
        else: top = [(w/2, h), (-w/2, h)]
        P = top if luk == 'k' else [(-w/2, 0), (w/2, 0)]+top; k = len(P); v = [s.W(cx+ux*u+nx*e, cy+uy*u+ny*e, z+q_) for e in (-.05, d) for u, q_ in P]
        s.g.mesh(v, [tuple(range(k)), tuple(range(k, 2*k))]+[(i, (i+1) % k, k+(i+1) % k, k+i) for i in range(k)], m)

    def S(s, x0, x1, y): return (x1, y), (x0, y)      # sciana poludniowa
    def E(s, x, y0, y1): return (x, y0), (x, y1)      # sciana wschodnia

    def szczyt(s, pts, m):
        """Plaska sciana z punktow 3D z gruboscia w glab."""
        s.g.mesh([s.W(*p) for p in pts], [tuple(range(len(pts)))], m)

    def stozek(s, pts, z, ap, m, gr=.18):
        for p, q in zip(pts, pts[1:]+pts[:1]): s.tri([(*p, z), (*q, z), ap], m, gr)

    def luk_dach(s, pts, z, ap, m, gr=.18):
        for p, q in zip(pts, pts[1:]): s.tri([(*p, z), (*q, z), ap], m, gr)

    def kolo(s, x, y, r, n=12, f=0): return [(x+r*math.cos(f+math.tau*i/n), y+r*math.sin(f+math.tau*i/n)) for i in range(n)]

    def krzyz(s, x, y, z, h=1.8, m=None):
        m = m or s.stal; s.box(x-.06, y-.06, x+.06, y+.06, z, z+h, m); s.box(x-.06, y-h*.27, x+.06, y+h*.27, z+h*.62, z+h*.7, m); s.box(x-h*.27, y-.06, x+h*.27, y+.06, z+h*.62, z+h*.7, m)

    def sygn(s, x, y, z, r, h, hs, wall, roof, n=8):
        """Wiezyczka na kalenicy: otwarta latarnia i ostry helm."""
        s.poly(s.kolo(x, y, r*1.15, n), z-1.2, z+.5, roof); s.poly(s.kolo(x, y, r*.8, n), z+.5, z+h, s.mat('cien', '3a3d42', .9))
        for px, py in s.kolo(x, y, r*.92, n): s.box(px-.09, py-.09, px+.09, py+.09, z+.5, z+h, wall)
        s.stozek(s.kolo(x, y, r*1.3, n), z+h, (x, y, z+h+hs), roof); s.krzyz(x, y, z+h+hs-.2, 1.5)


def _obrys(s, pts, z, m, cok=None):
    s.poly(pts, 0, z, m)
    if cok: s.poly([(x*1.004, y*1.004) for x, y in pts], 0, .6, cok)


def ks_slawecin(b, env):
    s = Sak(b, env); m = s.mat; dr = m('deski', '4a3527', .9, 0, 0, .2, 9, .4); bl = s.dach; bia = m('bialy', 'f3f2ec', .8); ce = m('cegla', 'a8583f', .85, 0, 0, .14, 7, .2)
    s.bryla(-12.4, -4.95, 3.0, 5.4, 'gx', [13.6, 6.6, 6.6, 0], dr, o=.7)
    ap = [(3, -3.6), (10.7, -3.5), (12.7, -2.6), (13.9, -.6), (13.8, 2.4), (12.2, 4.3), (3, 4.4)]; s.poly(ap, 0, 6.5, dr)
    ex = [(3, -4.4), (10.9, -4.3), (13.3, -3.2), (14.7, -.8), (14.6, 2.7), (12.7, 5.1), (3, 5.2)]; r = 11.4
    s.tri([(3, .4, r), (9.4, .4, r), (12.7, 5.1, 6.2), (3, 5.2, 6.2)], bl); s.tri([(3, .4, r), (9.4, .4, r), (10.9, -4.3, 6.2), (3, -4.4, 6.2)], bl); s.luk_dach(ex[1:6], 6.2, (9.4, .4, r), bl)
    s.bryla(2.2, -7.3, 10.6, -3.4, 'sy', [6.2, 4.2], dr, o=.4)
    s.bryla(-2.6, 4.8, 1.0, 8.4, 'gy', [6.6, 4.1, 4.1, 0], dr, o=.45); s.bryla(-14.3, -1.8, -12, 2.4, 'gx', [6.0, 3.9, 3.9, 0], dr, o=.4)
    s.mur(*s.S(-2.6, 1.0, 8.4), .5, .1, 1.5, 2.6, s.drzwi, 'o')
    for x in (-10, -6.2): s.mur(*s.S(x-1, x+1, 5.4), .5, 2.8, 1.2, 2.7, s.szyba, 'o', ram=bia)
    for x in (5, 8.6): s.mur(*s.S(x-1, x+1, 4.4), .5, 2.8, 1.1, 2.6, s.szyba, 'o', ram=bia)
    s.mur((13.9, -.6), (13.8, 2.4), .5, 3, 1.0, 2.3, s.szyba, 'o', ram=bia)
    s.sygn(1.0, .2, 13.4, .75, 2.6, 2.6, bl, bl)
    # Ceglana dzwonnica z trzema dzwonami.
    X, Y = -20, 8.6; s.box(X-.45, Y-3.0, X+.45, Y+3.0, 0, 3.9, ce)
    for y in (-3.0, -1.35, .75, 2.4): s.box(X-.45, Y+y, X+.45, Y+y+.6, 3.9, 6.4, ce)
    s.poly([(X-.45, Y-3), (X+.45, Y-3), (X+.45, Y+3), (X-.45, Y+3)], 6.4, lambda x, y: 7.0+1.7*math.cos(min(1, abs(y-Y)/3)*math.pi/2)**2, ce)
    for y, z in ((-1.85, 5.0), (0, 5.0), (1.85, 5.0)): s.g.cyl(s.W(X, Y+y, z), .42, .75, m('braz', '8a6a35', .4, .7), 'z', 14, .24)
    return s.g


def ks_przysieki(b, env):
    s = Sak(b, env); m = s.mat; w = m('jasny', 'efe6d6', .8, 0, 0, .03, 3); ce = m('ceglak', 'b4513a', .8, 0, 0, .1, 6, .2); da = s.dach; bia = m('bialy', 'f3f2ec', .8)
    x0, x1 = -5.9, 4.6; mx = -.7
    s.bryla(x0, -9.8, x1, 11.5, 'gy', [13.4, 6.8, 6.8, 0], w, o=.5)
    ap = [(-4.6, -9.8), (-3.9, -12.6), (-2.4, -14.1), (-.6, -14.6), (1.2, -14.1), (2.7, -12.6), (3.4, -9.8)]; s.poly(ap, 0, 5.2, w); s.luk_dach([(x*1.1+.05, y*1.03) for x, y in ap], 5.1, (-.6, -9.8, 9.2), da)
    # Transept wschodni z kruchta.
    s.bryla(2.0, -7.5, 8.2, .2, 'gx', [12.2, 6.9, 6.9, 0], w, o=.35); y = -3.65
    pp = [(8.2, y-2.6), (9.6, y-2.2), (10.7, y-1.0), (11, y), (10.7, y+1.0), (9.6, y+2.2), (8.2, y+2.6)]; s.poly(pp, 0, .5, s.kamien); s.luk_dach([(x+.25, y+(v-y)*1.1) for x, v in pp], 3.3, (8.2, y, 5.8), da)
    for q in (pp[1], pp[3], pp[5]): s.box(q[0]-.15, q[1]-.15, q[0]+.15, q[1]+.15, .5, 3.3, bia)
    s.mur(*s.E(8.2, y-2, y+2), .5, .5, 1.9, 2.6, s.drzwi, 'o'); s.mur(*s.E(8.2, y-2, y+2), .5, 7.7, 1.1, 1.7, s.szyba, 'o')
    # Ceglane przypory.
    for x, v in ((4.6, 11.0), (4.6, 6.6), (4.6, 2.0), (8.2, -7.2), (8.2, 0), (4.6, -9.4)): s.box(x-.5, v-.45, x+.75, v+.45, 0, 8.4 if x < 8 else 9.0, ce)
    for v in (4.4, 8.9): s.mur(*s.E(4.6, v-1, v+1), .5, 2.0, 1.1, 3.4, s.szyba, 'o')
    s.mur(ap[5], ap[6], .5, 1.8, .9, 1.8, s.szyba, 'o')
    # Wieza frontowa (poludnie).
    a, c = mx-2.7, mx+2.7; s.box(a, 8.0, c, 12.4, 0, 14.8, w)
    for x in (a, c-.7): s.box(x-.12, 11.6, x+.82, 12.6, 0, 14.6, ce)
    s.box(c-.5, 7.9, c+.14, 8.6, 0, 14.6, ce)
    q = [(a-.6, 7.4), (c+.6, 7.4), (c+.6, 13), (a-.6, 13)]; T = (mx, 10.2)
    for (p0, p1) in zip(q, q[1:]+q[:1]): f = lambda p: (T[0]+(p[0]-T[0])*.42, T[1]+(p[1]-T[1])*.42, 17.0); s.tri([(*p0, 14.7), (*p1, 14.7), f(p1), f(p0)], da)
    s.box(mx-1.2, 9.0, mx+1.2, 11.4, 16.6, 19.6, w); s.stozek([(mx-1.7, 8.5), (mx+1.7, 8.5), (mx+1.7, 11.9), (mx-1.7, 11.9)], 19.5, (mx, 10.2, 25.2), da); s.krzyz(mx, 10.2, 25, 2.2)
    s.mur(*s.S(mx-1, mx+1, 11.4), .5, 17.3, .8, 1.5, s.szyba, 'o'); s.mur(*s.E(mx+1.2, 9.2, 11.2), .5, 17.3, .8, 1.5, s.szyba, 'o')
    s.mur(*s.S(mx-1.5, mx+1.5, 12.4), .5, 8.2, 1.1, 4.6, s.szyba, 'o', ram=m('krzyzr', 'c9a24a', .6)); s.mur(*s.S(mx-1.5, mx+1.5, 12.4), .5, 9.9, 2.9, 1.2, s.szyba, 'o')
    s.mur(*s.E(c, 8.8, 11.4), .5, 11.4, 1.0, 1.9, s.szyba, 'o')
    pp = [(4.6-.5-7.4, 11.5), (-3.6, 13.6), (-2.6, 15), (-.7, 15.7), (1.2, 15), (2.2, 13.6), (2.6, 11.5)]; s.poly(pp, 0, .5, s.kamien); s.luk_dach([(mx+(x-mx)*1.12, v*1.02) for x, v in pp], 3.7, (mx, 11.6, 7.4), da)
    for q in pp[1:6]: s.box(q[0]-.15, q[1]-.35, q[0]+.15, q[1]-.05, .5, 3.7, bia)
    s.mur(*s.S(mx-2, mx+2, 12.45), .5, .5, 2.2, 2.8, s.drzwi, 'o')
    for x in (x0+1.2, x1-1.2): s.mur(*s.S(x-1, x+1, 11.5), .5, 5.6, .8, 1.3, s.szyba, 'o')
    return s.g


def ks_dorota(b, env):
    """Drewniany kosciol sw. Doroty w Trzcinicy: wieza o pochylych scianach od zachodu, soboty wokol jej podstawy."""
    s = Sak(b, env); m = s.mat; g = m('gontr', '8c5c3b', .9, 0, 0, .22, 10, .5); d = m('gontc', '4a4440', .9, 0, 0, .2, 9, .5); jas = m('deskij', 'c88a52', .85, 0, 0, .14, 8, .3); bel = m('belka', '6d4526', .9, 0, 0, .15, 6)
    s.bryla(-6.2, -5.2, 4.6, 5.2, 'gx', [12.4, 6.6, 6.6, 0], g, d, .6)
    ap = [(4.6, -3.7), (12.3, -3.6), (14.6, -1.5), (14.5, 1.8), (12.3, 3.8), (4.6, 3.8)]; s.poly(ap, 0, 6.5, g)
    s.tri([(4.4, 0, 12.4), (10.3, 0, 12.4), (12.6, 4.7, 6.2), (4.4, 4.7, 6.2)], d); s.tri([(4.4, 0, 12.4), (10.3, 0, 12.4), (12.6, -4.5, 6.2), (4.4, -4.6, 6.2)], d); s.luk_dach([(12.6, -4.5), (15.5, -1.9), (15.4, 2.2), (12.6, 4.7)], 6.2, (10.3, 0, 12.4), d)
    s.bryla(4.5, -6.1, 10.3, -3.4, 'sy', [6.0, 3.6], g, d, .4)
    kp = [(-2.5, 5.0), (1.2, 5.0), (1.3, 7.8), (-.7, 8.6), (-2.5, 7.8)]; s.poly(kp, 0, 4.0, g); s.stozek([(-.6+(x+.6)*1.2, 6.6+(y-6.6)*1.2) for x, y in kp], 3.9, (-.6, 6.0, 6.4), d)
    # Wieza.
    X = -9.0; f = lambda k, z: [(X-k, -k, z), (X+k, -k, z), (X+k, k, z), (X-k, k, z)]
    A, B = f(3.5, 0), f(2.15, 13.0); s.g.mesh([s.W(*p) for p in A+B], [(0, 1, 2, 3), (4, 5, 6, 7)]+[(i, (i+1) % 4, 4+(i+1) % 4, 4+i) for i in range(4)], d)
    s.box(X-2.45, -2.45, X+2.45, 2.45, 13, 16.2, jas)
    for k in range(5):
        u = -2.3+k*1.15; s.box(X+u-.04, 2.44, X+u+.04, 2.5, 13, 16.2, bel); s.box(X+2.44, u-.04, X+2.5, u+.04, 13, 16.2, bel)
    oct_ = lambda r: s.kolo(X, 0, r, 8, math.pi/8); s.stozek(oct_(3.2), 16.1, (X, 0, 20.4), d); s.krzyz(X, 0, 20.2, 2.0)
    q = [(X-5.4, -5.4), (X+5.2, -5.4), (X+5.2, 5.4), (X-5.4, 5.4)]
    for p0, p1 in zip(q, q[1:]+q[:1]): h = lambda p: (X+(p[0]-X)*.56, p[1]*.56, 4.7); s.tri([(*p0, 2.7), (*p1, 2.7), h(p1), h(p0)], d)
    for k in range(5):
        u = -5.0+k*2.5
        for x, y in ((X+u, 5.1), (X-5.1, u), (X+u, -5.1)): s.box(x-.13, y-.13, x+.13, y+.13, 0, 2.8, bel)
    for x0, y0, x1, y1 in ((X-5.1, 5.0, X+5, 5.15), (X-5.15, -5, X-5, 5)): s.box(x0, y0, x1, y1, 0, 1.0, g)
    s.sygn(3.4, 0, 12.2, .7, 1.9, 1.2, bel, d)
    for x in (-4.3, 3.1): s.mur(*s.S(x-.8, x+.8, 5.2), .5, 3.2, 1.1, 1.8, s.szyba, '', ram=bel)
    for x in (7.2, 10.2): s.mur(*s.S(x-.8, x+.8, 3.8), .5, 3.2, 1.0, 1.8, s.szyba, '', ram=bel)
    s.mur((14.5, 1.8), (12.3, 3.8), .5, 3.2, 1.0, 1.8, s.szyba, '', ram=bel)
    return s.g


def ks_przemienienia(b, env):
    """Nowy kosciol w Trzcinicy: dwa skrzydla z dachami wznoszacymi sie ku srodkowi, z tylu wysoki trojkatny szczyt."""
    s = Sak(b, env); m = s.mat; bia = m('bialy', 'f3f2ec', .8); ka = m('lupek', 'b7b2a6', .95, 0, 0, .3, 3, .6); lu = m('dachlup', '555d66', .6, 0, 0, .12, 9, .3)
    # Obrysy skrzydel; A: zachodnie, C: wschodnie; osia zalamania jest linia od polnocnego wciecia do poludniowego naroznika.
    A = [(-17.2, 2.2), (-3.4, -4.5), (4.0, 9.1), (2.8, 10.2), (-13.9, 14.6), (-15.4, 11), (-17.1, 11.1)]; C = [(-2.6, -8.7), (0, -7.7), (2.8, -17.2), (5.3, -18.5), (14.8, -13.8), (10.1, 3.2), (4.0, 9.1), (-3.4, -4.5)]
    T = (.3, 2.3); hz = lambda x, y: 7.4+4.8*max(0, 1-math.dist((x, y), T)/19)**1.35
    for q in (A, C):
        s.poly(q, 0, lambda x, y: hz(x, y)-.3, ka); c = (sum(p[0] for p in q)/len(q), sum(p[1] for p in q)/len(q))
        s.poly([(c[0]+(x-c[0])*1.05, c[1]+(y-c[1])*1.05) for x, y in q], lambda x, y: hz(x, y)-.3, lambda x, y: hz(x, y)+.12, s.dach)
    def pas(p, q, n):
        L = math.dist(p, q); nx, ny = (q[1]-p[1])/L, -(q[0]-p[0])/L
        for i in range(n):
            t = (i+.5)/n; x, y = p[0]+(q[0]-p[0])*t, p[1]+(q[1]-p[1])*t; s.mur(p, q, t, .8, L/n*.42, hz(x, y)-2.4, s.szyba, '', .1); s.mur(p, q, t+.36/n, .1, L/n*.24, hz(x, y)-.9, bia, '', .5)
        e = [(p[0]+nx*d, p[1]+ny*d) for d in (0, .35)]; g = [(q[0]+nx*d, q[1]+ny*d) for d in (0, .35)]; s.poly([e[0], g[0], g[1], e[1]], lambda x, y: hz(x, y)-1.5, lambda x, y: hz(x, y)+.45, bia)
    pas((14.8, -13.8), (10.1, 3.2), 5); pas((2.8, 10.2), (-13.9, 14.6), 5)
    # Zaplecze przy zalamaniu.
    P = [(2.8, 10.2), (4, 9.1), (6.2, 11.3), (9.2, 9.6), (10.8, 7), (8.9, 4.3), (4, 4)]; s.poly(P, 0, 6.6, bia); s.poly(P, 6.6, 6.85, s.papa); s.mur((10.8, 7), (9.2, 9.6), .5, .2, 1.4, 2.5, s.drzwi, ''); s.mur((9.2, 9.6), (6.2, 11.3), .5, 1.2, 1.6, 4.2, s.szyba, '')
    # Wysoki szczyt od polnocy.
    a, c = (-7.6, -3.6), (-2.2, -8.8); mid = ((a[0]+c[0])/2, (a[1]+c[1])/2); L = math.dist(a, c); nx, ny = (c[1]-a[1])/L, -(c[0]-a[0])/L; ap = (mid[0]+nx*1.6, mid[1]+ny*1.6, 23.0); bk = (.6, 1.2)
    n = lambda p, d: (p[0]+nx*d, p[1]+ny*d)
    s.tri([(*n(a, 1.5), 0), (*a, 0), (bk[0]-1.2, bk[1]+.6, 11.5), ap], lu, .25); s.tri([(*n(c, 1.5), 0), (*c, 0), (bk[0]+1.0, bk[1]-1.2, 11.5), ap], lu, .25); s.tri([(bk[0]-1.2, bk[1]+.6, 11.5), (bk[0]+1.0, bk[1]-1.2, 11.5), ap], lu, .25)
    s.krzyz(ap[0], ap[1], 22.9, 2.0); s.box(6.4, 5.6, 7.5, 6.7, 6.8, 12.6, bia); s.krzyz(6.95, 6.15, 12.6, 1.6)
    return s.g


def ks_baczal(b, env):
    s = Sak(b, env); m = s.mat; w = m('bialy2', 'f1efe7', .8, 0, 0, .03, 3); da = s.dach
    x0, x1, mx = -9.2, 8.8, -.2; r = 17.4; e = 9.2
    s.bryla(x0, -17.9, x1, 7.0, 'gy', [r, e, e, 0], w, o=.6)
    s.bryla(-11.1, 4.1, 9.2, 14.4, 'hip', [15.4, 8.6, 5.2], w, o=.5)
    ap = [(8.4, 12.6), (6.3, 17.5), (2.6, 20.1), (-1.4, 20.5), (-5, 18.4), (-7.7, 14.4)]; s.poly(ap[::-1]+[(0, 9)], 0, 8.2, w); s.luk_dach([(mx+(x-mx)*1.07, 9+(y-9)*1.06) for x, y in ap], 8.1, (mx, 11.4, 15.0), da)
    for p, q in zip(ap, ap[1:]): s.mur(q, p, .5, 5.2, 1.2, 1.9, s.szyba, 'o')
    # Okragle wiezyczki frontu (polnoc).
    for x in (-7.2, 6.6): s.poly(s.kolo(x, -17.6, 3.0, 16), 0, 9.6, w); s.stozek(s.kolo(x, -17.6, 3.35, 16), 9.5, (x, -17.6, 13.0), da)
    # Wieza na kalenicy.
    Y = -9.5; k = lambda q: s.kolo(mx, Y, q, 8, math.pi/8)
    s.poly(k(2.5), 14, 18.6, da); s.stozek(k(2.8), 18.5, (mx, Y, 21.4), da); s.poly(k(1.9), 18.8, 21.6, w)
    for i in range(8): a = math.tau*i/8; s.box(mx+1.75*math.cos(a)-.3, Y+1.75*math.sin(a)-.3, mx+1.75*math.cos(a)+.3, Y+1.75*math.sin(a)+.3, 19.4, 21.0, s.szyba)
    s.stozek(k(2.4), 21.5, (mx, Y, 24.4), da); s.poly(k(1.2), 22.4, 24.6, da); s.stozek(k(1.7), 24.5, (mx, Y, 29.4), da); s.krzyz(mx, Y, 29.2, 2.2)
    # Kaplica z kopula.
    X, Yk = 10.9, 10.3; s.poly(s.kolo(X, Yk, 4.0, 12), 0, 6.6, w)
    for i, (q, z) in enumerate(((4.3, 6.6), (3.9, 8.2), (2.8, 9.6), (1.2, 10.4))):
        if i: s.g.mesh([s.W(x, y, pz) for x, y in s.kolo(X, Yk, pq, 12)]+[s.W(x, y, z) for x, y in s.kolo(X, Yk, q, 12)], [(j, (j+1) % 12, 12+(j+1) % 12, 12+j) for j in range(12)]+[tuple(range(12, 24))], da)
        pq, pz = q, z
    s.poly(s.kolo(X, Yk, .8, 8), 10.3, 11.8, w); s.stozek(s.kolo(X, Yk, 1.05, 8), 11.7, (X, Yk, 13.2), da); s.krzyz(X, Yk, 13.1, 1.3)
    for a in (.1, .8, 1.5): p = [(X+4.02*math.cos(t), Yk+4.02*math.sin(t)) for t in (a-.26, a+.26)]; s.mur(p[0], p[1], .5, 2.6, 1.0, 2.6, s.szyba, 'o')
    for i in range(6): v = -13+i*3.4; s.mur(*s.E(x1, v-1, v+1), .5, 3.2, 1.3, 4.0, s.szyba, 'o'); s.box(x1-.1, v+1.4, x1+.55, v+1.95, 0, 7.6, w)
    s.mur(*s.S(-10.8, -8, 14.4), .5, 3.2, 1.0, 2.6, s.szyba, 'o')
    return s.g


def kaplica_baczal(b, env):
    s = Sak(b, env); m = s.mat; w = m('silka', 'dcdad2', .9, 0, 0, .06, 5); bel = m('belkaj', 'c28a4a', .8, 0, 0, .1, 6); da = m('grafit', '4b525a', .7, 0, 0, .14, 8, .3)
    s.box(-6.6, -8.8, 6.6, 8.8, 0, .35, s.kamien); s.box(-4.3, -5.4, 4.3, 7.0, .35, 3.6, w)
    for d in (-1, 1): s.tri([(0, -4, 11.2), (0, 7.8, 11.2), (d*4.4, 8.4, 4.9), (d*4.4, -4.6, 4.9)], da); s.tri([(d*4.3, -8.9, 5.0), (d*4.3, 9.0, 5.0), (d*7.3, 9.4, 3.0), (d*7.3, -9.4, 3.0)], da)
    s.szczyt([(-4.3, 7.4, 4.9), (4.3, 7.4, 4.9), (0, 7.4, 11)], w); s.tri([(-4.4, 7.6, 5.0), (4.4, 7.6, 5.0), (7.3, 9.6, 3.0), (-7.3, 9.6, 3.0)], da); s.tri([(-4.4, -7.4, 5.0), (4.4, -7.4, 5.0), (7.3, -9.6, 3.0), (-7.3, -9.6, 3.0)], da)
    for i in range(6):
        for x in (-6.4, 6.4): s.box(x-.13, -8.5+i*3.4-.13, x+.13, -8.5+i*3.4+.13, .35, 3.2, bel)
    for x in (-3.2, 0, 3.2): s.box(x-.13, 8.4, x+.13, 8.66, .35, 3.2, bel)
    s.box(-2.3, -7.6, 2.3, -3.0, .35, 11.8, w); q = [(-3.5, -8.8), (3.5, -8.8), (3.5, -1.8), (-3.5, -1.8)]; s.stozek(q, 11.5, (0, -5.3, 19.5), da); s.krzyz(0, -5.3, 19.3, 2)
    for v in (-2.5, 1.2, 4.9): s.mur(*s.E(4.3, v-1, v+1), .5, 1.3, 1.3, 1.6, s.szyba, '')
    s.mur(*s.S(-1.5, 1.5, 7.02), .5, .35, 1.8, 2.5, s.drzwi, ''); s.mur(*s.S(-1.5, 1.5, 7.42), .5, 6.4, 1.6, 1.6, s.szyba, 'k'); s.mur(*s.E(2.3, -7, -4), .5, 8.2, 1.2, 1.8, s.szyba, '')
    return s.g


def ks_lisow(b, env):
    s = Sak(b, env); m = s.mat; w = m('krem', 'eee5d2', .8, 0, 0, .03, 3); pi = m('piask', 'c7a878', .9, 0, 0, .22, 5, .4); ce = m('ceglal', '9c5a44', .85, 0, 0, .14, 7, .2); mi = m('patyna', '5c7d74', .5, .3); da = s.dach
    s.bryla(-9.0, -5.2, 9.3, 6.2, 'gx', [11.2, 4.6, 4.6, 0], w, o=.7); s.bryla(-8.8, -7.9, -.8, -4, 'sy', [6.0, 4.0], w, o=.4)
    ap = [(-9, -2.9), (-11.6, -1.8), (-12.7, .8), (-11.5, 3.6), (-9, 4.6)]; s.poly(ap, 0, 5.2, w); s.luk_dach([(-9+(x+9)*1.12, y*1.08) for x, y in ap], 5.1, (-9, .7, 9.4), da)
    # Facetki z oknami nad okapem od poludnia.
    for i in range(6):
        x = -7.4+i*2.85; s.box(x-1.35, 6.1, x-.05, 6.32, .4, 4.5, pi)
        X = x+.7; s.box(X-.75, 4.6, X+.75, 6.34, 2.4, 6.3, w); s.tri([(X, 3.2, 7.6), (X, 6.7, 7.6), (X+1.05, 6.7, 6.3), (X+1.05, 4.2, 6.3)], da, .14); s.tri([(X, 3.2, 7.6), (X, 6.7, 7.6), (X-1.05, 6.7, 6.3), (X-1.05, 4.2, 6.3)], da, .14); s.szczyt([(X-.75, 6.34, 6.25), (X+.75, 6.34, 6.25), (X, 6.34, 7.4)], w)
        s.mur(*s.S(X-1, X+1, 6.34), .5, 3.4, 1.0, 3.0, s.szyba, 'o')
    # Front (wschod) z kruchta.
    for v in (-3.6, 4.6): s.box(9.2, v-.7, 9.5, v+.7, .4, 4.4, pi)
    s.box(9.3, -2.6, 11.4, 4.8, 0, .4, s.kamien); s.box(9.3, -2.4, 11.2, -1.8, .4, 3.4, w); s.box(9.3, 4.0, 11.2, 4.6, .4, 3.4, w); s.box(10.8, .9, 11.2, 1.4, .4, 3.4, w); s.bryla(9.0, -2.8, 11.8, 5.0, 'gx', [7.6, 3.3, 3.3, 0], w, o=.5, z0=3.2)
    for v in (-.4, 2.7): s.mur(*s.E(9.36, v-1, v+1), .5, .4, 1.7, 2.5, s.drzwi, 'o')
    s.mur(*s.E(11.8, .2, 2.2), .5, 4.3, 1.0, 1.8, s.szyba, 'o'); s.mur(*s.E(9.3, -1, 2), .5, 8.2, 1.0, 1.5, s.szyba, 'o'); s.krzyz(9.3, .5, 11.2, 1.4)
    # Ceglana dzwonnica przy polnocno-wschodnim narozniku.
    X, Y = 8.0, -6.6; s.box(X-1.35, Y-1.35, X+1.35, Y+1.35, 0, 9.0, pi); s.box(X-1.5, Y-1.5, X+1.5, Y+1.5, 8.8, 9.3, w)
    for a in (-1.15, 1.15):
        for c in (-1.15, 1.15): s.box(X+a-.3, Y+c-.3, X+a+.3, Y+c+.3, 9.2, 15.4, ce)
    for z in (11.8, 14.9): s.box(X-1.4, Y-1.4, X+1.4, Y+1.4, z, z+.5, ce)
    s.g.cyl(s.W(X, Y, 12.9), .55, .95, m('braz', '8a6a35', .4, .7), 'z', 14, .3); s.stozek([(X-2.1, Y-2.1), (X+2.1, Y-2.1), (X+2.1, Y+2.1), (X-2.1, Y+2.1)], 15.4, (X, Y, 16.9), mi); s.stozek(s.kolo(X, Y, 1.35, 4, math.pi/4), 16.0, (X, Y, 21.6), mi); s.krzyz(X, Y, 21.4, 2.0)
    s.sygn(-6.0, .5, 11.0, .6, 1.2, 2.4, mi, mi)
    return s.g


def ks_harklowa(b, env):
    """Neogotycki kosciol sw. Doroty w Harklowej."""
    s = Sak(b, env); m = s.mat; w = m('bialy2', 'f3f1e8', .8, 0, 0, .02, 3); ce = m('cegla', 'b25a42', .85, 0, 0, .14, 7, .2); ka = m('gzyms', 'c3b79c', .85, 0, 0, .06, 4); da = s.dach; ok = m('witraz', '3b4f68', .15, .1)
    r = 15.6; e = 8.4; cx = 4.2
    s.bryla(-14.9, -5.9, 3, 5.5, 'gx', [r, e, e, 0], w, o=.35); s.bryla(-2.1, -9, 10.4, 9.6, 'gy', [r, e, e, 0], w, o=.15)
    ap = [(9.8, -4.6), (11.8, -4.5), (13.9, -2.9), (14.9, -.8), (14.9, 2.9), (12.9, 4.8), (9.8, 5.4)]; s.poly(ap, 0, 8.2, w); s.luk_dach([(10+(x-10)*1.09, .3+(y-.3)*1.07) for x, y in ap], 8.1, (9.6, .3, 14.6), da)
    s.poly([(x*1.006, y*1.01) for x, y in ap], 0, .7, ka)
    # Szczyt poludniowy z ceglana wneka i oknem.
    s.mur(*s.S(cx-4, cx+4, 9.6), .5, 1.0, 4.6, 11.0, ce, 's', .05, ka)
    for u in (-.75, .75): s.mur(*s.S(cx+u-1, cx+u+1, 9.62), .5, 3.4, 1.0, 5.4, ok, 's', .12, ka)
    s.mur(*s.S(cx-1, cx+1, 9.62), .5, 9.2, .8, .8, ok, 'k', .12)
    # Gzymsy szczytow i sterczyny.
    for y in (9.6, ): 
        for d in (-1, 1): _belka(s, (cx+d*6.35, y+.05, e+.1), (cx, y+.05, r+.45), .5, ka, .3)
    s.krzyz(cx, 9.6, r+.4, 1.3); _belka(s, (-14.9, -5.9, e+.1), (-14.9, -.2, r+.45), .5, ka, .3); _belka(s, (-14.9, 5.5, e+.1), (-14.9, -.2, r+.45), .5, ka, .3); s.krzyz(-14.9, -.2, r+.4, 1.6)
    for x, y, h in ((-2.1, 9.6, 7.4), (10.4, 9.6, 7.4), (10.4, 5.6, 7.4), (-8.4, 5.5, 6.6), (-14.7, 5.5, 7.4), (12.9, 4.8, 6.8), (14.9, 2.9, 6.8), (14.9, -.8, 6.8), (13.7, -3.0, 6.8)): s.box(x-.45, y-.45, x+.45, y+.45, 0, h, w); s.stozek([(x-.55, y-.55), (x+.55, y-.55), (x+.55, y+.55), (x-.55, y+.55)], h, (x, y, h+.8), ka)
    for x in (-11.6, -5.2): s.mur(*s.S(x-1, x+1, 5.5), .5, 3.0, 1.3, 4.3, ok, 's', .08, ka)
    s.mur((14.9, -.8), (14.9, 2.9), .5, 2.6, 1.7, 5.0, ok, 's', .08, ka); s.mur((14.9, 2.9), (12.9, 4.8), .5, 2.6, 1.3, 5.0, ce, 's', .08, ka); s.mur((13.9, -2.9), (14.9, -.8), .5, 2.6, 1.2, 5.0, ce, 's', .08, ka)
    s.bryla(-17.3, -3, -14.8, 2.4, 'gx', [7.6, 4.2, 4.2, 0], w, o=.2); s.bryla(-6.9, 5.4, -2.2, 7.6, 'sy', [5.2, 3.8], w, o=.2)
    s.sygn(cx, .3, r, 1.15, 4.4, 6.0, da, da)
    return s.g


def dworzec_przysieki(b, env):
    s = Sak(b, env); m = s.mat; zo = m('zolty', 'efd58c', .85, 0, 0, .05, 3); bi = m('naroz', 'f1ede2', .8); de = m('deskic', '6a4a33', .9, 0, 0, .15, 9, .3); cz = m('cegla', 'a8583f', .85, 0, 0, .14, 7, .2); gr = m('granat', '2458a8', .5)
    a, c = 6.6, 5.4; s.box(-a, -c, a, c, 0, 7.4, zo); s.box(-a-.08, -c-.08, a+.08, c+.08, 0, 1.0, s.kamien); s.box(-a-.1, -c-.1, a+.1, c+.1, 3.95, 4.15, bi)
    R, H, E_ = 11.2, 9.4, 7.2; hx = a+1.0; hy = c+1.1; y1 = c*.42
    # Dach naczolkowy.
    for d in (-1, 1): s.tri([(-hx+1.9, 0, R), (hx-1.9, 0, R), (hx, d*y1, H), (hx, d*hy, E_-.3), (-hx, d*hy, E_-.3), (-hx, d*y1, H)], s.dach, .22)
    for d in (-1, 1): s.tri([(d*(hx-1.9), 0, R), (d*hx, -y1, H), (d*hx, y1, H)], s.dach, .22)
    s.szczyt([(a+.05, -c, 7.0), (a+.05, c, 7.0), (a+.05, y1+.3, 9.2), (a+.05, -y1-.3, 9.2)], de); s.szczyt([(-a-.05, -c, 7.0), (-a-.05, c, 7.0), (-a-.05, y1+.3, 9.2), (-a-.05, -y1-.3, 9.2)], de)
    for x in (-a, a):
        for y in (-c, c):
            for i in range(9): w = .24 if i % 2 else .14; s.box(x-w, y-w, x+w, y+w, 1.0+i*.72, 1.0+i*.72+.6, bi) if (x > 0 or y > 0) else None
    s.mur(*s.E(a, -3, 3), .5, 5.0, 4.6, 1.35, gr, '', .12, bi); s.mur(*s.E(a+.1, -3, 3), .5, 5.5, 3.6, .34, bi, '', .06)
    s.mur(*s.E(a, -3, 3), .5, .2, 1.3, 2.9, s.drzwi, 'o', .08, bi); s.mur(*s.E(a, -1, 1), .5, 7.6, .9, 1.2, s.szyba, '', .1, bi)
    for i in range(4):
        x = -4.7+i*3.13
        if i == 2: s.mur(*s.S(x-1, x+1, c), .5, .2, 1.4, 2.9, s.drzwi, 'o', .08, bi)
        else: s.mur(*s.S(x-1, x+1, c), .5, 1.6, 1.1, 1.9, s.szyba, 'o', .08, bi)
        s.mur(*s.S(x-1, x+1, c), .5, 4.7, 1.0, 1.6, s.szyba, '', .08, bi)
    for x in (-3, 2.6): s.komin(x, -.6, 9.5, 12.6, cz, .5)
    return s.g


# --- szkoly, remizy, domy ludowe ---
# sciana, rama; bramy: [sciana czesci, polozenie, ile, kolor]; wejscie: [sciana, polozenie]; maszt: [x, y]; pasy: kolor pasa pod oknami; hala: numery czesci z wysokimi oknami
CFG = {
    'przysieki_szkola': dict(sc='e9e9e4', ak='3d8f5a', wej=(0, 'y', 0), hala=()),
    'przysieki_osp': dict(sc='f0e2bf', ra='c9913f', ak='7a2b22', maszt=(0, 0), wej=(0, 'y', .4)),
    'pusta_osp': dict(sc='b9b4a8', ak='5a3a2c', dob=[(-4.4, 7.4, 2.4, 1.5, 3.2)], wej=(0, 'x', .2), maszt=(8.5, 0)),
    'siedliska_osp': dict(sc='ebe7da', ak='b3202a', br=(0, 'y', 2), maszt=(0, -10)),
    'trzcinica_szkola': dict(sc='ece4cc', ak='4f8a6a', wej=(1, 'y', 0)),
    'trzcinica_osp': dict(sc='efe9da', ak='b3202a', br=(0, 'x', 2), maszt=(-3, -5)),
    'baczal_osp': dict(sc='8fe0cd', ak='c0272d', br=(0, 'y', 1, -.82), szyld=(1, 'y'), maszt=(-9.4, 3)),
    'baczal_hala': dict(sc='eeede8', ak='3f8a5a', pas='c4553f'),
    'baczal_szkola': dict(fl=3, sc='f1f0ea', ak='6a7078', wej=(0, 'y', 0)),
    'opacie_szkola': dict(fl=2, sc='efe6cf', ak='8a5a3a', wej=(0, 'y', .3)),
    'harklowa_szkola': dict(sc='d9e2a6', ak='3f8a66', cok='3f8a66', wej=(0, 'y', -.1)),
    'harklowa_osp': dict(sc='a39e94', ak='b3202a', maszt=(-17.6, 2.5), mcol='c0272d', wej=(0, 'y', .5), bz=(-16, -3.5, 3.6)),
    'kunowa_szkola': dict(sc='f2f0ea', ak='7a3a2c', hala=(1,), wej=(0, 'x', 0)),
    'kunowa_osp': dict(sc='ece5d2', ak='b3202a', br=(0, 'x', 1), nook=True),
    'lisow_szkola': dict(sc='ece2c4', ak='5a8a6a', wej=(0, 'y', .1)),
    'lisow_osp': dict(sc='ebe4d3', ak='b3202a', br=(1, 'x', 2), maszt=(4, -7)),
    'gleboka_osp': dict(sc='f0e6cc', ak='b3202a', br=(1, 'y', 2), maszt=(-7, 8), wej=(0, 'y', .3)),
}


def gmach(b, env):
    s = Sak(b, env); m = s.mat; c = CFG[b['cfg']]; w = m('s'+c['sc'], c['sc'], .85, 0, 0, .05, 3); ak = m('a'+c['ak'], c['ak'], .55); ra = m('r'+c['ra'], c['ra'], .7) if 'ra' in c else s.rama
    cok = m('c'+c['cok'], c['cok'], .8) if 'cok' in c else s.kamien; cz = m('cegla', 'a8583f', .85, 0, 0, .14, 7, .2); P = b['parts0']; bm = m('brama', 'b3202a', .5)
    inn = lambda x, y, j: any(i != j and abs(x-q[0]) < q[2]-.05 and abs(y-q[1]) < q[3]-.05 for i, q in enumerate(P)); fl = c.get('fl') or max(1, b['floors'])
    for j, q in enumerate(P):
        x, y, a, d, n, p = q[:6]; f = s.bryla(x-a, y-d, x+a, y+d, n, p, w, o=.45); s.box(x-a-.05, y-d-.05, x+a+.05, y+d+.05, 0, .7, cok)
        if c.get('nook') and 'br' not in c: continue
        for side, L, at, o in (('y', a, y+d, x), ('x', d, x+a, y)):
            if L < 1.2: continue
            k = max(1, int(2*L/2.9)); eav = min(f(o+u*L*.9, at-.1) if side == 'y' else f(at-.1, o+u*L*.9) for u in (-1, 0, 1)); fj = min(fl, max(1, int((eav-.4)/2.9)))
            seg = (lambda u: s.S(u-1, u+1, at)) if side == 'y' else (lambda u: s.E(at, u-1, u+1)); br = c.get('br'); we = c.get('wej')
            for i in range(k):
                u = o-L+(i+.5)*2*L/k; pt = (u, at+.4) if side == 'y' else (at+.4, u)
                if inn(*pt, j): continue
                if j in c.get('hala', ()): s.mur(*seg(u), .5, 1.6, 1.9, eav-2.6, s.szyba, '', .08, ra); continue
                if c.get('nook'): continue
                dz = eav/fj
                for z in range(fj):
                    if z == 0 and br and br[0] == j and br[1] == side and abs(u-(o+(br[3]*L if len(br) > 3 else 0))) < br[2]*2.0+.6: continue
                    if z == 0 and we and we[0] == j and we[1] == side and abs(u-(o+we[2]*L)) < 1.75: continue
                    s.mur(*seg(u), .5, z*dz+1.35, 1.5, min(1.75, dz-1.5), s.szyba, '', .08, ra)
                    if c.get('pas') and z: s.mur(*seg(u), .5, z*dz+.35, 2*L/k, .7, m('p'+c['pas'], c['pas'], .7), '', .04)
            if br and br[0] == j and br[1] == side:
                o2 = o+(br[3]*L if len(br) > 3 else 0)
                for i in range(br[2]):
                    u = o2+(i-(br[2]-1)/2)*4.0; s.mur(*seg(u), .5, .05, 3.2, min(3.4, eav-.5), bm, '', .08, s.rama)
                    for z in (.9, 1.7, 2.5): s.mur(*seg(u), .5, z, 3.1, .06, s.rama, '', .11)
            if we and we[0] == j and we[1] == side:
                u = o+we[2]*L; s.mur(*seg(u), .5, .35, 1.8, 2.4, ak, '', .1, ra)
                q4 = (u-1.7, at, u+1.7, at+1.6) if side == 'y' else (at, u-1.7, at+1.6, u+1.7); s.box(*q4, 3.05, 3.25, ak); s.box(*q4, 0, .35, s.kamien)
            if c.get('szyld') == (j, side): s.mur(*seg(o+.2*L), .5, min(eav-1.0, 3.6), 3.0, .8, bm, '', .12, s.rama)
        if n in ('gx', 'gy', 'hip') and a*d > 45:
            for u in (-.35, .4): X, Y = (x+u*a, y+.6) if a >= d else (x+.6, y+u*d); s.komin(X, Y, f(X, Y)-.6, f(X, Y)+1.5, cz, .42)
    for x, y, a, d, h in c.get('dob', []): s.bryla(x-a, y-d, x+a, y+d, 'sy', [h, h-.7], w, o=.3)
    if 'bz' in c:
        x, y, a = c['bz']; s.box(x-.95, y-a/2, x-.7, y+a/2, 0, 3.4, bm)
    if 'maszt' in c:
        x, y = c['maszt']; z = max([s.h(q[4], q[5], q[2], q[3])(x-q[0], y-q[1]) for q in P if abs(x-q[0]) < q[2] and abs(y-q[1]) < q[3]] or [0]); s.maszt(x, y, max(0, z-.4), max(z+3.4, 10.5), .4, m('m'+c.get('mcol', 'd8dcdf'), c.get('mcol', 'd8dcdf'), .5, .3)); s.g.cyl(s.W(x, y, max(z+3.4, 10.5)+.1), .5, .45, bm, 'z', 14)
    return s.g


# id budynku: (model, wariant, zasieg w metrach, wysokosc)
WSIE = {'405660301': (ks_slawecin, None, 22, 20), '372318349': (ks_przysieki, None, 17, 28), '325254821': (ks_dorota, None, 16, 23), '325254822': (ks_przemienienia, None, 20, 26), '405666747': (ks_baczal, None, 22, 32), '1167530924': (kaplica_baczal, None, 11, 22),
        '405652628': (ks_lisow, None, 14, 24), '325254820': (ks_harklowa, None, 18, 29), '313584578': (dworzec_przysieki, None, 9, 13),
        '405648349': (gmach, 'przysieki_szkola', 0, 0), '405648533': (gmach, 'przysieki_osp', 0, 15), '405660187': (gmach, 'pusta_osp', 0, 16), '372317515': (gmach, 'siedliska_osp', 0, 15), '405642209': (gmach, 'trzcinica_szkola', 0, 0),
        '405642243': (gmach, 'trzcinica_osp', 0, 14), '405666858': (gmach, 'baczal_osp', 0, 13), '538738951': (gmach, 'baczal_hala', 0, 0), '538738952': (gmach, 'baczal_szkola', 0, 0), '405644462': (gmach, 'opacie_szkola', 0, 0), '405659872': (gmach, 'harklowa_szkola', 0, 0),
        '405660069': (gmach, 'harklowa_osp', 0, 14), '405660253': (gmach, 'kunowa_szkola', 0, 0), '894977122': (gmach, 'kunowa_osp', 0, 0), '405666355': (gmach, 'lisow_szkola', 0, 0), '405666119': (gmach, 'lisow_osp', 0, 15), '324347169': (gmach, 'gleboka_osp', 0, 16)}


def wpis(i, b):
    """Przerabia pomiar budynku na wpis modelu waznego miejsca."""
    fn, cfg, r, h = WSIE[i]; b = {**b, 'miejsce': fn.__name__, 'cfg': cfg, 'parts0': b['parts'], 'extra': []}
    r = r or max(max(abs(q[0])+q[2], abs(q[1])+q[3]) for q in b['parts'])+1.5; b['h'] = max(h, b['h']); b['parts'] = [[0, 0, r, r, 'flat', [1], 0]]; return b
