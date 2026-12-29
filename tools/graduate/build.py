"""Build the graduate study. Never writes to the playable cast."""
from pathlib import Path
import argparse
import hashlib
import json

import numpy as np

from surface import Model, OUT, DESIGN, mh
from groom import add_hair
from wardrobe import seated_folds, wardrobe
from shoes import add_shoes
from anatomy import add_human, configure


def add_motions(model, clips):
    for clip in clips:
        animation = dict(name=clip['name'],channels=[],samplers=[])
        t = np.linspace(0.,clip['seconds'],len(clip['root']))
        full = model.accessor(t,'f','SCALAR',5126)
        pair = model.accessor(t[[0,-1]],'f','SCALAR',5126)

        def track(name, key, samples):
            data = np.array(samples)
            if key=='rotation':
                data /= np.linalg.norm(data,axis=1,keepdims=True)
                # A twist bone left over from the last pose can make the wrist
                # snap on the next stride. Opposite quaternion signs are equivalent.
                if clip['name'] in ('walk','run') and abs(data[0]@data[-1])<1.-1.e-8:
                    raise ValueError(f"{clip['name']} does not loop at {name}")
                # Consecutive unit quaternions must stay in the same hemisphere.
                flips = np.sum(data[1:]*data[:-1],axis=1)<0
                data[1:] *= np.cumprod(np.where(flips,-1.,1.))[:,None]
            constant = np.max(abs(data-data[0]))<1.e-6
            if constant:
                data = data[[0,-1]]
            output = model.accessor(data,'f','VEC4' if key=='rotation' else 'VEC3',5126)
            target = dict(node=mh.index[name],path=key)
            animation['channels'].append(dict(sampler=len(animation['samplers']),target=target))
            animation['samplers'].append(dict(input=pair if constant else full,output=output,interpolation='LINEAR'))

        track('root','translation',clip['root'])
        for name,values in clip['rotations'].items():
            track(name,'rotation',values)
        held = float(clip['name'] in ('work','sit'))
        support = model.accessor([held,held],'f','SCALAR',5126)
        # The portable takes use the 460 mm cushion. Only the live
        # sofa adapter selects the alternate low_seat target.
        layers = model.accessor([held,0.,held,0.],'f','SCALAR',5126)
        for i,node in enumerate(model.doc["nodes"]):
            if "mesh" not in node:
                continue
            mesh = model.doc["meshes"][node["mesh"]]
            names = mesh.get('extras',{}).get('targetNames')
            if names in (['seated_fold','low_seat'],['seated_support']):
                fold = support if names==['seated_support'] else layers
                target = dict(node=i,path='weights')
                animation['channels'].append(dict(sampler=len(animation['samplers']),target=target))
                animation['samplers'].append(dict(input=pair,output=fold,interpolation='LINEAR'))
        model.doc.setdefault('animations',[]).append(animation)


def build(destination, motion, atlas):
    fitted = configure()
    model = Model()
    head = add_human(model,fitted,atlas)
    add_hair(model,*head)
    wardrobe(model)
    add_shoes(model)
    clips = json.loads(motion.read_text()) if motion else []
    if clips:
        seated_folds(model,clips)
    model.assemble()
    if clips:
        add_motions(model,clips)
    destination.parent.mkdir(parents=True,exist_ok=True)
    model.save(destination)
    doc = model.doc
    print('Triangles',sum(doc['accessors'][m['primitives'][0]['indices']]['count']//3 for m in doc['meshes']),
          'meshes',len(doc['meshes']),'bytes',destination.stat().st_size,'sha256',hashlib.sha256(destination.read_bytes()).hexdigest())


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out',type=Path,default=OUT/'graduate.glb')
    parser.add_argument('--motion',type=Path,help='Samples baked by motions.gd')
    parser.add_argument('--atlas',type=Path,default=DESIGN/'skin-v2.png')
    options = parser.parse_args()
    build(options.out,options.motion,options.atlas)
