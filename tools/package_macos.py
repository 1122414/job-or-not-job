"""Build a uniquely identified local app without replacing an older package."""
import datetime
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import tempfile
import zipfile

from build_manifest import ROOT, configured_renderer, manifest, sha256, source_identity


def _find_release_runtime(engine_version: str):
    """Return path to an extracted matching official macOS release template binary, or None."""
    if os.environ.get('TODAYOFF_USE_EDITOR_RUNTIME') == '1':
        return None
    m = re.match(r'^(\d+\.\d+(?:\.\d+)?)\.([a-zA-Z0-9_]+)', engine_version)
    if not m:
        return None
    template_dir = Path.home() / 'Library/Application Support/Godot/export_templates' / f'{m.group(1)}.{m.group(2)}'
    template_zip = template_dir / 'macos.zip'
    if not template_zip.is_file():
        return None
    return template_zip


def _copy_runtime_binary(engine: Path, engine_version: str, target: Path) -> str:
    template_zip = _find_release_runtime(engine_version)
    if template_zip is not None:
        with zipfile.ZipFile(template_zip) as zf:
            candidates = [
                n for n in zf.namelist()
                if 'Contents/MacOS/' in n and 'release' in n.lower() and not n.endswith('/')
            ]
            if not candidates:
                candidates = [
                    n for n in zf.namelist()
                    if 'Contents/MacOS/' in n and not n.endswith('/')
                ]
            if candidates:
                with tempfile.TemporaryDirectory() as tmp:
                    extracted = Path(zf.extract(candidates[0], tmp))
                    shutil.copy2(extracted, target)
                    target.chmod(0o755)
                    return f'release_template:{template_zip.name}'
    shutil.copy2(engine, target)
    return 'editor_fallback'


def _prepare_launcher(mac: Path, resources: Path, runtime_source: str) -> tuple[Path, Path]:
    launcher = mac / 'TodayOff'
    runtime = mac / 'Godot'
    pack = resources / 'game.pck'
    if runtime_source.startswith('release_template:'):
        # Official macOS release binaries disable --main-pack. Godot discovers
        # the matching pack in Contents/Resources from the executable's name.
        return runtime.rename(launcher), pack.rename(resources / (launcher.name + '.pck'))
    launcher.write_text('''#!/bin/sh
APP_CONTENTS="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$APP_CONTENTS/Resources"
exec "$APP_CONTENTS/MacOS/Godot" --main-pack "$APP_CONTENTS/Resources/game.pck" "$@"
''')
    launcher.chmod(0o755)
    return runtime, pack


def _check_startup(launcher: Path, log: Path) -> None:
    # A release template can ignore --script. Start the signed application
    # normally, outside the repository, and check what it actually loads.
    with tempfile.TemporaryDirectory() as cwd, log.open('w') as stream:
        subprocess.run([str(launcher), '--headless', '--verbose', '--audio-driver', 'Dummy',
                        '--fixed-fps', '60', '--quit-after', '120', '--',
                        '--isolated-startup', '--no-mouse-capture'],
                       cwd=cwd, stdout=stream, stderr=subprocess.STDOUT, timeout=120, check=True)
    text = log.read_text(errors='replace')
    required = ('scenes/main.tscn', 'assets/characters/cast/protagonist.glb',
                'assets/animations/cast/protagonist.res')
    if 'ERROR:' in text or 'SCRIPT ERROR' in text or any(
            f"Completed load for: 'res://{path}'" not in text for path in required):
        raise RuntimeError(f'Signed app did not load the game and player cleanly. See {log}')


def _prune_old_baselines(baselines_dir: Path, keep: int) -> None:
    if keep <= 0 or not baselines_dir.is_dir():
        return
    entries = sorted(
        [p for p in baselines_dir.iterdir() if p.is_dir()],
        key=lambda p: p.name,
        reverse=True,
    )
    for stale in entries[keep:]:
        shutil.rmtree(stale, ignore_errors=True)


