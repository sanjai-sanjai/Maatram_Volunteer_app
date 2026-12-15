"""Builds the School Visit campus (one coherent place, metres, X east / Y north / Z up), bakes its
light with Cycles and writes: world.glb, props.glb, lm_*.png, campus.json (colliders, places, props, probes).
blender -b -P world.py -- <polyhaven dir> <out dir> [nobake|preview]"""
import bpy,bmesh,sys,os,math,json,random
import numpy as np
from mathutils import Vector,Matrix,bvhtree
argv=sys.argv[sys.argv.index('--')+1:]; PH,OUT=argv[:2]; MODE=argv[2] if len(argv)>2 else 'bake'
random.seed(7); bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene; os.makedirs(OUT,exist_ok=True)
F=.45; H=3.5; SL=.15; FL=H+SL
COL=dict(cream='#e3c894',maroon='#8c3a2e',white='#e6e1d6',ceil='#e9e4d8',tile='#8e857a',ground='#b98c62',road='#5b5a5a',path='#b09a82',roof='#8d877f',green='#2f4a3c',wood='#7a4a28',iron='#2a2c2e',glass='#39424a',stage='#9a6b42',grass='#6f7f3c',board='#24463a',blue='#2f5d9c',kerb='#c9c4b8',tank='#1d1f22',solar='#22335c',skirt='#6d2c24',wallroom='#ecd9ac',dado='#b5685a',steel='#9ba0a3',field='#7c9440',screen='#0c0d10',yellow='#e2a21c',rubber='#202124')
def lin(h): c=[int(h[i:i+2],16)/255 for i in(1,3,5)]; return [x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in c]
class Geo:
    def __init__(s): s.f={}
    def quad(s,g,m,p,n,uv=None):
        p=[Vector(q) for q in p]; nn=(p[1]-p[0]).cross(p[2]-p[0])
        if nn.dot(Vector(n))<0: p=p[::-1]; uv=uv[::-1] if uv else None
        if uv is None:
            a=max(range(3),key=lambda i:abs(n[i])); uv=[(q.y,q.z) if a==0 else (q.x,q.z) if a==1 else (q.x,q.y) for q in p]
        s.f.setdefault(g,[]).append((m,p,uv))
G=Geo(); SOL=[]; PLACE={}; PROPS={}; SIGNS={}; ROOMS=[]
def solid(x0,x1,y0,y1,z0,z1): SOL.append([round(v,3) for v in(min(x0,x1),max(x0,x1),min(y0,y1),max(y0,y1),z0,z1)])
def box(g,m,x0,x1,y0,y1,z0,z1,skip='',col=False):
    x0,x1=min(x0,x1),max(x0,x1); y0,y1=min(y0,y1),max(y0,y1)
    if 'w' not in skip: G.quad(g,m,[(x0,y0,z0),(x0,y1,z0),(x0,y1,z1),(x0,y0,z1)],(-1,0,0))
    if 'e' not in skip: G.quad(g,m,[(x1,y0,z0),(x1,y1,z0),(x1,y1,z1),(x1,y0,z1)],(1,0,0))
    if 's' not in skip: G.quad(g,m,[(x0,y0,z0),(x1,y0,z0),(x1,y0,z1),(x0,y0,z1)],(0,-1,0))
    if 'n' not in skip: G.quad(g,m,[(x0,y1,z0),(x1,y1,z0),(x1,y1,z1),(x0,y1,z1)],(0,1,0))
    if 't' not in skip: G.quad(g,m,[(x0,y0,z1),(x1,y0,z1),(x1,y1,z1),(x0,y1,z1)],(0,0,1))
    if 'b' not in skip: G.quad(g,m,[(x0,y0,z0),(x1,y0,z0),(x1,y1,z0),(x0,y1,z0)],(0,0,-1))
    if col: solid(x0,x1,y0,y1,z0,z1)
def sign(id,p,n,w,h,g='bldg'):
    """p = centre, n = facing; painted at run time"""
    n=Vector(n); r=Vector((0,0,1)).cross(n).normalized(); u=Vector((0,0,1)); p=Vector(p); q=[p-r*w/2-u*h/2,p+r*w/2-u*h/2,p+r*w/2+u*h/2,p-r*w/2+u*h/2]
    G.quad(g,'sign_'+id,q,n,[(0,0),(1,0),(1,1),(0,1)]); SIGNS[id]=[w,h]
def prop(k,x,y,z,r=0,s=1): PROPS.setdefault(k,[]).append([round(v,3) for v in(x,y,z,r,s)])
class Block:
    """two-storey wing; local u along the corridor, d away from the courtyard"""
    def __init__(s,fu,g='bldg'): s.m=fu; s.g=g
    def P(s,u,d,z): x,y=s.m(u,d); return (x,y,z)
    def N(s,du,dd): a=s.m(0,0); b=s.m(du,dd); return (b[0]-a[0],b[1]-a[1],0)
    def box(s,m,u0,u1,d0,d1,z0,z1,col=False,skip='',g=None):
        a=s.m(u0,d0); b=s.m(u1,d1); box(g or s.g,m,a[0],b[0],a[1],b[1],z0,z1,skip,col)
    def flat(s,m,u0,u1,d0,d1,z,up=1,g=None): G.quad(g or s.g,m,[s.P(u0,d0,z),s.P(u1,d0,z),s.P(u1,d1,z),s.P(u0,d1,z)],(0,0,up))
    def wall(s,ax,c,a0,a1,z0,z1,t,holes,fr,bk,split=1.15,gf=None,gb=None):
        """ax 'u': runs along u at d=c..c+t ; 'd': runs along d at u=c..c+t. fr/bk=(low,high) paint of the two faces."""
        Z=sorted({z0,z1,*[h[2] for h in holes],*[h[3] for h in holes],*([z0+split] if z0+split<z1 else [])}); A=sorted({a0,a1,*[h[0] for h in holes],*[h[1] for h in holes]})
        pt=(lambda a,o,z:s.P(a,c+o,z)) if ax=='u' else (lambda a,o,z:s.P(c+o,a,z)); nf,nb=(s.N(0,-1),s.N(0,1)) if ax=='u' else (s.N(-1,0),s.N(1,0))
        for i in range(len(A)-1):
            for j in range(len(Z)-1):
                a,b,y,z=A[i],A[i+1],Z[j],Z[j+1]; mid=((a+b)/2,(y+z)/2)
                if any(h[0]<mid[0]<h[1] and h[2]<mid[1]<h[3] for h in holes): continue
                lo=mid[1]<z0+split
                if fr: G.quad(gf or s.g,fr[0 if lo else 1],[pt(a,0,y),pt(b,0,y),pt(b,0,z),pt(a,0,z)],nf)
                if bk: G.quad(gb or s.g,bk[0 if lo else 1],[pt(a,t,y),pt(b,t,y),pt(b,t,z),pt(a,t,z)],nb)
        for h in holes:
            a,b,y,z=h[:4]; e=s.N(1,0) if ax=='u' else s.N(0,1); ne=tuple(-v for v in e)
            G.quad(s.g,'white',[pt(a,0,y),pt(a,t,y),pt(a,t,z),pt(a,0,z)],e); G.quad(s.g,'white',[pt(b,0,y),pt(b,t,y),pt(b,t,z),pt(b,0,z)],ne); G.quad(s.g,'white',[pt(a,0,z),pt(b,0,z),pt(b,t,z),pt(a,t,z)],(0,0,-1))
            if y>z0+.05: G.quad(s.g,'white',[pt(a,0,y),pt(b,0,y),pt(b,t,y),pt(a,t,y)],(0,0,1))
        for i in range(len(A)-1):
            m=(A[i]+A[i+1])/2
            if not any(h[0]<m<h[1] and h[2]<z0+.1 for h in holes):
                p,q=pt(A[i],0,0),pt(A[i+1],t,0); solid(p[0],q[0],p[1],q[1],z0,z1)
    def window(s,u0,u1,d,z0,z1,side,dark=True,open_=False):
        """iron bars, green frame, wooden shutters; side -1 = seen from the corridor"""
        t=.05; o=d
        for a,b in((u0,u0+t),(u1-t,u1),((u0+u1)/2-t/2,(u0+u1)/2+t/2)): s.box('green',a,b,o,o+.07,z0,z1)
        for a,b in((z0,z0+t),(z1-t,z1),(z0+(z1-z0)*.7,z0+(z1-z0)*.7+t)): s.box('green',u0,u1,o,o+.07,a,b)
        n=int((u1-u0)/.13)
        for i in range(1,n): u=u0+(u1-u0)*i/n; s.box('iron',u-.008,u+.008,o+.025,o+.041,z0,z1,skip='tb')
        if dark: G.quad(s.g,'glass',[s.P(u0,o+.1*-side,z0),s.P(u1,o+.1*-side,z0),s.P(u1,o+.1*-side,z1),s.P(u0,o+.1*-side,z1)],s.N(0,side))
        for k in(0,1):   # shutters folded back on the wall
            a=u0-.02 if k==0 else u1+.02; w=(u1-u0)*.42*(-1 if k==0 else 1); dd=(d-.10,d-.07) if side<0 else (d+.17,d+.2); s.box('green',a,a+w,dd[0],dd[1],z0,z0+(z1-z0)*.7)
    def door(s,u0,u1,d,z0,h=2.15,mat='green'):
        s.box(mat,u0,u1,d+.04,d+.09,z0,z0+h)
        for k in range(2):
            a=u0+.08+k*(u1-u0)/2; b=a+(u1-u0)/2-.16
            for z in((.15,.95),(1.1,1.95)): s.box(mat,a,b,d+.02,d+.05,z0+z[0],z0+z[1])
        s.box('steel',(u0+u1)/2-.06,(u0+u1)/2+.06,d-.01,d+.03,z0+1.02,z0+1.06)
