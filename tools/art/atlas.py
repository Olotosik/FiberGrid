"""Renderuje modele gry do pojedynczych obrazkow. Uzycie: atlas.py <katalog> <czesc> <ile czesci>"""
import sys,os,math,random;sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from pole import *
OUT,PART,PARTS=sys.argv[1],int(sys.argv[2]),int(sys.argv[3]);ONLY=sys.argv[4] if len(sys.argv)>4 else ''
os.makedirs(OUT,exist_ok=True)
N=16
def house2(L,floors):
    g=G('dom');wall=mat('tynk','e6e2da',.85,0,0,.03,3,.1);pl=mat('cokol','a39a8c',.9,0,0,.14,5,.3);ro=mat('dach','c4c4c4',.7,0,0,.12,2.2)
    wood=mat('drewno','7a4b2c',.6,0,0,.15,4);wh=mat('biel','fbfaf4',.5);br=mat('cegla','a8583f',.85,0,0,.14,7,.2);st=mat('kostka','b9b2a4',.9,0,0,.1,5,.2);gut=mat('rynna','6e6a66',.35,.6)
    W=8.4;H=3.7 if floors==1 else 6.1;R=3.5 if floors==1 else 2.7
    g.box(0,0,0,L+.16,W+.16,.55,pl,.04);g.box(0,0,.5,L,W,H-.5,wall,.03)
    g.prism([(-W/2,H-.02),(W/2,H-.02),(0,H+R-.1)],-L/2,L/2,wall);roof_tiles(g,L,W,H,R,ro)
    px=1.05 if L>10 else .6
    xs=[-L/2+1.5,-L/2+3.4,L/2-1.6]+([-L/2+5.4] if L>13 else [])
    for x in xs:window(g,'S',x,1.35,1.2,1.4,-W/2)
    for y in(-2.2,2.0):window(g,'E',y,1.35,1.25,1.4,L/2)
    if floors==2:
        for x in xs+[px]:window(g,'S',x,3.95,1.2,1.35,-W/2)
        for y in(-2.2,2.0):window(g,'E',y,3.95,1.25,1.35,L/2)
    window(g,'E',0,H+.5,1.15,1.25,L/2)
    g.box(px,-W/2-.95,0,2.9,1.9,.38,st,.04);g.box(px,-W/2-.05,.42,1.25,.14,2.25,wood,.03);g.box(px,-W/2-.13,1.9,.62,.04,.5,mat('szyba','3f6784'))
    for q in(-1.25,1.25):g.box(px+q,-W/2-1.7,.38,.2,.2,2.35,wh,.03)
    g.prism([(px-1.75,2.68),(px+1.75,2.68),(px+1.75,2.8),(px,3.72),(px-1.75,2.8)],-W/2-2.05,-W/2+.05,wh,'y',.02)
    for sd in(-1,1):g.prism([(px,3.74),(px+sd*2.0,2.72),(px+sd*2.0,2.88),(px,3.92)],-W/2-2.2,-W/2+.3,ro,'y',.02)
    g.box(-L/2+2.9,1.0,H+R-1.5,1.0,.85,2.5,br,.03);g.box(-L/2+2.9,1.0,H+R+.95,1.25,1.1,.18,mat('czapa','8b8780'),.03)
    if floors==1:
        dx=-L/2+2.6;g.box(dx,-2.35,H+.85,1.9,2.2,1.5,wall,.02);window(g,'S',dx,H+1.15,1.1,1.0,-3.45)
        for sd in(-1,1):g.prism([(dx,H+3.32),(dx+sd*1.3,H+2.22),(dx+sd*1.3,H+2.38),(dx,H+3.5)],-3.75,-.7,ro,'y',.02)
        g.prism([(dx-.95,H+2.3),(dx+.95,H+2.3),(dx,H+3.2)],-3.44,-1.2,wall,'y')
    g.cyl((-L/2-.5,-W/2-.62,H-.42),.1,L+1,gut,'x',14)
    return g
