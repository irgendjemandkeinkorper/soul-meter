class_name SkillCheckService
extends Node
## The single percentile resolution service for all game checks.
##
## `resolve()` is the commit-time path. `preview()` only derives the chance and
## never consumes random numbers or Expert rerolls. Dialogue Manager discovers
## `check()` as a top-level autoload method, so [if check("recall", 45) /] uses
## this same service without a second dialogue-only implementation.

const MAX_EFFECTIVE_PERCENT := 95.0
## Ratified resolution (character-creation.md): a skill's base is its governing attribute x 8.
const PERCENT_PER_ATTRIBUTE_POINT := 8.0
const FIZZLE_FLOOR_PERCENT := 5.0  # PROVISIONAL — B11 owns the floor
const MIN_ROLL := 1
const MAX_ROLL := 100
const EXPERT_REROLL_CAP := 1
## PROVISIONAL (R11): 4 makes an Untrained tone equal the canon Intuition reduction exactly.
const TONE_BONUS_DIVISOR := 4.0
## PROVISIONAL — `docs/architecture-dramgid.md` §6 owns the magnitude. RFC-0007 §6
## states the Sway/Bellow modifier as a tier index (±0..±3) without naming a unit,
## so 1.0 makes `karma_bonus()` return exactly the RFC's number rather than a
## rescaling nobody ratified. On this service's 0..100 percentile scale that is a
## deliberately small nudge; if the numeric pass wants it to bite, this is the one
## line to change.
const KARMA_BONUS_PER_TIER := 1.0
const DEFAULT_FIZZLE_TABLE: FizzleTable = preload("res://globals/default_fizzle_table.tres")
const DramgidSchemaScript := preload("res://globals/stats/dramgid_schema.gd")

static var SKILL_DEFINITIONS: Dictionary = DramgidSchemaScript.skill_check_definitions()
const TIER_BONUS: Dictionary = {
	"untrained": 0.0,
	"trained": 20.0,
	"expert": 35.0,
}

var fizzle_table: FizzleTable = DEFAULT_FIZZLE_TABLE
var random_number_generator := RandomNumberGenerator.new()
var _expert_rerolls_used: Dictionary = {}
## Silver Tongue (owner 2026-12-21, character-build §5): members who have spent this
## conversation's Sway retry. Cleared whenever a conversation starts; never saved.
var _silver_tongue_used: Dictionary = {}
## FR-205 (#100): ring buffer of the most recent committed checks so the character
## sheet can surface the numbers (skill%, roll, result). UI-facing convenience —
## deliberately NOT serialized into saves.
const CHECK_LOG_CAP := 20
var _check_log: Array[Dictionary] = []


func _ready() -> void:
	random_number_generator.randomize()
	var dialogue := get_node_or_null(^"/root/DialogueManager")
	if dialogue != null and dialogue.has_signal("dialogue_started"):
		dialogue.connect("dialogue_started", _on_conversation_started)


## A new conversation: every Silver Tongue retry is available again.
func _on_conversation_started(_resource: Variant = null) -> void:
	_silver_tongue_used.clear()


## Return the effective percentage without rolling or consuming a reroll.
func preview(
	skill_name: String,
	member: PartyMember = null,
	situational_modifiers: float = 0.0
) -> float:
	var normalized_skill := _normalize_skill_name(skill_name)
	if not SKILL_DEFINITIONS.has(normalized_skill):
		return 0.0
	var subject := member if member != null else _protagonist()
	if subject == null:
		return 0.0
	var definition: Dictionary = SKILL_DEFINITIONS[normalized_skill]
	var attribute_name: String = definition.attribute
	var attribute_value := float(subject.attribute_value(StringName(attribute_name)))
	var tier_name := _normalize_tier(str(subject.skill_tiers.get(normalized_skill, "untrained")))
	var tier_bonus := float(TIER_BONUS.get(tier_name, 0.0))
	var advancement_percent := float(subject.skill_percentages.get(normalized_skill, 0.0))
	# Ancestry Blood (owner item 53): a people's canon check modifier, e.g. Ghorr −10 on
	# Alacrity checks.
	var ancestry_modifier := AncestryKits.check_modifier(subject, attribute_name)
	# Traits (owner 2026-12-21, character-build §2): points on the skill, before the cap.
	var trait_points := BuildEffects.skill_points(subject, normalized_skill)
	return clampf(
		attribute_value * PERCENT_PER_ATTRIBUTE_POINT + tier_bonus + advancement_percent + situational_modifiers
			+ karma_bonus(normalized_skill) + ancestry_modifier + trait_points,
		0.0,
		MAX_EFFECTIVE_PERCENT
	)


