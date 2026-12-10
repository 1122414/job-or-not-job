"""Blender 4.5 LTS. Run from the project root:
build/tools/Blender-4.5.9.app/Contents/MacOS/Blender -b --disable-autoexec --python-exit-code 1 --python tools/build_stylized_protagonist.py
Optional arguments after --: --source PATH, --output-dir PATH, --draft (quick front and face).
"""
import argparse
import hashlib
import json
import math
import struct
import sys
import time
import zlib
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from review_character_source import studio, aim

BUNDLE = ROOT / "build/protagonist-blockout-2026-10-01/source/human-base-meshes-bundle-v1.4.1/human_base_meshes_bundle.blend"
OUT = ROOT / "build/protagonist-semi-stylized"
GROUP = "Body Male - Stylized"
TAU = math.tau
sin, cos, pi = math.sin, math.cos, math.pi
parts = []
def clamp(x, a=0, b=1):
    return max(a, min(b, x))

def smooth(a, b, x):
    t = clamp((x-a)/(b-a))
    return t*t*(3-2*t)

def linear(v):
    v = v/255
    return v/12.92 if v <= .04045 else ((v+.055)/1.055)**2.4

def rgb(values):
    return tuple(linear(c) for c in values)+(1,)

def material(name, color, rough=.65):
    m = bpy.data.materials.new(name)
    m.diffuse_color = rgb(color)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value = rgb(color)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Specular IOR Level"].default_value = .24
    return m

def embedded_png(mat, name, pixels):
    # Write standard RGB PNG bytes. Blender and glTF consume the very same packed image.
    pixels = np.clip(pixels, 0, 255).astype(np.uint8)
    h,w = pixels.shape[:2]
    def chunk(kind, data):
        return struct.pack(">I",len(data))+kind+data+struct.pack(">I",zlib.crc32(kind+data)&0xffffffff)
    raw = b"".join(b"\0"+row.tobytes() for row in pixels[::-1])
    path = OUT/(name+".png")
    path.write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(raw,9))+chunk(b"IEND",b""))
    image = bpy.data.images.load(str(path))
    image.pack()
    tree = mat.node_tree
    tex = tree.nodes.new("ShaderNodeTexImage")
    tex.image = image
    tree.links.new(tex.outputs["Color"],tree.nodes.get("Principled BSDF").inputs["Base Color"])

def weave(name, base):
    m=material(name,base,.83)
    y,x=np.mgrid[0:128,0:128]
    yarn=1.3*np.cos(TAU*x/8)+1.9*np.cos(TAU*y/8)+1.5*np.sin(TAU*x/16)*np.sin(TAU*y/16)
    embedded_png(m,name,np.array(base)+yarn[:,:,None])
    return m

def mesh(name, verts, faces, mat, sub=0, thick=0, orient=True):
    data=bpy.data.meshes.new(name)
    data.from_pydata(verts,[],faces)
    if orient:
        bm=bmesh.new()
        bm.from_mesh(data)
        bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
        bm.to_mesh(data)
        bm.free()
    data.update()
    obj=bpy.data.objects.new(name,data)
    bpy.context.scene.collection.objects.link(obj)
    data.materials.append(mat)
    for f in data.polygons: f.use_smooth=True
    if sub:
        mod=obj.modifiers.new("Silhouette smoothing","SUBSURF")
        mod.levels=mod.render_levels=sub
    if thick:
        mod=obj.modifiers.new("Turned fabric edge","SOLIDIFY")
        mod.thickness=thick
        mod.offset=0
    parts.append(obj)
    return obj

def grid(name,rows,mat,closed=False,sub=1,thick=0,cap=False):
    n=len(rows[0])
    faces=[]
    for j in range(len(rows)-1):
        for i in range(n if closed else n-1):
            k=(i+1)%n
            faces.append((j*n+i,j*n+k,(j+1)*n+k,(j+1)*n+i))
    if cap:
        faces.extend([tuple(reversed(range(n))),tuple(range((len(rows)-1)*n,len(rows)*n))])
    return mesh(name,[p for row in rows for p in row],faces,mat,sub,thick)

def shirt_buttons(centers):
    # One gently domed, 12-sided blank per stitch location. Both rims are
    # explicitly triangulated, so the tiny hardware needs no simplification.
    vertices, faces = [], []
    sides = 12
    for center in centers:
        base = len(vertices)
        vertices.append(center + Vector((0, -.0022, 0)))
        for radius, depth in ((.0034, -.0019), (.0041, -.0008), (.0039, .0009)):
            for i in range(sides):
                angle = TAU * i / sides
                vertices.append(center + Vector((radius*cos(angle), depth, radius*sin(angle))))
        cap = len(vertices)
        vertices.append(center + Vector((0, .001, 0)))
        for i in range(sides):
            j = (i + 1) % sides
            faces.append((base, base + 1 + i, base + 1 + j))
            for ring in range(2):
                a, b = base + 1 + sides*ring + i, base + 1 + sides*ring + j
                faces.extend(((b, a, a + sides), (b, a + sides, b + sides)))
            faces.append((cap, base + 1 + 2*sides + j, base + 1 + 2*sides + i))
    return mesh("Oxford | smoke buttons", vertices, faces, BUTTON, orient=False)

