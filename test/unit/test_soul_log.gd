extends GdUnitTestSuite
## P2.4 (#597): the append-only Soul log at the single Soul mutation seam. P1.1 built it as an
## in-memory trace; it is now saved, restored whole on load and uncapped.

var _state_before: Dictionary = {}
var _emitted: Array[Dictionary] = []


func before_test() -> void:
	_state_before = GameState.to_dict()
	GameState.flags.erase(GameState.HUSKED_FLAG)
	GameState.flags.erase(GameState.HUSKED_RECOVERY_CEILING_FLAG)
	GameState.set_soul_meter_with_cause(50.0, "test:setup")
	GameState.soul_lowest = 50.0
	GameState.clear_soul_log()
	_emitted.clear()
	GameState.soul_logged.connect(_on_soul_logged)


func after_test() -> void:
	GameState.soul_logged.disconnect(_on_soul_logged)
	GameState.from_dict(_state_before)
	GameState.clear_soul_log()


func _on_soul_logged(entry: Dictionary) -> void:
	# The signal must expose an entry that is already in the trace.
	assert_dict(GameState.soul_log_entries().back()).is_equal(entry)
	_emitted.append(entry)


func test_normal_change_has_the_complete_typed_entry_and_existing_band() -> void:
	GameState.set_soul_meter_with_cause(44.0, "dialogue:iris_illepah:loam_memory")

	var expected: Dictionary = {
		"index": 1,
		"cause": "dialogue:iris_illepah:loam_memory",
		"requested": 44.0,
		"before": 50.0,
		"after": 44.0,
		"changed": true,
		"clamped": false,
		"ceiling": 100.0,
		"husked_before": false,
		"husked_after": false,
		"band_id": "frayed",
	}
	var entries := GameState.soul_log_entries()
	assert_int(entries.size()).is_equal(1)
	assert_dict(entries[0]).is_equal(expected)
	for key: String in expected:
		assert_int(typeof(entries[0][key])).is_equal(typeof(expected[key]))
	assert_float(float(entries[0]["after"])).is_equal(GameState.soul_meter)


func test_direct_property_and_legacy_setter_are_unattributed() -> void:
	GameState.set_soul_meter_with_cause(45.0, "test:attributed")
	GameState.soul_meter = 40.0
	GameState.set_soul_meter(35.0)

	var entries := GameState.soul_log_entries()
	assert_int(entries.size()).is_equal(3)
	assert_str(entries[0]["cause"]).is_equal("test:attributed")
	assert_str(entries[1]["cause"]).is_equal("unattributed")
	assert_str(entries[2]["cause"]).is_equal("unattributed")


func test_no_op_creates_no_entry_or_signal_and_consumes_the_cause() -> void:
	GameState.set_soul_meter_with_cause(50.0, "test:no_op")
	GameState.soul_meter = 50.0
	assert_array(GameState.soul_log_entries()).is_empty()
	assert_array(_emitted).is_empty()

	GameState.soul_meter = 49.0
	assert_int(GameState.soul_log_entries().size()).is_equal(1)
	assert_str(GameState.soul_log_entries()[0]["cause"]).is_equal("unattributed")


func test_husking_recovery_and_ceiling_block_record_transitions_and_applied_ceiling() -> void:
	GameState.set_soul_meter_with_cause(0.0, "test:husk")
	GameState.set_soul_meter_with_cause(80.0, "test:recover")
	GameState.set_soul_meter_with_cause(80.0, "test:blocked_recovery")

	var entries := GameState.soul_log_entries()
	assert_int(entries.size()).is_equal(3)
	assert_bool(entries[0]["husked_before"]).is_false()
	assert_bool(entries[0]["husked_after"]).is_true()
	assert_bool(entries[0]["changed"]).is_true()
	assert_bool(entries[0]["clamped"]).is_false()
	assert_float(entries[0]["ceiling"]).is_equal(100.0)
	assert_str(entries[0]["band_id"]).is_equal("husked")
	assert_bool(entries[1]["husked_before"]).is_true()
	assert_bool(entries[1]["husked_after"]).is_false()
	assert_bool(entries[1]["changed"]).is_true()
	assert_bool(entries[1]["clamped"]).is_true()
	assert_float(entries[1]["before"]).is_equal(0.0)
	assert_float(entries[1]["requested"]).is_equal(80.0)
	assert_float(entries[1]["after"]).is_equal(25.0)
	assert_float(entries[1]["ceiling"]).is_equal(25.0)
	assert_bool(entries[2]["changed"]).is_false()
	assert_bool(entries[2]["clamped"]).is_true()
	assert_bool(entries[2]["husked_before"]).is_false()
	assert_bool(entries[2]["husked_after"]).is_false()
	assert_float(entries[2]["before"]).is_equal(25.0)
	assert_float(entries[2]["after"]).is_equal(GameState.soul_meter)
	assert_float(entries[2]["ceiling"]).is_equal(25.0)


