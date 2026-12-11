extends Node
## Debug-build-only state console interpreter, hosted by the Weftlumin console panel
## (`weftlumin/panels/console_panel.gd`). Inert until a host enables it with host_in_panel().

signal log_changed

const DEBUG_CAUSE_PREFIX := "[debug] "
## Durable, write-once tamper marker: any save the console touched carries it,
## so debug-mutated state is never mistaken for honest play. Deliberately not
## settable from the console itself — see _command_flag().
const USED_FLAG := "dev_console_used"

var _enabled: bool = false
var _log_entries: Array[Dictionary] = []
var _history: Array[String] = []
var _history_cursor: int = 0
var _command_audit: Array[String] = []
var _session_marked_used: bool = false


static func is_debug_caused(cause: String) -> bool:
	return cause.begins_with(DEBUG_CAUSE_PREFIX)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_unhandled_key_input(false)


func execute_command(raw_command: String) -> bool:
	if not _enabled:
		return false
	var command := raw_command.strip_edges()
	if command.is_empty():
		_append_error("Enter a command. Type 'help' for the command list.")
		return false
	_history.append(command)
	_history_cursor = _history.size()
	_command_audit.append(command)
	_append_line("> %s" % command)
	_mark_session_used()
	_record_playtest_interference(command)

	var args := command.split(" ", false)
	var verb := args[0].to_lower()
	match verb:
		"flag":
			return _command_flag(args)
		"flags":
			return _command_flags(args)
		"soul":
			return _command_soul(args)
		"gp":
			return _command_gp(args)
		"rep":
			return _command_rep(args)
		"standing":
			return _command_standing(args)
		"why":
			return _command_why(args)
		"renown", "infamy":
			return _command_renown(args, verb)
		"item":
			return _command_item(args)
		"treat":
			return _command_treat(args)
		"quest":
			return _command_quest(args)
		"phase":
			return _command_phase(args)
		"goto":
			return _command_goto(args)
		"respawn":
			return _command_respawn_now(args)
		"help":
			if args.size() != 1:
				return _usage("help")
			_append_line("flag <name> [true|false]  |  flags [filter]")
			_append_line("soul <value>  |  soul trace  |  gp <value>")
			_append_line("rep <faction> <delta>  |  standing <faction>")
			_append_line("renown <delta>  |  infamy <delta>")
			_append_line("why <faction|renown|infamy>")
			_append_line("item <item_id> [count]")
			_append_line("treat <member_id> <location> [service-test|field-test] [practitioner_id]")
			_append_line("quest offer <quest_id>")
			_append_line("quest complete <quest_id> (unavailable: provenance guard)")
			_append_line("phase <morning|afternoon|evening|night|next>")
			_append_line("goto <scene-or-hub-id>  |  help  |  clear")
			_append_line("%srespawn now <table:slot>  |  %sclear slot <table:slot>" % [
				DEBUG_CAUSE_PREFIX, DEBUG_CAUSE_PREFIX
			])
			return true
		"clear":
			if args.size() > 1 and args[1].to_lower() == "slot":
				return _command_clear_slot(args)
			if args.size() != 1:
				return _usage("clear")
			_log_entries.clear()
			_append_line("Cleared console log.")
			return true
		_:
			_append_error("Unknown command '%s'. Type 'help' for the command list." % args[0])
			return false


func _command_flag(args: PackedStringArray) -> bool:
	if args.size() < 2 or args.size() > 3 or args[1].is_empty():
		return _usage("flag <name> [true|false]")
	# The tamper marker exists so a debug-touched save can never look clean.
	# The console must not be able to erase its own evidence — and the
	# once-per-session guard in _mark_session_used() means a cleared marker
	# would never be re-set.
	if args[1] == USED_FLAG:
		return _refuse(
			"'%s' is the debug tamper marker and cannot be set from the console." % USED_FLAG
		)
	var value := true
	if args.size() == 3:
		var normalized := args[2].to_lower()
		if normalized not in ["true", "false"]:
			return _usage("flag <name> [true|false]")
		value = normalized == "true"
	GameState.set_flag(args[1], value)
	var stored: Variant = GameState.get_flag(args[1], false)
	_append_line("Set flag %s = %s." % [args[1], str(stored)])
	return true


