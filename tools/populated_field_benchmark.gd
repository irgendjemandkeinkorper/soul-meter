extends SceneTree
## #282 F2 measurement-only benchmark for the D9 scale budget: a populated field.
##
## Mirrors `populated_grid_benchmark.gd`. It loads a production field through GameFlow, adds
## 100 synthesized `Hostile` instances registered through `FieldMap.register_hostile`, measures
## the idle field (no session: Area2D sensors only), then opens an ambient session through the
## production alert path, admits every synthesized hostile, and measures in-session frame time
## plus per-decision enemy AI wall-clock time while the party only yields or guards.
##
## This is provisional instrumentation. It does not optimize anything (AI batching, off-screen
## skipping and per-tick budgets are later #282 slices) and it is not reference-hardware
## acceptance evidence.
##
## Canonical invocation:
##   godot --headless --path . --script res://tools/populated_field_benchmark.gd -- --settle-ms 2000
## `--raw-samples` after the `--` adds every raw sample array under `measurement.raw_samples`;
## `--decision-target N` shortens (or lengthens) the decision window from its one-round default.
## `--attribute-listeners` adds `session.listeners`: self time per synchronous listener on the
## controller's `event_emitted` and Battle's `combat_event` / `turn_resolved` during the decision
## window. The proxies cost time of their own, so do not compare an attributed run's timings
## with an unattributed one.
## `--event-dump PATH` writes every controller event of the decision window (type, actor, target
## and the whole payload with its snapshot) to PATH, one base64 `var_to_bytes` record per line.
## Run it with `SOUL_METER_FIXED_DICE=1` before and after a controller change and compare the two
## files with `tools/compare_event_streams.gd` (#642). Writing costs time, so a dumped run's
## timings are not comparable with an undumped one.
## Enemy turns spread over frames the way the game paces them (#175): the field HUD binds the
## controller with `BattleInterface.ENEMY_TURN_BUDGET_MS`, and the windows below wait for the
## party's turn before acting. An enemy decision is timed from the previous decision, the ally's
## call, or the moment the benchmark yields the frame the HUD resumes it in, whichever is last.
## `--turn-budget-ms MS` overrides the budget for the decision and planner windows; 0 resolves a
## whole enemy phase inside the ally's call, as before pacing.
## `--phase-capture-dir DIR` saves the frame at a few points of the decision window's first enemy
## phase that lasts PHASE_CAPTURE_FRAMES' last frame or longer, and the party's first frame after
## it, with the bar's state in DIR/phase_captures.json (rendered evidence that the bar waits and
## the field moves).
## #603 opt-in comparison: --planner-variant none|full|cached|fallback24 --planner-output PATH.
## Timing-only reruns: --planner-reuse-legibility PATH keeps previously inspected evidence.
## Use tools/planner_spike/measure_capped.py for isolated, memory-capped rendered evidence.
## #663 render attribution (rendered runs only): `--render-ablate` stops after the in-session
## window and hides one group of visuals at a time, recording frame interval, the viewport's CPU
## and GPU render time and draw calls; `--capture-dir DIR` also saves the frame, the hex grid alone
## and the CombatOverlay alone as PNGs; `--render-output PATH` writes the report to PATH. Method
## and results: docs/qa/fr904-idle-frame-2026-12-06/.

const PerformanceBenchmark := preload("res://tools/performance_benchmark.gd")
## Loaded at runtime, never preloaded: it names `Hostile`, `FieldMap` and `Battle`, whose
## scripts reference autoloads that do not exist yet when a `--script` harness is compiled.
const SYNTHESIZER_SCRIPT := "res://tools/populated_field_synthesizer.gd"

const BENCHMARK_ID := "FR-904"
const SCENARIO_ID := "populated-field"
const TARGET_SCENE := "res://world/test_room.tscn"
const MAIN_MENU_SCENE := "res://ui/screens/main_menu.tscn"
## D9: "100 hostiles on a map is a presence budget".
const HOSTILE_COUNT := 100
const PARTY_SIZE := 3
## D9: "enemy AI decision <= 2 ms averaged over a round on the FR-904 hardware". Reported as
## the reference line next to the measured mean; never a gate in this harness.
const D9_DECISION_BUDGET_MS := 2.0
const D9_SOURCE := "docs/architecture-same-map-combat.md D9"
## Benchmark fixture: keeps the party standing through every decision pass so the session
## cannot end in a defeat mid-measurement. Not a balance value.
const FIXTURE_ALLY_HP := 1_000_000
const WARMUP_FRAMES := 120
const SAMPLE_COUNT := 600
const DEFAULT_SETTLE_DURATION_MS := 2000
const STAGE_TIMEOUT_FRAMES := 1800
## The decision window drives ally turns (yield, or guard once the charge-time scheduler
## refuses a third consecutive wait) until this many enemy decisions were timed: one per
## admitted hostile, which is the "round" D9 words its budget over. Admission delays mean the
## first few ally turns usually resolve no enemy at all; those turns are kept and reported as
## the pure event/presentation overhead of a turn with no decision.
const DECISION_TARGET := HOSTILE_COUNT
## Bound on ally turns driven while chasing the target, so a session whose enemies never
## become ready cannot run the harness forever.
const ALLY_TURN_CAP := 60
const DECISION_EVENT_TYPES: Array[StringName] = [&"action_resolved", &"action_refused"]
## Frames one enemy phase may take before a window gives up on it.
const PHASE_FRAME_CAP := 2000
## Phase frames `--phase-capture-dir` saves, plus the party's first frame after the phase.
const PHASE_CAPTURE_FRAMES: Array[int] = [1, 6, 12]

