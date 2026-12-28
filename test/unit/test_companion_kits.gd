extends GdUnitTestSuite
## The three Chapter 1 companions' Ancestry kits (owner item 53, ratified 2026-12-06; spec
## `docs/design/ancestry-inheritances-2026-12-01.md` §4): Ghorr (Wyneth Hallow-Tide), Orthos
## (Korrath Ninefold) and Snarlin (Maura Greyfen). Each carries Blood, Pattern and Signature.
## Kin is the player character's alone (2026-12-06 ruling), so a companion writes none.

## Written in square cells on a made-up board, so it pins the square grid
## (test/helpers/grid_mode.gd names the hex counterparts).
const GridMode := preload("res://test/helpers/grid_mode.gd")
const COMPANIONS := {
	"wyneth-hallow-tide": ["ghorr", "hold_the_door", "strain"],
	"korrath-ninefold": ["orthos", "double_tap", "vantage"],
	"maura-greyfen": ["snarlin", "another_face", "falsetto"],
}
const NO_FIZZLE := {"fizzle": {"harmonic_accord": 100.0, "pitch": 10}}
var _grid_before: Variant
var _reputation_before: Dictionary


func before() -> void:
	_grid_before = GridMode.use_squares()


func after() -> void:
	GridMode.restore(_grid_before)


func before_test() -> void:
	_reputation_before = Reputation.to_dict()


func after_test() -> void:
	Reputation.from_dict(_reputation_before)


# ─── The kits on the companions ─────────────────────────────────────────────


func test_the_companions_carry_their_peoples_kit_and_blood() -> void:
	var by_id := {}
	for candidate: PartyMember in GameState.recruitable_candidates():
		by_id[candidate.id] = candidate
	for companion_id: String in COMPANIONS:
		var row: Array = COMPANIONS[companion_id]
		var member: PartyMember = by_id[companion_id]
		assert_str(member.ancestry_id).is_equal(str(row[0]))
		assert_str(String(AncestryKits.signature_of(member))).is_equal(str(row[1]))
		assert_str(str(member.skill_tiers.get(str(row[2]), ""))).override_failure_message(companion_id).is_equal("trained")
		assert_object(AncestryKits.signature_action(AncestryKits.signature_of(member))).is_not_null()


func test_a_companion_saved_before_its_kit_gains_its_blood_on_load() -> void:
	var member := PartyMember.from_dict({
		"id": "korrath-ninefold", "race": "Orthos", "ancestry_id": "orthos", "culture_id": "",
		"skill_tiers": {"recall": "expert"},
	})
	assert_str(str(member.skill_tiers.get("vantage", ""))).is_equal("trained")
	assert_str(str(member.skill_tiers["recall"])).is_equal("expert")


func test_the_sheet_shows_a_companions_inheritance_without_kin() -> void:
	var expected := {
		"ghorr": ["Hold the Door", "Strain", "Scar-Banked"],
		"orthos": ["Double-Tap", "Vantage", "Steady Pulse"],
		"snarlin": ["Another Face", "Falsetto", "The Shape That Survives"],
	}
	for ancestry_id: String in expected:
		var lines := AncestryKits.inheritance_lines(ancestry_id, "", false)
		var parts: Array = lines.map(func(line: Dictionary) -> String: return str(line["part"]))
		assert_array(parts).override_failure_message(ancestry_id).contains_exactly(["Signature", "Blood", "Pattern"])
		var names: Array = lines.map(func(line: Dictionary) -> String: return str(line["name"]))
		assert_array(names).override_failure_message(ancestry_id).contains_exactly(expected[ancestry_id])
		for line: Dictionary in lines:
			assert_str(str(line["text"])).override_failure_message("%s %s" % [ancestry_id, line]).is_not_empty()
	# The ratified kit still names the Kin a player character of the people would bring.
	assert_str(str(AncestryKits.inheritance_lines("ghorr")[3]["name"])).is_equal("+10 Ironbrand Sentinels")
	assert_str(str(AncestryKits.inheritance_lines("orthos")[3]["name"])).is_equal("+10 the Registry")
	# Snarlin's Worn Face is a creation choice, not a prior: no Kin row either way.
	assert_int(AncestryKits.inheritance_lines("snarlin").size()).is_equal(3)


