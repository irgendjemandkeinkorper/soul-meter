extends "res://test/helpers/error_assert_suite.gd"

const TEST_ROOM_SCENE := "res://world/test_room.tscn"
const TEST_ROOM_BLOCKED_CELL := Vector2i(23, 23)
const TEST_ROOM_OPEN_CELL := Vector2i(30, 30)

var _game_state_before: Dictionary


## Instantiating chapter scenes runs their arrival hooks (flags, checkpoint requests);
## restore GameState so no suite downstream inherits them.
func before_test() -> void:
	_game_state_before = GameState.to_dict().duplicate(true)


func after_test() -> void:
	super()
	GameState.from_dict(_game_state_before)

func test_every_gameplay_scene_exposes_field_layers_and_shared_iso_grid() -> void:
	for scene_path: String in GameFlow.GAMEPLAY_SCENES:
		var packed_scene: PackedScene = load(scene_path) as PackedScene
		assert_object(packed_scene).override_failure_message(scene_path).is_not_null()
		if packed_scene == null:
			continue
		var scene: Node = packed_scene.instantiate()
		add_child(scene)
		await get_tree().process_frame

		var field: FieldMap = _find_field_map(scene)
		assert_object(field).override_failure_message(scene_path).is_not_null()
		if field != null:
			assert_object(field.ground()).override_failure_message(scene_path).is_not_null()
			assert_object(field.blocking()).override_failure_message(scene_path).is_not_null()
			if not field.no_combat_zone():
				# A combat-enabled field must be usable, not merely present: painted ground
				# and a live grid for the combat model to borrow.
				assert_bool(field.ground().get_used_rect().has_area()).override_failure_message(
					scene_path
				).is_true()
				assert_object(field.iso_grid()).override_failure_message(scene_path).is_not_null()
			var controller: ClickMoveController = (
				scene.find_child("ClickMoveController", true, false) as ClickMoveController
			)
			assert_object(controller).override_failure_message(scene_path).is_not_null()
			if controller != null:
				assert_object(field.iso_grid()).is_same(controller.get_iso_grid())

		scene.queue_free()
		await get_tree().process_frame


func test_dom_interiors_are_no_combat_zones_and_streets_and_wilds_are_not() -> void:
	for scene_path: String in GameFlow.GAMEPLAY_SCENES:
		var packed_scene: PackedScene = load(scene_path) as PackedScene
		if packed_scene == null:
			continue
		var scene: Node = packed_scene.instantiate()
		var field: FieldMap = _find_field_map(scene)
		assert_object(field).override_failure_message(scene_path).is_not_null()
		if field != null:
			# The Lower Trial Hall's side rooms hold fights (owner rulings of 2026-11-04).
			var expected_no_combat: bool = (
				scene_path.begins_with("res://world/interiors/")
				and scene_path != "res://world/interiors/lower_trial_hall.tscn"
			)
			assert_bool(field.no_combat_zone()).override_failure_message(scene_path).is_equal(
				expected_no_combat
			)
		scene.free()


## test_room paints its Blocking layer over the four solid props under
## FieldRoomDressing/SolidProps; RootArchwayNorth covers (23, 23).
func test_test_room_blocking_layer_is_authored_and_solid_in_the_shared_grid() -> void:
	var scene: Node = (load(TEST_ROOM_SCENE) as PackedScene).instantiate()
	add_child(scene)
	await get_tree().process_frame

	var field: FieldMap = _find_field_map(scene)
	var painted: Array[Vector2i] = field.blocking().get_used_cells()
	assert_array(painted).is_not_empty()
	assert_array(painted).contains([TEST_ROOM_BLOCKED_CELL])
	# Painted cells are ground cells; on hexes every hex whose centre lies on one is solid.
	var grid: IsoGrid = field.iso_grid()
	for cell: Vector2i in painted:
		for grid_cell: Vector2i in grid.cells_on_square(cell):
			assert_bool(grid.is_point_solid(grid_cell)).override_failure_message("%s (%s)" % [cell, grid_cell]).is_true()
	assert_bool(grid.is_point_solid(grid.cell_at_square(TEST_ROOM_OPEN_CELL))).is_false()

	scene.queue_free()
	await get_tree().process_frame