def wing(B,L0,L1,rooms,open_=(),floors=2,ends=(1,1)):
    D1,D2=2.8,10.3
    for f in range(floors):
        z=F+f*FL; B.flat('tile',L0,L1,0,D1,z); B.flat('ceil',L0,L1,0,D1,z+H,-1); B.box('cream',L0,L1,-.25,0,z+H-.35,z+H+SL,skip='' ); B.box('maroon',L0,L1,-.31,-.25,z+H-.02,z+H+SL)
        n=round((L1-L0)/3.75); step=(L1-L0)/n
        for i in range(n+1):
            u=L0+i*step
            if f==0 and any(a+.3<u<b-.3 for a,b in open_): continue
            B.box('maroon',u-.2,u+.2,-.2,.2,z,z+1.2,col=f==0,skip='tb'); B.box('cream',u-.2,u+.2,-.2,.2,z+1.2,z+H-.35,skip='tb')
            if i<n and not(f==0 and any(a-.1<u+step/2<b+.1 for a,b in open_)):
                B.box('cream',u+.2,u+step-.2,-.07,.07,z,z+.78,skip='bt'); B.box('maroon',u+.2,u+step-.2,-.11,.11,z+.78,z+.87)
                if f==0: a,b=B.m(u+.2,-.11),B.m(u+step-.2,.11); solid(a[0],b[0],a[1],b[1],0,z+.95)
        for r in rooms:
            u0,u1,id,kind=r[:4]; real=f==0 and kind in('hm','class'); holes=[]; win=[]; dr=None
            if f==0 and kind=='stair': continue
            if f==0 and kind=='lobby': B.wall('u',D1,u0,u1,z,z+H,.2,[],('maroon','cream'),None); continue
            dw=1.1; du=r[4] if len(r)>4 and f==0 else u0+.7; holes.append((du,du+dw,z,z+2.15)); dr=du
            k=u0+.5 if du>(u0+u1)/2 else du+dw+.7
            lim=(du-.5) if du>(u0+u1)/2 else u1-.4
            while k+1.5<=lim+.01: win.append((k,k+1.5,z+.95,z+2.3)); k+=2.3
            B.wall('u',D1,u0,u1,z,z+H,.2,holes+win,('maroon','cream'),('dado','wallroom') if real else None,gb='room' if real else None)
            for w in win: B.window(w[0],w[1],D1+.06,w[2],w[3],-1,dark=not real)
            if not real: B.door(dr,dr+dw,D1+.05,z)
            B.box('green',dr-.07,dr,D1-.02,D1+.22,z,z+2.22); B.box('green',dr+dw,dr+dw+.07,D1-.02,D1+.22,z,z+2.22); B.box('green',dr-.07,dr+dw+.07,D1-.02,D1+.22,z+2.15,z+2.22)
            bw=[]; k=u0+.8
            while k+1.6<=u1-.6: bw.append((k,k+1.6,z+.95,z+2.4)); k+=2.4
            B.wall('u',D2,u0,u1,z,z+H,.2,bw,('dado','wallroom') if real else None,('cream','cream'),gf='room' if real else None)
            for w in bw: B.window(w[0],w[1],D2+.06,w[2],w[3],1,dark=not real)
            if f==0 and id: PLACE[id]=dict(door=[*B.m(du+dw/2,D1),z],room=[*B.m(u0,D1+.2),*B.m(u1,D2)],width=dw)
            if real:
                B.wall('d',u0-.1,D1+.2,D2,z,z+H,.2,[],None,('dado','wallroom'),gb='room'); B.wall('d',u1-.1,D1+.2,D2,z,z+H,.2,[],('dado','wallroom'),None,gf='room')
                B.flat('tile',u0+.1,u1-.1,D1+.2,D2,z,g='room'); B.flat('tile',du,du+dw,D1,D1+.2,z); B.flat('ceil',u0+.1,u1-.1,D1+.2,D2,z+H,-1,g='room')
                for k in range(1,int((u1-u0)//3.3)+1): x=u0+(u1-u0)*k/(int((u1-u0)//3.3)+1); B.box('ceil',x-.12,x+.12,D1+.2,D2,z+H-.28,z+H,skip='t',g='room')
            elif f==0: a,b=B.m(u0,D1),B.m(u1,D2); solid(a[0],b[0],a[1],b[1],z,z+H)
            ROOMS.append([id or kind,*B.m(u0,D1),*B.m(u1,D2)]) if f==0 else None
        for e,u in zip(ends,(L0,L1)):
            if e: B.wall('d',u-.1,D1 if f==0 else 0,D2+.2,z-(F if f==0 else 0),z+H,.2,[],('cream','cream'),('cream','cream'),split=0.01)
        B.box('cream',L0,L1,D2+.2,D2+.5,z+H-.15,z+H+SL)
    z=F+floors*FL-SL; B.flat('roof',L0-.1,L1+.1,-.25,D2+.5,z+SL)
    for d0,d1 in((-.25,-.1),(D2+.35,D2+.5)): B.box('cream',L0,L1,d0,d1,z+SL,z+SL+.85); B.box('maroon',L0,L1,d0-.04,d1+.04,z+SL+.85,z+SL+.95)
    for u in(L0,L1): B.box('cream',u-.08,u+.08,-.25,D2+.5,z+SL,z+SL+.9)
    B.box('skirt',L0,L1,-.24,-.2,0,F,skip='bn'); 
# ---------------------------------------------------------------- main building
M=Block(lambda u,d:(u,46+d))
wing(M,-30,30,[(-30,-22.5,'library','closed'),(-22.5,-15,'staff','closed',-16.8),(-15,-7.5,'hm','hm',-9.3),(-7.5,-3,'office','closed'),(-3,3,'','lobby'),(3,7.5,'stair','stair'),(7.5,15,'c12a','closed'),(15,25,'c12b','class',16.0),(25,30,'lab','closed')],open_=[(-3.75,3.75)])
solid(-30,30,45.75,48.8,-1,F)                     # corridor slab
solid(-30,30,48.8,56.4,-1,F)
# stair bay: a flight to a half landing
for k in range(12):
    z=F+(k+1)*.15; y=49.2+k*.3; box('bldg','tile',3.1,5.2,y,y+.3,z-.15,z,skip='b')
    box('bldg','maroon',3.1,5.2,y-.005,y,z-.15,z-.12,skip='bnew')
box('bldg','tile',3.1,7.4,52.8,56.2,F+1.65,F+1.8); solid(3.1,7.4,52.8,56.2,F,F+1.8)
G.quad('bldg','tile',[(3,48.8,F),(7.5,48.8,F),(7.5,52.8,F),(3,52.8,F)],(0,0,1)); G.quad('bldg','ceil',[(3,48.8,F+H),(7.5,48.8,F+H),(7.5,56.3,F+H),(3,56.3,F+H)],(0,0,-1))
for x,n in((3,1),(7.5,-1)): G.quad('bldg','cream',[(x+.1*n,48.8,F),(x+.1*n,56.3,F),(x+.1*n,56.3,F+H),(x+.1*n,48.8,F+H)],(n,0,0)); solid(x-.1,x+.1,48.8,56.3,F,F+H)
G.quad('bldg','cream',[(3,56.2,F),(7.5,56.2,F),(7.5,56.2,F+H),(3,56.2,F+H)],(0,-1,0)); solid(3,7.5,56.2,56.5,F,F+H); box('bldg','maroon',5.2,5.3,49.2,52.8,F,F+.9,col=False); solid(5.2,5.3,49.2,52.9,F,F+3)
M.box('cream',3,7.5,10.3,10.5,F,F+H)
RAMPS=[[3.1,5.2,49.05,52.8,F,F+1.8]]
# portico
for x in(-3.4,3.4):
    box('bldg','maroon',x-.28,x+.28,42.6,43.16,0,1.6,col=True,skip='tb'); box('bldg','cream',x-.28,x+.28,42.6,43.16,1.6,F+H-.5,skip='tb')
box('bldg','cream',-4,4,42.2,46,F+H-.5,F+H-.1); box('bldg','maroon',-4.08,4.08,42.12,46,F+H-.1,F+H+.06)
for k in range(3): box('bldg','tile',-3.1,3.1,42.4+k*.35,45.8,k*.15,(k+1)*.15,skip='bn')
solid(-3.1,3.1,43.1,45.9,-1,F); RAMPS.append([-3.1,3.1,42.3,43.2,0,F])
for x in(-1,1): box('bldg','cream',x*3.1,x*3.4,42.4,45.8,0,F+.35,col=True)
sign('school',(0,45.72,F+FL+.45),(0,-1,0),7.2,1.0); sign('portico',(0,42.11,F+H-.28),(0,-1,0),5.6,.42)
sign('honour',(0,48.77,F+1.75),(0,-1,0),3.4,1.7); sign('kural',(0,48.77,F+2.95),(0,-1,0),4.4,.5)
# wings
W=Block(lambda u,d:(-30-d,u)); E=Block(lambda u,d:(30+d,u))
wing(W,8.5,46,[(8.5,16,'c11a','closed'),(16,23.5,'c11b','closed'),(23.5,31,'complab','closed'),(31,38.5,'c10a','closed'),(38.5,46,'c10b','closed')],ends=(1,0))
wing(E,8.5,46,[(8.5,16,'c9a','closed'),(16,23.5,'c9b','closed'),(23.5,31,'sci','closed'),(31,38.5,'c8a','closed'),(38.5,46,'c8b','closed')],ends=(1,0))
for s in(-1,1): solid(s*30,s*40.5,8.4,46,-1,F); solid(s*32.8,s*40.5,46,56.4,-1,F+H); box('bldg','cream',s*30.1,s*40.5,46,56.5,0,F+2*FL,skip='bt'); G.quad('bldg','roof',[(s*30,46,F+2*FL),(s*40.5,46,F+2*FL),(s*40.5,56.5,F+2*FL),(s*30,56.5,F+2*FL)],(0,0,1)); box('bldg','tile',s*30,s*32.8,8.0,8.5,0,.22); box('bldg','tile',s*30,s*32.8,7.6,8.0,0,.1); RAMPS.append([min(s*30,s*32.8),max(s*30,s*32.8),7.5,8.5,0,F])
# door and corridor signs, notice boards
for id,(x,_,z) in [(k,PLACE[k]['door']) for k in('library','staff','hm','office','c12a','c12b','lab')]:
    sign('r_'+id,(x-.95,48.0,z+2.45),(-1,0,0),1.0,.42); sign('r_'+id,(x-.93,48.0,z+2.45),(1,0,0),1.0,.42); box('bldg','iron',x-.945,x-.935,47.5,48.8,z+2.7,z+2.72)
sign('hmplate',(-9.3+.55,48.72,F+2.42),(0,-1,0),1.5,.3); sign('plate12b',(16.55,48.72,F+2.42),(0,-1,0),.9,.34)
for i,(x,w) in enumerate([(-19.2,2.2),(-5.2,1.8),(10.2+3.9,1.1),(26.4+1.6,1.5),(-29.2,1.1)]): box('bldg','wood',x-w/2-.06,x+w/2+.06,48.72,48.8,F+1.1,F+2.22); sign('notice%d'%i,(x,48.715,F+1.66),(0,-1,0),w,1.0)
# ---------------------------------------------------------------- classroom 12-B
z=F; box('room','stage',15.1,17.5,49.05,56.25,z,z+.18,skip='bw'); RAMPS.append([17.35,17.6,49.05,56.25,F,F+.18]); solid(15.1,17.5,49.05,56.25,F,F+.18)
zs=z+.18; box('room','rubber',15.1,15.2,52.35,54.95,zs+.82,zs+2.34,skip='w'); sign('screen',(15.207,53.65,zs+1.58),(1,0,0),2.48,1.395,g='room'); PLACE['screen']=dict(at=[15.207,53.65,zs+1.58],w=2.48,h=1.395,usb=[15.16,52.22,zs+1.1]); box('room','iron',15.1,15.2,52.16,52.28,zs+1.0,zs+1.2)
box('room','wood',15.1,15.15,49.5,52.0,zs+.78,zs+2.1); sign('board',(15.153,50.75,zs+1.44),(1,0,0),2.4,1.2,g='room')
sign('p_map',(19.0,56.17,z+2.75),(0,-1,0),.01,.01,g='room') if 0 else None
for i,(x,w,h) in enumerate([(17.9,.62,.8),(20.4,.6,.8),(22.9,.62,.8)]): sign('poster%d'%i,(x-.12,56.28,z+1.85),(0,-1,0),w,h,g='room')
sign('thought',(24.88,52.6,z+2.2),(-1,0,0),3.2,.55,g='room'); sign('poster3',(24.88,50.6,z+1.9),(-1,0,0),.7,.95,g='room'); sign('poster4',(24.88,54.6,z+1.9),(-1,0,0),.7,.95,g='room')
PLACE['seats']=[]
for r in range(5):
    for c in range(4):
        x=18.95+r*1.22; y=50.25+c*1.62; prop('desk',x,y,z,90); prop('chair',x+.58,y,z,90); PLACE['seats'].append([round(x+.62,2),round(y,2),z]); solid(x-.28,x+.28,y-.36,y+.36,z,z+.8)
prop('mdesk',16.2,50.6,zs,270,.85); solid(15.85,16.55,49.75,51.45,zs,zs+.78); prop('fan',19.4,51.3,z+H-.3); prop('fan',19.4,54.2,z+H-.3); prop('fan',22.9,51.3,z+H-.3); prop('fan',22.9,54.2,z+H-.3); prop('clock',15.13,52.2,zs+2.55,90)
for x,y in((18.2,49.4),(24.4,55.9)): prop('plant',x,y,z,40,.8)
for x in(19.4,22.9): box('room','steel',x-.6,x+.6,52.7,52.76,z+H-.36,z+H-.3)
PLACE['stage']=[16.9,53.4,zs]; PLACE['teacher']=[17.0,51.9,zs]; PLACE['team12b']=[[18.4,49.55,z],[19.6,49.5,z],[20.8,49.5,z],[22.0,49.5,z]]
# ---------------------------------------------------------------- headmaster's office (x -15..-7.5, y 49..56.3)
prop('mdesk',-12.0,53.4,z,0); solid(-13.0,-11.0,52.95,53.85,z,z+.8); prop('hchair',-12.0,54.45,z,0,1.06); PLACE['hmseat']=[-12.0,54.42,z]
for x in(-12.7,-11.3): prop('vchair',x,52.0,z,180); solid(x-.25,x+.25,51.75,52.25,z,z+.9)
prop('shelf',-14.55,50.6,z,90,1); prop('shelf',-14.55,52.1,z,90,1); solid(-14.95,-14.2,49.9,52.8,z,z+2); prop('shelf',-8.6,56.0,z,0,1); solid(-9.3,-7.9,55.7,56.3,z,z+2)
for k in range(5): prop('books',-14.5,50.25+k*.45,z+.49+(k%3)*.5,90)
prop('laptop',-11.55,53.35,z+.79,180,.62); prop('fan',-11.3,52.8,z+H-.1); prop('clock',-11.0,56.27,z+2.75,0); prop('plant',-8.2,49.6,z,10,.9); prop('plant',-14.4,55.8,z,80,.9)
sign('calendar',(-13.4,56.27,z+1.9),(0,-1,0),.5,.7,g='room'); sign('hmboard',(-7.62,52.4,z+1.8),(-1,0,0),1.9,1.1,g='room'); sign('leaders',(-12.6,56.27,z+2.75),(0,-1,0),1.6,.5,g='room'); sign('hmname',(-12.0,52.93,z+.6),(0,-1,0),.9,.16,g='room')
# ---------------------------------------------------------------- gate, wall, road
for s in(-1,1):
    x=s*4.3; box('bldg','cream',x-.55,x+.55,-.55,.55,0,4.3,col=True,skip='b'); box('bldg','maroon',x-.3,x+.3,-.58,-.55,.4,2.5,skip='n'); box('bldg','maroon',x-.3,x+.3,.55,.58,.4,2.5,skip='s')
    for a,b,e in((2.75,2.95,.1),(2.95,3.1,.16),(4.3,4.45,.12),(4.45,4.62,.2)): box('bldg','maroon',x-.55-e,x+.55+e,-.55-e,.55+e,a,b)
    for k in range(9):   # open iron leaf
        y=.5+k*.36; box('bldg','iron',s*3.62-.018,s*3.62+.018,y-.018,y+.018,.12,2.1+.35*math.sin(k/8*math.pi/2),skip='b')
    for zz in(.2,1.1,1.95): box('bldg','iron',s*3.62-.025,s*3.62+.025,.5,3.4,zz,zz+.06)
    solid(s*3.55,s*3.7,.5,3.45,0,2.4)
    x0,x1=s*4.85,s*41; box('bldg','white' ,x0,s*12.3,-.14,.14,0,2.35,skip='b'); box('bldg','cream',s*12.3,x1,-.14,.14,0,2.1,skip='b'); box('bldg','maroon',x0,s*12.3,-.2,.2,2.35,2.5); box('bldg','maroon',s*12.3,x1,-.2,.2,2.1,2.24); solid(x0,x1,-.15,.15,0,3)
    for k in range(8): xx=s*(12.3+k*4.1); box('bldg','maroon',xx-.24,xx+.24,-.24,.24,0,2.4,skip='b'); box('bldg','cream',xx-.3,xx+.3,-.3,.3,2.4,2.55)
    box('bldg','maroon',x0,s*12.3,-.17,-.14,0,.3,skip='bn')
    box('bldg','cream',s*41-.14,s*41+.14,0,58,0,2.1,skip='b'); solid(s*41-.2,s*41+.2,-1,60,0,3)
solid(-41,41,57.5,58,0,3); solid(-60,60,-23,-22.5,0,3); solid(-45,-44.5,-23,0,0,3); solid(44.5,45,-23,0,0,3)
sign('wall_logo',(-8.5,-.146,1.3),(0,-1,0),5.4,1.7); sign('wall_mural',(8.5,-.146,1.3),(0,-1,0),5.4,1.9)
# curved name board over the gate
n=24; V0=[]
for i in range(n+1):
    x=-4.0+8.0*i/n; t=abs(x)/4; top=5.15+.62*max(0,1-t*1.05)**.8+(.42*math.sqrt(max(0,1-(x/.85)**2)) if abs(x)<.85 else 0); V0.append((x,3.86,top))
for i in range(n):
    a,b=V0[i],V0[i+1]; tu=lambda x:(x+4)/8; tv=lambda z:(z-3.86)/(6.19-3.86)
    for y,nn,id in((-.12,-1,'gate'),(.12,1,'gateback')): G.quad('bldg','sign_'+id,[(a[0],y,a[1]),(b[0],y,b[1]),(b[0],y,b[2]),(a[0],y,a[2])],(0,nn,0),[(tu(a[0]) if nn<0 else 1-tu(a[0]),0),(tu(b[0]) if nn<0 else 1-tu(b[0]),0),(tu(b[0]) if nn<0 else 1-tu(b[0]),tv(b[2])),(tu(a[0]) if nn<0 else 1-tu(a[0]),tv(a[2]))])
    G.quad('bldg','maroon',[(a[0],-.12,a[2]),(b[0],-.12,b[2]),(b[0],.12,b[2]),(a[0],.12,a[2])],(0,0,1)); G.quad('bldg','iron',[(a[0],-.12,3.86),(b[0],-.12,3.86),(b[0],.12,3.86),(a[0],.12,3.86)],(0,0,-1))
SIGNS['gate']=[8,2.33]; SIGNS['gateback']=[8,2.33]
# ground: sunlit dust, paved entrance path, road
def patch(m,x0,x1,y0,y1,z,nx=1,ny=1):
    for i in range(nx):
        for j in range(ny): G.quad('ground',m,[(x0+(x1-x0)*i/nx,y0+(y1-y0)*j/ny,z),(x0+(x1-x0)*(i+1)/nx,y0+(y1-y0)*j/ny,z),(x0+(x1-x0)*(i+1)/nx,y0+(y1-y0)*(j+1)/ny,z),(x0+(x1-x0)*i/nx,y0+(y1-y0)*(j+1)/ny,z)],(0,0,1))
patch('ground',-41,-3.6,0,46,0); patch('ground',3.6,41,0,46,0); patch('path',-3.6,3.6,-9.5,42.6,0,1,4); patch('ground',-41,41,46,58,-.01) if 0 else None
patch('ground',-45,-3.6,-9.5,0,0); patch('ground',3.6,45,-9.5,0,0); patch('path',-45,45,-11.8,-9.5,.12); patch('road',-45,45,-22.5,-11.8,0)
G.quad('ground','kerb',[(-45,-11.8,0),(45,-11.8,0),(45,-11.8,.12),(-45,-11.8,.12)],(0,-1,0)); G.quad('ground','kerb',[(-45,-9.5,0),(45,-9.5,0),(45,-9.5,.12),(-45,-9.5,.12)],(0,1,0))
solid(-60,60,-40,70,-2,0); solid(-45,45,-11.8,-9.5,0,.12); RAMPS+= [[-45,45,-12.1,-11.8,0,.12],[-45,45,-9.5,-9.2,.12,0]]
for k in range(10): box('ground','white',-42+k*9.4,-38.5+k*9.4,-17.3,-17.15,.004,.008,skip='bnsew')
for x0,x1,y0,y1 in((12,28,13.9,14),(12,28,38,38.1),(12,12.1,14,38),(27.9,28,14,38),(12,28,25.9,26)): box('ground','white',x0,x1,y0,y1,.004,.007,skip='bnsew')
# planters, kerbs round the beds, benches
for s in(-1,1):
    for k in range(7): prop('plant',s*(5.6+k*1.05),-.75,0,k*47,.9+.12*(k%3)); 
    solid(s*5.1,s*12.2,-1.05,-.3,0,.9)
    for k in range(11): y=3.8+k*3.6; box('bldg','kerb',s*3.6,s*3.75,y,y+3.5,0,.16,skip='b'); (prop('plant',s*4.15,y+1.7,0,k*31,.95) if k%2==0 else None)
for k in range(14): x=-28+k*4.1; (prop('plant',x,47.0-.62,F,k*57,.85) if abs(x)>4.5 and k%2 else None)
for x in(-24.5,-12.4,9.2,24.0): prop('plant',x,48.45,F,x*9,.85)
for x,y,r in((-8.2,40.5,0),(8.2,40.5,0),(-26.5,20,90),(-26.5,32,90)): prop('bench',x,y,0,r,1.15); solid(x-.6,x+.6,y-.3,y+.3,0,.8)
# tree ring seat, blue and white
cx,cy=10,27; n=32
for i in range(n):
    a,b=i/n*2*math.pi,(i+1)/n*2*math.pi; m='blue' if i%2 else 'white'; r=2.1; q=.55
    p=lambda t,rr,z:(cx+math.cos(t)*rr,cy+math.sin(t)*rr,z)
    G.quad('bldg',m,[p(a,r,0),p(b,r,0),p(b,r,q),p(a,r,q)],(math.cos(a),math.sin(a),0)); G.quad('bldg','kerb',[p(a,r+.05,q),p(b,r+.05,q),p(b,r-.42,q),p(a,r-.42,q)],(0,0,1)); G.quad('bldg','ground',[p(a,r-.42,q-.02),p(b,r-.42,q-.02),(cx,cy,q-.02),(cx,cy,q-.02)],(0,0,1))
solid(cx-1.5,cx+1.5,cy-2.1,cy+2.1,0,.55); solid(cx-2.1,cx+2.1,cy-1.5,cy+1.5,0,.55); solid(cx-.45,cx+.45,cy-.45,cy+.45,0,4)
PLACE['ring']=[cx,cy,2.1,.55]
# water point, flag post, goal, bus shelter board, roof tanks, solar
x,y=-25,6; box('bldg','cream',x-2,x+2,y,y+.25,0,2.3,col=True); box('bldg','blue',x-2,x+2,y-.03,y,0,1.2,skip='n'); box('bldg','kerb',x-1.8,x+1.8,y-.6,y,0,.75,col=True); box('bldg','tank',x-.7,x+.7,y-.05,y+1.1,2.3,3.3); sign('water',(x,y-.035,1.75),(0,-1,0),2.2,.5)
for k in range(4): box('bldg','steel',x-1.35+k*.9-.02,x-1.35+k*.9+.02,y-.2,y-.02,1.0,1.04); box('bldg','steel',x-1.35+k*.9-.015,x-1.35+k*.9+.015,y-.2,y-.17,.92,1.0)
box('bldg','kerb',-8.9,-7.1,24.1,25.9,0,.3,col=True); box('bldg','kerb',-8.6,-7.4,24.4,25.6,.3,.6,col=True); box('bldg','steel',-8.04,-7.96,24.96,25.04,.6,9); PLACE['flag']=[-8,25,8.2]
for y in(14.3,37.7): 
    for a in(17.2,22.8): box('bldg','white',a-.05,a+.05,y-.05,y+.05,0,2.3); solid(a-.1,a+.1,y-.1,y+.1,0,2.3)
    box('bldg','white',17.2,22.8,y-.05,y+.05,2.2,2.3)
zr=F+2*FL
for x,y in((-35,30),(-35,33),(20,52),(22.5,52),(35,20)):
    n=12
    for i in range(n):
        a,b=i/n*6.2832,(i+1)/n*6.2832; G.quad('bldg','tank',[(x+math.cos(a)*.8,y+math.sin(a)*.8,zr),(x+math.cos(b)*.8,y+math.sin(b)*.8,zr),(x+math.cos(b)*.8,y+math.sin(b)*.8,zr+1.7),(x+math.cos(a)*.8,y+math.sin(a)*.8,zr+1.7)],(math.cos(a),math.sin(a),0)); G.quad('bldg','tank',[(x+math.cos(a)*.8,y+math.sin(a)*.8,zr+1.7),(x+math.cos(b)*.8,y+math.sin(b)*.8,zr+1.7),(x,y,zr+1.95),(x,y,zr+1.95)],(0,0,1))
for k in range(5): y=12+k*2.6; G.quad('bldg','solar',[(-38.6,y,zr+.3),(-33,y,zr+.3),(-33,y+2.1,zr+1.2),(-38.6,y+2.1,zr+1.2)],(0,-.4,1))
# school bus by the east wall (plain, unbranded)
bx,by=25.5,4.4; box('bldg','yellow',bx-4.2,bx+4.2,by-1.15,by+1.15,.55,2.95); box('bldg','glass',bx-3.9,bx+3.6,by-1.17,by-1.15,1.75,2.55,skip='n'); box('bldg','glass',bx-3.9,bx+3.6,by+1.15,by+1.17,1.75,2.55,skip='s'); box('bldg','glass',bx-4.22,bx-4.2,by-1,by+1,1.6,2.6,skip='e'); box('bldg','iron',bx-4.21,bx+4.21,by-1.18,by+1.18,1.45,1.53); sign('bus',(bx,by-1.185,1.15),(0,-1,0),3.2,.4); solid(bx-4.2,bx+4.2,by-1.15,by+1.15,0,3)
for wx in(-2.8,2.7):
    for sy in(-1,1):
        n=14; yy=by+sy*1.16
        for i in range(n):
            a,b=i/n*6.2832,(i+1)/n*6.2832; G.quad('bldg','rubber',[(bx+wx,yy,.48),(bx+wx,yy,.48),(bx+wx+math.cos(a)*.48,yy,.48+math.sin(a)*.48),(bx+wx+math.cos(b)*.48,yy,.48+math.sin(b)*.48)][::1],(0,sy,0))
# trees
TREES=[(-19,7,1),(-19.5,14.5,.92),(-19,22,1.05),(-19.5,30,.95),(-18.8,38,1),(cx,cy,1.28),(8.8,7,.85),(-9.2,8,.85),(17,10.3,.8),(24.5,41.5,.9),(-12,-5,1.0),(-22,-5.5,1.08),(-33,-5,1),(13.5,-5,1.0),(23,-5.4,.95),(34,-5,1.06)]
for i,(x,y,s) in enumerate(TREES): prop('tree%d'%(i%2),x,y,.5 if (x,y)==(cx,cy) else 0,i*71%360,s); solid(x-.28*s,x+.28*s,y-.28*s,y+.28*s,0,4)
PALMS=[(-38,61),(-30,63),(-21,61),(-12,64),(-3,62),(7,64),(16,61),(25,63),(34,61),(42,64),(-46,50),(-47,38),(-46,26),(-48,14),(47,50),(46,38),(48,27),(46,15),(-30,-27),(-16,-29),(3,-28),(18,-30),(31,-27)]
for i,(x,y) in enumerate(PALMS): prop('palm',x,y,0,i*97%360,.85+.3*((i*37)%10)/10)

# ---------------------------------------------------------------- "one year later": a home and a college front
COL.update(lime='#8fb9bd',limelow='#4f8087',oxide='#8e3b2c',brick='#a65a3c',conc='#d9d5cb',pave='#b9b2a5',lawn='#6c8a3a')
hx,hy=100,100; g='home'
G.quad(g,'oxide',[(hx,hy,0),(hx+6,hy,0),(hx+6,hy+5,0),(hx,hy+5,0)],(0,0,1)); G.quad(g,'wood',[(hx,hy,2.9),(hx+6,hy,2.9),(hx+6,hy+5,2.9),(hx,hy+5,2.9)],(0,0,-1))
for k in range(5): box(g,'wood',hx,hx+6,hy+.5+k,hy+.6+k,2.74,2.9,skip='t')
HB=Block(lambda u,d:(hx+u,hy+d),g); both=('limelow','lime')
HB.wall('u',-.2,-.2,6.2,0,2.9,.2,[(1.2,2.2,0,2.1)],('cream','cream'),both,split=1.0); HB.wall('u',5,-.2,6.2,0,2.9,.2,[],both,('cream','cream'),split=1.0)
HB.wall('d',-.2,0,5,0,2.9,.2,[(1.6,2.9,.95,2.1)],('cream','cream'),both,split=1.0); HB.wall('d',6,0,5,0,2.9,.2,[],both,('cream','cream'),split=1.0)
box(g,'white',hx-.4,hx+6.4,hy-.4,hy+5.4,2.95,3.05)
for k in range(6): box(g,'iron',hx-.11,hx-.09,hy+1.7+k*.22,hy+1.72+k*.22,.95,2.1,skip='tb')
box(g,'wood',hx-.14,hx-.06,hy+1.55,hy+1.65,.9,2.15); box(g,'wood',hx-.14,hx-.06,hy+2.85,hy+2.95,.9,2.15)
for z in(1.35,1.8): box(g,'wood',hx+5.7,hx+6,hy+1.2,hy+3.2,z-.03,z)
for k,(r,h,z) in enumerate([(.1,.24,1.35),(.12,.16,1.35),(.08,.3,1.35),(.11,.2,1.35),(.13,.14,1.8),(.09,.22,1.8),(.11,.18,1.8)]):
    cx0,cy0=hx+5.85,hy+1.4+(k%4)*.46; n=14
    for i in range(n):
        a,b=i/n*6.2832,(i+1)/n*6.2832; G.quad(g,'steel',[(cx0+math.cos(a)*r,cy0+math.sin(a)*r,z),(cx0+math.cos(b)*r,cy0+math.sin(b)*r,z),(cx0+math.cos(b)*r*.92,cy0+math.sin(b)*r*.92,z+h),(cx0+math.cos(a)*r*.92,cy0+math.sin(a)*r*.92,z+h)],(math.cos(a),math.sin(a),0)); G.quad(g,'steel',[(cx0+math.cos(a)*r*.92,cy0+math.sin(a)*r*.92,z+h),(cx0+math.cos(b)*r*.92,cy0+math.sin(b)*r*.92,z+h),(cx0,cy0,z+h+.03),(cx0,cy0,z+h+.03)],(0,0,1))
SOLHOLD=len(SOL)
prop('desk',hx+3.2,hy+4.4,0,0,1.0); prop('chair',hx+3.2,hy+3.82,0,180); prop('table',hx+1.5,hy+2.9,0,0,.8); prop('bench',hx+.6,hy+3.9,0,90,1.1); prop('chair',hx+4.7,hy+3.0,0,215); prop('plant',hx+5.5,hy+.5,0,20,.9); prop('books',hx+1.5,hy+2.9,.37,10,.7)
sign('homecal',(hx+4.9,hy+4.985,1.75),(0,-1,0),.45,.62,g=g); sign('homepic',(hx+1.6,hy+4.985,1.9),(0,-1,0),.75,.55,g=g)
PLACE['home']=[hx,hy]
cx1,cy1=-120,110; g='college'
def CB(m,x0,x1,y0,y1,z0,z1,**k): box(g,m,cx1+x0,cx1+x1,cy1+y0,cy1+y1,z0,z1,**k)
def CQ(m,x0,x1,y0,y1,z): G.quad(g,m,[(cx1+x0,cy1+y0,z),(cx1+x1,cy1+y0,z),(cx1+x1,cy1+y1,z),(cx1+x0,cy1+y1,z)],(0,0,1))
CQ('pave',-5,5,-34,-1,.02); CQ('lawn',-34,-5,-34,-1,0); CQ('lawn',5,34,-34,-1,0); CQ('pave',-34,34,-1,3,.03)
for k in range(4): CB('conc',-6,6,0+k*.36,6,k*.16,(k+1)*.16,skip='bn')
for s0 in(-1,1):
    CB('brick',s0*6,s0*27,4,14,0,11,skip='b'); CB('conc',s0*5.6,s0*27.4,3.7,14.2,11,11.8)
    for f in range(3):
        CB('conc',s0*6,s0*27,3.75,4.02,f*3.6+3.2,f*3.6+3.55)
        for k in range(7): a=s0*(7.2+k*2.85); CB('glass',a,a+s0*2.0,3.9,4.01,f*3.6+1.0,f*3.6+3.0,skip='nb'); CB('conc',a-s0*.12,a,3.8,4.01,f*3.6+.9,f*3.6+3.1)
CB('glass',-6,6,6.4,6.6,.64,10.4); CB('conc',-6.6,6.6,3.2,14,10.4,13.2); 
for k in range(9): CB('steel',-6+k*1.5-.04,-6+k*1.5+.04,6.32,6.4,.64,10.4,skip='b')
for zz in(3.6,7.0): CB('steel',-6,6,6.3,6.4,zz,zz+.12)
for x in(-5.4,-1.9,1.9,5.4): CB('conc',x-.3,x+.3,3.5,4.1,.64,10.4,skip='tb')
sign('college',(cx1,cy1+3.18,11.8),(0,-1,0),9.6,1.7,g=g)
for s0 in(-1,1):
    for k in range(5): CB('kerb',s0*5,s0*5.25,-33+k*6.4,-27+k*6.4,0,.22,skip='b'); prop('plant',cx1+s0*5.8,cy1-30+k*6.4,0,k*50,1.2)
    for k in range(3): prop('tree%d'%(k%2),cx1+s0*(10+k*1.5),cy1-28+k*10,0,k*80,.95+.1*k); CB('iron',s0*6.6-.05,s0*6.6+.05,-25+k*9-.05,-25+k*9+.05,0,4); CB('white',s0*6.6-.2,s0*6.6+.2,-25+k*9-.2,-25+k*9+.2,4,4.3)
    prop('bench',cx1+s0*7.6,cy1-19,0,90,1.2)
PLACE['college']=[cx1,cy1]
# ================================================================= meshes
mats={}
def mat(n):
    if n in mats: return mats[n]
    m=bpy.data.materials.new(n); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']; c=COL.get(n,'#d8d2c4' if n.startswith('sign') else '#888888')
    if n in('sign_screen',): c='#101216'
    if n=='sign_board': c=COL['board']
    if n in('sign_gate','sign_school','sign_gateback'): c='#1c3b4a'
    b.inputs['Base Color'].default_value=(*lin(c),1); b.inputs['Roughness'].default_value=.35 if n=='tile' else .85; mats[n]=m; return m
objs={}
for g,fs in G.f.items():
    me=bpy.data.meshes.new(g); V=[];Fc=[];U=[];mi=[]; names=[]
    for m,p,uv in fs:
        if m not in names: names.append(m)
        b=len(V); V+=p; Fc.append(tuple(range(b,b+4))); U+=uv; mi.append(names.index(m))
    me.from_pydata(V,[],Fc); [me.materials.append(mat(n)) for n in names]
    for i,p in enumerate(me.polygons): p.material_index=mi[i]
    ul=me.uv_layers.new(name='UVMap')
    for l in me.loops: ul.data[l.index].uv=U[l.vertex_index]
    o=bpy.data.objects.new(g,me); sc.collection.objects.link(o); objs[g]=o
    bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=.0005); bmesh.ops.delete(bm,geom=[f for f in bm.faces if f.calc_area()<1e-6],context='FACES'); bm.to_mesh(me); bm.free()
    lm=me.uv_layers.new(name='LM'); me.uv_layers.active=lm
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(50),island_margin=0,area_weight=0,correct_aspect=True,scale_to_bounds=False); bpy.ops.uv.select_all(action='SELECT'); bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(margin_method='FRACTION',margin=.0009 if g=='bldg' else .0016 if g in('room','ground') else .003,rotate=True); bpy.ops.object.mode_set(mode='OBJECT')
    print('GROUP',g,'faces',len(me.polygons),'mats',len(me.materials),flush=True)
