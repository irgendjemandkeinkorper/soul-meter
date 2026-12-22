class_name SMDialogueChoice
extends Button
## DialogueChoice (DS: components/narrative/DialogueChoice) — the load-bearing component
## of a Soul Meter conversation. U1 (owner 2026-11-01) shape, numbered since #730:
##  - Player lines are in quotes, led by the row's number ("1."), the key that picks it.
##  - A choice that rolls a check wears an iron-ruled chip before the line: the skill and the
##    player's chance ("SWAY 45%"). A chance the player may not see (a concealed check, #713;
##    a lock) leaves the skill alone on the chip.
##  - Any other tag stands over the line in square brackets, UPPERCASE.
##  - `effects` is the exact ledger the choice writes ("SOUL −6 · SSAE SEEDERS +3"), mono,
##    right of the tag: numbers are the ledger.
##  - `consequence` is the promise the game keeps. The balloon shows it once, for the
##    focused choice, in its promise line; a row never prints it, so a menu stays short.
##  - A locked choice is visible and dim (42%) only when the player could earn it, and its
##    `lock_reason` names the system and the bar (FR-606). Other locks never reach a row.
##  - The 3px iron→violet left edge (dialogue carries no bronze, #730) is the selection affordance (the one allowed
##    left-border accent in the whole DS).

## Hover or focus moved onto (true) or off (false) this row; the balloon's promise line
## follows it.
signal hot_changed(hot: bool)

var choice_text: String = ""
var tag: String = ""
var odds: int = -1
## The skill this choice rolls, as the player reads it; "" when it rolls nothing.
var check: String = ""
## The row's place in the list, 1-9, and the key that picks it; 0 for no number.
var number: int = 0
var effects: String = ""
var consequence: String = ""
var locked: bool = false
var lock_reason: String = ""

var _edge: ColorRect
var _margin: MarginContainer
var _text_label: Label
var _reason_label: Label


func setup(
	p_text: String,
	p_tag: String,
	p_effects: String,
	p_consequence: String,
	p_locked: bool,
	p_odds: int = -1,
	p_lock_reason: String = "",
	p_check: String = "",
) -> void:
	choice_text = p_text
	tag = p_tag
	effects = p_effects
	consequence = p_consequence
	locked = p_locked
	odds = p_odds
	lock_reason = p_lock_reason
	check = p_check
	# A chance with no skill named still belongs on the chip, under the row's tag.
	if check.is_empty() and odds >= 0:
		check = tag


func _ready() -> void:
	theme_type_variation = "DialogueChoice"
	focus_mode = FOCUS_ALL
	disabled = locked
	custom_minimum_size = Vector2(0, DS.CONTROL_H_LG)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# the 3px iron→violet left edge — the DS's one allowed left-border accent
	_edge = ColorRect.new()
	_edge.custom_minimum_size = Vector2(3, 0)
	_edge.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_edge.offset_right = 3.0
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_edge)
	_set_edge(false)
	mouse_entered.connect(func() -> void: _set_edge(true))
	mouse_exited.connect(func() -> void: _set_edge(false))
	focus_entered.connect(func() -> void: _set_edge(true))
	focus_exited.connect(func() -> void: _set_edge(false))

	_margin = MarginContainer.new()
	_margin.theme_type_variation = "DialogueChoiceMargin"
	_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_margin)
	var row := HBoxContainer.new()
	row.theme_type_variation = "DialogueReplyRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(row)
	if number > 0:
		var number_label := Label.new()
		number_label.name = "Number"
		number_label.text = "%d." % number
		number_label.theme_type_variation = "DialogueReplyNumber"
		number_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(number_label)

	var vbox := VBoxContainer.new()
	vbox.theme_type_variation = "DialogueChoiceRows"
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(vbox)

	# Metadata gets its own row. Keeping the spoken text out of this HBox is
	# important: long choices must wrap beneath the tag/effects instead of squeezing
	# three labels into the same line and drawing over one another.
	if _has_meta():
		var meta := HBoxContainer.new()
		meta.name = "Meta"
		meta.theme_type_variation = "DialogueChoiceMeta"
		meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(meta)
		if _shows_tag():
			var tag_label := Label.new()
			tag_label.name = "Tag" if check.is_empty() else "AuthoredTag"
			tag_label.text = "[%s]" % tag.to_upper()
			tag_label.theme_type_variation = "DialogueTagLabel"
			meta.add_child(tag_label)
		var meta_spacer := Control.new()
		meta_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		meta.add_child(meta_spacer)
		if not effects.is_empty():
			var effects_label := Label.new()
			effects_label.name = "Effects"
			effects_label.text = effects
			effects_label.theme_type_variation = "DialogueEffectLabel"
			meta.add_child(effects_label)

	var spoken := HBoxContainer.new()
	spoken.theme_type_variation = "DialogueReplyRow"
	spoken.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(spoken)
	if not check.is_empty():
		spoken.add_child(_check_chip())
	_text_label = Label.new()
	_text_label.name = "Line"
	_text_label.text = choice_text
	_text_label.theme_type_variation = "DialogueReplyText"
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spoken.add_child(_text_label)

	if locked and not lock_reason.is_empty():
		_reason_label = Label.new()
		_reason_label.name = "LockReason"
		_reason_label.text = lock_reason
		_reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_reason_label.theme_type_variation = "DialogueLockReasonLabel"
		_reason_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(_reason_label)

	# Button children do not contribute their natural height to BaseButton's minimum size, so
	# the row follows its own content, which settles once the lines have wrapped to its width.
	_margin.minimum_size_changed.connect(_refresh_minimum_height)
	_refresh_minimum_height.call_deferred()

	if locked:
		modulate = Color(1, 1, 1, 0.42)


func _has_meta() -> bool:
	return _shows_tag() or not effects.is_empty()


## The chip already names the skill, so a tag that says the same is not printed twice.
func _shows_tag() -> bool:
	return not tag.is_empty() and tag.to_upper() != check.to_upper()


func _check_chip() -> PanelContainer:
	var chip := PanelContainer.new()
	chip.name = "CheckChip"
	chip.theme_type_variation = "CheckChip"
	chip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var parts := HBoxContainer.new()
	parts.theme_type_variation = "DialogueChoiceMeta"
	parts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(parts)
	var skill_label := Label.new()
	skill_label.name = "Tag"
	skill_label.text = check.to_upper()
	skill_label.theme_type_variation = "CheckChipSkill"
	parts.add_child(skill_label)
	if odds >= 0:
		var odds_label := Label.new()
		odds_label.name = "Odds"
		odds_label.text = "%d%%" % odds
		odds_label.theme_type_variation = "CheckChipOdds"
		parts.add_child(odds_label)
	return chip


## What the chip reads, e.g. "SWAY 45%", or "SWAY" with the chance concealed; "" without one.
func chip_text() -> String:
	if check.is_empty():
		return ""
	return check.to_upper() if odds < 0 else "%s %d%%" % [check.to_upper(), odds]


func _set_edge(hot: bool) -> void:
	if _edge != null:
		_edge.color = DS.VIOLET_3 if (hot and not locked) else DS.IRON_2
	hot_changed.emit(hot)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_refresh_minimum_height()


func _refresh_minimum_height() -> void:
	# Before the row has its width every word sits on its own line; wait for the real one.
	if _margin == null or size.x < 100.0:
		return
	custom_minimum_size.y = maxf(DS.CONTROL_H_LG, _margin.get_combined_minimum_size().y)
