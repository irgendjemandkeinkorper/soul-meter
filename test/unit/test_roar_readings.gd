extends GdUnitTestSuite
## #713 (Act I extension N4, "The Measure carried out"): the Roar's three readings. Each is held,
## held-wrong or not held; a failed check hands over a wrong reading in silence; Gaath's read-back
## exposes one wrong reading; and the extended chapter's recap waits for the Roar's ruling.

const SharedStateSnapshot := preload("res://test/helpers/shared_state_snapshot.gd")
const READINGS_DIALOGUE := "res://dialogue/main/measure_carried.dialogue"
const ROAR_DIALOGUE := "res://dialogue/main/unanswered_roar.dialogue"
const FALLBACK_PATH := "res://dialogue/long_verge_townsfolk.dialogue"

var _shared_state_at_start: Dictionary


func before() -> void:
	_shared_state_at_start = SharedStateSnapshot.capture()


func after() -> void:
	SharedStateSnapshot.restore(_shared_state_at_start)


func before_test() -> void:
	GameState.flags.clear()
	GameState.party.clear()
	GameState._seed_demo_data()
	QuestRegistry.reset()
	SkillCheck._check_log.clear()
	Reputation.from_dict({})
	RoarReadings.set_piece_3_encounter = &""


func after_test() -> void:
	RoarReadings.set_piece_3_encounter = &""
	UIManager.reset_reward_reveals()


func _measure_the_roar() -> void:
	GameState.set_flag("chapter_one_resolution", "hold-both")
	QuestRegistry.offer(QuestRegistry.UNANSWERED_ROAR)
	GameState.set_flag("chapter_roar_measured", true)
	QuestRegistry.UNANSWERED_ROAR.update()


func test_a_reading_is_not_held_until_its_check_is_recorded() -> void:
	_measure_the_roar()
	for site: StringName in RoarReadings.SITES:
		assert_str(RoarReadings.state(site)).is_empty()
		assert_bool(RoarReadings.is_held(site)).is_false()
		assert_bool(RoarReadings.is_open(site)).is_true()
	assert_int(RoarReadings.held_count()).is_equal(0)


func test_a_passed_check_holds_the_reading_and_a_failed_one_holds_it_wrong() -> void:
	_measure_the_roar()
	assert_bool(RoarReadings.record(RoarReadings.LONG_VERGE, true)).is_true()
	assert_bool(RoarReadings.record(RoarReadings.KESSELFORD, false)).is_true()

	assert_str(RoarReadings.state(RoarReadings.LONG_VERGE)).is_equal(RoarReadings.HELD)
	assert_str(RoarReadings.state(RoarReadings.KESSELFORD)).is_equal(RoarReadings.HELD_WRONG)
	assert_str(RoarReadings.state(RoarReadings.HOLLOWMERE)).is_empty()
	# The player's view is only "held": a wrong reading is held like a right one.
	assert_bool(RoarReadings.is_held(RoarReadings.KESSELFORD)).is_true()
	assert_int(RoarReadings.held_count()).is_equal(2)


func test_a_reading_is_taken_once_and_only_while_the_measure_is_out() -> void:
	# Not before the Roar is taken up, nor before its measure.
	assert_bool(RoarReadings.record(RoarReadings.LONG_VERGE, true)).is_false()
	GameState.set_flag("chapter_one_resolution", "hold-both")
	QuestRegistry.offer(QuestRegistry.UNANSWERED_ROAR)
	assert_bool(RoarReadings.record(RoarReadings.LONG_VERGE, true)).is_false()

	GameState.set_flag("chapter_roar_measured", true)
	assert_bool(RoarReadings.record(RoarReadings.LONG_VERGE, false)).is_true()
	assert_bool(RoarReadings.record(RoarReadings.LONG_VERGE, true)).override_failure_message(
		"a held reading was retaken; a wrong one could be quietly corrected"
	).is_false()
	assert_str(RoarReadings.state(RoarReadings.LONG_VERGE)).is_equal(RoarReadings.HELD_WRONG)
	assert_bool(RoarReadings.record(&"ashlaren", true)).override_failure_message(
		"the optional Ashlaren reading is out of scope (do-not-decide)"
	).is_false()

	assert_bool(RoarReadings.carry()).is_true()
	assert_bool(RoarReadings.record(RoarReadings.KESSELFORD, true)).override_failure_message(
		"a reading was taken after Gaath read them back"
	).is_false()


func test_the_concealed_check_is_logged_without_its_result() -> void:
	var result := SkillCheck.resolve_concealed("wayfinding", "roar-reading-long-verge")
	var entry: Dictionary = SkillCheck.recent_checks().back()
	assert_bool(entry.has("success")).is_true()
	assert_bool(bool(entry.get("concealed", false))).is_true()
	assert_bool(SkillCheck.last_check_succeeded()).is_equal(bool(result["success"]))


