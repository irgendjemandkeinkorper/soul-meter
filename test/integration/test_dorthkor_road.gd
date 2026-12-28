extends GdUnitTestSuite

const SCENE_PATH := "res://world/dorthkor_road.tscn"
const SIMULATED_FRAME_CAP := 360
const MOTION_FRAME_CAP := 240
const WALKABLE_BOUNDS := Rect2(40.0, 40.0, 1720.0, 820.0)
const ENCOUNTER_CLEARANCE := 80.0

var _game_state_before: Dictionary


## The road's mobs are same-map Hostiles (#281): one whose group is already flagged beaten
## retires itself in `_ready`, so a suite that cleared the vanguard or the muster earlier in
## the run must not take them away from this contract.
func before_test() -> void:
	_game_state_before = GameState.to_dict().duplicate(true)
	GameState.set_flag("defeated_breach_hound", false)
	GameState.set_flag("defeated_mustered_dead", false)


func after_test() -> void:
	GameState.from_dict(_game_state_before)


func test_wave_aa_dorthkor_road_dressing_contract() -> void:
	var runner := scene_runner(SCENE_PATH)
	await runner.simulate_frames(2)

	var road := runner.scene() as Node2D
	assert_object(road).is_not_null()
	if road == null:
		return
	assert_bool(road.y_sort_enabled) \
		.override_failure_message("DorthkorRoad root must y-sort actors with props.") \
		.is_true()

	var dressing := road.get_node_or_null("DorthkorRoadDressing")
	assert_object(dressing).is_not_null()
	var solid_props: Node = null
	if dressing != null:
		assert_int(dressing.get_child_count()) \
			.override_failure_message("DorthkorRoadDressing must contain exactly three layers.") \
			.is_equal(3)
		for layer_name: String in ["GroundDetails", "SoftDetails", "SolidProps"]:
			var layer := dressing.get_node_or_null(layer_name)
			assert_object(layer) \
				.override_failure_message(
					"DorthkorRoadDressing must keep the %s layer." % layer_name
				) \
				.is_not_null()
			if layer != null:
				assert_int(layer.get_child_count()).is_greater_equal(1)
		solid_props = dressing.get_node_or_null("SolidProps")
		var ground_details := dressing.get_node_or_null("GroundDetails") as Node2D
		var soft_details := dressing.get_node_or_null("SoftDetails") as Node2D
		var solid_layer := solid_props as Node2D
		if ground_details != null:
			assert_int(ground_details.z_index).is_equal(-2)
			assert_bool(ground_details.y_sort_enabled).is_false()
		if soft_details != null:
			assert_bool(soft_details.y_sort_enabled).is_true()
		if solid_layer != null:
			assert_bool(solid_layer.y_sort_enabled).is_true()

	var bodies_with_shapes := 0
	if solid_props != null:
		for prop: Node in solid_props.get_children():
			if prop is not StaticBody2D:
				continue
			var collision := prop.get_node_or_null("CollisionShape2D") as CollisionShape2D
			if collision != null and not collision.disabled and collision.shape != null:
				bodies_with_shapes += 1
	assert_int(bodies_with_shapes) \
		.override_failure_message(
			"Dorthkor Road must contain at least four enabled solid props with collision shapes."
		) \
		.is_greater_equal(4)

	var breathing: Array[Node] = []
	if dressing != null:
		_collect_breathing(dressing, breathing)
	assert_int(breathing.size()) \
		.override_failure_message("At least two memorial props must run WOUND_BREATH.") \
		.is_greater_equal(2)
	var breathing_sprite := breathing[0] as Sprite2D if not breathing.is_empty() else null
	var base_modulate := breathing_sprite.modulate if breathing_sprite != null else Color.WHITE

	var travelers: Array[Node2D] = []
	_collect_travelers(road, travelers)
	assert_int(travelers.size()) \
		.override_failure_message("Dorthkor Road must contain exactly two ambient travelers.") \
		.is_equal(2)
	var encounter_actors: Array[Node2D] = []
	for actor_name: String in ["BreachHound", "MusteredDead"]:
		var actor := road.get_node_or_null(actor_name) as Node2D
		assert_object(actor) \
			.override_failure_message("Dorthkor Road must preserve %s." % actor_name) \
			.is_not_null()
		if actor != null:
			encounter_actors.append(actor)
	var observations: Array[Dictionary] = []
	for traveler: Node2D in travelers:
		var has_bounds_method := traveler.has_method("authored_world_bounds")
		assert_bool(has_bounds_method) \
			.override_failure_message("%s must expose authored waypoint bounds." % traveler.name) \
			.is_true()
		var bounds := Rect2()
		if has_bounds_method:
			bounds = (traveler.call("authored_world_bounds") as Rect2).grow(1.0)
			assert_bool(WALKABLE_BOUNDS.encloses(bounds)) \
				.override_failure_message(
					"%s route must stay inside the road-wall corridor." % traveler.name
				) \
				.is_true()
			for actor: Node2D in encounter_actors:
				assert_bool(bounds.grow(ENCOUNTER_CLEARANCE).has_point(actor.position)) \
					.override_failure_message(
						"%s route must stay clear of %s." % [traveler.name, actor.name]
					) \
					.is_false()
		observations.append({
			"traveler": traveler,
			"start": traveler.position,
			"bounds": bounds,
			"remained_in_bounds": has_bounds_method and bounds.has_point(traveler.position),
		})

	var any_traveler_moved := false
	var prop_animated := false
	# Travelers advance in _physics_process; awaiting physics ticks (fixed 1/60
	# game-time each) keeps the 360-tick budget machine-speed-independent, where
	# process frames can span almost no game time on a fast headless run.
	for frame_index: int in range(SIMULATED_FRAME_CAP):
		await runner.scene().get_tree().physics_frame
		if frame_index < MOTION_FRAME_CAP and breathing_sprite != null \
				and breathing_sprite.modulate != base_modulate:
			prop_animated = true
		for observation: Dictionary in observations:
			var traveler := observation["traveler"] as Node2D
			if not is_instance_valid(traveler):
				observation["remained_in_bounds"] = false
				continue
			var bounds: Rect2 = observation["bounds"]
			observation["remained_in_bounds"] = (
				bool(observation["remained_in_bounds"])
				and bounds.has_point(traveler.position)
			)
			if traveler.position.distance_to(observation["start"]) > 2.0:
				any_traveler_moved = true
				observation["moved"] = true

	assert_bool(prop_animated) \
		.override_failure_message("WOUND_BREATH did not change modulate within 240 frames.") \
		.is_true()
	assert_bool(any_traveler_moved) \
		.override_failure_message("Neither Dorthkor traveler moved within 360 frames.") \
		.is_true()
	for observation: Dictionary in observations:
		var traveler := observation["traveler"] as Node2D
		var traveler_name := String(traveler.name) if is_instance_valid(traveler) else "freed traveler"
		assert_bool(bool(observation["remained_in_bounds"])) \
			.override_failure_message(
				"%s left its authored waypoint bounds within 360 frames." % traveler_name
			) \
			.is_true()
		# Gate Wave AA finding: movement must be paired PER traveler — a single
		# global flag lets one stationary traveler ride a moving one's green.
		assert_bool(bool(observation.get("moved", false))) \
			.override_failure_message(
				"%s never moved within 360 frames (containment alone is a false green)."
				% traveler_name
			) \
			.is_true()


