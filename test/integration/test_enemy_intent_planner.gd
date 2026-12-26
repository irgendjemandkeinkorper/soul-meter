extends GdUnitTestSuite
## #605 (Roadmap P3.3): the production intent planner. Owner rulings 2026-12-15 (intent sets,
## call, guard-ally, flee until #612), SR5 (a coarse icon on every alerted enemy) and the
## 2026-10-29 Sacred Clarity rulings (a read locks the intent; the enemy acts on what was shown).
## All numbers PROVISIONAL. A made-up square board, so the suite pins squares (hex slice H3b).

const GridMode := preload("res://test/helpers/grid_mode.gd")

var _grid_before: Variant
var _controllers: Array[CombatController] = []


func before() -> void:
	_grid_before = GridMode.use_squares()


func after() -> void:
	GridMode.restore(_grid_before)


func after_test() -> void:
	for controller: CombatController in _controllers:
		for actor: BattleActor in controller.allies + controller.enemies:
			actor.class_resource.host = null
	_controllers.clear()


# --- Data: the owner's sets -----------------------------------------------------------------

func test_the_rules_carry_the_owner_s_intent_sets() -> void:
	var rules := load("res://data/combat/combat_rules.tres") as CombatRules
	assert_dict(rules.enemy_intent_sets).is_equal({
		"bog-wight": ["hold"],
		"cleaned-jawbrace-guard": ["hold", "guard-ally", "call"],
		"gnaal-breach-hound": ["flank"],
		"gnaal-rift-scavenger": ["flank", "flee"],
		"loam-maddened-boar": [],
		"mustered-bloodbellow": ["call", "hold"],  # dead: never yields (owner 2026-12-21, item 88 a)
	})
	assert_float(rules.enemy_flee_hp_fraction).is_equal(0.25)
	assert_float(rules.enemy_call_radius_scale).is_equal(2.0)
	for kinds: Variant in rules.enemy_intent_sets.values():
		for kind: Variant in kinds:
			assert_bool(EnemyIntentPlanner.COARSE_KINDS.has(str(kind))).override_failure_message(str(kind)).is_true()


# --- Threat score ---------------------------------------------------------------------------

func test_the_target_is_the_lowest_hp_party_member_in_reach() -> void:
	var tough := _actor("Tough", 90)
	var hurt := _actor("Hurt", 30)
	var far_hurt := _actor("Far", 5)
	var boar := _enemy("Boar", &"loam-maddened-boar")
	var c := _fight([tough, hurt, far_hurt], [boar], {
		tough: Vector2i(4, 3), hurt: Vector2i(5, 4), far_hurt: Vector2i(9, 9), boar: Vector2i(4, 4),
	})
	var plan := c.plan_enemy_turn(boar)
	assert_str(str(plan["kind"])).is_equal("strike")
	assert_str(str(plan["target_id"])).override_failure_message(
		"in reach beats a lower HP out of reach; among those in reach, the lowest HP"
	).is_equal(String(hurt.combat_id))


func test_a_caster_then_an_isolated_member_breaks_an_hp_tie() -> void:
	var first := _actor("First", 50)
	var second := _actor("Second", 50)
	var boar := _enemy("Boar", &"loam-maddened-boar")
	var c := _fight([first, second], [boar], {
		first: Vector2i(4, 3), second: Vector2i(4, 5), boar: Vector2i(4, 4),
	})
	assert_str(str(c.plan_enemy_turn(boar)["target_id"])).override_failure_message(
		"a full tie ends on party order"
	).is_equal(String(first.combat_id))
	var cast := CombatEvent.new()
	cast.type = &"action_resolved"
	cast.actor_id = second.combat_id
	cast.data = {"verb": CombatAction.Verb.CAST}
	c.intent_planner.observe(cast)
	c.intent_planner.invalidate()
	assert_str(str(c.plan_enemy_turn(boar)["target_id"])).override_failure_message(
		"seen casting this fight"
	).is_equal(String(second.combat_id))


