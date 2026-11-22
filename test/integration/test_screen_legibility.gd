extends GdUnitTestSuite
## Rendered audit 2026-11-22: ways the screen hid what the player needed to read.


## The focus box is drawn over the button's state, so an opaque centre hid hover, the bronze
## primary and which choice was selected; NEW GAME's label vanished under it.
func test_focus_is_a_ring_and_never_covers_the_state() -> void:
	for built: Theme in [ThemeBuilder.build(), ThemeBuilder.build_ledger()]:
		for type_name: String in built.get_stylebox_type_list():
			if not built.has_stylebox("focus", type_name):
				continue
			var ring := built.get_stylebox("focus", type_name) as StyleBoxTexture
			if ring == null:
				continue
			var region := ring.texture as AtlasTexture
			var pixels := region.atlas.get_image()
			var at := Vector2i(region.region.position)
			# The middle, and the band inside the edge that the nine-patch margins stretch.
			for inside: Vector2i in [Vector2i(32, 32), Vector2i(8, 32), Vector2i(32, 8)]:
				assert_float(pixels.get_pixelv(at + inside).a).override_failure_message(
					"%s's focus box covers its state at %s" % [type_name, inside]
				).is_equal(0.0)
		assert_bool(
			built.get_color("font_focus_color", "MainMenuPrimaryButton") == DS.TEXT_ON_METAL
		).override_failure_message("parchment on bronze is unreadable").is_true()


func test_pause_settings_and_load_cover_what_is_beneath() -> void:
	for id: String in ["pause_menu", "settings", "load_game"]:
		var screen := auto_free(
			(load("res://ui/screens/%s.tscn" % id) as PackedScene).instantiate()
		) as Screen
		add_child(screen)
		await get_tree().process_frame
		assert_str(String(screen.get_child(0).name)).override_failure_message(
			"%s has no backdrop" % id
		).is_equal("Backdrop")
		var column := screen.find_child("ScreenContent", true, false) as Control
		assert_float(column.size.x).override_failure_message(
			"%s's rows span the screen" % id
		).is_less_equal(float(DS.RAIL_W * 2) + 1.0)
		assert_float(column.get_global_rect().get_center().x).override_failure_message(
			"%s's rows are not centred" % id
		).is_equal_approx(screen.get_global_rect().get_center().x, 2.0)
		screen.hide()


func test_notices_wear_the_game_theme() -> void:
	var hud: Node = auto_free((load("res://ui/hud/field_hud.tscn") as PackedScene).instantiate())
	add_child(hud)
	await get_tree().process_frame
	assert_object((hud.get_node("ConsequenceNotices") as Control).theme).is_same(UIManager.ui_theme)


## A room's entry is behind its tall exit door in the y-sort, so the party arrived invisible.
func test_the_exit_door_fades_over_an_arriving_player() -> void:
	var room: Node = auto_free(
		(load("res://world/interiors/town_hall.tscn") as PackedScene).instantiate()
	)
	add_child(room)
	for frame: int in 24:
		await get_tree().physics_frame
	var door := room.find_child("ExitDoor", true, false).get_node("DoorSprite") as Sprite2D
	assert_float(door.modulate.a).is_equal_approx(DS.FACADE_OCCLUDED_ALPHA, 0.01)


## The charge-time forecast lists one fighter several times; only the turn being taken is active.
func test_the_turn_strip_marks_only_the_turn_being_taken() -> void:
	var strip: CTTimelineRegion = auto_free(
		(load("res://ui/hud/regions/ct_timeline/ct_timeline_region.tscn") as PackedScene).instantiate()
	)
	add_child(strip)
	var order: Array[Dictionary] = []
	for id: String in ["vex", "warden", "vex", "vex"]:
		order.append({"actor_id": StringName(id), "display_name": id, "charge": 100})
	strip._snapshot_order = order
	strip._active_id = &"vex"
	strip.refresh()
	var marked: Array[bool] = []
	for index: int in order.size():
		marked.append(strip.marker_is_active(index))
	assert_array(marked).contains_exactly([true, false, false, false])


## The likenesses are 2:3 and the frame is wide, so a centred cover crop cut off every head.
func test_the_register_shows_the_head_of_the_likeness() -> void:
	var screen: CharacterCreationScreen = auto_free(
		(load("res://ui/screens/character_creation.tscn") as PackedScene).instantiate()
	)
	add_child(screen)
	await get_tree().process_frame
	var shown := (screen.find_child("Likeness", true, false) as TextureRect).texture
	var crop := shown as AtlasTexture
	assert_object(crop).override_failure_message("the likeness is centre-cropped").is_not_null()
	if crop == null:
		return
	assert_float(crop.region.position.y).is_equal(0.0)
	assert_float(crop.region.size.y).is_less(float(crop.atlas.get_height()))