# ---------------------------------------------------------------- props
def gltf(n):
    old=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=f'{PH}/{n}/{n}.gltf'); return [o for o in bpy.data.objects if o not in old]
def merge(name,os_,tris,tex=512,org=None,rot=0):
    ms=[o for o in os_ if o.type=='MESH']; bpy.ops.object.select_all(action='DESELECT')
    for o in ms: o.select_set(True); 
    bpy.context.view_layer.objects.active=ms[0]; bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM'); bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    if len(ms)>1: bpy.ops.object.join()
    o=bpy.context.view_layer.objects.active; [bpy.data.objects.remove(x) for x in os_ if x.name in bpy.data.objects and x is not o] if 0 else None
    t=sum(len(p.vertices)-2 for p in o.data.polygons)
    if t>tris: d=o.modifiers.new('d','DECIMATE'); d.ratio=tris/t; bpy.ops.object.modifier_apply(modifier='d')
    if rot: o.data.transform(Matrix.Rotation(math.radians(rot),4,'Z'))
    if org=='floor':
        xs=[v.co for v in o.data.vertices]; c=Vector(((min(v.x for v in xs)+max(v.x for v in xs))/2,(min(v.y for v in xs)+max(v.y for v in xs))/2,min(v.z for v in xs)))
        for v in o.data.vertices: v.co-=c
    o.name=name; o.data.name=name; o.location=(0,0,0); return o
