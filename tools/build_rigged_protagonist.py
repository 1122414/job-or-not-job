"""Blender 4.5.9 -b --python-exit-code 1 --python tools/build_rigged_protagonist.py
Read the approved Wave 2 geometry and the archived rig and weight fields. Emit a self-contained
candidate and an editable Blender import. Geometry math is in glTF metres/Y-up.
"""
import hashlib
import json
import struct
from pathlib import Path

import bpy
import numpy as np
from mathutils.kdtree import KDTree

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build/protagonist-semi-stylized/rigged"
STATIC = OUT.parent / "protagonist_semi_stylized.glb"
CAST = ROOT / "production/characters/cc0-2026-09-29/protagonist-weight-reference.bin"
DT = {5126:"<f4", 5125:"<u4", 5123:"<u2", 5121:"u1"}
WIDTH = {"VEC3":3,"VEC4":4,"SCALAR":1,"MAT4":16,"VEC2":2}


class Gltf:
    def __init__(self, path):
        raw = path.read_bytes()
        size = struct.unpack_from("<I", raw, 12)[0]
        self.doc = json.loads(raw[20:20+size])
        self.bin = bytearray(raw[28+size:])

    def array(self, index):
        a = self.doc["accessors"][index]
        v = self.doc["bufferViews"][a["bufferView"]]
        assert "byteStride" not in v
        n = WIDTH[a["type"]]
        return np.frombuffer(self.bin, DT[a["componentType"]], a["count"]*n,
                             v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,n).copy()

    def add(self, array, component, shape, **extra):
        array = np.asarray(array, dtype=DT[component]).reshape(-1, WIDTH[shape])
        self.bin.extend(bytes((-len(self.bin))%4))
        views = self.doc["bufferViews"]
        views.append(dict(buffer=0, byteOffset=len(self.bin), byteLength=array.nbytes))
        self.bin.extend(array.tobytes())
        acc = dict(bufferView=len(views)-1, componentType=component, type=shape, count=len(array), **extra)
        if shape=="VEC3":
            acc.update(min=array.min(0).tolist(), max=array.max(0).tolist())
        self.doc["accessors"].append(acc)
        return len(self.doc["accessors"])-1

    def write(self, path):
        self.bin.extend(bytes((-len(self.bin))%4))
        self.doc["buffers"] = [dict(byteLength=len(self.bin))]
        meta = json.dumps(self.doc, separators=(",",":")).encode()
        meta += b" "*((-len(meta))%4)
        path.write_bytes(struct.pack("<4sII",b"glTF",2,28+len(meta)+len(self.bin))
                         +struct.pack("<I4s",len(meta),b"JSON")+meta
                         +struct.pack("<I4s",len(self.bin),b"BIN\0")+self.bin)


def smooth(a,b,x):
    t=np.clip((x-a)/(b-a),0,1)
    return t*t*(3-2*t)


def unit(v):
    return v/np.linalg.norm(v)


def frame(along, across):
    y=unit(along)
    z=unit(across-np.dot(across,y)*y)
    return np.array([np.cross(y,z),y,z]).T


def mix(a,b,w):
    return a+(b-a)*w[:,None]


def signed(x):
    return np.where(x>=0,1.,-1.)


sleeve_region=None


def classify_sleeves(points,tri):
    # Below both armholes the two sleeve tubes are disconnected from the shirt front.
    # Weld UV splits for connectivity only. Trims inherit their own component.
    xyz,inverse=np.unique(np.round(points,5),axis=0,return_inverse=True)
    graph=[[] for _ in xyz]
    for a,b,c in inverse[tri]:
        if max(xyz[a,1],xyz[b,1],xyz[c,1])>1.253: continue
        graph[a].extend((b,c));graph[b].extend((a,c));graph[c].extend((a,b))
    seen=set()
    region=np.zeros(len(xyz))
    for i,links in enumerate(graph):
        if i in seen or not links: continue
        stack=[i];seen.add(i);island=[]
        while stack:
            v=stack.pop();island.append(v)
            for n in graph[v]:
                if n not in seen: stack.append(n);seen.add(n)
        if np.median(abs(xyz[island,0]))>.225: region[island]=1
    return region[inverse]


def trouser_front(xyz):
    _,y,z=xyz.T
    return smooth(.015,.10,z)*smooth(.61,.74,y)*(1-smooth(.89,1.0,y))


