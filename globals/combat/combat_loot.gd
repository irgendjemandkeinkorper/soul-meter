class_name CombatLoot
extends RefCounted
## #606 (Roadmap P3.4), owner rulings 2026-12-21: what a Gnaal Rift-Scavenger's Snatch can take.
## One unit of the party's most valuable food, medicine or material: a carried, unworn item
## whose prototype sits under `consumables/` or `materials/` in the generated item tree, priced by
## the same `value`, then `base_price`, the inventory screen shows. Ties go to the lower id, so
## the pick is deterministic. Reads and writes go through GameState's own inventory API.

const STEALABLE_PREFIXES: Array[String] = ["consumables/", "materials/"]


static func stealable(prototype_id: String) -> bool:
	for prefix: String in STEALABLE_PREFIXES:
		if prototype_id.begins_with(prefix):
			return true
	return false


## `{item_id, name, value}` for the unit a snatch would take from `game_state`'s inventory, or
## `{}` when the party carries nothing stealable.
static func most_valuable(game_state: Node) -> Dictionary:
	if game_state == null:
		return {}
	var inventory := game_state.get("inventory") as Inventory
	if inventory == null:
		return {}
	var best := {}
	for item: InventoryItem in inventory.get_items():
		var prototype_id := item.get_prototype().get_prototype_id()
		if not stealable(prototype_id) or item.get_stack_size() <= 0:
			continue
		if game_state.has_method("equipment_owner") and game_state.call("equipment_owner", item) != null:
			continue
		var value := int(item.get_property("value", item.get_property("base_price", 0)))
		var best_value := int(best.get("value", -1))
		if best.is_empty() or value > best_value or (
			value == best_value and prototype_id < str(best["item_id"])
		):
			best = {
				"item_id": prototype_id,
				"name": ItemLocalization.text(prototype_id, "name", item.get_title()),
				"value": value,
			}
	return best


## Takes one unit of `item_id` out of the party's packs. False when none is left to take.
static func take(game_state: Node, item_id: String) -> bool:
	if game_state == null or item_id.is_empty() or not game_state.has_method("remove_items"):
		return false
	return bool(game_state.call("remove_items", item_id, 1))
