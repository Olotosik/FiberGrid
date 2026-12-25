from orto import *
import json,gzip,sys
from shapely.geometry import Polygon,Point,box
from shapely.strtree import STRtree
def rd(cx,cy):
    try:return json.loads(gzip.open(f'/home/claude/raw/chunks_base/{cx}_{cy}.bin').read())
    except FileNotFoundError:return None
def pts(a):return np.array(a,float).reshape(-1,2)/10
def chunkset(x0,y0,x1,y1):
    return [d for cx in range(int(x0//512),int(x1//512)+1) for cy in range(int(y0//512),int(y1//512)+1) if (d:=rd(cx,cy))]
RW=[9,8,7,5.6,3.6,2.6,3.2]
def fill(m,p,x0,y0,px,v=255):cv2.fillPoly(m,[np.round((p-[x0,y0])/px*16).astype(np.int32)],v,shift=4)
def paving(x0,y0,s,px=.25,m=12):
    """Maska utwardzonych miejsc przy domach. m: margines."""
    X,Y,S=x0-m,y0-m,s+2*m;a,ok=area(X,Y,S,S,px);D=chunkset(X-40,Y-40,X+S+40,Y+S+40)
    a_=cv2.bilateralFilter(a,5,30,3);f=a_.astype(np.float32);R,G,B=f[...,0],f[...,1],f[...,2];su=f.sum(2)+1
    exg=(2*G-R-B)/su;lum=su/3;rb=(R-B)/su
    hard=((exg<.028)&(lum>112)&(rb<.062)).astype(np.uint8)*255
    bl=np.zeros(hard.shape,np.uint8);near=bl.copy();rd_=bl.copy();fld=bl.copy()
    for d in D:
        for b in d['b']:
            fill(bl,pts(b[4]),X,Y,px)
            if b[1]>=0:fill(near,pts(b[4]),X,Y,px)
        for r in d['r']:
            if r[0]<=5:cv2.polylines(rd_,[np.round((pts(r[1])-[X,Y])/px*16).astype(np.int32)],False,255,int(round((RW[r[0]]+1.6)/px)),shift=4)
    near=(cv2.distanceTransform(255-near,cv2.DIST_L2,5)*px<26)
    wall=cv2.dilate(bl,np.ones((5,5),np.uint8))
    h=hard.copy();h[wall>0]=0;h[~near]=0;h[~ok]=0
    k=cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(7,7));h=cv2.morphologyEx(h,cv2.MORPH_OPEN,k)
    j=cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(11,11));h2=cv2.morphologyEx(cv2.bitwise_or(h,cv2.bitwise_and(wall,255*near.astype(np.uint8))),cv2.MORPH_CLOSE,j);h2=cv2.morphologyEx(h2,cv2.MORPH_OPEN,k)
    h2[rd_>0]=0;h2[bl>0]=0;h2=cv2.morphologyEx(h2,cv2.MORPH_OPEN,k)
    return a,h2,rd_,bl,X,Y,f
if __name__=='__main__':
    x0,y0,s=map(float,sys.argv[1:4]);a,h,r,b,X,Y,_=paving(x0,y0,s)
    o=a.copy();c,_=cv2.findContours(h,cv2.RETR_LIST,cv2.CHAIN_APPROX_NONE);cv2.drawContours(o,c,-1,(255,0,0),1);c,_=cv2.findContours(b,cv2.RETR_LIST,cv2.CHAIN_APPROX_NONE);cv2.drawContours(o,c,-1,(0,60,255),1)
    cv2.imwrite('/tmp/pv.jpg',cv2.resize(o,None,fx=1.3,fy=1.3)[...,::-1])
