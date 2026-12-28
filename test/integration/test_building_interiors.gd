extends GdUnitTestSuite

const BuildingDoorScene := preload("res://actors/building_door/building_door.tscn")
const BuildingInteriorScene := preload("res://world/interiors/building_interior.tscn")
const PlayerScene := preload("res://actors/player/player.tscn")
const SaveGameScript := preload("res://globals/save_game.gd")
const FLOOR_TEXTURE_PATH := "res://assets/generated/sprites/world/dom-interior-floor--wood-panel.png"
const WALL_TEXTURE_PATH := "res://assets/generated/sprites/world/dom-interior-wall--brick.png"
const COUNTER_TEXTURE_PATH := "res://assets/generated/sprites/interior/dom-interior-counter--bar.png"
const SHARED_INTERIOR_SCENE_PATH := "res://world/interiors/building_interior.tscn"
const MAX_SOLID_PROP_FOOTPRINT_SIZE := Vector2(120.0, 48.0)
## Interiors drawn as a walk-in rooms plan rather than one dressed room (owner rulings of
## 2026-11-04 for the Lower Trial Hall): their solids are the plan's walls and furniture, not
## SolidProps, and their arrival is a room of the plan, not a spot below a back-wall exit door.
const ROOMS_PLAN_INTERIORS: Array[String] = ["res://world/interiors/lower_trial_hall.tscn"]
## The 1.2–1.4 door band was ratified (#210) against the unscaled player art.
## UnitArt later shrank field actors (0.55, then a per-texture factor to the
## 112 px adult height, owner decisions 2026-08-31 / 2026-10-05) while
## environment art stayed at authored size, so the band is checked against the
## player's height before that factor.
const MIN_DOOR_TO_PLAYER_HEIGHT_RATIO := 1.2
const MAX_DOOR_TO_PLAYER_HEIGHT_RATIO := 1.4
const MAX_PROP_TO_DOOR_HEIGHT_RATIO := 1.0
const MAX_ARCHITECTURE_TO_DOOR_HEIGHT_RATIO := 1.8
const TALL_ARCHITECTURE_NAME_PARTS: Array[String] = ["Shelf", "Shelving", "Column"]
## Wave AD gate finding: the occupant contract must pin EXACT counts, not just a
## ceiling — a `<=` alone lets every staffed room silently lose all its
## occupants. Rooms absent from this map must have zero.
const AMBIENT_VILLAGERS_BY_SCENE: Dictionary = {
	"res://world/interiors/town_hall.tscn": 2,
	"res://world/interiors/iron_companies.tscn": 2,
	"res://world/interiors/equipment_shop.tscn": 1,
	"res://world/interiors/registry_archive.tscn": 1,
	"res://world/interiors/trial_hall.tscn": 2,
	"res://world/interiors/garrison_yard.tscn": 2,
}
## Interiors use a two-layer dressing variant of the field pattern: floor
## detail is baked into each room's painterly backdrop, so GroundDetails is
## optional indoors (when present it must keep the field contract — z -2, not
## y-sorted, no collision). SoftDetails and SolidProps stay mandatory, and no
## unnamed layers may ride along.
const ALLOWED_DRESSING_LAYERS: Array[String] = [
	"GroundDetails", "SoftDetails", "SolidProps", "AmbientOccupants",
]

var _game_state_before: Dictionary = {}
var _reputation_before: Dictionary = {}
var _renown_before: Dictionary = {}
var _quests_before: Dictionary = {}
var _target_scene_before := ""
var _target_spawn_before: StringName = &"default"
var _pending_position_before := Vector2.ZERO
var _has_pending_position_before := false
var _pending_spawn_before: StringName = &"default"
var _current_scene_before: Node
var _test_save_paths: Array[String] = []


func before_test() -> void:
	_game_state_before = GameState.to_dict()
	_reputation_before = Reputation.to_dict()
	_renown_before = Renown.to_dict()
	_quests_before = QuestRegistry.to_dict()
	_target_scene_before = GameFlow._target_scene
	_target_spawn_before = GameFlow._target_spawn_id
	_pending_position_before = SaveGame.pending_player_position
	_has_pending_position_before = SaveGame.has_pending_player_position
	_pending_spawn_before = SaveGame.pending_spawn_id
	_current_scene_before = get_tree().current_scene
	_test_save_paths.clear()
	SaveGame.has_pending_player_position = false
	SaveGame.pending_spawn_id = &"default"


func after_test() -> void:
	if get_tree().current_scene != _current_scene_before:
		get_tree().current_scene = _current_scene_before
	_remove_test_saves()
	GameState.from_dict(_game_state_before)
	Reputation.from_dict(_reputation_before)
	Renown.from_dict(_renown_before)
	QuestRegistry.from_dict(_quests_before)
	GameFlow._target_scene = _target_scene_before
	GameFlow._target_spawn_id = _target_spawn_before
	SaveGame.pending_player_position = _pending_position_before
	SaveGame.has_pending_player_position = _has_pending_position_before
	SaveGame.pending_spawn_id = _pending_spawn_before


