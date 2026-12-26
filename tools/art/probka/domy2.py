"""Druga generacja grafiki: dachowki, blacha, tynk, cegla, deski, rynny, balkony, snieg na dachach i gatunki drzew.
Bierze budowanie domow z domy.py i podmienia materialy, swiatlo i dodatki. Uzycie jak domy.py: domy2.py <dane.json>"""
import os,sys,math,random
HERE=os.path.dirname(os.path.abspath(__file__));sys.path.insert(0,HERE)
_p=os.path.join(HERE,'domy.py')
if not os.path.exists(_p):_p=os.path.join(HERE,'..','jaslo','domy.py');sys.path.insert(0,os.path.join(HERE,'..'))
_s=open(_p,encoding='utf8').read();_glowny=_s[_s.index("if __name__=='__main__':"):]
SMP=int(os.environ.get('PROBKI') or 64)
exec(_s[:_s.index("if __name__=='__main__':")].replace('PX=8','PX=int(os.environ.get("PX") or 12)').replace('W,H,20,True','W,H,SMP,True').replace('image_settings.compression=5','image_settings.compression=0').replace('zlib.compress(raw,5)','zlib.compress(raw,2)').replace("(1,0,0,1) if n=='dach' else (0,1,0,1) if n=='tynk'","(1,0,0,1) if n in('dach','dachb') else (0,1,0,1) if n in('tynk','cegtynk')"))
SIDE=int(os.environ.get('SIDE') or 2560)

# --- materialy liczone z polozenia na scianie: u wzdluz, v w gore polaci ---
class W_:
    """Skroty do budowania wezlow materialu."""
    def __init__(s,m):
        s.nt=m.node_tree;s.b=s.nt.nodes['Principled BSDF']
        for l in list(s.b.inputs['Base Color'].links)+list(s.b.inputs['Normal'].links):s.nt.links.remove(l)
        co=s.n('TexCoord').outputs['Object'];nn=s.n('NewGeometry').outputs['Normal'];h=s.v('NORMALIZE',s.v('CROSS_PRODUCT',(0,0,1),nn));s.P=co;s.u=s.v('DOT_PRODUCT',co,h,out='Value');s.w=s.v('DOT_PRODUCT',co,s.v('CROSS_PRODUCT',nn,h),out='Value');q=s.n('SeparateXYZ');s.l(co,q.inputs[0]);s.z=q.outputs[2]
    def n(s,t):return s.nt.nodes.new('ShaderNode'+t)
    def l(s,a,b):s.nt.links.new(a,b)
    def put(s,x,i):
        if hasattr(x,'links'):s.l(x,i)
        else:i.default_value=x
    def v(s,op,a,b=None,out='Vector'):
        q=s.n('VectorMath');q.operation=op;s.put(a,q.inputs[0])
        if b is not None:s.put(b,q.inputs[1])
        return q.outputs[out]
    def m(s,op,a,b=None):
        q=s.n('Math');q.operation=op;s.put(a,q.inputs[0])
        if b is not None:s.put(b,q.inputs[1])
        return q.outputs[0]
    def fr(s,x,k):return s.m('FRACT',s.m('MULTIPLY',x,1/k))
    def fl(s,x,k):return s.m('FLOOR',s.m('MULTIPLY',x,1/k))
    def rnd(s,a,b):
        c=s.n('CombineXYZ');s.put(a,c.inputs[0]);s.put(b,c.inputs[1]);w=s.n('TexWhiteNoise');s.l(c.outputs[0],w.inputs[0]);return w.outputs['Value']
    def noise(s,sc,d=4):
        t=s.n('TexNoise');t.inputs['Scale'].default_value=sc;t.inputs['Detail'].default_value=d;s.l(s.P,t.inputs['Vector']);return t.outputs['Fac']
    def ramp(s,x,a,b,c0=0.,c1=1.):
        r=s.n('MapRange');s.put(x,r.inputs[0]);r.inputs[1].default_value=a;r.inputs[2].default_value=b;r.inputs[3].default_value=c0;r.inputs[4].default_value=c1;return r.outputs[0]
    def mix(s,f,a,b):
        r=s.n('Mix');r.data_type='RGBA';s.put(f,r.inputs['Factor']);A,B=[i for i in r.inputs if i.type=='RGBA'];s.put(a,A);s.put(b,B);return [o for o in r.outputs if o.type=='RGBA'][0]
    def szary(s,x):
        c=s.n('CombineColor');[s.l(x,c.inputs[i]) for i in range(3)];return c.outputs[0]
    def kolor(s,c):s.put(c,s.b.inputs['Base Color'])
    def gora(s,h,sila=.6,d=.05):
        q=s.n('Bump');q.inputs['Strength'].default_value=sila;q.inputs['Distance'].default_value=d;s.l(h,q.inputs['Height']);s.l(q.outputs[0],s.b.inputs['Normal'])
