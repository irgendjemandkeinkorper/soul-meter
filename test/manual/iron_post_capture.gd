extends GdUnitTestSuite
## Rendered evidence for the Iron Post frame (#730) at 1920 x 1080 and 1366 x 768: the field
## HUD bar, a dialogue with a check and a locked reply, and the combat bar early in a fight,
## aiming, and scrolled back through the log.
## Run explicitly under Xvfb (SOUL_METER_HEADLESS=0). Frames land in user://qa/iron-post/.

const OUT_DIR := "user://qa/iron-post"
const SIZES: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1366, 768)]

## A fixture, not game text: Hesk Waterward's real portrait over one reply of each kind.
const DIALOGUE := """~ start
Hesk Waterward: The bell has rung for the drowned since before the causeway stood. Ask what you came to ask, and mind the rope.
- "Who rang it last night?"
	=> END
- "You are holding something back." [#tag=UNDERTONE]
	do SkillCheck.resolve("undertone")
	=> END
- "Teach me the Seeders' rite." [#tag=SSAE-SEEDERS] [if Reputation.standing("ssae-seeders") >= 15.0 /]
	=> END
- "Goodbye."
	=> END
"""

var _saved_state: Dictionary
var _saved_reputation: Dictionary


func before_test() -> void:
	_saved_state = GameState.to_dict().duplicate(true)
	_saved_reputation = Reputation.to_dict()
	get_tree().root.size = SIZES[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))


func after_test() -> void:
	if Battle.session_active:
		Battle._end_session(null)
	Battle.controller = null
	Battle.ended = true
	get_tree().paused = false
	UIManager.close_all()
	GameState.from_dict(_saved_state)
	Reputation.from_dict(_saved_reputation)


func test_field_and_dialogue() -> void:
	var members: Array[PartyMember] = [GameState.protagonist()]
	for member: PartyMember in GameState.recruitable_candidates():
		if member.id in ["serai-lun", "old-grumbrand"]:
			members.append(member)
	GameState.set_party(members)
	Reputation.from_dict({})
	var runner := scene_runner("res://world/kesselford.tscn")
	var town := runner.scene() as Node2D
	await runner.simulate_frames(40)
	_aim_camera(town.find_child("Player", true, false) as Node2D)
	_hide_others(town)
	await _shoot(runner, "field-hud")

	var balloon: Node = load("res://ui/dialogue/dialogue_balloon.tscn").instantiate()
	town.add_child(balloon)
	balloon.call("start", DialogueManager.create_resource_from_text(DIALOGUE), "start")
	await runner.simulate_frames(35)
	_hide_others(town)
	assert_int(balloon.find_children("*", "SMDialogueChoice", true, false).size()).is_equal(4)
	await _shoot(runner, "dialogue")
	balloon.free()

	# The longest real menu: Iris Illepah's hub, costs and a locked rite included.
	balloon = load("res://ui/dialogue/dialogue_balloon.tscn").instantiate()
	town.add_child(balloon)
	balloon.call("start", load("res://dialogue/iris_illepah.dialogue"), "hub")
	await runner.simulate_frames(35)
	_hide_others(town)
	var frame := (balloon.get("_frame") as Control).get_global_rect()
	assert_bool(Rect2(0, 0, 1920, 1080).encloses(frame)).is_true()
	await _shoot(runner, "dialogue-long-menu")
	balloon.free()


