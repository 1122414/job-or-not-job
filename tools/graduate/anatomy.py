"""Fit the hm08 young-adult head to the selected reference. Preserve the native hand topology."""
import json
import numpy as np

from surface import SOURCE, gauss, mh, mix, native, noise, normals, patch, project, relief, smooth, unit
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
    dx = (a-31)*.217*gauss(a,31,18)*gauss(y,1611,13)*face
    dx -= a*.028*gauss(y,1540,39)*smooth(21,55,a)*smooth(18,85,z)
    dx -= a*.045*gauss(y,1568,16)*gauss(a,15,11)*face
    dx += a*.029*lip
    # Widen the lower cheek and taper into the chin. The mouth centre has
    # several lip loops separated by a fraction of a millimetre. Compress
    # over a broad falloff so that the lip order is preserved at rest.
    dx += 3.27*gauss(a,51,25)*gauss(y,1546,42)*smooth(15,81,z)
    dx += 1.61*gauss(a,34,17)*gauss(y,1516,23)*smooth(31,93,z)
    dx += 2.88*gauss(a,55,30)*gauss(y,1598,50)*smooth(16,93,z)
    dx += .86*gauss(a,22,14)*gauss(y,1535,14)*face
    dx -= 1.3*gauss(a,48,18)*gauss(y,1514,17)*smooth(15,93,z)
    dy = 1.055*orbit*np.tanh((y-1611)/2.)
    # A shallow crescent below the eye. The cheeks and lower lids
    # turn up at the outer canthus instead of ending on a straight line.
    dy += .52*gauss(a,41,5.)*gauss(y,1606,4.1)*face
    dy -= .34*gauss(a,29,6.)*gauss(y,1605,2.7)*face
    dy -= .23*gauss(a,38,6.)*gauss(y,1615,3.2)*face
    # Lift the upper arc over the pupil and relax the outer corners.
    dy += .18*gauss(a,30,6.9)*gauss(y,1614.5,4.1)*face
    dy += .27*gauss(a,33,9.)*gauss(y,1606.,2.9)*face
    dy -= 1.13*gauss(a,44,7.1)*gauss(y,1611,9.)*face
    dy += .132*(y-1534)*gauss(y,1534,11)*gauss(x,0,16)*face
    dy += (1.68-.29*np.tanh(x/12))*smooth(10,20,a)*gauss(y,1536,9)*gauss(a,19,10)*face
    dy += .45*gauss(a,7.5,5.8)*gauss(y,1537,7)*face
    dy += .35*gauss(a,44,8)*gauss(y,1611,8)*face
    dy -= 1.9*gauss(a,0,16)*gauss(y,1570,13)*face
    dy -= 3.55*gauss(a,52,17)*gauss(y,1514,22)*smooth(12,75,z)
    dy -= 2.53*gauss(x,0,33)*gauss(y,1500,14)*smooth(24,100,z)
    dz = 6.61*nose + 2.69*gauss(x,0,9)*gauss(y,1605,17)*face
    dz += 1.39*gauss(y,1570,7)*gauss(a,11,7)*face
    dz -= .92*gauss(y,1575,9)*gauss(a,16,3.5)*face
    dz -= 2.86*lip + .67*gauss(y,1542,6)*lip
    dz += 1.63*gauss(y,1527,5)*gauss(x,0,15)*face
    dz -= .73*gauss(y,1519,5)*gauss(x,0,17)*face
    dz += 3.71*gauss(y,1504,18)*gauss(x,0,35)*face
    dz += 2.12*gauss(y,1591,18)*gauss(a,46,20)*face
    dz -= 1.22*gauss(y,1556,25)*gauss(a,41,16)*face
    dz -= 2.5*orbit*gauss(y,1618.5,5)
    dz -= .49*gauss(a,35,12)*gauss(y,1618.5,1.64)*face
    dz += 1.84*gauss(y,1632,8)*gauss(a,29,24)*face
    dz += .71*gauss(y,1604,3.1)*gauss(a,32,11)*face
    dz -= .26*gauss(y,1600,3.3)*gauss(a,32,13)*face
    dz -= 1.16*gauss(y,1542,16)*gauss(a,24,7)*face
    # Philtrum, lower vermilion and the depression just below each corner.
    dz += 1.29*gauss(y,1528,5)*gauss(x,0,16)*face
    dz += .94*gauss(y,1549,8)*(gauss(a,5,3)-.9*gauss(x,0,2.8))*face
    dz -= 1.07*gauss(y,1530,6)*gauss(a,22,3.8)*face
    dx -= .51*gauss(a,14,11)*gauss(y,1570,11)*face
    dy -= .89*gauss(a,0,12)*gauss(y,1568,12)*face
    # A small laryngeal prominence and the two muscles leading up to the ears.
    tendon = smooth(1394,1430,y)*smooth(1517,1479,y)*smooth(7,47,z)
    column = a-(12.+.42*(y-1408))
    dz += (3.69*gauss(x,0,16)*gauss(y,1458,12)+1.56*gauss(column,0,12)-1.12*gauss(column,-12,11))*tendon
    dy += .45*np.tanh(x/18)*gauss(y,1622,18)*face
    out = vertices+np.stack([dx*np.sign(x),dy,dz],1)
    # Terminate the hidden neck inside the crew collar instead of carrying the
    # original bare shoulder surface through the fitted Oxford.
    radius = np.hypot(out[:,0],out[:,2]-11)
    limit = np.interp(y,[1360,1407,1424,1440,1457,1470,1480],[79,74,71,68,65,64,63])
    excess = np.maximum(radius-limit+9,0.)
    shrink = (1.-smooth(1482,1510,y))*excess**2/(excess+9)
    shrink *= (1-smooth(62,89,z)) + smooth(62,89,z)*(1-smooth(1453,1473,y))
    factor = 1-shrink/np.maximum(radius,.01)
    out[:,0] *= factor
    out[:,2] = 11+(out[:,2]-11)*factor
    # The base flares out towards the clavicles. Keep the lowest
    # section unchanged where it disappears behind the ribbing.
    neck = smooth(1396.,1439.,y)*smooth(1519.,1487.,y)*smooth(109.,57.,z)
    out[:,0] *= 1.+.036*neck
    out[:,2] += (1.26*gauss(x,0,13)*gauss(y,1458,11)
                 +.82*gauss(column,0,13)-.43*gauss(column,-11,9))*tendon
    # The lobule curves in underneath the helix rather than projecting
    # sideways at the same width as the middle of the ear.
    ear = smooth(71,85,a)*(1-smooth(53,92,z))*smooth(1591,1567,y)
    out[:,0] -= np.sign(x)*ear*3.25
    out[:,1] += .73*ear*smooth(80,87,a)
    helix = smooth(71,84,a)*smooth(81,47,z)*gauss(y,1588,38)
    out[:,0] += np.sign(x)*6.33*helix
    out[:,1] += (y-1585)*.153*helix
    out[:,2] += (2.64+3.2*gauss(y,1579.,24.))*helix
    return out