func test_shared_interior_keeps_contract_and_loads_palette_modulated_textures() -> void:
	for texture_path: String in [FLOOR_TEXTURE_PATH, WALL_TEXTURE_PATH]:
		var exists_for_export := (
			ResourceLoader.exists(texture_path) or FileAccess.file_exists(texture_path)
		)
		assert_bool(exists_for_export) \
			.override_failure_message("Interior texture is missing: %s" % texture_path) \
			.is_true()
		var loaded_texture := load(texture_path) as Texture2D if exists_for_export else null
		assert_object(loaded_texture) \
			.override_failure_message("Interior texture does not load as Texture2D: %s" % texture_path) \
			.is_not_null()

	var interior := auto_free(BuildingInteriorScene.instantiate()) as BuildingInterior
	interior.exit_transition_id = &"registry_archive_exit"
	add_child(interior)
	_assert_room_presentation(interior)
	assert_object(interior.get_node_or_null("Player")).is_not_null()
	assert_object(interior.get_node_or_null("ExitDoor")).is_not_null()
	assert_object(interior.get_node_or_null("FieldHUD")).is_not_null()

	var floor := interior.get_node_or_null("Floor") as Polygon2D
	assert_object(floor).is_not_null()
	if floor != null:
		assert_object(floor.texture).is_not_null()
		if floor.texture != null:
			assert_str(floor.texture.resource_path).is_equal(FLOOR_TEXTURE_PATH)
		assert_int(floor.texture_repeat).is_equal(CanvasItem.TEXTURE_REPEAT_ENABLED)
		# Painterly source textures already contain dark shading. The room tint
		# must retain enough light for their grain to remain visible.
		assert_float(floor.color.v).is_greater_equal(0.65)

	for wall_name: String in ["WallTop", "WallBottom", "WallLeft", "WallRight"]:
		var wall := interior.get_node_or_null(wall_name) as Polygon2D
		assert_object(wall) \
			.override_failure_message("Shared interior is missing textured node %s." % wall_name) \
			.is_not_null()
		if wall == null:
			continue
		assert_object(wall.texture).is_not_null()
		if wall.texture != null:
			assert_str(wall.texture.resource_path).is_equal(WALL_TEXTURE_PATH)
		assert_int(wall.texture_repeat).is_equal(CanvasItem.TEXTURE_REPEAT_ENABLED)
		assert_float(wall.color.v).is_greater_equal(0.65)


func test_all_registered_interiors_load_with_collision_spawns_exit_and_placement_markers() -> void:
	var saves = auto_free(SaveGameScript.new())
	var diagnostics: Array[String] = []
	saves.spawn_marker_diagnostic.connect(
		func(severity: String, marker_name: String, scene_path: String) -> void:
			diagnostics.append("%s:%s:%s" % [severity, marker_name, scene_path])
	)
	for entry: BuildingTransitionDefinition in BuildingTransitionRegistry.ENTRIES:
		var packed := load(entry.destination_scene) as PackedScene
		assert_object(packed).is_not_null()
		var interior := auto_free(packed.instantiate()) as Node2D
		add_child(interior)
		_assert_room_presentation(interior)
		var player := interior.find_child("Player", true, false) as Player
		var spawn_default := interior.find_child("SpawnDefault", true, false) as Marker2D
		var spawn_entry := interior.find_child("SpawnEntry", true, false) as Marker2D
		var exit_door := interior.find_child("ExitDoor", true, false) as BuildingDoor
		var door_sprite := exit_door.get_node("DoorSprite") as Sprite2D
		var walls := interior.find_child("Walls", true, false)
		assert_object(player).is_not_null()
		assert_object(spawn_default).is_not_null()
		assert_object(spawn_entry).is_not_null()
		assert_object(exit_door).is_not_null()
		assert_object(walls).is_not_null()
		assert_object(interior.find_child("VendorSpot", true, false)).is_not_null()
		assert_object(interior.find_child("NpcSpot", true, false)).is_not_null()
		assert_int(_valid_collision_shape_count(walls)).is_equal(4)
		assert_str(exit_door.transition_id).is_equal(
			String(BuildingTransitionRegistry.exit_for(entry.building_id).id)
		)
		assert_vector(spawn_entry.global_position).is_equal(entry.destination_spawn_position)
		if not entry.destination_scene in ROOMS_PLAN_INTERIORS:
			assert_float(spawn_entry.global_position.y).is_greater_equal(door_sprite.global_position.y + 40.0)
		diagnostics.clear()
		saves.has_pending_player_position = false
		saves.pending_spawn_id = entry.spawn_id
		saves.apply_pending_location(interior)
		assert_array(diagnostics).is_empty()
		assert_vector(player.global_position).is_equal(spawn_entry.global_position)


func test_tavern_has_room_presentation_and_textured_wood_counter() -> void:
	var tavern := _make_scene(GameFlow.TAVERN_SCENE)
	_assert_room_presentation(tavern)
	var counter := tavern.get_node("Counter") as Polygon2D
	assert_object(counter.texture).is_not_null()
	if counter.texture != null:
		assert_str(counter.texture.resource_path).is_equal(COUNTER_TEXTURE_PATH)
	assert_object(counter.color).is_equal(Color.WHITE)
	assert_int(counter.uv.size()).is_equal(counter.polygon.size())


func test_all_registered_interior_npc_anchors_resolve_inside_enlarged_floors() -> void:
	var data := load("res://data/generated/dom_npc_placements.json") as JSON
	var placements: Dictionary = data.data["placements"]
	var checked_npcs := 0
	for scene_path: String in _registered_concrete_interior_paths():
		var interior := _make_scene(scene_path)
		var floor := interior.find_child("Floor", true, false) as Polygon2D
		for npc_id: String in placements:
			var placement: Dictionary = placements[npc_id]
			if placement["scene"] != scene_path:
				continue
			var anchor := interior.find_child(placement["anchor"], true, false) as Marker2D
			assert_object(anchor).override_failure_message("Missing NPC anchor: %s" % npc_id).is_not_null()
			if anchor == null:
				continue
			var offset: Array = placement["offset"]
			var global_position := anchor.global_position + Vector2(float(offset[0]), float(offset[1]))
			assert_bool(Geometry2D.is_point_in_polygon(floor.to_local(global_position), floor.polygon)) \
				.override_failure_message("NPC placement outside enlarged floor: %s" % npc_id).is_true()
			checked_npcs += 1
	assert_int(checked_npcs).is_equal(30)


func test_camera_limits_follow_floor_bounds_in_a_translated_room() -> void:
	var interior := auto_free(BuildingInteriorScene.instantiate()) as BuildingInterior
	interior.exit_transition_id = &"registry_archive_exit"
	interior.position = Vector2(120, -80)
	var floor := interior.get_node("Floor") as Polygon2D
	floor.polygon = PackedVector2Array([
		Vector2(-160, -120), Vector2(1120, -120), Vector2(1120, 760), Vector2(-160, 760),
	])
	add_child(interior)
	_assert_camera_limits(interior, floor)


