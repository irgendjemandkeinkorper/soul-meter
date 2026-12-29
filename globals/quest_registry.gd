extends Node
## QuestRegistry — the reachable-by-expression surface for quest content.
## Dialogue Manager `do`/`if` lines can't preload() a .tres inline, so named
## quest resources live here as consts (same reason Reputation/GameState are
## autoloads). QuestSystem stays the actual pool/state authority; this just
## keeps dialogue lines readable and keeps fetch-quest progress live as the
## inventory changes.

signal quest_rewards_granted(summary: Dictionary)
## Quest news for the field (Q2, docs/design/quest-system-sprint-2026-11-26.md). Both arrive one
## idle frame after the change, never for a quest a load restored, and never for a quest that
## finished in the same moment: completion has its own reward reveal.
signal quest_taken_up(quest: Quest)
signal quest_step_reached(quest: Quest, objective: String)
## Q3: the quest the player tracks changed; null when tracking let go.
signal pinned_quest_changed(quest: Quest)
## #732: a soft deadline passed and the quest's worse outcome now stands.
signal quest_lapsed(quest: FlagQuest)

const LOAMROOT_SPRIGS: FetchQuest = preload("res://quests/loamroot_sprigs.tres")
const DORTHKOR_ROAD: FlagQuest = preload("res://quests/dorthkor_road.tres")
const DEEP_TRIAL: FlagQuest = preload("res://quests/deep_trial.tres")
## Act I's closing beat (#246). See docs/act-one-beat-sheet.md: the Act I spine
## already shipped as FIELD_DEBT -> DORTHKOR_ROAD -> DEEP_TRIAL; what was missing
## was the design doc's second half ("rites that should banish don't bite") and
## the Act II hook, which appeared nowhere in the tree.
const UNANSWERED_ROAR: FlagQuest = preload("res://quests/main/the_unanswered_roar.tres")
const BELLHOUSE_REPAIR: FlagQuest = preload("res://quests/bellhouse_repair.tres")
const FIELD_DEBT: FlagQuest = preload("res://quests/field_debt.tres")
const DISHONEST_CASKS: DomSideQuest = preload("res://quests/dom_dishonest_casks.tres")
const LIVING_TAG: DomSideQuest = preload("res://quests/dom_living_tag.tres")
const UNCLAIMED_BED: DomSideQuest = preload("res://quests/dom_unclaimed_bed.tres")
const COLD_BOWL: DomSideQuest = preload("res://quests/dom_cold_bowl.tres")
const RAINBOUND_REGISTER: DomSideQuest = preload("res://quests/dom_rainbound_register.tres")
const LAST_SAFE_COURSE: DomSideQuest = preload("res://quests/dom_last_safe_course.tres")
const FIFTH_ECHO: DomSideQuest = preload("res://quests/dom_fifth_echo.tres")
const MARCHING_KNOTS: DomSideQuest = preload("res://quests/dom_marching_knots.tres")
const ASH_IN_THE_RAIN: DomSideQuest = preload("res://quests/dom_ash_in_the_rain.tres")
const SMOOTHED_WEIGHTS: DomSideQuest = preload("res://quests/dom_smoothed_weights.tres")
const INSTRUMENT_STAKE: DomSideQuest = preload("res://quests/hollowmere_instrument_stake.tres")
## S8 (#302): side quests 5-10 ship VISIBLE and unfinished. See StubSideQuest.
const STUB_CADENCE: StubSideQuest = preload("res://quests/stub_impossible_cadence.tres")
const STUB_CONDITION: StubSideQuest = preload("res://quests/stub_hidden_condition.tres")
const STUB_MESSAGE: StubSideQuest = preload("res://quests/stub_compromised_message.tres")
const STUB_ROLLS: StubSideQuest = preload("res://quests/stub_two_muster_rolls.tres")
const STUB_LEDGE: StubSideQuest = preload("res://quests/stub_forbidden_ledge.tres")
const STUB_TALLY: StubSideQuest = preload("res://quests/stub_incomplete_tally.tres")
const SERAI_LUN_QUEST: FlagQuest = preload("res://quests/serai_lun_mirror_line.tres")
const WYNETH_QUEST: FlagQuest = preload("res://quests/wyneth_hallow_tide_kept_name.tres")
const GRUMBRAND_QUEST: FlagQuest = preload("res://quests/old_grumbrand_the_last_reading.tres")
const RESSA_QUEST: FlagQuest = preload("res://quests/ressa_quickfingers_open_hand.tres")
const KORRATH_QUEST: FlagQuest = preload("res://quests/korrath_ninefold_proof_asked.tres")
const MAURA_QUEST: FlagQuest = preload("res://quests/maura_greyfen_name_and_deed.tres")
const DOM_SIDE_QUEST_DIALOGUE_PATH := "res://dialogue/dom_side_quests.dialogue"
const MARSHAL_DIALOGUE_PATH := "res://dialogue/marshal_coiljaw.dialogue"
const COUNCIL_ELDER_DIALOGUE_PATH := "res://dialogue/council_elder.dialogue"
const UNANSWERED_ROAR_DIALOGUE_PATH := "res://dialogue/main/unanswered_roar.dialogue"

## FR-505 companion personal quests. Keyed by the recruit's `PartyMember.id`
## (see globals/game_state.gd's recruitable_candidates()). A companion with no
## entry here simply has no personal-quest content authored yet — that's an
## explicit content gap, not a hidden one; see CLAUDE.md's status notes.
const COMPANION_QUESTS := {
	"serai-lun": SERAI_LUN_QUEST,
	"wyneth-hallow-tide": WYNETH_QUEST,
	"old-grumbrand": GRUMBRAND_QUEST,
	"ressa-quickfingers": RESSA_QUEST,
	"korrath-ninefold": KORRATH_QUEST,
	"maura-greyfen": MAURA_QUEST,
}
const COMPANION_QUEST_COMPLETION_FLAGS := {
	"serai-lun": "party_serai_lun_resolved",
	"wyneth-hallow-tide": "party_wyneth_resolved",
	"old-grumbrand": "party_grumbrand_resolved",
	"ressa-quickfingers": "party_ressa_quickfingers_resolved",
	"korrath-ninefold": "party_korrath_ninefold_resolved",
	"maura-greyfen": "party_maura_greyfen_resolved",
}
const COMPANION_QUEST_DIALOGUE := {
	"serai-lun": "res://dialogue/companions/serai_lun.dialogue",
	"wyneth-hallow-tide": "res://dialogue/companions/wyneth_hallow_tide.dialogue",
	"old-grumbrand": "res://dialogue/companions/old_grumbrand.dialogue",
	"ressa-quickfingers": "res://dialogue/companions/ressa_quickfingers.dialogue",
	"korrath-ninefold": "res://dialogue/companions/korrath_ninefold.dialogue",
	"maura-greyfen": "res://dialogue/companions/maura_greyfen.dialogue",
}
const DOM_SIDE_QUESTS: Array[DomSideQuest] = [
	DISHONEST_CASKS,
	LIVING_TAG,
	UNCLAIMED_BED,
	COLD_BOWL,
	RAINBOUND_REGISTER,
	LAST_SAFE_COURSE,
	FIFTH_ECHO,
	MARCHING_KNOTS,
	ASH_IN_THE_RAIN,
	SMOOTHED_WEIGHTS,
]
## Choice-resolved side quests outside Dom (owner item 25, 2026-10-30: the Hollowmere stake is
## Chapter 1's re-Agreed place). Kept out of DOM_SIDE_QUESTS, whose size is Dom's "RESOLVED n"
## denominator on the chapter-complete screen; they route through `_registered_side_quests()`.
const FIELD_SIDE_QUESTS: Array[DomSideQuest] = [INSTRUMENT_STAKE]
## The six S8 stubs. Deliberately NOT in DOM_SIDE_QUESTS or FIELD_SIDE_QUESTS: those are
## the RESOLVABLE side quests and `ui/screens/chapter_complete.gd` renders
## "RESOLVED n / resolvable_side_quests().size()", so counting six unfinishable threads
## in that denominator would report the player failed six quests they were never given a
## way to finish. They join the routed set through `_registered_side_quests()`,
## which is what makes each giver's dialogue resolve to the stub.
const STUB_SIDE_QUESTS: Array[StubSideQuest] = [
	STUB_CADENCE,
	STUB_CONDITION,
	STUB_MESSAGE,
	STUB_ROLLS,
	STUB_LEDGE,
	STUB_TALLY,
]
const STUB_SIDE_QUEST_DIALOGUE_PATH := "res://dialogue/dom_side_quest_stubs.dialogue"
const ALL_QUESTS: Array[Quest] = [
	LOAMROOT_SPRIGS,
	DORTHKOR_ROAD,
	DEEP_TRIAL,
	UNANSWERED_ROAR,
	BELLHOUSE_REPAIR,
	FIELD_DEBT,
	DISHONEST_CASKS,
	LIVING_TAG,
	UNCLAIMED_BED,
	COLD_BOWL,
	RAINBOUND_REGISTER,
	LAST_SAFE_COURSE,
	FIFTH_ECHO,
	MARCHING_KNOTS,
	ASH_IN_THE_RAIN,
	SMOOTHED_WEIGHTS,
	INSTRUMENT_STAKE,
	SERAI_LUN_QUEST,
	WYNETH_QUEST,
	GRUMBRAND_QUEST,
	RESSA_QUEST,
	KORRATH_QUEST,
	MAURA_QUEST,
]
const STORY_QUESTS: Array[Quest] = [DEEP_TRIAL, DORTHKOR_ROAD, UNANSWERED_ROAR]

