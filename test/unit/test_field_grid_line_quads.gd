extends GdUnitTestSuite
## #663: the floor grid's lines are baked once into a triangle array, a quad per segment, instead
## of `draw_multiline(..., 1.0)`. A width-1 multiline records every segment as its own primitive
## on every frame: ~4.5 ms of render CPU a frame in a 100-hostile fight on the GPU bench. The quads
## are the geometry that multiline draws at that width; on the GPU bench they rendered the same
## pixels at zoom 0.37, 0.5, 1 and 1.6 (docs/qa/fr904-idle-frame-2026-12-06/).


func test_a_segment_becomes_one_quad_of_the_line_width() -> void:
	var quads := FieldGridLayer.line_quads(PackedVector2Array([Vector2(0, 0), Vector2(10, 0)]), 1.0)
	var points: PackedVector2Array = quads[0]
	var indices: PackedInt32Array = quads[1]
	assert_int(points.size()).is_equal(4)
	assert_array(Array(indices)).is_equal([0, 1, 2, 0, 2, 3])
	for point: Vector2 in points:
		assert_float(absf(point.y)).is_equal_approx(0.5, 0.0001)
		assert_bool(point.x == 0.0 or point.x == 10.0).is_true()


func test_every_segment_gets_its_own_quad_in_order() -> void:
	var segments := PackedVector2Array([
		Vector2(0, 0), Vector2(0, 8), Vector2(5, 5), Vector2(9, 8), Vector2(1, 1), Vector2(1, 1),
	])
	var quads := FieldGridLayer.line_quads(segments, 2.0)
	var points: PackedVector2Array = quads[0]
	var indices: PackedInt32Array = quads[1]
	assert_int(points.size()).is_equal(12)
	assert_int(indices.size()).is_equal(18)
	assert_int(indices[6]).is_equal(4)
	# A vertical segment is widened sideways by half the width on each side.
	assert_float(absf(points[0].x)).is_equal_approx(1.0, 0.0001)
	# A zero-length segment stays a degenerate quad at its point instead of producing NaN.
	for index: int in range(8, 12):
		assert_vector(points[index]).is_equal(Vector2(1, 1))


func test_a_built_chunk_bakes_its_lines_once() -> void:
	var chunk: Node2D = FieldGridLayer.new_chunk()
	chunk.set("segments", PackedVector2Array([Vector2(0, 0), Vector2(30, 15), Vector2(30, 15), Vector2(60, 0)]))
	add_child(chunk)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(chunk.call("baked_point_count")).is_equal(8)
	var first: PackedVector2Array = chunk.get("_points")
	chunk.queue_redraw()
	await get_tree().process_frame
	assert_bool(chunk.get("_points") == first).is_true()
	chunk.free()