func test_entry_spawns_clear_exit_door_art() -> void:
	var paths := _registered_concrete_interior_paths()
	paths.append(SHARED_INTERIOR_SCENE_PATH)
	paths.append(GameFlow.TAVERN_SCENE)
	for path: String in paths:
		if path in ROOMS_PLAN_INTERIORS:
			continue
		var interior := auto_free(load(path).instantiate()) as Node2D
		var spawn := interior.find_child("SpawnEntry", true, false) as Marker2D
		var door := interior.find_child("ExitDoorSprite", true, false) as Sprite2D
		if door == null:
			door = interior.find_child("ExitDoor", true, false).get_node("DoorSprite") as Sprite2D
		assert_float(spawn.global_position.y) \
			.override_failure_message("Entry overlaps exit door art: %s" % path) \
			.is_greater_equal(door.global_position.y + 40.0)


func test_all_registered_concrete_interiors_meet_dressing_contract() -> void:
	for scene_path: String in _registered_concrete_interior_paths():
		var packed := load(scene_path) as PackedScene
		assert_object(packed) \
			.override_failure_message("Registered interior does not load: %s" % scene_path) \
			.is_not_null()
		if packed == null:
			continue

		var interior := auto_free(packed.instantiate()) as Node2D
		add_child(interior)
		var dressing := _find_dressing_node(interior)
		assert_object(dressing) \
			.override_failure_message("Registered interior has no *Dressing Node2D: %s" % scene_path) \
			.is_not_null()
		if dressing == null:
			continue

		for layer: Node in dressing.get_children():
			assert_bool(ALLOWED_DRESSING_LAYERS.has(String(layer.name))) \
				.override_failure_message(
					"Dressing layer %s is not one of %s: %s"
					% [layer.name, ALLOWED_DRESSING_LAYERS, scene_path]
				) \
				.is_true()

		var ground_details := dressing.get_node_or_null("GroundDetails") as Node2D
		if ground_details != null:
			assert_int(ground_details.z_index) \
				.override_failure_message("GroundDetails must sit at z -2: %s" % scene_path) \
				.is_equal(-2)
			assert_bool(ground_details.y_sort_enabled) \
				.override_failure_message("GroundDetails must not y-sort: %s" % scene_path) \
				.is_false()
			assert_array(ground_details.find_children("*", "CollisionObject2D", true, false)) \
				.override_failure_message("GroundDetails must not collide: %s" % scene_path) \
				.is_empty()

		var soft_details := dressing.get_node_or_null("SoftDetails") as Node2D
		assert_object(soft_details) \
			.override_failure_message("Dressing has no SoftDetails layer: %s" % scene_path) \
			.is_not_null()
		if soft_details != null:
			assert_bool(soft_details.y_sort_enabled) \
				.override_failure_message("SoftDetails must y-sort: %s" % scene_path) \
				.is_true()
			assert_array(soft_details.find_children("*", "CollisionObject2D", true, false)) \
				.override_failure_message("SoftDetails props must not collide: %s" % scene_path) \
				.is_empty()

		var solid_props := dressing.get_node_or_null("SolidProps") as Node2D
		if scene_path in ROOMS_PLAN_INTERIORS:
			assert_object(solid_props).override_failure_message(
				"A rooms plan keeps its solids in the plan: %s" % scene_path
			).is_null()
			solid_props = null
		else:
			assert_object(solid_props) \
				.override_failure_message("Dressing has no SolidProps layer: %s" % scene_path) \
				.is_not_null()
		if solid_props != null:
			var static_props := solid_props.find_children("*", "StaticBody2D", true, false)
			assert_array(static_props) \
				.override_failure_message("SolidProps has no StaticBody2D props: %s" % scene_path) \
				.is_not_empty()
			for prop: Node in static_props:
				assert_bool(_has_only_valid_direct_footprint_collisions(prop)) \
					.override_failure_message(
						"Solid prop %s needs enabled, direct CollisionShape2D footprints no larger than %s: %s"
						% [prop.name, MAX_SOLID_PROP_FOOTPRINT_SIZE, scene_path]
					) \
					.is_true()

		assert_int(_ambient_prop_motion_count(interior)) \
			.override_failure_message("Interior has no AmbientPropMotion sprite: %s" % scene_path) \
			.is_greater_equal(1)

		var villagers := _ambient_villagers_in(interior)
		var expected_villagers := int(AMBIENT_VILLAGERS_BY_SCENE.get(scene_path, 0))
		assert_int(villagers.size()) \
			.override_failure_message(
				"Interior has %d ambient villagers; expected exactly %d: %s"
				% [villagers.size(), expected_villagers, scene_path]
			) \
			.is_equal(expected_villagers)
		if villagers.is_empty():
			continue

		var room_bounds := _interior_walkable_bounds(interior)
		assert_bool(room_bounds.has_area()) \
			.override_failure_message("Could not derive room-wall bounds: %s" % scene_path) \
			.is_true()
		for villager: AmbientVillager in villagers:
			var authored_bounds := _villager_authored_global_bounds(villager)
			assert_bool(_rect_encloses(room_bounds, authored_bounds)) \
				.override_failure_message(
					"Villager %s authored bounds %s leave room bounds %s: %s"
					% [villager.name, authored_bounds, room_bounds, scene_path]
				) \
					.is_true()


