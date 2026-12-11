extends GdUnitTestSuite
## Owner item 56 (b), 2026-12-11: an inn rest heals the party to full for a PROVISIONAL price.

var _state_before: Dictionary


func before_test() -> void:
	_state_before = GameState.to_dict()


func after_test() -> void:
	GameState.from_dict(_state_before)


func _hurt_party() -> Array[PartyMember]:
	var hurt := PartyMember.new()
	hurt.id = "gdunit-hurt"
	hurt.display_name = "Hurt"
	hurt.max_hp = 20
	hurt.hp = 0
	hurt.breath_max = 15
	hurt.breath = 3
	var whole := PartyMember.new()
	whole.id = "gdunit-whole"
	whole.display_name = "Whole"
	whole.max_hp = 12
	whole.hp = 12
	var members: Array[PartyMember] = [hurt, whole]
	GameState.set_party(members)
	return members


func test_a_rest_heals_everyone_to_full_for_its_price() -> void:
	var members := _hurt_party()
	GameState.set_gp(50)
	assert_bool(GameState.party_needs_rest()).is_true()

	assert_bool(GameState.rest_at_inn()).is_true()

	assert_int(GameState.gp).is_equal(50 - GameState.INN_REST_PRICE_GP)
	assert_int(members[0].hp).is_equal(20)
	assert_int(members[0].breath).is_equal(15)
	assert_int(members[1].hp).is_equal(12)
	assert_bool(GameState.party_needs_rest()).is_false()


func test_a_rest_nobody_needs_charges_nothing() -> void:
	var members := _hurt_party()
	members[0].hp = members[0].max_hp
	members[0].breath = members[0].breath_max
	GameState.set_gp(50)

	assert_bool(GameState.rest_at_inn()).is_false()
	assert_int(GameState.gp).is_equal(50)


func test_a_rest_the_party_cannot_pay_for_heals_no_one() -> void:
	var members := _hurt_party()
	GameState.set_gp(GameState.INN_REST_PRICE_GP - 1)

	assert_bool(GameState.rest_at_inn()).is_false()
	assert_int(members[0].hp).is_equal(0)
	assert_int(GameState.gp).is_equal(GameState.INN_REST_PRICE_GP - 1)
