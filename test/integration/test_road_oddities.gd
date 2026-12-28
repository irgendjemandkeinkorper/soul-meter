extends GdUnitTestSuite
## #732 road oddities (docs/design/world-travel-2026-12-21.md §3.4): four event-kind schedule
## entries, each at most once per playthrough, with the choice saved.

const SharedStateSnapshot := preload("res://test/helpers/shared_state_snapshot.gd")
const IDS: Array[StringName] = [
	RoadOddities.DRIVERLESS_CART, RoadOddities.TALLY_POST,
	RoadOddities.FORD_VOICE, RoadOddities.KNEELING_COLUMN,
]

var _state: Dictionary
var _plan_before: TravelPlan
var _leader: PartyMember


func before_test() -> void:
	_state = SharedStateSnapshot.capture()
	_plan_before = GameFlow.travel_plan
	UIManager.close_all()
	GameState.flags.clear()
	_leader = PartyMember.new()
	_leader.id = GameState.PROTAGONIST_ID
	_leader.display_name = "Tesser Vane"
	_leader.max_hp = 20
	_leader.hp = 20
	_leader.breath_max = 15
	_leader.breath = 15
	GameState.set_party([_leader] as Array[PartyMember])


func after_test() -> void:
	UIManager.close_all()
	SharedStateSnapshot.restore(_state)
	GameFlow.travel_plan = _plan_before


func test_each_oddity_is_an_event_entry_with_a_scene_and_a_way_past() -> void:
	for id: StringName in IDS:
		var entry := EncounterCatalog.definition(id)
		assert_str(entry["kind"]).is_equal("event")
		assert_str(entry["display_name"]).is_not_empty()
		assert_bool(EncounterCatalog.is_event(id)).is_true()
		assert_int((entry["choices"] as Array).size()).is_greater_equal(2)
		for choice: Dictionary in entry["choices"]:
			assert_str(choice["text"]).is_not_empty()
			assert_str(choice["result"]).is_not_empty()
	assert_bool(EncounterCatalog.is_event(&"loam-boar")).is_false()
	assert_array(EncounterCatalog.all_ids()).not_contains(IDS)


func test_each_oddity_keeps_to_its_own_roads() -> void:
	var seen: Dictionary = {}
	for route: Dictionary in WorldMapRegistry.all_routes():
		for seed: int in 1200:
			for slot: Dictionary in EncounterDirector.build_schedule(route, seed):
				if EncounterCatalog.is_event(slot["encounter_id"]):
					var id: StringName = slot["encounter_id"]
					var roads: Dictionary = seen.get_or_add(id, {})
					roads[String(route["id"])] = true
	assert_int((seen[RoadOddities.DRIVERLESS_CART] as Dictionary).size()).is_equal(8)
	assert_int((seen[RoadOddities.TALLY_POST] as Dictionary).size()).is_equal(8)
	assert_array((seen[RoadOddities.FORD_VOICE] as Dictionary).keys()).contains_exactly_in_any_order(
		["dom-kesselford", "kesselford-ashlaren", "long_verge-kesselford"])
	assert_array((seen[RoadOddities.KNEELING_COLUMN] as Dictionary).keys()).contains_exactly_in_any_order(
		["dom-dorthkor_road", "dorthkor_road-hollowmere", "dom-wound_lip"])


## An oddity takes a slot a fight would have had: slot counts and steps never change.
func test_one_slot_in_ten_is_an_oddity_and_the_slot_count_is_unchanged() -> void:
	var slots := 0
	var oddities := 0
	var route := WorldMapRegistry.route_between(&"dom", &"wound_lip")
	var bare := route.duplicate(true)
	bare.erase("id")
	for seed: int in 3000:
		var schedule := EncounterDirector.build_schedule(route, seed)
		var fights := EncounterDirector.build_schedule(bare, seed)
		assert_array(schedule.map(func(s: Dictionary) -> int: return s["at_step"])).is_equal(
			fights.map(func(s: Dictionary) -> int: return s["at_step"]))
		slots += schedule.size()
		var here: Dictionary = {}
		for slot: Dictionary in schedule:
			if EncounterCatalog.is_event(slot["encounter_id"]):
				oddities += 1
				assert_bool(here.has(slot["encounter_id"])).is_false()
				here[slot["encounter_id"]] = true
	assert_float(float(oddities) / slots).is_equal_approx(0.1, 0.015)


func test_reaching_an_oddity_shows_it_once_ever_even_when_the_journey_is_dropped() -> void:
	for id: StringName in IDS:
		assert_bool(RoadOddities.seen(id)).is_false()
		_install(id)
		var reached: Dictionary = GameFlow.advance_journey(9)
		assert_str(reached["event"]).is_equal("oddity_prompt")
		assert_str(reached["encounter_id"]).is_equal(String(id))
		assert_bool(RoadOddities.seen(id)).is_true()
		# Neither the slip-past nor the fight applies to it.
		assert_dict(GameFlow.resolve_encounter_prompt(true)).is_empty()
		assert_dict(GameFlow.resolve_encounter_prompt(false)).is_empty()
	GameFlow.travel_plan = null
	# Every one has been seen, saved and loaded: no schedule holds one again.
	var saved: Dictionary = bytes_to_var(var_to_bytes(GameState.to_dict()))
	GameState.flags.clear()
	assert_bool(GameState.from_dict(saved)).is_true()
	for route: Dictionary in WorldMapRegistry.all_routes():
		for seed: int in 400:
			for slot: Dictionary in EncounterDirector.build_schedule(route, seed):
				assert_bool(EncounterCatalog.is_event(slot["encounter_id"])).is_false()


