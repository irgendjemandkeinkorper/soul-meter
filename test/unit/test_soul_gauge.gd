extends GdUnitTestSuite


func test_condition_bands_cover_the_full_gauge() -> void:
	assert_str(SoulGauge.condition_for(100.0)).is_equal("bright")
	assert_str(SoulGauge.condition_for(75.0)).is_equal("bright")
	assert_str(SoulGauge.condition_for(74.9)).is_equal("whole")
	assert_str(SoulGauge.condition_for(50.0)).is_equal("whole")
	assert_str(SoulGauge.condition_for(49.9)).is_equal("frayed")
	assert_str(SoulGauge.condition_for(25.0)).is_equal("frayed")
	assert_str(SoulGauge.condition_for(24.9)).is_equal("guttering")
	assert_str(SoulGauge.condition_for(0.1)).is_equal("guttering")
	assert_str(SoulGauge.condition_for(0.0)).is_equal("husked")


func test_condition_clamps_values_outside_the_gauge_range() -> void:
	assert_str(SoulGauge.condition_for(140.0)).is_equal("bright")
	assert_str(SoulGauge.condition_for(-10.0)).is_equal("husked")


func test_every_condition_has_diegetic_explanation() -> void:
	for condition in ["bright", "whole", "frayed", "guttering", "husked"]:
		assert_str(SoulGauge.condition_description(condition)).is_not_empty()


## Owner item 73b (2026-12-11): a screen opened while no game runs (from the title, or in
## character creation) shows no Gauge; a screen opened in a game shows it.
func test_a_screen_shows_the_gauge_only_while_a_game_is_in_progress() -> void:
	var runner := scene_runner("res://ui/screens/settings.tscn")
	await runner.simulate_frames(2)
	var screen := runner.scene() as Screen
	var bar := screen.shell_hud_bar
	var gauge := bar.get_child(bar.get_child_count() - 1) as Control
	assert_str(gauge.scene_file_path).is_equal("res://ui/hud/soul_gauge.tscn")
	assert_bool(gauge.visible).is_equal(GameFlow.game_in_progress())
	if not GameFlow.game_in_progress():
		assert_bool(gauge.visible).override_failure_message(
			"no game is running, so the Gauge must not show"
		).is_false()
