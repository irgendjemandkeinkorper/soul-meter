class_name SessionClock
extends Node
## SessionClock — how long a run actually takes (#712; owner item 79 (6), 2026-12-19).
##
## Chapter 1's length has only ever been estimated (docs/status/content-hours-2026-12-09.md),
## with a ×4 spread. This clock measures it instead: time in each state, the active-time mark at
## which each chapter beat began, and active time and visits per map. Nothing is shown to
## players; no ruling says the clock should be.
##
## SaveGame owns one clock, saves it as the additive `session_clock` key (no schema bump; a
## save without the key loads with an empty clock), and starts it on new_game() and after a
## successful load. GameFlow tells it about the pause menu, the loading screen and the title.
##
## Each frame goes to one state:
##   active    — playing. Dialogue and inventory screens pause the SceneTree but are play,
##               so the tree's pause flag is deliberately NOT what "paused" means here.
##   paused    — the pause menu is open (GameFlow's Paused state).
##   unfocused — the game window has lost focus.
##   loading   — the loading screen is the current scene.
##   stalled   — a single frame longer than MAX_FRAME_GAP_SECONDS (debugger break, OS sleep).
## Only `active` is play time. The other states are reported, never silently dropped, so the
## exclusions stay visible and can be re-ruled.
##
## Active time is further split by activity: combat (a live Battle), dialogue (a conversation
## is open) and other (walking, menus, everything else).

const SAVE_VERSION := 1
const STATES: Array[StringName] = [&"active", &"paused", &"unfocused", &"loading", &"stalled"]
const ACTIVITIES: Array[StringName] = [&"combat", &"dialogue", &"other"]
const MAX_FRAME_GAP_SECONDS := 2.0
const BEAT_POLL_SECONDS := 0.25
const DEFAULT_REPORT_DIR := "user://session_clock"

## Set by GameFlow, which owns the scene paths; empty disables the check.
var loading_scene_path := ""
## Where reports are written. Empty disables the automatic report when the recap opens.
var report_dir := DEFAULT_REPORT_DIR

## Test seams; production leaves them invalid and the defaults below answer.
## state_provider: () -> StringName, one of STATES.
var state_provider: Callable = Callable()
## activity_provider: () -> StringName, one of ACTIVITIES.
var activity_provider: Callable = Callable()
## beat_provider: () -> String, the current chapter beat.
var beat_provider: Callable = Callable()
## map_provider: () -> String, the current map key ("" when there is none).
var map_provider: Callable = Callable()
## recap_provider: () -> bool, whether the chapter-complete recap is due.
var recap_provider: Callable = Callable()

var _running := false
var _pause_menu_open := false
var _focused := true
var _dialogue_depth := 0
var _seconds: Dictionary = _zeroed(STATES)
var _activity: Dictionary = _zeroed(ACTIVITIES)
var _beats: Array[Dictionary] = []
var _maps: Dictionary = {}
var _current_map := ""
var _recap_reported := false
var _last_usec := 0
var _poll_left := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dialogue := get_node_or_null("/root/DialogueManager")
	if dialogue != null and dialogue.has_signal(&"dialogue_started"):
		dialogue.connect(&"dialogue_started", _on_dialogue_started)
		dialogue.connect(&"dialogue_ended", _on_dialogue_ended)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_usec == 0:
		_last_usec = now
		return
	var elapsed := float(now - _last_usec) / 1_000_000.0
	_last_usec = now
	advance(elapsed)


# --- run lifecycle -------------------------------------------------------------


## Starts (or resumes, after a load) counting. The frame gap since the clock last ran is never
## counted: the first frame after start() only sets the baseline.
func start() -> void:
	_running = true
	_last_usec = 0
	_poll_left = 0.0
	_current_map = ""


## Stops counting (the title screen). Data stays until reset() or from_dict().
func stop() -> void:
	_running = false


func is_running() -> bool:
	return _running


func reset() -> void:
	_seconds = _zeroed(STATES)
	_activity = _zeroed(ACTIVITIES)
	_beats = []
	_maps = {}
	_current_map = ""
	_recap_reported = false
	_poll_left = 0.0


## GameFlow's Paused state (the pause menu) enters and exits through this.
func set_pause_menu_open(open: bool) -> void:
	_pause_menu_open = open


# --- measurement ---------------------------------------------------------------


## Adds `elapsed` seconds to the current state. Public so tests can drive time exactly.
func advance(elapsed: float) -> void:
	if not _running or elapsed <= 0.0:
		return
	var state := _state()
	if elapsed > MAX_FRAME_GAP_SECONDS:
		state = &"stalled"
	_seconds[state] = float(_seconds.get(state, 0.0)) + elapsed
	if state != &"active":
		return
	var activity := _current_activity()
	_activity[activity] = float(_activity.get(activity, 0.0)) + elapsed
	_track_map(elapsed)
	_poll_left -= elapsed
	if _poll_left <= 0.0:
		_poll_left = BEAT_POLL_SECONDS
		_track_beat()


