extends GdUnitTestSuite
## #726 shared perk pool (spec docs/design/character-build-2026-12-21.md §5, owner 2026-12-21):
## at level 2 / 4 / 6 a member picks from the CLASS list or the GENERAL pool of 12. A general
## perk whose requirements are unmet is offered dimmed with its reason and cannot be taken; a
## taken perk is held once, spends that level's pick and survives a save.

const SkillCheckScript := preload("res://globals/skill_check.gd")
const GameStateScript := preload("res://globals/game_state.gd")
const VendorData := preload("res://globals/vendor_registry.gd")

var _renown_before: Dictionary
var _party_before: Array[PartyMember]
var _knowledge_before: Dictionary


func before_test() -> void:
	_renown_before = Renown.to_dict().duplicate(true)
	_party_before = GameState.party.duplicate()
	_knowledge_before = GameState.combat_knowledge.duplicate(true)
	Renown.from_dict({})


func after_test() -> void:
	Renown.from_dict(_renown_before)
	GameState.party = _party_before
	GameState.combat_knowledge = _knowledge_before


func _member(level: int = 2, attributes: Dictionary = {}) -> PartyMember:
	var member := PartyMember.new()
	member.id = "pool-test"
	member.display_name = "Vex"
	member.class_id = "mirrorblade"
	member.level = level
	member.attributes = {
		"doctrine": 3, "reason": 3, "alacrity": 3, "muster": 3, "grit": 3, "intuition": 3, "decorum": 3,
	}
	member.attributes.merge(attributes, true)
	return member


func _holder(perk_id: String) -> PartyMember:
	var member := _member()
	member.perk_ids = PackedStringArray([perk_id])
	return member


func _ids(rows: Array[Dictionary]) -> Array[String]:
	var ids: Array[String] = []
	for row: Dictionary in rows:
		ids.append(str(row["id"]))
	return ids


# --- the pool and the pick ------------------------------------------------------------

func test_the_pool_is_the_twelve_ruled_perks() -> void:
	var names: Array[String] = []
	for row: Dictionary in GeneralPerks.all():
		names.append(str(row["display_name"]))
		assert_str(str(row["class_id"])).is_equal(GeneralPerks.CLASS_ID)
		assert_str(PerkCatalog.blurb(row)).is_not_empty()
		assert_array(row["requires"] as Array).override_failure_message(str(row["id"])).is_not_empty()
	assert_array(names).is_equal([
		"Steady Aim", "Bonebreaker", "Hard to Kill", "Grim Resolve",
		"Haggler", "Silver Tongue", "Roadwise", "Ear for Trouble",
		"Field Mender", "Scavenger's Eye", "Lore-Hoarder", "Quiet Step",
	])
	# Every effect is wired (Ear for Trouble since owner item 89 (a)), so none reads "(planned)".
	for row: Dictionary in GeneralPerks.all():
		assert_bool(PerkCatalog.is_in_play(str(row["id"]))).override_failure_message(str(row["id"])).is_true()
	# The class list is untouched by the pool.
	assert_int(PerkCatalog.all().size()).is_equal(ClassCatalog.ids().size() * 4)


func test_the_pool_is_offered_only_when_a_pick_is_open() -> void:
	assert_array(PerkCatalog.general_offers(_member(1))).is_empty()
	assert_int(PerkCatalog.general_offers(_member(2)).size()).is_equal(12)
	var classless := _member(2)
	classless.class_id = ""
	assert_array(PerkCatalog.general_offers(classless)).is_empty()


func test_an_unmet_perk_is_offered_with_its_reason_and_refused() -> void:
	var member := _member(2)
	var grim := PerkCatalog.definition(GeneralPerks.GRIM_RESOLVE)
	assert_array(_ids(PerkCatalog.general_offers(member))).contains([GeneralPerks.GRIM_RESOLVE])
	assert_str(PerkCatalog.general_refusal(member, grim)).is_equal("Doctrine 4 needed — you have 3.")
	var refused := PerkCatalog.pick(member, GeneralPerks.GRIM_RESOLVE)
	assert_bool(bool(refused["allowed"])).is_false()
	assert_str(String(refused["reason"])).is_equal("requirements")
	assert_array(Array(member.perk_ids)).is_empty()
	# Two clauses unmet: both are named.
	var hard := PerkCatalog.definition(GeneralPerks.HARD_TO_KILL)
	var reason := PerkCatalog.general_refusal(member, hard)
	assert_str(reason).contains("Grit 4 needed")
	assert_str(reason).contains("Brace 40 needed")
	assert_str(GeneralPerks.requirement_text(PerkCatalog.definition(GeneralPerks.STEADY_AIM))) \
		.contains("Keen or Loose 50")