func test_combat_mode_preserves_controls_that_were_already_disabled() -> void:
	var scene: Node = (load(TEST_ROOM_SCENE) as PackedScene).instantiate()
	add_child(scene)
	await get_tree().process_frame
	var field: FieldMap = _find_field_map(scene)
	var player: Player = scene.find_child("Player", true, false) as Player
	var controller: ClickMoveController = scene.find_child("ClickMoveController", true, false) as ClickMoveController
	var npc: NPC = scene.find_child("IrisIllepah", true, false) as NPC
	var travel_exit: TravelExit = scene.find_child("ReturnToDom", true, false) as TravelExit
	var followers := scene.find_child("PartyFollowers", true, false) as PartyFollowers
	followers.set_physics_process(false)
	player.set_physics_process(false)
	controller.enabled = false
	npc.set_process_unhandled_input(false)
	travel_exit.monitoring = false
	field.set_combat_mode(true)
	field.set_combat_mode(true)
	field.set_combat_mode(false)
	assert_bool(player.is_physics_processing()).is_false()
	assert_bool(followers.is_physics_processing()).is_false()
	assert_bool(controller.enabled).is_false()
	assert_bool(npc.is_processing_unhandled_input()).is_false()
	assert_bool(travel_exit.monitoring).is_false()
	# A field actor may disappear while combat owns its input state.
	field.set_combat_mode(true)
	npc.free()
	field.set_combat_mode(false)
	assert_bool(player.is_physics_processing()).is_false()
	scene.queue_free()
	await get_tree().process_frame


func test_set_combat_mode_disables_free_movement_and_travel_and_restores_them() -> void:
	# BogWight retires itself in `_ready` when its group is already flagged beaten; a suite that
	# won that fight earlier in the run must not take the fixture mob away from this one.
	GameState.set_flag("defeated_bog_wight", false)
	var scene: Node = (load(TEST_ROOM_SCENE) as PackedScene).instantiate()
	add_child(scene)
	await get_tree().process_frame

	var field: FieldMap = _find_field_map(scene)
	var player: Player = scene.find_child("Player", true, false) as Player
	var controller: ClickMoveController = (
		scene.find_child("ClickMoveController", true, false) as ClickMoveController
	)
	var travel_exit: TravelExit = scene.find_child("ReturnToDom", true, false) as TravelExit
	var hostile: Hostile = scene.find_child("BogWight", true, false) as Hostile
	var npc: NPC = scene.find_child("IrisIllepah", true, false) as NPC
	var pickup: Pickup = scene.find_child("LoamrootSprig1", true, false) as Pickup
	var followers := scene.find_child("PartyFollowers", true, false) as PartyFollowers
	assert_bool(followers.is_physics_processing()).is_true()
	assert_bool(field.combat_mode_active()).is_false()
	assert_bool(player.is_physics_processing()).is_true()
	assert_bool(controller.enabled).is_true()
	assert_bool(travel_exit.monitoring).is_true()
	# BogWight is a same-map Hostile now (#281): it has no E-prompt to switch off, it only
	# needs to still be standing on the field when combat mode toggles.
	assert_object(hostile).is_not_null()
	assert_int(hostile.state).is_equal(Hostile.State.IDLE)
	assert_bool(npc.is_processing_unhandled_input()).is_true()
	assert_bool(pickup.is_processing_unhandled_input()).is_true()

	field.set_combat_mode(true)
	assert_bool(field.combat_mode_active()).is_true()
	assert_bool(followers.is_physics_processing()).is_false()
	assert_bool(player.is_physics_processing()).is_false()
	assert_bool(controller.enabled).is_false()
	assert_bool(travel_exit.monitoring).is_false()
	# The tree is no longer paused during combat, so E-prompts must be switched off explicitly.
	assert_bool(npc.is_processing_unhandled_input()).is_false()
	assert_bool(pickup.is_processing_unhandled_input()).is_false()

	field.set_combat_mode(false)
	assert_bool(field.combat_mode_active()).is_false()
	assert_bool(followers.is_physics_processing()).is_true()
	assert_bool(player.is_physics_processing()).is_true()
	assert_bool(controller.enabled).is_true()
	assert_bool(travel_exit.monitoring).is_true()
	assert_int(hostile.state).is_equal(Hostile.State.IDLE)
	assert_bool(npc.is_processing_unhandled_input()).is_true()
	assert_bool(pickup.is_processing_unhandled_input()).is_true()

	scene.queue_free()
	await get_tree().process_frame


