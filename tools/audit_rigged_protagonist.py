"""Run in Blender after the Godot motion review. Replay real skin matrices on shipped GLB vertices."""
from pathlib import Path
import hashlib
import json
import sys
import numpy as np
from mathutils.bvhtree import BVHTree

sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_rigged_protagonist import Gltf, OUT, STATIC, CAST

def eye_coverage(scene,parts,crown,chin):
    skin=parts["body"]
    eyes=next(part for name,part in parts.items() if name.startswith("Eyes"))
    eye=BVHTree.FromPolygons(eyes[0][:,:3].tolist(),eyes[3].tolist(),all_triangles=True)
    mesh=scene.doc["meshes"][0]
    key=mesh["extras"]["targetNames"].index("blink")
    delta=scene.array(mesh["primitives"][0]["targets"][key]["POSITION"])
    scale=(1.78/6.5)/(crown-chin)
    radius=.33*.041*scale
    center=1.78+(1.62745-crown)*scale
    results={}
    for blink in [0,1]:
        face=BVHTree.FromPolygons((skin[0][:,:3]+blink*delta).tolist(),skin[3].tolist(),all_triangles=True)
        for side in [-1,1]:
            hits=[]
            for i,height in enumerate(np.linspace(center+radius,center-radius,601)):
                origin=(side*.043*scale,height,.5)
                a=eye.ray_cast(origin,(0,0,-1),1)[0]
                b=face.ray_cast(origin,(0,0,-1),1)[0]
                if a and (not b or a.z>b.z):hits.append(i)
            results[f"{side}/{blink}"]=dict(visible_samples=len(hits),upper_percent=round(min(hits)/6,2) if hits else None)
    return results