func test_a_met_perk_is_taken_once_and_spends_that_levels_pick() -> void:
	var member := _member(2, {"doctrine": 4})
	var taken := PerkCatalog.pick(member, GeneralPerks.GRIM_RESOLVE)
	assert_bool(bool(taken["allowed"])).override_failure_message(str(taken)).is_true()
	assert_array(Array(member.perk_ids)).is_equal([GeneralPerks.GRIM_RESOLVE])
	assert_int(PerkCatalog.pending_level(member)).is_equal(0)
	# No open pick, and held already: refused either way, never applied twice.
	var again := PerkCatalog.pick(member, GeneralPerks.GRIM_RESOLVE)
	assert_str(String(again["reason"])).is_equal("not_offered")
	member.level = 4
	assert_int(PerkCatalog.pending_level(member)).is_equal(4)
	assert_str(String(PerkCatalog.pick(member, GeneralPerks.GRIM_RESOLVE)["reason"])).is_equal("not_offered")
	assert_array(_ids(PerkCatalog.general_offers(member))).not_contains([GeneralPerks.GRIM_RESOLVE])
	assert_int(PerkCatalog.general_offers(member).size()).is_equal(11)
	# The level-4 pick can come from the class list instead.
	var class_l4 := ""
	for row: Dictionary in PerkCatalog.offers(member):
		class_l4 = str(row["id"])
	assert_str(class_l4).is_not_empty()
	assert_bool(bool(PerkCatalog.pick(member, class_l4)["allowed"])).is_true()
	var levels: Array[int] = []
	for row: Dictionary in PerkCatalog.picked(member):
		levels.append(int(row["pick_level"]))
	assert_array(levels).is_equal([2, 4])
	assert_int(PerkCatalog.pending_level(member)).is_equal(0)


func test_a_general_pick_survives_a_save_and_keeps_its_level() -> void:
	var member := _member(4, {"doctrine": 4})
	member.perk_ids = PackedStringArray(["mirrorblade-second-footing", GeneralPerks.GRIM_RESOLVE])
	var restored := PartyMember.from_dict(member.to_dict())
	assert_array(Array(restored.perk_ids)).is_equal(["mirrorblade-second-footing", GeneralPerks.GRIM_RESOLVE])
	var rows := PerkCatalog.picked(restored)
	assert_str(str(rows[1]["id"])).is_equal(GeneralPerks.GRIM_RESOLVE)
	assert_int(int(rows[1]["pick_level"])).is_equal(4)
	assert_int(PerkCatalog.pending_level(restored)).is_equal(0)


# --- each effect through its seam -------------------------------------------------------

func test_steady_aim_and_bonebreaker_move_the_aimed_shot() -> void:
	assert_int(BuildEffects.aim_penalty_delta(_holder(GeneralPerks.STEADY_AIM))).is_equal(-5)
	var both := _holder(GeneralPerks.STEADY_AIM)
	both.traits = PackedStringArray([CharacterTraits.HEAVY_HAND])
	assert_int(BuildEffects.aim_penalty_delta(both)).is_equal(5)
	assert_int(BuildEffects.injury_chance_points(_holder(GeneralPerks.BONEBREAKER))).is_equal(15)
	assert_int(BuildEffects.injury_chance_points(_member())).is_equal(0)


func test_haggler_trades_ten_percent_better_and_cancels_company_brat() -> void:
	var haggler := _holder(GeneralPerks.HAGGLER)
	var scales := BuildEffects.barter_scales(haggler)
	assert_float(float(scales["buy_scale"])).is_equal_approx(0.90, 0.0001)
	assert_float(float(scales["sell_scale"])).is_equal_approx(1.10, 0.0001)
	haggler.traits = PackedStringArray([CharacterTraits.COMPANY_BRAT])
	scales = BuildEffects.barter_scales(haggler)
	assert_float(float(scales["buy_scale"])).is_equal_approx(1.0, 0.0001)
	# At the counter: cheaper to buy, and a sale still never pays above the cheapest price.
	var priced := _priced_item()
	assert_bool(priced.is_empty()).override_failure_message("no vendor item priced at 20+").is_false()
	var vendor := str(priced["vendor"])
	var item := str(priced["item"])
	var better := {"buy_scale": 0.9, "sell_scale": 1.1}
	var plain_buy := VendorData.price_for(vendor, item, true)
	assert_int(VendorData.price_for(vendor, item, true, &"", 0.0, better)).is_less(plain_buy)
	var sale := VendorData.price_for(vendor, item, false, &"", 0.0, better)
	assert_int(sale).is_less_equal(VendorData.price_for(vendor, item, true, &"", 0.0, better))
	assert_int(sale).is_greater_equal(VendorData.price_for(vendor, item, false))