func active_seconds() -> float:
	return float(_seconds.get(&"active", 0.0))


func seconds_in(state: StringName) -> float:
	return float(_seconds.get(state, 0.0))


func activity_seconds(activity: StringName) -> float:
	return float(_activity.get(activity, 0.0))


## [{"beat": String, "at": float active seconds}], oldest first.
func beats() -> Array[Dictionary]:
	return _beats.duplicate(true)


## {map key: {"active": float, "visits": int}}. A load counts as an arrival.
func maps() -> Dictionary:
	return _maps.duplicate(true)


func _state() -> StringName:
	if state_provider.is_valid():
		return StringName(state_provider.call())
	if not _focused:
		return &"unfocused"
	if _pause_menu_open:
		return &"paused"
	if not loading_scene_path.is_empty() and is_inside_tree():
		var scene := get_tree().current_scene
		if scene != null and scene.scene_file_path == loading_scene_path:
			return &"loading"
	return &"active"


func _current_activity() -> StringName:
	if activity_provider.is_valid():
		return StringName(activity_provider.call())
	var battle := get_node_or_null("/root/Battle")
	if battle != null and battle.get("controller") != null and not bool(battle.get("ended")):
		return &"combat"
	if _dialogue_depth > 0:
		return &"dialogue"
	return &"other"


func _track_map(elapsed: float) -> void:
	var key := _map_key()
	if key.is_empty():
		return
	var row: Dictionary = _maps.get(key, {"active": 0.0, "visits": 0})
	if key != _current_map:
		_current_map = key
		row["visits"] = int(row.get("visits", 0)) + 1
	row["active"] = float(row.get("active", 0.0)) + elapsed
	_maps[key] = row


func _map_key() -> String:
	if map_provider.is_valid():
		return str(map_provider.call())
	if not is_inside_tree():
		return ""
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path.is_empty():
		return ""
	var location := LocationRegistry.by_scene(scene.scene_file_path)
	if location != null and not String(location.id).is_empty():
		return String(location.id)
	return scene.scene_file_path.get_file().get_basename()


func _track_beat() -> void:
	var beat := _beat_id()
	if not beat.is_empty() and (_beats.is_empty() or str(_beats[-1].get("beat", "")) != beat):
		_beats.append({"beat": beat, "at": active_seconds()})
	if not _recap_reported and _recap_due():
		_recap_reported = true
		if not report_dir.is_empty():
			write_report(report_dir)


func _beat_id() -> String:
	if beat_provider.is_valid():
		return str(beat_provider.call())
	var stage: int = ChapterOneProgress.current_stage()
	return str(ChapterOneProgress.Stage.keys()[stage])


func _recap_due() -> bool:
	if recap_provider.is_valid():
		return bool(recap_provider.call())
	return ChapterOneProgress.awaiting_recap()


func _on_dialogue_started(_resource: Variant) -> void:
	_dialogue_depth += 1


func _on_dialogue_ended(_resource: Variant) -> void:
	_dialogue_depth = maxi(0, _dialogue_depth - 1)


# --- save ----------------------------------------------------------------------


func to_dict() -> Dictionary:
	var seconds := {}
	for state: StringName in STATES:
		seconds[String(state)] = seconds_in(state)
	var activity := {}
	for name: StringName in ACTIVITIES:
		activity[String(name)] = activity_seconds(name)
	return {
		"version": SAVE_VERSION,
		"seconds": seconds,
		"activity": activity,
		"beats": _beats.duplicate(true),
		"maps": _maps.duplicate(true),
		"recap_reported": _recap_reported,
	}


## Restores a to_dict() snapshot. An empty dictionary (a save from before #712) gives an empty
## clock. A malformed one also gives an empty clock with a warning: the clock is evidence, and
## a bad clock must never cost a player their save.
func from_dict(data: Variant) -> bool:
	reset()
	if not data is Dictionary or (data as Dictionary).is_empty():
		return data is Dictionary
	var source := data as Dictionary
	if not validate_save_data(source):
		push_warning("SessionClock: the saved clock is malformed; starting an empty clock.")
		return false
	for state: StringName in STATES:
		_seconds[state] = float((source["seconds"] as Dictionary).get(String(state), 0.0))
	for name: StringName in ACTIVITIES:
		_activity[name] = float((source["activity"] as Dictionary).get(String(name), 0.0))
	for row: Variant in source["beats"]:
		_beats.append({"beat": str(row["beat"]), "at": float(row["at"])})
	for key: Variant in source["maps"]:
		var row: Dictionary = source["maps"][key]
		_maps[str(key)] = {"active": float(row["active"]), "visits": int(row["visits"])}
	_recap_reported = bool(source.get("recap_reported", false))
	return true


