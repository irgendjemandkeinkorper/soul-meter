extends GdUnitTestSuite
## P2.4 (#597) acceptance: Soul has one public write path. Game code writes the Gauge only
## through `GameState.set_soul_meter_with_cause()`, so every Soul-log row names its cause. A
## direct assignment or a call to the cause-less legacy setter is an unattributed write and fails
## here, whatever directory or dialogue file it is in.

const SCANNED_ROOTS: PackedStringArray = [
	"res://globals", "res://ui", "res://world", "res://actors", "res://weftlumin", "res://dev",
	"res://tools", "res://dialogue",
]
## GameState owns the property and its setter.
const OWNER_SCRIPT := "res://globals/game_state.gd"


func test_game_code_writes_soul_only_through_the_attributed_path() -> void:
	var assignment := RegEx.create_from_string("\\bsoul_meter\\s*[-+*/]?=(?!=)")
	var legacy_call := RegEx.create_from_string("\\bset_soul_meter\\s*\\(")
	var offenders: PackedStringArray = []
	var scanned := 0
	for root: String in SCANNED_ROOTS:
		for path: String in _source_files(root):
			if path == OWNER_SCRIPT:
				continue
			scanned += 1
			var lines := FileAccess.get_file_as_string(path).split("\n")
			for i: int in lines.size():
				var code := lines[i].split("#")[0] if path.ends_with(".gd") else lines[i]
				if assignment.search(code) != null or legacy_call.search(code) != null:
					offenders.append("%s:%d: %s" % [path, i + 1, lines[i].strip_edges()])
	assert_int(scanned).is_greater(100)
	assert_array(offenders).override_failure_message(
		"Unattributed Soul writes:\n" + "\n".join(offenders)
	).is_empty()


func _source_files(root: String) -> PackedStringArray:
	var found: PackedStringArray = []
	var dir := DirAccess.open(root)
	if dir == null:
		return found
	for file_name: String in dir.get_files():
		if file_name.ends_with(".gd") or file_name.ends_with(".dialogue"):
			found.append(root.path_join(file_name))
	for sub: String in dir.get_directories():
		if not sub.begins_with("."):
			found.append_array(_source_files(root.path_join(sub)))
	return found
