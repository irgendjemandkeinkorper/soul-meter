extends GdUnitTestSuite
## #606 part 1 (Roadmap P3.4): the Dorthkor Road demons' special moves, owner rulings 2026-12-21.
## The Gnaal Breach-Hound's Hamstring Lunge (leap in up to two steps, bite a leg, the leg injury
## always lands on a hit) and the Gnaal Rift-Scavenger's Snatch and run (a hit takes the party's
## most valuable food, medicine or material; it then flees, escapes 8+ steps clear with it, or
## drops it where it falls). Every number PROVISIONAL. A made-up square board, so the suite pins
## squares; the hex lunge is in test_enemy_road_demons_hex.gd.

const GridMode := preload("res://test/helpers/grid_mode.gd")
const LEG_ANATOMY := {
	"torso": {"display_name": "Torso", "exposed": true, "hidden_by_cover": true},
	"leg": {"display_name": "Leg", "exposed": true, "hidden_by_cover": false},
}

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


func after_test() -> void:
	for controller: CombatController in _controllers:
		for actor: BattleActor in controller.allies + controller.enemies:
			if actor.class_resource != null:
				actor.class_resource.host = null
	_controllers.clear()
	GameState.from_dict(_state_before)


# --- Data -----------------------------------------------------------------------------------

func test_the_rules_carry_the_two_road_demon_moves() -> void:
	var rules := load("res://data/combat/combat_rules.tres") as CombatRules
	# Part 2 adds the four road foes' rows (test_enemy_road_foes_moves.gd).
	assert_str(str(rules.enemy_abilities.get("gnaal-breach-hound", ""))).is_equal("gnaal-hamstring-lunge")
	assert_str(str(rules.enemy_abilities.get("gnaal-rift-scavenger", ""))).is_equal("gnaal-snatch")
	assert_int(rules.enemy_abilities.size()).is_equal(6)
	assert_int(rules.enemy_lunge_reach).is_equal(2)
	assert_int(rules.enemy_escape_distance).is_equal(8)
	var lunge := CombatActionCatalog.by_id(&"gnaal-hamstring-lunge")
	var snatch := CombatActionCatalog.by_id(&"gnaal-snatch")
	assert_object(lunge).is_not_null()
	assert_object(snatch).is_not_null()
	assert_bool(lunge.player_available or snatch.player_available).override_failure_message(
		"enemy-only moves"
	).is_false()
	assert_str(str(lunge.effect_payload.get("enemy_move", ""))).is_equal("hamstring_lunge")
	assert_str(str(snatch.effect_payload.get("enemy_move", ""))).is_equal("snatch")
	assert_str(String(lunge.effect_id)).override_failure_message("an aimed attack carries no effect id").is_empty()
	assert_int(int(lunge.aim_profiles["leg"]["injury"]["chance_on_hit"])).is_equal(100)


# --- Hamstring Lunge ------------------------------------------------------------------------

func test_a_hound_in_reach_bites_an_unhurt_leg() -> void:
	var ally := _actor("Vex", 100)
	var hound := _enemy("Hound", &"gnaal-breach-hound")
	var c := _fight([ally], [hound], {ally: Vector2i(4, 4), hound: Vector2i(5, 4)})
	var plan := c.plan_enemy_turn(hound)
	assert_str(str(plan["kind"])).is_equal("strike")
	assert_str(str(plan["action_id"])).is_equal("gnaal-hamstring-lunge")
	assert_str(str(plan["aim_location"])).is_equal("leg")
	assert_bool(plan.has("leap_to")).override_failure_message("in reach: no leap").is_false()
	var done := _run_until_acts(c, hound)
	assert_str(str(done.data.get("action_id", ""))).is_equal("gnaal-hamstring-lunge")
	assert_str(str(done.data.get("aim_location", ""))).is_equal("leg")
	var hit := bool((done.data.get("resolution", {}) as Dictionary).get("hit", false))
	assert_bool(hit).override_failure_message("seed 0 lands this bite; the suite relies on it").is_true()
	assert_bool(ally.injuries.has("leg")).override_failure_message(
		"a landed lunge always hobbles: %s" % str(ally.injuries)
	).is_true()
	assert_str(str(done.data.get("message", ""))).contains("tears into Vex's leg")


