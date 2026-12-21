class_name GeneralPerks
extends RefCounted
## The shared perk pool (docs/design/character-build-2026-12-21.md §5; owner ruling 2026-12-21):
## at levels 2, 4 and 6 the pick is from the class perks or from these twelve, each once. A
## general perk whose requirements are not met is shown dimmed with its reason, the same as an
## earnable dialogue lock (owner, 2026-11-01).
##
## Rows share the class-perk row shape (`PerkCatalog`), with `class_id` "general", `level` 0
## (any pick level) and `slot` "general", so a pick is one more id in `PartyMember.perk_ids`.
## `requires` is a list of clauses, all of which must hold: `{"attribute", "min"}` reads the
## attribute; `{"skills", "min"}` holds when ANY listed skill's effective chance reaches `min`.
## `scope` "party" means the effect applies while any member of the active party holds it, and
## never stacks. Requirement numbers are PROVISIONAL; names and blurbs are DRAFT (item 83).
##
## This table is code, beside ChargenData and ClassCatalog, until the Pandora `Perks` root carries
## requirement columns: the class perks' canon schema (`weftlumin.perk.v1`) and its seed rule
## (one resource, one signature, a capstone pair per class) have no place for a classless row.
##
## `in_play` false marks a perk whose effect needs a system the game does not have yet; it can
## still be picked, and the sheet marks it planned, exactly as the class perks were before their
## effect slices (`PerkCatalog.is_in_play`). `stub_reason` says what is missing.

const CLASS_ID := "general"
const SLOT := "general"

const STEADY_AIM := "general-steady-aim"
const BONEBREAKER := "general-bonebreaker"
const HARD_TO_KILL := "general-hard-to-kill"
const GRIM_RESOLVE := "general-grim-resolve"
const HAGGLER := "general-haggler"
const SILVER_TONGUE := "general-silver-tongue"
const ROADWISE := "general-roadwise"
const EAR_FOR_TROUBLE := "general-ear-for-trouble"
const FIELD_MENDER := "general-field-mender"
const SCAVENGERS_EYE := "general-scavengers-eye"
const LORE_HOARDER := "general-lore-hoarder"
const QUIET_STEP := "general-quiet-step"

const POOL: Array[Dictionary] = [
	{"id": STEADY_AIM, "display_name": "Steady Aim", "scope": "member", "in_play": true,
		"requires": [{"attribute": "alacrity", "min": 4}, {"skills": ["keen", "loose"], "min": 50}],
		"blurb": "Aimed attacks take 5 less accuracy penalty."},
	{"id": BONEBREAKER, "display_name": "Bonebreaker", "scope": "member", "in_play": true,
		"requires": [{"attribute": "muster", "min": 4}],
		"blurb": "Aimed hits are 15 more likely to injure."},
	{"id": HARD_TO_KILL, "display_name": "Hard to Kill", "scope": "member", "in_play": true,
		"requires": [{"attribute": "grit", "min": 4}, {"skills": ["brace"], "min": 40}],
		"blurb": "Once per fight, a blow that would down you leaves you at 1 HP."},
	{"id": GRIM_RESOLVE, "display_name": "Grim Resolve", "scope": "member", "in_play": true,
		"requires": [{"attribute": "doctrine", "min": 4}],
		"blurb": "Once per fight, the first Muted or Weighted that would land on you does not."},
	{"id": HAGGLER, "display_name": "Haggler", "scope": "member", "in_play": true,
		"requires": [{"attribute": "decorum", "min": 3}, {"skills": ["sway"], "min": 40}],
		"blurb": "Barter prices 10% better."},
	{"id": SILVER_TONGUE, "display_name": "Silver Tongue", "scope": "member", "in_play": true,
		"requires": [{"skills": ["sway"], "min": 50}],
		"blurb": "Once per conversation, retry one failed Sway check."},
	{"id": ROADWISE, "display_name": "Roadwise", "scope": "party", "in_play": true,
		"requires": [{"skills": ["wayfinding"], "min": 40}],
		"blurb": "+20 on the journey check to slip past an encounter."},
	{"id": EAR_FOR_TROUBLE, "display_name": "Ear for Trouble", "scope": "party", "in_play": false,
		"stub_reason": "An ambush does not catch the party unaware today, so there is nothing to undo.",
		"requires": [{"skills": ["ear"], "min": 40}],
		"blurb": "An ambush never catches the party unaware: the party acts first."},
	{"id": FIELD_MENDER, "display_name": "Field Mender", "scope": "member", "in_play": true,
		"requires": [{"skills": ["mending"], "min": 50}],
		"blurb": "Once per day, treat one injury anywhere, no healer needed."},
	{"id": SCAVENGERS_EYE, "display_name": "Scavenger's Eye", "scope": "party", "in_play": true,
		"requires": [{"skills": ["unweave"], "min": 40}],
		"blurb": "One extra roll on a container's loot and on battle spoils."},
	{"id": LORE_HOARDER, "display_name": "Lore-Hoarder", "scope": "member", "in_play": true,
		"requires": [{"skills": ["recall"], "min": 50}],
		"blurb": "The first fight against a creature type marks its defining weaknesses discovered."},
	{"id": QUIET_STEP, "display_name": "Quiet Step", "scope": "party", "in_play": true,
		"requires": [{"skills": ["tread"], "min": 50}],
		"blurb": "Wandering enemies notice the party from 25% closer."},
]

