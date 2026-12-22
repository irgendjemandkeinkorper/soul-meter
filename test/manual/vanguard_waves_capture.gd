extends GdUnitTestSuite
## #609/#611 rendered check on Dorthkor Road, in the game's own flow of a field fight: the warning
## before contact, the COMING row at the opening and after the pack joins, and the thief seated.
## Writes user://qa/vanguard-*.png. Run under Xvfb (SOUL_METER_HEADLESS=0); the PNGs are copied into
## docs/qa/609-reinforcements-2026-12-22/.

const VANGUARD: Array[String] = ["BreachHound", "PackHoundNorth", "PackHoundSouth", "RiftScavenger"]

var _saved_state: Dictionary
var _boot_visible := true
var _joined: Array[StringName] = []


func before_test() -> void:
	_saved_state = GameState.to_dict().duplicate(true)
	GameState.set_flag("defeated_breach_hound", false)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://qa"))


func after_test() -> void:
	if Battle.hostile_admitted.is_connected(_on_admitted):
		Battle.hostile_admitted.disconnect(_on_admitted)
	if Battle.session_active:
		Battle._end_session(null)
	Battle.controller = null
	Battle.ended = true
	Battle._release_field_grid()
	UIManager.close_all()
	GameState.from_dict(_saved_state)
	var boot := get_tree().current_scene as CanvasItem
	if boot != null:
		boot.visible = _boot_visible


func _on_admitted(admission: SessionAdmission) -> void:
	_joined.append(admission.combat_id)


func test_the_vanguard_warns_then_streams_in() -> void:
	get_tree().root.size = Vector2i(1920, 1080)
	var runner := scene_runner("res://world/dorthkor_road.tscn")
	var road := runner.scene() as Node2D
	await runner.simulate_frames(3)
	var boot := get_tree().current_scene as CanvasItem
	if boot != null and boot != road:
		_boot_visible = boot.visible
		boot.hide()
	var field := road.find_child("FieldMap", true, false) as FieldMap
	var player := field.player()
	var scout := road.get_node("BreachHound") as Hostile
	UIManager.close_all()
	var hud := field.field_hud()
	for layer: Node in road.find_children("*", "CanvasLayer", true, false):
		if layer != hud:
			(layer as CanvasLayer).hide()
	player.global_position = scout.global_position - Vector2(scout.alert_radius + 60.0, 0)
	var camera := player.get_node("Camera2D") as Camera2D
	camera.enabled = true
	camera.make_current()
	camera.reset_smoothing()
	await _wait(0.8)
	assert_int(scout.state).is_equal(Hostile.State.IDLE)
	await _shoot("vanguard-1-warning")

	Battle.hostile_admitted.connect(_on_admitted)
	player.global_position = scout.global_position - Vector2(scout.alert_radius - 20.0, 0)
	assert_bool(bool(Battle.start_session(field, scout).get("allowed", false))).is_true()
	field.set_combat_mode(true)
	hud.enter_combat(field)
	for actor: BattleActor in Battle.allies + Battle.enemies:
		actor.max_hp = 900
		actor.hp = 900
	await _wait(1.5)
	await _shoot("vanguard-2-pack-coming")
	await _drive_until(2)
	await _wait(1.0)
	await _shoot("vanguard-3-pack-in-thief-coming")
	await _drive_until(3)
	# The strip follows what the field has shown, so the thief stays in COMING until the beats
	# before it have played. Given that time, it must hand over.
	var strip := hud.battle_interface.turn_timeline
	var waited := Time.get_ticks_msec()
	while strip.coming_row.visible and Time.get_ticks_msec() - waited < 20000:
		await _wait(0.1)
	print("VANGUARD_HANDOVER_MS ", Time.get_ticks_msec() - waited, " idle=", hud.battle_interface.stage.presentation_idle())
	assert_bool(strip.coming_row.visible).override_failure_message(strip.coming_text()).is_false()
	await _shoot("vanguard-4-all-in")
	print("VANGUARD_JOINED ", _joined)
	assert_int(_joined.size()).is_equal(3)
	hud.exit_combat()
	field.set_combat_mode(false)


## Plays guards at the pace the screen presents, so the field bodies move as they do for a player.
func _drive_until(joined: int) -> void:
	var until := Time.get_ticks_msec() + 45000
	while _joined.size() < joined and Time.get_ticks_msec() < until and not Battle.ended:
		if Battle.controller.state == CombatController.State.ALLY_TURN:
			if not bool(Battle.controller.submit_action(&"guard").get("allowed", false)):
				Battle.controller.end_turn()
		await _wait(0.25)
	print("VANGUARD_AFTER ", joined, " ", get_tree().root.find_child("DorthkorRoad", true, false) != null, " ", _positions())


func _positions() -> Array:
	var rows: Array = []
	for node: Node in get_tree().get_nodes_in_group(&"hostile"):
		rows.append("%s %s st%d" % [node.name, (node as Node2D).global_position.round(), (node as Hostile).state])
	return rows


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shoot(label: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw
	assert_int(get_viewport().get_texture().get_image().save_png("user://qa/%s.png" % label)).is_equal(OK)
