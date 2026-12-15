"""Builds the cast from Microsoft Rocketbox avatars (MIT): swaps heads, recolours skin, hair and
clothes, prints the official logo as a decal, adds backpack / lanyard, and writes one GLB each.
blender -b -P cast.py -- <rocketbox dir> <logo.png> <out dir> [names]"""
import bpy,bmesh,sys,os,glob,math
import numpy as np
from mathutils import Vector,Matrix
argv=sys.argv[sys.argv.index('--')+1:]; RB,LOGO,OUT=argv[:3]; ONLY=argv[3:]
def lin(h): h=h.lstrip('#'); return np.array([int(h[i:i+2],16)/255 for i in(0,2,4)])
WHITE,BLACK='#f2f0ec','#17171a'
# name: body, head, skin, garment colours, extras
CAST=dict(
 grad=dict(body='Female_Child_02',head='Female_Adult_12',skin='#a26d4b',top='#2f6f8f',legs='#e8dcc0',shoes='#3a2a20',h=1.58,res=1024,kameez=1),
 mother=dict(body='Female_Child_02',head='Female_Adult_02',skin='#98653f',top='#3d6b3a',legs='#b5503a',shoes='#3a2a20',h=1.55,res=512,kameez=1),
 father=dict(body='Male_Adult_11',head='Male_Adult_09',skin='#8f5c3c',top='#cdb98f',legs='#5a5148',shoes='#2a2018',h=1.67,res=512),
 player_m=dict(body='Male_Adult_16',head='Male_Adult_04',skin='#B67C5A',top=WHITE,legs='#3a4656',shoes=None,logo='tee',bag=1,h=1.75,afro=1,tee=1,res=1024),
 player_f=dict(body='Female_Adult_08',head='Female_Adult_11',skin='#B67C5A',top=WHITE,legs='#3a4656',shoes='#d8d4cc',logo='tee',bag=1,h=1.65,tee=1,res=1024),
 leader=dict(body='Male_Adult_11',head='Business_Male_06',skin='#a06a48',top=BLACK,legs='#8d7c5c',shoes='#dcd9d2',logo='polo',card=1,trim=1,h=1.76,res=1024),
 member1=dict(body='Male_Adult_11',head='Business_Male_05',skin='#94603f',top=BLACK,legs='#a89a80',shoes='#dcd9d2',logo='polo',card=1,trim=1,h=1.78,res=1024),
 member2=dict(body='Female_Adult_01',head='Female_Adult_08',skin='#a5704f',top=BLACK,legs='#54708f',shoes='#dcd9d2',logo='polo',card=1,trim=1,h=1.62,res=1024),
 member3=dict(body='Female_Adult_01',head='Female_Adult_07',skin='#ad7854',top=BLACK,legs='#36363a',shoes='#dcd9d2',logo='polo',card=1,trim=1,h=1.64,res=1024),
 hm=dict(body='Business_Male_06',head='Male_Adult_14',skin='#9c6a4a',top='#e9edf2',legs='#2c2d33',shoes='#1b1715',h=1.72,res=1024),
 teacher=dict(body='Female_Child_02',head='Female_Adult_09',skin='#a8734f',top='#7c2340',legs='#c9a24a',shoes='#3a2a20',h=1.6,res=1024,kameez=1),
 boy1=dict(body='Male_Adult_11',head='Male_Child_01',skin='#9a6645',top=WHITE,legs='#4d5560',shoes='#1a1a1c',h=1.64,res=512),
 boy2=dict(body='Male_Adult_11',head='Male_Adult_10',skin='#85573b',top=WHITE,legs='#4d5560',shoes='#1a1a1c',h=1.68,res=512),
 boy3=dict(body='Male_Adult_11',head='Male_Adult_01',skin='#a87350',top=WHITE,legs='#4d5560',shoes='#1a1a1c',h=1.62,res=512),
 girl1=dict(body='Female_Adult_02',head='Female_Adult_12',skin='#a26d4b',top='#6f7c8e',sleeve=WHITE,legs='#6f7c8e',shoes='#1a1a1c',h=1.56,res=512,socks=1),
 girl2=dict(body='Female_Adult_02',head='Female_Adult_11',skin='#8f5f40',top='#6f7c8e',sleeve=WHITE,legs='#6f7c8e',shoes='#1a1a1c',h=1.54,res=512,socks=1),
 girl3=dict(body='Female_Child_02',head='Female_Child_02',skin='#a8734f',top=WHITE,legs='#6f7c8e',shoes='#1a1a1c',scarf='#e8e6e0',h=1.52,res=512),
)
KEYS={'AA_VI_01_PP':'PP','AA_VI_02_FF':'FF','AA_VI_10_aa':'aa','AA_VI_11_E':'E','AA_VI_12_I':'I','AA_VI_13_O':'O','AA_VI_14_U':'U','AK_09_EyeBlinkLeft':'blinkL','AK_10_EyeBlinkRight':'blinkR','AU_12_LipCornerPuller':'smile','AU_01_InnerBrowRaiser':'worry','AU_04_BrowLowerer':'frown'}
def facial(n): return any(k in n for k in('Eye','Jaw','lip','Lip','Mouth','Tongue','Masseter','Caninus','Cheek','Nose','brow'))
def tip(n): x=n.split('Finger'); return len(x)>1 and len(x[-1])==2 and x[-1][1]=='2'
def load(path,res):
    im=bpy.data.images.load(path); w,h=im.size; a=np.empty(w*h*4,np.float32); im.pixels.foreach_get(a); a=a.reshape(h,w,4); bpy.data.images.remove(im)
    k=w//res
    if k>1: a=a[:h//k*k,:w//k*k].reshape(h//k,k,w//k,k,4).mean((1,3))
    return a
def blur(a,r):
    for ax in(0,1):
        c=np.cumsum(np.concatenate([np.repeat(np.take(a,[0],ax),r+1,ax),a,np.repeat(np.take(a,[-1],ax),r,ax)],ax),ax)
        n=a.shape[ax]; a=(np.take(c,np.arange(n)+2*r+1,ax)-np.take(c,np.arange(n),ax))/(2*r+1)
    return a
def image(name,a,fmt,out=None):
    h,w=a.shape[:2]; im=bpy.data.images.new(name,w,h,alpha=True); im.pixels.foreach_set(np.clip(a,0,1).astype(np.float32).ravel()); im.file_format=fmt; im.pack(); return im
def imp(n):
    old=set(bpy.data.objects); bpy.ops.import_scene.fbx(filepath=f'{RB}/{n}/{n}_facial.fbx'); new=[o for o in bpy.data.objects if o not in old]
    arm=next(o for o in new if o.type=='ARMATURE'); me=next(o for o in new if o.type=='MESH')
    for o in new:
        if o not in(arm,me): bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action='DESELECT'); 
    for o in(arm,me): o.select_set(True); o.animation_data_clear()
    bpy.context.view_layer.objects.active=arm; bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    return arm,me
