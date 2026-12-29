"""Build a second, editable .blend with the camera, rig and clothing on one timeline.

The six original GLB actions remain unchanged. There are no playback scripts,
file links, callbacks or dependencies outside the packed Blender scene.
"""
from math import cos, pi, radians, sin
from pathlib import Path
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from studio import camera, camera_workspace, out, point, rig, scene, studio


props = bpy.data.collections.new("Reel | temporary furniture")
scene.collection.children.link(props)
seat, table = [], []


def box(group,x,y,z,w,d,h,radius,color):
    mat=bpy.data.materials.get(color)
    if not mat:
        mat=bpy.data.materials.new(color)
        mat.use_nodes=True
        shader=mat.node_tree.nodes.get("Principled BSDF")
        shader.inputs['Base Color'].default_value=tuple((int(color[i:i+2],16)/255.)**2.2 for i in (0,2,4))+(1.,)
        shader.inputs['Roughness'].default_value=.8
    bpy.ops.mesh.primitive_cube_add(size=1,location=(x,-z,y))
    obj=bpy.context.object
    obj.scale=(w,d,h)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(mat)
    bevel=obj.modifiers.new("Rounded edges","BEVEL")
    bevel.width=radius
    bevel.segments=4
    obj.modifiers.new("Surface normals","WEIGHTED_NORMAL")
    props.objects.link(obj)
    for parent in list(obj.users_collection):
        if parent != props:
            parent.objects.unlink(obj)
    obj.name = "Seat" if group is seat else "Keyboard and table"
    group.append(obj)


box(seat,0,.414,.195,.544,.426,.092,.035,'7a918d')
box(seat,0,.36,.194,.495,.386,.037,.015,'495a58')
for s in [-1,1]:
    for k in [-1,1]:
        box(seat,s*.203,.18,.193+k*.157,.039,.039,.36,.008,'485554')
    box(table,s*.378,.359,.684,.04,.04,.718,.007,'738882')
    box(table,s*.378,.015,.689,.05,.35,.03,.012,'738882')