func _command_flags(args: PackedStringArray) -> bool:
	if args.size() > 2:
		return _usage("flags [filter]")
	var filter := args[1].to_lower() if args.size() == 2 else ""
	var names: Array[String] = []
	for key: Variant in GameState.flags.keys():
		var flag_name := str(key)
		if filter.is_empty() or filter in flag_name.to_lower():
			names.append(flag_name)
	names.sort()
	if names.is_empty():
		_append_line("No flags match '%s'." % filter if not filter.is_empty() else "No flags are set.")
		return true
	_append_line("Flags (%d):" % names.size())
	for flag_name: String in names:
		var value: Variant = GameState.get_flag(flag_name, false)
		_append_line("%s = %s" % [flag_name, str(value)])
	return true


func _command_soul(args: PackedStringArray) -> bool:
	if args.size() == 2 and args[1].to_lower() in ["trace", "log"]:
		var entries := GameState.soul_log_entries()
		_append_line("Soul log (%d):" % entries.size())
		for entry: Dictionary in entries:
			_append_line(JSON.stringify(entry))
		return true
	if args.size() != 2 or not args[1].is_valid_float():
		return _usage("soul <value>")
	var value := args[1].to_float()
	if is_nan(value) or is_inf(value):
		return _usage("soul <value>")
	GameState.set_soul_meter_with_cause(value, "dev_console:soul")
	_append_line("Set Soul Meter to %s." % GameState.soul_meter)
	return true


func _command_gp(args: PackedStringArray) -> bool:
	if args.size() != 2 or not args[1].is_valid_int():
		return _usage("gp <value>")
	GameState.set_gp(args[1].to_int())
	_append_line("Set GP to %d." % GameState.gp)
	return true


func _command_rep(args: PackedStringArray) -> bool:
	if args.size() != 3 or not args[2].is_valid_float():
		return _usage("rep <faction> <delta>")
	var faction := args[1]
	if not _is_known_faction(faction):
		_append_error("Unknown faction '%s'." % faction)
		return false
	var delta := args[2].to_float()
	if is_nan(delta) or is_inf(delta):
		return _usage("rep <faction> <delta>")
	var cause := DEBUG_CAUSE_PREFIX + "console rep %s %s" % [faction, _signed(delta)]
	Reputation.record("player", faction, delta, cause)
	_append_line(
		"Recorded %s reputation %s; standing is %s. Cause: %s"
		% [faction, _signed(delta), Reputation.standing(faction), cause]
	)
	return true


func _command_standing(args: PackedStringArray) -> bool:
	if args.size() != 2:
		return _usage("standing <faction>")
	var faction := args[1]
	if not _is_known_faction(faction):
		_append_error("Unknown faction '%s'." % faction)
		return false
	_append_line("%s standing: %s (%s)." % [
		faction, Reputation.standing(faction), Reputation.band(faction)
	])
	return true


func _command_why(args: PackedStringArray) -> bool:
	if args.size() != 2:
		return _usage("why <faction|renown|infamy>")
	var target := args[1].to_lower()
	if target == "renown":
		return _show_renown_reasons(&"reputation", "renown")
	if target == "infamy":
		return _show_renown_reasons(&"infamy", "infamy")
	if not _is_known_faction(target):
		_append_error("Unknown faction '%s'." % target)
		return false
	var events: Array[ReputationEvent] = Reputation.why(target)
	if events.is_empty():
		_append_line("No recorded reasons for %s." % target)
		return true
	_append_line("Why %s:" % target)
	for event: ReputationEvent in events:
		_append_line("%s %s — %s" % [_signed(event.delta), event.scene, event.cause])
	return true


func _command_renown(args: PackedStringArray, kind: String) -> bool:
	if args.size() != 2 or not args[1].is_valid_float():
		return _usage("%s <delta>" % kind)
	var delta := args[1].to_float()
	if is_nan(delta) or is_inf(delta):
		return _usage("%s <delta>" % kind)
	var cause := DEBUG_CAUSE_PREFIX + "console %s %s" % [kind, _signed(delta)]
	if kind == "renown":
		Renown.gain_reputation("player", delta, cause)
		_append_line("Recorded renown %s; total is %s. Cause: %s" % [
			_signed(delta), Renown.reputation(), cause
		])
	else:
		Renown.gain_infamy("player", delta, cause)
		_append_line("Recorded infamy %s; total is %s. Cause: %s" % [
			_signed(delta), Renown.infamy(), cause
		])
	return true


func _show_renown_reasons(kind: StringName, label: String) -> bool:
	var events: Array[RenownEvent] = Renown.why(kind)
	if events.is_empty():
		_append_line("No recorded reasons for %s." % label)
		return true
	_append_line("Why %s:" % label)
	for event: RenownEvent in events:
		_append_line("%s %s — %s" % [_signed(event.delta), event.scene, event.cause])
	return true