func test_the_reading_choice_shows_its_skill_like_any_check() -> void:
	_measure_the_roar()
	var resource := load(READINGS_DIALOGUE) as DialogueResource
	var line: DialogueLine = await _line_with_responses(resource, "cairn_record")
	var checked: DialogueResponse = null
	for response: DialogueResponse in line.responses:
		if response.text.contains("walk it and count"):
			checked = response
	assert_object(checked).is_not_null()
	assert_str(DialogueChoiceInfo.check_skill(resource, checked)).is_equal("wayfinding")


## The wrong number reads exactly like the right one: the scene's only difference is which number
## the player says, and only one of the two is ever offered.
func test_a_failed_reading_offers_only_the_wrong_number_and_says_nothing_else() -> void:
	for passed: bool in [true, false]:
		before_test()
		_measure_the_roar()
		_configure_skill("wayfinding", 95.0 if passed else 0.0)
		SkillCheck.random_number_generator.seed = _successful_seed()
		var resource := load(READINGS_DIALOGUE) as DialogueResource
		var after_check := await _choose(resource, "cairn_record", "walk it and count")
		assert_str(after_check.text).is_equal("Back already. Say it.")
		var offered := PackedStringArray()
		for response: DialogueResponse in after_check.responses:
			if response.is_allowed:
				offered.append(response.text)
		assert_int(offered.size()).is_equal(1)
		assert_str(offered[0]).contains("Five fresh bands" if passed else "Two fresh bands")
		assert_str(RoarReadings.state(RoarReadings.LONG_VERGE)).is_equal(
			RoarReadings.HELD if passed else RoarReadings.HELD_WRONG
		)


func test_each_reading_borrows_its_npc_only_while_open() -> void:
	var cases := {
		RoarReadings.LONG_VERGE: "cairn_record",
		RoarReadings.KESSELFORD: "ford_register",
		RoarReadings.HOLLOWMERE: "mere_reading",
	}
	for site: StringName in cases:
		var actor := str(RoarReadings.READING_ACTORS[site])
		before_test()
		var before := QuestRegistry.dialogue_route_for_actor(actor, FALLBACK_PATH, "x")
		assert_str(str(before["source"])).is_not_equal(READINGS_DIALOGUE)

		_measure_the_roar()
		var during := QuestRegistry.dialogue_route_for_actor(actor, FALLBACK_PATH, "x")
		assert_str(str(during["source"])).is_equal(READINGS_DIALOGUE)
		assert_str(str(during["title"])).is_equal(str(cases[site]))
		assert_str(str(during["error"])).is_empty()

		assert_bool(RoarReadings.record(site, true)).is_true()
		var after := QuestRegistry.dialogue_route_for_actor(actor, FALLBACK_PATH, "x")
		assert_str(str(after["source"])).override_failure_message(
			"%s never gave the NPC back after the reading" % site
		).is_not_equal(READINGS_DIALOGUE)


func test_the_mender_keeps_his_own_quest_while_it_is_under_way() -> void:
	_measure_the_roar()
	QuestRegistry.offer_side_quest(QuestRegistry.INSTRUMENT_STAKE)
	var route := QuestRegistry.dialogue_route_for_actor("hollowmere-mender", FALLBACK_PATH, "x")
	assert_str(str(route["title"])).is_equal(QuestRegistry.INSTRUMENT_STAKE.dialogue_title)
	assert_bool(RoarReadings.is_open(RoarReadings.HOLLOWMERE)).is_true()


func test_gaath_exposes_the_first_wrong_reading_and_only_one() -> void:
	_measure_the_roar()
	RoarReadings.record(RoarReadings.LONG_VERGE, true)
	RoarReadings.record(RoarReadings.KESSELFORD, false)
	RoarReadings.record(RoarReadings.HOLLOWMERE, false)
	assert_bool(QuestRegistry.flags_met(QuestRegistry.UNANSWERED_ROAR)).override_failure_message(
		"the ruling opened before the measure was carried back"
	).is_false()

	assert_bool(QuestRegistry.carry_roar_measure()).is_true()
	assert_str(String(RoarReadings.exposed())).is_equal("kesselford")
	assert_str(QuestRegistry.roar_reading_exposed()).is_equal("kesselford")
	# The mere's reading stays wrong and unspoken.
	assert_str(RoarReadings.state(RoarReadings.HOLLOWMERE)).is_equal(RoarReadings.HELD_WRONG)
	assert_bool(QuestRegistry.flags_met(QuestRegistry.UNANSWERED_ROAR)).is_true()
	assert_bool(QuestRegistry.carry_roar_measure()).override_failure_message(
		"the read-back ran twice"
	).is_false()


