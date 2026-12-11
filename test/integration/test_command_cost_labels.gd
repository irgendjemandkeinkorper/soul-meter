extends GdUnitTestSuite
## #668: a command's cost is labelled by the clock the fight runs. Every Chapter One fight runs
## charge time (#655), so the bar says "30 CT"; only the AP shim (until #604) says "AP".


func test_a_charge_time_fight_labels_costs_in_ct() -> void:
	var controller := _controller(true)
	var strike := controller.action_by_id(&"strike")
	var actor := controller.allies[0]
	var quote := controller.scheduler.quote(actor, strike)
	assert_str(controller.cost_text(actor, strike)).is_equal("%d CT" % quote)
	assert_str(controller.cost_text(actor, strike)).not_contains("AP")


func test_the_ap_shim_still_labels_costs_in_ap() -> void:
	var controller := _controller(false)
	var strike := controller.action_by_id(&"strike")
	assert_str(controller.cost_text(controller.allies[0], strike)).is_equal("%d AP" % strike.ap_cost)


func test_outside_a_fight_the_price_is_charge_time() -> void:
	var guard := CombatAction.make(&"guard", "Guard", CombatAction.Kind.GUARD)
	var rules := CombatRules.default_rules()
	assert_str(CombatRules.default_ct_text(guard)).is_equal("%d CT" % rules.charge_cost_for(guard))


func _controller(charge_time: bool) -> CombatController:
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	rules.use_charge_time = charge_time
	var tile_set := TileSet.new()
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(Image.create(64, 32, false, Image.FORMAT_RGBA8))
	source.texture_region_size = Vector2i(64, 32)
	source.create_tile(Vector2i.ZERO)
	tile_set.add_source(source, 0)
	var ground := auto_free(TileMapLayer.new()) as TileMapLayer
	ground.tile_set = tile_set
	for x: int in 12:
		ground.set_cell(Vector2i(x, 0), 0, Vector2i.ZERO)
	var grid := GridBattlefieldModel.new()
	grid.configure(rules)
	grid.build_grid(ground)
	var ally := BattleActor.new()
	ally.display_name = "Cost ally"
	ally.hp = 50
	ally.max_hp = 50
	ally.attack = 8
	var enemy := BattleActor.new()
	enemy.display_name = "Cost foe"
	enemy.hp = 50
	enemy.max_hp = 50
	var controller := CombatController.new()
	controller.configure(CombatActionCatalog.all(), grid, rules)
	controller.start([ally], [enemy], &"cost-label-test")
	return controller
