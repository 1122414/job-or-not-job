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
PANELS = ('body','Charcoal_twill','Jersey','Oxford','Sleeves','Rolled cuffs','Face','Collar','Jersey neckline')
PAIRS = (
    ('body','Charcoal_twill'), ('body','Oxford'), ('body','Jersey'), ('body','Sleeves'), ('body','Rolled cuffs'),
    ('Face','Collar'), ('Face','Jersey neckline'),
    ('Sleeves','Oxford'), ('Rolled cuffs','Oxford'),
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


def hand_intersections(body):
    # A stretch limit cannot detect a thumb folding through the palm.
    # Triangles touching along a common vertex (including UV duplicates)
    # are neighbours, not a second surface.
    if not hasattr(body,'corners'):
        ids = np.unique(body.rest,axis=0,return_inverse=True)[1].ravel()
        body.corners = [set(face) for face in ids[body.tri]]
    return sum(1 for i,j in body.tree.overlap(body.tree)
               if i<j and body.corners[i].isdisjoint(body.corners[j]))


def collar_gaps(panels, up):
    # The two lowest points on the free collar leaves are the front
    # tips. Pick in rest space and measure in the current deformed frame.
    collar = panels['Collar']
    shirt = panels['Oxford'].tree
    result = []
    for sign in (1,-1):
        half = np.flatnonzero(sign*collar.rest[:,0]>0.)
        tip = half[collar.rest[half,up].argmin()]
        result.append(round(shirt.find_nearest(collar.points[tip].tolist())[3]*1000,3))
    return result


def crossings(panels, up):
    hits = {}
    for a,b in PAIRS:
        left,right = panels[a],panels[b]
        overlaps = left.tree.overlap(right.tree)
        if (a,b)==('Oxford','Jersey'):
            # The collar return joins the tee at the neckline. Inspect
            # the torso and both hems below it in the rest frame.
            overlaps = [(i,j) for i,j in overlaps if left.rest[left.tri[i],up].mean()<1.34]
        if (a,b)==('Sleeves','Oxford'):
            # Armhole and sleeve share a seam. Below it their free
            # panels must not cross, even at full reach.
            overlaps = [(i,j) for i,j in overlaps if right.rest[right.tri[j],up].mean()<1.24]
        if overlaps:
            hits[a+'/'+b] = len(overlaps)
    hands = hand_intersections(panels['body'])
    if hands:
        hits['body/body'] = hands
    return hits


def lap_clearance(panels):
    legs = panels["Charcoal_twill"].tree
    hands = panels["body"].points
    gaps = [min(legs.find_nearest(q.tolist())[3] for q in hands if q[0]*sign>0)
            for sign in (1,-1)]
    return [round(d*1000,3) for d in gaps]


def live_frame(directory, shot):
    """Measure the posed surfaces from office.gd in engine coordinates (Y up)."""
    from types import SimpleNamespace
    panels = {}
    for name in PANELS:
        data = (directory/'geometry'/f'{shot}-{name}.dat').read_bytes()
        n = int.from_bytes(data[:4],'little')
        rest,points = np.frombuffer(data,'<f',6*n,4).reshape(2,n,3)
        tri = np.frombuffer(data,'<i',offset=4+24*n).reshape(-1,3)
        assert n>0 and np.isfinite(points).all() and len(tri)>0
        tree = BVHTree.FromPolygons(points.tolist(),tri.tolist(),all_triangles=True)
        panels[name] = SimpleNamespace(rest=rest,points=points,tri=tri,tree=tree)
    row = {'overlap':crossings(panels,1),'collar_tips_mm':collar_gaps(panels,1)}
    if shot=='02' or shot.startswith('sit'):
        row['hand_clearance_mm'] = lap_clearance(panels)
    return row


def live(directory, cycles=False, steering=False):
    report = {}
    for i in range(1,7 if cycles else 6):
        shot = f"{i:02d}"
        row = live_frame(directory,shot)
        print('LIVE_FIT',shot,row)
        report[shot] = row
    (directory/'live-fit.json').write_text(json.dumps(report,indent=2)+'\n')
    if any(r['overlap'] for r in report.values()) or max(report['02']['hand_clearance_mm'])>3:
        raise ValueError("Review the marked in-game surfaces")
    if steering:
        poses = [live_frame(directory, f'steer{i:02d}') for i in range(17)]
        (directory/'live-steering.json').write_text(json.dumps(poses, indent=2)+'\n')
        hits = [(i, row['overlap']) for i, row in enumerate(poses) if row['overlap']]
        print('LIVE_STEERING', len(poses), 'frames', len(hits), 'flagged')
        if hits:
            raise ValueError(f'Steering intersections: {hits[:4]}')
    if not cycles:
        return

    # Include the wrapping step. The phase at the first snapshot depends
    # on how long a seated or moving player has been in that clip.
    results = {}
    issues = []
    for clip in ('work','sit','idle','walk','run'):
        timing = json.loads((directory/(clip+'.json')).read_text())
        phases = np.asarray(timing['phases'])
        delta = np.diff(phases)%1.
        if (len(phases)<30 or not np.isfinite(timing['cycle'])
                or not np.isfinite(phases).all() or np.any((phases<0)|(phases>1))
                or delta.min()<=0 or delta.max()>.08 or delta.sum()<.999
                or abs(delta.sum()-timing['cycle'])>1.e-4):
            raise ValueError('Incomplete or discontinuous mixer cycle: '+clip)
        rows = []
        for i,phase in enumerate(phases):
            row = live_frame(directory,f'{clip}{i:03d}')
            if row['overlap'] or max(row.get('hand_clearance_mm',[0]))>3:
                issues.append((clip,i,phase,row))
            rows.append(dict(phase=float(phase),**row))
        results[clip] = dict(cycle=timing['cycle'],frames=rows)
        if clip=='run':
            results[clip]['form'] = running_form(timing['joints'],timing['seconds'],issues,phases)
        print('LIVE_CYCLE',clip,len(rows),'samples',round(float(delta.sum()),4),'loops')
    (directory/'live-cycles.json').write_text(json.dumps(results,indent=2)+'\n')
    if issues:
        raise ValueError(f"{len(issues)} flagged in-game poses, first cases {issues[:5]}")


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


def running_form(joints, seconds, issues, phases=None):
    """Measure the imported action and the actual mixer in skeleton space (Y up, +Z forward)."""
    # The live mixer uses nonuniform samples and includes the wrap. In the
    # exported loop, compare the last sample with the first as well.
    points = np.asarray(joints).reshape(-1,2,6,3)
    if not np.isfinite(points).all() or not .55 <= seconds <= .8:
        issues.append(('run','pose or cadence',seconds))
    results = {}
    for side,chain in zip(('L','R'),points.transpose(1,2,0,3)):
        hip,knee,ankle,shoulder,elbow,wrist = chain
        def pitch(v):
            return np.degrees(np.arctan2(v[:,2],-v[:,1]))

        def unit(v):
            return v/np.linalg.norm(v,axis=1)[:,None]

        # A stationary pelvis and planted toe can mask both a snapping knee
        # and a wrong-side arm swing. Check these independently of shoe slip.
        thigh = knee-hip
        cosine = (unit(thigh)*unit(ankle-knee)).sum(axis=1)
        bend = np.degrees(np.arccos(np.clip(cosine,-1,1)))
        if phases is None:
            rate = np.diff(bend,append=bend[0])*len(bend)/seconds
        else:
            rate = np.diff(bend)/(np.diff(phases)%1.*seconds)
        arm = elbow-shoulder
        opposition = np.corrcoef(pitch(thigh),pitch(arm))[0,1]
        flare = np.max(np.abs(arm[:,0]))
        swing = np.ptp((wrist-shoulder)[:,2])
        row = dict(knee_min_deg=bend.min(),knee_max_deg=bend.max(),peak_deg_s=np.max(np.abs(rate)),
                   arm_thigh_correlation=opposition,elbow_out_mm=flare*1000,wrist_travel_mm=swing*1000)
        results[side] = {k:round(float(v),4) for k,v in row.items()}
        if not (12 < bend.min() < 35 and 90 < bend.max() < 140 and row['peak_deg_s'] < 950
                and opposition < -.65 and flare < .12 and swing > .25):
            issues.append(('run',side,'stride',results[side]))
    print('RUN_FORM',round(seconds,4),results)
    return results


def footwork(scene, rig, clip, duration, issues):
    """Follow both shoes through the entire support phase, including toe-off."""
    # Sample the run halfway between each pair of its 240 keys too.
    speed,samples,stance = (1.48,120,64) if clip=='walk' else (3.44,480,168)
    sole = tread(scene)
    rest = coordinates(sole)
    seconds = duration / scene.render.fps
    step = speed * seconds / samples
    joints = []
    if clip=='run':
        bones = [rig.pose.bones[name+side] for side in ('.L','.R')
                 for name in ('upperleg01','lowerleg01','foot','upperarm01','lowerarm01','wrist')]
    frames = []
    for i in range(samples):
        frame = duration*i/samples
        scene.frame_set(int(frame),subframe=frame%1)
        frames.append(deformed(sole,bpy.context.evaluated_depsgraph_get()))
        if clip=='run':
            # Convert Blender's Z-up skeleton to the same axes as office.gd.
            joints.append([(p.x,p.z,-p.y) for p in (rig.matrix_world @ b.head for b in bones)])
    frames = np.stack(frames)
    result = {}
    if clip=='run':
        result['form'] = running_form(joints,seconds,issues)
        floor = frames[:,:,2].min(axis=1)
        flights = np.split(floor>.0005,2)
        result['flight_ms'] = [round(float(f.sum()*seconds*1000/samples),2) for f in flights]
        if not all(75 < ms < 130 for ms in result['flight_ms']):
            issues.append(('run','flight time',result['flight_ms']))
    for side,mask,start in [('L',rest[:,0]>0,0),('R',rest[:,0]<0,samples//2)]:
        points = np.roll(frames[:,mask],-start,axis=0)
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


def glance_visibility(scene, rig, issues):
    """Check closing lids against the actual eyes at the end of the portrait glance."""
    globe = Panel(scene,'Eyes')
    face = Panel(scene,'Face')
    duration = choose_take(rig,'Portrait')
    frame = duration*.5
    scene.frame_set(int(frame),subframe=frame%1)
    graph = bpy.context.evaluated_depsgraph_get()
    head = rig.evaluated_get(graph).pose.bones['head']
    inverse = np.asarray(head.bone.matrix_local @ (rig.matrix_world @ head.matrix).inverted())

    def local(panel):
        coords = np.einsum('ij,nj->ni',inverse[:3,:3],deformed(panel.obj,graph))+inverse[:3,3]
        if not np.isfinite(coords).all():
            raise ValueError('Non-finite geometry while checking the portrait gaze')
        return coords

    points = local(globe)
    drift = float(np.max(np.linalg.norm(points-globe.rest,axis=1))*1000.)
    if drift<1.:
        raise ValueError('Portrait eye rotation did not reach the sampled glance')
    eyes = BVHTree.FromPolygons((points*1000.).tolist(),globe.tri.tolist(),all_triangles=True)
    print('GLANCE',frame,'peak eye movement (mm)',round(drift,3))
    # The outer canthus has a small eye-bone influence. Evaluate the
    # expression through the skin, then undo the head transform.
    blink = face.obj.data.shape_keys.key_blocks['blink']
    previous = blink.value

    def lids_at(amount):
        blink.value = amount
        graph.update()
        return BVHTree.FromPolygons((local(face)*1000.).tolist(),face.tri.tolist(),all_triangles=True)

    try:
        return blink_visibility(eyes,lids_at,issues)
    finally:
        blink.value = previous
        graph.update()


def blink_visibility(eyes, lids_at, issues):
    """Check both eyes separately. Closed lids must cover the eyeballs even without lashes."""
    result = []
    previous = {}
    for amount in (0.,.25,.5,.75,1.):
        lids = lids_at(amount)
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
             .625:[(.05,.25)],
             .806:[(.05,.25)],
             1.:[(-.26,.14),(0.,0.),(.05,.25),(.23,.18)]}
    result = []
    for amount,directions in views.items():
        trees = [face_tree(panel,'mouth_open',amount) for panel in panels]
        for yaw,height in directions:
            rays = visible_hits(trees[-1],trees[:-1],(yaw,height),(0.,-143.,1530.),
                                range(-59,60),range(-73,33),(.36,.35))
            # Include the original grid and a second, denser look over
            # the incisors from above. A subpixel gap can hide between rays.
            if height>=.18:
                dense = visible_hits(trees[-1],trees[:-1],(yaw,height),(0.,-143.,1530.),
                                     range(-152,153),range(-114,55),(.15,.15))
                rays = (*rays,*dense)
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
    eyes = face_tree(Panel(scene,'Eyes'))
    blink = blink_visibility(eyes,lambda t:face_tree(panels['Face'],'blink',t),issues)
    (directory/'blink.json').write_text(json.dumps(blink,indent=2)+'\n')
    glance = glance_visibility(scene,rig,issues)
    (directory/'glance.json').write_text(json.dumps(glance,indent=2)+'\n')
    for clip in CLIPS:
        duration = choose_take(rig,clip)
        frames = []
        for i in range(steps):
            frame = duration*i/steps
            scene.frame_set(int(frame),subframe=frame%1)
            graph = bpy.context.evaluated_depsgraph_get()
            row = {name:panel.pose(graph) for name,panel in panels.items()}
            row['overlap'] = crossings(panels,2)
            row['collar_tips_mm'] = collar_gaps(panels,2)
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
            report[clip]['footwork'] = footwork(scene,rig,clip,duration,issues)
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
    print('CLOTH_REVIEW',steps*len(CLIPS),'frames',len(PAIRS),'panel pairs plus hand self-intersection, seated hand clearance (mm)',
          np.min(sit,axis=0),np.max(sit,axis=0))


if __name__ == '__main__':
    args = sys.argv[sys.argv.index("--")+1:]
    directory = Path(args[0]).resolve()
    if '--live' in args:
        live(directory/'game','--motion-cycles' in args,'--steering' in args)
    else:
        sample(directory,int(args[1]) if len(args)>1 else 48)