var _runtime_quests: Array[DomSideQuest] = []
var _runtime_dialogue_resources: Dictionary = {}
## Quest news waiting for the end of the frame (see `quest_taken_up`). `_told_stage` is the step
## each active FlagQuest was last announced (or restored, or offered) at, by quest id; a step is
## news only when the quest has moved past it.
var _news_taken_up: Array[Quest] = []
var _told_stage: Dictionary = {}
var _news_queued := false
## Q3: the id of the quest the player tracks, -1 for none. It rides in the save as the optional
## `quests.pinned` key; a save without it (or with an id that is not active) tracks nothing.
var _pinned_id := -1

## P2.1 (#594), owner item 42 (2), 2026-12-06: each main-quest ruling costs Soul, the same on
## every option, so the cost is the ruling's weight rather than a lever between options.
## PROVISIONAL numbers (−8 / −6 / −6). `docs/design/paradox-routes-2026-11-08.md` §3. The chip on
## each ruling option reads this table (DialogueChoiceInfo), so what is shown is what is paid.
const RULING_SOUL_COSTS := {
	"res://quests/dorthkor_road.tres": 8.0,
	"res://quests/main/the_unanswered_roar.tres": 6.0,
	"res://quests/deep_trial.tres": 6.0,
}
## Set once a ruling's Soul cost is paid, so no replayed line can charge it twice.
const RULING_SOUL_PAID_FLAG_PREFIX := "soul_ruling_paid_"

const BROKEN_MUSTER_RULINGS := {
	"demons-first": {
		"reputation": [
			{
				"faction": "iron-companies",
				"delta": 12.0,
				"cause": "Called Dom to meet the demon vanguard first",
			},
			{
				"faction": "ironbrand-sentinels",
				"delta": -2.0,
				"cause": "Put the dead muster behind the immediate breach",
			},
		],
		"renown": 10.0,
		"renown_cause": "Brought Dom proof of the broken muster",
	},
	"dead-first": {
		"reputation": [
			{
				"faction": "ironbrand-sentinels",
				"delta": 12.0,
				"cause": "Recognized the dead muster as Dom's deeper threat",
			},
			{
				"faction": "iron-companies",
				"delta": -2.0,
				"cause": "Diverted soldiers from the immediate demon road",
			},
		],
		"renown": 10.0,
		"renown_cause": "Brought Dom proof of the broken muster",
	},
	"hold-both": {
		"requires_centered_soul": true,
		"reputation": [
			{
				"faction": "iron-companies",
				"delta": 7.0,
				"cause": "Persuaded Dom to hold both advancing fronts",
			},
			{
				"faction": "ironbrand-sentinels",
				"delta": 7.0,
				"cause": "Persuaded Dom to hold both advancing fronts",
			},
		],
		"renown": 14.0,
		"renown_cause": "Made Dom bear the honest cost of two fronts",
		"karma": 10.0,
		"karma_cause": "Refused to call either line expendable",
	},
}

## Act I's closing rulings (#246). Faction ids are the lore vault's kebab ids.
##
## `carry-it-yourself` deliberately carries NO reputation and NO renown. Keeping
## the measurement is not a crime and no ledger should treat it as one; its cost
## is that the player is now the only person in Dom holding a true number and
## nobody knows to ask them for it. The absence is asserted in the e2e suite so a
## later reader cannot mistake it for a row someone forgot to fill in.
## Karma is the one ledger that sees it (owner item 21): bearing the shortfall alone
## and unwitnessed is RFC-0007's banking case, worth +15.
const ACT_ONE_HOOK_RULINGS := {
	"sound-the-shortfall": {
		"reputation": [
			{
				"faction": "kord-rite",
				"delta": 12.0,
				"cause": "Said the Constant was reading short where the Arms could hear",
			},
			{
				"faction": "trial-council",
				"delta": -6.0,
				"cause": "Took the Council's private number into the open",
			},
		],
		"renown": 12.0,
		"renown_cause": "Told Dom what its own rite was no longer answering",
		"karma": 10.0,
		"karma_cause": "Took the truth of the Roar into the open",
	},
	"seal-the-measure": {
		"reputation": [
			{
				"faction": "trial-council",
				"delta": 12.0,
				"cause": "Gave the Council the only honest count of the Roar",
			},
			{
				"faction": "kord-rite",
				"delta": -4.0,
				"cause": "Left the Lip Shrines to keep guessing",
			},
		],
		"renown": 4.0,
		"renown_cause": "Carried a hard measurement to the bench that asked for it",
		"karma": -5.0,
		"karma_cause": "Gave an honest count in private and left the shrines guessing",
	},
	"carry-it-yourself": {
		"reputation": [],
		"renown": 0.0,
		"renown_cause": "",
		"karma": 15.0,
		"karma_cause": "Carried the shortfall alone, where no one would see it",
	},
}

const FIELD_DEBT_REWARDS := {
	"companies": {
		"title": "Iron Companies contract",
		"consequence": "Iron Companies +12  ·  Registry -3",
		"reputation": [{"faction": "iron-companies", "delta": 12.0}, {"faction": "the-registry", "delta": -3.0}],
	},
	"seeders": {
		"title": "Ssae-Seeder field rite",
		"consequence": "Ssae-Seeders +10  ·  Iron Companies -2",
		"reputation": [{"faction": "ssae-seeders", "delta": 10.0}, {"faction": "iron-companies", "delta": -2.0}],
	},
	"registry": {
		"title": "Registry classification",
		"consequence": "Registry +10  ·  Ssae-Seeders -4",
		"reputation": [{"faction": "the-registry", "delta": 10.0}, {"faction": "ssae-seeders", "delta": -4.0}],
	},
	"balance": {
		"title": "Split the credit honestly",
		"consequence": "Iron Companies +5  ·  Ssae-Seeders +5  ·  Registry +5",
		"karma": 5.0,
		"karma_cause": "Split the field credit honestly",
		"reputation": [
			{"faction": "iron-companies", "delta": 5.0},
			{"faction": "ssae-seeders", "delta": 5.0},
			{"faction": "the-registry", "delta": 5.0},
		],
	},
}


func _ready() -> void:
	GameState.inventory_changed.connect(_on_inventory_changed)
	GameState.flag_changed.connect(_on_flag_changed)
	GameState.party_changed.connect(_offer_companion_quests_for_party)
	QuestSystem.quest_completed.connect(_on_quest_completed)
	WorldClock.day_changed.connect(_on_day_changed)


func register_runtime_quests(
	quests: Array[DomSideQuest], dialogue_resources: Dictionary = {}
) -> bool:
	if not replace_runtime_quests(quests, dialogue_resources):
		return false
	EncounterCatalog.clear_runtime_encounters()
	return true


