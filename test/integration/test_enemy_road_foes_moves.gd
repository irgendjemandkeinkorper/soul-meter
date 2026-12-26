extends GdUnitTestSuite
## #606 part 2 (Roadmap P3.4): the four road foes' special moves, owner rulings 2026-12-21.
## The Cleaned Jawbrace Guard's Hold the Line (beside a threatened fellow, it takes the next weapon
## blow aimed at that fellow until its next turn), the Mustered Bloodbellow's War Bellow (once a
## fight, a roar that brings every fellow in reach to its next turn sooner), the Bog Wight's Grave
## Grip (a hit leaves the target Weighted: its next turn comes later, and its walks in that turn
## cost double) and the Loam-Maddened Boar's Gore Charge (down a clear straight line, charge
## in and gore; a hit throws the target two steps back). Every number PROVISIONAL. Squares; the
## fixture follows test_enemy_road_demons.gd.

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

func test_the_rules_carry_the_four_road_foe_moves() -> void:
	var rules := load("res://data/combat/combat_rules.tres") as CombatRules
	var rows := {
		"cleaned-jawbrace-guard": ["jawbrace-hold-the-line", "hold_the_line"],
		"mustered-bloodbellow": ["bloodbellow-war-bellow", "war_bellow"],
		"bog-wight": ["bog-wight-grave-grip", "grave_grip"],
		"loam-maddened-boar": ["boar-gore-charge", "gore_charge"],
	}
	for archetype: String in rows:
		assert_str(str(rules.enemy_abilities.get(archetype, ""))).is_equal(rows[archetype][0])
		var action := CombatActionCatalog.by_id(StringName(rows[archetype][0]))
		assert_object(action).override_failure_message("%s exists" % rows[archetype][0]).is_not_null()
		assert_bool(action.player_available).override_failure_message("enemy-only moves").is_false()
		assert_str(str(action.effect_payload.get("enemy_move", ""))).is_equal(rows[archetype][1])
	assert_bool(CombatActionCatalog.by_id(&"bloodbellow-war-bellow").requires_voice).override_failure_message(
		"a crushed throat silences the roar"
	).is_true()
	assert_int(rules.enemy_bellow_reach).is_equal(3)
	assert_int(rules.enemy_bellow_ct).is_equal(30)
	assert_int(rules.enemy_bellow_min_fellows).is_equal(2)
	assert_int(rules.enemy_grip_delay_ct).is_equal(20)
	assert_int(rules.enemy_grip_move_percent).is_equal(100)
	assert_int(rules.enemy_gore_reach).is_equal(4)
	assert_int(rules.enemy_gore_knockback).is_equal(2)


# --- Hold the Line --------------------------------------------------------------------------

func test_a_jawbrace_beside_a_threatened_fellow_holds_the_line() -> void:
	var ally := _actor("Vex", 100)
	var jawbrace := _enemy("Jawbrace", &"cleaned-jawbrace-guard")
	var thrall := _enemy("Thrall", &"")
	# Vex is two steps from the thrall (threatening it) and three from the Jawbrace (out of reach).
	var c := _fight([ally], [jawbrace, thrall], {
		ally: Vector2i(6, 4), thrall: Vector2i(4, 4), jawbrace: Vector2i(3, 4),
	})
	var plan := c.plan_enemy_turn(jawbrace)
	assert_str(str(plan["kind"])).is_equal("guard-ally")
	assert_str(str(plan.get("friend_id", ""))).is_equal(String(thrall.combat_id))
	var read := c.lock_enemy_intent(jawbrace.combat_id, ally.combat_id)
	assert_bool(bool(read.get("allowed", false))).is_true()
	var shown: Dictionary = c.shown_intent(jawbrace)
	assert_str(str(shown.get("move_name", ""))).is_equal("Hold the Line")
	# (The read also names the Jawbrace's weakness the scan found; this suite reads the head.)
	assert_str(CTTimelineRegion.intent_line(shown)).override_failure_message(
		"the strip names the move, not the bare kind word"
	).starts_with("→ Thrall · Hold the Line")
	var held: Array[CombatEvent] = []
	var listener := func(event: CombatEvent) -> void:
		if event.type == &"line_held":
			held.append(event)
	c.event_emitted.connect(listener)
	_run_until_acts(c, jawbrace)
	c.event_emitted.disconnect(listener)
	assert_array(held).override_failure_message("the Clarity read was carried out").has_size(1)
	assert_str(String(held[0].target_id)).is_equal(String(thrall.combat_id))
	assert_str(str(held[0].data.get("message", ""))).is_equal(
		"Jawbrace plants itself before Thrall. Empty plate, still at its post."
	)
	assert_str(str(c._door_holds.get(String(jawbrace.combat_id), ""))).is_equal(String(thrall.combat_id))


