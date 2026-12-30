"""Save an editable, texture-packed Blender file or render checks from the exported GLB."""
import bpy
import sys
from pathlib import Path
from mathutils import Vector
from math import atan2, sin, cos, radians
args = sys.argv[sys.argv.index("--")+1:]
out = Path(args[0]).resolve()
(out/'studio').mkdir(exist_ok=True, parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
# Import at the intended rate so every action and corrective shape shares
# the same time base. Keep the ordinary stills and reel at their original fps.
run_loop = args[1:] == ['--run-loop']
scene.render.fps = 60 if run_loop else 24
bpy.ops.import_scene.gltf(filepath=str(out/"graduate.glb"),guess_original_bind_pose=False,bone_heuristic='BLENDER',import_pack_images=True)
rig = next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')

cast = bpy.data.collections.new("Graduate | character")
scene.collection.children.link(cast)
for obj in [rig,*rig.children_recursive]:
    cast.objects.link(obj)
    for parent in list(obj.users_collection):
        if parent != cast:
            parent.objects.unlink(obj)


def point(obj, at):
    obj.rotation_euler = (Vector(at)-obj.location).to_track_quat('-Z','Y').to_euler()

studio = bpy.data.collections.new("Studio | lighting and background")
scene.collection.children.link(studio)
def node(data, position):
    obj = bpy.data.objects.new(data.name, data)
    studio.objects.link(obj)
    obj.location = position
    return obj

def lamp(name, position, power, size, tint, look):
    obj = studio.objects.get(name)
    if obj is None:
        obj = node(bpy.data.lights.new(name,'AREA'),position)
    obj.location = position
    lamp = obj.data
    lamp.energy = power
    lamp.color = tint
    lamp.shape = 'DISK'
    lamp.size = size
    point(obj,look)


def portrait_lighting(reference):
    # Match the right-hand key on the concept portrait. All other shots
    # keep the first study's lights for a consistent comparison.
    at = (0,0,1.51 if reference else 1.18)
    scene.world.node_tree.nodes['Background'].inputs[1].default_value = .342 if reference else .41
    window = (3.04,-2.78,3.24) if reference else (-2.4,-3.2,3.8)
    lamp("Window",window,286. if reference else 336.,2.02 if reference else 2.33,(1.,.932,.86),at)
    lamp("Fill",(-2.65 if reference else 2.65,-2.15,2.13),104. if reference else 129.,2.55,(.799,.895,1.),at)
    lamp("Top light",(-.84 if reference else .84,1.1,3.9),173. if reference else 254.,1.78,(1.,.963,.907),at)
    lamp("Backdrop",(-1,1.,2.3),33. if reference else 69.,2.6,(.84,.93,1.),(0,2.6,1.18))

def camera(name, at, angle, distance, elevation, focal):
    a = radians(angle)
    data = bpy.data.cameras.new(name)
    data.lens = focal
    data.sensor_fit = 'VERTICAL'
    data.sensor_height = 36
    eye = Vector(at)+Vector((sin(a)*distance,-cos(a)*distance,elevation))
    cam = node(data,eye)
    point(cam,at)
    return cam

def backdrop():
    # Real seamless sweep for a contact shadow at the floor and a soft horizon.
    curve = [(-12,0),(1.2,0)]
    for i in range(1,15):
        a = radians(i*90/14)
        curve.append((1.2+1.4*sin(a),1.4*(1-cos(a))))
    curve.append((2.6,8))
    vertices = [(x,y,-.001+z) for y,z in curve for x in (-11.,11.)]
    mesh = bpy.data.meshes.new("Sweep")
    mesh.from_pydata(vertices,[],[(i,i+1,i+3,i+2) for i in range(0,len(vertices)-2,2)])
    node(mesh,(0,0,0))
    for p in mesh.polygons:
        p.use_smooth = True
    mat = bpy.data.materials.new("Studio | neutral stone")
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (.306,.319,.337,1.)
    shader.inputs["Roughness"].default_value = .94
    mesh.materials.append(mat)

def setup():
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 32
    scene.cycles.max_bounces = 5
    scene.cycles.transparent_max_bounces = 22
    scene.cycles.use_denoising = True
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = .045
    scene.cycles.use_animated_seed = False
    scene.render.image_settings.file_format='PNG'
    scene.render.image_settings.color_mode='RGB'
    scene.render.resolution_percentage=148
    scene.view_settings.view_transform='AgX'
    scene.view_settings.look='AgX - Medium High Contrast'
    scene.world = bpy.data.worlds.new("Bounce")
    scene.world.use_nodes=True
    scene.world.node_tree.nodes['Background'].inputs[0].default_value = (.52,.57,.63,1.)
    portrait_lighting(False)
    backdrop()
    scene.frame_start=0
    scene.frame_end=95
    scene.frame_set(0)
    # Use the original bone and action names so artists can switch to a game take.
    rig.show_in_front=False
    rig.data.display_type='STICK'
    for mat in bpy.data.materials:
        if not mat.use_nodes: continue
        for n in mat.node_tree.nodes:
            if n.type!='BSDF_PRINCIPLED':
                continue
            if mat.name.startswith('Hair'):
                n.inputs['Specular IOR Level'].default_value=.19
            if mat.name.startswith('Iris'):
                # The small catchlight in the iris travels with the eyes.
                # Keep a second softbox from bleaching out the pupil.
                n.inputs['Specular IOR Level'].default_value=.091
    for obj in scene.objects:
        obj.select_set(False)
    rig.hide_set(True)
    scene.render.use_persistent_data = True
    assert len(rig.data.bones) == 163
    assert rig.animation_data.action.name == "Portrait"
    assert all(image.packed_file for image in bpy.data.images if image.type == 'IMAGE')

setup()
views = {
    "front":(camera("01 Full length",(0,-.04,.9),0,5.65,.21,102),655,1180),
    "three":(camera("02 Three quarter",(0,-.035,.904),32,5.55,.28,101),705,1180),
    "profile":(camera("03 Profile",(0,-.02,.91),88,5.58,.17,101),693,1180),
    "back":(camera("04 Back",(0,-.015,.91),177,5.7,.19,103),710,1180),
    "bust":(camera("05 Portrait",(0,-.066,1.497),-17,1.90,.062,112),836,956),
    "neck":(camera("08 Collar",(0,-.032,1.435),-34,1.29,.55,116),742,655),
    "head":(camera("06 Head study",(0,-.066,1.612),23,1.26,.024,124),830,900),
    "shoes":(camera("07 Shoes",(0,-.063,.143),-28,1.375,.36,104),1060,680),
    "face":(camera("09 Straight face",(0,-.091,1.60),0,1.57,.015,137),750,840),
    "hand":(camera("10 Hand",(.254,-.059,.791),38,1.06,.102,101),666,844),
    "side":(camera("12 Side detail",(0,-.037,1.596),87,1.49,.052,127),854,900),
    "nape":(camera("13 Back detail",(0,-.014,1.575),151,1.49,.05,122),812,900),
    "study":(camera("14 Close portrait",(.007,-.071,1.518),14.5,1.756,-.043,120),606,1030),
    "match":(camera("11 Reference angle",(-.005,-.071,1.504),14.5,1.863,-.038,120),606,1030),
}

def set_view(key):
    cam,w,h = views[key]
    posed = key in ("match","study")
    scene.frame_set(48 if posed else 0)
    portrait_lighting(posed)
    scene.camera = cam
    scene.render.resolution_x = w
    scene.render.resolution_y = h
    forward = cam.rotation_euler.to_matrix() @ Vector((0,0,-1))
    studio.objects["Sweep"].rotation_euler.z = atan2(-forward.x,forward.y)
    scene.render.filepath = str(out / "studio" / (key+".png"))


def camera_workspace():
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type != 'VIEW_3D':
                continue
            view = area.spaces.active
            view.overlay.show_overlays = False
            view.shading.type = 'MATERIAL'
            view.region_3d.view_perspective = 'CAMERA'
            view.region_3d.view_camera_zoom = 7
            view.region_3d.view_location = (0.,0.,.90)
            view.region_3d.view_distance = 3.2


def save_scene():
    set_view("three")
    scene.render.filepath = "//studio/"
    camera_workspace()
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'graduate.blend'),compress=True)