## Replace only the quest kind, after validating the entire replacement.
func replace_runtime_quests(
	quests: Array[DomSideQuest], dialogue_resources: Dictionary = {}
) -> bool:
	var ids: Dictionary = {}
	for committed_quest: Quest in ALL_QUESTS:
		ids[committed_quest.id] = true
	for quest: DomSideQuest in quests:
		if (
			quest == null
			or quest.id < StableIds.RUNTIME_QUEST_ID_MIN
			or quest.id > StableIds.RUNTIME_QUEST_ID_MAX
			or not StableIds.is_valid(StableIds.QUEST, quest.stable_id)
			or quest.id != StableIds.runtime_quest_id(quest.stable_id)
			or ids.has(quest.id)
		):
			push_warning(
				"QuestRegistry: refused runtime quest with invalid or duplicate identity/id."
			)
			return false
		ids[quest.id] = true
	for title_value: Variant in dialogue_resources.keys():
		var title: String = str(title_value)
		var dialogue: DialogueResource = dialogue_resources.get(title_value) as DialogueResource
		if title.is_empty() or dialogue == null or not dialogue.get_cues().has(title):
			push_warning(
				"QuestRegistry: refused runtime dialogue with an invalid title/resource."
			)
			return false
	clear_runtime_quests_only()
	_runtime_quests.assign(quests)
	_runtime_dialogue_resources = dialogue_resources.duplicate()
	return true


func clear_runtime_quests() -> void:
	clear_runtime_quests_only()
	EncounterCatalog.clear_runtime_encounters()


func clear_runtime_quests_only() -> void:
	for quest: DomSideQuest in _runtime_quests:
		QuestSystem.available.remove_quest(quest)
		QuestSystem.active.remove_quest(quest)
		QuestSystem.completed.remove_quest(quest)
		quest.objective_completed = false
		quest.current_stage = 0
		_clear_deadline(quest)
	_runtime_quests.clear()
	_runtime_dialogue_resources.clear()


func runtime_quests() -> Array[DomSideQuest]:
	return _runtime_quests.duplicate()


## The completable quests: ALL_QUESTS plus any loaded campaign quests. The six stubs stay out,
## as they do of ALL_QUESTS (they pay no quest XP and cannot be force-completed), so the debug
## menu and the dev console list only what can actually finish.
func all_quests() -> Array[Quest]:
	var quests: Array[Quest] = ALL_QUESTS.duplicate()
	for runtime_quest: DomSideQuest in _runtime_quests:
		quests.append(runtime_quest)
	return quests


## Every quest resource a run can hold in a pool: the completable quests AND the stubs. Saves,
## `reset()` and the journal go through this. Restoring through `all_quests()` dropped a stub the
## player had taken up (its id was "missing") and the giver offered it again.
func known_quests() -> Array[Quest]:
	var quests: Array[Quest] = ALL_QUESTS.duplicate()
	for stub: StubSideQuest in STUB_SIDE_QUESTS:
		quests.append(stub)
	for runtime_quest: DomSideQuest in _runtime_quests:
		quests.append(runtime_quest)
	return quests


## Every `AccordZone.agreement_id` some registered outcome can re-Agree (#520). The Weftlumin
## scenes bake warns about a zone id outside this set: a place nothing can restore.
func restorable_agreement_ids() -> Dictionary:
	var ids: Dictionary = {}
	for quest: DomSideQuest in _registered_side_quests():
		for restored: PackedStringArray in quest.outcome_restores_agreement:
			for agreement_id: String in restored:
				ids[agreement_id] = true
	return ids


## The side quests Chapter One commits to resolving: the ten Dom commissions and the field
## quests. Stubs and runtime (campaign) quests stay out; see STUB_SIDE_QUESTS and the
## chapter-complete ledger, which counts over this set on both sides of its ratio.
func resolvable_side_quests() -> Array[DomSideQuest]:
	var quests: Array[DomSideQuest] = DOM_SIDE_QUESTS.duplicate()
	quests.append_array(FIELD_SIDE_QUESTS)
	return quests


func _registered_side_quests() -> Array[DomSideQuest]:
	var quests: Array[DomSideQuest] = DOM_SIDE_QUESTS.duplicate()
	quests.append_array(FIELD_SIDE_QUESTS)
	for stub: StubSideQuest in STUB_SIDE_QUESTS:
		quests.append(stub)
	quests.append_array(_runtime_quests)
	return quests


func offer(quest: Quest) -> void:
	var newly_started := not is_active(quest) and not is_done(quest)
	QuestSystem.mark_quest_as_available(quest)
	QuestSystem.start_quest(quest)
	QuestSystem.update_quest(quest)
	if not newly_started:
		return
	# The step it starts on is part of taking it up, not a step reached.
	_told_stage[quest.id] = (quest as FlagQuest).current_stage if quest is FlagQuest else 0
	if quest is FlagQuest:
		(quest as FlagQuest).taken_up_day = WorldClock.day_index()
		(quest as FlagQuest).lapsed = false
	_news_taken_up.append(quest)
	_queue_quest_news()
	if quest == DORTHKOR_ROAD:
		GameState.set_flag("chapter_dorthkor_commissioned", true)
		SaveGame.request_checkpoint(SaveGame.Checkpoint.COMMISSION)
	elif quest == DEEP_TRIAL:
		GameState.set_flag("deep_trial_open", true)
		SaveGame.request_autosave("deep-trial-accepted")
	elif quest == BELLHOUSE_REPAIR:
		GameState.set_flag("dom_bell_quest_open", true)
		SaveGame.request_autosave("bellhouse-repair-accepted")
	elif quest == FIELD_DEBT:
		GameState.set_flag("field_debt_open", true)
		GameState.set_flag("tutorial_road_open", true)
		SaveGame.request_autosave("field-debt-accepted")
	elif quest is DomSideQuest:
		SaveGame.request_autosave("dom-side-quest-accepted")


func is_active(quest: Quest) -> bool:
	return QuestSystem.is_quest_active(quest)


func is_done(quest: Quest) -> bool:
	return QuestSystem.is_quest_completed(quest)


func turn_in(
	quest: Quest,
	resolution: String = "returned",
	grant_default_reward: bool = true,
	publish_reward_summary: bool = true
) -> void:
	# The chapter ruling is one atomic operation. Refuse a bare quest completion
	# so a caller cannot leave a save with The Broken Muster completed but no
	# ruling flag (and therefore no dialogue route that can finish the chapter).
	if (
		quest == DORTHKOR_ROAD
		and (
			not BROKEN_MUSTER_RULINGS.has(resolution)
			or str(GameState.get_flag("chapter_one_resolution", "")) != resolution
		)
	):
		return
	var was_done := is_done(quest)
	QuestSystem.update_quest(quest)
	if quest is FlagQuest:
		quest.objective_completed = flags_met(quest)
	if not quest.objective_completed:
		return
	var publishes := publish_reward_summary and not was_done
	var paid: Array[Dictionary] = []
	var note_faction := func(faction: String, _standing: float, event: ReputationEvent) -> void:
		paid.append(_reward_entry("faction", faction, event.delta, event.cause))
	var note_meter := func(kind: StringName, _total: float, event: RenownEvent) -> void:
		# Karma stays off the panel, as in every resolver's own summary.
		if kind == &"karma":
			return
		var id := "renown" if kind == &"reputation" else String(kind)
		paid.append(_reward_entry("renown", id, event.delta, event.cause))
	if publishes:
		Reputation.reputation_changed.connect(note_faction)
		Renown.renown_changed.connect(note_meter)
	(
		QuestSystem
		. complete_quest(
			quest,
			{
				"resolution": resolution,
				"grant_default_reward": grant_default_reward,
			}
		)
	)
	if is_done(quest) and quest is FetchQuest:
		GameState.remove_items(quest.item_id, quest.required_amount)
	elif is_done(quest) and quest == FIELD_DEBT:
		GameState.remove_items("materials/loamroot_sprig", 1)
	if is_done(quest):
		# Ruling 9 (2026-09-02): XP comes from combat AND quests. Gated on
		# `not was_done` so a re-entrant turn-in cannot pay twice — the same guard
		# the reward summary already uses, for the same reason.
		# Owner 2026-10-22: a stub left "to be continued" is not a completed quest and
		# pays no quest XP; that is what fits the Chapter 1 cap at 6
		# (`docs/progression-bound-packet.md` §5.2).
		if not was_done and not _is_suspended_stub(quest, resolution):
			GameState.award_party_xp(
				Advancement.XP_PER_QUEST, "Completed %s" % quest.resource_path.get_file()
			)
		# FR-504a §3.1: a completed quest advances the clock only when its
		# resource declares it. Before the autosave, so the save keeps the
		# post-advance phase.
		WorldClock.advance_for_quest(quest)
		SaveGame.request_autosave("quest-completed")
	if publishes:
		# Dialogue pays on the lines after turn_in, inside the same frame, so the summary
		# is what the ledgers recorded until those lines have run.
		var settle := func() -> void:
			Reputation.reputation_changed.disconnect(note_faction)
			Renown.renown_changed.disconnect(note_meter)
			if is_done(quest):
				_publish_reward_summary(quest, resolution, _humanize_reward_id(resolution), paid)
		settle.call_deferred()