func test_an_isolated_member_is_preferred_over_one_with_company() -> void:
	# Nobody in reach and HP tied: the one with no party member within two cells is chosen.
	var paired := _actor("Paired", 50)
	var mate := _actor("Mate", 90)
	var alone := _actor("Alone", 50)
	var boar := _enemy("Boar", &"loam-maddened-boar")
	var c := _fight([paired, mate, alone], [boar], {
		paired: Vector2i(0, 0), mate: Vector2i(1, 0), alone: Vector2i(0, 9), boar: Vector2i(6, 5),
	})
	var plan := c.plan_enemy_turn(boar)
	assert_str(str(plan["kind"])).is_equal("advance")
	assert_str(str(plan["target_id"])).is_equal(String(alone.combat_id))


# --- Intents --------------------------------------------------------------------------------

func test_a_hold_archetype_guards_while_the_party_is_beyond_a_walk_and_a_strike() -> void:
	var ally := _actor("Vex", 100)
	var wight := _enemy("Wight", &"bog-wight")
	var c := _fight([ally], [wight], {ally: Vector2i(0, 0), wight: Vector2i(9, 9)})
	assert_str(str(c.plan_enemy_turn(wight)["kind"])).is_equal("hold")
	assert_str(c.intent_kind_of(wight)).is_equal("hold")
	var done := _run_until_acts(c, wight)
	assert_str(str(done.data.get("action_id", ""))).is_equal("guard")
	assert_str(str(done.data.get("intent", ""))).is_equal("hold")
	assert_bool(wight.guarding).is_true()
	assert_str(String(c.battlefield.position_of(wight))).override_failure_message("holds its ground").is_equal(
		String(c.battlefield.call("_handle_for_cell", Vector2i(9, 9)))
	)


func test_a_hold_archetype_still_closes_on_a_target_a_walk_can_reach() -> void:
	var ally := _actor("Vex", 100)
	var wight := _enemy("Wight", &"bog-wight")
	var c := _fight([ally], [wight], {ally: Vector2i(0, 0), wight: Vector2i(3, 0)})
	assert_str(str(c.plan_enemy_turn(wight)["kind"])).is_equal("advance")
	assert_str(c.intent_kind_of(wight)).override_failure_message("an advance shows the strike icon").is_equal("strike")


func test_a_flanker_walks_to_the_target_s_rear_not_its_face() -> void:
	var ally := _actor("Vex", 100)
	var hound := _enemy("Hound", &"gnaal-breach-hound")
	var c := _fight([ally], [hound], {ally: Vector2i(4, 4), hound: Vector2i(7, 4)})
	c.battlefield.set_facing(ally, &"e")
	c.intent_planner.invalidate()
	assert_str(str(c.plan_enemy_turn(hound)["kind"])).is_equal("flank")
	var done := _run_until_acts(c, hound)
	assert_str(str(done.data.get("intent", ""))).is_equal("flank")
	var cells: Array = done.data.get("path_cells", [])
	assert_array(cells).is_not_empty()
	var stand: Vector2i = _cell_of(c, hound)
	assert_int(GridMetric.distance(stand, Vector2i(4, 4))).is_equal(1)
	assert_str(String(GridBattlefieldModel.facing_for_delta(stand - Vector2i(4, 4)))).override_failure_message(
		"stood off the front (facing e) at %s" % str(stand)
	).is_not_equal("e")


