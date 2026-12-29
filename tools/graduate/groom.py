"""Swept three-dimensional locks and tapered hair cards for the graduate's side part."""
import numpy as np

from surface import gauss, mix, noise, path, relief, smooth, unit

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
            value = np.clip(rng.normal(48+3*k,28),9,106)*(.58+.42*np.sin(t*3.09))
            tone += a*value
            opacity += a
        tone = tone/np.maximum(opacity,.001)
        # Fill the transparent texels too so coarser mip levels stay dark brown, not white.
        part = atlas[:,size*k:size*(k+1)]
        part[:,:,:3] = np.where((opacity>.02)[:,:,None],tone[:,:,None],25)*[1.026,.946,.936]
        part[:,:,3] = np.clip(opacity*1.24,0,1)*255*smooth(0,.15,x/size)*smooth(1,.85,x/size)
    return atlas


def hairline(theta):
    a = np.abs(theta)
    return np.interp(a,[0,.32,.62,.81,.99,1.12,1.19,1.25,1.31,1.36,1.45,1.6,1.76,1.9,2.14,2.46,PI],
                     [1670,1669,1658,1645,1635,1609,1587,1582,1588,1605,1617,1621,1604,1575,1551,1534,1531])


def scalp(angle,y,volume):
    h = [1505,1540,1570,1600,1630,1660,1680,1700,1716,1726,1732,1735]
    width = np.interp(y,h,[59,64,72,79,81,82,79,71,57,44,28,1.7])
    back = np.interp(y,h,[-22,-27,-44,-61,-69,-68,-60,-43,-22,-6,12,43])
    front = np.interp(y,h,[127,144,152,156,158,155,145,129,107,89,74,47])
    c = np.cos(angle)
    x = (width+volume)*np.sin(angle)
    z = (back+front)*.5+((front-back)*.5+volume)*c
    return np.stack([x,y,z],-1)