def hx(c):return (*[((int(c[i:i+2],16)/255+.055)/1.055)**2.4 for i in(0,2,4)],1)
def ulepsz():
    """Podmienia proste materialy domow na szczegolowe. Nazwy zostaja, bo od nich zalezy maska kolorow."""
    if 'dach' in M:      # dachowka zakladkowa: fale i rzedy, kazda sztuka troche inna, slad mchu
        w=W_(M['dach']);f=w.m('ADD',w.m('MULTIPLY',w.m('COSINE',w.m('MULTIPLY',w.u,math.tau/.34)),.5),.5);r=w.fr(w.w,.42);q=w.rnd(w.fl(w.u,.34),w.fl(w.w,.42));k=w.m('MULTIPLY',w.ramp(r,0,.22,.5,1),w.ramp(f,0,1,.74,1.04));k=w.m('MULTIPLY',k,w.ramp(q,0,1,.84,1.1));k=w.m('MULTIPLY',k,w.ramp(w.noise(.5),.3,.7,.86,1.08));w.kolor(w.szary(w.m('MULTIPLY',k,.63)));w.gora(w.m('ADD',f,w.m('MULTIPLY',r,-.8)),.55,.07);w.b.inputs['Roughness'].default_value=.62
    if 'dachb' in M:     # blacha na rabek
        w=W_(M['dachb']);r=w.fr(w.u,.62);e=w.ramp(w.m('ABSOLUTE',w.m('SUBTRACT',r,.5)),.4,.47,0,1);k=w.m('MULTIPLY',w.ramp(w.noise(.7),.3,.7,.9,1.06),w.ramp(e,0,1,.94,1.18));s=w.ramp(w.fr(w.u,.62),.0,.1,.66,1);w.kolor(w.szary(w.m('MULTIPLY',w.m('MULTIPLY',k,s),.6)));w.gora(e,.8,.08);w.b.inputs['Roughness'].default_value=.72;w.b.inputs['Metallic'].default_value=0;w.b.inputs['Specular IOR Level'].default_value=.2
    if 'tynk' in M:      # tynk: drobna faktura, przybrudzony dol, delikatne zacieki pod okapem
        w=W_(M['tynk']);k=w.m('MULTIPLY',w.ramp(w.z,.4,1.5,.8,1),w.ramp(w.noise(.45),.3,.7,.92,1.04));k=w.m('MULTIPLY',k,w.ramp(w.noise(7),.3,.7,.95,1.04));w.kolor(w.mix(k,(.36,.33,.29,1),(.84,.79,.72,1)));w.gora(w.noise(9),.25,.04)
    if 'cegtynk' in M:   # cegla (barwe naklada gra)
        w=W_(M['cegtynk']);ro=w.fl(w.z,.26);u=w.m('ADD',w.u,w.m('MULTIPLY',ro,.27));sp=w.m('MULTIPLY',w.ramp(w.fr(w.z,.26),0,.14,0,1),w.ramp(w.fr(u,.54),0,.07,0,1));q=w.rnd(w.fl(u,.54),ro);k=w.m('MULTIPLY',w.ramp(q,0,1,.68,1.06),w.ramp(w.z,.4,1.4,.84,1));w.kolor(w.mix(sp,(.86,.83,.78,1),w.szary(w.m('MULTIPLY',k,.8))));w.gora(sp,.4,.04)
    if 'cegla' in M:
        w=W_(M['cegla']);ro=w.fl(w.z,.2);u=w.m('ADD',w.u,w.m('MULTIPLY',ro,.2));sp=w.m('MULTIPLY',w.ramp(w.fr(w.z,.2),0,.16,0,1),w.ramp(w.fr(u,.4),0,.1,0,1));q=w.rnd(w.fl(u,.4),ro);w.kolor(w.mix(sp,hx('b9a893'),w.mix(q,hx('8a3f2b'),hx('b9634a'))))
    for n in('tynkd','deska'):
        if n in M:       # deski pionowe
            a,b=(('8d6a48','b98f62') if n=='tynkd' else ('5a3d28','7d5a3c'));w=W_(M[n]);q=w.rnd(w.fl(w.u,.3),3);sp=w.ramp(w.fr(w.u,.3),0,.13,.35,1);g_=w.ramp(w.noise(3.5),.3,.7,.85,1.08);c=w.mix(q,hx(a),hx(b));d=w.n('Mix');d.data_type='RGBA';d.blend_type='MULTIPLY';d.inputs['Factor'].default_value=1;A,B=[i for i in d.inputs if i.type=='RGBA'];w.l(c,A);w.l(w.szary(w.m('MULTIPLY',sp,g_)),B);w.kolor([o for o in d.outputs if o.type=='RGBA'][0]);w.gora(sp,.6,.05)
    if 'tynks' in M:
        w=W_(M['tynks']);w.kolor(w.mix(w.m('MULTIPLY',w.ramp(w.z,.2,1.2,.6,1),w.ramp(w.noise(.8),.3,.7,.75,1)),hx('8f897d'),hx('d8d3c8')));w.gora(w.noise(6),.3,.05)
    if 'panel' in M:     # blacha trapezowa
        w=W_(M['panel']);e=w.ramp(w.fr(w.u,.5),.35,.5,.86,1.02);w.kolor(w.mix(w.m('MULTIPLY',e,w.ramp(w.z,.3,2,.88,1)),(.2,.23,.26,1),(.8,.85,.88,1)));w.gora(e,.5,.06)
    if 'cokol' in M:
        w=W_(M['cokol']);ro=w.fl(w.z,.25);u=w.m('ADD',w.u,w.m('MULTIPLY',ro,.31));q=w.rnd(w.fl(u,.55),ro);sp=w.m('MULTIPLY',w.ramp(w.fr(w.z,.25),0,.16,.6,1),w.ramp(w.fr(u,.55),0,.1,.6,1));w.kolor(w.mix(w.m('MULTIPLY',sp,w.ramp(q,0,1,.6,1)),hx('5f574b'),hx('b5ab9a')))
    if 'papa' in M:
        w=W_(M['papa']);w.kolor(w.mix(w.m('MULTIPLY',w.ramp(w.noise(.9),.3,.7,.5,1),w.ramp(w.fr(w.u,1.1),0,.05,.8,1)),hx('595e64'),hx('90969c')))
    if 'szyba' in M:     # odbicie nieba i firanki w czesci okien
        w=W_(M['szyba']);q=w.rnd(w.fl(w.u,1.45),w.fl(w.z,2.9));f=w.m('MULTIPLY',w.ramp(q,.45,.5,0,.75),w.ramp(w.noise(5),.3,.6,.5,1));w.kolor(w.mix(f,w.mix(w.ramp(w.fr(w.z,2.9),.35,.95,0,1),hx('27435f'),hx('6f9cc0')),hx('dfe3e0')));w.b.inputs['Roughness'].default_value=.08
    if 'panelpv' in M:
        w=W_(M['panelpv']);s_=w.m('MULTIPLY',w.ramp(w.fr(w.u,.34),0,.09,0,1),w.ramp(w.fr(w.w,.34),0,.09,0,1));w.kolor(w.mix(s_,hx('50688f'),hx('16233f')));w.b.inputs['Specular IOR Level'].default_value=.12
    if 'snieg' in M:
        w=W_(M['snieg']);w.kolor(w.mix(w.ramp(w.noise(.9),.3,.7,0,1),(.62,.69,.80,1),(.78,.81,.86,1)));w.gora(w.noise(1.6),.35,.2);w.b.inputs['Roughness'].default_value=.55
