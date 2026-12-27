"""Choinka na rynek: swierk z bombkami, gwiazda i prezentami. Lampki rysuje gra (view/holidays.gd), bo swieca noca.
Uzycie w katalogu z domy2.py: PX=14 python3 choinka.py -> dom/choinka.png"""
import os
HERE = os.path.dirname(os.path.abspath(__file__)); _k = open(os.path.join(HERE, 'domy2.py'), encoding='utf8').read(); exec(_k[:_k.rindex("if __name__=='__main__'")])
import json
SK, SH = 1.75, 1.22; HC = 10.2*SH; RK = 2.0*SK
_dr = build
def build(b, kind, floors, seed):
    g = drzewo('swierk', 0, 'zima'); g.e.scale = (SK, SK, SH); d = G('dom'); R = random.Random(5); kol = [('b_cz', 'd3222a'), ('b_zl', 'eab42e'), ('b_ni', '2f7fd6'), ('b_sr', 'dfe6ee')]
    for i in range(130):
        t = (i+.5)/130; z = 1.5+(HC-2.4)*(1-(1-t)**.75); r = RK*(1-z/HC)*.98+.12; a = i*2.39996; m = mat(*kol[i % 4], .22, .35); d.ico((r*math.cos(a), r*math.sin(a), z), .2+.05*(i % 3), m, 2)
    zl = mat('gwiazda', 'ffd23f', .3, .3, 1.2); v = []
    for y in (-.12, .12):
        for i in range(10): r = .95 if i % 2 == 0 else .4; a = math.pi/2+i*math.pi/5; u = r*math.cos(a); v.append((u*.7071, u*.7071*1+y, HC+.75+r*math.sin(a)))
    d.mesh(v, [tuple(range(10)), tuple(range(10, 20))]+[(i, (i+1) % 10, 10+(i+1) % 10, 10+i) for i in range(10)], zl)
    d.box(0, 0, 0, 3.0, 3.0, .45, mat('podest', '8a5a38', .8), .05); w = mat('wst', 'f2d15c', .4)
    for x, y, s, c in ((2.4, -1.6, 1.1, 'c62f3a'), (1.2, -2.5, .85, '2f7fd6'), (2.9, .1, .8, '3fa35a'), (-.4, -2.7, 1.0, 'e7b13a')):
        d.box(x, y, 0, s, s, s*.8, mat('p'+c, c, .5), .03); d.box(x, y, 0, s*1.02, .16, s*.82, w); d.box(x, y, 0, .16, s*1.02, s*.82, w)
    g.e.parent = d.e; return d
def need(b, zoom): return 40
if __name__ == '__main__':
    json.dump({'choinka': {'o': [0, 0], 'a': 0, 'kind': -1, 'floors': 1, 'h': 15, 'parts': [[0, 0, 4, 4, 'flat', [1], 0]], 'extra': [], 'dorm': 0, 'miejsce': 'x'}}, open(HERE+'/ch.json', 'w')); sys.argv = ['x', HERE+'/ch.json']
    exec('if True:\n'+_glowny[_glowny.index('\n')+1:])