box(table,0,.7268,.678,.866,.4,.032,.012,'c5c7c0')
box(table,0,.7603,.6819,.52,.19,.035,.007,'425360')
for i in range(48):
    box(table,.23-(i%12)*.042,.7828,.6819+.066-i//12*.044,.034,.034,.010,.002,'96a3a8')

sweep=studio.objects['Sweep']
studio.objects['Backdrop'].hide_render=True
# Preserve contact shadows while gently blending out the sweep above the feet.
mat=sweep.data.materials[0]
nodes=mat.node_tree.nodes
links=mat.node_tree.links
out_node=nodes.get("Material Output")
shader=nodes.get('Principled BSDF')
mix=nodes.new("ShaderNodeMixShader")
pos=nodes.new("ShaderNodeNewGeometry")
height=nodes.new("ShaderNodeSeparateXYZ")
curve=nodes.new("ShaderNodeMapRange")
curve.inputs[1].default_value=.08
curve.inputs[2].default_value=.88
curve.clamp=True
curve.interpolation_type='SMOOTHSTEP'
emit=nodes.new("ShaderNodeEmission")
emit.inputs[0].default_value=(.60,.636,.66,1.)
links.new(pos.outputs['Position'],height.inputs[0])
links.new(height.outputs['Z'],curve.inputs[0])
factor=nodes.new('ShaderNodeMath')
factor.operation='MULTIPLY'
links.new(curve.outputs[0],factor.inputs[0])
links.new(nodes.new('ShaderNodeLightPath').outputs['Is Camera Ray'],factor.inputs[1])
links.new(factor.outputs[0],mix.inputs[0])
links.new(shader.outputs[0],mix.inputs[1])
links.new(emit.outputs[0],mix.inputs[2])
links.new(mix.outputs[0],out_node.inputs[0])

# Takes retain their glTF timing. The virtual props are visual aids only.
SHOTS = [
    ('portrait','Portrait',48,(0,-.065,1.528),-12,14.5,1.86,-.014,117),
    ('walk','walk',48,(0,-.014,.88),-24,-57,5.30,.218,92),
    ('run','run',48,(0,-.05,.854),66,42,5.4,.19,90),
    ('seated','sit',36,(0,-.275,.694),29,47,4.58,.39,89),
    ('desk','work',36,(0,-.315,.705),-64,-36,4.71,.33,85),
    ('typing','work',36,(0,-.655,.832),-42,-64,1.338,.451,103),
]


def assemble(owner):
    # Each corrective panel has its own slot in the SAME glTF action. Assigning
    # the first slot to all of them would play the body without its clothing.
    data = owner.animation_data
    if not data:
        return
    data.action = None
    track = data.nla_tracks.new()
    track.name = "Graduate | sequence"
    offset = 0
    for name, take, count, *_ in SHOTS:
        source = data.nla_tracks[take].strips[0]
        strip = track.strips.new(name, offset, source.action)
        strip.action_slot = source.action_slot
        strip.extrapolation = 'NOTHING'
        strip.blend_type = 'REPLACE'
        duration = source.action_frame_end - source.action_frame_start
        # NLA evaluates the strip's last frame as well. An end at offset+count
        # leaves the previous pose on the very first frame of the next shot.
        span = count-1
        strip.action_frame_end = min(duration, span)
        strip.repeat = max(1., span / duration)
        assert abs(strip.frame_start-offset) < .001 and abs(strip.frame_end-offset-span) < .001
        offset += count


def show_from(group, frame):
    # Share one switch per piece of furniture, including all of the keycaps.
    first = group[0]
    for at, hidden in ((0, True), (frame, False)):
        first.hide_render = first.hide_viewport = hidden
        first.keyframe_insert('hide_viewport', frame=at)
        first.keyframe_insert('hide_render', frame=at)
    for obj in group[1:]:
        data = obj.animation_data_create()
        data.action = first.animation_data.action
        data.action_slot = first.animation_data.action_slot


def direct():
    cam = camera("12 Motion", (0,0,1), 0, 2, 0, 100)
    scene.camera = cam
    offset = 0
    lids = [shape.key_blocks["blink"] for shape in bpy.data.shape_keys if "blink" in shape.key_blocks]
    assert len(lids) == 4
    for name, take, count, look, start, end, distance, height, focal in SHOTS:
        scene.timeline_markers.new(name,frame=offset)
        if name == 'seated':
            show_from(seat,offset)
        if name == 'desk':
            show_from(table,offset)
        for i in range(count):
            t = i/(count-1)
            frame = offset+i
            blink = 0.
            if name in ('portrait','seated','desk'):
                blink = max(0., 1-abs(i-(28 if take=='Portrait' else 17))/2.9)
            for lid in lids:
                lid.value = blink
                lid.keyframe_insert('value',frame=frame)
            angle = radians(start+(end-start)*(.31*t+.69*(1-cos(pi*t))/2))
            cam.location = Vector(look)+Vector((distance*sin(angle),-distance*cos(angle),height))
            point(cam,look)
            cam.data.lens = focal
            sweep.rotation_euler.z = angle
            cam.keyframe_insert('location',frame=frame)
            cam.keyframe_insert('rotation_euler',frame=frame)
            cam.data.keyframe_insert('lens',frame=frame)
            sweep.keyframe_insert('rotation_euler',index=2,frame=frame)
        offset += count
    scene.frame_end = offset-1


for owner in [rig,*bpy.data.shape_keys]:
    assemble(owner)
direct()
scene.frame_set(0)
scene.render.resolution_percentage = 100
scene.render.resolution_x = 672
scene.render.resolution_y = 896
scene.render.filepath = "//reel/"
scene.cycles.samples = 16
scene.cycles.max_bounces = 3
scene.cycles.adaptive_threshold = .069
scene.cycles.transparent_max_bounces = 12
scene.sync_mode = 'FRAME_DROP'
for obj in scene.objects:
    obj.select_set(False)
camera_workspace()
bpy.ops.wm.save_as_mainfile(filepath=str(out/'graduate-motion.blend'),compress=True)
