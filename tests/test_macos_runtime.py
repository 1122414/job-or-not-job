"""Both Godot entry points must load the packaged scene outside the checkout."""
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
import package_macos as package


class MacRuntimeTest(unittest.TestCase):
    def setUp(self):
        workspace = TemporaryDirectory()
        self.addCleanup(workspace.cleanup)
        contents = Path(workspace.name) / '有 空格.app/Contents'
        self.mac = contents / 'MacOS'
        self.resources = contents / 'Resources'
        self.mac.mkdir(parents=True)
        self.resources.mkdir()
        (self.mac / 'Godot').write_bytes(b'native runtime')
        (self.resources / 'game.pck').write_bytes(b'game pack')

    def test_release_uses_native_binary_and_matching_pack(self):
        runtime, pack = package._prepare_launcher(self.mac, self.resources, 'release_template:macos.zip')
        self.assertEqual(runtime, self.mac / 'TodayOff')
        self.assertEqual(pack, self.resources / 'TodayOff.pck')
        self.assertEqual(runtime.read_bytes(), b'native runtime')
        self.assertEqual(pack.read_bytes(), b'game pack')

    def test_editor_fallback_still_passes_explicit_main_pack(self):
        runtime, pack = package._prepare_launcher(self.mac, self.resources, 'editor_fallback')
        self.assertEqual(runtime, self.mac / 'Godot')
        self.assertEqual(pack, self.resources / 'game.pck')
        script = (self.mac / 'TodayOff').read_text()
        self.assertIn('exec "$APP_CONTENTS/MacOS/Godot" --main-pack "$APP_CONTENTS/Resources/game.pck" "$@"', script)

    def test_zero_exit_without_game_load_is_rejected(self):
        with patch.object(package.subprocess, 'run') as run:
            with self.assertRaises(RuntimeError):
                package._check_startup(self.mac / 'TodayOff', self.mac.parent / 'startup.log')
        args = run.call_args.args[0]
        self.assertIn('--isolated-startup', args)
        self.assertIn('--no-mouse-capture', args)
        self.assertNotIn('--script', args)
