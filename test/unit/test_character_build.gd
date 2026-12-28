extends GdUnitTestSuite
## #726 character build (spec docs/design/character-build-2026-12-21.md, owner 2026-12-21):
## the ten optional traits (each upside and each downside through its seam), tag skills at half
## cost, Doctrine skill points per level, and save compatibility for the two new fields.

const T := preload("res://globals/chargen/character_traits.gd")

var _renown_before: Dictionary
var _reputation_before: Dictionary
var _party_before: Array[PartyMember]
var _soul_before: float


func before_test() -> void:
	_renown_before = Renown.to_dict().duplicate(true)
	_reputation_before = Reputation.to_dict()
	_party_before = GameState.party.duplicate()
	_soul_before = GameState.soul_meter
	Renown.from_dict({})


func after_test() -> void:
	Renown.from_dict(_renown_before)
	Reputation.from_dict(_reputation_before)
	GameState.party = _party_before
	GameState.soul_meter = _soul_before


func _member(traits: Array = []) -> PartyMember:
	var member := PartyMember.new()
	member.id = "build-test"
	member.display_name = "Vex"
	member.background = "verlossen-miner"
	member.attributes = {
		"doctrine": 3, "reason": 3, "alacrity": 3, "muster": 3, "grit": 3, "intuition": 3, "decorum": 3,
	}
	member.traits = PackedStringArray(traits)
	return member


func _skill_delta(trait_id: String, skill: String) -> float:
	return SkillCheck.preview(skill, _member([trait_id])) - SkillCheck.preview(skill, _member())


# --- the list ---------------------------------------------------------------------------

func test_the_list_is_the_ten_ruled_traits_and_a_member_takes_at_most_two() -> void:
	assert_array(Array(T.ids())).is_equal([
		"company-brat", "quiet-ears", "lean-years", "heavy-hand", "deep-breath",
		"oath-kept", "thin-souled", "grave-patient", "hard-name", "light-fingers",
	])
	assert_int(T.MAX_PICKS).is_equal(2)
	for trait_id: String in T.ids():
		assert_str(T.upside(trait_id)).override_failure_message(trait_id).is_not_empty()
		assert_str(T.downside(trait_id)).override_failure_message(trait_id).is_not_empty()
	# Unknown ids, repeats and a third pick are dropped; the order is the table's.
	assert_array(Array(T.sanitized(["hard-name", "no-such", "company-brat", "hard-name", "lean-years"]))) \
		.is_equal(["company-brat", "hard-name"])


func test_a_trait_only_moves_its_own_skills() -> void:
	for trait_id: String in T.ids():
		for skill: String in DramgidSchema.SKILL_IDS:
			var expected := float((BuildEffects.TRAIT_SKILL_POINTS.get(trait_id, {}) as Dictionary).get(skill, 0))
			assert_float(_skill_delta(trait_id, skill)).override_failure_message(
				"%s on %s" % [trait_id, skill]
			).is_equal(expected)


# --- each trait: upside and downside ----------------------------------------------------

func test_company_brat_hits_harder_beside_a_friend_and_pays_more_at_the_counter() -> void:
	var brat := _member([T.COMPANY_BRAT])
	assert_int(BuildEffects.weapon_damage_bonus(brat, true)).is_equal(1)
	assert_int(BuildEffects.weapon_damage_bonus(brat, false)).is_equal(0)
	assert_int(BuildEffects.weapon_damage_bonus(_member(), true)).is_equal(0)
	var scales := BuildEffects.barter_scales(brat)
	assert_float(float(scales["buy_scale"])).is_equal_approx(1.10, 0.0001)
	assert_float(float(scales["sell_scale"])).is_equal_approx(0.90, 0.0001)


func test_quiet_ears_cannot_be_muted_and_loses_fifteen_on_sway_and_bellow() -> void:
	var quiet := _member([T.QUIET_EARS])
	assert_bool(BuildEffects.immune_to_imposition(quiet, BuildEffects.IMPOSITION_MUTED)).is_true()
	assert_bool(BuildEffects.immune_to_imposition(quiet, BuildEffects.IMPOSITION_WEIGHTED)).is_false()
	assert_bool(BuildEffects.immune_to_imposition(_member(), BuildEffects.IMPOSITION_MUTED)).is_false()
	assert_float(_skill_delta(T.QUIET_EARS, "sway")).is_equal(-15.0)
	assert_float(_skill_delta(T.QUIET_EARS, "bellow")).is_equal(-15.0)


