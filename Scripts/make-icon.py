"""Renders the app icon: the outline of the notch as one line, on a dark tile.

blender -b -P Scripts/make-icon.py -- <output folder>   → icon.png and icon-small.png (thicker line, for 16 and 32 px)
"""
import bpy,bmesh,math,os,sys
from mathutils import Vector
D=sys.argv[-1]
P=bpy.context.preferences.addons['cycles'].preferences; P.compute_device_type='METAL'; P.get_devices()
for d in P.devices: d.use=d.type=='METAL'
def srgb(h): return tuple(((int(h[i:i+2],16)/255+.055)/1.055)**2.4 if int(h[i:i+2],16)>10 else int(h[i:i+2],16)/255/12.92 for i in(0,2,4))
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True); S=bpy.context.scene; S.render.engine='CYCLES'; c=S.cycles; c.device='GPU'; c.samples=96; c.use_denoising=True; c.max_bounces=6
    S.render.resolution_x=S.render.resolution_y=1024; S.render.film_transparent=True; S.render.image_settings.color_depth='8'; S.view_settings.view_transform='Standard'
    cd=bpy.data.cameras.new('c'); cd.type='ORTHO'; cd.ortho_scale=10.24; o=bpy.data.objects.new('c',cd); S.collection.objects.link(o); o.location=(0,0,20); S.camera=o
    W=bpy.data.worlds.new('w'); S.world=W; W.use_nodes=True; W.node_tree.nodes['Background'].inputs[0].default_value=(.5,.55,.65,1); W.node_tree.nodes['Background'].inputs[1].default_value=.25
    for loc,e,size,col in[((-5,8,9),700,5,(1,.95,.9)),((7,-3,8),160,6,(.7,.8,1)),((0,9,3),260,4,(1,1,1))]:
        l=bpy.data.lights.new('a','AREA'); l.energy=e; l.size=size; l.color=col; q=bpy.data.objects.new('a',l); S.collection.objects.link(q); q.location=loc; q.rotation_euler=(-q.location).to_track_quat('-Z','Y').to_euler()
def mat(col,rough=.3,metal=0,em=0,coat=0,grad=None):
    m=bpy.data.materials.new('m'); m.use_nodes=True; t=m.node_tree; b=t.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(*srgb(col),1); b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal; b.inputs['Coat Weight'].default_value=coat; b.inputs['Emission Color'].default_value=(*srgb(col),1); b.inputs['Emission Strength'].default_value=em
    if grad:
        tc=t.nodes.new('ShaderNodeTexCoord'); mp=t.nodes.new('ShaderNodeMapping'); mp.vector_type='POINT'; t.links.new(tc.outputs['Object'],mp.inputs[0])
        mp.inputs['Scale'].default_value=(1/grad[0],)*3; mp.inputs['Location'].default_value=(.5,0,0); mp.inputs['Rotation'].default_value=(0,0,grad[2]); n=t.nodes.new('ShaderNodeValToRGB'); s=t.nodes.new('ShaderNodeSeparateXYZ'); t.links.new(mp.outputs[0],s.inputs[0]); cr=n.color_ramp
        cs=grad[1]; 
        for i,c in enumerate(cs):
            e=cr.elements[i] if i<2 else cr.elements.new(1); e.position=0 if i==0 else 1; 
        for i,c in enumerate(cs): cr.elements[i].position=i/(len(cs)-1)
        for i,c in enumerate(cs): cr.elements[i].color=(*srgb(c),1)
        t.links.new(s.outputs[0],n.inputs[0])
        t.links.new(n.outputs[0],b.inputs['Base Color']); t.links.new(n.outputs[0],b.inputs['Emission Color'])
    return m
def slab(w,h,z0,z1,r,bev,m,y=0,rt=None):
    rt=r if rt is None else rt; bm=bmesh.new(); vs=[]
    for cx,cy,a0,q in((1,1,0,rt),(-1,1,90,rt),(-1,-1,180,r),(1,-1,270,r)):
        for i in range(25):
            a=math.radians(a0+90*i/24); vs.append(bm.verts.new((cx*(w/2-q)+q*math.cos(a),cy*(h/2-q)+q*math.sin(a),z0)))
    f=bm.faces.new(vs); e=bmesh.ops.extrude_face_region(bm,geom=[f]); bmesh.ops.translate(bm,verts=[v for v in e['geom'] if isinstance(v,bmesh.types.BMVert)],vec=(0,0,z1-z0)); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-5); bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    me=bpy.data.meshes.new('s'); bm.to_mesh(me); bm.free(); o=bpy.data.objects.new('s',me); bpy.context.scene.collection.objects.link(o); me.materials.append(m); o.location.y=y
    for p in me.polygons: p.use_smooth=True
    b=o.modifiers.new('b','BEVEL'); b.width=bev; b.segments=6; b.limit_method='ANGLE'; b.angle_limit=math.radians(50); b.harden_normals=True
    return o
def tube(pts,rad,m,z):
    cu=bpy.data.curves.new('c','CURVE'); cu.dimensions='3D'; cu.bevel_depth=rad; cu.bevel_resolution=12; cu.use_fill_caps=True; s=cu.splines.new('POLY'); s.points.add(len(pts)-1)
    for p,(x,y) in zip(s.points,pts): p.co=(x,y,z,1)
    cu.materials.append(m); o=bpy.data.objects.new('t',cu); bpy.context.scene.collection.objects.link(o)
    for x,y in(pts[0],pts[-1]):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=rad,location=(x,y,z),segments=48,ring_count=24); q=bpy.context.object; q.data.materials.append(m); bpy.ops.object.shade_smooth(); q.data.transform(__import__('mathutils').Matrix.Translation((x,y,z))); q.location=(0,0,0)
def shot(n): bpy.context.scene.render.filepath=os.path.join(D,n+'.png'); bpy.ops.render.render(write_still=True)
which=sys.argv[-1]
def notch(k,r):
    """The notch outline, scaled by k, with a line of radius r."""
    a=.85; x=1.6; t=1.25; b=-1.15; w=2.75
    arc=lambda cx,cy,q,s,e:[(cx+q*math.cos(math.radians(s+(e-s)*i/24)),cy+q*math.sin(math.radians(s+(e-s)*i/24))) for i in range(25)]
    p=[(-w,t)]+arc(-x-.45,t-.45,.45,90,0)+arc(-x+a,b+a,a,180,270)+arc(x-a,b+a,a,270,360)+arc(x+.45,t-.45,.45,180,90)+[(w,t)]
    tube([(X*k,Y*k) for X,Y in p],r,mat('FFFFFF',.25,em=.85,coat=.6,grad=(6.2*k,['FF8A3D','FF4F7B','A25BFF','4C8DFF'],0)),.5)
for name,k,r in(('icon',1,.36),('icon-small',1.08,.56)):
    reset(); notch(k,r); slab(8.24,8.24,-1,0,1.86,.16,mat('121318',.38,coat=.4)); shot(name)
