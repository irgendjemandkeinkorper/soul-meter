extends GdUnitTestSuite
## Integration tests for world/starting_town.tscn (Dom, the starting town) and
## ui/screens/tavern.gd. See docs/testing.md for when to reach for scene_runner
## vs. a plain unit suite.

const TownScript := preload("res://world/starting_town.gd")


func test_building_roots_and_facades_survive_kit_cleanup() -> void:
	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(2)
	var town := runner.scene()
	for building_name: String in TownScript.BUILDING_NAMES:
		var building := town.get_node_or_null(building_name)
		assert_object(building).is_not_null()
		if building == null:
			continue
		assert_object(building.get_node_or_null("Facade")).is_not_null()
		for sprite: Sprite2D in building.find_children("*", "Sprite2D", true, false):
			if sprite.name == &"Facade" or sprite.texture == null:
				continue
			for kit_name: String in ["castle-kit", "fantasy-town-kit"]:
				assert_bool(sprite.texture.resource_path.contains(kit_name)) \
					.override_failure_message("Kit sprite remains at %s" % sprite.get_path()) \
					.is_false()


func test_dom_transition_and_npc_anchors_survive_kit_cleanup() -> void:
	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(2)
	var town := runner.scene()
	assert_object(town.get_node_or_null("FieldHUD/ConsequenceNotices")).is_not_null()
	var transition_count := 0
	for filename: String in DirAccess.get_files_at("res://actors/building_door/transitions"):
		if not filename.ends_with("_enter.tres"):
			continue
		var transition := load("res://actors/building_door/transitions/" + filename) as BuildingTransitionDefinition
		if transition.source_scene != "res://world/starting_town.tscn":
			continue
		transition_count += 1
		assert_object(town.get_node_or_null(NodePath(transition.source_anchor))) \
			.override_failure_message("Missing transition anchor: %s" % transition.source_anchor) \
			.is_not_null()
	assert_int(transition_count).is_greater(0)
	var placements: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://data/generated/dom_npc_placements.json"
	))
	var placement_count := 0
	for placement: Dictionary in placements["placements"].values():
		if placement["scene"] != "res://world/starting_town.tscn":
			continue
		placement_count += 1
		assert_object(town.get_node_or_null(NodePath(placement["anchor"]))) \
			.override_failure_message("Missing NPC anchor: %s" % placement["anchor"]) \
			.is_not_null()
	assert_int(placement_count).is_greater(0)


## The tavern assertions assume no one has been recruited yet ("Available",
## check-toggle counting), but earlier suites in a whole-tree run leave their
## recruited party in the GameState autoload. Establish the precondition
## instead of assuming a clean autoload. set_companions() can't do this — it
## validates for exactly REQUIRED_COMPANIONS and refuses an empty list — so
## reset via the wholesale set_party() path, keeping only the lead.
##
## The same goes for the WorldClock autoload: these tests assert Dom as
## authored, which is the default phase. A leaked later phase moves routined
## NPCs (FR-504a) — in the evening Sella Varn and Toma Reedhand stand at the
## Four Arms, inside interact range of the tavern door, and take the press the
## door tests send. Pin the default phase and hand the clock back afterwards.
var _world_clock_before: Dictionary


func before_test() -> void:
	_set_lead_only()
	_world_clock_before = WorldClock.to_dict()
	WorldClock.reset()


func after_test() -> void:
	_set_lead_only()
	WorldClock.from_dict(_world_clock_before)


func _set_lead_only() -> void:
	var lead_only: Array[PartyMember] = []
	for member: PartyMember in GameState.party:
		if member.id == GameState.PROTAGONIST_ID:
			lead_only.append(member)
	GameState.set_party(lead_only)


func test_party_followers_spawn_on_the_shared_grid_cell_center() -> void:
	var party: Array[PartyMember] = GameState.party.duplicate()
	var candidates: Array[PartyMember] = GameState.recruitable_candidates()
	party.append(candidates[0])
	GameState.set_party(party)

	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(2)
	var manager := runner.find_child("PartyFollowers", true, false) as PartyFollowers
	var player := runner.find_child("Player", true, false) as Node2D
	var ground := runner.find_child("IsometricGround", true, false) as TileMapLayer

	assert_object(manager).is_not_null()
	assert_object(ground).is_not_null()
	assert_int(manager.follower_count()).is_equal(1)
	# The shared grid's cell: a hex on hexes (hex slice H3b).
	var grid := (runner.find_child("FieldMap", true, false) as FieldMap).iso_grid()
	var player_center: Vector2 = grid.cell_to_world(grid.world_to_cell(player.global_position))
	# Still on the hero's own cell: the companion stands on the hero (owner item 71).
	assert_vector(manager.trail_target_for(0)).is_equal(player.global_position)
	assert_vector(manager.followers()[0].global_position).is_equal(player.global_position)
	assert_bool(
		grid.world_to_cell(manager.followers()[0].global_position) == grid.world_to_cell(player_center)
	).is_true()
	var follower_node: Node = manager.followers()[0]
	assert_bool(follower_node is CollisionObject2D).is_false()