func _collect_breathing(node: Node, found: Array[Node]) -> void:
	var script := node.get_script() as GDScript
	if node is Sprite2D and script != null \
			and script.resource_path.ends_with("ambient_prop_motion.gd") \
			and int(node.get("motion_kind")) == AmbientPropMotion.MotionKind.WOUND_BREATH:
		found.append(node)
	for child: Node in node.get_children():
		_collect_breathing(child, found)


func _collect_travelers(node: Node, found: Array[Node2D]) -> void:
	if node is Node2D and node.is_in_group(&"ambient_villager"):
		found.append(node as Node2D)
	for child: Node in node.get_children():
		_collect_travelers(child, found)


const VANGUARD: Array[String] = ["BreachHound", "PackHoundNorth", "PackHoundSouth", "RiftScavenger"]


func _vanguard(road: Node) -> Array[Hostile]:
	var found: Array[Hostile] = []
	for actor_name: String in VANGUARD:
		found.append(road.get_node_or_null(actor_name) as Hostile)
	return found


## Owner 2026-12-22 (#609): scout, pack, thief. Each wave stands inside the last one's earshot and
## outside every earlier one's, and only the scout can be woken by walking up to it.
func test_the_vanguard_stands_as_scout_pack_and_thief() -> void:
	var runner := scene_runner(SCENE_PATH)
	await runner.simulate_frames(3)
	var foes := _vanguard(runner.scene())
	for foe: Hostile in foes:
		assert_object(foe).is_not_null()
		if foe == null:
			return
		assert_str(String(foe.group_id)).is_equal("dorthkor-vanguard")
	var scout := foes[0]
	var thief := foes[3]
	for hound: Hostile in [foes[1], foes[2]]:
		assert_float(scout.global_position.distance_to(hound.global_position)).is_less(scout.chain_radius)
		assert_float(hound.global_position.distance_to(thief.global_position)).is_less(hound.chain_radius)
	assert_float(scout.global_position.distance_to(thief.global_position)).is_greater(scout.chain_radius)
	var contact := scout.global_position.x - scout.alert_radius
	for later: Hostile in [foes[1], foes[2], thief]:
		assert_float(later.global_position.x - later.alert_radius).is_greater(contact + 100.0)
	# The scout runs to the party before the first measure asks who heard. The party stands at
	# most its alert radius away, so this is the farthest its fight can drift from the pack.
	for hound: Hostile in [foes[1], foes[2]]:
		var drifted := scout.global_position.distance_to(hound.global_position) + scout.alert_radius - 45.0
		assert_float(drifted).override_failure_message("%s stops hearing a scout that charges" % hound.name) \
			.is_less(scout.chain_radius)


