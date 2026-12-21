extends GdUnitTestSuite
## Deterministic first-chapter journey fixtures.
##
## These tests intentionally exercise the durable state seams rather than
## simulating pixels. Private battle finishing is used only to set up defeat,
## which is documented by the retry fixture below.

const BattleScript := preload("res://globals/battle.gd")
const COUNCIL_CHAMBER_PATH := "res://world/interiors/council_chamber.tscn"
const COUNCIL_ELDER_DIALOGUE_PATH := "res://dialogue/council_elder.dialogue"
const MARSHAL_DIALOGUE_PATH := "res://dialogue/marshal_coiljaw.dialogue"
const IRIS_DIALOGUE_PATH := "res://dialogue/iris_illepah.dialogue"
const SELLA_DIALOGUE_PATH := "res://dialogue/sella_varn.dialogue"
const WILDS_ROOM_SCENE := "res://world/test_room.tscn"
const ZHAVAR_TELEGRAPH_SCENE := "res://actors/zhavar_telegraph/zhavar_telegraph.tscn"
const ZHAVAR_TOLL_SCENE := "res://actors/zhavar_toll/zhavar_toll.tscn"
const SERAI_LUN_DIALOGUE_PATH := "res://dialogue/companions/serai_lun.dialogue"
const WYNETH_DIALOGUE_PATH := "res://dialogue/companions/wyneth_hallow_tide.dialogue"
const GRUMBRAND_DIALOGUE_PATH := "res://dialogue/companions/old_grumbrand.dialogue"
const RESSA_DIALOGUE_PATH := "res://dialogue/companions/ressa_quickfingers.dialogue"
const KORRATH_DIALOGUE_PATH := "res://dialogue/companions/korrath_ninefold.dialogue"
const MAURA_DIALOGUE_PATH := "res://dialogue/companions/maura_greyfen.dialogue"
const UNANSWERED_ROAR_DIALOGUE_PATH := "res://dialogue/main/unanswered_roar.dialogue"
const PLACEMENTS_PATH := "res://data/generated/dom_npc_placements.json"

## Wave R: catalog boards are 7x5+ now and deploy melee at range. This journey
## exercises durable state seams (quest chains, flags, reputation), not grid
## tactics (test_battlefield_authoring.gd and the Wave P suites cover those),
## so its encounters are pinned to the FR-105 zones hatch the same way
## test_combat_speech.gd pins its injected definition.
const ZONE_PINNED_ENCOUNTERS: Array[StringName] = [
	EncounterIds.BOG_WIGHT,
	EncounterIds.DORTHKOR_VANGUARD,
	EncounterIds.DORTHKOR_MUSTER,
]

var original_game_state: Dictionary
var original_reputation: Dictionary
var original_renown: Dictionary
var original_quests: Dictionary
var original_autosave_reason: String
var original_save_runtime: Dictionary
var original_flow_target_scene: String
var original_flow_target_spawn: StringName
var original_travel_plan: TravelPlan


func before_test() -> void:
	UIManager.close_all()
	get_tree().paused = false
	original_game_state = GameState.to_dict().duplicate(true)
	original_reputation = Reputation.to_dict().duplicate(true)
	original_renown = Renown.to_dict().duplicate(true)
	original_quests = QuestRegistry.to_dict().duplicate(true)
	original_autosave_reason = SaveGame._pending_autosave_reason
	original_save_runtime = {
		"pending_player_position": SaveGame.pending_player_position,
		"has_pending_player_position": SaveGame.has_pending_player_position,
		"pending_spawn_id": SaveGame.pending_spawn_id,
		"run_started_unix": SaveGame._run_started_unix,
		"elapsed_before_load": SaveGame._elapsed_before_load,
		"ng_plus": SaveGame.ng_plus.duplicate(true),
		"zhavar": SaveGame.zhavar.duplicate(true),
	}
	original_flow_target_scene = GameFlow._target_scene
	original_flow_target_spawn = GameFlow._target_spawn_id
	original_travel_plan = GameFlow.travel_plan
	for encounter_id: StringName in ZONE_PINNED_ENCOUNTERS:
		EncounterCatalog.definition(encounter_id)
		EncounterCatalog._definitions[String(encounter_id)]["battlefield"] = "zones"
	_reset_fixture()


func after_test() -> void:
	for encounter_id: StringName in ZONE_PINNED_ENCOUNTERS:
		EncounterCatalog._definitions[String(encounter_id)].erase("battlefield")
	UIManager.close_all()
	get_tree().paused = false
	GameState.from_dict(original_game_state)
	Reputation.from_dict(original_reputation)
	Renown.from_dict(original_renown)
	QuestRegistry.reset()
	QuestRegistry.from_dict(original_quests)
	SaveGame._pending_autosave_reason = original_autosave_reason
	SaveGame.pending_player_position = original_save_runtime["pending_player_position"]
	SaveGame.has_pending_player_position = original_save_runtime["has_pending_player_position"]
	SaveGame.pending_spawn_id = original_save_runtime["pending_spawn_id"]
	SaveGame._run_started_unix = original_save_runtime["run_started_unix"]
	SaveGame._elapsed_before_load = original_save_runtime["elapsed_before_load"]
	SaveGame.ng_plus = original_save_runtime["ng_plus"]
	SaveGame.zhavar = original_save_runtime["zhavar"]
	GameFlow._target_scene = original_flow_target_scene
	GameFlow._target_spawn_id = original_flow_target_spawn
	GameFlow.travel_plan = original_travel_plan
	# Granting quest rewards queues a full-screen reward reveal on UIManager; drop it so it
	# cannot swallow a later suite's focus or clicks.
	UIManager.reset_reward_reveals()


func test_opening_arc_reaches_the_elder_and_starts_the_driving_journey() -> void:
	GameState.set_soul_meter_with_cause(37.0, "test:previous_run")
	SaveGame.new_game()
	assert_array(GameState.soul_log_entries()).is_empty()
	GameFlow._on_intro_narration_entered()
	var intro := UIManager._stack.back() as IntroNarrationScreen
	assert_object(intro).is_not_null()
	intro._complete()
	GameFlow._on_intro_narration_exited()
	assert_str(GameFlow._target_scene).is_equal(GameFlow.TRIAL_SCENE)

	var trial: Node = auto_free((load(GameFlow.TRIAL_SCENE) as PackedScene).instantiate())
	add_child(trial)
	var trial_dialogue := load("res://dialogue/lower_trial_hall.dialogue") as DialogueResource
	await _choose_response(trial_dialogue, "trial_keeper", "Fight me")
	await get_tree().process_frame
	assert_str(Battle.encounter_id).is_equal("trial-keeper")
	Battle._finish(BattleResult.State.VICTORY, &"slain")
	assert_bool(GameState.flag_is_true("tutorial_gauntlet_complete")).is_true()
	_assert_trial_exit_travels_to_dom(trial)
	remove_child(trial)

	var town: Node = auto_free((load(GameFlow.TOWN_SCENE) as PackedScene).instantiate())
	add_child(town)
	await get_tree().process_frame
	assert_bool(GameState.flag_is_true("chapter_council_nudge_shown")).is_true()
	var notices := town.get_node("FieldHUD/ConsequenceNotices") as ConsequenceNotices
	assert_array(notices.visible_notice_texts()).contains([
		"THE COUNCIL AWAITS IN THE COUNCIL CHAMBER."
	])
	remove_child(town)

	var chamber: Node = auto_free((load(COUNCIL_CHAMBER_PATH) as PackedScene).instantiate())
	add_child(chamber)
	await get_tree().process_frame
	var elder := chamber.find_child("ThemkaGaath", true, false) as NPC
	assert_object(elder).is_not_null()
	assert_str(elder.npc_name).is_equal("Themka Gaath")
	var elder_row: Dictionary = NpcRoster.get_npc("themka-gaath")
	var portrait: Dictionary = elder_row.get("portrait", {}) as Dictionary
	assert_str(str(portrait.get("id", ""))).is_not_empty()
	assert_str(str(portrait.get("kind", ""))).is_not_empty()
	var route: Dictionary = QuestRegistry.dialogue_route_for_actor(
		"themka-gaath", elder.dialogue_path, elder.dialogue_start
	)
	var elder_dialogue: DialogueResource = route.get("resource") as DialogueResource
	assert_object(elder_dialogue).is_not_null()
	# Owner item 48(b): without a company Gaath sends the player to the Four Arms first.
	assert_bool(GameState.has_selected_companions()).is_false()
	await _choose_response(elder_dialogue, "start", "carry the Council's charge")
	assert_bool(QuestRegistry.is_active(QuestRegistry.DORTHKOR_ROAD)).is_false()
	var candidates := GameState.recruitable_candidates()
	GameState.set_companions([candidates[0], candidates[1]])
	await _choose_response(elder_dialogue, "start", "carry the Council's charge")
	assert_bool(QuestRegistry.is_active(QuestRegistry.DORTHKOR_ROAD)).is_true()
	assert_str(QuestRegistry.DORTHKOR_ROAD.quest_giver).is_equal("Themka Gaath")
	assert_bool(GameFlow.start_journey(&"dom", &"dorthkor_road")).is_true()
	assert_str(GameFlow.travel_plan.destination_id).is_equal("dorthkor_road")
	remove_child(chamber)


