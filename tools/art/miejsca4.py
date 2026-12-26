"""Trzcinica: Karpacka Troja (skansen) i Zespol Szkol. Obrysy z mapy, dachy ze zdjec lotniczych, kolory ze zdjec. Bez napisow."""
import math, random
from miejsca import _belka
from miejsca3 import J


def _strzecha(s, x0, y0, x1, y1, n, ka, ok, o=.4):
    """Gruby dach z trzciny: n gx, gy albo hip; ka kalenica, ok okap."""
    m = s.mat('strzecha', 'ab9874', 1, 0, 0, .32, 7, .8); cie = s.mat('strzecha2', '6d5d48', 1, 0, 0, .3, 7, .8)
    cx, cy, a, b = (x0+x1)/2, (y0+y1)/2, (x1-x0)/2, (y1-y0)/2; p = [ka, ok, ok, 0]; c = min(a, b)*.85 if n == 'hip' else 0; f = s.h(n, [ka, ok, c] if n == 'hip' else p, a, b)
    for q in s.fc(n, a, b, o, c): s.poly([(cx+u, cy+v) for u, v in q], lambda x, y: f(x-cx, y-cy)-.42, lambda x, y: f(x-cx, y-cy)+.06, m)
    if n == 'gx': s.box(cx-a-o, cy-.22, cx+a+o, cy+.22, ka-.1, ka+.22, cie)
    elif n == 'gy': s.box(cx-.22, cy-b-o, cx+.22, cy+b+o, ka-.1, ka+.22, cie)
    return f, cx, cy, a, b


def chata(b, env):
    """Chata z bali albo z gliny (cfg 'glina'), kryta trzcina."""
    s = J(b, env); gl = b['cfg'] == 'glina'; q = max(b['parts0'], key=lambda t: t[2]*t[3]); x, y, a, d, n = q[0], q[1], q[2]-.35, q[3]-.35, q[4]
    if n not in ('gx', 'gy', 'hip'): n = 'gx' if a > d else 'gy'
    ok = 2.0; ka = min(max(b['hh'], ok+1.6), ok+min(a, d)*(1.25 if a*d < 25 else .8)+.3)
    be = s.mat('bale', '94775a', .95, 0, 0, .28, 9, .5); w = s.mat('glina', 'bfa27a', .95, 0, 0, .14, 5, .4); de = s.mat('deskis', '5a4638', .9, 0, 0, .2, 9, .4); cz = s.mat('wnetrze', '2b241d', 1)
    f, cx, cy, A, B = _strzecha(s, x-a, y-d, x+a, y+d, n, ka, ok); m = w if gl else be; s.box(x-a, y-d, x+a, y+d, 0, ok, m)
    if not gl:
        for i in range(6): z = .02+i*.29; e = .1; s.box(x-a-e, y-d-e, x+a+e, y+d+e, z, z+.2, be)
    if n == 'gx': s.pl('x', x+a+.02, [(y-d, ok-.05), (y+d, ok-.05), (y, ka-.3)], .15, m); s.mur(*s.E(x+a+.12, y-d, y+d), .5, .05, .95, 1.55, cz, '', .05, de)
    elif n == 'gy': s.pl('y', y+d+.02, [(x-a, ok-.05), (x+a, ok-.05), (x, ka-.3)], .15, m); s.mur(*s.S(x-a, x+a, y+d+.12), .5, .05, .95, 1.55, cz, '', .05, de)
    else: s.mur(*s.S(x-a, x+a, y+d+.1), .5, .05, .95, 1.35, cz, '', .05)
    if gl:
        for u in (-1, 1): s.box(x+u*a-.12, y+d-.1, x+u*a+.12, y+d+.12, 0, ok, de); s.box(x+a-.1, y+u*d-.12, x+a+.12, y+u*d+.12, 0, ok, de)
    return s.g


def _os(p, q):
    L = math.dist(p, q); return L, ((q[0]-p[0])/L, (q[1]-p[1])/L)


