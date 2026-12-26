"""Modele zlecen specjalnych: scena imprezy i punkt Wi-Fi. Korzysta z narzedzi i skladania atlasu z praca.py.
Uzycie: zlecenia.py <katalog roboczy> <data/art> [probki]. Wynik: zlecenia.png i zlecenia.json."""
import os, sys
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'praca.py')).read()
exec(src.split('JOBS = ')[0])


class T(G):
    """Model obrocony o 45 stopni: front patrzy prosto w kamere."""
    dz = 0
    def _r(s, p): c = math.sqrt(.5); return (p[0]*c-p[1]*c, p[0]*c+p[1]*c, p[2]+s.dz)
    def mesh(s, vs, *a, **k): return G.mesh(s, [s._r(v) for v in vs], *a, **k)
    def ico(s, p, *a, **k): return G.ico(s, s._r(p), *a, **k)


def muzyk(g, x, y, kol, wl, git, u):
    """Postac przodem do widowni (strona -y); u: wychylenie."""
    t = mat('k'+kol, kol, .7); sk = mat('skora', 'e8b48a', .7); sp = mat('spodnie', '2f3a4a', .85)
    for q in (-.15, .15): beam(g, (x+q, y, 0), (x+q*.8, y, .88), .22, .2, sp)
    beam(g, (x, y, .82), (x+u, y-.05, 1.52), .5, .32, t); g.ico((x+u, y-.05, 1.76), .2, sk, 2); g.ico((x+u, y+.02, 1.83), .21, mat('w'+wl, wl, .9), 2)
    if git: beam(g, (x-.35, y-.26, .95), (x+.95, y-.26, 1.42), .1, .12, WOOD()); g.cyl((x-.15, y-.2, 1.02), .34, .14, mat('gitara', 'd98324', .3), 'y', 18); a = [(x-.1, y-.3, 1.05), (x+.6, y-.3, 1.3)]
    else: beam(g, (x+u, y-.55, 0), (x+u, y-.55, 1.5), .06, .06, BLK()); g.ico((x+u, y-.52, 1.55), .09, GRY(), 2); a = [(x+u-.1, y-.5, 1.4), (x+u+.1, y-.5, 1.4)]
    for q, b in zip((-.28, .28), a): beam(g, (x+u+q, y-.02, 1.42), b, .13, .13, t)


def scena(k):
    """Podest z dachem na kratownicach, kolorowe tlo, glosniki, reflektory i dwoje muzykow. k: ktore swiatla swieca."""
    g = T('s'); al = mat('alu', 'c3cad1', .35, .6); cz = BLK(); po = mat('podest', '3a4048', .8); da = mat('plandeka', '2f8fb8', .6); bi = mat('bialy', 'f3f4f2', .6)
    g.box(0, 0, 0, 10.4, 7.4, 1.15, po); g.box(0, 0, 1.15, 10.6, 7.6, .12, mat('deska', '8d6a48', .8, 0, 0, .15, 5)); g.box(0, -3.78, .1, 10.4, .06, .95, mat('fartuch', '20262d', .9))
    for x in (-5, 5):
        for y in (-3.4, 3.4):
            for d in (-.18, .18):
                for e in (-.18, .18): g.box(x+d, y+e, 0, .08, .08, 6.6, al)
            for i in range(9): g.box(x, y, .5+i*.7, .44, .44, .06, al)
    for y in (-3.4, 3.4): beam(g, (-5, y, 6.5), (5, y, 6.5), .3, .3, al)
    for x in (-5, 5): beam(g, (x, -3.4, 6.5), (x, 3.4, 6.5), .3, .3, al)
    v = [(-5.7, .6, 7.6), (5.7, .6, 7.6), (5.7, 2.4, 8.3), (-5.7, 2.4, 8.3), (5.7, 4.1, 6.7), (-5.7, 4.1, 6.7)]; g.mesh(v+[(a, b, c-.12) for a, b, c in v], [(0, 1, 2, 3), (3, 2, 4, 5), (6, 7, 8, 9), (9, 8, 10, 11), (0, 1, 7, 6), (1, 2, 8, 7), (2, 4, 10, 8), (4, 5, 11, 10), (5, 3, 9, 11), (3, 0, 6, 9)], da)
    for x in (-5, 5): beam(g, (x, .7, 6.5), (x, .7, 7.6), .16, .16, al)
    pas = ['e8475f', 'f7b32b', '3aa7c9', '7a4fc0', '7cc05a']
    for i in range(10): g.box(-4.5+i, 2.6, 1.3, 1.0, .12, 5.4, mat('tlo'+pas[i % 5], pas[i % 5], .6, 0, .25))
    for x in (-3.9, 3.9):
        for j in range(3): g.box(x, -2.9, 1.27+j*1.0, 1.1, .9, .96, cz, .05); g.cyl((x, -3.37, 1.75+j*1.0), .34, .06, GRY(), 'y', 16)
    for i in range(6): x = -3.8+i*1.52; on = i % 2 == k; g.cyl((x, -3.5, 6.0), .2, .34, cz, 'y', 12); g.cyl((x, -3.56, 6.0), .17, .05, mat('sw%d%d' % (i, on), pas[i % 5] if on else '4a4f55', .3, 0, 2.5 if on else 0), 'y', 12)
    g.dz = 1.27; muzyk(g, -1.9, -1.9, 'd9483b', '2b2b2b', True, .1-.2*k); muzyk(g, .9, -2.3, 'f4c430', '8a4b2a', False, .12*k-.06); g.dz = 0; g.box(0, .9, 1.27, 2.6, 1.1, .1, cz)
    for x, r in ((-.8, .42), (.1, .55), (.9, .38)): g.cyl((x, .9, 1.4), r, .6, mat('beben', 'c0392b', .35), 'z', 18); g.cyl((x, .9, 2.0), r*.97, .04, bi, 'z', 18)
    g.box(6.4, -1.2, 0, 1.3, 2.2, 1.5, mat('agregat', 'e7a21f', .5), .06); beam(g, (5.8, 1.5, .1), (5.2, 2.2, .6), .1, .1, cz)
    for i in range(5): g.box(-3+i*1.5, -6.4, 0, 1.35, .08, 1.05, al)
    return g


