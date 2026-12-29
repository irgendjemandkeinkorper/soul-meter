extends GdUnitTestSuite
## Owner 2026-11-01, combat presentation on the one bar: the bar's buttons route to the same
## Battle / controller commands the old command dock did, hovering an enemy quotes it in a
## small tooltip, the breakdown popover is closed until the bar's button or the key opens it,
## and combat end retracts the combat parts.

const TEST_ROOM_SCENE := "res://world/test_room.tscn"
const HOSTILE_SCENE := "res://actors/hostile/hostile.tscn"

var _game_state_before: Dictionary
var _saved_party: Array[PartyMember] = []


func before_test() -> void:
	_game_state_before = GameState.to_dict().duplicate(true)
	_saved_party = GameState.party.duplicate()
	get_tree().root.size = Vector2i(1920, 1080)


func after_test() -> void:
	if Battle.session_active:
		Battle._end_session(null)
	Battle.controller = null
	Battle.allies.clear()
	Battle.enemies.clear()
	Battle._combat_history.clear()
	Battle.ended = true
	UIManager.close_all()
	GameState.from_dict(_game_state_before)
	GameState.party.clear()
	for member: PartyMember in _saved_party:
		GameState.party.append(member)


func test_bar_actions_route_to_the_same_controller_commands() -> void:
	var session := await _session("CommandWight")
	var hud: FieldHUD = session.hud
	var bar: CombatBar = hud.combat_bar
	var foe := (session.hostile as Hostile).battle_actor()
	await _until_presented(hud.battle_interface.stage)
	assert_int(Battle.controller.state).is_equal(CombatController.State.ALLY_TURN)
	var ally := Battle.controller.active_actor()

	# GUARD resolves through the controller: the actor guards and an action_resolved event lands.
	var history_before := Battle._combat_history.size()
	_press(bar, "GUARD")
	assert_bool(ally.guarding).is_true()
	assert_str(_resolved_action_since(history_before, ally)).is_equal("guard")

	# STRIKE arms the pointer action and strikes the current target through Battle.use_action.
	await _until_presented(hud.battle_interface.stage)
	await _await_ally_turn()
	var striker := Battle.controller.active_actor()
	history_before = Battle._combat_history.size()
	_press(bar, "STRIKE")
	assert_str(_resolved_action_since(history_before, striker)).is_equal("strike")

	# END TURN hands the turn on.
	await _until_presented(hud.battle_interface.stage)
	await _await_ally_turn()
	var active_before := Battle.controller.active_actor()
	var acted_before: Array = Battle.controller.snapshot().get("turn_order", [])
	(bar.get("_end_turn_button") as Button).pressed.emit()
	assert_bool(
		Battle.controller.active_actor() != active_before
		or Battle.controller.state != CombatController.State.ALLY_TURN
		or Battle.ended
		or Battle.controller.snapshot().get("turn_order", []) != acted_before
	).override_failure_message("END TURN must call Battle.end_turn()").is_true()

	# WITHDRAW flees through Battle.flee.
	await _until_presented(hud.battle_interface.stage)
	(bar.get("_withdraw_button") as Button).pressed.emit()
	assert_bool(Battle.ended).is_true()
	assert_int(Battle.last_result.state).is_equal(BattleResult.State.FLED)
	await _close(session)


func test_enemy_hover_quotes_name_hp_hit_chance_and_damage() -> void:
	var session := await _session("HoverWight")
	var hud: FieldHUD = session.hud
	var interface := hud.battle_interface
	await _until_presented(interface.stage)
	await _await_ally_turn()
	var foe := (session.hostile as Hostile).battle_actor()
	var cell: Vector2i = Battle.controller.battlefield.cell_of(foe)
	interface.select_pointer_action(&"strike")
	interface._on_tile_hovered({"x": cell.x, "y": cell.y})
	var preview := interface.stage.target_preview
	assert_bool(preview.visible).is_true()
	assert_str((preview.get_node("Column/TargetName") as Label).text).is_equal(foe.display_name)
	var quote := (preview.get_node("Column/Quote") as Label).text
	var forecast := Battle.controller.forecast_action(Battle.controller.action_by_id(&"strike"), foe, {})
	assert_str(quote).contains("HP %d / %d" % [foe.hp, foe.max_hp])
	assert_str(quote).contains("HIT %d%%" % int(forecast["resolution"]["accuracy_breakdown"]["effective_hit_chance"]))
	assert_str(quote).contains("%d DMG" % int(forecast["damage_on_hit"]))
	# The tooltip stays small: a few lines, not the breakdown.
	assert_int(quote.split("\n").size()).is_less_equal(4)
	assert_bool(interface.breakdown_visible()).is_false()
	interface._on_pointer_cleared()
	assert_bool(preview.visible).is_false()
	await _close(session)


func test_breakdown_popover_opens_from_the_bar_button_and_the_key() -> void:
	var session := await _session("BreakdownWight")
	var hud: FieldHUD = session.hud
	var interface := hud.battle_interface
	var popover := interface.tactical_popover
	assert_bool(popover.visible).is_false()
	assert_bool(interface.tactical_data.is_visible_in_tree()).is_false()
	var button := hud.combat_bar.get("_breakdown_button") as Button
	button.pressed.emit()
	assert_bool(popover.visible).is_true()
	assert_bool(button.button_pressed).is_true()
	assert_bool(interface.tactical_data.is_visible_in_tree()).is_true()
	assert_bool(interface.act_target_panel.is_visible_in_tree()).is_true()
	# It is one compact popover above the bar, not a docked panel.
	await get_tree().process_frame
	var bar_rect := hud.bar().get_global_rect()
	var viewport := get_tree().root.get_visible_rect()
	assert_float(popover.size.x).is_less(viewport.size.x * 0.4)
	assert_float(popover.size.y).is_less(viewport.size.y * 0.7)
	assert_bool(popover.get_global_rect().intersects(bar_rect)).is_false()
	button.pressed.emit()
	assert_bool(popover.visible).is_false()
	var key := InputEventAction.new()
	key.action = &"combat_breakdown"
	key.pressed = true
	get_tree().root.push_input(key)
	await get_tree().process_frame
	assert_bool(popover.visible).is_true()
	assert_bool(button.button_pressed).is_true()
	get_tree().root.push_input(key)
	await get_tree().process_frame
	assert_bool(popover.visible).is_false()
	await _close(session)


