extends GdUnitTestSuite
## #713 (N4): the Roar's readings, the hidden wrong one and the read-back survive a save written to
## disk and read back through the real migration path; and a save made under the old recap (at the
## Broken Muster) still loads into a playable chapter.

const SharedStateSnapshot := preload("res://test/helpers/shared_state_snapshot.gd")

var _shared_state_at_start: Dictionary
var _paths_before: Array[String] = []
var _test_paths: Array[String] = []


func before() -> void:
	_shared_state_at_start = SharedStateSnapshot.capture()


func after() -> void:
	SharedStateSnapshot.restore(_shared_state_at_start)


func before_test() -> void:
	_paths_before = [SaveGame.save_path, SaveGame.temp_path, SaveGame.backup_path]
	var prefix := OS.get_temp_dir().path_join("soul-meter-roar-readings-%s" % Time.get_ticks_usec())
	SaveGame.save_path = prefix + ".save"
	SaveGame.temp_path = prefix + ".save.tmp"
	SaveGame.backup_path = prefix + ".save.bak"
	_test_paths = [SaveGame.save_path, SaveGame.temp_path, SaveGame.backup_path]
	GameState.flags.clear()
	GameState.party.clear()
	GameState._seed_demo_data()
	QuestRegistry.reset()
	Reputation.from_dict({})
	SaveGame._apply_runtime_feature_flags()


func after_test() -> void:
	for path: String in _test_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	SaveGame.save_path = _paths_before[0]
	SaveGame.temp_path = _paths_before[1]
	SaveGame.backup_path = _paths_before[2]
	UIManager.reset_reward_reveals()


func _measure_the_roar() -> void:
	GameState.set_flag("chapter_one_resolution", "hold-both")
	QuestRegistry.offer(QuestRegistry.UNANSWERED_ROAR)
	GameState.set_flag("chapter_roar_measured", true)
	QuestRegistry.UNANSWERED_ROAR.update()


## Writes the save to disk, wipes the live state, and reads the file back through the same
## migration and section loaders `SaveGame.load_save()` uses (without the travel it then requests).
func _round_trip() -> void:
	assert_bool(SaveGame.save()).is_true()
	GameState.flags.clear()
	QuestRegistry.reset()
	Reputation.from_dict({})
	var prepared: Dictionary = SaveGame._prepare_for_load(SaveGame._read_payload(SaveGame.save_path))
	assert_bool(bool(prepared.get("ok", false))).override_failure_message(
		"the save did not reload: %s" % prepared.get("error", "")
	).is_true()
	var payload: Dictionary = prepared["payload"]
	assert_bool(GameState.from_dict(payload["game_state"])).is_true()
	SaveGame._apply_runtime_feature_flags()
	QuestRegistry.from_dict(payload["quests"])
	Reputation.from_dict(payload["reputation"])


func test_held_wrong_and_not_held_readings_survive_a_save() -> void:
	_measure_the_roar()
	RoarReadings.record(RoarReadings.LONG_VERGE, true)
	RoarReadings.record(RoarReadings.KESSELFORD, false)

	_round_trip()

	assert_str(RoarReadings.state(RoarReadings.LONG_VERGE)).is_equal(RoarReadings.HELD)
	assert_str(RoarReadings.state(RoarReadings.KESSELFORD)).is_equal(RoarReadings.HELD_WRONG)
	assert_str(RoarReadings.state(RoarReadings.HOLLOWMERE)).is_empty()
	assert_bool(RoarReadings.is_open(RoarReadings.HOLLOWMERE)).is_true()
	assert_bool(QuestRegistry.is_active(QuestRegistry.UNANSWERED_ROAR)).is_true()
	assert_str(QuestRegistry.objective_for(QuestRegistry.UNANSWERED_ROAR)).contains(
		"the Hollowmere reading"
	)


func test_the_read_back_and_its_exposure_survive_a_save() -> void:
	_measure_the_roar()
	RoarReadings.record(RoarReadings.HOLLOWMERE, false)
	assert_bool(QuestRegistry.carry_roar_measure()).is_true()

	_round_trip()

	assert_bool(RoarReadings.carried()).is_true()
	assert_str(String(RoarReadings.exposed())).is_equal("hollowmere")
	assert_bool(QuestRegistry.flags_met(QuestRegistry.UNANSWERED_ROAR)).is_true()
	assert_bool(QuestRegistry.carry_roar_measure()).override_failure_message(
		"a reload let the read-back run again"
	).is_false()
	assert_bool(QuestRegistry.resolve_unanswered_roar("sound-the-shortfall")).is_true()
	assert_bool(ChapterOneProgress.awaiting_recap()).is_true()