func test_all_registered_concrete_interiors_meet_scale_and_signage_contract() -> void:
	for scene_path: String in _registered_concrete_interior_paths():
		var packed := load(scene_path) as PackedScene
		assert_object(packed) \
			.override_failure_message("Registered interior does not load: %s" % scene_path) \
			.is_not_null()
		if packed == null:
			continue

		var interior := auto_free(packed.instantiate()) as Node2D
		add_child(interior)
		var player := interior.find_child("Player", true, false) as Player
		var exit_door := interior.find_child("ExitDoor", true, false) as BuildingDoor
		var dressing := _find_dressing_node(interior)
		assert_object(player) \
			.override_failure_message("Registered interior has no Player: %s" % scene_path) \
			.is_not_null()
		assert_object(exit_door) \
			.override_failure_message("Registered interior has no ExitDoor: %s" % scene_path) \
			.is_not_null()
		assert_object(dressing) \
			.override_failure_message("Registered interior has no *Dressing Node2D: %s" % scene_path) \
			.is_not_null()
		if player == null or exit_door == null or dressing == null:
			continue

		var player_sprite := player.get_node_or_null("Sprite2D") as Sprite2D
		var door_sprite := exit_door.get_node_or_null("DoorSprite") as Sprite2D
		assert_object(player_sprite) \
			.override_failure_message("Player has no Sprite2D in %s" % scene_path) \
			.is_not_null()
		assert_object(door_sprite) \
			.override_failure_message("ExitDoor has no DoorSprite in %s" % scene_path) \
			.is_not_null()
		if player_sprite == null or door_sprite == null:
			continue

		var player_visual_height := _opaque_visual_height(player_sprite)
		var door_visual_height := _texture_visual_height(door_sprite)
		assert_float(player_visual_height) \
			.override_failure_message("Player texture has no rendered pixels: %s" % scene_path) \
			.is_greater(0.0)
		assert_float(door_visual_height) \
			.override_failure_message("Door texture has no visual height: %s" % scene_path) \
			.is_greater(0.0)
		if player_visual_height <= 0.0 or door_visual_height <= 0.0:
			continue

		var player_world_factor := absf(player_sprite.scale.y)
		var door_to_player_ratio := door_visual_height / (player_visual_height / player_world_factor)
		assert_float(door_to_player_ratio) \
			.override_failure_message(
				"Door/player visual-height ratio %.3f must be at least %.1f: %s"
				% [door_to_player_ratio, MIN_DOOR_TO_PLAYER_HEIGHT_RATIO, scene_path]
			) \
			.is_greater_equal(MIN_DOOR_TO_PLAYER_HEIGHT_RATIO)
		assert_float(door_to_player_ratio) \
			.override_failure_message(
				"Door/player visual-height ratio %.3f must be at most %.1f: %s"
				% [door_to_player_ratio, MAX_DOOR_TO_PLAYER_HEIGHT_RATIO, scene_path]
			) \
			.is_less_equal(MAX_DOOR_TO_PLAYER_HEIGHT_RATIO)

		for descendant: Node in dressing.find_children("*", "Sprite2D", true, false):
			var prop_sprite := descendant as Sprite2D
			if prop_sprite == null or _has_named_ancestor(prop_sprite, dressing, "AmbientOccupants"):
				continue
			var prop_visual_height := _texture_visual_height(prop_sprite)
			var maximum_ratio := (
				MAX_ARCHITECTURE_TO_DOOR_HEIGHT_RATIO
				if _is_tall_architecture_sprite(prop_sprite, dressing)
				else MAX_PROP_TO_DOOR_HEIGHT_RATIO
			)
			assert_float(prop_visual_height / door_visual_height) \
				.override_failure_message(
					"Dressing prop %s is taller than its %.1fx door limit: %s"
					% [prop_sprite.get_path(), maximum_ratio, scene_path]
				) \
				.is_less_equal(maximum_ratio)

		for descendant: Node in interior.find_children("*", "Label", true, false):
			var label := descendant as Label
			if label == null or not _is_floating_all_caps_floor_label(label, interior, exit_door):
				continue
			assert_bool(false) \
				.override_failure_message(
					"Floating all-caps floor label %s (%s) remains in %s"
					% [label.get_path(), label.text, scene_path]
				) \
				.is_true()


func test_interior_backdrop_covers_full_hd_without_changing_gameplay_scale() -> void:
	var runner := scene_runner("res://world/interiors/registry_archive.tscn")
	var player := runner.find_child("Player", true, false) as Player
	var camera := player.get_node("Camera2D") as Camera2D
	var backdrop := runner.find_child("Backdrop", true, false) as Polygon2D
	var viewport_size := Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width")),
		float(ProjectSettings.get_setting("display/window/size/viewport_height")),
	)
	var visible_world_size := viewport_size / camera.zoom
	var room_center := Vector2(player.camera_bounds.get_center())
	var backdrop_bounds := _polygon_bounds(backdrop.polygon)

	assert_vector(camera.zoom).is_equal(Vector2.ONE)
	assert_float(backdrop_bounds.position.x).is_less_equal(
		room_center.x - visible_world_size.x * 0.5
	)
	assert_float(backdrop_bounds.position.y).is_less_equal(
		room_center.y - visible_world_size.y * 0.5
	)
	assert_float(backdrop_bounds.end.x).is_greater_equal(
		room_center.x + visible_world_size.x * 0.5
	)
	assert_float(backdrop_bounds.end.y).is_greater_equal(
		room_center.y + visible_world_size.y * 0.5
	)


func test_interior_collision_prevents_the_player_from_leaving_through_a_wall() -> void:
	var runner := scene_runner("res://world/interiors/registry_archive.tscn")
	var player := runner.find_child("Player", true, false) as Player
	var bottom := runner.scene().get_node("Room/Walls/Bottom") as CollisionShape2D
	var shape := bottom.shape as RectangleShape2D
	var inner_wall_y := bottom.global_position.y - shape.size.y * 0.5
	var start_y: float = player.global_position.y
	runner.simulate_action_press("move_down")
	await runner.simulate_frames(90)
	runner.simulate_action_release("move_down")
	assert_float(player.global_position.y).is_greater(start_y)
	assert_float(player.global_position.y).is_less(inner_wall_y)


func test_registry_archive_round_trip_returns_to_its_matching_town_spawn() -> void:
	_round_trip(&"registry_archive")


func test_players_house_round_trip_returns_to_its_matching_town_spawn() -> void:
	_round_trip(&"players_house")


func test_item_shop_round_trip_returns_to_its_matching_town_spawn() -> void:
	_round_trip(&"item_shop")


