extends Node
## #711 rehearsal: a READ-ONLY window into the exported game, for `rehearse.py`.
## It answers "what is on screen and where" over a localhost socket. It has no command that
## clicks, moves, teleports, sets a flag, submits an action or calls a game verb: every input
## the game receives in the rehearsal comes from the X server (XTEST), as a real mouse and
## keyboard would send it.
##
## Loaded into the exported build by an `override.cfg` beside the executable (an extra autoload);
## the executable and the .pck stay byte-identical to the kit. Release builds only; nothing in
## the game refers to this file.

const PORT_ENV := "SOUL_METER_T6_PROBE_PORT"

var _server := TCPServer.new()
var _peers: Array[Dictionary] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var port := int(OS.get_environment(PORT_ENV))
	if port <= 0:
		return
	print("T6-PROBE: listening %s" % error_string(_server.listen(port, "127.0.0.1")))


func _process(_delta: float) -> void:
	if not _server.is_listening():
		return
	while _server.is_connection_available():
		_peers.append({"peer": _server.take_connection(), "buffer": ""})
	for row: Dictionary in _peers.duplicate():
		var peer := row["peer"] as StreamPeerTCP
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_peers.erase(row)
			continue
		if peer.get_available_bytes() > 0:
			row["buffer"] = str(row["buffer"]) + peer.get_utf8_string(peer.get_available_bytes())
		while str(row["buffer"]).contains("\n"):
			var line := str(row["buffer"]).get_slice("\n", 0)
			row["buffer"] = str(row["buffer"]).substr(line.length() + 1)
			var request: Variant = JSON.parse_string(line)
			var answer := _answer(request if request is Dictionary else {})
			peer.put_data((JSON.stringify(answer) + "\n").to_utf8_buffer())


func _answer(request: Dictionary) -> Dictionary:
	match str(request.get("q", "")):
		"state":
			return _state()
		"ui":
			return {"controls": _controls(), "labels": _labels()}
		"world":
			return _world()
		"path":
			return _path(Vector2(float(request["x"]), float(request["y"])))
		"hover":
			var hovered := get_tree().root.gui_get_hovered_control()
			return {
				"control": str(hovered.get_path()) if hovered != null else "",
				"mouse": _pair(get_tree().root.get_mouse_position()),
			}
		"flags":
			var values := {}
			for flag: Variant in request.get("names", []):
				values[str(flag)] = GameState.flag_is_true(str(flag))
			return values
		"battle":
			return _battle()
	return {"error": "unknown query"}


# --- what screen is up ---------------------------------------------------------------------------

func _state() -> Dictionary:
	var scene := get_tree().current_scene
	var screens: Array[String] = []
	for screen: Control in UIManager._stack:
		screens.append(screen.scene_file_path.get_file())
	var chart: Array[String] = []
	for state_name: String in ["Active", "Paused", "Battle", "Loading", "ChapterComplete"]:
		var state := GameFlow.get_node_or_null("StateChart/Root/Playing/%s" % state_name)
		if state != null and bool(state.get("active")):
			chart.append(state_name)
	var party: Array[Dictionary] = []
	for member: PartyMember in GameState.party:
		party.append({"name": member.display_name, "hp": member.hp, "max_hp": member.max_hp})
	var player := _player()
	return {
		"ticks_msec": Time.get_ticks_msec(),
		"fps": Engine.get_frames_per_second(),
		"scene": scene.scene_file_path.get_file() if scene != null else "",
		"loading": GameFlow._waiting_for_level,
		"screens": screens,
		"chart": chart,
		"paused": get_tree().paused,
		"balloon": _balloon() != null,
		"reward": UIManager._reward_reveal != null and UIManager._reward_reveal.visible,
		"battle_active": Battle.session_active,
		"battle_ended": Battle.ended,
		"party": party,
		"gp": GameState.gp,
		"soul": GameState.soul_meter,
		"renown": Renown.reputation(),
		"rennen": Reputation.standing("rennen"),
		"flags": {
			"tutorial": str(GameState.get_flag("tutorial_gauntlet_complete", "")),
			"register": str(GameState.get_flag("dom_rainbound_register_resolution", "")),
			"muster": str(GameState.get_flag("dorthkor_muster_outcome", "")),
			"commissioned": str(GameState.get_flag("chapter_dorthkor_commissioned", "")),
			"vanguard": str(GameState.get_flag("defeated_breach_hound", "")),
		},
		"objective": ChapterOneProgress.Stage.keys()[ChapterOneProgress.current_stage()],
		"player": _pair(player.global_position) if player != null else [],
		"ng_plus": NGPlus.is_active(SaveGame.ng_plus),
		"window": _pair(Vector2(get_tree().root.size)),
	}