def surface(p, name):
    x,y,z=p.T
    ax=np.abs(x)
    # Hair tip and anterior chin are measured landmarks of the approved mesh.
    head_scale=(1.78/6.5)/(CROWN-CHIN)
    jaw=np.exp(-((y-1.525)/.060)**2)*smooth(.018,.085,ax)
    nose=np.exp(-((y-1.581)/.018)**2-((ax-.021)/.013)**2)*smooth(.11,.15,z)
    head=np.column_stack([x*head_scale*(1-.052*jaw-.055*nose),
                          1.78+(y-CROWN)*head_scale,(z-.022)*head_scale+.035])
    if female_fit and name.startswith("Hair"): return head
    if name=="body":
        # Preserve the approved aperture after measuring the final, translated mesh.
        lid=np.exp(-((ax-.044)/.032)**4-((y-1.637)/.014)**2)*smooth(.083,.116,z)
        head[:,1]-=.00047*lid
    # Match knee, ankle and rest stance rather than scaling the entire rig.
    body=np.column_stack([x*(1-.06*smooth(1.18,1.44,y)),
                          np.interp(y,[FLOOR,.49,.80,.985,1.365,CHIN,CROWN],[0,.485,.80,.985,1.379,1.50615,1.78]),
                          z*.96])
    out=mix(body,head,smooth(1.388,CHIN,y))
    if female_fit and name=="Charcoal_twill":
        # The forward hem reaches the knee, with a curved rear walking vent.
        # Take the centre-front fullness out of the lap so it lies below the blouse when seated.
        result=p.copy()
        scale=1.64/1.78
        h,front=y*scale,z*scale
        hem=1-smooth(.46,.73,h)
        result[:,1]+=.074/scale*hem*smooth(.12,-.025,front)
        result[:,2]+=.035/scale*hem*smooth(.012,-.085,front)
        result[:,0]*=1-.095*smooth(.14,.23,abs(x))*smooth(.48,.62,h)*(1-smooth(.83,.96,h))
        result[:,2]-=.063/scale*smooth(.50,.675,h)*(1-smooth(.78,.94,h))*smooth(-.01,.143,front)
        return result
    if female_fit and name.startswith(("Belt","Smoky","Sneaker","Sole","Foxing")): return p.copy()
    if name.startswith(("Trouser","Belt","Buckle","Sneaker","Sole","Foxing","Flat cotton")) or name=="Charcoal_twill":
        spread=np.interp(y,[0,.09,.485,.805,.96],[.089,.087,.051,.01,0])
        out[:,0]+=spread*signed(x)*(1-smooth(.65,.775,y)*(1-smooth(0,.04,ax)))
        ease=smooth(.755,.864,y)*(1-.36*smooth(.928,.988,y))
        out[:,0]*=1-.092*ease
        out[:,2]*=1-.065*ease
        if name=="Charcoal_twill" or name.startswith("Trouser"):
            out[:,2]-=.017*trouser_front(p)
        return out
    if name=="Cotton_ecru":
        # Tuck the hidden side panels under the armhole and ease the neck binding inside the collar.
        tucked=smooth(.090,.147,ax)*np.exp(-((y-1.205)/.14)**2)
        out[:,0]*=1-.13*tucked
        out[:,2]*=1-.08*tucked
        neck_band=smooth(1.402,1.445,y)
        out[:,0]*=1-.065*neck_band
        out[:,1]-=.004*neck_band
    if name.startswith("Oxford"):
        hem=(1-smooth(.90,1.040,y))*smooth(.142,.199,ax)
        out[:,0]-=.014*hem*signed(x)
    if name not in ("body","Oxford_reverse","Oxford_blue_grey"):
        return out
    a=np.column_stack([ax,y,z])
    centers=np.array([[.190,1.37,.005],[.282,1.148,-.026],[.296,.910,-.005],[.262,.785,.017]])
    dest=np.array([B[k+".L"] for k in ("upperarm01","lowerarm01","wrist","finger3-1")])
    # Separate upper sleeve and forearm frames blend at the elbow, then into the palm.
    positioned=[]
    for i in range(3):
        direction=centers[i+1]-centers[i]
        target=dest[i+1]-dest[i]
        f=frame(direction,np.array([0.,0,1.]))
        across=B["finger2-1.L"]-B["finger5-1.L"] if i==2 else np.array([0.,0,1.])
        g=frame(target,across)
        local=np.einsum('ni,ij->nj',a-centers[i],f)
        local*=np.array([.82 if i==2 else .96,np.linalg.norm(target)/np.linalg.norm(direction),.86 if i==2 else .96])
        positioned.append(np.einsum('ni,ji->nj',local,g)+dest[i])
    arm=mix(positioned[1],positioned[0],smooth(1.091,1.224,y))
    arm=mix(positioned[2],arm,smooth(.874,.946,y))
    arm[:,0]*=signed(x)
    # Armhole joins the body continuously. The free forearm is a separate skin island.
    m=sleeve(ax,y)
    if name=="body": m=sleeve(ax,y) if female_fit else np.where(y<1.10,1.,0.)
    result=mix(out,arm,m)
    if female_fit and name=="body":
        result=mix(out,arm,m*np.maximum(smooth(.72,.775,y),smooth(.22,.25,ax)))
        result=mix(result,p,(1-smooth(.68,.77,y))*(1-smooth(.20,.24,ax)))
        inside=smooth(.51,.68,y)*(1-smooth(.96,1.05,y))*(1-smooth(.185,.22,ax))
        result[:,2]=result[:,2]*(1-.30*inside)-.016*inside
    return result


def sleeve(raw_x,height):
    # The wide shirttail must never inherit hand or arm weights.
    transition=smooth(1.17,1.32,height)
    field=smooth(.211-.017*transition,.228+.029*transition,raw_x)*(1-smooth(1.39,1.455,height))
    if sleeve_region is not None:
        blend=smooth(1.145,1.245,height)
        field=sleeve_region*(1-blend)+field*blend
    return field


