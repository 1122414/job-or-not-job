"""Pattern pieces for a worn-in Oxford overshirt, cotton tee and charcoal trousers.

All functions return rest-pose coordinates in millimetres. The sleeves begin on
the actual armhole curve. Trim and seam lines follow the same skin as the panels.
"""
import numpy as np

from anatomy import mm
from surface import gauss, mh, mix, path, smooth, unit, weights

PI = np.pi
TAU = 2*PI


def xyz(x, y, z):
    return np.stack(np.broadcast_arrays(x,y,z),-1)


def sample(c, t):
    return np.stack([np.interp(t,c[0],row) for row in c[1:]],-1)


def dye(model):
    rng = np.random.default_rng(233)
    n = 512
    y,x = np.indices((n,n))
    twill = np.sin((x+y)*PI*.5)
    grain = rng.normal(0,5.,(n,n))
    thread = rng.normal(0,4.,(n,1))+rng.normal(0,4.,(1,n))
    variation = sum(rng.normal(0,1.25)*np.sin(TAU*(m*x+k*y)/n)
                    for m,k in [(1,0),(0,2),(6,2),(0,12),(17,2),(19,0),(0,28),(53,0),(0,65)])
    texture = 231 + twill*5. + grain + thread + variation
    woven = model.tile('Two-ply weave',np.repeat(texture[...,None],3,axis=2))
    jersey = model.tile('Combed jersey',np.repeat((240+grain*.7+thread*.42)[...,None],3,axis=2))
    return {
        "oxford":model.mat("Oxford | mist blue",(156,166,189),.88,tex=woven,two=True),
        "edge":model.mat("Rolled seams",(147,160,183),.9,two=True),
        "stitch":model.mat("Sewing thread",(188,198,215),.89),
        "jersey":model.mat("T-shirt | ecru",(230,224,214),.88,tex=jersey,two=True),
        "button":model.mat("Trocas shell",(220,214,199),.35,two=True),
        "hole":model.mat("Button perforations",(104,100,92),.74,two=True),
        "twill":model.mat("Slacks | graphite",(70,69,73),.87,tex=woven,two=True),
    }


def shirt_skin(v):
    x,y,z = v.T
    shoulder = .65*smooth(81,230,abs(x))*smooth(1240,1415,y)
    arm = smooth(170,263,abs(x))
    left = (x>0).astype(float)
    leg = .93*(1-smooth(767,1058,y))*(.12+.88*smooth(-46,94,z))
    split = smooth(-66,66,x)
    spine = 1-shoulder-leg
    s1 = smooth(1145,1295,y)
    s2 = smooth(1060,1160,y)
    s3 = smooth(991,1085,y)
    s4 = smooth(900,1015,y)
    return weights({'spine01':spine*s1,'spine02':spine*(s2-s1),'spine03':spine*(s3-s2),
                    'spine04':spine*(s4-s3),'spine05':spine*(1-s4),
                    'shoulder01.L':shoulder*left*(1-arm),'shoulder01.R':shoulder*(1-left)*(1-arm),
                    'upperarm01.L':shoulder*left*arm,'upperarm01.R':shoulder*(1-left)*arm,
                    'upperleg01.L':leg*split,'upperleg01.R':leg*(1-split)})


def shirt_sides(a):
    # Right armhole in the local drawing frame. Mirror only after adding ease.
    k = (1-np.cos(a))*.5
    return xyz(180+17*k-6*np.sin(a),1273+146*k,
               11-5*k+91*np.sin(a)-8*np.sin(a)**2)


def throat(t, front):
    curve = ([[55,1425,79],[69,1436,69],[81,1448,52],[87,1456,29],[88,1459,5]]
             if front else [[0,1471,-60],[34,1470,-57],[65,1465,-43],[82,1462,-20],[88,1459,5]])
    return path(curve,t)


def placket(h, sign):
    opening = np.interp(h,[796,869,980,1110,1210,1290,1390,1425],[63,60,53,45,39,34,43,55])
    return opening+sign*(1.9*np.sin(h*.023)+2.5*np.cos(h*.008))


