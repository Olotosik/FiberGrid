"""Centrala HUB: piec etapow rozwoju siedziby na dzialce 26 x 26 m, z rusztowaniem na czas budowy. Bez napisow i znakow firm."""
import math
from miejsca3 import J


def _auto(s, x, y, dl, kol, wz=0):
    """Bus serwisowy; wz=1: wzdluz osi y."""
    b = lambda x0, y0, x1, y1, z0, z1, m: s.box(x+x0, y+y0, x+x1, y+y1, z0, z1, m) if not wz else s.box(x+y0, y+x0, x+y1, y+x1, z0, z1, m)
    k = s.c(kol, .03); cz = s.c('22282e'); b(-dl/2, -.95, dl/2-1.1, .95, .35, 2.1, k); b(dl/2-1.1, -.95, dl/2, .95, .35, 1.25, k); b(dl/2-1.15, -.85, dl/2-.55, .85, 1.25, 1.95, s.szyba); b(-dl/2-.02, -.97, dl/2-1.4, .97, 1.0, 1.2, s.c('27b7d6'))
    for u in (-dl/2+.8, dl/2-.8):
        for v in (-.99, .75): b(u-.35, v, u+.35, v+.24, 0, .7, cz)


def _maszt(s, x, y, h, krat):
    st = s.mat('kratownica', 'b9c1c7', .5, .3); cz = s.c('c8372d'); bi = s.c('eef1f2')
    if krat:
        r = .75
        for i in range(int(h/1.5)):
            z = i*1.5; k0, k1 = r*(1-.6*z/h), r*(1-.6*min(h, z+1.5)/h); m = cz if (i//2) % 2 == 0 else bi
            for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)): s.box(x+u*k0-.09, y+v*k0-.09, x+u*k0+.09, y+v*k0+.09, z, z+1.55, m)
            s.box(x-k1-.05, y+k1-.05, x+k1+.05, y+k1+.05, z+1.4, z+1.5, m); s.box(x+k1-.05, y-k1-.05, x+k1+.05, y+k1+.05, z+1.4, z+1.5, m)
            for t in range(5): u = t/4; s.box(x-k0+2*k0*u-.05, y+k0-.04, x-k0+2*k0*u+.05, y+k0+.04, z+1.4*u, z+1.4*u+.32, m); s.box(x+k0-.04, y+k0-2*k0*u-.05, x+k0+.04, y+k0-2*k0*u+.05, z+1.4*u, z+1.4*u+.32, m)
    else: s.g.cyl(s.W(x, y, 0), .13, h, st)
    for z, k in ((h-1.8, 3), (h-4.4, 2)) if krat else ((h-1.5, 3),):
        for a in range(k): w = a*2*math.pi/k+.6; u, v = .75*math.cos(w), .75*math.sin(w); s.box(x+u-.17, y+v-.17, x+u+.17, y+v+.17, z, z+1.7, bi); s.box(x+min(0, u), y+min(0, v), x+max(.06, u), y+max(.06, v), z+.8, z+.86, st)
    s.g.cyl(s.W(x, y, h), .05, 1.4, st); s.box(x-.12, y-.12, x+.12, y+.12, h+1.3, h+1.55, s.mat('lampa', 'ff3b30', .4, 0, 2.5))


