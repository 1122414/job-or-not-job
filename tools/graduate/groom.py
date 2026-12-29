"""Swept three-dimensional locks and tapered hair cards for the graduate's side part."""
import numpy as np

from surface import gauss, mix, noise, path, project, relief, smooth, unit

PI = np.pi
TAU = 2*PI


def fibres(rng):
    """Four swatches of root-to-tip fibres, from solid locks to a few flyaways."""
    size = 512
    atlas = np.zeros((size,4*size,4))
    t = np.linspace(0,1,size)[:,None]
    x = np.arange(size)[None,:]
    for k,(count,width) in enumerate([(179,1.87),(74,1.82),(34,2.05),(48,1.82)]):
        opacity = np.zeros((size,size))
        tone = np.zeros_like(opacity)
        for strand in range(count):
            start = rng.uniform(.035,.965)
            amp = rng.uniform(.006,.033)
            offset = amp*np.sin(rng.uniform(3,8)*t + rng.uniform(0,6))
            p = (start+offset+.012*np.sin(11.*t+start*19.)+rng.uniform(-.062,.062)*t)*size
            w = width*rng.uniform(.8,2.2)
            taper = np.clip((rng.uniform(.71,1.06)-abs(start-.5)*.35-t)*15,0,1)
            a = np.maximum(0,1-np.abs(x-p)/w)*taper
            value = np.clip(rng.normal(54+3*k,37),8,137)*(.62+.38*np.sin(t*3.09))
            tone += a*value
            opacity += a
        tone = tone/np.maximum(opacity,.001)
        # Coarser locks must retain tonal variation at the portrait mip.
        # Pull highlights into groups of fibres which follow the curl.
        grain = np.sin(x*.206+4.3*np.sin(4.1*t)+k)+.41*np.sin(x*.531+9.*t)
        tone *= np.clip(1.+.21*grain+.16*np.cos(.084*x+5.1*t),.53,1.47)
        # Fill the transparent texels too so coarser mip levels stay dark brown, not white.
        part = atlas[:,size*k:size*(k+1)]
        part[:,:,:3] = np.where((opacity>.02)[:,:,None],tone[:,:,None],25)*[1.037,.96,.949]
        alpha = np.clip(opacity*(1.54 if k==0 else 1.31),0,1)
        if k==0:
            alpha = np.maximum(alpha,.58*smooth(.837,.48,t))
        part[:,:,3] = alpha*255*smooth(0,.17,x/size)*smooth(1,.83,x/size)*smooth(.0,.135,t)
    return atlas


def hairline(theta):
    a = np.abs(theta)
    return np.interp(a,[0,.32,.62,.81,.99,1.12,1.19,1.25,1.31,1.36,1.45,1.6,1.76,1.9,2.14,2.46,PI],
                     [1664,1670,1658,1645,1635,1616,1594,1588,1594,1609,1617,1621,1604,1575,1548,1530,1525])


def scalp(angle,y,volume):
    h = [1505,1540,1570,1600,1630,1660,1680,1700,1716,1726,1732,1735]
    width = np.interp(y,h,[59,64,72,79,81,82,79,71,57,44,28,1.7])
    back = np.interp(y,h,[-22,-27,-44,-61,-69,-68,-60,-43,-22,-6,12,43])
    front = np.interp(y,h,[127,144,152,156,158,155,145,129,107,89,74,47])
    c = np.cos(angle)
    x = (width+volume)*np.sin(angle)
    z = (back+front)*.5+((front-back)*.5+volume)*c
    return np.stack([x,y,z],-1)