def portrait_chart(v):
    # Landmark chart in pixels of the unmodified 1254-square colour plate.
    # Eyelid rims sample only lid pigment. The actual eyes rotate on their own bones.
    x,y,z = v.T
    a = abs(x)
    front = smooth(90,125,z)
    line = np.interp(y,[1487,1502,1518,1526,1534.2,1544,1559,1567,1574,1593,
                        1606,1611,1615,1628,1642,1665,1688,1730],
                       [1010,970,906,867,826,789,733,699,679,596,544,520,498,445,383,282,244,233])
    # Confine the front chart at temples and under the chin, away from the hair and background.
    span = np.interp(line,[220,290,365,430,550,680,775,855,950,1020],
                         [92,215,245,272,291,285,258,224,145,67])
    scale = np.interp(y,[1490,1534,1568,1580,1611,1660],[4.05,4.63,4.17,4.2,4.34,4.29])
    reach = a*scale
    over = np.maximum(reach-span+30.,0.)
    u = reach-over**2/(over+30.)
    eye = gauss(y,1611,8)*smooth(14,20,a)*(1-smooth(42,53,a))*front
    corners = np.interp(a,[0,18,21,26,31,36,41,44,48],[0,0,-2.,-2.,-.4,1.,1.5,0,0])
    line += np.where(y>1610.5,corners-6.,4.-corners)*eye
    # Use only skin around the inner canthus. Pigment from the reference
    # tear duct would spread into a dark triangle on the closing upper lid.
    line -= 11.1*gauss(a,22.,3.6)*gauss(y,1612.,4.)*smooth(1608.,1610.,y)*front
    line += smooth(11,24,a)*gauss(y,1536,12)*6
    line -= 4.3*gauss(a,10,6)*gauss(y,1566,7)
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


