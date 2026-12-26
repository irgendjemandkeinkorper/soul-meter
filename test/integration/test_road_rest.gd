extends GdUnitTestSuite
## #732 road rest (docs/design/world-travel-2026-12-21.md §3.3): full HP and Breath, the clock
## passes, injuries stay, one ambush roll per rest, and an interrupted rest restores nothing.

const SharedStateSnapshot := preload("res://test/helpers/shared_state_snapshot.gd")

var _state: Dictionary
var _clock: Dictionary
var _plan_before: TravelPlan
var _field_scene: Node2D
var _member: PartyMember


func before_test() -> void:
	_state = SharedStateSnapshot.capture()
	_clock = WorldClock.to_dict()
	_plan_before = GameFlow.travel_plan
	UIManager.close_all()
	get_tree().paused = false
	GameState.flags.clear()
	GameState.surrender_outcomes.clear()
	WorldClock.reset()
	_member = _traveler()
	GameState.set_party([_member] as Array[PartyMember])
	_mount("res://world/test_room.tscn")
	for hostile: Hostile in _field().hostiles():
		hostile.state = Hostile.State.DOWNED


func after_test() -> void:
	UIManager.close_all()
	for child: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if child.scene_file_path == "res://ui/dialogue/dialogue_balloon.tscn":
			child.queue_free()
	if bool(GameFlow.get_node("StateChart/Root/Playing/Battle").get("active")):
		GameFlow.send_event(&"battle_end")
	if is_instance_valid(_field_scene):
		_field_scene.free()
	if not Battle.encounter_id.is_empty():
		Battle.allies.clear()
		Battle.enemies.clear()
		Battle._definition.clear()
		Battle._combat_history.clear()
		Battle.controller = null
		Battle.encounter_id = &""
		Battle.last_result = null
		Battle.ended = true
		Battle.session_active = false
	SharedStateSnapshot.restore(_state)
	WorldClock.from_dict(_clock)
	GameFlow.travel_plan = _plan_before
	get_tree().paused = false


func test_eight_hours_is_one_phase_and_dawn_is_the_next_morning() -> void:
	for phase: StringName in WorldClock.PHASES:
		assert_int(RoadRest.phases_for(RoadRest.EIGHT_HOURS, phase)).is_equal(1)
	assert_int(RoadRest.phases_for(RoadRest.UNTIL_DAWN, &"morning")).is_equal(4)
	assert_int(RoadRest.phases_for(RoadRest.UNTIL_DAWN, &"afternoon")).is_equal(3)
	assert_int(RoadRest.phases_for(RoadRest.UNTIL_DAWN, &"evening")).is_equal(2)
	assert_int(RoadRest.phases_for(RoadRest.UNTIL_DAWN, &"night")).is_equal(1)
	assert_int(RoadRest.phases_for(&"a_week", &"night")).is_zero()


## Half the chance that the leg offers anything at all.
func test_the_ambush_chance_is_half_the_legs_encounter_chance() -> void:
	var expected := {&"dom-kesselford": 25.0, &"dom-dorthkor_road": 50.0, &"dom-wound_lip": 50.0}
	for route: Dictionary in WorldMapRegistry.all_routes():
		if expected.has(route["id"]):
			assert_float(RoadRest.ambush_chance(route)).is_equal_approx(expected[route["id"]], 0.001)
	assert_float(RoadRest.ambush_chance({"steps": 5})).is_zero()


func test_the_ambush_roll_lands_near_its_chance_and_only_on_the_legs_table() -> void:
	var route := _route()
	var hits := 0
	for seed: int in 2000:
		var encounter := RoadRest.ambush_encounter(route, seed, 0)
		if encounter != &"":
			hits += 1
			assert_array([&"loam-boar", &"dorthkor-vanguard"]).contains([encounter])
	assert_float(hits / 2000.0).is_equal_approx(0.5, 0.04)


func test_a_quiet_rest_restores_hp_and_breath_passes_the_clock_and_keeps_injuries() -> void:
	for case: Array in [[RoadRest.EIGHT_HOURS, 1], [RoadRest.UNTIL_DAWN, 4]]:
		WorldClock.reset()
		_hurt()
		_install(_seed_where(false), 4)

		var result: Dictionary = GameFlow.rest_on_road(case[0])

		assert_str(result["event"]).is_equal("rested")
		assert_int(result["phases"]).is_equal(case[1])
		assert_int(_member.hp).is_equal(_member.max_hp)
		assert_int(_member.breath).is_equal(_member.breath_max)
		assert_dict(_member.injuries).is_equal({"leg": {"injury": "leg-lamed"}})
		assert_int(WorldClock.phase_count).is_equal(case[1])
		assert_int(GameFlow.travel_plan.progress_step).is_equal(4)
		assert_int(int(GameFlow.travel_plan.state)).is_equal(TravelPlan.State.EN_ROUTE)
		assert_int(GameFlow.travel_plan.rests_taken).is_equal(1)
		assert_dict(GameState.travel_plan).is_equal(GameFlow.travel_plan.to_dict())


