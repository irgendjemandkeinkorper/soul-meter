class_name CombatBar
extends HBoxContainer
## The bar's combat parts (owner 2026-11-01, "one bar, both modes"): the active member's
## plate, the message window, the command grid, the party readout and the turn controls.
## Authored inside battle_interface.tscn and hosted in the field HUD's bottom bar while a
## fight is on. The logic is the former command dock's (ui/screens/battle.gd): every button
## routes to the same Battle / controller commands, and nothing here resolves combat.

## #730: the newest lines stand bright and dim with age, oldest first (docs/design/
## ui-frame-iron-post-2026-12-21.md §3); the log keeps every line of the fight behind them.
const LOG_FRESH_LINES := 6

@onready var active_unit_plate: UnitPlateRegion = %ActiveUnitPlate

var cursor_readout: Label
var log_scroll: ScrollContainer
var log_list: VBoxContainer
## Every line of the fight: {"text", "variation"}. The first `_log_aged` are in the history.
var _log_entries: Array[Dictionary] = []
var _log_aged := 0
var _log_history: RichTextLabel
var _log_recent: RichTextLabel
var _log_flush_queued := false
## False while the player has scrolled back; new lines then leave the view where it is.
var _log_following := true
var _damage_number := RegEx.create_from_string("\\d+(?= damage)")
var _enemy_lbl: Label
var _balance_lbl: Label
var _balance_bar: ProgressBar
var _party_box: VBoxContainer
## The allies the party rows were built for, in order (`_update_party_status`).
var _party_row_allies: Array[BattleActor] = []
## The hotbar: the active member's eight slotted commands, in slot order.
var _actions_box: HFlowContainer
var _action_scroll: ScrollContainer
## Behind MORE: usable commands that are not slotted, in catalog order.
var _spare_box: HFlowContainer
## Behind MORE, after the usable ones: locked commands as dimmed tiles. Owner 2026-11-02 (item
## 33 follow-up): the lock reason moved from a row of text onto the tile's hover card.
var _locked_box: HFlowContainer
## Each command tile's key label ("1"–"8"), shown while the command holds a slot.
var _slot_keys: Array[Label] = []
## Each command tile's AP badge (top right).
var _tile_costs: Array[Label] = []
## Each command tile's hover-card content for this refresh: {title, stats, reach, effect,
## lock, hint}. The card is the bar's one `_command_card`, filled from here on hover.
var _cards: Array[Dictionary] = []
var _command_card: PanelContainer
var _card_title: Label
var _card_stats: Label
var _card_reach: Label
var _card_effect: Label
var _card_lock: Label
var _card_hint: Label
var _card_source: Control
## Slotted action ids per member for this battle (combat id -> Array of ids, slot order).
## The bar is built per battle, so this lives and dies with the fight; nothing is saved.
var _slots: Dictionary = {}
## Commands each member chose this battle (combat id -> {action id: count}).
var _uses: Dictionary = {}
## The member whose hotbar is showing (the last ally to act during an enemy phase).
var _hotbar_owner: StringName = &""
var _more_button: Button
var _show_all := false
var _locked_count := 0
var _command_column: VBoxContainer
var _command_footer: HBoxContainer
var _aim_host: HBoxContainer
var _target_button: Button
var _end_turn_button: Button
var _withdraw_button: Button
var _breakdown_button: Button
var _outcome_box: VBoxContainer
var _action_buttons: Array[Button] = []
var _interface: BattleInterface
var _weakness_dialog: Window
var _weakness_picker: OptionButton
var _weakness_forecast: Label
var _selected_weakness_id: StringName = &""
var _refresh_queued := false
## #473: the result waits here until the field has presented the beats that led to it.
var _pending_result: BattleResult
var _built := false


## Column minimums (px) on the 1920 x 1080 logical viewport: 338 plate, 640 log (grows), 428
## command, 124 controls, plus the three rules and their gaps, inside the bar's 1620 px. Past
## that the bar grows over the SoulGauge. The party rows stand under the gauge (`_build`).
## The project scales the whole canvas (canvas_items stretch), so 1366 x 768 renders this
## same layout at 0.71 and nothing reflows or clips.
const LOG_WIDTH := DS.LOG_WELL_W
const COMMAND_WIDTH := 428
const CONTROLS_WIDTH := 124
## The party rows' box, from the combat bar's own right edge: under the gauge, inside the frame.
const PARTY_RECT := Rect2(8, 52, 232, 146)
## Command buttons: 22 px rows so six rows of ready actions fit the column without scrolling.
const ACTION_ROW := 22
## Hotbar slots stand taller than the footer's MORE and TARGET (owner playtest 2026-11-02:
## the commands were too small to read).
const SLOT_ROW := 30
## A command tile (owner 2026-11-02, item 33 follow-up: "abilities behind icons with a hover
## tooltip"): 64 px iron buttons (#730), the eight slots in two rows of four.
const TILE_SIZE := Vector2(102, 64)
## The hover card's width: one short paragraph of effect text per line set.
const CARD_WIDTH := 300.0
## Owner 2026-11-01: an eight-slot hotbar, auto-filled (HotbarFill); keys 1–8 fire the slots
## and every other command waits behind MORE.
const HOTBAR_SIZE := HotbarFill.SIZE
## Refusals that mean "not this member's command": another class's action, an unowned perk.
## Any other lock is momentary, so a slotted command keeps its slot, dimmed, with the reason.
## `not_your_people`: another people's Ancestry Signature (owner item 53).
const NOT_IN_KIT: Array[StringName] = [&"class_resource", &"perk_missing", &"not_your_people"]


func _ready() -> void:
	_build()
	_refresh()


## The field HUD reparents the bar out of the interface and into its own bar, which leaves
## and re-enters the tree; the Battle wiring follows the tree membership, not `_ready`.
func _enter_tree() -> void:
	if not Battle.turn_resolved.is_connected(_queue_refresh):
		Battle.turn_resolved.connect(_queue_refresh)
	if not Battle.balance_changed.is_connected(_on_balance_changed):
		Battle.balance_changed.connect(_on_balance_changed)
	if not Battle.battle_ended.is_connected(_on_battle_ended):
		Battle.battle_ended.connect(_on_battle_ended)
	if _built:
		_queue_refresh()


func _exit_tree() -> void:
	if _card_source != null:
		_hide_card(_card_source)
	if Battle.turn_resolved.is_connected(_queue_refresh):
		Battle.turn_resolved.disconnect(_queue_refresh)
	if Battle.balance_changed.is_connected(_on_balance_changed):
		Battle.balance_changed.disconnect(_on_balance_changed)
	if Battle.battle_ended.is_connected(_on_battle_ended):
		Battle.battle_ended.disconnect(_on_battle_ended)


## The interface owns pointer aiming and the breakdown popover; the bar only routes to it.
func bind(interface: BattleInterface) -> void:
	_interface = interface
	if not interface.refusal_pulsed.is_connected(_on_refusal):
		interface.refusal_pulsed.connect(_on_refusal)
	if not interface.breakdown_visibility_changed.is_connected(_on_breakdown_visibility_changed):
		interface.breakdown_visibility_changed.connect(_on_breakdown_visibility_changed)
	if not interface.stage.beat_presented.is_connected(_on_beat_presented):
		interface.stage.beat_presented.connect(_on_beat_presented)
	if not interface.pointer_action_selected.is_connected(_on_pointer_action_selected):
		interface.pointer_action_selected.connect(_on_pointer_action_selected)
	_refresh()


