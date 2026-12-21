extends GdUnitTestSuite
## #473: grid combat leftovers on the combat bar (the field HUD's one bar, owner 2026-11-01).
##   1. a cell battlefield has no zone MOVE cards (moves are clicks on cells); zones keep them;
##   3. the bar, unit plate and turn strip follow the field's presented beats, and ENCOUNTER
##      RESOLVED waits for the field to present the finishing blow.

const TEST_ROOM_SCENE := "res://world/test_room.tscn"
const HOSTILE_SCENE := "res://actors/hostile/hostile.tscn"

var _game_state_before: Dictionary
var _saved_party: Array[PartyMember] = []
## The shipped rules' #606 special moves, while a test opens its fight without them.
var _shipped_abilities: Variant = null


func before_test() -> void:
	_game_state_before = GameState.to_dict().duplicate(true)
	_saved_party = GameState.party.duplicate()


func after_test() -> void:
	_restore_shipped_abilities()
	if Battle.session_active:
		Battle._end_session(null)
	Battle.controller = null
	Battle.allies.clear()
	Battle.enemies.clear()
	Battle._combat_history.clear()
	Battle.ended = true
	GameState.from_dict(_game_state_before)
	GameState.party.clear()
	for member: PartyMember in _saved_party:
		GameState.party.append(member)


func test_grid_battlefield_hides_the_zone_move_cards() -> void:
	var session := await _grid_session("MoveCardWight")
	var bar: CombatBar = session.bar
	# MORE lists every offered command, locked or not; the zone cards stay out even there.
	bar.set_show_all(true)
	var buttons: Array = bar.get("_action_buttons")
	var actions := Battle.available_actions()
	var hidden := 0
	for index: int in actions.size():
		var button := buttons[index] as Button
		if actions[index].kind == CombatAction.Kind.MOVE:
			hidden += 1
			assert_bool(button.visible).override_failure_message(
				"%s must not show on a grid battlefield" % button.text
			).is_false()
		else:
			assert_bool(button.visible).is_true()
	assert_int(hidden).override_failure_message("FRONT/BACK/FLANK and MOVE").is_equal(4)
	await _close(session)


func test_zone_battlefield_keeps_its_zone_move_cards() -> void:
	GameState.party.clear()
	var member := PartyMember.new()
	member.display_name = "Zone Tester"
	member.hp = 20
	member.max_hp = 20
	GameState.party.append(member)
	var enemy := BattleActor.new()
	enemy.display_name = "Zone Target"
	enemy.hp = 30
	enemy.max_hp = 30
	Battle.start(enemy)
	assert_bool(Battle.controller.battlefield.capabilities().get("cells", false)).is_false()
	# No field: the standalone shell hosts a field HUD in combat.
	var screen := load("res://ui/screens/battle.tscn").instantiate() as Screen
	add_child(screen)
	await get_tree().process_frame
	var bar: CombatBar = screen.call("combat_bar")
	bar.set_show_all(true)
	var buttons: Array = bar.get("_action_buttons")
	var actions := Battle.available_actions()
	var zone_cards := 0
	for index: int in actions.size():
		if actions[index].kind == CombatAction.Kind.MOVE and not actions[index].destination.is_empty():
			zone_cards += 1
			assert_bool((buttons[index] as Button).visible).is_true()
	assert_int(zone_cards).is_equal(3)
	screen.free()


