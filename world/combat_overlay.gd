class_name CombatOverlay
extends Node2D
## Field-space presentation only. CombatEvent snapshots own state; IsoGrid owns projection.
## Actor nodes are borrowed, never duplicated, and no combat model is mutated here.

## #473: emitted after each event is presented, in emitted order. HUD regions outside the field
## follow this beat cursor so they never read ahead of what the field shows.
signal beat_presented(event: CombatEvent)

var _grid: IsoGrid
var _ground: TileMapLayer
## Vector2i -> the controller snapshot's tile dictionary, by reference (read-only here; each
## snapshot builds fresh ones). tile_at() hands out copies.
var _tiles: Dictionary = {}
var _tiles_source: Array = []  ## the payload array _tiles was read from; same array, same tiles
## #663: marked-cell fills waiting to be drawn as one triangle array (see `_queue_tint()`).
var _tint_points := PackedVector2Array()
var _tint_colors := PackedColorArray()
## StringName -> the snapshot's actor row, by reference (read-only here; each snapshot builds
## fresh rows).
var _actors: Dictionary = {}
var _bound_roster := PackedStringArray()  ## actor ids, in snapshot order, last bound to nodes
var _nodes: Dictionary = {}
var _moves: Dictionary = {}
var _active_id: StringName
var _target_id: StringName
var _preview_id: StringName
var _reachable: Dictionary = {}
var _fire_cells: Dictionary = {}
var _mark_cells: Dictionary = {}
var _light_cells: Dictionary = {}
var _shroud_cells: Dictionary = {}  # Vector2i -> true (inside a Shroud / Eclipse Procession)
var _selected: Variant = null
var _hovered: Variant = null
var _field: FieldMap
var _original_colors: Dictionary = {}
var _flashes: Dictionary = {}
var _pending_defeats: Dictionary = {}
## #281 G9: KO fades and the ids already shown downed, so a later snapshot neither restarts
## the fade nor snaps it.
var _fades: Dictionary = {}
var _downed: Dictionary = {}
## #281 G10: the HP each bar draws (`_shown_hp`) eases to the presented snapshot value
## (`_hp_target`); `_ghost_hp` trails behind it so the lost slice reads before it drains.
var _shown_hp: Dictionary = {}
var _ghost_hp: Dictionary = {}
var _hp_target: Dictionary = {}
var _hp_tweens: Dictionary = {}
## #281 G1: the model resolves a whole enemy phase in one frame. Events are presented in
## emitted order, and an action beat holds the presentation long enough to read before the
## next event is presented. The queue only spaces presentation: order and content come from
## the event stream, and nothing here feeds back into combat.
var _queue: Array[CombatEvent] = []
var _holding := false
var _presented_event: CombatEvent  ## #473 beat cursor: the last event presented (read-only)
var _approach_path: Array[Vector2i] = []
var _approach_affordable := true
## Hex slice H3: cells whose snapshot tile carries an element charge, read once per tile set, so
## a redraw visits only the cells it marks (a hex field has tens of thousands of tiles).
var _charged_cells: Dictionary = {}
## Hex slice H3: the armed command's reach in grid steps (0: no ring). Drawn around the acting
## unit on the player's turn, on hexes only.
var _reach_steps := 0
## Actor ids already placed on their cells once this session. A body is walked onto its first
## cell (no jump at the fight's start); later syncs place it as before.
var _placed: Dictionary = {}
## Actor id -> node, while FieldMap walks the body onto its seat (`FieldMap.walk_to_seat`).
var _seat_walkers: Dictionary = {}
var _beat: Tween
var _theme: Theme
var animate_events := true:
	set(value):
		animate_events = value
		if not value and is_inside_tree():
			_flush_queue()
			_settle_motion()
			for effect: Node in get_children():
				effect.queue_free()
## D6 camera: the field camera belongs to the player and keeps following them. The overlay
## only drives its `offset`, so limits, zoom and smoothing stay the player's, and clearing
## the offset at the end is all it takes to hand the view back. Owner 2026-11-01 ("field
## camera, follow the actor"): no reframing, no stage window, no zoom change and no
## room-limit lifting — the view pans to whoever acts and the player scrolls freely on
## their own turn.
var _camera: Camera2D
var _camera_anchor: Node2D
var _camera_tween: Tween
## The camera's own (room) limits as bound; restored when the overlay hands the view back.
var _base_limit_top := 0
var _base_limit_bottom := 0
var _base_limit_smoothed := false
var _limits_extended := false
## The actor the view was last framed for; a window change (the bar growing) re-checks it.
var _focused_id: StringName = &""
## The viewport rect the HUD leaves open (viewport minus the bar and the turn strip).
## Visibility checks and pans use it, so an actor under the bar counts as off-screen.
## Empty means the whole viewport.
var _view_window := Rect2()
## Actor ids whose current turn began beyond one screen of margin (D9): no pan, no move
## tween — the actor snaps between cells until its next turn starts nearer the view.
var _suppressed: Dictionary = {}
## Player free scroll (their turn only): WASD / arrows nudge the offset inside the
## camera's own limits; the next actor's turn cue pans away from wherever they left it.
var _free_scroll := false
## The local rect the last draw covered (see CULL_MARGIN); empty until the first draw.
var _drawn_view := Rect2()
## Snapshot position tokens ("c:x,y") already parsed by `_actor_cell`, which runs per actor per draw.
static var _parsed_cells: Dictionary = {}
## Move range (reachable cells) is drawn only while the player can act: it is what they
## need now, not a permanent stage tint.
var _range_visible := false
## Poses on the current art (owner 2026-11-02): one pose tween per actor on its Sprite2D, the
## sprite's resting transform, and who is slumped. Body positions stay the battlefield's.
var _poses: Dictionary = {}
var _sprite_base: Dictionary = {}
var _slumped: Dictionary = {}
## #612: actor ids whose body kneels in surrender (a static pose, held until it stands or falls).
var _kneeling: Dictionary = {}
const NUMERIC_FONT := preload(DS.FONT_NUMERIC)
const HitPulseScript := preload("res://ui/hud/hit_pulse.gd")
const SpellCastScript := preload("res://ui/hud/spell_cast_effect.gd")
const CombatMotionScript := preload("res://ui/hud/combat_motion.gd")
const CombatPosesScript := preload("res://world/combat_poses.gd")
const ClassFlourishScript := preload("res://ui/hud/class_flourish.gd")
## #605 SR5: the coarse intent glyph every living enemy shows (#630's six, 24 px, parchment).
const INTENT_ICONS := {
	"strike": preload("res://assets/icons/png/24/intents/strike.png"),
	"hold": preload("res://assets/icons/png/24/intents/hold.png"),
	"flank": preload("res://assets/icons/png/24/intents/flank.png"),
	"guard-ally": preload("res://assets/icons/png/24/intents/guard-ally.png"),
	"call": preload("res://assets/icons/png/24/intents/call.png"),
	"flee": preload("res://assets/icons/png/24/intents/flee.png"),
}
## Casts and flourishes on the field draw at this scale: bodies stand ~112 px tall at zoom 1
## (UnitArt), and a look sized for the HUD stage read as a speck beside them (2026-11-02).
const FIELD_EFFECT_SCALE := 2.0
const CombatResultScene := preload("res://ui/hud/combat_result.tscn")
## D9: how far past the visible rect an enemy may start its turn and still earn a pan.
const CAMERA_MARGIN_SCREENS := 1.0
## Free-scroll speed on the player's turn, in viewport pixels per second.
const SCROLL_PIXELS_PER_SECOND := 900.0
## Owner review 2026-11-01: the acting unit and its target are never covered by, or
## touching, the bar or the strip. The camera's top and bottom limits are extended by the
## HUD insets plus this clearance (viewport px) so a room edge can scroll clear of the HUD,
## and a body counts as framed only when it sits this far inside the open window.
const HUD_CLEARANCE := 64.0
## Fallback body size (world px above the feet) for a bound node without a Sprite2D.
const FALLBACK_BODY := Vector2(48, 96)
## #281 G1: how long an action beat with a result card stays alone on screen before the next
## presented event. The card itself lives longer (combat_result.gd); the next card or the
## next turn cue retires it, so a card never sits over a beat it does not describe.
const BEAT_READ_SECONDS := 1.2
## A turn start's cue: the active diamond lands on the actor before its action plays.
const TURN_CUE_SECONDS := DS.DUR_SLOW
## #281 G9: a downed body is dimmed, not hidden; it must stay clearly visible on the field.
const KO_TINT := Color(0.6, 0.6, 0.66, 0.8)
## Hex slice H3: a hex is about 23 px wide under a body about 40 px wide, so the acting unit's and
## the target's rims draw at twice a hex. The square diamond already spans the body.
const HEX_RIM_SCALE := 2.0
## FR-904: the overlay draws only what lies inside the view, grown by this margin (local pixels)
## so a bar or chevron straddling the edge still draws. The view is checked once a frame and a
## moved view redraws, so a pan never shows a missing bar.
const CULL_MARGIN := 96.0
## Hex slice H3: without a field (tests binding only a grid) a body walks onto its first cell at
## FieldMap's pace.
const SEAT_WALK_SPEED := FieldMap.SEAT_WALK_SPEED
## #281 G7: CombatEvent facing ids are grid directions (GridBattlefieldModel._ORDER, by
## atan2 over the cell delta), not screen directions. Hex facings (`hex_*`, owner item 34) are
## the six hex steps of `HexMath.DIRECTIONS`.
const FACING_STEPS := {
	"e": Vector2i(1, 0), "se": Vector2i(1, 1), "s": Vector2i(0, 1), "sw": Vector2i(-1, 1),
	"w": Vector2i(-1, 0), "nw": Vector2i(-1, -1), "n": Vector2i(0, -1), "ne": Vector2i(1, -1),
	"hex_e": Vector2i(1, 0), "hex_ne": Vector2i(1, -1), "hex_nw": Vector2i(0, -1),
	"hex_w": Vector2i(-1, 0), "hex_sw": Vector2i(-1, 1), "hex_se": Vector2i(0, 1),
}


