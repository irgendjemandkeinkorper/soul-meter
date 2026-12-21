class_name RoarReadings
extends RefCounted
## #713, Act I extension N4 "The Measure carried out" (docs/design/act-one-extension-plan-2026-12-09.md
## §4 N4; owner rulings 2026-12-21). After the player takes the Roar's measure in Dom, they carry
## it out along the Menders' road and set it beside three readings. Each reading is one scene and
## one fail-forward check:
##
##  - the Long Verge cairn record (Cairn-Warden Mabbe Sloe);
##  - Kesselford's ford register (Mender Ivo Threnlow);
##  - Hollowmere's filed reading and the Watcher's daily sentence (Mender Corrin Vell).
##
## A reading is one of three states, stored as a GameState flag so it saves with every other
## fact: HELD, HELD_WRONG, or not held (the flag is empty or absent). A failed check still hands
## the player a reading, but a WRONG one, and nothing in play says so (owner, 2026-12-21): the
## check is concealed (SkillCheck.resolve_concealed), the scene reads the same either way, and
## the player-facing question is only ever `is_held()`. Gaath's ruling reads the readings back to
## the benches and exposes one wrong reading there, in front of everyone.
##
## Systems layer: reads and writes GameState flags and asks QuestRegistry about the Roar. The
## dialogue reaches it through QuestRegistry's thin wrappers, because Dialogue Manager calls only
## autoloads.

const LONG_VERGE: StringName = &"long_verge"
const KESSELFORD: StringName = &"kesselford"
const HOLLOWMERE: StringName = &"hollowmere"
## Route order (plan §4 N4). Gaath reads them back in this order, and when more than one reading
## is wrong he exposes the first.
const SITES: Array[StringName] = [LONG_VERGE, KESSELFORD, HOLLOWMERE]

const HELD := "held"
const HELD_WRONG := "held-wrong"

const READING_FLAGS := {
	LONG_VERGE: "chapter_roar_verge_reading",
	KESSELFORD: "chapter_roar_ford_reading",
	HOLLOWMERE: "chapter_roar_mere_reading",
}
## The skill each reading's check rolls. PROVISIONAL (#713): the owner ruled one fail-forward
## check per reading, not which skill. Reading a cairn line is the road's own craft; a register
## corrected over and corrected again is untangled; the mere's needle is the Weft itself.
const READING_SKILLS := {
	LONG_VERGE: "wayfinding",
	KESSELFORD: "unweave",
	HOLLOWMERE: "sounding",
}
## The NPC each reading borrows while it is open, as the Roar borrows Themka Gaath: the scene
## takes over that NPC's conversation only until the reading is held, then gives it back.
const READING_ACTORS := {
	LONG_VERGE: "long-verge-cairn-warden",
	KESSELFORD: "kesselford-mender-pair-elder",
	HOLLOWMERE: "hollowmere-mender",
}
const READING_TITLES := {
	LONG_VERGE: "cairn_record",
	KESSELFORD: "ford_register",
	HOLLOWMERE: "mere_reading",
}
const DIALOGUE_PATH := "res://dialogue/main/measure_carried.dialogue"

## Set after the measure was carried: Gaath has read the readings to the benches. Any reading not
## held by then stays not held; the ruling needs this flag beside `chapter_roar_measured`.
const CARRIED_FLAG := "chapter_roar_carried"
## Which wrong reading Gaath exposed, by site id; empty when every held reading was true.
const EXPOSED_FLAG := "chapter_roar_reading_exposed"
const MEASURED_FLAG := "chapter_roar_measured"

## Owner, 2026-12-21: being exposed before the benches costs one step of Trial Council standing,
## once per exposure (never per wrong reading), written through the Reputation ledger's append
## API. The codebase defines no standing "step"; -5 is PROVISIONAL, the size of the smaller
## Trial Council and Kord Rite entries the Roar's own rulings write (-4, -6).
const EXPOSURE_STANDING_DELTA := -5.0
## Player-facing (the ledger's `why()`): DRAFT, the owner's to edit.
const EXPOSURE_CAUSE := "Stood before the benches holding a misread number"

