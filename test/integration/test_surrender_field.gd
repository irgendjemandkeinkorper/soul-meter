extends GdUnitTestSuite
## #612, Battle's half (owner rulings 2026-12-21): what the field does with a surrendered enemy.
## Its body kneels where it stood, deaf to alerts and no source of them; kneeling is not standing,
## so a fight with no one else left is won; its group pays loot and XP as for a defeated foe; and
## the choice made after the fight leaves the field as it says: spared, the body is gone; finished,
## it lies where it knelt. The controller rules are in test_enemy_surrender.gd.

const TEST_ROOM_SCENE := "res://world/test_room.tscn"
const HOSTILE_SCENE := "res://actors/hostile/hostile.tscn"
const SCAVENGER := &"gnaal-rift-scavenger"
const HOUND := &"gnaal-breach-hound"
const VANGUARD := &"dorthkor-vanguard"

var _game_state_before: Dictionary
var _reputation_before: Dictionary
var _field: FieldMap


func before_test() -> void:
	_game_state_before = GameState.to_dict().duplicate(true)
	_reputation_before = Reputation.to_dict().duplicate(true)
	GameState.set_flag(EncounterCatalog.defeated_flag(VANGUARD), false)
	GameState.surrender_outcomes.clear()
	GameState.set_soul_meter_with_cause(50.0, "test:start")


func after_test() -> void:
	# Battle is an autoload; a suite that leaves a session live poisons every suite after it.
	if Battle.session_active:
		Battle._end_session(null)
	Battle._lapse_kneeling()
	Battle.controller = null
	Battle.ended = true
	GameState.from_dict(_game_state_before)
	Reputation.from_dict(_reputation_before)


func test_a_broken_scavenger_kneels_on_the_field_and_the_fight_is_won() -> void:
	var scavenger := await _open_session(SCAVENGER, VANGUARD)
	var actor := scavenger.battle_actor()
	actor.hp = 4  # 4 / 20: under the flee line, empty hands
	var xp_before := _party_xp()
	var worth := GameState.kill_xp_for_lead(Battle._defeated_attributes([actor]))
	assert_int(worth).is_greater(0)
	for round: int in 6:
		if Battle.ended:
			break
		_party_waits()
	assert_bool(Battle.controller.surrender_pending(actor.combat_id)).override_failure_message(
		"it surrendered on its own turn"
	).is_true()
	assert_int(scavenger.state).is_equal(Hostile.State.SURRENDERED)
	assert_bool(scavenger.visible and not scavenger.left_field).override_failure_message("its body kneels").is_true()
	assert_bool(scavenger.can_alert()).is_false()
	assert_bool(actor.is_alive()).is_true()
	assert_bool(Battle.ended).override_failure_message("kneeling is not standing: the fight is won").is_true()
	var result := Battle.last_result
	assert_int(result.state).is_equal(BattleResult.State.VICTORY)
	assert_int(_party_xp() - xp_before).override_failure_message("it pays XP as a defeated foe").is_equal(worth)
	assert_bool(GameState.flag_is_true(EncounterCatalog.defeated_flag(VANGUARD))).override_failure_message(
		"its group resolves"
	).is_true()
	assert_bool(Battle.has_pending_surrenders()).override_failure_message("the choice waits after the fight").is_true()
	assert_int(scavenger.state).override_failure_message("the session's end leaves it kneeling").is_equal(
		Hostile.State.SURRENDERED
	)


func test_sparing_after_the_fight_lets_it_go_and_pays_soul() -> void:
	var scavenger := await _open_session(SCAVENGER)
	var actor := scavenger.battle_actor()
	assert_bool(bool(Battle.controller.surrender(actor).get("allowed", false))).is_true()
	_party_waits()
	assert_bool(Battle.ended).is_true()
	var spared: Dictionary = Battle.controller.resolve_surrender(actor.combat_id, CombatController.SURRENDER_SPARED)
	assert_bool(bool(spared.get("allowed", false))).override_failure_message(str(spared)).is_true()
	assert_bool(scavenger.left_field).override_failure_message("spared, it leaves the field").is_true()
	assert_float(GameState.soul_meter).is_equal(52.0)
	assert_int(GameState.surrender_count("spared")).is_equal(1)
	assert_bool(Battle.has_pending_surrenders()).is_false()