_scene=scene
def scene(w,h,smp=64,tr=False):
    """Cieplejsze, nizsze slonce o miekkim brzegu cienia i chlodniejsze swiatlo z nieba."""
    s=_scene(w,h,smp,tr);b=s.world.node_tree.nodes['Background'];b.inputs[0].default_value=(.50,.68,1,1);b.inputs[1].default_value=.62
    for o in bpy.data.objects:
        if o.type=='LIGHT':o.data.energy=2.95;o.data.angle=.10;o.data.color=(1,.87,.68);o.rotation_euler=Vector((.68,.30,-.92)).to_track_quat('-Z','Y').to_euler()
    # Puste tlo i gladkie sciany koncza sie wczesniej, probki ida tam, gdzie jest szum.
    s.cycles.max_bounces=5;s.cycles.use_adaptive_sampling=True;s.cycles.adaptive_threshold=.015;s.cycles.adaptive_min_samples=16;return s

# --- dodatki do domow ---
def dodatki(g,b,kind,floors,seed):
    R=random.Random(seed*7+3);ca,sa=math.cos(b['a']),math.sin(b['a']);W=lambda x,y,z:(x*ca-y*sa,-(x*sa+y*ca),z)
    if 'grid' in b or b.get('miejsce'):return
    ry=mat('rynna',R.choice(['5d5a57','7a4a34','8d9499']),.4,.5);wh=mat('biel','fbfaf4',.5);st=mat('stal','aeb5ba',.35,.7);P=b['parts'][:len(b['parts'])-b.get('dorm',0)]
    H=[(q,height(q[4],q[5],q[2],q[3])) for q in P]
    def pret(a,c,r):
        a,c=Vector(W(*a)),Vector(W(*c));d=(c-a).normalized();s=d.cross(Vector((0,0,1)));s=s.normalized() if s.length>1e-3 else Vector((1,0,0));u=s.cross(d);v=[tuple(p+s*r*i+u*r*j) for p in(a,c) for i,j in((-1,-1),(1,-1),(1,1),(-1,1))];g.mesh(v,[(0,1,2,3),(4,5,6,7)]+[(i,(i+1)%4,4+(i+1)%4,4+i) for i in range(4)],ry if r>.055 else st)
    def bok(x,y):return any(abs(x-q[0])<q[2]-.1 and abs(y-q[1])<q[3]-.1 for q in P)
    for q,f in H:
        x,y,a,d,n,p=q[:6]
        if n=='flat' or min(a,d)<1.3 or n[0]=='s':continue
        ov=.3 if kind in(-1,-3,2,3) else .5
        for t,L,D in(((1,0),a,d),((0,1),d,a)):
            for k in(-1,1):
                nn=(-t[1]*k,t[0]*k);nn=(abs(t[1])*k,abs(t[0])*k)
                if n in('gx','mx') and t==(0,1) or n in('gy','my') and t==(1,0) or n=='half' and (t==(1,0))!=(a>=d):continue
                e=f(nn[0]*D,nn[1]*D);z=f(nn[0]*(D+ov),nn[1]*(D+ov))-.12
                if e<1.9 or (nn[0]*ca-nn[1]*sa)+(nn[0]*sa+nn[1]*ca)<.1 or bok(x+nn[0]*(D+.8),y+nn[1]*(D+.8)):continue
                c=(x+nn[0]*(D+ov+.06),y+nn[1]*(D+ov+.06));pret((c[0]-t[0]*(L+ov),c[1]-t[1]*(L+ov),z),(c[0]+t[0]*(L+ov),c[1]+t[1]*(L+ov),z),.085)
                for s in(-1,1):
                    w=(x+nn[0]*(D+.1)+t[0]*s*(L-.18),y+nn[1]*(D+.1)+t[1]*s*(L-.18))
                    if not bok(w[0]+nn[0]*.3,w[1]+nn[1]*.3):pret((*w,.1),(*w,e-.5),.06);pret((*w,e-.5),(c[0]+t[0]*s*(L-.18),c[1]+t[1]*s*(L-.18),z-.05),.06)
    if kind==0 and P:
        q,f=max(H,key=lambda t:t[0][2]*t[0][3]);x,y,a,d=q[:4];S=(0,1,a,d,(1,0)) if ca-sa*0>=.4 or True else 0;nx,ny,L,D,t=S;e=f(0,D)
        if floors>1 or e>5.1:          # balkon na pietrze
            z=3.35;w=min(3.4,L*1.1);cx,cy=x-L*.45,y+D
            if not bok(cx,cy+.7) and e-z>1.8:
                v=lambda x0,y0,x1,y1,z0,z1,m:g.mesh([W(*c,zz) for zz in(z0,z1) for c in((x0,y0),(x1,y0),(x1,y1),(x0,y1))],[(0,1,2,3),(4,5,6,7)]+[(i,(i+1)%4,4+(i+1)%4,4+i) for i in range(4)],m)
                v(cx-w/2,cy-.05,cx+w/2,cy+1.35,z-.18,z,mat('cokol','a39a8c'));v(cx-.55,cy,cx+.55,cy+.1,z,z+2.0,mat('szyba','3f6784'))
                for i in range(int(w/.28)+1):pret((cx-w/2+.04+i*.28,cy+1.3,z),(cx-w/2+.04+i*.28,cy+1.3,z+.95),.03)
                pret((cx-w/2,cy+1.3,z+.97),(cx+w/2,cy+1.3,z+.97),.05);[pret((cx+k*w/2,cy,z+.97),(cx+k*w/2,cy+1.3,z+.97),.05) for k in(-1,1)]
        if R.random()<.45:             # antena satelitarna na scianie
            c=W(x+a*.72,y+d+.35,min(e-.7,3.6));bm=bmesh.new();bmesh.ops.create_cone(bm,cap_ends=True,segments=18,radius1=.42,radius2=.36,depth=.09);me=bpy.data.meshes.new('t');bm.to_mesh(me);bm.free();o=bpy.data.objects.new('t',me);bpy.context.collection.objects.link(o);o.parent=g.e;me.materials.append(wh);o.location=c;o.rotation_euler=(1.15,0,.6)
        if q[4]!='flat' and R.random()<.13:   # panele na polaci poludniowej
            nn=(0,1);k=f(0,D*.75);k2=f(0,D*.25)
            if q[4] in('gx','hip','half') and a>=d and abs(k2-k)>.3:
                pv=mat('panelpv','16233f',.6)
                for i in range(min(5,int(a*1.1/1.15))):
                    u=x-a*.5+i*1.12;v=[(u,y+D*.3,f(u-x,D*.3)+.17),(u+1.02,y+D*.3,f(u-x,D*.3)+.17),(u+1.02,y+D*.78,f(u-x,D*.78)+.17),(u,y+D*.78,f(u-x,D*.78)+.17)]
                    if not any(len(q_)>6 and q_ in b['parts'][len(P):] and abs(q_[0]-u)<q_[2]+1.2 for q_ in b['parts'][len(P):]):g.mesh([W(*c) for c in v]+[W(c[0],c[1],c[2]+.06) for c in v],[(0,1,2,3),(4,5,6,7)]+[(i_,(i_+1)%4,4+(i_+1)%4,4+i_) for i_ in range(4)],pv)