func test_until_dawn_rolls_the_day_over() -> void:
	WorldClock.advance("test")
	_install(_seed_where(false), 4)
	GameFlow.rest_on_road(RoadRest.UNTIL_DAWN)
	assert_str(WorldClock.phase()).is_equal("morning")
	assert_int(WorldClock.day_index()).is_equal(1)


func test_an_interrupted_rest_opens_a_fight_and_restores_nothing() -> void:
	_member.attributes = {}
	_member.skill_percentages = {}
	# #726: a badly failed slip lets the enemies act first, which would down this hurt traveler
	# before the fight opens. Ear for Trouble cancels that; the perk does nothing without #726.
	_member.perk_ids = PackedStringArray(["general-ear-for-trouble"])
	_hurt()
	_install(_seed_where(true), 4)

	var result: Dictionary = GameFlow.rest_on_road(RoadRest.EIGHT_HOURS)

	assert_str(result["event"]).is_equal("battle_started")
	assert_int(_member.hp).is_equal(3)
	assert_int(_member.breath).is_equal(1)
	assert_int(WorldClock.phase_count).is_zero()
	var plan := GameFlow.travel_plan
	assert_int(int(plan.state)).is_equal(TravelPlan.State.IN_BATTLE)
	# The rest's fight is an ordinary slot at this step, ahead of the leg's own later one.
	assert_int(plan.encounter_schedule.size()).is_equal(2)
	assert_int(plan.encounter_schedule[0]["at_step"]).is_equal(4)
	assert_int(plan.encounter_schedule[1]["at_step"]).is_equal(9)
	var victory := BattleResult.new()
	victory.state = BattleResult.State.VICTORY
	Battle.battle_ended.emit(victory)
	assert_bool(bool(plan.encounter_schedule[0]["resolved"])).is_true()
	assert_bool(bool(plan.encounter_schedule[1]["resolved"])).is_false()
	assert_int(int(plan.state)).is_equal(TravelPlan.State.EN_ROUTE)


func test_wayfinding_can_slip_the_ambush_and_the_rest_completes() -> void:
	_hurt()
	_install(_seed_where(true, true), 4)
	var result: Dictionary = GameFlow.rest_on_road(RoadRest.EIGHT_HOURS)
	assert_str(result["event"]).is_equal("rested")
	assert_bool(result["slipped"]).is_true()
	assert_int(_member.hp).is_equal(_member.max_hp)
	assert_int(WorldClock.phase_count).is_equal(1)


func test_the_roll_survives_a_save() -> void:
	_install(_seed_where(false), 4)
	GameFlow.rest_on_road(RoadRest.EIGHT_HOURS)
	var saved: Dictionary = bytes_to_var(var_to_bytes(GameState.to_dict()))
	var before := GameFlow.travel_plan.to_dict()
	GameState.travel_plan = {}
	GameFlow.travel_plan = null
	assert_bool(GameState.from_dict(saved)).is_true()
	GameFlow._restore_travel_plan()
	assert_dict(GameFlow.travel_plan.to_dict()).is_equal(before)
	assert_int(GameFlow.travel_plan.rests_taken).is_equal(1)


func test_a_journey_saved_before_road_rest_loads_with_none_taken() -> void:
	_install(5, 4)
	var old := GameFlow.travel_plan.to_dict()
	old.erase("rests_taken")
	var restored := TravelPlan.from_dict(bytes_to_var(var_to_bytes(old)))
	assert_int(restored.rests_taken).is_zero()
	assert_array(restored.encounter_schedule).is_equal(GameFlow.travel_plan.encounter_schedule)


func test_rest_is_refused_off_the_road_and_changes_nothing() -> void:
	_hurt()
	GameFlow.travel_plan = null
	_assert_refused()
	_install(5, 0)  # still at the gate
	_assert_refused()
	_install(5, 9)
	GameFlow.travel_plan.state = TravelPlan.State.AVOID_PROMPT
	_assert_refused()


func test_rest_is_refused_with_a_hostile_in_sight() -> void:
	_hurt()
	_install(_seed_where(false), 4)
	var wight := _field_scene.get_node("BogWight") as Hostile
	wight.state = Hostile.State.IDLE
	wight.global_position = _field().player().global_position + Vector2(500.0, 0.0)
	assert_str(GameFlow.road_rest_refusal()).is_equal(GameFlow.REST_HOSTILE_REFUSAL)
	_assert_refused()
	wight.global_position = _field().player().global_position + Vector2(3000.0, 0.0)
	assert_str(GameFlow.road_rest_refusal()).is_empty()


