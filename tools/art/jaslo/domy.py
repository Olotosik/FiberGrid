"""Buduje i renderuje prawdziwe domy z roofs3d.json: jeden obrazek na budynek. Uzycie: domy.py <roofs3d.json> <katalog> [numery...]"""
import sys,os,json,math,random;sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from models import *
PX=8
def reset():
    # Czysci scene bez resetu ustawien, zeby karta graficzna zostala wybrana.
    d=bpy.data
    for c in(d.objects,d.meshes,d.materials,d.lights,d.cameras,d.worlds,d.node_groups):
        for x in list(c):
            try:c.remove(x)
            except Exception:pass
    M.clear()
def dachowka():
    """Neutralny szary dach z rzedami dachowek liczonymi z wysokosci. Kolor naklada gra."""
    if 'dach' in M:return M['dach']
    m=mat('dach','c4c4c4',.7,0,0,.1,1.6);nt=m.node_tree;b=nt.nodes['Principled BSDF'];src=b.inputs['Base Color'].links[0].from_socket
    co=nt.nodes.new('ShaderNodeTexCoord');se=nt.nodes.new('ShaderNodeSeparateXYZ');nt.links.new(co.outputs['Object'],se.inputs[0])
    mu=nt.nodes.new('ShaderNodeMath');mu.operation='MULTIPLY';mu.inputs[1].default_value=1/.24;nt.links.new(se.outputs['Z'],mu.inputs[0])
    fr=nt.nodes.new('ShaderNodeMath');fr.operation='FRACT';nt.links.new(mu.outputs[0],fr.inputs[0])
    rp=nt.nodes.new('ShaderNodeValToRGB');rp.color_ramp.elements[0].position=.0;rp.color_ramp.elements[0].color=(.6,.6,.6,1);rp.color_ramp.elements[1].position=.3;rp.color_ramp.elements[1].color=(1,1,1,1);nt.links.new(fr.outputs[0],rp.inputs[0])
    mx=nt.nodes.new('ShaderNodeMix');mx.data_type='RGBA';mx.blend_type='MULTIPLY';mx.inputs['Factor'].default_value=1
    nt.links.new(src,mx.inputs[6]);nt.links.new(rp.outputs[0],mx.inputs[7]);nt.links.new(mx.outputs[2],b.inputs['Base Color']);return m
def height(n,p,a,b):
    s=min(a,b)
    def f(u,v):
        U,V=abs(u)/a,abs(v)/b
        if n=='flat':return p[0]
        if n in('gx','gy'):
            t,h=(v,b) if n=='gx' else (u,a);c=p[3];return p[0]-(p[0]-p[1])*(c-t)/(h+c) if t<c else p[0]-(p[0]-p[2])*(t-c)/(h-c)
        if n=='sx':return p[0]*(1+u/a)/2+p[1]*(1-u/a)/2
        if n=='sy':return p[0]*(1+v/b)/2+p[1]*(1-v/b)/2
        if n=='hip':
            x,y=(a-abs(u),b-abs(v)) if a>=b else (b-abs(v),a-abs(u));d=min(x/p[2],y/s,1);return p[1]+(p[0]-p[1])*d
        if n=='half':
            e=min(1-V,.5+(a-abs(u))/s*.5) if a>=b else min(1-U,.5+(b-abs(v))/s*.5);return p[1]+(p[0]-p[1])*e
        T=V if n=='mx' else U;k=.62
        return p[0]+(p[1]-p[0])*T/k if T<k else p[1]+(p[2]-p[1])*(T-k)/(1-k)
    return f