func test_a_hobbled_or_legless_target_gets_the_plain_strike() -> void:
	var hobbled := _actor("Vex", 100)
	hobbled.injuries["leg"] = {"injury_id": "leg-hobbled", "location_id": "leg"}
	var hound := _enemy("Hound", &"gnaal-breach-hound")
	var c := _fight([hobbled], [hound], {hobbled: Vector2i(4, 4), hound: Vector2i(5, 4)})
	assert_str(str(c.plan_enemy_turn(hound)["action_id"])).is_equal("enemy-strike")
	var legless := _actor("Stone", 100)
	legless.anatomy = {}
	var hound_two := _enemy("Hound", &"gnaal-breach-hound")
	var c2 := _fight([legless], [hound_two], {legless: Vector2i(4, 4), hound_two: Vector2i(5, 4)})
	assert_str(str(c2.plan_enemy_turn(hound_two)["action_id"])).is_equal("enemy-strike")


func test_a_hound_two_steps_out_leaps_in_and_bites_as_one_order() -> void:
	var ally := _actor("Vex", 100)
	var hound := _enemy("Hound", &"gnaal-breach-hound")
	var c := _fight([ally], [hound], {ally: Vector2i(4, 4), hound: Vector2i(6, 4)})
	var plan := c.plan_enemy_turn(hound)
	assert_str(str(plan["kind"])).override_failure_message("a lunge in reach plans as a strike").is_equal("strike")
	assert_str(c.intent_kind_of(hound)).override_failure_message("the strike icon").is_equal("strike")
	assert_str(str(plan["action_id"])).is_equal("gnaal-hamstring-lunge")
	assert_bool(plan.has("leap_to")).is_true()
	var landing := Vector2i(int(plan["leap_cell"]["x"]), int(plan["leap_cell"]["y"]))
	assert_int(GridMetric.distance(landing, Vector2i(4, 4))).is_equal(1)
	assert_int(GridMetric.distance(landing, Vector2i(6, 4))).is_equal(1)
	var events: Array[CombatEvent] = []
	var listener := func(event: CombatEvent) -> void:
		if event.actor_id == hound.combat_id and event.type == &"action_resolved":
			events.append(event)
	c.event_emitted.connect(listener)
	_run_until_acts(c, hound, &"gnaal-hamstring-lunge")
	c.event_emitted.disconnect(listener)
	var ids: Array[String] = []
	for event: CombatEvent in events:
		ids.append(str(event.data.get("action_id", "")))
	assert_array(ids).override_failure_message("leap then bite in one turn: %s" % str(ids)).contains_exactly(
		["__enemy_grid_move__", "gnaal-hamstring-lunge"]
	)
	assert_str(str(events[1].data.get("intent", ""))).is_equal("strike")
	assert_that(_cell_of(c, hound)).is_equal(landing)


func test_three_steps_out_is_beyond_the_lunge() -> void:
	var ally := _actor("Vex", 100)
	var hound := _enemy("Hound", &"gnaal-breach-hound")
	var c := _fight([ally], [hound], {ally: Vector2i(4, 4), hound: Vector2i(7, 4)})
	var plan := c.plan_enemy_turn(hound)
	assert_str(str(plan["kind"])).is_equal("flank")
	assert_str(str(plan["action_id"])).is_equal("enemy-strike")


func test_no_open_step_beside_the_target_means_no_leap() -> void:
	var ally := _actor("Vex", 100)
	var hound := _enemy("Hound", &"gnaal-breach-hound")
	# Every step one away from both the hound (6,4) and Vex (4,4) is taken: (5,3), (5,4), (5,5).
	var wall_a := _actor("A", 100)
	var wall_b := _actor("B", 100)
	var wall_c := _actor("C", 100)
	var c := _fight([ally, wall_a, wall_b, wall_c], [hound], {
		ally: Vector2i(4, 4), wall_a: Vector2i(5, 3), wall_b: Vector2i(5, 4), wall_c: Vector2i(5, 5),
		hound: Vector2i(6, 4),
	})
	# The walls are in reach, so the hound bites one of them; it never plans a leap at Vex.
	var plan := c.plan_enemy_turn(hound)
	assert_bool(plan.has("leap_to")).is_false()
	assert_bool(c.intent_planner.lunge_cell(hound, ally) == null).is_true()


