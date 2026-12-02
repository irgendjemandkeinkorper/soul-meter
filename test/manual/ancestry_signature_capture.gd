extends GdUnitTestSuite
## Rendered evidence for the Ancestry Signatures (owner item 53, step 2): the Lower Trial Hall
## warden fight with a Kaan lead. The bar slots SETTLE, its card reads the kit text, MORE
## leaves the other peoples' Signatures out, and Settle spends the turn. Run under Xvfb:
##   SOUL_METER_TEST_DATA_DIR=<fresh dir> bash scripts/test.sh -a test/manual/ancestry_signature_capture.gd
## Frames land in user://qa/ancestry-signatures/*.png.

const OUT_DIR := "user://qa/ancestry-signatures"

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


func test_a_kaan_lead_sees_settle_and_only_settle() -> void:
	GameState.flags.clear()
	if GameState.party.is_empty():
		GameState._seed_demo_data()
	for member: PartyMember in GameState.party:
		member.ancestry_id = "kaan"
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
	var interface := hud.battle_interface
	var stage := interface.stage
	var bar := hud.combat_bar
	await _settle(runner, stage)
	var actor := Battle.controller.active_actor()
	print("ACTOR ", actor.display_name, " people=", actor.source_member.ancestry_id, " ap=", actor.action_points)
	var line := _hotbar_line(bar)
	print("HOTBAR ", line)
	assert_str(line).contains("SETTLE")
	await _capture("01-hotbar-with-settle")

	var settle: Button = null
	for button: Button in bar.hotbar_buttons():
		if button.text == "SETTLE":
			settle = button
	assert_object(settle).is_not_null()
	settle.mouse_entered.emit()
	await runner.simulate_frames(3)
	await _capture("02-settle-card")
	print("CARD ", bar.command_card_text())
	settle.mouse_exited.emit()

	var more := bar.find_child("MoreButton", true, false) as Button
	more.button_pressed = true
	await runner.simulate_frames(3)
	await _capture("03-more-open")
	# MORE lists every command with why it is locked, as it does other classes' commands; another
	# people's Signature is never on the hotbar and never pressable.
	var hotbar := bar.hotbar_buttons()
	for button: Button in bar.find_children("*", "Button", true, false):
		if button.text in ["NOLE'S TENSE", "GREED FOR TRUTH", "PALM TO SOIL", "MIRRORED SCARS", "CINDER-INK"]:
			var card: Dictionary = bar.card_for_button(button)
			print("OTHER ", button.text, " disabled=", button.disabled, " lock=", card.get("lock", ""))
			assert_bool(button.disabled).is_true()
			assert_bool(hotbar.has(button)).is_false()
			assert_str(str(card.get("lock", ""))).contains("is not %s's Signature" % actor.display_name)
	more.button_pressed = false
	await runner.simulate_frames(3)

	settle.pressed.emit()
	await runner.simulate_frames(30, 16)
	while stage.is_presenting_beats():
		await runner.simulate_frames(1, 16)
	print("STATE ", Battle.controller.signature_state(actor), " ap=", actor.action_points, " last=", Battle.last_message)
	await _capture("04-after-settle")
	GameFlow._on_battle_exited()
	await runner.simulate_frames(30, 16)