def piping(name,path,r,mat):
    rows=[]
    pts=[Vector(p) for p in path]
    for i,p in enumerate(pts):
        tangent=(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized()
        axis=tangent.cross(Vector((0,0,1)))
        if axis.length<.01: axis=tangent.cross(Vector((1,0,0)))
        axis.normalize()
        up=tangent.cross(axis).normalized()
        rows.append([p+r*(cos(j*TAU/8)*axis+sin(j*TAU/8)*up) for j in range(8)])
    return grid(name,rows,mat,True,1,cap=True)

def front_at(tree,x,z):
    hit=tree.ray_cast(Vector((x,-.45,z)),Vector((0,1,0)),1)[0]
    if hit is None: raise ValueError(f"No facial surface at {x}, {z}")
    return hit.y

def arm_pose(p):
    x,y,z=p
    # Rotate the distal arm about the glenohumeral joint; taper through the shoulder seam.
    weight=smooth(.174,.255,abs(x))*smooth(1.445,1.32,z)
    angle=.24*weight
    dx=abs(x)-.207
    dz=z-1.365
    return (math.copysign(.207+dx*cos(angle)+dz*sin(angle),x),y,1.365-dx*sin(angle)+dz*cos(angle))

def face_shape(p):
    x,y,z=p
    ax=abs(x)
    if z>1.46:
        # Reduce ear flare, compress the eyelid opening while keeping its corners,
        # and soften the large source nose. The eye surface receives the same deformation.
        ear=smooth(.085,.127,ax)*smooth(1.54,1.59,z)*smooth(1.705,1.66,z)
        x*=1-.15*ear
        fold=math.exp(-((ax-.045)/.031)**4-((z-1.629)/.032)**4)*smooth(-.055,-.11,y)
        z-=fold*((z-1.628)*.34+.0008)
        z+=.0022*math.exp(-((ax-.034)/.014)**2-((z-1.542)/.019)**2)*smooth(-.10,-.14,y)
        y+=.008*math.exp(-(x/.027)**2-((z-1.581)/.024)**2)*smooth(-.08,-.15,y)
    if z<1.456 and y>0:
        y-=.012*smooth(1.456,1.42,z)*smooth(.012,.075,y)
    return (x,y,z)

def head_and_hands(src,x0,female=False,complete=False):
    vs=[tuple(o) for o in (src.matrix_world@v.co for v in src.data.vertices)]
    points=[(x-x0,y,z) for x,y,z in vs]
    keep=[f for f in src.data.polygons if all((points[i][2]>(1.305 if female else 1.357) and (points[i][2]>1.456 or abs(points[i][0])<(.116 if female else .102))) or
                                               (abs(points[i][0])>.26 and points[i][2]<1.053) for i in f.vertices)]
    if female or complete: keep=list(src.data.polygons)
    indices=sorted({i for f in keep for i in f.vertices})
    index={old:new for new,old in enumerate(indices)}
    skin=material("Skin | apricot undertone",(202,150,121),.53)
    coords=[face_shape(points[i]) if points[i][2]>1.35 else arm_pose(points[i]) for i in indices]
    if female or complete:
        # Only the arms rotate about the shoulder; the legs and feet already fit their lasts.
        for k,i in enumerate(indices):
            x,y,z=points[i]
            if z<.775 and abs(x)<.235: coords[k]=points[i]
    if complete:
        coords=[(x,y,z+.018*(1-smooth(.03,.10,z))) for x,y,z in coords]
    head=mesh("01 | Face neck and exposed arms",coords,[[index[i] for i in f.vertices] for f in keep],skin,1,orient=False)
    # Use a dedicated PNG for frontal skin pigment and a neutral atlas margin for arms.
    uv=head.data.uv_layers.new(name="Complexion projection")
    for poly in head.data.polygons:
        front=poly.center.z>1.40 and poly.center.y<.028
        for i in poly.loop_indices:
            x,y,z=coords[head.data.loops[i].vertex_index]
            uv.data[i].uv=(.5+x/.36,(z-1.43)/.40) if front else (.025,.025)
    yy,xx=(np.mgrid[:768,:768]+.5)/768
    x=(xx-.5)*.36; z=1.43+yy*.4; ax=np.abs(x)
    pixels=np.tile([202.,149.,121.],(768,768,1))
    def tone(color,mask):
        nonlocal pixels
        f=np.clip(mask,0,1)[:,:,None]
        pixels=pixels*(1-f)+color*f
    def wash(cx,cz,wx,wz):
        return np.exp(-((ax-cx)/wx)**2-((z-cz)/wz)**2)
    tone([214,140,119],.65*wash(.068,1.598,.031,.022))
    tone([213,135,114],.65*wash(0,1.581,.027,.014))
    tone([181,124,106],.51*wash(.046,1.640,.029,.012))
    tone([181,119,102],.45*wash(.019,1.627,.006,.006))
    tone([153,99,85],.46*wash(.019,1.577,.007,.0035))
    t=np.clip(ax/.039,0,1)
    mid=1.541-.001*t+.0022*np.exp(-((ax-.034)/.014)**2)
    top=mid+(.009+.004*np.exp(-((ax-.012)/.007)**2))*(1-t*t)
    bottom=mid-.017*(1-t*t)**.75
    mask=np.clip((z-bottom+.002)/.005,0,1)*np.clip((top+.002-z)/.005,0,1)*np.clip((.039-ax)/.008,0,1)
    tone([176,103,94],mask*.91)
    tone([201,129,114],.49*wash(0,1.532,.025,.005)*mask)
    tone([148,87,80],.38*wash(.009,1.542,.03,.0018)*mask)
    embedded_png(skin,"complexion_apricot",pixels)
    tree=BVHTree.FromPolygons(coords,[tuple(p.vertices) for p in head.data.polygons])
    return tree

def eyes(srcs,x0,tree,brow_mass=1.):
    mat=material("Eyes | warm umber radial iris",(230,219,202),.26)
    size=512
    yy,xx=(np.mgrid[:size,:size]+.5)/size*2-1
    r=np.hypot(xx,yy)
    phi=np.arctan2(yy,xx)
    img=np.empty((size,size,3));img[:]=[222,213,202]
    def mix(col,f):
        nonlocal img
        f=np.clip(f,0,1)[...,None]
        img=img*(1-f)+col*f
    radius=.33
    rr=r/radius
    mix(np.array([58,40,32]),(1-rr)*70)
    fiber=(np.sin(31*phi+2*np.sin(9*phi)+rr*4)+.5*np.cos(69*phi-rr*8))
    amber=np.exp(-((rr-.57)/.26)**2)*(.78-.18*np.sin(phi))
    mix(np.array([107,72,46])+fiber[:,:,None]*3.8,amber*np.clip((1-rr)*40,0,1))
    mix(np.array([33,25,23]),(.43-rr)*38)
    mix(np.array([251,237,213]),np.clip((.042-np.hypot(xx+.088,yy-.117))*110,0,1)*.88)
    mix(np.array([213,177,142]),np.clip((.018-np.hypot(xx-.077,yy+.066))*110,0,1)*.55)
    embedded_png(mat,"iris_umber",img)
    for src in srcs:
        points=[src.matrix_world@v.co for v in src.data.vertices]
        vs=[face_shape((p.x-x0,p.y,p.z)) for p in points]
        sign=1 if ".L" in src.name else -1
        eye=mesh("02 | Eye "+src.name[-1],vs,[tuple(p.vertices) for p in src.data.polygons],mat,1,orient=False)
        uv=eye.data.uv_layers.new(name="Iris projection")
        for i,lp in enumerate(eye.data.loops):
            x,y,z=vs[lp.vertex_index]
            uv.data[i].uv=(.5+(x-sign*.043)/.082,.5+(z-1.62745)/.082)
        # Brows are flattened tapered volumes seated against the brow ridge.
        rows=[]
        for f in np.linspace(0,1,22):
            ax=.017+.065*f
            z=1.655+.006*sin(f*pi)-.006*f+.001*(1 if sign>0 else -1)
            w=(.0012+.0038*sin(pi*f)**.5)*(1-.45*f)
            row=[]
            for k in range(12):
                a=k*TAU/12
                zz=z+w*cos(a)*brow_mass
                row.append((sign*ax,front_at(tree,sign*ax,zz)-.0009-.0016*sin(a),zz))
            rows.append(row)
        grid("03 | Sculpted brow "+str(sign),rows,BROW,True,1,cap=True)

def haircut(tree, cut="graduate"):
    from functools import lru_cache
    origin=Vector((0,-.017,1.68))
    def ray(theta,latitude):
        direction=Vector((sin(theta)*sin(latitude),-cos(theta)*sin(latitude),cos(latitude)))
        hit=tree.ray_cast(origin,direction,.27)[0]
        if hit is None: raise ValueError("Missing scalp ray")
        return hit,direction
    @lru_cache(maxsize=8192)
    def bottom(theta):
        t=abs((theta+pi)%TAU-pi)
        height=float(np.interp(t,[0,.36,.78,1.12,1.27,1.50,1.76,2.10,2.55,pi],
                                [1.702,1.699,1.69,1.665,1.626,1.666,1.672,1.612,1.562,1.55]))
        height+=.011*math.exp(-((theta+.62)/.35)**2)-.023*math.exp(-((theta-.36)/.51)**2)
        if cut=="crop":
            height+=.014*math.sin(5*theta+.5)*max(0,cos(theta))-.018*max(0,cos(theta))+.008*math.sin(9*theta)
        elif cut=="part": height+=.022*max(0,cos(theta))+.013*math.sin(theta)
        elif cut=="quiff": height+=.018*max(0,cos(theta-.6))-.009*math.cos(3*theta)
        elif cut=="executive": height+=.026*max(0,cos(theta+.25))+.017*sin(theta)
        elif cut=="crew": height+=.032*max(0,cos(theta))+.006*cos(2*theta)
        elif cut=="taper": height+=.015*max(0,cos(theta))+.007*sin(3*theta)
        low,high=.2,2.8
        for i in range(14):
            mid=(low+high)/2
            if ray(theta,mid)[0].z>height: low=mid
            else: high=mid
        return (low+high)/2
    def surface(theta,t,extra=0):
        p,d=ray(theta,max(.004,t*bottom(round(theta,5))))
        volume=.002+.021*(1-clamp(t)**2)+.009*max(0,cos(theta+.45))*sin(pi*clamp(t))
        if cut=="crop": volume+=.009*sin(pi*clamp(t))**2
        if cut=="quiff": volume+=.026*max(0,cos(theta-.35))*sin(pi*clamp(t))**2-.005*abs(sin(theta))*clamp(t)
        if cut=="part": volume-=.004*sin(pi*clamp(t))
        if cut=="executive": volume+=.011*max(0,cos(theta-.55))*sin(pi*clamp(t))
        if cut=="crew": volume-=.011*(1-clamp(t)**2)
        if cut=="taper": volume-=.005*sin(pi*clamp(t))
        wave=.0014*sin(theta*11+4*t)*sin(pi*clamp(t))
        return p+d*(volume+extra+wave)
    n=100
    rows=[[surface(TAU*i/n,t) for i in range(n)] for t in np.linspace(.004,1,26)]
    rows.append([surface(TAU*i/n,1,-.004) for i in range(n)])
    grid("04 | Hair tapered crown and nape",rows,HAIR[0],True,1,cap=True)
    # Wide overlapping sculpted sections, with roots emerging from a left side part.
    locks=[(-.60,-1.16,.18,1,.23),(-.64,-1.52,.31,.96,.22)]
    for i,tip in enumerate([-.81,-.51,-.22,.08,.38,.68,.98,1.29,1.63]):
        locks.append((-1.35+.095*i,tip,.24+.016*i,1.014+.025*sin(i*1.3),.26 if i<7 else .18))
    for i in range(8):
        a=1.7+i*.37
        locks.append((a-.47,a,.27,.91,.20))
    if cut=="crop":
        locks=[(a-.14,a+.13*math.sin(i*1.8),.35,1.018+.026*math.sin(i*1.3),.25) for i,a in enumerate(np.linspace(-pi,pi,23,endpoint=False))]
    elif cut=="part":
        locks=[(-e,-s if abs(e)>1.75 else -e-.65,t0,t1,w*.88) for s,e,t0,t1,w in locks]
    elif cut=="quiff":
        locks=[(s+.60,e-.26,t0,max(t0+.25,t1-.09),w*1.24) for s,e,t0,t1,w in locks]
    elif cut=="crew":
        locks=[(a+.08,a-.17,.24,.91,.30) for a in np.linspace(-pi,pi,16,endpoint=False)]
    elif cut=="executive":
        locks=[(s-.40,e+.33,t0,t1-.035,w*1.13) for s,e,t0,t1,w in locks]
    elif cut=="taper":
        locks=[(a-.48,a+.12,.28,.98+.014*sin(i),.32) for i,a in enumerate(np.linspace(-pi,pi,18,endpoint=False))]
    for i,(start,end,t0,t1,width) in enumerate(locks):
        strip=[]
        for u in np.linspace(0,1,20):
            sweep=smooth(0,1,u)
            theta=start+(end-start)*(.55*sweep+.45*u)+.25*sin(pi*u)
            t=t0+(t1-t0)*u
            w=width*(.055+.945*sin(pi*u)**.62)
            strip.append([surface(theta+w*s,t+.027*s*sin(pi*u),
                                  -.0010-.0030*(1-smooth(.04,.30,u))+.0044*(1-s*s)*sin(pi*u)**.72)
                          for s in np.linspace(-1,1,7)])
        grid("05 | Hair sweep %02d"%i,strip,HAIR[1+i%3],sub=1,thick=.0014)

def oxford(head, style="oxford", armholes=False):
    # Ring rows follow the yoke, bust, hip and curved shirt tail.
    spec=[(.858,.212,.153,-.018),(.863,.212,.153,-.018),(.915,.211,.153,-.018),
          (1.01,.184,.137,-.021),(1.115,.186,.142,-.024),(1.205,.202,.154,-.022),
          (1.246,.206,.151,-.018),(1.304,.216,.143,-.013),(1.358,.224,.128,-.006),
          (1.401,.218,.095,.005),(1.430,.154,.08,.006),(1.448,.086,.076,.008)]
    if style=="blouse":
        spec=[(1.032,.154,.110,-.009),(1.036,.155,.111,-.009),(1.048,.160,.117,-.010),
              (1.077,.166,.127,-.012),(1.115,.171,.135,-.018),(1.205,.182,.151,-.023)]+spec[6:]
    seg=48
    def point(j,i):
        z,rx,ry,cy=spec[j]
        gap=.341+.41*smooth(1.26,1.448,z)
        a=gap+(TAU-2*gap)*i/seg
        if style!="oxford":
            # Keep the proven armscye; tailor only the front, neckline and hem.
            cut={"knit":0., "field":.07+.25*smooth(1.26,1.45,z), "blouson":.44,"blouse":.38*smooth(1.38,1.45,z)}[style]
            edge=min(i,seg-i)/seg
            a+=(cut-gap)*(1-smooth(0,.13,edge))*(1 if i<seg/2 else -1)
            hem=smooth(1.08,.86,z)
            z+=hem*{"knit":.063,"field":.025,"blouson":.085,"blouse":0.}[style]
            ry+=.014*max(0,cos(a))
            rx*=1+(-.062 if style=="blouson" else -.025 if style=="knit" else .014)*hem
        tail=(.030 if style=="oxford" else .004)*cos(2*a)*(1-smooth(.86,1.01,z))
        fold=(.0026*cos(9*a+.7*sin(8*z))+.0018*sin(15*a-5*z))*sin(pi*j/(len(spec)-1))
        neckdrop=.049*max(0,cos(a))**3*smooth(1.395,1.448,z)
        rear=max(0,-cos(a))
        back_ease=.020*rear*smooth(1.26,1.39,z)
        pleat=.005*math.exp(-((a-pi)/.12)**2)*smooth(1.36,1.30,z)
        return ((rx+fold)*sin(a),cy-(ry+fold)*cos(a)-.30*neckdrop+back_ease+pleat,z-tail-neckdrop)
    vs=[point(j,i) for j in range(len(spec)) for i in range(seg+1)]
    faces=[]
    idx=lambda j,i:j*(seg+1)+i
    low,high=6,9
    holes=[(6,15),(seg-15,seg-6)]
    for j in range(len(spec)-1):
        for i in range(seg):
            if low<=j<high and any(a<=i<b for a,b in holes): continue
            faces.append((idx(j,i),idx(j,i+1),idx(j+1,i+1),idx(j+1,i)))
    for side,(a,b) in zip((1,-1),holes):
        rim=([idx(low,i) for i in range(a,b)]+[idx(j,b) for j in range(low,high)]+
             [idx(high,i) for i in range(b,a,-1)]+[idx(j,a) for j in range(high,low,-1)])
        ys=[vs[k][1] for k in rim]; zs=[vs[k][2] for k in rim]
        yc=(min(ys)+max(ys))/2;zc=(min(zs)+max(zs))/2
        angles=[math.atan2((vs[k][2]-zc)/(max(zs)-zc),(vs[k][1]-yc)/(max(ys)-yc)) for k in rim]
        up=Vector((side*.91,0,.42)).normalized()
        def sleeve_ring(x,y,z,r,d):
            return [Vector((side*x,y,z))+Vector((0,1,0))*d*cos(t)+up*r*sin(t) for t in angles]
        for row in [(.229,.012,1.33,.082,.084),(.252,.019,1.285,.079,.079),(.288,.022,1.215,.068,.068),
                    (.316,.025,1.158,.063,.065),(.340,.032,1.102,.061,.060),(.354,.028,1.063,.057,.058),
                    (.365,.025,1.040,.054,.056),(.371,.024,1.022,.051,.052)]:
            ring=sleeve_ring(*row); nxt=list(range(len(vs),len(vs)+len(ring)));vs.extend(ring)
            faces.extend((rim[i],rim[(i+1)%len(rim)],nxt[(i+1)%len(rim)],nxt[i]) for i in range(len(rim)))
            rim=nxt
        rings=[]
        for length,r,d in [(-.004,.054,.056),(0,.056,.058),(.004,.057,.059),(.032,.055,.056),(.039,.053,.054),(.039,.047,.049),(.032,.047,.049)]:
            c=Vector((.359,.026,1.053))+Vector((.42,-.055,-.91))*length
            rings.append([arm_pose(p) for p in sleeve_ring(*c,r,d)])
        grid("Rolled double cuff "+str(side),rings,CUFF,True,1,thick=.001)
    body_count=len(spec)*(seg+1)
    shaped=[Vector(v).lerp(Vector(arm_pose(v)),smooth(1.20,1.32,v[2])) if i<body_count else arm_pose(v) for i,v in enumerate(vs)]
    shell=mesh("Oxford | integral sleeves and back yoke",shaped,faces,SHIRT,1,.0024)
    if style in ("knit","blouse"):
        bm=bmesh.new()
        bm.from_mesh(shell.data)
        bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=.00001)
        bm.to_mesh(shell.data)
        bm.free()
    # Fit the patch pocket directly to the shell.
    surf=shell.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    cloth_tree=BVHTree.FromPolygons([v.co for v in surf.vertices],[tuple(f.vertices) for f in surf.polygons])
    back_yoke=[]
    for t in np.linspace(-1,1,51):
        x=.185*t;z=1.337-.017*(1-t*t)
        hit=cloth_tree.ray_cast(Vector((x,.48,z)),Vector((0,-1,0)),.9)[0]
        if hit: back_yoke.append((x,hit.y+.00065,z))
    piping("Oxford | back yoke seam",back_yoke,.00095,SHIRT)
    pocket=[]
    for z in (1.177,1.181,1.197,1.250,1.266,1.269):
        row=[]
        for t in np.linspace(0,1,12):
            x=.083+.064*t
            zz=z+.012*abs(2*t-1)**1.8*(1-smooth(1.18,1.213,z))
            row.append((x,front_at(cloth_tree,x,zz)-.0021,zz))
        pocket.append(row)
    if style in ("oxford","field","blouse"):
        grid("Oxford | chest patch pocket",pocket,SHIRT,sub=1,thick=.001)
        piping("Oxford | turned pocket top",pocket[-1],.0009,CUFF)
        if style=="field":
            grid("Workwear | second utility pocket",[[(-x,y,z) for x,y,z in row] for row in pocket],SHIRT,sub=1,thick=.001)
    # Continuous folded collar with a support band and two shaped points.
    # The stand starts on the actual neckline. Trace the outer fold over the
    # shoulder cage to keep the back collar and the two front leaves connected.
    collar=[]
    for t in (0,.06,.22,.32,.39,.52,.74,.96,1):
        row=[]
        for i in np.linspace(0,seg,101):
            u=i/seg
            near=min(u,1-u)
            # Oxford points face the upper chest. Across the nape the fold is shorter.
            end=float(np.interp(near,[0,.026,.054,.10,.25,.5],[10.30,7.83,8.99,10.0,10.36,10.32]))
            f=smooth(.31,1,t)
            j=(len(spec)-1)*(1-f)+end*f
            lo=int(j)
            p=Vector(point(lo,i)).lerp(Vector(point(min(lo+1,len(spec)-1),i)),j-lo)
            rise=float(np.interp(t,[0,.22,.32,.52,1],[.0005,.011,.012,.008,.0025]))
            theta=.751+(TAU-1.502)*u
            p+=Vector((.0026*sin(theta)*f,-.0026*cos(theta)*f,rise))
            row.append(tuple(p))
        collar.append(row)
    if style in ("oxford","blouse"):
        grid("Oxford | continuous turned collar",collar,CUFF,sub=1,thick=.0018)
    else:
        # Bound crew neck, standing work collar or low bomber rib.
        height={"knit":.012,"field":.036,"blouson":.021}[style]
        def band(j,levels):
            rows=[]
            for dz,spread in levels:
                row=[]
                for i in np.linspace(0,seg,97):
                    x,y,z=point(j,i)
                    row.append((x*(1+spread),y*(1+spread),z+dz))
                rows.append(row)
            return rows
        binding=material("Jersey | ivory crew binding",(223,220,204),.91) if style=="knit" else CUFF
        grid("Bound neckline",band(11,[(-.004,.015),(0,.022),(height*.86,.012),(height,0)]),binding,sub=1,thick=.0018)
        grid("Structured hem",band(0,[(0,.012),(.002,.018),(.021,.012),(.023,.004)]),SHIRT,sub=1,thick=.0015)
    for side in ([] if style=="knit" else [1,-1]):
        strip=[]
        for j in range(len(spec)):
            p=Vector(point(j,0 if side==1 else seg))
            inner=Vector(point(j,.96 if side==1 else seg-.96))
            p.y-=.0017;inner.y-=.0018
            strip.append([tuple(p.lerp(inner,f)) for f in (0,.12,.87,1)])
        grid("Oxford | front placket "+str(side),strip,SHIRT,sub=1,thick=.0018)
        if style not in ("oxford","blouse"): piping("Zip facing", [row[0] for row in strip],.0018,CUFF)
        if side==1 and style in ("oxford","field","blouse"):
            centers=[]
            for j in (2,3,4,5,7,9):
                center=Vector(strip[j][0]).lerp(Vector(strip[j][-1]),.50);center.y-=.002
                centers.append(center)
            shirt_buttons(centers)
    if style=="blouse": return  # Closed placket and turned collar are a single garment.
    # A single continuous turned edge avoids intersections between the neckband and jersey.
    def tee_ring(z,rx,ry,cy,drop):
        row=[]
        for a in np.linspace(0,TAU,64,endpoint=False):
            front=max(0,cos(a));back=max(0,-cos(a))
            zz=z-drop*front**2-.017*back*smooth(1.36,1.43,z)
            p=Vector((rx*sin(a),cy-ry*cos(a)-.014*back*smooth(1.36,1.43,z),zz))
            if z>1.31 and front>.42:
                center=Vector((0,.008,zz));d=(p-center).normalized()
                hit=head.ray_cast(center+d*.28,-d,.31)[0]
                if hit:
                    radius=max((p-center).length,(hit-center).dot(d)+.004)
                    p=center+d*radius
            row.append(tuple(p))
        return row
    rings=[tee_ring(*r) for r in [(.965,.153,.106,-.009,0),(.982,.161,.109,-.010,0),
             (1.06,.159,.125,-.021,0),(1.21,.153,.134,-.023,0),(1.326,.150,.126,-.014,0),
             (1.40,.161,.101,.001,.010),(1.435,.092,.094,.004,.067),
             (1.438,.091,.093,.004,.067),(1.447,.083,.088,.004,.067),(1.449,.080,.086,.004,.067)]]
    tee=grid("Tee | tucked ivory jersey",rings,TEE,True,2,.002)
    if armholes:
        # Bind off both underarm openings before subdividing the cotton panels.
        cut_faces(tee,lambda p: abs(p.x)>.073 and p.z>1.18 and p.y>-.048)

