extends GdUnitTestSuite
## The on-screen BattleInterface paces enemy turns over frames (#175, 2026-12-06): binding sets
## the controller's budget, every frame resumes what is pending, and an interface that leaves
## the tree takes the pending turns itself, so a fight never stalls without one.

const GridMode := preload("res://test/helpers/grid_mode.gd")
const INTERFACE_SCENE := "res://ui/hud/battle_interface.tscn"
## Small enough that any drive has spent it by the time it reaches an enemy's turn.
const SPENT_BUDGET_MS := 0.001
const FRAME_CAP := 200

var _grid_before: Variant


func before() -> void:
	_grid_before = GridMode.use_squares()


func after() -> void:
	GridMode.restore(_grid_before)


func after_test() -> void:
	get_tree().paused = false


func test_binding_paces_the_controller() -> void:
	var interface := _interface()
	var controller := _started_controller()
	interface.bind_controller(controller)
	assert_float(controller.enemy_turn_budget_ms).is_equal(BattleInterface.ENEMY_TURN_BUDGET_MS)


func test_frames_resume_pending_enemy_turns_until_the_party_is_up() -> void:
	var interface := _interface()
	var controller := _started_controller()
	interface.bind_controller(controller)
	controller.event_emitted.connect(interface.consume_event)
	controller.enemy_turn_budget_ms = SPENT_BUDGET_MS
	assert_bool(controller.end_turn()).is_true()
	assert_bool(controller.turns_pending()).is_true()
	var frames := 0
	while controller.turns_pending() and frames < FRAME_CAP:
		await get_tree().process_frame
		frames += 1
	assert_bool(controller.turns_pending()).is_false()
	assert_int(controller.state).is_equal(CombatController.State.ALLY_TURN)
	# Three foes, one turn a frame: the phase took more than one frame.
	assert_int(frames).is_greater(1)


func test_the_frame_of_the_party_call_resumes_nothing() -> void:
	var interface := _interface()
	var controller := _started_controller()
	interface.bind_controller(controller)
	controller.enemy_turn_budget_ms = SPENT_BUDGET_MS
	assert_bool(controller.end_turn()).is_true()
	var seated := controller.active_actor()
	# Same frame as the yield: the HUD leaves the pending enemy for the next frame.
	interface._process(0.0)
	assert_bool(controller.turns_pending()).is_true()
	assert_object(controller.active_actor()).is_same(seated)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_object(controller.active_actor()).is_not_same(seated)


func test_a_paused_game_holds_the_enemy_phase() -> void:
	var interface := _interface()
	var controller := _started_controller()
	interface.bind_controller(controller)
	controller.enemy_turn_budget_ms = SPENT_BUDGET_MS
	assert_bool(controller.end_turn()).is_true()
	var seated := controller.active_actor()
	get_tree().paused = true
	for _frame: int in 5:
		await get_tree().process_frame
	assert_bool(controller.turns_pending()).is_true()
	assert_object(controller.active_actor()).is_same(seated)
	get_tree().paused = false
	var frames := 0
	while controller.turns_pending() and frames < FRAME_CAP:
		await get_tree().process_frame
		frames += 1
	assert_int(controller.state).is_equal(CombatController.State.ALLY_TURN)


func test_an_interface_leaving_the_tree_takes_the_pending_turns() -> void:
	var interface := _interface()
	var controller := _started_controller()
	interface.bind_controller(controller)
	controller.enemy_turn_budget_ms = SPENT_BUDGET_MS
	assert_bool(controller.end_turn()).is_true()
	assert_bool(controller.turns_pending()).is_true()
	remove_child(interface)
	assert_bool(controller.turns_pending()).is_false()
	assert_int(controller.state).is_equal(CombatController.State.ALLY_TURN)
	assert_float(controller.enemy_turn_budget_ms).is_equal(0.0)
	interface.free()


func test_binding_another_controller_releases_the_first() -> void:
	var interface := _interface()
	var first := _started_controller()
	interface.bind_controller(first)
	first.enemy_turn_budget_ms = SPENT_BUDGET_MS
	assert_bool(first.end_turn()).is_true()
	assert_bool(first.turns_pending()).is_true()
	var second := _started_controller()
	interface.bind_controller(second)
	assert_bool(first.turns_pending()).is_false()
	assert_float(first.enemy_turn_budget_ms).is_equal(0.0)
	assert_float(second.enemy_turn_budget_ms).is_equal(BattleInterface.ENEMY_TURN_BUDGET_MS)


# --- helpers ---


func _interface() -> BattleInterface:
	var interface := (load(INTERFACE_SCENE) as PackedScene).instantiate() as BattleInterface
	add_child(interface)
	auto_free(interface)
	return interface


## One ally against three foes on an open 6×3 grid, started before any interface binds it, so
## the opening resolves in one call whoever goes first.
func _started_controller() -> CombatController:
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) \
		as CombatRules
	var controller := CombatController.new()
	controller.configure(CombatActionCatalog.all(), _grid_model(6, 3), rules)
	var allies: Array[BattleActor] = [_actor("Paced Ally", 900, 5, 2)]
	var enemies: Array[BattleActor] = []
	for index: int in 3:
		enemies.append(_actor("Paced Foe %d" % index, 900, 4, 1))
	controller.start(allies, enemies)
	return controller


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
	for y: int in height:
		for x: int in width:
			ground.set_cell(Vector2i(x, y), 0, Vector2i.ZERO)
	var model := GridBattlefieldModel.new()
	model.configure(load("res://data/combat/combat_rules.tres") as CombatRules)
	model.build_grid(ground)
	return model


func _actor(name: String, hp: int, attack: int, defense: int) -> BattleActor:
	var actor := BattleActor.new()
	actor.display_name = name
	actor.hp = hp
	actor.max_hp = hp
	actor.attack = attack
	actor.defense = defense
	return actor
