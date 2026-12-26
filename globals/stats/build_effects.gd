class_name BuildEffects
extends RefCounted
## What a character's traits and general perks do, in numbers (docs/design/character-build-
## 2026-12-21.md §2 and §5). One read per seam: each function answers the question the seam's
## own code asks (a skill's chance, a weapon hit's damage, an aimed shot's penalty, a price), so
## no trait or perk writes a value anywhere itself. Pure and autoload-free: callers pass the
## member (or the party) they already hold. Every number here is PROVISIONAL.

const T := preload("res://globals/chargen/character_traits.gd")
const G := preload("res://globals/stats/general_perks.gd")

## Percentage points on a skill's effective chance, applied before the 95% cap (§2).
const TRAIT_SKILL_POINTS: Dictionary = {
	T.QUIET_EARS: {"sway": -15.0, "bellow": -15.0},
	T.OATH_KEPT: {"falsetto": -20.0},
	T.GRAVE_PATIENT: {"tread": 15.0},
	T.HARD_NAME: {"bellow": 15.0, "sway": -15.0},
	T.LIGHT_FINGERS: {"slip": 15.0},
}
const COMPANY_BRAT_DAMAGE := 1
const HEAVY_HAND_DAMAGE := 2
const HEAVY_HAND_AIM_PENALTY := 10
const STEADY_AIM_AIM_RELIEF := 5
const BONEBREAKER_INJURY_POINTS := 15
const LEAN_YEARS_CHARGE_SPEED := 1
const LEAN_YEARS_MAX_HP := -6
const DEEP_BREATH_MAX := 3
const DEEP_BREATH_FIZZLE := 5.0
const OATH_KEPT_KARMA_SCALE := 1.5
const THIN_SOULED_BREATH_RELIEF := 1
const GRAVE_PATIENT_OPENING_CHARGE := -20
## Barter: a share of the price. Company Brat pays 10% more and is paid 10% less; Haggler the
## reverse. Both together cancel.
const BARTER_STEP := 0.10
const LIGHT_FINGERS_REPUTATION_SCALE := 2.0
const ROADWISE_JOURNEY_POINTS := 20.0
const SCAVENGERS_EYE_EXTRA_ROLLS := 1
const QUIET_STEP_NOTICE_SCALE := 0.75
## Silver Tongue retries only this skill.
const SILVER_TONGUE_SKILL := "sway"
const IMPOSITION_MUTED := "muted"
const IMPOSITION_WEIGHTED := "weighted"


static func has_trait(member: PartyMember, trait_id: String) -> bool:
	return member != null and member.traits.has(trait_id)


static func has_perk(member: PartyMember, perk_id: String) -> bool:
	return member != null and member.perk_ids.has(perk_id)


static func member_of(actor: BattleActor) -> PartyMember:
	return actor.source_member if actor != null else null


# --- skills ---------------------------------------------------------------------------------

## The traits' points on `skill_id` (lower-case schema id). 0 for a member with none.
static func skill_points(member: PartyMember, skill_id: String) -> float:
	if member == null or member.traits.is_empty():
		return 0.0
	var total := 0.0
	for trait_id: String in member.traits:
		total += float((TRAIT_SKILL_POINTS.get(trait_id, {}) as Dictionary).get(skill_id, 0.0))
	return total


# --- derived pools --------------------------------------------------------------------------

## Lean Years and Deep Breath move the two pools DramgidDerived sets at creation. Called right
## after `DramgidDerived.recompute()`, the only place either pool is derived.
static func apply_derived(member: PartyMember) -> void:
	if member == null:
		return
	if has_trait(member, T.LEAN_YEARS):
		member.max_hp = maxi(1, member.max_hp + LEAN_YEARS_MAX_HP)
	if has_trait(member, T.DEEP_BREATH):
		member.breath_max += DEEP_BREATH_MAX
	member.hp = clampi(member.hp, 0, member.max_hp)
	member.breath = clampi(member.breath, 0, member.breath_max)


# --- combat ---------------------------------------------------------------------------------

## Flat damage on a WEAPON hit (a plain attack or a weapon verb, never a spell). Company Brat
## needs another party member beside the same target.
static func weapon_damage_bonus(member: PartyMember, ally_beside_target: bool) -> int:
	var bonus := 0
	if has_trait(member, T.HEAVY_HAND):
		bonus += HEAVY_HAND_DAMAGE
	if ally_beside_target and has_trait(member, T.COMPANY_BRAT):
		bonus += COMPANY_BRAT_DAMAGE
	return bonus


## Extra accuracy penalty on an aimed attack, in percentage points: positive is a larger
## penalty. Heavy Hand adds 10, Steady Aim takes 5 off.
static func aim_penalty_delta(member: PartyMember) -> int:
	var delta := 0
	if has_trait(member, T.HEAVY_HAND):
		delta += HEAVY_HAND_AIM_PENALTY
	if has_perk(member, G.STEADY_AIM):
		delta -= STEADY_AIM_AIM_RELIEF
	return delta


