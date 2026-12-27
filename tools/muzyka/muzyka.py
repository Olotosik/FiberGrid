#!/usr/bin/env python3
"""Muzyka do gry: utwory zapisane nutami i zsyntezowane tutaj, bez zadnych cudzych nagran.
Uzycie: muzyka.py <katalog na ogg> [nazwa]   (wymaga numpy, scipy i ffmpeg z libvorbis)"""
import os, re, subprocess, sys
import numpy as np
from scipy.signal import butter, fftconvolve, lfilter, sosfilt
SR = 44100; R = np.random.default_rng(7); PC = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}
CH = {'': (0, 4, 7), 'm': (0, 3, 7), 'maj7': (0, 4, 7, 11), 'm7': (0, 3, 7, 10), '6': (0, 4, 7, 9), 'm9': (0, 3, 7, 10, 14), 'add9': (0, 4, 7, 14), 'sus': (0, 5, 7), '7': (0, 4, 7, 10)}


def nuta(s): m = re.match(r'([A-G])(#|b)?(\d)', s); return PC[m[1]]+{'#': 1, 'b': -1, None: 0}[m[2]]+12*(int(m[3])+1)
def akord(s): m = re.match(r'([A-G])(#|b)?(.*)', s); r = PC[m[1]]+{'#': 1, 'b': -1, None: 0}[m[2]]; return r, [r+i for i in CH[m[3]]]
def hz(n): return 440*2**((n-69)/12)
def filtr(x, f, typ='low', n=2): return sosfilt(butter(n, f, typ, fs=SR, output='sos'), x, axis=0)


def pianino(n, d, v):
    """Miekkie pianino elektryczne: FM z szybko gasnacym blaskiem."""
    L = int((d+1.6)*SR); t = np.arange(L)/SR; f = hz(n); e = np.exp(-t*(1.1+f/900)); g = np.where(t > d, np.exp(-(t-d)*5), 1); bl = v*1.5*np.exp(-t*5)
    return (np.sin(2*np.pi*f*t+bl*np.sin(2*np.pi*f*t)+.25*v*np.exp(-t*18)*np.sin(2*np.pi*f*7*t))*.8+.2*np.sin(4*np.pi*f*t)*np.exp(-t*3))*e*g*np.minimum(1, t/.004)*v
def gitara(n, d, v):
    L = int((d+1.2)*SR); f = hz(n); N = int(SR/f); x = np.zeros(L); x[:N] = filtr(R.uniform(-1, 1, N), 2600+2600*v); a = np.zeros(N+2); a[0] = 1; g = .9985-.0012*min(1, f/900); a[N] = a[N+1] = -.5*g
    y = lfilter([1], a, x); y = np.interp(np.arange(L)*(N+.5)*f/SR, np.arange(L), y, right=0);     # dokladne strojenie
    t = np.arange(L)/SR; return (y-y.mean())*np.where(t > d, np.exp(-(t-d)*6), 1)*v*1.5
def dzwonek(n, d, v):
    L = int(2.8*SR); t = np.arange(L)/SR; f = hz(n); return sum(a*np.sin(2*np.pi*f*k*t)*np.exp(-t*q) for k, a, q in ((1, .62, 1.7), (2.0, .2, 2.8), (3.01, .12, 4.5), (5.4, .05, 9)))*np.minimum(1, t/.002)*v
def tlo(n, d, v):
    L = int((d+1.4)*SR); t = np.arange(L)/SR; f = hz(n); y = 0
    for c in (-.0022, 0, .0025):
        ph = 2*np.pi*f*(1+c)*t+R.uniform(0, 6); y = y+sum(np.sin(k*ph)/k**1.9 for k in range(1, 7))
    return y/3*np.minimum(1, t/.9)*np.where(t > d, np.maximum(0, 1-(t-d)/1.4), 1)*v
def bas(n, d, v):
    L = int((d+.25)*SR); t = np.arange(L)/SR; f = hz(n); return (np.sin(2*np.pi*f*t)+.28*np.sin(4*np.pi*f*t)*np.exp(-t*3))*np.exp(-t*.9)*np.minimum(1, t/.008)*np.where(t > d, np.exp(-(t-d)*25), 1)*v
def stopa(v): t = np.arange(int(.32*SR))/SR; return np.sin(2*np.pi*(46*t+9*(1-np.exp(-t*30))/3))*np.exp(-t*13)*v
def miotelka(v, d=.13): t = np.arange(int(d*3*SR))/SR; return filtr(filtr(R.normal(0, 1, len(t)), 1800, 'high'), 7000)*np.exp(-t/d*2.6)*np.minimum(1, t/.006)*v*.35
def shaker(v): t = np.arange(int(.09*SR))/SR; return filtr(R.normal(0, 1, len(t)), 6000, 'high')*np.sin(np.pi*t/.09)**2*v*.22