func test_a_companion_joining_the_party_writes_no_kin() -> void:
	var party_before := GameState.party.duplicate()
	Reputation.from_dict({})
	var joined: Array[PartyMember] = []
	for candidate: PartyMember in GameState.recruitable_candidates():
		if COMPANIONS.has(candidate.id):
			joined.append(candidate)
	GameState.set_party(joined)
	var ironbrand := Reputation.standing("ironbrand-sentinels")
	var registry := Reputation.standing("the-registry")
	var typed_before: Array[PartyMember] = []
	typed_before.assign(party_before)
	GameState.set_party(typed_before)
	assert_int(joined.size()).is_equal(3)
	assert_float(ironbrand).is_equal(0.0)
	assert_float(registry).is_equal(0.0)


func test_companion_attunements_relieve_their_element() -> void:
	for row: Array in [["ghorr", "khash"], ["orthos", "zhem"], ["snarlin", "vekh"]]:
		var member := PartyMember.new()
		member.ancestry_id = str(row[0])
		assert_float(AncestryKits.fizzle_relief(member, [row[1]])).override_failure_message(str(row)).is_equal(5.0)
		assert_float(AncestryKits.fizzle_relief(member, ["luth"])).is_equal(0.0)


func test_ghorr_take_ten_off_alacrity_checks_only() -> void:
	var ghorr := PartyMember.new()
	ghorr.ancestry_id = "ghorr"
	ghorr.attributes = {"alacrity": 5, "muster": 5}
	var plain := PartyMember.new()
	plain.attributes = {"alacrity": 5, "muster": 5}
	for skill: String in ["slip", "lilt", "tread"]:
		assert_float(SkillCheck.preview(skill, ghorr)).override_failure_message(skill).is_equal(SkillCheck.preview(skill, plain) - 10.0)
	# Strain reads Muster: no Ghorr modifier there.
	assert_float(SkillCheck.preview("strain", ghorr)).is_equal(SkillCheck.preview("strain", plain))


# ─── Ghorr: Hold the Door ───────────────────────────────────────────────────


func test_hold_the_door_forecasts_and_commits_and_takes_the_next_attack() -> void:
	# The enemy at (1, 1) reaches both; the Vael has the lower HP, so the threat score (#605) aims
	# the strike there.
	var battle := _battle(["vael", "", "ghorr", ""], [Vector2i(1, 1)])
	var controller: CombatController = battle["controller"]
	var guarded: BattleActor = battle["allies"][0]
	var warden: BattleActor = battle["allies"][1]
	guarded.hp -= 10
	var enemy: BattleActor = battle["enemies"][0]
	assert_bool(controller.end_turn()).is_true()
	assert_object(controller.active_actor()).is_same(warden)
	# The warden keeps the turn after the door, so the read intent below is taken before the strike.
	_keep_the_turn(controller, warden)
	var hold := controller.action_by_id(&"hold-the-door")
	assert_object(hold).is_not_null()
	assert_bool(hold.requires_ally_target()).is_true()
	assert_str(str(controller.query_action(hold, warden).get("blocked_by", ""))).is_equal("target")
	var forecast := controller.forecast_action(hold, guarded)
	assert_bool(bool(forecast.get("allowed", false))).override_failure_message(str(forecast)).is_true()
	var preview: Dictionary = forecast.get("signature_effect", {})
	assert_str(str(preview.get("guarded_id", ""))).is_equal(String(guarded.combat_id))
	var outcome := controller.submit_action(&"hold-the-door", guarded)
	assert_bool(bool(outcome.get("allowed", false))).override_failure_message(str(outcome)).is_true()
	assert_str(str(outcome.get("guarded_id", ""))).is_equal(str(preview["guarded_id"]))
	assert_str(str(controller.signature_state(warden)["door_for"])).is_equal(String(guarded.combat_id))
	# A read intent shows the strike landing on the warden.
	assert_bool(bool(controller.lock_enemy_intent(enemy.combat_id, warden.combat_id).get("allowed", false))).is_true()
	var intent := controller.shown_intent(enemy)
	assert_str(str(intent.get("target_id", ""))).is_equal(String(warden.combat_id))
	assert_str(str(intent.get("redirected_by", ""))).is_equal("Hold the Door")
	var events: Array[CombatEvent] = []
	controller.event_emitted.connect(func(event: CombatEvent) -> void: events.append(event))
	assert_bool(controller.end_turn()).is_true()
	var fired := 0
	var struck: Array[StringName] = []
	for event: CombatEvent in events:
		if event.type == &"signature_fired" and str(event.data.get("signature", "")) == "hold_the_door":
			fired += 1
		if event.type == &"action_resolved" and event.actor_id == enemy.combat_id:
			struck.append(event.target_id)
	assert_int(fired).is_equal(1)
	# The first strike aimed at the Vael lands on the Ghorr; any later strike this turn does not.
	assert_array(struck).is_not_empty()
	assert_str(String(struck[0])).is_equal(String(warden.combat_id))
	for later: StringName in struck.slice(1):
		assert_str(String(later)).is_equal(String(guarded.combat_id))
	# Spent: the door is closed and the Signature is used for the battle.
	assert_str(str(controller.signature_state(warden)["door_for"])).is_empty()
	assert_bool(bool(controller.signature_state(warden)["used"])).is_true()