def faces(n,a,b,o,c=0):
    """Polacie jako wielokaty w rzucie, z okapem o."""
    A,B=a+o,b+o;s=min(a,b)
    if n in('flat','sx','sy'):return[[(-A,-B),(A,-B),(A,B),(-A,B)]]
    if n=='gx':return[[(-A,c),(A,c),(A,B),(-A,B)],[(A,c),(-A,c),(-A,-B),(A,-B)]]
    if n=='gy':return[[(c,-B),(c,B),(-A,B),(-A,-B)],[(c,B),(c,-B),(A,-B),(A,B)]]
    if n=='mx':
        k=.62*b;return[[(-A,s0*x0),(A,s0*x0),(A,s0*x1),(-A,s0*x1)] for s0 in(-1,1) for x0,x1 in((0,k),(k,B))]
    if n=='my':
        k=.62*a;return[[(s0*x0,-B),(s0*x0,B),(s0*x1,B),(s0*x1,-B)] for s0 in(-1,1) for x0,x1 in((0,k),(k,A))]
    if n=='hip':
        if a>=b:
            r=a-c;A=a+o*c/s;return[[(-r,0),(r,0),(A,B),(-A,B)],[(r,0),(-r,0),(-A,-B),(A,-B)],[(r,0),(A,-B),(A,B)],[(-r,0),(-A,B),(-A,-B)]]
        r=b-c;B=b+o*c/s;return[[(0,-r),(0,r),(-A,B),(-A,-B)],[(0,r),(0,-r),(A,-B),(A,B)],[(0,r),(A,B),(-A,B)],[(0,-r),(-A,-B),(A,-B)]]
    if a>=b:
        r=a-s;h=b*(.5+.5*o/s);return[[(-r,0),(r,0),(A,h),(A,B),(-A,B),(-A,h)],[(r,0),(-r,0),(-A,-h),(-A,-B),(A,-B),(A,-h)],[(r,0),(A,-h),(A,h)],[(-r,0),(-A,h),(-A,-h)]]
    r=b-s;h=a*(.5+.5*o/s);return[[(0,-r),(0,r),(-h,B),(-A,B),(-A,-B),(-h,-B)],[(0,r),(0,-r),(h,-B),(A,-B),(A,B),(h,B)],[(0,r),(h,B),(-h,B)],[(0,-r),(-h,-B),(h,-B)]]
