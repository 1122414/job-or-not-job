"""Small glTF surfaces for the graduate. Author in millimetres, +Y up and +Z forward."""
from collections import defaultdict
from pathlib import Path
import struct
import sys
import zlib

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import build_characters as mh

SOURCE = ROOT / "production/characters/cc0-2026-09-29"
DESIGN = ROOT / "production/characters/graduate"
OUT = ROOT / "build/graduate-20261230-run"


def unit(a):
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-10)


def smooth(a, b, x):
    w = np.clip((x-a)/(b-a), 0., 1.)
    return w*w*(3-2*w)


def gauss(x, center, width):
    return np.exp(-((x-center)/width)**2)


def mix(a, b, f):
    return a + (b-a)*f


def linear(rgb):
    v = np.array(rgb, float) / 255.
    return np.where(v <= .04045, v/12.92, ((v+.055)/1.055)**2.4)


def normals(v, f):
    a,b,c = v[f].transpose(1,0,2)
    face = unit(np.cross(b-a,c-a))
    n = np.zeros_like(v, dtype=float)
    for j in range(3):
        np.add.at(n,f[:,j],face)
    return unit(n)


def tangent_basis(v, tri, uv, n):
    """Average chart derivatives at shared vertices. Keep mirrored UVs separate."""
    a,b,c = tri.T
    p,q = v[b]-v[a],v[c]-v[a]
    s,t = uv[b]-uv[a],uv[c]-uv[a]
    det = s[:,0]*t[:,1]-s[:,1]*t[:,0]
    weight = np.sign(det)*np.linalg.norm(np.cross(p,q),axis=1)
    direction = unit(p*t[:,1,None]-q*s[:,1,None])*weight[:,None]
    across = unit(q*s[:,0,None]-p*t[:,0,None])*weight[:,None]
    tangent,bitangent = np.zeros_like(n),np.zeros_like(n)
    for idx in (a,b,c):
        np.add.at(tangent,idx,direction)
        np.add.at(bitangent,idx,across)
    tangent -= n*np.sum(n*tangent,axis=1,keepdims=True)
    # Degenerate charts occur inside the rolled hem and along narrow trim.
    flat = np.linalg.norm(tangent,axis=1)<1.e-8
    axis = np.eye(3)[np.argmin(abs(n[flat]),axis=1)]
    tangent[flat] = np.cross(axis,n[flat])
    tangent = unit(tangent)
    sign = np.sum(np.cross(n,tangent)*bitangent,axis=1)
    return np.column_stack((tangent,np.where(sign<0,-1.,1.)))


def project(v,tri,xy):
    """Parallel projection onto the front surface, retaining barycentric attachments."""
    x,y,_ = v[tri].transpose(2,0,1)
    lo,hi = xy.min(0),xy.max(0)
    subset = tri[(y.max(1)>=lo[1])&(y.min(1)<=hi[1])&(x.max(1)>=lo[0])&(x.min(1)<=hi[0])]
    a,b,c = v[subset][...,:2].transpose(1,0,2)
    edges = np.stack([b-a,c-a],axis=-1)
    keep = abs(np.linalg.det(edges))>1.e-6
    subset = subset[keep]
    bary = np.einsum('tij,ptj->pti',np.linalg.inv(edges[keep]),xy[:,None]-a[keep])
    bary = np.concatenate([1-bary.sum(2,keepdims=True),bary],axis=-1)
    depth = np.einsum('ptj,tj->pt',bary,v[subset,2])
    depth[np.min(bary,2)<-1.e-6] = -np.inf
    pick = depth.argmax(1)
    if not np.isfinite(depth.max(1)).all():
        raise ValueError("A surface attachment missed the mesh")
    return subset[pick],bary[np.arange(len(xy)),pick]


def patch(rows, columns, flip=False, wrap=False):
    j = np.arange(columns if wrap else columns-1)
    k = np.arange(rows-1)[:,None] * columns
    a, b = (k+j).ravel(), (k+(j+1)%columns).ravel()
    faces = np.stack([a,b,a+columns,b,b+columns,a+columns],1).reshape(-1,3)
    return faces[:,::-1] if flip else faces


