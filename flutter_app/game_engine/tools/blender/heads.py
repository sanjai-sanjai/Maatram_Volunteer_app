import bpy,glob,os,sys,math
bpy.ops.wm.read_factory_settings(use_empty=True)
root=sys.argv[-1]; names=sorted(n for n in os.listdir(root) if n!='anim')
sc=bpy.context.scene
def mat(n,c,nrm=None,op=None):
    m=bpy.data.materials.new(n); m.use_nodes=True; nt=m.node_tree; b=nt.nodes['Principled BSDF']; b.inputs['Roughness'].default_value=.6
    t=nt.nodes.new('ShaderNodeTexImage'); t.image=bpy.data.images.load(c); nt.links.new(t.outputs[0],b.inputs['Base Color'])
    if op: nt.links.new(t.outputs[1],b.inputs['Alpha'])
    return m
for i,n in enumerate(names):
    f=glob.glob(f'{root}/{n}/*_facial.fbx')[0]
    before=set(bpy.data.objects); bpy.ops.import_scene.fbx(filepath=f); new=[o for o in bpy.data.objects if o not in before]
    tx={os.path.basename(p).split('_',1)[1][:-4]:p for p in glob.glob(f'{root}/{n}/*.tga')}
    ms=[o for o in new if o.type=='MESH']
    if i<2:
        for o in new: print('OBJ',n,o.name,o.type,o.scale[:],o.rotation_euler[:],o.parent and o.parent.name, len(o.data.vertices) if o.type=='MESH' else (len(o.data.bones) if o.type=='ARMATURE' else ''))
        for o in ms: print('MAT',[m.name for m in o.data.materials], 'keys',len(o.data.shape_keys.key_blocks) if o.data.shape_keys else 0, [k.name for k in o.data.shape_keys.key_blocks][:200] if o.data.shape_keys and i==0 else '', tuple(round(x,2) for x in o.dimensions))
    for o in ms:
        for k,m in enumerate(o.data.materials):
            l=m.name.lower(); key='opacity_color' if 'opac' in l else 'head_color' if 'head' in l else 'body_color'
            if key not in tx: print('miss',n,m.name,list(tx)); continue
            o.data.materials[k]=mat(n+key,tx[key],op='opac' in key)
    e=bpy.data.objects.new('e'+n,None); sc.collection.objects.link(e)
    for o in new:
        if o.parent is None: o.parent=e
    e.location=((i%9)*.42,0,-(i//9)*.62)
    h=max((o.matrix_world@v.co).z for o in ms for v in o.data.vertices[:]) if ms else 1.8
    e.location.z-= h; 
    bpy.context.view_layer.update()
    t=bpy.data.curves.new(n,'FONT'); t.body=n.replace('Adult','A').replace('Business','Biz'); t.size=.045; to=bpy.data.objects.new(n,t); sc.collection.objects.link(to); to.location=((i%9)*.42-.19,-.4,-(i//9)*.62+.03); to.rotation_euler=(math.pi/2,0,0)
    # hide everything below chest: slice by mask
    for o in ms:
        g=o.modifiers.new('b','BOOLEAN') if False else None
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.5,.55,.6,1); w.node_tree.nodes['Background'].inputs[1].default_value=.8
s=bpy.data.lights.new('s','SUN'); s.energy=2.5; so=bpy.data.objects.new('s',s); so.rotation_euler=(.9,.3,.4); sc.collection.objects.link(so)
for o in [o for o in bpy.data.objects if o.type=='MESH']:
    import bmesh
    bm=bmesh.new(); bm.from_mesh(o.data); mw=o.matrix_world; top=max((mw@v.co).z for v in bm.verts)
    bmesh.ops.delete(bm,geom=[v for v in bm.verts if (mw@v.co).z<top-.5],context='VERTS'); o.modifiers.clear(); bm.to_mesh(o.data)
c=bpy.data.cameras.new('c'); c.type='ORTHO'; c.ortho_scale=3.85; co=bpy.data.objects.new('c',c); co.location=(1.68,-5,-.9); co.rotation_euler=(math.pi/2,0,0); sc.collection.objects.link(co); sc.camera=co
sc.render.engine='BLENDER_EEVEE_NEXT'; sc.render.resolution_x=1800; sc.render.resolution_y=930; sc.render.filepath=os.path.abspath('out/heads.png'); sc.view_settings.view_transform='AgX'; bpy.ops.render.render(write_still=True)