def audit():
    path=OUT/"protagonist_semi_stylized_rigged.glb"
    scene=Gltf(path)
    motion=json.loads((OUT/"motion_samples.json").read_text())
    review=json.loads((OUT/"godot_review.json").read_text())
    assert review["sha256"]==hashlib.sha256(path.read_bytes()).hexdigest() and review["failures"]==0
    live_path=OUT.parents[1]/"wave7-live-protagonist"/"live-motion.json"
    live=None
    if "--live" in sys.argv:
        live=json.loads(live_path.read_text())
        assert live["sha256"]==review["sha256"]
        motion=live["motions"]
        assert set(motion)=={"sit","work","walk","idle"} and all(len(v)==25 for v in motion.values())
    original=Gltf(STATIC)
    source=Gltf(CAST)
    skin=scene.doc["skins"][0]
    source_skin=source.doc["skins"][0]
    assert skin["joints"]==source_skin["joints"]
    assert all(scene.doc["nodes"][i]==source.doc["nodes"][i] for i in skin["joints"])
    assert np.array_equal(scene.array(skin["inverseBindMatrices"]),source.array(source_skin["inverseBindMatrices"]))
    names=[scene.doc["nodes"][i]["name"] for i in skin["joints"]]
    names[names.index("tongue01")]="tongue01_2"
    parts={}
    weighted=set()
    for i,node in enumerate(scene.doc["meshes"]):
        pr=node["primitives"][0]
        a=pr["attributes"]
        v,j,w=[scene.array(a[k]) for k in ("POSITION","JOINTS_0","WEIGHTS_0")]
        assert w.shape==(len(v),4) and np.all(w>=0) and np.max(abs(w.sum(1)-1))<2e-6
        assert np.isfinite(v).all() and np.isfinite(scene.array(a["NORMAL"])).all()
        weighted.update(j[w>1e-5].tolist())
        raw=original.array(original.doc["meshes"][i]["primitives"][0]["attributes"]["POSITION"]) if i<len(original.doc["meshes"]) else v
        t=scene.array(pr["indices"]).reshape(-1,3)
        e=np.concatenate([t[:,[0,1]],t[:,[1,2]],t[:,[2,0]]])
        e=np.unique(np.sort(e,axis=1),axis=0)
        lengths=np.linalg.norm(v[e[:,0]]-v[e[:,1]],axis=1)
        valid=lengths>.001
        parts[node["name"]]=(np.column_stack([v,np.ones(len(v))]),j,w,t,e[valid],lengths[valid],raw)
    assert all(im.get("mimeType")=="image/png" and "bufferView" in im for im in scene.doc["images"])
    # Validate the actual rest silhouette and matched head landmarks in both geometries.
    v,j,w,t,e,l,raw=parts["body"]
    chin=(abs(raw[:,0])<.025)&(raw[:,2]>.089)&(raw[:,1]>1.4)
    crown=max(a[0][:,1].max() for a in parts.values())
    floor=min(a[0][:,1].min() for a in parts.values())
    height=float(crown-floor)
    ratio=height/(crown-v[chin,1].min())
    assert abs(height-1.78)<.002 and 6.4<=ratio<=6.6
    res={"glb_sha256":review['sha256'],"height_m":height,"head_units":float(ratio),"weighted_joints":len(weighted),
         "max_influences":4,"image_count":len(scene.doc["images"]),"frames_per_clip":{},"clips":{}}
    build=json.loads((OUT/'build.json').read_text())
    res['iris']=eye_coverage(scene,parts,build['crown_source'],build['chin_source'])
    watched=["Oxford_blue_grey","Oxford_reverse","Charcoal_twill","Sole_bone","body","Cotton_ecru"]
    for clip,frames in motion.items():
        stretch={}; pant_hits=0;skin_hits=0;tee_hits=0;frames_skin=0;frames_tee=0;sole_min=[];worst={}
        for f,frame in enumerate(frames):
            transforms=np.array([frame[n] for n in names]).reshape(-1,3,4)
            pos={}
            for name in watched:
                v,j,w,t,e,l,raw=parts[name]
                p=np.einsum("nk,nkij,nj->ni",w,transforms[j],v)
                assert np.isfinite(p).all()
                pos[name]=p
                if name.startswith("Oxford") or name=="Charcoal_twill":
                    factors=np.linalg.norm(p[e[:,0]]-p[e[:,1]],axis=1)/l
                    k=int(np.argmax(factors))
                    if factors[k]>stretch.get(name,0):
                        stretch[name]=float(factors[k])
                        worst[name]=[f,raw[e[k,0]].tolist()]
            offset=review["seated_offset_m"]+review["chair"]["lift_m"] if clip in ("sit","work") else 0.
            if live: offset=live["offsets"][clip][f]
            sole_min.append(float(pos["Sole_bone"][:,1].min()+offset))
            # Proper exposed skin only. The adjoining hidden rim under the cuff and collar is intentional.
            name="body";tri=parts[name][3];raw=parts[name][6]
            exposed=((raw[:,1]<.972)|(raw[:,1]>1.473))
            skin_tri=tri[np.all(exposed[tri],axis=1)]
            skin_tree=BVHTree.FromPolygons(pos[name].tolist(),skin_tri.tolist(),all_triangles=True)
            shirt=BVHTree.FromPolygons(pos["Oxford_blue_grey"].tolist(),parts["Oxford_blue_grey"][3].tolist(),all_triangles=True)
            tee=BVHTree.FromPolygons(pos["Cotton_ecru"].tolist(),parts["Cotton_ecru"][3].tolist(),all_triangles=True)
            pants=BVHTree.FromPolygons(pos["Charcoal_twill"].tolist(),parts["Charcoal_twill"][3].tolist(),all_triangles=True)
            pant_hits+=len(shirt.overlap(pants))
            skin_count=len(shirt.overlap(skin_tree))
            tee_count=len(shirt.overlap(tee))
            skin_hits+=skin_count;tee_hits+=tee_count;frames_skin+=bool(skin_count);frames_tee+=bool(tee_count)
        res["frames_per_clip"][clip]=len(frames)
        res["clips"][clip]=dict(max_edge_ratio=stretch,worst_source=worst,ground_range_m=[min(sole_min),max(sole_min)],
            pants_shirt_pairs=pant_hits,exposed_skin_shirt_pairs=skin_hits,exposed_skin_frames=frames_skin,tee_shirt_pairs=tee_hits,tee_shirt_frames=frames_tee)
    (live_path.with_name("live-deformation.json") if live else OUT/"deformation.json").write_text(json.dumps(res,indent=2)+"\n")
    print("RIGGED_SURFACE_AUDIT",json.dumps(res))
    assert all(max(abs(y) for y in data["ground_range_m"])<.004 for data in res["clips"].values())
    for data in res["clips"].values():
        assert data["exposed_skin_shirt_pairs"]==data["tee_shirt_pairs"]==data["pants_shirt_pairs"]==0
        assert max(data["max_edge_ratio"].values())<3.5
    for side in (-1,1):
        assert 15<=res["iris"][f"{side}/0"]["upper_percent"]<=20
        assert res["iris"][f"{side}/1"]["visible_samples"]==0
    return res

if __name__=="__main__": audit()
