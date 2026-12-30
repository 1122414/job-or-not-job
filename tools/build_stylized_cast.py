"""Build a fitted runtime cast from the CC0 collection and archived Wave 7 weight field.
Blender 4.5.9 -b -t 3 --disable-autoexec --python-exit-code 1 --python tools/build_stylized_cast.py -- --cast xiao_xia
"""
import argparse
import fcntl
import hashlib
import os
import json
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_stylized_protagonist as atelier
import build_rigged_protagonist as rig

ROOT = atelier.ROOT
OUTPUT = ROOT/"build/wave9a-core-male-cast"
RECIPES = ROOT/"production/characters/stylized-cast.json"
BASES = {"male": ("Body Male - Stylized","GEO-body_male_stylized"),
         "female": ("Body Female - Stylized","GEO-body_female_stylized")}



def dress_socks():
    # Open knit tubes overlap the inside of the shoe throat and trouser hem.
    # Their lower opening lies above the instep, while the entire CC0 foot remains inside the shoe.
    textile=atelier.material("Dress sock | charcoal knit",(55,51,49),.94)
    for sign in [-1,1]:
        rows=[]
        for h,rx,ry in [(.078,.039,.039),(.081,.042,.041),(.096,.045,.044),(.126,.044,.042),
                        (.164,.046,.044),(.207,.048,.047),(.234,.050,.048),(.237,.05,.048)]:
            rows.append([(sign*.102+rx*np.sin(a),.002+ry*np.cos(a),h)
                         for a in np.linspace(0,2*np.pi,40,endpoint=False)])
        atelier.grid("Ribbed commuter sock",rows,textile,True,2,.0007)

def spectacles():
    metal=atelier.material("Spectacles | graphite titanium",(65,58,52),.32)
    metal.node_tree.nodes.get("Principled BSDF").inputs["Metallic"].default_value=.68
    # Frames follow the brow plane; temples recede to the top of the ear.
    for side in [-1,1]:
        frame=[]
        for a in np.linspace(0,2*np.pi,81):
            c,s=np.cos(a),np.sin(a)
            x=side*(.047+.041*np.sign(c)*abs(c)**.78)
            z=1.628+.024*np.sign(s)*abs(s)**.83
            y=-.159+.037*(abs(x)/.09)**2
            frame.append((x,y,z))
        atelier.piping("Optical rim "+str(side),frame,.0022,metal)
        temple=[(side*x,y,z) for x,y,z in [(.087,-.124,1.638),(.098,-.084,1.64),(.102,-.037,1.646),(.103,.005,1.647),(.101,.027,1.63)]]
        atelier.piping("Temple "+str(side),temple,.0025,metal)
    atelier.piping("Bridge",[(x,-.158,1.635+.004*(1-(x/.008)**2)) for x in np.linspace(-.008,.008,13)],.002,metal)


def static_model(cfg,folder):
    female=cfg["base"]=="female"
    atelier.parts.clear()
    atelier.OUT=folder
    group,body,eyes=atelier.source_objects(atelier.BUNDLE,*BASES[cfg["base"]])
    center=sum((body.matrix_world@Vector(body.bound_box[i])).x for i in (0,6))/2
    atelier.make_materials(cfg)
    if female:
        import stylized_female as pattern
        pattern.prepare_source(body,eyes,center)
        center=0.
    head=atelier.head_and_hands(body,center,female,cfg.get("complete_body",False))
    atelier.eyes(eyes,center,head,cfg.get("brow_mass",1.))
    atelier.haircut(head,cfg["hair"])
    atelier.oxford(head,cfg["style"],cfg.get("complete_body",False))
    if female:
        pattern.ponytail(head,cfg.get("gather","tail"))
        pattern.lower_body()
    else:
        atelier.trousers()
        if cfg.get("complete_body"):
            from stylized_female import loafers
            dress_socks()
            loafers(commuter=True,formal=cfg.get("formal_shoes",False))
        else:
            for side in [-1,1]: atelier.sneakers(side,formal=cfg.get("formal_shoes",cfg["style"]=="field"))
    if cfg.get("glasses"): spectacles()
    for obj in list(group.all_objects): bpy.data.objects.remove(obj,do_unlink=True)
    bpy.data.collections.remove(group)
    for obj in atelier.parts: atelier.fabric_uv(obj)
    deps=bpy.context.evaluated_depsgraph_get()
    heights=[(obj.matrix_world@v.co).z for obj in atelier.parts for v in obj.evaluated_get(deps).data.vertices]
    root=bpy.data.objects.new("Tailoring reference",None)
    bpy.context.scene.collection.objects.link(root)
    scale=1. if female else 1.78/(max(heights)-min(heights))
    root.scale=(scale,)*3
    root.location.z=0. if female else -min(heights)*scale
    for obj in atelier.parts: obj.parent=root
    bpy.context.view_layer.update()
    path=folder/"cut.glb"
    atelier.export_preview(path)
    return path


