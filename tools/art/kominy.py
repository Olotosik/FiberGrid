#!/usr/bin/env python3
"""Dopisuje polozenie kominow do gotowych plikow data/art/near (bez ponownego pakowania obrazkow). Uzycie: kominy.py <domy.json> <near>
Wpis domu dostaje na koncu przesuniecie wylotu komina na ekranie wzgledem srodka domu [.., ex, ey]. Liczone tak samo jak w tools/art/jaslo/domy.py."""
import json, math, os, random, struct, sys
SRC = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "jaslo/domy.py")).read()
ns = {"math": math}; exec(SRC[SRC.index("def height("):SRC.index("def faces(")], ns); height = ns["height"]
D = json.load(open(sys.argv[1])); NEAR = sys.argv[2]


def chimney(i, b):
    if b["kind"] != 0 or "miejsce" in b or "grid" in b: return None
    P = [(*q[:6], height(q[4], q[5], q[2], q[3])) for q in b["parts"]]
    rf = lambda x, y: max([q[6](x-q[0], y-q[1]) for q in P if abs(x-q[0]) <= q[2] and abs(y-q[1]) <= q[3]] or [0])
    best = None
    for d in b.get("extra", []):
        if d[0] == "k" and d[3]-rf(d[1], d[2]) <= 3 and (best is None or d[3] > best[2]): best = (d[1], d[2], max(d[3], rf(d[1], d[2])+.2)+.15)
    if best is None:
        q = max(P, key=lambda q: q[2]*q[3])
        if q[4] == "flat": return None
        R = random.Random(int(i)); al = q[2] >= q[3]; x, y = q[0]+(q[2]*.45*R.choice((-1, 1)) if al else .5), q[1]+(.5 if al else q[3]*.45*R.choice((-1, 1))); best = (x, y, rf(x, y)+1.45)
    x, y, z = best; c, s = math.cos(b["a"]), math.sin(b["a"]); u, v = x*c-y*s, x*s+y*c
    return round((u-v)*.8660254, 2), round((u+v)*.5-z, 2)


n = 0
for f in os.listdir(NEAR):
    raw = open(f"{NEAR}/{f}", "rb").read(); k = struct.unpack("<I", raw[:4])[0]; j = json.loads(raw[4:4+k])
    for i, e in j["s"].items():
        del e[9:]; c = chimney(i, D[i]) if i in D else None
        if c: e += c; n += 1
    h = json.dumps(j, separators=(",", ":")).encode(); open(f"{NEAR}/{f}", "wb").write(struct.pack("<I", len(h))+h+raw[4+k:])
print("kominy", n)
