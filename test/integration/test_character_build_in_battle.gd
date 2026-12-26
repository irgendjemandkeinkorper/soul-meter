extends GdUnitTestSuite
## #726 character build in a live controller: trait damage rides the forecast and lands on the
## commit, Company Brat reads the grid, Hard to Kill saves once per fight and is remembered
## through a restore, Grim Resolve and Quiet Ears refuse at the imposition gate, and
## Thin-Souled's cheaper spells are what the controller charges.

var _controllers: Array[CombatController] = []


func after_test() -> void:
	for controller: CombatController in _controllers:
		for actor: BattleActor in controller.allies + controller.enemies:
			if actor.class_resource != null:
				actor.class_resource.host = null
	_controllers.clear()


func test_heavy_hand_damage_is_forecast_and_lands_as_forecast() -> void:
	for battle_index: int in 12:
		var battle_id := StringName("build-heavy-%d" % battle_index)
		var plain := _controller([_member("plain", [])], battle_id)
		var plain_forecast := plain.forecast_action(plain.action_by_id(&"build-strike"), plain.enemies[0])
		if not bool(plain_forecast["resolution"]["hit"]):
			continue
		var heavy := _controller([_member("heavy", [CharacterTraits.HEAVY_HAND])], battle_id)
		var forecast := heavy.forecast_action(heavy.action_by_id(&"build-strike"), heavy.enemies[0])
		assert_bool(bool(forecast["resolution"]["hit"])).is_true()
		assert_int(int(forecast["resolution"]["damage"])).is_equal(int(plain_forecast["resolution"]["damage"]) + 2)
		assert_str(str(forecast["resolution"]["breakdown"])).contains("Traits")
		var committed := heavy.submit_action(&"build-strike", heavy.enemies[0])
		assert_int(int(committed["resolution"]["damage"])).is_equal(int(forecast["resolution"]["damage"]))
		return
	fail("no seed in twelve landed the plain strike")


func test_company_brat_needs_a_friend_beside_the_target() -> void:
	var brat := _member("brat", [CharacterTraits.COMPANY_BRAT])
	var friend := _member("friend", [])
	var controller := _controller([brat, friend], &"build-brat")
	var grid := controller.battlefield as GridBattlefieldModel
	var brat_actor := controller.allies[0]
	var friend_actor := controller.allies[1]
	var target := controller.enemies[0]
	var strike := controller.action_by_id(&"build-strike")
	_seat(grid, target, Vector2i(5, 0))
	_seat(grid, brat_actor, Vector2i(0, 0))
	_seat(grid, friend_actor, Vector2i(4, 0))
	var beside := controller.forecast_context(brat_actor, target, strike)
	assert_int(int((beside["ability"] as Dictionary).get("trait_damage", 0))).is_equal(1)
	_seat(grid, friend_actor, Vector2i(1, 0))
	var apart := controller.forecast_context(brat_actor, target, strike)
	assert_int(int((apart["ability"] as Dictionary).get("trait_damage", 0))).is_equal(0)


func test_hard_to_kill_leaves_one_hp_once_per_fight_and_a_restore_remembers_it() -> void:
	var holder := _member("stubborn", [])
	holder.perk_ids = PackedStringArray([GeneralPerks.HARD_TO_KILL])
	var controller := _controller([holder], &"build-hard")
	var ally := controller.allies[0]
	ally.hp = 5
	ally.max_hp = 5
	var enemy := controller.enemies[0]
	enemy.attack = 200
	var saved := _guard_until_hit(controller, ally, 5)
	assert_int(ally.hp).override_failure_message("the first killing blow leaves 1 HP").is_equal(1)
	assert_bool(ally.is_alive()).is_true()
	assert_bool(saved).is_true()
	# Saved state carries the spent save: a restored fight does not grant it again.
	var saved_state := controller.class_resources_to_dict()
	var ancestry: Dictionary = saved_state.get(CombatController.ANCESTRY_SAVE_KEY, {})
	assert_dict(ancestry.get("build", {}) as Dictionary).is_not_empty()
	controller.restore_class_resources(saved_state)
	_guard_until_hit(controller, ally, 1)
	assert_int(ally.hp).is_equal(0)


func test_grim_resolve_refuses_the_first_imposition_and_quiet_ears_every_mute() -> void:
	var resolute := _member("resolute", [])
	resolute.perk_ids = PackedStringArray([GeneralPerks.GRIM_RESOLVE])
	var quiet := _member("quiet", [CharacterTraits.QUIET_EARS])
	var controller := _controller([resolute, quiet], &"build-impose")
	var enemy_id := controller.enemies[0].combat_id
	var first: Dictionary = controller._imposition_refused(controller.allies[0], BuildEffects.IMPOSITION_WEIGHTED, enemy_id)
	assert_str(str(first.get("reason", ""))).is_equal("grim_resolve")
	assert_dict(controller._imposition_refused(controller.allies[0], BuildEffects.IMPOSITION_MUTED, enemy_id)).is_empty()
	for attempt in 2:
		var muted: Dictionary = controller._imposition_refused(controller.allies[1], BuildEffects.IMPOSITION_MUTED, enemy_id)
		assert_str(str(muted.get("reason", ""))).is_equal("quiet_ears")
	assert_dict(controller._imposition_refused(controller.allies[1], BuildEffects.IMPOSITION_WEIGHTED, enemy_id)).is_empty()


