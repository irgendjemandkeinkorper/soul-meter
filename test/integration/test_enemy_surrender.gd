extends GdUnitTestSuite
## #612 (Roadmap P3.11), owner rulings 2026-12-21: a fleeing thinking foe surrenders. For now only
## the Gnaal Rift-Scavenger yields; beasts, hounds and the dead fight to the death, the Mustered
## Bloodbellow among them (item 88 (a): a dead soldier the muster keeps standing); a scavenger
## carrying stolen loot keeps running. A surrendered enemy drops its weapon,
## kneels in place, leaves charge time without being downed and never acts again; the party then
## spares it (+2 Soul, an act of Agreement) or finishes it (0 Soul), once, and GameState records
## the outcome durably. Numbers PROVISIONAL. Controller rules on a made-up square board; Battle's
## field half is in test_surrender_field.gd and the prompt in test_surrender_prompt.gd.

const GridMode := preload("res://test/helpers/grid_mode.gd")
const SCAVENGER := &"gnaal-rift-scavenger"
const BLOODBELLOW := &"mustered-bloodbellow"
const NEVER_YIELD: Array[StringName] = [
	&"gnaal-breach-hound", &"loam-maddened-boar", &"bog-wight", &"cleaned-jawbrace-guard",
	&"mustered-bloodbellow",
]

var _grid_before: Variant
var _controllers: Array[CombatController] = []
var _state_before: Dictionary


func before() -> void:
	_grid_before = GridMode.use_squares()


func after() -> void:
	GridMode.restore(_grid_before)


func before_test() -> void:
	_state_before = GameState.to_dict()
	GameState.inventory.clear()
	GameState.surrender_outcomes.clear()
	GameState.set_soul_meter_with_cause(50.0, "test:start")


func after_test() -> void:
	for controller: CombatController in _controllers:
		for actor: BattleActor in controller.allies + controller.enemies + controller.surrendered_actors():
			if actor.class_resource != null:
				actor.class_resource.host = null
	_controllers.clear()
	GameState.from_dict(_state_before)


# --- Data -------------------------------------------------------------------------------------

func test_only_thinking_foes_carry_flee_and_sparing_pays_two() -> void:
	var rules := load("res://data/combat/combat_rules.tres") as CombatRules
	assert_array(rules.enemy_intent_sets[String(SCAVENGER)]).contains(["flee"])
	assert_array(rules.enemy_intent_sets[String(BLOODBELLOW)]).contains_exactly(["call", "hold"])
	for archetype: StringName in NEVER_YIELD:
		assert_bool((rules.enemy_intent_sets.get(String(archetype), []) as Array).has("flee")).override_failure_message(
			"%s must fight to the death" % archetype
		).is_false()
	assert_float(rules.surrender_spare_soul).is_equal(2.0)
	assert_float(rules.enemy_flee_hp_fraction).is_equal(0.25)


# --- Surrender ----------------------------------------------------------------------------------

func test_a_broken_scavenger_plans_a_surrender_and_the_read_says_so() -> void:
	var ally := _actor("Vex", 100)
	var scavenger := _enemy("Scavenger", SCAVENGER)
	scavenger.hp = 4  # 4 / 20 < 25%
	var c := _fight([ally], [scavenger], {ally: Vector2i(4, 4), scavenger: Vector2i(5, 4)})
	assert_str(str(c.plan_enemy_turn(scavenger)["kind"])).is_equal("surrender")
	assert_str(c.intent_kind_of(scavenger)).override_failure_message("it shows the flee icon").is_equal("flee")
	assert_bool(c.lock_enemy_intent(scavenger.combat_id, ally.combat_id).allowed).is_true()
	var shown := c.shown_intent(scavenger)
	assert_str(str(shown["kind"])).override_failure_message("Sacred Clarity's read names it").is_equal("surrender")
	assert_str(CTTimelineRegion.intent_line(shown)).contains("surrender")
	assert_bool(shown.has("hit_chance")).override_failure_message("a surrender has no strike odds").is_false()