## #612 (owner 2026-12-21): below the flee line a scavenger with empty hands surrenders where it
## stands, under the flee icon; only one carrying stolen loot still runs (test_enemy_surrender.gd).
func test_a_scavenger_below_a_quarter_hp_surrenders_where_it_stands() -> void:
	var ally := _actor("Vex", 100)
	var scavenger := _enemy("Scavenger", &"gnaal-rift-scavenger")
	scavenger.hp = 4  # 4 / 20 < 25%
	var c := _fight([ally], [scavenger], {ally: Vector2i(4, 4), scavenger: Vector2i(5, 4)})
	assert_str(str(c.plan_enemy_turn(scavenger)["kind"])).is_equal("surrender")
	assert_str(c.intent_kind_of(scavenger)).is_equal("flee")
	var before: Vector2i = _cell_of(c, scavenger)
	var done := _run_until_acts(c, scavenger)
	assert_str(String(done.type)).is_equal("combatant_surrendered")
	assert_str(str(done.data.get("intent", ""))).is_equal("flee")
	assert_that(_cell_of(c, scavenger)).is_equal(before)
	assert_bool(not c.enemies.has(scavenger) and scavenger.is_alive()).override_failure_message(
		"it kneels out of the fight, not downed"
	).is_true()
	assert_bool(c.scheduler.to_dict().get("charge", {}).has(String(scavenger.combat_id))).is_false()


func test_a_scavenger_at_a_quarter_hp_or_more_does_not_flee() -> void:
	var ally := _actor("Vex", 100)
	var scavenger := _enemy("Scavenger", &"gnaal-rift-scavenger")
	scavenger.hp = 5  # exactly 25%: "below" means strictly below
	var c := _fight([ally], [scavenger], {ally: Vector2i(4, 4), scavenger: Vector2i(5, 4)})
	assert_str(str(c.plan_enemy_turn(scavenger)["kind"])).is_equal("strike")


func test_a_jawbrace_guard_stands_by_its_threatened_friend_then_guards() -> void:
	var ally := _actor("Vex", 100)
	var guard := _enemy("Guard", &"cleaned-jawbrace-guard")
	var friend := _enemy("Boar", &"loam-maddened-boar")
	friend.hp = 6
	var c := _fight([ally], [guard, friend], {
		ally: Vector2i(2, 2), friend: Vector2i(3, 2), guard: Vector2i(7, 2),
	})
	var plan := c.plan_enemy_turn(guard)
	assert_str(str(plan["kind"])).is_equal("guard-ally")
	assert_str(str(plan["friend_id"])).is_equal(String(friend.combat_id))
	var done := _run_until_acts(c, guard)
	assert_str(str(done.data.get("intent", ""))).is_equal("guard-ally")
	assert_int(GridMetric.distance(_cell_of(c, guard), Vector2i(3, 2))).override_failure_message(
		"beside the friend"
	).is_less_equal(1)


func test_a_guard_beside_its_friend_guards_in_place() -> void:
	var ally := _actor("Vex", 100)
	var guard := _enemy("Guard", &"cleaned-jawbrace-guard")
	var friend := _enemy("Boar", &"loam-maddened-boar")
	var c := _fight([ally], [guard, friend], {
		ally: Vector2i(2, 2), friend: Vector2i(3, 2), guard: Vector2i(4, 3),
	})
	assert_str(str(c.plan_enemy_turn(guard)["kind"])).is_equal("guard-ally")
	var done := _run_until_acts(c, guard)
	assert_str(str(done.data.get("action_id", ""))).is_equal("guard")
	assert_str(str(done.data.get("intent", ""))).is_equal("guard-ally")
	assert_bool(guard.guarding).is_true()


func test_a_caller_calls_once_through_the_alerter_and_never_without_one() -> void:
	var ally := _actor("Vex", 100)
	var bellow := _enemy("Bloodbellow", &"mustered-bloodbellow")
	var c := _fight([ally], [bellow], {ally: Vector2i(0, 0), bellow: Vector2i(2, 0)})
	assert_str(str(c.plan_enemy_turn(bellow)["kind"])).override_failure_message(
		"no alerter (a set-piece): no call"
	).is_not_equal("call")
	var asked: Array[bool] = []
	c.call_alerter = func(enemy: BattleActor, dry_run: bool) -> int:
		assert_object(enemy).is_same(bellow)
		asked.append(dry_run)
		return 2
	c.intent_planner.invalidate()
	assert_str(c.intent_kind_of(bellow)).is_equal("call")
	var called: Array[CombatEvent] = []
	c.event_emitted.connect(func(event: CombatEvent) -> void:
		if event.type == &"enemy_called":
			called.append(event)
	)
	_run_until_acts(c, bellow)
	assert_int(called.size()).is_equal(1)
	assert_int(int(called[0].data.get("within_reach", 0))).is_equal(2)
	assert_bool(asked.has(false)).override_failure_message("the call itself asks the hostiles").is_true()
	assert_str(str(c.plan_enemy_turn(bellow)["kind"])).override_failure_message("once per fight").is_not_equal("call")