func test_a_blow_at_the_held_fellow_is_forecast_and_lands_on_the_jawbrace() -> void:
	var ally := _actor("Vex", 100)
	var jawbrace := _enemy("Jawbrace", &"cleaned-jawbrace-guard")
	var thrall := _enemy("Thrall", &"")
	thrall.anatomy = LEG_ANATOMY.duplicate(true)
	# The Jawbrace stands beside both, so the plain blow at it can be forecast for comparison.
	var c := _fight([ally], [jawbrace, thrall], {
		ally: Vector2i(5, 4), thrall: Vector2i(4, 4), jawbrace: Vector2i(4, 5),
	})
	_until_party_turn(c, ally)
	c._hold_the_line(jawbrace, thrall)
	var strike := c.action_by_id(&"strike")
	var forecast := c.forecast_action(strike, thrall, {"aim_location": "leg"})
	assert_bool(bool(forecast.get("allowed", false))).is_true()
	assert_str(str(forecast.get("redirected_to", ""))).override_failure_message(
		"the forecast names who takes the blow"
	).is_equal(String(jawbrace.combat_id))
	assert_str(str(forecast.get("redirected_by", ""))).is_equal("Hold the Line")
	assert_str(str(forecast.get("aim_location", ""))).override_failure_message(
		"an aim at the fellow's body does not carry over"
	).is_empty()
	var expected := c.forecast_action(strike, jawbrace, {})
	assert_int(int((forecast["resolution"] as Dictionary).get("hit_chance", -1))).is_equal(
		int((expected["resolution"] as Dictionary).get("hit_chance", -2))
	)
	assert_int(int(forecast.get("damage_on_hit", -1))).is_equal(int(expected.get("damage_on_hit", -2)))
	var taken: Array[CombatEvent] = []
	var struck: Array[CombatEvent] = []
	var listener := func(event: CombatEvent) -> void:
		if event.type == &"line_taken":
			taken.append(event)
		elif event.type == &"action_resolved" and event.actor_id == ally.combat_id:
			struck.append(event)
	c.event_emitted.connect(listener)
	c.submit_action(&"strike", thrall, {"aim_location": "leg"})
	c.event_emitted.disconnect(listener)
	assert_array(taken).has_size(1)
	assert_str(str(taken[0].data.get("message", ""))).is_equal(
		"Jawbrace steps into the blow meant for Thrall. Steel rings on empty plate."
	)
	assert_array(struck).is_not_empty()
	assert_str(String(struck[0].target_id)).override_failure_message("the blow landed where forecast").is_equal(
		str(forecast["redirected_to"])
	)
	assert_bool(c._door_holds.has(String(jawbrace.combat_id))).override_failure_message(
		"one blow, then the post is spent"
	).is_false()
	assert_int(thrall.hp).is_equal(thrall.max_hp)


