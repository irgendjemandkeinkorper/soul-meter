extends Node
## Party turn combat around the Balance Gauge. Encounter composition,
## contextual resolutions, and their consequences come from generated data.
##
## Every fight runs charge time (#604). Contextual actions that authored no price get
## `context_resolution_ap_cost`, which `CombatRules.charge_cost_for()` turns into their charge
## price; all turn authority and live pricing stay behind `TurnScheduler`.

signal battle_started
signal turn_resolved
signal balance_changed(value: int)
signal battle_ended(result: BattleResult)
signal combat_event(event: CombatEvent)
signal speech_requested(dialogue_path: String, dialogue_start: String)
## Same-map combat D5. A session is one continuous fight on the loaded field, opened by an
## alert rather than by an encounter id, and grown by `admit()` while it runs.
signal session_ended(result: BattleResult)
## #610: a hostile joined the running ambient fight. Emitted once per joiner, from `admit()`; the
## foe that opened the fight and a repeated alert are not joins.
signal hostile_admitted(admission: SessionAdmission)

const ACTION_STRIKE := &"strike"
const ACTION_GUARD := &"guard"
const ACTION_STABILIZE := &"stabilize"
const ACTION_DEFINITION := &"definition"
const ACTION_PARADOX := &"paradox"
const ACTION_SPEECH := &"speech-seam"
const OUTCOME_DEFEAT := &"defeat"
const OUTCOME_FLED := &"fled"
## SR7: the share of the party's gp a lost ambient fight takes. PROVISIONAL, proposed for
## owner item 5 (Breath and Soul numbers).
const AMBIENT_DEFEAT_COIN_SHARE := 0.10
var allies: Array[BattleActor] = []
var enemies: Array[BattleActor] = []
var active_ally_index := 0
var target_enemy_index := 0
var balance := 0
var enemy_rounds := 0
var last_message := ""
var ended := false
var encounter_id: StringName = &""
var last_result: BattleResult
var controller: CombatController
## #223: class-resource state loaded from a save before a controller exists. Applied (and
## cleared) by the next `start()`; `{}` means "nothing to restore".
var _pending_class_resources: Dictionary = {}
## True between `start_session()`/`start_set_piece()` and the fight ending. Anything that used
## to test `get_tree().paused` to mean "a battle is running" tests this instead (F0 D3).
var session_active := false
var _session_field: FieldMap
var _session_hostiles: Dictionary = {}  ## StringName (combat_id) -> Hostile
## Hostiles Battle itself spawned for a set-piece (#281 D5). They exist only for the fight and
## are freed with the session; authored hostiles are never in this list.
var _spawned_hostiles: Array[Hostile] = []
## Set between `start_set_piece()` entering `start()` and the battlefield being built, so the
## field-grid model seats the party where it stands and the enemies across from it.
var _set_piece_pending: bool = false
## Owner item 64 (b), 2026-12-11: true while a journey ambush is fought. An ambush is not the
## field's placed group: it never reads or writes the field's flags (defeated, consequence,
## outcome), so it cannot clear a placed vanguard, and a repeat pays its kill XP.
var _ambush: bool = false
## Owner item 89 (a), 2026-12-21: this journey fight is an AMBUSH proper, the slip-past failed by
## EncounterDirector.AMBUSH_MARGIN or more and nobody has Ear for Trouble. The enemies open with a
## full charge bar (`CombatController.caught_unaware`). Set by `start_set_piece` for its one
## `start()`, then cleared.
var _caught_unaware: bool = false
var _set_piece_seats: Array[Vector2i] = []
## Why the set-piece being started could not seat everyone by the party; "" when it could, or
## when the field has no placed party. `start()` stops on it and `start_set_piece` refuses.
var _set_piece_seat_failure := ""
## PROVISIONAL: where a set-piece's enemies are seated when the encounter authors no cells of
## its own (authored set-piece cells are #348's contract). The first enemy stands this many
## grid steps to the player's right on screen, so the two read side by side rather than one
## drawn over the other; each further enemy stands SET_PIECE_ENEMY_ROW_STEPS below the last.
const SET_PIECE_ENEMY_SCREEN_STEPS := 2
const SET_PIECE_ENEMY_ROW_STEPS := 2
## Grid fallback when the field has no IsoGrid to project screen directions through.
const SET_PIECE_ENEMY_OFFSET := Vector2i(3, 0)
## True only for an ambient `start_session()` fight. A set-piece is also a session, but it
## keeps its authored encounter ledger; the per-group ledger and the flee rule below are the
## ambient path's (F0 D7).
var _ambient_session := false
## D7 (ruled 2026-09-04, ratified by the owner 2026-10-22, #506): an ambient session ends FLED
## once no living hostile has had any party member inside `alert_radius × FLEE_RADIUS_FACTOR`
## for FLEE_MEASURES consecutive measures. Set pieces stay committed. `alert_radius` itself is
## still PROVISIONAL (balance pass).
const FLEE_RADIUS_FACTOR := 1.5
const FLEE_MEASURES := 2
var _measures_out_of_reach := 0
var _resolved_groups: Dictionary = {}  ## StringName (group_id) -> true once its ledger fired
## Ambient sessions only (#652). A field fight carries no encounter definition, so an authored
## group's resolution actions (the Bloodbellow's named and released routes) come from that
## group's own `EncounterCatalog` row when its first member joins. Action id -> CombatAction,
## and action id -> the group it resolves.
var _group_context_actions: Dictionary = {}
var _context_action_groups: Dictionary = {}
## The group a RESOLUTION action was just submitted for. `_finish_ambient()` resolves it with
## that action's outcome; empty outside that one `use_action()` call.
var _resolving_group: StringName = &""
var _session_spoils: Array[Dictionary] = []
var _session_xp := 0
var _session_levels: Dictionary = {}  ## member id -> levels gained, summed across groups
## #612: StringName (combat_id) -> Hostile for each field body kneeling in surrender until the
## party spares or finishes it. Outlives the session: the choice can come after the fight is won.
var _kneeling_hostiles: Dictionary = {}
var last_speech_check: Dictionary = {}
var last_speech_option: StringName = &""
var last_speech_succeeded := false

var BALANCE_MIN: int:
	get:
		return CombatIdentityCatalog.balance_minimum()
var BALANCE_MAX: int:
	get:
		return CombatIdentityCatalog.balance_maximum()
var EXTREME_THRESHOLD: int:
	get:
		for band: Dictionary in CombatIdentityCatalog.balance_bands():
			var effects: Variant = band.get("effects", {})
			if effects is Dictionary and int(effects.get("damage_bonus", 0)) > 0:
				return mini(abs(int(band.get("minimum", 0))), abs(int(band.get("maximum", 0))))
		return 0
var _combat_history: Array[CombatEvent] = []

var player: BattleActor:
	get:
		return current_ally()
var enemy: BattleActor:
	get:
		return enemies[0] if not enemies.is_empty() else null

var _definition: Dictionary = {}


func start(encounter: Variant) -> void:
	_release_field_grid()
	_set_piece_seat_failure = ""
	_combat_history.clear()
	allies.clear()
	enemies.clear()
	_definition.clear()
	encounter_id = &""
	last_speech_check.clear()
	last_speech_option = &""
	last_speech_succeeded = false
	for i in GameState.party.size():
		allies.append(BattleActor.from_party_member(GameState.party[i], i))
	if allies.is_empty():
		allies.append(BattleActor.new())
	if encounter is StringName or encounter is String:
		encounter_id = StringName(encounter)
		_definition = EncounterCatalog.definition(encounter_id)
		enemies = EncounterCatalog.make_actors(encounter_id)
	elif encounter is BattleActor:
		enemies.append(encounter)
	elif encounter is Array:
		for actor in encounter:
			if actor is BattleActor:
				enemies.append(actor)
	_prepare_enemy_knowledge()
	active_ally_index = _next_living_index(allies, -1)
	target_enemy_index = _next_living_index(enemies, -1)
	balance = 0
	enemy_rounds = 0
	last_message = "The field hangs in balance."
	ended = enemies.is_empty()
	last_result = null
	if ended:
		push_error("Cannot start an empty encounter: %s" % encounter_id)
		return
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	var battlefield := _battlefield_for_definition(rules)
	if not _set_piece_seat_failure.is_empty():
		# A set-piece that cannot seat everyone by the party does not open (2026-11-04). The
		# model's default seats lie off the map: the 5v5 demo fought from them beside the
		# Wayhouse ran thousands of turns and grew past 7 GB instead of failing.
		if battlefield is GridBattlefieldModel:
			(battlefield as GridBattlefieldModel).release_field_grid()
		ended = true
		push_error(
			"Encounter '%s' cannot seat its fighters by the party: %s"
			% [encounter_id, _set_piece_seat_failure]
		)
		return
	_lapse_kneeling()
	controller = CombatController.new()
	controller.event_emitted.connect(_on_combat_event)
	controller.battle_finished.connect(_on_controller_finished)
	controller.configure(
		available_actions(true),
		battlefield,
		rules,
		null,
		_casting_abilities(),
	)
	controller.configure_agreement_integrity(_agreement_integrity())
	# An authored encounter's battlefield is not the field's cell space, so it samples no zone.
	controller.configure_accord_sampler(
		_sample_accord.bind(null, controller.agreement_integrity)
	)
	var weather_default := _weather_for_start()
	if weather_default != &"":
		var weather_result := controller.configure_weather(weather_default)
		if not bool(weather_result.get("allowed", false)):
			push_warning(
				"Encounter '%s' authors unknown weather '%s'; battle starts calm."
				% [encounter_id, weather_default]
			)
	controller.autoplay_allies = bool(_definition.get("autoplay", false))
	controller.even_sides = bool(_definition.get("even_sides", false))
	controller.fight_seed = FightDice.draw()
	controller.caught_unaware = _caught_unaware
	controller.start(allies, enemies, encounter_id)
	if not _pending_class_resources.is_empty():
		controller.restore_class_resources(_pending_class_resources)
		_pending_class_resources.clear()
	battle_started.emit()
	balance_changed.emit(balance)


