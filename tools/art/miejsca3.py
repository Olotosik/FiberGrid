"""Wazne miejsca Jasla: koscioly, urzedy, dworzec, palac, szkoly. Obrysy z mapy, wysokosci z pomiarow laserowych,
wyglad na podstawie zdjec na wolnej licencji (Wikimedia Commons). Bez napisow i znakow firmowych."""
import math
from miejsca import _belka
from miejsca2 import Sak


class J(Sak):
    def dk(s, c, rz=True):
        """Dach w stalym kolorze; rz: rzedy dachowek."""
        m = s.mat('dk'+c, c, .7, 0, 0, .1, 1.6)
        if rz and not m.get('rz'):
            m['rz'] = 1; nt = m.node_tree; b = nt.nodes['Principled BSDF']; src = b.inputs['Base Color'].links[0].from_socket; N = lambda t: nt.nodes.new('ShaderNode'+t); L = nt.links.new
            co, se, mu, fr, rp, mx = N('TexCoord'), N('SeparateXYZ'), N('Math'), N('Math'), N('ValToRGB'), N('Mix'); L(co.outputs['Object'], se.inputs[0]); mu.operation = 'MULTIPLY'; mu.inputs[1].default_value = 1/.3; L(se.outputs['Z'], mu.inputs[0]); fr.operation = 'FRACT'; L(mu.outputs[0], fr.inputs[0])
            rp.color_ramp.elements[0].position = 0; rp.color_ramp.elements[0].color = (.62, .62, .62, 1); rp.color_ramp.elements[1].position = .3; L(fr.outputs[0], rp.inputs[0]); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs['Factor'].default_value = 1; L(src, mx.inputs[6]); L(rp.outputs[0], mx.inputs[7]); L(mx.outputs[2], b.inputs['Base Color'])
        return m

    def c(s, c, n=.05): return s.mat('j'+c, c, .85, 0, 0, n, 3)
    def bl(s, c): return s.mat('bl'+c, c, .45, .35, 0, .05, 2)
    def ce(s, c): return s.mat('ce'+c, c, .85, 0, 0, .15, 8, .25)

    def row(s, w, z, n, sz, h, luk='', ram=None, t0=0, t1=1, m=None, d=.07):
        for i in range(n): s.mur(*w, t0+(t1-t0)*(i+.5)/n, z, sz, h, m or s.szyba, luk, d, ram)

    def pl(s, side, c, prof, gr, m):
        """Plyta pionowa (szczyt) w plaszczyznie x=c albo y=c, o profilu [(wzdluz, z)]."""
        f = (lambda u, z, e: s.W(c-e, u, z)) if side == 'x' else (lambda u, z, e: s.W(u, c-e, z)); k = len(prof); v = [f(u, z, e) for e in (0, gr) for u, z in prof]
        s.g.mesh(v, [tuple(range(k)), tuple(range(k, 2*k))]+[(i, (i+1) % k, k+(i+1) % k, k+i) for i in range(k)], m)

    def schod(s, c, r, z0, z1, n, base=0):
        """Profil szczytu schodkowego."""
        L = [(c-r, base)]
        for i in range(n): L += [(c-r+r*i/n*.86, z0+(z1-z0)*i/(n-1)), (c-r+r*(i+1)/n*.86, z0+(z1-z0)*i/(n-1))]
        return L+[(2*c-u, z) for u, z in L[::-1]]

    def krenel(s, pts, z, m, h=.8, w=.45):
        for p, q in zip(pts, pts[1:]+pts[:1]):
            n = max(2, int(math.dist(p, q)/(2*w)))
            for i in range(n):
                t = (i+.5)/n; x, y = p[0]+(q[0]-p[0])*t, p[1]+(q[1]-p[1])*t; s.box(x-w/2, y-w/2, x+w/2, y+w/2, z, z+h, m)

    def fasada(s, w, fl, z0, dz, m=None, ram=None, gap=2.9, sz=1.4, h=1.7, t0=0, t1=1, luk=''):
        n = max(1, int(math.dist(*w)*(t1-t0)/gap))
        for k in range(fl): s.row(w, z0+k*dz, n, sz, h, luk, ram or s.rama, t0, t1, m)

    def okap(s, x0, y0, x1, y1, z, m, o=.3, h=.35): s.box(x0-o, y0-o, x1+o, y1+o, z, z+h, m)

    def plaski(s, x0, y0, x1, y1, h, w, att=.5):
        s.box(x0, y0, x1, y1, 0, h, w); s.box(x0+.35, y0+.35, x1-.35, y1-.35, h-.02, h+.06, s.papa)
        for a in ((x0, y0, x1, y0+.35), (x0, y1-.35, x1, y1), (x0, y0+.35, x0+.35, y1-.35), (x1-.35, y0+.35, x1, y1-.35)): s.box(*a, h, h+att, w)

    def lukarna(s, side, c, u, z, w, h, gl, sc, da):
        """Lukarna ze szczytem na polaci; c: plaszczyzna okna, gl: glebokosc."""
        g = lambda e, v, zz: (c-e, u+v, zz) if side == 'x' else (u+v, c-e, zz); r = w/2
        s.pl(side, c, [(u-r, z), (u+r, z), (u+r, z+h), (u, z+h+r*.9), (u-r, z+h)], gl, sc)
        for k in (-1, 1): s.tri([g(-.2, 0, z+h+r*.9+.15), g(-.2, k*(r+.25), z+h-.1), g(gl, k*(r+.25), z+h-.1), g(gl, 0, z+h+r*.9+.15)], da, .12)
        s.mur(*(s.E(c, u-1, u+1) if side == 'x' else s.S(u-1, u+1, c)), .5, z+.25, w*.55, h-.3, s.szyba, '', .06, s.rama)


def kolegiata(b, env):
    """Gotycka kolegiata Wniebowziecia NMP: nawa, nizsze prezbiterium, biala przybudowka od poludnia."""
    s = J(b, env); k = s.mat('kam', 'b9aa88', .95, 0, 0, .22, 9, .5); ja = s.c('d8cba6'); da = s.dk('cc6138'); bi = s.c('efede6'); sz = s.bl('8b949b'); de = s.mat('deskik', '6d675f', .9, 0, 0, .2, 9, .4)
    s.bryla(-15.6, -8.0, 3.6, 7.8, 'gx', [25.6, 13.2, 13.2, 0], k, da, .5); s.pl('x', -15.5, [(-8.3, 13), (-.1, 26.6), (8.1, 13)], .5, de)
    ap = [(3.5, -6.0), (14.6, -6.0), (19.6, -3.2), (19.6, 1.7), (15.8, 4.6), (3.5, 4.8)]; s.poly(ap, 0, 12.2, k); r = 22.6; ex = [(3.5, -6.6), (14.8, -6.6), (20.3, -3.5), (20.3, 2.0), (16.0, 5.3), (3.5, 5.4)]
    T = (15.0, -.5, r); s.tri([(3.4, -.5, r), T, (16.0, 5.3, 11.9), (3.4, 5.4, 11.9)], da); s.tri([(3.4, -.5, r), T, (14.8, -6.6, 11.9), (3.4, -6.6, 11.9)], da); s.luk_dach(ex[1:5], 11.9, T, da); s.pl('x', 3.9, [(-8.3, 13), (-.1, 26.0), (8.1, 13)], .3, k)
    for x, h in ((-4.6, 10), (-.8, 10), (3.4, 10.5)): s.poly([(x-.55, 7.7), (x+.55, 7.7), (x+.55, 9.2), (x-.55, 9.2)], 0, lambda u, v, h=h: h-(v-7.7)*1.4, ja)
    for x in (10.6,): s.poly([(x-.5, 4.6), (x+.5, 4.6), (x+.5, 5.9), (x-.5, 5.9)], 0, lambda u, v: 10.2-(v-4.6)*1.3, ja)
    for (x, y, dx, dy) in ((16.2, 4.5, .55, .85), (19.7, 1.7, .9, .45), (19.7, -3.2, .9, -.45)):
        q = (-dy*.5, dx*.5); s.poly([(x+q[0], y+q[1]), (x-q[0], y-q[1]), (x-q[0]+dx*1.6, y-q[1]+dy*1.6), (x+q[0]+dx*1.6, y+q[1]+dy*1.6)], 0, lambda u, v, x=x, y=y: 10-math.dist((u, v), (x, y))*1.1, ja)
    s.bryla(-15.9, 7.6, -5.2, 13.3, 'sy', [7.9, 5.7], bi, sz, .3); s.box(-16.0, 7.6, -5.1, 13.4, 0, .8, k)
    for x in (-15.6, -5.6): s.poly([(x-.5, 13.2), (x+.5, 13.2), (x+.5, 14.3), (x-.5, 14.3)], 0, 3.4, ja)
    s.row(s.S(-15, -6, 13.3), 2.2, 3, 1.0, 1.9, '', ja); s.mur(*s.E(-5.2, 9, 12), .5, 2.2, 1.0, 1.9, s.szyba, '', ram=ja)
    for x in (-13, -9.3): s.mur(*s.S(x-1, x+1, 7.8), .5, 9.0, 1.3, 2.6, s.szyba, 'o', ram=bi)
    for x in (-2.7, 1.3): s.mur(*s.S(x-1, x+1, 7.8), .5, 4.2, 1.5, 6.6, s.szyba, 's', ram=bi)
    for x in (7.2, 13.4): s.mur(*s.S(x-1, x+1, 4.75), .5, 3.4, 1.4, 6.4, s.szyba, 's', ram=ja)
    s.mur((19.6, -3.2), (19.6, 1.7), .5, 3.4, 1.4, 6.4, s.szyba, 's', ram=ja); s.mur((19.6, 1.7), (15.8, 4.6), .5, 3.4, 1.3, 6.4, s.szyba, 's', ram=ja)
    s.krzyz(-15.4, -.1, 26.4, 1.8); s.krzyz(14.9, -.5, 22.4, 1.4); return s.g