func test_thin_souled_spells_cost_one_breath_less_never_below_one() -> void:
	var thin := _member("thin", [CharacterTraits.THIN_SOULED])
	var controller := _controller([thin, _member("plain", [])], &"build-breath")
	assert_int(controller._breath_cost_for(controller.allies[0], 3)).is_equal(2)
	assert_int(controller._breath_cost_for(controller.allies[0], 1)).is_equal(1)
	assert_int(controller._breath_cost_for(controller.allies[1], 3)).is_equal(3)


## Owner item 89 (a): an ambushed fight opens with every enemy's charge bar full, so they act
## before anyone in the party, and says so in the log. The flag is spent by the one start.
func test_an_ambush_opens_with_the_enemies_charged_and_acting_first() -> void:
	for ambushed: bool in [false, true]:
		var events: Array[CombatEvent] = []
		var controller := _ct_controller(ambushed, events)
		var first_turn := ""
		for event: CombatEvent in events:
			if event.type in [&"turn_started", &"enemy_turn_started"]:
				first_turn = String(event.type)
				break
		var ambush_lines: Array[String] = []
		for event: CombatEvent in events:
			if event.type == &"ambush":
				ambush_lines.append(str(event.data.get("message", "")))
		if ambushed:
			assert_str(first_turn).is_equal("enemy_turn_started")
			assert_array(ambush_lines).is_equal([CombatController.AMBUSH_LINE])
		else:
			assert_str(first_turn).override_failure_message("the faster party leads a fair start").is_equal("turn_started")
			assert_array(ambush_lines).is_empty()
		assert_bool(controller.caught_unaware).is_false()


func _ct_controller(ambushed: bool, events: Array[CombatEvent]) -> CombatController:
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	# `set`, because #604 removes the property: every fight runs charge time there.
	rules.set("use_charge_time", true)
	var ally := BattleActor.new()
	ally.display_name = "Quick ally"
	ally.hp = 200
	ally.max_hp = 200
	ally.attack = 5
	ally.attributes = {"alacrity": 5}
	ally.source_member = _member("quick", [])
	ally.source_member.attributes = {"alacrity": 5}
	var enemy := BattleActor.new()
	enemy.display_name = "Waiting enemy"
	enemy.hp = 200
	enemy.max_hp = 200
	enemy.attack = 1
	var controller := CombatController.new()
	controller.configure(CombatActionCatalog.all(), BattlefieldModel.create_default(rules), rules)
	controller.event_emitted.connect(func(event: CombatEvent) -> void: events.append(event))
	controller.caught_unaware = ambushed
	var allies: Array[BattleActor] = [ally]
	var enemies: Array[BattleActor] = [enemy]
	controller.start(allies, enemies, &"build-ambush")
	_controllers.append(controller)
	return controller


## Guards the ally's turns until its HP drops below `below`; true once it has.
func _guard_until_hit(controller: CombatController, ally: BattleActor, below: int) -> bool:
	for step in 30:
		if ally.hp < below or controller.state == CombatController.State.FINISHED:
			break
		if not bool(controller.submit_action(&"guard").get("allowed", false)):
			controller.end_turn()
	return ally.hp < below


func _seat(grid: GridBattlefieldModel, actor: BattleActor, cell: Vector2i) -> void:
	var moved: Dictionary = grid.displace(actor, cell)
	assert_bool(bool(moved.get("allowed", false)) or grid.cell_of(actor) == cell).override_failure_message(str(moved)).is_true()


func _member(id: String, traits: Array) -> PartyMember:
	var member := PartyMember.new()
	member.id = "build-%s" % id
	member.display_name = id.capitalize()
	member.class_id = "ironbrand"
	member.attributes = {"alacrity": 3, "muster": 3, "grit": 3}
	member.traits = PackedStringArray(traits)
	return member


func _controller(members: Array, battle_id: StringName) -> CombatController:
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	rules.set("use_charge_time", false)
	var tile_set := TileSet.new()
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(Image.create(64, 32, false, Image.FORMAT_RGBA8))
	source.texture_region_size = Vector2i(64, 32)
	source.create_tile(Vector2i.ZERO)
	tile_set.add_source(source, 0)
	var ground := auto_free(TileMapLayer.new()) as TileMapLayer
	ground.tile_set = tile_set
	for x: int in 6:
		ground.set_cell(Vector2i(x, 0), 0, Vector2i.ZERO)
	var grid := GridBattlefieldModel.new()
	grid.configure(rules)
	grid.build_grid(ground)
	var allies: Array[BattleActor] = []
	for member: PartyMember in members:
		var ally := BattleActor.new()
		ally.display_name = member.display_name
		ally.hp = 200
		ally.max_hp = 200
		ally.attack = 12
		ally.source_member = member
		ally.attributes = member.attributes.duplicate()
		allies.append(ally)
	var enemy := BattleActor.new()
	enemy.display_name = "Build target"
	enemy.hp = 200
	enemy.max_hp = 200
	enemy.attack = 5
	var action := CombatAction.make(&"build-strike", "Build strike", CombatAction.Kind.ATTACK)
	action.ct_cost = 30
	action.target_profile = &"ranged"
	var actions := CombatActionCatalog.all()
	actions.append(action)
	var controller := CombatController.new()
	controller.configure(actions, grid, rules)
	var enemies: Array[BattleActor] = [enemy]
	controller.start(allies, enemies, battle_id)
	_controllers.append(controller)
	return controller
