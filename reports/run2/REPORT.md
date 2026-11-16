# Run 2 implementation report

Recorded: 2026-11-16T10:06:06.279733+00:00

The three mountains, event rules, artwork, SUMMIT LOG title, expanded checks,
and Windows/Web/source packages are present. **This is not full acceptance under
SPEC §11.2.** Tent damage has no eligible non-camp lodging site in the specified
routes, and the mat ruling leaves ground-cooling magnitude and tentless lodging
undefined. Their rule functions are implemented and tested with explicit
fixtures, but those parts are not operationally complete in normal play. No
missing rule was silently added. A clarification was requested during the run;
no answer was available when this report was written.

K2 summit-and-return is proven with one legal preparation in gauge-off mode.
The default K2 preparation did not return successfully in the 30 standard seeds
per mode. Real/light K2 success and the desired interactive play lengths remain
unproven. This report distinguishes those limits from passing automated checks.

## Implemented scope

- Enabled Fuji, Hotaka and K2 selection/preparation/departure. Added the exact
  SPEC §8 node elevations, ascending/descending travel times, terrain difficulty,
  hazards and deadlines. New routes and all event numbers are JSON data.
- Added all ten §9 event handlers: sudden weather, rockfall, crevasse, avalanche,
  headache, frostbite, spoilage, tent damage, scenery and knee pain. Events have
  expedition counts, dated history, log messages and a visible recent-event
  notice. Injury, knee pain and tent damage also have persistent condition labels.
- Rockfall blocks that hour's progress and removes 8 stamina; the selected move then continues. Crevasse protection
  uses the rope; without it, 15 stamina and half progress are lost. Rewinding
  follows the actual travel direction, including retreat from a partial ascent.
  Avalanche warnings persist per segment for 24 hours and raise risk to at least
  7, with the same factor displayed before moving. Snow history uses completed
  six-hour slots. Scenery obeys both its daily limit and the two-event expedition
  limit. Sleep cures minor injury/knee pain and leaves major injury/tent damage.
- Added event state to saves without dropping Run 1 compatibility. Old schema-1
  saves receive neutral optional fields on load. Event counts, active warning
  expiry, injuries, remaining actions and RNG survive JSON persistence. Kept the
  existing `MountaineeringPrototype` user directory so old native/Web saves retain
  their storage path. This is a compatibility path, not the displayed title.
- Integrated the supplied Fuji/Hotaka/K2 paintings behind each route. Images are
  darkened, route labels have opaque dark callouts and outlined text, and weather
  particles draw before labels. Replaced the old procedural snow crown and sun
  that overlapped the Fuji labels. Rain has descending streaks; snow, wind and
  blizzard particles remain animated. Label geometry is checked on all three maps.
- Applied **SUMMIT LOG** to the application/window name, title screen and exported
  Web title, with 登山シミュレーション as subtitle. Removed volume controls and
  audio placeholders. Gauge-mode settings remain. Continue is shown only for a
  valid save. Return records list all recorded mountains. Retained Run 1 result
  evaluation sentences and reviewed new Japanese text with yomiyasu.
- Corrected floating-point equipment summation so a mathematically valid 22 kg
  kit is not rejected as 22.000000000000004 kg. Precision is retained to 10^-9 kg.
  This does not change the specified weight limit or item weights.

## SPEC §11.2 acceptance matrix

“Met locally” means implementation and the stated automated/packed-resource
checks passed. It does not claim Windows execution or rendered visual acceptance.