## The armed tile follows the interface's armed command (bronze), however it was armed.
func _on_pointer_action_selected(_action_id: StringName) -> void:
	_queue_refresh()


## The aim row (called shots) is a command, so it lives on the bar under the action grid
## even though the forecast panel that builds it sits in the breakdown popover.
func host_aim_row(row: Control) -> void:
	if row.get_parent() == _aim_host:
		return
	row.reparent(_aim_host, false)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_set_aiming(row.visible)
	row.visibility_changed.connect(func() -> void: _set_aiming(row.visible))


## While the AIM row is up it takes the FOE readout's place on the footer line (the tooltip
## at the body names the foe); MORE and TARGET stay reachable beside it.
func _set_aiming(aiming: bool) -> void:
	# Hiding the host re-fires the row's visibility signal, so the outcome has to outrank it.
	if outcome_shown():
		_aim_host.visible = false
		return
	_aim_host.visible = aiming
	_enemy_lbl.visible = not aiming


## Left to right, Fallout 2's reading order: who acts, what happened, what you can do and the
## turn controls, with who is with you under the gauge. The SoulGauge stays the bar's rightmost element and
## belongs to the field HUD itself.
func _build() -> void:
	add_child(_rule())

	var log_column := VBoxContainer.new()
	log_column.name = "LogColumn"
	log_column.theme_type_variation = "HudBarColumn"
	log_column.custom_minimum_size = Vector2(LOG_WIDTH, 0)
	log_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(log_column)
	# One line over the log: the cell under the pointer on the left, the Balance on the right.
	var balance_row := HBoxContainer.new()
	balance_row.name = "BalanceRow"
	balance_row.theme_type_variation = "HudBarRow"
	log_column.add_child(balance_row)
	cursor_readout = Label.new()
	cursor_readout.name = "CursorReadout"
	# Empty until the pointer is over a cell: an idle "CURSOR —" told the player nothing.
	cursor_readout.theme_type_variation = "HeadingLabel"
	cursor_readout.text = ""
	cursor_readout.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cursor_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cursor_readout.max_lines_visible = 2
	cursor_readout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	balance_row.add_child(cursor_readout)
	_balance_bar = ProgressBar.new()
	_balance_bar.name = "BalanceBar"
	_balance_bar.theme_type_variation = "IronBalanceMeter"
	_balance_bar.min_value = Battle.BALANCE_MIN
	_balance_bar.max_value = Battle.BALANCE_MAX
	_balance_bar.show_percentage = false
	_balance_bar.custom_minimum_size = Vector2(80, 6)
	_balance_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	balance_row.add_child(_balance_bar)
	_balance_lbl = Label.new()
	_balance_lbl.name = "BalanceLabel"
	_balance_lbl.theme_type_variation = "EyebrowLabel"
	_balance_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	balance_row.add_child(_balance_lbl)
	var log_well := PanelContainer.new()
	log_well.name = "LogWell"
	log_well.theme_type_variation = "IronWell"
	log_well.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_column.add_child(log_well)
	log_scroll = ScrollContainer.new()
	log_scroll.name = "MessageLog"
	log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	log_well.add_child(log_scroll)
	log_list = VBoxContainer.new()
	log_list.name = "Lines"
	log_list.theme_type_variation = "HudPartyEntry"
	log_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_scroll.add_child(log_list)
	_log_history = _log_text("History", "HudLogHistory")
	_log_history.visible = false
	_log_recent = _log_text("Recent", "HudLogRecent")
	# The fresh lines fill the window by themselves, so no half line of history shows above.
	log_scroll.resized.connect(
		func() -> void: _log_recent.custom_minimum_size.y = floorf(log_scroll.size.y)
	)
	log_scroll.get_v_scroll_bar().changed.connect(_on_log_range_changed)
	log_scroll.get_v_scroll_bar().value_changed.connect(_on_log_scrolled)

	add_child(_rule())

	var command_column := VBoxContainer.new()
	command_column.name = "CommandColumn"
	command_column.theme_type_variation = "HudBarColumn"
	command_column.custom_minimum_size = Vector2(COMMAND_WIDTH, 0)
	add_child(command_column)
	_command_column = command_column
	# Fallout's bar labels nothing: the hotbar is the command area, eight slots at full label
	# width (never clipped) that fit without scrolling. Everything else waits behind MORE:
	# the usable rest first, then the locked ones with their lock reasons. Every command
	# stays reachable from the same buttons with the same enabled/lock logic.
	_action_scroll = ScrollContainer.new()
	_action_scroll.name = "ActionScroll"
	_action_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_action_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	command_column.add_child(_action_scroll)
	var stack := VBoxContainer.new()
	stack.name = "ActionStack"
	stack.theme_type_variation = "HudBarColumn"
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action_scroll.add_child(stack)
	_actions_box = HFlowContainer.new()
	_actions_box.name = "Actions"
	_actions_box.theme_type_variation = "HudActionFlow"
	_actions_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_child(_actions_box)
	_spare_box = HFlowContainer.new()
	_spare_box.name = "Spare"
	_spare_box.theme_type_variation = "HudActionFlow"
	_spare_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spare_box.visible = false
	stack.add_child(_spare_box)
	_locked_box = HFlowContainer.new()
	_locked_box.name = "Locked"
	_locked_box.theme_type_variation = "HudActionFlow"
	_locked_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_locked_box.visible = false
	stack.add_child(_locked_box)
	_sync_tiles(Battle.available_actions())
	_outcome_box = VBoxContainer.new()
	_outcome_box.name = "Outcome"
	_outcome_box.theme_type_variation = "HudBarColumn"
	_outcome_box.visible = false
	command_column.add_child(_outcome_box)
	# While an aimed action quotes a hovered enemy, the AIM row stands over the footer line,
	# which keeps MORE and the target cycler (the tooltip at the body already names the foe).
	_aim_host = HBoxContainer.new()
	_aim_host.name = "AimRow"
	_aim_host.theme_type_variation = "HudBarRow"
	_aim_host.visible = false
	command_column.add_child(_aim_host)
	# One footer line under the ready actions: the FOE readout, MORE and the target cycler.
	var command_footer := HBoxContainer.new()
	command_footer.name = "CommandFooter"
	command_footer.theme_type_variation = "HudBarRow"
	# MORE keeps its place at the right while the AIM row stands in for the readout.
	command_footer.alignment = BoxContainer.ALIGNMENT_END
	command_column.add_child(command_footer)
	_command_footer = command_footer
	var aim_title := Label.new()
	aim_title.text = tr("AIM")
	aim_title.theme_type_variation = "EyebrowLabel"
	_aim_host.add_child(aim_title)
	_enemy_lbl = Label.new()
	_enemy_lbl.name = "FoeReadout"
	_enemy_lbl.theme_type_variation = "StatLabel"
	_enemy_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_enemy_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	command_footer.add_child(_enemy_lbl)
	_more_button = Button.new()
	_more_button.name = "MoreButton"
	_more_button.theme_type_variation = "HudActionButton"
	_more_button.custom_minimum_size = Vector2(0, ACTION_ROW)
	_more_button.toggle_mode = true
	_more_button.focus_mode = Control.FOCUS_NONE
	_more_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_more_button.tooltip_text = tr("Show every command, with why the locked ones cannot be used now.")
	_more_button.toggled.connect(set_show_all)
	command_footer.add_child(_more_button)
	_target_button = _button(command_footer, tr("TARGET  〉"), Battle.select_next_enemy)
	_target_button.name = "TargetButton"
	_target_button.theme_type_variation = "HudActionButton"
	_target_button.custom_minimum_size = Vector2(0, ACTION_ROW)
	_target_button.tooltip_text = tr("Cycle to the next enemy.")

	add_child(_rule())

	var controls := VBoxContainer.new()
	controls.name = "TurnControls"
	controls.theme_type_variation = "HudBarColumn"
	controls.custom_minimum_size = Vector2(CONTROLS_WIDTH, 0)
	add_child(controls)
	_end_turn_button = _button(controls, "END TURN", _on_end_turn_pressed)
	_end_turn_button.name = "EndTurnButton"
	_end_turn_button.custom_minimum_size = Vector2(CONTROLS_WIDTH, DS.SLOT_SIZE)
	_end_turn_button.theme_type_variation = "BronzeButton"
	_end_turn_button.tooltip_text = tr("End your turn (Space).")
	_withdraw_button = _button(controls, "WITHDRAW", Battle.flee)
	_withdraw_button.name = "WithdrawButton"
	_withdraw_button.custom_minimum_size = Vector2(CONTROLS_WIDTH, 28)
	_withdraw_button.theme_type_variation = "DangerButton"
	_breakdown_button = _button(controls, tr("BREAKDOWN"), _toggle_breakdown)
	_breakdown_button.name = "BreakdownButton"
	_breakdown_button.custom_minimum_size = Vector2(CONTROLS_WIDTH, 28)
	_breakdown_button.toggle_mode = true
	_breakdown_button.tooltip_text = tr("Accuracy and power breakdown, attunement and tactical data (B).")
	# The party stands under the SoulGauge, in the strip of the bar the gauge reserves: a plain
	# Control takes no width in the row, and its column hangs past the row's right edge.
	var party_anchor := Control.new()
	party_anchor.name = "PartyAnchor"
	party_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(party_anchor)
	var party_column := VBoxContainer.new()
	party_column.name = "PartyColumn"
	party_column.theme_type_variation = "HudBarColumn"
	party_column.position = PARTY_RECT.position
	party_column.size = PARTY_RECT.size
	party_anchor.add_child(party_column)
	_party_box = VBoxContainer.new()
	_party_box.name = "PartyRows"
	_party_box.theme_type_variation = "HudBarColumn"
	_party_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	party_column.add_child(_party_box)
	_build_command_card()
	_built = true


