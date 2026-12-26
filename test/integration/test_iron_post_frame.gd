extends GdUnitTestSuite
## #730, docs/design/ui-frame-iron-post-2026-12-21.md: the Iron Post frame on the combat bar,
## the dialogue panel and the field HUD bar; the message log as the bar's widest column with
## the whole fight behind it; numbered replies picked by number key; the check chip.

const HUD_SCENE := preload("res://ui/hud/field_hud.tscn")
const BALLOON := "res://ui/dialogue/dialogue_balloon.tscn"
const ChoiceScript := preload("res://ui/dialogue/dialogue_choice.gd")

const DIALOGUE := """~ start
Nemo: Pick one.
- "First."
	Nemo: One.
	=> END
- "Earn it." [if Reputation.standing("ssae-seeders") >= 15.0 /]
	Nemo: Earned.
	=> END
- "Roll."
	do SkillCheck.resolve("undertone")
	Nemo: Rolled.
	=> END
"""

var _reputation_before: Dictionary
var _state_before: Dictionary


func before_test() -> void:
	_reputation_before = Reputation.to_dict()
	_state_before = GameState.to_dict().duplicate(true)
	Reputation.from_dict({})


func after_test() -> void:
	get_tree().paused = false
	Reputation.from_dict(_reputation_before)
	GameState.from_dict(_state_before)


# --- the frame ----------------------------------------------------------------------------------

func test_the_three_surfaces_take_the_iron_frame_from_the_theme() -> void:
	var hud := _hud()
	var frame := hud.bar().get_node("Frame") as Panel
	assert_str(String(frame.theme_type_variation)).is_equal("IronBarFrame")
	_assert_iron(frame.get_theme_stylebox("panel"))
	assert_bool(frame.has_theme_stylebox_override("panel")).is_false()
	hud.enter_combat(null)
	# The combat parts grow inside the same frame.
	assert_object(hud.combat_bar.get_parent()).is_same(hud.bar())
	hud.exit_combat()

	var balloon := await _open()
	var panel := balloon.get("_frame") as PanelContainer
	assert_str(String(panel.theme_type_variation)).is_equal("IronFramePanel")
	_assert_iron(panel.get_theme_stylebox("panel"))
	assert_bool(panel.has_theme_stylebox_override("panel")).is_false()
	balloon.free()


func test_the_gauge_is_the_rightmost_thing_on_the_bar() -> void:
	var hud := _hud()
	hud.enter_combat(null)
	await get_tree().process_frame
	var gauge := hud.bar().get_node("SoulGauge") as Control
	var edge := gauge.get_global_rect().end.x
	for node: Node in hud.combat_bar.find_children("*", "Control", true, false):
		var part := node as Control
		if part.is_visible_in_tree() and not part.top_level:
			assert_float(part.get_global_rect().end.x).override_failure_message(
				"%s reaches past the Soul Gauge" % part.name
			).is_less_equal(edge + 0.5)
	hud.exit_combat()


# --- the message log ----------------------------------------------------------------------------

func test_the_log_is_the_widest_column_and_dims_its_last_six_lines_with_age() -> void:
	var hud := _hud()
	hud.enter_combat(null)
	var bar := hud.combat_bar
	await get_tree().process_frame
	var log_column := bar.get_node("LogColumn") as Control
	assert_float(log_column.size.x).is_greater_equal(640.0)
	for child: Node in bar.get_children():
		var column := child as Control
		if column != null and column.visible and not column.top_level and column != log_column:
			assert_float(column.size.x).override_failure_message(
				"%s is wider than the log" % column.name
			).is_less(log_column.size.x)

	for index: int in 10:
		bar.append_log("Vex uses Strike for %d damage." % (index + 1))
	await get_tree().process_frame
	await get_tree().process_frame
	var fresh := bar.fresh_log_lines()
	assert_int(fresh.size()).is_equal(6)
	assert_str(str(fresh[5]["text"])).contains("10 damage")
	assert_object(fresh[5]["color"]).is_equal(DS.PARCHMENT)
	assert_object(fresh[0]["color"]).is_equal(DS.ASH_FAINT)
	for index: int in range(1, 6):
		assert_float((fresh[index]["color"] as Color).get_luminance()).is_greater_equal(
			(fresh[index - 1]["color"] as Color).get_luminance()
		)
	# All six stand in the well at once.
	var recent := bar.find_child("Recent", true, false) as Control
	assert_float(recent.size.y).is_less_equal(bar.log_scroll.size.y + 0.5)
	hud.exit_combat()