def torso(s, h, front, sign, tee=False):
    # s=0 at centre front/back. s=1 at the side seam, where front and back meet.
    s,h = np.broadcast_arrays(s,h)
    w,front_z,back_z = np.moveaxis(sample([
        [790,840,905,960,1035,1120,1190,1240],
        [204,202,194,186,179,175,177,180],
        [148,151,154,160,156,156,159,161],
        [-137,-134,-133,-124,-110,-104,-111,-119]],h),-1,0)
    gap = placket(h,sign) if front and not tee else np.zeros_like(s)
    a0 = np.arcsin(gap/w)
    a = mix(a0,PI*.5,s)
    c = np.cos(a)
    f = np.sin(a)
    dz = front_z-11 if front else 11-back_z
    signed_angle = sign*(a if front else PI-a)
    # Relaxed vertical folds at the waist and oblique compression above the hem.
    phi = signed_angle
    below = 1-smooth(1190,1240,h)
    wrinkle = (2.6*np.sin(9*phi+h*.009)+1.8*np.sin(16*phi+h*.012)+
               .94*np.cos(22*phi-.002*h)+.82*np.sin(27*phi+.016*h))
    wrinkle += (3.25*np.sin(.067*h-3*phi)+2.1*np.sin(.114*h+5*phi))*gauss(h,975,106)
    wrinkle += 4.4*gauss(h,1012-92*np.sin(phi+.72),17)*np.sin(4*phi)
    wrinkle -= 3.9*gauss(h,1026-92*np.sin(phi+.72),11)*np.sin(4*phi)
    # Two longer tension folds run down from the armpit. The undershirt
    # itself gathers horizontally instead of sharing these vertical creases.
    slip = .24+.19*(h-850)/390+.07*np.sin(h*.018+1.6*sign)
    tension = 5.8*gauss(s,slip,.048)-4.4*gauss(s,slip+.076,.045)
    tension += 4.2*gauss(s,.683+.06*np.cos(.023*h),.07)
    wrinkle += tension*gauss(h,1080,168)
    wrinkle *= below*(.51+.49*smooth(0,.4,s))
    if not front:
        wrinkle *= smooth(0,.16,s)
    if tee:
        w = w-26
        dz = dz-15
        wrinkle = (4.1*np.sin(h*.081+2.4*phi)+2*np.sin(h*.149-3.2*phi)
                   +1.8*np.sin(.114*h-11*phi))*gauss(h,997,108)+.83*np.sin(7*phi+.021*h)
    x = (w+wrinkle)*f
    z = 11+(1 if front else -1)*(dz+wrinkle)*c*(1+.23*f*f)
    return xyz(x,h,z)


def upper(s, r, front, sign):
    s,r = np.broadcast_arrays(s,r)
    waist = torso(s,1240,front,sign)
    joint = throat(s/(13/38),front)
    shoulder = path([[88,1459,5],[117,1454,4],[143,1448,3],[175,1431,4],[197,1419,6]],(38*s-13)/25)
    top = np.where((s<13/38)[...,None],joint,shoulder)
    side = shirt_sides(PI*r*(1 if front else -1))
    # The shoulder cap has a rounded top while the placket is almost straight.
    vertical = mix(r,(1-np.cos(PI*r))*.5,s**2)
    ref = mix(np.array([180,1240,11]),np.array([197,1419,6]),vertical[...,None])
    p = mix(waist,top,vertical[...,None])+(side-ref)*(s**2.5)[...,None]
    x,y,z = np.moveaxis(p,-1,0)
    bow = np.sin(PI*r)*(1-s)
    # Wrap around the trapezius, leaving room for the chest and the T-shirt.
    x += (3.-10.*(1-s) if front else 6*s)*bow
    z += (1 if front else -1)*bow*(7+64*s)
    fold = (3.2*np.sin(13*s+.9*sign+2*r)+2.6*np.cos(24*s-3*r+sign)+1.5*np.sin(38*s+3*r+sign))*np.sin(PI*r)
    fold += 5*gauss(r,.26+.49*s,.12)*np.sin(5*s)*s*(1-s)
    fold += 3.2*np.sin(17.*s+1.7*r+sign)*gauss(s,.62,.26)*np.sin(PI*r)
    z += fold*(1-s**2)*(-smooth(0,.18,s) if not front else 1)
    return xyz(x,y,z)


def panel(s, t, front, sign):
    s,t = np.broadcast_arrays(s,t)
    # t=0 at the armpit. A slightly longer back with side vents.
    hem = (837-4*np.sin(s*3.1)+48*s**4 if front else 811+74*s**3)
    hem += 4*sign*np.sin(PI*s)
    h = 1240+np.minimum(t,0)*(1240-hem)
    base = torso(s,h,front,sign)
    top = upper(s,np.maximum(t,0),front,sign)
    base[...,1] += 33*s**2.5*smooth(-.36,0,t)
    p = np.where((t<0)[...,None],base,top)
    p[...,0] *= sign
    # Ease the open edges forward where the plackets fold over the tee.
    if front:
        p[...,2] += (1-smooth(.0,.19,s))*(3.7+3.1*np.sin(t*5+sign))*smooth(1.,.69,t)
    return p