func test_hold_the_door_needs_an_adjacent_ally() -> void:
	var battle := _battle(["ghorr", "", "vael", ""], [Vector2i(6, 1)], [Vector2i(0, 1), Vector2i(3, 1)])
	var controller: CombatController = battle["controller"]
	var far_ally: BattleActor = battle["allies"][1]
	var gate := controller.query_action(controller.action_by_id(&"hold-the-door"), far_ally)
	assert_str(str(gate.get("blocked_by", ""))).is_equal("blocked_by_range")
	assert_str(str(gate.get("message", ""))).contains("adjacent")


func test_hold_the_door_ends_at_the_wardens_next_turn() -> void:
	var battle := _battle(["ghorr", "", "vael", ""], [Vector2i(6, 2)])
	var controller: CombatController = battle["controller"]
	var warden: BattleActor = battle["allies"][0]
	var guarded: BattleActor = battle["allies"][1]
	assert_bool(bool(controller.submit_action(&"hold-the-door", guarded).get("allowed", false))).is_true()
	assert_object(controller.active_actor()).is_same(guarded)
	# Under charge time (#604) the turns before the warden's next one are as many as charge
	# brings; the door holds through every one of them.
	for step: int in 8:
		if controller.active_actor() == warden:
			break
		assert_str(str(controller.signature_state(warden)["door_for"])).is_equal(String(guarded.combat_id))
		assert_bool(controller.end_turn()).is_true()
	assert_object(controller.active_actor()).is_same(warden)
	assert_str(str(controller.signature_state(warden)["door_for"])).is_empty()


# ─── Orthos: Double-Tap ─────────────────────────────────────────────────────


func test_double_tap_brings_the_next_turn_thirty_charge_sooner() -> void:
	var battle := _battle(["orthos", ""], [Vector2i(5, 1)])
	var controller: CombatController = battle["controller"]
	var orthos: BattleActor = battle["allies"][0]
	assert_object(controller.active_actor()).is_same(orthos)
	var before := controller.scheduler.charge_of(orthos)
	var forecast := controller.forecast_action(controller.action_by_id(&"double-tap"))
	assert_bool(bool(forecast.get("allowed", false))).override_failure_message(str(forecast)).is_true()
	var preview: Dictionary = forecast.get("signature_effect", {})
	assert_int(int(preview.get("charge_sooner", 0))).is_equal(AncestryKits.DOUBLE_TAP_CT)
	assert_int(int(preview.get("charge_after", 0))).is_equal(before + 30)
	var outcome := controller.submit_action(&"double-tap")
	assert_bool(bool(outcome.get("allowed", false))).override_failure_message(str(outcome)).is_true()
	assert_int(int(outcome.get("ct_spent", -1))).is_equal(0)
	assert_int(int(outcome.get("charge_after", 0))).is_equal(int(preview["charge_after"]))
	assert_int(controller.scheduler.charge_of(orthos)).is_equal(before + 30)
	# A reaction for 0 AP: the Orthos keeps the turn.
	assert_object(controller.active_actor()).is_same(orthos)
	assert_str(str(controller.query_action(controller.action_by_id(&"double-tap")).get("blocked_by", ""))).is_equal("signature_spent")


# ─── Snarlin: Another Face ──────────────────────────────────────────────────