func test_the_log_scrolls_back_through_the_whole_fight_and_holds_there() -> void:
	var hud := _hud()
	hud.enter_combat(null)
	var bar := hud.combat_bar
	var before := bar.log_lines().size()
	for index: int in 120:
		bar.append_log("Line %d." % index)
	await _frames(4)
	assert_int(bar.log_lines().size()).is_equal(before + 120)
	var history := bar.find_child("History", true, false) as RichTextLabel
	assert_str(history.get_parsed_text()).contains("Line 0.")
	assert_str(history.get_parsed_text()).contains("Line 113.")
	assert_str(history.get_parsed_text()).not_contains("Line 114.")
	var scroll := bar.log_scroll.get_v_scroll_bar()
	assert_float(scroll.max_value).is_greater(scroll.page)
	assert_float(scroll.value + scroll.page).is_equal_approx(scroll.max_value, 1.0)

	# Scrolled back, a new line does not pull the player down, and the old lines are readable.
	bar.log_scroll.scroll_vertical = 0
	bar.append_log("A late line.")
	await _frames(4)
	assert_int(bar.log_scroll.scroll_vertical).is_equal(0)
	assert_object(history.get_theme_color("default_color")).is_equal(DS.ASH)
	# At the end again it follows.
	bar.log_scroll.scroll_vertical = int(scroll.max_value)
	bar.append_log("The last line.")
	await _frames(4)
	assert_float(scroll.value + scroll.page).is_equal_approx(scroll.max_value, 1.0)
	assert_object(history.get_theme_color("default_color")).is_equal(DS.ASH_FAINT)
	hud.exit_combat()


# --- dialogue -----------------------------------------------------------------------------------

func test_the_speaker_has_a_framed_240_px_portrait() -> void:
	var balloon := await _open()
	var portrait := balloon.get("_portrait") as SMPortrait
	assert_vector((portrait.get("_frame") as Control).size).is_equal(Vector2(240, 240))
	assert_str(String((portrait.find_child("IronFrame", true, false) as Control).theme_type_variation)) \
		.is_equal("IronPortraitFrame")
	balloon.free()


func test_replies_are_numbered_in_order_and_a_number_key_picks_one() -> void:
	var balloon := await _open()
	var rows := _rows(balloon)
	assert_int(rows.size()).is_equal(3)
	for index: int in rows.size():
		assert_str(_label(rows[index], "Number")).is_equal("%d." % (index + 1))

	# 2 is locked and 9 is not there: neither moves the conversation.
	_press(KEY_2)
	_press(KEY_9)
	await _frames(3)
	assert_str(_line(balloon)).is_equal("Pick one.")
	_press(KEY_3)
	await _until(func() -> bool: return _line(balloon) == "Rolled.")
	assert_str(_line(balloon)).is_equal("Rolled.")
	balloon.free()


func test_the_keypad_picks_too_and_a_held_key_does_not_repeat() -> void:
	var balloon := await _open()
	_press(KEY_1, true)
	await _frames(3)
	assert_str(_line(balloon)).is_equal("Pick one.")
	_press(KEY_KP_1)
	await _until(func() -> bool: return _line(balloon) == "One.")
	assert_str(_line(balloon)).is_equal("One.")
	balloon.free()


## A parley opens over a fight: the digits belong to the conversation until it closes, so no
## hotbar slot fires behind it.
func test_a_number_key_in_a_conversation_never_reaches_the_hotbar() -> void:
	var probe := auto_free(DigitProbe.new()) as DigitProbe
	add_child(probe)
	_press(KEY_1)
	assert_int(probe.seen).is_equal(1)
	var balloon := await _open()
	# Pausing is what stops the fight itself; the probe ignores the pause, so what stops the
	# key here is the balloon taking it.
	for code: Key in [KEY_2, KEY_9]:
		_press(code)
	assert_int(probe.seen).is_equal(1)
	balloon.free()
	_press(KEY_1)
	assert_int(probe.seen).is_equal(2)