def trousers():
    n=40
    vs=[];fs=[];rim={}
    for side in (1,-1):
        prev=[]
        for z,cx,cy,rx,ry in [(.094,.102,.006,.079,.094),(.097,.102,.006,.079,.094),(.108,.102,.008,.080,.094),
               (.128,.102,.010,.078,.094),(.146,.102,.010,.079,.094),(.169,.102,.012,.079,.091),(.194,.102,.014,.075,.088),(.216,.102,.015,.076,.086),(.26,.103,.020,.075,.085),(.39,.104,.018,.075,.089),
               (.462,.103,.004,.076,.087),(.489,.103,-.001,.076,.088),(.517,.103,-.005,.075,.087),(.546,.103,-.005,.076,.089),(.60,.099,-.008,.083,.092),(.70,.098,-.013,.091,.103),(.79,.098,-.012,.097,.112),
               (.85,.095,-.012,.096,.116)]:
            new=[]
            for i in range(n):
                a=TAU*i/n
                if z==.85:
                    x=side*(.19*max(0,sin(a)))
                    zz=z-.090*max(0,-sin(a))
                else:
                    ankle=.007*sin((z-.128)*107+2*sin(a)+.4*side)*math.exp(-((z-.149)/.055)**2)
                    knee=.006*sin((z-.48)*80+2*sin(a))*math.exp(-((z-.50)/.055)**2)
                    fold=ankle+knee
                    x=side*(cx+(rx+fold)*sin(a))
                    zz=z+.004*cos(3*a+.6)*max(0,(.21-z)/.12)-.054*max(0,-sin(a))*smooth(.70,.79,z)
                crease=.005*math.exp(-(sin(a)/.22)**2)*cos(a)*smooth(.10,.30,z)*smooth(.82,.63,z)
                y=cy-(ry+(fold if z<.85 else 0))*cos(a)-crease+.003*sin(3*a+.5)*math.exp(-((z-.16)/.06)**2)
                new.append(len(vs));vs.append((x,y,zz))
            if prev: fs.extend((prev[i],prev[(i+1)%n],new[(i+1)%n],new[i]) for i in range(n))
            prev=new
        rim[side]=prev
    prev=rim[1][:n//2+1]+rim[-1][n//2-1:0:-1]
    for z,rx,ry in [(.89,.193,.129),(.935,.187,.125),(.97,.175,.119),(.985,.173,.117)]:
        new=[]
        for i in range(n):
            a=TAU*i/n;new.append(len(vs));vs.append((rx*sin(a),-.012-ry*cos(a),z))
        fs.extend((prev[i],prev[(i+1)%n],new[(i+1)%n],new[i]) for i in range(n));prev=new
    pants=mesh("Trouser | two straight legs with saddle seam",vs,fs,PANTS,2,.002)
    bm=bmesh.new();bm.from_mesh(pants.data)
    bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=.00001)
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(pants.data);bm.free()
    def waist(z,rx,ry):
        return [(rx*sin(a),-.012-ry*cos(a),z) for a in np.linspace(0,TAU,64,endpoint=False)]
    grid("Trouser | waistband",[waist(*r) for r in [(.955,.181,.124),(.958,.181,.124),(.984,.175,.119),(.987,.173,.118)]],PANTS,True,1,.002)
    grid("Trouser | woven belt",[waist(*r) for r in [(.958,.182,.126),(.960,.182,.126),(.978,.178,.122),(.981,.177,.122)]],BELT,True,1,.0015)
    piping("Trouser | satin buckle",[(-.014,-.139,.960),(.015,-.139,.960),(.015,-.137,.979),(-.014,-.137,.979),(-.014,-.139,.960)],.0022,material("Buckle | brushed pewter",(107,111,110),.48))

    # Fine pressed creases, fly and pocket mouths follow the trouser rather than
    # hovering in front of it, including the curved upper-thigh transition.
    geom=pants.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    tree=BVHTree.FromPolygons([v.co for v in geom.vertices],[tuple(f.vertices) for f in geom.polygons])
    seam=material("Trouser | charcoal welt",(75,76,73),.83)
    for side in [-1,1]:
        path=[]
        for t in np.linspace(0,1,15):
            x=side*(.116+.048*t)
            z=.953-.106*t
            path.append((x,front_at(tree,x,z)-.0011,z))
        piping("Trouser | slash pocket welt",path,.0017,seam)
    fly=[]
    for t in np.linspace(0,1,16):
        x=.019*(1-smooth(.66,1,t));z=.952-.113*t
        fly.append((x,front_at(tree,x,z)-.0008,z))
    piping("Trouser | fly topstitch",fly,.0009,seam)

