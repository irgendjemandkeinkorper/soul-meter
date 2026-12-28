extends GdUnitTestSuite
## Ancestry Inheritances (owner item 53, `docs/design/ancestry-inheritances-2026-12-01.md`):
## the kit table and cultures, Blood, members from older saves, Kin priors, and the Chapter 1
## passives that combat reads (attunement fizzle relief, Kaan and Kes'reth Burning, Weftkin's
## The Table).

## Written in square cells on a made-up board, so it pins the square grid
## (test/helpers/grid_mode.gd names the hex counterparts).
const GridMode := preload("res://test/helpers/grid_mode.gd")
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


# ─── The table and cultures ─────────────────────────────────────────────────


func test_a_culture_overrides_its_peoples_row() -> void:
	assert_str(str(AncestryKits.kit_for("kes-reth", "mirror-veil")["signature"])).is_equal("mirrored_scars")
	assert_str(str(AncestryKits.kit_for("kes-reth", "ash-bound")["signature"])).is_equal("cinder_ink")
	assert_dict(AncestryKits.kit_for("vael", "keepers")["kin_priors"]).is_equal({"hospice-chain": 10.0})
	assert_dict(AncestryKits.kit_for("vael", "marchers")["kin_priors"]).is_equal({"solar-legature": 10.0})
	# A Vael with no culture has no Kin prior to write: none is guessed.
	assert_bool(AncestryKits.kit_for("vael", "").has("kin_priors")).is_false()
	assert_bool(AncestryKits.kit_for("kes-reth", "ash-bound").has("cultures")).is_false()


func test_the_chapter_one_peoples_and_companions_have_a_kit_and_no_one_else() -> void:
	for entry: Dictionary in ChargenData.ANCESTRIES:
		assert_dict(AncestryKits.kit_for(str(entry["id"]))).is_not_empty()
	# The Chapter 1 companions' peoples, ratified 2026-12-06.
	for companion: String in ["ghorr", "orthos", "snarlin"]:
		assert_dict(AncestryKits.kit_for(companion)).is_not_empty()
	# The other twelve stay PROPOSAL until item 53 rules them.
	for unratified: String in ["fiel", "shimari", "lunari", "dragons", "giants"]:
		assert_dict(AncestryKits.kit_for(unratified)).is_empty()


func test_chargen_cultures_match_the_kit_table() -> void:
	for entry: Dictionary in ChargenData.ANCESTRIES:
		var ancestry_id := str(entry["id"])
		var kit_cultures: Array = ((AncestryKits.KITS[ancestry_id] as Dictionary).get("cultures", {}) as Dictionary).keys()
		kit_cultures.sort()
		var chargen_cultures := Array(ChargenData.culture_ids_for(ancestry_id))
		chargen_cultures.sort()
		assert_array(chargen_cultures).override_failure_message(ancestry_id).is_equal(kit_cultures)
		for culture_id: String in chargen_cultures:
			assert_str(str(ChargenData.culture_by_id(culture_id)["ancestry_id"])).is_equal(ancestry_id)


func test_no_kin_prior_starts_a_faction_warm_or_cold() -> void:
	for ancestry_id: String in AncestryKits.KITS:
		var cultures: Array = ((AncestryKits.KITS[ancestry_id] as Dictionary).get("cultures", {}) as Dictionary).keys()
		cultures.append("")
		for culture_id: String in cultures:
			var priors: Dictionary = AncestryKits.kit_for(ancestry_id, culture_id).get("kin_priors", {})
			for faction: String in priors:
				assert_float(absf(float(priors[faction]))).override_failure_message(
					"%s/%s → %s" % [ancestry_id, culture_id, faction]
				).is_less(Reputation.BAND_WARM)


func test_race_strings_read_back_to_people_and_culture() -> void:
	var cases := {
		"Ash-Bound Kes'reth": ["kes-reth", "ash-bound"],
		"Mirror-Veil Kes'reth": ["kes-reth", "mirror-veil"],
		"Kes'reth (Mirror-Veil)": ["kes-reth", "mirror-veil"],
		"Kaan Deepkin": ["kaan", ""],
		"Vael": ["vael", ""],
		"Ghorr": ["ghorr", ""],
		"Human": ["", ""],
		"": ["", ""],
	}
	for race: String in cases:
		var read := AncestryKits.infer_from_race(race)
		assert_str(str(read["ancestry_id"])).override_failure_message(race).is_equal(cases[race][0])
		assert_str(str(read["culture_id"])).override_failure_message(race).is_equal(cases[race][1])