## The ratified alternative arcs: the entrance speech-skip and the keeper TALK
## route must each complete the gauntlet AND leave the REAL TravelExit both
## unlocked and resolved to Dom — `_is_unlocked()` alone passed while a broken
## id-only resolution left `_location` null and softlocked the arc.
func test_speech_skip_and_keeper_talk_arcs_open_the_real_exit_to_dom() -> void:
	var member := GameState.protagonist()
	assert_object(member).is_not_null()
	member.skill_tiers["undertone"] = "untrained"
	member.skill_percentages["undertone"] = 95.0
	member.skill_tiers["sway"] = "untrained"
	member.skill_percentages["sway"] = 95.0
	var trial_dialogue := load("res://dialogue/lower_trial_hall.dialogue") as DialogueResource

	SkillCheck.random_number_generator.seed = _winning_percentile_seed()
	await _choose_response(trial_dialogue, "trial_aide", "Read the trial's intent")
	assert_bool(GameState.flag_is_true("tutorial_gauntlet_complete")).is_true()
	var skip_hall: Node = auto_free((load(GameFlow.TRIAL_SCENE) as PackedScene).instantiate())
	add_child(skip_hall)
	_assert_trial_exit_travels_to_dom(skip_hall)
	remove_child(skip_hall)

	GameState.set_flag("tutorial_gauntlet_complete", false)
	SkillCheck.random_number_generator.seed = _winning_percentile_seed()
	await _choose_response(trial_dialogue, "trial_keeper", "No blood is needed")
	assert_bool(GameState.flag_is_true("tutorial_gauntlet_complete")).is_true()
	var talk_hall: Node = auto_free((load(GameFlow.TRIAL_SCENE) as PackedScene).instantiate())
	add_child(talk_hall)
	_assert_trial_exit_travels_to_dom(talk_hall)
	remove_child(talk_hall)


func _assert_trial_exit_travels_to_dom(hall: Node) -> void:
	var exit := hall.get_node("ExitToDom") as TravelExit
	assert_object(exit).is_not_null()
	assert_bool(exit._is_unlocked()).is_true()
	assert_object(exit._location).is_not_null()
	assert_str(exit._location.scene_path).is_equal(GameFlow.TOWN_SCENE)
	assert_str(String(exit._location.resolve_spawn(exit.spawn_id))).is_not_empty()


func test_council_elder_checked_route_also_offers_the_driving_quest() -> void:
	var member := GameState.protagonist()
	assert_object(member).is_not_null()
	for attribute: String in member.attributes:
		member.attributes[attribute] = 0
	member.skill_tiers["undertone"] = "untrained"
	member.skill_percentages["undertone"] = 95.0
	SkillCheck.random_number_generator.seed = _winning_percentile_seed()
	var candidates := GameState.recruitable_candidates()
	GameState.set_companions([candidates[0], candidates[1]])
	var resource := load(COUNCIL_ELDER_DIALOGUE_PATH) as DialogueResource

	await _choose_response(resource, "start", "Ask what truth matters")

	assert_bool(QuestRegistry.is_active(QuestRegistry.DORTHKOR_ROAD)).is_true()
	assert_bool(GameState.flag_is_true("chapter_council_charge_understood")).is_true()


func test_boot_recruit_commission_side_thread_encounters_and_ruling_reach_ledger() -> void:
	SaveGame.new_game()
	# This journey exercises the base COMPLETE -> FREE_ROAM path, which is
	# still reachable with extended content off (e.g. --no-extended-content);
	# the extended-content-on path is covered separately in
	# test_chapter_one_progress.gd's test_extended_content_flag_continues_into_the_deep_trial.
	GameState.set_flag("prototype_extended_content", false)
	assert_str(ProjectSettings.get_setting("application/run/main_scene")).is_equal(
		"res://ui/screens/main_menu.tscn"
	)
	assert_str(GameFlow._target_scene).is_equal(GameFlow.TOWN_SCENE)
	assert_int(ChapterOneProgress.current_stage()).is_equal(ChapterOneProgress.Stage.RECRUIT)

	var runner := scene_runner(GameFlow.TOWN_SCENE)
	await runner.simulate_frames(8)
	await _assert_objective_surfaces(runner)
	await _recruit_at_tavern(runner)
	assert_int(ChapterOneProgress.current_stage()).is_equal(ChapterOneProgress.Stage.REPORT)
	await _assert_objective_surfaces(runner)

	var marshal := load(MARSHAL_DIALOGUE_PATH) as DialogueResource
	await _choose_response(marshal, "start", "Give me the road commission.")
	assert_bool(QuestRegistry.is_active(QuestRegistry.DORTHKOR_ROAD)).is_true()
	assert_bool(GameState.get_flag("chapter_dorthkor_commissioned")).is_true()
	assert_int(ChapterOneProgress.current_stage()).is_equal(ChapterOneProgress.Stage.SECURE_ROAD)
	await _assert_objective_surfaces(runner)

	# Carry one authored town thread through the main endpoint: its objective is
	# visible while active, and its authored outcome is read back by the ledger.
	var side_quest := QuestRegistry.DISHONEST_CASKS
	var giver := NpcRoster.get_npc(side_quest.giver_actor_id)
	var giver_dialogue: Dictionary = giver["dialogue"]
	var route: Dictionary = QuestRegistry.dialogue_route_for_actor(
		side_quest.giver_actor_id, str(giver_dialogue["path"]), str(giver_dialogue["title"])
	)
	var side_resource: DialogueResource = route.get("resource") as DialogueResource
	await _choose_first_allowed_response(side_resource, str(route["title"]))
	assert_bool(QuestRegistry.is_active(side_quest)).is_true()
	await _assert_side_objective_visible(runner, side_quest)
	for required_flag: String in side_quest.required_flags:
		GameState.set_flag(required_flag, true)
	assert_bool(
		QuestRegistry.resolve_side_quest(side_quest, side_quest.outcome_ids[0])
	).is_true()

	GameState.set_flag("chapter_dorthkor_reached", true)
	await _assert_objective_surfaces(runner)
	_resolve_vanguard()
	await _assert_objective_surfaces(runner)
	_resolve_muster(&"slain")
	_assert_return_stage()
	await _assert_objective_surfaces(runner)

	await _choose_response(marshal, "start", "I destroyed the Bloodbellow")
	assert_bool(GameState.get_flag("reported_bloodbellow")).is_true()
	await _choose_response(marshal, "start", "Split the Companies")
	assert_bool(QuestRegistry.is_done(QuestRegistry.DORTHKOR_ROAD)).is_true()
	assert_str(GameState.get_flag("chapter_one_resolution")).is_equal("hold-both")
	assert_int(ChapterOneProgress.current_stage()).is_equal(ChapterOneProgress.Stage.COMPLETE)
	await _assert_objective_surfaces(runner)

	GameFlow._on_chapter_complete_entered()
	await runner.simulate_frames(2)
	assert_bool(UIManager.is_open()).is_true()
	var ledger_screen: Control = UIManager._stack.back()
	assert_str(ledger_screen.scene_file_path).is_equal(
		"res://ui/screens/chapter_complete.tscn"
	)
	var side_ledger := ledger_screen.find_child("SideQuestLedger", true, false) as Label
	assert_object(side_ledger).is_not_null()
	assert_str(side_ledger.text).contains(side_quest.quest_name.to_upper())
	assert_str(side_ledger.text).contains(QuestRegistry.side_quest_readback(side_quest))
	GameFlow._on_chapter_complete_exited()

	# The endpoint's continue action is the only transition from completion to
	# free roam; exercise the durable fact even though the screen is now closed.
	GameState.set_flag("chapter_one_free_roam", true)
	assert_int(ChapterOneProgress.current_stage()).is_equal(ChapterOneProgress.Stage.FREE_ROAM)