def undershirt(model, mats):
    # Only the exposed front of the undershirt is tessellated below the jacket.
    angle = np.linspace(-1.32,1.32,45)
    t = np.r_[np.linspace(-1,0,40),np.linspace(.05,1,20)]
    a,r = np.meshgrid(angle,t)
    edge = 877+1.7*np.sin(5*a)-2*np.cos(2*a)
    h = 1240+np.minimum(0,r)*(1240-edge)
    # Narrow the hidden return near the belt. A full-width flat bib cuts
    # through the waistband during long strides, even behind the blue shirt.
    return_angle = a * (1.-.5*smooth(1140,994,h))
    p = torso(abs(return_angle)/PI*2,h,True,np.sign(a),True)
    p[...,2] += 9*smooth(1090,916,h)
    neck = xyz(71*np.sin(abs(a)*1.25),1408+30*(1-np.cos(a*1.25)),62*np.cos(a*1.25)+11)
    w = np.maximum(0,r)
    p = mix(p,neck,w[...,None])
    p[...,0] = np.sign(a)*abs(p[...,0])
    p[...,2] += 5.4*np.sin(PI*w)
    p[...,2] += (1.55*gauss(t,-.986,.014)-.73*gauss(t,-.94,.018))[:,None]
    shade = .985-.26*smooth(.19,.41,abs(a))-.12*gauss(w,.9,.025)
    uv = p[...,:2]*[.004,-.004]
    model.grid("Jersey",mats["jersey"],p,shirt_skin,uv=uv,color=shade.reshape(-1,1))
    # Close the round neck with an inward return. It meets the skin below the
    # clavicle even at a high camera angle and after a head turn.
    band = p[-1].copy()
    band[:,0] *= .67
    band[:,1] -= 10
    band[:,2] = (band[:,2]-11)*.61+11
    model.grid("Jersey",mats["jersey"],np.stack([p[-1],band]),shirt_skin,color=.68)
    a = np.linspace(1.65,TAU-1.65,35)
    back = xyz(72*np.sin(a),1408+30*(1-np.cos(a)),62*np.cos(a)+11)
    back[:,1] -= 23*smooth(1.7,3.14,np.minimum(a,TAU-a))
    inner = back*[.65,1.,.72]+[0,-13,2]
    outer = back*[1.22,1.,1.16]+[0,-45,-1]
    model.grid("Jersey",mats["jersey"],np.stack([outer,back,inner]),shirt_skin,color=.75)
    for k in [0,2]:
        model.cord("Jersey",mats["jersey"],p[k]+[0,0,.45],.72,shirt_skin)
    strip = np.array([p[-1]+[0,0,1.1], p[-2]+[0,0,1.8],p[-3]+[0,0,1.]])
    model.grid("Jersey",mats["jersey"],strip,shirt_skin,flip=True)
    for row in [strip[0],strip[-1]]:
        model.cord("Jersey",mats["jersey"],row,.85,shirt_skin)


def trouser_skin(v):
    # Continuity through the fly and crotch matters more than the source
    # panel ID. Follow the saddle transition in build_rigged_protagonist.
    x,y,z = v.T
    shin = smooth(97,296,y)
    thigh = smooth(348,598,y)
    hip = smooth(744,979,y)
    saddle = smooth(577,780,y)
    left = mix((x>=0).astype(float),smooth(-126,126,x),saddle)
    joints = {'spine05':hip}
    for side,share in [('.L',left),('.R',1-left)]:
        joints['foot'+side] = share*(1-shin)
        joints['lowerleg01'+side] = share*(shin-thigh)
        joints['upperleg01'+side] = share*(thigh-hip)
    return weights(joints)