func test_rest_is_refused_in_a_fight_and_inside_a_set_piece_map() -> void:
	_hurt()
	_install(_seed_where(false), 4)
	Battle.session_active = true
	_assert_refused()
	Battle.session_active = false
	_field_scene.free()
	_mount("res://world/interiors/lower_trial_hall.tscn")
	assert_str(GameFlow.road_rest_refusal()).is_equal(GameFlow.REST_PLACE_REFUSAL)
	_assert_refused()


func test_a_finished_road_rest_opens_the_companion_talk_and_leaves_the_map() -> void:
	var serai := _traveler()
	serai.id = CompanionRestTalk.SERAI_LUN
	GameState.set_party([_member, serai] as Array[PartyMember])
	for _surrender: int in CompanionRestTalk.PATTERN_COUNT:
		GameState.record_surrender_outcome("spared", "gnaal-rift-scavenger", "Scavenger", "road")
	_install(_seed_where(false), 4)
	var screen := UIManager.open(UIManager.REGION_MAP) as RegionMapScreen
	await get_tree().process_frame
	(screen.find_child("RestEightHoursButton", true, false) as Button).pressed.emit()
	for _frame: int in 4:
		await get_tree().process_frame
	assert_str(GameState.get_flag(CompanionRestTalk.REACTION_FLAG, "")).is_equal(CompanionRestTalk.TALLY)
	assert_bool(UIManager.is_open()).is_false()
	assert_int(int(GameFlow.travel_plan.state)).is_equal(TravelPlan.State.EN_ROUTE)


func test_the_map_offers_rest_between_steps_and_reports_it() -> void:
	_hurt()
	_install(_seed_where(false), 0)
	var runner := scene_runner("res://ui/screens/region_map.tscn")
	await runner.simulate_frames(3)
	var screen := runner.scene() as RegionMapScreen
	var rest := runner.find_child("RestEightHoursButton", true, false) as Button
	var dawn := runner.find_child("RestUntilDawnButton", true, false) as Button
	assert_bool(rest.visible and dawn.visible).is_true()
	assert_bool(rest.disabled and dawn.disabled).is_true()
	assert_str(rest.tooltip_text).is_equal(GameFlow.REST_ROAD_REFUSAL)
	screen._continue_journey()
	screen._on_journey_tick()
	assert_bool(rest.visible).is_true()
	assert_bool(rest.disabled).is_false()
	rest.pressed.emit()
	assert_int(_member.hp).is_equal(_member.max_hp)
	assert_bool(screen._journey_timer.is_stopped()).is_true()
	assert_str((runner.find_child("PhaseReadout", true, false) as Label).text).is_equal("AFTERNOON")
	assert_str((runner.find_child("TravelStatus", true, false) as Label).text).contains("INJURIES")
	assert_bool((runner.find_child("ContinueJourneyButton", true, false) as Button).visible).is_true()


func _assert_refused() -> void:
	var phases := WorldClock.phase_count
	var result: Dictionary = GameFlow.rest_on_road(RoadRest.EIGHT_HOURS)
	assert_str(result["event"]).is_equal("refused")
	assert_str(result["message"]).is_not_empty()
	assert_int(_member.hp).is_equal(3)
	assert_int(WorldClock.phase_count).is_equal(phases)


func _mount(path: String) -> void:
	_field_scene = (load(path) as PackedScene).instantiate() as Node2D
	add_child(_field_scene)


func _field() -> FieldMap:
	return Battle._current_field_map()


func _hurt() -> void:
	_member.hp = 3
	_member.breath = 1
	_member.injuries = {"leg": {"injury": "leg-lamed"}}


func _traveler() -> PartyMember:
	var member := PartyMember.new()
	member.id = GameState.PROTAGONIST_ID
	member.display_name = "Traveler"
	member.max_hp = 20
	member.hp = 20
	member.breath_max = 15
	member.breath = 15
	member.attributes = {"intuition": 6.0}
	return member


func _route() -> Dictionary:
	return WorldMapRegistry.route_between(&"dom", &"dorthkor_road")


func _install(seed: int, progress: int) -> void:
	var plan := TravelPlan.new()
	plan.origin_id = &"dom"
	plan.destination_id = &"dorthkor_road"
	plan.progress_step = progress
	plan.total_steps = 12
	plan.rng_seed = seed
	plan.encounter_schedule = [{
		"at_step": 9, "encounter_id": &"loam-boar", "resolved": false, "spoils_granted": false,
	}]
	GameFlow.travel_plan = plan
	GameState.travel_plan = plan.to_dict()


## A plan seed whose first rest is (or is not) ambushed and, when asked, whose slip succeeds.
func _seed_where(ambushed: bool, slips: bool = false) -> int:
	var chance := EncounterDirector.avoidance_chance(_route(), GameState.party)
	for seed: int in range(1, 10000):
		if (RoadRest.ambush_encounter(_route(), seed, 0) != &"") != ambushed:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		if not ambushed or (rng.randf_range(0.0, 100.0) < chance) == slips:
			return seed
	fail("no deterministic rest seed")
	return 0
