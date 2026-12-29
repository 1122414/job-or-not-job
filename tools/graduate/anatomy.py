"""Fit the hm08 young-adult head to the selected reference. Preserve the native hand topology."""
import json
import numpy as np

from surface import SOURCE, gauss, mh, mix, native, patch, smooth, unit
from build_character_cast import facial_shapes, attachment_morphs


def configure():
    profiles = json.loads((SOURCE / 'recipes.json').read_text())
    hero = next(x for x in profiles['characters'] if x['id']=='protagonist')
    raw = SOURCE / 'source'
    mh.configure(raw, {raw/'targets'/k:v for k,v in hero['shape'].items()}, hero['scale'])
    faces = [item for item in mh.base_faces if item[0]=='body']
    return facial_shapes(raw,profiles,faces)


def mm(vertices):
    return np.array(list(map(mh.convert,vertices)))*1000


def sculpt(vertices):
    x,y,z = vertices.T
    a = abs(x)
    face = smooth(60,124,z)*smooth(1465,1495,y)
    orbit = gauss(a,31,16)*gauss(y,1611,10)*face
    lip = gauss(y,1535,16)*gauss(x,0,25)*face
    nose = gauss(x,0,12)*gauss(y,1578,28)*face
    # Draw the outer canthus outwards, lift the upper lid and soften the orbital roll.
    dx = (a-31)*.15*gauss(a,31,17)*gauss(y,1611,13)*face
    dx -= a*.028*gauss(y,1540,39)*smooth(21,55,a)*smooth(18,85,z)
    dx -= a*.045*gauss(y,1568,16)*gauss(a,15,11)*face
    dx += a*.087*lip
    dy = .42*orbit*np.tanh((y-1611)/2.)
    dy += 1.95*gauss(y,1533,9)*(-np.tanh((y-1534)/1.35))*gauss(x,0,20)*face
    dy += 2.8*smooth(12,20,a)*gauss(y,1536,9)*gauss(a,19,10)*face
    dy += .9*gauss(a,44,8)*gauss(y,1611,8)*face
    dz = 6.8*nose + 1.5*gauss(x,0,9)*gauss(y,1605,15)*face
    dz -= 3.2*lip + 1.4*gauss(y,1542,6)*lip
    dz += 4.1*gauss(y,1504,18)*gauss(x,0,26)*face
    dz += 1.45*gauss(y,1591,18)*gauss(a,46,20)*face
    dz -= 1.4*orbit*gauss(y,1618,5)
    out = vertices+np.stack([dx*np.sign(x),dy,dz],1)
    # Terminate the hidden neck inside the crew collar instead of carrying the
    # original bare shoulder surface through the fitted Oxford.
    radius = np.hypot(out[:,0],out[:,2]-11)
    limit = np.interp(y,[1360,1407,1424,1440,1457,1470,1480],[79,74,67,62,59,59,61])
    excess = np.maximum(radius-limit+9,0.)
    shrink = (1.-smooth(1482,1510,y))*excess**2/(excess+9)
    shrink *= (1-smooth(62,89,z)) + smooth(62,89,z)*(1-smooth(1453,1473,y))
    factor = 1-shrink/np.maximum(radius,.01)
    out[:,0] *= factor
    out[:,2] = 11+(out[:,2]-11)*factor
    return out


def portrait_chart(v):
    # Landmark chart in pixels of the unmodified 1254-square colour plate.
    # Eyelid rims sample only lid pigment. The actual eyes rotate on their own bones.
    x,y,z = v.T
    a = abs(x)
    front = smooth(90,125,z)
    line = np.interp(y,[1487,1502,1518,1526,1534.2,1544,1559,1567,1574,1593,
                        1606,1611,1615,1628,1642,1665,1688,1730],
                       [1010,970,903,865,826,790,732,705,680,596,542,520,499,445,383,282,244,233])
    # Confine the front chart at temples and under the chin, away from the hair and background.
    span = np.interp(line,[220,290,365,430,550,680,775,855,950,1020],
                         [92,215,245,272,291,285,258,224,145,67])
    scale = np.interp(y,[1490,1534,1568,1580,1611,1660],[4.05,4.38,4.02,4.16,4.34,4.22])
    u = np.minimum(a*scale,span)
    eye = gauss(y,1611,8)*smooth(14,20,a)*(1-smooth(42,53,a))*front
    corners = np.interp(a,[0,19,21,26,31,36,41,44,48],[0,0,6,1,0,0,-1,0,0])
    line += (corners+np.where(y>1610.5,-6.,4.))*eye
    line += smooth(11,24,a)*gauss(y,1536,12)*7
    center = np.interp(line,[250,520,710,826,1000],[627,628,630,633,630])
    return np.stack([center+np.sign(x)*u,line],1)


