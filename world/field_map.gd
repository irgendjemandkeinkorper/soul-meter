class_name FieldMap
extends Node2D
## Stable field-scene seam shared by navigation and same-map combat.

## Re-emitted for every hostile that accepts an alert on this field, whether the alert came
## from a proximity sensor, from being targeted, or from a chain hop. Battle listens for it and
## decides whether that means "open a session" or "admit into the running one".
signal hostile_alerted(hostile: Hostile)

const FIELD_HUD_SCENE := "res://ui/hud/field_hud.tscn"

## Hex slice H3: a body walks the last step onto its combat seat at walking pace (the player
## walks 260 px/s); a long way speeds up so no walk takes more than SEAT_WALK_LONGEST seconds.
const SEAT_WALK_SPEED := 260.0
const SEAT_WALK_LONGEST := DS.DUR_SLOW * 2.0
## The most frame time one step of a seat walk uses. A hitch as the fight is set up (a long first
## frame) therefore never turns the walk into a jump.
const SEAT_WALK_MAX_FRAME := 1.0 / 30.0

var _combat_mode_active: bool = false
var _restore_controls: Array[Callable] = []
var _label_restore: Array[Callable] = []
var _grid_layer: FieldGridLayer
var _alert_telegraph: AlertTelegraph
## Node2D -> {"target": world seat, "speed": px/s}, while a body walks onto its seat.
var _seat_walks: Dictionary = {}


const GROUP := &"field_map"


## U2 (owner 2026-11-02): world labels speak in the DS display face. A Label under a
## Node2D inherits no theme, so building names, prompts and exits drew in the engine's
## sans. Each world-space label gets the UI theme and, unless it asks for something more
## specific than the eyebrow face, the WorldLabel variation (Cinzel, outlined).
const WORLD_LABEL_VARIATIONS: Array[StringName] = [&"", &"EyebrowLabel"]
## Over the y-sorted props (0) and the combat overlay (1), so a sprite cannot slice a name.
const WORLD_LABEL_Z := 2


func _ready() -> void:
	set_process(false)
	add_to_group(GROUP)
	_connect_hostiles.call_deferred()
	_theme_world_labels.call_deferred()
	get_tree().node_added.connect(_on_node_added)
	_grid_layer = FieldGridLayer.new(self)
	add_child(_grid_layer)
	_alert_telegraph = AlertTelegraph.new(self)
	add_child(_alert_telegraph)


## The hex grid drawn on this field's floor (see FieldGridLayer).
func grid_layer() -> FieldGridLayer:
	return _grid_layer


## The warning shown before a fight, and over the foes still on their way (see AlertTelegraph).
func alert_telegraph() -> AlertTelegraph:
	return _alert_telegraph


func in_combat_mode() -> bool:
	return _combat_mode_active


func _theme_world_labels() -> void:
	if not is_inside_tree():
		return
	for node: Node in _field_root().find_children("*", "Label", true, false):
		_theme_world_label(node)


func _on_node_added(node: Node) -> void:
	if node is Label and is_inside_tree() and _field_root().is_ancestor_of(node):
		# Defer by instance id: a label freed before the call would fail the typed
		# argument check and print an engine error.
		_theme_world_label_by_id.call_deferred(node.get_instance_id())


func _theme_world_label_by_id(instance_id: int) -> void:
	_theme_world_label(instance_from_id(instance_id) as Node)


func _theme_world_label(node: Node) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	var label := node as Label
	if label == null or label.get_canvas_layer_node() != null:
		return
	if label.theme == null:
		label.theme = UIManager.ui_theme
	if StringName(label.theme_type_variation) in WORLD_LABEL_VARIATIONS:
		label.theme_type_variation = &"WorldLabel"
		label.z_index = WORLD_LABEL_Z


func ground() -> TileMapLayer:
	var root: Node = _field_root()
	var layer := root.find_child("IsometricGround", true, false) as TileMapLayer
	return layer if layer != null else root.find_child("FieldGround", true, false) as TileMapLayer


func blocking() -> TileMapLayer:
	var root: Node = _field_root()
	var layer := root.find_child("Blocking", true, false) as TileMapLayer
	return layer if layer != null else root.find_child("FieldBlocking", true, false) as TileMapLayer


