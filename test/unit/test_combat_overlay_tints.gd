extends GdUnitTestSuite
## #663: the overlay's marked-cell fills (reach range, shroud, light, fire, marks, charge, the walk
## path) are queued as fan triangles and drawn as one triangle array per run, in the order they were
## queued. One `draw_colored_polygon` per cell never batches: a 317-cell reach range cost 317 draw
## calls on every frame of a 100-hostile fight on the GPU bench.


func _overlay() -> Node2D:
	var overlay := auto_free(Node2D.new()) as Node2D
	overlay.set_script(load("res://world/combat_overlay.gd"))
	add_child(overlay)
	return overlay


func _area(points: PackedVector2Array) -> float:
	var twice := 0.0
	for index: int in points.size():
		var next := points[(index + 1) % points.size()]
		twice += points[index].x * next.y - next.x * points[index].y
	return absf(twice) * 0.5


func test_a_hex_queues_four_triangles_fanned_from_its_first_corner() -> void:
	var overlay := _overlay()
	var hex := HexLayout.new(Vector2(40, 30)).corners(Vector2i(2, -1))
	overlay.call("_queue_tint", hex, Color(0.2, 0.4, 0.6, 0.12))
	var points: PackedVector2Array = overlay.get("_tint_points")
	var colors: PackedColorArray = overlay.get("_tint_colors")
	assert_int(points.size()).is_equal(12)
	assert_int(colors.size()).is_equal(12)
	var covered := 0.0
	for start: int in range(0, points.size(), 3):
		assert_vector(points[start]).is_equal(hex[0])
		covered += _area(points.slice(start, start + 3))
	assert_float(covered).is_equal_approx(_area(hex), 0.01)
	for color: Color in colors:
		assert_that(color).is_equal(Color(0.2, 0.4, 0.6, 0.12))


func test_a_diamond_queues_two_triangles_and_fills_keep_their_order() -> void:
	var overlay := _overlay()
	var diamond := PackedVector2Array([Vector2(0, -16), Vector2(32, 0), Vector2(0, 16), Vector2(-32, 0)])
	overlay.call("_queue_tint", diamond, Color.RED)
	overlay.call("_queue_tint", diamond, Color.BLUE)
	var colors: PackedColorArray = overlay.get("_tint_colors")
	assert_int(colors.size()).is_equal(12)
	assert_that(colors[0]).is_equal(Color.RED)
	assert_that(colors[11]).is_equal(Color.BLUE)


func test_flushing_draws_the_queue_and_empties_it() -> void:
	var overlay := _overlay()
	overlay.call("_queue_tint", PackedVector2Array([Vector2.ZERO, Vector2(8, 0), Vector2(0, 8)]), Color.WHITE)
	overlay.call("_flush_tints")
	assert_int((overlay.get("_tint_points") as PackedVector2Array).size()).is_equal(0)
	assert_int((overlay.get("_tint_colors") as PackedColorArray).size()).is_equal(0)
