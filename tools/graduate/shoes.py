"""Two-tone, low-top sneakers with a recessed rubber sole and laced vamp."""
import numpy as np

from surface import gauss, mix, noise, path, relief, smooth, unit
from wardrobe import TAU, xyz


def add_shoes(model):
    rng = np.random.default_rng(4241)
    size = 256
    fibre = noise(rng,238,size)+.57*noise(rng,(29,213),size)
    nap = noise(rng,87,size)+.81*noise(rng,36,size)
    spots = noise(rng,13,size)
    scuff = np.maximum(.84*fibre+.43*nap-.81,0.)*np.maximum(spots+.21,0.)
    grain = 227+fibre*14+nap*10+spots*5.-scuff*48
    mottled = model.tile("Brushed leather",grain[...,None]*[1.,.996,.99])
    raised = model.tile("Suede nap",relief(fibre+.7*nap,.226))
    pebble = model.tile("Full grain",relief(.64*nap+fibre*.39,.127))
    speckle = model.tile("Oxidation",(239-62*scuff+fibre*3.2+4.7*spots)[...,None]*[1.,.992,.981])
    rubber = model.mat("Rubber | ivory",(221,217,206),.76,tex=speckle,normal=pebble,two=True)
    outsole = model.mat("Rubber | tan",(162,151,136),.91,tex=mottled,two=True)
    shadow = model.mat("Sneaker seams",(97,87,76),.85,two=True)
    thread = model.mat("Waxed thread",(207,198,179),.88,two=True)
    metal = model.mat("Eyelets | pewter",(157,149,135),.47,metal=.48,two=True)
    calf = model.mat("Leather | chalk",(234,231,224),.64,tex=speckle,normal=pebble,two=True)
    suede = model.mat("Suede | pebble",(159,151,145),.9,tex=mottled,normal=raised,two=True)
    lace = model.mat("Laces | cotton",(232,227,218),.88,tex=speckle,normal=raised,two=True)
    for side in [-1,1]:
        bone = "foot.L" if side>0 else "foot.R"

        def shoe(x,y,z):
            return xyz((191+x-z*.079)*side,y,z)

        def surface(v,mat,flip=False,color=None):
            # Parameterize each panel by distance along the last, including
            # vertical edges where projecting along the Z axis would collapse UVs.
            def distance(axis):
                d = np.diff(v,axis=axis,prepend=np.take(v,[0],axis=axis))
                return np.linalg.norm(d,axis=-1).cumsum(axis=axis)
            uv = np.stack([distance(1),distance(0)],axis=2)/137.
            model.grid("Sneakers",mat,v,bone,flip=(side<0)!=flip,uv=uv,color=color)

        def trim(v,mat,r):
            model.cord("Sneakers",mat,v,r,bone,5)

        def width(z):
            # Heel, arch and forefoot are drawn individually.
            space = np.interp(z,[-69,-61,-46,-25,0,46,80,113,147,172,196,210,218,223],
                              [0,25,38,44,45,43,48,54,55,53,47,37,24,0])
            return space

        def height(z):
            return np.interp(z,[-69,-49,-19,4,40,68,116,148,176,202,216,223],
                             [78,102,110,114,111,97,74,62,55,51,45,26])

        def spring(z):
            return smooth(145,223,z)*8+smooth(-17,-69,z)*2

        def last(u,z,offset=0.):
            # u is the signed cross section, zero on the tongue.
            a = u*np.pi*.5
            x = np.sin(a)*width(z)
            y = 18+(height(z)-18)*np.clip(np.cos(a),0.,1.)**.86
            y += 6*smooth(216,223,z)
            y += 1.21*gauss(z,172,18)*np.cos(.43*z+u+4*u*u+side*.41)
            y += .72*gauss(z,139,32)*np.sin(.26*z-6*u)*smooth(.44,.87,abs(u))
            return shoe(x+np.sin(a)*offset,y+np.cos(a)*offset,z)

        def outline(rise,pad):
            a = np.linspace(0,TAU,93)[None,:]
            z = 77+146*np.cos(a)
            x = width(z)*np.sign(np.sin(a))
            z = z+np.cos(a)*pad
            x = x+np.sin(a)*pad
            return shoe(x,rise+spring(z),z)

        sole = outline(np.array([.0,1.4,3.,4.3,5.5,6.8,8.,15.,18.,20.,21.,22.,24.,25.])[:,None],
                       np.array([.42,1.46,2.3,2.42,3.12,3.51,3.34,3.1,3.04,2.15,2.6,3.,2.8,-.65])[:,None])
        surface(sole[:4],outsole)
        # A warm grey scuff on the exposed edge, strongest at heel and toe.
        y,z = sole[3:,:,1],sole[3:,:,2]
        grime = .987-.23*gauss(y-spring(z),5,4.9)-.16*gauss(y-spring(z),20.,1.52)
        grime -= .136*np.square(np.sin(.086*z+side))*gauss(y,12,7)*smooth(51,123,abs(z-69))
        surface(sole[3:],rubber,color=grime.reshape(-1,1))
        trim(sole[9],outsole,.48)
        trim(sole[12],rubber,.69)
        tri = [[0,i+2,i+1] for i in range(sole.shape[1]-1)]
        model.add("Sneakers",outsole,np.vstack([shoe(0,1.5,72),sole[0]]),tri,bone,color=.68)
        # Shallow, beveled herringbone ribs within the raised outsole rim.
        for z0 in np.linspace(-52,208,20):
            u,v = np.meshgrid(np.linspace(-1,1,7),[-1.,-.79,-.59,.59,.79,1.])
            z = z0+4.4*v+5.2*(1.-abs(u))
            floor = np.interp(v,[-1.,-.79,-.59,.59,.79,1.],[2.1,.61,0.,0.,.61,2.1])
            surface(shoe(u*(width(z)-6),spring(z)+floor,z),outsole,color=.97)
        # Cross sections are denser at the rounded toe and heel.
        sections = np.r_[-68.95,-66,-63,-61,-55,-46,np.linspace(-39,190,36),
                         196,203,210,214,218,221,222.96]
        u,z = np.meshgrid(np.linspace(-1.,1.,23),sections)
        main = last(u,z)
        shade = 1.-.52*smooth(111,40,z)-.22*gauss(u,0,.49)*gauss(z,105,50)
        surface(main,calf,True,shade.reshape(-1,1))
        # Suede toe guard and rear counter.
        u,v = np.meshgrid(np.linspace(-1.,1.,29),np.linspace(0,1,14))
        edge = 212.-57.*np.abs(u)**1.64+1.2*np.cos(7*u+side*.51)
        toe = last(u,mix(edge,222.96,v),1.78)
        surface(toe,suede,True,(.982-.23*v**2-.08*np.cos(14*u+side)*v).reshape(-1,1))
        trim(toe[0],rubber,.63)
        trim(toe[1],thread,.34)
        heel = last(u,mix(-68.95,-10+44*np.abs(u),v),1.5)
        surface(heel,suede,True,(.94-.31*abs(u)**5-.23*(1-v)**3).reshape(-1,1))
        trim(heel[-1],thread,.55)
        trim(heel[-2],thread,.36)
        u,z = np.meshgrid(np.linspace(-.244,.244,11),np.linspace(39,158,15))
        tongue = last(u,z,3.4)
        surface(tongue,calf,True,.85)
        trim(tongue[-1],calf,1.17)
        for k in [-1,1]:
            u,z = np.meshgrid(np.linspace(.192,.531,10),np.linspace(43,161,23))
            u = u-.017*np.cos(.068*z)-.065*gauss(z,66,26)+.042*gauss(z,150,14)
            facing = last(k*u,z,3.4)
            surface(facing,suede,k>0)
            for edge in [facing[:,0],facing[:,-1],facing[-1]]:
                trim(edge,rubber,.58)
            u,v = np.meshgrid(np.linspace(.475,1.,7),np.linspace(0,1,8))
            strip = last(k*u,mix(105+u*46,137+u*39,v),1.75)
            surface(strip,suede,k>0)
            for edge in [strip[0],strip[-1]]:
                trim(edge,rubber,.58)
            # Side panel topstitching leads into the eye stays.
            trim(last(k*u[0],76-44*u[0],1.28),suede,.95)
            panel = np.linspace(.458,.95,17)
            side_seam = 113-47*panel+5*np.sin(11*panel)
            trim(last(k*panel,side_seam,1.17),outsole,.52)
            trim(last(k*panel,side_seam+2.6,1.21),thread,.38)
            trim(last(k*panel,side_seam+5.8,1.12),thread,.29)

        def hole(k,z):
            return last(.256*k,z,4.7)

        def tape(line,radius=2.92):
            tangent = unit(np.gradient(line,axis=0))
            transverse = unit(np.cross(tangent,[0.,1.,.39]))
            s = np.linspace(-1.,1.,5)
            strip = line[:,None]+transverse[:,None]*s[None,:,None]*radius
            strip[...,1] += .69*(1-s*s)
            surface(strip,lace,side<0)

        for i,z in enumerate(np.arange(61,156,18.)):
            for k in [-1,1]:
                c = hole(k,z)
                a = np.linspace(0,TAU,10)
                ring = c+xyz(np.cos(a)*3,1.22*np.sin(a),np.sin(a)*2.56)
                trim(ring,shadow,1.28)
                trim(ring+[0,.78,.24],metal,.81)
                if i==0 and k>0:
                    continue
                s = np.linspace(0,1,13)
                # Flattened cotton laces, raised slightly where the two cross.
                z0 = z if i==0 else z-18.
                line = last(mix(-k*.256,k*.256,s),mix(z0,z,s),5.5)
                line[:,1] += np.sin(np.pi*s)*(4.2+(1.8 if k>0 else 0))
                tape(line)
        tape(last(np.linspace(-.25,.25,11),153,6.4))

        # Tie at the upper crossing. Route each loop along the instep so the
        # lace lies in front of the trouser hem, even in a low profile view.
        for k in (-1.,1.):
            b = side*k
            def tie(points,count):
                u,z,lift = path(points,np.linspace(0,1,count)).T
                return last(k*u,z,lift)
            bow = tie([[.01,91,15],[.19,89,17],[.408,92+b*4,18],[.58,97+b*6,14],
                       [.52,105+b*6,11],[.29,106+b*4,10.3],[.13,99,13],[.019,92,14]],29)
            tape(bow,2.42)
            end = tie([[.015,92,13],[.135,101,14],[.289,111,11],[.39,121+4*b,7.],
                       [.46,134+9*b,6.],[.51,143+11*b,5.]],24)
            tape(end,1.88)
            trim(end[-5:],thread,1.76)
        knot = np.linspace(-1.,1.,10)
        tape(last(.083*np.sin(2.3*knot),92.+6.*knot,16.+2.5*np.cos(2.*knot)),3.)