# ─── Chargen and members ────────────────────────────────────────────────────


func test_inheritance_lines_name_every_part_and_follow_the_culture() -> void:
	for ancestry_id: String in ["vael", "kaan", "vaerin", "weftkin", "kes-reth"]:
		var cultures := ChargenData.culture_ids_for(ancestry_id)
		var lines := AncestryKits.inheritance_lines(ancestry_id, cultures[0] if not cultures.is_empty() else "")
		var parts: Array = lines.map(func(line: Dictionary) -> String: return str(line["part"]))
		assert_array(parts).override_failure_message(ancestry_id).contains_exactly(["Signature", "Blood", "Pattern", "Kin"])
		for line: Dictionary in lines:
			assert_str(str(line["name"])).override_failure_message("%s %s" % [ancestry_id, line]).is_not_empty()
			assert_str(str(line["text"])).override_failure_message("%s %s" % [ancestry_id, line]).is_not_empty()
	assert_str(str(AncestryKits.inheritance_lines("kes-reth", "mirror-veil")[0]["name"])).is_equal("Mirrored Scars")
	assert_str(str(AncestryKits.inheritance_lines("kes-reth", "ash-bound")[0]["name"])).is_equal("Cinder-Ink")
	assert_str(str(AncestryKits.inheritance_lines("vael", "keepers")[3]["name"])).is_equal("+10 Hospice Chain")
	assert_str(str(AncestryKits.inheritance_lines("vael", "marchers")[3]["name"])).is_equal("+10 Solar Legature")
	assert_str(str(AncestryKits.inheritance_lines("vael", "keepers")[1]["name"])).is_equal("+1 skill point")
	assert_array(AncestryKits.inheritance_lines("fiel")).is_empty()


func test_every_kin_faction_has_a_display_name() -> void:
	for ancestry_id: String in AncestryKits.KITS:
		var rows: Array = [AncestryKits.KITS[ancestry_id]]
		rows.append_array((AncestryKits.KITS[ancestry_id] as Dictionary).get("cultures", {}).values())
		for row: Dictionary in rows:
			for faction: String in (row.get("kin_priors", {}) as Dictionary):
				assert_bool(AncestryKits.FACTION_NAMES.has(faction)).override_failure_message(faction).is_true()


func test_an_ash_bound_roll_draws_a_kes_reth_likeness() -> void:
	var build := ChargenBuild.new()
	build.select_ancestry("kes-reth")
	assert_bool(build.select_culture("ash-bound")).is_true()
	var pool := ChargenRandomizer._likenesses_for_build(build)
	assert_bool(pool.is_empty()).is_false()
	for entry: Dictionary in pool:
		assert_str(ChargenRandomizer.likeness_people(entry)).override_failure_message(str(entry)).is_equal("kes-reth")
	build.select_ancestry("kaan")
	for entry: Dictionary in ChargenRandomizer._likenesses_for_build(build):
		assert_str(str(entry["label"])).starts_with("Kaan ")


func test_blood_starts_trained_at_creation() -> void:
	var expected := {"kaan": "brace", "vaerin": "recall", "weftkin": "sounding", "kes-reth": "undertone"}
	for ancestry_id: String in expected:
		var build := ChargenBuild.new()
		build.select_ancestry(ancestry_id)
		assert_str(str(build.granted_tiers().get(expected[ancestry_id], ""))).override_failure_message(
			ancestry_id
		).is_equal("trained")
		assert_str(str(build.to_party_member().skill_tiers.get(expected[ancestry_id], ""))).is_equal("trained")