func test_a_fleeing_scavenger_surrenders_in_place_and_leaves_charge_time() -> void:
	var ally := _actor("Vex", 100)
	var scavenger := _enemy("Scavenger", SCAVENGER)
	scavenger.hp = 4
	var boar := _enemy("Boar", &"loam-maddened-boar")
	var c := _fight([ally], [scavenger, boar], {ally: Vector2i(4, 4), scavenger: Vector2i(5, 4), boar: Vector2i(8, 8)})
	var stand := _cell_of(c, scavenger)
	var knelt := _run_until(c, scavenger, &"combatant_surrendered")
	assert_str(str(knelt.data.get("message", ""))).contains("Scavenger throws down the weapon and kneels")
	assert_bool(bool(knelt.data.get("weapon_dropped", false))).is_true()
	assert_str(str(knelt.data.get("intent", ""))).override_failure_message("the turn carries out the flee icon").is_equal("flee")
	assert_bool(scavenger.is_alive()).override_failure_message("kneeling, not downed").is_true()
	assert_bool(c.enemies.has(scavenger)).override_failure_message("out of the fight").is_false()
	assert_bool(c.scheduler.to_dict().get("charge", {}).has(String(scavenger.combat_id))).override_failure_message(
		"out of charge time"
	).is_false()
	assert_that(c.battlefield.cell_of(scavenger)).override_failure_message("kneels where it stood").is_equal(stand)
	var query: Dictionary = c.battlefield.cell_query(stand)
	assert_str(str(query.get("occupant_id", ""))).override_failure_message("its body keeps the step").is_equal(
		String(scavenger.combat_id)
	)
	assert_bool(c.battlefield.has_combatant(scavenger)).override_failure_message("no side counts it").is_false()
	assert_bool(c.surrender_pending(scavenger.combat_id)).is_true()
	assert_array(c.pending_surrenders()).contains_exactly([scavenger.combat_id])
	var kneeling: Array = c.snapshot()["kneeling"]
	assert_int(kneeling.size()).is_equal(1)
	assert_bool(bool(kneeling[0]["surrendered"])).is_true()
	assert_int(int(kneeling[0]["hp"])).is_equal(4)
	assert_str(String(kneeling[0]["position"])).is_equal(String(c.battlefield.position_of(scavenger)))
	assert_int(c.state).override_failure_message("the boar still stands").is_not_equal(CombatController.State.FINISHED)
	# It never acts again: the fight runs on and every event it is named in is someone else's doing.
	var acted: Array[String] = []
	c.event_emitted.connect(func(event: CombatEvent) -> void:
		if event.actor_id == scavenger.combat_id:
			acted.append(String(event.type))
	)
	for step: int in 12:
		_party_waits(c)
	assert_array(acted).override_failure_message("a surrendered enemy acted: %s" % str(acted)).is_empty()
	assert_bool(scavenger.is_alive() and c.surrender_pending(scavenger.combat_id)).is_true()


func test_the_fight_ends_when_no_standing_enemy_is_left() -> void:
	var ally := _actor("Vex", 100)
	var scavenger := _enemy("Scavenger", SCAVENGER)
	scavenger.hp = 4
	var c := _fight([ally], [scavenger], {ally: Vector2i(4, 4), scavenger: Vector2i(5, 4)})
	var finished: Array[int] = []
	c.battle_finished.connect(func(result: CombatController.ResultState, _outcome: StringName) -> void:
		finished.append(result)
	)
	_run_until(c, scavenger, &"combatant_surrendered")
	for step: int in 3:
		if c.state != CombatController.State.FINISHED:
			_party_waits(c)
	assert_array(finished).override_failure_message("kneeling is not standing").contains_exactly(
		[CombatController.ResultState.VICTORY]
	)
	assert_bool(c.surrender_pending(scavenger.combat_id)).override_failure_message(
		"the choice is still to make after the fight is won"
	).is_true()


