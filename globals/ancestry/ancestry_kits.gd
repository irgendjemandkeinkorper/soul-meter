class_name AncestryKits
extends RefCounted
## Ancestry Inheritances: the racial kit each people carries
## (`docs/design/ancestry-inheritances-2026-12-01.md`, owner item 53, ratified 2026-12-02).
##
## A kit has four parts. **Signature** is one once-per-battle action (wired with the racial
## action slot, not here). **Blood** is one skill that starts Trained; it lives in
## `ChargenData.ANCESTRIES.trained_skills`, the hook chargen already reads, and
## `blood_skills()` reads it from there. **Pattern** is an attunement (a caster-side fizzle
## relief, never a target-side `element_id`) plus one body quirk. **Kin** is one faction
## prior written to Reputation when the player character is created.
##
## Only the five Chapter 1 peoples have kits. The other fifteen kits stay PROPOSAL until
## owner item 53 rules them, so a Ghorr, Orthos or Snarlin member has an ancestry id and no
## kit. Every number is TUNABLE (Phase 0 convention); the shape of a kit is ratified.

## The kit table. A culture's row (`cultures`) overrides the same keys of its people's row.
## `fizzle_relief`: element id → percentage points off that element's fizzle ("*" = every
## element). `imposition_rounds`: imposition id → change to its duration. `imposition_damage`:
## imposition id → multiplier on its damage ticks. `kin_priors`: vault faction id → delta.
const KITS: Dictionary = {
	"vael": {
		"signature": "noles_tense",
		"attunement": "",
		"pattern": "even_temper",
		"fizzle_relief": {"*": 3.0},
		# Vael Kin comes only from the culture: a Vael with none writes no prior.
		"cultures": {
			"keepers": {"kin_priors": {"hospice-chain": 10.0}, "kin_cause": "Born a Vael of the Keepers"},
			"marchers": {"kin_priors": {"solar-legature": 10.0}, "kin_cause": "Born a Vael of the Marchers"},
		},
	},
	"kaan": {
		"signature": "settle",
		"attunement": "tham",
		"pattern": "stone_fused",
		"fizzle_relief": {"tham": 5.0},
		# Canon: "resistant to physical Discord, vulnerable to Mozh-adjacent effects". Only
		# Burning exists in combat today; the Weighted and Decaying rows apply when they land.
		"imposition_rounds": {"weighted": -1, "burning": -1, "decaying": 1},
		"kin_priors": {"shattersteel-concord": 10.0},
		"kin_cause": "Born Kaan",
	},
	"vaerin": {
		"signature": "greed_for_truth",
		"attunement": "sul",
		"pattern": "the_fading",
		"fizzle_relief": {"sul": 5.0},
		"kin_priors": {"circle-of-readers": 10.0},
		"kin_cause": "Born Vaerin",
	},
	"weftkin": {
		"signature": "palm_to_soil",
		"attunement": "mozh",
		"pattern": "the_table",
		"fizzle_relief": {"mozh": 5.0},
		"breath_on_nearby_fall": {"radius": 3, "amount": 1},
		"kin_priors": {"ssae-seeders": 10.0},
		"kin_cause": "Born Weftkin",
	},
	"kes-reth": {
		"signature": "",
		"attunement": "khash",
		"pattern": "heat_blood",
		"fizzle_relief": {"khash": 5.0},
		"imposition_damage": {"burning": 0.5},
		"kin_priors": {"ledger-party": 10.0, "the-restoration": -10.0},
		"kin_cause": "Born Kes'reth",
		"cultures": {
			"mirror-veil": {"signature": "mirrored_scars"},
			"ash-bound": {"signature": "cinder_ink"},
		},
	},
}

## Vault people ids by the words a `race` string uses. Pre-kit saves and the authored
## recruits carry only a display string ("Ash-Bound Kes'reth", "Kaan Deepkin"); this reads the
## people and culture back out of it. A string with no known word stays unresolved, never
## guessed: "Human" is a Vael alias in the vault, but no member carries it outside tests.
const PEOPLE_WORDS: Dictionary = {
	"vael": "vael", "kaan": "kaan", "vaerin": "vaerin", "weftkin": "weftkin",
	"kes'reth": "kes-reth", "ghorr": "ghorr", "fiel": "fiel", "shimari": "shimari",
	"orthos": "orthos", "lunari": "lunari", "naolune": "naolune", "n'khalu": "nkhalu",
	"snarlin": "snarlin", "thysari": "thysari", "velbrass": "velbrass", "zindari": "zindari",
	"khurnathi": "khurnathi", "dwermo": "dwermo", "giant": "giants", "goliath": "giants",
	"dragon": "dragons",
}
const CULTURE_WORDS: Dictionary = {
	"keepers": "keepers", "marchers": "marchers",
	"mirror-veil": "mirror-veil", "ash-bound": "ash-bound",
}


