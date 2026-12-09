extends GdUnitTestSuite
## Quest-trigger read-backs (#246 rule): a flag a check or a question writes is
## heard back somewhere in the world. These three were written into silence
## until 2026-10-19; `tools/quest_audit.gd` lists them under orphaned_flags
## again the day one of these routes is removed.

const SharedStateSnapshot := preload("res://test/helpers/shared_state_snapshot.gd")
## Leak report 2026-12-09: the shared state this suite found, put back when it ends.
var _shared_state_at_start: Dictionary = {}

const COUNCIL_ELDER := "res://dialogue/council_elder.dialogue"
const TOMA := "res://dialogue/toma_reedhand.dialogue"
const MARSHAL := "res://dialogue/marshal_coiljaw.dialogue"
const IRIS := "res://dialogue/iris_illepah.dialogue"

const FAME := "res://dialogue/dom_fame_reactions.dialogue"

const HADRIK := "res://dialogue/hadrik_vale.dialogue"
var _flags_before: Dictionary


func before_test() -> void:
	_flags_before = GameState.flags.duplicate(true)
	GameState.flags.clear()
	QuestRegistry.reset()


func after_test() -> void:
	GameState.flags = _flags_before
	QuestRegistry.reset()


func test_gaath_hears_back_whether_the_charge_was_understood() -> void:
	QuestSystem.completed.add_quest(QuestRegistry.DORTHKOR_ROAD)
	var resource := load(COUNCIL_ELDER) as DialogueResource

	GameState.set_flag("chapter_council_charge_understood", true)
	var understood := await _line_after(resource, "charge", "The Dorthkor charge is finished.")
	assert_str(understood.text).contains("You asked what truth mattered")

	GameState.set_flag("chapter_council_charge_understood", false)
	var plain := await _line_after(resource, "charge", "The Dorthkor charge is finished.")
	assert_str(plain.text).contains("the benches will argue")
	assert_str(plain.text).not_contains("You asked what truth mattered")


func test_toma_hears_back_whether_the_shrine_was_asked_about() -> void:
	var resource := load(TOMA) as DialogueResource
	GameState.set_flag("dom_shrine_visited", true)

	GameState.set_flag("dom_shrine_asked", true)
	var asked := await _line_after(resource, "hub", "I left a word at the shrine.")
	assert_str(asked.text).contains("You asked what it remembers first")

	GameState.set_flag("dom_shrine_asked", false)
	var unasked := await _line_after(resource, "hub", "I left a word at the shrine.")
	assert_str(unasked.text).contains("Without asking what it remembers?")


func test_marshal_reads_the_muster_cause_back_from_the_roll() -> void:
	var resource := load(MARSHAL) as DialogueResource
	var before_report := await _allowed_response(resource, "hub", "How will the roll record")
	assert_object(before_report).is_null()

	GameState.set_flag("reported_bloodbellow", true)
	GameState.set_flag("dorthkor_muster_cause", "Destroyed the Bloodbellow by force")
	var line := await _line_after(resource, "hub", "How will the roll record")
	assert_str(line.text).contains("Destroyed the Bloodbellow by force")
	assert_str(line.text).not_contains("{{")


func test_marshal_reads_the_field_debt_reward_back() -> void:
	var resource := load(MARSHAL) as DialogueResource
	var before_done := await _allowed_response(resource, "hub", "What did the field proof buy")
	assert_object(before_done).is_null()

	# Done implies the flag: resolve_field_debt / FetchQuest.complete write it in the
	# same call, so "done, no flag" is not a state the game produces and is not probed.
	QuestSystem.completed.add_quest(QuestRegistry.FIELD_DEBT)

	var expected := {
		"companies": "road roster",
		"seeders": "night in the grove",
		"registry": "numbered drawer",
		"balance": "same small entry",
	}
	for reward_id: String in expected:
		GameState.set_flag("field_debt_reward", reward_id)
		var line := await _line_after(resource, "hub", "What did the field proof buy")
		assert_str(line.text).override_failure_message(
			"field_debt_reward=%s heard back the wrong ledger" % reward_id
		).contains(expected[reward_id])