def zasniez(g):
    """Czapa sniegu na wszystkim, co patrzy w gore i nie lezy na ziemi. Przy okapie zostaje pasek dachu."""
    sn=mat('snieg','f2f5fa',.6)
    for o in list(g.e.children):
        if o.type!='MESH' or not o.data.materials or o.data.materials[0].name.startswith(('snieg','szyba')):continue
        me=o.data;dach=o.data.materials[0].name.startswith(('dach','papa'));big=len(me.polygons)>60
        v=[];fs=[]
        for p in me.polygons:
            c=[me.vertices[i].co.copy() for i in p.vertices];n=p.normal
            if n.z<.28 or min(q.z for q in c)<.9 and not dach or p.area<(.03 if big else .22):continue
            if big:k=len(v);v+=[tuple(q) for q in c];fs.append(tuple(range(k,k+len(c))));continue
            m=sum(c,Vector())/len(c);lo,hi=min(q.z for q in c),max(q.z for q in c);h=.2 if p.area>4 else .11;top=[]
            for q in c:
                k=.0 if hi-lo>.3 and q.z>hi-.05 else min(.35,.24/max(.3,(q-m).length));top.append(q.lerp(m,k))
            # Podzial na siatke, zeby warstwa byla nierowna, a brzeg zaokraglony.
            bm=bmesh.new();vs=[bm.verts.new(q+Vector((0,0,.03))) for q in top]
            try:f=bm.faces.new(vs)
            except ValueError:bm.free();continue
            r=bmesh.ops.extrude_face_region(bm,geom=[f]);up=[e for e in r['geom'] if isinstance(e,bmesh.types.BMVert)]
            for q in up:q.co+=Vector((0,0,h))+(m-q.co)*.025
            bmesh.ops.recalc_face_normals(bm,faces=bm.faces);d=bpy.data.meshes.new('s');bm.to_mesh(d);bm.free();s=bpy.data.objects.new('s',d);bpy.context.collection.objects.link(s);s.parent=g.e;d.materials.append(sn);w=s.modifiers.new('b','BEVEL');w.width=.09;w.segments=3;w.limit_method='ANGLE';w.angle_limit=.7
            for q in d.polygons:q.use_smooth=True
            w=s.modifiers.new('w','WEIGHTED_NORMAL')
        if fs:
            d=bpy.data.meshes.new('s');d.from_pydata([(a,b,c+.16) for a,b,c in v],[],fs);bm=bmesh.new();bm.from_mesh(d);bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=.002);bm.to_mesh(d);bm.free();s=bpy.data.objects.new('s',d);bpy.context.collection.objects.link(s);s.parent=g.e;d.materials.append(sn);w=s.modifiers.new('t','SOLIDIFY');w.thickness=.16;w.offset=-1