def franciszkanie(b, env):
    """Kosciol sw. Antoniego: kamien i ceglane filary wyrastajace ponad okap, z przodu smukla wieza."""
    s = J(b, env); k = s.mat('kams', 'a8a08e', .95, 0, 0, .2, 9, .5); ce = s.ce('9d4c33'); da = s.bl('7f9a8f'); w = [-9.4, 10.6]; y0, y1 = -19, 17.6; r = 28.6
    s.box(w[0], y0, w[1], y1, 0, 19.4, k); s.tri([(.6, y0, r), (.6, y1, r), (w[1]+.2, y1, 19.6), (w[1]+.2, y0, 19.6)], da); s.tri([(.6, y0, r), (.6, y1, r), (w[0]-.2, y1, 19.6), (w[0]-.2, y0, 19.6)], da)
    ap = [(w[0], 17.5), (-5.2, 22.8), (-1.6, 25.2), (2.8, 25.2), (6.2, 22.8), (w[1], 17.5)]; s.poly(ap, 0, 19.4, k); s.luk_dach([(x*1.04, y+.25) for x, y in ap], 19.5, (.6, 17.5, r), da)
    n = 8
    for i in range(n):
        y = y0+2.2+i*(y1-y0-4.0)/(n-1)
        for x, d in ((w[1], 1), (w[0], -1)):
            for e in (-.62, .62): s.poly([(x-d*2.4, y+e-.42), (x+d*.9, y+e-.42), (x+d*.9, y+e+.42), (x-d*2.4, y+e+.42)], 0, lambda u, v, x=x, d=d: 24.6 if (u-x)*d > 0 else 23.4, ce)
        if i < n-1: s.mur(*s.E(w[1], y+1.3, y+3.6), .5, 3.5, 1.25, 14.5, s.szyba, '', .08, ce)
    for p, q in zip(ap, ap[1:]):
        s.mur(q, p, .5, 3.5, 1.3, 14.0, s.szyba, '', .1, ce)
    for x, y in ap[1:5]: s.box(x-.6, y-.6, x+.6, y+.6, 0, 20.6, ce)
    s.pl('y', y0, s.schod(.6, 10.4, 20, 31, 5), 1.0, ce); s.krzyz(.6, y0-.5, 31, 2.2)
    X, Y = -8.6, -22.4; s.poly(s.kolo(X, Y, 3.2, 16), 0, 17.5, k); s.poly(s.kolo(X, Y, 3.5, 16), 17.5, 18.2, s.kamien)
    for a in s.kolo(X, Y, 2.6, 8): s.box(a[0]-.32, a[1]-.32, a[0]+.32, a[1]+.32, 18.2, 27.2, k)
    s.poly(s.kolo(X, Y, 1.5, 8), 18.2, 27, s.mat('cien', '3a3d42', .9)); s.poly(s.kolo(X, Y, 3.1, 8), 22.4, 22.9, s.kamien); s.poly(s.kolo(X, Y, 3.2, 8), 27.2, 27.9, s.kamien); s.stozek(s.kolo(X, Y, 1.7, 8), 27.8, (X, Y, 43), s.bl('5b6a68')); s.krzyz(X, Y, 42.4, 2.2); return s.g


def wizytki(b, env):
    """Kosciol siostr Wizytek: biala bazylika ze schodkowymi szczytami i czerwona sygnaturka."""
    s = J(b, env); w = s.c('efebe0'); da = s.dk('b0342c'); da2 = s.bl('a83a30'); ce = s.ce('8d3a2c')
    s.bryla(-7.4, -12.2, 1.4, 7.0, 'gy', [19.7, 14.4, 14.4, 0], w, da, .2)
    for x0, x1 in ((-10.0, -7.2), (1.2, 4.0)): s.bryla(x0, -12.2, x1, -.6, 'sx', [9.4, 10.6][::(1 if x0 < 0 else -1)], w, da2, .15)
    s.bryla(-9.4, 7.0, 3.3, 13.6, 'gx', [12.6, 11.9, 11.9, 0], w, da2, .15); s.bryla(-6.4, 7.0, .4, 13.5, 'gy', [15.6, 11.9, 11.9, 0], w, da, .2)
    s.bryla(1.2, -2.8, 13.2, 7.0, 'gx', [14.2, 11.0, 11.0, 0], w, da, .3)
    s.pl('y', -12.0, s.schod(-3, 5.2, 14.6, 23.4, 5), .7, w); s.pl('y', 7.4, s.schod(-3, 5.0, 14.4, 21.4, 4), .6, w); s.pl('y', 13.9, s.schod(-3, 4.0, 12.4, 17.0, 3), .5, w); s.krzyz(-3, -12.3, 23.3, 1.8)
    s.box(-6, -15.3, 0, -12.1, 0, 5.2, w)
    X, Y = -3, 1.4; s.poly(s.kolo(X, Y, 1.35, 8), 18, 23.5, ce); s.poly(s.kolo(X, Y, 1.6, 8), 23.5, 23.9, da2); s.poly(s.kolo(X, Y, 1.0, 8), 23.9, 25.6, ce); s.stozek(s.kolo(X, Y, 1.35, 8), 25.5, (X, Y, 29), da2); s.krzyz(X, Y, 28.8, 1.6)
    for y in (-10.6, -7.8, -5.0): s.mur(*s.E(1.4, y-1, y+1), .5, 11.6, 1.6, 1.6, s.szyba, 'k', ram=s.rama); s.mur(*s.E(4.0, y-1, y+1), .5, 2.4, 1.1, 5.2, s.szyba, '', ram=s.rama)
    for y in (-12, -9.2, -6.4, -3.6): s.box(3.9, y-.25, 4.35, y+.25, 0, 8.8, w)
    s.row(s.S(-9.2, 3.2, 13.6), 3.0, 3, 1.2, 5.5, 'o', s.rama); s.row(s.E(3.3, 7.4, 13.2), 3.0, 2, 1.1, 5.2, '', s.rama); s.fasada(s.S(3.8, 13, 7.0), 3, 1.4, 3.3)
    s.box(-10.1, -12.3, 4.1, 13.7, 0, .7, s.kamien); return s.g


def klasztor_wizytek(b, env):
    """Klasztor w ksztalcie podkowy: trzy pietra, czerwony dach."""
    s = J(b, env); w = s.c('ece7db'); da = s.dk('b5483a')
    s.bryla(-15.4, -19.2, 13.4, -9, 'gx', [14.8, 11.0, 11.0, 0], w, da, .1); s.bryla(-19, -19.2, -11.6, 15.6, 'gy', [14.7, 11.2, 11.2, 0], w, da, .5); s.bryla(8, -19.2, 19.0, 15.6, 'gy', [14.9, 11.0, 11.0, 0], w, da, .5)
    s.bryla(-19.8, 11, -7.4, 21.4, 'hip', [14.7, 11.0, 5.2], w, da, .5); s.bryla(3.9, 11, 19.2, 21.2, 'hip', [14.8, 11.0, 5.1], w, da, .5)
    for q in (s.E(-11.6, -9, 11), s.E(-7.4, 11.2, 21.2), s.E(19.05, -18.8, 10.6), s.E(19.25, 11.2, 21), s.S(-11.4, 7.8, -9), s.S(-19.6, -7.6, 21.4), s.S(4.1, 19, 21.2)): s.fasada(q, 3, 1.5, 3.3, gap=3.1)
    for x, y in ((-15.3, -12), (-15.3, 0), (13.4, -8), (13.4, 6), (0, -14)): s.komin(x, y, 12, 16.2, s.ce('9d4c33'), .5)
    for y in (-3, 3, 9): s.lukarna('x', 17.0, y, 11.9, 1.8, 1.3, 3, w, da)
    return s.g


def stanislaw(b, env):
    """Kosciol sw. Stanislawa: czerwona cegla, kremowe detale, front od wschodu."""
    s = J(b, env); ce = s.ce('b04e31'); kr = s.c('ecd9a8'); bi = s.c('f4f1ea'); da = s.bl('a9b2b9'); F = 13.4
    s.bryla(-8.6, -7.2, F-.2, 7.2, 'gx', [19.3, 12.9, 12.9, 0], ce, da, .3)
    ap = [(-8.5, -4.8), (-12.6, -4.8), (-15.2, -1.8), (-15.2, 1.9), (-12.4, 5.0), (-8.5, 5.0)]; s.poly(ap, 0, 9.4, ce); T = (-10.2, .1, 13.8); s.tri([(-8.5, .1, 13.8), T, (-12.4, 5.3, 9.4), (-8.5, 5.3, 9.4)], da); s.tri([(-8.5, .1, 13.8), T, (-12.6, -5.1, 9.4), (-8.5, -5.1, 9.4)], da); s.luk_dach(ap[1:5], 9.4, T, da)
    s.pl('x', F, [(-7.7, 0), (7.7, 0), (7.7, 14.2), (6.2, 14.2), (0, 20.6), (-6.2, 14.2), (-7.7, 14.2)], .7, ce)
    for k in (-1, 1): s.pl('x', F+.14, [(k*6.4, 14.0), (k*6.4, 14.6), (0, 21.2), (0, 20.5)], 1.0, bi); s.box(F-.6, k*7.0-.75, F+.45, k*7.0+.75, 0, 15.2, kr); s.box(F-.75, k*7.0-.95, F+.6, k*7.0+.95, 15.2, 15.6, bi); s.stozek([(F-.7, k*7-.8), (F+.5, k*7-.8), (F+.5, k*7+.8), (F-.7, k*7+.8)], 15.6, (F-.1, k*7, 17.6), bi); s.box(F-.1, k*3.1-.4, F+.25, k*3.1+.4, 0, 13.2, kr)
    s.box(F-.1, -7, F+.2, 7, 12.6, 13.1, bi); s.mur(*s.E(F, -1.5, 1.5), .5, 14.0, 2.4, 2.4, s.szyba, 'k', .12, bi)
    for y in (-5.0, 5.0): s.mur(*s.E(F, y-1, y+1), .5, 5.4, 1.5, 4.0, s.szyba, 'o', .12, bi)
    for y in (-1.2, 1.2): s.mur(*s.E(F, y-1, y+1), .5, 7.6, 1.3, 3.4, s.szyba, 'o', .12, bi)
    s.bryla(F, -2.3, F+2.0, 2.3, 'gx', [6.9, 4.7, 4.7, 0], kr, bi, .25); s.mur(*s.E(F+2.0, -1.5, 1.5), .5, .4, 2.2, 4.2, s.drzwi, 'o', .12, bi); s.box(F, -2.8, F+3.2, 2.8, 0, .4, s.kamien); s.krzyz(F-.2, 0, 21, 2.0)
    for i in range(7):
        x = -8.0+i*3.4; s.poly([(x-.45, 7.1), (x+.45, 7.1), (x+.45, 8.2), (x-.45, 8.2)], 0, lambda u, v: 11.4-(v-7.1)*1.6, kr)
        if i < 6: s.mur(*s.S(x+.7, x+2.7, 7.2), .5, 4.2, 1.3, 5.2, s.szyba, 'o', .1, kr)
    s.box(-8.7, 7.0, F-.3, 7.45, 12.0, 12.8, kr); s.row(((-12.4, 5.0), (-8.5, 5.0))[::-1], 3.5, 1, 1.1, 4, 'o', kr); s.sygn(3.2, 0, 19.0, .8, 3.0, 3.2, s.bl('59656c'), s.bl('59656c')); return s.g


