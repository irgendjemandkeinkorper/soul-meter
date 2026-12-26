extends GdUnitTestSuite

var _game_state_before: Dictionary = {}
var _world_clock_before: Dictionary = {}
var _reputation_before: Dictionary = {}
var _renown_before: Dictionary = {}
var _quests_before: Dictionary = {}
var _skill_check_before: Dictionary = {}
var _travel_plan_before: TravelPlan
var _target_scene_before := ""
var _target_spawn_before: StringName = &"default"
var _save_paths_before: Array[String] = []
var _test_save_paths: Array[String] = []
var _flow_was_active := false
## Journey ambushes now fight on the loaded field (F1); give Battle a real one.
var _field_scene: Node2D
var _save_runtime_before: Dictionary = {}
var _skip_breath_refill_before := false


func before_test() -> void:
	_game_state_before = GameState.to_dict()
	_field_scene = (load("res://world/test_room.tscn") as PackedScene).instantiate() as Node2D
	add_child(_field_scene)
	_world_clock_before = WorldClock.to_dict()
	_reputation_before = Reputation.to_dict()
	_renown_before = Renown.to_dict()
	_quests_before = QuestRegistry.to_dict()
	_skill_check_before = SkillCheck.to_dict()
	_travel_plan_before = GameFlow.travel_plan
	_target_scene_before = GameFlow._target_scene
	_target_spawn_before = GameFlow._target_spawn_id
	_save_paths_before = [SaveGame.save_path, SaveGame.temp_path, SaveGame.backup_path]
	var test_save_prefix := OS.get_temp_dir().path_join(
		"soul-meter-travel-flow-%s" % Time.get_ticks_usec()
	)
	SaveGame.save_path = test_save_prefix + ".save"
	SaveGame.temp_path = test_save_prefix + ".save.tmp"
	SaveGame.backup_path = test_save_prefix + ".save.bak"
	_test_save_paths = [SaveGame.save_path, SaveGame.temp_path, SaveGame.backup_path]
	_save_runtime_before = {
		"pending_player_position": SaveGame.pending_player_position,
		"has_pending_player_position": SaveGame.has_pending_player_position,
		"pending_spawn_id": SaveGame.pending_spawn_id,
		"pending_autosave_reason": SaveGame._pending_autosave_reason,
		"run_started_unix": SaveGame._run_started_unix,
		"elapsed_before_load": SaveGame._elapsed_before_load,
		"ng_plus": SaveGame.ng_plus.duplicate(true),
		"zhavar": SaveGame.zhavar.duplicate(true),
		"unit_roster": SaveGame.unit_roster.to_dict(),
	}
	_skip_breath_refill_before = GameFlow._skip_next_breath_refill
	_flow_was_active = bool(GameFlow.get_node("StateChart/Root/Playing/Active").get("active"))
	_remove_test_saves()
	GameFlow.travel_plan = null
	GameState.travel_plan = {}
	GameState.party = [_traveler()]
	get_tree().paused = false


func after_test() -> void:
	_restore_flow_after_battle_test()
	if is_instance_valid(_field_scene):
		_field_scene.free()
	_field_scene = null
	_clear_test_battle()
	_remove_test_saves()
	SaveGame.save_path = _save_paths_before[0]
	SaveGame.temp_path = _save_paths_before[1]
	SaveGame.backup_path = _save_paths_before[2]
	GameState.from_dict(_game_state_before)
	WorldClock.from_dict(_world_clock_before)
	Reputation.from_dict(_reputation_before)
	Renown.from_dict(_renown_before)
	QuestRegistry.from_dict(_quests_before)
	SkillCheck.from_dict(_skill_check_before)
	SaveGame.pending_player_position = _save_runtime_before["pending_player_position"]
	SaveGame.has_pending_player_position = _save_runtime_before["has_pending_player_position"]
	SaveGame.pending_spawn_id = _save_runtime_before["pending_spawn_id"]
	SaveGame._pending_autosave_reason = _save_runtime_before["pending_autosave_reason"]
	SaveGame._run_started_unix = _save_runtime_before["run_started_unix"]
	SaveGame._elapsed_before_load = _save_runtime_before["elapsed_before_load"]
	SaveGame.ng_plus = _save_runtime_before["ng_plus"].duplicate(true)
	SaveGame.zhavar = _save_runtime_before["zhavar"].duplicate(true)
	var roster_data: Dictionary = _save_runtime_before["unit_roster"]
	SaveGame.unit_roster = UnitRoster.from_dict(roster_data)
	GameFlow.travel_plan = _travel_plan_before
	GameFlow._target_scene = _target_scene_before
	GameFlow._target_spawn_id = _target_spawn_before
	GameFlow._skip_next_breath_refill = _skip_breath_refill_before
	get_tree().paused = false


