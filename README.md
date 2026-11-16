# Mountaineering prototype

Godot 4.7.2 / GDScript. Only Mount Fuji is playable. The implementation follows
`CODEX_RUN1_PROMPT.md`, `docs/PLAN.md`, and `docs/SPEC.md`; it is a prototype.

The completion report is [reports/run1/REPORT.md](reports/run1/REPORT.md).
Actual browser startup and IndexedDB persistence still require the reviewer gate.

## Run and check

Open `game/project.godot` with the pinned binary:

```bash
/home/hatch/.local/opt/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 --path game
python3 tools/run_checks.py
python3 tools/capture_screens.py
python3 tools/build.py
python3 tools/verify_artifacts.py
```

The tools keep engine configuration, caches, test saves, and temporary files under
`.runtime/` in this workspace. The build tool uses the installed export templates.
`tools/capture_screens.py --layout-only` checks control geometry without a display.
`tools/browser_check.py` is an optional Chromium probe; it cannot start Chromium
under this session's socket restrictions. No external service is used.

## Files and tuning

- `game/data/rules.json`: status, action, risk, weather, weight, and mode values.
- `game/data/equipment.json`: weights, effects, and the provisional starting kit.
- `game/data/mountains/`: route nodes, segments, metadata, and weather weights.
- `game/data/strings.ja.json`: Japanese UI and log text, reviewed with yomiyasu.
- `game/scripts/expedition.gd`: hourly simulation, independent of the UI.
- `game/scripts/storage.gd`: shared native/Web JSON format and error handling.
- `game/tests/`: automated actions, rule checks, UI navigation, and layout probes.

Native exports load a complete `data/` directory beside the executable when it is
present, so numeric tuning does not require rebuilding executable code. The Web
export loads a complete sibling `data/` bundle from its own page directory and
uses packaged data as a fallback. The Web loading path still needs real-browser
verification. Numeric updates therefore need only replace JSON files; text
changes may require rebuilding the subset font.
After changing Japanese text, repeat the copy review and regenerate the bundled
font subset with `python3 tools/build_font.py` (requires the installed fontTools).
`python3 tools/extract_copy.py --verify` checks that shipped strings match the
reviewed text inventory.

## Playing

Choose a gauge mode in title settings, select Fuji, and prepare a kit within 22 kg.
Check weather and risk before moving. Rest and eat to preserve enough strength for
the return. Tent lodging takes eight hours. Reaching the summit begins descent;
success is recorded only at the trailhead. Retreat also requires returning there.
Oxygen can be toggled without consuming time, and is consumed each hour while on.

Autosaves occur on departure, each day at 04:00, and at the summit. Returning to
the title restores the latest checkpoint, so actions since then are not retained.
Native saves use `user://expedition.json`; Web saves depend on IndexedDB support.

## Builds

`build/mountaineering-prototype-windows.zip` contains the Windows x86-64 executable,
PCK, replaceable JSON data, and license notices. Extract the full archive before
running it. `build/mountaineering-prototype-web.zip` contains the Web export;
serve it through HTTP(S). The single-threaded export requires WebGL 2 and
WebAssembly. `build/SHA256SUMS.txt` and `reports/run1/builds.json` record hashes.

No publication, payment integration, external communications, enemies, or online
features are included. The other mountains, full event catalog, final artwork,
audio, and balance/play-duration review remain later work.
