# Same-map combat — architecture note (F0, #280)

Status: **DECIDED 2026-09-04** (Claude, acting lead) under the ratified identity ruling 6
(`docs/game-identity.md`): *combat mode toggles on the field scene; no deployment for
ambient fights; off-screen mobs join the CT order when alerted; deployment survives only
for scripted set-pieces.* This note re-scopes #211 (battle stage presentation) and D4/#263
(`battle.gd` unification) and is the contract for F1 (#281) and F2 (#282). Items marked
**OWNER** need a ruling before the code that depends on them merges; everything else is
decided here.

Companion reading: `docs/architecture-tactical-and-navigation.md` (IsoGrid, opaque handles,
refusal taxonomy), `docs/prd-amendment-tactical-layer.md` (CT + grid, §4.5 boundaries).

## 1. What changes, in one paragraph

Today `Battle.start(encounter_id)` builds a private 7×N board from a synthetic
`TileMapLayer`, pauses the scene tree, and opens `ui/screens/battle.tscn` as a full-screen
overlay that redraws ground and units in screen space. After F1, a **combat session** runs
on the field scene's own `IsometricGround`/`Blocking` layers through the same
`GridBattlefieldModel`, `CombatController`, `TurnScheduler`, `Resolution`, and
`BattleInterface` we already have. The field scene is never paused; free movement is
disabled instead. Hostiles are real actors standing on the map; they enter the CT order
when alerted and leave it when downed. The six-region interface becomes a HUD over the
field, and region B (the stage) becomes a world-space overlay that highlights cells and
draws markers over the actors the field already draws.

## 2. Decisions

### D1. One grid: the field's `IsoGrid` wins
- `GridBattlefieldModel.build_grid(ground, blocking)` is called with the field scene's
  `IsometricGround` and `Blocking` `TileMapLayer`s. `Battle._grid_battlefield()` and
  `_encounter_grid_tile_set()` (`globals/battle.gd:200,281`) are deleted.
- Cell size is the field's 64×32 (`world/nav/blocking_tiles.tres`). `DS.TILE_W/TILE_H`
  (56×28) and `DS.iso_project()`/`iso_z()` are **retired from combat**; they may remain for
  the region-map/chargen mini-boards only. Anything that projects a combat cell goes through
  `IsoGrid.cell_to_world()` / `world_to_cell()`.
- Cover and elevation move onto the map: a `TileSet` custom-data layer `cover: bool` and
  `elevation: int` on `IsometricGround` (or a third layer `Terrain` if the ground atlas must
  stay art-only — implementer's choice, one of the two). `EncounterCatalog._FIELD_GRID_DATA`
  is deleted. Cliffs stay unsupported until an art pass exists (unchanged).
- `test_room.tscn` gains an authored `Blocking` layer. Every `GameFlow.GAMEPLAY_SCENES`
  entry must expose both layers; a scene without them cannot host combat and
  `Battle.can_fight_here()` returns false with the FR-606 refusal shape.

### D2. The field scene exposes a `FieldMap` contract
New `world/field_map.gd` (`class_name FieldMap extends Node2D`), the script on every
gameplay scene root (or a child node `FieldMap` the root registers — implementer's choice,
but one shape for all scenes):

```gdscript
func ground() -> TileMapLayer
func blocking() -> TileMapLayer
func iso_grid() -> IsoGrid                 # the SAME instance ClickMoveController uses
func combat_overlay() -> CombatOverlay     # see D6
func set_combat_mode(active: bool) -> void # disables free movement, hostile wander, travel exits
func hostiles() -> Array[Hostile]
func weather_default() -> StringName       # per-location (see D8)
func no_combat_zone() -> bool              # camp/home-base scenes: hostiles cannot alert here
```
`ClickMoveController.get_iso_grid()` and `FieldMap.iso_grid()` must return the same object;
a test asserts identity.

### D3. Chart: `Active → Battle` directly; deployment only for set-pieces
`ui/flow/game_flow.tscn`:
- `Active —enter_battle→ Battle` (was `→ DeploymentSlate`).
- New `Active —enter_set_piece→ DeploymentSlate → … → DeploymentPlace —accept_slate→ Battle`
  (existing chain, new entry event). `configure_placement()` receives the field's
  battlefield model and places allies on authored set-piece cells.
- `Battle —battle_end→ Active` unchanged.
- `_on_battle_entered()` no longer sets `get_tree().paused = true`. It calls
  `field.set_combat_mode(true)`, pushes the music context, and grows the field HUD's bar
  (`FieldHUD.enter_combat(field)`; owner 2026-11-01, "one bar, both modes"). The
  standalone shell `ui/screens/battle.tscn` opens only for a fight with no field (tools
  and tests). `_on_battle_exited()` mirrors it with `exit_combat()`.
  `Paused` (the pause menu) keeps pausing the tree as today; pausing from `Battle` is
  allowed and returns to `Battle`.
  **Amended 2026-11-19 (#649):** the region map opens only from the pause menu, so a journey
  runs with the chart in `Paused`. `Paused —enter_battle→ Battle` (guard
  `can_fight_here and not editor_open and not resume_to_battle`) lets a failed avoid open its
  fight, and `Paused —travel→ Loading` (guard `not editor_open and not resume_to_battle`) lets
  arrival or CANCEL load the scene. Leaving `Paused` closes the menu stack and unpauses the
  tree. A fight paused under the menu (`resume_to_battle`) refuses every journey call
  (`GameFlow.journey_refusal()`), so the paused session is never replaced.
- Guards, not ifs: `enter_battle` carries an `ExpressionGuard` on `can_fight_here`
  (mirrored by GameFlow the way `rep_<faction>` is).

### D4. `Hostile` replaces `Enemy`
New `actors/hostile/hostile.gd` (`class_name Hostile extends CharacterBody2D`), scene
`hostile.tscn`. `actors/enemy/` is deleted after F1 (no compatibility shim).

```gdscript
@export var unit_id: StringName          # EncounterCatalog/UnitDefinition id
@export var group_id: StringName         # ledger + defeated-flag key (today's encounter_id)
@export var alert_radius: float = 320.0  # PROVISIONAL number, DeepSeek sweeps it in F2
@export var chain_radius: float = 192.0  # PROVISIONAL: alerted hostiles alert neighbours within this
enum State { IDLE, ALERTED, IN_COMBAT, DOWNED }
var combat_id: StringName                # FR-802 stable id, assigned at scene ready
var cell: Vector2i                       # authoritative map cell, synced to IsoGrid occupancy
func battle_actor() -> BattleActor       # built once via EncounterCatalog.make_actor(unit_id)
```
Alert sources, all of which raise `alerted(hostile)` on the `Battle` autoload:
1. any party member enters `alert_radius` (Area2D, physics layer for party only);
2. the hostile takes damage or is targeted by a hostile-facing action;
3. a hostile already `IN_COMBAT` within `chain_radius` (propagation is one hop per CT round,
   not instantaneous, so a 100-mob field does not all join on turn 1 — see F2).
`IDLE` hostiles are not in the scheduler and do not tick per frame; they may run a cheap
wander/patrol on a timer. `DOWNED` hostiles stay on the map as corpses (lootable via F4)
and set nothing in `GameState` until the group resolves (D7).

### D5. `Battle` becomes session-based; `CombatController.admit()` is the new seam
`globals/battle.gd` public API after F1:

```gdscript
func can_fight_here() -> Dictionary                      # FR-606 shape
func start_session(field: FieldMap, first: Hostile) -> void
func admit(hostile: Hostile) -> void                     # idempotent
func start_set_piece(field: FieldMap, encounter_id: StringName) -> void  # deployment path
var session_active: bool
signal session_ended(result: BattleResult)
```
`start(encounter_id)` is removed. `CombatController` gains:

```gdscript
func admit(actor: BattleActor, cell: Vector2i, side: StringName) -> Dictionary  # FR-606 shape on refusal
func release(combat_id: StringName) -> void                                      # downed/fled actors leave the order
```
`admit()` inserts the actor into the `TurnScheduler` at `current_ct + rules.admission_delay`
(new `CombatRules` field, PROVISIONAL default 40 on the 100-CT scale) so a newly alerted mob
never acts before the party's next turn. `start(ally_group, enemy_group, encounter_id)`
stays as the set-piece path and is implemented as `start` + N `admit`s so there is one
insertion code path. Allies are admitted from `GameState.party` at session start using the
existing `PartyMember → BattleActor` conversion, which becomes a named
`BattleActor.from_party_member()` (D4 of the old plan; do it now).

`tile_states` become lazy: `tile_state_at(cell)` creates on first touch; no full-map
allocation. `Weather` is configured from `field.weather_default()`.

### D6. Region B becomes `CombatOverlay`, a world-space node
`ui/hud/regions/stage/battle_stage_region.gd` stops drawing ground and units. Its
`tile_selected / tile_hovered / pointer_pressed / pointer_cleared` signals and the
`Dictionary` tile payload are kept verbatim (the `BattleInterface` contract is frozen).
Rendering moves to `world/combat_overlay.gd` (`class_name CombatOverlay extends Node2D`),
a child of every gameplay scene that draws: reachable/threatened cell tints
(`DS.charge_tint` for element charge, existing tokens for move range), the active-actor
ring, target reticle, facing chevron, and floating numbers. It is a pure `CombatEvent`
consumer via `BattleInterface.consume_event()` forwarding, exactly like the other regions
(`prd-amendment-tactical-layer.md` §4.5 holds: `CombatEvent` is the only combat input to
presentation). Actor sprites are the field's own `Hostile`/`Player`/`PartyFollowers`
nodes; region B moves them cell-to-cell on `move` events with the existing tween timing.

The legacy battle stage is deleted; FR-603 tactical data lives in
`ui/hud/regions/tactical_data/tactical_data_region.tscn`, folded into `BattleInterface`
as planned by D4/#263. Since the owner's 2026-11-01 combat-presentation ruling the field
HUD (`ui/hud/field_hud.gd`) is the shell: its one bottom bar hosts `BattleInterface`'s
`CombatBar` (`ui/hud/combat_bar.gd`: command grid, message window, party readout, END
TURN / WITHDRAW / BREAKDOWN) in combat and retracts it after; the thin turn strip is the
only top chrome, and the accuracy/power breakdown, attunement wheel and tactical data sit
in one popover closed by default. `ui/screens/battle.tscn` is the standalone fallback for
a fight without a field. `BattleInterface` is the only visual combat-event consumer. The
camera (Phantom Camera) follows the player by default and pans to the active actor for
the duration of that actor's turn when it is off-screen; enemy turns entirely off-screen
resolve without a pan (F2 budget).

### D7. Session end and the ledger
- **Victory:** every admitted hostile is `DOWNED` and no `ALERTED` hostile remains.
- **Defeat:** every party member is down. Hollowing rules (F6) apply; not death.
- **Flee (ruled 2026-09-04):** the session ends as `FLED`
  when no living hostile has any party member inside `alert_radius × 1.5` for two full CT
  rounds; fled hostiles return to `IDLE` at full HP, downed ones stay down. Ledger writes
  nothing for fled groups. Set pieces cannot be fled this way; they stay committed.
  *Ruled 2026-09-04 (accepted); ratified by the owner 2026-10-22 (#506). The code names the
  numbers `FLEE_RADIUS_FACTOR` and `FLEE_MEASURES`; only `alert_radius` stays PROVISIONAL.*
- The ledger (`Reputation.record` / `Renown` / spoils / `defeated_flag`) fires **per
  `group_id`** at the moment that group's last member is downed, not per session. The
  existing `already_resolved` dedupe keys on `group_id` and keeps working. Checkpoint
  autosave fires once at session end (unchanged behaviour, moved to `session_ended`).
- Saving is refused while `session_active` (FR-606 refusal on the pause-menu save buttons),
  so no session state is ever serialized. Save schema does not bump for F1.

### D8. Encounter data → map data
`EncounterCatalog` keeps `make_actors`/`make_actor`, spoils, faction deltas, flags, and
`display_name`. It loses `_FIELD_GRID_DATA` (D1), `battlefield`, `use_charge_time`
(always CT now; amended 2026-12-13: #604 removed the flag and `ApRoundScheduler`, so the
scheduler seam has one implementation), and `_WEATHER_DEFAULTS`, which becomes
`LocationRegistry` data `weather_default` per location (PROVISIONAL mapping preserved:
Loamroot Grove = mozh, Dorthkor Road = tham, the Wound Lip = khash; Dom = none).
Hostile placement is authored in the scene (`Hostile` instances), not in JSON.

### D9. Scale budget (contract for F2, #282)
- Only `ALERTED`/`IN_COMBAT` hostiles are in the scheduler. 100 hostiles on a map is a
  presence budget, not a CT-order budget; the design target is ≤ 30 in one session.
- `IDLE` hostiles: no per-frame processing; Area2D overlap checks only.
- AI turns for actors outside camera + 1 screen margin resolve with no tween and no pan.
- Per-tick budget: enemy AI decision ≤ 2 ms averaged over a round on the FR-904 hardware;
  `docs/performance-benchmark.md` gains a `populated_field` scenario mirroring
  `populated_grid_benchmark.gd`. #175 numbers are the gate.
- Enemy turns are paced over frames (#175, 2026-12-06). The on-screen `BattleInterface` binds
  the controller with `ENEMY_TURN_BUDGET_MS` (8 ms, PROVISIONAL). A drive stops right before an
  enemy's turn once its call has spent the budget, and the HUD resumes it once a frame, so a
  crowd's turns land a few a frame instead of freezing the field. Every event is the same, in
  the same order; the party's turn starts only once every enemy turn before it has resolved,
  and a paused game holds the phase. A controller no HUD binds (tests, tools, the lab) resolves
  a whole phase in one call, as before.

### D10. What does not change
`Resolution`, all damage/forecast math, `TurnScheduler` and both schedulers,
`CombatEvent`, the FR-606 refusal shape, `BattlefieldModel` opaque handles and
`capabilities()`, the `&"c:x,y,elev"` wire format, `BattleInterface` API and regions
A/C/D/E, `TileState`/`Weather` as data, `IsoGrid`, `BattleActor`, class resources and the
seam-v2 broadcast, `Reputation`/`Renown` APIs, the save schema.

## 3. Migration order for F1 (each step lands green, in this order)

| Step | Change | Proof |
|---|---|---|
| 1 | `FieldMap` contract on both gameplay scenes; `test_room` gets `Blocking`; identity test for the shared `IsoGrid` | `test_field_map.gd` |
| 2 | `GridBattlefieldModel.build_grid` from field layers; delete synthetic grid; cover/elevation from tile custom data | existing grid tests re-pointed at a real scene |
| 3 | Chart change (D3) + `set_combat_mode` instead of tree pause; deployment reachable only via `enter_set_piece` | `test_game_flow_battle_transitions.gd` |
| 4 | `Hostile` actor + `Battle.start_session/admit` + `CombatController.admit/release` with `admission_delay` | `submit_action`-path test: a hostile admitted mid-session acts after the party's next turn |
| 5 | Chain alert, one hop per round | test with three hostiles at 0/1/2 hops |
| 6 | `CombatOverlay` + region B rewire; retire the legacy stage and actor; fold tactical data into `BattleInterface` within the existing HUD shell | replay tests over the frozen event payloads; Bog Wight field victory and proof pickup |
| 7 | Session end (D7) with the flee path (`FLEE_RADIUS_FACTOR`, `FLEE_MEASURES`); ledger per group | victory/defeat/flee tests; `already_resolved` dedupe test |
| 8 | `EncounterCatalog` slimming + `LocationRegistry.weather_default` (D8) | drift check passes; weather forecast==resolution test unchanged — **weather half LANDED 2026-09-08**, see below |

Steps 1–3 can run as one Codex handoff; 4–5 as a second; 6 as a third (largest); 7–8 as a
fourth. `#282` starts after step 5.

### Step 6, ambient overlay slice — implementation in progress

Ambient sessions bind region B to `world/combat_overlay.gd`. The overlay borrows the field's
`IsoGrid` and existing party/Hostile nodes; it does not draw replacement ground or create unit
sprites. Region B keeps its tile dictionaries and pointer signals. Cell picking converts through
the canvas transform and field grid, so camera and field transforms do not introduce a second
projection. Live events drive movement, action feedback, HP readouts and facing markers.
Historical replay restores positions without replaying animations on the live field actors.

**Step 6 cleanup — #456.** The unused stage and encounter-trigger actor are retired. The
FR-603 panel is now the hidden `TacticalDataRegion` inside `BattleInterface`, receiving the
same `consume_event()` stream, with its existing DS variations and deferred rendering intact.
The shell's TACTICAL DATA button toggles that region. The ported Bog Wight acceptance in
`test/integration/test_game_flow_battle_transitions.gd` checks physics-driven ambient entry,
one field HUD, a submitted strike, the downed body, the victory ledger, CONTINUE/loot exit,
and collection of the unlocked proof on the same field. Rendered acceptance is still required;
the test can save `bog-wight-hud.png` when `SOUL_METER_BOG_WIGHT_CAPTURE_DIR` is set on a display.
The focused overlay tests remain in `test/unit/test_combat_overlay.gd`; BattleInterface tests
guard the frozen payload. See `docs/qa/issue-456-handoff.md` for verification and limitations.

**Beat presentation — #281.** The controller still resolves a whole enemy phase in the frame of
the ally's command. `CombatOverlay` now presents the received events in emitted order and holds
each beat before it presents the next one. A strike with a result holds for `BEAT_READ_SECONDS`.
An enemy phase change holds for `TURN_CUE_SECONDS`, and a move holds for the length of its
path. Holds space presentation only. They never reach the controller, and replay
(`animate_events = false`) presents anything still queued at once, without holds. Highlights,
HP bars and facing chevrons are drawn at the bound body, so they move with a slide or lunge. HP
bars tick to the presented value. The result card names attacker → target, and the next card
or turn cue retires the previous one. A KO fades the body to `KO_TINT` instead of making it
transparent. Facing chevrons follow the grid neighbour the facing id names. In combat mode,
`FieldMap` hides the labels and prompts of field interactables and travel exits, then restores
them when the fight ends. HUD regions outside the field (dock HP, unit plate, CT strip) still
read the live model, so they can show the end state of an enemy phase before the field
presents it. Evidence: `docs/qa/combat-legibility-281-2026-10-10-after/`.

### Ambient entry wired — 2026-09-19 (`feat/same-map-ambient`)

Until this slice nothing in production called `Battle.start_session()`, and no world scene
authored a `Hostile`; ambient combat was reachable only from the labs and the suite. Now the
flow owns the edge: `GameFlow.watch_field_hostiles()` is armed in `_complete_scene_load()`, the
first accepted alert opens the session and sends `enter_battle`, and Battle admits every later
alert itself. `FieldMap.register_hostile()` (called from `Hostile._ready()`) keeps late-arriving
hostiles on that path. `Battle._end_session()` settles the field per D7: dead hostiles stay
`DOWNED` on the map (dim, walk-over), standing ones return to `IDLE` at full HP under the
re-alert cooldown. `test_room` (Bog Wight, Loam Boar) and `dorthkor_road` (Breach Hound + Rift
Scavenger) author `Hostile` nodes; `dorthkor-muster` and the Wound Lip post stay `Enemy`
set-pieces. Evidence: `docs/qa/same-map-2026-09-19/`. The log-hidden Bog Wight acceptance is
**not yet met** (stacked seating, no visible action beat) — see that README.

**Amended 2026-11-20 (#652).** `d06a2ab8` (2026-10-02, the rest of D4) made both of them
`Hostile`s too, so their fights became ambient sessions. A session carries no encounter
definition (`_definition` is `{"battlefield": "grid", "use_charge_time": true}` and
`encounter_id` is empty), so the muster's two resolution routes ("Speak Its Muster-Name",
"Release the Bound Soldier") never loaded and the Bloodbellow could only end `slain`. Repair:
when an authored group's first member joins a session, its `EncounterCatalog` context actions
join too (`Battle._register_group_context_actions()`, `CombatController.add_actions()`), with
the same `action_refusal()` gates as a set-piece. A resolution resolves **that group** with its
own outcome, flags, message and ledger entry; its standing members go `DOWNED` instead of back
to `IDLE`. The resolution still ends the whole session, as it ends a set-piece: any other group
in the fight settles per D7 (standing hostiles return to `IDLE`). Speech hooks are not carried
yet (#652 gap 4).

### Set-pieces fought on the field — 2026-10-03 (`port/424-unique`)

`Battle.start_set_piece(field, encounter)` no longer wraps a zone-battlefield `start()`. The
battlefield is built from the field it is handed, the party is seated where it stands
(`_seat_set_piece`, the same `resolve_placement()` the ambient path uses), and each encounter
enemy gets a `Hostile` body that adopts the actor `start()` built (`Hostile.adopt_actor()`,
`_spawn_set_piece_hostiles`). Spawned bodies are freed in `_end_session()`; authored hostiles
are untouched. `can_fight_here(field, set_piece = true)` skips the no-combat-zone rule, because
an authored encounter is placed by design (the Trial Hall is an interior); ambient alerts still
honour it. The Lower Trial Hall gained a hidden `IsometricGround` so its `FieldMap` has a walk
grid. The journey ambush sends `enter_battle` as it did before this slice, so it still opens
without deployment. **Amended 2026-11-02 (owner item 33, "drop it on the map"):** the Trial Hall
and the class demo send `enter_battle` too, so every fight on a map starts where everyone stands.
The `enter_set_piece` deployment chain stays in the chart, unused by on-map fights.

Enemy seating is PROVISIONAL (`SET_PIECE_ENEMY_OFFSET`, three cells east of the player, nearest
free cell otherwise); authored set-piece cells are #348. Evidence:
`docs/qa/same-map-2026-10-03/`.

### Step 8, weather half — landed 2026-09-08

`LocationDefinition.weather_default` is authored per location (wilds = mozh, Dorthkor Road =
tham, Wound Lip = khash, Dom and the 21 interiors calm — the D8 mapping, re-expressed on the
location axis), and `EncounterCatalog._WEATHER_DEFAULTS` is retired along with the injection in
`definition()`.

This closed a live defect, not only a data move. `FieldMap.weather_default()` was a stub
returning `&""` unconditionally with the comment *"Location weather moves onto field data in
migration step 8"* — and `Battle.start_session()` already called it. So **every same-map session
was starting calm regardless of the map**, and nothing said so. Only the legacy set-piece path
saw weather at all, through the per-encounter constant.

`Battle._weather_for_start()` now prefers an encounter-authored value (campaign packages write
that key and `campaign_encounter_loader.gd` validates it — the same boundary `Edge` keeps) and
otherwise reads the current scene's location. `CombatLab.resolve_weather()` gained an optional
`scene_path` so the location branch is reachable headlessly, and reports a `location` source.

Still open in step 8: `EncounterCatalog` losing `_FIELD_GRID_DATA`, `battlefield` and
`use_charge_time`.

**Amended 2026-11-20 (#652 gap 2): "always CT" is now true in play.** Until this date only
ambient sessions ran CT; every set-piece opened by `Battle.start_set_piece()` (the Trial Hall
warden and keeper, the class demo, the Combat Lab) still read `use_charge_time` from its
definition, found none, and ran AP. `Battle.start()` now forces CT while a set-piece is opening.
The definition flag steers only a bare `start()`, which no game scene calls, so the AP
scheduler stays reachable for tests as D8 intends. Dropping the field from `EncounterCatalog`
is still open.

**Amended 2026-12-13 (#604, Roadmap P3.2): the AP scheduler is gone.** `ApRoundScheduler`,
`CombatRules.use_charge_time` and the AP-only rules (`enemy_full_ap_turns`, the unused-AP
defense payoff) are deleted; `TurnScheduler.create_default()` builds charge time and nothing
else, and `Battle.start()` no longer reads or forces a flag. No encounter definition carried the
key. `round_started`, `round_ended` and `ap_refreshed` no longer exist; `measure_started` is the
only cadence beat (consequence 5 below). The per-turn AP pool fields stay on `BattleActor` at 0
for now; removing them, and the hidden HUD rows that read them, is a follow-up.

## 4. Owner rulings (ruled 2026-09-04)
1. **Flee rule** (D7): **accepted as proposed.** Session ends `FLED` when no living hostile
   has a party member inside `alert_radius × 1.5` for two full CT rounds; fled hostiles return
   to `IDLE` at full HP, downed ones stay down, ledger writes nothing. Numbers stay
   PROVISIONAL constants for DeepSeek tuning.
2. **No-combat zones** (D2): **Dom interiors and the player's house are combat-free.** Dom
   streets *can* host combat (set-pieces later).
3. **Corpses across travel:** **no.** Downed hostiles despawn on scene exit; `group_id` flags
   keep them from respawning.

### Ruled 2026-09-06 (F1 step 4-5 blockers)

4. **Ambient-entry overlap** (D5, step 4): **accepted with three amendments.** The proposal in
   `docs/f1-session-placement-review.md` is the rule — keep each party member on its current
   cell when that cell is free, relocate *only* overlapping members, preserve authored blocking
   and hostile occupancy, refuse atomically, open no deployment screen. Amendments:
   - **The player is the anchor and is never relocated.** Resolution starts from the player's
     cell. If the player's own cell is unavailable or off-grid, the session is refused outright.
   - **Relocation is BFS over the battlefield's *reachable* cells, not Euclidean distance**, so
     a companion can never be seated across a wall from the party it is fighting with. Search
     order: `GameState.party` order (stable and serialized, so placement is reproducible from a
     save); within one member, increasing BFS depth, ties broken by cell `y` then `x`.
   - **The search radius is capped: `PLACEMENT_SEARCH_RADIUS = 4` cells** (PROVISIONAL constant,
     DeepSeek-tunable with the other combat numbers). If any companion has no free reachable
     cell inside the cap, the **whole session is refused**: nothing moves, no actor changes
     state, the alert is dropped, and the source hostile returns to `IDLE` under a re-alert
     cooldown so it cannot spam the refusal every frame. Rationale: a pocket that cannot seat
     the party is a pocket where a tactical fight cannot be fought; refusing beats opening an
     unfightable session.

   `set_combat_mode(true)` additionally **snaps the presentation followers to their assigned
   combat cells**, so the visible party matches the battlefield model in the window before
   `CombatOverlay` exists (step 6). Follower trail movement stays frozen for the session.

   **Rejected alternative:** re-staggering exploration followers so they never share a cell. The
   trail is ratified presentation behaviour with passing acceptance tests
   (`test/integration/test_party_followers.gd`); combat placement is a combat concern and must
   not leak backwards into exploration.

5. **"CT round" means one measure: `TICKS_PER_MEASURE` = 16 ticks.** The CT scheduler has ticks
   and measures; only the AP scheduler had rounds (retired 2026-12-13, #604). Everywhere F0/F1 says "CT round", read
   "measure". Consequences:
   - **Chain alerts propagate one hop per `measure_started` event** (step 5). `FieldMap.propagate_alerts()`
     is driven by the CT-native `measure_started` beat the controller already emits, and by
     nothing else. **Do not wire it to `round_started`/`round_ended`** — those were AP-only and
     no longer exist (#604).
   - **One hop per event, not per measure crossed.** `advance()` may report `measures_crossed > 1`
     when a slow actor's turn spans measures; the controller already collapses that to a single
     `measure_started` emission, and propagation follows the emission. This is intentional:
     chain spread is bounded by turn cadence, not by wall-clock ticks.
   - **Propagation never fires at session start.** The initiating hostile is hop 0 and is
     admitted directly by `start_session()`. The first chain hop lands on the first
     `measure_started` after the session opens, which guarantees the party a window before
     reinforcements — the same intent as `admission_delay`.
   - **Propagation runs only while `Battle.session_active` and the scheduler is CT.** Set-piece
     encounters are authored; they have no IDLE neighbours to chain.
   - Ruling 1's flee window ("two full CT rounds") therefore resolves to **two full measures,
     32 ticks**, still PROVISIONAL.

6. **The admission guarantee is an invariant, not a magic number.** `rules.admission_delay`
   (PROVISIONAL 40) stays as the default mechanism, but the acceptance gate is:

   > **A1.** For any actor admitted mid-session at tick `T`, at least one party-side actor's
   > turn begins strictly between `T` and that actor's first turn.

   `admit()` clamps the insertion further when `admission_delay` alone would not satisfy A1, and
   asserts A1 in debug builds. The `submit_action`-path acceptance test must use the hard case:
   **the newcomer is the fastest actor on the field and is admitted during an enemy turn.** A
   passing test built on a slow newcomer does not close step 4.

## 5. Risks
- Step 6 touches the frozen `BattleInterface` contract from the inside; the replay test is
  the tripwire. If the tile payload changes, stop and escalate.
- Two projections (56×28 vs 64×32) exist today; any leftover `DS.iso_project` call in combat
  code after step 6 is a bug, and a grep for it is part of step 6's acceptance.
- Pausing semantics: anything that assumed `get_tree().paused` during battle (dialogue
  balloon, interactables' `not get_tree().paused` checks) must instead check
  `Battle.session_active`. Grep `get_tree().paused` across `actors/` and `ui/` in step 3.