func test_start_journey_builds_and_persists_plan_without_mutating_on_invalid_route() -> void:
	assert_bool(GameFlow.start_journey(&"dom", &"dorthkor_road")).is_true()
	var plan: TravelPlan = GameFlow.travel_plan
	assert_object(plan).is_not_null()
	assert_str(plan.origin_id).is_equal("dom")
	assert_str(plan.destination_id).is_equal("dorthkor_road")
	assert_int(plan.progress_step).is_zero()
	assert_int(plan.total_steps).is_equal(12)
	assert_int(int(plan.state)).is_equal(TravelPlan.State.EN_ROUTE)
	var route: Dictionary = WorldMapRegistry.route_between(&"dom", &"dorthkor_road")
	assert_array(plan.encounter_schedule).is_equal(
		EncounterDirector.build_schedule(route, plan.rng_seed)
	)
	assert_dict(GameState.travel_plan).is_equal(plan.to_dict())

	var before_invalid: Dictionary = plan.to_dict()
	assert_bool(GameFlow.start_journey(&"dom", &"missing-place")).is_false()
	assert_dict(GameFlow.travel_plan.to_dict()).is_equal(before_invalid)
	assert_dict(GameState.travel_plan).is_equal(before_invalid)


func test_loading_to_active_wiring_refills_party_breath_for_travel() -> void:
	GameState.party[0].breath_max = 15
	GameState.party[0].breath = 2

	GameFlow.get_node("StateChart/Root/Playing/Loading/ToActive").emit_signal("taken")

	assert_int(GameState.party[0].breath).is_equal(15)


func test_loading_a_save_preserves_spent_breath_after_active_transition() -> void:
	GameState.party[0].breath_max = 15
	GameState.party[0].breath = 6
	GameFlow._on_save_loaded()

	GameFlow.get_node("StateChart/Root/Playing/Loading/ToActive").emit_signal("taken")

	assert_int(GameState.party[0].breath).is_equal(6)
	GameState.party[0].breath = 2
	GameFlow.get_node("StateChart/Root/Playing/Loading/ToActive").emit_signal("taken")
	assert_int(GameState.party[0].breath).is_equal(15)


## FR-905: "autosave on scene transition". Only six location scenes asked for one.
func test_arriving_on_a_map_stages_an_autosave_and_a_load_does_not() -> void:
	GameFlow._target_scene = "res://world/test_room.tscn"
	SaveGame._pending_autosave_reason = ""
	GameFlow._skip_next_breath_refill = false
	GameFlow._waiting_for_level = true
	GameFlow.call("_complete_scene_load")
	assert_str(SaveGame._pending_autosave_reason).is_equal("arrived-test_room")

	SaveGame._pending_autosave_reason = ""
	GameFlow._on_save_loaded()
	GameFlow._waiting_for_level = true
	GameFlow.call("_complete_scene_load")
	assert_str(SaveGame._pending_autosave_reason).is_empty()
	GameFlow._skip_next_breath_refill = false


