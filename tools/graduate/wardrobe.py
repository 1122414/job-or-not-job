"""Pattern pieces for a worn-in Oxford overshirt, cotton tee and charcoal trousers.

All functions return rest-pose coordinates in millimetres. The sleeves begin on
the actual armhole curve. Trim and seam lines follow the same skin as the panels.
"""
import numpy as np

from anatomy import mm
from surface import gauss, mh, mix, noise, path, project, relief, smooth, unit, weights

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

    def grain(cells):
        return noise(rng,cells,n)

    def shades(label,field):
        return model.tile(label,np.repeat(field[...,None],3,axis=2))

    # Oxford has a pronounced, imperfect cross-grain. Keep the slubs short so
    # it reads as dyed cotton at medium distance, not regularly spaced stripes.
    weft = grain((307,18))*.77+grain((145,29))*.63+grain((48,11))*.31
    warp = grain((21,345))*.74+grain((11,132))*.88+grain((9,49))*.34
    twill = np.sin((x+y)*PI*.5)
    thread = grain(511)
    fleck = grain(208)+grain(84)*.72+grain(43)*.45
    variation = 1.35*grain(7)+1.32*grain(18)+1.91*grain(31)
    weave = 1.14*np.sin(PI*x*.75)*np.cos(PI*y*.875)+thread*.75+weft*.46+warp*.55
    cloth = 218.+weave*5.8+weft*2.63+warp*2.95+variation+fleck*4.76
    woven = shades('Indigo yarn and undyed weft',cloth)
    cotton = model.tile('Oxford weave',relief(.77*weave+.67*fleck+.48*warp,.127))
    knit = grain((36,354))*.71+.54*thread+.36*fleck
    jersey = shades('Combed jersey',235.+knit*6.7+variation*.64)
    loops = model.tile('Cotton stitch',relief(knit,.106))
    rib = np.cos(TAU*x*101/n+.15*grain(14))+.49*knit
    ribbing = shades('Neck ribbing',230+rib*10.+5.*knit)
    ribbed = model.tile('Rib columns',relief(rib,.136))
    wool = .71*thread+.67*twill+.74*fleck+.54*weft
    slacks = shades('Graphite melange',219+wool*8.83+variation*1.36+grain(9)*2.85)
    diagonal = model.tile('Diagonal twill',relief(wool,.132))
    return {
        "oxford":model.mat("Oxford | mist blue",(153,158,179),.89,tex=woven,normal=cotton,two=True),
        "edge":model.mat("Rolled seams",(133,140,161),.9,two=True),
        "stitch":model.mat("Sewing thread",(153,160,178),.89),
        "jersey":model.mat("T-shirt | ecru",(232,227,218),.89,tex=jersey,normal=loops,two=True),
        "rib":model.mat("Crew neck | cotton",(233,227,218),.88,tex=ribbing,normal=ribbed,two=True),
        "button":model.mat("Trocas shell",(208,201,185),.41,two=True),
        "hole":model.mat("Button perforations",(101,91,79),.74,two=True),
        "welt":model.mat("Tonal stitching | smoke",(53,51,55),.945,two=True),
        "twill":model.mat("Slacks | graphite",(69,67,69),.89,tex=slacks,normal=diagonal,two=True),
    }


def shirt_skin(v):
    x,y,z = v.T
    shoulder = .65*smooth(81,230,abs(x))*smooth(1240,1415,y)
    arm = smooth(170,263,abs(x))
    left = (x>0).astype(float)
    # Let the longer rear tails follow a trailing thigh at toe-off.
    rear = smooth(-12,-112,z)*smooth(40,96,abs(x))
    leg = .93*(1-smooth(767,1058,y))*(.12+.88*smooth(-46,94,z)+.235*rear)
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
    curve = ([[54,1422,78],[65,1431,69],[74,1439,51],[80,1444,30],[82,1446,6]]
             if front else [[0,1466,-60],[34,1462,-57],[62,1454,-43],[78,1448,-20],[82,1446,6]])
    return path(curve,t)


def placket(h, sign):
    opening = np.interp(h,[796,869,980,1110,1210,1290,1390,1425],[64,59,54,46,41,34,39,53])
    return opening+sign*(2.94*np.sin(h*.022)+2.7*np.cos(h*.008))


