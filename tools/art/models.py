import bpy, bmesh, math, sys
from mathutils import Vector, Matrix
M={}
def mat(n,c,rough=.7,metal=0,emit=0,noise=0,scale=6,bump=0):
    if n in M: return M[n]
    m=bpy.data.materials.new(n);m.use_nodes=True;nt=m.node_tree;b=nt.nodes['Principled BSDF']
    rgb=[((int(c[i:i+2],16)/255+.055)/1.055)**2.4 if int(c[i:i+2],16)>10 else int(c[i:i+2],16)/255/12.92 for i in(0,2,4)]
    b.inputs['Base Color'].default_value=(*rgb,1);b.inputs['Roughness'].default_value=rough;b.inputs['Metallic'].default_value=metal
    if emit:
        b.inputs['Emission Color'].default_value=(*rgb,1);b.inputs['Emission Strength'].default_value=emit
    if noise or bump:
        t=nt.nodes.new('ShaderNodeTexNoise');t.inputs['Scale'].default_value=scale;t.inputs['Detail'].default_value=4
        co=nt.nodes.new('ShaderNodeTexCoord');nt.links.new(co.outputs['Object'],t.inputs['Vector'])
        if noise:
            r=nt.nodes.new('ShaderNodeValToRGB');r.color_ramp.elements[0].position=.3;r.color_ramp.elements[1].position=.7
            r.color_ramp.elements[0].color=(*[x*(1-noise) for x in rgb],1);r.color_ramp.elements[1].color=(*[min(1,x*(1+noise)) for x in rgb],1)
            nt.links.new(t.outputs['Fac'],r.inputs['Fac']);nt.links.new(r.outputs['Color'],b.inputs['Base Color'])
        if bump:
            u=nt.nodes.new('ShaderNodeBump');u.inputs['Strength'].default_value=bump;u.inputs['Distance'].default_value=.05
            nt.links.new(t.outputs['Fac'],u.inputs['Height']);nt.links.new(u.outputs['Normal'],b.inputs['Normal'])
    M[n]=m;return m
class G:
    """Grupa obiektow pod jednym rodzicem."""
    def __init__(s,name):
        s.e=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(s.e)
    def mesh(s,vs,fs,m,bevel=0,smooth=False):
        me=bpy.data.meshes.new('m');me.from_pydata(vs,[],fs);me.update()
        bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(me);bm.free()
        o=bpy.data.objects.new('o',me);bpy.context.collection.objects.link(o);o.parent=s.e;me.materials.append(m)
        if bevel:
            b=o.modifiers.new('b','BEVEL');b.width=bevel;b.segments=3;b.limit_method='ANGLE';b.angle_limit=.6
        if smooth or bevel:
            for p in me.polygons:p.use_smooth=True
            if bevel:
                w=o.modifiers.new('w','WEIGHTED_NORMAL');w.keep_sharp=True
        return o
    def box(s,x,y,z,dx,dy,dz,m,bevel=0,rot=0):
        h=[(-dx/2,-dy/2),(dx/2,-dy/2),(dx/2,dy/2),(-dx/2,dy/2)]
        c,q=math.cos(rot),math.sin(rot);h=[(x+a*c-b*q,y+a*q+b*c) for a,b in h]
        return s.mesh([(a,b,z) for a,b in h]+[(a,b,z+dz) for a,b in h],[(0,1,2,3),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],m,bevel)
    def cyl(s,p,r,h,m,axis='z',n=28,r2=None,bevel=0):
        r2=r if r2 is None else r2;v=[]
        for k,(rr,t) in enumerate(((r,0),(r2,h))):
            for i in range(n):
                a=2*math.pi*i/n;u,w=rr*math.cos(a),rr*math.sin(a)
                q={'z':(u,w,t),'y':(u,t,w),'x':(t,u,w)}[axis];v.append((p[0]+q[0],p[1]+q[1],p[2]+q[2]))
        f=[tuple(range(n)),tuple(range(n,2*n))]+[(i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n)]
        o=s.mesh(v,f,m,bevel)
        for i,pl in enumerate(o.data.polygons):pl.use_smooth=i>1 or bool(bevel)
        return o
    def prism(s,prof,x0,x1,m,axis='x',bevel=0):
        """Profil (a,z) wyciagniety wzdluz osi."""
        n=len(prof);v=[((x,a,z) if axis=='x' else (a,x,z)) for x in(x0,x1) for a,z in prof]
        return s.mesh(v,[tuple(range(n)),tuple(range(n,2*n))]+[(i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n)],m,bevel)
    def ico(s,p,r,m,sub=3,sq=1,seed=0):
        bm=bmesh.new();bmesh.ops.create_icosphere(bm,subdivisions=sub,radius=r);import mathutils
        for v in bm.verts:
            k=1+.16*mathutils.noise.noise(v.co*1.6/r+Vector((seed,seed*2,0)));v.co=Vector((v.co.x*k,v.co.y*k,v.co.z*k*sq))+Vector(p)
        me=bpy.data.meshes.new('i');bm.to_mesh(me);bm.free();o=bpy.data.objects.new('i',me);bpy.context.collection.objects.link(o);o.parent=s.e;me.materials.append(m)
        for q in me.polygons:q.use_smooth=True
        return o
    def place(s,x=0,y=0,rot=0,k=1):
        s.e.location=(x,y,0);s.e.rotation_euler=(0,0,rot);s.e.scale=(k,k,k);return s
