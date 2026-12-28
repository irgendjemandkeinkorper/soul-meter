class_name DomSideQuest
extends FlagQuest
## A choice-resolved Dom side quest attached to authored townsfolk hooks.
##
## QuestSystem owns active/completed pools, GameState owns durable evidence and
## resolution flags, and QuestRegistry is the only place that applies an
## outcome to the reputation ledger.

## The tag that makes an outcome an act of Agreement. Ratified ruling 3 in
## docs/game-identity.md makes this the ONLY channel by which the Soul Gauge
## rises, and `CombatController` now enforces the other half by clamping its
## own `soul_meter` write to a decrease (#286, #398).
##
## `outcome_soul_deltas` carries the magnitude, and every authored magnitude is
## PROVISIONAL pending the numeric pass: the first one authored is 8.0 on
## `dom/side/living-tag`'s `restore-the-name`, chosen so one Agreement is worth
## a little more than one costly dialogue choice spends. Rebalancing is an edit
## to the resources, not to this contract.
const ACT_OF_AGREEMENT_TAG := "act_of_agreement"
## The two trees a Soul-cost route can come from (#594, owner item 42, 2026-12-28). A route is
## tagged with its tree and carries a negative Soul delta; it names no faction and writes no
## Reputation. Resolving it adds one to that tree's hidden tally, `GameState.tree_lean`.
const TREE_TAGS: Array[String] = ["paradox", "definition"]

@export var stable_id: String = ""
## Where the quest's ledger writes are filed (`Reputation.record`, `KarmaActs.record`). The ten
## Dom quests keep the default; a side quest outside Dom names its own location.
@export var ledger_scene: String = "dom"
## The `.dialogue` file holding `dialogue_title`. Empty keeps the shared Dom side-quest file.
@export_file("*.dialogue") var dialogue_path: String = ""
@export var giver_actor_id: String = ""
@export var participant_actor_ids: PackedStringArray = []
@export var hook_ids: PackedStringArray = []
@export var dialogue_title: String = ""
@export_multiline var decision_prompt: String = ""
@export var resolution_flag: String = ""
@export var outcome_ids: PackedStringArray = []
@export var outcome_labels: PackedStringArray = []
@export var outcome_faction_ids: PackedStringArray = []
@export var outcome_reputation_deltas: PackedFloat32Array = []
@export var outcome_causes: PackedStringArray = []
@export var outcome_readbacks: PackedStringArray = []
## Optional parallel reward metadata. Empty arrays preserve every existing resource.
@export var outcome_tags: Array[PackedStringArray] = []
@export var outcome_soul_deltas: PackedFloat32Array = []
## Karma base per outcome (owner item 21, `docs/karma-acts-draft.md` §2). Optional: empty means
## every outcome is 0, which writes nothing. When present it has one finite entry per outcome
## inside the Chapter 1 scale of ±20.
@export var outcome_karma_bases: PackedFloat32Array = []
## The `AccordZone.agreement_id`s each outcome re-Agrees (#520, owner rulings 2026-10-29).
## Optional: empty restores nothing. When present it has one list per outcome, and a non-empty
## list belongs only to an act_of_agreement outcome, which pays the Soul.
@export var outcome_restores_agreement: Array[PackedStringArray] = []


func outcome_count() -> int:
	return outcome_ids.size()


func quest_id_record() -> Dictionary:
	return StableIds.quest(stable_id)


func giver_id_record() -> Dictionary:
	return StableIds.actor(giver_actor_id)


func participant_id_records() -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	for actor_id in participant_actor_ids:
		records.append(StableIds.actor(actor_id))
	return records


func hook_id_records() -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	for hook_id in hook_ids:
		records.append(StableIds.quest(hook_id))
	return records


func outcome_for(outcome_id: String) -> Dictionary:
	var index := outcome_ids.find(outcome_id)
	if index < 0 or not has_complete_outcome_schema():
		return {}
	return {
		"id": outcome_ids[index],
		"label": outcome_labels[index],
		"faction_id": outcome_faction_ids[index],
		"reputation_delta": outcome_reputation_deltas[index],
		"cause": outcome_causes[index],
		"readback": outcome_readbacks[index],
		"tags": outcome_tags[index].duplicate() if not outcome_tags.is_empty() else PackedStringArray(),
		"soul_delta": outcome_soul_deltas[index] if not outcome_soul_deltas.is_empty() else 0.0,
		"karma_base": outcome_karma_bases[index] if not outcome_karma_bases.is_empty() else 0.0,
		"restores_agreement": (
			outcome_restores_agreement[index].duplicate()
			if not outcome_restores_agreement.is_empty() else PackedStringArray()
		),
	}


## The tree a set of outcome tags belongs to, or "" when the outcome is not a Soul-cost route.
static func tree_of(tags: PackedStringArray) -> String:
	for tree: String in TREE_TAGS:
		if tags.has(tree):
			return tree
	return ""


func has_complete_outcome_schema() -> bool:
	var count := outcome_count()
	return (
		count >= 2
		and outcome_labels.size() == count
		and outcome_faction_ids.size() == count
		and outcome_reputation_deltas.size() == count
		and outcome_causes.size() == count
		and outcome_readbacks.size() == count
		and has_valid_reward_schema()
		and has_valid_karma_schema()
		and has_valid_agreement_schema()
	)


const KARMA_BASE_LIMIT := 20.0


func has_valid_karma_schema() -> bool:
	if outcome_karma_bases.is_empty():
		return true
	if outcome_karma_bases.size() != outcome_count():
		return false
	for base: float in outcome_karma_bases:
		if not is_finite(base) or absf(base) > KARMA_BASE_LIMIT:
			return false
	return true


func has_valid_agreement_schema() -> bool:
	if outcome_restores_agreement.is_empty():
		return true
	if outcome_restores_agreement.size() != outcome_count():
		return false
	for index in outcome_count():
		var ids := outcome_restores_agreement[index]
		if ids.is_empty():
			continue
		if outcome_tags.is_empty() or not outcome_tags[index].has(ACT_OF_AGREEMENT_TAG):
			return false
		var seen: Dictionary = {}
		for agreement_id: String in ids:
			if agreement_id.strip_edges().is_empty() or seen.has(agreement_id):
				return false
			seen[agreement_id] = true
	return true


func has_valid_reward_schema() -> bool:
	if outcome_tags.is_empty() and outcome_soul_deltas.is_empty():
		return true
	if outcome_tags.size() != outcome_count() or outcome_soul_deltas.size() != outcome_count():
		return false
	for index in outcome_count():
		var seen_tags: Dictionary = {}
		for tag: String in outcome_tags[index]:
			var normalized := tag.strip_edges()
			if normalized.is_empty() or seen_tags.has(normalized):
				return false
			seen_tags[normalized] = true
		var soul_delta := outcome_soul_deltas[index]
		if not is_finite(soul_delta):
			return false
		var is_agreement := outcome_tags[index].has(ACT_OF_AGREEMENT_TAG)
		if is_agreement != (soul_delta > 0.0):
			return false
		var trees := 0
		for tree: String in TREE_TAGS:
			trees += int(outcome_tags[index].has(tree))
		if trees != int(soul_delta < 0.0):
			return false
	return true