def czestochowska(b, env):
    """Kosciol MB Czestochowskiej: namiotowy dach wznoszacy sie ku frontowi."""
    s = J(b, env); w = s.c('f0ebdf'); da = s.dk('b3453b'); R0, R1 = (-15.4, -1.4, 10.6), (12.2, 0, 15.8); S = [(-9, 8.6, 6.9), (6.6, 8.8, 7.6)]; N = [(-12.0, -8.8, 6.6), (6.2, -9.2, 7.4)]
    P = [R0, S[0], S[1], R1, N[1], N[0]]; z = {(round(p[0], 2), round(p[1], 2)): p[2] for p in P}; s.poly([(p[0], p[1]) for p in P], 0, 6.4, w); [s.tri([(x0, y0, 6.3), (x1, y1, 6.3), (x1, y1, z1-.25), (x0, y0, z0-.25)], w, 0.01) for x0, y0, z0, x1, y1, z1 in ()]; [s.g.mesh([s.W(a[0]-k*.4, a[1], 6.3) for k in (0, 1)]+[s.W(c[0]-k*.4, c[1], 6.3) for k in (0, 1)]+[s.W(a[0]-k*.4, a[1], a[2]-.2) for k in (0, 1)]+[s.W(c[0]-k*.4, c[1], c[2]-.2) for k in (0, 1)], [(0, 2, 6, 4), (1, 3, 7, 5), (4, 5, 7, 6), (0, 1, 5, 4), (2, 3, 7, 6), (0, 1, 3, 2)], w) for a, c in ((R1, S[1]), (R1, N[1]), (R0, S[0]), (R0, N[0]))]
    [s.tri(t, da, .3) for t in ([R0, R1, (7.4, 9.6, 7.5)], [R0, (7.4, 9.6, 7.5), (-9.6, 9.4, 6.8)], [R0, R1, (7.0, -10, 7.3)], [R0, (7.0, -10, 7.3), (-12.7, -9.5, 6.5)])]
    s.bryla(-7.6, 8.3, 12, 13.2, 'sy', [6.6, 5.8], w, da, .3); s.bryla(-9.5, -12.4, 6.2, -8.6, 'sy', [4.2, 6.4], w, da, .3); s.poly([(6.0, 8.4), (12.0, 8.4), (12.8, 0), (12.8, -6), (8.6, -13.4), (6.0, -9)], 0, 4.4, w); s.poly([(6.0, 8.6), (12.4, 8.6), (13.3, 0), (13.3, -6), (8.8, -14), (6.0, -9)], 4.4, 4.8, da)
    A, B, Z = (12.2, 0), (6.6, 8.8), (6.2, -9.2)
    for a, c, za, zc in ((A, B, 15.8, 7.6), (Z, A, 7.4, 15.8)):
        for t in ((.12, .3, .5, .7) if a == A else (.3, .5, .7, .88)): s.mur(a, c, t, 5.4, 1.1, max(.8, za+(zc-za)*t-6.6), s.szyba, '', .08, s.rama)
    s.fasada(s.S(-7, 11.6, 13.2), 1, 1.6, 3, gap=2.6, sz=1.2, h=2.6); s.mur(*s.E(12.4, 1, 7), .5, .3, 3.0, 3.0, s.drzwi, '', .5, s.rama)
    s.box(4.3, -.7, 5.7, .7, 13.5, 17.4, w); s.stozek([(4, -1), (6, -1), (6, 1), (4, 1)], 17.4, (5, 0, 19.4), s.bl('59656c')); s.krzyz(5, 0, 19.2, 1.8); return s.g


def pasterz(b, env):
    """Kosciol Dobrego Pasterza: siodlowy dach z uniesionymi koncami, zebata sciana z bialymi pionami."""
    s = J(b, env); w = s.c('dcd6a4'); bi = s.c('f5f4ee'); da = s.dk('b9584b'); y = .8
    rid = [(-16.4, 23.0), (-10, 21.2), (-4, 20.4), (2, 20.9), (8, 22.3), (15.6, 25.0)]; e = lambda x: 11.8+max(0, abs(x+2)-8)*.12
    for (a, za), (c, zc) in zip(rid, rid[1:]): s.tri([(a, y, za), (c, y, zc), (c, 9.6, e(c)), (a, 9.6, e(a))], da); s.tri([(a, y, za), (c, y, zc), (c, -9.4, 12.2), (a, -9.4, 12.2)], da)
    s.poly([(-14.6, -8.6), (13.2, -8.8), (15.0, y), (13.2, 8.6), (-14.4, 8.6), (-16.2, y)], 0, 12.0, w); s.pl('x', 15.0, [(-8.8, 0), (8.8, 0), (9.2, 12.0), (y, 24.6), (-9.0, 12.2)], .5, w); s.pl('x', -15.6, [(-8.8, 0), (8.8, 0), (9.0, 12.0), (y, 22.6), (-8.8, 12.2)], .5, bi)
    for u in (-5.5, -2.8, -.4, 2.0, 4.4, 7.0): s.box(14.9, u-.3, 15.4, u+.3, 0, 23.6-abs(u-y)*1.45, bi)
    for i in range(7):
        x = -14.2+i*4.0; s.poly([(x, 8.5), (x+3.9, 8.5), (x+3.9, 9.9)], 0, 11.6, w); s.box(x+3.6, 8.4, x+4.05, 10.2, 0, 11.9, bi)
        s.mur((x+3.9, 9.9), (x, 8.5), .22, 2.0, 1.0, 8.0, s.szyba, '', .06); s.mur((x+3.9, 9.9), (x, 8.5), .7, 0, .35, 11.4, bi, '', .16)
    s.box(-17.6, y-1.2, -16.0, y+1.2, 0, 29.5, bi); s.box(-17.9, y-.5, -15.8, y+.5, 0, 31.0, w); s.krzyz(-16.8, y, 30.8, 3.4)
    s.komin(-6, -3.6, 16, 20.4, s.ce('9d4c33'), .5); s.komin(-1, -3.8, 16, 20.2, s.ce('9d4c33'), .5); s.box(-14.7, -8.9, 13.3, 8.8, 0, .7, s.kamien); return s.g


def faustyna(b, env):
    """Ceglany kosciol z falujacym schodkowym frontem od wschodu, zielonkawy dach."""
    s = J({**b, 'a': b['a']+math.pi/4}, env); ce = s.ce('b4553a'); da = s.bl('72858a'); cr = s.c('d9c9b0'); F = 18.3; c = -2.3
    s.bryla(-4.5, c-10.2, F-.6, c+10.2, 'gx', [20.8, 11.6, 11.6, 0], ce, da, .4)
    ap = [(-4.4, c-9), (-10, c-9), (-15, c-5), (-15.5, c+3), (-11, c+9), (-4.4, c+9)]; s.poly(ap, 0, 9.4, ce); s.luk_dach([(x*1.03, c+(y-c)*1.04) for x, y in ap], 9.4, (-5, c, 17.4), da)
    lo = [(-13.5, 6.0), (-13.0, 10.6), (-6.4, 13.4), (-1.6, 11.8), (-1.6, 6.0)]; s.poly(lo, 0, 5.0, ce); s.luk_dach([(x*1.03, y*1.04) for x, y in lo], 5.0, (-6.5, 5.2, 8.6), da)
    for x0, x1, h in ((1.0, 6.8, 10.8), (8.6, 14.2, 11.4)):
        q = [(x0, 7.6), (x0, 10.0), (x0+1.2, 11.2), (x1-1.2, 11.2), (x1, 10.0), (x1, 7.6)]; s.poly(q, 0, h, ce); s.luk_dach([(x, y+.15) for x, y in q], h, ((x0+x1)/2, 6.6, h+3.2), da); s.mur((x1-1.2, 11.2), (x0+1.2, 11.2), .5, 3.4, 1.7, 5.4, s.szyba, 's', .1, cr); s.mur((x1, 10.0), (x1-1.2, 11.2), .5, 3.4, .9, 5.0, s.szyba, 's', .1, cr)
    pr = [(10.0, 0), (10.0, 11.4), (8.8, 12.2), (7.4, 14.6), (6.6, 15.4), (6.6, 17.6), (5.2, 18.0), (4.0, 20.2), (3.2, 20.6), (3.2, 23.0), (1.6, 23.4)]; s.pl('x', F, [(c-u, z) for u, z in pr]+[(c+u, z) for u, z in pr[::-1]], 1.1, ce)
    for u in (6.6, 3.2): 
        for k in (-1, 1): s.box(F-1.2, c+k*u-.35, F+.35, c+k*u+.35, 0, 18.3 if u > 5 else 23.6, ce)
    s.krzyz(F-.5, c, 23.3, 2.8)
    for u, z, h in ((-4.9, 6.4, 5.2), (0, 9.4, 6.6), (4.9, 6.4, 5.2)): s.mur(*s.E(F, c+u-1, c+u+1), .5, z, 1.4, h, cr, 'o', .12, ce); s.box(F, c+u-.3, F+.35, c+u+.3, z+.5, z+2.9, bi_(s))
    for u in (-8.2, 8.2): s.mur(*s.E(F, c+u-1, c+u+1), .5, 8.2, 1.3, 1.3, s.szyba, 'k', .1, cr); s.mur(*s.E(F, c+u-1, c+u+1), .5, 3.4, 1.0, 2.2, s.szyba, 'o', .1, cr)
    s.box(F, c-4.6, F+4.2, c+4.6, 4.3, 4.6, s.stal); [s.box(F+3.7, c+u-.14, F+4.0, c+u+.14, .8, 4.3, s.stal) for u in (-4.2, 0, 4.2)]
    s.row(s.E(F, c-4, c+4), .8, 3, 1.7, 3.0, '', s.stal, m=s.drzwi); s.box(F, c-6, F+5.4, c+6, 0, .8, ce); s.box(F, c-6.6, F+6.2, c+6.6, 0, .4, s.kamien)
    s.poly(s.kolo(1.0, c, 1.2, 8), 19.5, 22.4, s.mat('czar', '2e3134', .6)); s.stozek(s.kolo(1.0, c, 1.7, 8), 22.4, (1.0, c, 24.4), s.mat('czar', '2e3134', .6)); s.krzyz(1.0, c, 24.2, 1.2); return s.g


def bi_(s): return s.c('f4f1ea')


def milosierdzie(b, env):
    """Kosciol Milosierdzia Bozego: ceglana sciana scieta ukosnie z biala krawedzia, schody i krzyz."""
    s = J(b, env); ce = s.ce('b0603f'); da = s.bl('b7bdc2'); bi = s.c('f1efe8'); nb = s.dk('5f6f86')
    A1, A2, V, P, Q, K = (-7.2, 10.8, 19.4), (15.0, 10.2, 8.6), (-7.6, -1.5, 12.6), (12.6, -3.2, 20.8), (12.8, -16.2, 9.8), (16.6, -.6, 13.0)
    M = (-6.4, -7.6, 9.6)
    s.tri([A1, A2, V], da); s.tri([A2, P, V], da); s.tri([A2, K, P], da); s.tri([V, P, Q, M], da)
    base = [A1, A2, K, P, Q, M, V]; z = {(p[0], p[1]): p[2]-.15 for p in base}; s.poly([(p[0], p[1]) for p in base], 0, lambda x, y: z[(x, y)], ce)
    f = lambda u, d=0: 19.4+(8.6-19.4)*(u+7.2)/22.2+d
    s.pl('y', 11.0, [(-7.6, 0), (15.2, 0), (15.2, f(15.2)), (-7.6, f(-7.6))], .6, ce); s.pl('y', 11.3, [(-7.9, f(-7.9, -1.0)), (15.9, f(15.9, -1.0)), (15.9, f(15.9, .5)), (-7.9, f(-7.9, .5))], 1.1, bi)
    for i, x in enumerate((-3.4, -1.7, 0, 1.7, 3.6, 5.2)): s.mur(*s.S(x-1, x+1, 11.0), .5, 6.8, 1.0, max(1.2, f(x, -9.2)), s.szyba, '', .1, bi)
    s.box(-3.6, 11, 4.6, 16.6, 0, 2.6, ce); s.box(-3.8, 11, 4.8, 16.8, 2.6, 2.85, bi); s.box(-3.6, 11, 4.6, 13.6, 6.0, 6.45, bi); s.row(s.S(-2.6, 3.6, 11), 2.8, 3, 1.6, 2.9, '', bi, m=s.drzwi)
    for x0, x1 in ((-3.8, -10.4), (4.8, 11.4)):
        for i in range(8): t, u = i/8, (i+1)/8; a, c = sorted((x0+(x1-x0)*t, x0+(x1-x0)*u)); s.box(a, 13.4, c, 16.0, 0, 2.7*(1-t)-.15, s.kamien)
        L = sorted(((x0, 2.85), (x1, .2))); s.pl('y', 16.4, [(L[0][0], L[0][1]-.4 if L[0][1] > 1 else 0), (L[1][0], L[1][1]-.4 if L[1][1] > 1 else 0), (L[1][0], L[1][1]+1.0), (L[0][0], L[0][1]+1.0)], .35, bi)
    s.pl('y', 16.8, [(-3.8, 2.8), (4.8, 2.8), (4.8, 3.8), (-3.8, 3.8)], .3, bi); s.krzyz(3.2, 8.6, 11.5, 8.6, s.c('eef1f3'))
    s.box(12.6, -9.4, 18.2, -3.0, 0, 6.0, ce); s.box(12.4, -9.6, 18.4, -2.8, 6.0, 6.3, s.papa)
    for t in (.2, .4, .6, .8): s.mur((K[0], K[1]), (A2[0], A2[1]), t, 1.2, .9, 6.0-2*t, s.szyba, '', .1, bi)
    s.bryla(-20.6, -6.8, -8.0, 5.8, 'hip', [12.4, 7.8, 5.4], bi, nb, .6); s.box(-20.8, -7, -7.9, 6.0, 0, 3.6, ce); s.row(s.S(-20.4, -8.2, 6.0), .6, 5, 1.7, 2.6, 'o', bi); s.row(s.S(-20.4, -8.2, 5.8), 4.6, 5, 1.2, 1.9, '', ce); return s.g


