extends GdUnitTestSuite
## #732 rendered check: the REST action between steps, a finished rest, and two road oddities.
## Writes user://qa/732-*-1920.png. Run under Xvfb (SOUL_METER_HEADLESS=0).

var _state: Dictionary
var _clock: Dictionary
var _plan_before: TravelPlan


func before_test() -> void:
	_state = GameState.to_dict().duplicate(true)
	_clock = WorldClock.to_dict()
	_plan_before = GameFlow.travel_plan
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://qa"))


func after_test() -> void:
	UIManager.close_all()
	GameState.from_dict(_state)
	WorldClock.from_dict(_clock)
	GameFlow.travel_plan = _plan_before


func test_capture_road_world() -> void:
	get_tree().root.size = Vector2i(1920, 1080)
	var runner := scene_runner("res://world/starting_town.tscn")
	GameState.flags.clear()
	for location: Dictionary in WorldMapRegistry.all_locations():
		GameState.discover_world_location(StringName(location["id"]))
	WorldClock.reset()
	WorldClock.advance("capture")
	WorldClock.advance("capture")
	var leader := GameState.protagonist()
	leader.hp = 1

	_install(&"loam-boar", 4, 9)
	var map := await _open_map(runner)
	await _shot(runner, "rest-offered")
	(map.find_child("RestUntilDawnButton", true, false) as Button).pressed.emit()
	assert_int(leader.hp).is_equal(leader.max_hp)
	await _shot(runner, "rest-finished")

	_install(RoadOddities.FORD_VOICE, 4, 4)
	map = await _open_map(runner)
	map._on_journey_tick()
	await _shot(runner, "oddity-ford-voice")

	_install(RoadOddities.DRIVERLESS_CART, 4, 4)
	map = await _open_map(runner)
	map._on_journey_tick()
	await _shot(runner, "oddity-driverless-cart")
	(map.find_child("Oddity_take", true, false) as Button).pressed.emit()
	await _shot(runner, "oddity-driverless-cart-taken")


func _open_map(runner: GdUnitSceneRunner) -> RegionMapScreen:
	UIManager.close_all()
	await runner.simulate_frames(4)
	var map := UIManager.open(UIManager.REGION_MAP) as RegionMapScreen
	await runner.simulate_frames(20)
	return map


## A plan at `progress` whose first rest is quiet.
func _install(encounter_id: StringName, progress: int, at_step: int) -> void:
	var plan := TravelPlan.new()
	plan.origin_id = &"dom"
	plan.destination_id = &"kesselford"
	plan.progress_step = progress
	plan.total_steps = 10
	plan.rng_seed = 1
	var route := WorldMapRegistry.route_between(plan.origin_id, plan.destination_id)
	while RoadRest.ambush_encounter(route, plan.rng_seed, 0) != &"":
		plan.rng_seed += 1
	plan.encounter_schedule = [{
		"at_step": at_step, "encounter_id": encounter_id, "resolved": false, "spoils_granted": false,
	}]
	GameFlow.travel_plan = plan
	GameState.travel_plan = plan.to_dict()


func _shot(runner: GdUnitSceneRunner, shot: String) -> void:
	# The harness boots into the main menu behind the town; leave only the town and its layers.
	var hidden: Array[CanvasItem] = []
	for child: Node in get_tree().root.get_children():
		var item := child as CanvasItem
		if item != null and item != runner.scene() and item.visible:
			item.visible = false
			hidden.append(item)
	await runner.simulate_frames(20)
	await RenderingServer.frame_post_draw
	var image := get_tree().root.get_texture().get_image()
	assert_int(image.save_png("user://qa/732-%s-1920.png" % shot)).is_equal(OK)
	for item: CanvasItem in hidden:
		item.visible = true