func test_silver_tongue_retries_one_failed_sway_per_conversation() -> void:
	var service: SkillCheckService = auto_free(SkillCheckScript.new())
	var talker := _holder(GeneralPerks.SILVER_TONGUE)
	var retried := service.resolve("sway", talker, 0.0, "talk", [100, 1])
	assert_bool(bool(retried["success"])).is_true()
	assert_bool(bool(retried["silver_tongue"])).is_true()
	var spent := service.resolve("sway", talker, 0.0, "talk", [100, 1])
	assert_bool(bool(spent["success"])).is_false()
	assert_bool(bool(spent["silver_tongue"])).is_false()
	# Another skill never retries; a new conversation brings the retry back.
	assert_bool(bool(service.resolve("bellow", talker, 0.0, "talk", [100, 1])["success"])).is_false()
	service._on_conversation_started()
	assert_bool(bool(service.resolve("sway", talker, 0.0, "talk", [100, 1])["success"])).is_true()
	assert_bool(bool(service.resolve("sway", _member(), 0.0, "talk", [100, 1])["success"])).is_false()


func test_roadwise_adds_twenty_to_the_journey_check_for_the_whole_party() -> void:
	var walker := _member()
	var plain: Array[PartyMember] = [walker]
	var with: Array[PartyMember] = [walker, _holder(GeneralPerks.ROADWISE)]
	var before := EncounterDirector.avoidance_chance({}, plain)
	var after := EncounterDirector.avoidance_chance({}, with)
	assert_float(after).is_equal(minf(SkillCheck.preview("wayfinding", walker) + 20.0, 95.0))
	assert_float(after - before).is_equal(20.0)


## Owner item 89 (a): an ambush is a slip-past failed by 30 points or more; Ear for Trouble,
## held by anyone in the party, cancels it.
func test_a_slip_past_failed_by_thirty_is_an_ambush_unless_someone_has_ear_for_trouble() -> void:
	assert_float(EncounterDirector.AMBUSH_MARGIN).is_equal(30.0)
	assert_bool(EncounterDirector.ambush_margin_reached(50.0, 20.0)).override_failure_message("margin 30").is_true()
	assert_bool(EncounterDirector.ambush_margin_reached(49.0, 20.0)).override_failure_message("margin 29").is_false()
	assert_bool(EncounterDirector.ambush_margin_reached(95.0, 20.0)).is_true()
	assert_bool(EncounterDirector.ambush_margin_reached(10.0, 20.0)).override_failure_message("a pass").is_false()
	var plain: Array[PartyMember] = [_member()]
	var listening: Array[PartyMember] = [_member(), _holder(GeneralPerks.EAR_FOR_TROUBLE)]
	assert_bool(EncounterDirector.caught_unaware(50.0, 20.0, plain)).is_true()
	assert_bool(EncounterDirector.caught_unaware(49.0, 20.0, plain)).is_false()
	assert_bool(EncounterDirector.caught_unaware(50.0, 20.0, listening)).is_false()
	assert_bool(EncounterDirector.caught_unaware(95.0, 20.0, listening)).is_false()


func test_field_mender_treats_one_injury_a_day_with_no_supplies() -> void:
	var state: Node = auto_free(GameStateScript.new())
	state.inventory = auto_free(Inventory.new())
	state.inventory.protoset = load("res://data/generated/gloot_prototree.json")
	var patient := _member()
	patient.id = "vex"
	patient.hp = 12
	var mender := _holder(GeneralPerks.FIELD_MENDER)
	mender.id = "serai"
	mender.display_name = "Serai"
	mender.hp = 9
	state.party.clear()
	state.party.append(patient)
	state.party.append(mender)
	for location: String in ["throat", "leg"]:
		patient.injuries[location] = {
			"injury_id": "test-%s" % location, "instance_id": "test-%s@%s|k1" % [location, location],
			"location_id": location, "severity": "serious", "applications": 1, "effects": {},
		}
	assert_array(InjuryTreatment.field_cards(state.party)).contains(["field-mender"])
	assert_array(InjuryTreatment.field_cards([patient])).not_contains(["field-mender"])
	var first := InjuryTreatment.commit(_mend_intent(patient, "throat", "serai"), state, false)
	assert_bool(bool(first["allowed"])).override_failure_message(str(first)).is_true()
	assert_dict(first["cost"]).is_equal({"gp": 0, "supply_item": "", "supply_quantity": 0})
	assert_bool(patient.injuries.has("throat")).is_false()
	var second := InjuryTreatment.quote(_mend_intent(patient, "leg", "serai"), state, false)
	assert_str(str(second["blocked_by"])).is_equal("remedy_spent")
	# Someone without the perk cannot use the card.
	var unskilled := InjuryTreatment.quote(_mend_intent(patient, "leg", "vex"), state, false)
	assert_str(str(unskilled["blocked_by"])).is_equal("unqualified")