def cut_faces(obj,predicate):
    bm=bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.delete(bm,geom=[f for f in bm.faces if predicate(f.calc_center_median())],context="FACES")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def sneakers(side, formal=False):
    # Longitudinal last sections run from heel to toe. Eyestays, laces and
    # the toe overlay all use the same curved vamp surface.
    last=np.array([[.103,.001,.030],[.100,.012,.073],[.094,.037,.095],[.081,.051,.111],[.052,.057,.126],
                   [.014,.059,.134],[-.024,.057,.131],[-.056,.058,.112],[-.092,.062,.087],
                   [-.129,.064,.064],[-.157,.061,.056],[-.178,.052,.051],[-.192,.036,.048],[-.199,.009,.041],[-.202,.001,.029]])
    def space(x,y,z):
        a=side*.11
        if formal:
            x*=.91
            y*=1.06
            z-=.009*smooth(.004,.03,z)
        return (.102*side+x*cos(a)-y*sin(a),y*cos(a)+x*sin(a),z)
    def measure(y,col):
        return float(np.interp(-y,-last[:,0],last[:,col]))
    def upper(y,u,lift=0):
        cross=max(0,1-abs(u)**2.8)**.50
        w=measure(y,1);h=measure(y,2)
        return space(u*w,y,.028+(h-.028)*cross+lift)
    upper_rows=[[upper(y,u) for u in np.linspace(-1,1,29)] for y in last[:,0]]
    grid("Sneaker | leather upper "+str(side),upper_rows,LEATHER,sub=2,thick=.0025)
    outline=[(w,y) for y,w,h in last]+[(-w,y) for y,w,h in reversed(last)]
    def sole_ring(z,inflate):
        return [space(x*inflate,y*inflate,z+.004*smooth(-.13,-.20,y)) for x,y in outline]
    grid("Sneaker | cupsole "+str(side),[sole_ring(z,k) for z,k in [(0,.979),(.002,1.012),(.007,1.044),(.025,1.042),(.030,1.025),(.032,1.002)]],SOLE,True,2,cap=True)
    grid("Sneaker | welt "+str(side),[sole_ring(z,k) for z,k in [(.007,1.044),(.009,1.047),(.0105,1.044)]],RUBBER,True,1,.0008)
    toe=[]
    for t in np.linspace(0,1,13):
        toe.append([upper(-.201+.067*t+.009*t*(1-u*u),u,.0016) for u in np.linspace(-.988,.988,25)])
    grid("Sneaker | toe overlay "+str(side),toe,SUEDE,sub=1,thick=.0014)
    piping("Sneaker | toe saddle stitch "+str(side),toe[-1],.0008,TONGUE)
    grid("Sneaker | padded tongue "+str(side),[[upper(y,u,.003) for u in np.linspace(-.50,.50,13)]
         for y in np.linspace(-.116,.028,15)],TONGUE,sub=1,thick=.003)
    for s in [-1,1]:
        grid("Sneaker | eyestay "+str((side,s)),[[upper(y,u*s,.0045) for u in np.linspace(.33,.78,9)]
             for y in np.linspace(-.116,.005,14)],SUEDE,sub=1,thick=.002)
    for j,y in enumerate(np.linspace(-.117,-.062,5)):
        for twist in [-1,1]:
            points=[upper(y+twist*.0064*u/.4,u,.008+(.0012 if twist==1 else 0)) for u in np.linspace(-.42,.42,9)]
            piping("Sneaker | flat cross lace "+str((side,j,twist)),points,.0012 if formal else .0024,LACE)
    for sidewall in [-1,1]:
        grid("Sneaker | heel quarter "+str((side,sidewall)),[[upper(y,sidewall*u,.0018) for u in np.linspace(.62,.987,10)]
            for y in np.linspace(.089,.045,10)],SUEDE,sub=1,thick=.0012)