def straighten_hem(p, faces):
    # Relax the folds on the old suit pants. Average across shared geometric
    # edges so a UV seam cannot change the contour of the cuff.
    v,ids = np.unique(p,axis=0,return_inverse=True)
    f = ids[faces]
    edges = np.stack((f.ravel(),np.roll(f,1,axis=1).ravel()),1)
    edges = np.unique(np.vstack([edges,edges[:,::-1]]),axis=0)
    a,b = edges.T
    valence = np.bincount(a)
    x,y,z = v.T
    h = smooth(328,103,y)
    center = 191.-.088*(y-86)
    along = np.interp(y,[70,105,174,276,340],[11,10,5,-11,-14])
    dx,dz = abs(x)-center,z-along
    angle = np.arctan2(dx,dz)
    radius = np.hypot(dx,dz)
    for _ in range(3):
        angle += .44*h*np.bincount(a,np.sin(angle[b]-angle[a]))/valence
        radius += .43*h*np.bincount(a,radius[b]-radius[a])/valence
    press = 2.9*np.cos(angle*5+y*.009)+1.9*np.sin(angle*8+y*.015)
    press += 2.6*np.sin(angle*3+y*.087)*gauss(y,145,48)
    press += 2.8*gauss(angle,0,.103)
    radial = mix(radius,69.+press,.79*h)
    x[:] = mix(x,np.sign(x)*(center+radial*np.sin(angle)),h)
    z[:] = mix(z,along+(radial+8*h)*np.cos(angle),h)
    y += (88.+7*np.cos(angle)-y)*smooth(130,76,y)*.57
    return v[ids]


def trousers(model, mats):
    source = mh.find('male_casualsuit01.mhclo')
    vertices,uv,faces,*_ = mh.clothing(source,True)
    # The two slacks charts occupy the middle third of the CC0 source layout.
    keep = [tri for _,tri in faces if all(.35<uv[t][0]<.715 for i,t in tri)]
    if len(keep)!=8660:
        raise ValueError("Unexpected male_casualsuit01 trouser charts")
    pairs,inv = np.unique(np.array(keep).reshape(-1,2),axis=0,return_inverse=True)
    ids,uv_ids = pairs.T
    p = mm(vertices)[ids]
    x,y,z = p.T
    ease = (1-smooth(510,805,y))
    cx = np.sign(x)*np.interp(y,[70,240,480,800],[191,177,152,108])
    x += (x-cx)*.066*ease
    z += (z-10)*.055*ease
    # More room over the instep and a softly pressed crease below the knee.
    y += smooth(188,77,y)*(7+8*smooth(32,75,z))
    taper = .13*smooth(750,930,y)+.11*smooth(905,989,y)
    x *= 1-.56*taper-.027*gauss(y,767,97)
    z *= 1-(taper+.103*smooth(867,962,y))*smooth(-104,22,z)
    z += (2.3*gauss(x-cx,0,11)-1.4*gauss(abs(x-cx),12,6))*smooth(19,51,z)*ease
    faces = inv.reshape(-1,3)
    p = straighten_hem(p,faces)
    shade = .997-.35*smooth(787,884,y)-.16*gauss(p[:,1],87,7)
    model.add("Charcoal_twill",mats["twill"],p,faces,trouser_skin,
              uv=np.array(uv)[uv_ids]*11,color=shade[:,None])
    # A dark facing sewn to the actual upper opening closes the view through
    # the garment from a low camera when the front of the shirt lifts.
    unique,idx = np.unique(p,axis=0,return_inverse=True)
    tri = idx[faces]
    edges = np.stack((tri.ravel(),np.roll(tri,1,axis=1).ravel()),1)
    _,indices,counts = np.unique(np.sort(edges,axis=1),axis=0,return_index=True,return_counts=True)
    boundary = edges[indices[counts==1],::-1]
    edge = boundary[unique[boundary[:,0],1]>600]
    ring,loops = np.unique(edge,return_inverse=True)
    a,b = loops.reshape(-1,2).T
    band = unique[ring]
    top = band*[.89,0.,.38]+[0,1039,-6]
    n = len(band)
    faces = np.concatenate([np.column_stack((a,b,b+n)),np.column_stack((a,b+n,a+n)),
                            np.column_stack((a+n,b+n,np.full_like(b,2*n)))])
    inside = np.vstack([band,top,[0,1043,0]])
    model.add("Charcoal_twill",mats["twill"],inside,faces,trouser_skin,
              uv=inside[:,[0,2]]*.003,color=.48)


