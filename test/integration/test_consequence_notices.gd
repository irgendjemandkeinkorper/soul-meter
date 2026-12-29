extends GdUnitTestSuite

const NOTICE_SCENE := preload("res://ui/hud/consequence_notices.tscn")
const ConsequenceNoticesScript := preload("res://ui/hud/consequence_notices.gd")

var _reputation_before: Dictionary = {}
var _renown_before: Dictionary = {}
var _paused_before: bool = false
var _game_state_before: Dictionary = {}


func before_test() -> void:
	_reputation_before = Reputation.to_dict()
	_renown_before = Renown.to_dict()
	_game_state_before = GameState.to_dict()
	_paused_before = get_tree().paused
	get_tree().paused = false
	Reputation.from_dict({})
	Renown.from_dict({})


func after_test() -> void:
	get_tree().paused = false
	Reputation.from_dict(_reputation_before)
	Renown.from_dict(_renown_before)
	GameState.from_dict(_game_state_before)
	get_tree().paused = _paused_before


func test_ledger_signals_show_each_event_once_without_numeric_values() -> void:
	var notices: ConsequenceNoticesScript = _notices()
	var reputation_event: ReputationEvent = Reputation.record(
		"vex", "the-iron-companies", 47.5, "Sheltered the strikers", "test"
	)
	Renown.gain_reputation("vex", 91.25, "Carried the warning", "test")
	Reputation.reputation_changed.emit("the-iron-companies", 999.0, reputation_event)

	var texts: Array[String] = notices.visible_notice_texts()
	assert_array(texts).contains_exactly([
		"THE IRON COMPANIES WILL REMEMBER — Sheltered the strikers",
		"WORD OF YOU SPREADS — Carried the warning",
	])
	assert_int(notices.pending_notice_count()).is_equal(0)
	for notice_text: String in texts:
		assert_bool(_contains_digit(notice_text)).is_false()
		assert_bool(notice_text.contains("47.5")).is_false()
		assert_bool(notice_text.contains("91.25")).is_false()
		assert_bool(notice_text.contains("999")).is_false()


func test_queue_preserves_fifo_order_and_caps_visible_notices_at_three() -> void:
	var notices: ConsequenceNoticesScript = _notices(0.08)
	for cause: String in ["First oath", "Second oath", "Third oath", "Fourth oath"]:
		Reputation.record("vex", "iron-companies", 12.0, cause, "test")

	assert_array(notices.visible_notice_texts()).contains_exactly([
		"IRON COMPANIES WILL REMEMBER — First oath",
		"IRON COMPANIES WILL REMEMBER — Second oath",
		"IRON COMPANIES WILL REMEMBER — Third oath",
	])
	assert_int(notices.pending_notice_count()).is_equal(1)

	# Wait on the queue, not the clock: a fixed 140 ms raced the 0.1 s notice lifetime on a slow
	# headless frame, so the fourth notice was sometimes still pending when it was read.
	var deadline := Time.get_ticks_msec() + 2000
	while notices.pending_notice_count() > 0 and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert_int(notices.pending_notice_count()).is_equal(0)
	var after_first_exit: Array[String] = notices.visible_notice_texts()
	assert_int(after_first_exit.size()).is_less_equal(3)
	assert_array(after_first_exit).contains(["IRON COMPANIES WILL REMEMBER — Fourth oath"])


## Owner item 54 (B). With no coin taken, the line says nothing of coin.
func test_the_wake_line_names_the_place_and_the_coin_only_when_some_was_taken() -> void:
	var notices: ConsequenceNoticesScript = _notices()
	notices.announce_wake("Dom", 40)
	notices.announce_wake("Dom", 0)
	assert_array(notices.visible_notice_texts()).contains_exactly([
		"You wake in Dom, sore and lighter by 40 gp.",
		"You wake in Dom, sore.",
	])


## Every place a lost fight can wake the party has a name to put in the line.
func test_every_wake_destination_has_a_name() -> void:
	for hub: Dictionary in FastTravelRegistry.all():
		assert_str(GameFlow.wake_place_name(hub["id"])).is_equal(hub["display_name"])
	assert_str(GameFlow.wake_place_name(BattleResult.TRIAL_HALL_WAKE)).is_equal("the Lower Trial Hall")


## The flow's half: the line shows on the scene arrived at, once.
func test_arriving_from_a_lost_fight_shows_the_wake_line_once() -> void:
	var town: Node = auto_free(load("res://world/starting_town.tscn").instantiate())
	add_child(town)
	await get_tree().process_frame
	var notices := town.get_node("FieldHUD/ConsequenceNotices") as ConsequenceNotices
	var shown: Array[String] = []
	notices.notice_shown.connect(func(text: String) -> void: shown.append(text))
	GameFlow._wake_notice_hub = &"dom"
	GameFlow._wake_notice_coin = 40
	GameFlow._announce_wake()
	GameFlow._announce_wake()
	assert_int(shown.count("You wake in Dom, sore and lighter by 40 gp.")).is_equal(1)