def build(b,kind,floors,seed):
    if b.get('miejsce'):
        import miejsca;return getattr(miejsca,b['miejsce'])(b,globals())
    g=G('dom');R=random.Random(seed);a=b['a'];ca,sa=math.cos(a),math.sin(a)
    W=lambda x,y,z:(x*ca-y*sa,-(x*sa+y*ca),z)      # uklad budynku -> Blender (y gry w dol)
    house_=kind in(0,1);wood=kind==-2
    wall=mat('tynkd','a9825c',.9,0,0,.18,2.5,.4) if wood else mat('tynks','cfcac0',.85,0,0,.06,3,.1) if kind in(-1,-3) else mat('panel','dfe6ea',.5,0,0,.03,3) if kind in(2,3) else mat('tynk','e6e2da',.85,0,0,.03,3,.1)
    ro=dachowka();pap=mat('papa','7c8288',.8,0,0,.08,2);pl=mat('cokol','a39a8c',.9,0,0,.14,5,.3);fr=mat('rama','f7f7f2',.5);gl=mat('szyba','3f6784',.12,.1);dw=mat('drewno','7a4b2c',.6,0,0,.15,4);br=mat('cegla','a8583f',.85,0,0,.14,7,.2);gate=mat('brama','8a9299',.5,.2);wh=mat('biel','fbfaf4',.5);dk=mat('deska','6e4c30',.85,0,0,.2,4,.4)
    P=[(cx,cy,ha,hb,n,p,height(n,p,ha,hb)) for cx,cy,ha,hb,n,p,_ in b['parts']];ND=len(P)-b.get('dorm',0)   # od ND: lukarny
    def solid(poly,f,cx,cy,z0,m,lift=0):
        k=len(poly);v=[W(cx+u,cy+w,z0 if z0 is not None else f(u,w)-.16) for u,w in poly]+[W(cx+u,cy+w,f(u,w)+lift) for u,w in poly]
        g.mesh(v,[tuple(range(k)),tuple(range(k,2*k))]+[(i,(i+1)%k,k+(i+1)%k,k+i) for i in range(k)],m)
    def quad(c,t,n,w,h,d,z,m):
        """Plytka na scianie: srodek c, kierunek t, normalna n."""
        q=[(c[0]+t[0]*s*w/2+n[0]*e,c[1]+t[1]*s*w/2+n[1]*e) for s,e in((-1,-.05),(1,-.05),(1,d),(-1,d))]
        g.mesh([W(x,y,z) for x,y in q]+[W(x,y,z+h) for x,y in q],[(0,1,2,3),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],m)
    seen=[];gr=b.get('grid');inside=lambda x,y,j:any(k!=j and abs(x-q[0])<q[2]-.05 and abs(y-q[1])<q[3]-.05 for k,q in enumerate(P[:ND]))
    def look(t,nn):return (nn[0]*ca-nn[1]*sa)+(nn[0]*sa+nn[1]*ca)
    if gr:
        nx,ny,st=gr['nx'],gr['ny'],.25;zz=gr['z']
        def hz(x,y):
            i=min(nx-1,max(0,int((x-gr['x'])/st)));j=min(ny-1,max(0,int((y-gr['y'])/st)));return zz[j*nx+i]/100
        xs=[gr['x']+(i+.5)*st for i in range(nx)];ys=[gr['y']+(j+.5)*st for j in range(ny)]
        XX=[x for y in ys for x in xs];YY=[y for y in ys for x in xs];on=[c=='1' for c in gr['on']]
        flat=max(abs(zz[j*nx+i]-zz[j*nx+i+1]) for j in range(ny) for i in range(nx-1) if on[j*nx+i] and on[j*nx+i+1])<12 if sum(on)>4 else False
        idx={};v=[];fs=[]
        for j in range(ny-1):
            for i in range(nx-1):
                q=[j*nx+i,j*nx+i+1,(j+1)*nx+i+1,(j+1)*nx+i]
                if all(on[k] for k in q):
                    for k in q:
                        if k not in idx:idx[k]=len(v);v.append(W(XX[k],YY[k],zz[k]/100+.06))
                    fs.append(tuple(idx[k] for k in q))
        if fs:
            o=g.mesh(v,fs,pap if flat else ro);m_=o.modifiers.new('s','SOLIDIFY');m_.thickness=.2
            if o.data.polygons[0].normal.z<0:o.data.flip_normals()
            m_.offset=-1
        c=gr['poly']+gr['poly'][:1]
        for (ax,ay),(bx,by) in zip(c,c[1:]):
            L=math.dist((ax,ay),(bx,by))/2
            if L<.15:continue
            t=((bx-ax)/2/L,(by-ay)/2/L);nn=(t[1],-t[0]);m=max(1,int(2*L/.25));v=[];mx_=((ax+bx)/2,(ay+by)/2)
            for k in range(m+1):
                x,y=ax+(bx-ax)*k/m,ay+(by-ay)*k/m;v+=[W(x,y,0),W(x,y,hz(x-nn[0]*.2,y-nn[1]*.2)-.02)]
            g.mesh(v,[(2*k,2*k+2,2*k+3,2*k+1) for k in range(m)],wall);quad(mx_,t,nn,2*L+.12,.5,.08,0,pl)
            if look(t,nn)>.15:seen.append((L,-1,t,nn,mx_,look(t,nn)))
        P=[]
    for i,(cx,cy,ha,hb,n,p,f) in enumerate(P):
        rc=p[3] if n in('gx','gy') else p[2] if n=='hip' else 0
        for q in faces(n,ha,hb,0,rc):solid(q,f,cx,cy,0,wall,-.05)
        flat=n=='flat' or n[0]=='s' and abs(p[0]-p[1])<1.0;ov=.12 if n=='flat' else .22 if i>=ND else .3 if kind in(-1,-3,2,3) else .5
        if n=='flat':
            solid([(-ha-.1,-hb-.1),(ha+.1,-hb-.1),(ha+.1,hb+.1),(-ha-.1,hb+.1)],f,cx,cy,None,pap if min(ha,hb)>1.5 else ro,.06)
            for x,y,w,h in((0,-hb,ha,.13),(0,hb,ha,.13),(-ha,0,.13,hb),(ha,0,.13,hb)):
                q=[(x-w,y-h),(x+w,y-h),(x+w,y+h),(x-w,y+h)];v=[W(cx+u,cy+t,p[0]-.1) for u,t in q]+[W(cx+u,cy+t,p[0]+.32) for u,t in q]
                g.mesh(v,[(0,1,2,3),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],wall)
        else:
            for q in faces(n,ha,hb,ov,rc):solid(q,f,cx,cy,None,ro,.08)
        if i<ND:
         base=[(-ha-.08,-hb-.08),(ha+.08,-hb-.08),(ha+.08,hb+.08),(-ha-.08,hb+.08)]
         solid(base,lambda u,v:.5,cx,cy,0,pl)
        if n in('gx','gy','hip','half','mx','my'):      # gasior
            r=ha if n in('gx','mx') else hb if n in('gy','my') else max(ha,hb)-(p[2] if n=='hip' else min(ha,hb));al=(1,0) if n in('gx','mx') or n in('hip','half') and ha>=hb else (0,1)
            e=ov if n[0] in'gm' else 0;z=p[0]+.1
            if r+e>.3:quad((cx+(rc if n=='gy' else 0),cy+(rc if n=='gx' else 0)),al,(-al[1],al[0]),2*(r+e),.17,.1,z-.03,ro)
        for t,nn,L,D in(((1,0),(0,-1),ha,hb),((1,0),(0,1),ha,hb),((0,1),(-1,0),hb,ha),((0,1),(1,0),hb,ha)):
            wx,wy=nn[0]*ca-nn[1]*sa,nn[0]*sa+nn[1]*ca
            if wx+wy>.15:
                if i<ND:seen.append((L,i,t,nn,D,wx+wy));continue
                e=(cx+nn[0]*D,cy+nn[1]*D);un=max([q[6](e[0]+nn[0]*.1-q[0],e[1]+nn[1]*.1-q[1]) for q in P[:ND] if abs(e[0]+nn[0]*.1-q[0])<=q[2] and abs(e[1]+nn[1]*.1-q[1])<=q[3]] or [0]);tp=f(nn[0]*D,nn[1]*D)-.25
                if tp-max(un,1)>.75 and L>.6 and kind in(0,1,4):
                    h_=min(1.25,tp-max(un,1)-.12);m_=max(1,int(2*L/2.2))
                    for j_ in range(m_):
                        s_=(j_-(m_-1)/2)*2*L/m_;c=(e[0]+t[0]*s_,e[1]+t[1]*s_);w_=min(1.2,2*L/m_-.35);z_=tp-h_-.02;quad(c,t,nn,w_+.2,h_+.16,.05,z_-.08,fr);quad(c,t,nn,w_,h_,.09,z_,gl);quad(c,t,nn,.06,h_,.11,z_,fr)
    seen.sort(key=lambda q:-q[0]*(1.2 if q[5]>1 else 1));door=False
    for L,i,t,nn,D,_ in seen:
        if gr:
            at=lambda s,o=0:(D[0]+t[0]*s+nn[0]*o,D[1]+t[1]*s+nn[1]*o)
            top=lambda s:min(hz(*at(max(-L+.1,min(L-.1,s+q)),-.3)) for q in(-.5,0,.5))
            free=lambda s,w:abs(s)+w/2<L
        else:
            cx,cy,ha,hb,n,p,f=P[i];at=lambda s,o=0:(cx+t[0]*s+nn[0]*(D+o),cy+t[1]*s+nn[1]*(D+o))
            top=lambda s:f(t[0]*s+nn[0]*D,t[1]*s+nn[1]*D)
            free=lambda s,w:not any(inside(*at(s+q,.35),i) for q in(-w/2,0,w/2))
        def win(s,z,w=1.15,h=1.35):
            c=at(s);quad(c,t,nn,w+.24,h+.22,.05,z-.11,fr);quad(c,t,nn,w,h,.09,z,gl);quad(c,t,nn,.07,h,.12,z,fr);quad(c,t,nn,w+.34,.08,.2,z-.18,fr)
        if gr:
            hs=[(top(q),-abs(q),q) for q in [(-L+k*.25) for k in range(int(8*L)+1)]];low=min(h[0] for h in hs);pk=max(hs)[2]
        else:low=min(top(-L),top(L));pk=(p[3]*(t[0]+t[1]) if n in('gx','gy') and (n=='gx')==(t[1]!=0) else 0)
        gab=top(pk)-low>1.0
        if kind==-2:
            for k in range(int(2*L/.7)+1):
                s=-L+k*.7
                if free(s,.1):quad(at(s),t,nn,.09,max(.3,top(max(-L,min(L,s)))-.25),.05,.2,dk)
            if not door and L>1.9 and low>2.2 and free(0,3):door=True;quad(at(0),t,nn,min(3.4,L*1.2),min(3.1,low-.3),.12,.08,dk);quad(at(0),t,nn,.07,min(3.1,low-.3),.15,.08,mat('ciemne','2e2118'))
            continue
        if kind in(-3,-1):
            if not door and L>1.3 and low>1.9:
                door=True;m=max(1,int(2*L/3.1)) if kind==-3 else 1
                for k in range(m):
                    s=(k-(m-1)/2)*3.0
                    if free(s,2.4):
                        quad(at(s),t,nn,min(2.5,2*L-.4),min(2.2,low-.2),.08,.06,gate)
                        for r in range(4):quad(at(s),t,nn,min(2.4,2*L-.5),.05,.1,.45+r*.45,mat('ciemne','2e2118'))
            elif L>1.2 and low>2 and free(0,1):win(0,1.1,.9,.8)
            continue
        fh=max(2.3,(low-.4)/floors) if kind==1 else 2.95 if kind==0 else 3.3;m=max(1,min(floors if kind==1 else 9,int((low+.15)/fh+.25))) if low>2.2 else 0
        if low>1.9 and m==0:m=1
        if kind==5:                      # kosciol: wysokie waskie okna w jednym rzedzie
            for j in range(max(1,int(2*L/3.6))):
                q=max(1,int(2*L/3.6));s=(j-(q-1)/2)*2*L/q;hh=min(5.5,(top(s) if gr else low)*.5)
                if 2*L<2.2 or not free(s,1.3) or hh<1:continue
                if not door and L>2.5 and abs(s)<L/q:door=True;quad(at(s),t,nn,2,3,.1,.3,dw)
                else:win(s,1.8,1.05,hh)
            continue
        k=max(1,int(2*L/(2.9 if kind!=3 else 4)));dk_=k//2 if not door and L>2.2 and kind not in(3,) else -1
        for j in range(k):
            s=(j-(k-1)/2)*2*L/k
            if 2*L<1.7:continue
            for fl in range(m):
                z=1.15+fl*fh
                if not free(s,1.2) or z+1.35>(top(s) if gr else low)-(.3 if top(pk)-low<1 else .1):continue
                if fl==0 and j==dk_:
                    door=True;quad(at(s),t,nn,1.2,2.2,.08,.3,dw);quad(at(s),t,nn,.6,.45,.11,1.75,gl)
                    c=at(s,.65);quad((c[0]-nn[0]*.65,c[1]-nn[1]*.65),t,nn,2.4,.3,1.4,0,pl)
                    if kind==0:quad(at(s),t,nn,2.5,.14,1.35,min(2.75,low-.25),ro);[quad(at(s+q*1.1,1.2),t,nn,.14,min(2.45,low-.55),.14,.3,wh) for q in(-1,1)]
                    elif L>3:quad(at(s),t,nn,3,.16,1.6,2.9,wh)
                else:win(s,z,1.2 if kind!=4 else 1.7,1.35 if kind!=4 else 1.6)
        if gab and kind in(0,1,4):
            z=low+.45
            if top(pk)-z>1.9 and free(pk,1.1):win(pk,z,1.1,1.15)
    rf=(lambda x,y:hz(x,y)) if gr else lambda x,y:max([q[6](x-q[0],y-q[1]) for q in P if abs(x-q[0])<=q[2] and abs(y-q[1])<=q[3]] or [0]);nk=0
    for d in b.get('extra',[]):
        if d[0]=='d' and not gr and kind in(0,1,4):
            _,x,y,u,v,z=d;ds=[(abs(x-q[0])/q[2],abs(y-q[1])/q[3],q) for q in P if abs(x-q[0])<=q[2] and abs(y-q[1])<=q[3]]
            if not ds:continue
            q=ds[0][2];lng=q[4] in('gx','mx','hip','half') and q[2]>=q[3] or q[4]=='gx'
            side=(0,1 if y>q[1] else -1) if lng else (1 if x>q[0] else -1,0)
            hw=u if lng else v;dep=v if lng else u;c=(x-side[0]*0,y-side[1]*0);zb=rf(x+side[0]*dep,y+side[1]*dep) or z-1.6;t=(1,0) if lng else (0,1)
            quad((c[0]-side[0]*dep,c[1]-side[1]*dep),t,side,2*hw,max(.5,z+.1-zb+.6),2*dep,zb-.6,wall)
            quad((c[0]-side[0]*dep,c[1]-side[1]*dep),t,side,2*hw+.4,.16,2*dep+.3,z+.1,ro)
            if z-zb>.9:
                e=(c[0]+side[0]*dep,c[1]+side[1]*dep);w=min(1.3,2*hw-.5);quad(e,t,side,w+.2,min(1.3,z-zb-.15)+.15,.05,zb+.1,fr);quad(e,t,side,w,min(1.3,z-zb-.15),.09,zb+.17,gl)
        elif d[0]=='k' and kind!=5:
            _,x,y,z=d
            if z-rf(x,y)>3:continue
            nk+=1;quad((x,y),(1,0),(0,1),.75,max(1.2,z-rf(x,y)+1),.65,rf(x,y)-1+.0,br);quad((x,y),(1,0),(0,1),.95,.14,.78,z,pl)
    if house_ and nk==0 and not gr:
        q=max(P,key=lambda q:q[2]*q[3])
        if q[4]!='flat':
            al=q[2]>=q[3];x,y=q[0]+(q[2]*.45*R.choice((-1,1)) if al else .5),q[1]+(.5 if al else q[3]*.45*R.choice((-1,1)));z=rf(x,y);quad((x,y),(1,0),(0,1),.75,1.9,.65,z-.6,br);quad((x,y),(1,0),(0,1),.95,.14,.78,z+1.3,pl)
    return g