func test_the_held_line_lifts_at_the_jawbraces_next_turn() -> void:
	var ally := _actor("Vex", 100)
	var jawbrace := _enemy("Jawbrace", &"cleaned-jawbrace-guard")
	var thrall := _enemy("Thrall", &"")
	var c := _fight([ally], [jawbrace, thrall], {
		ally: Vector2i(8, 8), thrall: Vector2i(4, 4), jawbrace: Vector2i(3, 4),
	})
	c._hold_the_line(jawbrace, thrall)
	assert_bool(c._door_holds.has(String(jawbrace.combat_id))).is_true()
	var released: Array[CombatEvent] = []
	var listener := func(event: CombatEvent) -> void:
		if event.type == &"line_released" and event.actor_id == jawbrace.combat_id:
			released.append(event)
	c.event_emitted.connect(listener)
	_run_until_acts(c, jawbrace)
	c.event_emitted.disconnect(listener)
	assert_array(released).has_size(1)


func test_a_jawbrace_away_from_its_fellow_holds_nothing() -> void:
	var ally := _actor("Vex", 100)
	var jawbrace := _enemy("Jawbrace", &"cleaned-jawbrace-guard")
	var thrall := _enemy("Thrall", &"")
	var plain := _enemy("Other", &"bog-wight")
	var c := _fight([ally], [jawbrace, thrall, plain], {
		ally: Vector2i(8, 8), thrall: Vector2i(4, 4), jawbrace: Vector2i(1, 1), plain: Vector2i(5, 4),
	})
	c._hold_the_line(jawbrace, thrall)
	assert_bool(c._door_holds.is_empty()).override_failure_message("three steps off: no post").is_true()
	c._hold_the_line(plain, thrall)
	assert_bool(c._door_holds.is_empty()).override_failure_message("not its archetype's move").is_true()


# --- War Bellow -----------------------------------------------------------------------------

func test_a_bloodbellow_roars_once_and_its_fellows_turn_sooner() -> void:
	var ally := _actor("Vex", 100)
	var bellow := _enemy("Bloodbellow", &"mustered-bloodbellow")
	var first := _enemy("Thrall A", &"")
	var second := _enemy("Thrall B", &"")
	var c := _fight([ally], [bellow, first, second], {
		ally: Vector2i(9, 9), bellow: Vector2i(2, 2), first: Vector2i(3, 2), second: Vector2i(2, 4),
	})
	assert_bool(c.can_bellow(bellow)).is_true()
	var plan := c.plan_enemy_turn(bellow)
	assert_str(str(plan["kind"])).is_equal("bellow")
	assert_str(c.intent_kind_of(bellow)).override_failure_message("the call icon").is_equal("call")
	c.lock_enemy_intent(bellow.combat_id, ally.combat_id)
	var shown: Dictionary = c.shown_intent(bellow)
	assert_str(str(shown.get("move_name", ""))).is_equal("War Bellow")
	assert_int(int(shown.get("rouses", 0))).is_equal(2)
	assert_str(CTTimelineRegion.intent_line(shown)).starts_with("War Bellow · rouses 2")
	var before: Dictionary = {}
	var gained: Dictionary = {}
	var listener := func(event: CombatEvent) -> void:
		if event.type == &"action_resolved" and event.actor_id == bellow.combat_id \
				and str(event.data.get("action_id", "")) == "bloodbellow-war-bellow":
			for fellow: BattleActor in [first, second]:
				gained[fellow.display_name] = c.scheduler.charge_of(fellow) - int(before.get(fellow.display_name, 0))
			return
		for fellow: BattleActor in [first, second]:
			before[fellow.display_name] = c.scheduler.charge_of(fellow)
	c.event_emitted.connect(listener)
	var done := _run_until_acts(c, bellow)
	c.event_emitted.disconnect(listener)
	assert_str(str(done.data.get("action_id", ""))).override_failure_message(
		"the Clarity read was carried out"
	).is_equal(str(shown["action_id"]))
	assert_array(done.data.get("roused", [])).contains_exactly_in_any_order(
		[String(first.combat_id), String(second.combat_id)]
	)
	assert_dict(gained).override_failure_message("each fellow gains the roar's charge").is_equal(
		{"Thrall A": 30, "Thrall B": 30}
	)
	assert_str(str(done.data.get("message", ""))).is_equal(
		"Bloodbellow bellows a muster-name no one living remembers. Thrall A and Thrall B surge forward."
	)
	assert_bool(c.can_bellow(bellow)).override_failure_message("once a fight").is_false()