# akordy: jeden na takt; melodia: nuta:dlugosc w cwiercnutach, r = pauza; plan: (czesc, warstwy)
# warstwy: p tlo, a arpeggio, b bas, m melodia, o oktawa nizej w melodii, d perkusja, s szelest
U = {
 'dolina': dict(bpm=84, takt=4, arp=pianino, mel=pianino, A=('Cmaj7 Am7 Fmaj7 G6 Cmaj7 Em7 Fmaj7 Gsus', 'E5:1.5 G5:.5 A5:1 G5:1 E5:2 r:1 D5:.5 E5:.5 C5:1.5 D5:.5 E5:1 C5:1 D5:3 r:1 E5:1.5 G5:.5 C6:1 B5:1 G5:2 r:1 E5:.5 G5:.5 A5:1 G5:1 E5:1 C5:1 D5:3 r:1'),
   B=('Fmaj7 G6 Em7 Am7 Dm7 G6 Cmaj7 Cmaj7', 'A5:1 C6:1 A5:1 G5:1 B5:2 G5:1 r:1 G5:1 B5:1 G5:1 E5:1 A5:2 E5:1 r:1 F5:1 A5:1 F5:1 D5:1 G5:1.5 E5:.5 D5:1 B4:1 C5:3 r:1 r:4'), plan=(('A', 'pa'), ('A', 'pabm'), ('B', 'pabms'), ('A', 'pabmds'), ('B', 'pabmod'), ('A', 'pam'))),
 'w_teren': dict(bpm=98, takt=4, arp=gitara, mel=gitara, A=('G D Em7 Cadd9 G D Cadd9 D', 'B4:.5 D5:.5 G5:1 F#5:.5 G5:.5 D5:1 F#5:1.5 E5:.5 D5:2 G5:1 E5:.5 D5:.5 B4:2 E5:1 D5:1 r:2 B4:.5 D5:.5 G5:1 A5:.5 G5:.5 D5:1 A5:1.5 F#5:.5 D5:2 E5:.5 G5:.5 E5:1 C5:1 D5:1 D5:3 r:1'),
   B=('Em7 Cadd9 G D Em7 Cadd9 Am7 D', 'G5:1 B5:1 A5:.5 G5:.5 E5:1 G5:1.5 E5:.5 C5:2 D5:1 G5:1 B5:1 G5:1 A5:3 r:1 B5:1 G5:1 E5:1 G5:1 E5:1.5 D5:.5 C5:2 C5:.5 E5:.5 A5:1 G5:1 E5:1 F#5:2 D5:1 r:1'), plan=(('A', 'ab'), ('A', 'abms'), ('B', 'pabmds'), ('A', 'pabmds'), ('B', 'pabmods'), ('A', 'pabmds'), ('A', 'pam'))),
 'nocna_zmiana': dict(bpm=66, takt=4, arp=pianino, mel=pianino, A=('Am9 Fmaj7 Cmaj7 G6 Am9 Fmaj7 Dm7 Em7', 'E5:3 C5:1 A4:3 r:1 G4:2 C5:1 D5:1 B4:3 r:1 E5:3 G5:1 F5:2 E5:1 C5:1 D5:2 F5:1 D5:1 B4:3 r:1'),
   B=('Fmaj7 G6 Am7 Cmaj7 Fmaj7 G6 Am9 Am9', 'A5:2 G5:1 F5:1 D5:3 r:1 C5:1 E5:1 A5:2 G5:3 r:1 F5:2 E5:1 C5:1 D5:2 B4:1 G4:1 A4:4 r:4'), plan=(('A', 'p'), ('A', 'pbm'), ('B', 'pabm'), ('A', 'pabms'), ('A', 'pm'))),
 'pierwszy_snieg': dict(bpm=88, takt=3, arp=pianino, mel=dzwonek, A=('D Bm7 G A D F#m7 G A', 'F#5:1 A5:1 D6:1 B5:2 A5:1 G5:1 B5:1 D6:1 C#6:2 A5:1 F#5:1 A5:1 D6:1 C#6:2 A5:1 B5:1 A5:1 G5:1 E5:3'),
   B=('G A F#m7 Bm7 Em7 A D D', 'B5:2 D6:1 C#6:2 A5:1 A5:2 F#5:1 B5:2 F#5:1 G5:1 B5:1 E5:1 A5:2 G5:1 F#5:3 r:3'), plan=(('A', 'pa'), ('A', 'pam'), ('B', 'pabm'), ('A', 'pabms'), ('B', 'pabmo'), ('A', 'pabmo'), ('A', 'pm'))),
}
GL = {'p': .06, 'a': .20, 'b': .17, 'm': .46}