func test_every_registered_quest_has_a_playable_dialogue_starter() -> void:
	var reached := {}
	var placements: Dictionary = _json(PLACEMENTS_PATH)["placements"]
	for side_quest: DomSideQuest in QuestRegistry.DOM_SIDE_QUESTS:
		_reset_fixture()
		var giver := NpcRoster.get_npc(side_quest.giver_actor_id)
		assert_bool(giver.is_empty()).is_false()
		assert_bool(placements.has(side_quest.giver_actor_id)).is_true()
		var placement: Dictionary = placements[side_quest.giver_actor_id]
		assert_bool(LocationRegistry.is_gameplay_scene(str(placement["scene"]))).is_true()
		var dialogue: Dictionary = giver["dialogue"]
		var route: Dictionary = QuestRegistry.dialogue_route_for_actor(
			side_quest.giver_actor_id, str(dialogue["path"]), str(dialogue["title"])
		)
		assert_str(str(route["title"])).is_equal(side_quest.dialogue_title)
		var resource: DialogueResource = route.get("resource") as DialogueResource
		assert_object(resource).is_not_null()
		await _choose_first_allowed_response(resource, str(route["title"]))
		assert_bool(QuestRegistry.is_active(side_quest)).is_true()
		reached[side_quest.id] = true

	_reset_fixture()
	await _start_quest_from_dialogue(
		QuestRegistry.LOAMROOT_SPRIGS, IRIS_DIALOGUE_PATH, "start", "work I could do"
	)
	reached[QuestRegistry.LOAMROOT_SPRIGS.id] = true

	_reset_fixture()
	_select_companions()
	await _start_quest_from_dialogue(
		QuestRegistry.DORTHKOR_ROAD, MARSHAL_DIALOGUE_PATH, "start", "road commission"
	)
	reached[QuestRegistry.DORTHKOR_ROAD.id] = true

	_reset_fixture()
	QuestSystem.completed.add_quest(QuestRegistry.DORTHKOR_ROAD)
	GameState.set_flag("chapter_one_resolution", "dead-first")
	GameState.set_flag("prototype_extended_content", true)
	await _start_quest_from_dialogue(
		QuestRegistry.DEEP_TRIAL, MARSHAL_DIALOGUE_PATH, "start", "What follows"
	)
	reached[QuestRegistry.DEEP_TRIAL.id] = true

	_reset_fixture()
	# Act I's closer is gated on Dom having ruled on the Broken Muster — it is the
	# chapter's last beat, not a side thread, so its starter is only reachable
	# after `chapter_one_resolution` is set.
	GameState.set_flag("chapter_one_resolution", "hold-both")
	await _start_quest_from_dialogue(
		QuestRegistry.UNANSWERED_ROAR,
		UNANSWERED_ROAR_DIALOGUE_PATH,
		"start",
		"not saying out loud"
	)
	reached[QuestRegistry.UNANSWERED_ROAR.id] = true

	_reset_fixture()
	await _start_quest_from_dialogue(
		QuestRegistry.BELLHOUSE_REPAIR, SELLA_DIALOGUE_PATH, "start", "What happened"
	)
	reached[QuestRegistry.BELLHOUSE_REPAIR.id] = true

	_reset_fixture()
	# Owner item 67 (c): the Marshal offers the debt once Dom's ruling opens free roam.
	GameState.set_flag("chapter_one_free_roam", true)
	await _start_quest_from_dialogue(
		QuestRegistry.FIELD_DEBT, MARSHAL_DIALOGUE_PATH, "start", "Accept the field debt"
	)
	reached[QuestRegistry.FIELD_DEBT.id] = true

	_reset_fixture()
	_select_companions()  # candidates[0] is Serai-Lun — recruiting her auto-offers her
	# personal quest (see QuestRegistry._offer_companion_quests_for_party()), so by the
	# time her dialogue opens the "offer" branch has already given way to "in progress".
	await _start_quest_from_dialogue(
		QuestRegistry.SERAI_LUN_QUEST, SERAI_LUN_DIALOGUE_PATH, "start", "What line are you watching"
	)
	reached[QuestRegistry.SERAI_LUN_QUEST.id] = true

	# Wyneth is not one of _select_companions()'s fixed candidates[0]/[1], so her
	# personal quest is not auto-offered here — start it straight from her own
	# dialogue, same as the marshal-given quests above.
	await _start_quest_from_dialogue(
		QuestRegistry.WYNETH_QUEST, WYNETH_DIALOGUE_PATH, "start", "You never finish the muster forms"
	)
	reached[QuestRegistry.WYNETH_QUEST.id] = true

	# Old Grumbrand IS one of _select_companions()'s fixed candidates[0]/[1] (candidate
	# index 1), so recruiting him above already auto-offered this one — the "offer" hub
	# line is already gone, same as Serai-Lun above, so this jumps straight to the
	# "reveal" response.
	await _start_quest_from_dialogue(
		QuestRegistry.GRUMBRAND_QUEST, GRUMBRAND_DIALOGUE_PATH, "start", "What does it mean"
	)
	reached[QuestRegistry.GRUMBRAND_QUEST.id] = true

	await _start_quest_from_dialogue(
		QuestRegistry.RESSA_QUEST, RESSA_DIALOGUE_PATH, "start", "weak flank first"
	)
	reached[QuestRegistry.RESSA_QUEST.id] = true

	await _start_quest_from_dialogue(
		QuestRegistry.KORRATH_QUEST, KORRATH_DIALOGUE_PATH, "start", "prove every command"
	)
	reached[QuestRegistry.KORRATH_QUEST.id] = true

	await _start_quest_from_dialogue(
		QuestRegistry.MAURA_QUEST, MAURA_DIALOGUE_PATH, "start", "trusted the name"
	)
	reached[QuestRegistry.MAURA_QUEST.id] = true

	# Item 25: the Hollowmere stake starts from its giver's routed side-quest dialogue.
	var stake := QuestRegistry.INSTRUMENT_STAKE
	await _start_quest_from_dialogue(
		stake, stake.dialogue_path, "hollowmere_side_instrument_stake", "Let me help with the stake"
	)
	reached[stake.id] = true

	assert_int(reached.size()).is_equal(QuestRegistry.ALL_QUESTS.size())
	for quest: Quest in QuestRegistry.ALL_QUESTS:
		assert_bool(reached.has(quest.id)).is_true()


func test_all_three_bloodbellow_outcomes_are_isolated_and_durable() -> void:
	for outcome_id in [&"slain", &"named", &"released"]:
		_reset_fixture()
		_assert_journey_prerequisites()
		_resolve_vanguard()
		_resolve_muster(outcome_id)
		assert_str(GameState.get_flag("dorthkor_muster_outcome")).is_equal(String(outcome_id))
		_assert_return_stage()


func test_all_three_dom_rulings_complete_the_same_chapter_stage() -> void:
	for ruling in ["demons-first", "dead-first", "hold-both"]:
		_reset_fixture()
		_assert_journey_prerequisites()
		_resolve_vanguard()
		_resolve_muster(&"slain")
		GameState.set_flag("reported_bloodbellow", true)
		assert_bool(QuestRegistry.resolve_broken_muster(ruling)).is_true()
		assert_int(ChapterOneProgress.current_stage()).is_equal(ChapterOneProgress.Stage.COMPLETE)
		assert_bool(QuestRegistry.is_done(QuestRegistry.DORTHKOR_ROAD)).is_true()


func test_broken_muster_cannot_complete_without_an_atomic_ruling() -> void:
	_assert_journey_prerequisites()
	_resolve_vanguard()
	_resolve_muster(&"slain")
	_assert_return_stage()
	GameState.set_flag("reported_bloodbellow", true)

	QuestRegistry.turn_in(QuestRegistry.DORTHKOR_ROAD, "dead-first", false)
	assert_bool(QuestRegistry.is_active(QuestRegistry.DORTHKOR_ROAD)).is_true()
	assert_bool(QuestRegistry.is_done(QuestRegistry.DORTHKOR_ROAD)).is_false()
	assert_str(GameState.get_flag("chapter_one_resolution", "")).is_empty()
	assert_int(ChapterOneProgress.current_stage()).is_equal(ChapterOneProgress.Stage.RETURN)

	assert_bool(QuestRegistry.resolve_broken_muster(&"dead-first")).is_true()
	assert_bool(QuestRegistry.is_done(QuestRegistry.DORTHKOR_ROAD)).is_true()
	assert_str(GameState.get_flag("chapter_one_resolution")).is_equal("dead-first")
	assert_bool(QuestRegistry.resolve_broken_muster(&"dead-first")).is_false()


func test_extreme_soul_values_keep_an_unconditional_ruling_route() -> void:
	for case: Dictionary in [
		{"soul": 0.0, "ruling": &"demons-first"},
		{"soul": 100.0, "ruling": &"dead-first"},
	]:
		_reset_fixture()
		_assert_journey_prerequisites()
		_resolve_vanguard()
		_resolve_muster(&"slain")
		GameState.set_flag("reported_bloodbellow", true)
		GameState.set_soul_meter_with_cause(case["soul"], "test:setup")
		assert_bool(QuestRegistry.resolve_broken_muster(case["ruling"])).is_true()
		assert_int(ChapterOneProgress.current_stage()).is_equal(
			ChapterOneProgress.Stage.COMPLETE
		)

	_reset_fixture()
	_assert_journey_prerequisites()
	_resolve_vanguard()
	_resolve_muster(&"slain")
	GameState.set_flag("reported_bloodbellow", true)
	GameState.set_soul_meter_with_cause(0.0, "test:setup")
	assert_bool(QuestRegistry.resolve_broken_muster(&"hold-both")).is_false()
	assert_bool(QuestRegistry.resolve_broken_muster(&"demons-first")).is_true()


func test_chapter_encounter_defeat_and_retreat_both_leave_retry_routes() -> void:
	_assert_journey_prerequisites()
	for encounter_id: StringName in [EncounterIds.DORTHKOR_VANGUARD, EncounterIds.DORTHKOR_MUSTER]:
		var defeated_flag := EncounterCatalog.defeated_flag(encounter_id)
		for state: BattleResult.State in [BattleResult.State.DEFEAT, BattleResult.State.FLED]:
			GameState.flags.erase(defeated_flag)
			var failed_attempt = BattleScript.new()
			auto_free(failed_attempt)
			failed_attempt.start(encounter_id)
			failed_attempt._finish(
				state,
				BattleScript.OUTCOME_DEFEAT if state == BattleResult.State.DEFEAT else BattleScript.OUTCOME_FLED
			)
			assert_bool(GameState.get_flag(defeated_flag, false)).is_false()

			var retry = BattleScript.new()
			auto_free(retry)
			retry.start(encounter_id)
			for enemy: BattleActor in retry.enemies:
				enemy.hp = 1
			_strike_until_ended(retry)
			assert_bool(GameState.get_flag(defeated_flag)).is_true()