def _wal(s, p, q, w, h, seed=0, glina=True, blanki=True):
    h += seed % 3*.03
    """Odcinek walu przekladkowego: glina i bale, u gory pomost z dranic i ostrokol."""
    R = random.Random(seed); L, u = _os(p, q); n = (-u[1], u[0]); P = lambda t, e: (p[0]+u[0]*t+n[0]*e, p[1]+u[1]*t+n[1]*e)
    g = s.mat('wal', 'dcc39a' if glina else 'a88a66', .95, 0, 0, .16, 4, .5); be = s.mat('bale', '94775a', .95, 0, 0, .28, 9, .5); dr = s.mat('dranice', '92816c', .95, 0, 0, .25, 9, .4); r = w/2
    bryl = lambda t0, t1, e0, e1, z0, z1, m: s.poly([P(t0, e0), P(t1, e0), P(t1, e1), P(t0, e1)], z0, z1, m)
    bryl(0, L, -r, r, 0, h, g)
    for z in (h*.33, h*.68):
        bryl(-.05, L+.05, -r-.05, r+.05, z, z+.16, be)
    bryl(-.25, L+.25, -r-.25, r+.25, h, h+.2, dr)
    front = 1 if n[0]+n[1] < 0 else -1; e = -front*(r-.15)   # ostrokol po stronie dalszej od kamery nie zaslania pomostu
    if blanki:
        t = .15
        while t < L-.2:
            k = int(t/1.6) % 2; H = h+(1.55 if k else .95)+R.uniform(-.08, .08); c = P(t, e if front < 0 else -e)
            s.g.cyl(s.W(*c, h), .13, H-h, be, 'z', 6); t += .29


def waly(b, env):
    s = J(b, env); [_wal(s, *w) for w in b['cfg']]; return s.g


def _pal(s, p, q, h, be, seed):
    R = random.Random(seed); L, u = _os(p, q); t = .12
    while t < L:
        H = h+R.uniform(-.12, .12)+(1.0 if int(t/1.7) % 2 else 0); s.g.cyl(s.W(p[0]+u[0]*t, p[1]+u[1]*t, 0), .17, H, be, 'z', 7); t += .33
    n = (-u[1], u[0]); k = .22 if n[0]+n[1] > 0 else -.22
    _belka(s, (p[0]+n[0]*k, p[1]+n[1]*k, h*.72), (q[0]+n[0]*k, q[1]+n[1]*k, h*.72), .16, s.mat('bale2', '9b8162', .95, 0, 0, .25, 9, .5))


def brama(b, env):
    """Palisada z brama i drewniana straznica nad przejsciem."""
    s = J(b, env); p, q = b['cfg']; L, u = _os(p, q); P = lambda t, e=0: (p[0]+u[0]*t-u[1]*e, p[1]+u[1]*t+u[0]*e); c = L/2; w = 1.9
    be = s.mat('bale', '94775a', .95, 0, 0, .28, 9, .5); jb = s.mat('bale2', '9b8162', .95, 0, 0, .25, 9, .5); dr = s.mat('dranice', '92816c', .95, 0, 0, .25, 9, .4); cz = s.mat('wnetrze', '2b241d', 1)
    _pal(s, P(0), P(c-1.5), 3.1, be, 1); _pal(s, P(c+1.5), P(L), 3.1, be, 2)
    sq = lambda r, z0, z1, m: s.poly([P(c-r, -r), P(c+r, -r), P(c+r, r), P(c-r, r)], z0, z1, m)
    for t in (-1.6, 1.6):
        for e in (-1.6, 1.6): s.g.cyl(s.W(*P(c+t, e), 0), .24, 3.0, be, 'z', 8)
    sq(w-.12, 2.9, 6.3, be)
    for i in range(11): sq(w+(.1 if i % 2 else .02), 2.95+i*.3, 3.2+i*.3, jb if i % 3 else be)
    for a, d in ((P(c-w, w), P(c+w, w)), (P(c+w, w), P(c+w, -w)), (P(c+w, -w), P(c-w, -w)), (P(c-w, -w), P(c-w, w))):
        for g in ((a, d), (d, a)):
            nn = (g[1][1]-g[0][1], -(g[1][0]-g[0][0]))
            if nn[0]+nn[1] > 0 and (nn[0]*(g[0][0]-P(c)[0])+nn[1]*(g[0][1]-P(c)[1])) > 0: s.mur(*g, .5, 4.6, 1.1, .75, cz, '', .16, jb)
    s.stozek([P(c-w-.8, -w-.8), P(c+w+.8, -w-.8), P(c+w+.8, w+.8), P(c-w-.8, w+.8)], 6.25, (*P(c), 8.3), dr, .22)
    for i in range(3): r = (w+.8)*(1-i*.3); sq(r, 6.2+i*.6, 6.28+i*.62, dr) if i else None
    return s.g