func test_every_choice_is_saved_and_the_road_goes_on() -> void:
	for id: StringName in IDS:
		for choice: Dictionary in EncounterCatalog.definition(id)["choices"]:
			GameState.flags.clear()
			_install(id)
			GameFlow.advance_journey(9)
			assert_dict(GameFlow.resolve_oddity(&"nonsense")).is_empty()
			var result: Dictionary = GameFlow.resolve_oddity(StringName(choice["id"]))
			assert_str(result["event"]).is_equal("oddity_resolved")
			assert_str(result["text"]).is_not_empty()
			assert_int(int(GameFlow.travel_plan.state)).is_equal(TravelPlan.State.EN_ROUTE)
			assert_bool(bool(GameFlow.travel_plan.encounter_schedule[0]["resolved"])).is_true()
			assert_dict(GameFlow.resolve_oddity(StringName(choice["id"]))).is_empty()
			var saved: Dictionary = bytes_to_var(var_to_bytes(GameState.to_dict()))
			GameState.flags.clear()
			assert_bool(GameState.from_dict(saved)).is_true()
			assert_str(RoadOddities.choice_made(id)).starts_with(String(choice["id"]))


func test_a_save_at_the_prompt_reloads_to_the_same_oddity() -> void:
	_install(RoadOddities.TALLY_POST)
	GameFlow.advance_journey(9)
	var saved: Dictionary = bytes_to_var(var_to_bytes(GameState.to_dict()))
	GameFlow.travel_plan = null
	assert_bool(GameState.from_dict(saved)).is_true()
	GameFlow._restore_travel_plan()
	assert_int(int(GameFlow.travel_plan.state)).is_equal(TravelPlan.State.AVOID_PROMPT)
	assert_str(GameFlow.resolve_oddity(&"notch")["event"]).is_equal("oddity_resolved")


func test_the_carts_cargo_goes_in_the_bag_only_when_taken() -> void:
	var before := GameState.item_count(ItemIds.CONSUMABLES_ROAD_CRUSTS)
	_install(RoadOddities.DRIVERLESS_CART)
	GameFlow.advance_journey(9)
	GameFlow.resolve_oddity(&"leave")
	assert_int(GameState.item_count(ItemIds.CONSUMABLES_ROAD_CRUSTS)).is_equal(before)
	GameState.flags.clear()
	_install(RoadOddities.DRIVERLESS_CART)
	GameFlow.advance_journey(9)
	var result: Dictionary = GameFlow.resolve_oddity(&"take")
	assert_int(GameState.item_count(ItemIds.CONSUMABLES_ROAD_CRUSTS)).is_equal(before + 2)
	assert_array(result["items"]).is_not_empty()


## The ford and the column each turn on a check; both ways are written, and a reload repeats it.
func test_the_checks_have_two_endings_and_do_not_reroll() -> void:
	for case: Array in [[RoadOddities.FORD_VOICE, &"answer", "intuition"],
			[RoadOddities.KNEELING_COLUMN, &"read", "reason"]]:
		_leader.attributes = {case[2]: 6.0}
		var endings: Dictionary = {}
		for seed: int in range(1, 60):
			var made: Array[String] = []
			for _reload: int in 2:
				GameState.flags.clear()
				_leader.breath = 15
				_install(case[0], seed)
				GameFlow.advance_journey(9)
				var result: Dictionary = GameFlow.resolve_oddity(case[1])
				made.append(result["text"])
				if case[0] == RoadOddities.FORD_VOICE:
					assert_int(_leader.breath).is_equal(15 if result["passed"] else 0)
				endings[bool(result["passed"])] = true
			assert_str(made[0]).is_equal(made[1])
		assert_int(endings.size()).is_equal(2)


func test_the_map_shows_the_scene_its_choices_and_the_ending() -> void:
	_install(RoadOddities.FORD_VOICE)
	var runner := scene_runner("res://ui/screens/region_map.tscn")
	await runner.simulate_frames(3)
	var screen := runner.scene() as RegionMapScreen
	screen._on_journey_tick()
	screen._on_journey_tick()
	var prompt := runner.find_child("OddityPrompt", true, false) as Control
	assert_bool(prompt.visible).is_true()
	assert_bool((runner.find_child("EncounterPrompt", true, false) as Control).visible).is_false()
	assert_str((runner.find_child("OddityText", true, false) as Label).text).contains("Tesser Vane")
	(runner.find_child("Oddity_walk", true, false) as Button).pressed.emit()
	assert_str(RoadOddities.choice_made(RoadOddities.FORD_VOICE)).is_equal("walk")
	assert_bool(prompt.visible).is_true()
	# Nothing behind the scene can be pressed past it.
	var rest := runner.find_child("RestEightHoursButton", true, false) as Button
	assert_bool(rest.visible).is_false()
	(runner.find_child("OddityGoOnButton", true, false) as Button).pressed.emit()
	assert_bool(rest.visible).is_true()
	assert_bool(prompt.visible).is_false()
	assert_bool(screen._journey_timer.is_stopped()).is_false()


func _install(id: StringName, seed: int = 11) -> void:
	var plan := TravelPlan.new()
	plan.origin_id = &"dom"
	plan.destination_id = &"kesselford"
	plan.total_steps = 10
	plan.rng_seed = seed
	plan.encounter_schedule = [{
		"at_step": 2, "encounter_id": id, "resolved": false, "spoils_granted": false,
	}]
	GameFlow.travel_plan = plan
	GameState.travel_plan = plan.to_dict()
