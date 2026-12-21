extends GdUnitTestSuite
## Rendered evidence for #726 (character build) at the 1920×1080 design frame: the chargen ORIGIN
## tab with two traits and the free tag, and the sheet's level-2 pick with CLASS beside GENERAL
## and a dimmed general perk. Frames go to user://qa/; copy them into docs/qa/.

var _state_before: Dictionary


func before_test() -> void:
	UIManager.close_all()
	_state_before = GameState.to_dict().duplicate(true)
	Battle.controller = null
	Battle.ended = true


func after_test() -> void:
	UIManager.close_all()
	GameState.from_dict(_state_before)


func test_capture_origin_traits_and_free_tag() -> void:
	var viewport := _viewport()
	var screen := (load("res://ui/screens/character_creation.tscn") as PackedScene).instantiate() as CharacterCreationScreen
	screen.theme = ThemeBuilder.build()
	viewport.add_child(screen)
	await get_tree().process_frame
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	(screen.find_child("Tab_origin", true, false) as Button).pressed.emit()
	screen.select_background("verlossen-miner")
	screen.toggle_trait(CharacterTraits.LEAN_YEARS)
	screen.toggle_trait(CharacterTraits.HEAVY_HAND)
	screen.select_free_tag("keen")
	screen.set_display_name("Sera")
	for _frame: int in 6:
		await get_tree().process_frame
	var chips := screen.find_child("TraitChips", true, false) as Control
	var tag := screen.find_child("FreeTag", true, false) as Control
	assert_bool(chips.is_visible_in_tree()).is_true()
	assert_bool(tag.is_visible_in_tree()).is_true()
	assert_bool(screen.get_global_rect().encloses(chips.get_global_rect())).is_true()
	assert_bool(screen.get_global_rect().encloses(tag.get_global_rect())).is_true()
	await _save(viewport, "user://qa/726-chargen-origin-traits-tag-1920.png")


func test_capture_level_two_pick_class_or_general() -> void:
	var vex := PartyMember.new()
	vex.id = GameState.PROTAGONIST_ID
	vex.display_name = "Vex"
	vex.epithet = "the Unwritten"
	vex.race = "Human"
	vex.class_id = "mirrorblade"
	vex.char_class = "Mirrorblade"
	vex.background = "verlossen-miner"
	vex.level = 2
	vex.hp = 24
	vex.max_hp = 24
	vex.attributes = {"doctrine": 4, "reason": 3, "alacrity": 4, "muster": 3, "grit": 3, "intuition": 3, "decorum": 2}
	vex.traits = PackedStringArray([CharacterTraits.LEAN_YEARS, CharacterTraits.HEAVY_HAND])
	vex.tagged_skills = PackedStringArray(["strain", "wayfinding", "keen"])
	GameState.party = [vex]
	var viewport := _viewport()
	var sheet := (load("res://ui/screens/character_sheet.tscn") as PackedScene).instantiate() as Control
	sheet.theme = ThemeBuilder.build()
	viewport.add_child(sheet)
	await get_tree().process_frame
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for _frame: int in 6:
		await get_tree().process_frame
	var pick := sheet.find_child("PerkPick", true, false) as Control
	assert_object(pick).is_not_null()
	var dimmed := sheet.find_child("Perk_%s" % GeneralPerks.HARD_TO_KILL, true, false) as Button
	assert_bool(dimmed.disabled).is_true()
	assert_bool(sheet.get_global_rect().encloses(dimmed.get_global_rect())).override_failure_message(
		"the dimmed perk is on screen").is_true()
	var reason := sheet.find_child("Refusal_%s" % GeneralPerks.HARD_TO_KILL, true, false) as Label
	assert_str(reason.theme_type_variation).is_equal("PerkRequirementLabel")
	await _save(viewport, "user://qa/726-sheet-perk-pick-1920.png")
	# The same page scrolled to its end: nothing at the bottom of the panel may be cut off.
	var scroll := sheet.find_child("SheetColumn", true, false).get_parent() as ScrollContainer
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	for _frame: int in 4:
		await get_tree().process_frame
	var column := sheet.find_child("SheetColumn", true, false) as Control
	var last := column.get_child(column.get_child_count() - 1) as Control
	var shown := scroll.get_global_rect()
	assert_float(last.get_global_rect().end.y).override_failure_message(
		"the last block ends inside the scroll panel").is_less_equal(shown.end.y + 0.5)
	await _save(viewport, "user://qa/726-sheet-scrolled-to-end-1920.png")


func _viewport() -> SubViewport:
	var viewport := auto_free(SubViewport.new()) as SubViewport
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.size = Vector2i(1920, 1080)
	add_child(viewport)
	return viewport


func _save(viewport: SubViewport, path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://qa"))
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw
	assert_int(viewport.get_texture().get_image().save_png(path)).is_equal(OK)
	print("CAPTURE %s" % ProjectSettings.globalize_path(path))
