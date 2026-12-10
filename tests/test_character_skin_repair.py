from pathlib import Path
import hashlib
import json
import struct
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from repair_character_skin import repair
from check_character_fitting import read_meshes


class CharacterSkinRepairTest(unittest.TestCase):
    def test_actual_legacy_models_repair_only_invalid_weight_rows(self):
        records = json.loads((ROOT / 'assets/characters/skin_repair_provenance.json').read_text())
        for name, expected in [('casual', 212), ('office', 245), ('office_female', 230)]:
            with self.subTest(name=name):
                record = records['characters'][name]
                path = ROOT / 'assets/characters' / (name + '.glb')
                current = path.read_bytes()
                original = bytearray(current)
                allowed = set()
                for row in record['rows']:
                    offset = row['offset']
                    original[offset:offset + 16] = bytes.fromhex(row['original_hex'])
                    allowed.update(range(offset, offset + 16))
                self.assertEqual(hashlib.sha256(original).hexdigest(), record['source_sha256'])
                result, metrics = repair(bytes(original))
                self.assertEqual(result, current)
                self.assertEqual(metrics['negative_values_removed'], expected)
                self.assertEqual(hashlib.sha256(result).hexdigest(), record['derived_sha256'])
                self.assertFalse({i for i, (a, b) in enumerate(zip(original, current)) if a != b} - allowed)
                self.assertEqual(repair(current), (current, {'negative_values_removed': 0, 'rows': []}))
                for mesh in read_meshes(path).values():
                    for weights in mesh['weights']:
                        self.assertGreaterEqual(min(weights), 0)
                        self.assertAlmostEqual(sum(weights), 1, places=5)

    def test_stylized_recipes_preserve_weights_and_face_contract(self):
        recipes = json.loads((ROOT / 'production/characters/stylized-cast.json').read_text())
        for actor in recipes:
            with self.subTest(actor=actor):
                path = ROOT / 'assets/characters/cast' / (actor + '.glb')
                raw = path.read_bytes()
                length = struct.unpack_from('<I', raw, 12)[0]
                doc = json.loads(raw[20:20 + length])
                self.assertEqual(len(doc['skins'][0]['joints']), 163)
                self.assertEqual(set(doc['meshes'][0]['extras']['targetNames']),
                                 {'blink', 'brow_raise', 'brow_lower', 'mouth_open'})
                for mesh in read_meshes(path).values():
                    for weights in mesh['weights']:
                        self.assertEqual(len(weights), 4)
                        self.assertGreaterEqual(min(weights), 0)
                        self.assertAlmostEqual(sum(weights), 1, places=5)

    def test_archived_female_rest_pose_and_inverse_binds_match(self):
        recipe = json.loads((ROOT / 'production/characters/stylized-cast.json').read_text())['lin_lan']
        reference = recipe['rig_source']
        def parse(path):
            raw = path.read_bytes()
            size = struct.unpack_from('<I', raw, 12)[0]
            return json.loads(raw[20:20 + size]), raw[28 + size:]
        archive = ROOT / reference['path']
        self.assertEqual(hashlib.sha256(archive.read_bytes()).hexdigest(), reference['sha256'])
        old, old_data = parse(archive)
        new, new_data = parse(ROOT / 'assets/characters/cast/lin_lan.glb')
        self.assertEqual(old['nodes'], new['nodes'][:163])
        self.assertEqual(old['skins'][0]['joints'], new['skins'][0]['joints'])
        def matrices(doc, data):
            acc = doc['accessors'][doc['skins'][0]['inverseBindMatrices']]
            view = doc['bufferViews'][acc['bufferView']]
            offset = view.get('byteOffset', 0) + acc.get('byteOffset', 0)
            return data[offset:offset + 64 * 163]
        self.assertEqual(matrices(old, old_data), matrices(new, new_data))
        self.assertEqual([m['name'] for m in old['meshes']], ['body', 'female_elegantsuit01'])
        for mesh in old['meshes']:
            self.assertEqual(set(mesh['primitives'][0]['attributes']), {'POSITION', 'JOINTS_0', 'WEIGHTS_0'})

    def test_invalid_numeric_weights_are_rejected(self):
        records = json.loads((ROOT / 'assets/characters/skin_repair_provenance.json').read_text())
        raw = (ROOT / 'assets/characters/casual.glb').read_bytes()
        offset = records['characters']['casual']['rows'][0]['offset']
        for values in [(float('nan'), 0, 0, 0), (0, 0, 0, 0), (-1, -1, -1, -1)]:
            with self.subTest(values=values):
                bad = bytearray(raw)
                struct.pack_into('<4f', bad, offset, *values)
                with self.assertRaises(ValueError):
                    repair(bytes(bad))


if __name__ == '__main__':
    unittest.main()