func test_upper_and_lower_bounds_trace_changes_and_fully_blocked_requests() -> void:
	GameState.set_soul_meter_with_cause(120.0, "test:upper")
	GameState.set_soul_meter_with_cause(120.0, "test:upper_blocked")
	GameState.set_soul_meter_with_cause(-5.0, "test:lower")
	GameState.set_soul_meter_with_cause(-5.0, "test:lower_blocked")

	var entries := GameState.soul_log_entries()
	assert_int(entries.size()).is_equal(4)
	assert_float(entries[0]["before"]).is_equal(50.0)
	assert_float(entries[0]["after"]).is_equal(100.0)
	assert_float(entries[0]["requested"]).is_equal(120.0)
	assert_float(entries[2]["before"]).is_equal(100.0)
	assert_float(entries[2]["after"]).is_equal(0.0)
	assert_float(entries[2]["requested"]).is_equal(-5.0)
	for i: int in entries.size():
		assert_bool(entries[i]["clamped"]).is_true()
		assert_bool(entries[i]["changed"]).is_equal(i % 2 == 0)
	assert_bool(entries[2]["husked_after"]).is_true()
	assert_bool(entries[3]["husked_before"]).is_true()
	assert_bool(entries[3]["husked_after"]).is_true()
	GameState.soul_meter = 0.0
	assert_int(GameState.soul_log_entries().size()).is_equal(4)


func test_log_keeps_every_row_in_order_past_the_old_trace_limit() -> void:
	# The P1.1 trace dropped rows past 512. A chapter's log must lose none.
	for i: int in 600:
		GameState.set_soul_meter_with_cause(40.0 + float(i % 2), "test:limit:%d" % i)

	var entries := GameState.soul_log_entries()
	assert_int(entries.size()).is_equal(600)
	for i: int in entries.size():
		assert_int(entries[i]["index"]).is_equal(i + 1)
		assert_str(entries[i]["cause"]).is_equal("test:limit:%d" % i)


func test_save_round_trip_restores_the_log_and_a_load_is_not_an_entry() -> void:
	GameState.set_soul_meter_with_cause(60.0, "test:saved")
	var saved := GameState.to_dict()
	var saved_bytes := var_to_bytes(saved)
	var saved_log := GameState.soul_log_entries()
	assert_array(saved["soul_log"] as Array).is_equal(saved_log)
	GameState.set_soul_meter_with_cause(70.0, "test:unsaved")

	assert_bool(GameState.from_dict(saved)).is_true()
	assert_float(GameState.soul_meter).is_equal(60.0)
	assert_array(GameState.soul_log_entries()).is_equal(saved_log)
	assert_bool(var_to_bytes(GameState.to_dict()) == saved_bytes).is_true()
	assert_bool(var_to_bytes(saved) == saved_bytes).is_true()
	# The next write continues the saved numbering.
	GameState.set_soul_meter_with_cause(55.0, "test:after_load")
	assert_int(GameState.soul_log_entries().back()["index"]).is_equal(saved_log.size() + 1)