func test_another_face_hides_the_snarlin_from_enemies_beyond_one_tile() -> void:
	var battle := _battle(["snarlin", ""], [Vector2i(1, 1), Vector2i(5, 1)])
	var controller: CombatController = battle["controller"]
	var snarlin: BattleActor = battle["allies"][0]
	var near: BattleActor = battle["enemies"][0]
	var far: BattleActor = battle["enemies"][1]
	var thrust := controller.action_by_id(&"thrust")
	var strike := controller.action_by_id(&"strike")
	assert_str(str(controller.query_action_for(far, thrust, snarlin).get("blocked_by", ""))).is_not_equal("another_face")
	var face := controller.action_by_id(&"another-face")
	var forecast := controller.forecast_action(face)
	assert_bool(bool(forecast.get("allowed", false))).override_failure_message(str(forecast)).is_true()
	var preview: Dictionary = forecast.get("signature_effect", {})
	assert_int(int(preview.get("until_round", 0))).is_equal(controller.round_number + 1)
	var outcome := controller.submit_action(&"another-face")
	assert_bool(bool(outcome.get("allowed", false))).override_failure_message(str(outcome)).is_true()
	assert_int(int(outcome.get("until_round", 0))).is_equal(int(preview["until_round"]))
	assert_bool(bool(controller.signature_state(snarlin)["another_face"])).is_true()
	var refused := controller.query_action_for(far, thrust, snarlin)
	assert_str(str(refused.get("blocked_by", ""))).is_equal("another_face")
	assert_str(str(refused.get("message", ""))).contains("Another Face")
	# An enemy within one tile still may.
	assert_str(str(controller.query_action_for(near, strike, snarlin).get("blocked_by", ""))).is_not_equal("another_face")


func test_another_face_ends_when_the_snarlin_attacks() -> void:
	var battle := _battle(["snarlin", ""], [Vector2i(1, 1), Vector2i(5, 1)])
	var controller: CombatController = battle["controller"]
	var snarlin: BattleActor = battle["allies"][0]
	var near: BattleActor = battle["enemies"][0]
	var far: BattleActor = battle["enemies"][1]
	controller.submit_action(&"another-face")
	var strike := controller.submit_action(&"strike", near)
	assert_bool(bool(strike.get("allowed", false))).override_failure_message(str(strike)).is_true()
	assert_bool(bool(controller.signature_state(snarlin)["another_face"])).is_false()
	assert_str(str(controller.query_action_for(far, controller.action_by_id(&"thrust"), snarlin).get("blocked_by", ""))).is_not_equal("another_face")


func test_another_face_lasts_until_the_end_of_the_next_round() -> void:
	var battle := _battle(["snarlin", ""], [Vector2i(6, 2)])
	var controller: CombatController = battle["controller"]
	var snarlin: BattleActor = battle["allies"][0]
	var used_in := controller.round_number
	controller.submit_action(&"another-face")
	_end_round(battle)
	assert_int(controller.round_number).is_equal(used_in + 1)
	assert_bool(bool(controller.signature_state(snarlin)["another_face"])).is_true()
	_end_round(battle)
	assert_bool(bool(controller.signature_state(snarlin)["another_face"])).is_false()


# ─── Patterns ───────────────────────────────────────────────────────────────


func test_scar_banked_takes_a_quarter_off_the_first_overreach_each_battle() -> void:
	var battle := _battle(["ghorr", ""], [Vector2i(1, 1)])
	var controller: CombatController = battle["controller"]
	var ghorr: BattleActor = battle["allies"][0]
	var enemy: BattleActor = battle["enemies"][0]
	ghorr.breath = 0
	var kindle := controller.action_by_id(&"kindle")
	var context := controller.forecast_context(ghorr, enemy, kindle)
	assert_float(float(context.get("overreach_discount", 0.0))).is_equal(0.25)
	context["soul_meter"] = 50.0
	context["fizzle_percent_override"] = 0.0
	var full_context := context.duplicate(true)
	full_context.erase("overreach_discount")
	var resolved := Resolution.resolve(context)
	var full := Resolution.resolve(full_context)
	assert_bool(bool(resolved.get("allowed", false))).override_failure_message(str(resolved.get("message", ""))).is_true()
	var paid := _soul_paid(resolved)
	var full_paid := _soul_paid(full)
	assert_int(full_paid).is_greater(0)
	assert_int(paid).is_equal(maxi(floori(full_paid * 0.75), 1))
	assert_bool(bool(resolved.get("overreach_discounted", false))).is_true()
	var note := controller._settle_signature_rolls(ghorr, [{"target": enemy, "resolution": resolved}])
	assert_str(note).contains("Scar-Banked")
	assert_bool(bool(controller.signature_state(ghorr)["scar_spent"])).is_true()
	# Once a battle.
	assert_bool(controller.forecast_context(ghorr, enemy, kindle).has("overreach_discount")).is_false()