## A checkpoint staged on the way in names the save; arrival must not rename it.
func test_arrival_keeps_a_checkpoint_already_waiting() -> void:
	GameFlow._target_scene = "res://world/test_room.tscn"
	GameFlow._skip_next_breath_refill = false
	SaveGame._pending_autosave_reason = "party-formed"
	GameFlow._waiting_for_level = true
	GameFlow.call("_complete_scene_load")
	assert_str(SaveGame._pending_autosave_reason).is_equal("party-formed")


func test_advance_journey_stops_at_seeded_encounter_prompt() -> void:
	var plan := _prompt_plan(7421)
	plan.state = TravelPlan.State.EN_ROUTE
	_install_plan(plan)

	var result: Dictionary = GameFlow.advance_journey(2)
	assert_str(result["event"]).is_equal("encounter_prompt")
	assert_str(result["encounter_id"]).is_equal("loam-boar")
	var route: Dictionary = WorldMapRegistry.route_between(plan.origin_id, plan.destination_id)
	assert_float(float(result["avoidance_chance"])).is_equal_approx(
		EncounterDirector.avoidance_chance(route, GameState.party), 0.001
	)
	assert_int(plan.progress_step).is_equal(2)
	assert_int(int(plan.state)).is_equal(TravelPlan.State.AVOID_PROMPT)
	assert_dict(GameState.travel_plan).is_equal(plan.to_dict())


func test_multi_step_advance_clamps_at_the_first_unresolved_encounter_boundary() -> void:
	var plan := _prompt_plan(43)
	plan.state = TravelPlan.State.EN_ROUTE
	_install_plan(plan)

	var result: Dictionary = GameFlow.advance_journey(9)
	assert_str(result["event"]).is_equal("encounter_prompt")
	assert_int(plan.progress_step).is_equal(2)
	assert_int(int(plan.state)).is_equal(TravelPlan.State.AVOID_PROMPT)


func test_successful_avoidance_marks_slot_resolved() -> void:
	var chance := _avoidance_chance()
	var plan := _prompt_plan(_seed_for_avoidance(chance, true))
	plan.progress_step = 2
	_install_plan(plan)

	var result: Dictionary = GameFlow.resolve_encounter_prompt(true)
	assert_str(result["event"]).is_equal("avoided")
	assert_bool(bool(plan.encounter_schedule[0]["resolved"])).is_true()
	assert_int(int(plan.state)).is_equal(TravelPlan.State.EN_ROUTE)
	assert_dict(GameState.travel_plan).is_equal(plan.to_dict())


func test_encounter_prompt_fight_is_refused_when_the_field_cannot_host_combat() -> void:
	_field_scene.free()
	_field_scene = (
		(load("res://world/interiors/players_house.tscn") as PackedScene).instantiate() as Node2D
	)
	add_child(_field_scene)
	var plan := _prompt_plan(41)
	plan.progress_step = 2
	_install_plan(plan)

	var result: Dictionary = GameFlow.resolve_encounter_prompt(false)

	# FR-606 shape rides the result; the plan is untouched, so nothing is stranded IN_BATTLE.
	assert_str(result["event"]).is_equal("battle_refused")
	var refusal: Dictionary = result["refusal"]
	assert_str(String(refusal.get("blocked_by", &""))).is_equal("no_combat_zone")
	assert_int(int(plan.state)).is_equal(TravelPlan.State.AVOID_PROMPT)
	assert_dict(GameState.travel_plan).is_equal(plan.to_dict())


func test_failed_avoidance_starts_existing_battle_path() -> void:
	var chance := _avoidance_chance()
	var plan := _prompt_plan(_seed_for_avoidance(chance, false))
	plan.progress_step = 2
	_install_plan(plan)

	var result: Dictionary = GameFlow.resolve_encounter_prompt(true)
	assert_str(result["event"]).is_equal("battle_started")
	assert_str(Battle.encounter_id).is_equal("loam-boar")
	assert_bool(Battle.ended).is_false()
	assert_int(int(plan.state)).is_equal(TravelPlan.State.IN_BATTLE)


