class_name Screen
extends Control
## Base for every menu screen. Runs while the tree is paused, fills the viewport, and offers
## small helpers so each screen is mostly content, not layout boilerplate.

## Set by UIManager when this screen was opened by the state chart (e.g. the pause menu).
## Flow-owned screens close via a chart event, not a direct stack pop.
var flow_owned := false
var allow_back := true
signal transition_finished
var _transition_tween: Tween
var _content_tweens: Dictionary = {}

const SOUL_GAUGE_SCENE := preload("res://ui/hud/soul_gauge.tscn")

## The three M2 shell containers, populated by `_make_shell_window()` so a screen can
## add to the Header or the HudBar without rebuilding the shell itself.
var shell_header: HBoxContainer
var shell_body: MarginContainer
var shell_hud_bar: HBoxContainer
var shell_back_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _uses_ledger_style():
		theme = ThemeBuilder.build_ledger()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	call_deferred("_focus_first_control")


## Override: build this screen's UI here.
func _build() -> void:
	pass


func _uses_ledger_style() -> bool:
	return false


func _ledger_panel(content: Control, node_name: String, inset: bool = false) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.theme_type_variation = "LedgerInset" if inset else "LedgerPanel"
	panel.size_flags_horizontal = content.size_flags_horizontal
	panel.size_flags_vertical = content.size_flags_vertical
	panel.add_child(content)
	return panel


## Refresh only the changed content; never move the screen or restart its enter tween.
func _settle_content(content: Control) -> void:
	var previous := _content_tweens.get(content) as Tween
	if previous != null and previous.is_valid():
		previous.kill()
	content.modulate.a = 1.0
	if bool(GameState.get_setting("accessibility", "reduced_motion", false)):
		return
	content.modulate.a = 0.6
	var tween := content.create_tween()
	_content_tweens[content] = tween
	tween.tween_property(content, "modulate:a", 1.0, DS.DUR_FAST).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.finished.connect(func() -> void: _content_tweens.erase(content), CONNECT_ONE_SHOT)


func _focus_first_control() -> void:
	var focus_target := _find_first_focusable(self)
	if focus_target != null:
		focus_target.grab_focus()


func _find_first_focusable(node: Node) -> Control:
	for child in node.get_children():
		var control := child as Control
		if (
			control != null
			and control.visible
			and control.focus_mode != Control.FOCUS_NONE
			and (
				control is BaseButton
				or control is ItemList
				or control is LineEdit
				or control is Slider
			)
		):
			return control
		var nested := _find_first_focusable(child)
		if nested != null:
			return nested
	return null


## Default Back action — pop this screen off the UIManager stack.
func close() -> void:
	UIManager.back()


## The M2 full-screen shell: Screen -> MarginContainer -> VBox with exactly three
## children, Header / Body / HudBar (see design/ui-shell-conventions.md).
##
## Every screen except `inventory` now builds on this (#149). `_make_window()` below
## survives only because `inventory` still calls it; #126 rebuilds that screen and
## removes the helper with it.
##
## Returns the three containers in order. `HudBar` is empty and the caller fills
## it left-to-right; whatever else goes in, SoulGauge is always added LAST so it
## stays rightmost (DS rule).
func _make_shell() -> Array[Control]:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.theme_type_variation = "ScreenShellMargin"
	add_child(margin)

	var column := VBoxContainer.new()
	column.theme_type_variation = "ScreenShellColumn"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(column)

	var header := HBoxContainer.new()
	header.name = "Header"
	header.theme_type_variation = "ScreenHeader"
	column.add_child(header)

	var body := MarginContainer.new()
	body.name = "Body"
	# The Body is the only child that grows; Header and HudBar keep their heights.
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)

	var hud_bar := HBoxContainer.new()
	hud_bar.name = "HudBar"
	hud_bar.theme_type_variation = "ScreenHudBar"
	column.add_child(hud_bar)

	return [header, body, hud_bar] as Array[Control]


## `_make_shell()` plus the three pieces every migrated window-screen needs: a
## `TitleLabel` in the Header, a scrolling `ScreenContentColumn` in the Body, and the
## SoulGauge pinned rightmost in the HudBar. Returns the content column to fill, so a
## migrating screen keeps its existing body code and its existing focus order.
##
## `shell_header` / `shell_body` / `shell_hud_bar` are left set for screens that need
## to reach the Header or the bar. A screen adding to the HudBar must `move_child()`
## the SoulGauge back to last: it is always the rightmost element (DS rule).
##
## No per-node overrides here on purpose — all spacing comes from the type variations
## registered in `ui/theme/theme_builder.gd`.
## Screens are transparent overlays by default. Call this first in _build() for
## screens that must fully cover whatever is beneath them (the live scene, the
## main menu, the HUD layer) — same pattern as battle.gd's backdrop.
func _add_opaque_backdrop(color: Color = DS.VOID_1) -> void:
	if _uses_ledger_style():
		var stone := Control.new()
		stone.set_script(preload("res://ui/components/ledger_backdrop.gd"))
		stone.name = "Backdrop"
		add_child(stone)
		move_child(stone, 0)
		return
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = color
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	move_child(backdrop, 0)


