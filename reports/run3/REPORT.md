# Run 3 completion report

Recorded: 2026-11-16 (UTC)

The Run 3 lodging/mat ruling is implemented, non-camp lodging and tent damage
are reachable on every stock route, and the fixed standard-policy K2 targets
are met: **real 2/30, light 8/30, gauge-off 7/30** summit-and-return. Fuji stays
at **28/30** in all modes; Hotaka stays at **22/21/21** (real/light/off).
Windows, Web and source packages have been rebuilt and their hashes verified.

`python3 tools/run_checks.py` exits **0**: **1,350 Godot assertions passed,
0 failed**, followed by **24/24 Run 3 validation checks**. Artifact validation
passes **15/15** checks. This completes the requested local implementation and
packaging work. Full SPEC acceptance still requires current-build Windows,
browser and rendered visual verification; those limits are detailed below.

## Lodging, ground cooling and mats

- `rules.json` now ships `equipment_effects.ground_cooling = 2`, per hour.
  It applies during rest or lodging outside a tent. Clothing first reduces
  weather cooling, to a minimum of zero, so a jacket cannot cancel ground loss.
- Lodging at a camp or designated flat node works without a tent. The existing
  eight-hour duration, one-meal requirement, completion recovery and
  acclimatization remain. Non-flat nodes and partial route positions still
  reject lodging with an explanation.
- A mat cancels all ground cooling during rest/lodging. During tentless lodging
  it also halves the remaining weather cooling. A tent prevents both weather
  and ground cooling during rest/lodging, with or without a mat. Mode scaling
  and the existing light-mode floor/minimum apply after combining losses.
- Tentless lodging now actually passes `shelter = false` into each simulated
  hour, including after an interrupted save/resume. Tent damage requires a
  carried tent, a non-camp site, nighttime, and wind/blizzard; sleeping without
  a tent cannot damage an absent tent.
- The action label now says 宿泊. Its hint, availability reason and hourly log
  describe tentless lodging accurately. The equipment description and SPEC
  were updated, and the font subset rebuilt. Japanese review evidence is in
  [TEXT_REVIEW.md](TEXT_REVIEW.md).

For example, in real mode, wind with no jacket causes 6 weather points/hour.
Tentless lodging without a mat loses **8/hour** (6 weather + 2 ground); with a
mat it loses **3/hour** (ground canceled, weather halved). Over eight hours from
100 temperature, the tested final values are **36 and 76**. Sheltered lodging
finishes at **100** in either mat condition. Tests cover all three modes and
every tent/mat combination for both rest and lodging.

| Mountain | Existing flat site | Data change | Reason |
|---|---|---|---|
| Fuji | `seventh`, 七合目, 2700 m | `flat: false → true`; `camp: false` retained | An existing intermediate hut node between trailhead and the higher camps; permits a flat lodging site without adding a node. |
| Hotaka | `karasawa`, 涸沢, 2300 m | `camp: true → false`; `flat: true` retained | The middle node, before the exposed rocky ascent toward the hut and summit. |
| K2 | `camp2`, キャンプ2, 6400 m | `camp: true → false`; `flat: true` retained | The middle node, before the extreme section and the B4 camps; reachable before the summit push. |

Hotaka and K2 originally marked every intermediate node as a camp. Implementing
the explicit “non-camp flat site” instruction therefore requires reclassifying
one existing camp on each of those routes. These are **game-data camp flags**;
node names, elevations, connections and node counts remain unchanged. K2's
Camp 2 name is retained. Both the classification and its reason are recorded in
the revised SPEC. At those sites, rescue without a radio is also unavailable
under the existing camp-only rescue rule; the recommended kits retain a radio.

