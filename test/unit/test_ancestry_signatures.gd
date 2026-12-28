extends GdUnitTestSuite
## Ancestry Signatures (owner item 53, step 2 of `docs/design/ancestry-inheritances-2026-12-01.md`):
## the once-a-battle command each Chapter 1 people carries, plus Vaerin's The Fading.

## Written in square cells on a made-up board, so it pins the square grid
## (test/helpers/grid_mode.gd names the hex counterparts).
const GridMode := preload("res://test/helpers/grid_mode.gd")
const SIGNATURE_ACTIONS := {
	"vael": &"noles-tense", "kaan": &"settle", "vaerin": &"greed-for-truth",
	"weftkin": &"palm-to-soil", "mirror-veil": &"mirrored-scars", "ash-bound": &"cinder-ink",
}
var _grid_before: Variant


func before() -> void:
	_grid_before = GridMode.use_squares()


func after() -> void:
	GridMode.restore(_grid_before)


# ─── Who may use a Signature ────────────────────────────────────────────────


func test_each_signature_is_offered_only_to_its_people() -> void:
	var kits := [
		["vael", "", "vael"], ["kaan", "", "kaan"], ["vaerin", "", "vaerin"],
		["weftkin", "", "weftkin"], ["kes-reth", "mirror-veil", "mirror-veil"],
		["kes-reth", "ash-bound", "ash-bound"],
	]
	for kit: Array in kits:
		var battle := _battle([kit[0], kit[1]], [Vector2i(1, 1)])
		var controller: CombatController = battle["controller"]
		var ally: BattleActor = battle["allies"][0]
		var enemy: BattleActor = battle["enemies"][0]
		# Give Mirrored Scars something to remove so only the people gate can refuse it.
		FireField.apply_burning(ally, enemy.combat_id)
		for owner: String in SIGNATURE_ACTIONS:
			var action := controller.action_by_id(SIGNATURE_ACTIONS[owner])
			assert_object(action).override_failure_message("missing %s" % owner).is_not_null()
			var gate := controller.query_action_for(ally, action, enemy)
			var blocked_by := str(gate.get("blocked_by", ""))
			if owner == kit[2]:
				assert_str(blocked_by).override_failure_message("%s refused its own %s: %s" % [kit, owner, gate]).is_not_equal("not_your_people")
				assert_bool(bool(gate.get("allowed", false))).override_failure_message("%s: %s" % [kit, gate]).is_true()
			else:
				assert_str(blocked_by).override_failure_message("%s offered %s" % [kit, owner]).is_equal("not_your_people")
		# A combatant with no people (every enemy) carries none.
		var settle := controller.action_by_id(&"settle")
		assert_str(str(controller.query_action_for(enemy, settle).get("blocked_by", ""))).is_equal("not_your_people")
	# The bar hides another people's Signature as "not in kit".
	assert_bool(CombatBar.NOT_IN_KIT.has(&"not_your_people")).is_true()


func test_the_bar_slots_a_signature_in_its_own_role_with_a_glyph() -> void:
	var settle := CombatActionCatalog.by_id(&"settle")
	assert_int(HotbarFill.slot_role(settle)).is_equal(HotbarFill.SlotRole.INHERITANCE)
	assert_str(CommandIcons.glyph_for(settle)).is_equal("guard")
	assert_str(settle.target_text()).is_equal("Self")
	assert_bool(CombatActionCatalog.by_id(&"greed-for-truth").requires_enemy_target()).is_true()
	assert_bool(settle.requires_enemy_target()).is_false()
	for action_id: StringName in SIGNATURE_ACTIONS.values():
		var action := CombatActionCatalog.by_id(action_id)
		assert_bool(ResourceLoader.exists(CommandIcons.COMMAND_ICON % CommandIcons.glyph_for(action))).is_true()
		# Not a chargen tile and not an autoplay pick: the kit preview skips PASS commands.
		assert_str(String(KitPreview.group_of(action, NullClassResource.new(), []))).is_empty()


