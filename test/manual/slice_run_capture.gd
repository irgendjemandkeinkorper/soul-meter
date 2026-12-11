extends Node
## #652 rendered evidence: one fresh save played through every item of
## `docs/playtest-protocol.md` §2, the way a Gate T-6 tester would, on the real flow.
## The run uses the title menu, chargen (RANDOMIZE ALL, then BEGIN), the intro, and the Lower
## Trial Hall's own NPCs and exit. Dom and Dorthkor Road follow, then the chapter's end and the
## mock NG+.
## Each protocol item records the evidence it was seen with. The run passes only when all seven
## items are seen.
##
## Harness shortcuts, not under test:
## - The driver places the player beside an NPC or an exit instead of walking there. Walking
##   is covered by the field suites.
## - KitAI autoplay plays any party turn the driver does not take itself.
## No dice are forced, and no flag or quest is written by the driver.
##
## Not a gdUnit suite: a temporary autoload (the recipe of region_map_journey_capture.gd).
## Run under Xvfb from the repository root:
##   cp project.godot /tmp/project.godot.bak
##   sed -i '/^Pandora=/a SliceRunCapture="*res://test/manual/slice_run_capture.gd"' project.godot
##   XDG_DATA_HOME="$(mktemp -d)" SOUL_METER_SLICE_CAPTURE_DIR="$PWD/docs/qa/<dir>" \
##     xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT_BIN" --path . --resolution 1280x720
##   cp /tmp/project.godot.bak project.godot
## Prints SLICE-RUN: ok|FAILED and one ITEM line per protocol item; judge those.

const CAPTURE_ENV := "SOUL_METER_SLICE_CAPTURE_DIR"
const STOP_ENV := "SOUL_METER_SLICE_STOP_AFTER"
const CAPTURE_WIDTH := 1280
const BACKGROUND := "wintervast-rimewalker"
## Every skill a Chapter One dialogue check gates on (`check("<skill>", N)`).
const CHECK_SKILLS: Array[String] = [
	"beastbond", "sway", "undertone", "slip", "recall", "sounding", "unweave", "varum",
	"strain", "wayfinding",
]
const ITEMS := {
	1: "Explore Dom and form the company",
	2: "Complete one visible dialogue skill check",
	3: "Resolve a consequence-bearing side thread and observe a later read-back",
	4: "One full tactical encounter: CT, grid, elevation/facing, Defining Strike, Balance/weather, combat speech, tile charge/residue/detonation",
	5: "A blocked cast whose FR-606 refusal names the system and unblock condition",
	6: "Save and load; compare the visible state",
	7: "Inspect the mock NG+ rollover and visible carry-over",
}

var _dir := ""
var _log: PackedStringArray = []
var _shots := 0
var _seen := {}
var _stop_after := ""
var _thread_ruling := ""

const TAVERN_SCREEN := "res://ui/screens/tavern.tscn"
const TOWN_HALL_SCENE := "res://world/interiors/town_hall.tscn"
const HADRIK := "hadrik-vale"
const RAINBOUND_PARTICIPANTS: Array[String] = ["brinna-fourbells", "enna-grayscar", "kessa-nightrail"]
const DORTHKOR_SCENE := "res://world/dorthkor_road.tscn"
const SPEAK_NAME := &"speak-muster-name"
const RELEASE := &"release-bound-soldier"

## Combat evidence gathered across the road's fights (protocol item 4 and 5).
var _event_counts := {}
var _tile_notes: PackedStringArray = []
var _fight_notes := {}  # key -> evidence string, first sighting only
var _blocked_cast := {}
var _defining := {}
var _strike_attempts := 0
var _step_attempts := 0
var _climb_attempts := 0
var _cell_cast_attempts := 0
var _spell_cast_attempts := 0
var _locks_dumped := false
## Every dialogue line shown during the current `_talk`, for read-backs and echo lines.
var _heard: PackedStringArray = []
var _thread_note := ""
var _last_choices: Array = []

const PAUSE_MENU_SCENE := "res://ui/screens/pause_menu.tscn"
const LOAD_GAME_SCENE := "res://ui/screens/load_game.tscn"
const CHAPTER_COMPLETE_SCENE := "res://ui/screens/chapter_complete.tscn"
const REPORT_LINES := {
	"named": "I spoke its stolen muster-name",
	"released": "I held the Gauge at center",
	"slain": "I destroyed the Bloodbellow",
}


func _ready() -> void:
	_dir = OS.get_environment(CAPTURE_ENV)
	if _dir.is_empty():
		return
	_stop_after = OS.get_environment(STOP_ENV)
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var ok := await _drive()
	for item: int in ITEMS:
		_note("ITEM %d %s: %s" % [item, ITEMS[item], _seen.get(item, "NOT SEEN")])
	var all_seen := _seen.size() == ITEMS.size()
	_note("SLICE-RUN: %s" % ("ok" if ok and all_seen else "FAILED"))
	var file := FileAccess.open(_dir.path_join("slice-run.log"), FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_log) + "\n")
		file.close()
	get_tree().quit(0 if ok and all_seen else 1)


func _drive() -> bool:
	Battle.combat_event.connect(_on_combat_event)
	for stage: Callable in [_stage_trial_hall, _stage_dom, _stage_road, _stage_return, _stage_chapter_end]:
		if not await stage.call():
			return false
		if not _stop_after.is_empty() and stage.get_method().ends_with(_stop_after):
			_note("stopping after %s (%s)" % [stage.get_method(), STOP_ENV])
			return true
	return true


# --- Stage 1: title, chargen, intro, the Lower Trial Hall ---------------------------------------