func test_bell_house_stays_locked_until_its_existing_quest_flag_then_round_trips() -> void:
	GameState.flags.erase("dom_bell_quest_open")
	var original_target: String = GameFlow._target_scene
	var door := _make_door(&"bell_house_enter")
	var player := auto_free(PlayerScene.instantiate()) as Player
	door._on_body(player, true)
	assert_bool(door._is_unlocked()).is_false()
	assert_bool(door._try_travel()).is_false()
	assert_str(GameFlow._target_scene).is_equal(original_target)
	GameState.set_flag("dom_bell_quest_open", true)
	assert_bool(door._is_unlocked()).is_true()
	_round_trip(&"bell_house")


func test_cask_warehouse_stays_locked_until_the_casks_are_traced_then_round_trips() -> void:
	GameState.flags.erase("dom_dishonest_casks_traced")
	var entry := BuildingTransitionRegistry.entry_for(&"cask_warehouse")
	var source := _make_scene(entry.source_scene)
	var door := _find_transition_door(source, entry.id)
	var player := source.find_child("Player", true, false) as Player
	var original_target: String = GameFlow._target_scene
	door._on_body(player, true)
	assert_bool(door._is_unlocked()).is_false()
	assert_bool(door._try_travel()).is_false()
	assert_str(GameFlow._target_scene).is_equal(original_target)
	GameState.set_flag("dom_dishonest_casks_traced", true)
	assert_bool(door._is_unlocked()).is_true()
	_round_trip(&"cask_warehouse")


func test_garrison_yard_stays_locked_until_iron_companies_standing_is_warm() -> void:
	# Leave the chart's mirrored guard granted, then reset the ledger the way a load or a new
	# game does (no signal): the door must judge the standing as it is now.
	Reputation.record("player", "iron-companies", 15.0, "stale guard", "dom")
	Reputation.from_dict({})
	var entry := BuildingTransitionRegistry.entry_for(&"garrison_yard")
	var source := _make_scene(entry.source_scene)
	var door := _find_transition_door(source, entry.id)
	var player := source.find_child("Player", true, false) as Player
	var original_target: String = GameFlow._target_scene
	door._on_body(player, true)
	assert_bool(door._is_unlocked()).is_false()
	assert_bool(door._try_travel()).is_false()
	assert_str(GameFlow._target_scene).is_equal(original_target)
	Reputation.record("player", "iron-companies", 15.0, "test gate", "dom")
	assert_bool(door._is_unlocked()).is_true()
	_round_trip(&"garrison_yard")


func test_starting_town_wires_all_ten_registry_entries_and_return_spawns() -> void:
	var town := _make_town()
	var town_entries := BuildingTransitionRegistry.entries_from(GameFlow.TOWN_SCENE)
	var entrance_count := 0
	for child: Node in town.get_children():
		var candidate := child as BuildingDoor
		if candidate != null and String(candidate.transition_id).ends_with("_enter"):
			entrance_count += 1
	assert_int(town_entries.size()).is_equal(10)
	assert_int(entrance_count).is_equal(town_entries.size())

	for entry: BuildingTransitionDefinition in town_entries:
		var door := _find_transition_door(town, entry.id)
		var anchor := town.find_child(String(entry.source_anchor), true, false)
		var exit := BuildingTransitionRegistry.exit_for(entry.building_id)
		var marker := town.find_child(_spawn_marker_name(exit.spawn_id), true, false) as Marker2D
		assert_object(door).is_not_null()
		assert_object(anchor).is_not_null()
		assert_vector(door.position).is_equal(entry.source_position)
		assert_object(marker).is_not_null()
		assert_vector(marker.position).is_equal(exit.destination_spawn_position)


func test_all_ten_wired_town_doors_complete_a_real_scene_round_trip() -> void:
	GameState.set_flag("dom_bell_quest_open", true)
	for entry: BuildingTransitionDefinition in BuildingTransitionRegistry.entries_from(
		GameFlow.TOWN_SCENE
	):
		_round_trip(entry.building_id)


func test_all_fourteen_additional_transitions_complete_a_real_scene_round_trip() -> void:
	GameState.set_flag("dom_dishonest_casks_traced", true)
	GameState.set_flag("deep_trial_open", true)
	Reputation.from_dict({})
	Reputation.record("player", "iron-companies", 15.0, "test gate", "dom")
	var round_trip_count := 0
	for entry: BuildingTransitionDefinition in BuildingTransitionRegistry.ENTRIES:
		if entry.source_scene == GameFlow.TOWN_SCENE:
			continue
		_round_trip(entry.building_id)
		round_trip_count += 1
	# Dom's ten plus Ashlaren's weighing hall and millhouse (C2 / #239). Kesselford's Wayhouse and
	# Chandlery are walk-in since item 35 (C1 / #238).
	assert_int(round_trip_count).is_equal(12)


func test_starting_town_hides_debug_markers_behind_rendered_props() -> void:
	var town := _make_town()
	var interactable_count := 0
	for child: Node in town.get_children():
		var interactable := child as SMInteractable
		if interactable == null:
			continue
		interactable_count += 1
		var marker := interactable.get_node("Marker") as CanvasItem
		var accent := interactable.get_node("Accent") as CanvasItem
		assert_bool(marker.visible).is_false()
		assert_bool(accent.visible).is_false()
	assert_int(interactable_count).is_equal(10)

	for sprite_name in [
		"NoticeBoardSprite",
		"BellInspectionLantern",
		"RiverShrineLantern",
		"ItemShopBench",
		"EquipmentShopBanner",
		"GarrisonBanner",
		"TownHallBanner",
		"ChefsHousePot",
		"PlayersHouseLantern",
		"SavePointLantern",
	]:
		var prop := town.find_child(sprite_name, true, false) as Sprite2D
		assert_object(prop).is_not_null()
		assert_object(prop.texture).is_not_null()

	for entry: BuildingTransitionDefinition in BuildingTransitionRegistry.entries_from(
		GameFlow.TOWN_SCENE
	):
		var door := _find_transition_door(town, entry.id)
		var panel := door.get_node("DoorPanel") as CanvasItem
		var threshold := door.get_node("Threshold") as CanvasItem
		assert_bool(panel.visible).is_false()
		assert_bool(threshold.visible).is_false()
		# The painterly facade art draws its own door, so there's no separate
		# placeholder door sprite to hide behind any more (removed alongside
		# the Dom revamp wave-2 art) — verify the facade itself is present
		# and textured instead.
		var building_node := town.find_child(String(entry.source_anchor), true, false)
		assert_object(building_node).is_not_null()
		var facade := building_node.find_child("Facade", true, false) as Sprite2D
		assert_object(facade).is_not_null()
		assert_object(facade.texture).is_not_null()