## Owner, 2026-12-21: the exposure costs one step of Trial Council standing, once per exposure,
## however many readings were wrong, written through the ledger's append API.
func test_the_exposure_costs_one_step_of_trial_council_standing_once() -> void:
	_measure_the_roar()
	RoarReadings.record(RoarReadings.LONG_VERGE, false)
	RoarReadings.record(RoarReadings.KESSELFORD, false)
	assert_float(Reputation.standing(FactionIds.TRIAL_COUNCIL)).override_failure_message(
		"a wrong reading cost standing before anyone heard it"
	).is_equal(0.0)

	assert_bool(QuestRegistry.carry_roar_measure()).is_true()
	var events := Reputation.events_for(FactionIds.TRIAL_COUNCIL)
	assert_int(events.size()).override_failure_message(
		"two wrong readings were charged as two exposures"
	).is_equal(1)
	assert_float(events[0].delta).is_equal(RoarReadings.EXPOSURE_STANDING_DELTA)
	assert_float(RoarReadings.EXPOSURE_STANDING_DELTA).is_less(0.0)
	assert_str(events[0].actor).is_equal("player")
	assert_str(events[0].cause).is_equal(RoarReadings.EXPOSURE_CAUSE)
	assert_float(Reputation.standing(FactionIds.TRIAL_COUNCIL)).is_equal(
		RoarReadings.EXPOSURE_STANDING_DELTA
	)

	assert_bool(QuestRegistry.carry_roar_measure()).is_false()
	assert_int(Reputation.events_for(FactionIds.TRIAL_COUNCIL).size()).override_failure_message(
		"a second read-back charged the exposure again"
	).is_equal(1)


func test_no_exposure_costs_no_standing() -> void:
	_measure_the_roar()
	RoarReadings.record(RoarReadings.LONG_VERGE, true)
	assert_bool(QuestRegistry.carry_roar_measure()).is_true()
	assert_str(String(RoarReadings.exposed())).is_empty()
	assert_int(Reputation.event_count()).is_equal(0)


func test_nothing_is_exposed_when_every_held_reading_is_true_or_none_is_held() -> void:
	_measure_the_roar()
	RoarReadings.record(RoarReadings.HOLLOWMERE, true)
	assert_bool(RoarReadings.carry()).is_true()
	assert_str(String(RoarReadings.exposed())).is_empty()

	before_test()
	_measure_the_roar()
	assert_bool(RoarReadings.carry()).override_failure_message(
		"a player holding no reading could not finish the chapter"
	).is_true()
	assert_int(RoarReadings.held_count()).is_equal(0)
	assert_str(String(RoarReadings.exposed())).is_empty()
	assert_bool(QuestRegistry.resolve_unanswered_roar("seal-the-measure")).is_true()


func test_gaaths_read_back_names_the_wrong_number_in_front_of_the_benches() -> void:
	_measure_the_roar()
	RoarReadings.record(RoarReadings.LONG_VERGE, false)
	RoarReadings.record(RoarReadings.KESSELFORD, true)
	var resource := load(ROAR_DIALOGUE) as DialogueResource
	var spoken := await _speak_until_responses(resource, "start", "what I set beside it")
	var joined := "\n".join(spoken)
	assert_str(joined).contains("Benches. Quiet. This is read once.")
	assert_str(joined).contains("The Long Verge. Two fresh bands since the thaw.")
	assert_str(joined).contains("Kesselford. Nine safe hours a day.")
	assert_str(joined).contains("Hollowmere. No count.")
	assert_str(joined).contains("Five bands, not two.")
	assert_str(joined).contains("It is worse the further you go from the forges.")
	assert_bool(QuestRegistry.flags_met(QuestRegistry.UNANSWERED_ROAR)).is_true()


func test_the_set_piece_bridge_holds_the_mere_until_its_encounter_is_won() -> void:
	_measure_the_roar()
	assert_bool(RoarReadings.is_open(RoarReadings.HOLLOWMERE)).override_failure_message(
		"with no set-piece authored the mere must be open"
	).is_true()
	RoarReadings.set_piece_3_encounter = &"bog-wight"
	assert_bool(RoarReadings.is_open(RoarReadings.HOLLOWMERE)).is_false()
	assert_bool(RoarReadings.is_open(RoarReadings.LONG_VERGE)).is_true()
	GameState.set_flag(EncounterCatalog.defeated_flag(&"bog-wight"), true)
	assert_bool(RoarReadings.is_open(RoarReadings.HOLLOWMERE)).is_true()


