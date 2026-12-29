extends Node
## GameFlow — the explicit state machine that owns menu/game flow.
##
## THE CHART IS POLICY; LOADERS ARE MECHANISM (see docs/godot-architecture.md):
##  - UI code sends events here (`GameFlow.send_event("new_game")`) and NEVER names a
##    destination or calls change_scene_to_file().
##  - This script's state handlers call SceneLoader (Maaack) to move scenes, and
##    UIManager to draw overlay screens.
##
## Chart shape (see game_flow.tscn):
##   Root
##   ├── Boot                      splash/config; auto-advances via "boot_done"
##   ├── Menus
##   │   ├── Title                 (Options/Credits states land with Maaack's menus)
##   │   ├── CharacterCreation     the Register of Persons (#98/#129) — new-game only
##   │   └── IntroNarration        provisional opening beats — new-game only;
##   │                             "Continue" skips both states (save already has a character)
##   └── Playing
##       ├── Loading               calls loader for `_target_scene`; leaves on "level_ready"
##       ├── Active                re-enters Loading on "travel" (see travel())
##       ├── Paused                pause overlay + tree pause live here
##       └── Battle                battle HUD + field combat mode live here
##
## Events: boot_done · start_chargen · new_game · intro_done · level_ready · pause ·
##         resume · to_main_menu · enter_battle · enter_set_piece · battle_end · travel

const MAIN_MENU_SCENE := "res://ui/screens/main_menu.tscn"
## Strings only: the guarded debug route must not pull excluded assets into exports.
const DEV_ROOM_SCENE := "res://dev/dev_room.tscn"
const DEV_ROOM_BOOTSTRAP := "res://dev/dev_room_bootstrap.gd"
const QUEST_AUDIT_SCRIPT := "res://tools/quest_audit.gd"
## The starting town (Dom) — the first gameplay scene loaded on a new game.
const TOWN_SCENE := "res://world/starting_town.tscn"
## New games enter the opening gauntlet here after the narration. Save loading
## keeps its resolved destination and bypasses this target entirely.
const TRIAL_SCENE := "res://world/interiors/lower_trial_hall.tscn"
## The original field/wilds vertical slice (Iris, Bog Wight, the Loamroot fetch
## quest) — now reached from the town via a TravelExit, not booted directly.
const WILDS_SCENE := "res://world/test_room.tscn"
const DORTHKOR_SCENE := "res://world/dorthkor_road.tscn"
const WOUND_LIP_SCENE := "res://world/wound_lip.tscn"
const TAVERN_SCENE := "res://world/interiors/dom_tavern.tscn"
## The 5v5 class demo's arena (debug builds only): Kesselford's open ground. An exterior,
## because only exteriors carry PartyFollowers (an interior gives four of the five no body),
## and one with no authored hostiles; its spawn slot is left empty for the demo.
const CLASS_DEMO_SCENE := "res://world/kesselford.tscn"
## The open square outside the wayhouse, with room for two lines of five.
const CLASS_DEMO_SPAWN := &"from_kesselford_wayhouse"
const KESSELFORD_WALK_SCENE := "res://world/kesselford.tscn"
const KESSELFORD_WALK_SPAWN := &"from_kesselford_wayhouse"
## Authored reputation-gated doorways → the chart expression property whose
## guard decides them. Keyed by the authored definition itself, so the id,
## destination and band requirement are all READ from the .tres rather than
## copied here. Add a row plus a guarded transition pair in the chart; never
## add a threshold literal to the .tscn.
const AREA_ACCESS_TRANSITIONS := {
	BuildingTransitionRegistry.GARRISON_YARD_ENTER: &"garrison_access_granted",
}
## Derived from the authored transition, never restated. Renaming the .tres id
## or repointing its destination moves these with it.
static var GARRISON_YARD_TRANSITION_ID: StringName = (
	BuildingTransitionRegistry.GARRISON_YARD_ENTER.id
)
static var GARRISON_YARD_SCENE: String = (
	BuildingTransitionRegistry.GARRISON_YARD_ENTER.destination_scene
)
## Every scene UIManager should treat as "in gameplay" (see _in_gameplay()). A snapshot of the
## registry, refreshed on `LocationRegistry.locations_changed`; travel validation queries
## `LocationRegistry.is_gameplay_scene()` directly (E3.3b / #342).
var GAMEPLAY_SCENES: Array[String] = _gameplay_scenes()
## Project-owned, DS-styled scene running the Maaack LoadingScreen script —
## replaces the addon's stock grey screen (never edit the addon itself).
const LOADING_SCREEN := "res://ui/flow/loading_screen.tscn"
const PAUSE_MENU := preload("res://ui/screens/pause_menu.tscn")
const CHARACTER_CREATION_SCREEN := preload("res://ui/screens/character_creation.tscn")
const INTRO_NARRATION_SCREEN := preload("res://ui/screens/intro_narration.tscn")
const DEPLOYMENT_SCREEN := preload("res://ui/screens/deployment/deployment.tscn")
## Standalone combat shell for a fight with no field (tools and tests): hosts a FieldHUD in
## combat over a backdrop. On a live field the field's own HUD grows its combat parts
## instead (owner 2026-11-01); CombatOverlay renders the fight on the field.
const BATTLE_HUD := preload("res://ui/screens/battle.tscn")
const CHAPTER_COMPLETE_SCREEN := preload("res://ui/screens/chapter_complete.tscn")

var _waiting_for_level := false
## Battle → Paused → Battle keeps the fight live (D3); this flag tells the Battle exit/enter
## hooks that they are bracketing a pause, not ending or starting a fight.
var _battle_paused := false
## The editor shares Paused, but owns neither the pause menu nor an existing pause.
var _editor_owns_pause := false
var _pending_fast_travel_cost := 0
var _fast_travel_in_progress := false
var _loading_fallback_scene := ""
var _recovering_from_failure := false
## Set by a failed scene load, read (and cleared) by the next screen that can
## report it to the player — currently the region map, the only fast-travel UI.
var last_travel_error := ""
## Hostiles alerted while an outcome was on screen, waiting for CONTINUE. Untyped: a scene
## change can free one while it waits.
var _held_alerts: Array = []

## Which scene Loading loads next — TOWN_SCENE on the initial new_game, or
## whatever travel() set it to on a re-entry.
var _target_scene := TOWN_SCENE
var _target_spawn_id: StringName = &"default"
var _pending_area_scene := ""
var _pending_area_spawn: StringName = &"default"
var _area_access_result := -1
var _skip_next_breath_refill := false
## SR7: the hub a lost ambient fight wakes the party at, held from `battle_ended` until the
## battle state exits (the player has dismissed the outcome).
var _pending_defeat_wake: StringName = &""
## SR7: that wake's destination and the gp it cost, for the notice shown on arrival.
var _wake_notice_hub: StringName = &""
var _wake_notice_coin := 0
## SR7: the defeat's one checkpoint, requested once the wake hub's level is ready.
var _wake_checkpoint_pending := false
const WAKE_CHECKPOINT_DETAIL := "session-defeat"
## Shown by the region map when a journey is refused because a fight is paused under it.
const JOURNEY_FIGHT_REFUSAL := "FINISH THE FIGHT BEFORE TRAVELLING"
## Why a road rest is refused (#732). DRAFT lines, owner item 92.
const REST_FIGHT_REFUSAL := "NO REST IN A FIGHT"
const REST_ROAD_REFUSAL := "REST NEEDS A ROAD UNDER YOU"
const REST_PLACE_REFUSAL := "NO REST IN THIS PLACE"
const REST_HOSTILE_REFUSAL := "NO REST WITH A FOE IN SIGHT"
var travel_plan: TravelPlan = null
## The runtime state from before the class demo, restored when the flow returns to the title.
## Non-empty exactly while the demo owns the sandbox.
var _class_demo_snapshot: Dictionary = {}
var _class_demo_pending := false
## Open dialogue balloons (each one reports its open and close). A fight a conversation asks
## for waits in `_after_conversation` until the last one closes and the tree is unpaused.
var _open_conversations := 0
var _after_conversation: Array[Callable] = []
var _dev_room_session: Node

