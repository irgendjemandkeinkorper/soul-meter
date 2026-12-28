extends GdUnitTestSuite
## #594 rendered check: the longest Soul-cost route in the dialogue panel, with its price chip and
## promise line. Capture harness, not an assertion suite; run it explicitly under Xvfb:
##   SOUL_METER_CAPTURE_DIR=<dir> bash scripts/test.sh -a test/manual/soul_routes_capture.gd

const SIZES: Array[Vector2i] = [Vector2i(1366, 768), Vector2i(1920, 1080)]


func test_capture_the_routes_in_the_dialogue_panel() -> void:
	var state_before := GameState.to_dict().duplicate(true)
	var quests_before := QuestRegistry.to_dict().duplicate(true)
	var out_dir := OS.get_environment("SOUL_METER_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.set_soul_meter_with_cause(50.0, "test:setup")
	for quest: DomSideQuest in [QuestRegistry.COLD_BOWL, QuestRegistry.ASH_IN_THE_RAIN]:
		QuestRegistry.reset()
		QuestRegistry.offer_side_quest(quest)
		for flag: String in quest.required_flags:
			GameState.set_flag(flag, true)
		for size: Vector2i in SIZES:
			get_tree().root.size = size
			if get_tree().current_scene != null:
				get_tree().current_scene.hide()
			var balloon: Node = load("res://ui/dialogue/dialogue_balloon.tscn").instantiate()
			get_tree().root.add_child(balloon)
			balloon.call("start", load("res://dialogue/dom_side_quests.dialogue"), quest.dialogue_title + "_hub")
			for _frame: int in 40:
				await get_tree().process_frame
			for button: Node in balloon.find_children("*", "Button", true, false):
				var text := str(button.get("text")) + " ".join(button.find_children("*", "Label", true, false).map(func(label: Node) -> String: return str(label.get("text"))))
				if "SOUL −" in text:
					(button as Button).grab_focus()
			for _frame: int in 20:
				await get_tree().process_frame
			RenderingServer.force_draw()
			await RenderingServer.frame_post_draw
			var path := out_dir.path_join("%s-%d.png" % [quest.dialogue_title, size.x])
			get_viewport().get_texture().get_image().save_png(path)
			print("SOUL-ROUTES-CAPTURE: ", path)
			balloon.queue_free()
			await get_tree().process_frame
	QuestRegistry.reset()
	QuestRegistry.from_dict(quests_before)
	GameState.from_dict(state_before)