def torso(s, h, front, sign, tee=False):
    # s=0 at centre front/back. s=1 at the side seam, where front and back meet.
    s,h = np.broadcast_arrays(s,h)
    w,front_z,back_z = np.moveaxis(sample([
        [790,840,905,960,1035,1120,1190,1240],
        [201,202,195,190,184,181,179,180],
        [148,151,154,158,149,141,145,149],
        [-137,-134,-133,-124,-110,-101,-102,-108]],h),-1,0)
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
    # An open cotton panel buckles at the belt and gathers under the arms.
    # These are paired peaks and valleys, not a repeating ripple.
    tuck = 1035.+sign*23+70*s+71*s*s+12*np.sin(4*s+sign)
    crease = gauss(h,tuck,20)-1.16*gauss(h,tuck+19,15)
    wrinkle += crease*(5.8+1.6*sign)*gauss(s,.72,.23)
    wrinkle += 4.83*(gauss(h,916-45*s,15)-.85*gauss(h,927-47*s,10))*gauss(s,.42,.24)
    wrinkle += (1.8*np.sin(44*phi+h*.013)+1.55*np.sin(26*phi-h*.009))*gauss(h,950,202)
    wrinkle += .69*np.sin(h*.181+4*np.cos(7*phi))*gauss(h,1010,132)
    wrinkle += 2.2*(gauss(h,1078.-114.*s+15.*sign,16.)-.81*gauss(h,1094.-114.*s+15.*sign,13.))*gauss(s,.4,.25)
    # Folds change direction as the armhole pulls against the open hem.
    drag = 1116.+sign*34.-103.*s+15.*np.sin(5.*s+sign)
    wrinkle += (4.3*gauss(h,drag,14.)-2.95*gauss(h,drag+18.,10.))*gauss(s,.44,.22)
    wrinkle += (5.3*gauss(s,.167+.046*sign+.0007*(h-975.),.034)
                -3.4*gauss(s,.218+.046*sign+.00078*(h-975.),.034))*gauss(h,957.,101.)
    wrinkle *= below*(.59+.51*smooth(0,.4,s))*smooth(1.,.943,s)
    if front and not tee:
        # The fabric bordering the placket is flatter than the relaxed
        # panel below the pocket. It catches a narrow shadow along the seam.
        wrinkle += 3.62*gauss(s,.156+.015*np.sin(h*.03),.042)*gauss(h,1100.,119.)
    if not front:
        wrinkle *= smooth(0,.16,s)
        wrinkle += (5.2*gauss(s,.19,.043)-4.6*gauss(s,.247,.04))*smooth(918,1190,h)*smooth(1.,.82,s)
        wrinkle += 3.*np.sin(27*s+sign+h*.009)*gauss(h,1050,139)*smooth(0,.21,s)*smooth(1,.82,s)*below
    if tee:
        w = w-26
        dz = dz-15
        wrinkle = (4.1*np.sin(h*.081+2.4*phi)+2*np.sin(h*.149-3.2*phi)
                   +1.8*np.sin(.114*h-11*phi))*gauss(h,997,108)+.83*np.sin(7*phi+.021*h)
        sit = 982.+28*np.sin(phi*1.9)+5.*np.cos(11*phi)
        wrinkle += (6.5*gauss(h,sit,11)-4.9*gauss(h,sit+13,8))*gauss(phi,.12,.41)
        wrinkle += 3.9*gauss(h,916.-41*phi,12)*np.cos(5*phi)
        wrinkle += 1.8*np.sin(.116*h-3*phi+np.cos(7*phi))*gauss(h,1081,126)
        bunch = 1012.+39.*phi+9.*np.sin(11.*phi)
        wrinkle += 6.7*(gauss(h,bunch,15.)-gauss(h,bunch+17.,11.))*gauss(phi,-.05,.26)
        wrinkle += (4.1*gauss(h,934.+27.*phi,10.)-3.2*gauss(h,946.+27.*phi,6.))*gauss(phi,.15,.25)
    x = (w+wrinkle)*f
    if not tee:
        # A shallow side dart below the armhole. Keep the front panels
        # out of the sleeve through the forward reach at the desk.
        tuck = smooth(963.,1088.,h)*smooth(1240.,1173.,h)
        x -= 7.9*smooth(.645,.946,f)*tuck
    z = 11+(1 if front else -1)*(dz+wrinkle)*c*(1+.23*f*f)
    return xyz(x,h,z)


