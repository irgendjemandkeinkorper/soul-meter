extends GdUnitTestSuite
## FR-105a grid seam (issue #137, architecture doc §1.6, amendment §2.1/§2.3).
##
## Proves GridBattlefieldModel: owns one IsoGrid, flood-fills movement range bounded by CT
## budget, scales elevation as path weight while keeping cliffs strictly impassable, updates
## occupancy after move/death, and separates the three line_of_sight refusal reasons FR-606
## requires (blocked_by_elevation / blocked_by_occupancy / blocked_by_range — never a single
## &"no_los"). No test here authors grid content; the grids built below exist only to exercise
## the model's mechanism (amendment §8.1).

const SharedStateSnapshot := preload("res://test/helpers/shared_state_snapshot.gd")
## Leak report 2026-12-09: the shared state this suite found, put back when it ends.
var _shared_state_at_start: Dictionary = {}

## Written in square cells and square distances on a made-up board, so it pins the square grid
## (hex slice H3b; test/helpers/grid_mode.gd names the hex counterparts).
const GridMode := preload("res://test/helpers/grid_mode.gd")
var _grid_before: Variant


func before() -> void:
	_shared_state_at_start = SharedStateSnapshot.capture()
	_grid_before = GridMode.use_squares()


func after() -> void:
	GridMode.restore(_grid_before)
	SharedStateSnapshot.restore(_shared_state_at_start)


func _rules() -> CombatRules:
	var rules := CombatRules.new()
	rules.move_ct_cost = 20
	return rules


func _actor(id: String) -> BattleActor:
	var actor := BattleActor.new()
	actor.display_name = id
	actor.combat_id = StringName(id)
	actor.hp = 10
	actor.max_hp = 10
	actor.attributes = {&"edge": 4}
	return actor


## Builds a bare ground TileMapLayer in code (no scene, no authored content) so the model has
## an IsoGrid to own. width x height cells, all passable until a test marks otherwise.
func _ground(width: int, height: int) -> TileMapLayer:
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(64, 32)
	var image := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	var texture := ImageTexture.create_from_image(image)
	var source := TileSetAtlasSource.new()
	source.texture = texture
	source.texture_region_size = Vector2i(64, 32)
	source.create_tile(Vector2i(0, 0))
	tile_set.add_source(source, 0)
	# auto_free() so the fixture does not leak. TileMapLayer is a Node: without
	# this each test leaves an orphan, invisible in a single-suite run and only
	# visible as a rising orphan count across the full suite.
	var layer := auto_free(TileMapLayer.new()) as TileMapLayer
	layer.tile_set = tile_set
	for y in height:
		for x in width:
			layer.set_cell(Vector2i(x, y), 0, Vector2i(0, 0))
	return layer


func _model(width: int, height: int) -> GridBattlefieldModel:
	var model := GridBattlefieldModel.new()
	model.configure(_rules())
	model.build_grid(_ground(width, height))
	return model


func _handle(x: int, y: int, elevation: int = 0) -> StringName:
	return StringName("c:%d,%d,%d" % [x, y, elevation])


func test_initial_field_cells_survive_combat_id_assignment() -> void:
	var model := _model(8, 8)
	var ally := _actor("before")
	var enemy := _actor("hostile")
	assert_bool(model.configure_initial_cells({ally: Vector2i(3, 4), enemy: Vector2i(5, 4)}).get("allowed", false)).is_true()
	ally.combat_id = &"after"
	model.setup([ally], [enemy])
	assert_str(String(model.position_of(ally))).is_equal(String(_handle(3, 4)))
	assert_str(String(model.position_of(enemy))).is_equal(String(_handle(5, 4)))


func test_invalid_initial_cells_do_not_replace_valid_placement() -> void:
	var model := _model(8, 8)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	assert_bool(model.configure_initial_cells({ally: Vector2i(3, 4), enemy: Vector2i(5, 4)}).get("allowed", false)).is_true()
	assert_bool(model.configure_initial_cells({ally: Vector2i(3, 4), enemy: Vector2i(3, 4)}).get("allowed", false)).is_false()
	assert_bool(model.configure_initial_cells({ally: Vector2i(-1, 4)}).get("allowed", false)).is_false()
	model.set_cliff(Vector2i(6, 6))
	assert_bool(model.configure_initial_cells({ally: Vector2i(6, 6)}).get("allowed", false)).is_false()
	model.setup([ally], [enemy])
	assert_str(String(model.position_of(ally))).is_equal(String(_handle(3, 4)))
	assert_str(String(model.position_of(enemy))).is_equal(String(_handle(5, 4)))


