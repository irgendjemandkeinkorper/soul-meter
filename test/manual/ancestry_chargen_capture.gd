extends GdUnitTestSuite
## Rendered evidence for the Ancestry Inheritances in chargen and on the sheet (owner item 53,
## step 3): the Origin tab with the culture chips and the Inheritance plate for an Ash-Bound
## Kes'reth and a Marcher Vael, at 1920x1080 and 1366x768, and the character sheet's
## Inheritance section for a Vaerin. Run under Xvfb:
##   SOUL_METER_TEST_DATA_DIR=<fresh dir> bash scripts/test.sh -a test/manual/ancestry_chargen_capture.gd
## Frames land in user://qa/ancestry-chargen/*.png.

const CHARGEN_STATE_PATH := "StateChart/Root/Menus/CharacterCreation"
const OUT_DIR := "user://qa/ancestry-chargen"

var _saved_state: Dictionary


func before_test() -> void:
	_saved_state = GameState.to_dict().duplicate(true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))


func after_test() -> void:
	UIManager.close_all()
	GameState.from_dict(_saved_state)
	get_tree().root.size = Vector2i(1920, 1080)


func test_origin_tab_shows_the_culture_and_the_inheritance() -> void:
	get_tree().root.size = Vector2i(1920, 1080)
	GameFlow.send_event("start_chargen")
	await _frames(12)
	var screen := _find_chargen_screen()
	assert_object(screen).is_not_null()
	screen._random_rng.seed = 7
	screen.randomize_character()
	screen.go_to_tab(&"origin")
	screen.select_ancestry("kes-reth")
	assert_bool(screen.select_culture("ash-bound")).is_true()
	await _frames(6)
	await _capture("01-origin-ash-bound-1080")
	print("PLATE ", screen.inheritance_text())
	_assert_fits(screen)

	screen.select_ancestry("vael")
	assert_bool(screen.select_culture("marchers")).is_true()
	await _frames(4)
	await _capture("02-origin-marchers-1080")
	print("PLATE ", screen.inheritance_text())

	get_tree().root.size = Vector2i(1366, 768)
	screen.select_ancestry("kes-reth")
	assert_bool(screen.select_culture("ash-bound")).is_true()
	await _frames(8)
	await _capture("03-origin-ash-bound-1366")
	_assert_fits(screen)


func test_sheet_shows_a_vaerins_inheritance() -> void:
	var vex := PartyMember.new()
	vex.id = GameState.PROTAGONIST_ID
	vex.display_name = "Vex"
	vex.epithet = "the Unwritten"
	vex.race = "Vaerin"
	vex.ancestry_id = "vaerin"
	vex.char_class = "Mirrorblade"
	vex.class_id = "mirrorblade"
	vex.level = 2
	vex.hp = 20
	vex.max_hp = 20
	for attribute: String in DramgidSchema.ATTRIBUTE_IDS:
		vex.attributes[attribute] = 3
	AncestryKits.apply_pattern_start(vex)
	GameState.set_party([vex])
	var viewport := auto_free(SubViewport.new()) as SubViewport
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.size = Vector2i(1920, 1080)
	add_child(viewport)
	var sheet := (load("res://ui/screens/character_sheet.tscn") as PackedScene).instantiate() as Screen
	viewport.add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await get_tree().create_timer(0.25).timeout
	await _frames(4)
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw
	var path := "%s/04-sheet-vaerin-1080.png" % OUT_DIR
	assert_int(viewport.get_texture().get_image().save_png(path)).is_equal(OK)
	print("SHOT ", ProjectSettings.globalize_path(path))
	assert_object(sheet.find_child("ShelvedYears", true, false)).is_not_null()
	sheet.free()


## The culture chips and every Inheritance row sit inside the window: nothing clipped below.
## The window stretches a 1920x1080 canvas, so the visible rect is the bound at any size.
func _assert_fits(screen: CharacterCreationScreen) -> void:
	var window := get_tree().root.get_visible_rect()
	var checked: Array[Control] = []
	for culture_id: String in ["mirror-veil", "ash-bound"]:
		checked.append(screen.find_child("Culture_%s" % culture_id, true, false) as Control)
	for row: Node in (screen.find_child("Inheritance", true, false) as Node).get_children():
		if row is Control:
			checked.append(row as Control)
	for control: Control in checked:
		print("FIT %s %s inside=%s" % [control.name, control.get_global_rect(), window.encloses(control.get_global_rect())])
		assert_bool(window.encloses(control.get_global_rect())).override_failure_message(
			"%s must fit %s" % [control.name, window]
		).is_true()


func _frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().process_frame


func _capture(name: String) -> void:
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [OUT_DIR, name]
	assert_int(image.save_png(path)).is_equal(OK)
	print("SHOT ", ProjectSettings.globalize_path(path))


func _find_chargen_screen() -> CharacterCreationScreen:
	for child: Node in UIManager.get_children():
		if child is CharacterCreationScreen:
			return child as CharacterCreationScreen
	return null