func iso_grid() -> IsoGrid:
	var controller := (
		_field_root().find_child("ClickMoveController", true, false) as ClickMoveController
	)
	return controller.get_iso_grid() if controller != null else null


## CombatOverlay is introduced in migration step 6; null is the supported value until then.
func combat_overlay() -> Node2D:
	return _field_root().find_child("CombatOverlay", true, false) as Node2D


func set_combat_mode(active: bool) -> void:
	if _combat_mode_active == active:
		return
	_combat_mode_active = active
	if is_instance_valid(_grid_layer):
		_grid_layer.set_combat(active)
	var root: Node = _field_root()
	var player := root.find_child("Player", true, false) as Player
	if player != null:
		player.velocity = Vector2.ZERO
	if not active:
		for restore: Callable in _restore_controls:
			if restore.is_valid():
				restore.call()
		_restore_controls.clear()
		return
	if player != null:
		_restore_controls.append(player.set_physics_process.bind(player.is_physics_processing()))
		player.set_physics_process(false)
		var controller := (
			player.find_child("ClickMoveController", true, false) as ClickMoveController
		)
		if controller != null:
			_restore_controls.append(controller.set.bind("enabled", controller.enabled))
			controller.cancel_path()
			controller.enabled = false
	# Interact prompts (E) used to hide behind the paused tree. The field stays live during
	# combat now, so every interactable's unhandled input is switched off instead.
	for node: Node in root.find_children("*", "", true, false):
		if node is PartyFollowers:
			_restore_controls.append(node.set_physics_process.bind(node.is_physics_processing()))
			node.set_physics_process(false)
		if _is_field_interactable(node):
			_restore_controls.append(
				node.set_process_unhandled_input.bind(node.is_processing_unhandled_input())
			)
			node.set_process_unhandled_input(false)
		# #281 G5: field names and prompts ("Loamroot Sprig", "LOCKED — …", "E — Take",
		# "RETURN TO DOM") would print over the combatants. Their scripts toggle `visible` on
		# range changes, which combat motion can trigger, so the labels go transparent instead.
		# The names a town paints over its facades and a room's own hints go with them.
		var world_label := node as Label
		if world_label != null and world_label.get_canvas_layer_node() == null:
			_restore_controls.append(
				world_label.set.bind("self_modulate", world_label.self_modulate)
			)
			world_label.self_modulate = Color(world_label.self_modulate, 0.0)
	# The field HUD stays up: its one bar grows the combat parts (owner 2026-11-01), driven by
	# GameFlow through FieldHUD.enter_combat()/exit_combat().
	for node: Node in root.find_children("*", "TravelExit", true, false):
		var travel_exit := node as TravelExit
		if travel_exit != null:
			_restore_controls.append(travel_exit.set.bind("monitoring", travel_exit.monitoring))
			travel_exit.monitoring = false


## U1 (owner 2026-11-01): while a conversation is open, field names and prompts
## ("Loamroot Sprig", "RETURN TO DOM") fade like they do for combat, through their own
## restore list so a parley inside a fight restores to the fight's state, not the field's.
func set_world_labels_muted(muted: bool) -> void:
	if not muted:
		for restore: Callable in _label_restore:
			# The conversation may have freed the label's owner; the others still come back.
			if restore.is_valid():
				restore.call()
		_label_restore.clear()
		return
	if not _label_restore.is_empty():
		return
	# Every world-space label: interactable and exit names, and the building names a town
	# paints over its facades. Screen-space UI lives in CanvasLayers and is left alone.
	for node: Node in _field_root().find_children("*", "Label", true, false):
		var label := node as Label
		if label == null or label.get_canvas_layer_node() != null:
			continue
		_label_restore.append(label.set.bind("self_modulate", label.self_modulate))
		label.self_modulate = Color(label.self_modulate, 0.0)


func combat_mode_active() -> bool:
	return _combat_mode_active


## The field's own HUD (the one bottom bar), or null on a fixture without one.
func field_hud() -> FieldHUD:
	for node: Node in _field_root().find_children("*", "CanvasLayer", true, false):
		if node.scene_file_path == FIELD_HUD_SCENE:
			return node as FieldHUD
	return null


