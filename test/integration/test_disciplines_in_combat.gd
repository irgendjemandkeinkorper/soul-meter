extends GdUnitTestSuite
## Calling and measures S4: the three Combat Disciplines act in a fight through seams combat
## already has (DisciplineProfile; numbers PROVISIONAL, owner-decisions item 51). A unit with no
## member Discipline — enemies, authored companions — plays exactly as before.


func test_chordblade_footwork_prices_every_path_lower_and_reaches_further() -> void:
	var plain := _controller(_member(""))
	var footed := _controller(_member("chordblade"))
	var walker := footed.allies[0]
	assert_int(footed._injured_move_ct(walker, 30)).is_equal(24)
	assert_int(plain._injured_move_ct(plain.allies[0], 30)).is_equal(30)
	var labels: PackedStringArray = []
	for modifier: Dictionary in footed._move_cost_modifiers(walker):
		labels.append(str(modifier["label"]))
	assert_str(", ".join(labels)).contains("Chordblade footwork")
	assert_int(footed.reachable_for(walker).size()).is_greater(plain.reachable_for(plain.allies[0]).size())


func test_thamshaper_footing_counts_from_the_high_ground_both_ways() -> void:
	var plain := _controller(_member(""))
	var shaper := _controller(_member("thamshaper"))
	for controller: CombatController in [plain, shaper]:
		var grid := controller.battlefield as GridBattlefieldModel
		grid.set_elevation(grid.cell_of(controller.allies[0]) as Vector2i, 2)
	var up_plain := _chance(plain)
	var up_shaper := _chance(shaper)
	assert_int(up_shaper).is_equal(up_plain + 4)

	# A foe attacking up at a Thamshaper pays the same term.
	var defended := _controller(_member(""), _member("thamshaper"))
	var open := _controller(_member(""), _member(""))
	for controller: CombatController in [defended, open]:
		var grid := controller.battlefield as GridBattlefieldModel
		grid.set_elevation(grid.cell_of(controller.enemies[0]) as Vector2i, 2)
	assert_int(_chance(defended)).is_equal(_chance(open) - 4)
	assert_str(_labels(defended)).contains("Thamshaper footing (target)")


func test_a_hushwarden_hushes_the_cells_around_them_and_no_further() -> void:
	var controller := _controller(_member("hushwarden"))
	var grid := controller.battlefield as GridBattlefieldModel
	var warden_cell := grid.cell_of(controller.allies[0]) as Vector2i
	assert_bool(bool(controller._tile_context(warden_cell).get("hush", false))).is_true()
	assert_bool(bool(controller._tile_context(warden_cell + Vector2i(1, 0)).get("hush", false))).is_true()
	assert_bool(bool(controller._tile_context(warden_cell + Vector2i(3, 0)).get("hush", false))).is_false()
	# The board's own tile is never written.
	assert_bool(controller.tile_state_at(warden_cell).hush).is_false()
	var plain := _controller(_member(""))
	assert_bool(bool(plain._tile_context(warden_cell).get("hush", false))).is_false()


func test_a_hushwarden_field_taxes_a_caster_standing_in_it_the_warden_too() -> void:
	var controller := _controller(_member("hushwarden"))
	var grid := controller.battlefield as GridBattlefieldModel
	var warden := controller.allies[0]
	var warden_cell := grid.cell_of(warden) as Vector2i
	# The warden's own cell and the ring around it carry the tax; further out, none.
	assert_dict(controller._hush_tax_at(warden_cell)).is_equal({"fizzle_pp": 10, "soul": 1})
	assert_dict(controller._hush_tax_at(warden_cell + Vector2i(1, 0))).is_equal({"fizzle_pp": 10, "soul": 1})
	assert_dict(controller._hush_tax_at(warden_cell + Vector2i(3, 0))).is_empty()
	# The warden casting from their own field pays it: the context names the tax.
	var context := controller._positional_resolution_context(warden, controller.enemies[0])
	assert_dict(context.get("hush_tax", {})).is_equal({"fizzle_pp": 10, "soul": 1})
	var plain := _controller(_member(""))
	assert_dict(plain._positional_resolution_context(plain.allies[0], plain.enemies[0]).get("hush_tax", {})).is_empty()


func test_the_hush_tax_adds_ten_to_fizzle_and_shows_it() -> void:
	var context := _spell_context()
	var open := Resolution.resolve(context)
	context["hush_tax"] = {"fizzle_pp": 10, "soul": 1}
	var hushed := Resolution.resolve(context)
	assert_float(float(hushed["fizzle_percent"])).is_equal(minf(float(open["fizzle_percent"]) + 10.0, 100.0))
	assert_float(float(hushed["hush_fizzle_tax"])).is_equal(10.0)
	assert_float(float(open["hush_fizzle_tax"])).is_equal(0.0)
	# A pinned chance (Flamebinder's banked spend) stays pinned inside the field.
	context["fizzle_percent_override"] = 0.0
	var pinned := Resolution.resolve(context)
	assert_float(float(pinned["fizzle_percent"])).is_equal(0.0)
	assert_float(float(pinned["hush_fizzle_tax"])).is_equal(0.0)