def upper(s, r, front, sign):
    s,r = np.broadcast_arrays(s,r)
    waist = torso(s,1240,front,sign)
    joint = throat(s/(13/38),front)
    shoulder = path([[82,1446,6],[115,1440,5],[144,1433,3],[173,1424,4],[197,1419,6]],(38*s-13)/25)
    top = np.where((s<13/38)[...,None],joint,shoulder)
    side = shirt_sides(PI*r*(1 if front else -1))
    # The shoulder cap has a rounded top while the placket is almost straight.
    vertical = mix(r,(1-np.cos(PI*r))*.5,s**2)
    vertical += smooth(.25,.42,s)*(1-s**2)*r**3*(1.-r)
    ref = mix(np.array([180,1240,11]),np.array([197,1419,6]),vertical[...,None])
    p = mix(waist,top,vertical[...,None])+(side-ref)*(s**2.5)[...,None]
    x,y,z = np.moveaxis(p,-1,0)
    bow = np.sin(PI*r)*(1-s)
    # Wrap around the trapezius, leaving room for the chest and the T-shirt.
    x += (3.-10.*(1-s) if front else 6*s)*bow*(1-smooth(.81,1.,r)*smooth(.25,.37,s))
    z += (1 if front else -1)*bow*(7+64*s)
    fold = (3.2*np.sin(13*s+.9*sign+2*r)+2.6*np.cos(24*s-3*r+sign)+1.5*np.sin(38*s+3*r+sign))*np.sin(PI*r)
    fold += 5*gauss(r,.26+.49*s,.12)*np.sin(5*s)*s*(1-s)
    fold += 3.2*np.sin(17.*s+1.7*r+sign)*gauss(s,.62,.26)*np.sin(PI*r)
    fold += (3.7*np.sin(34*s+4.1*r+sign)+2.55*np.cos(51*s+3*r+2*sign))*np.sin(PI*r)*gauss(s,.82,.28)
    fold += (6.3*gauss(s,.89-.24*r,.035)-4.6*gauss(s,.94-.26*r,.045))*np.sin(PI*r)
    if front:
        fold += (2.85*np.sin(42.*s+2.3*r+sign)+1.53*np.sin(73.*s-r+sign))*gauss(s,.31,.22)*np.sin(PI*r)
        fold += (3.6*gauss(r,.82-.84*s,.073)-2.2*gauss(r,.95-.84*s,.08))*gauss(s,.25,.16)
    if not front:
        opening = 1.-smooth(.45,.53,r)
        fold += 3.4*np.sin(46*s+sign*2+r*.9)*gauss(r,.41,.32)*opening*np.sin(PI*r)
        fold += (5.2*gauss(s,.19,.043)-4.6*gauss(s,.247,.04))*opening
        fold += (3.*gauss(r,.55,.031)-2.6*gauss(r,.487,.021))*smooth(.02,.12,s)*smooth(.97,.86,r)
    if front:
        # The exposed placket curls outward at the collar button and
        # falls back onto the chest after the first buttonhole.
        edge = smooth(.211,.0,s)
        roll = gauss(r,.802+.042*sign,.125)
        x += edge*(8.2*roll-5.98*gauss(r,.514,.143))*np.sin(PI*r)
        z += edge*(11.7*roll-3.25*gauss(r,.626,.092))*smooth(1.,.886,r)
        fold += 5.96*gauss(s,.079+.025*sign,.044)*gauss(r,.765,.17)*np.sin(PI*r)
    z += fold*(1-s**2)*(-smooth(0,.18,s) if not front else 1)
    return xyz(x,y,z)


def panel(s, t, front, sign):
    s,t = np.broadcast_arrays(s,t)
    # t=0 at the armpit. A slightly longer back with side vents.
    hem = (833-2*np.sin(s*PI)+52*s**4 if front else 807+78*s**3)
    hem += 4*sign*np.sin(PI*s)
    h = 1240+np.minimum(t,0)*(1240-hem)
    base = torso(s,h,front,sign)
    top = upper(s,np.maximum(t,0),front,sign)
    base[...,1] += 33*s**2.5*smooth(-.36,0,t)
    p = np.where((t<0)[...,None],base,top)
    if not front:
        p[...,2] -= 5.*smooth(930,815,h)*smooth(-35,-114,p[...,2])*gauss(p[...,0],112,80)
    if front:
        ripple = np.sin(p[...,1]*.136+sign)+.82*np.sin(p[...,1]*.223+s*16+sign)
        p[...,2] += ripple*(gauss(s,.132,.034)+.72*gauss(s,.018,.025))*smooth(1.,.51,t)
    # Turn the bottom edge inwards and tuck a small fold above the stitch.
    p[...,2] += (1.55*gauss(t,-.979,.021)-.95*gauss(t,-.934,.026))*(1-s)*(1 if front else -1)
    p[...,0] *= sign
    # Ease the open edges forward where the plackets fold over the tee.
    if front:
        p[...,2] += (1-smooth(.0,.19,s))*(3.7+3.1*np.sin(t*5+sign))*smooth(1.,.69,t)
    return p


def crew(a):
    lift = 1396+42*(1-np.cos(a))-34*smooth(1.65,PI,abs(a))
    # Leave room for the asymmetric neck weights beside the tendons.
    ease = 7.2*gauss(abs(a),.98,.34)
    return xyz((70+ease)*np.sin(a),lift,(69+ease)*np.cos(a)+11)