def lineup():
    # All three people here are instances of this same rig at frame zero.
    extra = []
    for x,angle in [(.775,-83),(1.57,180)]:
        obj = bpy.data.objects.new("Reference view",None)
        studio.objects.link(obj)
        obj.instance_type = 'COLLECTION'
        obj.instance_collection = cast
        obj.location.x = x
        obj.rotation_euler.z = radians(angle)
        extra.append(obj)
    cam = camera("Turnaround",(.765,-.03,.895),0,6.1,.145,112)
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = 1.997
    views["sheet"] = cam,1520,1190
    set_view("sheet")
    for obj in studio.objects:
        if obj.type=='LIGHT':
            obj.location.x += .75
    bpy.ops.render.render(write_still=True)
    for obj in studio.objects:
        if obj.type=='LIGHT':
            obj.location.x -= .75
    for obj in extra:
        bpy.data.objects.remove(obj,do_unlink=True)


def turntable():
    # Raster fallback for browsers without WebGL. Each view is a fresh
    # projection of the skinned, lit model, including the back of the hair.
    set_view("front")
    dst = out/"studio"/"turn"
    dst.mkdir(exist_ok=True)
    scene.render.resolution_x = 504
    scene.render.resolution_y = 865
    scene.render.resolution_percentage = 100
    scene.cycles.samples = 10
    scene.render.image_settings.file_format = 'JPEG'
    scene.render.image_settings.quality = 92
    turn = bpy.data.objects.new("Turntable",None)
    studio.objects.link(turn)
    rig.parent = turn
    for i in range(36):
        turn.rotation_euler.z = radians(-10*i)
        scene.render.filepath = str(dst/f"{i:02d}.jpg")
        bpy.ops.render.render(write_still=True)


