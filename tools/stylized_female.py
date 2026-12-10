"""Female CC0 block, blouse, skirt and low-heeled shoes in the atelier's Y-forward/Z-up workspace."""
from math import cos, pi, sin
import numpy as np
from mathutils import Matrix, Vector
import build_stylized_protagonist as a


def prepare_source(body, eyes, center):
    # Piecewise registration of female mesh landmarks (chin, lips, eyes, crown).
    # Preserve female facial depth, orbital width and the native lip topology.
    for obj in [body,*eyes]:
        matrix=obj.matrix_world.copy()
        points=[]
        for vertex in obj.data.vertices:
            x,y,z=matrix@vertex.co
            x-=center
            native_x0,native_y0=x,y
            # Continuous registration through the neckline. The feet and covered
            # body stay in the same CC0 mesh as the face and exposed limbs.
            arm=a.smooth(.15,.23,abs(x))*a.smooth(.60,.69,z)
            facial=a.smooth(1.215,1.30,z)
            cx=np.interp(z,[.05,.44,.65,.79],[.174,.143,.122,0.])
            native_x=np.interp(z,[.045,.10,.20,.30,.40,.50,.615,.70,.79],[.059,.061,.064,.069,.073,.079,.088,.086,0.])
            native_y=np.interp(z,[.045,.10,.20,.30,.40,.50,.615,.79],[.011,.009,.007,.009,-.009,-.032,-.024,0.])
            leg=(1-a.smooth(.60,.79,z))*(1-arm)
            foot=1-a.smooth(.040,.095,z)
            side=np.sign(x)
            x+=side*((cx-native_x)-foot*.40*(abs(x)-native_x))*leg
            y+=(np.interp(z*1.09,[.05,.48,.71],[-.034,-.052,-.036])-native_y)*leg
            y=-.038+(y+.038)*(1-.31*foot)
            z0=z
            z=float(np.interp(z,[-.005,.045,.615,1.10,1.27,1.34,1.38023,1.4634,1.61317],
                               [.017,.049,.67035,1.2147,1.385,1.49,1.54064,1.6298,1.795]))
            x=(x+side*.067*arm)*(1-.09*facial)
            y+=.008*arm+.025*arm*a.smooth(.74,.86,z0)-.007*facial
            # Leave ease inside the skirt and sleeve without deleting hidden faces.
            trunk=(1-arm)*(1-facial)*a.smooth(.49,.67,z0)
            x*=1-.24*trunk
            y*=1-.30*trunk
            if obj==body:
                levels=[.90,.94,1.0,1.06,1.10,1.14,1.16,1.20,1.24,1.27]
                ax=np.interp(z0,levels,[.324,.303,.268,.236,.204,.178,.165,.150,.130,.110])
                ay=np.interp(z0,levels,[-.014,-.004,.009,.021,.016,.016,.016,.017,.014,.010])
                cx=np.interp(z,[1.0,1.04,1.10,1.158,1.215,1.285,1.33,1.38],[.38,.365,.340,.316,.288,.252,.229,.185])
                cy=np.interp(z,[1.04,1.10,1.215,1.33],[.025,.032,.022,.012])
                boundary=np.interp(z0,levels,[.225,.20,.16,.14,.126,.118,.114,.105,.095,.088])
                arm_fit=a.smooth(boundary-.010,boundary+.010,abs(native_x0))*a.smooth(.90,.96,z0)*(1-a.smooth(1.16,1.28,z0))
                x=(1-arm_fit)*x+arm_fit*side*(cx+.65*(abs(native_x0)-ax))
                y=(1-arm_fit)*y+arm_fit*(cy+.65*(native_y0-ay))
            if obj==body and z0<.11:
                foot=1-a.smooth(.045,.10,z0)
                x=(side*.174+(x-side*.174)*(1-.26*foot))-.010*side*foot
                z+=.019*(1-a.smooth(.028,.080,z))
            points.append((x,y,z))
        obj.matrix_world=Matrix.Identity(4)
        for vertex,point in zip(obj.data.vertices,points):vertex.co=point
        obj.data.update()


def ponytail(head,gather="tail"):
    # Tapered continuous locks share a nape root and fall clear of the collar.
    def lock(name,path,material):
        rows=[]
        for x,y,z,rx,ry in path:
            rows.append([(x+rx*cos(t),y+ry*sin(t),z) for t in np.linspace(0,2*pi,24,endpoint=False)])
        a.grid(name,rows,material,True,2,cap=True)
    # Two tapered face-framing sections leave a soft, asymmetric temple line.
    for side in (-1,1):
        rows=[]
        for u in np.linspace(0,1,29):
            z=1.714-.117*u+(.010 if side==1 else 0.)*u
            theta=.71+.53*u
            outward=Vector((side*sin(theta),-cos(theta),0))
            start=Vector((0,-.017,z))
            hit=head.ray_cast(start+outward*.32,-outward,.32)[0]
            if hit is None: raise ValueError("Missing temple surface")
            x,y,_=hit+outward*.003
            w=.002+.010*(1-u)**.65
            rows.append([(x+w*cos(t),y+.003*sin(t),z) for t in np.linspace(0,2*pi,12,endpoint=False)])
        a.grid("Soft temple lock",rows,a.HAIR[2],True,1,cap=True)
    if gather=="bun":
        path=[(0,.097,1.632,.026,.022),(.003,.121,1.628,.051,.039),
              (.006,.139,1.611,.064,.047),(.005,.141,1.584,.060,.045),
              (.001,.131,1.566,.044,.031),(0,.115,1.561,.014,.012)]
        lock("Low chignon",path,a.HAIR[0])
        for k in range(7):
            twisted=[]
            for i,(x,y,z,rx,ry) in enumerate(path):
                theta=2*pi*k/7+.24*i
                twisted.append((x+.83*rx*cos(theta),y+.82*ry*sin(theta),z,rx*.28,ry*.27))
            lock("Folded chignon section "+str(k),twisted,a.HAIR[1+k%3])
        return
    path=[(0,.070,1.628,.046,.030),(0,.098,1.614,.052,.038),(0,.130,1.594,.029,.025),
          (.002,.155,1.569,.038,.033),(.007,.166,1.525,.045,.030),(.015,.164,1.473,.040,.025),
          (.022,.151,1.429,.027,.022),(.027,.133,1.397,.009,.010),(.027,.127,1.393,.002,.002)]
    lock("Low gathered ponytail",path,a.HAIR[0])
    for i,t in enumerate(np.linspace(0,2*pi,8,endpoint=False)):
        strand=[(x+rx*.80*cos(t+.3*j/8),y+ry*.81*sin(t+.3*j/8),z,.34*rx,.31*ry) for j,(x,y,z,rx,ry) in enumerate(path)]
        lock("Combed tail section "+str(i),strand,a.HAIR[1+i%3])
    # Dark woven elastic around the gathered section.
    lock("Ponytail tie",[(0,.132,1.599,.033,.027),(0,.138,1.594,.034,.028),(.001,.142,1.589,.033,.028)],a.HAIR[3])


