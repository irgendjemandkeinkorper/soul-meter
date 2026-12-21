class_name ChargenData
extends RefCounted
## Character-creation tables (docs/architecture-chargen-dramgid.md §6–§7; canon: mono
## `04-world/systems/character-creation.md` + `ten-patron-classes.md`, read 2026-09-05).
##
## Stat ids come from DramgidSchema and class rows from ClassCatalog — this file holds
## only what is specific to creation: peoples, Backgrounds, Disciplines, likenesses and
## the pair rule. Nothing here re-states a formula: percentages come from
## SkillCheck.preview() on a ChargenBuild scratch member.

## Attribute constants, mirrored from the schema so existing callers keep one name.
const ATTRIBUTE_IDS: PackedStringArray = DramgidSchema.ATTRIBUTE_IDS
const ATTRIBUTE_FLOOR := DramgidSchema.ATTRIBUTE_FLOOR
const ATTRIBUTE_CAP := DramgidSchema.ATTRIBUTE_CAP
const ATTRIBUTE_BUDGET := DramgidSchema.ATTRIBUTE_BUDGET

## Chapter 1's production-scoped ancestries (character-creation.md "Soul Meter (CRPG) scope
## note") — 5 of the ~20 playable peoples. `leans` is informational: the canon ratifies that
## leanings are "nudges, not flat bonuses" and never quantifies the nudge, so no attribute
## delta is applied. The two traits that ARE mechanical in canon are data:
## `creation_bonus_points` (Vael: "extra skill point at creation") and `trained_skills`
## (Weftkin: "innate Weft-Sensing training" → sounding Trained).
## `trained_skills` is also each kit's Blood (owner item 53, 2026-12-02: Kaan Brace, Vaerin
## Recall, Kes'reth Undertone); the rest of the kit is `AncestryKits`. `culture_ids` lists the
## CULTURES a people picks from; the first is the default, and the Origin tab picks another.
const ANCESTRIES: Array[Dictionary] = [
	{"id": "vael", "name": "Vael", "leans": "Balanced", "lean_ids": [],
		"trait": "Extra skill point at creation (generalist).",
		"creation_bonus_points": 1, "trained_skills": [], "culture_ids": ["keepers", "marchers"]},
	{"id": "kaan", "name": "Kaan", "leans": "Muster / Grit", "lean_ids": ["muster", "grit"],
		"trait": "Vulnerable to Mozh-adjacent effects; resistant to physical Discord.",
		"creation_bonus_points": 0, "trained_skills": ["brace"], "culture_ids": []},
	{"id": "vaerin", "name": "Vaerin", "leans": "Reason / Intuition", "lean_ids": ["reason", "intuition"],
		"trait": "Access to the Fading resource regardless of class.",
		"creation_bonus_points": 0, "trained_skills": ["recall"], "culture_ids": []},
	{"id": "weftkin", "name": "Weftkin", "leans": "Intuition / Decorum", "lean_ids": ["intuition", "decorum"],
		"trait": "Innate Weft-Sensing training (Sounding starts Trained).",
		"creation_bonus_points": 0, "trained_skills": ["sounding"], "culture_ids": []},
	{"id": "kes-reth", "name": "Kes'reth", "leans": "Decorum / Grit", "lean_ids": ["decorum", "grit"],
		"trait": "Two cultures, two bodies: Mirror-Veil or Ash-Bound.",
		"creation_bonus_points": 0, "trained_skills": ["undertone"], "culture_ids": ["mirror-veil", "ash-bound"]},
]

## The cultures a people picks at creation (owner item 53, 2026-12-02). A Vael culture swaps
## the kit's Kin; a Kes'reth culture swaps its Signature and the body they are born in.
## `race` is the display string the member carries (the recruits' spelling).
const CULTURES: Array[Dictionary] = [
	{"id": "keepers", "ancestry_id": "vael", "name": "Keepers", "race": "Vael",
		"summary": "Ledger-Vael of Deivel Zeit. Grief admitted and written down: every family keeps a Name-Ledger."},
	{"id": "marchers", "ancestry_id": "vael", "name": "Marchers", "race": "Vael",
		"summary": "Solar Vael of Solmarch. Grief refused and garrisoned: no ledgers of the dead, only the held course."},
	{"id": "mirror-veil", "ancestry_id": "kes-reth", "name": "Mirror-Veil", "race": "Mirror-Veil Kes'reth",
		"summary": "Of Vervulling. Mirror-bodied, with a physiology of memory-recovery."},
	{"id": "ash-bound", "ancestry_id": "kes-reth", "name": "Ash-Bound", "race": "Ash-Bound Kes'reth",
		"summary": "Of Karrn-Vash. Heat-blood and engraving: defiance made flesh."},
]

