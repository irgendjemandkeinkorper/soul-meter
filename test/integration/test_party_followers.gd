extends GdUnitTestSuite
## Party followers are presentation-only actors driven by the player's cell
## history. These tests load the real field scenes and step real physics frames.

var _original_party: Array[PartyMember] = []


const GridMode := preload("res://test/helpers/grid_mode.gd")
var _grid_before: Variant = null


func before_test() -> void:
	_original_party = GameState.party.duplicate()


func after_test() -> void:
	GameState.set_party(_original_party)
	get_tree().paused = false
	if _grid_before != null:
		GridMode.restore(_grid_before)
		_grid_before = null


func test_field_scene_spawns_followers_and_tracks_successively_older_cells() -> void:
	# Square cell trail; hexes: test_hex_walking's followers test (hex slice H3b).
	_grid_before = GridMode.use_squares()
	_set_companion_count(2)
	var runner := scene_runner("res://world/test_room.tscn")
	await runner.simulate_frames(2)
	var manager := runner.find_child("PartyFollowers", true, false) as PartyFollowers
	var player := runner.find_child("Player", true, false) as Node2D
	var ground := runner.find_child("IsometricGround", true, false) as TileMapLayer

	assert_object(manager).is_not_null()
	assert_object(ground).is_not_null()
	assert_int(manager.follower_count()).is_equal(2)
	assert_str(manager.followers()[0].party_member.id).is_equal("serai-lun")
	assert_str(manager.followers()[1].party_member.id).is_equal("old-grumbrand")
	var follower_node: Node = manager.followers()[0]
	assert_bool(follower_node is CollisionObject2D).is_false()
	assert_object(follower_node.find_child("CollisionShape2D", true, false)).is_null()

	var start_cell: Vector2i = ground.local_to_map(ground.to_local(player.global_position))
	var start_center: Vector2 = ground.to_global(ground.map_to_local(start_cell))
	# A short history is deterministic: every companion waits at the oldest
	# known cell until enough player cells have been visited. While that cell is
	# the hero's own, a companion stands on the hero, so the hero draws on top
	# (owner item 71).
	assert_vector(manager.trail_target_for(0)).is_equal(player.global_position)
	assert_vector(manager.trail_target_for(1)).is_equal(player.global_position)
	assert_bool(start_center.distance_to(player.global_position) < 64.0).is_true()

	var visited_cells: Array[Vector2i] = [start_cell]
	runner.simulate_action_press("move_right")
	for _frame in 60:
		await get_tree().physics_frame
		var observed_cell: Vector2i = ground.local_to_map(ground.to_local(player.global_position))
		if observed_cell != visited_cells.back():
			visited_cells.append(observed_cell)
	runner.simulate_action_release("move_right")
	# Releasing the key finishes the current player step. Keep observing until
	# that cell is committed before deriving the follower targets.
	for _frame in 30:
		await get_tree().physics_frame
		var observed_cell: Vector2i = ground.local_to_map(ground.to_local(player.global_position))
		if observed_cell != visited_cells.back():
			visited_cells.append(observed_cell)
	assert_int(visited_cells.size()).is_greater_equal(3)

	# Each target is a whole, successively older cell. No target may be an
	# interpolated point between the two legs of the route.
	var first_target: Vector2 = ground.to_global(
		ground.map_to_local(visited_cells[visited_cells.size() - 2])
	)
	var second_target: Vector2 = ground.to_global(
		ground.map_to_local(visited_cells[visited_cells.size() - 3])
	)
	assert_vector(manager.trail_target_for(0)).is_equal(first_target)
	assert_vector(manager.trail_target_for(1)).is_equal(second_target)

	await _wait_physics_frames(30)
	assert_vector(manager.followers()[0].global_position).is_equal(first_target)
	assert_vector(manager.followers()[1].global_position).is_equal(second_target)


