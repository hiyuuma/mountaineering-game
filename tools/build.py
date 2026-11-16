#!/usr/bin/env python3
"""Export both prototype targets locally and record sizes and SHA-256 hashes."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import zipfile

from run_checks import GODOT, ROOT, REPORT, environment

def main():
    results = []
    notices = subprocess.run([str(GODOT), "--headless", "--path", "game", "--script", "res://tests/licenses.gd"], cwd=ROOT, env=environment(), capture_output=True, text=True, timeout=30)
    if notices.returncode != 0 or "SCRIPT ERROR" in notices.stderr:
        print(notices.stdout + notices.stderr)
        return 1
    for preset, relative in [("Windows Desktop", "windows/MountaineeringPrototype.exe"), ("Web", "web/index.html")]:
        target = ROOT / "build" / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        command = [str(GODOT), "--headless", "--path", "game", "--export-release", preset, str(target)]
        process = subprocess.run(command, cwd=ROOT, env=environment(), capture_output=True, text=True, timeout=180)
        text = process.stdout + process.stderr
        log = REPORT / ("export-windows.log" if preset == "Windows Desktop" else "export-web.log")
        log.write_text(text)
        # Editor startup attempts TCP debugger listeners. AF_INET is blocked in
        # this sandbox; record them separately, without discarding any log text.
        environment_errors = [line for line in text.splitlines() if line.startswith("ERROR:") and ("_sock == -1" in line or '"err != OK" is true. Returning: ERR_CANT_CREATE' in line)]
        other_errors = [line for line in text.splitlines() if "SCRIPT ERROR:" in line or (line.startswith("ERROR:") and line not in environment_errors)]
        success = process.returncode == 0 and target.is_file() and not other_errors
        results.append({"preset": preset, "command": command, "exit_code": process.returncode, "artifact_exists": target.is_file(), "success": success, "environment_errors": environment_errors, "other_errors": other_errors, "log": str(log.relative_to(ROOT))})
        print(f"{preset}: exit={process.returncode}, artifact={target.exists()}, environment errors={len(environment_errors)}, other errors={len(other_errors)}", flush=True)
        if not success:
            print("\n".join(other_errors))
    for platform in ["windows", "web"]:
        shutil.copytree(ROOT / "game/data", ROOT / "build" / platform / "data", dirs_exist_ok=True)
        license_dir = ROOT / "build" / platform / "licenses"
        license_dir.mkdir(exist_ok=True)
        shutil.copy(ROOT / "game/assets/fonts/LICENSE-Noto.txt", license_dir / "Noto.txt")
        shutil.copy(REPORT / "THIRD_PARTY_NOTICES.txt", license_dir / "Godot-ThirdParty.txt")
        readme = ROOT / "build" / platform / "README.txt"
        text = "Mountaineering simulation — Fuji prototype, Godot 4.7.2.\n"
        text += "Prototype only. Other mountains and the full event system are pending.\n"
        if platform == "windows":
            text += "Extract this entire folder, then run MountaineeringPrototype.exe.\nKeep the .pck and data/ directory beside the executable.\nEdit data/*.json to tune values without rebuilding executable code.\nSave: %APPDATA%/MountaineeringPrototype/expedition.json\n"
        else:
            text += "Serve this folder via HTTP(S); opening index.html as a local file is unsupported.\nWebGL 2 and WebAssembly are required. This export does not require threads or COOP/COEP.\nBrowser saves use IndexedDB. Browser settings and embedding can prevent persistence.\nActual itch.io/target-browser acceptance remains a separate reviewer gate.\n"
        readme.write_text(text)
        archive = ROOT / "build" / f"mountaineering-prototype-{platform}.zip"
        with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as output:
            for path in sorted((ROOT / "build" / platform).rglob("*")):
                if path.is_file():
                    output.write(path, path.relative_to(ROOT / "build" / platform))
    manifest = []
    for path in sorted((ROOT / "build").rglob("*")):
        if path.is_file() and path.name != "SHA256SUMS.txt":
            digest = hashlib.file_digest(path.open("rb"), "sha256").hexdigest()
            manifest.append({"path": str(path.relative_to(ROOT)), "bytes": path.stat().st_size, "sha256": digest})
    (REPORT / "builds.json").write_text(json.dumps({"exports": results, "files": manifest}, indent=2))
    (ROOT / "build/SHA256SUMS.txt").write_text("".join(f"{item['sha256']}  {Path(item['path']).relative_to('build')}\n" for item in manifest))
    return 0 if all(result["success"] for result in results) else 1

if __name__ == "__main__":
    sys.exit(main())