def weights(p, src, name):
    """One continuous clothing field; hands sample the original four-weight skin."""
    counts=len(p)
    w=np.zeros((counts,len(names)))
    x,y,z=src.T
    for side,sign in (("L",1),("R",-1)):
        use=(x*sign>=0) if sign==1 else (x*sign>0)
        def add(k,val): w[:,bone[k]]+=use*val
        if name.startswith(("Sneaker","Sole","Foxing","Flat cotton")):
            add("foot."+side,1.)
            continue
        leg=1-smooth(.76,.965,y)
        if name=="body": leg=np.zeros(counts)
        knee=smooth(.406,.555,y)
        ankle=smooth(.072,.16,y)
        add("foot."+side,leg*(1-ankle))
        add("lowerleg01."+side,leg*ankle*(1-knee))
        # Share weights across the saddle, stabilising its centre on the pelvis.
        medial=smooth(.595,.735,y)*(1-smooth(0,.105,abs(x)))
        thigh=leg*ankle*knee
        add("upperleg01."+side,thigh*(1-.79*medial))
        add("upperleg01."+("R" if side=="L" else "L"),thigh*.21*medial)
        add("spine05",thigh*.58*medial)
        arm=sleeve(abs(x),y) if name.startswith("Oxford") else np.zeros(counts)
        if name=="body": arm=sleeve(abs(x),y)*np.maximum(smooth(.72,.775,y),smooth(.22,.25,abs(x))) if female_fit else (y<1.1).astype(float)
        elbow=smooth(1.085,1.222,y)
        wrist=smooth(.867,.933,y)
        add("upperarm01."+side,arm*elbow)
        add("lowerarm01."+side,arm*(1-elbow)*wrist)
        for i in np.flatnonzero(use & (arm*(1-elbow)*(1-wrist)>.00001)):
            total=arm[i]*(1-elbow[i])*(1-wrist[i])
            near=hand_tree.find_n(p[i],5)
            influence=np.array([1/(dist+.0015)**2 for _,_,dist in near]); influence/=influence.sum()
            for (_,idx,_),fraction in zip(near,influence):
                np.add.at(w[i],hand_j[idx],hand_w[idx]*total*fraction)
        trunk=1-leg-arm
        head=smooth(1.432,1.495,y)
        neck=smooth(1.371,1.457,y)
        spine=smooth(.974,1.22,y)
        add("head",trunk*head)
        add("neck01",trunk*(1-head)*neck)
        add("spine02",trunk*(1-head)*(1-neck)*spine)
        add("spine05",trunk*(1-head)*(1-neck)*(1-spine))
    if name.startswith(("Oxford","Charcoal","Trouser")):
        # Transfer twist distribution from fitted source clothing, filtered by limb.
        # Keep the smooth elbow/knee bend and the common shirt/trim boundary intact.
        for i in range(counts):
            main=int(w[i].argmax())
            label=names[main]
            if w[i,main]<.75 or not label.startswith(twist_prefixes): continue
            twist=bone[label.replace("01.","02.")]
            near=cloth_tree.find_n(p[i],4)
            related=turned=0.
            for _,idx,dist in near:
                factor=1/(.004+dist)**2
                turned+=factor*cloth_w[idx][cloth_j[idx]==twist].sum()
                related+=factor*cloth_w[idx][(cloth_j[idx]==twist)|(cloth_j[idx]==main)].sum()
            share=w[i,main]*turned/related if related>1e-8 else 0.
            w[i,main]-=share
            w[i,twist]+=share
    if name=="Charcoal_twill" or name.startswith("Trouser"):
        # The front fly and upper lap follow the pelvis as the thigh folds underneath.
        panel=.54*trouser_front(src)
        w*=1-panel[:,None]
        w[:,bone["spine05"]]+=panel
    if female_fit:
        if name.startswith("Hair"):
            w[:]=0;w[:,bone["head"]]=1
        if name=="body":
            leg=(y<.975) & (abs(x)<.221)
            w[leg]=0
            for side,positive in (("L",x>=0),("R",x<0)):
                take=leg & positive
                knee=B["lowerleg01."+side][1]
                thigh=smooth(knee-.026,knee+.038,y[take])
                shin=smooth(.095,.200,y[take])  # keep the ankle inside the opening through toe-off
                pelvis=smooth(.82,.975,y[take])
                w[take,bone["spine05"]]=pelvis
                w[take,bone["upperleg01."+side]]=thigh*(1-pelvis)
                w[take,bone["lowerleg01."+side]]=(1-thigh)*shin
                w[take,bone["foot."+side]]=(1-thigh)*(1-shin)
            # Covered hip and thigh use the matching panel's hip rotation gradient.
            interior=smooth(.56,.70,y)*(1-smooth(.972,1.0,y))*(1-smooth(.180,.22,abs(x)))
            panel_thigh=1-smooth(B["upperleg01.L"][1],.985,y)
            left=smooth(-.164,.164,x)
            w*=1-interior[:,None]
            w[:,bone["upperleg01.L"]]+=interior*panel_thigh*left
            w[:,bone["upperleg01.R"]]+=interior*panel_thigh*(1-left)
            w[:,bone["spine05"]]+=interior*(1-panel_thigh)
        if name=="Charcoal_twill":
            # The source panel grades both upper legs continuously across the centre.
            # Use its actual hip/waist interval for the re-cut A-line silhouette.
            hip=B["upperleg01.L"][1]
            thigh=1-smooth(hip,.985,y)
            left=smooth(-.164,.164,x)
            w[:]=0
            w[:,bone["upperleg01.L"]]=thigh*left
            w[:,bone["upperleg01.R"]]=thigh*(1-left)
            w[:,bone["spine05"]]=1-thigh
        if name.startswith("Belt"):
            w[:]=0;w[:,bone["spine05"]]=1
    if name.startswith("Eyes"):
        w[:]=0
        for side,mask in (("L",x>0),("R",x<=0)): w[mask,bone["eye."+side]]=1
    indices=np.argsort(-w,axis=1,kind="stable")[:,:4]
    vals=np.take_along_axis(w,indices,axis=1)
    assert np.all(vals.sum(1)>.55)
    vals/=vals.sum(1)[:,None]
    return indices,vals.astype("<f4")


