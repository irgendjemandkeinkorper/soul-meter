extends GdUnitTestSuite
## Rendered evidence for owner item 71 (2026-12-11): on arrival the companions share the hero's
## cell, and the hero must be the body drawn on top. Captures a 2x crop around the hero in Dom
## at arrival, with two companions.
## Run explicitly: SOUL_METER_HEADLESS=0 bash scripts/test.sh -a test/manual/stacked_party_capture.gd

const CROP := Vector2i(360, 300)

var _saved_state: Dictionary


func before_test() -> void:
	_saved_state = GameState.to_dict().duplicate(true)
	get_tree().root.size = Vector2i(1920, 1080)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://qa"))
	if GameState.party.is_empty():
		GameState._seed_demo_data()
	var candidates := GameState.recruitable_candidates()
	var chosen: Array[PartyMember] = [candidates[0], candidates[3]]
	GameState.set_companions(chosen)


func after_test() -> void:
	UIManager.close_all()
	GameState.from_dict(_saved_state)


func _shoot(scene_path: String, shot: String) -> void:
	var runner := scene_runner(scene_path)
	var root := runner.scene() as Node
	await runner.simulate_frames(10)
	var player := root.find_child("Player", true, false) as Node2D
	var camera := player.get_node_or_null("Camera2D") as Camera2D if player != null else null
	if camera != null:
		camera.enabled = true
		camera.make_current()
		camera.reset_smoothing()
	await runner.simulate_frames(10)
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var screen := player.get_global_transform_with_canvas().origin
	var origin := Vector2i(screen) - Vector2i(CROP.x / 2, CROP.y - 60)
	origin = origin.clamp(Vector2i.ZERO, image.get_size() - CROP)
	var crop := image.get_region(Rect2i(origin, CROP))
	crop.resize(CROP.x * 2, CROP.y * 2, Image.INTERPOLATE_NEAREST)
	assert_int(crop.save_png("user://qa/%s.png" % shot)).is_equal(OK)
	print("SHOT ", ProjectSettings.globalize_path("user://qa/%s.png" % shot))


func test_the_hero_is_on_top_at_arrival() -> void:
	await _shoot(GameFlow.TOWN_SCENE, "item71-dom-arrival")
