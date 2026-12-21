extends GdUnitTestSuite
## Bounded rendered evidence for #713 (Act I extension N4), following hub_portraits_capture.gd:
## one new reading scene (the Long Verge cairn record, opening line and its concealed-check choice)
## and Themka Gaath's exposure line.
## Run: SOUL_METER_HEADLESS=0 bash scripts/test_capped.sh res://test/manual/n4_measure_capture.gd
## Captures land in user://qa/n4-measure/; the reviewed set is copied to
## docs/qa/713-n4-measure-2026-12-21/.

const SharedStateSnapshot := preload("res://test/helpers/shared_state_snapshot.gd")
const CAPTURE_SIZE := Vector2i(1920, 1080)
const OUTPUT := "user://qa/n4-measure/"

var _shared_state_at_start: Dictionary


func before() -> void:
	_shared_state_at_start = SharedStateSnapshot.capture()


func after() -> void:
	SharedStateSnapshot.restore(_shared_state_at_start)


func before_test() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	get_tree().root.size = CAPTURE_SIZE
	get_tree().paused = false
	GameState.flags.clear()
	GameState.party.clear()
	GameState._seed_demo_data()
	QuestRegistry.reset()
	Reputation.from_dict({})
	GameState.set_flag("chapter_one_resolution", "hold-both")
	QuestRegistry.offer(QuestRegistry.UNANSWERED_ROAR)
	GameState.set_flag("chapter_roar_measured", true)
	QuestRegistry.UNANSWERED_ROAR.update()


func after_test() -> void:
	get_tree().paused = false
	UIManager.reset_reward_reveals()


func test_the_cairn_record_scene_renders() -> void:
	var runner := scene_runner("res://world/long_verge.tscn")
	var field := runner.scene() as Node2D
	await runner.simulate_frames(40)
	var warden: NPC = null
	for node: Node in get_tree().get_nodes_in_group(&"generated_townsfolk"):
		if field.is_ancestor_of(node) and str(node.get_meta(&"npc_id", "")) == "long-verge-cairn-warden":
			warden = node as NPC
	assert_object(warden).is_not_null()
	if warden == null:
		return
	await _frame_on(runner, field, warden.global_position)
	var route: Dictionary = warden._resolved_dialogue_route()
	assert_str(str(route["source"])).is_equal(RoarReadings.DIALOGUE_PATH)
	var balloon := _open_balloon(field, route["resource"] as DialogueResource, str(route["title"]))
	await runner.simulate_frames(35)
	await _shoot(field, "01-cairn-record-opening.png")
	var line: DialogueLine = balloon.get("dialogue_line")
	balloon.call("_next", line.next_id)
	await runner.simulate_frames(35)
	var with_choices: DialogueLine = balloon.get("dialogue_line")
	assert_array(with_choices.responses).is_not_empty()
	# Owner, 2026-12-21: the concealed check shows its skill chip and no chance.
	var check_rows := 0
	for row: Node in (balloon.get("_choices_box") as Node).get_children():
		if row is SMDialogueChoice and not (row as SMDialogueChoice).tag.is_empty():
			check_rows += 1
			assert_int((row as SMDialogueChoice).odds).is_equal(-1)
			assert_object(row.find_child("Odds", true, false)).is_null()
	assert_int(check_rows).is_equal(1)
	await _shoot(field, "02-cairn-record-concealed-check-choice.png")
	balloon.free()


func test_gaaths_exposure_line_renders() -> void:
	RoarReadings.record(RoarReadings.LONG_VERGE, false)
	RoarReadings.record(RoarReadings.KESSELFORD, true)
	var runner := scene_runner("res://world/interiors/council_chamber.tscn")
	var room := runner.scene() as Node2D
	await runner.simulate_frames(20)
	await _frame_on(runner, room, Vector2.ZERO)
	var roar := load("res://dialogue/main/unanswered_roar.dialogue") as DialogueResource
	var balloon := _open_balloon(room, roar, "exposure")
	await runner.simulate_frames(35)
	var line: DialogueLine = balloon.get("dialogue_line")
	assert_str(line.text).contains("Five bands, not two.")
	# The read-back is committed as the exposure is spoken, so its cost lands on this line.
	assert_bool(RoarReadings.carried()).is_true()
	var recorded := str(balloon.call("ledger_text"))
	print("N4-CAPTURE: ledger %s" % recorded)
	assert_str(recorded).contains("−5")
	await _shoot(room, "03-gaath-exposes-the-wrong-reading.png")
	balloon.free()


func _frame_on(runner: GdUnitSceneRunner, root: Node2D, focus: Vector2) -> void:
	for node: Node in get_tree().root.find_children("*", "Camera2D", true, false):
		(node as Camera2D).enabled = false
	var player := root.find_child("Player", true, false) as Node2D
	if player != null:
		if focus != Vector2.ZERO:
			player.global_position = focus + Vector2(0, 96)
		var camera := player.get_node_or_null("Camera2D") as Camera2D
		if camera != null:
			camera.enabled = true
			camera.make_current()
			camera.reset_smoothing()
			camera.force_update_scroll()
	await runner.simulate_frames(3)
	var boot_scene := get_tree().current_scene
	if boot_scene is CanvasItem and boot_scene != root:
		(boot_scene as CanvasItem).hide()


func _open_balloon(root: Node, resource: DialogueResource, title: String) -> Node:
	var balloon: Node = load("res://ui/dialogue/dialogue_balloon.tscn").instantiate()
	root.add_child(balloon)
	balloon.call("start", resource, title)
	return balloon


func _shoot(root: Node, file_name: String) -> void:
	var reveal := UIManager.get_node_or_null("RewardReveal") as CanvasItem
	if reveal != null:
		reveal.hide()
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw
	var captured := root.get_viewport().get_texture().get_image()
	var destination := OUTPUT + file_name
	assert_int(captured.save_png(destination)).is_equal(OK)
	print("N4-CAPTURE: %s %s" % [ProjectSettings.globalize_path(destination), captured.get_size()])