var _errors: Array[String] = []
var _game_flow: Node
var _game_state: Node
var _battle: Node
var _synthesizer: Script
var _field: Node
var _synthesized: Array = []
var _planned_cells: Array[Vector2i] = []
var _enemy_ids: Dictionary = {}
## Enemy decisions timed by `_on_controller_event`, and the mark the next one is timed from.
var _decision_ms: Array[float] = []
var _mark_usec := 0
var _phase_captures: Array[Dictionary] = []
var _phase_captures_done := false
var _first_alert_usec := -1
var _session_active_usec := -1
var _hud_visible_usec := -1
var _synthesis_ms := -1.0
var _setup_frame_times_ms: Array[float] = []
var _settle_gate: Dictionary = {}
var _idle_settle_gate: Dictionary = {}
var _admission: Dictionary = {}
var _nodes_before_synthesis := -1
var _nodes_after_synthesis := -1
var _off_plan_count := -1
var _off_plan_examples: Array[Dictionary] = []
var _wrapped: Array[Dictionary] = []
var _listener_totals: Dictionary = {}  ## String label -> {calls, self_usec, max_usec}
var _listener_child_usec: Array = []
var _event_dump: FileAccess


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_game_flow = root.get_node_or_null("GameFlow")
	_game_state = root.get_node_or_null("GameState")
	_battle = root.get_node_or_null("Battle")
	if _game_flow == null or _game_state == null or _battle == null:
		_add_error("Required GameFlow, GameState, or Battle autoload was unavailable.")
		_finish_with_error()
		return
	if not await _prime_game_flow():
		_finish_with_error()
		return
	_prepare_party()
	_synthesizer = load(SYNTHESIZER_SCRIPT) as Script
	if _synthesizer == null:
		_add_error("Could not load the populated-field synthesizer.")
		_finish_with_error()
		return
	_field = _battle.call("_current_field_map") as Node
	if _field == null:
		_add_error("The primed field scene exposes no FieldMap.")
		_finish_with_error()
		return
	# Let arrival hooks, follower spawning and the authored hostiles' initial overlap checks
	# run before anything is measured; a spontaneous session here would poison the idle window.
	for _frame: int in 10:
		await process_frame
	if bool(_battle.get("session_active")):
		_add_error("A session opened on arrival; the idle window needs an unalerted field.")
		_finish_with_error()
		return

	_nodes_before_synthesis = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var synthesis_started := Time.get_ticks_usec()
	_planned_cells = _synthesizer.call("plan_for_field", _field, HOSTILE_COUNT)
	if _planned_cells.size() != HOSTILE_COUNT:
		_add_error(
			"Planned %d placement cells, needed %d." % [_planned_cells.size(), HOSTILE_COUNT]
		)
		_finish_with_error()
		return
	_synthesized = _synthesizer.call("synthesize_on_field", _field, _planned_cells)
	_synthesis_ms = _elapsed_ms(synthesis_started, Time.get_ticks_usec())
	if _synthesized.size() != HOSTILE_COUNT:
		_add_error("Synthesized %d hostiles, needed %d." % [_synthesized.size(), HOSTILE_COUNT])
		_finish_with_error()
		return
	await process_frame
	_nodes_after_synthesis = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	if not bool(_synthesizer.call("hostiles_are_distinct", _synthesized)):
		_add_error("Two synthesized hostiles share one field cell.")
	# Read placement now: once the session runs, CombatOverlay moves the field nodes of every
	# hostile the scheduler moved, and that is combat, not a placement defect.
	_off_plan_count = int(_synthesizer.call("hostiles_off_plan", _synthesized, _planned_cells))
	_off_plan_examples = _synthesizer.call("off_plan_examples", _synthesized, _planned_cells, 3)
	# The sensors' deferred initial-overlap checks run on physics frames; wait for them.
	for _frame: int in 10:
		await process_frame
	if bool(_battle.get("session_active")):
		_add_error("Synthesis alerted a hostile; the keep-clear zones did not hold.")
		_finish_with_error()
		return
	# #603 is explicitly opt-in. No production controller or default benchmark path changes.
	if OS.get_cmdline_user_args().has("--planner-variant"):
		await _run_planner_spike()
		return

	# Window 1: the populated field with no session. This is the FR-904 field metric. The
	# TIME_PROCESS monitor publishes the worst frame of the last second, so the same fixed
	# settle discard the grid benchmark uses keeps synthesis out of the idle window.
	_idle_settle_gate = await _discard_post_setup_warmup("synthesis_complete")
	for _frame: int in WARMUP_FRAMES:
		await process_frame
	var idle_samples := await _sample_window(SAMPLE_COUNT)

	# Window 2: open the session through the production alert path and admit the rest.
	_start_setup_phase_sampling()
	if not await _open_session():
		_stop_setup_phase_sampling()
		_finish_with_error()
		return
	_admit_remaining()
	_apply_ally_hp_fixture()
	_settle_gate = await _discard_post_setup_warmup("all_hostiles_admitted")
	_stop_setup_phase_sampling()
	for _frame: int in WARMUP_FRAMES:
		await process_frame
	var session_samples := await _sample_window(SAMPLE_COUNT)
	# #663: opt-in render attribution of the admitted, idle fight. It prints its own report.
	if OS.get_cmdline_user_args().has("--render-ablate"):
		await _run_render_ablation()
		return

	# Window 3: enemy AI decisions.
	var attribute := OS.get_cmdline_user_args().has("--attribute-listeners")
	if attribute:
		_wrap_listeners()
	var ally_turns := await _run_decision_window()
	if attribute:
		_unwrap_listeners()

	var report := create_scenario_report(
		idle_samples,
		session_samples,
		ally_turns,
		_admission,
		_environment_report(),
		_scenario_details(),
		SAMPLE_COUNT,
		WARMUP_FRAMES,
		_elapsed_ms(_first_alert_usec, _session_active_usec),
		_setup_frame_times_ms,
		_settle_gate,
		_elapsed_ms(_first_alert_usec, _hud_visible_usec),
		_requested_decision_target(),
		_idle_settle_gate,
	)
	if OS.get_cmdline_user_args().has("--raw-samples"):
		var decision_ms: Array[float] = []
		for turn: Dictionary in ally_turns:
			decision_ms.append_array(turn.get("decision_ms", []))
		var measurement := report.get("measurement", {}) as Dictionary
		measurement["raw_samples"] = {
			"idle_field": idle_samples.duplicate(true),
			"session": session_samples.duplicate(true),
			"setup_frame_time_ms": _setup_frame_times_ms.duplicate(),
			"admission_per_hostile_ms": (_admission.get("per_hostile_ms", []) as Array).duplicate(),
			"decision_ms": decision_ms,
		}
		report["measurement"] = measurement
	if attribute:
		var session := report.get("session", {}) as Dictionary
		session["listeners"] = _listener_report()
		report["session"] = session
	if not _errors.is_empty():
		report["status"] = "error"
		report["errors"] = _errors.duplicate()
	print(JSON.stringify(report))
	quit(0 if _errors.is_empty() else 1)


# --- session phase ---


## Opens the session the way play does: the first synthesized hostile accepts an alert, the
## field re-emits it, and GameFlow (watching the field since arrival) starts the session and
## enters the Battle state.
func _open_session() -> bool:
	var first := _synthesized[0] as Node
	_first_alert_usec = Time.get_ticks_usec()
	if not bool(first.call("request_alert")):
		_add_error("The first synthesized hostile refused its alert.")
		return false
	var opened := await _wait_until(
		func() -> bool:
			return bool(_battle.get("session_active")),
		STAGE_TIMEOUT_FRAMES,
	)
	if not opened:
		_add_error("GameFlow did not open a session from the first field alert.")
		return false
	_session_active_usec = Time.get_ticks_usec()
	var hud_ready := await _wait_until(
		func() -> bool:
			return _battle_hud() != null,
		STAGE_TIMEOUT_FRAMES,
	)
	if hud_ready:
		_hud_visible_usec = Time.get_ticks_usec()
	else:
		_add_error("The battle HUD did not appear after the session opened.")
	return true


## Every remaining synthesized hostile alerts through the production path and Battle admits it
## into the live session. Per-hostile wall-clock covers alert, field re-emit, admission (grid
## seat plus the A1 admission guarantee) and the hostile's state change.
func _admit_remaining() -> void:
	var per_hostile_ms: Array[float] = []
	var refusals: Array[Dictionary] = []
	var admitted := 1
	var requested := mini(_requested_session_size(), _synthesized.size())
	var started := Time.get_ticks_usec()
	for index: int in range(1, requested):
		var hostile := _synthesized[index] as Node
		var alert_started := Time.get_ticks_usec()
		var accepted := bool(hostile.call("request_alert"))
		per_hostile_ms.append(_elapsed_ms(alert_started, Time.get_ticks_usec()))
		if accepted and bool(_synthesizer.call("is_in_combat", hostile)):
			admitted += 1
		else:
			var refusal: Dictionary = (_battle.get("controller") as RefCounted).get("last_refusal")
			refusals.append(
				{
					"hostile": hostile.name,
					"alert_accepted": accepted,
					"state": int(_synthesizer.call("hostile_state", hostile)),
					"message": str(refusal.get("message", "")),
					"blocked_by": str(refusal.get("blocked_by", "")),
				}
			)
	_admission = {
		"admitted": admitted,
		"refused": refusals.size(),
		"refusals": refusals,
		"per_hostile_ms": per_hostile_ms,
		"total_ms": _elapsed_ms(started, Time.get_ticks_usec()),
	}
	if admitted != requested:
		_add_error("Admitted %d of %d requested hostiles." % [admitted, requested])
	for actor: Resource in (_battle.get("enemies") as Array):
		_enemy_ids[actor.combat_id] = true


func _apply_ally_hp_fixture() -> void:
	for actor: Resource in (_battle.get("allies") as Array):
		actor.max_hp = FIXTURE_ALLY_HP
		actor.hp = FIXTURE_ALLY_HP


