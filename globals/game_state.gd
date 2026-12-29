extends Node
## Serialized global state: durable flags, Soul, the Vex-led party, inventory,
## and local settings. Menus are views over this singleton.

const VendorData := preload("res://globals/vendor_registry.gd")

signal soul_meter_changed(value: float)
signal soul_logged(entry: Dictionary)
signal husked_state_changed(husked: bool)
signal hollowing_state_changed(active: bool)
signal gp_changed(value: int)
signal flag_changed(flag: String, value: Variant)
signal inventory_changed
signal vendor_stock_changed(vendor_id: String, item_id: String, quantity: int)
signal party_changed
signal equipment_changed(member: PartyMember)
signal milestone_level_granted(milestone_id: StringName, new_levels: Dictionary)
signal xp_awarded(amount: int, cause: String, levels_gained: Dictionary)
signal locale_changed(locale: String)
signal var_harmony_changed(actor_id: String, value: int, delta: int, source: StringName)
signal combat_knowledge_changed(archetype_id: String)
## #612: a surrendered enemy was spared or finished; `row` is the new `surrender_outcomes` row.
signal surrender_recorded(row: Dictionary)
signal setting_changed(section: String, key: String, value: Variant)

const SETTINGS_PATH := "user://settings.cfg"
const PROTAGONIST_ID := "vex"
const PROTAGONIST_NAME := "Vex the Unbowed"
const REQUIRED_COMPANIONS := 2
const DEFAULT_LOCALE := "en"
const SUPPORTED_LOCALES := ["en", "es"]
const DEFAULT_GP := 250
const EQUIPMENT_SLOTS: Array[StringName] = [&"main", &"off", &"head", &"body", &"trinket"]
const EQUIP_SLOT_ALIASES: Dictionary = {"main_hand": &"main", "off_hand": &"off"}
const MIN_VAR_HARMONY := -5
const MAX_VAR_HARMONY := 5
const SKILL_TIERS := ["Untrained", "Trained", "Expert"]


## Ledger rows are written lowercase (SkillCheck's canonical form); older envelopes may
## carry the capitalized spelling. Both validate.
static func _is_known_skill_tier(tier: String) -> bool:
	for known: String in SKILL_TIERS:
		if known.to_lower() == tier.to_lower():
			return true
	return false
const FAST_TRAVEL_DISCOVERY_PREFIX := "fast_travel_hub_discovered:"
const WORLD_DISCOVERY_PREFIX := "world_location_discovered:"
## Set once a save has run character creation (main_menu -> CharacterCreation ->
## Playing). Chargen replaces `party[0]`'s identity in place (see
## `apply_created_character()`) rather than adding a second protagonist record, so
## `protagonist()`/`companions()`/the tavern's id-based lookups keep working
## unchanged. Suites that instance a scene directly (bypassing GameFlow's boot
## sequence) never call this, so they keep seeing the seeded "Vex the Unbowed".
const CREATED_CHARACTER_FLAG := "player_created_character"
## Later-unlocked entry point for player-authored recruits (see #98/#129 "reusable
## later" scope): set this flag (e.g. from a quest) to surface a "create a recruit"
## option that reuses the same chargen screen in recruit mode.
const CUSTOM_RECRUIT_UNLOCK_FLAG := "custom_recruit_chargen_unlocked"
## Set by the Lower Trial Hall gauntlet when the opening trial has been resolved.
## This remains in the existing serialized flags dictionary; no save schema field
## or migration is required.
const OPENING_GAUNTLET_COMPLETE_FLAG := "tutorial_gauntlet_complete"
const AUDIO_BUSES: Array[StringName] = [&"Master", &"Music", &"SFX"]

## M4.3 — husking-while-alive (cosmology/souls.md, "Reaching zero", ratified
## 2026-08-07). Reaching Gauge zero does NOT end the run: it sets a husked
## flag that CastingGate refuses casting against. Stored as flags (see
## globals/game_state.gd `flags`) rather than new save fields, so this needs
## no schema bump. `soul` is a registered FLAG_DOMAINS entry (tools/quest_audit.gd).
const HUSKED_FLAG := "soul_husked"
## Set once, the first time the Gauge reaches zero, and never cleared — it is
## the permanent scar canon describes ("never reads as bright again"), kept
## even after HUSKED_FLAG clears from partial recovery.
const HUSKED_RECOVERY_CEILING_FLAG := "soul_husked_recovery_ceiling"
## Fraction of the pre-zero Gauge that recovery may ever reach again.
## **PROVISIONAL — not ratified.** Canon fixes only the SHAPE: recovery is slow,
## partial, and never complete. This ratio is the first number that satisfies
## that shape and has had no balance sweep. The tactical amendment §1.1 records
## what happens when a magnitude is treated as settled without one.
const HUSKED_CEILING_RATIO := 0.5

var flags: Dictionary = {}
## Per-save deterministic world seed. New games draw it explicitly; legacy
## saves without the additive key draw it once during load and persist it next save.
var world_seed: int = 0
var soul_meter: float = 50.0:
	set = set_soul_meter
## The lowest the Gauge has been this run. Chapter One's ledger reads it back beside the
## final value, so a chapter that went to the edge and came back says so.
var soul_lowest: float = 50.0
## #594 (owner item 42): how many Soul-cost routes the player took from each tree, by
## `DomSideQuest.TREE_TAGS`. Hidden: nothing in Chapter 1 shows it as a number.
var tree_lean: Dictionary = {}
## P2.4 (#597): the append-only Soul log. One row per Gauge write that changed it or was
## clamped, in order, with its cause; saved and restored whole. Only `set_soul_meter` appends,
## a load replaces it with the saved rows and a new game clears it. See SoulLog.
var soul_log: Array[Dictionary] = []
var _soul_log_index: int = 0
var _pending_soul_cause: String = ""
var gp: int = DEFAULT_GP:
	set = set_gp
var party: Array[PartyMember] = []
## Player-authored recruits created via the re-triggerable "create a recruit" mode
## (gated by CUSTOM_RECRUIT_UNLOCK_FLAG) — appended to `recruitable_candidates()`,
## kept out of the hand-authored roster array so tavern gating logic never has to
## special-case them.
var custom_recruits: Array[PartyMember] = []
var inventory: Inventory
## Stable vendor id -> stable item id -> current quantity.
var vendor_stock: Dictionary = {}
## Stable vendor id -> most recent world-time restock cycle applied.
var vendor_restock_cycles: Dictionary = {}
var current_locale := DEFAULT_LOCALE
## actor id -> skill id -> { percentage, tier, advancement_points_spent }
var skills: Dictionary = {}
## actor id -> integer Vär harmony in the ratified -5…+5 range.
var var_harmony: Dictionary = {}
## Stable Pandora Combatant Id -> {encounters, weaknesses}. Weakness IDs are
## stable world-fact IDs from the generated Defining Strike table.
var combat_knowledge: Dictionary = {}
## Unrecognized legacy equipment payload only. Never read for gameplay; retained
## so an old unrelated/nested record survives re-saving without reinterpretation.
var _legacy_equipped_slots: Dictionary = {}
## Serialized TravelPlan payload. GameFlow owns the live resource and lifecycle.
var travel_plan: Dictionary = {}
## Stable loot-container id -> {items: [{item_id, quantity}], theft_recorded: bool}.
## Array values from pre-ownership saves remain readable and migrate on next write.
var loot_containers: Dictionary = {}
## #612 (owner 2026-12-21): the append-only record of every surrendered enemy the party spared or
## finished, oldest first, saved whole. Companion and NPC reactions (#610, #613) read it through
## `surrender_outcome_entries()` / `surrender_count()`. Rows: {index, outcome ("spared" or
## "finished"), archetype_id, name, encounter_id, soul (credited), tags}.
var surrender_outcomes: Array[Dictionary] = []
var settings_path: String = SETTINGS_PATH

var _settings := ConfigFile.new()
var _restoring_inventory := false
## Runtime reservations of physical bag items. Saves retain only member slot ->
## prototype ids; equivalent copies are assigned in party/bag order after loading.
var _equipment_items: Dictionary = {}