PR={}
def have(n): return os.path.exists(f'{PH}/{n}/{n}.gltf')
S=dict(desk=('SchoolDesk_01',None,900,0),chair=('SchoolChair_01',None,700,0),table=('WoodenTable_01',None,700,0),mdesk=('metal_office_desk',None,1500,0),vchair=('dining_chair_02',None,1200,0),shelf=('wooden_bookshelf_worn',None,1400,0),laptop=('classic_laptop',None,1200,0),bench=('painted_wooden_bench',None,630,0),clock=('wall_clock',None,900,0))
for k,(n,_,t,r) in S.items(): PR[k]=merge(k,gltf(n),t,org='floor' if k!='clock' else None,rot=r)
PR['hchair']=merge('hchair',gltf('dining_chair_02'),1200,org='floor')
PR['fan']=merge('fan',gltf('ceiling_fan'),1800)
PR['books']=merge('books',[o for o in gltf('book_encyclopedia_set_01')],900,org='floor')
pp=gltf('potted_plant_02'); dirt=[o for o in pp if 'dirt' in o.name]; [bpy.data.objects.remove(o) for o in dirt]; PR['plant']=merge('plant',[o for o in bpy.data.objects if o.name.startswith('potted_plant_02')],2200,org='floor')
# --- trees: leaf sprays are drawn by us (see leaf images), one card each
def img(p): return bpy.data.images.load(p) if os.path.exists(p) else None
def leafmat(n,p):
    m=bpy.data.materials.new(n); m.use_nodes=True; nt=m.node_tree; b=nt.nodes['Principled BSDF']; t=nt.nodes.new('ShaderNodeTexImage'); t.image=img(p); nt.links.new(t.outputs[0],b.inputs['Base Color']); nt.links.new(t.outputs[1],b.inputs['Alpha']); b.inputs['Roughness'].default_value=.7; b.inputs['Transmission Weight'].default_value=0; m.blend_method='CLIP'; m.use_backface_culling=False; return m