def add_hair(model):
    rng = np.random.default_rng(616)
    atlas = fibres(rng)
    swatch = model.tile('Graphite fibres',atlas)
    shafts = model.tile('Longitudinal ridges',relief(atlas[:,:,0]/35.+atlas[:,:,3]/595.,.66))
    hair = model.mat('Hair | black tea',(222,219,221),.689,tex=swatch,normal=shafts,mask=.335,two=True)
    # A continuous dark grain under the cards remains visible at the roots
    # and when the foreground strands are removed by texture filtering.
    bed = np.random.default_rng(14)
    stubble = noise(bed,(15,380),512)+.66*noise(bed,(31,123),512)
    base = model.tile('Short undercut',(187+35*stubble)[...,None]*[1.04,.99,.97])
    roots = model.mat('Hair | roots',(47,39,35),.87,tex=base,two=True)
    theta = np.linspace(-PI,PI,100,endpoint=False)
    t = np.linspace(0,1,32)[:,None]
    undercut = hairline(theta)+5.6+9.1*gauss(theta,.09,.37)+1.42*np.cos(40*theta)+.61*np.cos(65*theta)
    y = mix(undercut,1735,t)
    ang = theta+np.sin(t*PI)*.04
    cap = scalp(ang,y,-5.3+smooth(0,.20,t)*11.)
    cap = np.concatenate([cap,cap[:,:1]],axis=1)
    cap_uv = np.stack(np.meshgrid(np.linspace(0,3.,cap.shape[1]),t.flatten()*1.6),axis=2)
    model.grid('Hairline',roots,cap,'head',uv=cap_uv,
               color=(.62+.37*smooth(.18,0,t)*np.ones(cap.shape[1])).reshape(-1,1))
    model.cord('Hairline',roots,[[0,1732,45],[0,1735,45]],3,'head',8)

    fine = model.mat('Hair | flyaways',(43,36,35),.74,two=True)

    def lock(points,width,kind=0,phase=0.,tilt=0.):
        # Carry the width axis through changes of curvature. Reversing at the
        # crown would give the hair a flat, folded corner in silhouette.
        length = np.linalg.norm(np.diff(points,axis=0),axis=1).sum()
        rows = int(np.clip(length*.090,9,19))
        t = np.linspace(0,1,rows)
        c = path(points,t)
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
        u = np.linspace(-1,1,3 if kind==0 else 2)
        scale = width*np.interp(t,[0,.21,.54,.78,1],[.21,.92,1.,.69,.052])
        drift = u[None,:,None]*w[:,None]
        ridge = (.05 if kind else .17)*(1-u*u)[None,:,None]*height[:,None]
        points = c[:,None]+scale[:,None,None]*(drift+ridge)*.5
        # A soft envelope prevents a wide ribbon from jutting above the crown.
        px,py,pz = np.moveaxis(points,-1,0)
        crown = 1757 - 8*smooth(-8,24,px) - .0051*px**2 - .0028*(pz-63)**2
        crown -= 5.6*gauss(px,14.,10.)*smooth(36,119,pz)
        high = np.maximum(py-crown+8,0.)
        py -= high**2/(high+9.)*(.45 if kind>=2 else .89)
        # Taper the profile into the nape even on the upper, swept layers.
        # An unconstrained outer guide can leave a corner behind the ear.
        back = np.interp(py,[1522,1540,1570,1600,1624,1653,1670,1702,1728,1745,1757],
                         [-29,-40,-58,-73,-82,-85,-84,-66,-40,-9,24])
        back += .0043*px**2+5.5*gauss(py,1636,64)
        left = np.maximum(back+4.-pz,0.)
        pz += left**2/(left+5.)*(.80 if kind>1 else .96)
        forehead = np.interp(py,[1580,1640,1672,1698,1710,1730,1746,1757],
                             [149,158,163,165,163,152,133,102])
        high = np.maximum(pz-forehead+2.,0.)
        pz -= high**2/(high+7.)*(.71 if kind>=2 else .97)
        # Break the solid edge of the temple and shape a shorter undercut.
        pinch = smooth(63,84,abs(px))*gauss(py,1613,34)*gauss(pz,48,52)
        px *= 1.-.069*pinch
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
        py += (12.3 if kind<2 else 3.1)*line
        py += (6.9+np.sin(.118*px+.078*pz)*2.3)*smooth(1650.,1752.,py)
        py += 5.6*gauss(px,10.,25.)*smooth(129.,156.,pz)*gauss(py,1660.,28.)
        py -= 2.3*gauss(px,12.,19.)*smooth(110.,144.,pz)*gauss(py,1704.,25.)
        # The heavier front locks sweep out of the part in a fan.
        # Keep the solitary finer ends relaxed over the brow.
        split = smooth(101.,153.,pz)*gauss(py,1662.,52.)*gauss(px,11.,40.)
        px += (7.3 if kind<2 else 1.63)*np.tanh((px-11.)/17.)*split
        py += (6.8 if kind<2 else 1.3)*split
        px -= (8.4 if kind<2 else 4.1)*gauss(px,-28.,26.)*gauss(py,1650.,29.)*smooth(126.,160.,pz)
        px += np.sign(px)*gauss(py,1667.,42.)*smooth(64.,99.,abs(px))*3.64
        normal = unit(.59*up[:,None]+.41*(height[:,None]+.24*u[None,:,None]*w[:,None]))
        tone = rng.uniform(.54,1.25)*(.55+.45*np.sin(2.8*t))
        color = np.repeat(tone,len(u))[:,None]
        if kind==3:
            model.grid("Fine hair",fine,points,"head",n=normal,color=color)
        else:
            swatch_id = 3 if kind==2 and phase>2. else kind
            uv = np.stack(np.meshgrid((swatch_id+.5+u*.496)/4,t*.996+.002),2)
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
        part = 17.-13*q+3.5*np.sin(q*6.6)
        z = 134.-161*q
        wave = np.sin(np.pi*q)
        y = 1675.+52.*np.sin(2.38*q)
        top = 1710.+27*wave+lift+(6 if sign<0 else -5)
        w = 94.-21*q*q
        p = np.array([
            [part, y, z],
            [mix(part,sign*w,.13),max(y+9.,top-18.),z+12-16*q],
            [mix(part,sign*w,.36),top+4.,z+21-25*q],
            [mix(part,sign*w,.61),top-2.5,z+15-26*q],
            [sign*w*.84,top-18.,z-3-16*q],
            [sign*w*.99,top-44.-length*.12,z-26.-7*q],
            [sign*w*.96,top-62.-length*.33,z-39.-4*q],
            [sign*w*.88,top-79.-length*.69,z-47.+13*q],
            [sign*(w*.79+curl),top-89.-length,z-41.+18*q]])
        return p

    # Low lights under the front wave continuous with the temple. Avoid
    # bare gaps between a vertical fringe and horizontally swept side hair.
    for sign in [-1,1]:
        for k in range(92):
            q = (k+rng.random())/92
            p = comb(sign,q,rng.normal(0,3.),rng.uniform(-11,23),rng.uniform(-3.,5.))
            p[:,1] -= 3.+5.2*np.sin(q*PI)
            p[:,0] += rng.normal(0,3.)
            p[:,2] += rng.normal(0,1.6)
            lock(p,rng.uniform(16.,27.),0,q*TAU,rng.uniform(-.37,.40))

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

    # A short soft transition into the forehead. Roots are embedded in
    # the skin and spread towards the temples. Keep the centre visible.
    for a in np.linspace(-1.02,1.02,145):
        sign = -1 if a<.18 else 1
        y = hairline(a)-rng.uniform(-5,7)
        t = np.linspace(0,1,6)
        points = scalp(a+sign*.27*t*t,y+34*t,-11.+17*np.sin(t*1.9))
        points += t[:,None]*[rng.uniform(-4,5),rng.uniform(-5,6),rng.uniform(-1,5)]
        lock(points,rng.uniform(4.1,9.7),rng.choice([0,1,1,2]),a)

    # Asymmetrical, overlapping wave groups. A few ends graze the left
    # brow. The other bank clears the eyebrow and finishes over the temple.
    waves = [
        [[14,1664,142],[2,1691,157],[-18,1699,164],[-43,1684,162],[-58,1663,148],[-64,1634,127],[-79,1613,106]],
        [[14,1662,142],[5,1685,155],[-16,1694,166],[-37,1681,161],[-48,1657,154],[-51,1636,145],[-62,1614,124]],
        [[14,1663,142],[-1,1682,156],[-20,1684,159],[-36,1671,161],[-44,1654,154],[-44,1636,147],[-50,1621,138]],
        [[12,1664,139],[-5,1682,157],[-22,1679,160],[-30,1663,161],[-36,1648,155],[-35,1634,149],[-30,1624,145]],
        [[13,1672,136],[-1,1707,160],[-33,1715,172],[-64,1694,161],[-79,1667,141],[-85,1646,118],[-96,1635,92]],
        [[11,1679,139],[5,1716,154],[-26,1736,156],[-58,1722,151],[-74,1697,135],[-92,1678,122],[-103,1674,102]],
        [[13,1671,140],[7,1706,158],[-13,1718,177],[-41,1710,174],[-68,1686,159],[-83,1666,138],[-101,1655,110]],
        [[19,1661,144],[27,1683,154],[45,1682,155],[55,1667,150],[63,1646,134],[71,1630,118],[72,1610,96]],
        [[15,1662,145],[22,1688,146],[41,1700,154],[67,1680,142],[77,1654,125],[84,1639,106],[86,1618,76]],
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
        layers = ([1,2,2,3,3,3] if i in [2,3,9] else
                  [0,0,1,1,1,2,2,2,3,3,3,3])
        for _ in range(2 if i not in (1,2) else 3):
            for kind in layers:
                scatter(curve,kind,kind*1.55+rng.uniform(-3.9,5.))
    for _ in range(72):
        i = int(rng.choice([0,1,2,4,5,6,7,8,10,11,12]))
        scatter(waves[i],3,rng.uniform(6,21))

    # Loose curls slope across the parting and release individually. No
    # opaque foundation under these ends, so the brow stays legible.
    wisps = [
        [[13,1663,133],[4,1686,154],[-16,1687,162],[-24,1675,165],[-29,1659,161],[-25,1638,153],[-18,1623,149]],
        [[10,1664,134],[-7,1683,155],[-21,1680,167],[-24,1669,168],[-23,1654,160],[-18,1640,153],[-11,1633,150]],
        [[17,1667,139],[5,1697,161],[-24,1706,172],[-50,1690,173],[-68,1669,154],[-79,1642,137],[-90,1620,114]],
        [[15,1660,137],[18,1686,154],[30,1683,159],[38,1675,157],[45,1657,150],[45,1643,148],[52,1628,142]],
        [[3,1679,126],[-3,1712,164],[-27,1720,180],[-48,1701,179],[-64,1694,174],[-78,1691,160],[-94,1689,122]],
        [[11,1676,132],[31,1711,150],[59,1701,152],[74,1685,145],[90,1678,137],[98,1677,127],[105,1686,114]],
        [[12,1672,133],[9,1703,161],[-4,1727,161],[-22,1729,163],[-39,1724,158],[-64,1717,151],[-87,1711,134]],
        [[20,1660,131],[5,1675,153],[-9,1673,156],[-25,1663,162],[-43,1649,160],[-55,1629,142],[-49,1609,132]]]
    for i,guide in enumerate(wisps):
        for k in range(12):
            kind = 3 if k<7 else 2 if k<11 or i in (1,3) else 1
            scatter(guide,kind,rng.uniform(0.,6.))

    # Stray filaments at the boundary, including small opposing hooks.
    for i in range(94):
        sign = rng.choice([-1,1])
        q = rng.uniform(0.,.75)
        guide = comb(sign,q,rng.uniform(9,31),rng.uniform(-47,5),rng.uniform(7.,23.))
        guide[3:] += rng.normal(0.,4.,(6,3))
        guide[3:7,0] += sign*rng.uniform(4.,10.)
        guide[3:7,2] += rng.uniform(9,24)
        guide[-1,1] += rng.uniform(-9.,21.)
        lock(guide,rng.uniform(.14,.40),3,rng.uniform(0,TAU),rng.uniform(-.71,.77))

    # Break the straight cut over the ear and at the nape. A handful of
    # shorter tapered strands overlaps the recessed hairline, following the
    # skin rather than hanging in front of the side of the face.
    for a in np.linspace(-PI,PI,213,endpoint=False):
        if abs(a)<.91:
            continue
        a += rng.uniform(-.025,.025)
        side = np.sign(a)
        t = np.linspace(0,1,6)
        end = hairline(a)+rng.uniform(-9,3)
        y = end+(1-t)*rng.uniform(24,58)
        points = scalp(a-side*(1-t)*rng.uniform(.03,.19),y,1.+6.8*np.sin((1.-t)*2.45))
        points += np.outer(t,[side*rng.uniform(-4,1),0.,rng.uniform(-3,3)])
        lock(points,rng.uniform(4.,10.),rng.choice([1,2]),a,rng.uniform(-.56,.56))
    # Break up the silhouette over the occipital bone as well as the crown.
    for side in [-1,1]:
        for i in range(40):
            t = np.linspace(0.,1.,6)
            a = side*rng.uniform(1.52,3.14)
            points = scalp(a-side*.26*(1-t),1714-t*rng.uniform(80.,138.),4.+np.sin(t*PI)*rng.uniform(16,27))
            points[:,1] += 6.*np.sin(t*PI)
            lock(points,rng.uniform(.23,.55),3,a,rng.uniform(-.3,.3))

    # Break the regular fan into small counter-sweeps, with separate baby
    # hairs at the front. These guides start inside the scalp, not in mid-air.
    loose = [
        [[9,1662,142],[-6,1673,159],[-18,1669,166],[-24,1658,167],[-23,1644,158],[-16,1630,154],[-8,1623,151]],
        [[9,1665,137],[-1,1681,161],[-16,1677,168],[-22,1663,167],[-18,1648,160],[-14,1640,155],[-9,1637,155]],
        [[10,1666,135],[-4,1682,158],[-29,1686,166],[-52,1675,163],[-69,1658,149],[-79,1650,142],[-95,1654,119]],
        [[11,1667,137],[-5,1691,159],[-23,1695,173],[-39,1678,172],[-43,1659,160],[-38,1640,157],[-28,1626,151]],
        [[11,1667,136],[19,1680,163],[31,1675,162],[37,1663,158],[39,1652,155],[41,1644,152],[46,1640,149]],
        [[12,1667,133],[12,1693,161],[30,1703,166],[56,1684,158],[72,1663,147],[89,1651,130],[101,1654,124]],
        [[8,1669,131],[-5,1709,162],[-25,1720,183],[-48,1715,179],[-60,1704,161],[-83,1699,148],[-98,1702,133]],
        [[-3,1687,129],[-9,1727,152],[-28,1740,154],[-54,1737,141],[-79,1718,128],[-94,1703,117],[-102,1710,107]],
        [[9,1673,139],[27,1713,160],[49,1722,145],[72,1711,144],[89,1696,136],[93,1685,119],[106,1686,106]],
        [[-9,1675,133],[5,1718,155],[4,1732,173],[-11,1736,161],[-30,1727,170],[-57,1720,158],[-73,1710,144]]]
    for i,guide in enumerate(loose):
        for k in range(15):
            kind = 3 if k<10 else 2 if k<14 or i in (1,4) else 1
            scatter(guide,kind,rng.uniform(-3.,8.))
    for i in range(86):
        a = rng.uniform(-.46,.64)
        sign = 1 if a>.116 else -1
        t = np.linspace(0,1,6)
        y = hairline(a)+rng.normal(.5,2.7)+t*rng.uniform(15,32)
        points = scalp(a+sign*rng.uniform(.046,.42)*t,y,-6.+16.9*np.sin(1.7*t))
        points[:,1] += np.sin(PI*t)*rng.uniform(-3,5)
        lock(points,rng.uniform(.23,.54),3,a,rng.uniform(-.7,.8))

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
            head = PI+.16+(theta-PI)*.46
            a = mix(head,theta,t**.84)+.24*np.sin(t*3.9)-sign*.081*np.sin(t*5.4)
            y = mix(start,end,t)
            radius = (10.5+3.9*layer)*np.sin(PI*t)**.66+mix(3.9,1.3,t)
            p = scalp(a,y,radius)
            p[:,1] += np.sin(PI*t)**.77*(7.6+2.4*layer)
            p[:,0] += rng.normal(0,2.28,8)+np.sin(PI*t)*rng.uniform(-5.,8.)
            p[:,2] -= (3.4*layer+rng.uniform(.8,6.))*np.sin(PI*t)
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

    # Short broken groups over the part, one long arc beside the brow,
    # and a few bends turning outwards at each temple.
    breaks = [
        [[11,1666,144],[3,1680,159],[-8,1677,162],[-15,1668,165],[-16,1652,162],[-10,1639,153],[-5,1633,151]],
        [[12,1669,145],[10,1684,158],[-1,1685,166],[-16,1671,163],[-23,1650,159],[-18,1630,155],[-12,1618,152]],
        [[8,1669,146],[1,1682,156],[-18,1681,171],[-39,1666,168],[-48,1643,154],[-47,1624,145],[-42,1612,140]],
        [[14,1662,139],[22,1675,151],[35,1672,153],[40,1663,161],[42,1648,151],[47,1634,145],[57,1625,131]],
        [[17,1669,140],[28,1698,158],[54,1690,169],[68,1672,150],[74,1650,133],[82,1639,119],[90,1638,108]],
        [[5,1670,134],[-3,1716,167],[-37,1718,172],[-59,1701,170],[-75,1686,151],[-89,1679,138],[-101,1680,123]],
        [[5,1692,124],[-25,1727,150],[-53,1710,146],[-71,1694,135],[-88,1687,129],[-99,1687,120],[-109,1694,109]],
        [[-33,1705,131],[-55,1704,166],[-73,1697,156],[-85,1685,148],[-93,1676,128],[-102,1678,114],[-108,1686,103]],
        [[19,1672,128],[39,1709,162],[67,1695,158],[83,1682,138],[92,1676,119],[101,1679,110],[111,1686,92]],
        [[16,1663,139],[30,1695,162],[52,1693,163],[67,1677,151],[72,1664,142],[89,1654,123],[99,1656,108]]]
    for i,curve in enumerate(breaks):
        for k in range(9):
            guide = np.array(curve,dtype=float)
            s = np.linspace(0.,1.,len(curve))
            guide += rng.normal(0.,1.12,guide.shape)
            guide[:,0] += rng.uniform(-4.,5.)+s*rng.uniform(-3.,3.)
            guide[:,1] += rng.uniform(-3.,3.)+s*rng.uniform(-8.,5.)
            guide[:,2] += rng.uniform(2.,6.)*np.sin(2.55*s)
            card = k<2 and i not in (0,2,7)
            lock(guide,rng.uniform(3.1,5.6) if card else rng.uniform(.18,.44),
                 2 if card else 3,rng.uniform(-3.,3.),rng.uniform(-.49,.46))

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

    # A small group of fine, short roots crosses the part with varied tips.
    for k in range(134):
        angle = rng.uniform(-.43,.67)
        direction = np.sign(angle-.17)
        t = np.linspace(0.,1.,7)
        bottom = 1666.+rng.uniform(-5.,6.)-16.*(angle-.08)**2
        h = bottom+np.sin(t*2.12)*rng.uniform(14.,28.)
        curl = angle+direction*(t*rng.uniform(.04,.16)+.22*t*t) + .05*np.sin(t*4.9+angle*12.)
        curve = scalp(curl,h,-9.3+15.*np.sin(t*1.92))
        curve[:,1] += rng.normal(0,.62,len(t))
        lock(curve,rng.uniform(.092,.235),3,angle,rng.uniform(-.6,.5))

    # Split the fringe with a few isolated bends and loose ends.
    for k in range(56):
        arc = np.array([[12,1676,133],[1,1703,155],[-22,1701,176],[-39,1686,175],
                        [-39,1654,163],[-28,1630,151],[-18,1628,151]],dtype=float)
        f = np.linspace(0.,1.,len(arc))
        arc[:,0] += rng.uniform(-10.,15.)*np.sin(1.96*f)+rng.uniform(-3.,5.)*f
        arc[:,1] += rng.uniform(-8.,10.)*f+rng.uniform(-4.,5.)
        arc[:,2] += rng.uniform(-4.,5.)*np.sin(PI*f)+rng.uniform(-5.,4.)*f
        arc += rng.normal(0,1.4,arc.shape)
        lock(arc,rng.uniform(.133,.31),3,k*.4,rng.uniform(-.65,.71))