## The party sees every wave react, by shape and not only colour, before anyone is alerted.
func test_the_whole_vanguard_warns_before_contact_and_settles_when_the_party_backs_off() -> void:
	var runner := scene_runner(SCENE_PATH)
	await runner.simulate_frames(3)
	var road := runner.scene()
	var foes := _vanguard(road)
	var player := road.get_node("Player") as Node2D
	var field := road.find_child("FieldMap", true, false) as FieldMap
	var telegraph := field.alert_telegraph()
	telegraph.refresh()
	for foe: Hostile in foes:
		assert_bool(foe.is_wary()).is_false()
	assert_int(telegraph.earshot().size()).is_equal(0)

	player.global_position = foes[0].global_position - Vector2(foes[0].alert_radius + 60.0, 0)
	telegraph.refresh()
	for foe: Hostile in foes:
		assert_int(foe.state).is_equal(Hostile.State.IDLE)
		assert_bool(foe.is_wary()).override_failure_message("%s gives no warning" % foe.name).is_true()
		assert_bool((foe.get_node("AlertMark") as Node2D).visible).is_true()
		assert_bool((foe.get_node("Sprite2D") as Sprite2D).flip_h) \
			.override_failure_message("%s does not turn to the party" % foe.name).is_true()
	assert_int(telegraph.earshot().size()).override_failure_message("one line around all who will hear") \
		.is_equal(1)
	for foe: Hostile in foes:
		assert_bool(Geometry2D.is_point_in_polygon(foe.global_position, telegraph.earshot()[0])).is_true()
	var muster := road.get_node("MusteredDead") as Hostile
	assert_bool(muster.is_wary()).override_failure_message("a locked group is not in this fight").is_false()

	player.global_position = Vector2(180, 450)
	telegraph.refresh()
	for foe: Hostile in foes:
		assert_bool(foe.is_wary()).is_false()
		assert_bool((foe.get_node("AlertMark") as Node2D).visible).is_false()


