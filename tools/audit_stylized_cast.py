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


def audit(person, cfg, output=None):
    female=cfg["base"]=="female"
    folder = (output or (ROOT/"build/wave9b-lin-lan" if female else OUTPUT))/person
    office_batch=person in ("a_cheng","fang_zong","zhao_zong","xu_jie")
    path=folder/(person+".glb") if "--candidate" in sys.argv else ROOT/f"assets/characters/cast/{person}.glb"
    scene = Gltf(path)
    original = Gltf(folder/"cut.glb")
    motion = json.loads((folder/"motion.json").read_text())
    assert hashlib.sha256(path.read_bytes()).hexdigest()==motion["sha256"]
    skin = scene.doc["skins"][0]
    ref = Gltf(ROOT/cfg["rig_source"]["path"] if female else CAST)
    original_skin = ref.doc["skins"][0]
    assert skin["joints"]==original_skin["joints"]
    scale = cfg["height"]/1.78*np.array([cfg["width"],1,1])
    if female: scale=cfg["height"]/1.64*np.array([cfg["width"],1,1])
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
    if female or office_batch: assert abs(ratio-6.50)<.005
    # Include every skin triangle, including the tucked neck and wrist margins.
    if cfg.get("complete_body"):
        assert raw[:,1].min()<.035 and raw[:,1].max()>1.7, "Expected full CC0 skin from toes to scalp"
    skin_tri=t
    result={"sha256":motion["sha256"],"height_m":height,"head_units":ratio,"palm_error_m":motion.get("palm_error_m",motion.get("terminal_palm_m")),"clips":{}}
    if "terminal_palm_m" in motion: result["terminal_palm_m"]=motion["terminal_palm_m"]
    assert set(motion["motions"])==({"idle","walk","run","sit","work"} if female or office_batch else {"idle","walk","sit","terminal_work"})
    for clip,frames in motion["motions"].items():
        assert len(frames)==(20 if female or office_batch else 25)
        pairs=[("skin","body"),("skirt" if female else "pants","Charcoal_twill")]
        if "Cotton_ecru" in parts: pairs.append(("tee","Cotton_ecru"))
        hits={key:0 for key,_ in pairs}
        shoe_parts=[s for s in parts if s.startswith(("Sole_","Sneaker_","Foxing_","Flat_cotton"))] if female or office_batch else []
        if office_batch: hits["shoe_outer"]=0
        if female: hits.update(skirt_skin=0,shoe_skin=0)
        if office_batch and female: hits["shoe_skirt"]=0
        if office_batch and not female: hits.update(tee_skin=0,pants_skin=0,shoe_skin=0,shoe_pants=0,tee_pants=0)
        socks=[s for s in parts if s.startswith("Dress sock_")]
        if cfg.get("complete_body"):
            assert socks, "Expected commuter socks over both complete feet"
            hits.update(sock_skin=0,sock_shoe=0,sock_pants=0)
        peak={}
        ground=[]
        outer_layers=["Oxford_blue_grey","Oxford_reverse"]+[n for n in parts if n.startswith("Jersey_")]
        for f,frame in enumerate(frames):
            matrices=np.array([frame[n] for n in names]).reshape(-1,3,4)
            trees={}
            for name in [n for _,n in pairs]+(shoe_parts if shoe_parts else ["Sole_bone"])+outer_layers+socks:
                v,j,w,t,e,l,raw=parts[name]
                p=np.einsum("nk,nkij,nj->ni",w,matrices[j],v)
                assert np.isfinite(p).all()
                if name=="Sole_bone":
                    ground.append(float(p[:,1].min()+motion["offsets"][clip][f]))
                    if not shoe_parts: continue
                trees[name]=surface(p,skin_tri if name=="body" else t)
                if female and name=="body":
                    low=np.max(raw[e,1],axis=1)<.47
                    ratios=np.linalg.norm(p[e[low,0]]-p[e[low,1]],axis=1)/l[low]
                    peak["ankle_skin"]=max(peak.get("ankle_skin",0.),float(ratios.max()))
                if name in outer_layers or name=="Charcoal_twill" or office_batch and (name in socks or name in shoe_parts or name=="Cotton_ecru"):
                    peak[name]=max(peak.get(name,0.),float((np.linalg.norm(p[e[:,0]]-p[e[:,1]],axis=1)/l).max()))
            for sock in socks:
                hits["sock_skin"]+=len(trees[sock].overlap(trees["body"]))
                hits["sock_pants"]+=len(trees[sock].overlap(trees["Charcoal_twill"]))
                hits["sock_shoe"]+=sum(len(trees[sock].overlap(trees[s])) for s in shoe_parts)
            if female:
                collisions=trees["Charcoal_twill"].overlap(trees["body"])
                if collisions and not hits["skirt_skin"]:
                    idx=parts["body"][3][[pair[1] for pair in collisions]]
                    print("SKIRT_SKIN",clip,f,parts["body"][0][idx].mean(axis=(0,1)).tolist())
                hits["skirt_skin"]+=len(collisions)
            if office_batch and not female:
                for key,first,second in [("tee_skin","Cotton_ecru","body"),("pants_skin","Charcoal_twill","body"),("tee_pants","Cotton_ecru","Charcoal_twill")]:
                    overlap=trees[first].overlap(trees[second])
                    if overlap and not hits[key]:
                        rows=parts[first][3][[a for a,_ in overlap]]
                        print("LAYER_CONTACT",person,clip,f,key,parts[first][6][rows].mean(axis=(0,1)).tolist())
                    hits[key]+=len(overlap)
            if shoe_parts:
                for shoe in shoe_parts:
                    if office_batch:
                        for layer in outer_layers+(["Cotton_ecru"] if not female else []):
                            hits["shoe_outer"]+=len(trees[shoe].overlap(trees[layer]))
                        if female: hits["shoe_skirt"]+=len(trees[shoe].overlap(trees["Charcoal_twill"]))
                    if not female:
                        seam=trees[shoe].overlap(trees["Charcoal_twill"])
                        if seam and not hits["shoe_pants"]: print("SHOE_HEM",person,clip,f,shoe)
                        hits["shoe_pants"]+=len(seam)
                    shoe_hits=trees[shoe].overlap(trees["body"])
                    if shoe_hits and not hits["shoe_skin"]:
                        contact=parts["body"][3][[b for _,b in shoe_hits]]
                        print("SHOE_SKIN",clip,f,shoe,parts["body"][0][contact].mean(axis=(0,1)).tolist())
                    hits["shoe_skin"]+=len(shoe_hits)
            for outer in outer_layers:
                for key,inner in pairs:
                    overlap=trees[outer].overlap(trees[inner])
                    if overlap and hits[key]==0:
                        rows=parts[outer][3][[pair[0] for pair in overlap]]
                        print("FIRST_INTERSECTION",person,clip,f,outer,inner,parts[outer][6][rows].mean(axis=(0,1)).tolist())
                    hits[key]+=len(overlap)
        result["clips"][clip]={"frames":len(frames),"pairs":hits,"max_edge":peak,"sole_m":[min(ground),max(ground)]}
    (folder/"audit.json").write_text(json.dumps(result,indent=2)+"\n")
    print("CAST_AUDIT",person,json.dumps(result),flush=True)
    # Running has a flight phase. Check penetration and an actual planted sample.
    return all(sum(c["pairs"].values())==0 and max(c["max_edge"].values())<(4. if clip=="run" else 3.5) and c["sole_m"][0]>-.004 and (abs(c["sole_m"][0]) if clip=="run" else max(map(abs,c["sole_m"])))<.004 for clip,c in result["clips"].items())


if __name__=="__main__":
    import argparse
    recipes=json.loads(RECIPES.read_text())
    parser=argparse.ArgumentParser()
    parser.add_argument("--cast",choices=recipes)
    parser.add_argument("--output",type=Path)
    parser.add_argument("--candidate",action="store_true")
    args=parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    people=[args.cast] if args.cast else [key for key,cfg in recipes.items() if cfg["base"]=="male" and key in ("xiao_xia","zhou_gong","a_le")]
    outcomes=[audit(key,recipes[key],args.output) for key in people]
    if not all(outcomes): raise RuntimeError("Clothing surface audit failed")