func test_combat_end_retracts_the_combat_parts() -> void:
	var session := await _session("RetractWight")
	var hud: FieldHUD = session.hud
	var bar := hud.bar()
	await get_tree().create_timer(DS.DUR_BASE + 0.05).timeout
	assert_float(bar.size.y).is_equal_approx(FieldHUD.COMBAT_BAR_HEIGHT, 1.0)
	assert_bool(hud.combat_active()).is_true()
	assert_bool((bar.get_node("BarColumn") as CanvasItem).visible).is_false()
	hud.exit_combat()
	assert_bool(hud.combat_active()).is_false()
	assert_object(hud.combat_bar).is_null()
	assert_object(hud.find_child("BattleInterface", true, false)).is_null()
	assert_object(bar.find_child("CombatBar", true, false)).is_null()
	assert_bool((bar.get_node("BarColumn") as CanvasItem).visible).is_true()
	assert_int(bar.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
	await get_tree().create_timer(DS.DUR_BASE + 0.05).timeout
	assert_float(bar.size.y).is_equal_approx(FieldHUD.EXPLORE_BAR_HEIGHT, 1.0)
	assert_object((session.field as FieldMap).combat_overlay()).is_null()
	await _close(session)


func test_the_outcome_takes_the_aim_row_down() -> void:
	var session := await _session("OutcomeWight")
	var bar: CombatBar = session.hud.combat_bar
	var interface := bar.get("_interface") as BattleInterface
	var foe := (session.hostile as Hostile).battle_actor()
	var cell: Vector2i = Battle.controller.battlefield.cell_of(foe)
	interface.select_pointer_action(&"strike")
	interface._on_tile_hovered({"x": cell.x, "y": cell.y})
	await get_tree().process_frame
	var host := bar.find_child("AimRow", true, false) as Control
	assert_bool(host.visible).is_true()
	bar.set("_pending_result", BattleResult.new())
	bar._show_outcome()
	await get_tree().process_frame
	assert_bool(host.visible).override_failure_message("AIM sits under ENCOUNTER RESOLVED").is_false()
	await _close(session)


## Ruling 4: the combat parts slide in with the bar, a brief edge vignette, a sound and one
## log line, all inside 0.5 s; reduced motion skips the motion and lands the bar at once.
func test_entry_cue_finishes_inside_half_a_second_and_honours_reduced_motion() -> void:
	var session := await _session("CueWight")
	var hud: FieldHUD = session.hud
	var interface: BattleInterface = hud.battle_interface
	assert_bool(interface.vignette.visible).is_true()
	assert_str(hud.combat_bar.log_lines()[0]).is_equal("COMBAT BEGINS")
	assert_object(hud.find_child("CombatAudio", false, false)).is_not_null()
	await get_tree().create_timer(0.5).timeout
	assert_bool(interface.vignette.visible).is_false()
	assert_float(hud.bar().size.y).is_equal_approx(FieldHUD.COMBAT_BAR_HEIGHT, 1.0)
	assert_float(hud.combat_bar.modulate.a).is_equal_approx(1.0, 0.001)
	await _close(session)

	GameState.set_setting("accessibility", "reduced_motion", true)
	var still := await _session("StillWight")
	var still_hud: FieldHUD = still.hud
	assert_bool(still_hud.battle_interface.vignette.visible).is_false()
	assert_float(still_hud.bar().size.y).is_equal_approx(FieldHUD.COMBAT_BAR_HEIGHT, 1.0)
	assert_float(still_hud.combat_bar.modulate.a).is_equal_approx(1.0, 0.001)
	still_hud.exit_combat()
	await get_tree().process_frame
	assert_float(still_hud.bar().size.y).is_equal_approx(FieldHUD.EXPLORE_BAR_HEIGHT, 1.0)
	GameState.set_setting("accessibility", "reduced_motion", false)
	await _close(still)


## Review 2026-11-01: on a normal player turn the ready commands read at full label width
## with no scrolling; the locked rest sits behind MORE with its lock reasons; every command
## stays reachable. Owner: the bar must also fit at 1366 x 768.
func test_ready_commands_fit_unclipped_without_scrolling_at_1920() -> void:
	var session := await _session("FitWight")
	await _assert_bar_fits(session)
	await _close(session)


## The project scales its 1920 x 1080 canvas to the window (canvas_items stretch), so the
## owner's 1366 x 768 minimum renders the same layout at 0.71: it must still fit and clip
## nothing.
func test_the_bar_fits_unclipped_at_1366_by_768() -> void:
	get_tree().root.size = Vector2i(1366, 768)
	await get_tree().process_frame
	assert_vector(get_tree().root.size).is_equal(Vector2i(1366, 768))
	var session := await _session("NarrowWight")
	await _assert_bar_fits(session)
	var hud: FieldHUD = session.hud
	# Half a pixel of slack: at 0.71 scale the bar can land at y = 884.0002 (bottom
	# 1080.0002), float residue that a strict encloses() reads as overflow.
	var logical := get_tree().root.get_visible_rect().grow(0.5)
	assert_bool(logical.encloses(hud.bar().get_global_rect())).override_failure_message(
		"bar %s leaves the visible rect %s" % [hud.bar().get_global_rect(), logical]
	).is_true()
	await _close(session)
	get_tree().root.size = Vector2i(1920, 1080)
	await get_tree().process_frame


## A named pair in a real fight grew the bar 26 px into the Soul Gauge's reserve.
func test_a_named_party_keeps_the_bar_out_of_the_gauges_reserve() -> void:
	var lead := GameState.protagonist()
	var lead_name := lead.display_name
	lead.display_name = "Marrowgate Vess"
	var party: Array[PartyMember] = [lead]
	party.append_array(GameState.recruitable_candidates().slice(0, 2))
	GameState.set_party(party)
	var session := await _session("ReserveWight")
	await _until_presented((session.hud as FieldHUD).battle_interface.stage)
	_await_ally_turn()
	await get_tree().create_timer(DS.DUR_BASE + 0.1).timeout
	await get_tree().process_frame
	var bar: CombatBar = (session.hud as FieldHUD).combat_bar
	var widths := PackedStringArray()
	for child: Node in bar.get_children():
		var part := child as Control
		if part != null and part.visible:
			widths.append("%s=%d" % [part.name, part.get_combined_minimum_size().x])
	var room := bar.get_parent_control().size.x - 24.0 - 270.0
	var needed := bar.get_combined_minimum_size().x
	await _close(session)
	lead.display_name = lead_name
	assert_float(needed).override_failure_message(
		"bar needs %d of %d: %s" % [needed, room, ", ".join(widths)]
	).is_less_equal(room)


func _assert_bar_fits(session: Dictionary) -> void:
	var hud: FieldHUD = session.hud
	var bar: CombatBar = hud.combat_bar
	var interface := hud.battle_interface
	await _until_presented(interface.stage)
	await _await_ally_turn()
	await get_tree().create_timer(DS.DUR_BASE + 0.1).timeout
	await get_tree().process_frame
	var host := hud.bar()
	var host_rect := host.get_global_rect()
	assert_bool(host_rect.encloses(bar.get_global_rect())).override_failure_message(
		"combat bar %s overflows the bar %s" % [bar.get_global_rect(), host_rect]
	).is_true()
	var gauge := host.find_child("SoulGauge", true, false) as Control
	assert_bool(bar.get_global_rect().intersects(gauge.get_global_rect())).override_failure_message(
		"combat bar overlaps the soul gauge"
	).is_false()
	# The hotbar: eight icon tiles, keyed 1–8 in order, inside the command column, no
	# scrolling needed (owner 2026-11-02, item 33 follow-up).
	var column := bar.find_child("CommandColumn", true, false) as Control
	var scroll := bar.find_child("ActionScroll", true, false) as ScrollContainer
	var stack := scroll.get_node("ActionStack") as Control
	var hotbar := bar.hotbar_buttons()
	assert_int(hotbar.size()).is_equal(CombatBar.HOTBAR_SIZE)
	assert_int(bar.ready_buttons().size()).is_greater_equal(2)
	for slot: int in hotbar.size():
		var key := hotbar[slot].get_node("SlotKey") as Label
		assert_bool(key.is_visible_in_tree()).is_true()
		assert_str(key.text).is_equal(str(slot + 1))
		_assert_unclipped(hotbar[slot], column)
		# The key number and the AP badge sit in the tile's top corners, clear of each other.
		var cost := hotbar[slot].get_node("TileCost") as Label
		assert_bool(hotbar[slot].get_global_rect().grow(0.5).encloses(key.get_global_rect())).is_true()
		assert_bool(hotbar[slot].get_global_rect().grow(0.5).encloses(cost.get_global_rect())).is_true()
		assert_bool(key.get_global_rect().intersects(cost.get_global_rect())).is_false()
		assert_object(hotbar[slot].icon).override_failure_message("%s has no glyph" % hotbar[slot].text).is_not_null()
	assert_float(stack.size.y).override_failure_message(
		"the hotbar needs scrolling: stack %s in scroll %s" % [stack.size, scroll.size]
	).is_less_equal(scroll.size.y + 0.5)
	assert_int(bar.visible_action_buttons().size()).is_equal(hotbar.size())
	# The plate, the party rows and the turn controls read whole too.
	for label: Label in bar.active_unit_plate.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and not label.text.is_empty():
			_assert_label_fits(label)
	for label: Label in (bar.find_child("PartyRows", true, false) as Node).find_children("*", "Label", true, false):
		if label.is_visible_in_tree():
			_assert_label_fits(label)
	for name: String in ["EndTurnButton", "WithdrawButton", "BreakdownButton", "MoreButton", "TargetButton"]:
		var button := bar.find_child(name, true, false) as Button
		if button != null and button.is_visible_in_tree():
			_assert_unclipped(button, bar)
	# The footer line holds together: FOE readout, MORE and TARGET inside the column; while
	# an aimed action quotes a hovered enemy, the AIM row takes that line instead.
	var footer := bar.command_footer()
	assert_bool(column.get_global_rect().grow(1.0).encloses(footer.get_global_rect())).is_true()
	assert_float(footer.size.x).is_greater_equal(footer.get_combined_minimum_size().x - 0.5)
	var foe := (session.hostile as Hostile).battle_actor()
	var cell: Vector2i = Battle.controller.battlefield.cell_of(foe)
	interface.select_pointer_action(&"strike")
	interface._on_tile_hovered({"x": cell.x, "y": cell.y})
	await get_tree().process_frame
	var aim_row := bar.find_child("AimRow", true, false) as Control
	assert_bool(aim_row.is_visible_in_tree()).override_failure_message("AIM shows for an aimed action").is_true()
	assert_bool((bar.find_child("FoeReadout", true, false) as Control).visible).is_false()
	assert_float(footer.size.x).override_failure_message("the AIM line spills").is_greater_equal(
		footer.get_combined_minimum_size().x - 0.5
	)
	assert_bool(column.get_global_rect().grow(1.0).encloses(footer.get_global_rect())).is_true()
	assert_float(stack.size.y).override_failure_message(
		"aiming must not push the ready commands into a scroll: stack %s in scroll %s (footer %s)" % [
			stack.size, scroll.size, footer.size
		]
	).is_less_equal(scroll.size.y + 0.5)
	assert_float(footer.size.y).override_failure_message("the AIM line stays one row").is_less_equal(26.0)
	# The armed aim outlives the hover (the player must leave the body to reach the row).
	interface._on_pointer_cleared()
	await get_tree().process_frame
	assert_bool(aim_row.visible).is_true()
	assert_bool((bar.find_child("MoreButton", true, false) as Control).visible).is_true()
	# MORE shows every command off the hotbar as tiles: the usable ones first, then the locked
	# ones dimmed, each with its lock reason on its hover card.
	var more := bar.find_child("MoreButton", true, false) as Button
	var actions := Battle.available_actions()
	var buttons: Array = bar.get("_action_buttons")
	var off_bar := 0
	var usable_off_bar := 0
	for i: int in actions.size():
		if actions[i].kind != CombatAction.Kind.MOVE and not hotbar.has(buttons[i]):
			off_bar += 1
			if not (buttons[i] as Button).disabled:
				usable_off_bar += 1
	assert_bool(more.visible).is_equal(off_bar > 0)
	if off_bar > 0:
		# Owner playtest 2026-11-02: MORE counts what it adds that can be used now.
		assert_str(more.text).is_equal("MORE · %d" % usable_off_bar if usable_off_bar > 0 else "MORE")
		more.button_pressed = true
		await get_tree().process_frame
		assert_bool(bar.showing_all()).is_true()
		assert_str(more.text).is_equal("LESS")
		for i: int in actions.size():
			var button := buttons[i] as Button
			if actions[i].kind == CombatAction.Kind.MOVE:
				continue
			assert_bool(button.is_visible_in_tree()).override_failure_message(
				"MORE must offer every command; %s is missing" % button.text
			).is_true()
			# Listed rows scroll inside the bar: check width, not the scrolled-away height.
			assert_bool(button.clip_text).is_false()
			assert_float(button.size.x).is_greater_equal(button.get_combined_minimum_size().x - 0.5)
			assert_float(button.global_position.x + button.size.x).is_less_equal(column.get_global_rect().end.x + 1.0)
			if hotbar.has(button):
				continue
			if button.disabled:
				assert_str(String(button.get_parent().name)).is_equal("Locked")
				assert_str(str(bar.card_for_button(button).get("lock", ""))).override_failure_message(
					"%s shows no lock reason" % button.text
				).is_not_empty()
			else:
				assert_str(String(button.get_parent().name)).override_failure_message(
					"usable %s should sit in MORE's flow" % button.text
				).is_equal("Spare")
		more.button_pressed = false
		await get_tree().process_frame
		assert_bool(bar.showing_all()).is_false()
		assert_int(bar.visible_action_buttons().size()).is_equal(hotbar.size())


func _assert_unclipped(button: Button, within: Control) -> void:
	assert_bool(button.clip_text).override_failure_message("%s clips its label" % button.text).is_false()
	assert_float(button.size.x).override_failure_message(
		"%s is narrower than its label" % button.text
	).is_greater_equal(button.get_combined_minimum_size().x - 0.5)
	assert_bool(within.get_global_rect().grow(1.0).encloses(button.get_global_rect())) \
		.override_failure_message("%s at %s spills out of %s" % [button.text, button.get_global_rect(), within.name]) \
		.is_true()


func _assert_label_fits(label: Label) -> void:
	var font := label.get_theme_font("font")
	var width := font.get_string_size(
		label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")
	).x
	assert_float(label.size.x).override_failure_message(
		"label '%s' is clipped: needs %.0f px, has %.0f" % [label.text, width, label.size.x]
	).is_greater_equal(width - 0.5)


## Owner 2026-11-01: Space ends the turn, only on the player's turn and never while a text
## field or the breakdown popover holds focus.
func test_space_ends_the_turn_only_on_the_players_turn_and_without_focus() -> void:
	var session := await _session("SpaceWight")
	var hud: FieldHUD = session.hud
	var interface := hud.battle_interface
	await _until_presented(interface.stage)
	await _await_ally_turn()
	assert_bool(interface.end_turn_allowed()).is_true()
	var space := InputEventAction.new()
	space.action = &"combat_end_turn"
	space.pressed = true

	var text_field := LineEdit.new()
	hud.add_child(text_field)
	text_field.grab_focus()
	await get_tree().process_frame
	assert_bool(interface.end_turn_allowed()).override_failure_message("a focused text field blocks Space").is_false()
	var before := _enemy_turns()
	get_tree().root.push_input(space)
	await get_tree().process_frame
	assert_int(_enemy_turns()).is_equal(before)
	text_field.release_focus()
	text_field.queue_free()

	interface.set_breakdown_visible(true)
	var popover_button := Button.new()
	interface.tactical_popover.add_child(popover_button)
	popover_button.grab_focus()
	await get_tree().process_frame
	assert_bool(interface.end_turn_allowed()).override_failure_message("a focused popover blocks Space").is_false()
	get_tree().root.push_input(space)
	await get_tree().process_frame
	assert_int(_enemy_turns()).is_equal(before)
	popover_button.release_focus()
	popover_button.queue_free()
	interface.set_breakdown_visible(false)
	await get_tree().process_frame

	assert_bool(interface.end_turn_allowed()).is_true()
	get_tree().root.push_input(space)
	await get_tree().process_frame
	assert_int(_enemy_turns()).override_failure_message("Space on the player's turn ends it").is_equal(before + 1)
	await _close(session)


## #711: a third wait in a row is refused by rule. The refusal has to reach the log, or END TURN
## and Space look dead to the player.
func test_a_refused_end_turn_says_why_in_the_log() -> void:
	var session := await _session("WaitCapWight")
	var bar: CombatBar = (session.hud as FieldHUD).combat_bar
	await _until_presented((session.hud as FieldHUD).battle_interface.stage)
	await _await_ally_turn()
	var controller := Battle.controller
	var actor := controller.active_actor()
	var state := controller.scheduler.to_dict()
	state["consecutive_waits"][String(actor.combat_id)] = 2
	controller.scheduler.from_dict(state)

	bar.press_end_turn()

	assert_object(controller.active_actor()).is_same(actor)
	assert_str("\n".join(bar.log_lines())).contains("must act after waiting twice")
	await _close(session)


## Owner 2026-11-01: an eight-slot hotbar, auto-filled. Slot 1 is Strike and slot 2 Guard;
## the fill takes one command per role, at most two weapon arts and two spells, and the
## number keys fire the slots under Space's guards.
func test_the_hotbar_fills_by_role_and_number_keys_fire_its_slots() -> void:
	var session := await _session("HotbarWight")
	var hud: FieldHUD = session.hud
	var bar: CombatBar = hud.combat_bar
	var interface := hud.battle_interface
	await _until_presented(interface.stage)
	await _await_ally_turn()
	await get_tree().process_frame
	var ids := bar.hotbar_ids()
	assert_int(ids.size()).is_equal(CombatBar.HOTBAR_SIZE)
	assert_str(String(ids[0])).is_equal("strike")
	assert_str(String(ids[1])).is_equal("guard")
	var roles: Dictionary = {}
	var last_role := -1
	for id: StringName in ids:
		var role := HotbarFill.slot_role(CombatActionCatalog.by_id(id))
		roles[role] = int(roles.get(role, 0)) + 1
		if int(HotbarFill.ROLE_QUOTA.get(role, 0)) > 0:
			assert_int(role).override_failure_message("role order broken in %s" % [ids]).is_greater_equal(last_role)
			last_role = role
	assert_int(int(roles.get(HotbarFill.SlotRole.WEAPON_ART, 0))).is_less_equal(2)
	assert_int(int(roles.get(HotbarFill.SlotRole.SPELL, 0))).is_less_equal(2)
	# Chargen's "In a fight" row previews this exact bar for the same member.
	var acting := Battle.current_ally()
	if acting != null and acting.source_member != null:
		var preview: Array[StringName] = []
		for action: CombatAction in KitPreview.hotbar(acting.source_member):
			preview.append(action.id)
		assert_array(preview).override_failure_message(
			"chargen preview %s vs battle bar %s (patron %s)" % [preview, ids, acting.source_member.patron]
		).is_equal(ids)

	# Key 2 is Guard, but not while a text field holds focus.
	var ally := Battle.controller.active_actor()
	var key_two := InputEventAction.new()
	key_two.action = &"combat_slot_2"
	key_two.pressed = true
	var text_field := LineEdit.new()
	hud.add_child(text_field)
	text_field.grab_focus()
	await get_tree().process_frame
	get_tree().root.push_input(key_two)
	await get_tree().process_frame
	assert_bool(ally.guarding).override_failure_message("a focused text field blocks the keys").is_false()
	text_field.release_focus()
	text_field.queue_free()
	await get_tree().process_frame
	var history_before := Battle._combat_history.size()
	get_tree().root.push_input(key_two)
	await get_tree().process_frame
	assert_bool(ally.guarding).override_failure_message("key 2 fires slot 2 (Guard)").is_true()
	assert_str(_resolved_action_since(history_before, ally)).is_equal("guard")
	await _close(session)


## A command chosen from MORE joins the hotbar in the least-used slot (ties: the later one);
## the other slots keep their keys.
func test_a_command_chosen_from_more_takes_the_least_used_slot() -> void:
	var session := await _session("PromoteWight")
	var hud: FieldHUD = session.hud
	var bar: CombatBar = hud.combat_bar
	await _until_presented(hud.battle_interface.stage)
	await _await_ally_turn()
	await get_tree().process_frame
	var before := bar.hotbar_ids()
	# Slot 7 has been used, so the tie between the unused slots goes to slot 8.
	var tally: Dictionary = {before[6]: 2}
	(bar.get("_uses") as Dictionary)[Battle.current_ally().combat_id] = tally
	bar.set_show_all(true)
	await get_tree().process_frame
	var spare := bar.find_child("Spare", true, false) as Container
	assert_int(spare.get_child_count()).override_failure_message("MORE offers no usable spare command").is_greater(0)
	var chosen := spare.get_child(0) as Button
	var actions := Battle.available_actions()
	var chosen_id := actions[int(chosen.get_meta("index", -1))].id
	chosen.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var after := bar.hotbar_ids()
	assert_int(after.size()).is_equal(CombatBar.HOTBAR_SIZE)
	assert_str(String(after[7])).is_equal(String(chosen_id))
	for slot: int in 7:
		assert_str(String(after[slot])).override_failure_message("slot %d moved" % (slot + 1)).is_equal(String(before[slot]))
	# Two commands surfacing together (say, two resolutions opening at once) protect each
	# other: the second takes another slot instead of evicting the first.
	var owner := Battle.current_ally().combat_id
	var pair: Array[StringName] = [&"opener-a", &"opener-b"]
	bar._promote(owner, pair[0], pair)
	bar._promote(owner, pair[1], pair)
	var with_openers := bar.hotbar_ids()
	assert_bool(with_openers.has(pair[0]) and with_openers.has(pair[1])).override_failure_message(
		"both openers keep a slot: %s" % [with_openers]
	).is_true()
	assert_str(String(with_openers[0])).is_equal(String(before[0]))
	await _close(session)


## A momentary lock dims a slot but never empties it, so every key keeps its command and a
## dimmed slot's key does nothing. Any refusal other than another class's action or an
## unowned perk is momentary; the battle-state refusal stands in for one here because the
## test room's charge-time scheduler never refuses on cost.
func test_slots_hold_their_commands_while_momentarily_locked() -> void:
	var session := await _session("DryWight")
	var hud: FieldHUD = session.hud
	var bar: CombatBar = hud.combat_bar
	await _until_presented(hud.battle_interface.stage)
	await _await_ally_turn()
	await get_tree().process_frame
	var before := bar.hotbar_ids()
	Battle.ended = true
	bar._refresh()
	assert_array(bar.hotbar_ids()).is_equal(before)
	var slotted := bar.hotbar_buttons()
	assert_int(slotted.size()).is_equal(CombatBar.HOTBAR_SIZE)
	for button: Button in slotted:
		assert_bool(button.disabled).override_failure_message("%s should be dimmed" % button.text).is_true()
		assert_str(str(bar.card_for_button(button).get("lock", ""))).is_not_empty()
	var history_before := Battle._combat_history.size()
	bar.press_slot(0)
	assert_int(Battle._combat_history.size()).is_equal(history_before)
	Battle.ended = false
	bar._refresh()
	assert_array(bar.hotbar_ids()).is_equal(before)
	assert_bool(bar.hotbar_buttons()[1].disabled).override_failure_message("Guard is usable again").is_false()
	await _close(session)


## Owner 2026-11-02 (item 33 follow-up): "abilities behind icons with a hover tooltip". A tile
## with a Wheel tone shows that tone's glyph; hovering a tile opens one card above the bar with
## the name, the AP, the target and reach, and the effect; leaving the tile closes it.
func test_command_tiles_show_glyphs_and_a_hover_card() -> void:
	var session := await _session("CardWight")
	var hud: FieldHUD = session.hud
	var bar: CombatBar = hud.combat_bar
	await _until_presented(hud.battle_interface.stage)
	await _await_ally_turn()
	await get_tree().process_frame
	var buttons: Array = bar.get("_action_buttons")
	var actions := Battle.available_actions()
	var toned := 0
	for i: int in actions.size():
		var tile := buttons[i] as Button
		assert_object(tile.icon).override_failure_message("%s has no glyph" % tile.text).is_not_null()
		if not String(actions[i].element_id).is_empty():
			toned += 1
			assert_str(tile.icon.resource_path).contains("/elements/%s." % actions[i].element_id)
	assert_int(toned).override_failure_message("the catalog's spells carry tones").is_greater(0)
	var strike := _tile(bar, "STRIKE")
	assert_dict(bar.command_card_text()).is_empty()
	strike.mouse_entered.emit()
	var card := bar.command_card_text()
	assert_str(str(card.get("title", ""))).is_equal("Strike")
	# #668: the card leads with the cost on the fight's own clock, the scheduler's own quote.
	var quote := Battle.controller.scheduler.quote(Battle.controller.scheduler.active_actor(), _action("strike"))
	var cost := "%d CT" % quote
	assert_str(Battle.action_cost_text(_action("strike"))).is_equal(cost)
	assert_str(str(card.get("stats", ""))).starts_with(cost)
	assert_str(str(card.get("reach", ""))).contains("melee")
	assert_str(str(card.get("effect", ""))).is_not_empty()
	var card_node := bar.find_child("CommandCard", true, false) as Control
	assert_float(card_node.get_global_rect().end.y).override_failure_message(
		"the card opens above the bar"
	).is_less_equal(strike.get_global_rect().position.y)
	strike.mouse_exited.emit()
	assert_dict(bar.command_card_text()).is_empty()
	await _close(session)


## The reported "couldn't use any ranged attacks" (owner 2026-11-02): the bar checked every
## targeted command against the selected foe only, so with that foe out of reach Strike and
## the spells read as locked. A refusal about where the foe stands now arms the tile: pressing
## it fires nothing, the tile shows armed, and its card says to click a foe (a far one is a
## walk-in order).
func test_a_foe_out_of_reach_arms_the_command_instead_of_locking_it() -> void:
	var session := await _session("FarWight")
	var hud: FieldHUD = session.hud
	var bar: CombatBar = hud.combat_bar
	await _until_presented(hud.battle_interface.stage)
	await _await_ally_turn()
	# Push the foe out of melee reach: the first free cell three or more steps from the ally.
	var model := Battle.controller.battlefield as GridBattlefieldModel
	var foe := (session.hostile as Hostile).battle_actor()
	var from: Vector2i = model.cell_of(Battle.controller.active_actor())
	var pushed := false
	for step: Vector2i in [Vector2i(4, 0), Vector2i(0, 4), Vector2i(-4, 0), Vector2i(0, -4), Vector2i(3, 3), Vector2i(-3, -3)]:
		if bool(model.displace(foe, from + step).get("allowed", false)):
			pushed = true
			break
	assert_bool(pushed).override_failure_message("no free cell out of reach").is_true()
	bar._refresh()
	await get_tree().process_frame
	var refusal := Battle.action_lock(_action("strike"))
	assert_bool(Battle.is_positional_refusal(refusal)).override_failure_message(str(refusal)).is_true()
	var strike := _tile(bar, "STRIKE")
	assert_bool(strike.disabled).override_failure_message("a far foe must not lock Strike").is_false()
	assert_str(str(bar.card_for_button(strike).get("lock", ""))).is_empty()
	var arm_hint := str(bar.card_for_button(strike).get("hint", ""))
	assert_str(arm_hint).contains("Click a foe on the field")
	# approach_query() plans nothing under charge time (owner item 59), so the card can't promise it.
	assert_str(arm_hint).not_contains("walks in")
	hud.battle_interface.select_pointer_action(&"guard")
	await get_tree().process_frame
	assert_str(strike.theme_type_variation).is_equal("HudCommandTile")
	var history_before := Battle._combat_history.size()
	strike.pressed.emit()
	await get_tree().process_frame
	assert_int(Battle._combat_history.size()).override_failure_message("arming fires nothing").is_equal(history_before)
	assert_str(String(hud.battle_interface.selected_pointer_action())).is_equal("strike")
	assert_str(strike.theme_type_variation).is_equal("HudCommandTileArmed")
	await _close(session)


## Owner 2026-11-02 (item 33 follow-up): the 5v5 demo's ten-unit turn strip ran under the
## top-left key hints, which printed over the first names. The hints now drop below the
## strip when the two would meet, and go home when the strip is short again.
func test_key_hints_clear_a_full_turn_strip() -> void:
	var session := await _session("StripWight")
	var hud: FieldHUD = session.hud
	await _until_presented(hud.battle_interface.stage)
	var hints := hud.find_child("Tutorial", true, false) as Control
	var strip := hud.battle_interface.turn_strip
	var home := hints.global_position
	strip.custom_minimum_size.x = 1880.0
	await get_tree().process_frame
	await get_tree().process_frame
	var strip_rect := strip.get_global_rect()
	assert_bool(strip_rect.intersects(Rect2(hints.global_position, hints.get_minimum_size()))).override_failure_message(
		"hints %s under strip %s" % [Rect2(hints.global_position, hints.get_minimum_size()), strip_rect]
	).is_false()
	assert_float(hints.global_position.y).is_greater_equal(strip_rect.end.y)
	strip.custom_minimum_size.x = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	if not strip.get_global_rect().intersects(Rect2(home, hints.get_minimum_size())):
		assert_vector(hints.global_position).is_equal(home)
	await _close(session)


## Only where the foe stands is positional: a cost, a class lock or a missing target still locks.
func test_only_refusals_about_position_arm_instead_of_lock() -> void:
	var shapes := {
		"range": {"blocked_by": &"blocked_by_range", "nearest_unblock": {"type": &"range"}},
		"sight": {"blocked_by": &"blocked_by_obstacle", "nearest_unblock": {"type": &"obstacle"}},
		"ledge": {"blocked_by": &"blocked_by_elevation", "nearest_unblock": {"type": &"jump"}},
		"adjacent": {"blocked_by": &"position", "nearest_unblock": {"type": &"adjacency"}},
	}
	for name: String in shapes:
		var refusal: Dictionary = shapes[name]
		refusal["allowed"] = false
		assert_bool(Battle.is_positional_refusal(refusal)).override_failure_message(name).is_true()
	var locks := [
		{"allowed": false, "blocked_by": &"ap", "nearest_unblock": {"type": &"ap"}},
		{"allowed": false, "blocked_by": &"class_resource", "nearest_unblock": {}},
		{"allowed": false, "blocked_by": &"position", "nearest_unblock": {"type": &"grid_ready"}},
		{"allowed": false, "blocked_by": &"blocked_by_range", "nearest_unblock": {"type": &"present_combatant"}},
		{"allowed": true, "blocked_by": &"", "nearest_unblock": {}},
	]
	for refusal: Dictionary in locks:
		assert_bool(Battle.is_positional_refusal(refusal)).override_failure_message(str(refusal)).is_false()


## Pull, shove and the rear-only blow are about where the selected foe stands too.
func test_geometry_refusals_arm_instead_of_lock() -> void:
	for id: StringName in [&"pull_geometry", &"pull_destination", &"push_destination", &"facing"]:
		var refusal := {"allowed": false, "blocked_by": id, "nearest_unblock": {}}
		assert_bool(Battle.is_positional_refusal(refusal)).override_failure_message(String(id)).is_true()


## The tiles were built once, so a group that joined a running fight brought no routes with it
## (owner 48e), and one leaving would have shifted every tile after it onto the wrong command.
func test_tiles_follow_a_group_that_joins_and_resolves_mid_fight() -> void:
	const MUSTER := &"dorthkor-muster"
	GameState.set_flag(EncounterCatalog.defeated_flag(MUSTER), false)
	GameState.set_flag("dorthkor_muster_outcome", "")
	var session := await _session("LateGroupBogWight")
	var bar: CombatBar = session.hud.combat_bar
	var field: FieldMap = session.field
	var joining := (load(HOSTILE_SCENE) as PackedScene).instantiate() as Hostile
	joining.name = "LateMuster"
	joining.unit_id = &"mustered-bloodbellow"
	joining.group_id = MUSTER
	joining.realert_cooldown = 0.0
	field.get_parent().add_child(joining)
	joining.global_position = field.iso_grid().cell_to_world(field.party_cells()[0] + Vector2i(0, 2))
	joining.sync_cell()
	assert_bool(Battle.admit(joining).get("allowed", false)).is_true()
	bar.call("_refresh")
	assert_array(_tile_ids(bar)).is_equal(_offered_ids())
	assert_array(_tile_ids(bar)).contains([&"speak-muster-name", &"release-bound-soldier"])

	Battle._resolved_groups[MUSTER] = true
	bar.call("_refresh")
	assert_array(_tile_ids(bar)).is_equal(_offered_ids())
	Battle._resolved_groups.erase(MUSTER)
	await _close(session)


func _tile_ids(bar: CombatBar) -> Array[StringName]:
	var ids: Array[StringName] = []
	for tile: Button in bar.get("_action_buttons"):
		ids.append(tile.get_meta("action_id"))
	return ids


func _offered_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for action: CombatAction in Battle.available_actions():
		ids.append(action.id)
	return ids


func _tile(bar: CombatBar, caption: String) -> Button:
	for button: Button in bar.get("_action_buttons"):
		if button.text == caption:
			return button
	fail("no %s tile on the bar" % caption)
	return null


func _action(action_id: StringName) -> CombatAction:
	for action: CombatAction in Battle.available_actions():
		if action.id == action_id:
			return action
	return null


func _enemy_turns() -> int:
	var count := 0
	for event: CombatEvent in Battle._combat_history:
		if event.type == &"enemy_turn_started":
			count += 1
	return count


func test_the_bar_waits_while_enemy_turns_resolve_over_frames() -> void:
	var session := await _session("PacedWight")
	var hud := session.hud as FieldHUD
	var bar := hud.combat_bar
	var end_turn := bar.get("_end_turn_button") as Button
	var withdraw := bar.get("_withdraw_button") as Button
	var checked := false
	for _attempt: int in 12:
		await _until_presented(hud.battle_interface.stage)
		await _await_ally_turn()
		if Battle.ended:
			break
		# Stop before every enemy turn (#175), so the enemy phase spans frames.
		Battle.controller.enemy_turn_budget_ms = 0.001
		end_turn.pressed.emit()
		if not Battle.enemy_turns_pending():
			continue
		bar.call("_refresh")
		assert_bool(end_turn.disabled).override_failure_message("END TURN during the enemy phase").is_true()
		assert_bool(withdraw.disabled).override_failure_message("WITHDRAW during the enemy phase").is_true()
		for button: Button in bar.get("_action_buttons"):
			assert_bool(button.disabled).override_failure_message("%s during the enemy phase" % button.text).is_true()
		await _await_ally_turn()
		if Battle.ended:
			break
		bar.call("_refresh")
		assert_bool(end_turn.disabled).override_failure_message("END TURN on the party's turn").is_false()
		assert_bool(withdraw.disabled).override_failure_message("WITHDRAW on the party's turn").is_false()
		checked = true
		break
	assert_bool(checked).override_failure_message("no enemy turn followed the party's in 12 tries").is_true()
	await _close(session)


func _session(hostile_name: String, offset: Vector2i = Vector2i(1, 0)) -> Dictionary:
	var scene: Node = (load(TEST_ROOM_SCENE) as PackedScene).instantiate()
	add_child(scene)
	await get_tree().process_frame
	var field := scene.find_child("FieldMap", true, false) as FieldMap
	var anchor := field.party_cells()[0]
	var hostile := (load(HOSTILE_SCENE) as PackedScene).instantiate() as Hostile
	hostile.name = hostile_name
	hostile.unit_id = &"bog-wight"
	hostile.realert_cooldown = 0.0
	field.get_parent().add_child(hostile)
	hostile.global_position = field.iso_grid().cell_to_world(anchor + offset)
	hostile.sync_cell()
	assert_bool(Battle.start_session(field, hostile).get("allowed", false)).is_true()
	var hud := field.field_hud()
	assert_object(hud).is_not_null()
	hud.enter_combat(field)
	await get_tree().process_frame
	return {"scene": scene, "field": field, "hostile": hostile, "hud": hud}


func _close(session: Dictionary) -> void:
	(session.hud as FieldHUD).exit_combat()
	if Battle.session_active:
		Battle._end_session(null)
	(session.scene as Node).queue_free()
	await get_tree().process_frame


func _press(bar: CombatBar, label_prefix: String) -> void:
	for button: Button in bar.get("_action_buttons"):
		if button.text.begins_with(label_prefix):
			assert_bool(button.disabled).override_failure_message("%s is locked" % button.text).is_false()
			button.pressed.emit()
			return
	fail("no %s button on the bar" % label_prefix)


func _await_ally_turn() -> void:
	for _step: int in 40:
		# A paced enemy phase resolves over frames (#175).
		for _frame: int in 600:
			if not Battle.enemy_turns_pending():
				break
			await get_tree().process_frame
		if Battle.ended or Battle.controller.state == CombatController.State.ALLY_TURN:
			return
		Battle.controller.end_turn()


## The id of the first action `actor` resolved after history index `since` (an enemy phase
## can follow in the same frame, so the last resolved action is not always the ally's).
func _resolved_action_since(since: int, actor: BattleActor) -> String:
	for index: int in range(since, Battle._combat_history.size()):
		var event: CombatEvent = Battle._combat_history[index]
		if event.type == &"action_resolved" and event.actor_id == actor.combat_id:
			return str(event.data.get("action_id", ""))
	return ""


func _until_presented(stage: BattleStageRegion, limit_ms: int = 8000) -> void:
	var deadline := Time.get_ticks_msec() + limit_ms
	while Time.get_ticks_msec() < deadline and stage.is_presenting_beats():
		await get_tree().process_frame