static func validate_save_data(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var source := data as Dictionary
	if source.is_empty():
		return true
	if not (source.get("seconds") is Dictionary and source.get("activity") is Dictionary):
		return false
	if not (source.get("beats") is Array and source.get("maps") is Dictionary):
		return false
	for bucket: Variant in [source["seconds"], source["activity"]]:
		for value: Variant in (bucket as Dictionary).values():
			if not _is_number(value) or float(value) < 0.0:
				return false
	for row: Variant in source["beats"]:
		if not row is Dictionary or not (row as Dictionary).get("beat") is String:
			return false
		if not _is_number((row as Dictionary).get("at")):
			return false
	for row: Variant in (source["maps"] as Dictionary).values():
		if not row is Dictionary:
			return false
		if not _is_number((row as Dictionary).get("active")):
			return false
		if not _is_number((row as Dictionary).get("visits")):
			return false
	return true


static func _is_number(value: Variant) -> bool:
	return value is int or value is float


static func _zeroed(keys: Array[StringName]) -> Dictionary:
	var out := {}
	for key: StringName in keys:
		out[key] = 0.0
	return out


# --- report --------------------------------------------------------------------


## Per-beat rows with their active duration: a beat lasts until the next one began, and the
## last one until now.
func beat_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for index in _beats.size():
		var at := float(_beats[index]["at"])
		var until := active_seconds()
		if index + 1 < _beats.size():
			until = float(_beats[index + 1]["at"])
		rows.append({"beat": _beats[index]["beat"], "at": at, "active": maxf(0.0, until - at)})
	return rows


func report_markdown() -> String:
	var lines: PackedStringArray = [
		"## Session clock",
		"",
		"Measured by the game's session clock (#712). Active play leaves out the pause menu, "
		+ "loading screens, time with the window unfocused and stalled frames; each is listed "
		+ "below. Minutes are active play unless the row says otherwise.",
		"",
		"| Time | Minutes |",
		"|---|---|",
		"| Active play | %s |" % _minutes(active_seconds()),
		"| … in combat | %s |" % _minutes(activity_seconds(&"combat")),
		"| … in dialogue | %s |" % _minutes(activity_seconds(&"dialogue")),
		"| … other (walking, menus, inventory) | %s |" % _minutes(activity_seconds(&"other")),
		"| Pause menu | %s |" % _minutes(seconds_in(&"paused")),
		"| Loading | %s |" % _minutes(seconds_in(&"loading")),
		"| Window unfocused | %s |" % _minutes(seconds_in(&"unfocused")),
		"| Stalled frames (over %d s each) | %s |" % [
			int(MAX_FRAME_GAP_SECONDS), _minutes(seconds_in(&"stalled"))
		],
		"",
		"### Beats",
		"",
		"| Beat | Began at (min) | Minutes |",
		"|---|---|---|",
	]
	for row: Dictionary in beat_rows():
		lines.append("| %s | %s | %s |" % [row["beat"], _minutes(row["at"]), _minutes(row["active"])])
	lines.append_array(
		PackedStringArray(["", "### Maps", "", "| Map | Arrivals | Minutes |", "|---|---|---|"])
	)
	var keys := _maps.keys()
	keys.sort()
	for key: Variant in keys:
		var row: Dictionary = _maps[key]
		lines.append("| %s | %d | %s |" % [key, int(row["visits"]), _minutes(row["active"])])
	lines.append("")
	return "\n".join(lines)


## Writes `<stamp>.md` and `<stamp>.json` under `dir` and returns the Markdown path, or "" if
## the directory could not be written.
func write_report(dir: String = DEFAULT_REPORT_DIR) -> String:
	if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
		push_warning("SessionClock: could not create %s." % dir)
		return ""
	var stamp := Time.get_datetime_string_from_system(false, false).replace(":", "-")
	var base := dir.path_join("session_clock_%s" % stamp)
	var markdown := FileAccess.open(base + ".md", FileAccess.WRITE)
	if markdown == null:
		push_warning("SessionClock: could not write %s.md." % base)
		return ""
	markdown.store_string(report_markdown())
	markdown.close()
	var json := FileAccess.open(base + ".json", FileAccess.WRITE)
	if json != null:
		var data := to_dict()
		data["beat_rows"] = beat_rows()
		json.store_string(JSON.stringify(data, "\t"))
		json.close()
	return base + ".md"


static func _minutes(seconds: Variant) -> String:
	return "%.1f" % (float(seconds) / 60.0)