func test_a_crushed_throat_or_too_few_fellows_means_no_roar() -> void:
	var ally := _actor("Vex", 100)
	var bellow := _enemy("Bloodbellow", &"mustered-bloodbellow")
	var first := _enemy("Thrall A", &"")
	var second := _enemy("Thrall B", &"")
	var c := _fight([ally], [bellow, first, second], {
		ally: Vector2i(9, 9), bellow: Vector2i(2, 2), first: Vector2i(3, 2), second: Vector2i(2, 4),
	})
	bellow.injuries["throat"] = {"location_id": "throat", "effects": {CombatInjury.EFFECT_VOICE_BLOCKED: true}}
	assert_bool(c.can_bellow(bellow)).is_false()
	assert_str(str(c.plan_enemy_turn(bellow)["kind"])).is_not_equal("bellow")
	var lone := _enemy("Bloodbellow", &"mustered-bloodbellow")
	var near := _enemy("Thrall A", &"")
	var far := _enemy("Thrall B", &"")
	# One fellow in reach (the other four steps off) is too few.
	var ally_two := _actor("Vex", 100)
	var c2 := _fight([ally_two], [lone, near, far], {
		ally_two: Vector2i(9, 9), lone: Vector2i(2, 2), near: Vector2i(3, 2), far: Vector2i(6, 2),
	})
	assert_bool(c2.can_bellow(lone)).is_false()


# --- Grave Grip -----------------------------------------------------------------------------

func test_a_wight_grip_weighs_the_target_down_through_its_next_turn() -> void:
	var ally := _actor("Vex", 100)
	var wight := _enemy("Bog Wight", &"bog-wight")
	# Battle id "bog": seed 0 rolls 41 for this grip, a hit at 70%; the suite relies on it.
	var c := _fight([ally], [wight], {ally: Vector2i(4, 4), wight: Vector2i(5, 4)}, 10, &"bog")
	var plan := c.plan_enemy_turn(wight)
	assert_str(str(plan["kind"])).is_equal("strike")
	assert_str(str(plan["action_id"])).is_equal("bog-wight-grave-grip")
	c.lock_enemy_intent(wight.combat_id, ally.combat_id)
	var shown: Dictionary = c.shown_intent(wight)
	assert_str(str(shown.get("move_name", ""))).is_equal("Grave Grip")
	var before := {"charge": 0}
	var lost := {"charge": 0}
	var listener := func(event: CombatEvent) -> void:
		if event.type == &"gripped":
			lost["charge"] = int(before["charge"]) - c.scheduler.charge_of(ally)
		else:
			before["charge"] = c.scheduler.charge_of(ally)
	c.event_emitted.connect(listener)
	var done := _run_until_acts(c, wight)
	c.event_emitted.disconnect(listener)
	assert_str(str(done.data.get("action_id", ""))).override_failure_message(
		"the Clarity read was carried out"
	).is_equal(str(shown["action_id"]))
	assert_bool(bool((done.data.get("resolution", {}) as Dictionary).get("hit", false))).override_failure_message(
		"seed 0 lands this grip in fight \"bog\""
	).is_true()
	assert_bool(bool(done.data.get("gripped", false))).is_true()
	assert_bool(ally.impositions.has("weighted")).is_true()
	assert_int(int(lost["charge"])).override_failure_message("the next turn comes later").is_equal(20)
	var weighted := false
	for modifier: Dictionary in c._move_cost_modifiers(ally):
		weighted = weighted or (str(modifier.get("id", "")) == "weighted" and int(modifier.get("percent", 0)) == 100)
	assert_bool(weighted).override_failure_message("walks cost double while gripped").is_true()
	assert_str(str(done.data.get("message", ""))).contains("Vex's ankle").contains("Vex is Weighted.")
	assert_str(str(c.plan_enemy_turn(wight)["action_id"])).override_failure_message(
		"one grip at a time"
	).is_equal("enemy-strike")
	# Vex's next turn: still gripped through it.
	_until_party_turn(c, ally)
	assert_bool(c._grip_of(ally).is_empty()).override_failure_message("held through the next turn").is_false()
	# The turn after: the grip lets go as it begins.
	var released: Array[CombatEvent] = []
	var on_release := func(event: CombatEvent) -> void:
		if event.type == &"grip_released":
			released.append(event)
	c.event_emitted.connect(on_release)
	c.submit_action(&"guard")
	_until_party_turn(c, ally)
	c.event_emitted.disconnect(on_release)
	assert_array(released).has_size(1)
	assert_bool(ally.impositions.has("weighted")).is_false()
	assert_array(c._move_cost_modifiers(ally).filter(
		func(row: Dictionary) -> bool: return str(row.get("id", "")) == "weighted"
	)).is_empty()