def nail_fields(u, v):
    """Rounded nail beds and free edges in the native hm08 hand charts."""
    # The two dorsal charts mirror each other with a one-pixel vertical offset.
    left = u>1151.
    u = np.where(left,u,2302.8-u)
    v = np.where(left,v,v+1.)
    nail = edge = skin_fold = 0.
    for start,end,width in [
            ((1206.,1922.),(1197.7,1935.7),6.21),
            ((1279.9,2005.6),(1275.5,2019.3),4.95),
            ((1388.4,2011.2),(1394.9,2023.3),5.21),
            ((1450.6,1950.4),(1461.8,1959.2),4.71),
            ((1463.4,1880.),(1471.4,1881.8),3.24)]:
        axis = np.subtract(end,start)
        length = np.linalg.norm(axis)
        a,b = axis/length
        t = ((u-start[0])*a+(v-start[1])*b)/length
        across = ((u-start[0])*b-(v-start[1])*a)/width
        d = ((2.*t-1.)**4+across**4)**.25
        bed = smooth(1.18,.81,d)
        nail = np.maximum(nail,bed)
        edge = np.maximum(edge,smooth(.77,.95,t+.09*across**2)*bed)
        skin_fold = np.maximum(skin_fold,gauss(d,1.21,.194))
    return nail,edge,skin_fold


def hand_finish(model):
    # Reserve the gloss for the distal plates. Keep the existing continuous
    # skin and contacts, including the distinct orientation of each thumb.
    size = 1024
    surface = np.full((size,size,3),[255,151,0],dtype='u1')
    v,u = np.ogrid[920:1024,396:756]
    nails,edge,fold = nail_fields(u*2.+1.,v*2.+1.)
    surface[920:,396:756,1] = np.rint(151.-83.*nails+19.*edge+9.*fold)
    return model.tile('Hand roughness',surface)


def hand_tone(vertices,uv):
    """Carry warmth at the knuckles and wrists through the existing hand UVs."""
    local = vertices.copy()
    local[:,0] = abs(local[:,0])
    joints = np.array([mh.heads[f'finger{finger}-{k}.L']
                       for finger in range(1,6) for k in range(1,4)])*1000.
    radii = np.tile([19.,14.,12.],5)
    d = np.linalg.norm(local[:,None]-joints,axis=2)
    knuckle = gauss(d,0.,radii).max(axis=1)
    wrist = np.asarray(mh.heads['wrist.L'])*1000.
    axis = unit(np.asarray(mh.heads['finger3-1.L'])*1000.-wrist)
    along = (local-wrist)@axis
    # Fine transverse folds recede on the forearm. The undersides of
    # the rolled cuffs cast a local shadow at the top of the exposed skin.
    wrist_fold = gauss(along,9.,2.9)+.63*gauss(along,-2.6,3.1)
    value = .994-.086*wrist_fold-.211*smooth(-99.,-166.,along)
    tint = value[:,None]*(1.+knuckle[:,None]*[.006,-.073,-.054])
    nails,edge,fold = nail_fields(*(uv*2048.).T)
    tint *= .903-.119*fold[:,None]
    tint += nails[:,None]*[.08,.13,.121]+edge[:,None]*[.07,.196,.191]
    return tint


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


# Medial-to-lateral loops on the hm08 base. Eye widening and the asymmetric
# brow change the target positions, so re-fit the lid after sculpting.
LID = np.array([102,60,57,54,1,0,6,9,12,15])
LOWER = np.array([66,53,50,47,44,41,36,33,30,27])


def lid_rim(ids,side):
    border = LID+(6784 if side==1 else 0)
    rim = np.searchsorted(ids,border)
    if not np.array_equal(ids[rim],border):
        raise ValueError("Unexpected hm08 upper lid topology")
    return rim


def seal_blink(face,ids,shift):
    for side in (-1,1):
        rim = lid_rim(ids,side)
        lower = LOWER+(6784 if side==1 else 0)
        indices = np.searchsorted(ids,lower)
        ref = (face+shift)[indices]
        for axis,offset in [(1,-.09),(2,.59)]:
            goal = np.interp(abs(face[rim,0]),abs(ref[:,0]),ref[:,axis])
            shift[rim,axis] = goal+offset-face[rim,axis]
        # Reduce the jump from the moving lid margin to the fold above it.
        inner = np.array([61,58,55,3,2,7,10,13])+(6784 if side==1 else 0)
        ind = np.searchsorted(ids,inner)
        shift[ind,1] -= np.array([.72,.66,.92,.85,.78,.72,.55,.26])
        shift[ind,2] -= np.array([.52,.42,.41,.36,.43,.51,.62,.31])


