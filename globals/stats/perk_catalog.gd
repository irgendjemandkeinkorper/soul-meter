class_name PerkCatalog
extends RefCounted
## Runtime reader for the patron-class perks (#285). Canon owns them
## (`canon/<hub>/perks/*.json`, schema `weftlumin.perk.v1`), Pandora stores them, and
## tools/generate_gloot.gd emits `data/generated/perks.json`; nothing here reads Pandora.
##
## Owner item 2 (ruled 2026-10-16, confirmed 2026-10-22): perks at levels 2 / 4 / 6, one pick
## each. Owner item 22 (2026-10-24): the lists in docs/perks-draft-285.md are approved; a
## level-6 capstone pair offers one gated and one ungated perk. A pick is a pick: no respec in
## Chapter 1.
##
## Owner ruling 2026-12-21 (docs/design/character-build-2026-12-21.md §5): each pick is from the
## class list OR the shared pool (`GeneralPerks`), each general perk once. The k-th pick a member
## makes belongs to PICK_LEVELS[k], so a general pick at level 2 spends the level-2 pick and the
## class's level-2 perk is no longer offered.

const DATA_PATH := "res://data/generated/perks.json"
const PICK_LEVELS: Array[int] = [2, 4, 6]
## Perks whose effect is already in play without an op. Jam the Gears and Nothing Wasted
## shipped as class features before the cadence existed. Any perk with an `effect_op` is in
## play too; the rest are recorded when picked and gain their effect in a later #285 slice, so
## the sheet marks them planned rather than pretend they work.
const IN_PLAY: Dictionary = {
	"locksmirk-jam-the-gears": true,
	"husk-bearer-nothing-wasted": true,
}
## What the engine reads (docs/perks-draft-285.md §3). The seed refuses any other op, so a typo
## fails the bake. "" is a perk with no wired effect yet.
##   cap_delta              — the class resource's cap rises by `effect_value`
##   first_payer_multiplier — the first recorded name to pay each battle pays `effect_value`×
##   retry_on_ally_turns    — an armed Jam also retries when an ally's turn starts
##   forgive_streak_once    — once per battle, the repeat that would unbalance does not
##   redraw_lowest_once     — once per battle, a hidden draw landing the lowest row draws again
## Capstones (#285 slice 3; CT values are a delay, Breath/Hunger/Scar values a count):
##   bank_scar_at_start, refund_scar_on_down, hunger_on_dot_kill, linger_after_cancel,
##   floor_lowest_draw, draw_twice_keep_higher, sentence_sooner, unjammable_with_ally_adjacent,
##   own_name_twice (recordings), refund_reaches_all_recorded, contract_twice (per enemy),
##   delay_on_bind, delay_first_attacker, delay_on_armed_jam (CT), fizzle_rebalances_once,
##   free_jam_after_cancel, witnessed_fizzle_bonus (extra tokens)
## Signatures (#285 slice 4, ruled 2026-10-26):
##   reflect_next_attack (percent sent back), stabilize_recorded (HP left), debt_of_arms (HP paid
##   and damage added), second_casting (tokens spent), chain_on_top_row, sequenced_verdict,
##   unspoken_term; carry_one_clarity, carry_one_token (count carried into the next battle)
const EFFECT_OPS: PackedStringArray = [
	"", "cap_delta", "first_payer_multiplier", "retry_on_ally_turns",
	"forgive_streak_once", "redraw_lowest_once",
	"bank_scar_at_start", "refund_scar_on_down", "hunger_on_dot_kill", "linger_after_cancel",
	"floor_lowest_draw", "draw_twice_keep_higher", "sentence_sooner",
	"unjammable_with_ally_adjacent", "own_name_twice", "refund_reaches_all_recorded",
	"contract_twice", "delay_on_bind", "delay_first_attacker", "delay_on_armed_jam",
	"fizzle_rebalances_once", "free_jam_after_cancel", "witnessed_fizzle_bonus",
	"reflect_next_attack", "stabilize_recorded", "debt_of_arms", "second_casting",
	"chain_on_top_row", "sequenced_verdict", "unspoken_term", "carry_one_clarity", "carry_one_token",
	"sacred_clarity", "read_aloud",
]

