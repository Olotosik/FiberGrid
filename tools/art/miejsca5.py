"""Budynki o trudnym obrysie: dach z polaci policzonych przez tools/polacie.py, sciany na dokladnym obrysie.
Do tego stara plebania i hala sportowa w Trzcinicy (wedlug zdjec). Bez napisow."""
import colorsys, math
from miejsca3 import J


def _barwa(c):
    """Zdjecie lotnicze jest wyplowiale: wiecej nasycenia, mniej jasnosci."""
    r, g, b = (int(c[i:i+2], 16)/255 for i in (0, 2, 4)); h, s, v = colorsys.rgb_to_hsv(r, g, b)
    if s > .12 and (h < .1 or h > .9): h, s, v = .025, min(.62, s*2.6+.1), v*.86
    else: s, v = min(.24, s), min(.74, v*.82)
    return '%02x%02x%02x' % tuple(int(round(t*255/10)*10) for t in colorsys.hsv_to_rgb(h, s, v))


def _dach(s, b, grub=.22):
    """Siatka dachu: kazda polac w swoim kolorze, strome uskoki w kolorze sciany."""
    S = b['siatka']; V = S['v']; G = {}; ile = {}
    for f in S['f']: ile[f[3]] = ile.get(f[3], 0)+1
    K = [_barwa(c) for c in S['k']]; R = lambda c: [int(c[i:i+2], 16) for i in (0, 2, 4)]; wz = []
    for k in sorted(range(len(K)), key=lambda k: -ile.get(k, 0)):      # podobne odcienie polaci to ten sam dach
        c = next((c for c in wz if sum(abs(u-v) for u, v in zip(R(c), R(K[k]))) < 75), None)
        if c: K[k] = c
        else: wz.append(K[k])
    for f in S['f']: G.setdefault(None if f[3] < 0 else (K[f[3]], S['nach'][f[3]] > .14), []).append(f[:3])
    for key, F in G.items():
        c, stromy = key or (None, 0)
        r = [int(c[i:i+2], 16) for i in (0, 2, 4)] if c else None; czer = c and r[0] > r[2]+40
        m = s.sciana if c is None else s.dk(c) if czer and stromy else s.mat('pol'+c, c, .85, 0, 0, .06, 2); idx = {}; v = []; fs = []
        for t in F:
            q = []
            for i in t:
                if i not in idx: idx[i] = len(v); x, y, z = V[i]; v.append(s.W(x, y, z+.05))
                q.append(idx[i])
            fs.append(tuple(q))
        s.g.mesh(v, fs, m)
    # Brzeg dachu: pionowy pas pod krawedzia siatki.
    E = {}
    for f in S['f']:
        for a, c in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0])): E[frozenset((a, c))] = E.get(frozenset((a, c)), 0)+1
    v, fs = [], []
    for e, n in E.items():
        if n == 1:
            a, c = (V[i] for i in e); k = len(v); v += [s.W(a[0], a[1], a[2]+.05), s.W(c[0], c[1], c[2]+.05), s.W(c[0], c[1], c[2]-grub), s.W(a[0], a[1], a[2]-grub)]; fs.append((k, k+1, k+2, k+3))
    s.g.mesh(v, fs, s.obr)