## Explicitly named alias for callers that want the derived value.
func effective_percent(
	skill_name: String,
	member: PartyMember = null,
	situational_modifiers: float = 0.0
) -> float:
	return preview(skill_name, member, situational_modifiers)


## RFC-0007 §6 (RULE.TIER_INDEXED_SKILLS), live since #384 put Yothmeru on the
## Renown ledger. Sway and Bellow are the only two skills that carry a
## `karma_direction`, and they read the TIER, not the raw score: Uncertain +0,
## Upright/Troubled ±1, Virtuous/Cruel ±2, Exalted/Damned ±3. Sway gains from
## good Karma and Bellow from bad, which falls out of multiplying the signed tier
## offset by the skill's direction (+1 for Sway, −1 for Bellow).
##
## Karma is the PLAYER's ledger, not the subject's — `Renown` is global. A
## preview for a companion still reads the party's standing, which is right: the
## room is reacting to who it thinks it is dealing with.
func karma_bonus(skill_name: String) -> float:
	var normalized_skill := _normalize_skill_name(skill_name)
	var definition: Dictionary = SKILL_DEFINITIONS.get(normalized_skill, {})
	var direction := int(definition.get("karma_direction", 0))
	if direction == 0:
		return 0.0
	return float(_karma_tier_offset() * direction) * KARMA_BONUS_PER_TIER


## `Renown` is an autoload, and autoload identifiers do not exist in a `--script`
## tool run: adding a bare `Renown` reference to this file stopped
## `tools/casting_economy_sweep.gd` compiling at all, because the tool preloads
## this script and the whole file then failed to compile. Resolving the node
## through the tree keeps every tool that preloads `globals/` able to run
## headlessly. In a booted game the node is always there, so this is the same
## value by a slower path — and `karma_bonus()` is a per-check call, not
## per-frame.
func _karma_tier_offset() -> int:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		var node := (loop as SceneTree).root.get_node_or_null(^"Renown")
		if node != null and node.has_method("karma_tier_offset"):
			return int(node.call("karma_tier_offset"))
	return 0


## Hush/Waning Loom penalty in percentage points (#349; owner rulings 2026-09-08 and
## 2026-10-11: Hush/Waning zones ARE AccordZone, strength derived from `accord_delta`).
## `zone` is an `AccordZone`, or a cell's summed zone delta from `FieldMap.zone_delta(cell)`;
## null or anything else is neutral. Not subtracted inside `preview()`: field verbs (#284)
## subtract it from their situational modifier — locks, loot-table rows and pockets read
## `FieldMap.zone_delta_for(self)`. Dialogue checks read no zone.
func loom_penalty(skill_name: String, zone: Variant) -> int:
	var delta := 0.0
	if zone is AccordZone:
		delta = float((zone as AccordZone).effective_delta())
	elif zone is float or zone is int:
		delta = float(zone)
	else:
		return 0
	var skill: Dictionary = DramgidSchemaScript.SKILLS.get(_normalize_skill_name(skill_name), {})
	return AccordMath.loom_penalty(
		int(skill.get("loom", DramgidSchemaScript.LoomSensitivity.NONE)), delta
	)


