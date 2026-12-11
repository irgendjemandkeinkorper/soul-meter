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
## The five Chapter 1 peoples have kits, and so do the peoples of the three Chapter 1
## companions (Ghorr, Orthos, Snarlin; ratified 2026-12-06). Their Blood has no chargen row,
## so the kit row carries it (`blood`). Kin is the player character's alone: a companion's
## people write no prior and its sheet shows no Kin row. The other twelve kits stay PROPOSAL.
## Every number is TUNABLE (Phase 0 convention); the shape of a kit is ratified.

## The kit table. A culture's row (`cultures`) overrides the same keys of its people's row.
## `fizzle_relief`: element id → percentage points off that element's fizzle ("*" = every
## element). `imposition_rounds`: imposition id → change to its duration. `imposition_damage`:
## imposition id → multiplier on its damage ticks. `kin_priors`: vault faction id → delta.
## `blood`: Blood skills for a people with no chargen row. `check_modifiers`: attribute id →
## points on every skill check that attribute reads. `overreach_discount`: the share of Soul
## the first overreach each battle does not cost. `enemy_tempo_held`: enemy effects cannot
## lower this combatant's Tempo. `first_injury_negated`: the first Injury each battle is not
## taken.
const KITS: Dictionary = {
	"vael": {
		"signature": "noles_tense",
		"attunement": "",
		"pattern": "even_temper",
		"pattern_name": "Even Temper",
		"pattern_text": "No element favoured: every working fizzles 3 less.",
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
		"pattern_name": "Stone-Fused",
		"pattern_text": "Tham workings fizzle 5 less. Burning and Weighted end sooner on you; Decaying lasts longer.",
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
		"pattern_name": "The Fading",
		"pattern_text": "Sul workings fizzle 5 less. Once a battle, a Shelved Year pays an overreach instead of Soul.",
		"fizzle_relief": {"sul": 5.0},
		"shelved_years": {"start": 3, "max": 5},
		"kin_priors": {"circle-of-readers": 10.0},
		"kin_cause": "Born Vaerin",
	},
	"weftkin": {
		"signature": "palm_to_soil",
		"attunement": "mozh",
		"pattern": "the_table",
		"pattern_name": "The Table",
		"pattern_text": "Mozh workings fizzle 5 less. Regain 1 Breath when a creature falls within 3, once a round.",
		"fizzle_relief": {"mozh": 5.0},
		"breath_on_nearby_fall": {"radius": 3, "amount": 1},
		"kin_priors": {"ssae-seeders": 10.0},
		"kin_cause": "Born Weftkin",
	},
	"kes-reth": {
		"signature": "",
		"attunement": "khash",
		"pattern": "heat_blood",
		"pattern_name": "Heat-Blood",
		"pattern_text": "Khash workings fizzle 5 less. Burning deals you half damage.",
		"fizzle_relief": {"khash": 5.0},
		"imposition_damage": {"burning": 0.5},
		"kin_priors": {"ledger-party": 10.0, "the-restoration": -10.0},
		"kin_cause": "Born Kes'reth",
		"cultures": {
			"mirror-veil": {"signature": "mirrored_scars"},
			"ash-bound": {"signature": "cinder_ink"},
		},
	},
	# The Chapter 1 companions' peoples (owner item 53, 2026-12-06). Canon also gives the Ghorr
	# bonus carry; that needs a grid-inventory rule nobody has ruled, so it is not built.
	"ghorr": {
		"signature": "hold_the_door",
		"attunement": "khash",
		"pattern": "scar_banked",
		"pattern_name": "Scar-Banked",
		"pattern_text": "Khash workings fizzle 5 less. Your first overreach each battle costs 25% less Soul.",
		"fizzle_relief": {"khash": 5.0},
		"overreach_discount": 0.25,
		"blood": ["strain"],
		"check_modifiers": {"alacrity": -10.0},
		"kin_priors": {"ironbrand-sentinels": 10.0},
		"kin_cause": "Born Ghorr",
	},
	"orthos": {
		"signature": "double_tap",
		"attunement": "zhem",
		"pattern": "steady_pulse",
		"pattern_name": "Steady Pulse",
		"pattern_text": "Zhem workings fizzle 5 less. Enemy effects can't lower your Tempo.",
		"fizzle_relief": {"zhem": 5.0},
		"enemy_tempo_held": true,
		"blood": ["vantage"],
		"kin_priors": {"the-registry": 10.0},
		"kin_cause": "Born Orthos",
	},
	# Snarlin Kin (Worn Face) is a creation choice and dialogue tags, not a prior: no row.
	"snarlin": {
		"signature": "another_face",
		"attunement": "vekh",
		"pattern": "the_shape_that_survives",
		"pattern_name": "The Shape That Survives",
		"pattern_text": "Vekh workings fizzle 5 less. The first Injury you'd take each battle is negated.",
		"fizzle_relief": {"vekh": 5.0},
		"first_injury_negated": true,
		"blood": ["falsetto"],
	},
}

