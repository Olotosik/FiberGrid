"""Animacje robot: minikoparka (16 kierunkow x 10 klatek), stawianie slupa (30 klatek) i robotnik z lopata (6 klatek).
Uzycie: praca.py <katalog roboczy> <data/art> [probki]. Wynik: praca.png i praca.json {nazwa: [x, y, w, h, ox, oy, px]}."""
import sys, os, json, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from models import *
import numpy as np, cv2
TMP, OUT = sys.argv[1:3]
SMP = int(sys.argv[3]) if len(sys.argv) > 3 else 12
YEL = lambda: mat('kzolty', 'f3b61f', .4, 0, 0, .03, 5)
BLK = lambda: mat('kczarny', '25282c', .75)
GRY = lambda: mat('kszary', '7b8288', .45, .4)
SOIL = lambda: mat('ziemia', '6b4a30', .95, 0, 0, .3, 7, .8)
GL = lambda: mat('szybap', '2f4d66', .1, .2)
WOOD = lambda: mat('slup', '70503a', .85, 0, 0, .18, 6, .3)


def beam(g, a, b, w, h, m):
    a, b = Vector(a), Vector(b); d = (b-a).normalized(); s = d.cross(Vector((0, 0, 1)))
    s = s.normalized() if s.length > 1e-3 else Vector((0, 1, 0)); u = s.cross(d).normalized(); v = [p+s*w/2*i+u*h/2*j for p in (a, b) for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    return g.mesh([tuple(q) for q in v], [(0, 1, 2, 3), (4, 5, 6, 7)]+[(i, (i+1) % 4, 4+(i+1) % 4, 4+i) for i in range(4)], m)


def heap(g, x, y, r, h, seed=1):
    import random
    q = random.Random(seed); n = 14; v = [(x, y, h)]
    for k, rr in ((1, .5), (2, 1)):
        for i in range(n): a = math.tau*i/n; e = rr*r*q.uniform(.86, 1.12); v.append((x+e*math.cos(a), y+e*math.sin(a), h*(.62 if k == 1 else 0)*q.uniform(.85, 1.1)))
    g.mesh(v, [(0, 1+i, 1+(i+1) % n) for i in range(n)]+[(1+i, 1+n+i, 1+n+(i+1) % n, 1+(i+1) % n) for i in range(n)], SOIL())


def worker(g, x, y, k, rot=0, tool='lopata'):
    """Robotnik w kasku; k 0..1: faza ruchu lopata albo ubijakiem."""
    c, s = math.cos(rot), math.sin(rot); P = lambda u, v, z: (x+u*c-v*s, y+u*s+v*c, z); sw = math.sin(k*math.tau); vest = mat('kamizelka', 'f26a1b', .7); tr = mat('spodnie', '2f3a4a', .85); skin = mat('skora', 'e8b48a', .7); hel = mat('kask', 'f7f7f2', .3)
    for q in (-.14, .14): beam(g, P(0, q, 0), P(.02, q, .85), .2, .22, tr)
    lean = .16+.12*sw; beam(g, P(.02, 0, .8), P(lean, 0, 1.5), .5, .32, vest); hx = lean+.06; g.ico(P(hx, 0, 1.72), .17, skin, 2); g.ico(P(hx, 0, 1.8), .2, hel, 2, .7)
    if tool == 'lopata':
        a, b = P(.35, 0, 1.15+.15*sw), P(1.05+.1*sw, 0, .25+.32*max(0, sw)); beam(g, a, b, .06, .06, WOOD()); beam(g, b, P(1.3+.1*sw, 0, .1+.42*max(0, sw)), .26, .05, GRY())
    else:
        z = .25+.28*max(0, sw); a, b = P(.5, 0, z), P(.5, 0, z+1.3); beam(g, a, b, .07, .07, WOOD()); g.box(*P(.5, 0, z-.18)[:2], z-.18, .26, .26, .18, GRY())
        a = P(.5, 0, z+1.0)
    for q in (-.24, .24): beam(g, P(lean, q, 1.4), a, .13, .13, vest)


def koparka(k):
    """k 0..9: zanurzenie, nabranie, podniesienie, obrot, wysypanie, powrot."""
    g = G('k'); K = 1.0
    # obrot, zasieg lyzki, wysokosc lyzki, zagiecie, ziemia
    F = [(0, 3.7, .1, 0, 0), (0, 3.55, -.55, .35, 0), (0, 3.0, -.5, .8, 1), (0, 2.75, .5, 1, 1), (14, 2.8, 1.35, 1, 1), (42, 3.0, 1.7, 1, 1), (66, 3.25, 1.6, .75, 1), (74, 3.35, 1.5, .1, 0), (48, 3.4, 1.35, 0, 0), (20, 3.6, .8, 0, 0)][k]
    sw = math.radians(F[0]); c, s = math.cos(sw), math.sin(sw); R = lambda x, y, z: (x*c-y*s, x*s+y*c, z)
    for y in (-.72, .72):
        beam(g, (-1.15, y, .3), (1.15, y, .3), .38, .5, BLK()); beam(g, (-.95, y, .32), (.95, y, .32), .41, .26, GRY())
        for x in (-1.15, 1.15): g.cyl((x, y-.19, .3), .25, .38, BLK(), 'y', 14)
    g.box(-.2, 0, .3, 1.0, 1.1, .35, GRY()); beam(g, (1.35, -.95, .32), (1.35, .95, .32), .1, .45, GRY())
    def bx(x0, y0, x1, y1, z0, z1, m): v = [R(*p, z) for z in (z0, z1) for p in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]; g.mesh(v, [(0, 1, 2, 3), (4, 5, 6, 7)]+[(i, (i+1) % 4, 4+(i+1) % 4, 4+i) for i in range(4)], m, .05)
    bx(-1.15, -.78, .85, .78, .68, 1.25, YEL()); bx(-1.22, -.7, -.7, .7, .75, 1.45, BLK()); bx(-.75, -.1, .55, .74, 1.2, 2.3, GL()); bx(-.85, -.18, .68, .82, 2.3, 2.42, YEL())
    for x in (-.75, .55):
        for y in (-.1, .74): bx(x-.05, y-.05, x+.05, y+.05, 1.2, 2.32, YEL())
    g.cyl(R(-.4, .5, 2.42), .09, .16, mat('kczerw', 'e8742c', .4), 'z', 10)
    x, z = F[1], F[2]; e = (x*.62+.25, 2.75+.25*(z > 1)+z*.12); y = -.42
    beam(g, R(.75, y, 1.0), R(1.35, y, 2.35), .26, .36, YEL()); beam(g, R(1.3, y, 2.3), R(e[0], y, e[1]), .24, .32, YEL()); beam(g, R(e[0]-.1, y, e[1]+.08), R(x, y, z+.45), .2, .27, YEL()); beam(g, R(.95, y, 1.15), R(1.7, y, 2.3), .1, .1, GRY()); beam(g, R(1.75, y, 2.75), R(e[0]+.05, y, e[1]+.32), .1, .1, GRY())
    t = F[3]*1.9; q = [(.0, .5), (.28, .35), (.42, -.05), (.2, -.32), (-.22, -.2)]; ct, st = math.cos(-t), math.sin(-t); pr = [(x+u*ct+w*st*0-(w*st), z+.0+u*st*1+w*ct) for u, w in q]
    v = [R(a, y+o, max(b, -.7)) for o in (-.32, .32) for a, b in pr]; g.mesh(v, [tuple(range(5)), tuple(range(9, 4, -1))]+[(i, (i+1) % 5, 5+(i+1) % 5, 5+i) for i in range(5)], GRY())
    if F[4]: g.ico(R(x-.02, y, z+.22), .33, SOIL(), 2, .7, 2)
    if k == 7:
        for i, (a, b) in enumerate(((0, .9), (.12, .55), (-.1, .3))): g.ico(R(x+a, y, b), .16, SOIL(), 1, 1, i)
    return g


def slup(u):
    """u 0..1: wiercenie dolu, podniesienie slupa dzwigiem, opuszczenie, ubijanie. Slup staje dokladnie w (0, 0)."""
    g = G('s'); ye = YEL(); bl = BLK(); gr = GRY(); ty = 1.75; dk = mat('rama', '33383d', .6); cyan = mat('cyjan', '39c6e6', .4); wh = mat('kab', 'f1f3f4', .35)
    # Samochod z dzwigiem, kabina w strone -x.
    g.box(-4.7, ty, .62, 6.4, 1.0, .25, dk); g.box(-7.0, ty, .55, 1.7, 2.1, 1.95, ye, .12); g.box(-7.86, ty, 1.45, .05, 1.75, .8, GL(), .01); g.box(-7.05, ty, 1.5, .95, 2.14, .75, GL(), .01); g.box(-3.9, ty, .87, 4.4, 2.15, .16, dk); g.box(-3.9, ty, 1.03, 4.4, 2.15, .3, ye); g.box(-3.9, ty, 1.12, 4.42, 2.18, .1, cyan)
    g.cyl((-7.0, ty, 2.5), .11, .18, mat('kczerw', 'e8742c', .4), 'z', 10)
    for x in (-6.9, -3.6, -2.6):
        for d in (-1, 1): g.cyl((x, ty+d*.95-.15, .46), .46, .3, bl, 'y', 20); g.cyl((x, ty+d*.95+(.15 if d > 0 else -.17), .46), .25, .03, gr, 'y', 14)
    for d in (-1, 1): beam(g, (-2.0, ty, .8), (-1.6, ty+d*1.75, .75), .16, .16, gr); beam(g, (-1.6, ty+d*1.75, .75), (-1.6, ty+d*1.75, .05), .16, .16, gr); g.box(-1.6, ty+d*1.75, 0, .5, .5, .07, bl)
    m0 = Vector((-2.2, ty, 1.35)); g.cyl(tuple(m0), .38, .5, gr, 'z', 16)
    dig = min(1, u/.3); hp = dig if u < .84 else 1-.75*(u-.84)/.16
    g.cyl((0, 0, -.02), .55, .05, mat('dol', '2c1d13', 1), 'z', 20)
    if hp > .05: heap(g, 1.15, -.55, .75+.45*hp, .85*hp, 3)
    if u < .84 and u > .3: heap(g, -.2, -1.25, .5, .3, 5)
    def boom(tip, knee=1.1):
        tip = Vector(tip); k = (m0+tip)/2+Vector((0, 0, knee)); beam(g, m0+Vector((0, 0, .4)), k, .34, .42, ye); beam(g, k, tip, .24, .3, ye); beam(g, m0+Vector((.2, 0, .5)), (m0+k)/2+Vector((.15, 0, .35)), .13, .13, gr)
    if u < .3:
        # Swider wchodzi w ziemie kilka razy coraz glebiej.
        z = 2.7-2.5*(.35+.65*dig)*abs(math.sin(dig*math.pi*1.5)); boom((0, 0, z+2.1), 1.3); g.cyl((0, 0, z+1.5), .2, .55, gr, 'z', 14); g.cyl((0, 0, max(.02, z-.9)), .06, max(.1, z+1.5-max(.02, z-.9)), gr, 'z', 10)
        for i in range(7):
            h = z-.75+i*.3
            if h > .05: g.cyl((0, 0, h), .3, .05, gr, 'z', 16, .27)
        worker(g, 1.9, 1.2, 0, math.pi*1.15)
    else:
        L = 8.4; r = min(1, max(0, (u-.36)/.36)); r = r*r*(3-2*r); th = math.radians(4+86*r); base = .75*min(1, max(0, (.86-u)/.1)) if u > .36 else .25
        b = Vector((0, 0, base)); d = Vector((-math.cos(th), 0, math.sin(th))); tip = b+d*L; beam(g, b, b+d*L*.5, .3, .3, WOOD()); beam(g, b+d*L*.5, tip, .24, .24, WOOD())
        c = Vector((0, 1, 0)); beam(g, tip-d*.45-c*.62, tip-d*.45+c*.62, .12, .14, gr)
        for q in (-.5, 0, .5): p = tip-d*.42+c*q; beam(g, p, p+d*.28, .1, .1, wh)
        if u < .88:
            h = b+d*L*.62; boom((h.x, .28, h.z+.35), .5+1.2*r); beam(g, (h.x, .28, h.z+.4), (h.x, 0, h.z), .07, .07, bl); g.box(h.x, 0, h.z-.12, .42, .42, .22, bl)
        else: k = (u-.88)/.12; boom((-1.2-2.6*k, ty-.5*(1-k), 4.6-1.6*k), 1.0)
        if u < .84: worker(g, 1.1, .9, 0, math.pi*1.1)
        else: worker(g, 1.0, -.15, (u-.84)*28, math.pi)
    return g


def lopata(k): g = G('l'); worker(g, 0, 0, k/6, 0); return g


JOBS = [('kop%d' % k, (lambda k=k: koparka(k)), 16, 17, 16) for k in range(10)]+[('slup%d' % k, (lambda k=k: slup(k/29)), 1, 13, 26) for k in range(30)]+[('rob%d' % k, (lambda k=k: lopata(k)), 1, 20, 4.6) for k in range(6)]


def shot(p): bpy.context.scene.render.filepath = p; bpy.ops.render.render(write_still=True); return cv2.imread(p, -1)


cells = []
groups = [[j for j in JOBS if j[0].startswith('kop')][i:i+5] for i in (0, 5)]+[[j for j in JOBS if j[0].startswith('slup')][i:i+15] for i in (0, 15)]+[[j for j in JOBS if j[0].startswith('rob')]]
for gi, G_ in enumerate(groups):
    reset(); PX, U = G_[0][3], G_[0][4]; items = [(j, k) for j in G_ for k in range(j[2])]; cols = 16 if G_[0][2] > 1 else 5; w = int(U*PX)//2*2; rows = -(-len(items)//cols); WW, HH = cols*w, rows*w; P = math.sqrt(2/3)/PX; SU, CU = math.sqrt(1/3), math.sqrt(2/3)
    S = scene(WW, HH, SMP, True)
    try: S.cycles.denoiser = 'OPENIMAGEDENOISE'
    except Exception: pass
    low = .2 if G_[0][0].startswith('slup') else .08
    for n, (j, k) in enumerate(items):
        if k == 0: g = j[1](); src = list(g.e.children)
        e = bpy.data.objects.new('e%d' % n, None); bpy.context.collection.objects.link(e)
        for o in src: q = o.copy(); bpy.context.collection.objects.link(q); q.parent = e
        x, y = n % cols*w, n//cols*w; sx = (x+w/2-WW/2)*P; sy = (HH/2-y-w/2)*P-U*low*CU*.82; f = sy/SU
        e.location = ((sx-f)/math.sqrt(2), (sx+f)/math.sqrt(2), 0); e.rotation_euler = (0, 0, -k*math.tau/16)
        if k == j[2]-1:
            for o in src+[g.e]: bpy.data.objects.remove(o)
    bpy.ops.mesh.primitive_plane_add(size=3000); pl = bpy.context.object; pl.is_shadow_catcher = True
    c = bpy.data.cameras.new('c'); c.type = 'ORTHO'; c.ortho_scale = max(WW, HH)*P; c.clip_end = 6000; o = bpy.data.objects.new('c', c); bpy.context.collection.objects.link(o)
    d = Vector((1, -1, 1)).normalized(); o.location = d*2000; o.rotation_euler = d.to_track_quat('Z', 'Y').to_euler(); S.camera = o; a = shot(f'{TMP}/g{gi}.png'); off = U*low*.82*CU/math.sqrt(2/3)*1.0
    for n, (j, k) in enumerate(items):
        x, y = n % cols*w, n//cols*w; ca = a[y:y+w, x:x+w].copy(); al = ca[..., 3].astype(np.float32); ca[..., 3] = np.clip((al-14)*255/241, 0, 255).astype(np.uint8)
        ys, xs = np.nonzero(ca[..., 3] > 24); y0, y1, x0, x1 = max(0, ys.min()-1), ys.max()+2, max(0, xs.min()-1), xs.max()+2
        if y0 == 0 or x0 == 0 or y1 >= w or x1 >= w: print('OBCIETE', j[0], k)
        cells.append([f'{j[0]}_{k}' if j[2] > 1 else j[0], ca[y0:y1, x0:x1], (x0-w/2)/PX, (y0-w/2)/PX-off, PX])
    print('grupa', gi, 'ok', flush=True)
W, PAD = 2048, 4; cells.sort(key=lambda t: -t[1].shape[0]); x = y = PAD; hh = 0; J = {}; pos = []
for t in cells:
    h, w = t[1].shape[:2]
    if x+w+PAD > W: x, y, hh = PAD, y+hh+PAD, 0
    pos.append((x, y)); x += w+PAD; hh = max(hh, h)
H = (y+hh+PAD+3)//4*4; A = np.zeros((H, W, 4), np.uint8)
for t, (x, y) in zip(cells, pos):
    c = t[1]; h, w = c.shape[:2]; hole = (c[..., 3] < 8).astype(np.uint8); idx = cv2.distanceTransformWithLabels(hole, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)[1]; lut = np.zeros((idx.max()+1, 3), np.uint8); lut[idx[hole == 0]] = c[..., :3][hole == 0]; c[..., :3] = lut[idx]
    A[y:y+h, x:x+w] = c; J[t[0]] = [x, y, w, h, round(t[2], 3), round(t[3], 3), t[4]]
cv2.imwrite(f'{OUT}/praca.png', A); json.dump({"size": [W, H], "s": J}, open(f'{OUT}/praca.json', 'w'), separators=(',', ':')); print('atlas', W, H, len(J))