func test_combat() -> void:
	GameState.flags.clear()
	if GameState.party.is_empty():
		GameState._seed_demo_data()
	var members: Array[PartyMember] = [GameState.protagonist()]
	for member: PartyMember in GameState.recruitable_candidates():
		if member.id in ["serai-lun", "old-grumbrand"]:
			members.append(member)
	GameState.set_party(members)
	var runner := scene_runner(GameFlow.TRIAL_SCENE)
	var root := runner.scene() as Node2D
	await runner.simulate_frames(3)
	var field := root.find_child("FieldMap", true, false) as FieldMap
	_aim_camera(field.player())
	root.call("request_warden_encounter")
	await runner.simulate_frames(2)
	UIManager.close_all()
	GameFlow._on_battle_entered()
	_hide_others(root)
	var interface := field.field_hud().battle_interface
	var bar := field.field_hud().combat_bar
	await _until_players_turn(runner, interface)
	# A long fight: everyone can take the punishment, and the party strikes whenever it can.
	for actor: BattleActor in Battle.allies + Battle.enemies:
		actor.max_hp *= 6
		actor.hp = actor.max_hp
	var foe := Battle.current_target()
	for _turn: int in 12:
		if Battle.ended:
			break
		Battle.controller.submit_approach(&"strike", foe)
		await _until_players_turn(runner, interface)
		if Battle.controller.state == CombatController.State.ALLY_TURN:
			Battle.controller.end_turn()
		await _until_players_turn(runner, interface)
	_wound(Battle.controller.active_actor())
	var wounded := CombatEvent.new()
	wounded.data = {"snapshot": Battle.controller.snapshot()}
	interface.consume_event(wounded)
	await _until_players_turn(runner, interface)
	assert_bool(Battle.ended).is_false()
	await _shoot(runner, "combat")
	print("LOG\n  ", "\n  ".join(bar.log_lines()))

	foe = Battle.current_target()
	var cell: Vector2i = Battle.controller.battlefield.cell_of(foe)
	interface.select_pointer_action(&"strike")
	interface.stage.select_tile(cell)
	interface._on_tile_hovered({"x": cell.x, "y": cell.y})
	await _shoot(runner, "combat-aiming")
	interface._on_pointer_cleared()
	bar.log_scroll.scroll_vertical = 0
	await _shoot(runner, "combat-log-scrolled-back")


## Two injuries, built from the strike's own profiles.
func _wound(actor: BattleActor) -> void:
	var strike := Battle.controller.action_by_id(&"strike")
	for severity: String in ["minor", "serious"]:
		var location := "arm" if severity == "minor" else "leg"
		var profile: Dictionary = strike.aim_profiles[location]["injury"]
		var injury: Dictionary = (profile["serious"] as Dictionary).duplicate(true)
		injury["severity"] = severity
		injury["location_id"] = location
		CombatInjury.apply(actor, injury, "iron-post-" + location, 1)


func _until_players_turn(runner: GdUnitSceneRunner, interface: BattleInterface) -> void:
	await runner.simulate_frames(40, 16)
	for _step: int in 40:
		while interface.stage.is_presenting_beats():
			await runner.simulate_frames(1, 16)
		if Battle.ended or Battle.controller.state == CombatController.State.ALLY_TURN:
			return
		await runner.simulate_frames(20, 16)


func _shoot(runner: GdUnitSceneRunner, shot: String) -> void:
	for window: Vector2i in SIZES:
		get_tree().root.size = window
		await runner.simulate_frames(6, 16)
		RenderingServer.force_draw()
		await RenderingServer.frame_post_draw
		var image := get_tree().root.get_texture().get_image()
		var path := "%s/%s-%d.png" % [OUT_DIR, shot, window.x]
		# Aspect "keep" rounds 1366 down to 1365.
		assert_int(absi(image.get_width() - window.x)).is_less_equal(1)
		assert_int(image.save_png(path)).is_equal(OK)
		print("SHOT ", ProjectSettings.globalize_path(path))
	get_tree().root.size = SIZES[0]
	await runner.simulate_frames(4, 16)


func _aim_camera(player: Node2D) -> void:
	var camera := player.get_node_or_null("Camera2D") as Camera2D
	if camera != null:
		camera.enabled = true
		camera.make_current()
		camera.reset_smoothing()


## The harness boots into the main menu, and production frees that on travel.
func _hide_others(scene: Node) -> void:
	for child: Node in get_tree().root.get_children():
		if child is CanvasItem and child != scene and not child.is_ancestor_of(scene):
			(child as CanvasItem).hide()
	var reveal := UIManager.get_node_or_null("RewardReveal") as CanvasItem
	if reveal != null:
		reveal.hide()