func test_a_people_sets_its_first_culture_and_the_culture_spells_the_race() -> void:
	var build := ChargenBuild.new()
	build.select_ancestry("kes-reth")
	assert_str(build.culture_id).is_equal("mirror-veil")
	assert_bool(build.select_culture("keepers")).is_false()
	assert_str(build.culture_id).is_equal("mirror-veil")
	assert_bool(build.select_culture("ash-bound")).is_true()
	var member := build.to_party_member()
	assert_str(member.race).is_equal("Ash-Bound Kes'reth")
	assert_str(member.ancestry_id).is_equal("kes-reth")
	assert_str(member.culture_id).is_equal("ash-bound")
	assert_str(build.copy().culture_id).is_equal("ash-bound")
	build.select_ancestry("kaan")
	assert_str(build.culture_id).is_empty()
	assert_str(build.to_party_member().race).is_equal("Kaan")
	build.select_ancestry("vael")
	assert_str(build.culture_id).is_equal("keepers")
	assert_str(build.to_party_member().race).is_equal("Vael")


func test_a_member_from_an_older_save_reads_its_people_and_gains_its_blood() -> void:
	var member := PartyMember.from_dict({
		"id": "old-grumbrand", "race": "Kaan Deepkin", "skill_tiers": {"recall": "expert"},
	})
	assert_str(member.ancestry_id).is_equal("kaan")
	assert_str(member.culture_id).is_empty()
	assert_str(str(member.skill_tiers.get("brace", ""))).is_equal("trained")
	assert_str(str(member.skill_tiers["recall"])).is_equal("expert")


func test_a_saved_ancestry_round_trips_and_is_never_read_from_race_again() -> void:
	var member := PartyMember.new()
	member.race = "Kaan Deepkin"
	member.ancestry_id = "vael"
	member.culture_id = "marchers"
	var back := PartyMember.from_dict(member.to_dict())
	assert_str(back.ancestry_id).is_equal("vael")
	assert_str(back.culture_id).is_equal("marchers")
	assert_bool(back.skill_tiers.has("brace")).is_false()


func test_blood_never_lowers_a_held_tier() -> void:
	var member := PartyMember.new()
	member.ancestry_id = "kes-reth"
	member.skill_tiers = {"undertone": "expert"}
	AncestryKits.apply_blood(member)
	assert_str(str(member.skill_tiers["undertone"])).is_equal("expert")


func test_the_authored_recruits_carry_their_people() -> void:
	var by_id := {}
	for candidate: PartyMember in GameState.recruitable_candidates():
		by_id[candidate.id] = candidate
	var serai: PartyMember = by_id["serai-lun"]
	assert_str(serai.ancestry_id).is_equal("kes-reth")
	assert_str(serai.culture_id).is_equal("mirror-veil")
	assert_str(str(serai.skill_tiers.get("undertone", ""))).is_equal("trained")
	var grumbrand: PartyMember = by_id["old-grumbrand"]
	assert_str(grumbrand.ancestry_id).is_equal("kaan")
	assert_str(str(grumbrand.skill_tiers.get("brace", ""))).is_equal("trained")
	# Wyneth is Ghorr: the kit ratified 2026-12-06 (test_companion_kits.gd covers it).
	var wyneth: PartyMember = by_id["wyneth-hallow-tide"]
	assert_str(wyneth.ancestry_id).is_equal("ghorr")
	assert_str(str(wyneth.skill_tiers.get("strain", ""))).is_equal("trained")


# ─── Kin ────────────────────────────────────────────────────────────────────


func test_kin_priors_are_written_once_through_the_ledger() -> void:
	Reputation.from_dict({})
	var member := PartyMember.new()
	member.ancestry_id = "kes-reth"
	member.culture_id = "ash-bound"
	assert_int(AncestryKits.record_kin_priors(member, Reputation)).is_equal(2)
	assert_float(Reputation.standing("ledger-party")).is_equal(10.0)
	assert_float(Reputation.standing("the-restoration")).is_equal(-10.0)
	assert_str(String(Reputation.band("ledger-party"))).is_equal("neutral")
	assert_str((Reputation.why("ledger-party")[0] as ReputationEvent).cause).is_equal("Born Kes'reth")
	assert_int(AncestryKits.record_kin_priors(member, Reputation)).is_equal(0)
	assert_float(Reputation.standing("ledger-party")).is_equal(10.0)


