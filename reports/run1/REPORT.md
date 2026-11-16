# Run 1 prototype implementation report

Recorded: 2026-11-16T09:11:24+00:00

The Fuji prototype, automated checks, and Windows/Web exports are present. **This is not an accepted or complete prototype under SPEC §11.1:** actual Web startup and IndexedDB save/reload/continue could not be verified in this sandbox. The reviewer’s browser gate remains required. This is not the full game.

## Implemented scope

- Godot **4.7.2.stable.official.ed1daf0bf**, invoked through the exact binary specified in `CODEX_RUN1_PROMPT.md`. All game code is GDScript.
- Five connected screens: title, mountain selection, preparation, expedition, and results. Fuji is playable; Hotaka and K2 show their specified metadata and remain disabled as preparation targets.
- Preparation with all listed equipment, quantity controls, recommendations, consumable amounts, weight guidance, overweight confirmation, and departure blocked above 22 kg.
- Ascent, summit recording, irreversible descent, retreat, and return. A summit immediately enters descent and does **not** register success. A successful record is written only after returning to the trailhead.
- Six main actions, hourly simulation within multi-hour actions, partial-edge positions, action restrictions with reasons, oxygen toggling, food, water, equipment effects, acclimatization, and all three gauge modes. Snack, first-aid, and rescue controls support their equipment effects.
- Five status gauges plus visible acclimatization, current time/altitude/location, supplies, weather/forecast, risk factors, and recent logs. The map draws route nodes, camps, elevation lines, current position, summit status, procedural mountain layers, and weather particles.
- Predetermined hidden weather schedule, six-hour weather slots, 04:00/16:00 forecasts, specified accuracy penalties, adjacent-severity forecast errors, and mismatch logging.
- Spec-based risk calculation and slip/minor/major injury outcomes. Rescue and lost outcomes are reachable through their conditions. There is no enemy or unannounced random instant-death roll.
- JSON autosaves on departure, daily at 04:00, and at the summit; full state, logs, forecasts, hidden weather, inventory, mode, edge progress, pending actions, and RNG state are retained. Interrupted move/sleep checkpoints resume their remaining hours. Invalid/incompatible saves and write failures have visible messages.
- Native `user://` storage and Web persistence via Godot’s IndexedDB-backed filesystem. `OS.is_userfs_persistent()` supplies the unsupported-browser warning. Actual browser persistence remains unverified.
- Replaceable native sibling `data/` files; Web sibling JSON bundle loading through the engine bridge and same-page asset requests, with packaged defaults as fallback. Bundle application is staged before replacing live data.
- Reviewed Japanese copy, bundled subset Japanese font, and engine/font license notices. Title settings persist gauge mode and volume; music/effects are not included.

## Acceptance matrix

“Met locally” means implementation and the stated automated checks passed. It does not claim rendered visual inspection or Windows/browser execution.

| SPEC §11.1 criterion | Status | Evidence / limits |
|---|---|---|
| Five screens connected; preparation through return playable | Met locally | Signal-driven UI navigation and 90 seeded expeditions; [checks.json](checks.json), [autoplay.json](autoplay.json). |
| Six actions and descent phase | Met locally | Action/resource/time checks; actual summit-to-trailhead proof; retreat confirmation and result navigation. |
| Five statuses, acclimatization, restrictions, three modes | Met locally | Initial-state and delta assertions, restriction tests, mode settings and persistence. Values are in JSON. |
| Forecast accuracy/errors and risk formula | Met locally | Band/day accuracy tests, 4,000 forecast samples, adjacent-severity checks, risk-factor cases. |
| Equipment weight, penalties, departure limit | Met locally | 12.1 kg starting kit; 15 kg guide, 22 kg cap; fractional penalties; quantity buttons and confirmation/disabled departure tests. |
| Both exports **and actual browser startup/save/reload/continue** | **Not met** | Both exports pass artifact checks, but Chromium cannot start under this sandbox’s socket restrictions. IndexedDB continuation is not proven. |
| Numeric data separated and replaceable | Implemented; native verified | JSON separation, atomic bundle tests, and standalone native override probe pass. Web bundle files are shipped and loading is implemented; the actual Web loading path remains part of the unverified browser gate. |

The main screen’s required text and controls fit 1280×720 in ascent, descent, and a dense warning fixture. Geometry checks passed; no rendered screenshot was obtained.

## Builds

