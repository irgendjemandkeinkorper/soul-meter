extends GdUnitTestSuite
## Owner item 51 (e), 2026-12-06: Decorum's Consonance scales spell power. +1 damage per Decorum
## point above 3 on a landed spell (PROVISIONAL); nothing on a fizzle, a miss or a weapon attack.


func test_a_member_above_decorum_three_gains_one_power_per_point() -> void:
	assert_int(CombatController.consonance_bonus(_actor(5))).is_equal(2)
	assert_int(CombatController.consonance_bonus(_actor(4))).is_equal(1)
	assert_int(CombatController.consonance_bonus(_actor(3))).is_equal(0)
	assert_int(CombatController.consonance_bonus(_actor(2))).is_equal(0)


func test_a_unit_without_member_measures_casts_as_before() -> void:
	var enemy := BattleActor.new()
	enemy.attributes = {"decorum": 5}
	assert_int(CombatController.consonance_bonus(enemy)).is_equal(0)


func test_a_landed_spell_adds_the_bonus_and_names_it() -> void:
	var context := _spell_context()
	var plain := Resolution.resolve(context)
	context["ability"]["consonance_bonus"] = 2
	var scaled := Resolution.resolve(context)
	assert_int(int(scaled["damage"])).is_equal(int(plain["damage"]) + 2)
	var labels: PackedStringArray = []
	for step: Dictionary in scaled.get("damage_breakdown", scaled.get("breakdown", [])):
		labels.append(str(step.get("label", "")))
	assert_str(", ".join(labels)).contains("Consonance (Decorum)")


func test_a_fizzled_spell_gains_nothing() -> void:
	var context := _spell_context()
	context["fizzle_percent_override"] = 100.0
	context["ability"]["consonance_bonus"] = 2
	assert_int(int(Resolution.resolve(context)["damage"])).is_equal(0)


func test_the_measures_tab_names_the_bonus_from_decorum_four() -> void:
	assert_str(MeasureEffects.summary("decorum", 3)).not_contains("Spell damage")
	assert_str(MeasureEffects.summary("decorum", 5)).contains("Spell damage +2 (Consonance)")
	assert_str(MeasureEffects.next_point("decorum", 3)).contains("Spell damage +1 (Consonance)")


func _actor(decorum: int) -> BattleActor:
	var member := PartyMember.new()
	member.id = "consonance-%d" % decorum
	member.attributes = {"decorum": decorum}
	var actor := BattleActor.new()
	actor.source_member = member
	actor.attributes = {"decorum": decorum}
	return actor


func _spell_context() -> Dictionary:
	return {
		"battle_id": "consonance",
		"tick": 3,
		"seed": 11,
		"fizzle_percent_override": 0.0,
		"unit": {"id": "ally-0", "attack_scale": 1.0, "breath": 20, "harmony": 0},
		"ability": {"id": "note-khash", "element_id": "khash", "elements": ["khash"], "magnitude": "note", "power": 6, "is_spell": true, "breath_cost": 3},
		"target": {"id": "enemy-0", "hp": 30, "element_id": "luth", "height": 0, "attunements": {}},
		"soul_meter": 50.0,
		"fizzle": {"agreement_integrity": 80.0, "pitch": 3},
		"caster_context": {},
	}