func test_defeat_retry_preserves_recovery_and_applies_loss_once() -> void:
	_assert_journey_prerequisites()
	var first_loss = BattleScript.new()
	auto_free(first_loss)
	first_loss.start(EncounterIds.BOG_WIGHT)
	first_loss._finish(BattleResult.State.DEFEAT, BattleScript.OUTCOME_DEFEAT)
	assert_bool(GameState.get_flag("defeated_bog_wight")).is_false()
	assert_str(GameState.get_flag("encounter_bog_wight_outcome")).is_equal("defeat")
	assert_float(Reputation.standing("ssae-seeders")).is_equal_approx(-3.0, 0.001)

	var retry_loss = BattleScript.new()
	auto_free(retry_loss)
	retry_loss.start(EncounterIds.BOG_WIGHT)
	retry_loss._finish(BattleResult.State.DEFEAT, BattleScript.OUTCOME_DEFEAT)
	assert_float(Reputation.standing("ssae-seeders")).is_equal_approx(-3.0, 0.001)

	var retry_win = BattleScript.new()
	auto_free(retry_win)
	retry_win.start(EncounterIds.BOG_WIGHT)
	retry_win.enemies[0].hp = 1
	_strike_until_ended(retry_win)
	assert_bool(GameState.get_flag("defeated_bog_wight")).is_true()
	assert_str(retry_win.last_result.outcome_id).is_equal("slain")


func test_checkpoint_payload_reconstructs_party_quests_and_flags() -> void:
	_assert_journey_prerequisites()
	var payload := SaveGame._build_payload()
	assert_bool(SaveGame.validate_payload(payload)).is_true()

	var state_payload: Dictionary = payload["game_state"]
	var reputation_payload: Dictionary = payload["reputation"]
	var renown_payload: Dictionary = payload["renown"]
	var quest_payload: Dictionary = payload["quests"]
	GameState.flags.clear()
	GameState.party.clear()
	QuestRegistry.reset()
	assert_bool(GameState.from_dict(state_payload)).is_true()
	Reputation.from_dict(reputation_payload)
	Renown.from_dict(renown_payload)
	QuestRegistry.from_dict(quest_payload)

	assert_bool(GameState.has_selected_companions()).is_true()
	assert_bool(GameState.get_flag("chapter_dorthkor_commissioned")).is_true()
	assert_bool(QuestRegistry.is_active(QuestRegistry.DORTHKOR_ROAD)).is_true()


func test_dishonest_casks_exemplar_passes_both_verb_routes_and_a_failure_route() -> void:
	## Wave 3 feel-gate exemplar: the same quest completes through the
	## Sway check verb, and separately through the original evidence
	## route after a failed check — proving the failure closes only its path.
	const SIDE_DIALOGUE_PATH := "res://dialogue/dom_side_quests.dialogue"
	const HUB_TITLE := "dom_side_dishonest_casks_hub"
	const CHECK_TEXT := "Three truths are enough to trace the casks."
	var quest := QuestRegistry.DISHONEST_CASKS
	var member := GameState.protagonist()
	member.attributes["voice"] = 0
	member.skill_tiers["sway"] = "untrained"

	# Route A — the check verb, forced success (95% effective, winning seed).
	member.skill_percentages["sway"] = 95.0
	QuestRegistry.offer_side_quest(quest)
	_hear_participants(quest)
	var resource := load(SIDE_DIALOGUE_PATH) as DialogueResource
	var check_response: DialogueResponse = await _journey_response(
		resource, HUB_TITLE, CHECK_TEXT
	)
	assert_object(check_response).is_not_null()
	SkillCheck.random_number_generator.seed = _winning_percentile_seed()
	await DialogueManager.get_next_dialogue_line(resource, check_response.next_id)
	assert_bool(GameState.flag_is_true("dom_dishonest_casks_traced")).is_true()
	assert_bool(QuestRegistry.flags_met(quest)).is_true()
	assert_bool(QuestRegistry.resolve_side_quest(quest, quest.outcome_ids[0])).is_true()
	assert_str(QuestRegistry.side_quest_readback(quest)).is_not_empty()

	# Route B — failed check closes only the check path; the original
	# evidence route still completes the quest.
	_reset_fixture()
	member = GameState.protagonist()
	member.attributes["voice"] = 0
	member.skill_tiers["sway"] = "untrained"
	member.skill_percentages["sway"] = 95.0
	QuestRegistry.offer_side_quest(quest)
	_hear_participants(quest)
	resource = load(SIDE_DIALOGUE_PATH) as DialogueResource
	check_response = await _journey_response(resource, HUB_TITLE, CHECK_TEXT)
	member.skill_percentages["sway"] = 0.0
	await DialogueManager.get_next_dialogue_line(resource, check_response.next_id)
	assert_bool(GameState.flag_is_true("dom_dishonest_casks_check_failed")).is_true()
	assert_bool(GameState.flag_is_true("dom_dishonest_casks_traced")).is_false()
	# The failed check must CLOSE its own option and leave the original
	# dialogue route selectable — drive that route through the same resource,
	# never by setting flags directly.
	member.skill_percentages["sway"] = 95.0
	assert_object(await _journey_response(resource, HUB_TITLE, CHECK_TEXT)).is_null()
	var original_response: DialogueResponse = await _journey_response(
		resource, HUB_TITLE, "Arvek's mark and the forge tally agree."
	)
	assert_object(original_response).is_not_null()
	await DialogueManager.get_next_dialogue_line(resource, original_response.next_id)
	assert_bool(GameState.flag_is_true("dom_dishonest_casks_traced")).is_true()
	assert_bool(QuestRegistry.flags_met(quest)).is_true()
	assert_bool(QuestRegistry.resolve_side_quest(quest, quest.outcome_ids[0])).is_true()


## Act I's closing beat (#246). The chain itself is covered by the cases above;
## these pin the three things the beat exists to guarantee.
func _open_the_act_one_hook() -> void:
	_reset_fixture()
	GameState.set_flag("chapter_one_resolution", "hold-both")
	QuestRegistry.offer(QuestRegistry.UNANSWERED_ROAR)
	GameState.set_flag("chapter_roar_measured", true)
	QuestRegistry.UNANSWERED_ROAR.update()
	# #713: the ruling also waits on Gaath's read-back of the readings (none held here).
	assert_bool(QuestRegistry.carry_roar_measure()).is_true()


## The hook is the deliverable, not the ruling. Whichever way the player decides
## to tell Dom, the rite is still being answered less — so every route must leave
## Chapter Two something to open on.
func test_every_act_one_ruling_opens_the_act_two_hook() -> void:
	for ruling in ["sound-the-shortfall", "seal-the-measure", "carry-it-yourself"]:
		_open_the_act_one_hook()
		assert_bool(QuestRegistry.chapter_two_hook_open()).override_failure_message(
			"the hook was open before the chapter closed it"
		).is_false()

		assert_bool(QuestRegistry.resolve_unanswered_roar(ruling)).is_true()

		assert_bool(QuestRegistry.is_done(QuestRegistry.UNANSWERED_ROAR)).is_true()
		assert_str(str(GameState.get_flag("chapter_roar_resolution"))).is_equal(ruling)
		assert_bool(QuestRegistry.chapter_two_hook_open()).override_failure_message(
			"ruling '%s' closed Act I without opening Act II" % ruling
		).is_true()


## Two of the three rulings move the ledgers; `carry-it-yourself` deliberately
## moves neither. That silence is a design decision (docs/act-one-beat-sheet.md
## §3), and an unasserted design decision is indistinguishable from a row someone
## forgot to fill in.
func test_telling_dom_moves_the_ledgers_and_keeping_it_moves_nothing() -> void:
	_open_the_act_one_hook()
	assert_bool(QuestRegistry.resolve_unanswered_roar("sound-the-shortfall")).is_true()
	assert_float(Reputation.standing("kord-rite")).is_greater(0.0)
	assert_float(Reputation.standing("trial-council")).is_less(0.0)
	assert_float(Renown.reputation()).is_greater(0.0)

	_open_the_act_one_hook()
	assert_bool(QuestRegistry.resolve_unanswered_roar("seal-the-measure")).is_true()
	assert_float(Reputation.standing("trial-council")).is_greater(0.0)
	assert_float(Reputation.standing("kord-rite")).is_less(0.0)

	_open_the_act_one_hook()
	var events_before: int = Reputation.to_dict().get("events", []).size()
	assert_bool(QuestRegistry.resolve_unanswered_roar("carry-it-yourself")).is_true()
	assert_int(Reputation.to_dict().get("events", []).size()).override_failure_message(
		"keeping the measurement wrote a faction event; it is not a crime and no ledger should say it was"
	).is_equal(events_before)
	assert_float(Renown.reputation()).is_equal(0.0)
	assert_float(Renown.infamy()).override_failure_message(
		"keeping the measurement was punished as infamy"
	).is_equal(0.0)


