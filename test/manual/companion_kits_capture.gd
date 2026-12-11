extends GdUnitTestSuite
## Rendered evidence for the companions' Ancestry kits (owner item 53, ratified 2026-12-06):
## the Lower Trial Hall warden fight with a Ghorr, Orthos or Snarlin lead shows its Signature
## on the bar with the kit text, and Wyneth's sheet shows her Inheritance with no Kin row.
## Run under Xvfb:
##   SOUL_METER_HEADLESS=0 SOUL_METER_TEST_DATA_DIR=<fresh dir> bash scripts/test_capped.sh \
##     res://test/manual/companion_kits_capture.gd
## Frames land in user://qa/companion-kits/*.png.

const OUT_DIR := "user://qa/companion-kits"

var _saved_state: Dictionary


func before_test() -> void:
	_saved_state = GameState.to_dict().duplicate(true)
	get_tree().root.size = Vector2i(1920, 1080)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))


func after_test() -> void:
	if Battle.session_active:
		Battle._end_session(null)
	Battle.controller = null
	Battle.ended = true
	UIManager.close_all()
	GameState.from_dict(_saved_state)


func _capture(name: String) -> void:
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [OUT_DIR, name]
	assert_int(image.save_png(path)).is_equal(OK)
	print("SHOT ", ProjectSettings.globalize_path(path))


func _hide_other_root_canvas_items(field_root: Node) -> void:
	for child: Node in get_tree().root.get_children():
		if child == field_root or child.is_ancestor_of(field_root):
			continue
		if child is CanvasItem:
			(child as CanvasItem).hide()
	var current := get_tree().current_scene
	if current is CanvasItem and current != field_root and not current.is_ancestor_of(field_root):
		(current as CanvasItem).hide()


func _hotbar_line(bar: CombatBar) -> String:
	var labels := PackedStringArray()
	for button: Button in bar.hotbar_buttons():
		labels.append("%s %s%s" % [
			(button.get_node("SlotKey") as Label).text, button.text, " (dim)" if button.disabled else ""
		])
	return " | ".join(labels)


func _settle(runner: GdUnitSceneRunner, stage: BattleStageRegion) -> void:
	await runner.simulate_frames(6, 16)
	while stage.is_presenting_beats():
		await runner.simulate_frames(1, 16)
	for _step: int in 20:
		if Battle.ended or Battle.controller.state == CombatController.State.ALLY_TURN:
			break
		Battle.controller.end_turn()
		await runner.simulate_frames(30, 16)
		while stage.is_presenting_beats():
			await runner.simulate_frames(1, 16)
	await runner.simulate_frames(2)


## Starts the warden fight with every party member of `people` and returns the bar's button
## for `label` after hovering it, so the card shows.
func _bar_for(people: String, label: String, shot: String) -> void:
	GameState.flags.clear()
	if GameState.party.is_empty():
		GameState._seed_demo_data()
	if GameState.party.size() < 2:
		# Hold the Door guards another ally: give the lead someone to stand beside.
		for candidate: PartyMember in GameState.recruitable_candidates():
			if candidate.id == "ressa-quickfingers":
				GameState.party.append(candidate)
	print("PARTY ", GameState.party.map(func(member: PartyMember) -> String: return member.id))
	for member: PartyMember in GameState.party:
		member.ancestry_id = people
		member.culture_id = ""
	var runner := scene_runner(GameFlow.TRIAL_SCENE)
	var root := runner.scene() as Node2D
	await runner.simulate_frames(3)
	_hide_other_root_canvas_items(root)
	var field := root.find_child("FieldMap", true, false) as FieldMap
	var camera := field.player().get_node_or_null("Camera2D") as Camera2D
	if camera != null:
		camera.enabled = true
		camera.make_current()
		camera.reset_smoothing()
	root.call("request_warden_encounter")
	await runner.simulate_frames(2)
	UIManager.close_all()
	GameFlow._on_battle_entered()
	_hide_other_root_canvas_items(root)
	await runner.simulate_frames(60, 16)
	var hud := field.field_hud()
	var stage := hud.battle_interface.stage
	var bar := hud.combat_bar
	await _settle(runner, stage)
	var actor := Battle.controller.active_actor()
	print("ACTOR ", actor.display_name, " people=", actor.source_member.ancestry_id, " charge_time=", Battle.controller.rules.use_charge_time)
	var line := _hotbar_line(bar)
	print("HOTBAR ", line)
	assert_str(line).contains(label)
	var button: Button = null
	for candidate: Button in bar.hotbar_buttons():
		if candidate.text == label:
			button = candidate
	assert_object(button).is_not_null()
	button.mouse_entered.emit()
	await runner.simulate_frames(3)
	print("CARD ", bar.command_card_text())
	await _capture(shot)
	button.mouse_exited.emit()
	if label != "HOLD THE DOOR":
		button.pressed.emit()
		await runner.simulate_frames(30, 16)
		while stage.is_presenting_beats():
			await runner.simulate_frames(1, 16)
		print("STATE ", Battle.controller.signature_state(actor), " last=", Battle.last_message)
		await _capture(shot + "-used")
	GameFlow._on_battle_exited()
	await runner.simulate_frames(30, 16)


func test_a_ghorr_lead_sees_hold_the_door() -> void:
	await _bar_for("ghorr", "HOLD THE DOOR", "01-ghorr-hold-the-door")


func test_an_orthos_lead_sees_double_tap() -> void:
	await _bar_for("orthos", "DOUBLE-TAP", "02-orthos-double-tap")


func test_a_snarlin_lead_sees_another_face() -> void:
	await _bar_for("snarlin", "ANOTHER FACE", "03-snarlin-another-face")


func test_wyneths_sheet_shows_her_inheritance_without_kin() -> void:
	var wyneth: PartyMember = null
	for candidate: PartyMember in GameState.recruitable_candidates():
		if candidate.id == "wyneth-hallow-tide":
			wyneth = candidate
	assert_object(wyneth).is_not_null()
	GameState.party = [wyneth]
	var runner := scene_runner("res://ui/screens/character_sheet.tscn")
	await runner.simulate_frames(6)
	var box := runner.find_child("Inheritance", true, false) as Container
	assert_object(box).is_not_null()
	for label: Label in box.find_children("Inheritance_*", "Label", false, false):
		print("SHEET ", label.text)
	await _capture("04-wyneth-sheet")
