"""Measure evaluated meshes in Blender, including seated corrective shapes.

Check the large cloth panels which must stay separate. Decorative layers like
sewn cords, pocket edges and hair cards intentionally share space. The hand
regression on the actual gameplay tracks is checked separately by review.gd.
"""
import json
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
import numpy as np


CLIPS = ('Portrait','idle','walk','run','sit','work')
PANELS = ('body','Charcoal_twill','Jersey','Oxford','Sleeves','Rolled cuffs','Face')
PAIRS = (
    ('body','Charcoal_twill'), ('body','Oxford'), ('body','Jersey'), ('body','Sleeves'), ('body','Rolled cuffs'),
    ('Oxford','Charcoal_twill'), ('Jersey','Charcoal_twill'), ('Face','Oxford'), ('Oxford','Jersey'),
)


def choose_take(rig, name):
    for bone in rig.pose.bones:
        bone.matrix_basis = Matrix.Identity(4)
    for owner in [rig,*bpy.data.shape_keys]:
        data = owner.animation_data
        if not data:
            continue
        strip = data.nla_tracks[name].strips[0]
        data.action = strip.action
        data.action_slot = strip.action_slot
    return float(rig.animation_data.action.frame_range[1])


def coordinates(obj):
    points = np.empty((len(obj.data.vertices),3),'f')
    obj.data.vertices.foreach_get("co",points.ravel())
    return points


def deformed(obj, graph):
    obj = obj.evaluated_get(graph)
    transform = np.array(obj.matrix_world)
    return np.einsum('ij,nj->ni',transform[:3,:3],coordinates(obj))+transform[:3,3]


class Panel:
    def __init__(self, scene, name):
        # The garment, contrasting thread and piping have the same base name.
        candidates = [o for o in scene.objects if o.type=='MESH' and o.name.split('.')[0]==name]
        self.obj = max(candidates,key=lambda o:len(o.data.vertices))
        data = self.obj.data
        data.calc_loop_triangles()
        self.tri = np.empty((len(data.loop_triangles),3),'i')
        data.loop_triangles.foreach_get('vertices',self.tri.ravel())
        self.rest = coordinates(self.obj)
        self.edges = np.stack((self.tri.ravel(),np.roll(self.tri,1,axis=1).ravel()),axis=1)
        self.edges = np.unique(np.sort(self.edges,axis=1),axis=0)
        self.length = self.lengths(self.rest)
        # Very short edges amplify tiny differences at UV seams.
        keep = self.length>=.001
        self.edges = self.edges[keep]
        self.length = self.length[keep]

    def lengths(self, points):
        return np.linalg.norm(points[self.edges[:,0]]-points[self.edges[:,1]],axis=1)

    def pose(self, graph):
        self.points = deformed(self.obj,graph)
        assert np.isfinite(self.points).all()
        self.tree = BVHTree.FromPolygons(self.points.tolist(),self.tri.tolist(),all_triangles=True)
        ratios = self.lengths(self.points)/self.length
        k = int(ratios.argmax())
        location = self.rest[self.edges[k]].mean(0)*1000
        return dict(ratio=round(float(ratios[k]),4),edge=self.edges[k].tolist(),
                    rest_mm=location.round().astype(int).tolist())


def crossings(panels, up):
    hits = {}
    for a,b in PAIRS:
        left = panels[a]
        overlaps = left.tree.overlap(panels[b].tree)
        if (a,b)==('Oxford','Jersey'):
            # The collar return joins the tee at the neckline. Inspect
            # the torso and both hems below it in the rest frame.
            overlaps = [(i,j) for i,j in overlaps if left.rest[left.tri[i],up].mean()<1.34]
        if overlaps:
            hits[a+'/'+b] = len(overlaps)
    return hits


