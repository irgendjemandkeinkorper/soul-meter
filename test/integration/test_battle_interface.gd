extends GdUnitTestSuite

## Written in square cells and square distances on a made-up board, so it pins the square grid
## (hex slice H3b; test/helpers/grid_mode.gd names the hex counterparts).
const GridMode := preload("res://test/helpers/grid_mode.gd")
var _grid_before: Variant


func before() -> void:
	_grid_before = GridMode.use_squares()


func after() -> void:
	GridMode.restore(_grid_before)


func test_battle_interface_renders_all_six_regions_from_scripted_state() -> void:
	var runner := scene_runner("res://ui/hud/battle_interface.tscn")
	var interface := runner.scene() as BattleInterface
	var event := CombatEvent.new()
	event.type = &"battle_snapshot"
	event.data = {"snapshot": {
		"active_unit": {"id": "sera", "name": "Sera", "hp": 31, "max_hp": 40, "element_id": "zhur", "ct": 88, "speed": 9, "height": 1, "facing": "ne"},
		"tiles": [{"x": 0, "y": 0, "height_delta": 2, "charge_element_id": "zhur", "charge_level": 2, "element_color": "#7BDFF2"}],
		"weather": {"element_id": "luth", "tick": 7, "gains": "luth", "drains": "khash"},
	}}
	interface.consume_event(event)
	await runner.simulate_frames(1)

	# One bar, both modes (owner 2026-11-01): the plate rides in the CombatBar, the strip
	# holds the turn order and the weather chip, and the forecast panel sits in the popover.
	for node_name: String in [
		"ActiveUnitPlate", "Stage", "WeatherChip", "ActTargetPanel", "TurnTimeline",
		"CombatBar", "TurnStrip", "TacticalPopover",
	]:
		assert_object(runner.find_child(node_name, true, false)).is_not_null()
	assert_object(runner.find_child("HotbarSoulGauge", true, false)).override_failure_message(
		"the soul gauge belongs to the field HUD bar, not the interface"
	).is_null()
	assert_str((runner.find_child("HP", true, false) as Label).text).contains("31")
	assert_int((runner.find_child("Stage", true, false) as BattleStageRegion).rendered_tile_count()).is_equal(1)
	assert_str((runner.find_child("Value", true, false) as Label).text).contains("LUTH")


func test_region_e_renders_additive_ap_round_snapshot_payload() -> void:
	var runner := scene_runner("res://ui/hud/battle_interface.tscn")
	var interface := runner.scene() as BattleInterface
	var event := CombatEvent.new()
	event.type = &"battle_snapshot"
	event.data = {"snapshot": {
		"scheduler_mode": "ap_round",
		"turn_order": [
			{
				"actor_id": &"ally-0",
				"display_name": "Vex",
				"scheduler_mode": &"ap_round",
				"ap_remaining": 2,
				"max_ap": 4,
				"acted": false,
				"pending": true,
				"active": true,
			},
			{
				"actor_id": &"enemy-0",
				"display_name": "Wight",
				"scheduler_mode": &"ap_round",
				"ap_remaining": 0,
				"max_ap": 3,
				"acted": true,
				"pending": false,
				"active": false,
			},
		],
	}}
	interface.consume_event(event)
	await runner.simulate_frames(1)

	var timeline := runner.find_child("TurnTimeline", true, false) as CTTimelineRegion
	assert_int(timeline.marker_count()).is_equal(2)
	assert_str(timeline.marker_text(0)).contains("ACTIVE")
	assert_str(timeline.marker_text(0)).contains("●●○○")
	assert_str(timeline.marker_text(1)).contains("ACTED")
	# The strip highlights the active actor and nobody else.
	assert_bool(timeline.marker_is_active(0)).is_true()
	assert_bool(timeline.marker_is_active(1)).is_false()