func _is_suspended_stub(quest: Quest, resolution: String) -> bool:
	return quest is StubSideQuest and resolution == StubSideQuest.TO_BE_CONTINUED


## The Soul a main-quest ruling costs (RULING_SOUL_COSTS), or 0 for any other quest.
func ruling_soul_cost(quest: Quest) -> float:
	if quest == null:
		return 0.0
	return float(RULING_SOUL_COSTS.get(quest.resource_path, 0.0))


## Pays a resolved ruling's Soul cost once, through the one Soul write path, with the cause
## `quest:<id>:<ruling>`. The Deep Trial's inline options call this after their turn-in; the two
## resolver seams call it themselves. Returns the Soul actually spent (0 if nothing was owed:
## an unresolved quest, a quest with no ruling cost, or a cost already paid).
func pay_ruling_cost(quest: Quest, ruling_id: String) -> float:
	var cost := ruling_soul_cost(quest)
	var paid_flag := RULING_SOUL_PAID_FLAG_PREFIX + str(quest.id) if quest != null else ""
	if cost <= 0.0 or not is_done(quest) or GameState.flag_is_true(paid_flag):
		return 0.0
	GameState.set_flag(paid_flag, true)
	var before := GameState.soul_meter
	GameState.set_soul_meter_with_cause(before - cost, "quest:%s:%s" % [quest.id, ruling_id])
	return before - GameState.soul_meter


func _append_ruling_cost(entries: Array[Dictionary], quest: Quest, ruling_id: String) -> void:
	var spent := pay_ruling_cost(quest, ruling_id)
	if spent > 0.0:
		entries.append(_reward_entry("soul", "ruling", -spent, ""))


func resolve_broken_muster(ruling_id: StringName) -> bool:
	## Completes the chapter quest, ruling flag, and consequence ledgers as one
	## synchronous operation. Dialogue calls this seam instead of ordering those
	## writes itself, preventing a completed-quest/no-ruling soft lock.
	var ruling_key := String(ruling_id)
	var ruling_value: Variant = BROKEN_MUSTER_RULINGS.get(ruling_key, {})
	if (
		not ruling_value is Dictionary
		or (ruling_value as Dictionary).is_empty()
		or not is_active(DORTHKOR_ROAD)
		or not flags_met(DORTHKOR_ROAD)
		or not GameState.flag_is_true("reported_bloodbellow")
		or not str(GameState.get_flag("chapter_one_resolution", "")).is_empty()
	):
		return false
	var ruling := ruling_value as Dictionary
	if (
		bool(ruling.get("requires_centered_soul", false))
		and (GameState.soul_meter < 40.0 or GameState.soul_meter > 60.0)
	):
		return false

	var active_quest: Quest = null
	for quest: Quest in QuestSystem.get_active_quests():
		if quest.id == DORTHKOR_ROAD.id:
			active_quest = quest
			break
	if active_quest == null:
		return false

	# Set the ruling first so turn_in() can enforce the invariant. Both calls are
	# synchronous; the checkpoint remains deferred until the full outcome lands.
	GameState.set_flag("chapter_one_resolution", ruling_key)
	active_quest.objective_completed = true
	turn_in(active_quest, ruling_key, false, false)
	if not is_done(DORTHKOR_ROAD):
		GameState.set_flag("chapter_one_resolution", "")
		return false

	var reward_entries: Array[Dictionary] = []
	for row_value: Variant in ruling.get("reputation", []):
		if not row_value is Dictionary:
			continue
		var row := row_value as Dictionary
		Reputation.record(
			"player",
			str(row.get("faction", "")),
			float(row.get("delta", 0.0)),
			str(row.get("cause", "")),
			"dom"
		)
		reward_entries.append(_reward_entry("faction", str(row.get("faction", "")), float(row.get("delta", 0.0)), str(row.get("cause", ""))))
	Renown.gain_reputation(
		"player",
		float(ruling.get("renown", 0.0)),
		str(ruling.get("renown_cause", "")),
		"dom"
	)
	reward_entries.append(_reward_entry("renown", "renown", float(ruling.get("renown", 0.0)), str(ruling.get("renown_cause", ""))))
	KarmaActs.record(float(ruling.get("karma", 0.0)), str(ruling.get("karma_cause", "")), "dom")
	# Milestone leveling (#98, owner 2026-08-24): the Broken Muster ruling is Chapter
	# 1's first authored level milestone. PROVISIONAL content pick — the milestone
	# LIST is authoring; the mechanism is ratified.
	GameState.grant_milestone_level(&"broken-muster")
	reward_entries.append(_reward_entry("level", "milestone-level", 1.0, "Milestone level gained"))
	# FR-308: the ruling is the chapter's loudest banked harmony — the wilds
	# zone rises one rung (reaching "tolling" if the bellhouse beat already
	# raised it; the scripted tolling event keys on that flag). Authored
	# transition per the FR-308 Chapter-1 boundary, not a formula.
	SaveGame.raise_zhavar("wilds")
	_append_ruling_cost(reward_entries, DORTHKOR_ROAD, ruling_key)
	SaveGame.request_checkpoint(SaveGame.Checkpoint.RULING, ruling_key)
	_publish_reward_summary(
		active_quest, ruling_key, _humanize_reward_id(ruling_key), reward_entries
	)
	return true


func resolve_unanswered_roar(ruling_id: StringName) -> bool:
	## Act I's closing ruling, and the Act II hook, as ONE atomic operation — the
	## same shape as resolve_broken_muster() and for the same reason: a save holding
	## a completed quest with no resolution flag has no dialogue route left that can
	## finish the chapter.
	##
	## Every ruling opens the hook. That is deliberate: what the player decides here
	## is who else in Dom gets to know, not whether the rite is being answered. The
	## fact does not depend on the telling.
	var ruling_key := String(ruling_id)
	var ruling_value: Variant = ACT_ONE_HOOK_RULINGS.get(ruling_key, {})
	if (
		not ruling_value is Dictionary
		# An unknown ruling id falls back to {}, which IS a Dictionary — without this
		# line any string whatsoever closes Act I and opens the Act II hook. Every
		# authored ruling is non-empty, including `carry-it-yourself`, whose EMPTY
		# reputation list is a value inside a populated row rather than a missing row.
		or (ruling_value as Dictionary).is_empty()
		or not is_active(UNANSWERED_ROAR)
		or not flags_met(UNANSWERED_ROAR)
		or not str(GameState.get_flag("chapter_roar_resolution", "")).is_empty()
	):
		return false
	var ruling := ruling_value as Dictionary

	var active_quest: Quest = null
	for quest: Quest in QuestSystem.get_active_quests():
		if quest.id == UNANSWERED_ROAR.id:
			active_quest = quest
			break
	if active_quest == null:
		return false

	GameState.set_flag("chapter_roar_resolution", ruling_key)
	active_quest.objective_completed = true
	turn_in(active_quest, ruling_key, false, false)
	if not is_done(UNANSWERED_ROAR):
		GameState.set_flag("chapter_roar_resolution", "")
		return false

	var reward_entries: Array[Dictionary] = []
	for row_value: Variant in ruling.get("reputation", []):
		if not row_value is Dictionary:
			continue
		var row := row_value as Dictionary
		Reputation.record(
			"player",
			str(row.get("faction", "")),
			float(row.get("delta", 0.0)),
			str(row.get("cause", "")),
			"dom"
		)
		reward_entries.append(
			_reward_entry(
				"faction",
				str(row.get("faction", "")),
				float(row.get("delta", 0.0)),
				str(row.get("cause", ""))
			)
		)
	var renown_delta := float(ruling.get("renown", 0.0))
	if renown_delta > 0.0:
		Renown.gain_reputation("player", renown_delta, str(ruling.get("renown_cause", "")), "dom")
		reward_entries.append(
			_reward_entry("renown", "renown", renown_delta, str(ruling.get("renown_cause", "")))
		)
	KarmaActs.record(float(ruling.get("karma", 0.0)), str(ruling.get("karma_cause", "")), "dom")
	# The hook itself. Chapter Two's entry condition reads this flag, not the
	# resolution — see docs/act-one-beat-sheet.md §6.
	GameState.set_flag("chapter_two_hook_open", true)
	_append_ruling_cost(reward_entries, UNANSWERED_ROAR, ruling_key)
	SaveGame.request_checkpoint(SaveGame.Checkpoint.RULING, ruling_key)
	_publish_reward_summary(
		active_quest, ruling_key, _humanize_reward_id(ruling_key), reward_entries
	)
	return true