func test_a_signature_is_spent_for_the_rest_of_the_battle() -> void:
	var battle := _battle(["kes-reth", "mirror-veil"], [Vector2i(5, 1)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["allies"][0]
	var enemy: BattleActor = battle["enemies"][0]
	FireField.apply_burning(ally, enemy.combat_id)
	assert_bool(bool(controller.submit_action(&"mirrored-scars").get("allowed", false))).is_true()
	FireField.apply_burning(ally, enemy.combat_id)
	var again := controller.query_action(controller.action_by_id(&"mirrored-scars"))
	assert_str(str(again.get("blocked_by", ""))).is_equal("signature_spent")
	_end_round(battle)
	again = controller.query_action(controller.action_by_id(&"mirrored-scars"))
	assert_str(str(again.get("blocked_by", ""))).is_equal("signature_spent")


# ─── Kaan: Settle ───────────────────────────────────────────────────────────


func test_under_charge_time_a_free_signature_keeps_the_turn() -> void:
	var battle := _battle(["kes-reth", "mirror-veil"], [Vector2i(5, 1)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["allies"][0]
	assert_object(controller.active_actor()).is_same(ally)
	FireField.apply_burning(ally, (battle["enemies"][0] as BattleActor).combat_id)
	var outcome := controller.submit_action(&"mirrored-scars")
	assert_bool(bool(outcome.get("allowed", false))).override_failure_message(str(outcome)).is_true()
	assert_int(int(outcome.get("ct_spent", -1))).is_equal(0)
	assert_object(controller.active_actor()).is_same(ally)
	assert_int(controller.state).is_equal(CombatController.State.ALLY_TURN)
	# A plain free pass is still refused, so a boxed-in enemy cannot loop.
	var pass_action := CombatAction.make(&"free-pass", "Pass", CombatAction.Kind.PASS, 0, 0, 0.0, 0)
	pass_action.ct_cost = 0
	assert_str(str(controller.scheduler.commit(ally, pass_action).get("blocked_by", ""))).is_equal("free_pass")


func test_under_charge_time_settle_costs_the_most_an_action_can() -> void:
	var battle := _battle(["kaan", ""], [Vector2i(6, 1)])
	var controller: CombatController = battle["controller"]
	var rules: CombatRules = battle["rules"]
	var outcome := controller.submit_action(&"settle")
	assert_bool(bool(outcome.get("allowed", false))).override_failure_message(str(outcome)).is_true()
	assert_int(int(outcome.get("ct_spent", 0))).is_equal(rules.maximum_action_ct_cost)
	assert_bool(bool(controller.signature_state(battle["allies"][0])["used"])).is_true()


func test_settle_spends_its_full_charge_and_holds_until_the_kaan_acts_again() -> void:
	var battle := _battle(["kaan", "", "vael", ""], [Vector2i(6, 1)])
	var controller: CombatController = battle["controller"]
	var kaan: BattleActor = battle["allies"][0]
	var other: BattleActor = battle["allies"][1]
	var enemy: BattleActor = battle["enemies"][0]
	assert_object(controller.active_actor()).is_same(kaan)
	var defense := kaan.effective_defense()
	var held: Variant = controller._actor_cell(kaan)
	var settled := controller.submit_action(&"settle")
	assert_bool(bool(settled.get("allowed", false))).override_failure_message(str(settled)).is_true()
	# Every AP, under charge time (#604): the most an action can cost.
	assert_int(int(settled.get("ct_spent", 0))).is_equal((battle["rules"] as CombatRules).maximum_action_ct_cost)
	assert_object(controller.active_actor()).is_same(other)
	assert_bool(bool(controller.signature_state(kaan)["settled"])).is_true()
	assert_int(kaan.effective_defense()).is_equal(defense + AncestryKits.SETTLE_DEFENSE)
	# No Imposition can be applied.
	var burning := controller._apply_burning(kaan, enemy.combat_id)
	assert_bool(bool(burning.get("applied", true))).is_false()
	assert_str(str(burning.get("reason", ""))).is_equal("settled")
	assert_bool(bool(controller._apply_exposed(kaan, enemy.combat_id, 1).get("applied", true))).is_false()
	assert_bool(bool(controller._apply_blinded(kaan, enemy.combat_id).get("applied", true))).is_false()
	assert_bool(bool(controller._apply_douse(other, kaan).get("soaked", true))).is_false()
	assert_dict(kaan.impositions).is_empty()
	# It cannot be moved: a landed shove leaves the Kaan where it stood.
	var shoved := controller._apply_effect_after_attack(
		enemy, kaan, controller.action_by_id(&"shove"), {"resolution": {"hit": true}}
	)
	assert_str(str(shoved.get("held", ""))).is_equal("settle")
	assert_that(controller._actor_cell(kaan)).is_equal(held)
	# The other ally's turns pass, the enemy acts, and the Kaan's own turn ends the hold.
	_end_turns_until(battle, kaan)
	assert_object(controller.active_actor()).is_same(kaan)
	assert_bool(bool(controller.signature_state(kaan)["settled"])).is_false()
	assert_int(kaan.effective_defense()).is_equal(defense)
	assert_bool(bool(controller._apply_burning(kaan, enemy.combat_id).get("applied", false))).is_true()


func test_settle_state_survives_a_mid_battle_restore_without_doubling() -> void:
	var battle := _battle(["kaan", "", "vael", ""], [Vector2i(6, 1)])
	var controller: CombatController = battle["controller"]
	var kaan: BattleActor = battle["allies"][0]
	var defense := kaan.effective_defense()
	controller.submit_action(&"settle")
	var saved := controller.class_resources_to_dict()
	assert_bool(saved.has(CombatController.ANCESTRY_SAVE_KEY)).is_true()
	controller.restore_class_resources(saved)
	controller.restore_class_resources(saved)
	assert_int(kaan.effective_defense()).is_equal(defense + AncestryKits.SETTLE_DEFENSE)
	assert_bool(bool(controller.signature_state(kaan)["used"])).is_true()


# ─── Vaerin: Greed for Truth ────────────────────────────────────────────────


func test_greed_for_truth_reads_an_enemy_and_aims_the_next_attack() -> void:
	var battle := _battle(["vaerin", ""], [Vector2i(1, 1), Vector2i(1, 0)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["allies"][0]
	var read: BattleActor = battle["enemies"][0]
	var other: BattleActor = battle["enemies"][1]
	read.element_id = &"mozh"
	ally.defining_effects.erase("hit")
	var strike := controller.action_by_id(Battle.ACTION_STRIKE)
	var before := Resolution.accuracy_breakdown(controller.forecast_context(ally, read, strike))
	assert_bool(bool(before["enabled"])).override_failure_message("the board must roll to hit").is_true()
	var other_before := Resolution.accuracy_breakdown(controller.forecast_context(ally, other, strike))
	# The Vaerin keeps the turn, so no enemy turn turns a facing between the two forecasts.
	_keep_the_turn(controller, ally)
	var outcome := controller.submit_action(&"greed-for-truth", read)
	assert_bool(bool(outcome.get("allowed", false))).override_failure_message(str(outcome)).is_true()
	assert_str(str(outcome.get("message", ""))).contains("Attunement: Mozh")
	var shown: Dictionary = outcome.get("read", {})
	assert_array(shown.get("resists", [])).is_not_empty()
	var after := Resolution.accuracy_breakdown(controller.forecast_context(ally, read, strike))
	assert_int(int(after["unclamped_chance"]) - int(before["unclamped_chance"])).is_equal(AncestryKits.GREED_TO_HIT)
	# Only the read enemy.
	var elsewhere := Resolution.accuracy_breakdown(controller.forecast_context(ally, other, strike))
	assert_int(int(elsewhere["unclamped_chance"])).is_equal(int(other_before["unclamped_chance"]))
	# The next attack on it uses the mark, hit or miss.
	controller.submit_action(Battle.ACTION_STRIKE, read)
	assert_str(str(controller.signature_state(ally)["greed_target"])).is_empty()


# ─── Weftkin: Palm to Soil ──────────────────────────────────────────────────


func test_palm_to_soil_tears_veils_and_wards_nearby_allies_from_flanking() -> void:
	var battle := _battle(["weftkin", "", "vael", ""], [Vector2i(2, 1), Vector2i(6, 2)], [Vector2i(0, 1), Vector2i(3, 1)])
	var controller: CombatController = battle["controller"]
	var weftkin: BattleActor = battle["allies"][0]
	var ward: BattleActor = battle["allies"][1]
	var behind: BattleActor = battle["enemies"][0]
	var veiled: BattleActor = battle["enemies"][1]
	LightField.apply_veiled(veiled, veiled.combat_id)
	# The enemy at (2, 1) stands at the warded ally's back.
	var grid := controller.battlefield as GridBattlefieldModel
	var from_behind := GridBattlefieldModel.facing_for_delta(Vector2i(2, 1) - Vector2i(3, 1))
	grid.set_facing(ward, GridBattlefieldModel.opposite_facing(from_behind))
	assert_str(String(controller._positional_terms(behind, ward)["positional_context"]["facing"]["id"])).is_equal("back")
	var outcome := controller.submit_action(&"palm-to-soil")
	assert_bool(bool(outcome.get("allowed", false))).override_failure_message(str(outcome)).is_true()
	assert_bool(LightField.is_veiled(veiled)).is_false()
	assert_array(outcome.get("revealed", [])).contains([String(veiled.combat_id), String(behind.combat_id)])
	assert_str(String(controller._positional_terms(behind, ward)["positional_context"]["facing"]["id"])).is_equal("front")
	assert_bool(controller._open_seam_angle_ok(behind, ward)).is_false()
	# The ward ends when the Weftkin's next turn begins.
	_end_turns_until(battle, weftkin)
	assert_object(controller.active_actor()).is_same(weftkin)
	assert_bool(bool(controller.signature_state(weftkin)["warding"])).is_false()


# ─── Kes'reth: Mirrored Scars, Cinder-Ink ───────────────────────────────────


func test_mirrored_scars_pays_hp_to_remove_an_imposition_for_no_ap() -> void:
	var battle := _battle(["kes-reth", "mirror-veil"], [Vector2i(5, 1)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["allies"][0]
	var enemy: BattleActor = battle["enemies"][0]
	var scars := controller.action_by_id(&"mirrored-scars")
	assert_str(str(controller.query_action(scars).get("blocked_by", ""))).is_equal("no_imposition")
	FireField.apply_burning(ally, enemy.combat_id)
	LightField.apply_exposed(ally, enemy.combat_id)
	# No AP, under charge time (#604): no charge spent.
	var charge := controller.scheduler.charge_of(ally)
	var hp := ally.hp
	var outcome := controller.submit_action(&"mirrored-scars")
	assert_bool(bool(outcome.get("allowed", false))).is_true()
	# Burning first (it hurts first); Exposed stays.
	assert_bool(FireField.is_burning(ally)).is_false()
	assert_bool(LightField.is_exposed(ally)).is_true()
	assert_int(ally.hp).is_equal(hp - AncestryKits.signature_hp_cost(ally))
	assert_int(AncestryKits.signature_hp_cost(ally)).is_equal(6)
	assert_int(controller.scheduler.charge_of(ally)).is_equal(charge)
	assert_object(controller.active_actor()).is_same(ally)


func test_mirrored_scars_is_refused_when_the_price_would_kill() -> void:
	var battle := _battle(["kes-reth", "mirror-veil"], [Vector2i(5, 1)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["allies"][0]
	FireField.apply_burning(ally, (battle["enemies"][0] as BattleActor).combat_id)
	ally.hp = AncestryKits.signature_hp_cost(ally)
	assert_str(str(controller.query_action(controller.action_by_id(&"mirrored-scars")).get("blocked_by", ""))).is_equal("hp")
	# Small bodies pay the floor of 3.
	ally.max_hp = 20
	assert_int(AncestryKits.signature_hp_cost(ally)).is_equal(3)


func test_cinder_ink_keeps_what_a_foe_strips_once_and_pays_for_it() -> void:
	var battle := _battle(["kes-reth", "ash-bound", "vael", ""], [Vector2i(5, 1)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["allies"][0]
	var friend: BattleActor = battle["allies"][1]
	var enemy: BattleActor = battle["enemies"][0]
	var charge := controller.scheduler.charge_of(ally)
	assert_bool(bool(controller.submit_action(&"cinder-ink").get("allowed", false))).is_true()
	assert_int(controller.scheduler.charge_of(ally)).is_equal(charge)
	assert_str(str(controller.signature_state(ally)["readied"])).is_equal("cinder_ink")
	assert_str(str(controller.query_action(controller.action_by_id(&"cinder-ink")).get("blocked_by", ""))).is_equal("signature_readied")
	var tone := {"element_id": "khash", "remaining_rounds": 2}
	ally.aftertones = [tone.duplicate()]
	var strip := {"writes": [{"kind": "aftertones", "target_id": String(ally.combat_id), "after": []}]}
	# A friend's write is not an enemy effect: it is not prevented and the ink stays readied.
	controller._apply_resolution_writes(friend, ally, strip)
	assert_array(ally.aftertones).is_empty()
	assert_str(str(controller.signature_state(ally)["readied"])).is_equal("cinder_ink")
	ally.aftertones = [tone.duplicate()]
	var hp := ally.hp
	controller._apply_resolution_writes(enemy, ally, strip)
	assert_int(ally.aftertones.size()).is_equal(1)
	assert_int(ally.hp).is_equal(hp - AncestryKits.signature_hp_cost(ally))
	assert_bool(bool(controller.signature_state(ally)["used"])).is_true()
	# Spent: the next strip lands.
	controller._apply_resolution_writes(enemy, ally, strip)
	assert_array(ally.aftertones).is_empty()


func test_cinder_ink_keeps_a_guard_from_unseat_and_tempo_from_a_foe() -> void:
	var battle := _battle(["kes-reth", "ash-bound"], [Vector2i(1, 1)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["allies"][0]
	var enemy: BattleActor = battle["enemies"][0]
	controller.submit_action(&"cinder-ink")
	ally.guarding = true
	var unseat := controller._apply_effect_after_attack(
		enemy, ally, controller.action_by_id(&"unseat"), {"resolution": {"hit": true}}
	)
	assert_str(str(unseat.get("kept", ""))).is_equal("guard")
	assert_bool(ally.guarding).is_true()
	# Spent on the guard, so a tempo strip lands.
	ally.tempo = 3
	controller._apply_resolution_writes(enemy, ally, {"writes": [
		{"kind": "tempo", "target_id": String(ally.combat_id), "before": 3, "after": 0},
	]})
	assert_int(ally.tempo).is_equal(0)


# ─── Vael: Nole's Tense ─────────────────────────────────────────────────────


func test_a_readied_nole_rolls_a_missed_attack_again() -> void:
	var battle := _battle(["vael", ""], [Vector2i(1, 1)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["allies"][0]
	var enemy: BattleActor = battle["enemies"][0]
	ally.defining_effects.erase("hit")
	var strike := controller.action_by_id(Battle.ACTION_STRIKE)
	assert_bool(controller.forecast_context(ally, enemy, strike).has("reroll_failure")).is_false()
	controller.submit_action(&"noles-tense")
	var context := controller.forecast_context(ally, enemy, strike)
	assert_bool(bool(context.get("reroll_failure", false))).is_true()
	# Find a roll that misses; the readied Vael rolls it again and keeps the new roll.
	var found := false
	for seed_value: int in 400:
		context["seed"] = seed_value
		context["tick"] = seed_value
		var plain := context.duplicate(true)
		plain.erase("reroll_failure")
		var first := Resolution.resolve(plain)
		if bool(first["hit"]):
			assert_dict(Resolution.resolve(context)["rerolled"]).is_empty()
			continue
		var again := Resolution.resolve(context)
		var rerolled: Dictionary = again["rerolled"]
		assert_str(str(rerolled["roll"])).is_equal("hit")
		assert_int(int(rerolled["first"])).is_equal(int(first["hit_roll"]))
		assert_int(int(again["hit_roll"])).is_equal(int(rerolled["second"]))
		assert_bool(bool(again["hit"])).is_equal(int(again["hit_roll"]) <= int(again["hit_chance"]))
		found = true
		break
	assert_bool(found).override_failure_message("no missed roll in 400 seeds").is_true()


func test_a_readied_nole_rolls_a_fizzle_again_first() -> void:
	var battle := _battle(["vael", ""], [Vector2i(3, 1)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["allies"][0]
	var enemy: BattleActor = battle["enemies"][0]
	controller.submit_action(&"noles-tense")
	var context := controller.forecast_context(
		ally, enemy, controller.action_by_id(&"kindle"), {"fizzle": {"harmonic_accord": 20.0, "pitch": 0}}
	)
	var found := false
	for seed_value: int in 400:
		context["seed"] = seed_value
		context["tick"] = seed_value
		var plain := context.duplicate(true)
		plain.erase("reroll_failure")
		var first := Resolution.resolve(plain)
		if not bool(first["fizzled"]):
			continue
		var rerolled: Dictionary = Resolution.resolve(context)["rerolled"]
		assert_str(str(rerolled["roll"])).is_equal("fizzle")
		assert_int(int(rerolled["first"])).is_equal(int(first["fizzle_roll"]))
		found = true
		break
	assert_bool(found).override_failure_message("no fizzle in 400 seeds").is_true()


func test_nole_is_spent_only_when_it_fires() -> void:
	var battle := _battle(["vael", ""], [Vector2i(1, 1)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["allies"][0]
	var enemy: BattleActor = battle["enemies"][0]
	controller.submit_action(&"noles-tense")
	var quiet := controller._settle_signature_rolls(ally, [{"target": enemy, "resolution": {"hit": true}}])
	assert_str(quiet).is_empty()
	assert_str(str(controller.signature_state(ally)["readied"])).is_equal("noles_tense")
	var note := controller._settle_signature_rolls(ally, [{"target": enemy, "resolution": {
		"rerolled": {"roll": "hit", "first": 90, "second": 12},
	}}])
	assert_str(note).contains("Nole's Tense")
	assert_str(str(controller.signature_state(ally)["readied"])).is_empty()
	assert_bool(bool(controller.signature_state(ally)["used"])).is_true()


# ─── Vaerin: The Fading ─────────────────────────────────────────────────────


func test_a_shelved_year_pays_one_overreach_a_battle() -> void:
	var battle := _battle(["vaerin", ""], [Vector2i(3, 1)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["allies"][0]
	var enemy: BattleActor = battle["enemies"][0]
	AncestryKits.apply_pattern_start(ally.source_member)
	assert_int(ally.source_member.shelved_years).is_equal(3)
	ally.breath = 0
	var kindle := controller.action_by_id(&"kindle")
	var context := controller.forecast_context(ally, enemy, kindle)
	assert_bool(bool(context.get("fading_year", false))).is_true()
	context["soul_meter"] = 0.0
	# No fizzle, so no failure cost muddies the Soul writes.
	context["fizzle_percent_override"] = 0.0
	var resolved := Resolution.resolve(context)
	assert_bool(bool(resolved.get("allowed", false))).override_failure_message(str(resolved.get("message", ""))).is_true()
	assert_bool(bool(resolved["fading_year"])).is_true()
	for write: Dictionary in resolved["writes"]:
		assert_str(str(write.get("kind", ""))).is_not_equal("soul_meter")
	var note := controller._settle_signature_rolls(ally, [{"target": enemy, "resolution": resolved}])
	assert_str(note).contains("Shelved Year")
	assert_int(ally.source_member.shelved_years).is_equal(2)
	# Once a battle.
	assert_bool(controller.forecast_context(ally, enemy, kindle).has("fading_year")).is_false()


func test_shelved_years_start_with_the_vaerin_and_round_trip() -> void:
	var legacy := PartyMember.from_dict({"id": "old-vaerin", "display_name": "Old", "race": "Vaerin"})
	assert_int(legacy.shelved_years).is_equal(3)
	var kaan := PartyMember.from_dict({"id": "old-kaan", "display_name": "Old", "race": "Kaan"})
	assert_int(kaan.shelved_years).is_equal(0)
	legacy.shelved_years = 1
	assert_int(PartyMember.from_dict(legacy.to_dict()).shelved_years).is_equal(1)
	var build := ChargenBuild.new()
	build.select_ancestry("vaerin")
	assert_int(build.to_party_member().shelved_years).is_equal(3)


# ─── Helpers ────────────────────────────────────────────────────────────────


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
		ally.source_member.id = "signature-test-%d" % allies.size()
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
	controller.start(allies, enemies, &"ancestry-signatures-test")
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


## Under charge time (#604) the turns before `actor`'s next one are as many as charge brings;
## ends each of them.
func _end_turns_until(battle: Dictionary, actor: BattleActor) -> void:
	var controller: CombatController = battle["controller"]
	for step: int in 8:
		if controller.active_actor() == actor:
			return
		assert_bool(controller.end_turn()).is_true()
		assert_int(controller.state).is_equal(CombatController.State.ALLY_TURN)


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