func test_town_has_no_blockout_waterline() -> void:
	var town := auto_free(load("res://world/starting_town.tscn").instantiate()) as Node2D
	assert_object(town.get_node_or_null("Waterline")).is_null()


func test_town_player_behind_tavern_fades_facade() -> void:
	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(3)
	var town := runner.scene() as Node2D
	var player := town.get_node("Player") as Player
	var tavern := town.get_node("FourArmsTavern") as Node2D
	var facade := tavern.get_node("Facade") as Sprite2D
	assert_bool(player.is_in_group(&"player")).is_true()
	player.global_position = tavern.global_position + Vector2(0, -136)
	await runner.simulate_frames(30)
	assert_float(facade.modulate.a).is_equal_approx(DS.FACADE_OCCLUDED_ALPHA, 0.001)
	assert_bool(player.visible).is_true()
	assert_float(player.modulate.a).is_equal(1.0)


func test_tavern_door_prompt_only_shows_when_player_is_in_range() -> void:
	var runner := scene_runner("res://world/starting_town.tscn")
	var door: Node2D = runner.find_child("TavernDoor", true, false)
	var player: Node2D = runner.find_child("Player", true, false)
	var prompt: Label = door.find_child("@Label@*", true, false)

	assert_bool(prompt.visible).is_false()

	player.global_position = door.global_position
	await runner.simulate_frames(20)

	assert_bool(prompt.visible).is_true()


func test_interacting_with_tavern_door_requests_tavern_interior_travel() -> void:
	var runner := scene_runner("res://world/starting_town.tscn")
	var door: Node2D = runner.find_child("TavernDoor", true, false)
	var player: Node2D = runner.find_child("Player", true, false)
	var original_target: String = GameFlow._target_scene
	var original_spawn: StringName = GameFlow._target_spawn_id

	player.global_position = door.global_position
	await runner.simulate_frames(20)
	assert_bool(UIManager.is_open()).is_false()

	runner.simulate_action_press("interact")
	await runner.simulate_frames(1)
	runner.simulate_action_release("interact")

	assert_bool(UIManager.is_open()).is_false()
	assert_str(GameFlow._target_scene).is_equal(GameFlow.TAVERN_SCENE)
	assert_str(GameFlow._target_spawn_id).is_equal("entry")
	GameFlow._target_scene = original_target
	GameFlow._target_spawn_id = original_spawn


func test_tavern_screen_lists_all_recruitable_candidates() -> void:
	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(5)

	var screen = UIManager.open(UIManager.TAVERN, true)
	await runner.simulate_frames(5)

	assert_int(screen._checks.size()).is_equal(GameState.recruitable_candidates().size())

	UIManager.close_all()
	await runner.simulate_frames(5)


func test_cannot_select_more_than_max_party_size() -> void:
	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(5)

	var screen = UIManager.open(UIManager.TAVERN, true)
	await runner.simulate_frames(5)

	for i in range(3):
		screen._checks[i].button_pressed = true
		screen._on_toggled(true, screen._checks[i])

	assert_bool(screen._checks[2].button_pressed).is_false()

	UIManager.close_all()
	await runner.simulate_frames(5)