def barn(L):
    g=G('stodola');wd=mat('tynkd','a9825c',.9,0,0,.2,2.5,.5);dk=mat('deska','6e4c30',.85,0,0,.2,4,.4);ro=mat('dach','c4c4c4',.7,0,0,.12,2.2);pl=mat('cokol','a39a8c',.9,0,0,.14,5,.3)
    W=8;H=3.7;R=3.3;g.box(0,0,0,L+.1,W+.1,.4,pl,.03);g.box(0,0,.35,L,W,H-.35,wd)
    for i in range(int(L/.8)+1):g.box(-L/2+.02+i*(L/int(L/.8)),-W/2-.02,.4,.09,.07,H-.45,dk)
    for i in range(int(W/.8)+1):g.box(L/2+.02,-W/2+i*(W/int(W/.8)),.4,.07,.09,H-.45,dk)
    g.prism([(-W/2,H-.02),(W/2,H-.02),(0,H+R-.1)],-L/2,L/2,wd);roof_tiles(g,L,W,H,R,ro)
    g.box(0,-W/2-.07,.1,3.6,.12,3.15,dk,.02);g.box(0,-W/2-.15,.1,.06,.05,3.15,mat('ciemne','2e2118'))
    for sd in(-1,1):
        x=sd*.9
        g.mesh([(x-.8,-W/2-.17,.3),(x-.62,-W/2-.17,.3),(x+.8,-W/2-.17,3.0),(x+.62,-W/2-.17,3.0)],[(0,1,2,3)],mat('listwa','c9a77c',.8))
    g.box(L/2+.03,0,H+.7,.08,1.1,1.1,dk,.02);return g
def shed(L):
    g=G('szopa');wl=mat('tynks','d5d0c6',.85,0,0,.05,3,.15);ro=mat('dach','c4c4c4',.6,0,0,.08,2.2);dk=mat('brama','8a9299',.5,.2)
    W=5;H=2.6;g.box(0,0,0,L,W,H,wl,.03);g.prism([(-W/2,H-.02),(W/2,H-.02),(0,H+1.2)],-L/2,L/2,wl);roof_tiles(g,L,W,H,1.3,ro,.35,.1)
    n=1 if L<6.5 else 2
    for i in range(n):
        x=(i-(n-1)/2)*3.1;g.box(x,-W/2-.03,.05,2.5,.08,2.1,dk,.02)
        for k in range(4):g.box(x,-W/2-.09,.5+k*.48,2.4,.03,.04,mat('ciemne','2e2118'))
    window(g,'E',0,1.1,.9,.8,L/2);return g
def leafy(seed,kind=0):
    r=random.Random(seed);g=G('drzewo');t=mat('pien','6b4a32',.9,0,0,.2,5,.5);A=[mat('lisca','578f3a',.9,0,0,.3,2.4,1),mat('liscb','6fa845',.9,0,0,.25,2.6,1),mat('liscc','86b84f',.9,0,0,.25,2.6,1)]
    if kind==2:   # sad
        g.cyl((0,0,0),.2,1.7,t,'z',12,.14)
        for i in range(6):
            a=i*1.05+seed;g.ico((math.cos(a)*.9,math.sin(a)*.9,2.6+r.random()*.9),1.0+r.random()*.25,A[1+i%2],4,.9,seed+i)
        g.ico((0,0,3.3),1.2,A[1],4,.9,seed+9);ap=mat('jablko','d3402f',.4)
        for i in range(12):
            a=r.random()*6.3;g.ico((math.cos(a)*1.75,math.sin(a)*1.75,2.2+r.random()*1.6),.13,ap,2)
        return g
    if kind==3:   # krzew
        for i in range(5):
            a=i*1.26+seed;g.ico((math.cos(a)*.75,math.sin(a)*.75,.8+r.random()*.4),.85+r.random()*.3,A[i%3],4,.85,seed+i)
        return g
    tall=1.25 if seed%2 else 1.0
    g.cyl((0,0,0),.32,3.4*tall,t,'z',14,.2)
    for i in range(7):
        a=i*.9+seed;R=1.35+r.random()*.35;g.ico((math.cos(a)*R,math.sin(a)*R,(3.7+r.random()*1.5)*tall),1.25+r.random()*.35,A[0 if i%3==0 else 1],4,.92,seed+i)
    for i in range(3):
        a=i*2.1+seed;g.ico((math.cos(a)*.7,math.sin(a)*.7,(5.6+r.random()*.6)*tall),1.3+r.random()*.2,A[1+i%2],4,.95,seed+i+20)
    g.ico((0,0,4.4*tall),1.9,A[0],4,1.05,seed+30);return g