func test_build_grid_reuses_the_field_grid_and_reads_authored_terrain() -> void:
	var scene: Node = load("res://world/test_room.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	var field: FieldMap = scene.find_child("FieldMap", true, false) as FieldMap
	var model: GridBattlefieldModel = GridBattlefieldModel.new()
	model.configure(_rules())
	model.build_grid(field.ground(), field.blocking())

	assert_object(model._grid).is_same(field.iso_grid())
	assert_bool(bool(_tile_at(model.tiles_snapshot(), Vector2i(2, 1)).get("cover", false))).is_true()
	assert_int(model.elevation_at(Vector2i(3, 1))).is_equal(1)
	# Authored Blocking cells (test_room paints its four solid props) reach the combat grid
	# through the shared IsoGrid; nothing re-derives passability for combat.
	var painted: Array[Vector2i] = field.blocking().get_used_cells()
	assert_array(painted).is_not_empty()
	for cell: Vector2i in painted:
		assert_bool(model._grid.is_point_solid(cell)).override_failure_message(str(cell)).is_true()
	assert_bool(model._grid.is_point_solid(Vector2i(30, 30))).is_false()

	scene.queue_free()
	await get_tree().process_frame


func test_release_field_grid_restores_field_passability_and_weights() -> void:
	var scene: Node = load("res://world/test_room.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	var field: FieldMap = scene.find_child("FieldMap", true, false) as FieldMap
	var grid: IsoGrid = field.iso_grid()
	var rect: Rect2i = grid.get_used_rect()
	var solid_before: Dictionary = {}
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			solid_before[cell] = grid.is_point_solid(cell)
	var weight_before: float = grid.get_point_weight_scale(Vector2i(3, 1))

	var model: GridBattlefieldModel = GridBattlefieldModel.new()
	model.configure(_rules())
	model.build_grid(field.ground(), field.blocking())
	var allies: Array[BattleActor] = [_actor("release-ally")]
	var enemies: Array[BattleActor] = [_actor("release-enemy")]
	model.setup(allies, enemies)
	assert_bool(grid.is_point_solid(rect.position)).is_true()
	assert_float(grid.get_point_weight_scale(Vector2i(3, 1))).is_greater(weight_before)

	model.release_field_grid()

	var mismatches: int = 0
	for cell: Vector2i in solid_before.keys():
		if grid.is_point_solid(cell) != bool(solid_before[cell]):
			mismatches += 1
	assert_int(mismatches).is_equal(0)
	assert_float(grid.get_point_weight_scale(Vector2i(3, 1))).is_equal(weight_before)

	scene.queue_free()
	await get_tree().process_frame


# ---- opaque handles, capabilities, describe_position ----


func test_capabilities_report_full_spatial_support() -> void:
	var caps := _model(4, 4).capabilities()
	assert_bool(caps.get("cells", false)).is_true()
	assert_bool(caps.get("elevation", false)).is_true()
	assert_bool(caps.get("facing", false)).is_true()
	assert_bool(caps.get("occupancy", false)).is_true()
	assert_bool(caps.get("line_of_sight", false)).is_true()
	assert_bool(caps.get("path_cost", false)).is_true()


func test_describe_position_reports_cell_and_elevation() -> void:
	var model := _model(4, 4)
	model.set_elevation(Vector2i(2, 1), 3)
	var described := model.describe_position(_handle(2, 1, 3))
	assert_str(String(described.get("kind", &""))).is_equal("cell")
	assert_vector(described.get("cell", Vector2i(-9, -9))).is_equal(Vector2i(2, 1))
	assert_int(described.get("elevation", -1)).is_equal(3)


func test_describe_position_rejects_malformed_handle() -> void:
	assert_dict(_model(4, 4).describe_position(&"front")).is_empty()


# ---- composition parity with the zone model's contract ----


func test_setup_places_allies_and_enemies_on_opposite_columns() -> void:
	var model := _model(5, 3)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)

	assert_bool(model.has_combatant(ally)).is_true()
	assert_str(String(model.side_of(ally))).is_equal("ally")
	assert_str(String(model.side_of(enemy))).is_equal("enemy")
	assert_object(model.occupant_of(model.position_of(ally))).is_same(ally)
	assert_object(model.occupant_of(model.position_of(enemy))).is_same(enemy)
	assert_object(model.occupant_of(model.position_of(ally))).is_not_same(enemy)


func test_remove_combatant_frees_occupancy() -> void:
	var model := _model(4, 4)
	var ally := _actor("ally")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = []
	model.setup(allies, enemies)
	var position := model.position_of(ally)

	var result := model.remove_combatant(ally)

	assert_bool(result.get("allowed", false)).is_true()
	assert_bool(model.has_combatant(ally)).is_false()
	assert_object(model.occupant_of(position)).is_null()


func test_transfer_combatant_changes_side_not_position() -> void:
	var model := _model(4, 4)
	var ally := _actor("ally")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = []
	model.setup(allies, enemies)
	var before := model.position_of(ally)

	var result := model.transfer_combatant(ally, GridBattlefieldModel.ENEMY)

	assert_bool(result.get("allowed", false)).is_true()
	assert_str(String(model.side_of(ally))).is_equal("enemy")
	assert_str(String(model.position_of(ally))).is_equal(String(before))


func test_target_query_self_profile_only_allows_self() -> void:
	var model := _model(4, 4)
	var ally := _actor("ally")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = []
	model.setup(allies, enemies)

	assert_bool(model.target_query(ally, ally, &"self").get("allowed", false)).is_true()


func test_target_query_melee_requires_adjacency() -> void:
	var model := _model(6, 1)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)  # ally at (0,0), enemy at (5,0): far apart

	var result := model.target_query(ally, enemy, &"melee")

	assert_bool(result.get("allowed", true)).is_false()
	assert_str(String(result.get("blocked_by", &""))).is_equal("position")

	model.move(ally, _handle(4, 0))  # now adjacent to enemy at (5,0)
	assert_bool(model.target_query(ally, enemy, &"melee").get("allowed", false)).is_true()