## Opens an ambient same-map session on the loaded field (F0 D5). `first` is the hostile whose
## alert was accepted — hop 0 of the fight. No deployment screen opens; the party fights from
## where it is standing, resolved by F0 ruling 4.
##
## Refusal is atomic. Every check and the whole placement query run before a single actor,
## cell or grid flag is touched, so a caller that gets `allowed: false` back is looking at a
## field in exactly the state it was in before the call.
func start_session(field: FieldMap, first: Hostile) -> Dictionary:
	if session_active:
		return admit(first)
	_ambush = false
	if field == null:
		return _session_refusal(&"field_map", &"field_map", "Combat requires a loaded field map.")
	var access := can_fight_here(field)
	if not bool(access.get("allowed", false)):
		return access
	if first == null or first.state == Hostile.State.DOWNED:
		return _session_refusal(
			&"composition", &"present_combatant", "A session needs a living hostile to open it."
		)
	var hostile_actor := first.battle_actor()
	if hostile_actor == null:
		return _session_refusal(
			&"composition", &"present_combatant", "That hostile has no battle actor."
		)

	var rules := _session_rules()
	var model := GridBattlefieldModel.new()
	model.configure(rules)
	model.build_grid(field.ground(), field.blocking())

	var live_cells := field.party_cells()
	if live_cells.is_empty():
		model.release_field_grid()
		first.refuse_alert()
		return _session_refusal(
			&"field_map", &"party_placed", "The field has no placed party to seat."
		)
	var party := _session_party()
	var desired: Array[Vector2i] = []
	for index in party.size():
		# A follower that has not synced yet inherits the last known cell; ruling 4's overlap
		# pass is exactly what turns that stack back into distinct seats.
		desired.append(live_cells[mini(index, live_cells.size() - 1)])
	var placement := model.resolve_placement(desired)
	if not bool(placement.get("allowed", false)):
		model.release_field_grid()
		first.refuse_alert()
		return placement
	var seats: Array = placement.get("cells", [])

	var initial: Dictionary = {}
	for index in party.size():
		initial[party[index]] = seats[index]
	# The hostile stands where the scene put it. Duplicate and impassable cells are refused
	# here, which is also what stops the party from being seated on top of it.
	initial[hostile_actor] = first.sync_cell()
	var configured := model.configure_initial_cells(initial)
	if not bool(configured.get("allowed", false)):
		model.release_field_grid()
		first.refuse_alert()
		return configured

	# Past this line the session is committed.
	_release_field_grid()
	_combat_history.clear()
	_definition = {"battlefield": "grid"}
	encounter_id = &""
	last_speech_check.clear()
	last_speech_option = &""
	last_speech_succeeded = false
	allies = party
	enemies = [hostile_actor]
	_prepare_enemy_knowledge()
	active_ally_index = _next_living_index(allies, -1)
	target_enemy_index = 0
	balance = 0
	enemy_rounds = 0
	last_message = "Steel comes out where you stand."
	ended = false
	last_result = null

	_lapse_kneeling()
	controller = CombatController.new()
	controller.event_emitted.connect(_on_combat_event)
	controller.battle_finished.connect(_on_controller_finished)
	controller.configure(
		available_actions(true), model, rules, null, _casting_abilities()
	)
	controller.configure_agreement_integrity(_agreement_integrity())
	# Same-map combat: the battle grid IS the field grid (`build_grid(field.ground(), ...)`), so
	# the caster's cell is a FieldMap cell and `field.accord_at()` answers for it.
	controller.configure_accord_sampler(
		_sample_accord.bind(field, controller.agreement_integrity)
	)
	var weather := field.weather_default()
	if weather != &"":
		var weather_result := controller.configure_weather(weather)
		if not bool(weather_result.get("allowed", false)):
			push_warning("Field authors unknown weather '%s'; the session starts calm." % weather)
	controller.fight_seed = FightDice.draw()
	controller.caught_unaware = _caught_unaware
	controller.start(allies, enemies, encounter_id)
	if not _pending_class_resources.is_empty():
		controller.restore_class_resources(_pending_class_resources)
		_pending_class_resources.clear()

	session_active = true
	_ambient_session = true
	_session_field = field
	controller.call_alerter = _call_neighbours
	_session_hostiles.clear()
	_resolved_groups.clear()
	_clear_group_context_actions()
	_session_spoils = []
	_session_xp = 0
	_session_levels = {}
	_measures_out_of_reach = 0
	_track_session_hostile(first, hostile_actor)
	field.seat_party(seats)
	if not field.hostile_alerted.is_connected(_on_field_hostile_alerted):
		field.hostile_alerted.connect(_on_field_hostile_alerted)
	if not field.tree_exiting.is_connected(_on_session_field_exiting):
		field.tree_exiting.connect(_on_session_field_exiting)
	battle_started.emit()
	balance_changed.emit(balance)
	# `seats`/`first_cell` report what the session was OPENED on. Positions move the moment the
	# scheduler drives, so a caller that wants the entry placement has to be told it.
	return _session_allowed({
		"combat_id": String(hostile_actor.combat_id),
		"seats": seats,
		"first_cell": initial[hostile_actor],
	})


## Seats one more hostile in the session that is already running. Idempotent: the alert that
## calls this can fire more than once for the same mob, and a chain hop can reach one the
## party already dragged in. Refusal returns the hostile to IDLE under a cooldown so a pocket
## with no room cannot re-refuse on every frame (F0 ruling 4).
func admit(hostile: Hostile) -> Dictionary:
	if not session_active or controller == null:
		return _session_refusal(
			&"battle_not_live", &"live_session", "There is no live session to admit into."
		)
	if hostile == null:
		return _session_refusal(
			&"composition", &"present_combatant", "There is no hostile to admit."
		)
	if hostile.state == Hostile.State.DOWNED:
		return _session_refusal(&"composition", &"living_combatant", "That hostile is down.")
	var actor := hostile.battle_actor()
	if actor == null:
		return _session_refusal(
			&"composition", &"present_combatant", "That hostile has no battle actor."
		)
	if _session_hostiles.has(actor.combat_id) and _session_hostiles[actor.combat_id] == hostile:
		return _session_allowed({
			"already_admitted": true, "combat_id": String(actor.combat_id)
		})
	var result := controller.admit(actor, hostile.sync_cell(), &"enemy")
	if not bool(result.get("allowed", false)):
		hostile.refuse_alert()
		return result
	_track_session_hostile(hostile, actor)
	_prepare_enemy_knowledge([actor])
	hostile_admitted.emit(SessionAdmission.of(actor, controller.scheduler))
	return result


## An authored encounter, fought on the field it is handed (#281 D5). The grid is the field's,
## the party is seated where it stands with the enemies across from it (`_seat_set_piece`),
## and every encounter enemy gets a Hostile body spawned for the fight
## (`_spawn_set_piece_hostiles`). Whether deployment opens afterwards is the caller's call.
## Owner 2026-11-02 (item 33, "drop it on the map"): a fight on a map starts where everyone
## stands, so the Trial Hall and the class demo send `enter_battle` like a journey ambush; the
## `enter_set_piece` deployment chain stays in the chart, unused by on-map fights. Either way
## everything that reads `session_active` sees a set-piece the same way it sees an ambient
## fight. `start(encounter_id)` stays underneath as the internal composition builder; no game
## scene calls it directly.
func start_set_piece(
	field: FieldMap, encounter: StringName, ambush: bool = false, caught_unaware: bool = false
) -> Dictionary:
	if field == null:
		return _session_refusal(&"field_map", &"field_map", "Combat requires a loaded field map.")
	var access := can_fight_here(field, true)
	if not bool(access.get("allowed", false)):
		return access
	if session_active:
		# A set-piece requested over a live session (a keeper fight requested while the warden
		# still stands) replaces it; ending the old one first is what frees its spawned bodies.
		_end_session(null)
	_session_field = field
	_set_piece_pending = true
	_set_piece_seats = []
	_ambush = ambush
	_caught_unaware = ambush and caught_unaware
	start(encounter)
	_caught_unaware = false
	_set_piece_pending = false
	if not _set_piece_seat_failure.is_empty():
		var why := _set_piece_seat_failure
		_set_piece_seat_failure = ""
		_session_field = null
		_ambush = false
		return _session_refusal(
			&"seating", &"open_ground", "There is no open ground here to seat both sides (%s)." % why
		)
	if ended:
		_session_field = null
		_ambush = false
		if last_result != null:
			# The fight was fought: an ambush downed the party before anyone in it acted.
			# `battle_ended` has already gone out, so there is no session left to open.
			return _session_allowed({"encounter_id": String(encounter), "finished": true})
		return _session_refusal(
			&"composition", &"present_combatant", "That encounter has no living enemies."
		)
	session_active = true
	_ambient_session = false
	_session_hostiles.clear()
	_resolved_groups.clear()
	_clear_group_context_actions()
	_measures_out_of_reach = 0
	_spawn_set_piece_hostiles(field)
	if not _set_piece_seats.is_empty():
		field.seat_party(_set_piece_seats)
	if not field.hostile_alerted.is_connected(_on_field_hostile_alerted):
		field.hostile_alerted.connect(_on_field_hostile_alerted)
	if not field.tree_exiting.is_connected(_on_session_field_exiting):
		field.tree_exiting.connect(_on_session_field_exiting)
	return _session_allowed({"encounter_id": String(encounter)})


## #281 D5: a set-piece has no authored field nodes, so Battle gives every encounter enemy one:
## a Hostile that adopts the actor `start()` built and stands on the cell the battlefield
## model seated it on. The overlay then drives it exactly like an ambient hostile. The body is
## positioned before it enters the tree so `_ready` snaps and registers it on its real cell.
func _spawn_set_piece_hostiles(field: FieldMap) -> void:
	_spawned_hostiles.clear()
	var model := controller.battlefield as GridBattlefieldModel
	var grid := field.iso_grid()
	var packed := load("res://actors/hostile/hostile.tscn") as PackedScene
	if model == null or grid == null or packed == null:
		return
	var parent: Node = field.get_parent()
	var parent_2d := parent as Node2D
	for index in enemies.size():
		var actor := enemies[index]
		var hostile := packed.instantiate() as Hostile
		hostile.name = "SetPiece%d_%s" % [index, String(actor.archetype_id)]
		hostile.group_id = encounter_id
		hostile.adopt_actor(actor)
		if actor.source_member != null:
			# A member-built enemy (class demo) wears its member's field body, not an archetype's.
			var member := actor.source_member
			var portrait_path := member.portrait.resource_path if member.portrait != null else ""
			hostile.unit_id = StringName(UnitArt.field_unit_id(member.id, portrait_path))
		var seated: Variant = model.cell_of(actor)
		var world: Vector2 = grid.cell_to_world(seated) if seated is Vector2i else Vector2.INF
		if seated is Vector2i:
			hostile.position = parent_2d.to_local(world) if parent_2d != null else world
		parent.add_child(hostile)
		if seated is Vector2i:
			# `_ready` snapped onto the nearest free navigation cell; the battlefield model is
			# the authority on where this body stands for the fight.
			hostile.global_position = world
		hostile.sync_cell()
		_track_session_hostile(hostile, actor)
		_spawned_hostiles.append(hostile)


## Party actors for a session, built through the one named conversion (D4/D5) so the ambient
## and set-piece paths cannot drift in how a PartyMember becomes a BattleActor.
func _session_party() -> Array[BattleActor]:
	var party: Array[BattleActor] = []
	for index in GameState.party.size():
		party.append(BattleActor.from_party_member(GameState.party[index], index))
	if party.is_empty():
		party.append(BattleActor.new())
	return party