def spruce(seed):
    r=random.Random(seed);g=G('swierk');t=mat('pien','6b4a32',.9,0,0,.2,5,.5);A=[mat('lisci','2f6b48',.9,0,0,.3,3,1),mat('liscj','3d7f55',.9,0,0,.3,3,1)]
    g.cyl((0,0,0),.26,1.5,t,'z',12);n=8;H=9.5
    for i in range(n):
        f=i/n;rad=2.35*(1-f)**.85+.25;z=1.0+f*(H-2);k=11+i%2
        v=[(0,0,z+2.0-.7*f)];m=2*k
        for j in range(m):
            a=j*math.tau/m+i*.4;q=rad*(1.0 if j%2 else .72)*(1+r.uniform(-.09,.09));v.append((math.cos(a)*q,math.sin(a)*q,z-(.28 if j%2 else 0)))
        v.append((0,0,z+.35))
        g.mesh(v,[(0,j+1,(j+1)%m+1) for j in range(m)]+[(m+1,(j+1)%m+1,j+1) for j in range(m)],A[i%2])
    return g
def popm():
    g=G('pop');con=mat('beton','c9d0d4',.8,0,0,.06,3,.15);wh=mat('panel','eef2f4',.35);dk=mat('grafit','263746',.4,.3);cy=mat('cyjan','2fe0ff',.3,0,4);md=mat('stal','8fa0ab',.35,.6)
    g.box(0,0,0,11,8.6,.3,con,.08);g.box(0,0,.3,9.2,6.8,4.4,wh,.12);g.box(0,0,4.7,9.8,7.4,.35,dk,.06);g.box(0,0,3.6,9.26,6.86,.16,cy)
    g.box(-2.6,-3.43,.35,1.7,.1,2.6,dk,.03);g.box(-2.0,-3.5,1.5,.1,.06,.3,md)
    for i in range(3):
        x=.2+i*1.5;g.box(x,-3.43,.5,1.25,.1,2.6,mat('rack','131c25',.5),.02)
        for k in range(5):g.box(x,-3.5,.85+k*.45,.9,.04,.1,cy if (i+k)%4 else mat('ziel','56f08a',.3,0,4))
    for y in(-1.7,1.2):
        g.box(4.95,y,.45,.9,1.9,1.7,md,.06);g.cyl((5.4,y,1.3),.62,.06,dk,'x',24)
    g.box(-2.4,1,5.05,2,2,.9,md,.06);g.cyl((-2.4,1,5.95),.75,.06,dk,'z',24)
    g.cyl((2.6,.6,5.0),.13,7,md,'z',12)
    for z in(9.2,10.6):g.box(2.6,.35,z,.45,.16,1.2,wh,.04);g.box(2.85,.6,z,.16,.45,1.2,wh,.04)
    g.ico((2.6,.6,12.2),.28,mat('czerw','ff4a3d',.3,0,5),2);return g
def mufam(big):
    g=pole('drewno');k=3.2 if big else 2.6;closure(g,.1,-.75,4.7 if big else 5.0,k);coil(g,0,-.3,3.0,.95,mat('kabel','1c1f22',.6),4);return g