def krolowa_swiata(b, env):
    """Bialy kosciol w Nieglowicach z wieza po lewej stronie frontu."""
    s = J(b, env); w = s.c('f3f2ee'); sz = s.c('b3bac4'); da = s.dk('b8433a'); cz = s.bl('3b434a')
    s.bryla(-2.0, -8.2, 6.9, 13.2, 'gy', [12.6, 9.3, 9.3, 0], w, da, .4); s.bryla(-6.9, -8.2, -1.9, 9, 'sx', [6.9, 9.0], w, da, .3); s.bryla(-6.6, -13.4, 6.8, -8.1, 'hip', [8.4, 6.6, 2.6], w, da, .35)
    s.pl('y', 13.5, [(-2.1, 0), (7.1, 0), (7.1, 9.6), (2.5, 13.6), (-2.1, 9.6)], .5, w)
    for k in (-1, 1): s.pl('y', 13.65, [(2.5+k*4.9, 9.5), (2.5+k*4.9, 10.0), (2.5, 14.2), (2.5, 13.6)], .7, sz)
    for x in (-1.9, 6.8): s.box(x-.3, 13.3, x+.3, 13.85, 0, 9.8, sz)
    X0, Y0, X1, Y1 = -6.9, 8.6, -1.9, 13.6; s.box(X0, Y0, X1, Y1, 0, 17.0, w)
    for z in (6.2, 11.4, 16.7): s.box(X0-.2, Y0-.2, X1+.2, Y1+.2, z, z+.35, sz)
    cx, cy = (X0+X1)/2, (Y0+Y1)/2; s.stozek([(X0-.4, Y0-.4), (X1+.4, Y0-.4), (X1+.4, Y1+.4), (X0-.4, Y1+.4)], 17.0, (cx, cy, 20.4), cz); s.poly(s.kolo(cx, cy, 1.0, 8), 18.2, 20.6, w); s.stozek(s.kolo(cx, cy, 1.4, 8), 20.6, (cx, cy, 22.8), cz); s.krzyz(cx, cy, 22.6, 1.6)
    for wl in (s.S(X0, X1, Y1), s.E(X1, Y0, Y1)): s.row(wl, 12.4, 2, .95, 2.9, 'o', sz)
    s.mur(*s.S(X0, X1, Y1), .5, 7.4, 1.1, 2.6, s.szyba, 'o', ram=sz); s.mur(*s.S(X0, X1, Y1), .5, 2.0, 1.1, 2.8, s.szyba, 'o', ram=sz)
    s.mur(*s.S(1.5, 3.5, 13.5), .5, 7.6, 2.0, 2.0, s.szyba, 'k', .12, sz); s.mur(*s.S(1.5, 3.5, 13.5), .5, .3, 2.0, 3.6, s.drzwi, 'o', .16, sz)
    for x in (-.4, 5.4): s.mur(*s.S(x-1, x+1, 13.5), .5, 2.4, .9, 2.8, s.szyba, 'o', .1, sz)
    s.row(s.E(6.9, -8, 13), 3.0, 6, 1.2, 4.6, 'o', sz); [s.box(6.8, -8+i*3.5-.2, 7.2, -8+i*3.5+.2, 0, 9.0, sz) for i in range(7)]; s.box(-7.1, -13.5, 7.15, 13.9, 0, .6, s.kamien); s.box(.8, 13.5, 4.2, 15, 0, .3, s.kamien); return s.g


def chrystus_krol(b, env):
    """Nowy ceglany kosciol Chrystusa Krola: strome czarne dachy krzyzujacych sie naw."""
    s = J(b, env); ce = s.ce('b25a3c'); da = s.dk('2f343c'); bi = s.c('e9e4da')
    s.bryla(-7.6, -16.2, 8.2, 16.2, 'gy', [20.4, 6.8, 6.8, 0], ce, da, .7); s.bryla(-10.6, -11.4, 11.2, 1.2, 'gx', [16.8, 5.6, 5.6, 0], ce, da, .6); s.bryla(-9.4, 4.0, 10.0, 10.6, 'gx', [12.8, 6.4, 6.4, 0], ce, da, .5); s.poly([(-5, -16), (-3.4, -18.4), (4.0, -18.4), (5.6, -16)], 0, 7.4, ce)
    s.box(-9.4, 12.8, -3.8, 18.2, 0, 13.6, ce); s.box(-9.7, 12.5, -3.5, 18.5, 13.6, 14.0, da)
    for y, z in ((-7.6, 2.2), (-5.1, 2.2), (-2.6, 2.2)): s.mur(*s.E(11.2, y-1, y+1), .5, z, 1.1, 4.4, s.szyba, 'o', .1, bi)
    s.mur(*s.E(11.2, -6.4, -3.8), .5, 9.0, 2.0, 2.0, s.szyba, 'k', .1, bi); s.row(s.E(10.0, 4.4, 10.2), 2.2, 2, 1.0, 3.4, 'o', bi); s.row(s.E(8.2, 11, 16), 2.2, 2, 1.0, 3.2, 'o', bi)
    F = 16.2; s.mur(*s.S(-1, 1.6, F), .5, .4, 2.8, 4.2, s.drzwi, 'o', .15, bi); s.pl('y', F+.12, [(-2.2, 13.2), (2.8, 13.2), (.3, 18.4)], .3, s.szyba); s.row(s.S(-3.4, 5.6, F), 6.6, 3, 1.0, 3.4, 'o', bi)
    for z in (4.2, 9.4): s.mur(*s.S(-9.4, -3.8, 18.2), .5, z, 1.2, 2.6, s.szyba, 'o', .1, bi); s.mur(*s.E(-3.8, 16.2, 18.2), .5, z, .8, 2.6, s.szyba, 'o', .1, bi)
    s.krzyz(.3, 15.9, 20.6, 2.6); s.box(-3, F, 3.6, F+1.8, 0, .35, s.kamien); return s.g


def krolowa_polski(b, env):
    """Bialy kosciolek MB Krolowej Polski z jasnym dachem i trojkatnymi oknami w polaci."""
    s = J(b, env); w = s.c('f4f3ee'); da = s.bl('b4bbc2'); br = s.c('6d4a35')
    s.bryla(-5.2, -9.4, 5.0, 11.6, 'gy', [9.6, 3.7, 3.7, 0], w, da, .6); ap = [(-5.2, -9.3), (-2.8, -12.2), (2.6, -12.2), (5.0, -9.3)]; s.poly(ap, 0, 3.6, w); s.luk_dach([(x*1.1, y-.2 if y < -10 else y) for x, y in ap], 3.6, (-.1, -9.2, 7.2), da)
    for y in (-1.0, 9.0):
        for k in (-1, 1): s.tri([(1.0, y, 8.9), (5.3, y, 7.9), (5.5, y+k*1.7, 3.6), (3.0, y+k*1.0, 5.8)], da, .12)
        s.pl('x', 5.25, [(y-1.5, 1.0), (y+1.5, 1.0), (y+1.4, 3.8), (y, 7.5), (y-1.4, 3.8)], .4, s.szyba); s.box(5.1, y-.08, 5.45, y+.08, 1.0, 7.4, br)
    s.bryla(4.8, 2.4, 7.0, 5.8, 'gx', [6.2, 3.0, 3.0, 0], w, da, .5); s.mur(*s.E(7.0, 3, 5.2), .5, .3, 1.8, 2.6, s.drzwi, '', .1, br)
    s.bryla(-2.6, 11.4, 2.4, 14.2, 'gy', [5.6, 3.2, 3.2, 0], w, da, .5); s.mur(*s.S(-1.2, 1.0, 14.2), .5, .3, 2.0, 2.6, s.drzwi, 'o', .1, br); s.row(s.E(5.0, -8.4, -3), 1.2, 2, 1.2, 1.7, '', br); s.pl('y', 11.75, [(-5.3, 3.6), (5.1, 3.6), (-.1, 9.8)], .3, w)
    s.box(-1.4, 8.8, 1.2, 11.4, 0, 12.2, w); s.box(-1.6, 8.6, 1.4, 11.6, 12.2, 12.5, da)
    for x in (-1.25, 1.05):
        for y in (8.95, 11.25): s.box(x-.18, y-.18, x+.18, y+.18, 12.5, 14.4, w)
    s.box(-.7, 9.5, .5, 10.7, 12.5, 14.4, s.mat('cien', '3a3d42', .9)); s.stozek([(-1.8, 8.4), (1.6, 8.4), (1.6, 11.8), (-1.8, 11.8)], 14.4, (-.1, 10.1, 18.4), s.bl('59656c')); s.krzyz(-.1, 10.1, 18.2, 1.8); s.mur(*s.E(1.2, 9, 11.2), .5, 9.6, .8, 1.8, s.szyba, 's', .08, br); return s.g


