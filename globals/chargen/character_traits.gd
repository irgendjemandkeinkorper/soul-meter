class_name CharacterTraits
extends RefCounted
## Traits (docs/design/character-build-2026-12-21.md §2; owner ruling 2026-12-21): zero to two
## optional picks at creation, each with a real upside and a real downside, drawn from the world.
## A trait is permanent for the chapter and the Mirror Rewriting does not refund it. A trait
## never stacks with itself.
##
## This file holds the table only: ids, names and the two DRAFT lines the ORIGIN tab shows.
## Every number is PROVISIONAL and is read in play through `BuildEffects`, which applies it at
## the seam that owns it (skill chance, CombatRules terms, Breath, fizzle, barter, Karma, Soul).
## Every player-facing line here is DRAFT for owner review (owner-decisions item 83).

const MAX_PICKS := 2

const COMPANY_BRAT := "company-brat"
const QUIET_EARS := "quiet-ears"
const LEAN_YEARS := "lean-years"
const HEAVY_HAND := "heavy-hand"
const DEEP_BREATH := "deep-breath"
const OATH_KEPT := "oath-kept"
const THIN_SOULED := "thin-souled"
const GRAVE_PATIENT := "grave-patient"
const HARD_NAME := "hard-name"
const LIGHT_FINGERS := "light-fingers"

## In the ORIGIN tab's order. `upside` and `downside` are the one-line DRAFT descriptions.
const ALL: Array[Dictionary] = [
	{"id": COMPANY_BRAT, "name": "Company Brat",
		"upside": "+1 damage on a weapon hit while another party member stands beside the same target.",
		"downside": "Barter prices 10% worse, buying and selling."},
	{"id": QUIET_EARS, "name": "Quiet Ears",
		"upside": "Immune to Muted.",
		"downside": "−15 on Sway and Bellow."},
	{"id": LEAN_YEARS, "name": "Lean Years",
		"upside": "+1 charge speed: your turns come sooner.",
		"downside": "−6 max HP."},
	{"id": HEAVY_HAND, "name": "Heavy Hand",
		"upside": "+2 damage on weapon hits.",
		"downside": "Aimed attacks take 10 more accuracy penalty."},
	{"id": DEEP_BREATH, "name": "Deep Breath",
		"upside": "+3 max Breath.",
		"downside": "+5 fizzle."},
	{"id": OATH_KEPT, "name": "Oath-Kept",
		"upside": "Good Karma you earn counts ×1.5.",
		"downside": "−20 on Falsetto."},
	{"id": THIN_SOULED, "name": "Thin-Souled",
		"upside": "Spells cost 1 less Breath, never below 1.",
		"downside": "Soul from acts of Agreement is halved."},
	{"id": GRAVE_PATIENT, "name": "Grave-Patient",
		"upside": "+15 on Tread.",
		"downside": "Starts every fight with 20 less charge: you act later."},
	{"id": HARD_NAME, "name": "Hard Name",
		"upside": "+15 on Bellow.",
		"downside": "−15 on Sway."},
	{"id": LIGHT_FINGERS, "name": "Light Fingers",
		"upside": "+15 on Slip.",
		"downside": "A caught Slip attempt costs double the Reputation."},
]


static func ids() -> PackedStringArray:
	var result := PackedStringArray()
	for row: Dictionary in ALL:
		result.append(str(row["id"]))
	return result


static func by_id(id: String) -> Dictionary:
	for row: Dictionary in ALL:
		if str(row["id"]) == id:
			return row
	return {}


static func is_trait(id: String) -> bool:
	return not by_id(id).is_empty()


static func holds(member: PartyMember, id: String) -> bool:
	return member != null and member.traits.has(id)


## The ids a saved or built list may carry: known, unique, at most MAX_PICKS, in table order.
## Anything else is dropped rather than refused, so a hand-edited save still loads.
static func sanitized(raw: Variant) -> PackedStringArray:
	# The first two known picks win (a hand-edited save with three keeps the first two); the
	# result is then put in table order so the sheet and chargen list them the same way.
	var wanted := {}
	if raw is Array or raw is PackedStringArray:
		for entry: Variant in raw:
			if entry is String and is_trait(entry) and wanted.size() < MAX_PICKS:
				wanted[entry] = true
	var result := PackedStringArray()
	for id: String in ids():
		if wanted.has(id):
			result.append(id)
	return result


static func display_name(id: String) -> String:
	return TranslationServer.translate(str(by_id(id).get("name", id)))


static func upside(id: String) -> String:
	return TranslationServer.translate(str(by_id(id).get("upside", "")))


static func downside(id: String) -> String:
	return TranslationServer.translate(str(by_id(id).get("downside", "")))


## "Upside. Cost: downside." — the chip tooltip and the sheet line.
static func summary(id: String) -> String:
	return TranslationServer.translate("%s Cost: %s") % [upside(id), downside(id)]