func test_dock_plate_and_ct_strip_follow_the_presented_enemy_phase() -> void:
	# The demo company is the one the Bog Wight can actually wound (the rendered #281 pack).
	GameState._seed_demo_data()
	# Plain strikes only (#606 part 2): the wight's Grave Grip delays Vex's turns, and the keen
	# wight below then strikes twice in one enemy phase and ends the fight before the dock is
	# read. The session copies the shipped rules when it opens, so they go without the move
	# for that moment only.
	var shipped := load("res://data/combat/combat_rules.tres") as CombatRules
	_shipped_abilities = shipped.enemy_abilities
	shipped.enemy_abilities = {}
	var session := await _grid_session("BeatWight", Vector2i(1, 0))
	_restore_shipped_abilities()
	var bar: CombatBar = session.bar
	var interface := (session.hud as FieldHUD).battle_interface
	var stage := interface.stage
	var plate := interface.active_unit_plate
	var timeline := interface.turn_timeline
	var ally: BattleActor = Battle.allies[0]
	# Fixture: combat rolls are seeded by the clock tick, so this seating misses every time.
	# A keen, strong wight lands its strikes and wounds, giving the dock an end state it could
	# read ahead of the field. Presentation is what is under test, not the to-hit roll.
	var wight := (session.hostile as Hostile).battle_actor()
	wight.attributes["alacrity"] = 40
	wight.attack = 30
	var checked := false
	for _attempt: int in 12:
		await _until_presented(stage)
		await _until_enemy_turns_taken()
		if Battle.ended:
			break
		if Battle.controller.state != CombatController.State.ALLY_TURN:
			Battle.controller.end_turn()
			continue
		var hp_before := ally.hp
		Battle.controller.end_turn()
		# A paced enemy phase lands over frames (#175); the hit is in once it has resolved.
		await _until_enemy_turns_taken()
		if ally.hp == hp_before or Battle.ended:
			continue
		await get_tree().process_frame
		assert_bool(stage.is_presenting_beats()).is_true()
		var shown := _presented_snapshot(stage)
		var shown_hp := int(_row(shown, ally.combat_id).get("hp", -1))
		assert_int(shown_hp).override_failure_message(
			"the field has not presented the hit yet"
		).is_equal(hp_before)
		assert_str(_party_hp_text(bar, ally)).is_equal("HP %d / %d" % [hp_before, ally.max_hp])
		var active_row := _row(shown, StringName(str(shown.get("active_actor_id", ""))))
		assert_int(int(plate.unit_snapshot().get("hp", -1))).is_equal(int(active_row.get("hp", -2)))
		assert_str(plate.ct_label.text).is_equal(plate._ct_line(active_row))
		assert_int(timeline._snapshot_order.size()).is_equal((shown.get("turn_order", []) as Array).size())
		if not timeline._snapshot_order.is_empty():
			assert_int(int(timeline._snapshot_order[0].get("charge", -1))) \
				.is_equal(int((shown.get("turn_order", []) as Array)[0].get("charge", -2)))
		await _until_presented(stage)
		await get_tree().process_frame
		assert_str(_party_hp_text(bar, ally)).is_equal("HP %d / %d" % [ally.hp, ally.max_hp])
		var live_active := Battle.controller.snapshot()
		assert_int(int(plate.unit_snapshot().get("hp", -1))).is_equal(
			int(_row(live_active, StringName(str(live_active.get("active_actor_id", "")))).get("hp", -2))
		)
		checked = true
		break
	assert_bool(checked).override_failure_message("no enemy hit landed in 12 enemy phases").is_true()
	await _close(session)


func test_encounter_resolved_waits_for_the_presented_finishing_blow() -> void:
	var session := await _grid_session("KoWight", Vector2i(1, 0))
	var bar: CombatBar = session.bar
	var stage := (session.hud as FieldHUD).battle_interface.stage
	var foe := (session.hostile as Hostile).battle_actor()
	foe.hp = 1
	for _attempt: int in 12:
		await _until_presented(stage)
		await _until_enemy_turns_taken()
		if Battle.ended:
			break
		if Battle.controller.state != CombatController.State.ALLY_TURN:
			Battle.controller.end_turn()
			continue
		var result := Battle.controller.submit_action(&"strike", foe)
		if not foe.is_alive():
			break
		if not bool(result.get("allowed", false)) or foe.is_alive():
			Battle.controller.end_turn()
	assert_bool(Battle.ended).is_true()
	assert_bool(foe.is_alive()).is_false()
	await get_tree().process_frame
	assert_bool(stage.is_presenting_beats()).is_true()
	assert_bool(bar.outcome_shown()).override_failure_message(
		"ENCOUNTER RESOLVED must wait for the field to present the finishing blow"
	).is_false()
	await _until_presented(stage)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(bar.outcome_shown()).is_true()
	var outcome := bar.get("_outcome_box") as VBoxContainer
	assert_str((outcome.get_child(0) as Label).text).is_equal("ENCOUNTER RESOLVED")
	await _close(session)


func _grid_session(hostile_name: String, offset: Vector2i = Vector2i(4, 0)) -> Dictionary:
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
	assert_bool(Battle.controller.battlefield.capabilities().get("cells", false)).is_true()
	var hud := field.field_hud()
	hud.enter_combat(field)
	await get_tree().process_frame
	return {"scene": scene, "field": field, "hostile": hostile, "hud": hud, "bar": hud.combat_bar}