| Artifact | Bytes | MiB |
|---|---:|---:|
| [build/mountaineering-prototype-windows.zip](../../build/mountaineering-prototype-windows.zip) | 38,342,634 | 36.57 |
| [build/mountaineering-prototype-web.zip](../../build/mountaineering-prototype-web.zip) | 10,482,276 | 10.00 |
| [build/windows/MountaineeringPrototype.exe](../../build/windows/MountaineeringPrototype.exe) | 109,268,480 | 104.21 |
| [build/windows/MountaineeringPrototype.pck](../../build/windows/MountaineeringPrototype.pck) | 257,588 | 0.25 |
| [build/web/index.html](../../build/web/index.html) | 5,339 | 0.01 |
| [build/web/index.pck](../../build/web/index.pck) | 257,588 | 0.25 |
| [build/web/index.wasm](../../build/web/index.wasm) | 39,514,754 | 37.68 |

Uncompressed Windows directory: **109,665,317 bytes**. Uncompressed Web directory: **40,228,543 bytes**. Both archives include JSON data and license notices. Extract the whole Windows archive before launching the executable. The Web export needs an HTTP(S) origin, WebAssembly, and WebGL 2; threads are disabled.

SHA-256:

- Windows ZIP: `fdb97f71cce3938a83b866595e7a3988d3bd1c320483cc3ff18ca63502b28904`
- Web ZIP: `6000f13f827d6ebb59a78fce8ef84f4afa94638def831af14ea93bd1a2cfb801`

All file sizes/hashes and export commands are in [builds.json](builds.json); [build/SHA256SUMS.txt](../../build/SHA256SUMS.txt) covers individual artifacts. [source-manifest.json](source-manifest.json) records project source/assets.

Both exporters exited **0**. Each exporter logged four denied TCP-listener errors from the editor/runtime environment; the logs are preserved in [export-windows.log](export-windows.log) and [export-web.log](export-web.log). There were no other export/script errors, and the resulting files passed format/archive checks. These are not clean, warning-free graphical runs.

## Verification results

`python3 tools/run_checks.py`: **176 passed, 0 failed**. Both headless commands exited 0 with no script/runtime errors. See [check-commands.json](check-commands.json), [headless-launch.log](headless-launch.log), [automated-checks.log](automated-checks.log), and [checks.json](checks.json).

End-to-end automation used **30 seeds per mode, 90 expeditions total**. The player only invokes public actions; it does not rewrite status, weather, equipment, or RNG during these runs. Unit tests separately use controlled fixtures to isolate individual rules.

| Mode | Summit and return | Retreat and return | Rescue | Lost |
|---|---:|---:|---:|---:|
| real | 26 | 3 | 1 | 0 |
| light | 27 | 3 | 0 | 0 |
| off | 27 | 3 | 0 | 0 |

All 90 runs terminated. A rescue is a valid game outcome, not a failed automation run. Lost outcomes are checked separately through deadline/severe-sickness conditions.

Concrete successful run: light mode, seed 0, summit at absolute hour **20** (day 1, 20:00), phase **descent**, node 4, no success result yet. Return at absolute hour **24** (day 2, 00:00), phase **result**, node 0, result **returned**. Highest altitude: **3776 m**; elapsed game time: **20 hours**. See [summit-proof.json](summit-proof.json) and [return-proof.json](return-proof.json).

Other checks include:

- Native JSON save/load preserves field values and future seeded outcomes. Actual file round trips test checkpoints inside both an eight-hour sleep and a multi-hour move.
- Water is stored as hourly rations and converted to liters, avoiding accumulated subtraction/serialization drift. RNG seed/state are stored as strings to preserve integer precision.
- Forecast sample: **3,199 / 4,000 = 79.975%**, against the configured 80% base probability. This is a sample check, not a guarantee about any individual forecast.
- Archive CRC checks, Windows x86-64 PE identification, Web payload sizes matching HTML configuration, single-threaded Web configuration, and external Web JSON bundle presence all pass.
- A standalone **Linux release template** with an alternate test entry scene and unchanged datastore/simulation source reads sibling JSON with initial stamina changed to 73, without rebuilding simulation code. It reports `editor=false` and exits 0 without errors. This verifies the native data-loading mechanism; it is **not** a Windows execution test. The shipped rules remain stamina 100. See [artifact-validation.json](artifact-validation.json) and [native-data-override.log](native-data-override.log).
- Python tooling parses and game JSON files parse. `tools/extract_copy.py --verify` confirms all 233 reviewed Japanese text entries match the shipped data.