## Item 88 (a), owner 2026-12-21: the Mustered Bloodbellow is dead, a soldier the chasm's muster
## keeps standing. Broken, it fights on as before #612, and a forced surrender is refused.
func test_a_broken_bloodbellow_fights_on() -> void:
	var ally := _actor("Vex", 100)
	var bellow := _enemy("Bloodbellow", BLOODBELLOW)
	bellow.hp = 4  # 4 / 20 < 25%
	var c := _fight([ally], [bellow], {ally: Vector2i(4, 4), bellow: Vector2i(5, 4)})
	var kind := str(c.plan_enemy_turn(bellow)["kind"])
	assert_bool(kind in ["surrender", "flee"]).override_failure_message("planned %s" % kind).is_false()
	assert_str(c.intent_kind_of(bellow)).is_not_equal("flee")
	var refused := c.surrender(bellow)
	assert_str(str(refused.get("blocked_by", ""))).is_equal("never_yields")
	var seen: Array[String] = []
	c.event_emitted.connect(func(event: CombatEvent) -> void:
		if event.actor_id == bellow.combat_id:
			seen.append(String(event.type))
	)
	for step: int in 8:
		_party_waits(c)
	assert_bool(seen.has("combatant_surrendered")).is_false()
	assert_bool(seen.has("action_resolved") or seen.has("enemy_called")).override_failure_message(
		"it fought on: %s" % str(seen)
	).is_true()
	assert_bool(c.enemies.has(bellow)).is_true()
	assert_bool(c.scheduler.to_dict().get("charge", {}).has(String(bellow.combat_id))).is_true()
	assert_array(c.surrendered_ids()).is_empty()


func test_beasts_hounds_and_the_dead_never_surrender() -> void:
	for archetype: StringName in NEVER_YIELD:
		var ally := _actor("Vex", 100)
		var foe := _enemy(String(archetype), archetype)
		foe.hp = 2
		var c := _fight([ally], [foe], {ally: Vector2i(4, 4), foe: Vector2i(5, 4)})
		var kind := str(c.plan_enemy_turn(foe).get("kind", ""))
		assert_bool(kind in ["surrender", "flee"]).override_failure_message("%s planned %s" % [archetype, kind]).is_false()
		var seen: Array[String] = []
		c.event_emitted.connect(func(event: CombatEvent) -> void:
			if event.actor_id == foe.combat_id:
				seen.append(String(event.type))
		)
		for step: int in 8:
			_party_waits(c)
		assert_bool(seen.has("combatant_surrendered")).override_failure_message("%s surrendered" % archetype).is_false()
		assert_bool(c.enemies.has(foe)).override_failure_message("%s left the fight" % archetype).is_true()
		assert_bool(seen.has("action_resolved") or seen.has("enemy_called")).override_failure_message(
			"%s fought on: %s" % [archetype, str(seen)]
		).is_true()


func test_a_scavenger_holding_loot_keeps_running() -> void:
	var ally := _actor("Vex", 100)
	var scavenger := _enemy("Scavenger", SCAVENGER)
	scavenger.hp = 4
	var c := _fight([ally], [scavenger], {ally: Vector2i(4, 4), scavenger: Vector2i(5, 4)})
	c._held_loot[scavenger.combat_id] = {"item_id": "consumables/bitterleaf_poultice", "name": "Bitterleaf Poultice", "from_id": ""}
	c.intent_planner.invalidate()
	assert_str(str(c.plan_enemy_turn(scavenger)["kind"])).is_equal("flee")
	var refused := c.surrender(scavenger)
	assert_bool(bool(refused.get("allowed", true))).is_false()
	assert_str(str(refused.get("blocked_by", ""))).is_equal("holds_loot")
	var before := GridMetric.distance(_cell_of(c, scavenger), Vector2i(4, 4))
	var done := _run_until(c, scavenger, &"action_resolved")
	assert_str(str(done.data.get("intent", ""))).is_equal("flee")
	assert_bool(c.enemies.has(scavenger)).override_failure_message("a thief with loot never kneels").is_true()
	assert_int(GridMetric.distance(_cell_of(c, scavenger), Vector2i(4, 4))).is_greater(before)
	assert_array(c.surrendered_ids()).is_empty()


