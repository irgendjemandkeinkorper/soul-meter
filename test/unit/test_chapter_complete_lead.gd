extends GdUnitTestSuite
## The chapter recap and its playtest handoff name the player's own lead, as the Four Arms does
## (#667). The seeded demo lead's name must not reach a custom character's ledger.

const SCREEN := preload("res://ui/screens/chapter_complete.tscn")

var _state_before: Dictionary


func before_test() -> void:
	_state_before = GameState.to_dict().duplicate(true)
	GameState._seed_demo_data()


func after_test() -> void:
	GameState.from_dict(_state_before)


func test_the_recap_and_handoff_name_the_custom_lead() -> void:
	var lead := GameState.protagonist()
	lead.id = GameState.PROTAGONIST_ID
	lead.display_name = "Tesser Vane"
	var screen: Node = auto_free(SCREEN.instantiate())

	var ledger: String = screen.call("_ledger_text")
	assert_str(ledger).contains("COMPANY  Tesser").not_contains("Vex")
	var summary: String = screen.call("_playtest_summary")
	assert_str(summary).contains("Tesser Vane").not_contains("Vex")
	for outcome: String in ["named", "released", "slain"]:
		GameState.set_flag("dorthkor_muster_outcome", outcome)
		var sentence: String = screen.call("_outcome_sentence")
		assert_str(sentence).starts_with("Tesser ").not_contains("Vex")