func test_a_save_from_before_the_log_loads_with_an_empty_one() -> void:
	GameState.set_soul_meter_with_cause(60.0, "test:old_run")
	var legacy := GameState.to_dict()
	legacy.erase("soul_log")

	assert_bool(GameState.from_dict(legacy)).is_true()
	assert_float(GameState.soul_meter).is_equal(60.0)
	assert_array(GameState.soul_log_entries()).is_empty()
	GameState.set_soul_meter_with_cause(52.0, "test:first_after_load")
	assert_int(GameState.soul_log_entries()[0]["index"]).is_equal(1)


func test_a_load_skips_malformed_and_reordering_rows_and_keeps_the_rest() -> void:
	GameState.set_soul_meter_with_cause(45.0, "test:one")
	GameState.set_soul_meter_with_cause(40.0, "test:two")
	var saved := GameState.to_dict()
	var rows: Array = saved["soul_log"]
	var forged: Array = [rows[0], "not a row", {"cause": "no index"}, rows[0], rows[1]]
	saved["soul_log"] = forged

	assert_bool(GameState.from_dict(saved)).is_true()
	var entries := GameState.soul_log_entries()
	assert_int(entries.size()).is_equal(2)
	assert_str(entries[0]["cause"]).is_equal("test:one")
	assert_str(entries[1]["cause"]).is_equal("test:two")


func test_trace_reads_and_signal_payloads_cannot_mutate_retained_entries() -> void:
	GameState.set_soul_meter_with_cause(40.0, "test:original")
	var entries := GameState.soul_log_entries()
	entries[0]["cause"] = "changed:copy"
	entries.clear()
	_emitted[0]["cause"] = "changed:signal"

	assert_int(GameState.soul_log_entries().size()).is_equal(1)
	assert_str(GameState.soul_log_entries()[0]["cause"]).is_equal("test:original")


func test_clear_resets_indices_and_the_saved_log_only() -> void:
	GameState.set_soul_meter_with_cause(0.0, "test:husk")
	var state_before := GameState.to_dict()
	GameState.clear_soul_log()

	assert_array(GameState.soul_log_entries()).is_empty()
	var state_after := GameState.to_dict()
	assert_array(state_after["soul_log"] as Array).is_empty()
	state_before.erase("soul_log")
	state_after.erase("soul_log")
	assert_bool(var_to_bytes(state_after) == var_to_bytes(state_before)).is_true()
	assert_int(_emitted.size()).is_equal(1)
	GameState.set_soul_meter_with_cause(5.0, "test:after_clear")
	assert_int(GameState.soul_log_entries()[0]["index"]).is_equal(1)


func test_signal_fires_once_per_change_or_blocked_clamp_and_never_per_no_op() -> void:
	GameState.set_soul_meter_with_cause(40.0, "test:change")
	GameState.set_soul_meter_with_cause(40.0, "test:no_op")
	GameState.set_soul_meter_with_cause(0.0, "test:husk")
	GameState.set_soul_meter_with_cause(100.0, "test:recovery")
	GameState.set_soul_meter_with_cause(100.0, "test:blocked")

	assert_int(_emitted.size()).is_equal(4)
	assert_array(_emitted).is_equal(GameState.soul_log_entries())


func test_existing_gauge_band_identifiers_are_unchanged_at_boundaries() -> void:
	for sample: Dictionary in [
		{"value": 100.0, "id": "bright"}, {"value": 75.0, "id": "bright"},
		{"value": 74.0, "id": "whole"}, {"value": 50.0, "id": "whole"},
		{"value": 49.0, "id": "frayed"}, {"value": 25.0, "id": "frayed"},
		{"value": 24.0, "id": "guttering"}, {"value": 0.0, "id": "husked"},
	]:
		GameState.set_soul_meter_with_cause(sample["value"], "test:band")
		assert_str(GameState.soul_log_entries().back()["band_id"]).is_equal(sample["id"])
		assert_str(SoulGauge.condition_for(sample["value"])).is_equal(sample["id"])


func test_rows_are_written_in_the_save_key_order() -> void:
	GameState.set_soul_meter_with_cause(45.0, "test:order")
	var row: Dictionary = GameState.soul_log_entries()[0]
	assert_array(Array(row.keys())).is_equal(Array(SoulLog.ROW_KEYS))
	assert_dict(SoulLog.normalize_row(row)).is_equal(row)