# --- The choice ---------------------------------------------------------------------------------

func test_sparing_pays_two_soul_and_writes_one_agreement_outcome() -> void:
	var c := _knelt_scavenger()
	var scavenger := c.surrendered_actor(c.pending_surrenders()[0])
	var recorded: Array[Dictionary] = []
	GameState.surrender_recorded.connect(func(row: Dictionary) -> void: recorded.append(row))
	var spared := c.resolve_surrender(scavenger.combat_id, CombatController.SURRENDER_SPARED)
	assert_bool(bool(spared.get("allowed", false))).override_failure_message(str(spared)).is_true()
	assert_float(GameState.soul_meter).is_equal(52.0)
	assert_float(float(spared["soul"])).is_equal(2.0)
	var rows := GameState.surrender_outcome_entries()
	assert_int(rows.size()).is_equal(1)
	assert_str(str(rows[0]["outcome"])).is_equal("spared")
	assert_str(str(rows[0]["archetype_id"])).is_equal(String(SCAVENGER))
	assert_str(str(rows[0]["encounter_id"])).is_equal("surrender")
	assert_float(float(rows[0]["soul"])).is_equal(2.0)
	assert_array(rows[0]["tags"]).contains_exactly([DomSideQuest.ACT_OF_AGREEMENT_TAG])
	assert_int(recorded.size()).is_equal(1)
	var soul_row: Dictionary = GameState.soul_log_entries().back()
	assert_str(str(soul_row["cause"])).is_equal("surrender:spared:%s" % SCAVENGER)
	assert_str(SoulLog.label_for(str(soul_row["cause"]))).is_equal("Spared — Gnaal Rift Scavenger")
	# Offered once: a second answer is refused and writes nothing.
	for outcome: String in [CombatController.SURRENDER_SPARED, CombatController.SURRENDER_FINISHED]:
		var again := c.resolve_surrender(scavenger.combat_id, outcome)
		assert_str(str(again.get("blocked_by", ""))).is_equal("already_decided")
	assert_int(GameState.surrender_outcome_entries().size()).is_equal(1)
	assert_float(GameState.soul_meter).is_equal(52.0)
	assert_bool(scavenger.is_alive()).is_true()
	assert_bool(c.pending_surrenders().is_empty()).is_true()
	assert_array(c.snapshot()["kneeling"]).override_failure_message("spared, it has left").is_empty()
	assert_object(c.battlefield.cell_of(scavenger)).override_failure_message("its step is free").is_null()


func test_finishing_pays_nothing_and_writes_one_outcome() -> void:
	var c := _knelt_scavenger()
	var scavenger := c.surrendered_actor(c.pending_surrenders()[0])
	var finished := c.resolve_surrender(scavenger.combat_id, CombatController.SURRENDER_FINISHED)
	assert_bool(bool(finished.get("allowed", false))).is_true()
	assert_str(str(finished.get("record", {}).get("outcome", ""))).is_equal("finished")
	assert_float(GameState.soul_meter).is_equal(50.0)
	assert_bool(scavenger.is_alive()).override_failure_message("it dies where it knelt").is_false()
	var rows := GameState.surrender_outcome_entries()
	assert_int(rows.size()).is_equal(1)
	assert_str(str(rows[0]["outcome"])).is_equal("finished")
	assert_array(rows[0]["tags"]).is_empty()
	assert_float(float(rows[0]["soul"])).is_equal(0.0)
	assert_int(GameState.surrender_count("finished")).is_equal(1)
	assert_int(GameState.surrender_count("spared")).is_equal(0)
	var kneeling: Array = c.snapshot()["kneeling"]
	assert_int(kneeling.size()).override_failure_message("the body stays where it knelt").is_equal(1)
	assert_int(int(kneeling[0]["hp"])).is_equal(0)
	assert_str(str(c.resolve_surrender(scavenger.combat_id, CombatController.SURRENDER_SPARED).get("blocked_by", ""))).is_equal(
		"already_decided"
	)