def kaplica_cment(b, env):
    """Kaplica Jezusa Ukrzyzowanego na starym cmentarzu: biala, z miedziana wiezyczka."""
    s = J(b, env); w = s.c('f3f1ea'); be = s.c('d8c9a8'); cu = s.bl('c0664e'); da = s.bl('a7adb1')
    s.bryla(-3.8, -6.4, 3.8, 5.4, 'gy', [10.6, 7.5, 7.5, 0], w, da, .35); ap = [(-3.8, -6.3), (-2.0, -8.5), (2.2, -8.5), (3.8, -6.3)]; s.poly(ap, 0, 7.3, w); s.luk_dach([(x*1.08, y) for x, y in ap], 7.4, (0, -6.0, 10.2), da)
    s.pl('y', 5.9, [(-4.0, 0), (4.0, 0), (4.0, 7.9), (1.9, 10.6), (-1.9, 10.6), (-4.0, 7.9)], .5, w)
    for k in (-1, 1): s.box(k*3.9-.35, 5.2, k*3.9+.35, 6.2, 0, 9.0, w); s.stozek([(k*3.9-.45, 5.1), (k*3.9+.45, 5.1), (k*3.9+.45, 6.3), (k*3.9-.45, 6.3)], 9.0, (k*3.9, 5.7, 10.2), be)
    s.box(-1.8, 2.6, 1.8, 6.1, 7, 12.4, w); s.box(-2.0, 2.4, 2.0, 6.3, 12.2, 12.6, be); cx, cy = 0, 4.3; s.poly(s.kolo(cx, cy, 1.7, 8, math.pi/8), 12.6, 16.0, w); s.poly(s.kolo(cx, cy, 1.95, 8, math.pi/8), 16.0, 16.3, be); s.stozek(s.kolo(cx, cy, 2.1, 8, math.pi/8), 16.3, (cx, cy, 20.8), cu); s.krzyz(cx, cy, 20.6, 1.7)
    s.mur(*s.S(-1, 1, 6.1), .5, 8.6, 1.7, 1.7, s.szyba, 'k', .1, be); s.mur(*s.S(-1, 1, 5.85), .5, 13.3, .9, 2.2, s.szyba, 'o', .12, be); s.mur(*s.E(1.57, 3.3, 5.3), .5, 13.3, .9, 2.2, s.szyba, 'o', .1, be)
    pt = [(-2.8, 5.8), (-2.8, 6.9), (-1.4, 8.6), (1.4, 8.6), (2.8, 6.9), (2.8, 5.8)]; s.poly(pt, 0, 3.7, w); s.luk_dach([(x*1.1, y+.2) for x, y in pt], 3.7, (0, 5.7, 6.4), cu); s.mur((1.4, 8.6), (-1.4, 8.6), .5, .2, 1.7, 3.0, s.drzwi, 's', .1, be); s.mur((2.8, 6.9), (1.4, 8.6), .5, .8, .9, 2.2, s.szyba, 's', .1, be)
    for y in (-5.2, -2.2, .8, 3.8): s.poly([(3.7, y-.3), (4.6, y-.3), (4.6, y+.3), (3.7, y+.3)], 0, lambda u, v: 6.4-(u-3.7)*1.6, w)
    for y in (-3.7, -.7, 2.3): s.mur(*s.E(3.8, y-1, y+1), .5, 2.6, .9, 3.4, s.szyba, 's', .1, be)
    s.box(-4.0, -6.5, 4.0, 6.0, 0, .5, s.kamien); return s.g


def ratusz(b, env):
    """Urzad Miasta: trzy pietra, rzad lukarn, zolty parter."""
    s = J(b, env); w = s.c('f0ebdf'); zo = s.c('e3bd6a'); da = s.dk('c55a3c')
    s.bryla(-6.9, -19.8, 7.4, 19.6, 'gy', [16.5, 12.3, 12.3, 0], w, da, .5); s.box(-7.05, -19.95, 7.55, 19.75, 0, 3.6, zo); s.box(-7.15, -20.05, 7.65, 19.85, 3.6, 3.85, w); s.box(-7.1, -20, 7.6, 19.8, 0, .7, s.kamien)
    for k in range(3): z = 1.2 if k == 0 else 1.6+k*3.6; s.fasada(s.E(7.55 if k == 0 else 7.4, -19.4, 19.2), 1, z, 3, gap=2.55, sz=1.35); s.row(s.S(-6.6, 7.1, 19.75 if k == 0 else 19.6), z, 4, 1.3, 1.7, '', s.rama)
    s.row(s.S(-3.0, 3.5, 19.6), 12.6, 2, 1.2, 1.4, '', s.rama)
    for i in range(10): s.lukarna('x', 6.9, -2.6+i*2.35, 12.6, 1.6, 1.4, 3.2, w, da); s.lukarna('x', -3.8, -2.6+i*2.35, 13.6, 1.6, 1.2, 1.5, w, da)
    for i in range(4): s.lukarna('x', 6.9, -17.6+i*3.2, 12.6, 1.6, 1.4, 3.2, w, da)
    s.pl('x', -6.6, [(-16.6, 11), (-8, 11), (-8, 14.4), (-10, 15.2), (-11, 17.2), (-13.6, 17.2), (-14.6, 15.2), (-16.6, 14.4)], .8, w); s.poly(s.kolo(-6.6, -12.3, .8, 8), 17, 18.4, w); s.stozek(s.kolo(-6.6, -12.3, 1.0, 8), 18.4, (-6.6, -12.3, 20), s.bl('59656c'))
    for y in (-10, 0, 11): s.komin(.3, y, 15, 17.8, s.ce('b5a184'), .5)
    s.box(7.5, -9.6, 9.6, -5.4, 3.2, 3.5, zo); s.mur(*s.E(7.55, -9, -6), .5, .3, 2.2, 2.8, s.drzwi, '', .12, s.rama); return s.g


def starostwo(b, env):
    """Starostwo Powiatowe: naroznik z arkadami i attyka, grafitowy dach z lukarnami."""
    s = J(b, env); w = s.c('eee2bd'); p = s.c('d7c28c'); da = s.dk('5d6672'); bi = s.c('f6f2e4')
    s.bryla(-2.7, 1.6, 25.8, 15, 'gx', [17.8, 14.2, 14.2, 0], w, da, .5); s.bryla(-15.2, -23.6, .2, 1.4, 'gy', [17.8, 14.2, 14.2, 0], w, da, .5); s.box(.1, -24.2, 1.9, -17.4, 0, 14.8, w)
    s.box(-15.4, 1.0, -2.6, 15.4, 0, 16.6, w); s.box(-14.9, 1.5, -3.1, 14.9, 16.72, 16.8, s.papa); s.box(-15.8, .6, -2.2, 15.8, 13.0, 13.4, bi); s.box(-15.7, .7, -2.3, 15.7, 16.4, 16.7, bi); s.krenel([(-15.2, 1.2), (-2.8, 1.2), (-2.8, 15.2), (-15.2, 15.2)], 16.7, w, .7, .55)
    s.box(-2.7, 1.5, 25.95, 15.12, 0, 3.7, p); s.box(-2.7, 1.5, 26, 15.2, 3.7, 3.95, bi); cie = s.mat('cien', '3a3d42', .9)
    s.row(s.S(-15, -3, 15.4), .1, 5, 1.8, 3.5, 'o', bi, m=cie); s.row(s.S(-15, -3, 15.4), 5.0, 5, 1.25, 3.4, 'o', bi); s.row(s.S(-15, -3, 15.4), 9.6, 5, 1.3, 1.9, '', bi); s.row(s.S(-15, -3, 15.4), 13.8, 5, 1.3, 1.6, '', bi)
    for k in range(4): s.row(s.S(-2.4, 25.6, 15.12 if k == 0 else 15.0), 1.2+k*3.4, 11, 1.25, 1.75, '', bi); s.row(s.E(25.95 if k == 0 else 25.8, 2, 14.8), 1.2+k*3.4, 4, 1.25, 1.7, '', bi); s.fasada(s.E(.2, -17, 1), 1, 1.2+k*3.4, 3, gap=2.8); s.mur(*s.E(1.9, -24, -17.6), .5, 1.2+k*3.4, 1.4, 1.7, s.szyba, '', .07, s.rama)
    for i in range(8): s.lukarna('y', 14.4, 1.2+i*3.1, 14.6, 1.5, 1.2, 3, w, da)
    for x in (2, 8, 14, 20): s.komin(x, 8.4, 16.5, 19.2, s.ce('a8452f'), .5)
    for y in (-18, -10, -3): s.komin(-7.4, y, 16.5, 19.2, s.ce('a8452f'), .5)
    s.box(-15.6, 15.3, -2.4, 16.2, 0, .3, s.kamien); return s.g


def sad(b, env):
    """Sad Rejonowy: niski budynek z rzedem namiotowych dachow."""
    s = J(b, env); w = s.c('efe4cc'); da = s.dk('b8574a'); p = s.c('c9b492'); s.box(-23, -5.6, 23, 5.4, 0, 6.6, w); s.box(-23.3, -5.9, 23.3, 5.7, 6.6, 7.0, da); s.box(-23.1, -5.7, 23.1, 5.5, 0, 1.0, p)
    for x in (-15.8, -6.2, 3.4): s.bryla(x-4.2, -4.0, x+4.2, 5.3, 'hip', [10.4, 6.95, 4.1], w, da, .35, z0=6.6); s.lukarna('y', 5.4, x, 7.0, 2.2, 1.5, 3, w, da)
    s.bryla(11.6, -5.9, 23.1, 5.7, 'hip', [11.4, 8.4, 5.6], w, da, .5)
    for z in (1.3, 4.3): s.row(s.S(-22.6, 11, 5.4), z, 12, 1.25, 1.7, '', s.rama); s.row(s.S(12, 22.8, 5.7), z, 4, 1.25, 1.7, '', s.rama); s.row(s.E(23.1, -5.4, 5.2), z, 4, 1.25, 1.7, '', s.rama)
    s.mur(*s.S(-1, 1, 5.5), .0, .2, 2.2, 2.7, s.drzwi, '', .12, s.rama); s.box(-.8, 5.4, 2.8, 7.4, 3.2, 3.45, da); [s.box(x-.12, 7.0, x+.12, 7.25, 0, 3.2, w) for x in (-.6, 2.6)]; return s.g


def policja_jaslo(b, env):
    """Komenda Powiatowa: nowoczesny budynek w ksztalcie litery T, biel, szarosc i granat."""
    s = J(b, env); w = s.c('e9ecee'); gr = s.c('8f989f'); nb = s.c('2c4f8c'); s.plaski(-37.6, -15.2, 36.6, -1.0, 12.4, w); s.plaski(-8.0, -1.2, 5.6, 35.2, 12.4, w); s.box(36.4, -13.4, 41.6, -6.4, 0, 5.2, gr)
    for a in ((-37.75, -15.35, 36.75, -.88), (-8.15, -1.2, 5.75, 35.35)): s.box(*a, 0, 3.4, gr); s.box(*a, 3.4, 3.8, nb); s.box(*a, 11.9, 12.3, nb)
    for k in range(3):
        z = 1.1+k*3.9; o = .12 if k == 0 else 0
        for q, n in ((s.S(5.9, 36.4, -1.0+o), 10), (s.S(-37.2, -8.4, -1.0+o), 10), (s.E(36.6+o, -15, -1.2), 4), (s.E(5.6+o, -.4, 35), 12), (s.S(-7.8, 5.4, 35.2+o), 4)): s.row(q, z, n, 1.7, 1.9, '', s.rama)
    s.box(5.7, 14, 9.4, 21, 3.5, 3.9, nb); s.row(s.E(5.75, 14.4, 20.6), .3, 3, 1.7, 2.9, '', s.rama); [s.box(9.0, y-.12, 9.25, y+.12, 0, 3.5, s.stal) for y in (14.3, 20.7)]
    for x, y in ((-28, -8), (-12, -9), (14, -8), (27, -9), (-1, 8), (-1, 24)): s.box(x-1.1, y-.8, x+1.1, y+.8, 12.4, 13.7, s.stal)
    s.maszt(-1.2, -9, 12.4, 19, .35); return s.g