func test_sacred_clarity_names_the_lunge_and_the_turn_carries_it_out() -> void:
	var ally := _actor("Vex", 100)
	var hound := _enemy("Hound", &"gnaal-breach-hound")
	var c := _fight([ally], [hound], {ally: Vector2i(4, 4), hound: Vector2i(6, 4)})
	var read := c.lock_enemy_intent(hound.combat_id, ally.combat_id)
	assert_bool(bool(read.get("allowed", false))).is_true()
	var shown: Dictionary = c.shown_intent(hound)
	assert_str(str(shown.get("move_name", ""))).is_equal("Hamstring Lunge")
	assert_str(str(shown.get("action_id", ""))).is_equal("gnaal-hamstring-lunge")
	assert_str(str(shown.get("aim_location", ""))).is_equal("leg")
	assert_int(int(shown.get("injury_chance", 0))).is_equal(100)
	assert_bool(shown.has("hit_chance")).is_true()
	assert_str(CTTimelineRegion.intent_line(shown)).starts_with("→ Vex · Hamstring Lunge · leg · ")
	var done := _run_until_acts(c, hound, &"gnaal-hamstring-lunge")
	assert_str(str(done.data.get("action_id", ""))).is_equal(str(shown["action_id"]))
	assert_str(str(done.data.get("aim_location", ""))).is_equal(str(shown["aim_location"]))
	assert_str(String(done.target_id)).is_equal(str(shown["target_id"]))


# --- Snatch and run -------------------------------------------------------------------------

func test_the_most_valuable_stealable_unit_is_the_pick() -> void:
	assert_dict(CombatLoot.most_valuable(GameState)).override_failure_message("empty packs").is_empty()
	GameState.inventory.create_and_add_item(ItemIds.CONSUMABLES_HEARTHLOAF)
	GameState.inventory.create_and_add_item(ItemIds.CONSUMABLES_BITTERLEAF_POULTICE)
	GameState.inventory.create_and_add_item(ItemIds.CONSUMABLES_CLOTH_BANDAGE)
	var weapon := _a_weapon_id()
	GameState.inventory.create_and_add_item(weapon)
	var pick := CombatLoot.most_valuable(GameState)
	assert_str(str(pick.get("item_id", ""))).override_failure_message(
		"poultice (14) over bandage (10) and loaf (5); weapons are never stealable"
	).is_equal(ItemIds.CONSUMABLES_BITTERLEAF_POULTICE)
	assert_bool(CombatLoot.stealable(weapon)).is_false()
	assert_bool(CombatLoot.stealable(ItemIds.MATERIALS_LAMP_OIL)).is_true()


func test_a_scavenger_snatches_the_best_item_then_runs() -> void:
	GameState.inventory.create_and_add_item(ItemIds.CONSUMABLES_HEARTHLOAF)
	GameState.inventory.create_and_add_item(ItemIds.CONSUMABLES_BITTERLEAF_POULTICE)
	var ally := _actor("Vex", 100)
	var scavenger := _enemy("Scavenger", &"gnaal-rift-scavenger")
	var c := _fight([ally], [scavenger], {ally: Vector2i(4, 4), scavenger: Vector2i(5, 4)})
	var plan := c.plan_enemy_turn(scavenger)
	assert_str(str(plan["kind"])).is_equal("strike")
	assert_str(str(plan["action_id"])).is_equal("gnaal-snatch")
	var done := _run_until_acts(c, scavenger)
	assert_str(str(done.data.get("action_id", ""))).is_equal("gnaal-snatch")
	assert_bool(bool((done.data.get("resolution", {}) as Dictionary).get("hit", false))).override_failure_message(
		"seed 0 lands this snatch; the suite relies on it"
	).is_true()
	assert_bool(bool(done.data.get("snatched", false))).is_true()
	assert_str(str(done.data.get("item_id", ""))).is_equal(ItemIds.CONSUMABLES_BITTERLEAF_POULTICE)
	assert_int(GameState.item_count(ItemIds.CONSUMABLES_BITTERLEAF_POULTICE)).override_failure_message(
		"the poultice left the packs"
	).is_equal(0)
	assert_int(GameState.item_count(ItemIds.CONSUMABLES_HEARTHLOAF)).is_equal(1)
	assert_str(str(done.data.get("message", ""))).contains("rips Bitterleaf Poultice from Vex's pack")
	assert_bool(c.holds_loot(scavenger)).is_true()
	assert_bool(scavenger.hp >= scavenger.max_hp).override_failure_message("unhurt, and still").is_true()
	assert_str(str(c.plan_enemy_turn(scavenger)["kind"])).override_failure_message(
		"holding loot, it flees whatever its HP"
	).is_equal("flee")
	assert_bool(c.can_snatch(scavenger)).override_failure_message("once per fight").is_false()