def _budynek(s, x0, y0, x1, y1, z1, sc, fl, styl='okna', pas='1f9fbd'):
    s.box(x0, y0, x1, y1, 0, z1, sc); s.box(x0-.06, y0-.06, x1+.06, y1+.06, 0, .45, s.kamien); ob = s.c('f3f5f5'); s.box(x0-.15, y0-.15, x1+.15, y1+.15, z1, z1+.45, ob); s.box(x0+.2, y0+.2, x1-.2, y1-.2, z1+.2, z1+.47, s.c('8c969d')); s.box(x0-.18, y0-.18, x1+.18, y1+.18, z1-.32, z1-.05, s.c(pas))
    dz = (z1-.3)/fl
    for w, L in (((s.S(x0, x1, y1)), x1-x0), (s.E(x1, y0, y1), y1-y0)):
        for k in range(fl):
            if styl == 'szklo': s.mur(*w, .5, k*dz+.75, L-1.0, dz-1.05, s.szyba, '', .08); [s.mur(*w, (i+.5)/int(L/1.6), k*dz+.75, .1, dz-1.05, ob, '', .14) for i in range(int(L/1.6))]
            elif styl == 'okna': s.row(w, k*dz+1.0, max(1, int(L/2.3)), 1.4, min(1.5, dz-1.4), '', ob)
            elif styl == 'pasy': s.mur(*w, .5, k*dz+dz*.55, L-1.2, .5, s.c('b8c3ca'), '', .06)


def _klima(s, x, y, z, d=1.6): s.box(x, y, x+d, y+1.1, z, z+1.15, s.c('dfe4e6')); s.g.cyl(s.W(x+d/2, y+.55, z+1.15), .42, .1, s.c('3c454c'))
def _talerz(s, x, y, z, r): s.g.cyl(s.W(x, y, z), .08, .9, s.stal); s.g.ico(s.W(x+.25, y+.25, z+1.2), r, s.c('eef1f2'), 2)


def _plac(s, kol, x0, y0, x1, y1): s.box(x0, y0, x1, y1, 0, .09, kol)


def _plot(s, H=12.6):
    sl = s.c('5c6870'); si = s.c('93a0a8')
    for a, b, c, d in ((-H, -H, H, -H), (-H, -H, -H, H), (H, -H, H, H), (-H, H, -4.2, H), (1.2, H, H, H)):
        n = max(1, int(math.hypot(c-a, d-b)/2.4))
        for i in range(n+1): x, y = a+(c-a)*i/n, b+(d-b)*i/n; s.box(x-.06, y-.06, x+.06, y+.06, 0, 1.5, sl)
        for z in (.35, .8, 1.3): s.box(min(a, c)-.03, min(b, d)-.03, max(a, c)+.03, max(b, d)+.03, z, z+.07, si)


def _rusztowanie(s, x0, y0, x1, y1, h):
    r = s.c('d9a326'); d = s.mat('deska', 'b98a55', .85, 0, 0, .15, 5); si = s.mat('siatka', '3aa06a', .8); o = .9
    for t in range(int((x1-x0)/2)+1):
        x = min(x1, x0+t*2)
        for y in (y1+.25, y1+.25+o): s.box(x-.06, y-.06, x+.06, y+.06, 0, h+1.0, r)
    for t in range(int((y1-y0)/2)+1):
        y = min(y1, y0+t*2)
        for x in (x1+.25, x1+.25+o): s.box(x-.06, y-.06, x+.06, y+.06, 0, h+1.0, r)
    for k in range(1, int(h/2)+1):
        z = k*2.0; s.box(x0, y1+.2, x1+1.2, y1+.25+o, z, z+.09, d); s.box(x1+.2, y0, x1+.25+o, y1+1.2, z, z+.09, d); s.box(x0, y1+.2+o, x1+1.2, y1+.26+o, z+.9, z+.98, r); s.box(x1+.2+o, y0, x1+.26+o, y1+1.2, z+.9, z+.98, r)
    s.box(x0, y1+.28+o, x0+(x1-x0)*.45, y1+.32+o, 2, h+.6, si); s.box(x1+.28+o, y0, x1+.32+o, y0+(y1-y0)*.4, .3, h+.6, si)
    for i in range(3): s.box(8.0+i*.1, 8.6-i*1.3, 10.4, 9.6-i*1.3, 0, .9, s.c(('b5563f', 'cfc9bb', 'b98a55')[i]))