def fit(points,cfg,skin=False):
    x,y,z=points.T
    shape=points.astype(float).copy()
    jaw=np.exp(-((y-1.544)/.035)**2)
    cheek=np.exp(-((y-1.598)/.032)**2)
    facial=rig.smooth(1.501,1.532,y)
    shape[:,0]*=1+facial*(cfg["jaw"]*jaw+cfg["cheek"]*cheek)
    if "face_length" in cfg:
        shape[:,1]+=cfg["face_length"]*(y-1.61)*np.exp(-((y-1.61)/.075)**4)
    front=rig.smooth(.075,.12,z)
    shape[:,2]+=cfg["nose"]*np.exp(-(x/.025)**2-((y-1.595)/.032)**2)*front
    shape[:,1]+=cfg["brow"]*(1.4-abs(x)/.063)*np.exp(-((y-1.652)/.012)**2)*front
    if skin:
        # The CC0 neck continues below the shirt. Taper that short seam allowance
        # into the neck opening while leaving the chin, face and hands untouched.
        neck=rig.smooth(1.31,1.41,y)*(1-rig.smooth(1.491,1.528,y))
        shape[:,0]*=1-(.17 if cfg["base"]=="female" else .23)*neck
        shape[:,2]-=(z-.002)*(.19 if cfg["base"]=="female" else .28)*neck
    return shape*np.array([cfg["width"],1,1])*(cfg["height"]/1.78)



def cloth_normals(model,pr,p,original):
    """Smooth the final sleeve shape across UV splits, retaining collar and hem normals."""
    idx=pr["attributes"]["NORMAL"]
    n=model.array(idx)
    tri=model.array(pr["indices"]).reshape(-1,3)
    unique,inv=np.unique(np.round(p,6),axis=0,return_inverse=True)
    face=np.cross(p[tri[:,1]]-p[tri[:,0]],p[tri[:,2]]-p[tri[:,0]])
    sums=np.zeros_like(unique)
    for i in range(3): np.add.at(sums,inv[tri[:,i]],face)
    normal=sums[inv]
    normal/=np.maximum(1e-10,np.linalg.norm(normal,axis=1,keepdims=True))
    normal*=np.where((normal*n).sum(1)>=0,1.,-1.)[:,None]
    x,y,_=original.T
    w=rig.smooth(.1,.17,abs(x))*rig.smooth(1.12,1.20,y)*(1-rig.smooth(1.39,1.44,y))
    n=rig.mix(n,normal,.78*w)
    rig.replace_vec(model,idx,n/np.maximum(1e-10,np.linalg.norm(n,axis=1,keepdims=True)))


