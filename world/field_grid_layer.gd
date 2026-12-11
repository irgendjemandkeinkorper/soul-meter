class_name FieldGridLayer
extends Node2D
## The hex grid on the floor (owner item 34, ruling H-c; hex slice H3). It shows under every body
## during a fight, fading in when the fight starts and out when it ends. While exploring it shows
## faintly only when the player turns on "Show hex grid while exploring" (Settings, off by
## default). Only a hex grid draws; the square grid keeps its look.
##
## FieldMap owns this layer. It sits at z -1: above the painted floor (z -15 to -20) and the ground
## details (z -2), below every body and prop (z 0 and up). The grid is drawn in chunks of square
## cells, each built once as the view first reaches it, so walking costs nothing per frame.
##
## It never covers the whole screen (owner 2026-11-03: the screen was too busy). A mask
## (`field_grid_mask.gdshader`) shows it only on the ground under the fighters, a little past the
## farthest of them, or around the lead while exploring, with a soft edge.

const SETTING_SECTION := "display"
const SETTING_KEY := "hex_grid_exploring"
## Line strength (the layer's alpha) in a fight and while exploring with the setting on.
const COMBAT_ALPHA := 0.24
const EXPLORE_ALPHA := 0.10
## Square cells per chunk side, and how many chunks may be built in one frame.
const CHUNK_CELLS := 8
const CHUNKS_PER_FRAME := 6
## The masked area's radius on the ground, in cell sides: past the farthest fighter in a fight
## (never less than COMBAT_MIN_CELLS), and around the lead while exploring.
const COMBAT_MARGIN_CELLS := 3.0
const COMBAT_MIN_CELLS := 5.0
const EXPLORE_CELLS := 5.0
const MaskShader := preload("res://world/field_grid_mask.gdshader")

var _field: FieldMap
var _grid: IsoGrid
var _combat := false
var _fade: Tween
var _chunks: Dictionary = {}  ## Vector2i chunk -> _Chunk
var _mask := ShaderMaterial.new()


## The grid's line width in pixels. It scales with the camera, as `draw_multiline` at this width did.
const LINE_WIDTH := 1.0


## One chunk's lines, drawn once; the renderer culls it while it is off screen.
## #663: the lines are baked once into a triangle array, a quad per segment: the geometry
## `draw_multiline` draws at LINE_WIDTH, and the same pixels. A width-1 multiline records each
## segment as its own primitive every frame, ~4.5 ms of render CPU a frame in a 100-hostile fight.
class _Chunk extends Node2D:
	var segments := PackedVector2Array()
	var _points := PackedVector2Array()
	var _indices := PackedInt32Array()

	func _init() -> void:
		use_parent_material = true

	func baked_point_count() -> int:
		return _points.size()

	func _draw() -> void:
		if segments.size() < 2:
			return
		if _points.size() != segments.size() * 2:
			var quads := FieldGridLayer.line_quads(segments, FieldGridLayer.LINE_WIDTH)
			_points = quads[0]
			_indices = quads[1]
		RenderingServer.canvas_item_add_triangle_array(
			get_canvas_item(), _indices, _points, PackedColorArray([DS.PARCHMENT])
		)


## A quad per segment pair in `segments`, `width` wide, as [points, triangle indices]. It is the
## geometry a thick `draw_multiline` draws: each segment widened by half the width on each side,
## with square ends at its points.
static func line_quads(segments: PackedVector2Array, width: float) -> Array:
	var points := PackedVector2Array()
	var indices := PackedInt32Array()
	points.resize(segments.size() * 2)
	indices.resize(segments.size() * 3)
	for pair: int in segments.size() / 2:
		var from := segments[pair * 2]
		var to := segments[pair * 2 + 1]
		var side := (to - from).orthogonal().normalized() * width * 0.5
		var base := pair * 4
		points[base] = from + side
		points[base + 1] = to + side
		points[base + 2] = to - side
		points[base + 3] = from - side
		var at := pair * 6
		indices[at] = base
		indices[at + 1] = base + 1
		indices[at + 2] = base + 2
		indices[at + 3] = base
		indices[at + 4] = base + 2
		indices[at + 5] = base + 3
	return [points, indices]


