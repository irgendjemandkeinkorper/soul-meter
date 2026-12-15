extends GdUnitTestSuite

const SharedStateSnapshot := preload("res://test/helpers/shared_state_snapshot.gd")
## Leak report 2026-12-09: the shared state this suite found, put back when it ends.
var _shared_state_at_start: Dictionary = {}

const BattleScript := preload("res://globals/battle.gd")

## Wave R: catalog boards are 7x5+ now and deploy melee at range. This suite
## characterizes authored outcomes/spoils/weaknesses, not grid tactics (those
## live in the Wave P suites and test_battlefield_authoring.gd), so its catalog
## encounters are pinned to the FR-105 zones hatch the same way
## test_combat_speech.gd pins its injected definition.
const ZONE_PINNED_ENCOUNTERS: Array[StringName] = [
	EncounterIds.BOG_WIGHT,
	EncounterIds.DORTHKOR_MUSTER,
]

var battle
var original_party: Array[PartyMember] = []
var original_soul := 0.0
var original_flags: Dictionary
var original_combat_knowledge: Dictionary
var original_reputation: Dictionary
var original_renown: Dictionary
var original_autosave_reason: String


func before_test() -> void:
	original_party = GameState.party.duplicate()
	original_soul = GameState.soul_meter
	original_flags = GameState.flags.duplicate(true)
	original_combat_knowledge = GameState.combat_knowledge.duplicate(true)
	original_reputation = Reputation.to_dict().duplicate(true)
	original_renown = Renown.to_dict().duplicate(true)
	original_autosave_reason = SaveGame._pending_autosave_reason
	GameState.flags.clear()
	GameState.combat_knowledge.clear()
	Reputation.from_dict({})
	Renown.from_dict({})
	SaveGame._pending_autosave_reason = ""
	EncounterCatalog.clear_runtime_encounters()
	for encounter_id: StringName in ZONE_PINNED_ENCOUNTERS:
		EncounterCatalog.definition(encounter_id)
		EncounterCatalog._definitions[String(encounter_id)]["battlefield"] = "zones"
	GameState.party.clear()
	GameState.party.append(_member("Vex", 20, 8, 2))
	GameState.party.append(_member("Serai", 16, 6, 1))
	GameState.soul_meter = 50.0
	battle = auto_free(BattleScript.new())


func after_test() -> void:
	GameState.party.clear()
	for member in original_party:
		GameState.party.append(member)
	GameState.soul_meter = original_soul
	GameState.flags = original_flags
	GameState.combat_knowledge = original_combat_knowledge
	Reputation.from_dict(original_reputation)
	Renown.from_dict(original_renown)
	SaveGame._pending_autosave_reason = original_autosave_reason
	EncounterCatalog.clear_runtime_encounters()
	for encounter_id: StringName in ZONE_PINNED_ENCOUNTERS:
		EncounterCatalog._definitions[String(encounter_id)].erase("battlefield")


func test_start_builds_the_whole_party() -> void:
	GameState.party[0].breath = 7
	battle.start(_enemy("Wight", 20, 4, 1))

	assert_int(battle.allies.size()).is_equal(2)
	assert_str(battle.current_ally().display_name).is_equal("Vex")
	assert_int(battle.allies[0].breath).is_equal(7)
	assert_int(battle.enemies.size()).is_equal(1)


func test_casting_ability_note_cost_comes_from_authored_data() -> void:
	var note := TacticalTables.shared().ability(&"note-khash")
	assert_object(note).is_not_null()
	assert_int(note.breath_cost).is_equal(3)


func test_battle_forecast_context_carries_encounter_integrity_override() -> void:
	assert_bool(EncounterCatalog.register_runtime_encounters({
		"forecast-integrity-test": {
			"agreement_integrity": 42.0,
			"battlefield": "zones",
			"enemies": [{
				"id": "integrity-target",
				"display_name": "Integrity Target",
				"max_hp": 20,
				"attack": 1,
				"defense": 1,
			}],
		},
	})).is_true()
	battle.start(&"forecast-integrity-test")

	var context: Dictionary = battle.forecast_context()

	assert_float(float(context["fizzle"]["agreement_integrity"])).is_equal(42.0)