func test_the_player_characters_people_write_kin_and_a_custom_recruits_do_not() -> void:
	var party_before := GameState.party.duplicate()
	var flags_before := GameState.flags.duplicate(true)
	var recruits_before := GameState.custom_recruits.duplicate()
	Reputation.from_dict({})
	var hero := PartyMember.new()
	hero.ancestry_id = "kaan"
	GameState.apply_created_character(hero)
	var recruit := PartyMember.new()
	recruit.ancestry_id = "weftkin"
	GameState.add_custom_recruit(recruit)
	var concord := Reputation.standing("shattersteel-concord")
	var seeders := Reputation.standing("ssae-seeders")
	GameState.party = party_before
	GameState.flags = flags_before
	GameState.custom_recruits = recruits_before
	assert_float(concord).is_equal(10.0)
	assert_float(seeders).is_equal(0.0)


# ─── Pattern: attunement ────────────────────────────────────────────────────


func test_attunement_relieves_the_attuned_element_and_vael_relieve_every_element() -> void:
	var kaan := PartyMember.new()
	kaan.ancestry_id = "kaan"
	assert_float(AncestryKits.fizzle_relief(kaan, [&"tham"])).is_equal(5.0)
	assert_float(AncestryKits.fizzle_relief(kaan, [&"sul"])).is_equal(0.0)
	assert_float(AncestryKits.fizzle_relief(kaan, [&"sul", &"tham"])).is_equal(5.0)
	var vael := PartyMember.new()
	vael.ancestry_id = "vael"
	assert_float(AncestryKits.fizzle_relief(vael, [&"zhur"])).is_equal(3.0)
	assert_float(AncestryKits.fizzle_relief(PartyMember.new(), [&"tham"])).is_equal(0.0)


func test_the_relief_comes_off_the_ratified_reading() -> void:
	var service: SkillCheckService = auto_free(preload("res://globals/skill_check.gd").new())
	assert_float(service.fizzle_percent(70.0, "tone", 0, "note", 2)).is_equal(15.0)
	assert_float(service.fizzle_percent(70.0, "tone", 0, "note", 2, false, "", 0.0, 5.0)).is_equal(10.0)