func test_direct_door_supports_a_minimum_reputation_band_gate() -> void:
	Reputation.from_dict({})
	var door := auto_free(BuildingDoorScene.instantiate()) as BuildingDoor
	door.destination_scene = GameFlow.TOWN_SCENE
	door.destination_location_id = &"dom"
	door.reputation_faction = "mirror-choir"
	door.minimum_reputation_band = &"warm"
	add_child(door)
	assert_bool(door._is_unlocked()).is_false()
	Reputation.record("player", "mirror-choir", 15.0, "test gate", "test")
	assert_bool(door._is_unlocked()).is_true()


func test_save_load_inside_an_interior_restores_scene_and_player_position() -> void:
	var entry := BuildingTransitionRegistry.entry_for(&"registry_stacks")
	var packed := load(entry.destination_scene) as PackedScene
	var interior := auto_free(packed.instantiate()) as Node2D
	get_tree().root.add_child(interior)
	get_tree().current_scene = interior
	var player := interior.find_child("Player", true, false) as Player
	var saved_position := Vector2(612, 442)
	player.global_position = saved_position
	GameFlow._target_scene = entry.destination_scene
	GameFlow._target_spawn_id = entry.spawn_id

	var saves = auto_free(SaveGameScript.new())
	add_child(saves)
	_configure_test_paths(saves)
	# SaveGame no longer writes GameFlow's private target state; it emits a
	# LoadDestination that GameFlow resolves. The autoload wires this in _ready(),
	# so a detached instance must mirror that wiring to exercise the same path.
	saves.load_requested.connect(GameFlow.load_destination)
	assert_bool(saves.save()).is_true()
	GameFlow._target_scene = GameFlow.TOWN_SCENE
	GameFlow._target_spawn_id = &"default"
	player.global_position = Vector2.ZERO
	assert_bool(saves.load_save()).is_true()
	assert_str(GameFlow._target_scene).is_equal(entry.destination_scene)
	assert_str(GameFlow._target_spawn_id).is_equal(String(entry.spawn_id))
	assert_bool(saves.has_pending_player_position).is_true()

	var restored := auto_free(packed.instantiate()) as Node2D
	add_child(restored)
	var restored_player := restored.find_child("Player", true, false) as Player
	saves.apply_pending_location(restored)
	assert_vector(restored_player.global_position).is_equal(saved_position)


func _round_trip(building_id: StringName) -> void:
	var entry := BuildingTransitionRegistry.entry_for(building_id)
	var exit := BuildingTransitionRegistry.exit_for(building_id)
	var source := _make_scene(entry.source_scene)
	var door := _find_transition_door(source, entry.id)
	var player := source.find_child("Player", true, false) as Player
	assert_vector(door.position).is_equal(entry.source_position)
	door._on_body(player, true)
	assert_bool(door._try_travel()).is_true()
	assert_str(GameFlow._target_scene).is_equal(entry.destination_scene)
	assert_str(GameFlow._target_spawn_id).is_equal(String(entry.spawn_id))
	assert_str(SaveGame.pending_spawn_id).is_equal(String(entry.spawn_id))

	var packed := load(entry.destination_scene) as PackedScene
	var interior := auto_free(packed.instantiate()) as Node2D
	add_child(interior)
	SaveGame.apply_pending_location(interior)
	var interior_player := interior.find_child("Player", true, false) as Player
	var entry_marker := interior.find_child("SpawnEntry", true, false) as Marker2D
	assert_vector(interior_player.global_position).is_equal(entry_marker.global_position)
	var exit_door := interior.find_child("ExitDoor", true, false) as BuildingDoor
	exit_door._on_body(interior_player, true)
	assert_bool(exit_door._try_travel()).is_true()
	assert_str(GameFlow._target_scene).is_equal(exit.destination_scene)
	assert_str(GameFlow._target_spawn_id).is_equal(String(exit.spawn_id))

	var source_player := source.find_child("Player", true, false) as Player
	var return_marker := source.find_child(
		_spawn_marker_name(exit.spawn_id), true, false
	) as Marker2D
	assert_object(return_marker).is_not_null()
	assert_vector(return_marker.position).is_equal(exit.destination_spawn_position)
	SaveGame.apply_pending_location(source)
	assert_vector(source_player.global_position).is_equal(return_marker.global_position)


func _make_town() -> Node2D:
	return _make_scene(GameFlow.TOWN_SCENE)


func _make_scene(scene_path: String) -> Node2D:
	var packed := load(scene_path) as PackedScene
	assert_object(packed).is_not_null()
	var scene := auto_free(packed.instantiate()) as Node2D
	add_child(scene)
	return scene


func _find_transition_door(scene: Node, transition_id: StringName) -> BuildingDoor:
	for child: Node in scene.find_children("*", "", true, false):
		var door := child as BuildingDoor
		if door != null and door.transition_id == transition_id:
			return door
	fail("no BuildingDoor with transition id '%s'" % transition_id)
	return null


func _make_door(transition_id: StringName) -> BuildingDoor:
	var door := auto_free(BuildingDoorScene.instantiate()) as BuildingDoor
	door.transition_id = transition_id
	add_child(door)
	return door


