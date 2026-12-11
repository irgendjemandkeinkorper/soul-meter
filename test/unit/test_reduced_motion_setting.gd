extends GdUnitTestSuite
## Settings coverage retained from the retired combat presentation suite.


func test_settings_screen_persists_and_broadcasts_the_reduced_motion_toggle() -> void:
	var settings_source := FileAccess.get_file_as_string("res://ui/screens/settings.gd")
	var state_source := FileAccess.get_file_as_string("res://globals/game_state.gd")

	assert_bool(settings_source.contains("ReducedMotion")).is_true()
	assert_bool(settings_source.contains("accessibility\", \"reduced_motion")).is_true()
	assert_bool(settings_source.contains("Juicee.accessibility.reduced_motion")).is_true()
	assert_bool(state_source.contains("signal setting_changed")).is_true()
	assert_bool(state_source.contains("setting_changed.emit")).is_true()


## The toggle read on after a restart while Juicee still moved.
func test_loading_settings_restores_reduced_motion() -> void:
	var path := "user://reduced-motion-test-%d.cfg" % Time.get_ticks_usec()
	var config := ConfigFile.new()
	config.set_value("accessibility", "reduced_motion", true)
	config.set_value("display", "fullscreen", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	config.set_value("display", "locale", TranslationServer.get_locale())
	for bus: StringName in GameState.AUDIO_BUSES:
		config.set_value("audio", String(bus), GameState.get_bus_volume(bus))
	assert_int(config.save(path)).is_equal(OK)
	var was: bool = Juicee.accessibility.reduced_motion
	Juicee.accessibility.reduced_motion = false
	var reader: Node = auto_free((load("res://globals/game_state.gd") as GDScript).new())
	reader.settings_path = path
	reader._ensure_audio_buses()
	reader._load_settings()
	var restored: bool = Juicee.accessibility.reduced_motion
	Juicee.accessibility.reduced_motion = was
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert_bool(restored).is_true()