func _ready() -> void:
	_connect_world_clock_restock.call_deferred()
	_ensure_audio_buses()
	_load_settings()
	inventory = Inventory.new()
	inventory.protoset = load("res://data/generated/gloot_prototree.json")
	add_child(inventory)
	inventory.item_added.connect(func(_item: InventoryItem) -> void:
		if not _restoring_inventory:
			_sync_equipment_items()
		inventory_changed.emit())
	inventory.item_removed.connect(_on_inventory_item_removed)
	inventory.item_property_changed.connect(
		func(_item: InventoryItem, _property: String) -> void: inventory_changed.emit()
	)
	inventory.item_moved.connect(func() -> void: inventory_changed.emit())
	party_changed.connect(_sync_equipment_items)
	_seed_demo_data()


func refill_party_breath() -> void:
	var changed := false
	for member: PartyMember in party:
		if member.breath != member.breath_max:
			member.breath = member.breath_max
			changed = true
	if changed:
		party_changed.emit()


## Equipment state belongs to Systems. UI requests these operations; physical
## items always stay in the shared bag. Separate copies of a prototype can have
## separate wearers; a single physical item can never be reserved twice.
func can_equip_item(member: PartyMember, item: InventoryItem, slot: StringName) -> bool:
	if member == null or not party.has(member) or not is_instance_valid(item):
		return false
	if not inventory.has_item(item) or slot not in EQUIPMENT_SLOTS or equipment_slot_of(item) != slot:
		return false
	var owner := equipment_owner(item)
	return owner == null or owner == member


func equip_item(member: PartyMember, item: InventoryItem, slot: StringName) -> bool:
	if not can_equip_item(member, item, slot):
		return false
	var prototype_id := item.get_prototype().get_prototype_id()
	if equipped_item(member, slot) == item:
		return true
	for prior_slot: Variant in member.equipped_slots.keys():
		if _equipment_items[member].get(prior_slot) == item:
			member.equipped_slots.erase(prior_slot)
			_equipment_items[member].erase(prior_slot)
	member.equipped_slots[String(slot)] = prototype_id
	_equipment_items[member][String(slot)] = item
	equipment_changed.emit(member)
	party_changed.emit()
	return true


func unequip_item(member: PartyMember, slot: StringName) -> bool:
	if member == null or not party.has(member) or not member.equipped_slots.erase(String(slot)):
		return false
	if _equipment_items.has(member):
		_equipment_items[member].erase(String(slot))
	equipment_changed.emit(member)
	party_changed.emit()
	return true


func equipment_owner(item: InventoryItem) -> PartyMember:
	_sync_equipment_items()
	for member: PartyMember in party:
		if _equipment_items[member].values().has(item):
			return member
	return null


func equipped_item(member: PartyMember, slot: StringName) -> InventoryItem:
	_sync_equipment_items()
	return (_equipment_items.get(member, {}) as Dictionary).get(String(slot))


func _sync_equipment_items() -> void:
	var assigned: Dictionary = {}
	var reserved: Dictionary = {}
	# Preserve live identities first, even if the bag/party has been reordered.
	for member: PartyMember in party:
		assigned[member] = {}
		var previous: Dictionary = _equipment_items.get(member, {})
		for slot: Variant in member.equipped_slots:
			var item: InventoryItem = previous.get(slot)
			if item == null or not inventory.has_item(item) or reserved.has(item):
				continue
			if item.get_prototype().get_prototype_id() == member.equipped_slots[slot]:
				assigned[member][slot] = item
				reserved[item] = true
	# Reconstruct unbound saved slots from the remaining physical copies.
	for member: PartyMember in party:
		for slot: Variant in member.equipped_slots:
			var prototype_id: Variant = member.equipped_slots[slot]
			if assigned[member].has(slot) or not prototype_id is String:
				continue
			for item: InventoryItem in inventory.get_items_with_prototype_id(prototype_id):
				if not reserved.has(item):
					assigned[member][slot] = item
					reserved[item] = true
					break
	_equipment_items = assigned


static func equipment_slot_of(item: InventoryItem) -> StringName:
	if not is_instance_valid(item):
		return &""
	var raw := str(item.get_property("slot", item.get_property("equip_slot", "")))
	return EQUIP_SLOT_ALIASES.get(raw, StringName(raw))


func _on_inventory_item_removed(item: InventoryItem) -> void:
	var prototype_id := item.get_prototype().get_prototype_id()
	if not _restoring_inventory:
		for member: PartyMember in party:
			var reserved: Dictionary = _equipment_items.get(member, {})
			for slot: Variant in member.equipped_slots.keys():
				if reserved.get(slot) == item or (
					member.equipped_slots[slot] == prototype_id
					and inventory.get_items_with_prototype_id(prototype_id).is_empty()
				):
					unequip_item(member, StringName(slot))
	inventory_changed.emit()


# --- Soul Meter and facts ----------------------------------------------------


func lean_toward(tree: String) -> void:
	tree_lean[tree] = int(tree_lean.get(tree, 0)) + 1


func set_soul_meter_with_cause(value: float, cause: String) -> void:
	_pending_soul_cause = cause
	soul_meter = value


func set_soul_meter(value: float) -> void:
	var cause := _pending_soul_cause if not _pending_soul_cause.is_empty() else "unattributed"
	# Consume before emitting any signals, including on a no-op assignment.
	_pending_soul_cause = ""
	var pre_zero_value := soul_meter
	var husked_before := is_husked()
	var ceiling := husked_recovery_ceiling() if has_been_husked() else 100.0
	soul_meter = clampf(value, 0.0, ceiling)
	var after := soul_meter
	soul_lowest = minf(soul_lowest, soul_meter)
	soul_meter_changed.emit(soul_meter)
	if is_zero_approx(soul_meter):
		if not is_husked():
			_enter_husked_state(pre_zero_value)
	elif is_husked():
		_exit_husked_state()
	if (after != pre_zero_value or value != after) and not SoulLog.is_restore_cause(cause):
		_soul_log_index += 1
		var entry: Dictionary = {
			"index": _soul_log_index,
			"cause": cause,
			"requested": value,
			"before": pre_zero_value,
			"after": after,
			"changed": after != pre_zero_value,
			"clamped": after != value,
			"ceiling": ceiling,
			"husked_before": husked_before,
			"husked_after": is_husked(),
			"band_id": soul_band_id_for(after),
		}
		soul_log.append(entry)
		print_verbose("Soul log: %s" % JSON.stringify(entry))
		soul_logged.emit(entry.duplicate(true))


## A copy of the log, oldest first; reading it cannot change it.
func soul_log_entries() -> Array[Dictionary]:
	return soul_log.duplicate(true)


## A new game starts an empty log. Nothing else removes rows.
func clear_soul_log() -> void:
	soul_log.clear()
	_soul_log_index = 0
	_pending_soul_cause = ""


## Existing SoulGauge presentation identifiers, shared without changing their thresholds.
## The exact percentage remains authoritative for rules and dialogue checks.
static func soul_band_id_for(value: float) -> String:
	var clamped := clampf(value, 0.0, 100.0)
	if clamped >= 75.0:
		return "bright"
	if clamped >= 50.0:
		return "whole"
	if clamped >= 25.0:
		return "frayed"
	if clamped > 0.0:
		return "guttering"
	return "husked"


## True while the Soul Gauge is husked — casting is refused (see CastingGate).
## This clears once the Gauge is raised back above zero by partial recovery;
## the permanent ceiling on that recovery does not (see has_been_husked()).
func is_husked() -> bool:
	return flag_is_true(HUSKED_FLAG)


## Dialogue-facing name for the existing save-compatible husked state.
func is_hollowing() -> bool:
	return is_husked()


## True once a soul has ever been husked, even after recovery clears
## is_husked(). Drives the permanent recovery ceiling.
func has_been_husked() -> bool:
	return flags.has(HUSKED_RECOVERY_CEILING_FLAG)


## The most the Gauge may ever read again after a husking. Recovery is
## partial by construction: capped at half of whatever the Gauge read the
## instant before it hit zero, so it structurally cannot return to its
## pre-zero value. The mechanism that actually raises the Gauge after
## husking (a quest, dialogue, being witnessed and remembered) is authored
## later — this only models the ceiling that mechanism must respect.
func husked_recovery_ceiling() -> float:
	return float(get_flag(HUSKED_RECOVERY_CEILING_FLAG, 100.0))