def fabric_uv(obj):
    # World-scale box projection only on textiles, whose low-contrast tile is periodic.
    if obj.data.uv_layers or not any(m in [SHIRT,CUFF,TEE,PANTS] for m in obj.data.materials): return
    uv=obj.data.uv_layers.new(name="Cloth grain")
    for f in obj.data.polygons:
        nx,ny,nz=map(abs,f.normal)
        axes=(0,1) if nz>max(nx,ny) else (1,2) if nx>ny else (0,2)
        for i in f.loop_indices:
            co=obj.data.vertices[obj.data.loops[i].vertex_index].co
            uv.data[i].uv=(co[axes[0]]*25,co[axes[1]]*25)

def source_objects(source, group_name=GROUP, body_name="GEO-body_male_stylized"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    with bpy.data.libraries.load(str(source),link=False) as (library, target):
        if group_name not in library.collections: raise ValueError(group_name+" missing")
        target.collections=[group_name]
    group=target.collections[0]
    objects=list(group.all_objects)
    body=next(o for o in objects if o.name==body_name)
    # Matrices are evaluated after linking; the library is removed before saving.
    bpy.context.scene.collection.children.link(group)
    bpy.context.view_layer.update()
    return group,body,[o for o in objects if ".eye." in o.name]

def make_materials(palette=None):
    global SHIRT,CUFF,TEE,PANTS,BELT,BUTTON,LEATHER,SOLE,SUEDE,TONGUE,RUBBER,LACE,BROW,HAIR
    palette=palette or {}
    SHIRT=weave("Oxford_blue_grey",palette.get("coat",(91,119,143)))
    CUFF=weave("Oxford_reverse",palette.get("rib",(109,133,150)))
    TEE=weave("Cotton_ecru",palette.get("tee",(228,219,195)))
    PANTS=weave("Charcoal_twill",palette.get("pants",(63,67,68)))
    BELT=material("Belt | umber black",(62,53,44))
    BUTTON=material("Smoky corozo",(95,109,112),.36)
    LEATHER=material("Sneaker | chalk",(224,222,209),.53)
    SOLE=material("Sole | bone",(203,200,182),.65)
    RUBBER=material("Foxing | pebble",(169,169,155))
    SUEDE=material("Sneaker | warm grey suede",(182,184,178),.87)
    TONGUE=material("Sneaker | tongue canvas",(199,202,192))
    LACE=material("Flat cotton laces",(231,225,204))
    BROW=material("Sculpt brow | warm black",(58,44,37))
    HAIR=[material("Hair | "+name,c,.67) for name,c in [
        ("root",(39,33,32)),("espresso",(44,36,33)),("umber",(45,37,35)),("shadow",(41,35,34))]]

def export_preview(path):
    # Simplify evaluated geometry, then consolidate like materials for the static preview.
    # The blend retains independent editable parts and the original subdivision cages.
    deps=bpy.context.evaluated_depsgraph_get()
    batches={}
    for src in parts:
        geo=bpy.data.meshes.new_from_object(src.evaluated_get(deps),depsgraph=deps)
        obj=bpy.data.objects.new("Preview "+src.name,geo)
        bpy.context.scene.collection.objects.link(obj)
        obj.matrix_world=src.matrix_world.copy()
        batches.setdefault(geo.materials[0].name,[]).append(obj)
    export_objects=[]
    for name,objs in batches.items():
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objs: obj.select_set(True)
        obj=objs[0]
        bpy.context.view_layer.objects.active=obj
        if len(objs)>1: bpy.ops.object.join()
        obj.name=name.replace(" | ","_")
        if name != BUTTON.name:
            mod=obj.modifiers.new("Static preview simplification","DECIMATE")
            mod.ratio=.32 if name.startswith(("Skin","Eyes","Sculpt brow")) else .24 if name.startswith("Hair") else .18
            mod.use_collapse_triangulate=True
        export_objects.append(obj)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in export_objects: obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",use_selection=True,export_apply=True,export_animations=False,
                              export_cameras=False,export_lights=False,export_yup=True,export_extras=False)
    for obj in export_objects: bpy.data.objects.remove(obj,do_unlink=True)

