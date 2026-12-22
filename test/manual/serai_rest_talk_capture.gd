extends GdUnitTestSuite
## #613 rendered check: the party rests at the inn and Serai-Lun speaks, once per outcome.
## Writes user://qa/serai-rest-{spared,finished}-1920.png. Run under Xvfb (SOUL_METER_HEADLESS=0).

var _state: Dictionary


func before_test() -> void:
	_state = GameState.to_dict().duplicate(true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://qa"))


func after_test() -> void:
	UIManager.close_all()
	GameState.from_dict(_state)


func test_capture_spared() -> void:
	await _capture("spared")


func test_capture_finished() -> void:
	await _capture("finished")


func _capture(outcome: String) -> void:
	get_tree().root.size = Vector2i(1920, 1080)
	var runner := scene_runner("res://world/starting_town.tscn")
	GameState.flags.clear()
	GameState.surrender_outcomes.clear()
	var members: Array[PartyMember] = [GameState.protagonist()]
	for member: PartyMember in GameState.recruitable_candidates():
		if member.id in ["serai-lun", "old-grumbrand"]:
			members.append(member)
	GameState.set_party(members)
	members[0].hp = 1
	GameState.set_gp(100)
	for _surrender: int in 3:
		GameState.record_surrender_outcome(outcome, "gnaal-rift-scavenger", "Scavenger", "road")
	var tavern := UIManager.open(load("res://ui/screens/tavern.tscn")) as Control
	await runner.simulate_frames(10)
	tavern.call("_on_rest")
	await runner.simulate_frames(240)
	# The harness boots into the main menu behind the town; leave only the town and its layers.
	var hidden: Array[CanvasItem] = []
	for child: Node in get_tree().root.get_children():
		var item := child as CanvasItem
		if item != null and item != runner.scene() and item.visible:
			item.visible = false
			hidden.append(item)
	await runner.simulate_frames(2)
	await RenderingServer.frame_post_draw
	assert_str(GameState.get_flag(CompanionRestTalk.REACTION_FLAG, "")).is_not_empty()
	var image := get_tree().root.get_texture().get_image()
	assert_int(image.save_png("user://qa/serai-rest-%s-1920.png" % outcome)).is_equal(OK)
	for item: CanvasItem in hidden:
		item.visible = true
	for child: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if child.scene_file_path == "res://ui/dialogue/dialogue_balloon.tscn":
			child.queue_free()
	await runner.simulate_frames(2)