def window(g,face,u,z,w=1.05,h=1.25,at=0,lit=False):
    """face: 'S' (y=at, patrzy na -y) lub 'E' (x=at, patrzy na +x)."""
    fr=mat('rama','f7f7f2',.5);gl=mat('szyba','3f6784',.12,.1);si=mat('parapet','cfc8b8',.7)
    if face=='S':
        g.box(u,at-.03,z-.09,w+.2,.12,h+.18,fr,.02);g.box(u,at-.075,z,w,.06,h,gl);g.box(u,at-.115,z,.07,.03,h,fr);g.box(u,at-.115,z+h*.62,w,.03,.06,fr);g.box(u,at-.13,z-.16,w+.34,.24,.08,si,.02)
    else:
        g.box(at+.03,u,z-.09,.12,w+.2,h+.18,fr,.02);g.box(at+.075,u,z,.06,w,h,gl);g.box(at+.115,u,z,.03,.07,h,fr);g.box(at+.115,u,z+h*.62,.03,w,.06,fr);g.box(at+.13,u,z-.16,.24,w+.34,.08,si,.02)
def roof_tiles(g,L,W,z,rise,m,over=.55,th=.16):
    """Dwuspadowy dach z rzedami dachowek, kalenica wzdluz x."""
    n=11
    for sd in(-1,1):
        y0,z0=sd*(W/2+over),z-rise*over/(W/2);y1,z1=0,z+rise
        for i in range(n):
            a,b=i/n,(i+1.12)/n if i<n-1 else 1
            p=lambda t,o:(y0+(y1-y0)*t,z0+(z1-z0)*t+o)
            q=[p(a,.10),p(b,.02),p(b,.02+th),p(a,.10+th)]
            g.prism(q,-L/2-over,L/2+over,m,'x',.02)
        for x in range(int((L+2*over)/.55)+1):
            xx=-L/2-over+.05+x*.55
            if xx<L/2+over-.02:
                q=[(y0,z0+.2),(y1,z1+.14),(y1,z1+.235),(y0,z0+.295)];g.prism(q,xx,xx+.1,m,'x')
    g.cyl((-L/2-over,0,z+rise+.1),.17,L+2*over,m,'x',16)