## Signature ids, as a command's `CombatAction.ancestry_signature` names them.
const SIGNATURE_NOLES_TENSE := &"noles_tense"
const SIGNATURE_SETTLE := &"settle"
const SIGNATURE_GREED_FOR_TRUTH := &"greed_for_truth"
const SIGNATURE_PALM_TO_SOIL := &"palm_to_soil"
const SIGNATURE_MIRRORED_SCARS := &"mirrored_scars"
const SIGNATURE_CINDER_INK := &"cinder_ink"
const SIGNATURE_HOLD_THE_DOOR := &"hold_the_door"
const SIGNATURE_DOUBLE_TAP := &"double_tap"
const SIGNATURE_ANOTHER_FACE := &"another_face"
## Signature numbers (TUNABLE): Settle's defense, Greed for Truth's to-hit, Palm to Soil's
## radius in authored tiles (`GridMetric.reach` converts it on hexes).
const SETTLE_DEFENSE := 4
const GREED_TO_HIT := 10
const PALM_RADIUS := 6
## Double-Tap under charge time (2026-12-06, PROVISIONAL): the Orthos's next turn comes this
## much charge sooner. Another Face: enemies farther than this many authored tiles cannot
## target the Snarlin. Hold the Door: the guarded ally stands this close when chosen.
const DOUBLE_TAP_CT := 30
const ANOTHER_FACE_RANGE := 1
const HOLD_THE_DOOR_RANGE := 1
## Reactions. Combat has no prompt between an enemy's roll and its result, so a reaction is
## readied on your own turn for 0 AP and fires by itself at its first trigger. PROVISIONAL
## reading of "reaction" (owner item 53).
const READIED_SIGNATURES: Array[StringName] = [SIGNATURE_NOLES_TENSE, SIGNATURE_CINDER_INK]
## The nine Impositions ("Discord", item 53 e). Combat applies four of them today.
const IMPOSITIONS: Array[String] = [
	"exposed", "overgrown", "soaked", "weighted", "blinded", "decaying", "burning", "muted", "shocked",
]
## The order Mirrored Scars takes an Imposition off when more than one holds: the one that
## hurts first. PROVISIONAL.
const SCARS_ORDER: Array[String] = [
	"burning", "decaying", "blinded", "muted", "weighted", "shocked", "exposed", "overgrown", "soaked",
]