func test_target_query_melee_refuses_height_beyond_jump() -> void:
	var model := _model(2, 1)
	model.set_elevation(Vector2i(1, 0), 2)
	var ally := _actor("ally")
	ally.attributes[&"jump"] = 1
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)

	var result := model.target_query(ally, enemy, &"melee")

	assert_bool(result.get("allowed", true)).is_false()
	assert_str(String(result.get("blocked_by", &""))).is_equal("blocked_by_elevation")


## Owner item 57, 2026-12-11: with no authored jump a fighter strikes across one height
## step, and not two.
func test_target_query_melee_crosses_one_step_by_default() -> void:
	var model := _model(2, 1)
	model.set_elevation(Vector2i(1, 0), 1)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)

	assert_int(ally.jump()).is_equal(BattleActor.DEFAULT_JUMP)
	assert_bool(model.target_query(ally, enemy, &"melee").get("allowed", false)).is_true()

	model.set_elevation(Vector2i(1, 0), 2)
	assert_str(String(model.target_query(ally, enemy, &"melee").get("blocked_by", &""))).is_equal(
		"blocked_by_elevation"
	)


func test_an_authored_jump_overrides_the_default() -> void:
	var grounded := _actor("grounded")
	grounded.attributes[&"jump"] = 0
	var vaulter := _actor("vaulter")
	vaulter.attributes["jump"] = 3

	assert_int(grounded.jump()).is_equal(0)
	assert_int(vaulter.jump()).is_equal(3)


func test_target_query_ranged_ignores_distance() -> void:
	var model := _model(6, 1)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)

	assert_bool(model.target_query(ally, enemy, &"ranged").get("allowed", false)).is_true()


func test_target_query_ranged_requires_line_of_sight_clearance() -> void:
	var model := _model(5, 1)
	model.set_elevation(Vector2i(2, 0), 10)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)

	var result := model.target_query(ally, enemy, &"ranged")

	assert_bool(result.get("allowed", true)).is_false()
	assert_str(String(result.get("blocked_by", &""))).is_equal("blocked_by_elevation")


# ---- movement range: flood fill bounded by CT budget ----


func test_reachable_positions_excludes_cells_beyond_budget() -> void:
	var model := _model(10, 1)
	var ally := _actor("ally")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = []
	model.setup(allies, enemies)  # ally at (0,0)

	var reachable := model.reachable_positions(ally, 20)  # exactly one 20-CT step

	assert_array(reachable).contains(_handle(1, 0))
	assert_bool(reachable.has(_handle(2, 0))).is_false()


func test_reachable_positions_grows_with_larger_budget() -> void:
	var model := _model(10, 1)
	var ally := _actor("ally")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = []
	model.setup(allies, enemies)

	var small := model.reachable_positions(ally, 20)
	var large := model.reachable_positions(ally, 60)

	assert_int(large.size()).is_greater(small.size())
	assert_bool(large.has(_handle(3, 0))).is_true()