## The proof itself: one session opens on the scout, then the pack, then the thief stream into it.
func test_the_vanguard_streams_into_one_fight_wave_by_wave() -> void:
	var runner := scene_runner(SCENE_PATH)
	await runner.simulate_frames(3)
	var road := runner.scene()
	var foes := _vanguard(road)
	var player := road.get_node("Player") as Node2D
	player.global_position = foes[0].global_position - Vector2(foes[0].alert_radius - 20.0, 0)
	await runner.simulate_frames(2)
	var field := road.find_child("FieldMap", true, false) as FieldMap
	if not Battle.session_active:
		assert_bool(Battle.start_session(field, foes[0]).get("allowed", false)).is_true()
	var session := Battle.controller
	assert_array(Battle.enemies.map(func(actor: BattleActor) -> String: return String(actor.combat_id))) \
		.is_equal([String(foes[0].combat_id)])
	for actor: BattleActor in Battle.allies + Battle.enemies:
		actor.max_hp = 9999
		actor.hp = 9999

	var board := Battle.controller.battlefield as GridBattlefieldModel
	for foe: Hostile in foes:
		assert_bool(board._grid.is_point_solid(foe.sync_cell())) \
			.override_failure_message("%s stands where no fighter can be seated" % foe.name).is_false()

	var measures := [0]
	var count := func(event: CombatEvent) -> void:
		if event.type == &"measure_started":
			measures[0] += 1
	Battle.combat_event.connect(count)
	var joined := {}
	Battle.hostile_admitted.connect(func(admission: SessionAdmission) -> void:
		joined[admission.combat_id] = measures[0])
	var guard := 0
	while guard < 120 and joined.size() < 3 and not Battle.ended:
		guard += 1
		if Battle.controller.state == CombatController.State.ALLY_TURN \
				and bool(Battle.controller.submit_action(&"guard").get("allowed", false)):
			continue
		Battle.controller.end_turn()
	Battle.combat_event.disconnect(count)
	print("VANGUARD_WAVES ", joined, " measures=", measures[0])
	assert_int(joined.size()).override_failure_message("joined: %s after %d measures" % [joined, measures[0]]) \
		.is_equal(3)
	assert_object(Battle.controller).is_same(session)
	if joined.size() == 3:
		var pack := maxi(int(joined[foes[1].combat_id]), int(joined[foes[2].combat_id]))
		assert_int(int(joined[foes[3].combat_id])).override_failure_message("the thief comes last: %s" % joined) \
			.is_greater(pack)
	if Battle.session_active:
		Battle._end_session(null)
	Battle.controller = null
	Battle.ended = true


func _muster_road(runner: GdUnitSceneRunner, distance: float) -> Array:
	var road := runner.scene()
	var muster := road.get_node("MusteredDead") as Hostile
	var player := road.get_node("Player") as Node2D
	player.global_position = muster.global_position - Vector2(distance, 0)
	return [muster, player]


func _close_battle() -> void:
	if Battle.session_active:
		Battle._end_session(null)
	Battle.controller = null
	Battle.ended = true


## Owner item 103, 2026-12-28: the pack falls beside the Bloodbellow. It holds back until the
## party walks toward it, so there is time to heal, save and spend the level.
func test_the_bloodbellow_waits_after_the_pack_falls_until_the_party_walks_toward_it() -> void:
	var runner := scene_runner(SCENE_PATH)
	await runner.simulate_frames(3)
	var placed := _muster_road(runner, 220.0)
	var muster: Hostile = placed[0]
	var player: Node2D = placed[1]
	await runner.simulate_frames(5)
	GameState.set_flag("defeated_breach_hound", true)
	await runner.simulate_frames(20)
	assert_bool(muster.is_unlocked()).is_true()
	assert_int(muster.state).override_failure_message("it attacks the moment the pack is beaten") \
		.is_equal(Hostile.State.IDLE)
	assert_bool(Battle.session_active).is_false()

	player.global_position.x -= 60.0
	await runner.simulate_frames(5)
	assert_int(muster.state).override_failure_message("it attacks a party that backs away") \
		.is_equal(Hostile.State.IDLE)

	for step: int in 40:
		if muster.state != Hostile.State.IDLE:
			break
		player.global_position.x += 5.0
		await runner.simulate_frames(2)
	assert_int(muster.state).override_failure_message("it never answers a party that walks up to it") \
		.is_not_equal(Hostile.State.IDLE)
	_close_battle()


## The same pause holds for a save made beside it: the flag is already set when the map loads.
func test_the_bloodbellow_does_not_attack_a_party_that_loads_beside_it() -> void:
	GameState.set_flag("defeated_breach_hound", true)
	var runner := scene_runner(SCENE_PATH)
	var muster: Hostile = _muster_road(runner, 200.0)[0]
	await runner.simulate_frames(20)
	assert_int(muster.state).is_equal(Hostile.State.IDLE)
	assert_bool(Battle.session_active).is_false()
	_close_battle()


## It never joins a fight that is already running: a cry or a chain alert leaves it standing.
func test_the_bloodbellow_does_not_join_a_running_fight() -> void:
	var runner := scene_runner(SCENE_PATH)
	await runner.simulate_frames(3)
	var road := runner.scene()
	var muster := road.get_node("MusteredDead") as Hostile
	var field := road.find_child("FieldMap", true, false) as FieldMap
	GameState.set_flag("defeated_breach_hound", true)
	assert_bool(muster.can_alert()).is_true()
	field.set_combat_mode(true)
	assert_bool(muster.is_listening()).is_false()
	assert_bool(muster.request_alert()).is_false()
	field.set_combat_mode(false)
	assert_bool(muster.can_alert()).is_true()