## One command tile: the glyph, the name under it, the slot key top left and the AP top right.
## Everything else about the command is on its hover card.
## Tiles are read by position, so they are rebuilt whenever the offered commands change: a
## group joining a running fight brings routes, and a resolved one takes them away.
func _sync_tiles(actions: Array[CombatAction]) -> void:
	var same := actions.size() == _action_buttons.size()
	for i: int in actions.size() if same else 0:
		same = same and StringName(_action_buttons[i].get_meta("action_id")) == actions[i].id
	if same:
		return
	if _card_source != null:
		_hide_card(_card_source)
	for tile: Button in _action_buttons:
		tile.get_parent().remove_child(tile)
		tile.queue_free()
	_action_buttons.clear()
	_slot_keys.clear()
	_tile_costs.clear()
	_cards.clear()
	for action: CombatAction in actions:
		var tile := _command_tile(action)
		_actions_box.add_child(tile)
		_action_buttons.append(tile)
		_cards.append({})


func _command_tile(action: CombatAction) -> Button:
	var tile := Button.new()
	tile.text = action.display_name.to_upper()
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tile.focus_mode = Control.FOCUS_NONE
	tile.pressed.connect(_use_action.bind(action.id))
	tile.name = "Command_%s" % String(action.id).replace("-", "_")
	tile.theme_type_variation = "HudCommandTile"
	tile.custom_minimum_size = TILE_SIZE
	tile.icon = CommandIcons.for_action(action)
	tile.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tile.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	tile.expand_icon = false
	tile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tile.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tile.set_meta("index", _action_buttons.size())
	tile.set_meta("action_id", action.id)
	var key := Label.new()
	key.name = "SlotKey"
	key.theme_type_variation = "HudTileKey"
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, DS.SPACE_3)
	key.visible = false
	tile.add_child(key)
	_slot_keys.append(key)
	# #668: the tile's badge is the cost the fight's clock charges ("30 CT"; "2 AP" under the shim).
	var cost := Label.new()
	cost.name = "TileCost"
	cost.theme_type_variation = "HudTileCost"
	cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost.text = Battle.action_cost_text(action)
	cost.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, DS.SPACE_2)
	tile.add_child(cost)
	_tile_costs.append(cost)
	tile.mouse_entered.connect(_show_card.bind(tile))
	tile.mouse_exited.connect(_hide_card.bind(tile))
	return tile


func _rule() -> VSeparator:
	var rule := VSeparator.new()
	rule.theme_type_variation = "HudBarRule"
	return rule