func test_with_nothing_worth_taking_the_scavenger_just_strikes() -> void:
	var ally := _actor("Vex", 100)
	var scavenger := _enemy("Scavenger", &"gnaal-rift-scavenger")
	var c := _fight([ally], [scavenger], {ally: Vector2i(4, 4), scavenger: Vector2i(5, 4)})
	assert_str(str(c.plan_enemy_turn(scavenger)["action_id"])).is_equal("enemy-strike")


func test_a_thief_eight_steps_clear_escapes_with_the_item() -> void:
	GameState.inventory.create_and_add_item(ItemIds.CONSUMABLES_BITTERLEAF_POULTICE)
	var ally := _actor("Vex", 100)
	var scavenger := _enemy("Scavenger", &"gnaal-rift-scavenger")
	var hound := _enemy("Hound", &"gnaal-breach-hound")
	var c := _fight([ally], [scavenger, hound], {
		ally: Vector2i(1, 1), scavenger: Vector2i(2, 1), hound: Vector2i(1, 9),
	}, 12)
	_run_until_acts(c, scavenger, &"gnaal-snatch")
	assert_bool(c.holds_loot(scavenger)).is_true()
	# Carried off past the line: it starts its next turn eight steps from the party.
	assert_bool(bool(c.battlefield.displace(scavenger, Vector2i(10, 1)).get("allowed", false))).is_true()
	c.intent_planner.invalidate()
	var withdrew: Array[CombatEvent] = []
	var listener := func(event: CombatEvent) -> void:
		if event.type == &"combatant_withdrew":
			withdrew.append(event)
	c.event_emitted.connect(listener)
	for step: int in 30:
		if not withdrew.is_empty() or c.state == CombatController.State.FINISHED:
			break
		_party_waits(c)
	c.event_emitted.disconnect(listener)
	assert_array(withdrew).override_failure_message("the thief never left").has_size(1)
	assert_str(String(withdrew[0].actor_id)).is_equal(String(scavenger.combat_id))
	assert_str(str(withdrew[0].data.get("reason", ""))).is_equal("escaped")
	assert_str(str(withdrew[0].data.get("message", ""))).contains("slips away into the dark with your Bitterleaf Poultice")
	assert_bool(c.enemies.has(scavenger)).override_failure_message("off the roster: no kill XP").is_false()
	assert_bool(scavenger.is_alive()).override_failure_message("gone, not defeated").is_true()
	assert_array(c.recovered_spoils()).override_failure_message("the item went with it").is_empty()
	assert_int(GameState.item_count(ItemIds.CONSUMABLES_BITTERLEAF_POULTICE)).is_equal(0)
	assert_bool(c.state == CombatController.State.FINISHED).override_failure_message(
		"the hound still stands, so the fight goes on"
	).is_false()
	# The rest of the fight can still be won.
	var finished: Array = []
	c.battle_finished.connect(func(result_state: CombatController.ResultState, _id: StringName) -> void:
		finished.append(result_state))
	hound.hp = 0
	_party_waits(c)
	assert_array(finished).contains([CombatController.ResultState.VICTORY])


