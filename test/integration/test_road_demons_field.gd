extends GdUnitTestSuite
## #606 part 1, Battle's half: what the field does when a Gnaal Rift-Scavenger escapes with a
## stolen item or falls holding one (owner rulings 2026-12-21). The controller rules (when it
## snatches, flees, escapes or drops) are in test_enemy_road_demons.gd; these cases pin the
## session wiring: an escaped thief leaves the field and pays nothing, and a dropped item comes
## back with a won fight's spoils.

const TEST_ROOM_SCENE := "res://world/test_room.tscn"
const HOSTILE_SCENE := "res://actors/hostile/hostile.tscn"
const SCAVENGER := &"gnaal-rift-scavenger"
const HOUND := &"gnaal-breach-hound"
const VANGUARD := &"dorthkor-vanguard"
const POULTICE := "consumables/bitterleaf_poultice"

var _game_state_before: Dictionary
var _reputation_before: Dictionary


func before_test() -> void:
	_game_state_before = GameState.to_dict().duplicate(true)
	_reputation_before = Reputation.to_dict().duplicate(true)
	GameState.set_flag(EncounterCatalog.defeated_flag(VANGUARD), false)


func after_test() -> void:
	# Battle is an autoload; a suite that leaves a session live poisons every suite after it.
	if Battle.session_active:
		Battle._end_session(null)
	Battle.controller = null
	Battle.ended = true
	GameState.from_dict(_game_state_before)
	Reputation.from_dict(_reputation_before)


func test_an_escaped_thief_leaves_the_field_and_the_fight_is_won_without_it() -> void:
	var thief := await _open_thief_session(VANGUARD)
	var actor := thief.battle_actor()
	var hound := _hostile(HOUND, VANGUARD, Vector2i(31, 32))
	var admitted := Battle.admit(hound)
	assert_bool(bool(admitted.get("allowed", false))).override_failure_message(str(admitted)).is_true()
	var hound_actor := hound.battle_actor()
	var hound_only := GameState.kill_xp_for_lead(Battle._defeated_attributes([hound_actor]))
	var both := GameState.kill_xp_for_lead(Battle._defeated_attributes([hound_actor, actor]))
	assert_int(hound_only).is_greater(0)
	assert_int(both).override_failure_message("the thief is worth XP when killed").is_greater(hound_only)
	var xp_before := _party_xp()
	var withdrew: Dictionary = Battle.controller.withdraw_from_fight(actor, &"escaped", {
		"message": "Scavenger slips away into the dark with your Bitterleaf Poultice.",
	})
	assert_bool(bool(withdrew.get("allowed", false))).override_failure_message(str(withdrew)).is_true()
	assert_bool(thief.left_field).is_true()
	assert_bool(thief.visible).override_failure_message("no body stays behind").is_false()
	assert_bool(Battle._session_hostiles.has(actor.combat_id)).is_false()
	assert_bool(actor.is_alive()).override_failure_message("gone, not downed").is_true()
	assert_bool(Battle.ended).override_failure_message("the hound still stands").is_false()
	hound_actor.hp = 0
	_party_waits()
	assert_bool(Battle.ended).is_true()
	var result := Battle.last_result
	assert_int(result.state).is_equal(BattleResult.State.VICTORY)
	assert_int(result.xp_awarded).override_failure_message(
		"the group pays for the hound only; the escaped thief pays no XP"
	).is_equal(hound_only)
	assert_int(_party_xp() - xp_before).is_equal(hound_only)
	assert_bool(GameState.flag_is_true(EncounterCatalog.defeated_flag(VANGUARD))).override_failure_message(
		"the group resolves on the member left"
	).is_true()
	assert_array(result.recovered_items).is_empty()


func test_a_fallen_thiefs_item_comes_back_with_the_spoils() -> void:
	var thief := await _open_thief_session()
	var actor := thief.battle_actor()
	Battle.controller._held_loot[actor.combat_id] = {
		"item_id": POULTICE, "name": "Bitterleaf Poultice", "from_id": "",
	}
	actor.hp = 0
	_party_waits()
	assert_bool(Battle.ended).is_true()
	var result := Battle.last_result
	assert_int(result.state).is_equal(BattleResult.State.VICTORY)
	assert_array(result.recovered_items).is_equal([{"item_id": POULTICE, "quantity": 1}])
	assert_bool(result.spoils.has({"item_id": POULTICE, "quantity": 1})).override_failure_message(
		"spoils: %s" % str(result.spoils)
	).is_true()


func test_a_lost_fight_leaves_the_dropped_item_on_the_field() -> void:
	var result := BattleResult.new()
	result.state = BattleResult.State.DEFEAT
	var controller := CombatController.new()
	controller._recovered_loot.append({"item_id": POULTICE, "quantity": 1})
	var keep := Battle.controller
	Battle.controller = controller
	Battle._return_recovered_loot(result)
	Battle.controller = keep
	assert_array(result.spoils).is_empty()
	assert_array(result.recovered_items).is_empty()


# --- helpers -----------------------------------------------------------------------------------

var _field: FieldMap


func _open_thief_session(group_id: StringName = &"") -> Hostile:
	var scene: Node = (load(TEST_ROOM_SCENE) as PackedScene).instantiate()
	add_child(scene)
	await get_tree().process_frame
	_field = scene.find_child("FieldMap", true, false) as FieldMap
	var hostile := _hostile(SCAVENGER, group_id, Vector2i(30, 30))
	var opened := Battle.start_session(_field, hostile)
	assert_bool(bool(opened.get("allowed", false))).override_failure_message(str(opened)).is_true()
	for ally: BattleActor in Battle.allies:
		ally.max_hp = 999
		ally.hp = 999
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
