extends GdUnitTestSuite
## Audit L3: a save carries quest progress. The objectives and flags a quest is authored with
## stay the resource's, so a save made before a content fix cannot undo it.


func test_an_old_row_cannot_rewrite_a_flag_quest() -> void:
	var quest := QuestRegistry.DORTHKOR_ROAD.duplicate() as FlagQuest
	var flags := quest.required_flags.duplicate()
	var objective := quest.quest_objective
	quest.deserialize({
		"required_flags": PackedStringArray(["stale_flag"]),
		"quest_objective": "Stale objective.",
		"objective_completed": true,
		"current_stage": 1,
	})
	assert_array(quest.required_flags).is_equal(flags)
	assert_str(quest.quest_objective).is_equal(objective)
	assert_bool(quest.objective_completed).is_true()
	assert_int(quest.current_stage).is_equal(1)


func test_an_old_row_cannot_rewrite_a_fetch_quest() -> void:
	var quest := QuestRegistry.LOAMROOT_SPRIGS.duplicate() as FetchQuest
	var amount := quest.required_amount
	quest.deserialize({"required_amount": amount + 7, "objective_completed": true})
	assert_int(quest.required_amount).is_equal(amount)
	assert_bool(quest.objective_completed).is_true()


func test_both_types_write_progress_only() -> void:
	assert_array(QuestRegistry.DORTHKOR_ROAD.serialize().keys().map(
		func(key: Variant) -> String: return str(key)
	)).contains_exactly_in_any_order(["objective_completed", "current_stage"])
	assert_array(QuestRegistry.LOAMROOT_SPRIGS.serialize().keys().map(
		func(key: Variant) -> String: return str(key)
	)).contains_exactly_in_any_order(["objective_completed"])
