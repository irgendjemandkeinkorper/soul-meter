extends GdUnitTestSuite

const SharedStateSnapshot := preload("res://test/helpers/shared_state_snapshot.gd")
## Leak report 2026-12-09: the shared state this suite found, put back when it ends.
var _shared_state_at_start: Dictionary = {}

var original_party: Array[PartyMember]
var original_flags: Dictionary
var original_renown: Dictionary
var original_autosave_reason: String


func before_test() -> void:
	original_party = GameState.party.duplicate()
	original_flags = GameState.flags.duplicate(true)
	original_renown = Renown.to_dict().duplicate(true)
	original_autosave_reason = SaveGame._pending_autosave_reason
	GameState.party = [GameState._make_vex()]
	GameState.flags.clear()
	Renown.from_dict({})
	SaveGame._pending_autosave_reason = ""


func after_test() -> void:
	GameState.party = original_party
	GameState.flags = original_flags
	Renown.from_dict(original_renown)
	SaveGame._pending_autosave_reason = original_autosave_reason


func test_roster_is_the_curated_six_and_excludes_fixed_lead() -> void:
	var names: PackedStringArray = []
	for candidate in GameState.recruitable_candidates():
		names.append(candidate.display_name)

	assert_int(names.size()).is_equal(6)
	assert_bool(names.has("Vex the Unbowed")).is_false()
	assert_bool(names.has("Serai-Lun")).is_true()
	assert_bool(names.has("Old Grumbrand")).is_true()
	assert_bool(names.has("Wyneth Hallow-Tide")).is_true()
	assert_bool(names.has("Ressa Quickfingers")).is_true()


func test_roster_carries_the_patron_each_recruit_answers_to() -> void:
	## `char_class` display strings ("River-Mother (Haeren)") already named these; this
	## checks the actual `PartyMember.patron` field dialogue conditions read, e.g.
	## `has_party_patron()` below and dialogue/iris_illepah.dialogue's Haeren-flavor line.
	var by_id := {}
	for candidate in GameState.recruitable_candidates():
		by_id[candidate.id] = candidate.patron

	assert_str(by_id.get("serai-lun")).is_equal("Maiiam")
	assert_str(by_id.get("old-grumbrand")).is_equal("Stuid")
	assert_str(by_id.get("wyneth-hallow-tide")).is_equal("Haeren")
	assert_str(by_id.get("ressa-quickfingers")).is_equal("Fickah")
	assert_str(by_id.get("korrath-ninefold")).is_equal("Kero")
	assert_str(by_id.get("maura-greyfen")).is_equal("Vhorr")


func test_has_party_patron_reflects_the_active_party_only() -> void:
	var wyneth := GameState.recruitable_candidates()[2]
	assert_str(wyneth.id).is_equal("wyneth-hallow-tide")

	assert_bool(GameState.has_party_patron("Haeren")).is_false()
	GameState.party.append(wyneth)
	assert_bool(GameState.has_party_patron("Haeren")).is_true()
	assert_bool(GameState.has_party_patron("Vhorr")).is_false()


func test_exactly_two_open_companions_are_ordered_after_vex() -> void:
	var candidates := GameState.recruitable_candidates()
	assert_bool(GameState.set_companions([candidates[0]])).is_false()
	assert_bool(GameState.set_companions([candidates[0], candidates[0]])).is_false()
	assert_bool(GameState.set_companions([candidates[0], candidates[1]])).is_true()

	assert_int(GameState.party.size()).is_equal(3)
	assert_str(GameState.party[0].id).is_equal(GameState.PROTAGONIST_ID)
	assert_str(GameState.party[1].id).is_equal("serai-lun")
	assert_str(GameState.party[2].id).is_equal("old-grumbrand")


## The tavern hands over fresh templates, so confirming the same two used to reset both of them.
func test_confirming_a_seated_companion_keeps_the_live_member() -> void:
	var first := GameState.recruitable_candidates()
	assert_bool(GameState.set_companions([first[0], first[1]])).is_true()
	var seated := GameState.party[1]
	seated.xp += 25
	seated.hp = 3
	var kept := seated.to_dict()

	var fresh := GameState.recruitable_candidates()
	assert_bool(GameState.set_companions([fresh[1], fresh[0]])).is_true()
	assert_object(GameState.party[2]).is_same(seated)
	assert_dict(GameState.party[2].to_dict()).is_equal(kept)


func test_gated_companions_cannot_bypass_renown_validation() -> void:
	var candidates := GameState.recruitable_candidates()
	var korrath := candidates[4]

	assert_bool(GameState.set_companions([candidates[0], korrath])).is_false()
	Renown.gain_reputation("player", 10.0, "test", "test")
	assert_bool(GameState.set_companions([candidates[0], korrath])).is_true()


func test_apply_created_character_replaces_the_lead_identity_in_place() -> void:
	var built := PartyMember.new()
	built.id = "whatever-chargen-typed"
	built.display_name = "Sera"
	built.race = "Vael"

	GameState.apply_created_character(built)

	assert_int(GameState.party.size()).is_equal(1)
	assert_str(GameState.party[0].id).is_equal(GameState.PROTAGONIST_ID)
	assert_str(GameState.party[0].display_name).is_equal("Sera")
	assert_bool(GameState.has_created_character()).is_true()
	# protagonist()/companions() must keep resolving by the stable id afterward.
	assert_object(GameState.protagonist()).is_equal(GameState.party[0])


func test_custom_recruit_chargen_is_off_by_default_and_unlockable() -> void:
	assert_bool(GameState.custom_recruit_chargen_unlocked()).is_false()
	GameState.unlock_custom_recruit_chargen()
	assert_bool(GameState.custom_recruit_chargen_unlocked()).is_true()


func test_add_custom_recruit_surfaces_in_recruitable_candidates() -> void:
	var original_custom_recruits := GameState.custom_recruits.duplicate()
	GameState.custom_recruits.clear()

	var built := PartyMember.new()
	built.id = "player-made-recruit"
	built.display_name = "Vann"
	GameState.add_custom_recruit(built)

	var names: PackedStringArray = []
	for candidate in GameState.recruitable_candidates():
		names.append(candidate.display_name)
	assert_bool(names.has("Vann")).is_true()

	GameState.custom_recruits = original_custom_recruits


func test_refill_party_breath_restores_active_party_to_maximum() -> void:
	GameState.party[0].breath_max = 15
	GameState.party[0].breath = 2
	GameState.refill_party_breath()

	assert_int(GameState.party[0].breath).is_equal(15)



func before() -> void:
	_shared_state_at_start = SharedStateSnapshot.capture()


func after() -> void:
	SharedStateSnapshot.restore(_shared_state_at_start)