def audit_export(folder,stats):
    # Test the actual exported triangles after reopening the GLB.
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(folder/"protagonist_semi_stylized.glb"))
    sc=stats["scale"]
    trees={}; bounds={}
    for obj in bpy.context.scene.objects:
        if obj.type!="MESH":continue
        obj.data.calc_loop_triangles()
        verts=[obj.matrix_world@v.co for v in obj.data.vertices]
        tris=[tuple(t.vertices) for t in obj.data.loop_triangles]
        name=obj.data.materials[0].name
        trees[name]=BVHTree.FromPolygons(verts,tris,all_triangles=True)
        bounds[name]=[[min(v[i] for v in verts) for i in range(3)],[max(v[i] for v in verts) for i in range(3)]]
    def tree(name):return next(t for n,t in trees.items() if n.startswith(name))
    def depth(k,x,z):
        hit=tree(k).ray_cast(Vector((x,-.5,z)),Vector((0,1,0)),1)[0]
        return hit.y if hit else 9
    report={}
    # For the front camera, measure the top of the visible aperture on the iris meridian.
    radius=.33*.041*sc
    for side in [-1,1]:
        x=.043*side*sc; center=1.62745*sc; upper=center+radius
        visible=[z for j in range(601) if (z:=upper-2*radius*j/600) and depth("Eyes",x,z)<depth("Skin",x,z)]
        report[str(side)]={"upper_iris_occluded_percent":round(100*(upper-max(visible))/(2*radius),2),"lower_iris_occluded_percent":round(100*(min(visible)-(center-radius))/(2*radius),2)}
    report["height_m"]=max(b[1][2] for b in bounds.values())-min(b[0][2] for b in bounds.values())
    # Compare the outermost front on rays around the closed part of the shirt.
    # Exclude the deliberate open placket, the shirt hem cutaway and the cuffs.
    def radial(name,theta,z):
        direction=Vector((math.sin(theta),-math.cos(theta),0))
        origin=Vector((0,-.015*sc,z*sc))+direction*.75
        hit=tree(name).ray_cast(origin,-direction,1.5)[0]
        return (origin-hit).length if hit else 9.0
    regions={}
    for name,inner,levels in [("lateral_hip","Charcoal_twill",[.914,.930,.944]),("closed_torso","Cotton_ecru",[1.01,1.075,1.12,1.18,1.235,1.27,1.31,1.345])]:
        tests=0;outside=[]
        for z in levels:
            for deg in range(48,313,2):
                angle=math.radians(deg)
                coat=radial("Oxford_blue_grey",angle,z)
                inside=radial(inner,angle,z)
                if inside==9:continue
                tests+=1
                if inside+.0005<coat:outside.append([deg,z,round((coat-inside)*1000,2)])
        regions[name]={"rays_with_underlayer":tests,"outer_layer_breaches":outside}
    back=[]
    back_rays=0
    for z in [1.36,1.375,1.39,1.405,1.42,1.431]:
        for deg in range(105,256,2):
            angle=math.radians(deg)
            shell=min(radial("Oxford_blue_grey",angle,z),radial("Oxford_reverse",angle,z))
            inside=min(radial("Skin",angle,z),radial("Cotton_ecru",angle,z))
            if inside==9:continue
            back_rays+=1
            if inside+.0005<shell: back.append([deg,z,round((shell-inside)*1000,2)])
    regions["back_yoke_and_neck"]={"rays_with_underlayer":back_rays,"outer_layer_breaches":back}
    report["coverage"]=regions
    report["skin_lowest_m"]=bounds[next(n for n in bounds if n.startswith("Skin"))][0][2]
    report["parts_bounds_m"]=bounds
    (folder/"surface_audit.json").write_text(json.dumps(report,indent=2))
    if abs(report["height_m"]-1.78)>.0005: raise ValueError("Unexpected GLB height")
    for side in ("-1","1"):
        if not 15<=report[side]["upper_iris_occluded_percent"]<=20: raise ValueError("Upper lid coverage: "+side)
    for name,region in regions.items():
        if not region["rays_with_underlayer"] or region["outer_layer_breaches"]: raise ValueError("Coverage inspection: "+name)

