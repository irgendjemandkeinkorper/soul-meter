extends GdUnitTestSuite

const FIELD_SCENE := preload("res://world/test_room.tscn")

var _field_scene: Node2D


func before_test() -> void:
	_field_scene = FIELD_SCENE.instantiate() as Node2D
	add_child(_field_scene)


## This suite calls Battle.start() five times and had no teardown, so it left a
## LIVE global Battle (controller set, ended false) behind for every suite that
## ran after it. That went unnoticed until Combat Lab added a guard that reads
## exactly that predicate. Mirrors the teardown idiom in test_travel_flow and
## test_region_map: there is no Battle.abandon(), and flee() would run the
## production flee path.
func after_test() -> void:
	Battle.allies.clear()
	Battle.enemies.clear()
	Battle._definition.clear()
	Battle._combat_history.clear()
	Battle.controller = null
	Battle.encounter_id = &""
	Battle.last_result = null
	Battle.ended = true
	_field_scene.free()
	_field_scene = null


func test_chart_routes_enter_set_piece_through_all_four_deployment_states() -> void:
	var chart := FileAccess.get_file_as_string("res://ui/flow/game_flow.tscn")
	for state: String in ["DeploymentSlate", "DeploymentAttune", "DeploymentLoadout", "DeploymentPlace"]:
		assert_str(chart).contains("name=\"%s\"" % state)
	assert_str(chart).contains("event = &\"enter_set_piece\"")
	assert_str(chart).contains("event = &\"accept_slate\"")
	assert_str(chart).not_contains("change_scene_to_file")


func test_deployment_screen_has_ordered_steps_and_final_accept_copy() -> void:
	var runner := scene_runner("res://ui/screens/deployment/deployment.tscn")
	var deployment := runner.scene() as DeploymentScreen
	for step: int in DeploymentScreen.Step.values():
		deployment.configure_step(step)
		assert_int(deployment.current_step).is_equal(step)
	deployment.configure_step(DeploymentScreen.Step.PLACE)
	assert_str((runner.find_child("Advance", true, false) as Button).text).is_equal("ACCEPT THE SLATE")


func test_production_field_encounters_build_grid_battlefields() -> void:
	for encounter_id: StringName in [EncounterIds.BOG_WIGHT, EncounterIds.LOAM_BOAR]:
		Battle.start(encounter_id)
		assert_bool(Battle.controller.battlefield is GridBattlefieldModel)\
			.override_failure_message("%s did not build a grid battlefield" % encounter_id).is_true()
		assert_bool(bool(Battle.controller.battlefield.capabilities().get("cells", false))).is_true()
		assert_str(String(Battle.controller.battlefield.position_of(Battle.current_ally()))).is_not_empty()
		assert_str(Battle.controller.scheduler.get_script().resource_path)\
			.override_failure_message("%s did not run charge time" % encounter_id)\
			.ends_with("charge_time_scheduler.gd")


func test_gate_t1_encounters_use_grid_and_charge_time_in_production() -> void:
	var encounter_ids: Array[StringName] = [
		EncounterIds.PHASE2_DEMON,
		EncounterIds.PHASE2_UNDEAD,
		EncounterIds.PHASE2_MIXED_WHIPSAW,
		EncounterIds.PHASE2_SPEECH_WINNABLE,
		EncounterIds.PHASE2_STABILIZER_SHOWCASE,
	]
	for encounter_id: StringName in encounter_ids:
		Battle.start(encounter_id)
		assert_bool(Battle.controller.battlefield is GridBattlefieldModel)\
			.override_failure_message("%s did not build a grid battlefield" % encounter_id).is_true()
		# #604 (ruling 6): charge time is the only scheduler; the AP round scheduler that the
		# 2026-08-28 Gate-T c10 amendment shipped is retired (docs/qa/gate-t-current-evidence.md).
		assert_str(Battle.controller.scheduler.get_script().resource_path)\
			.override_failure_message("%s did not run charge time" % encounter_id)\
			.ends_with("charge_time_scheduler.gd")


