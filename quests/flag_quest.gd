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
var current_stage := 0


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


## Saves carry progress only; authored fields stay the resource's (as DomSideQuest does).
func serialize() -> Dictionary:
	return {"objective_completed": objective_completed, "current_stage": current_stage}


func deserialize(data: Dictionary) -> void:
	objective_completed = bool(data.get("objective_completed", false))
	current_stage = clampi(int(data.get("current_stage", 0)), 0, required_flags.size())
