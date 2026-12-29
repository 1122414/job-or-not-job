"""Measure evaluated meshes in Blender, including seated corrective shapes.

Check the large cloth panels which must stay separate. Decorative layers like
sewn cords, pocket edges and hair cards intentionally share space. The hand
regression on the actual gameplay tracks is checked separately by review.gd.
"""
import json
from pathlib import Path
import sys

import bpy
from mathutils import Matrix
from mathutils.bvhtree import BVHTree
import numpy as np


CLIPS = ('Portrait','idle','walk','run','sit','work')
PANELS = ('body','Charcoal_twill','Jersey','Oxford','Sleeves','Rolled cuffs','Face')
PAIRS = (
    ('body','Charcoal_twill'), ('body','Oxford'), ('body','Jersey'), ('body','Sleeves'),
    ('Oxford','Charcoal_twill'), ('Jersey','Charcoal_twill'), ('Face','Oxford'),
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
        obj = self.obj.evaluated_get(graph)
        transform = np.array(obj.matrix_world)
        self.points = np.einsum('ij,nj->ni',transform[:3,:3],coordinates(obj))+transform[:3,3]
        assert np.isfinite(self.points).all()
        self.tree = BVHTree.FromPolygons(self.points.tolist(),self.tri.tolist(),all_triangles=True)
        ratios = self.lengths(self.points)/self.length
        k = int(ratios.argmax())
        location = self.rest[self.edges[k]].mean(0)*1000
        return dict(ratio=round(float(ratios[k]),4),edge=self.edges[k].tolist(),
                    rest_mm=location.round().astype(int).tolist())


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
    for clip in CLIPS:
        duration = choose_take(rig,clip)
        frames = []
        for i in range(steps):
            frame = duration*i/steps
            scene.frame_set(int(frame),subframe=frame%1)
            graph = bpy.context.evaluated_depsgraph_get()
            row = {name:panel.pose(graph) for name,panel in panels.items()}
            hits = {}
            for a,b in PAIRS:
                overlaps = panels[a].tree.overlap(panels[b].tree)
                if overlaps:
                    hits[a+'/'+b] = len(overlaps)
                    issues.append((clip,frame,a,b,len(overlaps)))
            row['overlap'] = hits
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
                legs = panels["Charcoal_twill"].tree
                hands = panels["body"].points
                gaps = [min(legs.find_nearest(q.tolist())[3] for q in hands if q[0]*sign>0)
                        for sign in (1,-1)]
                row['hand_clearance_mm'] = [round(d*1000,3) for d in gaps]
                if max(gaps)>.003:
                    issues.append((clip,frame,'hands above knees',gaps))
            frames.append(row)
        peaks = {k:max(row[k]['ratio'] for row in frames) for k in panels}
        report[clip] = dict(peaks=peaks,frames=frames)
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
    sample(Path(args[0]).resolve(),int(args[1]) if len(args)>1 else 48)
