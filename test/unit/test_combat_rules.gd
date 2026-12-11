extends GdUnitTestSuite

func _actor(edge: int, maximum: int = 99) -> BattleActor:
	var actor := BattleActor.new()
	actor.attributes = {&"edge": edge, &"reason": edge}
	actor.max_action_points = maximum
	return actor

func test_action_points_are_derived_and_clamped() -> void:
	var rules := CombatRules.new()
	rules.base_action_points = 4
	rules.attribute_points_per_ap = 2
	assert_int(rules.action_points_for(_actor(4))).is_equal(6)
	rules.minimum_action_points = 3
	rules.maximum_action_points = 5
	assert_int(rules.action_points_for(_actor(-20))).is_equal(3)
	assert_int(rules.action_points_for(_actor(20))).is_equal(5)

func test_charge_speed_uses_floor_and_ceiling() -> void:
	var rules := CombatRules.new()
	rules.base_charge_speed = 6
	rules.attribute_points_per_speed = 2
	rules.minimum_charge_speed = 4
	rules.maximum_charge_speed = 8
	assert_int(rules.charge_speed_for(_actor(-20))).is_equal(4)
	assert_int(rules.charge_speed_for(_actor(4))).is_equal(8)

func test_charge_cost_handles_null_move_authored_and_ap_fallback() -> void:
	var rules := CombatRules.new()
	rules.minimum_action_ct_cost = 30
	rules.maximum_action_ct_cost = 60
	rules.move_ct_cost = 20
	rules.ct_per_ap = 15
	assert_int(rules.charge_cost_for(null)).is_equal(30)
	var move := CombatAction.new()
	move.verb = CombatAction.Verb.MOVE
	assert_int(rules.charge_cost_for(move)).is_equal(20)
	var authored := CombatAction.new()
	authored.ct_cost = 42
	assert_int(rules.charge_cost_for(authored)).is_equal(42)
	var fallback := CombatAction.new()
	fallback.ap_cost = 5
	assert_int(rules.charge_cost_for(fallback)).is_equal(60)


func test_wave1_enemy_and_unused_ap_defaults_are_conservative_and_capped() -> void:
	var rules := CombatRules.new()
	assert_bool(rules.enemy_full_ap_turns).is_false()
	assert_int(rules.unused_ap_defense_per_ap).is_greater_equal(0)
	assert_int(rules.unused_ap_defense_cap).is_greater_equal(0)
	assert_int(rules.unused_ap_defense_per_ap).is_less_equal(rules.unused_ap_defense_cap)


func test_admission_delay_is_authored_below_the_ready_threshold() -> void:
	# Same-map combat D5: a mob admitted mid-session must not act before the party's next turn.
	# At or above READY_AT it would be seated already ready, which the controller reads as a
	# continuation of the previous turn — so a tuning sweep must never cross that line.
	var rules := CombatRules.new()
	assert_int(rules.admission_delay).is_equal(40)
	assert_int(rules.admission_delay).is_greater(0)
	assert_int(rules.admission_delay).is_less(TurnScheduler.READY_AT)


## Owner item 62 (a), 2026-12-11: the thirteen class commands authored at 1-2 CT (chaining almost
## free under charge time) take the AP-derived price, inside FR-102a's 30-60 band.
func test_class_commands_take_the_ap_derived_charge_price() -> void:
	var rules := load("res://data/combat/combat_rules.tres") as CombatRules
	var commands: Array[StringName] = [
		&"record-name", &"spend-scars", &"spend-clarity", &"spend-token", &"file-sentence",
		&"jam-the-gears", &"bind-hostility", &"reflection", &"debt-of-arms",
		&"sequenced-verdict", &"cash-in", &"bind-cast", &"sacred-clarity",
	]
	var by_id: Dictionary = {}
	for action: CombatAction in CombatActionCatalog.all():
		by_id[action.id] = action
	for command_id: StringName in commands:
		assert_bool(by_id.has(command_id)).override_failure_message("missing %s" % command_id).is_true()
		var action := by_id[command_id] as CombatAction
		assert_int(action.ct_cost).override_failure_message("%s authors a CT price" % command_id).is_equal(-1)
		assert_int(rules.charge_cost_for(action)).is_between(
			rules.minimum_action_ct_cost, rules.maximum_action_ct_cost
		)
