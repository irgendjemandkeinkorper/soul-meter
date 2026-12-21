extends GdUnitTestSuite
## #612 rendered check: a Gnaal Rift-Scavenger has surrendered and kneels on the board; the party
## clicked it and the SPARE / FINISH IT prompt is open over the battle interface. Writes
## user://qa/surrender-kneeling-1920.png (the kneeling body, before the click) and
## user://qa/surrender-prompt-1920.png; the field case writes user://qa/surrender-field-1920.png.
## Run under Xvfb (SOUL_METER_HEADLESS=0); the PNGs are copied into docs/qa/612-surrender-2026-12-21/.

var _saved_state: Dictionary
var _boot_visible := true


func before_test() -> void:
	_saved_state = GameState.to_dict().duplicate(true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://qa"))


func after_test() -> void:
	if Battle.session_active:
		Battle._end_session(null)
	Battle._lapse_kneeling()
	Battle.controller = null
	Battle.ended = true
	Battle._release_field_grid()
	UIManager.close_all()
	GameState.from_dict(_saved_state)
	var boot := get_tree().current_scene as CanvasItem
	if boot != null:
		boot.visible = _boot_visible


func test_the_surrender_prompt_renders_over_the_kneeling_enemy() -> void:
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
	var scavenger := EncounterCatalog.make_actor(&"gnaal-rift-scavenger")
	var hound := EncounterCatalog.make_actor(&"gnaal-breach-hound")
	var controller := CombatController.new()
	controller.configure(CombatActionCatalog.all(), grid, rules)
	controller.start([actor], [scavenger, hound], &"surrender-capture")
	assert_bool(grid.displace(actor, Vector2i(1, 1))["allowed"]).is_true()
	assert_bool(grid.displace(scavenger, Vector2i(2, 1))["allowed"]).is_true()
	assert_bool(grid.displace(hound, Vector2i(4, 1))["allowed"]).is_true()
	scavenger.hp = maxi(1, scavenger.max_hp / 5)
	var interface := (load("res://ui/hud/battle_interface.tscn") as PackedScene).instantiate() as BattleInterface
	interface.theme = ThemeBuilder.build()
	viewport.add_child(interface)
	await get_tree().process_frame
	interface.bind_controller(controller)
	controller.event_emitted.connect(interface.consume_event)
	interface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	assert_bool(bool(controller.surrender(scavenger).get("allowed", false))).is_true()
	for _frame: int in 5:
		await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://qa"))
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw
	assert_int(viewport.get_texture().get_image().save_png("user://qa/surrender-kneeling-1920.png")).is_equal(OK)
	for id: Variant in interface.stage._unit_nodes:
		var unit := interface.stage._unit_nodes[id] as Control
		print("SURRENDER_UNIT ", id, " pos=", unit.position, " scale=", unit.scale, " modulate=", unit.modulate)
	interface._on_pointer_pressed({"x": 2, "y": 1}, scavenger.combat_id)
	await get_tree().process_frame
	var prompt := interface.surrender_prompt
	assert_bool(prompt.is_open()).is_true()
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw
	assert_int(viewport.get_texture().get_image().save_png("user://qa/surrender-prompt-1920.png")).is_equal(OK)
	print("SURRENDER_PROMPT_LINE ", prompt.line_text())
	print("SURRENDER_PROMPT_PNG ", ProjectSettings.globalize_path("user://qa/surrender-prompt-1920.png"))


## The field, the game's own mode: an ambient session on test_room, a scavenger surrenders beside
## the party, and the field overlay kneels its body where it stood.
func test_a_surrendered_scavenger_kneels_on_the_field() -> void:
	get_tree().root.size = Vector2i(1920, 1080)
	var boot := get_tree().current_scene as CanvasItem
	if boot != null:
		_boot_visible = boot.visible
		boot.hide()
	var runner := scene_runner("res://world/test_room.tscn")
	var root := runner.scene() as Node2D
	await runner.simulate_frames(3)
	var field := root.find_child("FieldMap", true, false) as FieldMap
	var player := field.player()
	var scavenger := (load("res://actors/hostile/hostile.tscn") as PackedScene).instantiate() as Hostile
	scavenger.name = "GnaalRiftScavenger"
	scavenger.unit_id = &"gnaal-rift-scavenger"
	scavenger.realert_cooldown = 0.0
	field.get_parent().add_child(scavenger)
	var party_cell := field.iso_grid().square_cell_of(field.iso_grid().world_to_cell(player.global_position))
	scavenger.global_position = field.iso_grid().cell_to_world(
		field.iso_grid().cell_at_square(party_cell + Vector2i(2, 0))
	)
	scavenger.sync_cell()
	var opened := Battle.start_session(field, scavenger)
	assert_bool(bool(opened.get("allowed", false))).override_failure_message(str(opened)).is_true()
	UIManager.close_all()
	var field_hud := field.field_hud()
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		if layer != field_hud:
			(layer as CanvasLayer).hide()
	field.set_combat_mode(true)
	field_hud.enter_combat(field)
	var camera := player.get_node("Camera2D") as Camera2D
	camera.enabled = true
	camera.make_current()
	camera.reset_smoothing()
	await runner.simulate_frames(5)
	var actor := scavenger.battle_actor()
	actor.hp = maxi(1, actor.max_hp / 5)
	assert_bool(bool(Battle.controller.surrender(actor).get("allowed", false))).is_true()
	await runner.simulate_frames(20)
	assert_int(scavenger.state).is_equal(Hostile.State.SURRENDERED)
	var sprite := scavenger.find_child("Sprite2D", true, false) as Sprite2D
	print("SURRENDER_FIELD_SPRITE scale=", sprite.scale if sprite != null else Vector2.ZERO)
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw
	assert_int(get_viewport().get_texture().get_image().save_png("user://qa/surrender-field-1920.png")).is_equal(OK)
	print("SURRENDER_FIELD_PNG ", ProjectSettings.globalize_path("user://qa/surrender-field-1920.png"))
	field_hud.exit_combat()
	field.set_combat_mode(false)