def expressions(raw, name):
    x,y,z=raw.T
    ax=abs(x)
    eye=np.exp(-((ax-.044)/.032)**4)*smooth(.075,.115,z)
    brow=np.exp(-((y-1.656)/.021)**2-((ax-.048)/.035)**4)*smooth(.075,.115,z)
    mouth=np.exp(-(ax/.039)**4)*smooth(.117,.145,z)
    for key in keys:
        d=np.zeros_like(raw)
        if key=="blink" and name=="body":
            # The upper rim at 1.637 and lower rim at 1.617 meet just above the lower lid.
            upper=smooth(1.620,1.636,y)
            d[:,1]=eye*((1-upper)*.0038*np.exp(-((y-1.616)/.010)**2)-upper*.0169*np.exp(-((y-1.637)/.015)**2))
            d[:,2]=eye*upper*.005*np.exp(-((y-1.637)/.012)**2)
        if key.startswith("brow"):
            amt=(.008 if key=="brow_raise" else -.005)
            d[:,1]=amt*(np.ones(len(x)) if name.startswith("Sculpt") else brow)
        if key=="mouth_open" and name=="body":
            seam=1.5396+.002*(ax/.035)**2
            lower=1-smooth(seam-.00065,seam+.00065,y)
            d[:,1]=mouth*(-.016*lower*np.exp(-((y-1.537)/.039)**2)+.002*(1-lower)*np.exp(-((y-1.542)/.011)**2))
            d[:,2]=-.003*mouth*lower*np.exp(-((y-1.531)/.027)**2)
        yield surface(raw+d,name)-surface(raw,name)


def transformed_normals(raw, normals, name):
    # Use the local deformation gradient; retain the approved model's split shading.
    eps=.00002
    jac=np.stack([(surface(raw+axis*eps,name)-surface(raw-axis*eps,name))/(2*eps) for axis in np.eye(3)],axis=2)
    result=(np.linalg.pinv(jac).transpose(0,2,1)@normals[:,:,None])[:,:,0]
    return result/np.maximum(np.linalg.norm(result,axis=1)[:,None],1e-10)


def ease_armhole(raw, pos, normals, tri, joints, weights4):
    # Diffuse the fit displacement and skin influences across the connected underarm
    # rather than flattening its sculpted surface or crossing the open front.
    unique,iv=np.unique(np.round(raw,6),axis=0,return_inverse=True)
    e=np.unique(np.sort(np.concatenate([iv[tri[:,[0,1]]],iv[tri[:,[1,2]]],iv[tri[:,[2,0]]]]),axis=1),axis=0)
    e=e[e[:,0]!=e[:,1]]
    src,dst=np.concatenate([e,e[:,::-1]]).T
    degree=np.maximum(1,np.bincount(src,minlength=len(unique)))[:,None]
    n=np.bincount(iv)[:,None]
    strength=(smooth(1.115,1.210,unique[:,1])*(1-smooth(1.368,1.428,unique[:,1]))*smooth(.147,.182,abs(unique[:,0])))[:,None]
    def diffuse(values):
        sums=np.zeros((len(unique),values.shape[1]));np.add.at(sums,iv,values)
        avg=sums/n
        for _ in range(12):
            adj=np.zeros_like(avg);np.add.at(adj,src,avg[dst])
            avg+=.62*strength*(adj/degree-avg)
        return avg[iv]
    # Preserve the free sleeve below the armhole; ease the shoulder seam more broadly.
    band=(smooth(1.17,1.24,raw[:,1])*(1-smooth(1.35,1.43,raw[:,1])))[:,None]
    rear=1-smooth(-.043,.018,raw[:,2:3])
    pos=mix(pos,raw+diffuse(pos-raw),(.38+.24*band*rear).ravel())
    dense=np.zeros((len(raw),len(names)))
    np.put_along_axis(dense,joints,weights4,axis=1)
    dense=mix(dense,diffuse(dense),(.55+.25*band*rear).ravel())
    joints=np.argsort(-dense,axis=1,kind="stable")[:,:4]
    weights4=np.take_along_axis(dense,joints,axis=1);weights4/=weights4.sum(1)[:,None]
    # Reconcile split normals with the smoothed shape, including the joined armpit.
    faces=np.cross(pos[tri[:,1]]-pos[tri[:,0]],pos[tri[:,2]]-pos[tri[:,0]])
    accum=np.zeros_like(raw)
    for column in range(3): np.add.at(accum,tri[:,column],faces)
    lengths=np.linalg.norm(accum,axis=1)
    accum/=np.maximum(lengths[:,None],1e-10)
    take=.68*strength[iv]*(lengths[:,None]>1.e-10)
    normals=normals*(1-take)+accum*take
    normals/=np.maximum(1e-9,np.linalg.norm(normals,axis=1)[:,None])
    return pos,normals,joints,weights4