## #604: charge time has no enemy round, so the turn order is the clock's, not "the party, then
## the enemy". The facade still hands every party member a turn, its current ally is always the
## clock's ready ally, and each enemy blow on the party lands for `calculate_damage`.
func test_each_party_member_gets_a_turn_and_enemy_blows_land_for_calculated_damage() -> void:
	battle.start(_enemy("Wight", 40, 4, 1))
	var controller: CombatController = battle.controller
	var wight: BattleActor = battle.enemies[0]
	var blows: Array[Dictionary] = []
	var hp_before := {}
	controller.event_emitted.connect(func(event: CombatEvent) -> void:
		if event.type != &"action_resolved" or event.actor_id != wight.combat_id:
			return
		for ally: BattleActor in battle.allies:
			if ally.combat_id == event.target_id and int(event.data.get("damage", 0)) > 0:
				blows.append({
					"ally": ally,
					"damage": int(event.data["damage"]),
					"expected": BattleScript.calculate_damage(wight, ally, 0, 0, battle.balance),
				})
	)
	for ally: BattleActor in battle.allies:
		hp_before[ally.combat_id] = ally.hp
	var acted: Array[String] = []
	for _step: int in 12:
		if battle.ended or (acted.size() == battle.allies.size() and not blows.is_empty()):
			break
		var acting: BattleActor = battle.current_ally()
		assert_object(acting).is_same(controller.active_actor())
		if not acted.has(acting.display_name):
			acted.append(acting.display_name)
		assert_bool(battle.use_action(BattleScript.ACTION_STRIKE)).is_true()

	assert_array(acted).contains_exactly_in_any_order(["Vex", "Serai"])
	assert_array(blows).is_not_empty()
	var taken := {}
	for blow: Dictionary in blows:
		assert_int(int(blow["damage"])).is_equal(int(blow["expected"]))
		var id: StringName = (blow["ally"] as BattleActor).combat_id
		taken[id] = int(taken.get(id, 0)) + int(blow["damage"])
	for ally: BattleActor in battle.allies:
		assert_int(ally.hp).is_equal(int(hp_before[ally.combat_id]) - int(taken.get(ally.combat_id, 0)))


func test_defining_strike_shifts_balance_without_an_unratified_soul_cost() -> void:
	battle.start(EncounterIds.BOG_WIGHT)
	# Wave 1 (fallout2-adoption-spec): a Defining Strike is a deliberate selection —
	# the facade no longer auto-picks the first discovered weakness.
	var weaknesses: Array[Dictionary] = battle.available_weaknesses()
	assert_array(weaknesses).is_not_empty()
	# Under charge time (#604) the Bog Wight can be ready before the party: its opening blows move
	# the Balance (to 18 on this clock) before the strike. Re-centre it, and keep the turn with the
	# striker so the Wight's reply cannot move it again, so the value read is the strike's own shift.
	battle.shift_balance(-battle.balance)
	_keep_the_turn(battle.controller, battle.current_ally())
	assert_bool(battle.use_defining_strike(StringName(weaknesses[0].get("id", "")))).is_true()

	assert_int(battle.balance).is_equal(25)
	assert_float(GameState.soul_meter).is_equal_approx(50.0, 0.001)


func test_mundane_actions_pull_balance_toward_center() -> void:
	battle.start(_enemy("Wight", 40, 4, 1))
	battle.shift_balance(-50)
	battle.use_action(BattleScript.ACTION_STRIKE)

	assert_int(battle.balance).is_equal(-40)


func test_extreme_balance_empowers_every_attacker_regardless_of_alignment() -> void:
	var attacker := BattleActor.new()
	attacker.attack = 7
	var target := BattleActor.new()
	target.defense = 2
	var extreme: Dictionary = {}
	for band: Dictionary in CombatIdentityCatalog.balance_bands():
		var effects: Variant = band.get("effects", {})
		if effects is Dictionary and int(effects.get("damage_bonus", 0)) > 0:
			extreme = band
			break
	attacker.apply_balance_band(StringName(extreme["id"]), extreme["effects"])
	var neutral_damage := attacker.attack + 2 - target.defense
	var order_damage := BattleScript.calculate_damage(
		attacker, target, 2, 25, int(extreme["minimum"])
	)
	var chaos_damage := BattleScript.calculate_damage(
		attacker, target, 2, -25, int(extreme["minimum"])
	)

	assert_int(order_damage).is_equal(neutral_damage + int(extreme["effects"]["damage_bonus"]))
	assert_int(chaos_damage).is_equal(order_damage)