func _ready() -> void:
	GameState.setting_changed.connect(_on_setting_changed)


func set_preview_target(actor_id: StringName) -> void:
	_preview_id = actor_id
	queue_redraw()


func bind_field(field: FieldMap) -> void:
	_field = field
	_bound_roster = PackedStringArray()
	z_index = 1
	bind_grid(field.iso_grid(), field.ground())
	var lead := field.player()
	if lead != null:
		var camera := lead.get_node_or_null("Camera2D") as Camera2D
		if camera != null:
			bind_camera(camera, lead)


func bind_camera(camera: Camera2D, anchor: Node2D) -> void:
	_camera = camera
	_camera_anchor = anchor
	# The fight starts from what the player was already looking at: the camera keeps its
	# zoom and side limits, and only the offset is driven from here on. Its top and bottom
	# limits grow by the HUD insets (see HUD_CLEARANCE) and return on release.
	camera.offset = Vector2.ZERO
	_base_limit_top = camera.limit_top
	_base_limit_bottom = camera.limit_bottom
	_base_limit_smoothed = camera.limit_smoothed
	# Limits tighten again on release; smoothing keeps that from snapping the view.
	camera.limit_smoothed = true
	_limits_extended = true
	_apply_hud_limits()


## `window` is in viewport pixels; see `_view_window`.
func set_view_window(window: Rect2) -> void:
	if _view_window == window:
		return
	_view_window = window
	_apply_hud_limits()
	# The bar grows after the first beats are presented: if the framed actor now sits under
	# the HUD, bring it back into the open window.
	if _focused_id != &"" and is_instance_valid(_camera) and is_instance_valid(_camera_anchor):
		var node := _node(_focused_id)
		if is_instance_valid(node) and not _framed_rect().encloses(_body_rect(_focused_id, node)):
			_pan_camera_to(_offset_framing(_body_rect(_focused_id, node).get_center()))


## Camera limits that account for the strip and the bar: not a reframe (zoom, side limits
## and the player's anchor are untouched), just room for the HUD over the room's edge.
func _apply_hud_limits() -> void:
	if not _limits_extended or not is_instance_valid(_camera):
		return
	var viewport := _camera.get_viewport_rect().size
	var window := _window(viewport)
	var top := window.position.y
	var bottom := viewport.y - window.end.y
	_camera.limit_top = _base_limit_top - int(ceilf((top + HUD_CLEARANCE) / _camera.zoom.y))
	_camera.limit_bottom = _base_limit_bottom + int(ceilf((bottom + HUD_CLEARANCE) / _camera.zoom.y))


func _restore_limits() -> void:
	if not _limits_extended:
		return
	_limits_extended = false
	if is_instance_valid(_camera):
		_camera.limit_top = _base_limit_top
		_camera.limit_bottom = _base_limit_bottom
		_camera.limit_smoothed = _base_limit_smoothed


## A bound body in world space: its sprite's bounds plus its cell diamond, so "framed" means
## the whole figure and the ground it stands on, not just its feet.
func _body_rect(id: StringName, node: Node2D) -> Rect2:
	var feet := node.global_position
	var rect := Rect2(feet - Vector2(32, 16), Vector2(64, 32))
	if _ground != null:
		var half := Vector2(_ground.tile_set.tile_size) * 0.5
		rect = Rect2(feet - half, half * 2.0)
	var sprite := node.get_node_or_null("Sprite2D") as Sprite2D
	if sprite != null and sprite.texture != null:
		rect = rect.merge(sprite.get_global_transform() * sprite.get_rect())
	else:
		rect = rect.merge(Rect2(feet - Vector2(FALLBACK_BODY.x * 0.5, FALLBACK_BODY.y), FALLBACK_BODY))
	return rect


## The open window shrunk by the clearance, in world space: where a body must lie to count
## as clear of the HUD and the screen edges.
func _framed_rect() -> Rect2:
	return _view_rect().grow(-HUD_CLEARANCE * 0.5 / _camera.zoom.y)


## A bound actor's body rect in world space, or an empty rect when it is not bound.
func body_rect_of(id: StringName) -> Rect2:
	var node := _node(id)
	return _body_rect(id, node) if is_instance_valid(node) else Rect2()


## Whether `id`'s body is framed (inside the open window with clearance).
func is_framed(id: StringName) -> bool:
	if not is_instance_valid(_camera) or not is_instance_valid(_camera_anchor):
		return true
	var node := _node(id)
	return node == null or _framed_rect().encloses(_body_rect(id, node))


## The player may scroll with the move keys while it is their turn to act.
func set_free_scroll(enabled: bool) -> void:
	_free_scroll = enabled


func free_scroll_enabled() -> bool:
	return _free_scroll


## Reachable-cell tint is shown only while the player can act (owner 2026-11-01: show
## what the player needs now, not a permanent stage tint).
func set_range_visible(visible_now: bool) -> void:
	if _range_visible == visible_now:
		return
	_range_visible = visible_now
	queue_redraw()


