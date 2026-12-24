import json,math,numpy as np,gzip,re,collections,sys
src=open('tools/read_roofs.py').read().split('\ndef details')[0]
exec(src)
D=json.load(open('/home/claude/raw/roofs_jaslo.json'))
C={r[0]:(r[1]/10,r[2]/10,r[5]) for r in json.loads(gzip.open('data/map/clients.bin').read())}
W=json.loads(gzip.open('data/map/world.bin').read())
from shapely.geometry import Polygon,Point
R=[[Polygon([(q[i]/10,q[i+1]/10) for i in range(0,len(q),2)]).buffer(0) for q in r['polys']] for r in W['regions']]
def reg(b):
    p=Point(b['o'])
    for i,P in enumerate(R):
        if any(q.contains(p) for q in P):return i
    return -1
N=40;S=0.75
gx,gy=np.meshgrid((np.arange(N)-N/2+.5)*S,(np.arange(N)-N/2+.5)*S)
def desc(b):
    ca,sa=math.cos(b['a']),math.sin(b['a'])
    u=gx*ca+gy*sa;v=-gx*sa+gy*ca       # swiat -> uklad budynku
    if 'grid' in b:
        g=b['grid'];i=((u-g['x'])/.25).astype(int);j=((v-g['y'])/.25).astype(int)
        ok=(i>=0)&(j>=0)&(i<g['nx'])&(j<g['ny']);z=np.zeros(u.shape)
        Z=np.array(g['z']).reshape(g['ny'],g['nx'])/100
        z[ok]=Z[j[ok],i[ok]];ins=contains_xy(Polygon(g['poly']).buffer(0),u,v);return np.where(ins,z,0)
    z=surface(u.ravel(),v.ravel(),b['parts']).reshape(u.shape);return np.maximum(z,0)
K=[];X=[];meta=[]
reach=lambda b:max(math.hypot(x,y) for x,y in b['grid']['poly']) if 'grid' in b else max(math.hypot(abs(q[0])+q[2],abs(q[1])+q[3]) for q in b['parts'])
big=0;cnt=collections.Counter()
for k,b in D.items():
    r=reg(b)
    if r<5:continue
    cnt[(r,b['kind'])]+=1
    K.append(k);meta.append((r,b['kind'],b['floors'],reach(b)));X.append(desc(b).astype(np.float32))
print('Jaslo z pomiarem',len(K));
for r in range(5,9):print(W['regions'][r]['name'],{k:v for (q,k),v in sorted(cnt.items()) if q==r},sum(v for (q,k),v in cnt.items() if q==r))
np.savez('/tmp/desc.npz',X=np.array(X),K=np.array(K),m=np.array(meta))