def house(wc='f4e7c6',rc='b8482f'):
    g=G('dom');wall=mat('tynk'+wc,wc,.85,0,0,.04,3,.12);pl=mat('cokol','a39a8c',.9,0,0,.14,5,.3);ro=mat('dach'+rc,rc,.62,0,0,.16,2.2)
    wood=mat('drewno','7a4b2c',.6,0,0,.15,4);wh=mat('biel','fbfaf4',.5);br=mat('cegla','a8583f',.85,0,0,.14,7,.2);st=mat('kostka','b9b2a4',.9,0,0,.1,5,.2);gut=mat('rynna','6e6a66',.35,.6)
    L,W,H=11,8.4,3.7;R=3.5
    g.box(0,0,0,L+.16,W+.16,.55,pl,.04);g.box(0,0,.5,L,W,H-.5,wall,.03)
    g.prism([(-W/2,H-.02),(W/2,H-.02),(0,H+R-.1)],-L/2,L/2,wall)
    roof_tiles(g,L,W,H,R,ro)
    for x in(-3.9,-1.9,3.7):window(g,'S',x,1.45,1.15,1.35,-W/2)
    for y in(-2.2,2.0):window(g,'E',y,1.45,1.2,1.35,L/2)
    window(g,'E',0,H+.55,1.15,1.3,L/2)
    # ganek
    px=1.05;g.box(px,-W/2-.95,0,2.9,1.9,.38,st,.04);g.box(px,-W/2-2.1,0,2.0,.5,.19,st,.03)
    g.box(px,-W/2-.05,.42,1.2,.14,2.25,wood,.03);g.box(px+.32,-W/2-.15,1.45,.1,.1,.24,mat('klamka','d8c27a',.25,.9));g.box(px,-W/2-.13,1.9,.62,.04,.5,mat('szyba','3f6784'))
    for q in(-1.25,1.25):g.box(px+q,-W/2-1.7,.38,.2,.2,2.35,wh,.03)
    g.prism([(px-1.75,2.68),(px+1.75,2.68),(px+1.75,2.8),(px,3.72),(px-1.75,2.8)],-W/2-2.05,-W/2+.05,wh,'y',.02)
    for sd in(-1,1):
        g.prism([(px,3.74),(px+sd*2.0,2.72),(px+sd*2.0,2.88),(px,3.92)],-W/2-2.2,-W/2+.3,ro,'y',.02)
    # komin, lukarna, rynny
    g.box(-2.6,1.0,H+2.0,1.0,.85,2.5,br,.03);g.box(-2.6,1.0,H+4.45,1.25,1.1,.18,mat('czapa','8b8780'),.03)
    for q in(-.22,.22):g.cyl((-2.6+q,1.0,H+4.6),.14,.35,mat('kom','5b3a30'))
    dx=-2.9;g.box(dx,-2.35,H+.85,1.9,2.2,1.5,wall,.02);window(g,'S',dx,H+1.15,1.1,1.0,-3.45)
    for sd in(-1,1):g.prism([(dx,H+3.32),(dx+sd*1.3,H+2.22),(dx+sd*1.3,H+2.38),(dx,H+3.5)],-3.75,-.7,ro,'y',.02)
    g.prism([(dx-.95,H+2.3),(dx+.95,H+2.3),(dx,H+3.2)],-3.44,-1.2,wall,'y')
    g.cyl((-L/2-.5,-W/2-.62,H-.42),.1,L+1,gut,'x',14)
    g.cyl((L/2-.12,-W/2-.12,.1),.075,H-.3,gut,'z',12)
    # przylacze swiatlowodowe
    cy=mat('cyjan','2fe0ff',.3,0,4);g.box(L/2+.1,-3.55,1.7,.22,.55,.75,mat('szafka','e9eef2',.35),.04);g.box(L/2+.225,-3.55,2.2,.03,.34,.07,cy)
    # ogrod
    he=mat('zywoplot','4f8a3c',.9,0,0,.3,9,.8);fl=[mat('kw1','e2574c'),mat('kw2','f2c23e'),mat('kw3','f5f1fa')]
    for i in range(3):g.ico((-4.7+i*1.25,-W/2-1.05,.42),.62,he,3,.82,i)
    import random;r=random.Random(4)
    for i in range(16):g.ico((3.0+r.random()*2.6,-W/2-.75-r.random()*.5,.3+r.random()*.12),.13,fl[i%3],2)
    g.box(4.3,-W/2-1.0,0,3.0,1.0,.16,mat('ziemia','6a4a33',.95,0,0,.2,8,.6),.04)
    for i in range(5):g.box(px+.1*(i%2)-.05,-W/2-2.95-i*.78,0,1.25,.62,.07,st,.05)
    return g