func _balloon() -> Node:
	for node: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var script := node.get_script() as Script
		if script != null and script.resource_path.trim_suffix("c").ends_with("ui/dialogue/dialogue_balloon.gd") \
				and not node.is_queued_for_deletion():
			return node
	return null


# --- what a mouse could press --------------------------------------------------------------------

func _controls() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for node: Node in get_tree().root.find_children("*", "Control", true, false):
		var control := node as Control
		var choice := control.has_signal(&"pressed") and control.focus_mode != Control.FOCUS_NONE
		if not (control is BaseButton or control is LineEdit or choice) or not control.is_visible_in_tree():
			continue
		var rect := _screen_rect(control)
		rows.append({
			"name": str(control.name),
			"path": str(control.get_path()),
			"type": control.get_class(),
			"text": _text_of(control),
			"disabled": bool(control.get("disabled")) if "disabled" in control else false,
			"on": bool(control.get("button_pressed")) if control is BaseButton else false,
			"rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y],
			"scroll": _scroll_rect(control),
		})
	return rows


## The control's rect in window pixels, cut to what its clipping ancestors leave visible.
func _screen_rect(control: Control) -> Rect2:
	var rect := _to_window(control) * Rect2(Vector2.ZERO, control.size)
	var parent := control.get_parent()
	while parent is Control:
		var box := parent as Control
		if box.clip_contents or box is ScrollContainer:
			rect = rect.intersection(_to_window(box) * Rect2(Vector2.ZERO, box.size))
		parent = parent.get_parent()
	return rect.intersection(Rect2(Vector2.ZERO, Vector2(get_tree().root.size)))


## Control space to window pixels: the canvas stretch, plus the offset of an embedded dialog.
func _to_window(control: Control) -> Transform2D:
	var root := get_tree().root
	var place := control.get_global_transform_with_canvas()
	var holder := control.get_window()
	if holder != root:
		place = Transform2D(0.0, Vector2(holder.position)) * holder.get_final_transform() * place
	return root.get_final_transform() * place


## The nearest scrolling ancestor's rect and where the control sits against it, for the wheel.
func _scroll_rect(control: Control) -> Array:
	var parent := control.get_parent()
	while parent is Control:
		if parent is ScrollContainer:
			var box := parent as ScrollContainer
			var rect := _to_window(box) * Rect2(Vector2.ZERO, box.size)
			var own := _to_window(control) * Rect2(Vector2.ZERO, control.size)
			return [rect.position.x, rect.position.y, rect.size.x, rect.size.y, own.get_center().y]
		parent = parent.get_parent()
	return []


func _text_of(control: Control) -> String:
	var parts := PackedStringArray()
	if "text" in control and not str(control.get("text")).is_empty():
		parts.append(str(control.get("text")))
	for label: Label in control.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and not label.text.is_empty():
			parts.append(label.text)
	return " | ".join(parts)