## Drives ally turns until DECISION_TARGET enemy decisions were timed or ALLY_TURN_CAP turns
## were spent. An enemy decision is the wall-clock between consecutive enemy outcome events;
## the first after the ally's call is measured from the call, and the first in a frame the HUD
## resumes is measured from the moment the benchmark yielded that frame. A forced pass with no
## event folds into the next decision. A turn that resolves no enemy still costs its
## `turn_ended`/`turn_started` events and every listener on them, which is why zero-decision
## turns are recorded rather than discarded.
func _run_decision_window() -> Array[Dictionary]:
	var turns: Array[Dictionary] = []
	var controller := _battle.get("controller") as RefCounted
	if controller == null:
		_add_error("The session has no CombatController to drive.")
		return turns
	_apply_turn_budget(controller)
	var dump_path := _spike_argument("--event-dump")
	if not dump_path.is_empty():
		_event_dump = FileAccess.open(dump_path, FileAccess.WRITE)
		if _event_dump == null:
			_add_error("--event-dump could not open %s." % dump_path)
	controller.event_emitted.connect(_on_controller_event)
	var decisions_timed := 0
	var target := _requested_decision_target()
	for turn_index: int in ALLY_TURN_CAP:
		if decisions_timed >= target:
			break
		var states: Dictionary = controller.get_script().get_script_constant_map()["State"]
		if int(controller.get("state")) != int(states["ALLY_TURN"]):
			_add_error("Ally turn %d did not start on an ally turn." % turn_index)
			break
		_decision_ms.clear()
		var ticks_before := _tick_count(controller)
		var started := Time.get_ticks_usec()
		_mark_usec = started
		var ally_action := _drive_ally_turn()
		var finished := Time.get_ticks_usec()
		if ally_action == &"":
			_add_error("Ally turn %d could not yield or guard." % turn_index)
			break
		var phase_frames := await _await_enemy_phase(controller)
		if phase_frames < 0:
			_add_error("The enemy phase after ally turn %d outlasted %d frames." % [turn_index, PHASE_FRAME_CAP])
			break
		var decision_ms: Array[float] = _decision_ms.duplicate()
		decisions_timed += decision_ms.size()
		turns.append(
			{
				"decisions": decision_ms.size(),
				"total_ms": _elapsed_ms(started, finished),
				"phase_frames": phase_frames,
				"phase_ms": _elapsed_ms(started, Time.get_ticks_usec()),
				"decision_ms": decision_ms,
				"ticks_elapsed": _tick_count(controller) - ticks_before,
				"ally_action": String(ally_action),
				"living_enemies": (_battle.call("living_enemies") as Array).size(),
			}
		)
		if bool(_battle.get("ended")):
			_add_error("The session ended during ally turn %d." % turn_index)
			break
		await process_frame
	if controller.event_emitted.is_connected(_on_controller_event):
		controller.event_emitted.disconnect(_on_controller_event)
	if _event_dump != null:
		_event_dump.close()
		_event_dump = null
	if decisions_timed < target:
		_add_error(
			"Timed %d enemy decisions in %d ally turns; the target was %d."
			% [decisions_timed, turns.size(), target]
		)
	return turns


## Waits out a paced enemy phase: the HUD resumes it once a frame. Each frame's first decision is
## timed from here, just before the benchmark yields the frame the HUD resumes in. Returns the
## frames it took, or -1 past PHASE_FRAME_CAP.
func _await_enemy_phase(controller: RefCounted) -> int:
	var frames := 0
	while _turns_pending(controller):
		if frames >= PHASE_FRAME_CAP:
			return -1
		await process_frame
		frames += 1
		if PHASE_CAPTURE_FRAMES.has(frames) and _turns_pending(controller):
			_capture_phase_frame("phase-frame-%02d" % frames, controller)
		_mark_usec = Time.get_ticks_usec()
	if _phase_captures.size() == PHASE_CAPTURE_FRAMES.size() and not _phase_captures_done:
		# The bar refreshes deferred, after the frame's own processing: let it run once.
		await process_frame
		_capture_phase_frame("party-turn", controller)
		_phase_captures_done = true
		_write_phase_captures()
	elif not _phase_captures_done:
		# Too short a phase to show; the next one may be longer.
		_phase_captures.clear()
	return frames


func _capture_phase_frame(label: String, controller: RefCounted) -> void:
	var directory := _spike_argument("--phase-capture-dir")
	if directory.is_empty() or _phase_captures_done:
		return
	DirAccess.make_dir_recursive_absolute(directory)
	var path := directory.path_join("%s.png" % label)
	var saved := root.get_texture().get_image().save_png(path)
	var hud := _battle_hud()
	var bar: Object = hud.get("combat_bar") if hud != null else null
	var active := controller.call("active_actor") as Resource
	_phase_captures.append({
		"label": label,
		"path": path.get_file(),
		"saved": saved == OK,
		"state": int(controller.get("state")),
		"turns_pending": _turns_pending(controller),
		"active_actor": str(active.get("display_name")) if active != null else "",
		"decisions_so_far": _decision_ms.size(),
		"end_turn_disabled": bool((bar.get("_end_turn_button") as Button).disabled) if bar != null else null,
		"withdraw_disabled": bool((bar.get("_withdraw_button") as Button).disabled) if bar != null else null,
	})


func _write_phase_captures() -> void:
	var directory := _spike_argument("--phase-capture-dir")
	var file := FileAccess.open(directory.path_join("phase_captures.json"), FileAccess.WRITE)
	if file == null:
		_add_error("--phase-capture-dir could not write phase_captures.json in %s." % directory)
		return
	file.store_string(JSON.stringify({"captures": _phase_captures}, "  ") + "\n")


func _turns_pending(controller: RefCounted) -> bool:
	return controller != null and bool(controller.call("turns_pending"))


func _party_up(controller: RefCounted) -> bool:
	var states: Dictionary = controller.get_script().get_script_constant_map()["State"]
	return int(controller.get("state")) == int(states["ALLY_TURN"]) and not _turns_pending(controller)


## `--turn-budget-ms MS` replaces the budget the HUD bound the controller with.
func _apply_turn_budget(controller: RefCounted) -> void:
	var raw := _spike_argument("--turn-budget-ms")
	if raw.is_empty():
		return
	if not raw.is_valid_float() or float(raw) < 0.0:
		_add_error("--turn-budget-ms requires a number of milliseconds, 0 or more.")
		return
	controller.set("enemy_turn_budget_ms", float(raw))


## Legacy measurement dial, not an engagement rule. The default admits all 100.
## `--session-size N` keeps all 100 on the field and admits only N into the session;
## the #603 comparison rejects this dial and measures all 100 present-and-alerted hostiles.
func _requested_session_size() -> int:
	var arguments := OS.get_cmdline_user_args()
	var argument_index := arguments.find("--session-size")
	if argument_index < 0:
		return HOSTILE_COUNT
	var raw_size := String(arguments[argument_index + 1]) if argument_index + 1 < arguments.size() else ""
	if not raw_size.is_valid_int() or int(raw_size) <= 0 or int(raw_size) > HOSTILE_COUNT:
		_add_error("--session-size requires an integer from 1 to %d." % HOSTILE_COUNT)
		return HOSTILE_COUNT
	return int(raw_size)


func _requested_decision_target() -> int:
	var arguments := OS.get_cmdline_user_args()
	var argument_index := arguments.find("--decision-target")
	if argument_index < 0:
		# One decision per hostile in the session: D9's "averaged over a round".
		return _requested_session_size()
	if argument_index + 1 >= arguments.size():
		_add_error("--decision-target requires a positive integer count.")
		return DECISION_TARGET
	var raw_target := String(arguments[argument_index + 1])
	if not raw_target.is_valid_int() or int(raw_target) <= 0:
		_add_error("--decision-target requires a positive integer count.")
		return DECISION_TARGET
	return int(raw_target)


func _drive_ally_turn() -> StringName:
	var controller := _battle.get("controller") as RefCounted
	if controller.end_turn():
		return &"yield"
	var guard: StringName = _synthesizer.call("guard_action_id")
	if bool(_battle.call("use_action", guard)):
		return guard
	return &""


func _on_controller_event(event: RefCounted) -> void:
	if DECISION_EVENT_TYPES.has(event.type) and _enemy_ids.has(event.actor_id):
		var now := Time.get_ticks_usec()
		_decision_ms.append(_elapsed_ms(_mark_usec, now))
		_mark_usec = now
	if _event_dump != null:
		var record := {
			"sequence": event.sequence, "type": event.type, "actor_id": event.actor_id,
			"target_id": event.target_id, "data": event.data,
		}
		_event_dump.store_line(Marshalls.raw_to_base64(var_to_bytes(record)))


# --- listener attribution (--attribute-listeners) ---


