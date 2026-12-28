class_name CombatRules
extends Resource
## TUNABLE Phase 2 starting values. Keeping AP derivation and positional
## modifiers in authored data lets playtesting move numbers without resolver edits.

@export var base_action_points: int = 4
@export var action_point_attribute: StringName = &"alacrity"
@export var attribute_points_per_ap: int = 2
@export var minimum_action_points: int = 2
@export var maximum_action_points: int = 8
@export var context_resolution_ap_cost: int = 2
@export var cover_defense_bonus: int = 2
@export var flank_power_bonus: int = 2

## FR-105a seam (architecture doc §1.5). Selects which BattlefieldModel
## `create_default()` builds. False keeps the zone model live; grid support
## (#137) flips this once Gate T passes. The flag is the only activation path —
## `create_default()` must not hardcode a concrete model path.
@export var use_grid_battlefield: bool = false

# ---- FR-102a charge time (amendment §2.1: CT values are balance data, never controller
# literals). Charge time is the only scheduler since #604. The AP block above is no longer a
# turn economy: `ap_cost` still prices actions through `charge_cost_for()`, and the pool
# derivation is read only by a Defining Strike clamp that never fires while pools are 0. ----

## Charge gained per tick: `5 + Reason` (DRAMGID §3.9 F3b; owner 2026-10-10 chose this curve
## from docs/dramgid-numbers.md §7 over `6 + Reason/2`, which gave only two distinct speeds
## across the party's 2..5 range). Reason 2/3/4/5 -> 7/8/9/10.
@export var base_charge_speed: int = 5
@export var charge_speed_attribute: StringName = &"reason"
@export var attribute_points_per_speed: int = 1
@export var minimum_charge_speed: int = 1
@export var maximum_charge_speed: int = 30

## Default CT costs. An action with `ct_cost < 0` has not been authored yet and falls back to
## `ap_cost * ct_per_ap` — a migration shim, not a permanent conversion. Author real values.
@export var ct_per_ap: int = 15
@export var move_ct_cost: int = 20
@export var minimum_action_ct_cost: int = 30
@export var maximum_action_ct_cost: int = 60
## Fraction of spent CT returned when a committed action is cancelled or a wait is refunded.
@export_range(0.0, 1.0) var cancel_refund_ratio: float = 1.0

## PROVISIONAL (same-map combat D5) — how far behind ready a combatant admitted mid-session
## starts, on the 100-CT scale (`TurnScheduler.READY_AT`). It exists so a mob that joins a
## running fight cannot act before the party's next turn. Keep it below READY_AT: at or above
## it the newcomer would be seated ALREADY ready, which reads to the controller as a
## continuation of the previous turn. DeepSeek sweeps the number in F2.
@export var admission_delay: int = 40

## #605 (Roadmap P3.3), owner rulings 2026-12-15 — all PROVISIONAL. The enemy intents each
## archetype may plan beyond strike (`EnemyIntentPlanner`): "hold", "flank", "guard-ally", "call",
## "flee". Every enemy also strikes, and advances when its target is out of reach.
@export var enemy_intent_sets: Dictionary = {}
## Below this fraction of maximum HP, an archetype with "flee" breaks. #612 (owner 2026-12-21):
## it surrenders where it stands (`EnemyIntentPlanner.SURRENDER`); only a thief carrying stolen
## loot still runs. Only living, thinking foes carry "flee" (for now the Rift-Scavenger alone):
## beasts, hounds and the dead, the Mustered Bloodbellow included, never yield.
@export_range(0.0, 1.0) var enemy_flee_hp_fraction: float = 0.25
## A call alerts every idle hostile within this many times the caller's chain radius.
@export var enemy_call_radius_scale: float = 2.0
## Guard-ally looks for a threatened friend within this many cells of itself...
@export var enemy_guard_ally_radius: int = 6
## ...where "threatened" means a party member stands within this many cells of the friend.
@export var enemy_threat_distance: int = 2
## The threat score's "isolated": no other living party member within this many cells.
@export var enemy_isolation_distance: int = 2

