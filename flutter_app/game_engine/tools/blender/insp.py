import bpy,sys
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=sys.argv[-2])
for o in bpy.data.objects:
    print('OBJ',o.name,o.type,[round(x,3) for x in o.scale],[round(x,3) for x in o.dimensions],o.parent and o.parent.name)
    if o.type=='MESH': print(' V',len(o.data.vertices),'F',len(o.data.polygons),[m.name for m in o.data.materials],'K',[k.name for k in o.data.shape_keys.key_blocks] if o.data.shape_keys else 0)
    if o.type=='ARMATURE': print(' B',[b.name for b in o.data.bones])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=sys.argv[-1])
for a in bpy.data.actions: print('ACT',a.name,a.frame_range[:],len(a.fcurves),a.fcurves[0].data_path)
for o in bpy.data.objects: print(o.name,o.type,[round(x,3) for x in o.scale]); 
print(bpy.context.scene.render.fps)
