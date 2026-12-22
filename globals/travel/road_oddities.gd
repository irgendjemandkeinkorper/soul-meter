class_name RoadOddities
extends RefCounted
## The four road oddities (#732, docs/design/world-travel-2026-12-21.md §3.4). Each is an event
## entry of the encounter catalog that can take a journey's schedule slot, at most once per
## playthrough. One GameState flag per oddity holds SEEN from the moment it is shown, then the
## choice made, so both ride the save.
##
## Every line is DRAFT for owner review (owner item 92). A scene never says what the oddity is.
## Lore check 2026-12-22: the ford voice stays clear of the names the chasm at Dom calls and of
## the late answers the Menders hear at Kesselford; the column stays clear of Dom's cleaned armor
## and never says which way it faces; the post's notches are not the notch on Pazzah's icon.

const DRIVERLESS_CART := &"oddity-driverless-cart"
const TALLY_POST := &"oddity-tally-post"
const FORD_VOICE := &"oddity-ford-voice"
const KNEELING_COLUMN := &"oddity-kneeling-column"

## PROVISIONAL (owner spec §3.4): one slot draw in ten is an oddity while one is left to see.
const SLOT_CHANCE := 0.1
const PLACE_STREAM_OFFSET := 13_000_027
const CHECK_STREAM_OFFSET := 17_000_023

const FLAG_PREFIX := "road_oddity:"
const SEEN := "seen"

## `routes` empty means any road. A choice with a `skill` is a check: `result` when it passes,
## `failed` when it does not. `{name}` is the leader's name. Item counts are PROVISIONAL.
const _DEFINITIONS: Dictionary = {
	DRIVERLESS_CART: {
		"kind": "event",
		"display_name": "The Driverless Cart",
		"routes": [],
		"text": "An ox cart stands square in the road. The oxen are still in harness, still warm. The load is roped and untouched. You call out. Nothing calls back.",
		"choices": [
			{
				"id": "take", "text": "TAKE THE CARGO",
				"result": "You cut the ropes and take what you can carry. The oxen watch you do it.",
				"items": {
					ItemIds.CONSUMABLES_ROAD_CRUSTS: 2,
					ItemIds.CONSUMABLES_CLOTH_BANDAGE: 1,
					ItemIds.MATERIALS_LAMP_OIL: 1,
				},
			},
			{
				"id": "leave", "text": "LEAVE IT",
				"result": "You go around. A long way on, you can still hear the harness creak.",
			},
		],
	},
	TALLY_POST: {
		"kind": "event",
		"display_name": "The Tally Post",
		"routes": [],
		"text": "A post at the roadside, notched from the ground to the height of your chest. The low cuts are grey with weather. The top one is still wet. The road is empty both ways.",
		"choices": [
			{
				"id": "notch", "text": "ADD A NOTCH",
				"result": "You cut one above the last. It looks like all the others.",
			},
			{
				"id": "cut", "text": "CUT IT DOWN",
				"result": "It takes a while. No one comes to stop you.",
			},
			{
				"id": "walk", "text": "WALK ON",
				"result": "You leave it standing. No one in the party says a number.",
			},
		],
	},
	FORD_VOICE: {
		"kind": "event",
		"display_name": "The Ford Voice",
		"routes": [&"dom-kesselford", &"long_verge-kesselford", &"kesselford-ashlaren"],
		"text": "The water at the crossing is low and loud. Under it, someone says {name}. They say it correctly.",
		"choices": [
			{
				"id": "answer", "text": "ANSWER (SOUNDING)", "skill": "sounding",
				"result": "You say your own name back. The water goes still from bank to bank until the last of you is over. Then it runs again.",
				"failed": "You open your mouth and the cold goes down it. You come up on the far bank with no breath left in you.",
				"failed_empties_breath": true,
			},
			{
				"id": "walk", "text": "WALK ON",
				"result": "You cross without a word. It says your name once more, behind you.",
			},
		],
	},
	KNEELING_COLUMN: {
		"kind": "event",
		"display_name": "The Kneeling Column",
		"routes": [&"dom-dorthkor_road", &"dorthkor_road-hollowmere", &"dom-wound_lip"],
		"text": "A file of empty armor kneels in the ditch, every helm turned the same way. There are no tracks. One breastplate has a name scratched on the inside.",
		"choices": [
			{
				"id": "read", "text": "READ THE NAME (RECALL)", "skill": "recall",
				"result": "You work the letters out and say them once, aloud. Nothing in the ditch moves. You walk on faster than you came.",
				"failed": "It is a name. That is all you could swear to. You put the plate back the way it was.",
			},
			{
				"id": "leave", "text": "LEAVE THEM",
				"result": "You leave them kneeling. No one in the party looks back.",
			},
		],
	},
}


