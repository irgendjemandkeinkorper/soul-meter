extends GdUnitTestSuite
## #613: Serai-Lun's reaction to spared and finished surrenders, spoken at the next rest.

const DIALOGUE: DialogueResource = preload("res://dialogue/companions/serai_lun.dialogue")

var _state_before: Dictionary
var _quests_before: Dictionary


func before_test() -> void:
	_state_before = GameState.to_dict().duplicate(true)
	_quests_before = QuestRegistry.to_dict().duplicate(true)
	GameState.flags.clear()
	GameState.surrender_outcomes.clear()
	_travel_with(["serai-lun"])


func after_test() -> void:
	UIManager.close_all()
	for child: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if child.scene_file_path == "res://ui/dialogue/dialogue_balloon.tscn":
			child.queue_free()
	GameState.from_dict(_state_before)
	QuestRegistry.reset()
	QuestRegistry.from_dict(_quests_before)


func _travel_with(companion_ids: Array[String]) -> void:
	var members: Array[PartyMember] = []
	for id: String in ["vex"] + companion_ids:
		var member := PartyMember.new()
		member.id = id
		member.display_name = id
		member.max_hp = 20
		member.hp = 5
		members.append(member)
	GameState.set_party(members)


func _resolve(outcomes: Array[String]) -> void:
	for outcome: String in outcomes:
		GameState.record_surrender_outcome(outcome, "gnaal-rift-scavenger", "Scavenger", "road")


## Plays `title`, taking response `choice` at the first menu; returns every line she says.
func _play(title: String, choice: int = 0) -> PackedStringArray:
	var said := PackedStringArray()
	var line: DialogueLine = await DIALOGUE.get_next_dialogue_line(title)
	while line != null:
		said.append(line.text)
		if line.responses.is_empty():
			line = await DIALOGUE.get_next_dialogue_line(line.next_id)
		else:
			line = await DIALOGUE.get_next_dialogue_line(line.responses[choice].next_id)
	return said


func test_she_says_nothing_until_a_pattern_forms() -> void:
	assert_str(CompanionRestTalk.pending()).is_empty()
	_resolve(["finished", "finished"])
	assert_str(CompanionRestTalk.pending()).is_empty()
	_resolve(["finished"])
	assert_str(CompanionRestTalk.pending()).is_equal("rest_finished")


func test_sparing_everyone_is_a_tally_and_one_finish_is_not() -> void:
	_resolve(["spared", "spared", "spared"])
	assert_str(CompanionRestTalk.pending()).is_equal("rest_tally")
	_resolve(["finished"])
	assert_str(CompanionRestTalk.pending()).is_equal("rest_finished")


func test_only_serai_travelling_with_the_party_speaks() -> void:
	_travel_with(["old-grumbrand"])
	_resolve(["spared", "spared", "spared"])
	assert_str(CompanionRestTalk.pending()).is_empty()


func test_each_reaction_records_itself_and_the_reply_and_never_repeats() -> void:
	for case: Array in [
		["spared", CompanionRestTalk.TALLY, ["they_lived", "tell_me"]],
		["finished", CompanionRestTalk.FINISHED, ["they_would_have", "i_know"]],
	]:
		for choice: int in 2:
			GameState.flags.clear()
			GameState.surrender_outcomes.clear()
			_resolve([case[0], case[0], case[0]])
			var said := await _play(CompanionRestTalk.pending(), choice)
			assert_int(said.size()).is_greater_equal(2)
			assert_str(GameState.get_flag(CompanionRestTalk.REACTION_FLAG)).is_equal(case[1])
			assert_str(GameState.get_flag("serai_mercy_reply")).is_equal(case[2][choice])
			assert_str(CompanionRestTalk.pending()).is_empty()
			_resolve(["finished", "spared"])
			assert_str(CompanionRestTalk.pending()).is_empty()


func test_the_reaction_survives_a_save_and_reads_back_in_her_own_talk() -> void:
	for case: Array in [["spared", "rest_tally"], ["finished", "rest_finished"]]:
		GameState.flags.clear()
		GameState.surrender_outcomes.clear()
		assert_int(await _offered("About what you said")).is_equal(0)
		_resolve([case[0], case[0], case[0]])
		await _play(case[1])
		# SaveGame stores the payload as a binary Variant.
		var saved: Dictionary = bytes_to_var(var_to_bytes(GameState.to_dict()))
		GameState.flags.clear()
		assert_bool(GameState.from_dict(saved)).is_true()
		assert_str(CompanionRestTalk.pending()).is_empty()
		assert_int(await _offered("About what you said")).is_equal(1)
		assert_bool(GameState.companions().any(
			func(member: PartyMember) -> bool: return member.id == "serai-lun"
		)).is_true()


## How many of her hub's allowed replies contain `text`.
func _offered(text: String) -> int:
	var line: DialogueLine = await DIALOGUE.get_next_dialogue_line("hub")
	return line.responses.filter(func(response: DialogueResponse) -> bool:
		return response.is_allowed and response.text.contains(text)).size()


func test_an_inn_rest_opens_her_talk_once_and_leaves_the_tavern() -> void:
	_resolve(["spared", "spared", "spared"])
	GameState.set_gp(100)
	var tavern := UIManager.open(load("res://ui/screens/tavern.tscn")) as Control
	await get_tree().process_frame
	tavern.call("_on_rest")
	for _frame: int in 4:
		await get_tree().process_frame
	assert_str(GameState.get_flag(CompanionRestTalk.REACTION_FLAG, "")).is_equal(CompanionRestTalk.TALLY)
	assert_bool(UIManager.is_open()).is_false()


func test_an_inn_rest_that_heals_no_one_opens_nothing() -> void:
	_resolve(["spared", "spared", "spared"])
	GameState.set_gp(0)
	var tavern := UIManager.open(load("res://ui/screens/tavern.tscn")) as Control
	await get_tree().process_frame
	tavern.call("_on_rest")
	await get_tree().process_frame
	assert_str(GameState.get_flag(CompanionRestTalk.REACTION_FLAG, "")).is_empty()
	assert_bool(UIManager.is_open()).is_true()


## Owner item 90 (a), 2026-12-22: her quest may not praise a leader who finished someone kneeling.
func test_her_quest_does_not_praise_a_leader_who_finished_someone_kneeling() -> void:
	for case: Array in [[[], false], [["spared"], false], [["spared", "finished"], true]]:
		GameState.surrender_outcomes.clear()
		var outcomes: Array[String] = []
		outcomes.assign(case[0])
		_resolve(outcomes)
		QuestRegistry.reset()
		QuestRegistry.offer(QuestRegistry.SERAI_LUN_QUEST)
		var said := await _quest_lines()
		assert_bool(said.contains("You haven't blurred it either")).is_equal(not case[1])
		assert_bool(said.contains("You blurred it")).is_equal(case[1])


## What she says after "What line are you watching?", up to the reply menu.
func _quest_lines() -> String:
	var line: DialogueLine = await DIALOGUE.get_next_dialogue_line("hub")
	var asked := line.responses.filter(func(response: DialogueResponse) -> bool:
		return response.is_allowed and response.text.contains("What line are you watching"))
	assert_int(asked.size()).is_equal(1)
	line = await DIALOGUE.get_next_dialogue_line(asked[0].next_id)
	var said := PackedStringArray([line.text])
	while line.responses.is_empty():
		line = await DIALOGUE.get_next_dialogue_line(line.next_id)
		said.append(line.text)
	assert_int(line.responses.size()).is_equal(2)
	return "\n".join(said)