if run_loop:
    sys.path.insert(0,str(Path(__file__).resolve().parent))
    from audit import choose_take
    duration = choose_take(rig,'run')
    # The last key is the same pose as frame zero. Play it only once.
    assert abs(duration-42)<.001
    scene.frame_end = round(duration)-1
    scene.frame_set(0)
    scene.sync_mode = 'FRAME_DROP'
    scene.camera = camera("15 Running",(0,-.025,.87),60,5.55,.15,98)
    studio.objects['Sweep'].rotation_euler.z = radians(60)
    scene.render.resolution_x,scene.render.resolution_y = 672,896
    scene.render.resolution_percentage = 100
    scene.render.filepath = "//run/"
    camera_workspace()
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'graduate-run.blend'),compress=True)
elif "save" in args:
    save_scene()
if "--metal" in args:
    # Select the render device only for this run. The editable scene above
    # and the user's Blender preferences remain portable.
    prefs = bpy.context.preferences.addons['cycles'].preferences
    prefs.compute_device_type = 'METAL'
    prefs.refresh_devices()
    if not any(d.type=='METAL' for d in prefs.devices):
        raise RuntimeError("No Metal render device")
    for device in prefs.devices:
        device.use = device.type=='METAL'
    scene.cycles.device = 'GPU'
if "quick" in args:
    scene.render.resolution_percentage = 79
    scene.cycles.samples = 7
for key in views:
    if key in args:
        set_view(key)
        bpy.ops.render.render(write_still=True)
if "sheet" in args:
    lineup()
if "turn" in args:
    turntable()