## Casting-gate context describing the current husked state, in the shape
## CastingGate.query()/query_breadth() expect from caster_context.
func husked_casting_context() -> Dictionary:
	return {"husked": is_husked(), "husked_recovery_ceiling": husked_recovery_ceiling()}


func _enter_husked_state(pre_zero_value: float) -> void:
	set_flag(HUSKED_FLAG, true)
	if not has_been_husked():
		var ceiling := clampf(pre_zero_value, 0.0, 100.0) * HUSKED_CEILING_RATIO
		set_flag(HUSKED_RECOVERY_CEILING_FLAG, ceiling)
	husked_state_changed.emit(true)
	hollowing_state_changed.emit(true)


func _exit_husked_state() -> void:
	set_flag(HUSKED_FLAG, false)
	husked_state_changed.emit(false)
	hollowing_state_changed.emit(false)


func set_gp(value: int) -> void:
	gp = maxi(0, value)
	gp_changed.emit(gp)


func can_afford(amount: int) -> bool:
	return amount >= 0 and gp >= amount


func spend_gp(amount: int) -> bool:
	if amount < 0 or not can_afford(amount):
		return false
	set_gp(gp - amount)
	return true


func earn_gp(amount: int) -> void:
	if amount > 0:
		set_gp(gp + amount)


## Owner item 56 (b), 2026-12-11: out of combat, an inn rest is the route back to full health.
## PROVISIONAL price: item 5's economy names none yet, so the owner sets it.
const INN_REST_PRICE_GP := 10


## True when a rest would heal anyone: some party member is below full HP or Breath.
func party_needs_rest() -> bool:
	for member: PartyMember in party:
		if member.hp < member.max_hp or member.breath < member.breath_max:
			return true
	return false


## Rests the party at an inn: everyone to full HP and Breath for `price` gold. Injuries stay;
## rest is not treatment. Refuses, charging nothing, when no one needs it or it can't be paid.
func rest_at_inn(price: int = INN_REST_PRICE_GP) -> bool:
	if not party_needs_rest() or not spend_gp(price):
		return false
	restore_party()
	return true


## What any finished rest gives, at an inn or on the road: full HP and Breath. Injuries stay.
func restore_party() -> void:
	for member: PartyMember in party:
		member.hp = member.max_hp
		member.breath = member.breath_max
	party_changed.emit()


func set_flag(flag: String, value: Variant = true) -> void:
	if flags.get(flag) == value:
		return
	flags[flag] = value
	flag_changed.emit(flag, value)


func get_flag(flag: String, default: Variant = false) -> Variant:
	return flags.get(flag, default)


## Reads a stored flag as a boolean without mutating its serialized value.
## Booleans retain their value and non-zero numbers are true. Strings are
## trimmed and compared case-insensitively: empty, "false", "0", "no", and
## "off" are false; every other non-empty string is true. Missing values and
## non-scalar Variant types are false.
func flag_is_true(flag: String) -> bool:
	var value: Variant = get_flag(flag, false)
	if value is bool:
		return bool(value)
	if value is int or value is float:
		return value != 0
	if value is String or value is StringName:
		var normalized := String(value).strip_edges().to_lower()
		return not normalized.is_empty() and normalized not in ["false", "0", "no", "off"]
	return false


## Records a visited, ratified hub in the existing serialized flag store.
## Returns true only when this call discovers the hub for the first time.
func discover_fast_travel_hub(hub_id: StringName) -> bool:
	if FastTravelRegistry.by_id(hub_id).is_empty():
		return false
	var flag := FAST_TRAVEL_DISCOVERY_PREFIX + String(hub_id)
	if flag_is_true(flag):
		return false
	set_flag(flag, true)
	return true


func is_fast_travel_hub_discovered(hub_id: StringName) -> bool:
	if FastTravelRegistry.by_id(hub_id).is_empty():
		return false
	return flag_is_true(FAST_TRAVEL_DISCOVERY_PREFIX + String(hub_id))


## World-map discovery (supersedes fast-travel hub discovery for macro
## locations; FastTravelRegistry is the legacy FR-503 surface). Flag-backed so
## it rides the existing save envelope with no schema change.
func discover_world_location(location_id: StringName) -> bool:
	if WorldMapRegistry.location(location_id).is_empty():
		return false
	var flag := WORLD_DISCOVERY_PREFIX + String(location_id)
	if flag_is_true(flag):
		return false
	set_flag(flag, true)
	return true


func is_world_location_discovered(location_id: StringName) -> bool:
	if WorldMapRegistry.location(location_id).is_empty():
		return false
	if flag_is_true(WORLD_DISCOVERY_PREFIX + String(location_id)):
		return true
	# Legacy bridge: hubs discovered under FR-503 fast travel stay discovered.
	return is_fast_travel_hub_discovered(location_id)


func discovered_fast_travel_hubs() -> Array[StringName]:
	var result: Array[StringName] = []
	for hub: Dictionary in FastTravelRegistry.all():
		var hub_id := StringName(hub["id"])
		if is_fast_travel_hub_discovered(hub_id):
			result.append(hub_id)
	return result


## SR7 (owner, 2026-11-08): where the party comes to after losing an ambient fight. The
## discovered hub nearest `from_location_id` over the route graph. A location with no route
## to one (an interior, say) falls back to the first discovered hub, which is Dom whenever Dom
## is discovered. With no hub discovered at all it is Dom, the starting town (PROVISIONAL).
func nearest_discovered_hub(from_location_id: StringName) -> StringName:
	var discovered := discovered_fast_travel_hubs()
	if discovered.is_empty():
		return WorldMapRegistry.DOM_ID if not FastTravelRegistry.by_id(WorldMapRegistry.DOM_ID).is_empty() else &""
	var nearest := WorldMapRegistry.nearest_location(from_location_id, discovered)
	return nearest if nearest != &"" else discovered[0]


# --- Defining Strike knowledge ----------------------------------------------


func prior_archetype_encounters(archetype_id: StringName) -> int:
	var row: Variant = combat_knowledge.get(String(archetype_id), {})
	return int(row.get("encounters", 0)) if row is Dictionary else 0


func record_archetype_encounter(archetype_id: StringName) -> int:
	var key := String(archetype_id)
	if not StableIds.is_valid(StableIds.ACTOR, key):
		return 0
	var row: Dictionary = combat_knowledge.get(key, {}).duplicate(true)
	row["encounters"] = int(row.get("encounters", 0)) + 1
	if not row.get("weaknesses", []) is Array:
		row["weaknesses"] = []
	combat_knowledge[key] = row
	combat_knowledge_changed.emit(key)
	return int(row["encounters"])


func discover_weakness(archetype_id: StringName, weakness_id: StringName) -> bool:
	var archetype_key := String(archetype_id)
	var weakness_key := String(weakness_id)
	if (
		not StableIds.is_valid(StableIds.ACTOR, archetype_key)
		or not StableIds.is_valid(StableIds.WORLD_FACT, weakness_key)
	):
		return false
	var row: Dictionary = combat_knowledge.get(archetype_key, {}).duplicate(true)
	var weaknesses: Array = row.get("weaknesses", []).duplicate()
	if weakness_key in weaknesses:
		return false
	weaknesses.append(weakness_key)
	row["weaknesses"] = weaknesses
	row["encounters"] = int(row.get("encounters", 0))
	combat_knowledge[archetype_key] = row
	combat_knowledge_changed.emit(archetype_key)
	return true