func range_visible() -> bool:
	return _range_visible


## Hex slice H3: the ring of hexes the armed command reaches, in grid steps (0 clears it). It is
## drawn around the acting unit while the player can act, and only on hexes.
func set_reach(steps: int) -> void:
	steps = maxi(steps, 0)
	if _reach_steps == steps:
		return
	_reach_steps = steps
	queue_redraw()


func reach_steps() -> int:
	return _reach_steps


func pans_suppressed_for(actor_id: StringName) -> bool:
	return _suppressed.has(actor_id)


func _process(delta: float) -> void:
	if not _drawn_view.encloses(_visible_rect()):
		queue_redraw()
	if not _free_scroll or not is_instance_valid(_camera) or not is_instance_valid(_camera_anchor):
		return
	var direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if direction.is_zero_approx():
		return
	if _camera_tween != null and _camera_tween.is_valid():
		_camera_tween.kill()
	_camera_tween = null
	var step := direction * SCROLL_PIXELS_PER_SECOND * delta / _camera.zoom
	_camera.offset = _limited_offset(_camera.offset + step)


func cell_at_viewport(point: Vector2) -> Vector2i:
	var local_point := get_global_transform_with_canvas().affine_inverse() * point
	return _grid.world_to_cell(to_global(local_point))


func bind_grid(grid: IsoGrid, ground: TileMapLayer) -> void:
	_grid = grid
	_ground = ground
	queue_redraw()


func bind_actor(actor_id: StringName, node: Node2D) -> void:
	_nodes[actor_id] = node
	if is_instance_valid(node) and not _original_colors.has(node):
		# A locked hostile's dim is its gate, not its colour. It is bound with the rest of the
		# field at session start; its colour is recorded once it opens and can actually join.
		if node is Hostile and not (node as Hostile).is_unlocked():
			return
		_original_colors[node] = node.modulate


## A bound actor's node, or null once it is freed (Battle frees set-piece bodies with the
## session, which can be before this overlay leaves the tree).
func _node(id: StringName) -> Node2D:
	var node: Variant = _nodes.get(id)
	return node as Node2D if is_instance_valid(node) else null


func _exit_tree() -> void:
	_queue.clear()
	_end_hold()
	_settle_motion()
	for id: Variant in _kneeling.keys():
		_rest_pose(id)
	_kneeling.clear()
	for node: Variant in _original_colors:
		if not is_instance_valid(node):
			continue
		# `mark_downed()` owns a corpse's tint (see `Hostile._refresh_lock()`): leaving on
		# CONTINUE must not stand a slain or released mob back up in full colour (#652).
		if node is Hostile and (node as Hostile).state == Hostile.State.DOWNED:
			continue
		node.modulate = _original_colors[node]
	_release_camera(false)


## True while bodies are in motion or presented beats are still waiting their turn. A lone
## beat's reading hold does not count: the result outlives motion without gating input.
func is_animating() -> bool:
	for id: StringName in _seat_walkers.keys():
		var walker: Variant = _seat_walkers[id]
		if not is_instance_valid(_field) or not is_instance_valid(walker) \
				or not _field.is_seat_walking(walker as Node2D):
			_seat_walkers.erase(id)
	if not _seat_walkers.is_empty():
		return true
	if not _moves.is_empty() or not _flashes.is_empty() or not _queue.is_empty():
		return true
	for effect: Node in get_children():
		if effect.get_script() == SpellCastScript and effect.is_animating():
			return true
	return false


func cell_center(cell: Vector2i) -> Vector2:
	return to_local(_grid.cell_to_world(cell)) if _grid != null else Vector2.ZERO


func tile_at(cell: Vector2i) -> Dictionary:
	return (_tiles.get(cell, {}) as Dictionary).duplicate(true)


## Combat polish 2026-11-02: the walk of a hovered walk-in order. Empty clears it.
func set_approach_path(cells: Array[Vector2i], affordable: bool) -> void:
	_approach_path = cells
	_approach_affordable = affordable
	queue_redraw()


func approach_path() -> Array[Vector2i]:
	return _approach_path


func set_pointer(selected: Variant, hovered: Variant) -> void:
	_selected = selected
	_hovered = hovered
	queue_redraw()


## True until every received event has been presented and the last beat's hold has ended.
func is_presenting() -> bool:
	return _holding or not _queue.is_empty()


## #473 beat cursor: the event the field currently shows (null before the first). Read-only;
## it never reaches the controller.
func presented_event() -> CombatEvent:
	return _presented_event


func consume_event(event: CombatEvent) -> void:
	if not animate_events:
		_flush_queue()
		_present(event)
		return
	if _holding or not _queue.is_empty():
		_queue.append(event)
		return
	_present(event)


func _present(event: CombatEvent) -> void:
	_presented_event = event
	var snapshot: Dictionary = event.data.get("snapshot", {})
	var tiles: Variant = event.data.get("tiles", snapshot.get("tiles", []))
	if tiles is Array and not is_same(tiles, _tiles_source):
		_tiles_source = tiles
		_tiles.clear()
		_charged_cells.clear()
		for tile: Variant in tiles:
			if tile is Dictionary:
				var tile_cell := Vector2i(int(tile.get("x", 0)), int(tile.get("y", 0)))
				_tiles[tile_cell] = tile
				if int((tile as Dictionary).get("charge_level", 0)) > 0:
					_charged_cells[tile_cell] = true
	if snapshot.has("allies") or snapshot.has("enemies"):
		_actors.clear()
		var roster := PackedStringArray()
		# #612: surrendered enemies still on the field kneel there ("kneeling").
		for side: String in ["allies", "enemies", "kneeling"]:
			for actor: Dictionary in snapshot.get(side, []):
				var id := StringName(str(actor.get("id", "")))
				_actors[id] = actor
				roster.append(id)
		# Binding walks every field node; the roster only changes on admission and exit.
		if roster != _bound_roster:
			_bound_roster = roster
			_bind_field_actors(snapshot)
	_reachable.clear()
	_read_fields(snapshot)
	var movement: Dictionary = snapshot.get("movement", {})
	for row: Dictionary in movement.get("reachable", []):
		var cells: Array = row.get("path_cells", [])
		if not cells.is_empty() and cells.back() is Vector2i:
			_reachable[cells.back()] = true
	match event.type:
		&"turn_started", &"enemy_turn_started":
			_active_id = event.actor_id
			_target_id = &""
			_retire_result_cards()
			_focus_camera(event.actor_id, event.type == &"enemy_turn_started")
		&"action_resolved":
			_active_id = event.actor_id
			_target_id = event.target_id
			_focus_pair(event.actor_id, event.target_id)
		&"battle_finished":
			_active_id = &""
			_target_id = &""
			_release_camera(animate_events)
	if animate_events and not _reduced_motion() and is_instance_valid(_nodes.get(event.actor_id)) \
			and SpellCastScript.is_cast(event) and HitPulseScript.is_damaging_hit(event):
		_pending_defeats[event.target_id] = event.get_instance_id()
	_sync_actors(event)
	_sync_hp()
	var path: Array = event.data.get("path_cells", [])
	if animate_events and event.type == &"action_resolved" and path.is_empty():
		_play_action(event)
	queue_redraw()
	if animate_events:
		_hold(_beat_seconds(event, path))
	beat_presented.emit(event)