func test_flee_commits_combat_hp_to_party() -> void:
	battle.start(_enemy("Wight", 40, 6, 1))
	battle.allies[0].breath = 4
	battle.use_action(BattleScript.ACTION_GUARD)
	battle.use_action(BattleScript.ACTION_STRIKE)
	battle.end_turn()
	battle.flee()

	# #605: the Wight strikes whom its threat score picks, not always the first member, so every
	# member's combat HP is checked, and someone must have taken the blow.
	var hurt := 0
	for index: int in battle.allies.size():
		assert_int(GameState.party[index].hp).is_equal(battle.allies[index].hp)
		if GameState.party[index].hp < GameState.party[index].max_hp:
			hurt += 1
	assert_int(hurt).override_failure_message("the Wight's blow was not committed to the party").is_greater(0)
	assert_int(GameState.party[0].breath).is_equal(4)
	assert_str(battle.last_result.outcome_id).is_equal("fled")
	assert_str(battle.last_result.cause).contains("withdraw")
	assert_float(Reputation.standing("ssae-seeders")).is_equal_approx(0.0, 0.001)


func test_defeat_records_authored_loss_consequence_once() -> void:
	battle.start(EncounterIds.BOG_WIGHT)
	battle._finish(BattleResult.State.DEFEAT, BattleScript.OUTCOME_DEFEAT)

	assert_str(battle.last_result.outcome_id).is_equal("defeat")
	assert_str(battle.last_result.cause).contains("still haunts")
	assert_float(Reputation.standing("ssae-seeders")).is_equal_approx(-3.0, 0.001)
	assert_str(GameState.get_flag("encounter_bog_wight_outcome")).is_equal("defeat")
	assert_bool(GameState.get_flag("encounter_bog_wight_defeat_consequence")).is_true()

	# A retry can still happen, but the authored loss must not compound forever.
	battle.start(EncounterIds.BOG_WIGHT)
	battle._finish(BattleResult.State.DEFEAT, BattleScript.OUTCOME_DEFEAT)
	assert_float(Reputation.standing("ssae-seeders")).is_equal_approx(-3.0, 0.001)


func test_non_story_encounter_uses_the_same_authored_outcome_path() -> void:
	battle.start(EncounterIds.BOG_WIGHT)
	battle.enemies[0].hp = 1
	_strike_until_ended(battle)

	assert_str(battle.last_result.outcome_id).is_equal("slain")
	assert_str(battle.last_result.cause).contains("grove margins")
	assert_float(Reputation.standing("ssae-seeders")).is_equal_approx(6.0, 0.001)


func test_victory_result_contains_deterministic_authored_spoils() -> void:
	battle.start(EncounterIds.BOG_WIGHT)
	battle._finish(BattleResult.State.VICTORY, &"slain")
	var first: Array[Dictionary] = battle.last_result.spoils.duplicate(true)

	GameState.flags.clear()
	battle.start(EncounterIds.BOG_WIGHT)
	battle._finish(BattleResult.State.VICTORY, &"slain")

	assert_array(first).is_not_empty()
	assert_array(battle.last_result.spoils).is_equal(first)


func test_player_can_select_between_multiple_living_enemies() -> void:
	var foes: Array[BattleActor] = [_enemy("Wight", 20, 4, 1), _enemy("Boar", 20, 4, 1)]
	battle.start(foes)
	assert_str(battle.current_target().display_name).is_equal("Wight")

	battle.select_next_enemy()
	battle.use_action(BattleScript.ACTION_STRIKE)

	assert_str(battle.current_target().display_name).is_equal("Boar")
	assert_int(foes[0].hp).is_equal(20)
	assert_int(foes[1].hp).is_less(20)