func test_a_kes_reth_casting_khash_forecasts_and_commits_with_the_relief() -> void:
	var battle := _battle([Vector2i(3, 1)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["ally"]
	var enemy: BattleActor = battle["enemies"][0]
	var kindle := controller.action_by_id(&"kindle")
	var options := {"fizzle": {"harmonic_accord": 70.0, "pitch": 2}}
	var unattuned := float(Resolution.resolve(controller.forecast_context(ally, enemy, kindle, options))["fizzle_percent"])
	ally.source_member.ancestry_id = "kes-reth"
	var context := controller.forecast_context(ally, enemy, kindle, options)
	assert_float(float((context["fizzle"] as Dictionary).get("ancestry_relief", 0.0))).is_equal(5.0)
	var attuned := float(Resolution.resolve(context)["fizzle_percent"])
	assert_float(unattuned).is_greater_equal(5.0)
	assert_float(attuned).is_equal(unattuned - 5.0)
	# Caster side only: the attunement never becomes the actor's target-side element.
	assert_str(String(ally.element_id)).is_empty()


# ─── Pattern: Burning (Kaan, Kes'reth) ──────────────────────────────────────


func test_kaan_burn_one_tick_shorter() -> void:
	var battle := _battle([Vector2i(5, 1)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["ally"]
	ally.source_member.ancestry_id = "kaan"
	controller._apply_burning(ally, (battle["enemies"][0] as BattleActor).combat_id)
	assert_int(int((ally.impositions["burning"] as Dictionary)["remaining_ticks"])).is_equal(
		FireField.BURNING_TICKS - 1
	)
	_end_round(battle)
	assert_bool(FireField.is_burning(ally)).is_false()
	assert_array(battle["burn_ticks"]).is_equal([FireField.BURN_TICK_DAMAGE])


func test_kes_reth_take_half_damage_from_burning() -> void:
	var battle := _battle([Vector2i(5, 1)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["ally"]
	ally.source_member.ancestry_id = "kes-reth"
	controller._apply_burning(ally, (battle["enemies"][0] as BattleActor).combat_id)
	_end_round(battle)
	_end_round(battle)
	assert_array(battle["burn_ticks"]).is_equal([1, 1])
	# An enemy, with no people, burns at full strength.
	var enemy: BattleActor = battle["enemies"][0]
	controller._apply_burning(enemy, ally.combat_id)
	assert_int(int((enemy.impositions["burning"] as Dictionary)["remaining_ticks"])).is_equal(FireField.BURNING_TICKS)
	_end_round(battle)
	assert_int(int(battle["burn_ticks"][2])).is_equal(FireField.BURN_TICK_DAMAGE)


# ─── Pattern: Weftkin's The Table ───────────────────────────────────────────


func test_weftkin_regain_breath_when_a_creature_falls_nearby_once_a_round() -> void:
	# Ally at (0, 1): one foe far off, two within three cells, and one more for round two.
	var battle := _battle([Vector2i(6, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(1, 0)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["ally"]
	var foes: Array = battle["enemies"]
	ally.source_member.ancestry_id = "weftkin"
	ally.breath = 5
	_fell(controller, ally, foes[0])
	assert_int(ally.breath).override_failure_message("out of reach").is_equal(5)
	_fell(controller, ally, foes[1])
	assert_int(ally.breath).is_equal(6)
	_fell(controller, ally, foes[2])
	assert_int(ally.breath).override_failure_message("once a round").is_equal(6)
	assert_bool(controller.class_resources_to_dict().has(CombatController.ANCESTRY_SAVE_KEY)).is_true()
	_end_round(battle)
	var last: BattleActor = foes[3]
	assert_int(GridMetric.distance(controller._actor_cell(ally), controller._actor_cell(last))).is_less_equal(3)
	_fell(controller, ally, last)
	assert_int(ally.breath).override_failure_message("a new round").is_equal(7)


func test_the_table_round_survives_a_mid_battle_restore() -> void:
	var battle := _battle([Vector2i(2, 1), Vector2i(3, 1)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["ally"]
	var foes: Array = battle["enemies"]
	ally.source_member.ancestry_id = "weftkin"
	ally.breath = 5
	_fell(controller, ally, foes[0])
	var saved := controller.class_resources_to_dict()
	controller._table_fed.clear()
	controller.restore_class_resources(saved)
	_fell(controller, ally, foes[1])
	assert_int(ally.breath).is_equal(6)


func test_a_member_with_no_people_gains_nothing_when_a_creature_falls() -> void:
	var battle := _battle([Vector2i(2, 1), Vector2i(3, 1)])
	var controller: CombatController = battle["controller"]
	var ally: BattleActor = battle["ally"]
	ally.breath = 5
	_fell(controller, ally, battle["enemies"][0])
	assert_int(ally.breath).is_equal(5)


# ─── Helpers ────────────────────────────────────────────────────────────────


func _battle(enemy_cells: Array) -> Dictionary:
	var rules := (load("res://data/combat/combat_rules.tres") as CombatRules).duplicate(true) as CombatRules
	rules.base_action_points = 8
	var grid := GridBattlefieldModel.new()
	grid.configure(rules)
	grid.build_grid(_grid_ground())
	var ally := _actor("Kin", 60, 12)
	ally.breath = 60
	ally.attributes = {"alacrity": 4}
	ally.defining_effects = {"hit": true}
	ally.source_member = PartyMember.new()
	ally.source_member.id = "ancestry-test"
	ally.source_member.patron = "Pazzah"
	var cells := {ally: Vector2i(0, 1)}
	var enemies: Array[BattleActor] = []
	for cell: Vector2i in enemy_cells:
		var enemy := _actor("Dummy %d" % enemies.size(), 60, 0)
		enemies.append(enemy)
		cells[enemy] = cell
	assert_bool(grid.configure_initial_cells(cells)["allowed"]).is_true()
	var controller := CombatController.new()
	controller.configure(CombatActionCatalog.all(), grid, rules)
	var burn_ticks: Array[int] = []
	controller.event_emitted.connect(func(event: CombatEvent) -> void:
		if event.type == &"burn_tick":
			burn_ticks.append(int(event.data.get("damage", 0)))
	)
	controller.start([ally], enemies, &"ancestry-kits-test")
	return {"controller": controller, "ally": ally, "enemies": enemies, "burn_ticks": burn_ticks}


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


## Drops a creature to 0 HP through the one place HP changes, so the fall is announced.
func _fell(controller: CombatController, by: BattleActor, target: BattleActor) -> void:
	controller._apply_resolution_writes(by, target, {"writes": [
		{"kind": "hp", "target_id": String(target.combat_id), "before": target.hp, "after": 0, "delta": -target.hp},
	]})
	assert_bool(target.is_alive()).is_false()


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
