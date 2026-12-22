class_name RoadRest
extends RefCounted
## Pure rules for resting on a road leg (#732, docs/design/world-travel-2026-12-21.md §3.3).
## `GameFlow.rest_on_road()` applies them.
##
## The clock has four phases a day, not hours. The night phase is the party's eight hours, so
## "8 hours" passes ONE phase from any time of day, and "until dawn" passes phases until the next
## morning: one from night, two from evening, three from afternoon, four from morning.

const EIGHT_HOURS := &"eight_hours"
const UNTIL_DAWN := &"until_dawn"

## PROVISIONAL (owner spec §3.3): a rest is found at half the leg's encounter chance.
const AMBUSH_CHANCE_FACTOR := 0.5
## PROVISIONAL: a standing foe this close to the leader is in sight. Twice the usual alert radius.
const HOSTILE_SIGHT_RADIUS := 640.0
## A rest's roll has its own stream, clear of the slip-past stream (seed + slot index), and the
## count of rests taken moves it, so a reload repeats the roll and the next rest does not.
const REST_STREAM_OFFSET := 11_000_027


## Clock phases `option` passes from `phase`; 0 for an unknown option.
static func phases_for(option: StringName, phase: StringName) -> int:
	match option:
		EIGHT_HOURS:
			return 1
		UNTIL_DAWN:
			return WorldClock.PHASES.size() - maxi(WorldClock.PHASES.find(phase), 0)
	return 0


## Percent chance that a rest on `route` is found, before Wayfinding. The leg's encounter chance
## is the share of its min..max range that offers anything at all.
static func ambush_chance(route: Dictionary) -> float:
	var minimum := maxi(int(route.get("min_encounters", 0)), 0)
	var maximum := maxi(int(route.get("max_encounters", minimum)), minimum)
	if maximum == 0:
		return 0.0
	var leg_chance := float(maximum - maxi(minimum, 1) + 1) / float(maximum - minimum + 1)
	return 100.0 * leg_chance * AMBUSH_CHANCE_FACTOR


## Who finds the camp on this rest, or &"" when no one does.
static func ambush_encounter(route: Dictionary, plan_seed: int, rests_taken: int) -> StringName:
	var rng := RandomNumberGenerator.new()
	rng.seed = plan_seed + REST_STREAM_OFFSET + rests_taken
	if rng.randf_range(0.0, 100.0) >= ambush_chance(route):
		return &""
	return EncounterDirector.roll_encounter(route, rng)


## True when a foe that could still fight stands within sight of the leader on `field`.
static func hostile_in_sight(field: FieldMap) -> bool:
	var leader := field.player()
	if leader == null:
		return false
	for hostile: Hostile in field.hostiles():
		if hostile.left_field or not hostile.is_unlocked():
			continue
		if hostile.state in [Hostile.State.DOWNED, Hostile.State.SURRENDERED]:
			continue
		if hostile.global_position.distance_to(leader.global_position) <= HOSTILE_SIGHT_RADIUS:
			return true
	return false