func test_scar_banked_casts_forecast_and_commit_the_same_soul() -> void:
	var soul_before := GameState.soul_meter
	GameState.soul_meter = 50.0
	var battle := _battle(["ghorr", ""], [Vector2i(1, 1)])
	var controller: CombatController = battle["controller"]
	var ghorr: BattleActor = battle["allies"][0]
	var enemy: BattleActor = battle["enemies"][0]
	ghorr.breath = 0
	var kindle := controller.action_by_id(&"kindle")
	var forecast := controller.forecast_action(kindle, enemy, NO_FIZZLE)
	var first_paid := _soul_paid(forecast.get("resolution", {}))
	var outcome := controller.submit_action(&"kindle", enemy, NO_FIZZLE)
	var first_committed := roundi(50.0 - GameState.soul_meter)
	var after_first := GameState.soul_meter
	var second := controller.forecast_action(kindle, enemy, NO_FIZZLE)
	var second_paid := _soul_paid(second.get("resolution", {}))
	controller.submit_action(&"kindle", enemy, NO_FIZZLE)
	var second_committed := roundi(after_first - GameState.soul_meter)
	GameState.soul_meter = soul_before
	assert_bool(bool(outcome.get("allowed", false))).override_failure_message(str(outcome)).is_true()
	# Kindle is 3 Breath: the first overreach costs 2 Soul, the next the full 3.
	assert_int(first_paid).is_equal(2)
	assert_int(first_committed).is_equal(first_paid)
	assert_int(second_paid).is_equal(3)
	assert_int(second_committed).is_equal(second_paid)


func test_scar_banked_is_spent_by_a_cell_working_too() -> void:
	var soul_before := GameState.soul_meter
	GameState.soul_meter = 50.0
	var battle := _battle(["ghorr", ""], [Vector2i(6, 2)])
	var controller: CombatController = battle["controller"]
	var ghorr: BattleActor = battle["allies"][0]
	ghorr.breath = 0
	var options := {"cells": [{"x": 2, "y": 0}, {"x": 2, "y": 1}, {"x": 2, "y": 2}]}
	options.merge(NO_FIZZLE)
	var outcome := controller.submit_action(&"firebreak", null, options)
	var paid := roundi(50.0 - GameState.soul_meter)
	GameState.soul_meter = soul_before
	assert_bool(bool(outcome.get("allowed", false))).override_failure_message(str(outcome)).is_true()
	# Firebreak is 12 Breath: 25% off is 9.
	assert_int(paid).is_equal(9)
	assert_bool(bool(controller.signature_state(ghorr)["scar_spent"])).is_true()


func test_scar_banked_never_takes_an_overreach_below_one_soul() -> void:
	var context := {"overreach_discount": 0.25}
	assert_int(Resolution.discounted_overreach(1, context)).is_equal(1)
	assert_int(Resolution.discounted_overreach(3, context)).is_equal(2)
	assert_int(Resolution.discounted_overreach(8, context)).is_equal(6)
	assert_int(Resolution.discounted_overreach(8, {})).is_equal(8)


func test_steady_pulse_keeps_tempo_from_enemy_effects_only() -> void:
	var battle := _battle(["orthos", "", "vael", ""], [Vector2i(5, 1)])
	var controller: CombatController = battle["controller"]
	var orthos: BattleActor = battle["allies"][0]
	var friend: BattleActor = battle["allies"][1]
	var enemy: BattleActor = battle["enemies"][0]
	orthos.tempo = 3
	var lower := {"writes": [{"kind": "tempo", "target_id": String(orthos.combat_id), "after": 1}]}
	controller._apply_resolution_writes(enemy, orthos, lower)
	assert_int(orthos.tempo).is_equal(3)
	var raise := {"writes": [{"kind": "tempo", "target_id": String(orthos.combat_id), "after": 4}]}
	controller._apply_resolution_writes(enemy, orthos, raise)
	assert_int(orthos.tempo).is_equal(4)
	controller._apply_resolution_writes(friend, orthos, lower)
	assert_int(orthos.tempo).is_equal(1)
	# Another people's Tempo still falls to an enemy.
	friend.tempo = 3
	var lower_friend := {"writes": [{"kind": "tempo", "target_id": String(friend.combat_id), "after": 1}]}
	controller._apply_resolution_writes(enemy, friend, lower_friend)
	assert_int(friend.tempo).is_equal(1)