def lower_body():
    def band(name,sections,mat):
        rows=[]
        for h,rx,ry,cy in sections:
            rows.append([(rx*sin(t),cy-ry*cos(t),h) for t in np.linspace(0,2*pi,64,endpoint=False)])
        return a.grid(name,rows,mat,True,2,.0015)
    band("A line skirt",[(.506,.261,.175,-.022),(.509,.261,.175,-.022),(.522,.261,.175,-.022),
         (.58,.252,.156,-.028),(.69,.236,.163,-.019),(.78,.219,.167,-.009),(.84,.208,.153,-.006),
         (.94,.173,.128,-.008),(.999,.163,.117,-.01),(1.018,.162,.116,-.01),(1.021,.162,.116,-.01)],a.PANTS)
    band("Tailored leather belt",[(1.004,.171,.128,-.01),(1.006,.172,.128,-.01),(1.037,.169,.128,-.01),(1.039,.168,.127,-.01)],a.BELT)
    a.piping("Brushed buckle",[(x,-.140,z) for x,z in [(-.018,1.008),(-.018,1.034),(.018,1.034),(.018,1.008),(-.018,1.008)]],.002,a.BUTTON)
    loafers()


def loafers(commuter=False,formal=True):
    for side in [-1,1]:
        last=[(.062,.012,.057),(.057,.031,.082),(.039,.044,.092),(.007,.047,.094),(-.018,.048,.094),
              (-.05,.050,.085),(-.082,.052,.068),(-.125,.054,.052),(-.165,.050,.043),(-.196,.037,.037),(-.211,.012,.030)]
        def pt(x,y,z):
            if commuter: return (side*.102+x*(1.13 if formal else 1.19),y*1.04-.002,z*1.08)
            return (side*.174+x,y-.035,z)
        outline=[(w,y) for y,w,_ in last]+[(-w,y) for y,w,_ in reversed(last)]
        # Build up from the last to an open top line around the ankle. A closed
        # triangle strip across the instep would run through the leg in every pose.
        rows=[]
        for u in (0,.04,.12,.23,.43,.64,.82,.96,1):
            row=[]
            for x,y in outline:
                angle=np.arctan2(x/.052,(y+.067)/.135)
                ankle_x=.046*sin(angle)
                ankle_y=.001+.047*cos(angle)
                k=a.smooth(.18,1.,u)
                px=x*(1-k)+ankle_x*k
                py=y*(1-k)+ankle_y*k
                height=.023+.062*(1-(1-u)**2)+.015*a.smooth(-.022,.05,py)*u
                row.append(pt(px,py,height))
            rows.append(row)
        upper=a.grid("Leather almond toe and quarters",rows,a.LEATHER,True,2,.0012)
        a.grid("Slim welted sole",[[pt(x*k,y,z+.006*a.smooth(-.09,-.20,y)) for x,y in outline]
                for z,k in [(.008,.99),(.011,1.02),(.023,1.025),(.025,.99)]],a.SOLE,True,2,cap=True)
        heel=[(.037,.05),(.038,.001),(.031,-.006),(-.031,-.006),(-.038,.001),(-.037,.05),(-.022,.059),(.022,.059)]
        a.grid("Low stacked heel",[[pt(x*k,y,z) for x,y in heel] for z,k in [(0,.91),(.002,.97),(.019,1.)]],a.SOLE,True,1,cap=True)
        surface=upper.evaluated_get(a.bpy.context.evaluated_depsgraph_get()).data
        last_tree=a.BVHTree.FromPolygons([v.co for v in surface.vertices],[tuple(f.vertices) for f in surface.polygons])
        strap=[]
        for y in [-.113,-.108,-.101]:
            row=[]
            for x in np.linspace(-.043,.043,21):
                vx,vy,_=pt(x,y,0.)
                hit=last_tree.ray_cast(Vector((vx,vy,.20)),Vector((0,0,-1)),.24)[0]
                if hit is None: raise ValueError("Saddle lies outside the shoe last")
                row.append((vx,vy,hit.z+.0013))
            strap.append(row)
        a.grid("Loafer saddle",strap,a.SUEDE,sub=1,thick=.0008)