# --- drzewa ---
LISC={'wiosna':0,'lato':1,'jesien':2,'zima':3}
# gatunek: wysokosc, korona [(x, y, z, promien, splaszczenie)], lisci, wielkosc liscia, pien (promien, wysokosc), kolory [wiosna, lato, jesien] po trzy odcienie
GAT={
 'lipa':(8.6,[(0,0,4.6,2.3,1.15),(1.2,.4,4.0,1.6,1),(-1.2,-.3,4.1,1.6,1),(.2,-1.2,3.8,1.5,1),(0,.3,6.4,1.6,1.1)],3600,.34,(.27,3.0),[('8fc24a','a9d65f','75ad3c'),('62a53e','7dbb4e','4f9034'),('d9a521','e8c23c','b9821c')]),
 'klon':(8.0,[(0,0,4.5,2.4,.95),(1.4,-.2,4.2,1.6,.95),(-1.3,.5,4.3,1.6,.95),(.1,-1.3,4.0,1.5,.9),(.2,.2,5.8,1.7,.95)],3500,.38,(.26,2.8),[('9cc850','b6da68','82b340'),('559a3f','70b04d','448434'),('d4572a','e67a30','b23a20')]),
 'brzoza':(9.6,[(0,0,4.6,1.5,1.5),(.5,.2,5.9,1.25,1.4),(-.5,-.3,5.6,1.2,1.4),(0,0,7.6,1.0,1.5),(.3,-.6,3.7,1.1,1.2)],3000,.26,(.17,4.4),[('b4d468','c9e283','9cc253'),('78a846','93bf58','5f9038'),('e8c02e','f3d850','cf9c22')]),
 'topola':(12.5,[(0,0,3.6,1.15,1.6),(0,0,5.8,1.2,1.7),(.1,0,8.2,1.05,1.7),(0,.1,10.3,.75,1.7)],3200,.28,(.24,2.4),[('a3c95a','b9da74','8bb548'),('68a746','82bd57','559238'),('e2b52a','efcd4a','bd8f20')]),
 'wierzba':(7.6,[(0,0,4.6,2.2,.85),(1.6,.3,3.7,1.4,1.1),(-1.5,-.4,3.8,1.4,1.1),(.2,-1.6,3.5,1.35,1.1),(0,1.4,4.0,1.4,1.0)],3800,.3,(.33,2.4),[('b9d368','cce184','a2c052'),('86ac55','a0c26c','6d9343'),('d6c04a','e3d36b','b89f35')]),
 'jablon':(4.4,[(0,0,2.6,1.4,.85),(.8,.2,2.4,1.0,.9),(-.8,-.2,2.5,1.0,.9),(.1,-.7,2.3,.9,.9)],2000,.24,(.16,1.5),[('f6d3df','ffffff','a9c866'),('5d9638','76ad47','487b2c'),('c9a02e','dcbd48','a97b22')]),
 'krzew':(1.8,[(0,0,.75,.85,.95),(.55,.2,.6,.6,.95),(-.5,-.2,.65,.62,.95)],1100,.2,(.06,.4),[('9cc85a','b4da74','83b145'),('56923a','70aa4a','437a2d'),('c9862c','dda545','a8641f')]),
 'kwiat':(1.7,[(0,0,.75,.8,.95),(.5,-.2,.65,.55,.95),(-.45,.25,.65,.55,.95)],1100,.2,(.06,.4),[('f0d33c','f7e265','8fbb4c'),('5c983e','e58fb1','49802f'),('b9542f','cf7340','97401f')]),
}
IGL={'swierk':(10.2,2.0,('4a8550','62a063','396f43')),'sosna':(10.0,1.9,('66a05a','82b96c','4f8650')),'tuja':(3.2,.68,('5c9c50','78b663','488643'))}
def drzewo(gat,war,pora):
    g=G('drz');R=random.Random(hash_(gat)*31+war);por=LISC[pora];sn=por==3
    kora=mat('kora_'+gat,{'brzoza':'e9e6dd','sosna':'a4673c'}.get(gat,'6b4d36'),.9,0,0,.28,6,.6);LV=[];LF=[];LC=[]
    def galaz(p,q,r0,r1):
        d=(q-p);l=d.length;d.normalize();s=d.cross(Vector((.3,.1,1)));s=s.normalized() if s.length>1e-3 else Vector((1,0,0));u=s.cross(d);k=5 if r0<.1 else 9;v=[];[v.append(tuple(c+(s*math.cos(math.tau*i/k)+u*math.sin(math.tau*i/k))*r)) for c,r in((p,r0),(q,r1)) for i in range(k)];BV.extend(v);n=len(BV)-2*k;BF.extend((n+i,n+(i+1)%k,n+k+(i+1)%k,n+k+i) for i in range(k))
    BV,BF=[],[]
    def lisc(c,n,s,k):
        """Listek: romb ustawiony mniej wiecej prostopadle do n."""
        n=(n+Vector((R.uniform(-.7,.7),R.uniform(-.7,.7),R.uniform(-.4,.7)))).normalized();a=n.cross(Vector((R.uniform(-1,1),R.uniform(-1,1),R.uniform(-1,1))));a=a.normalized() if a.length>1e-3 else Vector((1,0,0));b=n.cross(a);i=len(LV);w=s*R.uniform(.75,1.25);LV.extend(tuple(c+x) for x in(a*w*.62,b*w*.4,-a*w*.62,-b*w*.4));LF.append((i,i+1,i+2,i+3));LC.append(k)
    if gat in IGL:
        H,r,kol=IGL[gat];H*=1+.12*(war-.5);tr=Vector((0,0,0));galaz(tr,Vector((R.uniform(-.1,.1),R.uniform(-.1,.1),H*.93)),.2 if H>5 else .08,.03)
        if gat=='sosna':
            for i in range(9):
                z=H*(.5+.47*i/8);l=r*(1.05-.55*abs(i/8-.35))*R.uniform(.8,1.1);an=i*2.4+R.random();c=Vector((math.cos(an)*l*.75,math.sin(an)*l*.75,z+.25));galaz(Vector((0,0,z-.3)),c,.07,.03)
                for j in range(330):
                    d=Vector((R.gauss(0,1),R.gauss(0,1),R.gauss(0,1))).normalized();p=c+Vector((d.x*.95,d.y*.95,abs(d.z)*.5 if d.z>0 else d.z*.28))*R.uniform(.7,1.05);lisc(p,d+Vector((0,0,.6)),.3,0 if d.z<0 else R.choice((0,1,1,2)))
        else:
            n=15 if gat=='swierk' else 11
            for i in range(n):
                t=i/(n-1);z=H*(.12+.86*t) if gat=='swierk' else H*(.06+.9*t);l=r*((1-t)**.85+.05) if gat=='swierk' else r*math.sin(math.pi*(.38+.6*t))**.8
                m=int((330 if gat=='swierk' else 230)*(.25+(1-t)*.95))
                for j in range(m):
                    an=R.random()*math.tau;q=math.sqrt(R.uniform(.25,1))*(1+.16*math.cos(an*7+i*2));p=Vector((math.cos(an)*l*q,math.sin(an)*l*q,z-(.34*q*l*.6 if gat=='swierk' else 0)+R.uniform(-.18,.14)));lisc(p,Vector((math.cos(an),math.sin(an),.9)),.32 if gat=='swierk' else .2,R.choice((0,0,1,2)) if q>.6 else 2)
        if sn:
            for i in list(range(len(LF))):
                p=LV[LF[i][0]]
                if R.random()<.5 and (gat!='sosna' or LC[i]):LC[i]=3
        kols=[*kol,'eef3fa']
    else:
        H,kor,N,ls,(pr,ph),kc=GAT[gat];k_=1+.1*(war-.5);kor=[(x*(1 if war else -1)+R.uniform(-.25,.25)*min(1,H/6),y+R.uniform(-.25,.25)*min(1,H/6),z*k_,r*R.uniform(.92,1.08),q) for x,y,z,r,q in kor]
        top=Vector((R.uniform(-.15,.15),R.uniform(-.15,.15),ph*1.25));galaz(Vector((0,0,0)),top,pr,pr*.62)
        for x,y,z,r,q in kor:
            c=Vector((x,y,z));galaz(top*R.uniform(.72,1),c,pr*.5,pr*.2);c=c-Vector((0,0,r*.35)) if sn else c
            for i in range(24 if sn else 5):
                d=Vector((R.gauss(0,1),R.gauss(0,1),R.gauss(1.0 if sn else .35,.6 if sn else .8))).normalized();e=c+Vector((d.x,d.y,d.z*q))*r*R.uniform(.7,1);s0=top.lerp(c,R.uniform(.55,1));galaz(s0,e,pr*.17,pr*.05)
                if sn:
                    for j in range(6):d2=(d+Vector((R.gauss(0,.6),R.gauss(0,.6),R.gauss(.45,.4)))).normalized();s1=s0.lerp(e,R.uniform(.35,.95));galaz(s1,s1+d2*r*R.uniform(.25,.5),pr*.08,pr*.025)
        if gat=='brzoza':
            zn=mat('znamie','3c3a38',.9)
            for i in range(9):z=R.uniform(.3,ph);an=R.uniform(-2.4,-.4);c=top*(z/top.z)+Vector((math.cos(an),math.sin(an),0))*pr*.92;g.box(c.x,c.y,z,.13,.1,.06,zn)
        if not sn:
            tot=sum(r*r for *_,r,_ in kor);war_=N
            for x,y,z,r,q in kor:
                for i in range(int(N*r*r/tot)):
                    d=Vector((R.gauss(0,1),R.gauss(0,1),R.gauss(0,1))).normalized();bul=1+.12*math.sin(d.x*5+x)*math.cos(d.y*5+z);p=Vector((x,y,z))+Vector((d.x,d.y,d.z*q))*r*bul*R.uniform(.72,1.04)
                    if gat=='wierzba' and d.z<.1:p.z-=R.uniform(0,1.5)*(1-abs(d.z));p=Vector((p.x*1.04,p.y*1.04,max(.35,p.z)))
                    if any((p-Vector((a,b,c))).length<e*.62 for a,b,c,e,_ in kor):continue
                    if por==2 and R.random()<.12:continue
                    k=R.choice((0,0,1,2)) if por!=0 or gat not in('jablon','kwiat') else R.choice((0,1,1,0,2));lisc(p,d+Vector((0,0,.35)),ls,k)
            if gat=='jablon' and por in(1,2):
                ow=mat('owoc','c8322b',.35)
                for i in range(26):
                    x,y,z,r,q=R.choice(kor);d=Vector((R.gauss(.5,.8),R.gauss(-.5,.8),R.gauss(0,.5))).normalized();c=Vector((x,y,z))+d*r*.98;g.ico(tuple(c),.12,ow,1)
        else:            # snieg lezy na grubszych galeziach
            for i in range(0,len(BF),1):pass
        kols=[*(kc[por] if not sn else ('ffffff',)*3),'eef3fa']
    g.mesh(BV,BF,kora);g.e.children[-1].data.polygons.foreach_set('use_smooth',[True]*len(BF))
    for k in range(4):
        fs=[f for f,c in zip(LF,LC) if c==k]
        if not fs:continue
        m=mat('l_%s_%s_%d'%(gat,pora,k),kols[k],.75,0,0,.16,1.2);b=m.node_tree.nodes['Principled BSDF'];b.inputs['Subsurface Weight'].default_value=0
        for n_ in('Transmission Weight',):b.inputs[n_].default_value=0
        nt=m.node_tree
        if not nt.nodes.get('Przeswit'):
            t=nt.nodes.new('ShaderNodeBsdfTranslucent');t.name='Przeswit';src=b.inputs['Base Color'].links;x=nt.nodes.new('ShaderNodeMixShader');x.inputs[0].default_value=.32;out=[q for q in nt.nodes if q.type=='OUTPUT_MATERIAL'][0]
            if src:nt.links.new(src[0].from_socket,t.inputs[0])
            else:t.inputs[0].default_value=b.inputs['Base Color'].default_value
            nt.links.new(b.outputs[0],x.inputs[1]);nt.links.new(t.outputs[0],x.inputs[2]);nt.links.new(x.outputs[0],out.inputs[0])
        v=[];ff=[];
        for f in fs:n=len(v);v+=[LV[i] for i in f];ff.append((n,n+1,n+2,n+3))
        me=bpy.data.meshes.new('l');me.from_pydata(v,[],ff);o=bpy.data.objects.new('l',me);bpy.context.collection.objects.link(o);o.parent=g.e;me.materials.append(m)
    if sn and gat not in IGL:      # czapy sniegu na galeziach
        s=mat('snieg','f2f5fa',.6);v=[];f=[]
        for i,q in enumerate(BF):
            c=[Vector(BV[j]) for j in q];n=(c[1]-c[0]).cross(c[3]-c[0]);l=(c[3]-c[0]).length
            if n.length<1e-7:continue
            n.normalize();m=sum(c,Vector())/4
            if abs(n.z)>.55 and l>.25 and m.z>.8 and R.random()<.75:
                up=Vector((0,0,.035+.02*R.random()));k=len(v);v+=[tuple(x+up) for x in c];f.append((k,k+1,k+2,k+3))
        if f:g.mesh(v,f,s)
    return g