def undershirt(model, mats):
    # Only the exposed front of the undershirt is tessellated below the jacket.
    angle = np.linspace(-1.32,1.32,45)
    t = np.r_[np.linspace(-1,0,40),np.linspace(.05,1,20)]
    a,r = np.meshgrid(angle,t)
    edge = 875+1.3*np.sin(5*a)-1.5*np.cos(2*a)
    h = 1240+np.minimum(0,r)*(1240-edge)
    # Narrow the hidden return near the belt. A full-width flat bib cuts
    # through the waistband during long strides, even behind the blue shirt.
    return_angle = a * (1.-.5*smooth(1140,994,h))
    p = torso(abs(return_angle)/PI*2,h,True,np.sign(a),True)
    p[...,2] += 9*smooth(1090,916,h)
    # Set the hidden sides of the tee farther inside the plackets during a stride.
    p[...,2] -= 7.*smooth(31,74,abs(p[...,0]))*smooth(1045,937,h)
    neck = crew(abs(a)*1.25)
    w = np.maximum(0,r)
    p = mix(p,neck,w[...,None])
    p[...,0] = np.sign(a)*abs(p[...,0])
    p[...,2] += (4.1+1.83*np.sin(12*a+w*1.5)+2.2*np.sin(18*a-2.3*w))*np.sin(PI*w)
    p[...,2] += (1.9*np.sin(25*a+4.*w)-1.5*np.sin(31*a-3.*w))*gauss(w,.85,.138)
    p[...,2] += 1.55*np.sin(16*a+3.*w)*gauss(w,.94,.092)
    p[...,1] += (1.3*np.sin(5*a-1.7*w)+.35*np.sin(22*a))*gauss(w,.98,.086)
    p[...,2] += 1.36*np.sin(23*a-1.35*w)*gauss(w,.85,.12)*np.sin(PI*w)
    p[...,2] -= 1.85*gauss(w,.873,.027)
    p[...,2] += (2.9*np.sin(5.3*a+1.13*w)+2.4*np.sin(11.7*a-3.13*w))*gauss(w,.76,.23)
    p[...,2] += (1.55*gauss(t,-.986,.014)-.73*gauss(t,-.94,.018))[:,None]
    shade = .985-.26*smooth(.23,.41,abs(a))-.089*gauss(w,.9,.025)
    uv = p[...,:2]*[.004,-.004]
    model.grid("Jersey",mats["jersey"],p,shirt_skin,uv=uv,color=shade.reshape(-1,1))
    # Close the round neck with an inward return. It meets the skin below the
    # clavicle even at a high camera angle and after a head turn.
    a = np.linspace(1.65,TAU-1.65,35)
    back = crew(np.where(a>PI,a-TAU,a))
    back[0],back[-1] = p[-1,-1],p[-1,0]
    border = np.concatenate([p[-1],back[1:]])
    inner = border.copy()
    inner[:,0] *= .67
    inner[:,1] -= 11
    inner[:,2] = (inner[:,2]-11)*.61+11
    model.grid("Jersey",mats["jersey"],np.stack([border,inner]),shirt_skin,color=.68)
    for k in [0,2]:
        model.cord("Jersey",mats["jersey"],p[k]+[0,0,.45],.72,shirt_skin)
    # Roll the ribbing into the neckline. Tuck both ends underneath
    # the collar stand so that no undershirt tab crosses its front edge.
    offset = smooth(1.21,.72,abs(angle))
    strip = p[[-1,-2,-3]].copy()
    strip[1] = mix(strip[0],strip[1],.86)
    strip[2] = mix(strip[0],strip[2],.87)
    strip[...,2] += offset*np.array([.85,1.71,.81])[:,None]
    u,v = np.meshgrid(np.linspace(0,1.51,len(strip[0])),[0,.035,.07])
    model.grid("Jersey neckline",mats["rib"],strip,shirt_skin,flip=True,uv=np.stack([u,v],2))
    # Carry the upper seam around the nape. Tuck both ends of the lower
    # stitch behind the plackets where the ribbing joins the shoulders.
    model.cord("Jersey",mats["jersey"],border+[0,0,1.],.76,shirt_skin)
    trim = strip[-1].copy()
    taper = smooth(.93,1.32,abs(angle))
    trim[:,2] -= 2.75*taper
    model.cord("Jersey",mats["jersey"],trim,.76-.68*taper,shirt_skin)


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
    radial = mix(radius,66.9+press,.81*h)
    x[:] = mix(x,np.sign(x)*(center+radial*np.sin(angle)),h)
    z[:] = mix(z,along+(radial+8*h)*np.cos(angle),h)
    y += (84.+11*np.cos(angle)-y)*smooth(130,76,y)*.57
    y += (3.7*np.sin(angle+.44)+2.5*np.cos(2*angle))*h
    return v[ids]


def split_panels(p,uv,f):
    """Subdivide the CC0 triangles on their own charts before adding small folds."""
    edges = np.stack([f,np.roll(f,-1,axis=1)],axis=2).reshape(-1,2)
    pairs,index = np.unique(np.sort(edges,axis=1),axis=0,return_inverse=True)
    ab,bc,ca = (index.reshape(-1,3)+len(p)).T
    a,b,c = f.T
    faces = np.concatenate([np.column_stack(v) for v in
                            [(a,ab,ca),(ab,b,bc),(ca,bc,c),(ab,bc,ca)]])
    return [np.vstack([val,val[pairs].mean(1)]) for val in (p,uv)]+[faces]