func test_the_shape_that_survives_negates_the_first_injury_each_battle() -> void:
	var battle := _battle(["snarlin", ""], [Vector2i(1, 1)])
	var controller: CombatController = battle["controller"]
	var snarlin: BattleActor = battle["allies"][0]
	var enemy: BattleActor = battle["enemies"][0]
	var wound := func() -> Dictionary:
		return {
			"allowed": true, "hit": true, "damage": 12, "ability_id": "enemy-strike",
			"writes": [{"kind": "hp", "target_id": String(snarlin.combat_id)}],
			"injury": {
				"id": "throat_cut", "location_id": "throat", "rolled": true, "min_damage": 1,
				"severity": "minor", "effects": {},
			},
			"injury_chance": {"hit": 80, "on_hit": 50, "overall": 40},
		}
	var first := controller._finalize_resolution_damage(wound.call(), snarlin, 0)
	assert_bool(bool(first["injury"].get("negated", false))).is_true()
	assert_bool(bool(first["injury"].get("applies", true))).is_false()
	var kinds: Array = (first["writes"] as Array).map(func(write: Dictionary) -> String: return str(write.get("kind", "")))
	assert_array(kinds).contains(["injury_negated"])
	assert_array(kinds).not_contains(["injury"])
	# The forecast says so, from the same finalized resolution.
	var shown := controller._injury_forecast(first, 12)
	assert_bool(bool(shown.get("negated", false))).is_true()
	assert_int(int(shown.get("overall_chance", -1))).is_equal(0)
	controller._apply_resolution_writes(enemy, snarlin, first)
	assert_bool(snarlin.injuries.is_empty()).is_true()
	assert_bool(bool(controller.signature_state(snarlin)["shape_spent"])).is_true()
	# Once a battle: the next wound lands.
	var second := controller._finalize_resolution_damage(wound.call(), snarlin, 0)
	assert_bool(bool(second["injury"].get("applies", false))).is_true()
	assert_bool(bool(second["injury"].get("negated", false))).is_false()


# ─── Mid-battle save ────────────────────────────────────────────────────────


func test_companion_kit_state_survives_a_mid_battle_restore() -> void:
	var battle := _battle(["ghorr", "", "snarlin", ""], [Vector2i(6, 2)])
	var controller: CombatController = battle["controller"]
	var ghorr: BattleActor = battle["allies"][0]
	var snarlin: BattleActor = battle["allies"][1]
	assert_bool(bool(controller.submit_action(&"hold-the-door", snarlin).get("allowed", false))).is_true()
	controller._scar_spent[String(ghorr.combat_id)] = true
	controller._shape_spent[String(snarlin.combat_id)] = true
	# Under charge time (#604) the door ends the Ghorr's turn and the Snarlin's comes next. She
	# keeps it, so the Ghorr's next turn does not close the door before the save.
	assert_object(controller.active_actor()).is_same(snarlin)
	_keep_the_turn(controller, snarlin)
	assert_bool(bool(controller.submit_action(&"another-face").get("allowed", false))).is_true()
	var expected_ghorr := controller.signature_state(ghorr)
	var expected_snarlin := controller.signature_state(snarlin)
	var saved := controller.class_resources_to_dict()
	assert_bool(saved.has(CombatController.ANCESTRY_SAVE_KEY)).is_true()
	controller._door_holds.clear()
	controller._another_face.clear()
	controller._scar_spent.clear()
	controller._shape_spent.clear()
	controller.restore_class_resources(saved)
	controller.restore_class_resources(saved)
	assert_dict(controller.signature_state(ghorr)).is_equal(expected_ghorr)
	assert_dict(controller.signature_state(snarlin)).is_equal(expected_snarlin)
	assert_str(str(expected_ghorr["door_for"])).is_equal(String(snarlin.combat_id))
	assert_bool(bool(expected_snarlin["another_face"])).is_true()


