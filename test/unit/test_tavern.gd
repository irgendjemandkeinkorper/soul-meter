extends GdUnitTestSuite

const TavernScript := preload("res://ui/screens/tavern.gd")

func test_format_recruit_subtext() -> void:
	var formatted := TavernScript.format_recruit_subtext("Ghorr", "River-Mother (Haeren)", 28, 32)
	assert_str(formatted).is_equal("Ghorr  •  River-Mother (Haeren)  •  HP 28/32")


func test_get_lock_reason_text_no_requirements() -> void:
	# Locked reason should be empty if requirements are met
	var reason := TavernScript.get_lock_reason_text(0.0, 10.0, 0.0, 5.0)
	assert_str(reason).is_empty()


func test_get_lock_reason_text_reputation_gate() -> void:
	# Locked reason when min reputation is not met
	var reason := TavernScript.get_lock_reason_text(10.0, 4.0, 0.0, 5.0)
	assert_str(reason).is_equal("Won't talk to you yet — needs Renown 10 (you have 4).")


func test_get_lock_reason_text_infamy_gate() -> void:
	# Locked reason when min infamy is not met
	var reason := TavernScript.get_lock_reason_text(0.0, 10.0, 8.0, 3.0)
	assert_str(reason).is_equal("Doesn't trust anyone this clean — needs Infamy 8 (you have 3).")


func test_get_lock_reason_text_both_gates_reputation_first() -> void:
	# Locked reason check when both are unmet, usually reputation takes precedence in get_lock_reason_text order
	var reason := TavernScript.get_lock_reason_text(10.0, 4.0, 8.0, 3.0)
	assert_str(reason).is_equal("Won't talk to you yet — needs Renown 10 (you have 4).")


func test_lead_line_keeps_the_demo_lead_as_it_was() -> void:
	var vex := PartyMember.new()
	vex.display_name = "Vex the Unbowed"
	vex.char_class = "Ironbrand (Kero)"
	vex.max_hp = 44
	assert_str(TavernScript.format_lead_line(vex)).is_equal("LEAD  •  Vex the Unbowed  •  Ironbrand  •  44 HP")
	assert_str(TavernScript.lead_short_name(vex)).is_equal("Vex")


func test_lead_line_names_a_chargen_protagonist() -> void:
	var lead := PartyMember.new()
	lead.display_name = "Tesser Vane"
	lead.char_class = "Flamebinder"
	lead.max_hp = 37
	assert_str(TavernScript.format_lead_line(lead)).is_equal("LEAD  •  Tesser Vane  •  Flamebinder  •  37 HP")
	assert_str(TavernScript.lead_short_name(lead)).is_equal("Tesser")


func test_the_picker_never_names_vex_for_a_chargen_lead() -> void:
	# The slice run's chargen character saw "LEAD • Vex the Unbowed • Ironbrand • 44 HP" and
	# "Confirm Vex's Company" at the Four Arms.
	var saved := GameState.to_dict().duplicate(true)
	var lead := PartyMember.new()
	lead.id = GameState.PROTAGONIST_ID
	lead.display_name = "Tesser Vane"
	lead.char_class = "Flamebinder"
	lead.max_hp = 37
	lead.hp = 37
	GameState.set_party([lead])
	var screen := auto_free((load("res://ui/screens/tavern.tscn") as PackedScene).instantiate()) as Control
	add_child(screen)
	await get_tree().process_frame
	var texts := PackedStringArray()
	for node: Node in screen.find_children("*", "", true, false):
		if node is Label:
			texts.append((node as Label).text)
		elif node is Button:
			texts.append((node as Button).text)
	var joined := "\n".join(texts)
	GameState.from_dict(saved)
	assert_str(joined).contains("LEAD  •  Tesser Vane  •  Flamebinder  •  37 HP")
	assert_str(joined).contains("Confirm Tesser's Company")
	assert_str(joined).contains("Tesser always leads")
	assert_str(joined).not_contains("Vex")
