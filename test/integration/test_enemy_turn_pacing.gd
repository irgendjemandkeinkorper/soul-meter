extends GdUnitTestSuite
## Enemy turns spread over frames (#175, 2026-12-06): a paced drive stops right before an
## enemy's turn and `resume_turns()` carries on. The fight must come out the same, event for
## event, as one resolved in a single call.

## Small enough that any drive has spent it by the time it reaches an enemy's turn.
const SPENT_BUDGET_MS := 0.001
const RESUME_CAP := 500
const ENEMY_COUNT := 5


func test_without_a_budget_every_enemy_turn_resolves_before_the_call_returns() -> void:
	var fight := _fight(false)
	var controller: CombatController = fight["controller"]
	assert_bool(_act(controller)).is_true()
	assert_int(controller.state).is_equal(CombatController.State.ALLY_TURN)
	assert_bool(controller.turns_pending()).is_false()
	assert_int(_enemy_events(controller, fight["events"]).size()).is_greater(0)


func test_a_spent_budget_stops_before_an_enemy_turn_and_holds_the_party_back() -> void:
	var fight := _fight(false)
	var controller: CombatController = fight["controller"]
	var events: Array[CombatEvent] = fight["events"]
	controller.enemy_turn_budget_ms = SPENT_BUDGET_MS
	assert_bool(controller.end_turn()).is_true()
	assert_bool(controller.turns_pending()).is_true()
	assert_int(controller.state).is_equal(CombatController.State.ENEMY_TURN)
	var seated := controller.active_actor()
	assert_object(seated).is_not_null()
	assert_bool(controller.enemies.has(seated)).is_true()
	# Seated and announced, but nothing taken yet.
	assert_array(_enemy_events(controller, events)).is_empty()
	# The party cannot act or yield while an enemy's turn is pending.
	var query := controller.query_action(controller.action_by_id(&"strike"), seated)
	assert_bool(bool(query.get("allowed", true))).is_false()
	assert_str(str(query.get("blocked_by", ""))).is_equal("turn_state")
	assert_bool(controller.end_turn()).is_false()


func test_each_resume_takes_an_enemy_turn_until_the_party_is_up() -> void:
	var fight := _fight(false)
	var controller: CombatController = fight["controller"]
	var events: Array[CombatEvent] = fight["events"]
	controller.enemy_turn_budget_ms = SPENT_BUDGET_MS
	assert_bool(controller.end_turn()).is_true()
	var resumes := 0
	while controller.turns_pending() and resumes < RESUME_CAP:
		var before := events.size()
		controller.resume_turns()
		resumes += 1
		var taken := events.slice(before)
		assert_array(taken).is_not_empty()
		# The resumed turn is the enemy that was seated last time.
		assert_bool(_is_enemy_id(controller, taken[0].actor_id)).is_true()
	assert_int(resumes).is_greater(1)
	assert_bool(controller.turns_pending()).is_false()
	assert_int(controller.state).is_equal(CombatController.State.ALLY_TURN)


func test_paced_and_unpaced_ap_fights_emit_the_same_events() -> void:
	_assert_same_fight(false)


func test_paced_and_unpaced_charge_time_fights_emit_the_same_events() -> void:
	_assert_same_fight(true)


func test_finishing_the_fight_clears_pending_turns() -> void:
	var fight := _fight(false)
	var controller: CombatController = fight["controller"]
	var events: Array[CombatEvent] = fight["events"]
	controller.enemy_turn_budget_ms = SPENT_BUDGET_MS
	controller.end_turn()
	assert_bool(controller.turns_pending()).is_true()
	controller.force_finish(CombatController.ResultState.FLED, &"fled")
	assert_bool(controller.turns_pending()).is_false()
	var finished_at := events.size()
	controller.resume_turns()
	assert_int(events.size()).is_equal(finished_at)


func test_releasing_the_budget_takes_every_pending_turn_in_one_call() -> void:
	var fight := _fight(false)
	var controller: CombatController = fight["controller"]
	controller.enemy_turn_budget_ms = SPENT_BUDGET_MS
	controller.end_turn()
	assert_bool(controller.turns_pending()).is_true()
	controller.enemy_turn_budget_ms = 0.0
	controller.resume_turns()
	assert_bool(controller.turns_pending()).is_false()
	assert_int(controller.state).is_equal(CombatController.State.ALLY_TURN)