def drape(p,faces):
    # Relax the angular silhouette below the knees. Weld equal positions for
    # this operation only, including duplicate vertices on adjacent UV charts.
    unique,idx = np.unique(p,axis=0,return_inverse=True)
    tri = idx[faces]
    edges = np.stack([tri.ravel(),np.roll(tri,1,axis=1).ravel()],axis=1)
    a,b = np.unique(np.vstack([edges,edges[:,::-1]]),axis=0).T
    rate = smooth(691,521,unique[:,1])*smooth(96,124,unique[:,1])
    step = .44*rate[:,None]/np.bincount(a)[:,None]
    for _ in range(3):
        n = np.zeros_like(unique)
        np.add.at(n,a,unique[b]-unique[a])
        unique += n*step
    x,y,z = unique.T
    side = np.sign(x)
    center = np.interp(y,[80,182,256,355,437,535,638,724,790],[190,183,176,171,163,142,127,113,101])
    depth = np.interp(y,[80,182,256,355,437,535,638,724],[13,4,-10,-13,-3,15,18,17])
    dx,dz = abs(x)-center,z-depth
    angle = np.arctan2(dx,dz)

    def crease(h,w):
        return gauss(y,h,w)-.89*gauss(y,h+w*1.22,w*.73)

    # Below the patella, at the popliteal crease, then compression over the
    # shoe. Keep the two legs slightly different and leave seated contact alone.
    anterior = smooth(-57,43,dz)
    outside = smooth(-72,34,dx)
    fold = (6.6+1.45*side)*crease(459+dx*.38*side-8*side,18)*anterior
    fold += 5.25*crease(402-.55*dx+17*side,16)*gauss(angle,.41,1.17)
    fold += 3.9*crease(552+.37*dz+13*side,13)*outside
    fold += 5.9*crease(471-23*np.sin(angle+side*.74),13)*(1-anterior)
    fold += 4.3*crease(512+26*np.sin(angle-side*.9),15)*(1-anterior)
    fold += 3.2*crease(422+.34*dx,16)*(1-anterior)
    fold += 4.68*crease(138+side*12+21*np.cos(angle-1.14*side),13.)*(.52+.53*anterior)
    fold += (4.35-side)*crease(172+28*np.sin(angle-.43*side),16.)*anterior
    fold += 4.8*crease(182-37*np.cos(angle+.83*side),14.)*(1.-anterior)
    fold += 3.86*crease(224+dx*.69+side*11.,18.)*outside
    fold += (1.8*np.cos(5*angle-y*.017)+1.36*np.sin(8*angle+y*.014))*gauss(y,291,178)
    fold += 2.6*gauss(angle,.06*side,.081)*gauss(y,312,207)
    fold += (2.3*gauss(y,110,6.2)-1.73*gauss(y,119,5.7))*gauss(angle,0.,2.76)
    fold *= smooth(605,542,y)*smooth(82,103,y)
    fold += 3.7*crease(377.+.73*dx+side*19.,21.)*gauss(angle,-.61,.61)
    # Let the pressed line fade before the area supporting the palms.
    fold += (2.5*gauss(angle,.047*side,.117)-1.28*gauss(angle,-.13,.14))*gauss(y,496.,90.)*smooth(576.,496.,y)
    fold += gauss(y,293.,146.)*(3.66*gauss(angle,.28-.0011*y,.164)-2.5*gauss(angle,.58-.0011*y,.27))
    # The outseam and the concealed front zip interrupt the diffuse cloth.
    line = gauss(angle,1.575,.063)*smooth(838,720,y)
    width = 1.52*gauss(y,251,115)+1.02*gauss(y,395,85)+2.18*gauss(y,471,75)
    x += (fold+width-line*1.48)*side*np.sin(angle)
    z += fold*np.cos(angle)
    z += (2.1*gauss(x,-5,7)-2.6*gauss(x,4,4))*smooth(777,815,y)*smooth(25,107,z)
    tint = .969-.30*smooth(787,884,y)-.19*gauss(y,87,7)-.23*line+.024*np.minimum(fold,0.)
    return unique[idx],tint[idx]