## A save made past the old recap (the player chose Continue Exploring after the Muster ruling, then
## took the Roar's measure under the old rules) loads into a chapter that can still close: the Roar
## asks for the read-back, the roads stay open, and the recap is not shown a second time.
func test_a_save_past_the_old_recap_still_loads_and_finishes() -> void:
	_measure_the_roar()
	GameState.set_flag("chapter_one_free_roam", true)
	# The old Roar knew only `chapter_roar_measured`; strip the new flag a fresh save would lack.
	GameState.flags.erase(RoarReadings.CARRIED_FLAG)

	_round_trip()

	assert_bool(ChapterOneProgress.in_free_roam()).is_true()
	assert_bool(ChapterOneProgress.awaiting_recap()).is_false()
	assert_bool(QuestRegistry.flags_met(QuestRegistry.UNANSWERED_ROAR)).is_false()
	var route := QuestRegistry.dialogue_route_for_actor(
		"themka-gaath", "res://dialogue/council_elder.dialogue", "start"
	)
	assert_str(str(route["source"])).is_equal("res://dialogue/main/unanswered_roar.dialogue")
	assert_bool(QuestRegistry.carry_roar_measure()).is_true()
	assert_bool(QuestRegistry.resolve_unanswered_roar("carry-it-yourself")).is_true()
	assert_bool(ChapterOneProgress.awaiting_recap()).override_failure_message(
		"a save already past the recap was shown it again"
	).is_false()


## The exposure's Trial Council cost survives a save, and a loaded game neither charges it again
## nor loses it; a save made before the read-back charges it once, after the load.
func test_the_exposure_cost_survives_a_save_and_is_charged_once() -> void:
	_measure_the_roar()
	RoarReadings.record(RoarReadings.KESSELFORD, false)
	_round_trip()
	assert_int(Reputation.events_for(FactionIds.TRIAL_COUNCIL).size()).is_equal(0)

	assert_bool(QuestRegistry.carry_roar_measure()).is_true()
	assert_float(Reputation.standing(FactionIds.TRIAL_COUNCIL)).is_equal(
		RoarReadings.EXPOSURE_STANDING_DELTA
	)

	_round_trip()
	var events := Reputation.events_for(FactionIds.TRIAL_COUNCIL)
	assert_int(events.size()).is_equal(1)
	assert_str(events[0].cause).is_equal(RoarReadings.EXPOSURE_CAUSE)
	assert_float(Reputation.standing(FactionIds.TRIAL_COUNCIL)).is_equal(
		RoarReadings.EXPOSURE_STANDING_DELTA
	)
	assert_str(String(RoarReadings.exposed())).is_equal("kesselford")
	assert_bool(QuestRegistry.carry_roar_measure()).override_failure_message(
		"the loaded game read the measure back a second time"
	).is_false()
	assert_int(Reputation.events_for(FactionIds.TRIAL_COUNCIL).size()).is_equal(1)


## A save made between the Muster ruling and its recap (the old recap was due but not yet seen)
## loads with the recap moved to the Roar's end, and the roads the readings need are open.
func test_a_save_awaiting_the_old_recap_now_reaches_it_at_the_roar() -> void:
	GameState.set_flag("chapter_one_resolution", "hold-both")

	_round_trip()

	assert_bool(ChapterOneProgress.extended_chapter()).is_true()
	assert_bool(ChapterOneProgress.awaiting_recap()).is_false()
	QuestRegistry.offer(QuestRegistry.UNANSWERED_ROAR)
	GameState.set_flag("chapter_roar_measured", true)
	QuestRegistry.UNANSWERED_ROAR.update()
	assert_bool(QuestRegistry.carry_roar_measure()).is_true()
	assert_bool(QuestRegistry.resolve_unanswered_roar("seal-the-measure")).is_true()
	assert_bool(ChapterOneProgress.awaiting_recap()).is_true()