func _is_field_interactable(node: Node) -> bool:
	return (
		node is NPC
		or node is SMInteractable
		or node is TavernDoor
		or node is BuildingDoor
	)


func player() -> Player:
	return _field_root().find_child("Player", true, false) as Player


func party_followers() -> PartyFollowers:
	return _field_root().find_child("PartyFollowers", true, false) as PartyFollowers


## The party's live field cells in party order, player first. This is the input to
## `GridBattlefieldModel.resolve_placement()`; the player's cell is the anchor. Empty when the
## field has no player or no built grid, which the caller must treat as a refusal.
func party_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var grid := iso_grid()
	var lead := player()
	if grid == null or lead == null:
		return cells
	cells.append(grid.world_to_cell(lead.global_position))
	var followers := party_followers()
	if followers == null:
		return cells
	for follower: PartyFollower in followers.followers():
		cells.append(grid.world_to_cell(follower.global_position))
	return cells


## Brings the presentation party onto the cells combat actually seated them on (F0 ruling 4).
## Followers are presentation-only, so without this the visible party and the battlefield model
## disagree for a whole session. Entering combat mode first is what stops the trail from dragging
## them back off their cells. Hex slice H3: each body walks the last step to its seat instead of
## jumping (`walk_to_seat()`); CombatOverlay counts the walks as animation, so input waits.
func seat_party(cells: Array[Vector2i]) -> void:
	if cells.is_empty():
		return
	set_combat_mode(true)
	var grid := iso_grid()
	if grid == null:
		return
	var lead := player()
	if lead != null:
		# The anchor is never relocated; this only centres it on the cell it already holds.
		walk_to_seat(lead, grid.cell_to_world(cells[0]))
	var followers := party_followers()
	if followers == null:
		return
	var seated := followers.followers()
	for index in seated.size():
		var cell_index := index + 1
		if cell_index >= cells.size():
			break
		walk_to_seat(seated[index], grid.cell_to_world(cells[cell_index]))


## Walks a body (party or hostile) onto a seat at walking pace; CombatOverlay uses this too. A
## second call retargets the walk from where the body is. Reduced motion, a body already there, or
## a field outside the tree places it at once.
func walk_to_seat(node: Node2D, target: Vector2) -> void:
	_seat_walks.erase(node)
	var distance := node.global_position.distance_to(target)
	var reduced := bool(GameState.get_setting("accessibility", "reduced_motion", false))
	if distance < 0.5 or reduced or not is_inside_tree():
		_place_on_seat(node, target)
		return
	_seat_walks[node] = {
		"target": target, "speed": maxf(SEAT_WALK_SPEED, distance / SEAT_WALK_LONGEST),
	}
	set_process(true)


func is_seat_walking(node: Node2D) -> bool:
	return _seat_walks.has(node)


## Ends a walk where the body stands (an order that moves it takes over).
func stop_seat_walk(node: Node2D) -> void:
	_seat_walks.erase(node)


## Puts every walking body on its seat now (reduced motion, replays, teardown).
func finish_seat_walks() -> void:
	for node: Variant in _seat_walks.keys():
		if is_instance_valid(node):
			_place_on_seat(node as Node2D, (_seat_walks[node] as Dictionary)["target"])
	_seat_walks.clear()
	set_process(false)


func _process(delta: float) -> void:
	var frame := minf(delta, SEAT_WALK_MAX_FRAME)
	for node: Variant in _seat_walks.keys():
		if not is_instance_valid(node):
			_seat_walks.erase(node)
			continue
		var body := node as Node2D
		var walk: Dictionary = _seat_walks[node]
		var target: Vector2 = walk["target"]
		body.global_position = body.global_position.move_toward(target, float(walk["speed"]) * frame)
		if body.global_position.distance_to(target) < 0.01:
			_seat_walks.erase(node)
			_place_on_seat(body, target)
	if _seat_walks.is_empty():
		set_process(false)


func _place_on_seat(node: Node2D, target: Vector2) -> void:
	if node is PartyFollower:
		(node as PartyFollower).snap_to(target)
	else:
		node.global_position = target