## For a screen that is one list of commands or settings: rows hold a readable measure
## in the middle instead of running the width of the display.
func _center_column(column: Control) -> void:
	column.custom_minimum_size.x = float(DS.RAIL_W * 2)
	# ScrollContainer centres only a child that also expands.
	column.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER


func _make_shell_window(title_text: String) -> VBoxContainer:
	var shell := _make_shell()
	shell_header = shell[0] as HBoxContainer
	shell_body = shell[1] as MarginContainer
	shell_hud_bar = shell[2] as HBoxContainer

	var title := Label.new()
	title.name = "ScreenTitle"
	title.text = title_text
	title.theme_type_variation = "TitleLabel"
	shell_header.add_child(title)

	var column := VBoxContainer.new()
	column.name = "ScreenContent"
	column.theme_type_variation = "ScreenContentColumn"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if _uses_ledger_style():
		shell_body.add_child(column)
	else:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		shell_body.add_child(scroll)
		scroll.add_child(column)

	# An expanding spacer is what makes the gauge rightmost in an HBox; the gauge is
	# added last so anything a screen inserts later still lands to its left.
	var spacer := Control.new()
	spacer.name = "HudBarSpacer"
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shell_hud_bar.add_child(spacer)
	var gauge := SOUL_GAUGE_SCENE.instantiate() as Control
	# Before a game exists the Gauge would read a default 50% that belongs to nobody, so a screen
	# opened from the title, or character creation, shows none (owner item 73b).
	gauge.visible = GameFlow.game_in_progress()
	shell_hud_bar.add_child(gauge)

	return column


## Enter/exit per the shell conventions: fade + settle down 8px, never scale, never
## bounce. Driven from the state chart's `state_entered` / `state_exited` so the
## animation can never disagree with the flow state.
func play_enter() -> void:
	_play_shell_transition(true)


func play_exit() -> void:
	_play_shell_transition(false)


func _play_shell_transition(entering: bool) -> void:
	var duration := DS.DUR_BASE if entering else DS.DUR_FAST
	var reduced_motion := bool(GameState.get_setting("accessibility", "reduced_motion", false))
	var settle := 0.0 if reduced_motion else float(DS.SPACE_4)
	if is_instance_valid(_transition_tween):
		_transition_tween.kill()
	if entering:
		modulate.a = 0.0
		position.y = -settle
	elif reduced_motion:
		position.y = 0.0

	_transition_tween = create_tween()
	_transition_tween.set_parallel(true)
	_transition_tween.set_ease(Tween.EASE_OUT)
	_transition_tween.set_trans(Tween.TRANS_SINE)
	_transition_tween.tween_property(self, "modulate:a", 1.0 if entering else 0.0, duration)
	_transition_tween.tween_property(self, "position:y", 0.0 if entering else settle, duration)
	_transition_tween.finished.connect(transition_finished.emit, CONNECT_ONE_SHOT)


## Dimmed full-screen backdrop + a centered panel. Returns the VBox to fill with content.
##
## DEPRECATED by the M2 shell (#125/#149). `ui/screens/inventory.gd` is the only
## remaining caller — deliberately kept rather than deleted so #126 can migrate that
## screen once, on its own rebuild. Delete this helper with that migration; do not add
## new callers.
func _make_window(title_text: String, min_size: Vector2 = Vector2(520, 420)) -> VBoxContainer:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	# The design sizes are the preferred desktop sizes, not a hard requirement. A
	# small window must still leave room for the panel margins and a usable scroll
	# area instead of letting content spill outside the panel.
	var viewport_size := get_viewport_rect().size
	if viewport_size.x < 1.0 or viewport_size.y < 1.0:
		viewport_size = Vector2(1280, 720)
	var available_size := Vector2(
		maxf(320.0, viewport_size.x - 48.0), maxf(240.0, viewport_size.y - 48.0)
	)
	panel.custom_minimum_size = Vector2(
		minf(min_size.x, available_size.x), minf(min_size.y, available_size.y)
	)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.theme_type_variation = "ScreenWindowMargin"
	panel.add_child(margin)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.theme_type_variation = "ScreenContentColumn"
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(vbox)

	var title := Label.new()
	title.text = title_text
	title.theme_type_variation = "TitleLabel"
	vbox.add_child(title)
	vbox.add_child(HSeparator.new())
	return vbox


func _menu_button(box: Container, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(220, 36)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(cb)
	box.add_child(b)
	return b


func _section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "HeadingLabel"
	return l


## U3 (owner-approved plan, 2026-11-01): every shell screen puts BACK at the left end of its
## HUD bar at the standard width, opposite the gauge — never a full-width bar under the content.
## A screen without a shell (a bare `_make_window`) still gets it at the foot of its box.
func _add_back_button(box: Container, text: String = "Back") -> void:
	if shell_hud_bar != null:
		shell_back_button = _menu_button(shell_hud_bar, text, close)
		shell_back_button.name = "ShellBack"
		if _uses_ledger_style():
			shell_back_button.custom_minimum_size.y = DS.CONTROL_H_LG
		shell_hud_bar.move_child(shell_back_button, 0)
		return
	box.add_child(HSeparator.new())
	shell_back_button = _menu_button(box, text, close)