## True once Act I has closed and Chapter Two has something to open on. Reading
## the flag rather than the quest's done-state keeps the condition durable across
## a save that predates the quest resource.
func chapter_two_hook_open() -> bool:
	return GameState.flag_is_true("chapter_two_hook_open")


func resolve_field_debt(reward_id: StringName) -> bool:
	## Completes the tutorial commission exactly once, then records the selected
	## faction consequences. Dialogue calls this single method so a double-click
	## cannot grant two rewards.
	# The dialogue guard is fact-based, so it remains correct after loading a
	# save or returning from a scene transition.
	if not is_active(FIELD_DEBT) or not flags_met(FIELD_DEBT):
		return false
	var active_quest: Quest = null
	for quest in QuestSystem.get_active_quests():
		if quest.id == FIELD_DEBT.id:
			active_quest = quest
			break
	if active_quest == null:
		return false
	active_quest.objective_completed = true
	var reward: Variant = FIELD_DEBT_REWARDS.get(String(reward_id), {})
	# `.get(key, {})` returns a Dictionary on a MISS too, so an `is Dictionary`
	# test alone can never reject an unknown id. Without the emptiness check an
	# unrecognised reward completed the quest and wrote nothing to the ledgers —
	# a dead consequence, and the exact failure the quest audit hunts for.
	# `resolve_broken_muster()` below already guards both conditions.
	if not reward is Dictionary or (reward as Dictionary).is_empty():
		return false
	turn_in(active_quest, String(reward_id), false, false)
	if not is_done(FIELD_DEBT):
		return false
	var reward_entries: Array[Dictionary] = []
	for row: Variant in reward.get("reputation", []):
		if row is Dictionary:
			var faction := str(row.get("faction", ""))
			if not faction.is_empty():
				var cause := "Chose the %s reward for the field debt" % reward.get("title", "field debt")
				Reputation.record(
					"player", faction, float(row.get("delta", 0.0)),
					cause, "field"
				)
				reward_entries.append(_reward_entry("faction", faction, float(row.get("delta", 0.0)), cause))
	GameState.set_flag("field_debt_reward", String(reward_id))
	KarmaActs.record(float(reward.get("karma", 0.0)), str(reward.get("karma_cause", "")), "field")
	Renown.gain_reputation("player", 6.0, "Returned proof from the first field commission", "field")
	reward_entries.append(_reward_entry("renown", "renown", 6.0, "Returned proof from the first field commission"))
	SaveGame.request_autosave("field-debt-rewarded")
	_publish_reward_summary(
		active_quest, String(reward_id), str(reward.get("title", "")), reward_entries
	)
	return true


func offer_side_quest(quest: DomSideQuest) -> bool:
	if not _registered_side_quests().has(quest) or is_active(quest) or is_done(quest):
		return false
	offer(quest)
	return is_active(quest)


func resolve_side_quest(quest: DomSideQuest, outcome_id: StringName) -> bool:
	## Apply one authored choice exactly once. Dialogue supplies the choice, but
	## this method owns completion, the durable resolution flag, and the only
	## faction-ledger write used by Dom side quests.
	if not _registered_side_quests().has(quest) or not is_active(quest) or not flags_met(quest):
		return false
	var outcome: Dictionary = quest.outcome_for(String(outcome_id))
	if outcome.is_empty():
		return false
	var active_quest: DomSideQuest = null
	for candidate: Quest in QuestSystem.get_active_quests():
		if candidate.id == quest.id and candidate is DomSideQuest:
			active_quest = candidate
			break
	if active_quest == null:
		return false
	active_quest.objective_completed = true
	turn_in(active_quest, str(outcome["id"]), false, false)
	if not is_done(quest):
		return false
	# A Soul-cost route (#594) names no faction: institutions do not credit a working.
	var faction_id := str(outcome["faction_id"])
	if not faction_id.is_empty():
		Reputation.record(
			"player",
			faction_id,
			float(outcome["reputation_delta"]),
			str(outcome["cause"]),
			quest.ledger_scene
		)
	GameState.set_flag(quest.resolution_flag, str(outcome["id"]))
	KarmaActs.record(float(outcome["karma_base"]), str(outcome["cause"]), quest.ledger_scene)
	var reward_entries: Array[Dictionary] = []
	if not faction_id.is_empty():
		reward_entries.append(
			_reward_entry(
				"faction", faction_id, float(outcome["reputation_delta"]), str(outcome["cause"])
			)
		)
	var tags: PackedStringArray = outcome["tags"]
	var tree := DomSideQuest.tree_of(tags)
	if not tree.is_empty():
		var soul_held := GameState.soul_meter
		GameState.set_soul_meter_with_cause(
			soul_held + float(outcome["soul_delta"]), "quest:%s:%s" % [quest.id, outcome["id"]]
		)
		GameState.lean_toward(tree)
		reward_entries.append(_reward_entry("soul", "route", GameState.soul_meter - soul_held, ""))
	if tags.has(DomSideQuest.ACT_OF_AGREEMENT_TAG):
		var soul_before := GameState.soul_meter
		# Thin-Souled (owner 2026-12-21, character-build §2): Soul from an act of Agreement is
		# halved, rounded down.
		var agreement_soul := BuildEffects.agreement_soul(GameState.protagonist(), float(outcome["soul_delta"]))
		GameState.set_soul_meter_with_cause(
			soul_before + agreement_soul, "quest:%s:%s" % [quest.id, outcome["id"]]
		)
		var soul_credited := GameState.soul_meter - soul_before
		reward_entries.append(
			_reward_entry(
				"soul", DomSideQuest.ACT_OF_AGREEMENT_TAG, soul_credited, "Act of Agreement"
			)
		)
	for agreement_id: String in outcome["restores_agreement"]:
		GameState.set_flag(AccordMath.agreement_flag(StringName(agreement_id)), true)
	SaveGame.request_autosave("dom-side-quest-resolved")
	_publish_reward_summary(
		active_quest,
		str(outcome["id"]),
		_humanize_reward_id(str(outcome["id"])),
		reward_entries
	)
	return true


## S8 (#302): end a stub on its authored "to be continued" and record that the
## player opened the thread.
##
## The deliberate difference from `resolve_side_quest()` is everything it does
## NOT do: no `Reputation.record()`, no Renown, no Soul, no resolution flag.
## That is not restraint on this method's part — a StubSideQuest carries no
## outcome arrays, so there is nothing here that COULD be applied. The guard
## below refuses a stub that was authored with outcomes rather than letting it
## become a half-priced real quest by accident.
##
## `resume_flag` is durable GameState, so a Chapter 1 save tells the post-launch
## update which threads this player actually opened. That is the entire reason
## the owner ruled these ship visible instead of cut.
func suspend_stub(quest: StubSideQuest) -> bool:
	if quest == null or not quest.is_valid_stub():
		push_error("suspend_stub: '%s' is not a valid stub." % [quest.stable_id if quest else ""])
		return false
	if not STUB_SIDE_QUESTS.has(quest) or not is_active(quest) or not flags_met(quest):
		return false
	var active_quest: StubSideQuest = null
	for candidate: Quest in QuestSystem.get_active_quests():
		if candidate.id == quest.id and candidate is StubSideQuest:
			active_quest = candidate
			break
	if active_quest == null:
		return false
	active_quest.objective_completed = true
	turn_in(active_quest, StubSideQuest.TO_BE_CONTINUED, false, false)
	if not is_done(quest):
		return false
	GameState.set_flag(quest.resume_flag, true)
	SaveGame.request_autosave("dom-side-quest-suspended")
	_publish_reward_summary(active_quest, StubSideQuest.TO_BE_CONTINUED, "To be continued", [])
	return true