def head_mesh(outer):
    pos = mm(mh.base)
    faces = [f for f in outer if max(pos[i,1] for i,u in f[1])>1370
             and min(abs(pos[i,0]) for i,u in f[1])<135]
    pairs,inv = np.unique(np.array([f for _,f in faces]).reshape(-1,2),axis=0,return_inverse=True)
    ids,uv_ids = pairs.T
    source = np.array(mh.base_uv)[uv_ids]
    # Pack the four hm08 islands into a dedicated head atlas, preserving the
    # original unwrap through both ears and the transition from jaw to neck.
    u,v = source.T
    uv = np.stack([.5+.514*np.tanh((.5168-v)*5.03),.014+(u-.64)*2.07],1)
    neck = (u>.18)&(u<.6)
    uv[neck] = (source[neck]-[.21,.025])*[1.64,1.15]+[.01,.775]
    ears = u<.18
    uv[ears] = (source[ears]-[.01,.36])*[2.5,2.08]+[.611,.77]
    return pos[ids],ids,inv.reshape(-1,3),source,uv


def compact(faces):
    tri = np.array([[i for i,u in face] for _,face in faces])
    ids, inverse = np.unique(tri.ravel(),return_inverse=True)
    return ids,inverse.reshape(-1,3)


def hand_skin(ids, faces, pos):
    """Diffuse the finger creases only along real hm08 edges, never across empty space."""
    unique,inv = np.unique(ids,return_inverse=True)
    inv = inv.ravel()
    v = pos[unique]
    j,w = native(unique,mh.weights)
    used,cols = np.unique(j,return_inverse=True)
    values = np.zeros((len(unique),len(used)))
    np.add.at(values,(np.arange(len(unique))[:,None],cols.reshape(j.shape)),w)
    # Only soften the hand. Keep the cuff, forearm, and palm contact patch intact.
    finger = np.array([mh.names[i].startswith('finger') for i in used])
    falloff = smooth(.0,.26,values[:,finger].sum(1))[:,None]
    tri = inv[faces]
    edges = np.stack([tri.ravel(),np.roll(tri,1,axis=1).ravel()],1)
    edges = np.unique(np.sort(edges,axis=1),axis=0)
    a,b = np.vstack([edges,edges[:,::-1]]).T
    rate = 1./np.maximum(.2,np.linalg.norm(v[a]-v[b],axis=1))
    normalized = (rate/np.bincount(a,rate)[a])[:,None]
    for _ in range(4):
        neighbors = np.zeros_like(values)
        np.add.at(neighbors,a,values[b]*normalized)
        values = mix(values,neighbors,.6*falloff)
    order = np.argsort(-values,axis=1,kind="stable")[:,:4]
    weights = np.take_along_axis(values,order,axis=1)
    weights /= weights.sum(1,keepdims=True)
    return used[order][inv],weights[inv]