def trouser_trim(model, mats, p, faces):
    # A narrow tonal welt follows the actual side of each leg, including the
    # folds over the shoes. Project after draping, never onto the rest cylinder.
    y = np.linspace(102,845,198)
    z = np.interp(y,[102,182,256,355,437,535,638,724],[13,4,-10,-13,-3,15,18,17])
    for sign in [-1,1]:
        v = p[:,[2,1,0]]*[1,1,sign]
        side = faces[v[faces,2].min(1)>120]
        idx,bary = project(v,side,np.column_stack([z,y]))
        line = np.einsum('ij,ijk->ik',bary,p[idx])
        model.cord("Charcoal_twill",mats["welt"],line+[sign*.12,0.,0.],.87,trouser_skin,5)
    y = np.linspace(800,945,35)
    x = 3.5-4.6*smooth(838.,798.,y)
    idx,bary = project(p,faces[p[faces,2].min(1)>52],np.column_stack([x,y]))
    fly = np.einsum('ij,ijk->ik',bary,p[idx])
    model.cord("Charcoal_twill",mats["welt"],fly+[0,0,.25],1.08,trouser_skin,6,color=.72)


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
    p,tex,faces = split_panels(p,np.array(uv)[uv_ids]*11,faces)
    p,shade = drape(p,faces)
    model.add("Charcoal_twill",mats["twill"],p,faces,trouser_skin,uv=tex,color=shade[:,None])
    trouser_trim(model,mats,p,faces)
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
    d = np.r_[np.linspace(107,186,10),np.linspace(190,length+77,34)][:,None]
    flex = smooth(length-56,length+52,d)
    tangent = unit(mix(u,v,flex[...,None]))
    inward = unit(np.cross(tangent,[0.,0.,1.]))
    forward = unit(np.cross(inward,tangent))
    radial = np.cos(a)[...,None]*inward+np.sin(a)[...,None]*forward
    center = elbow+tangent*(d[...,None]-length)
    center += (v-u)*gauss(d,length,37)[...,None]*6.
    fold = np.sin(7*a+.011*d+sign)*1.6+np.sin(5*a-.024*d)*1.4
    fold += 1.5*np.sin(3*a+d*.02)
    fold += 2.5*np.sin(11*a+.029*d+sign)*gauss(d,163.,82.)
    fold += (2.46*np.cos(13*a+.021*d+sign)+2*np.sin(9*a-.033*d))*gauss(d,128,86)
    # Longitudinal tension above the elbow, then diagonal folds at different
    # heights on the outside and the inside of the rolled sleeve.
    for center_y,depth,slant,span,phase in [(191,4.8,19.,11.,.38),(224,7.2,-23.,9.,-.4),
                                            (245,6.4,13.,7.,.11),(267,5.9,-17.,8.,.6)]:
        line = center_y+slant*np.cos(a+phase*sign)+6.1*np.sin(2*a+phase+sign)
        shape = gauss(d,line,span)-.91*gauss(d,line+span*1.17,span*.77)
        fold += depth*shape*(.84+.41*np.sin(3*a-4.*phase+sign))
    fold += 3.4*np.sin(d*.112+2*np.cos(a)-3.*np.sin(a*2)+sign)*gauss(d,224,82)
    fold *= 1-.89*smooth(length+22,length+51,d)
    radius = np.interp(d,[107,161,195,226,length,length+32,length+77],[59,59,60,62,63,58,47])+fold
    # Avoid excessive compression at the inner elbow in the authored A-pose.
    radius -= gauss(d,length,46)*smooth(.0,1.,np.sin(a))*5.46
    # Flatten the cloth under the arm, with the most ease at the back.
    contact = smooth(.08,.94,np.cos(a))
    radius -= 13.8*contact*smooth(78,length-88,d)*smooth(length+31,length-10,d)
    radius -= 7.9*gauss(a,TAU-.83,.54)*gauss(d,198,53)
    radius -= 2.7*contact*gauss(d,187.,38.)
    tube = center+radial*radius[...,None]
    # The crown blends from the inset armhole to the freer upper sleeve. A bias
    # at the top reproduces the slight outward bow of tailored cotton.
    q = np.linspace(0,1,13)[:-1,None]
    bulb = np.sin(PI*q)*(.5-.5*np.cos(a))**.56
    cap = mix(ring,tube[0],q[...,None])
    cap += xyz(-2.8*bulb,2.55*bulb,2.32*np.sin(a)*bulb)
    folds = 2.9*np.sin(12*a+sign+1.64*q)+1.6*np.cos(17*a-2.21*q+sign)
    cap += ((1-np.cos(a))*np.sin(PI*q)*folds*.89)[...,None]*radial[0]
    p = np.concatenate([cap,tube])
    p[...,0] *= sign

    def skin(pts):
        local = pts*[sign,1,1]
        fraction = (local-elbow)@unit(u+v)
        lower = smooth(-48,45,fraction)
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
                            .961+np.minimum(fold*.021,.052)])
    shade *= 1.-.126*smooth(.33,.99,np.cos(a))*smooth(155.,221.,np.r_[q[:,0]*107.,d[:,0]])[:,None]
    shade[0] *= .78
    uv = np.stack(np.meshgrid(np.linspace(0,1.78,len(a[0])),np.linspace(0,1.56,len(p))),2)
    model.grid("Sleeves",mats["oxford"],p,body,flip=sign>0,uv=uv,color=shade.reshape(-1,1))
    model.cord("Sleeves",mats["edge"],p[0],.86,shirt_skin)
    model.cord("Sleeves",mats["stitch"],p[0]+[0,1.,0],.42,shirt_skin)
    end_radial = radial[-1]
    # A cuff is a folded strip with visible wall thickness, a lower return and
    # a second, slightly uneven roll tucked underneath.
    axial = np.array([35,31,32,37,54,65,74,77,78,77,73,67])[:,None]
    radii = np.array([54,59,61.7,60,57,56.7,54,53.2,52,50,49,50])[:,None]
    lift = 4.6*np.sin(a+sign*.65)+3.4*np.cos(3*a)+.86*sign
    lift = lift+7.1*np.cos(a-.8*sign)*smooth(66,32,axial)
    radii = radii+2.45*np.sin(4*a+sign+axial*.052)+1.42*np.cos(7*a)
    radii += (4.2*np.sin(3*a+.149*axial)-2.81*np.cos(2*a+.097*axial+sign))*gauss(axial,52,16)
    radii += 2.5*gauss(axial,32,19)*np.cos(4*a+sign)
    radii -= 2.17*smooth(.23,.91,np.cos(a))*gauss(axial,36.,14.)
    radii[8:] = np.maximum(radii[8:],48.7)
    cuff = elbow+(axial+lift+sign*2.4)[...,None]*v+end_radial*radii[...,None]
    cuff[...,0] *= sign
    color = np.broadcast_to(np.array([.51,.78,.91,.93,.965,.92,.87,.84,.68,.51,.46,.51])[:,None],
                            cuff.shape[:2])
    model.grid("Rolled cuffs",mats["oxford"],cuff,skin,flip=sign>0,
               uv=xyz(1.58*a/TAU,axial*.0042,0)[...,:2],color=color.reshape(-1,1))
    for row in [3,6]:
        model.cord("Rolled cuffs",mats["stitch"],cuff[row],.72,skin)
    model.cord("Rolled cuffs",mats["edge"],cuff[2],1.15,skin)

    # Expose a sliver of the folded-back sleeve above one side of the roll.
    t = np.linspace(0,1,6)[:,None]
    rise = 11.5+8.3*np.sin(a+.66*sign)+5.1*np.cos(2*a)
    roll = (axial[2]+lift[2]+sign*2.4)-(1-t)*rise+t*8.
    depth = radii[2]-.8+2.3*np.sin(PI*t)-3.9*(1.-t)**3-4.9*t**3
    overlap = elbow+roll[...,None]*v+end_radial*depth[...,None]
    overlap[...,0] *= sign
    model.grid("Turnback",mats["oxford"],overlap,skin,flip=sign>0,
               color=(.61+.25*np.sin(PI*t)*np.ones_like(a)).reshape(-1,1),
               uv=xyz(1.58*a/TAU,roll*.005,0)[...,:2])