# ---- elevation scales cost; cliffs are impassable, not merely expensive ----


func test_elevation_increases_path_ct_cost() -> void:
	var flat_model := _model(3, 1)
	var flat_ally := _actor("ally")
	var flat_allies: Array[BattleActor] = [flat_ally]
	var no_enemies: Array[BattleActor] = []
	flat_model.setup(flat_allies, no_enemies)
	var flat_cost := int(flat_model.path_query(flat_ally, _handle(1, 0)).get("ct_cost", 0))

	var hill_model := _model(3, 1)
	hill_model.set_elevation(Vector2i(1, 0), 4)
	var hill_ally := _actor("ally")
	var hill_allies: Array[BattleActor] = [hill_ally]
	hill_model.setup(hill_allies, no_enemies)
	var hill_query := hill_model.path_query(hill_ally, _handle(1, 0, 4))
	var hill_cost := int(hill_query.get("ct_cost", 0))

	assert_bool(hill_query.get("allowed", false)).is_true()
	assert_int(hill_cost).is_greater(flat_cost)


func test_cliff_is_impassable_not_merely_expensive() -> void:
	var model := _model(3, 1)
	model.set_cliff(Vector2i(1, 0), true)
	var ally := _actor("ally")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = []
	model.setup(allies, enemies)

	var query := model.path_query(ally, _handle(1, 0))
	assert_bool(query.get("allowed", true)).is_false()

	# Even a lavish budget must not reach a cliff cell, and must not reach past it either
	# (the model can only route around, and there is no way around on a 1-row strip).
	var reachable := model.reachable_positions(ally, 1000)
	assert_bool(reachable.has(_handle(1, 0))).is_false()
	assert_bool(reachable.has(_handle(2, 0))).is_false()


# ---- occupancy updates after each move and each death ----


func test_occupancy_updates_after_move() -> void:
	var model := _model(4, 1)
	var ally := _actor("ally")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = []
	model.setup(allies, enemies)
	var origin := model.position_of(ally)

	var result := model.move(ally, _handle(1, 0))

	assert_bool(result.get("allowed", false)).is_true()
	assert_object(model.occupant_of(origin)).is_null()
	assert_object(model.occupant_of(_handle(1, 0))).is_same(ally)


func test_occupancy_frees_after_death_via_remove_combatant() -> void:
	var model := _model(4, 1)
	var ally := _actor("ally")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = []
	model.setup(allies, enemies)
	var position := model.position_of(ally)
	ally.hp = 0  # dies

	model.remove_combatant(ally)

	assert_object(model.occupant_of(position)).is_null()
	# The vacated cell is passable again for a fresh occupant.
	var other := _actor("other")
	var only_other: Array[BattleActor] = [other]
	var no_enemies: Array[BattleActor] = []
	model.setup(only_other, no_enemies)
	assert_bool(model.has_combatant(other)).is_true()


# ---- line of sight: three distinct refusal reasons, never a bare "no_los" ----


func test_line_of_sight_blocked_by_range() -> void:
	var model := _model(40, 1)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)  # far corners of a wide strip

	var result := model.line_of_sight(ally, enemy)

	assert_bool(result.get("allowed", true)).is_false()
	assert_str(String(result.get("blocked_by", &""))).is_equal("blocked_by_range")


func test_line_of_sight_blocked_by_elevation() -> void:
	var model := _model(5, 1)
	model.set_elevation(Vector2i(2, 0), 10)  # a ridge between actor and target
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)  # ally (0,0), enemy (4,0), ridge at (2,0)

	var result := model.line_of_sight(ally, enemy)

	assert_bool(result.get("allowed", true)).is_false()
	assert_str(String(result.get("blocked_by", &""))).is_equal("blocked_by_elevation")


func test_line_of_sight_blocked_by_occupancy_at_equal_height() -> void:
	var model := _model(5, 2)  # two rows so ally and bystander get distinct starting cells
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var bystander := _actor("bystander")
	var allies: Array[BattleActor] = [ally, bystander]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)  # ally (0,0), bystander (0,1)... reposition bystander onto the line
	model.move(bystander, _handle(2, 0))  # now stands between ally (0,0) and enemy (4,0)

	var result := model.line_of_sight(ally, enemy)

	assert_bool(result.get("allowed", true)).is_false()
	assert_str(String(result.get("blocked_by", &""))).is_equal("blocked_by_occupancy")


