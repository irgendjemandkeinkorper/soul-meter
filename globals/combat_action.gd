class_name CombatAction
extends Resource
## Data carried by the combat engine. GodotGAS can implement the effects
## behind this seam later without making battle flow depend on that addon.

enum Kind { ATTACK, GUARD, STABILIZE, RESOLUTION, MOVE, PASS, DEFINING_STRIKE, CAST }
enum Verb { MOVE, ATTACK, CAST, ITEM, SPEECH, DEFEND }

@export var id: StringName
@export var display_name: String
@export var kind: Kind = Kind.ATTACK
@export var verb: Verb = Verb.ATTACK
@export_range(0, 20) var ap_cost: int = 1
## FR-102a charge-time cost. -1 means "not authored yet" and falls back to a conversion from
## `ap_cost` in CombatRules.charge_cost_for() — a migration shim, not a permanent mapping.
## `ap_cost` stays until the CT chassis clears Gate T (amendment §8.1: AP compatibility is not
## removed in the same change that first makes CT authoritative).
@export_range(-1, 200) var ct_cost: int = -1
@export var power_bonus: int = 0
## FK into `ElementWheel.ORDER` — the ability's Wheel element, read as `ability.element_id` by
## `Resolution.resolve()` (globals/combat/resolution.gd). Empty is NOT a valid ability element
## for that call (`resolve()` blocks with `&"unknown_element"` if it does not resolve to a real
## Wheel entry) — `CombatController.calculate_damage()` substitutes a documented neutral
## placeholder (`_UNAUTHORED_ELEMENT_ID`) when this is left empty, so authoring it is optional
## here but the resolver itself always needs a real one. Mirrors `AbilityDefinition.element_id`
## (globals/jobs/ability_definition.gd) for the day content is generated from Pandora instead of
## hand-authored via `CombatAction.make()`.
@export var element_id: StringName = &""
## Elements & Music composition magnitude (`CompositionResolver.VALID_MAGNITUDES`), read as
## `ability.magnitude` by `Resolution.resolve()`. `&"note"` (single-element Tone) is both the
## default here and `Resolution.resolve()`'s own fallback when the key is absent, so leaving
## this unauthored is always safe — it never blocks the casting gate (Tone is always allowed).
@export var magnitude: StringName = &"note"
## Negative pushes Chaos; positive pushes Order.
@export_range(-100, 100) var balance_shift: int = 0
@export var soul_cost: float = 0.0
@export var outcome_id: StringName = &""
@export var minimum_enemy_rounds: int = 0
@export_range(-100, 100) var minimum_balance: int = -100
@export_range(-100, 100) var maximum_balance: int = 100
@export var lock_reason: String = ""
## Opaque positioning vocabulary interpreted only by BattlefieldModel.
@export var target_profile: StringName = &"melee"
@export var aoe_shape: StringName = &"single"
@export var destination: StringName = &""
@export_range(0, 100) var center_pull: int = 10
@export var player_available: bool = true
## Optional class-resource command routed by CombatController for PASS-kind actions.
@export var class_resource_action: StringName = &""
## Class commands retain PASS-kind execution but declare their own target side.
@export_enum("self", "ally", "enemy") var class_resource_target: String = "self"
## Authored parameters only; transient player options cannot replace this payload.
@export var class_resource_payload: Dictionary = {}
## Authored effect pipeline id (`CombatController._EFFECT_*`), the data seam for card content
## that is not a plain hit: fire lines, Burning, pulls, delayed releases. Empty means the kind's
## default behavior. Unknown ids are refused at query time, never silently ignored.
@export var effect_id: StringName = &""
## Parameters for `effect_id`, plus the shared gates every effect action may declare:
## `range` (Chebyshev cells), `requires_patron`, `requires_tier` (2 = Chord gate, 3 = Triad gate),
## `refrain_use` (spends the caster's one Refrain allowance), `ledger_entry` (files through the
## Pazzah Ledger and needs a free entry). Authored only; player options never replace it.
@export var effect_payload: Dictionary = {}
## True for an authored spell card: `Resolution` rolls fizzle, spends `breath_cost`, lays
## Aftertones and Tempo exactly as a loadout ability would, and `power_bonus` is the card's flat
## creature power instead of a bonus on the actor's attack.
@export var spell: bool = false
@export_range(0, 200) var breath_cost: int = 0
## A working with no direct HP damage (Douse, Hook and Draw). The to-hit roll still happens.
@export var no_damage: bool = false
## Which side an effect action targets: "enemy" (default), "ally", or "any" (a living creature
## on either side, Douse). Cell-targeted actions use `target_profile = &"cells"` instead.
@export_enum("enemy", "ally", "any") var target_side: String = "enemy"
@export_multiline var description: String = ""
## Owner item 65 (2026-12-11): the half of a creature card that works on material objects
## (Kindle, Douse). It is shown only on a battlefield where the map placed objects, so a card
## never promises a target no map has.
@export_multiline var object_text: String = ""
## Opt-in called-shot profiles keyed by anatomy location. Each authors positive
## ap_surcharge, ct_surcharge and accuracy_penalty (percentage points).
## Empty preserves ordinary attacks. The first producer is a debug lab fixture.
@export var aim_profiles: Dictionary = {}
## Delivery metadata (called-shots task 8): the action needs an intact voice. Element or
## spell classification alone never implies this; content authors it explicitly.
@export var requires_voice: bool = false
## Ancestry Inheritances (owner item 53): the kit Signature this command is (`AncestryKits`
## signature id, e.g. &"settle"). Only a combatant of the people that owns it may use it, once
## a battle; every other combatant's bar hides it. Empty for every other command.
@export var ancestry_signature: StringName = &""