def wieza(b, env):
    """Stalowa wieza widokowa 44 m: szesc kondygnacji, podesty na 20 i 33 m, czerwony daszek."""
    s = J(b, env); cz = s.mat('czst', 'a8373a', .5, .2); sz = s.mat('szst', 'a7adb2', .5, .4); de = s.mat('podest', '8f8a83', .8); da = s.dk('b03a3c', False); be = s.c('c9c6bf')
    R = lambda z: 3.7-1.0*min(z, 20)/20+.9*max(0, z-22)/11
    s.box(-4.6, -4.6, 4.6, 4.6, 0, .5, be); s.box(-2.1, -2.1, 2.1, 2.1, .5, 3.0, be)
    s.stozek([(-4.7, -4.7), (4.7, -4.7), (4.7, 4.7), (-4.7, 4.7)], 3.1, (0, 0, 5.2), da, .15)
    Z = [.5, 5.4, 10.3, 15.2, 20, 24.4, 28.7, 33]; K = [(-1, -1), (1, -1), (1, 1), (-1, 1)]; P = lambda k, z: (K[k % 4][0]*R(z), K[k % 4][1]*R(z), z)
    for i, (z0, z1) in enumerate(zip(Z, Z[1:])):
        for k in range(4):
            _belka(s, P(k, z0), P(k, z1), .34, cz); _belka(s, P(k, z1), P(k+1, z1), .22, cz); _belka(s, P(k, z0), P(k+1, z1), .16, cz); _belka(s, P(k+1, z0), P(k, z1), .16, cz)
        r = 1.7; zm = (z0+z1)/2; s.box(-r, -r-.9, r, -r+.1, zm-.06, zm+.06, sz); s.box(-r, r-.1, r, r+.9, z1-.06, z1+.06, sz)
        s.tri([(-r, -r, zm), (-r+1.3, -r, zm), (-r+1.3, r, z0+.05), (-r, r, z0+.05)], sz, .16); s.tri([(r-1.3, -r, zm), (r, -r, zm), (r, r, z1), (r-1.3, r, z1)], sz, .16)
        _belka(s, (-r, -r, zm+1), (-r, r, z0+1), .06, sz); _belka(s, (r, -r, zm+1), (r, r, z1+1), .06, sz)
    for z, r in ((20, 4.7), (33, 5.3)):
        O = s.kolo(0, 0, r, 8, math.pi/8); s.poly(O, z-.12, z+.1, de)
        for p, q in zip(O, O[1:]+O[:1]):
            _belka(s, (*p, z-.2), (*q, z-.2), .22, cz)
            for h in (.45, .8, 1.15): _belka(s, (*p, z+h), (*q, z+h), .07, sz)
            for t in (0, .5): x, y = p[0]+(q[0]-p[0])*t, p[1]+(q[1]-p[1])*t; s.box(x-.05, y-.05, x+.05, y+.05, z, z+1.15, sz)
    for x, y in K: _belka(s, (x*3.6, y*3.6, 33), (x*3.0, y*3.0, 37.2), .28, cz)
    s.stozek([(x*3.9, y*3.9) for x, y in K], 37.2, (0, 0, 41), da, .2); s.box(-.07, -.07, .07, .07, 40.8, 44, sz)
    return s.g