# --- wiele domow na jednym duzym obrazie ---
import struct,zlib,time
import numpy as np
SIDE=3072;P=math.sqrt(2/3)/PX;SU,CU=math.sqrt(1/3),math.sqrt(2/3)
def png(path,a):
    """Zapis wycinka (wysokosc, szerokosc, 4), uint8, z filtrem Up."""
    h,w=a.shape[:2];r=a.reshape(h,-1);d=r.copy();d[1:]=r[1:]-r[:-1]
    raw=np.hstack([np.full((h,1),2,np.uint8),d]).tobytes()
    c=lambda t,b:struct.pack('>I',len(b))+t+b+struct.pack('>I',zlib.crc32(t+b))
    open(path+'.tmp','wb').write(b'\x89PNG\r\n\x1a\n'+c(b'IHDR',struct.pack('>IIBBBBB',w,h,8,6,0,0,0))+c(b'IDAT',zlib.compress(raw,5))+c(b'IEND',b''));os.replace(path+'.tmp',path)
def shot(path):
    """Renderuje scene i oddaje obraz jako tablice, gora na poczatku."""
    bpy.context.scene.render.filepath=path;bpy.ops.render.render(write_still=True)
    im=bpy.data.images.load(path);w,h=im.size;a=np.empty(w*h*4,np.float32);im.pixels.foreach_get(a);bpy.data.images.remove(im);os.remove(path)
    return (a.reshape(h,w,4)[::-1]*255+.5).astype(np.uint8)