## Replaces every connection on the controller's `event_emitted` and on Battle's
## `combat_event` / `turn_resolved` with a timing proxy, in the same order and with the same
## flags, for the decision window only. Off by default: the proxies add their own overhead,
## so an attributed run is not comparable with an unattributed one.
func _wrap_listeners() -> void:
	var controller := _battle.get("controller") as RefCounted
	if controller == null:
		return
	_wrap_signal(controller.event_emitted, "event_emitted", 1)
	_wrap_signal(_battle.get("combat_event") as Signal, "combat_event", 1)
	_wrap_signal(_battle.get("turn_resolved") as Signal, "turn_resolved", 0)


func _wrap_signal(source: Signal, signal_label: String, arity: int) -> void:
	for connection: Dictionary in source.get_connections():
		var original := connection["callable"] as Callable
		if original.get_object() == self:
			continue
		var flags := int(connection.get("flags", 0))
		var label := "%s -> %s" % [signal_label, _callable_label(original)]
		var proxy: Callable
		if arity == 1:
			proxy = func(argument: Variant) -> void: _timed(label, original, [argument])
		else:
			proxy = func() -> void: _timed(label, original, [])
		source.disconnect(original)
		source.connect(proxy, flags)
		_wrapped.append({"signal": source, "original": original, "proxy": proxy, "flags": flags})


func _unwrap_listeners() -> void:
	for entry: Dictionary in _wrapped:
		var source := entry["signal"] as Signal
		if source.is_connected(entry["proxy"]):
			source.disconnect(entry["proxy"])
		if not source.is_connected(entry["original"]):
			source.connect(entry["original"], int(entry["flags"]))
	_wrapped.clear()


## Inclusive time per call, with the time spent in nested wrapped listeners subtracted to give
## self time: Battle's relay on `event_emitted` emits `combat_event`, so without the split its
## time would count every HUD listener a second time.
func _timed(label: String, original: Callable, arguments: Array) -> void:
	_listener_child_usec.append(0)
	var started := Time.get_ticks_usec()
	original.callv(arguments)
	var inclusive := Time.get_ticks_usec() - started
	var children := int(_listener_child_usec.pop_back())
	if not _listener_child_usec.is_empty():
		_listener_child_usec[-1] = int(_listener_child_usec[-1]) + inclusive
	var row: Dictionary = _listener_totals.get(label, {"calls": 0, "self_usec": 0, "max_usec": 0})
	var self_usec := inclusive - children
	row["calls"] = int(row["calls"]) + 1
	row["self_usec"] = int(row["self_usec"]) + self_usec
	row["max_usec"] = maxi(int(row["max_usec"]), self_usec)
	_listener_totals[label] = row


func _callable_label(callable: Callable) -> String:
	var target := callable.get_object()
	var owner_name := "?"
	if target != null:
		var script := target.get_script() as Script
		owner_name = script.resource_path.get_file() if script != null else target.get_class()
	return "%s.%s" % [owner_name, callable.get_method()]


func _listener_report() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for label: String in _listener_totals:
		var row: Dictionary = _listener_totals[label]
		var calls := int(row["calls"])
		rows.append(
			{
				"listener": label,
				"calls": calls,
				"self_total_ms": float(row["self_usec"]) / 1000.0,
				"self_mean_ms": float(row["self_usec"]) / 1000.0 / maxf(1.0, float(calls)),
				"self_max_ms": float(row["max_usec"]) / 1000.0,
			}
		)
	rows.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["self_total_ms"]) > float(b["self_total_ms"])
	)
	return rows


func _tick_count(controller: RefCounted) -> int:
	var scheduler := controller.get("scheduler") as RefCounted
	if scheduler != null and scheduler.has_method("tick_count"):
		return int(scheduler.call("tick_count"))
	return 0


# --- sampling ---