def schody(b, env):
    """Metalowe schody na wzgorze: zygzak pomostow z poreczami."""
    s = J(b, env); m = s.mat('szst', 'a7adb2', .5, .4); d = s.mat('podest', '8f8a83', .8); L = b['cfg']
    for j, (p, q) in enumerate(zip(L, L[1:])):
        j %= 3; l, u = _os(p, q); n = (-u[1]*.7, u[0]*.7); a = (p[0]-u[0]*.5, p[1]-u[1]*.5); c = (q[0]+u[0]*.5, q[1]+u[1]*.5)
        s.poly([(a[0]+n[0], a[1]+n[1]), (c[0]+n[0], c[1]+n[1]), (c[0]-n[0], c[1]-n[1]), (a[0]-n[0], a[1]-n[1])], .45+j*.012, .56+j*.012, d)
        for e in (1, -1):
            _belka(s, (p[0]+n[0]*e, p[1]+n[1]*e, 1.5), (q[0]+n[0]*e, q[1]+n[1]*e, 1.5), .07, m)
            for i in range(int(l/1.5)+1): t = i/max(1, int(l/1.5)); x, y = p[0]+(q[0]-p[0])*t+n[0]*e, p[1]+(q[1]-p[1])*t+n[1]*e; s.box(x-.04, y-.04, x+.04, y+.04, 0, 1.5, m)
        for i in range(int(l/.35)): t = (i+.5)/int(l/.35); x, y = p[0]+(q[0]-p[0])*t, p[1]+(q[1]-p[1])*t; s.poly([(x+n[0]+u[0]*.05, y+n[1]+u[1]*.05), (x+n[0]-u[0]*.05, y+n[1]-u[1]*.05), (x-n[0]-u[0]*.05, y-n[1]-u[1]*.05), (x-n[0]+u[0]*.05, y-n[1]+u[1]*.05)], .57, .63, m)
    return s.g


def pawilon(b, env):
    """Pawilon wystawowy: jasny klin z dachem unoszacym sie nad wejsciem na czerwonym slupie i niskie ceglane skrzydlo."""
    s = J(b, env); ox, oy = b['o']; T = lambda L: [(x-ox, y-oy) for x, y in L]
    bi = s.c('e4e5e2'); cr = s.c('b5533f'); gr = s.mat('grafit', '4a525a', .6, .1); br = s.ce('a9532f'); da = s.mat('dachp', '99a0a6', .7, 0, 0, .06, 2); ra = s.rama; ts = s.szyba
    Z = lambda x, y: 6.9+(x+ox-9540)*.056
    body = T([(9540.7, 4211.7), (9545, 4196.3), (9547.9, 4197.2), (9549.5, 4191.4), (9552.8, 4192.6), (9564.3, 4195.8), (9563.3, 4199.6), (9577, 4207.6), (9591.3, 4219.2), (9585.9, 4223.9), (9588.9, 4225.1)])
    s.poly(body, 0, lambda x, y: Z(x, y)-.2, bi)
    d = T([(9539.3, 4212.6), (9543.8, 4194.7), (9548.4, 4189.9), (9565.2, 4194.4), (9579, 4206.8), (9592.6, 4218.2), (9601, 4230.6)])
    s.poly(d, lambda x, y: Z(x, y)-.55, lambda x, y: Z(x, y)+.02, gr); cx, cy = sum(p[0] for p in d)/7, sum(p[1] for p in d)/7
    s.poly([(cx+(x-cx)*.965, cy+(y-cy)*.955) for x, y in d], lambda x, y: Z(x, y), lambda x, y: Z(x, y)+.08, da)
    W, E = T([(9540.7, 4211.7), (9588.9, 4225.1)]); w = (E, W); f = lambda t: 1-t; L = math.dist(E, W)
    s.mur(*w, .5, 0, L-.2, .5, gr, '', .06)
    for i in range(9): s.mur(*w, f(.025+i*.031), 1.0, .62, 4.6, ts, '', .07, gr if i % 2 else None)
    s.mur(*w, f(.362), .5, 5.6, 6.5, cr, '', .1)
    for t, l in ((.52, 7.0), (.72, 7.6)):
        for z in (1.5, 5.1): s.mur(*w, f(t), z, l, 1.05, ts, '', .07, ra); [s.mur(*w, f(t+(k-1.5)*l/4/L), z, .12, 1.05, ra, '', .1) for k in range(1, 4)]
    a, c, e = T([(9591.3, 4219.2), (9585.9, 4223.9), (9588.9, 4225.1)])
    s.mur(a, c, .5, .1, 5.6, 7.6, ts, '', .08, gr); [s.mur(a, c, t, .1, .14, 7.6, gr, '', .14) for t in (.12, .37, .62, .87)]; [s.mur(a, c, .5, z, 5.6, .14, gr, '', .14) for z in (2.8, 5.2)]
    X, Y = T([(9597.4, 4227.6)])[0]; s.g.cyl(s.W(X, Y, 0), .55, Z(X, Y)-.5, cr, 'z', 20)
    s.poly(T([(9585.9, 4223.9), (9592.5, 4218.4), (9601, 4230.6), (9588, 4226.6)]), 0, .12, s.kamien)
    # Skrzydlo.
    N0, N1, S1, S0 = T([(9580.4, 4206.5), (9627, 4164.7), (9635, 4174.1), (9587.4, 4214.7)]); q = [N0, N1, S1, S0]; s.poly(q, 0, 4.25, br)
    mx, my = sum(p[0] for p in q)/4, sum(p[1] for p in q)/4; s.poly([(mx+(x-mx)*1.012, my+(y-my)*1.03) for x, y in q], 4.1, 4.6, gr); s.poly([(mx+(x-mx)*.99, my+(y-my)*.95) for x, y in q], 4.5, 4.66, da)
    v = (S1, S0); L = math.dist(*v)
    for i in range(11): s.mur(*v, .055+i*.082, 1.7, 3.5, 1.15, ts, '', .07, ra); [s.mur(*v, .055+i*.082+k*1.1/L, 1.7, .1, 1.15, ra, '', .1) for k in (-.5, .5)]
    s.mur(*v, .46, .1, 1.5, 2.5, gr, '', .16); s.mur(*v, .5, 0, L-.2, .4, gr, '', .05)
    s.mur(N1, S1, .5, .4, 1.3, 2.4, gr, '', .1); s.mur(N1, S1, .5, .4, 9, .3, gr, '', .06)
    for i in range(7):
        t = .1+i*.13; x, y = N0[0]+(N1[0]-N0[0])*t+3, N0[1]+(N1[1]-N0[1])*t+4; s.komin(x, y, 4.5, 5.5, s.c('e9e9e4'), .32)
    for t0, t1 in ((.1, .4), (.55, .85)):
        L2 = (S0[0]-S1[0], S0[1]-S1[1]); n = (.65, .76); A = lambda t, e: (S1[0]+L2[0]*t+n[0]*e, S1[1]+L2[1]*t+n[1]*e); s.poly([A(t0, 1.6), A(t1, 1.6), A(t1, 3.0), A(t0, 3.0)], 0, .5, s.kamien); s.poly([A(t0+.01, 1.8), A(t1-.01, 1.8), A(t1-.01, 2.8), A(t0+.01, 2.8)], .45, .95, s.mat('trawki', '9aa25a', 1, 0, 0, .3, 9, .8))
    for x, y in T([(9556, 4205), (9560.5, 4207), (9566, 4214)]): z = Z(x, y); s.box(x-1.1, y-.8, x+1.1, y+.8, z, z+.9, s.c('eceeec')); s.komin(x+2.2, y+.8, z, z+1.1, s.c('d8dcdc'), .28)
    return s.g