def collar(model, mats, sign):
    # The collar stand is partly visible at the open throat. The folded edge
    # rolls over it, then falls outwards to a point just above the chest.
    a = np.linspace(0,2,39)
    base = np.where((a<=1)[:,None],throat(a,True),throat(2-a,False))
    rim = path([[49,1419,92],[58,1450,66],[67,1475,37],[67,1484,9],
                [58,1492,-20],[34,1496,-38],[0,1497,-43]],a*.5)
    rim[:,1] += sign*2.85*smooth(1.4,0,a)
    rim[:,0] -= sign*2.27*gauss(a,.155,.22)+4.41*gauss(a,.42,.35)
    rim[:,1] += 3.15*gauss(a,.27,.22)+5.6*gauss(a,.87,.57)
    w = np.linspace(0,1,7)[:,None]
    stand = mix(base,rim,w[...,None])
    stand[...,2] += 4.14*np.sin(PI*w)*gauss(a,0,.21)
    stand[...,0] *= sign
    model.grid("Collar",mats["oxford"],stand,shirt_skin,flip=sign<0,color=.81,
               uv=xyz(a*.65,w*.20,0)[...,:2])
    for i,radius in [(0,1.),(1,.41)]:
        model.cord("Collar",mats["edge" if i==0 else "stitch"],stand[:,i],radius,shirt_skin)
    # The inner shoulder of the T-shirt closes the gap between crew and stand.
    inner = crew(np.interp(a,[0.,.4,1.,2.],[1.13,1.22,1.65,PI]))
    shoulder = mix(inner,base,w[...,None])
    shoulder[...,1] -= np.sin(w*PI)*1.48
    # Roll the front end down into the crew neck instead of leaving a
    # cut edge over the opening where the bib meets the collar stand.
    turn = (1-smooth(.0,.41,a))*np.sin(w*PI)
    shoulder[...,1] -= 7.8*turn
    shoulder[...,2] -= 5.1*turn
    shoulder[...,0] *= sign
    model.grid("Jersey",mats["jersey"],shoulder,shirt_skin,flip=sign>0,color=.83,
               uv=xyz(a*.55,w*.21,0)[...,:2])
    # Roll the shoulder piece down into the front jersey under the placket.
    # Its inner edge disappears under the ribbing, with no exposed tab.
    rim_front = shoulder[:,0]
    turn_in = rim_front+xyz(sign*np.linspace(3.,11.,len(w)),-17.,np.linspace(3.,-27.,len(w)))
    fold = mix(rim_front,turn_in,w[...,None])
    fold[...,2] += np.sin(w*PI)*3.5
    model.grid("Jersey",mats["jersey"],fold,shirt_skin,flip=sign>0,color=.89,
               uv=fold[...,:2]*[.004,-.004])
    r,f = np.meshgrid(a,np.linspace(0,1,12))
    skirt = path([[99.3,1387,70],[102,1399,62],[104,1416,48],[100,1434,34],
                  [94,1448,6],[82,1445,-25],[61,1449,-49],[34,1454,-62],[0,1457,-68]],a*.5)
    skirt[:,1] += 3.8*sign*gauss(a,.08,.36)
    skirt[:,0] -= 3.*sign*gauss(a,.08,.32)
    out = unit(xyz(np.sin(.71+1.216*r),0,np.cos(.71+1.216*r)))
    flap = mix(rim,skirt,f[...,None])
    flap += out*(np.sin(PI*f)*(3.36+2.63*gauss(r,.36,.45))+1.9+1.21*np.sin(14*r+4.*f)*np.sin(PI*f))[...,None]
    flap[...,1] += 3.1*np.sin(PI*f)*np.exp(-r**2)+.77*np.cos(13*r+sign)*f**3
    flap[...,2] += 3.1*f*gauss(r,.0,.24)
    flap[...,1] -= 5.1*np.sin(PI*f)*gauss(r,0,.16)
    twist = gauss(r,.0,.25)*np.sin(PI*f)
    flap[...,0] += twist*(-5.2+4.21*sign)
    flap[...,1] += twist*(1.8*sign+2.5*np.sin(1.38*PI*f))
    flap[...,2] += 4.15*np.sin(PI*r*2.81+sign*.73)*np.sin(PI*f)*gauss(r,.051,.38)
    flap[...,0] *= sign
    # Round the two exposed corners and turn the tip into the shirt.
    tip = gauss(r,0.,.093)*gauss(f,1.,.164)
    flap[...,0] -= sign*tip*2.52
    flap[...,1] += tip*1.96
    flap[:,0,2] += np.sin(PI*f[:,0])*3.14
    tones = (.965+.03*gauss(f,.135,.19)-.13*gauss(f,1,.063)-.062*gauss(f,.91,.04))
    uv = np.stack([r*.591,f*.242],2)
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
    for t in [.876,.551,.183,-.126,-.375,-.611,-.839]:
        p = panel(.063,t,True,sign)+[0,0,2.6]
        up = panel(.063,t+.012,True,sign)-panel(.063,t-.012,True,sign)
        cross = panel(.105,t,True,sign)-panel(.024,t,True,sign)
        if sign<0:
            button(model,mats,p,up,cross,4.9 if t>.8 else 6.2)
        else:
            end = unit(up)*6.8
            model.cord("Buttonholes",mats["edge"],[p-end,p+end],.94,shirt_skin)
            for j in (-1,1):
                off = j*unit(cross)*1.05+[0,0,.14]
                model.cord("Buttonholes",mats["stitch"],[p+off-end,p+off+end],.41,shirt_skin,5)
    for front in [True,False]:
        s = np.linspace(0,1,39)
        for offset,mat,size in [(0,'edge',.97),(.016,'stitch',.36)]:
            hem = panel(s,-1+offset,front,sign)
            model.cord("Hem",mats[mat],hem,size,shirt_skin)
    shoulder = panel(np.linspace(0,1,39),.52,False,sign)
    model.cord("Yoke",mats["edge"],shoulder,1.,shirt_skin)
    model.cord("Yoke",mats["stitch"],shoulder+[0,2.75,-1.3],.58,shirt_skin)