## The stub whose giver this actor is, if any.
func stub_for_giver(actor_id: String) -> StubSideQuest:
	for stub: StubSideQuest in STUB_SIDE_QUESTS:
		if stub.giver_actor_id == actor_id:
			return stub
	return null


## FR-505: a companion's personal quest, if one is authored for them.
func companion_quest_for(companion_id: String) -> FlagQuest:
	return COMPANION_QUESTS.get(companion_id)


## The dialogue resource path used to talk through a companion's personal
## quest — empty if none is authored. See ui/screens/party.gd.
func companion_quest_dialogue_for(companion_id: String) -> String:
	return str(COMPANION_QUEST_DIALOGUE.get(companion_id, ""))


## Offers every active companion's personal quest exactly once. offer() is
## itself idempotent (QuestSystem no-ops an already-active/completed quest),
## so calling this on every party_changed is safe.
func _offer_companion_quests_for_party() -> void:
	for member in GameState.companions():
		var quest: FlagQuest = companion_quest_for(member.id)
		if quest != null and not is_active(quest) and not is_done(quest):
			offer(quest)


## PROVISIONAL (owner item 5): Soul returned by resolving a companion quest, matching the
## side-quest acts of Agreement (+8, ruled 2026-10-29, #519).
const COMPANION_AGREEMENT_SOUL := 8.0


## Completes a companion's personal quest and records its one Renown write.
## Dialogue supplies the branch reward as data, while this method owns the
## completion flag and validates the full contract before changing any state.
func resolve_companion_quest(
	companion_id: String, quest: FlagQuest, renown_delta: float, cause: String
) -> bool:
	var configured_quest: FlagQuest = companion_quest_for(companion_id)
	var completion_flag: String = str(COMPANION_QUEST_COMPLETION_FLAGS.get(companion_id, ""))
	if (
		configured_quest == null
		or configured_quest != quest
		or completion_flag.is_empty()
		or not is_active(quest)
		or is_done(quest)
		or quest.required_flags.size() != 1
		or quest.required_flags[0] != completion_flag
		or not is_finite(renown_delta)
		or renown_delta <= 0.0
		or cause.strip_edges().is_empty()
	):
		return false

	var active_quest: FlagQuest = null
	for candidate: Quest in QuestSystem.get_active_quests():
		if candidate == quest and candidate is FlagQuest:
			active_quest = candidate
			break
	if active_quest == null:
		return false

	# Set the flag first so turn_in() can satisfy the quest's required_flags,
	# then verify completion before the append-only Renown write — a silent
	# turn_in() no-op must roll the flag back, never leak a ledger entry.
	GameState.set_flag(completion_flag, true)
	turn_in(active_quest, "resolved", false, false)
	if not is_done(quest):
		GameState.set_flag(completion_flag, false)
		return false
	Renown.gain_reputation("player", renown_delta, cause, "party")
	# #519 (owner 2026-10-29): a companion quest resolved either way is an act of Agreement.
	# Through set_soul_meter, so a husked Gauge still stops at its recovery ceiling.
	var soul_before := GameState.soul_meter
	GameState.set_soul_meter_with_cause(
		soul_before + BuildEffects.agreement_soul(GameState.protagonist(), float(COMPANION_AGREEMENT_SOUL)),
		"quest:companion_agreement:%s" % companion_id
	)
	var soul_credited := GameState.soul_meter - soul_before
	SaveGame.request_autosave("companion-quest-resolved")
	_publish_reward_summary(
		active_quest,
		"resolved",
		"Companion bond",
		[
			_reward_entry("renown", "renown", renown_delta, cause),
			_reward_entry("soul", DomSideQuest.ACT_OF_AGREEMENT_TAG, soul_credited, "Act of Agreement"),
		]
	)
	return true


func _publish_reward_summary(
	quest: Quest,
	resolution_id: String,
	resolution_label: String,
	entries: Array[Dictionary]
) -> void:
	quest_rewards_granted.emit(
		{
			"quest_id": quest.id,
			"quest_name": quest.quest_name,
			"resolution_id": resolution_id,
			"resolution_label": resolution_label,
			"entries": entries.duplicate(true),
		}
	)


static func _reward_entry(kind: String, id: String, delta: float, detail: String) -> Dictionary:
	return {"kind": kind, "id": id, "delta": delta, "detail": detail}


static func _humanize_reward_id(value: String) -> String:
	return value.replace("-", " ").replace("_", " ").capitalize()


## Playtest god mode (ui/screens/debug_menu.gd): grant whatever the quest still
## needs — required flags, fetch items — then route through the SAME resolver
## real play uses (resolve_broken_muster / resolve_field_debt /
## resolve_side_quest / resolve_companion_quest / turn_in), so a skipped quest
## leaves a save indistinguishable from an earned one: every ledger write,
## checkpoint, clock advance, and milestone still happens exactly once.
func debug_force_complete(quest: Quest) -> bool:
	if quest == null or is_done(quest):
		return false
	if not is_active(quest):
		offer(quest)
		if not is_active(quest):
			return false
	for companion_id: String in COMPANION_QUESTS:
		if COMPANION_QUESTS[companion_id] == quest:
			return resolve_companion_quest(
				companion_id,
				quest,
				6.0,
				"Stood with %s through their asking (playtest skip)" % companion_id
			)
	if quest is FetchQuest:
		var fetch := quest as FetchQuest
		while GameState.item_count(fetch.item_id) < fetch.required_amount:
			GameState.inventory.create_and_add_item(fetch.item_id)
		QuestSystem.update_quest(quest)
		turn_in(quest)
		return is_done(quest)
	if quest is DomSideQuest:
		var side := quest as DomSideQuest
		for flag in side.required_flags:
			GameState.set_flag(flag, true)
		if side.outcome_ids.is_empty():
			return false
		return resolve_side_quest(side, StringName(side.outcome_ids[0]))
	if quest == DORTHKOR_ROAD:
		for flag in DORTHKOR_ROAD.required_flags:
			GameState.set_flag(flag, true)
		GameState.set_flag("reported_bloodbellow", true)
		# "demons-first" carries no soul-meter requirement, so the skip cannot
		# stall on an off-center gauge the way "hold-both" would.
		return resolve_broken_muster(&"demons-first")
	if quest == FIELD_DEBT:
		for flag in FIELD_DEBT.required_flags:
			GameState.set_flag(flag, true)
		if GameState.item_count("materials/loamroot_sprig") < 1:
			GameState.inventory.create_and_add_item("materials/loamroot_sprig")
		return resolve_field_debt(&"balance")
	if quest is FlagQuest:
		for flag in (quest as FlagQuest).required_flags:
			GameState.set_flag(flag, true)
		turn_in(quest)
		return is_done(quest)
	turn_in(quest)
	return is_done(quest)


## Owner item 67 (b), 2026-12-11: a side-quest giver accepts "the accounts agree" only once the
## player has heard every authored participant. Talking to a participant records it as a save
## flag, per actor: a participant's account is the same whichever quest asks for it.
const HEARD_FLAG_PREFIX := "heard_participant_"


## Called when the player opens a conversation with `actor_id`. Records only side-quest
## participants, so the save does not collect a flag per townsperson.
func note_spoken_with(actor_id: String) -> void:
	if actor_id.is_empty():
		return
	var flag := HEARD_FLAG_PREFIX + actor_id
	if GameState.flag_is_true(flag):
		return
	for quest: DomSideQuest in _registered_side_quests():
		if quest.participant_actor_ids.has(actor_id) and quest.giver_actor_id != actor_id:
			GameState.set_flag(flag, true)
			return


## Whether the player has heard every participant of `quest` other than its giver.
func participants_heard(quest: DomSideQuest) -> bool:
	if quest == null:
		return false
	for actor_id: String in quest.participant_actor_ids:
		if actor_id != quest.giver_actor_id and not GameState.flag_is_true(HEARD_FLAG_PREFIX + actor_id):
			return false
	return true


## The participants of `quest` the player has not heard yet, for a giver's "who is left" line.
func participants_unheard(quest: DomSideQuest) -> PackedStringArray:
	var unheard := PackedStringArray()
	if quest == null:
		return unheard
	for actor_id: String in quest.participant_actor_ids:
		if actor_id != quest.giver_actor_id and not GameState.flag_is_true(HEARD_FLAG_PREFIX + actor_id):
			unheard.append(actor_id)
	return unheard


