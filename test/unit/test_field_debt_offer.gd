extends GdUnitTestSuite
## Owner item 67 (c), 2026-12-11: the east road opens only after Dom's ruling
## (`chapter_one_free_roam`), so Marshal Coiljaw offers the Field Debt only then. Before, the
## debt could be taken and the road still said no commission had been issued.

const MARSHAL_DIALOGUE := "res://dialogue/marshal_coiljaw.dialogue"
const OFFER := "Accept the field debt"

var _flags_before: Dictionary
var _quests_before: Dictionary


func before_test() -> void:
	_flags_before = GameState.flags.duplicate(true)
	_quests_before = QuestRegistry.to_dict().duplicate(true)
	GameState.flags.clear()
	QuestRegistry.reset()


func after_test() -> void:
	GameState.flags = _flags_before
	QuestRegistry.from_dict(_quests_before)


func test_the_marshal_offers_the_debt_only_after_the_ruling() -> void:
	assert_bool(await _offered()).is_false()
	GameState.set_flag("chapter_one_free_roam", true)
	assert_bool(await _offered()).is_true()


func _offered() -> bool:
	var resource := load(MARSHAL_DIALOGUE) as DialogueResource
	var line: DialogueLine = await DialogueManager.get_next_dialogue_line(resource, "hub")
	if line == null:
		return false
	for response: DialogueResponse in line.responses:
		if response.is_allowed and response.text.contains(OFFER):
			return true
	return false
