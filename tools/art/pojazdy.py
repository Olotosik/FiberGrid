"""Pojazdy na mape: auta, autobus, traktor, lokomotywa i wagony. Uzycie: pojazdy.py <katalog roboczy> <data/art>
Kazdy w 32 kierunkach (wagony w 16, bo sa symetryczne). Lakier jest jasny, kolor naklada gra przez maske.
Wynik: ruch.png (gora: obrazki, dolna 1/3: maska w polowie rozmiaru: R lakier, G swiatla i okna) i ruch.json."""
import sys, os, json, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from models import *
import numpy as np, cv2
TMP, OUT = sys.argv[1:3]
SMP = int(sys.argv[3]) if len(sys.argv) > 3 else 24


def paint(): return mat('lakier', 'e9ebec', .3, .05)
def glass(): return mat('szybap', '22384a', .08, .2)
def rubber(): return mat('guma', '1d1f22', .85)
def dark(): return mat('plastik', '33383d', .6)
def lamp(): return mat('lampap', 'fff3cf', .2)
def tail(): return mat('tyl', 'c7261e', .3)
def metal(): return mat('felga', 'c3c9cd', .25, .9)


def wheels(g, xs, W, r=.33, w=.24):
    for x in xs:
        for sd in (-1, 1):
            g.cyl((x, sd*(W/2-.02)-(w if sd > 0 else 0), r), r, w, rubber(), 'y', 20); g.cyl((x, sd*(W/2+.0)-(.02 if sd < 0 else 0), r), r*.58, .02, metal(), 'y', 14)


def car(prof, cab, W, xs, r=.33):
    """prof: obrys nadwozia z boku (x, z); cab: obrys kabiny z szybami."""
    g = G('auto'); p = paint(); g.prism(prof, -W/2, W/2, p, 'y', .07)
    ih = .13; g.prism(cab, -W/2+ih, W/2-ih, p, 'y', .05)
    gl = glass(); c = cab
    # Szyby: boki, przod i tyl kabiny (cab: tyl dol, przod dol, przod gora, tyl gora).
    (x0, z0), (x1, z1), (x2, z2), (x3, z3) = c
    lerp = lambda a, b, t: (a[0]+(b[0]-a[0])*t, a[1]+(b[1]-a[1])*t)
    for sd in (-1, 1):
        y = sd*(W/2-ih+.012)
        for u0, u1 in ((.06, .48), (.53, .93)):
            q = [lerp(lerp(c[0], c[1], u0), lerp(c[3], c[2], u0), .12), lerp(lerp(c[0], c[1], u1), lerp(c[3], c[2], u1), .12), lerp(lerp(c[0], c[1], u1), lerp(c[3], c[2], u1), .86), lerp(lerp(c[0], c[1], u0), lerp(c[3], c[2], u0), .86)]
            g.mesh([(a, y, z) for a, z in q], [(0, 1, 2, 3)], gl)
    for a, b, o in ((c[1], c[2], .02), (c[0], c[3], -.02)):
        q = [lerp(a, b, .12), lerp(a, b, .9)]; w0 = W/2-ih-.08
        g.mesh([(q[0][0]+o, -w0, q[0][1]+.02), (q[0][0]+o, w0, q[0][1]+.02), (q[1][0]+o, w0-.05, q[1][1]+.02), (q[1][0]+o, -w0+.05, q[1][1]+.02)], [(0, 1, 2, 3)], gl)
    xf = max(x for x, _ in prof); xb = min(x for x, _ in prof)
    for sd in (-1, 1):
        g.box(xf-.03, sd*(W/2-.27), .58, .1, .34, .15, lamp(), .02); g.box(xb+.03, sd*(W/2-.22), .66, .1, .28, .17, tail(), .02)
    g.box(xf-.02, 0, .3, .1, W-.3, .2, dark(), .02); g.box(xb+.02, 0, .3, .1, W-.3, .2, dark(), .02)
    wheels(g, xs, W, r); return g