def barkmat():
    m=bpy.data.materials.new('bark'); m.use_nodes=True; nt=m.node_tree; t=nt.nodes.new('ShaderNodeTexImage'); t.image=img(f'{PH}/bark_willow/Diffuse.jpg'); nt.links.new(t.outputs[0],nt.nodes['Principled BSDF'].inputs['Base Color']); return m
BARK=barkmat(); LEAF=leafmat('leaf',OUT+'/../leaf.png'); FROND=leafmat('frond',OUT+'/../frond.png')
def mesh(name,V,Fc,UV,MI,mts,N=None):
    me=bpy.data.meshes.new(name); me.from_pydata(V,[],Fc); [me.materials.append(m) for m in mts]
    for i,p in enumerate(me.polygons): p.material_index=MI[i]; p.use_smooth=True
    u=me.uv_layers.new(name='UVMap'); 
    for l in me.loops: u.data[l.index].uv=UV[l.vertex_index]
    if N: me.normals_split_custom_set_from_vertices(N)
    o=bpy.data.objects.new(name,me); sc.collection.objects.link(o); return o
def tree(name,seed):
    R=random.Random(seed); V=[];Fc=[];UV=[];MI=[];N=[]; tips=[]
    def tube(p0,p1,r0,r1,k,v0):
        d=(p1-p0).normalized(); a=d.orthogonal().normalized(); b=d.cross(a); base=len(V)
        for j,(p,r) in enumerate(((p0,r0),(p1,r1))):
            for i in range(k+1): t=i/k*6.2832; n=a*math.cos(t)+b*math.sin(t); V.append(p+n*r); N.append(n); UV.append((i/k*max(1,round(r0*8)),v0+j*(p1-p0).length*.8))
        for i in range(k): q=base+i; Fc.append((q,q+1,q+k+2,q+k+1)); MI.append(0)
    def grow(p,d,r,l,dep,v):
        seg=2 if dep<2 else 1
        for s in range(seg):
            q=p+d*l/seg; tube(p,q,r,r*.82,9 if dep==0 else 6 if dep<3 else 4,v); p=q; r*=.82; v+=l/seg; d=(d+Vector((R.uniform(-.16,.16),R.uniform(-.16,.16),.04))).normalized()
            if dep>=2: tips.append((p,dep))
        if dep==4: return
        n=4 if dep==0 else 3 if dep<3 else 2; off=R.uniform(0,6)
        for i in range(n):
            t=off+i/n*6.2832+R.uniform(-.35,.35); sp=R.uniform(.55,.95) if dep else R.uniform(.5,.8); a=d.orthogonal().normalized(); b=d.cross(a); nd=(d*math.cos(sp)+(a*math.cos(t)+b*math.sin(t))*math.sin(sp)); nd.z=nd.z*.8+(.12 if dep<3 else 0); grow(p,nd.normalized(),r*R.uniform(.62,.74),l*R.uniform(.66,.82),dep+1,v)
    grow(Vector((0,0,-.1)),Vector((.04,0,1)),.27,2.5,0,0); c=sum((t[0] for t in tips),Vector())/len(tips)
    far=sorted(tips,key=lambda t:-(t[0]-c).length)
    for p,dep in far[:300]:
        for _ in range(1 if dep<4 else 2):
            q=p+Vector((R.uniform(-.5,.5),R.uniform(-.5,.5),R.uniform(-.3,.35))); s=R.uniform(.75,1.2); out=(q-c); out.z=out.z*.7+.3; out.normalize(); nn=(out+Vector((R.uniform(-.8,.8),R.uniform(-.8,.8),R.uniform(-.2,.9)))).normalized(); a=nn.orthogonal().normalized(); a.rotate(Matrix.Rotation(R.uniform(0,6.28),3,nn)); b=nn.cross(a); base=len(V); fl=R.random()<.5
            for x,y in((-1,-1),(1,-1),(1,1),(-1,1)): V.append(q+(a*x+b*y)*s*.74); N.append(((V[-1]-c).normalized()*.75+Vector((0,0,.45))).normalized()); UV.append(((x+1)/2 if fl else (1-x)/2,(y+1)/2))
            Fc.append((base,base+1,base+2,base+3)); MI.append(1)
    return mesh(name,V,Fc,UV,MI,[BARK,LEAF],N)