func test_iris_reads_the_loamroot_resolution_back() -> void:
	var resource := load(IRIS) as DialogueResource
	var before_done := await _allowed_response(resource, "hub", "How are the sprigs?")
	assert_object(before_done).is_null()

	# Done implies the flag: resolve_field_debt / FetchQuest.complete write it in the
	# same call, so "done, no flag" is not a state the game produces and is not probed.
	QuestSystem.completed.add_quest(QuestRegistry.LOAMROOT_SPRIGS)

	var expected := {
		"returned": "Rooted where they were meant to be",
		"communion": "a beat after the others",
		"registry": "three holes past the treeline",
	}
	for resolution: String in expected:
		GameState.set_flag("quest_1_resolution", resolution)
		var line := await _line_after(resource, "hub", "How are the sprigs?")
		assert_str(line.text).override_failure_message(
			"quest_1_resolution=%s heard back the wrong grove" % resolution
		).contains(expected[resolution])


## Reputation and Renown append on every write, so a choice that pays is offered once.
func test_a_choice_that_writes_a_ledger_is_offered_once() -> void:
	var reputation_before := Reputation.to_dict()
	var renown_before := Renown.to_dict()
	var soul_before := GameState.soul_meter
	GameState.soul_meter = 50.0
	for paid: Array in [
		[IRIS, "hub", "The Bloom isn't finished"],
		[IRIS, "hub", "This grove is unregistered"],
		[IRIS, "hub", "Show me what the Loam remembers"],
		[TOMA, "hub", "What does the shrine remember?"],
		[FAME, "dom_edda_broadmark_known", "Post it."],
	]:
		var resource := load(paid[0]) as DialogueResource
		await _line_after(resource, paid[1], paid[2])
		assert_object(await _allowed_response(resource, paid[1], paid[2])).override_failure_message(
			"'%s' pays again" % paid[2]
		).is_null()
	GameState.soul_meter = soul_before
	Reputation.from_dict(reputation_before)
	Renown.from_dict(renown_before)


## Ruling 2: the Hollow responses belong to the Marshal's conversation, not one reward menu.
func test_the_marshal_answers_a_hollow_player_in_the_hub() -> void:
	GameState.set_flag(GameState.HUSKED_FLAG, true)
	assert_object(
		await _allowed_response(load(MARSHAL) as DialogueResource, "hub", "Strike me off.")
	).is_not_null()


## Rainbound is one of the Agreement's ways back from Hollow, so being Hollow can't hide it.
func test_hollow_business_with_hadrik_reaches_the_rainbound_register() -> void:
	GameState.set_flag(GameState.HUSKED_FLAG, true)
	var resource := load(HADRIK) as DialogueResource
	var line := await _line_after(resource, "hollowed", "I still have business here.")
	while line != null and line.responses.is_empty():
		line = await DialogueManager.get_next_dialogue_line(resource, line.next_id)
	assert_object(line).is_not_null()
	if line != null:
		assert_bool(line.responses.any(
			func(r: DialogueResponse) -> bool:
				return r.is_allowed and r.text.contains("Reconstruct the rainbound register.")
		)).is_true()


func _line_after(resource: DialogueResource, title: String, response_text: String) -> DialogueLine:
	var response := await _allowed_response(resource, title, response_text)
	assert_object(response).override_failure_message(
		"No allowed response containing '%s' at '%s'." % [response_text, title]
	).is_not_null()
	if response == null:
		return null
	return await DialogueManager.get_next_dialogue_line(resource, response.next_id)


func _allowed_response(
	resource: DialogueResource, title: String, response_text: String
) -> DialogueResponse:
	var line: DialogueLine = await DialogueManager.get_next_dialogue_line(resource, title)
	while line != null and line.responses.is_empty():
		line = await DialogueManager.get_next_dialogue_line(resource, line.next_id)
	if line == null:
		return null
	for response: DialogueResponse in line.responses:
		if response.is_allowed and response.text.contains(response_text):
			return response
	return null



func before() -> void:
	_shared_state_at_start = SharedStateSnapshot.capture()


func after() -> void:
	SharedStateSnapshot.restore(_shared_state_at_start)