def sleeve(model, mats, sign):
    ext = '.L' if sign==1 else '.R'
    start,elbow,wrist = [np.array(mh.heads[b+'.L'])*1000 for b in ('upperarm01','lowerarm01','wrist')]
    u,v = unit(elbow-start),unit(wrist-elbow)
    length = np.linalg.norm(elbow-start)
    a = np.linspace(0,TAU,41)[None,:]
    ring = shirt_sides(a)
    # Distance along the arm. Turn the cross-section through the elbow gradually.
    d = np.r_[np.linspace(107,186,8),np.linspace(190,length+80,26)][:,None]
    flex = smooth(length-56,length+52,d)
    tangent = unit(mix(u,v,flex[...,None]))
    inward = unit(np.cross(tangent,[0.,0.,1.]))
    forward = unit(np.cross(inward,tangent))
    radial = np.cos(a)[...,None]*inward+np.sin(a)[...,None]*forward
    center = elbow+tangent*(d[...,None]-length)
    center += (v-u)*gauss(d,length,37)[...,None]*6.
    fold = np.sin(7*a+.011*d+sign)*1.6+np.sin(5*a-.024*d)*1.4
    fold += 1.5*np.sin(3*a+d*.02)
    pinch = np.sin(.153*d+2.4*np.sin(a+sign*.8)+sign*.8)
    fold += (5.9*pinch+3.8*np.sin(.217*d-2.3*np.sin(a)))*gauss(d,length-16,61)
    fold += 3.*np.sin(d*.101+2*np.cos(a)-3.*np.sin(a*2))*gauss(d,224,89)
    fold *= 1-.85*smooth(length+22,length+56,d)
    radius = np.interp(d,[107,161,195,226,length,length+32,length+80],[60,60,60,62,63,59,50])+fold
    # Avoid excessive compression at the inner elbow in the authored A-pose.
    radius -= gauss(d,length,46)*smooth(.0,1.,np.sin(a))*6
    tube = center+radial*radius[...,None]
    # The crown blends from the inset armhole to the freer upper sleeve. A bias
    # at the top reproduces the slight outward bow of tailored cotton.
    q = np.linspace(0,1,10)[:-1,None]
    bulb = np.sin(PI*q)*(.5-.5*np.cos(a))**.56
    cap = mix(ring,tube[0],q[...,None])
    cap += xyz(5*bulb,16*bulb,4*np.sin(a)*bulb)
    cap += (1-np.cos(a))[...,None]*np.sin(PI*q)[...,None]*radial[0]*np.sin(12*a+sign)[...,None]*1.25
    p = np.concatenate([cap,tube])
    p[...,0] *= sign

    def skin(pts):
        local = pts*[sign,1,1]
        fraction = (local-elbow)@unit(u+v)
        lower = smooth(-46,43,fraction)
        # Use the exact body weights on the seam itself.
        dist = (local-start)@u
        shoulder = (1-smooth(0,125,dist))*(1-smooth(208,254,local[:,0]))
        x,y,z = local.T
        split = smooth(96,221,x)*smooth(1225,1407,y)
        base = (1-split)*shoulder
        return weights({'spine01':base,'shoulder01'+ext:shoulder*split*(1-smooth(155,235,x)),
                        'upperarm01'+ext:(1-shoulder)*(1-lower)+shoulder*split*smooth(155,235,x),
                        'lowerarm01'+ext:lower})

    body = skin(p.reshape(-1,3))
    base_j,base_w = shirt_skin(p[0])
    # The short inside of the armhole needs a longer transition than the
    # outside. Spread its weight change over the first part of the biceps.
    ramp = np.concatenate([q,1+(d[:10]-d[0])/66])
    transition = smooth(-.08,1+1.42*(.5+.5*np.cos(a))**.76,ramp)
    transition[0] = 0
    cap_j = np.repeat(base_j[None,:,:],len(ramp),axis=0)
    cap_w = base_w[None,:,:]*(1-transition)[...,None]
    upper = mh.index['upperarm01'+ext]
    empty = np.argmin(cap_w,axis=2)
    slot = np.where((cap_j==upper).any(axis=2),(cap_j==upper).argmax(axis=2),empty)
    rows,cols = np.indices(slot.shape)
    cap_j[rows,cols,slot] = upper
    cap_w[rows,cols,slot] += transition
    shoulder = cap_j.reshape(-1,4),cap_w.reshape(-1,4)
    # Include the beginning of the elbow falloff at the inside of the sleeve.
    # Otherwise an abrupt upper/lower-arm split overstretches one short edge.
    lower = mh.index['lowerarm01'+ext]
    saved = np.sum(body[1][:len(shoulder[0])] * (body[0][:len(shoulder[0])] == lower),axis=1)
    for target,values in zip(body,shoulder):
        target[:len(values)] = values
    for i in np.flatnonzero(saved):
        j,w = body[0][i],body[1][i]
        w *= 1-saved[i]
        slot = np.argmin(w)
        j[slot],w[slot] = lower,saved[i]
        w /= w.sum()
    shade = np.concatenate([.99-.19*(np.cos(a)*.5+.5)*np.ones_like(q),
                            .961+np.minimum(fold*.017,.039)])
    shade[0] *= .78
    uv = np.stack(np.meshgrid(np.linspace(0,1.78,len(a[0])),np.linspace(0,1.56,len(p))),2)
    model.grid("Sleeves",mats["oxford"],p,body,flip=sign>0,uv=uv,color=shade.reshape(-1,1))
    model.cord("Sleeves",mats["edge"],p[0],.86,shirt_skin)
    model.cord("Sleeves",mats["stitch"],p[0]+[0,1.,0],.42,shirt_skin)
    end_radial = radial[-1]
    # A cuff is a folded strip with visible wall thickness, a lower return and
    # a second, slightly uneven roll tucked underneath.
    axial = np.array([32,29,30,36,54,65,75,78,79,78,73,69])[:,None]
    radii = np.array([54,60,62,61,58,57.6,56,54,49,45,44,48])[:,None]
    lift = 3*np.sin(a+sign*.9)+2*np.cos(3*a)
    radii = radii+1.78*np.sin(4*a+sign+axial*.044)+1.2*np.cos(7*a)
    cuff = elbow+(axial+lift+sign*2.4)[...,None]*v+end_radial*radii[...,None]
    cuff[...,0] *= sign
    color = np.broadcast_to(np.array([.51,.78,.91,.93,.965,.92,.87,.84,.68,.51,.46,.51])[:,None],
                            cuff.shape[:2])
    model.grid("Rolled cuffs",mats["oxford"],cuff,skin,flip=sign>0,
               uv=xyz(1.58*a/TAU,axial*.0042,0)[...,:2],color=color.reshape(-1,1))
    for row in [3,6]:
        model.cord("Rolled cuffs",mats["stitch"],cuff[row],.72,skin)
    model.cord("Rolled cuffs",mats["edge"],cuff[2],1.3,skin)