func test_lean_years_acts_sooner_and_has_six_less_hp() -> void:
	var lean := _member([T.LEAN_YEARS])
	assert_int(BuildEffects.charge_speed_delta(lean)).is_equal(1)
	var actor := BattleActor.new()
	actor.source_member = lean
	var plain := BattleActor.new()
	plain.source_member = _member()
	var rules := load("res://data/combat/combat_rules.tres") as CombatRules
	assert_int(rules.charge_speed_for(actor)).is_equal(rules.charge_speed_for(plain) + 1)
	lean.max_hp = 30
	lean.hp = 30
	BuildEffects.apply_derived(lean)
	assert_int(lean.max_hp).is_equal(24)
	assert_int(lean.hp).is_equal(24)


func test_heavy_hand_adds_two_damage_and_ten_aim_penalty() -> void:
	var heavy := _member([T.HEAVY_HAND])
	assert_int(BuildEffects.weapon_damage_bonus(heavy, false)).is_equal(2)
	assert_int(BuildEffects.aim_penalty_delta(heavy)).is_equal(10)
	assert_int(BuildEffects.aim_penalty_delta(_member())).is_equal(0)


func test_deep_breath_holds_three_more_breath_and_fizzles_five_more() -> void:
	var deep := _member([T.DEEP_BREATH])
	deep.breath_max = 9
	deep.breath = 9
	BuildEffects.apply_derived(deep)
	assert_int(deep.breath_max).is_equal(12)
	assert_float(BuildEffects.fizzle_points(deep)).is_equal(5.0)
	assert_float(BuildEffects.fizzle_points(_member())).is_equal(0.0)


func test_oath_kept_counts_good_karma_half_again_and_loses_twenty_on_falsetto() -> void:
	var oath := _member([T.OATH_KEPT])
	oath.id = GameState.PROTAGONIST_ID
	assert_float(BuildEffects.karma_delta(oath, 4.0)).is_equal(6.0)
	assert_float(BuildEffects.karma_delta(oath, -4.0)).is_equal(-4.0)
	assert_float(_skill_delta(T.OATH_KEPT, "falsetto")).is_equal(-20.0)
	# Through the ledger: the same act is worth half again with the trait.
	var plain := _member()
	plain.id = GameState.PROTAGONIST_ID
	GameState.party = [plain]
	var without := Renown.gain_karma("player", 4.0, "test").applied
	GameState.party = [oath]
	var with := Renown.gain_karma("player", 4.0, "test").applied
	assert_float(with).is_equal_approx(without * 1.5, 0.0001)


func test_thin_souled_casts_for_one_less_breath_and_halves_agreement_soul() -> void:
	var thin := _member([T.THIN_SOULED])
	assert_int(BuildEffects.spell_breath_cost(thin, 3)).is_equal(2)
	assert_int(BuildEffects.spell_breath_cost(thin, 1)).is_equal(1)
	assert_int(BuildEffects.spell_breath_cost(_member(), 3)).is_equal(3)
	assert_float(BuildEffects.agreement_soul(thin, 5.0)).is_equal(2.0)
	assert_float(BuildEffects.agreement_soul(thin, -5.0)).is_equal(-5.0)
	assert_float(BuildEffects.agreement_soul(_member(), 5.0)).is_equal(5.0)


func test_grave_patient_treads_better_and_opens_every_fight_behind() -> void:
	var patient := _member([T.GRAVE_PATIENT])
	assert_float(_skill_delta(T.GRAVE_PATIENT, "tread")).is_equal(15.0)
	assert_int(BuildEffects.opening_charge(patient)).is_equal(-20)
	var actor := BattleActor.new()
	actor.display_name = "Patient"
	actor.combat_id = &"patient"
	actor.source_member = patient
	actor.hp = 10
	actor.max_hp = 10
	var other := BattleActor.new()
	other.display_name = "Other"
	other.combat_id = &"other"
	other.hp = 10
	other.max_hp = 10
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	rules.set("use_charge_time", true)  # #604 removes the property
	var scheduler := TurnScheduler.create_default(rules)
	var participants: Array[BattleActor] = [actor, other]
	scheduler.setup(participants)
	assert_int(int(scheduler.call("charge_of", actor))).is_equal(-20)
	assert_int(int(scheduler.call("charge_of", other))).is_equal(0)


func test_hard_name_bellows_better_and_sways_worse() -> void:
	assert_float(_skill_delta(T.HARD_NAME, "bellow")).is_equal(15.0)
	assert_float(_skill_delta(T.HARD_NAME, "sway")).is_equal(-15.0)


func test_light_fingers_slips_better_and_a_caught_attempt_costs_double() -> void:
	assert_float(_skill_delta(T.LIGHT_FINGERS, "slip")).is_equal(15.0)
	assert_float(BuildEffects.caught_slip_reputation_scale(_member([T.LIGHT_FINGERS]))).is_equal(2.0)
	assert_float(BuildEffects.caught_slip_reputation_scale(_member())).is_equal(1.0)