## The vault's names for the factions a Kin prior moves.
const FACTION_NAMES: Dictionary = {
	"hospice-chain": "Hospice Chain", "solar-legature": "Solar Legature",
	"shattersteel-concord": "Shattersteel Concord", "circle-of-readers": "Circle of Readers",
	"ssae-seeders": "Ssae-Seeders", "ledger-party": "Ledger Party", "the-restoration": "the Restoration",
	"ironbrand-sentinels": "Ironbrand Sentinels", "the-registry": "the Registry",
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


## The Blood skills of a people: the ones its chargen row sets Trained, or, for a people with
## no chargen row (the companions' peoples), the kit row's `blood`.
static func blood_skills(ancestry_id: String) -> PackedStringArray:
	var skills := PackedStringArray()
	var chargen := ChargenData.ancestry_by_id(ancestry_id)
	var rows: Array = chargen.get("trained_skills", [])
	if chargen.is_empty():
		rows = (KITS.get(ancestry_id, {}) as Dictionary).get("blood", [])
	for skill_id: Variant in rows:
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


## Points a member's people add to a skill check that reads `attribute_id` (Ghorr: −10 on
## Alacrity checks). 0 for no kit or no modifier.
static func check_modifier(member: PartyMember, attribute_id: String) -> float:
	var rows: Dictionary = member_kit(member).get("check_modifiers", {})
	return float(rows.get(attribute_id, 0.0))


## Ghorr's Scar-Banked: the share of Soul the first overreach each battle does not cost (0.0
## for every other people).
static func overreach_discount(actor: BattleActor) -> float:
	return float(actor_kit(actor).get("overreach_discount", 0.0))


## Orthos's Steady Pulse: enemy effects cannot lower this combatant's Tempo.
static func holds_tempo(actor: BattleActor) -> bool:
	return bool(actor_kit(actor).get("enemy_tempo_held", false))


## Snarlin's The Shape That Survives: the first Injury each battle is negated.
static func negates_first_injury(actor: BattleActor) -> bool:
	return bool(actor_kit(actor).get("first_injury_negated", false))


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


## The Signature a member's kit carries (`&""` with no kit).
static func signature_of(member: PartyMember) -> StringName:
	return StringName(str(member_kit(member).get("signature", "")))


## True when this combatant may use `signature` at all: its people and culture carry it.
static func carries_signature(actor: BattleActor, signature: StringName) -> bool:
	return actor != null and not signature.is_empty() and signature_of(actor.source_member) == signature


## The health a Kes'reth pays for a Signature: 10% of maximum HP, at least 3.
static func signature_hp_cost(actor: BattleActor) -> int:
	return 0 if actor == null else maxi(floori(actor.max_hp * 0.1), 3)


## The Imposition Mirrored Scars would take off this combatant, or "" when none holds.
static func scars_target(actor: BattleActor) -> String:
	if actor == null:
		return ""
	for imposition_id: String in SCARS_ORDER:
		if actor.impositions.has(imposition_id):
			return imposition_id
	return ""


## Vaerin's The Fading: the Shelved Years a new member of this people starts with.
static func starting_years(member: PartyMember) -> int:
	return int((member_kit(member).get("shelved_years", {}) as Dictionary).get("start", 0))


## The most Shelved Years this member can hold (0 for a people without The Fading).
static func year_cap(member: PartyMember) -> int:
	return int((member_kit(member).get("shelved_years", {}) as Dictionary).get("max", 0))


## Sets a new member's Pattern resources (Vaerin: 3 Shelved Years). Safe on a legacy member.
static func apply_pattern_start(member: PartyMember) -> void:
	if member == null:
		return
	member.shelved_years = mini(maxi(member.shelved_years, starting_years(member)), maxi(year_cap(member), 0))


## The command a Signature id names (`CombatAction.ancestry_signature`), or null.
static func signature_action(signature: StringName) -> CombatAction:
	if signature.is_empty():
		return null
	for action: CombatAction in CombatActionCatalog.all():
		if action.ancestry_signature == signature:
			return action
	return null


## The Inheritance as the chargen plate and the character sheet show it: one row per part,
## `{"part", "name", "text"}`, in the order Signature, Blood, Pattern, Kin. Empty for a people
## with no ratified kit. `with_kin` false leaves the Kin row off: only the player character
## brings Kin (2026-12-06), so the sheet passes false for a companion.
static func inheritance_lines(
	ancestry_id: String, culture_id: String = "", with_kin: bool = true
) -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	var kit := kit_for(ancestry_id, culture_id)
	if kit.is_empty():
		return lines
	var action := signature_action(StringName(str(kit.get("signature", ""))))
	if action != null:
		lines.append({"part": "Signature", "name": action.display_name, "text": action.description})
	var blood := PackedStringArray()
	for skill_id: String in blood_skills(ancestry_id):
		blood.append(DramgidSchema.skill_label(skill_id))
	var bonus := int(ChargenData.ancestry_by_id(ancestry_id).get("creation_bonus_points", 0))
	if not blood.is_empty():
		lines.append({"part": "Blood", "name": ", ".join(blood), "text": "Starts Trained."})
	elif bonus > 0:
		lines.append({"part": "Blood", "name": "+%d skill point" % bonus, "text": "At creation."})
	lines.append({
		"part": "Pattern", "name": str(kit.get("pattern_name", "")), "text": str(kit.get("pattern_text", "")),
	})
	var kin := PackedStringArray()
	var priors: Dictionary = kit.get("kin_priors", {})
	for faction: String in priors:
		var delta := float(priors[faction])
		kin.append("%s%d %s" % ["+" if delta >= 0.0 else "−", absi(roundi(delta)), str(FACTION_NAMES.get(faction, faction))])
	if with_kin and not kin.is_empty():
		lines.append({"part": "Kin", "name": ", ".join(kin), "text": "Standing when you are created."})
	return lines
