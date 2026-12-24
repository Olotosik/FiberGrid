import json,sys,os,numpy as np,shapely,glob
sys.argv=['x'];os.chdir('/home/claude/fibergrid')
src=open('tools/art/jaslo/ksztalty.py').read().split("N=40;S=0.75")[0];exec(src)
OUT='/home/claude/out/jaslo/FiberGrid-Jaslo/dane'
for f in glob.glob(OUT+'/*'):os.remove(f)
it=[]
for k,b in D.items():
    r=reg(b)
    if r<5:continue
    b=dict(b);b['r']=r
    if 'grid' in b:
        g=dict(b['grid']);p=shapely.Polygon(g['poly']);p=p if p.exterior.is_ccw else p.reverse()
        if not p.is_valid or p.geom_type!='Polygon':
            p=p.buffer(0);p=max(p.geoms,key=lambda q:q.area) if p.geom_type!='Polygon' else p;p=p if p.exterior.is_ccw else p.reverse()
        g['poly']=[[round(x,2),round(y,2)] for x,y in list(p.exterior.coords)[:-1]]
        o=p.buffer(.12 if b['kind'] in(2,3) else .42,join_style='mitre');xs=[g['x']+(i+.5)*.25 for i in range(g['nx'])];ys=[g['y']+(j+.5)*.25 for j in range(g['ny'])]
        X,Y=np.meshgrid(xs,ys);g['on']=''.join('1' if q else '0' for q in shapely.contains_xy(o,X.ravel(),Y.ravel()));b['grid']=g
    it.append((b['kind']<0,{6:0,7:1,5:2,8:3}[r],k,b))
it.sort(key=lambda t:(t[0],t[1]))
print(len(it),sum(not t[0] for t in it))
n=0
for s in range(0,len(it),120):
    json.dump({k:b for _,_,k,b in it[s:s+120]},open(f'{OUT}/{n:03d}.json','w'),separators=(',',':'));n+=1
print('paczek',n)
