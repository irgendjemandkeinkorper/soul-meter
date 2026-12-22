extends SceneTree
## Proves an exported pack carries every dialogue the repo ships. Run by
## `scripts/build_playtest.sh` and the CI Windows packaging job against the exported pack:
##
##   SOUL_METER_PACK_PROBE_LIST=/abs/list.txt \
##   godot --headless --main-pack SoulMeter.pck -s /abs/path/tools/playtest_pack_probe.gd
##
## Run it from an EMPTY working directory: with a `project.godot` in the current directory, `res://`
## resolves against that project instead of the pack and every check passes falsely.
##
## The list holds one repo-relative path per line (`dialogue/council_elder.dialogue`). A release
## export without the Dialogue Manager importer (`--recovery-mode` disables editor plugins) drops
## every `.dialogue` resource and the game still boots to its menu, so a boot smoke cannot see it.
## That shipped in the CI Windows artifact until 2026-11-20.
##
## It also checks what Godot 4.7.1's text-to-binary export conversion loses (#711): kits up to
## `bd62b6e4` started a tester outside the Lower Trial Hall's walls, opened fights with no command
## to press, and let no Dom side quest resolve. `project.godot` keeps that conversion off
## (`editor/export/convert_text_resources_to_binary=false`).
##
## Expected noise after the PACK PROBE line: Godot still loads `run/main_scene` in `-s` mode,
## without the autoload members it references, so it logs parse errors for `main_menu.gd`
## (`LOAD_GAME`, `SETTINGS`, sometimes `Screen`). Only the PACK PROBE line and the exit status
## count. A real boot of the same pack (`--main-pack ... --quit-after 300`) parses the menu cleanly.

const LIST_ENV := "SOUL_METER_PACK_PROBE_LIST"


func _init() -> void:
	var list_path := OS.get_environment(LIST_ENV)
	if list_path.is_empty() or not FileAccess.file_exists(list_path):
		print("PACK PROBE: %s must name an existing list file" % LIST_ENV)
		quit(2)
		return
	var expected := PackedStringArray()
	for line: String in FileAccess.get_file_as_string(list_path).split("\n", false):
		var relative := line.strip_edges()
		if not relative.is_empty():
			expected.append(relative)
	var missing := PackedStringArray()
	for relative: String in expected:
		var path := "res://" + relative
		var resource: Resource = load(path) if ResourceLoader.exists(path) else null
		if resource == null:
			missing.append(relative)
	print("PACK PROBE: %d/%d expected resources load" % [expected.size() - missing.size(), expected.size()])
	for relative: String in missing:
		print("PACK PROBE: missing %s" % relative)
	var lost := _lost_in_conversion()
	for line: String in lost:
		print("PACK PROBE: lost %s" % line)
	quit(0 if missing.is_empty() and lost.is_empty() and not expected.is_empty() else 1)


## One sample of each kind of authored data the conversion drops, for the ones that are missing.
func _lost_in_conversion() -> PackedStringArray:
	var lost := PackedStringArray()
	# Converted resources are listed as `<name>.tres.remap`; the command catalog scans for `.tres`.
	var commands := 0
	for file_name: String in DirAccess.get_files_at("res://data/combat/actions"):
		if file_name.get_extension() == "tres":
			commands += 1
	if commands == 0:
		lost.append("every combat command (data/combat/actions)")
	# A script's packed-array values come out empty.
	var quest := load("res://quests/dom_rainbound_register.tres") as Resource
	if quest == null or (quest.get("outcome_ids") as PackedStringArray).is_empty():
		lost.append("the outcomes of quests/dom_rainbound_register.tres")
	# Changes to the children of an instanced scene are dropped.
	var hall := (load("res://world/interiors/lower_trial_hall.tscn") as PackedScene).get_state()
	var places_player := false
	for index: int in hall.get_node_count():
		if hall.get_node_path(index) == ^"./Room/Player":
			places_player = true
	if not places_player:
		lost.append("the player's place in world/interiors/lower_trial_hall.tscn")
	return lost