func test_weakness_list_expands_from_lore_and_prior_encounters() -> void:
	battle.start(EncounterIds.BOG_WIGHT)
	var first_encounter_count: int = battle.available_weaknesses().size()
	battle.start(EncounterIds.BOG_WIGHT)
	var prior_encounter_count: int = battle.available_weaknesses().size()

	GameState.combat_knowledge.clear()
	GameState.party[0].attributes["spark"] = 5
	battle.start(EncounterIds.BOG_WIGHT)
	var lore_count: int = battle.available_weaknesses().size()

	assert_int(prior_encounter_count).is_greater(first_encounter_count)
	assert_int(lore_count).is_equal(prior_encounter_count)


func test_bloodbellow_named_resolution_requires_order_and_spends_soul() -> void:
	battle.start(EncounterIds.DORTHKOR_MUSTER)
	var named := _action(battle, &"speak-muster-name")
	assert_bool(battle.can_use(named)).is_false()
	battle.shift_balance(50)

	assert_bool(battle.use_action(&"speak-muster-name")).is_true()
	assert_str(battle.last_result.outcome_id).is_equal("named")
	assert_float(GameState.soul_meter).is_equal_approx(47.0, 0.001)
	assert_str(GameState.get_flag("dorthkor_muster_outcome")).is_equal("named")


func test_bloodbellow_release_requires_an_enemy_round_and_equilibrium() -> void:
	battle.start(EncounterIds.DORTHKOR_MUSTER)
	var release := _action(battle, &"release-bound-soldier")
	assert_bool(battle.can_use(release)).is_false()
	battle.enemy_rounds = 1
	battle.balance = 0

	assert_bool(battle.use_action(&"release-bound-soldier")).is_true()
	assert_str(battle.last_result.outcome_id).is_equal("released")


func test_bloodbellow_zero_hp_records_conventional_slain_outcome() -> void:
	battle.start(EncounterIds.DORTHKOR_MUSTER)
	battle.enemies[0].hp = 1
	_strike_until_ended(battle)

	assert_str(battle.last_result.outcome_id).is_equal("slain")
	assert_str(GameState.get_flag("dorthkor_muster_cause")).contains("by force")


## Owner item 56 (a), 2026-12-11: a member downed in a won fight gets up at 1 HP; one still
## standing keeps the HP the fight left.
func test_a_member_downed_in_a_won_fight_stands_at_one_hp() -> void:
	battle.start(EncounterIds.BOG_WIGHT)
	battle.allies[0].hp = 0
	if battle.allies.size() > 1:
		battle.allies[1].hp = 7
	battle._finish(BattleResult.State.VICTORY, &"slain")

	assert_int(GameState.party[0].hp).is_equal(1)
	if battle.allies.size() > 1:
		assert_int(GameState.party[battle.allies[1].party_index].hp).is_equal(7)


func test_defeat_restores_half_health_without_story_resolution() -> void:
	battle.start(EncounterIds.DORTHKOR_MUSTER)
	for actor in battle.allies:
		actor.hp = 0
	battle._finish(BattleResult.State.DEFEAT, &"defeat")

	assert_int(GameState.party[0].hp).is_equal(10)
	assert_bool(GameState.get_flag("defeated_mustered_dead")).is_false()
	assert_float(Reputation.standing("ironbrand-sentinels")).is_equal(0.0)


## Owner item 67 (a), 2026-12-11: before the opening gauntlet is complete a lost fight in the
## Lower Trial Hall wakes the party at the hall's entry, not at Dom, so the tutorial stands.
func test_a_lost_fight_in_the_trial_hall_wakes_there_until_the_gauntlet_is_done() -> void:
	var hall := BattleScript.TRIAL_HALL_LOCATION_ID
	assert_object(LocationRegistry.by_id(hall)).is_not_null()
	assert_str(String(BattleScript.wake_for(hall))).is_equal(String(BattleResult.TRIAL_HALL_WAKE))
	var destination := GameFlow.wake_destination(BattleResult.TRIAL_HALL_WAKE)
	assert_str(str(destination["scene_path"])).is_equal(GameFlow.TRIAL_SCENE)
	assert_str(String(destination["spawn"])).is_equal("entry")

	GameState.set_flag(GameState.OPENING_GAUNTLET_COMPLETE_FLAG, true)
	assert_str(String(BattleScript.wake_for(hall))).is_equal(
		String(GameState.nearest_discovered_hub(hall))
	)
	# Elsewhere the wake is the nearest hub, gauntlet or not.
	GameState.set_flag(GameState.OPENING_GAUNTLET_COMPLETE_FLAG, false)
	assert_str(String(BattleScript.wake_for(&"dom"))).is_equal(
		String(GameState.nearest_discovered_hub(&"dom"))
	)


