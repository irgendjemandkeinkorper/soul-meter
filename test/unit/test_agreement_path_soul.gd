extends GdUnitTestSuite
## P2.6 (#599): where the all-Agreement path ends the chapter, played through the resolvers real
## play uses (side-quest Agreement outcomes, companion quests, the three main-quest rulings).
## R3 wants 40–50 from a start of 50. These cases pin TODAY's baseline so any change to the
## Agreement income or the ruling costs shows here; once the owner sizes the unavoidable spend
## (`docs/design/agreement-spend-sizing-2026-12-09.md`), they flip to assert the R3 band.

## The five side-quest acts of Agreement (owner item 42 (5)).
const AGREEMENTS := [
	["LIVING_TAG", "restore-the-name"],
	["UNCLAIMED_BED", "return-the-name"],
	["COLD_BOWL", "bring-them-home"],
	["RAINBOUND_REGISTER", "restore-the-entry"],
	["INSTRUMENT_STAKE", "hold-the-stake"],
]

var _game_state_before: Dictionary
var _reputation_before: Dictionary
var _renown_before: Dictionary
var _quests_before: Dictionary
var _zhavar_before: Dictionary
var _autosave_before: String
var _party_before: Array[PartyMember] = []


func before_test() -> void:
	_party_before = GameState.party.duplicate()
	_game_state_before = GameState.to_dict()
	_reputation_before = Reputation.to_dict().duplicate(true)
	_renown_before = Renown.to_dict().duplicate(true)
	_quests_before = QuestRegistry.to_dict().duplicate(true)
	_zhavar_before = SaveGame.zhavar.duplicate(true)
	_autosave_before = SaveGame._pending_autosave_reason
	SaveGame.zhavar.clear()
	GameState.flags.clear()
	Reputation.from_dict({})
	Renown.from_dict({})
	QuestRegistry.reset()
	GameState.set_soul_meter_with_cause(50.0, "test:start")
	GameState.clear_soul_log()


func after_test() -> void:
	QuestRegistry.reset()
	QuestRegistry.from_dict(_quests_before)
	GameState.from_dict(_game_state_before)
	GameState.party = _party_before
	Reputation.from_dict(_reputation_before)
	Renown.from_dict(_renown_before)
	SaveGame.zhavar = _zhavar_before.duplicate(true)
	SaveGame._pending_autosave_reason = _autosave_before
	UIManager.reset_reward_reveals()


## Two companions (the tavern's party size), every side-quest Agreement, then the rulings: the
## Gauge passes 100 on the way and loses what it cannot hold.
func test_baseline_critical_path_ends_at_80() -> void:
	_play_side_agreements()
	_play_companions(["serai-lun", "wyneth-hallow-tide"])
	assert_float(GameState.soul_meter).is_equal(100.0)
	_play_rulings()

	assert_float(GameState.soul_meter).is_equal(80.0)
	assert_int(_rows_with_prefix("quest:")).is_equal(5 + 2 + 3)


## The rulings first, then every act: income lands after the costs and nothing is lost to the cap.
func test_baseline_critical_path_rulings_first_ends_at_86() -> void:
	_play_rulings()
	assert_float(GameState.soul_meter).is_equal(30.0)
	_play_side_agreements()
	_play_companions(["serai-lun", "wyneth-hallow-tide"])

	assert_float(GameState.soul_meter).is_equal(86.0)


## The tavern can be revisited, so a completionist can resolve all six companion quests: +88 of
## income against −20 of rulings. The Gauge reaches 100 whatever the order.
func test_baseline_completionist_reaches_the_cap() -> void:
	_play_rulings()
	_play_side_agreements()
	_play_companions(QuestRegistry.COMPANION_QUESTS.keys())

	assert_float(GameState.soul_meter).is_equal(100.0)


func _play_side_agreements() -> void:
	for pair: Array in AGREEMENTS:
		var quest: DomSideQuest = QuestRegistry.get(pair[0])
		assert_bool(QuestRegistry.offer_side_quest(quest)).override_failure_message(pair[0]).is_true()
		for flag: String in quest.required_flags:
			GameState.set_flag(flag, true)
		assert_bool(QuestRegistry.resolve_side_quest(quest, StringName(pair[1]))).override_failure_message(
			"%s:%s" % pair
		).is_true()


func _play_companions(ids: Array) -> void:
	for id: String in ids:
		var quest: FlagQuest = QuestRegistry.COMPANION_QUESTS[id]
		QuestRegistry.offer(quest)
		assert_bool(QuestRegistry.resolve_companion_quest(id, quest, 6.0, "test")).override_failure_message(
			id
		).is_true()


func _play_rulings() -> void:
	QuestRegistry.offer(QuestRegistry.DORTHKOR_ROAD)
	for flag: String in QuestRegistry.DORTHKOR_ROAD.required_flags:
		GameState.set_flag(flag, true)
	GameState.set_flag("reported_bloodbellow", true)
	assert_bool(QuestRegistry.resolve_broken_muster(&"demons-first")).is_true()

	QuestRegistry.offer(QuestRegistry.UNANSWERED_ROAR)
	GameState.set_flag("chapter_roar_measured", true)
	QuestRegistry.UNANSWERED_ROAR.update()
	# #713: the ruling also waits on Gaath's read-back.
	assert_bool(QuestRegistry.carry_roar_measure()).is_true()
	assert_bool(QuestRegistry.resolve_unanswered_roar("seal-the-measure")).is_true()

	var deep_trial: FlagQuest = QuestRegistry.DEEP_TRIAL
	QuestRegistry.offer(deep_trial)
	for flag: String in deep_trial.required_flags:
		GameState.set_flag(flag, true)
	QuestRegistry.turn_in(deep_trial, "seal-the-ledge", false)
	assert_float(QuestRegistry.pay_ruling_cost(deep_trial, "seal-the-ledge")).is_equal(6.0)


func _rows_with_prefix(prefix: String) -> int:
	var count := 0
	for row: Dictionary in GameState.soul_log_entries():
		if str(row["cause"]).begins_with(prefix):
			count += 1
	return count