## The merged kit for a people and culture: the people's row with the culture's keys on top.
## Empty when the people has no ratified kit.
static func kit_for(ancestry_id: String, culture_id: String = "") -> Dictionary:
	var base: Dictionary = KITS.get(ancestry_id, {})
	if base.is_empty():
		return {}
	var kit := base.duplicate(true)
	kit.erase("cultures")
	var cultures: Dictionary = base.get("cultures", {})
	if cultures.has(culture_id):
		var culture: Dictionary = cultures[culture_id]
		for key: String in culture:
			kit[key] = (culture[key] as Variant)
	return kit


static func member_kit(member: PartyMember) -> Dictionary:
	if member == null:
		return {}
	return kit_for(member.ancestry_id, member.culture_id)


static func actor_kit(actor: BattleActor) -> Dictionary:
	return {} if actor == null else member_kit(actor.source_member)


## `{"ancestry_id", "culture_id"}` read out of a race display string; empty strings when the
## string names no known people or culture.
static func infer_from_race(race: String) -> Dictionary:
	var result := {"ancestry_id": "", "culture_id": ""}
	var words := race.to_lower().replace("(", " ").replace(")", " ").split(" ", false)
	for word: String in words:
		if result["ancestry_id"] == "" and PEOPLE_WORDS.has(word):
			result["ancestry_id"] = PEOPLE_WORDS[word]
		if result["culture_id"] == "" and CULTURE_WORDS.has(word):
			result["culture_id"] = CULTURE_WORDS[word]
	return result


## The Blood skills of a people: the ones its chargen row sets Trained.
static func blood_skills(ancestry_id: String) -> PackedStringArray:
	var skills := PackedStringArray()
	for skill_id: Variant in ChargenData.ancestry_by_id(ancestry_id).get("trained_skills", []):
		skills.append(str(skill_id))
	return skills


## Writes a people's Blood into a member's tiers. It never lowers a tier the member already
## holds, so it is safe on authored recruits and on members loaded from older saves.
static func apply_blood(member: PartyMember) -> void:
	if member == null:
		return
	for skill_id: String in blood_skills(member.ancestry_id):
		if str(member.skill_tiers.get(skill_id, "untrained")).to_lower() == "untrained":
			member.skill_tiers[skill_id] = "trained"


## Percentage points the caster's ancestry takes off a working's fizzle (Pattern
## attunement). The attuned element counts once if it is anywhere in the composition; a "*"
## row (Vael's Even Temper) counts for every working. PROVISIONAL reading for chords.
static func fizzle_relief(member: PartyMember, elements: Array) -> float:
	var relief: Dictionary = member_kit(member).get("fizzle_relief", {})
	if relief.is_empty():
		return 0.0
	var best := float(relief.get("*", 0.0))
	for element: Variant in elements:
		best = maxf(best, float(relief.get(String(element), 0.0)))
	return best


## Change to an imposition's duration on this actor (Kaan: Burning one tick shorter).
static func imposition_rounds_delta(actor: BattleActor, imposition_id: String) -> int:
	var rows: Dictionary = actor_kit(actor).get("imposition_rounds", {})
	return int(rows.get(imposition_id, 0))


## An imposition's damage tick on this actor after its ancestry (Kes'reth: Burning halved,
## rounded down, at least 1).
static func imposition_damage(actor: BattleActor, imposition_id: String, base_damage: int) -> int:
	var rows: Dictionary = actor_kit(actor).get("imposition_damage", {})
	if not rows.has(imposition_id) or base_damage <= 0:
		return base_damage
	return maxi(floori(base_damage * float(rows[imposition_id])), 1)


## Weftkin's The Table: `{"radius", "amount"}` when this actor regains Breath as creatures
## fall nearby; empty otherwise.
static func breath_on_nearby_fall(actor: BattleActor) -> Dictionary:
	return (actor_kit(actor).get("breath_on_nearby_fall", {}) as Dictionary).duplicate()


## Kin: the faction priors a newly created player character brings. Written once, through
## Reputation's single append API, and never twice for the same cause.
static func record_kin_priors(member: PartyMember, reputation: Node) -> int:
	if member == null or reputation == null:
		return 0
	var kit := member_kit(member)
	var priors: Dictionary = kit.get("kin_priors", {})
	var cause := str(kit.get("kin_cause", ""))
	var written := 0
	for faction: String in priors:
		var already := false
		for event: ReputationEvent in reputation.events_for(faction):
			if event.cause == cause:
				already = true
				break
		if already:
			continue
		reputation.record("player", faction, float(priors[faction]), cause)
		written += 1
	return written
