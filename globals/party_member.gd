class_name PartyMember
extends Resource
## One member of the player's party. Instanced in code for now (GameState seeds demo data).

## PROVISIONAL base-tier pool from docs/casting-economy.md; keep this value aligned
## with that numeric sweep until class-tier Breath values are ratified.
const DEFAULT_BREATH_MAX := 15
const EQUIPMENT_DATA: JSON = preload("res://data/generated/gloot_prototree.json")

@export var id: String = ""
@export var display_name: String = "Unnamed"
@export var epithet: String = ""
@export var race: String = ""
@export var char_class: String = ""

## Character-creation identity fields (#98/#129, ratified against
## dramgid-vault `systems/character-creation.md` + `systems/ten-patron-classes.md`).
## `race` above doubles as the ancestry id/name (kept for save/back-compat with the
## existing recruit roster); the rest are new. All default empty for the existing
## hand-authored recruits and for `PartyMember.new()` in tests — only chargen-built
## members populate them.
@export var discipline: String = ""
@export var patron: String = ""
## Ancestry Inheritances (owner item 53, `AncestryKits`): the vault people id ("kes-reth") and
## its culture ("ash-bound"), which `race` above only spells for display. Chargen and the
## authored recruits set them; a save from before them reads them back out of `race`.
@export var ancestry_id: String = ""
@export var culture_id: String = ""
## Vaerin's The Fading (owner item 53): Shelved Years, the archive-life a Vaerin may spend in
## place of Soul when a working overreaches. Zero for every other people.
@export var shelved_years: int = 0
## Lore-vault entity id (dramgid-vault characters/<id>.md). Empty = no canon entry yet.
## An authored recruit must name one (`vault_id_refusal`); it is never generated or renamed.
@export var vault_id: String = ""
@export var background: String = ""
@export var flaw: String = ""
@export var starting_mastery: String = ""
@export var major_element: String = ""
@export var minor_element: String = ""
## Class id ("ironbrand") — `patron` above holds the deity DISPLAY name ("Kero"), the
## roster/registry vocabulary (docs/architecture-chargen-dramgid.md §6.3, ruling R4).
@export var class_id: String = ""
## The ARMS skill the class Kit trains, and the Kit weapon prototype id once Pandora seeds
## it (F3a-5). Combat resolves equipment → Kit → bare hands in F3c.
@export var kit_weapon_skill: String = ""
@export var kit_weapon: String = ""
## Wheel element of the Background's "Root Note of choice" Mastery (empty = none yet).
@export var mastery_element: String = ""

@export var level: int = 1
@export var xp: int = 0
## Unspent point-buy advancement points (#98, D3; granted by story milestones —
## see GameState.grant_milestone_level and globals/advancement.gd).
@export var advancement_points: int = 0
## Perk ids picked at levels 2 / 4 / 6 (#285, `PerkCatalog`). Empty by default, so a save from
## before perks loads unchanged and the member simply has picks waiting.
@export var perk_ids: PackedStringArray = PackedStringArray()
## #285 slice 4: what a perk carries from one battle into the next (Kept Focus: {"clarity": 1},
## Carried Lesson: {"tokens": 1}). Written at battle end, consumed at the next battle's start.
@export var carried_resource: Dictionary = {}
## Traits picked at creation (`CharacterTraits`, owner 2026-12-21): zero to two, permanent for the
## chapter. Empty by default, so every save from before traits loads with none.
@export var traits: PackedStringArray = PackedStringArray()
## Tag skills (owner 2026-12-21): the Background's two Trained skills plus one free field or arms
## pick. A tagged skill's +5% step costs half, rounded up (`Advancement.step_cost`). A save from
## before tags reads its Background's two skills back in `from_dict`.
@export var tagged_skills: PackedStringArray = PackedStringArray()
@export var hp: int = 10
@export var max_hp: int = 10
@export var breath: int = DEFAULT_BREATH_MAX
@export var breath_max: int = DEFAULT_BREATH_MAX
@export var attack: int = 5
@export var defense: int = 2
## Rail slot -> item prototype id. Base attack/defense above never include equipment.
@export var equipped_slots: Dictionary = {}
@export_multiline var bio: String = ""
@export var portrait: Texture2D

## Governing attributes and advancement contributions for the twelve ratified
## skills. Keys are lower-case canonical ids; SkillCheck owns the derivation.
@export var attributes: Dictionary = {}
@export var skill_percentages: Dictionary = {}
@export var skill_tiers: Dictionary = {}