static func make(
	action_id: StringName,
	name: String,
	action_kind: Kind,
	power: int = 0,
	shift: int = 0,
	cost: float = 0.0,
	action_point_cost: int = 1
) -> CombatAction:
	var action := CombatAction.new()
	action.id = action_id
	action.display_name = name
	action.kind = action_kind
	action.power_bonus = power
	action.balance_shift = shift
	action.soul_cost = cost
	action.ap_cost = action_point_cost
	match action_kind:
		Kind.GUARD, Kind.STABILIZE:
			action.verb = Verb.DEFEND
			action.target_profile = &"self"
		Kind.RESOLUTION:
			action.verb = Verb.SPEECH
			action.target_profile = &"encounter"
		Kind.MOVE:
			action.verb = Verb.MOVE
			action.target_profile = &"self"
		Kind.CAST:
			action.verb = Verb.CAST
			action.target_profile = &"ranged"
	return action


static func from_context_row(row: Dictionary) -> CombatAction:
	var action := CombatAction.new()
	action.id = StringName(row.get("id", ""))
	action.display_name = str(row.get("display_name", action.id))
	action.kind = Kind.RESOLUTION
	action.verb = Verb.SPEECH
	action.target_profile = &"encounter"
	action.ap_cost = int(row.get("ap_cost", 0))
	action.soul_cost = float(row.get("soul_cost", 0.0))
	action.outcome_id = StringName(row.get("outcome_id", ""))
	action.minimum_enemy_rounds = int(row.get("minimum_enemy_rounds", 0))
	action.minimum_balance = int(row.get("minimum_balance", -100))
	action.maximum_balance = int(row.get("maximum_balance", 100))
	action.lock_reason = str(row.get("lock_reason", "Requirements not met."))
	return action


func summary() -> String:
	var costs: Array[String] = [CombatRules.default_ct_text(self)]
	if breath_cost > 0:
		costs.append("%d Breath" % breath_cost)
	if not is_zero_approx(soul_cost):
		costs.append("%d Soul" % int(soul_cost))
	var parts := PackedStringArray([target_text()])
	var effect := effect_text()
	if not effect.is_empty():
		parts.append(effect)
	parts.append(" + ".join(costs))
	return " · ".join(parts)