## Points added to an aimed hit's injury chance (Bonebreaker).
static func injury_chance_points(member: PartyMember) -> int:
	return BONEBREAKER_INJURY_POINTS if has_perk(member, G.BONEBREAKER) else 0


static func charge_speed_delta(member: PartyMember) -> int:
	return LEAN_YEARS_CHARGE_SPEED if has_trait(member, T.LEAN_YEARS) else 0


## Charge a member starts a fight with, on the 100-CT scale; negative acts later.
static func opening_charge(member: PartyMember) -> int:
	return GRAVE_PATIENT_OPENING_CHARGE if has_trait(member, T.GRAVE_PATIENT) else 0


static func fizzle_points(member: PartyMember) -> float:
	return DEEP_BREATH_FIZZLE if has_trait(member, T.DEEP_BREATH) else 0.0


## A spell's Breath cost for this caster: Thin-Souled pays 1 less, never below 1. A free
## working stays free.
static func spell_breath_cost(member: PartyMember, base_cost: int) -> int:
	if base_cost <= 1 or not has_trait(member, T.THIN_SOULED):
		return base_cost
	return maxi(1, base_cost - THIN_SOULED_BREATH_RELIEF)


## Quiet Ears: Muted never lands. (Grim Resolve's once-per-fight refusal is the controller's,
## because it needs the fight's memory.)
static func immune_to_imposition(member: PartyMember, imposition_id: String) -> bool:
	return imposition_id == IMPOSITION_MUTED and has_trait(member, T.QUIET_EARS)


static func grim_resolve_covers(member: PartyMember, imposition_id: String) -> bool:
	return has_perk(member, G.GRIM_RESOLVE) \
		and imposition_id in [IMPOSITION_MUTED, IMPOSITION_WEIGHTED]


static func hard_to_kill(member: PartyMember) -> bool:
	return has_perk(member, G.HARD_TO_KILL)


# --- ledgers --------------------------------------------------------------------------------

## A Karma delta as the protagonist's traits count it: Oath-Kept makes a GOOD (positive) gain
## count ×1.5; a fall is untouched.
static func karma_delta(member: PartyMember, delta: float) -> float:
	if delta > 0.0 and has_trait(member, T.OATH_KEPT):
		return delta * OATH_KEPT_KARMA_SCALE
	return delta


## Soul from an act of Agreement: Thin-Souled keeps half, rounded down. Losses are untouched.
static func agreement_soul(member: PartyMember, amount: float) -> float:
	if amount > 0.0 and has_trait(member, T.THIN_SOULED):
		return floorf(amount / 2.0)
	return amount


## Multiplier on a caught Slip attempt's Reputation cost (Light Fingers doubles it).
static func caught_slip_reputation_scale(member: PartyMember) -> float:
	return LIGHT_FINGERS_REPUTATION_SCALE if has_trait(member, T.LIGHT_FINGERS) else 1.0


## Barter steps for the trader: +1 per 10% in the party's favour (Haggler), −1 per 10% against
## (Company Brat). `buy_scale` multiplies what the party pays; `sell_scale` what it is paid.
static func barter_scales(member: PartyMember) -> Dictionary:
	var steps := 0
	if has_perk(member, G.HAGGLER):
		steps += 1
	if has_trait(member, T.COMPANY_BRAT):
		steps -= 1
	return {
		"buy_scale": 1.0 - BARTER_STEP * steps,
		"sell_scale": 1.0 + BARTER_STEP * steps,
	}


# --- party-wide perks -----------------------------------------------------------------------

static func roadwise_points(party: Array) -> float:
	return ROADWISE_JOURNEY_POINTS if G.party_holds(party, G.ROADWISE) else 0.0


static func extra_loot_rolls(party: Array) -> int:
	return SCAVENGERS_EYE_EXTRA_ROLLS if G.party_holds(party, G.SCAVENGERS_EYE) else 0


## Scavenger's Eye on a two-row spoils table: each extra roll draws one row from the same stream
## after the base roll (so the base never changes) and adds one of it, stacking on a row the
## base already gave.
static func add_extra_spoils(
	rng: RandomNumberGenerator, item_ids: Array, extra_rolls: int, spoils: Array[Dictionary]
) -> void:
	if item_ids.is_empty():
		return
	for _roll in maxi(extra_rolls, 0):
		var item_id := String(item_ids[rng.randi_range(0, item_ids.size() - 1)])
		var stacked := false
		for row: Dictionary in spoils:
			if str(row.get("item_id", "")) == item_id:
				row["quantity"] = int(row.get("quantity", 1)) + 1
				stacked = true
				break
		if not stacked:
			spoils.append({"item_id": item_id, "quantity": 1})


## Quiet Step: wandering enemies notice the party from 25% closer, so their alert radius is
## three quarters while anyone in the party holds it.
static func notice_radius_scale(party: Array) -> float:
	return QUIET_STEP_NOTICE_SCALE if G.party_holds(party, G.QUIET_STEP) else 1.0
