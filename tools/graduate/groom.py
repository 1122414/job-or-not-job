"""Swept three-dimensional locks and tapered hair cards for the graduate's side part."""
import numpy as np

from surface import mix, path, smooth, unit

PI = np.pi
TAU = 2*PI


def fibres(rng):
    """Four swatches of root-to-tip fibres, from solid locks to a few flyaways."""
    size = 512
    atlas = np.zeros((size,4*size,4))
    t = np.linspace(0,1,size)[:,None]
    x = np.arange(size)[None,:]
    for k,(count,width) in enumerate([(239,2.1),(85,2.4),(31,2.65),(51,2.5)]):
        opacity = np.zeros((size,size))
        tone = np.zeros_like(opacity)
        for strand in range(count):
            start = rng.uniform(.035,.965)
            amp = rng.uniform(.006,.033)
            offset = amp*np.sin(rng.uniform(3,8)*t + rng.uniform(0,6))
            p = (start+offset+rng.uniform(-.03,.03)*t)*size
            w = width*rng.uniform(.8,2.2)
            taper = np.clip((rng.uniform(.78,1.04)-abs(start-.5)*.35-t)*15,0,1)
            a = np.maximum(0,1-np.abs(x-p)/w)*taper
            value = np.clip(rng.normal(32+5*k,13),12,81)*(.51+.49*np.sin(t*3.09))
            tone += a*value
            opacity += a
        tone = tone/np.maximum(opacity,.001)
        # Fill the transparent texels too so coarser mip levels stay dark brown, not white.
        part = atlas[:,size*k:size*(k+1)]
        part[:,:,:3] = np.where((opacity>.02)[:,:,None],tone[:,:,None],25)*[1.05,.946,.919]
        part[:,:,3] = np.clip(opacity*1.24,0,1)*255*smooth(0,.15,x/size)*smooth(1,.85,x/size)
    return atlas