func test_tavern_detail_sheet_focuses_first_candidate_and_follows_selection() -> void:
	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(5)

	var screen = UIManager.open(UIManager.TAVERN, true)
	await runner.simulate_frames(5)

	# recruitable_candidates() constructs fresh PartyMember instances per call, so this
	# must compare against the screen's own _candidates array, not a re-fetched one.
	var candidates: Array[PartyMember] = screen._candidates
	assert_object(screen._focused_member).is_equal(candidates[0])
	assert_str(screen._detail_name_lbl.text).contains(candidates[0].display_name)
	assert_str(screen._detail_status_lbl.text).is_equal("Available")

	screen._on_row_gui_input(
		InputEventMouseButton.new(), candidates[1]
	)  # not a left-click press: no-op, proves focus only moves on a real click
	assert_object(screen._focused_member).is_equal(candidates[0])

	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	screen._on_row_gui_input(click, candidates[1])
	assert_object(screen._focused_member).is_equal(candidates[1])
	assert_str(screen._detail_name_lbl.text).contains(candidates[1].display_name)

	screen._checks[1].button_pressed = true
	screen._on_toggled(true, screen._checks[1])
	assert_str(screen._detail_status_lbl.text).is_equal("Chosen for the company")

	UIManager.close_all()
	await runner.simulate_frames(5)


func test_choosing_candidates_and_confirming_replaces_party() -> void:
	GameState._seed_demo_data()
	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(5)

	var screen = UIManager.open(UIManager.TAVERN, true)
	await runner.simulate_frames(5)

	screen._checks[_candidate_index(screen, "Serai-Lun")].button_pressed = true
	screen._checks[_candidate_index(screen, "Old Grumbrand")].button_pressed = true
	screen._on_confirm()
	await runner.simulate_frames(5)

	assert_int(GameState.party.size()).is_equal(3)
	var names := [
		GameState.party[0].display_name,
		GameState.party[1].display_name,
		GameState.party[2].display_name,
	]
	assert_str(GameState.party[0].display_name).is_equal("Vex the Unbowed")
	assert_array(names).contains("Serai-Lun", "Old Grumbrand")
	assert_bool(UIManager.is_open()).is_false()

	# Restore the default demo party/inventory so later test runs aren't affected.
	GameState._seed_demo_data()


func test_candidate_requiring_reputation_is_locked_until_earned() -> void:
	Renown.from_dict({})  # clean slate so this test doesn't depend on run order
	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(5)

	var screen = UIManager.open(UIManager.TAVERN, true)
	await runner.simulate_frames(5)
	var idx := _candidate_index(screen, "Korrath Ninefold")
	assert_bool(screen._checks[idx].disabled).is_true()
	UIManager.close_all()
	await runner.simulate_frames(5)

	Renown.gain_reputation("player", 10.0, "test setup", "test_room")

	screen = UIManager.open(UIManager.TAVERN, true)
	await runner.simulate_frames(5)
	idx = _candidate_index(screen, "Korrath Ninefold")
	assert_bool(screen._checks[idx].disabled).is_false()
	UIManager.close_all()
	await runner.simulate_frames(5)

	Renown.from_dict({})  # don't leak into later tests


func test_candidate_requiring_infamy_is_locked_until_earned() -> void:
	Renown.from_dict({})
	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(5)

	var screen = UIManager.open(UIManager.TAVERN, true)
	await runner.simulate_frames(5)
	var idx := _candidate_index(screen, "Maura Greyfen")
	assert_bool(screen._checks[idx].disabled).is_true()
	UIManager.close_all()
	await runner.simulate_frames(5)

	Renown.gain_infamy("player", 8.0, "test setup", "test_room")

	screen = UIManager.open(UIManager.TAVERN, true)
	await runner.simulate_frames(5)
	idx = _candidate_index(screen, "Maura Greyfen")
	assert_bool(screen._checks[idx].disabled).is_false()
	UIManager.close_all()
	await runner.simulate_frames(5)

	Renown.from_dict({})


func _candidate_index(screen, display_name: String) -> int:
	for i in screen._candidates.size():
		if screen._candidates[i].display_name == display_name:
			return i
	fail("no candidate named '%s'" % display_name)
	return -1


func test_travel_exit_updates_gameflow_target_scene() -> void:
	var original_flags := GameState.flags.duplicate(true)
	var original_target: String = GameFlow._target_scene
	GameState.flags.clear()
	GameFlow._target_scene = GameFlow.TOWN_SCENE
	var runner := scene_runner("res://world/starting_town.tscn")
	var exit_node: TravelExit = runner.find_child("RoadToTheWilds", true, false)
	var player: Node2D = runner.find_child("Player", true, false)

	exit_node._on_body_entered(player)
	assert_str(GameFlow._target_scene).is_equal(GameFlow.TOWN_SCENE)

	GameState.set_flag("chapter_one_free_roam", true)
	exit_node._on_body_entered(player)
	assert_str(GameFlow._target_scene).is_equal(GameFlow.WILDS_SCENE)
	GameState.flags = original_flags
	GameFlow._target_scene = original_target