# --- SR5 icon and Sacred Clarity ------------------------------------------------------------

func test_every_living_enemy_row_carries_its_kind_and_no_ally_row_does() -> void:
	var ally := _actor("Vex", 100)
	var wight := _enemy("Wight", &"bog-wight")
	var hound := _enemy("Hound", &"gnaal-breach-hound")
	var boar := _enemy("Boar", &"loam-maddened-boar")
	var c := _fight([ally], [wight, hound, boar], {
		ally: Vector2i(0, 0), wight: Vector2i(9, 9), hound: Vector2i(6, 0), boar: Vector2i(1, 0),
	})
	var snapshot := c.snapshot()
	for row: Dictionary in snapshot["allies"]:
		assert_str(str(row["intent_kind"])).is_empty()
	var kinds := {}
	for row: Dictionary in snapshot["enemies"]:
		kinds[str(row["display_name"])] = str(row["intent_kind"])
	assert_dict(kinds).is_equal({"Wight": "hold", "Hound": "flank", "Boar": "strike"})
	boar.hp = 0
	c.intent_planner.invalidate()
	for row: Dictionary in c.snapshot()["enemies"]:
		if str(row["display_name"]) == "Boar":
			assert_str(str(row["intent_kind"])).override_failure_message("the fallen show nothing").is_empty()


func test_the_plan_is_cached_until_the_next_event() -> void:
	var ally := _actor("Vex", 100)
	var boar := _enemy("Boar", &"loam-maddened-boar")
	var c := _fight([ally], [boar], {ally: Vector2i(0, 0), boar: Vector2i(5, 0)})
	c.intent_planner.invalidate()
	c.intent_planner.reset_counters()
	c.snapshot()
	c.snapshot()
	assert_int(c.intent_planner.computed).is_equal(1)
	assert_int(c.intent_planner.cache_hits).is_equal(1)
	assert_bool(c.submit_action(&"guard").allowed).is_true()
	assert_int(c.intent_planner.computed).override_failure_message("an event dirties the cache").is_greater(1)


## A board write that emits no event (a scripted displacement) still dirties the plan: the icon
## and a Clarity read follow the board, never the cache (found by the legibility capture).
func test_a_board_write_without_an_event_refreshes_the_icon_and_the_read() -> void:
	var ally := _actor("Vex", 100)
	var wight := _enemy("Wight", &"bog-wight")
	var c := _fight([ally], [wight], {ally: Vector2i(0, 0), wight: Vector2i(9, 9)})
	assert_str(c.intent_kind_of(wight)).is_equal("hold")
	assert_bool(bool(c.battlefield.displace(wight, Vector2i(1, 0)).get("allowed", false))).is_true()
	assert_str(c.intent_kind_of(wight)).override_failure_message("the icon read a stale board").is_equal("strike")
	assert_bool(c.lock_enemy_intent(wight.combat_id, ally.combat_id).allowed).is_true()
	var shown := c.shown_intent(wight)
	assert_str(str(shown["kind"])).is_equal("strike")
	assert_str(str(shown["target_id"])).is_equal(String(ally.combat_id))