def szk_blok(b, env):
    """Glowny budynek szkoly: piec pieter, plaski dach z panelami."""
    s = J(b, env); w = s.c('d8d0bf'); g = s.c('c3bbab'); x, y = 8.03, 27.29; H = 16.9; s.plaski(-x, -y, x, y, H, w, .55); s.box(-x-.06, -y-.06, x+.06, y+.06, 0, 1.0, g)
    for k in range(5):
        z = 1.75+k*3.15; s.row(s.E(x, -y+.4, y-.4), z, 19, 1.95, 1.75, '', s.rama); s.mur(*s.E(x, -y, y), .5, z-.55, 2*y-.4, .28, g, '', .03)
        s.row(s.S(-1.6, 1.6, y), z, 1, 1.7, 1.75, '', s.rama)
    pv = s.mat('panelpv', '1f2c46', .25, .3)
    for i in range(16):
        for u in (-3.4, 2.4):
            yy = -y+2.6+i*3.2; s.tri([(u-2.0, yy, H+1.25), (u+2.0, yy, H+1.25), (u+2.0, yy+1.6, H+.45), (u-2.0, yy+1.6, H+.45)], pv, .08); [s.box(u+e-.05, yy, u+e+.05, yy+.1, H, H+1.2, s.stal) for e in (-1.7, 1.7)]
    for yy in (-22, -6, 11, 20): s.komin(-.5, yy, H, H+1.9, w, .5)
    s.box(x, 5.2, x+2.4, 8.4, 2.9, 3.15, g); s.mur(*s.E(x, 5.2, 8.4), .5, .1, 2.2, 2.6, s.drzwi, '', .1, s.rama); return s.g