func test_the_chip_reads_skill_and_odds_and_hides_the_odds_of_a_concealed_check() -> void:
	var open_row := _row("", 45, false, "Sway")
	assert_str(open_row.chip_text()).is_equal("SWAY 45%")
	assert_str(_label(open_row, "Tag")).is_equal("SWAY")
	assert_str(_label(open_row, "Odds")).is_equal("45%")

	# #713 (owner 2026-12-21): the balloon passes no chance for a concealed check.
	var concealed := _row("Sway", -1, false, "Sway")
	assert_str(concealed.chip_text()).is_equal("SWAY")
	assert_str(_label(concealed, "Tag")).is_equal("SWAY")
	assert_object(concealed.find_child("Odds", true, false)).is_null()
	# The tag that names the skill is not printed twice.
	assert_object(concealed.find_child("AuthoredTag", true, false)).is_null()

	var plain := _row("Communion", -1, false, "")
	assert_str(plain.chip_text()).is_empty()
	assert_object(plain.find_child("CheckChip", true, false)).is_null()
	assert_str(_label(plain, "Tag")).is_equal("[COMMUNION]")


func test_a_checked_reply_in_the_balloon_wears_the_chip() -> void:
	var balloon := await _open()
	var row := _rows(balloon)[2] as SMDialogueChoice
	assert_str(row.chip_text()).is_equal(
		"UNDERTONE %d%%" % roundi(SkillCheck.preview("undertone"))
	)
	assert_float((_rows(balloon)[1] as SMDialogueChoice).modulate.a).is_equal_approx(0.42, 0.001)
	balloon.free()


## #713 (owner 2026-12-21), end to end: a branch that rolls a concealed check names its skill
## and nothing in the row gives the chance away.
func test_a_concealed_check_in_the_balloon_shows_its_skill_and_no_chance() -> void:
	var balloon := await _open(DIALOGUE.replace("SkillCheck.resolve(", "SkillCheck.resolve_concealed("))
	var row := _rows(balloon)[2] as SMDialogueChoice
	assert_str(row.chip_text()).is_equal("UNDERTONE")
	for label: Label in row.find_children("*", "Label", true, false):
		assert_str(label.text).not_contains("%")
	balloon.free()


# --- helpers ------------------------------------------------------------------------------------

class DigitProbe:
	extends Node
	var seen := 0

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _unhandled_input(event: InputEvent) -> void:
		var key := event as InputEventKey
		if key != null and key.pressed:
			seen += 1


func _assert_iron(style: StyleBox) -> void:
	var iron := style as IronFrameStyleBox
	assert_object(iron).is_not_null()
	assert_float(iron.bevel).is_equal(14.0)
	assert_float(iron.notch_top).is_equal(16.0)
	assert_float(iron.rivet).is_greater(0.0)


func _hud() -> FieldHUD:
	var hud := auto_free(HUD_SCENE.instantiate()) as FieldHUD
	add_child(hud)
	return hud


func _row(tag: String, odds: int, locked: bool, check: String) -> SMDialogueChoice:
	var row := auto_free(ChoiceScript.new()) as SMDialogueChoice
	row.setup("\"Line.\"", tag, "", "", locked, odds, "", check)
	add_child(row)
	return row


func _open(source: String = DIALOGUE) -> Node:
	var balloon: Node = load(BALLOON).instantiate()
	add_child(balloon)
	balloon.call("start", DialogueManager.create_resource_from_text(source), "start")
	await _until(func() -> bool: return not _rows(balloon).is_empty())
	await _frames(3)
	return balloon


func _rows(balloon: Node) -> Array:
	return (balloon.get("_choices_box") as Node).get_children().filter(
		func(child: Node) -> bool: return child is SMDialogueChoice and not child.is_queued_for_deletion()
	)


func _line(balloon: Node) -> String:
	return (balloon.get("_line_label") as RichTextLabel).text


func _label(row: Node, label_name: String) -> String:
	var label := row.find_child(label_name, true, false) as Label
	return "" if label == null else label.text


func _press(code: Key, echo: bool = false) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.keycode = code
	key.pressed = true
	key.echo = echo
	get_tree().root.push_input(key)


func _frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().process_frame


func _until(condition: Callable, frames: int = 240) -> void:
	for _frame: int in frames:
		if condition.call():
			return
		await get_tree().process_frame
