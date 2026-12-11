# FR-904 performance benchmark

Measurement harness for the PRD's performance floor: **60fps in field scenes with the full HUD**
and **battle transitions under 2 seconds**. Before this existed the repo had zero instrumentation,
so both numbers were assertions rather than evidence.

This harness measures. It does not optimize, and it does not fail a build on a slow number.

Use the [`FR-904 reference-hardware runbook`](fr-904-runbook.md) for the rendered, three-run
acceptance procedure. The related comprehension gate is executed with the
[`Phase 1.5 playtest packet`](playtest-packet.md).

## Running it

```bash
GODOT_BIN=~/.local/bin/godot bash scripts/benchmark_performance.sh
GODOT_BIN=~/.local/bin/godot bash scripts/benchmark_performance.sh -o reports/fr904.json

# Gate T-9 populated-grid battle (headless regression signal)
GODOT_BIN=~/.local/bin/godot bash scripts/benchmark_performance.sh \
  --scenario populated-grid --display-mode headless -o reports/fr904-grid-headless.json

# Gate T-9 populated-grid battle (rendered; requires an available display)
DISPLAY=:0 GODOT_BIN=~/.local/bin/godot bash scripts/benchmark_performance.sh \
  --scenario populated-grid --display-mode rendered -o reports/fr904-grid-rendered.json

# #282 F2 populated field: 100 synthesized hostiles, idle field, then an ambient session with
# all 100 admitted and one round of enemy decisions timed (headless regression signal)
GODOT_BIN=~/.local/bin/godot bash scripts/benchmark_performance.sh \
  --scenario populated_field --display-mode headless --raw-samples \
  -o reports/fr904-field100-headless.json
# `--decision-target 5` shortens the decision window for a smoke run; the default is one
# decision per admitted hostile (100).
# `--attribute-listeners` adds `session.listeners`: self time per synchronous combat-event
# listener during the decision window. Its proxies cost time, so compare only attributed runs.
# Enemy turns are paced over frames as in play (#175); `--turn-budget-ms 0` resolves each enemy
# phase inside the ally's call, as before 2026-12-06. `--phase-capture-dir DIR` saves frames of
# the first paced enemy phase with the bar's state.
```

Or invoke the harness directly:

```bash
godot --headless --path . --script res://tools/performance_benchmark.gd
```

## What it measures

| Group | Contents |
|---|---|
| `frame_time_ms` | p50 / p95 / p99 of `Performance.TIME_PROCESS` |
| `monitors` | `RENDER_TOTAL_DRAW_CALLS_IN_FRAME`, `OBJECT_NODE_COUNT` (same percentiles) |
| `setup_phase` | Battle setup duration plus p50 / p95 / p99 for the battle-event-to-settle-gate setup window |
| `measurement.settle_gate` | Settle method, target/actual discard duration, and discarded frame count |
| `spans.travel_transition` | Six ordered spans from `GameFlow.travel` to first interactive frame |
| `spans.battle_entry` | Battle event → the field HUD shell visible and accepting input |
| `town_npc_spawner` | Idle sprite count, per-sprite per-frame work, whether viewport culling exists |
| `scene_baseline` | Authored node/Sprite2D counts for the target scene |
| `environment` | OS, CPU, renderer, Godot build — runs are only comparable within one environment |
| `session` (populated field only) | In-session frame window with every hostile admitted, admission timings, and the enemy AI decision distribution against the D9 2 ms line |
| `scenario` (populated scenarios) | Scenario identity, counts, fixtures, placement, and `acceptance_evidence: false` |

Percentiles rather than a mean: a mean hides the stutter a player actually notices. The p95/p99
tail is the number that matters.

## Reproducibility

- The populated-grid scenario first discards a fixed **2,000 ms after the battle HUD becomes
  interactive**. This time-based settle gate is consistent across different headless/rendered
  frame rates and does not select samples by whether they satisfy the frame-time floor.
- **120 warmup frames** are then discarded, preserving the original shader/pipeline warm-up.
- **600 measured samples**, one `TIME_PROCESS` reading per `process_frame`.
- Target scene fixed at `world/starting_town.tscn`.
- `--scenario populated-grid` instead targets the production battle screen with three existing
  party members, the existing two-enemy `dorthkor-vanguard` composition, an 8×4 grid, the
  charge-time scheduler, and a deterministic charged-tile rendering fixture on all 32 tiles.
- `--scenario populated_field` targets `world/test_room.tscn` through GameFlow with three party
  members and 100 synthesized `Hostile` instances (the D9 presence budget) placed row-major on
  every other open cell outside the party's alert radius, registered through
  `FieldMap.register_hostile`. Its `frame_time_ms` is the idle field with no session; its
  `session` block is the same field after the production alert path opened an ambient session
  and admitted all 100. See the 2026-10-03 section below.
- Report carries `schema_version` so downstream diffing can detect format changes.

Two runs are comparable only when `environment` matches. Comparing a laptop on battery to CI
tells you nothing.

## ⚠ What these numbers do NOT prove

**Headless CI cannot validate the 60fps requirement.** Read this before quoting a frame time
at anyone.

In headless mode the renderer does no real work — `draw_calls` reads **0**, and the reported
frame time reflects script and node processing only, not GPU cost, shader complexity, overdraw,
or texture bandwidth. A headless frame time therefore has no defensible relationship to what a
player sees.

