class_name EncounterCatalog
extends RefCounted
## Runtime adapter for Pandora-authored encounter data. The generator resolves
## combatant IDs into complete enemy rows, so battle code never depends on
## Pandora itself and exported builds only need the committed JSON artifact.

const DATA_PATH := "res://data/generated/encounters.json"
## #209: PROVISIONAL per-encounter authored weather (Wheel id → battle Weather).
## Wave R sweep evidence (2026-08-29): before/after reports were byte-identical
## (SHA-256 3f7d412f...e21b9a1; multiplier, TTK, wager deltas all 0). The current
## tools/combat_number_sweep.gd is a static facing/elevation/wheel-distance sweep and
## does not read EncounterCatalog, so it has no per-encounter rows to change.
## F0 D8 (#281 step 8): `_WEATHER_DEFAULTS` lived here and keyed weather to the
## ENCOUNTER, so the same boar carried its own weather wherever it was fought. It is
## now `LocationDefinition.weather_default` — the map has the weather. The three
## authored values moved with it, re-expressed on the axis D8 names: Loamroot Grove
## (wilds) = mozh, Dorthkor Road = tham, the Wound Lip = khash, Dom = calm.
## PROVISIONAL — first-pass encounter loot, pending a dedicated balance sweep.
## This authored registry keeps generated Pandora artifacts untouched.
const _SPOILS: Dictionary = {
	&"bog-wight": [ItemIds.MATERIALS_GRAVE_SALT, ItemIds.CONSUMABLES_BITTERLEAF_POULTICE],
	&"loam-boar": [ItemIds.MATERIALS_LOAMROOT_SPRIG, ItemIds.CONSUMABLES_LOAM_BREAD],
	&"dorthkor-vanguard": [ItemIds.MATERIALS_IRON_RIVETS, ItemIds.MATERIALS_BINDING_THREAD],
	&"dorthkor-muster": [ItemIds.MATERIALS_IRON_RIVETS, ItemIds.MATERIALS_BINDING_THREAD],
	&"jawbrace-empty-post": [ItemIds.MATERIALS_IRON_RIVETS, ItemIds.CONSUMABLES_LOAM_BREAD],
	&"phase2-demon": [ItemIds.MATERIALS_CINDER_INK_VIAL, ItemIds.MATERIALS_GRAVE_SALT],
	&"phase2-undead": [ItemIds.MATERIALS_GRAVE_SALT, ItemIds.MATERIALS_BINDING_THREAD],
	&"phase2-mixed-whipsaw": [ItemIds.MATERIALS_GRAVE_SALT, ItemIds.MATERIALS_IRON_RIVETS],
	&"phase2-speech-winnable": [ItemIds.CONSUMABLES_LOAM_BREAD, ItemIds.MATERIALS_BINDING_THREAD],
	&"phase2-stabilizer-showcase": [ItemIds.MATERIALS_LOAMROOT_SPRIG, ItemIds.MATERIALS_CINDER_INK_VIAL],
	&"trial-warden": [ItemIds.MATERIALS_IRON_RIVETS],
	&"trial-keeper": [ItemIds.MATERIALS_BINDING_THREAD],
}
const _SPOILS_STREAM_OFFSET := 7_000_019

static var _definitions: Dictionary = {}
static var _runtime_definitions: Dictionary = {}
## Debug-build encounters (the 5v5 class demo) sit beside the runtime set instead of replacing
## it, so opening the demo never unloads an authored campaign package's encounters.
static var _debug_definitions: Dictionary = {}


static func definition(encounter_id: StringName) -> Dictionary:
	_ensure_loaded()
	if _debug_definitions.has(String(encounter_id)):
		return (_debug_definitions[String(encounter_id)] as Dictionary).duplicate(true)
	var runtime_row: Variant = _runtime_definitions.get(String(encounter_id))
	if _runtime_definitions.has(String(encounter_id)) and runtime_row is Dictionary:
		return (runtime_row as Dictionary).duplicate(true)
	if not _definitions.has(String(encounter_id)):
		return RoadOddities.definition(encounter_id)
	var row: Variant = _definitions.get(String(encounter_id), {})
	return row.duplicate(true) if row is Dictionary else {}


## #732: an event entry (a road oddity) is a scene with choices. It has no enemies to fight.
static func is_event(encounter_id: StringName) -> bool:
	return str(definition(encounter_id).get("kind", "")) == "event"


## An encounter may locally override its containing location without changing
## the LocationDefinition authored for every other encounter in that scene.
static func agreement_integrity(encounter_id: StringName, fallback: float) -> float:
	var encounter := definition(encounter_id)
	var value: Variant = encounter.get("agreement_integrity", fallback)
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
		return clampf(fallback, 0.0, 100.0)
	return clampf(float(value), 0.0, 100.0)


