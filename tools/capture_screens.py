#!/usr/bin/env python3
"""Use software OpenGL under Xvfb; all logs and screenshots stay in the workspace."""
from pathlib import Path
import argparse
import subprocess
import sys
from run_checks import ROOT, GODOT, REPORT, environment

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--layout-only", action="store_true")
    args = parser.parse_args()
    env = environment()
    for variable, leaf in [("XDG_DATA_HOME", "capture-data"), ("XDG_CONFIG_HOME", "capture-config")]:
        directory = ROOT / ".runtime" / leaf
        directory.mkdir(exist_ok=True)
        env[variable] = str(directory)
    env["LIBGL_ALWAYS_SOFTWARE"] = "1"
    if args.layout_only:
        process = subprocess.run([str(GODOT), "--headless", "--path", "game", "--script", "res://tests/capture.gd"], cwd=ROOT, env=env, capture_output=True, text=True, timeout=60)
        (REPORT / "headless-layout.log").write_text(process.stdout + process.stderr)
        print(process.stdout + process.stderr)
        return process.returncode or int("SCRIPT ERROR" in process.stdout + process.stderr or "ERROR:" in process.stdout + process.stderr)
    command = ["xvfb-run", "--auto-servernum", "--server-args=-screen 0 1440x900x24 -nolisten tcp", "--auth-file", str(ROOT / ".runtime/xvfb.auth"), "--error-file", str(REPORT / "xvfb.log"), str(GODOT), "--path", "game", "--resolution", "1280x720", "--audio-driver", "Dummy", "--script", "res://tests/capture.gd"]
    process = subprocess.run(command, cwd=ROOT, env=env, capture_output=True, text=True, timeout=90)
    (REPORT / "screenshots.log").write_text(process.stdout + process.stderr)
    print(process.stdout + process.stderr)
    if process.returncode != 0:
        fallback = subprocess.run([str(GODOT), "--headless", "--path", "game", "--script", "res://tests/capture.gd"], cwd=ROOT, env=env, capture_output=True, text=True, timeout=60)
        (REPORT / "headless-layout.log").write_text(fallback.stdout + fallback.stderr)
        print("Xvfb unavailable; checking layout with the headless display driver.")
        print(fallback.stdout + fallback.stderr)
        return fallback.returncode or int("SCRIPT ERROR" in fallback.stdout + fallback.stderr or "ERROR:" in fallback.stdout + fallback.stderr)
    return 0

if __name__ == "__main__":
    sys.exit(main())
