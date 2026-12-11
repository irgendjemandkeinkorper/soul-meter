extends GdUnitTestSuite
## Every arrival a location names has a marker in its scene (audit L7): without one the player
## is left wherever the scene was authored, or at the map's default on a return.


func test_every_named_arrival_has_its_marker() -> void:
	var missing: Array[String] = []
	for location: LocationDefinition in LocationRegistry.ALL:
		var scene := (load(location.scene_path) as PackedScene).instantiate()
		var ids: Array = [location.default_spawn_id]
		ids.append_array(location.spawns.values())
		for id: Variant in ids:
			var marker := "Spawn" + str(id).to_pascal_case()
			if not scene.find_child(marker, true, false) is Marker2D:
				missing.append("%s: %s" % [location.id, marker])
		scene.free()
	assert_array(missing).override_failure_message(
		"arrivals without a marker: %s" % ", ".join(missing)
	).is_empty()


func test_the_jawbrace_road_returns_beside_its_own_exit() -> void:
	var lip := auto_free((load(LocationRegistry.WOUND_LIP.scene_path) as PackedScene).instantiate()) as Node
	var back := lip.get_node("ReturnToDom") as TravelExit
	var town := auto_free((load(LocationRegistry.DOM.scene_path) as PackedScene).instantiate()) as Node
	var id := LocationRegistry.DOM.resolve_spawn(back.spawn_id)
	var landing := town.find_child("Spawn" + String(id).to_pascal_case(), true, false) as Marker2D
	var out := town.get_node("WoundLip") as TravelExit
	var away := landing.position.distance_to(out.position)
	assert_float(away).override_failure_message(
		"the Jawbrace returns %d px from its exit" % int(away)
	).is_less(200.0)
	# Clear of the trigger (60 x 100), or arriving would send the player straight back.
	assert_float(away).is_greater(70.0)


func test_the_jawbrace_landings_are_open_ground() -> void:
	for pair: Array in [
		[LocationRegistry.DOM, "SpawnFromWoundLip"],
		[LocationRegistry.WOUND_LIP, "SpawnDefault"],
	]:
		var map := auto_free(
			(load((pair[0] as LocationDefinition).scene_path) as PackedScene).instantiate()
		) as Node
		add_child(map)
		await get_tree().process_frame
		await get_tree().process_frame
		var field := map.find_child("FieldMap", true, false) as FieldMap
		var grid: IsoGrid = field.iso_grid() if field != null else null
		var landing := map.find_child(String(pair[1]), true, false) as Marker2D
		assert_object(landing).is_not_null()
		if grid == null or landing == null:
			fail("%s has no grid or no %s" % [pair[0].id, pair[1]])
		elif grid.is_point_solid(grid.world_to_cell(landing.global_position)):
			fail("%s: %s stands on blocked ground" % [pair[0].id, pair[1]])
		remove_child(map)


func test_new_game_arrives_in_the_hall_at_its_entry() -> void:
	var saved := SaveGame.pending_spawn_id
	var target := GameFlow._target_scene
	var target_spawn := GameFlow._target_spawn_id
	SaveGame.pending_spawn_id = &"new_game"
	GameFlow._on_intro_narration_entered()
	var pending := SaveGame.pending_spawn_id
	UIManager.close_all()
	SaveGame.pending_spawn_id = saved
	GameFlow._target_scene = target
	GameFlow._target_spawn_id = target_spawn
	assert_str(String(pending)).is_equal("entry")