def path(points, t):
    """Uniform Catmull-Rom with terminal tangents at the first and last control point."""
    points = np.asarray(points)
    p = np.concatenate([[2*points[0]-points[1]],points,[2*points[-1]-points[-2]]])
    k = np.clip(t,0,1)*(len(points)-1)
    i = np.minimum(k.astype(int),len(points)-2)
    u = (k-i)[...,None]
    a,b,c,d = (p[i+j] for j in range(4))
    return b + .5*u*(c-a + u*(2*a-5*b+4*c-d+u*(3*(b-c)+d-a)))


def png(pixels):
    """Encode a procedural surface tile without an external image dependency."""
    def chunk(tag, data):
        return struct.pack('>I',len(data))+tag+data+struct.pack('>I',zlib.crc32(tag+data))
    h,w,ch = pixels.shape
    hdr = struct.pack('>IIBBBBB',w,h,8,{3:2,4:6}[ch],0,0,0)
    rows = np.clip(pixels,0,255).astype('u1').reshape(h,-1)
    data = np.pad(rows,((0,0),(1,0))).tobytes()
    return b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',hdr)+chunk(b'IDAT',zlib.compress(data,9))+chunk(b'IEND',b'')


def noise(rng, tiles, size):
    """Periodic smooth value noise, sampled at the requested tile resolution."""
    def axis(count):
        k = np.arange(size)*(count/size)
        a = k.astype(int)
        return a,(a+1)%count,smooth(0.,1.,k-a).astype('f')

    rows,columns = (tiles,tiles) if isinstance(tiles,int) else tiles
    source = rng.standard_normal((rows,columns),dtype=np.float32)
    a,b,t = axis(columns)
    r = mix(source[:,a],source[:,b],t)
    a,b,t = axis(rows)
    return mix(r[a],r[b],t[:,None])


def relief(height, strength):
    """Tangent-space detail from a tile whose positive v points down."""
    dx = np.roll(height,1,1)-np.roll(height,-1,1)
    dy = np.roll(height,1,0)-np.roll(height,-1,0)
    return (unit(np.stack((dx,dy,np.full_like(dx,2./strength)),axis=2))+1)*127.5+.5


def weights(influences):
    names = list(influences)
    w = np.stack(np.broadcast_arrays(*influences.values()),axis=-1).reshape(-1,len(names))
    # Keep the four strongest positive influences, stable when two are identical.
    j = np.array([mh.index[n] for n in names])
    order = np.argsort(-w,axis=1,kind="stable")[:,:4]
    values = np.take_along_axis(w,order,axis=1)
    if np.min(values)<-1e-8 or np.min(values.sum(1))<=0:
        raise ValueError("Invalid joint weights")
    values = np.maximum(values,0)
    fill = ((0,0),(0,4-order.shape[1]))
    return np.pad(j[order],fill),np.pad(values/values.sum(1,keepdims=True),fill)


def native(ids, skin):
    joints = np.zeros((len(ids),4),int)
    values = np.zeros_like(joints,float)
    for k,i in enumerate(ids):
        for slot,(bone,value) in enumerate(sorted(skin[i].items(),key=lambda item:-item[1])[:4]):
            joints[k,slot] = bone
            values[k,slot] = value
    if np.min(values)<0 or np.min(values.sum(1))<=0:
        raise ValueError("Invalid source skin")
    return joints,values/values.sum(1,keepdims=True)