What headless runs are good for:
- **Regression detection.** A p95 that doubles between commits is a real signal worth chasing.
- **Verifying the instrumentation itself** still works.
- **Transition spans**, which are dominated by loading and node construction rather than
  rasterization, so they carry more meaning headlessly than frame time does.

Validating the actual 60fps floor requires a real display on the reference machine. Until that
run happens, FR-904 is **instrumented but not satisfied**, and should be reported that way.

## Baseline as of 2026-08-04

First recorded baseline, headless, `gl_compatibility`, Intel i5-13400F / 16 threads:

| Measurement | Run 1 | Run 2 | Against target |
|---|---|---|---|
| Frame time p50 | 0.126 ms | 0.228 ms | — |
| Frame time p95 / p99 | 31.301 ms | 48.166 ms | over the 16.67 ms budget, but **headless — not authoritative** |
| Travel request → first interactive frame | 88.9 ms | 119.8 ms | well under 2 s ✓ |
| Battle event → HUD interactive | 31.4 ms | 31.7 ms | well under 2 s ✓ |
| Node count p50 | 637 | 637 | authored scene declares 269 |
| Draw calls | 0 | 0 | headless; confirms the caveat above |

Run 1 travel span breakdown: request → loading visible 1.8 ms, → resource ready 53.7 ms,
→ scene attached 1.8 ms, → NPC population complete 29.2 ms, → first interactive frame 2.4 ms.

### ⚠ Run-to-run variance is large — treat single runs with suspicion

Two consecutive runs on the same machine, same commit, produced a **54% swing in frame-time p95**
(31.3 → 48.2 ms) and a **35% swing in travel time** (88.9 → 119.8 ms).

A follow-up three-run set on the same commit confirmed and widened the picture:

| Metric | Run A | Run B | Run C | Verdict |
|---|---|---|---|---|
| frame time p95/p99 | 30.1 | 35.7 | 29.5 ms | unstable (~20%) |
| travel → first interactive frame | 86.8 | 100.3 | 86.0 ms | unstable (~16%) |
| battle event → HUD interactive | 30.0 | **61.6** | 30.3 ms | **unstable — 2× outlier** |
| node count p50 | 637 | 637 | 637 | stable |
| draw calls | 0 | 0 | 0 | stable |

`battle_entry` was initially believed stable on a two-run sample; the three-run set disproves that
— it doubled on one run. **Do not treat any single timing run as a baseline.** Only `node_count`
and `draw_calls` have so far been reproducible.

So the current sampling is not yet tight enough to call a single run a "baseline" for the noisy
metrics. Before treating any frame-time or travel regression as real:

1. Run at least 3 times and compare medians, not one run against one run.
2. Expect roughly ±50% noise on frame-time p95 headless until this is investigated.
3. Trust `battle_entry` and `node_count` more — they were reproducible.

Likely contributors: p95/p99 collapsing to the same value suggests the tail is a handful of
outlier frames (probably load-related), so a single stall dominates the statistic. Raising the
sample count or reporting a trimmed tail would firm this up. Recorded as a known limitation
rather than silently averaged away.

### ⚠ Godot headless teardown aborts intermittently — affects CI wiring

Any `godot --headless --script` invocation in this project exits with **134 (SIGABRT, core
dumped)** roughly 20–30% of the time, during engine shutdown *after* the script has completed
and printed its output. This was reproduced with a three-line script that only prints and quits,
so it is **not** caused by this harness, by `quest_audit.gd`, or by any Wave 1 change — it is
pre-existing Godot 4.7.1 behaviour here, related to the "N resources still in use at exit" and
"ObjectDB instances were leaked" warnings the engine already emits.

Consequence: **do not gate CI on the raw exit code of a tool script.** A passing run and an
aborted-at-teardown run are indistinguishable by exit status. `scripts/benchmark_performance.sh`
already guards against this by judging success on whether a well-formed JSON report was produced
rather than on Godot's exit code. Anything else wired into CI needs the same treatment, or CI
will fail spuriously about a quarter of the time.

### Observations worth acting on later

- **The <2s transition targets are met with large headroom** (89 ms and 31 ms). This part of
  FR-904 looks genuinely healthy.
- **Runtime node count is 637 against 269 authored** — NPC spawning more than doubles the scene.
  Any future node-count budget must be stated in runtime terms.
- **`world/town_npc_spawner.gd` reports `viewport_culling_present: false`** with 30 idle sprites,
  each taking a `sin()` plus a position and rotation write every frame. This is the suspected hot
  path. It was deliberately **not** modified — the point of this harness is to measure it first.
  Decide with a real-hardware number, not this headless one.
- Resource-ready is the largest travel span (53.7 ms of 88.9 ms), so if transition time ever
  becomes a problem, that is where to look.

## 2026-08-16 — populated-grid battle — provisional — WSLg/WSL2, NOT reference-hardware acceptance evidence

This section records scenario-engineering measurements only. It does **not** establish Gate T-9
or FR-904 acceptance. The runbook still requires three valid rendered runs on declared reference
hardware with a real display, and the acceptance floor remains a three-run median of run-level
`frame_time_ms.p95` values at or below **16.67 ms**.