def finish(model,cfg,path):
    doc=model.doc
    # Transform both neutral and expressive surfaces; inverse-transpose normals
    # preserve the cheek and brow shading after the non-uniform facial fit.
    for m in doc["meshes"]:
        pr=m["primitives"][0]
        a=pr["attributes"]; v=model.array(a["POSITION"]).astype(float)
        skin_mesh=m["name"]=="body"
        p=fit(v,cfg,skin_mesh)
        jac=np.stack([(fit(v+axis*1e-5,cfg,skin_mesh)-p)/1e-5 for axis in np.eye(3)],axis=2)
        n=np.linalg.solve(jac.transpose(0,2,1),model.array(a["NORMAL"])[:,:,None])[:,:,0]
        rig.replace_vec(model,a["NORMAL"],n/np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-10))
        for target in pr.get("targets",[]):
            i=target["POSITION"];rig.replace_vec(model,i,fit(v+model.array(i),cfg,skin_mesh)-p)
        if skin_mesh and cfg["base"]=="female":
            # Measure sleeve-cap ease in final character metres, after neck and shoulder fitting.
            cut=rig.Gltf(path.parent/"cut.glb")
            pattern=cut.array(cut.doc["meshes"][0]["primitives"][0]["attributes"]["POSITION"])
            x,y,_=pattern.T
            cap=rig.smooth(1.16,1.245,y)*(1-rig.smooth(1.322,1.397,y))*rig.smooth(.083,.147,abs(x))
            p[:,0]+=.008*np.sign(x)*cap*(cfg["height"]/1.64)*cfg["width"]
            p[:,1]+=.018*cap*(cfg["height"]/1.64)

        if m["name"]=="Oxford_blue_grey" and (cfg.get("complete_body") or cfg.get("gather")=="bun"):
            ax,h,depth=v.T
            cap=rig.smooth(.115,.165,abs(ax))*(1-rig.smooth(.33,.41,abs(ax)))*rig.smooth(1.12,1.22,h)*(1-rig.smooth(1.38,1.44,h))
            p[:,2]+=(.60 if cfg.get("complete_body") else .33)*depth*cap
        if cfg.get("complete_body") and m["name"].startswith(("Oxford","Jersey","Metal","Smoky")):
            hem=(1-rig.smooth(.94,1.10,v[:,1]))*(1-rig.smooth(.21,.26,abs(v[:,0])))
            p[:,1]+=.075*hem
            p[:,2]+=v[:,2]*.15*hem
        if cfg.get("complete_body"):
            x,y,z=v.T
            if skin_mesh:
                neck=rig.smooth(1.34,1.397,y)*(1-rig.smooth(1.461,1.51,y))*(1-rig.smooth(.11,.18,abs(x)))
                p[:,2]-=(z+.014)*.38*neck
                p[:,0]*=1-.20*neck
            if m["name"]=="Cotton_ecru":
                tuck=1-rig.smooth(.988,1.08,y)
                p[:,0]*=1-.19*tuck
                p[:,2]*=1-.30*tuck

        if m["name"]=="Oxford_blue_grey" and (cfg.get("complete_body") or cfg.get("gather")=="bun"):
            cloth_normals(model,pr,p,v)
        rig.replace_vec(model,a["POSITION"],p)
    scale=cfg["height"]/1.78*np.array([cfg["width"],1,1])
    skin=doc["skins"][0]
    for i in skin["joints"]:
        node=doc["nodes"][i]
        node["translation"]=(np.array(node["translation"])*scale).tolist()
    ib=skin["inverseBindMatrices"]
    matrices=model.array(ib); matrices[:,12:15]*=scale
    if cfg["base"]=="female":
        ref=rig.Gltf(ROOT/cfg["rig_source"]["path"])
        original=ref.doc["skins"][0]
        for i in skin["joints"]: doc["nodes"][i]["translation"]=ref.doc["nodes"][i]["translation"]
        matrices=ref.array(original["inverseBindMatrices"])
        if cfg["height"]!=1.64 or cfg["width"]!=1.:
            ratio=(cfg["height"]/1.64)*np.array([cfg["width"],1,1])
            for i in skin["joints"]:
                doc["nodes"][i]["translation"]=(np.array(doc["nodes"][i]["translation"])*ratio).tolist()
            matrices[:,12:15]*=ratio
    rig.replace_vec(model,ib,matrices)
    for m in doc["materials"]:
        name=m["name"];p=m["pbrMetallicRoughness"]
        if name.startswith("Hair"):
            shade={"root":.90,"espresso":1.05,"umber":1.11,"shadow":.95}[name.split(" | ")[1]]
            p["baseColorFactor"]=atelier.rgb(np.array(cfg["hair_rgb"])*shade)
        elif name.startswith("Skin"): p["baseColorFactor"]=[*cfg["skin"],1];p["baseColorFactor"][0]=min(1,p["baseColorFactor"][0])
        elif name.startswith(("Sneaker","Flat cotton","Foxing","Sole")):
            color=cfg["shoe"] if name.startswith("Sneaker | chalk") else cfg["trim"]
            p["baseColorFactor"]=atelier.rgb(color)
            if cfg["style"]=="field": p["roughnessFactor"]=.44
    model.write(path)