func hostiles() -> Array[Hostile]:
	var result: Array[Hostile] = []
	for node: Node in _field_root().find_children("*", "Node2D", true, false):
		if node is Hostile:
			result.append(node)
	return result


## Called once at a combat clock boundary. Snapshot sources before emitting alerts:
## synchronous admission callbacks must not turn this pass into a recursive cascade.
func propagate_alerts() -> void:
	if no_combat_zone():
		return
	_connect_hostiles()
	for hostile: Hostile in next_to_hear():
		hostile.request_alert()


## The hostiles the next alert pass reaches: idle, listening, and within a fighting hostile's
## chain radius. The pass itself, the marks over their heads and the strip's COMING row (#611) all
## read this, so a warning cannot disagree with what happens.
func next_to_hear() -> Array[Hostile]:
	var hearing: Array[Hostile] = []
	if no_combat_zone():
		return hearing
	var actors := hostiles()
	var sources: Array[Hostile] = []
	for hostile: Hostile in actors:
		if hostile.state == Hostile.State.IN_COMBAT:
			sources.append(hostile)
	if sources.is_empty():
		return hearing
	for hostile: Hostile in actors:
		if not hostile.is_listening():
			continue
		for source: Hostile in sources:
			if source.can_be_heard_by(hostile):
				hearing.append(hostile)
				break
	return hearing


## Hostiles may be authored in the scene or spawned later, and a field can be entered more than
## once, so this is idempotent and re-run whenever the set might have changed.
func _connect_hostiles() -> void:
	for hostile: Hostile in hostiles():
		register_hostile(hostile)


## A hostile that enters the field after `_ready` (spawned, or added by a fixture) wires itself
## here, so the first alert reaches the flow no matter when the mob arrived.
func register_hostile(hostile: Hostile) -> void:
	if hostile == null:
		return
	if not hostile.alerted.is_connected(_on_hostile_alerted):
		hostile.alerted.connect(_on_hostile_alerted)


func _on_hostile_alerted(hostile: Hostile) -> void:
	hostile_alerted.emit(hostile)


## F0 D8 (#281 step 8): the weather a session starts under is the LOCATION's, read
## off `LocationDefinition.weather_default`. This returned `&""` unconditionally
## until step 8 landed, so every same-map session started calm no matter what the
## map was — the stub was the only reason weather never appeared on the field.
func weather_default() -> StringName:
	var location := LocationRegistry.by_scene(_scene_path())
	return location.weather_default if location != null else &""


## #349 / architecture §4.11: the location's authored Harmonic Accord with thinning already
## subtracted — once, inside `SkillCheck.location_fizzle_integrity()`. Nothing downstream may
## apply `thinning_tier` again.
func accord_base() -> float:
	var path := _scene_path()
	var location := LocationRegistry.by_scene(path)
	var authored := location.harmonic_accord if location != null else 100.0
	return SkillCheck.location_fizzle_integrity(authored, path)


## The ONE spatial accord seam: the sum of `accord_delta` over every `AccordZone` covering
## `cell` (owner ruling 2026-10-11, architecture §8 item 5). 0.0 on a field with no zones, which
## is what keeps zone-less maps on their exact pre-#349 numbers. A re-Agreed zone (#520)
## contributes its `effective_delta()`. Hush/Waning Loom pressure is
## derived from this same value (`AccordMath.loom_strength()`).
##
## `cell` is a cell of the field grid, which is a hex when the grid is hexes. Zones are authored
## in ground cells (`half_width_cells`), so a hex reads the zones of the ground cell under its
## centre (hex slice H3b).
func zone_delta(cell: Vector2i) -> float:
	var ground_cell := ground_cell_of(cell)
	var total := 0.0
	for zone: AccordZone in accord_zones():
		if zone.covers(ground_cell, zone_anchor_cell(zone)):
			total += float(zone.effective_delta())
	return total