def centrala(b, env):
    s = J(b, env); L, ru = b['cfg']; zw = s.mat('zwir', 'c9c0a8', .95, 0, 0, .14, 3); asf = s.mat('asfalt', '757c83', .92, 0, 0, .06, 2); bi = s.c('e9eced', .03); gr = s.c('47535d', .03); _plot(s)
    if L == 1:
        _plac(s, zw, -6, -6, 7, 6); _plac(s, zw, -4, 6, 1, 13); s.box(-4, -3, 4, 0, .3, 3.2, bi); s.box(-4.05, -3.05, 4.05, .05, 2.75, 2.95, s.c('27b7d6')); s.box(-4.1, -3.1, 4.1, .1, 3.2, 3.32, gr); [s.box(x, -2.9, x+.5, -.1, 0, .3, s.kamien) for x in (-3.6, 0, 3.1)]
        w = s.S(-4, 4, 0); s.mur(*w, .22, .35, 1.0, 2.2, gr, '', .06, s.stal); s.mur(*w, .72, 1.5, 1.6, .7, s.c('b8c3ca'), '', .06); _klima(s, 4.2, -2.4, 0, 1.2); _maszt(s, -2.4, -4.6, 9, 0)
        if 0: pass
    elif L == 2:
        _plac(s, zw, -8, -7, 9, 7); _plac(s, zw, -4, 7, 1, 13); _budynek(s, -5.5, -6, 4.5, 1.5, 4.1, bi, 1); s.mur(*s.S(-5.5, 4.5, 1.5), .5, .05, 1.3, 2.4, gr, '', .16, s.stal); s.box(-1.6, 1.5, .6, 2.9, 2.75, 2.92, s.c('27b7d6')); _klima(s, -4, -5, 4.55); _klima(s, -1.5, -5, 4.55); _maszt(s, 2.6, -4.4, 13, 0); _talerz(s, 0.6, -1, 4.5, .55); _auto(s, 6.8, 3.4, 4.6, 'f1f3f4', 1)
        if ru: _rusztowanie(s, -5.5, -6, 4.5, 1.5, 4.1)
    elif L == 3:
        _plac(s, asf, -11.6, -1, 11.6, 9); _plac(s, asf, -4, 9, 1, 13); _budynek(s, -11, -10, -1, -1, 7.2, bi, 2, 'szklo'); s.mur(*s.S(-11, -1, -1), .5, .05, 1.9, 2.5, gr, '', .18, s.stal); s.box(-7.6, -1, -4.4, .5, 2.8, 2.98, s.c('27b7d6')); _budynek(s, .3, -9, 11, -1.5, 4.3, s.c('cfd6da', .03), 1, '')
        for t in (.2, .5, .8): s.mur(*s.S(.3, 11, -1.5), t, .05, 2.8, 3.1, s.c('8f9ca5'), '', .08, gr)
        _klima(s, -9.5, -8, 7.65); _klima(s, -7, -8, 7.65); _talerz(s, -3, -4, 7.6, .7); _maszt(s, -3, -11.2, 16, 1); _auto(s, 6.2, 3.2, 4.8, 'f1f3f4', 1); _auto(s, 9.2, 3.4, 4.8, 'f1f3f4', 1)
        if ru: _rusztowanie(s, -11, -10, -1, -1, 7.2)
    elif L == 4:
        _plac(s, asf, -11.8, 0, 11.8, 11.6); _plac(s, asf, -4, 11.6, 1, 13); _budynek(s, -11.5, -11.5, .5, -1.5, 10.6, bi, 3, 'szklo'); s.box(-8.2, -8.5, -3.6, -4.2, 11, 12.9, gr); s.mur(*s.S(-11.5, .5, -1.5), .5, .05, 2.4, 2.6, gr, '', .18, s.stal); s.box(-8.2, -1.5, -2.8, .6, 2.9, 3.1, s.c('27b7d6')); _budynek(s, 1.5, -10.5, 11.6, -2.5, 4.6, s.c('cfd6da', .03), 1, '')
        for t in (.18, .5, .82): s.mur(*s.S(1.5, 11.6, -2.5), t, .05, 2.8, 3.3, s.c('8f9ca5'), '', .08, gr)
        [_klima(s, 3+i*2.4, -9, 5.05) for i in range(3)]; _talerz(s, -2, -9, 11, .8); _talerz(s, -10, -4, 11, .6); _maszt(s, 10, -11.6, 21, 1); [s.box(x, 5.0, x+.12, 10.8, .09, .11, s.c('f2f2ee')) for x in (2.6, 5.4, 8.2, 11.0)]
        _auto(s, 4.1, 7.8, 4.8, 'f1f3f4', 1); _auto(s, 6.9, 7.8, 4.8, 'f1f3f4', 1); _auto(s, -8, 5.5, 4.6, '2f6f94'); s.box(-11.4, 8.4, -5.5, 11.2, 0, .5, s.mat('zywoplot', '4f8a3f', .95, 0, 0, .3, 5))
        if ru: _rusztowanie(s, -11.5, -11.5, .5, -1.5, 10.6)
    else:
        _plac(s, asf, -11.8, 1, 11.8, 11.6); _plac(s, asf, -4, 11.6, 1, 13); _budynek(s, -11.8, -11.8, -.6, -1.2, 14.2, bi, 4, 'szklo'); s.box(-8.6, -9, -3.4, -4.4, 14.6, 17, gr); s.box(-8.7, -9.1, -3.3, -4.3, 16.2, 16.45, s.mat('pasled', '2fd6f2', .4, 0, 1.6)); s.mur(*s.S(-11.8, -.6, -1.2), .5, .05, 3.0, 2.8, gr, '', .18, s.stal); s.box(-9, -1.2, -3.4, 1.2, 3.1, 3.32, s.c('27b7d6'))
        _budynek(s, .6, -11.8, 11.8, -.5, 6.6, s.c('5a6872', .03), 1, 'pasy'); [_klima(s, 1.6+i*2.5, -10.6+j*3.2, 7.05, 1.8) for i in range(4) for j in range(3)]; w = s.E(11.8, -11.8, -.5); [s.mur(*w, t, .6, 1.4, 2.6, s.c('39444d'), '', .1, s.stal) for t in (.15, .32, .49, .66, .83)]; s.mur(*s.S(.6, 11.8, -.5), .3, .05, 3.0, 3.4, s.c('8f9ca5'), '', .1, gr); s.mur(*s.S(.6, 11.8, -.5), .72, .05, 3.0, 3.4, s.c('8f9ca5'), '', .1, gr)
        _talerz(s, -1.8, -10, 14.6, 1.0); _talerz(s, -10.6, -10.4, 14.6, .8); _talerz(s, -10.6, -3, 14.6, .6); _maszt(s, 0, -12.2, 27, 1); [s.box(x, 5.4, x+.12, 11.0, .09, .11, s.c('f2f2ee')) for x in (2.0, 4.8, 7.6, 10.4)]
        _auto(s, 3.5, 8.2, 4.8, 'f1f3f4', 1); _auto(s, 6.3, 8.2, 4.8, 'f1f3f4', 1); _auto(s, 9.1, 8.2, 4.8, 'f1f3f4', 1); _auto(s, -8, 4.6, 4.6, '2f6f94'); s.box(-11.4, 8.6, -5.5, 11.2, 0, .5, s.mat('zywoplot', '4f8a3f', .95, 0, 0, .3, 5))
        for i in range(3): s.box(-10.8+i*1.9, 6.2, -9.2+i*1.9, 7.8, .4, 1.0, s.mat('generator', 'd8a32c', .5))
        if ru: _rusztowanie(s, -11.8, -11.8, -.6, -1.2, 14.2)
    return s.g


def wpis6(L, ru):
    return {'o': [0, 0], 'a': 0, 'kind': 4, 'floors': 1, 'h': (12, 16, 19, 24, 30)[L-1], 'parts': [[0, 0, 13, 13, 'flat', [1], 0]], 'extra': [], 'dorm': 0, 'miejsce': 'centrala', 'cfg': [L, ru], 'seed': L}