## Owner item 89 (a), 2026-12-21: a slip-past failed by 30 or more is an ambush. The verdict is
## kept on the slot and reaches the fight: the enemies act first and the log says so. A smaller
## failure, or Ear for Trouble anywhere in the party, starts the fight normally.
func test_a_badly_failed_slip_past_ambushes_and_ear_for_trouble_cancels_it() -> void:
	var listener := PartyMember.new()
	listener.id = "travel-flow-ear"
	listener.display_name = "Listener"
	listener.hp = 20
	listener.max_hp = 20
	listener.class_id = "mirrorblade"
	listener.perk_ids = PackedStringArray([GeneralPerks.EAR_FOR_TROUBLE])
	var cases: Array[Dictionary] = [
		{"margin": "ambush", "ear": false, "expect": true},
		{"margin": "near_miss", "ear": false, "expect": false},
		{"margin": "ambush", "ear": true, "expect": false},
	]
	for case: Dictionary in cases:
		_clear_test_battle()
		var party: Array[PartyMember] = [_traveler()]
		if bool(case["ear"]):
			party.append(listener)
		GameState.party = party
		var chance := _avoidance_chance()
		var plan := _prompt_plan(_seed_for_margin(chance, str(case["margin"]) == "ambush"))
		plan.progress_step = 2
		_install_plan(plan)
		var label := "%s, Ear for Trouble %s" % [case["margin"], case["ear"]]

		var result: Dictionary = GameFlow.resolve_encounter_prompt(true)
		assert_str(result["event"]).override_failure_message(label).is_equal("battle_started")
		assert_bool(bool(result["caught_unaware"])).override_failure_message(label).is_equal(case["expect"])
		var saved_slot: Dictionary = (GameState.travel_plan["encounter_schedule"] as Array)[0]
		assert_bool(bool(saved_slot.get("caught_unaware", false))).override_failure_message(label).is_equal(case["expect"])
		var first_turn := ""
		var ambush_logged := false
		for event: CombatEvent in Battle._combat_history:
			if first_turn.is_empty() and event.type in [&"turn_started", &"enemy_turn_started"]:
				first_turn = String(event.type)
			if event.type == &"ambush":
				ambush_logged = str(event.data.get("message", "")) == CombatController.AMBUSH_LINE
		assert_bool(ambush_logged).override_failure_message(label).is_equal(case["expect"])
		if bool(case["expect"]):
			assert_str(first_turn).override_failure_message(label).is_equal("enemy_turn_started")
		Battle.controller.force_finish(CombatController.ResultState.VICTORY, &"slain")
		await get_tree().process_frame
		assert_bool(Battle._caught_unaware).is_false()


## An ambush can down a hurt party before anyone in it acts. That is a lost fight, and the map says
## so: it is not "no fight could form". The prompt stands, as after any lost journey fight.
func test_an_ambush_that_downs_the_party_before_it_acts_is_a_lost_fight() -> void:
	var traveler: PartyMember = GameState.party[0]
	traveler.attributes = {}
	traveler.skill_percentages = {}
	traveler.hp = 1
	var plan := _prompt_plan(_seed_for_margin(_avoidance_chance(), true))
	plan.progress_step = 2
	_install_plan(plan)
	var results: Array[BattleResult] = []
	var record := func(result: BattleResult) -> void: results.append(result)
	Battle.battle_ended.connect(record)

	var answer: Dictionary = GameFlow.resolve_encounter_prompt(true)

	Battle.battle_ended.disconnect(record)
	assert_int(results.size()).is_equal(1)
	assert_int(int(results[0].state)).is_equal(BattleResult.State.DEFEAT)
	assert_str(String(answer.get("event", ""))).is_equal("battle_ended")
	assert_str(str(answer.get("message", ""))).is_equal(results[0].message)
	assert_int(int(GameFlow.travel_plan.state)).is_equal(TravelPlan.State.AVOID_PROMPT)
	assert_bool(Battle.session_active).is_false()
	assert_int(traveler.hp).is_greater(0)