def add_hair(model,face,tri):
    rng = np.random.default_rng(616)
    atlas = fibres(rng)
    swatch = model.tile('Graphite fibres',atlas)
    shafts = model.tile('Longitudinal ridges',relief(atlas[:,:,0]/35.+atlas[:,:,3]/595.,.84))
    hair = model.mat('Hair | black tea',(226,224,223),.651,tex=swatch,normal=shafts,mask=.398,two=True)
    # Keep the outer fringe separate for coverage blending in real time.
    # Reuse the same textures so the portable material still clips cleanly.
    fringe = model.mat('Hair | wisps',(219,217,216),.671,tex=swatch,normal=shafts,mask=.304,two=True)
    # A continuous dark grain under the cards remains visible at the roots
    # and when the foreground strands are removed by texture filtering.
    bed = np.random.default_rng(14)
    stubble = noise(bed,(15,380),512)+.66*noise(bed,(31,123),512)
    base = model.tile('Short undercut',(187+35*stubble)[...,None]*[1.04,.99,.97])
    roots = model.mat('Hair | roots',(58,48,44),.81,tex=base,two=True)
    theta = np.linspace(-PI,PI,100,endpoint=False)
    t = np.linspace(0,1,32)[:,None]
    undercut = hairline(theta)+5.6+9.1*gauss(theta,.09,.37)+1.42*np.cos(40*theta)+.61*np.cos(65*theta)
    undercut += 9.4*gauss(theta,.0,.67)+6.1*gauss(abs(theta),1.23,.16)
    y = mix(undercut,1735,t)
    ang = theta+np.sin(t*PI)*.04
    cap = scalp(ang,y,-7.3+smooth(0,.29,t)*12.5)
    cap = np.concatenate([cap,cap[:,:1]],axis=1)
    cap_uv = np.stack(np.meshgrid(np.linspace(0,3.,cap.shape[1]),t.flatten()*1.6),axis=2)
    model.grid('Hairline',roots,cap,'head',uv=cap_uv,
               color=(.62+.37*smooth(.18,0,t)*np.ones(cap.shape[1])).reshape(-1,1))
    model.cord('Hairline',roots,[[0,1732,45],[0,1735,45]],3,'head',8)

    fine = model.mat('Hair | flyaways',(49,40,39),.68,two=True)

    def shape_layers(points, t, kind, phase):
        # A soft envelope prevents a wide ribbon from jutting above the crown.
        px,py,pz = np.moveaxis(points,-1,0)
        crown = 1754 - 9*smooth(4.,43.,px) - .0048*px**2 - .0025*(pz-63)**2
        crown -= 5.6*gauss(px,14.,10.)*smooth(36,119,pz)
        high = np.maximum(py-crown+8,0.)
        py -= high**2/(high+9.)*(.47 if kind>=2 else .84)
        # Taper the profile into the nape even on the upper, swept layers.
        # An unconstrained outer guide can leave a corner behind the ear.
        back = np.interp(py,[1522,1540,1570,1600,1624,1653,1670,1702,1728,1745,1757],
                         [-29,-40,-58,-73,-82,-85,-84,-66,-40,-9,24])
        back += .0043*px**2+3.1*gauss(py,1636,64)
        left = np.maximum(back+4.-pz,0.)
        pz += left**2/(left+5.)*(.36 if kind>1 else .88)
        forehead = np.interp(py,[1580,1640,1672,1698,1710,1730,1746,1757],
                             [149,160,164,168,168,158,137,108])
        high = np.maximum(pz-forehead+2.,0.)
        pz -= high**2/(high+7.)*(.39 if kind>=2 else .88)
        # Break the solid edge of the temple and shape a shorter undercut.
        pinch = smooth(63,84,abs(px))*gauss(py,1613,34)*gauss(pz,48,52)
        px *= 1.-.079*pinch
        py += pinch*2.94
        points[1:-1] = .70*points[1:-1]+.15*(points[2:]+points[:-2])
        # Soft irregularities in the outer layers keep the wave from
        # following a single polished arc in silhouette.
        lifted = smooth(1614.,1690.,py)*smooth(-42.,61.,pz)
        ripple = np.sin(px*.15+py*.112+pz*.102)+.65*np.sin(pz*.184-px*.105)
        py += lifted*ripple*(1.1 if kind==0 else 2.13)
        px += lifted*np.sin(py*.158+.051*pz)*(.78 if kind==0 else 1.49)
        # Taper the low, dark roots towards the part to open up the forehead.
        line = gauss(px,13.,25.)*smooth(128.,151.,pz)*gauss(py,1662.,18.)
        py += (13.4 if kind<2 else 2.3)*line
        py += (4.6+np.sin(.118*px+.078*pz)*3.25)*smooth(1650.,1752.,py)
        py += 5.6*gauss(px,10.,25.)*smooth(129.,156.,pz)*gauss(py,1660.,28.)
        py -= 2.3*gauss(px,12.,19.)*smooth(110.,144.,pz)*gauss(py,1704.,25.)
        # The heavier front locks sweep out of the part in a fan.
        # Keep the solitary finer ends relaxed over the brow.
        split = smooth(101.,153.,pz)*gauss(py,1662.,52.)*gauss(px,11.,40.)
        px += (5.6 if kind<2 else 1.15)*np.tanh((px-11.)/17.)*split
        py += (6.9 if kind<2 else .55)*split
        px -= (6.7 if kind<2 else 1.4)*gauss(px,-28.,26.)*gauss(py,1650.,29.)*smooth(126.,160.,pz)
        px += np.sign(px)*gauss(py,1667.,42.)*smooth(64.,99.,abs(px))*3.29
        # Sweep the crown across the part instead of mirroring two convex
        # lobes. The short bank stays tucked behind the ear.
        crown = smooth(1649.,1730.,py)*smooth(9.,127.,pz)
        px += 10.6*crown*gauss(px,9.,48.)
        py += crown*(3.7*gauss(px,-20.,34.)-3.1*gauss(px,50.,26.))
        front = smooth(108.,154.,pz)*gauss(py,1648.,50.)
        # Leave a narrow sliver of skin above the long eyebrow.
        px -= 4.1*gauss(px,-32.,24.)*front*gauss(py,1649.,23.)
        tail = smooth(.37,.98,t)[:,None]
        px += front*gauss(px,-34.,23.)*tail*(2. if kind<2 else 4.)
        py -= front*gauss(px,-25.,31.)*tail*(2.7 if kind<2 else 6.2)
        # The jagged tips of the guide envelope would otherwise be
        # visible in silhouette. Preserve both ends of each strand.
        for _ in range(2 if kind<2 else 1):
            points[1:-1] = .5*points[1:-1]+.25*(points[:-2]+points[2:])
        # Let the long side break the smooth arc into small flocks.
        fall = smooth(-53.,-98.,px)*smooth(45.,123.,pz)*smooth(1640.,1680.,py)
        px -= fall*(2.3+2.6*np.sin(.185*py+.058*pz))
        py += fall*(1.36*np.sin(phase*14.4)+1.68*np.cos(.249*px+.063*pz))
        # Let the longest side lie back over the crown. Otherwise the
        # transverse layers are seen end-on as a row of spikes in profile.
        high = smooth(1719.,1760.,py)*gauss(px,-22.,53.)
        pz -= high*(12.7+4.1*np.sin(phase*3.6))
        py -= high*(1.65+1.45*gauss(pz,35.,38.))
        # Fold the short side towards the temple, where the profile
        # used to show daylight between the fringe and the sideburn.
        temple = smooth(42.,96.,px)*smooth(1690.,1631.,py)*smooth(62.,113.,pz)
        px -= 6.12*temple
        pz -= 6.7*temple

    def lock(points,width,kind=0,phase=0.,tilt=0.,fitted=False):
        # Carry the width axis through changes of curvature. Reversing at the
        # crown would give the hair a flat, folded corner in silhouette.
        length = np.linalg.norm(np.diff(points,axis=0),axis=1).sum()
        rows = int(np.clip(length*(.112 if kind>0 else .094),8 if fitted else 10,24))
        t = np.linspace(0,1,rows)
        c = path(points,t)
        guide = c.copy() if fitted else None
        c[1:-1] = .52*c[1:-1]+.24*(c[2:]+c[:-2])
        tangent = unit(np.gradient(c,axis=0))
        up = unit((c-[0,1623,41])/[.87,1.,1.23])
        cross = np.cross(tangent,up)
        start = int(np.argmax(np.linalg.norm(cross,axis=1)))
        for step in [-1,1]:
            for j in range(start+step,rows if step==1 else -1,step):
                prev = cross[j-step]
                if np.dot(cross[j],prev)<0:
                    cross[j] *= -1
                cross[j] = .45*cross[j]+.55*(prev-np.dot(prev,tangent[j])*tangent[j])
        cross = unit(cross)
        n = unit(np.cross(cross,tangent))
        spin = tilt*(.24+.76*t)+.245*np.sin(t*5.7+phase)
        w = cross*np.cos(spin[:,None])+n*np.sin(spin[:,None])
        height = unit(np.cross(w,tangent))
        u = np.linspace(-1,1,3 if kind<2 else 2)
        scale = width*np.interp(t,[0,.21,.54,.78,1],[.21,.92,1.,.69,.052])
        drift = u[None,:,None]*w[:,None]
        ridge = (.154 if kind else .218)*(1-u*u)[None,:,None]*height[:,None]
        # The hairline already follows the sculpt and needs no bulk shaping.
        points = (guide if fitted else c)[:,None]+scale[:,None,None]*(drift+ridge)*.5
        if not fitted:
            shape_layers(points,t,kind,phase)
        # Preserve the flow through the whole width and break up the
        # specular response between the ridges of neighbouring locks.
        plane = unit(.45*up[:,None]+.55*(height[:,None]+.55*u[None,:,None]*w[:,None]))
        normal = unit(plane-.57*tangent[:,None]*np.sum(plane*tangent[:,None],axis=2,keepdims=True))
        tone = rng.uniform(.53,1.44)*(.66+.34*np.sin(2.8*t))
        color = np.repeat(tone,len(u))[:,None]
        if kind==3:
            model.grid("Fine hair",fine,points,"head",n=normal,color=color)
        else:
            swatch_id = 3 if kind==2 and phase>2. else kind
            uv = np.stack(np.meshgrid((swatch_id+.5+u*.496)/4,t*.996+.002),2)
            x,y,z = points[-1].mean(axis=0)
            outer = kind==2 or (kind==1 and y<1655. and z>76.)
            outer |= y<1635. and abs(x)>26. and z>61.
            outer |= y<1551. and abs(x)>49.
            if outer:
                model.grid("Soft fringe",fringe,points,"head",uv=uv,n=normal,color=color)
            else:
                model.grid("Short hair",hair,points,"head",uv=uv,n=normal,color=color)

    # Overlapping low layers follow the occipital bone down towards the nape.
    for layer,count in enumerate([57,65,67,55]):
        for a in np.linspace(-PI,PI,count,endpoint=False):
            if abs(a)<.78:
                continue
            sign = np.sign(a)
            a += rng.normal(0,.031)
            bottom = hairline(a)+rng.uniform(-8,3)
            end = mix(bottom,1716,rng.uniform(.08,.45) if layer>=2 else 0.)
            start = rng.uniform(max(1690,end+26),1733)
            curve = np.linspace(0,1,7)
            radius = [4.6,8.6,12.,17.][layer]
            delta = sign*rng.uniform(.06,.42)*(1-curve)**1.7
            y = mix(start,end,curve)
            puff = (.12+.91*np.sin(curve*2.6))*radius+rng.uniform(-1.4,3)
            puff *= .53+.47*smooth(1606,1690,y)
            pts = scalp(a-delta-.076*sign*np.sin(curve*PI),y,puff)
            pts[:,1] += (.24+np.sin(curve*PI))*radius*.51
            pts[-1] += [sign*rng.uniform(-4,6),rng.uniform(-6,7),rng.uniform(-7,3)]
            lock(pts,rng.uniform(14,27) if layer<2 else rng.uniform(6,18),
                 [0,0,1,2][layer],a,rng.uniform(-.7,.7))

    # The part follows the skull from the forehead to the crown. The two
    # banks differ in length and direction. Stagger the parting so the first
    # row of fibres can be seen against the forehead.
    def comb(sign, q, lift, length, curl):
        part = 16.-18*q+5.4*np.sin(q*6.6)
        z = 134.-161*q
        wave = np.sin(np.pi*q)
        y = 1675.+52.*np.sin(2.38*q)
        top = 1710.+27*wave+lift+(8 if sign<0 else -6)
        w = 94.-21*q*q
        p = np.array([
            [part, y, z],
            [mix(part,sign*w,.13),max(y+9.,top-18.),z+12-16*q],
            [mix(part,sign*w,.36),top+4.,z+21-25*q],
            [mix(part,sign*w,.61),top-4.5+4.8*np.sin(q*22),z+15-26*q],
            [sign*w*.84,top-18.,z-3-16*q],
            [sign*w*(.947+.047*np.cos(21.*q)),top-44.-length*.12,z-26.-7*q],
            [sign*w*.96,top-62.-length*.33,z-39.-4*q],
            [sign*w*.88,top-79.-length*.69,z-47.+13*q],
            [sign*(w*.79+curl),top-86.-length,z-47.+18*q]])
        return p

    # Low lights under the front wave continuous with the temple. Avoid
    # bare gaps between a vertical fringe and horizontally swept side hair.
    for sign in [-1,1]:
        for k in range(79):
            q = (k+rng.random())/79
            p = comb(sign,q,rng.normal(0,3.),rng.uniform(-13,19),rng.uniform(-3.,5.))
            p[:,1] -= 3.+5.2*np.sin(q*PI)
            p[:,0] += rng.normal(0,3.)
            p[:,2] += rng.normal(0,1.6)
            lock(p,rng.uniform(13.,22.),0,q*TAU,rng.uniform(-.37,.40))

    # The outer guides bend away from the forehead, then sweep back behind
    # the ears. Each family splits into loose hairs with its own curl.
    for sign in [-1,1]:
        for k in range(26):
            q = (k+rng.random())/26
            base = comb(sign,q,rng.uniform(4.,21.),rng.uniform(-30,23),rng.uniform(2.,17.))
            base[:,2] += np.linspace(7.,-13.,9)
            base[1:6,1] += np.sin(np.linspace(0,PI,5))*rng.uniform(0.,7.)
            for kind in (0,1,1,2,2,3):
                p = base.copy()
                t = np.linspace(0,1,len(p))
                fall = t**2
                p[:,0] += sign*(2.*kind+rng.uniform(-3,4))*np.sin(PI*t)+rng.uniform(-6.,8.)*fall
                p[:,1] += rng.uniform(-6,4)+kind*1.36+rng.uniform(-13.,21.)*fall
                p[:,2] += rng.uniform(-5.,5.)+rng.uniform(-8,4)*t+.8*kind
                p[1:-1] += rng.normal(0,2.17,p[1:-1].shape)
                width = [15.,10.5,6.3,.35][kind]*rng.uniform(.65,1.43)
                lock(p,width,kind,q*TAU,rng.uniform(-.76,.66))

    # Asymmetrical, overlapping wave groups. A few ends graze the left
    # brow. The other bank clears the eyebrow and finishes over the temple.
    waves = [
        [[14,1675,134],[2,1691,157],[-18,1699,164],[-43,1684,162],[-58,1663,148],[-64,1634,127],[-79,1613,106]],
        [[14,1676,134],[5,1685,155],[-16,1694,166],[-37,1681,161],[-48,1657,154],[-51,1636,145],[-62,1614,124]],
        [[14,1673,133],[-1,1682,156],[-20,1684,159],[-36,1671,161],[-44,1654,154],[-44,1636,147],[-50,1621,138]],
        [[12,1674,131],[-5,1682,157],[-22,1679,160],[-30,1663,161],[-36,1648,155],[-35,1634,149],[-30,1624,145]],
        [[13,1676,134],[-1,1707,160],[-33,1715,172],[-64,1694,161],[-79,1667,141],[-85,1646,118],[-96,1635,92]],
        [[11,1679,139],[5,1716,154],[-26,1736,156],[-58,1722,151],[-74,1697,135],[-92,1678,122],[-103,1674,102]],
        [[13,1671,140],[7,1706,158],[-13,1718,177],[-41,1710,174],[-68,1686,159],[-83,1666,138],[-101,1655,110]],
        [[19,1667,142],[27,1688,153],[45,1688,157],[56,1667,156],[63,1646,142],[69,1632,123],[79,1615,98]],
        [[15,1668,138],[22,1696,146],[41,1703,157],[67,1680,149],[77,1654,138],[84,1639,117],[86,1618,77]],
        [[14,1660,144],[24,1681,157],[35,1679,158],[50,1663,150],[55,1646,140],[57,1630,134],[67,1617,117]],
        [[15,1667,145],[25,1701,156],[47,1712,156],[70,1696,145],[83,1671,132],[95,1658,107],[103,1655,87]],
        [[17,1663,147],[20,1694,155],[42,1700,166],[64,1690,151],[77,1674,143],[82,1654,126],[98,1643,94]],
        [[10,1673,135],[16,1713,154],[-13,1734,158],[-45,1731,147],[-74,1712,124],[-96,1697,93],[-104,1670,65]]]

    def scatter(curve,kind,amount):
        p = np.array(curve,dtype=float)
        t = np.linspace(0,1,len(p))
        rise = np.sin(t*PI)
        p[:,0] += rng.uniform(-5,4)+rng.uniform(-9,9)*t**2
        p[:,1] += rng.uniform(-3,4)+rng.uniform(-10,10)*t*t+amount*rise
        p[:,2] += rng.uniform(-3,4)+rng.uniform(-12,10)*t*t+rise*amount*.58
        p += rng.normal(0,1.23,p.shape)
        p[0,1] += 7.6
        p[0,2] -= 10.8
        width = [16.,10.,6.4,.35][kind]*rng.uniform(.67,1.47)
        lock(p,width,kind,rng.uniform(0,TAU),rng.uniform(-.78,.74))

    for i,curve in enumerate(waves):
        # Two sheer groups on the long side and one on the short side;
        # never repeat the opaque core all the way across the forehead.
        layers = ([1,2,2,3,3,3] if i in [2,3,7,9] else
                  [0,0,1,1,1,2,2,2,3,3,3,3])
        for _ in range(2 if i not in (1,2) else 3):
            for kind in layers:
                scatter(curve,kind,kind*1.55+rng.uniform(-3.9,5.))
    for _ in range(72):
        i = int(rng.choice([0,1,2,4,5,6,7,8,10,11,12]))
        scatter(waves[i],3,rng.uniform(6,21))

    # Stray filaments at the boundary, including small opposing hooks.
    for i in range(94):
        sign = rng.choice([-1,1])
        q = rng.uniform(0.,.75)
        guide = comb(sign,q,rng.uniform(7,24),rng.uniform(-47,5),rng.uniform(7.,23.))
        guide[3:] += rng.normal(0.,2.8,(6,3))
        guide[3:7,0] += sign*rng.uniform(4.,10.)
        guide[3:7,2] += rng.uniform(9,19)
        guide[-1,1] += rng.uniform(-9.,21.)
        lock(guide,rng.uniform(.14,.40),3,rng.uniform(0,TAU),rng.uniform(-.71,.77))

    # Break the straight cut over the ear and at the nape. A handful of
    # shorter tapered strands overlaps the recessed hairline, following the
    # skin rather than hanging in front of the side of the face.
    for a in np.linspace(-PI,PI,213,endpoint=False):
        if abs(a)<1.00:
            continue
        a += rng.uniform(-.025,.025)
        side = np.sign(a)
        t = np.linspace(0,1,6)
        end = hairline(a)+rng.uniform(-7,5)
        y = end+(1-t)*rng.uniform(24,58)
        points = scalp(a-side*(1-t)*rng.uniform(.03,.19),y,1.+6.8*np.sin((1.-t)*2.45))
        points += np.outer(t,[side*rng.uniform(-4,1),0.,rng.uniform(-3,3)])
        lock(points,rng.uniform(3.,8.),rng.choice([1,2]),a,rng.uniform(-.56,.56))
    # Break up the silhouette over the occipital bone as well as the crown.
    for side in [-1,1]:
        for i in range(40):
            t = np.linspace(0.,1.,6)
            a = side*rng.uniform(1.52,3.14)
            points = scalp(a-side*.26*(1-t),1714-t*rng.uniform(80.,138.),4.+np.sin(t*PI)*rng.uniform(16,27))
            points[:,1] += 6.*np.sin(t*PI)
            lock(points,rng.uniform(.23,.55),3,a,rng.uniform(-.3,.3))

    # Only the forward section has a part. Sweep through pi continuously
    # around the occipital bone. Mirroring at the back would leave a bald strip.
    for layer,count in enumerate([48,53,45]):
        for theta in np.linspace(1.97,TAU-1.97,count):
            theta += rng.normal(0,.043)
            sign = np.sign(theta-PI)
            t = np.linspace(0,1,8)
            start = rng.uniform(1720.,1734.)
            end = hairline(min(theta,TAU-theta))+rng.uniform(-4.,14.)
            if layer>0:
                end += rng.uniform(18.,95.)
            # Higher locks roll over the short ones in the direction of growth.
            head = PI+.109+(theta-PI)*.75
            a = mix(head,theta,t**.82)+.139*np.sin(t*4.8)-sign*.045*np.sin(t*5.4)
            # Near an ear the ends turn down, away from the crown spiral.
            # Turning the whole bank across the side leaves a bright stripe.
            lateral = smooth(.53,1.15,abs(theta-PI))
            a = mix(a,theta+sign*(.21-.26*t)+.061*np.sin(6.*t),lateral)
            y = mix(start,end,t)
            radius = (10.5+3.9*layer)*np.sin(PI*t)**.66+mix(3.9,1.3,t)
            p = scalp(a,y,radius*(1.-.19*lateral))
            p[:,1] += np.sin(PI*t)**.77*(7.6+2.4*layer)
            p[:,0] += rng.normal(0,2.28,8)+np.sin(PI*t)*rng.uniform(-5.,8.)
            p[:,2] -= (2.7*layer+rng.uniform(.8,5.))*np.sin(PI*t)
            lock(p,rng.uniform(13.,26.)-3.2*layer,[0,1,2][layer],theta,rng.uniform(-.54,.45))
    # Fill the seam where the parting turns into a shallow, off-centre whorl.
    for i in range(78):
        t = np.linspace(0,1,8)
        a = rng.uniform(-1.,1.)
        guide = np.array([
            [7,1726,15],[4,1746,2],[0,1745,-18],[-12,1732,-43],[-17,1711,-66],
            [-12,1683,-81],[0,1657,-91],[6,1624,-75]],dtype=float)
        guide[:,0] += a*np.array([9,28,43,58,65,72,68,61])+rng.uniform(-6,7)
        guide[:,1] -= 11*a*a+rng.uniform(-3,5)+rng.uniform(-40,23)*t*t
        guide[:,2] += 22*a*a+rng.uniform(-7.,3.)
        guide[1:] += rng.normal(0,2.55,(7,3))
        k = i%4
        lock(guide,[16.,11.,6.2,.42][k],k,3.*a,rng.uniform(-.57,.61))

    # Smaller opposing bends over the forehead and temples. Keep the
    # long strands independent of the dense cards below the parting.
    for side in [-1,1]:
        for i in range(51):
            t = np.linspace(0.,1.,9)
            a = rng.uniform(.12,1.)
            size = rng.uniform(.82,1.2)
            arc = np.sin(t*PI)
            start = 11.+side*4.
            span = 19.+a*(94 if side<0 else 73)
            x = start+side*span*(.9*t+.29*arc)
            end = (1615 if side<0 else 1627)+a*44-16.*np.sin(a*PI)
            y = (1667+27.*a)*(1-t)+end*t+arc*(36.+a*36)*size
            z = 140.-24.*a*t+arc*(36.-3*a)+17.*t
            z -= 19.*a**2*t+17.*a*t*t
            g = np.stack([x,y,z],1)+rng.normal(0,1.62,(9,3))
            g[:,1] += rng.uniform(-9.,6.)*t
            lock(g,rng.uniform(.25,.59),3,side*a,rng.uniform(-.42,.42))
        for i in range(41):
            t = np.linspace(0.,1.,8)
            a = rng.uniform(1.12,1.68)
            height = rng.uniform(1695.,1731.)
            y = mix(height,hairline(a)+rng.uniform(3,29),t)
            c = a-.6*(1.-t)**2+.24*np.sin(t*PI)
            g = scalp(side*c,y,rng.uniform(9.,21.)*np.sin(t*2.32)+rng.uniform(1.4,5.1))
            g[1:-1] += rng.normal(0.,1.4,(6,3))
            lock(g,rng.uniform(.23,.42) if i%4 else 4.1,3 if i%4 else 2,a,rng.uniform(-.38,.38))

    # Combed-back tresses break the vertical fall above each ear.
    for side in [-1,1]:
        for k in range(49):
            u = rng.uniform(0.,1.)
            t = np.linspace(0.,1.,8)
            angle = side*(1.18+.57*u+.44*t-.13*np.sin(PI*t))
            bottom = 1614.+u*31.+rng.uniform(-9.,5.)
            curve = mix(1643.+u*67.,bottom,t)+np.sin(PI*t)*rng.uniform(5.,26.)
            lift = mix(-5.,rng.uniform(8.,21.),smooth(0.,.46,t))+.6*np.sin(2.*PI*t)
            flow = scalp(angle,curve,lift)+rng.normal(0.,1.1,(8,3))
            flow[-2:,2] -= rng.uniform(3.,11.)
            lock(flow,rng.uniform(7.,12.) if k%3==0 else rng.uniform(.25,.46),
                 2 if k%3==0 else 3,3.2*u,rng.uniform(-.41,.54))

    # Fit the roots to the final sculpt. An analytic scalp can miss the
    # forehead by several millimetres at the temples and cast a hard line.
    hair_rng = np.random.default_rng(247)
    x0 = np.linspace(-51.,56.,428)+hair_rng.normal(0.,.57,428)
    y0 = (1677.+2.44*gauss(x0,-18.,12.)-3.42*gauss(x0,5.,8.)
          -21.*(x0/63.)**4+1.09*np.cos(.38*x0)+hair_rng.normal(.0,3.66,len(x0)))
    roots,weights = project(face,tri,np.stack([x0,y0],1))
    z0 = np.sum(weights*face[roots,2],axis=1)
    for k,(x,y,z) in enumerate(zip(x0,y0,z0)):
        side = -1. if x<16. else 1.
        t = np.linspace(0,1,8)
        arc = np.sin(t*1.93)
        dx = hair_rng.uniform(-2.1,2.6)*np.sin(PI*t)+side*hair_rng.uniform(7.,18.)*t**1.62
        dy = arc*hair_rng.uniform(13.,33.)
        dz = -.79+.235*dy+hair_rng.uniform(3.,10.)*t-.015*x*dx
        guide = np.stack((x+dx,y+dy,z+dz),1)
        card = k%4==0
        width = hair_rng.uniform(1.9,4.65) if card else hair_rng.uniform(.085,.225)
        lock(guide,width,2 if card else 3,k*.36,hair_rng.uniform(-.55,.53),fitted=True)

    # Neighbouring filaments share a bend near the root, then split
    # individually above the forehead, the ear or the nape.
    def clump(guide, cards, strands, spread):
        guide = np.asarray(guide,float)
        t = np.linspace(0,1,len(guide))
        for k in range(cards+strands):
            kind = (1 if cards>=5 and k==0 else 2) if k<cards else 3
            offset = (hair_rng.normal(0.,1.22,(1,3))
                      +t[:,None]*hair_rng.normal(0.,spread,(1,3))
                      +np.sin(t*PI)[:,None]*hair_rng.normal(0.,spread*.53,(1,3))
                      +hair_rng.normal(0.,.77,guide.shape))
            width = [0.,10.4,5.2,.239][kind]*hair_rng.uniform(.58,1.32)
            lock(guide+offset,width,kind,k*.8,hair_rng.uniform(-.58,.54),fitted=True)

    # The long side opens into a pair of broken S-curves. The short side
    # curves back over the temple, away from the eyebrow.
    flow = [
        [[16,1675,134],[9,1697,158],[-11,1701,174],[-28,1676,176],[-31,1654,168],[-21,1632,164],[-12,1624,157]],
        [[11,1676,132],[6,1689,156],[-11,1686,164],[-22,1667,168],[-20,1645,163],[-10,1630,159]],
        [[15,1669,136],[9,1694,163],[-17,1708,179],[-42,1690,174],[-49,1663,158],[-47,1639,149],[-37,1616,146]],
        [[20,1671,138],[14,1709,155],[-15,1721,174],[-53,1701,168],[-76,1670,154],[-91,1654,134],[-104,1646,107]],
        [[20,1680,133],[5,1723,159],[-21,1735,168],[-54,1715,166],[-78,1702,144],[-103,1695,120],[-112,1701,92]],
        [[23,1698,113],[15,1740,135],[-11,1751,138],[-50,1740,143],[-80,1723,127],[-97,1716,92]],
        [[20,1676,130],[26,1697,153],[42,1690,160],[48,1664,162],[53,1642,154],[62,1632,136],[77,1625,107]],
        [[18,1675,133],[26,1698,158],[48,1709,167],[64,1693,158],[80,1669,142],[96,1654,108],[100,1655,87]],
        [[21,1677,129],[32,1714,156],[51,1720,151],[71,1706,147],[91,1689,121],[108,1683,91]],
        [[21,1685,135],[11,1726,145],[-13,1734,161],[-49,1712,176],[-79,1689,163],[-98,1682,129],[-111,1686,108]],
        [[-8,1697,132],[-32,1716,179],[-56,1696,181],[-71,1675,166],[-88,1667,148],[-105,1671,116]],
        [[12,1692,139],[4,1731,157],[-25,1745,151],[-58,1732,144],[-86,1712,121],[-102,1705,100]]]
    for i,guide in enumerate(flow):
        cards = [5,1,4,5,4,5,3,5,4,3,3,4][i]
        clump(guide,cards,12 if cards else 7,3.1 if i in [0,1,2,6] else 5.2)
    for side in (-1,1):
        # Separate the tail of the sideburn from the outer, swept layers.
        for template in [
                [[72,1650,62],[82,1629,72],[82,1609,68],[79,1588,66],[75,1571,60]],
                [[74,1645,54],[83,1628,65],[81,1604,64],[76,1581,60]],
                [[68,1647,76],[78,1627,80],[80,1598,72],[76,1579,62]],
                [[85,1663,100],[92,1655,77],[92,1645,50],[89,1626,31],[89,1610,14]]]:
            clump(np.array(template)*[side,1.,1.],5,14,1.75)

    # Broken edges over the outer locks. Keep the last few hairs past
    # the main silhouette without outlining the whole cap.
    for guide in [
            [[19,1670,139],[10,1707,163],[-16,1714,186],[-34,1684,184],[-34,1652,173],[-26,1629,166],[-14,1615,153]],
            [[15,1671,138],[4,1696,164],[-18,1690,178],[-28,1661,180],[-20,1642,171],[-9,1632,163]],
            [[18,1673,138],[5,1707,157],[-28,1712,187],[-64,1680,166],[-83,1664,155],[-105,1668,131],[-112,1675,98]],
            [[18,1675,138],[28,1705,167],[48,1692,181],[51,1662,166],[57,1642,152],[68,1621,134]],
            [[12,1718,98],[1,1749,131],[-25,1754,126],[-53,1744,149],[-79,1720,132],[-97,1707,105],[-116,1711,98]],
            [[22,1676,139],[25,1713,160],[53,1726,166],[82,1701,144],[99,1685,110],[111,1686,90]],
            [[6,1702,103],[-16,1736,165],[-48,1723,179],[-77,1697,161],[-91,1690,135],[-106,1693,113],[-121,1703,86]],
            [[12,1673,135],[1,1702,158],[-31,1704,180],[-57,1684,170],[-72,1651,154],[-86,1621,119],[-95,1616,80]]]:
        clump(guide,1,8,4.8)
    for side in (-1,1):
        for guide in [
                [[23,1705,49],[49,1740,84],[80,1718,87],[97,1688,92],[100,1675,62],[96,1663,26],[100,1645,7]],
                [[42,1701,64],[69,1715,106],[97,1681,112],[104,1659,94],[99,1649,67],[106,1634,41]],
                [[54,1698,69],[77,1691,114],[92,1664,120],[100,1645,93],[100,1633,76],[99,1616,51]],
                [[37,1718,-7],[71,1729,40],[90,1695,39],[101,1661,22],[98,1640,10],[91,1622,-5]],
                [[38,1725,22],[73,1721,26],[95,1693,17],[98,1664,7],[91,1641,-5],[84,1611,-8]],
                [[29,1711,-8],[57,1721,-1],[82,1690,-13],[89,1663,-21],[87,1635,-31],[73,1613,-42]]]:
            clump(np.array(guide)*[side,1.,1.],3,9,4.8)

    # Short tufts turn into the temple, under the outer hair. Feather
    # the part with offset bends at the left brow, clear of the lashes.
    for guide in [
            [[42,1688,103],[66,1678,125],[78,1650,111],[81,1629,86],[80,1610,69]],
            [[53,1675,89],[75,1673,106],[86,1648,107],[84,1630,89],[76,1619,79]],
            [[49,1682,115],[64,1672,149],[76,1648,143],[81,1629,114],[80,1618,87]],
            [[17,1670,142],[-6,1693,175],[-21,1676,181],[-27,1650,171],[-20,1631,163],[-9,1622,154]],
            [[8,1675,144],[-8,1693,170],[-23,1675,177],[-30,1650,176],[-22,1627,168],[-13,1617,147]],
            [[-20,1690,147],[-39,1681,161],[-44,1655,169],[-36,1634,158],[-22,1624,146]]]:
        clump(guide,6 if guide[0][0]>26 else 3,9,2.87)
    # Upper tresses travel diagonally over the main wave. Each band
    # comes out of the part and splits as it approaches the occiput.
    for i in range(9):
        t = np.linspace(0.,1.,10)
        u = i/8.
        curl = np.sin(t*PI)
        x = mix(12.-18.*u,-52.-41.*u,t)-curl*(10.8+4.4*np.cos(5*t+u))
        z = mix(135.-39.*u,-48.+142.*u,t)+30.*np.sin(t*5.5+.13)
        y = np.interp(z,[-53.,-15.,37.,79.,130.,168.],[1731.,1748.,1759.,1765.,1756.,1736.])
        y -= .0057*(x+22.)**2+34.*(1.-t)**7+16.*t**8
        y += 3.4*np.sin(8.*t+u*9.)-8.9*curl-2.*u
        clump(np.stack([x,y,z],1),5 if i%3==0 else 3,5,2.1)
    for guide in [
            [[9,1694,146],[-1,1724,167],[-34,1735,181],[-65,1716,171],[-83,1694,150],[-102,1689,109],[-112,1698,71]],
            [[16,1676,139],[10,1700,165],[-11,1704,177],[-24,1686,180],[-33,1663,174],[-32,1647,167],[-21,1627,161],[-13,1623,153]],
            [[-4,1693,149],[-25,1684,172],[-36,1661,169],[-37,1643,161],[-30,1629,157],[-21,1624,151]],
            [[-24,1713,145],[-34,1703,170],[-58,1687,177],[-75,1664,160],[-88,1649,135],[-97,1647,107]],
            [[19,1692,126],[43,1724,145],[68,1713,152],[89,1686,147],[108,1674,111],[120,1672,78]],
            [[18,1693,138],[34,1709,163],[55,1700,176],[82,1671,152],[98,1662,123],[101,1650,83]],
            [[17,1674,141],[26,1694,160],[49,1680,172],[57,1659,164],[67,1643,152],[80,1642,133]]]:
        clump(guide,3,9,3.91)
    # Blend the side and rear growth directions where the whorl meets
    # the short hair. Do not draw a straight boundary behind the ear.
    for side in (-1,1):
        for i in range(8):
            s = (i+.5)/8.
            start = 1682.+64.*s
            t = np.linspace(0.,1.,9)
            a = side*(.87+1.12*s+t*(1.25-.29*s))
            h = mix(start,1583.+26.*s,t)+20.*np.sin(PI*t)
            lift = (14.1+2.3*np.sin(6.*s))*np.sin(t*3.04)+2.15
            guide = scalp(a,h,lift)
            guide[:,0] -= side*(1.6+1.8*s)*np.sin(PI*t)
            clump(guide,4,5,3.58)

    # A single broken forelock arcs in front of the broad wave, with
    # enough separation to throw a soft shadow on the brow.
    for guide in [
            [[4,1680,138],[-11,1708,171],[-28,1691,179],[-29,1667,177],[-26,1648,173],[-19,1629,161],[-14,1621,154]],
            [[3,1698,132],[-14,1687,168],[-25,1667,174],[-23,1643,172],[-16,1625,164],[-14,1618,155]]]:
        clump(guide,4,15,1.66)
    # Lift an irregular set of tapered locks above the side masses.
    for guide in [
            [[-10,1697,106],[-29,1731,166],[-60,1725,174],[-83,1708,150],[-103,1708,133],[-107,1721,122]],
            [[-14,1706,132],[-27,1738,166],[-63,1724,151],[-88,1701,143],[-110,1697,89],[-117,1706,66]],
            [[-37,1708,113],[-61,1710,173],[-77,1692,169],[-93,1683,134],[-110,1680,113],[-119,1691,73]],
            [[-42,1694,116],[-79,1691,150],[-91,1672,146],[-101,1664,126],[-110,1663,97],[-116,1672,70]],
            [[20,1705,127],[51,1722,152],[71,1712,153],[91,1699,126],[106,1697,85],[108,1703,65]],
            [[43,1696,134],[69,1690,160],[96,1661,121],[108,1659,77],[109,1663,63]]]:
        clump(guide,2,7,4.94)
    # Turn the short section down behind the ear, following the
    # angle of the lower skull without sagging away from the neck.
    for side in (-1,1):
        for i in range(8):
            a = i/7.
            lock_path = np.array([
                [66.-16.*a,1639.,-.5-54.*a],[76.-20.*a,1595.,-1.-49.*a],
                [70.-23.*a,1564.,-2.-37.*a],[57.-12.*a,1533.,-4.-25.*a],
                [46.-9.*a,1519.-9.*a,-.1-15.*a]])
            clump(lock_path*[side,1.,1.],4,5,2.1)

    # Follow the taper behind both ears instead of bridging the empty
    # space between an ear and a much narrower neck.
    for x0 in np.linspace(-1.,1.,136):
        t = np.linspace(0.,1.,8)
        start = 1610.+hair_rng.uniform(-12.,15.)
        width = abs(x0)
        bottom = 1518.-8.*gauss(width,.645,.27)+24.*width**8+hair_rng.normal(0.,2.91)
        y = mix(start,bottom-6.2*gauss(width,.65,.42),t)
        x = mix(73.,56.3,t)*x0+2.5*np.sin(t*4.+x0*6.)+hair_rng.normal(0.,.76,t.shape)
        z = np.interp(y,[1506,1532,1550,1580,1616],[-25,-31,-41,-58,-70])
        z += (1.-np.sqrt(1.-x0*x0))*(69.-14.*t)
        z -= 4.*np.sin(PI*t)+hair_rng.uniform(-2.5,1.8)
        z += 4.97*smooth(.8,1.,t)
        guide = np.stack([x,y,z],1)
        kind = [1,2,3,2][int(hair_rng.integers(4))]
        lock(guide,[0.,9.6,5.,.24][kind],kind,5.*x0,hair_rng.uniform(-.53,.49),fitted=True)