func discovered_weaknesses(archetype_id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	var row: Variant = combat_knowledge.get(String(archetype_id), {})
	if not row is Dictionary:
		return result
	var values: Variant = row.get("weaknesses", [])
	if values is Array:
		for weakness_id: Variant in values:
			if weakness_id is String:
				result.append(StringName(weakness_id))
	return result


func has_discovered_weakness(archetype_id: StringName, weakness_id: StringName) -> bool:
	return weakness_id in discovered_weaknesses(archetype_id)


# --- Vär (personal harmony) --------------------------------------------------


## Return one actor's Vär. Unknown actors begin at the neutral midpoint.
func get_var_harmony(actor_id: String) -> int:
	return clampi(int(var_harmony.get(actor_id, 0)), MIN_VAR_HARMONY, MAX_VAR_HARMONY)


func var_harmony_for(actor_id: String) -> int:
	return get_var_harmony(actor_id)


## Set Vär through the bounded store and report the actual clamped value.
func set_var_harmony(actor_id: String, value: int, source: StringName = &"manual") -> int:
	if actor_id.is_empty():
		return 0
	var previous := get_var_harmony(actor_id)
	var next := clampi(value, MIN_VAR_HARMONY, MAX_VAR_HARMONY)
	var_harmony[actor_id] = next
	if next != previous:
		var_harmony_changed.emit(actor_id, next, next - previous, source)
	return next


## Story and system effects may move Vär in either direction.
func adjust_var_harmony(actor_id: String, delta: int, source: StringName = &"adjust") -> int:
	return set_var_harmony(actor_id, get_var_harmony(actor_id) + delta, source)


## Combat and field actions use a positive-only recovery seam. Keeping this
## separate from adjust_var_harmony makes recovery-through-play structural.
func raise_var_harmony_from_play(
	actor_id: String, amount: int = 1, action_id: StringName = &"play"
) -> int:
	if amount <= 0:
		return get_var_harmony(actor_id)
	return adjust_var_harmony(actor_id, amount, action_id)


# --- Inventory ---------------------------------------------------------------


func item_count(item_id: String) -> int:
	var total := 0
	for item in inventory.get_items_with_prototype_id(item_id):
		total += item.get_stack_size()
	return total


func ensure_loot_container(container_id: String, authored_loot: Array[Dictionary]) -> void:
	if container_id.is_empty():
		push_error("Loot containers require a stable exported container_id.")
		return
	if not loot_containers.has(container_id):
		set_loot_container_contents(container_id, authored_loot)


func loot_container_contents(container_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var stored: Variant = loot_containers.get(container_id, {})
	if stored is Dictionary:
		stored = stored.get("items", [])
	if stored is Array:
		for row: Variant in stored:
			if row is Dictionary:
				result.append(row.duplicate(true))
	return result


func set_loot_container_contents(container_id: String, contents: Array[Dictionary]) -> void:
	if container_id.is_empty():
		return
	var normalized: Array[Dictionary] = []
	for row: Dictionary in contents:
		var item_id := str(row.get("item_id", row.get("id", "")))
		var quantity := int(row.get("quantity", 0))
		if not item_id.is_empty() and quantity > 0:
			normalized.append({"item_id": item_id, "quantity": quantity})
	loot_containers[container_id] = {
		"items": normalized,
		"theft_recorded": loot_container_theft_recorded(container_id),
	}


## Starts a newly opened panel session. The marker is persisted inside the existing
## additive loot_containers save key so saving and loading an open panel cannot
## re-arm its first-take consequence.
func begin_loot_container_session(container_id: String) -> void:
	if container_id.is_empty():
		return
	var items: Array[Dictionary] = loot_container_contents(container_id)
	loot_containers[container_id] = {"items": items, "theft_recorded": false}


func loot_container_theft_recorded(container_id: String) -> bool:
	var stored: Variant = loot_containers.get(container_id, {})
	return stored is Dictionary and bool(stored.get("theft_recorded", false))


## Returns true only for the first successful owned take in the active session.
func mark_loot_container_theft_recorded(container_id: String) -> bool:
	if container_id.is_empty() or loot_container_theft_recorded(container_id):
		return false
	var items: Array[Dictionary] = loot_container_contents(container_id)
	loot_containers[container_id] = {"items": items, "theft_recorded": true}
	return true


func remove_items(item_id: String, amount: int) -> bool:
	if amount <= 0:
		return true
	if item_count(item_id) < amount:
		return false
	var remaining := amount
	var spare: Array[InventoryItem] = []
	var worn: Array[InventoryItem] = []
	for item in inventory.get_items_with_prototype_id(item_id):
		if equipment_owner(item) == null:
			spare.append(item)
		else:
			worn.append(item)
	# A worn copy goes only when no spare covers the amount (P1.4: worn gear is the wearer's).
	for item: InventoryItem in spare + worn:
		var stack_size: int = item.get_stack_size()
		var taken := mini(stack_size, remaining)
		if taken == stack_size:
			inventory.remove_item(item)
		else:
			item.set_stack_size(stack_size - taken)
		remaining -= taken
		if remaining == 0:
			break
	return true


# --- Vendor economy ----------------------------------------------------------


func vendor_trade_status(vendor_id: String) -> Dictionary:
	return VendorData.trade_status(vendor_id)


## #284: the party's standing Sway, 0.0 to 1.0, as `VendorRegistry.price_for()`
## wants it. Every price path in this file resolves it the same way and passes it
## the same way, so the price a shop DISPLAYS is the price a purchase CHARGES —
## the same guarantee the combat forecast makes, and worth stating because a
## barter modifier applied at only one of the two sites is invisible until a
## player notices the total does not match.
##
## Barter uses SkillCheck's default subject (the protagonist), even when the
## party is reordered. The shop must name that same person in its readout.
func barter_ratio() -> float:
	# The subject is left to SkillCheck rather than picked here. #415 originally
	# read `party[0]`, which is not the same thing as the protagonist — the
	# tavern picker can reorder the party — so barter was silently rolling a
	# different person's Sway than every other default check in the game rolls.
	# Passing null makes SkillCheck resolve the subject its one way, and deletes
	# the second copy of that rule rather than fixing it twice.
	return clampf(
		SkillCheck.effective_percent("sway") / SkillCheck.MAX_EFFECTIVE_PERCENT, 0.0, 1.0
	)


## The trader's own price scales (Haggler, Company Brat), read off the same subject as
## `barter_ratio()`: the protagonist. Owner 2026-12-21, character-build §2 and §5.
func barter_scales() -> Dictionary:
	return BuildEffects.barter_scales(protagonist())


func available_vendor_stock(vendor_id: String) -> Array[Dictionary]:
	var status := vendor_trade_status(vendor_id)
	if not bool(status.get("allowed", false)):
		return []
	_ensure_vendor_stock(vendor_id)
	var result: Array[Dictionary] = []
	var barter := barter_ratio()
	var scales := barter_scales()
	for row: Dictionary in VendorData.stock_for(vendor_id):
		var item_id := str(row.get("id", ""))
		row["quantity"] = vendor_item_quantity(vendor_id, item_id)
		row["buy_price"] = VendorData.price_for(vendor_id, item_id, true, &"", barter, scales)
		row["sell_price"] = VendorData.price_for(vendor_id, item_id, false, &"", barter, scales)
		# Keep the vendor and reputation band; remove only the Sway modifier.
		row["base_buy_price"] = VendorData.price_for(vendor_id, item_id, true)
		row["base_sell_price"] = VendorData.price_for(vendor_id, item_id, false)
		result.append(row)
	return result


func vendor_item_quantity(vendor_id: String, item_id: String) -> int:
	_ensure_vendor_stock(vendor_id)
	var stock: Dictionary = vendor_stock.get(vendor_id, {})
	return int(stock.get(item_id, 0))


func buy_from_vendor(vendor_id: String, item_id: String) -> Dictionary:
	if (
		not StableIds.is_valid(StableIds.VENDOR, vendor_id)
		or not StableIds.is_valid(StableIds.ITEM, item_id)
	):
		return _trade_failure("invalid_id")
	var status := vendor_trade_status(vendor_id)
	if not bool(status.get("allowed", false)):
		return _trade_failure("trade_refused", str(status.get("reason", "")), 0, status)
	if not _vendor_stock_is_available(vendor_id, item_id):
		return _trade_failure("stock_unavailable")
	if vendor_item_quantity(vendor_id, item_id) <= 0:
		return _trade_failure("sold_out")
	var price := VendorData.price_for(vendor_id, item_id, true, &"", barter_ratio(), barter_scales())
	if price <= 0:
		return _trade_failure("invalid_price")
	if not can_afford(price):
		return _trade_failure("insufficient_gp", "NEED %d  ·  HAVE %d" % [price, gp], price)

	# Add first: a full GLoot grid must leave GP and vendor stock untouched.
	var added_item: InventoryItem = inventory.create_and_add_item(item_id)
	if added_item == null:
		return _trade_failure("inventory_full", "THE INVENTORY CANNOT HOLD THIS ITEM", price)
	if not spend_gp(price):
		inventory.remove_item(added_item)
		return _trade_failure("insufficient_gp", "SILVER LEDGER UNCHANGED", price)
	_set_vendor_item_quantity(vendor_id, item_id, vendor_item_quantity(vendor_id, item_id) - 1)
	return _trade_success(price)


func sell_to_vendor(vendor_id: String, item_id: String) -> Dictionary:
	if (
		not StableIds.is_valid(StableIds.VENDOR, vendor_id)
		or not StableIds.is_valid(StableIds.ITEM, item_id)
	):
		return _trade_failure("invalid_id")
	var status := vendor_trade_status(vendor_id)
	if not bool(status.get("allowed", false)):
		return _trade_failure("trade_refused", str(status.get("reason", "")), 0, status)
	if not _vendor_stock_is_available(vendor_id, item_id):
		return _trade_failure("stock_unavailable")
	if not VendorData.accepts_sales(vendor_id, item_id):
		return _trade_failure("sales_not_accepted")
	if item_count(item_id) <= 0:
		return _trade_failure("item_missing")
	var price := VendorData.price_for(vendor_id, item_id, false, &"", barter_ratio(), barter_scales())
	if price <= 0:
		return _trade_failure("invalid_price")
	if not remove_items(item_id, 1):
		return _trade_failure("item_missing")
	earn_gp(price)
	_set_vendor_item_quantity(vendor_id, item_id, vendor_item_quantity(vendor_id, item_id) + 1)
	return _trade_success(price)


## Owner item 61, 2026-12-11: shops restock on day change, each by its authored policy (daily,
## every two or three days, weekly, or never). The cycle is the day number.
func restock_vendors(day: int) -> int:
	var restocked := 0
	for row: Dictionary in VendorData.all_vendors():
		if restock_vendor(str(row.get("id", "")), day):
			restocked += 1
	return restocked


## The in-game day (WorldClock), 0 when there is no clock (a bare test harness).
func current_day() -> int:
	if not is_inside_tree():
		return 0
	var clock: Node = get_node_or_null(^"/root/WorldClock")
	if clock == null or not clock.has_method("day_index"):
		return 0
	return int(clock.call("day_index"))


func _connect_world_clock_restock() -> void:
	var clock: Node = get_node_or_null(^"/root/WorldClock")
	if clock == null or not clock.has_signal("day_changed"):
		return
	if not clock.is_connected("day_changed", _on_day_changed_restock):
		clock.connect("day_changed", _on_day_changed_restock)


func _on_day_changed_restock(_previous_day: int, current_day: int) -> void:
	restock_vendors(current_day)


func restock_vendor(vendor_id: String, restock_cycle: int) -> bool:
	var policy := VendorData.restock_policy(vendor_id)
	if policy.is_empty() or str(policy.get("mode", "")) == "never":
		return false
	var interval := maxi(1, int(policy.get("interval", 1)))
	var previous_cycle := int(vendor_restock_cycles.get(vendor_id, 0))
	if restock_cycle <= previous_cycle or restock_cycle - previous_cycle < interval:
		return false
	_ensure_vendor_stock(vendor_id)
	var target := VendorData.base_stock(vendor_id)
	for item_id: String in target:
		_set_vendor_item_quantity(vendor_id, item_id, int(target[item_id]))
	vendor_restock_cycles[vendor_id] = restock_cycle
	return true


func _ensure_vendor_stock(vendor_id: String) -> void:
	if vendor_stock.has(vendor_id):
		return
	var initial := VendorData.base_stock(vendor_id)
	if not initial.is_empty():
		vendor_stock[vendor_id] = initial


func _vendor_stock_is_available(vendor_id: String, item_id: String) -> bool:
	for row: Dictionary in VendorData.stock_for(vendor_id):
		if str(row.get("id", "")) == item_id:
			return true
	return false


func _set_vendor_item_quantity(vendor_id: String, item_id: String, quantity: int) -> void:
	_ensure_vendor_stock(vendor_id)
	if not vendor_stock.has(vendor_id):
		return
	var stock: Dictionary = vendor_stock[vendor_id]
	stock[item_id] = maxi(0, quantity)
	vendor_stock[vendor_id] = stock
	vendor_stock_changed.emit(vendor_id, item_id, int(stock[item_id]))


func _trade_success(price: int) -> Dictionary:
	return {
		"ok": true,
		"allowed": true,
		"blocked_by": &"",
		"nearest_unblock": {},
		"reason": "",
		"message": "",
		"price": price,
	}


func _trade_failure(
	reason: String, message: String = "", price: int = 0, gate: Dictionary = {}
) -> Dictionary:
	var blocked_by := StringName(reason)
	var nearest_unblock: Dictionary = {}
	if not gate.is_empty():
		blocked_by = StringName(gate.get("blocked_by", blocked_by))
		var nearest_value: Variant = gate.get("nearest_unblock", {})
		if nearest_value is Dictionary:
			nearest_unblock = nearest_value.duplicate(true)
	return {
		"ok": false,
		"allowed": false,
		"blocked_by": blocked_by,
		"nearest_unblock": nearest_unblock,
		"reason": reason,
		"message": message,
		"price": price,
	}


# --- Settings ---------------------------------------------------------------


func set_setting(section: String, key: String, value: Variant) -> void:
	_settings.set_value(section, key, value)
	_settings.save(settings_path)
	setting_changed.emit(section, key, value)


func get_setting(section: String, key: String, default: Variant) -> Variant:
	return _settings.get_value(section, key, default)


func _load_settings() -> void:
	_settings.load(settings_path)
	Juicee.accessibility.reduced_motion = bool(
		_settings.get_value("accessibility", "reduced_motion", false)
	)
	apply_fullscreen(_settings.get_value("display", "fullscreen", false))
	apply_locale(str(_settings.get_value("display", "locale", DEFAULT_LOCALE)))
	for bus: StringName in AUDIO_BUSES:
		set_bus_volume(bus, _settings.get_value("audio", bus, 1.0))


func apply_fullscreen(on: bool) -> void:
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(mode)


func apply_locale(locale: String) -> void:
	var resolved := locale if locale in SUPPORTED_LOCALES else DEFAULT_LOCALE
	if current_locale == resolved and TranslationServer.get_locale() == resolved:
		return
	current_locale = resolved
	TranslationServer.set_locale(current_locale)
	locale_changed.emit(current_locale)


func set_locale(locale: String) -> void:
	apply_locale(locale)
	set_setting("display", "locale", current_locale)


func get_locale() -> String:
	return current_locale


func set_bus_volume(bus: StringName, linear: float, persist: bool = false) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx >= 0:
		var clamped := clampf(linear, 0.0, 1.0)
		AudioServer.set_bus_mute(idx, is_zero_approx(clamped))
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, 0.0001)))
		if persist:
			set_setting("audio", String(bus), clamped)