def add_human(model, fitted, atlas):
    shapes, outer, oral = fitted
    pos = mm(mh.base)
    skin = model.mat('Skin | warm ivory',(232,231,230),.67,tex=model.texture(atlas))
    raw,ids,tri,_,uv = head_mesh(outer)
    face = sculpt(raw)
    expression = {}
    for key,delta in shapes.items():
        shift = np.array([delta.get(i,(0,0,0)) for i in ids])*mh.scale*1000
        if key=='mouth_open':
            shift *= .60
        if key=='blink':
            shift[:,1] *= .87
        expression[key] = shift
    x,y,z = face.T
    # Local occlusion below the jaw and at the recessed edges of ears.
    shade = (.95-.21*gauss(y,1472,46)*smooth(0,84,z)
             -.24*gauss(abs(x),76,7)*gauss(y,1580,34)*gauss(z,32,28)
             -.23*gauss(abs(x),32,19)*gauss(y,1613,8)*smooth(110,132,z))
    head_joints,head_weights = native(ids,mh.weights)
    spine = mh.index["spine01"]
    shoulders = [mh.index[bone+side] for bone in ('shoulder01','clavicle','upperarm01') for side in ('.L','.R')]
    # With a cropped chest, an old shoulder influence can pull a small triangle
    # past the new collar during the forward swing of either arm.
    for row in np.flatnonzero(np.isin(head_joints,shoulders).any(axis=1)):
        mask = np.isin(head_joints[row],[spine,*shoulders])
        amount = head_weights[row,mask].sum()
        head_weights[row,mask] = 0
        first = np.argmax(mask)
        head_joints[row,first],head_weights[row,first] = spine,amount
    # Fade the cropped part into the upper spine without a rigid line at
    # the neckline. It should follow the collar while the head nods.
    for row in np.flatnonzero(y<1430):
        fade = float(smooth(1382,1430,y[row]))
        joints,values = head_joints[row],head_weights[row]
        slot = np.argmax(joints==spine) if spine in joints else np.argmin(values)
        values *= fade
        joints[slot] = spine
        values[slot] += 1.-fade
        values /= values.sum()
    model.add('Face',skin,face,tri,(head_joints,head_weights),uv=uv,color=shade[:,None],morph=expression)
    # Retain the original hand topology from the cuff to the fingertips.
    start = np.array(mh.heads['lowerarm01.L'])*1000
    axis = unit(np.array(mh.heads['wrist.L'])*1000-start)
    local = pos.copy()
    local[:,0] = abs(local[:,0])
    d = (local-start)@axis
    exposed = (local[:,0]>339)&(local[:,2]>18)&(d>55)
    arms = [f for f in outer if any(exposed[i] for i,u in f[1])]
    near = (local[:,0]>320)&(local[:,2]>-10)
    inset = .37*(1-smooth(43,78,d[near]))
    center = start+axis*d[near,None]
    local[near] = mix(local[near],center,inset[:,None])
    local[:,0] *= np.sign(pos[:,0])
    pairs = np.array([p for g,tr in arms for p in tr])
    ids,inv = np.unique(pairs,axis=0,return_inverse=True)
    hand = model.mat('Hands | natural',(223,223,229),.65,tex=model.texture(mh.find('young_lightskinned_male_diffuse3.png')))
    arm_tri = inv.reshape(-1,3)
    weights = hand_skin(ids[:,0],arm_tri,local)
    model.add('body',hand,local[ids[:,0]],arm_tri,weights,uv=np.array(mh.base_uv)[ids[:,1]])
    ids,tri = compact(oral)
    cavity = model.mat('Inner lip',(65,26,30),.8,two=True)
    shape = {key:np.array([d.get(i,(0,0,0)) for i in ids])*mh.scale*1000*(.60 if key=='mouth_open' else 1.)
             for key,d in shapes.items()}
    model.add('Mouth',cavity,sculpt(pos[ids]),tri,native(ids,mh.weights),morph=shape)
    for name,label,color in [('tongue01','Tongue',(82,34,41)),('teeth_base','Ivory',(158,138,119))]:
        src = mh.find(name+'.mhclo')
        v,_,faces,w,_,_,_ = mh.clothing(src,True)
        ids,tri = compact(faces)
        v = mm(v)[ids]
        if name=='teeth_base':
            # Only the crowns immediately behind the lips are visible in conversational poses.
            keep = v[tri,2].mean(1)>113
            ids2,tri = np.unique(tri[keep].ravel(),return_inverse=True)
            ids,v,tri = ids[ids2],v[ids2],tri.reshape(-1,3)
        delta = attachment_morphs(src,shapes)['mouth_open']
        model.add(name,model.mat(label,color,two=True),v,tri,native(ids,w),
                  morph={'mouth_open':np.array([delta[i] for i in ids])*mh.scale*600})
    add_eyes(model)


def add_eyes(model):
    # Pigment on real spherical eyes, plus a limbal ring and a softly shaded upper lid.
    rng = np.random.default_rng(151)
    sy,sx = (np.indices((512,512))+.5)/512*33-16.5
    r = np.hypot(sx,sy)
    az = np.arctan2(sy,sx)
    grain = rng.normal(0,1,r.shape)
    rays = sum(np.sin(i*az+np.sin(r*j)+j) for i,j in [(51,.5),(107,.8),(168,1.6),(93,1.1)])
    iris = np.array([71,48,35]) + (5*rays+grain*3+4*np.cos(r*4))[...,None]
    iris = mix(iris,np.array([36,26,24]),smooth(4.5,5.95,r)[...,None])
    iris = mix(np.array([21,17,18]),iris,smooth(2.,2.48,r)[...,None])
    sclera = np.array([182,170,166]) + grain[...,None]*2
    pigment = mix(iris,sclera,smooth(5.5,6.55,r)[...,None])
    pigment *= (.53+.47*smooth(-3.3,2.2,sy)-.15*smooth(7,15,r))[...,None]
    pigment += (199*gauss(sx,-1.85,.71)*gauss(sy,-1.38,.63)+86*gauss(sx,1.51,.39)*gauss(sy,-1.05,.36))[...,None]
    eye = model.mat('Iris | umber',(255,255,255),.30,tex=model.tile('Radial iris',pigment))
    for side in ['L','R']:
        bone = 'eye.'+side
        center = np.asarray(mh.heads[bone])*1e3
        phi,theta = np.meshgrid(np.linspace(-1.35,1.35,46),np.linspace(-1.33,1.33,32))
        nn = np.stack([np.sin(phi)*np.cos(theta),np.sin(theta),np.cos(phi)*np.cos(theta)],2)
        pts = center+nn*[16.25,15.7,15.1]
        uv = .5+(pts[:,:,:2]-center[:2]+[-.08 if side=="L" else .08,.42])*[1/33.,-1/33.]
        model.add('Eyes',eye,pts,patch(*theta.shape),bone,uv=uv,n=unit(nn/[16.25,15.7,15.1]))