The scenario opens the production battle screen after all four deployment states, deploys Vex
plus two existing recruit candidates, loads the existing `dorthkor-vanguard` encounter (two
enemies), installs the production `GridBattlefieldModel` and charge-time scheduler, and renders a
deterministic benchmark fixture of 32 charged tiles through the production `BattleInterface`.
Every valid headless report confirms the grid model, CT scheduler, battle HUD, CT timeline, and
32/32 charged tiles were active. The fixture measures rendering load; it does not add encounter
balance data or claim that production encounter-authored tile-charge state exists.

Reports and failed rendered-attempt logs are under
`reports/fr904-provisional/2026-08-16-wslg-wsl2/`.

### Measurement-window defect and ruling

The original populated-grid window opened after only the 120-frame warm-up. At the scenario's
uncapped headless and WSLg frame rates, that did not reliably outlast the coarse
`Performance.TIME_PROCESS` monitor's setup carryover. Setup frames therefore dominated the tail:
the three rendered run-level p95 values were near 161 ms even though the planner-run attribution
profile's repeated, settled full-UI window measured **6.859 ms p95**. Its initial-versus-settled
delta attributed **139.867 ms** to setup carryover.

The planner-approved ruling is that the FR-904 frame-time floor measures steady-state play. The
populated-grid harness now opens its 600-sample frame window only after HUD interactivity, a fixed
2,000 ms discard, and the existing 120-frame warm-up. It also records the discarded phase so no
cost is hidden:

- `setup_phase.duration_ms` keeps the battle event → HUD interactive setup duration.
- `setup_phase.frame_time_ms.{p50,p95,p99,sample_count}` summarizes the separate setup window from
  the battle event through the settle gate.
- `measurement.settle_gate` records `method: "fixed_post_setup_warmup"`, the target and actual
  duration, the start point, and discarded frame count.
- Existing fields were not renamed or reused for setup data; `frame_time_ms` remains the FR-904
  play-window metric and now samples after the explicit settle point.

| Mode / metric | Run 1 | Run 2 | Run 3 | Median | FR-904 floor |
|---|---:|---:|---:|---:|---:|
| Headless **pre-settle-gate window** frame p50 (ms) | 0.117 | 0.145 | 0.135 | 0.135 | record only |
| **Headless pre-settle-gate window frame p95 (ms)** | 44.468 | 47.766 | 44.992 | **44.992** | ≤16.67 ms, but headless is non-authoritative |
| Headless pre-settle-gate window frame p99 (ms) | 44.468 | 47.766 | 44.992 | 44.992 | record only |
| Headless pre-settle-gate battle event → HUD interactive (ms) | 99.577 | 104.219 | 102.297 | 102.297 | <2000 ms transition target |
| Headless pre-settle-gate draw calls p50 | 0 | 0 | 0 | 0 | expected in headless mode |
| Headless pre-settle-gate node count p50 | 374 | 374 | 374 | 374 | record only |
| WSLg rendered **pre-settle-gate window** frame p50 (ms) | 77.506 | 55.702 | 50.943 | 55.702 | record only |
| **WSLg rendered pre-settle-gate window frame p95 (ms)** | **161.169** | **159.993** | **169.197** | **161.169 (~161.2)** | **≤16.67 ms** |
| WSLg rendered pre-settle-gate window frame p99 (ms) | 161.169 | 159.993 | 169.197 | 161.169 | record only |
| WSLg pre-settle-gate battle event → HUD interactive (ms) | 328.392 | 330.299 | 352.031 | 330.299 | <2000 ms transition target |
| WSLg pre-settle-gate draw calls p50 / p95 / p99 | 323 / 323 / 323 | 323 / 323 / 323 | 323 / 323 / 323 | 323 / 323 / 323 | >0 for rendered evidence |
| WSLg pre-settle-gate node count p50 / p95 / p99 | 374 / 376 / 376 | 374 / 376 / 376 | 374 / 376 / 376 | 374 / 376 / 376 | record only |
| Headless **settled steady-state** frame p50 (ms) | 0.104 | 0.130 | 0.135 | **0.130** | record only |
| **Headless settled steady-state frame p95 (ms)** | **0.114** | **0.285** | **0.165** | **0.165** | **≤16.67 ms, but headless is non-authoritative** |
| Headless settled steady-state frame p99 (ms) | 0.153 | 0.285 | 0.165 | 0.165 | record only |
| Headless settled setup duration (ms) | 121.835 | 105.128 | 105.347 | **105.347** | <2000 ms transition target |
| Headless settled setup-window p95 (ms) | 58.602 | 47.914 | 50.825 | **50.825** | reported separately; not the steady-state floor |
| Headless settled draw calls p95 | 0 | 0 | 0 | 0 | expected in headless mode |
| Headless settled node count p95 | 374 | 374 | 374 | 374 | record only |
| WSLg rendered **settled steady-state** frame p50 (ms) | 7.405 | 23.790 | 6.673 | 7.405 | record only |
| **WSLg rendered settled steady-state frame p95 (ms)** | **7.906** | **40.961** | **8.215** | **8.215** | **≤16.67 ms — provisional PASS on WSLg** |
| WSLg rendered settled steady-state frame p99 (ms) | 7.906 | 40.961 | 8.215 | 8.215 | record only |
| WSLg settled setup duration (ms) | 340.161 | 342.693 | 323.232 | 340.161 | <2000 ms transition target |
| WSLg settled setup-window p95 (ms) | 159.204 | 169.509 | 160.836 | 160.836 | reported separately; not the steady-state floor |