def install(person, recipe, model, path):
    """Promote a fitted GLB and its packed images; keep existing Godot resource UIDs."""
    if person=="protagonist":
        raise ValueError("Protagonist has an independent build contract")
    target = ROOT/"assets/characters/cast"
    manifest = target/"provenance.json"
    # A batch may build in parallel directories. Serialize promotion of the shared manifest.
    directory = os.open(target, os.O_RDONLY)
    try:
        fcntl.flock(directory, fcntl.LOCK_EX)
        records = json.loads(manifest.read_text())
        source = records["stylized_source"]
        digest = lambda file: hashlib.sha256(file.read_bytes()).hexdigest()
        if digest(atelier.BUNDLE)!=source["source_blend_sha256"] or digest(rig.CAST)!=source["rig_source"]["sha256"]:
            raise ValueError("CC0 source mesh or rig differs from the approved reference")
        ref=recipe.get("rig_source",source["rig_source"])
        if digest(ROOT/ref["path"])!=ref["sha256"]: raise ValueError("Changed fitting reference")
        doc = model.doc
        images = [im["name"] for im in doc["images"]]
        record = dict(id=person,sha256=digest(path),bytes=path.stat().st_size,bones=len(doc["skins"][0]["joints"]),
                      triangles=sum(doc["accessors"][p["indices"]]["count"]//3 for m in doc["meshes"] for p in m["primitives"]),
                      materials=len(doc["materials"]),expressions=doc["meshes"][0]["extras"]["targetNames"],
                      height_m=recipe["height"],textures=images,source=source["source"].replace("Male","Female") if recipe["base"]=="female" else source["source"],license=source["license"],
                      source_blend_sha256=source["source_blend_sha256"],static_glb_sha256=digest(path.parent/"cut.glb"),
                      rig_source=ref,
                      recipe_file=str(RECIPES.relative_to(ROOT)),recipe_id=person,
                      build_scripts=["tools/build_stylized_cast.py",*(["tools/stylized_female.py"] if recipe["base"]=="female" or recipe.get("complete_body") else []),*source["build_scripts"]])
        updates = {target/path.name:path.read_bytes()}
        for im in doc["images"]:
            if im["mimeType"]!="image/png": raise ValueError(im["name"])
            view = doc["bufferViews"][im["bufferView"]]
            offset = view.get("byteOffset",0)
            updates[target/f"{person}_{im['name']}.png"] = model.bin[offset:offset+view["byteLength"]]
        for dest in list(updates):
            settings=Path(str(dest)+".import")
            if not settings.exists():
                # Only the original cast uses these shared import settings. The
                # graduate has its own material maps and compression policy.
                peers = sorted(target.glob(f"*{dest.suffix}.import"))
                template = next(f for f in peers if not f.name.startswith("protagonist.")).read_text()
                importer, kind=("scene","PackedScene") if dest.suffix==".glb" else ("texture","CompressedTexture2D")
                updates[settings]=(f'[remap]\nimporter="{importer}"\ntype="{kind}"\n\n[params]\n'+template.split("[params]\n",1)[1]).encode()
        records["stylized_recipes_sha256"]=digest(RECIPES)
        others = records["characters"]
        index = next((i for i,r in enumerate(others) if r["id"]==person),len(others))
        others[index:index+1]=[record]
        updates[manifest]=(json.dumps(records,ensure_ascii=False,indent=2)+"\n").encode()
        for dest, data in updates.items():
            if dest.exists() and dest.read_bytes()==data: continue
            pending=dest.with_suffix(dest.suffix+".pending")
            pending.write_bytes(data)
            pending.replace(dest)
    finally:
        os.close(directory)


def main():
    args=argparse.ArgumentParser()
    args.add_argument("--cast",choices=json.loads(RECIPES.read_text()),required=True)
    args.add_argument("--output",type=Path)
    args.add_argument("--install",action="store_true",help="Update the runtime GLB, extracted PNGs and provenance")
    cfg=args.parse_args(sys.argv[sys.argv.index("--")+1:])
    recipe=json.loads(RECIPES.read_text())[cfg.cast]
    default_output=ROOT/"build/wave9b-lin-lan" if recipe["base"]=="female" else OUTPUT
    if cfg.cast in ("a_cheng","fang_zong","zhao_zong","xu_jie"): default_output=ROOT/"build/wave10-full-office-cast"
    folder=(cfg.output or default_output)/cfg.cast
    folder.mkdir(parents=True,exist_ok=True)
    static=static_model(recipe,folder)
    dest=folder/(cfg.cast+".glb")
    model=rig.bind(static,dest,reference=ROOT/recipe["rig_source"]["path"],reference_scale=1.78/1.64) if recipe["base"]=="female" else rig.bind(static,dest,complete_male=recipe.get("complete_body",False))
    finish(model,recipe,dest)
    if cfg.install: install(cfg.cast,recipe,model,dest)
    print("CAST_BUILD",cfg.cast,dest.stat().st_size,hashlib.sha256(dest.read_bytes()).hexdigest())


if __name__=="__main__": main()