def pocket(model, mats):
    # The point of the patch pocket sits on the wearer's left chest.
    a,b = np.meshgrid(np.linspace(0,1,16),np.linspace(0,1,18))
    s = .206+.424*a
    lower = -.164-.057*(1-abs(2*a-1))
    h = mix(lower*376.,38.+a*5.,b)
    t = np.where(h<0,h/403,h/189)
    pts = panel(s,t,True,1)
    pts[...,0] += 2.*a
    pts[...,2] += 2.38+np.sin(PI*a)*(2.94*gauss(b,.93,.18)+1.91*np.sin(PI*b))
    pts[...,2] += 2.15*np.sin(PI*a)*np.sin(PI*b)*np.sin(10.*a-2.4*b)
    pts[...,1] -= 1.57*np.sin(PI*a)*b**3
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
            if name=='Charcoal_twill':
                bend_z = hip[2]+si*(y-hip[1])+co*(z-hip[2])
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
            for key,cosine,sine in [('seated_fold',c,s),('low_seat',0.,-1.)]:
                shapes[key] = fold_pattern(x,y,z,hip,influence,cosine,sine,
                                           name=='Jersey',key=='low_seat')


def fold_pattern(x,y,z,hip,influence,c,s,tee,low):
    co,si=1+(c-1)*influence,s*influence
    bend_y=hip[1]+co*(y-hip[1])-si*(z-hip[2])
    bend_z=hip[2]+si*(y-hip[1])+co*(z-hip[2])
    # Desired profiles are defined on a seated body, then unskinned.
    # The lower cushion tips the thighs upward towards the torso.
    cth = smooth(1150 if low else 1110,1005 if low else 963,y)
    lap = cth*smooth(-38,127,z)
    travel = (1000-y)/170
    drape = smooth(40,160,abs(x))
    column = smooth(12,75,abs(x))
    ripple = 1.54*np.sin(.094*y+.031*x)+1.17*np.sin(.125*y-.022*x)
    outer = 0 if tee else 1
    if low:
        h = 1056.-9*travel-18*(1-column)+4.2*outer
        forward = 131+45*travel+14*outer
    else:
        h = 998.-20*travel-4*(1-column)+6.5*outer
        forward = 142+56*travel+12*outer
    lift = h+ripple-7*drape
    push = forward-40*drape+2.1*np.cos(.074*y+.015*x)
    push += .23*(z-145+40*drape)
    dy = lap*(lift-bend_y)
    dz = lap*(push-bend_z)
    spread = 16*smooth(119,183,abs(x))*smooth(-50,4,z)*cth
    length = co**2+si**2
    return xyz(np.sign(x)*spread,(co*dy+si*dz)/length,(co*dz-si*dy)/length)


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
            shade = .974-.16*smooth(.78,.98,s)*gauss(t,.06,.38)
            shade -= .23*gauss(s,.27,.21)*gauss(t,.89,.19)
            shade -= .12*gauss(s,.96,.08)*smooth(-.9,-.15,t)
            if front:
                shade -= .15*gauss(s,.12,.021)
            uv = np.stack([s*1.1,p[...,1]*-.0045],-1)
            model.grid("Oxford",mats["oxford"],p,shirt_skin,flip=(side<0)==front,
                       uv=uv,color=shade.reshape(-1,1))