func test_the_hush_tax_adds_one_soul_only_to_a_cast_that_already_costs_soul() -> void:
	var context := _spell_context()
	context["fizzle_percent_override"] = 0.0
	context["hush_tax"] = {"fizzle_pp": 10, "soul": 1}
	# Paid from Breath: no Soul, so no Soul tax.
	var paid := Resolution.resolve(context)
	assert_float(_soul_spent(paid)).is_equal(0.0)
	assert_int(int(paid["hush_soul_tax"])).is_equal(0)
	# Overreach: 3 Breath short costs 3 Soul, plus the field's 1.
	context["unit"]["breath"] = 0
	var overreach := Resolution.resolve(context)
	assert_float(_soul_spent(overreach)).is_equal(4.0)
	assert_int(int(overreach["hush_soul_tax"])).is_equal(1)
	# The gate asks for the taxed amount.
	context["soul_meter"] = 3.0
	var short := Resolution.resolve(context)
	assert_bool(bool(short["allowed"])).is_false()
	assert_str(str(short["message"])).is_equal("Requires 4 Soul after Breath.")


func test_the_hushwarden_summary_names_the_tax() -> void:
	assert_str(DisciplineProfile.summary("hushwarden")).contains("fizzles 10% more often").contains("pays 1 more Soul")


func test_the_live_forecast_carries_the_hush_tax_and_consonance() -> void:
	var member := _member("hushwarden")
	member.attributes = {"decorum": 5}
	var controller := _controller(member)
	var warden := controller.allies[0]
	warden.attributes = {"decorum": 5}
	var spell := CombatAction.make(&"hush-spell-test", "Hush spell test", CombatAction.Kind.ATTACK)
	spell.spell = true
	spell.ct_cost = 30
	spell.target_profile = &"ranged"
	var context := controller.forecast_context(warden, controller.enemies[0], spell)
	assert_dict(context.get("hush_tax", {})).is_equal({"fizzle_pp": 10, "soul": 1})
	assert_int(int((context["ability"] as Dictionary).get("consonance_bonus", 0))).is_equal(2)
	# A weapon attack from the same cell carries the field but no Consonance.
	var weapon := controller.forecast_context(warden, controller.enemies[0], controller.action_by_id(&"discipline-test"))
	assert_bool((weapon["ability"] as Dictionary).has("consonance_bonus")).is_false()


func test_an_enemy_without_a_member_has_no_discipline() -> void:
	var enemy := BattleActor.new()
	assert_str(DisciplineProfile.of(enemy)).is_empty()
	assert_array(DisciplineProfile.move_cost_modifiers(enemy)).is_empty()
	assert_int(DisciplineProfile.hush_radius(enemy)).is_equal(0)
	for id: String in ["chordblade", "thamshaper", "hushwarden"]:
		assert_str(DisciplineProfile.summary(id)).override_failure_message(id).starts_with("In a fight:")


func _chance(controller: CombatController) -> int:
	var forecast := controller.forecast_action(controller.action_by_id(&"discipline-test"), controller.enemies[0])
	return int(forecast["resolution"]["accuracy_breakdown"]["hit_chance"])


func _labels(controller: CombatController) -> String:
	var forecast := controller.forecast_action(controller.action_by_id(&"discipline-test"), controller.enemies[0])
	var labels: PackedStringArray = []
	for modifier: Dictionary in forecast["resolution"]["accuracy_breakdown"]["modifiers"]:
		labels.append(str(modifier["label"]))
	return " | ".join(labels)


func _member(discipline: String) -> PartyMember:
	var member := PartyMember.new()
	member.id = "discipline-%s" % discipline
	member.discipline = discipline
	return member


func _controller(ally_member: PartyMember, enemy_member: PartyMember = null) -> CombatController:
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	rules.use_charge_time = false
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
	var action := CombatAction.make(&"discipline-test", "Discipline test", CombatAction.Kind.ATTACK)
	action.ct_cost = 30
	action.target_profile = &"ranged"
	var actions := CombatActionCatalog.all()
	actions.append(action)
	var ally := BattleActor.new()
	ally.display_name = "Discipline ally"
	ally.hp = 200
	ally.max_hp = 200
	ally.attack = 12
	ally.source_member = ally_member
	var enemy := BattleActor.new()
	enemy.display_name = "Discipline target"
	enemy.hp = 200
	enemy.max_hp = 200
	enemy.source_member = enemy_member
	var controller := CombatController.new()
	controller.configure(actions, grid, rules)
	controller.start([ally], [enemy], &"discipline-test")
	return controller


func _spell_context() -> Dictionary:
	return {
		"battle_id": "hush-tax",
		"tick": 3,
		"seed": 11,
		"unit": {"id": "ally-0", "attack_scale": 1.0, "breath": 20, "harmony": 0},
		"ability": {"id": "note-khash", "element_id": "khash", "elements": ["khash"], "magnitude": "note", "power": 6, "is_spell": true, "breath_cost": 3},
		"target": {"id": "enemy-0", "hp": 30, "element_id": "luth", "height": 0, "attunements": {}},
		"soul_meter": 50.0,
		"fizzle": {"agreement_integrity": 80.0, "pitch": 3},
		"caster_context": {},
	}


func _soul_spent(result: Dictionary) -> float:
	for write: Dictionary in result.get("writes", []):
		if str(write.get("kind", "")) == "soul_meter":
			return -float(write.get("delta", 0.0))
	return 0.0