## Bar buttons are mouse targets and never hold focus: Space stays END TURN (owner
## 2026-11-01) instead of re-pressing whatever was clicked last.
func _button(box: Container, text: String, cb: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(cb)
	box.add_child(button)
	return button


## The command footer's rect (the AIM row, FOE readout, MORE and TARGET share it).
func command_footer() -> HBoxContainer:
	return _command_footer


## The usable command buttons on the hotbar, in slot order.
func ready_buttons() -> Array[Button]:
	var ready: Array[Button] = []
	for button: Button in hotbar_buttons():
		if not button.disabled:
			ready.append(button)
	return ready


## Every hotbar button, usable or dimmed, in slot order (key 1 first).
func hotbar_buttons() -> Array[Button]:
	var slotted: Array[Button] = []
	for child: Node in _actions_box.get_children():
		if child is Button and (child as Button).visible:
			slotted.append(child as Button)
	return slotted


## The showing member's slotted action ids, in slot order.
func hotbar_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for id: Variant in _slots.get(_hotbar_owner, []):
		ids.append(StringName(id))
	return ids


## Key 1–8: fires the slot's command exactly as a click would. A dimmed or empty slot is
## a no-op; the interface guards the turn and the focus.
func press_slot(slot: int) -> void:
	var slotted := hotbar_buttons()
	if slot < 0 or slot >= slotted.size() or slotted[slot].disabled:
		return
	slotted[slot].pressed.emit()


## Every visible command button, ready or locked (the MORE list included when shown).
func visible_action_buttons() -> Array[Button]:
	var shown: Array[Button] = []
	for button: Button in _action_buttons:
		if button.is_visible_in_tree():
			shown.append(button)
	return shown


func showing_all() -> bool:
	return _show_all


func set_show_all(show_all: bool) -> void:
	_show_all = show_all
	_more_button.set_pressed_no_signal(show_all)
	_refresh()


## END TURN from the key (Space): the interface guards the turn and the focus.
func press_end_turn() -> void:
	if _end_turn_button.disabled or not _end_turn_button.visible:
		return
	_end_turn_button.pressed.emit()


func _make_meter() -> ProgressBar:
	var meter := ProgressBar.new()
	meter.show_percentage = false
	meter.theme_type_variation = "IronHealthMeter"
	return meter


# --- the message window ------------------------------------------------------------------


## Appends one narration line. Lines come from the event stream (`message`), turn cues and
## refusals; the bar never writes prose of its own.
func append_log(text: String, variation: String = "HudLogLine") -> void:
	if text.strip_edges().is_empty():
		return
	_log_entries.append({"text": text, "variation": variation})
	# Several lines can land in one frame; they are drawn once.
	if not _log_flush_queued:
		_log_flush_queued = true
		_flush_log.call_deferred()


func append_cue(text: String) -> void:
	append_log(text, "HudLogCue")


func log_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	for entry: Dictionary in _log_entries:
		lines.append(str(entry["text"]))
	return lines


## The lines on screen by age, newest last: {"text", "color"} (tests and captures).
func fresh_log_lines() -> Array[Dictionary]:
	var fresh: Array[Dictionary] = []
	for index: int in range(_log_aged, _log_entries.size()):
		fresh.append({
			"text": _log_entries[index]["text"],
			"color": _log_color(_log_entries[index], _log_entries.size() - 1 - index),
		})
	return fresh


func _log_text(node_name: String, variation: String) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.name = node_name
	label.theme_type_variation = variation
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_list.add_child(label)
	return label


## A line that is no longer fresh moves to the history once and is never drawn again, so a long
## fight costs six lines a frame however much it has said.
func _flush_log() -> void:
	_log_flush_queued = false
	while _log_aged < _log_entries.size() - LOG_FRESH_LINES:
		_write_log_line(_log_history, _log_entries[_log_aged], -1, _log_aged == 0)
		_log_aged += 1
	_log_history.visible = _log_aged > 0
	_log_recent.clear()
	for index: int in range(_log_aged, _log_entries.size()):
		_write_log_line(
			_log_recent, _log_entries[index], _log_entries.size() - 1 - index, index == _log_aged
		)


## `age` 0 is the newest line; -1 is history, which takes its label's own colour so scrolling
## back can lift it. Numbers of damage are cinder at any age.
func _write_log_line(label: RichTextLabel, entry: Dictionary, age: int, first: bool) -> void:
	if not first:
		label.newline()
	var variation := str(entry["variation"])
	label.push_font(get_theme_font("font", variation), get_theme_font_size("font_size", variation))
	if age >= 0:
		label.push_color(_log_color(entry, age))
	var text := str(entry["text"]).replace("\n", " ")
	var at := 0
	for found: RegExMatch in _damage_number.search_all(text):
		label.add_text(text.substr(at, found.get_start() - at))
		label.push_font(
			get_theme_font("font", "HudLogNumber"), get_theme_font_size("font_size", "HudLogNumber")
		)
		label.push_color(get_theme_color("font_color", "HudLogNumber"))
		label.add_text(found.get_string())
		label.pop()
		label.pop()
		at = found.get_end()
	label.add_text(text.substr(at))
	if age >= 0:
		label.pop()
	label.pop()


## PARCHMENT for the two newest lines down to ASH_FAINT for the sixth. A turn cue or a refusal
## keeps its own colour until age takes it below that.
func _log_color(entry: Dictionary, age: int) -> Color:
	var base := get_theme_color("font_color", str(entry["variation"]))
	match age:
		0, 1:
			return base
		2:
			return base.lerp(DS.ASH, 0.4)
		3:
			return DS.ASH
		4:
			return DS.ASH_DIM
		_:
			return DS.ASH_FAINT


func _on_log_range_changed() -> void:
	if _log_following:
		log_scroll.scroll_vertical = ceili(log_scroll.get_v_scroll_bar().max_value)


## Scrolling back holds the view and lifts the old lines to a readable ash; reaching the end
## again resumes following.
func _on_log_scrolled(value: float) -> void:
	var bar := log_scroll.get_v_scroll_bar()
	_log_following = value + bar.page >= bar.max_value - 1.0
	var variation := "HudLogHistory" if _log_following else "HudLogHistoryRead"
	if _log_history.theme_type_variation != variation:
		_log_history.theme_type_variation = variation


## A third wait in a row is refused by rule; the log says so, or the button looks dead.
func _on_end_turn_pressed() -> void:
	var controller := Battle.controller
	if controller == null or controller.state != CombatController.State.ALLY_TURN:
		return
	if not Battle.end_turn():
		_on_refusal(str(controller.last_refusal.get("message", "")))


func _on_refusal(message: String) -> void:
	append_log(message, "HudLogRefusal")


## #473: the log follows the field's presented beats, so a sequenced enemy phase narrates
## in the order the player sees it. Turn cues come from the event type; narration from the
## event's own `message`.
func _on_beat_presented(event: CombatEvent) -> void:
	if event.type in [&"turn_started", &"enemy_turn_started"]:
		var actor_name := _actor_name(event)
		if not actor_name.is_empty():
			append_cue(tr("TURN  ·  %s") % actor_name.to_upper())
	if event.data.has("message"):
		append_log(str(event.data["message"]))
	_queue_refresh()


func _actor_name(event: CombatEvent) -> String:
	if event.actor_id.is_empty():
		return ""
	var row: Dictionary = _presented_rows().get(event.actor_id, {})
	if not row.is_empty():
		return str(row.get("display_name", row.get("name", "")))
	if Battle.controller != null:
		var actor := Battle.controller.actor_by_id(event.actor_id)
		if actor != null:
			return actor.display_name
	return ""


# --- commands ----------------------------------------------------------------------------


func _use_action(action_id: StringName) -> void:
	if _watching():
		return
	_note_use(action_id)
	var action: CombatAction = null
	for candidate: CombatAction in Battle.available_actions():
		if candidate.id == action_id:
			action = candidate
			break
	if action != null and action.kind == CombatAction.Kind.DEFINING_STRIKE:
		_open_weakness_dialog()
		return
	if action != null and is_instance_valid(_interface):
		if action.targets_cells() or action.targets_any_side() or (
			action.class_resource_action.is_empty() and action.target_side == "ally"
		) or (
			# An ally command with someone to choose between is picked on the stage too.
			action.requires_ally_target()
			and Battle.allies.filter(func(a: BattleActor) -> bool: return a.is_alive()).size() > 1
		):
			# Cell workings and creature-side cards are aimed on the stage; the button only arms.
			_interface.select_pointer_action(action_id)
			return
		if action.requires_enemy_target():
			_interface.select_pointer_action(action_id)
			if Battle.is_positional_refusal(Battle.action_lock(action)):
				# Out of reach of the selected foe: the tile only arms. A click on the field
				# picks a foe in reach, or walks in to a far one (item 33 follow-up).
				return
	Battle.use_action(action_id)


func _watching() -> bool:
	return is_instance_valid(_interface) and _interface.autoplaying()


func _open_weakness_dialog() -> void:
	var weaknesses := Battle.available_weaknesses()
	if weaknesses.is_empty():
		return
	_ensure_weakness_dialog()
	_weakness_picker.clear()
	for weakness: Dictionary in weaknesses:
		_weakness_picker.add_item(str(weakness.get("display_name", weakness.get("id", "Weakness"))))
		_weakness_picker.set_item_metadata(
			_weakness_picker.item_count - 1, StringName(weakness.get("id", ""))
		)
	_selected_weakness_id = StringName(_weakness_picker.get_item_metadata(0))
	_update_weakness_forecast(0)
	_weakness_dialog.popup_centered(Vector2i(520, 280))


func _ensure_weakness_dialog() -> void:
	if is_instance_valid(_weakness_dialog):
		return
	_weakness_dialog = Window.new()
	_weakness_dialog.name = "DefiningStrikeDialog"
	_weakness_dialog.title = "Defining Strike"
	_weakness_dialog.transient = true
	_weakness_dialog.exclusive = true
	_weakness_dialog.unresizable = true
	_weakness_dialog.close_requested.connect(_weakness_dialog.hide)
	add_child(_weakness_dialog)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.theme_type_variation = "BattlePanelMargin"
	_weakness_dialog.add_child(margin)
	var column := VBoxContainer.new()
	margin.add_child(column)
	var instruction := Label.new()
	instruction.text = "Choose a discovered weakness to name."
	column.add_child(instruction)
	_weakness_picker = OptionButton.new()
	_weakness_picker.name = "WeaknessPicker"
	_weakness_picker.item_selected.connect(_update_weakness_forecast)
	column.add_child(_weakness_picker)
	_weakness_forecast = Label.new()
	_weakness_forecast.name = "WeaknessForecast"
	_weakness_forecast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_weakness_forecast.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_weakness_forecast)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(buttons)
	var cancel := _button(buttons, "CANCEL", _weakness_dialog.hide)
	cancel.custom_minimum_size = Vector2(96, 30)
	var confirm := _button(buttons, "CONFIRM STRIKE", _confirm_weakness)
	confirm.name = "ConfirmDefiningStrike"
	confirm.custom_minimum_size = Vector2(156, 34)
	confirm.theme_type_variation = "BronzeButton"