@onready var chart: StateChart = $StateChart


static func _gameplay_scenes() -> Array[String]:
	# The tavern interior is registered in LocationRegistry like every other
	# interior, so the registry is the single source of gameplay scenes.
	return LocationRegistry.gameplay_scenes()


func _on_locations_changed() -> void:
	GAMEPLAY_SCENES = _gameplay_scenes()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not LocationRegistry.locations_changed.is_connected(_on_locations_changed):
		LocationRegistry.locations_changed.connect(_on_locations_changed)
	# Standalone audits run as the SceneTree main loop and quit from _initialize().
	# Do not start an unrelated asynchronous title-screen load that the audit will
	# terminate mid-parse.
	if _is_quest_audit_cli(OS.get_cmdline_args()):
		return
	_restore_travel_plan()
	if not Battle.battle_ended.is_connected(_on_journey_battle_ended):
		Battle.battle_ended.connect(_on_journey_battle_ended)
	if not Battle.battle_ended.is_connected(_on_defeat_wake_battle_ended):
		Battle.battle_ended.connect(_on_defeat_wake_battle_ended)
	# Local visual-regression captures can launch a gameplay scene directly
	# without the Boot state immediately replacing it with the title screen.
	if OS.get_cmdline_user_args().has("capture-scene"):
		return
	SceneLoader.set_loading_screen(LOADING_SCREEN)
	SaveGame.session_clock.loading_scene_path = LOADING_SCREEN
	SceneLoader.scene_loaded.connect(_on_scene_loaded)
	if not SaveGame.load_requested.is_connected(_on_load_requested):
		SaveGame.load_requested.connect(_on_load_requested)
	if not SaveGame.loaded.is_connected(_on_save_loaded):
		SaveGame.loaded.connect(_on_save_loaded)
	# Mirror derived standings into chart expression properties so transition
	# GUARDS (not if-blocks) can read them: e.g. expression `rep_mirror_choir >= 15`.
	Reputation.reputation_changed.connect(
		func(faction: String, standing: float, _e: ReputationEvent) -> void:
			chart.set_expression_property("rep_" + faction.replace("-", "_"), standing)
			_sync_reputation_guards()
	)
	_sync_reputation_guards()
	_sync_battle_guard()

	$StateChart/Root/Menus/Title.state_entered.connect(_on_title_entered)
	$StateChart/Root/Menus/Title.state_exited.connect(_on_title_exited)
	$StateChart/Root/Menus/DevRoom.state_entered.connect(_on_dev_room_entered)
	$StateChart/Root/Menus/CharacterCreation.state_entered.connect(_on_character_creation_entered)
	$StateChart/Root/Menus/CharacterCreation.state_exited.connect(_on_character_creation_exited)
	$StateChart/Root/Menus/IntroNarration.state_entered.connect(_on_intro_narration_entered)
	$StateChart/Root/Menus/IntroNarration.state_exited.connect(_on_intro_narration_exited)
	$StateChart/Root/Playing/Loading.state_entered.connect(_on_loading_entered)
	$StateChart/Root/Playing/Loading/ToActive.taken.connect(_on_loading_to_active)
	$StateChart/Root/Playing/Active/ToGarrisonLoading.taken.connect(
		_on_area_access_allowed
	)
	$StateChart/Root/Playing/Active/RefuseGarrison.taken.connect(
		_on_area_access_refused
	)
	# A queued area-access event that never drains while Active would otherwise
	# leave its destination staged indefinitely, and a second such request would
	# overwrite the first's staging before either handler consumed it. Leaving
	# Active means no guarded area transition can still fire, so the staging is
	# dead by definition.
	$StateChart/Root/Playing/Active.state_exited.connect(_clear_pending_area)
	$StateChart/Root/Playing/Active/ToPaused.taken.connect(_on_active_pause_taken)
	$StateChart/Root/Playing/Active/ToEditorPaused.taken.connect(
		_on_editor_pause_taken.bind(false)
	)
	$StateChart/Root/Playing/Paused.state_entered.connect(_on_paused_entered)
	$StateChart/Root/Playing/Paused.state_exited.connect(_on_paused_exited)
	var deployment_states := [
		$StateChart/Root/Playing/DeploymentSlate,
		$StateChart/Root/Playing/DeploymentAttune,
		$StateChart/Root/Playing/DeploymentLoadout,
		$StateChart/Root/Playing/DeploymentPlace,
	]
	for index: int in deployment_states.size():
		deployment_states[index].state_entered.connect(_on_deployment_entered.bind(index))
		deployment_states[index].state_exited.connect(_on_deployment_exited)
	$StateChart/Root/Playing/Battle.state_entered.connect(_on_battle_entered)
	$StateChart/Root/Playing/Battle.state_exited.connect(_on_battle_exited)
	$StateChart/Root/Playing/Battle/ToPaused.taken.connect(_on_battle_pause_taken)
	$StateChart/Root/Playing/Battle/ToEditorPaused.taken.connect(
		_on_editor_pause_taken.bind(true)
	)
	$StateChart/Root/Playing/Paused/ToMenus.taken.connect(_on_paused_to_menus_taken)
	$StateChart/Root/Playing/ChapterComplete.state_entered.connect(_on_chapter_complete_entered)
	$StateChart/Root/Playing/ChapterComplete.state_exited.connect(_on_chapter_complete_exited)

	# Boot is where splash/config-load will live; nothing to wait on yet.
	send_event.call_deferred("boot_done")


static func _is_quest_audit_cli(arguments: PackedStringArray) -> bool:
	var script_index := arguments.find("--script")
	return (
		script_index >= 0
		and script_index + 1 < arguments.size()
		and arguments[script_index + 1] == QUEST_AUDIT_SCRIPT
	)


## The single entry point UI code uses to talk to the chart.
func send_event(event: StringName) -> void:
	_sync_battle_guard()
	chart.set_expression_property(&"dev_room_available", OS.is_debug_build()
		and ResourceLoader.exists(DEV_ROOM_BOOTSTRAP)
		and ResourceLoader.exists(DEV_ROOM_SCENE)
		and not SaveGame.runtime_sandbox_is_armed())
	chart.send_event(event)


func _sync_battle_guard() -> void:
	var access: Dictionary = Battle.can_fight_here()
	chart.set_expression_property(&"can_fight_here", bool(access.get("allowed", false)))


## Adapter seam. Only the chart's guarded pause transition acquires editor pause ownership.
func set_editor_open(open: bool) -> void:
	if bool(chart.get_expression_property(&"editor_open", false)) == open:
		return
	chart.set_expression_property(&"editor_open", open)
	if open:
		send_event(&"pause")
	elif _editor_owns_pause:
		_editor_owns_pause = false
		if $StateChart/Root/Playing/Paused.active:
			send_event(&"resume")
		else:
			# Loading or another chart owner may already have left Paused.
			get_tree().paused = false


