"""Sklada obrazki siedzib w jeden atlas: data/art/hub.png i hub.json {nazwa: [x, y, w, h, ox, oy, px]}.
Uzycie: hub.py <katalog obrazkow z domy2.py> <data/art> [piksele na metr]. Nazwy: hub<poziom><rusztowanie>[z], z przedrostkiem "n" same swiecace okna."""
import sys, json, glob, os, cv2, numpy as np
SRC, OUT = sys.argv[1:3]; PX = float(sys.argv[3]) if len(sys.argv) > 3 else 9; it = []
for f in sorted(glob.glob(f'{SRC}/*_m.png')):
    n = os.path.basename(f)[:-6]; a = cv2.imread(f'{SRC}/{n}.png', -1).astype(np.float32); m = cv2.imread(f, -1)[..., :3].astype(np.float32); u, px = json.load(open(f'{SRC}/{n}.json'))
    a[..., 3] = np.clip((a[..., 3]-16)*255/239, 0, 255); ys, xs = np.nonzero(a[..., 3] > 6); y0, y1, x0, x1 = ys.min(), ys.max()+1, xs.min(), xs.max()+1
    ox, oy = (x0-a.shape[1]/2)/px, (y0-(a.shape[0]/2+u*.25*px))/px; win = np.minimum(m[..., 2], m[..., 1])/255*a[..., 3]/255
    g = np.dstack([np.full_like(win, 130), np.full_like(win, 205), np.full_like(win, 255), win*235])
    for name, im, k in ((f'hub{n}', a, PX/px), (f'nhub{n}', g, PX/px*.6)):
        if name[0] == 'n' and (n.endswith('z')): continue
        c = im[y0:y1, x0:x1]; al = c[..., 3:]/255; w, h = round((x1-x0)*k), round((y1-y0)*k)
        pm = cv2.resize(np.dstack([c[..., :3]*al, al]), (w, h), interpolation=cv2.INTER_AREA)
        it.append((name, np.dstack([pm[..., :3]/np.maximum(pm[..., 3:], 1e-3), pm[..., 3:]*255]).clip(0, 255).astype(np.uint8), round(float(ox), 3), round(float(oy), 3), round(px*k, 3)))
it.sort(key=lambda t: -t[1].shape[0]); W = 2048; x = y = 4; hh = 0; pos = []
for n, s, *_ in it:
    if x+s.shape[1]+4 > W: x, y, hh = 4, y+hh+4, 0
    pos.append((x, y)); x += s.shape[1]+4; hh = max(hh, s.shape[0])
A = np.zeros((y+hh+4, W, 4), np.uint8); J = {}
for (n, s, ox, oy, p), (x, y) in zip(it, pos): A[y:y+s.shape[0], x:x+s.shape[1]] = s; J[n] = [x, y, s.shape[1], s.shape[0], ox, oy, p]
cv2.imwrite(f'{OUT}/hub.png', A); json.dump({"size": [W, A.shape[0]], "s": J}, open(f'{OUT}/hub.json', 'w'), separators=(',', ':')); print('atlas', A.shape, len(J))