## Browser and screenshot gate

**Not verified:** real-browser game startup, Web data-bundle requests, IndexedDB persistence after reload, continuation, browser storage-denial behavior, and Windows execution.

- Xvfb was attempted. The sandbox rejects binding both filesystem and abstract Unix sockets, so an X display could not start. See [xvfb.log](xvfb.log) and [screenshots.log](screenshots.log).
- Chromium was attempted over anonymous CDP pipes with locally fulfilled exported assets, avoiding a listening server. It aborted before page startup because socket `shutdown` is denied. See [browser-check.json](browser-check.json) and [chromium.log](chromium.log). Playwright is not installed.
- Headless geometry capture is available instead: [screenshots.json](screenshots.json), [headless-layout.log](headless-layout.log). It records **0 layout failures**, but every capture uses the `headless` display driver and reports PNG export as unavailable. **These are layout records, not screenshots or a visual acceptance result.**

The reviewer must still launch the Web export in an actual target browser/itch.io draft-equivalent context, create a save, reload, and resume it. Repeat with blocked storage and confirm the warning and no-save play. Verify that changing a sibling JSON numeric value affects a new expedition. This run neither uploaded nor published anything.

## Interpretations and provisional parameters

No approved SPEC values were edited. The following choices are explicit so they can be reviewed:

1. **Lodging:** the action table says both “eight hours” and “until the next 04:00.” The explicit fixed eight-hour rule is implemented. Recovery/acclimatization occurs after those eight hours; a daily checkpoint inside the action retains its remaining duration.
2. **Modes:** the table’s light-mode recovery multiplier **1.2** is applied, alongside the **0.6**, floored, minimum-one positive hunger/temperature loss. The later sentence limiting mode differences to hunger/temperature conflicts with that table. Travel times, risk factors, and basic movement costs are not switched by mode.
3. **Water:** 1 L supplies 24 hourly rations. A day without enough remaining water for its remaining hours receives doubled hunger loss. There is no separate thirst gauge. The model uses the expedition’s 04:00-based 24-hour water cycle.
4. **Weather:** SPEC gives relative frequencies and persistence, but no numeric weights. Provisional weights in Fuji data are clear 50, cloudy 35, snow 5, wind 8, blizzard 1, thunder 1. Persistence parameters are in `rules.json`; they need balance review. Blizzard is restricted to the 3400 m-and-above region in this prototype’s Fuji data.
5. **Starting kit and quantity caps:** provisional data fields, not claimed as specified quantities. Initial kit is 12.1 kg with six meals, two snacks, two liters of water, and no oxygen. Recommended equipment is guidance, not a departure requirement.
6. **Interrupted movement:** an interrupted ascent returns toward its source node; an interrupted descent continues toward the lower node, preserving irreversible descent. Incapacitation ends with rescue while retaining the edge position.
7. **Shelter/mat interaction:** tents ignore weather during lodging/rest. Under those rules, a mat currently has no additional measurable protection during sheltered Fuji lodging. No unspecified indoor cold-drain rule was invented to create an effect. This needs clarification before full implementation.

## Remaining work

- Complete the real-browser/IndexedDB gate above; until then do not label the prototype accepted or complete.
- Execute the Windows archive on Windows and perform rendered visual/input checks. Check text, weather animation, dialogs, scrolling, and the 1280×720 layout in a real renderer.
- Full SPEC §9 event catalog is not implemented. The clear-weather scenery recovery exists; distinct rockfall/crevasse/avalanche events, headache/frostbite notifications, spoilage, tent damage, and descent knee pain remain later work.
- Hotaka/K2 gameplay, final art integration, official title, audio assets, finalized evaluation wording, and balance/play-duration review remain later work. The target 30-minute Fuji play duration has not been measured or established.
- The Web same-page JSON loading path and storage warning are implemented but cannot be claimed working until the browser gate passes.

The approved plan, SPEC, recon files, and existing run logs were left intact. `docs/LEDGER.md` changed concurrently during the session; this implementation did not edit or revert it. All created project files, tools, builds, reports, caches, and test state were kept in this workspace. No payments, external publication, messages to others, or online game features were added.

Japanese copy review: [TEXT_REVIEW.md](TEXT_REVIEW.md), [game-copy-reviewed.txt](game-copy-reviewed.txt), and [yomiyasu evidence](yomiyasu/). Reproduction commands and project structure: [README.md](../../README.md).