func _labels() -> Array[String]:
	var texts: Array[String] = []
	for node: Node in get_tree().root.find_children("*", "Control", true, false):
		if not (node as Control).is_visible_in_tree():
			continue
		if node is Label and not (node as Label).text.is_empty():
			texts.append((node as Label).text)
		elif node is RichTextLabel and not (node as RichTextLabel).get_parsed_text().strip_edges().is_empty():
			texts.append((node as RichTextLabel).get_parsed_text().strip_edges())
	return texts


# --- the field -----------------------------------------------------------------------------------

func _player() -> Node2D:
	var scene := get_tree().current_scene
	return scene.find_child("Player", true, false) as Node2D if scene != null else null


func _world() -> Dictionary:
	var scene := get_tree().current_scene
	var rows: Array[Dictionary] = []
	if scene == null:
		return {"things": rows}
	for node: Node in scene.find_children("*", "Node2D", true, false):
		var script := node.get_script() as Script
		var kind := String(script.get_global_name()) if script != null else ""
		if not (kind in ["NPC", "TravelExit", "BuildingDoor", "TavernDoor", "Hostile"] or node is Area2D):
			continue
		var thing := node as Node2D
		var row := {
			"name": str(node.name), "kind": kind, "at": _pair(thing.global_position),
			"npc_id": str(node.get("npc_id")) if "npc_id" in node else "",
			"meta_id": str(node.get_meta(&"npc_id", "")), "visible": thing.is_visible_in_tree(),
			"in_range": bool(node.get("_player_in_range")) if "_player_in_range" in node else false,
			"screen": _pair(_to_screen(thing.global_position)),
		}
		if node.has_method("_is_unlocked"):
			row["unlocked"] = bool(node.call("_is_unlocked"))
		if kind == "Hostile":
			row["state"] = int(node.get("state"))
		rows.append(row)
	var player := _player()
	var focused := InteractionFocus._focused()
	return {
		"things": rows,
		"focus": str(focused.name) if focused != null else "",
		"player": _pair(player.global_position) if player != null else [],
		"player_screen": _pair(_to_screen(player.global_position)) if player != null else [],
	}


## The walkable route from the player to a point, as the game's own grid reads it now, with each
## step's place in the window. Reads only: the walk itself is the driver's mouse click.
func _path(to: Vector2) -> Dictionary:
	var player := _player()
	if player == null:
		return {"path": []}
	var grid: IsoGrid = (player.get_node("ClickMoveController") as ClickMoveController).get_iso_grid()
	if grid == null:
		return {"path": [], "grid": false}
	var goal := grid.world_to_cell(to)
	var best := to
	if grid.is_blocked_for(goal, player):
		# The nearest open ground to the goal that a route reaches, as a person would pick.
		var found := false
		for radius: int in range(1, 13):
			var ring: Array = HexMath.ring(goal, radius) if grid.hex_mode else []
			ring.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
				return grid.cell_to_world(a).distance_to(player.global_position) < grid.cell_to_world(b).distance_to(player.global_position)
			)
			for cell: Vector2i in ring:
				if grid.is_blocked_for(cell, player):
					continue
				if not grid.path_world(player.global_position, grid.cell_to_world(cell), player).is_empty():
					best = grid.cell_to_world(cell)
					found = true
					break
			if found:
				break
	var steps: Array = []
	for point: Vector2 in grid.path_world(player.global_position, best, player):
		var screen := _to_screen(point)
		steps.append([point.x, point.y, screen.x, screen.y])
	return {"path": steps, "goal": _pair(best), "walking": (player.get_node("ClickMoveController") as ClickMoveController).has_path()}


func _to_screen(world: Vector2) -> Vector2:
	var root := get_tree().root
	return root.get_final_transform() * (root.get_canvas_transform() * world)


# --- the fight, as the HUD shows it --------------------------------------------------------------