func test_paused_tree_defers_events_until_gameplay_resumes() -> void:
	var notices: ConsequenceNoticesScript = _notices()
	get_tree().paused = true
	Renown.gain_infamy("vex", 35.0, "Defied the tribunal", "test")

	assert_array(notices.visible_notice_texts()).is_empty()
	assert_int(notices.pending_notice_count()).is_equal(1)

	get_tree().paused = false
	await get_tree().process_frame
	assert_array(notices.visible_notice_texts()).contains_exactly([
		"WORD OF YOU SPREADS — Defied the tribunal",
	])
	assert_int(notices.pending_notice_count()).is_equal(0)


func test_a_companion_speaks_the_protagonist_into_and_out_of_the_hollowing() -> void:
	# #286: the hollowed protagonist has stopped volunteering, so the transition
	# reaches the player through somebody who travels with them.
	var notices: ConsequenceNoticesScript = _notices()
	_seat_party(["wyneth-hallow-tide"])

	GameState.set_soul_meter(0.0)
	GameState.set_soul_meter(5.0)

	assert_array(notices.visible_notice_texts()).contains_exactly([
		'WYNETH HALLOW-TIDE — "%s"' % CompanionBarks.line(
			"wyneth-hallow-tide", CompanionBarks.HOLLOWED
		),
		'WYNETH HALLOW-TIDE — "%s"' % CompanionBarks.line(
			"wyneth-hallow-tide", CompanionBarks.RETURNED
		),
	])


func test_an_unwitnessed_hollowing_posts_no_notice() -> void:
	var notices: ConsequenceNoticesScript = _notices()
	_seat_party([])

	GameState.set_soul_meter(0.0)

	assert_array(notices.visible_notice_texts()).is_empty()
	assert_int(notices.pending_notice_count()).is_equal(0)


func _seat_party(companion_ids: Array) -> void:
	var lead := PartyMember.new()
	lead.id = GameState.PROTAGONIST_ID
	lead.display_name = GameState.PROTAGONIST_NAME
	var members: Array[PartyMember] = [lead]
	for companion: PartyMember in GameState.recruitable_candidates():
		if companion.id in companion_ids:
			members.append(companion)
	GameState.party = members


func _notices(hold_seconds: float = 10.0) -> ConsequenceNoticesScript:
	var notices: ConsequenceNoticesScript = (
		auto_free(NOTICE_SCENE.instantiate()) as ConsequenceNoticesScript
	)
	notices.hold_seconds = hold_seconds
	notices.slide_seconds = 0.01
	notices.fade_seconds = 0.01
	get_tree().root.add_child(notices)
	return notices


func _contains_digit(value: String) -> bool:
	for character: String in value:
		if character >= "0" and character <= "9":
			return true
	return false


func test_a_level_gained_is_announced_and_a_perk_level_says_so() -> void:
	var notices: ConsequenceNoticesScript = _notices()
	var member := PartyMember.new()
	member.id = "gdunit-vex"
	member.display_name = "Vex"
	GameState.set_party([member] as Array[PartyMember])

	GameState.xp_awarded.emit(40, "quest", {"gdunit-vex": 2, "gdunit-stranger": 3})

	assert_array(notices.visible_notice_texts()).contains_exactly([
		"VEX REACHES LEVEL 2 — a perk awaits on the sheet",
		"GDUNIT-STRANGER REACHES LEVEL 3 — skill points to spend",
	])
	assert_int(notices.pending_notice_count()).is_equal(0)


## Owner item 73d: a milestone level is announced like any other level, for the active party.
func test_a_milestone_level_is_announced_for_the_party() -> void:
	var notices: ConsequenceNoticesScript = _notices()
	var member := PartyMember.new()
	member.id = "gdunit-vex"
	member.display_name = "Vex"
	GameState.set_party([member] as Array[PartyMember])

	GameState.milestone_level_granted.emit(&"gdunit_milestone", {"gdunit-vex": 3, "gdunit-bench": 4})

	assert_array(notices.visible_notice_texts()).contains_exactly([
		"VEX REACHES LEVEL 3 — skill points to spend",
	])


func test_an_award_without_a_level_says_nothing() -> void:
	var notices: ConsequenceNoticesScript = _notices()

	GameState.xp_awarded.emit(15, "kill", {})

	assert_array(notices.visible_notice_texts()).is_empty()