PR['tree0']=tree('tree0',3); PR['tree1']=tree('tree1',11)
def palm():
    R=random.Random(5); V=[];Fc=[];UV=[];MI=[];N=[]; k=8; p=Vector((0,0,0)); h=9.5
    for j in range(9):
        t=j/8; c=Vector((.9*t*t,.15*t,h*t)); r=.2-.09*t+(.08 if j==0 else 0)
        for i in range(k+1): a=i/k*6.2832; n=Vector((math.cos(a),math.sin(a),0)); V.append(c+n*r); N.append(n); UV.append((i/k*2,t*9))
    for j in range(8):
        for i in range(k): q=j*(k+1)+i; Fc.append((q,q+1,q+k+2,q+k+1)); MI.append(0)
    top=Vector((.9,.15,h))
    for f in range(20):
        a=f/20*6.2832*2.02+R.uniform(-.1,.1); el=R.uniform(.15,1.05) if f<14 else R.uniform(-.5,.1); L=R.uniform(3.1,4); d=Vector((math.cos(a),math.sin(a),0)); s=Vector((-d.y,d.x,0)); base=len(V); m=6; pos=top.copy(); ang=el
        for j in range(m+1):
            w=.62; up=Vector((-d.x*math.sin(ang),-d.y*math.sin(ang),math.cos(ang)))
            for e in(-1,0,1): V.append(pos+s*e*w-up*abs(e)*.28); N.append((up+s*e*.4).normalized()); UV.append(((e+1)/2,j/m))
            pos=pos+(d*math.cos(ang)+Vector((0,0,math.sin(ang))))*L/m; ang-=.30
        for j in range(m):
            for e in range(2): q=base+j*3+e; Fc.append((q,q+1,q+4,q+3)); MI.append(1)
    return mesh('palm',V,Fc,UV,MI,[BARK,FROND],N)