## SR7 touches ambient sessions only: an authored defeat keeps its own stake, takes no coin
## and names no wake hub.
func test_an_authored_defeat_keeps_its_own_stake_and_takes_no_coin() -> void:
	GameState.discover_fast_travel_hub(&"dom")
	GameState.set_gp(200)
	var events_before := Reputation.event_count()
	battle.start(EncounterIds.BOG_WIGHT)
	battle._finish(BattleResult.State.DEFEAT, &"defeat")

	assert_int(GameState.gp).is_equal(200)
	assert_int(battle.last_result.coin_lost).is_equal(0)
	assert_str(String(battle.last_result.wake_hub_id)).is_equal("")
	assert_int(Reputation.event_count()).is_equal(events_before + 1)
	assert_str(Reputation.history(1)[0].faction).is_equal("ssae-seeders")
	assert_float(Reputation.history(1)[0].delta).is_equal(-3.0)


## To-hit can whiff (#169/#98), so strike repeatedly — but budgeted, so a
## refused strike can never hang the whole suite (the Wave R lesson: an
## unbudgeted `while not battle.ended` assert loop spins forever on refusal).
func _strike_until_ended(target_battle) -> void:
	for _swing: int in 40:
		if target_battle.ended:
			return
		assert_bool(target_battle.use_action(BattleScript.ACTION_STRIKE)).is_true()
	assert_bool(target_battle.ended).override_failure_message(
		"battle did not end within 40 strikes"
	).is_true()


func _action(source, id: StringName) -> CombatAction:
	for action in source.available_actions():
		if action.id == id:
			return action
	return null


## Under charge time (#604) the driver plays the enemy's turn as soon as the ally's action
## resolves. Banked charge keeps the turn with the ally, as the AP round once did.
func _keep_the_turn(controller: CombatController, actor: BattleActor) -> void:
	var state := controller.scheduler.to_dict()
	state["charge"][String(actor.combat_id)] = 200
	controller.scheduler.from_dict(state)


func _member(name: String, hp: int, attack: int, defense: int) -> PartyMember:
	var member := PartyMember.new()
	member.display_name = name
	member.hp = hp
	member.max_hp = hp
	member.attack = attack
	member.defense = defense
	return member


func _enemy(name: String, hp: int, attack: int, defense: int) -> BattleActor:
	var actor := BattleActor.new()
	actor.display_name = name
	actor.hp = hp
	actor.max_hp = hp
	actor.attack = attack
	actor.defense = defense
	return actor

## #285 / game-identity ruling 9: XP comes from combat. Supersedes #98 D3
## (2026-08-24), which said levels come only from authored story milestones and
## never from kill XP.
func test_victory_awards_xp_to_the_party_and_reports_it() -> void:
	var strong := _enemy("Wight", 20, 4, 1)
	strong.attributes[&"grit"] = 3
	strong.attributes[&"muster"] = 3
	battle.start(strong)
	var before: int = GameState.party[0].xp

	battle._finish(BattleResult.State.VICTORY, &"slain")

	assert_int(battle.last_result.xp_awarded).override_failure_message(
		"a won fight paid no XP"
	).is_greater(0)
	assert_int(GameState.party[0].xp + GameState.party[0].level * Advancement.XP_BASE).override_failure_message(
		"the awarded XP never reached the party"
	).is_greater(before)


func test_a_tougher_enemy_pays_more_than_a_weaker_one() -> void:
	var weak := _enemy("Runt", 20, 4, 1)
	weak.attributes[&"grit"] = 1
	weak.attributes[&"muster"] = 1
	battle.start(weak)
	battle._finish(BattleResult.State.VICTORY, &"slain")
	var weak_award: int = battle.last_result.xp_awarded

	battle = auto_free(BattleScript.new())
	var tough := _enemy("Bloodbellow", 20, 4, 1)
	tough.attributes[&"grit"] = 5
	tough.attributes[&"muster"] = 4
	battle.start(tough)
	battle._finish(BattleResult.State.VICTORY, &"slain")

	assert_int(int(battle.last_result.xp_awarded)).override_failure_message(
		"a Bloodbellow paid no more than a runt"
	).is_greater(weak_award)