func get_bus_volume(bus: StringName) -> float:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return 1.0
	return 0.0 if AudioServer.is_bus_mute(idx) else db_to_linear(AudioServer.get_bus_volume_db(idx))


func _ensure_audio_buses() -> void:
	for bus: StringName in AUDIO_BUSES:
		if bus == &"Master":
			continue
		if AudioServer.get_bus_index(bus) == -1:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus)
			AudioServer.set_bus_send(idx, &"Master")


# --- Prototype party and inventory ------------------------------------------


func _seed_demo_data() -> void:
	gp = DEFAULT_GP
	travel_plan = {}
	loot_containers.clear()
	surrender_outcomes.clear()
	vendor_stock.clear()
	vendor_restock_cycles.clear()
	party = [_make_vex()]
	skills = {}
	var_harmony = {}
	combat_knowledge = {}
	party_changed.emit()
	inventory.clear()
	inventory.create_and_add_item(ItemIds.WEAPONS_TAUBSTUMMER_AXE)
	inventory.create_and_add_item(ItemIds.RELICS_CAPTURED_REFLECTION)
	inventory.create_and_add_item(ItemIds.TOOLS_SOUL_GAUGE)
	var bread := inventory.create_and_add_item(ItemIds.CONSUMABLES_LOAM_BREAD)
	if bread:
		bread.set_stack_size(5)
	var ink := inventory.create_and_add_item(ItemIds.MATERIALS_CINDER_INK_VIAL)
	if ink:
		ink.set_stack_size(2)
	inventory.create_and_add_item(ItemIds.RELICS_QUINE_SHARD)