## Owner item 71 (2026-12-11): companions sort by depth with the map, and a companion stacked on
## the hero is drawn under the hero. Equal depth draws in tree order, so the followers' node is a
## y-sorted Node2D that stands before the player.
func test_a_stacked_party_draws_the_hero_on_top() -> void:
	_grid_before = GridMode.use_squares()
	_set_companion_count(2)
	var runner := scene_runner("res://world/test_room.tscn")
	await runner.simulate_frames(3)
	var manager := runner.find_child("PartyFollowers", true, false) as PartyFollowers
	var player := runner.find_child("Player", true, false) as Node2D
	assert_bool(manager.y_sort_enabled).is_true()
	assert_bool((manager.get_parent() as Node2D).y_sort_enabled).is_true()
	assert_object(manager.get_parent()).is_same(player.get_parent())
	assert_int(manager.get_index()).is_less(player.get_index())
	for follower: PartyFollower in manager.followers():
		assert_vector(follower.global_position).is_equal(player.global_position)


func test_party_changed_adds_and_removes_followers_without_reloading() -> void:
	_set_companion_count(1)
	var runner := scene_runner("res://world/test_room.tscn")
	await runner.simulate_frames(2)
	var manager := runner.find_child("PartyFollowers", true, false) as PartyFollowers
	assert_int(manager.follower_count()).is_equal(1)

	var candidates: Array[PartyMember] = GameState.recruitable_candidates()
	GameState.set_party([_lead(), candidates[0], candidates[1]])
	await runner.simulate_frames(2)
	assert_int(manager.follower_count()).is_equal(2)

	GameState.set_party([_lead(), candidates[1]])
	await runner.simulate_frames(2)
	assert_int(manager.follower_count()).is_equal(1)
	assert_str(manager.followers()[0].party_member.id).is_equal("old-grumbrand")

	# Replacing party data for the same identity keeps the field actor but
	# refreshes the identity without substituting a portrait bust for a walking sprite.
	var retained_follower := manager.followers()[0]
	var replacement := PartyMember.new()
	replacement.id = candidates[1].id
	replacement.display_name = candidates[1].display_name
	var replacement_portrait := load("res://assets/generated/portraits/player/likeness_01.png") as Texture2D
	replacement.portrait = replacement_portrait
	GameState.set_party([_lead(), replacement])
	await runner.simulate_frames(2)
	assert_bool(manager.followers()[0] == retained_follower).is_true()
	assert_bool(manager.followers()[0].party_member == replacement).is_true()
	var sprite := manager.followers()[0].get_node("Visual/Sprite2D") as Sprite2D
	assert_str(sprite.texture.resource_path).is_equal(UnitArt.texture_path("crowd-acolyte-a"))
	assert_bool(replacement.portrait == replacement_portrait).is_true()


func test_sway_is_tunable_and_phase_offset_per_follower() -> void:
	_set_companion_count(2)
	var runner := scene_runner("res://world/test_room.tscn")
	await runner.simulate_frames(2)
	var manager := runner.find_child("PartyFollowers", true, false) as PartyFollowers
	var first := manager.followers()[0]
	var second := manager.followers()[1]

	assert_float(first.sway_amplitude).is_equal(1.5)
	assert_float(first.sway_period).is_equal(1.25)
	assert_float(first.sway_rotation_degrees).is_equal(0.75)
	assert_float(first.sway_phase).is_not_equal(second.sway_phase)
	var first_sprite := first.get_node("Visual/Sprite2D") as Sprite2D
	first.follow_trail(first.global_position + Vector2.LEFT * 10.0, 1.0)
	assert_float(first.facing_direction.x).is_less(0.0)
	assert_bool(first_sprite.flip_h).is_true()
	first.follow_trail(first.global_position + Vector2.RIGHT * 10.0, 1.0)
	assert_float(first.facing_direction.x).is_greater(0.0)
	assert_bool(first_sprite.flip_h).is_false()
	await runner.simulate_frames(1)
	var first_visual := first.get_node("Visual") as Node2D
	var second_visual := second.get_node("Visual") as Node2D
	assert_float(first_visual.position.y).is_not_equal(second_visual.position.y)


func test_starting_town_wires_the_same_party_followers() -> void:
	_set_companion_count(2)
	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(2)
	var manager := runner.find_child("PartyFollowers", true, false) as PartyFollowers
	assert_object(manager).is_not_null()
	assert_int(manager.follower_count()).is_equal(2)


