extends GdUnitTestSuite
## #594 (P2.1), owner item 42, approved 2026-12-28: eleven side-quest routes paid for in Soul. Each
## is always listed, shows its price before the choice, and pays exactly that once.

const DOM_DIALOGUE := "res://dialogue/dom_side_quests.dialogue"
## stable id -> [outcome, tree, cost]. Adding or repricing one is an owner ruling, not a data edit.
const ROUTES := {
	"dom/side/dishonest-casks": ["bind-the-seals", "definition", 6.0],
	"dom/side/ash-in-the-rain": ["honest-water", "paradox", 8.0],
	"dom/side/fifth-echo": ["name-the-fifth", "definition", 4.0],
	"dom/side/last-safe-course": ["tilt-the-mouth", "paradox", 10.0],
	"dom/side/living-tag": ["let-the-name-through", "paradox", 6.0],
	"dom/side/marching-knots": ["two-nets", "paradox", 4.0],
	"dom/side/rainbound-register": ["both-columns", "paradox", 6.0],
	"dom/side/smoothed-weights": ["your-verdict", "definition", 6.0],
	"dom/side/unclaimed-bed": ["make-them-say-it", "definition", 4.0],
	"dom/side/cold-bowl": ["hold-the-place", "definition", 6.0],
	"hollowmere/side/instrument-stake": ["bind-the-corner", "definition", 10.0],
}

var _game_before: Dictionary
var _reputation_before: Dictionary
var _quests_before: Dictionary


func before_test() -> void:
	_game_before = GameState.to_dict().duplicate(true)
	_reputation_before = Reputation.to_dict().duplicate(true)
	_quests_before = QuestRegistry.to_dict().duplicate(true)


func after_test() -> void:
	GameState.from_dict(_game_before)
	Reputation.from_dict(_reputation_before)
	QuestRegistry.reset()
	QuestRegistry.from_dict(_quests_before)
	UIManager.reset_reward_reveals()


func _quests() -> Array[DomSideQuest]:
	var found: Array[DomSideQuest] = []
	found.assign(QuestRegistry.DOM_SIDE_QUESTS)
	found.append(QuestRegistry.INSTRUMENT_STAKE)
	return found


func _fresh(soul: float) -> void:
	QuestRegistry.reset()
	GameState.flags.clear()
	Reputation.from_dict({})
	GameState.tree_lean = {}
	GameState.set_soul_meter_with_cause(soul, "test")


func _hub(quest: DomSideQuest) -> DialogueLine:
	var resource: DialogueResource = load(quest.dialogue_path if not quest.dialogue_path.is_empty() else DOM_DIALOGUE)
	return await resource.get_next_dialogue_line(quest.dialogue_title + "_hub")


func _response(line: DialogueLine, text: String) -> DialogueResponse:
	for response: DialogueResponse in line.responses:
		if response.text.trim_prefix("\"").trim_suffix("\"") == text and response.is_allowed:
			return response
	return null


func test_exactly_the_approved_routes_exist() -> void:
	var found := {}
	for quest: DomSideQuest in _quests():
		assert_bool(quest.has_complete_outcome_schema()).override_failure_message(quest.stable_id).is_true()
		for index: int in quest.outcome_count():
			var outcome := quest.outcome_for(quest.outcome_ids[index])
			var tree := DomSideQuest.tree_of(outcome["tags"])
			if tree.is_empty():
				continue
			found[quest.stable_id] = [outcome["id"], tree, -float(outcome["soul_delta"])]
			assert_str(str(outcome["faction_id"])).is_empty()
			assert_float(float(outcome["reputation_delta"])).is_zero()
			assert_array(outcome["restores_agreement"]).is_empty()
	assert_dict(found).is_equal(ROUTES)