The old artificial tent-damage fixture was replaced with a stock-node fixture.
Separate public-action runs use the default kit, untouched weather/RNG/statuses,
and seeds **0–29** in gauge-off mode. They approach using the unchanged standard
policy, rest at the flat site until 19:00, then lodge once. Fuji reached lodging
in **29/30** runs and damaged a tent in **3**; Hotaka **29/30**, **5** damage;
K2 **21/30**, **7** damage. First recorded damage proofs are seeds **10, 3, 0**
respectively. These are an event-reachability policy, separate from the balance
policy. Full traces and snapshots: [lodging-reachability.json](lodging-reachability.json).
No route or weather fixture was substituted in these 90 runs.

## K2 data changes

All balance changes are JSON data. Movement-cost, risk, forecast, sickness,
injury and mode formulas are unchanged. The complete machine-readable data
comparison is [data-changes.json](data-changes.json), with original inputs and
hashes in [baseline-inputs/](baseline-inputs/).

| K2 weather weight | Run 2 | Run 3 |
|---|---:|---:|
| Clear | 8 | 10 |
| Cloudy | 12 | 30 |
| Snow | 15 | 20 |
| Wind | 30 | 25 |
| Blizzard | 35 | 15 |
| Thunder | 0 | 0 |

Weights still total 100. Wind/blizzard remain more frequent than clear, and K2
retains more blizzard than the other mountains. Weather persistence is unchanged.

| K2 segment | Ascent hours, before → after | Descent hours, before → after |
|---|---|---|
| Base → advance base | 4 → 3 | 3 → 2 |
| Advance base → Camp 1 | 4 → 3 | 3 → 2 |
| Camp 1 → Camp 2 | 4 → 3 | 3 → 2 |
| Camp 2 → Camp 3 | 5 → 4 | 4 → 3 |
| Camp 3 → Camp 4 | 4 → 3 | 3 → 2 |
| Camp 4 → summit | 6 → 4 | 5 → 3 |
| **Total** | **27 → 20** | **21 → 14** |

Difficulty, danger, hazards, elevations, seven-day deadline and acclimatization
gains retain their previous values. The revised route still requires recovery,
acclimatization and descent planning; base travel alone totals 34 hours.

| Recommended K2 inventory/effect | Run 2 | Run 3 |
|---|---:|---:|
| Oxygen bottles | 2 | 1 |
| Meals | 8 | 12 |
| Water, L | 2 | 1 |
| Rainwear | 1, inherited default | 0, explicit override |
| Snacks | 2, inherited default | 0, explicit override |
| Stove | 0 | 0 |
| Initial total weight, kg | 22.0 | 18.2 |
| **Global oxygen hours per bottle** | **8** | **16** |

The final kit retains one each of tent, sleeping bag, mat, jacket, headlamp,
crampons, ice axe, rope, first aid and radio. Equipment weights, the 15/22 kg
guide/cap, oxygen SpO2 bonus **8**, sickness recovery **5/hour**, and movement
multiplier **0.5** are unchanged. The stock K2 kit still carries **16 oxygen
hours** overall, at lower weight. The global bottle-duration change also applies
to player-selected oxygen on Fuji/Hotaka; their default kits carry none.

The extra meals support the standard policy's acclimatization sleeps. Shorter
travel and reduced severe-weather weights reduce the exhaustion exposure seen
in baseline logs. Less carried oxygen reduces weight penalties while keeping
the previous total oxygen supply. **One liter of water is still insufficient
for seven days** under the existing hourly-ration rule; the shortage and hunger
penalties remain active. The recommendation is a tested starting point, not a
claim that every resource lasts until return.

## Fixed-policy before/after results

The baseline was measured before implementation and reproduces Run 2's standard
counts. The exact `autoplayer.gd` is unchanged; its SHA-256 is
`d3322075a86de26baef035f0af0504367de0bcd1a10b247729c68434f9c53429`.
Every comparison uses default preparation, seeds **0–29**, the standard policy,
and only public actions/toggles after departure. No seed, policy, hidden weather
or mid-run status was optimized. `tools/run_checks.py` explicitly checks the
policy hash, exact seed sets, standard-only counts and Fuji/Hotaka tolerance.