## How long `event` keeps the presentation before the next queued event is presented.
func _beat_seconds(event: CombatEvent, path: Array) -> float:
	match event.type:
		&"enemy_turn_started":
			return TURN_CUE_SECONDS
		&"action_resolved":
			if path.size() >= 2:
				return DS.DUR_FAST * (path.size() if _moves.has(event.actor_id) else 1)
			if SpellCastScript.is_cast(event) and is_instance_valid(_node(event.actor_id)):
				return SpellCastScript.DURATION + BEAT_READ_SECONDS
			if HitPulseScript.has_result(event):
				return BEAT_READ_SECONDS
			# A class command's flourish gets most of its beat before the next one plays.
			if _class_flourish_for(event) != "":
				return ClassFlourishScript.LIFETIME * 0.75
			if not event.target_id.is_empty():
				return DS.DUR_FAST * 2.0
	return 0.0


func _hold(seconds: float) -> void:
	if seconds <= 0.0 or not is_inside_tree():
		return
	_end_hold()
	_holding = true
	_beat = create_tween()
	_beat.tween_interval(seconds)
	_beat.tween_callback(_release_hold)


func _release_hold() -> void:
	_holding = false
	_beat = null
	while not _queue.is_empty() and not _holding:
		_present(_queue.pop_front())


func _end_hold() -> void:
	if _beat != null and _beat.is_valid():
		_beat.kill()
	_beat = null
	_holding = false


## Presents everything still waiting at once (replay, reduced presentation, teardown).
func _flush_queue() -> void:
	_end_hold()
	var pending := _queue.duplicate()
	_queue.clear()
	for event: CombatEvent in pending:
		_present(event)
	_end_hold()


## The rect the player currently sees, in world space, from the camera the overlay drives.
## Uses the intended centre (limited anchor + offset) rather than the smoothed one so a pan
## already in flight is not re-decided against a half-way frame.
func _view_rect() -> Rect2:
	var viewport := _camera.get_viewport_rect().size
	var window := _window(viewport)
	var center := _limited_anchor() + _camera.offset
	return Rect2(center + (window.position - viewport * 0.5) / _camera.zoom, window.size / _camera.zoom)


func _window(viewport: Vector2) -> Rect2:
	return _view_window if _view_window.has_area() else Rect2(Vector2.ZERO, viewport)


## The camera offset that puts world point `point` at the centre of the open window, kept
## inside the camera's own limits (Camera2D does not clamp `offset` itself).
func _offset_framing(point: Vector2) -> Vector2:
	var viewport := _camera.get_viewport_rect().size
	var shift := (_window(viewport).get_center() - viewport * 0.5) / _camera.zoom
	return _limited_offset(point - shift - _limited_anchor())


## Where the camera's own limits put `center` for this viewport and zoom.
func _limited_center(center: Vector2) -> Vector2:
	var half := _camera.get_viewport_rect().size * 0.5 / _camera.zoom
	var low := Vector2(_camera.limit_left, _camera.limit_top) + half
	var high := Vector2(_camera.limit_right, _camera.limit_bottom) - half
	return Vector2(
		center.x if low.x > high.x else clampf(center.x, low.x, high.x),
		center.y if low.y > high.y else clampf(center.y, low.y, high.y),
	)


## The camera's base centre: the anchor under the camera's limits (what `offset` adds to).
func _limited_anchor() -> Vector2:
	return _limited_center(_camera_anchor.global_position)


## `offset` clamped so the resulting view never leaves the camera's limits.
func _limited_offset(offset: Vector2) -> Vector2:
	var base := _limited_anchor()
	return _limited_center(base + offset) - base


func _focus_camera(actor_id: StringName, is_enemy: bool) -> void:
	if not is_instance_valid(_camera) or not is_instance_valid(_camera_anchor):
		return
	var node := _node(actor_id)
	if not is_instance_valid(node):
		return
	_focused_id = actor_id
	var view := _view_rect()
	var body := _body_rect(actor_id, node)
	if _framed_rect().encloses(body):
		_suppressed.erase(actor_id)
		return
	if is_enemy and not view.grow_individual(
		view.size.x * CAMERA_MARGIN_SCREENS, view.size.y * CAMERA_MARGIN_SCREENS,
		view.size.x * CAMERA_MARGIN_SCREENS, view.size.y * CAMERA_MARGIN_SCREENS
	).has_point(node.global_position):
		_suppressed[actor_id] = true
		return
	_suppressed.erase(actor_id)
	_pan_camera_to(_offset_framing(body.get_center()))


## An action beat frames both bodies: when the target is not clear of the HUD, the view
## pans to hold attacker and target together (clamped to the camera's limits). A
## suppressed attacker (D9) stays unframed.
func _focus_pair(actor_id: StringName, target_id: StringName) -> void:
	if not is_instance_valid(_camera) or not is_instance_valid(_camera_anchor):
		return
	if _suppressed.has(actor_id) or target_id == &"" or target_id == actor_id:
		return
	var actor := _node(actor_id)
	var target := _node(target_id)
	if not is_instance_valid(actor) or not is_instance_valid(target):
		return
	var pair := _body_rect(actor_id, actor).merge(_body_rect(target_id, target))
	if _framed_rect().encloses(pair):
		return
	_pan_camera_to(_offset_framing(pair.get_center()))


func _release_camera(animated: bool) -> void:
	_suppressed.clear()
	_focused_id = &""
	set_free_scroll(false)
	if not is_instance_valid(_camera):
		_limits_extended = false
		return
	if animated and is_instance_valid(_camera_anchor):
		# Pan back onto the player, then settle: no snap.
		_pan_camera_to(Vector2.ZERO)
		if _camera_tween != null and _camera_tween.is_valid():
			_camera_tween.tween_callback(_reset_camera_offset)
			return
	if _camera_tween != null and _camera_tween.is_valid():
		_camera_tween.kill()
	_camera_tween = null
	_reset_camera_offset()


func _reset_camera_offset() -> void:
	_restore_limits()
	if not is_instance_valid(_camera):
		return
	_camera.offset = Vector2.ZERO
	_camera.reset_smoothing()


func _pan_camera_to(offset: Vector2) -> void:
	if _camera_tween != null and _camera_tween.is_valid():
		_camera_tween.kill()
	_camera_tween = null
	if not animate_events or not is_inside_tree():
		_camera.offset = offset
		return
	_camera_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_camera_tween.tween_property(_camera, "offset", offset, DS.DUR_BASE)


func _bind_field_actors(snapshot: Dictionary) -> void:
	if not is_instance_valid(_field):
		return
	var party_nodes: Array[Node2D] = []
	party_nodes.append(_field.player())
	var followers := _field.party_followers()
	if followers != null:
		for follower: PartyFollower in followers.followers():
			party_nodes.append(follower)
	var allies: Array = snapshot.get("allies", [])
	for index: int in mini(allies.size(), party_nodes.size()):
		bind_actor(StringName(str(allies[index].get("id", ""))), party_nodes[index])
	for hostile: Hostile in _field.hostiles():
		bind_actor(hostile.combat_id, hostile)


