"""Turn the approved graduate GLB into the game's static skinned mesh and texture inputs."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
import struct

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'production/characters/graduate/graduate-v3.glb'
CAST = ROOT / 'assets/characters/cast'
MAPS = (
    'skin_normal', 'face_roughness', 'face', 'hands', 'hand_roughness', 'iris',
    'hair', 'hair_normal', 'hairline', 'shirt', 'shirt_normal', 'tee', 'tee_normal',
    'rib', 'rib_normal', 'trousers', 'trousers_normal', 'suede', 'suede_normal',
    'leather_normal', 'leather', 'details',
)


def chunk(kind, data):
    return struct.pack('<I4s', len(data), kind) + data


def tuck_back(vertices, deltas):
    """Fold the shirt tail up over low seats without pulling the front off the lap."""
    def ramp(t):
        t = min(1., max(0., t))
        return t*t*(3.-2.*t)

    for i, (_, y, z) in enumerate(struct.iter_unpack('<3f', vertices)):
        # The longest part of the back is partly bound to the rotating thigh.
        # Add a small depth correction so it gathers above, not inside, the cushion.
        lift = .036 * ramp((.98-y)/.15) * ramp((-z-.012)/.095)
        if lift:
            dy, dz = struct.unpack_from('<2f', deltas, i*12+4)
            struct.pack_into('<2f', deltas, i*12+4, dy+lift, dz+lift*.25)


def build(destination):
    source = SOURCE.read_bytes()
    magic, version, length, size, kind = struct.unpack_from('<4sIII4s', source)
    if (magic, version, length, kind) != (b'glTF', 2, len(source), b'JSON'):
        raise ValueError('Expected a glTF 2.0 graduate')
    doc = json.loads(source[20:20+size])
    data = memoryview(source)[28+size:]
    views = doc['bufferViews']

    def read(index):
        view = views[index]
        start = view.get('byteOffset', 0)
        return data[start:start+view['byteLength']]

    # Use the original PNGs as external texture inputs. Godot imports each just
    # once with mipmaps and GPU compression, including shared seams and shoes.
    files = {}
    for image, key in zip(doc['images'], MAPS, strict=True):
        png = read(image['bufferView'])
        if png[:8] != b'\x89PNG\r\n\x1a\n':
            raise ValueError('Expected PNG for ' + key)
        uri = 'graduate/' + key + '.png'
        files[uri] = png
        image.clear()
        image.update(uri=uri, name=key)

    # Keep the exact bind matrices, rest geometry and face and shirt morphs.
    # Animation is supplied by the cast library; live seats use their own height.
    doc.pop('animations')
    arrays = []
    binary = bytearray()
    new_views = []
    mapped = {}

    def keep(old, extra=None, offset=0, back=None):
        key = (old, extra)
        if key not in mapped:
            mapped[key] = len(arrays)
            accessor = doc['accessors'][old].copy()
            block = bytearray(read(accessor['bufferView']))
            if back is not None:
                tuck_back(back, block)
                points = list(struct.iter_unpack('<3f', block))
                for bound, op in [('min', min), ('max', max)]:
                    accessor[bound] = list(map(op, zip(*points)))
            if extra is not None:
                other = doc['accessors'][extra]
                tail = read(other['bufferView'])
                if offset:
                    if accessor['componentType'] != 5123 or other['componentType'] != 5123:
                        raise ValueError('Expected 16-bit garment indices')
                    tail = struct.pack('<%dH' % other['count'],
                                       *(i+offset for i, in struct.iter_unpack('<H', tail)))
                block.extend(tail)
                accessor['count'] += other['count']
                for bound, op in [('min', min), ('max', max)]:
                    if bound in accessor:
                        accessor[bound] = [op(a, b+offset) for a, b in zip(accessor[bound], other[bound], strict=True)]
            view = dict(buffer=0, byteOffset=len(binary), byteLength=len(block))
            original = views[accessor['bufferView']]
            if 'target' in original:
                view['target'] = original['target']
            new_views.append(view)
            binary.extend(block)
            binary.extend(b'\x00' * (-len(binary) % 4))
            accessor['bufferView'] = len(arrays)
            arrays.append(accessor)
        return mapped[key]

    for skin in doc['skins']:
        skin['inverseBindMatrices'] = keep(skin['inverseBindMatrices'])
    triangles = 0
    height = 0.
    # The two short lines of buttonhole stitching are too small to generate
    # independent LODs. Batch them with the matching placket, including folds.
    seams = {m['primitives'][0]['material']:m['primitives'][0] for m in doc['meshes'] if m['name']=='Buttonholes'}
    doc['meshes'] = [m for m in doc['meshes'] if m['name']!='Buttonholes']
    rig = len(doc['skins'][0]['joints'])
    if not all('mesh' in n and n['skin']==0 and 'children' not in n for n in doc['nodes'][rig:]):
        raise ValueError('Expected the graduate rig followed by flat skinned meshes')
    doc['nodes'] = doc['nodes'][:rig] + [dict(name=m['name'], mesh=i, skin=0) for i,m in enumerate(doc['meshes'])]
    doc['scenes'][0]['nodes'] = [i for i in doc['scenes'][0]['nodes'] if i < rig] + list(range(rig,len(doc['nodes'])))
    for mesh in doc['meshes']:
        fixed_seat = mesh.get('extras', {}).get('targetNames') == ['seated_support']
        if fixed_seat:
            mesh.pop('weights')
            mesh.pop('extras')
        for part in mesh['primitives']:
            if fixed_seat:
                part.pop('targets')
            seam = seams.pop(part['material'], None) if mesh['name']=='Plackets' else None
            base = doc['accessors'][part['attributes']['POSITION']]['count']
            part['indices'] = keep(part['indices'], seam['indices'] if seam else None, base if seam else 0)
            triangles += arrays[part['indices']]['count'] // 3
            back = None
            if mesh['name'] in ('Oxford', 'Hem'):
                back = read(doc['accessors'][part['attributes']['POSITION']]['bufferView'])
            for i, group in enumerate([part['attributes'], *part.get('targets', [])]):
                more = (seam['attributes'] if i==0 else seam['targets'][i-1]) if seam else {}
                for attr, index in group.items():
                    group[attr] = keep(index, more.get(attr), back=back if i==2 and attr=='POSITION' else None)
            height = max(height, arrays[part['attributes']['POSITION']]['max'][1])
    if seams or triangles != 320426:
        raise ValueError('Graduate geometry changed, recheck the runtime layout')
    doc.update(accessors=arrays, bufferViews=new_views, buffers=[dict(byteLength=len(binary))])
    doc['asset']['generator'] = 'Today Off | Graduate runtime'
    header = json.dumps(doc, separators=(',', ':')).encode()
    body = chunk(b'JSON', header + b' ' * (-len(header) % 4)) + chunk(b'BIN\0', binary)
    glb = struct.pack('<4sII', b'glTF', 2, 12+len(body)) + body
    info = dict(id='protagonist', sha256=sha256(glb).hexdigest(), bytes=len(glb),
                bones=len(doc['skins'][0]['joints']), triangles=triangles, materials=len(doc['materials']),
                expressions=doc['meshes'][0]['extras']['targetNames'], height_m=round(height, 6),
                textures={name:sha256(png).hexdigest() for name, png in files.items()},
                source=SOURCE.relative_to(ROOT).as_posix(), source_sha256=sha256(source).hexdigest(),
                base=doc['asset']['copyright'], license='CC0-1.0 (MakeHuman base and rig), original project artwork',
                build_scripts=['tools/graduate/build.py', 'tools/graduate/install.py'],
                import_scripts={name: sha256((ROOT / name).read_bytes()).hexdigest()
                                for name in ['tools/import_cast.gd', 'tools/graduate/import_player.gd']})
    (destination / 'graduate').mkdir(parents=True, exist_ok=True)
    for uri, png in files.items():
        (destination / uri).write_bytes(png)
    (destination / 'protagonist.glb').write_bytes(glb)
    manifest = json.loads((CAST / 'provenance.json').read_text())
    entry = next(p for p in manifest['characters'] if p['id'] == 'protagonist')
    entry.clear()
    entry.update(info)
    (destination / 'provenance.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+'\n')
    print(info['sha256'], triangles, 'triangles', len(files), 'texture maps')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--install', action='store_true', help='Replace the runtime protagonist')
    build(CAST if parser.parse_args().install else ROOT / 'build/graduate-runtime')
