"""Denoises the baked light with OpenImageDenoise and stores it as sqrt(light/4) in WebP."""
import bpy,sys,os
import numpy as np
d=sys.argv[-1]
for g in('room','ground','bldg','home','college'):
    if not os.path.exists(f'{d}/lm_{g}.exr'): continue
    bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene; im=bpy.data.images.load(f'{d}/lm_{g}.exr'); w,h=im.size; sc.use_nodes=True; nt=sc.node_tree; nt.nodes.clear()
    a=nt.nodes.new('CompositorNodeImage'); a.image=im; b=nt.nodes.new('CompositorNodeDenoise'); b.use_hdr=True; c=nt.nodes.new('CompositorNodeComposite'); nt.links.new(a.outputs[0],b.inputs[0]); nt.links.new(b.outputs[0],c.inputs[0])
    sc.render.resolution_x=w; sc.render.resolution_y=h; sc.render.resolution_percentage=100; co=bpy.data.objects.new('c',bpy.data.cameras.new('c')); sc.collection.objects.link(co); sc.camera=co
    sc.render.image_settings.file_format='OPEN_EXR'; sc.render.image_settings.color_depth='32'; sc.render.filepath=f'{d}/dn_{g}.exr'; bpy.ops.render.render(write_still=True)
    i2=bpy.data.images.load(f'{d}/dn_{g}.exr'); p=np.empty(w*h*4,np.float32); i2.pixels.foreach_get(p); p=p.reshape(h,w,4)
    p[...,:3]=np.sqrt(np.clip(p[...,:3]/4,0,1)); p[...,3]=1
    o=bpy.data.images.new('o',w,h); o.colorspace_settings.name='Non-Color'; o.pixels.foreach_set(p.ravel()); o.filepath_raw=f'{d}/lm_{g}.png'; o.file_format='PNG'; o.save(); print('DN',g,w,float(p[...,:3].mean()),float((p[...,:3]>.99).mean()))