static var _rows: Array[Dictionary] = []
static var _by_id: Dictionary = {}


## Every general perk in the full perk-row shape, in table order.
static func all() -> Array[Dictionary]:
	_ensure_rows()
	return _rows.duplicate(true)


static func definition(perk_id: String) -> Dictionary:
	_ensure_rows()
	return (_by_id.get(perk_id, {}) as Dictionary).duplicate(true)


static func is_general(perk_id: String) -> bool:
	_ensure_rows()
	return _by_id.has(perk_id)


static func is_in_play(perk_id: String) -> bool:
	return bool(definition(perk_id).get("in_play", false))


## True when `member` has picked `perk_id`.
static func holds(member: PartyMember, perk_id: String) -> bool:
	return member != null and member.perk_ids.has(perk_id)


## Party-scoped perks (Roadwise, Scavenger's Eye, ...): true while any member of `party` holds
## the perk. One holder or four, the effect is the same.
static func party_holds(party: Array, perk_id: String) -> bool:
	for member: Variant in party:
		if member is PartyMember and holds(member as PartyMember, perk_id):
			return true
	return false


## "" when every clause holds, otherwise each unmet clause in the dialogue lock's voice ("the
## system named, the bar, and where you stand"), joined by two spaces.
static func requirement_refusal(member: PartyMember, perk: Dictionary) -> String:
	var reasons := PackedStringArray()
	for clause: Dictionary in perk.get("requires", []):
		var reason := _clause_refusal(member, clause)
		if not reason.is_empty():
			reasons.append(reason)
	return "  ".join(reasons)


## The requirement as the sheet lists it whether or not it is met: "Alacrity 4, Keen or Loose 50".
static func requirement_text(perk: Dictionary) -> String:
	var parts := PackedStringArray()
	for clause: Dictionary in perk.get("requires", []):
		parts.append("%s %d" % [_clause_label(clause), int(clause.get("min", 0))])
	return ", ".join(parts)


static func _clause_refusal(member: PartyMember, clause: Dictionary) -> String:
	var need := int(clause.get("min", 0))
	var have := _clause_value(member, clause)
	if have >= need:
		return ""
	return TranslationServer.translate("%s %d needed — you have %d.") % [_clause_label(clause), need, have]


static func _clause_value(member: PartyMember, clause: Dictionary) -> int:
	if member == null:
		return 0
	if clause.has("attribute"):
		return member.attribute_value(StringName(str(clause["attribute"])))
	var best := 0
	for skill_id: Variant in clause.get("skills", []):
		best = maxi(best, roundi(SkillCheck.preview(str(skill_id), member, 0.0)))
	return best


static func _clause_label(clause: Dictionary) -> String:
	if clause.has("attribute"):
		return DramgidSchema.attribute_label(str(clause["attribute"]))
	var label := ""
	for skill_id: Variant in clause.get("skills", []):
		var name := DramgidSchema.skill_label(str(skill_id))
		label = name if label.is_empty() else TranslationServer.translate("%s or %s") % [label, name]
	return label


static func _ensure_rows() -> void:
	if not _rows.is_empty():
		return
	for source: Dictionary in POOL:
		var row := {
			"id": source["id"],
			"display_name": source["display_name"],
			"class_id": CLASS_ID,
			"level": 0,
			"slot": SLOT,
			"minimum_fame_tier": "",
			"minimum_karma_tier": "",
			"maximum_karma_tier": "",
			"blurb": source["blurb"],
			"effect_op": "",
			"effect_value": 0,
			"vault_id": "",
			"requires": (source["requires"] as Array).duplicate(true),
			"scope": source["scope"],
			"in_play": source["in_play"],
			"stub_reason": str(source.get("stub_reason", "")),
		}
		_rows.append(row)
		_by_id[str(row["id"])] = row