func _stage_trial_hall() -> bool:
	if not await _wait_for(func() -> bool: return _scene_path() == GameFlow.MAIN_MENU_SCENE, 30.0):
		return _fail("the main menu never loaded")
	await _frames(10)
	await _shoot("title")
	var new_game := _button_with_text(get_tree().current_scene, "New Game")
	if new_game == null:
		return _fail("no New Game button on the title")
	new_game.pressed.emit()
	await _frames(2)
	# With a save on disk the first press only arms "Confirm New Game — Overwrite Save".
	if is_instance_valid(new_game) and new_game.text.begins_with("Confirm New Game"):
		new_game.pressed.emit()
	if not await _wait_for(func() -> bool: return _screen_named("BeginButton") != null, 20.0):
		return _fail("chargen never opened after New Game")
	var chargen := _screen_named("BeginButton")
	# A tester shapes their entry: the Wintervast Rimewalker background trains Undertone and
	# Recall. RANDOMIZE ALL re-rolls the measures too, so roll until the hall's UNDERTONE check
	# (40) is one this character can attempt, as a tester rerolling would.
	var undertone := 0.0
	var rolls := 0
	while rolls < 20 and undertone < 40.0:
		rolls += 1
		(chargen.find_child("RandomizeButton", true, false) as Button).pressed.emit()
		await _frames(5)
		var origin_tab := _button_with_text(chargen, "ORIGIN")
		if origin_tab != null:
			origin_tab.pressed.emit()
			await _frames(3)
		var background := chargen.find_child("Background_%s" % BACKGROUND, true, false) as Button
		if background == null:
			return _fail("chargen offers no %s background" % BACKGROUND)
		background.pressed.emit()
		await _frames(5)
		var build: Object = chargen.get("build")
		undertone = SkillCheck.preview("undertone", build.call("scratch_member") as PartyMember)
	_note("chargen: %d roll(s) of RANDOMIZE ALL, %s background, Undertone %d" % [
		rolls, BACKGROUND, roundi(undertone)
	])
	await _shoot("chargen-origin")
	# BEGIN asks for a name ("Name the entry to begin"): type one, as a tester would.
	var name_field: LineEdit = null
	for node: Node in chargen.find_children("*", "LineEdit", true, false):
		if (node as LineEdit).is_visible_in_tree():
			name_field = node as LineEdit
			break
	if name_field == null:
		return _fail("chargen shows no name field")
	name_field.text = "Tesser Vane"
	name_field.text_changed.emit(name_field.text)
	name_field.text_submitted.emit(name_field.text)
	await _frames(10)
	await _shoot("chargen-randomized")
	(chargen.find_child("BeginButton", true, false) as Button).pressed.emit()
	if not await _wait_for(func() -> bool: return _intro_skip() != null, 20.0):
		return _fail("the intro never opened after BEGIN")
	await _frames(10)
	await _shoot("intro")
	_intro_skip().pressed.emit()
	if not await _wait_for(_arrived.bind(GameFlow.TRIAL_SCENE), 60.0):
		return _fail("the intro never led to the Lower Trial Hall")
	var member := GameState.protagonist()
	var previews := PackedStringArray()
	for skill: String in CHECK_SKILLS:
		previews.append("%s %d" % [skill, roundi(SkillCheck.preview(skill))])
	_note("protagonist: %s; check skills: %s" % [
		member.display_name if member != null else "?", ", ".join(previews)
	])
	await _frames(20)
	await _shoot("lower-trial-hall")

	# The aide's UNDERTONE check needs 40; a randomized character may be locked out of it, and the
	# balloon says so. Attempt it when it is open, otherwise take the trial.
	var aide := await _talk("EntranceAide", ["Read the trial's intent", "I will take the trial"],
		"trial-aide", true)
	if aide.is_empty():
		return false
	if aide.contains("needed"):
		_note("the aide's check is locked for this character: %s" % aide)
	elif aide.contains("UNDERTONE") and not _seen.has(2):
		_seen[2] = "EntranceAide UNDERTONE check '%s', %s" % [
			aide, "passed" if GameState.flag_is_true("tutorial_gauntlet_complete") else "failed"
		]
	if not GameState.flag_is_true("tutorial_gauntlet_complete"):
		# The keeper ends the hall: SWAY when this character can attempt it, else the fight.
		var keeper := await _talk("TrialKeeper", ["No blood is needed", "Fight me"], "trial-keeper",
			true)
		if keeper.is_empty():
			return false
		if keeper.contains("SWAY") and not keeper.contains("needed") and not _seen.has(2):
			_seen[2] = "TrialKeeper SWAY check '%s', %s" % [
				keeper, "passed" if GameState.flag_is_true("tutorial_gauntlet_complete") else "failed"
			]
		if not GameState.flag_is_true("tutorial_gauntlet_complete"):
			if keeper.contains("No blood") and GameState.flag_is_true("tutorial_keeper_talk_failed"):
				keeper = await _talk("TrialKeeper", ["Fight me"], "trial-keeper-fight")
			if not await _play_out_fight("trial-keeper"):
				return false
	if not GameState.flag_is_true("tutorial_gauntlet_complete"):
		return _fail("the gauntlet is not complete after the hall")
	return await _take_exit("ExitToDom", GameFlow.TOWN_SCENE)


# --- Stage 2: Dom and the company ----------------------------------------------------------------

func _stage_dom() -> bool:
	await _frames(30)
	await _shoot("dom-arrival")
	_note("Dom notices: %s" % str(_notice_texts()))

	# Protocol item 1: the Four Arms door, the counter, and the company picker.
	if not await _use_door("TavernDoor", GameFlow.TAVERN_SCENE):
		return false
	var counter := get_tree().current_scene.find_child("CounterInteraction", true, false) as Node2D
	if counter == null:
		return _fail("the Four Arms has no counter")
	# The area notices a teleported body on a later physics step; step off and back if it has not.
	for attempt: int in 4:
		_player().global_position = counter.global_position + Vector2(0.0, 400.0 * (attempt % 2))
		for _i: int in 4:
			await get_tree().physics_frame
		_player().global_position = counter.global_position
		for _i: int in 4:
			await get_tree().physics_frame
		if bool(get_tree().current_scene.get("_counter_player_in_range")):
			break
	await _frames(5)
	_note("at the counter: in_range=%s paused=%s player=%s" % [
		str(get_tree().current_scene.get("_counter_player_in_range")), get_tree().paused,
		str(_player().global_position),
	])
	_press_action(&"interact")
	if not await _wait_for(func() -> bool: return _top_screen() == TAVERN_SCREEN, 5.0):
		await _shoot("four-arms-counter")
		return _fail("the counter opened no company picker (top screen '%s')" % _top_screen())
	var picker := UIManager._stack.back() as Control
	await _frames(10)
	_note("picker heading: %s" % str(_label_texts(picker).filter(
		func(text: String) -> bool: return text.contains("LEAD") or text.contains("Renown")
	)))
	await _shoot("four-arms-picker")
	var chosen := 0
	for check: CheckBox in picker.find_children("*", "CheckBox", true, false):
		if check.disabled or chosen == 2:
			continue
		check.button_pressed = true
		chosen += 1
	await _frames(10)
	var confirm := _button_with_text(picker, "Confirm")
	if confirm == null or confirm.disabled:
		return _fail("the picker's confirm is missing or disabled after choosing %d" % chosen)
	_note("confirm button: '%s'" % confirm.text)
	await _shoot("four-arms-chosen")
	confirm.pressed.emit()
	if not await _wait_for(func() -> bool: return GameState.has_selected_companions(), 5.0):
		return _fail("confirming the picker formed no company")
	var names := PackedStringArray()
	for member: PartyMember in GameState.party:
		names.append(member.display_name)
	_seen[1] = "Dom walked (Trial Hall exit, Four Arms door and counter); company formed: %s" % (
		", ".join(names)
	)
	await _frames(10)
	if not await _leave_interior(GameFlow.TOWN_SCENE):
		return false

	# Protocol item 3, first half: Hadrik Vale's Rain in the Register, ruled in the Town Hall.
	# (Keth Varr's Dishonest Water sits behind the Bell House, which opens only once Sella asks
	# about the bell.)
	if not await _use_door("TownHallEntrance", TOWN_HALL_SCENE):
		return false
	var standings_before := Reputation.all_standings().duplicate()
	if (await _talk(HADRIK, ["Reconstruct the rainbound register"], "hadrik-take")).is_empty():
		return false
	# Owner item 67 (b): Hadrik takes the account only once Brinna, Enna and Kessa were heard, as
	# his offer line sends the player to do. They stand in Dom, by the Registry Archive and the
	# Bell House.
	if not await _leave_interior(GameFlow.TOWN_SCENE):
		return false
	for participant: String in RAINBOUND_PARTICIPANTS:
		if not await _hear(participant):
			return false
	if not await _use_door("TownHallEntrance", TOWN_HALL_SCENE):
		return false
	if (await _talk(HADRIK, ["The census name matches both watch records"], "hadrik-trace")).is_empty():
		return false
	if (await _talk(HADRIK, ["Restore the crossed-out name"], "hadrik-ruling")).is_empty():
		return false
	_thread_ruling = str(GameState.get_flag("dom_rainbound_register_resolution"))
	var moved := PackedStringArray()
	var standings_after := Reputation.all_standings()
	for faction: Variant in standings_after:
		var before := float(standings_before.get(faction, 0.0))
		if not is_equal_approx(before, float(standings_after[faction])):
			moved.append("%s %.1f -> %.1f" % [faction, before, float(standings_after[faction])])
	_thread_note = "ruled %s; standing moved: %s; notices: %s" % [
		_thread_ruling, ", ".join(moved), str(_notice_texts())
	]
	_note("Rain in the Register %s" % _thread_note)
	await _shoot("register-ruled")
	if _thread_ruling != "restore-the-entry":
		return _fail("the register ruling did not record restore-the-entry")
	return await _leave_interior(GameFlow.TOWN_SCENE)