def part(me,pick):
    """copy of the mesh holding only the materials chosen by pick"""
    o=me.copy(); o.data=me.data.copy(); bpy.context.scene.collection.objects.link(o)
    idx={i for i,m in enumerate(o.data.materials) if pick(m.name.lower())}
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
    for p in o.data.polygons: p.select=p.material_index not in idx
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_mode(type='FACE'); bpy.ops.object.mode_set(mode='OBJECT')
    for p in o.data.polygons: p.select=p.material_index not in idx
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.delete(type='FACE'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.delete_loose(); bpy.ops.object.mode_set(mode='OBJECT')
    return o
def weights(o):
    """face and finger-tip bones folded into their parents"""
    gn=[g.name for g in o.vertex_groups]; keep={}
    W=[{} for _ in o.data.vertices]
    for v in o.data.vertices:
        for g in v.groups:
            n=gn[g.group]; n='Bip01 Head' if facial(n) else n[:-1]+'1' if tip(n) else n
            W[v.index][n]=W[v.index].get(n,0)+g.weight
    o.vertex_groups.clear()
    for i,w in enumerate(W):
        s=sum(w.values()) or 1
        for n,x in sorted(w.items(),key=lambda t:-t[1])[:4]:
            (o.vertex_groups.get(n) or o.vertex_groups.new(name=n)).add([i],x/s,'REPLACE')
    return W
def raster(o,res,attr):
    """per-texel interpolation of per-vertex values over the UV layout"""
    out=np.zeros((res,res,attr.shape[1]),np.float32); hit=np.zeros((res,res),bool); me=o.data; me.calc_loop_triangles(); uv=me.uv_layers.active.data
    for t in me.loop_triangles:
        p=np.array([uv[l].uv[:] for l in t.loops]); p=(p%1.0001 if p.min()<0 or p.max()>1.001 else p)*res-.5
        x0,y0=np.maximum(np.floor(p.min(0)).astype(int)-1,0); x1,y1=np.minimum(np.ceil(p.max(0)).astype(int)+2,res)
        if x1<=x0 or y1<=y0: continue
        X,Y=np.meshgrid(np.arange(x0,x1),np.arange(y0,y1)); a,b,c=p; d=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
        if abs(d)<1e-9: continue
        u=((b[1]-c[1])*(X-c[0])+(c[0]-b[0])*(Y-c[1]))/d; v=((c[1]-a[1])*(X-c[0])+(a[0]-c[0])*(Y-c[1]))/d; w=1-u-v; e=.06
        m=(u>=-e)&(v>=-e)&(w>=-e); A=attr[list(t.vertices)]
        val=u[...,None]*A[0]+v[...,None]*A[1]+w[...,None]*A[2]; out[y0:y1,x0:x1][m]=val[m]; hit[y0:y1,x0:x1]|=m
    return out,hit
def skinlike(a):
    r,g,b=a[...,0],a[...,1],a[...,2]; mx=a[...,:3].max(-1); mn=a[...,:3].min(-1); s=(mx-mn)/(mx+1e-4)
    return (r>g)&(g>b*.95)&(s>.16)&(s<.68)&(mx>.35)&((r-g)<.36)
def tone(a,mask,target):
    m=a[mask][:,:3]; g=lin(target)/np.median(m,0); return g
def material(name,col,nrm,rough,alpha=None,nstr=1):
    m=bpy.data.materials.new(name); m.use_nodes=True; nt=m.node_tree; b=nt.nodes['Principled BSDF']; b.inputs['Roughness'].default_value=rough; b.inputs['Specular IOR Level'].default_value=.35
    t=nt.nodes.new('ShaderNodeTexImage'); t.image=col; nt.links.new(t.outputs[0],b.inputs['Base Color'])
    if alpha: nt.links.new(t.outputs[1],b.inputs['Alpha']); m.blend_method='CLIP'
    if nrm: 
        t2=nt.nodes.new('ShaderNodeTexImage'); t2.image=nrm; nrm.colorspace_settings.name='Non-Color'; nm=nt.nodes.new('ShaderNodeNormalMap'); nm.inputs[0].default_value=nstr; nt.links.new(t2.outputs[0],nm.inputs['Color']); nt.links.new(nm.outputs[0],b.inputs['Normal'])
    return m
def plain(name,hexc,rough=.7,metal=0):
    m=bpy.data.materials.get(name)
    if m: return m
    m=bpy.data.materials.new(name); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']; c=lin(hexc); c=np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4); b.inputs['Base Color'].default_value=(*c,1); b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal; return m
def rigid(o,arm,bone):
    o.vertex_groups.clear(); o.vertex_groups.new(name=bone).add(range(len(o.data.vertices)),1,'REPLACE')
def follow(o,src):
    """take skin weights from the nearest point of the body"""
    from mathutils.kdtree import KDTree
    k=KDTree(len(src.data.vertices)); [k.insert(v.co,v.index) for v in src.data.vertices]; k.balance(); gn=[g.name for g in src.vertex_groups]
    for v in o.data.vertices:
        acc={}
        for co,i,d in k.find_n(v.co,4):
            for g in src.data.vertices[i].groups: acc[gn[g.group]]=acc.get(gn[g.group],0)+g.weight/(d+.01)
        s=sum(acc.values())
        for n,x in sorted(acc.items(),key=lambda t:-t[1])[:4]: (o.vertex_groups.get(n) or o.vertex_groups.new(name=n)).add([v.index],x/s,'REPLACE')
def newmesh(name,V,F,mat,UV=None,smooth=True):
    me=bpy.data.meshes.new(name); me.from_pydata(V,[],F); me.materials.append(mat); o=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(o)
    u=me.uv_layers.new(name='UVMap')
    if UV: 
        for l in me.loops: u.data[l.index].uv=UV[l.vertex_index]
    for p in me.polygons: p.use_smooth=smooth
    return o
def build(name,c):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.context.scene.render.fps=30
    res=c['res']; arm,bm=imp(c['body']); body=part(bm,lambda m:'body' in m); extra=[]
    if c['head']==c['body']: ha,hm=arm,bm
    else: ha,hm=imp(c['head'])
    head=part(hm,lambda m:'head' in m or 'opac' in m); 
    if c['head']!=c['body']:
        d=arm.data.bones['Bip01 Neck'].head_local-ha.data.bones['Bip01 Neck'].head_local
        for k in head.data.shape_keys.key_blocks:
            for v in k.data: v.co+=d
        for v in head.data.vertices: v.co+=d
    for k in list(head.data.shape_keys.key_blocks)[1:]:
        if k.name in KEYS: k.name=KEYS[k.name]
        else: head.shape_key_remove(k)
    body.shape_key_clear() if body.data.shape_keys else None
    W=weights(body); HW=weights(head)
    # ---- head paint
    f=lambda n,k:glob.glob(f'{RB}/{n}/*_{k}.tga')
    H=load(f(c['head'],'head_color')[0],1024); HN=load(f(c['head'],'head_normal')[0],1024 if res>512 else 512)
    yy,xx=np.mgrid[0:1024,0:1024]/1024; mouth=(yy<.40)&(xx<.2)|(yy<.16)&(xx<.36)   # v is up
    face=(xx>.34)&(xx<.66)&(yy>.5)&(yy<.74)&skinlike(H); g=tone(H,face,c['skin'])
    sk=blur(skinlike(H).astype(np.float32)[...,None],3); hi=np.where(g>1,1+(g-1)*.9,g)
    dark=np.minimum(g,1)*(np.array([.74,.69,.66]) if c['head'] in('Female_Adult_09','Female_Adult_07','Male_Adult_01','Female_Adult_12') else np.array([.96,.94,.93]))
    N=H.copy(); N[...,:3]=H[...,:3]*(hi*sk+dark*(1-sk)); N[mouth]=H[mouth]
    eye=(yy<.14)&(xx>.24)&(xx<.28)&(yy>.045)&(yy<.10); L=H[...,:3].mean(-1,keepdims=True)
    N[eye,:3]=(L*np.array([.62,.40,.26]))[eye]
    if c.get('scarf'):
        sc=(H[...,0]>H[...,1]*1.45)&(H[...,2]>H[...,1]*1.05)&~mouth; det=L/(blur(L,20)+.02); N[sc,:3]=(lin(c['scarf'])*np.clip(det,.6,1.25))[sc]
    if res==512: N=N.reshape(512,2,512,2,4).mean((1,3))
    N[...,3]=1
    mh=material('head_'+name,image('h_'+name,N,'JPEG'),image('hn_'+name,HN,'JPEG'),.55,nstr=.8)
    op=f(c['head'],'opacity_color'); mo=None
    if op:
        O=load(op[0],512); O[...,:3]*=np.array([.75,.7,.68]); mo=material('hair_'+name,image('o_'+name,O,'PNG'),None,.6,alpha=1)
    for i,m in enumerate(head.data.materials):
        head.data.materials[i]=mo if 'opac' in m.name.lower() and mo else mh
    if c.get('afro'):   # loose afro -> thick short curls, as on the reference sheet
        hb=arm.data.bones['Bip01 Head'].head_local+Vector((0,-.015,.075))
        base=[v.co.copy() for v in head.data.shape_keys.key_blocks[0].data]
        for i,co in enumerate(base):
            q=co-hb; r=q.length
            if co.z<hb.z-.045 or r<.098 or q.y<-.085 and q.z<.05: continue
            e=Vector((q.x/.092,q.y/.112,q.z/.118)).length
            if e<=1: continue
            t=(1+(e-1)*.72)/e; dv=q*t-q
            for k in head.data.shape_keys.key_blocks: k.data[i].co+=dv
            head.data.vertices[i].co+=dv
    # ---- body paint
    B=load(f(c['body'],'body_color')[0],1024); BN=load(f(c['body'],'body_normal')[0],res)
    nv=len(body.data.vertices); A=np.zeros((nv,11),np.float32)
    for v in body.data.vertices:
        w=W[v.index]; s=sum(w.values()) or 1; q=lambda *k:sum(x for n,x in w.items() if any(t in n for t in k))/s
        A[v.index]=[*v.co,q('Spine','Clavicle','Neck','Head'),q('UpperArm','Forearm'),q('Hand','Finger'),q('Thigh','Calf'),q('Foot','Toe'),q('Pelvis'),v.normal.y,q('Calf','Foot','Toe')]
    R,hit=raster(body,1024,A); P=R[...,:3]; tor,armw,hand,leg,foot,pel,ny,calf=[R[...,i] for i in range(3,11)]
    fb=arm.data.bones; ank=fb['Bip01 L Foot'].head_local.z; hipz=fb['Bip01 L Thigh'].head_local.z; knee=fb['Bip01 L Calf'].head_local.z
    sl=skinlike(B); L=B[...,:3].mean(-1)
    bare=sl&((hand>.3)|(armw>.4)|((calf>.4)&bool(c.get('socks')))) if c['body']!='Female_Child_02' else sl&((hand>.3)|(foot>.3))
    shoe=(foot>.45)&(P[...,2]<ank+.06)&~bare
    if c['body'] in('Male_Adult_16','Male_Adult_11','Business_Male_06','Female_Adult_01','Female_Adult_08'):
        blue=(leg>.5)|((pel>.5)&(P[...,2]<hipz+.02))
        if c['body'] in('Male_Adult_16','Female_Adult_08','Female_Adult_01'): denim=(B[...,2]>B[...,0]*1.06); blue=blue&(P[...,2]<hipz+.09)
        # the shirt hem hangs over the hips: trust the colour of the original cloth there
        if c['body']=='Male_Adult_11': shirtc=(np.abs(B[...,:3]-np.array([.19,.18,.14])).sum(-1)<.16); lower=(P[...,2]<hipz+.14)&(armw<.3)&(hand<.2)&~(shirtc&(P[...,2]>hipz-.1))
        elif c['body']=='Business_Male_06': lower=(L<.35)&(armw<.3)&(hand<.2)
        elif c['body']=='Female_Adult_01': lower=~((B[...,0]>B[...,1]*1.35))&(armw<.3)&(hand<.2)&(P[...,2]<hipz+.2)
        elif c['body']=='Female_Adult_08': lower=(np.abs(B[...,2]-B[...,0])>.06)&(armw<.3)&(hand<.2)&(P[...,2]<hipz+.14)
        else: lower=(P[...,2]<hipz+.14)&(leg+pel>.5)&(hand<.2)&~((B[...,2]>B[...,0]*1.7)&(P[...,2]>hipz-.08))
    elif c['body']=='Female_Adult_02': lower=(P[...,2]<hipz+.12)&(armw<.3)&(hand<.2)&(B[...,2]>B[...,0]*1.1)&(L<.5)
    else: lower=(leg>.5)&(P[...,2]<knee+.12)
    
    if c['body'] in('Male_Adult_16','Male_Adult_11','Female_Adult_08'): U=np.mgrid[0:1024,0:1024][1]/1024; lower=lower&~((U>.322)&(U<.678))|(leg>.4)&~((U>.322)&(U<.678))
    lower&=~bare&~shoe; shirt=hit&~bare&~shoe&~lower
    out=B.copy(); det=lambda r:np.clip(L/(blur(np.where(hit,L,L[hit].mean())[...,None],r)[...,0]+.015),.55,1.5)
    d1=det(26); d2=det(60); nrmB=load(f(c['body'],'body_normal')[0],1024)
    fold=1+.55*(nrmB[...,1]-.5)+.25*(nrmB[...,0]-.5)
    # bright cloth needs softer folds than dark cloth
    def cloth(mask,hexc,det,k): out[mask,:3]=(lin(hexc)*(det[mask][:,None]**k))
    cloth(shirt,c['top'],fold if c.get('tee') else np.clip(d1,.7,1.25)*fold**.5,1 if c.get('tee') else .7)
    if c.get('sleeve'): cloth(shirt&(armw>.45),c['sleeve'],fold,.8); cloth(shirt&(P[...,2]>fb['Bip01 Neck'].head_local.z-.035),c['sleeve'],fold,.8); cloth(shirt&(np.abs(B[...,2]-B[...,0])<.5)&(B[...,2]>B[...,0]*1.03),c['sleeve'],fold,.8)
    cloth(lower,c['legs'],np.clip(d2,.75,1.08)*fold**.5,.85)
    if c.get('socks') or name.startswith('boy') or name=='girl3': cloth(lower,c['legs'],fold*np.clip(d2,.9,1.03),.9)
    if c.get('kameez'):
        band=shirt&((P[...,2]<knee+.02)&(P[...,2]>knee-.16)&(leg<.5)|(armw>.4)&(hand>.02)); out[band,:3]=lin('#c9a24a')*fold[band][:,None]
    wrist=shirt&(armw>.4)&(np.linalg.norm(P-np.where(P[...,:1]>0,np.array(fb['Bip01 L Hand'].head_local),np.array(fb['Bip01 R Hand'].head_local)),axis=-1)<.1)
    VU,UU=np.mgrid[0:1024,0:1024]/1024
    if c['body']=='Male_Adult_11': hem=shoe&(VU>.5)
    elif c['body'] in('Female_Adult_08','Female_Adult_01'): hem=shoe&(VU<.6)
    else: hem=shoe&False
    shoe=shoe&~hem; cloth(hem,c['legs'],np.clip(d2,.75,1.08)*fold**.5,.85)
    if c['body'] in('Male_Adult_16','Female_Adult_08'): cloth(wrist,'#1c1c20',det(8),.8)
    if c['shoes']: cloth(shoe,c['shoes'],det(16),.8)
    gb=tone(B,bare&(hand>.3),c['skin']); out[bare,:3]=B[bare,:3]*gb
    if c.get('socks'):
        s=bare&(calf>.4)&(P[...,2]<ank+.26); cloth(s,'#eceae6',fold,.6)
    if c.get('trim'):
        for sd in 'LR':
            a,b=fb[f'Bip01 {sd} UpperArm'].head_local,fb[f'Bip01 {sd} Hand'].head_local; ax=np.array((b-a).normalized()); t=(P-np.array(a))@ax
            m=shirt&(armw>.5)&((P[...,0]>0)==(a.x>0)); 
            if not m.any(): continue
            e=np.percentile(t[m],99.3); out[m&(t>e-.013),:3]=lin('#8e2430'); out[m&(t>e-.019)&(t<=e-.013),:3]=lin('#eeeae2')
    # bleed past the seams
    bl=hit.copy()
    for _ in range(4):
        for sh in((0,1),(0,-1),(1,0),(-1,0)):
            s=np.roll(bl,sh,(0,1)); r=np.roll(out,sh,(0,1)); m=s&~bl; out[m]=r[m]; bl|=m
    if res==512: out=out.reshape(512,2,512,2,4).mean((1,3))
    out[...,3]=1
    mb=material('body_'+name,image('b_'+name,out,'JPEG'),image('bn_'+name,BN,'JPEG'),.82,nstr=.35 if c.get('sleeve') else .9)
    body.data.materials.clear(); body.data.materials.append(mb)
    # ---- logo decals: the official artwork, shared by everyone
    if c.get('logo'):
        kind=c['logo']; li=bpy.data.images.load(LOGO.replace('.png','_light.png' if kind=='polo' else '_dark.png')); ml=material('logo_'+kind,li,None,.8,alpha=1); ml.blend_method='BLEND'
        asp=li.size[1]/li.size[0]; s2=fb['Bip01 Spine2'].head_local; nk=fb['Bip01 Neck'].head_local
        spots=[('f',0,nk.z-.20,.235),('b',0,nk.z-.17,.27)] if kind=='tee' else [('f',.085,nk.z-.155,.095),('b',0,nk.z-.17,.26)]
        V=[];F=[];UV=[]; import mathutils.bvhtree as bt
        dg=bt.BVHTree.FromPolygons([v.co for v in body.data.vertices],[tuple(p.vertices) for p in body.data.polygons])
        for side,x,z,w in spots:
            nx,nz=14,7; sgn=-1 if side=='f' else 1; b0=len(V); ok=True
            for j in range(nz+1):
                for i in range(nx+1):
                    u,v=i/nx,j/nz; px=x+(u-.5)*w*(1 if side=='f' else -1); pz=z+(v-.5)*w*asp
                    h=dg.ray_cast(Vector((px,sgn*.6,pz)),Vector((0,-sgn,0))); p=h[0] or Vector((px,sgn*.1,pz)); V.append(p+Vector((0,sgn*.0035,0))); UV.append((u,v))
            for j in range(nz):
                for i in range(nx): a=b0+j*(nx+1)+i; F.append((a,a+1,a+nx+2,a+nx+1))
        lo=newmesh('logo',V,F,ml,UV); follow(lo,body); extra.append(lo)
    # ---- ID card on a lanyard
    import mathutils.bvhtree as bt
    if c.get('card'):
        dg=bt.BVHTree.FromPolygons([v.co for v in body.data.vertices],[tuple(p.vertices) for p in body.data.polygons]); nk=fb['Bip01 Neck'].head_local; V=[];F=[]
        for sx in(-1,1):
            b0=len(V); n=12
            for i in range(n+1):
                t=i/n; x=sx*(.062*(1-t)**.8+.004); z=nk.z+.015-t*.30
                h=dg.ray_cast(Vector((x,-.6,z)),Vector((0,1,0))); y=(h[0].y if h[0] else nk.y-.06)-.009
                for e in(-.0065,.0065): V.append(Vector((x+e,y,z)))
            for i in range(n): a=b0+i*2; F.append((a,a+1,a+3,a+2) if sx else 0)
        st=newmesh('lanyard',V,F,plain('strap','#e9e6e0',.8)); st.data.materials[0].use_backface_culling=False; follow(st,body); extra.append(st)
        z=nk.z-.335; y=min(v.y for v in V)-.006; b=bmesh.new(); bmesh.ops.create_cube(b,size=1); me=bpy.data.meshes.new('card'); b.to_mesh(me); card=bpy.data.objects.new('card',me); bpy.context.scene.collection.objects.link(card)
        for v in me.vertices: v.co=Vector((v.co.x*.054,v.co.y*.003+y,v.co.z*.082+z))
        me.materials.append(plain('card','#f6f4ee',.35)); me.uv_layers.new(name='UVMap'); follow(card,body); extra.append(card)
        yy0=y-.0025; cl=newmesh('cardlogo',[Vector((-.022,yy0,z+.012)),Vector((.022,yy0,z+.012)),Vector((.022,yy0,z+.0315)),Vector((-.022,yy0,z+.0315))],[(0,1,2,3)],material('logo_tee',bpy.data.images.load(LOGO.replace('.png','_dark.png')),None,.6,alpha=1),[(0,0),(1,0),(1,1),(0,1)]); cl.data.materials[0].blend_method='BLEND'; follow(cl,body); extra.append(cl)
    if c.get('bag'): extra+=bag(arm,body)
    if c.get('kameez'): extra.append(dupatta(arm,body))
    # ---- assemble
    for b in list(hm.users_collection): pass
    for o in {bm,hm}: bpy.data.objects.remove(o)
    if ha is not arm: bpy.data.objects.remove(ha)
    bpy.ops.object.select_all(action='DESELECT'); arm.select_set(True); bpy.context.view_layer.objects.active=arm; bpy.ops.object.mode_set(mode='EDIT')
    for b in list(arm.data.edit_bones):
        if facial(b.name) or tip(b.name) or 'Nub' in b.name or 'Footsteps' in b.name: arm.data.edit_bones.remove(b)
    bpy.ops.object.mode_set(mode='OBJECT')
    body.name='body'; head.name='head'
    if extra:
        by={}
        for o in extra: by.setdefault(o.data.materials[0].name,[]).append(o)
    for o in [body,head]+extra:
        o.parent=arm; o.modifiers.clear(); o.modifiers.new('a','ARMATURE').object=arm
    top=max(v.co.z for v in head.data.vertices); s=c['h']/(top-(.03 if c.get('afro') else 0)); arm.scale=(s,)*3
    arm.name=name; bpy.context.view_layer.update()
    tri=sum(len(p.vertices)-2 for o in [body,head]+extra for p in o.data.polygons)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/{name}.glb',export_format='GLB',use_selection=True,export_animations=False,export_morph=True,export_morph_normal=False,export_image_format='WEBP',export_image_quality=82,export_yup=True,export_tangents=False)
    print('CAST',name,'tris',tri,'bones',len(arm.data.bones),'scale',round(s,3),'KB',os.path.getsize(f'{OUT}/{name}.glb')//1024,flush=True)
def dupatta(arm,body):
    fb=arm.data.bones; nk=fb['Bip01 Neck'].head_local; import mathutils.bvhtree as bt
    dg=bt.BVHTree.FromPolygons([v.co for v in body.data.vertices],[tuple(p.vertices) for p in body.data.polygons]); V=[];F=[];UV=[]; n=44; m=6
    for i in range(n+1):
        t=i/n*2-1; s=abs(t); sd=-1 if t<0 else 1
        for j in range(m+1):
            w=j/m-.5; fr=min(1,max(0,(s-.22)/.2))
            if s<.42:   # round the back of the neck, over the shoulders
                a=s/.42*2.2; rr=.078+.085*(w+.5)+.008*math.sin(j*2.4+i*.5); p=Vector((sd*math.sin(a)*rr*1.12,nk.y+.02+math.cos(a)*rr,nk.z+.03-.13*(w+.5)*(1-s)-.03*s/.42))
            else:
                k=(s-.42)/.58; x=sd*(.083+.018*k+w*.085); z=nk.z-.02-k*.62; h=dg.ray_cast(Vector((x,-.6,z)),Vector((0,1,0))); y=(h[0].y if h[0] else nk.y-.10)-.012-.007*math.sin(j*2.4+k*3); p=Vector((x,y,z))
            V.append(p); UV.append((j/m,t*4))
    for i in range(n):
        for j in range(m): a=i*(m+1)+j; F.append((a,a+1,a+m+2,a+m+1))
    mt=plain('dupatta','#d9b35c',.75); mt.use_backface_culling=False; o=newmesh('dupatta',V,F,mt,UV); follow(o,body); return o
def bag(arm,body):
    fb=arm.data.bones; nk=fb['Bip01 Neck'].head_local; import mathutils.bvhtree as bt
    dg=bt.BVHTree.FromPolygons([v.co for v in body.data.vertices],[tuple(p.vertices) for p in body.data.polygons])
    back=max((dg.ray_cast(Vector((x,.6,nk.z-dz)),Vector((0,-1,0)))[0] or Vector((0,0,0))).y for x in(-.05,0,.05) for dz in(.12,.2,.3)); out=[]
    def box(n,c,s,mat,r,taper=1,seg=3):
        b=bmesh.new(); bmesh.ops.create_cube(b,size=1)
        for v in b.verts:
            k=taper if v.co.z>0 else 1; v.co=Vector((v.co.x*s[0]*k,v.co.y*s[1]*(.8 if v.co.z>0 else 1),v.co.z*s[2]))
        bmesh.ops.bevel(b,geom=b.edges[:],offset=r,segments=seg,affect='EDGES',profile=.6); me=bpy.data.meshes.new(n); b.to_mesh(me); o=bpy.data.objects.new(n,me); bpy.context.scene.collection.objects.link(o)
        for v in me.vertices: v.co+=Vector(c)
        for p in me.polygons: p.use_smooth=True
        me.materials.append(mat); me.uv_layers.new(name='UVMap'); wn=o.modifiers.new('n','WEIGHTED_NORMAL'); wn.keep_sharp=False; bpy.context.view_layer.objects.active=o; bpy.ops.object.modifier_apply(modifier='n'); rigid(o,arm,'Bip01 Spine2'); out.append(o)
    f=plain('bag','#26262a',.78); g=plain('bag2','#34343a',.7); z=plain('zip','#b98a3a',.35,.8); y=back
    box('b1',(0,y+.085,nk.z-.235),(.30,.15,.44),f,.055,.84); box('b2',(0,y+.172,nk.z-.315),(.235,.055,.22),g,.024,.96); box('b3',(0,y+.165,nk.z-.135),(.19,.03,.09),g,.013,.9)
    box('z1',(0,y+.2,nk.z-.213),(.2,.006,.006),z,.002,1,1); box('z2',(0,y+.181,nk.z-.1),(.15,.005,.005),z,.002,1,1); box('z3',(.06,y+.203,nk.z-.235),(.007,.004,.035),z,.002,1,1)
    V=[];F=[]
    for sx in(-1,1):
        b0=len(V); pts=[Vector((sx*.085,y+.03,nk.z-.06))]
        for i in range(15):
            th=math.radians(62+i*8.6); x=sx*(.088+.022*math.sin(i/14*math.pi)); C=Vector((x,nk.y-.005,nk.z-.17)); d=Vector((0,math.cos(th),math.sin(th))); h=dg.ray_cast(C+d*.5,-d); pts.append(h[0]+d*.009 if h[0] else pts[-1])
        z1=pts[-1].z
        for i in range(1,9):
            x=sx*(.088+.05*i/8); z0=z1+(nk.z-.36-z1)*i/8; h=dg.ray_cast(Vector((x,-.6,z0)),Vector((0,1,0))); pts.append(h[0]+Vector((0,-.009,0)) if h[0] else pts[-1]+Vector((0,0,-.03)))
        pts.append(Vector((sx*.165,.0,nk.z-.39))); pts.append(Vector((sx*.12,y+.05,nk.z-.40)))
        for i,p in enumerate(pts):
            for e in(-.024,.024): V.append(p+Vector((e,0,0)))
        for i in range(len(pts)-1): a=b0+i*2; F.append((a,a+1,a+3,a+2))
    st=newmesh('straps',V,F,plain('bagstrap','#1f1f22',.85)); m=st.modifiers.new('s','SOLIDIFY'); m.thickness=.007; m.offset=0
    bpy.context.view_layer.objects.active=st; st.select_set(True); bpy.ops.object.modifier_apply(modifier='s'); follow(st,body); out.append(st); return out
os.makedirs(OUT,exist_ok=True)
for n,c in CAST.items():
    if not ONLY or n in ONLY:
        try: build(n,c)
        except Exception as e: import traceback; traceback.print_exc(); print('FAILED',n,e)