def straz(b, env):
    """Panstwowa Straz Pozarna: garaze z czerwonymi bramami, bordowy dach."""
    s = J(b, env); w = s.c('f0e4c4'); da = s.dk('a63a42'); bm = s.mat('brama', 'b3202a', .5); s.bryla(-14, -14.2, 18.2, 7.2, 'gx', [12.8, 9.4, 9.4, 0], w, da, .6); s.bryla(-14.2, -8, -2.4, 21.3, 'gy', [11.4, 8.8, 8.8, 0], w, da, .6)
    s.box(-14.4, -14.4, 18.4, 7.4, 0, .6, s.kamien); s.box(-14.4, 6, -2.2, 21.5, 0, .6, s.kamien)
    for i in range(5):
        x = .2+i*3.9; s.mur(*s.S(x-1, x+1, 7.2), .5, .05, 3.3, 4.1, bm, '', .1, s.rama); [s.mur(*s.S(x-1, x+1, 7.2), .5, z, 3.1, .07, s.rama, '', .13) for z in (1.0, 2.0, 3.0)]; s.mur(*s.S(x-1, x+1, 7.2), .5, 6.3, 1.7, 1.7, s.szyba, '', .08, s.rama)
    for z in (1.4, 5.2): s.fasada(s.E(18.2, -13.8, 7), 1, z, 3); s.fasada(s.E(-2.4, 7.6, 21), 1, z, 3); s.fasada(s.S(-13.8, -2.8, 21.3), 1, z, 3)
    s.mur(*s.S(-9.4, -7.2, 21.3), .5, 9.0, 1.4, 1.3, s.szyba, '', .08, s.rama); s.maszt(-11, -11, 10, 18, .4)
    for x in (2, 8, 14): s.lukarna('y', 5.6, x, 10.0, 1.8, 1.4, 3.4, w, da)
    return s.g


def szpital(b, env):
    """Szpital Specjalistyczny: zielonkawe elewacje, biale balkony, plaskie dachy."""
    s = J(b, env); w = s.c('b4ccaa'); bi = s.c('f0f2ec'); H = b['cfg_h'] if 'cfg_h' in b else 18.6; so = s.mat('solar', '27364f', .2, .3)
    def skrz(P, vis, bal=()):
        s.poly(P, 0, H, w); cx, cy = sum(p[0] for p in P)/len(P), sum(p[1] for p in P)/len(P); s.poly([(cx+(x-cx)*1.012, cy+(y-cy)*1.03) for x, y in P], H, H+.5, bi); s.poly([(cx+(x-cx)*.97, cy+(y-cy)*.94) for x, y in P], H+.45, H+.56, s.papa); s.poly([(cx+(x-cx)*1.004, cy+(y-cy)*1.01) for x, y in P], 0, 1.0, s.kamien)
        for p, q in vis:
            L = math.dist(p, q); n = int(L/2.7)
            for k in range(5): s.row((p, q), 1.7+k*3.45, n, 1.7, 1.9, '', s.rama)
        for p, q in bal:
            L = math.dist(p, q); ux, uy = (q[0]-p[0])/L, (q[1]-p[1])/L; nx, ny = uy, -ux
            for k in range(1, 5):
                z = 1.0+k*3.45; R = [p, q, (q[0]+nx*1.3, q[1]+ny*1.3), (p[0]+nx*1.3, p[1]+ny*1.3)]; s.poly(R, z, z+.18, bi); O = [(R[3][0]-nx*.1, R[3][1]-ny*.1), (R[2][0]-nx*.1, R[2][1]-ny*.1), R[2], R[3]]; s.poly(O, z+.18, z+1.05, w if k % 2 else bi)
    if b['cfg'] == 'glowny':
        skrz([(-6, -46), (8, -44.6), (4.4, 4), (-9.4, 4)], [((8, -44.6), (4.6, 1))])
        skrz([(-1.2, 16.6), (-35, 28.6), (-39, 17), (-9, 4), (3, 3)], [], [((-1.2, 16.6), (-35, 28.6))]); s.row(((-1.2, 16.6), (-35, 28.6)), 1.7, 12, 1.7, 1.9, '', s.rama)
        for k in range(1, 5): s.row(((-1.2, 16.6), (-35, 28.6)), 1.3+k*3.45, 12, 1.9, 2.2, '', s.rama)
        skrz([(2.6, 2.6), (41.4, 7), (40.4, 20.2), (-1.2, 16.6)], [((41.4, 7), (40.4, 20.2))], [((40.4, 20.2), (-1.2, 16.6))])
        for k in range(5): s.row(((40.4, 20.2), (-1.2, 16.6)), 1.3+k*3.45, 15, 1.9, 2.2, '', s.rama)
        for i in range(8): x = 8+i*4; s.tri([(x, 7+i*.45, H+.7), (x+3.4, 7.2+i*.45, H+.7), (x+3.2, 9.2+i*.45, H+1.6), (x-.2, 9+i*.45, H+1.6)], so, .1); s.tri([(x, 11.5+i*.4, H+.7), (x+3.4, 11.7+i*.4, H+.7), (x+3.2, 13.7+i*.4, H+1.6), (x-.2, 13.5+i*.4, H+1.6)], so, .1)
        s.box(-4, -30, 2, -22, H, H+3, w); s.poly([(-9.2, 1.5), (4.4, .5), (6, 3.2), (4, 16.6), (-1.2, 16.4), (-6, 17.6), (-11, 4.8)], H+.3, H+.6, s.papa)
    else:
        P = [(-7.8, -28), (-4.4, -28), (-4.4, -35), (9.2, -35), (9.2, -21), (6.9, -21), (6.9, 35), (-7.8, 35)]; s.poly(P, 0, H-.4, w); s.poly([(x*1.03, y*1.006) for x, y in P], H-.4, H+.1, bi); s.poly([(x*.94, y*.99) for x, y in P], H, H+.16, s.papa); s.poly([(x*1.02, y*1.004) for x, y in P], 0, 1.0, s.kamien); s.box(.4, -22, 6.8, -7.4, H, H+2.8, bi)
        for k in range(5): s.fasada(s.E(6.9, -20.6, 34.8), 1, 1.6+k*3.4, 3, gap=2.8, sz=1.7, h=1.9); s.row(s.S(-7.4, 6.5, 35), 1.6+k*3.4, 4, 1.7, 1.9, '', s.rama); s.row(s.E(9.2, -34.6, -21.4), 1.6+k*3.4, 4, 1.7, 1.9, '', s.rama)
        for i in range(9): y = -4+i*4; s.tri([(-5.6, y, H+.2), (4.6, y, H+.2), (4.6, y-1.6, H+1.2), (-5.6, y-1.6, H+1.2)], so, .1)
    return s.g


def dworzec_jaslo(b, env):
    """Dworzec kolejowy: zolty pawilon z dlugim zadaszeniem nad peronem."""
    s = J(b, env); w = s.c('e6bb55'); zb = s.c('f0dfae'); da = s.dk('a43a3a'); br = s.c('5b2f2c'); s.poly([(-18.6, -6), (20, -6), (20, 5), (-18.6, 5)], 0, lambda x, y: 4.4+(y+6)*.24, w); s.box(-4.4, -8.6, 6.4, -5.9, 0, 4.1, w)
    s.tri([(-18.9, -6.6, 4.5), (20.3, -6.6, 4.5), (20.3, 9.8, 8.5), (-18.9, 9.8, 8.5)], da, .3); s.pl('y', 9.9, [(-18.9, 7.7), (20.3, 7.7), (20.3, 8.6), (-18.9, 8.6)], .25, zb)
    for i in range(12): x = -18+i*3.42; s.box(x-.22, 8.9, x+.22, 9.35, 0, 2.2, s.c('f2efe6')); s.box(x-.22, 8.9, x+.22, 9.35, 2.2, 7.9, w); _belka(s, (x, 5, 6.2), (x, 9.6, 7.8), .22, zb, .35)
    for x0, x1, y0 in ((-26, -18.6, -6), (20, 27, -2.6)):
        s.box(x0, y0, x1, 8.4, 0, 4.4, w); s.box(x0-.35, y0-.35, x1+.35, 8.75, 4.4, 4.75, da); s.box(x0+.4, y0+.4, x1-.4, 8.0, 4.74, 4.8, s.papa); s.box(x0-.05, y0-.05, x1+.05, 8.45, 0, .8, br); s.row(s.S(x0, x1, 8.4), 1.3, 2, 2.2, 1.9, '', s.rama)
        if x1 > 0: s.row(s.E(x1, y0, 8.4), 1.3, 3, 2.2, 1.9, '', s.rama)
    s.box(-18.6, 5, 20, 5.05, 0, .8, br)
    for i in range(11): x = -16.6+i*3.42; s.mur(*s.S(x-1, x+1, 5), .5, .3 if i in (2, 5, 8) else 1.3, 1.6 if i in (2, 5, 8) else 2.2, 2.9 if i in (2, 5, 8) else 1.9, s.drzwi if i in (2, 5, 8) else s.szyba, '', .1, s.rama)
    s.box(-26.4, 8.4, 27.4, 10.6, 0, .18, s.kamien); s.box(-26.4, 10.4, 27.4, 10.6, .18, .22, s.c('f2efe6')); s.box(8.9, -5, 9.9, -4, 5, 7.6, s.ce('9d4c33')); return s.g


def jdk(b, env):
    """Jasielski Dom Kultury: biale bryly, pasy okien, wyzsza wieza sceny."""
    s = J(b, env); w = s.c('e8eaea'); gr = s.c('9aa1a6'); nb = s.c('5c6b78')
    s.plaski(-14, -30.4, 28.6, -17, 9.6, w); s.plaski(-11.4, -17.4, 14.6, 28.6, 9.3, w); s.plaski(14.2, -9, 19, 10.8, 9.0, w); s.plaski(18.6, .4, 24.4, 10.8, 8.8, w); s.plaski(-28.4, 6, -2, 26.4, 12.8, w); s.plaski(-2.6, 5.8, 8, 23.6, 16.6, w); s.box(-22, 26, -14.4, 31, 0, 7.0, gr); s.box(-24, 3, -11, 6.2, 0, 8.6, gr)
    for a in ((-14.1, -30.5, 28.72, -16.9), (-11.5, -17, 14.72, 28.72), (18.6, .3, 24.52, 10.92)): s.box(*a, 0, 1.3, nb)
    for k in range(3):
        z = 1.6+k*2.7
        for q, n in ((s.E(14.6, 11.2, 28.2), 5), (s.E(28.6, -30, -17.4), 4), (s.S(19.6, 28.2, -17), 3), (s.E(24.4, .8, 10.4), 3), (s.S(8.4, 14.2, 28.6), 2), (s.S(15, 24, 10.8), 3), (s.E(19, -8.6, 0), 3)): s.row(q, z, n, 2.4, 1.3, '', s.rama)
    for z in (4.2, 7.4): s.row(s.S(-2, 8, 28.6), z, 1, 9.2, 1.2, '', s.rama)
    s.box(14.6, 12, 19.4, 19, 3.6, 4.1, nb); [s.box(18.8, y-.18, 19.15, y+.18, 0, 3.6, w) for y in (12.5, 18.5)]; s.row(s.E(14.6, 12.5, 18.5), .3, 2, 2.6, 3.0, '', s.rama)
    for x in (-26, -20, -14, -8): s.box(x-.3, 26.4, x+.3, 26.9, 0, 12.8, gr)
    for x, y in ((3, -24), (18, -24), (2, -6), (8, -12), (-22, 14), (-10, 18)): s.box(x-1.2, y-1.2, x+1.2, y+1.2, 9.4 if y < 0 else 12.8, 10.6 if y < 0 else 13.9, s.stal)
    return s.g


