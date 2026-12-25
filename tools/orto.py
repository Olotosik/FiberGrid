import rasterio,glob,math,cv2,numpy as np
from pyproj import Transformer
from rasterio.warp import reproject,Resampling
from rasterio.transform import from_origin
KX=111320*math.cos(math.radians(49.7425));KY=111226
_t=Transformer.from_crs(4326,2180,always_xy=True)
sheets=[rasterio.open(p) for p in sorted(glob.glob('/mnt/user-data/uploads/Downloads/*.tif')+glob.glob('/home/claude/raw/tif/*.tif'))]
def g2p(x,y):return _t.transform(21.30+np.asarray(x)/KX,49.77-np.asarray(y)/KY)
def area(x0,y0,w,h,px=.25):
    """Wycinek w ukladzie gry (x na wschod, y na poludnie), px metrow na piksel. Zwraca RGB i maske pokrycia."""
    W,H=int(w/px),int(h/px);gx=np.linspace(0,W-1,max(2,W//64+2));gy=np.linspace(0,H-1,max(2,H//64+2))
    X,Y=np.meshgrid(gx,gy);E,N=g2p(x0+(X+.5)*px,y0+(Y+.5)*px)
    big=lambda a:cv2.remap(a.astype(np.float64).astype(np.float32),*np.meshgrid(np.linspace(0,len(gx)-1,W,dtype=np.float32),np.linspace(0,len(gy)-1,H,dtype=np.float32)),cv2.INTER_LINEAR)
    e0,n0=E.mean(),N.mean();E,N=big(E-e0),big(N-n0);out=np.zeros((H,W,3),np.uint8);ok=np.zeros((H,W),bool)
    for r in sheets:
        b=r.bounds;l=max(b.left,e0+E.min()-2);rr=min(b.right,e0+E.max()+2);bo=max(b.bottom,n0+N.min()-2);t=min(b.top,n0+N.max()+2)
        if l>=rr or bo>=t:continue
        c0,c1=int((l-b.left)*4),int((rr-b.left)*4);r0,r1=int((b.top-t)*4),int((b.top-bo)*4)
        a=np.transpose(r.read([1,2,3],window=((r0,r1),(c0,c1))),(1,2,0))
        if a.size==0:continue
        mx=((E+(e0-b.left))*4-c0).astype(np.float32);my=((b.top-n0-N)*4-r0).astype(np.float32)
        q=cv2.remap(np.ascontiguousarray(a),mx,my,cv2.INTER_LINEAR);i=(mx>1)&(my>1)&(mx<a.shape[1]-2)&(my<a.shape[0]-2)&(q.sum(2)>0)&~ok
        out[i]=q[i];ok|=i
    return out,ok
