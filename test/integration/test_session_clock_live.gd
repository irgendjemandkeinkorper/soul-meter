extends GdUnitTestSuite
## #712: the real SaveGame clock in the running tree, with no test providers. Real frames add
## active time; a paused tree (dialogue, screens) is still play; GameFlow's pause menu is not;
## beats come from ChapterOneProgress; the recap writes a report.

var _clock_before: Dictionary = {}
var _running_before := false
var _report_dir_before := ""
var _game_state_before: Dictionary = {}
var _report_dir := ""


func before_test() -> void:
	_clock_before = SaveGame.session_clock.to_dict()
	_running_before = SaveGame.session_clock.is_running()
	_report_dir_before = SaveGame.session_clock.report_dir
	_game_state_before = GameState.to_dict()
	var base := OS.get_environment("SOUL_METER_TEST_DATA_DIR")
	if base.is_empty():
		base = OS.get_temp_dir()
	_report_dir = base.path_join("session-clock-live-%d" % Time.get_ticks_usec())
	SaveGame.session_clock.report_dir = _report_dir
	SaveGame.session_clock.reset()
	SaveGame.session_clock.start()


func after_test() -> void:
	get_tree().paused = false
	SaveGame.session_clock.set_pause_menu_open(false)
	GameState.from_dict(_game_state_before)
	SaveGame.session_clock.from_dict(_clock_before)
	SaveGame.session_clock.report_dir = _report_dir_before
	if _running_before:
		SaveGame.session_clock.start()
	else:
		SaveGame.session_clock.stop()
	if DirAccess.dir_exists_absolute(_report_dir):
		for name: String in DirAccess.get_files_at(_report_dir):
			DirAccess.remove_absolute(_report_dir.path_join(name))
		DirAccess.remove_absolute(_report_dir)


func test_real_frames_add_active_time() -> void:
	await _frames(20)
	assert_float(SaveGame.session_clock.active_seconds()).is_greater(0.0)
	assert_float(SaveGame.session_clock.seconds_in(&"paused")).is_equal(0.0)


func test_a_paused_tree_is_still_play_but_the_pause_menu_is_not() -> void:
	await _frames(5)
	get_tree().paused = true # what a dialogue balloon does
	var active_before := SaveGame.session_clock.active_seconds()
	await _frames(10)
	assert_float(SaveGame.session_clock.active_seconds()).is_greater(active_before)
	assert_float(SaveGame.session_clock.seconds_in(&"paused")).is_equal(0.0)

	GameFlow._on_paused_entered()
	var paused_active := SaveGame.session_clock.active_seconds()
	await _frames(10)
	GameFlow._on_paused_exited()
	assert_float(SaveGame.session_clock.active_seconds()).is_equal(paused_active)
	assert_float(SaveGame.session_clock.seconds_in(&"paused")).is_greater(0.0)


func test_beats_follow_chapter_one_progress_and_the_recap_writes_a_report() -> void:
	GameState.set_flag("chapter_one_resolution", "")
	GameState.set_flag("chapter_one_free_roam", false)
	SaveGame.session_clock.advance(1.0)
	var first := str(SaveGame.session_clock.beats()[-1]["beat"])
	assert_str(first).is_equal(
		str(ChapterOneProgress.Stage.keys()[ChapterOneProgress.current_stage()])
	)
	assert_bool(DirAccess.dir_exists_absolute(_report_dir)).is_false()

	GameState.set_flag("chapter_one_resolution", "hold-both")
	SaveGame.session_clock.advance(1.0)
	assert_str(str(SaveGame.session_clock.beats()[-1]["beat"])).is_equal("COMPLETE")
	var reports := Array(DirAccess.get_files_at(_report_dir)).filter(
		func(name: String) -> bool: return name.ends_with(".md")
	)
	assert_int(reports.size()).is_equal(1)
	var text := FileAccess.get_file_as_string(_report_dir.path_join(str(reports[0])))
	assert_str(text).contains("| COMPLETE |")

	GameState.set_flag("chapter_one_free_roam", true)
	SaveGame.session_clock.advance(1.0)
	assert_str(str(SaveGame.session_clock.beats()[-1]["beat"])).is_equal("FREE_ROAM")


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
