"""Samples Microsoft Rocketbox motions (MIT) into one compact file.
blender -b -P anims.py -- <folder with .max.fbx> <out.bin>"""
import bpy,sys,os,glob,json,struct
import numpy as np
src,out=sys.argv[-2:]
FACE=lambda n: any(k in n for k in('Eye','Jaw','lip','Lip','Mouth','Tongue','Masseter','Caninus','Cheek','Nose','brow')) 
clips={};blob=bytearray();bones=None
for f in sorted(glob.glob(src+'/*.fbx')):
    n=os.path.basename(f)[:-8]
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.fbx(filepath=f)
    arm=next(o for o in bpy.data.objects if o.type=='ARMATURE')
    P=[b for b in arm.pose.bones if b.name.startswith('Bip01 ') and not FACE(b.name) and 'Nub' not in b.name and 'Footsteps' not in b.name and not(len(b.name.split('Finger')[-1])==2 and b.name[-1]=='2')]
    names=[b.name for b in P]
    if bones is None: bones=names; print(len(bones),bones)
    P=[arm.pose.bones[b] for b in bones]
    a=arm.animation_data.action; s,e=map(int,a.frame_range); e=min(e,s+300); fr=list(range(s,e+1,2))
    Q=np.zeros((len(fr),len(bones),4)); T=np.zeros((len(fr),3))
    for i,x in enumerate(fr):
        bpy.context.scene.frame_set(x); bpy.context.view_layer.update()
        for j,b in enumerate(P):
            m=b.matrix if b.parent is None else b.parent.matrix.inverted()@b.matrix
            if b.parent is None: m=arm.matrix_world@m; T[i]=m.translation
            q=m.to_quaternion(); Q[i,j]=(q.x,q.y,q.z,q.w)
    for i in range(1,len(fr)):
        fl=(Q[i]*Q[i-1]).sum(-1)<0; Q[i][fl]*=-1
    d=T[-1]-T[0]; sec=(e-s)/30
    loco='walk' in n or 'run' in n
    if loco:
        k=np.linspace(0,1,len(fr))[:,None]; T[:,:2]-=(d*k)[:,:2]
    T[:,:2]-=T[0,:2]*(1 if loco else 1)
    rest=(arm.matrix_world@arm.data.bones[bones[0]].matrix_local).translation.z
    clips[n]=dict(at=len(blob),n=len(fr),sec=round(sec,3),hip=round(rest,4),**({'speed':round(float(np.hypot(d[0],d[1]))/sec,3)} if loco else {}))
    blob+=np.round(Q*32767).astype('<i2').tobytes(); blob+=np.round(T*10000).astype('<i2').tobytes(); 
    print(n,clips[n],d.round(2),flush=True)
h=json.dumps(dict(bones=bones,clips=clips),separators=(',',':')).encode(); h+=b' '*(-len(h)%4)
open(out,'wb').write(struct.pack('<I',len(h))+h+bytes(blob)); print('bytes',len(blob))