## The same atomicity guard the Broken Muster ruling carries: no unmeasured
## ruling, no unknown ruling, and no second one.
func test_the_act_one_ruling_cannot_be_faked_unmeasured_or_repeated() -> void:
	_reset_fixture()
	GameState.set_flag("chapter_one_resolution", "hold-both")
	QuestRegistry.offer(QuestRegistry.UNANSWERED_ROAR)
	assert_bool(QuestRegistry.resolve_unanswered_roar("seal-the-measure")).override_failure_message(
		"Act I closed on a measurement the player never took"
	).is_false()

	_open_the_act_one_hook()
	assert_bool(QuestRegistry.resolve_unanswered_roar("shout-it-from-the-wall")).is_false()
	assert_bool(QuestRegistry.chapter_two_hook_open()).is_false()

	assert_bool(QuestRegistry.resolve_unanswered_roar("seal-the-measure")).is_true()
	assert_bool(QuestRegistry.resolve_unanswered_roar("sound-the-shortfall")).override_failure_message(
		"a second ruling overwrote the first — the chapter's last decision is re-decidable"
	).is_false()
	assert_str(str(GameState.get_flag("chapter_roar_resolution"))).is_equal("seal-the-measure")


## Gaath is BORROWED by the closer, not replaced by it. Before Dom rules and
## after the hook resolves he keeps his own dialogue, or the Council's charge and
## its read-back are silently lost for the rest of the game.
func test_themka_gaath_only_routes_to_the_closer_while_it_is_live() -> void:
	_reset_fixture()
	var before: Dictionary = QuestRegistry.dialogue_route_for_actor(
		"themka-gaath", COUNCIL_ELDER_DIALOGUE_PATH, "start"
	)
	assert_str(str(before["source"])).is_equal(COUNCIL_ELDER_DIALOGUE_PATH)

	_open_the_act_one_hook()
	var during: Dictionary = QuestRegistry.dialogue_route_for_actor(
		"themka-gaath", COUNCIL_ELDER_DIALOGUE_PATH, "start"
	)
	assert_str(str(during["source"])).is_equal(UNANSWERED_ROAR_DIALOGUE_PATH)

	assert_bool(QuestRegistry.resolve_unanswered_roar("seal-the-measure")).is_true()
	var after: Dictionary = QuestRegistry.dialogue_route_for_actor(
		"themka-gaath", COUNCIL_ELDER_DIALOGUE_PATH, "start"
	)
	assert_str(str(after["source"])).override_failure_message(
		"Gaath never gave his own dialogue back after the hook resolved"
	).is_equal(COUNCIL_ELDER_DIALOGUE_PATH)


## #713 acceptance (Act I extension N4, "The Measure carried out"). The measure is carried Dom →
## Long Verge → Kesselford → Dom → Dorthkor Road → Hollowmere and back over the region map; every
## leg is won or bypassed; every reading is taken in its own scene; Gaath's ruling reads the
## readings held to the benches and exposes the wrong one; and the extended chapter's recap opens
## after the Roar, not after the Broken Muster.
const N4_LEGS: Array[Array] = [
	[&"dom", &"long_verge"],
	[&"long_verge", &"kesselford"],
	[&"kesselford", &"dom"],
	[&"dom", &"dorthkor_road"],
	[&"dorthkor_road", &"hollowmere"],
	[&"hollowmere", &"dorthkor_road"],
	[&"dorthkor_road", &"dom"],
]
## The leg whose first ambush is fought (its route always schedules one); every other is bypassed.
const N4_FOUGHT_LEG := 3
const N4_READING_CHOICES := {
	&"long_verge": "walk it and count",
	&"kesselford": "read the register",
	&"hollowmere": "read the needle",
}


func test_the_measure_is_carried_out_and_gaath_exposes_the_wrong_reading() -> void:
	_reset_fixture()
	var clock_before: Dictionary = WorldClock.to_dict()
	SaveGame._apply_runtime_feature_flags()
	assert_bool(ChapterOneProgress.extended_chapter()).is_true()
	_select_companions()
	GameState.set_flag("chapter_dorthkor_commissioned", true)
	GameState.set_flag("tutorial_road_open", false)
	GameState.set_flag("chapter_one_resolution", "hold-both")
	assert_bool(ChapterOneProgress.awaiting_recap()).override_failure_message(
		"the extended chapter opened its recap at the Broken Muster"
	).is_false()

	# Gaath gives the Roar and takes Dom's measure, as built.
	var gaath: Dictionary = QuestRegistry.dialogue_route_for_actor(
		"themka-gaath", COUNCIL_ELDER_DIALOGUE_PATH, "start"
	)
	assert_str(str(gaath["source"])).is_equal(UNANSWERED_ROAR_DIALOGUE_PATH)
	var roar := gaath["resource"] as DialogueResource
	await _choose_response(roar, "start", "What is the Council not saying out loud?")
	assert_bool(QuestRegistry.is_active(QuestRegistry.UNANSWERED_ROAR)).is_true()
	await _choose_response(roar, "start", "I'll count it the slow way.")
	assert_bool(GameState.flag_is_true("chapter_roar_measured")).is_true()
	assert_str(QuestRegistry.objective_for(QuestRegistry.UNANSWERED_ROAR)).contains(
		"the Long Verge cairns"
	)
	await _assert_dom_roads_open_for_the_measure()

	# The ambush field, as test_travel_flow.gd seats its journey fights.
	var field := (load(WILDS_ROOM_SCENE) as PackedScene).instantiate() as Node2D
	add_child(field)
	var party_before: Array[PartyMember] = GameState.party.duplicate()
	var outcomes: Array[String] = []
	# Long Verge wrong, Kesselford and Hollowmere right.
	var readings := {&"long_verge": false, &"kesselford": true, &"hollowmere": true}
	for leg_index: int in N4_LEGS.size():
		var leg: Array = N4_LEGS[leg_index]
		outcomes.append_array(await _walk_leg(leg[0], leg[1], leg_index == N4_FOUGHT_LEG))
		var arrived_at: StringName = leg[1]
		if readings.has(arrived_at) and not RoarReadings.is_held(arrived_at):
			await _take_reading(arrived_at, bool(readings[arrived_at]))
	field.queue_free()
	GameState.party = party_before
	assert_array(outcomes).contains(["won"])
	assert_int(outcomes.size()).override_failure_message(
		"the seven legs met %d ambush prompts; the plan budgets 2-9" % outcomes.size()
	).is_between(2, 9)
	for site: StringName in RoarReadings.SITES:
		assert_bool(RoarReadings.is_held(site)).override_failure_message(
			"%s was never recorded" % site
		).is_true()
	assert_str(RoarReadings.state(&"long_verge")).is_equal(RoarReadings.HELD_WRONG)

	# Back in Dom: Gaath reads the readings held to the benches and exposes the wrong one.
	var council_events_before := Reputation.events_for(FactionIds.TRIAL_COUNCIL).size()
	var council_before := Reputation.standing(FactionIds.TRIAL_COUNCIL)
	var read_back := PackedStringArray()
	var line := await _line_with_responses(roar, "start")
	var carried: DialogueResponse = null
	for response: DialogueResponse in line.responses:
		if response.is_allowed and response.text.contains("what I set beside it"):
			carried = response
	assert_object(carried).is_not_null()
	line = await DialogueManager.get_next_dialogue_line(roar, carried.next_id)
	while line != null and line.responses.is_empty() and read_back.size() < 40:
		read_back.append(line.text)
		line = await DialogueManager.get_next_dialogue_line(roar, line.next_id)
	var spoken := "\n".join(read_back)
	assert_str(spoken).contains("The Long Verge. Two fresh bands since the thaw.")
	assert_str(spoken).contains("Kesselford. Nine safe hours a day.")
	assert_str(spoken).contains("Hollowmere. Fifty-five on the needle.")
	assert_str(spoken).contains("The water remembered the wrong sky again.")
	assert_str(spoken).contains("Five bands, not two. You stood here with a kinder number than the road gave.")
	assert_str(String(RoarReadings.exposed())).is_equal("long_verge")
	# Owner, 2026-12-21: the exposure costs one step of Trial Council standing, once.
	assert_int(Reputation.events_for(FactionIds.TRIAL_COUNCIL).size()).is_equal(council_events_before + 1)
	assert_float(Reputation.standing(FactionIds.TRIAL_COUNCIL)).is_equal_approx(
		council_before + RoarReadings.EXPOSURE_STANDING_DELTA, 0.001
	)

	await _choose_response(roar, "start", "The number is yours alone.")
	assert_str(str(GameState.get_flag("chapter_roar_resolution"))).is_equal("seal-the-measure")
	assert_bool(ChapterOneProgress.awaiting_recap()).override_failure_message(
		"the recap did not wait for the Roar's end"
	).is_true()
	GameFlow._on_chapter_complete_entered()
	await get_tree().process_frame
	assert_bool(UIManager.is_open()).is_true()
	var recap: Control = UIManager._stack.back()
	assert_str(recap.scene_file_path).is_equal("res://ui/screens/chapter_complete.tscn")
	GameFlow._on_chapter_complete_exited()
	WorldClock.from_dict(clock_before)