def oral_insert(model):
    # Same oral mesh node name as production. Godot resolves the homonymous
    # tongue joint to tongue01_2, identically in both imported skeletons.
    rows,cols=9,24
    raw=[];normals=[];tri=[]
    for i,phi in enumerate(np.linspace(-np.pi/2,np.pi/2,rows)):
        for j,theta in enumerate(np.arange(cols)*2*np.pi/cols):
            n=np.array([np.cos(phi)*np.cos(theta),np.sin(phi),np.cos(phi)*np.sin(theta)])
            raw.append(np.array([0,1.532,.130])+n*np.array([.027,.010,.004]))
            normals.append(unit(n/np.array([.027,.010,.004])))
            if i:
                p=(i-1)*cols+j;q=(i-1)*cols+(j+1)%cols
                tri.extend([p,p+cols,q,q,p+cols,q+cols])
    pos=surface(np.asarray(raw),"tongue01")
    mat=len(model.doc["materials"])
    model.doc["materials"].append(dict(name="Oral lining",doubleSided=True,pbrMetallicRoughness=dict(baseColorFactor=[.14,.047,.043,1],metallicFactor=0,roughnessFactor=.82)))
    jw=np.zeros((len(raw),4),dtype=np.uint8);jw[:,0]=bone["head"]
    w=np.zeros((len(raw),4));w[:,0]=1
    pr=dict(attributes={"POSITION":model.add(pos,5126,"VEC3"),"NORMAL":model.add(normals,5126,"VEC3"),
                        "JOINTS_0":model.add(jw,5121,"VEC4"),"WEIGHTS_0":model.add(w,5126,"VEC4")},
            indices=model.add(tri,5123,"SCALAR"),material=mat)
    m=len(model.doc["meshes"])
    model.doc["meshes"].append(dict(name="tongue01",primitives=[pr]))
    model.doc["nodes"].append(dict(name="tongue01",mesh=m,skin=0))
    return len(raw),len(tri)//3


def replace_vec(model, index, value):
    a=model.doc["accessors"][index]
    view=model.doc["bufferViews"][a["bufferView"]]
    start=view["byteOffset"]
    flat=np.asarray(value,dtype="<f4")
    assert np.isfinite(flat).all() and view["byteLength"]==flat.nbytes
    model.bin[start:start+flat.nbytes]=flat.tobytes()
    if "min" in a: a.update(min=flat.min(0).tolist(),max=flat.max(0).tolist())