J=[]
def job(name,make,units,px,shadow=True):J.append((name,make,units,px,shadow))
for f in(1,2):
    for li,L in enumerate((9.1,11.0,14.6)):
        for a in range(N):job(f'h{f}{li}_{a}',lambda f=f,L=L,a=a:house2(L,f).place(0,0,-math.pi/4+(a+.5)*math.pi/N),30 if li<2 else 38,8)
for li,L in enumerate((9.0,12.0,17.0)):
    for a in range(N):job(f'b{li}_{a}',lambda L=L,a=a:barn(L).place(0,0,-math.pi/4+(a+.5)*math.pi/N),30 if li<2 else 38,8)
for li,L in enumerate((5.6,8.4)):
    for a in range(N):job(f's{li}_{a}',lambda L=L,a=a:shed(L).place(0,0,-math.pi/4+(a+.5)*math.pi/N),18 if li<1 else 22,8)
for i in range(4):job(f't{i}',lambda i=i:leafy(i+1),21,14)
for i in range(2):job(f'c{i}',lambda i=i:spruce(i+5),17,14)
for i in range(2):job(f'o{i}',lambda i=i:leafy(i+11,2),12,14)
for i in range(2):job(f'k{i}',lambda i=i:leafy(i+21,3),9,14)
job('pd',lambda:pole('drewno').place(0,0,.5),20,16);job('pb',lambda:pole('beton').place(0,0,.5),20,16)
job('m8',lambda:mufam(False),20,20);job('m16',lambda:mufam(True),20,20)
def hubl(k):
    g=hub();g.e.scale=(1,1,k);return g
for i,k in enumerate((.72,.86,1.0)):job(f'hub{i+1}',lambda k=k:hubl(k),44,12)
job('pop',popm,30,12)
for n_,c in(('va','f3b61f'),('vb','f4f6f7'),('vc','2f9fd0')):
    for a in range(16):job(f'{n_}_{a}',lambda c=c,a=a:van(c).place(0,0,a*math.tau/16),10,20)
if __name__=='__main__':
    groups={}
    for j in J:
        if not ONLY or any(j[0].startswith(q) for q in ONLY.split(',')):groups.setdefault(j[0].rsplit('_',1)[0] if '_' in j[0] else j[0],[]).append(j)
    for gname in list(groups)[PART::PARTS]:
        js=groups[gname]
        if all(os.path.exists(f'{OUT}/{j[0]}_m.png') for j in js):continue
        _,make,units,px,_s=js[0];reset();w=int(units*px);S=scene(w,w,28,True);S.render.use_persistent_data=True
        g=make();r0=g.e.rotation_euler[2];step=(math.tau/16 if gname[0]=='v' else math.pi/N)
        bpy.ops.mesh.primitive_plane_add(size=200);pl=bpy.context.object;pl.is_shadow_catcher=True
        camera(0,0,units*.25,units)
        for i,j in enumerate(js):
            g.e.rotation_euler[2]=r0+i*step;S.render.filepath=f'{OUT}/{j[0]}.png';bpy.ops.render.render(write_still=True)
        bpy.data.objects.remove(pl);S.view_settings.view_transform='Raw';S.cycles.samples=6;S.cycles.use_denoising=False;S.cycles.max_bounces=0
        for n,m in M.items():
            nt=m.node_tree;nt.nodes.clear();e=nt.nodes.new('ShaderNodeEmission');o=nt.nodes.new('ShaderNodeOutputMaterial');nt.links.new(e.outputs[0],o.inputs[0])
            e.inputs[0].default_value=((1,0,0,1) if n=='dach' else (0,1,0,1) if n=='tynk' else (0,0,1,1) if n.startswith('lisc') else (0,0,0,1))
        for i,j in enumerate(js):
            g.e.rotation_euler[2]=r0+i*step;S.render.filepath=f'{OUT}/{j[0]}_m.png';bpy.ops.render.render(write_still=True)
        print('ok',gname,flush=True)
    print('gotowe')