func test_an_unknown_choice_or_enemy_is_refused() -> void:
	var c := _knelt_scavenger()
	var id := c.pending_surrenders()[0]
	assert_str(str(c.resolve_surrender(id, "mercy").get("blocked_by", ""))).is_equal("unknown_choice")
	assert_str(str(c.resolve_surrender(&"nobody", CombatController.SURRENDER_SPARED).get("blocked_by", ""))).is_equal("unknown_target")
	assert_bool(c.surrender_pending(id)).is_true()
	assert_array(GameState.surrender_outcome_entries()).is_empty()


func test_a_lost_fight_lapses_the_choice_and_records_nothing() -> void:
	var ally := _actor("Vex", 100)
	var scavenger := _enemy("Scavenger", SCAVENGER)
	scavenger.hp = 4
	var boar := _enemy("Boar", &"loam-maddened-boar")
	var c := _fight([ally], [scavenger, boar], {ally: Vector2i(4, 4), scavenger: Vector2i(5, 4), boar: Vector2i(8, 8)})
	assert_bool(bool(c.surrender(scavenger).get("allowed", false))).is_true()
	c.force_finish(CombatController.ResultState.FLED, &"fled")
	assert_str(c.surrender_outcome(scavenger.combat_id)).is_equal(CombatController.SURRENDER_LAPSED)
	assert_bool(c.pending_surrenders().is_empty()).is_true()
	assert_str(str(c.resolve_surrender(scavenger.combat_id, CombatController.SURRENDER_SPARED).get("blocked_by", ""))).is_equal(
		"already_decided"
	)
	assert_array(GameState.surrender_outcome_entries()).is_empty()


# --- Durable ------------------------------------------------------------------------------------

func test_the_outcome_survives_a_save_round_trip() -> void:
	var c := _knelt_scavenger()
	c.resolve_surrender(c.pending_surrenders()[0], CombatController.SURRENDER_SPARED)
	var other := _knelt_scavenger()
	other.resolve_surrender(other.pending_surrenders()[0], CombatController.SURRENDER_FINISHED)
	var expected := GameState.surrender_outcome_entries()
	assert_int(expected.size()).is_equal(2)
	# Through bytes, as the save file stores it (`SaveGame` writes the payload with `store_var`).
	var saved: Variant = bytes_to_var(var_to_bytes(GameState.to_dict()))
	GameState._seed_demo_data()  # what `SaveGame.new_game()` runs
	assert_array(GameState.surrender_outcome_entries()).override_failure_message("a new game starts clean").is_empty()
	assert_bool(GameState.from_dict(saved as Dictionary)).is_true()
	var loaded := GameState.surrender_outcome_entries()
	assert_int(loaded.size()).is_equal(2)
	for index: int in 2:
		for key: String in ["index", "outcome", "archetype_id", "name", "encounter_id"]:
			assert_str(str(loaded[index][key])).override_failure_message(key).is_equal(str(expected[index][key]))
		assert_float(float(loaded[index]["soul"])).is_equal(float(expected[index]["soul"]))
		assert_array(loaded[index]["tags"]).is_equal(expected[index]["tags"])
	assert_int(GameState.surrender_count("spared")).is_equal(1)
	assert_int(GameState.surrender_count("finished")).is_equal(1)


func test_an_older_save_or_a_bad_row_loads_clean() -> void:
	var data := GameState.to_dict()
	data.erase("surrender_outcomes")
	assert_bool(GameState.from_dict(data)).is_true()
	assert_array(GameState.surrender_outcome_entries()).override_failure_message("absent key: empty record").is_empty()
	data["surrender_outcomes"] = [
		{"index": 1, "outcome": "spared", "archetype_id": "gnaal-rift-scavenger", "soul": 2.0, "tags": ["act_of_agreement"]},
		{"index": 2, "outcome": "befriended"},
		"not a row",
		{"index": 1, "outcome": "finished"},
		{"index": 3, "outcome": "finished", "archetype_id": "gnaal-rift-scavenger"},
	]
	assert_bool(GameState.from_dict(data)).is_true()
	var rows := GameState.surrender_outcome_entries()
	assert_int(rows.size()).is_equal(2)
	assert_int(int(rows[1]["index"])).is_equal(3)
	data["surrender_outcomes"] = {"index": 1}
	assert_bool(GameState.from_dict(data)).override_failure_message("a non-array record is refused").is_false()