def fit_covered_arms(model,raw,complete_male=False):
    """Sample closed sleeve cross-sections to register the covered CC0 arm to the sewn sleeve."""
    body=model.doc["meshes"][0]["primitives"][0]["attributes"]
    idx=next(i for i,m in enumerate(model.doc["meshes"]) if m["name"]=="Oxford_blue_grey")
    shirt=model.doc["meshes"][idx]["primitives"][0]["attributes"]
    outer=model.array(shirt["POSITION"])
    sj,sw=(model.array(shirt[k]) for k in ("JOINTS_0","WEIGHTS_0"))
    p=model.array(body["POSITION"]);rows=model.array(body["JOINTS_0"]);w=model.array(body["WEIGHTS_0"])
    tree=KDTree(len(outer))
    for i,v in enumerate(raw[idx]): tree.insert(v,i)
    tree.balance()
    # Section centres of the uncuffed sleeve in the static pattern's frame.
    centers=np.array([[.316,1.015,-.024],[.301,1.08,-.031],[.283,1.144,-.026],
                      [.253,1.203,-.022],[.219,1.274,-.018],[.191,1.326,-.01],[.142,1.353,0.],[.082,1.355,0.]])
    radii=[.051,.060,.063,.068,.077,.078,.068,.059]
    arm_mask=classify_sleeves(raw[0],model.array(model.doc["meshes"][0]["primitives"][0]["indices"]).reshape(-1,3)) if complete_male else None
    for side in [-1,1]:
        target=[];field=[]
        for k,c in enumerate(centers):
            direction=unit(centers[min(k+1,len(centers)-1)]-centers[max(0,k-1)])
            sideways=unit(np.cross(direction,[0,0,1]))
            samples=[]
            for angle in np.linspace(0,2*np.pi,32,endpoint=False):
                q=c+radii[k]*(np.cos(angle)*sideways+np.array([0,0,np.sin(angle)]))
                q[0]*=side
                samples.append(tree.find(q)[1])
            target.append(outer[samples].mean(0))
            dense=np.zeros(163);np.add.at(dense,sj[samples].ravel(),sw[samples].ravel()/len(samples))
            field.append(dense)
        for i,v in enumerate(raw[0]):
            x,y,z=v
            if x*side<=.075 or not 1.025<y<1.40: continue
            source=np.array([abs(x),y,z])
            rel=source-centers[:-1];delta=np.diff(centers,axis=0)
            t=np.clip((rel*delta).sum(1)/(delta*delta).sum(1),0,1)
            closest=centers[:-1]+delta*t[:,None]
            k=int(np.linalg.norm(closest-source,axis=1).argmin())
            distance=np.linalg.norm(closest[k]-source)
            blend=(1-smooth(.091,.139,distance))*smooth(1.03,1.105,y)*(1-smooth(1.365,1.415,y))*smooth(.075,.136,abs(x))
            if arm_mask is not None: blend*=max(arm_mask[i],smooth(1.235,1.31,y))
            if blend<=0: continue
            u=t[k]
            dest=target[k]*(1-u)+target[k+1]*u
            # Preserve the arm's cross-section beneath the fabric.
            p[i]+=blend*.88*(dest-p[i])
            dense=blend*((1-u)*field[k]+u*field[k+1])
            np.add.at(dense,rows[i],(1-blend)*w[i])
            rows[i]=np.argsort(-dense,kind="stable")[:4];w[i]=dense[rows[i]]/dense[rows[i]].sum()
    replace_vec(model,body["POSITION"],p)
    for key,data in (("JOINTS_0",rows),("WEIGHTS_0",w)):
        acc=model.doc["accessors"][body[key]];view=model.doc["bufferViews"][acc["bufferView"]]
        offset=view.get("byteOffset",0)
        model.bin[offset:offset+view["byteLength"]]=data.tobytes()




def trouser_joints(p):
    """Use one continuous bend field on both trouser panels and their enclosed legs."""
    x,y,z=p.T
    thigh=smooth(.31,.66,y)
    shin=smooth(.10,.32,y)
    hip=smooth(.745,.963,y)
    half=np.where(x>=0,1.,0.)
    saddle=smooth(.60,.745,y)
    half=half*(1-saddle)+smooth(-.115,.115,x)*saddle
    dense=np.zeros((len(p),163))
    for suffix,share in (("L",half),("R",1-half)):
        for joint,amount in (("foot",1-shin),("lowerleg01",shin*(1-thigh)),("upperleg01",thigh*(1-hip))):
            dense[:,bone[joint+"."+suffix]]=share*amount
    dense[:,bone["spine05"]]=hip
    idx=np.argsort(-dense,axis=1,kind="stable")[:,:4]
    weights4=np.take_along_axis(dense,idx,axis=1)
    return idx,weights4/weights4.sum(1)[:,None]


def register_sleeve_inside(model,patterns):
    """Guide the axilla above the sewn opening into the centre of the sleeve cap."""
    m=model.doc["meshes"][0]["primitives"][0]["attributes"]
    p=model.array(m["POSITION"]);idx=model.array(m["JOINTS_0"]);w=model.array(m["WEIGHTS_0"])
    sleeve_node=next(k for k in model.doc["meshes"] if k["name"]=="Oxford_blue_grey")
    a=sleeve_node["primitives"][0]["attributes"]
    shell=model.array(a["POSITION"]);sj=model.array(a["JOINTS_0"]);sw=model.array(a["WEIGHTS_0"])
    for sign in [-1,1]:
        axis=np.array([.065,.10,.14,.18,.22,.26,.30,.34,.38,.40])
        heights=np.array([1.376,1.373,1.369,1.359,1.329,1.300,1.274,1.25,1.213,1.187])
        section=[]
        for x,y in zip(axis,heights):
            region=(abs(shell[:,0]*sign-x)<.012)&(abs(shell[:,1]-y)<.095)&(abs(shell[:,2])<.12)
            dense=np.zeros(163)
            np.add.at(dense,sj[region].ravel(),sw[region].ravel())
            if not dense.sum(): dense[bone["spine02"]]=1.
            section.append(dense/dense.sum())
        section=np.array(section)
        for i,(x,y,z) in enumerate(patterns):
            if sign*x<.065 or not 1.05<y<1.43: continue
            # Chest joins the sleeve near the collarbone, above the underside seam.
            ax=sign*p[i,0]
            blend=smooth(.065,.12,abs(x))*smooth(1.09,1.195,y)*(1-smooth(1.374,1.43,y))
            if not blend: continue
            cy=np.interp(ax,axis,heights)
            pos=[p[i,0],cy+.14*(p[i,1]-cy),.007+.28*(p[i,2]-.007)]
            p[i]=p[i]*(1-blend)+np.array(pos)*blend
            k=np.clip(np.searchsorted(axis,ax)-1,0,len(axis)-2)
            u=np.clip((ax-axis[k])/(axis[k+1]-axis[k]),0,1)
            dense=blend*((1-u)*section[k]+u*section[k+1])
            np.add.at(dense,idx[i],(1-blend)*w[i])
            idx[i]=np.argsort(-dense,kind="stable")[:4];w[i]=dense[idx[i]]/dense[idx[i]].sum()
    replace_vec(model,m["POSITION"],p)
    for key,data in (("JOINTS_0",idx),("WEIGHTS_0",w)):
        v=model.doc["bufferViews"][model.doc["accessors"][m[key]]["bufferView"]]
        offset=v.get("byteOffset",0);model.bin[offset:offset+v["byteLength"]]=data.tobytes()