The WSLg settled runs (planner-run, `wslg-settled/run-1.json` through `run-3.json`) put the
**median settled rendered p95 at 8.215 ms — under the 16.67 ms floor even on WSLg's virtual-GPU
path**. Run 2 is a visible outlier (p95 40.96 ms; ambient WSL2 contention) that the median-of-three
rule absorbs; it is retained unedited. This remains provisional: the FR-904 acceptance verdict
still requires the reference-hardware run per `fr-904-runbook.md`, but the provisional direction
reversed once setup carryover was excluded — the earlier 161 ms figure was the measurement window,
not the renderer.

All six pre-settle-gate benchmark JSON reports and all three new settled headless reports are well
formed with `status: "ok"`. The new reports are
`headless-settled/run-1.json` through `run-3.json`; each records 600 steady-state samples after the
2,000 ms settle discard and 120 warm-up frames, plus the separate setup-phase fields. Every report
confirms 3 allies, 2 enemies, 32/32 charged tiles, the grid battlefield, charge-time scheduler,
battle HUD, and CT timeline. The original three
`*.failure.log` files remain beside the rendered JSON reports because they document this worker's
inability to open WSLg; they are not measurements and were not substituted for the planner's
successful runs.

The rendered reports do contain the metrics that appeared as null to the planner. Their nested
schema paths are `monitors.draw_calls.{p50,p95,p99}` and
`spans.battle_entry.battle_event_to_hud_interactive`, so no report-writer schema change was
needed.

### Headless attribution profile

The committed headless profile is
`reports/fr904-provisional/2026-08-16-wslg-wsl2/headless/profile.json`. It uses 600 samples and
120 warm-up frames in each of six windows: full UI before and after the experiment, then the tile
stage, CT timeline, remaining HUD, and whole `BattleInterface` hidden one at a time. This is a
controlled visibility ablation, not an optimization. Its p95 deltas are directional and are not
additive.

| Attribution bucket | `TIME_PROCESS` p95 window (ms) | Attributed p95 (ms) | Frame-interval p95 (ms) | Finding |
|---|---:|---:|---:|---|
| **Pre-sample setup carryover** | initial full 47.579 → settled full 0.651 | **46.928** | 7.010 initial; 6.993 settled | **Top measured cost** |
| Charged-tile stage | stage hidden: 0.132 | 0.519 | 7.002 | Small settled-state delta |
| CT timeline | timeline hidden: 0.314 | 0.337 | 7.011 | Small settled-state delta |
| Other battle HUD | unit/weather/forecast/cursor/action hotbar/soul gauge hidden: 0.761 | 0.000 | 6.989 | No positive p95 delta in this run |
| Engine/background floor | whole interface hidden: 0.187 | 0.187 residual | 7.004 | Sub-millisecond `TIME_PROCESS` floor |

The top cost in the headless profile is therefore the initial battle/HUD setup sample retained in
the coarse `Performance.TIME_PROCESS` signal: the same fully visible populated grid falls from
47.579 ms p95 in the initial window to 0.651 ms in the repeated settled window. The independent
wall-clock frame-interval p95 stays near 7 ms across every window, while settled baseline physics
and navigation p95 are 0.039 ms and 0.016 ms respectively. No battle actor `Sprite2D` or
`AnimatedSprite2D` nodes exist in this scenario, so there is no actor-sprite bucket to time.

The planner subsequently ran the same attribution profile rendered. Its repeated fully visible
settled baseline measured **6.859 ms p95**, while the initial full window carried a 139.867 ms
setup delta. That confirms the rendered tail has the same window defect. This remains one
provisional WSLg/WSL2 profiling run, not the required three-run reference-hardware acceptance set;
do not infer a budget change or Gate T-9 decision from it.

## 2026-10-03 — populated field, 100 hostiles — provisional — WSL2 headless, NOT reference-hardware acceptance evidence

First measurement for #282 (F2, the D9 scale budget). `tools/populated_field_benchmark.gd` on
`world/test_room.tscn`: three party members, 100 synthesized bog-wights plus the two authored
hostiles, Intel i5-13400F / 16 threads, Godot 4.7.1, headless `gl_compatibility`. Draw calls
read 0, so nothing here says anything about rendering cost.

Three runs at each of three points: before any change, after fix 1, and after fix 2 (both
below). All nine reports have `status: ok` and no errors.

| Measurement (ms) | Before: run 1 / 2 / 3 | After fix 1 | After fix 2 | D9 line |
|---|---|---|---|---|
| Idle field frame, p50 | 0.342 / 0.341 / 0.282 | 0.344 / 0.403 / 0.449 | 0.436 / 0.364 / 0.482 | — |
| In-session frame, p50 (ally turn pending) | 0.381 / 0.332 / 0.350 | 0.321 / 0.432 / 0.306 | 0.425 / 0.404 / 0.412 | — |
| First alert to visible battle HUD | 450 / 489 / 451 | 418 / 451 / 419 | 479 / 468 / 483 | — |
| Admission, mean per hostile | 68.7 / 68.9 / 67.4 | 64.1 / 70.2 / 67.0 | 70.7 / 70.1 / 69.0 | — |
| Admission, all 100 | 6801 / 6823 / 6676 | 6346 / 6951 / 6636 | 6997 / 6937 / 6836 | — |
| Enemy decision, mean | 3486 / 3556 / 3422 | 2596 / 2651 / 2602 | **137 / 138 / 140** | **2** |
| Enemy decision, p50 | 2344 / 2434 / 2292 | 1409 / 1559 / 1449 | 126 / 127 / 131 | — |
| Enemy decision, p95 | 13195 / 13181 / 13050 | 12452 / 12416 / 12793 | 178 / 172 / 168 | — |
| Enemy decision, max | 18345 / 18339 / 17950 | 17358 / 17480 / 16799 | 409 / 364 / 385 | — |
| Decision window, 104 decisions | 360,635 (run 1) | — | 15,913 / 16,105 / 16,291 | — |
| Ally turn with no enemy decision, mean | 577 (run 1) | 203 / 220 / 201 | 223 / 224 / 231 | — |