func test_line_of_sight_from_high_ground_sees_over_low_cover() -> void:
	var model := _model(5, 2)  # two rows so ally and bystander get distinct starting cells
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var bystander := _actor("bystander")
	var allies: Array[BattleActor] = [ally, bystander]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)
	model.set_elevation(Vector2i(0, 0), 5)  # ally's own cell is high ground
	model.move(bystander, _handle(2, 0))  # low cover between ally and enemy, elevation 0

	var result := model.line_of_sight(ally, enemy)

	assert_bool(result.get("allowed", false)).is_true()


func test_line_of_sight_allowed_on_open_flat_ground() -> void:
	var model := _model(4, 1)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)

	assert_bool(model.line_of_sight(ally, enemy).get("allowed", false)).is_true()


# ---- authored terrain cover ----


func test_cover_bonus_applies_when_target_hugs_cover_toward_the_shooter() -> void:
	# ally deploys at (0,0), enemy at (4,0); cover at (3,0) stands between them,
	# adjacent to the enemy — the enemy is hugging cover against the shot.
	var model := _model(5, 2)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)
	model.set_cover(Vector2i(3, 0), true)

	assert_int(model.cover_bonus(ally, enemy)).is_equal(_rules().cover_defense_bonus)
	var covered_tile: Dictionary = model.tiles_snapshot()[3]
	assert_bool(bool(covered_tile.get("cover", false))).is_true()


func test_cover_beside_the_attacker_grants_the_defender_nothing() -> void:
	# Directional rule: a crate next to the SHOOTER is not the target's cover,
	# and neither is cover behind the target (farther from the attacker).
	var model := _model(5, 2)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)
	model.set_cover(Vector2i(1, 0), true)
	assert_int(model.cover_bonus(ally, enemy)).is_equal(0)
	# Behind the target relative to the shot — also nothing (5x2 grid has no
	# x=5, so use the diagonal behind-cell at (4,1)? no: equal distance. Use
	# the attacker-side check from the ENEMY's perspective instead: the same
	# crate at (1,0) IS the ally's cover against the enemy's shot.
	assert_int(model.cover_bonus(enemy, ally)).is_equal(_rules().cover_defense_bonus)


func test_cover_bonus_is_zero_when_shot_line_has_no_cover() -> void:
	var model := _model(5, 2)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)

	assert_int(model.cover_bonus(ally, enemy)).is_equal(0)


# ---- elevation_delta, facing ----


func test_elevation_delta_is_target_minus_actor() -> void:
	var model := _model(3, 1)
	model.set_elevation(Vector2i(1, 0), 6)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)
	model.move(enemy, _handle(1, 0, 6))

	assert_int(model.elevation_delta(ally, enemy)).is_equal(6)
	assert_int(model.elevation_delta(enemy, ally)).is_equal(-6)


func test_set_facing_rejects_unknown_direction() -> void:
	var model := _model(3, 1)
	var ally := _actor("ally")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = []
	model.setup(allies, enemies)

	var result := model.set_facing(ally, &"up")

	assert_bool(result.get("allowed", true)).is_false()
	assert_str(String(result.get("blocked_by", &""))).is_equal("facing")


func test_set_facing_accepts_a_valid_direction() -> void:
	var model := _model(3, 1)
	var ally := _actor("ally")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = []
	model.setup(allies, enemies)

	var result := model.set_facing(ally, &"n")

	assert_bool(result.get("allowed", false)).is_true()
	assert_str(String(model.facing_of(ally))).is_equal("n")


func test_flank_bonus_applies_from_back_and_side_but_not_front() -> void:
	var model := _model(5, 1)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)  # ally is west of enemy

	model.set_facing(enemy, &"e")
	assert_int(model.flank_bonus(ally, enemy)).is_equal(_rules().flank_power_bonus)
	model.set_facing(enemy, &"n")
	assert_int(model.flank_bonus(ally, enemy)).is_equal(_rules().flank_power_bonus)
	model.set_facing(enemy, &"w")
	assert_int(model.flank_bonus(ally, enemy)).is_equal(0)


# ---- determinism: no RNG, equal-cost paths resolve the same way every time ----


func test_path_query_is_deterministic_across_repeated_calls() -> void:
	var model := _model(6, 6)
	var ally := _actor("ally")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = []
	model.setup(allies, enemies)

	var first := model.path_query(ally, _handle(4, 4))
	var second := model.path_query(ally, _handle(4, 4))

	assert_array(first.get("path", [])).is_equal(second.get("path", []))
	assert_int(first.get("ct_cost", -1)).is_equal(second.get("ct_cost", -2))


