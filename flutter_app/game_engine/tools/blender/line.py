# contact sheet of finished characters: blender -b -P line.py -- dir out.png mode names...
import bpy,sys,math,os
a=sys.argv[sys.argv.index('--')+1:]; d,out,mode=a[:3]; names=a[3:]
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene; W=bpy.data.worlds.new('w'); sc.world=W; W.use_nodes=True; W.node_tree.nodes['Background'].inputs[0].default_value=(.62,.68,.75,1); W.node_tree.nodes['Background'].inputs[1].default_value=.75
s=bpy.data.lights.new('s','SUN'); s.energy=3.2; s.angle=.05; s.color=(1,.93,.82); so=bpy.data.objects.new('s',s); so.rotation_euler=(.85,.25,.5); sc.collection.objects.link(so)
x=0; rows=2 if mode=='full' else 1; sp=.95 if mode=='full' else .52
for r in range(rows):
    for i,n in enumerate(names):
        old=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=f'{d}/{n}.glb'); new=[o for o in bpy.data.objects if o not in old]; e=bpy.data.objects.new('e',None); sc.collection.objects.link(e)
        arm=next(o for o in new if o.type=='ARMATURE')
        for o in new:
            if o.parent is None: o.parent=e
        for sd in 'LR':
            b=arm.pose.bones.get(f'Bip01 {sd} UpperArm')
            if b: 
                from mathutils import Matrix,Vector
                h=b.matrix.translation.copy(); k=1 if h.x>0 else -1
                b.matrix=Matrix.Translation(h)@Matrix.Rotation(k*.72,4,'Y')@Matrix.Translation(-h)@b.matrix
        e.location=(i*sp,0,-r*2.0); e.rotation_euler=(0,0,math.pi if r else (.35 if mode!='full' else .25))
        if mode!='full': 
            top=max((o.matrix_world@v.co).z for o in new if o.type=='MESH' for v in o.data.vertices); e.location.z=-top
c=bpy.data.cameras.new('c'); co=bpy.data.objects.new('c',c); sc.collection.objects.link(co); sc.camera=co; c.type='ORTHO'; co.rotation_euler=(math.pi/2,0,0); n=len(names)
c.ortho_scale=n*sp; co.location=((n-1)*sp/2,-6,-.08 if mode=='full' else -.19)
sc.render.engine='BLENDER_EEVEE_NEXT'; sc.render.resolution_x=1800; sc.render.resolution_y=int(1800*(4.0 if mode=='full' else .42)/(n*sp)); sc.eevee.taa_render_samples=24; sc.render.filepath=out; sc.view_settings.view_transform='AgX'; sc.view_settings.look='AgX - Medium High Contrast'; bpy.ops.render.render(write_still=True)