Node count was 866 on the idle field and 1087 in session (before runs).

### What the numbers say

1. **Presence is cheap.** 100 idle hostiles cost under half a millisecond of process time per
   frame. The D9 "presence budget" holds on this machine, headless.
2. **A round is still not playable.** The D9 line is a 2 ms mean per enemy decision. Before
   this slice the mean was about 3,500 ms and a round of 100 decisions took six minutes. After
   both fixes it is about 138 ms and a round takes 16 s: 25 times faster, and still about 70
   times over the line.
3. **Admission is slow too.** About 67 ms per hostile, 6.3 to 7.0 s to admit 100.

### Fix 1: no snapshot copy for class resources that ignore it

`CombatController._emit_event()` broadcasts every resolved action to every combatant's class
resource (Seam v2), handing each a deep copy of the event payload. The payload carries the full
snapshot, which on this field includes 4,900 tile dictionaries. Enemies carry a
`NullClassResource`, whose `on_any_action` does nothing, so 100 of those copies were made and
thrown away per resolved action. The loop now skips null resources. No observer that reads the
broadcast is affected.

A scratch probe (not committed; same field, 100 admitted, no HUD attached) timed the pieces:

| Piece | Before | After |
|---|---|---|
| `_emit_event(action_resolved)` | 838 ms | 28 to 31 ms |
| `_emit_event` of a non-resolving event | 15 ms | 13 to 14 ms |
| `snapshot()` | 21 ms | 17 ms |
| of which `_tile_snapshots()` (4,900 tiles) | 15 ms | 14 ms |
| deep copy of one snapshot | 9 ms | 8 ms |
| `reachable_positions()` for one enemy (22 cells returned) | 32 ms | 29 ms |
| `_best_enemy_position()` | 30 ms | 28 ms |
| `Battle.admit()` x 99 | 7910 ms | 7102 to 7244 ms |

### Fix 2: path searches stop at the move budget

`--attribute-listeners` (added in this slice; see "Running it") showed the listeners were
not the problem: they took 7 s of a 266 s decision window. Temporary timers in the
controller's enemy loop (not committed) put 96% of each decision in `_best_enemy_position()`:
2,573 ms mean of 2,677 ms.

`GridBattlefieldModel.reachable_positions()` runs one `_deterministic_path()` search per cell
in the move box (up to 80 cells). That search is a Dijkstra in GDScript that re-sorts its
whole frontier on every pop and had no stopping rule other than reaching the destination. For
a cell nothing can reach (walled in by the enemy's own side, which is what a crowd around the
party looks like) it flooded the entire connected grid, 4,900 cells. Decisions got slower as
enemies converged: 284 ms for the first, 3,597 ms mean once the party was surrounded.

`reachable_positions()` now passes a cap to the search. A step costs `ceil(move_ct_cost * w)`
CT and at most `sqrt(2) * w` search cost for the same weight, so any path whose search cost
exceeds `budget * sqrt(2) / move_ct_cost` also exceeds the CT budget, and the cell would have
been rejected anyway. Below the cap the search order, path and tie-breaks are unchanged.
`path_query()`, `move()` and `move_query()` are uncapped, as before.
`test_capped_reachable_positions_match_the_uncapped_brute_force` checks the capped answer
against the uncapped one for five budgets on a field with elevation, a cliff-walled pocket
and a ring of enemies with one gap.

### Where the remaining 138 ms goes

One attributed run after fix 2 (proxy overhead included, so its 135 ms mean is not directly
comparable): 15.7 s decision window, 130 events, 125 `turn_resolved`.

| Listener (self time) | Calls | Total ms | Mean ms per call |
|---|---|---|---|
| `combat_event` -> `battle_interface.gd.consume_event` | 130 | 4,690 | 36.1 |
| `turn_resolved` -> `battle.gd._refresh` | 125 | 2,043 | 16.3 |
| `combat_event` -> `battle_hud.gd.consume_event` | 130 | 1,867 | 14.4 |
| `event_emitted` -> `battle.gd._on_combat_event` | 130 | 52 | 0.4 |
| style tracker + combat audio | 260 | 4 | under 0.1 |
| **Listeners total** | | **8,657** | |
| Controller and scheduler (the rest of the window) | | about 7,000 | about 68 per decision |

The listeners are now about 55% of the window. Measured earlier, inside the controller:
`snapshot()` is about 14 ms per event (most of it 4,900 tile dictionaries), and one
`reachable_positions()` call for an enemy with open ground around it about 30 ms.

Next targets, largest first:

1. `BattleInterface.consume_event` (36 ms per event) and the battle screen's `_refresh`
   (16 ms per turn): presentation work redone per event for 100 enemies.