## Resolve a committed check. `forced_rolls` exists for deterministic tests and
## tools; production callers leave it empty and use the service RNG.
func resolve(
	skill_name: String,
	member: PartyMember = null,
	situational_modifiers: float = 0.0,
	scene_id: String = "",
	forced_rolls: Array[int] = []
) -> Dictionary:
	var normalized_skill := _normalize_skill_name(skill_name)
	var subject := member if member != null else _protagonist()
	var effective := preview(normalized_skill, subject, situational_modifiers)
	var rolls: Array[int] = forced_rolls.duplicate()
	var first_roll := _next_roll(rolls)
	var succeeded := _roll_succeeds(first_roll, effective)
	var used_reroll := false
	if not succeeded and subject != null and _is_expert(subject, normalized_skill):
		var reroll_key := _reroll_key(subject, normalized_skill, scene_id)
		var rerolls_used := clampi(int(_expert_rerolls_used.get(reroll_key, 0)), 0, EXPERT_REROLL_CAP)
		if rerolls_used < EXPERT_REROLL_CAP:
			_expert_rerolls_used[reroll_key] = rerolls_used + 1
			used_reroll = true
			var reroll := _next_roll(rolls)
			succeeded = _roll_succeeds(reroll, effective)
			first_roll = reroll
	var silver_tongue := false
	if (
		not succeeded and subject != null and normalized_skill == BuildEffects.SILVER_TONGUE_SKILL
		and subject.perk_ids.has(GeneralPerks.SILVER_TONGUE)
		and not _silver_tongue_used.has(_member_key(subject))
	):
		_silver_tongue_used[_member_key(subject)] = true
		silver_tongue = true
		var retry := _next_roll(rolls)
		succeeded = _roll_succeeds(retry, effective)
		first_roll = retry
	var result := {
		"success": succeeded,
		"roll": first_roll,
		"effective_percent": effective,
		"rerolled": used_reroll,
		"silver_tongue": silver_tongue,
	}
	var entry := result.duplicate(true)
	entry["skill"] = String(normalized_skill)
	entry["subject"] = subject.display_name if subject != null else ""
	entry["modifiers"] = situational_modifiers
	entry["scene_id"] = scene_id
	_check_log.append(entry)
	while _check_log.size() > CHECK_LOG_CAP:
		_check_log.pop_front()
	return result


## FR-205: most-recent-last list of committed checks (see _check_log above).
func recent_checks() -> Array[Dictionary]:
	return _check_log.duplicate(true)


## Result of the newest committed check. An empty log has no successful check.
func last_check_succeeded() -> bool:
	if _check_log.is_empty():
		return false
	return bool(_check_log.back().get("success", false))


## Dialogue conditions are previews: evaluating a response must not roll before
## the player commits to it. `difficulty` is the minimum effective percentage
## required by the authored gate, while the eventual committed resolution still
## goes through resolve().
func check(skill_name: String, difficulty: float, member: PartyMember = null) -> bool:
	return preview(skill_name, member) >= clampf(difficulty, 0.0, MAX_EFFECTIVE_PERCENT)


func reset_scene_rerolls(scene_id: String = "") -> void:
	var prefix := scene_id + ":"
	for key: String in _expert_rerolls_used.keys():
		if key.begins_with(prefix):
			_expert_rerolls_used.erase(key)


func to_dict() -> Dictionary:
	return normalize_save_data({"expert_rerolls_used": _expert_rerolls_used})


func from_dict(data: Variant) -> void:
	var normalized := normalize_save_data(data)
	_expert_rerolls_used = normalized["expert_rerolls_used"].duplicate(true)


static func normalize_save_data(data: Variant) -> Dictionary:
	var normalized_used: Dictionary = {}
	if not data is Dictionary:
		return {"expert_rerolls_used": normalized_used}
	var raw_used: Variant = data.get("expert_rerolls_used", {})
	if not raw_used is Dictionary:
		return {"expert_rerolls_used": normalized_used}
	for key: Variant in raw_used:
		if not key is String:
			continue
		var raw_count: Variant = raw_used[key]
		var count := 0
		if raw_count is bool:
			count = 1 if raw_count else 0
		elif raw_count is int or raw_count is float:
			count = int(raw_count)
		normalized_used[String(key)] = clampi(count, 0, EXPERT_REROLL_CAP)
	return {"expert_rerolls_used": normalized_used}