func _sync_actors(event: CombatEvent) -> void:
	if _grid == null or not is_instance_valid(_ground):
		return
	for id: StringName in _actors:
		var node := _node(id)
		if not is_instance_valid(node):
			continue
		var actor: Dictionary = _actors[id]
		var cell: Variant = _actor_cell(actor)
		if cell == null:
			continue
		var path: Array = event.data.get("path_cells", [])
		if (
			animate_events and not _reduced_motion() and event.type == &"action_resolved"
			and id == event.actor_id and path.size() >= 2 and not _suppressed.has(id)
		):
			_stop_move(id)
			_stop_seat_walk(id, node)
			var points := PackedVector2Array([node.global_position])
			for index: int in range(1, path.size()):
				if path[index] is Vector2i:
					points.append(_grid.cell_to_world(path[index]))
			var tween := CombatMotionScript.along_path(self, points, _set_actor_position.bind(id))
			_moves[id] = tween
			tween.tween_callback(func() -> void: _moves.erase(id))
			var pose := _pose(id)
			if not pose.is_empty():
				CombatPosesScript.step_bob(
					pose["tween"], pose["sprite"], pose["base"], points.size() - 1,
					DS.DUR_FAST * maxi(1, points.size() - 1)
				)
		elif not _moves.has(id):
			_place(id, node, _grid.cell_to_world(cell))
		# Keep the actor's scene-authored art; facing is a presentation property only.
		# A unit with authored directions takes its UnitFrames idle frame; a set with
		# none keeps the mirror flip, and a body at rest turns into it.
		var sprite := node.find_child("Sprite2D", true, false) as Sprite2D
		if sprite != null and actor.has("facing"):
			var facing := str(actor["facing"])
			var unit_id := sprite.texture.resource_path.get_base_dir().get_file() if sprite.texture != null else ""
			if not UnitFrames.directions_for(unit_id).is_empty():
				UnitArt.apply_idle_facing(sprite, facing)
			else:
				var flip := facing.contains("w")
				if sprite.flip_h != flip:
					# A body already posing (walking, striking) or down just flips; one at rest turns.
					var held := _poses.has(id) or _moves.has(id) or _slumped.has(id) or _kneeling.has(id)
					var turning := {} if held else _pose(id)
					if turning.is_empty():
						sprite.flip_h = flip
					else:
						CombatPosesScript.turn(turning["tween"], turning["sprite"], turning["base"], flip)
		# A hostile the field already downed is down, whatever HP this beat's snapshot holds: a
		# context resolution (the Bloodbellow released) ends its group without a killing blow,
		# so the beat that presents it still reports the body at full HP (#652).
		var field_downed := node is Hostile and (node as Hostile).state == Hostile.State.DOWNED
		if int(actor.get("hp", 1)) <= 0 or field_downed:
			_kneeling.erase(id)
			if not _pending_defeats.has(id):
				_stop_flash(id)
				_fall(id, node)
		else:
			if _slumped.has(id):
				_rest_pose(id)
			_downed.erase(id)
			_stop_fade(id)
			if not _flashes.has(id):
				node.modulate = _original_colors.get(node, Color.WHITE)
			if bool(actor.get("surrendered", false)):
				_kneel(id, node)


## #281 G9: a felled body fades to KO_TINT once, then stays there.
func _fall(id: StringName, node: Node2D) -> void:
	var fallen: Color = _original_colors.get(node, Color.WHITE) * KO_TINT
	if _fades.has(id):
		return
	# Already down, or first seen down (a replayed or joined session): settle without a fade.
	if _downed.has(id) or not _hp_target.has(id) or not animate_events or _reduced_motion():
		node.modulate = fallen
		_downed[id] = true
		return
	_downed[id] = true
	var pose := _pose(id)
	if not pose.is_empty():
		var striker := _node(_active_id)
		var away_x := node.global_position.x - striker.global_position.x if is_instance_valid(striker) and striker != node else 1.0
		CombatPosesScript.slump(pose["tween"], pose["sprite"], pose["base"], away_x)
		_slumped[id] = true
	var fade := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_fades[id] = fade
	fade.tween_property(node, "modulate", fallen, DS.DUR_SLOW * 2.0)
	fade.tween_callback(func() -> void: _fades.erase(id))


func _stop_fade(id: StringName) -> void:
	var tween := _fades.get(id) as Tween
	if tween != null and tween.is_valid():
		tween.kill()
	_fades.erase(id)


## #281 G10: each bar eases from what it showed to the presented HP; the lost slice lingers.
func _sync_hp() -> void:
	for id: StringName in _actors:
		var hp := float(int((_actors[id] as Dictionary).get("hp", 0)))
		if _hp_target.get(id, -1.0) == hp:
			continue
		var animate := _shown_hp.has(id) and animate_events and not _reduced_motion() and is_inside_tree()
		_hp_target[id] = hp
		_stop_hp(id)
		if not animate:
			_shown_hp[id] = hp
			_ghost_hp[id] = hp
			continue
		_ghost_hp[id] = maxf(float(_ghost_hp.get(id, hp)), float(_shown_hp[id]))
		var tick := create_tween().set_parallel(true)
		_hp_tweens[id] = tick
		tick.tween_method(_set_shown_hp.bind(id, _shown_hp), float(_shown_hp[id]), hp, DS.DUR_SLOW) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tick.tween_method(_set_shown_hp.bind(id, _ghost_hp), float(_ghost_hp[id]), minf(hp, float(_ghost_hp[id])), DS.DUR_SLOW) \
			.set_delay(DS.DUR_SLOW + DS.DUR_BASE)
		tick.chain().tween_callback(func() -> void:
			_hp_tweens.erase(id)
			_ghost_hp[id] = hp
			queue_redraw()
		)


func _set_shown_hp(value: float, id: StringName, into: Dictionary) -> void:
	into[id] = value
	queue_redraw()


func _stop_hp(id: StringName) -> void:
	var tween := _hp_tweens.get(id) as Tween
	if tween != null and tween.is_valid():
		tween.kill()
	_hp_tweens.erase(id)


func _play_action(event: CombatEvent) -> void:
	var attacker := _node(event.actor_id)
	var target := _node(event.target_id)
	var class_id := _class_flourish_for(event)
	if not class_id.is_empty() and is_instance_valid(attacker) and not _reduced_motion():
		var flourish := ClassFlourishScript.new()
		flourish.name = "ClassFlourish"
		if flourish.setup(class_id, _result_anchor.bind(event.actor_id), FIELD_EFFECT_SCALE):
			add_child(flourish)
		else:
			flourish.free()
	if is_instance_valid(attacker) and SpellCastScript.is_cast(event):
		var targets: Array[Callable] = []
		for cell: Vector2i in FireField.cells_from_data(event.data.get("cells", [])):
			targets.append(cell_center.bind(cell))
		if targets.is_empty():
			targets.append(_result_anchor.bind(event.target_id if is_instance_valid(target) else event.actor_id))
		var lift := _pose(event.actor_id)
		if not lift.is_empty():
			var palette := SpellCastScript.palette_for(event)
			var glow: Color = palette[0]["glow"] if not palette.is_empty() else DS.PARCHMENT
			CombatPosesScript.cast_lift(
				lift["tween"], lift["sprite"], lift["base"], glow,
				SpellCastScript.WINDUP + SpellCastScript.TRAVEL
			)
		var spell := SpellCastScript.new()
		spell.name = "SpellCast"
		spell.setup(event, _result_anchor.bind(event.actor_id), targets, FIELD_EFFECT_SCALE)
		spell.impact_reached.connect(_present_action_result.bind(event), CONNECT_ONE_SHOT)
		add_child(spell)
		return
	if not _reduced_motion() and is_instance_valid(attacker) and is_instance_valid(target) and attacker != target:
		_stop_move(event.actor_id)
		var home := attacker.global_position
		var cell: Variant = _actor_cell(_actors.get(event.actor_id, {}))
		if _grid != null and cell != null:
			home = _grid.cell_to_world(cell)
		var lunge := create_tween()
		_moves[event.actor_id] = lunge
		lunge.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		var toward := home + (target.global_position - home).limit_length(DS.SPACE_4)
		lunge.tween_method(_set_actor_position.bind(event.actor_id), attacker.global_position, toward, DS.DUR_FAST)
		lunge.tween_method(_set_actor_position.bind(event.actor_id), toward, home, DS.DUR_FAST)
		lunge.tween_callback(func() -> void: _moves.erase(event.actor_id))
		var lean := _pose(event.actor_id)
		if not lean.is_empty():
			CombatPosesScript.lunge(lean["tween"], lean["sprite"], lean["base"], target.global_position.x - home.x)
	_present_action_result(event)