## The five worked-example Backgrounds (character-creation.md). Skill packages are set
## Trained and are two of the member's three tag skills (owner 2026-12-21); `suggested_tag` is
## the free third tag RANDOMIZE, QUICK START and a fresh Background pick start from
## (PROVISIONAL, docs/design/character-build-2026-12-21.md §6); `feature` is metadata (not yet wired, same boundary as the canon's "expansion
## point"); the starting Mastery is a Root Note of the player's choice among the held
## elements (ChargenBuild.mastery_element).
const BACKGROUNDS: Array[Dictionary] = [
	{
		"id": "sarkhollow-scavenger", "name": "Sarkhollow Scavenger",
		"skills": ["recall", "unweave"], "suggested_tag": "varlore",
		"feature": "Advantage identifying relic function.",
		"mastery": "Root Note of choice",
	},
	{
		"id": "verlossen-miner", "name": "Verlossen Miner",
		"skills": ["strain", "wayfinding"], "suggested_tag": "brace",
		"feature": "Resistance to Feedback-tier Discord (mining-deep conditioning).",
		"mastery": "Root Note of choice",
	},
	{
		"id": "vervulling-kes-reth", "name": "Vervulling Kes'reth",
		"skills": ["sounding", "recall"], "suggested_tag": "undertone",
		"feature": "+1 Intuition-linked fizzle reduction inside city Gauge-net zones.",
		"mastery": "Root Note of choice",
	},
	{
		"id": "wintervast-rimewalker", "name": "Wintervast Rimewalker-adjacent",
		"skills": ["undertone", "recall"], "suggested_tag": "tread",
		"feature": "Immune to the first Dissonance hit per encounter (\"unbothered stillness\").",
		"mastery": "Root Note of choice",
	},
	{
		"id": "dom-storm-coast", "name": "Dom Storm-Coast",
		"skills": ["wayfinding", "slip"], "suggested_tag": "loose",
		"feature": "Bonus vs. Ofshütje-flavored environmental hazards.",
		"mastery": "Root Note of choice",
	},
]

## Combat Disciplines (ten-patron-classes.md §Combat Disciplines) — chosen before Patron
## ("a body moves before a god notices it"); no numeric baseline is ratified, so this is
## identity metadata plus the element each favours.
const DISCIPLINES: Array[Dictionary] = [
	{"id": "chordblade", "name": "Chordblade", "favours": "khor",
		"blurb": "Vanguard footwork, favouring Khor's tempo.",
		"verbs": "Advance, feint, close — reach and rhythm over weight."},
	{"id": "thamshaper", "name": "Thamshaper", "favours": "tham",
		"blurb": "The engineer's stance, favouring Tham's weight.",
		"verbs": "Hold, brace, raise — elevation and footing over speed."},
	{"id": "hushwarden", "name": "Hushwarden", "favours": "zhem",
		"blurb": "Denial and stillness, favouring Zhem's quiet.",
		"verbs": "Deny, still, wait — the field taxes every Song inside it, the warden's included."},
]

## The Ten Patron Classes — a view over ClassCatalog (the one definition).
const PATRONS: Array[Dictionary] = ClassCatalog.ALL

## The Wheel's five opposed (Clash) pairs — Major and Minor may never be an opposed pair
## (ten-patron-classes.md). Kept as a table for the wizard's live clash hint; the rule
## itself is ElementWheel.opposite().
const WHEEL_CLASH_PAIRS: Dictionary = {
	"sul": "vekh", "vekh": "sul",
	"vel": "mozh", "mozh": "vel",
	"luth": "khash", "khash": "luth",
	"khor": "zhem", "zhem": "khor",
	"tham": "zhur", "zhur": "tham",
}

## Portrait choices for the likeness grid. Reuses existing dedicated crowd-figure
## art (globals/unit_art.gd FALLBACK_POOL) rather than adding new content.
const LIKENESS_UNIT_IDS: PackedStringArray = [
	"crowd-acolyte-a", "crowd-guard-a", "crowd-merchant-a", "crowd-laborer-a",
]

## Painterly likeness plates (Wave S art lane, 2 per ratified ancestry) at
## assets/generated/portraits/player/<id>.png. `unit` names the existing crowd
## field sprite that stands in wherever a plate is missing.
const LIKENESSES: Array[Dictionary] = [
	{"id": "likeness_01", "label": "Vael Ledger Courier", "unit": "crowd-acolyte-a"},
	{"id": "likeness_02", "label": "Vael Hospice Wayfarer", "unit": "crowd-merchant-b"},
	{"id": "likeness_03", "label": "Kaan Deep-Forge Mason", "unit": "crowd-laborer-a"},
	{"id": "likeness_04", "label": "Kaan Liftwright", "unit": "crowd-laborer-b"},
	{"id": "likeness_05", "label": "Vaerin Field Archivist", "unit": "crowd-acolyte-b"},
	{"id": "likeness_06", "label": "Vaerin Canopy Surveyor", "unit": "crowd-dockworker-a"},
	{"id": "likeness_07", "label": "Weftkin Loam-Tender", "unit": "crowd-dockworker-b"},
	{"id": "likeness_08", "label": "Weftkin Road Cultivator", "unit": "crowd-merchant-a"},
	{"id": "likeness_09", "label": "Mirror-Veil Mirrorwright", "unit": "crowd-guard-a"},
	{"id": "likeness_10", "label": "Mirror-Veil Canal Craftswoman", "unit": "crowd-guard-b"},
]


