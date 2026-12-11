extends GdUnitTestSuite
## A stored Variant starts with its encoded length. A corrupt save can declare far more than the
## file holds ("this…" reads as 1,936,287,860 bytes), and FileAccess.get_var() allocates that
## before it fails: CI stalled for an hour in test_save_migration_sweep on 2026-12-06. The reader
## refuses such a payload before allocating.

var _dir := ""


func before_test() -> void:
	_dir = create_temp_dir("save_payload_guard")


func test_a_text_file_declaring_gigabytes_is_refused_before_reading() -> void:
	var path := _write_text("this is not a stored Variant")
	var file := FileAccess.open(path, FileAccess.READ)
	assert_bool(SaveGame.stored_variant_fits(file)).is_false()
	file.close()
	assert_that(SaveGame._read_payload(path)).is_null()


func test_a_truncated_payload_is_refused() -> void:
	var path := _write_var({"soul_meter": 41.0, "flags": {"a": true}})
	var bytes := FileAccess.get_file_as_bytes(path)
	var cut := FileAccess.open(path, FileAccess.WRITE)
	cut.store_buffer(bytes.slice(0, bytes.size() - 3))
	cut.close()
	assert_that(SaveGame._read_payload(path)).is_null()


func test_a_file_shorter_than_its_length_prefix_is_refused() -> void:
	var path := _write_text("ab")
	assert_that(SaveGame._read_payload(path)).is_null()


func test_a_whole_payload_still_reads() -> void:
	var path := _write_var({"soul_meter": 41.0})
	var file := FileAccess.open(path, FileAccess.READ)
	assert_bool(SaveGame.stored_variant_fits(file)).is_true()
	assert_int(file.get_position()).is_equal(0)
	file.close()
	assert_dict(SaveGame._read_payload(path) as Dictionary).is_equal({"soul_meter": 41.0})


func _write_text(text: String) -> String:
	var path := _dir.path_join("payload_%d.sav" % Time.get_ticks_usec())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return path


func _write_var(value: Variant) -> String:
	var path := _dir.path_join("payload_%d.sav" % Time.get_ticks_usec())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_var(value)
	file.close()
	return path