## Calculate the casting-side fizzle chance from the tunable Resource table.
##
## The FORMULA IS THE SINGLE SOURCE OF TRUTH (ratified 2026-08-03). The table
## supplies inputs only — it must never carry precomputed outputs that could
## disagree with the formula. An earlier revision short-circuited to a stored
## `sanity_readings` lookup, which silently overrode the formula at named points;
## that path is deliberately gone. If a documented reading and the formula ever
## disagree again, the documentation is wrong, not the code.
##
## Percentages are rounded to the nearest integer; exact .5 values use the
## authored table's display convention (small Note values round upward, while
## larger Song/Refrain values truncate) so the ratified readings remain exact.
## `tone_bonus` (docs/architecture-chargen-dramgid.md §4.2, PROVISIONAL R3/R11) is the
## learned part of the caster's lowest Tone across the composition — tier bonus plus
## advancement, never the attribute part, which is already `intuition_reduction`. An
## Untrained tone contributes 0, so every ratified reading is unchanged; F3c passes the real
## value from `fizzle.tone_bonus` in the forecast context.
## `ancestry_relief` is the caster's ancestry attunement (owner item 53, 2026-12-02: −5 on the
## attuned element, Vael −3 on all), taken off beside the other reductions. 0 by default, so
## every ratified reading is unchanged.
func fizzle_percent(
	agreement_integrity: float,
	breadth: String,
	strain_steps: int,
	magnitude: String,
	intuition: int,
	mastery: bool = false,
	patron: String = "",
	tone_bonus: float = 0.0,
	ancestry_relief: float = 0.0
) -> float:
	var breadth_key := breadth.to_lower()
	var magnitude_key := magnitude.to_lower()
	var base := clampf(100.0 - agreement_integrity, 0.0, 100.0)
	var breadth_add := float(fizzle_table.breadth_add.get(breadth_key, 0.0))
	var strain_add := float(fizzle_table.strain_add.get(str(strain_steps), 0.0))
	var multiplier := float(fizzle_table.magnitude_multiplier.get(magnitude_key, 1.0))
	var intuition_reduction := intuition_fizzle_reduction(intuition)
	var tone_reduction := float(floori(maxf(tone_bonus, 0.0) / TONE_BONUS_DIVISOR))
	var mastery_reduction := 0.0
	if mastery and magnitude_key in ["note", "phrase"]:
		mastery_reduction = 100.0
	var raw := clampf(
		(base + breadth_add + strain_add) * multiplier
			- intuition_reduction - tone_reduction - mastery_reduction - maxf(ancestry_relief, 0.0),
		0.0,
		MAX_EFFECTIVE_PERCENT
	)
	var rounded := _round_fizzle(raw, magnitude_key)
	if _is_fickah_or_locksmirk(patron):
		return maxf(FIZZLE_FLOOR_PERCENT, rounded)
	return rounded


## Canon base fizzle reduction from Intuition: 2 points of fizzle per point above 2.
static func intuition_fizzle_reduction(intuition: int) -> float:
	return maxi(intuition - 2, 0) * 2.0


## FR-506 thinning gradient: adapts a zone's Harmonic Accord (Agreement Integrity
## renamed, #329) for the fizzle formula's INPUT — the ratified formula itself is
## untouched. Each thinning tier toward the front costs accord, so casting fizzles
## more the closer the map gets to the Wound. PROVISIONAL balance value.
## The function and parameter names below keep their old spelling deliberately:
## #329 renames the quantity and the context key, not the ratified formula's surface.
const THINNING_INTEGRITY_PENALTY_PER_TIER := 5.0