def covered_male_skin(raw):
    """Register the complete CC0 legs and trunk inside the tailored trouser/tee.
    Preserve the hand topology and existing four-weight palm sampling."""
    x,y,z=raw.T
    ax=np.abs(x)
    arm=sleeve(ax,y)
    arm=np.where(y<1.145,sleeve_region,arm)
    # Fit the foot to the last and leave clearance above the sole and at toe-off.
    foot=1-smooth(.055,.17,y)
    leg=raw.copy()
    center=np.interp(y,[0,.12,.48,.76,.88],[.118,.101,.094,.09,.07])
    leg[:,0]=signed(x)*(.102+(ax-center)*(.56-.18*foot))
    leg[:,2]=z*(.54-.25*foot)+.025*foot
    leg[:,1]=np.interp(y,[.008,.028,.06,.10,.155,1.80],[.031,.037,.048,.088,.155,1.80])
    # Match the trouser's resting leg spread and skinning field at each level.
    lower=surface(leg,"Charcoal_twill")
    lower[:,2]*=1-.15*(1-smooth(.09,.20,lower[:,1]))
    lower[:,2]+=.012*np.exp(-((y-.41)/.095)**2)
    lj,lw=trouser_joints(lower)
    lap=smooth(.50,.64,y)*(1-smooth(.84,.96,y))
    lower[:,2]*=1-.55*lap
    trunk=surface(raw,"Cotton_ecru")
    neck=smooth(1.35,1.488,y)
    trunk[:,0]*=.65+.20*neck
    trunk[:,2]*=.58+.26*neck
    upper=mix(trunk,surface(raw,"body"),smooth(1.42,CHIN,y))
    tj,tw=weights(upper,raw,"Cotton_ecru")
    shoulder=surface(raw,"body")
    # Register the free arm using the same geometric field as the sleeve.
    distal=surface(raw,"Oxford_blue_grey")
    hand=(y<1.10)&(arm>.99)
    distal[hand]=shoulder[hand]
    aj,aw=weights(distal,raw,"Oxford_blue_grey")
    if np.any(hand): aj[hand],aw[hand]=weights(distal[hand],raw[hand],"body")
    waist=smooth(.765,.93,y)
    p=mix(mix(lower,upper,waist),distal,arm)
    dense=np.zeros((len(raw),163));rows=np.arange(len(raw))[:,None]
    for js,ws,blend in [(lj,lw,(1-waist)*(1-arm)),(tj,tw,waist*(1-arm)),(aj,aw,arm)]:
        np.add.at(dense,(rows,js),ws*blend[:,None])
    joints=np.argsort(-dense,axis=1,kind="stable")[:,:4]
    w=np.take_along_axis(dense,joints,axis=1)
    return p,joints,(w/w.sum(1)[:,None]).astype("<f4")