## One reading per `process_frame`. `frame_time_ms` is the FR-904 `TIME_PROCESS` monitor, which
## the engine publishes as the worst process time of the last second; `frame_interval_ms` is
## the independent wall-clock between consecutive frames, per frame, kept alongside it.
func _sample_window(sample_count: int) -> Dictionary:
	var frame_times_ms: Array[float] = []
	var frame_intervals_ms: Array[float] = []
	var physics_times_ms: Array[float] = []
	var draw_calls: Array[float] = []
	var node_counts: Array[float] = []
	for _sample: int in sample_count:
		var frame_start_usec := Time.get_ticks_usec()
		await process_frame
		frame_intervals_ms.append(_elapsed_ms(frame_start_usec, Time.get_ticks_usec()))
		frame_times_ms.append(
			float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0
		)
		physics_times_ms.append(
			float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
		)
		draw_calls.append(
			float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		)
		node_counts.append(float(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	return {
		"frame_time_ms": frame_times_ms,
		"frame_interval_ms": frame_intervals_ms,
		"physics_time_ms": physics_times_ms,
		"draw_calls": draw_calls,
		"node_count": node_counts,
	}


func _start_setup_phase_sampling() -> void:
	_setup_frame_times_ms.clear()
	if not process_frame.is_connected(_record_setup_frame_time):
		process_frame.connect(_record_setup_frame_time)


func _stop_setup_phase_sampling() -> void:
	if process_frame.is_connected(_record_setup_frame_time):
		process_frame.disconnect(_record_setup_frame_time)


func _record_setup_frame_time() -> void:
	_setup_frame_times_ms.append(
		float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0
	)


func _discard_post_setup_warmup(starts_after: String) -> Dictionary:
	var target_duration_ms := _requested_settle_duration_ms()
	var started_usec := Time.get_ticks_usec()
	var discarded_frames := 0
	while _elapsed_ms(started_usec, Time.get_ticks_usec()) < float(target_duration_ms):
		await process_frame
		discarded_frames += 1
	return {
		"method": "fixed_post_setup_warmup",
		"starts_after": starts_after,
		"target_duration_ms": target_duration_ms,
		"actual_duration_ms": _elapsed_ms(started_usec, Time.get_ticks_usec()),
		"discarded_frames": discarded_frames,
	}


func _requested_settle_duration_ms() -> int:
	var arguments := OS.get_cmdline_user_args()
	var argument_index := arguments.find("--settle-ms")
	if argument_index < 0:
		return DEFAULT_SETTLE_DURATION_MS
	if argument_index + 1 >= arguments.size():
		_add_error("--settle-ms requires a positive integer duration.")
		return DEFAULT_SETTLE_DURATION_MS
	var raw_duration := String(arguments[argument_index + 1])
	if not raw_duration.is_valid_int() or int(raw_duration) <= 0:
		_add_error("--settle-ms requires a positive integer duration.")
		return DEFAULT_SETTLE_DURATION_MS
	return int(raw_duration)


# --- flow priming ---


func _prime_game_flow() -> bool:
	var title_ready := await _wait_until(
		func() -> bool:
			return current_scene != null and current_scene.scene_file_path == MAIN_MENU_SCENE,
		STAGE_TIMEOUT_FRAMES,
	)
	if not title_ready:
		_add_error("Timed out waiting for GameFlow to enter the title state.")
		return false
	_game_flow.set("_target_scene", TARGET_SCENE)
	_game_flow.call("send_event", &"new_game")
	var active_ready := await _wait_until(
		func() -> bool:
			return (
				current_scene != null
				and current_scene.scene_file_path == TARGET_SCENE
				and not bool(_game_flow.get("_waiting_for_level"))
			),
		STAGE_TIMEOUT_FRAMES,
	)
	if not active_ready:
		_add_error("Timed out priming GameFlow's Active state.")
		return false
	await process_frame
	return true


## Grows the party toward PARTY_SIZE from existing recruit candidates, the same way the grid
## benchmark fills its deployment. Fewer is recorded, not refused: D9 is about hostiles.
func _prepare_party() -> void:
	var lead := _game_state.call("protagonist") as Resource
	if lead == null:
		return
	# Preserve the runtime typed Array without compiling PartyMember before autoloads exist.
	var party: Array = (_game_state.get("party") as Array).duplicate()
	party.clear()
	party.append(lead)
	var candidates: Array = []
	candidates.assign(_game_state.call("recruitable_candidates"))
	for candidate: Resource in candidates:
		if candidate.id == lead.id:
			continue
		party.append(candidate)
		if party.size() == PARTY_SIZE:
			break
	_game_state.call("set_party", party)


func _battle_hud() -> Control:
	# The one-bar HUD lives on the field; UIManager only hosts the no-field fallback.
	if is_instance_valid(_field):
		var field_hud := _field.call("field_hud") as Node
		if field_hud != null:
			var interface := field_hud.get("battle_interface") as Control
			if interface != null and interface.is_visible_in_tree():
				return interface
	var ui_manager := root.get_node_or_null("UIManager")
	if ui_manager == null:
		return null
	var hud := ui_manager.find_child("BattleInterface", true, false) as Control
	return hud if hud != null and hud.is_visible_in_tree() else null


func _scenario_details() -> Dictionary:
	var authored := 0
	var field_total := 0
	if is_instance_valid(_field) and _synthesizer != null:
		field_total = int(_synthesizer.call("field_hostile_count", _field))
		authored = field_total - _synthesized.size()
	var planned: Array[Dictionary] = []
	for cell: Vector2i in _planned_cells:
		planned.append({"x": cell.x, "y": cell.y})
	return {
		"synthesized_hostile_count": _synthesized.size(),
		"authored_hostile_count": authored,
		"field_hostile_count": field_total,
		"party_size": (_game_state.get("party") as Array).size(),
		"ally_count": (_battle.get("allies") as Array).size(),
		"enemy_count": (_battle.get("enemies") as Array).size(),
		"session_size_requested": _requested_session_size(),
		"fixture_unit_id": String(_synthesizer_constant("FIXTURE_UNIT_ID", &"")),
		"fixture_ally_hp": FIXTURE_ALLY_HP,
		"placement": {
			"method": "row_major_used_rect",
			"stride": _stride_report(),
			"clear_margin_px": float(_synthesizer_constant("PLACEMENT_CLEAR_MARGIN", -1.0)),
			"off_plan_count": _off_plan_count,
			"off_plan_examples": _off_plan_examples.duplicate(true),
			"cells": planned,
		},
		"synthesis_ms": _synthesis_ms,
		"runtime_nodes_before_synthesis": _nodes_before_synthesis,
		"runtime_nodes_after_synthesis": _nodes_after_synthesis,
		"battle_hud_visible": _battle_hud() != null,
		"session_active": bool(_battle.get("session_active")),
		"enemy_turn_budget_ms": (
			float((_battle.get("controller") as RefCounted).get("enemy_turn_budget_ms"))
			if _battle.get("controller") != null else -1.0
		),
	}


func _stride_report() -> Dictionary:
	var stride: Vector2i = _synthesizer_constant("PLACEMENT_STRIDE", Vector2i(-1, -1))
	return {"x": stride.x, "y": stride.y}


func _synthesizer_constant(name: String, fallback: Variant) -> Variant:
	if _synthesizer == null:
		return fallback
	return _synthesizer.get_script_constant_map().get(name, fallback)


func _environment_report() -> Dictionary:
	return {
		"headless": DisplayServer.get_name() == "headless",
		"display_server": DisplayServer.get_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"video_adapter": RenderingServer.get_video_adapter_name(),
		"os": OS.get_name(),
		"os_version": OS.get_version(),
		"processor": OS.get_processor_name(),
		"processor_count": OS.get_processor_count(),
		"godot": Engine.get_version_info(),
	}


func _wait_until(predicate: Callable, maximum_frames: int) -> bool:
	for _frame: int in maximum_frames:
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _finish_with_error() -> void:
	_stop_setup_phase_sampling()
	var empty := {
		"frame_time_ms": [],
		"frame_interval_ms": [],
		"physics_time_ms": [],
		"draw_calls": [],
		"node_count": [],
	}
	var report := create_scenario_report(
		empty,
		empty,
		[],
		_admission,
		_environment_report(),
		_scenario_details() if _game_state != null and _battle != null else {},
		SAMPLE_COUNT,
	)
	report["status"] = "error"
	report["errors"] = _errors.duplicate()
	print(JSON.stringify(report))
	quit(1)


func _add_error(message: String) -> void:
	if not _errors.has(message):
		_errors.append(message)
		push_error(message)


# --- report ---


## Same top-level shape as the other FR-904 reports (`PerformanceBenchmark.create_report`):
## `frame_time_ms` is the idle populated field with no session, the FR-904 field metric. The
## session window and the enemy-decision timings live under `session`.
static func create_scenario_report(
	idle_samples: Dictionary,
	session_samples: Dictionary,
	ally_turns: Array[Dictionary],
	admission: Dictionary,
	environment: Dictionary,
	scenario_details: Dictionary,
	sample_count: int = SAMPLE_COUNT,
	warmup_frames: int = WARMUP_FRAMES,
	setup_duration_ms: float = -1.0,
	setup_frame_times_ms: Array[float] = [],
	settle_gate: Dictionary = {},
	hud_interactive_ms: float = -1.0,
	decision_target: int = DECISION_TARGET,
	idle_settle_gate: Dictionary = {},
) -> Dictionary:
	var report := PerformanceBenchmark.create_report(
		{"warmup_frames": warmup_frames, "sample_count": sample_count},
		idle_samples,
		{
			"travel_transition": {
				"spans_ms": {
					"travel_request_to_loading_screen_visible": -1.0,
					"loading_screen_visible_to_resource_ready": -1.0,
					"resource_ready_to_scene_attached": -1.0,
					"scene_attached_to_npc_population_complete": -1.0,
					"npc_population_complete_to_first_interactive_frame": -1.0,
					"travel_request_to_first_interactive_frame": -1.0,
				},
			},
			"battle_entry": {
				"boundary": "first field alert to visible BattleInterface",
				"battle_event_to_hud_interactive": hud_interactive_ms,
			},
		},
		{
			"applicable": false,
			"spawned_npcs": 0,
			"idle_sprites": 0,
			"process_active": false,
			"runtime_scene_nodes": -1,
			"runtime_scene_sprite_2d_nodes": -1,
			"observed_work_per_idle_sprite_per_frame": [],
			"viewport_culling_present": false,
		},
		environment,
	)
	var monitors := report.get("monitors", {}) as Dictionary
	monitors["physics_time_ms"] = PerformanceBenchmark._summarize(
		idle_samples.get("physics_time_ms", [])
	)
	monitors["physics_time_ms"]["monitor"] = "Performance.TIME_PHYSICS_PROCESS"
	monitors["physics_time_ms"]["unit"] = "ms"
	monitors["frame_interval_ms"] = PerformanceBenchmark._summarize(
		idle_samples.get("frame_interval_ms", [])
	)
	monitors["frame_interval_ms"]["monitor"] = "Time.get_ticks_usec between process_frame"
	monitors["frame_interval_ms"]["unit"] = "ms"
	report["monitors"] = monitors
	report["frame_time_ms"]["window"] = "idle_field_no_session"

	var setup_frame_time := PerformanceBenchmark._summarize(setup_frame_times_ms)
	setup_frame_time["monitor"] = "Performance.TIME_PROCESS"
	setup_frame_time["unit"] = "ms"
	report["setup_phase"] = {
		"duration_ms": setup_duration_ms,
		"window": "first_alert_to_session_active",
		"frame_time_ms": setup_frame_time,
	}
	var measurement := report.get("measurement", {}) as Dictionary
	measurement["settle_gate"] = settle_gate.duplicate(true)
	measurement["idle_settle_gate"] = idle_settle_gate.duplicate(true)
	report["measurement"] = measurement
	report["target_scene"] = TARGET_SCENE
	report["scene_baseline"] = {
		"authored_nodes": -1,
		"authored_sprite_2d_nodes": -1,
	}

	var session_frame_time := PerformanceBenchmark._summarize(
		session_samples.get("frame_time_ms", [])
	)
	session_frame_time["monitor"] = "Performance.TIME_PROCESS"
	session_frame_time["unit"] = "ms"
	session_frame_time["window"] = "session_all_admitted_ally_turn_pending"
	var session_physics := PerformanceBenchmark._summarize(
		session_samples.get("physics_time_ms", [])
	)
	session_physics["monitor"] = "Performance.TIME_PHYSICS_PROCESS"
	session_physics["unit"] = "ms"
	var session_draw_calls := PerformanceBenchmark._summarize(
		session_samples.get("draw_calls", [])
	)
	session_draw_calls["monitor"] = "Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME"
	var session_node_count := PerformanceBenchmark._summarize(
		session_samples.get("node_count", [])
	)
	session_node_count["monitor"] = "Performance.OBJECT_NODE_COUNT"
	var session_interval := PerformanceBenchmark._summarize(
		session_samples.get("frame_interval_ms", [])
	)
	session_interval["monitor"] = "Time.get_ticks_usec between process_frame"
	session_interval["unit"] = "ms"
	report["session"] = {
		"frame_time_ms": session_frame_time,
		"monitors": {
			"frame_interval_ms": session_interval,
			"physics_time_ms": session_physics,
			"draw_calls": session_draw_calls,
			"node_count": session_node_count,
		},
		"admission": create_admission_report(admission),
		"ai_decisions": create_decision_report(ally_turns, decision_target),
	}

	var scenario := {
		"id": SCENARIO_ID,
		"hostile_budget": HOSTILE_COUNT,
		"decision_target_default": DECISION_TARGET,
		"ally_turn_cap": ALLY_TURN_CAP,
		"acceptance_evidence": false,
		"evidence_class": "provisional",
	}
	scenario.merge(scenario_details, true)
	report["scenario"] = scenario
	return report


static func create_admission_report(admission: Dictionary) -> Dictionary:
	var per_hostile := summarize_timings(admission.get("per_hostile_ms", []))
	return {
		"path": "Hostile.request_alert -> FieldMap.hostile_alerted -> Battle.admit",
		"admitted": int(admission.get("admitted", 0)),
		"refused": int(admission.get("refused", 0)),
		"refusals": (admission.get("refusals", []) as Array).duplicate(true),
		"total_ms": float(admission.get("total_ms", -1.0)),
		"per_hostile_ms": per_hostile,
	}


## Flattens the per-turn decision timings into one distribution and keeps each ally turn's
## totals. `mean_ms` is the number D9 words its budget in; it is reported next to the budget,
## never gated, because this harness runs wherever it is invoked, not on the FR-904 hardware.
## `zero_decision_turn_ms` is the cost of an ally turn that resolved no enemy: two turn events
## and every synchronous listener on them, a directional read on per-event overhead.
static func create_decision_report(
	ally_turns: Array[Dictionary], decision_target: int = DECISION_TARGET
) -> Dictionary:
	var all_decisions: Array[float] = []
	var zero_decision_turns: Array[float] = []
	var per_turn: Array[Dictionary] = []
	var ticks_total := 0
	for turn: Dictionary in ally_turns:
		var decision_ms: Array = turn.get("decision_ms", [])
		var turn_total := 0.0
		for value: Variant in decision_ms:
			all_decisions.append(float(value))
			turn_total += float(value)
		var total_ms := float(turn.get("total_ms", turn_total))
		if decision_ms.is_empty():
			zero_decision_turns.append(total_ms)
		ticks_total += int(turn.get("ticks_elapsed", 0))
		per_turn.append(
			{
				"decisions": decision_ms.size(),
				"total_ms": total_ms,
				"mean_ms_per_decision": (
					turn_total / float(decision_ms.size()) if not decision_ms.is_empty() else 0.0
				),
				"ticks_elapsed": int(turn.get("ticks_elapsed", 0)),
				"ally_action": str(turn.get("ally_action", "")),
				"living_enemies": int(turn.get("living_enemies", 0)),
				# Frames the enemy phase after the call took to resolve (#175 pacing; 0 when the
				# call resolved it), and the wall-clock from the call to the party's next turn.
				"phase_frames": int(turn.get("phase_frames", 0)),
				"phase_ms": float(turn.get("phase_ms", total_ms)),
			}
		)
	var summary := summarize_timings(all_decisions)
	return {
		"method": (
			"Wall-clock between consecutive enemy action_resolved/action_refused events after "
			+ "an ally yield or guard; when enemy turns are paced over frames (#175) the first "
			+ "in a frame is timed from the moment the benchmark yields that frame. Includes "
			+ "event emission, snapshot and synchronous listeners. Silent forced passes fold "
			+ "into the next decision."
		),
		"ally_turns": per_turn.size(),
		"decision_target": decision_target,
		"reached_target": all_decisions.size() >= decision_target,
		"decision_count": all_decisions.size(),
		"ticks_elapsed": ticks_total,
		"per_decision_ms": summary,
		"mean_ms": float(summary.get("mean", 0.0)),
		"d9_budget_ms": D9_DECISION_BUDGET_MS,
		"d9_budget_source": D9_SOURCE,
		"mean_within_d9_budget": (
			not all_decisions.is_empty() and float(summary.get("mean", 0.0)) <= D9_DECISION_BUDGET_MS
		),
		"zero_decision_turns": zero_decision_turns.size(),
		"zero_decision_turn_ms": summarize_timings(zero_decision_turns),
		"per_turn": per_turn,
	}


static func summarize_timings(values_value: Variant) -> Dictionary:
	var summary := PerformanceBenchmark._summarize(values_value)
	var total := 0.0
	var maximum := 0.0
	var count := 0
	if values_value is Array:
		for value: Variant in (values_value as Array):
			total += float(value)
			maximum = maxf(maximum, float(value))
			count += 1
	summary["mean"] = total / float(count) if count > 0 else 0.0
	summary["max"] = maximum
	summary["unit"] = "ms"
	return summary


static func _elapsed_ms(start_usec: int, finish_usec: int) -> float:
	if start_usec < 0 or finish_usec < 0:
		return -1.0
	return float(finish_usec - start_usec) / 1000.0


# --- #603 tool-only comparison; all fixture numbers PROVISIONAL ---

const PROVISIONAL_PLANNER_SAMPLES := 120
const PROVISIONAL_ACTION_EVERY_FRAMES := 4
const PLANNER_FRAME_BUDGET_MS := 16.67
const PLANNER_TRANSITION_BUDGET_MS := 2000.0


static func is_planner_variant(variant: String) -> bool:
	return variant in ["none", "full", "cached", "fallback24"]


static func planner_budget_verdict(
	frames: Array, transition_ms: float, present: int, ct_hostiles: int
) -> bool:
	if frames.is_empty() or present != HOSTILE_COUNT or ct_hostiles != HOSTILE_COUNT \
			or not is_finite(transition_ms) or transition_ms < 0.0:
		return false
	for sample: Variant in frames:
		if not is_finite(float(sample)) or float(sample) < 0.0:
			return false
	return float(summarize_timings(frames)["p95"]) <= PLANNER_FRAME_BUDGET_MS \
		and transition_ms < PLANNER_TRANSITION_BUDGET_MS


static func planner_comparison_verdict(reports: Array) -> bool:
	var variants: Dictionary = {}
	for report: Dictionary in reports:
		variants[str(report.get("variant", ""))] = report
	if not variants.has_all(["full", "cached", "fallback24"]):
		return false
	for variant: String in ["full", "cached"]:
		var report: Dictionary = variants[variant]
		if bool(report.get("budget_pass", false)) and int(report.get("legibility_facts", 0)) == 3:
			return true
	return false


func _spike_argument(flag: String, fallback: String = "") -> String:
	var args := OS.get_cmdline_user_args()
	var index := args.find(flag)
	return str(args[index + 1]) if index >= 0 and index + 1 < args.size() else fallback


func _run_planner_spike() -> void:
	var variant := _spike_argument("--planner-variant")
	if not is_planner_variant(variant):
		_add_error("--planner-variant must be none, full, cached, or fallback24.")
		_finish_with_error()
		return
	var retained_legibility: Dictionary = {}
	var legibility_source := _spike_argument("--planner-reuse-legibility")
	if not legibility_source.is_empty():
		var evidence: Variant = JSON.parse_string(FileAccess.get_file_as_string(legibility_source))
		# The control shares the capture fixture; it has no separate inspected capture.
		var source_variant := "cached" if variant == "none" else variant
		if not evidence is Dictionary or not evidence.get("variants", {}).has(source_variant):
			_add_error("Missing retained legibility evidence for %s: %s" % [source_variant, legibility_source])
			_finish_with_error()
			return
		retained_legibility = evidence["variants"][source_variant].duplicate(true)
		retained_legibility["reused_from"] = legibility_source
		retained_legibility["source_variant"] = source_variant
		retained_legibility["capture_rerun"] = false
	if OS.get_cmdline_user_args().has("--session-size"):
		_add_error("The planner comparison requires all 100 alerted hostiles; omit --session-size.")
		_finish_with_error()
		return
	# PROVISIONAL setup fixture: keep the opener slower than the party. Otherwise it can
	# walk onto another synthesized body's cell before that body is admitted to the grid.
	# This changes one synthetic actor only, equally in all comparators; no production rule.
	var opener := (_synthesized[0] as Node).call("battle_actor") as Resource
	var attributes: Dictionary = opener.get("attributes").duplicate(true)
	attributes["reason"] = 0
	opener.set("attributes", attributes)
	if not await _open_session():
		_finish_with_error()
		return
	_admit_remaining()
	_apply_ally_hp_fixture()
	print("P3.1 %s: present=%d admitted=%d; cold planning" % [variant, _synthesized.size(), int(_admission.get("admitted", 0))])
	var controller := _battle.get("controller") as RefCounted
	var planner: RefCounted = load("res://tools/planner_spike/planner.gd").new()
	planner.call("configure", controller, variant)
	var cold_started := Time.get_ticks_usec()
	var cold: Dictionary = planner.call("refresh")
	var cold_ms := _elapsed_ms(cold_started, Time.get_ticks_usec())
	await process_frame
	# Readiness includes every admission, cold planning and a rendered frame with the HUD.
	var transition_ms := _elapsed_ms(_first_alert_usec, Time.get_ticks_usec())
	print("P3.1 %s: cold_ms=%.3f transition_ms=%.3f" % [variant, cold_ms, transition_ms])
	var settle := await _discard_post_setup_warmup("all_admitted_and_cold_planned")
	_apply_turn_budget(controller)
	var frames: Array[float] = []
	var planner_ms: Array[float] = []
	var decisions: Array[float] = []
	var rows: Array[Dictionary] = []
	var ct_min := int(cold["ct_hostiles"])
	var ct_max := ct_min
	controller.event_emitted.connect(_on_controller_event)
	_decision_ms.clear()
	# At least PROVISIONAL_PLANNER_SAMPLES frames, and on until the window has timed a round of
	# decisions and the enemy phase it is in has finished: paced enemy turns land a few a frame.
	var index := 0
	while (
		index < PROVISIONAL_PLANNER_SAMPLES
		or (
			(_decision_ms.size() < HOSTILE_COUNT or _turns_pending(controller))
			and index < PROVISIONAL_PLANNER_SAMPLES + PHASE_FRAME_CAP
		)
	):
		var started := Time.get_ticks_usec()
		var decisions_before := _decision_ms.size()
		var row: Dictionary = planner.call("refresh")
		planner_ms.append(_elapsed_ms(started, Time.get_ticks_usec()))
		ct_min = mini(ct_min, int(row["ct_hostiles"]))
		ct_max = maxi(ct_max, int(row["ct_hostiles"]))
		row.erase("plans")
		row["frame"] = index
		row["ally_action"] = ""
		if (
			index % PROVISIONAL_ACTION_EVERY_FRAMES == 0
			and _decision_ms.size() < HOSTILE_COUNT
			and _party_up(controller)
		):
			_mark_usec = Time.get_ticks_usec()
			row["ally_action"] = String(_drive_ally_turn())
			if str(row["ally_action"]).is_empty() or bool(_battle.get("ended")):
				_add_error("Comparison could not keep the fixture session running at frame %d." % index)
				break
		# The HUD resumes pending enemy turns after the benchmark yields this frame.
		_mark_usec = Time.get_ticks_usec()
		await process_frame
		frames.append(_elapsed_ms(started, Time.get_ticks_usec()))
		row["decisions"] = _decision_ms.size() - decisions_before
		row["turns_pending"] = _turns_pending(controller)
		rows.append(row)
		index += 1
		if index % 30 == 0:
			print("P3.1 %s: frames=%d decisions=%d ct_min=%d" % [variant, frames.size(), _decision_ms.size(), ct_min])
	controller.event_emitted.disconnect(_on_controller_event)
	decisions = _decision_ms.duplicate()
	if decisions.size() < HOSTILE_COUNT:
		_add_error("D9 window timed %d decisions; required at least 100." % decisions.size())
	var report := {
		"benchmark_id": "P3.1-planner-spike", "schema_version": "1.0", "variant": variant,
		"provisional": true, "official_fr904_gate": false,
		"execution": "no speculative planning; unchanged production controller resolves actions" if variant == "none" \
			else "shadow intent maintenance; unchanged production controller resolves actions",
		"environment": _environment_report(), "scenario": _scenario_details(),
		"ct_hostiles_min": ct_min, "ct_hostiles_max": ct_max,
		"admission": create_admission_report(_admission),
		"frame_interval_ms": summarize_timings(frames),
		"planner_refresh_ms": summarize_timings(planner_ms),
		"cold_planning_ms": cold_ms, "transition_ms": transition_ms,
		"d9_event_decision_ms_advisory": summarize_timings(decisions),
		"planner_computation_ms_advisory": summarize_timings(planner.get("decision_ms")),
		"budget": {"frame_p95_ms": PLANNER_FRAME_BUDGET_MS, "transition_strict_ms": PLANNER_TRANSITION_BUDGET_MS},
		"fixture": {"samples": PROVISIONAL_PLANNER_SAMPLES, "action_every_frames": PROVISIONAL_ACTION_EVERY_FRAMES,
			"opener_reason": 0,
			"priority_depth": 8, "near_hex_distance": 6, "fallback_deciders": 24, "settle": settle},
		"raw": {"frame_interval_ms": frames, "planner_refresh_ms": planner_ms,
			"d9_event_decision_ms": decisions, "planner_computation_ms": planner.get("decision_ms"), "frames": rows},
		"budget_pass": planner_budget_verdict(frames, transition_ms, _synthesized.size(), ct_min)
			and frames.size() == PROVISIONAL_PLANNER_SAMPLES and _errors.is_empty(),
	}
	var output := _spike_argument("--planner-output", "/tmp/codex-planner/%s.json" % variant)
	if retained_legibility.is_empty():
		var capture: RefCounted = load("res://tools/planner_spike/legibility_capture.gd").new()
		report["legibility"] = await capture.call("capture", self, _battle, _field, _battle_hud(), planner, output.get_base_dir(), variant)
	else:
		report["legibility"] = retained_legibility
	report["legibility_facts"] = int((report["legibility"] as Dictionary).get("automated_facts", 0))
	report["errors"] = _errors.duplicate()
	report["status"] = "ok" if _errors.is_empty() else "error"
	planner.call("dispose")
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		_add_error("Could not write planner report: %s" % output)
	else:
		file.store_string(JSON.stringify(report, "\t") + "\n")
	print(JSON.stringify(report))
	quit(0 if _errors.is_empty() else 1)


# --- #663 render attribution (opt-in: --render-ablate) ---

const RENDER_PASS_FRAMES := 150
const RENDER_PASS_WARMUP := 30


## The median frame of one pass: wall-clock interval, the root viewport's measured CPU and GPU
## render time, frame setup time, and draw calls.
func _render_pass() -> Dictionary:
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for _frame: int in RENDER_PASS_WARMUP:
		await process_frame
	var interval: Array[float] = []
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var setup: Array[float] = []
	var draws: Array[float] = []
	for _frame: int in RENDER_PASS_FRAMES:
		var started := Time.get_ticks_usec()
		await process_frame
		interval.append(_elapsed_ms(started, Time.get_ticks_usec()))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		setup.append(RenderingServer.get_frame_setup_time_cpu())
		draws.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	return {
		"interval_p50_ms": _render_percentile(interval, 0.5),
		"interval_p95_ms": _render_percentile(interval, 0.95),
		"render_cpu_p50_ms": _render_percentile(cpu, 0.5),
		"render_gpu_p50_ms": _render_percentile(gpu, 0.5),
		"setup_cpu_p50_ms": _render_percentile(setup, 0.5),
		"draw_calls_p50": _render_percentile(draws, 0.5),
	}


func _render_percentile(values: Array[float], q: float) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return snappedf(float(sorted[clampi(int(q * (sorted.size() - 1)), 0, sorted.size() - 1)]), 0.001)


## Groups of visible things to hide one at a time. Each entry is [label, Array of nodes].
func _render_ablation_sets() -> Array:
	var sets: Array = []
	var scene := current_scene
	for layer: Node in root.get_children():
		if layer is CanvasLayer and (layer as CanvasLayer).visible:
			sets.append(["layer:%s" % layer.name, [layer]])
	for child: Node in scene.get_children():
		if child is CanvasLayer and (child as CanvasLayer).visible:
			sets.append(["scene_layer:%s" % child.name, [child]])
	# The scene's direct children, grouped by script (repeated actors) or by name.
	var by_key := {}
	for child: Node in scene.get_children():
		if not (child is CanvasItem) or not (child as CanvasItem).visible:
			continue
		var script := child.get_script() as Script
		var key := "scene_child:%s" % (
			script.resource_path.get_file() if script != null else String(child.name)
		)
		if not by_key.has(key):
			by_key[key] = []
		(by_key[key] as Array).append(child)
	for key: String in by_key:
		sets.append([key, by_key[key]])
	# FieldMap holds the hex grid layer and, in a fight, the CombatOverlay: one set per child.
	for child: Node in scene.get_children():
		var script := child.get_script() as Script
		if script == null or not script.resource_path.ends_with("field_map.gd"):
			continue
		for part: Node in child.get_children():
			if part is CanvasItem and (part as CanvasItem).visible:
				sets.append(["field_map_child:%s" % part.name, [part]])
			if part.name == "CombatOverlay" and part.get_child_count() > 0:
				sets.append(["combat_overlay_children", part.get_children()])
	# The parts of every hostile, grouped by node name.
	var parts := {}
	var hostiles: Array = []
	var stack: Array[Node] = [scene]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		var script := node.get_script() as Script
		if script != null and script.resource_path.ends_with("hostile.gd"):
			hostiles.append(node)
			for part: Node in node.get_children():
				if part is CanvasItem and (part as CanvasItem).visible:
					var key := "hostile_part:%s" % part.name
					if not parts.has(key):
						parts[key] = []
					(parts[key] as Array).append(part)
			continue
		for child: Node in node.get_children():
			stack.append(child)
	sets.append(["hostiles", hostiles])
	for key: String in parts:
		sets.append([key, parts[key]])
	sets.append(["whole_scene", [scene]])
	var everything: Array = [scene]
	for layer: Node in root.get_children():
		if layer is CanvasLayer:
			everything.append(layer)
	sets.append(["everything", everything])
	return sets


func _render_census() -> Dictionary:
	var by_class := {}
	var materials := {}
	var textures := {}
	var visible_items := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child: Node in node.get_children():
			stack.append(child)
		if not (node is CanvasItem) or not (node as CanvasItem).is_visible_in_tree():
			continue
		visible_items += 1
		var script := node.get_script() as Script
		var key := "%s%s" % [node.get_class(), ("(" + script.resource_path.get_file() + ")") if script != null else ""]
		by_class[key] = int(by_class.get(key, 0)) + 1
		var item := node as CanvasItem
		if item.material != null:
			materials[item.material.get_instance_id()] = item.material.resource_path
		if node is Sprite2D and (node as Sprite2D).texture != null:
			textures[(node as Sprite2D).texture.resource_path] = true
	var top: Array = []
	for key: String in by_class:
		top.append([key, by_class[key]])
	top.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	var overlay := current_scene.find_child("CombatOverlay", true, false)
	var overlay_census := {}
	if overlay != null:
		var actors := overlay.get("_actors") as Dictionary
		var facing := 0
		for id: Variant in actors:
			if str((actors[id] as Dictionary).get("facing", "")) != "":
				facing += 1
		overlay_census = {
			"actors": actors.size(),
			"actors_with_facing": facing,
			"range_visible": overlay.get("_range_visible"),
			"reachable_cells": (overlay.get("_reachable") as Dictionary).size(),
			"shroud_light_fire_mark_charged": [
				(overlay.get("_shroud_cells") as Dictionary).size(),
				(overlay.get("_light_cells") as Dictionary).size(),
				(overlay.get("_fire_cells") as Dictionary).size(),
				(overlay.get("_mark_cells") as Dictionary).size(),
				(overlay.get("_charged_cells") as Dictionary).size(),
			],
			"children": overlay.get_child_count(),
		}
	return {
		"combat_overlay": overlay_census,
		"visible_canvas_items": visible_items,
		"by_class_top": top.slice(0, 25),
		"distinct_materials": materials.size(),
		"distinct_sprite_textures": textures.size(),
	}


func _set_hidden(nodes: Array, hidden: bool) -> void:
	for node: Node in nodes:
		if not is_instance_valid(node):
			continue
		if hidden:
			node.set_meta(&"render_ablate_visible", node.get(&"visible"))
			node.set(&"visible", false)
		elif node.has_meta(&"render_ablate_visible"):
			node.set(&"visible", bool(node.get_meta(&"render_ablate_visible")))
			node.remove_meta(&"render_ablate_visible")


func _run_render_ablation() -> void:
	var report := {
		"renderer": ProjectSettings.get_setting("rendering/renderer/rendering_method"),
		"video_adapter": RenderingServer.get_video_adapter_name(),
		"window_size": root.size,
		"census": _render_census(),
		"baselines": [],
		"hidden": [],
	}
	(report["baselines"] as Array).append(await _render_pass())
	var sets := _render_ablation_sets()
	var since_baseline := 0
	for entry: Array in sets:
		var nodes: Array = entry[1]
		_set_hidden(nodes, true)
		var measured := await _render_pass()
		_set_hidden(nodes, false)
		measured["label"] = entry[0]
		measured["count"] = nodes.size()
		(report["hidden"] as Array).append(measured)
		since_baseline += 1
		if since_baseline == 4:
			since_baseline = 0
			(report["baselines"] as Array).append(await _render_pass())
	(report["baselines"] as Array).append(await _render_pass())
	var capture_dir := _spike_argument("--capture-dir")
	if not capture_dir.is_empty():
		report["captures"] = await _render_captures(capture_dir)
	if not _errors.is_empty():
		report["errors"] = _errors.duplicate()
	var output_path := _spike_argument("--render-output")
	if not output_path.is_empty():
		var file := FileAccess.open(output_path, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(report, "\t") + "\n")
	print("RENDER_ABLATE " + JSON.stringify(report))
	quit(0)


## Before/after evidence for a render change: the whole frame, then the hex grid alone and the
## CombatOverlay alone (everything else hidden), as PNGs in `directory`.
func _render_captures(directory: String) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(directory)
	var written := {}
	written["frame"] = await _capture_to(directory.path_join("frame.png"))
	var scene := current_scene
	var field: Node = null
	for child: Node in scene.get_children():
		var script := child.get_script() as Script
		if script != null and script.resource_path.ends_with("field_map.gd"):
			field = child
	if field == null:
		return written
	for keep: String in ["FieldGridLayer", "CombatOverlay"]:
		var hidden: Array = []
		for layer: Node in root.get_children():
			if layer is CanvasLayer:
				hidden.append(layer)
		for child: Node in scene.get_children():
			if child != field and (child is CanvasItem or child is CanvasLayer):
				hidden.append(child)
		for part: Node in field.get_children():
			if part.name != keep and part is CanvasItem:
				hidden.append(part)
		_set_hidden(hidden, true)
		written[keep] = await _capture_to(directory.path_join("%s.png" % keep))
		_set_hidden(hidden, false)
	return written


func _capture_to(path: String) -> String:
	for _frame: int in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	return path if image != null and image.save_png(path) == OK else ""