## The elemental default at `cell` (a field grid cell, as in `zone_delta()`): the first covering
## zone (tree order) that authors one, otherwise the location's `weather_default`.
func element_default_at(cell: Vector2i) -> StringName:
	var ground_cell := ground_cell_of(cell)
	for zone: AccordZone in accord_zones():
		if zone.element_default != &"" and zone.covers(ground_cell, zone_anchor_cell(zone)):
			return zone.element_default
	return weather_default()


## The ground cell under a field grid cell: the cell itself on squares, the cell under the hex's
## centre on hexes.
func ground_cell_of(cell: Vector2i) -> Vector2i:
	var grid := iso_grid()
	return grid.square_cell_of(cell) if grid != null else cell


## Every AccordZone placed in this field, in tree order.
func accord_zones() -> Array[AccordZone]:
	var result: Array[AccordZone] = []
	for node: Node in _field_root().find_children("*", "Node2D", true, false):
		if node is AccordZone:
			result.append(node as AccordZone)
	return result


## The ground cell a zone is anchored on. Zones are authored in ground cells; on squares this is
## also the battle grid's cell, and on hexes `zone_delta()` reads a hex through its ground cell.
func zone_anchor_cell(zone: AccordZone) -> Vector2i:
	var grid := iso_grid()
	if grid != null and not grid.hex_mode:
		return grid.world_to_cell(zone.global_position)
	var layer := ground()
	if layer != null:
		return layer.local_to_map(layer.to_local(zone.global_position))
	return Vector2i.ZERO # a field without ground has no cell space to anchor in


## The cell under `world_position`: the battle grid's cell space when an `IsoGrid` is present,
## otherwise the ground layer's.
func world_to_cell(world_position: Vector2) -> Vector2i:
	var grid := iso_grid()
	if grid != null:
		return grid.world_to_cell(world_position)
	var layer := ground()
	if layer != null:
		return layer.local_to_map(layer.to_local(world_position))
	return Vector2i.ZERO # a field without ground has no cell space to anchor in


## Summed zone delta under `world_position`, the value field verbs (#284) hand to
## `SkillCheck.loom_penalty()`.
func zone_delta_at(world_position: Vector2) -> float:
	return zone_delta(world_to_cell(world_position))


## The `FieldMap` of the scene `node` stands in, or null off any field (an interior with no
## zones, a bare test tree). Walks to the outermost scene root the way `Hostile._field_root()`
## does, so an actor instanced from its own `.tscn` still finds the field above it.
static func for_node(node: Node) -> FieldMap:
	var root: Node = node
	var cursor: Node = node.get_parent()
	while cursor != null:
		if not cursor.scene_file_path.is_empty():
			root = cursor
		cursor = cursor.get_parent()
	if root is FieldMap:
		return root as FieldMap
	return root.find_child("FieldMap", true, false) as FieldMap


## Zone delta under `node`, 0.0 when it stands on no field: the one-call form for field verbs.
static func zone_delta_for(node: Node2D) -> float:
	var field := for_node(node)
	if field == null:
		return 0.0
	return field.zone_delta_at(node.global_position)


## Effective accord at `cell`: `clamp(base_adjusted + zone_delta(cell) + variation, 0, 100)`.
## `base_adjusted` defaults to `accord_base()`; Battle passes its own (encounter-overridable)
## base so a battle and the field agree on one number. With no zone authored and no variation
## this returns the base unchanged, which is what keeps zone-less maps on today's numbers.
func accord_at(cell: Vector2i, base_adjusted: float = NAN, variation_value: float = 0.0) -> float:
	var base := accord_base() if is_nan(base_adjusted) else base_adjusted
	return AccordMath.accord_at(base, zone_delta(cell), variation_value)


## F0 ruling 2, read from canon `no_combat_zone` through the location index (E3.3b / #342).
func no_combat_zone() -> bool:
	return LocationRegistry.no_combat_zone_by_scene(_scene_path())


## The scene this field belongs to, as the location index names it.
func scene_path() -> String:
	return _scene_path()


func _scene_path() -> String:
	return _field_root().scene_file_path


func _field_root() -> Node:
	var field_root: Node = self
	var cursor: Node = self
	while cursor != null:
		if not cursor.scene_file_path.is_empty():
			field_root = cursor
		cursor = cursor.get_parent()
	return field_root