# ─── Helpers ────────────────────────────────────────────────────────────────


static func _soul_paid(resolved: Dictionary) -> int:
	for write: Dictionary in resolved.get("writes", []):
		if str(write.get("kind", "")) == "soul_meter":
			return roundi(-float(write.get("delta", 0.0)))
	return 0


## `people`: flat [ancestry_id, culture_id] pairs, one per ally. Allies stand at `ally_cells`
## (default (0, 1), then (0, 0)); the first ally is the fastest and acts first.
func _battle(people: Array, enemy_cells: Array, ally_cells: Array = []) -> Dictionary:
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	rules.base_action_points = 8
	var grid := GridBattlefieldModel.new()
	grid.configure(rules)
	grid.build_grid(_grid_ground())
	var cells := {}
	var allies: Array[BattleActor] = []
	var spots: Array = ally_cells if not ally_cells.is_empty() else [Vector2i(0, 1), Vector2i(0, 0)]
	for i: int in range(0, people.size(), 2):
		var ally := _actor("Kin %d" % allies.size(), 60, 12)
		ally.breath = 60
		ally.attributes = {"alacrity": 6 - allies.size()}
		ally.defining_effects = {"hit": true}
		ally.source_member = PartyMember.new()
		ally.source_member.id = "companion-test-%d" % allies.size()
		ally.source_member.patron = "Pazzah"
		ally.source_member.ancestry_id = str(people[i])
		ally.source_member.culture_id = str(people[i + 1])
		cells[ally] = spots[allies.size()]
		allies.append(ally)
	var enemies: Array[BattleActor] = []
	for cell: Vector2i in enemy_cells:
		var enemy := _actor("Dummy %d" % enemies.size(), 60, 0)
		enemy.attributes = {"alacrity": 1}
		enemies.append(enemy)
		cells[enemy] = cell
	assert_bool(grid.configure_initial_cells(cells)["allowed"]).is_true()
	var controller := CombatController.new()
	controller.configure(CombatActionCatalog.all(), grid, rules)
	controller.start(allies, enemies, &"companion-kits-test")
	return {"controller": controller, "allies": allies, "enemies": enemies, "rules": rules}


## Under charge time (#604) a round is a measure: ends turns until the next one begins, so its
## checkpoint has run. An ally the wait cap makes act guards, which attacks no one.
func _end_round(battle: Dictionary) -> void:
	var controller: CombatController = battle["controller"]
	var from := controller.round_number
	for step: int in 12:
		if controller.round_number != from:
			break
		if not controller.end_turn():
			assert_str(str(controller.last_refusal.get("blocked_by", ""))).is_equal("consecutive_wait_cap")
			assert_bool(bool(controller.submit_action(&"guard").get("allowed", false))).is_true()
		assert_int(controller.state).is_equal(CombatController.State.ALLY_TURN)
	assert_int(controller.round_number).is_equal(from + 1)


## Under charge time (#604) the driver plays the enemy's turn as soon as the ally's action
## resolves. Banked charge keeps the turn with the ally, as the AP round once did, so a test can
## look at the board between the ally's own actions.
func _keep_the_turn(controller: CombatController, actor: BattleActor) -> void:
	var state := controller.scheduler.to_dict()
	state["charge"][String(actor.combat_id)] = 200
	controller.scheduler.from_dict(state)


func _actor(name: String, hp: int, attack: int) -> BattleActor:
	var actor := BattleActor.new()
	actor.display_name = name
	actor.hp = hp
	actor.max_hp = hp
	actor.attack = attack
	actor.defense = 0
	return actor


## Seven by three cells, flat.
func _grid_ground() -> TileMapLayer:
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(64, 32)
	var image := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(image)
	source.texture_region_size = Vector2i(64, 32)
	source.create_tile(Vector2i.ZERO)
	tile_set.add_source(source, 0)
	var layer := auto_free(TileMapLayer.new()) as TileMapLayer
	layer.tile_set = tile_set
	for x: int in 7:
		for y: int in 3:
			layer.set_cell(Vector2i(x, y), 0, Vector2i.ZERO)
	return layer
