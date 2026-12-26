extends GdUnitTestSuite
## #606 part 1 on the grid the game plays (hexes, owner item 34): the Gnaal Breach-Hound's
## Hamstring Lunge from two hexes out lands on a hex beside its target and bites the leg, as one
## order, and the bite's odds a Sacred Clarity read shows are the ones it rolls. The square-grid
## rules are in test_enemy_road_demons.gd. Every number PROVISIONAL.

const GridMode := preload("res://test/helpers/grid_mode.gd")
const EAST := Vector2i(1, 0)

var _grid_before: Variant
var _controllers: Array[CombatController] = []


func before() -> void:
	_grid_before = GridMode.use_hexes()


func after() -> void:
	GridMode.restore(_grid_before)


func after_test() -> void:
	for controller: CombatController in _controllers:
		for actor: BattleActor in controller.allies + controller.enemies:
			if actor.class_resource != null:
				actor.class_resource.host = null
	_controllers.clear()


func test_a_hound_two_hexes_out_leaps_beside_its_target_and_bites_the_leg() -> void:
	var battle := _battle(2)
	var c: CombatController = battle["controller"]
	var hound: BattleActor = battle["hound"]
	var vex: BattleActor = battle["vex"]
	var centre: Vector2i = battle["centre"]
	assert_int(GridMetric.distance(centre, _cell_of(c, hound))).is_equal(2)
	var plan := c.plan_enemy_turn(hound)
	assert_str(str(plan["kind"])).is_equal("strike")
	assert_str(str(plan["action_id"])).is_equal("gnaal-hamstring-lunge")
	var landing := Vector2i(int(plan["leap_cell"]["x"]), int(plan["leap_cell"]["y"]))
	assert_int(GridMetric.distance(landing, centre)).is_equal(1)
	assert_int(GridMetric.distance(landing, _cell_of(c, hound))).is_equal(1)
	assert_bool(bool(c.lock_enemy_intent(hound.combat_id, vex.combat_id).get("allowed", false))).is_true()
	var shown := c.shown_intent(hound)
	assert_str(str(shown.get("move_name", ""))).is_equal("Hamstring Lunge")
	var bite := _run_until_bites(c, hound)
	assert_that(_cell_of(c, hound)).is_equal(landing)
	assert_str(str(bite.data.get("aim_location", ""))).is_equal("leg")
	var resolution: Dictionary = bite.data.get("resolution", {})
	assert_int(int(resolution.get("effective_hit_chance", resolution.get("hit_chance", -1)))).override_failure_message(
		"the read's odds are the bite's: %s vs %s" % [str(shown.get("hit_chance")), str(resolution)]
	).is_equal(int(shown.get("hit_chance", -2)))
	if bool(resolution.get("hit", false)):
		assert_bool(vex.injuries.has("leg")).is_true()


func test_three_hexes_out_is_beyond_the_lunge() -> void:
	var battle := _battle(3)
	var c: CombatController = battle["controller"]
	var plan := c.plan_enemy_turn(battle["hound"])
	assert_bool(plan.has("leap_to")).is_false()
	assert_str(str(plan["kind"])).is_not_equal("strike")


# --- helpers -----------------------------------------------------------------------------------

func _run_until_bites(c: CombatController, hound: BattleActor) -> CombatEvent:
	var seen: Array[CombatEvent] = []
	var listener := func(event: CombatEvent) -> void:
		if event.actor_id == hound.combat_id and event.type == &"action_resolved" and str(
			event.data.get("action_id", "")
		) == "gnaal-hamstring-lunge":
			seen.append(event)
	c.event_emitted.connect(listener)
	for step: int in 30:
		if not seen.is_empty() or c.state == CombatController.State.FINISHED:
			break
		var active := c.active_actor()
		if active != null and c.allies.has(active):
			if not c.submit_action(&"guard").allowed:
				c.end_turn()
		else:
			c.end_turn()
	c.event_emitted.disconnect(listener)
	assert_array(seen).override_failure_message("the hound never bit").is_not_empty()
	return seen[0] if not seen.is_empty() else CombatEvent.new()


## Vex and a breach-hound `steps` hexes east of her on a flat twelve-by-twelve-cell board.
func _battle(steps: int) -> Dictionary:
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	var grid := GridBattlefieldModel.new()
	grid.configure(rules)
	grid.build_grid(_grid_ground())
	var centre: Vector2i = grid._grid.cell_at_square(Vector2i(6, 6))
	var vex := BattleActor.new()
	vex.display_name = "Vex"
	vex.hp = 100
	vex.max_hp = 100
	vex.attack = 5
	vex.defense = 1
	vex.anatomy = {"leg": {"display_name": "Leg", "exposed": true, "hidden_by_cover": false}}
	var hound := BattleActor.new()
	hound.display_name = "Hound"
	hound.archetype_id = &"gnaal-breach-hound"
	hound.hp = 28
	hound.max_hp = 28
	hound.attack = 7
	hound.defense = 1
	assert_bool(grid.configure_initial_cells({vex: centre, hound: centre + EAST * steps})["allowed"]).is_true()
	var controller := CombatController.new()
	controller.configure(CombatActionCatalog.all(), grid, rules)
	var allies: Array[BattleActor] = [vex]
	var enemies: Array[BattleActor] = [hound]
	controller.start(allies, enemies, &"road-demons-hex")
	_controllers.append(controller)
	return {"controller": controller, "vex": vex, "hound": hound, "grid": grid, "centre": centre}


func _cell_of(c: CombatController, actor: BattleActor) -> Vector2i:
	return c.battlefield.describe_position(c.battlefield.position_of(actor))["cell"]


func _grid_ground() -> TileMapLayer:
	var tile_set := TileSet.new()
	tile_set.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	tile_set.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	tile_set.tile_size = Vector2i(64, 32)
	var image := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(image)
	source.texture_region_size = Vector2i(64, 32)
	source.create_tile(Vector2i.ZERO)
	tile_set.add_source(source, 0)
	var layer := auto_free(TileMapLayer.new()) as TileMapLayer
	layer.tile_set = tile_set
	for x: int in 12:
		for y: int in 12:
			layer.set_cell(Vector2i(x, y), 0, Vector2i.ZERO)
	return layer