## The event entry for `id`, or {} when it is not an oddity.
static func definition(id: StringName) -> Dictionary:
	return (_DEFINITIONS.get(id, {}) as Dictionary).duplicate(true)


## Turns slots of a built schedule into oddities, never the same one twice. It draws from its own
## stream, so the leg's slots, steps and fights stay what the seed made them. A route with no id
## is not a road on the map and gets none.
static func place(schedule: Array[Dictionary], route: Dictionary, seed: int) -> void:
	var route_id := StringName(route.get("id", &""))
	if route_id.is_empty():
		return
	var left: Array[StringName] = []
	for id: StringName in _DEFINITIONS:
		var roads: Array = _DEFINITIONS[id]["routes"]
		if not seen(id) and (roads.is_empty() or roads.has(route_id)):
			left.append(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + PLACE_STREAM_OFFSET
	for slot: Dictionary in schedule:
		if left.is_empty():
			return
		if rng.randf() < SLOT_CHANCE:
			slot["encounter_id"] = left.pop_at(rng.randi_range(0, left.size() - 1))


static func seen(id: StringName) -> bool:
	return GameState.flags.has(_flag(id))


static func mark_seen(id: StringName) -> void:
	if not seen(id):
		GameState.set_flag(_flag(id), SEEN)


## The saved choice: its id, with ":failed" after a failed check. "" until one is made.
static func choice_made(id: StringName) -> String:
	var made := str(GameState.get_flag(_flag(id), ""))
	return "" if made == SEEN else made


## Applies `choice_id` and saves it. Returns {} for a choice the oddity does not offer, else
## {text, passed, items}: `items` holds the ids that fitted in the bag. `check_seed` fixes the
## check's dice, so a reload never rerolls them.
static func choose(id: StringName, choice_id: StringName, check_seed: int) -> Dictionary:
	for choice: Dictionary in definition(id).get("choices", []):
		if StringName(choice["id"]) != choice_id:
			continue
		var leader := GameState.protagonist()
		var passed := true
		if choice.has("skill"):
			var rng := RandomNumberGenerator.new()
			rng.seed = check_seed + CHECK_STREAM_OFFSET
			var dice: Array[int] = [rng.randi_range(1, 100), rng.randi_range(1, 100)]
			passed = bool(SkillCheck.resolve(choice["skill"], leader, 0.0, _flag(id), dice)["success"])
		if not passed and bool(choice.get("failed_empties_breath", false)) and leader != null:
			leader.breath = 0
			GameState.party_changed.emit()
		var gained: Array[String] = []
		var items: Dictionary = choice.get("items", {})
		for item_id: String in items:
			for _copy: int in int(items[item_id]):
				if GameState.inventory.create_and_add_item(item_id) != null:
					gained.append(item_id)
		GameState.set_flag(_flag(id), String(choice_id) + ("" if passed else ":failed"))
		return {
			"text": str(choice["result"] if passed else choice["failed"]),
			"passed": passed,
			"items": gained,
		}
	return {}


static func _flag(id: StringName) -> String:
	return FLAG_PREFIX + String(id)