def collar(model, mats, sign):
    # The collar stand is partly visible at the open throat. The folded edge
    # rolls over it, then falls outwards to a point just above the chest.
    a = np.linspace(0,2,39)
    base = np.where((a<=1)[:,None],throat(a,True),throat(2-a,False))
    rim = path([[54,1444,83],[62,1463,59],[69,1484,32],[71,1493,5],
                [64,1496,-27],[35,1498,-48],[0,1499,-53]],a*.5)
    w = np.linspace(0,1,7)[:,None]
    stand = mix(base,rim,w[...,None])
    stand[...,0] *= sign
    model.grid("Collar",mats["oxford"],stand,shirt_skin,flip=sign<0,color=.79)
    # The inner shoulder of the T-shirt closes the gap between crew and stand.
    inner = base.copy()
    inner[:,0] *= .51
    inner[:,1] -= 22+24*smooth(.83,.31,a)
    inner[:,2] = (inner[:,2]-10)*.58+10
    inner_edge = base.copy()
    inner_edge[:,1] -= 15*smooth(.74,0,a)
    shoulder = np.stack([inner,mix(inner,inner_edge,.58),inner_edge])[:,8:]
    shoulder[:,0,1] -= [11,7,2]
    shoulder[...,0] *= sign
    model.grid("Jersey",mats["jersey"],shoulder,shirt_skin,flip=sign>0,color=.83)
    r,f = np.meshgrid(a,np.linspace(0,1,12))
    skirt = path([[116,1381,99],[111,1402,85],[108,1417,65],[105,1435,42],
                  [103,1441,9],[91,1446,-32],[67,1451,-55],[35,1455,-67],[0,1457,-71]],a*.5)
    out = unit(xyz(np.sin(.71+1.216*r),0,np.cos(.71+1.216*r)))
    flap = mix(rim,skirt,f[...,None])
    flap += out*(np.sin(PI*f)*9+2.5)[...,None]
    flap[...,1] += 4.7*np.sin(PI*f)*np.exp(-r**2)
    flap[...,0] *= sign
    tones = (.95+.05*gauss(f,.135,.19)-.12*gauss(f,1,.063))
    uv = np.stack([r*.615,f*.33],2)
    model.grid("Collar",mats["oxford"],flap,shirt_skin,flip=sign>0,uv=uv,color=tones.reshape(-1,1))
    for points in [flap[-1],flap[:,0],flap[0]]:
        model.cord("Collar",mats["edge"],points,1.22,shirt_skin)
    model.cord("Collar",mats["stitch"],flap[-2],.44,shirt_skin)
    model.cord("Collar",mats["stitch"],flap[:,1],.42,shirt_skin)