def lap_clearance(panels):
    legs = panels["Charcoal_twill"].tree
    hands = panels["body"].points
    gaps = [min(legs.find_nearest(q.tolist())[3] for q in hands if q[0]*sign>0)
            for sign in (1,-1)]
    return [round(d*1000,3) for d in gaps]


def live(directory):
    """Read the optional Godot snapshots from office.gd --surfaces (Y up)."""
    from types import SimpleNamespace
    report = {}
    for shot in ('01','02','03','04','05'):
        panels = {}
        for name in PANELS:
            data = (directory/'geometry'/f'{shot}-{name}.dat').read_bytes()
            n = int.from_bytes(data[:4],'little')
            rest,points = np.frombuffer(data,'<f',6*n,4).reshape(2,n,3)
            tri = np.frombuffer(data,'<i',offset=4+24*n).reshape(-1,3)
            assert n>0 and np.isfinite(points).all() and len(tri)>0
            tree = BVHTree.FromPolygons(points.tolist(),tri.tolist(),all_triangles=True)
            panels[name] = SimpleNamespace(rest=rest,points=points,tri=tri,tree=tree)
        row = {'overlap':crossings(panels,1)}
        if shot=='02':
            row['hand_clearance_mm'] = lap_clearance(panels)
        print('LIVE_FIT',shot,row)
        report[shot] = row
    (directory/'live-fit.json').write_text(json.dumps(report,indent=2)+'\n')
    if any(r['overlap'] for r in report.values()) or max(report['02']['hand_clearance_mm'])>3:
        raise ValueError("Review the marked in-game surfaces")


def tread(scene):
    return next(o for o in scene.objects if o.type=='MESH' and o.active_material.name=='Rubber | tan')


def planted(scene, clip, duration, issues):
    # Check every original key as well as the resampled cloth. Skipping
    # every other key can completely hide a two-frame vertical oscillation.
    sole = tread(scene)
    rest = coordinates(sole)
    frames = []
    for frame in range(round(duration)+1):
        scene.frame_set(frame)
        frames.append(deformed(sole,bpy.context.evaluated_depsgraph_get()))
    points = np.stack(frames)*1000
    y = np.stack([points[:,rest[:,0]*sign>0,2].min(axis=1) for sign in (1,-1)],axis=1)
    movement = np.linalg.norm(points-points[0],axis=2).max()
    result = dict(keys=len(points),low_mm=round(float(y.min()),5),high_mm=round(float(y.max()),5),
                  drift_mm=round(float(movement),5))
    if np.abs(y).max()>.5 or movement>.5:
        issues.append((clip,'planted foot motion',result))
    print('PLANTED',clip,result)
    return result


