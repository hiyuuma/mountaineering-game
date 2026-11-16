#!/usr/bin/env python3
"""Inspect artifacts and prove native JSON overrides with a Linux release runner.

An installed Linux release template runs an alternate entry scene with unchanged
game datastore/simulation source. No Linux release is delivered.
"""
import json
import hashlib
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import zipfile

from run_checks import ROOT, REPORT, GODOT, environment

def main():
    checks = {}
    executable = ROOT / "build/windows/SUMMIT-LOG.exe"
    with executable.open("rb") as handle:
        header = handle.read(64)
        offset = struct.unpack_from("<I", header, 60)[0]
        handle.seek(offset)
        pe_header = handle.read(6)
    checks["windows_pe_x86_64"] = header[:2] == b"MZ" and pe_header[:4] == b"PE\0\0" and struct.unpack_from("<H", pe_header, 4)[0] == 0x8664
    for platform in ["windows", "web", "source"]:
        with zipfile.ZipFile(ROOT / "build" / f"SUMMIT-LOG-{platform}.zip") as archive:
            checks[platform + "_zip_crc"] = archive.testzip() is None
    html = (ROOT / "build/web/index.html").read_text()
    config = json.loads(re.search(r"const GODOT_CONFIG = (\{.*\});", html)[1])
    checks["web_payload_sizes_match_html"] = all((ROOT / "build/web" / name).stat().st_size == size for name, size in config["fileSizes"].items())
    checks["web_threads_disabled"] = "const GODOT_THREADS_ENABLED = false;" in html
    checks["web_replaceable_json_bundle_present"] = all((ROOT / "build/web/data" / name).is_file() for name in ["rules.json", "equipment.json", "mountains/catalog.json", "mountains/fuji.json", "mountains/hotaka.json", "mountains/k2.json", "strings.ja.json"])
    checks["web_title"] = '<title>SUMMIT LOG</title>' in html
    for platform in ['windows', 'web']:
        checks[platform + '_replaceable_data_matches_source'] = all(
            path.read_bytes() == (ROOT / 'build' / platform / 'data' / path.relative_to(ROOT / 'game/data')).read_bytes()
            for path in (ROOT / 'game/data').rglob('*.json')
        )
    checks["sha256_manifest_matches_all_deliverables"] = all(
        hashlib.file_digest((ROOT / 'build' / relative).open('rb'), 'sha256').hexdigest() == digest
        for digest, relative in (line.split('  ', 1) for line in (ROOT / 'build/SHA256SUMS.txt').read_text().splitlines())
    )
    source_manifest = json.loads((REPORT / 'source-manifest.json').read_text())
    with zipfile.ZipFile(ROOT / 'build/SUMMIT-LOG-source.zip') as archive:
        checks['source_archive_matches_current_files'] = all(
            hashlib.sha256(archive.read(item['path'])).hexdigest() == item['sha256'] == hashlib.file_digest((ROOT / item['path']).open('rb'), 'sha256').hexdigest()
            for item in source_manifest
        )
    packed_probe = ROOT / '.runtime/packed-probe.gd'
    packed_probe.write_text('''extends SceneTree
func _init() -> void:
\tvar db = load("res://scripts/data_store.gd").new()
\tvar assets_ok = ProjectSettings.get_setting("application/config/name") == "SUMMIT LOG"
\tvar lodging_ok = db.rules.equipment_effects.ground_cooling == 2
\tfor id in ["fuji","hotaka","k2"]:
\t\tvar mountain = db.mountain(id)
\t\tassets_ok = assets_ok and not mountain.is_empty() and load(mountain.background) is Texture2D
\t\tlodging_ok = lodging_ok and mountain.nodes.filter(func(node): return node.flat and not node.camp).size() == 1
\tvar autoplay = load(''' + json.dumps(str(ROOT / 'game/tests/autoplayer.gd')) + ''')
\tvar model = load("res://scripts/expedition.gd").new(db)
\tvar started = model.start("fuji",db.default_inventory(),"light",0)
\tvar fuji = autoplay.play(model)
\tvar k2_results = {}
\tfor mode in ["real", "light", "off"]:
\t\tstarted = model.start("k2",db.default_inventory("k2"),mode,1 if mode == "real" else 2) and started
\t\tk2_results[mode] = autoplay.play(model).result
\t# Isolated packaged-rule fixture, separate from the seeded public-action runs.
\tvar kit = db.default_inventory()
\tkit.tent = 0
\tkit.mat = 0
\tkit.jacket = 0
\tstarted = model.start("fuji",kit,"real",0) and started
\tmodel.state.node = 1
\tmodel.state.timeline.fill("wind")
\tlodging_ok = model.act("sleep") and model.state.temperature == 36 and not model.state.tent_damaged and lodging_ok
\tvar passed = assets_ok and lodging_ok and started and fuji.result == "returned" and k2_results.values().all(func(result): return result == "returned")
\tprint("PACKED_PROBE ",JSON.stringify({"passed":passed,"assets":assets_ok,"lodging":lodging_ok,"fuji":fuji.result,"k2":k2_results}))
\tquit(0 if passed else 1)
''')
    for target, filename in [('windows','SUMMIT-LOG.pck'), ('web','index.pck')]:
        result = subprocess.run([str(GODOT), '--headless', '--main-pack', str(ROOT / 'build' / target / filename), '--script', str(packed_probe), '--quit-after', '2'], cwd=ROOT, env=environment(), capture_output=True, text=True, timeout=30)
        output = result.stdout + result.stderr
        (REPORT / f'packed-{target}.log').write_text(output)
        checks[f'{target}_packed_title_backgrounds_and_autoplay'] = result.returncode == 0 and 'SCRIPT ERROR' not in output and 'ERROR:' not in output and '"passed":true' in output.replace(' ', '')
    probe = ROOT / ".runtime/native-data-probe"
    probe.mkdir(exist_ok=True)
    runner = probe / "MountaineeringPrototype.x86_64"
    template = Path("/home/hatch/.local/share/godot/export_templates/4.7.2.stable/linux_release.x86_64")
    shutil.copy(template, runner)
    runner.chmod(0o755)
    shutil.copytree(ROOT / "build/windows/data", probe / "data", dirs_exist_ok=True)
    rules_path = probe / "data/rules.json"
    rules = json.loads(rules_path.read_text())
    rules["status"]["stamina"] = 73
    rules_path.write_text(json.dumps(rules, ensure_ascii=False))
    script = probe / "probe.gd"
    script.write_text('''extends Node
const DataStore = preload("res://scripts/data_store.gd")
const Expedition = preload("res://scripts/expedition.gd")
func _ready() -> void:
\tvar db := DataStore.new()
\tvar model := Expedition.new(db)
\tvar started := model.start("fuji", db.default_inventory(), "light", 0)
\tvar valid: bool = started and model.state.stamina == 73 and not OS.has_feature("editor") and not db.data_root.begins_with("res://")
\tprint("NATIVE_DATA_OVERRIDE ", JSON.stringify({"passed": valid, "stamina": model.state.get("stamina"), "data_root": db.data_root, "editor": OS.has_feature("editor")}))
\tget_tree().quit(0 if valid else 1)
''')
    # The installed release template disables CLI project/script overrides.
    # Pack an alternate entry scene with the *unchanged* simulation/datastore
    # source and packaged defaults, then launch the template normally.
    config = probe / "project.godot"
    config.write_text('config_version=5\n[application]\nrun/main_scene="res://probe.tscn"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
    scene = probe / "probe.tscn"
    scene.write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://probe.gd" id="1"]\n[node name="Probe" type="Node"]\nscript=ExtResource("1")\n')
    entries = {"res://project.godot": str(config), "res://probe.tscn": str(scene), "res://probe.gd": str(script)}
    entries["res://.godot/global_script_class_cache.cfg"] = str(ROOT / "game/.godot/global_script_class_cache.cfg")
    for relative in ["scripts/data_store.gd", "scripts/expedition.gd"]:
        entries["res://" + relative] = str(ROOT / "game" / relative)
    for path in (ROOT / "game/data").rglob("*.json"):
        entries["res://" + str(path.relative_to(ROOT / "game"))] = str(path)
    pack_script = probe / "pack.gd"
    pack_script.write_text('extends SceneTree\nfunc _init() -> void:\n\tvar packer := PCKPacker.new()\n\tvar entries := ' + json.dumps(entries) + '\n\tvar status := packer.pck_start(' + json.dumps(str(probe / "MountaineeringPrototype.pck")) + ')\n\tif status != OK:\n\t\tquit(1)\n\t\treturn\n\tfor path in entries:\n\t\tif packer.add_file(path, entries[path]) != OK:\n\t\t\tquit(1)\n\t\t\treturn\n\tquit(0 if packer.flush() == OK else 1)\n')
    packed = subprocess.run([str(GODOT), "--headless", "--path", "game", "--script", str(pack_script)], cwd=ROOT, env=environment(), capture_output=True, text=True, timeout=30)
    if packed.returncode != 0 or "SCRIPT ERROR" in packed.stderr:
        print(packed.stdout + packed.stderr)
        return 1
    command = [str(runner), "--headless"]
    result = subprocess.run(command, cwd=probe, env=environment(), capture_output=True, text=True, timeout=30)
    output = result.stdout + result.stderr
    (REPORT / "native-data-override.log").write_text(output)
    checks["native_data_replacement_without_rebuild"] = result.returncode == 0 and "SCRIPT ERROR" not in output and "ERROR:" not in output and '"passed":true' in output.replace(" ", "")
    report = {"checks": checks, "passed": all(checks.values()), "native_probe_exit_code": result.returncode, "native_probe_command": command, "native_probe_method": "Linux release template with alternate entry scene and unchanged game simulation/datastore source; sibling rules JSON changes initial stamina to 73.", "note": "Windows binary format and archive integrity checked; Windows runtime and real-browser Web acceptance remain unverified."}
    (REPORT / "artifact-validation.json").write_text(json.dumps(report, indent=2))
    print(json.dumps(report, indent=2))
    if not report["passed"]:
        print(output)
    return 0 if report["passed"] else 1

if __name__ == "__main__":
    sys.exit(main())