static var _rows: Array[Dictionary] = []
static var _by_id: Dictionary = {}


static func all() -> Array[Dictionary]:
	_ensure_loaded()
	return _rows.duplicate(true)


## A class perk or a general one (`GeneralPerks`); {} for an unknown id.
static func definition(perk_id: String) -> Dictionary:
	_ensure_loaded()
	if _by_id.has(perk_id):
		return (_by_id[perk_id] as Dictionary).duplicate(true)
	return GeneralPerks.definition(perk_id)


## The shared pool, in table order (owner 2026-12-21).
static func general() -> Array[Dictionary]:
	return GeneralPerks.all()


static func is_general(perk_id: String) -> bool:
	return GeneralPerks.is_general(perk_id)


## The class's perks in sheet order: level, then id.
static func for_class(class_id: String) -> Array[Dictionary]:
	_ensure_loaded()
	var result: Array[Dictionary] = []
	for row: Dictionary in _rows:
		if str(row["class_id"]) == class_id:
			result.append(row.duplicate(true))
	return result


static func is_in_play(perk_id: String) -> bool:
	if GeneralPerks.is_general(perk_id):
		return GeneralPerks.is_in_play(perk_id)
	return IN_PLAY.has(perk_id) or not str(definition(perk_id).get("effect_op", "")).is_empty()


## Sum of `effect_value` over the picked perks carrying `op`. 0 when none does, so a caller
## can add it unconditionally. Unknown ids are skipped, like `picked()`.
static func effect_total(perk_ids: PackedStringArray, op: String) -> int:
	var total := 0
	for perk_id: String in perk_ids:
		var row := definition(perk_id)
		if str(row.get("effect_op", "")) == op:
			total += int(row.get("effect_value", 0))
	return total


## The perks a member has picked, in pick-level order. Ids the catalog no longer knows are
## skipped, not dropped from the save. Each row carries `pick_level`: the class row's own level,
## or for a general perk the level whose pick it spent.
static func picked(member: PartyMember) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if member == null:
		return result
	for perk_id: String in member.perk_ids:
		var row := definition(perk_id)
		if row.is_empty():
			continue
		var slot := mini(result.size(), PICK_LEVELS.size() - 1)
		row["pick_level"] = PICK_LEVELS[slot] if GeneralPerks.is_general(perk_id) else int(row["level"])
		result.append(row)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["pick_level"]) < int(b["pick_level"])
	)
	return result


## The lowest pick level the member has reached and not yet spent, or 0. Levels are taken in
## order, so a member who jumps from 1 to 5 picks the level-2 perk before the level-4 one. The
## k-th pick spends PICK_LEVELS[k], whether it came from the class list or the shared pool. A
## member with no class perks (no patron class) has no picks at all.
static func pending_level(member: PartyMember) -> int:
	if member == null or for_class(member.class_id).is_empty():
		return 0
	var spent := picked(member).size()
	if spent >= PICK_LEVELS.size():
		return 0
	var level: int = PICK_LEVELS[spent]
	return level if level <= member.level else 0


## What the member may choose from right now: every perk at the pending level, gated or not.
## The caller shows `gate_refusal()` beside a gated one it cannot take yet.
static func offers(member: PartyMember) -> Array[Dictionary]:
	var level := pending_level(member)
	var result: Array[Dictionary] = []
	if level == 0:
		return result
	for row: Dictionary in for_class(member.class_id):
		if int(row["level"]) == level:
			result.append(row)
	return result


## The shared pool on offer at the open pick: every general perk the member has not taken yet,
## met or not. The caller dims one whose `general_refusal()` is not empty.
static func general_offers(member: PartyMember) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if pending_level(member) == 0:
		return result
	for row: Dictionary in GeneralPerks.all():
		if not member.perk_ids.has(str(row["id"])):
			result.append(row)
	return result