def rest_lips(points, opening):
    # The upper and lower inner loops have different vertex spacing.
    # Follow jaw influence at the corners instead of thresholding Y, and
    # apply the same offset to the oral lining that shares the lip seam.
    x,y,z = points.T
    a = abs(x)
    weight = gauss(y,1534.4,2.65)*smooth(129.,139.,z)*smooth(25.,22.,a)
    half_gap = .24+.40*smooth(16.,21.,a)
    close = (2.*smooth(4.,10.,-opening[:,1])-1.)*weight*half_gap
    points[:,1] += close
    opening[:,1] -= close


def refine_contours(model, skin, raw, ids, face, tri, joints, amounts, uv, tint, expression):
    """Round the jawline and the outer ear without splitting eyelids or lips."""
    # Cut each edge once, including where only one of a triangle's three
    # edges qualifies. The two sides of a UV seam share the curvature.
    edges = np.stack([tri,np.roll(tri,-1,axis=1)],axis=2)
    pairs,inv = np.unique(np.sort(edges.reshape(-1,2),axis=1),axis=0,return_inverse=True)
    x,y,z = face[pairs].mean(1).T
    influence = smooth(1600,1545,y)*smooth(1382,1425,y)*smooth(11,66,z)
    influence *= np.maximum(smooth(1517,1498,y),smooth(24,38,abs(x)))
    ear = smooth(72.,81.,abs(x))*smooth(73.,48.,z)*gauss(y,1586.,63.)
    influence = np.maximum(influence,ear)
    keep = (influence>.01)&(np.linalg.norm(raw[pairs[:,1]]-raw[pairs[:,0]],axis=1)>5.-3.4*ear)
    mid = np.full(len(pairs),-1)
    mid[keep] = len(face)+np.arange(np.count_nonzero(keep))
    cuts = mid[inv].reshape(-1,3)
    triangles = list(tri[(cuts<0).all(axis=1)])
    for row in np.flatnonzero((cuts>=0).any(axis=1)):
        # Rotate until the cut edges come first, preserving winding.
        mask = cuts[row]>=0
        offset = next(i for i in range(3) if mask[i] and (not mask[i-1] or mask.all()))
        a,b,c = np.roll(tri[row],-offset)
        ab,bc,ca = np.roll(cuts[row],-offset)
        if bc<0:
            triangles.extend([(a,ab,c),(ab,b,c)])
        elif ca<0:
            triangles.extend([(a,ab,c),(ab,bc,c),(ab,b,bc)])
        else:
            triangles.extend([(a,ab,ca),(ab,b,bc),(ca,bc,c),(ab,bc,ca)])
    a,b = pairs[keep].T
    _,index,reverse = np.unique(ids,return_index=True,return_inverse=True)
    n = normals(raw[index],reverse[tri])[reverse]
    delta = raw[b]-raw[a]

    def projection(axis):
        return axis*np.sum(delta*axis,axis=1,keepdims=True)

    bend = (projection(n[b])-projection(n[a]))*.125
    centre = (raw[a]+raw[b])*.5
    direction = sculpt(centre+bend)-(face[a]+face[b])*.5
    position = (face[a]+face[b])*.5+direction*influence[keep,None]
    # Merge duplicate bone slots before truncating and renormalizing.
    weights = np.zeros((len(a),len(mh.names)))
    for column in (a,b):
        np.add.at(weights,(np.arange(len(a))[:,None],joints[column]),amounts[column])
    choice = np.argsort(-weights,axis=1,kind='stable')[:,:4]
    blend = np.take_along_axis(weights,choice,axis=1)
    binding = np.vstack([joints,choice]),np.vstack([amounts,blend/blend.sum(1,keepdims=True)])

    def interpolate(attribute):
        return np.vstack([attribute,(attribute[a]+attribute[b])*.5])

    model.add('Face',skin,np.vstack([face,position]),np.asarray(triangles),binding,
              uv=interpolate(uv),color=interpolate(tint),
              morph={name:interpolate(values) for name,values in expression.items()})