def palac(b, env):
    """Palac Sroczynskich w Gorajowicach: biale mury, czerwone dachy, dwie wieze z blankami."""
    s = J(b, env); w = s.c('f2f0ea'); sz = s.c('d4d2cb'); da = s.dk('c04f33'); bi = s.c('faf9f5'); gz = s.c('e4e1d8')
    s.bryla(-9.4, -21, 9.6, 21, 'gy', [15.4, 9.8, 9.8, 0], w, da, .4); s.box(-9.6, -21.2, 9.8, 21.2, 0, 1.6, sz); s.box(-9.65, -21.25, 9.85, 21.25, 9.2, 9.7, bi); s.box(-9.5, -21.1, 9.72, 21.1, 5.2, 5.45, bi)
    def szczyt(c, u, r, z0, z1, side='x'):
        s.pl(side, c+.1, [(u-r, 0), (u+r, 0), (u+r, z0), (u, z1), (u-r, z0)], 1.4, w)
        for k in (-1, 1):
            s.pl(side, c+.3, [(u+k*(r+.2), z0-.4), (u+k*(r+.2), z0+.3), (u, z1+.6), (u, z1-.2)], 1.8, bi); x, y = (c-.4, u+k*r) if side == 'x' else (u+k*r, c-.4); s.box(x-.45, y-.45, x+.45, y+.45, 0, z0+1.2, w); s.stozek([(x-.55, y-.55), (x+.55, y-.55), (x+.55, y+.55), (x-.55, y+.55)], z0+1.2, (x, y, z0+4.0), bi)
        x, y = (c-.4, u) if side == 'x' else (u, c-.4); s.stozek([(x-.4, y-.4), (x+.4, y-.4), (x+.4, y+.4), (x-.4, y+.4)], z1+.2, (x, y, z1+2.6), bi)
    szczyt(10.6, 11.8, 5.2, 9.8, 15.6); s.bryla(2, 7.4, 10.0, 16.2, 'gx', [15.2, 9.8, 9.8, 0], w, da, .1); szczyt(21.3, 0, 4.4, 9.8, 15.4, 'y')
    for z, h, l in ((2.0, 2.6, 'o'), (6.0, 2.5, '')):
        s.row(s.E(10.7, 7.6, 16), z, 3, 1.15, h, l, sz); s.row(s.S(-3.6, 3.6, 21.4), z, 2, 1.15, h, l, sz); s.row(s.E(9.6, 17.2, 20.8), z, 1, 1.15, h, l, sz); s.row(s.E(9.6, -20.6, -15.2), z, 2, 1.15, h, l, sz)
        for x in (-7, 7): s.mur(*s.S(x-1, x+1, 21), .5, z, 1.15, h, s.szyba, l, .08, sz)
    s.mur(*s.E(10.7, 11, 12.6), .5, 11.2, 1.1, 1.8, s.szyba, 'o', .1, sz)
    s.box(9.5, -6.6, 12.4, 6.2, 4.6, 5.0, bi); [s.box(11.9, y-.25, 12.4, y+.25, 0, 4.6, w) for y in (-6.3, -2.2, 2.0, 5.9)]; s.box(12.2, -6.6, 12.4, 6.2, 5.9, 6.05, bi); [s.box(12.22, -6.4+i*.62-.09, 12.4, -6.4+i*.62+.09, 5.0, 5.9, bi) for i in range(21)]
    s.row(s.E(9.6, -6.4, 6), 1.7, 3, 1.5, 2.6, 'o', sz); s.row(s.E(9.6, -6.4, 6), 5.3, 4, 1.3, 3.0, '', sz); [s.lukarna('x', 7.6, y, 10.4, 1.7, 1.4, 3, w, da) for y in (-4.5, 0, 4.5)]
    X, Y = 8.6, -11.6; o8 = lambda r: s.kolo(X, Y, r, 8, math.pi/8); s.poly(o8(3.2), 0, 15.6, w); s.poly(o8(3.6), 15.2, 16.4, gz); s.poly(o8(3.3), 16.35, 16.45, s.papa); s.krenel(o8(3.45), 16.4, w, 1.0, .55)
    for z, h in ((2, 2.4), (6, 2.4), (11, 2.0)): s.mur(*s.E(X+2.96, Y-1, Y+1), .5, z, 1.0, h, s.szyba, 'o', .1, sz); s.mur((X+2.96, Y+1.2), (X+1.2, Y+2.96), .5, z, .9, h, s.szyba, 'o', .1, sz)
    X, Y = 1.0, 6.4; s.poly(s.kolo(X, Y, 2.1, 20), 11, 20.6, w); s.poly(s.kolo(X, Y, 2.5, 20), 20.2, 21.4, gz); s.krenel(s.kolo(X, Y, 2.4, 14), 21.4, w, .9, .5); [s.mur((X+2.0, Y-.6), (X+2.0, Y+.6), .5, z, .6, 1.3, s.szyba, 'o', .14, sz) for z in (17.6,)]
    s.poly(s.kolo(-10, -8, 3.0, 8), 0, 9.4, w); s.stozek(s.kolo(-10, -8, 3.5, 8), 9.4, (-10, -8, 15.6), da)
    for y in (-17, -3, 17): s.komin(-1.2, y, 13, 17.4, w, .6)
    return s.g


def liceum(b, env):
    """I Liceum: cztery pietra w dwoch odcieniach czerwieni, jasny szczyt nad wejsciem."""
    s = J(b, env); w = s.ce('b7563f'); r2 = s.c('d79a86'); kr = s.c('efe2c8'); da = s.bl('8b99a6'); s.bryla(1.0, -32, 14.6, 17, 'hip', [17.9, 13.6, 4.6], w, da, .5); s.plaski(-31.4, 9.2, 1.4, 19, 12.8, r2)
    s.box(.85, -32.15, 14.75, 17.15, 0, 1.2, s.kamien); s.box(.8, -32.2, 14.8, 17.2, 13.0, 13.5, kr)
    for k in range(4):
        z = 1.7+k*3.0; s.box(.9, -32.1, 14.68, 17.08, z-.75, z-.35, r2); s.row(s.E(14.6, -31.6, -11), z, 7, 1.7, 1.75, '', kr); s.row(s.E(14.6, -3, 16.6), z, 7, 1.7, 1.75, '', kr); s.row(s.S(1.4, 14.2, 17), z, 4, 1.7, 1.75, '', kr); s.row(s.S(-31, .6, 19), z, 10, 1.7, 1.75, '', s.rama)
    s.box(14.4, -10.8, 15.6, -3.2, 0, 14.2, w); s.pl('x', 15.7, [(-10.9, 13.6), (-3.1, 13.6), (-3.1, 14.6), (-4.6, 15.2), (-5.4, 17.4), (-7, 18.6), (-8.6, 17.4), (-9.4, 15.2), (-10.9, 14.6)], 1.4, kr)
    for k in range(4): s.box(15.5, -10.9, 15.72, -3.1, .95+k*3.0+2.5, .95+k*3.0+2.9, kr); s.row(s.E(15.6, -10.4, -3.6), 1.7+k*3.0 if k else .3, 3, 1.6, 1.7 if k else 2.9, 'o' if k == 3 else '', kr, m=None if k else s.drzwi)
    s.mur(*s.E(15.7, -8, -6), .5, 15.0, 1.3, 1.6, s.szyba, 'o', .1, r2); [s.lukarna('x', 12.8, y, 14.2, 1.7, 1.2, 3, kr, da) for y in (-28, -23.5, -19, -14.5, 1, 5.5, 10, 14)]; s.box(15.6, -9.4, 17.4, -4.6, 0, .3, s.kamien); return s.g


def plywalnia(b, env):
    """Kryta plywalnia: lukowy dach z panelami, przeszklony front, turkusowe zjezdzalnie."""
    s = J(b, env); w = s.c('eef0f1'); cg = s.c('4a4642'); da = s.bl('aeb9c4'); so = s.mat('solarb', '35486a', .6); tu = s.mat('turkus', '28b3a5', .25)
    pr = [(-13.4, 9.4), (-9, 10.8), (-4.5, 11.5), (0, 11.0), (4, 9.6), (8, 7.4), (11.6, 4.9), (15.4, 1.6)]
    s.pl('x', 19.6, [(-13.4, 0), (15.4, 0)]+pr[::-1], 49.6, w)
    for i, ((a, za), (c, zc)) in enumerate(zip(pr, pr[1:])): s.tri([(-30.4, a, za+.25), (20, a, za+.25), (20, c, zc+.25), (-30.4, c, zc+.25)], so if i > 2 else da, .3)
    for i in range(17):
        x = -30.2+i*3
        for (a, za), (c, zc) in zip(pr[2:], pr[3:]): s.tri([(x, a, za+.34), (x+.18, a, za+.34), (x+.18, c, zc+.34), (x, c, zc+.34)], w, .12)
    s.plaski(-28.4, -17.4, 19, -13.2, 4.4, w); s.plaski(12, -17, 23.8, 17.4, 9.4, w); n = 10; ar = [(23, -17.2)]+[(31.2-7.4*(abs(t-.55)*1.75)**2, -17.2+36.4*t) for t in [i/n for i in range(n+1)]]+[(23, 19.2)]; s.poly(ar, 0, 6.0, cg); s.poly([(x+.25, y*1.01) for x, y in ar], 6.0, 6.5, w)
    for p, q in zip(ar[1:-1], ar[2:-1]): s.mur(p, q, .5, .4, math.dist(p, q)-.3, 4.2, s.szyba, '', .08)
    s.row(s.S(12.6, 22, 17.4), 1.0, 3, 2.2, 2.4, '', s.rama); s.row(s.S(12.6, 22, 17.4), 5.6, 3, 2.2, 2.0, '', s.rama); s.row(s.E(23.8, -14, 16), 7.0, 8, 2.4, 1.4, '', s.rama)
    s.poly(s.kolo(-33.8, 3, 1.9, 14), 0, 11.8, cg); s.poly(s.kolo(-33.8, 3, 2.2, 14), 11.8, 12.2, tu); s.box(-32, 2, -30, 4, 8.6, 11, w)
    def rura(cx, cy, r, z0, z1, ob, f0):
        P = [(cx+r*math.cos(f0+ob*math.tau*i/(ob*16)), cy+r*math.sin(f0+ob*math.tau*i/(ob*16)), z0+(z1-z0)*i/(ob*16)) for i in range(int(ob*16)+1)]
        for a, c in zip(P, P[1:]): _belka(s, a, c, 1.15, tu, 1.0)
        return P
    P = rura(-36, 11.4, 3.4, 9.6, 5.2, 2, -1.4); _belka(s, (-34, 4.5, 10.4), P[0], 1.1, tu, 1.0); Q = rura(-32.4, 18, 3.0, 5.0, 1.0, 2, -2.6); _belka(s, P[-1], Q[0], 1.1, tu, 1.0)
    for x, y, z in ((-36, 11.4, 9), (-32.4, 18, 4.6)): s.box(x-.25, y-.25, x+.25, y+.25, 0, z, s.stal)
    return s.g