## #281 G5: field names and E-prompts must not print over a fight. The FieldDebtProof pickup
## shares the Bog Wight's authored spot on test_room, so its "Loamroot Sprig" sign and its
## "LOCKED — …" prompt sat on the combatants all fight long. Combat mode hides every label
## an interactable or travel exit owns, keeps them hidden even when a range change re-shows
## the prompt mid-fight, and restores each label's own state when the fight ends.
func test_combat_mode_hides_field_labels_and_prompts_and_restores_them() -> void:
	GameState.set_flag("defeated_bog_wight", false)
	var scene: Node = (load(TEST_ROOM_SCENE) as PackedScene).instantiate()
	add_child(scene)
	await get_tree().process_frame
	var field: FieldMap = _find_field_map(scene)
	var pickup := scene.find_child("FieldDebtProof", true, false) as Pickup
	var travel_exit := scene.find_child("ReturnToDom", true, false) as TravelExit
	var npc := scene.find_child("IrisIllepah", true, false) as NPC
	var sign := pickup.get_node("Sign") as Label
	var prompt := pickup.get_node("Prompt") as Label
	prompt.visible = true  # the party stands in the pickup's range, as it does beside the wight
	var labels: Array[Label] = [sign, prompt]
	for owner_node: Node in [travel_exit, npc]:
		for label: Node in owner_node.find_children("*", "Label", true, false):
			labels.append(label as Label)
	var before: Array[Color] = []
	for label: Label in labels:
		before.append(label.self_modulate)
	assert_bool(_shows(sign)).is_true()
	assert_bool(_shows(prompt)).is_true()

	field.set_combat_mode(true)
	for label: Label in labels:
		assert_bool(_shows(label)).override_failure_message(
			"%s must not show during combat" % label.get_path()
		).is_false()
	# Range changes keep toggling `visible` during a fight; the label stays hidden regardless.
	pickup._on_body(field.player(), false)
	pickup._on_body(field.player(), true)
	assert_bool(prompt.visible).is_true()
	assert_bool(_shows(prompt)).is_false()

	field.set_combat_mode(false)
	for index: int in labels.size():
		assert_bool(labels[index].self_modulate.is_equal_approx(before[index])).is_true()
	assert_bool(_shows(sign)).is_true()
	assert_bool(_shows(prompt)).is_true()
	scene.queue_free()
	await get_tree().process_frame


## A room's own hint and a town's building names printed over fights, sliced by the sprites.
func test_every_world_label_is_drawn_over_the_props_and_leaves_for_a_fight() -> void:
	var scene: Node = (load(TEST_ROOM_SCENE) as PackedScene).instantiate()
	var painted := Label.new()
	painted.text = "TOWN HALL"
	scene.add_child(painted)
	add_child(scene)
	await get_tree().process_frame
	var field: FieldMap = _find_field_map(scene)
	assert_int(painted.z_index).override_failure_message("props slice the label").is_greater(1)
	field.set_combat_mode(true)
	assert_bool(_shows(painted)).override_failure_message("the label prints over the fight").is_false()
	field.set_combat_mode(false)
	assert_bool(_shows(painted)).is_true()
	scene.queue_free()
	await get_tree().process_frame


func test_a_world_label_freed_before_its_deferred_theming_is_skipped() -> void:
	var scene: Node = (load(TEST_ROOM_SCENE) as PackedScene).instantiate()
	add_child(scene)
	await get_tree().process_frame
	assert_object(_find_field_map(scene)).is_not_null()
	# A label that lives for less than a frame (spawn churn on a populated field) must not
	# reach the deferred theming call as a freed object: that prints an engine error.
	var kept := Label.new()
	await assert_error(func() -> void:
		var brief := Label.new()
		scene.add_child(brief)
		brief.free()
		# A label that stays gets the world face once the deferred call runs.
		scene.add_child(kept)
		await get_tree().process_frame
	).is_success()
	assert_object(kept.theme).is_not_null()
	assert_str(String(kept.theme_type_variation)).is_equal("WorldLabel")
	scene.queue_free()
	await get_tree().process_frame


func _shows(label: Label) -> bool:
	return label.is_visible_in_tree() and label.self_modulate.a > 0.0 and label.modulate.a > 0.0


func _find_field_map(scene: Node) -> FieldMap:
	return scene.find_child("FieldMap", true, false) as FieldMap


## A conversation can free a labelled node while labels are muted (the trial's aide retires the
## gate latches). The rest must still come back, and the next conversation must still mute.
func test_unmuting_survives_a_label_freed_during_the_conversation() -> void:
	var root: Node2D = auto_free((load("res://world/test_room.tscn") as PackedScene).instantiate())
	var doomed := Label.new()
	var kept := Label.new()
	root.add_child(doomed)
	root.add_child(kept)
	root.move_child(doomed, 0)
	add_child(root)
	var field := root.get_node("FieldMap") as FieldMap
	var shown := kept.self_modulate

	field.set_world_labels_muted(true)
	assert_float(kept.self_modulate.a).is_equal(0.0)
	doomed.free()
	field.set_world_labels_muted(false)

	assert_that(kept.self_modulate).is_equal(shown)
	field.set_world_labels_muted(true)
	assert_float(kept.self_modulate.a).is_equal(0.0)
	field.set_world_labels_muted(false)
	assert_that(kept.self_modulate).is_equal(shown)
