#!/usr/bin/env python3
"""Glowna linia kolejowa z OSM: przebieg, stacje i przejazdy przez drogi. Uzycie: rail.py <osm.pkl> <data/map>
Wynik rail.bin (JSON gzip): {p: [x, y dm...], s: [[metry od zachodu, nazwa]], c: [[krawedz drogi, metry na drodze, metry na torze]]}."""
import gzip, json, math, os, pickle, sys
import networkx as nx
from shapely.geometry import LineString, Point
from shapely.strtree import STRtree
KX = 111320*math.cos(math.radians(49.7425)); KY = 111226
N, W, R = pickle.load(open(sys.argv[1], "rb")); OUT = sys.argv[2]
xy = lambda i: ((N[i][0]-21.30)*KX, (49.77-N[i][1])*KY)
G = nx.Graph()
for n, t in W.values():
    if t.get("railway") == "rail" and t.get("usage") == "main":
        for a, b in zip(n, n[1:]):
            if a in N and b in N: G.add_edge(a, b, w=math.dist(xy(a), xy(b)))
ends = [i for i in G if G.degree(i) == 1 and nx.has_path(G, i, "3195844492" if "3195844492" in G else 3195844492)]
a, b = min(ends, key=lambda i: xy(i)[0]), max(ends, key=lambda i: xy(i)[0])
L = LineString([xy(i) for i in nx.shortest_path(G, a, b, "w")]).simplify(.15)
w = json.loads(gzip.open(f"{OUT}/world.bin").read()); WX = w["size"][0]/10
# Kawalek za krawedzia mapy, zeby pociag wjezdzal i wyjezdzal plynnie.
c = [p for p in L.coords if -400 < p[0] < WX+400]; L = LineString(c)
st = sorted([round(L.project(Point(xy(i))), 1), v[2]["name"]] for i, v in N.items() if len(v) > 2 and v[2] and v[2].get("railway") == "station" and L.distance(Point(xy(i))) < 90 and 0 < xy(i)[0] < WX)
cr = []
for k, e in enumerate(json.loads(gzip.open(f"{OUT}/roads.bin").read())["e"]):
    q = LineString([(e[6][i]/10, e[6][i+1]/10) for i in range(0, len(e[6]), 2)])
    if e[2] <= 5 and q.intersects(L):
        g = q.intersection(L)
        for p in getattr(g, "geoms", [g]):
            if p.geom_type == "Point": cr.append([k, round(q.project(p), 1), round(L.project(p), 1)])
open(f"{OUT}/rail.bin", "wb").write(gzip.compress(json.dumps({"p": [round(v*10) for p in L.coords for v in p], "s": st, "c": cr}, ensure_ascii=False, separators=(",", ":")).encode(), 9, mtime=0))
print("km", round(L.length/1000, 1), "punktow", len(L.coords), st, "przejazdow", len(cr))