func _on_editor_pause_taken(from_battle: bool) -> void:
	_editor_owns_pause = true
	if from_battle:
		_on_battle_pause_taken()
	else:
		_on_active_pause_taken()


func _on_active_pause_taken() -> void:
	chart.set_expression_property(&"resume_to_battle", false)


func _on_battle_pause_taken() -> void:
	_battle_paused = true
	chart.set_expression_property(&"resume_to_battle", true)


func _on_paused_to_menus_taken() -> void:
	_battle_paused = false
	chart.set_expression_property(&"resume_to_battle", false)


## Why a journey may not start or move on right now, or empty when it may. The region map is
## reachable from the pause menu during a fight too, and a journey's arrival or ambush would
## leave that fight behind (#649).
func journey_refusal() -> String:
	var fight_paused: bool = (
		$StateChart/Root/Playing/Paused.active
		and bool(chart.get_expression_property(&"resume_to_battle", false))
	)
	if fight_paused or $StateChart/Root/Playing/Battle.active:
		return JOURNEY_FIGHT_REFUSAL
	return ""


func start_journey(origin_id: StringName, destination_id: StringName) -> bool:
	if not journey_refusal().is_empty():
		return false
	var route := WorldMapRegistry.route_between(origin_id, destination_id)
	if route.is_empty():
		return false
	var seed_rng := RandomNumberGenerator.new()
	seed_rng.randomize()
	var plan := TravelPlan.new()
	plan.origin_id = origin_id
	plan.destination_id = destination_id
	plan.total_steps = maxi(int(route.get("steps", 0)), 0)
	plan.rng_seed = seed_rng.randi()
	plan.encounter_schedule = EncounterDirector.build_schedule(route, plan.rng_seed)
	travel_plan = plan
	_persist_travel_plan()
	return true


func advance_journey(steps: int = 1) -> Dictionary:
	if travel_plan == null or travel_plan.state != TravelPlan.State.EN_ROUTE:
		return {}
	var refusal := journey_refusal()
	if not refusal.is_empty():
		return {"event": "refused", "message": refusal}
	# A multi-step advance can never carry the party past an unresolved
	# encounter boundary (or the destination): clamp to the first unresolved
	# slot's at_step so every scheduled interruption fires at its own step.
	var target_step := mini(
		travel_plan.progress_step + maxi(steps, 0), travel_plan.total_steps
	)
	for slot: Dictionary in travel_plan.encounter_schedule:
		if not bool(slot.get("resolved", false)):
			target_step = mini(target_step, int(slot.get("at_step", 0)))
			break
	travel_plan.progress_step = maxi(target_step, travel_plan.progress_step)
	var route := _journey_route()
	var slot_index := _next_reached_slot_index()
	if slot_index >= 0:
		travel_plan.state = TravelPlan.State.AVOID_PROMPT
		_persist_travel_plan()
		var slot: Dictionary = travel_plan.encounter_schedule[slot_index]
		if EncounterCatalog.is_event(slot["encounter_id"]):
			RoadOddities.mark_seen(slot["encounter_id"])
			return {"event": "oddity_prompt", "encounter_id": StringName(slot["encounter_id"])}
		return {
			"event": "encounter_prompt",
			"encounter_id": StringName(slot["encounter_id"]),
			"avoidance_chance": EncounterDirector.avoidance_chance(route, GameState.party),
		}
	if travel_plan.progress_step >= travel_plan.total_steps:
		travel_plan.state = TravelPlan.State.ARRIVED
		var phases_cost := maxi(int(route.get("phases_cost", 0)), 0)
		travel_plan.elapsed_phases += phases_cost
		_persist_travel_plan()
		var destination := WorldMapRegistry.location(travel_plan.destination_id)
		if not destination.is_empty() and travel(str(destination["scene_path"])):
			# travel() owns one declared clock advance. The remaining route phases
			# are added here so a journey costs exactly phases_cost in total.
			for phase_index: int in range(1, phases_cost):
				WorldClock.advance(
					"journey:%s:%d" % [travel_plan.destination_id, phase_index + 1]
				)
		return {"event": "arrived"}
	_persist_travel_plan()
	return {
		"event": "en_route",
		"progress_step": travel_plan.progress_step,
		"total_steps": travel_plan.total_steps,
	}


func resolve_encounter_prompt(avoid: bool) -> Dictionary:
	if travel_plan == null or travel_plan.state != TravelPlan.State.AVOID_PROMPT:
		return {}
	var slot_index := _next_reached_slot_index()
	if slot_index < 0 or EncounterCatalog.is_event(
		travel_plan.encounter_schedule[slot_index]["encounter_id"]
	):
		return {}
	var refusal := journey_refusal()
	if not refusal.is_empty():
		# An ambush opened now would replace the paused fight's session.
		return {"event": "refused", "message": refusal}
	var route := _journey_route()
	# Owner item 89 (a): a slip-past that fails by EncounterDirector.AMBUSH_MARGIN or more is an
	# ambush, unless someone in the party has Ear for Trouble. Fighting without trying is not.
	var caught_unaware := false
	if avoid:
		var chance := EncounterDirector.avoidance_chance(route, GameState.party)
		var roll := _avoidance_roll(slot_index)
		if roll < chance:
			travel_plan.encounter_schedule[slot_index]["resolved"] = true
			travel_plan.state = TravelPlan.State.EN_ROUTE
			_persist_travel_plan()
			return {"event": "avoided"}
		caught_unaware = EncounterDirector.caught_unaware(roll, chance, GameState.party)
	var access: Dictionary = Battle.can_fight_here()
	if not bool(access.get("allowed", false)):
		# The loaded field cannot host combat (FR-606 shape). Keep the prompt live rather than
		# stranding the plan IN_BATTLE with no Battle state; where a journey ambush is fought
		# under same-map combat is a later F1 contract.
		return {"event": "battle_refused", "refusal": access}
	travel_plan.state = TravelPlan.State.IN_BATTLE
	# The slot remembers the ambush, so a reload into this fight's slot reads the same verdict.
	travel_plan.encounter_schedule[slot_index]["caught_unaware"] = caught_unaware
	_persist_travel_plan()
	var encounter_id := StringName(travel_plan.encounter_schedule[slot_index]["encounter_id"])
	# A journey ambush is a set-piece fought where the party stands, with no deployment: an
	# ambush gives no time to deploy (F0 D3 as read 2026-10-02; the Trial Hall keeps its slate).
	# Owner item 64 (b): an ambush never touches the field's flags (Battle._ambush).
	var opened: Dictionary = Battle.start_set_piece(
		Battle._current_field_map(), encounter_id, true, caught_unaware
	)
	if not bool(opened.get("allowed", false)):
		# No ground to seat both sides, or no living enemy: no fight exists, so the plan must
		# not stay IN_BATTLE (#649). The prompt comes back and CANCEL works, as for the
		# can_fight_here() refusal above. A battle_ended that already resolved the slot wins.
		if travel_plan != null and travel_plan.state == TravelPlan.State.IN_BATTLE:
			travel_plan.state = TravelPlan.State.AVOID_PROMPT
			_persist_travel_plan()
		return {"event": "battle_refused", "refusal": opened}
	if bool(opened.get("finished", false)):
		# Lost before the party could act. `_on_journey_battle_ended` has put the prompt back.
		return {"event": "battle_ended", "message": Battle.last_result.message}
	if not Battle.ended:
		send_event("enter_battle")
	return {"event": "battle_started", "caught_unaware": caught_unaware}