def need(b,zoom):
    ext=max(math.hypot(x,y) for x,y in b['grid']['poly'])+.6 if 'grid' in b else max(math.hypot(abs(q[0])+q[2],abs(q[1])+q[3]) for q in b['parts']);h=b['h']+1.8
    return math.ceil(max(2*ext*1.0+1.6*h,ext+h*1.6+4)*zoom/2)*2+4
def layout(todo,D):
    """Uklada kolejne domy na arkuszu. Zwraca [(numer, jednostki, x, y)] i rozmiar."""
    out=[];area=0;pick=[]
    for i,z in todo:
        u=need(D[i],z);w=u*PX
        if pick and area+w*w>SIDE*SIDE*.82:break
        pick.append((i,z,u,w));area+=w*w
    side=max(SIDE,max(q[3] for q in pick));x=y=row=0
    for i,z,u,w in sorted(pick,key=lambda q:-q[3]):
        if x+w>side:x=0;y+=row;row=0
        if y+w>side:continue
        out.append((i,z,u,x,y));x+=w;row=max(row,w)
    return out,max(q[3]+q[2]*PX for q in out),max(q[4]+q[2]*PX for q in out)
def sheet(items,W,H,D,tmp,gpu):
    reset();S=scene(W,H,20,True);S.cycles.device='GPU' if gpu else 'CPU';S.render.image_settings.compression=5
    try:S.cycles.denoiser='OPENIMAGEDENOISE';S.cycles.denoising_use_gpu=gpu
    except Exception:pass
    bad=[]
    for i,z,u,x,y in items:
        w=u*PX;b=D[i]
        try:g=build(b,b['kind'],b['floors'],int(i) if i.isdigit() else 1)
        except Exception as e:bad.append((i,e));continue
        # Przesuniecie po ziemi tak, zeby srodek kadru domu trafil w srodek jego pola.
        sx=(x+w/2-W/2)*P;sy=(H/2-y-w/2)*P-u*.25*CU;f=sy/SU
        g.e.location=((sx-f)/math.sqrt(2),(sx+f)/math.sqrt(2),0)
    bpy.ops.mesh.primitive_plane_add(size=6000);pl=bpy.context.object;pl.is_shadow_catcher=True
    c=bpy.data.cameras.new('c');c.type='ORTHO';c.ortho_scale=max(W,H)*P;c.sensor_fit='AUTO';c.clip_end=6000;o=bpy.data.objects.new('c',c);bpy.context.collection.objects.link(o)
    d=Vector((1,-1,1)).normalized();o.location=d*2000;o.rotation_euler=d.to_track_quat('Z','Y').to_euler();S.camera=o
    a=shot(tmp)
    bpy.data.objects.remove(pl);S.view_settings.view_transform='Raw';S.cycles.samples=5;S.cycles.use_denoising=False;S.cycles.max_bounces=0
    for n,m in M.items():
        nt=m.node_tree;nt.nodes.clear();e=nt.nodes.new('ShaderNodeEmission');q=nt.nodes.new('ShaderNodeOutputMaterial');nt.links.new(e.outputs[0],q.inputs[0])
        e.inputs[0].default_value=((1,0,0,1) if n=='dach' else (0,1,0,1) if n=='tynk' else (1,1,0,1) if n=='szyba' else (0,0,0,1))
    return a,shot(tmp),bad
