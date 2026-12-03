"""Build an editable graduate costume study from Blender's CC0 male base.

Blender 4.5: --background --disable-autoexec --python-exit-code 1 --python
this_file -- --source BUNDLE.blend --output-dir DIR --evidence-dir DIR.
This is an unrigged modeling study, never an automatic runtime replacement.
"""
import argparse
import json
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
from review_character_source import sha, write_json, studio, render, bounds

ROOT = Path(__file__).resolve().parents[1]


def material(name, color, roughness=.65, skin=False, weave=False):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    bsdf = tree.nodes.get('Principled BSDF')
    bsdf.inputs['Base Color'].default_value = (*color, 1)
    bsdf.inputs['Roughness'].default_value = roughness
    bsdf.inputs['Specular IOR Level'].default_value = .28
    if skin:
        bsdf.inputs['Subsurface Weight'].default_value = .08
        bsdf.inputs['Subsurface Scale'].default_value = .008
    if skin or weave:
        noise = tree.nodes.new('ShaderNodeTexNoise')
        noise.inputs['Scale'].default_value = 600 if skin else 350
        bump = tree.nodes.new('ShaderNodeBump')
        bump.inputs['Strength'].default_value = .13
        bump.inputs['Distance'].default_value = .00008 if skin else .0002
        tree.links.new(noise.outputs['Fac'], bump.inputs['Height'])
        tree.links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    return mat


def mesh_object(name, verts, faces, mat, subdiv=1, thickness=None):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    mesh.materials.append(mat)
    for face in mesh.polygons:
        face.use_smooth = True
    if subdiv:
        mod = obj.modifiers.new('editable_surface', 'SUBSURF')
        mod.levels = mod.render_levels = subdiv
    if thickness:
        mod = obj.modifiers.new('cloth_thickness', 'SOLIDIFY')
        mod.thickness = thickness
        mod.offset = 0
    obj['graduate_part'] = True
    return obj


def loft(name, rings, mat, segments=40, opening=0, thickness=.002):
    # Each row is z, center-x, center-y, half-width, half-depth.
    verts, faces = [], []
    count = segments + 1 if opening else segments
    for row, (z, cx, cy, rx, ry) in enumerate(rings):
        for i in range(count):
            angle = opening + (math.tau - opening * 2) * i / segments
            wave = .002 * math.sin(i * .8 + row * 1.4) * (0 if row in (0, len(rings)-1) else 1)
            verts.append((cx + (rx + wave) * math.sin(angle), cy - ry * math.cos(angle), z))
    for row in range(len(rings) - 1):
        for i in range(segments):
            a = row * count + i
            b = row * count + (i + 1) % count
            faces.append((a, b, b + count, a + count))
    return mesh_object(name, verts, faces, mat, 2, thickness)


def curve_object(name, paths, mat, radius=.0007):
    curve = bpy.data.curves.new(name, 'CURVE')
    curve.dimensions = '3D'
    curve.resolution_u = 5
    curve.bevel_depth = radius
    curve.bevel_resolution = 2
    for points in paths:
        spline = curve.splines.new('BEZIER')
        spline.bezier_points.add(len(points)-1)
        for point, co in zip(spline.bezier_points, points):
            point.co = co
            point.handle_left_type = point.handle_right_type = 'AUTO'
    obj = bpy.data.objects.new(name, curve)
    bpy.context.scene.collection.objects.link(obj)
    curve.materials.append(mat)
    obj['graduate_part'] = True
    return obj