def tree(x,y,s=1,seed=0):
    g=G('drzewo');t=mat('pien','6b4a32',.9,0,0,.2,5,.5);a=mat('lisc','5f9e3f',.85,0,0,.28,2.4,1);b=mat('lisc2','74b04a',.85,0,0,.25,2.6,1)
    g.cyl((0,0,0),.28,2.6,t,'z',12,.18)
    for i,(p,r) in enumerate((((0,0,4.0),1.9),((.95,-.5,3.4),1.35),((-1.0,.2,3.5),1.35),((.1,-1.0,3.5),1.3),((.1,.2,5.2),1.35))):g.ico(p,r,b if i in(3,4) else a,4,.92,seed+i)
    return g.place(x,y,seed,s)
def van(body='f3b61f'):
    """Bus skierowany w strone +x."""
    g=G('bus');p=mat('lakier'+body,body,.28,.05);wh=mat('lakb','f4f6f7',.3);gl=mat('szybab','1f3546',.06,.2);bl=mat('guma','1d1f22',.85);me=mat('felga','c3c9cd',.25,.9);dk=mat('plastik','33383d',.6);cy=mat('cyjanm','18b6d8',.35)
    W=2.05
    pr=[(-2.75,.5),(2.62,.5),(2.78,.72),(2.74,1.18),(2.5,1.34),(1.72,1.52),(1.08,2.52),(.82,2.66),(-2.6,2.66),(-2.75,2.5)]
    g.prism(pr,-W/2,W/2,p,'y',.09)
    # szyby
    g.mesh([(1.76,-.86,1.6),(1.76,.86,1.6),(1.17,.78,2.5),(1.17,-.78,2.5)],[(0,1,2,3)],gl);o=g.e.children[-1];o.location=(.035,0,.02)
    for sd in(-1,1):
        y=sd*(W/2+.012);q=[(1.58,1.5),(1.02,2.38),(.22,2.38),(.22,1.5)]
        g.mesh([(a,y,z) for a,z in q],[(0,1,2,3)],gl)
        g.box(-1.25,sd*(W/2+.012),1.42,2.7,.02,.34,cy);g.box(-1.25,sd*(W/2+.012),1.2,2.7,.02,.12,wh)
        for x in(.12,-1.35):g.box(x,sd*(W/2+.004),.75,.03,.02,1.75,dk)
        g.box(-.1,sd*(W/2+.03),1.32,.26,.05,.06,dk,.01);g.box(1.5,sd*(W/2+.2),1.5,.16,.3,.34,dk,.04)
        for x in(1.75,-1.72):
            g.cyl((x,sd*(W/2)-(.26 if sd>0 else -.0)-(.0 if sd>0 else .04),.44),.44,.3,bl,'y',32,None,.05)
            g.cyl((x,sd*(W/2+.03)-(.03 if sd<0 else 0),.44),.25,.03,me,'y',24)
        g.box(2.74,sd*.72,.86,.1,.42,.2,mat('lampa','fff7dd',.15,0,2.2),.04);g.box(-2.76,sd*.86,1.0,.05,.2,.5,mat('tyl','c7261e',.3,0,.8),.02)
    g.box(2.76,0,.86,.08,.86,.22,dk,.03);g.box(2.8,0,.52,.14,W-.1,.24,dk,.05);g.box(-2.8,0,.52,.14,W-.1,.24,dk,.05)
    # dach: drabina i kogut
    al=mat('alu','d5dade',.3,.8)
    for y in(-.62,-.12):g.box(-.95,y,2.86,3.3,.07,.09,al)
    for i in range(9):g.box(-2.45+i*.375,-.37,2.88,.06,.5,.05,al)
    for x in(-2.2,.2):g.box(x,0,2.66,.08,1.7,.1,dk);g.box(x,-.37,2.72,.07,.6,.14,dk)
    g.box(.5,0,2.68,.32,1.25,.1,dk,.03);g.box(.5,0,2.78,.24,1.1,.17,mat('kogut','ff9a1a',.2,0,3.5),.06)
    g.cyl((-1.0,.52,2.95),.42,.0001+.34,mat('zwoj','20262b',.5),'z',28);g.cyl((-1.0,.52,2.9),.5,.06,mat('szpula','c98f4e',.7),'z',28);g.cyl((-1.0,.52,3.28),.5,.06,mat('szpula','c98f4e'),'z',28);g.cyl((-1.0,.52,3.0),.44,.05,mat('cyjan','2fe0ff',.3,0,4),'z',28)
    return g