## Owner 2026-11-01: the breakdown (tactical data, accuracy/power breakdown, attunement)
## is one popover, closed by default, fed by the same event stream, opened by the bar's
## button or the `combat_breakdown` key.
func test_breakdown_popover_is_closed_by_default_and_fed_by_the_interface_event_stream() -> void:
	var runner := scene_runner("res://ui/hud/battle_interface.tscn")
	var interface := runner.scene() as BattleInterface
	var tactical := interface.tactical_data
	assert_object(tactical).is_not_null()
	assert_bool(interface.breakdown_visible()).is_false()
	assert_bool(tactical.is_visible_in_tree()).is_false()
	var event := CombatEvent.new()
	event.type = &"action_resolved"
	event.data = {"snapshot": {"balance": -35, "allies": [], "enemies": []}}
	interface.consume_event(event)
	await runner.simulate_frames(1)
	var balance := tactical.find_child("BalanceValue", true, false) as Label
	assert_str(balance.text).contains("-35")
	assert_bool(interface.toggle_breakdown()).is_true()
	assert_bool(tactical.is_visible_in_tree()).is_true()
	assert_bool(interface.act_target_panel.is_visible_in_tree()).is_true()
	assert_bool(interface.toggle_breakdown()).is_false()
	assert_bool(tactical.is_visible_in_tree()).is_false()
	# The key (B, `combat_breakdown`) toggles it too.
	assert_bool(InputMap.has_action(&"combat_breakdown")).is_true()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_B
	key.keycode = KEY_B
	key.pressed = true
	assert_bool(InputMap.event_is_action(key, &"combat_breakdown")).is_true()
	get_tree().root.push_input(key)
	await runner.simulate_frames(1)
	assert_bool(interface.breakdown_visible()).is_true()
	get_tree().root.push_input(key)
	await runner.simulate_frames(1)
	assert_bool(interface.breakdown_visible()).is_false()
	# The bar's toggle mirrors the popover.
	var button := interface.combat_bar.get("_breakdown_button") as Button
	button.pressed.emit()
	assert_bool(interface.breakdown_visible()).is_true()
	assert_bool(button.button_pressed).is_true()
	button.pressed.emit()
	assert_bool(interface.breakdown_visible()).is_false()


func test_production_field_hud_instantiates_the_interface_over_the_field() -> void:
	var source := FileAccess.get_file_as_string("res://ui/hud/field_hud.gd")
	assert_str(source).contains("battle_interface.tscn")
	assert_str(source).contains("Battle.combat_event.connect(battle_interface.consume_event)")
	# GameFlow grows the field HUD's bar; it opens the standalone shell only without a field.
	var flow := FileAccess.get_file_as_string("res://ui/flow/game_flow.gd")
	assert_str(flow).contains("hud.enter_combat(field)")
	assert_str(flow).contains("hud.exit_combat()")


func test_dorthkor_grid_battle_uses_its_authored_environment_background() -> void:
	var runner := scene_runner("res://ui/hud/battle_interface.tscn")
	var interface := runner.scene() as BattleInterface
	var event := CombatEvent.new()
	event.type = &"battle_started"
	event.data = {"snapshot": {
		"encounter_id": &"dorthkor-vanguard",
		"tiles": [{"x": 0, "y": 0, "height_delta": 0}],
		"allies": [{
			"id": &"ally-vex-0",
			"display_name": "Vex",
			"position": Vector2i.ZERO,
			"side": &"ally",
		}],
		"enemies": [{
			"id": &"enemy-gnaal-0",
			"display_name": "Gnaal Breach-Hound",
			"position": Vector2i.ONE,
			"side": &"enemy",
		}],
	}}
	interface.consume_event(event)
	await runner.simulate_frames(1)

	var stage := runner.find_child("Stage", true, false) as BattleStageRegion
	assert_str(stage.background_texture_path()).ends_with(
		"dorthkor-road-battlefield-v1.png"
	)


func test_cast_command_is_visible_and_submits_selected_target_through_interface() -> void:
	var cast := CombatActionCatalog.by_id(&"cast-seam")
	assert_object(cast).is_not_null()
	assert_bool(cast.player_available).is_true()
	assert_bool(cast.requires_enemy_target()).is_true()

	var rules := load("res://data/combat/combat_rules.tres") as CombatRules
	var grid := GridBattlefieldModel.new()
	grid.configure(rules)
	grid.build_grid(_two_cell_ground())
	var actor := _cast_actor("Caster", 30, 8)
	actor.breath = 2
	var target := _cast_actor("Target", 30, 1)
	var ability := AbilityDefinition.new()
	ability.id = "interface-cast"
	ability.element_id = &"zhur"
	ability.elements = [&"zhur"]
	ability.power = 8
	ability.breath_cost = 1
	actor.source_member = PartyMember.new()
	actor.source_member.id = "interface-caster"
	var tables := TacticalTables.new()
	tables.abilities[ability.id] = ability
	var loadout := UnitLoadout.create(actor.source_member.id)
	loadout.action_ability_ids = PackedStringArray([ability.id])
	tables.loadouts[loadout.unit_id] = loadout
	var controller := CombatController.new()
	controller.configure([cast], grid, rules, null, [ability], tables)
	controller.start([actor], [target], &"interface-cast")
	var runner := scene_runner("res://ui/hud/battle_interface.tscn")
	var interface := runner.scene() as BattleInterface
	interface.bind_controller(controller)
	interface.select_pointer_action(&"cast-seam", ability.id)
	var forecast := controller.forecast_action(cast, target, {"ability_id": ability.id})
	interface.act_target_panel.show_action_forecast(forecast, forecast["context"])
	interface._append_cast_forecast(cast, forecast)
	var forecast_text := interface.act_target_panel.forecast.text
	assert_str(forecast_text).contains(
		"BREATH %d · SOUL %d" % [int(forecast["breath_cost"]), int(forecast["soul_cost"])]
	)
	assert_int(forecast_text.count("FIZZLE")).is_equal(1)
	var hp_before := target.hp

	interface._on_pointer_pressed({"x": 1, "y": 0}, target.combat_id)

	assert_int(target.hp).is_less(hp_before)