def main():
    global OUT
    args=argparse.ArgumentParser(description=__doc__)
    args.add_argument("--source",type=Path,default=BUNDLE)
    args.add_argument("--output-dir",type=Path,default=OUT)
    args.add_argument("--draft",action="store_true")
    cfg=args.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    OUT=cfg.output_dir.resolve()
    OUT.mkdir(parents=True,exist_ok=True)
    import shutil
    shutil.copyfile(ROOT/"tests/review_stylized_protagonist.gd",OUT/"compare.gd")
    start=time.monotonic()
    group,body,ocular=source_objects(cfg.source)
    x0=sum((body.matrix_world@Vector(body.bound_box[i])).x for i in (0,6))/2
    make_materials()
    head=head_and_hands(body,x0)
    eyes(ocular,x0,head)
    haircut(head)
    oxford(head)
    trousers()
    for s in [-1,1]: sneakers(s)
    for obj in list(group.all_objects): bpy.data.objects.remove(obj,do_unlink=True)
    bpy.data.collections.remove(group)
    for obj in parts: fabric_uv(obj)
    root=bpy.data.objects.new("Graduate | 178 cm",None)
    bpy.context.scene.collection.objects.link(root)
    deps=bpy.context.evaluated_depsgraph_get()
    zs=[]
    for obj in parts:
        ev=obj.evaluated_get(deps)
        zs.extend((ev.matrix_world@v.co).z for v in ev.data.vertices)
    scale=1.78/(max(zs)-min(zs))
    for obj in parts: obj.parent=root
    root.scale=(scale,)*3
    root.location.z=-min(zs)*scale
    bpy.ops.object.select_all(action="DESELECT")
    for obj in [root,*parts]: obj.select_set(True)
    bpy.context.view_layer.objects.active=root
    glb=OUT/"protagonist_semi_stylized.glb"
    export_preview(glb)
    camera=studio({"min":[0,0,0]})
    bpy.data.objects["review_floor"].location.z=-.00015
    scene=bpy.context.scene
    scene.render.resolution_x,scene.render.resolution_y=1152,1440
    scene.cycles.samples=16
    scene.render.threads_mode="FIXED";scene.render.threads=8
    studio_target=(0,0,.89)
    views=[("front",(0,-4.5,1.06),studio_target,2.01),("three_quarter",(2.48,-4,1.20),studio_target,2.01),
           ("side",(4.5,0,1.04),studio_target,2.01),("back",(0,4.5,1.05),studio_target,2.01),
           ("face",(.16,-2.5,1.64*scale),(0,-.035,1.63*scale),.45)]
    bpy.context.preferences.filepaths.save_version=0
    camera.location=views[1][1];aim(camera,studio_target);camera.data.ortho_scale=2.01
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT/"protagonist_semi_stylized.blend"))
    for name,pos,target,size in views:
        if cfg.draft and name not in ("front","face"): continue
        camera.location=pos;camera.data.ortho_scale=size;aim(camera,target)
        scene.render.resolution_percentage=40 if cfg.draft else 100
        scene.cycles.samples=4 if cfg.draft else 16
        scene.render.filepath=str(OUT/(name+".png"))
        bpy.ops.render.render(write_still=True)
    raw=glb.read_bytes();doc=json.loads(raw[20:20+struct.unpack_from("<I",raw,12)[0]])
    primitives=[p for m in doc["meshes"] for p in m["primitives"]]
    stats={"source":str(cfg.source),"collection":GROUP,"source_sha256":hashlib.sha256(cfg.source.read_bytes()).hexdigest(),
           "blender":bpy.app.version_string,"license":"CC0 1.0 (Blender Human Base Meshes v1.4.1)","height_m":1.78,"scale":scale,
           "mesh_objects":len(doc["meshes"]),"vertices":sum(doc["accessors"][p["attributes"]["POSITION"]]["count"] for p in primitives),
           "triangles":sum(doc["accessors"][p["indices"]]["count"]//3 for p in primitives),"images":[i["name"] for i in doc["images"]],
           "glb_bytes":len(raw),"glb_sha256":hashlib.sha256(raw).hexdigest(),"seconds_including_stills":round(time.monotonic()-start,2),
           "draft":cfg.draft}
    audit_export(OUT,stats)
    stats["seconds_including_stills"]=round(time.monotonic()-start,2)
    (OUT/"build.json").write_text(json.dumps(stats,indent=2)+"\n")
    print("STYLIZED_BUILD",stats)

if __name__=="__main__": main()