func test_reachable_positions_is_deterministic_across_repeated_calls() -> void:
	var model := _model(6, 6)
	var ally := _actor("ally")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = []
	model.setup(allies, enemies)

	var first := model.reachable_positions(ally, 60)
	var second := model.reachable_positions(ally, 60)

	assert_array(first).is_equal(second)


## #282: `reachable_positions()` stops each path search at the CT budget. The cap is only an
## optimisation, so the answer must equal the brute-force one built from the uncapped public
## `path_query()`: every cell whose deterministic path costs the budget or less. The field mixes
## the cases the cap has to get right: elevation (step weight above 1), a cliff-walled pocket
## no path enters, and a ring of enemies with one gap, which is what a crowded session looks
## like from inside the crowd.
func test_capped_reachable_positions_match_the_uncapped_brute_force() -> void:
	var model := _model(14, 14)
	model.set_elevation(Vector2i(7, 4), 2)
	model.set_elevation(Vector2i(8, 4), 3)
	model.set_elevation(Vector2i(4, 8), 1)
	for cell: Vector2i in [
		Vector2i(1, 10), Vector2i(2, 10), Vector2i(3, 10), Vector2i(3, 11),
		Vector2i(3, 12), Vector2i(2, 12), Vector2i(1, 12), Vector2i(1, 11),
	]:
		model.set_cliff(cell, true)
	var ally := _actor("ally")
	var enemies: Array[BattleActor] = []
	var cells: Dictionary = {ally: Vector2i(6, 6)}
	for offset: Vector2i in [
		Vector2i(-2, -2), Vector2i(-1, -2), Vector2i(0, -2), Vector2i(1, -2), Vector2i(2, -2),
		Vector2i(2, -1), Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2), Vector2i(1, 2),
		Vector2i(-1, 2), Vector2i(-2, 2), Vector2i(-2, 1), Vector2i(-2, 0), Vector2i(-2, -1),
	]:
		var enemy := _actor("ring-%d-%d" % [offset.x, offset.y])
		enemies.append(enemy)
		cells[enemy] = Vector2i(6, 6) + offset
	assert_bool(model.configure_initial_cells(cells).get("allowed", false)).is_true()
	var allies: Array[BattleActor] = [ally]
	model.setup(allies, enemies)

	for budget: int in [20, 40, 60, 100, 200]:
		var expected: Array[String] = []
		for y in 14:
			for x in 14:
				var handle := model._handle_for_cell(Vector2i(x, y))
				var query := model.path_query(ally, handle)
				if bool(query.get("allowed", false)) and int(query.get("ct_cost", 0)) <= budget:
					expected.append(String(handle))
		expected.sort()
		var actual: Array[String] = []
		for handle: StringName in model.reachable_positions(ally, budget):
			actual.append(String(handle))
		assert_array(actual).override_failure_message(
			"budget %d: the capped search must agree with the uncapped one" % budget
		).is_equal(expected)
	# The enclosed pocket is never reachable, whatever the budget.
	assert_bool(model.reachable_positions(ally, 1000).has(model._handle_for_cell(Vector2i(2, 11)))) \
		.is_false()
	# #282: reachable_positions() reads every cell's path from one walk run to exhaustion. Each
	# must be exactly the path a per-cell search stopping at that cell returns.
	var origin := Vector2i(6, 6)
	var origin_was_solid: bool = model._grid.is_point_solid(origin)
	model._grid.set_point_solid(origin, false)
	var tree: Dictionary = model._settled_paths(origin, INF)
	for y in 14:
		for x in 14:
			var cell := Vector2i(x, y)
			if cell == origin:
				continue
			assert_array(Array(model._settled_path(tree, origin, cell))).override_failure_message(
				"path to %s differs between the shared walk and a per-cell walk" % cell
			).is_equal(Array(model._deterministic_path(origin, cell)))
	model._grid.set_point_solid(origin, origin_was_solid)


func _tile_at(tiles: Array[Dictionary], cell: Vector2i) -> Dictionary:
	for tile: Dictionary in tiles:
		if int(tile.get("x", -1)) == cell.x and int(tile.get("y", -1)) == cell.y:
			return tile
	return {}


# ---- admission (same-map combat D5) ----


