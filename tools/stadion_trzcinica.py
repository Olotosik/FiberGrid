#!/usr/bin/env python3
"""Stadion przy szkole w Trzcinicy: murawa w srodku biezni, bez blednego podworka na luku. Uzycie: stadion_trzcinica.py <kafle>"""
import gzip, json, sys
f = sys.argv[1]+'/13_7.bin'; d = json.loads(gzip.open(f).read()); M = [8, [69297, 39240, 70314, 39536, 70143, 40160, 69126, 39861]]
d['a'] = [a for a in d['a'] if a != M]+[M]
sr = lambda v: (sum(v[1::2])/(len(v)//2), sum(v[2::2])/(len(v)//2))
d['v'] = [v for v in d['v'] if not (v[0] == 2 and abs(sr(v)[0]-69000) < 60 and abs(sr(v)[1]-39360) < 60)]
open(f, 'wb').write(gzip.compress(json.dumps(d, separators=(',', ':'), ensure_ascii=False).encode(), 9, mtime=0)); print(len(d['a']), len(d['v']))