## Answers the road oddity the party has reached (#732). {} when there is none or it does not
## offer `choice_id`; otherwise the ending's text and what it gave, and the road goes on.
func resolve_oddity(choice_id: StringName) -> Dictionary:
	if travel_plan == null or travel_plan.state != TravelPlan.State.AVOID_PROMPT:
		return {}
	var slot_index := _next_reached_slot_index()
	if slot_index < 0:
		return {}
	var refusal := journey_refusal()
	if not refusal.is_empty():
		return {"event": "refused", "message": refusal}
	var slot: Dictionary = travel_plan.encounter_schedule[slot_index]
	var result := RoadOddities.choose(
		StringName(slot["encounter_id"]), choice_id, travel_plan.rng_seed + slot_index
	)
	if result.is_empty():
		return {}
	slot["resolved"] = true
	travel_plan.state = TravelPlan.State.EN_ROUTE
	_persist_travel_plan()
	result["event"] = "oddity_resolved"
	return result


## Why the party may not rest on the road right now, or empty when it may (#732).
func road_rest_refusal() -> String:
	if Battle.session_active or not journey_refusal().is_empty():
		return REST_FIGHT_REFUSAL
	if (
		travel_plan == null
		or travel_plan.state != TravelPlan.State.EN_ROUTE
		or travel_plan.progress_step <= 0
	):
		return REST_ROAD_REFUSAL
	# The map stays loaded under the journey. Only a mark of the world map is open country or a
	# town's edge; an interior, a dungeon or a set-piece hall is none.
	var field: FieldMap = Battle._current_field_map()
	var location: LocationDefinition = (
		LocationRegistry.by_scene(field.scene_path()) if field != null else null
	)
	if location == null or WorldMapRegistry.location(location.id).is_empty():
		return REST_PLACE_REFUSAL
	if RoadRest.hostile_in_sight(field):
		return REST_HOSTILE_REFUSAL
	return ""


## Rests on the road leg (#732): one ambush roll, slipped by Wayfinding like any road fight. A
## quiet rest restores HP and Breath and passes the clock. An interrupted one restores nothing and
## passes nothing: the fight opens before the hours do. Returns {event: "rested", phases, slipped},
## {event: "refused", message}, or the fight's own `resolve_encounter_prompt()` result.
func rest_on_road(option: StringName) -> Dictionary:
	var refusal := road_rest_refusal()
	if not refusal.is_empty():
		return {"event": "refused", "message": refusal}
	var phases := RoadRest.phases_for(option, WorldClock.phase())
	if phases <= 0:
		return {}
	var found_by := RoadRest.ambush_encounter(
		_journey_route(), travel_plan.rng_seed, travel_plan.rests_taken
	)
	travel_plan.rests_taken += 1
	if found_by != &"":
		travel_plan.insert_slot_here(found_by)
		travel_plan.state = TravelPlan.State.AVOID_PROMPT
		# Saved before the fight is tried: one that cannot open leaves its prompt standing.
		_persist_travel_plan()
		var interrupted := resolve_encounter_prompt(true)
		if str(interrupted.get("event", "")) != "avoided":
			return interrupted
	_persist_travel_plan()
	GameState.restore_party()
	for _phase: int in phases:
		WorldClock.advance("rest:road")
	return {"event": "rested", "phases": phases, "slipped": found_by != &""}


## #613: a companion with something to say says it once the party has rested, at an inn or on the
## road. The talk replaces the menus, as a companion's quest talk replaces the character sheet.
func open_companion_rest_talk() -> bool:
	var title := CompanionRestTalk.pending()
	if title.is_empty():
		return false
	var dialogue := load(CompanionRestTalk.DIALOGUE_PATH) as DialogueResource
	if dialogue == null:
		push_error("The rest talk could not load '%s'." % CompanionRestTalk.DIALOGUE_PATH)
		return false
	leave_menus_for_conversation()
	DialogueManager.show_dialogue_balloon(dialogue, title)
	return true


func cancel_journey() -> void:
	if travel_plan == null or travel_plan.state not in [
		TravelPlan.State.EN_ROUTE, TravelPlan.State.AVOID_PROMPT
	]:
		return
	var origin := WorldMapRegistry.location(travel_plan.origin_id)
	travel_plan.state = TravelPlan.State.CANCELLED
	_persist_travel_plan()
	if not origin.is_empty():
		travel(str(origin["scene_path"]))
	travel_plan = null
	_persist_travel_plan()


func _avoidance_succeeds(slot_index: int, chance: float) -> bool:
	return _avoidance_roll(slot_index) < chance


