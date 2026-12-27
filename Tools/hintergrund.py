# Hintergruende fuer die tact-Aufnahmen: eine durchgehende, weich gefaltete Flaeche im Studiolicht.
#   blender -b -P Tools/hintergrund.py -- <pearl|night|ember|tide> <breite> <samples> <ziel.png>
import bpy, sys, math
import numpy as np
A=sys.argv[sys.argv.index("--")+1:]; var, W, SPP, OUT = A[:4]
SEED=int(A[4]) if len(A)>4 else None  # mit Startwert: quadratisches Cover
W=int(W); SPP=int(SPP)
V={
 "pearl": dict(ramp=[(0,(.96,.80,.72)),(.35,(.95,.92,.93)),(.7,(.74,.80,.96)),(1,(.86,.76,.95))],rough=.36,metal=0,coat=.35,film=430,key=(1,.96,.92),rim=(.82,.88,1),k=2.3,bg=.42,exp=.30,seed=5,rot=22,view="Filmic"),
 "night": dict(ramp=[(0,(.02,.03,.12)),(.4,(.04,.03,.20)),(.75,(.10,.03,.24)),(1,(.02,.07,.20))],rough=.30,metal=.6,coat=.6,film=0,key=(.55,.62,1),rim=(.85,.45,1),k=1.5,bg=.05,exp=.0,seed=12,rot=-20,view="Filmic"),
 "ember": dict(ramp=[(0,(.98,.42,.08)),(.4,(.95,.16,.06)),(.75,(.78,.05,.16)),(1,(.45,.02,.20))],rough=.40,metal=.1,coat=.3,film=0,key=(1,.85,.68),rim=(1,.5,.45),k=1.25,bg=.25,exp=.05,seed=5,rot=18,view="Filmic"),
 "tide":  dict(ramp=[(0,(.10,.72,.70)),(.4,(.03,.42,.68)),(.75,(.03,.18,.62)),(1,(.10,.08,.42))],rough=.36,metal=.2,coat=.4,film=0,key=(.9,1,1),rim=(.5,.7,1),k=1.3,bg=.25,exp=.05,seed=21,rot=-26,view="Filmic"),
}[var]
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene; sc.render.engine="CYCLES"
p=bpy.context.preferences.addons["cycles"].preferences
p.compute_device_type="METAL"; p.get_devices()
for d in p.devices: d.use=True
sc.cycles.device="GPU"; sc.cycles.samples=SPP; sc.cycles.use_denoising=True; sc.cycles.max_bounces=5
sc.render.resolution_x=W; sc.render.resolution_y=W*9//16; sc.render.resolution_percentage=100
sc.view_settings.view_transform=V["view"]; sc.view_settings.exposure=V["exp"]
try: sc.view_settings.look="Medium High Contrast"
except Exception: pass
sc.render.image_settings.file_format="PNG"; sc.render.image_settings.color_depth="16"; sc.render.filepath=OUT
w=bpy.data.worlds.new("w"); sc.world=w; w.use_nodes=True
b=w.node_tree.nodes["Background"]; b.inputs[0].default_value=(.92,.93,1,1); b.inputs[1].default_value=V["bg"]
rng=np.random.default_rng(V["seed"] if SEED is None else SEED)
if SEED is not None: sc.render.resolution_y=W
nx,ny=(2200,1300) if W>2000 else (1100,650)
x=np.linspace(-15,15,nx); y=np.linspace(-9.5,9.5,ny); X,Y=np.meshgrid(x,y,indexing="ij")
r=math.radians(V["rot"]); U=X*math.cos(r)+Y*math.sin(r); S_=-X*math.sin(r)+Y*math.cos(r)
q=rng.uniform(0,6.28,8)
# Verzerrte Koordinate: die Falten laufen, kommen sich nahe und gehen wieder auseinander
warp=S_+1.25*np.sin(U*.30+q[0])+.55*np.sin(U*.62+S_*.25+q[1])+.22*np.sin(U*1.15-S_*.35+q[2])
ph=warp*1.02+.55*np.sin(warp*.43+q[3])
fold=(.5+.5*np.sin(ph))**1.55
amp=1.15+.55*np.sin(U*.24+S_*.18+q[4])
H=fold*amp*1.55+.55*np.sin(U*.17+q[5])+.35*np.sin(S_*.31+U*.12+q[6])
# scharfe Seite, weiche Seite: die Falte kippt
S2=S_-.62*fold*amp
X2=U*math.cos(-r)+S2*math.sin(-r); Y2=-U*math.sin(-r)+S2*math.cos(-r)
co=np.stack([X2,Y2,H],-1).reshape(-1,3).astype(np.float32)
i=np.arange(nx*ny).reshape(nx,ny); f=np.stack([i[:-1,:-1],i[1:,:-1],i[1:,1:],i[:-1,1:]],-1).reshape(-1,4)
me=bpy.data.meshes.new("m"); me.vertices.add(len(co)); me.vertices.foreach_set("co",co.ravel())
me.loops.add(f.size); me.loops.foreach_set("vertex_index",f.ravel().astype(np.int32))
me.polygons.add(len(f)); me.polygons.foreach_set("loop_start",np.arange(0,f.size,4,dtype=np.int32)); me.polygons.foreach_set("use_smooth",np.ones(len(f),bool))
c=me.attributes.new("t","FLOAT","POINT"); t=np.clip(.5+X/26+Y/22*.7+.10*np.sin(warp*.5),0,1); c.data.foreach_set("value",t.ravel().astype(np.float32))
me.update(); me.validate()
o=bpy.data.objects.new("m",me); sc.collection.objects.link(o)
m=bpy.data.materials.new("m"); m.use_nodes=True; nt=m.node_tree; bs=nt.nodes["Principled BSDF"]
at=nt.nodes.new("ShaderNodeAttribute"); at.attribute_name="t"; rp=nt.nodes.new("ShaderNodeValToRGB"); rp.color_ramp.interpolation="EASE"
el=rp.color_ramp.elements
while len(el)<len(V["ramp"]): el.new(.5)
for e,(pos,col) in zip(el,V["ramp"]): e.position=pos; e.color=(*col,1)
nt.links.new(at.outputs["Fac"],rp.inputs[0]); nt.links.new(rp.outputs[0],bs.inputs["Base Color"])
bs.inputs["Roughness"].default_value=V["rough"]; bs.inputs["Metallic"].default_value=V["metal"]
bs.inputs["Coat Weight"].default_value=V["coat"]; bs.inputs["Coat Roughness"].default_value=.28
bs.inputs["Sheen Weight"].default_value=.35; bs.inputs["Sheen Roughness"].default_value=.4
if V["film"]: bs.inputs["Thin Film Thickness"].default_value=V["film"]; bs.inputs["Thin Film IOR"].default_value=1.4
me.materials.append(m)
def area(loc,size,en,col):
    l=bpy.data.lights.new("l","AREA"); l.shape="RECTANGLE"; l.size,l.size_y=size; l.energy=en; l.color=col
    ob=bpy.data.objects.new("l",l); ob.location=loc
    from mathutils import Vector
    ob.rotation_euler=(-Vector(loc)).to_track_quat("-Z","Y").to_euler(); sc.collection.objects.link(ob)
k=V["k"]
area((-13,10,6.5),(12,6),2300*k,V["key"]); area((14,7,7),(5,14),900*k,V["rim"]); area((2,-15,9),(18,5),420*k,V["rim"])
cam=bpy.data.cameras.new("c"); cam.lens=58 if SEED is None else 60; ob=bpy.data.objects.new("c",cam); sc.collection.objects.link(ob); sc.camera=ob
ob.location=(0,-9.5,25) if SEED is None else (0,-7,16); ob.rotation_euler=(math.radians(20),0,0)
bpy.ops.render.render(write_still=True)