func _update_weakness_forecast(index: int) -> void:
	if not is_instance_valid(_weakness_picker) or index < 0 or index >= _weakness_picker.item_count:
		return
	_selected_weakness_id = StringName(_weakness_picker.get_item_metadata(index))
	var forecast := Battle.defining_strike_forecast(_selected_weakness_id)
	if not bool(forecast.get("allowed", false)):
		_weakness_forecast.text = str(forecast.get("message", "Strike unavailable."))
		return
	var effect_name := str(forecast.get("effect_id", "")).replace("_", " ").capitalize()
	var resolution: Dictionary = forecast.get("resolution", {})
	var accuracy: Dictionary = resolution.get("accuracy_breakdown", {})
	_weakness_forecast.text = (
		"COST %s  ·  KNOWLEDGE %.0f%%  ·  HIT %d%%\nFORECAST %d DAMAGE ON HIT\n%s requires a successful knowledge check and a hit."
		% [
			Battle.action_cost_text(Battle.controller.action_by_id(&"definition")) if Battle.controller != null else "%d AP" % int(forecast.get("ap_cost", 0)),
			float(forecast.get("chance", 0.0)),
			int(accuracy.get("effective_hit_chance", resolution.get("hit_chance", 100))),
			int(forecast.get("damage_on_hit", forecast.get("damage", 0))),
			effect_name if not effect_name.is_empty() else "No additional effect",
		]
	)


func _confirm_weakness() -> void:
	if _selected_weakness_id.is_empty():
		return
	_weakness_dialog.hide()
	Battle.use_defining_strike(_selected_weakness_id)


func _toggle_breakdown() -> void:
	if not is_instance_valid(_interface):
		return
	_interface.toggle_breakdown()


func _on_breakdown_visibility_changed(visible_now: bool) -> void:
	if is_instance_valid(_breakdown_button):
		_breakdown_button.set_pressed_no_signal(visible_now)


func _on_balance_changed(_value: int) -> void:
	_queue_refresh()


# --- refresh -----------------------------------------------------------------------------


## The controller resolves a whole enemy phase inside one frame, and nothing is drawn between
## its events, so the bar refreshes once per frame instead of once per event (#282: with 100
## hostiles that was 6 ms a turn, every turn). The deferred call still lands before the frame
## draws. Battle end and setup refresh directly.
func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_flush_refresh.call_deferred()


func _flush_refresh() -> void:
	_refresh_queued = false
	_refresh()