## Ambient sessions run charge time like every fight: measures are the cadence chain alerts and
## weather ride on (F0 ruling 5).
func _session_rules() -> CombatRules:
	return (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules


func _track_session_hostile(hostile: Hostile, actor: BattleActor) -> void:
	hostile.combat_id = actor.combat_id
	hostile.mark_in_combat()
	_session_hostiles[actor.combat_id] = hostile
	_register_group_context_actions(hostile)


## F0 ruling 5: chain alerts spread one hop per `measure_started`, and on nothing else. Only an
## ambient session chains: an authored set-piece has no idle neighbours to pull in.
func _propagate_session_alerts() -> void:
	# Set-pieces run CT too since #655, so the ruling is checked rather than left to the clock.
	if not session_active or not _ambient_session or _session_field == null:
		return
	_session_field.propagate_alerts()


## #611: who the next measure's alert pass would bring in, as presentation rows. Names only: when
## they arrive and what they intend is not told (owner 2026-12-22).
func pending_reinforcements() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not session_active or not _ambient_session or not is_instance_valid(_session_field):
		return rows
	for hostile: Hostile in _session_field.next_to_hear():
		var actor := hostile.battle_actor()
		if actor != null:
			rows.append({
				"id": String(actor.combat_id),
				"display_name": actor.display_name,
				"archetype_id": actor.archetype_id,
				"side": &"enemy",
			})
	return rows


## #605 call (owner 2026-12-15): the idle hostiles within the call radius of `enemy`'s body,
## `CombatRules.enemy_call_radius_scale` times its chain radius. A dry run counts those that
## would answer; otherwise each is asked through the chain alert's own `request_alert()`, so
## admission (and invariant A1) runs exactly as a spreading alert's does.
func _call_neighbours(enemy: BattleActor, dry_run: bool) -> int:
	if not session_active or not _ambient_session or _session_field == null or controller == null:
		return 0
	var caller: Hostile = _session_hostiles.get(enemy.combat_id)
	if caller == null or not is_instance_valid(caller):
		return 0
	var radius := caller.chain_radius * (controller.rules.enemy_call_radius_scale if controller.rules != null else 0.0)
	var answering: Array[Hostile] = []
	for hostile: Hostile in _session_field.hostiles():
		# Distance first: `can_alert()` builds a hostile's battle actor on first ask.
		if hostile != caller and hostile.state == Hostile.State.IDLE \
				and caller.global_position.distance_to(hostile.global_position) <= radius \
				and hostile.can_alert():
			answering.append(hostile)
	if dry_run:
		return answering.size()
	var called := 0
	for hostile: Hostile in answering:
		if hostile.request_alert():
			called += 1
	return called


func _on_field_hostile_alerted(hostile: Hostile) -> void:
	if not session_active:
		return
	if not _ambient_session:
		hostile.refuse_alert()
		return
	admit(hostile)


## The field is being unloaded under a live session (a save load, a fixture teardown). The
## fight cannot continue without its ground, so it ends as a flight: no ledger, hostiles
## settle, and nothing in Battle keeps pointing at nodes that are about to be freed.
func _on_session_field_exiting() -> void:
	if not session_active:
		return
	if not ended:
		flee()
	if session_active:
		_end_session(null)


## Ends the session bookkeeping. The grid is released by `_finish()`; this drops the field
## wiring so a second fight on the same field starts from a clean seam.
func _end_session(result: BattleResult) -> void:
	if not session_active:
		return
	session_active = false
	if is_instance_valid(_session_field):
		if _session_field.hostile_alerted.is_connected(_on_field_hostile_alerted):
			_session_field.hostile_alerted.disconnect(_on_field_hostile_alerted)
		if _session_field.tree_exiting.is_connected(_on_session_field_exiting):
			_session_field.tree_exiting.disconnect(_on_session_field_exiting)
	_settle_session_hostiles()
	if _ambient_session and result != null and result.wake_hub_id == &"":
		# One checkpoint per session, not one per resolved group (D7). A defeat that wakes the
		# party at a hub (SR7) is checkpointed by GameFlow on arrival there instead, so the save
		# never holds the beaten party on the field it lost.
		SaveGame.request_checkpoint(
			SaveGame.Checkpoint.ENCOUNTER_RESOLUTION, "session-" + String(result.outcome_id)
		)
	# Set-piece bodies exist only for the fight (D5); authored hostiles stay as D7 settled them.
	# #612: a body still kneeling for the party's choice stays until it is made.
	for spawned: Variant in _spawned_hostiles:
		if is_instance_valid(spawned) and not _kneeling_hostiles.values().has(spawned):
			(spawned as Node).queue_free()
	_spawned_hostiles.clear()
	_session_field = null
	# A hostile's BattleActor lives as long as its Hostile node (the field scene instance), so
	# its serious injuries carry into the next session on this map by themselves. Minor ones
	# end with the fight, same as the party's. Downed hostiles keep their records; corpse and
	# despawn policy is untouched here.
	for tracked: Variant in _session_hostiles.values():
		# A typed loop variable would throw on a freed node before any validity check ran.
		if not is_instance_valid(tracked):
			continue
		var hostile := tracked as Hostile
		var actor := hostile.battle_actor()
		if actor != null:
			actor.injuries = CombatInjury.persistent_records(actor.injuries)
	_session_hostiles.clear()
	_ambient_session = false
	session_ended.emit(result)


## D7: a hostile whose actor did not survive stays DOWNED on the field; one that did (the party
## fled, or fell) goes back to IDLE at full HP under the re-alert cooldown, so the fight can be
## picked up again without the mob re-opening it on the very next physics frame.
func _settle_session_hostiles() -> void:
	for tracked: Variant in _session_hostiles.values():
		# A typed loop variable would throw on a freed node before any validity check ran.
		if not is_instance_valid(tracked):
			continue
		var hostile := tracked as Hostile
		var actor := hostile.battle_actor()
		if actor == null or not actor.is_alive():
			hostile.mark_downed()
		elif hostile.state == Hostile.State.SURRENDERED:
			# #612: a kneeling body waits on the party's choice; a lapsed one (the fight was lost
			# or fled) slips away.
			if controller != null and controller.surrender_outcome(actor.combat_id) == CombatController.SURRENDER_LAPSED:
				_kneeling_hostiles.erase(actor.combat_id)
				hostile.leave_field()
		else:
			hostile.release_from_session()


## #652: a resolution action ended the fight. Its group resolves with that action's outcome
## (named, released) rather than the default, and its standing members go down where they
## stand: the binding is broken, so they must not return to IDLE when the session settles.
## The result carries the outcome's own message and cause.
func _resolve_group_by_action(group_id: StringName, result: BattleResult) -> void:
	if _resolved_groups.has(group_id):
		return
	var members: Array = []
	for tracked: Variant in _session_hostiles.values():
		# A typed loop variable would throw on a freed node before any validity check ran.
		if not is_instance_valid(tracked):
			continue
		var hostile := tracked as Hostile
		if hostile.group_id != group_id or hostile.battle_actor() == null:
			continue
		members.append(hostile.battle_actor())
		hostile.mark_downed()
	_resolve_group(group_id, members, result.outcome_id)
	var outcome := EncounterCatalog.outcome(group_id, result.outcome_id)
	result.encounter_id = group_id
	result.message = str(outcome.get("message", result.message))
	result.cause = str(outcome.get("cause", result.cause))


## D7: the ledger fires per `group_id` the moment that group's last admitted member is
## downed, not at session end. Idempotent per group and per session; `defeated_flag` keeps
## the cross-session `already_resolved` dedupe, so a group the party already cleared once
## pays nothing when it is fought again.
func _resolve_downed_groups() -> void:
	if not _ambient_session:
		return
	var groups: Dictionary = {}
	for tracked: Variant in _session_hostiles.values():
		# A typed loop variable would throw on a freed node before any validity check ran.
		if not is_instance_valid(tracked):
			continue
		var hostile := tracked as Hostile
		var actor := hostile.battle_actor()
		if actor == null:
			continue
		if not actor.is_alive() and hostile.state != Hostile.State.DOWNED:
			hostile.mark_downed()
		if hostile.group_id == &"":
			continue
		if not groups.has(hostile.group_id):
			groups[hostile.group_id] = []
		(groups[hostile.group_id] as Array).append(actor)
	for group_id: StringName in groups:
		if _resolved_groups.has(group_id):
			continue
		var members: Array = groups[group_id]
		var all_down := true
		for actor: BattleActor in members:
			# #612: a surrendered member is out of the fight and pays as a defeated foe.
			if actor.is_alive() and not _surrendered(actor):
				all_down = false
				break
		if all_down and not _group_stands_on_field(group_id):
			_resolve_group(group_id, members)


## Owner item 64 (a), 2026-12-11: a group is its authored members, not the ones admitted so far.
## Downing the hound before its scavenger joins must not resolve the whole group, so a member
## still standing on the field (not yet in the fight) holds the group open.
func _group_stands_on_field(group_id: StringName) -> bool:
	if not is_instance_valid(_session_field) or not _session_field.has_method("hostiles"):
		return false
	# `_resolve_downed_groups()` has already marked every dead admitted member DOWNED.
	for hostile: Hostile in _session_field.call("hostiles"):
		if (
			hostile.group_id == group_id and hostile.state != Hostile.State.DOWNED
			and hostile.state != Hostile.State.SURRENDERED and not hostile.left_field
		):
			return true
	return false


## #612: whether `actor` surrendered in the current fight (it kneels, or knelt).
func _surrendered(actor: BattleActor) -> bool:
	return controller != null and actor != null and controller.surrendered_ids().has(actor.combat_id)


## #612: the surrendered enemies of the current fight still waiting on the party's choice.
func pending_surrenders() -> Array[StringName]:
	if controller == null:
		return []
	return controller.pending_surrenders()


func has_pending_surrenders() -> bool:
	return not pending_surrenders().is_empty()


## #612: an enemy surrendered. Its field body kneels where it stands and waits on the choice.
func _kneel_on_field(combat_id: StringName) -> void:
	var tracked: Variant = _session_hostiles.get(combat_id)
	if not is_instance_valid(tracked):
		return
	var hostile := tracked as Hostile
	hostile.kneel()
	_kneeling_hostiles[combat_id] = hostile


## #612: the party chose. Spared, the body gets up and leaves the field; finished, it lies where
## it knelt like any other body. After the fight the choice is checkpointed on its own (the
## session's checkpoint has already gone).
func _settle_surrender(combat_id: StringName, outcome: String) -> void:
	var tracked: Variant = _kneeling_hostiles.get(combat_id)
	_kneeling_hostiles.erase(combat_id)
	if is_instance_valid(tracked):
		var hostile := tracked as Hostile
		if outcome == CombatController.SURRENDER_SPARED:
			hostile.leave_field()
		else:
			hostile.mark_downed()
	if not session_active:
		SaveGame.request_autosave("surrender-" + outcome)


## #612: a new fight replaces the last one's controller. A kneeling body it left undecided (only
## a fixture or a flow that never showed the outcome leaves one) slips away unrecorded.
func _lapse_kneeling() -> void:
	for tracked: Variant in _kneeling_hostiles.values():
		if is_instance_valid(tracked):
			(tracked as Hostile).leave_field()
	_kneeling_hostiles.clear()


## #606: an enemy left the fight alive (an escaped thief). Its body leaves the field, and it drops
## out of the session, so its group resolves on its other members and it pays no kill XP.
func _take_off_field(combat_id: StringName) -> void:
	var tracked: Variant = _session_hostiles.get(combat_id)
	_session_hostiles.erase(combat_id)
	if is_instance_valid(tracked):
		(tracked as Hostile).leave_field()


## Owner item 64 (c): a group's defeated flag is its placement's own when the field authored
## one (`Hostile.defeated_flag_override`), else the encounter's.
func _group_defeated_flag(group_id: StringName) -> String:
	for tracked: Variant in _session_hostiles.values():
		if not is_instance_valid(tracked):
			continue
		var hostile := tracked as Hostile
		if hostile.group_id == group_id:
			return hostile.defeated_flag()
	return EncounterCatalog.defeated_flag(group_id)


func _resolve_group(
	group_id: StringName, members: Array, resolved_outcome: StringName = &""
) -> void:
	_resolved_groups[group_id] = true
	var outcome_id := (
		resolved_outcome if resolved_outcome != &"" else EncounterCatalog.default_outcome(group_id)
	)
	var outcome := EncounterCatalog.outcome(group_id, outcome_id)
	var defeated_flag := _group_defeated_flag(group_id)
	var already_resolved := not defeated_flag.is_empty() and GameState.flag_is_true(defeated_flag)
	if not defeated_flag.is_empty():
		GameState.set_flag(defeated_flag, true)
	if already_resolved:
		return
	var cause := str(outcome.get("cause", members[0].win_cause if not members.is_empty() else ""))
	if cause.is_empty():
		cause = "Cleared %s" % String(group_id)
	var scene := _outcome_scene(outcome)
	var faction := str(outcome.get("faction", members[0].win_faction if not members.is_empty() else ""))
	var delta := float(outcome.get("delta", members[0].win_delta if not members.is_empty() else 0.0))
	if not faction.is_empty():
		Reputation.record("player", faction, delta, cause, scene)
	_record_renown(outcome, &"reputation", 3.0, cause, scene)
	var foes := _defeated_attributes(members)
	var earned := GameState.kill_xp_for_lead(foes)
	if earned > 0:
		_session_xp += earned
		var levels := GameState.award_party_kill_xp(foes, "Cleared %s" % String(group_id))
		for member_id: Variant in levels:
			_session_levels[member_id] = int(_session_levels.get(member_id, 0)) + int(levels[member_id])
	_session_spoils.append_array(
		EncounterCatalog.roll_spoils(group_id, BuildEffects.extra_loot_rolls(GameState.party))
	)
	var group_result := BattleResult.new()
	group_result.state = BattleResult.State.VICTORY
	group_result.encounter_id = group_id
	group_result.outcome_id = outcome_id
	group_result.cause = cause
	_apply_authored_flags(outcome.get("flags", {}), group_result)


## Party positions on the live field, in world space. Presentation nodes are what the flee
## rule measures against: an off-screen party that walked away is what "out of reach" means.
func _session_party_positions() -> Array[Vector2]:
	var positions: Array[Vector2] = []
	if not is_instance_valid(_session_field):
		return positions
	var lead := _session_field.player()
	if lead != null:
		positions.append(lead.global_position)
	var followers := _session_field.party_followers()
	if followers != null:
		for follower: Node2D in followers.followers():
			positions.append(follower.global_position)
	return positions


## D7 flee rule, checked once per measure (the ambient clock's round).
func _check_session_flee() -> void:
	if not _ambient_session or controller == null or ended:
		return
	var party := _session_party_positions()
	var any_in_reach := false
	var any_living := false
	for tracked: Variant in _session_hostiles.values():
		# A typed loop variable would throw on a freed node before any validity check ran.
		if not is_instance_valid(tracked):
			continue
		var hostile := tracked as Hostile
		var actor := hostile.battle_actor()
		if actor == null or not actor.is_alive():
			continue
		any_living = true
		var reach := hostile.alert_radius * FLEE_RADIUS_FACTOR
		for position: Vector2 in party:
			if hostile.global_position.distance_to(position) <= reach:
				any_in_reach = true
				break
		if any_in_reach:
			break
	if not any_living or any_in_reach:
		_measures_out_of_reach = 0
		return
	_measures_out_of_reach += 1
	if _measures_out_of_reach >= FLEE_MEASURES:
		controller.force_finish(CombatController.ResultState.FLED, OUTCOME_FLED)


func _session_allowed(extra: Dictionary = {}) -> Dictionary:
	var result := {"allowed": true, "blocked_by": &"", "nearest_unblock": {}, "message": ""}
	result.merge(extra, true)
	return result


func _session_refusal(
	blocked_by: StringName, unblock: StringName, message: String
) -> Dictionary:
	return {
		"allowed": false,
		"blocked_by": blocked_by,
		"nearest_unblock": {"type": unblock},
		"message": message,
	}


func _casting_abilities() -> Array[AbilityDefinition]:
	var abilities: Array[AbilityDefinition] = []
	for ability: AbilityDefinition in TacticalTables.shared().abilities_in_slot(
		AbilityDefinition.SLOT_ACTION
	):
		abilities.append(ability)
	return abilities


## F0 D8 (#281 step 8): weather is the LOCATION's. A campaign package may still
## author `weather_default` on its encounter (`campaign_encounter_loader.gd`
## validates the key), and that override wins — the same boundary `Edge` keeps for
## authored packages. Otherwise the current scene's location supplies it.
func _weather_for_start() -> StringName:
	var authored := StringName(str(_definition.get("weather_default", "")))
	if authored != &"":
		return authored
	var tree := get_tree()
	var current_scene: Node = tree.current_scene if tree != null else null
	if current_scene == null:
		return &""
	var location := LocationRegistry.by_scene(current_scene.scene_file_path)
	return location.weather_default if location != null else &""


func _agreement_integrity(scene_path: String = "") -> float:
	var resolved_scene_path := scene_path
	if resolved_scene_path.is_empty():
		var tree := get_tree()
		var current_scene: Node = tree.current_scene if tree != null else null
		if current_scene != null:
			resolved_scene_path = current_scene.scene_file_path
	var location := LocationRegistry.by_scene(resolved_scene_path)
	var location_accord := location.harmonic_accord if location != null else 100.0
	# FR-506's already-authored thinning tiers remain the location value source
	# until C21 replaces the neutral accord defaults with direct authored values.
	location_accord = SkillCheck.location_fizzle_integrity(
		location_accord, resolved_scene_path
	)
	return EncounterCatalog.agreement_integrity(encounter_id, location_accord)


## #349 / architecture §4.11 sampling instant: the accord context a forecast freezes. The
## controller calls this once per actor per cell and reuses the record for resolution, so
## `(day_index, phase, weather, cell)` cannot drift between forecast and commit.
## `base_adjusted` is this battle's `_agreement_integrity()` (thinning subtracted once, encounter
## override applied); `field` is null when the battlefield is not the field's own grid.
func _sample_accord(
	cell: Variant, weather_id: StringName, field: FieldMap, base_adjusted: float
) -> Dictionary:
	var frozen := {
		"day_index": WorldClock.day_index(),
		"phase": WorldClock.phase(),
		"weather": weather_id,
		"cell": cell,
	}
	var variation_value := _accord_variation(frozen)
	if is_instance_valid(field) and cell is Vector2i:
		frozen["harmonic_accord"] = field.accord_at(cell as Vector2i, base_adjusted, variation_value)
	else:
		frozen["harmonic_accord"] = AccordMath.accord_at(base_adjusted, 0.0, variation_value)
	return frozen


## Background variation for a frozen context. Deliberately 0.0: wiring E1.7's
## `AccordMath.variation_for()` into live combat moves every map's accord by up to ±10, which is
## a balance change awaiting its own go-ahead (#349 ships the frozen context it will read).
func _accord_variation(_frozen: Dictionary) -> float:
	return 0.0


## Reports whether a field can host same-map combat. Refusals retain the shared FR-606 query
## shape. `field` defaults to the loaded one for callers that only have a chart guard to fill
## (GameFlow); a session asks about the exact field it was handed, because more than one
## FieldMap can be in the tree — a scene mid-swap, or a test fixture — and answering about the
## wrong one would let a fight open inside a no-combat interior. `set_piece` is the one
## exception to that zone: an authored encounter is placed by design (the Trial Hall is an
## interior), and only ambient alerts honour `no_combat_zone()`.
func can_fight_here(field: FieldMap = null, set_piece: bool = false) -> Dictionary:
	if field == null:
		field = _current_field_map()
	if field == null:
		return {
			"allowed": false,
			"blocked_by": &"field_map",
			"nearest_unblock": {"type": &"field_map"},
			"message": "Combat requires a loaded field map.",
		}
	if field.no_combat_zone() and not set_piece:
		return {
			"allowed": false,
			"blocked_by": &"no_combat_zone",
			"nearest_unblock": {"type": &"combat_enabled_location"},
			"message": "Combat cannot begin in this location.",
		}
	if field.ground() == null or field.blocking() == null:
		return {
			"allowed": false,
			"blocked_by": &"field_layers",
			"nearest_unblock": {"type": &"field_layers"},
			"message": "Combat requires ground and blocking layers.",
		}
	if field.iso_grid() == null:
		return {
			"allowed": false,
			"blocked_by": &"iso_grid",
			"nearest_unblock": {"type": &"iso_grid"},
			"message": "Combat requires a ready field grid.",
		}
	return {
		"allowed": true,
		"blocked_by": &"",
		"nearest_unblock": {},
		"message": "",
	}


## Catalog encounters fight on the field that is already loaded. Two zone paths
## stay live as the FR-105 fallback: authors may select `"battlefield": "zones"`
## explicitly, and ad-hoc `start(BattleActor)` scaffold battles have no definition.
func _battlefield_for_definition(rules: CombatRules) -> BattlefieldModel:
	if _definition.is_empty() or str(_definition.get("battlefield", "")) == "zones":
		return BattlefieldModel.create_default(rules)

	var field: FieldMap = (
		_session_field if is_instance_valid(_session_field) else _current_field_map()
	)
	if field == null:
		# Invalid direct callers can still fail closed without recreating a hidden
		# encounter grid. GameFlow's can_fight_here guard prevents this in play.
		return BattlefieldModel.create_default(rules)
	var model: GridBattlefieldModel = GridBattlefieldModel.new()
	model.configure(rules)
	model.build_grid(field.ground(), field.blocking())
	if _set_piece_pending:
		_seat_set_piece(model, field)
	return model


## A set-piece is fought where the party stands, like an ambient session (ruling 4), with the
## enemies seated on the nearest free cells across from the player. An encounter that authors
## its own cells is a later contract (#348); until then this is the one placement rule. When
## the field has no placed party, the model keeps its default column seating and the
## presentation party is left where it is. When a seat cannot be found, the reason goes in
## `_set_piece_seat_failure` and the fight does not open: the default seats lie off the map.
## Every enemy seat is one the party's anchor reaches without crossing a wall (T1, 2026-11-07),
## so a foe is never seated in the next room or in the street beyond the wall.
func _seat_set_piece(model: GridBattlefieldModel, field: FieldMap) -> void:
	var live_cells := field.party_cells()
	if live_cells.is_empty():
		return
	var grid := field.iso_grid()
	var formation_value: Variant = _definition.get("formation", {})
	var formation: Dictionary = formation_value if formation_value is Dictionary else {}
	var lines := bool(formation.get("lines", false)) and grid != null
	var gap := int(formation.get("gap", SET_PIECE_ENEMY_SCREEN_STEPS))
	var desired: Array[Vector2i] = []
	if lines:
		desired = _open_line(model, grid, live_cells[0], allies.size(), {}, live_cells[0])
	else:
		for index in allies.size():
			desired.append(live_cells[mini(index, live_cells.size() - 1)])
	var placement := model.resolve_placement(desired)
	if not bool(placement.get("allowed", false)):
		_set_piece_seat_failure = str(placement.get("message", "the party cannot be seated"))
		return
	var seats: Array = placement.get("cells", [])
	var initial: Dictionary = {}
	var taken: Dictionary = {}
	for index in allies.size():
		initial[allies[index]] = seats[index]
		taken[seats[index]] = true
	var anchor: Vector2i = seats[0]
	var first_seat := (
		_screen_steps(grid, anchor, Vector2.RIGHT, gap) if grid != null
		else anchor + SET_PIECE_ENEMY_OFFSET
	)
	var enemy_line: Array[Vector2i] = []
	if lines:
		var centre := model.seat_near(first_seat, taken, anchor)
		if not bool(centre.get("ok", false)):
			_set_piece_seat_failure = "no open cell near the enemy line's first seat %s" % first_seat
			return
		enemy_line = _open_line(model, grid, centre["cell"], enemies.size(), taken, anchor)
	for index in enemies.size():
		var wanted: Vector2i = (
			enemy_line[index] if lines
			else _screen_steps(grid, first_seat, Vector2.DOWN, SET_PIECE_ENEMY_ROW_STEPS * index)
			if grid != null else first_seat + Vector2i(0, index)
		)
		var found := model.seat_near(wanted, taken, anchor)
		if not bool(found.get("ok", false)):
			_set_piece_seat_failure = "no open cell near %s for %s" % [wanted, enemies[index].display_name]
			return
		initial[enemies[index]] = found["cell"]
		taken[found["cell"]] = true
	var configured := model.configure_initial_cells(initial)
	if not bool(configured.get("allowed", false)):
		_set_piece_seat_failure = str(configured.get("message", "the seats were refused"))
		return
	_set_piece_seats.assign(seats)


## An encounter may ask for two facing lines (`"formation": {"lines": true, "gap": <screen
## steps>}`; the 5v5 class demo does): each side stands in a screen column centred on its first
## seat, growing from the middle (below, above, below...), with the enemy column `gap` screen
## steps right of the party's anchor. Without it the seating above is unchanged.
##
## A column stops growing in a direction at the first wall on its way or at a seat it cannot
## take, and grows on the other side instead, so nobody is seated inside a building or behind
## it (2026-11-03: once Kesselford's walls were painted, the demo's party column ran into the
## Wayhouse front, and the whole seating fell back to the model's default seats, off the map).
## When both directions close early, the rest repeat the centre and the caller's nearest-free
## search seats them around it. `centre` is a free cell. A line seat must also be one the
## party's `anchor` reaches without crossing a wall (T1), so a hex line stops at a walled edge
## as a square line stops at a wall cell.
func _open_line(
	model: GridBattlefieldModel,
	grid: IsoGrid,
	centre: Vector2i,
	count: int,
	taken: Dictionary,
	anchor: Vector2i,
) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [centre]
	var held := taken.duplicate()
	held[centre] = true
	var reached := {Vector2.DOWN: 0, Vector2.UP: 0}  # direction -> screen steps cleared so far
	var index := 1
	while cells.size() < count and not reached.is_empty():
		var direction := Vector2.DOWN if index % 2 == 1 else Vector2.UP
		index += 1
		if not reached.has(direction):
			continue
		var steps: int = reached[direction] + SET_PIECE_ENEMY_ROW_STEPS
		var open := true
		for step in range(int(reached[direction]) + 1, steps + 1):
			if grid.is_wall(_screen_steps(grid, centre, direction, step)):
				open = false
				break
		var cell := _screen_steps(grid, centre, direction, steps)
		if not open or model.seat_near(cell, held, anchor).get("cell", null) != cell:
			reached.erase(direction)
			continue
		cells.append(cell)
		held[cell] = true
		reached[direction] = steps
	while cells.size() < count:
		cells.append(centre)
	return cells


## The cell `steps` cell-steps from `from` in a screen direction; the field's TileMap owns
## the projection, so this holds for any grid transform. On hexes it covers the same ground.
func _screen_steps(grid: IsoGrid, from: Vector2i, direction: Vector2, steps: int) -> Vector2i:
	return grid.screen_steps(from, direction, steps)


func _current_field_map() -> FieldMap:
	# A live session owns its field. A loading scene or another mounted fixture
	# must not redirect its HUD to a different field found earlier in the tree.
	if session_active and is_instance_valid(_session_field):
		return _session_field
	# Autoloads earlier in project.godot (GameFlow) ask before Battle joins the tree.
	var tree: SceneTree = get_tree() if is_inside_tree() else Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var current_scene: Node = tree.current_scene
	if current_scene != null:
		if current_scene is FieldMap:
			return current_scene as FieldMap
		var current_field: FieldMap = current_scene.find_child("FieldMap", true, false) as FieldMap
		if current_field != null:
			return current_field
	return tree.root.find_child("FieldMap", true, false) as FieldMap


## Returns the shared field IsoGrid to navigation once a battle is over or superseded (D1:
## combat borrows the field's grid, it never keeps it).
func _release_field_grid() -> void:
	if controller == null:
		return
	var model: GridBattlefieldModel = controller.battlefield as GridBattlefieldModel
	if model != null:
		model.release_field_grid()


func replay_combat_events(receiver: Callable) -> void:
	## Late-created presentation receives the same immutable event stream without
	## querying resolver state or causing global observers to process events twice.
	if not receiver.is_valid():
		return
	for event: CombatEvent in _combat_history:
		receiver.call(event)


func available_actions(include_enemy_actions: bool = false) -> Array[CombatAction]:
	var result: Array[CombatAction] = (
		CombatActionCatalog.all() if include_enemy_actions else CombatActionCatalog.player_actions()
	)
	if not include_enemy_actions and not objects_present():
		# Owner item 65 (2026-12-11): a card whose only targets are placed material (Reclaim,
		# Rot the Brace) is not offered on a battlefield where the map placed none.
		result = result.filter(func(action: CombatAction) -> bool:
			return not CombatController.needs_material(action))
	for row in EncounterCatalog.context_actions(encounter_id):
		result.append(_context_action(row))
	for action_id: StringName in _group_context_actions:
		if not _resolved_groups.has(_context_action_groups[action_id]):
			result.append(_group_context_actions[action_id])
	if not include_enemy_actions and not _speech_hook().is_empty():
		var speech := CombatActionCatalog.by_id(ACTION_SPEECH)
		if speech != null:
			speech.player_available = true
			result.append(speech)
	return result


## True while the live battlefield holds material objects the map placed (owner item 65).
func objects_present() -> bool:
	return controller != null and not controller.material.is_empty()


func can_use(action: CombatAction) -> bool:
	return bool(action_refusal(action, null, _availability_options(action)).get("allowed", false))


## The current ally's availability refusal for `action` ({"allowed", "blocked_by", "message"}),
## for presentation that needs the lock's kind as well as its words (the hotbar).
func action_lock(action: CombatAction) -> Dictionary:
	var options := _availability_options(action)
	var refusal := action_refusal(action, null, options)
	if bool(refusal.get("allowed", false)) or action == null or not action.requires_ally_target():
		return refusal
	# An ally card is ready while any of the party can take it; the stage picks which.
	for ally: BattleActor in allies:
		if ally.is_alive():
			var offer := action_refusal(action, ally, options)
			if bool(offer.get("allowed", false)):
				return offer
	return refusal


## Refusals that only say where the selected target stands: out of reach, out of sight,
## behind a body or a ledge, not adjacent for a melee blow. They never lock a command, because
## another foe may be in reach and a far one is a walk-in order (owner 2026-11-02, item 33
## follow-up: "couldn't use any ranged attacks" — the bar checked every command against the
## selected enemy only, so at a fight's start every targeted command read as locked).
const POSITIONAL_REFUSALS: Array[StringName] = [
	&"blocked_by_range", &"blocked_by_obstacle", &"blocked_by_occupancy", &"blocked_by_elevation",
	&"pull_geometry", &"pull_destination", &"push_destination", &"facing",
]


static func is_positional_refusal(refusal: Dictionary) -> bool:
	if bool(refusal.get("allowed", false)):
		return false
	var blocked_by := StringName(str(refusal.get("blocked_by", "")))
	var unblock: Variant = refusal.get("nearest_unblock", {})
	var unblock_type := StringName(str((unblock as Dictionary).get("type", ""))) if unblock is Dictionary else &""
	if unblock_type == &"present_combatant":
		return false
	return POSITIONAL_REFUSALS.has(blocked_by) or (blocked_by == &"position" and unblock_type == &"adjacency")


func action_lock_reason(action: CombatAction) -> String:
	var refusal := action_lock(action)
	return "" if bool(refusal.get("allowed", false)) else str(refusal.get("message", "Action unavailable."))


func _context_action(row: Dictionary) -> CombatAction:
	var action := CombatAction.from_context_row(row)
	if action.ap_cost <= 0:
		var rules := load("res://data/combat/combat_rules.tres") as CombatRules
		action.ap_cost = rules.context_resolution_ap_cost
	return action


## #652: the first time an authored group joins an ambient session, its context actions join
## the session too: the controller learns them and `available_actions()` offers them until the
## group resolves. The gates (Soul, enemy rounds, Balance window) are the same `action_refusal()`
## checks a set-piece runs. A spawn-slot group is not an encounter and has no row, so it adds
## nothing.
func _register_group_context_actions(hostile: Hostile) -> void:
	if not _ambient_session or controller == null or hostile.group_id == &"":
		return
	var added: Array[CombatAction] = []
	for row: Dictionary in EncounterCatalog.context_actions(hostile.group_id):
		var action := _context_action(row)
		if _group_context_actions.has(action.id):
			continue
		_group_context_actions[action.id] = action
		_context_action_groups[action.id] = hostile.group_id
		added.append(action)
	if not added.is_empty():
		controller.add_actions(added)


func _clear_group_context_actions() -> void:
	_group_context_actions.clear()
	_context_action_groups.clear()
	_resolving_group = &""


func _availability_options(action: CombatAction) -> Dictionary:
	if action != null and action.targets_cells():
		# Cells are picked on the stage after the button arms the pointer.
		return {"availability_only": true}
	if CombatController.object_only(action) and controller != null:
		# Owner item 65: a working or object card is ready while anything on the field can take
		# it; the stage picks which. With nothing, it stays locked with the card's own reason.
		var targets := controller.object_targets(current_ally(), action)
		return {} if targets.is_empty() else (targets[0]["options"] as Dictionary)
	if action == null or action.kind != CombatAction.Kind.DEFINING_STRIKE:
		return {}
	var target := current_target()
	if target == null or target.discovered_weakness_ids.is_empty():
		return {}
	# Availability may query one discovered weakness, but execution never receives
	# this value. The presentation must still ask the player to choose and confirm.
	return {"weakness_id": target.discovered_weakness_ids[0]}


func action_refusal(
	action: CombatAction, target: BattleActor = null, options: Dictionary = {}
) -> Dictionary:
	if ended or current_ally() == null:
		return _blocked_reason(&"battle_state", "Battle has ended.", {})
	if action == null:
		return _blocked_reason(&"action", "Unknown combat action.", {"type": &"known_action"})
	# With a live controller the price is its to gate and charge (a field click never passes
	# here), and it knows the waivers, such as Pocketed Gear's free Jam.
	if controller == null and GameState.soul_meter < action.soul_cost:
		return _blocked_reason(
			&"soul",
			"Requires %d Soul." % int(action.soul_cost),
			{"type": &"soul", "minimum": action.soul_cost, "delta": action.soul_cost - GameState.soul_meter},
		)
	if action.kind == CombatAction.Kind.RESOLUTION:
		if enemy_rounds < action.minimum_enemy_rounds:
			return _blocked_reason(&"enemy_rounds", action.lock_reason, {
				"type": &"enemy_rounds",
				"minimum": action.minimum_enemy_rounds,
				"delta": action.minimum_enemy_rounds - enemy_rounds,
			})
		if balance < action.minimum_balance or balance > action.maximum_balance:
			return _blocked_reason(&"balance", action.lock_reason, {
				"type": &"balance_range",
				"minimum": action.minimum_balance,
				"maximum": action.maximum_balance,
			})
	if action.id == ACTION_SPEECH:
		var hook := _speech_hook()
		if hook.is_empty():
			return _blocked_reason(
				&"speech_context",
				"This encounter has no authored combat speech hook.",
				{"type": &"speech_hook"},
			)
		if str(hook.get("dialogue_path", "")).is_empty():
			return _blocked_reason(
				&"speech_dialogue",
				"The combat speech hook has no dialogue resource.",
				{"type": &"dialogue_path"},
			)
	if controller == null:
		return {"allowed": true, "blocked_by": &"", "nearest_unblock": {}, "message": ""}
	if target == null and (action.requires_enemy_target() or action.targets_any_side()):
		target = current_target()
	elif target == null and action.requires_ally_target():
		target = _default_ally(action, -1)
	return controller.query_action(action, target, _resolved_action_options(action, target, options))


func use_action(
	action_id: StringName, target_index: int = -1, options: Dictionary = {}
) -> bool:
	var action := _action_by_id(action_id)
	var actor := current_ally()
	var target: BattleActor = null
	if action != null and action.requires_enemy_target():
		target = _living_enemy(target_enemy_index if target_index < 0 else target_index)
	elif action != null and action.requires_ally_target():
		target = _default_ally(action, target_index)
	var resolved_options := _resolved_action_options(action, target, options)
	if (
		action == null
		or actor == null
		or not bool(action_refusal(action, target, resolved_options).get("allowed", false))
	):
		return false
	if action.id == ACTION_SPEECH:
		var hook := _speech_hook()
		last_message = "%s opens a parley without leaving the field." % actor.display_name
		speech_requested.emit(
			str(hook.get("dialogue_path", "")), str(hook.get("dialogue_start", "start"))
		)
		turn_resolved.emit()
		return true
	_resolving_group = (
		_context_action_groups.get(action.id, &"")
		if action.kind == CombatAction.Kind.RESOLUTION
		else &""
	)
	var outcome := controller.submit_action(action_id, target, resolved_options)
	_resolving_group = &""
	return bool(outcome.get("allowed", false))


func use_defining_strike(
	weakness_id: StringName, target_index: int = -1, forced_rolls: Array[int] = []
) -> bool:
	return use_action(
		ACTION_DEFINITION,
		target_index,
		{"weakness_id": weakness_id, "forced_rolls": forced_rolls.duplicate()},
	)


func defining_strike_forecast(
	weakness_id: StringName, target_index: int = -1
) -> Dictionary:
	if controller == null:
		return {}
	var target := _living_enemy(target_enemy_index if target_index < 0 else target_index)
	return controller.forecast_defining_strike(target, weakness_id)


## #668: a command's cost for the acting unit, on this fight's clock ("30 CT"); outside a fight,
## the default charge-time price.
func action_cost_text(action: CombatAction) -> String:
	if action == null:
		return ""
	if controller == null:
		return CombatRules.default_ct_text(action)
	var actor: BattleActor = controller.scheduler.active_actor() if controller.scheduler != null else null
	return controller.cost_text(actor, action)


func action_forecast(
	action: CombatAction, target: BattleActor = null, options: Dictionary = {}
) -> Dictionary:
	if controller == null or action == null:
		return {}
	var resolved_target := current_target() if target == null and action.requires_enemy_target() else target
	return controller.forecast_action(
		action, resolved_target, _resolved_action_options(action, resolved_target, options)
	)


func available_weaknesses(target_index: int = -1) -> Array[Dictionary]:
	var target := _living_enemy(target_enemy_index if target_index < 0 else target_index)
	var result: Array[Dictionary] = []
	if target == null:
		return result
	for weakness_id: StringName in target.discovered_weakness_ids:
		var row := CombatIdentityCatalog.weakness(target.archetype_id, weakness_id)
		if not row.is_empty():
			result.append(row)
	return result


func apply_balance_effect(parameters: Dictionary) -> Dictionary:
	if controller == null:
		return _blocked_reason(&"battle_state", "Battle has not started.", {})
	return controller.apply_balance_effect(parameters, current_ally())


func commit_speech(
	option_id: StringName, forced_rolls: Array = []
) -> Dictionary:
	var action := _action_by_id(ACTION_SPEECH)
	var refusal := action_refusal(action)
	if not bool(refusal.get("allowed", false)):
		return refusal
	var option := _speech_option(option_id)
	var option_refusal := option.validation_refusal() if option != null else _blocked_reason(
		&"speech_option", "Unknown combat speech option.", {"type": &"known_speech_option"}
	)
	if not bool(option_refusal.get("allowed", false)):
		return option_refusal
	var actor := current_ally()
	if actor.party_index < 0 or actor.party_index >= GameState.party.size():
		return _blocked_reason(
			&"speaker",
			"Only a party member can commit a combat speech check.",
			{"type": &"party_member"},
		)
	var member: PartyMember = GameState.party[actor.party_index]
	var typed_rolls: Array[int] = []
	for roll: Variant in forced_rolls:
		typed_rolls.append(int(roll))
	var check: Dictionary = SkillCheck.resolve(
		String(option.skill),
		member,
		option.situational_modifier,
		String(encounter_id),
		typed_rolls,
	)
	var result := controller.submit_speech(ACTION_SPEECH, check, option)
	if bool(result.get("allowed", false)):
		last_speech_check = check.duplicate(true)
		last_speech_option = option.id
		last_speech_succeeded = bool(check.get("success", false))
	return result


func player_attack() -> void:
	use_action(ACTION_STRIKE)


func player_defend() -> void:
	use_action(ACTION_GUARD)


## Discard a tool-owned fight without outcomes, rewards, wounds, or autosave requests.
## A sandbox owner restores runtime state separately; this only releases the live session.
## No battle_ended signal: its listeners apply production consequences to a BattleResult.
func abandon() -> void:
	ended = true
	_release_field_grid()
	if controller != null:
		if controller.event_emitted.is_connected(_on_combat_event):
			controller.event_emitted.disconnect(_on_combat_event)
		if controller.battle_finished.is_connected(_on_controller_finished):
			controller.battle_finished.disconnect(_on_controller_finished)
	controller = null
	_end_session(null)
	allies.clear()
	enemies.clear()
	_definition.clear()
	_combat_history.clear()
	encounter_id = &""
	last_result = null
	last_message = ""
	last_speech_check.clear()
	last_speech_option = &""
	last_speech_succeeded = false
	_resolved_groups.clear()
	_clear_group_context_actions()
	_session_spoils.clear()
	_session_xp = 0
	_session_levels.clear()
	_measures_out_of_reach = 0
	_set_piece_pending = false
	_set_piece_seats.clear()
	_set_piece_seat_failure = ""
	active_ally_index = 0
	target_enemy_index = 0
	balance = 0
	enemy_rounds = 0


func flee() -> void:
	if not ended:
		last_message = "The party disengages. Current wounds are preserved."
		if controller != null:
			controller.force_finish(CombatController.ResultState.FLED, OUTCOME_FLED)
		else:
			_finish(BattleResult.State.FLED, OUTCOME_FLED)


## False when there was no turn to end or the rules refused it (`controller.last_refusal`).
func end_turn() -> bool:
	return controller != null and controller.end_turn()


## True while a big fight's enemy turns are still resolving over frames (#175): the party's turn
## has not started yet, so nothing on the bar is the player's to press.
func enemy_turns_pending() -> bool:
	return controller != null and controller.turns_pending()


func current_ally() -> BattleActor:
	if active_ally_index < 0 or active_ally_index >= allies.size():
		return null
	return allies[active_ally_index]


func living_enemies() -> Array[BattleActor]:
	var result: Array[BattleActor] = []
	for actor in enemies:
		if actor.is_alive():
			result.append(actor)
	return result


func current_target() -> BattleActor:
	return _living_enemy(target_enemy_index)


## #209: the ACT/TARGET panel's forecast context — the active ally striking the
## current target, built by the controller with the exact terms live resolution
## will use. Empty when no battle (or no valid pair) is live.
func forecast_context() -> Dictionary:
	if controller == null:
		return {}
	return controller.forecast_context(
		current_ally(), current_target(), controller.action_by_id(&"strike")
	)


func select_next_enemy() -> void:
	if enemies.is_empty():
		return
	for offset in range(1, enemies.size() + 1):
		var index := (target_enemy_index + offset) % enemies.size()
		if enemies[index].is_alive():
			target_enemy_index = index
			turn_resolved.emit()
			return


func shift_balance(amount: int) -> void:
	if controller != null:
		controller.shift_balance(amount)
	else:
		balance = clampi(
			balance + amount,
			CombatIdentityCatalog.balance_minimum(),
			CombatIdentityCatalog.balance_maximum(),
		)
		balance_changed.emit(balance)


static func calculate_damage(
	attacker: BattleActor,
	target: BattleActor,
	power_bonus: int,
	alignment_shift: int,
	current_balance: int
) -> int:
	return CombatController.calculate_damage(
		attacker, target, power_bonus, alignment_shift, current_balance
	)


func _finish(state: BattleResult.State, outcome_id: StringName) -> void:
	if ended:
		return
	ended = true
	_sync_party_hp()
	if state == BattleResult.State.DEFEAT:
		for member in GameState.party:
			member.hp = maxi(1, ceili(member.max_hp * 0.5))
		GameState.party_changed.emit()
	elif state == BattleResult.State.VICTORY:
		# Owner item 56 (a), 2026-12-11: a member downed in a won fight gets up at 1 HP, as SR8's
		# "injuries only" reads, instead of starting every later fight down. Injuries persist.
		var stood := false
		for member in GameState.party:
			if member.hp <= 0:
				member.hp = 1
				stood = true
		if stood:
			GameState.party_changed.emit()
	var result := BattleResult.new()
	result.state = state
	result.encounter_id = encounter_id
	result.outcome_id = outcome_id
	if not _ambush:
		_record_last_outcome(result)
	if _ambient_session:
		_finish_ambient(result)
	elif state == BattleResult.State.VICTORY:
		_apply_victory(result)
	elif state == BattleResult.State.DEFEAT:
		result.message = "The company falls back and recovers to half strength."
		result.cause = _loss_cause()
		if not _ambush:
			_apply_loss_consequence(result)
	else:
		var flee_outcome := EncounterCatalog.outcome(encounter_id, OUTCOME_FLED)
		result.message = str(
			flee_outcome.get("message", "The company disengages without reward or resolution.")
		)
		result.cause = _flee_cause()
		if not _ambush:
			_apply_flee_consequence(result, flee_outcome)
	_ambush = false
	_release_field_grid()
	_return_recovered_loot(result)
	last_result = result
	battle_ended.emit(result)
	_end_session(result)


## #606: what a fallen thief dropped comes back with a won fight's spoils (owner 2026-12-21). A
## lost or fled fight leaves it on the field: it is gone.
func _return_recovered_loot(result: BattleResult) -> void:
	if controller == null or not result.succeeded():
		return
	result.recovered_items = controller.recovered_spoils()
	result.spoils.append_array(result.recovered_items)


## D7 for an ambient session. Groups already paid out when their last member fell; victory
## only sweeps up whatever is left (a group whose last member fell on the finishing blow) and
## hands the accumulated spoils and XP to the result. Flight writes no ledger for the groups
## still standing (D7). Defeat carries the SR7 stake: see `_apply_ambient_defeat()`.
func _finish_ambient(result: BattleResult) -> void:
	match result.state:
		BattleResult.State.VICTORY:
			result.message = "The field is quiet again."
			result.cause = "Cleared the field"
			if _resolving_group != &"":
				_resolve_group_by_action(_resolving_group, result)
			_resolve_downed_groups()
		BattleResult.State.DEFEAT:
			result.message = "The company falls back and recovers to half strength."
			result.cause = "Overrun on the field"
			_apply_ambient_defeat(result)
		_:
			result.message = "The company disengages without reward or resolution."
			result.cause = "Broke off the fight"
	result.spoils = _session_spoils.duplicate(true)
	result.xp_awarded = _session_xp
	result.levels_gained = _session_levels.duplicate(true)


## SR7 (owner, 2026-11-08): a lost ambient fight is never a game over. `_finish()` has
## already halved HP and kept serious injuries. This adds the rest of the stake:
## - coin: `AMBIENT_DEFEAT_COIN_SHARE` of the party's gp, rounded down (PROVISIONAL, owner
##   item 5);
## - one Reputation entry: the authored loss stake (`loss_faction`, `loss_delta`,
##   `loss_cause`) of the first still-standing group that has one, the same stake a set-piece
##   defeat by that group writes. A group with no authored loss faction (a beast, say) writes
##   none;
## - the wake hub: the discovered hub nearest the field, which GameFlow travels to once the
##   outcome is dismissed. The session's one checkpoint then saves there, not on the field.
func _apply_ambient_defeat(result: BattleResult) -> void:
	var lost := floori(float(GameState.gp) * AMBIENT_DEFEAT_COIN_SHARE)
	if lost > 0 and GameState.spend_gp(lost):
		result.coin_lost = lost
	var stake := _ambient_defeat_stake()
	if not stake.is_empty():
		Reputation.record("player", stake["faction"], stake["delta"], stake["cause"], "field")
	result.wake_hub_id = wake_for(_session_location_id())


## The trial hall's location id (`data/generated/location_index.json`).
const TRIAL_HALL_LOCATION_ID: StringName = &"lower_trial_hall_interior"


## Where a lost ambient fight at `location_id` wakes the party: the nearest discovered hub,
## except in the Lower Trial Hall before the opening gauntlet is complete (owner item 67 (a)).
static func wake_for(location_id: StringName) -> StringName:
	if (
		location_id == TRIAL_HALL_LOCATION_ID
		and not GameState.flag_is_true(GameState.OPENING_GAUNTLET_COMPLETE_FLAG)
	):
		return BattleResult.TRIAL_HALL_WAKE
	return GameState.nearest_discovered_hub(location_id)


func _ambient_defeat_stake() -> Dictionary:
	for tracked: Variant in _session_hostiles.values():
		if not is_instance_valid(tracked):
			continue
		var actor := (tracked as Hostile).battle_actor()
		if actor == null or not actor.is_alive() or _surrendered(actor):
			continue
		if actor.loss_faction.is_empty() or is_zero_approx(actor.loss_delta):
			continue
		var cause := actor.loss_cause if not actor.loss_cause.is_empty() else "Overrun on the field"
		return {"faction": actor.loss_faction, "delta": actor.loss_delta, "cause": cause}
	return {}


## The LocationRegistry id of the scene the session's field belongs to: the nearest ancestor
## whose scene file is a known location (the FieldMap is often its own sub-scene).
func _session_location_id() -> StringName:
	var node: Node = _session_field if is_instance_valid(_session_field) else null
	while node != null:
		if not node.scene_file_path.is_empty():
			var location := LocationRegistry.by_scene(node.scene_file_path)
			if location != null:
				return location.id
		node = node.get_parent()
	var current := get_tree().current_scene if is_inside_tree() else null
	if current != null:
		var location := LocationRegistry.by_scene(current.scene_file_path)
		if location != null:
			return location.id
	return &""


func _apply_victory(result: BattleResult) -> void:
	result.spoils = EncounterCatalog.roll_spoils(
		encounter_id, BuildEffects.extra_loot_rolls(GameState.party)
	)
	var outcome := EncounterCatalog.outcome(encounter_id, result.outcome_id)
	result.message = str(outcome.get("message", "The opposition is defeated."))
	result.cause = str(outcome.get("cause", _definition.get("win_cause", "Won a field encounter")))
	if _ambush:
		# Owner item 64 (b): the kill XP and the journey's own spoils (GameFlow rolls them per
		# slot), and nothing that belongs to the field's placed group.
		_award_victory_xp(result)
		return
	_apply_authored_flags(outcome.get("flags", {}), result)
	var fought := _fought_enemies()
	var defeated_flag := str(_definition.get("defeated_flag", ""))
	if defeated_flag.is_empty() and not fought.is_empty():
		defeated_flag = fought[0].defeated_flag
	var consequence_flag := _consequence_flag(result.outcome_id)
	var already_resolved := (
		(not defeated_flag.is_empty() and GameState.flag_is_true(defeated_flag))
		or (not consequence_flag.is_empty() and GameState.flag_is_true(consequence_flag))
	)
	if not defeated_flag.is_empty():
		GameState.set_flag(defeated_flag, true)
	if not consequence_flag.is_empty():
		GameState.set_flag(consequence_flag, true)
	if already_resolved:
		return
	_award_victory_xp(result)
	var faction := str(outcome.get("faction", _definition.get("win_faction", "")))
	var delta := float(outcome.get("delta", _definition.get("win_delta", 0.0)))
	if faction.is_empty() and not fought.is_empty():
		faction = fought[0].win_faction
		delta = fought[0].win_delta
	var scene := _outcome_scene(outcome)
	if not faction.is_empty():
		Reputation.record("player", faction, delta, result.cause, scene)
	_record_renown(outcome, &"reputation", 3.0, result.cause, scene)
	var checkpoint := SaveGame.Checkpoint.RULING if result.outcome_id != &"slain" else SaveGame.Checkpoint.ENCOUNTER_RESOLUTION
	SaveGame.request_checkpoint(checkpoint, String(encounter_id) + "-" + String(result.outcome_id))


## Ruling 9 (2026-09-02), re-affirmed by the owner 2026-09-08: XP comes from
## combat. SR10 (owner, 2026-11-08) adds that a bypassed fight pays the same; see
## `award_bypass_xp()`. A combat-speech victory (`released`, `named`) reaches this
## through `_apply_victory()` like `slain`, so talking a fight down mid-battle already
## pays the full kill XP. Called AFTER the `already_resolved` guard on purpose —
## re-entering a fight the party has already won pays nothing, so an encounter cannot
## be farmed by walking out and back in.
func _award_victory_xp(result: BattleResult) -> void:
	var foes := _defeated_attributes(_fought_enemies())
	var earned := GameState.kill_xp_for_lead(foes)
	if earned <= 0:
		return
	result.xp_awarded = earned
	result.levels_gained = GameState.award_party_kill_xp(
		foes, "Won %s" % String(encounter_id)
	)


const BYPASS_KINDS: Array[StringName] = [&"talk", &"stealth", &"soul"]


## SR10 (owner, 2026-11-08): getting past a fight without fighting it, by talk, stealth or a
## Soul route, pays the same kill XP as winning it, so the game never pays the player to
## fight. This is the one award call every out-of-battle bypass uses.
##
## The encounter's `defeated_flag` is the once-only guard in both directions: a bypass sets
## it, and `_apply_victory()` / `_resolve_group()` pay nothing once it is set; a won fight
## sets it, and a later bypass pays nothing. An encounter with no `defeated_flag` is refused,
## because nothing would stop it paying twice. The foes are the encounter's own catalog
## actors, so the award equals what the same foes pay when defeated.
##
## Writes XP and the flag only. Reputation, Renown and spoils stay with the route that
## calls this, which owns what getting past the fight means.
func award_bypass_xp(bypass_encounter_id: StringName, bypass_kind: StringName) -> Dictionary:
	var refused := {"allowed": false, "xp_awarded": 0, "levels_gained": {}}
	if not BYPASS_KINDS.has(bypass_kind):
		refused["blocked_by"] = "unknown_bypass"
		return refused
	if EncounterCatalog.definition(bypass_encounter_id).is_empty():
		refused["blocked_by"] = "unknown_encounter"
		return refused
	var defeated_flag := EncounterCatalog.defeated_flag(bypass_encounter_id)
	if defeated_flag.is_empty():
		refused["blocked_by"] = "no_defeated_flag"
		return refused
	if GameState.flag_is_true(defeated_flag):
		refused["blocked_by"] = "already_resolved"
		return refused
	GameState.set_flag(defeated_flag, true)
	var foes := _defeated_attributes(EncounterCatalog.make_actors(bypass_encounter_id))
	var cause := "Got past %s (%s)" % [String(bypass_encounter_id), String(bypass_kind)]
	var earned := GameState.kill_xp_for_lead(foes)
	var levels: Dictionary = {}
	if earned > 0:
		levels = GameState.award_party_kill_xp(foes, cause)
	return {"allowed": true, "xp_awarded": earned, "levels_gained": levels, "cause": cause}


## Kill XP scales per member against each foe (Advancement.kill_xp_for), so the award
## carries the foes' grit and muster rather than a pre-summed total.
## #612: the fight's enemies, the surrendered included: they left `enemies` when they knelt, but
## loot, XP and the victory's ledger treat them as defeated foes (owner 2026-12-21).
func _fought_enemies() -> Array[BattleActor]:
	var fought: Array[BattleActor] = []
	fought.append_array(enemies)
	if controller != null:
		for actor: BattleActor in controller.surrendered_actors():
			if not fought.has(actor):
				fought.append(actor)
	return fought


func _defeated_attributes(foes: Array) -> Array[Vector2i]:
	var attributes: Array[Vector2i] = []
	for foe: BattleActor in foes:
		attributes.append(Vector2i(foe.attribute_value(&"grit"), foe.attribute_value(&"muster")))
	return attributes


func _apply_flee_consequence(result: BattleResult, outcome: Dictionary) -> void:
	_apply_authored_flags(outcome.get("flags", {}), result)
	var consequence_flag := _consequence_flag(result.outcome_id)
	var already_recorded := (
		not consequence_flag.is_empty() and GameState.flag_is_true(consequence_flag)
	)
	if not consequence_flag.is_empty():
		GameState.set_flag(consequence_flag, true)
	if already_recorded:
		return

	var faction := str(outcome.get("faction", _definition.get("loss_faction", "")))
	var delta := float(outcome.get("delta", _definition.get("loss_delta", 0.0)))
	if faction.is_empty() and not enemies.is_empty():
		faction = enemies[0].loss_faction
		delta = enemies[0].loss_delta
	var scene := _outcome_scene(outcome)
	if not faction.is_empty():
		Reputation.record("player", faction, delta, result.cause, scene)
	_record_renown(outcome, &"infamy", absf(delta), result.cause, scene)
	SaveGame.request_checkpoint(
		SaveGame.Checkpoint.ENCOUNTER_RESOLUTION, String(encounter_id) + "-fled"
	)


func _record_renown(
	outcome: Dictionary,
	fallback_kind: StringName,
	fallback_delta: float,
	fallback_cause: String,
	scene: String,
) -> void:
	var delta := float(outcome.get("renown", fallback_delta))
	if is_zero_approx(delta):
		return
	var kind := StringName(outcome.get("renown_kind", fallback_kind))
	var cause := str(outcome.get("renown_cause", fallback_cause))
	if kind == &"infamy":
		Renown.gain_infamy("player", delta, cause, scene)
	else:
		Renown.gain_reputation("player", delta, cause, scene)


func _outcome_scene(outcome: Dictionary) -> String:
	return str(outcome.get("scene", _definition.get("scene", "field")))


func _apply_loss_consequence(result: BattleResult) -> void:
	var authored_loss := EncounterCatalog.loss(encounter_id)
	_apply_authored_flags(authored_loss.get("flags", {}), result)
	var consequence_flag := _consequence_flag(result.outcome_id)
	if not consequence_flag.is_empty() and GameState.flag_is_true(consequence_flag):
		return
	if not consequence_flag.is_empty():
		GameState.set_flag(consequence_flag, true)

	var faction := str(authored_loss.get("faction", ""))
	var delta := float(authored_loss.get("delta", 0.0))
	var cause := str(authored_loss.get("cause", result.cause))
	if not enemies.is_empty():
		faction = faction if not faction.is_empty() else enemies[0].loss_faction
		delta = delta if delta != 0.0 else enemies[0].loss_delta
		cause = cause if not cause.is_empty() else enemies[0].loss_cause
	if not faction.is_empty():
		Reputation.record("player", faction, delta, cause, "field")
		SaveGame.request_checkpoint(
			SaveGame.Checkpoint.ENCOUNTER_RESOLUTION, String(encounter_id) + "-defeat"
		)


func _apply_authored_flags(raw_flags: Variant, result: BattleResult) -> void:
	if not raw_flags is Dictionary:
		return
	for flag_key: Variant in raw_flags:
		var value: Variant = raw_flags[flag_key]
		if value is String:
			match value:
				"$outcome_id":
					value = String(result.outcome_id)
				"$cause":
					value = result.cause
				"$message":
					value = result.message
		GameState.set_flag(str(flag_key), value)


func _record_last_outcome(result: BattleResult) -> void:
	var outcome_flag := _outcome_flag()
	if not outcome_flag.is_empty():
		GameState.set_flag(outcome_flag, String(result.outcome_id))


func _loss_cause() -> String:
	var configured := str(_definition.get("loss_cause", ""))
	if not configured.is_empty():
		return configured
	if not enemies.is_empty() and not enemies[0].loss_cause.is_empty():
		return enemies[0].loss_cause
	return "The company was driven back by the opposition."


func _flee_cause() -> String:
	var outcome := EncounterCatalog.outcome(encounter_id, OUTCOME_FLED)
	var configured := str(outcome.get("cause", ""))
	if not configured.is_empty():
		return configured
	return "The company chose to preserve its strength and withdraw."


func _outcome_flag() -> String:
	if encounter_id.is_empty():
		return ""
	return "encounter_" + String(encounter_id).replace("-", "_") + "_outcome"


func _consequence_flag(outcome_id: StringName) -> String:
	if encounter_id.is_empty():
		return ""
	return (
		"encounter_" + String(encounter_id).replace("-", "_") + "_"
		+ String(outcome_id) + "_consequence"
	)


## Runs at every finish (victory, defeat, flee). Injury contract (task 9): serious records
## are written back and persist until treated; minor ones end with the fight. Defeat halves
## HP but does not clear injuries — revival is not treatment.
func _sync_party_hp() -> void:
	for actor in allies:
		if actor.party_index >= 0 and actor.party_index < GameState.party.size():
			GameState.party[actor.party_index].hp = actor.hp
			GameState.party[actor.party_index].breath = actor.breath
			GameState.party[actor.party_index].injuries = CombatInjury.persistent_records(actor.injuries)
	GameState.party_changed.emit()


## `joining` is the late arrivals alone, so a foe met at the opening isn't counted as met again.
func _prepare_enemy_knowledge(joining: Array[BattleActor] = []) -> void:
	var lore_percent := 0.0
	for member: PartyMember in GameState.party:
		lore_percent = maxf(lore_percent, SkillCheck.preview("recall", member))
	# Lore-Hoarder (owner 2026-12-21, character-build §5): the first fight against a creature
	# type marks its defining weaknesses discovered, as Sacred Clarity's scan does.
	var hoarder := GeneralPerks.party_holds(GameState.party, GeneralPerks.LORE_HOARDER)
	var recorded_archetypes := {}
	var arriving := enemies if joining.is_empty() else joining
	if not joining.is_empty():
		for present: BattleActor in enemies:
			if not joining.has(present):
				recorded_archetypes[String(present.archetype_id)] = true
	for target: BattleActor in arriving:
		if target.archetype_id.is_empty():
			continue
		var archetype_key := String(target.archetype_id)
		if not recorded_archetypes.has(archetype_key):
			var prior_encounters := GameState.prior_archetype_encounters(target.archetype_id)
			for weakness: Dictionary in CombatIdentityCatalog.discovery_candidates(
				target.archetype_id, lore_percent, prior_encounters
			):
				GameState.discover_weakness(
					target.archetype_id, StringName(weakness.get("id", ""))
				)
			if hoarder and prior_encounters == 0:
				for weakness: Dictionary in CombatIdentityCatalog.weaknesses_for(target.archetype_id):
					GameState.discover_weakness(
						target.archetype_id, StringName(str(weakness.get("id", "")))
					)
			GameState.record_archetype_encounter(target.archetype_id)
			recorded_archetypes[archetype_key] = true
		target.discovered_weakness_ids = GameState.discovered_weaknesses(target.archetype_id)


func _resolved_action_options(
	action: CombatAction, _target: BattleActor, options: Dictionary
) -> Dictionary:
	var resolved := options.duplicate(true)
	if (
		action != null
		and action.kind == CombatAction.Kind.CAST
		and str(resolved.get("ability_id", "")).is_empty()
	):
		var ability_id := controller.default_ability_id(current_ally()) if controller != null else ""
		if not ability_id.is_empty():
			resolved["ability_id"] = ability_id
	return resolved


func _speech_hook() -> Dictionary:
	var raw_hooks: Variant = _definition.get("speech_hooks", [])
	if raw_hooks is Dictionary:
		return raw_hooks.duplicate(true)
	if raw_hooks is Array:
		for raw_hook: Variant in raw_hooks:
			if raw_hook is Dictionary:
				return raw_hook.duplicate(true)
	return {}


func _speech_option(option_id: StringName) -> CombatSpeechOption:
	var raw_options: Variant = _speech_hook().get("options", [])
	if not raw_options is Array:
		return null
	for raw_option: Variant in raw_options:
		if raw_option is Dictionary and StringName(raw_option.get("id", "")) == option_id:
			return CombatSpeechOption.from_dict(raw_option)
	return null


func _action_by_id(action_id: StringName) -> CombatAction:
	for action in available_actions():
		if action.id == action_id:
			return action
	return null


func _living_enemy(preferred: int) -> BattleActor:
	if preferred >= 0 and preferred < enemies.size() and enemies[preferred].is_alive():
		return enemies[preferred]
	for actor in enemies:
		if actor.is_alive():
			return actor
	return null


func _default_ally(action: CombatAction, preferred: int) -> BattleActor:
	if preferred < 0 and bool(action.effect_payload.get("self_only", false)):
		return current_ally()
	return _living_ally(preferred)


func _living_ally(preferred: int) -> BattleActor:
	if preferred >= 0 and preferred < allies.size() and allies[preferred].is_alive():
		return allies[preferred]
	for actor in allies:
		if actor.is_alive() and actor != current_ally():
			return actor
	var actor := current_ally()
	return actor if actor != null and actor.is_alive() else null


func _shift_toward_center(amount: int) -> void:
	if balance > 0:
		shift_balance(-mini(balance, amount))
	elif balance < 0:
		shift_balance(mini(-balance, amount))


func _has_living(group: Array[BattleActor]) -> bool:
	return _next_living_index(group, -1) >= 0


func _next_living_index(group: Array[BattleActor], after: int) -> int:
	for i in range(after + 1, group.size()):
		if group[i].is_alive():
			return i
	return -1


func _default_outcome() -> StringName:
	if encounter_id.is_empty():
		return &"slain"
	return EncounterCatalog.default_outcome(encounter_id)


func _on_combat_event(event: CombatEvent) -> void:
	_combat_history.append(event)
	combat_event.emit(event)
	var snapshot: Dictionary = event.data.get("snapshot", {})
	balance = int(snapshot.get("balance", balance))
	if event.type == &"balance_changed":
		balance_changed.emit(balance)
	if event.type == &"enemy_turn_started":
		enemy_rounds += 1
	if event.type == &"measure_started":
		_propagate_session_alerts()
		_check_session_flee()
	if event.type == &"action_resolved":
		_resolve_downed_groups()
	if event.type == &"combatant_withdrew":
		_take_off_field(event.actor_id)
	if event.type == &"combatant_surrendered":
		_kneel_on_field(event.actor_id)
		_resolve_downed_groups()
	if event.type == &"surrender_resolved":
		_settle_surrender(event.actor_id, str(event.data.get("outcome", "")))
	if event.data.has("message"):
		last_message = str(event.data["message"])
	if controller != null:
		var active := controller.active_actor()
		active_ally_index = allies.find(active) if active != null else -1
	if current_target() == null or not current_target().is_alive():
		target_enemy_index = _next_living_index(enemies, -1)
	if event.type in [
		&"action_resolved", &"action_refused", &"turn_started", &"turn_ended",
	]:
		turn_resolved.emit()


func _on_controller_finished(
	state: CombatController.ResultState, outcome_id: StringName
) -> void:
	match state:
		CombatController.ResultState.VICTORY:
			_finish(
				BattleResult.State.VICTORY,
				_default_outcome() if outcome_id == &"slain" else outcome_id,
			)
		CombatController.ResultState.DEFEAT:
			_finish(BattleResult.State.DEFEAT, OUTCOME_DEFEAT)
		CombatController.ResultState.FLED:
			_finish(BattleResult.State.FLED, OUTCOME_FLED)


static func _blocked_reason(
	blocked_by: StringName, message: String, nearest_unblock: Dictionary
) -> Dictionary:
	return {
		"allowed": false,
		"blocked_by": blocked_by,
		"nearest_unblock": nearest_unblock.duplicate(true),
		"message": message,
	}


## #223 additive save key. Empty outside a live battle.
func class_resources_to_dict() -> Dictionary:
	if controller == null or ended:
		return {}
	return controller.class_resources_to_dict()


func restore_class_resources(data: Dictionary) -> void:
	_pending_class_resources = data.duplicate(true)
	if controller != null and not ended and not _pending_class_resources.is_empty():
		controller.restore_class_resources(_pending_class_resources)
		_pending_class_resources.clear()