func _make_member(
	member_id: String,
	display_name: String,
	race: String,
	char_class: String,
	stats: Vector4i,
	bio: String,
	min_reputation: float = 0.0,
	min_infamy: float = 0.0,
	patron: String = "",
	vault_id: String = ""
) -> PartyMember:
	var member := PartyMember.new()
	member.id = member_id
	member.display_name = display_name
	member.race = race
	member.char_class = char_class
	member.level = stats.x
	member.hp = stats.y
	member.max_hp = stats.y
	member.attack = stats.z
	member.defense = stats.w
	member.bio = bio
	member.min_reputation = min_reputation
	member.min_infamy = min_infamy
	member.patron = patron
	member.vault_id = vault_id
	# Ancestry Inheritances (owner item 53): the authored roster spells its people only in
	# `race`, so the kit reads the people and culture from it and grants the Blood skill.
	var ancestry := AncestryKits.infer_from_race(race)
	member.ancestry_id = str(ancestry["ancestry_id"])
	member.culture_id = str(ancestry["culture_id"])
	AncestryKits.apply_blood(member)
	AncestryKits.apply_pattern_start(member)
	return member


func _make_vex() -> PartyMember:
	return _make_member(
		PROTAGONIST_ID,
		PROTAGONIST_NAME,
		"Ash-Bound Kes'reth",
		"Ironbrand (Kero)",
		Vector4i(4, 44, 9, 5),
		"A horned reaver of Karrn-Vash; her soul is a held line, sealed in cinder-ink.",
		0.0,
		0.0,
		"Kero"
	)


## Replaces the protagonist's identity with a chargen build, keeping
## `id = PROTAGONIST_ID` so `protagonist()`, the tavern's id-based lookups, and
## unit-art keying keep resolving. Only the boot-time
## CharacterCreation flow calls this — see `ui/screens/character_creation.gd`.
func apply_created_character(member: PartyMember) -> void:
	member.id = PROTAGONIST_ID
	if party.is_empty():
		party.append(member)
	else:
		party[0] = member
	set_flag(CREATED_CHARACTER_FLAG, true)
	# Kin (owner item 53): the player character's people bring their faction priors. Only the
	# player's own creation writes them; a custom recruit's people move no standing.
	AncestryKits.record_kin_priors(member, Reputation)
	party_changed.emit()


func has_created_character() -> bool:
	return flag_is_true(CREATED_CHARACTER_FLAG)


## Later-unlocked "create a recruit" entry point (see #98/#129 scope note). A
## quest/reputation hook should call this the same way other flags are set
## elsewhere in the project (e.g. `globals/renown.gd`'s gates).
func unlock_custom_recruit_chargen() -> void:
	set_flag(CUSTOM_RECRUIT_UNLOCK_FLAG, true)


func custom_recruit_chargen_unlocked() -> bool:
	return flag_is_true(CUSTOM_RECRUIT_UNLOCK_FLAG)


## Writes a chargen build into the recruitable roster instead of the player-identity
## slot (recruit mode). Given a unique id if one collides with an existing recruit.
## Story milestones. The 2026-08-24 rule this once implemented — levels granted
## ONLY at authored milestones, never kill/use XP (#98 D3) — was SUPERSEDED by
## `docs/game-identity.md` ruling 9 (2026-09-02, ratified) and re-affirmed by the
## owner 2026-09-08. XP is now the one currency and a milestone pays in it, so
## this is a large authored award rather than a second, parallel way to level.
## Idempotent per milestone id via a flag, so replays and re-entrant dialogue
## cannot double-grant. Levels the active party AND player-authored custom
## recruits; the hand-authored tavern bench is regenerated per visit by
## recruitable_candidates() and so has no persistent level to advance
## (documented existing behavior).
func grant_milestone_level(milestone_id: StringName) -> bool:
	var flag := "milestone_level_%s" % String(milestone_id)
	if flag_is_true(flag):
		return false
	set_flag(flag, true)
	var new_levels := {}
	# Ruling 9 (2026-09-02) makes XP the one currency, so a milestone now pays in
	# XP rather than handing out a free level beside it. The awarded amount is
	# sized to carry the member over exactly one threshold, so a story beat still
	# reads as "you levelled" — but a member who was already most of the way
	# there keeps the surplus instead of having it swallowed, which is what a
	# straight `grant_level()` used to do.
	for member: PartyMember in party:
		Advancement.award_xp(member, Advancement.milestone_xp(member))
		new_levels[member.id] = member.level
	for member: PartyMember in custom_recruits:
		Advancement.award_xp(member, Advancement.milestone_xp(member))
		new_levels[member.id] = member.level
	milestone_level_granted.emit(milestone_id, new_levels)
	party_changed.emit()
	return true


## The one XP write path. Awards to every party member — companions do not fall
## behind for having been in the back rank, which is a Fallout-lineage choice: a
## party that diverges in level makes the roster a trap rather than a choice.
##
## Custom recruits on the bench are levelled too, for the same reason milestones
## level them: a recruit the player built and left behind should still be usable
## when they come back for them.
func award_party_xp(amount: int, cause: String) -> Dictionary:
	if amount <= 0:
		return {}
	return _award_each(func(_member: PartyMember) -> int: return amount, amount, cause)


## Kill XP (owner 2026-10-09): each member earns by their OWN level against each foe's,
## so a recruit behind the curve catches up and an out-levelled party earns a trickle.
## `foes` holds one Vector2i(grit, muster) per defeated combatant.
func award_party_kill_xp(foes: Array[Vector2i], cause: String) -> Dictionary:
	if foes.is_empty():
		return {}
	return _award_each(
		func(member: PartyMember) -> int: return kill_xp_for_member(member, foes),
		kill_xp_for_lead(foes), cause
	)


## What `member` would earn for `foes` at their current level.
static func kill_xp_for_member(member: PartyMember, foes: Array[Vector2i]) -> int:
	var total := 0
	for foe: Vector2i in foes:
		total += Advancement.kill_xp_for(member.level, foe.x, foe.y)
	return total


## The figure a battle reports: what the party lead earns for `foes` right now.
func kill_xp_for_lead(foes: Array[Vector2i]) -> int:
	if party.is_empty():
		return 0
	return kill_xp_for_member(party[0], foes)


func _award_each(amount_for: Callable, reported: int, cause: String) -> Dictionary:
	var levels_gained := {}
	for member: PartyMember in party:
		var gained := Advancement.award_xp(member, amount_for.call(member))
		if gained > 0:
			levels_gained[member.id] = member.level
	for member: PartyMember in custom_recruits:
		Advancement.award_xp(member, amount_for.call(member))
	xp_awarded.emit(reported, cause, levels_gained)
	party_changed.emit()
	return levels_gained


const MIRROR_REWRITING_FLAG := "mirror_rewriting_used_ch1"


## D5: one Mirror Rewriting per chapter (owner-homed in the Mirror Shop screen,
## 2026-08-24). The single chapter use refunds ONE chosen member.
func mirror_rewriting_available() -> bool:
	return not flag_is_true(MIRROR_REWRITING_FLAG)


func use_mirror_rewriting(member: PartyMember) -> Dictionary:
	if not mirror_rewriting_available():
		return {"allowed": false, "blocked_by": "chapter_limit",
			"message": "The mirror has already rewritten someone this chapter."}
	var result := Advancement.mirror_rewriting(member)
	set_flag(MIRROR_REWRITING_FLAG, true)
	party_changed.emit()
	return result


func add_custom_recruit(member: PartyMember) -> void:
	var taken_ids := {}
	for candidate in recruitable_candidates():
		taken_ids[candidate.id] = true
	if member.id.is_empty() or taken_ids.has(member.id):
		member.id = "%s-%d" % [member.id if not member.id.is_empty() else "recruit", custom_recruits.size()]
	custom_recruits.append(member)
	party_changed.emit()


