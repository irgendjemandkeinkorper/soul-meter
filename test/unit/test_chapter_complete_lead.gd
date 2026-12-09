extends GdUnitTestSuite
## The chapter recap and its playtest handoff name the player's own lead, as the Four Arms does
## (#667). The seeded demo lead's name must not reach a custom character's ledger.

const SCREEN := preload("res://ui/screens/chapter_complete.tscn")
const ChapterCompleteScript := preload("res://ui/screens/chapter_complete.gd")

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


## P2.4 (#597), SR4: the chapter-complete screen lists every Soul-log row, in order.
func test_the_recap_lists_every_soul_log_row_in_order() -> void:
	GameState.set_soul_meter_with_cause(50.0, "test:setup")
	GameState.clear_soul_log()
	assert_str(ChapterCompleteScript.soul_log_text()).is_equal(
		"No Soul change was recorded this chapter."
	)
	GameState.set_soul_meter_with_cause(44.0, "dialogue:iris_illepah:loam_memory")
	GameState.set_soul_meter_with_cause(52.0, "quest:companion_agreement:serai-lun")
	GameState.set_soul_meter_with_cause(49.0, "battle:soul_cost:paradox")

	var text: String = ChapterCompleteScript.soul_log_text()
	var lines := text.split("\n")
	assert_int(lines.size()).is_equal(3)
	assert_str(lines[0]).is_equal("Conversation — Iris Illepah  -6  ·  50 → 44")
	assert_str(lines[1]).starts_with("Companion bond — ").ends_with("  +8  ·  44 → 52")
	assert_str(lines[2]).starts_with("Battle — ").ends_with("  -3  ·  52 → 49")
	assert_array(Array(lines)).is_equal(Array(SoulLog.chapter_lines(GameState.soul_log_entries())))
