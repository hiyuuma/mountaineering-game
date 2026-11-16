#!/usr/bin/env python3
"""Produce an exact, reproducible inventory of reader-facing Japanese strings."""
import argparse
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
FILES = ["strings.ja.json", "equipment.json", "mountains/catalog.json", "mountains/fuji.json", "mountains/hotaka.json", "mountains/k2.json"]

def extract():
    lines = []
    def collect(value, key):
        if isinstance(value, dict):
            for name, child in value.items():
                collect(child, key + "." + name)
        elif isinstance(value, list):
            for index, child in enumerate(value):
                collect(child, key + f"[{index}]")
        elif isinstance(value, str) and re.search("[\u3040-\u30ff\u3400-\u9fff]", value):
            lines.append(key + "\n" + value + "\n")
    for relative in FILES:
        path = ROOT / "game/data" / relative
        collect(json.loads(path.read_text()), str(path.relative_to(ROOT)))
    return "\n".join(lines)

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--verify", action="store_true")
    args = parser.parse_args()
    target = ROOT / "reports/run3/game-copy-reviewed.txt"
    if args.verify:
        assert target.read_text() == extract(), "Game strings differ from the reviewed copy"
        print("Game strings match the reviewed copy exactly.")
    else:
        target.write_text(extract())
        print(target.relative_to(ROOT))