| Mountain | Mode | Before summit + return /30 | After /30 | Required |
|---|---|---:|---:|---|
| Fuji | Real | 28 | 28 | Within ±10 |
| Fuji | Light | 28 | 28 | Within ±10 |
| Fuji | Off | 28 | 28 | Within ±10 |
| Hotaka | Real | 22 | 22 | Within ±10 |
| Hotaka | Light | 21 | 21 | Within ±10 |
| Hotaka | Off | 21 | 21 | Within ±10 |
| K2 | Real | 0 | **2** | ≥1, met |
| K2 | Light | 0 | **8** | ≥3, met |
| K2 | Off | 0 | **7** | ≥5, met |

Evidence: [balance-before.json](balance-before.json),
[balance-after.json](balance-after.json), [run3-validation.json](run3-validation.json).
Both standalone 270-run measurements agree with the final full-matrix counts.

There were three reasoned data configurations, with no seed/policy search:

| Configuration | Real /30 | Light /30 | Off /30 |
|---|---:|---:|---:|
| New lodging/sites, final weather/times/food, 2 × 8-hour bottles, 21.7 kg | 1 | 5 | 4 |
| Same, 2 × 12-hour bottles, 21.7 kg | 1 | 5 | 4 |
| **Shipped: 1 × 16-hour bottle, 18.2 kg** | **2** | **8** | **7** |

The first two configurations are preserved as `balance-trial1.json` and
`balance-trial2.json` with logs. The extra oxygen duration alone did not improve
their return counts. The final adjustment addressed carrying weight and stopped
once targets were met. Intermediate 12-hour bottle data is **not shipped**.

Concrete default-kit standard successes, also replayed from both exported PCKs:

| Mode | Seed | Summit absolute hour | Return absolute hour | Elapsed hours | Actions/toggles |
|---|---:|---:|---:|---:|---:|
| Real | 1 | 108 | 165 | 161 | 104 |
| Light | 2 | 96 | 133 | 129 | 35 |
| Off | 2 | 99 | 142 | 138 | 37 |

Snapshots and actions are in `k2-real-return-proof.json`,
`k2-light-return-proof.json` and `k2-off-return-proof.json`.
The previous special gauge-off seed-153 preparation is no longer needed as the
acceptance proof. **2/30 real returns remains very difficult**; these deterministic
samples meet the requested thresholds and do not measure human-player win rates.

## Checks and SPEC §11.2 matrix

The full autoplay matrix contains **1,080** runs: 3 mountains × 3 modes ×
4 policies × 30 seeds. Standard, early retreat, reckless and waiting policies
all terminate. Across this matrix: **165 summit returns, 312 retreat returns,
313 rescues and 290 lost**; logs contain **184 minor and 93 major injuries**.
Waiting and reckless runs are reachability cases and do not estimate ordinary
success rates. [autoplay.json](autoplay.json) records each initial inventory,
seed, actions, events, ending and cause.

The checks include the stock flat sites; night/day/camp/tentless damage gates;
tent/mat/rest/sleep cooling in every mode; exact eight-hour/one-meal behavior;
and file save/resume during tentless lodging with identical final cooling/RNG.
Run 1 save migration and the inherited action/event/forecast/injury/UI tests
continue to pass. All game JSON and Python tooling parse, reviewed copy matches
the shipped data, and `git diff --check` passes.

| SPEC §11.2 criterion | Run 3 status | Evidence and limits |
|---|---|---|
| Hotaka/K2 playable; route/weather data match §8 | Met locally | Revised SPEC and JSON agree; all modes terminate, K2 default-kit return thresholds pass, Fuji/Hotaka counts unchanged. |
| All ten §9 events with their conditions/effects | Met locally | Existing event tests plus actual stock-route overnight tent-damage proofs on all three mountains; no substituted flat-node fixture is required. |
| Minor/major injuries and all four endings reachable | Met locally | Full matrix observes both injury types and all endings; controlled recovery/restriction checks pass. |
| Distinct backgrounds, weather particles, result evaluations | Implemented; rendered acceptance pending | Three textures/title load from each PCK; 24 geometry captures have zero layout failures. Display startup failed, so appearance/animation/readability is not visually certified. |
| Windows, Web and source delivered with hashes | Met locally | Both release exports exit 0; ZIP CRCs, PE format, data/source equality, packed-resource probes and all manifest hashes pass. Publication was not performed. |