## Dom's Moor and Ford roads open on the measure, with the field commission and free roam unset.
func _assert_dom_roads_open_for_the_measure() -> void:
	var runner := scene_runner(GameFlow.TOWN_SCENE)
	await runner.simulate_frames(2)
	for exit_name: String in ["MoorRoad", "FordRoad"]:
		var exit_node: TravelExit = runner.find_child(exit_name, true, false)
		assert_object(exit_node).is_not_null()
		assert_bool(exit_node._is_unlocked()).override_failure_message(
			"%s stays locked while the measure is out" % exit_name
		).is_true()


## One region-map leg, start to arrival. Each ambush prompt is bypassed, except the first on a
## fought leg, which is won. The avoidance stream is seeded so the outcome is the one asked for.
func _walk_leg(origin: StringName, destination: StringName, fight: bool) -> Array[String]:
	var outcomes: Array[String] = []
	assert_bool(GameFlow.start_journey(origin, destination)).override_failure_message(
		"no route %s -> %s" % [origin, destination]
	).is_true()
	var route := WorldMapRegistry.route_between(origin, destination)
	var protagonist := GameState.protagonist()
	protagonist.skill_tiers["wayfinding"] = "untrained"
	protagonist.skill_percentages["wayfinding"] = 95.0
	var chance := EncounterDirector.avoidance_chance(route, GameState.party)
	assert_float(chance).is_greater(0.0)
	GameFlow.travel_plan.rng_seed = _avoidance_seed(
		chance, GameFlow.travel_plan.encounter_schedule.size(), fight
	)
	for _step: int in 64:
		var result: Dictionary = GameFlow.advance_journey(99)
		var event := str(result.get("event", ""))
		if event == "arrived":
			return outcomes
		if event != "encounter_prompt":
			continue
		var resolved: Dictionary = GameFlow.resolve_encounter_prompt(true)
		match str(resolved.get("event", "")):
			"avoided":
				outcomes.append("bypassed")
			"battle_started":
				Battle.controller.force_finish(CombatController.ResultState.VICTORY, &"slain")
				await get_tree().process_frame
				assert_int(int(GameFlow.travel_plan.state)).is_equal(TravelPlan.State.EN_ROUTE)
				outcomes.append("won")
			_:
				fail("leg %s -> %s: ambush %s could not be won or bypassed: %s" % [
					origin, destination, result.get("encounter_id", ""), resolved
				])
				return outcomes
	fail("leg %s -> %s never arrived" % [origin, destination])
	return outcomes


## A seed whose per-slot avoidance rolls pass every slot, except slot 0 when `fight` is set.
func _avoidance_seed(chance: float, slots: int, fight: bool) -> int:
	for candidate: int in range(1, 20000):
		var fits := true
		for slot: int in slots:
			var rng := RandomNumberGenerator.new()
			rng.seed = candidate + slot
			var avoided := rng.randf_range(0.0, 100.0) < chance
			if avoided == (fight and slot == 0):
				fits = false
				break
		if fits:
			return candidate
	fail("no avoidance seed for %d slots" % slots)
	return 1


## Talks to the NPC a reading borrows, takes its concealed check with the roll forced to pass or
## fail, and says the one number the scene offers.
func _take_reading(site: StringName, passes: bool) -> void:
	var actor := str(RoarReadings.READING_ACTORS[site])
	var route: Dictionary = QuestRegistry.dialogue_route_for_actor(actor, "res://dialogue/locations/long_verge.dialogue", "x")
	assert_str(str(route["source"])).is_equal(RoarReadings.DIALOGUE_PATH)
	var resource := route["resource"] as DialogueResource
	var skill := str(RoarReadings.READING_SKILLS[site])
	var protagonist := GameState.protagonist()
	protagonist.skill_tiers[skill] = "untrained"
	# A middling skill, so the forced roll can land either side of it.
	protagonist.skill_percentages[skill] = 60.0
	var effective := SkillCheck.preview(skill)
	SkillCheck.random_number_generator.seed = _roll_seed(effective, passes)
	var line := await _line_with_responses(resource, str(route["title"]))
	var take: DialogueResponse = null
	for response: DialogueResponse in line.responses:
		if response.is_allowed and response.text.contains(str(N4_READING_CHOICES[site])):
			take = response
	assert_object(take).override_failure_message("%s offers no reading choice" % site).is_not_null()
	var said: DialogueLine = await DialogueManager.get_next_dialogue_line(resource, take.next_id)
	var offered: Array[DialogueResponse] = []
	for response: DialogueResponse in said.responses:
		if response.is_allowed:
			offered.append(response)
	assert_int(offered.size()).is_equal(1)
	await DialogueManager.get_next_dialogue_line(resource, offered[0].next_id)
	assert_str(RoarReadings.state(site)).is_equal(
		RoarReadings.HELD if passes else RoarReadings.HELD_WRONG
	)
	assert_bool(bool(SkillCheck.recent_checks().back().get("concealed", false))).is_true()


func _roll_seed(effective: float, passes: bool) -> int:
	var probe := RandomNumberGenerator.new()
	for candidate: int in range(1, 5000):
		probe.seed = candidate
		if (probe.randi_range(1, 100) <= effective) == passes:
			return candidate
	fail("no roll seed for %s at %s%%" % ["pass" if passes else "fail", effective])
	return 1


func _journey_response(
	resource: DialogueResource, title: String, response_text: String
) -> DialogueResponse:
	var line := await _line_with_responses(resource, title)
	if line == null:
		return null
	for response: DialogueResponse in line.responses:
		if response.is_allowed and response_text in response.text:
			return response
	return null


func _winning_percentile_seed() -> int:
	var probe := RandomNumberGenerator.new()
	for candidate in range(1, 1000):
		probe.seed = candidate
		if probe.randi_range(1, 100) <= 95:
			return candidate
	return 1


func _reset_fixture() -> void:
	GameState.flags.clear()
	GameState.set_soul_meter_with_cause(50.0, "test:setup")
	GameState.clear_soul_log()
	GameState._seed_demo_data()
	Reputation.from_dict({})
	Renown.from_dict({})
	QuestRegistry.reset()
	SaveGame._pending_autosave_reason = ""


func test_soul_touching_journey_paths_trace_each_mutation_once_with_its_cause() -> void:
	_select_companions()
	var iris := load(IRIS_DIALOGUE_PATH) as DialogueResource
	var before := GameState.soul_meter
	await _choose_response(iris, "hub", "Show me what the Loam remembers")
	_assert_soul_trace_step(1, "dialogue:iris_illepah:loam_memory", before, before - 6.0)

	await _choose_response(iris, "hub", "work I could do")
	for i: int in 3:
		GameState.inventory.create_and_add_item(ItemIds.MATERIALS_LOAMROOT_SPRIG)
	QuestSystem.update_quest(QuestRegistry.LOAMROOT_SPRIGS)
	before = GameState.soul_meter
	await _choose_response(iris, "hub", "Use my pattern to root them")
	_assert_soul_trace_step(2, "dialogue:iris_illepah:root_sprigs", before, before - 8.0)

	var quest := QuestRegistry.COLD_BOWL
	assert_bool(QuestRegistry.offer_side_quest(quest)).is_true()
	for flag: String in quest.required_flags:
		GameState.set_flag(flag, true)
	before = GameState.soul_meter
	assert_bool(QuestRegistry.resolve_side_quest(quest, &"bring-them-home")).is_true()
	_assert_soul_trace_step(
		3, "quest:%s:bring-them-home" % quest.id, before, before + 8.0
	)
	assert_bool(QuestRegistry.resolve_side_quest(quest, &"bring-them-home")).is_false()
	assert_int(GameState.soul_log_entries().size()).is_equal(3)

	before = GameState.soul_meter
	assert_bool(QuestRegistry.resolve_companion_quest(
		"serai-lun", QuestRegistry.SERAI_LUN_QUEST, 6.0, "test:companion_resolution"
	)).is_true()
	_assert_soul_trace_step(
		4, "quest:companion_agreement:serai-lun",
		before, before + QuestRegistry.COMPANION_AGREEMENT_SOUL,
	)
	assert_bool(QuestRegistry.resolve_companion_quest(
		"serai-lun", QuestRegistry.SERAI_LUN_QUEST, 6.0, "test:companion_resolution"
	)).is_false()
	assert_int(GameState.soul_log_entries().size()).is_equal(4)

	var battle: Node = auto_free(BattleScript.new())
	battle.start(EncounterIds.BOG_WIGHT)
	before = GameState.soul_meter
	assert_bool(battle.use_action(BattleScript.ACTION_PARADOX)).is_true()
	_assert_soul_trace_step(5, "battle:soul_cost:paradox", before, before - 3.0)

	# The whole sequence is continuous: missing, duplicate, empty, or fallback
	# entries fail independently of the individual final-value assertions.
	var entries := GameState.soul_log_entries()
	var previous_after := 50.0
	for i: int in entries.size():
		assert_int(entries[i]["index"]).is_equal(i + 1)
		assert_str(entries[i]["cause"]).is_not_empty()
		assert_str(entries[i]["cause"]).is_not_equal("unattributed")
		assert_float(entries[i]["before"]).is_equal(previous_after)
		previous_after = entries[i]["after"]
	assert_float(previous_after).is_equal(GameState.soul_meter)

	# P2.4 (#597): the log survives a save and load whole, and the chapter-complete lines and
	# the playtest export each carry it entry for entry, with a readable label on every row.
	var saved := GameState.to_dict()
	GameState.set_soul_meter_with_cause(GameState.soul_meter - 1.0, "test:after_save")
	assert_bool(GameState.from_dict(saved)).is_true()
	assert_array(GameState.soul_log_entries()).is_equal(entries)
	var chapter_lines := SoulLog.chapter_lines(entries)
	var export_lines := SoulLog.export_markdown(entries)
	assert_int(chapter_lines.size()).is_equal(entries.size())
	assert_int(export_lines.size()).is_equal(entries.size() + 2)
	for i: int in entries.size():
		var label := SoulLog.label_for(str(entries[i]["cause"]))
		assert_str(label).is_not_empty().is_not_equal("Unrecorded cause")
		assert_str(chapter_lines[i]).starts_with(label)
		assert_str(export_lines[i + 2]).starts_with("| %d | `%s` | %s |" % [
			int(entries[i]["index"]), str(entries[i]["cause"]), label
		])