def eye_material():
    mat = material('eye_provisional_brown_iris', (.72, .69, .62), .23)
    tree = mat.node_tree
    coord = tree.nodes.new('ShaderNodeTexCoord')
    split = tree.nodes.new('ShaderNodeSeparateXYZ')
    tree.links.new(coord.outputs['Generated'], split.inputs[0])
    squared = []
    for axis in ['X', 'Y']:
        offset = tree.nodes.new('ShaderNodeMath'); offset.operation = 'SUBTRACT'; offset.inputs[1].default_value = .5
        tree.links.new(split.outputs[axis], offset.inputs[0])
        square = tree.nodes.new('ShaderNodeMath'); square.operation = 'MULTIPLY'
        tree.links.new(offset.outputs[0], square.inputs[0]); tree.links.new(offset.outputs[0], square.inputs[1]); squared.append(square)
    total = tree.nodes.new('ShaderNodeMath'); total.operation = 'ADD'
    for i, square in enumerate(squared): tree.links.new(square.outputs[0], total.inputs[i])
    iris = tree.nodes.new('ShaderNodeMath'); iris.operation = 'LESS_THAN'; iris.inputs[1].default_value = .045
    pupil = tree.nodes.new('ShaderNodeMath'); pupil.operation = 'LESS_THAN'; pupil.inputs[1].default_value = .009
    tree.links.new(total.outputs[0], iris.inputs[0]); tree.links.new(total.outputs[0], pupil.inputs[0])
    mix = tree.nodes.new('ShaderNodeMixRGB'); mix.inputs[1].default_value = (.7, .67, .61, 1); mix.inputs[2].default_value = (.042, .021, .010, 1)
    tree.links.new(iris.outputs[0], mix.inputs[0])
    black = tree.nodes.new('ShaderNodeMixRGB'); black.inputs[2].default_value = (.002, .001, .001, 1)
    tree.links.new(mix.outputs[0], black.inputs[1]); tree.links.new(pupil.outputs[0], black.inputs[0])
    tree.links.new(black.outputs[0], tree.nodes['Principled BSDF'].inputs['Base Color'])
    return mat


def body_shell(body, name, predicate, mat, offset, smooth=5, outside_fit=True):
    selected=[f for f in body.data.polygons if all(predicate(body.data.vertices[i].co) for i in f.vertices)]
    ids=sorted({i for f in selected for i in f.vertices});remap={old:i for i,old in enumerate(ids)}
    vertices=[body.matrix_world @ (body.data.vertices[i].co+body.data.vertices[i].normal*offset) for i in ids]
    obj=mesh_object(name,vertices,[[remap[i] for i in f.vertices] for f in selected],mat,0)
    mod=obj.modifiers.new('cloth_relax','SMOOTH');mod.factor=.7;mod.iterations=smooth
    mod=obj.modifiers.new('cloth_surface','SUBSURF');mod.levels=mod.render_levels=2
    if outside_fit:
        mod=obj.modifiers.new('outside_body','SHRINKWRAP');mod.target=body;mod.wrap_mode='OUTSIDE';mod.offset=.006
    mod=obj.modifiers.new('cloth_thickness','SOLIDIFY');mod.thickness=.002;mod.offset=0
    obj['construction']='Separate duplicate region with normal allowance, relaxed surface and outside-only fit; not final cloth simulation.'
    return obj