def hatch(): return car([(-1.95, .28), (1.95, .28), (1.98, .62), (1.7, .86), (.95, .97), (-1.75, .98), (-1.95, .7)], [(-1.82, .95), (1.0, .95), (.35, 1.48), (-1.35, 1.5)], 1.75, (1.22, -1.22))
def sedan(): return car([(-2.3, .28), (2.25, .28), (2.28, .6), (1.95, .82), (1.1, .93), (-1.6, .95), (-2.2, .9), (-2.32, .62)], [(-1.72, .92), (1.12, .92), (.4, 1.42), (-1.05, 1.44)], 1.8, (1.42, -1.38))
def suv(): return car([(-2.2, .36), (2.2, .36), (2.24, .78), (1.95, 1.04), (1.0, 1.12), (-2.1, 1.12), (-2.22, .8)], [(-2.08, 1.1), (1.12, 1.1), (.55, 1.72), (-1.75, 1.74)], 1.9, (1.38, -1.38), .38)


def dostawczy():
    g = G('d'); W = 2.0; p = paint()
    g.prism([(-2.7, .4), (2.6, .4), (2.66, .8), (2.35, 1.2), (1.75, 1.4), (1.15, 2.25), (.9, 2.36), (-2.7, 2.36)], -W/2, W/2, p, 'y', .08); gl = glass()
    g.mesh([(1.8, -.84, 1.46), (1.8, .84, 1.46), (1.24, .8, 2.2), (1.24, -.8, 2.2)], [(0, 1, 2, 3)], gl)
    for sd in (-1, 1):
        y = sd*(W/2+.012); g.mesh([(1.6, y, 1.38), (1.08, y, 2.12), (.4, y, 2.12), (.4, y, 1.38)], [(0, 1, 2, 3)], gl)
        g.box(2.62, sd*.72, .74, .1, .36, .18, lamp(), .02); g.box(-2.7, sd*.86, .9, .06, .18, .45, tail(), .01); g.box(-.9, sd*(W/2+.01), .9, 2.4, .02, .06, dark())
    wheels(g, (1.7, -1.7), W, .38); return g


def ciezarowka():
    g = G('c'); W = 2.45; p = paint(); gl = glass(); wh = mat('skrzynia', 'dfe3e6', .6, 0, 0, .03, 3)
    g.box(2.9, 0, .55, 1.9, W, 2.15, p, .12); g.box(3.86, 0, 1.55, .04, W-.35, .85, gl, .01); g.box(3.87, 0, .6, .1, W-.2, .4, dark(), .03)
    for sd in (-1, 1): g.box(3.05, sd*(W/2+.01), 1.6, .95, .03, .75, gl); g.box(3.88, sd*.9, .7, .08, .4, .2, lamp(), .01); g.box(-4.0, sd*.95, .75, .06, .3, .2, tail(), .01)
    g.box(-1.05, 0, .75, 5.9, .9, .25, dark()); g.box(-1.05, 0, 1.0, 5.9, W, 2.45, wh, .04)
    for x in range(6): g.box(-3.7+x*1.05, 0, 1.0, .05, W+.04, 2.47, mat('zebro', 'c2c8cc', .6))
    wheels(g, (2.75, -2.1, -3.1), W, .48, .3); return g


def autobus():
    g = G('a'); W = 2.5; p = paint(); gl = glass(); L = 5.4
    g.box(0, 0, .42, 2*L, W, 2.5, p, .16); g.box(0, 0, 1.35, 2*L-.5, W+.03, .95, gl, .02); g.box(L+.0, 0, 1.15, .05, W-.3, 1.4, gl, .02)
    for i in range(7): g.box(-4.4+i*1.47, 0, 1.35, .1, W+.05, .95, p)
    g.box(-1, 0, 2.92, 2.6, 1.5, .22, mat('klima', 'cfd5d9', .6), .05); g.box(L-.15, 0, 2.62, .35, 1.7, .22, dark())
    for sd in (-1, 1): g.box(L, sd*.95, .62, .08, .4, .2, lamp(), .01); g.box(-L, sd*1.0, .8, .08, .22, .5, tail(), .01)
    wheels(g, (3.3, -2.7), W, .48, .3); return g