## Gate T-2 only (owner, 2026-12-15): the harness pins its enemies to the pre-#605 target.
func test_first_member_targeting_ignores_the_threat_score() -> void:
	var tank := _actor("Tank", 90)
	var hurt := _actor("Hurt", 10)
	var boar := _enemy("Boar", &"loam-maddened-boar")
	var c := _fight([tank, hurt], [boar], {tank: Vector2i(0, 0), hurt: Vector2i(5, 4), boar: Vector2i(4, 4)})
	assert_str(str(c.plan_enemy_turn(boar)["target_id"])).is_equal(String(hurt.combat_id))
	c.intent_planner.first_member_targeting = true
	c.intent_planner.invalidate()
	assert_str(str(c.plan_enemy_turn(boar)["target_id"])).is_equal(String(tank.combat_id))


func test_a_read_locks_each_kind_and_the_enemy_does_what_was_shown() -> void:
	# [archetype, cell, hp, the read's kind, the icon and the turn's intent]
	for row: Array in [
		[&"bog-wight", Vector2i(9, 9), 18, "hold", "hold"],
		[&"gnaal-breach-hound", Vector2i(7, 4), 28, "flank", "flank"],
		[&"gnaal-rift-scavenger", Vector2i(5, 4), 3, "surrender", "flee"],  # #612
		[&"loam-maddened-boar", Vector2i(5, 4), 14, "strike", "strike"],
	]:
		var stuid := _actor("Stuid", 100)
		var enemy := _enemy(str(row[0]), row[0])
		enemy.hp = int(row[2])
		var c := _fight([stuid], [enemy], {stuid: Vector2i(4, 4), enemy: row[1]})
		c.battlefield.set_facing(stuid, &"e")
		c.intent_planner.invalidate()
		assert_bool(c.lock_enemy_intent(enemy.combat_id, stuid.combat_id).allowed).is_true()
		var shown := c.shown_intent(enemy)
		assert_str(str(shown["kind"])).override_failure_message(str(row)).is_equal(str(row[3]))
		assert_str(c.intent_kind_of(enemy)).is_equal(str(row[4]))
		var done := _run_until_acts(c, enemy)
		assert_str(str(done.data.get("intent", ""))).override_failure_message(
			"%s: revealed %s" % [str(row[0]), str(row[3])]
		).is_equal(str(row[4]))
		assert_bool(c.is_intent_locked(enemy.combat_id)).is_false()


func test_a_read_flank_keeps_its_kind_when_the_target_steps_into_reach() -> void:
	var stuid := _actor("Stuid", 100)
	var hound := _enemy("Hound", &"gnaal-breach-hound")
	var c := _fight([stuid], [hound], {stuid: Vector2i(4, 4), hound: Vector2i(7, 4)})
	c.battlefield.set_facing(stuid, &"e")
	c.intent_planner.invalidate()
	assert_bool(c.lock_enemy_intent(hound.combat_id, stuid.combat_id).allowed).is_true()
	assert_bool(c.battlefield.move(stuid, c.battlefield.call("_handle_for_cell", Vector2i(6, 4))).allowed).is_true()
	c.intent_planner.invalidate()
	var shown := c.shown_intent(hound)
	assert_str(str(shown["kind"])).is_equal("flank")
	assert_bool(shown.has("hit_chance")).override_failure_message("in reach, the read shows the strike's odds").is_true()
	var done := _run_until_acts(c, hound)
	assert_str(str(done.data.get("action_id", ""))).is_equal("enemy-strike")
	assert_str(str(done.data.get("intent", ""))).is_equal("flank")