def costume(body, scale):
    shirt = material('shirt_blue_gray', (.29, .40, .49), weave=True)
    tee = material('tee_off_white', (.67, .65, .59), weave=True)
    pants = material('pants_charcoal', (.070, .086, .102), .83, weave=True)
    shoe = material('sneaker_off_white', (.65, .66, .62), .72)
    sole = material('sneaker_sole', (.37, .38, .36), .9)
    detail = material('stitch_and_buttons', (.43, .49, .53), .75)
    def rows(raw): return [tuple(v * scale for v in row) for row in raw]
    loft('tee', rows([(.905,0,-.028,.172,.142),(.91,0,-.028,.172,.142),(1.03,0,-.028,.176,.154),
         (1.17,0,-.028,.190,.165),(1.29,0,-.025,.195,.153),(1.355,0,-.01,.143,.134),
         (1.383,0,0,.082,.08),(1.39,0,0,.082,.08)]),tee)
    body_rows=[(.88,0,-.028,.187,.155),(.885,0,-.028,.187,.155),(1.02,0,-.028,.193,.170),
               (1.14,0,-.028,.205,.181),(1.27,0,-.025,.214,.170),(1.35,0,-.01,.238,.153),
               (1.39,0,0,.080,.092),(1.395,0,0,.080,.092)]
    # Open front grows at the neck; panel edges remain distinct from the tee.
    obj=loft('shirt_open_panels', rows(body_rows),shirt,opening=.32)
    for v in obj.data.vertices:
        if v.co.z > 1.22*scale:
            i=v.index % 41
            if i in (0,40):
                side=1 if i==0 else -1
                t=(v.co.z/scale-1.22)/.175
                v.co.x += side*.035*math.sin(min(t,1)*math.pi/2)*scale
    for sign,label in [(1,'L'),(-1,'R')]:
        # Sleeves follow the source A-pose arm, with a short rolled cuff.
        centers=[(.17,0,1.33,.082),(.185,0,1.33,.082),(.225,0,1.25,.071),
                 (.277,0,1.16,.065),(.318,-.004,1.085,.059),(.326,-.004,1.067,.059)]
        verts=[];faces=[];segments=32
        tangent=Vector((sign*.43,0,-.9)).normalized();u=Vector((0,1,0));v=tangent.cross(u).normalized()
        for x,y,z,r in centers:
            for i in range(segments):
                angle=math.tau*i/segments
                point=Vector((sign*x,y,z))+(u*math.cos(angle)+v*math.sin(angle))*r
                verts.append(tuple(point*scale))
        for j in range(len(centers)-1):
            for i in range(segments):
                a=j*segments+i; b=j*segments+(i+1)%segments
                faces.append((a,b,b+segments,a+segments))
        mesh_object('shirt_sleeve_'+label,verts,faces,shirt,2,.002*scale)
        cuff_center=Vector((sign*.322,-.004,1.073))*scale
        bpy.ops.mesh.primitive_torus_add(major_segments=48,minor_segments=8,location=cuff_center,
             major_radius=.059*scale,minor_radius=.004*scale)
        cuff=bpy.context.object;cuff.name='rolled_cuff_'+label
        cuff.rotation_euler=tangent.to_track_quat('Z','Y').to_euler();cuff.data.materials.append(shirt);cuff['graduate_part']=True
        mesh_object('collar_fold_'+label,[(sign*x*scale,y*scale,z*scale) for x,y,z in
                    [(.045,-.075,1.40),(.09,-.084,1.385),(.104,-.112,1.326),(.061,-.124,1.357)]],[(0,1,2,3)],shirt,0,.002)
        # Straight trousers track the leg stance; separate waistband covers their join.
        leg=[(.095,sign*.165,-.025,.073,.107),(.10,sign*.165,-.025,.073,.107),(.28,sign*.177,-.03,.079,.112),
             (.48,sign*.177,-.03,.083,.122),(.65,sign*.158,-.03,.104,.137),(.80,sign*.126,-.028,.12,.145),
             (.94,sign*.085,-.028,.126,.15),(.945,sign*.085,-.028,.126,.15)]
        loft('pants_leg_'+label,rows(leg),pants,opening=0)
        # Foot volumes are fitted to the actual foot envelope, with a distinct sole.
        x=sign*.155
        verts=[];faces=[]
        for z,rx,ry in [(.014,.068,.157),(.02,.069,.160),(.042,.070,.157),(.09,.060,.141),(.12,.052,.109),(.125,.051,.108)]:
            for i in range(40):
                angle=math.tau*i/40
                verts.append(((x+rx*math.sin(angle))*scale,(-.036-ry*math.cos(angle))*scale,z*scale))
        for j in range(5):
            for i in range(40):
                a=j*40+i;b=j*40+(i+1)%40;faces.append((a,b,b+40,a+40))
        mesh_object('sneaker_upper_'+label,verts,faces,shoe,2,.003)
        loft('sneaker_sole_'+label,rows([(.004,x,-.036,.069,.157),(.006,x,-.036,.070,.16),
              (.025,x,-.036,.070,.16),(.028,x,-.036,.069,.157)]),sole,thickness=.003)
        curve_object('laces_'+label,[[(x-.026,-.065-j*.012,.102-j*.003),(x,-.068-j*.012,.111-j*.003),
                                   (x+.026,-.065-j*.012,.102-j*.003)] for j in range(4)],tee,.0011)
        pivot=Vector((x,.03,0))*scale
        transform=Matrix.Translation(pivot) @ Matrix.Rotation(sign*math.radians(22),4,'Z') @ Matrix.Translation(-pivot)
        for part in bpy.context.scene.objects:
            if part.name in ['sneaker_upper_'+label,'sneaker_sole_'+label,'laces_'+label]:
                part.matrix_world=transform @ part.matrix_world
    loft('pants_waist',rows([(.76,0,-.028,.190,.150),(.765,0,-.028,.191,.150),
         (.84,0,-.028,.194,.158),(.89,0,-.028,.188,.153),(.935,0,-.028,.183,.15),(.94,0,-.028,.183,.15)]),pants)
    for z in [1.01,1.13,1.25]:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12,ring_count=8,radius=.003,location=(.064*scale,-.20*scale,z*scale))
        obj=bpy.context.object;obj.name='shirt_button';obj.scale=(1,.5,1);obj.data.materials.append(detail);obj['graduate_part']=True
    # Retain the initial panel cages only while designing, then replace the poorly
    # fitted torso/leg volumes with connected regions of the actual anatomy.
    for obj in list(bpy.context.scene.objects):
        if obj.name in ['tee','shirt_open_panels','shirt_sleeve_L','shirt_sleeve_R',
                        'pants_leg_L','pants_leg_R','pants_waist']:
            bpy.data.objects.remove(obj,do_unlink=True)
    body_shell(body,'tee',lambda p:.84<p.z<1.40 and abs(p.x)<.19,tee,.013,8)
    def shirt_region(p):
        if not .835<p.z<1.42:return False
        if abs(p.x)>.215 and p.z<1.04:return False
        width=.048+max(p.z-1.27,0)*.30
        return not (p.y<-.04 and abs(p.x)<width)
    body_shell(body,'shirt_open_panels',shirt_region,shirt,.025,8)
    trouser=body_shell(body,'pants',lambda p:.095<p.z<.98 and abs(p.x)<.25,pants,.026,12,outside_fit=False)
    # Clothing has a smooth crotch panel rather than copying nude scan contours.
    for vertex in trouser.data.vertices:
        if .74*scale<vertex.co.z<.88*scale and abs(vertex.co.x)<.085*scale:
            vertex.co.y=max(vertex.co.y,-.135*scale)
    loft('shirt_collar_band',rows([(1.392,0,0,.079,.077),(1.397,0,0,.079,.077),
          (1.420,0,0,.077,.075),(1.423,0,0,.077,.075)]),shirt,opening=.50)
    for obj in list(bpy.context.scene.objects):
        if obj.name.startswith('rolled_cuff_'):
            bpy.data.objects.remove(obj,do_unlink=True)
    # Fit the existing editable shoe volumes to the true outward foot envelope.
    for obj in bpy.context.scene.objects:
        if obj.name.startswith('sneaker_upper_'):
            wrap=obj.modifiers.new('outside_foot','SHRINKWRAP');wrap.target=body;wrap.wrap_mode='OUTSIDE';wrap.offset=.008