## Anti-farm. The award sits behind the same `already_resolved` guard the
## reputation write does, so walking out of a cleared encounter and back in pays
## nothing — otherwise the XP curve is decorative.
func test_re_entering_a_resolved_encounter_pays_no_xp() -> void:
	battle.start(EncounterIds.BOG_WIGHT)
	battle._finish(BattleResult.State.VICTORY, &"slain")
	assert_int(battle.last_result.xp_awarded).is_greater(0)

	battle = auto_free(BattleScript.new())
	battle.start(EncounterIds.BOG_WIGHT)
	battle._finish(BattleResult.State.VICTORY, &"slain")

	assert_int(battle.last_result.xp_awarded).override_failure_message(
		"an already-cleared encounter paid out again; the fight is farmable"
	).is_equal(0)


func test_losing_and_fleeing_pay_nothing() -> void:
	battle.start(_enemy("Wight", 20, 4, 1))
	battle._finish(BattleResult.State.DEFEAT, &"defeat")
	assert_int(battle.last_result.xp_awarded).is_equal(0)

	battle = auto_free(BattleScript.new())
	battle.start(_enemy("Wight", 20, 4, 1))
	battle._finish(BattleResult.State.FLED, &"fled")
	assert_int(battle.last_result.xp_awarded).override_failure_message(
		"running away paid the same as winning"
	).is_equal(0)



## SR10 (owner, 2026-11-08): a bypassed fight pays the same kill XP as winning it, once.
func test_a_bypassed_fight_pays_the_same_xp_as_winning_it_once() -> void:
	battle.start(EncounterIds.BOG_WIGHT)
	battle._finish(BattleResult.State.VICTORY, &"slain")
	var won_xp: int = battle.last_result.xp_awarded
	assert_int(won_xp).is_greater(0)

	for kind: StringName in BattleScript.BYPASS_KINDS:
		_fresh_party()
		GameState.flags.clear()
		var before := _lead_total_xp()
		var bypass: Dictionary = battle.award_bypass_xp(EncounterIds.BOG_WIGHT, kind)
		assert_bool(bool(bypass["allowed"])).override_failure_message(
			"the %s bypass was refused" % kind
		).is_true()
		assert_int(int(bypass["xp_awarded"])).override_failure_message(
			"the %s bypass paid a different amount than winning" % kind
		).is_equal(won_xp)
		assert_int(_lead_total_xp() - before).is_equal(won_xp)
		assert_str(str(bypass["cause"])).contains(String(kind))

		var again: Dictionary = battle.award_bypass_xp(EncounterIds.BOG_WIGHT, kind)
		assert_bool(bool(again["allowed"])).is_false()
		assert_str(str(again["blocked_by"])).is_equal("already_resolved")

		battle = auto_free(BattleScript.new())
		battle.start(EncounterIds.BOG_WIGHT)
		battle._finish(BattleResult.State.VICTORY, &"slain")
		assert_int(battle.last_result.xp_awarded).override_failure_message(
			"fighting an encounter the party already got past paid XP again"
		).is_equal(0)
		assert_int(_lead_total_xp() - before).is_equal(won_xp)


func test_a_won_fight_cannot_then_be_bypassed_for_more_xp() -> void:
	battle.start(EncounterIds.BOG_WIGHT)
	battle._finish(BattleResult.State.VICTORY, &"slain")
	var before := _lead_total_xp()

	var bypass: Dictionary = battle.award_bypass_xp(EncounterIds.BOG_WIGHT, &"talk")

	assert_bool(bool(bypass["allowed"])).is_false()
	assert_str(str(bypass["blocked_by"])).is_equal("already_resolved")
	assert_int(_lead_total_xp()).is_equal(before)