## Tavern recruitment gates (see ui/screens/tavern.gd and globals/renown.gd).
## 0 means "open to anyone" — most candidates leave these at the default.
@export var min_reputation: float = 0.0
@export var min_infamy: float = 0.0
## Serious location injuries that persist until treated (called-shots task 9). Keyed by
## location id; each value is a CombatInjury record. Mirrored into BattleActor for combat and
## written back by Battle at every finish. Ordinary HP care never touches this.
@export var injuries: Dictionary = {}
## PROVISIONAL (called-shots balance pass, 2026-09-20): every recruitable member is a
## humanoid, so party members expose the humanoid silhouette until per-character anatomy is
## authored in canon. Optional in saves: an absent key loads this default, never nothing,
## because a party with no anatomy can never be aimed at and the enemy AI stays inert.
const HUMANOID_ANATOMY: Dictionary = {
	"torso": {"display_name": "Torso", "exposed": true, "hidden_by_cover": true},
	"arm": {"display_name": "Arm", "exposed": true, "hidden_by_cover": false},
	"leg": {"display_name": "Leg", "exposed": true, "hidden_by_cover": true},
	"head": {"display_name": "Head", "exposed": true, "hidden_by_cover": false},
	"throat": {"display_name": "Throat", "exposed": true, "hidden_by_cover": false},
}
@export var anatomy: Dictionary = HUMANOID_ANATOMY.duplicate(true)


func to_dict() -> Dictionary:
	return {
		"id": id,
		"display_name": display_name,
		"epithet": epithet,
		"race": race,
		"ancestry_id": ancestry_id,
		"culture_id": culture_id,
		"shelved_years": shelved_years,
		"char_class": char_class,
		"discipline": discipline,
		"patron": patron,
		"background": background,
		"flaw": flaw,
		"starting_mastery": starting_mastery,
		"major_element": major_element,
		"minor_element": minor_element,
		"class_id": class_id,
		"kit_weapon_skill": kit_weapon_skill,
		"kit_weapon": kit_weapon,
		"mastery_element": mastery_element,
		"level": level,
		"xp": xp,
		"advancement_points": advancement_points,
		"perk_ids": Array(perk_ids),
		"carried_resource": carried_resource.duplicate(true),
		"traits": Array(traits),
		"tagged_skills": Array(tagged_skills),
		"hp": hp,
		"max_hp": max_hp,
		"breath": breath,
		"breath_max": breath_max,
		"attack": attack,
		"defense": defense,
		"equipped_slots": equipped_slots.duplicate(true),
		"bio": bio,
		"portrait_path": portrait.resource_path if portrait else "",
		"attributes": attributes.duplicate(true),
		"skill_percentages": skill_percentages.duplicate(true),
		"skill_tiers": skill_tiers.duplicate(true),
		"min_reputation": min_reputation,
		"min_infamy": min_infamy,
		"injuries": injuries.duplicate(true),
		"anatomy": anatomy.duplicate(true),
	}


static func from_dict(data: Dictionary) -> PartyMember:
	var member := PartyMember.new()
	member.id = str(data.get("id", ""))
	member.display_name = str(data.get("display_name", "Unnamed"))
	member.epithet = str(data.get("epithet", ""))
	member.race = str(data.get("race", ""))
	member.char_class = str(data.get("char_class", ""))
	member.discipline = str(data.get("discipline", ""))
	member.patron = str(data.get("patron", ""))
	member.background = str(data.get("background", ""))
	member.flaw = str(data.get("flaw", ""))
	member.starting_mastery = str(data.get("starting_mastery", ""))
	member.major_element = str(data.get("major_element", ""))
	member.minor_element = str(data.get("minor_element", ""))
	member.class_id = str(data.get("class_id", ""))
	member.kit_weapon_skill = str(data.get("kit_weapon_skill", ""))
	member.kit_weapon = str(data.get("kit_weapon", ""))
	member.mastery_element = str(data.get("mastery_element", ""))
	member.level = int(data.get("level", 1))
	member.xp = maxi(int(data.get("xp", 0)), 0)
	member.advancement_points = maxi(int(data.get("advancement_points", 0)), 0)
	var saved_perks: Variant = data.get("perk_ids", [])
	if saved_perks is Array or saved_perks is PackedStringArray:
		for perk_id: Variant in saved_perks:
			if perk_id is String and not (perk_id as String).is_empty():
				member.perk_ids.append(perk_id)
	var carried: Variant = data.get("carried_resource", {})
	if carried is Dictionary:
		member.carried_resource = (carried as Dictionary).duplicate(true)
	member.traits = CharacterTraits.sanitized(data.get("traits", []))
	if data.has("tagged_skills"):
		member.tagged_skills = ChargenData.sanitized_tags(data.get("tagged_skills", []))
	else:
		# A member saved before tag skills: its Background's two Trained skills are its tags.
		member.tagged_skills = ChargenData.background_tags(member.background)
	member.hp = int(data.get("hp", 10))
	member.max_hp = int(data.get("max_hp", 10))
	member.breath_max = maxi(int(data.get("breath_max", DEFAULT_BREATH_MAX)), 0)
	member.breath = clampi(int(data.get("breath", member.breath_max)), 0, member.breath_max)
	member.attack = int(data.get("attack", 5))
	member.defense = int(data.get("defense", 2))
	member.equipped_slots = _dictionary_from_save(data.get("equipped_slots", {}))
	member.bio = str(data.get("bio", ""))
	member.attributes = _dictionary_from_save(data.get("attributes", {}))
	member.skill_percentages = _dictionary_from_save(data.get("skill_percentages", {}))
	member.skill_tiers = _dictionary_from_save(data.get("skill_tiers", {}))
	var portrait_path := str(data.get("portrait_path", ""))
	if not portrait_path.is_empty() and portrait_path.begins_with("res://") and not ".." in portrait_path:
		# SECURITY: Prevent arbitrary resource loading vulnerability.
		# A maliciously crafted save file could specify a .gd script, .tscn scene,
		# or .tres resource file with executable code, which gets parsed/run during load().
		# We restrict paths to res://, deny traversal (..), check that the file exists,
		# and restrict the file extension to safe texture/image extensions before loading.
		var ext := portrait_path.get_extension().to_lower()
		# Portrait paths are authored as source image resources by the game. Godot's
		# .import metadata and .ctex cache files are generated implementation details,
		# not portrait paths emitted by PartyMember.to_dict(), so they stay rejected.
		if ext in ["png", "jpg", "jpeg", "svg", "webp", "tga"]:
			if ResourceLoader.exists(portrait_path):
				var res = load(portrait_path)
				if res is Texture2D:
					member.portrait = res
	member.min_reputation = float(data.get("min_reputation", 0.0))
	member.min_infamy = float(data.get("min_infamy", 0.0))
	member.injuries = CombatInjury.records_from_save(data.get("injuries", {}))
	var saved_anatomy: Variant = data.get("anatomy", null)
	member.anatomy = (saved_anatomy as Dictionary).duplicate(true) if saved_anatomy is Dictionary \
		else HUMANOID_ANATOMY.duplicate(true)
	if data.has("ancestry_id"):
		member.ancestry_id = str(data.get("ancestry_id", ""))
		member.culture_id = str(data.get("culture_id", ""))
	else:
		# A member saved before the kits: read the people out of `race`.
		var inferred := AncestryKits.infer_from_race(member.race)
		member.ancestry_id = str(inferred["ancestry_id"])
		member.culture_id = str(inferred["culture_id"])
	# The Blood skill its people starts Trained. A member saved before its people had a kit (a
	# companion saved before 2026-12-06) gains it here; it never lowers a held tier.
	AncestryKits.apply_blood(member)
	if data.has("shelved_years"):
		member.shelved_years = maxi(int(data.get("shelved_years", 0)), 0)
	else:
		AncestryKits.apply_pattern_start(member)
	return member


