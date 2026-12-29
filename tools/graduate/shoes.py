"""Two-tone, low-top sneakers with a recessed rubber sole and laced vamp."""
import numpy as np

from surface import gauss, mix, smooth, unit
from wardrobe import TAU, xyz


def add_shoes(model):
    rubber = model.mat("Rubber | ivory",(218,212,196),.79,two=True)
    outsole = model.mat("Rubber | tan",(156,142,121),.88,two=True)
    shadow = model.mat("Sneaker seams",(108,96,84),.85,two=True)
    calf = model.mat("Leather | chalk",(232,225,211),.59,two=True)
    suede = model.mat("Suede | pebble",(155,148,141),.89,two=True)
    lace = model.mat("Laces | cotton",(232,227,211),.83,two=True)
    for side in [-1,1]:
        bone = "foot.L" if side>0 else "foot.R"

        def shoe(x,y,z):
            return xyz((191+x-z*.079)*side,y,z)

        def surface(v,mat,flip=False,color=None):
            model.grid("Sneakers",mat,v,bone,flip=(side<0)!=flip,color=color)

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
            y += .9*gauss(z,165,21)*np.cos(.39*z+u)
            return shoe(x+np.sin(a)*offset,y+np.cos(a)*offset,z)

        def outline(rise,pad):
            a = np.linspace(0,TAU,61)[None,:]
            z = 77+146*np.cos(a)
            x = width(z)*np.sign(np.sin(a))
            z = z+np.cos(a)*pad
            x = x+np.sin(a)*pad
            return shoe(x,rise+spring(z),z)

        sole = outline(np.array([0.,1.,4.,5.,6.,7.,19.,21.,22.,24.,25.])[:,None],
                       np.array([.6,2.,2.,3.,3.2,3.1,3.,2.4,3.,2.9,-.65])[:,None])
        surface(sole[:4],outsole)
        surface(sole[3:],rubber)
        trim(sole[7],outsole,.50)
        trim(sole[9],rubber,.83)
        tri = [[0,i+2,i+1] for i in range(60)]
        model.add("Sneakers",outsole,np.vstack([shoe(0,0,72),sole[0]]),tri,bone,color=.82)
        # Cross sections are denser at the rounded toe and heel.
        sections = np.r_[-68.95,-66,-63,-61,-55,-46,np.linspace(-39,190,20),
                         196,203,210,214,218,221,222.96]
        u,z = np.meshgrid(np.linspace(-1.,1.,23),sections)
        main = last(u,z)
        shade = 1.-.52*smooth(111,40,z)-.22*gauss(u,0,.49)*gauss(z,105,50)
        surface(main,calf,True,shade.reshape(-1,1))
        # Suede toe guard and rear counter.
        u,v = np.meshgrid(np.linspace(-1.,1.,29),np.linspace(0,1,14))
        edge = 204-46*np.abs(u)**1.52
        toe = last(u,mix(edge,222.96,v),1.78)
        surface(toe,suede,True)
        trim(toe[0],rubber,.63)
        trim(toe[1],calf,.41)
        heel = last(u,mix(-68.95,-10+44*np.abs(u),v),1.5)
        surface(heel,suede,True,.7)
        trim(heel[-1],rubber,.68)
        u,z = np.meshgrid(np.linspace(-.244,.244,11),np.linspace(39,158,15))
        tongue = last(u,z,3.4)
        surface(tongue,calf,True,.85)
        trim(tongue[-1],calf,1.17)
        for k in [-1,1]:
            u,z = np.meshgrid(np.linspace(.22,.496,7),np.linspace(43,161,13))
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

        def hole(k,z):
            return last(.256*k,z,4.7)

        for i,z in enumerate(np.arange(61,156,18.)):
            for k in [-1,1]:
                c = hole(k,z)
                a = np.linspace(0,TAU,10)
                ring = c+xyz(np.cos(a)*3,1.22*np.sin(a),np.sin(a)*2.56)
                trim(ring,shadow,.86)
                if i==0 and k>0:
                    continue
                s = np.linspace(0,1,13)
                # Flattened cotton laces, raised slightly where the two cross.
                z0 = z if i==0 else z-18.
                line = last(mix(-k*.256,k*.256,s),mix(z0,z,s),5.5)
                line[:,1] += np.sin(np.pi*s)*(4.2+(1.8 if k>0 else 0))
                tangent = unit(np.gradient(line,axis=0))
                normal = unit(np.cross(tangent,[0.,1.,.44]))
                strip = line[:,None]+normal[:,None]*np.array([-2.66,-1.6,1.6,2.66])[None,:,None]
                strip[:,1:3,1] += .94
                surface(strip,lace,side<0)
        trim(last(np.linspace(-.23,.23,9),153,5.4),lace,2.3)