## The bar arms Cast by action id alone; the click has to find the one ability it casts.
func test_a_field_click_casts_the_sole_loadout_ability() -> void:
	var cast := CombatActionCatalog.by_id(&"cast-seam")
	assert_object(cast).is_not_null()
	assert_bool(cast.player_available).is_true()
	assert_bool(cast.requires_enemy_target()).is_true()

	var rules := load("res://data/combat/combat_rules.tres") as CombatRules
	var grid := GridBattlefieldModel.new()
	grid.configure(rules)
	grid.build_grid(_two_cell_ground())
	var actor := _cast_actor("Caster", 30, 8)
	actor.breath = 2
	var target := _cast_actor("Target", 30, 1)
	var ability := AbilityDefinition.new()
	ability.id = "interface-cast"
	ability.element_id = &"zhur"
	ability.elements = [&"zhur"]
	ability.power = 8
	ability.breath_cost = 1
	actor.source_member = PartyMember.new()
	actor.source_member.id = "interface-caster"
	var tables := TacticalTables.new()
	tables.abilities[ability.id] = ability
	var loadout := UnitLoadout.create(actor.source_member.id)
	loadout.action_ability_ids = PackedStringArray([ability.id])
	tables.loadouts[loadout.unit_id] = loadout
	var controller := CombatController.new()
	controller.configure([cast], grid, rules, null, [ability], tables)
	controller.start([actor], [target], &"interface-cast")
	var runner := scene_runner("res://ui/hud/battle_interface.tscn")
	var interface := runner.scene() as BattleInterface
	interface.bind_controller(controller)
	interface.select_pointer_action(&"cast-seam")
	var hp_before := target.hp

	interface._on_pointer_pressed({"x": 1, "y": 0}, target.combat_id)

	assert_int(target.hp).is_less(hp_before)


## FR-102a: the forecast must never lie, and must not show the roll. Soul read 0 only when the
## spell was going to land, so the number gave the fizzle away and hid the stake.
func test_the_soul_forecast_is_the_same_whatever_the_fizzle_roll() -> void:
	var rules := load("res://data/combat/combat_rules.tres") as CombatRules
	var grid := GridBattlefieldModel.new()
	grid.configure(rules)
	grid.build_grid(_two_cell_ground())
	var actor := _cast_actor("Caster", 30, 8)
	actor.breath = 2
	var target := _cast_actor("Target", 30, 1)
	var stake := 0
	for element: String in ["zhur", "khor", "khash", "luth", "vekh", "sul", "mozh", "zhem"]:
		var risk := ElementMatrix.soul_on_failure(&"zhur", element)
		if risk > stake:
			stake = risk
			target.element_id = StringName(element)
	assert_int(stake).is_greater(0)
	var ability := AbilityDefinition.new()
	ability.id = "stake-cast"
	ability.element_id = &"zhur"
	ability.elements = [&"zhur"]
	ability.power = 8
	ability.breath_cost = 1
	actor.source_member = PartyMember.new()
	actor.source_member.id = "stake-caster"
	var tables := TacticalTables.new()
	tables.abilities[ability.id] = ability
	var loadout := UnitLoadout.create(actor.source_member.id)
	loadout.action_ability_ids = PackedStringArray([ability.id])
	tables.loadouts[loadout.unit_id] = loadout
	var cast := CombatActionCatalog.by_id(&"cast-seam")
	var controller := CombatController.new()
	controller.configure([cast], grid, rules, null, [ability], tables)
	controller.start([actor], [target], &"soul-stake")
	var costs := {}
	var stakes := {}
	var outcomes := {}
	# A fresh fight sits at full accord, where nothing can fizzle.
	var options := {"ability_id": ability.id, "fizzle": {"harmonic_accord": 40.0}}
	for seed_value in 200:
		controller.fight_seed = seed_value
		var forecast := controller.forecast_action(cast, target, options)
		costs[int(forecast.get("soul_cost", -1))] = true
		stakes[int(forecast.get("soul_on_fizzle", -1))] = true
		outcomes[bool(controller.query_action(cast, target, options).get("resolution", {}).get("fizzled", false))] = true

	assert_int(outcomes.size()).override_failure_message("the sweep must see both rolls").is_equal(2)
	assert_array(costs.keys()).is_equal([0])
	assert_array(stakes.keys()).is_equal([stake])