def hash_(s):return sum(ord(c)*(i+3) for i,c in enumerate(s))
_build,_need=build,need
def build(b,kind,floors,seed):
    if 'gat' in b:return drzewo(b['gat'],b['war'],b['pora'])
    seed=b.get('seed',seed);g=_build(b,kind,floors,seed)
    if not b.get('miejsce'):
        dodatki(g,b,kind,floors,seed);blacha=kind in(-1,-2,2,3) and seed%3!=0 or kind in(0,1,4,5) and seed%5==1
        cegla=(seed//3)%8==4
        for o in g.e.children:
            if o.type!='MESH' or not o.data.materials:continue
            n=o.data.materials[0]
            if blacha and n==M.get('dach'):o.data.materials[0]=mat('dachb','c4c4c4',.5,0,0,.05,2)
            if cegla and n==M.get('tynk'):o.data.materials[0]=mat('cegtynk','e6e2da',.85,0,0,.05,2)
    if b.get('zima'):zasniez(g)
    return g
def need(b,zoom):
    if 'gat' in b:H={**{k:v[0] for k,v in GAT.items()},**{k:v[0] for k,v in IGL.items()}}[b['gat']];return math.ceil((H*2.15+3.5)*zoom/2)*2+2
    return _need(b,zoom)
_shot=shot
def shot(p):
    if not bpy.context.scene.get('ulepszone') and bpy.context.scene.view_settings.view_transform!='Raw':ulepsz()
    return _shot(p)
if __name__=='__main__':exec('if True:\n'+_glowny[_glowny.index('\n')+1:])
