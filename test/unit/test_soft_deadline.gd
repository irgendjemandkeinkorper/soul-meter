extends GdUnitTestSuite
## #732 soft deadlines (docs/design/world-travel-2026-12-21.md §3.2), proven on fixture quests.
## No shipped quest carries one: the owner confirms each.

const SharedStateSnapshot := preload("res://test/helpers/shared_state_snapshot.gd")
const FACTION := "iron-companies"

var _state: Dictionary
var _clock: Dictionary


func before_test() -> void:
	_state = SharedStateSnapshot.capture()
	_clock = WorldClock.to_dict()
	GameState.flags.clear()
	Reputation.from_dict({})
	QuestRegistry.reset()
	WorldClock.reset()


func after_test() -> void:
	QuestRegistry.clear_runtime_quests()
	SharedStateSnapshot.restore(_state)
	WorldClock.from_dict(_clock)
	UIManager.reset_reward_reveals()


func test_no_shipped_quest_has_a_deadline_and_their_saves_keep_their_shape() -> void:
	for quest: Quest in QuestRegistry.known_quests():
		if quest is FlagQuest:
			assert_int((quest as FlagQuest).soft_deadline_days).is_zero()
			assert_array(quest.serialize().keys()).contains_exactly_in_any_order(
				["objective_completed", "current_stage"])
	QuestRegistry.offer(QuestRegistry.FIELD_DEBT)
	_pass_days(30)
	assert_bool(QuestRegistry.is_active(QuestRegistry.FIELD_DEBT)).is_true()
	assert_bool(QuestRegistry.FIELD_DEBT.lapsed).is_false()


func test_a_quest_lapses_only_after_its_whole_days_and_goes_on_worse() -> void:
	var quest := _fixture(2, false)
	WorldClock.advance("test")
	QuestRegistry.offer(quest)
	_pass_days(2)
	assert_bool(quest.lapsed).is_false()
	assert_float(Reputation.standing(FACTION)).is_zero()

	_pass_days(1)

	assert_bool(quest.lapsed).is_true()
	assert_bool(QuestRegistry.is_active(quest)).is_true()
	assert_bool(GameState.flag_is_true("fixture_recruit_gone")).is_true()
	assert_float(Reputation.standing(FACTION)).is_equal(-3.0)
	_pass_days(5)
	assert_float(Reputation.standing(FACTION)).is_equal(-3.0)
	# Still completable.
	GameState.set_flag("fixture_found", true)
	assert_bool(QuestRegistry.resolve_side_quest(quest, &"one")).is_true()
	assert_bool(QuestRegistry.is_done(quest)).is_true()


func test_a_quest_may_close_with_its_worse_ending_and_pays_nothing() -> void:
	var member := PartyMember.new()
	member.id = "deadline-test"
	GameState.set_party([member] as Array[PartyMember])
	var quest := _fixture(1, true)
	QuestRegistry.offer(quest)
	_pass_days(2)
	assert_bool(QuestRegistry.is_active(quest)).is_false()
	assert_bool(QuestRegistry.is_done(quest)).is_true()
	assert_int(member.xp).is_zero()
	assert_str(QuestRegistry.resolution_record(quest)["label"]).is_equal("The recruit is gone.")
	assert_array(QuestRegistry.completed_side_quests()).not_contains([quest])


func test_finishing_in_time_never_lapses() -> void:
	var quest := _fixture(1, false)
	QuestRegistry.offer(quest)
	GameState.set_flag("fixture_found", true)
	QuestRegistry.resolve_side_quest(quest, &"one")
	_pass_days(4)
	assert_bool(quest.lapsed).is_false()
	assert_bool(GameState.flags.has("fixture_recruit_gone")).is_false()


func test_the_chapter_story_never_lapses() -> void:
	for quest: Quest in QuestRegistry.STORY_QUESTS:
		var story := quest as FlagQuest
		QuestRegistry.offer(story)
		story.soft_deadline_days = 1
		story.lapsed_closes = true
	_pass_days(6)
	for quest: Quest in QuestRegistry.STORY_QUESTS:
		var story := quest as FlagQuest
		assert_bool(story.lapsed).is_false()
		assert_bool(QuestRegistry.is_active(story)).is_true()
		story.soft_deadline_days = 0
		story.lapsed_closes = false


