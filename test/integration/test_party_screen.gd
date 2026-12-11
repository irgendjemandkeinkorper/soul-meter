extends GdUnitTestSuite
## FR-505: the party screen is where a companion's personal quest is talked
## through — there's no field NPC for companions. Since U3 that screen is the Register of
## Persons (ui/screens/character_sheet.gd), which P opens.

const DIALOGUE_BALLOON := preload("res://ui/dialogue/dialogue_balloon.gd")

var _original_party: Array[PartyMember]


func before_test() -> void:
	UIManager.close_all()
	get_tree().paused = false
	_original_party = GameState.party.duplicate()


func after_test() -> void:
	UIManager.close_all()
	get_tree().paused = false
	GameState.party = _original_party


func _serai_lun() -> PartyMember:
	for candidate in GameState.recruitable_candidates():
		if candidate.id == "serai-lun":
			return candidate
	fail("serai-lun is no longer a recruitable candidate")
	return null


## The Register is opaque and draws above the balloon, so it has to leave before Talk speaks.
func test_talk_closes_the_register_and_the_conversation_owns_the_pause() -> void:
	var sheet := await _open_register_on_serai()
	(sheet.find_child("PersonalQuestButton", true, false) as Button).pressed.emit()
	assert_bool(UIManager.is_open()).override_failure_message(
		"the conversation opened behind the Register"
	).is_false()
	await get_tree().process_frame
	await get_tree().process_frame
	var balloons := get_tree().get_nodes_in_group(DIALOGUE_BALLOON.GROUP)
	assert_int(balloons.size()).is_equal(1)
	assert_bool(get_tree().paused).is_true()
	for balloon: Node in balloons:
		balloon.free()
	assert_bool(get_tree().paused).is_false()


## Closing the stack under a fight would take its HUD, so Talk waits for the fight to end.
func test_talk_waits_while_a_fight_is_live() -> void:
	var was_active: bool = Battle.session_active
	Battle.session_active = true
	var sheet := await _open_register_on_serai()
	var disabled: bool = (sheet.find_child("PersonalQuestButton", true, false) as Button).disabled
	Battle.session_active = was_active
	assert_bool(disabled).is_true()


## The roster describes a seated companion as they are, not as first recruited.
func test_the_roster_lists_the_seated_member_rather_than_a_fresh_copy() -> void:
	var lead := PartyMember.new()
	lead.id = GameState.PROTAGONIST_ID
	lead.display_name = "Vex"
	var seated := _serai_lun()
	GameState.party = [lead, seated]
	var runner := scene_runner("res://ui/screens/tavern.tscn")
	await runner.simulate_frames(2)
	assert_bool((runner.scene().get("_candidates") as Array).has(seated)).is_true()


func _open_register_on_serai() -> Control:
	var lead := PartyMember.new()
	lead.id = GameState.PROTAGONIST_ID
	lead.display_name = "Vex"
	GameState.party = [lead, _serai_lun()]
	var sheet := UIManager.open(UIManager.PARTY, true)
	await get_tree().process_frame
	var list := sheet.find_child("MemberList", true, false) as ItemList
	list.select(1)
	list.item_selected.emit(1)
	await get_tree().process_frame
	return sheet


func test_quest_button_hidden_for_a_companion_with_no_authored_quest() -> void:
	var vex := PartyMember.new()
	vex.id = GameState.PROTAGONIST_ID
	vex.display_name = "Vex"
	var no_quest := PartyMember.new()
	no_quest.id = "no-quest-companion"
	no_quest.display_name = "Undecided"
	GameState.party = [vex, no_quest]

	var runner := scene_runner("res://ui/screens/character_sheet.tscn")
	await runner.simulate_frames(2)
	var list := runner.find_child("MemberList", true, false) as ItemList
	list.select(1)
	list.item_selected.emit(1)
	await runner.simulate_frames(1)

	var button := runner.find_child("PersonalQuestButton", true, false) as Button
	assert_object(button).is_not_null()
	assert_bool(button.visible).is_false()


func test_quest_button_visible_and_labeled_for_serai_lun() -> void:
	var vex := PartyMember.new()
	vex.id = GameState.PROTAGONIST_ID
	vex.display_name = "Vex"
	GameState.party = [vex, _serai_lun()]

	var runner := scene_runner("res://ui/screens/character_sheet.tscn")
	await runner.simulate_frames(2)
	var list := runner.find_child("MemberList", true, false) as ItemList
	list.select(1)
	list.item_selected.emit(1)
	await runner.simulate_frames(1)

	var button := runner.find_child("PersonalQuestButton", true, false) as Button
	assert_object(button).is_not_null()
	assert_bool(button.visible).is_true()
	assert_str(button.text).contains("Serai-Lun")


func test_quest_button_is_available_for_each_new_companion() -> void:
	var vex := PartyMember.new()
	vex.id = GameState.PROTAGONIST_ID
	vex.display_name = "Vex"
	for companion_id: String in PackedStringArray(
		["ressa-quickfingers", "korrath-ninefold", "maura-greyfen"]
	):
		var companion: PartyMember = null
		for candidate: PartyMember in GameState.recruitable_candidates():
			if candidate.id == companion_id:
				companion = candidate
				break
		assert_object(companion).is_not_null()
		GameState.party = [vex, companion]

		var runner := scene_runner("res://ui/screens/character_sheet.tscn")
		await runner.simulate_frames(2)
		var list := runner.find_child("MemberList", true, false) as ItemList
		list.select(1)
		list.item_selected.emit(1)
		await runner.simulate_frames(1)

		var button := runner.find_child("PersonalQuestButton", true, false) as Button
		assert_object(button).is_not_null()
		assert_bool(button.visible).is_true()
		assert_str(button.text).contains(companion.display_name)
		runner.scene().queue_free()
		await runner.simulate_frames(1)