func test_aim_row_arms_a_location_and_submits_it_through_the_interface() -> void:
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	rules.use_charge_time = false
	var grid := GridBattlefieldModel.new()
	grid.configure(rules)
	grid.build_grid(_two_cell_ground())
	var action := CombatAction.make(&"aim-strike", "Aim strike", CombatAction.Kind.ATTACK, 0, 0, 0.0, 1)
	action.ct_cost = 30
	action.aim_profiles = preload("res://weftlumin/panels/models/combat_lab.gd").AIM_PROFILES.duplicate(true)
	var actor := _cast_actor("Aimer", 30, 8)
	var target := _cast_actor("Mark", 30, 1)
	target.anatomy = {
		"torso": {"display_name": "Torso", "exposed": true},
		"arm": {"display_name": "Shield arm", "exposed": false},
		"throat": {"display_name": "Throat", "exposed": true},
	}
	var controller := CombatController.new()
	var actions := CombatActionCatalog.all()
	actions.append(action)
	controller.configure(actions, grid, rules)
	controller.start([actor], [target], &"interface-aim")
	var runner := scene_runner("res://ui/hud/battle_interface.tscn")
	var interface := runner.scene() as BattleInterface
	interface.bind_controller(controller)
	var snapshot := CombatEvent.new()
	snapshot.type = &"battle_snapshot"
	snapshot.data = {"snapshot": controller.snapshot()}
	interface.consume_event(snapshot)
	await runner.simulate_frames(1)
	var panel := interface.act_target_panel

	# An action without authored aim profiles shows no aim row (strike now authors them,
	# task 11B, so guard is the unaimable control here).
	interface.select_pointer_action(&"guard")
	interface._on_tile_hovered({"x": 1, "y": 0})
	assert_bool(panel.aim_row.visible).is_false()

	# Hovering the mark with the aimed action offers every authored location; the covered
	# arm stays visible but disabled with the controller's reason.
	interface.select_pointer_action(&"aim-strike")
	interface._on_tile_hovered({"x": 1, "y": 0})
	assert_bool(panel.aim_row.visible).is_true()
	assert_int(panel.aim_row.get_child_count()).is_equal(4)
	assert_str(panel.aim_button(&"arm").text).is_equal("SHIELD ARM")
	assert_bool(panel.aim_button(&"arm").disabled).is_true()
	assert_str(panel.aim_button(&"arm").tooltip_text).is_equal("That location is not exposed.")
	assert_bool(panel.aim_button(&"throat").disabled).is_false()
	assert_bool(panel.aim_button(&"").disabled).is_false()
	var ordinary_text := panel.forecast.text
	assert_str(ordinary_text).not_contains("AIM THROAT")
	var target_preview := interface.stage.target_preview
	var preview_quote := target_preview.get_node("Column/Quote") as Label
	assert_bool(target_preview.visible).is_true()
	assert_str((target_preview.get_node("Column/TargetName") as Label).text).is_equal("Mark")
	assert_str(preview_quote.text).contains("ORDINARY · HIT")
	# Owner 2026-11-01: the hover tooltip carries name, HP, hit chance and the damage forecast.
	assert_str(preview_quote.text).contains("HP %d / %d" % [target.hp, target.max_hp])
	assert_str(preview_quote.text).contains("DMG")

	# Selection immediately quotes the inspected target and preserves keyboard focus.
	panel.aim_button(&"throat").grab_focus()
	var ap_before_preview := actor.action_points
	runner.simulate_action_pressed("ui_accept")
	await runner.simulate_frames(1)
	assert_str(String(interface.aim_location())).is_equal("throat")
	assert_bool(panel.aim_button(&"throat").has_focus()).is_true()
	assert_str(panel.aim_button(&"throat").text).is_equal("[THROAT]")
	assert_int(actor.action_points).is_equal(ap_before_preview)
	var aimed := controller.forecast_action(action, target, {"aim_location": "throat"})
	assert_str(preview_quote.text).contains("THROAT · HIT %d%% · %d DMG" % [
		int(aimed["resolution"]["accuracy_breakdown"]["effective_hit_chance"]), int(aimed["damage_on_hit"]),
	])
	# The map quote remains while keyboard focus is on the aim controls.
	assert_bool(target_preview.visible).is_true()
	assert_str(panel.accuracy_summary.text).contains("Aim: Throat -25 pp")
	assert_str(panel.accuracy_details.text).contains("Aim: Throat -25 pp")
	assert_str(panel.accuracy_details.text).contains("Final hit chance %d%%" % int(aimed["resolution"]["accuracy_breakdown"]["effective_hit_chance"]))
	# The panel lives in the breakdown popover, so its details are pinned open: no inner
	# "show details" toggle, and the full accuracy breakdown is the popover's content.
	assert_bool(panel.details_pinned).is_true()
	assert_bool(panel.aim_details.visible).is_false()
	assert_bool(panel.accuracy_details.visible).is_true()
	assert_bool(panel.accuracy_summary.visible).is_false()
	var injury_forecast: Dictionary = aimed["injury_forecast"]
	assert_str(panel.aim_title.text).is_equal("AIM THROAT")
	assert_str(panel.aim_stats.text).contains("COST %d AP" % int(aimed["ap_cost"]))
	assert_str(panel.aim_consequence.text).contains("INJURY %d%% ON HIT · %d%% OVERALL" % [
		int(injury_forecast["chance_on_hit"]), int(injury_forecast["overall_chance"]),
	])
	assert_bool(panel.forecast.visible).is_true()
	assert_int(actor.action_points).is_equal(ap_before_preview)
	# Hosted on the bar the armed location reads in the bar's bronze aim style.
	assert_str(panel.aim_button(&"throat").theme_type_variation).is_equal("HudAimButtonActive")

	# Pressing the mark submits the armed aim and pays the surcharged AP.
	var ap_before := actor.action_points
	interface._on_pointer_pressed({"x": 1, "y": 0}, target.combat_id)
	assert_int(actor.action_points).is_equal(ap_before - int(aimed["ap_cost"]))
	assert_int(int(aimed["ap_cost"])).is_equal(action.ap_cost + 1)

	# A visibility change mid-battle refreshes the forecast panel through the event stream.
	var before_text := panel.forecast.text
	var forecast_clear := panel.forecast_result()
	var visibility_event := CombatEvent.new()
	visibility_event.type = &"visibility_changed"
	visibility_event.data = {
		"forecast_context": controller.forecast_context(actor, target, action, {"aim_location": "throat"}),
	}
	action.target_profile = &"ranged"
	assert_bool(controller.configure_visibility(grid.cell_of(target), &"dim")["allowed"]).is_true()
	visibility_event.data["forecast_context"] = controller.forecast_context(actor, target, action, {"aim_location": "throat"})
	interface.consume_event(visibility_event)
	assert_str(panel.accuracy_summary.text).contains("Visibility: dim -10 pp")
	assert_str(panel.accuracy_details.text).contains("Visibility: dim -10 pp")
	assert_int(int(panel.forecast_result()["accuracy_breakdown"]["hit_chance"])).is_equal(int(forecast_clear["accuracy_breakdown"]["hit_chance"]) - 10)
	assert_str(panel.forecast.text).is_not_equal(before_text)

	# Cancel through the ordinary button, then re-arming a different action clears the row.
	panel.aim_button(&"").pressed.emit()
	assert_str(String(interface.aim_location())).is_equal("")
	assert_str(panel.aim_title.text).is_equal("ORDINARY ATTACK")
	assert_str(panel.aim_consequence.text).is_equal("NO INJURY EFFECT")
	panel.aim_button(&"throat").pressed.emit()
	interface.select_pointer_action(&"strike")
	assert_str(String(interface.aim_location())).is_equal("")
	assert_bool(panel.aim_row.visible).is_false()
	assert_bool(panel.aim_summary.visible).is_false()
	assert_bool(panel.accuracy_summary.visible).is_false()
	assert_bool(target_preview.visible).is_false()
	interface._on_tile_hovered({"x": 1, "y": 0})
	interface.select_aim(&"arm")
	assert_str(preview_quote.text).contains("SHIELD ARM · UNAVAILABLE")
	assert_bool(panel.accuracy_summary.visible).is_false()
	interface._on_pointer_cleared()
	assert_bool(target_preview.visible).is_false()
	interface.select_aim(&"throat")
	assert_bool(target_preview.visible).is_false()
	interface._on_tile_hovered({"x": 1, "y": 0})
	var resolved := CombatEvent.new()
	resolved.type = &"action_resolved"
	resolved.data = {"snapshot": controller.snapshot()}
	interface.consume_event(resolved)
	assert_bool(target_preview.visible).is_false()