## Avoidance owns one independent RNG stream per schedule slot. Its seed is
## plan.rng_seed + zero-based slot index, so saving/reloading never rerolls it.
func _avoidance_roll(slot_index: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = travel_plan.rng_seed + slot_index
	return rng.randf_range(0.0, 100.0)


func _next_reached_slot_index() -> int:
	return travel_plan.next_unresolved_reached_index() if travel_plan != null else -1


func _journey_route() -> Dictionary:
	if travel_plan == null:
		return {}
	return WorldMapRegistry.route_between(travel_plan.origin_id, travel_plan.destination_id)


func _persist_travel_plan() -> void:
	GameState.travel_plan = travel_plan.to_dict() if travel_plan != null else {}


func _restore_travel_plan() -> void:
	travel_plan = (
		TravelPlan.from_dict(GameState.travel_plan)
		if not GameState.travel_plan.is_empty()
		else null
	)
	if travel_plan == null:
		return
	if travel_plan.state in [TravelPlan.State.ARRIVED, TravelPlan.State.CANCELLED]:
		# A finished journey has nothing to resume; keep the envelope clean.
		travel_plan = null
	else:
		travel_plan.reconcile()
	_persist_travel_plan()


func _on_load_requested(destination: LoadDestination) -> void:
	_restore_travel_plan()
	# Reputation.from_dict() restores standings without emitting change signals,
	# so refresh chart-owned access guards after the save payload is applied.
	_sync_reputation_guards()
	load_destination(destination)


func _on_save_loaded() -> void:
	_skip_next_breath_refill = true
	UIManager.reset_reward_reveals()


## Loading/ToActive is the only chart edge that means a gameplay scene was entered;
## Paused/Battle returning to Active must not refresh this per-scene casting pool.
func _on_loading_to_active() -> void:
	if _skip_next_breath_refill:
		_skip_next_breath_refill = false
		return
	GameState.refill_party_breath()


## Mirrors each authored reputation gate into the chart as a DERIVED BOOLEAN.
##
## The chart owns the access decision, but it must not own a copy of the data
## behind it: an expression like `rep_iron_companies >= 15.0` duplicates both the
## authored `minimum_reputation_band` on the transition .tres AND the band
## thresholds in Reputation, so either could be rebalanced without moving the
## gate. Comparing bands here — where the authored requirement is read — keeps
## exactly one source of truth for the data and one for the decision.
func _sync_reputation_guards() -> void:
	for transition: BuildingTransitionDefinition in AREA_ACCESS_TRANSITIONS:
		var granted := Reputation.band_at_least(
			transition.reputation_faction, transition.minimum_reputation_band
		)
		chart.set_expression_property(AREA_ACCESS_TRANSITIONS[transition], granted)


func _on_journey_battle_ended(result: BattleResult) -> void:
	if travel_plan == null or travel_plan.state != TravelPlan.State.IN_BATTLE:
		return
	if not result.succeeded():
		travel_plan.state = TravelPlan.State.AVOID_PROMPT
		_persist_travel_plan()
		return
	var slot_index := _next_reached_slot_index()
	if slot_index < 0:
		return
	var slot: Dictionary = travel_plan.encounter_schedule[slot_index]
	slot["resolved"] = true
	if not bool(slot.get("spoils_granted", false)):
		# Travel owns a save-stable per-slot RNG stream, so it replaces the generic
		# encounter roll on the shared result before the battle screen presents it.
		# Closing that transient panel forfeits leftovers: there is no world container
		# to revisit while the route resumes, and the exactly-once bit prevents rerolls.
		result.spoils = SpoilsTable.roll(
			StringName(slot["encounter_id"]), travel_plan.rng_seed, slot_index,
			BuildEffects.extra_loot_rolls(GameState.party)
		)
		# #606: what a fallen thief dropped is the party's own, whatever the route rolled.
		result.spoils.append_array(result.recovered_items)
		slot["spoils_granted"] = true
	travel_plan.state = TravelPlan.State.EN_ROUTE
	_persist_travel_plan()


## The single entry point for moving between gameplay scenes (e.g. a
## TravelExit) — never call SceneLoader or change_scene_to_file() directly
## from game code (see the header note above).
func travel(scene_path: String, spawn_id: StringName = &"default") -> bool:
	# Ask the authored guard before staging any destination or clock/save mutation.
	if not _travel_guard_open():
		return false
	var location := LocationRegistry.by_scene(scene_path)
	if location == null:
		if not LocationRegistry.is_gameplay_scene(scene_path):
			push_error("Refusing travel to non-gameplay scene: %s" % scene_path)
			return false
		if not _travel_to_gameplay_scene(scene_path, spawn_id):
			return false
		WorldClock.advance("travel:%s" % scene_path)
		return true
	if not location.allowed_gameplay:
		push_error("Refusing travel to non-gameplay scene: %s" % scene_path)
		return false
	var destination := LoadDestination.new(location.id, location.resolve_spawn(spawn_id))
	SaveGame.pending_spawn_id = destination.spawn_id
	SaveGame.has_pending_player_position = false
	# FR-504a §3.1: travel is a declared clock trigger. The advance lives HERE,
	# not in load_destination(), because SaveGame's load path also routes
	# through load_destination() and loading a save must not spend the day.
	if not load_destination(destination):
		return false
	WorldClock.advance("travel:%s" % scene_path)
	return true


## Asks the guard of the Loading edge the chart would take from where it stands. A region-map
## journey runs under the pause menu, so Paused has its own edge (#649), which a fight paused
## under the menu or an open editor closes. Every other state asks Active's edge, as before.
func _travel_guard_open() -> bool:
	if $StateChart/Root/Playing/Paused.active:
		return ($StateChart/Root/Playing/Paused/ToLoading as Transition).evaluate_guard()
	return ($StateChart/Root/Playing/Active/ToLoading as Transition).evaluate_guard()


func _travel_to_gameplay_scene(scene_path: String, spawn_id: StringName) -> bool:
	SaveGame.pending_spawn_id = spawn_id
	SaveGame.has_pending_player_position = false
	_target_scene = scene_path
	_target_spawn_id = spawn_id
	send_event("travel")
	return true


## Sends the one authored reputation-gated doorway through the chart. The
## transition guard owns the decision; this method only stages the destination
## and observes which guarded transition was taken.
func request_area_access(
	transition_id: StringName, scene_path: String, spawn_id: StringName
) -> bool:
	var gated := _area_access_transition(transition_id)
	if gated == null:
		push_error("Unknown reputation-gated area transition: %s" % transition_id)
		return false
	var location := LocationRegistry.by_scene(scene_path)
	if location == null or not location.allowed_gameplay:
		push_error("Refusing area access to non-gameplay scene: %s" % scene_path)
		return false
	_pending_area_scene = location.scene_path
	_pending_area_spawn = location.resolve_spawn(spawn_id)
	_area_access_result = -1
	# The guard mirrors a ledger that can change without a signal (a load, a new game), so it is
	# read again at the door: a stale grant would open a yard the prompt shows as locked.
	_sync_reputation_guards()
	send_event(&"garrison_yard_access")
	if _area_access_result == -1:
		if bool(($StateChart/Root/Playing/Active as Node).get("active")):
			# Active IS the guarded pair's source state, so the event matched and
			# was merely QUEUED (the chart was mid-transition). Emulating the
			# decision now would race the real transition. Refuse this call —
			# deliberately without advancing WorldClock — and leave the staged
			# destination in place so the queued transition still finds it.
			push_error(
				"Area access event was queued rather than processed; refusing this "
				+ "call rather than racing the chart: %s" % transition_id
			)
			return false
		if bool(($StateChart/Root/Playing as Node).get("active")):
			# A REAL gameplay state that simply is not Active: Loading, Paused,
			# Battle, Deployment, ChapterComplete. "Not Active" does NOT mean
			# "detached", and treating it that way would let an allowed request
			# rewrite _target_scene and SaveGame's pending spawn mid-load, so
			# the stored destination disagrees with the scene already loading.
			# Travel is an Active-only behaviour; refuse everywhere else.
			push_error(
				"Area access requested from a non-Active gameplay state; refusing: %s"
				% transition_id
			)
			_on_area_access_refused()
			return false
		# Not inside Playing at all: a detached gameplay scene (the interior
		# round-trip fixtures), where no chart transition can fire. travel()
		# already tolerates this, and area access must match that contract or
		# the same door behaves differently by caller. The decision still comes
		# from the AUTHORED guard resource — this asks the chart's own guard
		# rather than re-deriving the rule in GDScript, so the band logic
		# continues to live in exactly one place.
		var access_transition := (
			$StateChart/Root/Playing/Active/ToGarrisonLoading as Transition
		)
		if access_transition.evaluate_guard():
			_on_area_access_allowed()
		else:
			_on_area_access_refused()
	var accepted := _area_access_result == 1
	if accepted:
		WorldClock.advance("travel:%s" % scene_path)
	return accepted


## Looks up an authored reputation-gated transition by its .tres id.
func _area_access_transition(transition_id: StringName) -> BuildingTransitionDefinition:
	for transition: BuildingTransitionDefinition in AREA_ACCESS_TRANSITIONS:
		if transition.id == transition_id:
			return transition
	return null


func _on_area_access_allowed() -> void:
	if _pending_area_scene.is_empty():
		# A transition taken outside an in-flight request_area_access() has no
		# staged destination; applying it would blank _target_scene.
		push_error("Area access allowed with no pending destination; ignoring.")
		return
	_area_access_result = 1
	_target_scene = _pending_area_scene
	_target_spawn_id = _pending_area_spawn
	SaveGame.pending_spawn_id = _pending_area_spawn
	SaveGame.has_pending_player_position = false
	_clear_pending_area()


func _on_area_access_refused() -> void:
	_area_access_result = 0
	_clear_pending_area()


## The staged destination is consumed by whichever guarded transition is taken,
## so it is cleared there rather than by the requesting call — a queued event
## that fires after request_area_access() returns must still find it.
func _clear_pending_area() -> void:
	_pending_area_scene = ""
	_pending_area_spawn = &"default"


## Validates and purchases a discovered-hub trip as one operation. The optional
## scene path is a deterministic test seam; production callers omit it.
func fast_travel(hub_id: StringName, current_scene_path: String = "") -> Dictionary:
	if _fast_travel_in_progress:
		return {"ok": false, "error": "travel_in_progress"}
	var hub := FastTravelRegistry.by_id(hub_id)
	if hub.is_empty():
		return {"ok": false, "error": "unknown_destination"}
	if not GameState.is_fast_travel_hub_discovered(hub_id):
		return {"ok": false, "error": "undiscovered"}
	var current_path := current_scene_path
	if current_path.is_empty():
		var current := get_tree().current_scene
		current_path = current.scene_file_path if current != null else ""
	if current_path == hub["scene_path"]:
		return {"ok": false, "error": "current_destination"}
	var cost := int(hub["base_cost_gp"])
	if not GameState.can_afford(cost):
		return {"ok": false, "error": "insufficient_gp"}
	if not GameState.spend_gp(cost):
		return {"ok": false, "error": "purchase_failed"}
	_pending_fast_travel_cost = cost
	_fast_travel_in_progress = true
	if get_tree().paused:
		send_event("resume")
	if not travel(str(hub["scene_path"])):
		_refund_pending_fast_travel()
		return {"ok": false, "error": "route_rejected"}
	return {"ok": true, "cost_gp": cost, "destination": hub_id}


## Resolves a stable destination into GameFlow-owned scene state and asks the
## chart to enter its existing loading transition.
func load_destination(destination: LoadDestination) -> bool:
	if not _travel_guard_open():
		return false
	if not destination.scene_path.is_empty():
		if not LocationRegistry.is_gameplay_scene(destination.scene_path):
			push_error("Refusing load of unknown gameplay scene: %s" % destination.scene_path)
			return false
		_target_scene = destination.scene_path
		_target_spawn_id = destination.spawn_id
		send_event("travel")
		return true
	var location := LocationRegistry.by_id(destination.location_id)
	if location == null or not location.allowed_gameplay:
		push_error("Refusing load of unknown gameplay location: %s" % destination.location_id)
		return false
	_target_scene = location.scene_path
	_target_spawn_id = location.resolve_spawn(destination.spawn_id)
	send_event("travel")
	return true


## Debug builds only (owner 2026-11-02: "a demo of 5 v 5 battle with 1 of each class"; "you
## lead 5, AI runs 5"). From the title: snapshot the runtime state, open the save sandbox, seat
## the ClassDemo party, load the arena, and open the AI five as a set-piece there once the
## level is ready. Returning to the title restores the snapshot and closes the sandbox, so the
## demo never reaches the player's save or their live party.
func start_class_demo() -> bool:
	if not _open_debug_sandbox():
		return false
	if not ClassDemo.prepare():
		_end_class_demo()
		return false
	_class_demo_pending = true
	_start_debug_visit(CLASS_DEMO_SCENE, CLASS_DEMO_SPAWN)
	return true


## Debug builds only (owner 2026-11-02: a shortcut to playtest the lived-in Kesselford, which
## a new game reaches only after the trial and Marshal Coiljaw's commission). From the title:
## the class demo's sandbox and its player five, Kesselford at the wayhouse, and no fight.
## Returning to the title restores the snapshot and closes the sandbox, as for the demo.
func start_kesselford_walk() -> bool:
	if not _open_debug_sandbox():
		return false
	ClassDemo.seat_player_side()
	_start_debug_visit(KESSELFORD_WALK_SCENE, KESSELFORD_WALK_SPAWN)
	return true


## True while a debug sandbox (the class demo or the Kesselford walk) is open.
func class_demo_active() -> bool:
	return not _class_demo_snapshot.is_empty()


func _open_debug_sandbox() -> bool:
	if not OS.is_debug_build() or class_demo_active() or SaveGame.runtime_sandbox_is_armed():
		return false
	if not ($StateChart/Root/Menus/Title as StateChartState).active:
		return false
	_class_demo_snapshot = SaveGame.capture_runtime_state()
	SaveGame.begin_runtime_sandbox()
	return true


func _start_debug_visit(scene: String, spawn: StringName) -> void:
	_target_scene = scene
	_target_spawn_id = spawn
	SaveGame.pending_spawn_id = spawn
	SaveGame.has_pending_player_position = false
	send_event("new_game")


func _open_class_demo() -> void:
	var field: FieldMap = Battle._current_field_map()
	var opened := Battle.start_set_piece(field, ClassDemo.ENCOUNTER_ID)
	if not bool(opened.get("allowed", false)):
		# Stays in the sandbox at Kesselford; returning to the title ends the demo as usual.
		push_error("Class demo cannot open here: %s" % opened.get("message", ""))
		return
	# Owner 2026-11-02 (item 33): fights on a map start in place, with no deployment screens.
	send_event("enter_battle")


func _end_class_demo() -> void:
	_class_demo_pending = false
	EncounterCatalog.clear_debug_encounter(ClassDemo.ENCOUNTER_ID)
	if class_demo_active():
		SaveGame.restore_runtime_state(_class_demo_snapshot)
	_class_demo_snapshot = {}
	SaveGame.end_runtime_sandbox()


## A conversation started from a menu (FR-505, the Register's Talk). The balloon draws under
## UIManager's layer, so the menus leave first: through the chart when Pause owns them.
func leave_menus_for_conversation() -> void:
	if ($StateChart/Root/Playing/Paused as StateChartState).active:
		send_event("resume")
	else:
		UIManager.close_all()


func notify_dialogue_opened() -> void:
	_open_conversations += 1


func notify_dialogue_closed() -> void:
	_open_conversations = maxi(0, _open_conversations - 1)
	if _open_conversations == 0 and not _after_conversation.is_empty():
		var actions := _after_conversation.duplicate()
		_after_conversation.clear()
		_run_after_conversation.call_deferred(actions)
	_check_chapter_complete()


func conversation_open() -> bool:
	return _open_conversations > 0


## True once a game is running (new or loaded): the chart is in Playing (loading, on the field,
## paused or in a battle). False on the title, in character creation and the intro, and on a
## settings or load screen opened from the title.
func game_in_progress() -> bool:
	var playing := get_node_or_null("StateChart/Root/Playing") as StateChartState
	return playing != null and playing.active


## Runs `action` now, or once the open conversation closes. A conversation that asks for a
## fight ("Fight me, then.") must not open it under the balloon: the balloon pauses the tree
## and the battle HUD covers it, so its last line could never be dismissed (owner playtest
## 2026-11-02, the Trial Keeper).
func after_conversation(action: Callable) -> void:
	if conversation_open():
		_after_conversation.append(action)
	else:
		action.call()


func _run_after_conversation(actions: Array[Callable]) -> void:
	for action: Callable in actions:
		if action.is_valid():
			action.call()


func _check_chapter_complete() -> void:
	if ChapterOneProgress.awaiting_recap():
		send_event.call_deferred("chapter_complete")


# --- state handlers (policy → mechanism) --------------------------------------


func _on_title_entered() -> void:
	UIManager.close_all()
	# #712: the title is not play; a load or a new game starts the clock again.
	SaveGame.session_clock.stop()
	if class_demo_active():
		_end_class_demo()
	if is_instance_valid(_dev_room_session):
		_dev_room_session.call("finish")
		_dev_room_session.queue_free()
		_dev_room_session = null
		_restore_travel_plan()
		_target_scene = TOWN_SCENE
	MusicDirector.play_context("title")
	var cur := get_tree().current_scene
	if cur == null or cur.scene_file_path != MAIN_MENU_SCENE:
		SceneLoader.load_scene(MAIN_MENU_SCENE)


## #670: a screen stacked over the title (Load Game) must not outlive it. The next state's entry
## runs after this and opens its own screen where it has one.
func _on_title_exited() -> void:
	UIManager.close_all()


func _on_dev_room_entered() -> void:
	# The chart owns availability; retain a release guard at the dynamic-load boundary.
	if not OS.is_debug_build():
		send_event("dev_room_failed")
		return
	var bootstrap := load(DEV_ROOM_BOOTSTRAP) as Script
	if bootstrap == null:
		send_event("dev_room_failed")
		return
	_dev_room_session = bootstrap.new() as Node
	add_child(_dev_room_session)
	if not bool(_dev_room_session.call("begin", DEV_ROOM_SCENE)):
		send_event("dev_room_failed")
		return
	_restore_travel_plan()
	if not travel(DEV_ROOM_SCENE):
		send_event("dev_room_failed")


func _on_character_creation_entered() -> void:
	UIManager.open(CHARACTER_CREATION_SCREEN, false, true)


func _on_character_creation_exited() -> void:
	UIManager.close_all()


func _on_intro_narration_entered() -> void:
	_target_scene = TRIAL_SCENE
	_target_spawn_id = &"entry"
	# New Game left Dom's marker pending; the hall is where the chapter opens.
	SaveGame.pending_spawn_id = &"entry"
	UIManager.open(INTRO_NARRATION_SCREEN, false, true)


func _on_intro_narration_exited() -> void:
	UIManager.close_all()


func _on_loading_entered() -> void:
	var current := get_tree().current_scene
	if current != null and current.scene_file_path != LOADING_SCREEN:
		_loading_fallback_scene = current.scene_file_path
	_waiting_for_level = true
	if Engine.is_in_physics_frame():
		# A walk-over exit gets here from body_entered, where bodies cannot leave the tree.
		SceneLoader.load_scene.call_deferred(_target_scene)
	else:
		SceneLoader.load_scene(_target_scene)


func _on_scene_loaded() -> void:
	pass  # completion is polled in _process(); Maaack replaces current_scene on a
	# deferred turn after this signal, so a one-shot call here can run too early
	# and never get retried — poll instead of racing it.


func _process(_delta: float) -> void:
	if not _waiting_for_level:
		return
	var status := SceneLoader.get_status()
	if status in [
		ResourceLoader.THREAD_LOAD_INVALID_RESOURCE,
		ResourceLoader.THREAD_LOAD_FAILED,
	]:
		_handle_scene_load_failure()
		return
	var current := get_tree().current_scene
	if current != null and current.scene_file_path == _target_scene:
		_complete_scene_load()


func _complete_scene_load() -> void:
	if not _waiting_for_level:
		return
	_waiting_for_level = false
	_loading_fallback_scene = ""
	var current := get_tree().current_scene
	# SR7: the field the beaten party left is gone, and with it the foes the wake was refusing.
	_pending_defeat_wake = &""
	if _recovering_from_failure:
		# We're only back at the fallback scene after a failed load, not a
		# genuine arrival — skip apply_pending_location/hub discovery and just
		# surface the failure for the next screen that can report it.
		_recovering_from_failure = false
		_wake_notice_hub = &""
		send_event("level_ready")
		MusicDirector.play_context("field")
		if not last_travel_error.is_empty():
			UIManager.open(UIManager.REGION_MAP)
		return
	SaveGame.apply_pending_location(current)
	if not (_class_demo_pending and _target_scene == CLASS_DEMO_SCENE):
		# The class demo is the only fight on its field: a slot spawn would join it.
		SaveGame.populate_spawn_slots(current)
	var hub := FastTravelRegistry.by_scene(_target_scene)
	if not hub.is_empty():
		GameState.discover_fast_travel_hub(StringName(hub["id"]))
	var arrived_location: LocationDefinition = LocationRegistry.by_scene(_target_scene)
	if arrived_location != null and not WorldMapRegistry.location(arrived_location.id).is_empty():
		GameState.discover_world_location(arrived_location.id)
	_pending_fast_travel_cost = 0
	_fast_travel_in_progress = false
	last_travel_error = ""
	# Read before the edge below consumes it.
	var arrived_by_load := _skip_next_breath_refill
	send_event("level_ready")
	MusicDirector.play_context("field")
	watch_field_hostiles()
	if _class_demo_pending:
		_class_demo_pending = false
		if _target_scene == CLASS_DEMO_SCENE:
			_open_class_demo.call_deferred()
	_announce_wake()
	if _wake_checkpoint_pending:
		_wake_checkpoint_pending = false
		SaveGame.request_checkpoint(SaveGame.Checkpoint.ENCOUNTER_RESOLUTION, WAKE_CHECKPOINT_DETAIL)
	# FR-905: every map arrival saves, except a load, which would only rewrite what it read.
	if not arrived_by_load and not SaveGame.has_pending_autosave():
		SaveGame.request_checkpoint(
			SaveGame.Checkpoint.LOCATION_ARRIVAL, _target_scene.get_file().get_basename()
		)
	SaveGame.flush_pending_autosave.call_deferred()
	_check_chapter_complete()


## F1 (#281): the first accepted alert on a field opens the ambient session. Battle only
## listens to a field once a session is live (it admits reinforcements itself), so before
## that point the flow is what turns "a hostile noticed the party" into the chart entering
## Battle, which mounts the field HUD. Idempotent: a field can be arrived at more
## than once and the connection must not stack.
func watch_field_hostiles() -> void:
	var field: FieldMap = Battle._current_field_map()
	if field == null:
		return
	if not field.hostile_alerted.is_connected(_on_field_hostile_alerted):
		field.hostile_alerted.connect(_on_field_hostile_alerted)


func _on_field_hostile_alerted(hostile: Hostile) -> void:
	if Battle.session_active:
		return  # Battle is connected to the same signal and admits into the live session.
	if _pending_defeat_wake != &"":
		# SR7: the beaten party is leaving for a hub. A foe still standing beside it must not
		# open a second fight while the outcome is on screen.
		hostile.refuse_alert()
		return
	if _outcome_on_screen():
		# A win can unlock the next group around the party. `enter_battle` has no transition
		# from Battle, so a session opened now would lose its HUD at CONTINUE.
		_held_alerts.append(hostile)
		return
	var field: FieldMap = Battle._current_field_map()
	var opened: Dictionary = Battle.start_session(field, hostile)
	if not bool(opened.get("allowed", false)):
		return
	send_event("enter_battle")


## The chart still holds a fight (or the pause menu over one) that has no live session.
func _outcome_on_screen() -> bool:
	return _battle_paused or ($StateChart/Root/Playing/Battle as StateChartState).active


## Called once the outcome is dismissed: the first held alert opens the next fight and the rest
## join it, as simultaneous alerts do. Anywhere but the field, they stand down.
func _release_held_alerts() -> void:
	var held := _held_alerts.duplicate()
	_held_alerts.clear()
	var on_field: bool = ($StateChart/Root/Playing/Active as StateChartState).active
	for entry: Variant in held:
		if not is_instance_valid(entry):
			continue
		var hostile := entry as Hostile
		if hostile.state != Hostile.State.ALERTED:
			continue
		if Battle.session_active:
			Battle.admit(hostile)
		elif on_field:
			_on_field_hostile_alerted(hostile)
		else:
			hostile.refuse_alert()


func _handle_scene_load_failure() -> void:
	push_error("Failed to load gameplay scene: %s" % _target_scene)
	_refund_pending_fast_travel()
	last_travel_error = "scene_load_failed"
	if not _loading_fallback_scene.is_empty() and _loading_fallback_scene != _target_scene:
		_target_scene = _loading_fallback_scene
		_recovering_from_failure = true
		SceneLoader.load_scene(_target_scene)
		return
	# No known-good scene to fall back to (e.g. the very first boot load) —
	# nothing plausible to recover into; leave in Loading rather than fake a
	# successful transition to nothing.
	_waiting_for_level = false


func _refund_pending_fast_travel() -> void:
	_fast_travel_in_progress = false
	if _pending_fast_travel_cost <= 0:
		return
	GameState.earn_gp(_pending_fast_travel_cost)
	_pending_fast_travel_cost = 0


func _on_paused_entered() -> void:
	get_tree().paused = true
	# #712: the pause menu is the clock's "paused"; dialogue and screens that pause the
	# tree are still play.
	SaveGame.session_clock.set_pause_menu_open(true)
	if not bool(chart.get_expression_property(&"editor_open", false)):
		UIManager.open(PAUSE_MENU, false, true)


func _on_paused_exited() -> void:
	UIManager.close_all()
	SaveGame.session_clock.set_pause_menu_open(false)
	get_tree().paused = _editor_owns_pause


func _on_deployment_entered(step: int) -> void:
	get_tree().paused = true
	var screen := UIManager.open(DEPLOYMENT_SCREEN, false, true) as DeploymentScreen
	if screen != null:
		screen.configure_step(step)
		# Battle.start() has already run by the time the chart enters deployment (the
		# set-piece starts the battle, then sends "enter_set_piece"), so the PLACE
		# step hands the screen the LIVE battlefield model — place_unit() writes real
		# spawn positions instead of refusing on deployment_context (#202).
		if step == DeploymentScreen.Step.PLACE and Battle.controller != null:
			screen.configure_placement(Battle.controller.battlefield, Battle.current_ally())


func _on_deployment_exited() -> void:
	UIManager.close_all()
	get_tree().paused = false


func _on_battle_entered() -> void:
	var resuming := _battle_paused
	_battle_paused = false
	var field: FieldMap = Battle._current_field_map()
	if field != null:
		field.set_combat_mode(true)
	if not resuming:
		MusicDirector.push_context("battle")
	# One bar, both modes: the field HUD stays up and grows its combat parts. No full-screen
	# HUD layer opens over a live field; the shell is only for fights without one.
	var hud: FieldHUD = field.field_hud() if field != null else null
	if hud != null:
		hud.enter_combat(field)
		return
	UIManager.open(BATTLE_HUD, false, true)


func _on_battle_exited() -> void:
	UIManager.close_all()
	if _battle_paused:
		# Leaving for the pause menu, not ending the fight: the field stays in combat mode and
		# no end-of-battle work (music pop, autosave flush) runs.
		return
	var field: FieldMap = Battle._current_field_map()
	if field != null:
		var hud: FieldHUD = field.field_hud()
		if hud != null:
			hud.exit_combat()
		field.set_combat_mode(false)
	MusicDirector.pop_context()
	if _pending_defeat_wake != &"":
		# SR7: the session's checkpoint stays staged and flushes on `level_ready` at the hub,
		# so a reload never puts the beaten party back on the field it lost.
		# The latch stays set until the hub loads, so the field's standing foes stay refused.
		for entry: Variant in _held_alerts:
			if is_instance_valid(entry):
				(entry as Hostile).refuse_alert()
		_held_alerts.clear()
		_wake_at_hub.call_deferred(_pending_defeat_wake)
		return
	SaveGame.flush_pending_autosave.call_deferred()
	if not _held_alerts.is_empty():
		# After the flush above, so the won fight is saved before the next one blocks saving.
		_release_held_alerts.call_deferred()


## Latched only while the chart is in Battle: the wake runs when that state exits, so a
## result from a fight the chart never entered (a tool or a test driving Battle directly)
## must not send the next, unrelated battle exit to a hub.
func _on_defeat_wake_battle_ended(result: BattleResult) -> void:
	if result == null or result.state != BattleResult.State.DEFEAT or result.wake_hub_id == &"":
		return
	if not ($StateChart/Root/Playing/Battle as StateChartState).active:
		return
	_pending_defeat_wake = result.wake_hub_id
	_wake_notice_coin = result.coin_lost


## SR7 (owner, 2026-11-08): the party comes to at the nearest discovered hub. The trip is free:
## it is the consequence, not a purchase, so it goes through `travel()`, not `fast_travel()`.
func _wake_at_hub(hub_id: StringName) -> bool:
	var destination := wake_destination(hub_id)
	if destination.is_empty():
		_pending_defeat_wake = &""
		SaveGame.request_checkpoint(SaveGame.Checkpoint.ENCOUNTER_RESOLUTION, WAKE_CHECKPOINT_DETAIL)
		return false
	if get_tree().paused:
		send_event("resume")
	if not travel(str(destination["scene_path"]), StringName(destination["spawn"])):
		_pending_defeat_wake = &""
		SaveGame.request_checkpoint(SaveGame.Checkpoint.ENCOUNTER_RESOLUTION, WAKE_CHECKPOINT_DETAIL)
		return false
	_wake_checkpoint_pending = true
	_wake_notice_hub = hub_id
	return true


## Shows the wake line on the arrived scene's own notices, once per wake.
func _announce_wake() -> void:
	var hub_id := _wake_notice_hub
	_wake_notice_hub = &""
	if hub_id == &"":
		return
	var field: FieldMap = Battle._current_field_map()
	var hud: FieldHUD = field.field_hud() if field != null else null
	if hud == null:
		return
	var notices := hud.get_node("ConsequenceNotices") as ConsequenceNotices
	notices.announce_wake(wake_place_name(hub_id), _wake_notice_coin)


## A wake destination as the wake line names it: the hub's display name, or the Trial Hall.
static func wake_place_name(hub_id: StringName) -> String:
	if hub_id == BattleResult.TRIAL_HALL_WAKE:
		return "the Lower Trial Hall"
	return str(FastTravelRegistry.by_id(hub_id).get("display_name", ""))


## Where a defeat wake travels: `{scene_path, spawn}` for a discovered hub's scene, or the Lower
## Trial Hall's entry for `BattleResult.TRIAL_HALL_WAKE` (owner item 67 (a)); {} for an id
## that names neither.
static func wake_destination(hub_id: StringName) -> Dictionary:
	if hub_id == BattleResult.TRIAL_HALL_WAKE:
		return {"scene_path": TRIAL_SCENE, "spawn": &"entry"}
	var hub := FastTravelRegistry.by_id(hub_id)
	if hub.is_empty():
		return {}
	return {"scene_path": str(hub["scene_path"]), "spawn": &"default"}


func _on_chapter_complete_entered() -> void:
	get_tree().paused = true
	MusicDirector.push_context("chapter_complete")
	UIManager.open(CHAPTER_COMPLETE_SCREEN, false, true)


func _on_chapter_complete_exited() -> void:
	UIManager.close_all()
	get_tree().paused = false
	MusicDirector.pop_context()