func test_a_thief_that_falls_drops_the_item_into_the_spoils() -> void:
	GameState.inventory.create_and_add_item(ItemIds.CONSUMABLES_BITTERLEAF_POULTICE)
	var ally := _actor("Vex", 100)
	var scavenger := _enemy("Scavenger", &"gnaal-rift-scavenger")
	var hound := _enemy("Hound", &"gnaal-breach-hound")
	var c := _fight([ally], [scavenger, hound], {
		ally: Vector2i(1, 1), scavenger: Vector2i(2, 1), hound: Vector2i(1, 9),
	}, 12)
	_run_until_acts(c, scavenger, &"gnaal-snatch")
	assert_bool(c.holds_loot(scavenger)).is_true()
	var dropped: Array[CombatEvent] = []
	c.event_emitted.connect(func(event: CombatEvent) -> void:
		if event.type == &"loot_dropped":
			dropped.append(event))
	scavenger.hp = 0
	_party_waits(c)
	assert_array(dropped).has_size(1)
	assert_str(str(dropped[0].data.get("message", ""))).contains("Your Bitterleaf Poultice lies in the dirt")
	assert_bool(c.holds_loot(scavenger)).is_false()
	assert_array(c.recovered_spoils()).is_equal([{"item_id": ItemIds.CONSUMABLES_BITTERLEAF_POULTICE, "quantity": 1}])


func test_the_ct_strip_line_names_a_special_move() -> void:
	assert_str(CTTimelineRegion.intent_line({
		"kind": "strike", "target_name": "Vex", "move_name": "Hamstring Lunge", "aim_location": "leg",
		"hit_chance": 74, "damage_on_hit": 6, "injury_chance": 100,
	})).is_equal("→ Vex · Hamstring Lunge · leg · 74% · 6 dmg · 100% injury")
	assert_str(CTTimelineRegion.intent_line({
		"kind": "strike", "target_name": "Vex", "hit_chance": 70, "damage_on_hit": 5,
	})).override_failure_message("the plain strike reads as before").is_equal("→ Vex · 70% · 5 dmg")


# --- Fixture --------------------------------------------------------------------------------

## Ends the party's turns (Guard, else end turn) until `enemy` resolves an action carrying an
## intent (`action_id` when given): that outcome.
func _run_until_acts(c: CombatController, enemy: BattleActor, action_id: StringName = &"") -> CombatEvent:
	var seen: Array[CombatEvent] = []
	var listener := func(event: CombatEvent) -> void:
		if event.actor_id != enemy.combat_id or event.type != &"action_resolved" or not event.data.has("intent"):
			return
		if action_id.is_empty() or StringName(str(event.data.get("action_id", ""))) == action_id:
			seen.append(event)
	c.event_emitted.connect(listener)
	for step: int in 30:
		if not seen.is_empty() or c.state == CombatController.State.FINISHED:
			break
		_party_waits(c)
	c.event_emitted.disconnect(listener)
	assert_array(seen).override_failure_message("%s never acted" % enemy.display_name).is_not_empty()
	return seen[0] if not seen.is_empty() else CombatEvent.new()


func _party_waits(c: CombatController) -> void:
	var active := c.active_actor()
	if active != null and c.allies.has(active):
		if not c.submit_action(&"guard").allowed:
			c.end_turn()
	else:
		c.end_turn()


func _fight(party: Array, foes: Array, cells: Dictionary, size: int = 10) -> CombatController:
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	var model := GridBattlefieldModel.new()
	model.configure(rules)
	model.build_grid(_ground(size, size))
	assert_bool(model.configure_initial_cells(cells).allowed).is_true()
	var c := CombatController.new()
	c.configure(CombatActionCatalog.all(), model, rules)
	var allies: Array[BattleActor] = []
	allies.assign(party)
	var enemies: Array[BattleActor] = []
	enemies.assign(foes)
	c.start(allies, enemies, &"road-demons")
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


func _a_weapon_id() -> String:
	for prototype_id: String in GameState.inventory.protoset.data:
		if prototype_id.begins_with("weapons/"):
			return prototype_id
	return ""


func _actor(display_name: String, hp: int) -> BattleActor:
	var actor := BattleActor.new()
	actor.display_name = display_name
	actor.hp = hp
	actor.max_hp = 100
	actor.attack = 5
	actor.defense = 1
	actor.anatomy = LEG_ANATOMY.duplicate(true)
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