func _command_item(args: PackedStringArray) -> bool:
	if args.size() < 2 or args.size() > 3:
		return _usage("item <item_id> [count]")
	var item_id := args[1]
	if not _is_known_item(item_id):
		_append_error("Unknown item '%s'." % item_id)
		return false
	var count := 1
	if args.size() == 3:
		if not args[2].is_valid_int() or args[2].to_int() <= 0:
			return _usage("item <item_id> [count]")
		count = args[2].to_int()
	for index: int in range(count):
		var added: InventoryItem = GameState.inventory.create_and_add_item(item_id)
		if added == null:
			_append_error("Inventory refused item '%s' after %d added." % [item_id, index])
			return false
	_append_line("Added %d × %s; inventory now has %d." % [
		count, item_id, GameState.item_count(item_id)
	])
	return true


## Lab fixture for task 10A: drives InjuryTreatment through its real quote/commit path with
## the test cards. Never bypasses the coordinator.
func _command_treat(args: PackedStringArray) -> bool:
	if args.size() < 3 or args.size() > 5:
		return _usage("treat <member_id> <location> [card] [practitioner_id]")
	var patient := InjuryTreatment.member_by_id(GameState, args[1])
	if patient == null:
		return _refuse("No party member '%s'." % args[1])
	var record: Dictionary = patient.injuries.get(args[2], {})
	if record.is_empty():
		return _refuse("%s has no %s injury." % [patient.display_name, args[2]])
	var card := args[3] if args.size() > 3 else "service-test"
	var identity := CombatInjury.record_identity(record)
	var intent := {
		"patient_id": args[1], "instance_id": identity["instance_id"], "revision": identity["revision"],
		"card_id": card, "provider_id": "test-healer",
		"practitioner_id": args[4] if args.size() > 4 else args[1],
	}
	var combat_active: bool = Battle.session_active or (Battle.controller != null and not Battle.ended)
	var quoted := InjuryTreatment.quote(intent, GameState, combat_active)
	if not bool(quoted["allowed"]):
		return _refuse("Treatment refused (%s): %s" % [quoted["blocked_by"], quoted["message"]])
	intent["expected_cost"] = quoted["cost"]
	var result := InjuryTreatment.commit(intent, GameState, combat_active)
	if not bool(result["allowed"]):
		return _refuse("Treatment refused (%s): %s" % [result["blocked_by"], result["message"]])
	_append_line("Treated %s's %s with %s; paid %s." % [patient.display_name, args[2], card, str(result["paid"])])
	return true


func _command_quest(args: PackedStringArray) -> bool:
	if args.size() != 3 or args[1] not in ["offer", "complete"]:
		return _usage("quest offer|complete <quest_id>")
	if not args[2].is_valid_int():
		return _usage("quest offer|complete <quest_id>")
	var quest := _quest_for_id(args[2].to_int())
	if quest == null:
		_append_error("Unknown quest id '%s'." % args[2])
		return false
	if args[1] == "complete":
		_append_error(
			"Quest completion is unavailable: QuestRegistry.debug_force_complete() cannot "
			+ "accept tagged provenance for consequence-ledger writes."
		)
		return false
	# QuestRegistry.offer() is a no-op on an already-completed quest (its
	# side-effect block is guarded by `newly_started`), so reporting success
	# would tell the operator a state was reached that was not.
	if QuestRegistry.is_done(quest):
		return _refuse(
			"Quest %d (%s) is already completed; offer() will not reopen it."
			% [quest.id, quest.quest_name]
		)
	var already_active := QuestRegistry.is_active(quest)
	QuestRegistry.offer(quest)
	if already_active:
		_append_line("Quest %d: %s was already active." % [quest.id, quest.quest_name])
	else:
		_append_line("Offered quest %d: %s." % [quest.id, quest.quest_name])
	return true


func _command_phase(args: PackedStringArray) -> bool:
	if args.size() != 2:
		return _usage("phase <morning|afternoon|evening|night|next>")
	var requested := StringName(args[1].to_lower())
	if requested == &"next":
		var next: StringName = WorldClock.advance(DEBUG_CAUSE_PREFIX + "console phase next")
		_append_line("Advanced world phase to %s." % next)
		return true
	if not WorldClock.PHASES.has(requested):
		return _usage("phase <morning|afternoon|evening|night|next>")
	var changed: bool = WorldClock.set_phase(
		requested, DEBUG_CAUSE_PREFIX + "console phase %s" % requested
	)
	if not changed:
		_append_error("WorldClock refused phase '%s'." % requested)
		return false
	_append_line("Set world phase to %s." % WorldClock.phase())
	return true