def _sciany(s, b, plask):
    S = b['siatka']; V = S['v']; Q = S['s']; v, fs = [], []; top = []
    B = {}
    for x, y, z in V: B.setdefault((int(x//2), int(y//2)), []).append((x, y, z))
    def Z(x, y):
        c = [p for i in (-1, 0, 1) for j in (-1, 0, 1) for p in B.get((int(x//2)+i, int(y//2)+j), [])]
        return min(c, key=lambda p: (p[0]-x)**2+(p[1]-y)**2)[2] if c else 3
    for j, p in enumerate(Q):
        q = Q[(j+1) % len(Q)]; L = math.dist(p, q); n = max(1, int(L/.8)); k = len(v); h = []
        for i in range(n+1):
            t = i/n; x, y = p[0]+(q[0]-p[0])*t, p[1]+(q[1]-p[1])*t; z = Z(x, y); h.append(z); v += [s.W(x, y, 0), s.W(x, y, z+.02)]
        fs += [(k+2*i, k+2*i+2, k+2*i+3, k+2*i+1) for i in range(n)]; top.append((p, q, L, min(h[len(h)//6:max(len(h)//6+1, len(h)*5//6)]), sum(h)/len(h)))
        if plask and L > .5:          # attyka
            ux, uy = (q[0]-p[0])/L, (q[1]-p[1])/L; nx, ny = uy, -ux
            H = [sorted(h[max(0, i-2):i+3])[len(h[max(0, i-2):i+3])//2] for i in range(n+1)]; g = [(p[0]+(q[0]-p[0])*i/n+nx*e, p[1]+(q[1]-p[1])*i/n+ny*e, H[i]+d) for i in range(n+1) for e, d in ((.05, -.25), (.05, .4), (-.3, .4), (-.3, -.25))]
            s.g.mesh([s.W(*c) for c in g], [(4*i+j, 4*i+j+4, 4*i+(j+1) % 4+4, 4*i+(j+1) % 4) for i in range(n) for j in range(3)]+[(0, 1, 2, 3), (4*n, 4*n+1, 4*n+2, 4*n+3)], s.obr)
    s.g.mesh(v, fs, s.sciana); return top


# styl: (kolor scian, okna: 'm' mieszkania, 'b' biura i szkoly, 'k' kamienica, 'w' witryny, 'g' bramy, 's' szopa; kolor obrobek)
STYL = {'357165220': ('d9d2c0', 'g', '8a8f94'), '964940088': ('d4dadd', 'g', '9aa3a9'), '405605017': ('dcdedb', 'w', '5e6a74'), '405605018': ('d5dade', 'w', '6b747b'), '405605286': ('dcdedb', 'w', '5e6a74'), '354076301': ('cfc8b8', 'b', '7b7f84'),
        '354075539': ('ecd9ad', 'k', 'f3ede0'), '354076120': ('eee6d2', 'm', 'b9785a'), '354076651': ('e6cfa6', 'k', 'f3ede0'), '357468078': ('ead9b0', 'b', 'e9e4d8'), '354075526': ('e9dfc6', 'm', '8d9297'), '354075690': ('ece3cd', 'k', 'd5d8da'),
        '354076082': ('ead6b4', 'k', 'efe9dc'), '354083102': ('f0dfb4', 'm', 'c98a5a'), '405609279': ('dfe1de', 'w', '4d5f78'), '405609709': ('efe2c4', 'w', 'a65a44'), '836502516': ('a9825c', 's', '7b5a3e'), '328141607': ('eadfbe', 'b', '9a9fa4'),
        '357165167': ('cdd3d2', 'g', '8a9296'), '717329107': ('dde0df', 'w', '596a80'), '372318344': ('d6cfbf', 'g', '7a8796'), '372318348': ('dfd8c8', 'b', '7f868c')}


def obrys(b, env):
    s = J(b, env); kol, st, ob = b['cfg']; s.sciana = s.mat('deska', '7d5a3c', .9, 0, 0, .18, 2.5, .4) if st == 's' else s.c(kol, .04); s.obr = s.c(ob, .03); plask = max(b['siatka']['nach']) < .13 or st == 'w' and b['siatka']['nach'][0] < .1 and len(b['siatka']['k']) < 4
    _dach(s, b); T = _sciany(s, b, plask); ca, sa = math.cos(b['a']), math.sin(b['a']); wid = []
    for p, q, L, h, _ in T:
        ux, uy = (q[0]-p[0])/L, (q[1]-p[1])/L; nx, ny = uy, -ux
        if L > .6 and st != 's': s.poly([(p[0]+nx*.07, p[1]+ny*.07), (q[0]+nx*.07, q[1]+ny*.07), (q[0]-nx*.1, q[1]-ny*.1), (p[0]-nx*.1, p[1]-ny*.1)], 0, .55, s.kamien)
        if (nx*ca-ny*sa)+(nx*sa+ny*ca) > .1 and L > 2.2 and h > 2.6: wid.append((p, q, L, h))
    gl = max(wid, key=lambda w: w[2], default=None); ram = s.rama if st not in 'wg' else s.obr
    for w in wid:
        p, q, L, h = w; W = (p, q)
        if st in 'mkb':
            fl = max(1, int((h-.5)/2.95)); dz = min(3.6, (h-.4)/fl); gap, sz, ho = {'m': (2.7, 1.35, 1.45), 'k': (2.35, 1.0, 1.75), 'b': (2.6, 1.9, 1.75)}[st]; n = max(1, int((L-.6)/gap))
            for k in range(fl):
                par = st == 'k' and k == 0 and fl > 1 and L > 5
                if par: s.row(W, .5, max(1, int(L/3.4)), 2.2, 2.2, '', s.obr)
                else: s.row(W, k*dz+1.0, n, sz, min(ho, dz-1.15), '', ram)
                if st == 'k' and k: s.mur(*W, .5, k*dz+.25, L, .16, s.obr, '', .12)
                if st == 'm' and k and n > 2:          # balkony co trzecie okno
                    for i in range(1, n, 3): t = (i+.5)/n; s.mur(*W, t, k*dz+.05, 2.3, .16, s.kamien, '', 1.1); s.mur(*W, t, k*dz+.2, 2.3, .8, s.obr, '', 1.12); s.mur(*W, t, k*dz+.98, 2.4, .08, s.rama, '', 1.16)
            if w is gl and not (st == 'k' and fl > 1): s.mur(*W, .5, .1, 1.5, 2.3, s.drzwi, '', .14, s.rama); s.mur(*W, .5, 2.65, 2.4, .16, s.obr, '', 1.0)
        elif st == 'w':
            s.mur(*W, .5, max(3.2, h-1.5), L, .9, s.obr, '', .1)
            if w is gl or L > 25: s.row(W, .5, max(2, int(L*.7/3)), 2.5, 2.4, '', s.obr, .15, .85); s.mur(*W, .5, 3.0, min(L*.72, 30), .25, s.obr, '', 1.4)
            else: s.row(W, 2.6 if h > 4.4 else 1.3, max(1, int(L/4.5)), 2.2, .8, '', s.obr)
        elif st == 'g':
            n = max(1, int(L/5.2)); m = s.mat('brama', '8a9299', .5, .2)
            for i in range(n):
                t = (i+.5)/n
                if i % 3 != 2 and L > 8: s.mur(*W, t, .05, 3.3, min(3.5, h-.7), m, '', .08, s.obr)
                else: s.mur(*W, t, 1.5, 1.7, min(1.2, h-2.2), s.szyba, '', .07, s.rama)
            if h > 5.6: s.row(W, h-1.6, max(1, int(L/3.2)), 2.0, .8, '', s.obr)
        else: s.mur(*W, .5, .05, min(3.2, L*.5), min(2.9, h-.5), s.mat('deska2', '5a3d28', .9, 0, 0, .2, 9, .4), '', .08)
    for e in b['extra']:
        if e[0] == 'k': s.komin(e[1], e[2], e[3]-2.0, e[3]+.2, s.ce('a8583f') if st in 'ksm' else s.sciana, .35)
    return s.g


def plebania(b, env):
    """Stara plebania w Trzcinicy (biblioteka): parterowa, jasny plaski dach z blachy, gzyms, wysokie okna w obramieniach, ganek."""
    s = J(b, env); s.sciana = s.c('f0e6cf', .03); bi = s.c('faf7ef', .02); s.obr = bi; b['siatka']['k'] = ['dfe4e6']*len(b['siatka']['k']); _dach(s, b, .3); T = _sciany(s, b, False); ca, sa = math.cos(b['a']), math.sin(b['a'])
    for p, q, L, h, _ in T:
        if L < .4: continue
        ux, uy = (q[0]-p[0])/L, (q[1]-p[1])/L; nx, ny = uy, -ux; P = lambda t, e: (p[0]+ux*t+nx*e, p[1]+uy*t+ny*e); pas = lambda z0, z1, e: s.poly([P(-e, e), P(L+e, e), P(L, -.1), P(0, -.1)], z0, z1, bi)
        s.poly([P(-.1, .1), P(L+.1, .1), P(L, -.1), P(0, -.1)], 0, .8, s.kamien); lo = min(h, 5.1); pas(lo-.55, lo-.35, .1); pas(lo-.35, lo-.12, .24)
        if L > 4: [s.poly([P(t, .1), P(t+.6, .1), P(t+.6, -.1), P(t, -.1)], .8, lo-.5, bi) for t in (0, L-.6)]
        if (nx*ca-ny*sa)+(nx*sa+ny*ca) > .1 and L > 3.5:
            n = 5 if L > 17 else 4 if L > 12 else max(1, int(L/2.6)); s.row((p, q), 1.55, n, 1.05, 2.15, '', bi, .04, .96, d=.1)
            for i in range(n): t = .04+.92*(i+.5)/n; s.mur(p, q, t, 3.9, 1.7, .16, bi, '', .24); s.mur(p, q, t, 1.3, 1.6, .14, bi, '', .2); s.mur(p, q, t, 1.55, .07, 2.15, s.rama, '', .14); s.mur(p, q, t, 2.95, 1.05, .07, s.rama, '', .14)
        elif (nx*ca-ny*sa)+(nx*sa+ny*ca) > .1 and L > 1.6: s.mur(p, q, .5, .8, 1.2, 2.4, s.drzwi, '', .14, bi)
    for x, y in ((-3.6, .9), (.4, 1.5), (3.8, .4)): s.komin(x, y, 6.5, 9.7, s.ce('b0664c'), .42)
    return s.g


def hala_luk(b, env):
    """Powiatowa Hala Sportowa w Trzcinicy: biala powloka na lukach, niebieskie zaplecze z kontenerow od zachodu."""
    s = J(b, env); bi = s.mat('powloka', 'eef0f1', .55, 0, 0, .02, 2); ln = s.mat('powlokaz', 'd3d8dc', .6); ni = s.c('2f6fb5', .05); sr = s.stal; A, L = 15., 24.6; N = 18
    prof = [(-A, 0)]+[(-A*math.cos(math.pi*i/N)**1 if i else -A, 3.6+6.0*math.sin(math.pi*i/N)**.86) for i in range(N+1)]+[(A, 0)]
    def luk(y0, y1, k, m):
        v = [s.W(x*k, y, z*k) for y in (y0, y1) for x, z in prof]; n = len(prof); s.g.mesh(v, [(i, i+1, n+i+1, n+i) for i in range(n-1)]+[tuple(range(n)), tuple(range(n, 2*n))], m)
    luk(-L, L, 1, bi)
    for i in range(11): y = -L+i*2*L/10; luk(y-.09, y+.09, 1.006, ln)
    e = L+.06; s.mur(*s.S(-2, 2, e), .5, .1, 2.6, 2.7, s.szyba, '', .1, ln); s.box(-1.9, e, 1.9, e+1.6, 2.9, 3.05, sr)
    for x in (-10, 10): s.mur(*s.S(x-1, x+1, e), .5, .1, 1.1, 2.2, sr, '', .08, ln)
    for y in (-15.0, 14.0): s.mur(*s.E(A, y-1, y+1), .5, .1, 1.2, 2.2, sr, '', .1, ln)
    s.box(-A-.05, -L-.05, A+.05, L+.05, 0, .35, s.kamien)
    for y0 in (-16, -5): s.box(-A-8.5, y0, -A+.2, y0+7.4, 0, 3.0, ni); s.box(-A-8.6, y0-.1, -A+.2, y0+7.5, 3.0, 3.15, s.c('9db4cc'))
    s.box(-A-7, -8.6, -A+.2, -5, 0, 2.9, s.szyba); s.box(-A-2.4, 19, -A-.2, 22.6, 0, 2.2, sr); s.g.cyl(s.W(-A-1.2, 21, 2.2), .35, 1.6, sr); return s.g


def wpis5(i, b, siatki):
    """Wpis renderu; siatki: wynik polacie.py."""
    if i == '6186731700': return {**b, 'miejsce': 'hala_luk', 'cfg': None, 'h': 11, 'parts': [[0, 0, 29, 29, 'flat', [1], 0]]}
    S = siatki[i]; r = max(math.hypot(*p) for p in S['s'])*.72+1.5; h = max(v[2] for v in S['v'])+1
    return {**b, 'miejsce': 'plebania' if i == '405641485' else 'obrys', 'cfg': STYL.get(i), 'siatka': S, 'parts0': b.get('parts0', b['parts']), 'parts': [[0, 0, r, r, 'flat', [1], 0]], 'dorm': 0, 'h': round(h, 2)}