func test_a_fallen_wight_lets_go() -> void:
	var ally := _actor("Vex", 100)
	var wight := _enemy("Bog Wight", &"bog-wight")
	var c := _fight([ally], [wight], {ally: Vector2i(4, 4), wight: Vector2i(5, 4)})
	c._grave_grip(wight, ally, "")
	assert_bool(ally.impositions.has("weighted")).is_true()
	wight.hp = 0
	c._release_fallen_grips()
	assert_bool(ally.impositions.has("weighted")).is_false()


# --- Gore Charge ----------------------------------------------------------------------------

func test_a_boar_charges_a_clear_line_and_throws_the_target_back() -> void:
	var ally := _actor("Vex", 100)
	var boar := _enemy("Boar", &"loam-maddened-boar")
	var c := _fight([ally], [boar], {ally: Vector2i(4, 4), boar: Vector2i(1, 4)})
	var plan := c.plan_enemy_turn(boar)
	assert_str(str(plan["kind"])).override_failure_message("a charge in reach plans as a strike").is_equal("strike")
	assert_str(str(plan["action_id"])).is_equal("boar-gore-charge")
	assert_that(Vector2i(int(plan["leap_cell"]["x"]), int(plan["leap_cell"]["y"]))).is_equal(Vector2i(3, 4))
	c.lock_enemy_intent(boar.combat_id, ally.combat_id)
	var shown: Dictionary = c.shown_intent(boar)
	assert_str(str(shown.get("move_name", ""))).is_equal("Gore Charge")
	var ids: Array[String] = []
	var listener := func(event: CombatEvent) -> void:
		if event.actor_id == boar.combat_id and event.type == &"action_resolved":
			ids.append(str(event.data.get("action_id", "")))
	c.event_emitted.connect(listener)
	var done := _run_until_acts(c, boar, &"boar-gore-charge")
	c.event_emitted.disconnect(listener)
	assert_array(ids).override_failure_message("charge then gore in one turn: %s" % str(ids)).contains_exactly(
		["__enemy_grid_move__", "boar-gore-charge"]
	)
	assert_str(str(done.data.get("action_id", ""))).is_equal(str(shown["action_id"]))
	assert_bool(bool((done.data.get("resolution", {}) as Dictionary).get("hit", false))).override_failure_message(
		"seed 0 lands this gore; the suite relies on it"
	).is_true()
	assert_bool(bool(done.data.get("knocked_back", false))).is_true()
	assert_that(_cell_of(c, ally)).override_failure_message("thrown two steps along the line").is_equal(
		Vector2i(6, 4)
	)
	assert_that(_cell_of(c, boar)).is_equal(Vector2i(3, 4))
	assert_str(str(done.data.get("message", ""))).contains("gores Vex").contains("Vex is thrown back 2 cells.")