2. `snapshot()` rebuilding every tile on every event.
3. Admission, about 70 ms per hostile. Not looked at.
4. The batching, off-screen skipping and per-tick budget that #282 names. None is built.

The benchmark's decision timer folds silent forced passes into the next decision, so the
p95 and max rows can include more than one enemy's work.

## 2026-10-04 — populated field, HUD listeners — provisional — WSL2 headless, NOT reference-hardware acceptance evidence

Same machine, scenario and caveats as 2026-10-03. Baseline is one attributed run of
`feat/f2-populated-field-benchmark` with the combat-presentation work (#432) merged in, so
the spell and motion code is the version that will ship. "After" is three plain runs plus
one attributed run. All reports have `status: ok`.

| Measurement (ms) | Baseline | After: run 1 / 2 / 3 | D9 line |
|---|---|---|---|
| Enemy decision, mean | 132 | **86 / 85 / 87** | **2** |
| Enemy decision, p50 | 121 | 79 / 78 / 80 | — |
| Enemy decision, p95 | 172 | 114 / 111 / 114 | — |
| Decision window, 104 decisions | 13,037 (last turn only) | 9,749 / 9,680 / 9,904 (whole window) | — |
| Idle field frame, p50 | — | 0.37 / 0.44 / 0.39 | — |

| Listener, self time per call (ms) | Baseline | After |
|---|---|---|
| `battle_interface.gd.consume_event` | 35.7 | 9.0 |
| `battle.gd._refresh` | 15.9 | 6.6 |
| `battle_hud.gd.consume_event` | 14.0 | 2.6 |

Temporary timers (not committed) split the 36 ms: the stage region 27 ms (10 copying 4,900
tiles, 13 in the field overlay, which copied them again, 4 reading actors and movement), the
CT timeline 7.4 ms, everything else under 0.3 ms. `_refresh` was 11 ms in
`Battle.available_actions()`.

What changed:

1. **Tiles are held by reference.** The stage region and the field overlay deep-copied every
   tile dictionary on every event. Each controller snapshot builds fresh tile dictionaries
   and no presentation code writes to them, so both now keep the snapshot's own; anything
   that hands a tile out (`_tile_at()`, `tile_at()`, `tile_hovered`) still returns a copy.
2. **The stage looks tiles up by cell.** `_refresh_hover()` ran on every event and scanned
   all 4,900 tiles for the hovered cell. A cell index is now built on first lookup after a
   snapshot, and not at all when nothing is hovered.
3. **`BattleHUD` leaves `tiles` out of its snapshot copy.** It never reads the board.
4. **The CT timeline reuses its markers** instead of freeing and rebuilding one label per
   combatant (103 here) on every event. 7.4 ms to under 0.1.
5. **`CombatActionCatalog` keeps its loaded action Resources.** Nothing held a reference, so
   the ResourceLoader cache dropped them and every `all()`, `player_actions()` and `by_id()`
   call re-read all 59 files from disk: 8.6 of the 11 ms. Callers still get deep copies;
   `by_id()` now copies one action instead of all of them.

Still about 43 times over the D9 line. The listeners are now about 18 ms of an 86 ms
decision. What is left, largest first: the controller and scheduler (about 68 ms per
decision, including `snapshot()` rebuilding every tile), the field overlay's own per-event
work (about 5 ms), and admission. Batching, off-screen skipping and the per-tick budget are
still not built.

### Later on 2026-10-04 — the tile payload is built once

Three plain runs plus one attributed run on top of the HUD-listener changes above, all
`status: ok`.

| Measurement (ms) | After HUD listeners | Tile cache only | Tile cache + observer copies |
|---|---|---|---|
| Enemy decision, mean | 85–87 | 70.5–73.2 | **49.1–50.8** |
| Enemy decision, p95 | 111–114 | 94–100 | 73–81 |
| Decision window, 104 decisions | 9,680–9,904 | 7,996–8,312 | 5,644–5,827 |

1. **`CombatController._tile_snapshots()` keeps its result.** It rebuilt one dictionary per
   cell (4,900) for every snapshot, and a snapshot goes out with every event. It now returns
   the same read-only array until the terrain array, the encounter, or the data of a live
   `TileState` changes; checking costs one `to_dict()` per live `TileState`, not per cell.
   Because the array is read-only, a consumer that tries to write to it gets an error instead
   of corrupting every later event. The stage region and field overlay skip their tile pass
   when the same array arrives again.
2. **Seam v2 observers share the tiles.** Every resolved action handed each non-null class
   resource a deep copy of the payload, snapshot tiles included: three party members, three
   4,900-cell copies per action. `_observer_payload()` still deep-copies everything else and
   passes the read-only tile array as is. No class resource reads tiles.

`test_tile_snapshot_is_shared_until_a_tile_changes` covers the cache and the observer copy.
Still about 25 times over the D9 line.

### Later on 2026-10-04 — one path walk per enemy, not one per cell

Three plain runs plus one attributed run, all `status: ok`.

| Measurement (ms) | Tile cache | One walk |
|---|---|---|
| Enemy decision, mean | 49.1–50.8 | **25.5–26.7** |
| Enemy decision, p95 | 73–81 | 27.7–28.8 |
| Decision window, 104 decisions | 5,644–5,827 | 3,174–3,370 |

Temporary timers (not committed) put `_best_enemy_position()` at 21.8 ms of a 49 ms decision.
`reachable_positions()` still ran one capped Dijkstra walk per cell in the move box, up to 80
of them. It now runs the walk once from the actor's cell to the cap and reads every cell's
path from it. The walk settles cells in the same order a per-cell walk does (that walk only
stops earlier), so each cell keeps the same path, the same CT cost and the same tie-breaks.
`_deterministic_path()` is the same walk with a stop cell. 21.8 ms to 1.3 ms.
`test_capped_reachable_positions_match_the_uncapped_brute_force` now also checks, cell by
cell, that the shared walk's path equals a per-cell walk's path.

Where a 26 ms decision goes now (timers, approximate): listeners about 15 ms per event
(`BattleInterface` 5.8, the battle screen's `_refresh` 5.9 per turn, `BattleHUD` 2.6),
`snapshot()` about 5.5 ms (turn order 2.8, enemy rows 1.8), Seam v2 observer copies 2.8 ms.
Still about 13 times over the D9 line. Most of what is left is presentation redone for every
enemy event. That is the batching #282 names, and it changes what the player sees during an
enemy phase, so it needs a design call first.

### Later on 2026-10-04 — the dock and HUD render once per frame

| Measurement (ms) | One walk | Once per frame |
|---|---|---|
| Enemy decision, mean | 25.5–26.7 | **20.2–20.9** |
| Ally turn with no enemy decision, mean | 70.5–81.7 | 32.2–34.2 |
| Decision window, 104 decisions | 3,174–3,370 | 2,339–2,417 |

The controller resolves a whole enemy phase inside one frame, so nothing is drawn between
its events. The battle screen's dock (`_refresh`, 5.9 ms) and `BattleHUD` (snapshot copy and
render, 2.6 ms) ran for every event anyway. Both now queue one deferred refresh, which runs
before the frame draws. The decision window no longer contains that work. It runs **once in
the frame after the phase**, roughly 8 ms by the per-call timings above, instead of once per
event. `BattleHUD` still folds weaknesses and check math per event, reading the newest
snapshot by reference. The rendered `screenshot_battle_screen` capture is pixel-identical to
the one before this change.

What is left per decision is mostly `BattleInterface.consume_event` (about 6 ms): the stage
and field overlay, whose per-event work starts move and hit animations from that event's
positions. Coalescing that needs a decision on how a 100-enemy phase should look.

### Later on 2026-10-04 — the stage and field overlay stop copying the roster

Three plain runs plus one attributed run, all `status: ok`.

| Measurement (ms) | Once per frame | Actor rows by reference |
|---|---|---|
| Enemy decision, mean | 20.2–20.9 | **15.2–17.5** |
| Enemy decision, p95 | — | 18.9–27.1 |
| Ally turn with no enemy decision, mean | 32.2–34.2 | 25.7–28.8 |
| `battle_interface.gd.consume_event`, self per call | 6.6 | 1.4 |

Temporary timers (not committed) put the 6.6 ms almost entirely in reading actors: the
stage region's `_read_actors()` 2.7 ms, the field overlay's actor pass about 3 ms (a deep
copy of all 103 rows, `_bind_field_actors()` 0.9, `_sync_actors()` 0.6). Starting move and
hit animations was not the cost: 3 of 137 events started one, and D9 already snaps an enemy
whose turn begins more than one screen away.

1. **Actor rows are held by reference.** `_actor_snapshots()` builds fresh rows for every
   snapshot and neither the stage region nor the overlay writes to them, so both keep the
   snapshot's own rows instead of deep-copying 103 of them per event.
2. **The overlay binds field nodes when the roster changes.** `_bind_field_actors()` walked
   every hostile and party node on every event. It now runs when the ordered list of actor
   ids differs from the last one bound, which is admission and exit; `bind_field()` resets it.
   `test_hostile_admitted_mid_session_is_bound_by_the_first_snapshot_listing_it` covers a
   hostile that joins after the first snapshot.

The rendered `screenshot_battle_screen` capture is pixel-identical to the one before this
change. Synchronous listeners are now under 2 ms of a 16 ms decision; the rest is the
controller, `snapshot()` and the Seam v2 observer copies. Still about 8 times over the D9 line.

### Later on 2026-10-04 — actor and turn-order rows are read-only and shared

Three plain runs plus one attributed run, all `status: ok`.

| Measurement (ms) | Actor rows by reference | Read-only rows |
|---|---|---|
| Enemy decision, mean | 15.2–17.5 | **10.1–12.0** |
| Enemy decision, p95 | 18.9–27.1 | 11.9–14.0 |
| Ally turn with no enemy decision, mean | 25.7–28.8 | 21.3–26.3 |

Temporary timers (not committed) split a 13 ms enemy decision: `snapshot()` 5.5 ms (turn
order 2.6, enemy rows 1.7, the tile cache check 0.5), the Seam v2 observer copies about
3.7 ms, listeners 1.3, `_best_enemy_position()` 1.2.

1. **`allies`, `enemies` and `turn_order` are read-only.** `snapshot()` freezes each row and
   its nested containers as it builds them, the same contract the tile array has. Every
   nested value is already a fresh copy (`_actor_snapshots()` duplicates actor state; every
   class resource's `snapshot()` builds a new dictionary), so the actors' live state stays
   writable. `duplicate()` still hands a consumer a writable copy.
2. **Observers share every read-only snapshot array.** `_observer_payload()` used to share
   only the tiles; it now shares any read-only array in the snapshot and deep-copies the
   rest. Three party observers no longer copy 100 enemy rows and 100 turn-order rows each.
3. **Turn-order rows are copied shallowly.** Both schedulers build fresh flat entries for
   every `round_overview()` / `peek_order()` call.

`test_actor_and_turn_order_rows_are_read_only_copies_shared_with_observers` covers the rows,
the live actor state, and the observer payload. Two presentation fixtures that edited a
snapshot to fake a state now edit a `duplicate(true)` copy. A whole-tree run turned up no
production write into a snapshot row. The rendered `screenshot_battle_screen` capture is
pixel-identical. Still about 5 times over the D9 line.

### Later on 2026-10-04 — admission checks A1 with a short projection first

D9 calls 100 hostiles a presence budget and sets the design target at 30 or fewer in one
session. The harness gains `--session-size N`: all 100 stay on the field and only N are
admitted at the start; chain alerts admit the rest the way they would in play. Without
`--decision-target`, the target is one decision per admitted hostile.

Three runs per row, all `status: ok`:

| Measurement (ms) | Before | After |
|---|---|---|
| Admission per hostile, mean (100 admitted) | 62.6 | **1.19–1.22** |
| Admission per hostile, p95 (100 admitted) | 190 | 1.7–1.9 |
| Admitting 99 hostiles, total | 6,202 | 118–121 |
| Enemy decision, mean (30 admitted, chain alerts reach 94–95) | 84.5–88.1 | **10.1–11.2** |
| Worst decision (30 admitted) | ~2,700 (one chain-alert hop) | 102–103 |
| Enemy decision, mean (100 admitted) | 10.1–12.0 | 9.5–10.9 |

With 30 admitted, the first chain-alert hop pulled 64 more hostiles into the session inside
one decision. Each admission ran `_party_acts_before()` (invariant A1), which asked the
scheduler for a projection of `(allies + enemies + 2) * 4` turns, about 400 here, and read
only until the first ally or the newcomer. That was 30 ms per admission and grew with the
session: one hop froze the field for 2.7 s.

`_party_acts_before()` now peeks 8 turns and doubles the depth only while neither the
newcomer nor a living ally has appeared, up to the same maximum. The projection is
deterministic, so a short peek is a prefix of a long one and every answer is unchanged.
`test_party_acts_before_matches_the_full_depth_projection` compares it with the full-depth
projection on both schedulers across speeds and delays;
`test_party_acts_before_deepens_until_the_answer_or_the_full_depth` uses a scripted order to
put the answer at depths 5 to 200, which real fixtures do not reach.

The remaining worst case at 30 admitted (about 100 ms) is the same hop admitting 64 hostiles
in one decision, now about 1 ms each.

## 2026-10-15 — populated field, 100 hostiles — provisional — WSL2 headless, NOT reference-hardware acceptance evidence

`--scenario populated_field --display-mode headless`, 104 enemy decisions per run, three runs
per column, all `status: ok`. "No-decision turn" is an ally turn that triggers no enemy
decision (`zero_decision_turn_ms`).

| Measurement (ms) | Before | Fixes 1+2 | Fixes 1+2+3 |
|---|---|---|---|
| Enemy decision, mean | 10.73–11.26 | 8.68–8.70 | **7.05–7.11** |
| Enemy decision, p50 | ~8.2 | ~6.0 | 5.93–6.04 |
| Enemy decision, p95 | — | — | 8.74–8.81 |
| Worst decision | ~249 | — | 50.6–52.8 |
| No-decision turn, mean | ~518 | ~517 | **73.6–75.5** |

A temporary per-section profile of the decision window showed the observer snapshot at 4.7 s
per run, 4.3 s of it in the movement quote, against 0.3 s for enemy decisions.

### Fix 1: `peek_order()` packs its state and jumps idle ticks

`ChargeTimeScheduler.peek_order()` advanced the projection one tick at a time and copied
dictionaries per tick. It now keeps charge, speed and delay in packed arrays and jumps
straight to the next tick where someone reaches the threshold. `PEEK_GUARD` bounds the loop.
`test_peek_order_matches_the_tick_by_tick_projection` compares it with the old tick-by-tick
projection over 40 random rosters.

### Fix 2: one frozen observer payload per action

`CombatController` built and froze the observer payload once per listener. It now builds it
once per action and hands every observer the same read-only copy; `_freeze` skips containers
that are already read-only. `test_combat_controller.gd` asserts that the payload is shared and frozen.

### Fix 3: one path search per movement quote

`_movement_snapshot()` quoted every reachable cell with its own uncapped `path_query()`.
`GridBattlefieldModel.begin_path_memo(actor, ct_budget)` now runs one search from the actor's
cell, capped at the move budget, and `path_query()` answers every cell it settled from that
tree. Other cells, queries from other origins, and queries after `end_path_memo()` search as
before. The search settles cells in the order each per-destination search would, so every
path and cost is unchanged.
`test_path_memo_answers_exactly_what_per_destination_searches_do` compares the two on a
budget that settles only part of the grid.

An uncapped memo search made things worse: it flooded all 4,900 cells per snapshot (mean
about 25 ms, no-decision turns about 2,160 ms). Capping it at the budget fixed that.