func test_the_extended_chapter_recaps_at_the_roar_and_the_base_one_at_the_muster() -> void:
	GameState.set_flag("prototype_extended_content", true)
	GameState.set_flag("chapter_one_resolution", "hold-both")
	assert_bool(ChapterOneProgress.awaiting_recap()).override_failure_message(
		"the extended chapter still recaps at the Broken Muster"
	).is_false()
	GameState.set_flag("chapter_roar_resolution", "seal-the-measure")
	assert_bool(ChapterOneProgress.awaiting_recap()).is_true()
	GameState.set_flag("chapter_one_free_roam", true)
	assert_bool(ChapterOneProgress.awaiting_recap()).is_false()

	GameState.flags.clear()
	GameState.set_flag("prototype_extended_content", false)
	GameState.set_flag("chapter_one_resolution", "hold-both")
	assert_bool(ChapterOneProgress.awaiting_recap()).override_failure_message(
		"the base chapter (Gate T-6's build) lost its recap at the Muster"
	).is_true()


func test_after_the_deep_trial_the_chapter_points_at_the_roar() -> void:
	GameState.set_flag("prototype_extended_content", true)
	GameState.set_flag("chapter_one_resolution", "hold-both")
	QuestSystem.completed.add_quest(QuestRegistry.DORTHKOR_ROAD)
	GameState.set_flag("deep_trial_resolution", "seal-the-ledge")
	assert_int(ChapterOneProgress.current_stage()).is_equal(ChapterOneProgress.Stage.ROAR_OFFER)
	assert_str(ChapterOneProgress.objective()).is_equal(ChapterOneProgress.ROAR_OFFER_OBJECTIVE)

	QuestRegistry.offer(QuestRegistry.UNANSWERED_ROAR)
	assert_int(ChapterOneProgress.current_stage()).is_equal(ChapterOneProgress.Stage.ROAR)
	assert_str(ChapterOneProgress.objective()).is_equal("Take the Council's measure of the Hammer Roar.")
	GameState.set_flag("chapter_roar_measured", true)
	QuestRegistry.UNANSWERED_ROAR.update()
	assert_str(ChapterOneProgress.objective()).contains("the Long Verge cairns")

	QuestRegistry.carry_roar_measure()
	assert_bool(QuestRegistry.resolve_unanswered_roar("carry-it-yourself")).is_true()
	assert_int(ChapterOneProgress.current_stage()).is_equal(ChapterOneProgress.Stage.ROAR_COMPLETE)
	GameState.set_flag("chapter_one_free_roam", true)
	assert_int(ChapterOneProgress.current_stage()).is_equal(ChapterOneProgress.Stage.FREE_ROAM)


func _configure_skill(skill: String, advancement: float) -> void:
	var member := GameState.protagonist()
	for attribute: String in member.attributes:
		member.attributes[attribute] = 0
	member.skill_tiers[skill] = "untrained"
	member.skill_percentages[skill] = advancement


func _successful_seed() -> int:
	var probe := RandomNumberGenerator.new()
	for candidate in range(1, 1000):
		probe.seed = candidate
		if probe.randi_range(1, 100) <= 95:
			return candidate
	return 1


func _line_with_responses(resource: DialogueResource, title: String) -> DialogueLine:
	var line: DialogueLine = await DialogueManager.get_next_dialogue_line(resource, title)
	var steps := 0
	while line != null and line.responses.is_empty() and steps < 20:
		if line.next_id.is_empty():
			break
		line = await DialogueManager.get_next_dialogue_line(resource, line.next_id)
		steps += 1
	return line


## Picks the allowed response containing `text` at `title`; returns the next line that has
## responses, or the last line reached.
func _choose(resource: DialogueResource, title: String, text: String) -> DialogueLine:
	var line := await _line_with_responses(resource, title)
	assert_object(line).is_not_null()
	for response: DialogueResponse in line.responses:
		if response.is_allowed and response.text.contains(text):
			return await DialogueManager.get_next_dialogue_line(resource, response.next_id)
	fail("No allowed response containing '%s' at '%s'." % [text, title])
	return null


## Chooses `text` and collects every spoken line until the next choice.
func _speak_until_responses(resource: DialogueResource, title: String, text: String) -> PackedStringArray:
	var spoken := PackedStringArray()
	var line := await _choose(resource, title, text)
	var steps := 0
	while line != null and steps < 40:
		spoken.append(line.text)
		if not line.responses.is_empty() or line.next_id.is_empty():
			break
		line = await DialogueManager.get_next_dialogue_line(resource, line.next_id)
		steps += 1
	return spoken