func _refresh() -> void:
	if not _built:
		return
	_balance_bar.value = Battle.balance
	_balance_lbl.text = _balance_text()
	_update_enemy_status()
	_update_party_status()
	# A big fight's enemy turns resolve over several frames (#175). Until the party's turn
	# starts nothing here can be pressed, and the tiles keep their places rather than
	# re-sorting around a turn that is not the party's.
	if Battle.enemy_turns_pending():
		for button: Button in _action_buttons:
			button.disabled = true
		_end_turn_button.disabled = true
		_withdraw_button.disabled = true
		return

	var actions := Battle.available_actions()
	_sync_tiles(actions)
	var cell_battlefield := _battlefield_has_cells()
	var offered: Array[bool] = []
	var ready: Array[bool] = []
	var in_kit: Array[bool] = []
	var reasons := PackedStringArray()
	var hints := PackedStringArray()
	for i in _action_buttons.size():
		if i >= actions.size():
			offered.append(false)
			ready.append(false)
			in_kit.append(false)
			reasons.append("")
			hints.append("")
			continue
		# #473: on a cell battlefield a move is a click on a cell; the zone MOVE cards
		# (FRONT/BACK/FLANK, and the destination-less MOVE) have nothing to aim at there.
		var is_offered := not (cell_battlefield and actions[i].kind == CombatAction.Kind.MOVE)
		var refusal := Battle.action_lock(actions[i])
		var allowed := bool(refusal.get("allowed", false))
		var blocked_by := StringName(str(refusal.get("blocked_by", "")))
		# Where the selected foe stands never locks a command: the tile arms, and a click on
		# the field picks a foe in reach or walks in to a far one (item 33 follow-up).
		var positional := Battle.is_positional_refusal(refusal)
		offered.append(is_offered)
		ready.append(is_offered and (allowed or positional))
		in_kit.append(is_offered and (allowed or not NOT_IN_KIT.has(blocked_by)))
		var message := str(refusal.get("message", "Action unavailable."))
		reasons.append("" if allowed or positional else message)
		hints.append(message if positional else "")
	var slotted := _update_hotbar(actions, ready, in_kit)
	var spare: Array[int] = []
	var locked: Array[int] = []
	# Nobody arms a command while the demo plays itself (item 33: AI vs AI).
	var armed := &"" if _watching() else _armed_action_id()
	for i in _action_buttons.size():
		var button := _action_buttons[i]
		if not offered[i]:
			button.disabled = true
			button.visible = false
			_slot_keys[i].visible = false
			_cards[i] = {}
			continue
		var reason := reasons[i]
		var forecast := (
			Battle.action_forecast(actions[i])
			if actions[i].kind == CombatAction.Kind.CAST and reason.is_empty() and hints[i].is_empty()
			else {}
		)
		button.disabled = not ready[i]
		button.tooltip_text = ""
		button.text = _tile_caption(actions[i], reason)
		var slot := slotted.find(i)
		_slot_keys[i].visible = slot >= 0
		_slot_keys[i].text = str(slot + 1)
		_slot_keys[i].theme_type_variation = "HudTileKey" if ready[i] else "HudTileKeyDim"
		_tile_costs[i].text = Battle.action_cost_text(actions[i])
		_cards[i] = _card_for(actions[i], reason, hints[i], forecast, slot)
		button.theme_type_variation = (
			"HudCommandTileArmed" if actions[i].id == armed and ready[i] else "HudCommandTile"
		)
		if slot >= 0:
			_place_action(i, _actions_box)
		elif ready[i]:
			_place_action(i, _spare_box)
			spare.append(i)
		else:
			_place_action(i, _locked_box)
			locked.append(i)
		button.visible = slot >= 0 or _show_all
	for slot: int in slotted.size():
		_actions_box.move_child(_action_buttons[slotted[slot]], slot)
	for place: int in spare.size():
		_spare_box.move_child(_action_buttons[spare[place]], place)
	for place: int in locked.size():
		_locked_box.move_child(_action_buttons[locked[place]], place)
	if _card_source != null and (not _card_source.is_visible_in_tree()):
		_hide_card(_card_source)
	elif _card_source != null:
		_show_card(_card_source)
	var off_bar := spare.size() + locked.size()
	_locked_count = off_bar
	_spare_box.visible = _show_all and not spare.is_empty()
	_locked_box.visible = _show_all and not locked.is_empty()
	_more_button.visible = (off_bar > 0 or _show_all) and not outcome_shown()
	# The count is what MORE adds that can be used now; locked commands wait inside it with
	# their reasons but are not a promise ("MORE · 50" counted every locked one).
	if _show_all:
		_more_button.text = tr("LESS")
	elif spare.is_empty():
		_more_button.text = tr("MORE")
	else:
		_more_button.text = tr("MORE · %d") % spare.size()

	# Autoplay (owner 2026-11-02, AI vs AI): the bar shows the acting unit's kit, but the
	# player has no orders to give, so nothing on it can be pressed.
	var watching := _watching()
	if watching:
		for button: Button in _action_buttons:
			button.disabled = true
		_more_button.visible = false
		_end_turn_button.disabled = true
		_withdraw_button.disabled = true
	elif not outcome_shown():
		_end_turn_button.disabled = false
		_withdraw_button.disabled = false
	var target := Battle.current_target()
	_target_button.visible = Battle.living_enemies().size() > 1 and not outcome_shown() and not watching
	_target_button.disabled = Battle.living_enemies().size() <= 1

	if is_instance_valid(_interface):
		var forecast_ctx := Battle.forecast_context()
		if not forecast_ctx.is_empty():
			_interface.set_forecast_context(forecast_ctx)
		_breakdown_button.set_pressed_no_signal(_interface.breakdown_visible())


## A slotted command sits on the hotbar; a usable unslotted one in MORE's flow; a locked one
## in MORE's locked flow, dimmed, its reason on the hover card. The tile is the same node
## everywhere, so its wiring never changes. `_refresh` orders the flows afterwards.
func _place_action(index: int, home: Container) -> void:
	var button := _action_buttons[index]
	if button.get_parent() == home:
		return
	button.get_parent().remove_child(button)
	home.add_child(button)


# --- hotbar (owner 2026-11-01: eight slots, auto-filled, keys 1–8) ---------------------------


## The showing member's slots for this refresh, as catalog indices in slot order. Slots stick
## for the battle, so a key always fires the same command: a slotted command keeps its slot
## while it is in the member's kit, dimmed when momentarily locked. Empty slots fill by role
## (`HotbarFill.default_fill`); a resolution, Defining Strike or parley that opens up joins on
## its own.
func _update_hotbar(
	actions: Array[CombatAction], ready: Array[bool], in_kit: Array[bool]
) -> Array[int]:
	var ally := Battle.current_ally()
	if ally != null:
		_hotbar_owner = ally.combat_id
	var count := mini(actions.size(), ready.size())
	var index_of: Dictionary = {}
	for i: int in count:
		index_of[actions[i].id] = i
	var slots: Array[StringName] = []
	for id: StringName in hotbar_ids():
		var i := int(index_of.get(id, -1))
		if i >= 0 and in_kit[i]:
			slots.append(id)
	if ally != null:
		slots.append_array(HotbarFill.default_fill(actions.slice(0, count), ready, in_kit, slots))
	_slots[_hotbar_owner] = slots
	if ally != null:
		# Commands surfacing together protect each other, so two openers never trade one slot
		# back and forth between refreshes.
		var surfacing: Array[StringName] = []
		for i: int in count:
			if ready[i] and _always_surfaces(actions[i]):
				surfacing.append(actions[i].id)
		for id: StringName in surfacing:
			_promote(_hotbar_owner, id, surfacing)
		slots = hotbar_ids()
	var indices: Array[int] = []
	for id: StringName in slots:
		indices.append(int(index_of[id]))
	return indices


## Commands that open up mid-fight and must never hide behind MORE.
static func _always_surfaces(action: CombatAction) -> bool:
	return (
		action.kind == CombatAction.Kind.RESOLUTION
		or action.kind == CombatAction.Kind.DEFINING_STRIKE
		or action.id == Battle.ACTION_SPEECH
	)


## A command chosen from MORE joins the bar: an open slot if there is one, else the slot its
## member used least this battle (ties: the later slot). Slot 1 is never given up, nor is a
## `protected` command.
func _promote(
	owner: StringName, action_id: StringName, protected: Array[StringName] = []
) -> void:
	var slots: Array[StringName] = []
	for id: Variant in _slots.get(owner, []):
		slots.append(StringName(id))
	if slots.has(action_id):
		return
	if slots.size() < HOTBAR_SIZE:
		slots.append(action_id)
	else:
		var tally: Dictionary = _uses.get(owner, {})
		var evict := -1
		for slot: int in range(slots.size() - 1, 0, -1):
			if protected.has(slots[slot]):
				continue
			if evict < 0 or int(tally.get(slots[slot], 0)) < int(tally.get(slots[evict], 0)):
				evict = slot
		if evict < 0:
			return
		slots[evict] = action_id
	_slots[owner] = slots


