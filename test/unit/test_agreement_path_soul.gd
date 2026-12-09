extends GdUnitTestSuite
## P2.6 (#599): where the all-Agreement path ends the chapter, played through the resolvers real
## play uses (side-quest Agreement outcomes, companion quests, the three main-quest rulings).
## R3 wants 40–50 from a start of 50. Owner item 75 (2026-12-09) chose A+D
## (`docs/design/agreement-spend-sizing-2026-12-09.md`): rulings −24 / −18 / −18, and companion
## quests credit Soul for two companions a chapter. These cases assert the R3 band.

const R3_LOW := 40.0
const R3_HIGH := 50.0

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
## Gauge passes 100 on the way and loses what it cannot hold, so this is the band's floor.
func test_critical_path_agreements_first_ends_inside_r3() -> void:
	_play_side_agreements()
	_play_companions(["serai-lun", "wyneth-hallow-tide"])
	assert_float(GameState.soul_meter).is_equal(100.0)
	_play_rulings()

	assert_float(GameState.soul_meter).is_equal(40.0)
	assert_float(GameState.soul_meter).is_between(R3_LOW, R3_HIGH)
	assert_int(_rows_with_prefix("quest:")).is_equal(5 + 2 + 3)


## The chapter's order: the Broken Muster, then Dom's acts of Agreement, then the Roar and the
## Deep Trial. Nothing is lost to the cap.
func test_critical_path_in_chapter_order_ends_inside_r3() -> void:
	_play_broken_muster()
	assert_float(GameState.soul_meter).is_equal(26.0)
	_play_side_agreements()
	_play_companions(["serai-lun", "wyneth-hallow-tide"])
	_play_roar()
	_play_deep_trial()

	assert_float(GameState.soul_meter).is_equal(46.0)
	assert_float(GameState.soul_meter).is_between(R3_LOW, R3_HIGH)


## The tavern can be revisited, so a completionist can resolve all six companion quests; only two
## credit Soul (lever D), so the ending is the critical path's.
func test_completionist_ends_inside_r3() -> void:
	_play_broken_muster()
	_play_side_agreements()
	_play_companions(QuestRegistry.COMPANION_QUESTS.keys())
	_play_roar()
	_play_deep_trial()

	assert_float(GameState.soul_meter).is_equal(46.0)
	assert_int(_rows_with_prefix("quest:companion_agreement:")).is_equal(2)


## The accepted cost of lever A (owner, 2026-12-09): a player who skips every act of Agreement
## reaches zero at the Deep Trial and is husked.
func test_skipping_every_agreement_husks_at_the_deep_trial() -> void:
	_play_broken_muster()
	_play_roar()
	assert_float(GameState.soul_meter).is_equal(8.0)
	assert_bool(GameState.is_husked()).is_false()
	_play_deep_trial()

	assert_float(GameState.soul_meter).is_equal(0.0)
	assert_bool(GameState.is_husked()).is_true()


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
	_play_broken_muster()
	_play_roar()
	_play_deep_trial()


func _play_broken_muster() -> void:
	QuestRegistry.offer(QuestRegistry.DORTHKOR_ROAD)
	for flag: String in QuestRegistry.DORTHKOR_ROAD.required_flags:
		GameState.set_flag(flag, true)
	GameState.set_flag("reported_bloodbellow", true)
	assert_bool(QuestRegistry.resolve_broken_muster(&"demons-first")).is_true()


func _play_roar() -> void:
	QuestRegistry.offer(QuestRegistry.UNANSWERED_ROAR)
	GameState.set_flag("chapter_roar_measured", true)
	QuestRegistry.UNANSWERED_ROAR.update()
	assert_bool(QuestRegistry.resolve_unanswered_roar("seal-the-measure")).is_true()


func _play_deep_trial() -> void:
	var deep_trial: FlagQuest = QuestRegistry.DEEP_TRIAL
	QuestRegistry.offer(deep_trial)
	for flag: String in deep_trial.required_flags:
		GameState.set_flag(flag, true)
	QuestRegistry.turn_in(deep_trial, "seal-the-ledge", false)
	assert_float(QuestRegistry.pay_ruling_cost(deep_trial, "seal-the-ledge")).is_greater(0.0)


func _rows_with_prefix(prefix: String) -> int:
	var count := 0
	for row: Dictionary in GameState.soul_log_entries():
		if str(row["cause"]).begins_with(prefix):
			count += 1
	return count