def spichlerz(b, env):
    """Stary ceglany spichlerz z 1941 roku: dwie nadbudowki na kalenicy, rampa pod dachem."""
    s = J(b, env); ce = s.mat('ces', '8b5a46', .9, 0, 0, .25, 9, .5); da = s.dk('7e4a3b'); nb = s.c('2d56a3'); de = s.mat('deskis', '5a4638', .9, 0, 0, .2, 9, .4)
    s.bryla(-8, -17.8, 8, 17.2, 'gy', [21.6, 13.4, 13.4, 0], ce, da, .8)
    for y0, y1 in ((-17.4, -11), (10.4, 16.8)): s.bryla(-2.9, y0, 2.9, y1, 'gy', [24.6, 22.4, 22.4, 0], de, da, .5); s.row(s.E(2.9, y0, y1), 20.6, 3, 1.0, 1.0, '', None); s.row(s.S(-2.6, 2.6, y1), 20.6, 2, 1.0, 1.0, '', None)
    s.box(-1.9, 17, 1.9, 20, 0, 22.4, ce); s.box(-2.2, 16.8, 2.2, 20.3, 22.4, 22.8, da); s.row(s.S(-1.8, 1.8, 20), 19.2, 2, .9, 1.4, '', None)
    for k in range(4): s.row(s.E(8, -17.4, 16.8), 6.3+k*1.8, 11, 1.0, 1.0, '', None); s.row(s.S(-7.6, -2.2, 17.2), 5.2+k*2.4, 2, .9, 1.0, '', None); s.row(s.S(2.2, 7.6, 17.2), 5.2+k*2.4, 2, .9, 1.0, '', None)
    for i in range(6): y = -8.6+i*3.4; s.lukarna('x', 6.6, y, 14.6, 1.9, 1.2, 3.4, de, da)
    s.box(8, -17.8, 10.6, 17.2, 0, 1.1, s.kamien); s.tri([(7.9, -18.2, 5.8), (7.9, 17.6, 5.8), (10.4, 17.6, 5.0), (10.4, -18.2, 5.0)], da, .2); [_belka(s, (8, -17+i*3.4, 4.0), (10.0, -17+i*3.4, 4.9), .16, de) for i in range(11)]
    for y in (-13, -6.4, .4, 7.2, 13.2): s.mur(*s.E(8, y-1, y+1), .5, 1.1, 2.8, 2.8, nb, '', .1, de)
    return s.g


def lizak(b, env):
    """Muzeum Lizaka: kremowy budynek z kolorowymi kolami na scianie i wielkim lizakiem przed wejsciem."""
    s = J(b, env); w = s.c('f3e6c4'); bi = s.c('fbfaf6'); da = s.dk('41555a'); s.bryla(-8.2, -5.0, 8.9, 5.8, 'gx', [11.0, 7.8, 7.8, 0], w, da, .5); s.bryla(-8.2, -7.2, -2.0, -4.6, 'gx', [9.0, 7.4, 7.4, 0], w, da, .3); s.box(-8.35, -5.1, 9.35, 5.95, 0, .7, s.kamien)
    s.pl('x', 9.5, [(-5.2, 0), (6.0, 0), (6.0, 8.6), (5.0, 8.6), (.4, 11.9), (-4.2, 8.6), (-5.2, 8.6)], .5, w)
    for y in (-5.0, 5.8): s.box(9.0, y-.45, 9.7, y+.45, 0, 9.2, bi); s.box(8.9, y-.6, 9.85, y+.6, 9.2, 9.5, bi)
    s.mur(*s.E(9.5, -.8, 1.6), .5, .2, 2.0, 2.7, s.drzwi, '', .12, bi); s.mur(*s.E(9.5, -.8, 1.6), .5, 4.4, 2.0, 2.4, s.szyba, '', .1, bi); s.box(9.4, -1.6, 10.8, 2.4, 3.6, 3.8, bi); s.mur(*s.E(9.5, -.8, 1.6), .5, 8.6, 1.1, 1.1, s.szyba, 'k', .1, bi)
    ko = [s.mat('k'+c, c, .5) for c in ('e8475f', 'f7b32b', '3aa7c9', '7cc05a', 'f6f2ea')]
    for i, x in enumerate((-5.2, -.6, 4.0)):
        for j, r in enumerate((3.6, 2.7, 1.8, .9)): s.mur(*s.S(x-1, x+1, 5.8), .5, 4.4-r/2, r, r, ko[(i+j*2) % 5], 'k', .06+j*.03)
    x, y = 11.6, 4.2; s.box(x-.12, y-.12, x+.12, y+.12, 0, 3.4, bi)
    for j, r in enumerate((1.25, .92, .6, .3)): s.pl('x', x+.12+j*.05, [(y+r*math.cos(math.tau*i/20), 4.4+r*math.sin(math.tau*i/20)) for i in range(20)], .24+j*.05, ko[(0, 4, 1, 2)[j]])
    return s.g


def kino(b, env):
    """Dawny Sokol, dzis kino: kremowa elewacja z barokowym szczytem, przeszklone wejscie."""
    s = J(b, env); w = s.c('f1e6c6'); zo = s.c('e6cb82'); bi = s.c('faf7ee'); da = s.dk('b9543f'); P = [(-10.2, -10.6), (11.6, -10.2), (11.4, 5.6), (-4.6, 13.0), (-10.2, 10)]; s.poly(P, 0, 10.0, w); cx, cy = 1.0, -1.0
    ex = [(cx+(x-cx)*1.05, cy+(y-cy)*1.05) for x, y in P]; s.stozek(ex, 9.9, (1.2, -2.6, 16.2), da); s.poly([(cx+(x-cx)*1.008, cy+(y-cy)*1.008) for x, y in P], 0, 4.4, zo); s.poly([(cx+(x-cx)*1.02, cy+(y-cy)*1.02) for x, y in P], 4.4, 4.7, bi); s.poly([(cx+(x-cx)*1.03, cy+(y-cy)*1.03) for x, y in P], 9.4, 9.9, bi)
    E_ = ((11.6, -10.2), (11.4, 5.6)); S_ = ((11.4, 5.6), (-4.6, 13.0)); s.row(E_, 5.6, 5, 1.4, 2.7, '', bi, d=.1); s.row(S_, 5.6, 5, 1.4, 2.7, '', bi, d=.1); s.row(E_, .5, 3, 2.6, 3.0, '', bi, .08, .62, d=.16); s.row(E_, 1.2, 2, 1.3, 2.4, '', bi, .64, 1, d=.16); s.row(S_, 1.2, 5, 1.3, 2.4, '', bi, d=.16)
    s.pl('x', 12.3, [(-1.6, 0), (3.2, 0), (3.2, 10.2), (2.2, 10.8), (1.8, 12.8), (.8, 14.6), (-.2, 12.8+.4), (-.6, 10.8), (-1.6, 10.2)], .9, w); s.mur(*s.E(12.3, -.2, 1.8), .5, 5.4, 1.8, 3.6, s.szyba, 'o', .1, bi); s.mur(*s.E(12.3, -.2, 1.8), .5, .3, 1.8, 3.2, s.drzwi, 'o', .1, bi); s.mur(*s.E(12.3, -.2, 1.8), .5, 10.6, .9, .9, s.szyba, 'k', .1, bi)
    s.box(11.5, -9.6, 14.0, -2.2, 3.7, 4.1, s.c('8a2f36')); s.box(11.4, -10, 14.2, 4, 0, .35, s.kamien); s.komin(-4, -5, 11, 16.4, bi, .55); s.komin(5.4, -5.6, 11, 15.6, bi, .55); return s.g


def ekonomik(b, env):
    """Dawna Szkola Wydzialowa z 1906 roku: czerwona cegla i schodkowe szczyty."""
    s = J(b, env); ce = s.ce('a9432e'); kr = s.c('ecd9ae'); da = s.dk('b0563c'); s.bryla(-8.6, -16.9, 9.8, 16.4, 'gy', [20.8, 16.0, 16.0, 0], ce, da, .4); s.box(-8.8, -17.1, 10.0, 16.9, 0, 1.6, s.kamien); s.box(-8.8, -17.1, 10.0, 16.9, 5.6, 5.85, kr); s.box(-8.85, -17.15, 10.05, 16.95, 15.6, 16.0, ce)
    s.pl('y', 16.9, s.schod(.6, 9.0, 16.6, 23.2, 6), .8, ce); [s.box(.6+u-.35, 16.1, .6+u+.35, 17.2, 0, 17.4, ce) for u in (-9, -3.1, 3.1, 9)]
    s.box(9.6, -4.6, 10.8, 4.0, 0, 17, ce); s.pl('x', 10.9, s.schod(-.3, 4.4, 17, 22.6, 5), 1.6, ce)
    for k in range(4):
        z = 2.0+k*3.55
        for q, n in ((s.E(9.8, -16.4, -5), 4), (s.E(9.8, 4.4, 16.2), 4), (s.E(10.95, -4.2, 3.6), 2)): s.row(q, z, n, 1.35, 2.2, 'o' if k in (0, 3) else '', kr, d=.09)
        for u in (-6, 0, 6): s.row(s.S(.6+u-2.4, .6+u+2.4, 16.7), z, 2, 1.2, 2.2, 'o' if k in (0, 3) else '', kr, d=.3)
    s.row(s.S(-1.6, 2.8, 16.9), 18.0, 2, .9, 1.8, 'o', kr); s.mur(*s.E(10.9, -1.4, .8), .5, 18.2, 1.0, 1.8, s.szyba, 'o', .1, kr); s.komin(-2.4, -8, 18, 22.4, ce, .6); s.komin(-2.4, 6, 18, 22.4, ce, .6); return s.g


# id budynku: (model, wariant, zasieg w metrach, wysokosc)
JASLO = {'405609733': (kolegiata, None, 23, 30), '327071207': (franciszkanie, None, 28, 46), '327293343': (wizytki, None, 17, 32), '327293114': (klasztor_wizytek, None, 23, 18), '345956672': (stanislaw, None, 18, 28), '312989657': (czestochowska, None, 17, 23),
         '447289027': (pasterz, None, 20, 36), '327289916': (faustyna, None, 27, 28), '405642631': (milosierdzie, None, 23, 23), '405642206': (krolowa_swiata, None, 16, 26), '469544690': (chrystus_krol, None, 20, 25), '327296957': (krolowa_polski, None, 15, 22), '405609586': (kaplica_cment, None, 10, 24),
         '326757358': (ratusz, None, 21, 22), '326756963': (starostwo, None, 28, 21), '405609504': (sad, None, 25, 13), '928378388': (policja_jaslo, None, 44, 23), '186357567': (straz, None, 23, 22), '326762091': (szpital, 'glowny', 49, 24), '357164334': (szpital, 'boczny', 37, 23), '9517660123': (dworzec_jaslo, None, 30, 10),
         '354075387': (jdk, None, 33, 19), '357163631': (palac, None, 24, 25), '405609404': (liceum, None, 34, 21), '354082341': (plywalnia, None, 41, 14), '405609313': (spichlerz, None, 22, 26), '354076095': (lizak, None, 14, 14), '354076347': (kino, None, 16, 18), '354076329': (ekonomik, None, 19, 26)}