def bind(static, output, editable=False, reference=CAST, reference_scale=1., complete_male=False):
    global female_fit
    female_fit=reference!=CAST
    global bone, B, names, CHIN, FLOOR, CROWN, sleeve_region, hand_tree, hand_j, hand_w, cloth_tree, cloth_j, cloth_w, twist_prefixes
    global hand_pos, cloth_pos, keys
    OUT=output.parent
    STATIC=static
    OUT.mkdir(exist_ok=True,parents=True)
    rig,model=Gltf(reference),Gltf(STATIC)
    sk=rig.doc["skins"][0].copy()
    ns=rig.doc["nodes"]
    names=[ns[i]["name"] for i in sk["joints"]]
    bone={n:i for i,n in enumerate(names)}
    # This project's glTF rig is translation-only. Preserve its original indices and IBM bytes.
    B={}
    def visit(i,parent):
        n=ns[i]
        assert set(n)<=set(("name","translation","children"))
        B[n["name"]]=parent+np.array(n["translation"])
        for child in n.get("children",[]):visit(child,B[n["name"]])
    if female_fit:
        for i in sk["joints"]: ns[i]["translation"]=(np.array(ns[i]["translation"])*reference_scale).tolist()
    visit(sk["skeleton"],np.zeros(3))
    assert len(B)==163 and sorted(sk["joints"])==list(range(163))
    inverse=rig.array(sk["inverseBindMatrices"])
    if female_fit: inverse[:,12:15]*=reference_scale
    sk["inverseBindMatrices"]=model.add(inverse,5126,"MAT4")
    ref=rig.doc["meshes"][0]
    keys=ref["extras"]["targetNames"]
    attr=ref["primitives"][0]["attributes"]
    hand_pos=rig.array(attr["POSITION"]);hand_j=rig.array(attr["JOINTS_0"]);hand_w=rig.array(attr["WEIGHTS_0"])
    if female_fit: hand_pos*=reference_scale
    hand_tree=KDTree(len(hand_pos))
    for i,p in enumerate(hand_pos):
        if abs(p[0])>.39: hand_tree.insert(p,i)
    hand_tree.balance()
    cloth=next(m for m in rig.doc["meshes"] if "suit" in m["name"])["primitives"][0]["attributes"]
    cloth_pos=rig.array(cloth["POSITION"])
    if female_fit: cloth_pos*=reference_scale
    cloth_j=rig.array(cloth["JOINTS_0"]);cloth_w=rig.array(cloth["WEIGHTS_0"])
    twist_prefixes=("upperarm01.","lowerarm01.","upperleg01.","lowerleg01.")
    cloth_tree=KDTree(len(cloth_pos))
    for i,p in enumerate(cloth_pos): cloth_tree.insert(p,i)
    cloth_tree.balance()
    meshes=model.doc["meshes"]
    positions=[model.array(m["primitives"][0]["attributes"]["POSITION"]).astype(float) for m in meshes]
    skin=positions[0]
    CHIN=skin[(abs(skin[:,0])<.025)&(skin[:,2]>.089)&(skin[:,1]>1.4),1].min()
    FLOOR=min(p[:,1].min() for p in positions)
    CROWN=max(p[:,1].max() for p in positions)
    nodes=model.doc["nodes"]
    triangles=0
    for node in nodes:
        index=node["mesh"]
        mesh=meshes[index]
        name="body" if index==0 else node["name"]
        node.clear();node.update(name=name,mesh=index,skin=0)
        mesh["name"]=name
        pr=mesh["primitives"][0];attr=pr["attributes"]
        raw=positions[index]
        sleeve_region=classify_sleeves(raw,model.array(pr['indices']).reshape(-1,3)) if name.startswith('Oxford') or (female_fit or complete_male) and name=='body' else None
        sock=name.startswith("Dress sock_")
        p=surface(raw,"Charcoal_twill" if sock else name)
        j,w=weights(p,raw,name)
        if complete_male and name=="body": p,j,w=covered_male_skin(raw)
        if complete_male and name=="Charcoal_twill": p[:,1]+=.042*(1-smooth(.10,.25,p[:,1]))
        if complete_male and (sock or name=="Charcoal_twill" or name.startswith(("Trouser","Belt","Buckle"))): j,w=trouser_joints(p)
        norm=transformed_normals(raw,model.array(attr["NORMAL"]),name)
        if name=="Oxford_blue_grey":
            p,norm,j,w=ease_armhole(raw,p,norm,model.array(pr["indices"]).reshape(-1,3),j,w)
        replace_vec(model,attr["NORMAL"],norm)
        replace_vec(model,attr["POSITION"],p)
        attr["JOINTS_0"]=model.add(j,5121,"VEC4")
        attr["WEIGHTS_0"]=model.add(w,5126,"VEC4")
        triangles+=model.doc["accessors"][pr["indices"]]["count"]//3
        if name=="body" or name.startswith("Sculpt"):
            pr["targets"]=[{"POSITION":model.add(delta,5126,"VEC3")} for delta in expressions(raw,name)]
            mesh["extras"]={"targetNames":keys}
            mesh["weights"]=[0.]*len(keys)
    sleeve_region=None
    if female_fit or complete_male: fit_covered_arms(model,positions,complete_male)
    if complete_male: register_sleeve_inside(model,positions[0])
    oral_vertices,oral_faces=oral_insert(model)
    triangles+=oral_faces
    model.doc["nodes"]=ns[:163]+nodes
    model.doc["skins"]=[sk]
    model.doc["scenes"]=[{"nodes":[sk["skeleton"]]+list(range(163,163+len(nodes)))}]
    path=output
    model.write(path)
    if not editable: return model
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path),bone_heuristic="BLENDER",guess_original_bind_pose=False)
    arm=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
    assert len(arm.data.bones)==163
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(path.with_suffix(".blend")))
    data=dict(blender=bpy.app.version_string,source_sha256=hashlib.sha256(STATIC.read_bytes()).hexdigest(),
              rig_sha256=hashlib.sha256(CAST.read_bytes()).hexdigest(),sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
              bytes=path.stat().st_size,triangles=triangles,vertices=sum(map(len,positions))+oral_vertices,bones=len(B),keys=keys,
              standing_height=1.78,head_length=1.78-surface(np.array([[0,CHIN,.14]]),"body")[0,1],
              chin_source=CHIN,crown_source=CROWN,pngs=[im["name"] for im in model.doc["images"]])
    (OUT/"build.json").write_text(json.dumps(data,indent=2)+"\n")
    print("RIGGED_BUILD",data)


if __name__=="__main__":
    bind(STATIC, OUT/"protagonist_semi_stylized_rigged.glb", editable=True)