## Without a `defeated_flag` nothing could stop a second award, so the call refuses.
func test_a_bypass_without_a_once_only_guard_or_kind_is_refused() -> void:
	var before := _lead_total_xp()
	var unguarded: Dictionary = battle.award_bypass_xp(EncounterIds.PHASE2_DEMON, &"talk")
	assert_str(str(unguarded["blocked_by"])).is_equal("no_defeated_flag")
	var unknown_kind: Dictionary = battle.award_bypass_xp(EncounterIds.BOG_WIGHT, &"bribe")
	assert_str(str(unknown_kind["blocked_by"])).is_equal("unknown_bypass")
	var unknown_encounter: Dictionary = battle.award_bypass_xp(&"no-such-encounter", &"talk")
	assert_str(str(unknown_encounter["blocked_by"])).is_equal("unknown_encounter")
	assert_int(_lead_total_xp()).is_equal(before)
	assert_bool(GameState.flag_is_true(EncounterCatalog.defeated_flag(EncounterIds.BOG_WIGHT))).is_false()


## SR10 audit: talking a fight down in battle is already a VICTORY, so it pays the same.
func test_talking_a_fight_down_in_battle_pays_the_same_as_slaying_it() -> void:
	battle.start(EncounterIds.DORTHKOR_MUSTER)
	battle._finish(BattleResult.State.VICTORY, &"slain")
	var slain_xp: int = battle.last_result.xp_awarded

	_fresh_party()
	GameState.flags.clear()
	battle = auto_free(BattleScript.new())
	battle.start(EncounterIds.DORTHKOR_MUSTER)
	battle._finish(BattleResult.State.VICTORY, &"released")

	assert_int(slain_xp).is_greater(0)
	assert_int(battle.last_result.xp_awarded).is_equal(slain_xp)


func _fresh_party() -> void:
	GameState.party.clear()
	GameState.party.append(_member("Vex", 20, 8, 2))
	GameState.party.append(_member("Serai", 16, 6, 1))


func _lead_total_xp() -> int:
	var lead: PartyMember = GameState.party[0]
	var total := lead.xp
	for level in range(1, lead.level):
		total += Advancement.xp_for_next_level(level)
	return total


func test_serious_injuries_persist_past_every_finish_and_minor_ones_do_not() -> void:
	GameState.party[0].injuries = {"arm": _serious("arm-severed", "arm")}
	battle.start(_enemy("Wight", 40, 6, 1))
	assert_dict(battle.allies[0].injuries).is_equal({"arm": _serious("arm-severed", "arm")})
	battle.allies[0].injuries["throat"] = {"injury_id": "throat-bruised", "location_id": "throat", "severity": "minor", "effects": {}}
	battle.allies[1].injuries["throat"] = _serious("throat-crushed", "throat")
	battle.flee()
	assert_array(GameState.party[0].injuries.keys()).is_equal(["arm"])
	assert_dict(GameState.party[1].injuries).is_equal({"throat": _serious("throat-crushed", "throat")})

	battle = auto_free(BattleScript.new())
	battle.start(_enemy("Wight", 40, 6, 1))
	assert_dict(battle.allies[1].injuries).is_equal({"throat": _serious("throat-crushed", "throat")})
	battle._finish(BattleResult.State.DEFEAT, BattleScript.OUTCOME_DEFEAT)
	# Defeat revives at half HP; revival is not treatment.
	assert_int(GameState.party[1].hp).is_equal(8)
	assert_dict(GameState.party[1].injuries).is_equal({"throat": _serious("throat-crushed", "throat")})

	battle = auto_free(BattleScript.new())
	battle.start(_enemy("Wight", 1, 6, 1))
	battle._finish(BattleResult.State.VICTORY, &"slain")
	assert_dict(GameState.party[1].injuries).is_equal({"throat": _serious("throat-crushed", "throat")})
	assert_array(GameState.party[0].injuries.keys()).is_equal(["arm"])


static func _serious(injury_id: String, location: String) -> Dictionary:
	return {"injury_id": injury_id, "location_id": location, "severity": "serious", "effects": {}, "recovery": "untreated"}



func before() -> void:
	_shared_state_at_start = SharedStateSnapshot.capture()


func after() -> void:
	SharedStateSnapshot.restore(_shared_state_at_start)
