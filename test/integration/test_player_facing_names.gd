extends GdUnitTestSuite
## Rendered audit 2026-11-22: ids and file names printed where the player reads names.

const StandingUI := preload("res://ui/screens/standing.gd")

var _party_snapshot: Array[PartyMember] = []
var _slot_backup: PackedByteArray
var _slot_existed := false


func before_test() -> void:
	_party_snapshot = GameState.party.duplicate()
	var path := SaveGame.manual_slot_path(1)
	_slot_existed = FileAccess.file_exists(path)
	_slot_backup = FileAccess.get_file_as_bytes(path) if _slot_existed else PackedByteArray()


func after_test() -> void:
	GameState.party = _party_snapshot
	var path := SaveGame.manual_slot_path(1)
	if _slot_existed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(_slot_backup)
		file.close()
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func test_the_sheet_names_discipline_and_background() -> void:
	var member := PartyMember.new()
	member.id = GameState.PROTAGONIST_ID
	member.display_name = "Vex"
	member.discipline = "thamshaper"
	member.background = "verlossen-miner"
	GameState.party = [member]
	var runner := scene_runner("res://ui/screens/character_sheet.tscn")
	await runner.simulate_frames(2)
	var calling := runner.find_child("Calling", true, false) as Label
	assert_str(calling.text).contains("Thamshaper").contains("Verlossen Miner")


func test_standing_names_the_place_rather_than_its_scene_file() -> void:
	assert_str(StandingUI.format_scene("res://world/starting_town.tscn")).is_equal("Dom")
	assert_str(StandingUI.format_scene("res://world/test_room.tscn")).is_equal("Wilds")
	assert_str(StandingUI.format_scene("res://world/interiors/trial_hall.tscn")).is_equal("Dom")


func test_save_slots_name_the_place_rather_than_its_id() -> void:
	var file := FileAccess.open(SaveGame.manual_slot_path(1), FileAccess.WRITE)
	file.store_var({"location_id": "lower_trial_hall_interior", "elapsed_seconds": 120})
	file.close()
	for script_path: String in ["res://ui/screens/load_game.gd", "res://ui/screens/pause_menu.gd"]:
		var screen: Object = auto_free((load(script_path) as GDScript).new())
		var label := str(screen.call("_slot_label", 1))
		assert_str(label).contains("Dom").not_contains("Interior")