class Model(mh.GLTF):
    def __init__(self):
        super().__init__()
        self.doc['asset']['generator'] = 'Today Off | Graduate study 03'
        self.doc['asset']['copyright'] = 'Original overshirt, tee, groom and sneakers. MakeHuman hm08 CC0 base, rig and adapted trousers.'
        self.parts = defaultdict(list)
        self.materials = {}
        self.swatches = {}

    def accessor(self, values, fmt, kind, component):
        size = {'VEC3':3,'VEC4':4,'MAT4':16,'VEC2':2,'SCALAR':1}[kind]
        a = np.asarray(values,dtype='<'+fmt).reshape(-1,size)
        if not np.isfinite(a).all():
            raise ValueError("Nonfinite accessor")
        info = dict(bufferView=self.view(a.tobytes()),componentType=component,type=kind,count=len(a))
        if kind in ('VEC3','SCALAR'):
            info.update(min=a.min(0).tolist(),max=a.max(0).tolist())
        self.doc['accessors'].append(info)
        return len(self.doc['accessors'])-1

    def tile(self, name, pixels):
        image = len(self.doc['images'])
        self.doc['images'].append(dict(name=name,bufferView=self.view(png(pixels)),mimeType='image/png'))
        self.doc['textures'].append(dict(source=image))
        return len(self.doc['textures'])-1

    def mat(self,name,color,rough=.67,tex=None,normal=None,mask=None,two=False,metal=0.,finish=None):
        i = self.material(name,color=[*linear(color),1.],roughness=rough,double_sided=two)
        item = self.doc['materials'][i]
        pbr = item['pbrMetallicRoughness']
        pbr['metallicFactor'] = metal
        if tex is not None:
            pbr['baseColorTexture'] = {'index':tex}
        elif normal is None and finish is None:
            self.swatches[name] = color
        if finish is not None:
            pbr['metallicRoughnessTexture'] = {'index':finish}
        if normal is not None:
            item['normalTexture'] = {'index':normal}
        if mask is not None:
            item.update(alphaMode='MASK',alphaCutoff=mask)
        self.materials[name] = i
        return name

    def add(self,name,mat,v,f,skin,uv=None,color=None,morph=None,n=None):
        v = np.asarray(v,float).reshape(-1,3)
        f = np.asarray(f,int).reshape(-1,3)
        if isinstance(skin,str):
            skin = weights({skin:1.})
        elif callable(skin):
            skin = skin(v)
        j,w = [np.broadcast_to(q,(len(v),4)) for q in skin]
        if uv is None:
            uv = v[:,[0,1]] * [.002,-.002]
        if color is None:
            color = 1.
        if n is None:
            n = normals(v,f)
        self.parts[name,mat].append((v,f,j,w,np.asarray(uv).reshape(-1,2),
                                    np.broadcast_to(color,v.shape),np.reshape(n,(-1,3)),morph or {}))

    def grid(self,name,mat,p,skin,flip=False,wrap=False,**kwargs):
        rows,cols,_ = p.shape
        self.add(name,mat,p,patch(rows,cols,flip,wrap),skin,**kwargs)

    def cord(self,name,mat,points,radius,skin,sides=6,color=None):
        p = np.asarray(points)
        d = unit(np.gradient(p,axis=0))
        basis = np.eye(3)[np.argmin(np.max(np.abs(d),axis=0))]
        u = unit(np.cross(d,basis))
        t = np.arange(sides)*np.pi*2/sides
        offset = u[:,None,:]*np.cos(t)[None,:,None] + np.cross(d,u)[:,None,:]*np.sin(t)[None,:,None]
        grid = p[:,None,:]+np.asarray(radius).reshape(-1,1,1)*offset
        self.grid(name,mat,grid,skin,wrap=True,color=color,n=offset)

    def assemble(self):
        # The editor generates missing tangents even on solid trims. Give
        # those surfaces UVs in one editable sRGB palette. Keep samples away
        # from cell boundaries when the texture is filtered or compressed.
        slots = {name:i for i,name in enumerate(self.swatches)}
        if slots:
            width = 1 << (len(slots)-1).bit_length()
            strip = np.array(list(self.swatches.values()))[None]
            strip = np.pad(strip,((0,0),(0,width-len(slots)),(0,0)),mode='edge')
            palette = self.tile("Detail colours",strip.repeat(16,0).repeat(16,1))
            for material in slots:
                pbr = self.doc['materials'][self.materials[material]]['pbrMetallicRoughness']
                pbr['baseColorFactor'] = [1.,1.,1.,1.]
                pbr['baseColorTexture'] = {'index':palette}
        for (name,material),parts in self.parts.items():
            vertices,faces,joints,skin,uv,color,n,morphs = zip(*parts)
            offsets = np.cumsum([0]+[len(p) for p in vertices])
            tri = np.concatenate([f+k for f,k in zip(faces,offsets)])
            v,j,w,t,c,normal = [np.concatenate(a) for a in (vertices,joints,skin,uv,color,n)]
            j = np.where(w.astype("<f")==0.,0,j)
            # UV islands share a geometric normal across seams, even while
            # the eyelids and lips deform. Never weld unrelated hair cards.
            shared = name in ('Face','body','Charcoal_twill','Oxford','Sleeves','Rolled cuffs','Collar')
            if shared:
                _,unique,inverse = np.unique(np.round(v,5),axis=0,return_index=True,return_inverse=True)
                inverse = inverse.ravel()
                normal = normals(v[unique],inverse[tri])[inverse]
            # UVs are a separate chart from position and normal, including cloth panels.
            surface = self.doc['materials'][self.materials[material]]
            if material in slots:
                t = .48+.04*(t-t.min(0))/np.maximum(np.ptp(t,axis=0),1.e-6)
                t[:,0] = (slots[material]+t[:,0])/width
            attrs = {}
            for key,data,kind in [('POSITION',v*.001,'VEC3'),('NORMAL',normal,'VEC3'),('TEXCOORD_0',t,'VEC2'),
                                  ('JOINTS_0',j,'VEC4'),('WEIGHTS_0',w,'VEC4')]:
                if key=='TEXCOORD_0' and material in slots:
                    attrs[key] = self.accessor(np.rint(data*65535),'H',kind,5123)
                    self.doc['accessors'][attrs[key]]['normalized'] = True
                elif key=='JOINTS_0':
                    compact = data.max()<=255
                    attrs[key] = self.accessor(data,'B' if compact else 'H',kind,5121 if compact else 5123)
                else:
                    attrs[key] = self.accessor(data,'f',kind,5126)
            if 'normalTexture' in surface:
                tangent = tangent_basis(v,tri,t,normal)
                attrs['TANGENT'] = self.accessor(tangent,'f','VEC4',5126)
            if not np.allclose(c,1):
                # Normalized RGBA8 keeps vertex elements aligned to four bytes.
                rgba = np.column_stack((np.rint(np.clip(c,0,1)*255),np.full(len(c),255)))
                attrs['COLOR_0'] = self.accessor(rgba,'B','VEC4',5121)
                self.doc['accessors'][attrs['COLOR_0']]['normalized'] = True
            # The largest representable index is reserved for primitive restart.
            small = tri.max()<65535
            indices = self.accessor(tri,'H' if small else 'I','SCALAR',5123 if small else 5125)
            primitive = dict(indices=indices,attributes=attrs,material=self.materials[material])
            mesh = dict(name=name,primitives=[primitive])
            keys = list(morphs[0])
            if keys:
                mesh.update(weights=[0.]*len(keys),extras={'targetNames':keys})
                targets = []
                for key in keys:
                    delta = np.concatenate([m[key] for m in morphs])
                    if shared:
                        dn = normals((v+delta)[unique],inverse[tri])[inverse]-normal
                    else:
                        dn = normals(v+delta,tri)-normal
                    targets.append(dict(POSITION=self.accessor(delta*.001,'f','VEC3',5126),
                                        NORMAL=self.accessor(dn,'f','VEC3',5126)))
                primitive['targets'] = targets
            self.doc['scenes'][0]['nodes'].append(len(self.doc['nodes']))
            self.doc['nodes'].append(dict(name=name,mesh=len(self.doc['meshes']),skin=0))
            self.doc['meshes'].append(mesh)
            def set_target(accessor, target):
                view = self.doc['accessors'][accessor]['bufferView']
                self.doc['bufferViews'][view]['target'] = target
            set_target(primitive['indices'],34963)
            for group in [attrs,*primitive.get('targets',[])]:
                for accessor in group.values():
                    set_target(accessor,34962)
        # Leaf nodes with an empty children array violate the glTF schema.
        for node in self.doc['nodes']:
            if node.get("children")==[]:
                del node['children']
