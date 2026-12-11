extends GdUnitTestSuite
## Owner item 43, 2026-11-09 (#639): Guard cuts a guarded target's next landed hit to a quarter
## (`maxi(1, damage / 4)`), and that hit spends Guard. A miss does not. UNSEAT's own hit is never
## reduced: UNSEAT breaks Guard before its damage lands. The forecast shows the number that lands.

## Square cells on a made-up board (hex slice H3b; test/helpers/grid_mode.gd).
const GridMode := preload("res://test/helpers/grid_mode.gd")
var _grid_before: Variant


func before() -> void:
	_grid_before = GridMode.use_squares()


func after() -> void:
	GridMode.restore(_grid_before)


func test_the_rule_is_a_quarter_rounded_down_and_never_below_one() -> void:
	assert_int(CombatController.guarded_damage(13)).is_equal(3)
	assert_int(CombatController.guarded_damage(8)).is_equal(2)
	assert_int(CombatController.guarded_damage(3)).is_equal(1)
	assert_int(CombatController.guarded_damage(1)).is_equal(1)


func test_a_guarded_target_takes_a_quarter_of_its_next_landed_hit_then_full_damage() -> void:
	var battle := _battle(true)
	var controller: CombatController = battle["controller"]
	var enemy: BattleActor = battle["enemy"]
	var strike := controller.action_by_id(&"strike")
	var full := int(controller.forecast_action(strike, enemy)["damage"])
	assert_int(full).is_greater_equal(4)
	enemy.guarding = true
	var guarded := CombatController.guarded_damage(full)
	assert_int(int(controller.forecast_action(strike, enemy)["damage"])).is_equal(guarded)
	var hp := enemy.hp
	var first := controller.submit_action(&"strike", enemy)
	assert_bool(first["allowed"]).is_true()
	assert_bool(bool(first["resolution"]["hit"])).is_true()
	assert_int(hp - enemy.hp).is_equal(guarded)
	assert_bool(enemy.guarding).is_false()
	hp = enemy.hp
	var second := controller.submit_action(&"strike", enemy)
	assert_bool(second["allowed"]).is_true()
	assert_int(hp - enemy.hp).is_equal(full)


func test_the_forecast_on_a_guarded_target_matches_the_damage_that_lands() -> void:
	var battle := _battle(true)
	var controller: CombatController = battle["controller"]
	var enemy: BattleActor = battle["enemy"]
	enemy.guarding = true
	var strike := controller.action_by_id(&"strike")
	var forecast := controller.forecast_action(strike, enemy)
	assert_int(int(forecast["damage"])).is_equal(int(forecast["damage_on_hit"]))
	var hp := enemy.hp
	assert_bool(controller.submit_action(&"strike", enemy)["allowed"]).is_true()
	assert_int(hp - enemy.hp).is_equal(int(forecast["damage"]))


func test_a_miss_leaves_guard_standing() -> void:
	var battle := _battle(false)
	var controller: CombatController = battle["controller"]
	var enemy: BattleActor = battle["enemy"]
	# Hit chance clamps to its 5% floor; the roll is seeded, so this strike always misses.
	enemy.attributes = {"alacrity": 99}
	enemy.guarding = true
	var hp := enemy.hp
	var outcome := controller.submit_action(&"strike", enemy)
	assert_bool(outcome["allowed"]).is_true()
	assert_bool(bool(outcome["resolution"]["hit"])).is_false()
	assert_int(enemy.hp).is_equal(hp)
	assert_bool(enemy.guarding).is_true()


## UNSEAT is a zero-damage card ("Fists. Zero damage"), so its full damage is 0. Guard's floor of
## 1 must not lift it to 1, and its hit still ends Guard.
func test_unseat_on_a_guarded_target_deals_full_damage_and_removes_guard() -> void:
	var battle := _battle(true)
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["ally"]
	var enemy: BattleActor = battle["enemy"]
	enemy.guarding = true
	var unseat := controller.action_by_id(&"unseat")
	var context := controller.forecast_context(ally, enemy, unseat)
	assert_bool(context.has("target_guarded")).is_false()
	var full := controller.forecast_damage_on_hit(context, enemy)
	assert_int(full).is_equal(0)
	var hp := enemy.hp
	var outcome := controller.submit_action(&"unseat", enemy)
	assert_bool(outcome["allowed"]).is_true()
	assert_bool(bool(outcome["unseated"])).is_true()
	assert_int(hp - enemy.hp).is_equal(full)
	assert_int(hp - enemy.hp).is_not_equal(CombatController.guarded_damage(full))
	assert_bool(enemy.guarding).is_false()


func _battle(sure_hit: bool) -> Dictionary:
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	rules.use_charge_time = false
	rules.base_action_points = 8
	var grid := GridBattlefieldModel.new()
	grid.configure(rules)
	grid.build_grid(_grid_ground())
	var ally := _actor("Guardbreaker", 60, 20, 0)
	ally.attributes = {"alacrity": 0}
	if sure_hit:
		ally.defining_effects = {"hit": true}
	var enemy := _actor("Dummy", 60, 1, 0)
	assert_bool(grid.configure_initial_cells({ally: Vector2i(0, 1), enemy: Vector2i(1, 1)})["allowed"]).is_true()
	var controller := CombatController.new()
	controller.configure(CombatActionCatalog.all(), grid, rules)
	controller.start([ally], [enemy], &"guard-reduction-test")
	return {"controller": controller, "ally": ally, "enemy": enemy}


func _actor(name: String, hp: int, attack: int, defense: int) -> BattleActor:
	var actor := BattleActor.new()
	actor.display_name = name
	actor.hp = hp
	actor.max_hp = hp
	actor.attack = attack
	actor.defense = defense
	return actor


## Seven by three cells, flat.
func _grid_ground() -> TileMapLayer:
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(64, 32)
	var image := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(image)
	source.texture_region_size = Vector2i(64, 32)
	source.create_tile(Vector2i.ZERO)
	tile_set.add_source(source, 0)
	var layer := auto_free(TileMapLayer.new()) as TileMapLayer
	layer.tile_set = tile_set
	for x: int in 7:
		for y: int in 3:
			layer.set_cell(Vector2i(x, y), 0, Vector2i.ZERO)
	return layer