func _assert_room_presentation(interior: Node2D) -> void:
	var surround := interior.find_child("Surround", true, false) as CanvasLayer
	assert_object(surround).override_failure_message("Missing Surround: %s" % interior.name).is_not_null()
	if surround != null:
		assert_int(surround.layer).is_equal(-1)
		var rect := surround.get_node_or_null("ColorRect") as ColorRect
		assert_object(rect).is_not_null()
		if rect != null:
			assert_object(rect.color).is_equal(DS.VOID_0)
			assert_int(rect.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
			assert_vector(rect.position).is_equal(Vector2.ZERO)
			assert_vector(rect.size).is_equal(interior.get_viewport_rect().size)
	var floor := interior.find_child("Floor", true, false) as Polygon2D
	assert_object(floor).is_not_null()
	var floor_bounds := _polygon_bounds(floor.polygon)
	assert_float(floor_bounds.size.x).is_greater_equal(1920.0)
	assert_float(floor_bounds.size.y).is_greater_equal(1280.0)
	var player := interior.find_child("Player", true, false) as Player
	var camera := player.get_node("Camera2D") as Camera2D
	# At the shipping viewport the visible world must fit inside room limits.
	var visible_world := Vector2(1920, 1080) / camera.zoom
	assert_float(float(camera.limit_right - camera.limit_left)).is_greater_equal(visible_world.x)
	assert_float(float(camera.limit_bottom - camera.limit_top)).is_greater_equal(visible_world.y)
	for wall_name: String in ["WallTop", "WallBottom", "WallLeft", "WallRight"]:
		var wall := interior.find_child(wall_name, true, false) as Polygon2D
		# Preserve the standalone tavern's existing back-wall node path.
		if wall == null and wall_name == "WallTop":
			wall = interior.find_child("BackWall", true, false) as Polygon2D
		assert_object(wall) \
			.override_failure_message("Missing %s: %s" % [wall_name, interior.name]).is_not_null()
		if wall == null:
			continue
		var twice_area := 0.0
		for index: int in wall.polygon.size():
			twice_area += wall.polygon[index].cross(wall.polygon[(index + 1) % wall.polygon.size()])
		assert_float(absf(twice_area)).is_greater(0.0)
		assert_object(wall.texture).is_not_null()
		if wall.texture != null:
			assert_str(wall.texture.resource_path).is_equal(WALL_TEXTURE_PATH)
		var bounds := _polygon_bounds(wall.polygon)
		var thickness := bounds.size.y if wall_name in ["WallTop", "WallBottom"] else bounds.size.x
		assert_float(thickness).is_equal(96.0 if wall_name == "WallTop" else 48.0)
		assert_int(wall.z_index).is_equal(-1)
		assert_bool(wall.z_as_relative).is_true()
		assert_int(wall.z_index).is_greater(floor.z_index)
	_assert_camera_limits(interior, floor)


func _assert_camera_limits(interior: Node2D, floor: Polygon2D) -> void:
	var player := interior.find_child("Player", true, false) as Player
	var camera := player.get_node("Camera2D") as Camera2D
	var points := PackedVector2Array()
	for point: Vector2 in floor.polygon:
		points.append(floor.to_global(point))
	var room_rect := _polygon_bounds(points).grow_individual(48.0, 96.0, 48.0, 48.0)
	assert_int(camera.limit_left).is_equal(int(room_rect.position.x))
	assert_int(camera.limit_top).is_equal(int(room_rect.position.y))
	assert_int(camera.limit_right).is_equal(int(room_rect.end.x))
	assert_int(camera.limit_bottom).is_equal(int(room_rect.end.y))
	assert_object(player.camera_bounds).is_equal(Rect2i(room_rect))


func _polygon_bounds(points: PackedVector2Array) -> Rect2:
	if points.is_empty():
		return Rect2()
	var minimum := points[0]
	var maximum := points[0]
	for point: Vector2 in points:
		minimum.x = minf(minimum.x, point.x)
		minimum.y = minf(minimum.y, point.y)
		maximum.x = maxf(maximum.x, point.x)
		maximum.y = maxf(maximum.y, point.y)
	return Rect2(minimum, maximum - minimum)


func _valid_collision_shape_count(walls: Node) -> int:
	var count := 0
	for child: Node in walls.get_children():
		var shape := child as CollisionShape2D
		if shape != null and not shape.disabled and shape.shape != null:
			count += 1
	return count


func _registered_concrete_interior_paths() -> Array[String]:
	var scene_paths: Array[String] = []
	for entry: BuildingTransitionDefinition in BuildingTransitionRegistry.ENTRIES:
		var scene_path := String(entry.destination_scene)
		if scene_path == SHARED_INTERIOR_SCENE_PATH or scene_paths.has(scene_path):
			continue
		scene_paths.append(scene_path)
	return scene_paths


func _find_dressing_node(interior: Node) -> Node2D:
	var candidates := interior.find_children("*Dressing", "Node2D", true, false)
	return candidates[0] as Node2D if not candidates.is_empty() else null


func _opaque_visual_height(sprite: Sprite2D) -> float:
	if sprite.texture == null:
		return 0.0
	var image := sprite.texture.get_image()
	if image == null or image.is_empty():
		return 0.0
	return float(image.get_used_rect().size.y) * absf(sprite.global_scale.y)


func _texture_visual_height(sprite: Sprite2D) -> float:
	if sprite.texture == null:
		return 0.0
	return float(sprite.texture.get_height()) * absf(sprite.global_scale.y)


func _is_tall_architecture_sprite(sprite: Sprite2D, dressing: Node) -> bool:
	var candidate: Node = sprite
	while candidate != null and candidate != dressing:
		var candidate_name := String(candidate.name)
		for name_part: String in TALL_ARCHITECTURE_NAME_PARTS:
			if candidate_name.contains(name_part):
				return true
		candidate = candidate.get_parent()
	return false


func _has_named_ancestor(node: Node, boundary: Node, ancestor_name: String) -> bool:
	var candidate := node.get_parent()
	while candidate != null and candidate != boundary:
		if String(candidate.name) == ancestor_name:
			return true
		candidate = candidate.get_parent()
	return false


func _is_floating_all_caps_floor_label(
	label: Label,
	interior: Node,
	exit_door: BuildingDoor,
) -> bool:
	if exit_door.is_ancestor_of(label):
		return false
	var ancestor := label.get_parent()
	while ancestor != null and ancestor != interior:
		if ancestor is CanvasLayer:
			return false
		ancestor = ancestor.get_parent()
	var text := label.text.strip_edges()
	return not text.is_empty() and text == text.to_upper() and text != text.to_lower()


func _has_only_valid_direct_footprint_collisions(root: Node) -> bool:
	var has_enabled_shape := false
	for child: Node in root.get_children():
		var collision_shape := child as CollisionShape2D
		if collision_shape == null or collision_shape.disabled:
			continue
		has_enabled_shape = true
		if collision_shape.shape == null:
			return false
		var footprint_size := _collision_footprint_size(collision_shape)
		if footprint_size.x < 0.0 or footprint_size.y < 0.0:
			return false
		if footprint_size.x > MAX_SOLID_PROP_FOOTPRINT_SIZE.x:
			return false
		if footprint_size.y > MAX_SOLID_PROP_FOOTPRINT_SIZE.y:
			return false
	return has_enabled_shape


func _collision_footprint_size(collision_shape: CollisionShape2D) -> Vector2:
	var footprint_size := -Vector2.ONE
	if collision_shape.shape is RectangleShape2D:
		footprint_size = (collision_shape.shape as RectangleShape2D).size
	elif collision_shape.shape is CircleShape2D:
		var diameter := (collision_shape.shape as CircleShape2D).radius * 2.0
		footprint_size = Vector2(diameter, diameter)
	elif collision_shape.shape is CapsuleShape2D:
		var capsule := collision_shape.shape as CapsuleShape2D
		footprint_size = Vector2(capsule.radius * 2.0, capsule.height)
	var footprint_scale := Vector2(
		absf(collision_shape.global_scale.x),
		absf(collision_shape.global_scale.y),
	)
	return footprint_size * footprint_scale


func _ambient_prop_motion_count(root: Node) -> int:
	var count := 0
	for descendant: Node in root.find_children("*", "Sprite2D", true, false):
		if descendant is AmbientPropMotion:
			count += 1
	return count


func _ambient_villagers_in(root: Node) -> Array[AmbientVillager]:
	var villagers: Array[AmbientVillager] = []
	for descendant: Node in root.find_children("*", "Node2D", true, false):
		if not descendant.is_in_group("ambient_villager"):
			continue
		assert_bool(descendant is AmbientVillager) \
			.override_failure_message(
				"ambient_villager group member is not an AmbientVillager: %s" % descendant.get_path()
			) \
			.is_true()
		if descendant is AmbientVillager:
			villagers.append(descendant as AmbientVillager)
	return villagers


func _interior_walkable_bounds(interior: Node) -> Rect2:
	var walls := interior.find_child("Walls", true, false)
	if walls == null:
		return Rect2()
	var top := walls.get_node_or_null("Top") as CollisionShape2D
	var bottom := walls.get_node_or_null("Bottom") as CollisionShape2D
	var left := walls.get_node_or_null("Left") as CollisionShape2D
	var right := walls.get_node_or_null("Right") as CollisionShape2D
	if top == null or bottom == null or left == null or right == null:
		return Rect2()
	var top_shape := top.shape as RectangleShape2D
	var bottom_shape := bottom.shape as RectangleShape2D
	var left_shape := left.shape as RectangleShape2D
	var right_shape := right.shape as RectangleShape2D
	if top_shape == null or bottom_shape == null or left_shape == null or right_shape == null:
		return Rect2()
	var minimum := Vector2(
		left.global_position.x + left_shape.size.x * absf(left.global_scale.x) * 0.5,
		top.global_position.y + top_shape.size.y * absf(top.global_scale.y) * 0.5,
	)
	var maximum := Vector2(
		right.global_position.x - right_shape.size.x * absf(right.global_scale.x) * 0.5,
		bottom.global_position.y - bottom_shape.size.y * absf(bottom.global_scale.y) * 0.5,
	)
	return Rect2(minimum, maximum - minimum)


func _villager_authored_global_bounds(villager: AmbientVillager) -> Rect2:
	var parent := villager.get_parent() as Node2D
	var authored_bounds := villager.authored_world_bounds()
	if parent == null:
		return authored_bounds
	var corners: Array[Vector2] = [
		parent.to_global(authored_bounds.position),
		parent.to_global(Vector2(authored_bounds.end.x, authored_bounds.position.y)),
		parent.to_global(authored_bounds.end),
		parent.to_global(Vector2(authored_bounds.position.x, authored_bounds.end.y)),
	]
	var bounds := Rect2(corners[0], Vector2.ZERO)
	for corner: Vector2 in corners:
		bounds = bounds.expand(corner)
	return bounds


func _rect_encloses(outer: Rect2, inner: Rect2) -> bool:
	return (
		inner.position.x >= outer.position.x
		and inner.position.y >= outer.position.y
		and inner.end.x <= outer.end.x
		and inner.end.y <= outer.end.y
	)


func _spawn_marker_name(spawn_id: StringName) -> String:
	var result := "Spawn"
	for part: String in String(spawn_id).replace("-", "_").split("_", false):
		result += part.capitalize().replace(" ", "")
	return result


func _configure_test_paths(saves: Node) -> void:
	var prefix := OS.get_temp_dir().path_join(
		"soul-meter-building-save-%s" % Time.get_ticks_usec()
	)
	saves.save_path = prefix + ".save"
	saves.temp_path = prefix + ".save.tmp"
	saves.backup_path = prefix + ".save.bak"
	_test_save_paths = [saves.save_path, saves.temp_path, saves.backup_path]
	_remove_test_saves()


func _remove_test_saves() -> void:
	for path: String in _test_save_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