| Criterion | Status | Evidence and limits |
|---|---|---|
| Hotaka and K2 playable; route/segment/weather data match §8 | Met locally, with balance limits | All routes/modes enter and terminate in public-action autoplay. Exact elevations, times, difficulty, hazards and deadlines are asserted. Relative weather tendencies are tested. A legal K2 return is proven in off mode; default-kit and real/light K2 success remain unproven. |
| All §9 events with the table's conditions/effects | **Not fully met** | All ten handlers have rule tests. Nine have usable stock-route conditions. Tent damage is tested on an explicitly modified flat-node fixture, because no stock node is both flat and outside a camp. No ordinary-play tent-damage occurrence is claimed. |
| Minor/major injuries and all four endings reachable | Met locally | Actual autoplay logs include 197 minor and 102 major injuries. All four endings occur; K2 return also has a separate legal-kit proof. Controlled tests additionally isolate damage, shares, recovery and repeat-danger loss. |
| Distinct mountain backgrounds, weather particles, result evaluations | Implemented; visual acceptance pending | Three real texture assets are present in both exported PCKs; UI background switching, label geometry and result text are checked. No rendered screenshot was obtained in this sandbox. |
| Windows, Web and source packaged with hashes | Met locally | Three ZIPs, individual payload hashes and source manifest; archive CRC, payload sizes, PE format, packed-resource smoke runs and source equality pass. Public release was not performed. |

The inherited §11.1 behavior remains covered: five screens, six primary actions,
descent, statuses/restrictions, modes, forecasts, weights and autosaves. The
reviewer's prior [Web gate](../web-verify.md) passed on Run 1. The **Run 2** real-browser
regression could not execute here; the prior gate does not prove this new build.

## Lodging and mat gaps

SPEC §4 permits sleep only with a tent at a camp/defined flat node. Every flat
stock node in §8 is already a camp, while non-camp summit nodes and Fuji's hut
node are not flat lodging sites. Thus the §9 non-camp tent-damage condition has
no normal-play location. Adding sites or changing the lodging restriction would
introduce a rule beyond the supplied route data.

The directive says a mat cancels ground cooling and halves the penalty for
sleeping without a tent. It supplies neither the base ground loss nor a rule
allowing tentless sleep. The implementation supports an optional numeric
`equipment_effects.ground_cooling` value, cancels that loss with a mat during
rest/sleep, and applies the data-side 0.5 multiplier to unsheltered sleep cooling.
The shipped data does **not** invent a ground-loss value, so the missing value
falls back to zero; stock sleep still requires a tent. Mat protection is proven
using isolated cooling fixtures, not claimed as a measurable advantage in the
shipped camping loop.

**Needed decision:** ground-cooling magnitude, whether tentless lodging is
allowed, and which non-camp flat sites exist. The clarification proposed 2 points
per hour of ground cooling, normal weather cooling for tentless sleep (halved by
a mat), and one optional flat site per route. That proposal was not applied.
The restriction comes from SPEC's instruction not to invent unspecified core
rules. No approved numeric SPEC value was changed, and SPEC was left intact.

## Checks and autoplay

`python3 tools/run_checks.py`: **1257 passed, 0 failed**. The pinned engine is
**Godot 4.7.2.stable.official.ed1daf0bf** at the requested absolute path.
Editor import, explicit test compilation, headless startup and the test runner
exit 0. The import logs four denied debugger-listener errors separately as
sandbox/environment errors; they are preserved, not represented as a clean
editor startup. Runtime/test logs contain no script errors. See [checks.json](checks.json),
[check-commands.json](check-commands.json) and [automated-checks.log](automated-checks.log).

Autoplay comprises **1,080** matrix runs: 3 mountains × 3 modes × 4 policies ×
30 seeds, plus **one** K2 return proof, **1,081 total**. The policies are standard
rest/eat/acclimatize decisions, early retreat, reckless travel and waiting at the
trailhead. Waiting deliberately exercises deadlines; these counts are reachability
evidence and are not success-rate estimates for ordinary players. Tests select
legal starting inventory and thereafter use public actions/toggles and visible
conditions. They do not rewrite weather, statuses, position or RNG during play.

| Mountain | Mode | Summit + return | Retreat + return | Rescue | Lost |
|---|---|---:|---:|---:|---:|
| fuji | real | 28 | 33 | 29 | 30 |
| fuji | light | 28 | 33 | 29 | 30 |
| fuji | off | 28 | 33 | 29 | 30 |
| hotaka | real | 22 | 34 | 34 | 30 |
| hotaka | light | 21 | 33 | 35 | 31 |
| hotaka | off | 21 | 34 | 35 | 30 |
| k2 | real | 0 | 31 | 54 | 35 |
| k2 | light | 0 | 30 | 57 | 33 |
| k2 | off | 1 | 30 | 54 | 36 |

