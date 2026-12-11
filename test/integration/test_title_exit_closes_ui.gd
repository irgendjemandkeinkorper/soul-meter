extends GdUnitTestSuite
## #670: a screen stacked over the title (Load Game) must not outlive the title. GameFlow closes
## the UI stack when the chart leaves Title, as it already does when Title is entered.

const TITLE_STATE_PATH := "StateChart/Root/Menus/Title"
const CHARGEN_STATE_PATH := "StateChart/Root/Menus/CharacterCreation"
const INTRO_STATE_PATH := "StateChart/Root/Menus/IntroNarration"
const LOADING_STATE_PATH := "StateChart/Root/Playing/Loading"
const ACTIVE_STATE_PATH := "StateChart/Root/Playing/Active"
const PAUSED_STATE_PATH := "StateChart/Root/Playing/Paused"
const LOAD_GAME_SCREEN := preload("res://ui/screens/load_game.tscn")

var _loading_handler_was_connected := false
var _target_scene_before := ""
var _target_spawn_before: StringName = &"default"


func before_test() -> void:
	_target_scene_before = GameFlow._target_scene
	_target_spawn_before = GameFlow._target_spawn_id
	await _return_to_title()
	# Keep the test on the chart: no real scene load behind Loading.
	var loading_state := GameFlow.get_node(LOADING_STATE_PATH)
	_loading_handler_was_connected = loading_state.state_entered.is_connected(
		GameFlow._on_loading_entered
	)
	if _loading_handler_was_connected:
		loading_state.state_entered.disconnect(GameFlow._on_loading_entered)
	UIManager.close_all()


func after_test() -> void:
	await _return_to_title()
	var loading_state := GameFlow.get_node(LOADING_STATE_PATH)
	if (
		_loading_handler_was_connected
		and not loading_state.state_entered.is_connected(GameFlow._on_loading_entered)
	):
		loading_state.state_entered.connect(GameFlow._on_loading_entered)
	GameFlow._target_scene = _target_scene_before
	GameFlow._target_spawn_id = _target_spawn_before
	UIManager.close_all()


func test_a_load_from_the_title_closes_the_load_game_window() -> void:
	UIManager.open(LOAD_GAME_SCREEN)
	await get_tree().process_frame
	assert_bool(UIManager.is_open()).is_true()

	# What load_game.gd does after a successful load: a destination, then `new_game`.
	SaveGame.load_requested.emit(LoadDestination.new(&"dom", &"default"))
	GameFlow.send_event("new_game")
	await get_tree().process_frame

	assert_bool(_state_is_active(LOADING_STATE_PATH)).is_true()
	assert_bool(UIManager.is_open()).override_failure_message(
		"The Load Game window outlived the title"
	).is_false()


func test_starting_character_creation_still_opens_its_screen() -> void:
	# Title's exit closes the stack before CharacterCreation's entry opens its own screen.
	GameFlow.send_event("start_chargen")
	await get_tree().process_frame
	assert_bool(_state_is_active(CHARGEN_STATE_PATH)).is_true()
	assert_bool(UIManager.is_open()).is_true()


func _state_is_active(path: String) -> bool:
	var state := GameFlow.get_node_or_null(path)
	return state != null and bool(state.get("active"))


func _return_to_title() -> void:
	if _state_is_active(TITLE_STATE_PATH):
		return
	if _state_is_active(CHARGEN_STATE_PATH):
		GameFlow.send_event("new_game")
		await get_tree().process_frame
	if _state_is_active(INTRO_STATE_PATH):
		GameFlow.send_event("intro_done")
		await get_tree().process_frame
	if _state_is_active(LOADING_STATE_PATH):
		GameFlow.send_event("level_ready")
		await get_tree().process_frame
	if _state_is_active(ACTIVE_STATE_PATH):
		GameFlow.send_event("pause")
		await get_tree().process_frame
	if _state_is_active(PAUSED_STATE_PATH):
		GameFlow.send_event("to_main_menu")
		await get_tree().process_frame
	assert_bool(_state_is_active(TITLE_STATE_PATH)).is_true()
