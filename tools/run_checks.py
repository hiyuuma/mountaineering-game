#!/usr/bin/env python3
"""Run the pinned Godot locally; preserve command output and structured results."""
import json
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
GODOT = Path("/home/hatch/.local/opt/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64")
REPORT = ROOT / "reports/run1"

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
    result = subprocess.run([str(GODOT), *args], cwd=ROOT, env=environment(), capture_output=True, text=True, timeout=timeout)
    (REPORT / (name + ".log")).write_text(result.stdout + result.stderr)
    errors = [line for line in (result.stdout + result.stderr).splitlines() if "SCRIPT ERROR" in line or line.startswith("ERROR:") or line.startswith("FAIL:")]
    status = {"name": name, "command": [str(GODOT), *args], "exit_code": result.returncode, "errors": errors}
    print(f"{name}: exit={result.returncode}, errors={len(errors)}")
    for line in errors[:8]:
        print(line)
    return status

def main():
    REPORT.mkdir(parents=True, exist_ok=True)
    statuses = []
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
    return 1 if failed else 0

if __name__ == "__main__":
    sys.exit(main())