func _battle() -> Dictionary:
	if Battle.controller == null:
		return {"active": false}
	var ally := Battle.current_ally()
	var target := Battle.current_target()
	var stage := get_tree().root.find_children("*", "BattleStageRegion", true, false)
	var row := {
		"active": Battle.session_active, "ended": Battle.ended,
		"ally_turn": Battle.controller.state == CombatController.State.ALLY_TURN,
		"idle": stage.is_empty() or bool(stage[0].call("pointer_input_available")),
		"ally": ally.display_name if ally != null else "", "balance": Battle.balance,
		"enemy_rounds": Battle.enemy_rounds, "target": String(target.combat_id) if target != null else "",
		"scheduler": Battle.controller.scheduler.get_script().resource_path.get_file(),
		"outcome": String(Battle.last_result.outcome_id) if Battle.last_result != null else "",
		"result": BattleResult.State.keys()[Battle.last_result.state] if Battle.last_result != null and Battle.ended else "",
	}
	var weather: Variant = Battle.controller.weather
	if weather != null and weather.has_method("to_dict"):
		row["weather"] = weather.call("to_dict")
	var model := Battle.controller.battlefield as GridBattlefieldModel
	var actors: Array[Dictionary] = []
	for side: Array in [Battle.allies, Battle.enemies]:
		for actor: BattleActor in side:
			var cell: Vector2i = model.cell_of(actor) if model != null else Vector2i.ZERO
			var tile := Battle.controller.tile_state_at(cell)
			actors.append({
				"id": String(actor.combat_id), "name": actor.display_name, "enemy": Battle.enemies.has(actor),
				"hp": actor.hp, "max_hp": actor.max_hp, "alive": actor.is_alive(),
				"cell": [cell.x, cell.y], "height": model.elevation_at(cell) if model != null else 0,
				"screen": _pair(_cell_screen(cell)),
				"tile": "%s x%d" % [tile.charge_element_id, tile.charge_level] if tile != null and tile.is_charged() else "",
			})
	row["actors"] = actors
	if ally == null or not bool(row["ally_turn"]):
		return row
	var context := Battle.forecast_context()
	row["height_steps"] = int(context.get("height_advantage_steps", 0))
	row["facing"] = str(context.get("facing", ""))
	var weaknesses: Array = Battle.available_weaknesses()
	row["weaknesses"] = weaknesses.size()
	var commands: Array[Dictionary] = []
	for action: CombatAction in Battle.available_actions():
		var lock := Battle.action_lock(action)
		commands.append({
			"id": String(action.id), "name": action.display_name, "spell": action.spell,
			"kind": CombatAction.Kind.keys()[action.kind], "cells": action.targets_cells(),
			"allowed": bool(lock.get("allowed", false)), "positional": Battle.is_positional_refusal(lock),
			"blocked_by": str(lock.get("blocked_by", "")), "message": str(lock.get("message", "")),
			"unblock": str(lock.get("nearest_unblock", "")), "no_damage": action.no_damage,
		})
	row["commands"] = commands
	var steps: Array = []
	if model != null:
		for reach: Dictionary in Battle.controller.reachable_for(ally):
			var parts := String(reach["destination"]).trim_prefix("c:").split(",")
			if parts.size() < 2:
				continue
			var cell := Vector2i(int(parts[0]), int(parts[1]))
			var screen := _cell_screen(cell)
			steps.append([cell.x, cell.y, model.elevation_at(cell), screen.x, screen.y])
		var raised: Array = []
		for key: Variant in model._elevation:
			var cell := key as Vector2i
			if model.elevation_at(cell) >= 1 and not (model._grid != null and model._grid.is_blocked_for(cell)):
				raised.append([cell.x, cell.y])
		row["raised"] = raised
	row["reach"] = steps
	return row


func _cell_screen(cell: Vector2i) -> Vector2:
	var player := _player()
	if player == null:
		return Vector2.ZERO
	var grid: IsoGrid = (player.get_node("ClickMoveController") as ClickMoveController).get_iso_grid()
	return _to_screen(grid.cell_to_world(cell)) if grid != null else Vector2.ZERO


func _pair(value: Vector2) -> Array:
	return [snappedf(value.x, 0.1), snappedf(value.y, 0.1)]