func test_cancel_journey_returns_to_origin_and_clears_persistence() -> void:
	var plan := _prompt_plan(11)
	plan.state = TravelPlan.State.EN_ROUTE
	_install_plan(plan)

	GameFlow.cancel_journey()
	assert_object(GameFlow.travel_plan).is_null()
	assert_dict(GameState.travel_plan).is_empty()
	assert_str(GameFlow._target_scene).is_equal(GameFlow.TOWN_SCENE)


func test_arrival_advances_exact_route_phase_cost_and_uses_travel_path() -> void:
	var plan := _prompt_plan(19)
	plan.state = TravelPlan.State.EN_ROUTE
	plan.total_steps = 1
	plan.encounter_schedule.clear()
	_install_plan(plan)
	var initial_phase_index := WorldClock.PHASES.find(WorldClock.phase())

	var result: Dictionary = GameFlow.advance_journey()
	assert_str(result["event"]).is_equal("arrived")
	assert_int(int(plan.state)).is_equal(TravelPlan.State.ARRIVED)
	assert_int(plan.elapsed_phases).is_equal(3)
	assert_str(WorldClock.phase()).is_equal(
		WorldClock.PHASES[(initial_phase_index + 3) % WorldClock.PHASES.size()]
	)
	assert_str(GameFlow._target_scene).is_equal(GameFlow.DORTHKOR_SCENE)


## Owner item 64 (b), 2026-12-11: a journey ambush never reads or writes the field's flags. Won
## while the placed group still stands, it leaves that group's defeated flag unset; won after the
## group was cleared, it still pays its kill XP.
func test_a_won_ambush_pays_xp_and_leaves_the_field_flags_alone() -> void:
	var defeated_flag := EncounterCatalog.defeated_flag(&"loam-boar")
	assert_str(defeated_flag).is_not_empty()
	for cleared: bool in [false, true]:
		GameState.set_flag(defeated_flag, cleared)
		var plan := _prompt_plan(_seed_for_avoidance(_avoidance_chance(), false))
		plan.progress_step = 2
		_install_plan(plan)
		var opened: Dictionary = GameFlow.resolve_encounter_prompt(true)
		assert_str(opened["event"]).is_equal("battle_started")
		assert_str(Battle.encounter_id).is_equal("loam-boar")

		Battle.controller.force_finish(CombatController.ResultState.VICTORY, &"slain")
		await get_tree().process_frame

		assert_int(Battle.last_result.state).is_equal(BattleResult.State.VICTORY)
		assert_int(Battle.last_result.xp_awarded).override_failure_message(
			"an ambush pays its kill XP (field group cleared: %s)" % cleared
		).is_greater(0)
		assert_bool(GameState.flag_is_true(defeated_flag)).override_failure_message(
			"an ambush must not touch the field's defeated flag"
		).is_equal(cleared)
		assert_bool(Battle._ambush).is_false()


func test_battle_victory_grants_spoils_exactly_once_across_duplicate_events_and_reload() -> void:
	var plan := _prompt_plan(23)
	plan.progress_step = 2
	plan.state = TravelPlan.State.IN_BATTLE
	_install_plan(plan)
	var expected_spoils: Array[Dictionary] = SpoilsTable.roll(&"loam-boar", plan.rng_seed, 0)
	var victory := BattleResult.new()
	victory.state = BattleResult.State.VICTORY

	Battle.battle_ended.emit(victory)
	assert_bool(bool(plan.encounter_schedule[0]["resolved"])).is_true()
	assert_bool(bool(plan.encounter_schedule[0]["spoils_granted"])).is_true()
	assert_int(int(plan.state)).is_equal(TravelPlan.State.EN_ROUTE)
	assert_dict(GameState.travel_plan).is_equal(plan.to_dict())
	assert_array(victory.spoils).is_equal(expected_spoils)

	Battle.battle_ended.emit(victory)
	assert_array(victory.spoils).is_equal(expected_spoils)
	assert_bool(SaveGame.save()).is_true()

	GameState.travel_plan = {}
	GameFlow.travel_plan = null
	assert_bool(SaveGame.load_save()).is_true()
	var restored: TravelPlan = GameFlow.travel_plan
	assert_bool(bool(restored.encounter_schedule[0]["spoils_granted"])).is_true()

	Battle.battle_ended.emit(victory)
	assert_array(victory.spoils).is_equal(expected_spoils)


