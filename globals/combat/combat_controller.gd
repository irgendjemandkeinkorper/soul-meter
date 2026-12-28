class_name CombatController
extends RefCounted
## Command/event-driven combat session coordinator. It owns runtime turn state,
## fixed effect pipelines, and positioning queries; presentation consumes
## CombatEvent snapshots and never needs to know which battlefield backs them.
##
## FR-102a (amendment §2.1): turn order and timing are NOT decided here. `scheduler`
## (a `TurnScheduler`, built by `TurnScheduler.create_default(rules)`) is the single
## authority for "who acts next, when, may they, and what does this cost" — this file
## never names `ChargeTimeScheduler` directly, only the interface. Charge time is the only
## scheduler since #604 (ruling 6); the AP round scheduler and its `use_charge_time` flag
## retired together.
##
## Event vocabulary (amendment §2.1, "events will change shape"): `measure_started` is the
## cadence beat, fired whenever `advance()` reports a crossed 16-tick measure.
## `turn_started` / `turn_ended` / `enemy_turn_started` carry charge and tick data.
##
## AP-named payload keys (`ap_cost`, `ap_remaining`, `ap` / `max_ap` on actor rows) remain for
## wire compatibility. `ap_cost` still prices actions through `CombatRules.charge_cost_for()`;
## the per-turn AP pool is always 0 now, which the HUD already reads as "no AP row".

signal event_emitted(event: CombatEvent)
signal battle_finished(state: ResultState, outcome_id: StringName)

enum State { IDLE, ROUND_START, ALLY_TURN, ENEMY_TURN, FINISHED }
enum ResultState { VICTORY, DEFEAT, FLED }

const ACTION_MOVE: StringName = &"move"
## PROVISIONAL Wave P positional-AI weight: cover beats adjacency (+500), while a rear
## opportunity (+1000) remains the stronger tactical instinct.
const _ENEMY_COVER_POSITION_SCORE := 750
## Doublings of `admission_delay` allowed while satisfying invariant A1 (F0 ruling 6). A fast
## newcomer needs a bigger delay than a slow one to land behind the party, and the flat
## constant cannot know which it got, so the delay is raised until the invariant actually
## holds. Sixteen doublings is far past any speed the rules can produce.
const _ADMISSION_ESCALATION_LIMIT := 16

var state: State = State.IDLE
var allies: Array[BattleActor] = []
var enemies: Array[BattleActor] = []
var active_ally_index := -1
var round_number := 0
var balance := 0
var balance_band_id: StringName = &""
var balance_lock_until_round := 0
var threshold_effects_suppressed := false
## PROVISIONAL Triad windows with concrete controller consumers. Claude ruling for Dayspring/
## Barrow: these side windows flow through Resolution positioning terms so forecast and commit
## use the same revealed/covered target state; owner confirmation is still pending.
var duration_freeze_until_round := 0
var revealed_until_round := 0
var concealed_until_round := 0
var zone_boundaries_open_until_round := 0
var thunderhead_hit_until_round := 0
var range_bonus_until_round := 0
var founding_anchor_restore: Dictionary = {}
var revealed_side: StringName = &"ally"
var concealed_side: StringName = &"ally"
var spent_aftertones := 0
var last_refusal: Dictionary = {}
var battlefield: BattlefieldModel
var rules: CombatRules
var skill_check_service: SkillCheckService
var scheduler: TurnScheduler
## Location/encounter input for fizzle. Battle resolves it once at setup so
## forecast and commit cannot observe different scene state. It stays the per-battle fallback
## whenever no accord sampler is configured (headless harnesses, Gate T-1/T-2, unit fixtures).
var agreement_integrity: float = 100.0
## #349 (architecture §4.11): per-action Harmonic Accord. `sampler(cell: Variant,
## weather_id: StringName) -> Dictionary` returns `{day_index, phase, weather, harmonic_accord}`
## for the caster's cell; empty means the single per-battle float above.
var _accord_sampler: Callable = Callable()
## Frozen accord contexts keyed by actor `combat_id`. The first forecast for an actor at a cell
## samples once; every later forecast and the commit's resolution reuse that record, so
## forecast == resolution holds even if a phase or weather tick lands between the two. Released
## when the actor's action resolves or its next turn starts.
var _frozen_accord: Dictionary = {}
## Issue #209: the live Weather instance. Ticks on the scheduler's real CT cadence
## (`_advance_weather()`), applies its per-measure feed/starve to `tile_states`, and
## feeds `Resolution` context. Stays at the UNCHARGED sentinel unless the encounter
## authors an element via `configure_weather()` — which encounters do is an owner
## (balance) decision, not decided here.
var weather: Weather = Weather.new()
## Issue #209: per-cell TileState for grid battles ([] for zone battles). Built from
## the battlefield's static terrain in start(); charge moves only through Weather's
## measure application (residue-on-cast wiring is a separate authored-ability task).
var tile_states: Array[TileState] = []
var _tile_by_cell: Dictionary = {}  ## Vector2i -> TileState
## The last `_tile_snapshots()` result and what it was built from (#282). Rebuilt only when the
## terrain array, the encounter, or a live TileState's data changes; otherwise every snapshot
## shares it. It is read-only, so a consumer that tries to write to it fails loudly.
var _tiles_cache: Array[Dictionary] = []
var _tiles_cache_terrain: Array[Dictionary] = []
var _tiles_cache_encounter: StringName = &""
## Vector2i -> [TileState, its revision] for each live tile the cache was built or patched from.
var _tiles_cache_tiles: Dictionary = {}
## Vector2i -> the indices of that cell's rows in _tiles_cache.
var _tiles_cache_index: Dictionary = {}
## `TileState.write_count` when the cache was last checked against the live tiles (#642).
var _tiles_cache_write_count: int = -1
## Khash prototype fire substrate (globals/combat/fire_field.gd): fire lines, Burning, Soaked.
## The controller applies every hazard/burn HP change through `_apply_resolution_writes()`.
var fire: FireField = FireField.new()
## Sul/Vekh revelation substrate: Witness Light fields; Exposed/Veiled/Lit impositions.
var light: LightField = LightField.new()
## combat_id -> Refrain uses this battle. PROVISIONAL: one Refrain allowance per character per
## battle, shared by every `refrain_use` working (Crown of Embers, Verdict by Fire).
var _refrain_uses: Dictionary = {}

## Authored effect pipelines (`CombatAction.effect_id`). Every id here has a concrete consumer
## below; an authored action naming any other id is refused at query time.
const EFFECT_BURNING_STRIKE := &"burning_strike"  ## hit → Burning (Kindle, Cinder Spear)
const EFFECT_DOUSE := &"douse"                    ## clear Burning, apply Soaked
const EFFECT_THRUST := &"thrust"                  ## plain reach attack; gates only
const EFFECT_PULL := &"pull"                      ## hit → pull target one cell toward wielder
const EFFECT_FIRE_LINE := &"fire_line"            ## create a Firebreak now
const EFFECT_SENTENCE_OF_ASH := &"sentence_of_ash"  ## file a Firebreak on the Ledger
const EFFECT_CROWN_OF_EMBERS := &"crown_of_embers"  ## mark cells, release at next own turn
const EFFECT_VERDICT_BY_FIRE := &"verdict_by_fire"  ## mark cells, release at the Ledger beat
const EFFECT_UNVEIL := &"unveil"                  ## Exposed + reveal the target's signature
const EFFECT_VEIL := &"veil"                      ## Veiled on self/ally (refused over Exposed)
const EFFECT_WITNESS_LIGHT := &"witness_light"    ## revelation field, radius 1, two checkpoints
const EFFECT_NOONDAY := &"noonday_revelation"     ## instant sweep, radius 2, one checkpoint
const EFFECT_PUSH := &"push"                      ## hit → shove target one cell away
const EFFECT_UNSEAT := &"unseat"                  ## hit → end the target's Guard
const EFFECT_TERM_OF_DAYLIGHT := &"term_of_daylight"  ## Witness Light + Daylight contract
const EFFECT_NOON_CONTRACT := &"noon_contract"    ## Noonday + trigger Witness contracts inside
const EFFECT_SECOND_BREATH := &"second_breath"    ## restore Breath to one ally, capped by paid
const EFFECT_TURNING_TIDE := &"turning_tide"      ## mode A: split Breath; mode B: quench a refuge
const EFFECT_GREAT_CONFLUENCE := &"great_confluence"  ## instant refuge: restore up to four + quench
const EFFECT_OPENED_SLUICE := &"opened_sluice"    ## Second Breath, cap 9 within a checkpoint of a Jam
const EFFECT_WASH_THE_GEARS := &"wash_the_gears"  ## Turning Tide B; Jam-cancelled enemies inside Soaked
const EFFECT_FLOODGATE := &"floodgate"            ## Great Confluence; discharges an armed Jam retry
const EFFECT_BLINDING_THROW := &"blinding_throw"  ## hit → Blinded, one checkpoint, no damage
const EFFECT_OPEN_SEAM := &"open_seam"            ## side/rear blade attack; a Bite waives the angle
const EFFECT_BLINDSIDE := &"blindside"            ## self: hide the next working's preparation
const EFFECT_BLINDSIDE_BITE := &"blindside_bite"  ## Blindside; next Open Seam on a Blinded target is flanked
const EFFECT_SHROUD := &"shroud"                  ## fixed concealment field, radius 1, two checkpoints
const EFFECT_ECLIPSE := &"eclipse_procession"     ## moving concealment field around the caster
const EFFECT_ECLIPSE_FEAST := &"eclipse_feast"    ## Eclipse; Hunger inside ticks once more at the checkpoint
const EFFECT_RECLAIM := &"reclaim"                ## consume a ruined source once for Breath (M4)
const EFFECT_ROT_THE_BRACE := &"rot_the_brace"    ## decay integrity damage on susceptible material
const EFFECT_SEVER := &"sever"                    ## end a working: a Firebreak line (Z6)
const EFFECT_HOLD_NOTE := &"hold_note"
const EFFECT_ANCHOR := &"anchor"
const _KNOWN_EFFECTS: Array[StringName] = [
	EFFECT_SECOND_BREATH, EFFECT_TURNING_TIDE, EFFECT_GREAT_CONFLUENCE, EFFECT_OPENED_SLUICE,
	EFFECT_WASH_THE_GEARS, EFFECT_FLOODGATE,
	EFFECT_BLINDING_THROW, EFFECT_OPEN_SEAM, EFFECT_BLINDSIDE, EFFECT_BLINDSIDE_BITE,
	EFFECT_SHROUD, EFFECT_ECLIPSE, EFFECT_ECLIPSE_FEAST,
	EFFECT_RECLAIM, EFFECT_ROT_THE_BRACE, EFFECT_SEVER,
	EFFECT_HOLD_NOTE, EFFECT_ANCHOR,
	EFFECT_UNVEIL, EFFECT_VEIL, EFFECT_WITNESS_LIGHT, EFFECT_NOONDAY, EFFECT_PUSH, EFFECT_UNSEAT,
	EFFECT_TERM_OF_DAYLIGHT, EFFECT_NOON_CONTRACT,
	EFFECT_BURNING_STRIKE, EFFECT_DOUSE, EFFECT_THRUST, EFFECT_PULL, EFFECT_FIRE_LINE,
	EFFECT_SENTENCE_OF_ASH, EFFECT_CROWN_OF_EMBERS, EFFECT_VERDICT_BY_FIRE,
]
## Write kinds that address cells rather than a combatant; deferred entries carrying them fire
## without a live target.
const _CELL_WRITE_KINDS: Array[StringName] = [&"fire_line", &"crown_release"]
## PROVISIONAL Refrain allowance per character per battle.
const REFRAIN_USES_PER_BATTLE := 1

var _actions: Dictionary = {}
var _abilities: Dictionary = {}
var _tactical_tables: TacticalTables
var _sequence := 0
## This fight's dice (owner 2026-11-02, item 33: fresh dice every fight). Battle sets it from
## `FightDice.draw()` before `start()`; the controller itself never draws (it stays RNG-free).
## It salts every roll key in `forecast_context()`, so forecast and commit still agree; 0 keeps
## the historical keys, which is what a controller built directly (a test) rolls.
var fight_seed := 0
## AI vs AI (owner 2026-11-02: "I'd like the 5v5 demo to be fully ai automated"). When set, the
## party's turns are KitAI's as well: the HUD's autopilot calls `autoplay_step()` once the field
## has finished presenting, so every beat is still seen. Battle sets it from the encounter.
var autoplay_allies := false
## Owner item 89 (a), 2026-12-21: the party was ambushed (a slip-past failed by the ambush margin,
## no Ear for Trouble). `start()` opens every enemy with a full charge bar, so they act first,
## and logs it. Battle sets it for the one fight; `start()` spends it.
var caught_unaware := false
## A fair mirror match (the AI-vs-AI demo). Two party-side edges are evened: the Balance band's
## party-only effects reach both sides, and speed ties alternate sides instead of seating the
## whole party first, with the fight's dice choosing who leads. Ordinary fights leave it off.
var even_sides := false
## Enemy turns spread over frames (#175, 2026-12-06). Above zero, a drive stops right before an
## enemy's turn when taking it would carry the call past this many milliseconds (what the call
## has spent, plus what the last enemy turn cost), and `resume_turns()` takes that enemy's turn
## first and carries on. Every event comes out the same, in the same order; only the frame it
## lands in moves. The party's turn never waits on it, and a resumed drive always takes at least
## one turn. Zero, the default, resolves every turn before returning. The on-screen
## BattleInterface sets it and resumes once a frame.
var enemy_turn_budget_ms := 0.0
## Seam v2 (#223 follow-up): effects queued by class resources for a later scheduler boundary.
## Fired by `_fire_due_deferred()` from `_drive_scheduler()` — the one place turns advance — and
## applied through `_apply_resolution_writes()`, the same path Resolution writes take.
var _deferred: Array[Dictionary] = []
var _deferred_sequence := 0
## True while an `action_resolved` event is being delivered (hooks + listeners) and the acting
## actor's scheduler commit is still unreleased. `request_cancel(&"committed")` on that actor
## is refused during this window; voiding the commit here would leave `scheduler.release()`
## with nothing to release.
var _resolving := false
## Reserved key inside the `class_resources` save dict that carries the deferred queue.
const DEFERRED_SAVE_KEY := "__deferred__"
## Reserved keys inside the same dict for the fire substrate and per-combatant impositions.
const FIRE_SAVE_KEY := "__fire__"
const LIGHT_SAVE_KEY := "__light__"
const JAMS_SAVE_KEY := "__jams__"
## Successful Jams by requester: {"round": int, "targets": [combat ids]}. The Sluice Runner
## reads this for its windows; it is data the controller already emitted as `action_cancelled`.
var _jam_log: Dictionary = {}
const IMPOSITIONS_SAVE_KEY := "__impositions__"
## #606 part 2 Grave Grip (owner 2026-12-21): the Tham Imposition a wight's grip leaves. Nothing
## read Weighted before; while a grip holds it, the gripped one's walks cost more
## (`_grip_move_modifiers`). The row lives in `impositions`, so it saves with them. PROVISIONAL.
const IMPOSITION_WEIGHTED := "weighted"
## The Weighted row a Grave Grip writes carries this `until`, its turn count and source.
const GRIP_UNTIL := "grave_grip"
## Vekh preparations: {combat_id: {"until_round", "bite"}} for armed Blindsides and
## {combat_id: field_id} for an Eclipse Feast waiting on its checkpoint.
var _blindside: Dictionary = {}
var _feast: Dictionary = {}
const VEKH_SAVE_KEY := "__vekh__"
## Ancestry Inheritances (owner item 53): per-battle kit state. `_table_fed` is combat id → the
## round a Weftkin last regained Breath from The Table (once per round).
var _table_fed: Dictionary = {}
## Signatures (once a battle). `_signature_used`: combat id → the Signature it spent.
## `_signature_ready`: combat id → a readied reaction waiting on its trigger. `_settled` and
## `_palm_wards`: combat ids whose Settle or Palm to Soil holds until their next turn.
## `_greed_marks`: combat id → the enemy its next attack reads with Greed for Truth.
## `_fading_spent`: combat ids that paid an overreach with a Shelved Year this battle.
## The companions' kits (2026-12-06): `_door_holds` is a Ghorr's combat id → the ally whose
## next attack it takes (Hold the Door, until its next turn). `_another_face` is a Snarlin's
## combat id → the last round its Another Face holds. `_scar_spent` and `_shape_spent` are
## combat ids that used Scar-Banked's discount or The Shape That Survives this battle.
var _signature_used: Dictionary = {}
var _signature_ready: Dictionary = {}
var _settled: Dictionary = {}
var _palm_wards: Dictionary = {}
var _greed_marks: Dictionary = {}
var _fading_spent: Dictionary = {}
var _door_holds: Dictionary = {}
var _another_face: Dictionary = {}
var _scar_spent: Dictionary = {}
var _shape_spent: Dictionary = {}
## Character build (owner 2026-12-21, character-build §5): once-per-fight general perks spent,
## keyed "<perk id>:<combat id>" (Hard to Kill, Grim Resolve).
var _build_spent: Dictionary = {}
const ANCESTRY_SAVE_KEY := "__ancestry__"
## DRAFT (owner item 89, 2026-12-21): logged when an ambush opens a fight.
const AMBUSH_LINE := "Ambush. They were waiting."
## Physical material on the board (yard timber, stone control): reaction-matrix step 1.
var material := MaterialField.new()
const MATERIALS_SAVE_KEY := "__materials__"
const HOLDS_SAVE_KEY := "__holds__"
## One owned Note per holder. held_by survives Aftertone array edits; upkeep_paid spans
## any CT recharge between paying upkeep and taking the first action of that turn.
var _holds: Dictionary = {}
## #285 slice 5: intents locked by Sacred Clarity, {enemy combat_id: {action_id, target_id,
## aim_location, read_by}}. Battle-scoped; spent by that enemy's next turn.
var _locked_intents: Dictionary = {}
## #606 Snatch and run: combat_id -> {item_id, name, from_id} for each enemy holding a stolen item.
var _held_loot: Dictionary = {}
## #606: combat_id -> true for every enemy that has snatched this fight (once per fight each).
var _snatched: Dictionary = {}
## #606: stolen items whose holder fell before it got away; a won fight's spoils return them.
var _recovered_loot: Array[Dictionary] = []
## #612: combat_id -> {actor, cell, position, outcome} for every enemy that surrendered this fight,
## in the order they knelt. `outcome` is "" until the party chooses (SURRENDER_SPARED or
## SURRENDER_FINISHED), or SURRENDER_LAPSED when the fight ended other than in victory first.
var _surrendered: Dictionary = {}
## #606 part 2 Hold the Line: Jawbrace combat ids whose `_door_holds` entry is a held line, not a
## Ghorr's Hold the Door (the redirect is the same rule; the words and events differ).
var _line_holders: Dictionary = {}
## #606 part 2 War Bellow: combat ids of Bloodbellows that have roared this fight (once each)...
var _bellowed: Dictionary = {}
## ...and of enemies a roar has hastened since their last turn began (a roar never stacks on them).
var _roused: Dictionary = {}
## #605: every enemy's coarse plan (kind, target), cached until the next combat event.
var intent_planner := EnemyIntentPlanner.new()
## #605 call intent: `func(enemy: BattleActor, dry_run: bool) -> int`, the idle hostiles a call
## from `enemy` would alert (dry run) or did alert. Battle sets it for ambient sessions only;
## unset, no enemy calls (a set-piece has no idle neighbours to call).
var call_alerter: Callable
## #605: the coarse intent the enemy now acting is carrying out; its outcomes record it, so the
## shown icon and the executed turn can be compared (the mirror harness). "" outside such a turn.
var _enemy_turn_intent := ""
## Effects that only ever address an object or a working, never a creature or a cell.
const _OBJECT_ONLY_EFFECTS: Array[StringName] = [&"reclaim", &"rot_the_brace", &"sever", &"hold_note", &"anchor"]
var _encounter_id: StringName = &""
## Tracks whose turn was last announced so a continuing actor (AP: still has AP left;
## CT: overflow keeps them past READY_AT) does not get a redundant `turn_started`.
var _last_turn_actor: BattleActor = null
## Tracks which side last acted so `enemy_turn_started` announces a PHASE change (ally
## control handing to the enemy side), not every individual enemy activation — this
## keeps the event's old meaning ("the enemy phase began") intact for both schedulers,
## including CT where several enemies can act back-to-back if they are fast enough.
var _last_side: StringName = &"ally"
## The enemy whose turn a paced drive stopped before: seated and announced, not yet taken.
var _pending_enemy: BattleActor = null
## When the current call began, and what the last enemy turn cost, for `enemy_turn_budget_ms`.
var _work_started_usec := 0
var _last_enemy_turn_usec := 0
## The process frame of the last call that was not `resume_turns()`: a party action, a yield,
## autoplay or the opening. The HUD does not resume in that frame, which already did its work.
var _call_frame := -1
## side -> the next ordinal a minted combat_id may use. Ids end in the actor's position within
## its side, so deriving that from the live array size would hand a departed combatant's id to
## the next arrival the moment release() compacts the array.
var _admission_ordinal: Dictionary = {}


func configure(
	actions: Array[CombatAction],
	positioning: BattlefieldModel,
	combat_rules: CombatRules,
	check_service: SkillCheckService = null,
	abilities: Array[AbilityDefinition] = [],
	tactical_tables: TacticalTables = null,
) -> void:
	_actions.clear()
	for action in actions:
		_actions[action.id] = action
	_abilities.clear()
	for ability in abilities:
		_abilities[ability.id] = ability
	_tactical_tables = tactical_tables if tactical_tables != null else TacticalTables.shared()
	battlefield = positioning
	rules = combat_rules
	scheduler = TurnScheduler.create_default(rules)
	intent_planner.configure(self)
	skill_check_service = check_service
	if skill_check_service == null:
		var main_loop := Engine.get_main_loop()
		if main_loop is SceneTree:
			skill_check_service = (
				(main_loop as SceneTree).root.get_node_or_null("SkillCheck") as SkillCheckService
			)
	if skill_check_service == null:
		skill_check_service = SkillCheckService.new()


## Teaches a running battle actions it was not configured with: an ambient session learns an
## authored group's context actions when that group joins (#652). An id already known keeps
## its first definition.
func add_actions(actions: Array[CombatAction]) -> void:
	for action in actions:
		if not _actions.has(action.id):
			_actions[action.id] = action


func configure_agreement_integrity(value: float) -> void:
	agreement_integrity = clampf(value, 0.0, 100.0)


## #349: installs the per-action accord sampler (Battle supplies one bound to the field).
## An empty Callable restores the single per-battle float.
func configure_accord_sampler(sampler: Callable) -> void:
	_accord_sampler = sampler
	_frozen_accord.clear()


## The frozen `(day_index, phase, weather, cell)` accord context for `actor`, sampling it on
## first use at the actor's current cell. Empty when no sampler is configured; callers then use
## `agreement_integrity`. A different cell than the frozen one (the caster moved) resamples.
func accord_context_for(actor: BattleActor) -> Dictionary:
	if actor == null or not _accord_sampler.is_valid():
		return {}
	var key := String(actor.combat_id)
	var cell: Variant = battlefield.cell_of(actor) if battlefield != null else null
	var frozen: Dictionary = _frozen_accord.get(key, {}) as Dictionary
	if not frozen.is_empty() and _same_cell(frozen.get("cell"), cell):
		return frozen
	var sampled: Variant = _accord_sampler.call(cell, weather.element_id if weather != null else &"")
	if not (sampled is Dictionary):
		return {}
	frozen = (sampled as Dictionary).duplicate(true)
	frozen["cell"] = cell
	frozen["harmonic_accord"] = clampf(
		float(frozen.get("harmonic_accord", agreement_integrity)), 0.0, 100.0
	)
	_frozen_accord[key] = frozen
	return frozen


## Drops `actor`'s frozen accord context (all of them when `actor` is null).
func release_accord_context(actor: BattleActor = null) -> void:
	if actor == null:
		_frozen_accord.clear()
	else:
		_frozen_accord.erase(String(actor.combat_id))


static func _same_cell(first: Variant, second: Variant) -> bool:
	if typeof(first) != typeof(second):
		return false
	return first == second


## Issue #209: authors this battle's weather element (from encounter data — the caller
## owns where that is authored). Returns Weather's own validation result, so an
## unrecognized element is a loud refusal, never silently "weather".
func configure_weather(element_id: StringName, hush: bool = false) -> Dictionary:
	weather.set_hush(hush)
	if element_id == Weather.UNCHARGED:
		return {"allowed": true, "element_id": String(Weather.UNCHARGED)}
	return weather.set_element(element_id)


## Physical visibility for this shot, composed by the battlefield (worst cell wins) and marked
## applicable only for ranged, non-spell attacks: melee swings and direct spells carry no
## visibility term until an explicit profile says so. A Blinded attacker keeps its accepted
## behavior (the facing restriction in _positional_terms) and gets no second penalty here.
func visibility_context(actor: BattleActor, target: BattleActor, action: CombatAction) -> Dictionary:
	var composed: Dictionary = battlefield.visibility_between(actor, target)
	var blinded := LightField.is_blinded(actor)
	var applicable := (
		action != null and action.kind == CombatAction.Kind.ATTACK
		and action.target_profile == &"ranged" and not action.spell
	)
	return {
		"level": String(composed.get("level", &"clear")),
		"causes": (composed.get("causes", []) as Array).duplicate(true),
		"applies": applicable and not blinded,
		"blinded": blinded,
		"reason": "blinded_facing_restriction" if blinded else ("" if applicable else "action_profile"),
	}


## Authors physical visibility on one cell mid-battle and refreshes every forecast consumer:
## the event carries a fresh ordinary-strike forecast context so region D re-quotes at once.
func configure_visibility(cell: Vector2i, level: StringName) -> Dictionary:
	var result: Dictionary = battlefield.set_visibility(cell, level)
	if not bool(result.get("allowed", false)):
		return result
	var actor := active_actor()
	var target := _first_living(enemies)
	_emit_event(&"visibility_changed", actor, target, {
		"cell": FireField.cells_to_data([cell])[0], "level": String(level),
		"forecast_context": forecast_context(actor, target, action_by_id(&"strike")),
	})
	return result


## Builds one TileState per battlefield cell (grid battles only; a cell-less model
## reports no tiles and the battle keeps zone semantics). Heights come from the same
## terrain snapshot the presentation layer uses, so the two can never disagree.
func _reset_tile_states() -> void:
	tile_states.clear()
	_tile_by_cell.clear()


## Advances weather by the CT ticks the scheduler just reported. Every 16th tick
## Weather applies its measure over the live tiles; an application that moved charge
## is presentation-worthy, so it is emitted as its own event.
func _advance_weather(ticks_elapsed: int) -> void:
	for i in ticks_elapsed:
		var result := weather.tick(tile_states, balance)
		if not bool(result.get("applied", false)):
			continue
		if weather.element_id == Weather.UNCHARGED:
			continue
		_emit_event(&"weather_applied", null, null, {
			"element_id": String(weather.element_id),
			"charged_tiles": int(result.get("charged_tiles", 0)),
			"drained_tiles": int(result.get("drained_tiles", 0)),
			"measures_applied": weather.measures_applied(),
		})


## `tile_state_at()`'s terrain rows by cell, for the snapshot it was built from.
var _terrain_index: Dictionary = {}
var _terrain_index_source: Array[Dictionary] = []


func tile_state_at(cell: Vector2i) -> TileState:
	if _tile_by_cell.has(cell):
		return _tile_by_cell[cell]
	if battlefield == null:
		return null
	# One index per terrain snapshot: a scan per touched cell grew with the map, and hexes
	# (owner item 34) put about 4.6 rows where one cell was.
	var rows := battlefield.tiles_snapshot()
	if not is_same(rows, _terrain_index_source):
		_terrain_index_source = rows
		_terrain_index = {}
		for row: Dictionary in rows:
			_terrain_index[Vector2i(int(row.get("x", 0)), int(row.get("y", 0)))] = row
	if _terrain_index.has(cell):
		var terrain: Dictionary = _terrain_index[cell]
		var tile := TileState.create(
			_encounter_id, cell.x, cell.y,
			int(terrain.get("height_delta", 0)), bool(terrain.get("cover", false))
		)
		_tile_by_cell[cell] = tile
		tile_states.append(tile)
		# Preserve the original row-major order of weather effects regardless of touch order.
		tile_states.sort_custom(func(a: TileState, b: TileState) -> bool:
			return a.y < b.y or (a.y == b.y and a.x < b.x)
		)
		return tile
	return null


## The diametric Clash element (wheel distance 5) — what this weather starves.
static func _clash_of(element_id: StringName) -> StringName:
	for candidate: StringName in ElementWheel.ORDER:
		if ElementWheel.distance(element_id, candidate) == Weather.CLASH_WHEEL_DISTANCE:
			return candidate
	return &""


func start(
	ally_group: Array[BattleActor],
	enemy_group: Array[BattleActor],
	encounter_id: StringName = &""
) -> void:
	_begin_work(true)
	_pending_enemy = null
	_last_enemy_turn_usec = 0
	for holder_id: String in _holds.keys():
		release_hold(holder_id, "battle_restarted")
	allies = ally_group
	enemies = enemy_group
	_encounter_id = encounter_id
	_sequence = 0
	round_number = 0
	balance = 0
	balance_band_id = &""
	balance_lock_until_round = 0
	duration_freeze_until_round = 0
	revealed_until_round = 0
	concealed_until_round = 0
	zone_boundaries_open_until_round = 0
	thunderhead_hit_until_round = 0
	range_bonus_until_round = 0
	founding_anchor_restore.clear()
	revealed_side = &"ally"
	concealed_side = &"ally"
	spent_aftertones = 0
	threshold_effects_suppressed = false
	last_refusal.clear()
	active_ally_index = -1
	_last_turn_actor = null
	_last_side = &"ally"
	_deferred.clear()
	_deferred_sequence = 0
	fire.reset()
	light.reset()
	_jam_log.clear()
	_refrain_uses.clear()
	_blindside.clear()
	_feast.clear()
	_table_fed.clear()
	_signature_used.clear()
	_signature_ready.clear()
	_settled.clear()
	_palm_wards.clear()
	_greed_marks.clear()
	_fading_spent.clear()
	_door_holds.clear()
	_another_face.clear()
	_scar_spent.clear()
	_shape_spent.clear()
	_build_spent.clear()
	material.reset()
	_holds.clear()
	_locked_intents.clear()
	_held_loot.clear()
	_snatched.clear()
	_recovered_loot.clear()
	_surrendered.clear()
	_line_holders.clear()
	_bellowed.clear()
	_roused.clear()
	intent_planner.reset()
	for combatant: BattleActor in allies + enemies:
		combatant.impositions.clear()
		combatant.signature_defense_bonus = 0
	_assign_combat_ids(allies, &"ally", encounter_id)
	_assign_combat_ids(enemies, &"enemy", encounter_id)
	_admission_ordinal = {&"ally": allies.size(), &"enemy": enemies.size()}
	_attach_class_resources(allies)
	_attach_class_resources(enemies)
	# A fight is one scene for the Expert reroll ("one reroll per scene", phase 0 ratification).
	if skill_check_service != null:
		for combatant: BattleActor in allies:
			skill_check_service.reset_scene_rerolls("combat-%s" % combatant.combat_id)
	battlefield.setup(allies, enemies)
	scheduler.setup(_even_seating() if even_sides else allies + enemies)
	var ambushed := caught_unaware
	caught_unaware = false
	if ambushed:
		for enemy: BattleActor in enemies:
			if enemy != null and enemy.is_alive():
				scheduler.grant_extra_turn(enemy)
	_reset_tile_states()
	_apply_balance_band(false)
	state = State.ROUND_START
	_emit_event(&"battle_started", null, null, {"caught_unaware": ambushed} if ambushed else {})
	if ambushed:
		# DRAFT (owner item 89): the one line an ambush gets in the combat log.
		_emit_event(&"ambush", null, null, {"message": AMBUSH_LINE})
	if not _has_living(enemies):
		_finish(ResultState.VICTORY, &"slain")
		return
	_drive_scheduler()


## Seats one combatant in a battle that is ALREADY RUNNING (same-map combat D5): the hostile a
## party member just walked past, admitted without restarting anything. Idempotent, because the
## alert that calls it can fire more than once for the same mob.
##
## `admission_delay` is what keeps this fair: the newcomer is seated that far behind ready, so
## it cannot act before the party's next turn. Every step reuses the code start() uses — one
## insertion path, or the two would drift.
func admit(actor: BattleActor, cell: Vector2i, side: StringName = &"enemy") -> Dictionary:
	if actor == null:
		return _blocked(
			&"composition", "There is no combatant to admit.", {"type": &"present_combatant"}
		)
	if state == State.IDLE or state == State.FINISHED:
		return _blocked(&"battle_not_live", "No live battle to admit into.", {})
	if side != &"ally" and side != &"enemy":
		return _blocked(&"composition", "Unknown side: %s." % side, {"type": &"known_side"})
	if not actor.combat_id.is_empty():
		var existing := _actor_by_id(String(actor.combat_id))
		if existing == actor:
			return _allowed({"already_admitted": true, "combat_id": String(actor.combat_id)})
		if existing != null:
			return _blocked(
				&"composition", "Combat id %s is already taken." % actor.combat_id,
				{"type": &"unique_id"}
			)

	var ordinal := int(_admission_ordinal.get(side, 0))
	_assign_combat_id(actor, side, _encounter_id, ordinal)
	_admission_ordinal[side] = ordinal + 1
	if _actor_by_id(String(actor.combat_id)) != null:
		# A duplicate id would alias two combatants in every id-keyed map at once, silently.
		return _blocked(
			&"composition", "Combat id %s is already taken." % actor.combat_id, {"type": &"unique_id"}
		)

	var group: Array[BattleActor] = allies if side == &"ally" else enemies
	var placed := battlefield.admit_combatant(
		actor, StringName("c:%d,%d,0" % [cell.x, cell.y]), side
	)
	if not bool(placed.get("allowed", false)):
		last_refusal = placed
		return placed
	var seated := _seat_with_admission_guarantee(actor, side)
	if not bool(seated.get("allowed", false)):
		battlefield.remove_combatant(actor)
		last_refusal = seated
		return seated

	var single: Array[BattleActor] = [actor]
	_attach_class_resources(single)
	group.append(actor)
	_apply_balance_band(false)
	return _allowed({
		"combat_id": String(actor.combat_id),
		"side": String(side),
		"position": String(battlefield.position_of(actor)),
		"charge": scheduler.charge_of(actor),
	})


## F0 ruling 6, invariant A1: for any actor admitted mid-session at tick T, at least one
## party-side actor's turn begins strictly between T and that actor's first turn.
##
## `rules.admission_delay` is the default mechanism, not the guarantee — it is a flat CT
## number and a newcomer's speed decides how many ticks that buys. A fast mob admitted during
## an enemy turn can clear a flat delay before any ally acts, which is exactly the case the
## constant was supposed to prevent. So the delay is raised until the projected order actually
## satisfies A1, and the invariant is asserted rather than assumed.
func _seat_with_admission_guarantee(actor: BattleActor, side: StringName) -> Dictionary:
	var delay := maxi(rules.admission_delay if rules != null else 0, 0)
	var seated := scheduler.admit(actor, delay)
	if not bool(seated.get("allowed", false)):
		return seated
	# An ally admitted mid-session is the party; there is nothing to protect it from. With no
	# living ally at all A1 is unsatisfiable, and the battle is over on the next drive anyway.
	if side == &"ally" or not _has_living(allies):
		return seated
	for _attempt in _ADMISSION_ESCALATION_LIMIT:
		if _party_acts_before(actor):
			return seated
		scheduler.remove_participant(actor)
		delay = maxi(delay * 2, 1)
		seated = scheduler.admit(actor, delay)
		if not bool(seated.get("allowed", false)):
			return seated
	var held := _party_acts_before(actor)
	if not held:
		push_warning(
			"Admission invariant A1 unmet for %s after %d escalations; admitted anyway."
			% [actor.display_name, _ADMISSION_ESCALATION_LIMIT]
		)
	assert(held, "Admission invariant A1 violated (F0 ruling 6).")
	return seated


## True when some living ally's turn begins strictly before `actor`'s first projected turn.
## Read from `scheduler.peek_order()`, which projects from the same arithmetic `advance()`
## uses — asking the timeline is the only way this check cannot disagree with resolution.
## The projection is deterministic, so a short peek is a prefix of a long one. Most answers
## sit in the first few turns; projecting 400 turns of a 100-actor session for each admission
## froze a chain-alert hop for seconds (#282). Deepen only while the answer is still open.
func _party_acts_before(actor: BattleActor) -> bool:
	var max_depth := maxi(16, (allies.size() + enemies.size() + 2) * 4)
	var depth := mini(8, max_depth)
	while true:
		var order := scheduler.peek_order(depth)
		for entry: Dictionary in order:
			var next := entry.get("actor") as BattleActor
			if next == actor:
				return false
			if next != null and next.is_alive() and allies.has(next):
				return true
		if depth >= max_depth or order.size() < depth:
			return false
		depth = mini(depth * 2, max_depth)
	return false


## Takes a combatant OUT of a running battle: it fled, or it left the field. Not the same verb
## as `TurnScheduler.release(actor)`, which means "the committed action resolved" — this one is
## the inverse of `admit()`. Death is NOT a release: a downed actor stays in the arrays and is
## filtered by `is_alive()`, which is what lets the ledger and the corpse still find it.
func release(combat_id: StringName) -> Dictionary:
	if state == State.IDLE or state == State.FINISHED:
		return _blocked(&"battle_not_live", "No live battle to release from.", {})
	var actor := _actor_by_id(String(combat_id))
	if actor == null:
		return _blocked(&"unknown_target", "No combatant with id %s." % combat_id, {})
	var side := actor.side
	battlefield.remove_combatant(actor)
	scheduler.remove_participant(actor)
	allies.erase(actor)
	enemies.erase(actor)
	if _last_turn_actor == actor:
		_last_turn_actor = null
	active_ally_index = allies.find(scheduler.active_actor())
	return _allowed({"combat_id": String(combat_id), "from_side": String(side)})


## #668: what `action` costs `actor` on this fight's clock, as "30 CT". The number is the
## scheduler's own quote, so the label and the charge agree.
func cost_text(actor: BattleActor, action: CombatAction) -> String:
	if action == null:
		return ""
	if scheduler == null:
		return CombatRules.default_ct_text(action)
	var amount := scheduler.quote(actor, action)
	return "%d CT" % amount


func active_actor() -> BattleActor:
	if scheduler == null:
		return null
	var actor := scheduler.active_actor()
	active_ally_index = allies.find(actor) if actor != null else -1
	return actor


func action_by_id(action_id: StringName) -> CombatAction:
	return _actions.get(action_id) as CombatAction


func query_action(
	action: CombatAction, target: BattleActor = null, options: Dictionary = {}
) -> Dictionary:
	var actor := active_actor()
	if state != State.ALLY_TURN or actor == null or not actor.is_alive():
		return _blocked(&"turn_state", "No party combatant can act right now.", {})
	return query_action_for(actor, action, target, options)


## The gates `query_action` runs, for any acting combatant: the player's party on its turn, or
## a class-kit enemy on its own (combat polish 2026-11-02). Side words are relative to `actor`:
## an "ally" target is on the actor's side and an "enemy" target is on the other side. Only
## the player's side pays the Soul Gauge.
func query_action_for(
	actor: BattleActor, action: CombatAction, target: BattleActor = null, options: Dictionary = {}
) -> Dictionary:
	if actor == null or not actor.is_alive():
		return _blocked(&"turn_state", "No combatant can act right now.", {})
	if action == null:
		return _blocked(&"action", "Unknown combat action.", {"type": &"known_action"})
	if action.requires_voice:
		var voice_block := CombatInjury.voice_block(actor)
		if not voice_block.is_empty():
			return _blocked(
				&"voice_required",
				"%s needs a voice; %s's %s injury prevents it." % [
					action.display_name, actor.display_name, str(voice_block.get("location_id", "throat")).capitalize().to_lower(),
				],
				{"type": &"intact_voice", "location_id": str(voice_block.get("location_id", "")), "injury_id": str(voice_block.get("injury_id", ""))},
			)
	var aim_location := StringName(str(options.get("aim_location", "")))
	if not aim_location.is_empty():
		if options.has("object_id") or options.has("line_id"):
			return _blocked(&"aim_action", "Anatomical aim requires a creature target.", {})
		var aim := _query_aim(actor, target, action, aim_location)
		if not bool(aim.get("allowed", false)):
			return aim
	if not action.class_resource_action.is_empty():
		# Before #236 a Lensbearer could press Record Name and nothing at all happened;
		# now the button locks with a reason. KitGate is shared with the chargen preview.
		var command_refusal := KitGate.class_command_refusal(
			action, _class_resource_of(actor), actor.display_name
		)
		if not command_refusal.is_empty():
			return _kit_blocked(command_refusal)
	if not action.ancestry_signature.is_empty():
		var signature_gate := _query_signature(actor, action, target)
		if not bool(signature_gate.get("allowed", false)):
			return signature_gate
	var face_gate := _another_face_refusal(actor, target)
	if not face_gate.is_empty():
		return face_gate
	if action.requires_ally_target():
		if target == null or not target.is_alive() or not _friends_of(actor).has(target):
			return _blocked(&"no_target", "%s requires an explicit living ally target." % action.display_name, {"type": &"living_ally"})
	if not action.effect_id.is_empty() or not action.effect_payload.is_empty() or action.targets_cells():
		var effect_gate := _query_effect_gate(actor, action, options)
		if not bool(effect_gate.get("allowed", false)):
			return effect_gate
	if options.has("object_id") or options.has("line_id") or _OBJECT_ONLY_EFFECTS.has(action.effect_id):
		var object_affordability := _can_afford(actor, action)
		if not bool(object_affordability.get("allowed", false)):
			return object_affordability
		return _query_object_action(actor, action, options)
	if action.targets_cells():
		var cell_affordability := _can_afford(actor, action)
		if not bool(cell_affordability.get("allowed", false)):
			return cell_affordability
		if bool(options.get("availability_only", false)):
			# The command rail asks "can this be armed?" before any cell is picked.
			return _allowed({"cells_pending": int(action.effect_payload.get("cell_count", 3))})
		return _query_cell_action(actor, action, options, target)
	if action.targets_any_side():
		if target == null or not target.is_alive() or (not _friends_of(actor).has(target) and not _foes_of(actor).has(target)):
			return _blocked(&"no_target", "%s requires a living creature target." % action.display_name, {"type": &"living_target"})
	if not action.class_resource_action.is_empty():
		if action.requires_enemy_target() and (target == null or not target.is_alive() or not _foes_of(actor).has(target)):
			return _blocked(&"no_target", "%s requires a living enemy target." % action.display_name, {"type": &"living_enemy"})
		var command_gate := _class_resource_of(actor).query_command(
			action.class_resource_action, target.combat_id if target != null else &"",
			action.class_resource_payload,
		)
		if not bool(command_gate.get("allowed", false)):
			return command_gate
		var command_soul := _class_soul_cost(actor, action)
		if _pays_soul(actor) and _soul_meter() < command_soul:
			return _blocked(&"soul", "Requires %d Soul." % int(command_soul), {
				"type": &"soul", "minimum": command_soul,
			})
	var flat_soul := _flat_soul_cost(actor, action)
	if flat_soul > 0.0 and _soul_meter() < flat_soul:
		return _blocked(&"soul", "Requires %d Soul." % int(flat_soul), {
			"type": &"soul", "minimum": flat_soul, "delta": flat_soul - _soul_meter(),
		})
	# `_price_reachable()` skips every gate above for a `_plain_move()`: none of them reads the
	# destination then. A gate that reads `options["destination"]` belongs in `_query_move()`.
	if action.kind == CombatAction.Kind.MOVE:
		return _query_move(actor, action, options)
	var affordability := _can_afford(actor, CalledShot.priced_action(action, aim_location))
	if not bool(affordability.get("allowed", false)):
		return affordability
	if action.requires_enemy_target():
		var targeting := battlefield.target_query(actor, target, action.target_profile)
		if not bool(targeting.get("allowed", false)):
			return targeting
	if action.requires_ally_target() and action.class_resource_action.is_empty() and target != actor:
		var ally_sight := battlefield.line_of_sight(actor, target)
		if not bool(ally_sight.get("allowed", false)):
			return ally_sight
	if action.targets_any_side() and target != actor:
		var any_sight := battlefield.line_of_sight(actor, target)
		if not bool(any_sight.get("allowed", false)):
			return any_sight
	if target != null and (not action.effect_id.is_empty() or action.effect_payload.has("range")):
		var effect_targeting := _query_effect_target(actor, target, action)
		if not bool(effect_targeting.get("allowed", false)):
			return effect_targeting
	if action.kind == CombatAction.Kind.DEFINING_STRIKE:
		var defining_gate := _query_defining_strike(
			target, StringName(options.get("weakness_id", ""))
		)
		if not bool(defining_gate.get("allowed", false)):
			return defining_gate
		var resolution_options := options.duplicate(true)
		resolution_options.merge({
			"weakness": defining_gate.get("weakness", {}).duplicate(true),
			"seed": _sequence,
			"ability_id": String(action.id),
			"battle_id": String(_encounter_id),
		}, true)
		var resolution_gate := _query_attack_resolution(
			actor, target, action, resolution_options
		)
		if not bool(resolution_gate.get("allowed", false)):
			return resolution_gate
		defining_gate.merge(resolution_gate, true)
		return defining_gate
	if action.kind == CombatAction.Kind.CAST:
		return _query_cast(actor, target, action, options)
	if action.kind == CombatAction.Kind.ATTACK:
		if action.spell and target != null:
			# An authored spell card resolves like a loadout cast: fizzle and Breath come from the
			# same Resolution call, so the Soul-after-Breath refusal surfaces here, before commit.
			var spell_gate := _query_attack_resolution(actor, target, action, options)
			if not bool(spell_gate.get("allowed", false)):
				return spell_gate
			var spell_resolution: Dictionary = spell_gate["resolution"]
			var spell_soul := 0.0
			for write: Dictionary in spell_resolution.get("writes", []):
				if StringName(str(write.get("kind", ""))) == &"soul_meter":
					spell_soul = -float(write.get("delta", 0.0))
			spell_gate["breath_cost"] = _breath_cost_for(actor, action.breath_cost)
			spell_gate["soul_cost"] = spell_soul
			return spell_gate
		return _query_attack_resolution(actor, target, action, options)
	return _allowed()


func submit_action(
	action_id: StringName, target: BattleActor = null, options: Dictionary = {}
) -> Dictionary:
	_begin_work(true)
	var action := action_by_id(action_id)
	if action != null and action.requires_enemy_target() and target == null:
		target = _first_living(enemies)
	var query := query_action(action, target, options)
	if not bool(query.get("allowed", false)):
		last_refusal = query.duplicate(true)
		_emit_event(&"action_refused", active_actor(), target, {"action_id": action_id, "reason": query})
		return query
	var actor := active_actor()
	if target != null and target != actor:
		# FR-105a, as enemies and AUTO do: the order turns its user to whom it names.
		_face_toward(actor, target)
	var outcome := _commit_for(actor, action, target, options, query)
	if bool(outcome.get("_commit_refused", false)):
		outcome.erase("_commit_refused")
		return outcome
	if action.kind == CombatAction.Kind.RESOLUTION:
		_finish(ResultState.VICTORY, action.outcome_id)
		return _allowed(outcome)
	_drive_scheduler()
	return _allowed(outcome)


## Commits and resolves an action `query_action_for` already allowed, for any actor, and emits
## its event. It never drives the scheduler: the player's submit does that afterwards, and a
## class-kit enemy is already inside the drive loop. Returns the outcome, or the scheduler's
## refusal (with "allowed": false) when the commit itself is refused.
func _commit_for(
	actor: BattleActor, action: CombatAction, target: BattleActor, options: Dictionary, query: Dictionary
) -> Dictionary:
	var action_id := action.id
	var committed_action := _priced_move_action(action, query, options, actor)
	committed_action = CalledShot.priced_action(
		committed_action, StringName(str(options.get("aim_location", "")))
	)
	committed_action = _priced_signature_action(actor, committed_action)
	var commit_result := scheduler.commit(actor, committed_action)
	if not bool(commit_result.get("allowed", false)):
		# query_action() already validated affordability via the same gate, so this is a
		# defensive re-check (e.g. a race between query and submit), not duplicated UX.
		last_refusal = commit_result.duplicate(true)
		_emit_event(&"action_refused", actor, target, {"action_id": action_id, "reason": commit_result})
		var refused := commit_result.duplicate(true)
		refused["_commit_refused"] = true
		return refused
	var flat_soul := _flat_soul_cost(actor, committed_action)
	if flat_soul > 0.0:
		_set_soul_meter(_soul_meter() - flat_soul, "battle:soul_cost:%s" % action_id)
	var resolved_options := options.duplicate(true)
	# Hold the Door: the attack aimed at a guarded ally lands on its Ghorr. The query resolved it
	# against the ally, so the commit resolves it again against the Ghorr, as a plain blow (an
	# aim at the ally's body does not carry over). PROVISIONAL reading.
	var warden := _door_warden(actor, target, committed_action)
	if warden != target:
		_take_the_door(actor, target, warden)
		target = warden
		query = {}
		resolved_options.erase("aim_location")
	if query.has("resolution"):
		resolved_options["_resolution"] = query["resolution"]
		resolved_options["_resolution_context"] = query.get("context", {})
	if query.has("object"):
		resolved_options["_object"] = query["object"]
	if query.has("cells"):
		resolved_options["_cells"] = query["cells"]
		if target != null:
			resolved_options["_target_id"] = String(target.combat_id)
	if bool(committed_action.effect_payload.get("refrain_use", false)):
		# The proposed spent-use rule: the allowance is consumed at commit, fizzle or not.
		_refrain_uses[String(actor.combat_id)] = int(_refrain_uses.get(String(actor.combat_id), 0)) + 1
	if committed_action.kind == CombatAction.Kind.PASS and not committed_action.class_resource_action.is_empty():
		var command_soul := _class_soul_cost(actor, committed_action)
		if command_soul > 0.0 and _pays_soul(actor):
			_set_soul_meter(
				_soul_meter() - command_soul, "battle:soul_cost:%s" % committed_action.id
			)
		_class_resource_of(actor).execute_command(
			committed_action.class_resource_action,
			target.combat_id if target != null else &"",
			committed_action.class_resource_payload.duplicate(true),
		)
	var outcome := _apply_action(actor, target, committed_action, resolved_options)
	release_accord_context(actor)
	_finish_hold_turn(actor)
	_check_holds()
	outcome["action_id"] = action.id
	if options.has("aim_location") and not str(options["aim_location"]).is_empty():
		outcome["aim_location"] = str(options["aim_location"])
	outcome["verb"] = action.verb
	outcome["ap_cost"] = committed_action.ap_cost
	outcome["ct_spent"] = int(commit_result.get("ct_spent", 0))
	outcome["ap_remaining"] = actor.action_points
	outcome["charge_remaining"] = int(commit_result.get("charge", 0))
	_emit_event(&"action_resolved", actor, target, outcome)
	last_refusal.clear()
	scheduler.release(actor)
	return outcome


func submit_speech(
	action_id: StringName, check_result: Dictionary, option: CombatSpeechOption
) -> Dictionary:
	_begin_work(true)
	var action := action_by_id(action_id)
	var query := query_action(action)
	if not bool(query.get("allowed", false)):
		last_refusal = query.duplicate(true)
		_emit_event(&"action_refused", active_actor(), null, {"action_id": action_id, "reason": query})
		return query
	if action.verb != CombatAction.Verb.SPEECH:
		var wrong_verb := _blocked(
			&"action_verb",
			"Only a declared speech verb can resolve a combat speech check.",
			{"type": &"verb", "required": CombatAction.Verb.SPEECH},
		)
		last_refusal = wrong_verb.duplicate(true)
		_emit_event(
			&"action_refused", active_actor(), null, {"action_id": action_id, "reason": wrong_verb}
		)
		return wrong_verb
	var option_refusal := option.validation_refusal() if option != null else _blocked(
		&"speech_option", "Unknown combat speech option.", {"type": &"known_speech_option"}
	)
	if not bool(option_refusal.get("allowed", false)):
		last_refusal = option_refusal.duplicate(true)
		_emit_event(
			&"action_refused",
			active_actor(),
			null,
			{"action_id": action_id, "reason": option_refusal},
		)
		return option_refusal

	var actor := active_actor()
	var commit_result := scheduler.commit(actor, action)
	if not bool(commit_result.get("allowed", false)):
		last_refusal = commit_result.duplicate(true)
		_emit_event(&"action_refused", actor, null, {"action_id": action_id, "reason": commit_result})
		return commit_result
	var succeeded := bool(check_result.get("success", false))
	var outcome: Dictionary = {
		"action_id": action.id,
		"verb": action.verb,
		"ap_cost": action.ap_cost,
		"ct_spent": int(commit_result.get("ct_spent", 0)),
		"ap_remaining": actor.action_points,
		"charge_remaining": int(commit_result.get("charge", 0)),
		"speech_option_id": option.id,
		"speech_outcome": option.outcome_name(),
		"outcome_id": option.outcome_id,
		"check": check_result.duplicate(true),
		"success": succeeded,
		"damage": 0,
		"message": option.success_message if succeeded else option.failure_message,
	}
	if succeeded:
		outcome.merge(_apply_speech_composition(actor, option), true)
	_emit_event(&"action_resolved", actor, null, outcome)
	last_refusal.clear()
	scheduler.release(actor)

	if succeeded and (
		option.outcome == CombatSpeechOption.Outcome.END or not _has_living(enemies)
	):
		_finish(ResultState.VICTORY, option.outcome_id)
		return _allowed(outcome)
	_drive_scheduler()
	return _allowed(outcome)


func end_turn() -> bool:
	if state != State.ALLY_TURN or active_actor() == null:
		return false
	_begin_work(true)
	var actor := active_actor()
	# Yield before publishing the end-of-turn transition. Charge time can refuse a third
	# consecutive wait, in which case the ready actor must remain in control and act.
	var yield_result := scheduler.yield_turn(actor)
	if not bool(yield_result.get("allowed", false)):
		last_refusal = yield_result.duplicate(true)
		_emit_event(&"action_refused", actor, null, {"action_id": &"", "reason": yield_result})
		return false
	_finish_hold_turn(actor)
	last_refusal.clear()
	_emit_event(
		&"turn_ended",
		actor,
		null,
		{
			"ap_remaining": actor.action_points,
			"charge_remaining": scheduler.charge_of(actor),
		},
	)
	# Forfeits whatever resource remains — a no-op if there is nothing left to give up. This
	# is the ONLY place a turn is yielded voluntarily; a turn that already spent its action
	# via submit_action() is advanced by _drive_scheduler() below without yielding, so a
	# charge-time actor with banked overflow is not made to give it up just because it acted.
	_drive_scheduler()
	return true


func force_finish(result_state: ResultState, outcome_id: StringName) -> void:
	_finish(result_state, outcome_id)


func shift_balance(amount: int) -> void:
	_change_balance(amount)


func apply_balance_effect(parameters: Dictionary, actor: BattleActor = null) -> Dictionary:
	if (
		str(parameters.get("balance_gauge", "")) != "exact_center"
		or str(parameters.get("lock_until", "")) != "end_of_next_round"
	):
		return _blocked(&"balance_effect", "Unsupported Balance Gauge effect.", {})
	var previous := balance
	balance = 0
	threshold_effects_suppressed = bool(parameters.get("suppress_threshold_effects", false))
	balance_lock_until_round = round_number + 1
	_apply_balance_band()
	if previous != balance:
		_emit_event(
			&"balance_changed",
			actor,
			null,
			{"balance": balance, "delta": balance - previous, "band_id": balance_band_id},
		)
	_emit_event(
		&"balance_locked",
		actor,
		null,
		{
			"balance": balance,
			"until_round": balance_lock_until_round,
			"threshold_effects_suppressed": threshold_effects_suppressed,
		},
	)
	return _allowed({"balance": balance, "until_round": balance_lock_until_round})


func snapshot() -> Dictionary:
	return {
		"state": state,
		"encounter_id": _encounter_id,
		"fight_seed": fight_seed,
		"round": round_number,
		"balance": balance,
		"revealed_until_round": revealed_until_round,
		"concealed_until_round": concealed_until_round,
		"zone_boundaries_open_until_round": zone_boundaries_open_until_round,
		"balance_band_id": balance_band_id,
		"balance_lock_until_round": balance_lock_until_round,
		"threshold_effects_suppressed": threshold_effects_suppressed,
		"active_actor_id": active_actor().combat_id if active_actor() else &"",
		"allies": _frozen(_actor_snapshots(allies)),
		"enemies": _frozen(_actor_snapshots(enemies)),
		# #612: surrendered enemies, out of the fight but still on the field (kneeling, or killed
		# where they knelt). A spared one has left and is not listed.
		"kneeling": _frozen(_kneeling_snapshots()),
		"tiles": _tile_snapshots(),
		"weather": _weather_snapshot(),
		"turn_order": _frozen(_turn_order_snapshot()),
		"movement": _movement_snapshot(),
		"deferred": deferred_entries(),
		"fire": {"lines": fire.snapshot(), "marks": _marks_snapshot()},
		"materials": material.snapshot(),
		"holds": _holds.duplicate(true),
		"light": {"fields": _light_snapshot(), "shrouds": _shroud_snapshot()},
	}


## Additive UI query surface for a selected destination. The result uses the battlefield's
## refusal taxonomy and includes the exact CT quote submit_action() will commit.
func move_query(destination: StringName) -> Dictionary:
	return query_action(action_by_id(ACTION_MOVE), null, {"destination": destination})


func _movement_snapshot() -> Dictionary:
	var actor := active_actor()
	var action := action_by_id(ACTION_MOVE)
	if actor == null or action == null or battlefield == null:
		return {}
	var capabilities: Dictionary = battlefield.capabilities()
	if not bool(capabilities.get("cells", false)) or state != State.ALLY_TURN:
		return {}
	var raw_budget := _move_budget(actor)
	return {
		"action_id": ACTION_MOVE,
		"per_cell_ap_cost": maxi(1, action.ap_cost),
		"remaining_ap": actor.action_points,
		"ct_budget": raw_budget,
		"reachable": _snapshot_reach(actor, raw_budget),
	}


## The snapshot's `reachable`: inside a reach memo the memo's rows, as before; otherwise the
## cached, read-only rows themselves (#642 H1).
func _snapshot_reach(actor: BattleActor, raw_budget: int) -> Array[Dictionary]:
	if not _reach_memo.is_empty():
		return _reachable_for(actor, raw_budget)
	return _cached_reach(actor, raw_budget)


## The actor's move budget in path cost units, before injuries.
func _move_budget(actor: BattleActor) -> int:
	# The budget is the actor's banked charge (owner ruling 2026-10-10, #281 G6a). A scheduler
	# that prices moves by charge exposes `move_ct_budget()`, so the controller never names a
	# concrete scheduler.
	if scheduler != null and scheduler.has_method("move_ct_budget"):
		return int(scheduler.call("move_ct_budget", actor))
	return 0


## `begin_reach_memo()`'s stands: `{actor_id, budget, rows}`, or empty.
var _reach_memo: Dictionary = {}


## While a caller plans many walk-ins for one actor on a board nothing changes (KitAI tries
## every attack against the nearest foes), the stands it can reach are the same for each try:
## `_reachable_for()` prices them once. Nothing may move between begin and end. On hexes a
## turn's reach holds about three times the stands, and pricing them again for every try was
## most of an AI turn (owner item 34).
func begin_reach_memo() -> void:
	_reach_memo = {"rows": {}}


func end_reach_memo() -> void:
	_reach_memo = {}


## Every destination `actor` can afford to walk to now, each priced by the same move gate a
## submit runs: `{destination, ap_cost, ct_cost, path, path_cells}`. The rows are read-only
## (they are `_cached_reach()`'s); the array is the caller's own.
func _reachable_for(actor: BattleActor, raw_budget: int) -> Array[Dictionary]:
	if not _reach_memo.is_empty() and actor != null:
		var key := "%s|%d" % [actor.combat_id, raw_budget]
		var rows: Dictionary = _reach_memo["rows"]
		if not rows.has(key):
			rows[key] = _cached_reach(actor, raw_budget)
		return (rows[key] as Array[Dictionary]).duplicate()
	return _cached_reach(actor, raw_budget).duplicate()


## `_cached_reach()`'s stands per actor id: `{key, stamp, rows}`.
var _reach_cache: Dictionary = {}
## What the last `_price_reachable()` read from the board: the battlefield's path memo stamp, or
## `{"board_free": true}` when it refused every stand without searching.
var _last_reach_stamp: Dictionary = {}


## `_price_reachable()`, priced once per board state instead of once per event (#642 H1). With
## 99 hostiles on the field, pricing the active ally's stands took 54–60 ms, and every event of
## an ally turn did it again for its snapshot. The rows are kept while `_reach_key()` is
## unchanged and no write has touched a cell their search read (the battlefield's
## `reach_stamp_current()`), and handed out read-only, so no reader can change what the next
## one reads.
func _cached_reach(actor: BattleActor, raw_budget: int) -> Array[Dictionary]:
	var key := _reach_key(actor, raw_budget)
	if key.is_empty():
		return _frozen(_price_reachable(actor, raw_budget))
	var entry: Dictionary = _reach_cache.get(actor.combat_id, {})
	if not entry.is_empty() and entry["key"] == key and _reach_stamp_current(entry["stamp"]):
		return entry["rows"]
	_last_reach_stamp = {}
	var rows := _frozen(_price_reachable(actor, raw_budget))
	_reach_cache[actor.combat_id] = {"key": key, "stamp": _last_reach_stamp, "rows": rows}
	_last_reach_stamp = {}
	return rows


func _reach_stamp_current(stamp: Dictionary) -> bool:
	if bool(stamp.get("board_free", false)):
		return true
	return bool(battlefield.call("reach_stamp_current", stamp))


## Everything the move gate reads when it prices `actor`'s stands, apart from the board cells
## its search read (those are the stamp's): the actor's own cell, life, injuries and banked AP
## or charge, whether the scheduler lets it act, and the move's prices. Empty when the
## battlefield cannot stamp what a search read; nothing is cached then.
func _reach_key(actor: BattleActor, raw_budget: int) -> Array:
	if (
		actor == null or battlefield == null or not battlefield.has_method("path_memo_stamp")
		or not battlefield.has_method("reach_stamp_current")
	):
		return []
	var action := action_by_id(ACTION_MOVE)
	return [
		raw_budget,
		battlefield.get_instance_id(),
		battlefield.position_of(actor),
		actor.is_alive(),
		actor.injuries.duplicate(true),
		actor.action_points,
		scheduler.get_instance_id() if scheduler != null else 0,
		scheduler.charge_of(actor) if scheduler != null else 0,
		bool(scheduler.can_act(actor).get("allowed", false)) if scheduler != null else false,
		action.get_instance_id() if action != null else 0,
		action.ap_cost if action != null else 0,
		rules.move_ct_cost if rules != null else 0,
	]


func _price_reachable(actor: BattleActor, raw_budget: int) -> Array[Dictionary]:
	var reachable: Array[Dictionary] = []
	var action := action_by_id(ACTION_MOVE)
	if actor == null or action == null or battlefield == null:
		return reachable
	# Every quote below ends at `_can_afford()`, whose first gate is the scheduler's can_act():
	# an actor that may not act (a yielded ally, mid-turn_ended) can afford no stand. Searching
	# them all to refuse each one was a whole pricing per such event (#642).
	if scheduler != null and not bool(scheduler.can_act(actor).get("allowed", false)):
		_last_reach_stamp = {"board_free": true}
		return reachable
	var ct_budget := int(float(raw_budget) / maxf(_move_cost_multiplier(actor), 0.01))
	# Every quote below starts from the actor's cell: one shared search, not one per cell (#282).
	var memo := battlefield.has_method("begin_path_memo")
	if memo:
		battlefield.call("begin_path_memo", actor, ct_budget)
	_move_quotes.clear()
	_move_quotes_action = action
	_walk_cells_known = memo and battlefield.has_method("memo_walk_cells")
	# A plain move's gates ahead of the walk answer the same for every stand: a living actor
	# passes them all (`_plain_move()`), so each stand asks only the walk and its price.
	var plain := _plain_move(action) and actor.is_alive()
	var walks: Variant = (
		battlefield.call("memo_reach_walks", actor, ct_budget)
		if plain and memo and _walk_cells_known and battlefield.has_method("memo_reach_walks")
		else null
	)
	var destinations: Array[StringName] = []
	if walks != null:
		_price_walks(actor, action, walks as Array, reachable)
	else:
		destinations = battlefield.reachable_positions(actor, ct_budget)
	for destination: StringName in destinations:
		var options := {"destination": destination}
		var query := (
			_query_move(actor, action, options) if plain
			else query_action_for(actor, action, null, options)
		)
		if not bool(query.get("allowed", false)):
			continue
		var path: Array = query.get("path", [])
		var row := {
			"destination": destination,
			"ap_cost": int(query.get("ap_cost", 0)),
			"ct_cost": int(query.get("ct_cost", 0)),
			# A read-only path is the search's own walk: shared, as every row is frozen (#642).
			"path": path if path.is_read_only() else path.duplicate(),
			"path_cells": _describe_path_cells(path),
		}
		_freeze(row)
		reachable.append(row)
	_move_quotes.clear()
	_move_quotes_action = null
	_walk_cells_known = false
	_path_cell_memo.clear()
	if memo:
		if battlefield.has_method("path_memo_stamp"):
			_last_reach_stamp = battlefield.call("path_memo_stamp")
		battlefield.call("end_path_memo")
	return reachable


## `_price_reachable()`'s loop for a plain move, fed the memo search's walks
## (`memo_reach_walks()`): every stand there passed `move_query()`, so each asks only its
## price, and its row carries the walk's own path and cells. The rows are the ones the
## per-stand `_query_move()` loop builds, in the same order (#642).
func _price_walks(
	actor: BattleActor, action: CombatAction, walks: Array, reachable: Array[Dictionary]
) -> void:
	for entry: Array in walks:
		var destination: StringName = entry[0]
		var quote := _quote_move(
			action, {"ct_cost": entry[1]}, {"destination": destination}, actor
		)
		if not bool((quote["affordability"] as Dictionary).get("allowed", false)):
			continue
		var row := {
			"destination": destination,
			"ap_cost": int(quote["ap_cost"]),
			"ct_cost": int(quote["ct_cost"]),
			"path": entry[2],
			"path_cells": entry[3],
		}
		row.make_read_only()
		reachable.append(row)


## Refusals a walk can cure: out of reach, not adjacent, blocked sight, too high, wrong side.
const _APPROACHABLE_REFUSALS: Array[StringName] = [
	&"position", &"blocked_by_range", &"blocked_by_elevation", &"blocked_by_obstacle",
	&"blocked_by_occupancy", &"facing",
]


## Combat polish 2026-11-02 (owner: "click on a target outside melee range and have the unit
## walk up adjacent and attack"), under charge time by owner item 59 (a), 2026-12-11. When
## `action` on `target` is refused only for where `actor` stands, this finds the cheapest
## reachable cell from which every gate `query_action_for` runs passes. One order when the
## banked charge covers walk plus action; otherwise a refusal naming both prices. Only the
## player's side asks (`approach_query`); enemy and kit planners do not use it yet (#605).
## Returns {} when no walk is needed or none can help, or `{allowed: true, destination, cell,
## path_cells, move_ct, action_ct, total_ct, remaining_ct, charge}`; or blocked_by
## `approach_ct` with those prices.
func approach_plan_ct(
	actor: BattleActor, action: CombatAction, target: BattleActor, options: Dictionary = {}
) -> Dictionary:
	if actor == null or action == null or target == null or battlefield == null or rules == null:
		return {}
	if not bool(battlefield.capabilities().get("cells", false)):
		return {}
	if action.kind == CombatAction.Kind.MOVE or action.targets_cells() or target == actor:
		return {}
	var direct := query_action_for(actor, action, target, options)
	if bool(direct.get("allowed", false)):
		return {}
	if not _APPROACHABLE_REFUSALS.has(StringName(str(direct.get("blocked_by", "")))):
		return {}
	var action_ct := rules.charge_cost_for(
		CalledShot.priced_action(action, StringName(str(options.get("aim_location", ""))))
	)
	var banked := int(scheduler.call("charge_of", actor)) if scheduler.has_method("charge_of") else 0
	var rows := _reachable_for(actor, _move_budget(actor))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("ct_cost", 0)) != int(b.get("ct_cost", 0)):
			return int(a.get("ct_cost", 0)) < int(b.get("ct_cost", 0))
		var a_len := (a.get("path_cells", []) as Array).size()
		var b_len := (b.get("path_cells", []) as Array).size()
		if a_len != b_len:
			return a_len < b_len
		return String(a["destination"]) < String(b["destination"])
	)
	for row: Dictionary in rows:
		var described: Dictionary = battlefield.describe_position(StringName(row["destination"]))
		if not described.has("cell"):
			continue
		var cell: Vector2i = described["cell"]
		battlefield.probe_cell(actor, cell)
		var gate := query_action_for(actor, action, target, options)
		battlefield.clear_probe(actor)
		if not bool(gate.get("allowed", false)):
			continue
		# The cheapest stand that allows the action: every later one costs as much or more.
		var move_ct := int(row.get("ct_cost", 0))
		var entry := {
			"destination": row["destination"], "cell": {"x": cell.x, "y": cell.y},
			"path_cells": row.get("path_cells", []), "move_ct": move_ct, "action_ct": action_ct,
			"total_ct": move_ct + action_ct, "charge": banked,
		}
		if move_ct + action_ct <= banked:
			entry["remaining_ct"] = banked - move_ct - action_ct
			entry["needs_move"] = true
			return _allowed(entry)
		var refusal := _blocked(
			&"approach_ct",
			"Move %d + %s %d = %d charge; %d banked." % [
				move_ct, action.display_name, action_ct, move_ct + action_ct, banked,
			],
			{"type": &"ct", "required": move_ct + action_ct, "available": banked},
		)
		refusal.merge(entry)
		return refusal
	if StringName(str(direct.get("blocked_by", ""))) in [&"position", &"blocked_by_range"]:
		return _blocked(
			&"approach_out_of_reach", "%s is out of reach this turn." % target.display_name, {"type": &"reach"},
		)
	return {}


## The player's side of `approach_plan_ct`: the active party member, on its turn, with the forecast
## it would see from the destination (`forecast` and `context`, for the hover quote).
func approach_query(action: CombatAction, target: BattleActor, options: Dictionary = {}) -> Dictionary:
	var actor := active_actor()
	if state != State.ALLY_TURN or actor == null:
		return {}
	var plan := approach_plan_ct(actor, action, target, options)
	if not bool(plan.get("allowed", false)):
		return plan
	var cell := Vector2i(int(plan["cell"]["x"]), int(plan["cell"]["y"]))
	battlefield.probe_cell(actor, cell)
	plan["forecast"] = forecast_action(action, target, options)
	plan["context"] = forecast_context(actor, target, action, options)
	battlefield.clear_probe(actor)
	return plan


## Walk into reach, then act, as one order. Falls through to submit_action when no walk is
## needed. The walk resolves first (its own beat, holds and hazards included); the action is
## then re-queried from where the unit really stands, so anything the walk changed is honoured.
func submit_approach(action_id: StringName, target: BattleActor, options: Dictionary = {}) -> Dictionary:
	var actor := active_actor()
	var action := action_by_id(action_id)
	var plan := approach_query(action, target, options)
	if plan.is_empty():
		return submit_action(action_id, target, options)
	if not bool(plan.get("allowed", false)):
		last_refusal = plan.duplicate(true)
		_emit_event(&"action_refused", actor, target, {"action_id": action_id, "reason": plan})
		return plan
	# Owner item 59 (a): under charge time the walk takes the unit under READY_AT, so the
	# scheduler holds its turn for the action the plan has already priced.
	var holds := plan.has("total_ct") and scheduler.has_method("hold_turn")
	if holds:
		scheduler.call("hold_turn", actor)
	var moved := submit_action(ACTION_MOVE, null, {"destination": plan["destination"]})
	if not bool(moved.get("allowed", false)):
		_release_turn_hold(actor, holds)
		return moved
	if state != State.ALLY_TURN or active_actor() != actor or not actor.is_alive():
		_release_turn_hold(actor, holds)
		return _blocked(
			&"approach_interrupted",
			"%s's walk ended before %s." % [actor.display_name, action.display_name],
			{"type": &"turn"},
		)
	var acted := submit_action(action_id, target, options)
	if not bool(acted.get("allowed", false)):
		_release_turn_hold(actor, holds)
	return acted


## A walk-in hold the action did not spend ends here; when the walk alone left the unit under
## READY_AT the turn passes on, as after any walk that spent the turn.
func _release_turn_hold(actor: BattleActor, holds: bool) -> void:
	if not holds:
		return
	scheduler.call("release_hold", actor)
	if state == State.ALLY_TURN and not bool(scheduler.can_act(actor).get("allowed", false)):
		_drive_scheduler()


func _turn_order_snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if scheduler == null:
		return result
	# The AP scheduler exposes the complete living-round order (acted actors included);
	# CT keeps the forecast-depth view. Region E must never lose an actor mid-round.
	var order: Array[Dictionary]
	if scheduler.has_method("round_overview"):
		order = scheduler.round_overview()
	else:
		order = scheduler.peek_order(8)
	var shown_once: Dictionary = {}
	for entry: Dictionary in order:
		var actor := entry.get("actor") as BattleActor
		if actor == null:
			continue
		# Schedulers build fresh flat entries for every call; a shallow copy keeps theirs intact.
		var row := entry.duplicate()
		row.erase("actor")
		row["actor_id"] = actor.combat_id
		row["display_name"] = actor.display_name
		# #285 slice 5: a read enemy's NEXT marker carries its locked intent (region E shows it);
		# the lock is one turn, so later CT forecast entries stay plain.
		if _locked_intents.has(actor.combat_id) and not shown_once.has(actor.combat_id):
			shown_once[actor.combat_id] = true
			row["intent"] = shown_intent(actor)
		result.append(row)
	return result


## Keep the complete replay payload without allocating persistent state for untouched cells.
## Weather only changes already-charged cells, so untouched cells remain neutral.
func _tile_snapshots() -> Array[Dictionary]:
	if battlefield == null:
		return []
	var terrain_rows := battlefield.tiles_snapshot()
	if not (
		is_same(terrain_rows, _tiles_cache_terrain) and _tiles_cache_encounter == _encounter_id
		and not _tiles_cache.is_empty()
	):
		return _build_tile_snapshots(terrain_rows)
	# No TileState anywhere was created or written, and none was dropped: nothing changed (#642).
	if TileState.write_count == _tiles_cache_write_count \
			and _tile_by_cell.size() == _tiles_cache_tiles.size():
		return _tiles_cache
	return _patch_tile_snapshots(terrain_rows)


func _build_tile_snapshots(terrain_rows: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var index: Dictionary = {}
	var neutral: Dictionary = TileState.create(_encounter_id, 0, 0).to_dict()
	for terrain: Dictionary in terrain_rows:
		var cell := Vector2i(int(terrain.get("x", 0)), int(terrain.get("y", 0)))
		if index.has(cell):
			(index[cell] as Array).append(result.size())
		else:
			index[cell] = [result.size()]
		var tile: TileState = _tile_by_cell.get(cell)
		if tile != null:
			result.append(tile.to_dict())
		else:
			var data: Dictionary = neutral.duplicate()
			data["x"] = cell.x
			data["y"] = cell.y
			data["height_delta"] = int(terrain.get("height_delta", 0))
			data["cover"] = bool(terrain.get("cover", false))
			result.append(data)
	for data: Dictionary in result:
		data.make_read_only()
	result.make_read_only()
	_tiles_cache = result
	_tiles_cache_terrain = terrain_rows
	_tiles_cache_encounter = _encounter_id
	_tiles_cache_index = index
	_tiles_cache_tiles.clear()
	for cell: Vector2i in _tile_by_cell:
		var tile: TileState = _tile_by_cell[cell]
		_tiles_cache_tiles[cell] = [tile, tile.revision]
	_tiles_cache_write_count = TileState.write_count
	return result


## The cache with the rows of new or written tiles rebuilt: a TileState write touches a
## handful of the 4,900 rows, and rebuilding all of them was ~46 ms per weather measure or
## tile touch (#642). Each row is the dict `_build_tile_snapshots()` would give it. A tile that
## left `_tile_by_cell` (a reset) rebuilds everything.
func _patch_tile_snapshots(terrain_rows: Array[Dictionary]) -> Array[Dictionary]:
	var changed: Array[Vector2i] = []
	for cell: Vector2i in _tile_by_cell:
		var tile: TileState = _tile_by_cell[cell]
		var seen: Array = _tiles_cache_tiles.get(cell, [])
		if seen.is_empty() or not is_same(seen[0], tile) or int(seen[1]) != tile.revision:
			changed.append(cell)
	if _tile_by_cell.size() - _count_new(changed) != _tiles_cache_tiles.size():
		return _build_tile_snapshots(terrain_rows)
	_tiles_cache_write_count = TileState.write_count
	if changed.is_empty():
		return _tiles_cache
	var result: Array[Dictionary] = []
	for cell: Vector2i in changed:
		var tile: TileState = _tile_by_cell[cell]
		_tiles_cache_tiles[cell] = [tile, tile.revision]
		for row_index: int in _tiles_cache_index.get(cell, []):
			var data := tile.to_dict()
			# A write that left the values as they were keeps the cached list, as before.
			if data == _tiles_cache[row_index]:
				continue
			if result.is_empty():
				result = _tiles_cache.duplicate()
			data.make_read_only()
			result[row_index] = data
	if result.is_empty():
		return _tiles_cache
	result.make_read_only()
	_tiles_cache = result
	return result


## How many of `cells` the cache has never seen a tile for.
func _count_new(cells: Array[Vector2i]) -> int:
	var count := 0
	for cell: Vector2i in cells:
		if not _tiles_cache_tiles.has(cell):
			count += 1
	return count


func _weather_snapshot() -> Dictionary:
	var data := weather.to_dict()
	data["tick"] = scheduler.tick_count() if scheduler != null else 0
	if weather.element_id != Weather.UNCHARGED:
		data["gains"] = String(weather.element_id)
		data["drains"] = String(_clash_of(weather.element_id))
	return data


## Placeholder Wheel element substituted when an authored `CombatAction` leaves `element_id`
## empty (issue #142 follow-up). `Resolution.resolve()` requires the ability side to name a real
## Wheel element — an empty one blocks with `&"unknown_element"` — but `BattleActor.element_id`
## (the TARGET side) is left empty by default and resolves to `ElementMatrix`'s neutral
## `IDENTITY_ROW` (×1.0) for any attack element. So which real element an unauthored ability is
## "wearing" is inert until a real per-unit attunement is authored on the target: any fixed
## choice here reproduces the same ×1.0 multiplier as before this wiring existed. This is NOT a
## balance or lore decision — it exists only so the resolver's schema-validity check has
## something to validate against.
const _UNAUTHORED_ELEMENT_ID := &"sul"


## Routes live combat damage through the pure `Resolution.resolve()` (globals/combat/resolution.gd,
## #142) instead of standalone arithmetic, while keeping the RPG stat layer (attack/defense/
## flank/cover) this file already owns. The split:
##   - Attacker-side power modifiers (base attack, authored power bonus, flank, Order/Chaos
##     damage_bonus) feed `ability.power`, so they flow through Resolution's
##     `power × attack_scale × element_matrix × facing × tile_charge` chain.
##   - Target-side mitigation (defense, defense_bonus, cover) is subtracted from Resolution's
##     result afterward, exactly as it was subtracted before this change — Resolution has no
##     defense-stat concept of its own (it is the Elements & Music resolver, not the RPG stat
##     system), so this file keeps owning that term rather than inventing one inside Resolution.
## `battle_id`/`tick`/tile-state/weather context stay neutral. Grid-capable callers provide the
## FR-105a height/facing context; zone combat keeps its existing additive flank behavior.
static func calculate_damage(
	attacker: BattleActor,
	target: BattleActor,
	power_bonus: int,
	_alignment_shift: int,
	_current_balance: int,
	flank_bonus: int = 0,
	cover_bonus: int = 0,
	ability_element_id: StringName = &"",
	ability_magnitude: StringName = &"note",
	seed: int = 0,
	positional_context: Dictionary = {},
	resolution_context: Dictionary = {},
) -> int:
	var element_id := ability_element_id
	if String(element_id).is_empty():
		element_id = _UNAUTHORED_ELEMENT_ID
	var power := (
		attacker.effective_attack()
		+ power_bonus
		+ flank_bonus
		+ int(attacker.balance_effects.get("damage_bonus", 0))
	)
	var unit_context := {
			"id": String(attacker.combat_id),
			"attack_scale": attacker.attack_scale,
			# To-hit (#169 ruling): grid callers supply positional context and opt in; zone
			# combat keeps its legacy auto-hit behavior.
			"to_hit_enabled": not positional_context.is_empty(),
			"tick": int(seed),
			"alacrity": attacker.attribute_value(&"alacrity"),
			# #209: tile/weather terms ride the same positional channel. Absent keys
			# resolve to Resolution's neutral terms (uncharged tiles, no weather).
			"tile_state": positional_context.get("source_tile", {}),
			"weather": positional_context.get("weather", {}),
			"aftertones": attacker.aftertones.duplicate(true),
			"tempo": attacker.tempo,
			"last_cast_element": attacker.last_cast_element,
			"hit": bool(attacker.defining_effects.get("hit", false)),
		}
	unit_context.merge(arms_terms(attacker))
	if resolution_context.has("weakness_id"):
		unit_context["weakness_id"] = resolution_context["weakness_id"]
		unit_context["weakness"] = resolution_context.get("weakness", {}).duplicate(true)
	if resolution_context.has("battle_id"):
		unit_context["battle_id"] = resolution_context["battle_id"]
	var result := Resolution.resolve_action(
		unit_context,
		{
			# Defining strikes pass their real ability id so the deterministic roll key
			# matches `forecast_defining_strike()` — forecast==resolution. Plain attacks
			# keep the legacy "attack" key (changing it would reshuffle every battle's RNG).
			"id": str(resolution_context.get("ability_id", "attack")),
			"element_id": element_id,
			"magnitude": ability_magnitude,
			"power": power,
		},
		{
			"target": {
				"id": String(target.combat_id),
				"hp": target.hp,
				"element_id": target.element_id,
				"alacrity": target.attribute_value(&"alacrity"),
				"aftertones": target.aftertones.duplicate(true),
				"tempo": target.tempo,
				"last_cast_element": target.last_cast_element,
				"hit": bool(target.defining_effects.get("hit", false)),
			},
			"tile_state": positional_context.get("target_tile", {}),
			"facing": positional_context.get("facing", {}),
			"height_advantage_steps": int(
				positional_context.get("height_advantage_steps", 0)
			),
		},
		seed,
	)
	var raw_damage := 0
	if bool(result.get("allowed", false)):
		if not bool(result.get("hit", true)):
			# A rolled miss deals nothing: bypass the 1-damage floor below, which exists for
			# glancing hits, not for whiffs.
			return 0
		raw_damage = int(result.get("damage", 0))
	else:
		# Should be unreachable: a valid Wheel `element_id` (real or the placeholder above) with
		# magnitude `&"note"` is always a legal single-element Tone, which `CastingGate` always
		# allows regardless of harmony. Surfacing this loudly rather than silently degrading to
		# the 1-damage floor below, in case that invariant is ever violated by a future caller.
		push_warning(
			"CombatController.calculate_damage: Resolution refused (%s) — %s"
			% [result.get("blocked_by", ""), result.get("message", "")]
		)
	return Resolution.critical_damage(
		maxi(
			1,
			raw_damage
			- target.effective_defense()
			- int(target.balance_effects.get("defense_bonus", 0))
			- cover_bonus,
		),
		bool(result.get("critical", false)),
	)


## The scheduler-driven turn loop. FR-102a / amendment §2.1: this is the ONLY place
## CombatController decides whose turn it is; everything else asks `active_actor()` or
## reacts to `turn_started` / `enemy_turn_started` events. Loops (rather than recurses)
## through however many actors resolve automatically — every living enemy that becomes
## ready — until it is a living ally's turn or the battle ends, so presentation always
## gets a clean, ordered event stream with a bounded call stack.
func _drive_scheduler(resuming: bool = false) -> void:
	var taken := 0
	if resuming and _pending_enemy != null:
		var seated := _pending_enemy
		_pending_enemy = null
		# Seated and announced last frame; nothing between frames can take its turn away except
		# leaving the fight, and then the scheduler has already let it go.
		if enemies.has(seated) and seated.is_alive():
			_take_enemy_turn(seated)
			taken += 1
	while state != State.FINISHED:
		_check_holds()
		if not _has_living(allies):
			_finish(ResultState.DEFEAT, &"defeat")
			return
		if not _has_living(enemies):
			_finish(ResultState.VICTORY, &"slain")
			return
		state = State.ROUND_START
		var result := scheduler.advance()
		if not bool(result.get("allowed", false)):
			# The only way advance() refuses here is &"no_participants" — everyone alive was
			# already excluded above — or an internal scheduler defect. Either way the battle
			# cannot continue; side with the party rather than hang.
			_finish(ResultState.DEFEAT, &"defeat")
			return
		_translate_scheduler_extras(result)
		# A round-end fire checkpoint can empty a side before anyone's turn begins.
		if not _has_living(allies):
			_finish(ResultState.DEFEAT, &"defeat")
			return
		if not _has_living(enemies):
			_finish(ResultState.VICTORY, &"slain")
			return
		var upcoming: BattleActor = result.get("actor")
		var is_continuation := upcoming == _last_turn_actor and int(result.get("ticks_elapsed", 0)) == 0
		# Entries due at "the start of X's next scheduled turn" fire only when X's turn truly
		# begins — an AP continuation of the turn that queued them is not a new turn.
		_fire_due_deferred(null if is_continuation else upcoming)
		if state == State.FINISHED:
			return
		var actor: BattleActor = result.get("actor")
		if actor == null:
			_finish(ResultState.DEFEAT, &"defeat")
			return
		if not actor.is_alive():
			# A checkpoint effect (burn tick, filed Firebreak) killed the combatant the scheduler
			# just seated. Forfeit that seat and let the next advance() pick a living one; the
			# side checks at the top of the loop decide whether the battle is over.
			scheduler.force_advance(actor)
			_last_turn_actor = null
			continue

		var turn_payload := {
			"charge": result.get("charge", 0),
			"ticks_elapsed": result.get("ticks_elapsed", 0),
			"measures_crossed": result.get("measures_crossed", 0),
		}
		if not is_continuation:
			release_accord_context(actor)
			_pay_hold_upkeep(actor)
			_expire_signature_holds(actor)
			if not bool(scheduler.can_act(actor).get("allowed", false)):
				_last_turn_actor = actor
				continue

		if actor.side == &"ally":
			state = State.ALLY_TURN
			if not is_continuation:
				# Autoplay counts a turn's KitAI steps and commands like a kit enemy's.
				_kit_steps.erase(actor.combat_id)
				_kit_used.erase(actor.combat_id)
				_emit_event(&"turn_started", actor, null, turn_payload)
				_class_resource_of(actor).on_turn_start()
				for other: BattleActor in allies:
					if other != actor and other.is_alive():
						_class_resource_of(other).on_ally_turn_start(actor.combat_id)
			_last_turn_actor = actor
			_last_side = &"ally"
			active_ally_index = allies.find(actor)
			return

		state = State.ENEMY_TURN
		if _last_side != &"enemy":
			_emit_event(&"enemy_turn_started", actor, null, turn_payload)
		if actor != _last_turn_actor or int(result.get("ticks_elapsed", 0)) != 0:
			_class_resource_of(actor).on_turn_start()
			_kit_steps.erase(actor.combat_id)
			_kit_used.erase(actor.combat_id)
			for other: BattleActor in enemies:
				if other != actor and other.is_alive():
					_class_resource_of(other).on_ally_turn_start(actor.combat_id)
		_last_turn_actor = actor
		_last_side = &"enemy"
		if _turn_budget_spent(taken, resuming):
			_pending_enemy = actor
			return
		_take_enemy_turn(actor)
		taken += 1
		# Loop continues: the next scheduler.advance() picks whoever is ready next, ally or
		# enemy, without this function recursing into itself.


## True while a paced drive has stopped before an enemy's turn (`enemy_turn_budget_ms`). The
## party cannot act until `resume_turns()` has taken every enemy turn before theirs.
func turns_pending() -> bool:
	return _pending_enemy != null and state != State.FINISHED


## Carries a paced drive on: the pending enemy's turn first, then on as far as the budget allows.
## With the budget at zero it takes every turn up to the party's. A no-op when nothing is pending.
func resume_turns() -> void:
	if not turns_pending():
		_pending_enemy = null
		return
	_begin_work(false)
	_drive_scheduler(true)


## True when a call other than `resume_turns()` already ran in this process frame.
func called_this_frame() -> bool:
	return _call_frame == Engine.get_process_frames()


func _begin_work(stamp_frame: bool) -> void:
	_work_started_usec = Time.get_ticks_usec()
	if stamp_frame:
		_call_frame = Engine.get_process_frames()


func _take_enemy_turn(actor: BattleActor) -> void:
	var started := Time.get_ticks_usec()
	_resolve_enemy_actor(actor)
	_last_enemy_turn_usec = Time.get_ticks_usec() - started


## Whether a paced drive stops before the enemy turn it is about to take: taking it would carry
## the call past the budget, judged by what the last enemy turn cost. A resumed drive takes at
## least one turn first, so the fight always moves.
func _turn_budget_spent(taken: int, resuming: bool) -> bool:
	if enemy_turn_budget_ms <= 0.0 or (resuming and taken == 0):
		return false
	var projected := Time.get_ticks_usec() - _work_started_usec + _last_enemy_turn_usec
	return float(projected) >= enemy_turn_budget_ms * 1000.0


## Applies what one `advance()` reported: the weather ticks it covered, the round number the
## measure index implies, and, when a measure was crossed, the `measure_started` beat with its
## checkpoints. Aftertones tick exactly once per measure boundary.
func _translate_scheduler_extras(result: Dictionary) -> void:
	_check_holds()
	# #209: weather shares the scheduler's clock — one Weather.tick() per CT tick the
	# scheduler just advanced, so the 16-tick measure cadences can never drift apart.
	_advance_weather(int(result.get("ticks_elapsed", 0)))
	round_number = scheduler.measure_index() + 1
	_expire_temporary_effects()
	var crossed := int(result.get("measures_crossed", 0))
	if crossed > 0:
		_emit_event(&"measure_started", null, null, {"measure": scheduler.measure_index()})
		_tick_actor_aftertones()
		_release_balance_lock_if_due(round_number)
		# Hazard events during the measure that just closed were tracked under the previous
		# round number; the checkpoint settles against that same number.
		_fire_checkpoint(round_number - 1)
		_material_checkpoint(round_number - 1)
		_light_checkpoint(round_number - 1)


## Resolves exactly one enemy's turn. The scheduler — not a `for foe in enemies` loop — decides
## which enemy this is and when. Grid-capable battlefields plan a legal move before committing;
## attack affordability is checked only after a target is in range.
func _resolve_enemy_actor(actor: BattleActor) -> void:
	_enemy_turn_intent = ""
	if KitAI.runs(actor):
		_resolve_kit_enemy(actor)
		return
	# #605: the turn reads the board as it stands, even if a fixture moved someone without an
	# event; on an unchanged board this is the plan the last snapshot showed.
	intent_planner.invalidate()
	# #606 Snatch and run: a thief that starts its turn far enough from the whole party is gone.
	if _held_loot.has(actor.combat_id) and _escape_distance() > 0 and _clear_of_party(actor) >= _escape_distance():
		_escape_with_loot(actor)
		return
	# #285 slice 5: the turn executes the enemy's plan, so a locked (read) intent and an unread
	# enemy run the same path. The lock is spent by this turn whatever it does.
	var plan := plan_enemy_turn(actor)
	_locked_intents.erase(actor.combat_id)
	_enemy_turn_intent = EnemyIntentPlanner.coarse_of(plan)
	match str(plan.get("kind", "")):
		EnemyIntentPlanner.HOLD:
			_resolve_enemy_guard(actor)
			return
		EnemyIntentPlanner.CALL:
			_resolve_enemy_call(actor)
			return
		EnemyIntentPlanner.FLEE:
			_resolve_enemy_flee(actor, plan)
			return
		EnemyIntentPlanner.SURRENDER:
			surrender(actor)
			return
		EnemyIntentPlanner.GUARD_ALLY:
			_resolve_enemy_guard_ally(actor, plan)
			return
		EnemyIntentPlanner.BELLOW:
			_resolve_enemy_bellow(actor)
			return
	# #606: the plan names the action, a special move or the plain strike.
	var enemy_action := action_by_id(StringName(str(plan.get("action_id", "enemy-strike"))))
	if enemy_action == null:
		enemy_action = action_by_id(&"enemy-strike")
	var target := actor_by_id(StringName(str(plan.get("target_id", ""))))
	if target == null:
		# No plan (no living ally, or this fight has no enemy strike). Under charge time a turn
		# that commits nothing leaves the enemy ready, and the driver would seat it forever.
		_force_pass(actor)
		return
	# #606 Hamstring Lunge (and part 2's Gore Charge) from beyond reach: leap to the planned step,
	# then strike, as one order.
	# The leap is the enemy's own walk (holds and hazards included) under a turn hold, as the
	# party's walk-and-act (owner item 59 (a)); the bite is then queried from where it landed.
	var leaped := false
	if not str(plan.get("leap_to", "")).is_empty():
		if not _enemy_leap(actor, target, plan):
			return
		leaped = true
	var targeting := battlefield.target_query(actor, target, enemy_action.target_profile)
	var has_cells := bool(battlefield.capabilities().get("cells", false))
	if not bool(targeting.get("allowed", false)) and leaped:
		# Landed, but the bite has no line from here: the leap was the turn.
		_emit_event(
			&"action_refused", actor, target, {"action_id": enemy_action.id, "reason": targeting}
		)
		_end_unacted_enemy_turn(actor, leaped)
		return
	if not bool(targeting.get("allowed", false)) and has_cells:
		# One search serves the choice and the walk (#642 H3/H4): the memo's tree gives every
		# stand `_best_enemy_position()` scores, the chosen stand's path and the move's own
		# check, each the answer a fresh search gives. The move's write ends the memo.
		var flank := str(plan.get("kind", "")) == EnemyIntentPlanner.FLANK
		var pick := func() -> StringName:
			var stand := _best_flank_position(actor, target) if flank else &""
			return stand if stand != &"" else _best_enemy_position(actor, target)
		if _enemy_walk(actor, target, pick):
			return
		_emit_event(
			&"action_refused", actor, target, {"action_id": enemy_action.id, "reason": targeting}
		)
		_force_pass(actor)
		return
	var aim_options: Dictionary = {}
	if str(plan.get("kind", "")) in [EnemyIntentPlanner.STRIKE, EnemyIntentPlanner.FLANK]:
		if not str(plan.get("aim_location", "")).is_empty():
			aim_options = {"aim_location": str(plan["aim_location"])}
	else:
		# Planned as an advance, but the target came into reach: aim as an unread enemy would.
		aim_options = choose_enemy_aim(actor, target, enemy_action)
	# Hold the Door: the strike aimed at a guarded ally lands on its Ghorr, as a plain blow.
	var aimed_at := target
	target = _door_warden(actor, target, enemy_action)
	if target != aimed_at:
		aim_options = {}
	var resolution_gate := _query_attack_resolution(actor, target, enemy_action, aim_options)
	if not bool(resolution_gate.get("allowed", false)):
		_emit_event(
			&"action_refused", actor, target, {"action_id": enemy_action.id, "reason": resolution_gate}
		)
		_end_unacted_enemy_turn(actor, leaped)
		return
	var committed_action := CalledShot.priced_action(
		enemy_action, StringName(str(aim_options.get("aim_location", "")))
	)
	var commit_result := scheduler.commit(actor, committed_action)
	if not bool(commit_result.get("allowed", false)):
		_emit_event(
			&"action_refused", actor, target, {"action_id": enemy_action.id, "reason": commit_result}
		)
		_end_unacted_enemy_turn(actor, leaped)
		return
	if target != aimed_at:
		_take_the_door(actor, aimed_at, target)
	_face_toward(actor, target)
	var apply_options := aim_options.duplicate(true)
	apply_options["_resolution"] = resolution_gate["resolution"]
	apply_options["_resolution_context"] = resolution_gate["context"]
	var outcome := _apply_action(actor, target, committed_action, apply_options)
	_finish_hold_turn(actor)
	# #606 Snatch: a landed grab takes the party's best unit before the outcome is announced.
	if (
		EnemyIntentPlanner.move_of(enemy_action) == EnemyIntentPlanner.MOVE_SNATCH
		and bool((outcome.get("resolution", {}) as Dictionary).get("hit", false))
		and actor.is_alive()
	):
		outcome.merge(_snatch(actor, target, int(outcome.get("damage", 0))), true)
	# #606 part 2: Grave Grip and Gore Charge land their after-effects on a hit, before the event.
	if bool((outcome.get("resolution", {}) as Dictionary).get("hit", false)) and target.is_alive():
		match EnemyIntentPlanner.move_of(enemy_action):
			EnemyIntentPlanner.MOVE_GRAVE_GRIP:
				outcome.merge(_grave_grip(actor, target, str(outcome.get("message", ""))), true)
			EnemyIntentPlanner.MOVE_GORE_CHARGE:
				outcome.merge(_gore_knockback(actor, target, str(outcome.get("message", ""))), true)
	outcome["action_id"] = enemy_action.id
	outcome["verb"] = enemy_action.verb
	if aim_options.has("aim_location"):
		outcome["aim_location"] = str(aim_options["aim_location"])
	outcome["ap_cost"] = committed_action.ap_cost
	outcome["ct_spent"] = int(commit_result.get("ct_spent", 0))
	outcome["ap_remaining"] = actor.action_points
	outcome["charge_remaining"] = int(commit_result.get("charge", 0))
	outcome["intent"] = _enemy_turn_intent
	_emit_event(&"action_resolved", actor, target, outcome)
	scheduler.release(actor)
	_change_balance(actor.balance_affinity * actor.balance_pressure, actor)


## #605: one walk chosen by `pick` (a stand, or `&""` for none) and taken, inside one path memo
## so the choice and the walk read the same search. False when `pick` found no stand.
func _enemy_walk(actor: BattleActor, facing_target: BattleActor, pick: Callable) -> bool:
	var memo := battlefield.has_method("begin_path_memo")
	if memo:
		battlefield.call("begin_path_memo", actor, _enemy_move_budget(actor))
	var destination: StringName = pick.call()
	if destination != &"":
		_resolve_enemy_move(actor, facing_target, destination)
	if memo:
		battlefield.call("end_path_memo")
	return destination != &""


## #605 hold, and guard-ally once in place: the enemy Guards where it stands, through the
## catalog's guard (owner 2026-12-15: existing verbs only).
func _resolve_enemy_guard(actor: BattleActor) -> void:
	var guard := action_by_id(&"guard")
	if guard == null:
		_force_pass(actor)
		return
	var commit_result := scheduler.commit(actor, guard)
	if not bool(commit_result.get("allowed", false)):
		_force_pass(actor)
		return
	var outcome := _apply_action(actor, actor, guard)
	_finish_hold_turn(actor)
	outcome["action_id"] = guard.id
	outcome["verb"] = guard.verb
	outcome["ap_cost"] = guard.ap_cost
	outcome["ct_spent"] = int(commit_result.get("ct_spent", 0))
	outcome["ap_remaining"] = actor.action_points
	outcome["charge_remaining"] = int(commit_result.get("charge", 0))
	outcome["intent"] = _enemy_turn_intent
	_emit_event(&"action_resolved", actor, actor, outcome)
	scheduler.release(actor)


## #605 call (owner 2026-12-15): the caller spends its turn, and every idle hostile within the
## call radius is alerted now through the session's own alert and admission path, so invariant
## A1 still seats the party before any newcomer acts. One call per enemy per fight.
func _resolve_enemy_call(actor: BattleActor) -> void:
	intent_planner.mark_called(actor)
	var reach := int(call_alerter.call(actor, true)) if call_alerter.is_valid() else 0
	_emit_event(&"enemy_called", actor, null, {
		"intent": EnemyIntentPlanner.CALL, "within_reach": reach,
		"message": "%s calls for help." % actor.display_name,
	})
	_force_pass(actor)
	if call_alerter.is_valid():
		call_alerter.call(actor, false)


## #605 flee, until #612 (owner 2026-12-15): back away from the party and stay in the fight.
## Cornered, with no stand farther from every party member, it Guards instead.
func _resolve_enemy_flee(actor: BattleActor, plan: Dictionary) -> void:
	var threat := actor_by_id(StringName(str(plan.get("target_id", ""))))
	if threat == null or not _enemy_walk(actor, threat, _flee_position.bind(actor)):
		_resolve_enemy_guard(actor)


## #605 guard-ally (owner 2026-12-15): stand beside the threatened friend, between it and the
## nearest party member, then Guard. A walk that gets no nearer Guards in place.
func _resolve_enemy_guard_ally(actor: BattleActor, plan: Dictionary) -> void:
	var friend := actor_by_id(StringName(str(plan.get("friend_id", ""))))
	var threat := actor_by_id(StringName(str(plan.get("target_id", ""))))
	if friend == null or threat == null or _cell_distance(actor, friend) <= 1:
		_resolve_enemy_guard(actor)
	elif not _enemy_walk(actor, threat, _guard_ally_position.bind(actor, friend, threat)):
		_resolve_enemy_guard(actor)
	# #606 part 2 Hold the Line: a Jawbrace whose guard-ally turn ends beside its friend stands
	# its post there until its next turn.
	_hold_the_line(actor, friend)


## #606 part 2 Hold the Line (owner 2026-12-21): the Jawbrace's mirror of the Ghorr's Hold the
## Door, on the same rule (`_door_warden`): until the Jawbrace's next turn, the next weapon blow a
## foe aims at `friend` lands on the Jawbrace. Only beside the friend, and only for an archetype
## whose special move this is. PROVISIONAL.
func _hold_the_line(actor: BattleActor, friend: BattleActor) -> void:
	if actor == null or friend == null or not actor.is_alive() or not friend.is_alive():
		return
	if EnemyIntentPlanner.move_of(intent_planner.ability_of(actor)) != EnemyIntentPlanner.MOVE_HOLD_THE_LINE:
		return
	var steps := _cell_distance(actor, friend)
	if steps < 0 or steps > 1 or state == State.FINISHED:
		return
	var key := String(actor.combat_id)
	_door_holds[key] = String(friend.combat_id)
	_line_holders[key] = true
	intent_planner.invalidate()
	# DRAFT (owner review, 2026-12-21 "grim and specific").
	_emit_event(&"line_held", actor, friend, {
		"move": String(EnemyIntentPlanner.MOVE_HOLD_THE_LINE), "guarded_id": String(friend.combat_id),
		"message": "%s plants itself before %s. Empty plate, still at its post." % [
			actor.display_name, friend.display_name,
		],
	})


## #606 part 2 War Bellow: whether `enemy` would roar now: its archetype's move, not yet roared
## this fight, a voice to roar with, charge time to hasten by, and at least
## `enemy_bellow_min_fellows` fellows in reach that no roar has roused since their last turn.
func can_bellow(enemy: BattleActor) -> bool:
	if enemy == null or not enemy.is_alive() or not enemies.has(enemy) or rules == null:
		return false
	if EnemyIntentPlanner.move_of(intent_planner.ability_of(enemy)) != EnemyIntentPlanner.MOVE_WAR_BELLOW:
		return false
	if _bellowed.has(String(enemy.combat_id)) or not CombatInjury.voice_block(enemy).is_empty():
		return false
	if not bool(scheduler.can_hasten(enemy).get("allowed", false)):
		return false
	return _bellow_fellows(enemy).size() >= maxi(1, rules.enemy_bellow_min_fellows)


## The fellows a roar from `enemy` would rouse: living, seated in the turn order, within
## `enemy_bellow_reach` steps, and not already roused since their last turn. Roster order.
func _bellow_fellows(enemy: BattleActor) -> Array[BattleActor]:
	var fellows: Array[BattleActor] = []
	var from: Variant = _actor_cell(enemy)
	if not (from is Vector2i):
		return fellows
	for friend: BattleActor in enemies:
		if friend == enemy or not friend.is_alive() or _roused.has(String(friend.combat_id)):
			continue
		if not bool(scheduler.can_hasten(friend).get("allowed", false)):
			continue
		var at: Variant = _actor_cell(friend)
		if at is Vector2i and GridMetric.distance(from as Vector2i, at as Vector2i) <= rules.enemy_bellow_reach:
			fellows.append(friend)
	return fellows


## #606 part 2 War Bellow (owner 2026-12-21): the Bloodbellow spends its turn roaring, and every
## fellow it reaches takes its next turn `enemy_bellow_ct` charge sooner. Once a fight.
func _resolve_enemy_bellow(actor: BattleActor) -> void:
	var bellow := intent_planner.ability_of(actor)
	var fellows := _bellow_fellows(actor)
	if bellow == null or not can_bellow(actor):
		# The board changed since the plan (a fellow fell): it Guards instead.
		_resolve_enemy_guard(actor)
		return
	var commit_result := scheduler.commit(actor, bellow)
	if not bool(commit_result.get("allowed", false)):
		_force_pass(actor)
		return
	_bellowed[String(actor.combat_id)] = true
	var roused: Array[String] = []
	var names: PackedStringArray = []
	for fellow: BattleActor in fellows:
		if bool(scheduler.hasten(fellow, rules.enemy_bellow_ct).get("allowed", false)):
			_roused[String(fellow.combat_id)] = true
			roused.append(String(fellow.combat_id))
			names.append(fellow.display_name)
	_finish_hold_turn(actor)
	intent_planner.invalidate()
	# DRAFT (owner review, 2026-12-21 "grim and specific").
	var message := "%s bellows a muster-name no one living remembers. %s %s forward." % [
		actor.display_name, " and ".join(names), "surges" if names.size() == 1 else "surge",
	]
	_emit_event(&"action_resolved", actor, null, {
		"action_id": String(bellow.id), "verb": bellow.verb, "ap_cost": bellow.ap_cost,
		"ct_spent": int(commit_result.get("ct_spent", 0)), "ap_remaining": actor.action_points,
		"charge_remaining": int(commit_result.get("charge", 0)), "intent": _enemy_turn_intent,
		"move": String(EnemyIntentPlanner.MOVE_WAR_BELLOW), "roused": roused,
		"hastened_ct": rules.enemy_bellow_ct, "message": message,
	})
	scheduler.release(actor)


## #606 part 2 Grave Grip, on a landed grip: the target is Weighted through its own next turn
## (its walks cost `enemy_grip_move_percent` more), and that turn comes `enemy_grip_delay_ct`
## later. The grip lets go when the gripped one's following turn begins, or when the wight falls.
## Settle refuses it, as any Imposition. PROVISIONAL.
func _grave_grip(actor: BattleActor, target: BattleActor, message: String) -> Dictionary:
	var refused := _imposition_refused(target, IMPOSITION_WEIGHTED, actor.combat_id)
	if not refused.is_empty():
		return {"gripped": false}
	target.impositions[IMPOSITION_WEIGHTED] = {
		"source_id": String(actor.combat_id), "until": GRIP_UNTIL, "turns": 1, "started": 0,
	}
	# Ancestry Inheritances: a Kaan's "Weighted ends sooner" meets the one-turn floor here.
	_adjust_by_ancestry(target, IMPOSITION_WEIGHTED, "turns")
	var delayed := scheduler.delay(target, rules.enemy_grip_delay_ct)
	intent_planner.invalidate()
	_emit_event(&"gripped", actor, target, {
		"imposition_id": IMPOSITION_WEIGHTED, "delay_ct": rules.enemy_grip_delay_ct,
		"delayed": bool(delayed.get("allowed", false)),
	})
	# DRAFT (owner review, 2026-12-21).
	return {
		"gripped": true, "imposition_id": IMPOSITION_WEIGHTED,
		"message": "%s %s is Weighted." % [message, target.display_name],
	}


## The Grave Grip a combatant is held in (its Weighted row), or {} when none.
func _grip_of(actor: BattleActor) -> Dictionary:
	if actor == null:
		return {}
	var row: Variant = actor.impositions.get(IMPOSITION_WEIGHTED, null)
	if row is Dictionary and str((row as Dictionary).get("until", "")) == GRIP_UNTIL:
		return row as Dictionary
	return {}


## A gripped combatant's turn begins: the grip holds through it, and lets go when the next begins.
func _grip_turn_started(actor: BattleActor) -> void:
	var grip := _grip_of(actor)
	if grip.is_empty():
		return
	if int(grip.get("started", 0)) >= int(grip.get("turns", 1)):
		_release_grip(actor)
	else:
		grip["started"] = int(grip.get("started", 0)) + 1


func _release_grip(actor: BattleActor) -> void:
	var grip := _grip_of(actor)
	if grip.is_empty():
		return
	actor.impositions.erase(IMPOSITION_WEIGHTED)
	intent_planner.invalidate()
	_emit_event(&"grip_released", actor, null, {
		"imposition_id": IMPOSITION_WEIGHTED, "source_id": str(grip.get("source_id", "")),
	})


## A wight that falls lets go of whoever it held. Checked after every event.
func _release_fallen_grips() -> void:
	for actor: BattleActor in allies + enemies:
		var grip := _grip_of(actor)
		if grip.is_empty():
			continue
		var holder := _actor_by_id(str(grip.get("source_id", "")))
		if holder == null or not holder.is_alive():
			_release_grip(actor)


## Grave Grip's walk price: a gripped (Weighted) combatant's walks cost more while the grip holds.
func _grip_move_modifiers(actor: BattleActor) -> Array[Dictionary]:
	var modifiers: Array[Dictionary] = []
	if rules == null or _grip_of(actor).is_empty():
		return modifiers
	modifiers.append({
		"id": "weighted", "label": "Weighted (movement)", "percent": rules.enemy_grip_move_percent,
	})
	return modifiers


## #606 part 2 Gore Charge, on a landed gore: the target is thrown up to `enemy_gore_knockback`
## steps straight back along the charge line, stopping before anything solid or standing. Settle
## holds it in place, as against a push. PROVISIONAL.
func _gore_knockback(actor: BattleActor, target: BattleActor, message: String) -> Dictionary:
	if _settled.has(String(target.combat_id)):
		return {"knocked_back": false, "held": String(AncestryKits.SIGNATURE_SETTLE)}
	var from: Variant = _actor_cell(actor)
	var at: Variant = _actor_cell(target)
	if not (from is Vector2i) or not (at is Vector2i):
		return {"knocked_back": false}
	var step := GridMetric.straight_step(from as Vector2i, at as Vector2i)
	if step == Vector2i.ZERO:
		step = GridMetric.step_toward(from as Vector2i, at as Vector2i)
	var landing: Vector2i = at as Vector2i
	var thrown := 0
	for passed: int in range(1, rules.enemy_gore_knockback + 1):
		var next: Vector2i = (at as Vector2i) + step * passed
		if not _open_cell(next):
			break
		landing = next
		thrown = passed
	if thrown == 0:
		return {"knocked_back": false}
	var shoved := battlefield.displace(target, landing)
	if not bool(shoved.get("allowed", false)):
		return {"knocked_back": false}
	var cell := {"x": landing.x, "y": landing.y}
	_emit_event(&"combatant_pushed", actor, target, {"cell": cell})
	var out := {
		"knocked_back": true, "knocked_to": cell, "knocked_steps": thrown,
		"hazard": _apply_hazard(target, landing),
		# DRAFT (owner review, 2026-12-21).
		"message": "%s %s is thrown back %s." % [message, target.display_name, GridMetric.steps_text(thrown)],
	}
	return out


## #606 Hamstring Lunge's leap: walk the planned step under a turn hold so the bite that follows
## is still this turn. False when the walk did not land there (refused, cut short, or it cost the
## hound its life); the turn is then over, as after any walk.
func _enemy_leap(actor: BattleActor, target: BattleActor, plan: Dictionary) -> bool:
	var cell: Dictionary = plan.get("leap_cell", {})
	var landing := Vector2i(int(cell.get("x", 0)), int(cell.get("y", 0)))
	if scheduler.has_method("hold_turn"):
		scheduler.call("hold_turn", actor)
	_resolve_enemy_move(actor, target, StringName(str(plan["leap_to"])))
	var landed: Variant = _actor_cell(actor)
	if (
		state == State.FINISHED or not actor.is_alive() or not (landed is Vector2i)
		or landed != landing or not bool(scheduler.can_act(actor).get("allowed", false))
	):
		_release_enemy_leap(actor)
		return false
	return true


func _release_enemy_leap(actor: BattleActor) -> void:
	if scheduler.has_method("release_hold"):
		scheduler.call("release_hold", actor)


## An enemy turn that ends without its action. After a leap the walk already spent the charge, so
## only the hold ends; otherwise the ordinary forced pass keeps the scheduler moving.
func _end_unacted_enemy_turn(actor: BattleActor, leaped: bool) -> void:
	if leaped:
		_release_enemy_leap(actor)
	else:
		_force_pass(actor)


## #606: the special move `actor` carries out against `target` this turn instead of the plain
## strike, as plan fields (`action_id`, `aim_location`, and for a leap `leap_to` / `leap_cell`),
## or `{}` for the plain strike. A pure read of the board: the turn and a Sacred Clarity reveal
## get the same answer from the same state.
func _enemy_special_plan(actor: BattleActor, target: BattleActor) -> Dictionary:
	var ability := intent_planner.ability_of(actor)
	if ability == null or target == null:
		return {}
	match EnemyIntentPlanner.move_of(ability):
		EnemyIntentPlanner.MOVE_HAMSTRING_LUNGE:
			return _hamstring_lunge_plan(actor, target, ability)
		EnemyIntentPlanner.MOVE_SNATCH:
			if can_snatch(actor) and intent_planner.in_reach(actor, target):
				return {"action_id": String(ability.id), "aim_location": ""}
		EnemyIntentPlanner.MOVE_GRAVE_GRIP:
			# One grip at a time: a Weighted target gets the plain strike.
			if intent_planner.in_reach(actor, target) and not target.impositions.has(IMPOSITION_WEIGHTED):
				return {"action_id": String(ability.id), "aim_location": ""}
		EnemyIntentPlanner.MOVE_GORE_CHARGE:
			return _gore_charge_plan(actor, target, ability)
	return {}


## #606 part 2 Gore Charge: from 2 to `enemy_gore_reach` steps out on a clear straight line, the
## boar charges to the step before its target and gores, as one order. Adjacent, it strikes.
func _gore_charge_plan(actor: BattleActor, target: BattleActor, ability: CombatAction) -> Dictionary:
	if intent_planner.in_reach(actor, target):
		return {}
	var cell: Variant = intent_planner.gore_cell(actor, target)
	if not (cell is Vector2i):
		return {}
	var leap := _leap_fields(actor, target, ability, cell as Vector2i, &"")
	if leap.is_empty():
		return {}
	leap.merge({"action_id": String(ability.id), "aim_location": ""}, true)
	return leap


func _hamstring_lunge_plan(actor: BattleActor, target: BattleActor, ability: CombatAction) -> Dictionary:
	if not EnemyIntentPlanner.lunge_bites(target):
		return {}
	var location := StringName(EnemyIntentPlanner.LUNGE_LOCATION)
	var bite := {"action_id": String(ability.id), "aim_location": String(location)}
	if intent_planner.in_reach(actor, target):
		return bite if _enemy_aim_open(actor, target, ability, location) else {}
	var cell: Variant = intent_planner.lunge_cell(actor, target)
	if not (cell is Vector2i):
		return {}
	var leap := _leap_fields(actor, target, ability, cell as Vector2i, location)
	if leap.is_empty():
		return {}
	bite.merge(leap, true)
	return bite


## A leaping move's plan fields (`leap_to`, `leap_cell`) for landing on `landing` and striking
## `target` with `ability` (aimed at `location`, or plain for `&""`), or `{}` when the walk is
## not open, the strike has no line from there, or the banked charge cannot pay both.
func _leap_fields(
	actor: BattleActor, target: BattleActor, ability: CombatAction, landing: Vector2i, location: StringName
) -> Dictionary:
	if not battlefield.has_method("elevation_at"):
		return {}
	var handle := StringName("c:%d,%d,%d" % [landing.x, landing.y, int(battlefield.call("elevation_at", landing))])
	var path := battlefield.path_query(actor, handle)
	if not bool(path.get("allowed", false)):
		return {}
	# The party's walk-in rule (owner item 59 (a)): one order only when the banked charge covers
	# the walk and the strike; otherwise the enemy walks in and strikes next turn. Read off its
	# turn (a Sacred Clarity reveal), the charge it will hold is at least ready.
	var leap_ct := _injured_move_ct(actor, int(path.get("ct_cost", rules.move_ct_cost)))
	var strike_ct := rules.charge_cost_for(CalledShot.priced_action(ability, location))
	if scheduler.has_method("charge_of"):
		var banked := maxi(int(scheduler.call("charge_of", actor)), TurnScheduler.READY_AT)
		if banked < leap_ct + strike_ct:
			return {}
	battlefield.probe_cell(actor, landing)
	var open := bool(battlefield.target_query(actor, target, ability.target_profile).get("allowed", false))
	if open and not location.is_empty():
		open = _enemy_aim_open(actor, target, ability, location)
	battlefield.clear_probe(actor)
	if not open:
		return {}
	return {"leap_to": String(handle), "leap_cell": {"x": landing.x, "y": landing.y}}


## #606 Snatch: whether `enemy` may snatch now: it has not snatched this fight, holds nothing, and
## the party carries something it could take.
func can_snatch(enemy: BattleActor) -> bool:
	if enemy == null or _snatched.has(enemy.combat_id) or _held_loot.has(enemy.combat_id):
		return false
	return not CombatLoot.most_valuable(_game_state()).is_empty()


## #606: whether `enemy` is carrying a stolen item (the planner's flee rule reads this).
func holds_loot(enemy: BattleActor) -> bool:
	return enemy != null and _held_loot.has(enemy.combat_id)


## #606: the item `enemy` holds, `{item_id, name, from_id}`, or `{}`.
func held_loot(enemy: BattleActor) -> Dictionary:
	return (_held_loot.get(enemy.combat_id, {}) as Dictionary).duplicate() if enemy != null else {}


## #606: stolen items whose holder fell, `{item_id, quantity}` rows; Battle adds them to a won
## fight's spoils.
func recovered_spoils() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for row: Dictionary in _recovered_loot:
		rows.append(row.duplicate())
	return rows


func _escape_distance() -> int:
	return rules.enemy_escape_distance if rules != null else 0


## Steps from `actor` to the nearest living party member on the board; -1 when either side has no
## cell (zone fights have no distance, so nothing escapes there).
func _clear_of_party(actor: BattleActor) -> int:
	var from: Variant = _actor_cell(actor)
	if not (from is Vector2i):
		return -1
	var nearest := -1
	for ally: BattleActor in allies:
		if not ally.is_alive():
			continue
		var at: Variant = _actor_cell(ally)
		if not (at is Vector2i):
			continue
		var steps := GridMetric.distance(from as Vector2i, at as Vector2i)
		if nearest < 0 or steps < nearest:
			nearest = steps
	return nearest


## #606 Snatch, on a landed hit: one unit of the party's most valuable food, medicine or material
## leaves the packs now and is held by the thief. Saving is refused while a fight is open
## (`SaveGame.save_block_reason`), so quitting mid-fight reloads a save that still has the item.
func _snatch(actor: BattleActor, target: BattleActor, damage: int) -> Dictionary:
	_snatched[actor.combat_id] = true
	var game_state := _game_state()
	var pick := CombatLoot.most_valuable(game_state)
	if pick.is_empty() or not CombatLoot.take(game_state, str(pick["item_id"])):
		return {"snatched": false}
	_held_loot[actor.combat_id] = {
		"item_id": str(pick["item_id"]), "name": str(pick["name"]), "from_id": String(target.combat_id),
	}
	intent_planner.invalidate()
	# DRAFT (owner review, 2026-12-21 "grim and specific").
	return {
		"snatched": true, "item_id": str(pick["item_id"]), "item_name": str(pick["name"]),
		"message": "%s rips %s from %s's pack and bolts: %d damage." % [
			actor.display_name, str(pick["name"]), target.display_name, damage,
		],
	}


## #606: a thief that got clear leaves the fight with what it took. Not a defeat: no corpse, no
## kill XP, and the rest of the fight goes on.
func _escape_with_loot(actor: BattleActor) -> void:
	var held: Dictionary = _held_loot.get(actor.combat_id, {})
	_held_loot.erase(actor.combat_id)
	# DRAFT (owner review, 2026-12-21).
	withdraw_from_fight(actor, &"escaped", {
		"item_id": str(held.get("item_id", "")), "item_name": str(held.get("name", "")),
		"message": "%s slips away into the dark with your %s." % [actor.display_name, str(held.get("name", "loot"))],
	})


## An enemy leaves a running fight on its own feet (#606's escaped thief; #612's surrender may use
## it too). The event goes out first, while the snapshot still shows it, so Battle can take its
## body off the field; then `release()` seats it out of the board and the turn order. A withdrawn
## enemy is not defeated: it pays no kill XP, and the fight is won when no living enemy is left.
func withdraw_from_fight(actor: BattleActor, reason: StringName, payload: Dictionary = {}) -> Dictionary:
	if actor == null or not enemies.has(actor):
		return _blocked(&"unknown_target", "Only an enemy in this fight can leave it.", {})
	var data := payload.duplicate(true)
	data["reason"] = String(reason)
	_emit_event(&"combatant_withdrew", actor, null, data)
	_locked_intents.erase(actor.combat_id)
	var released := release(actor.combat_id)
	intent_planner.invalidate()
	return released


## #612 (Roadmap P3.11), owner rulings 2026-12-21, numbers PROVISIONAL, lines DRAFT. The choice
## the party makes over a surrendered enemy, and what is recorded for it.
const SURRENDER_SPARED := "spared"
const SURRENDER_FINISHED := "finished"
## Not a choice: the fight ended in defeat or flight while it knelt; nothing is recorded.
const SURRENDER_LAPSED := "lapsed"
## The Soul log cause head of a spare (`SoulLog.label_for`).
const SURRENDER_SOUL_CAUSE := "surrender:spared:%s"


## #612: a thinking foe whose flee fires gives up where it stands. It drops its weapon and kneels:
## it leaves the turn order without being downed and never acts again, and its body keeps its
## step on the board (`GridBattlefieldModel.kneel_combatant`). Like an escaped thief it leaves
## `enemies`, so it no longer counts as standing: the fight is won once no standing enemy is left.
## Unlike one it is not gone: the party spares or finishes it (`resolve_surrender`), and Battle
## still pays it as a defeated foe. It alerts no one. A thief holding stolen loot never surrenders,
## and neither does an archetype without "flee" in its set: beasts, hounds and the dead (the
## Mustered Bloodbellow among them, owner 2026-12-21 item 88 (a)) fight to the death.
func surrender(actor: BattleActor) -> Dictionary:
	if state == State.IDLE or state == State.FINISHED:
		return _blocked(&"battle_not_live", "No live battle to surrender in.", {})
	if actor == null or not enemies.has(actor) or not actor.is_alive():
		return _blocked(&"unknown_target", "Only a standing enemy in this fight can surrender.", {})
	if not intent_planner.intents_of(actor).has(EnemyIntentPlanner.FLEE):
		return _blocked(&"never_yields", "%s fights to the death." % actor.display_name, {})
	if holds_loot(actor):
		return _blocked(&"holds_loot", "%s is running with what it stole." % actor.display_name, {})
	var cell: Variant = _actor_cell(actor)
	var position := battlefield.position_of(actor)
	_surrendered[actor.combat_id] = {
		"actor": actor, "cell": cell, "position": position, "outcome": "",
	}
	_locked_intents.erase(actor.combat_id)
	if _holds.has(String(actor.combat_id)):
		release_hold(String(actor.combat_id), "surrendered")
	actor.guarding = false
	if battlefield.has_method("kneel_combatant"):
		battlefield.call("kneel_combatant", actor)
	else:
		battlefield.remove_combatant(actor)
	scheduler.remove_participant(actor)
	enemies.erase(actor)
	if _last_turn_actor == actor:
		_last_turn_actor = null
	active_ally_index = allies.find(scheduler.active_actor())
	intent_planner.invalidate()
	# DRAFT (owner review, 2026-12-21 "terse, bleak, grim and specific").
	_emit_event(&"combatant_surrendered", actor, null, {
		"intent": EnemyIntentPlanner.coarse_of({"kind": EnemyIntentPlanner.SURRENDER}),
		"kind": EnemyIntentPlanner.SURRENDER,
		"weapon_dropped": true,
		"message": "%s throws down the weapon and kneels in the mud." % actor.display_name,
	})
	return _allowed({"combat_id": String(actor.combat_id)})


## #612: whether `combat_id` knelt this fight and still waits on the party's choice.
func surrender_pending(combat_id: StringName) -> bool:
	var entry: Dictionary = _surrendered.get(combat_id, {})
	return not entry.is_empty() and str(entry["outcome"]).is_empty()


## #612: what became of a surrendered enemy: "" (waiting), "spared", "finished" or "lapsed".
## `""` too for an id that never surrendered (`surrendered_ids()` lists those that did).
func surrender_outcome(combat_id: StringName) -> String:
	return str((_surrendered.get(combat_id, {}) as Dictionary).get("outcome", ""))


## #612: every enemy that surrendered this fight, in the order they knelt.
func surrendered_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for id: Variant in _surrendered.keys():
		ids.append(StringName(id))
	return ids


## #612: the surrendered enemies still waiting on the party's choice, in the order they knelt.
func pending_surrenders() -> Array[StringName]:
	var ids: Array[StringName] = []
	for id: StringName in surrendered_ids():
		if surrender_pending(id):
			ids.append(id)
	return ids


## #612: the BattleActor of a surrendered enemy (it is no longer in `enemies`), or null.
func surrendered_actor(combat_id: StringName) -> BattleActor:
	return (_surrendered.get(combat_id, {}) as Dictionary).get("actor") as BattleActor


## #612: every surrendered enemy's actor. Battle pays them as defeated foes (owner: loot and XP
## follow the existing rules for a defeated foe, spared or finished).
func surrendered_actors() -> Array[BattleActor]:
	var actors: Array[BattleActor] = []
	for id: StringName in surrendered_ids():
		actors.append(surrendered_actor(id))
	return actors


## #612: the party's choice over a kneeling enemy, offered once (owner 2026-12-21). `outcome` is
## SURRENDER_SPARED or SURRENDER_FINISHED; a second choice for the same enemy is refused, so one
## outcome is ever written. Spared, it gets up and leaves, and the party gains
## `CombatRules.surrender_spare_soul` through the Agreement path (an act of Agreement, tagged as a
## quest's is; the one way combat gives Soul back). Finished, it dies where it knelt; no Soul.
## Either way GameState records the outcome durably (`GameState.record_surrender_outcome`) for
## companion and NPC reactions to read. Allowed during the fight and after it is won.
func resolve_surrender(combat_id: StringName, outcome: String) -> Dictionary:
	var entry: Dictionary = _surrendered.get(combat_id, {})
	if entry.is_empty():
		return _blocked(&"unknown_target", "No surrendered enemy with id %s." % combat_id, {})
	if not str(entry["outcome"]).is_empty():
		return _blocked(&"already_decided", "That choice has been made.", {"outcome": str(entry["outcome"])})
	if outcome not in [SURRENDER_SPARED, SURRENDER_FINISHED]:
		return _blocked(&"unknown_choice", "Spare it or finish it.", {})
	var actor: BattleActor = entry["actor"]
	entry["outcome"] = outcome
	if battlefield != null and battlefield.has_method("release_kneeling"):
		battlefield.call("release_kneeling", actor)
	var credited := 0.0
	var tags: Array[String] = []
	var message := ""
	if outcome == SURRENDER_SPARED:
		var game_state := _game_state()
		var amount := rules.surrender_spare_soul if rules != null else 0.0
		if game_state != null and amount > 0.0:
			var before := _soul_meter()
			_set_soul_meter(before + amount, SURRENDER_SOUL_CAUSE % String(actor.archetype_id))
			credited = _soul_meter() - before
		tags.append(DomSideQuest.ACT_OF_AGREEMENT_TAG)
		# DRAFT (owner review, 2026-12-21).
		message = "%s is spared, and crawls away into the dark without looking back." % actor.display_name
	else:
		actor.hp = 0
		# DRAFT (owner review, 2026-12-21).
		message = "%s dies kneeling in the mud." % actor.display_name
	var row := {}
	var game_state_node := _game_state()
	if game_state_node != null and game_state_node.has_method("record_surrender_outcome"):
		row = game_state_node.call(
			"record_surrender_outcome", outcome, String(actor.archetype_id), actor.display_name,
			String(_encounter_id), credited, tags,
		)
	intent_planner.invalidate()
	_emit_event(&"surrender_resolved", actor, null, {
		"outcome": outcome, "soul": credited, "message": message,
	})
	return _allowed({"combat_id": String(combat_id), "outcome": outcome, "soul": credited, "record": row})


## #612: the rows the snapshot shows for surrendered enemies still on the field: kneeling (alive),
## or finished where they knelt (hp 0). A spared enemy has gone and is not listed.
func _kneeling_snapshots() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for id: StringName in surrendered_ids():
		var entry: Dictionary = _surrendered[id]
		var outcome := str(entry["outcome"])
		if outcome in [SURRENDER_SPARED, SURRENDER_LAPSED]:
			continue
		var actor: BattleActor = entry["actor"]
		rows.append({
			"id": actor.combat_id,
			"display_name": actor.display_name,
			"archetype_id": actor.archetype_id,
			"member_id": actor.source_member.id if actor.source_member != null else "",
			"portrait_path": "",
			"side": &"enemy",
			"hp": actor.hp,
			"max_hp": actor.max_hp,
			"position": entry["position"],
			"facing": battlefield.facing_of(actor) if battlefield != null else &"",
			"intent_kind": "",
			"surrendered": true,
			"surrender_outcome": outcome,
		})
	return rows


## #612: a fight that ends in defeat or flight leaves no one to choose over the kneeling. Their
## choice lapses: nothing is recorded and Battle lets them leave the field.
func _lapse_pending_surrenders() -> void:
	for id: StringName in pending_surrenders():
		(_surrendered[id] as Dictionary)["outcome"] = SURRENDER_LAPSED


## #606: a thief that falls drops what it held; the fight's spoils give it back on a win. Runs
## after every event, so a death from any source (a strike, a burn, a hazard) is caught.
func _settle_held_loot() -> void:
	if _held_loot.is_empty():
		return
	for holder_id: Variant in _held_loot.keys():
		var holder := _actor_by_id(String(holder_id))
		if holder != null and holder.is_alive():
			continue
		var held: Dictionary = _held_loot[holder_id]
		_held_loot.erase(holder_id)
		_recovered_loot.append({"item_id": str(held["item_id"]), "quantity": 1})
		# DRAFT (owner review, 2026-12-21).
		_emit_event(&"loot_dropped", holder, null, {
			"item_id": str(held["item_id"]), "item_name": str(held["name"]),
			"message": "%s falls. Your %s lies in the dirt beside it." % [
				holder.display_name if holder != null else "The thief", str(held["name"]),
			],
		})


## Steps between two combatants on cells; -1 when either has no cell.
func _cell_distance(a: BattleActor, b: BattleActor) -> int:
	var from: Dictionary = battlefield.describe_position(battlefield.position_of(a))
	var to: Dictionary = battlefield.describe_position(battlefield.position_of(b))
	if not from.has("cell") or not to.has("cell"):
		return -1
	return GridMetric.distance(from["cell"], to["cell"])


## The reachable stand that leaves `actor` farthest from its nearest party member, if any is
## farther than where it stands. Ties break on the position's text, as `_best_enemy_position`.
func _flee_position(actor: BattleActor) -> StringName:
	var party_cells: Array[Vector2i] = []
	for ally: BattleActor in allies:
		if ally.is_alive():
			var at: Dictionary = battlefield.describe_position(battlefield.position_of(ally))
			if at.has("cell"):
				party_cells.append(at["cell"])
	var held: Dictionary = battlefield.describe_position(battlefield.position_of(actor))
	if party_cells.is_empty() or not held.has("cell"):
		return &""
	var best := &""
	var best_gap := _nearest_gap(held["cell"], party_cells)
	for candidate: StringName in battlefield.reachable_positions(actor, _enemy_move_budget(actor)):
		var described: Dictionary = battlefield.describe_position(candidate)
		if not described.has("cell"):
			continue
		var gap := _nearest_gap(described["cell"], party_cells)
		if gap > best_gap or (gap == best_gap and best != &"" and String(candidate) < String(best)):
			best = candidate
			best_gap = gap
	return best


static func _nearest_gap(cell: Vector2i, others: Array[Vector2i]) -> int:
	var gap := 2147483647
	for other: Vector2i in others:
		gap = mini(gap, GridMetric.distance(cell, other))
	return gap


## A reachable stand beside `friend`, nearest `threat` (between the two); else the stand that
## gets nearest `friend`, if nearer than now. `&""` when no walk helps.
func _guard_ally_position(actor: BattleActor, friend: BattleActor, threat: BattleActor) -> StringName:
	var friend_at: Dictionary = battlefield.describe_position(battlefield.position_of(friend))
	var threat_at: Dictionary = battlefield.describe_position(battlefield.position_of(threat))
	if not friend_at.has("cell") or not threat_at.has("cell"):
		return &""
	var friend_cell: Vector2i = friend_at["cell"]
	var threat_cell: Vector2i = threat_at["cell"]
	var best := &""
	var best_key: Array = [2, _cell_distance(actor, friend), 0]
	for candidate: StringName in battlefield.reachable_positions(actor, _enemy_move_budget(actor)):
		var described: Dictionary = battlefield.describe_position(candidate)
		if not described.has("cell"):
			continue
		var to_friend := GridMetric.distance(described["cell"], friend_cell)
		var key: Array = (
			[0, GridMetric.distance(described["cell"], threat_cell), 0] if to_friend <= 1
			else [1, to_friend, 0]
		)
		if key < best_key or (key == best_key and best != &"" and String(candidate) < String(best)):
			best = candidate
			best_key = key
	return best


## #605 flank: a reachable stand beside `target` and off its front, the rear before a side;
## `&""` when none is in reach this turn (the walk then advances as a strike does).
func _best_flank_position(actor: BattleActor, target: BattleActor) -> StringName:
	var target_at: Dictionary = battlefield.describe_position(battlefield.position_of(target))
	var facing := battlefield.facing_of(target)
	if not target_at.has("cell") or facing == &"":
		return &""
	var target_cell: Vector2i = target_at["cell"]
	var rear := _opposite_facing(facing)
	var jump := actor.jump()
	var best := &""
	var best_rank := 2
	for candidate: StringName in battlefield.reachable_positions(actor, _enemy_move_budget(actor)):
		var described: Dictionary = battlefield.describe_position(candidate)
		if not described.has("cell") or GridMetric.distance(described["cell"], target_cell) != 1:
			continue
		if absi(int(described.get("elevation", 0)) - int(target_at.get("elevation", 0))) > jump:
			continue
		var side := _facing_for_delta((described["cell"] as Vector2i) - target_cell)
		if side == &"" or side == facing:
			continue
		var rank := 0 if side == rear else 1
		if rank < best_rank or (rank == best_rank and String(candidate) < String(best)):
			best = candidate
			best_rank = rank
	return best


## Steps a class-kit enemy may take in one turn before it must pass: a guard against any
## zero-cost loop, well above what an AP turn affords.
const _KIT_MAX_STEPS := 8
var _kit_steps: Dictionary = {}  ## combat_id -> steps taken this turn
var _kit_used: Dictionary = {}  ## combat_id -> class command ids used this turn


## Combat polish 2026-11-02 ("AI runs 5"): one step of a class-kit enemy's turn, planned by
## KitAI through the same gates as the player's bar and committed by the same path. The drive
## loop asks again while the actor has AP; a step that cannot be taken passes the turn.
func _resolve_kit_enemy(actor: BattleActor) -> void:
	var steps := int(_kit_steps.get(actor.combat_id, 0))
	if steps >= _KIT_MAX_STEPS:
		_force_pass(actor)
		return
	_kit_steps[actor.combat_id] = steps + 1
	var used: Array = _kit_used.get(actor.combat_id, [])
	var plan := KitAI.plan_step(self, actor, used)
	var action: CombatAction = null
	var target: BattleActor = null
	var options: Dictionary = {}
	match str(plan.get("kind", "pass")):
		"act":
			action = plan["action"] as CombatAction
			target = plan.get("target") as BattleActor
			options = plan.get("options", {})
		"move":
			action = action_by_id(ACTION_MOVE)
			options = {"destination": plan["destination"]}
		_:
			_force_pass(actor)
			return
	var gate := query_action_for(actor, action, target, options)
	if not bool(gate.get("allowed", false)):
		_emit_event(&"action_refused", actor, target, {"action_id": action.id, "reason": gate})
		_force_pass(actor)
		return
	if target != null and target != actor:
		_face_toward(actor, target)
	var outcome := _commit_for(actor, action, target, options, gate)
	if bool(outcome.get("_commit_refused", false)):
		_force_pass(actor)
		return
	if not action.class_resource_action.is_empty():
		used.append(action.id)
		_kit_used[actor.combat_id] = used


## Seat order for an even match: the sides alternate, and the fight's dice pick the side that
## takes the first seat (speed ties go to the lower seat).
func _even_seating() -> Array[BattleActor]:
	var lead := allies if fight_seed % 2 == 0 else enemies
	var follow := enemies if lead == allies else allies
	var seating: Array[BattleActor] = []
	for index in maxi(lead.size(), follow.size()):
		if index < lead.size():
			seating.append(lead[index])
		if index < follow.size():
			seating.append(follow[index])
	return seating


## One KitAI step of the active ally's turn under autoplay: act, walk, or end the turn, through
## the same `submit_action()` / `end_turn()` a player uses. False when there is nothing to do.
func autoplay_step() -> bool:
	if not autoplay_allies or state != State.ALLY_TURN:
		return false
	_begin_work(true)
	var actor := active_actor()
	if actor == null:
		return false
	var steps := int(_kit_steps.get(actor.combat_id, 0))
	if steps >= _KIT_MAX_STEPS:
		_autoplay_pass(actor)
		return true
	_kit_steps[actor.combat_id] = steps + 1
	var used: Array = _kit_used.get(actor.combat_id, [])
	var plan := KitAI.plan_step(self, actor, used)
	var result := {}
	match str(plan.get("kind", "pass")):
		"act":
			var action := plan["action"] as CombatAction
			var target := plan.get("target") as BattleActor
			if target != null and target != actor:
				_face_toward(actor, target)
			result = submit_action(action.id, target, plan.get("options", {}))
			if bool(result.get("allowed", false)) and not action.class_resource_action.is_empty():
				used.append(action.id)
				_kit_used[actor.combat_id] = used
		"move":
			result = submit_action(ACTION_MOVE, null, {"destination": plan["destination"]})
		_:
			_autoplay_pass(actor)
			return true
	if not bool(result.get("allowed", false)) and state == State.ALLY_TURN and active_actor() == actor:
		_autoplay_pass(actor)
	return true


## Ends an autoplayed turn. Charge time can refuse a third consecutive wait; the kit enemy's
## bounded pass then ends it anyway, so autoplay can never stall on one actor.
func _autoplay_pass(actor: BattleActor) -> void:
	if end_turn():
		return
	_force_pass(actor)
	_drive_scheduler()


## The ability a Cast uses when nobody named one: the caster's only action ability, or "".
func default_ability_id(actor: BattleActor) -> String:
	if actor == null or actor.source_member == null or _tactical_tables == null:
		return ""
	var abilities := _tactical_tables.abilities_for_unit(
		actor.source_member.id, AbilityDefinition.SLOT_ACTION
	)
	return abilities[0].id if abilities.size() == 1 else ""


## The actor's own side and the other side (read-only views for KitAI and the presentation).
func friends_of(actor: BattleActor) -> Array[BattleActor]:
	return _friends_of(actor)


func foes_of(actor: BattleActor) -> Array[BattleActor]:
	return _foes_of(actor)


## Expected damage of `action` on `target` from the forecast the player sees (hit chance x
## damage on hit, plus the injury weight). -1 when no forecast applies.
func attack_value(actor: BattleActor, target: BattleActor, action: CombatAction, options: Dictionary = {}) -> float:
	return _enemy_attack_value(actor, target, action, options)


func forecast_damage_on_hit(context: Dictionary, target: BattleActor) -> int:
	return _forecast_damage_on_hit(context, target)


func breath_room(actor: BattleActor) -> int:
	return _breath_room(actor)


## Every destination `actor` can afford to walk to now (any side), priced like a submit.
func reachable_for(actor: BattleActor) -> Array[Dictionary]:
	return _reachable_for(actor, _move_budget(actor))


## #285 slice 5: the enemy's next action, written down before its turn as `{kind, action_id,
## target_id, aim_location}`; `kind` is "strike" or "advance" (out of reach on a cell board).
## Unread, it is the Chapter 1 plan: strike the first living ally with the best forecast aim.
## Read (Sacred Clarity), the target and aim are held unless the target has fallen or the aim
## has closed. Forecast data only, so planning early and planning at turn time agree.
## #605: the enemy's whole plan for its next turn: the planner's coarse choice (kind, target,
## friend) with the strike's detail added. `kind` is one of EnemyIntentPlanner's; "advance" is a
## strike whose target is out of reach. A Sacred Clarity read keeps its kind and target while
## they stay possible, and its aim while that stays legal (rulings 2026-10-29).
func plan_enemy_turn(actor: BattleActor) -> Dictionary:
	var enemy_action := action_by_id(&"enemy-strike")
	var locked: Dictionary = _locked_intents.get(actor.combat_id, {})
	var coarse := intent_planner.plan(actor, locked)
	if coarse.is_empty() or enemy_action == null:
		return {}
	var plan := coarse.duplicate()
	plan["action_id"] = String(enemy_action.id)
	plan["aim_location"] = ""
	var kind := str(plan["kind"])
	var target := actor_by_id(StringName(str(plan.get("target_id", ""))))
	var strikes_now := kind == EnemyIntentPlanner.STRIKE or (
		kind == EnemyIntentPlanner.FLANK and intent_planner.in_reach(actor, target)
	)
	if not strikes_now or target == null:
		return plan
	# #606: the archetype's special move, when its conditions hold on this board.
	var special := _enemy_special_plan(actor, target)
	if not special.is_empty():
		plan.merge(special, true)
		return plan
	if not intent_planner.in_reach(actor, target):
		# Planned as a lunge the bite cannot aim from the landing step: the hound walks in.
		plan["kind"] = EnemyIntentPlanner.ADVANCE
		return plan
	var locked_aim := StringName(str(locked.get("aim_location", "")))
	var held := str(locked.get("target_id", "")) == String(target.combat_id) and str(locked.get("kind", "")) == kind
	if held and (locked_aim.is_empty() or _enemy_aim_open(actor, target, enemy_action, locked_aim)):
		plan["aim_location"] = String(locked_aim)
	else:
		plan["aim_location"] = str(choose_enemy_aim(actor, target, enemy_action).get("aim_location", ""))
	return plan


## #605 SR5: the coarse intent kind a living enemy shows now, `""` for anyone else. A class-kit
## enemy shows the kind of the step its kit would open its turn with.
func intent_kind_of(actor: BattleActor) -> String:
	if actor == null or not actor.is_alive() or not enemies.has(actor):
		return ""
	if KitAI.runs(actor):
		return intent_planner.cached_value(actor, _kit_intent_kind)
	return intent_planner.coarse_kind(actor, _locked_intents.get(actor.combat_id, {}))


func _kit_intent_kind(actor: BattleActor) -> String:
	var step := KitAI.plan_step(self, actor, _kit_used.get(actor.combat_id, []))
	match str(step.get("kind", "pass")):
		"move":
			return EnemyIntentPlanner.STRIKE
		"act":
			var action := step.get("action") as CombatAction
			var target := step.get("target") as BattleActor
			if target != null and target != actor and enemies.has(target):
				return EnemyIntentPlanner.GUARD_ALLY
			if action != null and action.kind == CombatAction.Kind.GUARD:
				return EnemyIntentPlanner.HOLD
			if target == null or target == actor:
				return EnemyIntentPlanner.HOLD if action == null or action.verb not in [
					CombatAction.Verb.ATTACK, CombatAction.Verb.CAST
				] else EnemyIntentPlanner.STRIKE
			return EnemyIntentPlanner.STRIKE
	return EnemyIntentPlanner.HOLD


## #605 call: whether a call from `enemy` would alert anyone now.
func can_call(enemy: BattleActor) -> bool:
	return call_alerter.is_valid() and int(call_alerter.call(enemy, true)) > 0


func _enemy_aim_open(actor: BattleActor, target: BattleActor, action: CombatAction, location: StringName) -> bool:
	return (
		not target.injuries.has(str(location))
		and bool(_query_aim(actor, target, action, location).get("allowed", false))
		and _enemy_can_pay(actor, CalledShot.priced_action(action, location))
	)


## Sacred Clarity: lock a living enemy's plan as it stands now. One read per enemy at a time.
func lock_enemy_intent(enemy_id: StringName, read_by: StringName) -> Dictionary:
	var enemy := actor_by_id(enemy_id)
	if enemy == null or not enemy.is_alive() or not enemies.has(enemy):
		return _blocked(&"no_target", "Sacred Clarity needs a living enemy.", {"type": &"living_enemy"})
	if _locked_intents.has(enemy_id):
		return _blocked(&"intent_read", "%s is already read." % enemy.display_name, {})
	# A read is never served from the cache: it plans from the board as it stands now.
	intent_planner.invalidate()
	var plan := plan_enemy_turn(enemy)
	if plan.is_empty():
		return _blocked(&"no_target", "%s has no one to act against." % enemy.display_name, {})
	plan["read_by"] = String(read_by)
	_locked_intents[enemy_id] = plan
	intent_planner.invalidate()
	_discover_by_scan(enemy)
	return _allowed({"intent": shown_intent(enemy)})


## The scan names every authored defining weakness and marks it discovered, exactly as a passed
## Undertone or Recall check would (owner ruling 2026-10-30), so a Defining Strike can use it.
func _discover_by_scan(enemy: BattleActor) -> void:
	if enemy.archetype_id.is_empty():
		return
	var game_state := _game_state()
	for weakness: Dictionary in CombatIdentityCatalog.weaknesses_for(enemy.archetype_id):
		var weakness_id := StringName(str(weakness.get("id", "")))
		if game_state != null:
			game_state.call("discover_weakness", enemy.archetype_id, weakness_id)
		if weakness_id not in enemy.discovered_weakness_ids:
			enemy.discovered_weakness_ids.append(weakness_id)


func is_intent_locked(enemy_id: StringName) -> bool:
	return _locked_intents.has(enemy_id)


## What a read enemy shows: its plan, its defining weaknesses and elemental resistances, plus
## live odds from the same forecast the player's attacks use (hit %, damage on hit, injury
## chance on hit). The choice is locked; the numbers follow
## the board. `{}` for an unread enemy.
func shown_intent(enemy: BattleActor) -> Dictionary:
	if enemy == null or not _locked_intents.has(enemy.combat_id):
		return {}
	var shown := plan_enemy_turn(enemy)
	if shown.is_empty():
		return {}
	shown["weaknesses"] = _scanned_weaknesses(enemy)
	shown["element"] = String(enemy.element_id)
	shown["resists"] = _scanned_resistances(enemy)
	var kind := str(shown["kind"])
	var ability := intent_planner.ability_of(enemy)
	# #605: a call and a flee name no one; guard-ally names the friend it stands by. #612: nor does
	# a surrender; the read's kind says it ("surrender").
	if kind in [EnemyIntentPlanner.CALL, EnemyIntentPlanner.FLEE, EnemyIntentPlanner.SURRENDER]:
		return shown
	if kind == EnemyIntentPlanner.BELLOW:
		# #606 part 2: the roar names itself and how many it would rouse now.
		shown["move_name"] = ability.display_name if ability != null else "War Bellow"
		shown["action_id"] = String(ability.id) if ability != null else ""
		shown["rouses"] = _bellow_fellows(enemy).size()
		return shown
	if kind == EnemyIntentPlanner.GUARD_ALLY:
		var friend := actor_by_id(StringName(str(shown.get("friend_id", ""))))
		if friend != null:
			shown["target_name"] = friend.display_name
		if EnemyIntentPlanner.move_of(ability) == EnemyIntentPlanner.MOVE_HOLD_THE_LINE:
			# #606 part 2: the Jawbrace's guard-ally ends by holding the line for that friend.
			shown["move_name"] = ability.display_name
			shown["action_id"] = String(ability.id)
		return shown
	var target := actor_by_id(StringName(str(shown.get("target_id", ""))))
	if target == null:
		return {}
	var strikes_now := kind == EnemyIntentPlanner.STRIKE or (
		kind == EnemyIntentPlanner.FLANK and intent_planner.in_reach(enemy, target)
	)
	if strikes_now:
		# Hold the Door: show the strike where it will land, as the commit resolves it.
		var warden := _door_warden(enemy, target, action_by_id(StringName(str(shown.get("action_id", "")))))
		if warden != target:
			shown["redirected_from"] = String(target.combat_id)
			shown["redirected_by"] = "Hold the Door"
			shown["target_id"] = String(warden.combat_id)
			shown["aim_location"] = ""
			target = warden
	shown["target_name"] = target.display_name
	if not strikes_now:
		return shown
	var action := action_by_id(StringName(str(shown["action_id"])))
	if action != null and action.id != &"enemy-strike":
		# #606: a special move keeps the strike icon; the read names it.
		shown["move_name"] = action.display_name
	var options := {}
	if not str(shown["aim_location"]).is_empty():
		options["aim_location"] = str(shown["aim_location"])
	var leap_cell: Dictionary = shown.get("leap_cell", {})
	if not leap_cell.is_empty():
		# A lunge's odds are the bite's, from the step it lands on.
		battlefield.probe_cell(enemy, Vector2i(int(leap_cell["x"]), int(leap_cell["y"])))
	var context := forecast_context(enemy, target, action, options)
	if not leap_cell.is_empty():
		battlefield.clear_probe(enemy)
	if context.is_empty():
		return shown
	var breakdown := Resolution.accuracy_breakdown(context)
	var damage_on_hit := _forecast_damage_on_hit(context, target)
	var injury: Dictionary = context.get("injury", {})
	shown["hit_chance"] = int(breakdown.get("effective_hit_chance", breakdown.get("hit_chance", 0)))
	shown["damage_on_hit"] = damage_on_hit
	shown["injury_chance"] = (
		int(injury.get("chance_on_hit", 0))
		if not injury.is_empty() and damage_on_hit >= int(injury.get("min_damage", 1)) else 0
	)
	return shown


func _scanned_weaknesses(enemy: BattleActor) -> PackedStringArray:
	var names: PackedStringArray = []
	if enemy.archetype_id.is_empty():
		return names
	for weakness: Dictionary in CombatIdentityCatalog.weaknesses_for(enemy.archetype_id):
		names.append(str(weakness.get("display_name", weakness.get("id", ""))))
	return names


## The elements this enemy's attunement prices below full damage: its own and its two wheel
## neighbours (element matrix target axis, `same` 0.5 and `neighbour` 0.75). An unattuned enemy
## resists nothing.
func _scanned_resistances(enemy: BattleActor) -> PackedStringArray:
	var resisted: PackedStringArray = []
	if enemy.element_id.is_empty():
		return resisted
	for element: StringName in ElementWheel.ORDER:
		var steps := ElementWheel.distance(element, enemy.element_id)
		if steps >= 0 and steps <= 1:
			resisted.append(String(element))
	return resisted


## PROVISIONAL (called-shots task 12): how many HP of expected damage one full injury is
## worth to the AI. A balance-facilitator number, not a ratified rule.
const PROVISIONAL_AI_INJURY_VALUE := 6


## Called-shots task 12: picks the aim the enemy's action should use, or `{}` for an ordinary
## attack. Bounded to the action's authored profiles, legal through the same `_query_aim` and
## scheduler gates the player faces, and scored from FORECAST data only (hit chance, damage
## on hit, injury chance): the committed roll is never consulted. Observable state only:
## authored anatomy exposure, cover, visibility, and the target's existing injuries.
func choose_enemy_aim(actor: BattleActor, target: BattleActor, action: CombatAction) -> Dictionary:
	if actor == null or target == null or action == null or action.aim_profiles.is_empty():
		return {}
	var best := {}
	var best_value := _enemy_attack_value(actor, target, action, {})
	if best_value < 0.0:
		return {}
	var locations: Array = action.aim_profiles.keys()
	locations.sort()
	for location: Variant in locations:
		var location_id := StringName(str(location))
		# An already-injured part has nothing more to lose: the aim would pay for nothing.
		if target.injuries.has(str(location_id)):
			continue
		var legality := _query_aim(actor, target, action, location_id)
		if not bool(legality.get("allowed", false)):
			continue
		if not _enemy_can_pay(actor, CalledShot.priced_action(action, location_id)):
			continue
		var options := {"aim_location": str(location_id)}
		# A shot held up to the minimum chance by the clamp is a coin toss the surcharge
		# cannot improve; the floor is never a reason to pay more.
		var breakdown := Resolution.accuracy_breakdown(forecast_context(actor, target, action, options))
		if int(breakdown.get("clamp_adjustment", 0)) > 0:
			continue
		var value := _enemy_attack_value(actor, target, action, options)
		if value > best_value:
			best_value = value
			best = options
	return best


## Cost-only affordability for a candidate, independent of whose turn it is. Under charge time
## the surcharge's legality was already settled by `_query_aim` against the action cost limit,
## so every candidate that reaches here can be paid.
func _enemy_can_pay(_actor: BattleActor, _priced: CombatAction) -> bool:
	return true


## Expected value of one attack from its forecast: hit% × damage on hit, plus the injury's
## overall chance weighted by PROVISIONAL_AI_INJURY_VALUE when the quoted damage can reach
## the authored threshold. Returns -1 when the attack cannot be forecast at all.
func _enemy_attack_value(actor: BattleActor, target: BattleActor, action: CombatAction, options: Dictionary) -> float:
	var context := forecast_context(actor, target, action, options)
	if context.is_empty():
		return -1.0
	var breakdown := Resolution.accuracy_breakdown(context)
	var hit_chance := float(breakdown.get("effective_hit_chance", breakdown.get("hit_chance", 100))) / 100.0
	var damage_on_hit := _forecast_damage_on_hit(context, target)
	var value := hit_chance * float(damage_on_hit)
	var injury: Dictionary = context.get("injury", {})
	if not injury.is_empty() and damage_on_hit >= int(injury.get("min_damage", 1)):
		var overall := hit_chance * float(int(injury.get("chance_on_hit", 0))) / 100.0
		value += overall * float(PROVISIONAL_AI_INJURY_VALUE)
	return value


## Grid-capable enemies spend movement on height and rear access before closing directly. The
## capability check keeps zone combat on its legacy attack-or-pass behavior and avoids a concrete
## GridBattlefieldModel dependency at this consumer seam.
##
## Before, never instead: a stand that can't strike must be nearer than the cell the enemy holds,
## or as near and better. Each turn then makes progress until a striking stand is in the choice.
## With no such stand (a detour around a wall), every reachable one is weighed as it was.
func _best_enemy_position(actor: BattleActor, target: BattleActor) -> StringName:
	var capabilities: Dictionary = battlefield.capabilities()
	if not bool(capabilities.get("cells", false)):
		return &""
	var target_position: Dictionary = battlefield.describe_position(battlefield.position_of(target))
	if not target_position.has("cell"):
		return &""
	var target_cell: Vector2i = target_position["cell"]
	var enemy_action := action_by_id(&"enemy-strike")
	var melee := enemy_action != null and enemy_action.target_profile == &"melee"
	var jump := actor.jump()
	var held := battlefield.position_of(actor)
	var held_at: Dictionary = battlefield.describe_position(held)
	var held_distance := -1
	var held_score := 0
	if held_at.has("cell"):
		held_distance = GridMetric.distance(held_at["cell"], target_cell)
		held_score = _enemy_position_score(held, held_at, target_position, target)
	var candidates: Array[StringName] = battlefield.reachable_positions(actor, _enemy_move_budget(actor))
	var best := &""
	var best_score := -2147483648
	var best_advances := false
	for candidate in candidates:
		var described: Dictionary = battlefield.describe_position(candidate)
		if not described.has("cell"):
			continue
		var score := _enemy_position_score(candidate, described, target_position, target)
		var distance := GridMetric.distance(described["cell"], target_cell)
		# `target_query`'s melee rule, asked of a cell the enemy is not standing on yet.
		var rise := absi(int(described.get("elevation", 0)) - int(target_position.get("elevation", 0)))
		var advances := (
			(melee and distance <= 1 and rise <= jump)
			or distance < held_distance
			or (distance == held_distance and score > held_score)
		)
		if best_advances and not advances:
			continue
		# Tie-break through String: StringName's `<` orders by interning pointer,
		# which varies with process history — the same tie resolved differently
		# in two tests of one run before this was made genuinely lexical.
		if (
			(advances and not best_advances)
			or score > best_score
			or (score == best_score and (best == &"" or String(candidate) < String(best)))
		):
			best = candidate
			best_score = score
			best_advances = advances
	return best


func _enemy_position_score(
	candidate_position: StringName,
	candidate: Dictionary,
	target_position: Dictionary,
	target: BattleActor,
) -> int:
	var candidate_cell: Vector2i = candidate.get("cell", Vector2i.ZERO)
	var target_cell: Vector2i = target_position.get("cell", Vector2i.ZERO)
	var delta := candidate_cell - target_cell
	var distance := GridMetric.distance(candidate_cell, target_cell)
	var score := int(candidate.get("elevation", 0)) * 1000 - distance
	if distance <= 1:
		score += 500
	if battlefield.cover_bonus_at(target, candidate_position) > 0:
		score += _ENEMY_COVER_POSITION_SCORE
	var attack_direction := _facing_for_delta(delta)
	if attack_direction != &"" and attack_direction == _opposite_facing(battlefield.facing_of(target)):
		score += 1000
	return score


## The CT an enemy may spend walking: the largest action's, less for its injuries.
func enemy_move_budget(actor: BattleActor) -> int:
	return _enemy_move_budget(actor)


func _enemy_move_budget(actor: BattleActor) -> int:
	return int(
		float(rules.maximum_action_ct_cost if rules != null else 0)
		/ maxf(_move_cost_multiplier(actor), 0.01)
	)


func _resolve_enemy_move(actor: BattleActor, target: BattleActor, destination: StringName) -> void:
	var path: Dictionary = battlefield.path_query(actor, destination)
	if not bool(path.get("allowed", false)):
		_force_pass(actor)
		return
	var move_action := CombatAction.new()
	move_action.id = &"__enemy_grid_move__"
	move_action.display_name = "Move"
	move_action.kind = CombatAction.Kind.MOVE
	move_action.verb = CombatAction.Verb.MOVE
	move_action.target_profile = &"self"
	move_action.destination = destination
	move_action.ap_cost = 1
	move_action.ct_cost = _injured_move_ct(
		actor, int(path.get("ct_cost", rules.move_ct_cost if rules != null else 0))
	)
	var commit_result := scheduler.commit(actor, move_action)
	if not bool(commit_result.get("allowed", false)):
		_force_pass(actor)
		return
	var outcome := _apply_action(actor, target, move_action)
	_finish_hold_turn(actor)
	_check_holds()
	outcome["action_id"] = move_action.id
	outcome["verb"] = move_action.verb
	outcome["ap_cost"] = move_action.ap_cost
	outcome["ct_spent"] = int(commit_result.get("ct_spent", 0))
	outcome["ap_remaining"] = actor.action_points
	outcome["charge_remaining"] = int(commit_result.get("charge", 0))
	outcome["intent"] = _enemy_turn_intent
	_emit_event(&"action_resolved", actor, target, outcome)
	_face_toward(actor, target)
	scheduler.release(actor)


func _face_toward(actor: BattleActor, target: BattleActor) -> void:
	var capabilities: Dictionary = battlefield.capabilities()
	if not bool(capabilities.get("facing", false)) or not bool(capabilities.get("cells", false)):
		return
	var actor_position: Dictionary = battlefield.describe_position(battlefield.position_of(actor))
	var target_position: Dictionary = battlefield.describe_position(battlefield.position_of(target))
	if not actor_position.has("cell") or not target_position.has("cell"):
		return
	var actor_cell: Vector2i = actor_position.get("cell", Vector2i.ZERO)
	var target_cell: Vector2i = target_position.get("cell", Vector2i.ZERO)
	var facing := _facing_for_delta(target_cell - actor_cell)
	if facing != &"":
		battlefield.set_facing(actor, facing)


func _facing_for_delta(delta: Vector2i) -> StringName:
	return GridBattlefieldModel.facing_for_delta(delta)


func _opposite_facing(facing: StringName) -> StringName:
	return GridBattlefieldModel.opposite_facing(facing)


## An enemy that cannot afford its action or cannot reach a target still has to leave
## readiness — otherwise the scheduler would keep re-selecting it (AP: still "unacted
## this round"; CT: still at or above READY_AT) and the battle would hang. A zero-cost
## PASS action is the cleanest way to say "this turn happened and produced nothing"
## through the same commit()/release() pair every other action uses, so the scheduler's
## round/acted bookkeeping updates exactly as if a real action had resolved.
func _force_pass(actor: BattleActor) -> void:
	_finish_hold_turn(actor)
	var result := scheduler.commit(actor, _pass_action())
	if bool(result.get("allowed", false)):
		scheduler.release(actor)
	else:
		# Two bounded attempts: a normal yield preserves scheduler-specific wait semantics. If
		# that is refused by the same non-resource gate (for example an interrupt), consume the
		# readiness with zero refund. Never return with this actor still selectable forever.
		var yielded := scheduler.yield_turn(actor)
		if not bool(yielded.get("allowed", false)):
			var forced := scheduler.force_advance(actor)
			if not bool(forced.get("allowed", false)):
				# Contract violation: force_advance may only refuse not_participating,
				# and a stuck-selectable actor is exactly the hang this path prevents.
				push_error("CombatController._force_pass(): force_advance refused for %s (%s)." % [
					actor.combat_id, str(forced.get("blocked_by", ""))])


func _pass_action() -> CombatAction:
	var action := CombatAction.new()
	action.id = &"__scheduler_pass__"
	action.kind = CombatAction.Kind.PASS
	action.verb = CombatAction.Verb.DEFEND
	action.ap_cost = 0
	action.ct_cost = 0
	return action


## Whether `actor` can pay for `action` specifically, as opposed to `scheduler.can_act()`
## which only answers "is it structurally your turn". The AP scheduler exposes this via
## `can_afford()` (not part of the base `TurnScheduler` contract, since only a resource-
## metered model needs it). The CT scheduler exposes it too, but only for moves: every
## authored action costs at most `maximum_action_ct_cost` (60) against a 100 threshold, while a
## move path is priced per cell and is capped at the actor's banked charge (owner ruling
## 2026-10-10, #281 G6a). This is
## checked via `has_method()` rather than a concrete-type check so this file still never
## names `ChargeTimeScheduler`.
func _can_afford(actor: BattleActor, action: CombatAction) -> Dictionary:
	if scheduler.has_method("can_afford"):
		return scheduler.call("can_afford", actor, action)
	return scheduler.can_act(actor)


func _move_destination(action: CombatAction, options: Dictionary) -> StringName:
	var authored: Variant = options.get("destination", action.destination)
	return StringName(str(authored))


func _query_aim(
	actor: BattleActor, target: BattleActor, action: CombatAction, location: StringName,
) -> Dictionary:
	var accuracy_enabled := (
		actor != null and target != null
		and not _positional_resolution_context(actor, target).is_empty()
	)
	var cover: Dictionary = (
		battlefield.location_cover(actor, target) if actor != null and target != null else {}
	)
	var aim := CalledShot.query(
		action, target, location, accuracy_enabled, rules.maximum_action_ct_cost, cover
	)
	# Character build (owner 2026-12-21): Heavy Hand aims worse, Steady Aim better (never past
	# no penalty); Bonebreaker's aimed hits injure more often. Read here, so the gate, the AI's
	# choice and the forecast all quote the same numbers.
	var member := BuildEffects.member_of(actor)
	if member != null and bool(aim.get("allowed", false)):
		var delta := BuildEffects.aim_penalty_delta(member)
		if delta != 0 and aim.has("accuracy_penalty"):
			aim["accuracy_penalty"] = maxi(int(aim["accuracy_penalty"]) + delta, 0)
		var injury_points := BuildEffects.injury_chance_points(member)
		if injury_points != 0 and aim.get("injury") is Dictionary:
			var injury: Dictionary = aim["injury"]
			injury["chance_on_hit"] = clampi(int(injury.get("chance_on_hit", 0)) + injury_points, 0, 100)
	return aim


## AP prices the same weighted path the enemy/CT move path quotes. The authored move
## action's AP cost is the per-cell rate; elevation can raise the number of cost units.
## A leg injury raises the path price before either scheduler reads it, so AP units and CT
## both grow and NPCs pay the same rule (`_resolve_enemy_move`).
func _priced_move_action(
	action: CombatAction, movement: Dictionary, options: Dictionary, actor: BattleActor = null
) -> CombatAction:
	if action == null or action.kind != CombatAction.Kind.MOVE:
		return action
	var priced := action.duplicate(true) as CombatAction
	priced.destination = _move_destination(action, options)
	if movement.has("ct_cost"):
		var base_move_cost := maxi(1, rules.move_ct_cost if rules != null else 1)
		var path_ct := _injured_move_ct(actor, int(movement.get("ct_cost", base_move_cost)))
		var cost_units := maxi(1, ceili(float(path_ct) / float(base_move_cost)))
		priced.ap_cost = maxi(1, action.ap_cost) * cost_units
		priced.ct_cost = path_ct
	return priced


## While `_price_reachable()` quotes every stand of one combatant: path CT -> that path's quote
## (`{ap_cost, ct_cost, affordability, modifiers}`). A quote reads the combatant, the scheduler
## and the path's CT, never the stand, and nothing writes to those during the pass, so each
## distinct price is worked out once instead of once per stand (#642). Empty outside a pass.
var _move_quotes: Dictionary = {}
var _move_quotes_action: CombatAction = null


## `query_action_for()`'s move branch: the walk, then its price against the scheduler.
func _query_move(actor: BattleActor, action: CombatAction, options: Dictionary) -> Dictionary:
	var movement := battlefield.move_query(actor, _move_destination(action, options))
	if not bool(movement.get("allowed", false)):
		return movement
	var quote := _quote_move(action, movement, options, actor)
	var move_affordability: Dictionary = quote["affordability"]
	if not bool(move_affordability.get("allowed", false)):
		return move_affordability
	movement["ap_cost"] = quote["ap_cost"]
	movement["ct_cost"] = quote["ct_cost"]
	movement["move_modifiers"] = quote["modifiers"]
	return movement


## A move with no voice, aim, class command, effect, cell targeting or side rule: every gate
## `query_action_for()` asks ahead of its move branch then reads only the actor and the action,
## never the destination, so a pricing pass asks them once rather than per stand (#642).
static func _plain_move(action: CombatAction) -> bool:
	return (
		action.kind == CombatAction.Kind.MOVE and not action.requires_voice
		and action.class_resource_action.is_empty() and action.effect_id.is_empty()
		and action.effect_payload.is_empty() and not action.targets_cells()
		and not action.requires_ally_target() and not action.targets_any_side()
		and not _OBJECT_ONLY_EFFECTS.has(action.effect_id)
	)


## The move gate's quote for `movement`: priced, checked against the scheduler, with the
## injury modifiers the answer carries.
func _quote_move(
	action: CombatAction, movement: Dictionary, options: Dictionary, actor: BattleActor
) -> Dictionary:
	var in_pass := _move_quotes_action != null and _move_quotes_action == action
	var key: Variant = movement.get("ct_cost")
	if in_pass and _move_quotes.has(key):
		return _move_quotes[key]
	var priced_action := _priced_move_action(action, movement, options, actor)
	var quote := {
		"ap_cost": priced_action.ap_cost,
		"ct_cost": priced_action.ct_cost,
		"affordability": _can_afford(actor, priced_action),
		"modifiers": _move_cost_modifiers(actor),
	}
	if in_pass:
		_move_quotes[key] = quote
	return quote


func _injured_move_ct(actor: BattleActor, path_ct: int) -> int:
	if actor == null:
		return path_ct
	return maxi(1, ceili(float(path_ct) * _move_cost_multiplier(actor)))


## Injuries and the Discipline's footwork (S4) price a path together; NPCs pay the same rule.
func _move_cost_modifiers(actor: BattleActor) -> Array[Dictionary]:
	var modifiers := CombatInjury.move_cost_modifiers(actor)
	modifiers.append_array(DisciplineProfile.move_cost_modifiers(actor))
	modifiers.append_array(_grip_move_modifiers(actor))
	return modifiers


func _move_cost_multiplier(actor: BattleActor) -> float:
	var percent := 0
	for modifier: Dictionary in _move_cost_modifiers(actor):
		percent += int(modifier["percent"])
	return maxf(0.0, 1.0 + float(percent) / 100.0)


func _apply_action(
	actor: BattleActor, target: BattleActor, action: CombatAction, options: Dictionary = {}
) -> Dictionary:
	var result: Dictionary = {"message": "%s uses %s." % [actor.display_name, action.display_name]}
	_spend_blindside(actor, action)
	_drop_another_face(actor, action)
	if options.has("_object"):
		result.merge(_apply_object_action(actor, action, options), true)
		return result
	if action.targets_cells():
		result.merge(_apply_cell_action(actor, action, options), true)
		if action.balance_shift != 0:
			_change_balance(action.balance_shift, actor)
		return result
	match action.kind:
		CombatAction.Kind.ATTACK:
			result.merge(_resolve_attack(actor, target, action, options), true)
			if not action.effect_id.is_empty():
				result.merge(_apply_effect_after_attack(actor, target, action, result), true)
		CombatAction.Kind.CAST:
			result.merge(_resolve_attack(actor, target, action, options), true)
		CombatAction.Kind.DEFINING_STRIKE:
			result.merge(_resolve_defining_strike(actor, target, action, options), true)
		CombatAction.Kind.GUARD:
			actor.guarding = true
			result["message"] = "%s guards; incoming damage is reduced." % actor.display_name
		CombatAction.Kind.STABILIZE:
			actor.guarding = true
			_shift_toward_center(action.center_pull, actor)
			result["message"] = "%s steadies the field toward equilibrium." % actor.display_name
		CombatAction.Kind.MOVE:
			var movement := battlefield.move(actor, action.destination)
			result.merge(movement, true)
			result["path_cells"] = _describe_path_cells(result.get("path", []))
			# The log names the walk's length; `destination` is the grid's internal position key.
			var steps := maxi(0, (result.get("path", []) as Array).size() - 1)
			result["message"] = "%s moves %s." % [actor.display_name, GridMetric.steps_text(steps)]
			if bool(movement.get("allowed", false)):
				result["hazard"] = _hazard_on_path(actor, result["path_cells"])
				# Threads read this: a Daylight contract fires on a MOVE ending inside its field.
				var landed: Variant = _actor_cell(actor)
				result["ended_in_light"] = (
					int(light.field_at(landed as Vector2i).get("id", 0)) if landed is Vector2i else 0
				)
		CombatAction.Kind.RESOLUTION:
			result["outcome_id"] = action.outcome_id
			result["message"] = "%s chooses %s." % [actor.display_name, action.display_name]
		CombatAction.Kind.PASS:
			if not action.ancestry_signature.is_empty():
				result.merge(_apply_signature(actor, target, action), true)
	if action.kind != CombatAction.Kind.RESOLUTION:
		if action.balance_shift != 0:
			_change_balance(action.balance_shift, actor)
		elif action.kind != CombatAction.Kind.STABILIZE and action.center_pull > 0:
			_shift_toward_center(action.center_pull, actor)
	return result


## Converts model-owned opaque handles at the controller boundary. Presentation receives
## renderable cells without learning GridBattlefieldModel's handle serialization.
func _describe_path_cells(value: Variant) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if battlefield == null or value is not Array:
		return cells
	var in_pass := _move_quotes_action != null
	if in_pass and _walk_cells_known:
		# The pass's paths are the memo search's walks, which carry their cells (#642).
		var walked: Variant = battlefield.call("memo_walk_cells", value)
		if walked != null:
			return walked
	for handle_value: Variant in value as Array:
		var handle: StringName = (
			handle_value if handle_value is StringName else StringName(str(handle_value))
		)
		# While a pricing pass runs the board holds still, so each handle is described once:
		# its stands' paths share most of their cells (#642).
		var cell_value: Variant = _path_cell_memo.get(handle) if in_pass else null
		if cell_value == null:
			cell_value = (battlefield.describe_position(handle) as Dictionary).get("cell")
			if in_pass and cell_value is Vector2i:
				_path_cell_memo[handle] = cell_value
		if cell_value is not Vector2i:
			return []
		cells.append(cell_value)
	return cells


## `_describe_path_cells()`'s cells by handle during one `_price_reachable()` pass.
var _path_cell_memo: Dictionary = {}
## Whether the battlefield of the running pass answers `memo_walk_cells()`.
var _walk_cells_known := false


func _query_defining_strike(target: BattleActor, weakness_id: StringName) -> Dictionary:
	if target == null or target.archetype_id.is_empty():
		return _blocked(
			&"archetype", "This enemy has no authored Defining Strike table.", {"type": &"archetype"}
		)
	if weakness_id.is_empty():
		return _blocked(
			&"weakness",
			"Choose a discovered weakness to name.",
			{"type": &"discovered_weakness", "available": target.discovered_weakness_ids.size()},
		)
	var weakness := CombatIdentityCatalog.weakness(target.archetype_id, weakness_id)
	if weakness.is_empty():
		return _blocked(
			&"weakness", "Unknown weakness for this archetype.", {"type": &"authored_weakness"}
		)
	if weakness_id not in target.discovered_weakness_ids:
		return _blocked(
			&"weakness",
			"That weakness has not been discovered.",
			{"type": &"discovered_weakness", "weakness_id": weakness_id},
		)
	return _allowed({"weakness": weakness})


func _query_cast(
	actor: BattleActor, target: BattleActor, action: CombatAction, options: Dictionary
) -> Dictionary:
	var requested := str(options.get("ability_id", ""))
	if requested.is_empty():
		return _blocked(
			&"ability",
			"Select an action ability from this unit's loadout to cast.",
			{"type": &"ability_selection"},
		)
	var ability := _cast_ability(actor, options)
	if ability == null:
		return _blocked(
			&"ability",
			"Equip %s in this unit's action loadout before casting it." % requested,
			{"type": &"unit_loadout", "ability_id": requested},
		)
	var context := forecast_context(actor, target, action, options)
	var terms := _positional_terms(actor, target)
	var resolution := _finalize_resolution_damage(
		Resolution.resolve(context), target,
		int((context.get("positioning", {}) as Dictionary).get("cover_bonus", terms["cover_bonus"])),
		int(context.get("defense_bypass", 0)),
		bool(context.get("target_guarded", false)),
	)
	if not bool(resolution.get("allowed", false)):
		return resolution
	var soul_cost := 0.0
	for write: Dictionary in resolution.get("writes", []):
		if StringName(str(write.get("kind", ""))) == &"soul_meter":
			soul_cost = -float(write.get("delta", 0.0))
	return _allowed({
		"ability_id": ability.id,
		"breath_cost": _breath_cost_for(actor, ability.breath_cost),
		"soul_cost": soul_cost,
		"context": context,
		"resolution": resolution,
	})


func _query_attack_resolution(
	actor: BattleActor, target: BattleActor, action: CombatAction, options: Dictionary
) -> Dictionary:
	var context := forecast_context(actor, target, action, options)
	var resolution := _finalize_resolution_damage(
		Resolution.resolve(context), target,
		int((context.get("positioning", {}) as Dictionary).get("cover_bonus", 0)),
		int(context.get("defense_bypass", 0)),
		bool(context.get("target_guarded", false)),
	)
	if not bool(resolution.get("allowed", false)):
		return resolution
	return _allowed({"context": context, "resolution": resolution})


func _cast_ability(actor: BattleActor, options: Dictionary) -> AbilityDefinition:
	var requested := str(options.get("ability_id", ""))
	if requested.is_empty() or actor == null or _tactical_tables == null:
		return null
	for ability: AbilityDefinition in _tactical_tables.abilities_for_unit(
		_actor_unit_id(actor), AbilityDefinition.SLOT_ACTION
	):
		if ability.id == requested:
			return _abilities.get(requested) as AbilityDefinition
	return null


func _actor_unit_id(actor: BattleActor) -> String:
	if actor == null:
		return ""
	if actor.source_member != null:
		return actor.source_member.id
	return String(actor.archetype_id)


## `elements` are the cast's composition elements. A party caster's held Tones lower fizzle
## through `fizzle.tone_bonus` (SR9, owner 2026-11-08; `docs/architecture-chargen-dramgid.md`
## §4.2): the learned part of the LOWEST tone across the composition. An untrained tone adds 0,
## so off-tone casting is never penalized. An explicit `tone_bonus` in `options.fizzle` wins.
func _fizzle_context(actor: BattleActor, options: Dictionary, elements: Array = []) -> Dictionary:
	var raw: Variant = options.get("fizzle", {})
	var context: Dictionary = raw.duplicate(true) if raw is Dictionary else {}
	if not context.has("harmonic_accord") and not context.has("agreement_integrity"):
		# #349: an explicit frozen context (headless replay) wins; otherwise the actor's frozen
		# per-action sample; otherwise the legacy per-battle float, byte-identical to before.
		var frozen: Dictionary = (
			options["accord_context"] as Dictionary
			if options.get("accord_context") is Dictionary
			else accord_context_for(actor)
		)
		var accord := agreement_integrity
		if not frozen.is_empty():
			accord = clampf(float(frozen.get("harmonic_accord", agreement_integrity)), 0.0, 100.0)
			context["accord_context"] = frozen.duplicate(true)
		context["harmonic_accord"] = accord
		context["agreement_integrity"] = accord # alias wave, #329
	# DRAMGID §3.9 F3b: Intuition replaced Pitch. The context key stays `pitch` because
	# Resolution's fizzle inputs read it under that name.
	if not context.has("pitch"):
		context["pitch"] = actor.attribute_value(&"intuition")
	if actor.source_member != null and not context.has("patron"):
		context["patron"] = actor.source_member.patron
	if (
		actor.source_member != null
		and skill_check_service != null
		and not context.has("tone_bonus")
		and not elements.is_empty()
	):
		context["tone_bonus"] = skill_check_service.tone_bonus_for(actor.source_member, elements)
	# Ancestry Inheritances (owner item 53): the caster's Pattern attunement takes points off
	# the fizzle. Caster side only; the actor's target-side `element_id` is never set by it.
	if actor.source_member != null and not context.has("ancestry_relief") and not elements.is_empty():
		var relief := AncestryKits.fizzle_relief(actor.source_member, elements)
		if relief > 0.0:
			context["ancestry_relief"] = relief
	# Deep Breath (owner 2026-12-21): the trait's fizzle cost, added after the formula.
	if actor.source_member != null and not context.has("build_fizzle"):
		var build_fizzle := BuildEffects.fizzle_points(actor.source_member)
		if build_fizzle > 0.0:
			context["build_fizzle"] = build_fizzle
	return context


func _resolved_attack(
	actor: BattleActor,
	target: BattleActor,
	action: CombatAction,
	options: Dictionary,
) -> Dictionary:
	if options.has("_resolution"):
		var cached := (options["_resolution"] as Dictionary).duplicate(true)
		for write: Dictionary in cached.get("writes", []):
			if (
			StringName(str(write.get("kind", ""))) == &"hp"
				and String(write.get("target_id", "")) == String(target.combat_id)
			):
				return cached
	var context := forecast_context(actor, target, action, options)
	return _finalize_resolution_damage(
		Resolution.resolve(context), target,
		int((context.get("positioning", {}) as Dictionary).get("cover_bonus", 0)),
		int(context.get("defense_bypass", 0)),
		bool(context.get("target_guarded", false)),
	)


## Owner item 43, 2026-11-09 (#639): Guard cuts a guarded target's next landed hit by
## three-quarters. The hit deals a quarter, rounded down, and never less than 1, as the legacy
## half did. The hit spends Guard; a miss or a fizzle does not. UNSEAT breaks Guard before its own
## damage lands, so its hit is never reduced (`forecast_context` leaves `target_guarded` off).
const GUARD_DAMAGE_DIVISOR := 4


static func guarded_damage(damage: int) -> int:
	return maxi(1, floori(float(damage) / GUARD_DAMAGE_DIVISOR))


func _finalize_resolution_damage(
	resolution: Dictionary, target: BattleActor, cover_bonus: int, defense_bypass: int = 0,
	guarded: bool = false,
) -> Dictionary:
	if not bool(resolution.get("allowed", false)):
		return resolution
	var finalized := resolution.duplicate(true)
	var damage := 0
	var has_damage := bool(finalized.get("direct_damage_enabled", true)) or int(finalized.get("damage", 0)) > 0
	if has_damage and bool(finalized.get("hit", true)) and not bool(finalized.get("fizzled", false)):
		damage = maxi(
			1,
			int(finalized.get("damage", 0))
			- maxi(target.effective_defense() - maxi(defense_bypass, 0), 0)
			- int(target.balance_effects.get("defense_bonus", 0))
			- cover_bonus,
		)
		damage = Resolution.critical_damage(damage, bool(finalized.get("critical", false)))
		if guarded:
			damage = guarded_damage(damage)
			finalized["guard_spent"] = true
	finalized["damage"] = damage
	var writes: Array = finalized.get("writes", [])
	for write: Dictionary in writes:
		if StringName(str(write.get("kind", ""))) != &"hp":
			continue
		write["before"] = target.hp
		write["after"] = maxi(target.hp - damage, 0)
		# Hard to Kill (owner 2026-12-21): once per fight a blow that would down the holder
		# leaves them at 1 HP. Read here, so the forecast names it too; spent where HP lands.
		if int(write["after"]) <= 0 and target.hp > 0 and _hard_to_kill_ready(target):
			write["after"] = 1
			write["hard_to_kill"] = true
			finalized["hard_to_kill"] = true
		write["delta"] = int(write["after"]) - target.hp
	if finalized.has("injury"):
		# Injury eligibility is decided HERE, after hit and mitigation: a miss or a fizzle never
		# injures, and a hit below the authored damage threshold does not either.
		var injury: Dictionary = finalized["injury"]
		var eligible := (
			bool(finalized.get("hit", true)) and not bool(finalized.get("fizzled", false))
			and damage >= int(injury.get("min_damage", 1))
		)
		injury["eligible"] = eligible
		injury["applies"] = eligible and bool(injury.get("rolled", false))
		# Serious escalation: same roll, higher authored threshold on the same mitigated damage.
		var serious: Dictionary = injury.get("serious", {})
		injury["escalated"] = (
			bool(injury["applies"]) and not serious.is_empty()
			and damage >= int(serious.get("min_damage", 2147483647))
		)
		if bool(injury["escalated"]):
			injury["id"] = str(serious.get("id", injury.get("id", "")))
			injury["severity"] = CombatInjury.PERSISTENT_SEVERITY
			injury["effects"] = (serious.get("effects", {}) as Dictionary).duplicate(true)
		# Snarlin's The Shape That Survives: the first Injury each battle is negated. Read here,
		# where forecast and commit both finalize, so the forecast names it too.
		if _shape_ready(target):
			injury["negated"] = true
		if bool(injury.get("negated", false)) and bool(injury["applies"]):
			injury["applies"] = false
			injury["escalated"] = false
			writes.append({"kind": "injury_negated", "target_id": String(target.combat_id), "injury_id": str(injury.get("id", ""))})
		if bool(injury["applies"]):
			writes.append({
				"kind": "injury", "target_id": String(target.combat_id),
				"injury": injury.duplicate(true),
			})
		finalized["writes"] = writes
	var action_log: Dictionary = finalized.get("action_log", {})
	if not action_log.is_empty():
		action_log["deltas"] = writes.duplicate(true)
		finalized["action_log"] = action_log
	return finalized


## #285 slice 4: resources may soften an HP loss before it lands (Reflection on the target,
## Last Washing from any ally). The write is changed IN PLACE, so every later reader of the
## resolution (logs, refunds, the fall check) sees the HP that actually landed.
func _adjust_incoming_hp(actor: BattleActor, target: BattleActor, write: Dictionary) -> void:
	var before := target.hp
	var after := int(write.get("after", before))
	if after >= before:
		return
	var adjusted := _class_resource_of(target).adjust_incoming_hp(actor.combat_id, target.combat_id, before, after)
	for other: BattleActor in allies + enemies:
		if other != target:
			adjusted = _class_resource_of(other).adjust_incoming_hp(actor.combat_id, target.combat_id, before, adjusted)
	adjusted = clampi(adjusted, 0, before)
	if adjusted != after:
		write["after"] = adjusted
		write["delta"] = adjusted - before


func _apply_resolution_writes(
	actor: BattleActor,
	target: BattleActor,
	resolution: Dictionary,
	apply_tile_writes: bool = true,
	cause: StringName = &"attack",
) -> void:
	# Cinder-Ink (owner item 53): holders whose Aftertone a foe's write failed to strip; the
	# matching `aftertone_spent` is then not counted either.
	var kept_by_ink: Dictionary = {}
	for write: Dictionary in resolution.get("writes", []):
		match StringName(write.get("kind", "")):
			&"hp":
				var hp_before := target.hp
				_adjust_incoming_hp(actor, target, write)
				target.hp = int(write.get("after", target.hp))
				if bool(write.get("hard_to_kill", false)) and _hard_to_kill_ready(target):
					_build_spent[_build_key(GeneralPerks.HARD_TO_KILL, target)] = true
					_emit_event(&"hard_to_kill", actor, target, {
						"message": "%s should be down, and is not." % target.display_name,
					})
				# #223 class-resource hooks fire from the one place HP actually changes.
				var lost := hp_before - target.hp
				if lost > 0:
					_class_resource_of(target).on_damage_taken(lost, actor.combat_id)
				if hp_before > 0 and target.hp <= 0:
					_class_resource_of(actor).on_kill(target.combat_id, cause)
					_notify_combatant_fell(target.combat_id)
			&"dot":
				# Seam v2: damage-over-time is an HP loss whose kill cause is &"dot" regardless of
				# the action that queued it (Husk-bearer Hunger keys refunds on that cause).
				var dot_before := target.hp
				_adjust_incoming_hp(actor, target, write)
				target.hp = int(write.get("after", target.hp))
				var dot_lost := dot_before - target.hp
				if dot_lost > 0:
					_class_resource_of(target).on_damage_taken(dot_lost, actor.combat_id)
				if dot_before > 0 and target.hp <= 0:
					_class_resource_of(actor).on_kill(target.combat_id, &"dot")
					_notify_combatant_fell(target.combat_id)
			&"injury":
				var applied := CombatInjury.apply(
					target, write.get("injury", {}),
					"%s|%d|%s|%s" % [
						str(resolution.get("battle_id", "")), int(resolution.get("tick", 0)),
						String(actor.combat_id), str(resolution.get("ability_id", "")),
					],
					int(resolution.get("tick", 0)),
				)
				if bool(applied.get("applied", false)):
					_emit_event(&"injury_applied", actor, target, applied)
					_interrupt_voice(target)
			&"injury_negated":
				var shaped := _actor_by_id(str(write.get("target_id", "")))
				if shaped != null and _shape_ready(shaped):
					_shape_spent[String(shaped.combat_id)] = true
					_emit_event(&"injury_negated", actor, shaped, {
						"pattern": "the_shape_that_survives", "injury_id": str(write.get("injury_id", "")),
						"message": "%s takes another shape; the wound does not hold." % shaped.display_name,
					})
			&"breath":
				actor.breath = int(write.get("after", actor.breath))
			&"aftertones":
				var aftertone_actor := _actor_by_id(str(write.get("target_id", actor.combat_id)))
				if (
					aftertone_actor != null
					and _aftertone_writes(write, aftertone_actor.aftertones).size() < aftertone_actor.aftertones.size()
					and _cinder_ink_keeps(aftertone_actor, actor, "aftertone")
				):
					kept_by_ink[String(aftertone_actor.combat_id)] = true
				elif aftertone_actor != null:
					var removed := maxi(0, aftertone_actor.aftertones.size() - _aftertone_writes(write, aftertone_actor.aftertones).size())
					aftertone_actor.aftertones = _aftertone_writes(write, aftertone_actor.aftertones)
					spent_aftertones += removed
			&"tempo":
				var tempo_actor := _actor_by_id(str(write.get("target_id", actor.combat_id)))
				var lowered := tempo_actor != null and int(write.get("after", tempo_actor.tempo)) < tempo_actor.tempo
				if lowered and _steady_pulse_holds(tempo_actor, actor):
					pass
				elif lowered and _cinder_ink_keeps(tempo_actor, actor, "tempo"):
					pass
				elif tempo_actor != null:
					tempo_actor.tempo = int(write.get("after", tempo_actor.tempo))
			&"aftertone_spent":
				if kept_by_ink.has(str(write.get("target_id", ""))):
					continue
				spent_aftertones += int(write.get("count", 1))
				if write.has("consumed"):
					_check_holds("consumed")
					_emit_event(&"aftertone_consumed", actor, target, {"aftertone": (write["consumed"] as Dictionary).duplicate(true)})
			&"last_cast_element":
				var cast_actor := _actor_by_id(str(write.get("target_id", actor.combat_id)))
				if cast_actor != null:
					cast_actor.last_cast_element = StringName(str(write.get("after", "")))
			&"triad_effect":
				_apply_triad_effect(actor, target, write)
			&"soul_meter":
				# Owner ruling (docs/game-identity.md ruling 3, reaffirmed 2026-09-08 on
				# #286): the Soul Gauge rises ONLY through an act of Agreement, which is a
				# tagged quest outcome. Combat may spend it and may never return it, so this
				# write is clamped to a decrease rather than trusted. `Resolution` only ever
				# emits a spend here; the clamp is the guard, not the mechanism.
				if _pays_soul(actor):
					_set_soul_meter(
						minf(float(write.get("after", _soul_meter())), _soul_meter()),
						"battle:soul_cost:%s" % str(resolution.get("ability_id", cause)),
					)
			&"tile_state":
				if not apply_tile_writes:
					continue
				var cell := Vector2i(int(write.get("x", 0)), int(write.get("y", 0)))
				var live_tile := tile_state_at(cell)
				var after: Dictionary = write.get("after", {})
				if live_tile != null and not after.is_empty():
					live_tile.charge_element_id = StringName(after.get("charge_element_id", ""))
					live_tile.charge_level = int(after.get("charge_level", 0))
					live_tile.height_delta = int(after.get("height_delta", live_tile.height_delta))
					live_tile.hush = bool(after.get("hush", live_tile.hush))
			&"burning":
				_apply_burning(target, StringName(str(write.get("source_id", actor.combat_id))))
			&"douse":
				_apply_douse(actor, target)
			&"fire_line":
				_create_fire_line(
					StringName(str(write.get("owner_id", actor.combat_id))),
					FireField.cells_from_data(write.get("cells", [])),
					String(write.get("label", "firebreak")),
				)
			&"crown_release":
				_release_crown(actor, write)
			&"exposed":
				_apply_exposed(
					target, StringName(str(write.get("source_id", actor.combat_id))),
					int(write.get("checkpoints", LightField.EXPOSED_CHECKPOINTS)),
				)
			&"veiled":
				_apply_veiled(target, StringName(str(write.get("source_id", actor.combat_id))))
			&"reveal_signature":
				_reveal_signature(actor, target)
			&"lit":
				_apply_lit(
					target, StringName(str(write.get("source_id", actor.combat_id))),
					int(write.get("field_id", 0)), int(write.get("checkpoints", LightField.LIT_CHECKPOINTS)),
				)
	_check_holds()


func _notify_combatant_fell(target_id: StringName) -> void:
	_check_holds()
	for observer: BattleActor in allies + enemies:
		_class_resource_of(observer).on_combatant_fell(target_id)
	_feed_the_table(target_id)


## Weftkin's The Table (owner item 53): when any creature falls within the kit's radius, a
## living Weftkin regains Breath, at most once per round. "Everything is food for what comes
## next." A full Breath pool gains nothing and does not use the round.
func _feed_the_table(fallen_id: StringName) -> void:
	var fallen := _actor_by_id(String(fallen_id))
	var at: Variant = _actor_cell(fallen)
	if not (at is Vector2i):
		return
	for observer: BattleActor in allies + enemies:
		if observer == fallen or not observer.is_alive():
			continue
		var table := AncestryKits.breath_on_nearby_fall(observer)
		if table.is_empty():
			continue
		var key := String(observer.combat_id)
		if int(_table_fed.get(key, -1)) == round_number:
			continue
		var here: Variant = _actor_cell(observer)
		if not (here is Vector2i):
			continue
		if GridMetric.distance(here as Vector2i, at as Vector2i) > GridMetric.reach(int(table.get("radius", 0))):
			continue
		if _restore_breath(observer, observer, int(table.get("amount", 0))) > 0:
			_table_fed[key] = round_number


## Ancestry Signatures (owner item 53): who may use one, and whether it is still unspent. A
## combatant of another people gets `not_your_people`, which the bar treats as "not in kit".
func _query_signature(actor: BattleActor, action: CombatAction, target: BattleActor = null) -> Dictionary:
	var signature := String(action.ancestry_signature)
	if not AncestryKits.carries_signature(actor, action.ancestry_signature):
		return _blocked(
			&"not_your_people", "%s is not %s's Signature." % [action.display_name, actor.display_name],
			{"type": &"ancestry_signature", "signature": signature},
		)
	var key := String(actor.combat_id)
	if str(_signature_ready.get(key, "")) == signature:
		return _blocked(
			&"signature_readied", "%s is readied; it fires by itself." % action.display_name,
			{"type": &"signature_trigger", "signature": signature},
		)
	if _signature_used.has(key):
		return _blocked(
			&"signature_spent", "%s has already used %s this battle." % [actor.display_name, action.display_name],
			{"type": &"once_per_battle", "signature": signature},
		)
	if action.ancestry_signature == AncestryKits.SIGNATURE_MIRRORED_SCARS:
		if AncestryKits.scars_target(actor).is_empty():
			return _blocked(
				&"no_imposition", "No Imposition holds on %s." % actor.display_name, {"type": &"imposition"}
			)
		var cost := AncestryKits.signature_hp_cost(actor)
		if actor.hp <= cost:
			return _blocked(
				&"hp", "%s costs %d HP; %s has %d." % [action.display_name, cost, actor.display_name, actor.hp],
				{"type": &"hp", "minimum": cost + 1},
			)
	if action.ancestry_signature == AncestryKits.SIGNATURE_HOLD_THE_DOOR and target != null:
		if target == actor:
			return _blocked(
				&"target", "%s guards another ally, not %s." % [action.display_name, actor.display_name],
				{"type": &"other_ally"},
			)
		var reach := GridMetric.reach(AncestryKits.HOLD_THE_DOOR_RANGE)
		var here: Variant = _actor_cell(actor)
		var there: Variant = _actor_cell(target)
		if here is Vector2i and there is Vector2i and GridMetric.distance(here as Vector2i, there as Vector2i) > reach:
			return _blocked(
				&"blocked_by_range", "%s needs an adjacent ally; %s is not." % [action.display_name, target.display_name],
				{"type": &"range", "range": reach},
			)
	if action.ancestry_signature == AncestryKits.SIGNATURE_DOUBLE_TAP:
		var hasten := scheduler.can_hasten(actor)
		if not bool(hasten.get("allowed", false)):
			return _blocked(
				&"no_charge_time",
				"%s brings your next turn sooner; it needs charge time, and this battle runs in rounds." % action.display_name,
				{"type": &"charge_time"},
			)
	return _allowed()


## What a Signature will do, read the same way at forecast and at commit: Hold the Door's
## guarded ally, Double-Tap's charge, Another Face's last round and reach. Empty for the
## Signatures whose effect the forecast already shows.
func _signature_preview(actor: BattleActor, target: BattleActor, action: CombatAction) -> Dictionary:
	match action.ancestry_signature:
		AncestryKits.SIGNATURE_HOLD_THE_DOOR:
			return {"guarded_id": String(target.combat_id) if target != null else ""}
		AncestryKits.SIGNATURE_DOUBLE_TAP:
			return {
				"charge_sooner": AncestryKits.DOUBLE_TAP_CT,
				"charge_after": scheduler.charge_of(actor) + AncestryKits.DOUBLE_TAP_CT,
			}
		AncestryKits.SIGNATURE_ANOTHER_FACE:
			return {"until_round": round_number + 1, "range": GridMetric.reach(AncestryKits.ANOTHER_FACE_RANGE)}
	return {}


## Settle spends every AP the actor still holds (at least its authored 1). Under charge time,
## where every action ends the turn, it costs the most an action can (PROVISIONAL, item 53 j):
## the longest wait, and the hold lasts until that later turn.
func _priced_signature_action(actor: BattleActor, action: CombatAction) -> CombatAction:
	if action == null or action.ancestry_signature != AncestryKits.SIGNATURE_SETTLE:
		return action
	var priced := action.duplicate(true) as CombatAction
	priced.ap_cost = maxi(actor.action_points, maxi(action.ap_cost, 1))
	if rules != null:
		priced.ct_cost = rules.maximum_action_ct_cost
	return priced


func _apply_signature(actor: BattleActor, target: BattleActor, action: CombatAction) -> Dictionary:
	var key := String(actor.combat_id)
	var signature := action.ancestry_signature
	var out := {"signature": String(signature)}
	if AncestryKits.READIED_SIGNATURES.has(signature):
		_signature_ready[key] = String(signature)
		out["readied"] = true
		out["message"] = "%s readies %s." % [actor.display_name, action.display_name]
		_emit_event(&"signature_readied", actor, null, out.duplicate(true))
		return out
	_signature_used[key] = String(signature)
	if signature == AncestryKits.SIGNATURE_SETTLE:
		_settled[key] = true
		actor.signature_defense_bonus = AncestryKits.SETTLE_DEFENSE
		out["defense_bonus"] = AncestryKits.SETTLE_DEFENSE
		out["message"] = "%s settles: +%d defense, cannot be moved, and no Imposition holds until %s's next turn." % [
			actor.display_name, AncestryKits.SETTLE_DEFENSE, actor.display_name,
		]
	elif signature == AncestryKits.SIGNATURE_GREED_FOR_TRUTH:
		_discover_by_scan(target)
		out["revealed"] = _reveal_signature(actor, target)
		_greed_marks[key] = String(target.combat_id)
		var read := {
			"target_id": String(target.combat_id),
			"element": String(target.element_id),
			"resists": Array(_scanned_resistances(target)),
			"weaknesses": Array(_scanned_weaknesses(target)),
		}
		out["read"] = read
		out["message"] = "%s reads %s. Attunement: %s. Resists: %s. Weaknesses: %s." % [
			actor.display_name, target.display_name,
			_listed([String(target.element_id).capitalize()] if not target.element_id.is_empty() else []),
			_listed(read["resists"]), _listed(read["weaknesses"]),
		]
	elif signature == AncestryKits.SIGNATURE_PALM_TO_SOIL:
		var revealed: Array[String] = []
		var here: Variant = _actor_cell(actor)
		for foe: BattleActor in _living(_foes_of(actor)):
			var there: Variant = _actor_cell(foe)
			if here is Vector2i and there is Vector2i and GridMetric.distance(
				here as Vector2i, there as Vector2i
			) <= GridMetric.reach(AncestryKits.PALM_RADIUS):
				_reveal_signature(actor, foe)
				revealed.append(String(foe.combat_id))
		_palm_wards[key] = true
		out["revealed"] = revealed
		out["message"] = "%s lays a palm to the soil: %d %s read. Allies within %s cannot be flanked until %s's next turn." % [
			actor.display_name, revealed.size(), "enemy" if revealed.size() == 1 else "enemies",
			GridMetric.steps_text(GridMetric.reach(AncestryKits.PALM_RADIUS)), actor.display_name,
		]
	elif signature == AncestryKits.SIGNATURE_HOLD_THE_DOOR:
		out.merge(_signature_preview(actor, target, action), true)
		_door_holds[key] = String(target.combat_id)
		out["message"] = "%s holds the door: the next attack aimed at %s strikes %s instead, until %s's next turn." % [
			actor.display_name, target.display_name, actor.display_name, actor.display_name,
		]
	elif signature == AncestryKits.SIGNATURE_DOUBLE_TAP:
		var preview := _signature_preview(actor, target, action)
		var hastened := scheduler.hasten(actor, AncestryKits.DOUBLE_TAP_CT)
		out.merge(preview, true)
		out["charge_after"] = int(hastened.get("charge", preview["charge_after"]))
		out["message"] = "%s's pulse taps twice: the next turn comes %d charge sooner." % [
			actor.display_name, AncestryKits.DOUBLE_TAP_CT,
		]
	elif signature == AncestryKits.SIGNATURE_ANOTHER_FACE:
		var preview := _signature_preview(actor, target, action)
		out.merge(preview, true)
		_another_face[key] = int(preview["until_round"])
		out["message"] = "%s wears another face: no enemy farther than %s can target %s until %s attacks or casts, or round %d ends." % [
			actor.display_name, GridMetric.steps_text(int(preview["range"])), actor.display_name,
			actor.display_name, int(preview["until_round"]),
		]
	elif signature == AncestryKits.SIGNATURE_MIRRORED_SCARS:
		var removed := AncestryKits.scars_target(actor)
		var cost := AncestryKits.signature_hp_cost(actor)
		actor.impositions.erase(removed)
		actor.hp = maxi(actor.hp - cost, 1)
		out["removed"] = removed
		out["hp_paid"] = cost
		out["message"] = "%s pays %d HP to the mirror; %s is gone." % [
			actor.display_name, cost, removed.capitalize(),
		]
	_emit_event(&"signature_used", actor, target, out.duplicate(true))
	return out


static func _listed(names: Array) -> String:
	var words := PackedStringArray()
	for name: Variant in names:
		words.append(str(name))
	return "none" if words.is_empty() else ", ".join(words)


## "Until your next turn" ends here: Settle's defense and hold, Palm to Soil's flank ward.
func _expire_signature_holds(actor: BattleActor) -> void:
	var key := String(actor.combat_id)
	if _settled.erase(key):
		actor.signature_defense_bonus = 0
		_emit_event(&"signature_ended", actor, null, {"signature": String(AncestryKits.SIGNATURE_SETTLE)})
	if _palm_wards.erase(key):
		_emit_event(&"signature_ended", actor, null, {"signature": String(AncestryKits.SIGNATURE_PALM_TO_SOIL)})
	if _door_holds.erase(key):
		if _line_holders.erase(key):
			_emit_event(&"line_released", actor, null, {"move": String(EnemyIntentPlanner.MOVE_HOLD_THE_LINE)})
		else:
			_emit_event(&"signature_ended", actor, null, {"signature": String(AncestryKits.SIGNATURE_HOLD_THE_DOOR)})
	# #606 part 2: a roar's haste is spent once the roused one's turn begins; a grip holds through
	# the gripped one's next turn.
	_roused.erase(key)
	_grip_turn_started(actor)
	if _another_face.has(key) and not _another_face_holds(actor):
		_another_face.erase(key)
		_emit_event(&"signature_ended", actor, null, {"signature": String(AncestryKits.SIGNATURE_ANOTHER_FACE)})


## Hold the Door: the combatant that takes an attack `attacker` aims at `target`. A Ghorr
## holding the door for `target` takes the next attack a foe aims at it, until the Ghorr's next
## turn. Otherwise `target` itself. "Attack" reads as a weapon attack: a working (a cast, a
## spell card) or a Defining Strike is not redirected. PROVISIONAL reading.
func _door_warden(attacker: BattleActor, target: BattleActor, action: CombatAction) -> BattleActor:
	if attacker == null or target == null or action == null or _door_holds.is_empty():
		return target
	if action.spell or action.kind != CombatAction.Kind.ATTACK:
		return target
	if not _foes_of(target).has(attacker):
		return target
	for warden: BattleActor in _friends_of(target):
		if warden != target and warden.is_alive() and str(_door_holds.get(String(warden.combat_id), "")) == String(target.combat_id):
			return warden
	return target


## Closes the door once it has taken its attack.
func _take_the_door(attacker: BattleActor, guarded: BattleActor, warden: BattleActor) -> void:
	_door_holds.erase(String(warden.combat_id))
	if _line_holders.erase(String(warden.combat_id)):
		# #606 part 2 Hold the Line: the Jawbrace's post, not a Ghorr's Signature. DRAFT line.
		_emit_event(&"line_taken", warden, attacker, {
			"move": String(EnemyIntentPlanner.MOVE_HOLD_THE_LINE), "guarded_id": String(guarded.combat_id),
			"message": "%s steps into the blow meant for %s. Steel rings on empty plate." % [
				warden.display_name, guarded.display_name,
			],
		})
		return
	_emit_event(&"signature_fired", warden, attacker, {
		"signature": String(AncestryKits.SIGNATURE_HOLD_THE_DOOR), "guarded_id": String(guarded.combat_id),
		"message": "%s takes the blow meant for %s." % [warden.display_name, guarded.display_name],
	})


## Another Face holds on `actor` this round: used, not yet ended by an attack or a cast, and
## not past the end of the round after the one it was worn in.
func _another_face_holds(actor: BattleActor) -> bool:
	if actor == null or not _another_face.has(String(actor.combat_id)):
		return false
	return round_number <= int(_another_face[String(actor.combat_id)])


## Another Face: a foe farther than one tile cannot target the Snarlin. `{}` when it may.
func _another_face_refusal(actor: BattleActor, target: BattleActor) -> Dictionary:
	if target == null or target == actor or not _another_face_holds(target) or not _foes_of(target).has(actor):
		return {}
	var reach := GridMetric.reach(AncestryKits.ANOTHER_FACE_RANGE)
	var here: Variant = _actor_cell(actor)
	var there: Variant = _actor_cell(target)
	if not (here is Vector2i and there is Vector2i):
		return {}
	var distance := GridMetric.distance(here as Vector2i, there as Vector2i)
	if distance <= reach:
		return {}
	return _blocked(
		&"another_face",
		"%s wears Another Face: only an enemy within %s can target them; %s is %d away." % [
			target.display_name, GridMetric.steps_text(reach), actor.display_name, distance,
		],
		{"type": &"another_face", "range": reach, "distance": distance},
	)


## Another Face ends when its wearer attacks or casts.
func _drop_another_face(actor: BattleActor, action: CombatAction) -> void:
	if actor == null or action == null or not _another_face.has(String(actor.combat_id)):
		return
	var attacks := action.spell or action.kind in [
		CombatAction.Kind.ATTACK, CombatAction.Kind.CAST, CombatAction.Kind.DEFINING_STRIKE,
	]
	if not attacks:
		return
	_another_face.erase(String(actor.combat_id))
	_emit_event(&"signature_ended", actor, null, {"signature": String(AncestryKits.SIGNATURE_ANOTHER_FACE)})


## Settle: no Imposition can be applied to a settled combatant. `{}` lets it land; otherwise
## the refusal is the apply call's outcome (`applied` false).
## Character build (owner 2026-12-21): Quiet Ears never takes Muted; Grim Resolve turns away
## the first Muted or Weighted each fight.
func _imposition_refused(target: BattleActor, imposition_id: String, source_id: StringName) -> Dictionary:
	if target == null:
		return {}
	var reason := ""
	var member := BuildEffects.member_of(target)
	if _settled.has(String(target.combat_id)):
		reason = "settled"
	elif BuildEffects.immune_to_imposition(member, imposition_id):
		reason = "quiet_ears"
	elif BuildEffects.grim_resolve_covers(member, imposition_id) \
			and not _build_spent.has(_build_key(GeneralPerks.GRIM_RESOLVE, target)):
		_build_spent[_build_key(GeneralPerks.GRIM_RESOLVE, target)] = true
		reason = "grim_resolve"
	if reason.is_empty():
		return {}
	var refused := {
		"applied": false, "refreshed": false, "reason": reason, "imposition_id": imposition_id,
	}
	_emit_event(&"imposition_refused", _actor_by_id(source_id), target, refused)
	return refused


func _build_key(perk_id: String, actor: BattleActor) -> String:
	return "%s:%s" % [perk_id, String(actor.combat_id)]


## Hard to Kill (owner 2026-12-21): unspent this fight for a party member who holds it.
func _hard_to_kill_ready(target: BattleActor) -> bool:
	return target != null and BuildEffects.hard_to_kill(BuildEffects.member_of(target)) \
		and not _build_spent.has(_build_key(GeneralPerks.HARD_TO_KILL, target))


## Company Brat (owner 2026-12-21): another living member of the attacker's side stands within
## one step of the target. Same reach as `allies_within`.
func _ally_beside_target(actor: BattleActor, target: BattleActor) -> bool:
	if actor == null or target == null or battlefield == null:
		return false
	var at: Variant = battlefield.cell_of(target)
	if not (at is Vector2i):
		return false
	for other: BattleActor in _friends_of(actor):
		if other == actor or other == target or other == null or not other.is_alive():
			continue
		var cell: Variant = battlefield.cell_of(other)
		if cell is Vector2i and GridMetric.distance(cell as Vector2i, at as Vector2i) <= GridMetric.radius(1):
			return true
	return false


## A spell's Breath cost as this caster pays it (Thin-Souled pays 1 less, never below 1).
func _breath_cost_for(actor: BattleActor, base_cost: int) -> int:
	return BuildEffects.spell_breath_cost(BuildEffects.member_of(actor), base_cost)


## Palm to Soil: a target within the radius of a warding friend (itself included) cannot be
## flanked.
func _flank_warded(target: BattleActor) -> bool:
	if target == null or _palm_wards.is_empty():
		return false
	var at: Variant = _actor_cell(target)
	if not (at is Vector2i):
		return false
	for holder: BattleActor in _friends_of(target):
		if holder == null or not holder.is_alive() or not _palm_wards.has(String(holder.combat_id)):
			continue
		var here: Variant = _actor_cell(holder)
		if here is Vector2i and GridMetric.distance(
			here as Vector2i, at as Vector2i
		) <= GridMetric.reach(AncestryKits.PALM_RADIUS):
			return true
	return false


## The Signature terms a resolution reads. Same call at forecast and commit, so both agree:
## Greed for Truth's to-hit, a readied Nole's Tense, and a Shelved Year for an overreach.
func _add_signature_terms(context: Dictionary, actor: BattleActor, target: BattleActor) -> void:
	var key := String(actor.combat_id)
	if str(_greed_marks.get(key, "")) == String(target.combat_id):
		context["signature_modifiers"] = [{
			"id": "greed_for_truth", "label": "Greed for Truth",
			"percentage_points": AncestryKits.GREED_TO_HIT,
		}]
	if str(_signature_ready.get(key, "")) == String(AncestryKits.SIGNATURE_NOLES_TENSE):
		context["reroll_failure"] = true
	if _fading_ready(actor):
		context["fading_year"] = true
	if _scar_ready(actor):
		context["overreach_discount"] = AncestryKits.overreach_discount(actor)


## Ghorr's Scar-Banked: the first overreach each battle costs less Soul.
func _scar_ready(actor: BattleActor) -> bool:
	if actor == null or not _pays_soul(actor) or _scar_spent.has(String(actor.combat_id)):
		return false
	return AncestryKits.overreach_discount(actor) > 0.0


## Vaerin's The Fading: once a battle, a Shelved Year pays an overreach in place of Soul.
func _fading_ready(actor: BattleActor) -> bool:
	if actor == null or actor.source_member == null or not _pays_soul(actor):
		return false
	if _fading_spent.has(String(actor.combat_id)):
		return false
	return AncestryKits.year_cap(actor.source_member) > 0 and actor.source_member.shelved_years > 0


## After an attack or working commits: spends a Nole's Tense that rolled again, a Greed for
## Truth mark the attack used, and the Shelved Year that paid an overreach. Returns the words
## the log line adds ("" when none applied).
func _settle_signature_rolls(actor: BattleActor, pending_hits: Array[Dictionary]) -> String:
	var key := String(actor.combat_id)
	var notes := PackedStringArray()
	var reroll: Dictionary = {}
	var year_paid := false
	var scar_paid := false
	for pending: Dictionary in pending_hits:
		var resolved: Dictionary = pending["resolution"]
		if reroll.is_empty():
			reroll = (resolved.get("rerolled", {}) as Dictionary).duplicate(true)
		year_paid = year_paid or bool(resolved.get("fading_year", false))
		scar_paid = scar_paid or bool(resolved.get("overreach_discounted", false))
		if str(_greed_marks.get(key, "")) == String((pending["target"] as BattleActor).combat_id):
			_greed_marks.erase(key)
	if not reroll.is_empty() and str(_signature_ready.get(key, "")) == String(AncestryKits.SIGNATURE_NOLES_TENSE):
		_signature_ready.erase(key)
		_signature_used[key] = String(AncestryKits.SIGNATURE_NOLES_TENSE)
		var fired := {"signature": String(AncestryKits.SIGNATURE_NOLES_TENSE), "rerolled": reroll}
		_emit_event(&"signature_fired", actor, null, fired)
		notes.append("Nole's Tense: the failed %s roll is rolled again (%d, then %d)." % [
			str(reroll.get("roll", "")), int(reroll.get("first", 0)), int(reroll.get("second", 0)),
		])
	if year_paid and _fading_ready(actor):
		_fading_spent[key] = true
		actor.source_member.shelved_years = maxi(actor.source_member.shelved_years - 1, 0)
		_emit_event(&"shelved_year_spent", actor, null, {"years": actor.source_member.shelved_years})
		notes.append("A Shelved Year pays the overreach; %d %s left." % [
			actor.source_member.shelved_years, "remains" if actor.source_member.shelved_years == 1 else "remain",
		])
	if scar_paid and _scar_ready(actor):
		_scar_spent[key] = true
		_emit_event(&"scar_banked_spent", actor, null, {"discount": AncestryKits.overreach_discount(actor)})
		notes.append("Scar-Banked: the first overreach costs %d%% less Soul." % roundi(AncestryKits.overreach_discount(actor) * 100.0))
	return " ".join(notes)


## Ash-Bound's Cinder-Ink: a readied holder keeps what a foe's effect would strip (`what`:
## "guard", "aftertone", "tempo") and pays 10% of maximum HP. It does not fire when the payment
## would leave the holder at 0.
func _cinder_ink_keeps(holder: BattleActor, source: BattleActor, what: String) -> bool:
	if holder == null or source == null or not _foes_of(holder).has(source):
		return false
	var key := String(holder.combat_id)
	if str(_signature_ready.get(key, "")) != String(AncestryKits.SIGNATURE_CINDER_INK):
		return false
	var cost := AncestryKits.signature_hp_cost(holder)
	if holder.hp <= cost:
		return false
	holder.hp -= cost
	_signature_ready.erase(key)
	_signature_used[key] = String(AncestryKits.SIGNATURE_CINDER_INK)
	_emit_event(&"signature_fired", holder, source, {
		"signature": String(AncestryKits.SIGNATURE_CINDER_INK), "kept": what, "hp_paid": cost,
		"message": "%s's Cinder-Ink holds: the %s stays, for %d HP." % [holder.display_name, what.capitalize().to_lower(), cost],
	})
	return true


## Snarlin's The Shape That Survives: true while this combatant's first Injury of the battle is
## still to be negated.
func _shape_ready(actor: BattleActor) -> bool:
	return actor != null and AncestryKits.negates_first_injury(actor) and not _shape_spent.has(String(actor.combat_id))


## Orthos's Steady Pulse: a foe's effect cannot lower the holder's Tempo.
func _steady_pulse_holds(holder: BattleActor, source: BattleActor) -> bool:
	if holder == null or source == null or not _foes_of(holder).has(source):
		return false
	if not AncestryKits.holds_tempo(holder):
		return false
	_emit_event(&"tempo_held", holder, source, {"pattern": "steady_pulse"})
	return true


## The Signature state presentation reads for one combatant.
func signature_state(actor: BattleActor) -> Dictionary:
	if actor == null:
		return {}
	var key := String(actor.combat_id)
	return {
		"signature": String(AncestryKits.signature_of(actor.source_member)),
		"used": _signature_used.has(key),
		"readied": str(_signature_ready.get(key, "")),
		"settled": _settled.has(key),
		"warding": _palm_wards.has(key),
		"greed_target": str(_greed_marks.get(key, "")),
		"year_spent": _fading_spent.has(key),
		"door_for": str(_door_holds.get(key, "")),
		"another_face": _another_face_holds(actor),
		"face_until": int(_another_face.get(key, 0)),
		"scar_spent": _scar_spent.has(key),
		"shape_spent": _shape_spent.has(key),
	}


func _game_state() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null("GameState")


func _soul_meter() -> float:
	var game_state := _game_state()
	return float(game_state.get("soul_meter")) if game_state != null else 0.0


func _set_soul_meter(value: float, cause: String) -> void:
	var game_state := _game_state()
	if game_state != null:
		game_state.call("set_soul_meter_with_cause", value, cause)


func _resolve_attack(
	actor: BattleActor,
	target: BattleActor,
	action: CombatAction,
	resolution_context: Dictionary = {},
) -> Dictionary:
	var total_damage := 0
	var positional_results: Array[Dictionary] = []
	var committed_resolution: Dictionary = {}
	var hit_targets := battlefield.targets_for(actor, target, action.aoe_shape)
	var pending_hits: Array[Dictionary] = []
	for hit_target: BattleActor in hit_targets:
		var terms := _positional_terms(actor, hit_target)
		var positional_context: Dictionary = terms["positional_context"]
		var resolved := _resolved_attack(actor, hit_target, action, resolution_context)
		if not bool(resolved.get("allowed", false)):
			return resolved
		pending_hits.append({
			"target": hit_target,
			"terms": terms,
			"positional_context": positional_context,
			"resolution": resolved,
		})
	# Resolve every target against the same pre-action resource/tile state. Applying afterward
	# keeps one Breath/Soul/tile cost idempotent while each target receives its own HP write.
	for pending: Dictionary in pending_hits:
		var hit_target := pending["target"] as BattleActor
		var terms: Dictionary = pending["terms"]
		var positional_context: Dictionary = pending["positional_context"]
		var resolved: Dictionary = pending["resolution"]
		# #215 promotes Resolution tile writes for CAST, and an authored spell card is a cast.
		# Mundane attacks keep their ratified non-mutating tile behavior; widening elemental
		# residue to every attack is out of scope.
		_apply_resolution_writes(
			actor,
			hit_target,
			resolved,
			action.kind == CombatAction.Kind.CAST or action.spell,
			_kill_cause_for(action),
		)
		if bool(resolved.get("fizzled", false)):
			_class_resource_of(actor).on_fizzle(resolved)
		if bool(resolved.get("guard_spent", false)):
			hit_target.guarding = false
		committed_resolution = resolved
		var damage := int(resolved.get("damage", 0))
		total_damage += damage
		if not positional_context.is_empty():
			var modifiers := Resolution.positional_modifiers(
				int(positional_context["height_advantage_steps"]),
				StringName(positional_context["facing"]["id"]),
			)
			positional_results.append({
				"target_id": String(hit_target.combat_id),
				"facing": modifiers["facing"],
				"height_advantage_steps": modifiers["height_advantage_steps"],
				"hit_bonus": modifiers["hit_bonus"],
				"line_of_sight": (
					battlefield.line_of_sight(actor, hit_target)
					if action.target_profile == &"ranged" else _allowed()
				),
				"cover_bonus": int(terms["cover_bonus"]),
				"flank_bonus": int(terms["flank_bonus"]),
			})
	var message := _attack_message(actor, target, action, committed_resolution, total_damage)
	var signature_note := _settle_signature_rolls(actor, pending_hits)
	if not signature_note.is_empty():
		message = "%s %s" % [message, signature_note]
	return {
		"damage": total_damage,
		"resolution": committed_resolution,
		"positioning": positional_results,
		"message": message,
	}


## #606 (owner 2026-12-21, "grim and specific"): the log lines of the enemy special moves (part 2
## adds Grave Grip and Gore Charge; their after-effects append to these lines), short and
## bleak, naming the body part. DRAFT until the owner approves the wording. "" for any other action.
func _grim_attack_message(
	actor: BattleActor, target: BattleActor, action: CombatAction, resolution: Dictionary, damage: int
) -> String:
	var missed := (
		int(resolution.get("hit_roll", 0)) > 0 and not bool(resolution.get("hit", true))
		and not bool(resolution.get("fizzled", false))
	)
	var critical := bool(resolution.get("critical", false))
	match EnemyIntentPlanner.move_of(action):
		EnemyIntentPlanner.MOVE_HAMSTRING_LUNGE:
			if missed:
				return "%s lunges for %s's leg and snaps on air." % [actor.display_name, target.display_name]
			if critical:
				return "%s lunges and tears %s's leg open: critical, %d damage." % [
					actor.display_name, target.display_name, damage,
				]
			return "%s lunges and tears into %s's leg: %d damage." % [actor.display_name, target.display_name, damage]
		EnemyIntentPlanner.MOVE_SNATCH:
			if missed:
				return "%s grabs at %s's pack and comes away empty." % [actor.display_name, target.display_name]
			return "%s claws at %s and finds nothing worth taking: %d damage." % [
				actor.display_name, target.display_name, damage,
			]
		EnemyIntentPlanner.MOVE_GRAVE_GRIP:
			if missed:
				return "%s claws at %s's ankle and comes up with mud." % [actor.display_name, target.display_name]
			if critical:
				return "%s wrenches %s's ankle down into the mud: critical, %d damage." % [
					actor.display_name, target.display_name, damage,
				]
			return "%s's hand closes on %s's ankle from the mud: %d damage." % [
				actor.display_name, target.display_name, damage,
			]
		EnemyIntentPlanner.MOVE_GORE_CHARGE:
			if missed:
				return "%s thunders past %s and ploughs into the mud." % [actor.display_name, target.display_name]
			if critical:
				return "%s's tusks open %s's side: critical, %d damage." % [
					actor.display_name, target.display_name, damage,
				]
			return "%s gores %s in the gut: %d damage." % [actor.display_name, target.display_name, damage]
	return ""


## The log line for a committed attack. Owner 2026-11-02 (item 33): a rolled miss reads as a
## dodge and a critical says so; every other line is the historical wording.
func _attack_message(
	actor: BattleActor, target: BattleActor, action: CombatAction, resolution: Dictionary, damage: int
) -> String:
	var rolled := int(resolution.get("hit_roll", 0)) > 0
	var grim := _grim_attack_message(actor, target, action, resolution, damage)
	if not grim.is_empty():
		return grim
	if rolled and not bool(resolution.get("hit", true)) and not bool(resolution.get("fizzled", false)):
		return "%s uses %s; %s dodges." % [actor.display_name, action.display_name, target.display_name]
	if bool(resolution.get("critical", false)):
		return "%s uses %s: critical hit for %d damage." % [actor.display_name, action.display_name, damage]
	return "%s uses %s for %d damage." % [actor.display_name, action.display_name, damage]


## Calling and measures S3 (F3c §4.1): the Kit's ARMS skill for a weapon attack, as
## `{"arms_percent", "arms_label"}`; {} for a unit without one (enemies, authored companions,
## a member whose attributes were never set), which therefore hits as every fight did before.
## `service` is the controller's SkillCheckService; the static legacy path finds the autoload
## through the tree, and with none (a `--script` harness) the term is left out.
static func arms_terms(actor: BattleActor, service: SkillCheckService = null) -> Dictionary:
	var member := actor.source_member if actor != null else null
	if member == null or member.kit_weapon_skill.is_empty() or member.attributes.is_empty():
		return {}
	if service == null:
		var main_loop := Engine.get_main_loop()
		if main_loop is SceneTree:
			service = (main_loop as SceneTree).root.get_node_or_null("SkillCheck") as SkillCheckService
	if service == null:
		return {}
	var percent := service.preview(member.kit_weapon_skill, member)
	return {
		"arms_percent": percent,
		"arms_label": "%s %d%%" % [DramgidSchema.skill_label(member.kit_weapon_skill), roundi(percent)],
	}


## Owner item 51 (e), 2026-12-06: Decorum's Consonance scales spell power. A spell from a member
## with measures deals +CONSONANCE_PER_POINT damage per Decorum point above
## CONSONANCE_BASELINE (PROVISIONAL); none below it. Enemies and authored companions, who carry
## no member measures, cast as before.
const CONSONANCE_BASELINE := 3
const CONSONANCE_PER_POINT := 1


static func consonance_bonus(actor: BattleActor) -> int:
	var member := actor.source_member if actor != null else null
	if member == null or member.attributes.is_empty():
		return 0
	return maxi(actor.attribute_value(&"decorum") - CONSONANCE_BASELINE, 0) * CONSONANCE_PER_POINT


## #209 forecast parity: the same Resolution context an actual strike will use — same
## power arithmetic, same tile/weather/facing terms — minus the to-hit roll (a forecast
## shows the on-hit number). Region D's only calculator is Resolution.resolve(); feeding
## it this context keeps forecast == resolution by construction.
func forecast_context(
	actor: BattleActor, target: BattleActor, action: CombatAction, options: Dictionary = {}
) -> Dictionary:
	if actor == null or target == null or action == null:
		return {}
	var terms := _positional_terms(actor, target)
	var positional_context: Dictionary = terms["positional_context"]
	var flank_bonus := int(terms["flank_bonus"])
	var cover_bonus := int(terms["cover_bonus"])
	if action.effect_id == EFFECT_OPEN_SEAM and _bite_applies(actor, target):
		# Blindside Bite: a Blinded target is treated as flanked whatever its true facing.
		if positional_context.is_empty():
			flank_bonus = rules.flank_power_bonus if rules != null else flank_bonus
		else:
			positional_context = positional_context.duplicate(true)
			positional_context["facing"] = {"id": &"side"}
	var line_of_sight := (
		battlefield.line_of_sight(actor, target)
		if action.target_profile == &"ranged" else _allowed()
	)
	var cast_ability: AbilityDefinition = (
		_cast_ability(actor, options) if action.kind == CombatAction.Kind.CAST else null
	)
	var element_id := cast_ability.element_id if cast_ability != null else action.element_id
	if String(element_id).is_empty():
		element_id = _UNAUTHORED_ELEMENT_ID
	var power := cast_ability.power if cast_ability != null else (
		actor.effective_attack()
		+ action.power_bonus
		+ flank_bonus
		+ int(actor.balance_effects.get("damage_bonus", 0))
	)
	if cast_ability == null and action.spell:
		# An authored spell card carries the card's flat creature power, like a loadout ability.
		power = action.power_bonus
	if options.has("power_override"):
		# A delayed release (Crown of Embers) resolves the card's authored power at fire time.
		power = int(options["power_override"])
	var ability_id := "attack"
	var battle_id := ""
	if cast_ability != null:
		ability_id = cast_ability.id
		battle_id = String(_encounter_id)
	elif action.kind == CombatAction.Kind.DEFINING_STRIKE:
		ability_id = str(options.get("ability_id", action.id))
		battle_id = str(options.get("battle_id", _encounter_id))
	elif action.spell or not action.effect_id.is_empty():
		# Authored cards key their deterministic rolls on their own id; plain attacks keep the
		# frozen legacy key so existing self-play rolls do not reshuffle.
		ability_id = String(action.id)
		battle_id = String(_encounter_id)
	var resolution_seed := int(options.get("seed", _sequence))
	var ability_context := {
		# Plain attacks retain the pre-#215 deterministic roll key. Casts use the selected
		# AbilityDefinition id so forecast and commit identify the same authored working.
		"id": ability_id,
		"element_id": element_id,
		"elements": cast_ability.elements.duplicate() if cast_ability != null else [element_id],
		"magnitude": cast_ability.magnitude if cast_ability != null else action.magnitude,
		"power": power,
	}
	if cast_ability != null:
		ability_context["is_spell"] = true
		ability_context["breath_cost"] = _breath_cost_for(actor, cast_ability.breath_cost)
	elif action.spell:
		ability_context["is_spell"] = true
		ability_context["breath_cost"] = _breath_cost_for(actor, action.breath_cost)
	if action.no_damage:
		ability_context["no_damage"] = true
	if not ability_context.has("is_spell") and String(action.element_id).is_empty():
		# Owner item 74 (a): a weapon attack ignores tile charge; see `Resolution.resolve`.
		ability_context["mundane"] = true
	# A weapon attack is the branch whose power is the actor's attack: no spell, no cast.
	var weapon_terms := arms_terms(actor, skill_check_service) if not ability_context.has("is_spell") else {}
	# Character build (owner 2026-12-21): Heavy Hand and Company Brat add flat damage to a landed
	# weapon hit. Resolution adds it after scaling, beside Debt of Arms.
	if not ability_context.has("is_spell") and not action.no_damage:
		var member := BuildEffects.member_of(actor)
		var trait_damage := BuildEffects.weapon_damage_bonus(member, _ally_beside_target(actor, target))
		if trait_damage > 0:
			ability_context["trait_damage"] = trait_damage
	if ability_context.has("is_spell"):
		var consonance := consonance_bonus(actor)
		if consonance > 0:
			ability_context["consonance_bonus"] = consonance
	var target_height := 0
	var target_position: Dictionary = battlefield.describe_position(battlefield.position_of(target))
	if target_position.has("elevation"):
		target_height = int(target_position["elevation"])
	var context := {
		# Legacy calculate_damage() passed a wrapper with no top-level battle_id to
		# Resolution.resolve_action(), so plain attacks hashed the empty-string fallback.
		# That key is deliberately frozen for legacy roll parity: changing it reshuffles
		# every Gate T-1 self-play roll.
		# Casts and Defining Strikes retain their authored encounter identity.
		"battle_id": battle_id,
		"tick": resolution_seed,
		"seed": resolution_seed,
		"fight_seed": fight_seed,
		"unit": {
			"id": String(actor.combat_id),
			"harmony": actor.attribute_value(&"harmony"),
			"attack_scale": actor.attack_scale,
			"alacrity": actor.attribute_value(&"alacrity"),
			"breath": actor.breath,
			"aftertones": actor.aftertones.duplicate(true),
			"tempo": actor.tempo,
			"concealed": concealed_until_round >= round_number and actor.side == concealed_side,
			"last_cast_element": actor.last_cast_element,
			"hit": bool(actor.defining_effects.get("hit", false)),
		}.merged(weapon_terms),
		"ability": ability_context,
		"target": {
			"id": String(target.combat_id),
			"hp": target.hp,
			"element_id": target.element_id,
			"alacrity": target.attribute_value(&"alacrity"),
			"aftertones": target.aftertones.duplicate(true),
			"tempo": target.tempo,
			"height": target_height,
			"attunements": {},
		},
		"source_tile": positional_context.get("source_tile", {}),
		"target_tile": positional_context.get("target_tile", {}),
		"weather": positional_context.get("weather", weather.to_dict()),
		"facing": positional_context.get("facing", {}),
		"height_advantage_steps": int(positional_context.get("height_advantage_steps", 0)),
		"hush_tax": (positional_context.get("hush_tax", {}) as Dictionary).duplicate(),
		# Owner item 63 (a), 2026-12-11: a no-damage card on its own side (Friendly Veil) lands
		# without a roll; an ally cannot dodge help.
		"to_hit_enabled": (
			not positional_context.is_empty()
			and not (action.no_damage and actor.side == target.side)
		),
		# Only the player's side spends the Gauge; a class-kit enemy has none, so it cannot
		# overreach past its Breath.
		"soul_meter": _soul_meter() if _pays_soul(actor) else 0.0,
		"fizzle": _fizzle_context(
			actor, options, ability_context["elements"] if ability_context.has("is_spell") else []
		),
		"caster_context": (options.get("caster_context", {}) as Dictionary).duplicate(true),
		"positioning": {
			"line_of_sight": line_of_sight,
			"cover_bonus": cover_bonus,
			"flank_bonus": flank_bonus,
			"facing": positional_context.get("facing", {}),
			"height_advantage_steps": int(
				positional_context.get("height_advantage_steps", 0)
			),
		},
	}
	if options.has("weakness_id"):
		context["weakness_id"] = options["weakness_id"]
		context["weakness"] = (options.get("weakness", {}) as Dictionary).duplicate(true)
	if action.effect_payload.has("armor_bypass"):
		context["defense_bypass"] = int(action.effect_payload.get("armor_bypass", 0))
	# #223: the class resource's ONLY channel into resolution. Same call at forecast and commit,
	# so whatever it overrides is seen identically by both — no second calculator.
	var overrides: Dictionary = _class_resource_of(actor).on_cast_forecast(context.duplicate(true))
	if not overrides.is_empty():
		# Seam v2: key-level merge, so `{"unit": {"attack_scale": 1.25}}` keeps unit.id/edge/breath
		# and `{"fizzle": {"mastery": true}}` keeps fizzle.patron/pitch. A shallow merge replaced
		# the whole sub-dict (found by the B1–B5 review).
		deep_merge(context, overrides)
	# #285 slice 4: an ally's resource may add to this actor's cast (Debt of Arms' paid bonus).
	# Same call at forecast and commit, like the owner's own channel above.
	if allies.has(actor) or enemies.has(actor):
		for other: BattleActor in _friends_of(actor):
			if other == actor:
				continue
			var ally_overrides := _class_resource_of(other).on_ally_cast_forecast(actor.combat_id, context.duplicate(true))
			if not ally_overrides.is_empty():
				deep_merge(context, ally_overrides)
	# Seam v2 channel: ONE top-level `reveal` key. Dayspring (unit.reveal, A5) and ClassResource
	# reveal overrides both land here so Resolution and the panel read one shape.
	context["reveal"] = _is_revealed(actor) or _is_exposed_now(target) or bool(context.get("reveal", false))
	var resolved_positioning: Dictionary = context.get("positioning", {}) as Dictionary
	if bool(context["reveal"]):
		resolved_positioning["cover_bonus"] = 0
	context["positioning"] = resolved_positioning
	context["visibility"] = visibility_context(actor, target, action)
	var aim_location := StringName(str(options.get("aim_location", "")))
	var injury_modifiers: Array[Dictionary] = []
	if action.kind == CombatAction.Kind.ATTACK and not action.spell:
		injury_modifiers.append_array(CombatInjury.attack_accuracy_modifiers(actor))
	if action.requires_voice:
		injury_modifiers.append_array(CombatInjury.vocal_accuracy_modifiers(actor))
	# Sight-dependent shots: the physical-visibility applicability, or any called shot.
	var sight_dependent := (
		action.kind == CombatAction.Kind.ATTACK and not action.spell
		and (action.target_profile == &"ranged" or not aim_location.is_empty())
	)
	if sight_dependent:
		injury_modifiers.append_array(CombatInjury.sight_accuracy_modifiers(actor))
	if not injury_modifiers.is_empty():
		context["attacker_injury_modifiers"] = injury_modifiers
	# S4: the Thamshaper's footing, signed so a foe attacking up at one pays it too.
	if bool(context.get("to_hit_enabled", false)) and battlefield.has_method("elevation_delta"):
		var footing := DisciplineProfile.footing_modifiers(
			actor, target, -int(battlefield.call("elevation_delta", actor, target)))
		if not footing.is_empty():
			context["discipline_accuracy_modifiers"] = footing
	if not aim_location.is_empty():
		context["aim"] = _query_aim(actor, target, action, aim_location)
		if bool(context["aim"].get("allowed", false)) and context["aim"].has("injury"):
			context["injury"] = (context["aim"]["injury"] as Dictionary).duplicate(true)
	if target.guarding and action.effect_id != EFFECT_UNSEAT:
		context["target_guarded"] = true
	_add_signature_terms(context, actor, target)
	return context


## Recursive key-wise merge: nested Dictionaries merge, everything else overwrites. Mutates
## `base`. Used for `on_cast_forecast` overrides at forecast AND commit (same function, same
## input, same result).
static func deep_merge(base: Dictionary, overrides: Dictionary) -> void:
	for key: Variant in overrides:
		var incoming: Variant = overrides[key]
		if incoming is Dictionary and base.get(key) is Dictionary:
			deep_merge(base[key] as Dictionary, incoming as Dictionary)
		else:
			base[key] = incoming.duplicate(true) if incoming is Dictionary or incoming is Array else incoming


## User-facing forecast: gate first (including ranged LOS), then run the same pure context and
## post-mitigation damage pipeline submit_action() uses. Refusals are returned unchanged so the
## blocked_by taxonomy is identical at forecast and commit.
func forecast_action(
	action: CombatAction, target: BattleActor = null, options: Dictionary = {}
) -> Dictionary:
	var gate := query_action(action, target, options)
	if not bool(gate.get("allowed", false)):
		return gate
	if not action.class_resource_action.is_empty():
		var description := action.description
		var commander := active_actor()
		if commander != null and commander.class_resource != null:
			# Calling and measures S1: the authored text names the B11 number; say what this
			# actor's patron measure makes of it.
			var note := commander.class_resource.command_note(action.class_resource_action)
			if not note.is_empty():
				description = "%s %s" % [description, note]
		return _allowed({
			"action_id": action.id, "class_command": true,
			"ap_cost": action.ap_cost, "ct_cost": action.ct_cost, "soul_cost": action.soul_cost,
			"damage": 0, "description": description,
		})
	var actor := active_actor()
	if gate.has("object"):
		return _allowed({
			"action_id": action.id, "object": (gate["object"] as Dictionary).duplicate(true),
			"ap_cost": action.ap_cost, "ct_cost": action.ct_cost,
			"breath_cost": _breath_cost_for(actor, action.breath_cost),
			"damage": 0, "resolution": gate.get("resolution", {}),
			"fizzle_percent": float((gate.get("resolution", {}) as Dictionary).get("fizzle_percent", 0.0)),
			"description": action.description,
		})
	if action.kind == CombatAction.Kind.MOVE:
		return _allowed({
			"action_id": action.id,
			"ap_cost": int(gate.get("ap_cost", action.ap_cost)),
			"ct_cost": int(gate.get("ct_cost", action.ct_cost)),
			"path": (gate.get("path", []) as Array).duplicate(),
			"destination": _move_destination(action, options),
		})
	if action.targets_cells():
		var cell_resolution: Dictionary = gate.get("resolution", {})
		return _allowed({
			"action_id": action.id,
			"cell_working": true,
			"effect_id": action.effect_id,
			"ap_cost": action.ap_cost,
			"ct_cost": action.ct_cost,
			"damage": 0,
			"cells": FireField.cells_to_data(gate.get("cells", [] as Array[Vector2i])),
			"fizzle_percent": float(cell_resolution.get("fizzle_percent", 0.0)),
			"breath_cost": _breath_cost_for(actor, action.breath_cost),
			"soul_cost": _forecast_soul_cost(gate.get("context", {})),
			"soul_on_fizzle": _forecast_soul_on_fizzle(gate.get("context", {}), cell_resolution),
			"description": action.description,
			"resolution": cell_resolution,
			"context": gate.get("context", {}),
		})
	if action.spell and action.kind == CombatAction.Kind.ATTACK:
		var card_resolution: Dictionary = gate["resolution"]
		return _allowed({
			"action_id": action.id,
			"ap_cost": action.ap_cost,
			"damage": int(card_resolution.get("damage", 0)),
			"damage_on_hit": _forecast_damage_on_hit(gate["context"], target),
			"fizzle_percent": float(card_resolution.get("fizzle_percent", 0.0)),
			"fizzle_tone_relief": float(card_resolution.get("fizzle_tone_relief", 0.0)),
			"hush_fizzle_tax": float(card_resolution.get("hush_fizzle_tax", 0.0)),
			"fizzle_resonance": float(card_resolution.get("fizzle_resonance", 0.0)),
			"breath_cost": _breath_cost_for(actor, action.breath_cost),
			"soul_cost": _forecast_soul_cost(gate["context"]),
			"soul_on_fizzle": _forecast_soul_on_fizzle(gate["context"], card_resolution),
			"resolution": card_resolution,
			"context": gate["context"],
			"positioning": (gate["context"].get("positioning", {}) as Dictionary).duplicate(true),
			"description": action.description,
		})
	if action.kind == CombatAction.Kind.CAST:
		var cast_resolution: Dictionary = gate["resolution"]
		return _allowed({
			"action_id": action.id,
			"ability_id": gate["ability_id"],
			"ap_cost": action.ap_cost,
			"damage": int(cast_resolution.get("damage", 0)),
			"damage_on_hit": _forecast_damage_on_hit(gate["context"], target),
			"fizzle_percent": float(cast_resolution.get("fizzle_percent", 0.0)),
			"fizzle_tone_relief": float(cast_resolution.get("fizzle_tone_relief", 0.0)),
			"hush_fizzle_tax": float(cast_resolution.get("hush_fizzle_tax", 0.0)),
			"fizzle_resonance": float(cast_resolution.get("fizzle_resonance", 0.0)),
			"breath_cost": int(gate.get("breath_cost", 0)),
			"soul_cost": _forecast_soul_cost(gate["context"]),
			"soul_on_fizzle": _forecast_soul_on_fizzle(gate["context"], cast_resolution),
			"resolution": cast_resolution,
			"context": gate["context"],
			"positioning": (gate["context"].get("positioning", {}) as Dictionary).duplicate(true),
		})
	if not action.ancestry_signature.is_empty() and action.kind == CombatAction.Kind.PASS:
		# A Signature deals no damage (item 53 budget). The forecast prices it as the commit
		# does and previews its effect from the same reader `_apply_signature` uses.
		var priced_signature := _priced_signature_action(actor, action)
		return _allowed({
			"action_id": action.id,
			"ap_cost": priced_signature.ap_cost,
			"ct_cost": priced_signature.ct_cost,
			"damage": 0,
			"description": action.description,
			"signature_effect": _signature_preview(actor, target, action),
		})
	# #606 part 2: a blow a held line (or a held door) will take is forecast where it lands, as the
	# commit resolves it: on the warden, as a plain blow. The aim's price is still paid.
	var hit_target := target
	var hit_options := options
	var redirect := {}
	var warden := _door_warden(actor, target, action)
	if warden != target:
		hit_target = warden
		hit_options = options.duplicate(true)
		hit_options.erase("aim_location")
		redirect = {
			"redirected_from": String(target.combat_id), "redirected_to": String(warden.combat_id),
			"redirected_name": warden.display_name,
			"redirected_by": "Hold the Line" if _line_holders.has(String(warden.combat_id)) else "Hold the Door",
		}
	var context := forecast_context(actor, hit_target, action, hit_options)
	var resolution := _finalize_resolution_damage(
		Resolution.resolve(context), hit_target,
		int((context.get("positioning", {}) as Dictionary).get("cover_bonus", 0)),
		int(context.get("defense_bypass", 0)),
		bool(context.get("target_guarded", false)),
	)
	var damage := int(resolution.get("damage", 0))
	var priced_action := CalledShot.priced_action(action, StringName(str(options.get("aim_location", ""))))
	var forecast := {
		"action_id": action.id,
		"ap_cost": priced_action.ap_cost,
		"ct_cost": priced_action.ct_cost,
		"aim_location": str(hit_options.get("aim_location", "")),
		"damage": damage,
		"resolution": resolution,
		"context": context,
		"damage_on_hit": _forecast_damage_on_hit(context, hit_target),
		"positioning": (context.get("positioning", {}) as Dictionary).duplicate(true),
		"injury_forecast": _injury_forecast(resolution, _forecast_damage_on_hit(context, hit_target)),
	}
	forecast.merge(redirect, true)
	return _allowed(forecast)


## The Soul a cast spends whatever it rolls: its overreach past Breath. The gate's own number
## includes the rolled failure cost, so showing that one gave the fizzle away.
func _forecast_soul_cost(context: Dictionary) -> float:
	if context.is_empty():
		return 0.0
	for write: Dictionary in Resolution.preview_on_hit(context).get("writes", []):
		if StringName(str(write.get("kind", ""))) == &"soul_meter":
			return -float(write.get("delta", 0.0))
	return 0.0


## The further Soul at stake if the cast fizzles; read from the chance, never from the roll.
func _forecast_soul_on_fizzle(context: Dictionary, resolution: Dictionary) -> int:
	if float(resolution.get("fizzle_percent", 0.0)) <= 0.0 or bool(context.get("second_casting", false)):
		return 0
	var elements: Dictionary = resolution.get("element_relationship", {})
	return ElementMatrix.soul_on_failure(
		elements.get("attack_element", ""), elements.get("defend_element", "")
	)


## The three chances a forecast must label separately: to hit, to injure ON hit, overall.
## Purely presentational; never reads the rolled result.
func _injury_forecast(resolution: Dictionary, damage_on_hit: int) -> Dictionary:
	if not resolution.has("injury"):
		return {}
	var injury: Dictionary = resolution["injury"]
	var chances: Dictionary = resolution.get("injury_chance", {})
	var negated := bool(injury.get("negated", false))
	var eligible := damage_on_hit >= int(injury.get("min_damage", 1)) and not negated
	var serious: Dictionary = injury.get("serious", {})
	var serious_eligible := (
		eligible and not serious.is_empty()
		and damage_on_hit >= int(serious.get("min_damage", 2147483647))
	)
	return {
		"id": str(serious.get("id", "")) if serious_eligible else str(injury.get("id", "")),
		"location_id": str(injury.get("location_id", "")),
		"severity": CombatInjury.PERSISTENT_SEVERITY if serious_eligible else str(injury.get("severity", "minor")),
		"hit_chance": int(chances.get("hit", 0)),
		"chance_on_hit": int(chances.get("on_hit", 0)) if eligible else 0,
		"overall_chance": int(chances.get("overall", 0)) if eligible else 0,
		"eligible": eligible, "min_damage": int(injury.get("min_damage", 1)),
		"serious_eligible": serious_eligible,
		"serious_min_damage": int(serious.get("min_damage", 0)) if not serious.is_empty() else 0,
		"negated": negated, "negated_by": "The Shape That Survives" if negated else "",
	}


func _forecast_damage_on_hit(context: Dictionary, target: BattleActor) -> int:
	var preview := _finalize_resolution_damage(
		Resolution.preview_on_hit(context), target,
		int((context.get("positioning", {}) as Dictionary).get("cover_bonus", 0)),
		int(context.get("defense_bypass", 0)),
		bool(context.get("target_guarded", false)),
	)
	return int(preview.get("damage", 0))


func forecast_defining_strike(target: BattleActor, weakness_id: StringName) -> Dictionary:
	var actor := active_actor()
	var action := action_by_id(&"definition")
	var gate := query_action(action, target, {"weakness_id": weakness_id})
	if not bool(gate.get("allowed", false)):
		return gate
	var weakness: Dictionary = gate.get("weakness", {})
	var resolution_options := {
		"weakness_id": weakness_id,
		"weakness": weakness.duplicate(true),
		"seed": _sequence,
		"ability_id": String(action.id),
		"battle_id": String(_encounter_id),
	}
	var context := forecast_context(actor, target, action, resolution_options)
	var terms := _positional_terms(actor, target)
	var resolution := _finalize_resolution_damage(
		Resolution.resolve(context), target, int(terms["cover_bonus"]), 0,
		bool(context.get("target_guarded", false)),
	)
	if not bool(resolution.get("allowed", false)):
		return resolution
	return _allowed({
		"action_id": action.id,
		"weakness_id": weakness_id,
		"weakness_name": str(weakness.get("display_name", weakness_id)),
		"damage": int(resolution.get("damage", 0)),
		"damage_on_hit": _forecast_damage_on_hit(context, target),
		"ap_cost": action.ap_cost,
		"chance": skill_check_service.preview(
			str(weakness.get("check_skill", "recall")),
			actor.source_member,
			float(weakness.get("check_modifier", 0.0)),
		),
		"effect_id": StringName(weakness.get("effect_id", "")),
		"effect_parameters": (weakness.get("effect_parameters", {}) as Dictionary).duplicate(true),
		"resolution": resolution,
	})


## The ONE source of positional damage terms. _resolve_attack, forecast_context
## and forecast_action must all draw from here: when forecast_action fetched its
## own flank_bonus without the positional-context guard, forecast and committed
## damage diverged for side/back facing on grid battles (Wave P gate finding).
## Grid battles pay flanking through the ratified facing MULTIPLIERS inside the
## positional context (x1.10 side / x1.25 back); the flat flank_bonus is the
## zone model's mechanism and must stay zero here or flanking double-dips.
func _positional_terms(actor: BattleActor, target: BattleActor) -> Dictionary:
	var positional_context := _positional_resolution_context(actor, target)
	var cover_bonus := battlefield.cover_bonus(actor, target)
	if _is_revealed(actor) or _is_exposed_now(target):
		cover_bonus = 0
	if _is_concealed(target):
		cover_bonus = rules.cover_defense_bonus if rules != null else cover_bonus
	var flank_bonus := battlefield.flank_bonus(actor, target)
	if not positional_context.is_empty():
		flank_bonus = 0
	if LightField.is_blinded(actor) or _flank_warded(target):
		# PROVISIONAL Blinded: the attacker cannot read a facing, so no flank or facing edge.
		# Palm to Soil (owner item 53): a warded target cannot be flanked; it reads as front.
		flank_bonus = 0
		if not positional_context.is_empty():
			positional_context = positional_context.duplicate(true)
			positional_context["facing"] = {"id": &"front"}
	return {
		"positional_context": positional_context,
		"cover_bonus": cover_bonus,
		"flank_bonus": flank_bonus,
	}


func _positional_resolution_context(actor: BattleActor, target: BattleActor) -> Dictionary:
	var capabilities: Dictionary = battlefield.capabilities()
	if (
		not bool(capabilities.get("cells", false))
		or not bool(capabilities.get("elevation", false))
		or not bool(capabilities.get("facing", false))
	):
		return {}
	var actor_position: Dictionary = battlefield.describe_position(battlefield.position_of(actor))
	var target_position: Dictionary = battlefield.describe_position(battlefield.position_of(target))
	if not actor_position.has("cell") or not target_position.has("cell"):
		return {}
	var attack_direction := _facing_for_delta(
		(actor_position["cell"] as Vector2i) - (target_position["cell"] as Vector2i)
	)
	var target_facing := battlefield.facing_of(target)
	var facing_id := &"side"
	if attack_direction == target_facing:
		facing_id = &"front"
	elif attack_direction == _opposite_facing(target_facing):
		facing_id = &"back"
	return {
		"height_advantage_steps": maxi(-battlefield.elevation_delta(actor, target), 0),
		"facing": {"id": facing_id},
		# #209: live tactical terrain context. Empty dicts resolve to Resolution's
		# neutral terms, so a grid battle without charges behaves exactly as before.
		"source_tile": _tile_context(actor_position["cell"] as Vector2i),
		"target_tile": _tile_context(target_position["cell"] as Vector2i),
		"weather": weather.to_dict(),
		# Owner item 51 (d): a caster standing in any Hushwarden's field pays its tax.
		"hush_tax": _hush_tax_at(actor_position["cell"] as Vector2i),
	}


func _hush_tax_at(cell: Vector2i) -> Dictionary:
	var tax := DisciplineProfile.hush_tax(cell, allies, battlefield)
	if tax.is_empty():
		tax = DisciplineProfile.hush_tax(cell, enemies, battlefield)
	return tax


## A cell's terrain for resolution. Inside a Hushwarden's field (DisciplineProfile, S4) the
## copy is hushed; the board's own TileState is never written.
func _tile_context(cell: Vector2i) -> Dictionary:
	var tile := tile_state_at(cell)
	if tile == null:
		return {}
	var data := tile.to_dict()
	if not bool(data.get("hush", false)) and (
		DisciplineProfile.is_hushed(cell, allies, battlefield)
		or DisciplineProfile.is_hushed(cell, enemies, battlefield)
	):
		data["hush"] = true
	return data


func _resolve_defining_strike(
	actor: BattleActor, target: BattleActor, action: CombatAction, options: Dictionary
) -> Dictionary:
	var weakness_id := StringName(options.get("weakness_id", ""))
	var weakness := CombatIdentityCatalog.weakness(target.archetype_id, weakness_id)
	# Captured BEFORE the check emits `check_resolved` (which advances _sequence), so the
	# damage seed equals the one `forecast_defining_strike()` used — forecast==resolution.
	var damage_seed := _sequence
	var forced_rolls: Array[int] = []
	var authored_rolls: Variant = options.get("forced_rolls", [])
	if authored_rolls is Array:
		for roll: Variant in authored_rolls:
			if typeof(roll) == TYPE_INT:
				forced_rolls.append(int(roll))
	var check_skill := str(weakness.get("check_skill", "recall"))
	# Was `"combat-%d" % get_instance_id()` — CombatController's own instance id is
	# process-local and allocation-order dependent (issue #186). `actor.combat_id` is the
	# FR-802 stable id assigned deterministically at encounter setup, so the same encounter
	# produces the same scene_id/reroll-dedup key on every run and across a mid-battle
	# save/load. Note: skill_check.gd's own `_reroll_key()` still folds in
	# `member.get_instance_id()` (the PartyMember, not this actor) — that is a separate,
	# out-of-scope defect in a file this issue does not own; see the report.
	var check := skill_check_service.resolve(
		check_skill,
		actor.source_member,
		float(weakness.get("check_modifier", 0.0)),
		"combat-%s" % actor.combat_id,
		forced_rolls,
	)
	var result := {
		"defining_strike": true,
		"weakness_id": weakness_id,
		"weakness_name": str(weakness.get("display_name", weakness_id)),
		"check_skill": check_skill,
		"check": check,
		"effect_id": StringName(weakness.get("effect_id", "")),
		"effect_applied": false,
		"resisted": false,
		"damage": 0,
	}
	if not bool(check.get("success", false)):
		result["message"] = (
			"%s names %s, but the strike misses."
			% [actor.display_name, result["weakness_name"]]
		)
		return result

	var resolution_options := options.duplicate(true)
	resolution_options.merge({
		"weakness_id": weakness_id,
		"weakness": weakness.duplicate(true),
		"seed": damage_seed,
		"ability_id": String(action.id),
		"battle_id": String(_encounter_id),
	}, true)
	result.merge(_resolve_attack(actor, target, action, resolution_options), true)
	var physical_resolution: Dictionary = result.get("resolution", {})
	if not bool(physical_resolution.get("allowed", false)) or not bool(physical_resolution.get("hit", false)):
		result["message"] = (
			"%s names %s, but the physical strike misses."
			% [actor.display_name, result["weakness_name"]]
		)
		return result
	var resistance: Variant = weakness.get("resistance", {})
	var resisted := false
	if resistance is Dictionary:
		var threshold := int(resistance.get("threshold", 0))
		var stat_id := StringName(resistance.get("stat", ""))
		resisted = threshold > 0 and target.combat_stat(stat_id) >= threshold
	result["resisted"] = resisted
	if resisted:
		result["message"] = (
			"%s names %s, but %s resists the targeted effect."
			% [actor.display_name, result["weakness_name"], target.display_name]
		)
		return result

	var effect_parameters: Variant = weakness.get("effect_parameters", {})
	if effect_parameters is Dictionary:
		target.apply_defining_effect(effect_parameters)
		var updated_max_ap := rules.action_points_for(target)
		if target.max_action_points > 0:
			target.max_action_points = mini(target.max_action_points, updated_max_ap)
			target.action_points = mini(target.action_points, target.max_action_points)
		result["effect_applied"] = true
	result["message"] = (
		"%s names %s; %s is %s."
		% [
			actor.display_name,
			result["weakness_name"],
			target.display_name,
			str(result["effect_id"]).replace("_", " "),
		]
	)
	return result


func _apply_speech_composition(
	actor: BattleActor, option: CombatSpeechOption
) -> Dictionary:
	var candidates: Array[BattleActor] = []
	for foe in enemies:
		if foe.is_alive() and battlefield.has_combatant(foe):
			candidates.append(foe)
	var count := candidates.size()
	if option.outcome != CombatSpeechOption.Outcome.END:
		count = mini(option.target_count, candidates.size())
	var removed_ids: Array[StringName] = []
	var turned_ids: Array[StringName] = []
	var ally_side := battlefield.side_of(actor)
	for i in count:
		var target := candidates[i]
		if option.outcome == CombatSpeechOption.Outcome.TURN:
			var transfer := battlefield.transfer_combatant(target, ally_side)
			if not bool(transfer.get("allowed", false)):
				continue
			enemies.erase(target)
			allies.append(target)
			# The scheduler never indexes participants by side (ChargeTimeScheduler never looks
			# at side at all), so flipping the field is enough. Deliberately NOT calling
			# remove_participant()/setup() here: that would wipe every combatant's banked
			# charge/seat, which is exactly the "a split must not reorder survivors"
			# guarantee the scheduler's own tests require (see test_turn_scheduler.gd).
			target.side = &"ally"
			turned_ids.append(target.combat_id)
		else:
			var removal := battlefield.remove_combatant(target)
			if not bool(removal.get("allowed", false)):
				continue
			enemies.erase(target)
			scheduler.remove_participant(target)
			removed_ids.append(target.combat_id)
	var result := {
		"removed_ids": removed_ids,
		"turned_ids": turned_ids,
		"remaining_enemies": _living_count(enemies),
	}
	_emit_event(&"battlefield_changed", actor, null, result)
	return result


func _change_balance(amount: int, actor: BattleActor = null) -> void:
	if amount == 0:
		return
	if balance_lock_until_round > 0:
		_emit_event(
			&"balance_shift_suppressed",
			actor,
			null,
			{"attempted_delta": amount, "until_round": balance_lock_until_round},
		)
		return
	var previous := balance
	balance = clampi(
		balance + amount,
		CombatIdentityCatalog.balance_minimum(),
		CombatIdentityCatalog.balance_maximum(),
	)
	if balance == previous:
		return
	_apply_balance_band()
	_emit_event(
		&"balance_changed",
		actor,
		null,
		{"balance": balance, "delta": balance - previous, "band_id": balance_band_id},
	)


func _shift_toward_center(amount: int, actor: BattleActor) -> void:
	if balance > 0:
		_change_balance(-mini(balance, amount), actor)
	elif balance < 0:
		_change_balance(mini(-balance, amount), actor)


func _apply_balance_band(emit_change: bool = true) -> void:
	var band := CombatIdentityCatalog.balance_band(balance)
	var next_band_id := StringName(band.get("id", ""))
	var previous_band_id := balance_band_id
	balance_band_id = next_band_id
	var effects := CombatIdentityCatalog.balance_effects(balance, threshold_effects_suppressed)
	var affected_ids: Array[StringName] = []
	for actor: BattleActor in allies + enemies:
		var actor_effects := effects
		if not bool(band.get("global", false)) and actor not in allies and not even_sides:
			actor_effects = {}
		actor.apply_balance_band(balance_band_id, actor_effects)
		affected_ids.append(actor.combat_id)
	if emit_change and next_band_id != previous_band_id:
		_emit_event(
			&"balance_band_changed",
			null,
			null,
			{
				"band_id": balance_band_id,
				"effects": effects.duplicate(true),
				"affected_actor_ids": affected_ids,
			},
		)


func _release_balance_lock_if_due(current_round: int) -> void:
	if balance_lock_until_round <= 0 or current_round < balance_lock_until_round:
		return
	balance_lock_until_round = 0
	threshold_effects_suppressed = false
	_apply_balance_band()
	_emit_event(&"balance_unlocked", null, null, {"balance": balance})


func _finish(result_state: ResultState, outcome_id: StringName) -> void:
	if state == State.FINISHED:
		return
	if result_state != ResultState.VICTORY:
		_lapse_pending_surrenders()
	for holder_id: String in _holds.keys():
		release_hold(holder_id, "battle_ended")
	for actor: BattleActor in allies + enemies:
		_class_resource_of(actor).on_battle_end(result_state == ResultState.VICTORY)
		# #285 slice 4: Kept Focus / Carried Lesson write what crosses into the next battle.
		if actor.source_member != null and not _class_resource_of(actor).is_null():
			actor.source_member.carried_resource = _class_resource_of(actor).carry_out()
	state = State.FINISHED
	_settle_due_breath_refunds()
	_emit_event(&"battle_finished", null, null, {"result": result_state, "outcome_id": outcome_id})
	battle_finished.emit(result_state, outcome_id)


func _emit_event(
	type: StringName, actor: BattleActor, target: BattleActor, payload: Dictionary
) -> void:
	_sequence += 1
	var event := CombatEvent.new()
	event.sequence = _sequence
	event.type = type
	event.actor_id = actor.combat_id if actor else &""
	event.target_id = target.combat_id if target else &""
	event.data = payload.duplicate(true)
	# #605: the board changed since the last event, so every cached plan is stale; the snapshot
	# below must show the plans this state gives (SR5: an icon never outlives its plan).
	intent_planner.invalidate()
	intent_planner.observe(event)
	event.data["snapshot"] = snapshot()
	# The parent event goes out BEFORE any hook runs: a hook that enqueues or cancels emits a
	# child event with a higher sequence, and replay must see parent then child, monotonic.
	var resolving_window := type == &"action_resolved"
	if resolving_window:
		_resolving = true
	event_emitted.emit(event)
	if type == &"action_resolved" and actor != null:
		_class_resource_of(actor).on_action(event)
		# Seam v2 broadcast: every actor's resource sees every resolved action (Threads).
		var action_id := StringName(str(event.data.get("action_id", "")))
		# Built on the first observer that needs it, then shared read-only by all of them.
		var observer_payload: Dictionary = {}
		for observer: BattleActor in allies + enemies:
			var observer_resource := _class_resource_of(observer)
			# A null resource ignores the broadcast, so it gets no private copy of the payload.
			# The copy carries the whole snapshot; one per bystander was 838 ms of every
			# resolved action with 100 hostiles on the field (#282).
			if observer_resource.is_null():
				continue
			if observer_payload.is_empty():
				observer_payload = _observer_payload(event.data)
			observer_resource.on_any_action(event.actor_id, action_id, event.target_id, observer_payload)
	if resolving_window:
		_resolving = false
	_settle_held_loot()
	_release_fallen_grips()


## A read-only deep copy of a resolved action's payload, built once per action and shared by
## every observer. The snapshot's read-only arrays (tiles, allies, enemies, turn order) are shared
## as they are instead of copied; the rest is copied once and frozen, so no observer can change
## what the next one reads. One private copy per observer was ~1.2 ms each with 100 hostiles (#282).
func _observer_payload(data: Dictionary) -> Dictionary:
	var snapshot_value: Variant = data.get("snapshot")
	if not (snapshot_value is Dictionary):
		return data.duplicate(true)
	var shared: Dictionary = {}
	var snapshot_copy := (snapshot_value as Dictionary).duplicate()
	for key: Variant in snapshot_copy.keys():
		var value: Variant = snapshot_copy[key]
		if value is Array and (value as Array).is_read_only():
			shared[key] = value
			snapshot_copy.erase(key)
	var shallow := data.duplicate()
	shallow["snapshot"] = snapshot_copy
	var copy := shallow.duplicate(true)
	(copy["snapshot"] as Dictionary).merge(shared)
	_freeze(copy)
	return copy


## Makes snapshot rows read-only, nested containers included, so presentation and observers
## can hold them by reference; duplicate() hands back a writable copy (#282).
static func _frozen(rows: Array[Dictionary]) -> Array[Dictionary]:
	for row: Dictionary in rows:
		_freeze(row)
	rows.make_read_only()
	return rows


static func _freeze(value: Variant) -> void:
	# Already-frozen containers (the shared snapshot arrays) are frozen all the way down.
	if (value is Dictionary and (value as Dictionary).is_read_only()) or (value is Array and (value as Array).is_read_only()):
		return
	if value is Dictionary:
		for nested: Variant in (value as Dictionary).values():
			_freeze(nested)
		(value as Dictionary).make_read_only()
	elif value is Array:
		var array := value as Array
		# A typed array of scalars (a path's handles or cells) holds nothing to freeze: one call,
		# not one per element (#642).
		if not array.is_typed() or array.get_typed_builtin() in [TYPE_ARRAY, TYPE_DICTIONARY]:
			for nested: Variant in array:
				_freeze(nested)
		array.make_read_only()


## Per combatant, the frozen containers its last snapshot row carried, each with the hash of
## what it was copied from: combat_id -> {field: [hash, frozen copy]} (#642 H2).
var _row_parts: Dictionary = {}


## Snapshot rows, each already frozen. A container field (anatomy, injuries, effects,
## aftertones, impositions, the class resource and intent reads) reuses the frozen copy the
## combatant's last row carried while the live value still equals it, key order included;
## only a changed one is copied and frozen again. Copying and freezing every container of
## every combatant was ~3 ms per event with 99 hostiles. Scalars are read fresh each time.
## The check is against the live data itself, so no write path has to report the change.
func _actor_snapshots(group: Array[BattleActor]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for actor in group:
		var parts: Dictionary = _row_parts.get(actor.combat_id, {})
		if parts.is_empty():
			_row_parts[actor.combat_id] = parts
		var exposed := _is_exposed_now(actor)
		var row := {
			"id": actor.combat_id,
			"display_name": actor.display_name,
			"anatomy": _row_part(parts, &"anatomy", actor.anatomy, true),
			"injuries": _row_part(parts, &"injuries", actor.injuries, true),
			# Serializable presentation identity; never embed loaded textures in replay data.
			"member_id": actor.source_member.id if actor.source_member != null else "",
			"portrait_path": (
				actor.source_member.portrait.resource_path
				if actor.source_member != null and actor.source_member.portrait != null else ""
			),
			"element_id": actor.element_id,
			"facing": battlefield.facing_of(actor) if battlefield != null else &"",
			"hp": actor.hp,
			"max_hp": actor.max_hp,
			"ap": actor.action_points,
			"max_ap": actor.max_action_points,
			# Clamped: a combatant admitted mid-session banks NEGATIVE charge (it is
			# `admission_delay` further from ready than a fresh one), and the roster plate
			# renders this straight as "CT %d". The delay is real; "CT -40" is not a reading.
			"charge": maxi(0, scheduler.charge_of(actor)) if scheduler != null else 0,
			"position": battlefield.position_of(actor) if battlefield != null else &"",
			"side": battlefield.side_of(actor) if battlefield != null else actor.side,
			"guarding": actor.guarding,
			"archetype_id": actor.archetype_id,
			"balance_band_id": actor.balance_band_id,
			"balance_effects": _row_part(parts, &"balance_effects", actor.balance_effects, true),
			"defining_effects": _row_part(parts, &"defining_effects", actor.defining_effects, true),
			"discovered_weakness_ids": _row_part(
				parts, &"discovered_weakness_ids", actor.discovered_weakness_ids, true
			),
			"breath": actor.breath,
			"aftertones": _row_part(parts, &"aftertones", actor.aftertones, true),
			"tempo": actor.tempo,
			"discord_signatures_visible": _signatures_visible(actor, exposed),
			"exposed": exposed,
			"class_resource": _row_part(
				parts, &"class_resource", _class_resource_of(actor).snapshot(), false
			),
			"impositions": _row_part(parts, &"impositions", actor.impositions, true),
			"intent": _row_part(parts, &"intent", shown_intent(actor), false),
			# #605 SR5: the coarse kind every living enemy shows ("" for allies and the fallen).
			"intent_kind": intent_kind_of(actor),
		}
		row.make_read_only()
		result.append(row)
	return result


## `value` frozen for a snapshot row. When it equals the copy `parts` holds for `field` (same
## content by `==`, same order by hash) that copy is returned; otherwise a frozen copy is made
## and kept. `live` values belong to the combatant and are deep-copied first, as before; the
## others are fresh reads (the class resource snapshot, the shown intent) and are frozen as is.
func _row_part(parts: Dictionary, field: StringName, value: Variant, live: bool) -> Variant:
	var seen: Variant = parts.get(field)
	if seen != null:
		var kept: Variant = seen[1]
		if typeof(kept) == typeof(value):
			# Most of a combatant's containers are empty: two empties of one type are equal.
			if value.is_empty():
				if kept.is_empty():
					return kept
			elif int(seen[0]) == hash(value) and kept == value:
				return kept
	var value_hash := hash(value)
	var copy: Variant = value
	if live:
		# A shallow copy for the weakness ids, as before: they are StringNames.
		copy = value.duplicate(field != &"discovered_weakness_ids")
	_freeze(copy)
	parts[field] = [value_hash, copy]
	return copy


func _tick_actor_aftertones() -> void:
	_check_holds()
	if duration_freeze_until_round >= round_number:
		return
	for actor: BattleActor in allies + enemies:
		if actor != null:
			var before := actor.aftertones.size()
			actor.tick_aftertones()
			spent_aftertones += maxi(0, before - actor.aftertones.size())
	_check_holds()


func _is_revealed(actor: BattleActor) -> bool:
	return actor != null and revealed_until_round >= round_number and actor.side == revealed_side


func _is_concealed(actor: BattleActor) -> bool:
	return actor != null and concealed_until_round >= round_number and actor.side == concealed_side


func _expire_temporary_effects() -> void:
	if thunderhead_hit_until_round > 0 and round_number > thunderhead_hit_until_round:
		thunderhead_hit_until_round = 0
		for unit in allies + enemies:
			unit.defining_effects.erase("hit")
	if range_bonus_until_round > 0 and round_number > range_bonus_until_round:
		range_bonus_until_round = 0
		for unit in allies:
			unit.defining_effects.erase("range_bonus")
	if not founding_anchor_restore.is_empty() and round_number > duration_freeze_until_round:
		for unit in allies + enemies:
			var prior: Variant = founding_anchor_restore.get(unit.combat_id, null)
			if not prior is Dictionary:
				continue
			var prior_values: Dictionary = prior as Dictionary
			for aftertone_index: int in unit.aftertones.size():
				var aftertone: Dictionary = unit.aftertones[aftertone_index]
				var key := "%s:%d:%d" % [
					String(aftertone.get("element", "")),
					int(aftertone.get("remaining_rounds", 0)),
					aftertone_index,
				]
				if prior_values.has(key):
					aftertone["anchored"] = bool(prior_values[key])
		founding_anchor_restore.clear()


func _aftertone_writes(write: Dictionary, fallback: Array[Dictionary]) -> Array[Dictionary]:
	var value: Variant = write.get("after", fallback)
	var result: Array[Dictionary] = []
	if value is Array:
		for entry: Variant in value as Array:
			if entry is Dictionary:
				result.append((entry as Dictionary).duplicate(true))
	return result


func _apply_triad_effect(actor: BattleActor, target: BattleActor, write: Dictionary) -> void:
	# RULINGS are PROVISIONAL; each Pandora effect id has a concrete live consumer here.
	var parameters: Dictionary = write.get("parameters", {})
	var effect_id := StringName(str(write.get("effect_id", "")))
	match effect_id:
		&"the_held_silence":
			apply_balance_effect(parameters, actor)
		&"cornerstone":
			duration_freeze_until_round = round_number + 1
			for unit in allies + enemies:
				var prior: Dictionary = {}
				# The freeze keeps existing tone durations and order stable until restore;
				# the index disambiguates equal element/duration pairs on the same unit.
				for aftertone_index: int in unit.aftertones.size():
					var aftertone: Dictionary = unit.aftertones[aftertone_index]
					var key := "%s:%d:%d" % [
						String(aftertone.get("element", "")),
						int(aftertone.get("remaining_rounds", 0)),
						aftertone_index,
					]
					prior[key] = bool(aftertone.get("anchored", false))
					aftertone["anchored"] = true
				founding_anchor_restore[unit.combat_id] = prior
		&"sealed_ground":
			for aftertone: Dictionary in actor.aftertones:
				aftertone["anchored"] = true
			var position := battlefield.describe_position(battlefield.position_of(actor)) if battlefield != null else {}
			if position.has("cell"):
				var cell: Vector2i = position["cell"]
				battlefield.set_cover(cell, true)
		&"the_rendering":
			var dead_enemies := 0
			for foe in enemies:
				if foe.hp <= 0:
					dead_enemies += 1
			var living_allies := _living(allies)
			var breath_each := int((dead_enemies + spent_aftertones) / maxi(1, living_allies.size()))
			for ally in living_allies:
				ally.breath += breath_each
		&"everything_burns_at_once":
			for unit in allies + enemies:
				unit.aftertones.clear()
		&"nothing_is_uncertain":
			for ally in allies:
				ally.defining_effects["hit"] = true
			thunderhead_hit_until_round = round_number
			if scheduler != null:
				scheduler.grant_extra_turn(actor)
		&"first_light":
			revealed_until_round = round_number
			revealed_side = actor.side
		&"unlisted":
			concealed_until_round = round_number
			concealed_side = actor.side
		&"the_mouth_opens":
			zone_boundaries_open_until_round = round_number
			range_bonus_until_round = round_number
			for ally in allies:
				ally.defining_effects["range_bonus"] = 1
		&"second_season":
			for ally in allies:
				for aftertone: Dictionary in ally.aftertones:
					aftertone["remaining_rounds"] = int(aftertone.get("remaining_rounds", 0)) + 1
		_:
			_emit_event(&"triad_effect_unhandled", actor, target, {"effect_id": String(effect_id)})


func _actor_by_id(id: String) -> BattleActor:
	for combatant in allies + enemies:
		if String(combatant.combat_id) == id:
			return combatant
	return null


func _living(group: Array[BattleActor]) -> Array[BattleActor]:
	var result: Array[BattleActor] = []
	for combatant in group:
		if combatant != null and combatant.is_alive():
			result.append(combatant)
	return result


## #223 class-resource seam. Attach from the PartyMember's patron; enemies and ad-hoc actors
## (no `source_member`) get the Null resource. An actor that already carries a non-null
## resource (restored from a save, or set by a test) keeps it, perks included. A new one takes
## the member's picked perks (#285 slice 2).
func _attach_class_resources(group: Array[BattleActor]) -> void:
	for actor in group:
		if actor.class_resource == null:
			var patron: String = actor.source_member.patron if actor.source_member != null else ""
			actor.class_resource = ClassResourceRegistry.for_patron(patron)
			if actor.source_member != null:
				# The patron measure first: a perk that seeds a start value reads the raised cap.
				actor.class_resource.apply_measure(ClassCatalog.patron_measure_value(actor.source_member))
				actor.class_resource.apply_perks(actor.source_member.perk_ids)
				actor.class_resource.receive_carry(actor.source_member.carried_resource)
				actor.source_member.carried_resource = {}
		actor.class_resource.owner_id = actor.combat_id
		actor.class_resource.host = self


## An action's printed Soul price (Paradox, a speech route). Casts are absent on purpose: their
## writes come from Resolution. Class commands have `_class_soul_cost` and its waivers.
func _flat_soul_cost(actor: BattleActor, action: CombatAction) -> float:
	if action.soul_cost <= 0.0 or action.verb == CombatAction.Verb.CAST:
		return 0.0
	if not action.class_resource_action.is_empty() or not _pays_soul(actor):
		return 0.0
	return action.soul_cost


## A class command's Soul price after the resource's say (Pocketed Gear's free Jam, #285 slice 3).
## The Gauge never rises here: a waiver only skips a spend.
func _class_soul_cost(actor: BattleActor, action: CombatAction) -> float:
	if action.soul_cost <= 0.0:
		return 0.0
	if _class_resource_of(actor).waives_soul_cost(action.class_resource_action):
		return 0.0
	return action.soul_cost


## #285 slice 3: pushes `actor_id`'s next turn `ct` charge later. AP rounds refuse (no charge).
func delay_actor(actor_id: StringName, ct: int) -> Dictionary:
	var actor := _actor_by_id(actor_id)
	if actor == null or not actor.is_alive():
		return _blocked(&"no_target", "Only a living combatant can be delayed.", {})
	return scheduler.delay(actor, ct)


## #285 slice 3: how many OTHER living allies of `actor_id` stand within `radius` cells
## (`GridMetric`: Chebyshev cells, or hex steps with the radius converted). A model without
## cells counts allies sharing the zone.
func allies_within(actor_id: StringName, radius: int) -> int:
	var actor := _actor_by_id(actor_id)
	if actor == null:
		return 0
	var group := allies if allies.has(actor) else enemies
	var origin: Variant = battlefield.cell_of(actor) if battlefield != null else null
	var count := 0
	for other: BattleActor in group:
		if other == actor or not other.is_alive():
			continue
		var cell: Variant = battlefield.cell_of(other) if battlefield != null else null
		if origin is Vector2i and cell is Vector2i:
			if GridMetric.distance(cell as Vector2i, origin as Vector2i) <= GridMetric.radius(radius):
				count += 1
		elif origin == null and battlefield != null and battlefield.position_of(other) == battlefield.position_of(actor):
			count += 1
	return count


func _class_resource_of(actor: BattleActor) -> ClassResource:
	if actor == null:
		return NullClassResource.new()
	if actor.class_resource == null:
		actor.class_resource = NullClassResource.new()
	if actor.class_resource.host == null:
		actor.class_resource.host = self
	return actor.class_resource


## ---------------------------------------------------------------------------
## Fire substrate + authored effect cards (Ash Magistrate kit).
## Cell workings, Burning/Soaked impositions, Firebreak lines, delayed releases.
## ---------------------------------------------------------------------------

const _GRID_EFFECTS: Array[StringName] = [
	&"pull", &"fire_line", &"sentence_of_ash", &"crown_of_embers", &"verdict_by_fire",
	&"push", &"witness_light", &"noonday_revelation", &"term_of_daylight", &"noon_contract",
	&"turning_tide", &"great_confluence", &"wash_the_gears", &"floodgate",
	&"shroud", &"eclipse_procession", &"eclipse_feast",
]
const RESTORE_CELL_EFFECTS: Array[StringName] = [
	&"turning_tide", &"great_confluence", &"wash_the_gears", &"floodgate",
]
const NOONDAY_RADIUS := 2
const NOONDAY_CHECKPOINTS := 1
## Writes a cell cast keeps from Resolution: the caster's own costs and residue, never a
## creature write — the synthetic target is nobody.
const _CELL_CAST_WRITE_KINDS: Array[StringName] = [
	&"breath", &"aftertones", &"aftertone_spent", &"tempo", &"last_cast_element",
	&"soul_meter", &"tile_state",
]


## Shared gates every effect card may declare: known effect id, patron, Chord/Triad tier,
## Refrain allowance, Ledger capacity, grid capability.
func _query_effect_gate(actor: BattleActor, action: CombatAction, options: Dictionary) -> Dictionary:
	var payload := action.effect_payload
	if not action.effect_id.is_empty() and not _KNOWN_EFFECTS.has(action.effect_id):
		return _blocked(
			&"effect", "%s has an effect this battle cannot resolve." % action.display_name,
			{"type": &"known_effect", "effect_id": String(action.effect_id)},
		)
	var resource := _class_resource_of(actor)
	var patron_refusal := KitGate.patron_refusal(action, resource)
	if not patron_refusal.is_empty():
		return _kit_blocked(patron_refusal)
	var required_tier := int(payload.get("requires_tier", 0))
	if required_tier >= 2:
		var breadth: StringName = &"triad" if required_tier >= 3 else &"chord"
		var caster_context: Dictionary = (options.get("caster_context", {}) as Dictionary).duplicate(true)
		if bool(payload.get("refrain_use", false)) and not caster_context.has("breath_tier"):
			caster_context["breath_tier"] = "refrain"
		var tier_gate := CastingGate.query_breadth(
			breadth, actor.attribute_value(&"harmony"), action.magnitude, caster_context
		)
		if not bool(tier_gate.get("allowed", false)):
			var unblock: Dictionary = (tier_gate.get("nearest_unblock", {}) as Dictionary).duplicate(true)
			unblock["tier"] = required_tier
			unblock["current_harmony"] = int(tier_gate.get("current_harmony", 0))
			unblock["required_harmony"] = int(tier_gate.get("required_harmony", 0))
			return _blocked(
				StringName(str(tier_gate.get("blocked_by", &"casting_gate"))),
				str(tier_gate.get("message", "%s needs a %s working." % [action.display_name, String(breadth)])),
				unblock,
			)
	if bool(payload.get("refrain_use", false)):
		if int(_refrain_uses.get(String(actor.combat_id), 0)) >= REFRAIN_USES_PER_BATTLE:
			return _blocked(
				&"refrain_spent", "%s has already spent this battle's Refrain." % actor.display_name,
				{"type": &"refrain", "uses": REFRAIN_USES_PER_BATTLE},
			)
	if bool(payload.get("ledger_entry", false)):
		var ledger_refusal := KitGate.ledger_refusal(action, resource)
		if not ledger_refusal.is_empty():
			return _kit_blocked(ledger_refusal)
		if (resource as PazzahLedger).entries.size() >= (resource as PazzahLedger).max_entries():
			return _blocked(
				&"ledger_full", "The Ledger holds %d entries; wait for one to fire." % (resource as PazzahLedger).max_entries(),
				{"type": &"ledger_capacity", "max": (resource as PazzahLedger).max_entries()},
			)
	if payload.has("requires_jam_within"):
		var window := int(payload.get("requires_jam_within", 1))
		var log: Dictionary = _jam_log.get(String(actor.combat_id), {})
		if log.is_empty() or int(log.get("round", -999)) < round_number - window:
			return _blocked(
				&"jam_window", "%s needs a Jam that landed within the last checkpoint." % action.display_name,
				{"type": &"recent_jam", "checkpoints": window},
			)
	if action.targets_cells() or _GRID_EFFECTS.has(action.effect_id):
		if not bool(battlefield.capabilities().get("cells", false)):
			return _blocked(
				&"position", "%s needs a gridded battlefield." % action.display_name,
				{"type": &"cells"},
			)
	return _allowed()


## Open ground a shove or a drag can cross: on the grid, passable, and nobody standing there.
func _open_cell(cell: Vector2i) -> bool:
	var query := battlefield.cell_query(cell)
	return (
		bool(query.get("allowed", false)) and bool(query.get("passable", false))
		and StringName(query.get("occupant_id", &"")) == &""
	)


## Creature-targeted effect geometry: payload range in authored cells (`GridMetric.reach`), plus
## the pull rule (target exactly two cells away on a cardinal, middle cell free). On hexes the
## same ground: a pull takes a target four hexes away on a hex axis to the touching hex, and a
## push shoves two hexes. PROVISIONAL (owner item 34).
func _query_effect_target(actor: BattleActor, target: BattleActor, action: CombatAction) -> Dictionary:
	if not bool(battlefield.capabilities().get("cells", false)):
		return _allowed()
	var from: Variant = _actor_cell(actor)
	var to: Variant = _actor_cell(target)
	if not (from is Vector2i) or not (to is Vector2i):
		return _allowed()
	var distance := GridMetric.distance(from as Vector2i, to as Vector2i)
	if bool(action.effect_payload.get("self_only", false)) and target != actor:
		return _blocked(
			&"target", "%s prepares only its user." % action.display_name, {"type": &"self"},
		)
	if action.effect_id == EFFECT_OPEN_SEAM and not _open_seam_angle_ok(actor, target):
		return _blocked(
			&"facing", "%s needs the target's side or rear, or a Blindside Bite on a Blinded target." % action.display_name,
			{"type": &"side_or_rear"},
		)
	var range_cells := GridMetric.reach(int(action.effect_payload.get("range", 0)))
	if range_cells > 0 and distance > range_cells:
		return _blocked(
			&"blocked_by_range", "%s reaches %s; the target is %d away." % [action.display_name, GridMetric.steps_text(range_cells), distance],
			{"type": &"range", "range": range_cells, "distance": distance},
		)
	if action.effect_id == EFFECT_SECOND_BREATH or action.effect_id == EFFECT_OPENED_SLUICE:
		if _breath_room(target) <= 0:
			return _blocked(
				&"no_effect", "%s has no Breath to restore." % target.display_name,
				{"type": &"breath_room"},
			)
		return _allowed()
	if action.effect_id == EFFECT_UNSEAT:
		if not target.guarding:
			return _blocked(
				&"no_response", "%s has no Guard to unseat." % target.display_name,
				{"type": &"martial_response"},
			)
		return _allowed()
	if action.effect_id == EFFECT_PUSH:
		var shove := GridMetric.step_toward(from as Vector2i, to as Vector2i)
		var away: Vector2i = (to as Vector2i) + shove * GridMetric.radius(1)
		# On hexes the shove crosses one hex on the way; it must be open ground.
		for passed in range(1, GridMetric.radius(1)):
			if not _open_cell((to as Vector2i) + shove * passed):
				away = (to as Vector2i) + shove * passed
				break
		var push_cell := battlefield.cell_query(away)
		if not bool(push_cell.get("allowed", false)):
			return _blocked(
				&"push_destination", "There is no open %s to shove %s into." % [GridMetric.step_word(1), target.display_name],
				{"type": &"open_cell", "cell": {"x": away.x, "y": away.y}},
			)
		return _allowed({"push_destination": away})
	if action.effect_id != EFFECT_PULL:
		return _allowed()
	var line_step := GridMetric.straight_step(from as Vector2i, to as Vector2i)
	var pull_distance := GridMetric.reach(2)
	if line_step == Vector2i.ZERO or distance != pull_distance:
		return _blocked(
			&"pull_geometry", "%s needs an enemy exactly %s away on a straight line." % [action.display_name, GridMetric.spelled_steps_text(pull_distance)],
			{"type": &"cardinal_distance", "distance": pull_distance},
		)
	var destination: Vector2i = (from as Vector2i) + line_step
	var cell := battlefield.cell_query(destination)
	var dragged_clear := true
	# On hexes the target is dragged across the hexes between; they must be open ground.
	for passed in range(2, pull_distance):
		if not _open_cell((from as Vector2i) + line_step * passed):
			dragged_clear = false
	if not bool(cell.get("allowed", false)) or not dragged_clear:
		return _blocked(
			&"pull_destination", "The %s between you %s not open." % [GridMetric.step_word(pull_distance - 1), "is" if pull_distance <= 2 else "are"],
			{"type": &"open_cell", "cell": {"x": destination.x, "y": destination.y}},
		)
	if not bool(action.effect_payload.get("allow_marked_destination", false)):
		if fire.is_burning_cell(destination) or _mark_cells().has(destination):
			return _blocked(
				&"pull_destination", "Only the Herd can drag someone onto a filed %s." % GridMetric.step_word(1),
				{"type": &"unmarked_cell", "cell": {"x": destination.x, "y": destination.y}},
			)
	return _allowed({"pull_destination": destination})


## Cell-targeted working: `options.cells` declares the shape; range, shape and LOS are checked
## per effect; a spell card then resolves fizzle/Breath/Soul against a synthetic empty target.
func _query_cell_action(
	actor: BattleActor, action: CombatAction, options: Dictionary, target: BattleActor = null
) -> Dictionary:
	var cells: Array[Vector2i] = FireField.cells_from_data(options.get("cells", []))
	if cells.is_empty():
		return _blocked(
			&"no_target", "%s needs target %s." % [action.display_name, GridMetric.step_word()],
			{"type": &"cells", "count": int(action.effect_payload.get("cell_count", 3))},
		)
	var origin: Variant = _actor_cell(actor)
	if not (origin is Vector2i):
		return _blocked(&"position", "%s is not standing on the grid." % actor.display_name, {"type": &"cells"})
	var range_cells := GridMetric.reach(int(action.effect_payload.get("range", 0)))
	var count := int(action.effect_payload.get("cell_count", 3))
	var distinct: Array[Vector2i] = []
	for cell: Vector2i in cells:
		if not distinct.has(cell):
			distinct.append(cell)
	if distinct.size() != count:
		return _blocked(
			&"cell_count", "%s marks exactly %d distinct %s." % [action.display_name, count, GridMetric.step_word(count)],
			{"type": &"cells", "count": count},
		)
	for cell: Vector2i in distinct:
		var distance := GridMetric.distance(cell, origin as Vector2i)
		if range_cells > 0 and distance > range_cells:
			return _blocked(
				&"blocked_by_range", "%s reaches %s." % [action.display_name, GridMetric.steps_text(range_cells)],
				{"type": &"range", "range": range_cells, "cell": {"x": cell.x, "y": cell.y}},
			)
		var legality := battlefield.cell_query(cell)
		# A fire line may run across, and a Crown mark may sit on, a combustible object's
		# footprint; never stone or other impassable ground.
		var across_timber := (
			action.effect_id in [EFFECT_FIRE_LINE, EFFECT_SENTENCE_OF_ASH, EFFECT_CROWN_OF_EMBERS, EFFECT_VERDICT_BY_FIRE]
			and MaterialField.is_combustible(material.object_at(cell))
		)
		if not bool(legality.get("in_bounds", false)) or (not bool(legality.get("passable", false)) and not across_timber):
			return _blocked(
				&"cell_illegal", "That %s cannot hold a working." % GridMetric.step_word(1),
				{"type": &"open_cell", "cell": {"x": cell.x, "y": cell.y}},
			)
	match action.effect_id:
		EFFECT_FIRE_LINE, EFFECT_SENTENCE_OF_ASH:
			if not FireField.is_cardinal_line(distinct):
				return _blocked(
					&"line_shape", "%s burns three %s in a straight, touching line." % [action.display_name, GridMetric.step_word(3)],
					{"type": &"cardinal_line", "count": count},
				)
		EFFECT_ECLIPSE, EFFECT_ECLIPSE_FEAST:
			if distinct[0] != (origin as Vector2i):
				return _blocked(
					&"target", "%s is centered on its caster." % action.display_name, {"type": &"self_cell"},
				)
		EFFECT_CROWN_OF_EMBERS, EFFECT_VERDICT_BY_FIRE, EFFECT_WITNESS_LIGHT, EFFECT_NOONDAY, \
		EFFECT_TERM_OF_DAYLIGHT, EFFECT_NOON_CONTRACT, EFFECT_SHROUD:
			for cell: Vector2i in distinct:
				var sight := battlefield.line_of_sight_to_cell(actor, cell)
				if not bool(sight.get("allowed", false)):
					return sight
	if RESTORE_CELL_EFFECTS.has(action.effect_id):
		var mode := _tide_mode(action, options)
		if mode == "A" and _refuge_recipients(actor, distinct[0], int(action.effect_payload.get("radius", 1)), int(action.effect_payload.get("recipients", 3))).is_empty():
			return _blocked(
				&"no_effect", "%s would restore nothing: no ally with Breath to fill is in the refuge." % action.display_name,
				{"type": &"breath_room"},
			)
	if bool(action.effect_payload.get("contract_target", false)):
		# A cell working that also binds a creature (Term of Daylight): the contract half needs a
		# living enemy at touch and a free Thread; the field half is the cells above.
		if target == null or not target.is_alive() or not _foes_of(actor).has(target):
			return _blocked(&"no_target", "%s needs a living enemy to bind." % action.display_name, {"type": &"living_enemy"})
		var touch := battlefield.target_query(actor, target, &"melee")
		if not bool(touch.get("allowed", false)):
			return touch
		var threads := _threads_of(actor)
		if threads == null:
			return _blocked(&"class_resource", "%s binds through Izhakel's Threads." % action.display_name, {"type": &"patron", "patron": &"izhakel"})
		var daylight_gate := threads.query_daylight(target.combat_id)
		if not bool(daylight_gate.get("allowed", false)):
			return daylight_gate
	var result := {"cells": distinct}
	if action.spell:
		var cast := _resolve_cell_cast(actor, action, options)
		if not bool(cast.get("allowed", false)):
			return cast
		if RESTORE_CELL_EFFECTS.has(action.effect_id) and _tide_mode(action, options) == "A":
			result["allocations"] = _plan_restoration(
				actor, distinct[0], action, options, _paid_breath(cast["resolution"])
			)
		var soul_cost := 0.0
		for write: Dictionary in (cast["resolution"] as Dictionary).get("writes", []):
			if StringName(str(write.get("kind", ""))) == &"soul_meter":
				soul_cost = -float(write.get("delta", 0.0))
		result["resolution"] = cast["resolution"]
		result["context"] = cast["context"]
		result["soul_cost"] = soul_cost
		result["breath_cost"] = _breath_cost_for(actor, action.breath_cost)
	return _allowed(result)


## Resolution context for a working with no creature target: the caster's own terms, an empty
## target, no to-hit. Same calculator as a strike, so fizzle/Breath/Soul rules stay in one place.
func _cell_cast_context(actor: BattleActor, action: CombatAction, options: Dictionary) -> Dictionary:
	var context := forecast_context(actor, actor, action, options)
	if context.is_empty():
		return context
	context["target"] = {
		"id": "", "hp": 0, "element_id": "", "alacrity": 0, "aftertones": [], "tempo": 0,
		"height": 0, "attunements": {},
	}
	context["target_tile"] = {}
	context["facing"] = {}
	context["height_advantage_steps"] = 0
	context["to_hit_enabled"] = false
	context["positioning"] = {
		"line_of_sight": _allowed(), "cover_bonus": 0, "flank_bonus": 0, "facing": {},
		"height_advantage_steps": 0,
	}
	return context


func _resolve_cell_cast(actor: BattleActor, action: CombatAction, options: Dictionary) -> Dictionary:
	var context := _cell_cast_context(actor, action, options)
	var resolution := Resolution.resolve(context)
	if not bool(resolution.get("allowed", false)):
		return resolution
	var kept: Array[Dictionary] = []
	for write: Dictionary in resolution.get("writes", []):
		if _CELL_CAST_WRITE_KINDS.has(StringName(str(write.get("kind", "")))):
			# Only the selected Note changes: suppress the legacy implicit Khor hold and
			# synthetic-target Aftertones for these explicit working-targeted cards.
			if action.effect_id in [EFFECT_HOLD_NOTE, EFFECT_ANCHOR, EFFECT_SEVER] and String(write.get("kind", "")) in ["aftertones", "aftertone_spent"]:
				continue
			kept.append(write)
	resolution["writes"] = kept
	resolution["damage"] = 0
	return _allowed({"context": context, "resolution": resolution})


func _apply_cell_action(actor: BattleActor, action: CombatAction, options: Dictionary) -> Dictionary:
	var cells: Array[Vector2i] = FireField.cells_from_data(options.get("_cells", options.get("cells", [])))
	var result := {
		"cells": FireField.cells_to_data(cells), "effect_id": action.effect_id, "fizzled": false,
	}
	var paid_breath := 0
	if action.spell:
		var resolution: Dictionary = options.get("_resolution", {})
		if resolution.is_empty():
			var cast := _resolve_cell_cast(actor, action, options)
			if not bool(cast.get("allowed", false)):
				result.merge(cast, true)
				return result
			resolution = cast["resolution"]
		paid_breath = _paid_breath(resolution)
		_apply_resolution_writes(actor, actor, resolution, true, &"cast")
		result["resolution"] = resolution
		# A cell working reads the same Signature and Pattern terms as a strike
		# (`_cell_cast_context` builds on `forecast_context`), so it spends them the same way: a
		# Shelved Year or Scar-Banked that paid its overreach, a Nole's Tense that rolled again.
		var cast_terms: Array[Dictionary] = [{"target": actor, "resolution": resolution}]
		var signature_note := _settle_signature_rolls(actor, cast_terms)
		if not signature_note.is_empty():
			result["signature_note"] = signature_note
		if bool(resolution.get("fizzled", false)):
			_class_resource_of(actor).on_fizzle(resolution)
			result["fizzled"] = true
			result["message"] = "%s's %s fizzles." % [actor.display_name, action.display_name]
			return result
	var payload := action.effect_payload
	var owner := String(actor.combat_id)
	var anchor: Variant = _actor_cell(actor)
	var anchor_data := {"x": (anchor as Vector2i).x, "y": (anchor as Vector2i).y} if anchor is Vector2i else {}
	match action.effect_id:
		EFFECT_FIRE_LINE:
			result.merge(_create_fire_line(actor.combat_id, cells, String(action.id)), true)
			result["message"] = "%s lays a Firebreak." % actor.display_name
		EFFECT_SENTENCE_OF_ASH:
			var filed := (_class_resource_of(actor) as PazzahLedger).queue_effect(
				EFFECT_SENTENCE_OF_ASH, int(payload.get("delay_rounds", 2)),
				{"writes": [{
					"kind": "fire_line", "cells": FireField.cells_to_data(cells), "owner_id": owner,
					"label": String(action.id),
				}]},
			)
			result["filed"] = filed
			result["message"] = "%s files a Sentence of Ash." % actor.display_name
		EFFECT_CROWN_OF_EMBERS:
			var queued := enqueue_deferred({
				"source_id": owner,
				"label": String(action.id),
				"due_turn_of": owner,
				"effect": {"writes": [{
					"kind": "crown_release", "cells": FireField.cells_to_data(cells), "anchor": anchor_data,
					"power": int(payload.get("power", 18)), "tethered": true, "label": String(action.id),
				}]},
			})
			result["queued"] = bool(queued.get("allowed", false))
			result["message"] = "%s raises a Crown of Embers." % actor.display_name
		EFFECT_TURNING_TIDE, EFFECT_WASH_THE_GEARS, EFFECT_GREAT_CONFLUENCE, EFFECT_FLOODGATE:
			result.merge(_apply_refuge(actor, action, cells[0], options, paid_breath), true)
		EFFECT_WITNESS_LIGHT:
			result.merge(_create_light_field(actor.combat_id, cells[0]), true)
			result["message"] = "%s raises a Witness Light." % actor.display_name
		EFFECT_NOONDAY:
			result["revealed"] = _noonday(actor, cells[0])
			result["message"] = "%s calls a Noonday Revelation." % actor.display_name
		EFFECT_SHROUD:
			result.merge(_create_shroud(actor, cells[0], int(payload.get("radius", LightField.SHROUD_RADIUS)), LightField.SHROUD_CHECKPOINTS, false), true)
			result["message"] = "%s raises a Shroud." % actor.display_name
		EFFECT_ECLIPSE, EFFECT_ECLIPSE_FEAST:
			var eclipse := _create_shroud(actor, cells[0], int(payload.get("radius", LightField.ECLIPSE_RADIUS)), LightField.ECLIPSE_CHECKPOINTS, true)
			result.merge(eclipse, true)
			if action.effect_id == EFFECT_ECLIPSE_FEAST:
				_feast[String(actor.combat_id)] = int((eclipse.get("field", {}) as Dictionary).get("id", 0))
				result["feast_armed"] = true
			result["message"] = "%s leads an Eclipse Procession." % actor.display_name
		EFFECT_TERM_OF_DAYLIGHT:
			var field := _create_light_field(actor.combat_id, cells[0])
			result.merge(field, true)
			var bound_target := _actor_by_id(StringName(str(options.get("_target_id", ""))))
			var threads := _threads_of(actor)
			var field_id := int((field.get("field", {}) as Dictionary).get("id", 0))
			result["bound"] = (
				threads != null and bound_target != null and field_id > 0
				and threads.bind_daylight(bound_target.combat_id, field_id)
			)
			result["message"] = "%s binds a Term of Daylight." % actor.display_name
		EFFECT_NOON_CONTRACT:
			var revealed: Array[String] = _noonday(actor, cells[0])
			result["revealed"] = revealed
			result["triggered"] = _trigger_witness_contracts(actor, revealed)
			result["message"] = "%s calls the Noon Contract." % actor.display_name
		EFFECT_VERDICT_BY_FIRE:
			var filed := (_class_resource_of(actor) as PazzahLedger).queue_effect(
				EFFECT_VERDICT_BY_FIRE, int(payload.get("delay_rounds", 2)),
				{"writes": [{
					"kind": "crown_release", "cells": FireField.cells_to_data(cells), "anchor": anchor_data,
					"power": int(payload.get("power", 18)), "tethered": false, "label": String(action.id),
				}]},
			)
			result["filed"] = filed
			result["message"] = "%s files a Verdict by Fire." % actor.display_name
	return result


## Riders on a creature-targeted card, applied after the strike landed or missed.
func _apply_effect_after_attack(
	actor: BattleActor, target: BattleActor, action: CombatAction, result: Dictionary
) -> Dictionary:
	var resolution: Dictionary = result.get("resolution", {})
	var fizzled := bool(resolution.get("fizzled", false))
	var hit := bool(resolution.get("hit", true)) and not fizzled
	var out := {"hit": hit}
	match action.effect_id:
		EFFECT_BURNING_STRIKE:
			if hit:
				out["burning"] = _apply_burning(target, actor.combat_id)
		EFFECT_DOUSE:
			if hit:
				out["douse"] = _apply_douse(actor, target)
		EFFECT_SECOND_BREATH, EFFECT_OPENED_SLUICE:
			if not fizzled:
				var cap := int(action.effect_payload.get("restore_max", 6))
				out["restored"] = _restore_breath(actor, target, mini(cap, _paid_breath(resolution)))
		EFFECT_UNVEIL:
			if hit:
				# Reveal first so the payload records the veil it tore; Exposed then replaces it.
				out["revealed"] = _reveal_signature(actor, target)
				out["exposed"] = _apply_exposed(target, actor.combat_id, LightField.EXPOSED_CHECKPOINTS)
		EFFECT_VEIL:
			if hit:
				out["veiled"] = _apply_veiled(target, actor.combat_id)
		EFFECT_BLINDING_THROW:
			if hit:
				out["blinded"] = _apply_blinded(target, actor.combat_id)
		EFFECT_BLINDSIDE, EFFECT_BLINDSIDE_BITE:
			if not fizzled:
				_blindside[String(actor.combat_id)] = {
					"until_round": round_number + 1,
					"bite": action.effect_id == EFFECT_BLINDSIDE_BITE,
				}
				out["blindside"] = _blindside[String(actor.combat_id)].duplicate(true)
				_emit_event(&"blindside_armed", actor, null, out["blindside"])
		EFFECT_OPEN_SEAM:
			out["flanked"] = _bite_applies(actor, target)
			if _blindside.has(String(actor.combat_id)):
				# Consumed by the attempt, hit or miss.
				_blindside.erase(String(actor.combat_id))
				_emit_event(&"blindside_spent", actor, target, {"flanked": out["flanked"]})
		EFFECT_UNSEAT:
			if hit and target.guarding and _cinder_ink_keeps(target, actor, "guard"):
				out["kept"] = "guard"
			elif hit and target.guarding:
				target.guarding = false
				out["unseated"] = true
				_emit_event(&"unseated", actor, target, {})
		EFFECT_PUSH:
			if hit and _settled.has(String(target.combat_id)):
				out["pushed"] = false
				out["held"] = String(AncestryKits.SIGNATURE_SETTLE)
			elif hit:
				var push := _query_effect_target(actor, target, action)
				if push.has("push_destination"):
					var away: Vector2i = push["push_destination"]
					var shoved := battlefield.displace(target, away)
					out["pushed"] = bool(shoved.get("allowed", false))
					if bool(shoved.get("allowed", false)):
						out["pushed_to"] = {"x": away.x, "y": away.y}
						_emit_event(&"combatant_pushed", actor, target, {"cell": out["pushed_to"]})
						out["hazard"] = _apply_hazard(target, away)
		EFFECT_PULL:
			if hit and _settled.has(String(target.combat_id)):
				out["pulled"] = false
				out["held"] = String(AncestryKits.SIGNATURE_SETTLE)
			elif hit:
				var geometry := _query_effect_target(actor, target, action)
				if geometry.has("pull_destination"):
					var destination: Vector2i = geometry["pull_destination"]
					var moved := battlefield.displace(target, destination)
					out["pulled"] = bool(moved.get("allowed", false))
					if bool(moved.get("allowed", false)):
						out["pulled_to"] = {"x": destination.x, "y": destination.y}
						_emit_event(&"combatant_pulled", actor, target, {"cell": out["pulled_to"]})
						out["hazard"] = _apply_hazard(target, destination)
	return out


func _hazard_on_path(actor: BattleActor, path_cells: Array[Vector2i]) -> Dictionary:
	for cell: Vector2i in path_cells:
		if fire.is_burning_cell(cell):
			var hazard := _apply_hazard(actor, cell)
			if bool(hazard.get("applied", false)):
				return hazard
	return {}


## One hazard event per creature per round: 3 HP credited to the line's owner, then Burning.
func _apply_hazard(actor: BattleActor, cell: Vector2i) -> Dictionary:
	var line: Dictionary = fire.line_at(cell)
	if line.is_empty() or actor == null or not actor.is_alive():
		return {}
	if not fire.hazard_due(actor.combat_id, round_number):
		return {"applied": false, "reason": "already_this_round"}
	fire.mark_hazard(actor.combat_id, round_number)
	var owner_id := StringName(str(line.get("owner_id", "")))
	var source := _actor_by_id(owner_id)
	if source == null:
		source = actor
	var write := _materialize_write({"kind": "dot", "amount": FireField.HAZARD_DAMAGE}, actor)
	_apply_resolution_writes(source, actor, {"writes": [write]}, false, &"dot")
	var burning := _apply_burning(actor, owner_id)
	var payload := {
		"cell": {"x": cell.x, "y": cell.y}, "line_id": int(line.get("id", 0)),
		"damage": -int(write.get("delta", 0)), "burning": burning,
	}
	_emit_event(&"fire_hazard", source, actor, payload)
	payload["applied"] = true
	return payload


func _apply_burning(target: BattleActor, source_id: StringName) -> Dictionary:
	var refused := _imposition_refused(target, FireField.IMPOSITION_BURNING, source_id)
	if not refused.is_empty():
		return refused
	var outcome: Dictionary = FireField.apply_burning(target, source_id)
	if bool(outcome.get("applied", false)):
		_adjust_by_ancestry(target, FireField.IMPOSITION_BURNING, "remaining_ticks")
		_emit_event(&"burning_applied", _actor_by_id(source_id), target, outcome)
	return outcome


## Ancestry Inheritances (owner item 53): a people's Pattern may lengthen or shorten an
## imposition on its own body (Kaan: Burning one tick shorter). It never removes the
## imposition outright; the shortest it lasts is one tick or checkpoint.
func _adjust_by_ancestry(target: BattleActor, imposition_id: String, counter_key: String) -> void:
	var delta := AncestryKits.imposition_rounds_delta(target, imposition_id)
	if delta == 0 or not target.impositions.has(imposition_id):
		return
	var entry: Dictionary = target.impositions[imposition_id]
	entry[counter_key] = maxi(int(entry.get(counter_key, 1)) + delta, 1)


func _apply_douse(actor: BattleActor, target: BattleActor) -> Dictionary:
	var cleared: bool = FireField.clear_burning(target)
	var soaked := _imposition_refused(target, FireField.IMPOSITION_SOAKED, actor.combat_id).is_empty()
	if soaked:
		FireField.apply_soaked(target)
	var outcome := {"cleared": cleared, "soaked": soaked}
	_emit_event(&"doused", actor, target, outcome)
	return outcome


## Creates a Firebreak over the still-legal cells; creatures already standing in it take the
## hazard at once.
func _create_fire_line(owner_id: StringName, cells: Array[Vector2i], label: String) -> Dictionary:
	var legal: Array[Vector2i] = []
	var occupants: Array[BattleActor] = []
	for cell: Vector2i in cells:
		var legality := battlefield.cell_query(cell)
		if not bool(legality.get("in_bounds", false)):
			continue
		# A line can run across a combustible object's footprint (the Khash packet), not
		# through other impassable ground.
		if not bool(legality.get("passable", false)) and material.object_at(cell).is_empty():
			continue
		legal.append(cell)
		var occupant := _actor_by_id(StringName(str(legality.get("occupant_id", ""))))
		if occupant != null and not occupants.has(occupant):
			occupants.append(occupant)
	var created: Dictionary = fire.create_line(owner_id, legal, round_number)
	if not bool(created.get("allowed", false)):
		return {"line": {}, "hazards": [], "skipped": FireField.cells_to_data(cells)}
	var line: Dictionary = created["line"]
	_emit_event(&"fire_line_created", _actor_by_id(owner_id), null, {
		"line": line, "cells": FireField.cells_to_data(legal), "label": label,
	})
	var hazards: Array[Dictionary] = []
	for occupant: BattleActor in occupants:
		var at: Variant = _actor_cell(occupant)
		if at is Vector2i and legal.has(at as Vector2i):
			hazards.append(_apply_hazard(occupant, at as Vector2i))
	var ignited: Array[String] = []
	for cell: Vector2i in legal:
		var row := material.object_at(cell)
		if not row.is_empty() and MaterialField.can_ignite(row):
			_thermal_hit_object(_actor_by_id(owner_id), String(row["id"]), 0)
			ignited.append(String(row["id"]))
	return {"line": line, "hazards": hazards, "ignited_objects": ignited}


## Fires a marked Crown: tether (caster alive and on the cast cell) when `tethered`, LOS
## revalidated from the anchor per cell, one hit per creature, Burning on hit.
func _release_crown(actor: BattleActor, write: Dictionary) -> void:
	var source := _actor_by_id(StringName(str(write.get("source_id", ""))))
	if source == null:
		source = actor
	var anchor_data: Dictionary = write.get("anchor", {})
	var anchor := Vector2i(int(anchor_data.get("x", 0)), int(anchor_data.get("y", 0)))
	var cells: Array[Vector2i] = FireField.cells_from_data(write.get("cells", []))
	var label := String(write.get("label", "crown_of_embers"))
	var base := {"cells": FireField.cells_to_data(cells), "anchor": anchor_data, "label": label}
	if bool(write.get("tethered", false)):
		var caster := _actor_by_id(StringName(str(write.get("source_id", ""))))
		var reason := &""
		if caster == null or not caster.is_alive():
			reason = &"caster_down"
		elif _actor_cell(caster) != anchor:
			reason = &"caster_moved"
		if not reason.is_empty():
			var interrupted := base.duplicate(true)
			interrupted["reason"] = reason
			_emit_event(&"crown_interrupted", source, null, interrupted)
			return
	var release := CombatAction.make(&"crown_release", label.capitalize(), CombatAction.Kind.ATTACK)
	release.element_id = &"khash"
	release.target_profile = &"ranged"
	var power := int(write.get("power", 18))
	var struck: Array[BattleActor] = []
	var struck_objects: Array[String] = []
	var object_hits: Array[Dictionary] = []
	var hits: Array[Dictionary] = []
	for cell: Vector2i in cells:
		var sight := battlefield.line_of_sight_between_cells(anchor, cell)
		if not bool(sight.get("allowed", false)):
			continue
		var legality := battlefield.cell_query(cell)
		var row := material.object_at(cell)
		if not row.is_empty() and not struck_objects.has(String(row["id"])):
			struck_objects.append(String(row["id"]))
			object_hits.append(_thermal_hit_object(source, String(row["id"]), int(write.get("object_damage", 9))))
		var occupant := _actor_by_id(StringName(str(legality.get("occupant_id", ""))))
		if occupant == null or not occupant.is_alive() or struck.has(occupant):
			continue
		struck.append(occupant)
		var resolved := _resolved_attack(source, occupant, release, {"power_override": power})
		if not bool(resolved.get("allowed", false)):
			continue
		_apply_resolution_writes(source, occupant, resolved, false, &"cast")
		var hit := bool(resolved.get("hit", true))
		var entry := {
			"target_id": String(occupant.combat_id), "cell": {"x": cell.x, "y": cell.y},
			"hit": hit, "damage": int(resolved.get("damage", 0)),
		}
		if hit:
			entry["burning"] = _apply_burning(occupant, source.combat_id)
		hits.append(entry)
	var released := base.duplicate(true)
	released["hits"] = hits
	released["object_hits"] = object_hits
	_emit_event(&"crown_released", source, null, released)


## Checkpoint ordering (the fire packet): snapshot who is Burning, resolve standing hazards,
## tick the snapshot's Burning, age Soaked, age lines.
func _fire_checkpoint(completed_round: int) -> void:
	var living := _living(allies) + _living(enemies)
	var burning_at_entry: Array[BattleActor] = []
	for actor: BattleActor in living:
		if FireField.is_burning(actor):
			burning_at_entry.append(actor)
	if not fire.is_empty():
		for actor: BattleActor in living:
			var at: Variant = _actor_cell(actor)
			if at is Vector2i and fire.is_burning_cell(at as Vector2i):
				_apply_hazard(actor, at as Vector2i)
	for actor: BattleActor in burning_at_entry:
		if not actor.is_alive() or not FireField.is_burning(actor):
			continue
		var source := _actor_by_id(FireField.burn_source_id(actor))
		if source == null:
			source = actor
		var burn := AncestryKits.imposition_damage(
			actor, FireField.IMPOSITION_BURNING, FireField.BURN_TICK_DAMAGE
		)
		var write := _materialize_write({"kind": "dot", "amount": burn}, actor)
		_apply_resolution_writes(source, actor, {"writes": [write]}, false, &"dot")
		var remaining: int = FireField.consume_burn_tick(actor)
		_emit_event(&"burn_tick", source, actor, {
			"damage": -int(write.get("delta", 0)), "remaining_ticks": remaining, "round": completed_round,
		})
	for actor: BattleActor in living:
		if FireField.age_soaked(actor):
			_emit_event(&"soaked_expired", actor, null, {"round": completed_round})
	for line: Dictionary in fire.advance_checkpoint(_held_ids("line")):
		_emit_event(&"fire_line_expired", _actor_by_id(StringName(str(line.get("owner_id", "")))), null, {
			"line": line, "round": completed_round,
		})


# ─── Water: Breath restoration and refuges (Luth cards, Sluice Runner) ──────


## Breath the caster actually spent on this cast (Soul overreach is not Breath paid).
func _paid_breath(resolution: Dictionary) -> int:
	for write: Dictionary in resolution.get("writes", []):
		if StringName(str(write.get("kind", ""))) == &"breath":
			return maxi(int(write.get("before", 0)) - int(write.get("after", 0)), 0)
	return 0


func _breath_capacity(actor: BattleActor) -> int:
	if actor == null or actor.source_member == null:
		return 0
	return maxi(actor.source_member.breath_max, 0)


func _breath_room(actor: BattleActor) -> int:
	return maxi(_breath_capacity(actor) - actor.breath, 0) if actor != null else 0


## Restores up to `amount`, clamped by the recipient's capacity. Returns the Breath granted.
func _restore_breath(actor: BattleActor, target: BattleActor, amount: int) -> int:
	var granted := mini(maxi(amount, 0), _breath_room(target))
	if granted <= 0:
		return 0
	var write := _materialize_write({"kind": "breath", "amount": granted}, target)
	_apply_resolution_writes(target, target, {"writes": [write]}, false, &"cast")
	_emit_event(&"breath_restored", actor, target, {"amount": granted})
	return granted


func _tide_mode(action: CombatAction, options: Dictionary) -> String:
	return str(options.get("mode", action.effect_payload.get("mode", "B"))).to_upper()


## Other living allies inside the refuge with Breath to fill, nearest to the center first.
func _refuge_recipients(caster: BattleActor, center: Vector2i, radius: int, limit: int) -> Array[BattleActor]:
	var found: Array[BattleActor] = []
	for ally: BattleActor in _living(_friends_of(caster)):
		if ally == caster or _breath_room(ally) <= 0:
			continue
		var at: Variant = _actor_cell(ally)
		if not (at is Vector2i):
			continue
		if GridMetric.distance(at as Vector2i, center) <= GridMetric.radius(radius):
			found.append(ally)
	found.sort_custom(func(a: BattleActor, b: BattleActor) -> bool:
		return GridMetric.distance(_actor_cell(a) as Vector2i, center) < GridMetric.distance(_actor_cell(b) as Vector2i, center))
	if found.size() > limit:
		found.resize(limit)
	return found


## One paid budget split among the refuge's recipients: authored `options.allocations`
## ({combat_id: amount}) when given, otherwise an even split; every share is clamped by the
## recipient's room and the total by min(budget, paid). Same function at forecast and commit.
func _plan_restoration(
	caster: BattleActor, center: Vector2i, action: CombatAction, options: Dictionary, paid: int
) -> Dictionary:
	var payload := action.effect_payload
	var recipients := _refuge_recipients(caster, center, int(payload.get("radius", 1)), int(payload.get("recipients", 3)))
	var budget := mini(int(payload.get("budget", 12)), paid)
	var plan := {}
	if recipients.is_empty() or budget <= 0:
		return plan
	var requested: Dictionary = options.get("allocations", {}) if options.get("allocations") is Dictionary else {}
	var remaining := budget
	if requested.is_empty():
		var share := budget / recipients.size()
		var spare := budget - share * recipients.size()
		for ally: BattleActor in recipients:
			var amount := mini(share + (1 if spare > 0 else 0), _breath_room(ally))
			if spare > 0:
				spare -= 1
			plan[String(ally.combat_id)] = amount
			remaining -= amount
		# Leftover from clamped shares flows to whoever still has room.
		for ally: BattleActor in recipients:
			if remaining <= 0:
				break
			var extra := mini(remaining, _breath_room(ally) - int(plan[String(ally.combat_id)]))
			plan[String(ally.combat_id)] = int(plan[String(ally.combat_id)]) + extra
			remaining -= extra
	else:
		for ally: BattleActor in recipients:
			var amount := mini(mini(int(requested.get(String(ally.combat_id), 0)), _breath_room(ally)), remaining)
			if amount > 0:
				plan[String(ally.combat_id)] = amount
				remaining -= amount
	return plan


## Turning Tide / Great Confluence commit. Mode A restores by the plan; mode B quenches the
## refuge (Burning ends, allies and quenched creatures are Soaked). Wash the Gears also Soaks
## enemies the caster's Jam cancelled this round; Floodgate discharges an armed Jam retry.
func _apply_refuge(
	actor: BattleActor, action: CombatAction, center: Vector2i, options: Dictionary, paid: int
) -> Dictionary:
	var payload := action.effect_payload
	var radius := int(payload.get("radius", 1))
	var mode := _tide_mode(action, options)
	var out := {"mode": mode, "center": LightField.cell_to_data(center)}
	var inside: Array[BattleActor] = []
	for creature: BattleActor in _living(allies) + _living(enemies):
		var at: Variant = _actor_cell(creature)
		if at is Vector2i:
			if GridMetric.distance(at as Vector2i, center) <= GridMetric.radius(radius):
				inside.append(creature)
	var restores_and_quenches := action.effect_id == EFFECT_GREAT_CONFLUENCE or action.effect_id == EFFECT_FLOODGATE
	if mode == "A" or restores_and_quenches:
		var plan := _plan_restoration(actor, center, action, options, paid)
		var restored := {}
		for id: String in plan:
			var ally := _actor_by_id(StringName(id))
			if ally != null:
				restored[id] = _restore_breath(actor, ally, int(plan[id]))
		out["restored"] = restored
	if mode == "B" or restores_and_quenches:
		var cancelled: Array = (_jam_log.get(String(actor.combat_id), {}) as Dictionary).get("targets", []) \
			if int((_jam_log.get(String(actor.combat_id), {}) as Dictionary).get("round", -1)) == round_number else []
		var soaked: Array[String] = []
		for creature: BattleActor in inside:
			var washed := action.effect_id == EFFECT_WASH_THE_GEARS and cancelled.has(String(creature.combat_id))
			if _friends_of(actor).has(creature) or FireField.is_burning(creature) or washed:
				_apply_douse(actor, creature)
				soaked.append(String(creature.combat_id))
		out["soaked"] = soaked
	if action.effect_id == EFFECT_FLOODGATE:
		out["discharged"] = _discharge_jam(actor, center, radius)
	return out


## Floodgate: an armed Jam retry fires now on the nearest living enemy in the refuge.
func _discharge_jam(actor: BattleActor, center: Vector2i, radius: int) -> Dictionary:
	var resource := _class_resource_of(actor)
	if not (resource is FickahRuleBreaker) or (resource as FickahRuleBreaker).jam_target_id.is_empty():
		return {}
	var breaker := resource as FickahRuleBreaker
	var nearest: BattleActor = null
	var radius_steps := GridMetric.radius(radius)
	var nearest_distance := radius_steps + 1
	for enemy: BattleActor in _living(_foes_of(actor)):
		var at: Variant = _actor_cell(enemy)
		if not (at is Vector2i):
			continue
		var distance := GridMetric.distance(at as Vector2i, center)
		if distance <= radius_steps and distance < nearest_distance:
			nearest = enemy
			nearest_distance = distance
	if nearest == null:
		return {"target_id": "", "allowed": false, "reason": "no_enemy_in_refuge"}
	var result := request_cancel(actor.combat_id, nearest.combat_id, &"any")
	breaker.jam_target_id = &""
	return {"target_id": String(nearest.combat_id), "allowed": bool(result.get("allowed", false)), "reason": String(result.get("blocked_by", &""))}


# ─── Light: Exposed / Veiled / Witness Light / Noonday ─────────────────────


func _threads_of(actor: BattleActor) -> IzhakelThreads:
	var resource := _class_resource_of(actor)
	return resource as IzhakelThreads if resource is IzhakelThreads else null


## Exposed, Lit, or standing inside a Witness Light: cover is worthless and signatures read.
func _is_exposed_now(actor: BattleActor) -> bool:
	if actor == null:
		return false
	if LightField.is_exposed(actor) or LightField.is_lit(actor):
		return true
	if light.is_empty():
		return false
	var at: Variant = _actor_cell(actor)
	return at is Vector2i and light.is_lit_cell(at as Vector2i)


## Revelation beats concealment; a Veil hides; otherwise the side-wide rule applies.
func _signatures_visible(actor: BattleActor, exposed: Variant = null) -> bool:
	if (_is_exposed_now(actor) if exposed == null else bool(exposed)):
		return true
	if LightField.is_veiled(actor):
		return false
	if not _friendly_shroud_over(actor).is_empty():
		return false
	return not (concealed_until_round >= round_number and actor.side == concealed_side)


func _apply_exposed(target: BattleActor, source_id: StringName, checkpoints: int) -> Dictionary:
	var refused := _imposition_refused(target, LightField.IMPOSITION_EXPOSED, source_id)
	if not refused.is_empty():
		return refused
	var outcome: Dictionary = LightField.apply_exposed(target, source_id, checkpoints)
	if bool(outcome.get("applied", false)):
		_emit_event(&"exposed_applied", _actor_by_id(source_id), target, outcome)
	return outcome


func _apply_veiled(target: BattleActor, source_id: StringName) -> Dictionary:
	var outcome: Dictionary = LightField.apply_veiled(target, source_id)
	if bool(outcome.get("applied", false)):
		_emit_event(&"veiled_applied", _actor_by_id(source_id), target, outcome)
	return outcome


func _apply_lit(target: BattleActor, source_id: StringName, field_id: int, checkpoints: int) -> Dictionary:
	var outcome: Dictionary = LightField.apply_lit(target, source_id, field_id, checkpoints)
	if bool(outcome.get("applied", false)):
		_emit_event(&"lit_applied", _actor_by_id(source_id), target, {"field_id": field_id})
	return outcome


## The information payoff: the target's Veil (if any) is torn and its casting signature —
## last element, Aftertones, discovered weaknesses — is published to the party.
func _reveal_signature(actor: BattleActor, target: BattleActor) -> Dictionary:
	if target == null:
		return {}
	var payload := {
		"target_id": String(target.combat_id),
		"was_veiled": LightField.clear_veiled(target),
		"last_cast_element": String(target.last_cast_element),
		"aftertones": target.aftertones.duplicate(true),
		"discovered_weakness_ids": target.discovered_weakness_ids.duplicate(),
	}
	_emit_event(&"signature_revealed", actor, target, payload)
	return payload


func _create_light_field(owner_id: StringName, center: Vector2i) -> Dictionary:
	var created: Dictionary = light.create_field(owner_id, center, LightField.FIELD_RADIUS, round_number)
	var field: Dictionary = created.get("field", {})
	_emit_event(&"light_field_created", _actor_by_id(owner_id), null, {"field": LightField._serialize_field(field)})
	return {"field": field}


## Instant sweep: every living creature within the radius and in sight of the center has its
## signature revealed and reads as Exposed for one checkpoint. Returns the revealed ids.
func _noonday(actor: BattleActor, center: Vector2i) -> Array[String]:
	var revealed: Array[String] = []
	for creature: BattleActor in _living(allies) + _living(enemies):
		var at: Variant = _actor_cell(creature)
		if not (at is Vector2i):
			continue
		if GridMetric.distance(at as Vector2i, center) > GridMetric.radius(NOONDAY_RADIUS):
			continue
		if not bool(battlefield.line_of_sight_between_cells(center, at as Vector2i).get("allowed", false)):
			continue
		_reveal_signature(actor, creature)
		_apply_exposed(creature, actor.combat_id, NOONDAY_CHECKPOINTS)
		revealed.append(String(creature.combat_id))
	_emit_event(&"noonday_revelation", actor, null, {
		"center": LightField.cell_to_data(center), "radius": NOONDAY_RADIUS, "revealed": revealed.duplicate(),
	})
	return revealed


## Noon Contract: Witness contracts on the revealed enemies pay out now and free their slot.
func _trigger_witness_contracts(actor: BattleActor, revealed: Array[String]) -> Array[String]:
	var threads := _threads_of(actor)
	if threads == null:
		return []
	var triggered: Array[String] = []
	for target_id: String in revealed:
		var target := _actor_by_id(StringName(target_id))
		if target == null or not _foes_of(actor).has(target):
			continue
		for payoff: Dictionary in threads.release_witness(StringName(target_id)):
			for raw: Variant in payoff.get("writes", []):
				if not (raw is Dictionary):
					continue
				var write := _materialize_write(raw as Dictionary, target)
				_apply_resolution_writes(actor, target, {"writes": [write]}, true, &"thread")
			triggered.append(target_id)
			_emit_event(&"contract_triggered", actor, target, {"kind": "witness", "payoff": payoff})
	return triggered


func _light_checkpoint(completed_round: int) -> void:
	_eclipse_feast(completed_round)
	for creature: BattleActor in _living(allies) + _living(enemies):
		for imposition: String in [LightField.IMPOSITION_EXPOSED, LightField.IMPOSITION_VEILED, LightField.IMPOSITION_LIT, LightField.IMPOSITION_BLINDED]:
			if LightField.age(creature, imposition):
				_emit_event(&"imposition_expired", creature, null, {"imposition": imposition, "round": completed_round})
	for field: Dictionary in light.advance_checkpoint(_held_ids("field")):
		var expired_type: StringName = &"shroud_expired" if LightField.is_shroud(field) else &"light_field_expired"
		_emit_event(expired_type, _actor_by_id(StringName(str(field.get("owner_id", "")))), null, {
			"field": LightField._serialize_field(field), "round": completed_round,
		})
	for combat_id: String in _blindside.keys():
		if completed_round >= int((_blindside[combat_id] as Dictionary).get("until_round", 0)):
			_blindside.erase(combat_id)
			_emit_event(&"blindside_expired", _actor_by_id(StringName(combat_id)), null, {"round": completed_round})


## ---------------------------------------------------------------------------
## Material: timber and stone on the board (reaction matrix step 1: L2, H2, M4, Z6).
## ---------------------------------------------------------------------------


## Registers a physical object on a cell after `start()`. Its footprint blocks until ruined.
func place_material(id: String, cell: Vector2i, kind: String = MaterialField.KIND_TIMBER, label: String = "") -> Dictionary:
	var added: Dictionary = material.add_object(id, cell, kind, label)
	if bool(added.get("allowed", false)):
		_block_object_cell(cell, true)
		_emit_event(&"material_placed", null, null, {"object": added.get("object", {})})
	return added


func _block_object_cell(cell: Vector2i, blocked: bool) -> void:
	if battlefield != null and battlefield.has_method("set_cliff"):
		battlefield.call("set_cliff", cell, blocked)


func material_object(id: String) -> Dictionary:
	return material.object(id).duplicate(true)


## Object- and working-targeted casts: `options.object_id` (Kindle, Douse, Reclaim, Rot the
## Brace) or `options.line_id` (Sever on a Firebreak). Rejections spend nothing.
func _note_row(note: Dictionary) -> Dictionary:
	match String(note.get("kind", "")):
		"line":
			return fire.line_by_id(int(note.get("line_id", 0)))
		"field":
			return light.field_by_id(int(note.get("field_id", 0)))
		"aftertone":
			var target := _actor_by_id(String(note.get("target_id", "")))
			var index := int(note.get("index", -1))
			if target != null and index >= 0 and index < target.aftertones.size():
				return target.aftertones[index]
	return {}


func _note_in_reach(actor: BattleActor, note: Dictionary, reach: int = 4) -> bool:
	var origin: Variant = _actor_cell(actor)
	if not (origin is Vector2i):
		return false
	var row: Dictionary = _note_row(note)
	var cells: Array[Vector2i] = []
	match String(note.get("kind", "")):
		"line":
			cells = FireField.cells_from_data(row.get("cells", []))
		"field":
			if row.get("center") is Vector2i:
				cells.append(row["center"])
		"aftertone":
			var target := _actor_by_id(String(note.get("target_id", "")))
			var at: Variant = _actor_cell(target) if target != null else null
			if at is Vector2i:
				cells.append(at as Vector2i)
	for cell: Vector2i in cells:
		if GridMetric.distance(cell, origin as Vector2i) <= GridMetric.reach(reach):
			return true
	return false


func _query_note_action(actor: BattleActor, action: CombatAction, options: Dictionary) -> Dictionary:
	var note: Dictionary = {}
	if options.has("hold_of"):
		note = (_holds.get(String(options["hold_of"]), {}) as Dictionary).duplicate(true)
	elif options.get("aftertone") is Dictionary:
		var selected: Dictionary = options["aftertone"]
		note = {"kind": "aftertone", "target_id": String(selected.get("target_id", "")), "index": int(selected.get("index", -1))}
	elif options.has("line_id"):
		note = {"kind": "line", "line_id": int(options["line_id"])}
	elif options.has("field_id"):
		note = {"kind": "field", "field_id": int(options["field_id"])}
	var row: Dictionary = _note_row(note)
	if row.is_empty():
		return _blocked(&"no_target", "%s needs a living Note." % action.display_name, {"type": &"note"})
	var kind := String(note["kind"])
	if kind == "aftertone":
		var carrier := _actor_by_id(String(note["target_id"]))
		if not carrier.is_alive() or int(row.get("remaining_rounds", 0)) <= 0:
			return _blocked(&"ineligible_note", "That Aftertone has ended.", {"type": &"living_note"})
	if action.effect_id == EFFECT_ANCHOR and kind != "aftertone":
		return _blocked(&"not_aftertone", "Anchor only protects an Aftertone.", {"type": &"aftertone"})
	if not _note_in_reach(actor, note):
		return _blocked(
			&"blocked_by_range", "%s reaches %s." % [action.display_name, GridMetric.steps_text(GridMetric.reach(4))],
			{"type": &"range", "range": GridMetric.reach(4)},
		)
	# Older Aftertones have no source id. Their carrier supplies legacy ownership; new
	# Resolution lays always record the caster, including lays on hostile creatures.
	var owner_id := String(row.get("owner_id", note.get("target_id", "")))
	var owner := _actor_by_id(owner_id)
	if action.effect_id == EFFECT_HOLD_NOTE:
		if owner != actor:
			return _blocked(&"not_owned", "Hold Note needs an owned Note.", {"type": &"owned_note"})
		if _holds.has(String(actor.combat_id)):
			return _blocked(&"sustain_slot", "Release the held Note first.", {"type": &"free_sustain_slot"})
		if kind == "field" and bool(row.get("moving", false)):
			return _blocked(&"ineligible_note", "This moving working is not an eligible Note.", {"type": &"eligible_note"})
	if action.effect_id == EFFECT_ANCHOR and (owner == null or owner.side != actor.side):
		return _blocked(&"not_friendly", "Anchor needs a friendly Aftertone.", {"type": &"friendly_aftertone"})
	note["anchored"] = bool(row.get("anchored", false)) or action.effect_id == EFFECT_ANCHOR
	note["held"] = bool(row.get("held", false)) or action.effect_id == EFFECT_HOLD_NOTE or _note_is_held(note)
	note["severable"] = true
	note["consumable"] = kind == "aftertone" and not bool(note["anchored"])
	if action.effect_id == EFFECT_HOLD_NOTE:
		note["upkeep"] = {"ap": 1, "ct": 30, "breath": 1, "timing": "turn_start"}
	var cast := _resolve_cell_cast(actor, action, options)
	if not bool(cast.get("allowed", false)):
		return cast
	return _allowed({"object": note, "resolution": cast["resolution"], "context": cast["context"]})


func _note_is_held(note: Dictionary) -> bool:
	for hold: Dictionary in _holds.values():
		if String(hold.get("kind", "")) != String(note.get("kind", "")):
			continue
		match String(note.get("kind", "")):
			"line":
				if int(hold.get("line_id", 0)) == int(note.get("line_id", 0)):
					return true
			"field":
				if int(hold.get("field_id", 0)) == int(note.get("field_id", 0)):
					return true
	return false


func _held_ids(kind: String) -> Array[int]:
	_check_holds()
	var ids: Array[int] = []
	for hold: Dictionary in _holds.values():
		if String(hold.get("kind", "")) == kind:
			ids.append(int(hold.get("%s_id" % kind, 0)))
	return ids


## Interruption rule (task 8, accepted 2026-09-19): a voice-blocking injury ends the injured
## actor's held Note through the ordinary release path. Upkeep already paid stays paid, the
## release settles once (`_holds` is the only ledger), and nothing else the actor owns —
## Aftertones, Soul, anchored fields, deferred entries — is touched. A minor injury never
## interrupts. Committed-but-unreleased actions keep their commit; the refusal only reaches
## the next voice-tagged query.
func _interrupt_voice(target: BattleActor) -> void:
	if target == null or CombatInjury.voice_block(target).is_empty():
		return
	release_hold(String(target.combat_id), "voice_lost")


## Declining future upkeep is an explicit, cost-free release; Jam does not call this.
func release_hold(holder_id: String, reason: String = "declined") -> bool:
	if not _holds.has(holder_id):
		return false
	var hold: Dictionary = _holds[holder_id]
	if String(hold.get("kind", "")) == "aftertone":
		var target := _actor_by_id(String(hold.get("target_id", "")))
		if target != null:
			for aftertone: Dictionary in target.aftertones:
				if String(aftertone.get("held_by", "")) == holder_id:
					aftertone["held"] = false
					aftertone.erase("held_by")
	_holds.erase(holder_id)
	_emit_event(&"hold_released", _actor_by_id(holder_id), null, {"note": hold.duplicate(true), "reason": reason})
	return true


func _check_holds(ended_reason: String = "ended") -> void:
	for holder_id: String in _holds.keys():
		var hold: Dictionary = _holds[holder_id]
		var holder := _actor_by_id(holder_id)
		if holder == null or not holder.is_alive():
			release_hold(holder_id, "holder_lost")
			continue
		if String(hold.get("kind", "")) == "aftertone":
			var target := _actor_by_id(String(hold.get("target_id", "")))
			var found := false
			if target != null and target.is_alive():
				for index: int in target.aftertones.size():
					if String(target.aftertones[index].get("held_by", "")) == holder_id:
						hold["index"] = index
						found = true
						break
			if not found:
				release_hold(holder_id, ended_reason)
				continue
		var row: Dictionary = _note_row(hold)
		if row.is_empty():
			release_hold(holder_id, ended_reason)
		elif not _note_in_reach(holder, hold):
			release_hold(holder_id, "out_of_reach")
		else:
			hold["anchored"] = bool(row.get("anchored", false))
			hold["consumable"] = String(hold.get("kind", "")) == "aftertone" and not bool(hold["anchored"])
	# Resolution snapshots its writes before applying HP. A lethal HP write can release a
	# hold before a later Aftertone write restores that old snapshot. Never resurrect its
	# held flag; legacy implicit holds have no held_by marker and remain unchanged.
	for carrier: BattleActor in allies + enemies:
		for aftertone: Dictionary in carrier.aftertones:
			var holder_id := String(aftertone.get("held_by", ""))
			if not holder_id.is_empty() and not _holds.has(holder_id):
				aftertone["held"] = false
				aftertone.erase("held_by")


func _pay_hold_upkeep(actor: BattleActor) -> void:
	_check_holds()
	var hold: Dictionary = _holds.get(String(actor.combat_id), {})
	if hold.is_empty() or bool(hold.get("upkeep_paid", false)):
		return
	var upkeep := CombatAction.new()
	upkeep.ap_cost = 1
	upkeep.ct_cost = 30
	if actor.breath < 1 or not bool(_can_afford(actor, upkeep).get("allowed", false)):
		release_hold(String(actor.combat_id), "upkeep_unpaid")
		return
	var payment: Dictionary = scheduler.commit(actor, upkeep)
	if not bool(payment.get("allowed", false)):
		release_hold(String(actor.combat_id), "upkeep_unpaid")
		return
	actor.breath -= 1
	hold["upkeep_paid"] = true
	scheduler.release(actor)
	_emit_event(&"hold_upkeep_paid", actor, null, {"breath": 1, "ap_cost": 1, "ct_cost": 30})


func _finish_hold_turn(actor: BattleActor) -> void:
	if _holds.has(String(actor.combat_id)):
		(_holds[String(actor.combat_id)] as Dictionary)["upkeep_paid"] = false


func _sever_note(actor: BattleActor, note: Dictionary) -> bool:
	var removed := false
	var target := _actor_by_id(String(note.get("target_id", "")))
	match String(note.get("kind", "")):
		"field":
			removed = light.remove_field(int(note.get("field_id", 0)))
		"aftertone":
			if target != null and not _note_row(note).is_empty():
				target.aftertones.remove_at(int(note["index"]))
				spent_aftertones += 1
				removed = true
	if removed:
		_check_holds("severed")
		_emit_event(&"note_severed", actor, target, {"note": note.duplicate(true)})
	return removed


## Owner item 65 (2026-12-11): what an object or working card can be aimed at right now. Sever,
## Hold Note and Anchor aim at what the fight creates (Firebreaks, held Notes, light fields,
## Aftertones); Reclaim, Rot the Brace and the object half of Kindle and Douse aim at material the
## map placed. Each row is {options, cells, actor_id, label}; `options` is what
## `query_action_for()` and `submit_action()` take. Only targets the card could take now are listed.
func object_targets(actor: BattleActor, action: CombatAction) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if actor == null or action == null:
		return rows
	for row: Dictionary in _object_target_candidates(action):
		if bool(query_action_for(actor, action, null, row["options"]).get("allowed", false)):
			rows.append(row)
	return rows


## The working or object under a press on `cell` (or on the creature `actor_id` that carries an
## Aftertone): one the card can take now if there is one, else the first there, so the
## forecast can say why not (out of reach, not owned). Empty when nothing there is a target.
func object_target_at(
	actor: BattleActor, action: CombatAction, cell: Vector2i, actor_id: StringName = &""
) -> Dictionary:
	if actor == null or action == null:
		return {}
	var first: Dictionary = {}
	for row: Dictionary in _object_target_candidates(action):
		var here := (row["cells"] as Array).has(cell) or (
			actor_id != &"" and StringName(str(row.get("actor_id", ""))) == actor_id
		)
		if not here:
			continue
		if bool(query_action_for(actor, action, null, row["options"]).get("allowed", false)):
			return row
		if first.is_empty():
			first = row
	return first


## True when the card works on objects or workings at all (wholly, or as Kindle's and Douse's
## second half).
static func aims_at_objects(action: CombatAction) -> bool:
	return action != null and (
		_OBJECT_ONLY_EFFECTS.has(action.effect_id)
		or (action.effect_id in [EFFECT_BURNING_STRIKE, EFFECT_DOUSE] and action.targets_any_side())
	)


## True when the card only ever addresses an object or a working, never a creature or a cell.
static func object_only(action: CombatAction) -> bool:
	return action != null and _OBJECT_ONLY_EFFECTS.has(action.effect_id)


## True when the card's only targets are material objects the map places (Reclaim, Rot the
## Brace), so a battlefield with none has nothing it could ever be aimed at.
static func needs_material(action: CombatAction) -> bool:
	return action != null and action.effect_id in [EFFECT_RECLAIM, EFFECT_ROT_THE_BRACE]


func _object_target_candidates(action: CombatAction) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var effect := action.effect_id
	if effect in [EFFECT_SEVER, EFFECT_HOLD_NOTE]:
		for line: Dictionary in fire.lines:
			rows.append({
				"options": {"line_id": int(line.get("id", 0))},
				"cells": FireField.cells_from_data(line.get("cells", [])),
				"label": "Firebreak",
			})
	if effect == EFFECT_HOLD_NOTE:
		for field: Dictionary in light.fields:
			var center: Variant = field.get("center")
			rows.append({
				"options": {"field_id": int(field.get("id", 0))},
				"cells": [center] if center is Vector2i else [],
				"label": "Shroud" if LightField.is_shroud(field) else "Witness Light",
			})
	if effect == EFFECT_SEVER:
		for holder_id: String in _holds:
			var hold: Dictionary = _holds[holder_id]
			if String(hold.get("kind", "")) != "field":
				continue
			var row := light.field_by_id(int(hold.get("field_id", 0)))
			var center: Variant = row.get("center")
			rows.append({
				"options": {"hold_of": holder_id},
				"cells": [center] if center is Vector2i else [],
				"label": "Held %s" % ("Shroud" if LightField.is_shroud(row) else "Witness Light"),
			})
	if effect in [EFFECT_SEVER, EFFECT_HOLD_NOTE, EFFECT_ANCHOR]:
		for carrier: BattleActor in allies + enemies:
			if not carrier.is_alive():
				continue
			var at: Variant = _actor_cell(carrier)
			for index: int in carrier.aftertones.size():
				rows.append({
					"options": {"aftertone": {"target_id": String(carrier.combat_id), "index": index}},
					"cells": [at] if at is Vector2i else [],
					"actor_id": carrier.combat_id,
					"label": "Aftertone on %s" % carrier.display_name,
				})
	if effect in [EFFECT_RECLAIM, EFFECT_ROT_THE_BRACE, EFFECT_BURNING_STRIKE, EFFECT_DOUSE]:
		for object_id: String in material.objects:
			var row := material.object(object_id)
			rows.append({
				"options": {"object_id": object_id},
				"cells": [row.get("cell", Vector2i.ZERO)],
				"label": str(row.get("label", object_id)),
			})
	return rows


func _query_object_action(actor: BattleActor, action: CombatAction, options: Dictionary) -> Dictionary:
	if action.effect_id in [EFFECT_HOLD_NOTE, EFFECT_ANCHOR] or (action.effect_id == EFFECT_SEVER and (options.has("aftertone") or options.has("hold_of"))):
		return _query_note_action(actor, action, options)
	if not bool(battlefield.capabilities().get("cells", false)):
		return _blocked(&"position", "%s needs a gridded battlefield." % action.display_name, {"type": &"cells"})
	var origin: Variant = _actor_cell(actor)
	if not (origin is Vector2i):
		return _blocked(&"position", "%s is not standing on the grid." % actor.display_name, {"type": &"cells"})
	var range_cells := GridMetric.reach(int(action.effect_payload.get("range", 4)))
	var preview := {}
	if action.effect_id == EFFECT_SEVER:
		var line: Dictionary = fire.line_by_id(int(options.get("line_id", 0)))
		if line.is_empty():
			return _blocked(&"no_target", "%s needs a working to end." % action.display_name, {"type": &"working"})
		var reachable := false
		for cell: Vector2i in FireField.cells_from_data(line.get("cells", [])):
			if GridMetric.distance(cell, origin as Vector2i) <= range_cells:
				reachable = true
				break
		if not reachable:
			return _blocked(&"blocked_by_range", "%s reaches %s." % [action.display_name, GridMetric.steps_text(range_cells)], {"type": &"range", "range": range_cells})
		preview = {"kind": "line", "line_id": int(line.get("id", 0)), "cells": FireField.cells_to_data(FireField.cells_from_data(line.get("cells", [])))}
	else:
		var row := material.object(String(options.get("object_id", "")))
		if row.is_empty():
			return _blocked(&"no_target", "%s needs an object to work on." % action.display_name, {"type": &"object"})
		var cell: Vector2i = row.get("cell", Vector2i.ZERO)
		if GridMetric.distance(cell, origin as Vector2i) > range_cells:
			return _blocked(&"blocked_by_range", "%s reaches %s." % [action.display_name, GridMetric.steps_text(range_cells)], {"type": &"range", "range": range_cells})
		var sight := battlefield.line_of_sight_to_cell(actor, cell)
		if not bool(sight.get("allowed", false)):
			return sight
		preview = {"kind": "object", "object_id": String(row["id"]), "cell": {"x": cell.x, "y": cell.y}}
		match action.effect_id:
			EFFECT_BURNING_STRIKE:
				if not MaterialField.is_combustible(row):
					return _blocked(&"no_effect", "%s is noncombustible; fire does nothing to it." % String(row["label"]), {"type": &"combustible"})
				if bool(row.get("ruined", false)):
					return _blocked(&"no_effect", "%s is already ruined." % String(row["label"]), {"type": &"intact_object"})
				preview["object_damage"] = int(action.effect_payload.get("object_damage", 3))
				preview["ignition_refusal"] = MaterialField.ignition_refusal(row)
			EFFECT_DOUSE:
				if not MaterialField.is_combustible(row) or bool(row.get("ruined", false)):
					return _blocked(&"no_effect", "%s cannot be wetted to any effect." % String(row["label"]), {"type": &"wettable"})
				preview["quenches"] = bool(row.get("burning", false))
			EFFECT_RECLAIM:
				var refusal := MaterialField.reclaim_refusal(row)
				if not refusal.is_empty():
					var why := "%s is burning: not yet a source." % String(row["label"]) if refusal == "burning" else "%s is not a source." % String(row["label"])
					return _blocked(&"not_a_source", why, {"type": &"source", "reason": refusal})
				preview["yield"] = mini(MaterialField.RECLAIM_YIELD, _breath_room(actor))
			EFFECT_ROT_THE_BRACE:
				if not MaterialField.is_combustible(row) or bool(row.get("ruined", false)):
					return _blocked(&"no_effect", "%s is not susceptible to rot." % String(row["label"]), {"type": &"susceptible"})
				preview["object_damage"] = int(action.effect_payload.get("object_damage", 9))
				preview["collapses"] = int(row.get("integrity", 0)) <= int(preview["object_damage"])
			_:
				return _blocked(&"no_effect", "%s does not work on objects." % action.display_name, {"type": &"object"})
	var result := {"object": preview}
	if action.spell:
		var cast := _resolve_cell_cast(actor, action, options)
		if not bool(cast.get("allowed", false)):
			return cast
		result["resolution"] = cast["resolution"]
		result["context"] = cast["context"]
	return _allowed(result)


func _apply_object_action(actor: BattleActor, action: CombatAction, options: Dictionary) -> Dictionary:
	var preview: Dictionary = options.get("_object", {})
	var result := {"object": preview.duplicate(true), "effect_id": action.effect_id, "fizzled": false}
	if action.spell:
		var resolution: Dictionary = options.get("_resolution", {})
		if resolution.is_empty():
			var cast := _resolve_cell_cast(actor, action, options)
			if not bool(cast.get("allowed", false)):
				result.merge(cast, true)
				return result
			resolution = cast["resolution"]
		_apply_resolution_writes(actor, actor, resolution, true, &"cast")
		result["resolution"] = resolution
		if bool(resolution.get("fizzled", false)):
			_class_resource_of(actor).on_fizzle(resolution)
			result["fizzled"] = true
			result["message"] = "%s's %s fizzles." % [actor.display_name, action.display_name]
			return result
	var object_id := String(preview.get("object_id", ""))
	match action.effect_id:
		EFFECT_BURNING_STRIKE:
			result["thermal"] = _thermal_hit_object(actor, object_id, int(preview.get("object_damage", 3)))
			result["message"] = "%s kindles %s." % [actor.display_name, String(material.object(object_id).get("label", object_id))]
		EFFECT_DOUSE:
			var doused: Dictionary = material.douse(object_id)
			_emit_event(&"object_doused", actor, null, {"object_id": object_id, "quenched": bool(doused.get("quenched", false))})
			result["doused"] = doused
			result["message"] = "%s douses %s." % [actor.display_name, String(material.object(object_id).get("label", object_id))]
		EFFECT_RECLAIM:
			var claimed: Dictionary = material.reclaim(object_id)
			var restored := _restore_breath(actor, actor, int(claimed.get("yield", 0))) if bool(claimed.get("applied", false)) else 0
			_emit_event(&"object_reclaimed", actor, null, {"object_id": object_id, "restored": restored})
			result["restored"] = restored
			result["message"] = "%s reclaims %s." % [actor.display_name, String(material.object(object_id).get("label", object_id))]
		EFFECT_ROT_THE_BRACE:
			var rotted: Dictionary = material.rot(object_id, int(preview.get("object_damage", 9)))
			_emit_event(&"object_damaged", actor, null, {"object_id": object_id, "damage": int(rotted.get("damage", 0)), "channel": "decay"})
			if bool(rotted.get("collapsed", false)):
				_collapse_object(object_id)
			result["rot"] = rotted
			result["message"] = "%s rots %s." % [actor.display_name, String(material.object(object_id).get("label", object_id))]
		EFFECT_SEVER:
			if String(preview.get("kind", "")) != "line":
				result["severed"] = _sever_note(actor, preview)
				return result
			var line_id := int(preview.get("line_id", 0))
			var line: Dictionary = fire.line_by_id(line_id)
			result["severed"] = fire.remove_line(line_id)
			_emit_event(&"line_severed", actor, null, {"line_id": line_id, "line": line.duplicate(true)})
			_check_holds("severed")
			result["message"] = "%s severs the Firebreak." % actor.display_name
		EFFECT_HOLD_NOTE:
			var hold: Dictionary = preview.duplicate(true)
			hold["since_round"] = round_number
			hold["upkeep_paid"] = false
			_holds[String(actor.combat_id)] = hold
			var note: Dictionary = _note_row(hold)
			if String(hold["kind"]) == "aftertone":
				note["held"] = true
				note["held_by"] = String(actor.combat_id)
			_emit_event(&"note_held", actor, null, {"note": preview.duplicate(true)})
		EFFECT_ANCHOR:
			var note: Dictionary = _note_row(preview)
			note["anchored"] = true
			_emit_event(&"aftertone_anchored", actor, _actor_by_id(String(preview["target_id"])), {"note": preview.duplicate(true)})
	return result


## Authored thermal integrity damage on an object, then eligible ignition (H2: Wet refuses
## ignition, the direct hit still lands). Emits one event per real change.
func _thermal_hit_object(source: BattleActor, object_id: String, damage: int) -> Dictionary:
	var source_id: StringName = source.combat_id if source != null else &""
	var hit: Dictionary = material.thermal_hit(object_id, damage, source_id)
	if int(hit.get("damage", 0)) > 0:
		_emit_event(&"object_damaged", source, null, {"object_id": object_id, "damage": int(hit["damage"]), "channel": "thermal"})
	if bool(hit.get("ignited", false)):
		_emit_event(&"object_ignited", source, null, {"object_id": object_id})
	elif bool(hit.get("applied", false)) and not String(hit.get("ignition_refusal", "")).is_empty():
		_emit_event(&"ignition_refused", source, null, {"object_id": object_id, "reason": String(hit["ignition_refusal"])})
	if bool(hit.get("collapsed", false)):
		_collapse_object(object_id)
	return hit


func _collapse_object(object_id: String) -> void:
	var row := material.object(object_id)
	if row.is_empty():
		return
	_block_object_cell(row.get("cell", Vector2i.ZERO), false)
	_emit_event(&"object_collapsed", null, null, {"object_id": object_id})


## Matrix checkpoint order for material: burn ticks, collapse, Wet countdown, then new
## eligibility (a covering fire line reignites timber whose Wet just ran out). Runs after the
## fire checkpoint, so a line that expired this checkpoint reignites nothing.
func _material_checkpoint(completed_round: int) -> void:
	if material.is_empty():
		return
	for event: Dictionary in material.advance_checkpoint():
		var object_id := String(event.get("object_id", ""))
		var type := StringName(str(event.get("type", "")))
		var payload := event.duplicate(true)
		payload["round"] = completed_round
		if type == &"object_collapsed":
			_collapse_object(object_id)
			continue
		_emit_event(type, _actor_by_id(StringName(str(material.object(object_id).get("burn_source_id", "")))), null, payload)
	if fire.is_empty():
		return
	for row: Dictionary in material.objects.values():
		var cell: Vector2i = row.get("cell", Vector2i.ZERO)
		if MaterialField.can_ignite(row) and fire.is_burning_cell(cell):
			var line: Dictionary = fire.line_at(cell)
			_thermal_hit_object(_actor_by_id(StringName(str(line.get("owner_id", "")))), String(row["id"]), 0)


## ---------------------------------------------------------------------------
## Vekh concealment: Shroud / Eclipse Procession fields, Blinded, Blindside, the Nightfeeder.
## ---------------------------------------------------------------------------


func _create_shroud(actor: BattleActor, center: Vector2i, radius: int, checkpoints: int, moving: bool) -> Dictionary:
	var created: Dictionary = light.create_shroud(actor.combat_id, center, radius, round_number, checkpoints, moving)
	_emit_event(&"shroud_raised", actor, null, {"field": LightField._serialize_field(created.get("field", {}))})
	return created


## A moving shroud (Eclipse Procession) is wherever its owner stands now.
func _shroud_center(field: Dictionary) -> Vector2i:
	if bool(field.get("moving", false)):
		var owner_cell: Variant = _actor_cell(_actor_by_id(StringName(str(field.get("owner_id", "")))))
		if owner_cell is Vector2i:
			return owner_cell as Vector2i
	return field.get("center", Vector2i.ZERO)


func _shroud_covers(field: Dictionary, cell: Vector2i) -> bool:
	return GridMetric.distance(cell, _shroud_center(field)) <= GridMetric.radius(int(field.get("radius", 0)))


## The first shroud raised by the creature's own side that covers its cell, or `{}`.
func _friendly_shroud_over(actor: BattleActor) -> Dictionary:
	if actor == null or light.is_empty():
		return {}
	var at: Variant = _actor_cell(actor)
	if not (at is Vector2i):
		return {}
	for field: Dictionary in light.shrouds():
		var owner := _actor_by_id(StringName(str(field.get("owner_id", ""))))
		if owner == null or owner.side != actor.side:
			continue
		if _shroud_covers(field, at as Vector2i):
			return field
	return {}


func _light_snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for field: Dictionary in light.fields:
		if not LightField.is_shroud(field):
			out.append(LightField._serialize_field(field))
	return out


## Shrouds as the HUD should draw them: moving ones already re-centered on their owner.
func _shroud_snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for field: Dictionary in light.shrouds():
		var drawn := field.duplicate(true)
		drawn["center"] = _shroud_center(field)
		out.append(LightField._serialize_field(drawn))
	return out


func _apply_blinded(target: BattleActor, source_id: StringName) -> Dictionary:
	var refused := _imposition_refused(target, LightField.IMPOSITION_BLINDED, source_id)
	if not refused.is_empty():
		return refused
	var outcome: Dictionary = LightField.apply_blinded(target, source_id)
	if bool(outcome.get("applied", false)):
		_emit_event(&"blinded_applied", _actor_by_id(source_id), target, outcome)
	return outcome


## Open Seam's angle: side or rear at commitment. With no facing on the board the angle is
## free. A Blindside Bite on a Blinded target waives it (the target is treated as flanked).
func _open_seam_angle_ok(actor: BattleActor, target: BattleActor) -> bool:
	if _bite_applies(actor, target):
		return true
	if _flank_warded(target):
		return false
	var facing: Dictionary = _positional_resolution_context(actor, target).get("facing", {})
	return StringName(str(facing.get("id", &"side"))) != &"front"


## A plain Blindside is consumed by the next authored working's commitment (Vekh P row); a
## Bite waits for an Open Seam, which spends it in `_apply_effect_after_attack`.
func _spend_blindside(actor: BattleActor, action: CombatAction) -> void:
	var armed: Dictionary = _blindside.get(String(actor.combat_id), {})
	if armed.is_empty() or bool(armed.get("bite", false)):
		return
	if action.effect_id in [EFFECT_BLINDSIDE, EFFECT_BLINDSIDE_BITE] or action.kind not in [CombatAction.Kind.ATTACK, CombatAction.Kind.CAST, CombatAction.Kind.DEFINING_STRIKE]:
		return
	_blindside.erase(String(actor.combat_id))
	_emit_event(&"blindside_spent", actor, null, {"action_id": String(action.id), "flanked": false})


func _bite_applies(actor: BattleActor, target: BattleActor) -> bool:
	if actor == null or target == null:
		return false
	var armed: Dictionary = _blindside.get(String(actor.combat_id), {})
	return bool(armed.get("bite", false)) and LightField.is_blinded(target)


func blindside_armed(actor: BattleActor) -> Dictionary:
	return (_blindside.get(String(actor.combat_id), {}) as Dictionary).duplicate(true) if actor != null else {}


## Nightfeeder T1 — Fed in the Dark: a Hunger tick cannot be traced to a Vhorr owner whose
## signatures are concealed by their OWN Veil or Shroud. Revelation (Exposed, Lit, a light
## field) always beats the concealment; a Veil or Shroud cast by someone else does not count.
func _fed_in_the_dark(source: BattleActor, entry: Dictionary) -> bool:
	if source == null or StringName(str(entry.get("label", ""))) != &"hunger_dot":
		return false
	if not (_class_resource_of(source) is VhorrHunger):
		return false
	if _is_exposed_now(source):
		return false
	var own_id := String(source.combat_id)
	if LightField.is_veiled(source):
		var veil: Dictionary = source.impositions.get(LightField.IMPOSITION_VEILED, {})
		if String(veil.get("source_id", "")) == own_id:
			return true
	var shroud := _friendly_shroud_over(source)
	return not shroud.is_empty() and String(shroud.get("owner_id", "")) == own_id


## Nightfeeder T3 — Eclipse Feast: before the checkpoint ages the field, every Hunger chain
## the caster owns on a creature standing inside the moving shroud ticks once more. A tick
## is a tick: current Hunger, capped by the resource, kill cause &"dot" (the refund pays).
func _eclipse_feast(completed_round: int) -> void:
	if _feast.is_empty():
		return
	for combat_id: String in _feast.keys():
		var caster := _actor_by_id(StringName(combat_id))
		var field: Dictionary = light.field_by_id(int(_feast[combat_id]))
		_feast.erase(combat_id)
		if caster == null or not caster.is_alive() or field.is_empty():
			continue
		var hunger := _class_resource_of(caster) as VhorrHunger
		if hunger == null:
			continue
		var fed: Array[String] = []
		for entry: Dictionary in _deferred.duplicate():
			if String(entry.get("source_id", "")) != combat_id or StringName(str(entry.get("label", ""))) != &"hunger_dot":
				continue
			for raw: Variant in (entry.get("effect", {}) as Dictionary).get("writes", []):
				if not (raw is Dictionary) or str((raw as Dictionary).get("kind", "")) != "dot":
					continue
				var target := _actor_by_id(StringName(str((raw as Dictionary).get("target_id", ""))))
				if target == null or not target.is_alive() or String(target.combat_id) in fed:
					continue
				var at: Variant = _actor_cell(target)
				if not (at is Vector2i) or not _shroud_covers(field, at as Vector2i):
					continue
				var write := _materialize_write({"kind": "dot", "target_id": String(target.combat_id), "amount": hunger.hunger}, target)
				_apply_resolution_writes(caster, target, {"writes": [write]}, true, &"dot")
				hunger.on_extra_tick(write)
				fed.append(String(target.combat_id))
				_emit_event(&"eclipse_feast_tick", caster, target, {"write": write.duplicate(true), "round": completed_round})
		if not _has_living(enemies):
			_finish(ResultState.VICTORY, &"slain")


## Filed-but-unfired cell workings, for the HUD's marks layer and the Herd's destination rule.
func _marks_snapshot() -> Array[Dictionary]:
	var marks: Array[Dictionary] = []
	for entry: Dictionary in _deferred:
		for raw: Variant in (entry.get("effect", {}) as Dictionary).get("writes", []):
			if not (raw is Dictionary):
				continue
			var write := raw as Dictionary
			var kind := StringName(str(write.get("kind", "")))
			if not _CELL_WRITE_KINDS.has(kind):
				continue
			marks.append({
				"entry_id": int(entry.get("id", 0)),
				"kind": String(kind),
				"label": String(write.get("label", entry.get("label", ""))),
				"source_id": String(entry.get("source_id", "")),
				"cells": FireField.cells_to_data(FireField.cells_from_data(write.get("cells", []))),
				"due_round": int(entry.get("due_round", -1)),
				"due_turn_of": String(entry.get("due_turn_of", "")),
			})
	return marks


func _mark_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for mark: Dictionary in _marks_snapshot():
		for cell: Vector2i in FireField.cells_from_data(mark.get("cells", [])):
			if not cells.has(cell):
				cells.append(cell)
	return cells


func _actor_cell(actor: BattleActor) -> Variant:
	if actor == null:
		return null
	return battlefield.cell_of(actor)


static func _kill_cause_for(action: CombatAction) -> StringName:
	match action.kind:
		CombatAction.Kind.CAST:
			return &"cast"
		CombatAction.Kind.DEFINING_STRIKE:
			return &"defining_strike"
		_:
			return &"attack"



# ─── Seam v2: deferred execution + cancellation (#223 follow-up) ───────────────────────────


## Queues an effect for a later scheduler boundary. `entry` carries `source_id`, `effect`
## (`{"writes": [...]}`), and ONE due term: `due_tick` / `delay_ticks` (charge-time clock,
## `scheduler.tick_count()`) or `due_round` / `delay_rounds` (AP rounds, `round_number`). The
## effect is applied by `_fire_due_deferred()` through `_apply_resolution_writes()` — no second
## executor. Returns the refusal shape or `{allowed, entry}`; the entry is also visible in
## `snapshot().deferred` so the unit plate can show what is pending.
func enqueue_deferred(entry: Dictionary) -> Dictionary:
	if state == State.FINISHED or state == State.IDLE:
		return _blocked(&"battle_not_live", "No live battle to defer into.", {})
	var source_id := StringName(str(entry.get("source_id", "")))
	if source_id.is_empty() or _actor_by_id(source_id) == null:
		return _blocked(&"unknown_source", "Deferred effects need a participating source.", {})
	var effect: Dictionary = entry.get("effect", {}) if entry.get("effect") is Dictionary else {}
	var writes: Variant = effect.get("writes", [])
	if not (writes is Array) or (writes as Array).is_empty():
		return _blocked(&"empty_effect", "A deferred effect needs at least one write.", {})
	var queued := entry.duplicate(true)
	var has_due := false
	if entry.has("delay_ticks"):
		queued["due_tick"] = scheduler.tick_count() + maxi(int(entry["delay_ticks"]), 0)
		has_due = true
	if entry.has("delay_rounds"):
		queued["due_round"] = round_number + maxi(int(entry["delay_rounds"]), 0)
		has_due = true
	if entry.has("due_tick") or entry.has("due_round") or entry.has("due_turn_of"):
		has_due = true
	if not has_due:
		return _blocked(&"no_due_term", "A deferred effect needs due_tick/delay_ticks or due_round/delay_rounds.", {})
	_deferred_sequence += 1
	queued["id"] = _deferred_sequence
	queued["queued_tick"] = scheduler.tick_count()
	queued["queued_round"] = round_number
	_deferred.append(queued)
	_emit_event(&"deferred_queued", _actor_by_id(source_id), null, {"entry": queued.duplicate(true)})
	return _allowed({"entry": queued.duplicate(true)})


func deferred_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in _deferred:
		out.append(entry.duplicate(true))
	return out


## Cancels what `target_id` has in flight on behalf of `requester_id`. `kind`: &"deferred" removes
## the target's queued deferred entries; &"committed" voids its committed-but-unresolved
## scheduler action (a charging Song under charge time) with no refund; &"any" does both. Emits
## `action_cancelled` with what was removed. Refuses with `nothing_to_cancel` when nothing was.
func request_cancel(requester_id: StringName, target_id: StringName, kind: StringName = &"any") -> Dictionary:
	var target := _actor_by_id(target_id)
	if target == null:
		return _blocked(&"unknown_target", "That combatant is not in this battle.", {})
	var cancelled: Array[Dictionary] = []
	var untraceable := 0
	var unjammable := 0
	if kind == &"deferred" or kind == &"any":
		var kept: Array[Dictionary] = []
		var notify: Array[Dictionary] = []
		for entry: Dictionary in _deferred:
			if StringName(str(entry.get("source_id", ""))) == target_id:
				if _fed_in_the_dark(target, entry):
					# Nightfeeder T1: a concealed source cannot be named by the Jam.
					untraceable += 1
					kept.append(entry)
					continue
				if bool(entry.get("unjammable", false)):
					# Public Verdict (#285 slice 3): a Sentence filed beside an ally stands.
					unjammable += 1
					kept.append(entry)
					continue
				cancelled.append(entry.duplicate(true))
				notify.append(entry.duplicate(true))
			else:
				kept.append(entry)
		_deferred = kept
		# Notified AFTER the queue is replaced, so a resource may queue a follow-up here (Slow
		# Rot's lingering tick) without the reassignment above discarding it.
		for entry: Dictionary in notify:
			_class_resource_of(target).on_deferred_cancelled(entry, requester_id)
	if kind == &"committed" or kind == &"any":
		if _resolving and target == active_actor():
			# The target's action is mid-delivery and its commit is still unreleased.
			if kind == &"committed":
				return _blocked(&"resolving", "%s is mid-resolution; its commit cannot be voided now." % target.display_name, {"kind": "committed"})
		else:
			var voided := scheduler.cancel_committed(target, false)
			if bool(voided.get("allowed", false)):
				cancelled.append({"kind": "committed", "target_id": String(target_id), "ct_refunded": int(voided.get("ct_refunded", 0))})
	if cancelled.is_empty():
		if untraceable > 0:
			return _blocked(
				&"source_untraceable", "%s's Hunger cannot be traced while its source is concealed." % target.display_name,
				{"kind": String(kind), "untraceable": untraceable},
			)
		if unjammable > 0:
			return _blocked(
				&"verdict_public", "%s's Sentence was filed in public; it cannot be Jammed." % target.display_name,
				{"kind": String(kind), "unjammable": unjammable},
			)
		return _blocked(&"nothing_to_cancel", "%s has nothing in flight." % target.display_name, {"kind": String(kind)})
	var payload := {"requester_id": String(requester_id), "kind": String(kind), "cancelled": cancelled.duplicate(true)}
	var log: Dictionary = _jam_log.get(String(requester_id), {})
	if int(log.get("round", -1)) != round_number:
		log = {"round": round_number, "targets": []}
	if not (log["targets"] as Array).has(String(target_id)):
		(log["targets"] as Array).append(String(target_id))
	_jam_log[String(requester_id)] = log
	_emit_event(&"action_cancelled", _actor_by_id(requester_id), target, payload)
	return _allowed(payload)


func actor_by_id(combat_id: StringName) -> BattleActor:
	return _actor_by_id(combat_id)


func has_living_enemies() -> bool:
	return _has_living(enemies)


## `upcoming` is the actor whose turn is about to begin (null on an AP continuation), the
## third due term: `due_turn_of` fires at the start of that combatant's next scheduled turn.
func _deferred_is_due(entry: Dictionary, upcoming: BattleActor = null) -> bool:
	if entry.has("due_tick") and scheduler.tick_count() >= int(entry["due_tick"]):
		return true
	if entry.has("due_round") and round_number >= int(entry["due_round"]):
		return true
	if entry.has("due_turn_of") and upcoming != null and String(upcoming.combat_id) == str(entry["due_turn_of"]):
		return true
	return false


## Fires every due entry, oldest first, each through `_apply_resolution_writes()`. Fires even
## when the source is down — a Ledger entry outlives its author — and skips writes whose target
## has left the battle. Ends the battle if a fired write empties a side.
func _fire_due_deferred(upcoming: BattleActor = null) -> void:
	if _deferred.is_empty():
		return
	var pending: Array[Dictionary] = []
	var due: Array[Dictionary] = []
	for entry: Dictionary in _deferred:
		if _deferred_is_due(entry, upcoming):
			due.append(entry)
		else:
			pending.append(entry)
	_deferred = pending
	for entry: Dictionary in due:
		_apply_deferred_entry(entry)
	if not _has_living(allies):
		_finish(ResultState.DEFEAT, &"defeat")
	elif not _has_living(enemies):
		_finish(ResultState.VICTORY, &"slain")


func _apply_deferred_entry(entry: Dictionary) -> void:
	var source := _actor_by_id(StringName(str(entry.get("source_id", ""))))
	var applied: Array[Dictionary] = []
	var effect: Dictionary = entry.get("effect", {})
	for raw: Variant in effect.get("writes", []):
		if not (raw is Dictionary):
			continue
		var write := raw as Dictionary
		if _CELL_WRITE_KINDS.has(StringName(str(write.get("kind", "")))):
			# Cell workings address the board, not a combatant. They fire even if their source
			# is down (a filed Firebreak still ignites); the write itself decides tethers.
			var board_write := write.duplicate(true)
			board_write["source_id"] = String(entry.get("source_id", ""))
			var board_actor := source if source != null else _first_living(allies + enemies)
			if board_actor != null:
				_apply_resolution_writes(board_actor, board_actor, {"writes": [board_write]}, true, &"deferred")
				applied.append(board_write)
			continue
		var target := _actor_by_id(StringName(str(write.get("target_id", ""))))
		if target == null:
			continue
		var materialized := _materialize_write(write, target)
		# Breath writes address the recipient; damage still attributes its source.
		var actor := target if str(write.get("kind", "")) == "breath" or source == null else source
		_apply_resolution_writes(actor, target, {"writes": [materialized]}, true, &"deferred")
		applied.append(materialized)
	var fired := entry.duplicate(true)
	fired["applied"] = applied
	_emit_event(&"deferred_effect_fired", source, null, {"entry": fired.duplicate(true)})
	if source != null:
		_class_resource_of(source).on_deferred_fired(fired)


func _settle_due_breath_refunds() -> void:
	var pending: Array[Dictionary] = []
	var refunds: Array[Dictionary] = []
	for entry: Dictionary in _deferred:
		var writes: Array = (entry.get("effect", {}) as Dictionary).get("writes", [])
		var only_breath := not writes.is_empty()
		for raw: Variant in writes:
			if not raw is Dictionary or str(raw.get("kind", "")) != "breath":
				only_breath = false
				break
		if only_breath and _deferred_is_due(entry):
			refunds.append(entry)
		else:
			pending.append(entry)
	_deferred = pending
	for entry: Dictionary in refunds:
		_apply_deferred_entry(entry)


## Turns a queued write (`delta` or `amount`, no before/after) into the same shape Resolution
## emits, from LIVE state at fire time. `hp`/`dot` amounts are HP lost; `breath` is a gain;
## `soul_meter`/`tile_state` must already carry `after`.
func _materialize_write(write: Dictionary, target: BattleActor) -> Dictionary:
	var out := write.duplicate(true)
	out["target_id"] = String(target.combat_id)
	match StringName(str(write.get("kind", ""))):
		&"hp", &"dot":
			var loss := absi(int(write.get("amount", -int(write.get("delta", 0)))))
			out["before"] = target.hp
			out["after"] = maxi(target.hp - loss, 0)
			out["delta"] = int(out["after"]) - target.hp
		&"breath":
			var gain := int(write.get("amount", write.get("delta", 0)))
			out["before"] = target.breath
			out["after"] = maxi(target.breath + gain, 0)
			out["delta"] = int(out["after"]) - target.breath
	return out

## Model-level persistence for the additive `class_resources` save key (no schema bump).
## Keyed by combat id; Null resources are skipped.
func class_resources_to_dict() -> Dictionary:
	var result := {}
	for actor: BattleActor in allies + enemies:
		var resource := _class_resource_of(actor)
		if resource.is_null():
			continue
		result[String(actor.combat_id)] = resource.to_dict()
	# Seam v2: the deferred queue rides in this same dict under a reserved key (only when
	# non-empty), so the save format gains no top-level key and older saves restore an empty queue.
	if not _deferred.is_empty():
		result[DEFERRED_SAVE_KEY] = {"sequence": _deferred_sequence, "entries": deferred_entries()}
	if not fire.is_empty() or not fire.hazard_round.is_empty():
		result[FIRE_SAVE_KEY] = fire.to_dict()
	if not light.is_empty():
		result[LIGHT_SAVE_KEY] = light.to_dict()
	if not _jam_log.is_empty():
		result[JAMS_SAVE_KEY] = _jam_log.duplicate(true)
	if not _blindside.is_empty() or not _feast.is_empty():
		result[VEKH_SAVE_KEY] = {"blindside": _blindside.duplicate(true), "feast": _feast.duplicate(true)}
	var ancestry_state := {
		"table_fed": _table_fed, "used": _signature_used, "ready": _signature_ready,
		"settled": _settled, "palm_wards": _palm_wards, "greed": _greed_marks, "fading": _fading_spent,
		"doors": _door_holds, "faces": _another_face, "scar": _scar_spent, "shape": _shape_spent,
		"lines": _line_holders,
		"build": _build_spent,
	}
	for part: String in ancestry_state.keys():
		if (ancestry_state[part] as Dictionary).is_empty():
			ancestry_state.erase(part)
	if not ancestry_state.is_empty():
		result[ANCESTRY_SAVE_KEY] = ancestry_state.duplicate(true)
	if not material.is_empty():
		result[MATERIALS_SAVE_KEY] = material.to_dict()
	if not _holds.is_empty():
		result[HOLDS_SAVE_KEY] = _holds.duplicate(true)
	var impositions: Dictionary = {}
	for actor: BattleActor in allies + enemies:
		if not actor.impositions.is_empty():
			impositions[String(actor.combat_id)] = actor.impositions.duplicate(true)
	if not impositions.is_empty():
		result[IMPOSITIONS_SAVE_KEY] = impositions
	return result


func restore_class_resources(data: Dictionary) -> void:
	# Legacy saves have no holds; clear the current section before replacing it.
	for holder_id: String in _holds.keys():
		release_hold(holder_id, "restore")
	for actor: BattleActor in allies + enemies:
		var entry: Variant = data.get(String(actor.combat_id), null)
		if entry is Dictionary:
			actor.class_resource = ClassResourceRegistry.from_dict(entry)
			# A save from before #285 slice 2 carries no perks; read them off the member. Set
			# directly, not through apply_perks(): restored state must not be reset.
			if not (entry as Dictionary).has("perk_ids") and actor.source_member != null:
				actor.class_resource.perk_ids = actor.source_member.perk_ids.duplicate()
			# Likewise a save from before the patron measure (calling-and-measures S1): set
			# directly, so restored state is not reset to a fresh start.
			if not (entry as Dictionary).has("measure_value") and actor.source_member != null:
				actor.class_resource.measure_value = ClassCatalog.patron_measure_value(actor.source_member)
			actor.class_resource.owner_id = actor.combat_id
			actor.class_resource.host = self
	var queue: Variant = data.get(DEFERRED_SAVE_KEY, {})
	if queue is Dictionary:
		_deferred.clear()
		for raw: Variant in (queue as Dictionary).get("entries", []):
			if raw is Dictionary:
				_deferred.append((raw as Dictionary).duplicate(true))
		_deferred_sequence = maxi(int((queue as Dictionary).get("sequence", 0)), _deferred_sequence)
	var fire_data: Variant = data.get(FIRE_SAVE_KEY, null)
	if fire_data is Dictionary:
		fire.from_dict(fire_data as Dictionary)
	var light_data: Variant = data.get(LIGHT_SAVE_KEY, null)
	if light_data is Dictionary:
		light.from_dict(light_data as Dictionary)
	var jams: Variant = data.get(JAMS_SAVE_KEY, null)
	if jams is Dictionary:
		_jam_log = (jams as Dictionary).duplicate(true)
	var materials: Variant = data.get(MATERIALS_SAVE_KEY, null)
	if materials is Dictionary:
		material.from_dict(materials as Dictionary)
		for row: Dictionary in material.objects.values():
			_block_object_cell(row.get("cell", Vector2i.ZERO), not bool(row.get("ruined", false)))
	var vekh: Variant = data.get(VEKH_SAVE_KEY, {})
	if vekh is Dictionary:
		_blindside = ((vekh as Dictionary).get("blindside", {}) as Dictionary).duplicate(true)
		_feast = ((vekh as Dictionary).get("feast", {}) as Dictionary).duplicate(true)
	var ancestry_state: Variant = data.get(ANCESTRY_SAVE_KEY, {})
	if ancestry_state is Dictionary:
		var saved := ancestry_state as Dictionary
		_table_fed = (saved.get("table_fed", {}) as Dictionary).duplicate(true)
		_signature_used = (saved.get("used", {}) as Dictionary).duplicate(true)
		_signature_ready = (saved.get("ready", {}) as Dictionary).duplicate(true)
		_settled = (saved.get("settled", {}) as Dictionary).duplicate(true)
		_palm_wards = (saved.get("palm_wards", {}) as Dictionary).duplicate(true)
		_greed_marks = (saved.get("greed", {}) as Dictionary).duplicate(true)
		_fading_spent = (saved.get("fading", {}) as Dictionary).duplicate(true)
		_door_holds = (saved.get("doors", {}) as Dictionary).duplicate(true)
		_line_holders = (saved.get("lines", {}) as Dictionary).duplicate(true)
		_another_face = (saved.get("faces", {}) as Dictionary).duplicate(true)
		_scar_spent = (saved.get("scar", {}) as Dictionary).duplicate(true)
		_shape_spent = (saved.get("shape", {}) as Dictionary).duplicate(true)
		_build_spent = (saved.get("build", {}) as Dictionary).duplicate(true)
	for actor: BattleActor in allies + enemies:
		actor.signature_defense_bonus = (
			AncestryKits.SETTLE_DEFENSE if _settled.has(String(actor.combat_id)) else 0
		)
	var impositions: Variant = data.get(IMPOSITIONS_SAVE_KEY, {})
	if impositions is Dictionary:
		for actor: BattleActor in allies + enemies:
			var row: Variant = (impositions as Dictionary).get(String(actor.combat_id), null)
			if row is Dictionary:
				actor.impositions = (row as Dictionary).duplicate(true)
	var holds: Variant = data.get(HOLDS_SAVE_KEY, {})
	if holds is Dictionary:
		_holds = (holds as Dictionary).duplicate(true)
		for holder_id: String in _holds:
			var hold: Dictionary = _holds[holder_id]
			var note: Dictionary = _note_row(hold)
			if String(hold.get("kind", "")) == "aftertone" and not note.is_empty():
				note["held"] = true
				note["held_by"] = holder_id
	_check_holds()


## FR-802 (globals/stable_ids.gd). Builds `BattleActor.combat_id` from stable inputs only —
## `encounter_id` (if the caller has one), `archetype_id`, and the actor's ordinal position
## within its side's array — never from `get_instance_id()` or allocation order. Two runs with
## identical `ally_group`/`enemy_group`/`encounter_id` inputs therefore produce identical ids,
## and the trailing ordinal guarantees uniqueness even when two combatants share both
## `display_name` and `archetype_id` (e.g. two Bog Wights). Must run before
## `battlefield.setup()` (see `start()`) so the battlefield never sees an unassigned id.
func _assign_combat_ids(
	group: Array[BattleActor], prefix: StringName, encounter_id: StringName = &""
) -> void:
	for i in group.size():
		_assign_combat_id(group[i], prefix, encounter_id, i)


func _assign_combat_id(
	actor: BattleActor, prefix: StringName, encounter_id: StringName, ordinal: int
) -> void:
	# Set the side BEFORE the already-assigned check below. An actor reused across battles
	# keeps its combat_id and would otherwise skip the body entirely and end up with no
	# side, which reads to a scheduler as "on neither side" and drops it from the order.
	actor.side = prefix
	if not actor.combat_id.is_empty():
		return
	var parts: Array[String] = [String(prefix)]
	if not String(encounter_id).is_empty():
		parts.append(String(encounter_id))
	var archetype := String(actor.archetype_id)
	if not archetype.is_empty() and StableIds.is_valid(StableIds.ACTOR, archetype):
		parts.append(archetype)
	parts.append(str(ordinal))
	var candidate := "-".join(parts)
	var record := StableIds.actor(candidate)
	actor.combat_id = StringName(record.get("id", candidate))


func _has_living(group: Array[BattleActor]) -> bool:
	return _first_living(group) != null


func _living_count(group: Array[BattleActor]) -> int:
	var count := 0
	for actor in group:
		if actor.is_alive():
			count += 1
	return count


## The actor's own side (combat polish 2026-11-02): side words in shared rules are relative to
## who acts, so a class-kit enemy's "ally" is another enemy. A combatant on neither list is
## treated as the player's side, as before.
func _friends_of(actor: BattleActor) -> Array[BattleActor]:
	return enemies if actor != null and enemies.has(actor) else allies


func _foes_of(actor: BattleActor) -> Array[BattleActor]:
	return allies if actor != null and enemies.has(actor) else enemies


## Only the player's side spends the Soul Gauge (game-identity ruling 3: it is the player's
## soul). A class-kit enemy pays Breath alone.
func _pays_soul(actor: BattleActor) -> bool:
	return actor == null or not enemies.has(actor)


func _first_living(group: Array[BattleActor]) -> BattleActor:
	for actor in group:
		if actor.is_alive():
			return actor
	return null


func _next_living_index(group: Array[BattleActor], after: int) -> int:
	for i in range(after + 1, group.size()):
		if group[i].is_alive():
			return i
	return -1


static func _allowed(extra: Dictionary = {}) -> Dictionary:
	var result := {
		"allowed": true,
		"blocked_by": &"",
		"nearest_unblock": {},
		"message": "",
	}
	result.merge(extra, true)
	return result


## Wraps a KitGate refusal in the controller's refusal shape.
static func _kit_blocked(refusal: Dictionary) -> Dictionary:
	return _blocked(
		StringName(refusal["blocked_by"]), str(refusal["message"]), refusal["nearest_unblock"]
	)


static func _blocked(
	blocked_by: StringName, message: String, nearest_unblock: Dictionary
) -> Dictionary:
	return {
		"allowed": false,
		"blocked_by": blocked_by,
		"nearest_unblock": nearest_unblock.duplicate(true),
		"message": message,
	}
