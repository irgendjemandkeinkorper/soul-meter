extends GdUnitTestSuite
## Wave 1 (Fallout 2 adoption): every command label carries its cost and the combat
## controls declare a prominent END TURN and a confirm for the Defining Strike. Since the
## one-bar presentation (owner 2026-11-01) those live on the field HUD's CombatBar, not on a
## separate battle screen.

const COMBAT_BAR_SCRIPT := "res://ui/hud/combat_bar.gd"


## Since the icon tiles (owner 2026-11-02, item 33 follow-up) the cost sits on the tile's badge
## and leads its hover card. It is the charge time every Chapter One fight runs (#655, #668); AP
## shows only under the AP round shim (#604).
func test_every_battle_command_label_includes_its_charge_time_cost() -> void:
	var saved: CombatController = Battle.controller
	Battle.controller = null
	var bar_script := load(COMBAT_BAR_SCRIPT) as GDScript
	var bar: Variant = bar_script.new()
	var action := CombatAction.new()
	action.display_name = "Measured Strike"
	action.ap_cost = 3

	var tile: Button = bar._command_tile(action)
	assert_str(tile.text).is_equal("MEASURED STRIKE")
	assert_str((tile.get_node("TileCost") as Label).text).is_equal("45 CT")
	assert_str(str(bar._card_for(action, "", "", {}, -1)["stats"])).starts_with("45 CT")
	tile.free()
	bar.free()
	Battle.controller = saved


func test_the_cost_label_follows_the_fight_s_scheduler() -> void:
	var saved: CombatController = Battle.controller
	var action := CombatAction.new()
	action.ap_cost = 3
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	var controller := CombatController.new()
	Battle.controller = controller

	rules.use_charge_time = true
	controller.scheduler = TurnScheduler.create_default(rules)
	assert_bool(controller.uses_charge_time()).is_true()
	assert_str(Battle.action_cost_text(action)).is_equal("%d CT" % rules.charge_cost_for(action))

	rules.use_charge_time = false
	controller.scheduler = TurnScheduler.create_default(rules)
	assert_bool(controller.uses_charge_time()).is_false()
	assert_str(Battle.action_cost_text(action)).is_equal("3 AP")
	Battle.controller = saved


func test_combat_bar_declares_prominent_end_turn_and_confirm_controls() -> void:
	var source := FileAccess.get_file_as_string(COMBAT_BAR_SCRIPT)
	assert_str(source).contains("EndTurnButton")
	assert_str(source).contains("Battle.end_turn")
	assert_str(source).contains("ConfirmDefiningStrike")
	assert_str(source).contains("Battle.use_defining_strike")