static func register_runtime_encounters(definitions: Dictionary) -> bool:
	_ensure_loaded()
	var replacement: Dictionary = {}
	for encounter_value: Variant in definitions.keys():
		var encounter_id: String = str(encounter_value)
		var definition_value: Variant = definitions[encounter_value]
		if encounter_id.is_empty() or _definitions.has(encounter_id):
			return false
		if not definition_value is Dictionary:
			return false
		replacement[encounter_id] = (definition_value as Dictionary).duplicate(true)
	_runtime_definitions = replacement
	return true


static func clear_runtime_encounters() -> void:
	_runtime_definitions.clear()


## Debug builds only. Refuses an id the committed or runtime set already owns.
static func register_debug_encounter(encounter_id: StringName, definition_row: Dictionary) -> bool:
	_ensure_loaded()
	var key := String(encounter_id)
	if not OS.is_debug_build() or key.is_empty():
		return false
	if _definitions.has(key) or _runtime_definitions.has(key):
		return false
	_debug_definitions[key] = definition_row.duplicate(true)
	return true


static func clear_debug_encounter(encounter_id: StringName) -> void:
	_debug_definitions.erase(String(encounter_id))


static func has_committed(encounter_id: String) -> bool:
	_ensure_loaded()
	return _definitions.has(encounter_id)


static func committed_archetype(archetype_id: String) -> Dictionary:
	_ensure_loaded()
	for definition_value: Variant in _definitions.values():
		if not definition_value is Dictionary:
			continue
		var enemy_values: Variant = (definition_value as Dictionary).get("enemies", [])
		if not enemy_values is Array:
			continue
		for enemy_value: Variant in enemy_values:
			if enemy_value is Dictionary and str((enemy_value as Dictionary).get("id", "")) == archetype_id:
				return (enemy_value as Dictionary).duplicate(true)
	return {}


static func all_ids() -> Array[StringName]:
	_ensure_loaded()
	# Sort as String, never as StringName — StringName's `<` compares by internal pointer, so a
	# StringName sort is interning order rather than alphabetical.
	var names: Array[String] = []
	for encounter_value: Variant in _definitions.keys():
		names.append(str(encounter_value))
	for encounter_value: Variant in _runtime_definitions.keys():
		names.append(str(encounter_value))
	names.sort()
	var result: Array[StringName] = []
	for id_text: String in names:
		result.append(StringName(id_text))
	return result


## Builds ONE combatant from an archetype row id (same-map combat D4: a `Hostile` scene node
## owns its own unit, so the catalog can no longer only speak in whole encounters).
##
## `group_id` is the encounter the hostile belongs to. When it names a real encounter, that
## encounter's outcome fields (defeated_flag / win_* / loss_*) are applied, mirroring what
## `make_actors()` does for `actors[0]`: the ledger still reads them off one representative
## per group. Passing an empty `group_id` yields a combatant with no outcome fields, which is
## correct for scaffolding and for the second and later units of a group.
static func make_actor(unit_id: StringName, group_id: StringName = &"") -> BattleActor:
	var row := committed_archetype(String(unit_id))
	if row.is_empty():
		push_error("Unknown unit ID: %s" % unit_id)
		return null
	var actor := _actor_from_row(row)
	if group_id != &"":
		var encounter := definition(group_id)
		if encounter.is_empty():
			push_error("Unknown encounter ID: %s" % group_id)
		else:
			_apply_outcome(encounter, actor)
	return actor


static func _actor_from_row(row: Dictionary) -> BattleActor:
	if row.has("class_id"):
		# A class row (debug class demo only) is a whole legal character of that class, so the
		# enemy fights with that class's kit through KitAI (`source_member` is set).
		return BattleActor.from_party_member(ClassDemo.member(str(row["class_id"])), -1)
	var actor := BattleActor.new()
	actor.archetype_id = StringName(row.get("id", ""))
	actor.display_name = str(row.get("display_name", "Enemy"))
	actor.max_hp = int(row.get("max_hp", 10))
	actor.hp = actor.max_hp
	actor.attack = int(row.get("attack", 5))
	actor.defense = int(row.get("defense", 2))
	actor.balance_affinity = int(row.get("balance_affinity", 0))
	actor.balance_pressure = int(row.get("balance_pressure", 12))
	actor.element_id = StringName(row.get("element_id", ""))
	# A generated row carries the full DRAMGID block; an authored campaign package carries
	# only the flat `edge` key (`campaign_encounter_loader.gd`), so that is the fallback and
	# it lands on Alacrity, `edge`'s ratified rename. Reading the block by schema id rather
	# than by a literal list means a seventh attribute arrives here without a code change.
	# Called-shots task 11: authored anatomy (location -> exposure) rides the row verbatim.
	# A row without one (an authored campaign package) simply has no aimable locations.
	actor.anatomy = (row.get("anatomy", {}) as Dictionary).duplicate(true)
	var authored: Dictionary = row.get("attributes", {}) as Dictionary
	# Owner item 58, 2026-12-11: an all-zero block is a generated placeholder, not an authored
	# one (the Trial Warden and Keeper), so the row keeps its authored 18/4/1 and 22/5/2 instead
	# of the curve's 2 HP. It counts as unauthored until the owner gives the attribute rows.
	if authored.is_empty() or _all_zero(authored):
		actor.attributes[&"alacrity"] = int(row.get("edge", 0))
	else:
		for attribute_id: String in DramgidSchema.ATTRIBUTES:
			actor.attributes[StringName(attribute_id)] = int(authored.get(attribute_id, 0))
		# #412: an enemy with a DRAMGID block takes its combat numbers off the curve, set-pieces
		# included (owner, 2026-10-06). The authored max_hp/attack/defense columns only survive
		# for edge-only campaign packages, which carry no attributes to derive from.
		EnemyDerived.derive(actor)
	return actor