def build():
    requested = os.environ.get('GODOT_BIN', '/Applications/Godot.app/Contents/MacOS/Godot')
    engine = Path(shutil.which(requested) or requested).resolve()
    identity = manifest()
    identity['engine_version'] = subprocess.check_output([str(engine), '--version'], text=True).strip()
    config = (ROOT / 'project.godot').read_text()
    app_version = re.search(r'config/version="([^"]+)"', config).group(1)
    renderer = configured_renderer(config, 'macos')
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%S%fZ')
    build_id = f"{stamp}-{identity['source_commit'][:8]}-{identity['source_sha256'][:8]}"
    output = ROOT / 'build' / 'baselines' / build_id
    output.mkdir(parents=True, exist_ok=False)
    identity.update(build_id=build_id, app_version=app_version,
                    renderer=renderer, validation='not_yet_verified')
    app = output / f'今天不上班-{app_version}.app'
    mac = app / 'Contents/MacOS'
    resources = app / 'Contents/Resources'
    mac.mkdir(parents=True)
    resources.mkdir(parents=True)
    log = output / 'export.log'
    with log.open('w') as stream:
        subprocess.run([str(engine), '--headless', '--path', str(ROOT), '--export-pack', 'macOS',
                        str(resources / 'game.pck')], stdout=stream, stderr=subprocess.STDOUT, check=True)
    if re.search(r'SCRIPT ERROR|ERROR:', log.read_text()):
        raise RuntimeError(f'Export logged errors: {log}')
    subprocess.run([str(engine), '--headless', '--path', str(ROOT), '--script',
                    'tools/runtime_licenses.gd'], check=True)
    if source_identity()['source_sha256'] != identity['source_sha256']:
        raise RuntimeError('Runtime source changed during packaging; incomplete output retained for diagnosis')
    runtime_source = _copy_runtime_binary(engine, identity['engine_version'], mac / 'Godot')
    runtime, pack = _prepare_launcher(mac, resources, runtime_source)
    identity['runtime_source'] = runtime_source
    if runtime_source == 'editor_fallback':
        print('INFO: Matching official macOS release export template not found; using local Godot binary.')
        print('INFO: Install a matching macOS export template (macos.zip) for a smaller release runtime.')
    shutil.copy2(ROOT / 'build/GODOT-LICENSES.txt', resources / 'GODOT-LICENSES.txt')
    for name in ('CREDITS.txt', 'MAKEHUMAN-CC0.txt'):
        shutil.copy2(ROOT / 'assets' / name, resources / name)
    shutil.copy2(ROOT / 'assets/polyhaven/provenance.json', resources / 'ASSET-SOURCES.json')
    shutil.copy2(ROOT / 'assets/company_materials/provenance.json', resources / 'COMPANY-MATERIALS.json')
    shutil.copy2(ROOT / 'assets/city_nature/provenance.json', resources / 'NATURE-SOURCES.json')
    shutil.copy2(ROOT / 'assets/city_architecture/provenance.json', resources / 'ARCHITECTURE-SOURCES.json')
    shutil.copy2(ROOT / 'assets/city_street/provenance.json', resources / 'STREET-SOURCES.json')
    shutil.copy2(ROOT / 'assets/audio/city/provenance.json', resources / 'AUDIO-SOURCES.json')
    shutil.copy2(ROOT / 'assets/animations/provenance.json', resources / 'ANIMATION-SOURCES.json')
    shutil.copy2(ROOT / 'assets/characters/cast/provenance.json', resources / 'CAST-SOURCES.json')
    shutil.copy2(ROOT / 'assets/characters/resident_skirt_provenance.json', resources / 'RESIDENT-SKIRT-SOURCES.json')
    shutil.copy2(ROOT / 'assets/vehicles/city_bus/production.json', resources / 'BUS-PRODUCTION.json')
    shutil.copy2(ROOT / 'assets/vehicles/city_car/production.json', resources / 'CAR-PRODUCTION.json')
    shutil.copy2(ROOT / 'production/characters/cc0-2026-09-29/provenance.json', resources / 'CAST-ORIGINALS.json')
    for row in json.loads((resources / 'CAST-SOURCES.json').read_text())['characters']:
        person = row['id']
        shutil.copy2(ROOT / f'assets/animations/cast/{person}-provenance.json',
                     resources / f'CAST-MOTION-{person}.json')
    identity['pck_sha256'] = sha256(pack)
    identity['engine_source_sha256'] = sha256(engine)
    data = json.dumps(identity, ensure_ascii=False, indent=2) + '\n'
    (resources / 'build-manifest.json').write_text(data)
    (output / 'build-manifest.json').write_text(data)
    with (app / 'Contents/Info.plist').open('wb') as stream:
        plistlib.dump({'CFBundleName': '今天不上班', 'CFBundleDisplayName': '今天不上班',
                      'CFBundleIdentifier': 'com.todayoff.mvp.v050', 'CFBundleVersion': app_version,
                      'CFBundleShortVersionString': app_version, 'CFBundleExecutable': 'TodayOff',
                      'CFBundlePackageType': 'APPL', 'NSHighResolutionCapable': True,
                      'LSMinimumSystemVersion': '12.0'}, stream)
    subprocess.run(['codesign', '--force', '--deep', '--sign', '-', str(app)], check=True)
    subprocess.run(['codesign', '--verify', '--deep', '--strict', str(app)], check=True)
    _check_startup(mac / 'TodayOff', output / 'startup.log')
    archive = output / f'今天不上班-macOS-{app_version}.zip'
    subprocess.run(['ditto', '-c', '-k', '--sequesterRsrc', '--keepParent', str(app), str(archive)], check=True)
    (output / 'artifact-sha256.json').write_text(json.dumps(
        {'build_id': build_id, 'zip': archive.name, 'sha256': sha256(archive),
         'packaged_runtime_sha256': sha256(runtime)}, indent=2) + '\n')
    keep_baselines = int(os.environ.get('TODAYOFF_KEEP_BASELINES', '5'))
    _prune_old_baselines(ROOT / 'build' / 'baselines', keep_baselines)
    print(f'BUILD_OUTPUT={output}')
    print('Build created; gameplay and visual acceptance remain separate.')


if __name__ == '__main__':
    build()
