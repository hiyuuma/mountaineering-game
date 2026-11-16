# SUMMIT LOG

A turn-based mountaineering simulation in Godot 4.7.2 / GDScript. Choose Mount Fuji,
Hotaka, or K2, prepare equipment within 22 kg, and manage the climb and return.
Reaching the summit starts descent; success is recorded at the trailhead.

Implementation evidence and outstanding acceptance items are recorded in
[reports/run3/REPORT.md](reports/run3/REPORT.md). The prior Web startup and IndexedDB
save/reload/continue check passed the reviewer gate in [reports/web-verify.md](reports/web-verify.md).
Current browser and rendered-screen verification have their own results in the report.

## Run and verify

Open `game/project.godot` with the pinned binary:

```bash
/home/hatch/.local/opt/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 --path game
python3 tools/run_checks.py
python3 tools/capture_screens.py
python3 tools/extract_copy.py --verify
python3 tools/build.py
python3 tools/verify_artifacts.py
python3 tools/browser_check.py
```

Commands run locally and keep caches, test saves, and temporary files in `.runtime/`.
Checks and logs go to `reports/run3/`. Installed export templates are required.
`tools/capture_screens.py --layout-only` checks geometry without a graphical display;
headless geometry records are not screenshots. The optional Chromium probe uses
anonymous CDP pipes and locally fulfilled assets, with external requests blocked.
Neither building nor testing publishes the game.

## Playing

Set the gauge mode at the title, select a mountain, and adjust the initial kit.
Rest, eat, and check forecast and risk before moving. Lodging takes eight hours,
uses one meal, heals minor injuries and knee pain, and improves acclimatization
above 3000 m. A major injury forces a return or rescue. Movement interruptions
leave an edge position, from which an ascent returns to its starting node and a
descent continues downwards. Risks are recalculated every hour of a longer move.

Lodging is allowed at camps and designated flat nodes with or without a tent.
The non-camp flat sites are Fuji's Seventh Station, Hotaka's Karasawa, and K2's
Camp 2. A tent protects rest and lodging from weather and ground cooling. Outside
a tent, rest/lodging loses another 2 temperature points per hour to the ground;
a mat cancels that ground loss and halves weather cooling during tentless lodging.
Wind or blizzard during a night outside a camp can damage a carried tent.

Oxygen can be toggled without spending time; while enabled it is consumed during
every hourly action, including rest and sleep. A bottle supplies sixteen hours.
Use the stock of remaining hours when planning a longer segment. Terrain events
and their effects appear in the log and a recent-event notice. The next segment's
risk also includes any active avalanche warning. There is no audio in v1.

Autosaves occur on departure, daily at 04:00, and at the summit. Returning to the
title restores the latest checkpoint, so intervening actions are not saved.
Native saves use `user://expedition.json`; browser saves use IndexedDB.
The existing `MountaineeringPrototype` storage directory is retained to load old
Run 1 saves. Event fields are added when those saves are loaded. Only summit and
return writes a mountain record; rescue and lost outcomes do not.

## Data and source

- `game/data/rules.json`: status, action, risk, equipment, event, and mode numbers.
- `game/data/mountains/`: each route, weather weights, recommendations, initial kit,
  deadline, and background path. SPEC supplies qualitative weather tendencies;
  chosen numeric weights and initial kits are documented in the report.
- `game/data/equipment.json` and `strings.ja.json`: equipment and Japanese copy.
- `game/scripts/expedition.gd`: hourly simulation, independent of the UI.
- `game/scripts/storage.gd`: native/Web JSON saves and visible failure messages.
- `game/assets/backgrounds/`: the three supplied mountain paintings.
- `game/tests/`: rule fixtures, public-action autoplay, UI checks, and layout captures.

Native exports read sibling `data/` files. Web exports request the complete sibling
bundle from their own page directory and fall back to packaged data. Numeric edits
therefore do not require recompiling code. After changing Japanese text, review
it with yomiyasu, update the reviewed text inventory, and rebuild the font subset
with `python3 tools/build_font.py`. The latter uses installed fontTools and Noto.

## Delivery

- `build/SUMMIT-LOG-windows.zip`: executable, PCK, replaceable data, and licenses.
  Extract the entire archive before running `SUMMIT-LOG.exe`.
- `build/SUMMIT-LOG-web.zip`: serve through HTTP(S). WebGL 2 and WebAssembly are
  required. Threads and COOP/COEP headers are not required by this export.
- `build/SUMMIT-LOG-source.zip`: project, data, assets, tools, design documents,
  and the saved/reviewed inputs required to reproduce checks.

SHA-256 hashes are in `build/SHA256SUMS.txt`; sizes and export commands are in
`reports/run3/builds.json`. `python3 tools/build.py --package-only` refreshes data,
archives, and hashes after an existing export. Code or font changes require a
new export. Windows execution and final browser acceptance are separate checks.