## #213 regression (ruling: option a): the boundary walls deliberately leave a
## collider gap at each exit, so a LOCKED exit must present a solid body there —
## proven against the physics space itself, not just node structure — and the
## barrier must vanish when the exit unlocks.
func test_locked_travel_exit_physically_closes_its_wall_gap() -> void:
	var original_flags := GameState.flags.duplicate(true)
	GameState.flags.clear()
	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(2)
	var exit_node: TravelExit = runner.find_child("RoadToTheWilds", true, false)
	var barrier_shape := exit_node.get_node("LockedBarrier/CollisionShape2D") as CollisionShape2D
	assert_object(barrier_shape).is_not_null()
	# set_deferred lands on the next idle pass; give physics a tick to ingest it.
	for i in range(3):
		await runner.scene().get_tree().physics_frame
	assert_bool(barrier_shape.disabled) \
		.override_failure_message("Locked exit must keep its barrier shape enabled.") \
		.is_false()
	# Gate #213 finding: Dom's east-wall opening is 210px tall while the
	# walk-over trigger is only 100px — probe the FULL gap span, not just the
	# center, or a sliver above/below the trigger stays quietly walkable.
	var space := (runner.scene() as Node2D).get_world_2d().direct_space_state
	for probe_offset_y: float in [-100.0, -50.0, 0.0, 50.0, 100.0]:
		var query := PhysicsPointQueryParameters2D.new()
		query.position = exit_node.global_position + Vector2(0.0, probe_offset_y)
		var found_barrier := false
		for hit: Dictionary in space.intersect_point(query, 8):
			var collider := hit.get("collider") as Node
			if collider is StaticBody2D and collider.name == "LockedBarrier":
				found_barrier = true
		assert_bool(found_barrier) \
			.override_failure_message(
				"Locked exit gap is open at offset y=%s." % probe_offset_y
			) \
			.is_true()

	GameState.set_flag("chapter_one_free_roam", true)
	for i in range(3):
		await runner.scene().get_tree().physics_frame
	assert_bool(barrier_shape.disabled) \
		.override_failure_message("Unlocked exit must drop its barrier.") \
		.is_true()
	GameState.flags = original_flags


func test_dom_contains_new_buildings_npcs_and_interactive_events() -> void:
	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(5)

	for node_name in [
		"RegistryArchive",
		"BellHouse",
		"RiverShrine",
		"IronCompaniesBarracks",
		"ItemShop",
		"EquipmentShop",
		"TownHall",
		"ChefsHouse",
		"PlayersHouse",
		"HadrikVale",
		"TomaReedhand",
		"SellaVarn",
		"NoticeBoard",
		"BellHouseDoor",
		"RiverShrineMarker",
		"ItemShopDoor",
		"EquipmentShopDoor",
		"GarrisonDoor",
		"TownHallDoor",
		"ChefsHouseDoor",
		"PlayersHouseDoor",
		"SavePoint",
	]:
		assert_object(runner.find_child(node_name, true, false)).is_not_null()


func test_dom_buildings_use_rendered_sprites_and_y_sorting() -> void:
	var packed := load("res://world/starting_town.tscn") as PackedScene
	var town := packed.instantiate() as Node2D
	auto_free(town)

	assert_bool(town.y_sort_enabled).is_true()
	assert_int(town.find_children("*", "ColorRect", true, false).size()).is_equal(0)
	for building_name in [
		"TrialHall",
		"RegistryArchive",
		"BellHouse",
		"RiverShrine",
		"IronCompaniesBarracks",
		"LowerMarket",
		"ItemShop",
		"EquipmentShop",
		"TownHall",
		"ChefsHouse",
		"PlayersHouse",
		"FourArmsTavern",
	]:
		var building := town.find_child(building_name, true, false) as Node2D
		assert_object(building).is_not_null()
		var sprites := building.find_children("*", "Sprite2D", true, false)
		assert_int(sprites.size()).is_greater(0)
		for sprite: Sprite2D in sprites:
			assert_object(sprite.texture).is_not_null()
			assert_float(sprite.offset.y).is_less(-50.596)

	# The block that used to live here asserted each building's y-position against its
	# `BuildingBoundaries` rectangle. Those rectangles were the second, drifting source of truth
	# for passability and are deleted (GH #187) — the assertion went with them. It is NOT
	# reconstructable against the `Blocking` layer: painted cells are a set, not a rectangle,
	# with no "bottom edge" to compare a sprite origin to. What it was really protecting (a
	# sortable sprite's origin sits at its feet, §2.4 rule 3) is covered by
	# test/integration/test_y_sort.gd.

	for dressing_name in ["OakNorthWest", "PineNorth", "RockEast", "GrassShrine"]:
		assert_object(town.find_child(dressing_name, true, false)).is_not_null()
	var old_tavern_facade := town.get_node("TavernDoor/Facade") as Polygon2D
	assert_bool(old_tavern_facade.visible).is_false()