## The mirror harness: through a mixed fight, the icon each enemy showed when its turn began is
## the intent its turn carried out, and every living enemy always has one.
func test_the_icon_shown_at_turn_start_is_the_intent_the_turn_carries_out() -> void:
	var party: Array[BattleActor] = [_actor("Vex", 60), _actor("Serai", 40), _actor("Kero", 80)]
	var foes: Array[BattleActor] = [
		_enemy("Wight", &"bog-wight"), _enemy("Guard", &"cleaned-jawbrace-guard"),
		_enemy("Hound", &"gnaal-breach-hound"), _enemy("Scavenger", &"gnaal-rift-scavenger"),
		_enemy("Boar", &"loam-maddened-boar"), _enemy("Bloodbellow", &"mustered-bloodbellow"),
	]
	foes[3].hp = 3
	var cells := {
		party[0]: Vector2i(1, 1), party[1]: Vector2i(1, 3), party[2]: Vector2i(2, 5),
		foes[0]: Vector2i(9, 9), foes[1]: Vector2i(6, 2), foes[2]: Vector2i(7, 5),
		foes[3]: Vector2i(3, 3), foes[4]: Vector2i(4, 1), foes[5]: Vector2i(8, 0),
	}
	var c := _fight(party, foes, cells)
	# The kinds the previous event's snapshot showed: the last thing on screen before a turn.
	var shown := {}
	var checked: Array[int] = [0]  # an Array: a lambda captures an int by value
	var mismatches: Array[String] = []
	var kinds_done := {}
	c.event_emitted.connect(func(event: CombatEvent) -> void:
		var acted := event.type in [&"enemy_called", &"combatant_surrendered"] or (
			event.type == &"action_resolved" and event.data.has("intent")
		)
		if acted:
			checked[0] += 1
			var executed := str(event.data.get("intent", ""))
			kinds_done[executed] = true
			if executed != str(shown.get(event.actor_id, "")):
				mismatches.append("%s showed %s, did %s" % [event.actor_id, shown.get(event.actor_id, "-"), executed])
		var snapshot: Dictionary = event.data.get("snapshot", {})
		shown.clear()
		for row: Dictionary in snapshot.get("enemies", []):
			shown[row["id"]] = str(row["intent_kind"])
			if int(row["hp"]) > 0 and str(row["intent_kind"]).is_empty():
				mismatches.append("%s had no icon at %s" % [row["display_name"], event.type])
	)
	c.call_alerter = func(_enemy_actor: BattleActor, _dry_run: bool) -> int:
		return 1
	for step: int in 80:
		if c.state == CombatController.State.FINISHED or checked[0] >= 18:
			break
		var active := c.active_actor()
		if active != null and c.allies.has(active):
			if not c.submit_action(&"guard").allowed:
				c.end_turn()
		else:
			c.end_turn()
	assert_array(mismatches).is_empty()
	assert_int(checked[0]).override_failure_message("enemy turns compared: %d" % checked[0]).is_greater_equal(12)
	assert_array(kinds_done.keys()).override_failure_message("kinds carried out: %s" % str(kinds_done.keys())).contains(
		["strike", "hold", "flank", "guard-ally", "call", "flee"]
	)


# --- Fixture --------------------------------------------------------------------------------

## Ends the party's turns (Guard, else end turn) until `enemy` acts; its outcome, call or surrender.
func _run_until_acts(c: CombatController, enemy: BattleActor) -> CombatEvent:
	var seen: Array[CombatEvent] = []
	var listener := func(event: CombatEvent) -> void:
		if event.actor_id == enemy.combat_id and (
			event.type in [&"enemy_called", &"combatant_surrendered"]
			or (event.type == &"action_resolved" and event.data.has("intent"))
		):
			seen.append(event)
	c.event_emitted.connect(listener)
	for step: int in 30:
		if not seen.is_empty() or (c.state == CombatController.State.FINISHED):
			break
		var active := c.active_actor()
		if active != null and c.allies.has(active):
			if not c.submit_action(&"guard").allowed:
				c.end_turn()
		else:
			c.end_turn()
	c.event_emitted.disconnect(listener)
	assert_array(seen).override_failure_message("%s never acted" % enemy.display_name).is_not_empty()
	return seen[0] if not seen.is_empty() else CombatEvent.new()


func _fight(party: Array, foes: Array, cells: Dictionary) -> CombatController:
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
	c.start(allies, enemies, &"intent-planner")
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
	actor.attack = 4
	actor.defense = 1
	return actor
