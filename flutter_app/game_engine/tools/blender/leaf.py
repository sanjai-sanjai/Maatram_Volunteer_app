"""Draws the two leaf sprays (broad-leaf branch, coconut frond) used on the trees."""
import bpy,sys,math,random,bmesh
from mathutils import Vector,Matrix
out=sys.argv[-1]; R=random.Random(4)
def run(kind):
    bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene; mats=[]
    for c in((.16,.30,.035),(.24,.38,.05),(.10,.20,.03),(.36,.42,.07)):
        m=bpy.data.materials.new('l'); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(*c,1); b.inputs['Roughness'].default_value=.45; mats.append(m)
    tw=bpy.data.materials.new('t'); tw.use_nodes=True; tw.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.12,.08,.04,1)
    def leaf(p,a,L,W,z,m):
        V=[];F=[];n=7
        for i in range(n+1):
            t=i/n; w=W*math.sin(math.pi*t**.8)**.8; dr=-.18*L*t*t
            for e in(-1,0,1): V.append(Vector((t*L,e*w,(.10*W if e==0 else .32*w)*-1+dr)))
        for i in range(n):
            for e in range(2): q=i*3+e; F.append((q,q+3,q+4,q+1))
        me=bpy.data.meshes.new('l'); me.from_pydata(V,[],F); me.materials.append(m); [setattr(f,'use_smooth',True) for f in me.polygons]
        o=bpy.data.objects.new('l',me); o.matrix_world=Matrix.Translation((p[0],p[1],z))@Matrix.Rotation(a,4,'Z')@Matrix.Rotation(R.uniform(-.5,.5),4,'X')@Matrix.Rotation(R.uniform(-.35,.15),4,'Y'); sc.collection.objects.link(o)
    def twig(p,q,w):
        d=(Vector(q)-Vector(p)); s=Vector((-d.y,d.x,0)).normalized()*w; me=bpy.data.meshes.new('t'); me.from_pydata([Vector((*p,-.02))-s,Vector((*p,-.02))+s,Vector((*q,-.02))+s*.5,Vector((*q,-.02))-s*.5],[],[(0,1,2,3)]); me.materials.append(tw); sc.collection.objects.link(bpy.data.objects.new('t',me))
    if kind=='leaf':
        for k in range(7):
            a=-.2+k*.9+R.uniform(-.2,.2); st=Vector((R.uniform(-.1,.1),R.uniform(-.1,.1))); L=R.uniform(.55,.72); e=st+Vector((math.cos(a),math.sin(a)))*L; twig(st,e,.008)
            for j in range(8):
                t=.18+j*.115; p=st.lerp(e,min(t,1)); leaf(p,a+(1 if j%2 else -1)*R.uniform(.6,1.15),R.uniform(.24,.34),R.uniform(.062,.085),R.uniform(0,.12),mats[R.choices(range(4),(5,4,3,1.5))[0]])
            leaf(e,a,R.uniform(.22,.3),.07,.1,mats[1])
    else:
        twig((0,-1),(0,1),.02)
        for j in range(46):
            y=-.96+j*.0415; t=j/45; L=.86*math.sin(math.pi*(.16+.8*t))**.7
            for s in(-1,1): leaf((0,y),math.pi/2-s*(1.02-.55*t),L,.021,R.uniform(0,.05),mats[R.choice((0,1,0,3))])
    c=bpy.data.cameras.new('c'); c.type='ORTHO'; c.ortho_scale=2; co=bpy.data.objects.new('c',c); co.location=(0,0,5); sc.collection.objects.link(co); sc.camera=co
    w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(1,1,1,1); w.node_tree.nodes['Background'].inputs[1].default_value=.85
    s=bpy.data.lights.new('s','SUN'); s.energy=1.6; so=bpy.data.objects.new('s',s); so.rotation_euler=(.6,.5,0); sc.collection.objects.link(so)
    sc.render.engine='BLENDER_EEVEE_NEXT'; sc.render.film_transparent=True; sc.render.resolution_x=sc.render.resolution_y=512; sc.view_settings.view_transform='Standard'; sc.render.image_settings.color_mode='RGBA'; sc.render.filepath=f'{out}/{kind}.png'; bpy.ops.render.render(write_still=True)
run('leaf'); run('frond')