func test_dom_shops_and_home_save_point_are_repeatable_interactions() -> void:
	var original_flags := GameState.flags.duplicate(true)
	var original_inventory := GameState.inventory.serialize()
	var original_vendor_stock := GameState.vendor_stock.duplicate(true)
	var original_gp := GameState.gp
	var original_autosave_reason := SaveGame._pending_autosave_reason
	GameState.flags.clear()
	SaveGame._pending_autosave_reason = ""

	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(5)
	var player: Node2D = runner.find_child("Player", true, false)
	var item_shop: SMInteractable = runner.find_child("ItemShopDoor", true, false)
	var save_point: SMInteractable = runner.find_child("SavePoint", true, false)
	var interact := InputEventAction.new()
	interact.action = &"interact"
	interact.pressed = true

	item_shop._on_body(player, true)
	item_shop._unhandled_input(interact)
	assert_bool(UIManager.is_open()).is_true()
	await runner.simulate_frames(2)
	var shop: ShopScreen = UIManager._stack.back()
	var bread_before := GameState.item_count(ItemIds.CONSUMABLES_LOAM_BREAD)
	var bread_entry: Dictionary = {}
	for entry: Dictionary in shop.catalog_entries():
		if entry["id"] == ItemIds.CONSUMABLES_LOAM_BREAD:
			bread_entry = entry
			break
	assert_bool(bread_entry.is_empty()).is_false()
	shop._buy(bread_entry)
	assert_int(GameState.gp).is_equal(original_gp - int(bread_entry["buy_price"]))
	assert_int(GameState.item_count(ItemIds.CONSUMABLES_LOAM_BREAD)).is_equal(bread_before + 1)
	UIManager.close_all()
	await runner.simulate_frames(2)
	item_shop._unhandled_input(interact)
	assert_bool(GameState.get_flag("dom_item_shop_visited")).is_true()
	assert_bool(item_shop._used).is_false()
	UIManager.close_all()

	# Walk from the shop to the save point: leaving the shop's range hands E on (InteractionFocus).
	item_shop._on_body(player, false)
	save_point._on_body(player, true)
	save_point._unhandled_input(interact)
	assert_bool(GameState.get_flag("dom_save_point_used")).is_true()
	assert_str(SaveGame._pending_autosave_reason).is_equal("save-point-save_point")

	GameState.flags = original_flags
	SaveGame._pending_autosave_reason = original_autosave_reason
	GameState.inventory.clear()
	GameState.inventory.deserialize(original_inventory)
	GameState.inventory_changed.emit()
	GameState.vendor_stock = original_vendor_stock
	GameState.gp = original_gp


func test_bellhouse_quest_opens_the_inspection_event_and_can_be_completed() -> void:
	var original_flags := GameState.flags.duplicate(true)
	var original_quests := QuestRegistry.to_dict().duplicate(true)
	GameState.flags.clear()
	QuestRegistry.reset()

	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(5)
	var bell: SMInteractable = runner.find_child("BellHouseDoor", true, false)
	var player: Node2D = runner.find_child("Player", true, false)

	# The bell cannot be inspected before Sella offers the quest.
	bell._on_body(player, true)
	var interact := InputEventAction.new()
	interact.action = &"interact"
	interact.pressed = true
	bell._unhandled_input(interact)
	assert_bool(GameState.get_flag("dom_bellhouse_inspected")).is_false()

	QuestRegistry.offer(QuestRegistry.BELLHOUSE_REPAIR)
	bell._unhandled_input(interact)
	assert_bool(GameState.get_flag("dom_bellhouse_inspected")).is_true()

	QuestRegistry.turn_in(QuestRegistry.BELLHOUSE_REPAIR, "heard-the-silence", false)
	assert_bool(QuestRegistry.is_done(QuestRegistry.BELLHOUSE_REPAIR)).is_true()

	QuestRegistry.reset()
	QuestRegistry.from_dict(original_quests)
	GameState.flags = original_flags