def hairline(theta):
    a = np.abs(theta)
    return np.interp(a,[0,.32,.62,.81,.99,1.12,1.19,1.25,1.31,1.36,1.45,1.6,1.76,1.9,2.14,2.46,PI],
                     [1683,1684,1674,1653,1637,1608,1586,1581,1585,1605,1617,1621,1604,1571,1553,1543,1539])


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
    swatch = model.tile('Graphite fibres',fibres(rng))
    hair = model.mat('Hair | black tea',(244,242,242),.77,tex=swatch,mask=.31,two=True)
    roots = model.mat('Hair | roots',(25,21,20),.86,two=True)
    theta = np.linspace(-PI,PI,144,endpoint=False)
    t = np.linspace(0,1,32)[:,None]
    undercut = hairline(theta)+5.6+1.42*np.cos(40*theta)+.61*np.cos(65*theta)
    y = mix(undercut,1735,t)
    ang = theta+np.sin(t*PI)*.04
    cap = scalp(ang,y,-5.3+smooth(0,.20,t)*11.)
    model.grid('Hairline',roots,cap,'head',wrap=True,
               color=(.57+.43*smooth(.13,0,t)*np.ones_like(theta)).reshape(-1,1))
    model.cord('Hairline',roots,[[0,1732,45],[0,1735,45]],3,'head',8)

    fine = model.mat('Hair | flyaways',(52,46,44),.68,two=True)

    def lock(points,width,kind=0,phase=0.,tilt=0.):
        # Carry the width axis through changes of curvature. Reversing at the
        # crown would give the hair a flat, folded corner in silhouette.
        length = np.linalg.norm(np.diff(points,axis=0),axis=1).sum()
        rows = int(np.clip(length*.096,10,22))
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
        spin = tilt*(.24+.76*t)+.18*np.sin(t*4.+phase)
        w = cross*np.cos(spin[:,None])+n*np.sin(spin[:,None])
        height = unit(np.cross(w,tangent))
        u = np.linspace(-1,1,3 if kind==0 else 2)
        scale = width*np.interp(t,[0,.21,.54,.78,1],[.18,.88,1.,.71,.07])
        drift = u[None,:,None]*w[:,None]
        ridge = (.05 if kind else .17)*(1-u*u)[None,:,None]*height[:,None]
        points = c[:,None]+scale[:,None,None]*(drift+ridge)*.5
        # A soft envelope prevents a wide ribbon from jutting above the crown.
        px,py,pz = np.moveaxis(points,-1,0)
        crown = 1750 - 6*smooth(-8,24,px) - .0055*px**2 - .0025*(pz-80)**2
        high = np.maximum(py-crown+8,0.)
        py -= high**2/(high+9.)*(.72 if kind>=2 else .97)
        points[1:-1] = .70*points[1:-1]+.15*(points[2:]+points[:-2])
        normal = unit(.59*up[:,None]+.41*(height[:,None]+.24*u[None,:,None]*w[:,None]))
        tone = rng.uniform(.42,1.05)*(.37+.61*np.sin(2.91*t))
        color = np.repeat(tone,len(u))[:,None]
        if kind==3:
            model.grid("Fine hair",fine,points,"head",n=normal,color=color)
        else:
            swatch_id = 3 if kind==2 and phase>2. else kind
            uv = np.stack(np.meshgrid((swatch_id+.5+u*.496)/4,t*.996+.002),2)
            model.grid("Short hair",hair,points,"head",uv=uv,n=normal,color=color)

    # Overlapping low layers follow the occipital bone down towards the nape.
    for layer,count in enumerate([70,74,79,65]):
        for a in np.linspace(-PI,PI,count,endpoint=False):
            if abs(a)<.78:
                continue
            sign = np.sign(a)
            a += rng.normal(0,.031)
            bottom = hairline(a)+rng.uniform(-8,3)
            end = mix(bottom,1716,rng.uniform(.08,.45) if layer>=2 else 0.)
            start = rng.uniform(max(1690,end+26),1733)
            curve = np.linspace(0,1,7)
            radius = [5.2,10.4,15.,19.][layer]
            delta = sign*rng.uniform(.06,.42)*(1-curve)**1.7
            y = mix(start,end,curve)
            puff = (.12+.91*np.sin(curve*2.6))*radius+rng.uniform(-1.4,3)
            puff *= .53+.47*smooth(1606,1690,y)
            pts = scalp(a-delta,y,puff)
            pts[:,1] += (.24+np.sin(curve*PI))*radius*.51
            pts[-1] += [sign*rng.uniform(-4,6),rng.uniform(-6,7),rng.uniform(-7,3)]
            lock(pts,rng.uniform(14,27) if layer<2 else rng.uniform(6,18),
                 [0,0,1,2][layer],a,rng.uniform(-.7,.7))

    # Comb broad layers diagonally over the crown, varying the height and the
    # fall independently on each bank. Thin locks catch light between them.
    for sign in [-1,1]:
        for k in range(125):
            q = rng.random()
            spread = np.sin(PI*q)
            a = sign
            sx = 21-26*q+rng.normal(0,7)
            z = 134-159*q
            fall = 1617+18*np.sin(q*4.1)+rng.uniform(-9,10)+12*smooth(.48,1.,q)
            lift = 1732+10*spread+(6 if sign<0 else -4)
            x = 1. if a<0 else .95
            pts = np.array([[sx,1677+24*np.sin(1.98*q),z],
                            [mix(sx,a*82,.211),lift-18,z+12],[mix(sx,a*81,.50),lift+rng.normal(0,2.6),z+9],
                            [mix(sx,a*85,.744),lift-12,130-159*q],[a*(86-16*q*q)*x,1695+17*spread,109-154*q],
                            [a*(96-19*q**2)*x,1667+11*spread,85-136*q],[a*(82-24*q**2),fall,75-115*q]])
            kind = [0,0,1,1,2,3,3][k%7]
            pts[1:,0] += rng.normal(0,4.3)+sign*kind*1.16
            pts[1:,1] += rng.normal(0,3.4)+kind*2.05
            pts[2:,2] += rng.normal(0,7)
            pts[-1,0] += sign*rng.uniform(-7,5)
            width = rng.uniform(12.,19.) if kind<2 else rng.uniform(7.,19.) if kind==2 else rng.uniform(.28,.93)
            lock(pts,width,kind,q*TAU,rng.uniform(-.84,.75))

    # Fine roots bridge the brow and the swept top without a solid hairline.
    for a in np.linspace(-.91,.94,155):
        sign = -1 if a<.25 else 1
        y = hairline(a)-rng.uniform(-7,8)
        t = np.linspace(0,1,6)
        points = scalp(a+sign*.32*t*t,y+28*t,-9.+14*np.sin(t*2.09))
        lock(points,rng.uniform(3.5,7),rng.integers(1,3),a)

    # These guides were drawn in side and front elevation. Higher guides
    # sweep away from the part. The last few cross it as loose wisps.
    guides = [
        [[18,1682,140],[2,1711,150],[-23,1722,153],[-49,1704,158],[-78,1673,143],[-82,1641,118],[-76,1620,108]],
        [[20,1685,138],[5,1706,151],[-21,1704,164],[-52,1693,163],[-70,1674,147],[-78,1643,122],[-86,1628,95]],
        [[19,1679,141],[5,1693,153],[-20,1694,166],[-44,1679,165],[-57,1656,153],[-54,1638,146],[-49,1620,134]],
        [[15,1680,141],[3,1690,154],[-16,1687,163],[-31,1676,161],[-36,1657,158],[-33,1638,153],[-21,1620,150]],
        [[17,1683,143],[6,1694,159],[-12,1691,167],[-22,1678,166],[-19,1659,160],[-11,1640,156],[1,1628,157]],
        [[-2,1674,141],[-16,1688,159],[-39,1685,164],[-61,1666,151],[-75,1647,133],[-75,1632,117],[-65,1610,110]],
        [[14,1687,133],[16,1717,159],[0,1730,166],[-25,1727,172],[-50,1713,166],[-81,1688,146],[-98,1657,108]],
        [[17,1682,143],[23,1696,150],[42,1697,153],[57,1684,153],[63,1652,143],[73,1639,128],[78,1629,104]],
        [[19,1683,144],[24,1708,152],[45,1714,150],[68,1696,145],[76,1665,138],[88,1640,112],[89,1627,88]],
        [[15,1674,141],[24,1693,157],[41,1685,164],[52,1664,156],[59,1643,141],[64,1633,131],[69,1619,116]],
        [[21,1681,135],[24,1709,148],[38,1720,161],[58,1712,157],[71,1684,147],[84,1659,125],[97,1647,98]],
        [[14,1671,144],[16,1687,151],[26,1687,160],[37,1671,161],[45,1656,153],[57,1644,142],[63,1631,124]],
        [[0,1683,131],[-8,1704,160],[-38,1713,170],[-72,1700,157],[-83,1678,140],[-98,1657,113],[-105,1648,93]],
        [[6,1685,140],[13,1704,163],[-1,1719,174],[-31,1713,176],[-50,1697,165],[-62,1672,156],[-72,1661,140]],
        [[13,1681,142],[19,1703,156],[8,1736,155],[-14,1743,133],[-46,1730,115],[-81,1705,98],[-100,1671,82]],
        [[8,1678,137],[6,1702,158],[-7,1731,163],[-36,1734,157],[-61,1715,155],[-79,1694,143],[-100,1685,125]],
        [[18,1686,141],[32,1698,152],[57,1698,156],[77,1689,141],[84,1661,129],[92,1645,108],[96,1629,84]],
        [[5,1674,135],[-8,1680,150],[-20,1672,162],[-20,1656,164],[-14,1640,161],[-5,1632,159],[5,1623,154]],
        [[19,1677,134],[19,1687,154],[11,1685,161],[7,1676,161],[5,1663,159],[9,1644,156],[17,1636,155]],
        [[16,1675,142],[25,1691,157],[43,1680,155],[49,1666,154],[56,1646,144],[66,1633,136],[70,1614,119]],
        [[10,1689,127],[-15,1713,155],[-46,1715,161],[-75,1696,151],[-88,1678,131],[-90,1658,126],[-86,1631,112]],
    ]
    for i,curve in enumerate(guides):
        wisps = i in (4,11,12,13,14,15,16,17,18,19,20)
        for k in range(28 if not wisps else 16):
            kind = ([1,2,3,3] if wisps else [0,1,1,2,2,3,3])[k%(4 if wisps else 7)]
            p = np.array(curve,float)
            drift = rng.uniform(-6,6)
            p[:,0] += np.linspace(rng.uniform(-3,4),drift,7)+rng.normal(0,1.25,7)
            p[1:,1] += rng.normal(0,3.3)+kind*1.22
            p[-1,1] += rng.uniform(-5,11)
            p[1:,2] += rng.uniform(-3,3)+kind*2.1
            p[-1,0] += rng.uniform(-6,7)
            w = [16.,12.,6.8,.56][kind]*rng.uniform(.68,1.42)
            lock(p,w,kind,rng.uniform(0,TAU),rng.uniform(-.45,.45))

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
    # Longer, curved flyaways break up the silhouette of the side part.
    for _ in range(58):
        g = guides[int(rng.choice([0,1,2,3,4,6,7,8,12,13,14,16,20]))]
        p = np.array(g,float)
        fade = np.sin(np.linspace(0,PI,len(p)))
        p[:,1] += rng.uniform(3,17)*fade
        p[:,2] += rng.uniform(4,13)*fade
        p[:,0] += np.linspace(rng.uniform(-3,3),rng.uniform(-12,12),len(p))
        p[-1,1] += rng.uniform(-7,13)
        lock(p,rng.uniform(.15,.39),3,rng.uniform(0,TAU),rng.uniform(-.77,.75))