func side_quest_for_giver(actor_id: String) -> DomSideQuest:
	for quest: DomSideQuest in _registered_side_quests():
		if quest.giver_actor_id == actor_id:
			return quest
	return null


func dialogue_route_for_actor(
	actor_id: String, fallback_path: String, fallback_title: String
) -> Dictionary:
	if actor_id == "branek-coiljaw":
		return _resolved_dialogue_route(MARSHAL_DIALOGUE_PATH, "start")
	if actor_id == "themka-gaath":
		## Act I's closer takes over Gaath's conversation only between Dom's ruling
		## on the Broken Muster and the hook's own resolution. Outside that window he
		## keeps his ordinary dialogue, so the charge and its read-back are never lost
		## — the closer borrows the NPC, it does not replace him.
		if (
			not str(GameState.get_flag("chapter_one_resolution", "")).is_empty()
			and not is_done(UNANSWERED_ROAR)
		):
			return _resolved_dialogue_route(UNANSWERED_ROAR_DIALOGUE_PATH, "start")
		return _resolved_dialogue_route(COUNCIL_ELDER_DIALOGUE_PATH, "start")
	## Generated roster prose remains the fallback for every townsfolk. The ten
	## authored givers route through their quest resources at interaction time so
	## generated data stays untouched and the quests cannot be orphaned by a stale
	## roster dialogue title.
	var side_quest: DomSideQuest = side_quest_for_giver(actor_id)
	if side_quest != null:
		var campaign_resource: DialogueResource = _runtime_dialogue_resources.get(
			side_quest.dialogue_title
		) as DialogueResource
		if campaign_resource != null:
			return {
				"resource": campaign_resource,
				"title": side_quest.dialogue_title,
				"error": "",
				"source": str(campaign_resource.get_meta(&"campaign_source", "")),
			}
		var quest_dialogue := DOM_SIDE_QUEST_DIALOGUE_PATH
		if side_quest is StubSideQuest:
			quest_dialogue = STUB_SIDE_QUEST_DIALOGUE_PATH
		elif not side_quest.dialogue_path.is_empty():
			quest_dialogue = side_quest.dialogue_path
		return _resolved_dialogue_route(
			quest_dialogue,
			side_quest.dialogue_title
		)
	return _resolved_dialogue_route(fallback_path, fallback_title)


## A route carries the resolved resource and a DIAGNOSTIC-ONLY `source`.
##
## `source` says where the resource came from — a `res://` path for committed
## dialogue, the package `.dialogue` file for a compiled campaign one — so a
## failure can name what it tried. It is deliberately NOT a second way to obtain
## the resource: consumers load nothing, they use `resource`. An earlier revision
## carried `path` and `campaign_source` beside it, which is the same
## two-mechanisms-for-one-thing shape this route was created to remove, so keep
## this to the single key and keep it out of every load path.
func _resolved_dialogue_route(path: String, title: String) -> Dictionary:
	var resource: Resource = null
	var error: String = "missing"
	if not path.is_empty():
		resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE)
		error = "" if resource is DialogueResource else "unreadable"
	return {
		"resource": resource as DialogueResource,
		"title": title,
		"error": error,
		"source": path,
	}


func side_quest_readback(quest: DomSideQuest) -> String:
	var outcome_id := str(GameState.get_flag(quest.resolution_flag, ""))
	var outcome := quest.outcome_for(outcome_id)
	return str(outcome.get("readback", ""))


## The Broken Muster's rulings, one line each. The chapter recap prints these after its outcome
## sentence and the journal prints them as the quest's outcome, so both read the same words.
const BROKEN_MUSTER_RULING_LINES := {
	"demons-first": "Coiljaw turns Dom's shield toward the Breach first.",
	"dead-first": "The Ironbrand Sentinels take the deeper investigation.",
	"hold-both": "Dom accepts the cost of holding both fronts.",
}


## How a completed quest ended, as `{"label": String, "detail": String}`; both are "" when the
## quest is not done or records no choice (a single-outcome FlagQuest, a fetch, a companion
## bond). `label` is the choice in one line; `detail` is what the world shows for it now.
##
## Every string comes from data the resolution already wrote: the side quest's outcome label and
## read-back, a ruling's ledger cause, the field-debt reward title. Nothing here is new prose,
## and nothing is derived from the quest's last objective, which describes the turn-in step.
func resolution_record(quest: Quest) -> Dictionary:
	var record := {"label": "", "detail": ""}
	if quest == null or not is_done(quest):
		return record
	if quest is FlagQuest and (quest as FlagQuest).closed_by_lapse():
		record["label"] = (quest as FlagQuest).lapsed_line
		return record
	# Before DomSideQuest: a stub IS one, and carries no outcome arrays to read. A suspended stub
	# made no choice; the journal states it as "TO BE CONTINUED" in place of "COMPLETED".
	if quest is StubSideQuest:
		return record
	if quest is DomSideQuest:
		var side := quest as DomSideQuest
		var outcome := side.outcome_for(str(GameState.get_flag(side.resolution_flag, "")))
		record["label"] = str(outcome.get("label", ""))
		record["detail"] = str(outcome.get("readback", ""))
		return record
	if quest == DORTHKOR_ROAD:
		var muster_ruling := str(GameState.get_flag("chapter_one_resolution", ""))
		record["label"] = str(BROKEN_MUSTER_RULING_LINES.get(muster_ruling, ""))
		return record
	if quest == UNANSWERED_ROAR:
		var roar_ruling: Variant = ACT_ONE_HOOK_RULINGS.get(
			str(GameState.get_flag("chapter_roar_resolution", "")), {}
		)
		if roar_ruling is Dictionary:
			record["label"] = _as_sentence(str((roar_ruling as Dictionary).get("karma_cause", "")))
		return record
	if quest == FIELD_DEBT:
		var reward: Variant = FIELD_DEBT_REWARDS.get(str(GameState.get_flag("field_debt_reward", "")), {})
		if reward is Dictionary:
			record["label"] = _as_sentence(str((reward as Dictionary).get("title", "")))
			record["detail"] = str((reward as Dictionary).get("consequence", ""))
	return record


## A ledger cause or reward title reads as a fragment ("Split the credit honestly"); the
## journal's outcome lines are sentences, like the side quests' authored labels.
static func _as_sentence(text: String) -> String:
	var trimmed := text.strip_edges()
	if trimmed.is_empty() or trimmed.ends_with(".") or trimmed.ends_with("!") or trimmed.ends_with("?"):
		return trimmed
	return trimmed + "."


func active_side_quests() -> Array[DomSideQuest]:
	var result: Array[DomSideQuest] = []
	for quest: DomSideQuest in _registered_side_quests():
		if is_active(quest):
			result.append(quest)
	return result


func completed_side_quests() -> Array[DomSideQuest]:
	var result: Array[DomSideQuest] = []
	for quest: DomSideQuest in _registered_side_quests():
		# A quest its deadline closed was not resolved.
		if is_done(quest) and not quest.closed_by_lapse():
			result.append(quest)
	return result


func _on_inventory_changed() -> void:
	for quest in QuestSystem.get_active_quests():
		if quest is FetchQuest:
			# The active pool is already authoritative here; update the resource
			# directly so inventory changes remain live even while a scene is being
			# replaced during a travel transition.
			quest.update()


func _on_flag_changed(_flag: String, _value: Variant) -> void:
	for quest in QuestSystem.get_active_quests():
		if quest is FlagQuest:
			quest.update()
	_queue_quest_news()


func _queue_quest_news() -> void:
	if _news_queued:
		return
	_news_queued = true
	_publish_quest_news.call_deferred()


## Deferred to the end of the frame so a load, which restores flags (and re-offers companion
## quests through party_changed) before it restores the pools, can cancel everything it caused:
## `from_dict()` clears the queue and re-baselines every restored step.
func _publish_quest_news() -> void:
	_news_queued = false
	var taken_up := _news_taken_up.duplicate()
	_news_taken_up.clear()
	for quest: Quest in taken_up:
		if is_active(quest):
			quest_taken_up.emit(quest)
	for quest: Quest in QuestSystem.get_active_quests():
		if not quest is FlagQuest:
			continue
		# Only the active pool is walked: a quest that finished this frame (a companion bond sets
		# its flag and completes at once) has left it, and its reward reveal speaks for it. The
		# turn-in step ("Return to Droma Flintjaw…") is still news while the quest waits on it.
		var stage := (quest as FlagQuest).current_stage
		var told := int(_told_stage.get(quest.id, stage))
		_told_stage[quest.id] = stage
		if stage > told:
			quest_step_reached.emit(quest, objective_for(quest))