def button(model, mats, pos, along, horizontal, radius=6.2):
    # Raised rim, recessed centre, darker perforations and a crossed thread.
    up = unit(along)
    right = unit(horizontal)
    n = unit(np.cross(right,up))
    if n[2]<0:
        n *= -1
    az = np.linspace(0,TAU,17)[:-1]
    radial = right*np.cos(az)[:,None]+up*np.sin(az)[:,None]
    r = np.array([.94,1.,.985,.76,.60,.04])[:,None,None]*radius
    h = np.array([.15,1.9,2.55,2.66,1.85,1.86])[:,None,None]
    grid = pos+n*h+radial*r
    model.grid('Shell buttons',mats["button"],grid,shirt_skin,wrap=True)
    core = pos+n*1.95
    for dx in (-1.,1.):
        for dy in (-1.,1.):
            pt = core+right*dx*1.45+up*dy*1.38
            ring = np.vstack([pt,pt+radial[::2]*.94])
            tri = [[0,k+1,(k+1)%8+1] for k in range(8)]
            model.add("Shell buttons",mats["hole"],ring,tri,shirt_skin)
        stripe = right*1.38+up*dx*1.36
        model.cord("Shell buttons",mats["button"],[core-stripe,core+n*.64,core+stripe],.41,shirt_skin,5)


def details(model, mats, sign):
    t = np.r_[np.linspace(-1,0,42),np.linspace(.05,1,20)]
    s,r = np.meshgrid([0.,.011,.03,.067,.11,.123,.129],t)
    strip = panel(s,r,True,sign)
    strip[...,2] += np.array([1.1,2.4,2.1,2.35,2.1,1.92,1.1])
    shade = np.broadcast_to([.86,.98,.949,.958,.941,.894,.73],s.shape)
    model.grid("Plackets",mats["oxford"],strip,shirt_skin,flip=sign<0,
               uv=np.stack([s,strip[...,1]*.004],2),color=shade.reshape(-1,1))
    for i in [0,-1]:
        model.cord("Plackets",mats["edge"],strip[:,i],.86,shirt_skin)
    for i in [2,-3]:
        model.cord("Plackets",mats["stitch"],strip[:,i],.38,shirt_skin,5)
    for t in [.58,.105,-.197,-.436,-.668,-.887]:
        p = panel(.063,t,True,sign)+[0,0,2.6]
        up = panel(.063,t+.012,True,sign)-panel(.063,t-.012,True,sign)
        cross = panel(.105,t,True,sign)-panel(.024,t,True,sign)
        if sign<0:
            button(model,mats,p,up,cross)
        else:
            end = unit(up)*6.8
            model.cord("Buttonholes",mats["edge"],[p-end,p+end],.94,shirt_skin)
            for j in (-1,1):
                off = j*unit(cross)*1.05+[0,0,.14]
                model.cord("Buttonholes",mats["stitch"],[p+off-end,p+off+end],.41,shirt_skin,5)
    for front in [True,False]:
        s = np.linspace(0,1,39)
        for offset,mat,size in [(0,'edge',1.08),(.012,'stitch',.49)]:
            hem = panel(s,-1+offset,front,sign)
            model.cord("Hem",mats[mat],hem,size,shirt_skin)
    shoulder = panel(np.linspace(0,1,39),.52,False,sign)
    model.cord("Yoke",mats["edge"],shoulder,1.,shirt_skin)
    model.cord("Yoke",mats["stitch"],shoulder+[0,2.75,-1.3],.58,shirt_skin)


def pocket(model, mats):
    # The point of the patch pocket sits on the wearer's left chest.
    a,b = np.meshgrid(np.linspace(0,1,16),np.linspace(0,1,18))
    s = .20+.481*a
    lower = -.164-.057*(1-abs(2*a-1))
    h = mix(lower*403.,47.+a*8.,b)
    t = np.where(h<0,h/403,h/189)
    pts = panel(s,t,True,1)
    pts[...,0] += 1.4*a
    pts[...,2] += 2.75+np.sin(PI*a)*(2.3*gauss(b,.9,.28)+1.7*np.sin(PI*b))
    shade = .952-.11*gauss(b,.875,.041)-.106*gauss(b,0,.07)-.09*gauss(a,.011,.055)
    uv = np.stack([a*.385,b*.546],2)
    model.grid("Breast pocket",mats["oxford"],pts,shirt_skin,uv=uv,color=shade.reshape(-1,1))
    for edge in [pts[:,0],pts[:,-1],pts[0],pts[-1],pts[-3]]:
        model.cord("Breast pocket",mats["edge"],edge,.84,shirt_skin)
    for line in [pts[:,1],pts[:,-2],pts[1],pts[-2]]:
        model.cord("Breast pocket",mats["stitch"],line,.4,shirt_skin,5)