func recruitable_candidates() -> Array[PartyMember]:
	var result: Array[PartyMember] = []
	result.append(
		_make_member(
			"serai-lun",
			"Serai-Lun",
			"Mirror-Veil Kes'reth",
			"Mirrorblade (Maiiam)",
			Vector4i(3, 30, 8, 2),
			"A precise duelist who turns Balance into a weapon.",
			0.0,
			0.0,
			"Maiiam",
			"serai-lun"
		)
	)
	result.append(
		_make_member(
			"old-grumbrand",
			"Old Grumbrand",
			"Kaan Deepkin",
			"Lensbearer (Stuid)",
			Vector4i(3, 38, 5, 6),
			"A soot-stained salvager built to hold a dangerous line.",
			0.0,
			0.0,
			"Stuid",
			"old-grumbrand"
		)
	)
	result.append(
		_make_member(
			"wyneth-hallow-tide",
			"Wyneth Hallow-Tide",
			"Ghorr",
			"River-Mother (Haeren)",
			Vector4i(3, 34, 4, 5),
			"A field-medic whose steady presence makes mistakes survivable.",
			0.0,
			0.0,
			"Haeren",
			"wyneth-hallow-tide"
		)
	)
	result.append(
		_make_member(
			"ressa-quickfingers",
			"Ressa Quickfingers",
			"Vael",
			"Locksmirk (Fickah)",
			Vector4i(3, 28, 9, 1),
			"A fast, fragile opportunist with an eye for a weak flank.",
			0.0,
			0.0,
			"Fickah",
			"ressa-quickfingers"
		)
	)
	result.append(
		_make_member(
			"korrath-ninefold",
			"Korrath Ninefold",
			"Orthos",
			"Ironbrand (Kero)",
			Vector4i(4, 42, 7, 6),
			"A renowned Steel Day bruiser who demands a proven leader.",
			10.0,
			0.0,
			"Kero",
			"korrath-ninefold"
		)
	)
	result.append(
		_make_member(
			"maura-greyfen",
			"Maura Greyfen",
			"Snarlin",
			"Husk-bearer (Vhorr)",
			Vector4i(3, 34, 6, 5),
			"A Deep Salvage veteran who only trusts a notorious name.",
			0.0,
			8.0,
			"Vhorr",
			"maura-greyfen"
		)
	)
	result.append_array(custom_recruits)
	return result


func protagonist() -> PartyMember:
	for member in party:
		if member.id == PROTAGONIST_ID or member.display_name == PROTAGONIST_NAME:
			return member
	return null


func companions() -> Array[PartyMember]:
	var result: Array[PartyMember] = []
	var lead := protagonist()
	for member in party:
		if member != lead:
			result.append(member)
	return result


func has_selected_companions() -> bool:
	return protagonist() != null and companions().size() == REQUIRED_COMPANIONS


## The party's own record of `member`, or `member` when they aren't seated. The roster's
## candidates are fresh templates; a seated companion's progress lives only on the party's copy.
func seated_or(member: PartyMember) -> PartyMember:
	for seated: PartyMember in party:
		if not member.id.is_empty() and seated.id == member.id:
			return seated
	return member


func set_companions(members: Array[PartyMember]) -> bool:
	if members.size() != REQUIRED_COMPANIONS:
		return false
	var allowed_ids := {}
	for candidate in recruitable_candidates():
		allowed_ids[candidate.id] = true
	var seen := {}
	for member in members:
		if (
			member == null
			or not allowed_ids.has(member.id)
			or member.id == PROTAGONIST_ID
			or seen.has(member.id)
			or member.min_reputation > Renown.reputation()
			or member.min_infamy > Renown.infamy()
		):
			return false
		seen[member.id] = true
	var lead := protagonist()
	if lead == null:
		lead = _make_vex()
	party = [lead, seated_or(members[0]), seated_or(members[1])]
	set_flag("chapter_party_formed", true)
	party_changed.emit()
	SaveGame.request_checkpoint(SaveGame.Checkpoint.PARTY_FORMED)
	return true


## Compatibility seam for tests/tools; gameplay party assembly uses set_companions().
func set_party(members: Array[PartyMember]) -> void:
	party = members.duplicate()
	party_changed.emit()


func has_party_member(display_name: String) -> bool:
	for member in party:
		if member.display_name == display_name:
			return true
	return false


## Dialogue Manager condition seam (vault: systems/ten-patron-classes.md) — lets authored
## content react to which of the Ten a recruited companion answers to, e.g.
## `[if GameState.has_party_patron("Haeren") /]`. `PartyMember.patron` is otherwise
## flavor-only data (see globals/party_member.gd); this reads it without adding a new
## mechanic.
func has_party_patron(patron: String) -> bool:
	for member in party:
		if member.patron == patron:
			return true
	return false


func regenerate_world_seed() -> int:
	world_seed = randi_range(1, 0x7fffffff)
	return world_seed


# --- Surrender outcomes (#612) ----------------------------------------------

const SURRENDER_OUTCOME_KINDS: PackedStringArray = ["spared", "finished"]
## A corrupt save cannot make a load allocate without bound (SoulLog's cap, #679's lesson).
const MAX_SURRENDER_ROWS := 20000


## Appends one outcome row and returns it. The caller (`CombatController.resolve_surrender`)
## refuses a second choice over the same enemy, so each surrender writes exactly one row.
func record_surrender_outcome(
	outcome: String, archetype_id: String, display_name: String, encounter_id: String,
	soul: float = 0.0, tags: Array[String] = [],
) -> Dictionary:
	if outcome not in SURRENDER_OUTCOME_KINDS:
		return {}
	var next_index := 1 if surrender_outcomes.is_empty() else int(surrender_outcomes.back()["index"]) + 1
	var row := _surrender_row({
		"index": next_index,
		"outcome": outcome,
		"archetype_id": archetype_id,
		"name": display_name,
		"encounter_id": encounter_id,
		"soul": soul,
		"tags": tags,
	})
	surrender_outcomes.append(row)
	surrender_recorded.emit(row.duplicate(true))
	return row.duplicate(true)


## A copy of the record, oldest first; reading it cannot change it.
func surrender_outcome_entries() -> Array[Dictionary]:
	return surrender_outcomes.duplicate(true)


## How many surrendered enemies the party has `outcome` ("spared" or "finished") this run.
func surrender_count(outcome: String) -> int:
	var count := 0
	for row: Dictionary in surrender_outcomes:
		if str(row["outcome"]) == outcome:
			count += 1
	return count