def skin_material(model, atlas):
    """Model pores and specular variation on the fitted hm08 UV islands."""
    rng = np.random.default_rng(1219)
    n = 2048
    # Work in a resolution-independent chart. The lip and neck islands
    # have different texel densities and directions of compression.
    v,u = np.ogrid[:n,:n]
    u,v = [(x.astype('f')+.5)*(1024/n) for x in (u,v)]
    centre = abs(u-512.)
    t_zone = (gauss(centre,0,36)*gauss(v,462,66)+.54*gauss(centre,0,97)*gauss(v,361,35))
    cheek = gauss(centre,103,56)*gauss(v,495,41)
    lid = gauss(centre,80,45)*gauss(v,439,12)
    lip = gauss(centre,0,34)*gauss(v,579,29)
    neck = gauss(u,297,112)*gauss(v,879,72)
    pores = noise(rng,1582,n)
    pits = np.minimum(pores+.51,0)**2
    height = .47*pores-.78*pits+.46*noise(rng,343,n)+.88*noise(rng,106,n)
    height *= 1.+.24*cheek-.32*lid-.55*lip-.41*smooth(758.,804.,v)
    height += .56*lip*noise(rng,(167,1245),n)
    # Shallow, broken transverse folds around the larynx.
    curve = v-10.*((u-297.)/54.)**2+1.14*np.sin(u*.165)+.78*noise(rng,92,n)
    height += neck*(.53*noise(rng,(857,210),n)
                    -.82*gauss(curve,862,1.44)-.57*gauss(curve,882,1.61))
    micro = model.tile('Cutaneous relief',relief(height,.229))
    # Linear green holds roughness. Blue contributes no metal.
    sheen = .524-.086*t_zone-.026*cheek-.063*lip-.082*lid+.051*neck
    sheen += .027*noise(rng,57,n)+.054*pores
    green = np.clip(sheen[::4,::4],.285,.79)
    layout = np.stack((np.ones_like(green),green,np.zeros_like(green)),axis=-1)
    finish = model.tile('Facial roughness',layout*255.)
    return model.mat('Skin | warm ivory',(219,211,204),1.,tex=model.texture(atlas),normal=micro,finish=finish)