All runs terminate. Standard-policy summit-return counts are 28/30 for Fuji,
22/30, 21/30 and 21/30 for Hotaka (real/light/off), and **0/30 for K2** in each mode. The extra K2 case uses seed
**153**, off mode, **21.8 kg**, three oxygen bottles, seven meals and one liter of
water, with other quantities recorded in its `initial_inventory` entry in
[autoplay.json](autoplay.json). It returns at absolute hour **163**, after **159
in-game hours** and **85 recorded actions/toggles**. Summit time is absolute hour
**106**. See [k2-return-proof.json](k2-return-proof.json). This is limited proof of
reachability, not a balanced or recommended general loadout. No real/light K2
success is claimed. The assertions explicitly test aggregate four-ending
reachability, K2 summit reachability per mode, and this separate K2 return; they
are not assertions that the default K2 kit wins in every mode.

Other coverage includes:

- 4,000-case controlled event samples: rockfall **391/4,000**, ordinary crevasse
  **186/4,000**, blizzard crevasse **594/4,000**; spoilage **108/1,000**. Samples
  are consistent with 10%, 5%, 15% and 10%, not guarantees of individual outcomes.
- Accident sample: slip **1,971**, minor **1,437**, major **592** out of 4,000,
  against 50/35/15 shares. Tests verify cost/time restrictions, sleeping cures,
  rope effects and dangerous repeat accidents separately.
- Native file save/load for all three mountains, deterministic future outcomes,
  event-state persistence, interrupted sleep/movement checkpoints, Run 1 save
  migration, invalid data rejection and explicit storage/write-failure messages.
  Simulating unavailable storage is not a browser-denial test.
- 24 headless layout captures at 1280×720, including every mountain, six weather
  fixtures and a dense event/injury warning fixture: **0 layout failures**.
  [screenshots.json](screenshots.json) contains geometry and reports the
  `headless` driver. No PNGs were produced.
- All game JSON parses, Python tooling compiles, `git diff --check` passes, and
  `tools/extract_copy.py --verify` exactly matches all 266 reviewed Japanese entries.
  Copy review and retained-candidate explanations are in [TEXT_REVIEW.md](TEXT_REVIEW.md).

## Fuji duration measurement

Measurements use the standard policy with appropriate rests and meals, among its
28 successful seeds per mode. Counts include zero-time utility actions, but do
not include modal confirmations, reading, preparation or human deliberation.

| Mode | Elapsed game hours: min / median / max | Actions: min / median / max |
|---|---|---|
| real | 27 / 29 / 36 | 10 / 10 / 18 |
| light | 20 / 25.5 / 35 | 9 / 10 / 17 |
| off | 28 / 29 / 36 | 10 / 10 / 18 |

Concrete light-mode seed 0: summit at day 1 20:00, return at day 2 00:00,
**20 elapsed game hours, 9 actions**. Reaching the summit first leaves phase
`descent` and no success result. [summit-proof.json](summit-proof.json) and
[return-proof.json](return-proof.json) preserve both ends. Full duration samples
are in [fuji-timing.json](fuji-timing.json).

**The approximately 30-minute real play target is not established.** Game hours
and action counts do not measure wall-clock player time. Nine to ten actions
in common successful runs may make that target optimistic; human playtesting is
needed. No artificial delay or approved travel-time adjustment was added.

## Builds and artifact verification

| Archive in build/ | Bytes | MiB |
|---|---:|---:|
| [SUMMIT-LOG-windows.zip](../../build/SUMMIT-LOG-windows.zip) | 42,466,568 | 40.50 |
| [SUMMIT-LOG-web.zip](../../build/SUMMIT-LOG-web.zip) | 14,606,145 | 13.93 |
| [SUMMIT-LOG-source.zip](../../build/SUMMIT-LOG-source.zip) | 1,514,048 | 1.44 |