func _cast_actor(name: String, hp: int, attack: int) -> BattleActor:
	var actor := BattleActor.new()
	actor.display_name = name
	actor.hp = hp
	actor.max_hp = hp
	actor.attack = attack
	actor.attributes = {&"edge": 2, &"pitch": 2}
	return actor


func _two_cell_ground() -> TileMapLayer:
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(64, 32)
	var image := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(image)
	source.texture_region_size = tile_set.tile_size
	source.create_tile(Vector2i.ZERO)
	tile_set.add_source(source, 0)
	var layer := auto_free(TileMapLayer.new()) as TileMapLayer
	layer.tile_set = tile_set
	layer.set_cell(Vector2i(0, 0), 0, Vector2i.ZERO)
	layer.set_cell(Vector2i(1, 0), 0, Vector2i.ZERO)
	return layer


## #281 G8: the cursor strip reads at HUD size and never prints an empty element slot.
func test_cursor_strip_omits_empty_fields_and_reads_at_heading_size() -> void:
	var runner := scene_runner("res://ui/hud/battle_interface.tscn")
	var interface := runner.scene() as BattleInterface
	var plain := {"x": 33, "y": 47, "height_delta": 0, "charge_element_id": "", "charge_level": 0, "note": ""}
	assert_str(interface.cell_readout(plain)).is_equal("(33,47) · HEIGHT 0")
	var charged := {"x": 1, "y": 2, "height_delta": 2, "charge_element_id": "zhur", "charge_level": 2, "note": "reeds"}
	assert_str(interface.cell_readout(charged)).is_equal("(1,2) · HEIGHT 2 · ZHUR 2 · reeds")
	interface._on_tile_selected(plain)
	assert_str(interface.cursor_readout.text).is_equal("(33,47) · HEIGHT 0")
	assert_str(String(interface.cursor_readout.theme_type_variation)).is_equal("HeadingLabel")