func location_fizzle_integrity(base_integrity: float, scene_path: String) -> float:
	var tier := LocationRegistry.thinning_tier_by_scene(scene_path)
	return clampf(base_integrity - tier * THINNING_INTEGRITY_PENALTY_PER_TIER, 0.0, 100.0)


func calculate_fizzle(
	agreement_integrity: float,
	breadth: String,
	strain_steps: int,
	magnitude: String,
	intuition: int,
	mastery: bool = false,
	patron: String = "",
	tone_bonus: float = 0.0
) -> float:
	return fizzle_percent(
		agreement_integrity, breadth, strain_steps, magnitude, intuition, mastery, patron, tone_bonus
	)


## The learned Tone bonus (tier + advancement) of the member's LOWEST tone across
## `elements` — RFC-0002 OQ-0007's "lowest Resonance", PROVISIONAL. Elements without a
## tone skill, or an empty list, contribute 0.
func tone_bonus_for(member: PartyMember, elements: Array) -> float:
	if member == null or elements.is_empty():
		return 0.0
	var lowest := INF
	for element in elements:
		var skill_id := DramgidSchemaScript.tone_skill_for(element)
		if skill_id.is_empty():
			lowest = minf(lowest, 0.0)
			continue
		var tier_name := _normalize_tier(str(member.skill_tiers.get(skill_id, "untrained")))
		var learned := float(TIER_BONUS.get(tier_name, 0.0)) \
			+ float(member.skill_percentages.get(skill_id, 0.0))
		lowest = minf(lowest, learned)
	return 0.0 if lowest == INF else maxf(lowest, 0.0)


func _round_fizzle(value: float, magnitude: String) -> float:
	var fractional := value - floorf(value)
	if is_equal_approx(fractional, 0.5) and magnitude in ["song", "refrain"]:
		return floorf(value)
	return floorf(value + 0.5)


func _roll_succeeds(roll: int, effective: float) -> bool:
	return roll >= MIN_ROLL and roll <= MAX_ROLL and roll <= effective


func _next_roll(forced_rolls: Array[int]) -> int:
	if not forced_rolls.is_empty():
		return clampi(forced_rolls.pop_front(), MIN_ROLL, MAX_ROLL)
	return random_number_generator.randi_range(MIN_ROLL, MAX_ROLL)


func _is_expert(member: PartyMember, skill_name: String) -> bool:
	return _normalize_tier(str(member.skill_tiers.get(skill_name, "untrained"))) == "expert"


func _reroll_key(member: PartyMember, skill_name: String, scene_id: String) -> String:
	var resolved_scene := scene_id
	if resolved_scene.is_empty() and is_inside_tree() and get_tree().current_scene != null:
		resolved_scene = get_tree().current_scene.scene_file_path
	if resolved_scene.is_empty():
		resolved_scene = "default"
	# `member.id` and NOT `get_instance_id()`: the latter is process-local and
	# allocation-order dependent, so the same encounter with the same inputs
	# produces a different key on a second run. Gate T criterion 7 requires
	# identical inputs to give identical results. `GameState` populates `id` for
	# every recruit; the display-name fallback only covers a hand-built member in
	# a test fixture.
	var member_key := member.id if not member.id.is_empty() else member.display_name
	return "%s:%s:%s" % [resolved_scene, member_key, skill_name]


func _member_key(member: PartyMember) -> String:
	return member.id if not member.id.is_empty() else member.display_name


func _normalize_skill_name(skill_name: String) -> String:
	return skill_name.to_lower().replace("-", "_").replace(" ", "_")


func _normalize_tier(tier_name: String) -> String:
	return tier_name.to_lower().replace("-", "_").replace(" ", "_")


func _is_fickah_or_locksmirk(patron: String) -> bool:
	var normalized := patron.to_lower().replace("-", "_")
	return normalized.contains("fickah") or normalized.contains("locksmirk")


func _protagonist() -> PartyMember:
	var state := get_node_or_null("/root/GameState")
	if state != null and state.has_method("protagonist"):
		return state.protagonist()
	return null