def hair(body, scale):
    mat=material('hair_black_provisional',(.012,.010,.009),.52)
    vertices=[body.matrix_world @ v.co for v in body.data.vertices]
    faces=[];ids=set()
    for face in body.data.polygons:
        points=[vertices[i]/scale for i in face.vertices]
        if all(p.z>1.58+(.050 if p.y<-.055 else 0) for p in points):
            faces.append(list(face.vertices));ids.update(face.vertices)
    ids=sorted(ids); remap={old:i for i,old in enumerate(ids)}
    verts=[vertices[i]+body.data.vertices[i].normal*.003*scale for i in ids]
    mesh_object('hair_scalp_cap',verts,[[remap[i] for i in f] for f in faces],mat,2,.002)
    mat.node_tree.nodes['Principled BSDF'].inputs['Specular IOR Level'].default_value=.08
    mat.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.85
    rng=random.Random(2401);paths=[]
    for _ in range(1400):
        a,b,c=rng.choice(faces)[:3];u=rng.random();v=rng.random()*(1-u)
        root=vertices[a]*u+vertices[b]*v+vertices[c]*(1-u-v)
        normal=(body.data.vertices[a].normal+body.data.vertices[b].normal+body.data.vertices[c].normal).normalized()
        direction=Vector((-.016,-.015,.006))*scale
        paths.append([root+normal*.003*scale,root+normal*.006*scale+direction*.3,
                      root+normal*.012*scale+direction*.8,root+normal*.017*scale+direction])
    curve_object('hair_combed_strands',paths,mat,.00012*scale)
    bvh=BVHTree.FromObject(body,bpy.context.evaluated_depsgraph_get())
    for sign,label in [(1,'L'),(-1,'R')]:
        paths=[]
        for i in range(100):
            x=sign*(.016+.041*i/100);z=1.604+.004*math.sin(i/100*math.pi)
            hit,normal,_,_=bvh.ray_cast(Vector((x,-.4,z)),Vector((0,1,0)))
            if hit is None:raise ValueError('Brow failed to hit the real face')
            start=body.matrix_world @ (hit+normal*.0008)
            paths.append([start,start+Vector((sign*.001,0,.002))*scale,start+Vector((sign*.002,0,.003))*scale])
        curve_object('brow_'+label,paths,mat,.00013*scale)