func _restore_shipped_abilities() -> void:
	if _shipped_abilities is Dictionary:
		(load("res://data/combat/combat_rules.tres") as CombatRules).enemy_abilities = _shipped_abilities
	_shipped_abilities = null


func _close(session: Dictionary) -> void:
	(session.hud as FieldHUD).exit_combat()
	if Battle.session_active:
		Battle._end_session(null)
	(session.scene as Node).queue_free()
	await get_tree().process_frame


func _until_presented(stage: BattleStageRegion, limit_ms: int = 8000) -> void:
	var deadline := Time.get_ticks_msec() + limit_ms
	while Time.get_ticks_msec() < deadline and stage.is_presenting_beats():
		await get_tree().process_frame


func _presented_snapshot(stage: BattleStageRegion) -> Dictionary:
	var event := stage.presented_event()
	return event.data.get("snapshot", {}) if event != null else {}


func _row(snapshot: Dictionary, id: StringName) -> Dictionary:
	for side: String in ["allies", "enemies"]:
		for row: Dictionary in snapshot.get(side, []):
			if StringName(str(row.get("id", ""))) == id:
				return row
	return {}


## The HP label of `ally`'s bar row (rows follow Battle.allies order).
func _party_hp_text(bar: CombatBar, ally: BattleActor) -> String:
	var entries := (bar.get("_party_box") as Node).get_children()
	var entry := entries[Battle.allies.find(ally)] as Node
	return (entry.get_node("HPRow/HP") as Label).text


## Enemy turns spread over frames (#175): waits until every pending one has resolved.
func _until_enemy_turns_taken(limit_frames: int = 600) -> void:
	for _frame: int in limit_frames:
		if not Battle.enemy_turns_pending():
			return
		await get_tree().process_frame


## FR-904 (#681's probe): the party rows are refreshed in place, not rebuilt, while the company
## is unchanged, and still show each refresh's HP; a change of company rebuilds them.
func test_party_rows_refresh_in_place_until_the_company_changes() -> void:
	var session := await _grid_session("PartyRowsWight")
	var bar: CombatBar = session.bar
	var box := bar.get("_party_box") as Node
	assert_int(box.get_child_count()).is_equal(Battle.allies.size())
	var first_entry := box.get_child(0)
	var ally := Battle.allies[0]
	var shown := _party_hp_text(bar, ally)
	assert_str(shown).starts_with("HP ")

	# A stale label is rewritten by the next refresh, on the same row node.
	(first_entry.get_node("HPRow/HP") as Label).text = "stale"
	bar.call("_refresh")
	assert_object(box.get_child(0)).is_same(first_entry)
	assert_str(_party_hp_text(bar, ally)).is_equal(shown)

	var leaving: BattleActor = Battle.allies.pop_back()
	bar.call("_refresh")
	assert_int(box.get_child_count()).is_equal(Battle.allies.size())
	if not Battle.allies.is_empty():
		assert_str(_party_hp_text(bar, Battle.allies[0])).starts_with("HP ")
	Battle.allies.append(leaving)


## FR-904: the field overlay draws only what lies in view (plus a margin), so a camera move that
## leaves the drawn rect must redraw it, or a bar coming into view would be missing.
func test_overlay_redraws_when_the_view_leaves_what_it_drew() -> void:
	var session := await _grid_session("CullWight")
	var overlay := (session.field as Node).find_child("CombatOverlay", true, false) as Node2D
	assert_object(overlay).is_not_null()
	await get_tree().process_frame
	await get_tree().process_frame
	var drawn_before: Rect2 = overlay.get("_drawn_view")
	assert_bool(drawn_before.has_area()).is_true()
	var draws := [0]
	overlay.draw.connect(func() -> void: draws[0] += 1)

	# Whichever camera the viewport uses (the room's, or the player's).
	var camera := overlay.get_viewport().get_camera_2d()
	assert_object(camera).is_not_null()
	# The room's limits would clamp the move; lift them so the view really leaves the drawn rect.
	camera.limit_left = -1000000
	camera.limit_right = 1000000
	camera.limit_smoothed = false
	camera.offset += Vector2(drawn_before.size.x * 2.0, 0.0)
	camera.force_update_scroll()
	await get_tree().process_frame
	await get_tree().process_frame

	assert_int(draws[0]).override_failure_message("a moved view must redraw the overlay").is_greater(0)
	var visible: Rect2 = overlay.call("_visible_rect")
	assert_bool((overlay.get("_drawn_view") as Rect2).encloses(visible)).is_true()
	await _close(session)