func test_non_victory_battle_signal_returns_to_the_unresolved_prompt() -> void:
	for outcome: int in [BattleResult.State.DEFEAT, BattleResult.State.FLED]:
		var plan := _prompt_plan(29)
		plan.progress_step = 2
		plan.state = TravelPlan.State.IN_BATTLE
		_install_plan(plan)
		var result := BattleResult.new()
		result.state = outcome

		Battle.battle_ended.emit(result)
		assert_bool(bool(plan.encounter_schedule[0]["resolved"])).is_false()
		assert_int(int(plan.state)).is_equal(TravelPlan.State.AVOID_PROMPT)
		assert_dict(GameState.travel_plan).is_equal(plan.to_dict())


func test_new_game_clears_a_persisted_journey_before_load_requested() -> void:
	_install_plan(_prompt_plan(31))

	SaveGame.new_game()

	assert_dict(GameState.travel_plan).is_empty()
	assert_object(GameFlow.travel_plan).is_null()


func test_mid_journey_save_reload_preserves_plan_and_avoidance_stream() -> void:
	var chance := _avoidance_chance()
	var plan := _prompt_plan(_seed_for_avoidance(chance, true))
	plan.progress_step = 2
	_install_plan(plan)
	var expected_plan: Dictionary = plan.to_dict()
	assert_bool(SaveGame.load_requested.is_connected(GameFlow._on_load_requested)).is_true()
	assert_bool(SaveGame.save()).is_true()

	var first_result: Dictionary = GameFlow.resolve_encounter_prompt(true)
	GameState.travel_plan = {}
	GameFlow.travel_plan = null
	assert_bool(SaveGame.load_save()).is_true()
	var restored: TravelPlan = GameFlow.travel_plan
	assert_dict(restored.to_dict()).is_equal(expected_plan)
	var second_result: Dictionary = GameFlow.resolve_encounter_prompt(true)

	assert_str(second_result["event"]).is_equal(str(first_result["event"]))
	assert_int(restored.rng_seed).is_equal(plan.rng_seed)
	assert_bool(bool(restored.encounter_schedule[0]["resolved"])).is_equal(
		bool(plan.encounter_schedule[0]["resolved"])
	)


func test_in_battle_save_reloads_to_a_resumable_avoid_prompt() -> void:
	var plan := _prompt_plan(37)
	plan.progress_step = 2
	plan.state = TravelPlan.State.IN_BATTLE
	_install_plan(plan)
	assert_bool(SaveGame.save()).is_true()

	GameState.travel_plan = {}
	GameFlow.travel_plan = null
	assert_bool(SaveGame.load_save()).is_true()

	var restored: TravelPlan = GameFlow.travel_plan
	assert_int(int(restored.state)).is_equal(TravelPlan.State.AVOID_PROMPT)
	var result: Dictionary = GameFlow.resolve_encounter_prompt(false)
	assert_str(result["event"]).is_equal("battle_started")
	assert_int(int(restored.state)).is_equal(TravelPlan.State.IN_BATTLE)