## An empty chunk (tests build one directly).
static func new_chunk() -> Node2D:
	return _Chunk.new()


func _init(field: FieldMap = null) -> void:
	_field = field
	name = "FieldGridLayer"
	z_index = -1
	modulate.a = 0.0
	visible = false
	_mask.shader = MaskShader
	material = _mask
	_set_mask(Vector2.ZERO, HexLayout.CELL_SIDE * COMBAT_MIN_CELLS)


func _ready() -> void:
	set_process(false)
	GameState.setting_changed.connect(_on_setting_changed)
	_refresh(false)


## FieldMap calls this as a fight starts and ends.
func set_combat(active: bool) -> void:
	if _combat == active:
		return
	_combat = active
	_refresh(true)


func combat_active() -> bool:
	return _combat


## The alpha the layer is heading for: the fight's, the faint exploring grid, or nothing.
func target_alpha() -> float:
	if not _hex_grid():
		return 0.0
	if _combat:
		return COMBAT_ALPHA
	return EXPLORE_ALPHA if exploring_grid_enabled() else 0.0


static func exploring_grid_enabled() -> bool:
	return bool(GameState.get_setting(SETTING_SECTION, SETTING_KEY, false))


## Chunks built so far (tests read this; the count only grows).
func chunk_count() -> int:
	return _chunks.size()


func _hex_grid() -> bool:
	if not is_instance_valid(_grid) and is_instance_valid(_field):
		_grid = _field.iso_grid()
	return is_instance_valid(_grid) and _grid.hex_mode


func _refresh(animated: bool) -> void:
	var target := target_alpha()
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = null
	if target > 0.0:
		visible = true
		set_process(true)
		_build_visible_chunks()
		_update_mask()
	var reduced := bool(GameState.get_setting("accessibility", "reduced_motion", false))
	if not animated or reduced or not is_inside_tree():
		modulate.a = target
		_settle(target)
		return
	_fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_fade.tween_property(self, "modulate:a", target, DS.DUR_SLOW)
	_fade.tween_callback(_settle.bind(target))


func _settle(target: float) -> void:
	_fade = null
	if target <= 0.0:
		visible = false
		set_process(false)


func _on_setting_changed(section: String, key: String, _value: Variant) -> void:
	if section == SETTING_SECTION and key == SETTING_KEY:
		_refresh(true)
	elif section == "accessibility" and key == "reduced_motion" and _fade != null:
		_refresh(false)


func _process(_delta: float) -> void:
	_build_visible_chunks()
	_update_mask()


## Where the masked area is centred, in world space.
func focus() -> Vector2:
	return _mask.get_shader_parameter("focus")


## The masked area's radius on the ground (screen y doubled), in pixels.
func radius() -> float:
	return float(_mask.get_shader_parameter("radius"))


## Centres the mask on the fighters (the middle of their spread, out past the farthest one) or,
## while exploring, on the lead.
func _update_mask() -> void:
	if not is_instance_valid(_field) or not is_instance_valid(_grid):
		return
	var side := _cell_side()
	var bodies := PackedVector2Array()
	var lead := _field.player()
	if is_instance_valid(lead):
		bodies.append(lead.global_position)
	if not _combat:
		if not bodies.is_empty():
			_set_mask(bodies[0], side * EXPLORE_CELLS)
		return
	var followers := _field.party_followers()
	if followers != null:
		for follower: PartyFollower in followers.followers():
			bodies.append(follower.global_position)
	for hostile: Hostile in _field.hostiles():
		if is_instance_valid(hostile) and hostile.state == Hostile.State.IN_COMBAT:
			bodies.append(hostile.global_position)
	if bodies.is_empty():
		return
	var low := bodies[0]
	var high := bodies[0]
	for point: Vector2 in bodies:
		low = low.min(point)
		high = high.max(point)
	var center := (low + high) * 0.5
	var farthest := 0.0
	for point: Vector2 in bodies:
		farthest = maxf(farthest, ((point - center) * Vector2(1.0, 2.0)).length())
	_set_mask(center, maxf(farthest + side * COMBAT_MARGIN_CELLS, side * COMBAT_MIN_CELLS))


