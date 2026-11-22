extends GdUnitTestSuite
## Rendered audit 2026-11-22: template art that showed on finished maps, and the loading
## screen that never got the theme.


func test_outdoor_readings_do_not_paint_the_template_square() -> void:
	for pair: Array in [
		["res://world/ashlaren.tscn", "WarehouseChallenge"],
		["res://world/long_verge.tscn", "FormationPlan"],
		["res://world/hollowmere.tscn", "ShrineInscription"],
	]:
		var map := auto_free((load(pair[0]) as PackedScene).instantiate()) as Node
		for part: String in ["Marker", "Accent"]:
			var shown := (map.get_node("%s/%s" % [pair[1], part]) as CanvasItem).visible
			assert_bool(shown).override_failure_message(
				"%s paints the template %s" % [pair[1], part]
			).is_false()


func test_the_loading_screen_wears_the_theme() -> void:
	var screen := auto_free(
		(load(GameFlow.LOADING_SCREEN) as PackedScene).instantiate()
	) as CanvasLayer
	screen.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(screen)
	var root := screen.get_node("Control") as Control
	assert_object(root.theme).override_failure_message(
		"a CanvasLayer's children do not inherit the root theme"
	).is_same(UIManager.ui_theme)


func test_wheel_names_fit_and_clear_their_nodes() -> void:
	var wheel: WheelWidget = auto_free(WheelWidget.new())
	wheel.theme = UIManager.ui_theme
	add_child(wheel)
	wheel.size = Vector2(260, 260)
	var boxes := wheel.label_boxes()
	var bounds := Rect2(Vector2.ZERO, wheel.size)
	for index in boxes.size():
		var angle := TAU * float(index) / float(boxes.size()) - PI / 2.0
		var node := wheel.size / 2.0 + Vector2.from_angle(angle) * wheel.ring_radius()
		var mark := Rect2(node - Vector2.ONE * WheelWidget.NODE_RADIUS, Vector2.ONE * WheelWidget.NODE_RADIUS * 2.0)
		assert_bool(bounds.encloses(boxes[index])).override_failure_message(
			"%s is clipped" % ElementWheel.ORDER[index]
		).is_true()
		assert_bool(boxes[index].intersects(mark)).override_failure_message(
			"%s covers its node" % ElementWheel.ORDER[index]
		).is_false()
