extends GdUnitTestSuite
## #712 session clock: time per state, per beat and per map, saved with the game.
## Time is driven through `advance()` and every input comes from a provider, so each case is
## exact and never depends on frame timing.

const SaveGameScript := preload("res://globals/save_game.gd")
const SharedStateSnapshot := preload("res://test/helpers/shared_state_snapshot.gd")

var _shared_state_at_start: Dictionary = {}
var _state: StringName = &"active"
var _activity: StringName = &"other"
var _beat := "RECRUIT"
var _map := "dom"
var _recap := false
var _clock: SessionClock
var _saves
var _save_paths: Array[String] = []


func before() -> void:
	_shared_state_at_start = SharedStateSnapshot.capture()


func after() -> void:
	SharedStateSnapshot.restore(_shared_state_at_start)


func before_test() -> void:
	_state = &"active"
	_activity = &"other"
	_beat = "RECRUIT"
	_map = "dom"
	_recap = false
	_clock = auto_free(SessionClock.new())
	_wire(_clock)


func after_test() -> void:
	for path: String in _save_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	_save_paths.clear()


func _wire(clock: SessionClock) -> void:
	clock.report_dir = ""
	clock.state_provider = func() -> StringName: return _state
	clock.activity_provider = func() -> StringName: return _activity
	clock.beat_provider = func() -> String: return _beat
	clock.map_provider = func() -> String: return _map
	clock.recap_provider = func() -> bool: return _recap


func test_nothing_counts_until_the_run_starts_or_after_it_stops() -> void:
	_advance(_clock, 5)
	assert_float(_clock.active_seconds()).is_equal(0.0)
	_clock.start()
	_advance(_clock, 5)
	_clock.stop()
	_advance(_clock, 5)
	assert_float(_clock.active_seconds()).is_equal(5.0)
	assert_bool(_clock.is_running()).is_false()
	assert_float(_clock.seconds_in(&"stalled")).is_equal(0.0)


func test_each_state_keeps_its_own_time_and_only_active_is_play() -> void:
	_clock.start()
	for state: StringName in [&"active", &"paused", &"unfocused", &"loading"]:
		_state = state
		_clock.advance(1.5)
	assert_float(_clock.active_seconds()).is_equal(1.5)
	assert_float(_clock.seconds_in(&"paused")).is_equal(1.5)
	assert_float(_clock.seconds_in(&"unfocused")).is_equal(1.5)
	assert_float(_clock.seconds_in(&"loading")).is_equal(1.5)
	# Only active time reaches the activity split and the map table.
	assert_float(_clock.activity_seconds(&"other")).is_equal(1.5)
	assert_float(float(_clock.maps()["dom"]["active"])).is_equal(1.5)


func test_a_frame_over_the_gap_limit_is_stalled_not_play() -> void:
	_clock.start()
	_clock.advance(SessionClock.MAX_FRAME_GAP_SECONDS + 0.5)
	assert_float(_clock.active_seconds()).is_equal(0.0)
	assert_float(_clock.seconds_in(&"stalled")).is_equal(SessionClock.MAX_FRAME_GAP_SECONDS + 0.5)


func test_active_time_splits_into_combat_dialogue_and_other() -> void:
	_clock.start()
	_activity = &"combat"
	_clock.advance(2.0)
	_activity = &"dialogue"
	_clock.advance(1.0)
	_activity = &"other"
	_clock.advance(0.5)
	assert_float(_clock.activity_seconds(&"combat")).is_equal(2.0)
	assert_float(_clock.activity_seconds(&"dialogue")).is_equal(1.0)
	assert_float(_clock.activity_seconds(&"other")).is_equal(0.5)
	assert_float(_clock.active_seconds()).is_equal(3.5)


func test_beats_record_when_they_began_and_how_long_they_lasted() -> void:
	_clock.start()
	_clock.advance(1.0)
	for i in 59:
		_clock.advance(1.0)
	_beat = "REPORT"
	_clock.advance(1.0)
	for i in 29:
		_clock.advance(1.0)
	var rows := _clock.beat_rows()
	assert_int(rows.size()).is_equal(2)
	assert_str(str(rows[0]["beat"])).is_equal("RECRUIT")
	assert_float(float(rows[0]["at"])).is_equal(1.0)
	assert_float(float(rows[0]["active"])).is_equal(60.0)
	assert_str(str(rows[1]["beat"])).is_equal("REPORT")
	assert_float(float(rows[1]["at"])).is_equal(61.0)
	assert_float(float(rows[1]["active"])).is_equal(29.0)


func test_a_beat_seen_again_is_not_recorded_twice() -> void:
	_clock.start()
	for i in 10:
		_clock.advance(1.0)
	assert_int(_clock.beats().size()).is_equal(1)


func test_maps_count_arrivals_and_active_time() -> void:
	_clock.start()
	_clock.advance(1.0)
	_map = "dorthkor_road"
	_clock.advance(2.0)
	_map = "dom"
	_clock.advance(1.0)
	var maps := _clock.maps()
	assert_int(int(maps["dom"]["visits"])).is_equal(2)
	assert_float(float(maps["dom"]["active"])).is_equal(2.0)
	assert_int(int(maps["dorthkor_road"]["visits"])).is_equal(1)
	assert_float(float(maps["dorthkor_road"]["active"])).is_equal(2.0)


