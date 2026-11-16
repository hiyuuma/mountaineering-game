#!/usr/bin/env python3
"""Run the pinned Godot locally; preserve command output and structured results."""
import json
import hashlib
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
GODOT = Path("/home/hatch/.local/opt/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64")
REPORT = ROOT / "reports/run3"

def environment():
    env = os.environ.copy()
    for name, directory in {"XDG_DATA_HOME": "data", "XDG_CONFIG_HOME": "config", "XDG_CACHE_HOME": "cache", "TMPDIR": "tmp"}.items():
        folder = ROOT / ".runtime" / directory
        folder.mkdir(parents=True, exist_ok=True)
        env[name] = str(folder)
    templates = ROOT / ".runtime/data/godot/export_templates/4.7.2.stable"
    source = Path("/home/hatch/.local/share/godot/export_templates/4.7.2.stable")
    if not templates.exists() and source.is_dir():
        templates.parent.mkdir(parents=True, exist_ok=True)
        templates.symlink_to(source, target_is_directory=True)
    runtime = ROOT / ".runtime/session"
    runtime.mkdir(exist_ok=True, mode=0o700)
    env["XDG_RUNTIME_DIR"] = str(runtime)
    return env

def run(name, args, timeout=120):
    try:
        result = subprocess.run([str(GODOT), *args], cwd=ROOT, env=environment(), capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired as exc:
        output = (exc.stdout or b'') + (exc.stderr or b'')
        (REPORT / (name + ".log")).write_bytes(output)
        return {"name":name,"command":[str(GODOT),*args],"exit_code":124,"errors":[f"Timed out after {timeout}s; see log"]}
    (REPORT / (name + ".log")).write_text(result.stdout + result.stderr)
    errors = [line for line in (result.stdout + result.stderr).splitlines() if "SCRIPT ERROR" in line or line.startswith("ERROR:") or line.startswith("FAIL:")]
    environment_errors = []
    if name == "editor-import":
        environment_errors = [line for line in errors if '_sock == -1' in line or '"err != OK" is true. Returning: ERR_CANT_CREATE' in line]
        errors = [line for line in errors if line not in environment_errors]
    status = {"name": name, "command": [str(GODOT), *args], "exit_code": result.returncode, "errors": errors, "environment_errors": environment_errors}
    print(f"{name}: exit={result.returncode}, errors={len(errors)}")
    for line in errors[:8]:
        print(line)
    return status

def main():
    REPORT.mkdir(parents=True, exist_ok=True)
    statuses = []
    statuses.append(run("editor-import", ["--headless", "--path", "game", "--editor", "--quit"], timeout=180))
    statuses.append(run("compile-checks", ["--headless", "--path", "game", "--check-only", "--script", "res://tests/run.gd"]))
    if any(item['exit_code'] != 0 or item['errors'] for item in statuses):
        (REPORT / 'check-commands.json').write_text(json.dumps(statuses, indent=2))
        return 1
    statuses.append(run("headless-launch", ["--headless", "--path", "game", "--quit-after", "5"]))
    statuses.append(run("automated-checks", ["--headless", "--path", "game", "--script", "res://tests/run.gd"]))
    (REPORT / "check-commands.json").write_text(json.dumps(statuses, indent=2))
    failed = any(item["exit_code"] != 0 or item["errors"] for item in statuses)
    if (REPORT / "checks.json").exists():
        report = json.loads((REPORT / "checks.json").read_text())
        print(f"Assertions: {report['passed']} passed, {report['failed']} failed")
        failed |= report["failed"] > 0
    else:
        failed = True
    # Count only the unchanged standard policy on seeds 0..29. The retreat,
    # reckless and wait policies cannot contribute toward the balance target.
    if not failed:
        validation = validate_run3()
        (REPORT / "run3-validation.json").write_text(json.dumps(validation, indent=2))
        print(f"Run 3 validation: {sum(validation['checks'].values())}/{len(validation['checks'])} passed")
        failed |= not validation["passed"]
    return 1 if failed else 0


def validate_run3():
    runs = json.loads((REPORT / "autoplay.json").read_text())
    checks = {}
    counts = {}
    targets = {"real": 1, "light": 3, "off": 5}
    for mountain in ["fuji", "hotaka", "k2"]:
        counts[mountain] = {}
        for mode in ["real", "light", "off"]:
            selected = [r for r in runs if r["mountain"] == mountain and r["mode"] == mode and r["policy"] == "standard"]
            key = f"{mountain}_{mode}"
            checks[key + "_fixed_seeds"] = len(selected) == 30 and sorted(r["seed"] for r in selected) == list(range(30))
            returned = sum(r["result"] == "returned" for r in selected)
            counts[mountain][mode] = returned
            if mountain == "k2":
                checks[key + "_return_target"] = returned >= targets[mode]
            else:
                baseline = 28 if mountain == "fuji" else (22 if mode == "real" else 21)
                checks[key + "_regression_within_ten"] = abs(returned - baseline) <= 10
    baseline_manifest = json.loads((REPORT / "baseline-inputs/manifest.json").read_text())
    original_policy = next(entry for entry in baseline_manifest if entry["path"] == "game/tests/autoplayer.gd")
    checks["standard_policy_unchanged_from_run2"] = hashlib.sha256((ROOT / original_policy["path"]).read_bytes()).hexdigest() == original_policy["sha256"]
    lodging = json.loads((REPORT / "lodging-reachability.json").read_text())
    for mountain in ["fuji", "hotaka", "k2"]:
        proof = lodging["proofs"].get(mountain, {})
        checks[mountain + "_ordinary_route_tent_damage"] = bool(proof) and proof["snapshot"]["tent_damaged"] and proof["snapshot"]["event_counts"].get("tent_damage", 0) > 0
    checks["ground_cooling_data_is_two"] = json.loads((ROOT / "game/data/rules.json").read_text())["equipment_effects"]["ground_cooling"] == 2
    assertions = json.loads((REPORT / "checks.json").read_text())["checks"]
    lodging_checks = [entry for entry in assertions if entry["name"].startswith("run3_")]
    required = {
        f"run3_{mode}_{action}_tent{tent}_mat{mat}_public_cooling"
        for mode in ["real", "light", "off"] for action in ["rest", "sleep"]
        for tent in [0, 1] for mat in [0, 1]
    }
    required.add("run3_tentless_sleep_file_save_resumes_exact_cooling")
    checks["lodging_and_balance_assertions_pass"] = required <= {entry["name"] for entry in lodging_checks} and all(entry["passed"] for entry in lodging_checks)
    return {"checks": checks, "standard_policy_returns": counts, "k2_minimum_returns": targets, "seeds_per_mode": 30, "passed": all(checks.values())}

if __name__ == "__main__":
    sys.exit(main())