def add_human(model, fitted, atlas):
    shapes, outer, oral = fitted
    pos = mm(mh.base)
    skin = skin_material(model,atlas)
    raw,ids,head_tri,_,uv = head_mesh(outer)
    face = sculpt(raw)
    expression = {}
    for key,delta in shapes.items():
        shift = np.array([delta.get(i,(0,0,0)) for i in ids])*mh.scale*1000
        if key=='mouth_open':
            shift *= .48
        if key=='blink':
            shift[:,1] *= .935
            seal_blink(face,ids,shift)
        expression[key] = shift
    rest_lips(face,expression["mouth_open"])
    x,y,z = face.T
    # Local occlusion below the jaw and at the recessed edges of ears.
    shade = (.933-.20*gauss(y,1472,46)*smooth(0,84,z)
             -.24*gauss(abs(x),79,7)*gauss(y,1580,34)*gauss(z,32,28)
             -.148*gauss(abs(x),32,19)*gauss(y,1613,8)*smooth(110,132,z))
    shade -= .101*gauss(y,1629,7.1)*gauss(abs(x),32,25)*smooth(85,130,z)
    shade -= .11*gauss(y,1597,7)*gauss(abs(x),25,17)*smooth(87,120,z)
    shade -= .086*gauss(y,1520,4)*gauss(x,0,16)*smooth(87,120,z)
    shade -= .066*gauss(y,1532,8)*gauss(x,0,25)*smooth(87,120,z)
    shade -= .066*gauss(y,1542,41)*smooth(91,127,z)*(1.-gauss(y,1532,14)*gauss(x,0,25))
    shade -= .082*gauss(y,1428,31)*gauss(abs(x),13,14)*smooth(42,66,z)
    shade -= .09*gauss(y,1548,40)*smooth(46,79,abs(x))*smooth(21,86,z)
    shade -= .137*gauss(y,1490,25)*smooth(39,92,z)
    shade -= .094*gauss(y,1658,21)*smooth(89,139,z)
    shade -= .47*smooth(1658.-.003*x*x,1678.-.003*x*x,y)*smooth(65.,121.,z)
    shade -= .085*gauss(y,1527,4)*gauss(x,0,15)*smooth(110,132,z)
    shade -= .105*gauss(y,1616,3.6)*gauss(abs(x),31,17)*smooth(101,126,z)
    shade -= .062*gauss(y,1460,14)*gauss(abs(x),19,17)*smooth(28,54,z)
    shade -= .066*gauss(y,1574.,25.)*gauss(abs(x),55.,15.)*smooth(62.,114.,z)
    shade -= .13*gauss(y,1577.,12.)*gauss(abs(x),79.,9.)*gauss(z,49.,17.)
    shade -= .145*gauss(y,1655,25)*gauss(abs(x),42,22)*smooth(60,124,z)
    warmth = gauss(y,1585,31)*gauss(abs(x),44,24)+gauss(y,1573,17)*gauss(x,0,13)
    tint = shade[:,None]*(1+warmth[:,None]*[.034,-.021,-.012])
    rose = gauss(y,1529,5.6)*gauss(x,0,15)*smooth(130,145,z)
    tint *= 1.+rose[:,None]*[.006,-.019,-.004]
    # A warmer, narrow lower rim and a softer transition into the concha.
    tear = gauss(y,1606.,1.68)*gauss(abs(x),32.,14.)*smooth(128.,141.,z)
    tint *= 1.+tear[:,None]*[.081,.028,.011]
    tint *= 1.+(smooth(69.,84.,abs(x))*smooth(94.,54.,z)*gauss(y,1589.,43.))[:,None]*[-.044,.026,.061]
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
    refine_contours(model,skin,raw,ids,face,head_tri,head_joints,head_weights,uv,tint,expression)
    expression_hair(model,face,head_tri,ids,expression)
    # Retain the original hand topology from the cuff to the fingertips.
    start = np.array(mh.heads['lowerarm01.L'])*1000
    axis = unit(np.array(mh.heads['wrist.L'])*1000-start)
    local = pos.copy()
    local[:,0] = abs(local[:,0])
    d = (local-start)@axis
    exposed = (local[:,0]>339)&(local[:,2]>18)&(d>55)
    arms = [f for f in outer if any(exposed[i] for i,u in f[1])]
    near = (local[:,0]>320)&(local[:,2]>-10)
    inset = .45*(1-smooth(48,91,d[near]))+.058*(1-smooth(79,149,d[near]))
    center = start+axis*d[near,None]
    local[near] = mix(local[near],center,inset[:,None])
    local[:,0] *= np.sign(pos[:,0])
    pairs = np.array([p for g,tr in arms for p in tr])
    ids,inv = np.unique(pairs,axis=0,return_inverse=True)
    hand = model.mat('Hands | natural',(232,227,224),1.,
                     tex=model.texture(mh.find('young_lightskinned_male_diffuse3.png')),
                     finish=hand_finish(model))
    arm_tri = inv.reshape(-1,3)
    weights = hand_skin(ids[:,0],arm_tri,local)
    arms = local[ids[:,0]]
    arm_uv = np.array(mh.base_uv)[ids[:,1]]
    model.add('body',hand,arms,arm_tri,weights,uv=arm_uv,color=hand_tone(arms,arm_uv))
    ids,tri = compact(oral)
    cavity = model.mat('Inner lip',(65,26,30),.8,two=True)
    shape = {key:np.array([d.get(i,(0,0,0)) for i in ids])*mh.scale*1000*(.48 if key=='mouth_open' else 1.)
             for key,d in shapes.items()}
    lining = sculpt(pos[ids])
    rest_lips(lining,shape["mouth_open"])
    model.add('Mouth',cavity,lining,tri,native(ids,mh.weights),morph=shape)
    for name,label,color in [('tongue01','Tongue',(82,34,41)),('teeth_base','Ivory',(184,166,151))]:
        src = mh.find(name+'.mhclo')
        v,_,faces,w,_,_,_ = mh.clothing(src,True)
        ids,tri = compact(faces)
        v = mm(v)[ids]
        if name=='teeth_base':
            # Only the crowns immediately behind the lips are visible in conversational poses.
            keep = v[tri,2].mean(1)>113
            ids2,tri = np.unique(tri[keep].ravel(),return_inverse=True)
            ids,v,tri = ids[ids2],v[ids2],tri.reshape(-1,3)
            v[:,2] -= 2.2
            # At rest the top lip covers most of the crowns. The lower
            # canines should stay behind the lower lip during conversation.
            j,weight = native(ids,w)
            lower = (weight*(j==mh.index['jaw'])).sum(1)
            v[:,1] -= 3.1+1.71*lower+1.46*(1.-lower)*gauss(v[:,0],0,14)
            v[:,1] -= lower*(2.3+5.7*smooth(9,21,abs(v[:,0]))+3.07*smooth(128,108,v[:,2]))
            v[:,2] -= 1.7*lower
        delta = attachment_morphs(src,shapes)['mouth_open']
        shift = np.array([delta[i] for i in ids])*mh.scale*480
        if name=='teeth_base':
            # A high, oblique view into a fully opened mouth can expose
            # the last lower molar. Carry it down with the jaw hinge.
            shift[:,1] -= lower*(.78+1.64*smooth(13,19,abs(v[:,0]))*smooth(124,112,v[:,2]))
        if name=='tongue01':
            # The tongue sits behind the incisors. Lower the tip as the
            # jaw opens, keeping the back well below the soft palate.
            v[:,1] -= 3.4*smooth(89.,123.,v[:,2])
            shift += smooth(84.,132.,v[:,2,None])*[0,-12.2,-6.4]
        # Indoor and outdoor realtime lighting does not resolve the shadow
        # inside the mouth. Occlude the recessed teeth in the vertex colour.
        if name=='tongue01':
            shade = .71
        else:
            occlusion = (.13+.87*smooth(110,136,v[:,2]))*(1.-.8*smooth(10,24,abs(v[:,0])))
            shade = ((.78-.61*lower)*occlusion)[:,None]
        model.add(name,model.mat(label,color,two=True),v,tri,native(ids,w),color=shade,
                  morph={'mouth_open':shift})
    add_eyes(model)
    return face, head_tri