func _set_companion_count(count: int) -> void:
	var members: Array[PartyMember] = [_lead()]
	var candidates: Array[PartyMember] = GameState.recruitable_candidates()
	for index in mini(count, candidates.size()):
		members.append(candidates[index])
	GameState.set_party(members)


func _lead() -> PartyMember:
	var lead: PartyMember = GameState.protagonist()
	if lead != null:
		return lead
	lead = PartyMember.new()
	lead.id = GameState.PROTAGONIST_ID
	lead.display_name = GameState.PROTAGONIST_NAME
	return lead


func _wait_physics_frames(frame_count: int) -> void:
	for _frame in frame_count:
		await get_tree().physics_frame


## The followers are the companions' bodies in a fight (architecture-same-map-combat.md). The
## main quest's road, the Wound, and every room had none, so companions fought unseen.
func test_every_kind_of_map_with_a_battlefield_gives_companions_a_body() -> void:
	_set_companion_count(2)
	for path: String in [
		"res://world/dorthkor_road.tscn", "res://world/wound_lip.tscn",
		"res://world/interiors/lower_trial_hall.tscn", "res://world/interiors/item_shop.tscn",
		"res://world/interiors/dom_tavern.tscn",
	]:
		var map: Node = (load(path) as PackedScene).instantiate()
		add_child(map)
		await get_tree().process_frame
		var field := map.find_child("FieldMap", true, false) as FieldMap
		var manager := field.party_followers()
		var bodies := manager.follower_count() if manager != null else 0
		var on_the_battle_ground: bool = manager != null and manager.get("_ground") == field.ground()
		map.queue_free()
		await get_tree().process_frame
		assert_int(bodies).override_failure_message("%s: companions have no body" % path).is_equal(2)
		assert_bool(on_the_battle_ground).override_failure_message(
			"%s: followers trail on another grid than the fight" % path
		).is_true()


func test_teleporting_the_player_resets_the_cell_trail_to_the_new_position() -> void:
	# Square cell trail; hexes: test_hex_walking's followers test (hex slice H3b).
	_grid_before = GridMode.use_squares()
	_set_companion_count(1)
	var runner := scene_runner("res://world/test_room.tscn")
	await runner.simulate_frames(3)
	var manager := runner.find_child("PartyFollowers", true, false) as PartyFollowers
	var player := runner.find_child("Player", true, false) as Node2D
	var ground := runner.find_child("IsometricGround", true, false) as TileMapLayer

	player.global_position += Vector2(500.0, 0.0)
	# PartyFollowers reacts in _physics_process; simulate_frames advances process
	# frames whose wall-clock span may contain zero 60Hz physics ticks on a fast
	# or loaded machine (CI flake on dec4dde). Await real physics frames instead.
	await _wait_physics_frames(2)

	var player_cell: Vector2i = ground.local_to_map(ground.to_local(player.global_position))
	var player_center: Vector2 = ground.to_global(ground.map_to_local(player_cell))
	# Beyond teleport_reset_distance the trail restarts at the player: the
	# follower targets the new cell immediately instead of walking the gap, and
	# while that is the hero's own cell it stands on the hero (owner item 71).
	assert_vector(manager.trail_target_for(0)).is_equal(player.global_position)
	assert_bool(player_center.distance_to(player.global_position) < 64.0).is_true()


func test_followers_without_a_navigation_grid_fall_back_to_the_player_position() -> void:
	_set_companion_count(1)
	var world: Node2D = auto_free(Node2D.new())
	var player := Node2D.new()
	player.name = "Player"
	player.global_position = Vector2(37.0, 53.0)
	world.add_child(player)
	var manager := PartyFollowers.new()
	manager.name = "PartyFollowers"
	manager.player_path = NodePath("../Player")
	world.add_child(manager)
	get_tree().root.add_child(world)
	await get_tree().physics_frame
	await get_tree().physics_frame

	player.global_position = Vector2(90.0, 53.0)
	await get_tree().physics_frame
	await get_tree().physics_frame

	# No IsometricGround exists here: the cell trail is unavailable and the
	# follower target degrades to tracking the player position directly.
	assert_int(manager.follower_count()).is_equal(1)
	assert_vector(manager.trail_target_for(0)).is_equal(player.global_position)
	world.remove_child(manager)
	manager.free()
