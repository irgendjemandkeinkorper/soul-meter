extends GdUnitTestSuite
## D7 (docs/architecture-same-map-combat.md): saving is refused while a fight is live, with the
## refusal on the pause menu's save buttons. A fight is never serialized, so a save taken in the
## middle of one was a free escape, and in the Lower Trial Hall it lost the beat for good.

const HALL := "res://world/interiors/lower_trial_hall.tscn"
const SaveGameScript := preload("res://globals/save_game.gd")


## A private SaveGame that believes it stands in a gameplay scene, so a flush would write.
class FieldSaves:
	extends "res://globals/save_game.gd"

	func _in_gameplay_scene() -> bool:
		return true


var saves: FieldSaves
var _state_before: Dictionary


func before_test() -> void:
	_state_before = GameState.to_dict().duplicate(true)
	GameState.flags.clear()
	GameState._seed_demo_data()
	saves = auto_free(FieldSaves.new())
	var prefix := OS.get_temp_dir().path_join("soul-meter-fight-save-%s" % Time.get_ticks_usec())
	saves.save_path = prefix + ".save"
	saves.temp_path = prefix + ".save.tmp"
	saves.backup_path = prefix + ".save.bak"


func after_test() -> void:
	UIManager.close_all()
	if Battle.session_active and not Battle.ended:
		Battle._finish(BattleResult.State.FLED, &"fled")
	var slot := saves.manual_slot_path(1)
	for path: String in [saves.save_path, saves.backup_path, slot, slot + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	GameState.from_dict(_state_before)
	get_tree().paused = false


func test_no_save_is_written_during_a_fight_and_saving_returns_after_it() -> void:
	await _open_warden_fight()

	assert_bool(saves.save_to_slot(1)).is_false()
	assert_bool(saves.has_manual_save(1)).is_false()
	assert_bool(saves.save()).is_false()
	assert_bool(saves.has_save()).is_false()

	Battle._finish(BattleResult.State.FLED, &"fled")
	assert_bool(saves.save_to_slot(1)).is_true()


func test_an_autosave_staged_during_a_fight_waits_for_its_end() -> void:
	await _open_warden_fight()
	saves._pending_autosave_reason = "quest-completed"

	assert_bool(saves.flush_pending_autosave()).is_false()
	assert_str(saves._pending_autosave_reason).is_equal("quest-completed")

	Battle._finish(BattleResult.State.FLED, &"fled")
	assert_bool(saves.flush_pending_autosave()).is_true()


func test_the_pause_menu_disables_its_save_buttons_and_says_why() -> void:
	await _open_warden_fight()

	var menu := UIManager.open(GameFlow.PAUSE_MENU, false, true)
	await get_tree().process_frame
	for slot: int in range(1, SaveGameScript.MANUAL_SLOT_COUNT + 1):
		var button := menu.find_child("ManualSaveSlot%d" % slot, true, false) as Button
		assert_bool(button.disabled).is_true()
	var status := menu.find_child("SaveStatus", true, false) as Label
	assert_str(status.text).contains("fight")


func test_the_hall_rearms_a_warden_fight_a_load_interrupted() -> void:
	GameState.set_flag("tutorial_warden_started", true)
	var hall: Node = auto_free((load(HALL) as PackedScene).instantiate())
	add_child(hall)
	await get_tree().process_frame

	assert_bool(GameState.flag_is_true("tutorial_warden_started")).is_false()
	assert_bool((hall.get_node("WardenTrigger") as Area2D).monitoring).is_true()


func test_the_hall_rearms_a_keeper_fight_a_load_interrupted() -> void:
	GameState.set_flag("tutorial_warden_started", true)
	GameState.set_flag("tutorial_warden_cleared", true)
	GameState.set_flag("tutorial_keeper_started", true)
	GameState.set_flag("tutorial_keeper_fight_requested", true)
	var hall: Node = auto_free((load(HALL) as PackedScene).instantiate())
	add_child(hall)
	await get_tree().process_frame

	assert_bool(GameState.flag_is_true("tutorial_keeper_started")).is_false()
	assert_bool(GameState.flag_is_true("tutorial_keeper_fight_requested")).is_false()
	assert_bool(GameState.flag_is_true("tutorial_warden_started")).is_true()
	assert_bool(Battle.session_active).is_false()


func _open_warden_fight() -> void:
	var hall: Node = auto_free((load(HALL) as PackedScene).instantiate())
	add_child(hall)
	await get_tree().process_frame
	hall.call("request_warden_encounter")
	assert_bool(Battle.session_active).override_failure_message(
		"the fixture's warden fight never opened"
	).is_true()