func test_production_encounter_place_writes_a_spawn_position() -> void:
	Battle.start(EncounterIds.BOG_WIGHT)
	GameFlow._on_deployment_entered(DeploymentScreen.Step.PLACE)

	var screen: DeploymentScreen = null
	for child in UIManager.get_children():
		if child is DeploymentScreen:
			screen = child
	assert_object(screen).is_not_null()
	assert_object(screen.battlefield_model).is_same(Battle.controller.battlefield)

	var ally: BattleActor = Battle.current_ally()
	var before: StringName = Battle.controller.battlefield.position_of(ally)
	var options: Array[StringName] = Battle.controller.battlefield.reachable_positions(ally, 100)
	assert_bool(options.is_empty()).is_false()
	var placed: Dictionary = screen.place_unit(options[0], GridBattlefieldModel.facing_order()[0])
	assert_bool(bool(placed.get("allowed", false)))\
		.override_failure_message("place_unit refused: %s" % str(placed.get("blocked_by", ""))).is_true()
	assert_str(String(Battle.controller.battlefield.position_of(ally))).is_not_equal(String(before))

	UIManager.close_all()
	get_tree().paused = false


func test_place_step_receives_the_live_battlefield_and_writes_a_spawn_position() -> void:
	# Set-piece setup starts Battle before the chart enters deployment, so the
	# model exists when PLACE opens (#202).
	Battle.start(&"bog-wight")
	assert_bool(Battle.ended).is_false()

	# Keep this as the focused seam test for configure_placement -> place_unit. The production
	# encounter path is covered above; replacing its model here isolates the deployment UI from
	# encounter catalog/build behavior, just as test_wavec_tactical_gates.gd's helper does.
	Battle.controller.battlefield = _grid_model(6, 4)
	Battle.controller.battlefield.setup(Battle.allies, Battle.enemies)

	GameFlow._on_deployment_entered(DeploymentScreen.Step.PLACE)
	var screen: DeploymentScreen = null
	for child in UIManager.get_children():
		if child is DeploymentScreen:
			screen = child
	assert_object(screen).is_not_null()
	assert_object(screen.battlefield_model).is_same(Battle.controller.battlefield)
	assert_object(screen.placement_actor).is_same(Battle.current_ally())

	var ally := Battle.current_ally()
	var before := Battle.controller.battlefield.position_of(ally)
	var options := Battle.controller.battlefield.reachable_positions(ally, 100)
	assert_bool(options.is_empty()).is_false()
	var placed: Dictionary = screen.place_unit(options[0], GridBattlefieldModel.facing_order()[0])
	assert_bool(bool(placed.get("allowed", false)))\
		.override_failure_message("place_unit refused: %s" % str(placed.get("blocked_by", ""))).is_true()
	assert_str(String(Battle.controller.battlefield.position_of(ally))).is_equal(String(options[0]))
	assert_str(String(Battle.controller.battlefield.position_of(ally))).is_not_equal(String(before))

	UIManager.close_all()
	get_tree().paused = false


## Mirrors test/integration/test_wavec_tactical_gates.gd's `_grid_model()` -- a synthetic
## TileMapLayer-backed GridBattlefieldModel, built in code so this suite does not depend on
## a real map scene. See the comment above for why this test builds its own grid rather than
## relying on Battle.start()'s production default.
func _grid_model(width: int, height: int) -> GridBattlefieldModel:
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(64, 32)
	var image := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(image)
	source.texture_region_size = Vector2i(64, 32)
	source.create_tile(Vector2i.ZERO)
	tile_set.add_source(source, 0)
	var ground := auto_free(TileMapLayer.new()) as TileMapLayer
	ground.tile_set = tile_set
	for y in height:
		for x in width:
			ground.set_cell(Vector2i(x, y), 0, Vector2i.ZERO)
	var model := GridBattlefieldModel.new()
	model.configure(CombatRules.new())
	model.build_grid(ground)
	return model