func test_to_dict_and_from_dict_restore_every_number_exactly() -> void:
	_clock.start()
	_activity = &"combat"
	_clock.advance(1.25)
	_beat = "SECURE_ROAD"
	_map = "dorthkor_road"
	_clock.advance(1.75)
	_state = &"paused"
	_clock.advance(0.5)
	var saved := _clock.to_dict()

	var restored: SessionClock = auto_free(SessionClock.new())
	assert_bool(restored.from_dict(saved)).is_true()
	assert_dict(restored.to_dict()).is_equal(saved)
	assert_float(restored.active_seconds()).is_equal(3.0)
	assert_float(restored.seconds_in(&"paused")).is_equal(0.5)
	assert_array(restored.beat_rows()).is_equal(_clock.beat_rows())


func test_a_save_from_before_the_clock_loads_with_an_empty_clock() -> void:
	_clock.start()
	_advance(_clock, 3)
	assert_bool(_clock.from_dict({})).is_true()
	assert_float(_clock.active_seconds()).is_equal(0.0)
	assert_array(_clock.beats()).is_empty()
	assert_dict(_clock.maps()).is_empty()


func test_a_malformed_clock_gives_an_empty_clock_and_never_throws() -> void:
	_clock.start()
	_advance(_clock, 3)
	var bad := _clock.to_dict()
	bad["seconds"]["active"] = "three"
	assert_bool(SessionClock.validate_save_data(bad)).is_false()
	assert_bool(_clock.from_dict(bad)).is_false()
	assert_float(_clock.active_seconds()).is_equal(0.0)
	assert_bool(_clock.from_dict("not a dictionary")).is_false()
	assert_bool(SessionClock.validate_save_data({"seconds": {}, "activity": {}, "beats": [1], "maps": {}})).is_false()


func test_the_report_lists_states_beats_and_maps() -> void:
	_clock.start()
	_clock.advance(1.5)
	var text := _clock.report_markdown()
	assert_str(text).contains("## Session clock")
	assert_str(text).contains("| Active play | 0.0 |")
	assert_str(text).contains("| RECRUIT |")
	assert_str(text).contains("| dom | 1 |")


func test_the_recap_writes_one_report_per_run() -> void:
	var dir := OS.get_temp_dir().path_join("soul-meter-session-clock-%d" % Time.get_ticks_usec())
	_clock.report_dir = dir
	_clock.start()
	_clock.advance(1.0)
	assert_bool(DirAccess.dir_exists_absolute(dir)).is_false()
	_recap = true
	_clock.advance(1.0)
	_clock.advance(1.0)
	var written := Array(DirAccess.get_files_at(dir)).filter(
		func(name: String) -> bool: return name.ends_with(".md")
	)
	assert_int(written.size()).is_equal(1)
	assert_bool(bool(_clock.to_dict()["recap_reported"])).is_true()
	for name: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)


func test_the_clock_survives_a_disk_save_and_load() -> void:
	_saves = _new_saves()
	_wire(_saves.session_clock)
	_saves.session_clock.start()
	_activity = &"dialogue"
	_saves.session_clock.advance(1.0)
	_advance(_saves.session_clock, 41)
	var before: Dictionary = _saves.session_clock.to_dict()
	assert_bool(_saves.save()).is_true()

	_saves.session_clock.reset()
	assert_float(_saves.session_clock.active_seconds()).is_equal(0.0)
	assert_bool(_saves.load_save()).is_true()
	assert_dict(_saves.session_clock.to_dict()).is_equal(before)
	assert_float(_saves.session_clock.activity_seconds(&"dialogue")).is_equal(42.0)
	assert_bool(_saves.session_clock.is_running()).is_true()


func test_a_disk_save_without_the_clock_key_loads_with_an_empty_clock() -> void:
	_saves = _new_saves()
	_wire(_saves.session_clock)
	_saves.session_clock.start()
	_advance(_saves.session_clock, 5)
	assert_bool(_saves.save()).is_true()
	var payload: Dictionary = _saves._read_payload(_saves.save_path)
	assert_bool(payload.has("session_clock")).is_true()
	payload.erase("session_clock")
	var file := FileAccess.open(_saves.save_path, FileAccess.WRITE)
	file.store_var(payload)
	file.close()

	assert_bool(_saves.load_save()).is_true()
	assert_float(_saves.session_clock.active_seconds()).is_equal(0.0)
	assert_array(_saves.session_clock.beats()).is_empty()


func test_new_game_starts_an_empty_running_clock() -> void:
	_saves = _new_saves()
	_wire(_saves.session_clock)
	_saves.session_clock.start()
	_advance(_saves.session_clock, 5)
	_saves.new_game()
	assert_float(_saves.session_clock.active_seconds()).is_equal(0.0)
	assert_bool(_saves.session_clock.is_running()).is_true()


func test_a_runtime_snapshot_carries_the_clock() -> void:
	_saves = _new_saves()
	_wire(_saves.session_clock)
	_saves.session_clock.start()
	_saves.session_clock.advance(1.0)
	var snapshot: Dictionary = _saves.capture_runtime_state()
	_saves.session_clock.advance(1.0)
	_saves.restore_runtime_state(snapshot)
	assert_float(_saves.session_clock.active_seconds()).is_equal(1.0)


func _new_saves():
	var saves = auto_free(SaveGameScript.new())
	var prefix := OS.get_temp_dir().path_join("soul-meter-session-clock-save-%d" % Time.get_ticks_usec())
	saves.save_path = prefix + ".save"
	saves.temp_path = prefix + ".save.tmp"
	saves.backup_path = prefix + ".save.bak"
	_save_paths = [saves.save_path, saves.temp_path, saves.backup_path]
	return saves


## One-second frames: a single frame over MAX_FRAME_GAP_SECONDS would count as stalled.
func _advance(clock: SessionClock, seconds: int) -> void:
	for i in seconds:
		clock.advance(1.0)