PR['palm']=palm()
inst=[]
for k,L in PROPS.items():
    for x,y,z,r,s in L:
        o=bpy.data.objects.new('i_'+k,PR[k].data); o.matrix_world=Matrix.Translation((x,y,z))@Matrix.Rotation(math.radians(r),4,'Z')@Matrix.Scale(s,4); sc.collection.objects.link(o); inst.append(o)
for o in PR.values(): o.hide_render=True; o.hide_viewport=False
print('PROPS',{k:(len(v),sum(len(p.vertices)-2 for p in PR[k].data.polygons)) for k,v in PROPS.items()},flush=True)
# ================================================================= light
SUN=Vector((-.50,-.62,.60)).normalized()   # towards the sun: south-west, warm afternoon
s=bpy.data.lights.new('sun','SUN'); s.energy=4.6; s.angle=.018; s.color=(1,.87,.68); so=bpy.data.objects.new('sun',s); so.rotation_euler=SUN.to_track_quat('Z','Y').to_euler(); sc.collection.objects.link(so)
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; bg=w.node_tree.nodes['Background']; bg.inputs[0].default_value=(.46,.62,.95,1); bg.inputs[1].default_value=1.15
for x,y in((19.4,52.7),(22.9,52.7),(-11.3,52.0),(103,102.6)):
    a=bpy.data.lights.new('t','AREA'); a.shape='RECTANGLE'; a.size=1.2; a.size_y=.1; a.energy=150; a.color=(.93,.97,1); ao=bpy.data.objects.new('t',a); ao.location=(x,y,F+H-.42 if x<90 else 2.7); sc.collection.objects.link(ao)