func test_no_charge_off_the_line_through_clutter_beyond_reach_or_adjacent() -> void:
	var ally := _actor("Vex", 100)
	var boar := _enemy("Boar", &"loam-maddened-boar")
	var c := _fight([ally], [boar], {ally: Vector2i(4, 6), boar: Vector2i(1, 4)})
	assert_bool(c.intent_planner.gore_cell(boar, ally) == null).override_failure_message("crooked line").is_true()
	var ally_b := _actor("Vex", 100)
	var post := _actor("Post", 100)
	var boar_b := _enemy("Boar", &"loam-maddened-boar")
	var c2 := _fight([ally_b, post], [boar_b], {
		ally_b: Vector2i(4, 4), post: Vector2i(2, 4), boar_b: Vector2i(1, 4),
	})
	assert_bool(c2.intent_planner.gore_cell(boar_b, ally_b) == null).override_failure_message("cluttered").is_true()
	var ally_c := _actor("Vex", 100)
	var boar_c := _enemy("Boar", &"loam-maddened-boar")
	var c3 := _fight([ally_c], [boar_c], {ally_c: Vector2i(6, 4), boar_c: Vector2i(1, 4)})
	assert_bool(c3.intent_planner.gore_cell(boar_c, ally_c) == null).override_failure_message("five out").is_true()
	assert_str(str(c3.plan_enemy_turn(boar_c)["action_id"])).is_equal("enemy-strike")
	var ally_d := _actor("Vex", 100)
	var boar_d := _enemy("Boar", &"loam-maddened-boar")
	var c4 := _fight([ally_d], [boar_d], {ally_d: Vector2i(2, 4), boar_d: Vector2i(1, 4)})
	assert_str(str(c4.plan_enemy_turn(boar_d)["action_id"])).override_failure_message(
		"adjacent: the plain strike"
	).is_equal("enemy-strike")


func test_a_gore_throw_stops_short_of_anything_standing() -> void:
	var ally := _actor("Vex", 100)
	var behind := _actor("Wall", 100)
	var boar := _enemy("Boar", &"loam-maddened-boar")
	var c := _fight([ally, behind], [boar], {ally: Vector2i(4, 4), behind: Vector2i(6, 4), boar: Vector2i(3, 4)})
	var thrown := c._gore_knockback(boar, ally, "")
	assert_bool(bool(thrown.get("knocked_back", false))).is_true()
	assert_int(int(thrown.get("knocked_steps", 0))).is_equal(1)
	assert_that(_cell_of(c, ally)).is_equal(Vector2i(5, 4))
	var pinned := _actor("Vex", 100)
	var wall := _actor("Wall", 100)
	var boar_b := _enemy("Boar", &"loam-maddened-boar")
	var c2 := _fight([pinned, wall], [boar_b], {pinned: Vector2i(4, 4), wall: Vector2i(5, 4), boar_b: Vector2i(3, 4)})
	assert_bool(bool(c2._gore_knockback(boar_b, pinned, "").get("knocked_back", true))).is_false()
	assert_that(_cell_of(c2, pinned)).is_equal(Vector2i(4, 4))


# --- Fixture --------------------------------------------------------------------------------

## Ends turns (party: Guard, else end turn) until `enemy` resolves an action carrying an intent
## (`action_id` when given): that outcome.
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


func _until_party_turn(c: CombatController, ally: BattleActor) -> void:
	for step: int in 30:
		if c.active_actor() == ally:
			return
		c.end_turn()
	assert_object(c.active_actor()).override_failure_message("the party never got a turn").is_same(ally)


func _party_waits(c: CombatController) -> void:
	var active := c.active_actor()
	if active != null and c.allies.has(active):
		if not c.submit_action(&"guard").allowed:
			c.end_turn()
	else:
		c.end_turn()


func _fight(party: Array, foes: Array, cells: Dictionary, size: int = 10, battle_id: StringName = &"road-foes") -> CombatController:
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
	c.start(allies, enemies, battle_id)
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