def traktor():
    g = G('t'); p = paint(); d = dark(); gl = glass()
    g.box(1.0, 0, .95, 1.9, .8, .75, p, .1); g.box(-.55, 0, .8, 1.3, 1.0, .5, d); g.box(-.6, 0, 1.3, 1.35, 1.3, 1.25, gl, .04); g.box(-.6, 0, 2.55, 1.55, 1.5, .14, p, .04)
    for x in (-1.22, .02):
        for y in (-.62, .62): g.box(x, y, 1.3, .08, .08, 1.25, d)
    g.cyl((1.2, .3, 1.7), .05, .9, d, 'z', 10); g.box(1.97, 0, 1.0, .06, .6, .5, d)
    for sd in (-1, 1):
        g.box(1.97, sd*.28, 1.45, .06, .18, .14, lamp()); g.box(-.75, sd*.85, 1.5, 1.2, .42, .1, p, .04); g.box(-1.35, sd*.85, 1.35, .06, .2, .14, tail())
        g.cyl((-.75, sd*.85-.22, .8), .8, .44, rubber(), 'y', 24); g.cyl((-.75, sd*.85-(.235 if sd < 0 else -.215), .8), .42, .02, mat('felgat', 'cfd2cc', .5), 'y', 18)
        g.cyl((1.35, sd*.72-.14, .5), .5, .28, rubber(), 'y', 22); g.cyl((1.35, sd*.72-(.155 if sd < 0 else -.135), .5), .27, .02, mat('felgat', 'cfd2cc', .5), 'y', 16)
    return g


def wozki(g, xs, W=2.3):
    for x in xs:
        g.box(x, 0, .45, 2.6, W-.5, .35, dark())
        for dx in (-.9, .9):
            for sd in (-1, 1): g.cyl((x+dx, sd*.75-.07, .46), .46, .14, metal(), 'y', 18)


def szynobus():
    """Czlon szynobusu, kabina z przodu (+x)."""
    g = G('s'); W = 2.8; p = paint(); gl = glass(); wh = mat('bialyp', 'f1f3f4', .35); L = 8.2
    g.prism([(-L, .85), (L-.35, .85), (L, 1.5), (L-.2, 2.3), (L-1.0, 3.55), (L-1.5, 3.8), (-L, 3.8)], -W/2, W/2, wh, 'y', .12)
    g.box(-.3, 0, .85, 2*L-1.6, W+.03, .75, p, .02); g.box(-.7, 0, 1.95, 2*L-3.2, W+.04, .95, gl, .02)
    g.mesh([(L-.13, -1.15, 2.2), (L-.13, 1.15, 2.2), (L-.88, 1.1, 3.5), (L-.88, -1.1, 3.5)], [(0, 1, 2, 3)], gl)
    for x in (-3.6, 3.2):
        for sd in (-1, 1): g.box(x, sd*(W/2+.02), .95, 1.3, .06, 2.3, p, .02); g.box(x, sd*(W/2+.05), 1.7, .9, .03, 1.2, gl)
    for x in (-5, -1.5, 2.5): g.box(x, 0, 3.78, 2.0, 1.5, .28, mat('klima', 'cfd5d9', .6), .06)
    for sd in (-1, 1): g.box(L-.1, sd*.95, 1.45, .16, .3, .2, lamp(), .02)
    wozki(g, (5.2, -5.2)); return g