func test_the_day_and_the_lapse_survive_a_save() -> void:
	var quest := _fixture(3, false)
	QuestRegistry.offer(quest)
	_pass_days(2)
	var saved: Dictionary = bytes_to_var(var_to_bytes(QuestRegistry.to_dict()))
	QuestRegistry.reset()
	assert_int(quest.taken_up_day).is_equal(-1)
	QuestRegistry.from_dict(saved)
	assert_int(quest.taken_up_day).is_zero()
	_pass_days(2)
	assert_bool(quest.lapsed).is_true()
	saved = bytes_to_var(var_to_bytes(QuestRegistry.to_dict()))
	QuestRegistry.reset()
	assert_bool(quest.lapsed).is_false()
	QuestRegistry.from_dict(saved)
	assert_bool(quest.lapsed).is_true()


## A save from before the quest had a deadline counts from the first day it is played.
func test_an_old_save_gets_the_full_days_from_its_next_dawn() -> void:
	_pass_days(40)
	var quest := _fixture(2, false)
	QuestRegistry.offer(quest)
	var saved: Dictionary = QuestRegistry.to_dict()
	saved["active"][0]["data"].erase("taken_up_day")
	saved["active"][0]["data"].erase("lapsed")
	QuestRegistry.from_dict(bytes_to_var(var_to_bytes(saved)))
	_pass_days(2)
	assert_bool(quest.lapsed).is_false()
	_pass_days(1)
	assert_bool(quest.lapsed).is_true()


func test_the_journal_says_something_waits_and_never_counts() -> void:
	var quest := _fixture(3, false)
	QuestRegistry.offer(quest)
	var line := await _journal_line(quest)
	assert_str(line).is_equal("The recruit will not wait long.")
	quest.soft_deadline_line = ""
	line = await _journal_line(quest)
	assert_str(line).is_equal(FlagQuest.DEFAULT_WAITING_LINE)
	for digit: String in "0123456789":
		assert_bool(line.contains(digit)).is_false()
	_pass_days(4)
	assert_str(await _journal_line(quest)).is_equal("The recruit is gone.")


func _journal_line(quest: Quest) -> String:
	var journal := auto_free((load("res://ui/screens/journal.tscn") as PackedScene).instantiate()) as Control
	add_child(journal)
	await get_tree().process_frame
	var entry := journal.find_child("Quest%d" % quest.id, true, false)
	var label := entry.find_child("QuestWaiting", true, false) as Label
	return label.text if label != null else ""


func _pass_days(days: int) -> void:
	for _phase: int in days * WorldClock.PHASES.size():
		WorldClock.advance("test")


func _fixture(days: int, closes: bool) -> DomSideQuest:
	var quest := DomSideQuest.new()
	quest.stable_id = "test/side/waiting-recruit"
	quest.id = StableIds.runtime_quest_id(quest.stable_id)
	quest.quest_name = "The Waiting Recruit"
	quest.required_flags = ["fixture_found"]
	quest.objectives = ["Find the recruit."]
	quest.resolution_flag = "fixture_resolution"
	quest.outcome_ids = ["one", "two"]
	quest.outcome_labels = ["One.", "Two."]
	quest.outcome_faction_ids = [FACTION, FACTION]
	quest.outcome_reputation_deltas = [1.0, 2.0]
	quest.outcome_causes = ["One", "Two"]
	quest.outcome_readbacks = ["One.", "Two."]
	quest.soft_deadline_days = days
	quest.soft_deadline_line = "The recruit will not wait long."
	quest.lapsed_closes = closes
	quest.lapsed_flag = "fixture_recruit_gone"
	quest.lapsed_line = "The recruit is gone."
	quest.lapsed_faction_id = FACTION
	quest.lapsed_reputation_delta = -3.0
	quest.lapsed_cause = "Left the recruit waiting"
	assert_bool(QuestRegistry.replace_runtime_quests([quest] as Array[DomSideQuest])).is_true()
	return quest