def hub():
    g=G('hub');con=mat('beton','c9d0d4',.8,0,0,.06,3,.15);wh=mat('panel','eef2f4',.35);gl=mat('szklo','2f6f94',.06,.35);cy=mat('cyjan','2fe0ff',.3,0,4);dk=mat('grafit','263746',.4,.3);md=mat('stal','8fa0ab',.35,.6)
    def r(z,s,h,m,b=.15):return g.box(0,0,z,s,s,h,m,b)
    r(0,17,.3,mat('chodnik','bdb8ab',.9,0,0,.08,4,.2),.08);r(.3,14.4,.35,con,.1)
    r(.65,12.2,7.6,gl,.1)
    for i in range(4):r(.65+i*2.35,12.75,.42,wh,.08)
    r(.62,12.45,.1,cy,0)
    for sx in(-1,1):
        for sy in(-1,1):g.box(sx*6.05,sy*6.05,.6,1.0,1.0,7.95,wh,.12)
    for k in(-3.6,-1.2,1.2,3.6):
        g.box(k,-6.14,1.0,.12,.1,7.0,md);g.box(6.14,k,1.0,.1,.12,7.0,md)
    r(8.1,13.1,.55,wh,.04);r(8.6,11.9,.12,mat('dachp','a9b5bc',.8,0,0,.08,5),0)
    for s_,w,d,x,y in((1,12.94,.26,0,-6.34),(1,12.94,.26,0,6.34),(1,.26,12.42,6.34,0),(1,.26,12.42,-6.34,0)):g.box(x,y,8.55,w,d,.5,wh,0)
    # wejscie
    g.box(1.9,-6.75,.65,4.2,1.4,.18,con,.04);g.box(1.9,-6.6,3.35,4.6,1.7,.24,wh,.06);g.box(1.9,-7.42,3.4,4.3,.06,.12,cy)
    for q in(-1,0,1):g.box(1.9+q*1.05,-6.2,.7,.95,.1,2.6,mat('drzwi','4f94b8',.05,.3),.03)
    # rdzen serwerowy
    g.box(0,0,8.7,5.4,5.4,.5,wh,.1);g.box(0,0,9.15,4.7,4.7,.12,cy)
    g.box(0,0,9.2,3.9,3.9,6.2,dk,.16)
    for i in range(6):
        z=9.75+i*.92;g.box(0,-1.96,z,3.2,.06,.5,mat('rack','131c25',.5));g.box(1.96,0,z,.06,3.2,.5,mat('rack','131c25'))
        for k in range(5):
            m=cy if (i*5+k*3)%7 else mat('ziel','56f08a',.3,0,4)
            g.box(-1.2+k*.5,-2.0,z+.17,.26,.05,.14,m);g.box(2.0,-1.2+k*.5,z+.17,.05,.26,.14,m)
    g.box(0,0,15.4,4.1,4.1,.22,wh,.08);g.box(0,0,15.6,2.6,2.6,.1,cy)
    g.cyl((1.0,1.0,15.6),.09,4.2,md,'z',12);g.ico((1.0,1.0,19.9),.26,mat('czerw','ff4a3d',.3,0,5),2)
    # klimatyzacja i anteny
    for x,y in((-4.3,-3.9),(-4.3,-.9),(4.2,3.6)):
        g.box(x,y,8.7,2.1,2.1,1.2,md,.08);g.cyl((x,y,9.88),.8,.08,dk,'z',28);g.cyl((x,y,9.93),.22,.06,wh,'z',16)
    g.cyl((4.2,-3.9,8.7),.12,1.5,md,'z',12)
    bm=bmesh.new();bmesh.ops.create_uvsphere(bm,u_segments=32,v_segments=16,radius=1.5);bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.co.z>-.75],context='VERTS')
    me_=bpy.data.meshes.new('d');bm.to_mesh(me_);bm.free();o=bpy.data.objects.new('d',me_);bpy.context.collection.objects.link(o);o.parent=g.e;me_.materials.append(wh);o.rotation_euler=(math.radians(52),0,math.radians(40));o.location=(4.2,-3.9,11.2)
    s=o.modifiers.new('s','SOLIDIFY');s.thickness=.06
    for p in me_.polygons:p.use_smooth=True
    # porty kablowe
    for k in(-4.4,-3.2):g.box(k,-6.5,.65,.8,.7,1.5,dk,.06);g.box(k,-6.87,1.7,.5,.04,.12,cy)
    he=mat('zywoplot','4f8a3c')if 'zywoplot' in M else mat('zywoplot','4f8a3c',.9,0,0,.3,9,.8)
    for i in range(6):g.ico((7.6,-5.5+i*1.15,.72),.62,he,3,.85,i+5)
    for i in range(4):g.ico((-7.3+i*1.1+(-0),-7.6,.7),.58,he,3,.85,i+15)
    return g
