"""Blender 4.5.9. Replay Godot's 100 sampled production skin palettes per actor."""
import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_stylized_cast import ROOT, OUTPUT, RECIPES
from build_rigged_protagonist import CAST, Gltf


def surface(points, triangles):
    return BVHTree.FromPolygons(points.tolist(), triangles.tolist(), all_triangles=True)


def audit(person, cfg):
    folder = OUTPUT/person
    scene = Gltf(ROOT/f"assets/characters/cast/{person}.glb")
    original = Gltf(folder/"cut.glb")
    motion = json.loads((folder/"motion.json").read_text())
    assert hashlib.sha256((ROOT/f"assets/characters/cast/{person}.glb").read_bytes()).hexdigest()==motion["sha256"]
    skin = scene.doc["skins"][0]
    ref = Gltf(CAST)
    original_skin = ref.doc["skins"][0]
    assert skin["joints"]==original_skin["joints"]
    scale = cfg["height"]/1.78*np.array([cfg["width"],1,1])
    for i in skin["joints"]:
        source, joint = ref.doc["nodes"][i], scene.doc["nodes"][i]
        assert source["name"]==joint["name"] and source.get("children")==joint.get("children")
        assert np.allclose(np.array(source.get("translation",[0,0,0]))*scale,joint["translation"],rtol=0,atol=1e-6)
    expected = ref.array(original_skin["inverseBindMatrices"])
    expected[:,12:15]*=scale
    assert np.allclose(expected,scene.array(skin["inverseBindMatrices"]),rtol=0,atol=1e-7)
    names = [scene.doc["nodes"][i]["name"] for i in skin["joints"]]
    names[names.index("tongue01")]="tongue01_2"
    assert len(names)==len(set(names))==163
    parts = {}
    all_y = []
    for i, mesh in enumerate(scene.doc["meshes"]):
        name = mesh["name"]
        primitive = mesh["primitives"][0]
        attrs = primitive["attributes"]
        v,j,w = [scene.array(attrs[k]) for k in ("POSITION","JOINTS_0","WEIGHTS_0")]
        assert w.shape==(len(v),4) and np.all(w>=0) and np.max(abs(w.sum(1)-1))<2e-6 and j.max()<163
        assert np.isfinite(v).all() and np.isfinite(scene.array(attrs["NORMAL"])).all()
        raw = original.array(original.doc["meshes"][i]["primitives"][0]["attributes"]["POSITION"]) if i<len(original.doc["meshes"]) else v
        t = scene.array(primitive["indices"]).reshape(-1,3)
        e = np.unique(np.sort(np.concatenate([t[:,[0,1]],t[:,[1,2]],t[:,[2,0]]]),axis=1),axis=0)
        lengths = np.linalg.norm(v[e[:,0]]-v[e[:,1]],axis=1)
        valid = lengths>.001
        all_y.append((v[:,1].min(),v[:,1].max()))
        parts[name]=(np.column_stack([v,np.ones(len(v))]),j,w,t,e[valid],lengths[valid],raw)
    crown=max(y[1] for y in all_y)
    height=float(crown-min(y[0] for y in all_y))
    v,j,w,t,e,l,raw=parts["body"]
    chin=(abs(raw[:,0])<.025)&(raw[:,2]>.089)&(raw[:,1]>1.4)
    ratio=float(height/(crown-v[chin,1].min()))
    assert abs(height-cfg["height"])<.002 and 6.4<=ratio<=6.6
    # Include every skin triangle, including the tucked neck and wrist margins.
    skin_tri=t
    result={"sha256":motion["sha256"],"height_m":height,"head_units":ratio,"terminal_palm_m":motion["terminal_palm_m"],"clips":{}}
    assert set(motion["motions"])=={"idle","walk","sit","terminal_work"}
    for clip,frames in motion["motions"].items():
        assert len(frames)==25
        hits={key:0 for key in ("skin","tee","pants")}
        peak={}
        ground=[]
        outer_layers=["Oxford_blue_grey","Oxford_reverse"]+[n for n in parts if n.startswith("Jersey_")]
        for f,frame in enumerate(frames):
            matrices=np.array([frame[n] for n in names]).reshape(-1,3,4)
            trees={}
            for name in ["body","Cotton_ecru","Charcoal_twill","Sole_bone"]+outer_layers:
                v,j,w,t,e,l,raw=parts[name]
                p=np.einsum("nk,nkij,nj->ni",w,matrices[j],v)
                assert np.isfinite(p).all()
                if name=="Sole_bone":
                    ground.append(float(p[:,1].min()+motion["offsets"][clip][f]))
                    continue
                trees[name]=surface(p,skin_tri if name=="body" else t)
                if name in outer_layers or name=="Charcoal_twill":
                    peak[name]=max(peak.get(name,0.),float((np.linalg.norm(p[e[:,0]]-p[e[:,1]],axis=1)/l).max()))
            for outer in outer_layers:
                for key,inner in (("skin","body"),("tee","Cotton_ecru"),("pants","Charcoal_twill")):
                    overlap=trees[outer].overlap(trees[inner])
                    if overlap and hits[key]==0:
                        rows=parts[outer][3][[pair[0] for pair in overlap]]
                        print("FIRST_INTERSECTION",person,clip,f,outer,inner,parts[outer][6][rows].mean(axis=(0,1)).tolist())
                    hits[key]+=len(overlap)
        result["clips"][clip]={"frames":len(frames),"pairs":hits,"max_edge":peak,"sole_m":[min(ground),max(ground)]}
    (folder/"audit.json").write_text(json.dumps(result,indent=2)+"\n")
    print("CAST_AUDIT",person,json.dumps(result),flush=True)
    return all(sum(c["pairs"].values())==0 and max(c["max_edge"].values())<3.5 and max(map(abs,c["sole_m"]))<.004 for c in result["clips"].values())


if __name__=="__main__":
    outcomes=[audit(k,v) for k,v in json.loads(RECIPES.read_text()).items()]
    if not all(outcomes): raise RuntimeError("Clothing surface audit failed")