def zagraj(u):
    q = 60/u['bpm']; T = u['takt']; dl = len(u['plan'])*8*T*q+5; S = [np.zeros((int(dl*SR)+SR*4, 2)) for _ in range(2)]       # suche, poglos
    def daj(y, t, pan, mok):
        i = int(max(0, t)*SR); k = np.array([np.cos((pan+1)*np.pi/4), np.sin((pan+1)*np.pi/4)])*1.41; s = y[:, None]*k; e = min(i+len(s), len(S[0])); S[0][i:e] += s[:e-i]; S[1][i:e] += s[:e-i]*mok
    for c, (cz, w) in enumerate(u['plan']):
        ak, mel = u[cz][0].split(), u[cz][1].split(); t0 = c*8*T*q; hum = lambda: R.normal(0, .006); ost = c == len(u['plan'])-1
        for i, a in enumerate(ak):
            t = t0+i*T*q; r, N = akord(a); N = [n+12*4 if n+48 >= 52 else n+60 for n in N]; cicho = max(.35, 1-i*.08) if ost else 1
            if 'p' in w:
                for k, n in enumerate(N): daj(tlo(n, T*q, GL['p']*cicho), t, (-.6, .5, -.2, .7, 0)[k % 5], .7)
            if 'a' in w:
                G = sorted(n+12 if n < 58 else n for n in N); wz = [0, 2, 1, 3, 2, 1, 3, 2] if T == 4 else [0, 1, 2, 3, 2, 1]; G += [G[0]+12]
                for k, j in enumerate(wz):
                    if u['bpm'] < 70 and k % 2: continue
                    daj(u['arp'](G[j % len(G)], q*.9, GL['a']*cicho*(1.1 if k == 0 else .8+R.uniform(-.1, .1))), t+k*q/2+hum(), -.35+.12*j, .4)
            if 'b' in w:
                n = r+36 if r+36 >= 40 else r+48; daj(bas(n, q*(T-1.2), GL['b']), t, 0, .05)
                if T == 4 and 'd' in w: daj(bas(n+(7 if n < 45 else -5), q*.8, GL['b']*.7), t+3*q, 0, .05)
            if 'd' in w:
                for b in (0, 2.5) if u['bpm'] > 90 else (0, 2): daj(stopa(.42), t+b*q, 0, .04)
                for b in (1, 3): daj(miotelka(.5), t+b*q+hum(), .12, .25)
            if 's' in w:
                for k in range(T*2): daj(shaker(.45 if k % 2 else .28), t+k*q/2+hum(), .4, .15)
        if 'm' in w:
            t = t0
            for x in mel:
                n, d = x.split(':'); d = float(d)
                if n != 'r':
                    v = GL['m']*(.8+.2*(((t-t0)/q) % T < .01))*R.uniform(.92, 1.05)*(1 if u['mel'] is not dzwonek else .6); daj(u['mel'](nuta(n), d*q*.95, v), t+hum(), .15, .5)
                    if 'o' in w: daj(pianino(nuta(n)-12, d*q*.95, v*.45), t+hum(), -.25, .5)
                t += d*q
    ir = R.normal(0, 1, (int(2.2*SR), 2))*np.exp(-np.arange(int(2.2*SR))/SR*2.9)[:, None]; ir = filtr(filtr(ir, 3800), 250, 'high'); ir /= np.sqrt((ir**2).sum(0))
    x = S[0]+.55*np.stack([fftconvolve(S[1][:, k], ir[:, k])[:len(S[1])] for k in (0, 1)], 1); x = filtr(filtr(x, 45, 'high'), 13000); n = int(dl*SR); x = x[:n]; x[-4*SR:] *= np.linspace(1, 0, 4*SR)[:, None]**1.5
    rms = np.sqrt((x**2).mean()); x = np.tanh(x*(.095/rms)*1.05)/1.05; return x


if __name__ == '__main__':
    os.makedirs(sys.argv[1], exist_ok=True)
    for k, u in U.items():
        for cz in 'AB': assert abs(sum(float(x.split(':')[1]) for x in u[cz][1].split())-8*u['takt']) < 1e-6 and len(u[cz][0].split()) == 8, (k, cz)
        if len(sys.argv) > 2 and k != sys.argv[2]: continue
        R = np.random.default_rng(7); x = zagraj(u); p = subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'f32le', '-ar', str(SR), '-ac', '2', '-i', '-', '-c:a', 'libvorbis', '-q:a', '4', f'{sys.argv[1]}/{k}.ogg'], input=x.astype('<f4').tobytes(), check=True)
        print(k, '%.0f s' % (len(x)/SR), 'szczyt %.2f' % abs(x).max(), 'rms %.3f' % np.sqrt((x**2).mean()), os.path.getsize(f'{sys.argv[1]}/{k}.ogg')//1024, 'KB', flush=True)