static func likeness_by_id(id: String) -> Dictionary:
	for entry: Dictionary in LIKENESSES:
		if str(entry.get("id", "")) == id:
			return entry
	return {}


static func likeness_fallback_unit(id: String) -> String:
	var entry := likeness_by_id(id)
	# Pre-gallery likeness ids WERE unit ids; keep them resolving as themselves.
	return str(entry.get("unit", "")) if not entry.is_empty() else id


static func attribute_label(id: String) -> String:
	return DramgidSchema.attribute_label(id)


static func attribute_hint(id: String) -> String:
	return str(DramgidSchema.ATTRIBUTES.get(id, {}).get("governs", ""))


static func background_by_id(id: String) -> Dictionary:
	for entry in BACKGROUNDS:
		if entry["id"] == id:
			return entry
	return {}


## Tag skills (owner 2026-12-21, character-build §3): the Background's two plus one free pick.
const FREE_TAGS := 1


## A skill the player may tag freely: any field or arms skill. Tones follow the class and SR9.
static func is_taggable(skill_id: String) -> bool:
	return DramgidSchema.is_skill(skill_id) and not DramgidSchema.is_tone_skill(skill_id)


## The Background's Trained skills — the tags every member of that Background holds. Empty for
## an unknown Background (an authored companion's free-text history).
static func background_tags(background_id: String) -> PackedStringArray:
	var result := PackedStringArray()
	for skill_id: Variant in background_by_id(background_id).get("skills", []):
		if not result.has(str(skill_id)):
			result.append(str(skill_id))
	return result


## A saved tag list kept to known, taggable, unique skills. A Background skill that is a tone
## would never appear; anything unknown is dropped so a hand-edited save still loads.
static func sanitized_tags(raw: Variant) -> PackedStringArray:
	var result := PackedStringArray()
	if raw is Array or raw is PackedStringArray:
		for entry: Variant in raw:
			if entry is String and is_taggable(entry) and not result.has(entry):
				result.append(entry)
	return result


static func ancestry_by_id(id: String) -> Dictionary:
	for entry in ANCESTRIES:
		if entry["id"] == id:
			return entry
	return {}


static func culture_by_id(id: String) -> Dictionary:
	for entry in CULTURES:
		if entry["id"] == id:
			return entry
	return {}


## The culture ids a people picks from, in table order (empty for a people with none).
static func culture_ids_for(ancestry_id: String) -> PackedStringArray:
	var ids := PackedStringArray()
	for culture_id: Variant in ancestry_by_id(ancestry_id).get("culture_ids", []):
		ids.append(str(culture_id))
	return ids


static func discipline_by_id(id: String) -> Dictionary:
	for entry in DISCIPLINES:
		if entry["id"] == id:
			return entry
	return {}


static func patron_by_id(id: String) -> Dictionary:
	return ClassCatalog.by_id(id)


static func governing_attribute(skill_id: String) -> String:
	if DramgidSchema.is_skill(skill_id):
		return DramgidSchema.governing_attribute(skill_id)
	# Transitional legacy ids resolve through the service's merged definitions.
	return str(SkillCheckService.SKILL_DEFINITIONS.get(skill_id, {}).get("attribute", ""))


## True if `attributes` is a complete, in-budget point-buy: all seven ids present, each
## within [floor, cap], summing to exactly the budget (DramgidSchema owns the rule).
static func is_valid_point_buy(attributes: Dictionary) -> bool:
	var normalized: Dictionary = {}
	for id in attributes.keys():
		var value: Variant = attributes[id]
		if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
			return false
		normalized[str(id)] = int(value)
	return DramgidSchema.is_valid_attribute_allocation(normalized)


static func remaining_points(attributes: Dictionary) -> int:
	var total := 0
	for id in ATTRIBUTE_IDS:
		total += int(attributes.get(id, ATTRIBUTE_FLOOR))
	return ATTRIBUTE_BUDGET - total


## True if a Major/Minor element pick is legal (never an opposed Clash pair; a
## character may leave either unset).
static func is_valid_element_pair(major_id: String, minor_id: String) -> bool:
	if major_id.is_empty() or minor_id.is_empty():
		return true
	if major_id == minor_id:
		return false
	return String(ElementWheel.opposite(major_id)) != minor_id


## Default (floor-value) attribute map, used to seed a fresh chargen session.
static func default_attributes() -> Dictionary:
	return DramgidSchema.default_attributes()