The Windows entry is `build/windows/SUMMIT-LOG.exe` (**109,268,480 bytes**) with
`SUMMIT-LOG.pck` (**4,603,516 bytes**). The Web entry is `build/web/index.html`,
with `index.pck` (**4,603,516 bytes**) and `index.wasm` (**39,514,754 bytes**).
Uncompressed Windows directory: **114,017,326 bytes**; Web: **44,580,460 bytes**.
The source archive includes project, assets, data, tools, design documents, copy
review and regression inputs; generated binaries/caches are excluded. This
completion report and full run evidence are delivered separately in reports/run2/.

Both required headless release exports exited **0**, each with four denied
editor/debugger listener errors and **no other export/script errors**. Commands
and full logs are in [builds.json](builds.json), [export-windows.log](export-windows.log)
and [export-web.log](export-web.log).

[build/SHA256SUMS.txt](../../build/SHA256SUMS.txt) covers all current Run 2 archives
and platform payloads. [source-manifest.json](source-manifest.json) records source
members. Legacy prototype ZIPs may remain in build/; the SUMMIT-LOG archives above
are this delivery. Final artifact validation verifies every listed SHA-256,
archive CRC, source-member equality, Windows x86-64 PE format, Web HTML payload
sizes, title, single-thread configuration and replaceable JSON bundles.

A Linux Godot headless runner opens **each exported PCK** and verifies all three
paintings and the title, then completes Fuji and the legal K2 return against the
packaged simulation/data. This verifies packaged content, **not execution of the
Windows executable or the Web engine**. A separate Linux release-template probe
proves sibling JSON replacement changes stamina to 73 without changing shipped
rules/code. Evidence: [artifact-validation.json](artifact-validation.json),
[packed-windows.log](packed-windows.log), [packed-web.log](packed-web.log) and
[native-data-override.log](native-data-override.log).

## Browser, screenshots and remaining acceptance work

The Run 2 Chromium probe aborts before startup with `shutdown: Operation not
permitted`, exit -6. [browser-check.json](browser-check.json) and
[chromium.log](chromium.log) preserve the failure. Therefore **Run 2 browser startup,
IndexedDB reload/continue, external Web data requests, and denied-storage behavior
remain unverified here**. The earlier reviewer-passed gate remains valid evidence
for Run 1 only. No new browser pass is claimed.

Xvfb also cannot bind its display sockets. The real-display capture attempt fails;
[screenshots.log](screenshots.log) and [xvfb.log](xvfb.log) retain that failure.
The headless fallback checks geometry but cannot establish background appearance,
particle motion or visual readability. No screenshot from another run is presented
as a Run 2 screenshot. Windows execution also remains for the target PC/reviewer.

Remaining work is to resolve the lodging/mat decisions above, verify their
ordinary-play reachability, review K2 balance/success in real and light modes,
measure human play duration, and pass the actual Windows/browser/visual checks.
Publication and payment were not performed or added.

## Data choices and scope preservation

No approved SPEC number was edited. SPEC defines qualitative rather than numeric
weather weights. The selected weights, in clear/cloudy/snow/wind/blizzard/thunder
order, are Fuji **50/35/5/8/1/1** (unchanged), Hotaka **15/40/15/23/5/2**, K2
**8/12/15/30/35/0**. Hotaka has more cloud/snow/wind; K2 favors wind/blizzard and
has less clear weather. Existing persistence parameters remain data-side tuning.
Starting kits are provisional guidance, not mandatory gear: Fuji **12.1 kg**,
Hotaka **16.8 kg**, K2 **22.0 kg**. Recommendations never block departure.

Carried-forward Run 1 interpretations remain explicit: sleep lasts a fixed eight
hours rather than snapping to 04:00; the light-mode table's 1.2 recovery multiplier
is used; water uses hourly rations; interrupted ascent returns to its source and
interrupted descent continues downwards. No enemies, online systems, payments,
additional branch routes, unauthorized lodging sites or audio systems were introduced.

All files, build outputs, test state, generated review records and temporary work
were kept inside this workspace. The approved PLAN/SPEC, Run 1 report and Web gate
were read in full. Existing concurrent changes to docs/LEDGER.md and run2.log were
not reverted or edited by this implementation.