func _present_action_result(event: CombatEvent) -> void:
	if _pending_defeats.get(event.target_id, 0) == event.get_instance_id():
		_pending_defeats.erase(event.target_id)
		_sync_actors(CombatEvent.new())
	var target := _node(event.target_id)
	if not is_instance_valid(target):
		return
	if HitPulseScript.is_damaging_hit(event) and not _reduced_motion():
		if not SpellCastScript.is_cast(event):
			var pulse := HitPulseScript.new()
			pulse.name = "HitPulse"
			pulse.position = _result_anchor(event.target_id)
			add_child(pulse)
		_stop_flash(event.target_id)
		# A defeated target keeps its fallen opacity; feedback must not revive its tint.
		if int((_actors.get(event.target_id, {}) as Dictionary).get("hp", 1)) > 0:
			var struck := _pose(event.target_id)
			if not struck.is_empty():
				var striker := _node(event.actor_id)
				var away := (
					target.global_position - striker.global_position
					if is_instance_valid(striker) and striker != target else Vector2.ZERO
				)
				CombatPosesScript.recoil(struck["tween"], struck["sprite"], struck["base"], away)
			var color: Color = _original_colors.get(target, Color.WHITE)
			var flash := create_tween()
			_flashes[event.target_id] = flash
			target.modulate = color * DS.PARCHMENT
			flash.tween_property(target, "modulate", color, DS.DUR_BASE)
			flash.tween_callback(func() -> void: _flashes.erase(event.target_id))
	if not HitPulseScript.has_result(event):
		return
	# #281 G1: one result card on the field at a time. The next beat's card replaces the
	# last one instead of stacking over it (adjacent combatants share screen space).
	for previous: Node in get_children():
		if previous.has_meta("result_target"):
			remove_child(previous)
			previous.queue_free()
	var pop := CombatResultScene.instantiate()
	if _theme == null:
		_theme = ThemeBuilder.build()
	pop.theme = _theme
	add_child(pop)
	pop.setup(event, _result_anchor.bind(event.target_id),
		func() -> Rect2: return get_viewport_rect()
	)


## Fades out result cards from earlier beats (a new turn has begun).
func _retire_result_cards() -> void:
	for card: Node in get_children():
		if not card.has_meta("result_target") or card.has_meta("retiring"):
			continue
		card.set_meta("retiring", true)
		if not animate_events or not is_inside_tree():
			remove_child(card)
			card.queue_free()
			continue
		var fade := create_tween()
		fade.tween_property(card, "modulate:a", 0.0, DS.DUR_BASE)
		fade.tween_callback(card.queue_free)


func _result_anchor(id: StringName) -> Variant:
	var target := _node(id)
	return to_local(target.global_position) + Vector2(0, -DS.SPACE_8) if is_instance_valid(target) else null


## Puts a body on its cell. The first time this session, a body away from its cell walks there
## (hex slice H3: nobody jumps at the fight's start), through FieldMap's seat walk. A body still on
## that walk keeps walking, toward wherever its cell now is. Seat walks are the field's present
## motion, not a beat, so the replay that runs when the HUD binds does not cut them short; only
## reduced motion does (`FieldMap.walk_to_seat` places at once then). Later syncs place a body at
## once, as before.
func _place(id: StringName, node: Node2D, target: Vector2) -> void:
	var field_walks := is_instance_valid(_field)
	if field_walks and _field.is_seat_walking(node):
		_placed[id] = true
		_seat_walkers[id] = node
		_field.walk_to_seat(node, target)
		return
	var first := not _placed.has(id)
	_placed[id] = true
	var distance := node.global_position.distance_to(target)
	if not first or distance < 0.5 or _reduced_motion() or not is_inside_tree():
		node.global_position = target
		return
	if field_walks:
		_field.walk_to_seat(node, target)
		_seat_walkers[id] = node
		return
	if not animate_events:
		node.global_position = target
		return
	var seconds := clampf(distance / SEAT_WALK_SPEED, DS.DUR_FAST, DS.DUR_SLOW * 2.0)
	var walk := create_tween()
	walk.tween_method(_set_actor_position.bind(id), node.global_position, target, seconds)
	walk.tween_callback(_end_seat_walk.bind(id, walk))
	_moves[id] = walk


func _end_seat_walk(id: StringName, walk: Tween) -> void:
	if _moves.get(id) == walk:
		_moves.erase(id)
	queue_redraw()


func _stop_seat_walk(id: StringName, node: Node2D) -> void:
	_seat_walkers.erase(id)
	if is_instance_valid(_field) and is_instance_valid(node):
		_field.stop_seat_walk(node)


func _set_actor_position(value: Vector2, id: StringName) -> void:
	var node := _node(id)
	if is_instance_valid(node):
		node.global_position = value
		queue_redraw()


func _reduced_motion() -> bool:
	return bool(GameState.get_setting("accessibility", "reduced_motion", false))


func _on_setting_changed(section: String, key: String, value: Variant) -> void:
	if section == "accessibility" and key == "reduced_motion" and bool(value):
		if is_instance_valid(_field):
			_field.finish_seat_walks()
		_seat_walkers.clear()
		_settle_motion()
		for effect: Node in get_children():
			if effect.get_script() == HitPulseScript:
				effect.queue_free()


func _settle_motion() -> void:
	for id: StringName in _moves.keys():
		_stop_move(id)
	# Seat walks are the field's and outlive a replay; reduced motion ends them (below).
	for id: Variant in _poses.keys() + _slumped.keys():
		_rest_pose(id)
	for id: StringName in _flashes.keys():
		_stop_flash(id)
	for id: StringName in _fades.keys():
		_stop_fade(id)
	for id: StringName in _hp_tweens.keys():
		_stop_hp(id)
	for id: Variant in _hp_target:
		_shown_hp[id] = _hp_target[id]
		_ghost_hp[id] = _hp_target[id]
	_pending_defeats.clear()
	_sync_actors(CombatEvent.new())
	queue_redraw()


func _stop_move(id: StringName) -> void:
	var tween := _moves.get(id) as Tween
	if tween != null and tween.is_valid():
		tween.kill()
	_moves.erase(id)


## The class whose flourish `event` plays: a class command (KitGate) by an actor whose class
## resource names a patron. Empty for everything else (strikes, tone casts, moves, enemies).
func _class_flourish_for(event: CombatEvent) -> String:
	if event.type != &"action_resolved":
		return ""
	var action := CombatActionCatalog.by_id(StringName(str(event.data.get("action_id", ""))))
	if action == null or not KitGate.is_class_command(action):
		return ""
	var actor: Dictionary = _actors.get(event.actor_id, {})
	var resource: Variant = actor.get("class_resource", {})
	var patron := str((resource as Dictionary).get("patron_id", "")) if resource is Dictionary else ""
	if patron.is_empty():
		return ""
	return str(ClassCatalog.class_for_patron_value(patron).get("id", ""))