def seated_folds(model, clips):
    """Shape the two hems over the lap using the project's seated hip angle.

    Compute the desired cloth surface in the seated frame, then undo its
    weighted rotation. This keeps every seam attached through both poses.
    """
    sit = next(c for c in clips if c["name"]=="sit")
    qx,_,_,qw = sit["rotations"]["upperleg01.L"][0]
    c,s = 1-2*qx*qx,2*qx*qw
    hip = np.array(mh.heads['upperleg01.L'])*1000
    legs = [mh.index[b] for b in ['upperleg01.L','upperleg01.R']]
    # The embedded take is seated on a 460 mm cushion. Correct the loss
    # of volume behind the thighs caused by bending the pelvis. Use the
    # root offset of this actual take, not the height of the original cast.
    shift = (np.array(sit['root'][0])-mh.heads['root'])*1000
    panels = {'Oxford','Plackets','Buttonholes','Shell buttons','Hem','Jersey','Charcoal_twill'}
    for (name,mat),parts in model.parts.items():
        if name not in panels:
            continue
        for v,f,j,w,uv,color,n,shapes in parts:
            x,y,z = v.T
            influence = np.sum(w*np.isin(j,legs),axis=1)
            co = 1+(c-1)*influence
            si = s*influence
            length = co**2+si**2
            bend_y = hip[1]+co*(y-hip[1])-si*(z-hip[2])
            bend_z = hip[2]+si*(y-hip[1])+co*(z-hip[2])
            if name=='Charcoal_twill':
                height = bend_y + shift[1]
                depth = bend_z + shift[2]
                rear = smooth(-280,176,depth)*smooth(420,206,depth)
                outer = smooth(183,75,abs(x))
                room = 61*rear*outer*smooth(805,500,height)*smooth(602,665,y)
                # Gently flatten the loaded patch and leave the front
                # thigh, knee and waist untouched.
                space = height-460.
                desired = space-room
                drop = space-.5*(desired+np.hypot(desired,4.))
                drop = np.maximum(0,drop)
                shapes['seated_support'] = xyz(np.zeros_like(drop),-co*drop/length,si*drop/length)
                continue
            lap = smooth(1060,962,y)
            angle = smooth(-5,106,z)
            u = (1006-y)/178
            wave = np.sin(x*.032+y*.085)*gauss(y,961,83)
            lift = 1004-22*u+wave*3.1+(z-120)*.23
            push = z+u*56+6*np.sin(u*6+np.sin(x*.015))*gauss(y,975,80)
            dy = lap*angle*(lift-bend_y)
            dz = lap*angle*(push-bend_z)
            spread = 19*smooth(119,183,abs(x))*smooth(-50,4,z)*lap
            offset = xyz(np.sign(x)*spread,(co*dy+si*dz)/length,(co*dz-si*dy)/length)
            shapes['seated_fold'] = offset


def wardrobe(model):
    mats = dye(model)
    trousers(model,mats)
    undershirt(model,mats)
    pocket(model,mats)
    for side in [-1,1]:
        sleeve(model,mats,side)
        collar(model,mats,side)
        details(model,mats,side)
        for front in [True,False]:
            s,t = np.meshgrid(np.linspace(0,1,39),np.r_[np.linspace(-1,0,42),np.linspace(.05,1,20)])
            p = panel(s,t,front,side)
            shade = 1-.13*smooth(.78,.98,s)*gauss(t,.06,.38)
            shade -= .16*gauss(s,.28,.19)*gauss(t,.79,.22)
            shade -= .12*gauss(s,.96,.08)*smooth(-.9,-.15,t)
            if front:
                shade -= .15*gauss(s,.12,.021)
            uv = np.stack([s*1.1,p[...,1]*-.0045],-1)
            model.grid("Oxford",mats["oxford"],p,shirt_skin,flip=(side<0)==front,
                       uv=uv,color=shade.reshape(-1,1))