func test_a_new_fight_forgets_a_pending_enemy() -> void:
	var fight := _fight(false)
	var controller: CombatController = fight["controller"]
	controller.enemy_turn_budget_ms = SPENT_BUDGET_MS
	controller.end_turn()
	assert_bool(controller.turns_pending()).is_true()
	controller.enemy_turn_budget_ms = 0.0
	var allies: Array[BattleActor] = [_actor("Second Ally", 500, 6, 2)]
	var enemies: Array[BattleActor] = [_actor("Second Foe", 500, 4, 1)]
	controller.start(allies, enemies, &"pacing-second")
	assert_bool(controller.turns_pending()).is_false()
	assert_int(controller.state).is_equal(CombatController.State.ALLY_TURN)


# --- helpers ---


## Plays the same fixture fight twice, eight party turns each: once resolved call by call, once
## paced so every enemy turn lands in its own resume. Every event must match, snapshots included.
func _assert_same_fight(charge_time: bool) -> void:
	var plain := _fight(charge_time)
	var paced := _fight(charge_time)
	var paced_controller: CombatController = paced["controller"]
	paced_controller.enemy_turn_budget_ms = SPENT_BUDGET_MS
	var resumes := 0
	for _turn: int in 8:
		assert_bool(_act(plain["controller"])).is_true()
		assert_bool(_act(paced_controller)).is_true()
		var cap := RESUME_CAP
		while paced_controller.turns_pending() and cap > 0:
			paced_controller.resume_turns()
			resumes += 1
			cap -= 1
		assert_bool(paced_controller.turns_pending()).is_false()
	assert_int(resumes).is_greater(0)
	var plain_events: Array[CombatEvent] = plain["events"]
	var paced_events: Array[CombatEvent] = paced["events"]
	assert_int(paced_events.size()).is_equal(plain_events.size())
	for index: int in plain_events.size():
		assert_that(_record(paced_events[index])).override_failure_message(
			"event %d differs: %s vs %s" % [index, plain_events[index].type, paced_events[index].type]
		).is_equal(_record(plain_events[index]))


## The party's move: yield, or strike when charge time refuses another wait.
func _act(controller: CombatController) -> bool:
	if controller.state != CombatController.State.ALLY_TURN:
		return false
	if controller.end_turn():
		return true
	var target: BattleActor = null
	for enemy: BattleActor in controller.enemies:
		if enemy.is_alive():
			target = enemy
			break
	return bool(controller.submit_action(&"strike", target).get("allowed", false))


func _fight(charge_time: bool) -> Dictionary:
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) \
		as CombatRules
	rules.use_charge_time = charge_time
	var controller := CombatController.new()
	var events: Array[CombatEvent] = []
	controller.event_emitted.connect(func(event: CombatEvent) -> void: events.append(event))
	controller.configure(CombatActionCatalog.all(), BattlefieldModel.create_default(rules), rules)
	var allies: Array[BattleActor] = [_actor("Pacing Ally", 900, 6, 2)]
	var enemies: Array[BattleActor] = []
	for index: int in ENEMY_COUNT:
		enemies.append(_actor("Pacing Foe %d" % index, 900, 4, 1))
	controller.start(allies, enemies, &"pacing")
	return {"controller": controller, "events": events}


func _actor(name: String, hp: int, attack: int, defense: int) -> BattleActor:
	var actor := BattleActor.new()
	actor.display_name = name
	actor.hp = hp
	actor.max_hp = hp
	actor.attack = attack
	actor.defense = defense
	return actor


func _record(event: CombatEvent) -> Variant:
	return bytes_to_var(var_to_bytes([
		event.sequence, event.type, event.actor_id, event.target_id, event.data
	]))


func _enemy_events(controller: CombatController, events: Array[CombatEvent]) -> Array[CombatEvent]:
	var taken: Array[CombatEvent] = []
	for event: CombatEvent in events:
		if event.type in [&"action_resolved", &"action_refused"] and _is_enemy_id(controller, event.actor_id):
			taken.append(event)
	return taken


func _is_enemy_id(controller: CombatController, actor_id: StringName) -> bool:
	for enemy: BattleActor in controller.enemies:
		if enemy.combat_id == actor_id:
			return true
	return false