func test_v9_journey_save_load_migrates_ids_and_resumes_the_same_encounter() -> void:
	var chance: float = _avoidance_chance()
	var plan: TravelPlan = _prompt_plan(_seed_for_avoidance(chance, true))
	plan.progress_step = 2
	_install_plan(plan)
	var payload: Dictionary = SaveGame._build_payload()
	payload["schema_version"] = 9
	payload["game_state"]["travel_plan"]["destination_id"] = "dorthkor-road"
	payload["game_state"]["flags"]["world_location_discovered:dorthkor-road"] = true
	var file: FileAccess = FileAccess.open(SaveGame.save_path, FileAccess.WRITE)
	file.store_var(payload)
	file.close()
	GameState.travel_plan = {}
	GameFlow.travel_plan = null
	assert_bool(SaveGame.load_save()).is_true()
	assert_dict(GameFlow.travel_plan.to_dict()).is_equal(plan.to_dict())
	assert_bool(GameState.is_world_location_discovered(&"dorthkor_road")).is_true()
	assert_bool(GameState.flags.has("world_location_discovered:dorthkor-road")).is_false()
	var result: Dictionary = GameFlow.resolve_encounter_prompt(true)
	assert_str(result["event"]).is_equal("avoided")
	assert_bool(bool(GameFlow.travel_plan.encounter_schedule[0]["resolved"])).is_true()


func test_prompt_state_with_no_reached_slot_reloads_to_en_route() -> void:
	var plan := _prompt_plan(41)
	plan.progress_step = 0
	plan.encounter_schedule[0]["at_step"] = 5
	plan.state = TravelPlan.State.AVOID_PROMPT
	_install_plan(plan)
	assert_bool(SaveGame.save()).is_true()

	GameState.travel_plan = {}
	GameFlow.travel_plan = null
	assert_bool(SaveGame.load_save()).is_true()

	assert_int(int(GameFlow.travel_plan.state)).is_equal(TravelPlan.State.EN_ROUTE)


func test_out_of_bounds_slot_is_clamped_on_reload_and_blocks_arrival() -> void:
	var plan := _prompt_plan(47)
	plan.state = TravelPlan.State.EN_ROUTE
	plan.total_steps = 4
	plan.encounter_schedule[0]["at_step"] = 99
	_install_plan(plan)
	assert_bool(SaveGame.save()).is_true()

	GameState.travel_plan = {}
	GameFlow.travel_plan = null
	assert_bool(SaveGame.load_save()).is_true()

	var restored: TravelPlan = GameFlow.travel_plan
	assert_int(int(restored.encounter_schedule[0]["at_step"])).is_equal(4)
	var result: Dictionary = GameFlow.advance_journey(99)
	assert_str(result["event"]).is_equal("encounter_prompt")


func test_finished_journey_states_reload_to_no_plan() -> void:
	for finished: int in [TravelPlan.State.ARRIVED, TravelPlan.State.CANCELLED]:
		var plan := _prompt_plan(53)
		plan.state = finished as TravelPlan.State
		_install_plan(plan)
		assert_bool(SaveGame.save()).is_true()

		GameFlow.travel_plan = null
		assert_bool(SaveGame.load_save()).is_true()

		assert_object(GameFlow.travel_plan).is_null()
		assert_dict(GameState.travel_plan).is_empty()


func test_cancel_journey_from_the_avoid_prompt_clears_the_plan() -> void:
	var plan := _prompt_plan(59)
	plan.progress_step = 2
	_install_plan(plan)

	GameFlow.cancel_journey()

	assert_object(GameFlow.travel_plan).is_null()
	assert_dict(GameState.travel_plan).is_empty()
	assert_str(GameFlow._target_scene).is_equal(GameFlow.TOWN_SCENE)


func _traveler() -> PartyMember:
	var member := PartyMember.new()
	member.id = "travel-flow-test"
	member.display_name = "Traveler"
	member.hp = 20
	member.max_hp = 20
	member.attributes = {"anchor": 8.0}
	member.skill_percentages = {"wayfinding": 20.0}
	member.skill_tiers = {"wayfinding": "untrained"}
	return member


func _prompt_plan(seed: int) -> TravelPlan:
	var plan := TravelPlan.new()
	plan.origin_id = &"dom"
	plan.destination_id = &"dorthkor_road"
	plan.progress_step = 0
	plan.total_steps = 12
	plan.rng_seed = seed
	plan.state = TravelPlan.State.AVOID_PROMPT
	plan.encounter_schedule = [{
		"at_step": 2,
		"encounter_id": &"loam-boar",
		"resolved": false,
		"spoils_granted": false,
	}]
	return plan