func test_scavengers_eye_draws_once_more_and_never_changes_the_base_roll() -> void:
	var base := LootTableRegistry.roll(&"road-cache", 4242)
	var more := LootTableRegistry.roll(&"road-cache", 4242, {}, BuildEffects.extra_loot_rolls([_holder(GeneralPerks.SCAVENGERS_EYE)]))
	assert_int(more.size()).is_equal(base.size() + 1)
	assert_array(more.slice(0, base.size())).is_equal(base)
	var spoils := SpoilsTable.roll(&"loam-boar", 7421, 0)
	var extra := SpoilsTable.roll(&"loam-boar", 7421, 0, 1)
	assert_int(_quantity(extra)).is_equal(_quantity(spoils) + 1)
	assert_int(BuildEffects.extra_loot_rolls([_member()])).is_equal(0)


func test_lore_hoarder_marks_every_weakness_on_a_first_fight() -> void:
	var all_ids: Array[String] = []
	for row: Dictionary in CombatIdentityCatalog.weaknesses_for(&"bog-wight"):
		all_ids.append(str(row["id"]))
	assert_array(all_ids).is_not_empty()
	for with_perk: bool in [false, true]:
		GameState.combat_knowledge = {}
		var scholar := _holder(GeneralPerks.LORE_HOARDER) if with_perk else _member()
		var party: Array[PartyMember] = [scholar]
		GameState.party = party
		var battle: Node = auto_free((load("res://globals/battle.gd") as GDScript).new())
		var wight := BattleActor.new()
		wight.display_name = "Wight"
		wight.archetype_id = &"bog-wight"
		wight.hp = 10
		wight.max_hp = 10
		battle.enemies.assign([wight])
		battle.call("_prepare_enemy_knowledge")
		var found: Array[String] = []
		for weakness: StringName in GameState.discovered_weaknesses(&"bog-wight"):
			found.append(String(weakness))
		if with_perk:
			found.sort()
			all_ids.sort()
			assert_array(found).is_equal(all_ids)
		else:
			assert_int(found.size()).override_failure_message("a Reason-3 party knows less").is_less(all_ids.size())


func test_quiet_step_shortens_the_notice_radius_for_the_whole_party() -> void:
	assert_float(BuildEffects.notice_radius_scale([_member(), _holder(GeneralPerks.QUIET_STEP)])).is_equal(0.75)
	assert_float(BuildEffects.notice_radius_scale([_member()])).is_equal(1.0)
	# On a placed hostile: its alert sensor is sized from the party it will notice.
	for with_perk: bool in [false, true]:
		var party: Array[PartyMember] = [_member()]
		if with_perk:
			party.append(_holder(GeneralPerks.QUIET_STEP))
		GameState.party = party
		var root: Node2D = auto_free(Node2D.new())
		root.scene_file_path = "res://test/fixtures/hostile_field.tscn"
		add_child(root)
		var hostile := (load("res://actors/hostile/hostile.tscn") as PackedScene).instantiate() as Node2D
		hostile.name = "QuietStep%s" % ("On" if with_perk else "Off")
		hostile.set("unit_id", &"bog-wight")
		root.add_child(hostile)
		var shape := hostile.get_node("AlertSensor/CollisionShape2D") as CollisionShape2D
		var expected := float(hostile.get("alert_radius")) * (0.75 if with_perk else 1.0)
		assert_float((shape.shape as CircleShape2D).radius).is_equal_approx(expected, 0.01)


func _mend_intent(patient: PartyMember, location: String, practitioner_id: String) -> Dictionary:
	var identity := CombatInjury.record_identity(patient.injuries[location])
	return {
		"patient_id": patient.id, "instance_id": identity["instance_id"], "revision": identity["revision"],
		"card_id": "field-mender", "practitioner_id": practitioner_id,
	}


func _quantity(rows: Array[Dictionary]) -> int:
	var total := 0
	for row: Dictionary in rows:
		total += int(row.get("quantity", 1))
	return total


func _priced_item() -> Dictionary:
	for raw_id: Variant in (VendorData.VENDORS_DATA.data as Dictionary).keys():
		var vendor_id := str(raw_id)
		for row: Dictionary in VendorData.stock_for(vendor_id):
			var item_id := str(row.get("id", ""))
			if VendorData.price_for(vendor_id, item_id, true) >= 20:
				return {"vendor": vendor_id, "item": item_id}
	return {}