# --- tag skills -------------------------------------------------------------------------

func test_a_tagged_step_costs_half_rounded_up_in_every_band() -> void:
	assert_int(Advancement.tagged_cost(1)).is_equal(1)
	assert_int(Advancement.tagged_cost(2)).is_equal(1)
	assert_int(Advancement.tagged_cost(3)).is_equal(2)
	var tagged := _member()
	tagged.tagged_skills = PackedStringArray(["keen"])
	var plain := _member()
	# Keen reads Alacrity 3 (24%), so these land the next step in each band: 1, 2 and 3.
	var bands: Array[int] = []
	for percent: float in [10.0, 30.0, 55.0]:
		tagged.skill_percentages["keen"] = percent
		plain.skill_percentages["keen"] = percent
		var band := Advancement.step_cost(plain, "keen")
		bands.append(band)
		assert_int(Advancement.step_cost(tagged, "keen")).override_failure_message(
			"at %d%%" % int(percent)
		).is_equal(ceili(band / 2.0))
	assert_array(bands).is_equal([1, 2, 3])
	assert_bool(Advancement.is_tagged(tagged, "keen")).is_true()
	assert_bool(Advancement.is_tagged(tagged, "loose")).is_false()


func test_tags_are_the_backgrounds_two_plus_one_field_or_arms_skill_never_a_tone() -> void:
	assert_int(ChargenData.FREE_TAGS).is_equal(1)
	for background: Dictionary in ChargenData.BACKGROUNDS:
		var tags := ChargenData.background_tags(str(background["id"]))
		assert_int(tags.size()).override_failure_message(str(background["id"])).is_equal(2)
		var suggestion := str(background["suggested_tag"])
		assert_bool(ChargenData.is_taggable(suggestion)).override_failure_message(suggestion).is_true()
		assert_bool(tags.has(suggestion)).override_failure_message(suggestion).is_false()
	for tone: String in DramgidSchema.TONE_SKILL_IDS:
		assert_bool(ChargenData.is_taggable(tone)).override_failure_message(tone).is_false()
	assert_bool(ChargenData.is_taggable("sway")).is_true()
	assert_bool(ChargenData.is_taggable("keen")).is_true()
	assert_array(Array(ChargenData.sanitized_tags(["keen", "tone_sul", "keen", "nonsense", "brace"]))) \
		.is_equal(["keen", "brace"])


# --- Doctrine points --------------------------------------------------------------------

func test_doctrine_above_three_adds_a_skill_point_per_level_each() -> void:
	var expected := {1: 3, 3: 3, 4: 4, 6: 6, 8: 8}
	for doctrine: int in expected:
		var member := _member()
		member.attributes["doctrine"] = doctrine
		assert_int(XpCurve.points_per_level(member)).override_failure_message(str(doctrine)).is_equal(expected[doctrine])
		member.advancement_points = 0
		member.level = 1
		Advancement.grant_level(member)
		assert_int(member.advancement_points).is_equal(expected[doctrine])
		assert_int(member.level).is_equal(2)
	assert_str(MeasureEffects.summary("doctrine", 5)).contains("Skill points per level 5")


# --- save compatibility -----------------------------------------------------------------

func test_traits_and_tags_survive_a_save() -> void:
	var member := _member([T.HEAVY_HAND, T.OATH_KEPT])
	member.tagged_skills = PackedStringArray(["brace", "mending", "tread"])
	var restored := PartyMember.from_dict(member.to_dict())
	assert_array(Array(restored.traits)).is_equal([T.HEAVY_HAND, T.OATH_KEPT])
	assert_array(Array(restored.tagged_skills)).is_equal(["brace", "mending", "tread"])


func test_an_older_save_loads_with_no_traits_and_its_backgrounds_two_skills_tagged() -> void:
	var member := _member()
	var row := member.to_dict()
	row.erase("traits")
	row.erase("tagged_skills")
	var restored := PartyMember.from_dict(row)
	assert_array(Array(restored.traits)).is_empty()
	assert_array(Array(restored.tagged_skills)).is_equal(Array(ChargenData.background_tags("verlossen-miner")))
	assert_int(restored.tagged_skills.size()).is_equal(2)
	# A member with no background (a legacy companion row) tags nothing.
	var bare := PartyMember.new()
	var bare_row := bare.to_dict()
	bare_row.erase("tagged_skills")
	assert_array(Array(PartyMember.from_dict(bare_row).tagged_skills)).is_empty()