def footwork(scene, clip, duration, issues):
    """Check the rubber tread on both sides of the exported one-second cycles."""
    speed,stance = (1.48,64) if clip=='walk' else (3.44,30)
    sole = tread(scene)
    rest = coordinates(sole)
    samples = 120
    step = speed * duration / scene.render.fps / samples
    frames = []
    for i in range(samples):
        frame = duration*i/samples
        scene.frame_set(int(frame),subframe=frame%1)
        frames.append(deformed(sole,bpy.context.evaluated_depsgraph_get()))
    result = {}
    for side,mask,start in [('L',rest[:,0]>0,0),('R',rest[:,0]<0,samples//2)]:
        points = np.roll(np.stack(frames)[:,mask],-start,axis=0)
        y = points[:,:,2]
        loaded = y[:stance+1].min(axis=1)
        # As the heel lifts, the supporting vertex changes. Follow the same
        # point over each short interval and include travel along world -Y.
        i = np.arange(stance)
        idx = np.argmin(y[1:stance+1],axis=1)
        delta = points[i+1,idx,:2]-points[i,idx,:2]-[0.,step]
        slip = np.linalg.norm(delta,axis=1).sum()
        row = {'low':loaded.min(),'high':loaded.max(),'lift':y.min(axis=1).max(),'travel_error':slip}
        result[side] = {key+'_mm':round(float(value)*1000,4) for key,value in row.items()}
        if y.min()<-.0005 or np.abs(loaded).max()>.0005 or slip>.002 or row['lift']<.04:
            issues.append((clip,side,'ground contact',result[side]))
    print('SHOE_SUPPORT',clip,result)
    return result


def face_tree(panel, name=None, amount=0.):
    points = panel.rest
    if name:
        target = np.empty_like(points)
        panel.obj.data.shape_keys.key_blocks[name].data.foreach_get('co',target.ravel())
        points = points+amount*(target-points)
    return BVHTree.FromPolygons((points*1000).tolist(),panel.tri.tolist(),all_triangles=True)


def visible_hits(target, masks, direction, center, columns, rows, pitch):
    """Cast a grid of parallel rays in millimetres and yield the first visible triangle."""
    yaw,height = direction
    eye = Vector((yaw,-1.,height)).normalized()
    right = Vector((1.,yaw,0.)).normalized()
    up = eye.cross(right)
    origin = Vector(center)+600*eye
    for y in rows:
        start = origin+(y*pitch[1])*up
        for x in columns:
            ray = start+(x*pitch[0])*right
            _,_,i,d = target.ray_cast(ray,-eye)
            if i is not None and all(mask.ray_cast(ray,-eye,d)[2] is None for mask in masks):
                yield i


def blink_visibility(scene, issues):
    """Check both eyes separately. Closed lids must cover the eyeballs even without lashes."""
    skin = Panel(scene,'Face')
    eyes = face_tree(Panel(scene,'Eyes'))
    result = []
    previous = {}
    for amount in (0.,.25,.5,.75,1.):
        lids = face_tree(skin,'blink',amount)
        for direction in ((0.,0.),(-.261,.143),(.3,-.12),(.56,.24)):
            hits = []
            for side in (-1,1):
                rays = visible_hits(eyes,[lids],direction,(side*31.,-128.,1611.),
                                    range(-54,55),range(-40,41),(.4,.4))
                hits.append(sum(1 for _ in rays))
            row = dict(blink=amount,horizontal=direction[0],vertical=direction[1],visible=hits)
            if (amount==1. and any(hits)) or (amount<1. and min(hits)==0):
                issues.append(('exposed or obstructed eye',row))
            if direction in previous and any(a>=b for a,b in zip(hits,previous[direction])):
                issues.append(('non-closing lid',row))
            previous[direction] = hits
            result.append(row)
    print("BLINK_VISIBILITY",len(result),"samples",sum(sum(k) for k in previous.values()),"closed hits")
    return result


def mouth_visibility(scene, issues):
    """Trace through the actual lip, teeth, tongue and lining shapes in head space."""
    panels = [Panel(scene,key) for key in ('Face','Mouth','tongue01','teeth_base')]
    teeth = panels[-1]
    jaw = teeth.obj.vertex_groups['jaw'].index
    weights = np.array([sum(g.weight for g in v.groups if g.group==jaw)
                        for v in teeth.obj.data.vertices])
    lower = weights[teeth.tri].mean(axis=1)>.5
    # Slope of the local sightline at the real dialogue camera, plus
    # straight and opposing views. Millimetre grid covering both corners.
    dialogue = (-.261,.143)
    views = {0.:[(-.25,.14),(0.,0.),(.23,-.04)],
             .48:[dialogue,(-.28,-.02),(.26,.13),(0.,.08),(.05,.25)],
             1.:[(-.26,.14),(0.,0.)]}
    result = []
    for amount,directions in views.items():
        trees = [face_tree(panel,'mouth_open',amount) for panel in panels]
        for yaw,height in directions:
            rays = visible_hits(trees[-1],trees[:-1],(yaw,height),(0.,-143.,1530.),
                                range(-59,60),range(-73,33),(.36,.35))
            count = [0,0]
            for i in rays:
                count[int(lower[i])] += 1
            row = dict(opening=amount,horizontal=yaw,vertical=height,upper_hits=count[0],lower_hits=count[1])
            if count[1] or (count[0]>0)!=(amount>0):
                issues.append(('teeth',row))
            result.append(row)
    print("MOUTH_VISIBILITY",len(result),"samples",sum(r['lower_hits'] for r in result),"lower hits")
    return result


def sample(directory, steps):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 24
    bpy.ops.import_scene.gltf(filepath=str(directory/'graduate.glb'),
                              guess_original_bind_pose=False,bone_heuristic='BLENDER')
    rig = next(o for o in scene.objects if o.type=='ARMATURE')
    panels = {name:Panel(scene,name) for name in PANELS}
    report = {}
    issues = []
    mouth = mouth_visibility(scene,issues)
    (directory/'mouth.json').write_text(json.dumps(mouth,indent=2)+'\n')
    blink = blink_visibility(scene,issues)
    (directory/'blink.json').write_text(json.dumps(blink,indent=2)+'\n')
    for clip in CLIPS:
        duration = choose_take(rig,clip)
        frames = []
        for i in range(steps):
            frame = duration*i/steps
            scene.frame_set(int(frame),subframe=frame%1)
            graph = bpy.context.evaluated_depsgraph_get()
            row = {name:panel.pose(graph) for name,panel in panels.items()}
            row['overlap'] = crossings(panels,2)
            if row['overlap']:
                issues.append((clip,frame,row['overlap']))
            if clip in ('sit','work'):
                # Test both sides of the seat under the pelvis separately.
                # A gap measured anywhere on the seat can be zero when
                # only the front of the thigh is touching.
                pants = panels["Charcoal_twill"].points
                x,z,y = pants.T
                rear = (abs(x)<.16) & (abs(-z-.176)<.092)
                thigh = (abs(x)<.19) & (-z>.265) & (-z<.366)
                for key,patch in [('pelvis',rear),('thigh',thigh)]:
                    gap = [round(float(y[patch & (sign*x>0)].min()-.46)*1000,3)
                           for sign in [1,-1]]
                    row[key+'_mm'] = gap
                    if min(gap)<-2 or max(gap)>3:
                        issues.append((clip,frame,key,gap))
            if clip=='sit':
                gaps = lap_clearance(panels)
                row['hand_clearance_mm'] = gaps
                if max(gaps)>3:
                    issues.append((clip,frame,'hands above knees',gaps))
            frames.append(row)
        peaks = {k:max(row[k]['ratio'] for row in frames) for k in panels}
        report[clip] = dict(peaks=peaks,frames=frames)
        if clip in ('walk','run'):
            report[clip]['footwork'] = footwork(scene,clip,duration,issues)
        else:
            report[clip]['planted'] = planted(scene,clip,duration,issues)
        print('CLOTH',clip,'frames',steps,'peak ratios',peaks)
    (directory/'fit.json').write_text(json.dumps(report))
    if issues:
        raise ValueError(f"{len(issues)} flagged measurements, first cases {issues[:8]}")
    for key in ('pelvis_mm','thigh_mm'):
        contact = [row[key] for clip in ('sit','work') for row in report[clip]['frames']]
        print('SUPPORT',key,np.min(contact,axis=0),np.max(contact,axis=0))
    sit = [x['hand_clearance_mm'] for x in report['sit']['frames']]
    print('CLOTH_REVIEW',steps*len(CLIPS),'frames',len(PAIRS),'panel pairs, seated hand clearance (mm)',
          np.min(sit,axis=0),np.max(sit,axis=0))


if __name__ == '__main__':
    args = sys.argv[sys.argv.index("--")+1:]
    directory = Path(args[0]).resolve()
    if '--live' in args:
        live(directory/'game')
    else:
        sample(directory,int(args[1]) if len(args)>1 else 48)