## Who or what the command is aimed at, in the summary's words ("Enemy target", "Self").
func target_text() -> String:
	var target := "Enemy target"
	match kind:
		Kind.DEFINING_STRIKE:
			target = "Named weakness"
		Kind.GUARD, Kind.STABILIZE:
			target = "Self"
		Kind.RESOLUTION:
			target = "Encounter"
		Kind.PASS:
			if verb == Verb.SPEECH:
				target = "Encounter"
	if not class_resource_action.is_empty():
		target = class_resource_target.capitalize()
	if not ancestry_signature.is_empty() and target_profile == &"self":
		target = "Self"
	if targets_cells():
		target = GridMetric.step_word().capitalize()
	elif target_side == "ally":
		target = "Ally"
	elif target_side == "any":
		target = "Creature"
	return target


## What the command does: its authored description, else the kind's stock line. With
## `objects_present`, the card's object half (`object_text`) follows.
func effect_text(objects_present: bool = false) -> String:
	if not description.is_empty():
		if objects_present and not object_text.is_empty():
			return "%s %s" % [description, object_text]
		return description
	match kind:
		Kind.DEFINING_STRIKE:
			return "Lore/Insight check applies a targeted effect"
		Kind.GUARD:
			return "Reduces the next hit"
		Kind.STABILIZE:
			return _pull_text()
		Kind.RESOLUTION:
			return "Ends the encounter"
		Kind.PASS:
			if verb == Verb.SPEECH:
				return "Opens combat dialogue"
	return balance_effect_summary()


## How far the command reaches, in steps of the grid: "melee", "reach 4 cells" (on hexes
## "reach 8 hexes"), "line of sight", or ""
## for a command with no target on the field (Guard, a class spend on the user).
func reach_text() -> String:
	var reach := int(effect_payload.get("range", 0))
	if targets_cells():
		return "reach %s" % GridMetric.steps_text(GridMetric.reach(reach)) if reach > 0 else ""
	if target_profile == &"self" or kind == Kind.GUARD or kind == Kind.STABILIZE:
		return ""
	if reach > 0:
		return "reach %s" % GridMetric.steps_text(GridMetric.reach(reach))
	if target_profile == &"melee" and target_side == "enemy":
		return "melee"
	if target_profile == &"ranged":
		return "line of sight"
	return ""


## Hex slice H3: the reach ring the field draws around the acting unit, in grid steps. A numeric
## range converts through GridMetric; melee is the touching ring; line of sight and self-targeted
## commands draw none (0).
func reach_steps() -> int:
	if target_profile == &"self" or kind == Kind.GUARD or kind == Kind.STABILIZE:
		return 0
	var reach := int(effect_payload.get("range", 0))
	if reach > 0:
		return GridMetric.reach(reach)
	if not targets_cells() and target_profile == &"melee" and target_side == "enemy":
		return 1
	return 0


## Cell-targeted working: the player declares grid cells (`options.cells`), not a creature.
func targets_cells() -> bool:
	return target_profile == &"cells"


func targets_any_side() -> bool:
	return target_side == "any" and not targets_cells() and class_resource_action.is_empty()


func balance_effect_summary() -> String:
	if balance_shift > 0:
		return "+%d Order" % balance_shift
	if balance_shift < 0:
		return "%d Chaos" % balance_shift
	return _pull_text()


func _pull_text() -> String:
	return "Pulls Balance %d toward Equilibrium" % center_pull if center_pull > 0 else ""


func requires_enemy_target() -> bool:
	if targets_cells() or targets_any_side():
		return false
	if class_resource_action.is_empty() and target_side == "ally":
		return false
	if not ancestry_signature.is_empty():
		return target_side == "enemy" and target_profile != &"self"
	return kind in [Kind.ATTACK, Kind.DEFINING_STRIKE, Kind.CAST] or (
		not class_resource_action.is_empty() and class_resource_target == "enemy"
	)


func requires_ally_target() -> bool:
	if not class_resource_action.is_empty():
		return class_resource_target == "ally"
	return target_side == "ally" and not targets_cells()