func _command_goto(args: PackedStringArray) -> bool:
	if args.size() != 2:
		return _usage("goto <scene-or-hub-id>")
	var target := args[1]
	var location: LocationDefinition = LocationRegistry.by_id(StringName(target))
	if location == null:
		location = LocationRegistry.by_scene(target)
	var scene_path := target
	if location != null:
		if not location.allowed_gameplay:
			_append_error("Location '%s' is not a gameplay destination." % target)
			return false
		scene_path = location.scene_path
	elif not GameFlow.GAMEPLAY_SCENES.has(target):
		_append_error("Unknown gameplay scene or location id '%s'." % target)
		return false
	var traveled: bool = GameFlow.travel(scene_path)
	if not traveled:
		_append_error("GameFlow refused travel to '%s'." % scene_path)
		return false
	_append_line("Requested GameFlow travel to %s." % scene_path)
	return true


## `[debug] respawn now <table:slot>` (§4.10): forgets the slot's state so it is eligible today,
## takes the scene's spawn-slot hostiles off the field and runs `SpawnDirector.populate()` again,
## exactly as re-entering the scene on the same day would. The roll is E4.1's and unchanged: the
## same save on the same day rolls the same result, `empty` included.
func _command_respawn_now(args: PackedStringArray) -> bool:
	if args.size() != 3 or args[1].to_lower() != "now":
		return _usage("respawn now <table:slot>")
	var target := _spawn_target(args[2])
	if target.is_empty():
		return false
	var scene_root: Node = target["scene_root"]
	var key := str(target["key"])
	var director: SpawnDirector = SaveGame.spawn_director
	_despawn_slot_hostiles(scene_root, target["prefixes"])
	var data: Dictionary = director.to_dict()
	(data["slots"] as Dictionary).erase(key)
	director.from_dict(data)
	var spawned := director.populate(scene_root)
	var state: Dictionary = director.slot_state(str(target["table_id"]), str(target["slot_id"]))
	var mine := 0
	for hostile: Hostile in spawned:
		if String(hostile.group_id).begins_with(key + ":"):
			mine += 1
	var outcome := "spawned nothing (refused table or missing anchor; see the error log)"
	if mine > 0:
		outcome = "spawned %d × %s as %s" % [
			mine, (state["members"] as Array)[0]["archetype_id"], state["group_id"]
		]
	elif not state.is_empty() and bool(state["blocked_by_cap"]):
		outcome = "blocked by the scene's max_alive cap"
	elif not state.is_empty() and int(state["cleared_day"]) != SpawnDirector.NEVER_CLEARED:
		outcome = "rolled empty; cleared on day %d" % int(state["cleared_day"])
	_append_line("%srespawn now %s: %s (day %d)." % [
		DEBUG_CAUSE_PREFIX, key, outcome, WorldClock.day_index()
	])
	return true


## `[debug] clear slot <table:slot>`: takes the slot's hostiles off the field and records the slot
## as cleared today, the state a defeated pack leaves; it rolls again after its cadence.
func _command_clear_slot(args: PackedStringArray) -> bool:
	if args.size() != 3:
		return _usage("clear slot <table:slot>")
	var target := _spawn_target(args[2])
	if target.is_empty():
		return false
	var key := str(target["key"])
	var director: SpawnDirector = SaveGame.spawn_director
	var removed := _despawn_slot_hostiles(target["scene_root"], [key + ":"])
	var day := WorldClock.day_index()
	var data: Dictionary = director.to_dict()
	var slots: Dictionary = data["slots"]
	var row: Dictionary = slots.get(key, {
		"group_id": "", "spawned_day": SpawnDirector.NEVER_CLEARED, "members": [],
	})
	row["members"] = []
	row["cleared_day"] = day
	row["blocked_by_cap"] = false
	slots[key] = row
	director.from_dict(data)
	_append_line("%sclear slot %s: removed %d hostile(s); cleared on day %d." % [
		DEBUG_CAUSE_PREFIX, key, removed, day
	])
	return true