static func _all_zero(attributes: Dictionary) -> bool:
	for value: Variant in attributes.values():
		if int(value) != 0:
			return false
	return true


static func make_actors(encounter_id: StringName) -> Array[BattleActor]:
	var encounter := definition(encounter_id)
	var actors: Array[BattleActor] = []
	if encounter.is_empty():
		push_error("Unknown encounter ID: %s" % encounter_id)
		return actors

	var enemy_rows: Variant = encounter.get("enemies", [])
	if not enemy_rows is Array:
		push_error("Encounter '%s' has invalid enemy data." % encounter_id)
		return actors
	for row: Variant in enemy_rows:
		if not row is Dictionary:
			continue
		actors.append(_actor_from_row(row as Dictionary))

	if not actors.is_empty():
		_apply_outcome(encounter, actors[0])
	return actors


static func defeated_flag(encounter_id: StringName) -> String:
	return str(definition(encounter_id).get("defeated_flag", ""))


static func context_actions(encounter_id: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var rows: Variant = definition(encounter_id).get("context_actions", [])
	if rows is Array:
		for row in rows:
			if row is Dictionary:
				result.append(row.duplicate(true))
	return result


static func outcome(encounter_id: StringName, outcome_id: StringName) -> Dictionary:
	var outcomes: Variant = definition(encounter_id).get("outcomes", {})
	if outcomes is Dictionary:
		var row: Variant = outcomes.get(String(outcome_id), {})
		if row is Dictionary:
			return row.duplicate(true)
	return {}


static func loss(encounter_id: StringName) -> Dictionary:
	var row := definition(encounter_id)
	var authored: Variant = row.get("loss", {})
	if authored is Dictionary and not authored.is_empty():
		return authored.duplicate(true)
	return {
		"faction": row.get("loss_faction", ""),
		"delta": row.get("loss_delta", 0.0),
		"cause": row.get("loss_cause", ""),
	}


static func default_outcome(encounter_id: StringName) -> StringName:
	return StringName(definition(encounter_id).get("default_outcome", "slain"))


## `extra_rolls` (Scavenger's Eye, owner 2026-12-21): more draws from the same table after the
## base roll, so the base spoils never change. Runtime encounters author a fixed list, not a
## roll, and are unchanged.
static func roll_spoils(encounter_id: StringName, extra_rolls: int = 0) -> Array[Dictionary]:
	if _runtime_definitions.has(String(encounter_id)):
		return _runtime_spoils(encounter_id)
	var item_ids: Array = _SPOILS.get(encounter_id, [])
	if item_ids.is_empty():
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = int(String(encounter_id).hash()) + _SPOILS_STREAM_OFFSET
	var result: Array[Dictionary] = [{
		"item_id": String(item_ids[0]),
		"quantity": rng.randi_range(1, 2),
	}]
	if item_ids.size() > 1 and rng.randf() < 0.5:
		result.append({
			"item_id": String(item_ids[1]),
			"quantity": rng.randi_range(1, 2),
		})
	BuildEffects.add_extra_spoils(rng, item_ids, extra_rolls, result)
	return result


static func _runtime_spoils(encounter_id: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var spoils_value: Variant = definition(encounter_id).get("spoils", [])
	if not spoils_value is Array:
		return result
	for spoil_value: Variant in spoils_value:
		if spoil_value is Dictionary:
			var row: Dictionary = (spoil_value as Dictionary).duplicate(true)
			if not row.has("quantity"):
				row["quantity"] = 1
			result.append(row)
		elif spoil_value is String:
			result.append({"item_id": spoil_value, "quantity": 1})
	return result


static func clear_cache() -> void:
	_definitions.clear()


static func _apply_outcome(encounter: Dictionary, actor: BattleActor) -> void:
	actor.defeated_flag = str(encounter.get("defeated_flag", ""))
	actor.win_faction = str(encounter.get("win_faction", ""))
	actor.win_delta = float(encounter.get("win_delta", 0.0))
	actor.win_cause = str(encounter.get("win_cause", ""))
	actor.loss_faction = str(encounter.get("loss_faction", ""))
	actor.loss_delta = float(encounter.get("loss_delta", 0.0))
	actor.loss_cause = str(encounter.get("loss_cause", ""))


static func _ensure_loaded() -> void:
	if not _definitions.is_empty():
		return
	var text := FileAccess.get_file_as_string(DATA_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		_definitions = parsed
	else:
		push_error("Could not load generated encounter data from %s." % DATA_PATH)