if __name__=='__main__':
    HERE=os.path.dirname(os.path.abspath(__file__));D=json.load(open(sys.argv[-1]));OUT=os.path.join(HERE,'dom');os.makedirs(OUT,exist_ok=True)
    log=lambda t:open(os.path.join(HERE,'bledy.txt'),'a').write(t+'\n')
    gpu=False
    try:
        pr=bpy.context.preferences.addons['cycles'].preferences
        for kind_ in('OPTIX','CUDA','HIP','ONEAPI'):
            try:
                pr.compute_device_type=kind_;pr.get_devices();dv=[q for q in pr.devices if q.type==kind_]
                if dv:
                    for q in pr.devices:q.use=q.type==kind_
                    gpu=True;break
            except Exception:pass
    except Exception:pass
    todo=[(i,1) for i in D if not os.path.exists(f'{OUT}/{i}_m.png')];tmp=os.path.join(HERE,'arkusz_%d.png'%os.getpid());tries=0
    while todo:
        items,W,H=layout(todo,D);W+=W%2;H+=H%2
        try:a,m,bad=sheet(items,W,H,D,tmp,gpu)
        except Exception as e:
            log('arkusz %r'%e);tries+=1;SIDE=max(1024,SIDE//2)
            if tries>4:break
            continue
        for i,e in bad:log('%s %r'%(i,e))
        again=[];lost={i for i,_ in bad};order={i:k for k,i in enumerate(D)}
        for i,z,u,x,y in sorted(items,key=lambda q:order[q[0]]):
            if i in lost:continue
            w=u*PX;c=a[y:y+w,x:x+w];k=c[...,3]
            if z<1.6 and max(k[0].max(),k[-1].max(),k[:,0].max(),k[:,-1].max())>23:again.append((i,1.25 if z==1 else 1.6));continue
            png(f'{OUT}/{i}.png',c);json.dump([u,PX],open(f'{OUT}/{i}.json','w'));png(f'{OUT}/{i}_m.png',m[y:y+w,x:x+w])
        done={q[0] for q in items};todo=again+[t for t in todo if t[0] not in done]