## Empty when the member meets the general perk's requirements; otherwise why not, in the
## dialogue lock's voice. A class perk has no requirements here (its gate is `gate_refusal`).
static func general_refusal(member: PartyMember, perk: Dictionary) -> String:
	return GeneralPerks.requirement_refusal(member, perk)


## Empty when the perk's gate is open, otherwise the sentence the sheet shows. Reads the
## live ledgers through Renown's tier helpers, the same ones NPC reactions use.
## Karma gates went live with the Karma act writers (owner, 2026-10-25); item 22 had held them.
static func gate_refusal(perk: Dictionary) -> String:
	var fame := str(perk.get("minimum_fame_tier", ""))
	if not fame.is_empty() and not Renown.fame_tier_at_least(fame):
		return "Needs Fame: %s or more." % fame
	var karma_floor := str(perk.get("minimum_karma_tier", ""))
	if not karma_floor.is_empty() and not Renown.karma_tier_at_least(karma_floor):
		return "Needs Karma: %s or better." % karma_floor
	var karma_ceiling := str(perk.get("maximum_karma_tier", ""))
	if not karma_ceiling.is_empty() and not Renown.karma_tier_at_most(karma_ceiling):
		return "Needs Karma: %s or worse." % karma_ceiling
	return ""


## Records a pick. Refuses anything but one of `offers(member)` whose gate is open, or a
## general perk the member has not taken and whose requirements it meets.
static func pick(member: PartyMember, perk_id: String) -> Dictionary:
	var refused := func(reason: StringName, message: String) -> Dictionary:
		return {"allowed": false, "reason": reason, "message": message}
	if member == null:
		return refused.call(&"no_member", "Nobody to choose for.")
	var row := definition(perk_id)
	if row.is_empty():
		return refused.call(&"unknown_perk", "No such perk.")
	var level := pending_level(member)
	if GeneralPerks.is_general(perk_id):
		if level == 0 or member.perk_ids.has(perk_id):
			return refused.call(&"not_offered", "%s is not on offer now." % row["display_name"])
		var unmet := general_refusal(member, row)
		if not unmet.is_empty():
			return refused.call(&"requirements", unmet)
		member.perk_ids.append(perk_id)
		return {"allowed": true, "reason": &"", "message": "%s learned %s." % [member.display_name, row["display_name"]]}
	if str(row["class_id"]) != member.class_id:
		return refused.call(&"wrong_class", "%s is not a %s perk." % [row["display_name"], member.class_id])
	if level == 0 or int(row["level"]) != level:
		return refused.call(&"not_offered", "%s is not on offer now." % row["display_name"])
	var gate := gate_refusal(row)
	if not gate.is_empty():
		return refused.call(&"gated", gate)
	member.perk_ids.append(perk_id)
	return {"allowed": true, "reason": &"", "message": "%s learned %s." % [member.display_name, row["display_name"]]}


static func key_for(perk_id: String, field: String) -> String:
	var normalized_id := perk_id.strip_edges().to_upper().replace("-", "_")
	return "PERK_%s_%s" % [normalized_id, "NAME" if field == "name" else "BLURB"]


static func display_name(perk: Dictionary) -> String:
	return _text(perk, "name", str(perk.get("display_name", "")))


static func blurb(perk: Dictionary) -> String:
	return _text(perk, "blurb", str(perk.get("blurb", "")))


static func _text(perk: Dictionary, field: String, fallback: String) -> String:
	# The shared pool is not generated from Pandora, so it has no PERK_* key: its English line is
	# the msgid (locale/project.pot, DRAFT).
	if GeneralPerks.is_general(str(perk.get("id", ""))):
		return TranslationServer.translate(fallback)
	var key := key_for(str(perk.get("id", "")), field)
	return ItemLocalization.with_fallback(TranslationServer.translate(key), key, fallback)


static func _ensure_loaded() -> void:
	if not _rows.is_empty():
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not parsed is Array:
		push_error("Could not load generated perk data from %s." % DATA_PATH)
		return
	for row: Variant in parsed:
		if row is Dictionary:
			_rows.append(row)
			_by_id[str(row["id"])] = row