func _assert_soul_trace_step(count: int, cause: String, before: float, after: float) -> void:
	var entries := GameState.soul_log_entries()
	assert_int(entries.size()).override_failure_message(
		"%s must append exactly one Soul entry" % cause
	).is_equal(count)
	assert_float(GameState.soul_meter).is_equal(after)
	var entry: Dictionary = entries.back()
	assert_str(entry["cause"]).is_equal(cause)
	assert_float(entry["before"]).is_equal(before)
	assert_float(entry["after"]).is_equal(GameState.soul_meter)
	assert_float(entry["requested"]).is_equal(after)
	assert_bool(entry["changed"]).is_true()
	assert_bool(entry["clamped"]).is_false()


## P1.6 (#535): every authored Zhavar route is reached through production writers only.
## Every authored route keys on the `wilds` zone: the rumour rules (`globals/npc_reactions.gd`),
## the telegraph (the Wilds' `ZhavarTelegraph` overlay and Toma Reedhand's line) and the toll (the
## Wilds' `ZhavarToll` stroke and Marshal Coiljaw's witnessed line). Its two production writers are
## the bell-house turn-in (`dialogue/sella_varn.dialogue`) and the Broken Muster ruling
## (`QuestRegistry.resolve_broken_muster()`). Each rung is written once, and no other zone moves.
func test_production_writers_reach_every_authored_zhavar_route_once() -> void:
	_reset_fixture()
	SaveGame.zhavar = {}
	_assert_wilds_room_hosts_the_zhavar_actors()
	var writes: Array[String] = []
	var record := func(zone_id: String, rung: String) -> void:
		writes.append("%s:%s" % [zone_id, rung])
	SaveGame.zhavar_rung_changed.connect(record)
	var telegraph := auto_free(
		(load(ZHAVAR_TELEGRAPH_SCENE) as PackedScene).instantiate()
	) as ZhavarTelegraph
	var toll := auto_free((load(ZHAVAR_TOLL_SCENE) as PackedScene).instantiate()) as ZhavarToll
	var tolls: Array[String] = []
	toll.tolled.connect(func(zone_id: String) -> void: tolls.append(zone_id))
	add_child(telegraph)
	add_child(toll)
	assert_str(SaveGame.zhavar_rung("wilds")).is_equal("low")
	assert_float(telegraph.intensity).is_equal(0.0)
	assert_str(_zhavar_rumor_title("nalla-gatebeat")).is_empty()

	# Writer 1: the bell-house turn-in. The bell house's interactable writes the inspected flag.
	var sella := load(SELLA_DIALOGUE_PATH) as DialogueResource
	await _start_quest_from_dialogue(
		QuestRegistry.BELLHOUSE_REPAIR, SELLA_DIALOGUE_PATH, "start", "What happened"
	)
	GameState.set_flag("dom_bellhouse_inspected", true)
	await _choose_response(sella, "start", "I inspected the bell house")
	assert_str(SaveGame.zhavar_rung("wilds")).is_equal("rising")
	# Route class 1, rumours: the rising floor opens, the tolling floor stays shut.
	assert_str(_zhavar_rumor_title("nalla-gatebeat")).is_equal("dom_nalla_gatebeat_rising")
	assert_str(_zhavar_rumor_title("kessa-nightrail")).is_equal("dom_kessa_nightrail_rising")
	assert_str(_zhavar_rumor_title("tern-hollowbeat")).is_empty()
	# Route class 2, the telegraph: the Wilds overlay rises and Toma hears the east.
	assert_float(telegraph.intensity).is_equal(ZhavarTelegraph.intensity_for_rung("rising"))
	var toma := load("res://dialogue/toma_reedhand.dialogue") as DialogueResource
	await _choose_response(toma, "start", "carrying a sound from the east")
	assert_array(tolls).is_empty()

	# Writer 2: the Broken Muster ruling.
	_assert_journey_prerequisites()
	_resolve_vanguard()
	_resolve_muster(&"slain")
	GameState.set_flag("reported_bloodbellow", true)
	assert_bool(QuestRegistry.resolve_broken_muster(&"hold-both")).is_true()
	assert_str(SaveGame.zhavar_rung("wilds")).is_equal("tolling")
	assert_float(telegraph.intensity).is_equal(ZhavarTelegraph.intensity_for_rung("tolling"))
	# Route class 3, the toll: the Wilds stroke plays once, then the marshal's witnessed line.
	assert_array(tolls).contains_exactly(["wilds"])
	assert_bool(GameState.flag_is_true(ZhavarToll.witness_flag("wilds"))).is_true()
	assert_bool(GameState.flag_is_true("zhavar_tolling_wilds")).is_true()
	var marshal := load(MARSHAL_DIALOGUE_PATH) as DialogueResource
	await _choose_response(marshal, "start", "Something answered over the east road")
	assert_bool(GameState.flag_is_true("zhavar_tolling_witnessed")).is_true()
	assert_str(_zhavar_rumor_title("tern-hollowbeat")).is_equal("dom_tern_hollowbeat_tolling")
	assert_str(_zhavar_rumor_title("yssra-coldnet")).is_equal("dom_yssra_coldnet_tolling")
	# Arriving again finds the toll already witnessed.
	var second_toll := auto_free(
		(load(ZHAVAR_TOLL_SCENE) as PackedScene).instantiate()
	) as ZhavarToll
	second_toll.tolled.connect(func(zone_id: String) -> void: tolls.append(zone_id))
	add_child(second_toll)
	assert_array(tolls).contains_exactly(["wilds"])

	assert_array(writes).override_failure_message(
		"each rung must be written once, by a production writer, on the wilds zone only"
	).contains_exactly(["wilds:rising", "wilds:tolling"])
	for zone_id: Variant in SaveGame.zhavar:
		assert_str(str(zone_id)).is_equal("wilds")
	SaveGame.zhavar_rung_changed.disconnect(record)


## The Wilds room is where the telegraph and the toll play. Both actors keep their default
## `wilds` zone there, so the scene must not override it.
func _assert_wilds_room_hosts_the_zhavar_actors() -> void:
	var state := (load(WILDS_ROOM_SCENE) as PackedScene).get_state()
	var found := {}
	for node_index in state.get_node_count():
		var node_name := str(state.get_node_name(node_index))
		if node_name != "ZhavarTelegraph" and node_name != "ZhavarToll":
			continue
		found[node_name] = true
		for property_index in state.get_node_property_count(node_index):
			var property_name := str(state.get_node_property_name(node_index, property_index))
			assert_str(property_name).override_failure_message(
				"%s in the Wilds room must keep its default wilds zone" % node_name
			).is_not_equal("zone_id")
	assert_dict(found).contains_keys(["ZhavarTelegraph", "ZhavarToll"])


func _zhavar_rumor_title(npc_id: String) -> String:
	return str(NpcReactions.resolve(npc_id).get("dialogue_title", ""))


func _assert_journey_prerequisites() -> void:
	assert_int(ChapterOneProgress.current_stage()).is_equal(ChapterOneProgress.Stage.RECRUIT)
	_select_companions()
	QuestRegistry.offer(QuestRegistry.DORTHKOR_ROAD)
	GameState.set_flag("chapter_dorthkor_reached", true)
	assert_int(ChapterOneProgress.current_stage()).is_equal(ChapterOneProgress.Stage.SECURE_ROAD)


## #98 acceptance walk: a fresh game's protagonist fights the Broken Muster,
## the ruling grants the milestone level (+3 advancement points, owner-ratified),
## and the points are spendable from the character sheet screen.
func test_milestone_level_from_the_muster_ruling_is_spendable_on_the_sheet() -> void:
	_reset_fixture()
	_assert_journey_prerequisites()
	var vex := GameState.protagonist()
	assert_object(vex).is_not_null()
	vex.attributes["spark"] = 5
	var level_before := vex.level
	assert_int(vex.advancement_points).is_equal(0)

	_resolve_vanguard()
	_resolve_muster(&"slain")
	GameState.set_flag("reported_bloodbellow", true)
	assert_bool(QuestRegistry.resolve_broken_muster(&"hold-both")).is_true()

	assert_int(vex.level).is_equal(level_before + 1)
	assert_int(vex.advancement_points).is_equal(Advancement.POINTS_PER_LEVEL)

	var runner := scene_runner("res://ui/screens/character_sheet.tscn")
	await runner.simulate_frames(2)
	# The sheet lists DRAMGID skills now, so Lore's row is Recall's.
	var buy := runner.find_child("Buy_recall", true, false) as Button
	assert_object(buy).is_not_null()
	assert_bool(buy.disabled).is_false()
	buy.pressed.emit()
	await runner.simulate_frames(1)

	assert_float(float(vex.skill_percentages.get("recall", 0.0))).is_equal(5.0)
	assert_int(vex.advancement_points).is_less(Advancement.POINTS_PER_LEVEL)
	UIManager.close_all()