## Set-piece 3 (plan §4 N4: "Hollowmere hosts set-piece 3"). The roadmap's Phase 5 names it only as
## a PROVISIONAL working title; no encounter exists in code or in the vault, and #713 does not
## invent one. This is the bridge: once an encounter id is named here, the mere's reading opens
## only after that encounter's defeated flag is set. Empty means no set-piece is authored and the
## reading is open as soon as the measure is taken. Owner, 2026-12-21: the mere waits for nothing
## until set-piece 3 is designed, so this stays unset; the hook stays. A static var rather than a
## const so the seam itself can be tested; nothing in play assigns it.
static var set_piece_3_encounter: StringName = &""


static func is_site(site: StringName) -> bool:
	return READING_FLAGS.has(site)


static func flag_for(site: StringName) -> String:
	return str(READING_FLAGS.get(site, ""))


## HELD, HELD_WRONG, or "" for not held. An unknown site is never held.
static func state(site: StringName) -> String:
	if not is_site(site):
		return ""
	var value := str(GameState.get_flag(flag_for(site), ""))
	return value if value in [HELD, HELD_WRONG] else ""


## The player's view: they hold a reading, and cannot tell whether it is right.
static func is_held(site: StringName) -> bool:
	return not state(site).is_empty()


static func held_count() -> int:
	var count := 0
	for site: StringName in SITES:
		if is_held(site):
			count += 1
	return count


static func measure_taken() -> bool:
	return GameState.flag_is_true(MEASURED_FLAG)


static func carried() -> bool:
	return GameState.flag_is_true(CARRIED_FLAG)


static func set_piece_3_cleared() -> bool:
	if set_piece_3_encounter.is_empty():
		return true
	return GameState.flag_is_true(EncounterCatalog.defeated_flag(set_piece_3_encounter))


## A reading can be taken while the Roar is live, its measure is taken and not yet carried back,
## and this reading is not held. The mere's also waits on set-piece 3 once one exists.
static func is_open(site: StringName) -> bool:
	if not is_site(site) or is_held(site):
		return false
	if not QuestRegistry.is_active(QuestRegistry.UNANSWERED_ROAR):
		return false
	if not measure_taken() or carried():
		return false
	if site == HOLLOWMERE and not set_piece_3_cleared():
		return false
	return true


## Records the outcome of a reading's check: true gives the reading, false gives a wrong one.
## Once only per reading; refused (false) when the reading is not open.
static func record(site: StringName, succeeded: bool) -> bool:
	if not is_open(site):
		return false
	GameState.set_flag(flag_for(site), HELD if succeeded else HELD_WRONG)
	return true


## The first wrong reading in route order, or &"" when every held reading is true.
static func first_wrong() -> StringName:
	for site: StringName in SITES:
		if state(site) == HELD_WRONG:
			return site
	return &""


static func exposed() -> StringName:
	var value := StringName(str(GameState.get_flag(EXPOSED_FLAG, "")))
	return value if is_site(value) else &""


## Gaath's read-back (beat C): the measure is carried, whatever is held is read to the benches, and
## one wrong reading, if there is any, is exposed (`exposed()` names it) at the cost of one step of
## Trial Council standing. Once only, so the cost is paid once; refused before the measure is taken.
## The dialogue calls this as the exposure is spoken, so the ledger strip lands on that line.
static func carry() -> bool:
	if (
		not QuestRegistry.is_active(QuestRegistry.UNANSWERED_ROAR)
		or not measure_taken()
		or carried()
	):
		return false
	var wrong := first_wrong()
	if not wrong.is_empty():
		GameState.set_flag(EXPOSED_FLAG, String(wrong))
		Reputation.record(
			"player", FactionIds.TRIAL_COUNCIL, EXPOSURE_STANDING_DELTA, EXPOSURE_CAUSE, "dom"
		)
	GameState.set_flag(CARRIED_FLAG, true)
	return true


## The open reading this NPC hosts, or &"" when it hosts none right now.
static func site_for_actor(actor_id: String) -> StringName:
	for site: StringName in SITES:
		if str(READING_ACTORS[site]) == actor_id and is_open(site):
			return site
	return &""