func _install_plan(plan: TravelPlan) -> void:
	GameFlow.travel_plan = plan
	GameState.travel_plan = plan.to_dict()


func _assert_spoil_counts(spoils: Array[Dictionary], counts_before: Dictionary) -> void:
	for spoil: Dictionary in spoils:
		var item_id := String(spoil["item_id"])
		assert_int(GameState.item_count(item_id)).is_equal(
			int(counts_before[item_id]) + int(spoil["quantity"])
		)


func _avoidance_chance() -> float:
	var route: Dictionary = WorldMapRegistry.route_between(&"dom", &"dorthkor_road")
	return EncounterDirector.avoidance_chance(route, GameState.party)


func _seed_for_avoidance(chance: float, succeeds: bool) -> int:
	for seed: int in range(1, 10000):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		if (rng.randf_range(0.0, 100.0) < chance) == succeeds:
			return seed
	fail("Could not find deterministic avoidance seed")
	return 0


## A seed whose slot-0 roll fails the check: by AMBUSH_MARGIN or more, or by less.
func _seed_for_margin(chance: float, ambush: bool) -> int:
	for seed: int in range(1, 10000):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var roll := rng.randf_range(0.0, 100.0)
		if roll >= chance and EncounterDirector.ambush_margin_reached(roll, chance) == ambush:
			return seed
	fail("Could not find a deterministic slip-past seed")
	return 0


func _restore_flow_after_battle_test() -> void:
	if not _flow_was_active:
		return
	for event: StringName in [
		&"level_ready",
		&"deployment_next",
		&"deployment_next",
		&"deployment_next",
		&"accept_slate",
		&"battle_end",
	]:
		GameFlow.send_event(event)


func _clear_test_battle() -> void:
	if Battle.encounter_id.is_empty():
		return
	Battle.allies.clear()
	Battle.enemies.clear()
	Battle._definition.clear()
	Battle._combat_history.clear()
	Battle.controller = null
	Battle.encounter_id = &""
	Battle.last_result = null
	Battle.ended = true


func _remove_test_saves() -> void:
	for path: String in _test_save_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## A walk-over exit travels from body_entered; the old map's bodies cannot leave inside it.
func test_a_load_begun_in_a_physics_callback_waits_for_the_step_to_end() -> void:
	var path := "res://ui/components/reward_reveal.tscn"
	var cached := load(path) as PackedScene  # held, so load_scene takes its cached branch
	var before := [
		GameFlow._target_scene, GameFlow._waiting_for_level, GameFlow._loading_fallback_scene,
		SceneLoader._scene_path, SceneLoader.debug_enabled,
	]
	var listened := SceneLoader.scene_loaded.is_connected(GameFlow._on_scene_loaded)
	if listened:
		SceneLoader.scene_loaded.disconnect(GameFlow._on_scene_loaded)
	SceneLoader.debug_enabled = true  # the loader records the request and swaps nothing
	SceneLoader._scene_path = ""
	GameFlow._target_scene = path
	await get_tree().physics_frame
	GameFlow._on_loading_entered()
	var requested_inside_step: String = SceneLoader._scene_path
	GameFlow._waiting_for_level = false  # debug_enabled reports a failed load; don't poll it
	await get_tree().process_frame
	await get_tree().process_frame
	var requested_after: String = SceneLoader._scene_path
	if listened:
		SceneLoader.scene_loaded.connect(GameFlow._on_scene_loaded)
	GameFlow._target_scene = before[0]
	GameFlow._waiting_for_level = before[1]
	GameFlow._loading_fallback_scene = before[2]
	SceneLoader._scene_path = before[3]
	SceneLoader.debug_enabled = before[4]
	assert_object(cached).is_not_null()
	assert_str(requested_inside_step).override_failure_message(
		"the old map was removed inside a physics callback"
	).is_empty()
	assert_str(requested_after).is_equal(path)
