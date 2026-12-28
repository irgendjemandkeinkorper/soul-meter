class_name FlagQuest
extends Quest
## Ordered story quest whose progress is derived from durable GameState flags.

@export var required_flags: PackedStringArray = []
@export var objectives: PackedStringArray = []
@export var quest_giver: String = ""
@export var quest_location: String = ""
## Optional structured pointer alongside quest_location's free text, for future
## HUD/compass work (e.g. pointing at the TravelExit that leads there). Empty
## scene path means "not populated yet" — callers must treat that as no data.
@export var destination_scene: String = ""
@export var destination_position: Vector2 = Vector2.ZERO
## FR-504a §3.1: completing this quest advances the world clock one phase.
## The RESOURCE declares the advance; no call site decides it ad hoc.
@export var advances_clock := false

## #732 (docs/design/world-travel-2026-12-21.md §3.2): whole days this quest waits once taken up.
## 0 means it waits forever, the default. After them it LAPSES: `QuestRegistry` applies the worse
## outcome below once, and the quest goes on (or closes, with `lapsed_closes`). It never fails the
## chapter; the story quests cannot lapse. No shipped quest declares one until the owner confirms it.
@export var soft_deadline_days := 0
## The journal's line while the quest waits: that something will not wait, never how long.
@export_multiline var soft_deadline_line := ""
@export var lapsed_closes := false
## GameState flag the lapse sets, for dialogue and the world to read.
@export var lapsed_flag := ""
## The journal's line once it has lapsed.
@export_multiline var lapsed_line := ""
@export var lapsed_faction_id := ""
@export var lapsed_reputation_delta := 0.0
@export var lapsed_cause := ""
## DRAFT, owner item 92.
const DEFAULT_WAITING_LINE := "Someone is waiting on this. They will not wait long."

var current_stage := 0
## World day the quest was taken up; -1 when unknown (not taken up, or an older save).
var taken_up_day := -1
var lapsed := false


func update(_args: Dictionary = {}) -> void:
	current_stage = 0
	for flag in required_flags:
		if not GameState.get_flag(flag):
			break
		current_stage += 1
	objective_completed = current_stage >= required_flags.size()
	super.update(_args)


func current_objective() -> String:
	if objectives.is_empty():
		return quest_objective
	return objectives[mini(current_stage, objectives.size() - 1)]


func closed_by_lapse() -> bool:
	return lapsed and lapsed_closes


## What the journal says about the wait, or "" when the quest has no deadline.
func waiting_line() -> String:
	if soft_deadline_days <= 0:
		return ""
	if lapsed:
		return lapsed_line
	return soft_deadline_line if not soft_deadline_line.is_empty() else DEFAULT_WAITING_LINE


## Saves carry progress only; authored fields stay the resource's. Only a quest with a deadline
## writes its day, so every other quest's row keeps the shape older builds wrote.
func serialize() -> Dictionary:
	var data := {"objective_completed": objective_completed, "current_stage": current_stage}
	if soft_deadline_days > 0:
		data["taken_up_day"] = taken_up_day
		data["lapsed"] = lapsed
	return data


func deserialize(data: Dictionary) -> void:
	objective_completed = bool(data.get("objective_completed", false))
	current_stage = clampi(int(data.get("current_stage", 0)), 0, required_flags.size())
	taken_up_day = maxi(int(data.get("taken_up_day", -1)), -1)
	lapsed = bool(data.get("lapsed", false))