func _note_use(action_id: StringName) -> void:
	var ally := Battle.current_ally()
	if ally == null:
		return
	var tally: Dictionary = _uses.get(ally.combat_id, {})
	tally[action_id] = int(tally.get(action_id, 0)) + 1
	_uses[ally.combat_id] = tally
	_hotbar_owner = ally.combat_id
	if not hotbar_ids().has(action_id):
		_promote(ally.combat_id, action_id)
		_queue_refresh()


func _battlefield_has_cells() -> bool:
	if Battle.controller == null or Battle.controller.battlefield == null:
		return false
	return bool(Battle.controller.battlefield.capabilities().get("cells", false))


## #473: the actor rows of the snapshot the field currently presents, by combat id. Empty
## before the first presented event; callers then fall back to the live actor.
func _presented_rows() -> Dictionary:
	var rows: Dictionary = {}
	if not is_instance_valid(_interface):
		return rows
	var event := _interface.stage.presented_event()
	if event == null:
		return rows
	var snapshot: Dictionary = event.data.get("snapshot", {})
	for side: String in ["allies", "enemies"]:
		for row: Variant in snapshot.get(side, []):
			if row is Dictionary:
				rows[StringName(str((row as Dictionary).get("id", "")))] = row
	return rows


## HP as the field presents it: the presented snapshot's row, else the live actor.
func _presented_hp(actor: BattleActor, rows: Dictionary) -> Vector2i:
	var row: Dictionary = rows.get(actor.combat_id, {})
	if row.is_empty():
		return Vector2i(actor.hp, actor.max_hp)
	return Vector2i(int(row.get("hp", actor.hp)), int(row.get("max_hp", actor.max_hp)))


func _update_enemy_status() -> void:
	var target := Battle.current_target()
	if target == null:
		_enemy_lbl.text = "FOE  —"
		return
	var hp := _presented_hp(target, _presented_rows())
	_enemy_lbl.text = "FOE  %s  ·  HP %d / %d" % [target.display_name.to_upper(), hp.x, hp.y]


## One slim entry per ally — marker, name and HP on one line, a thin meter under it; the bar
## is a readout, not a card stack, and the unit plate carries the active member's detail.
## Owner 2026-11-02 (item 33 follow-up, "the screen is very busy"): a full party of five on
## two lines each overflowed the bar upward over the map, so each member is one line now.
## Entry children: [0] the HP row (marker, name, HP label), [1] the meter.
func _update_party_status() -> void:
	# Alone, the column would repeat the unit plate; it shows once there is company.
	var party_column := _party_box.get_parent() as Control
	party_column.visible = Battle.allies.size() > 1
	# The rows are rebuilt only when the company changes and are refreshed in place otherwise:
	# #681's probe timed the rebuild at ~2 ms of every paced enemy frame.
	if _party_row_allies != Battle.allies or _party_box.get_child_count() != Battle.allies.size():
		_build_party_rows()
	var rows := _presented_rows()
	for index: int in Battle.allies.size():
		var actor := Battle.allies[index]
		_fill_party_row(_party_box.get_child(index), actor, _presented_hp(actor, rows))


func _build_party_rows() -> void:
	for child in _party_box.get_children():
		child.free()
	_party_row_allies = Battle.allies.duplicate()
	for _actor: BattleActor in Battle.allies:
		var entry := VBoxContainer.new()
		entry.theme_type_variation = "HudPartyEntry"
		_party_box.add_child(entry)
		var hp_row := HBoxContainer.new()
		hp_row.name = "HPRow"
		hp_row.theme_type_variation = "HudPartyRow"
		entry.add_child(hp_row)
		var marker := Label.new()
		marker.name = "Marker"
		marker.custom_minimum_size = Vector2(12, 0)
		marker.theme_type_variation = "EyebrowLabel"
		hp_row.add_child(marker)
		var name_label := Label.new()
		name_label.name = "Name"
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.mouse_filter = Control.MOUSE_FILTER_PASS
		name_label.theme_type_variation = "StatLabel"
		hp_row.add_child(name_label)
		var hp := Label.new()
		hp.name = "HP"
		hp.theme_type_variation = "StatLabel"
		hp_row.add_child(hp)
		var bar := _make_meter()
		bar.name = "Meter"
		bar.custom_minimum_size = Vector2(0, 5)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		entry.add_child(bar)


## Writes one ally's row. A Label ignores a text it already shows, so an unchanged row costs no
## relayout.
func _fill_party_row(entry: Node, actor: BattleActor, hp_now: Vector2i) -> void:
	(entry.get_node("HPRow/Marker") as Label).text = (
		"▶" if actor == Battle.current_ally() and hp_now.x > 0 else "·"
	)
	var name_text := actor.display_name.to_upper()
	if hp_now.x <= 0:
		name_text += "  ·  FALLEN"
	var name_label := entry.get_node("HPRow/Name") as Label
	name_label.text = name_text
	name_label.tooltip_text = name_text
	(entry.get_node("HPRow/HP") as Label).text = "HP %d / %d" % [hp_now.x, hp_now.y]
	var bar := entry.get_node("Meter") as ProgressBar
	bar.max_value = hp_now.y
	bar.value = hp_now.x


## AP round economy: every command tile surfaces its AP cost (ratified
## `docs/fallout2-adoption-spec.md` Wave 1) on its badge and its card — this is the shipped
## scheduler's live cost display, not a Gate T-10 compatibility remnant.
func _tile_caption(action: CombatAction, reason: String = "") -> String:
	var caption := action.display_name.to_upper()
	if not reason.is_empty() and action.kind == CombatAction.Kind.RESOLUTION:
		caption += " · LOCKED"
	return caption


## The hover card's content for one command: name; costs; target, reach, tone and key; the
## effect; and why it is locked, or how to use it when the selected foe is out of reach.
func _card_for(
	action: CombatAction, reason: String, hint: String, forecast: Dictionary, slot: int
) -> Dictionary:
	var stats := PackedStringArray([Battle.action_cost_text(action)])
	if action.kind == CombatAction.Kind.CAST and not forecast.is_empty():
		stats.append(tr("Breath %d") % int(forecast.get("breath_cost", 0)))
		stats.append(tr("Soul %d") % int(forecast.get("soul_cost", 0.0)))
		var soul_stake := int(forecast.get("soul_on_fizzle", 0))
		if soul_stake > 0:
			stats.append(tr("+%d Soul on fizzle") % soul_stake)
		var tone_relief := float(forecast.get("fizzle_tone_relief", 0.0))
		if tone_relief > 0.0:
			# SR9: a held Tone's share of the chance, shown as its own step.
			stats.append(
				tr("Fizzle %.0f%% (Resonance %.0f%% → −%.0f)") % [
					float(forecast.get("fizzle_percent", 0.0)),
					float(forecast.get("fizzle_resonance", 0.0)),
					tone_relief,
				]
			)
		else:
			stats.append(tr("Fizzle %.0f%%") % float(forecast.get("fizzle_percent", 0.0)))
		var hush_tax := float(forecast.get("hush_fizzle_tax", 0.0))
		if hush_tax > 0.0:
			# Owner item 51 (d): the caster stands in a Hushwarden's field.
			stats.append(tr("Hushed +%.0f") % hush_tax)
	else:
		if action.breath_cost > 0:
			stats.append(tr("Breath %d") % action.breath_cost)
		if action.soul_cost > 0.0:
			stats.append(tr("Soul %d") % int(action.soul_cost))
	var reach := PackedStringArray([action.target_text()])
	if not action.reach_text().is_empty():
		reach.append(action.reach_text())
	var tone := _tone_name(action.element_id)
	if not tone.is_empty():
		reach.append(tr("tone %s") % tone)
	if slot >= 0:
		reach.append(tr("key %d") % (slot + 1))
	return {
		"title": action.display_name,
		"stats": "  ·  ".join(stats),
		"reach": "  ·  ".join(reach),
		"effect": action.effect_text(Battle.objects_present()),
		"lock": reason,
		"hint": "" if hint.is_empty() else tr("%s Click a foe on the field.") % hint,
	}