## One row in its save form; `{}` for a malformed one.
static func _surrender_row(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var source := raw as Dictionary
	var outcome := str(source.get("outcome", ""))
	if outcome not in SURRENDER_OUTCOME_KINDS or int(source.get("index", 0)) <= 0:
		return {}
	var tags: Array[String] = []
	var raw_tags: Variant = source.get("tags", [])
	if raw_tags is Array:
		for tag: Variant in raw_tags as Array:
			tags.append(str(tag))
	return {
		"index": int(source["index"]),
		"outcome": outcome,
		"archetype_id": str(source.get("archetype_id", "")),
		"name": str(source.get("name", "")),
		"encounter_id": str(source.get("encounter_id", "")),
		"soul": float(source.get("soul", 0.0)),
		"tags": tags,
	}


static func _surrender_rows_from_save(raw: Variant) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not raw is Array:
		return rows
	var last_index := 0
	for item: Variant in raw as Array:
		if rows.size() >= MAX_SURRENDER_ROWS:
			break
		var row := _surrender_row(item)
		if row.is_empty() or int(row["index"]) <= last_index:
			continue
		last_index = int(row["index"])
		rows.append(row)
	return rows


# --- Save data ---------------------------------------------------------------


func to_dict() -> Dictionary:
	var party_rows: Array[Dictionary] = []
	for member in party:
		party_rows.append(member.to_dict())
	var custom_recruit_rows: Array[Dictionary] = []
	for member in custom_recruits:
		custom_recruit_rows.append(member.to_dict())
	var result: Dictionary = {
		"flags": flags.duplicate(true),
		"world_seed": world_seed,
		"soul_meter": soul_meter,
		"soul_lowest": soul_lowest,
		"tree_lean": tree_lean.duplicate(),
		"soul_log": soul_log.duplicate(true),
		"gp": gp,
		"party": party_rows,
		"custom_recruits": custom_recruit_rows,
		"inventory": inventory.serialize(),
		"vendor_stock": vendor_stock.duplicate(true),
		"vendor_restock_cycles": vendor_restock_cycles.duplicate(true),
		"skills": skills.duplicate(true),
		"var_harmony": var_harmony.duplicate(true),
		"combat_knowledge": combat_knowledge.duplicate(true),
		"travel_plan": travel_plan.duplicate(true),
		"loot_containers": loot_containers.duplicate(true),
		"surrender_outcomes": surrender_outcomes.duplicate(true),
	}
	if not _legacy_equipped_slots.is_empty():
		result["equipped_slots"] = _legacy_equipped_slots.duplicate(true)
	return result


func from_dict(data: Dictionary) -> bool:
	if not _validate_save_data(data):
		return false
	data = SaveMigrations.migrate_equipment_state(data)
	var inventory_data: Variant = data.get("inventory", {})
	if not inventory_data is Dictionary:
		return false
	# Deserialization removes the old bag before loading the new party. Those
	# removals are a restore operation, not gameplay unequips of the old resources.
	_restoring_inventory = true
	var inventory_loaded := inventory.deserialize(inventory_data)
	_restoring_inventory = false
	if not inventory_loaded:
		return false
	flags.clear()
	var raw_flags: Variant = data.get("flags", {})
	if raw_flags is Dictionary:
		for k in raw_flags:
			if k is String and k.length() <= 128:
				flags[k] = raw_flags[k]
	if data.has("world_seed"):
		world_seed = int(data["world_seed"])
	else:
		regenerate_world_seed()
	set_soul_meter_with_cause(float(data.get("soul_meter", 50.0)), "save:from_dict")
	# Additive key: a save from before the ledger read it back starts from the loaded value.
	soul_lowest = minf(float(data.get("soul_lowest", soul_meter)), soul_meter)
	# Additive key (#594): a save from before the routes has taken none.
	tree_lean = {}
	var saved_lean: Variant = data.get("tree_lean", {})
	if saved_lean is Dictionary:
		for tree: String in DomSideQuest.TREE_TAGS:
			if int(saved_lean.get(tree, 0)) > 0:
				tree_lean[tree] = int(saved_lean[tree])
	# Additive key (P2.4): a save from before the Soul log starts an empty one at the loaded value.
	soul_log = SoulLog.rows_from_save(data.get("soul_log", []))
	_soul_log_index = int(soul_log.back()["index"]) if not soul_log.is_empty() else 0
	gp = maxi(0, int(data.get("gp", DEFAULT_GP)))
	vendor_stock = data.get("vendor_stock", {}).duplicate(true)
	vendor_restock_cycles = data.get("vendor_restock_cycles", {}).duplicate(true)
	skills = data.get("skills", {}).duplicate(true)
	var_harmony = data.get("var_harmony", {}).duplicate(true)
	combat_knowledge = data.get("combat_knowledge", {}).duplicate(true)
	_legacy_equipped_slots = data.get("equipped_slots", {}).duplicate(true)
	# Additive key: absent when no journey is active and in saves from before world-map travel.
	travel_plan = data.get("travel_plan", {}).duplicate(true)
	# Additive key: absent in saves from before inspectable world containers.
	loot_containers = data.get("loot_containers", {}).duplicate(true)
	# Additive key (#612): absent in saves from before surrender; they start an empty record.
	surrender_outcomes = _surrender_rows_from_save(data.get("surrender_outcomes", []))
	party.clear()
	for row in data.get("party", []):
		party.append(PartyMember.from_dict(row))
	custom_recruits.clear()
	for row in data.get("custom_recruits", []):
		custom_recruits.append(PartyMember.from_dict(row))
	_equipment_items.clear()
	_sync_equipment_items()
	inventory_changed.emit()
	party_changed.emit()
	return true


func _validate_save_data(data: Dictionary) -> bool:
	if data.has("world_seed") and typeof(data["world_seed"]) != TYPE_INT:
		return false
	for key in [
		"flags",
		"skills",
		"var_harmony",
		"combat_knowledge",
		"inventory",
		"vendor_stock",
		"vendor_restock_cycles",
		"loot_containers",
		"equipped_slots",
	]:
		if data.has(key) and not data[key] is Dictionary:
			return false
	var saved_vendor_stock: Dictionary = data.get("vendor_stock", {})
	for vendor_id: Variant in saved_vendor_stock:
		if (
			not vendor_id is String
			or not StableIds.is_valid(StableIds.VENDOR, str(vendor_id))
			or not saved_vendor_stock[vendor_id] is Dictionary
		):
			return false
		for item_id: Variant in saved_vendor_stock[vendor_id]:
			var quantity: Variant = saved_vendor_stock[vendor_id][item_id]
			if (
				not item_id is String
				or not StableIds.is_valid(StableIds.ITEM, str(item_id))
				or typeof(quantity) != TYPE_INT
				or int(quantity) < 0
			):
				return false
	var saved_restock_cycles: Dictionary = data.get("vendor_restock_cycles", {})
	for vendor_id: Variant in saved_restock_cycles:
		if (
			not vendor_id is String
			or not StableIds.is_valid(StableIds.VENDOR, str(vendor_id))
			or typeof(saved_restock_cycles[vendor_id]) != TYPE_INT
			or int(saved_restock_cycles[vendor_id]) < 0
		):
			return false
	var saved_loot_containers: Dictionary = data.get("loot_containers", {})
	for container_id: Variant in saved_loot_containers:
		if not container_id is String or str(container_id).is_empty() or str(container_id).length() > 128:
			return false
		var container_state: Variant = saved_loot_containers[container_id]
		if container_state is Array:
			continue
		if (
			not container_state is Dictionary
			or not container_state.get("items", []) is Array
			or typeof(container_state.get("theft_recorded", false)) != TYPE_BOOL
		):
			return false
	if data.has("party") and not data["party"] is Array:
		return false
	if data.has("surrender_outcomes") and not data["surrender_outcomes"] is Array:
		return false
	for row: Variant in data.get("party", []):
		if not row is Dictionary:
			return false
	if data.has("custom_recruits") and not data["custom_recruits"] is Array:
		return false
	for row: Variant in data.get("custom_recruits", []):
		if not row is Dictionary:
			return false
	var harmony: Dictionary = data.get("var_harmony", {})
	for actor_id: Variant in harmony:
		# SECURITY ENHANCEMENT: Validate actor_id format/length using StableIds
		if not actor_id is String or (actor_id as String).length() > 64 or not StableIds.is_valid(StableIds.ACTOR, str(actor_id)):
			return false
		var value: Variant = harmony[actor_id]
		if typeof(value) != TYPE_INT or int(value) < -5 or int(value) > 5:
			return false
	var knowledge: Dictionary = data.get("combat_knowledge", {})
	for archetype_id: Variant in knowledge:
		var knowledge_row: Variant = knowledge[archetype_id]
		if (
			not archetype_id is String
			or not StableIds.is_valid(StableIds.ACTOR, str(archetype_id))
			or not knowledge_row is Dictionary
			or typeof(knowledge_row.get("encounters", 0)) != TYPE_INT
			or int(knowledge_row.get("encounters", 0)) < 0
			or not knowledge_row.get("weaknesses", []) is Array
		):
			return false
		for weakness_id: Variant in knowledge_row.get("weaknesses", []):
			if (
				not weakness_id is String
				or not StableIds.is_valid(StableIds.WORLD_FACT, str(weakness_id))
			):
				return false
	var skill_map: Dictionary = data.get("skills", {})
	for actor_id: Variant in skill_map:
		if (
			not actor_id is String
			or not StableIds.is_valid(StableIds.ACTOR, actor_id)
			or not skill_map[actor_id] is Dictionary
		):
			return false
		for skill_id: Variant in skill_map[actor_id]:
			var skill_data: Variant = skill_map[actor_id][skill_id]
			if (
				not skill_id is String
				or not StableIds.is_valid(StableIds.SKILL, skill_id)
				or not skill_data is Dictionary
			):
				return false
			if skill_data.has("percentage"):
				if typeof(skill_data["percentage"]) not in [TYPE_INT, TYPE_FLOAT] or float(skill_data["percentage"]) < 0.0 or float(skill_data["percentage"]) > 100.0:
					return false
			if skill_data.has("tier"):
				if not skill_data["tier"] is String or not _is_known_skill_tier(skill_data["tier"]):
					return false
			if skill_data.has("advancement_points_spent"):
				if typeof(skill_data["advancement_points_spent"]) != TYPE_INT or int(skill_data["advancement_points_spent"]) < 0:
					return false
	return true


func validate_save_data(data: Dictionary) -> bool:
	return _validate_save_data(data)