func _set_mask(center: Vector2, ground_radius: float) -> void:
	_mask.set_shader_parameter("focus", center)
	_mask.set_shader_parameter("radius", ground_radius)


## A cell side on the ground, in pixels (an iso 64x32 cell is about 45 px a side).
func _cell_side() -> float:
	var ground := _field.ground() if is_instance_valid(_field) else null
	if not is_instance_valid(ground):
		return HexLayout.CELL_SIDE
	var tile := Vector2(ground.tile_set.tile_size)
	if ground.tile_set.tile_shape == TileSet.TILE_SHAPE_ISOMETRIC:
		return tile.x / sqrt(2.0)
	return tile.x


## Builds the missing chunks the view touches, a few per frame.
func _build_visible_chunks() -> void:
	if not _hex_grid() or not is_inside_tree():
		return
	var ground := _field.ground() if is_instance_valid(_field) else null
	if not is_instance_valid(ground):
		return
	var viewport := get_viewport()
	var view := viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()
	var low := Vector2i(1 << 30, 1 << 30)
	var high := -low
	for corner: Vector2 in [view.position, Vector2(view.end.x, view.position.y), view.end, Vector2(view.position.x, view.end.y)]:
		var cell := ground.local_to_map(ground.to_local(corner))
		low = Vector2i(mini(low.x, cell.x), mini(low.y, cell.y))
		high = Vector2i(maxi(high.x, cell.x), maxi(high.y, cell.y))
	var rect := _grid.square_rect()
	low = Vector2i(maxi(low.x - 1, rect.position.x), maxi(low.y - 1, rect.position.y))
	high = Vector2i(mini(high.x + 1, rect.end.x - 1), mini(high.y + 1, rect.end.y - 1))
	if high.x < low.x or high.y < low.y:
		return
	var built := 0
	for cy in range(floori(float(low.y) / CHUNK_CELLS), floori(float(high.y) / CHUNK_CELLS) + 1):
		for cx in range(floori(float(low.x) / CHUNK_CELLS), floori(float(high.x) / CHUNK_CELLS) + 1):
			var key := Vector2i(cx, cy)
			if _chunks.has(key):
				continue
			_build_chunk(key, rect)
			built += 1
			if built >= CHUNKS_PER_FRAME:
				return


func _build_chunk(key: Vector2i, rect: Rect2i) -> void:
	var chunk := _Chunk.new()
	chunk.name = "Chunk_%d_%d" % [key.x, key.y]
	var start := key * CHUNK_CELLS
	for y in range(maxi(start.y, rect.position.y), mini(start.y + CHUNK_CELLS, rect.end.y)):
		for x in range(maxi(start.x, rect.position.x), mini(start.x + CHUNK_CELLS, rect.end.x)):
			for hex: Vector2i in _grid.cells_on_square(Vector2i(x, y)):
				_append_edges(chunk.segments, hex)
	_chunks[key] = chunk
	add_child(chunk)


## A floor hex draws its three right-hand edges (NE, E, SE), which its neighbours share, and any
## other edge that borders a wall or the map's end, so every floor hex is closed.
func _append_edges(segments: PackedVector2Array, hex: Vector2i) -> void:
	if not _grid.is_in_bounds(hex) or _grid.is_wall(hex):
		return
	var outline := _grid.cell_outline(hex)
	for edge: int in outline.size():
		if edge >= 3:
			var neighbour := hex + HexMath.DIRECTIONS[HexLayout.EDGE_NEIGHBOR[edge]]
			if _grid.is_in_bounds(neighbour) and not _grid.is_wall(neighbour):
				continue
		segments.append(to_local(outline[edge]))
		segments.append(to_local(outline[(edge + 1) % outline.size()]))