## A fresh pose for `id` on its Sprite2D, as {tween, sprite, base}; empty when motion is off or
## the body has no sprite. Any running pose stops and the sprite returns to rest first.
func _pose(id: StringName) -> Dictionary:
	if not animate_events or _reduced_motion() or not is_inside_tree():
		return {}
	var node := _node(id)
	var sprite := node.find_child("Sprite2D", true, false) as Sprite2D if is_instance_valid(node) else null
	if sprite == null:
		return {}
	_stop_pose(id)
	if not _sprite_base.has(id):
		_sprite_base[id] = CombatPosesScript.capture(sprite)
	var base: Dictionary = _sprite_base[id]
	CombatPosesScript.restore(sprite, base)
	var tween := create_tween()
	_poses[id] = tween
	tween.finished.connect(func() -> void:
		if _poses.get(id) == tween:
			_poses.erase(id)
	)
	return {"tween": tween, "sprite": sprite, "base": base}


func _stop_pose(id: StringName) -> void:
	var tween := _poses.get(id) as Tween
	if tween != null and tween.is_valid():
		tween.kill()
	_poses.erase(id)


## #612: a surrendered body kneels where it stands, at once and for as long as it waits.
func _kneel(id: StringName, node: Node2D) -> void:
	if _kneeling.has(id):
		return
	var sprite := node.find_child("Sprite2D", true, false) as Sprite2D
	if sprite == null:
		return
	_stop_pose(id)
	if not _sprite_base.has(id):
		_sprite_base[id] = CombatPosesScript.capture(sprite)
	CombatPosesScript.kneel(sprite, _sprite_base[id])
	_kneeling[id] = true


## Back to the resting transform, standing (a revive, reduced motion, or the fight's end).
func _rest_pose(id: StringName) -> void:
	_stop_pose(id)
	_slumped.erase(id)
	var node := _node(id)
	var sprite := node.find_child("Sprite2D", true, false) as Sprite2D if is_instance_valid(node) else null
	if sprite != null and _sprite_base.has(id):
		CombatPosesScript.restore(sprite, _sprite_base[id])


func _stop_flash(id: StringName) -> void:
	var tween := _flashes.get(id) as Tween
	if tween != null and tween.is_valid():
		tween.kill()
	_flashes.erase(id)


func _actor_cell(actor: Dictionary) -> Variant:
	var value: Variant = actor.get("position")
	if value is Vector2i:
		return value
	if value is Vector2:
		return Vector2i(value)
	var token := str(value)
	if _parsed_cells.has(token):
		return _parsed_cells[token]
	var cell: Variant = null
	if token.begins_with("c:"):
		var parts := token.trim_prefix("c:").split(",")
		if parts.size() >= 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
			cell = Vector2i(parts[0].to_int(), parts[1].to_int())
	_parsed_cells[token] = cell
	return cell


## A cell's outline in this overlay's space: the iso diamond, or the hex (hex slice H3).
func _cell_shape(cell: Vector2i) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point: Vector2 in _grid.cell_outline(cell):
		points.append(to_local(point))
	return points


## The rim drawn around an acting unit or its target: the cell's outline, twice a hex on hexes.
func _rim_shape(cell: Vector2i) -> PackedVector2Array:
	var points := _cell_shape(cell)
	if not _grid.hex_mode:
		return points
	var center := cell_center(cell)
	for index: int in points.size():
		points[index] = center + (points[index] - center) * HEX_RIM_SCALE
	return points


## The edges where a set of hexes ends, as segment pairs for `draw_multiline` (a reach ring).
func _hex_boundary(cells: Dictionary) -> PackedVector2Array:
	var segments := PackedVector2Array()
	for cell: Vector2i in cells:
		var outline := _cell_shape(cell)
		for edge: int in outline.size():
			if cells.has(cell + HexMath.DIRECTIONS[HexLayout.EDGE_NEIGHBOR[edge]]):
				continue
			segments.append(outline[edge])
			segments.append(outline[(edge + 1) % outline.size()])
	return segments


func _read_fields(snapshot: Dictionary) -> void:
	if not snapshot.has("fire") and not snapshot.has("light"):
		return
	_fire_cells.clear()
	_mark_cells.clear()
	_light_cells.clear()
	_shroud_cells.clear()
	var fire: Dictionary = snapshot.get("fire", {})
	for line: Variant in fire.get("lines", []):
		if line is Dictionary:
			for cell: Vector2i in FireField.cells_from_data((line as Dictionary).get("cells", [])):
				_fire_cells[cell] = true
	for mark: Variant in fire.get("marks", []):
		if mark is Dictionary:
			for cell: Vector2i in FireField.cells_from_data((mark as Dictionary).get("cells", [])):
				_mark_cells[cell] = true
	var light: Dictionary = snapshot.get("light", {})
	for field: Variant in light.get("fields", []):
		if not (field is Dictionary):
			continue
		var center: Variant = LightField.cell_from_data((field as Dictionary).get("center", {}))
		if not (center is Vector2i):
			continue
		var radius := GridMetric.radius(int((field as Dictionary).get("radius", 0)))
		for cell: Vector2i in GridMetric.within(center as Vector2i, radius):
			_light_cells[cell] = true
	for field: Variant in light.get("shrouds", []):
		if not (field is Dictionary):
			continue
		var center: Variant = LightField.cell_from_data((field as Dictionary).get("center", {}))
		if not (center is Vector2i):
			continue
		var radius := GridMetric.radius(int((field as Dictionary).get("radius", 0)))
		for cell: Vector2i in GridMetric.within(center as Vector2i, radius):
			_shroud_cells[cell] = true


## The local rect the viewport shows. Before the overlay is in a viewport, an unbounded rect.
func _visible_rect() -> Rect2:
	if not is_inside_tree():
		return Rect2(-1e9, -1e9, 2e9, 2e9)
	return get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()