def wifi(k):
    """Punkt Wi-Fi: smukly slup z antenami, lawka i dwa siedzace osoby z telefonami."""
    g = T('w'); al = mat('alu', 'c3cad1', .35, .6); gr = mat('grafit', '39434d', .6); bi = mat('bialy', 'f3f4f2', .5); cy = mat('cyjan', '39c6e6', .3, 0, 1.6); dr = mat('deska', '9a6b42', .8, 0, 0, .15, 5)
    g.cyl((0, 0, 0), 2.6, .08, mat('kostka', 'b9b4a8', .9, 0, 0, .12, 6), 'z', 32); g.cyl((0, 0, .08), .38, .35, gr, 'z', 20); g.cyl((0, 0, .4), .13, 6.0, al, 'z', 16, .09)
    g.box(0, 0, 4.9, 1.5, .1, .1, al)
    for x in (-.75, .75): g.box(x, 0, 4.55, .34, .22, .95, bi, .04); g.cyl((x, 0, 5.5), .035, .6, gr, 'z', 8)
    g.cyl((0, 0, 6.3), .34, .16, bi, 'z', 20); g.cyl((0, 0, 6.22), .36, .06, cy, 'z', 24); g.box(0, -.17, 1.5, .42, .06, .62, cy)
    for x, y in ((-1.5, -.9), (1.5, -.9)):
        g.box(x, y, .45, 1.5, .5, .08, dr); g.box(x, y+.26, .75, 1.5, .07, .4, dr); [g.box(x+d, y, .08, .08, .42, .4, gr) for d in (-.6, .6)]
    for x, c in ((-1.5, 'd9483b'), (1.6, '2f8fd0')):
        t = mat('k'+c, c, .7); sk = mat('skora', 'e8b48a', .7); g.box(x, -.85, .52, .44, .34, .72, t, .05); g.ico((x, -.85, 1.42), .2, sk, 2); g.ico((x, -.8, 1.48), .21, mat('wlosy', '4a3224', .9), 2); beam(g, (x, -.95, .6), (x, -1.45, .55), .36, .16, gr); beam(g, (x, -1.45, .55), (x, -1.45, .08), .34, .14, gr); g.box(x, -1.25, .95, .14, .03, .22, cy)
    return g


JOBS = [('scena%d' % k, (lambda k=k: scena(k)), 1, 18, 32) for k in (0, 1)]+[('hot0', (lambda: wifi(0)), 1, 22, 18)]
tail = 'def shot'+src.split('def shot')[1]; a = tail.index('groups = '); b = tail.index('\n', a); exec((tail[:a]+'groups = [JOBS[:2], JOBS[2:]]'+tail[b:]).replace('praca.', 'zlecenia.').replace("startswith('slup')", "startswith('sc')"))
