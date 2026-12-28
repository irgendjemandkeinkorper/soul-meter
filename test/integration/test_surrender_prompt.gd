extends GdUnitTestSuite
## #612, the choice on screen (owner rulings 2026-12-21): clicking a kneeling enemy opens a small
## prompt with one grim line and two buttons, SPARE and FINISH IT; the button hands the choice to
## the controller; the prompt is offered once per surrendered enemy; and CONTINUE asks before it
## leaves a won fight with a choice unmade. Lines DRAFT.

const GridMode := preload("res://test/helpers/grid_mode.gd")
const SCAVENGER := &"gnaal-rift-scavenger"

var _grid_before: Variant
var _state_before: Dictionary


func before() -> void:
	_grid_before = GridMode.use_squares()


func after() -> void:
	GridMode.restore(_grid_before)


func before_test() -> void:
	_state_before = GameState.to_dict()
	GameState.surrender_outcomes.clear()
	GameState.set_soul_meter_with_cause(50.0, "test:start")


func after_test() -> void:
	GameState.from_dict(_state_before)


func test_clicking_a_kneeling_enemy_offers_the_choice_once() -> void:
	var c := _knelt_fight()
	var scavenger := c.surrendered_actor(c.pending_surrenders()[0])
	var interface := _interface(c)
	var prompt := interface.surrender_prompt
	assert_bool(prompt.is_open()).is_false()
	interface._on_pointer_pressed({"x": 5, "y": 4}, scavenger.combat_id)
	assert_bool(prompt.is_open()).is_true()
	assert_str(prompt.line_text()).is_equal(
		"Scavenger kneels in the mud with empty hands. The life is yours to spend."
	)
	assert_str(prompt.spare_button().text).is_equal("SPARE")
	assert_str(prompt.finish_button().text).is_equal("FINISH IT")
	assert_str(prompt.spare_button().theme_type_variation).is_equal("BronzeButton")
	assert_str(prompt.finish_button().theme_type_variation).is_equal("DangerButton")
	assert_bool(interface._pointer_open_in(CombatController.State.FINISHED)).override_failure_message(
		"the field stays clickable while a kneeling enemy waits"
	).is_true()
	prompt.spare_button().pressed.emit()
	assert_bool(prompt.is_open()).is_false()
	assert_str(c.surrender_outcome(scavenger.combat_id)).is_equal(CombatController.SURRENDER_SPARED)
	assert_float(GameState.soul_meter).is_equal(52.0)
	assert_int(GameState.surrender_outcome_entries().size()).is_equal(1)
	# Offered once: a second click opens nothing and a stray second press writes nothing.
	interface._on_pointer_pressed({"x": 5, "y": 4}, scavenger.combat_id)
	assert_bool(prompt.is_open()).is_false()
	prompt.finish_button().pressed.emit()
	assert_int(GameState.surrender_outcome_entries().size()).is_equal(1)
	assert_bool(interface._pointer_open_in(CombatController.State.FINISHED)).is_false()


func test_finish_it_kills_the_kneeling_enemy() -> void:
	var c := _knelt_fight()
	var scavenger := c.surrendered_actor(c.pending_surrenders()[0])
	var interface := _interface(c)
	assert_bool(interface.open_surrender_prompt(scavenger.combat_id)).is_true()
	interface.surrender_prompt.finish_button().pressed.emit()
	assert_bool(scavenger.is_alive()).is_false()
	assert_float(GameState.soul_meter).is_equal(50.0)
	assert_str(str(GameState.surrender_outcome_entries()[0]["outcome"])).is_equal("finished")


func test_continue_asks_before_leaving_a_choice_unmade() -> void:
	var c := _knelt_fight()
	var interface := _interface(c)
	var result := BattleResult.new()
	result.state = BattleResult.State.VICTORY
	interface.combat_bar._continue_after_battle(result)
	assert_bool(interface.surrender_prompt.is_open()).override_failure_message(
		"CONTINUE offered the choice instead of leaving"
	).is_true()
	assert_str(String(interface.surrender_prompt.combat_id())).is_equal(String(c.pending_surrenders()[0]))


func test_the_stage_reads_the_kneeling_body() -> void:
	var c := _knelt_fight()
	var scavenger := c.surrendered_actor(c.pending_surrenders()[0])
	var interface := _interface(c)
	var event := CombatEvent.new()
	event.type = &"combatant_surrendered"
	event.actor_id = scavenger.combat_id
	event.data = {"snapshot": c.snapshot()}
	interface.stage.consume_event(event)
	assert_str(String(interface.stage._actor_at(Vector2i(5, 4)))).override_failure_message(
		"a click on its step names it"
	).is_equal(String(scavenger.combat_id))


# --- Fixture ------------------------------------------------------------------------------------

func _interface(c: CombatController) -> BattleInterface:
	var runner := scene_runner("res://ui/hud/battle_interface.tscn")
	var interface := runner.scene() as BattleInterface
	interface.bind_controller(c)
	return interface


## A won fight whose only foe knelt: the choice is all that is left.
func _knelt_fight() -> CombatController:
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	var model := GridBattlefieldModel.new()
	model.configure(rules)
	model.build_grid(_ground(10, 10))
	var ally := BattleActor.new()
	ally.display_name = "Vex"
	ally.hp = 100
	ally.max_hp = 100
	var foe := BattleActor.new()
	foe.display_name = "Scavenger"
	foe.archetype_id = SCAVENGER
	foe.hp = 4
	foe.max_hp = 20
	assert_bool(model.configure_initial_cells({ally: Vector2i(4, 4), foe: Vector2i(5, 4)}).allowed).is_true()
	var c := CombatController.new()
	c.configure(CombatActionCatalog.all(), model, rules)
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [foe]
	c.start(allies, enemies, &"surrender")
	assert_bool(bool(c.surrender(foe).get("allowed", false))).is_true()
	for step: int in 4:
		if c.state == CombatController.State.FINISHED:
			break
		if not c.submit_action(&"guard").allowed:
			c.end_turn()
	assert_int(c.state).is_equal(CombatController.State.FINISHED)
	return c


func _ground(width: int, height: int) -> TileMapLayer:
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(64, 32)
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(Image.create(64, 32, false, Image.FORMAT_RGBA8))
	source.texture_region_size = Vector2i(64, 32)
	source.create_tile(Vector2i.ZERO)
	tile_set.add_source(source, 0)
	var ground := auto_free(TileMapLayer.new()) as TileMapLayer
	ground.tile_set = tile_set
	for x: int in width:
		for y: int in height:
			ground.set_cell(Vector2i(x, y), 0, Vector2i.ZERO)
	return ground