func test_finishing_leaves_a_body_where_it_knelt() -> void:
	var scavenger := await _open_session(SCAVENGER)
	var actor := scavenger.battle_actor()
	var stood := scavenger.global_position
	assert_bool(bool(Battle.controller.surrender(actor).get("allowed", false))).is_true()
	_party_waits()
	Battle.controller.resolve_surrender(actor.combat_id, CombatController.SURRENDER_FINISHED)
	assert_int(scavenger.state).is_equal(Hostile.State.DOWNED)
	assert_bool(scavenger.left_field).is_false()
	assert_that(scavenger.global_position).is_equal(stood)
	assert_float(GameState.soul_meter).is_equal(50.0)
	assert_int(GameState.surrender_count("finished")).is_equal(1)


func test_a_kneeling_enemy_alerts_no_one_and_the_fight_runs_on_without_it() -> void:
	var scavenger := await _open_session(SCAVENGER)
	var actor := scavenger.battle_actor()
	var hound := _hostile(HOUND, &"", Vector2i(31, 32))
	assert_bool(bool(Battle.admit(hound).get("allowed", false))).is_true()
	var bystander := _hostile(HOUND, &"", Vector2i(30, 31))
	bystander.chain_radius = 0.0
	scavenger.chain_radius = 9999.0
	assert_bool(bool(Battle.controller.surrender(actor).get("allowed", false))).is_true()
	assert_int(scavenger.state).is_equal(Hostile.State.SURRENDERED)
	hound.chain_radius = 0.0
	_field.propagate_alerts()
	assert_int(bystander.state).override_failure_message("a kneeling body is no chain-alert source").is_equal(
		Hostile.State.IDLE
	)
	assert_bool(Battle.ended).override_failure_message("the hound still stands").is_false()


func test_a_lost_fight_lets_the_kneeling_go_unrecorded() -> void:
	var scavenger := await _open_session(SCAVENGER)
	var actor := scavenger.battle_actor()
	var hound := _hostile(HOUND, &"", Vector2i(31, 32))
	assert_bool(bool(Battle.admit(hound).get("allowed", false))).is_true()
	assert_bool(bool(Battle.controller.surrender(actor).get("allowed", false))).is_true()
	Battle.controller.force_finish(CombatController.ResultState.FLED, &"fled")
	assert_bool(Battle.session_active).is_false()
	assert_bool(scavenger.left_field).override_failure_message("unchosen, it slips away").is_true()
	assert_bool(Battle.has_pending_surrenders()).is_false()
	assert_array(GameState.surrender_outcome_entries()).is_empty()


# --- helpers -----------------------------------------------------------------------------------

func _open_session(unit_id: StringName, group_id: StringName = &"") -> Hostile:
	var scene: Node = (load(TEST_ROOM_SCENE) as PackedScene).instantiate()
	add_child(scene)
	await get_tree().process_frame
	_field = scene.find_child("FieldMap", true, false) as FieldMap
	var hostile := _hostile(unit_id, group_id, Vector2i(30, 30))
	var opened := Battle.start_session(_field, hostile)
	assert_bool(bool(opened.get("allowed", false))).override_failure_message(str(opened)).is_true()
	for ally: BattleActor in Battle.allies:
		ally.max_hp = 999
		ally.hp = 999
		ally.attack = 0
	return hostile


func _hostile(unit_id: StringName, group_id: StringName, square: Vector2i) -> Hostile:
	var hostile := (load(HOSTILE_SCENE) as PackedScene).instantiate() as Hostile
	hostile.name = String(unit_id).to_pascal_case()
	hostile.unit_id = unit_id
	hostile.group_id = group_id
	hostile.realert_cooldown = 0.0
	_field.get_parent().add_child(hostile)
	hostile.global_position = _field.iso_grid().cell_to_world(_field.iso_grid().cell_at_square(square))
	hostile.sync_cell()
	return hostile


## Guards (or ends the turn) until the session ends or the party holds the clock again.
func _party_waits() -> void:
	for step: int in 40:
		if Battle.ended or Battle.controller == null:
			return
		if Battle.controller.state == CombatController.State.ALLY_TURN:
			var guarded: Dictionary = Battle.controller.submit_action(&"guard")
			if not bool(guarded.get("allowed", false)):
				Battle.controller.end_turn()
			if Battle.ended or Battle.controller == null:
				return
			if Battle.controller.state == CombatController.State.ALLY_TURN:
				return
		else:
			Battle.controller.end_turn()


func _party_xp() -> int:
	var total := 0
	for member: PartyMember in GameState.party:
		total += member.xp
	return total