def szk_lacznik(b, env):
    s = J(b, env); w = s.c('ddd6c6'); da = s.dk('8a4c52', False); s.bryla(-19.7, -4.2, 18.6, 4.2, 'gx', [8.3, 7.1, 7.1, 0], w, da, .45); s.box(-19.8, -4.3, 18.6, 4.3, 0, .6, s.kamien)
    for z in (1.2, 4.4): s.row(s.S(-9, 18.2, 4.2), z, 9, 2.4, 1.7, '', s.rama)
    for yy in (-2.4, 2.4):
        for i in range(24): s.box(-19.6+i*1.6, yy-1.9, -19.55+i*1.6, yy+1.9, 7.2, 7.25, da)
    return s.g


def szk_boczny(b, env):
    """Nizsze budynki szkoly: dwie biale bryly z pochylymi dachami i pasami swietlikow, za nimi plaski lacznik."""
    s = J(b, env); w = s.c('ecebe4'); bl = s.mat('dachb', 'dfe2e2', .55, 0, 0, .05, 2); sw = s.mat('swietlik', '55616b', .25, .1)
    s.plaski(-8.2, -8.6, 16.2, 4.6, 6.6, s.c('d3cdbf'), .35)
    s.row(s.E(16.2, -8, 4.2), 1.1, 4, 1.9, 1.6, '', s.rama); s.row(s.E(16.2, -8, 4.2), 4.1, 4, 1.9, 1.6, '', s.rama)
    for x0, y0, x1, y1, h0, h1 in ((-17, -8.6, -7.8, 4.2, 8.4, 7.4), (-9, 2.2, 10.2, 11.2, 9.4, 8.2)):
        f = s.bryla(x0, y0, x1, y1, 'sy', [h0, h1], w, bl, .35); s.box(x0-.05, y0, x1+.05, y1+.05, 0, .6, s.kamien); n = 3 if y1-y0 > 10 else 2
        for i in range(n): y = y0+(i+.6)*(y1-y0)/n; X0, X1 = x0+1.6, x1-(1.6 if n == 3 else 9); s.poly([(X0, y-.6), (X1, y-.6), (X1, y+.6), (X0, y+.6)], lambda x, y: f(x, y), lambda x, y: f(x, y)+.3, sw)
        k = max(2, int((x1-x0)/3.1))
        for z in (1.2, 4.6): s.row(s.S(x0+.4, x1-.4, y1), z, k, 2.2, 1.6, '', s.rama); s.row(s.E(x1, max(y0, 4.9) if x1 > 0 else y0+.4, y1-.3), z, 2 if x1 > 0 else 3, 1.8, 1.6, '', s.rama)
    s.mur(*s.S(-9, 10.2, 11.2), .3, .1, 2.2, 2.6, s.drzwi, '', .16, s.rama); s.box(3, 11.1, 6.4, 13.2, 3.0, 3.2, s.c('b5653f')); return s.g


def szk_czerwony(b, env):
    s = J(b, env); w = s.c('ecebe4'); s.bryla(-8.8, -8.0, 8.8, 10.3, 'gy', [10.1, 8.0, 8.0, 0], w, s.dk('ab5f62', False), .4); s.bryla(-8.8, -10.3, 8.8, -8.0, 'gy', [10.1, 8.0, 8.0, 0], w, s.mat('dachj', 'b9bdc0', .6, 0, 0, .06, 2), .4)
    s.box(-.25, -10.6, .25, 10.7, 10.05, 10.25, s.c('b9bdc0')); s.box(-8.9, -10.4, 8.9, 10.4, 0, .7, s.kamien); s.row(s.E(8.8, -9.5, 9.6), 4.8, 6, 2.1, 1.8, '', s.rama); s.row(s.S(-8, 8, 10.3), 4.8, 3, 1.6, 1.8, '', s.rama); s.mur(*s.S(-8, 8, 10.3), .5, .1, 1.8, 2.5, s.drzwi, '', .1, s.rama); return s.g


