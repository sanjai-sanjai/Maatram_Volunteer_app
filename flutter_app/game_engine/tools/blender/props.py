import bpy,sys,os,math
root=sys.argv[-1]; bpy.ops.wm.read_factory_settings(use_empty=True)
for n in sorted(os.listdir(root)):
    f=f'{root}/{n}/{n}.gltf'
    if not os.path.exists(f): continue
    old=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=f); new=[o for o in bpy.data.objects if o not in old]
    print('P',n,[(o.name,[round(x,2) for x in o.dimensions],len(o.data.polygons),[m.name for m in o.data.materials]) for o in new if o.type=='MESH'][:8],flush=True)
    for o in new: bpy.data.objects.remove(o)