## Resolves `<table:slot>` against the spawn tables of the current gameplay scene. Refuses during
## combat (the field's hostiles are the battle's) and outside a scene. Returns {} after an error.
func _spawn_target(text: String) -> Dictionary:
	var combat_active: bool = Battle.session_active or (Battle.controller != null and not Battle.ended)
	if combat_active:
		_refuse("Spawn slots cannot change during combat.")
		return {}
	var scene_root: Node = get_tree().current_scene
	if scene_root == null or scene_root.scene_file_path.is_empty():
		_refuse("No gameplay scene is loaded.")
		return {}
	var parts := text.split(":")
	if parts.size() != 2 or parts[0].is_empty() or parts[1].is_empty():
		_usage("<table:slot>")
		return {}
	var tables := SpawnDirector.tables_for_scene(scene_root.scene_file_path)
	var prefixes: Array[String] = []
	var found := false
	for table: Dictionary in tables:
		for slot: Dictionary in table["slots"]:
			prefixes.append(SpawnDirector.slot_key(str(table["id"]), str(slot["id"])) + ":")
			found = found or (str(table["id"]) == parts[0] and str(slot["id"]) == parts[1])
	if not found:
		_refuse("No spawn slot '%s' targets %s." % [text, scene_root.scene_file_path])
		return {}
	return {
		"scene_root": scene_root, "table_id": parts[0], "slot_id": parts[1],
		"key": SpawnDirector.slot_key(parts[0], parts[1]), "prefixes": prefixes,
	}


## Removes the live hostiles whose slot group starts with one of `prefixes`. Returns the count.
func _despawn_slot_hostiles(scene_root: Node, prefixes: Array) -> int:
	var doomed: Array[Hostile] = []
	for node: Node in scene_root.find_children("*", "", true, false):
		var hostile := node as Hostile
		if hostile == null:
			continue
		for prefix: Variant in prefixes:
			if String(hostile.group_id).begins_with(str(prefix)):
				doomed.append(hostile)
				break
	for hostile: Hostile in doomed:
		# Freed now, not queued: a re-roll reuses the node names in the same frame, and a
		# just-spawned hostile's deferred `sync_cell()` must not run on a detached node.
		hostile.free()
	return doomed.size()


func _quest_for_id(quest_id: int) -> Quest:
	for quest: Quest in QuestRegistry.all_quests():
		if quest.id == quest_id:
			return quest
	return null


func _is_known_faction(faction: String) -> bool:
	return _script_constants_contain(FactionIds as Script, faction)


func _is_known_item(item_id: String) -> bool:
	return _script_constants_contain(ItemIds as Script, item_id)


func _script_constants_contain(script: Script, expected: String) -> bool:
	var constants: Dictionary = script.get_script_constant_map()
	for value: Variant in constants.values():
		if value is String and value == expected:
			return true
	return false


func _signed(value: float) -> String:
	return ("+" if value >= 0.0 else "") + str(value)


func log_entries() -> Array[Dictionary]:
	return _log_entries.duplicate(true)


func last_log_entry() -> Dictionary:
	if _log_entries.is_empty():
		return {}
	return _log_entries.back().duplicate(true)


func commands_run() -> Array[String]:
	return _command_audit.duplicate()


func history_previous() -> String:
	if _history.is_empty():
		return ""
	_history_cursor = maxi(0, _history_cursor - 1)
	return _history[_history_cursor]


func history_next() -> String:
	if _history.is_empty():
		return ""
	_history_cursor = mini(_history.size(), _history_cursor + 1)
	if _history_cursor == _history.size():
		return ""
	return _history[_history_cursor]


## Weftlumin panel seam (architecture §4.5.5, §4.12). The panel that owns this instance
## enables the interpreter; the shell owns activation, bindings and pause. Refused in release
## builds and outside the tree. Interpreter and provenance rules are unchanged.
func host_in_panel() -> bool:
	if not OS.is_debug_build() or not is_inside_tree():
		return false
	if not _enabled:
		_enabled = true
		_begin_session()
	return true


func _begin_session() -> void:
	_log_entries.clear()
	_history.clear()
	_history_cursor = 0
	_command_audit.clear()
	_session_marked_used = false


func _mark_session_used() -> void:
	if _session_marked_used:
		return
	_session_marked_used = true
	GameState.set_flag("dev_console_used", true)


func _record_playtest_interference(command: String) -> void:
	var recorder: Node = get_node_or_null("/root/PlaytestRecorder")
	if recorder == null or not recorder.has_method("append_event"):
		return
	recorder.call("append_event", &"dev_console_command", {"command": command})


func _append_line(text: String) -> void:
	_log_entries.append({"text": text, "error": false})
	log_changed.emit()


func _append_error(text: String) -> void:
	_log_entries.append({"text": "ERROR: %s" % text, "error": true})
	log_changed.emit()


func _usage(command: String) -> bool:
	_append_error("Bad arguments for '%s'. Type 'help' for usage." % command)
	return false


## A well-formed command the console deliberately declines to perform.
func _refuse(reason: String) -> bool:
	_append_error(reason)
	return false