## #606 (Roadmap P3.4), owner rulings 2026-12-21 — all PROVISIONAL. Each archetype's one special
## move: archetype id -> the enemy-only action id it uses instead of the plain strike when the
## move's own conditions hold (`EnemyIntentPlanner.ability_of`). The action's
## `effect_payload.enemy_move` names the handler (`hamstring_lunge`, `snatch`, `hold_the_line`,
## `war_bellow`, `grave_grip`, `gore_charge`); an archetype with
## no row only strikes. (Not `effect_id`: an aimed attack must have none, `CalledShot.query`.)
@export var enemy_abilities: Dictionary = {}
## Hamstring lunge: the farthest a lunging enemy stands from its target and still leaps to an
## open step beside it and bites, in one order (steps of the grid in play: hexes, or squares).
@export var enemy_lunge_reach: int = 2
## Snatch and run: an enemy holding a stolen item that starts its turn at least this many steps
## from every living party member leaves the fight with it.
@export var enemy_escape_distance: int = 8
## #606 part 2, owner rulings 2026-12-21 — all PROVISIONAL. Steps are steps of the grid in play
## (hexes, or squares), as the lunge's reach.
## War Bellow: how far the roar carries from the Bloodbellow...
@export var enemy_bellow_reach: int = 3
## ...how much sooner each fellow it reaches takes its next turn (charge time; Double-Tap's 30)...
@export var enemy_bellow_ct: int = 30
## ...and how many fellows, not already roused since their last turn, must be in reach before it
## spends its once-a-fight roar.
@export var enemy_bellow_min_fellows: int = 2
## Grave Grip: a landed grip pushes the target's next turn this much later (charge time)...
@export var enemy_grip_delay_ct: int = 20
## ...and while the target is Weighted (through its own next turn), its walks cost this much more.
@export var enemy_grip_move_percent: int = 100
## Gore Charge: the farthest a boar stands from its target on a clear straight line and still
## charges in and gores, in one order (it needs at least two steps of run-up)...
@export var enemy_gore_reach: int = 4
## ...and how many steps a landed gore throws the target back along the line.
@export var enemy_gore_knockback: int = 2
## #612 (owner 2026-12-21), PROVISIONAL: the Soul that sparing a surrendered enemy returns, an act
## of Agreement (`CombatController.resolve_surrender`). Finishing it returns none.
@export var surrender_spare_soul: float = 2.0


func action_points_for(actor: BattleActor) -> int:
	var divisor := maxi(1, attribute_points_per_ap)
	var derived := base_action_points + actor.attribute_value(action_point_attribute) / divisor
	return clampi(
		actor.effective_max_action_points(derived), minimum_action_points, maximum_action_points
	)


## Charge gained per tick. Deterministic — no RNG anywhere in the CT path, which is what makes
## replay and the forecast the same code path.
func charge_speed_for(actor: BattleActor) -> int:
	var speed := charge_speed_at(actor.attribute_value(charge_speed_attribute))
	# Lean Years (owner 2026-12-21, character-build §2): a party member's trait, inside the clamp.
	var delta := BuildEffects.charge_speed_delta(BuildEffects.member_of(actor))
	if delta == 0:
		return speed
	return clampi(speed + delta, maximum_of(minimum_charge_speed, 1), maximum_charge_speed)


## Charge gained per tick at `value` of `charge_speed_attribute` — chargen and the sheet read the
## number through here, so the readout and a fight cannot disagree.
func charge_speed_at(value: int) -> int:
	var divisor := maxi(1, attribute_points_per_speed)
	var derived := base_charge_speed + value / divisor
	return clampi(derived, maximum_of(minimum_charge_speed, 1), maximum_charge_speed)


## CT cost of an action. Movement is priced separately from action verbs, per FR-102a.
func charge_cost_for(action: CombatAction) -> int:
	if action == null:
		return minimum_action_ct_cost
	if action.ct_cost >= 0:
		return action.ct_cost
	if action.verb == CombatAction.Verb.MOVE:
		return move_ct_cost
	var converted := action.ap_cost * maxi(1, ct_per_ap)
	return clampi(converted, minimum_action_ct_cost, maximum_action_ct_cost)


const DEFAULT_RULES_PATH := "res://data/combat/combat_rules.tres"
static var _default_rules: CombatRules = null


## The shipped ruleset, loaded once, for prices shown outside a fight (chargen, summaries).
static func default_rules() -> CombatRules:
	if _default_rules == null:
		_default_rules = load(DEFAULT_RULES_PATH) as CombatRules
	return _default_rules


## #668: an action's cost outside a fight, as charge time prices it ("30 CT"). Every Chapter One
## fight runs charge time since #655.
static func default_ct_text(action: CombatAction) -> String:
	var rules := default_rules()
	return "%d CT" % (rules.charge_cost_for(action) if rules != null else 0)


static func maximum_of(value: int, floor_value: int) -> int:
	return maxi(value, floor_value)
