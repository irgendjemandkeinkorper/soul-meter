extends GdUnitTestSuite
## P2.4 (#597) rendered check: the chapter-complete screen with a chapter's worth of Soul-log
## rows, scrolled to the log, at the two shipped window sizes. Capture harness, not an
## assertion suite; run it explicitly under Xvfb:
##   SOUL_METER_CAPTURE_DIR=<dir> GODOT_BIN=~/.local/bin/godot bash scripts/test.sh \
##     -a test/manual/soul_log_capture.gd
## Each PNG is named after the size actually rendered, not the size asked for.

const SCREEN := "res://ui/screens/chapter_complete.tscn"
const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]

var _state_before: Dictionary


func before() -> void:
	_state_before = GameState.to_dict()
	GameState._seed_demo_data()
	GameState.set_soul_meter_with_cause(50.0, "test:setup")
	GameState.clear_soul_log()
	# A plausible chapter: two conversations that cost Soul, casts in two fights, three acts of
	# Agreement and a companion bond. Causes are the live ones, so every label is the real one.
	var writes: Array = [
		[-6.0, "dialogue:iris_illepah:loam_memory"],
		[-3.0, "battle:soul_cost:paradox"],
		[-3.0, "battle:soul_cost:paradox"],
		[8.0, "quest:%d:bring-them-home" % QuestRegistry.COLD_BOWL.id],
		[-8.0, "dialogue:iris_illepah:root_sprigs"],
		[8.0, "quest:companion_agreement:serai-lun"],
		[-3.0, "battle:soul_cost:paradox"],
		[8.0, "quest:%d:hold-the-stake" % QuestRegistry.INSTRUMENT_STAKE.id],
		[-3.0, "battle:soul_cost:paradox"],
	]
	for write: Array in writes:
		GameState.set_soul_meter_with_cause(GameState.soul_meter + float(write[0]), str(write[1]))


func after() -> void:
	GameState.from_dict(_state_before)


func test_capture_the_soul_log_on_the_chapter_complete_screen() -> void:
	var out_dir := OS.get_environment("SOUL_METER_CAPTURE_DIR")
	if out_dir.is_empty():
		out_dir = ProjectSettings.globalize_path("user://qa")
	DirAccess.make_dir_recursive_absolute(out_dir)
	for size: Vector2i in SIZES:
		get_tree().root.size = size
		var runner := scene_runner(SCREEN)
		var screen := runner.scene() as Control
		screen.theme = ThemeBuilder.build()
		await runner.simulate_frames(20)
		var log_box := screen.find_child("SoulLog", true, false) as Control
		assert_object(log_box).is_not_null()
		var scroll := log_box.get_parent().get_parent() as ScrollContainer
		if scroll != null:
			scroll.ensure_control_visible(log_box)
		# The boot scene (the title) stays in the tree under the runner's scene; hide it, as the
		# screenshot sweep does, or it draws over the capture.
		var boot_scene := screen.get_tree().current_scene
		if boot_scene != null and boot_scene != screen:
			boot_scene.hide()
		await runner.simulate_frames(10)
		RenderingServer.force_draw()
		await RenderingServer.frame_post_draw
		var image := screen.get_viewport().get_texture().get_image()
		var path := out_dir.path_join(
			"chapter_complete_soul_log_%dx%d.png" % [image.get_width(), image.get_height()]
		)
		image.save_png(path)
		print("SOUL-LOG-CAPTURE: %s" % path)
		if boot_scene != null and boot_scene != screen:
			boot_scene.show()
		screen.hide()