func _draw() -> void:
	if _grid == null or not is_instance_valid(_ground):
		return
	_drawn_view = _visible_rect().grow(CULL_MARGIN)
	# Only cells something marks are visited: a hex field has tens of thousands of tiles.
	var marked: Dictionary = {}
	for layer: Dictionary in [
		_reachable if _range_visible else {}, _shroud_cells, _light_cells, _fire_cells,
		_mark_cells, _charged_cells,
	]:
		marked.merge(layer)
	for cell: Vector2i in _approach_path:
		marked[cell] = true
	for pointer: Variant in [_selected, _hovered]:
		if pointer is Vector2i:
			marked[pointer] = true
	for cell: Vector2i in marked:
		if not _tiles.has(cell) or not _drawn_view.has_point(cell_center(cell)):
			continue
		var tile: Dictionary = _tiles[cell]
		var diamond := _cell_shape(cell)
		if _range_visible and _reachable.has(cell):
			_queue_tint(diamond, Color(DS.TILE_SELECT_RIM, 0.12))
		if _shroud_cells.has(cell):
			_queue_tint(diamond, Color(0.22, 0.16, 0.36, 0.30))
		if _light_cells.has(cell):
			_queue_tint(diamond, Color(1.0, 0.94, 0.70, 0.22))
		if _fire_cells.has(cell):
			_queue_tint(diamond, Color(0.94, 0.42, 0.16, 0.34))
		elif _mark_cells.has(cell):
			_queue_tint(diamond, Color(0.94, 0.42, 0.16, 0.14))
		var charge := int(tile.get("charge_level", 0))
		if charge > 0:
			var element_color := Color(str(tile.get("element_color", DS.MOTE_3.to_html())))
			_queue_tint(diamond, DS.charge_tint(element_color, charge))
		if _approach_path.has(cell):
			var walk_tint := DS.TILE_SELECT_RIM if _approach_affordable else DS.CINDER_3
			_queue_tint(diamond, Color(walk_tint, 0.26))
			if cell == _approach_path.back():
				var rim := diamond.duplicate()
				rim.append(rim[0])
				_flush_tints()
				draw_polyline(rim, walk_tint, 2.0)
		if cell == _selected or cell == _hovered:
			diamond.append(diamond[0])
			_flush_tints()
			draw_polyline(diamond, DS.TILE_SELECT_RIM, 2.0)
	_flush_tints()
	_draw_reach_ring()
	# #281 G2: everything attached to a combatant is drawn at its body, so it travels with a
	# move slide or lunge instead of waiting at the destination cell.
	var intents: Array[Array] = []
	for id: StringName in _actors:
		var actor: Dictionary = _actors[id]
		var cell: Variant = _actor_cell(actor)
		if cell == null:
			continue
		var anchor := _body_anchor(id, cell)
		if not _drawn_view.has_point(anchor):
			continue
		var shown := float(_shown_hp.get(id, int(actor.get("hp", 0))))
		var ghost := float(_ghost_hp.get(id, shown))
		if shown <= 0.0 and ghost <= 0.0:
			continue
		_draw_hp(anchor, shown, ghost, maxi(1, int(actor.get("max_hp", int(actor.get("hp", 1))))))
		if int(actor.get("hp", 0)) > 0:
			_draw_facing(anchor, cell, str(actor.get("facing", "")))
			if not str(actor.get("intent_kind", "")).is_empty():
				intents.append([anchor, str(actor["intent_kind"])])
	# #605: every intent glyph after every bar, so a neighbour's bar never cuts one.
	for intent: Array in intents:
		_draw_intent(intent[0], intent[1])
	for id: StringName in [_active_id, _preview_id if not _preview_id.is_empty() else _target_id]:
		if not _actors.has(id):
			continue
		var cell: Variant = _actor_cell(_actors[id])
		if cell != null:
			var diamond := _rim_shape(cell)
			diamond.append(diamond[0])
			var shift := _body_anchor(id, cell) - cell_center(cell)
			for index: int in diamond.size():
				diamond[index] += shift
			draw_polyline(diamond, DS.BRONZE_3 if id == _active_id else DS.CINDER_3, 3.0)


## #663: a marked cell's fill, queued as fan triangles; `_flush_tints()` draws everything queued as
## one triangle array, in the order queued, so the pixels match one `draw_colored_polygon` per
## cell. A polygon never batches: a reach range of 317 cells cost 317 draw calls on every frame.
## Cell shapes are convex (diamonds and hexes), so a fan from the first corner covers each.
func _queue_tint(shape: PackedVector2Array, color: Color) -> void:
	for index: int in range(1, shape.size() - 1):
		_tint_points.append_array([shape[0], shape[index], shape[index + 1]])
		_tint_colors.append_array([color, color, color])


## Draws the queued fills. Called before anything that must sit above them (a rim) and at the end.
func _flush_tints() -> void:
	if _tint_points.is_empty():
		return
	var indices := PackedInt32Array()
	indices.resize(_tint_points.size())
	for index: int in indices.size():
		indices[index] = index
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, _tint_points, _tint_colors)
	_tint_points = PackedVector2Array()
	_tint_colors = PackedColorArray()


## Hex slice H3: the armed command's reach around the acting unit, on the player's turn.
func _draw_reach_ring() -> void:
	if not _grid.hex_mode or not _range_visible or _reach_steps <= 0 or not _actors.has(_active_id):
		return
	var center: Variant = _actor_cell(_actors[_active_id])
	if not (center is Vector2i):
		return
	var inside: Dictionary = {}
	for cell: Vector2i in GridMetric.within(center as Vector2i, _reach_steps):
		inside[cell] = true
	var segments := _hex_boundary(inside)
	if segments.size() >= 2:
		draw_multiline(segments, Color(DS.TILE_SELECT_RIM, 0.7), 1.5)


## Where a combatant's body stands now: its bound node (mid-slide or mid-lunge), else its cell.
func _body_anchor(id: StringName, cell: Vector2i) -> Vector2:
	var node := _node(id)
	return to_local(node.global_position) if is_instance_valid(node) else cell_center(cell)


func _draw_hp(anchor: Vector2, shown: float, ghost: float, max_hp: int) -> void:
	var bar := Rect2(anchor + Vector2(-18, -38), Vector2(36, 5))
	draw_rect(bar.grow(1), DS.STONE_0)
	draw_rect(bar, DS.STONE_1)
	if ghost > shown:
		var ghost_rect := bar
		ghost_rect.size.x = bar.size.x * clampf(ghost / max_hp, 0, 1)
		draw_rect(ghost_rect, DS.STATE_FEEDBACK)
	var fill := bar
	fill.size.x = bar.size.x * clampf(shown / max_hp, 0, 1)
	draw_rect(fill, DS.STATE_CONSTANT)
	var label := str(ceili(shown))
	# Beside the bar, not above it: adjacent combatants' bars sit one iso step apart, and a
	# number above one bar lands on its neighbour's.
	var origin := bar.position + Vector2(bar.size.x + DS.SPACE_2, bar.size.y + 4)
	draw_string_outline(NUMERIC_FONT, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, DS.STONE_0)
	draw_string(NUMERIC_FONT, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, DS.PARCHMENT)


## #605 SR5: the enemy's coarse intent, left of its HP bar on a dark disc so the
## parchment glyph reads on any ground. Nothing for allies (their rows carry no kind).
func _draw_intent(anchor: Vector2, kind: String) -> void:
	var icon: Texture2D = INTENT_ICONS.get(kind)
	if icon == null:
		return
	# Left of the bar, level with it (the HP number takes the right): above the bar it would land
	# on the neighbour's bar, as the HP number's note says.
	var center := anchor + Vector2(-18 - DS.SPACE_1 - 13, -38 + 2.5)
	draw_circle(center, 13.0, Color(DS.STONE_0, 0.78))
	draw_texture(icon, center - Vector2(12, 12))


## #281 G7: the chevron points along the grid neighbour the facing names, at the cell's rim.
func _draw_facing(anchor: Vector2, cell: Vector2i, facing: String) -> void:
	if not FACING_STEPS.has(facing) or _grid == null:
		return
	var reach := facing_vector(cell, facing) * 0.5
	if reach.is_zero_approx():
		return
	var direction := reach.normalized()
	var side := direction.orthogonal() * 9.0
	var tip := anchor + reach + direction * 16.0
	var base := anchor + reach - direction * 2.0
	var arrow := PackedVector2Array([tip, base + side, base - side])
	draw_colored_polygon(arrow, DS.BRONZE_4)
	arrow.append(arrow[0])
	draw_polyline(arrow, DS.STONE_0, 1.5)


## The local-space step from `cell` to the neighbour its facing names (zero when unknown).
func facing_vector(cell: Vector2i, facing: String) -> Vector2:
	if not FACING_STEPS.has(facing) or _grid == null:
		return Vector2.ZERO
	return cell_center(cell + (FACING_STEPS[facing] as Vector2i)) - cell_center(cell)