## The chosen line, its price, the Soul log, the tally and the read-back, through live dialogue.
func test_every_route_shows_its_price_and_pays_it_once() -> void:
	for quest: DomSideQuest in _quests():
		var route: Array = ROUTES[quest.stable_id]
		var outcome := quest.outcome_for(route[0])
		var cost: float = route[2]
		_fresh(50.0)
		assert_bool(QuestRegistry.offer_side_quest(quest)).is_true()
		for flag: String in quest.required_flags:
			GameState.set_flag(flag, true)
		var line := await _hub(quest)
		var response := _response(line, str(outcome["label"]))
		assert_object(response).override_failure_message("%s does not list its route" % quest.stable_id).is_not_null()
		if response == null:
			continue
		var resource: DialogueResource = load(quest.dialogue_path if not quest.dialogue_path.is_empty() else DOM_DIALOGUE)
		assert_str(DialogueChoiceInfo.chips_text(DialogueChoiceInfo.effects(resource, response))) \
			.override_failure_message(quest.stable_id).is_equal("SOUL −%d" % roundi(cost))
		assert_str(DialogueChoiceInfo.check_skill(resource, response)).is_empty()
		var consequence := DialogueChoiceInfo.tag_value(response.tags, "consequence")
		assert_str(consequence).override_failure_message("%s loses its chip line" % quest.stable_id).ends_with(".")

		var rows_before := GameState.soul_log.size()
		var reply: DialogueLine = await resource.get_next_dialogue_line(response.next_id)
		assert_object(reply).is_not_null()
		assert_str(str(GameState.get_flag(quest.resolution_flag))).is_equal(route[0])
		assert_float(GameState.soul_meter).is_equal(50.0 - cost)
		assert_int(GameState.soul_log.size()).is_equal(rows_before + 1)
		assert_str(str(GameState.soul_log.back()["cause"])).is_equal("quest:%s:%s" % [quest.id, route[0]])
		assert_dict(GameState.tree_lean).is_equal({route[1]: 1})
		assert_int((Reputation.to_dict()["log"] as Array).size()).is_zero()
		assert_bool(QuestRegistry.resolve_side_quest(quest, route[0])).is_false()
		assert_float(GameState.soul_meter).is_equal(50.0 - cost)

		var heard := false
		for back: DialogueResponse in (await _hub(quest)).responses:
			if back.is_allowed:
				var said: DialogueLine = await resource.get_next_dialogue_line(back.next_id)
				heard = heard or (said != null and said.text == str(outcome["readback"]))
		assert_bool(heard).override_failure_message("%s has no read-back" % quest.stable_id).is_true()


## Reaching zero this way is legal (ruling 5: Hollow is the price); it never goes below.
func test_a_route_can_empty_the_gauge() -> void:
	_fresh(3.0)
	var quest := QuestRegistry.INSTRUMENT_STAKE
	QuestRegistry.offer_side_quest(quest)
	for flag: String in quest.required_flags:
		GameState.set_flag(flag, true)
	assert_bool(QuestRegistry.resolve_side_quest(quest, &"bind-the-corner")).is_true()
	assert_float(GameState.soul_meter).is_zero()
	assert_bool(GameState.is_hollowing()).is_true()


func test_the_tally_survives_a_save_and_old_saves_start_at_none() -> void:
	GameState.tree_lean = {}
	GameState.lean_toward("paradox")
	GameState.lean_toward("paradox")
	GameState.lean_toward("definition")
	var saved := GameState.to_dict().duplicate(true)
	GameState.tree_lean = {}
	assert_bool(GameState.from_dict(saved)).is_true()
	assert_dict(GameState.tree_lean).is_equal({"paradox": 2, "definition": 1})
	saved.erase("tree_lean")
	assert_bool(GameState.from_dict(saved)).is_true()
	assert_dict(GameState.tree_lean).is_empty()


func test_the_schema_refuses_a_malformed_route() -> void:
	var quest := QuestRegistry.DISHONEST_CASKS.duplicate(true) as DomSideQuest
	assert_bool(quest.has_valid_reward_schema()).is_true()
	quest.outcome_soul_deltas[2] = 6.0
	assert_bool(quest.has_valid_reward_schema()).override_failure_message("a route that pays Soul").is_false()
	quest.outcome_soul_deltas[2] = -6.0
	quest.outcome_tags[2] = PackedStringArray(["paradox", "definition"])
	assert_bool(quest.has_valid_reward_schema()).override_failure_message("two trees").is_false()
	quest.outcome_tags[2] = PackedStringArray()
	assert_bool(quest.has_valid_reward_schema()).override_failure_message("an untagged cost").is_false()