func _resolve_vanguard() -> void:
	var battle = BattleScript.new()
	auto_free(battle)
	battle.start(EncounterIds.DORTHKOR_VANGUARD)
	for enemy in battle.enemies:
		enemy.hp = 1
	_strike_until_ended(battle)
	assert_bool(GameState.get_flag("defeated_breach_hound")).is_true()


func _resolve_muster(outcome_id: StringName) -> void:
	var battle = BattleScript.new()
	auto_free(battle)
	battle.start(EncounterIds.DORTHKOR_MUSTER)
	if outcome_id == &"named":
		battle.shift_balance(50)
		assert_bool(battle.use_action(&"speak-muster-name")).is_true()
	elif outcome_id == &"released":
		battle.enemy_rounds = 1
		assert_bool(battle.use_action(&"release-bound-soldier")).is_true()
	else:
		battle.enemies[0].hp = 1
		_strike_until_ended(battle)
	assert_str(battle.last_result.outcome_id).is_equal(String(outcome_id))


## To-hit can whiff (#169/#98), so strike repeatedly — but budgeted, so a
## refused strike can never hang the whole suite (the Wave R lesson: an
## unbudgeted `while not battle.ended` assert loop spins forever on refusal).
func _strike_until_ended(target_battle) -> void:
	for _swing: int in 40:
		if target_battle.ended:
			return
		assert_bool(target_battle.use_action(BattleScript.ACTION_STRIKE)).is_true()
	assert_bool(target_battle.ended).override_failure_message(
		"battle did not end within 40 strikes"
	).is_true()


func _assert_return_stage() -> void:
	QuestSystem.update_quest(QuestRegistry.DORTHKOR_ROAD)
	assert_int(ChapterOneProgress.current_stage()).is_equal(ChapterOneProgress.Stage.RETURN)


func _select_companions() -> void:
	var candidates := GameState.recruitable_candidates()
	assert_bool(GameState.set_companions([candidates[0], candidates[1]])).is_true()


func _recruit_at_tavern(runner: GdUnitSceneRunner) -> void:
	var door: Node2D = runner.find_child("TavernDoor", true, false)
	var player: Node2D = runner.find_child("Player", true, false)
	assert_object(door).is_not_null()
	assert_object(player).is_not_null()
	player.global_position = door.global_position
	await runner.simulate_frames(20)
	runner.simulate_action_press("interact")
	await runner.simulate_frames(5)
	runner.simulate_action_release("interact")
	# The door no longer opens the picker over the town map — it travels to the
	# Four Arms interior; the picker is opened at the taverner's counter there.
	assert_str(GameFlow._target_scene).is_equal(GameFlow.TAVERN_SCENE)
	assert_str(GameFlow._target_spawn_id).is_equal("entry")
	var tavern: Control = UIManager.open(UIManager.TAVERN, true)
	assert_object(tavern).is_not_null()
	assert_str(tavern.scene_file_path).is_equal("res://ui/screens/tavern.tscn")
	var chosen := 0
	for check: CheckBox in tavern._checks:
		if check.disabled:
			continue
		check.button_pressed = true
		tavern._on_toggled(true, check)
		chosen += 1
		if chosen == 2:
			break
	assert_int(chosen).is_equal(2)
	tavern._on_confirm()
	await runner.simulate_frames(2)
	assert_bool(GameState.has_selected_companions()).is_true()
	assert_bool(UIManager.is_open()).is_false()


func _assert_objective_surfaces(runner: GdUnitSceneRunner) -> void:
	await runner.simulate_frames(2)
	var expected := ChapterOneProgress.objective()
	var hud_objective := runner.find_child("Objective", true, false) as Label
	assert_object(hud_objective).is_not_null()
	assert_str(hud_objective.text).contains(expected)
	assert_str(hud_objective.text).contains(ChapterOneProgress.title())

	var journal = UIManager.open(UIManager.JOURNAL, true)
	await runner.simulate_frames(2)
	var journal_objective := journal.find_child("NextObjective", true, false) as Label
	assert_object(journal_objective).is_not_null()
	assert_str(journal_objective.text).is_equal(expected)
	UIManager.back()
	await runner.simulate_frames(2)


func _assert_side_objective_visible(
	runner: GdUnitSceneRunner, quest: DomSideQuest
) -> void:
	var journal = UIManager.open(UIManager.JOURNAL, true)
	await runner.simulate_frames(2)
	var active := journal.find_child("ActiveQuests", true, false) as VBoxContainer
	assert_object(active).is_not_null()
	var active_text := _label_text(active)
	assert_str(active_text).contains(quest.quest_name)
	assert_str(active_text).contains(QuestRegistry.objective_for(quest))
	UIManager.back()
	await runner.simulate_frames(2)


func _start_quest_from_dialogue(
	quest: Quest, dialogue_path: String, title: String, response_text: String
) -> void:
	var resource := load(dialogue_path) as DialogueResource
	assert_object(resource).is_not_null()
	await _choose_response(resource, title, response_text)
	assert_bool(QuestRegistry.is_active(quest)).is_true()


func _choose_response(
	resource: DialogueResource, title: String, response_text: String
) -> void:
	var line := await _line_with_responses(resource, title)
	if line == null:
		return
	for response: DialogueResponse in line.responses:
		if response.is_allowed and response.text.contains(response_text):
			await DialogueManager.get_next_dialogue_line(resource, response.next_id)
			return
	fail("No allowed response containing '%s' at dialogue title '%s'." % [response_text, title])


func _choose_first_allowed_response(resource: DialogueResource, title: String) -> void:
	var line := await _line_with_responses(resource, title)
	if line == null:
		return
	for response: DialogueResponse in line.responses:
		if response.is_allowed:
			await DialogueManager.get_next_dialogue_line(resource, response.next_id)
			return
	fail("No allowed response at dialogue title '%s'." % title)


func _line_with_responses(resource: DialogueResource, title: String) -> DialogueLine:
	assert_object(resource).is_not_null()
	if resource == null:
		return null
	var line: DialogueLine = await DialogueManager.get_next_dialogue_line(resource, title)
	var steps := 0
	while line != null and line.responses.is_empty() and steps < 20:
		if line.next_id.is_empty() or line.next_id.contains("end"):
			break
		line = await DialogueManager.get_next_dialogue_line(resource, line.next_id)
		steps += 1
	assert_object(line).is_not_null()
	if line != null:
		assert_array(line.responses).is_not_empty()
	return line


func _label_text(root: Node) -> String:
	var lines := PackedStringArray()
	_collect_label_text(root, lines)
	return "\n".join(lines)


func _collect_label_text(node: Node, lines: PackedStringArray) -> void:
	if node is Label:
		lines.append((node as Label).text)
	for child: Node in node.get_children():
		_collect_label_text(child, lines)


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_bool(parsed is Dictionary).is_true()
	return parsed as Dictionary


## Owner item 48(b), 2026-11-20: Gaath's charge needs two companions, as Coiljaw's commission
## does. Without them neither charge option starts the road; Gaath names the Four Arms instead.
func test_council_elder_sends_a_lone_player_to_the_four_arms() -> void:
	var lone: Array[PartyMember] = []
	if GameState.protagonist() != null:
		lone.append(GameState.protagonist())
	GameState.set_party(lone)
	assert_bool(GameState.has_selected_companions()).is_false()
	var resource := load(COUNCIL_ELDER_DIALOGUE_PATH) as DialogueResource
	var line := await _line_with_responses(resource, "start")
	var texts: Array[String] = []
	for response: DialogueResponse in line.responses:
		if response.is_allowed:
			texts.append(response.text)
	assert_array(texts).not_contains(["Ask what truth matters before taking the road."])

	var refusal: DialogueLine = null
	for response: DialogueResponse in line.responses:
		if response.is_allowed and response.text.contains("carry the Council's charge"):
			refusal = await DialogueManager.get_next_dialogue_line(resource, response.next_id)
			break
	assert_object(refusal).is_not_null()
	assert_str(refusal.character).is_equal("Themka Gaath")
	assert_str(refusal.text).contains("Four Arms")
	assert_bool(QuestRegistry.is_active(QuestRegistry.DORTHKOR_ROAD)).is_false()


## Owner item 67 (b): a giver accepts the accounts only once each participant was heard, as a
## player talking to them records.
func _hear_participants(quest: DomSideQuest) -> void:
	for actor_id: String in quest.participant_actor_ids:
		QuestRegistry.note_spoken_with(actor_id)
