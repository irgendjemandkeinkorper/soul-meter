extends GdUnitTestSessionHook
## Order-dependent test leaks (2026-12-09): after each suite, compares the shared game state with
## what the suite found and prints one `TEST-STATE-LEAK` line naming the suite that changed it.
## A suite that changes it and puts it back prints nothing. Report-only: it never fails a run and
## never restores anything, so a leak stays visible until its suite's teardown is fixed.
## Registered in project.godot (`gdunit4/hooks/session_hooks`).
##
## The 2026-12-08 CI failure is the case it is for: a perk suite husked the Gauge, restored Soul
## but not the flags, and four later suites read the recovery ceiling (Soul 25).

const AUTOLOADS := ["GameState", "Reputation", "Renown", "QuestRegistry", "SaveGame"]

var _before: Dictionary = {}
var _leaks := 0


func _init() -> void:
	super("SoulMeterStateLeak", "Prints a TEST-STATE-LEAK line for each suite that leaves the shared game state changed.")


func startup(_session: GdUnitTestSession) -> GdUnitResult:
	_before = _state()
	GdUnitSignals.instance().gdunit_event.connect(_on_event)
	return GdUnitResult.success()


func shutdown(_session: GdUnitTestSession) -> GdUnitResult:
	if GdUnitSignals.instance().gdunit_event.is_connected(_on_event):
		GdUnitSignals.instance().gdunit_event.disconnect(_on_event)
	print("TEST-STATE-LEAK summary: %d suite(s) left shared state changed" % _leaks)
	return GdUnitResult.success()


func _on_event(event: GdUnitEvent) -> void:
	if event.type() != GdUnitEvent.TESTSUITE_AFTER:
		return
	var after := _state()
	var changed := changed_keys(_before, after)
	if not changed.is_empty():
		_leaks += 1
		print("TEST-STATE-LEAK %s changed: %s" % [event.resource_path(), ", ".join(changed)])
	# The next suite is judged against what it found, so each leak is named once.
	_before = after


## The keys of `after` whose values differ from `before` (keys either side lacks count).
static func changed_keys(before: Dictionary, after: Dictionary) -> PackedStringArray:
	var changed := PackedStringArray()
	for key: String in after:
		if not before.has(key) or str(before[key]) != str(after[key]):
			changed.append(key)
	for key: String in before:
		if not after.has(key):
			changed.append(key)
	return changed


## `value` as text that ignores dictionary key order, so a teardown that restores the same entries
## in another order is not a leak.
static func canonical(value: Variant) -> String:
	if value is Dictionary:
		var keys: Array = (value as Dictionary).keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
		var parts := PackedStringArray()
		for key: Variant in keys:
			parts.append("%s:%s" % [str(key), canonical((value as Dictionary)[key])])
		return "{%s}" % ",".join(parts)
	if value is Array:
		var parts := PackedStringArray()
		for item: Variant in value:
			parts.append(canonical(item))
		return "[%s]" % ",".join(parts)
	return var_to_str(value)


## A flat picture of the shared state: Soul, each flag by name, the party's ids, and each other
## autoload's whole save dictionary, every value already turned into `canonical` text. Text, not
## the values themselves: a live dictionary kept here would change along with the game's.
func _state() -> Dictionary:
	var state := _raw_state()
	for key: String in state:
		state[key] = canonical(state[key])
	return state


func _raw_state() -> Dictionary:
	var root := (Engine.get_main_loop() as SceneTree).root
	var state := {}
	var game_state := root.get_node_or_null("GameState")
	if game_state != null:
		state["GameState.soul_meter"] = game_state.get("soul_meter")
		state["GameState.soul_lowest"] = game_state.get("soul_lowest")
		var flags: Dictionary = game_state.get("flags")
		for flag: Variant in flags:
			state["GameState.flags.%s" % flag] = flags[flag]
		var ids := PackedStringArray()
		for member: Variant in game_state.get("party"):
			ids.append(str(member.get("id")) if member != null else "<null>")
		state["GameState.party"] = ids
	for name: String in AUTOLOADS.slice(1):
		var node := root.get_node_or_null(name)
		if node == null:
			continue
		if name == "SaveGame":
			state["SaveGame.zhavar"] = node.get("zhavar")
		elif node.has_method("to_dict"):
			state[name] = node.call("to_dict")
	return state