def lokomotywa():
    """Spalinowa lokomotywa z kabinami na obu koncach."""
    g = G('l'); W = 2.8; p = paint(); gl = glass(); zo = mat('zoltyl', 'efbf2f', .4); L = 7.6
    g.prism([(-L, .95), (L, .95), (L+.1, 1.6), (L-.1, 2.5), (L-.7, 3.7), (L-1.0, 3.85), (-L+1.0, 3.85), (-L+.7, 3.7), (-L+.1, 2.5), (-L-.1, 1.6)], -W/2, W/2, p, 'y', .1)
    g.box(0, 0, 1.5, 2*L+.12, W+.04, .28, zo, .02)
    for e in (-1, 1):
        g.mesh([(e*(L-.02), -1.1, 2.55), (e*(L-.02), 1.1, 2.55), (e*(L-.58), 1.05, 3.5), (e*(L-.58), -1.05, 3.5)], [(0, 1, 2, 3)], gl)
        for sd in (-1, 1): g.box(e*(L-1.3), sd*(W/2+.015), 2.4, .8, .04, .8, gl); g.box(e*(L+.05), sd*.95, 1.95, .12, .28, .22, lamp(), .02)
    for i in range(5): 
        for sd in (-1, 1): g.box(-3.2+i*1.6, sd*(W/2+.015), 2.3, 1.1, .04, .9, dark())
    g.box(0, 0, 3.83, 5.5, 1.7, .3, dark(), .05); g.cyl((0, 0, 4.1), .75, .12, metal(), 'z', 24); wozki(g, (4.8, -4.8)); return g


def weglarka():
    g = G('w'); W = 2.8; p = paint(); L = 6.4
    for sd in (-1, 1): g.box(0, sd*(W/2-.06), 1.15, 2*L, .12, 2.1, p, .02)
    for e in (-1, 1): g.box(e*(L-.06), 0, 1.15, .12, W, 2.1, p, .02)
    g.box(0, 0, 1.0, 2*L, W, .2, dark())
    for i in range(9):
        for sd in (-1, 1): g.box(-L+.4+i*(2*L-.8)/8, sd*(W/2+.02), 1.15, .12, .08, 2.1, p)
    g.box(0, 0, 1.2, 2*L-.3, W-.3, 1.55, mat('wegiel', '25272b', .95, 0, 0, .4, 3, 1))
    for i in range(4): g.ico((-4.6+i*3.05, 0, 2.5), 1.2, mat('wegiel', '25272b'), 3, .5, i)
    wozki(g, (4.4, -4.4)); return g


def cysterna():
    g = G('y'); p = paint(); L = 6.2; g.cyl((-L, 0, 2.35), 1.35, 2*L, p, 'x', 32, None, .25); g.box(0, 0, .95, 2*L+.4, 2.3, .28, dark())
    for x in (-4.6, 0, 4.6): g.cyl((x-.08, 0, 2.35), 1.38, .16, dark(), 'x', 32)
    g.cyl((0, 0, 3.6), .45, .35, metal(), 'z', 20); g.box(0, 0, 3.72, 6, .5, .06, metal()); wozki(g, (4.2, -4.2)); return g


MODELS = {'hatch': (hatch, 32, 16, 8.5), 'sedan': (sedan, 32, 16, 9), 'suv': (suv, 32, 16, 9), 'dostawczy': (dostawczy, 32, 14, 12.5), 'traktor': (traktor, 32, 14, 9.5),
          'ciezarowka': (ciezarowka, 32, 12, 17.5), 'autobus': (autobus, 32, 11, 21), 'szynobus': (szynobus, 32, 10, 31), 'lokomotywa': (lokomotywa, 16, 10, 29), 'weglarka': (weglarka, 16, 10, 27), 'cysterna': (cysterna, 16, 10, 27)}


def shot(p):
    bpy.context.scene.render.filepath = p; bpy.ops.render.render(write_still=True); return cv2.imread(p, -1)