func test_the_cursor_line_leaves_with_the_fight() -> void:
	var runner := scene_runner("res://ui/hud/battle_interface.tscn")
	var interface := runner.scene() as BattleInterface
	interface._on_tile_selected({"x": 3, "y": 4, "height_delta": 0, "charge_element_id": "", "charge_level": 0, "note": ""})
	var ended := CombatEvent.new()
	ended.type = &"battle_finished"
	interface.consume_event(ended)
	assert_str(interface.cursor_readout.text).is_empty()


func test_the_plate_keeps_tactical_data_behind_breakdown_and_the_cursor_line_starts_empty() -> void:
	# Owner playtest 2026-11-02, "too busy without telling you much": the plate shows what a
	# turn spends (HP, AP, Breath, the class resource); Tempo, CT and facing, Aftertones and
	# attunement open with BREAKDOWN. No idle "CURSOR —" heading.
	var runner := scene_runner("res://ui/hud/battle_interface.tscn")
	await runner.simulate_frames(1)
	var interface := runner.scene() as BattleInterface
	var plate := interface.active_unit_plate
	for part: String in ["Tempo", "CT", "Aftertones", "Element"]:
		assert_bool((plate.find_child(part, true, false) as Control).visible).override_failure_message(
			"%s shows without BREAKDOWN" % part
		).is_false()
	for part: String in ["HP", "Breath", "Resource"]:
		assert_bool((plate.find_child(part, true, false) as Control).visible).is_true()
	assert_str(interface.cursor_readout.text).is_empty()

	interface.set_breakdown_visible(true)
	assert_bool(plate.details_visible()).is_true()
	assert_bool((plate.find_child("CT", true, false) as Control).visible).is_true()
	interface.set_breakdown_visible(false)
	assert_bool(plate.details_visible()).is_false()