def statistics():
    result=[]
    for obj in sorted(bpy.context.scene.objects,key=lambda x:x.name):
        if not obj.get('graduate_part'): continue
        item={'name':obj.name,'type':obj.type,'materials':[m.name for m in obj.data.materials],
              'scale':list(obj.scale),'dimensions_m':list(obj.dimensions)}
        if obj.type=='MESH':
            item.update(vertices=len(obj.data.vertices),polygons=len(obj.data.polygons),uv_layers=len(obj.data.uv_layers))
            if any(not math.isfinite(x) for v in obj.data.vertices for x in v.co): raise ValueError('Nonfinite mesh')
        if any(v<=0 for v in obj.scale):raise ValueError('Negative or zero scale')
        result.append(item)
    return result


def main():
    p=argparse.ArgumentParser();p.add_argument('--source',required=True,type=Path)
    p.add_argument('--output-dir',required=True,type=Path);p.add_argument('--evidence-dir',required=True,type=Path);p.add_argument('--reopen',action='store_true')
    args=p.parse_args(sys.argv[sys.argv.index('--')+1:]);out=args.output_dir.resolve();e=args.evidence_dir.resolve()
    out.mkdir(parents=True,exist_ok=True);e.mkdir(parents=True,exist_ok=True);blend=out/'graduate-study.blend'
    if args.reopen:
        bpy.ops.wm.open_mainfile(filepath=str(blend),use_scripts=False)
        assert statistics()==json.loads((e/'study.json').read_text())['parts']
        write_json(e/'reopen.json',{'metrics_identical':True,'blend_sha256':sha(blend)})
        print('GRADUATE_REOPEN_OK');return
    bpy.ops.wm.read_factory_settings(use_empty=True)
    with bpy.data.libraries.load(str(args.source.resolve()),link=False) as (data,target):
        target.collections=['Body Male - Realistic']
    c=target.collections[0]
    if not c or c.asset_data.license!='CC0':raise ValueError('Expected the specific CC0 male base collection')
    license_info={'collection':c.name,'author':c.asset_data.author,'license':c.asset_data.license}
    bpy.context.scene.collection.children.link(c)
    body=next(o for o in c.objects if o.name=='GEO-body_male_realistic')
    bpy.context.view_layer.update()
    original_world={obj.name:obj.matrix_world.copy() for obj in c.objects}
    offset=body.matrix_world.translation.x
    for obj in c.objects:
        obj.parent=None;obj.matrix_world=Matrix.Translation((-offset,0,0)) @ original_world[obj.name]
        obj.hide_set(False);obj.hide_render=False;obj['graduate_part']=True
        for modifier in obj.modifiers:
            if modifier.type=='MULTIRES':modifier.levels=modifier.render_levels=2
    bpy.context.view_layer.update();box=bounds([body]);scale=1.78/(box['max'][2]-box['min'][2])
    for obj in c.objects:
        obj.matrix_world=Matrix.Diagonal((scale,scale,scale,1)) @ obj.matrix_world
        obj.data.materials.clear();obj.data.materials.append(eye_material() if '.eye.' in obj.name else material('skin_provisional',(.46,.29,.20),.55,skin=True))
    bpy.context.view_layer.update()
    costume(body,scale);hair(body,scale)
    # Full anatomy remains editable and is the fitting target. A separate visible
    # body follows the full-outfit mask; this is not a dynamic penetration test.
    skin=body.data.materials[0]
    exposed=body_shell(body,'visible_skin',lambda p:p.z>1.375 or (abs(p.x)>.25 and p.z<1.075),skin,0,0,outside_fit=False)
    for modifier in list(exposed.modifiers):exposed.modifiers.remove(modifier)
    mod=exposed.modifiers.new('skin_surface','SUBSURF');mod.levels=mod.render_levels=2
    body.hide_render=True
    box=bounds([body]);camera=studio(box)
    for name,pos in [('front',(0,-5,.9)),('side',(5,0,.9)),('back',(0,5,.9)),('three_quarter',(3,-5,.9))]:
        render(camera,e,name,pos,(0,0,.9),2.10)
    render(camera,e,'face',(0,-4,1.65),(0,0,1.65),.43)
    bpy.context.view_layer.update();parts=statistics()
    bpy.ops.wm.save_as_mainfile(filepath=str(blend),compress=True)
    write_json(e/'study.json',{'source_sha256':sha(args.source),'tool_sha256':sha(Path(__file__)),'blender':bpy.app.version_string,
                'source':license_info,'height_m':1.78,'scale_from_source':scale,'parts':parts,'blend_sha256':sha(blend),
                'rigged':False,'runtime_exported':False,'scope':'Editable costume study; provisional face/hair/materials, no animation or visual acceptance.'})
    print('GRADUATE_STUDY_OK')


if __name__=='__main__':main()