# --- Dialogue ------------------------------------------------------------------------------------

## Opens `npc_name`'s conversation the way a player does (stand by it, press interact). It then
## presses each choice whose text contains the next entry of `picks`, and advances plain lines
## with ui_accept until the balloon closes. Returns the label of the first pick as the balloon
## showed it (text, tag and odds), or "" on a failure, which is already logged.
## With `alternatives`, `picks` are options for the FIRST menu only, in order of preference: the
## first enabled match is taken, and any earlier locked match is reported as "<shown> || locked:
## <locked text>".
## Opens a conversation with `npc_id` and leaves it, which is what hearing a participant takes
## (owner item 67 (b): `QuestRegistry.note_spoken_with`).
func _hear(npc_id: String) -> bool:
	await _talk(npc_id, [], "hear-%s" % npc_id)
	if not GameState.flag_is_true(QuestRegistry.HEARD_FLAG_PREFIX + npc_id):
		return _fail("talking to %s did not hear them" % npc_id)
	_note("heard %s" % npc_id)
	return true


func _talk(npc_name: String, picks: Array, label: String, alternatives: bool = false) -> String:
	var npc := _npc(npc_name)
	if npc == null:
		_fail("no %s in %s" % [npc_name, _scene_path().get_file()])
		return ""
	var player := _player()
	player.global_position = npc.global_position + Vector2(0.0, 40.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await _frames(5)
	_press_action(&"interact")
	if not await _wait_for(func() -> bool: return _balloon() != null, 5.0):
		_fail("pressing interact beside %s opened no conversation" % npc_name)
		return ""
	var first_shown := ""
	var remaining := picks.duplicate()
	var deadline := Time.get_ticks_msec() + 60000
	while _balloon() != null and Time.get_ticks_msec() < deadline:
		await _frames(6)
		var choices := _choices()
		if choices.is_empty():
			var line := _balloon_line()
			if not line.is_empty() and (_heard.is_empty() or _heard[_heard.size() - 1] != line):
				_heard.append(line)
			_press_action(&"ui_accept")
			continue
		_last_choices = choices.map(_choice_text)
		var pick: SMDialogueChoice = null
		var locked_note := ""
		if alternatives and not remaining.is_empty():
			for wanted: Variant in remaining:
				for choice: SMDialogueChoice in choices:
					if not _choice_text(choice).contains(str(wanted)):
						continue
					if choice.disabled:
						locked_note += " || locked: " + _choice_text(choice)
					elif pick == null:
						pick = choice
				if pick != null:
					break
			if pick != null:
				var shown_alt := _choice_text(pick)
				_note("%s: choose '%s' of %s" % [npc_name, shown_alt, str(choices.map(_choice_text))])
				first_shown = shown_alt + locked_note
				await _shoot("%s-choice" % label)
				remaining.clear()
				pick.pressed.emit()
				continue
		elif not remaining.is_empty():
			for choice: SMDialogueChoice in choices:
				if _choice_text(choice).contains(str(remaining[0])) and not choice.disabled:
					pick = choice
					break
		if pick == null:
			# No pick left for this menu: take the last enabled choice (the leave option).
			for choice: SMDialogueChoice in choices:
				if not choice.disabled:
					pick = choice
		if pick == null:
			_fail("%s offers no enabled choice: %s" % [npc_name, str(choices.map(_choice_text))])
			return ""
		var shown := _choice_text(pick)
		_note("%s: choose '%s' of %s" % [npc_name, shown, str(choices.map(_choice_text))])
		if first_shown.is_empty() and not remaining.is_empty():
			first_shown = shown
			await _shoot("%s-choice" % label)
		if not remaining.is_empty() and shown.contains(str(remaining[0])):
			remaining.pop_front()
		pick.pressed.emit()
	if _balloon() != null:
		_fail("%s's conversation never closed" % npc_name)
		return ""
	if not remaining.is_empty():
		_fail("%s never offered %s" % [npc_name, str(remaining)])
		return ""
	await _frames(10)
	return first_shown


const BALLOON_SCRIPT := "res://ui/dialogue/dialogue_balloon.gd"


func _balloon() -> Node:
	for node: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var script := node.get_script() as Script
		if script != null and script.resource_path == BALLOON_SCRIPT and not node.is_queued_for_deletion():
			return node
	return null


func _choices() -> Array[SMDialogueChoice]:
	var found: Array[SMDialogueChoice] = []
	var balloon := _balloon()
	if balloon == null:
		return found
	for node: Node in balloon.find_children("*", "SMDialogueChoice", true, false):
		if (node as Control).is_visible_in_tree() and not node.is_queued_for_deletion():
			found.append(node as SMDialogueChoice)
	return found


func _choice_text(choice: SMDialogueChoice) -> String:
	var parts := PackedStringArray()
	for label: Label in choice.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and not label.text.is_empty():
			parts.append(label.text)
	return " | ".join(parts)


# --- Stage 3: Coiljaw's commission, the North Road, the vanguard and the Bloodbellow ------------

func _stage_road() -> bool:
	if (await _talk("MarshalCoiljaw", ["Give me the road commission"], "coiljaw-commission")).is_empty():
		return false
	if not GameState.flag_is_true("chapter_dorthkor_commissioned"):
		return _fail("Coiljaw's commission did not open the road")
	if not await _take_exit("NorthRoad", DORTHKOR_SCENE):
		return false
	await _frames(30)
	await _shoot("dorthkor-arrival")

	# The demon vanguard: walk up to the breach hound, as the run-of-show's smoke run does.
	if not await _approach("BreachHound"):
		return false
	if not await _play_out_fight("vanguard", _observe_turn):
		return false
	if not GameState.flag_is_true("defeated_breach_hound"):
		return _fail("the vanguard fight ended without defeated_breach_hound")

	# The Bloodbellow: its muster-name is the combat speech route (encounters.json `named`).
	if not await _approach("MusteredDead"):
		return false
	if not await _play_out_fight("bloodbellow", _speak_the_name):
		return false
	_note("Bloodbellow outcome: %s; dorthkor_muster_outcome=%s" % [
		String(Battle.last_result.outcome_id), str(GameState.get_flag("dorthkor_muster_outcome", ""))
	])
	_record_combat_items()
	return true


## Puts the player 150 px short of a field hostile and waits for the flow to open the fight.
func _approach(hostile_name: String, offsets: Array[Vector2] = []) -> bool:
	var hostile := get_tree().current_scene.find_child(hostile_name, true, false) as Node2D
	if hostile == null:
		return _fail("no %s on %s" % [hostile_name, _scene_path().get_file()])
	var player := _player()
	var tries: Array[Vector2] = offsets.duplicate()
	tries.append_array([Vector2(-150, 0), Vector2(-90, 20), Vector2(-40, 0)])
	for offset: Vector2 in tries:
		player.global_position = hostile.global_position + offset
		if await _wait_for(func() -> bool: return _chart_state().contains("Battle"), 6.0):
			_note("walked up to %s: the fight opened" % hostile_name)
			return true
	return _fail("walking up to %s opened no fight (chart %s)" % [hostile_name, _chart_state()])


## Each ally turn of the vanguard fight: note what a tester can see, and play the commands autoplay
## never chooses (a Defining Strike once a weakness is known, walking beside the foe first,
## onto rock height when the rim is in reach, a spell cast at the ground). Returns true when it
## acted this turn.
func _observe_turn() -> bool:
	var ally := Battle.current_ally()
	if ally == null:
		return false
	_note_what_is_visible(ally)
	await _look_for_a_blocked_cast(ally)
	if not _fight_notes.has("height") and _climb_attempts < 14 and await _climb(ally):
		return true
	if not bool(_defining.get("used", false)):
		return await _try_defining_strike(ally, "vanguard")
	if _tile_notes.is_empty() and _spell_cast_attempts < 6 and await _try_spell_cast(ally):
		return true
	if _tile_notes.is_empty() and _cell_cast_attempts < 6 and await _try_cell_cast(ally):
		return true
	return false


## Owner item 74 (a), 2026-12-11: weapon attacks no longer charge tiles; a spell card does, on the
## tiles it resolves on (`bcaedfb5`). So the run casts the first spell card the bar offers that can
## land on a foe this turn, as a tester asked about tiles would, and notes the tiles it leaves.
func _try_spell_cast(ally: BattleActor) -> bool:
	_spell_cast_attempts += 1
	var offered := PackedStringArray()
	for action: CombatAction in Battle.available_actions():
		if not action.spell or action.targets_cells() or action.no_damage:
			continue
		offered.append(String(action.id))
		for enemy: BattleActor in Battle.enemies:
			if not enemy.is_alive():
				continue
			if not bool(Battle.controller.query_action(action, enemy, {}).get("allowed", false)):
				continue
			if not bool(Battle.controller.submit_action(action.id, enemy, {}).get("allowed", false)):
				continue
			await _frames(20)
			_scan_tiles()
			_fight_notes["spell-cast"] = "%s cast %s at %s" % [ally.display_name, action.display_name, enemy.display_name]
			_note("spell cast: %s; tiles now: %s" % [
				_fight_notes["spell-cast"], "; ".join(_tile_notes) if not _tile_notes.is_empty() else "none",
			])
			await _shoot("spell-cast")
			return true
	_note("no spell card could land for %s this turn (offered: %s)" % [ally.display_name, ", ".join(offered)])
	return false


## Protocol item 4 needs a tile charge, residue or detonation. Autoplay rarely aims a spell at the
## ground, so the run casts the first cell card the bar offers that can land this turn, at the
## cells KitAI would pick, as a tester asked about tiles would. Notes the tiles it leaves.
func _try_cell_cast(ally: BattleActor) -> bool:
	_cell_cast_attempts += 1
	var foes: Array[BattleActor] = []
	for enemy: BattleActor in Battle.enemies:
		if enemy.is_alive():
			foes.append(enemy)
	var offered := PackedStringArray()
	for action: CombatAction in Battle.available_actions():
		if not action.targets_cells():
			continue
		offered.append(String(action.id))
		for candidate: Dictionary in KitAI._candidates(Battle.controller, ally, action, foes):
			var options: Dictionary = candidate["options"]
			if not bool(Battle.controller.query_action(action, null, options).get("allowed", false)):
				continue
			if not bool(Battle.controller.submit_action(action.id, null, options).get("allowed", false)):
				continue
			await _frames(20)
			_scan_tiles()
			# The cast's own cells, which may hold no unit.
			for data: Variant in options.get("cells", []):
				var cell := Vector2i(int((data as Dictionary)["x"]), int((data as Dictionary)["y"]))
				var tile := Battle.controller.tile_state_at(cell)
				if tile != null and tile.is_charged():
					var line := "cell %s charged %s x%d by %s" % [
						str(cell), tile.charge_element_id, tile.charge_level, action.display_name,
					]
					if not _tile_notes.has(line):
						_tile_notes.append(line)
			_fight_notes["cell-cast"] = "%s cast %s at %s" % [
				ally.display_name, action.display_name, str(options.get("cells", [])),
			]
			_note("cell cast: %s; tiles now: %s" % [
				_fight_notes["cell-cast"], "; ".join(_tile_notes) if not _tile_notes.is_empty() else "none",
			])
			await _shoot("cell-cast")
			return true
	_note("no cell card could land for %s this turn (offered: %s)" % [ally.display_name, ", ".join(offered)])
	return false


## Climbs Dorthkor's rock high ground (#660), as a tester heading for the advantage does: onto the
## highest reachable raised cell, or, when none is in reach this turn, as far toward the nearest
## one as the turn allows. Notes the height the forecast then reads.
func _climb(ally: BattleActor) -> bool:
	var model := Battle.controller.battlefield as GridBattlefieldModel
	var here: Vector2i = model.cell_of(ally)
	if model.elevation_at(here) >= 1:
		return false
	var raised := Vector2i(-9999, -9999)
	var raised_count := 0
	for key: Variant in model._elevation:
		var cell := key as Vector2i
		if model.elevation_at(cell) < 1 or (model._grid != null and model._grid.is_blocked_for(cell)):
			continue
		raised_count += 1
		if raised.x == -9999 or GridMetric.distance(here, cell) < GridMetric.distance(here, raised):
			raised = cell
	if raised.x == -9999:
		_first("no-height", "no open raised cell on this battlefield (%d elevation entries)" % model._elevation.size())
		return false
	if _climb_attempts == 0:
		_note("%d open raised cells; nearest to %s at %s is %s, %d away" % [
			raised_count, ally.display_name, str(here), str(raised), GridMetric.distance(here, raised)
		])
	var best: StringName = &""
	var best_key := Vector2i(1 << 20, 0)  # (distance to the raised cell, -height)
	for row: Dictionary in Battle.controller.reachable_for(ally):
		var parts := String(row["destination"]).trim_prefix("c:").split(",")
		if parts.size() < 2:
			continue
		var cell := Vector2i(int(parts[0]), int(parts[1]))
		var key := Vector2i(0 if model.elevation_at(cell) >= 1 else GridMetric.distance(cell, raised), -model.elevation_at(cell))
		if key.x < best_key.x or (key.x == best_key.x and key.y < best_key.y):
			best = StringName(String(row["destination"]))
			best_key = key
	if best.is_empty():
		return false
	_climb_attempts += 1
	var moved := Battle.controller.submit_action(&"move", null, {"destination": best})
	await _frames(20)
	var height := model.elevation_at(model.cell_of(ally))
	var context := Battle.forecast_context()
	_note("%s heads for the rock at %s: now at height %d (%s); forecast height_advantage_steps=%s vs %s" % [
		ally.display_name, str(raised), height, str(moved.get("allowed", false)),
		str(context.get("height_advantage_steps", "?")),
		Battle.current_target().display_name if Battle.current_target() != null else "?",
	])
	if height >= 1:
		await _shoot("climbed-height-%d" % height)
	_note_what_is_visible(ally)
	return bool(moved.get("allowed", false))


## The Bloodbellow: a Defining Strike if one is known, then its combat speech. Speak Its
## Muster-Name needs Order +50 and 3 Soul; Release needs one enemy round and Balance within 20 of
## the centre. A tester waiting for either guards, or Stabilizes back toward the centre.
func _speak_the_name() -> bool:
	var ally := Battle.current_ally()
	if ally == null:
		return false
	_note_what_is_visible(ally)
	await _look_for_a_blocked_cast(ally)
	if not bool(_defining.get("used", false)) and await _try_defining_strike(ally, "bloodbellow"):
		return true
	var ids: Array[StringName] = []
	for action: CombatAction in Battle.available_actions():
		ids.append(action.id)
	_first("routes", "muster routes on the bar: release=%s speak=%s" % [ids.has(RELEASE), ids.has(SPEAK_NAME)])
	for route: StringName in [SPEAK_NAME, RELEASE]:
		if not ids.has(route):
			continue
		var refusal := Battle.action_lock(Battle.controller.action_by_id(route))
		_first("route-%s-lock" % route, "%s: %s" % [route, str(refusal)])
		if not bool(refusal.get("allowed", false)):
			continue
		await _frames(10)
		await _shoot("muster-routes")
		var used := Battle.use_action(route)
		_note("combat speech %s at Balance %d after %d enemy round(s): used=%s" % [
			route, Battle.balance, Battle.enemy_rounds, used
		])
		await _frames(30)
		await _shoot("combat-speech")
		if used:
			return true
	if Battle.enemy_rounds >= 1 and absi(Battle.balance) > 20 and ids.has(&"stabilize"):
		var stabilized := Battle.use_action(&"stabilize")
		_note("Stabilize at Balance %d: used=%s" % [Battle.balance, stabilized])
		if stabilized:
			return true
	return bool(Battle.controller.submit_action(&"guard").get("allowed", false))


func _note_what_is_visible(ally: BattleActor) -> void:
	_first("scheduler", "turn order by %s" % Battle.controller.scheduler.get_script().resource_path.get_file())
	_first("balance", "Balance %d at %s's first turn" % [Battle.balance, ally.display_name])
	var weather: Variant = Battle.controller.weather
	if weather != null and weather.has_method("to_dict"):
		_first("weather", "weather %s" % str(weather.call("to_dict")))
	var context := Battle.forecast_context()
	var target := Battle.current_target()
	var versus := "%s vs %s" % [ally.display_name, target.display_name if target != null else "?"]
	if int(context.get("height_advantage_steps", 0)) != 0:
		_first("height", "height_advantage_steps=%s (%s)" % [str(context["height_advantage_steps"]), versus])
	if context.has("facing"):
		var facing := str((context["facing"] as Dictionary).get("id", "")) if context["facing"] is Dictionary else str(context["facing"])
		_first("facing-%s" % facing, "facing %s (%s)" % [facing, versus])
	_scan_tiles()


## FR-606: the first spell a party member cannot cast, and why (not the generic CAST button asking
## for a pick, and not "out of reach", which the field answers by walking in).
func _look_for_a_blocked_cast(ally: BattleActor) -> void:
	if not _locks_dumped:
		_locks_dumped = true
		var locked := PackedStringArray()
		for action: CombatAction in Battle.available_actions():
			var lock := Battle.action_lock(action)
			if not bool(lock.get("allowed", false)):
				locked.append("%s[%s%s]=%s" % [
					action.id, CombatAction.Kind.keys()[action.kind], " spell" if action.spell else "",
					str(lock.get("blocked_by", "")),
				])
		_note("locked commands at %s's first turn: %s" % [ally.display_name, ", ".join(locked)])
	if not _blocked_cast.is_empty() or ally.source_member == null:
		return
	for action: CombatAction in Battle.available_actions():
		if not (action.spell or action.kind == CombatAction.Kind.CAST) or action.kind == CombatAction.Kind.CAST:
			continue
		var lock := Battle.action_lock(action)
		if bool(lock.get("allowed", false)) or Battle.is_positional_refusal(lock):
			continue
		_blocked_cast = {
			"action": action.display_name, "ally": ally.display_name,
			"blocked_by": str(lock.get("blocked_by", "")), "message": str(lock.get("message", "")),
			"nearest_unblock": str(lock.get("nearest_unblock", {})),
		}
		_note("blocked cast: %s" % str(_blocked_cast))
		await _frames(10)
		await _shoot("blocked-cast")
		return
	var cast: CombatAction = null
	for action: CombatAction in Battle.available_actions():
		if action.kind == CombatAction.Kind.CAST:
			cast = action
			break
	if cast == null:
		return
	for ability: AbilityDefinition in TacticalTables.shared().abilities_for_unit(
		ally.source_member.id, AbilityDefinition.SLOT_ACTION
	):
		var refusal := Battle.action_refusal(cast, Battle.current_target(), {"ability_id": ability.id})
		if bool(refusal.get("allowed", false)) or Battle.is_positional_refusal(refusal):
			continue
		_blocked_cast = {
			"action": ability.display_name, "ally": ally.display_name,
			"blocked_by": str(refusal.get("blocked_by", "")),
			"message": str(refusal.get("message", "")),
			"nearest_unblock": str(refusal.get("nearest_unblock", {})),
		}
		_note("blocked cast: %s" % str(_blocked_cast))
		await _frames(10)
		await _shoot("blocked-cast")
		return


## Steps beside the selected foe (rock height first) when the Strike needs adjacency, else strikes.
func _try_defining_strike(ally: BattleActor, label: String) -> bool:
	var weaknesses := Battle.available_weaknesses()
	if weaknesses.is_empty() or _strike_attempts >= 3 or _step_attempts >= 6:
		return false
	var weakness_id := StringName(str(weaknesses[0].get("id", "")))
	var forecast := Battle.defining_strike_forecast(weakness_id)
	var target := Battle.current_target()
	if not bool(forecast.get("allowed", false)):
		if StringName(str(forecast.get("blocked_by", ""))) != &"position":
			_first("%s-defining-refused" % label, str(forecast))
			return false
		var step := _step_beside(ally, target)
		if step.is_empty():
			return false
		_step_attempts += 1
		var moved := Battle.controller.submit_action(&"move", null, {"destination": step})
		var model := Battle.controller.battlefield as GridBattlefieldModel
		_note("%s steps beside %s onto height %d: %s" % [
			ally.display_name, target.display_name, model.elevation_at(model.cell_of(ally)),
			str(moved.get("allowed", false)),
		])
		await _frames(20)
		_note_what_is_visible(ally)
		return bool(moved.get("allowed", false))
	_note("Defining Strike on %s (%s): %s; forecast %s" % [
		target.display_name, label, str(weaknesses[0].get("display_name", weakness_id)), str(forecast).left(400)
	])
	await _shoot("%s-defining-strike-offered" % label)
	_strike_attempts += 1
	var balance_before := Battle.balance
	var hp_before := target.hp
	var used := Battle.use_defining_strike(weakness_id)
	await _frames(30)
	_defining = {
		"fight": label, "target": target.display_name, "weakness": str(weakness_id), "used": used,
		"hp": "%d -> %d" % [hp_before, target.hp], "balance": "%d -> %d" % [balance_before, Battle.balance],
	}
	_note("Defining Strike result: %s" % str(_defining))
	await _shoot("%s-defining-strike" % label)
	return used


## A reachable cell beside `target`, raised cells first; "" when none.
func _step_beside(ally: BattleActor, target: BattleActor) -> StringName:
	var model := Battle.controller.battlefield as GridBattlefieldModel
	var target_cell: Vector2i = model.cell_of(target)
	var best: StringName = &""
	var best_height := -1
	for row: Dictionary in Battle.controller.reachable_for(ally):
		var handle := String(row["destination"])
		var parts := handle.trim_prefix("c:").split(",")
		if parts.size() < 2:
			continue
		var cell := Vector2i(int(parts[0]), int(parts[1]))
		if GridMetric.distance(cell, target_cell) != 1:
			continue
		var height := model.elevation_at(cell)
		if height > best_height:
			best = StringName(handle)
			best_height = height
	return best


func _scan_tiles() -> void:
	if Battle.controller == null or not (Battle.controller.battlefield is GridBattlefieldModel):
		return
	var model := Battle.controller.battlefield as GridBattlefieldModel
	var actors: Array[BattleActor] = []
	actors.append_array(Battle.allies)
	actors.append_array(Battle.enemies)
	for actor: BattleActor in actors:
		var tile := Battle.controller.tile_state_at(model.cell_of(actor))
		if tile != null and tile.is_charged():
			var line := "%s's tile charged %s x%d" % [actor.display_name, tile.charge_element_id, tile.charge_level]
			if not _tile_notes.has(line):
				_tile_notes.append(line)
				_note("tile: %s" % line)


func _on_combat_event(event: CombatEvent) -> void:
	_event_counts[event.type] = int(_event_counts.get(event.type, 0)) + 1
	var text := str(event.data)
	if text.contains("detonation") and not _fight_notes.has("detonation"):
		_fight_notes["detonation"] = "%s: %s" % [event.type, text.left(300)]
		_note("detonation seen: %s" % _fight_notes["detonation"])
	if event.type == &"action_refused" and not _fight_notes.has("refused-event"):
		_fight_notes["refused-event"] = text.left(300)


func _first(key: String, evidence: String) -> void:
	if not _fight_notes.has(key):
		_fight_notes[key] = evidence
		_note("seen %s: %s" % [key, evidence])


func _record_combat_items() -> void:
	var facings := PackedStringArray()
	for key: String in _fight_notes:
		if key.begins_with("facing-"):
			facings.append(key.trim_prefix("facing-"))
	var speech := String(Battle.last_result.outcome_id)
	var parts := PackedStringArray([
		"CT: %s" % _fight_notes.get("scheduler", "NOT SEEN"),
		"elevation: %s" % _fight_notes.get("height", "NOT SEEN"),
		"facing: %s" % (", ".join(facings) if not facings.is_empty() else "NOT SEEN"),
		"Defining Strike: %s" % (str(_defining) if bool(_defining.get("used", false)) else "NOT SEEN %s" % str(_defining)),
		"Balance/weather: %s; %s; %d balance events" % [
			_fight_notes.get("balance", "NOT SEEN"), _fight_notes.get("weather", "NOT SEEN"),
			int(_event_counts.get(&"balance_changed", 0)),
		],
		"combat speech: Bloodbellow %s" % speech,
		"tile charge/residue: %s" % ("; ".join(_tile_notes) if not _tile_notes.is_empty() else "NOT SEEN"),
		"detonation: %s" % _fight_notes.get("detonation", "not produced"),
	])
	_note("combat events: %s" % str(_event_counts))
	var complete := (
		_fight_notes.has("scheduler") and _fight_notes.has("height") and not facings.is_empty()
		and bool(_defining.get("used", false)) and _fight_notes.has("weather")
		and speech in ["named", "released"] and not _tile_notes.is_empty()
	)
	if complete:
		_seen[4] = " | ".join(parts)
	else:
		_note("item 4 incomplete: %s" % " | ".join(parts))
	if not _blocked_cast.is_empty():
		_seen[5] = "%s for %s: blocked_by=%s, '%s', nearest unblock %s" % [
			_blocked_cast["action"], _blocked_cast["ally"], _blocked_cast["blocked_by"],
			_blocked_cast["message"], _blocked_cast["nearest_unblock"],
		]


# --- Stage 4: home by the road, the read-back, a save and a load -------------------------------

func _stage_return() -> bool:
	if not await _leave_field_to(GameFlow.TOWN_SCENE):
		return false
	# Item 3, second half: after the road, Hadrik reads the ruling back.
	if not await _use_door("TownHallEntrance", TOWN_HALL_SCENE):
		return false
	_heard.clear()
	if (await _talk(HADRIK, ["How is the restored witness recorded?"], "hadrik-readback")).is_empty():
		return false
	var readback := ""
	for line: String in _heard:
		if line.contains("WITNESS"):
			readback = line
	_note("Hadrik's read-back: %s (all lines: %s)" % [readback, str(_heard)])
	if readback.is_empty():
		return _fail("Hadrik offered the read-back but no WITNESS line was shown")
	_seen[3] = "Rain in the Register in the Town Hall, %s. After the Dorthkor Road fights, Hadrik reads it back: '%s'" % [
		_thread_note, readback
	]
	if not await _leave_interior(GameFlow.TOWN_SCENE):
		return false
	return await _save_and_load()


## Leaves a field by its TravelExit to `destination`.
func _leave_field_to(destination: String) -> bool:
	for node: Node in get_tree().current_scene.find_children("*", "TravelExit", true, false):
		if str(node.get("target_scene")) == destination:
			return await _take_exit(String(node.name), destination)
	return _fail("no exit from %s to %s" % [_scene_path().get_file(), destination.get_file()])


## Protocol item 6, as the run-of-show's smoke run does it: save from the pause menu, quit to the
## main menu, Load Game, then compare what a tester can see before and after.
func _save_and_load() -> bool:
	await _frames(20)
	var before := _visible_state()
	await _shoot("before-save")
	_press_action(&"ui_cancel")
	if not await _wait_for(func() -> bool: return _top_screen() == PAUSE_MENU_SCENE, 10.0):
		return _fail("Esc opened no pause menu (top '%s')" % _top_screen())
	await _frames(10)
	var pause := UIManager._stack.back() as Control
	var slot := pause.find_child("ManualSaveSlot1", true, false) as Button
	if slot == null:
		return _fail("the pause menu has no ManualSaveSlot1")
	slot.pressed.emit()
	await _frames(10)
	var status := pause.find_child("SaveStatus", true, false) as Label
	_note("save: '%s'" % (status.text if status != null else "?"))
	await _shoot("saved")
	var to_menu := _button_with_text(pause, "Main Menu")
	if to_menu == null:
		return _fail("the pause menu has no Main Menu button")
	to_menu.pressed.emit()
	if not await _wait_for(func() -> bool: return _scene_path() == GameFlow.MAIN_MENU_SCENE, 30.0):
		return _fail("Main Menu never reached the title")
	await _frames(20)
	var load_button := _button_with_text(get_tree().current_scene, "Load Game")
	if load_button == null:
		return _fail("the title has no Load Game button")
	load_button.pressed.emit()
	if not await _wait_for(func() -> bool: return _top_screen() == LOAD_GAME_SCENE, 10.0):
		return _fail("Load Game opened no load screen (top '%s')" % _top_screen())
	await _frames(10)
	var load_slot := (UIManager._stack.back() as Control).find_child("LoadSlot1", true, false) as Button
	_note("load slot: '%s' disabled=%s" % [load_slot.text if load_slot != null else "?", load_slot.disabled if load_slot != null else true])
	await _shoot("load-screen")
	if load_slot == null or load_slot.disabled:
		return _fail("slot 1 is not loadable")
	load_slot.pressed.emit()
	if not await _wait_for(_arrived.bind(str(before["scene"])), 60.0):
		return _fail("loading slot 1 never reached %s" % str(before["scene"]).get_file())
	await _frames(40)
	var after := _visible_state()
	await _shoot("after-load")
	var differences := PackedStringArray()
	for key: String in before:
		if str(before[key]) != str(after.get(key, "")):
			differences.append("%s: %s -> %s" % [key, str(before[key]), str(after.get(key, ""))])
	_note("state before save: %s" % str(before))
	_note("state after load: %s" % str(after))
	if not differences.is_empty():
		return _fail("save/load changed what a tester sees: %s" % "; ".join(differences))
	_seen[6] = "slot 1 saved and loaded through the title; %d visible fields match (%s)" % [
		before.size(), ", ".join(PackedStringArray(before.keys()))
	]
	return true


## What a tester can compare across a save and a load.
func _visible_state() -> Dictionary:
	var party := PackedStringArray()
	for member: PartyMember in GameState.party:
		party.append("%s %d/%d" % [member.display_name, member.hp, member.max_hp])
	var position := _player().global_position if _player() != null else Vector2.ZERO
	return {
		"scene": _scene_path(),
		"position": "(%d, %d)" % [roundi(position.x / 4.0) * 4, roundi(position.y / 4.0) * 4],
		"party": ", ".join(party),
		"gp": GameState.gp,
		"register": str(GameState.get_flag("dom_rainbound_register_resolution", "")),
		"muster": str(GameState.get_flag("dorthkor_muster_outcome", "")),
		"rennen": "%.1f" % Reputation.standing("rennen"),
		"renown": "%.1f" % Renown.reputation(),
		"gauge": "%.1f" % GameState.soul_meter,
		"objective": ChapterOneProgress.Stage.keys()[ChapterOneProgress.current_stage()],
	}


# --- Stage 5: Coiljaw's ruling, the chapter's end, and the mock NG+ rollover -------------------

func _stage_chapter_end() -> bool:
	var outcome := str(GameState.get_flag("dorthkor_muster_outcome", ""))
	if not REPORT_LINES.has(outcome):
		return _fail("no Bloodbellow outcome to report (%s)" % outcome)
	_heard.clear()
	if (await _talk("MarshalCoiljaw", [
		REPORT_LINES[outcome], "How will the roll record the muster?", "The demons are the immediate threat",
	], "coiljaw-report")).is_empty():
		return false
	_note("Coiljaw's report and ruling: %s" % str(_heard))
	if not await _wait_for(func() -> bool: return _top_screen() == CHAPTER_COMPLETE_SCENE, 20.0):
		return _fail("the ruling opened no chapter-complete screen (chart %s, top '%s')" % [
			_chart_state(), _top_screen()
		])
	await _frames(20)
	await _shoot("chapter-complete")
	var complete := UIManager._stack.back() as Control
	var begin := complete.find_child("BeginMockNgPlus", true, false) as Button
	if begin == null:
		return _fail("the chapter-complete screen has no Begin Mock NG+")
	begin.pressed.emit()
	if not await _wait_for(func() -> bool: return _scene_path() == GameFlow.MAIN_MENU_SCENE, 30.0):
		return _fail("Begin Mock NG+ never reached the title")
	await _frames(20)
	var notice := get_tree().current_scene.find_child("MockNgPlusNotice", true, false) as Label
	var notice_text := notice.text if notice != null and notice.is_visible_in_tree() else "(no notice)"
	_note("title after the rollover: %s" % notice_text)
	await _shoot("title-armed")

	# The new game: the same chargen, intro and Lower Trial Hall, then Dom.
	if not await _stage_trial_hall():
		return false
	_note("NG+ active: %s; block %s" % [NGPlus.is_active(SaveGame.ng_plus), str(SaveGame.ng_plus).left(300)])
	await _frames(30)
	_heard.clear()
	if (await _talk("MarshalCoiljaw", ["You gave me this commission once before"], "coiljaw-echo")).is_empty():
		return false
	var echo := " / ".join(_heard)
	# The packet also names Hadrik Vale's archive hub; record what his conversation offers.
	var hadrik_offer := "not checked"
	if await _use_door("TownHallEntrance", TOWN_HALL_SCENE):
		_heard.clear()
		var offered := await _talk(HADRIK, ["Have you filed a reflection that remembers me?", "Close the drawer"], "hadrik-echo", true)
		hadrik_offer = "offered" if offered.contains("reflection") else "NOT offered (hub: %s)" % str(_last_choices)
		_note("Hadrik's NG+ echo: %s" % hadrik_offer)
	_seen[7] = "chapter complete -> Begin Mock NG+ -> title '%s' -> new game with NG+ active=%s; Coiljaw: 'You gave me this commission once before.' -> '%s'. Hadrik's echo line: %s" % [
		notice_text, NGPlus.is_active(SaveGame.ng_plus), echo, hadrik_offer,
	]
	return true


## The visible text of the balloon's current line.
func _balloon_line() -> String:
	var balloon := _balloon()
	if balloon == null:
		return ""
	for node: Node in balloon.find_children("*", "RichTextLabel", true, false):
		var label := node as RichTextLabel
		if label.is_visible_in_tree() and not label.get_parsed_text().strip_edges().is_empty():
			return label.get_parsed_text().strip_edges()
	return ""


# --- Fights --------------------------------------------------------------------------------------

func _play_out_fight(label: String, scripted: Callable = Callable()) -> bool:
	if not await _wait_for(func() -> bool: return Battle.session_active or Battle.controller != null, 20.0):
		return _fail("the %s fight never opened" % label)
	await _frames(30)
	await _shoot("%s-fight" % label)
	var steps := 0
	var deadline := Time.get_ticks_msec() + 240000
	while Time.get_ticks_msec() < deadline:
		if Battle.ended and (_bar_continue() != null or not _chart_state().contains("Battle")):
			break
		if Battle.controller != null and not Battle.ended:
			if scripted.is_valid() and Battle.controller.state == CombatController.State.ALLY_TURN:
				Battle.controller.autoplay_allies = false
				if await scripted.call():
					await _frames(5)
					continue
			Battle.controller.autoplay_allies = true
			if not Battle.controller.autoplay_step():
				await get_tree().process_frame
			steps += 1
			if steps % 20 == 0:
				await get_tree().process_frame
		else:
			await get_tree().process_frame
	if not Battle.ended:
		return _fail("the %s fight never ended" % label)
	_note("%s fight ended: %s after %d autoplay steps" % [
		label, BattleResult.State.keys()[Battle.last_result.state], steps,
	])
	await _frames(30)
	await _shoot("%s-ended" % label)
	return await _leave_the_fight()


func _leave_the_fight() -> bool:
	for _press: int in 4:
		if UIManager._reward_reveal == null or not UIManager._reward_reveal.visible:
			break
		_press_action(&"ui_accept")
		await _frames(10)
	if not _chart_state().contains("Battle"):
		return await _wait_for(func() -> bool: return not Battle.session_active, 20.0)
	if not await _wait_for(func() -> bool: return _bar_continue() != null, 15.0):
		return _fail("the combat bar never offered CONTINUE after the fight")
	_bar_continue().pressed.emit()
	await _frames(10)
	if _top_screen() == "res://ui/screens/loot_panel/loot_panel.tscn":
		await _shoot("spoils")
		var panel := UIManager._stack.back() as Control
		(panel.find_child("TakeAllButton", true, false) as Button).pressed.emit()
		await _frames(10)
		if _top_screen() == "res://ui/screens/loot_panel/loot_panel.tscn":
			(panel.find_child("CloseButton", true, false) as Button).pressed.emit()
	if not await _wait_for(func() -> bool: return _chart_state() == "Active", 15.0):
		return _fail("after CONTINUE the chart is %s, not Active" % _chart_state())
	return true


func _bar_continue() -> Button:
	var scene := get_tree().current_scene
	var button := scene.find_child("ContinueButton", true, false) as Button if scene != null else null
	return button if button != null and button.is_visible_in_tree() else null


# --- Travel --------------------------------------------------------------------------------------

## Stands in a door's range and presses interact, as a player does, then waits for `destination`.
func _use_door(door_name: String, destination: String) -> bool:
	var door := get_tree().current_scene.find_child(door_name, true, false) as Node2D
	if door == null:
		return _fail("no %s in %s" % [door_name, _scene_path().get_file()])
	# Stand on the threshold, as a tester does; #665's InteractionFocus gives the door the key.
	_player().global_position = door.global_position
	await get_tree().physics_frame
	await get_tree().physics_frame
	await _frames(5)
	_press_action(&"interact")
	if not await _wait_for(_arrived.bind(destination), 60.0):
		await _shoot("door-refused")
		var retry: Variant = door.call("_try_travel") if door.has_method("_try_travel") else "?"
		return _fail("interacting at %s never reached %s (chart %s, scene %s; in_range=%s unlocked=%s required_flag='%s'; direct _try_travel()=%s last_travel_error='%s' screens=%s)" % [
			door_name, destination.get_file(), _chart_state(), _scene_path().get_file(),
			str(door.get("_player_in_range")),
			str(door.call("_is_unlocked")) if door.has_method("_is_unlocked") else "?",
			str(door.get("required_flag")), str(retry), GameFlow.last_travel_error,
			str(UIManager._stack.map(func(screen: Control) -> String: return screen.scene_file_path.get_file())),
		])
	_note("used %s into %s" % [door_name, destination.get_file()])
	await _frames(20)
	return true


## Leaves an interior: its ExitDoor (E on the threshold), else walks onto its TravelExit or Exit area.
func _leave_interior(destination: String) -> bool:
	var scene := get_tree().current_scene
	if scene.find_child("ExitDoor", true, false) is BuildingDoor:
		return await _use_door("ExitDoor", destination)
	var exits: Array[Node] = scene.find_children("*", "TravelExit", true, false)
	var way_out: Node2D = exits[0] as Node2D if not exits.is_empty() else null
	if way_out == null:
		way_out = scene.find_child("Exit", true, false) as Node2D
	if way_out == null:
		return _fail("no way out of %s" % _scene_path().get_file())
	return await _take_exit(String(way_out.name), destination)

## Steps onto an exit the way a player walks over it, then waits for the destination.
func _take_exit(exit_name: String, destination: String) -> bool:
	var exit := get_tree().current_scene.find_child(exit_name, true, false) as Node2D
	if exit == null:
		return _fail("no %s in %s" % [exit_name, _scene_path().get_file()])
	_player().global_position = exit.global_position
	if not await _wait_for(_arrived.bind(destination), 60.0):
		return _fail("walking onto %s never reached %s (chart %s)" % [
			exit_name, destination.get_file(), _chart_state()
		])
	_note("took %s to %s" % [exit_name, destination.get_file()])
	return true


# --- Utilities -----------------------------------------------------------------------------------

## An NPC by node name, or a placed NPC by its `npc_id` (placed townsfolk get generated names).
func _npc(key: String) -> Node2D:
	var scene := get_tree().current_scene
	var named := scene.find_child(key, true, false) as Node2D
	if named != null:
		return named
	for node: Node in scene.find_children("*", "NPC", true, false):
		# Scene-authored NPCs carry `npc_id`; TownNpcSpawner's carry it as meta.
		if str(node.get("npc_id")) == key or str(node.get_meta(&"npc_id", "")) == key:
			return node as Node2D
	return null


func _label_texts(root: Node) -> Array[String]:
	var texts: Array[String] = []
	for node: Node in root.find_children("*", "Label", true, false):
		if (node as Label).is_visible_in_tree() and not (node as Label).text.is_empty():
			texts.append((node as Label).text)
	return texts


func _player() -> Node2D:
	return get_tree().current_scene.find_child("Player", true, false) as Node2D


func _notice_texts() -> Array:
	var notices := get_tree().current_scene.find_child("ConsequenceNotices", true, false)
	return notices.call("visible_notice_texts") if notices != null else []


func _screen_named(child_name: String) -> Control:
	for screen: Control in UIManager._stack:
		if screen.find_child(child_name, true, false) != null:
			return screen
	var scene := get_tree().current_scene
	if scene is Control and scene.find_child(child_name, true, false) != null:
		return scene as Control
	return null


func _intro_skip() -> Button:
	for screen: Control in UIManager._stack:
		if screen is IntroNarrationScreen:
			return _button_with_text(screen, "Skip")
	return null


func _button_with_text(root: Node, text: String) -> Button:
	if root == null:
		return null
	for node: Node in root.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text.to_lower().contains(text.to_lower()) and button.is_visible_in_tree():
			return button
	return null


func _top_screen() -> String:
	return UIManager._stack.back().scene_file_path if UIManager.is_open() else ""


func _chart_state() -> String:
	var states: PackedStringArray = []
	for state_name: String in ["Active", "Paused", "Battle", "Loading", "ChapterComplete"]:
		var state := GameFlow.get_node_or_null("StateChart/Root/Playing/%s" % state_name)
		if state != null and bool(state.get("active")):
			states.append(state_name)
	return "/".join(states) if not states.is_empty() else "none"


func _press_action(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)


func _arrived(scene_path: String) -> bool:
	return _scene_path() == scene_path and not GameFlow._waiting_for_level


func _scene_path() -> String:
	var scene := get_tree().current_scene
	return scene.scene_file_path if scene != null else ""


func _wait_for(condition: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if bool(condition.call()):
			return true
		await get_tree().process_frame
	return false


func _frames(count: int) -> void:
	for _i: int in count:
		await get_tree().process_frame


func _shoot(label: String) -> void:
	_shots += 1
	var file_name := "%02d-%s.jpg" % [_shots, label]
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	if image.get_width() > CAPTURE_WIDTH:
		var height := int(round(float(image.get_height()) * CAPTURE_WIDTH / image.get_width()))
		image.resize(CAPTURE_WIDTH, height, Image.INTERPOLATE_LANCZOS)
	var path := _dir.path_join(file_name)
	_note("capture %s: %s" % [file_name, error_string(image.save_jpg(path, 0.82))])


func _note(line: String) -> void:
	print(line)
	_log.append(line)


func _fail(reason: String) -> bool:
	_note("SLICE-RUN: FAILED — %s" % reason)
	return false
