extends GdUnitTestSuite


func test_attack_summary_explains_target_balance_and_cost() -> void:
	var action := CombatAction.make(&"definition", "Defining Strike", CombatAction.Kind.ATTACK, 3, 25, 2.0)

	assert_str(action.summary()).is_equal("Enemy target · +25 Order · 30 CT + 2 Soul")


func test_defensive_summaries_explain_self_target_and_balance_effect() -> void:
	var guard := CombatAction.make(&"guard", "Guard", CombatAction.Kind.GUARD)
	var stabilize := CombatAction.make(&"stabilize", "Stabilize", CombatAction.Kind.STABILIZE)

	assert_str(guard.summary()).is_equal("Self · Reduces the next hit · 30 CT")
	assert_str(stabilize.summary()).is_equal(
		"Self · Pulls Balance 10 toward Equilibrium · 30 CT"
	)


## The card reads the action's own pull: Focus said 30 and pulled 5, Cast said 10 and pulled none.
func test_the_balance_text_is_the_actions_own_pull() -> void:
	var focus := CombatAction.make(&"focus-test", "Focus", CombatAction.Kind.STABILIZE)
	focus.center_pull = 5
	assert_str(focus.effect_text()).is_equal("Pulls Balance 5 toward Equilibrium")
	var cast := CombatAction.make(&"cast-test", "Cast", CombatAction.Kind.CAST)
	cast.center_pull = 0
	assert_str(cast.effect_text()).is_empty()
	assert_str(cast.summary()).is_equal("Enemy target · 30 CT")


func test_resolution_summary_explains_that_it_ends_the_encounter() -> void:
	var action := CombatAction.from_context_row(
		{"id": "release", "display_name": "Release", "outcome_id": "released", "soul_cost": 0.0}
	)

	# #668: summaries price charge time; a 0 AP resolution costs the minimum action charge.
	assert_str(action.summary()).is_equal("Encounter · Ends the encounter · 30 CT")
