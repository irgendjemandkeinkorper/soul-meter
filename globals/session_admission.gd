class_name SessionAdmission
extends RefCounted
## #610: what presentation is told when a hostile joins a fight that is already running. Every
## field is a copy, so a listener cannot reach battle state through it.

## How many projected turns `turns_before` looks through. A longer look at a crowded fight costs
## more than anyone reading it needs (#282).
const ORDER_DEPTH := 16

var combat_id: StringName
var archetype_id: StringName
var display_name: String
## The newcomer's charge where charge time seated it.
var charge: int
## Turns that come before its first one, or -1 when that is further off than ORDER_DEPTH.
var turns_before := -1


static func of(actor: BattleActor, scheduler: TurnScheduler) -> SessionAdmission:
	var admission := SessionAdmission.new()
	admission.combat_id = actor.combat_id
	admission.archetype_id = actor.archetype_id
	admission.display_name = actor.display_name
	admission.charge = scheduler.charge_of(actor)
	var order := scheduler.peek_order(ORDER_DEPTH)
	for index: int in order.size():
		if order[index].get("actor") == actor:
			admission.turns_before = index
			break
	return admission