def add_eyes(model):
    # Pigment on real spherical eyes, plus a limbal ring and a softly shaded upper lid.
    rng = np.random.default_rng(151)
    sy,sx = (np.indices((512,512))+.5)/512*33-16.5
    r = np.hypot(sx,sy)
    az = np.arctan2(sy,sx)
    grain = rng.normal(0,1,r.shape)
    rays = sum(np.sin(i*az+np.sin(r*j)+j) for i,j in [(51,.5),(107,.8),(168,1.6),(93,1.1)])
    iris = np.array([62,48,40]) + (6.3*rays+grain*3+4*np.cos(r*4)+9*np.sin(r*3.7+az*.57))[...,None]
    iris = mix(iris,np.array([44,36,32]),smooth(4.46,5.9,r)[...,None])
    iris = mix(np.array([24,20,20]),iris,smooth(2.27,2.64,r)[...,None])
    # Warm corners and a soft limbal shadow, leaving the iris lighter
    # below the pupil where it faces the ground bounce.
    sclera = np.array([131,124,121]) + grain[...,None]*2
    sclera += smooth(6.5,11.5,r)[...,None]*[12,-10,-11]
    iris += (gauss(r,4.1,1.7)*smooth(-1.,5.,sy))[...,None]*[18,13,9]
    pigment = mix(iris,sclera,smooth(5.4,6.94,r)[...,None])
    pigment *= (.592+.408*smooth(-4.42,2.,sy)-.105*smooth(8,15,r))[...,None]
    pigment *= (1.-.186*smooth(7,14,r)-.112*gauss(sy,4.7,1.65))[...,None]
    pigment += (197*gauss(sx,-1.78,.609)*gauss(sy,-1.12,.493)+53*gauss(sx,1.68,.39)*gauss(sy,-1.23,.27))[...,None]
    eye = model.mat('Iris | umber',(255,255,255),.236,tex=model.tile('Radial iris',pigment))
    for side in ['L','R']:
        bone = 'eye.'+side
        center = np.asarray(mh.heads[bone])*1e3
        phi,theta = np.meshgrid(np.linspace(-1.35,1.35,46),np.linspace(-1.33,1.33,32))
        nn = np.stack([np.sin(phi)*np.cos(theta),np.sin(theta),np.cos(phi)*np.cos(theta)],2)
        radii = [17.55,15.89,16.43]
        pts = center+nn*radii
        uv = .5+(pts[:,:,:2]-center[:2]+[-1.06 if side=="L" else 1.06,.63])*[1/33.,-1/33.]
        uv = np.clip(uv,.002,.998)
        model.add('Eyes',eye,pts,patch(*theta.shape),bone,uv=uv,n=unit(nn/radii))


