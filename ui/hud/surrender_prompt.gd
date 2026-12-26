class_name SurrenderPrompt
extends Control
## #612 (Roadmap P3.11), owner rulings 2026-12-21: the choice over a surrendered enemy. Clicking a
## kneeling enemy opens it: one grim line and two buttons, SPARE and FINISH IT. It is offered once
## per surrendered enemy, so the only way out is a choice, and it swallows the input beneath it
## while it is open. It only emits the choice; the battle interface hands it to the controller
## (`CombatController.resolve_surrender`), which owns the rule and the record. Lines DRAFT.

signal chosen(combat_id: StringName, outcome: String)

var _combat_id: StringName = &""
var _line: Label
var _spare: Button
var _finish: Button


func _init() -> void:
	name = "SurrenderPrompt"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.name = "Center"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.theme_type_variation = "HudPopover"
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.theme_type_variation = "HudPopoverColumn"
	panel.add_child(column)
	_line = Label.new()
	_line.name = "Line"
	_line.theme_type_variation = "QuoteLabel"
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.custom_minimum_size = Vector2(440, 0)
	column.add_child(_line)
	var row := HBoxContainer.new()
	row.name = "Choices"
	row.theme_type_variation = "HudBarRow"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	# The owner's words (2026-12-21); DRAFT until the owner reviews the prompt as built.
	_spare = _choice_button(
		row, "SpareButton", tr("SPARE"), "BronzeButton", CombatController.SURRENDER_SPARED
	)
	_finish = _choice_button(
		row, "FinishButton", tr("FINISH IT"), "DangerButton", CombatController.SURRENDER_FINISHED
	)


## Shows the choice over `combat_id`, a kneeling enemy named `display_name`.
func open(combat_id: StringName, display_name: String) -> void:
	_combat_id = combat_id
	_line.text = line_for(display_name)
	visible = true


## The prompt's one line. DRAFT (owner review, 2026-12-21 "terse, bleak, grim and specific").
func line_for(display_name: String) -> String:
	return tr("%s kneels in the mud with empty hands. The life is yours to spend.") % display_name


func is_open() -> bool:
	return visible


func combat_id() -> StringName:
	return _combat_id


func line_text() -> String:
	return _line.text


func spare_button() -> Button:
	return _spare


func finish_button() -> Button:
	return _finish


func _choice_button(row: HBoxContainer, node_name: String, text: String, variation: String, outcome: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.theme_type_variation = variation
	button.custom_minimum_size = Vector2(180, 36)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_choose.bind(outcome))
	row.add_child(button)
	return button


func _choose(outcome: String) -> void:
	if not visible:
		return
	var chosen_id := _combat_id
	visible = false
	_combat_id = &""
	chosen.emit(chosen_id, outcome)