func _rebaseline_quest_news() -> void:
	_news_taken_up.clear()
	_told_stage.clear()
	for quest: Quest in QuestSystem.get_active_quests():
		if quest is FlagQuest:
			_told_stage[quest.id] = (quest as FlagQuest).current_stage


func objective_for(quest: Quest) -> String:
	return quest.current_objective() if quest is FlagQuest else quest.quest_objective


func flags_met(quest: FlagQuest) -> bool:
	for flag in quest.required_flags:
		if not GameState.flag_is_true(flag):
			return false
	return true


## Q3: track an active quest. The field HUD's objective line follows it until the player lets
## go or the quest completes. Returns false (and changes nothing) for a quest that is not active.
func pin(quest: Quest) -> bool:
	if quest == null or not is_active(quest) or _quest_by_id(quest.id) != quest:
		return false
	if _pinned_id == quest.id:
		return true
	_pinned_id = quest.id
	pinned_quest_changed.emit(quest)
	return true


func unpin() -> void:
	if _pinned_id < 0:
		return
	_pinned_id = -1
	pinned_quest_changed.emit(null)


## The tracked quest while it is active; null otherwise (nothing tracked follows the chapter).
func pinned_quest() -> Quest:
	if _pinned_id < 0:
		return null
	var quest := _quest_by_id(_pinned_id)
	return quest if quest != null and is_active(quest) else null


func _on_quest_completed(quest: Quest) -> void:
	if quest != null and quest.id == _pinned_id:
		unpin()


## Where to go for a quest, as the HUD's GO TO names it: an area or place name the field HUD
## compares with the area it is in (`FieldHUD.destination_is_here`). A side quest is found where
## its giver stands; the area, not the building, because a step can send the player to another
## participant in the same hub. A companion's quest goes where the party goes, so it has none.
func destination_for(quest: Quest) -> String:
	if quest == null or COMPANION_QUESTS.values().has(quest):
		return ""
	if quest is DomSideQuest:
		var row := NpcRoster.get_npc((quest as DomSideQuest).giver_actor_id)
		var placement: Variant = row.get("placement", {})
		if placement is Dictionary:
			return LocationRegistry.area_name(str((placement as Dictionary).get("scene", "")))
		return ""
	if quest is FlagQuest:
		return (quest as FlagQuest).quest_location
	if quest is FetchQuest:
		return (quest as FetchQuest).quest_location
	return ""


## The quest a single-line tracker should follow: the player's tracked quest, else the active
## story quest, else the first active quest.
func tracked_quest() -> Quest:
	var pinned := pinned_quest()
	if pinned != null:
		return pinned
	for quest in STORY_QUESTS:
		if is_active(quest):
			return quest
	var active: Array[Quest] = QuestSystem.get_active_quests()
	return active[0] if not active.is_empty() else null


func to_dict() -> Dictionary:
	var data := {
		"available": _serialize_pool(QuestSystem.get_available_quests()),
		"active": _serialize_pool(QuestSystem.get_active_quests()),
		"completed": _serialize_pool(QuestSystem.completed.get_all_quests()),
	}
	# Optional, and written only while something is tracked, so a save with nothing tracked keeps
	# exactly the shape older builds wrote and read.
	var pinned := pinned_quest()
	if pinned != null:
		data["pinned"] = pinned.id
	return data


func from_dict(data: Dictionary) -> void:
	QuestSystem.available.reset()
	QuestSystem.active.reset()
	QuestSystem.completed.reset()
	_restore_pool(QuestSystem.available, data.get("available", []), "available")
	_restore_pool(QuestSystem.active, data.get("active", []), "active")
	_restore_pool(QuestSystem.completed, data.get("completed", []), "completed")
	_rebaseline_quest_news()
	_restore_pinned(data.get("pinned", null))


func reset() -> void:
	QuestSystem.available.reset()
	QuestSystem.active.reset()
	QuestSystem.completed.reset()
	for quest: Quest in known_quests():
		quest.objective_completed = false
		if quest is FlagQuest:
			quest.current_stage = 0
			_clear_deadline(quest as FlagQuest)
	_rebaseline_quest_news()
	unpin()


## A JSON save brings an int back as a float. Anything that is not a whole number naming an active
## quest restores as nothing tracked; tracking is a convenience and never fails a load.
func _restore_pinned(value: Variant) -> void:
	var restored := -1
	if (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)):
		var quest := _quest_by_id(int(value))
		if quest != null and is_active(quest):
			restored = quest.id
	if restored == _pinned_id:
		return
	_pinned_id = restored
	pinned_quest_changed.emit(pinned_quest())


func _serialize_pool(quests: Array[Quest]) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for quest in quests:
		var row: Dictionary = {"id": quest.id, "data": quest.serialize()}
		if quest is DomSideQuest and _runtime_quests.has(quest):
			row["identity"] = (quest as DomSideQuest).stable_id
		rows.append(row)
	return rows


func _restore_pool(pool: BaseQuestPool, rows: Array, pool_name: String) -> void:
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		var row_data: Dictionary = row as Dictionary
		var quest_id: int = int(row_data.get("id", -1))
		var quest: Quest = _quest_by_id(quest_id)
		if quest == null:
			push_warning(
				"QuestRegistry: save row references missing quest id %d in %s pool; skipping."
				% [quest_id, pool_name]
			)
			continue
		if row_data.has("identity"):
			var saved_identity: String = str(row_data["identity"])
			var registered_identity: String = (
				(quest as DomSideQuest).stable_id if quest is DomSideQuest else ""
			)
			if saved_identity != registered_identity:
				push_warning(
					(
						"QuestRegistry: save row identity '%s' does not match registered quest "
						+ "identity '%s' for id %d in %s pool; skipping."
					)
					% [saved_identity, registered_identity, quest_id, pool_name]
				)
				continue
		var serialized_data: Variant = row_data.get("data", {})
		quest.deserialize(serialized_data if serialized_data is Dictionary else {})
		pool.add_quest(quest)


## The quest a Soul-log cause names (`quest:<id>:<outcome>`), or null.
func quest_by_id(id: int) -> Quest:
	return _quest_by_id(id)


func _quest_by_id(id: int) -> Quest:
	for quest: Quest in known_quests():
		if quest.id == id:
			return quest
	return null


# --- Soft deadlines (#732, docs/design/world-travel-2026-12-21.md §3.2) --------


func _on_day_changed(previous_day: int, current_day: int) -> void:
	# A copy: a lapse may close the quest, which leaves the active pool.
	for quest: Quest in QuestSystem.get_active_quests().duplicate():
		if not quest is FlagQuest or STORY_QUESTS.has(quest):
			continue
		var waiting := quest as FlagQuest
		if waiting.soft_deadline_days <= 0 or waiting.lapsed:
			continue
		if waiting.taken_up_day < 0:
			# Saved before this quest had a deadline: it waits its whole days from here.
			waiting.taken_up_day = previous_day
		if current_day - waiting.taken_up_day > waiting.soft_deadline_days:
			_lapse(waiting)


## Applies the worse outcome once. A quest it closes pays no XP and no reward.
func _lapse(quest: FlagQuest) -> void:
	quest.lapsed = true
	if not quest.lapsed_flag.is_empty():
		GameState.set_flag(quest.lapsed_flag, true)
	if not quest.lapsed_faction_id.is_empty() and not is_zero_approx(quest.lapsed_reputation_delta):
		Reputation.record(
			"player", quest.lapsed_faction_id, quest.lapsed_reputation_delta, quest.lapsed_cause,
			(quest as DomSideQuest).ledger_scene if quest is DomSideQuest else ""
		)
	if quest.lapsed_closes:
		quest.objective_completed = true
		QuestSystem.complete_quest(quest, {"resolution": "lapsed", "grant_default_reward": false})
	SaveGame.request_autosave("quest-lapsed")
	quest_lapsed.emit(quest)


func _clear_deadline(quest: FlagQuest) -> void:
	quest.taken_up_day = -1
	quest.lapsed = false