## The sole equipment-to-combat read path. Missing/unknown items are neutral, and
## duplicate references in a legacy/malformed member record cannot count twice.
func equipment_bonus() -> Dictionary:
	var bonus: Dictionary = {"attack": 0, "defense": 0}
	var counted: Dictionary = {}
	for value: Variant in equipped_slots.values():
		if not value is String or counted.has(value):
			continue
		counted[value] = true
		var item: Dictionary = EQUIPMENT_DATA.data.get(value, {})
		bonus["attack"] += int(item.get("attack_bonus", 0))
		bonus["defense"] += int(item.get("defense_bonus", 0))
	return bonus


## Reads a DRAMGID attribute. Until save schema 8 rewrites every row, a member may carry
## legacy keys ("forge") while a caller asks for the DRAMGID id ("muster"), or the reverse
## (a legacy dialogue check against a chargen-built member) — both answer through
## DramgidSchema.ATTRIBUTE_RENAMES.
func attribute_value(attribute_id: StringName) -> int:
	var key := String(attribute_id)
	if attributes.has(key):
		return int(attributes[key])
	if attributes.has(attribute_id):
		return int(attributes[attribute_id])
	var canonical := DramgidSchema.canonical_attribute_id(key)
	if not canonical.is_empty() and canonical != key and attributes.has(canonical):
		return int(attributes[canonical])
	var legacy := DramgidSchema.legacy_attribute_id(key)
	if not legacy.is_empty() and attributes.has(legacy):
		return int(attributes[legacy])
	return 0


## vault_id validation hook (architecture-in-game-editor §4.3.1, E5.1 / #347). Pure: the caller
## supplies the lore vault's character ids (id → name) — Weftlumin reads them from
## `dramgid-vault/index.json`, production never does. Returns "" when `candidate` names a vault
## character, otherwise why it does not. An empty id map refuses: an unchecked id is not a valid
## one. Nothing here generates or derives an id.
static func vault_id_refusal(candidate: String, vault_character_ids: Dictionary) -> String:
	if candidate.is_empty():
		return "A recruit must name its lore-vault character (vault_id); it is never generated."
	for character: String in candidate:
		if not character in "abcdefghijklmnopqrstuvwxyz0123456789-":
			return "vault_id '%s' is not a vault id (lower-case letters, digits and '-')." % candidate
	if vault_character_ids.is_empty():
		return "The lore-vault index is unavailable, so vault_id '%s' cannot be checked." % candidate
	if not vault_character_ids.has(candidate):
		return "vault_id '%s' is not a character in the lore-vault index." % candidate
	return ""


static func _dictionary_from_save(value: Variant) -> Dictionary:
	return value.duplicate(true) if value is Dictionary else {}