def expression_hair(model, face, tri, ids, expression):
    """Attach tapered eyebrow and lid hairs to the same moving triangles as the face."""
    rng = np.random.default_rng(511)
    mat = model.mat("Brows | espresso",(64,51,46),.79,two=True)

    def ribbons(label,centres,across,displacements):
        count,steps,_ = centres.shape
        points = centres[:,:,None,:]+across[:,:,None,:]*np.array([-1.,1.])[None,None,:,None]
        index = patch(steps,2)[None,:,:]+np.arange(count)[:,None,None]*(steps*2)
        shape = {key:np.repeat(d.reshape(-1,3),2,axis=0) for key,d in displacements.items()}
        model.add(label,mat,points,index,'head',morph=shape)

    def anchor(points, rim, u, steps):
        k = u*(len(rim)-1)
        i = k.astype(int)
        p = mix(points[rim[i]],points[rim[i+1]],(k-i)[:,None])
        return np.broadcast_to(p[:,None,:],(len(u),steps,3))

    for side in [-1,1]:
        count = 161
        t = np.linspace(0,1,5)[None,:]
        base = rng.uniform(11.7,50.8,(count,1))
        end = smooth(34,53,base)
        root = smooth(27,10,base)
        x = base+(1.-.65*root)*rng.uniform(4.4,9.8,(count,1))*t
        y = np.interp(x,[10,17,26,36,44,52,62],[1626.9,1629.6,1630.6,1631.1,1632.2,1630.5,1624.5])
        spread = rng.uniform(-1.,1.,(count,1))*(3.95-2.32*end)
        y += .58*side+spread*(1.-.41*t)+rng.normal(0,.81,(count,1))*t
        y += (1.24+1.31*root)*np.sin(t*2.76)+3.18*root*(t-.6)-1.51*t*end
        subset,weights = project(face,tri[face[tri,2].min(1)>68],np.column_stack((side*x.ravel(),y.ravel())))

        def attach(points):
            return np.einsum('pt,ptk->pk',weights,points[subset]).reshape(count,-1,3)

        fibres = attach(face)
        fibres[:,:,2] += .076+t*rng.uniform(.29,.94,(count,1))+.18*np.sin(t*3.)
        width = rng.uniform(.054,.117,(count,1))*(1-.94*t**1.5)*(1-.48*root)
        normal = unit(np.cross(np.gradient(fibres,axis=1),[0,0,1]))
        change = {k:attach(expression[k]) for k in ['brow_raise','brow_lower','blink']}
        ribbons('Brows',fibres,normal*width[:,:,None],change)

        # hm08 medial-to-lateral upper lid loop. Blink follows the exact
        # piecewise-linear edge, including when the brows are lowered.
        rim = lid_rim(ids,side)
        count = 54
        u = np.linspace(.038,.986,count)+rng.uniform(-.008,.008,count)
        t = np.linspace(0,1,4)[None,:]

        length = (1.+2.45*np.sin(u[:,None]*2.64))*rng.uniform(.64,1.17,(count,1))
        tilt = .11*(u[:,None]-.2)+rng.normal(0,.093,(count,1))
        hairs = np.stack([side*t*length*(u[:,None]-.27+tilt),
                          length*t*(tilt-.29+.52*t),length*t+.35],-1)
        width = rng.uniform(.053,.096,(count,1))*(1-t*.91)
        across = np.array([1.,.22,0])*width[:,:,None]
        change = {k:anchor(expression[k],rim,u,t.size).copy() for k in ['brow_raise','brow_lower','blink']}
        change['blink'][:,:,1] -= t*length*.58
        ribbons('Lashes',anchor(face,rim,u,t.size)+hairs,across,change)

        # A sparser row follows the lower lid as it rises into a blink.
        rim = np.searchsorted(ids,LOWER+(6784 if side==1 else 0))
        count = 25
        u = np.linspace(.216,.941,count)+rng.uniform(-.016,.016,count)
        length = (1.+.87*np.sin(u[:,None]*3.1))*rng.uniform(.67,1.18,(count,1))
        tilt = .48*(u[:,None]-.4)+rng.normal(0,.13,(count,1))
        hairs = np.stack([side*t*length*tilt,-length*t*(.29+.55*t),t*length*.81+.025],-1)
        width = rng.uniform(.037,.072,(count,1))*(1.-t*.92)
        change = {k:anchor(expression[k],rim,u,t.size) for k in ['brow_raise','brow_lower','blink']}
        ribbons('Lashes',anchor(face,rim,u,t.size)+hairs,np.array([1.,.07,.03])*width[:,:,None],change)
