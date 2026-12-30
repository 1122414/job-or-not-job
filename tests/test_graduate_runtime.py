from hashlib import sha256
import json
from pathlib import Path
import struct
import sys
from tempfile import TemporaryDirectory
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from graduate import install


class GraduateRuntimeTest(unittest.TestCase):
    def test_install_from_portable_source_is_reproducible(self):
        with TemporaryDirectory() as folder:
            out = Path(folder)
            install.build(out)
            paths = {p.relative_to(out) for p in out.rglob('*') if p.is_file()}
            expected = {Path('protagonist.glb'), Path('provenance.json')}
            expected.update(Path('graduate') / (name + '.png') for name in install.MAPS)
            self.assertEqual(paths, expected)
            for path in paths:
                with self.subTest(path=path):
                    self.assertEqual(sha256((out / path).read_bytes()).digest(),
                                     sha256((install.CAST / path).read_bytes()).digest())

    def test_live_mesh_uses_mapped_textures_and_shared_animation_library(self):
        raw = (install.CAST / 'protagonist.glb').read_bytes()
        size = struct.unpack_from('<I', raw, 12)[0]
        doc = json.loads(raw[20:20 + size])
        self.assertNotIn('animations', doc)
        self.assertEqual(len(doc['skins'][0]['joints']), 163)
        self.assertEqual(len(doc['meshes']), 47)
        names = [m.get('extras', {}).get('targetNames', []) for m in doc['meshes']]
        self.assertEqual(names.count(['seated_fold', 'low_seat']), 9)
        self.assertNotIn(['seated_support'], names)
        self.assertEqual({i['uri'] for i in doc['images']},
                         {f'graduate/{name}.png' for name in install.MAPS})
        for image in doc['images']:
            self.assertTrue((install.CAST / (image['uri'] + '.import')).is_file())
        bake = json.loads((ROOT / 'assets/animations/cast/protagonist-provenance.json').read_text())
        self.assertEqual(bake['target_files']['cast/protagonist'], sha256(raw).hexdigest())