def szk_niski(b, env):
    s = J(b, env); w = s.c('e0d9c8'); s.plaski(-9.2, -16, 10.8, 16, 8.4, w, .5); s.box(-9.3, -16.1, 10.9, 16.1, 0, .7, s.kamien)
    for z in (1.4, 4.9): s.row(s.E(10.8, -15.6, 15.6), z, 11, 1.8, 1.7, '', s.rama); s.row(s.S(-8.8, 10.4, 16), z, 6, 1.8, 1.7, '', s.rama)
    s.box(1.2, -7.6, 3.0, -.4, 8.4, 9.3, s.szyba); s.komin(-4, 6, 8.4, 9.8, w, .5); s.komin(4, 9, 8.4, 9.8, w, .5); s.box(10.8, 0, 13, 4, 2.9, 3.1, s.stal); s.mur(*s.E(10.8, .4, 3.6), .5, .1, 2.0, 2.6, s.drzwi, '', .1, s.rama); return s.g


def hala(b, env):
    """Hala sportowa 30 x 50 m; brak zdjecia, wiec neutralnie: jasne plyty i szary dach."""
    s = J(b, env); w = s.c('e8e9e6', .02); g = s.mat('grafit', '4a525a', .6, .1); da = s.mat('dachh', '9aa1a7', .6, .1, 0, .05, 2); f = s.bryla(-15, -24.1, 15, 24.1, 'gy', [10.8, 8.2, 8.2, 0], w, da, .5); s.box(-15.08, -24.18, 15.08, 24.18, 0, 1.0, g)
    for i in range(33): s.poly([(-15.4, -24.3+i*1.5), (15.4, -24.3+i*1.5), (15.4, -24.2+i*1.5), (0, -24.2+i*1.5), (-15.4, -24.2+i*1.5)], lambda x, y: f(max(-15, min(15, x)), y)-.05, lambda x, y: f(max(-15, min(15, x)), y)+.12, da) if 0 else [s.tri([(q*15.4, -24.3+i*1.5, 8.2), (0, -24.3+i*1.5, 10.98), (0, -24.2+i*1.5, 10.98), (q*15.4, -24.2+i*1.5, 8.2)], da, .08) for q in (-1, 1)]
    s.row(s.E(15, -23, 23), 5.3, 8, 4.8, 1.7, '', g); s.mur(*s.E(15, -24, 24), .5, 4.2, 48, .3, g, '', .04); s.row(s.S(-13, 13, 24.1), 5.3, 4, 5.2, 1.7, '', g); s.mur(*s.S(-15, 15, 24.1), .5, 4.2, 30, .3, g, '', .04)
    s.box(-4, 24.1, 4, 26.4, 3.0, 3.3, g); s.mur(*s.S(-15, 15, 24.1), .5, .1, 4.6, 2.8, s.szyba, '', .1, g); s.row(s.E(15, -20, 20), 1.2, 4, 1.4, 1.4, '', g); return s.g