static func _tone_name(element_id: StringName) -> String:
	for tone: Dictionary in DS.WHEEL:
		if tone["id"] == String(element_id):
			return str(tone["name"])
	return ""


## The command a click on the field will use (the interface's armed pointer action).
func _armed_action_id() -> StringName:
	return _interface.selected_pointer_action() if is_instance_valid(_interface) else &""


# --- the hover card (owner 2026-11-02, item 33 follow-up) -----------------------------------


func _build_command_card() -> void:
	_command_card = PanelContainer.new()
	_command_card.name = "CommandCard"
	_command_card.theme_type_variation = "HudCommandCard"
	_command_card.top_level = true
	_command_card.visible = false
	_command_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_command_card.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_command_card.add_child(column)
	_card_title = _card_label(column, "HudCardTitle")
	_card_stats = _card_label(column, "HudCardStats")
	_card_reach = _card_label(column, "HudCardReach")
	_card_effect = _card_label(column, "HudCardEffect")
	_card_lock = _card_label(column, "HudCardLock")
	_card_hint = _card_label(column, "HudCardHint")
	add_child(_command_card)


func _card_label(parent: Container, type_variation: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = type_variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(CARD_WIDTH - DS.SPACE_5 * 2, 0)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _show_card(tile: Control) -> void:
	var index := int(tile.get_meta("index", -1))
	if index < 0 or index >= _cards.size() or _cards[index].is_empty():
		return
	var card: Dictionary = _cards[index]
	_card_source = tile
	_card_title.text = str(card["title"])
	_card_stats.text = str(card["stats"])
	_card_reach.text = str(card["reach"])
	_card_effect.text = str(card["effect"])
	_card_lock.text = str(card["lock"])
	_card_lock.visible = not _card_lock.text.is_empty()
	_card_hint.text = str(card["hint"])
	_card_hint.visible = not _card_hint.text.is_empty()
	_command_card.visible = true
	_command_card.reset_size()
	# The bar sits at the bottom of the screen, so the card opens above it, clear of the
	# bar's top edge (the field HUD's bar hosts this one).
	var rect := tile.get_global_rect()
	var card_size := _command_card.get_combined_minimum_size()
	var view := get_viewport_rect().size
	var ceiling := rect.position.y
	var host := get_parent_control()
	if host != null:
		ceiling = minf(ceiling, host.get_global_rect().position.y)
	var at := Vector2(rect.position.x, ceiling - card_size.y - DS.SPACE_4)
	if at.y < 0.0:
		at.y = rect.end.y + DS.SPACE_2
	at.x = clampf(at.x, 0.0, maxf(view.x - card_size.x, 0.0))
	_command_card.global_position = at


func _hide_card(tile: Control) -> void:
	if _command_card != null and tile == _card_source:
		_command_card.visible = false
		_card_source = null


## The card on screen, for tests and captures: {} when hidden.
func command_card_text() -> Dictionary:
	if _command_card == null or not _command_card.visible:
		return {}
	return {
		"title": _card_title.text, "stats": _card_stats.text, "reach": _card_reach.text,
		"effect": _card_effect.text, "lock": _card_lock.text if _card_lock.visible else "",
		"hint": _card_hint.text if _card_hint.visible else "",
	}


## A tile's card content for this refresh without hovering it (tests): {} when not offered.
func card_for_button(button: Button) -> Dictionary:
	var index := int(button.get_meta("index", -1))
	return _cards[index] if index >= 0 and index < _cards.size() else {}


func _balance_text() -> String:
	if Battle.balance <= -Battle.EXTREME_THRESHOLD:
		return "CHAOS  %d" % Battle.balance
	if Battle.balance >= Battle.EXTREME_THRESHOLD:
		return "ORDER  +%d" % Battle.balance
	return "CHAOS  ◀  %s  ▶  ORDER" % ("+%d" % Battle.balance if Battle.balance > 0 else str(Battle.balance))


# --- outcome -----------------------------------------------------------------------------


## The model resolves the finishing blow in the frame of the command; the field presents it
## over the next beats. The result is shown once the field has presented them (#473).
func _on_battle_ended(result: BattleResult) -> void:
	_refresh()
	_pending_result = result
	if is_instance_valid(_interface) and _interface.stage.is_presenting_beats():
		set_process(true)
		return
	_show_outcome()


func _process(_delta: float) -> void:
	if _pending_result == null:
		set_process(false)
		return
	if is_instance_valid(_interface) and _interface.stage.is_presenting_beats():
		return
	set_process(false)
	_refresh()
	_show_outcome()


func outcome_shown() -> bool:
	return is_instance_valid(_outcome_box) and _outcome_box.visible


func _show_outcome() -> void:
	var result := _pending_result
	_pending_result = null
	if result == null or outcome_shown():
		return
	_outcome_box.visible = true
	_action_scroll.visible = false
	_aim_host.visible = false
	_target_button.visible = false
	_more_button.visible = false
	_end_turn_button.disabled = true
	_withdraw_button.disabled = true
	append_log(result.message)
	if not result.cause.is_empty():
		append_log(result.cause)
	var outcome := Label.new()
	outcome.text = "ENCOUNTER RESOLVED"
	outcome.theme_type_variation = "EyebrowLabel"
	_outcome_box.add_child(outcome)
	var continue_button := _button(_outcome_box, "CONTINUE", _continue_after_battle.bind(result))
	continue_button.name = "ContinueButton"
	continue_button.custom_minimum_size = Vector2(220, 36)
	continue_button.theme_type_variation = "BronzeButton"


func _continue_after_battle(result: BattleResult) -> void:
	# #612: a kneeling enemy still waits on the choice; it is offered before the fight is left.
	if is_instance_valid(_interface) and _interface.open_pending_surrender():
		return
	if not result.succeeded() or result.spoils.is_empty():
		GameFlow.send_event("battle_end")
		return
	var panel := UIManager.open(UIManager.LOOT_PANEL) as LootPanel
	panel.configure("BATTLE SPOILS", result.spoils)
	panel.dismissed.connect(
		func(_remaining: Array[Dictionary]) -> void: GameFlow.send_event("battle_end"),
		CONNECT_ONE_SHOT,
	)