func test_admit_combatant_seats_a_newcomer_on_its_authored_cell() -> void:
	var model := _model(6, 4)
	var ally := _actor("ally")
	var mob := _actor("mob")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = []
	model.setup(allies, enemies)

	var seated: Dictionary = model.admit_combatant(mob, _handle(4, 2), &"enemy")
	assert_bool(seated.get("allowed", false)).is_true()
	assert_bool(model.has_combatant(mob)).is_true()
	assert_str(String(model.side_of(mob))).is_equal("enemy")
	assert_str(String(model.position_of(mob))).is_equal(String(_handle(4, 2)))
	assert_object(model.occupant_of(_handle(4, 2))).is_equal(mob)
	assert_array(model.combatants_on_side(&"enemy")).contains([mob])
	# The combatant already on the field keeps the cell setup() gave it.
	assert_str(String(model.position_of(ally))).is_equal(String(_handle(0, 0)))


func test_admit_combatant_refuses_an_unusable_cell_instead_of_clamping() -> void:
	# _place() clamps silently because setup() only ever hands it positions it computed itself.
	# An admitted hostile stands where the scene authored it or the admission fails loudly.
	var model := _model(6, 4)
	var ally := _actor("ally")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = []
	model.setup(allies, enemies)

	var outside: Dictionary = model.admit_combatant(_actor("far"), _handle(99, 99), &"enemy")
	assert_bool(outside.get("allowed", true)).is_false()
	assert_str(String(outside["nearest_unblock"].get("type", ""))).is_equal("cell_in_bounds")

	var onto_ally: Dictionary = model.admit_combatant(_actor("crowd"), _handle(0, 0), &"enemy")
	assert_bool(onto_ally.get("allowed", true)).is_false()
	assert_str(String(onto_ally["nearest_unblock"].get("type", ""))).is_equal("cell_free")

	model.set_cliff(Vector2i(3, 3))
	var onto_cliff: Dictionary = model.admit_combatant(_actor("climber"), _handle(3, 3), &"enemy")
	assert_bool(onto_cliff.get("allowed", true)).is_false()
	assert_str(String(onto_cliff["nearest_unblock"].get("type", ""))).is_equal("cell_passable")

	var mob := _actor("mob")
	model.admit_combatant(mob, _handle(4, 2), &"enemy")
	var twice: Dictionary = model.admit_combatant(mob, _handle(4, 1), &"enemy")
	assert_bool(twice.get("allowed", true)).is_false()
	assert_str(String(twice.get("blocked_by", ""))).is_equal("composition")


func test_a_released_combatant_frees_its_cell_for_the_next_admission() -> void:
	var model := _model(6, 4)
	var ally := _actor("ally")
	var mob := _actor("mob")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = []
	model.setup(allies, enemies)
	model.admit_combatant(mob, _handle(4, 2), &"enemy")

	assert_bool(model.remove_combatant(mob).get("allowed", false)).is_true()
	assert_bool(model.has_combatant(mob)).is_false()
	assert_object(model.occupant_of(_handle(4, 2))).is_null()
	assert_array(model.combatants_on_side(&"enemy")).is_empty()
	var successor := _actor("successor")
	assert_bool(
		model.admit_combatant(successor, _handle(4, 2), &"enemy").get("allowed", false)
	).is_true()


func test_line_of_fire_blocked_by_authored_obstacle_with_its_own_reason() -> void:
	var model := _model(5, 2)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)
	model.set_obstacle(Vector2i(2, 0), true)

	var result := model.line_of_sight(ally, enemy)

	assert_bool(result.get("allowed", true)).is_false()
	assert_str(String(result.get("blocked_by", ""))).is_equal("blocked_by_obstacle")
	assert_that(result["nearest_unblock"]["cell"]).is_equal(Vector2i(2, 0))
	model.set_obstacle(Vector2i(2, 0), false)
	assert_bool(model.line_of_sight(ally, enemy).get("allowed", false)).is_true()


