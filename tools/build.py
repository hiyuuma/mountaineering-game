#!/usr/bin/env python3
"""Export and package SUMMIT LOG without network access or publication."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import zipfile

from run_checks import GODOT, ROOT, REPORT, environment


def source_files():
    paths = [ROOT / name for name in ['README.md', '.gitignore', 'CODEX_RUN1_PROMPT.md', 'CODEX_RUN2_PROMPT.md', 'CODEX_RUN3_PROMPT.md']]
    for folder in ['game', 'tools', 'docs', 'recon']:
        paths.extend(p for p in (ROOT / folder).rglob('*') if p.is_file() and '.godot' not in p.parts and '__pycache__' not in p.parts)
    # Regression tests consume the actual old save, and copy verification consumes
    # the reviewed inventory. Keep those inputs in the source delivery as well.
    paths.extend([ROOT / 'reports/run1/summit-proof.json', ROOT / 'reports/web-verify.md'])
    paths.extend(p for p in REPORT.rglob('*') if p.is_file() and (p.suffix == '.txt' or p.name in ['TEXT_REVIEW.md', 'summit-proof.json', 'return-proof.json']))
    paths.extend(p for p in (REPORT / 'baseline-inputs').rglob('*') if p.is_file())
    return sorted(set(paths))


def package(exports):
    for platform in ['windows', 'web']:
        destination = ROOT / 'build' / platform
        shutil.copytree(ROOT / 'game/data', destination / 'data', dirs_exist_ok=True)
        license_dir = destination / 'licenses'
        license_dir.mkdir(exist_ok=True)
        shutil.copy(ROOT / 'game/assets/fonts/LICENSE-Noto.txt', license_dir / 'Noto.txt')
        shutil.copy(REPORT / 'THIRD_PARTY_NOTICES.txt', license_dir / 'Godot-ThirdParty.txt')
        text = 'SUMMIT LOG — Mountaineering simulation, Godot 4.7.2.\nMount Fuji / Hotaka / K2. No audio in v1.\n'
        if platform == 'windows':
            text += 'Extract this entire folder, then run SUMMIT-LOG.exe.\nKeep the .pck and data/ directory beside the executable.\nEdit data/*.json to tune values without rebuilding code.\nSave: %APPDATA%/MountaineeringPrototype/expedition.json\nThe existing save directory is retained for Run 1 compatibility.\n'
        else:
            text += 'Serve this folder via HTTP(S); opening index.html as a local file is unsupported.\nWebGL 2 and WebAssembly are required. Threads and COOP/COEP are not required.\nBrowser saves use IndexedDB. Browser settings and embedding can prevent persistence.\nFinal browser review and itch.io publication are separate delivery decisions.\n'
        (destination / 'README.txt').write_text(text)
        with zipfile.ZipFile(ROOT / 'build' / f'SUMMIT-LOG-{platform}.zip', 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
            for path in sorted(destination.rglob('*')):
                if path.is_file():
                    archive.write(path, path.relative_to(destination))
    sources = source_files()
    source_manifest = []
    with zipfile.ZipFile(ROOT / 'build/SUMMIT-LOG-source.zip', 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        for path in sources:
            relative = str(path.relative_to(ROOT))
            archive.write(path, relative)
            source_manifest.append({'path': relative, 'bytes': path.stat().st_size, 'sha256': hashlib.file_digest(path.open('rb'), 'sha256').hexdigest()})
    (REPORT / 'source-manifest.json').write_text(json.dumps(source_manifest, indent=2))
    paths = [ROOT / 'build' / f'SUMMIT-LOG-{target}.zip' for target in ['windows', 'web', 'source']]
    paths.extend(p for folder in ['windows', 'web'] for p in (ROOT / 'build' / folder).rglob('*') if p.is_file())
    manifest = [{'path': str(p.relative_to(ROOT)), 'bytes': p.stat().st_size, 'sha256': hashlib.file_digest(p.open('rb'), 'sha256').hexdigest()} for p in sorted(paths)]
    (REPORT / 'builds.json').write_text(json.dumps({'exports': exports, 'files': manifest}, indent=2))
    (ROOT / 'build/SHA256SUMS.txt').write_text(''.join(f"{item['sha256']}  {Path(item['path']).relative_to('build')}\n" for item in manifest))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--package-only', action='store_true', help='Refresh source/data/ZIPs/hashes after an existing successful export')
    args = parser.parse_args()
    REPORT.mkdir(parents=True, exist_ok=True)
    if args.package_only:
        exports = json.loads((REPORT / 'builds.json').read_text())['exports']
        package(exports)
        return 0
    notices = subprocess.run([str(GODOT), '--headless', '--path', 'game', '--script', 'res://tests/licenses.gd'], cwd=ROOT, env=environment(), capture_output=True, text=True, timeout=30)
    if notices.returncode != 0 or 'SCRIPT ERROR' in notices.stderr:
        print(notices.stdout + notices.stderr)
        return 1
    exports = []
    for preset, relative in [('Windows Desktop', 'windows/SUMMIT-LOG.exe'), ('Web', 'web/index.html')]:
        target = ROOT / 'build' / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        for old_name in ['MountaineeringPrototype.exe', 'MountaineeringPrototype.pck']:
            (target.parent / old_name).unlink(missing_ok=True)
        command = [str(GODOT), '--headless', '--path', 'game', '--export-release', preset, str(target)]
        process = subprocess.run(command, cwd=ROOT, env=environment(), capture_output=True, text=True, timeout=180)
        output = process.stdout + process.stderr
        log = REPORT / ('export-windows.log' if preset == 'Windows Desktop' else 'export-web.log')
        log.write_text(output)
        environment_errors = [line for line in output.splitlines() if line.startswith('ERROR:') and ('_sock == -1' in line or '"err != OK" is true. Returning: ERR_CANT_CREATE' in line)]
        other_errors = [line for line in output.splitlines() if 'SCRIPT ERROR:' in line or (line.startswith('ERROR:') and line not in environment_errors)]
        success = process.returncode == 0 and target.is_file() and not other_errors
        exports.append({'preset':preset,'command':command,'exit_code':process.returncode,'artifact_exists':target.is_file(),'success':success,'environment_errors':environment_errors,'other_errors':other_errors,'log':str(log.relative_to(ROOT))})
        print(f'{preset}: exit={process.returncode}, artifact={target.exists()}, environment errors={len(environment_errors)}, other errors={len(other_errors)}', flush=True)
        if not success:
            print('\n'.join(other_errors))
            return 1
    package(exports)
    return 0


if __name__ == '__main__':
    sys.exit(main())