def gpu():
    sc.render.engine='CYCLES'; p=bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type='OPTIX'; p.get_devices(); [setattr(d,'use',d.type=='OPTIX') for d in p.devices]; sc.cycles.device='GPU'
if MODE=='preview':
    gpu(); sc.cycles.samples=48; sc.cycles.use_denoising=True; sc.render.resolution_x=1280; sc.render.resolution_y=720; sc.view_settings.view_transform='AgX'; sc.view_settings.look='AgX - Medium High Contrast'; c=bpy.data.cameras.new('c'); co=bpy.data.objects.new('c',c); sc.collection.objects.link(co); sc.camera=co
    VW=[((102,100.5,1.7),(103.4,105,1.1),70),((-120,82,1.9),(-120,113,5),62)] if os.environ.get('SETS') else [((0,-9,1.9),(0,20,2.6),60),((8,-30,24),(0,24,0),62),((-28,47.4,2.2),(10,47.6,1.6),62),((24.4,50,2.3),(15,53.2,1.3),70),((-8.2,50,2.3),(-13,54.5,1.2),70),((-6,14,1.8),(6,46,3.5),66)]
    for i,(p,t,fv) in enumerate(VW):
        co.location=p; co.rotation_euler=(Vector(t)-Vector(p)).to_track_quat('-Z','Y').to_euler(); c.angle=math.radians(fv); sc.render.filepath=f'{OUT}/pv{i}.png'; bpy.ops.render.render(write_still=True); print('PV',i,flush=True)
    sys.exit()
# probes: how much sun and sky reaches a person standing on each square metre
dg=bpy.context.evaluated_depsgraph_get(); X0,X1,Y0,Y1=-42,42,-23,58; nx,ny=X1-X0,Y1-Y0; pr=np.zeros((ny,nx,3),np.float32); dirs=[]
for i in range(40): zz=1-(i+.5)/40; t=i*2.39996; r=math.sqrt(1-zz*zz); dirs.append(Vector((r*math.cos(t),r*math.sin(t),zz)))
for j in range(ny):
    for i in range(nx):
        x,y=X0+i+.5,Y0+j+.5; inside=abs(x)<30 and 45.8<y<56.3 or abs(x)>30 and abs(x)<40.3 and 8.5<y<56; z=(F if inside else 0)+1.0
        a=sum(not sc.ray_cast(dg,Vector((x+dx,y+dy,z+dz)),SUN)[0] for dx,dy,dz in((-.3,-.3,0),(.3,.3,.4),(0,0,.2),(.3,-.3,-.4),(-.3,.3,.5)))/5; b=sum(not sc.ray_cast(dg,Vector((x,y,z)),d)[0] for d in dirs)/40; pr[j,i]=(a,b,0)
import base64
camp=dict(F=F,sun=[SUN.x,SUN.z,-SUN.y],bounds=[X0,X1,Y0,Y1],probe=dict(w=nx,h=ny,data=base64.b64encode((np.clip(pr[...,:2],0,1)*255).astype(np.uint8).tobytes()).decode()),solids=SOL,ramps=RAMPS,places=PLACE,props=PROPS,rooms=ROOMS,signs=SIGNS,trees=[[t[0],t[1],t[2]] for t in TREES])
json.dump(camp,open(OUT+'/campus.json','w'),separators=(',',':')); print('probes done',flush=True)
if MODE!='nobake':
    gpu(); sc.cycles.samples=220; sc.cycles.use_denoising=False; sc.render.bake.use_pass_color=False; sc.render.bake.use_pass_direct=True; sc.render.bake.use_pass_indirect=True; sc.cycles.max_bounces=6; sc.cycles.sample_clamp_indirect=4; sc.render.bake.margin=6
    for g,size in(('room',1024),('ground',2048),('bldg',2048),('home',512),('college',1024)):
        o=objs[g]; im=bpy.data.images.new('lm_'+g,size,size,float_buffer=True); im.colorspace_settings.name='Linear Rec.709'
        for m in o.data.materials: nt=m.node_tree; t=nt.nodes.get('LM') or nt.nodes.new('ShaderNodeTexImage'); t.name='LM'; t.image=im; nt.nodes.active=t
        o.data.uv_layers.active=o.data.uv_layers['LM']; bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
        bpy.ops.object.bake(type='DIFFUSE'); a=np.empty(size*size*4,np.float32); im.pixels.foreach_get(a); np.save(f'{OUT}/lm_{g}.npy',a.reshape(size,size,4)[...,:3]); im.filepath_raw=f'{OUT}/lm_{g}.exr'; im.file_format='OPEN_EXR'; im.save(); print('BAKED',g,float(a.mean()),flush=True)
# ================================================================= export
for o in inst: bpy.data.objects.remove(o)
def exp(path,os_,q=82):
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in os_]; bpy.context.view_layer.objects.active=os_[0]
    bpy.ops.export_scene.gltf(filepath=path,export_format='GLB',use_selection=True,export_animations=False,export_yup=True,export_image_format='WEBP',export_image_quality=q,export_normals=True); print('OUT',path,os.path.getsize(path)//1024,'KB',flush=True)
for o in objs.values(): o.data.uv_layers.active=o.data.uv_layers['UVMap']; 
for m in mats.values():
    t=m.node_tree.nodes.get('LM'); m.node_tree.nodes.remove(t) if t else None
exp(OUT+'/world.glb',list(objs.values()))
for im in bpy.data.images:
    if im.size[0]>512 and 'lm_' not in im.name: im.scale(512,512)
for o in PR.values():   # the prop shader needs the colour only
    for m in o.data.materials:
        nt=m.node_tree; b=next(n for n in nt.nodes if n.type=='BSDF_PRINCIPLED')
        for k in ('Normal','Roughness','Metallic','Coat Roughness','Specular IOR Level'):
            for l in list(b.inputs[k].links): nt.links.remove(l)
        b.inputs['Metallic'].default_value=0
exp(OUT+'/props.glb',list(PR.values()),78)