# id budynku: (model, wariant, zasieg, wysokosc)
CH = {**{str(i): (chata, 'glina', 0, 0) for i in range(298412870, 298412876)}, **{str(i): (chata, 'bale', 0, 0) for i in (298412876, 298412877, 298412878, 298412879, 298412881, 298412882, 298412883, 298412884, 298412885, 298412886, 298412888, 298412894, 298412880, 500103173, 1135872194)}}
TRZCINICA = {**CH, '298412900': (pawilon, None, 56, 11), '372318436': (szk_blok, None, 28.5, 19), '533750790': (szk_lacznik, None, 20.5, 9), '372318335': (szk_boczny, None, 18, 11), '372318753': (szk_czerwony, None, 14, 11), '372318775': (szk_niski, None, 20, 10), '6186731700': (hala, None, 27, 12)}
# Rzeczy, ktorych nie bylo na mapie: id, model, punkty w metrach mapy, zasieg, wysokosc, obrys (szerokosc).
NOWE = {
    97000000001: (wieza, [(9204.5, 4185)], 6.5, 45, 4.6),
    97000000002: (brama, [(9420, 4102.1), (9429.2, 4117.9)], 0, 9, 1.2),
    97000000003: (waly, [[(9460.6, 4134.3), (9473.7, 4136.2), 2.6, 3.0, 3], [(9476.4, 4136.7), (9483, 4137.8), 2.6, 3.0, 4]], 0, 6, 1.4),
    97000000004: (waly, [[(9461.4, 4147.8), (9474, 4147.1), 3.2, 3.6, 5]], 0, 6, 1.7),
    97000000005: (waly, [[(9466.6, 4167.1), (9479.6, 4167.9), 2.6, 3.4, 6]], 0, 6, 1.4),
    97000000006: (waly, [[(9356.6, 4120.4), (9360.2, 4134.8), 3.2, 3.4, 7]], 0, 6, 1.7),
    97000000007: (waly, [[(9497.3, 4085.4), (9497.3, 4106.7), 3.2, 3.4, 8]], 0, 6, 1.7),
    97000000008: (waly, [[(9428.4, 4066), (9432.9, 4062.6), 3.2, 3.2, 9], [(9432.9, 4062.6), (9449.7, 4055.7), 3.2, 3.2, 10]], 0, 6, 1.7),
    97000000009: (waly, [[(9364.4, 4095.1), (9376, 4087.6), 2.4, 2.6, 11, False], [(9376, 4087.6), (9387, 4082), 2.4, 2.6, 12, False], [(9387, 4082), (9398.5, 4078.1), 2.4, 2.6, 13, False]], 0, 6, 1.3),
    97000000010: (waly, [[(9241, 4146), (9243.4, 4161.4), 2.6, 3.2, 14]], 0, 6, 1.4),
    97000000011: (schody, [(9482.9, 4148.1), (9483.6, 4151.8), (9478.4, 4153.1), (9478.9, 4156.2), (9483.9, 4155.6), (9484.3, 4157.0), (9479.4, 4158.0), (9480.3, 4160.8), (9484.9, 4160.4), (9485.3, 4161.8), (9480.6, 4162.9), (9482.5, 4172.8), (9487.7, 4172.2), (9488.3, 4175.0), (9483.2, 4176.4), (9484.2, 4178.0), (9488.5, 4177.3), (9489.1, 4180.1), (9484.1, 4181.6), (9484.6, 4183.0), (9489.5, 4182.3), (9490.7, 4186.7), (9485.8, 4188.0), (9486.0, 4189.6), (9490.9, 4188.8), (9491.7, 4191.6), (9486.9, 4193.1), (9487.4, 4194.4), (9492.0, 4193.8), (9493.7, 4201.8)], 0, 2, .8),
}


def punkty(i):
    fn, c, *_ = NOWE[i]
    return [p for w in c for p in w[:2]] if fn is waly else c


def nowy(i):
    """Wpis renderu dla rzeczy spoza mapy."""
    fn, c, r, h, w = NOWE[i]; P = punkty(i); x0, x1, y0, y1 = min(p[0] for p in P), max(p[0] for p in P), min(p[1] for p in P), max(p[1] for p in P); o = [round((x0+x1)/2, 2), round((y0+y1)/2, 2)]
    L = lambda p: (p[0]-o[0], p[1]-o[1]); cfg = [[L(q[0]), L(q[1]), *q[2:]] for q in c] if fn is waly else [L(p) for p in c]
    r = r or max(x1-x0, y1-y0)/2+2.5
    return {'o': o, 'a': 0, 'kind': -1, 'floors': 1, 'h': h, 'dorm': 0, 'extra': [], 'e': 0, 'r': 4, 'miejsce': fn.__name__, 'cfg': cfg, 'parts': [[0, 0, r, r, 'flat', [1], 0]]}


def wpis(i, b):
    fn, cfg, r, h = TRZCINICA[i]; b = {**b, 'miejsce': fn.__name__, 'cfg': cfg, 'parts0': b.get('parts0', b['parts']), 'extra': [], 'dorm': 0, 'hh': b.get('hh', b['h'])}
    if fn is pawilon: b['a'] = 0
    r = r or max(max(abs(q[0])+q[2], abs(q[1])+q[3]) for q in b['parts0'])+1.5; b['h'] = max(h, b['hh']); b['parts'] = [[0, 0, r, r, 'flat', [1], 0]]; return b