def scene(w,h,samples=64,transparent=False):
    s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.device='CPU';s.cycles.samples=samples;s.cycles.use_denoising=True;s.cycles.max_bounces=5
    s.render.resolution_x,s.render.resolution_y=w,h;s.render.film_transparent=transparent;s.view_settings.view_transform='Standard';s.view_settings.look='None'
    wd=bpy.data.worlds.new('w');s.world=wd;wd.use_nodes=True;b=wd.node_tree.nodes['Background'];b.inputs[0].default_value=(.62,.78,1,1);b.inputs[1].default_value=.6
    L=bpy.data.lights.new('s','SUN');L.energy=2.7;L.angle=.06;L.color=(1,.93,.8);o=bpy.data.objects.new('s',L);bpy.context.collection.objects.link(o)
    o.rotation_euler=Vector((.62,.28,-1)).to_track_quat('-Z','Y').to_euler()
    return s
def camera(cx,cy,cz,units):
    """units: szerokosc kadru w jednostkach gry (1 m wzdluz osi = 1)."""
    c=bpy.data.cameras.new('c');c.type='ORTHO';c.ortho_scale=units*math.sqrt(2/3);o=bpy.data.objects.new('c',c);bpy.context.collection.objects.link(o)
    d=Vector((1,-1,1)).normalized();o.location=Vector((cx,cy,cz))+d*120;o.rotation_euler=d.to_track_quat('Z','Y').to_euler();c.clip_end=500;bpy.context.scene.camera=o;return o
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True);M.clear()
