from models import *
def tube(g,pts,r,m,n=10):
    cu=bpy.data.curves.new('c','CURVE');cu.dimensions='3D';cu.bevel_depth=r;cu.bevel_resolution=4;cu.use_fill_caps=True
    s=cu.splines.new('POLY');s.points.add(len(pts)-1)
    for p,q in zip(s.points,pts):p.co=(*q,1)
    o=bpy.data.objects.new('c',cu);bpy.context.collection.objects.link(o);o.parent=g.e;cu.materials.append(m);return o
def sag(a,b,d,n=24):
    return [tuple(a[k]+(b[k]-a[k])*i/n-(d*4*(i/n)*(1-i/n) if k==2 else 0) for k in range(3)) for i in range(n+1)]
def pole(kind='beton'):
    """Slup z hakami. Trasa wzdluz x; swiatlowod na wysokosci 6.6 m, prad wyzej."""
    g=G('slup')
    if kind=='beton':
        m=mat('zelbet','b9b6ac',.9,0,0,.08,5,.25);g.box(0,0,0,.55,.55,.25,mat('cokol','a39a8c'),.04)
        v=[(-.21,-.17,0),(.21,-.17,0),(.21,.17,0),(-.21,.17,0),(-.12,-.1,9),(.12,-.1,9),(.12,.1,9),(-.12,.1,9)]
        g.mesh(v,[(0,1,2,3),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],m,.03)
    else:
        g.cyl((0,0,0),.19,9,mat('drslup','6f4c33',.85,0,0,.22,3,.5),'z',20,.13)
    st=mat('ocynk','a9b2b8',.35,.8);iz=mat('izol','7a3b22',.25)
    g.box(0,0,8.35,.12,1.9,.12,st,.02)
    for y in(-.8,-.35,.35,.8):g.cyl((0,y,8.47),.045,.12,st);g.cyl((0,y,8.56),.09,.16,iz,'z',16,.06)
    g.box(0,-.17,6.48,.3,.12,.26,st,.02);return g
def clamp(g,x,y,z,dx):
    """Uchwyt odciagowy: spirala i klin."""
    st=mat('ocynk','a9b2b8',.35,.8);bl=mat('plastik','33383d',.6)
    tube(g,[(x,y,z),(x+dx*.32,y,z-.01)],.018,st);g.cyl((x+dx*.32 if dx>0 else x+dx*.95,y,z-.03),.055,.62,bl,'x',18,.035 if dx>0 else .055,.01)
def closure(g,x,y,z,k=1.0):
    """Mufa kopulkowa z portami na dole i swiecacym pierscieniem gry."""
    bk=mat('mufa','2a2f34',.42);rb=mat('mufar','1a1d20',.7);st=mat('ocynk','a9b2b8');cy=mat('cyjan','2fe0ff',.3,0,4)
    g.cyl((x,y,z),.2*k,.62*k,bk,'z',32,.17*k,.02)
    bm=bmesh.new();bmesh.ops.create_uvsphere(bm,u_segments=32,v_segments=16,radius=.17*k)
    me=bpy.data.meshes.new('k');bm.to_mesh(me);bm.free();o=bpy.data.objects.new('k',me);bpy.context.collection.objects.link(o);o.parent=g.e;o.location=(x,y,z+.62*k);me.materials.append(bk)
    for p in me.polygons:p.use_smooth=True
    for i in range(10):
        a=i*math.tau/10;g.box(x+math.cos(a)*.195*k,y+math.sin(a)*.195*k,z+.12*k,.03*k,.03*k,.46*k,bk,0,a)
    g.cyl((x,y,z-.03*k),.255*k,.1*k,rb,'z',32,None,.015);g.cyl((x,y,z+.075*k),.225*k,.035*k,cy,'z',32)
    for i in range(6):
        a=i*math.tau/6;g.cyl((x+math.cos(a)*.13*k,y+math.sin(a)*.13*k,z-.16*k),.042*k,.14*k,rb,'z',14)
    g.box(x,y+.2*k,z+.3*k,.12*k,.16*k,.08*k,st,.01)
def coil(g,x,y,z,r,m,turns=4):
    """Zapas kabla zwiniety na krzyzaku."""
    st=mat('ocynk','a9b2b8')
    g.box(x,y+.03,z,1.7*r,.04,.07,st);g.box(x,y+.03,z-.85*r+.03,.07,.04,1.7*r,st)
    for t in range(turns):
        rr=r-.055*(t%3);pts=[(x+math.cos(a*math.tau/48)*rr,y-.03-t*.05,z+.03+math.sin(a*math.tau/48)*rr) for a in range(49)];tube(g,pts,.022,m)
FIB=lambda:mat('swiatlowod','17c4ea',.35,0,.45)
