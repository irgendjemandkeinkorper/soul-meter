extends GdUnitTestSuite
## #606 part 2 rendered check: with a Cleaned Jawbrace Guard holding the line for a fellow, the
## target tooltip over that fellow names who takes the blow and quotes the Jawbrace's odds (the
## blow lands as a plain one, so the aim's part is dropped). Writes user://qa/hold-the-line-1920.png.
## Run under Xvfb (SOUL_METER_HEADLESS=0); the PNG is copied into docs/qa/606-part2-2026-12-21/.


func test_target_quote_names_the_jawbrace_that_takes_the_blow() -> void:
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(64, 32)
	tile_set.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(Image.create(64, 32, false, Image.FORMAT_RGBA8))
	source.texture_region_size = tile_set.tile_size
	source.create_tile(Vector2i.ZERO)
	tile_set.add_source(source, 0)
	var viewport := auto_free(SubViewport.new()) as SubViewport
	viewport.size = Vector2i(1920, 1080)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var layer := TileMapLayer.new()
	layer.tile_set = tile_set
	viewport.add_child(layer)
	for x: int in 5:
		for y: int in 4:
			layer.set_cell(Vector2i(x, y), 0, Vector2i.ZERO)
	var grid := GridBattlefieldModel.new()
	grid.configure(rules)
	grid.build_grid(layer)
	var actor := BattleActor.new()
	actor.display_name = "Vex"
	actor.hp = 30
	actor.max_hp = 30
	actor.attack = 12
	actor.attributes = {&"alacrity": 4, &"muster": 3}
	var wight := EncounterCatalog.make_actor(&"bog-wight")
	var jawbrace := EncounterCatalog.make_actor(&"cleaned-jawbrace-guard")
	var controller := CombatController.new()
	controller.configure(CombatActionCatalog.all(), grid, rules)
	controller.start([actor], [wight, jawbrace], &"hold-the-line-capture")
	assert_bool(grid.displace(actor, Vector2i(1, 1))["allowed"]).is_true()
	assert_bool(grid.displace(wight, Vector2i(2, 1))["allowed"]).is_true()
	assert_bool(grid.displace(jawbrace, Vector2i(3, 1))["allowed"]).is_true()
	controller._hold_the_line(jawbrace, wight)
	assert_bool(controller._door_holds.has(String(jawbrace.combat_id))).is_true()
	var interface := (load("res://ui/hud/battle_interface.tscn") as PackedScene).instantiate() as BattleInterface
	interface.theme = ThemeBuilder.build()
	viewport.add_child(interface)
	await get_tree().process_frame
	interface.bind_controller(controller)
	controller.event_emitted.connect(interface.consume_event)
	interface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var snapshot := CombatEvent.new()
	snapshot.data = {"snapshot": controller.snapshot()}
	interface.consume_event(snapshot)
	for _frame: int in 5:
		await get_tree().process_frame
	var cell: Vector2i = grid.cell_of(wight)
	interface._on_tile_hovered({"x": cell.x, "y": cell.y})
	interface.select_aim(&"arm")
	await get_tree().process_frame
	var preview := interface.stage.target_preview
	assert_bool(preview.visible).is_true()
	var text := (preview.get_node("Column/Quote") as Label).text
	var held := controller.forecast_action(controller.action_by_id(&"strike"), wight, {"aim_location": "arm"})
	assert_str(str(held.get("redirected_to", ""))).is_equal(String(jawbrace.combat_id))
	assert_str(text).contains("HELD · %s TAKES THE BLOW" % jawbrace.display_name.to_upper())
	assert_str(text).contains("ORDINARY · HIT %d%%" % int(held["resolution"]["accuracy_breakdown"]["effective_hit_chance"]))
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://qa"))
	assert_int(viewport.get_texture().get_image().save_png("user://qa/hold-the-line-1920.png")).is_equal(OK)
	print("HOLD_THE_LINE_QUOTE ", text.replace("\n", " | "))
	print("HOLD_THE_LINE_PNG ", ProjectSettings.globalize_path("user://qa/hold-the-line-1920.png"))
	interface.stage.clear_pointer()