# --- Fixture ------------------------------------------------------------------------------------

## A fight whose only foe has just surrendered: the party's choice is all that is left.
func _knelt_scavenger() -> CombatController:
	var ally := _actor("Vex", 100)
	var foe := _enemy("Scavenger", SCAVENGER)
	foe.hp = 4
	var c := _fight([ally], [foe], {ally: Vector2i(4, 4), foe: Vector2i(5, 4)}, &"surrender")
	_run_until(c, foe, &"combatant_surrendered")
	assert_bool(c.surrender_pending(foe.combat_id)).is_true()
	return c


## Ends the party's turns until `enemy` emits an event of `type` (for `action_resolved`, one that
## carries an intent): that event.
func _run_until(c: CombatController, enemy: BattleActor, type: StringName) -> CombatEvent:
	var seen: Array[CombatEvent] = []
	var listener := func(event: CombatEvent) -> void:
		if event.actor_id != enemy.combat_id or event.type != type:
			return
		if type == &"action_resolved" and not event.data.has("intent"):
			return
		seen.append(event)
	c.event_emitted.connect(listener)
	for step: int in 30:
		if not seen.is_empty() or c.state == CombatController.State.FINISHED:
			break
		_party_waits(c)
	c.event_emitted.disconnect(listener)
	assert_array(seen).override_failure_message("%s never emitted %s" % [enemy.display_name, type]).is_not_empty()
	return seen[0] if not seen.is_empty() else CombatEvent.new()


func _party_waits(c: CombatController) -> void:
	if c.state == CombatController.State.FINISHED:
		return
	var active := c.active_actor()
	if active != null and c.allies.has(active):
		if not c.submit_action(&"guard").allowed:
			c.end_turn()
	else:
		c.end_turn()


func _fight(party: Array, foes: Array, cells: Dictionary, encounter: StringName = &"surrender") -> CombatController:
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	var model := GridBattlefieldModel.new()
	model.configure(rules)
	model.build_grid(_ground(10, 10))
	assert_bool(model.configure_initial_cells(cells).allowed).is_true()
	var c := CombatController.new()
	c.configure(CombatActionCatalog.all(), model, rules)
	var allies: Array[BattleActor] = []
	allies.assign(party)
	var enemies: Array[BattleActor] = []
	enemies.assign(foes)
	c.start(allies, enemies, encounter)
	_controllers.append(c)
	return c


func _cell_of(c: CombatController, actor: BattleActor) -> Vector2i:
	return c.battlefield.describe_position(c.battlefield.position_of(actor))["cell"]


func _ground(width: int, height: int) -> TileMapLayer:
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(64, 32)
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(Image.create(64, 32, false, Image.FORMAT_RGBA8))
	source.texture_region_size = Vector2i(64, 32)
	source.create_tile(Vector2i.ZERO)
	tile_set.add_source(source, 0)
	var ground := auto_free(TileMapLayer.new()) as TileMapLayer
	ground.tile_set = tile_set
	for x: int in width:
		for y: int in height:
			ground.set_cell(Vector2i(x, y), 0, Vector2i.ZERO)
	return ground


func _actor(display_name: String, hp: int) -> BattleActor:
	var actor := BattleActor.new()
	actor.display_name = display_name
	actor.hp = hp
	actor.max_hp = 100
	actor.attack = 5
	actor.defense = 1
	return actor


func _enemy(display_name: String, archetype: StringName) -> BattleActor:
	var actor := BattleActor.new()
	actor.display_name = display_name
	actor.archetype_id = archetype
	actor.hp = 20
	actor.max_hp = 20
	actor.attack = 6
	actor.defense = 1
	return actor
