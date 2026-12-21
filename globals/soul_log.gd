class_name SoulLog
extends RefCounted
## P2.4 (#597): the append-only Soul log's row shape, its save form, its player-facing labels
## and its deterministic export. GameState owns the rows and appends them from its one write
## path (`set_soul_meter_with_cause`); everything here is a pure reading of those rows.
##
## SR4 (owner, 2026-11-08): the player reads the log only at chapter end, on the
## chapter-complete screen; testers get the same rows in the playtest export. During play the
## world reads Soul back instead.

## Restores are not gameplay: a load replaces the log with the saved one and a new game clears
## it, so the write each makes to the Gauge is not itself an entry.
const RESTORE_CAUSE_PREFIX := "save:"
## A corrupt save cannot make a load allocate without bound (#679's lesson). A chapter writes
## a few hundred rows at most; rows past this cap are dropped from the end, never reordered.
const MAX_LOADED_ROWS := 20000

## A row's keys, in the order GameState writes them; a loaded row keeps this order so a save
## round-trips byte for byte.
const ROW_KEYS: PackedStringArray = [
	"index", "cause", "requested", "before", "after", "changed", "clamped", "ceiling",
	"husked_before", "husked_after", "band_id",
]
const FLOAT_KEYS: PackedStringArray = ["requested", "before", "after", "ceiling"]


static func is_restore_cause(cause: String) -> bool:
	return cause.begins_with(RESTORE_CAUSE_PREFIX)


## One row in its save form: the typed fields GameState writes, and nothing else.
static func normalize_row(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var source := raw as Dictionary
	if not source.has("index") or not source.has("cause") or int(source["index"]) <= 0:
		return {}
	var row := {}
	for key: String in ROW_KEYS:
		if key == "index":
			row[key] = int(source[key])
		elif key == "cause":
			row[key] = str(source[key])
		elif key == "band_id":
			row[key] = str(
				source.get(key, GameState.soul_band_id_for(float(source.get("after", 0.0))))
			)
		elif key in FLOAT_KEYS:
			row[key] = float(source.get(key, 0.0))
		else:
			row[key] = bool(source.get(key, false))
	return row


## The saved rows, in order. Malformed rows are skipped; indices must rise, so a row that would
## reorder the log is skipped too rather than trusted.
static func rows_from_save(raw: Variant) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not raw is Array:
		return rows
	var last_index := 0
	for item: Variant in raw as Array:
		if rows.size() >= MAX_LOADED_ROWS:
			break
		var row := normalize_row(item)
		if row.is_empty() or int(row["index"]) <= last_index:
			continue
		last_index = int(row["index"])
		rows.append(row)
	return rows


## A player-readable name for a cause. Every string is either data the game already shows (a
## quest's name and outcome label, an action's display name, a companion's name) or one of the
## short PROVISIONAL frames below, which wait on owner string approval.
static func label_for(cause: String) -> String:
	var parts := cause.split(":")
	var head := parts[0] if parts.size() > 0 else ""
	match head:
		"quest":
			return _quest_label(parts)
		"battle":
			if parts.size() >= 3 and parts[1] == "soul_cost":
				return "Battle — %s" % _action_name(StringName(":".join(parts.slice(2))))
			return "Battle"
		"dialogue":
			if parts.size() >= 2:
				return "Conversation — %s" % _humanize(parts[1])
			return "Conversation"
		"surrender":
			# #612: sparing a surrendered enemy, an act of Agreement. DRAFT (owner review).
			if parts.size() >= 3 and parts[1] == "spared":
				return "Spared — %s" % _humanize(parts[2])
			return "Spared"
		"dev_console", "debug_menu", "dev_room", "tool", "test":
			return "Developer tool"
		"unattributed":
			return "Unrecorded cause"
	return _humanize(cause)


## The chapter-complete screen's rows: one line per entry, oldest first.
static func chapter_lines(rows: Array[Dictionary]) -> PackedStringArray:
	var lines := PackedStringArray()
	for row: Dictionary in rows:
		lines.append(
			"%s  %+d  ·  %d → %d"
			% [
				label_for(str(row["cause"])),
				roundi(float(row["after"]) - float(row["before"])),
				roundi(float(row["before"])),
				roundi(float(row["after"])),
			]
		)
	return lines


## The playtest export's table. Deterministic: the same rows always give the same text, so a
## tester's record can be diffed against the journey harness entry for entry.
static func export_markdown(rows: Array[Dictionary]) -> PackedStringArray:
	var lines := PackedStringArray()
	lines.append("| # | Cause | Label | Before | After | Change | Clamped | Band |")
	lines.append("|---|---|---|---|---|---|---|---|")
	if rows.is_empty():
		lines.append("| | | No Soul change recorded | | | | | |")
		return lines
	for row: Dictionary in rows:
		lines.append(
			"| %d | `%s` | %s | %s | %s | %s | %s | %s |"
			% [
				int(row["index"]),
				str(row["cause"]).replace("|", "/"),
				label_for(str(row["cause"])).replace("|", "/"),
				_number(float(row["before"])),
				_number(float(row["after"])),
				_signed(float(row["after"]) - float(row["before"])),
				"yes" if bool(row["clamped"]) else "no",
				str(row["band_id"]),
			]
		)
	return lines


## The playtest export's machine-readable copy: the rows exactly as saved, keys sorted.
static func export_json(rows: Array[Dictionary]) -> String:
	var copies: Array = []
	for row: Dictionary in rows:
		copies.append(normalize_row(row))
	return JSON.stringify({"soul_log": copies}, "\t", true)


static func _quest_label(parts: PackedStringArray) -> String:
	if parts.size() >= 3 and parts[1] == "companion_agreement":
		return "Companion bond — %s" % _companion_name(parts[2])
	if parts.size() < 2 or not parts[1].is_valid_int():
		return "Quest"
	var quest := QuestRegistry.quest_by_id(parts[1].to_int())
	if quest == null:
		return "Quest"
	if parts.size() >= 3 and quest is DomSideQuest:
		var outcome := (quest as DomSideQuest).outcome_for(parts[2])
		var outcome_label := str(outcome.get("label", ""))
		if not outcome_label.is_empty():
			return "%s — %s" % [quest.quest_name, outcome_label]
	# A main-quest ruling (P2.1): the quest and the ruling's id, e.g. "… — Hold Both".
	if parts.size() >= 3:
		return "%s — %s" % [quest.quest_name, _humanize(parts[2])]
	return quest.quest_name


static func _action_name(action_id: StringName) -> String:
	var action := CombatActionCatalog.by_id(action_id)
	if action != null and not action.display_name.is_empty():
		return action.display_name
	return _humanize(String(action_id))


static func _companion_name(companion_id: String) -> String:
	var known: Array[PartyMember] = GameState.companions()
	known.append_array(GameState.recruitable_candidates())
	for member: PartyMember in known:
		if member.id == companion_id:
			return member.display_name
	return _humanize(companion_id)


static func _humanize(id: String) -> String:
	return id.replace("_", " ").replace("-", " ").capitalize()


static func _number(value: float) -> String:
	return str(snappedf(value, 0.01))


static func _signed(value: float) -> String:
	var text := _number(value)
	return text if value < 0.0 else "+%s" % text