cells = []
for name, (fn, nd, PX, U) in MODELS.items():
    reset(); cols = 8; rows = nd//8; w = int(U*PX)//2*2; WW, HH = cols*w, rows*w; P = math.sqrt(2/3)/PX; SU, CU = math.sqrt(1/3), math.sqrt(2/3)
    S = scene(WW, HH, SMP, True)
    try: S.cycles.denoiser = 'OPENIMAGEDENOISE'
    except Exception: pass
    g = fn(); src = list(g.e.children)
    for k in range(nd):
        e = bpy.data.objects.new('k%d' % k, None); bpy.context.collection.objects.link(e)
        for o in src:
            q = o.copy(); bpy.context.collection.objects.link(q); q.parent = e
        x, y = k % 8*w, k//8*w; sx = (x+w/2-WW/2)*P; sy = (HH/2-y-w/2)*P-U*.06*CU; f = sy/SU
        e.location = ((sx-f)/math.sqrt(2), (sx+f)/math.sqrt(2), 0); e.rotation_euler = (0, 0, -k*(math.tau/32))
    for o in src+[g.e]: bpy.data.objects.remove(o)
    bpy.ops.mesh.primitive_plane_add(size=3000); pl = bpy.context.object; pl.is_shadow_catcher = True
    c = bpy.data.cameras.new('c'); c.type = 'ORTHO'; c.ortho_scale = max(WW, HH)*P; c.clip_end = 6000; o = bpy.data.objects.new('c', c); bpy.context.collection.objects.link(o)
    d = Vector((1, -1, 1)).normalized(); o.location = d*2000; o.rotation_euler = d.to_track_quat('Z', 'Y').to_euler(); S.camera = o
    a = shot(f'{TMP}/{name}.png'); bpy.data.objects.remove(pl); S.view_settings.view_transform = 'Raw'; S.cycles.samples = 6; S.cycles.use_denoising = False; S.cycles.max_bounces = 0
    for n, m in M.items():
        nt = m.node_tree; nt.nodes.clear(); e = nt.nodes.new('ShaderNodeEmission'); q = nt.nodes.new('ShaderNodeOutputMaterial'); nt.links.new(e.outputs[0], q.inputs[0])
        e.inputs[0].default_value = (1, 0, 0, 1) if n == 'lakier' else (0, 1, 0, 1) if n in ('lampap', 'tyl') or n == 'szybap' and name in ('autobus', 'szynobus') else (0, 0, 0, 1)
    m = shot(f'{TMP}/{name}_m.png')
    for k in range(nd):
        x, y = k % 8*w, k//8*w; ca = a[y:y+w, x:x+w].copy(); cm = m[y:y+w, x:x+w]; al = ca[..., 3].astype(np.float32); ca[..., 3] = np.clip((al-14)*255/241, 0, 255).astype(np.uint8)
        ys, xs = np.nonzero(ca[..., 3] > 6); y0, y1, x0, x1 = ys.min(), ys.max()+1, xs.min(), xs.max()+1
        if min(y0, x0) == 0 or y1 == w or x1 == w: print('OBCIETE', name, k)
        cells.append([f'{name}_{k}', ca[y0:y1, x0:x1], cm[y0:y1, x0:x1], (x0-w/2)/PX, (y0-w/2-U*.06*PX)/PX, PX])
    print(name, 'ok', flush=True)
W, PAD = 2048, 4
cells.sort(key=lambda t: -t[1].shape[0]); x = y = PAD; hh = 0; J = {}; pos = []
for t in cells:
    h, w = t[1].shape[:2]
    if x+w+PAD > W: x, y, hh = PAD, y+(hh+1)//2*2+PAD, 0
    pos.append((x, y)); x += (w+PAD+1)//2*2; hh = max(hh, h)
H = (y+hh+PAD+7)//8*8; A = np.zeros((H//2*3, W, 4), np.uint8); K = np.zeros((H, W, 3), np.uint8)
for t, (x, y) in zip(cells, pos):
    h, w = t[1].shape[:2]; c = t[1]; hole = (c[..., 3] < 8).astype(np.uint8)
    idx = cv2.distanceTransformWithLabels(hole, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)[1]; lut = np.zeros((idx.max()+1, 3), np.uint8); lut[idx[hole == 0]] = c[..., :3][hole == 0]; c[..., :3] = lut[idx]
    A[y:y+h, x:x+w] = c; K[y:y+h, x:x+w] = t[2][..., :3]; J[t[0]] = [x, y, w, h, round(t[3], 3), round(t[4], 3), t[5]]
A[H:] = (0, 0, 0, 255); A[H:, :W//2, :3] = cv2.resize(K, (W//2, H//2), interpolation=cv2.INTER_AREA)
cv2.imwrite(f'{OUT}/ruch.png', A); json.dump({"size": [W, H//2*3], "s": J}, open(f'{OUT}/ruch.json', 'w'), separators=(',', ':')); print('atlas', W, H//2*3, len(J))