func test_blocking_cells_are_authored_data_not_painted_by_code() -> void:
	# GH #187. The whole point is that the layer can be OPENED AND PAINTED. Instantiating
	# without adding to the tree means no `_ready()` has run — anything present here is data
	# that came out of the .tscn, which is exactly what an editor would show an author.
	var town := (load("res://world/starting_town.tscn") as PackedScene).instantiate() as Node2D
	auto_free(town)

	var blocking := town.find_child("Blocking", true, false) as TileMapLayer
	assert_object(blocking).is_not_null()
	assert_int(blocking.get_used_cells().size()) \
		.override_failure_message(
			"Blocking has no authored cells — they must live in tile_map_data, not in code"
		) \
		.is_greater(200)

	# The TileSet is a real resource on disk, not built at runtime.
	assert_object(blocking.tile_set).is_not_null()
	assert_str(blocking.tile_set.resource_path).is_equal("res://world/nav/blocking_tiles.tres")
	assert_int(blocking.tile_set.get_physics_layers_count()).is_greater(0)

	# The script is a file under world/nav/, not an embedded SubResource.
	assert_str(blocking.get_script().resource_path).is_equal("res://world/nav/blocking_layer.gd")

	# The legacy duplicate obstacle authoring path is gone (#187) — `Blocking` is the only one.
	assert_object(town.find_child("BuildingBoundaries", true, false)) \
		.override_failure_message("BuildingBoundaries is a second source of truth; it must stay deleted") \
		.is_null()


func test_routined_npc_moves_to_hub_routine_position_in_town() -> void:
	# Regression guard for the npc.gd routine-scene fix: routines are judged by
	# the scene the NPC LIVES in (nearest instanced-scene ancestor), not
	# get_tree().current_scene. In the hub they must still apply — a too-strict
	# guard would silently freeze every routined NPC at their authored spot.
	# Gate r1 finding: asserting the default phase can be vacuous when an
	# NPC's authored spot coincides with that phase's routine spot. Authored
	# positions and routine coordinates are both PROVISIONAL owner surfaces
	# that other waves legitimately move, so hardcoding one NPC/phase pair is
	# brittle — instead pick ANY routined NPC + phase whose routine target sits
	# materially farther from the NPC's current spot than the proximity
	# tolerance, so a frozen NPC always fails loudly.
	const MOVE_TOLERANCE := 256.0
	const MATERIAL_DISTANCE := 300.0
	var clock_before := WorldClock.to_dict()
	var runner := scene_runner("res://world/starting_town.tscn")
	await runner.simulate_frames(3)
	var npcs_by_id := {}
	for candidate: Node in runner.scene().find_children("*", "NPC", true, false):
		var candidate_id := (candidate as NPC).npc_id
		if not candidate_id.is_empty():
			npcs_by_id[candidate_id] = candidate
	var chosen_npc: NPC = null
	var chosen_phase := &""
	var chosen_target := Vector2.ZERO
	for npc_id: String in NpcRoutines.ROUTINES:
		if not npcs_by_id.has(npc_id):
			continue
		var town_copy := npcs_by_id[npc_id] as NPC
		for phase: StringName in WorldClock.PHASES:
			var row := NpcRoutines.placement(npc_id, phase)
			if not bool(row.get("present", false)):
				continue
			var target: Vector2 = row["position"]
			if target.distance_to(town_copy.position) > MATERIAL_DISTANCE:
				chosen_npc = town_copy
				chosen_phase = phase
				chosen_target = target
				break
		if chosen_npc != null:
			break
	# If NO routined NPC has any phase target materially away from where it
	# stands, the regression premise itself is gone — fail for a redesign
	# rather than silently proving nothing.
	assert_object(chosen_npc) \
		.override_failure_message(
			"No routined NPC has a phase target > %spx from its current spot — "
			% MATERIAL_DISTANCE
			+ "this regression test can no longer discriminate; redesign it."
		) \
		.is_not_null()
	if chosen_npc == null:
		WorldClock.from_dict(clock_before)
		return
	WorldClock.set_phase(chosen_phase, "test_routine_regression")
	await runner.simulate_frames(2)
	assert_bool(chosen_npc.visible).is_true()
	# Position is grid-snapped to the nearest walkable cell, so pin proximity,
	# not equality.
	assert_float(chosen_npc.position.distance_to(chosen_target)).is_less(MOVE_TOLERANCE)
	WorldClock.from_dict(clock_before)