func test_location_cover_follows_the_directional_rule_and_high_ground_sees_over_it() -> void:
	var model := _model(5, 2)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)
	assert_bool(model.location_cover(ally, enemy)["covered"]).is_false()

	model.set_cover(Vector2i(3, 0), true)  # the enemy hugs cover toward the shooter
	var covered := model.location_cover(ally, enemy)
	assert_bool(covered["covered"]).is_true()
	assert_that(covered["cell"]).is_equal(Vector2i(3, 0))
	# Line of sight itself stays open: cover is partial exposure, never a blocked shot.
	assert_bool(model.line_of_sight(ally, enemy).get("allowed", false)).is_true()

	model.set_elevation(Vector2i(0, 0), 3)  # the shooter stands above the wall
	var seen_over := model.location_cover(ally, enemy)
	assert_bool(seen_over["covered"]).is_false()
	assert_bool(seen_over["seen_over"]).is_true()

	model.set_elevation(Vector2i(0, 0), 0)
	model.set_cover(Vector2i(3, 0), false)
	model.set_cover(Vector2i(1, 0), true)  # cover beside the attacker hides nothing
	assert_bool(model.location_cover(ally, enemy)["covered"]).is_false()


func test_visibility_composes_the_worst_cell_and_rejects_unknown_levels() -> void:
	var model := _model(5, 2)
	var ally := _actor("ally")
	var enemy := _actor("enemy")
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)
	assert_str(String(model.visibility_between(ally, enemy)["level"])).is_equal("clear")
	assert_bool(model.set_visibility(Vector2i(4, 0), &"foggy")["allowed"]).is_false()

	assert_bool(model.set_visibility(Vector2i(4, 0), &"dim")["allowed"]).is_true()
	var dim := model.visibility_between(ally, enemy)
	assert_str(String(dim["level"])).is_equal("dim")
	assert_int((dim["causes"] as Array).size()).is_equal(1)

	# Two overlapping causes compose as the worst level, never as a sum.
	assert_bool(model.set_visibility(Vector2i(0, 0), &"obscured")["allowed"]).is_true()
	var composed := model.visibility_between(ally, enemy)
	assert_str(String(composed["level"])).is_equal("obscured")
	assert_int((composed["causes"] as Array).size()).is_equal(2)
	# Cover, elevation and a cell between the two never enter the visibility result.
	model.set_cover(Vector2i(3, 0), true)
	model.set_elevation(Vector2i(2, 0), 2)
	model.set_visibility(Vector2i(2, 0), &"obscured")
	assert_int((model.visibility_between(ally, enemy)["causes"] as Array).size()).is_equal(2)
	assert_str(str(model.tiles_snapshot()[4]["visibility"])).is_equal("dim")

	assert_bool(model.set_visibility(Vector2i(4, 0), &"clear")["allowed"]).is_true()
	assert_bool(model.set_visibility(Vector2i(0, 0), &"clear")["allowed"]).is_true()
	assert_str(String(model.visibility_between(ally, enemy)["level"])).is_equal("clear")


## #282: while a path memo is open, every uncapped query from the actor's cell reads one shared
## search. Each answer (refusals included) must be exactly the per-destination search's.
func test_path_memo_answers_exactly_what_per_destination_searches_do() -> void:
	var model := _model(14, 14)
	model.set_elevation(Vector2i(7, 4), 2)
	model.set_elevation(Vector2i(8, 4), 3)
	for cell: Vector2i in [Vector2i(1, 10), Vector2i(2, 10), Vector2i(3, 10), Vector2i(3, 11), Vector2i(3, 12), Vector2i(2, 12), Vector2i(1, 12), Vector2i(1, 11)]:
		model.set_cliff(cell, true)
	var ally := _actor("ally")
	var other := _actor("other")
	var enemy := _actor("enemy")
	assert_bool(model.configure_initial_cells({ally: Vector2i(6, 6), other: Vector2i(9, 9), enemy: Vector2i(7, 6)}).get("allowed", false)).is_true()
	var allies: Array[BattleActor] = [ally, other]
	var enemies: Array[BattleActor] = [enemy]
	model.setup(allies, enemies)
	var expected: Dictionary = {}
	for y in 14:
		for x in 14:
			var handle := model._handle_for_cell(Vector2i(x, y))
			expected[handle] = [model.path_query(ally, handle), model.path_query(other, handle)]
	# A budget that settles only part of the grid: cells past it must still get the full answer.
	model.begin_path_memo(ally, 40)
	assert_bool(model._path_memo.is_empty()).is_false()
	assert_int((model._path_memo["tree"]["settled"] as Dictionary).size()).is_less(14 * 14)
	for handle: StringName in expected:
		assert_dict(model.path_query(ally, handle)).override_failure_message(String(handle)).is_equal(expected[handle][0])
		# Another actor's queries never read the memo.
		assert_dict(model.path_query(other, handle)).override_failure_message(String(handle)).is_equal(expected[handle][1])
	model.end_path_memo()
	assert_bool(model._path_memo.is_empty()).is_true()