The inherited actual-browser condition in §11.1 is **not re-certified for Run 3**.
The reviewer-passed [Web gate](../web-verify.md) concerns Run 1 only.

Pinned engine: **Godot 4.7.2.stable.official.ed1daf0bf**, invoked at the instructed
absolute path. Editor import logs four denied socket/listener errors, classified
and retained as environment errors. Compilation, headless launch and runtime
tests have no script/runtime errors. Each release exporter likewise logs four
listener errors, with zero other export/script errors. Full commands and logs:
[check-commands.json](check-commands.json), [automated-checks.log](automated-checks.log),
[builds.json](builds.json), `export-windows.log`, `export-web.log`.

## Rebuilt delivery

| Archive | Bytes | MiB |
|---|---:|---:|
| [SUMMIT-LOG-windows.zip](../../build/SUMMIT-LOG-windows.zip) | 42,466,585 | 40.50 |
| [SUMMIT-LOG-web.zip](../../build/SUMMIT-LOG-web.zip) | 14,606,162 | 13.93 |
| [SUMMIT-LOG-source.zip](../../build/SUMMIT-LOG-source.zip) | 1,543,269 | 1.47 |

Windows entry: `build/windows/SUMMIT-LOG.exe` (**109,268,480 bytes**), with
`SUMMIT-LOG.pck` (**4,603,612 bytes**). Web entry: `build/web/index.html`, with
`index.pck` (**4,603,612 bytes**) and `index.wasm` (**39,514,754 bytes**).
Uncompressed directories total **114,017,627 bytes** Windows and
**44,580,761 bytes** Web. Both contain the current replaceable data and licenses.
The source archive contains **92** members, including the original policy/data
inputs required by the Run 3 checks. This report and full evidence are delivered
separately in `reports/run3/`.

[build/SHA256SUMS.txt](../../build/SHA256SUMS.txt) covers the three archives and
all current platform payloads. [source-manifest.json](source-manifest.json)
records source sizes/hashes. [artifact-validation.json](artifact-validation.json)
records **15/15** successful checks, including exact shipped/source JSON equality.

A Linux headless Godot runner loads **each exported PCK**, checks title and all
three backgrounds/sites, replays default-kit K2 return in **all three modes**,
and verifies the new tentless cooling rule in a separately labeled controlled
fixture. A Linux release-template probe also verifies sibling JSON replacement
without rebuilding code. These probes verify packaged resources/simulation;
they do **not** execute the Windows binary or the browser Web engine.

## Remaining acceptance work

- **Windows execution:** run the current ZIP on the target Windows PC.
- **Real-browser/IndexedDB regression:** the Run 3 offline Chromium attempt
  aborts before page startup with `shutdown: Operation not permitted`, exit **-6**.
  No game assets were served. Current-build startup, reload/continue, Web data
  overrides and storage-denial behavior remain unverified. See
  [browser-check.json](browser-check.json) and [chromium.log](chromium.log).
- **Rendered inspection:** Xvfb/real-display capture failed; the fallback produced
  24 headless geometry records and **0 layout failures**, with no rendered PNGs.
  See [screenshots.json](screenshots.json), `screenshots.log`, `xvfb.log` and
  `headless-layout.log`. Actual background readability and particle animation
  still need inspection.
- **Human balance/duration:** K2 is still punishing, especially real mode.
  Human strategy and the approximate 30/40/60-minute play targets remain unmeasured.
  No artificial waits or autoplay policy changes were introduced to claim them.

All requested changes, build outputs, caches, test state, review records and
temporary files were written inside this workspace. The pre-existing Run 2
implementation, reports/logs, `docs/LEDGER.md`, and concurrently appearing
reviewer captures were preserved. No new mountain, screen, system, payment,
external publication or external transmission was introduced.
