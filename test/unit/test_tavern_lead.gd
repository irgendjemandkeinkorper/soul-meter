extends GdUnitTestSuite
## #667: the Four Arms picker names the party's real lead, not a hard-coded Vex.

const Tavern := preload("res://ui/screens/tavern.gd")


func test_a_chargen_hero_leads_under_their_own_name_and_class() -> void:
	var hero := PartyMember.new()
	hero.display_name = "Tesser Vane"
	hero.char_class = "Ironbrand (Kero)"
	hero.max_hp = 30
	assert_str(Tavern.lead_line(hero)).is_equal("LEAD  •  Tesser Vane  •  Ironbrand  •  30 HP")
	assert_str(Tavern.lead_first_name(hero)).is_equal("Tesser")


func test_the_demo_party_reads_exactly_as_before() -> void:
	var vex := PartyMember.new()
	vex.display_name = "Vex the Unbowed"
	vex.char_class = "Ironbrand"
	vex.max_hp = 44
	assert_str(Tavern.lead_line(vex)).is_equal("LEAD  •  Vex the Unbowed  •  Ironbrand  •  44 HP")
	assert_str(Tavern.lead_first_name(vex)).is_equal("Vex")


func test_no_protagonist_falls_back_to_the_canon_lead_name() -> void:
	assert_str(Tavern.lead_line(null)).is_equal("LEAD  •  Vex the Unbowed")
	assert_str(Tavern.lead_first_name(null)).is_equal("Vex")
