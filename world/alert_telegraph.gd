class_name AlertTelegraph
extends Node2D
## The warning before an ambient fight (#609, owner 2026-12-22): as the party nears a hostile, it
## and everyone who would hear the fight turn, raise themselves and show a mark, and one faint
## dashed line on the ground encloses their earshot. In a fight only the foes on their way keep
## the mark.
##
## FieldMap owns this node. It reads the alert rules and changes none of them. Hostiles do no work
## of their own for it (F0 D9): this one node looks a few times a second.

## How far outside a hostile's alert radius the warning starts, in px. PROVISIONAL.
const WARNING_MARGIN := 160.0
const TICK_SECONDS := 0.15
const LINE_ALPHA := 0.6
const LINE_WIDTH := 3.0
const DASH := 14.0
const CIRCLE_POINTS := 48

var _field: FieldMap
var _wary: Array[Hostile] = []
## Global outlines, one per group that would fight together.
var _earshot: Array[PackedVector2Array] = []
var _wait := 0.0


func _init(field: FieldMap = null) -> void:
	_field = field
	# With the hex grid: over the floor, under every body and prop.
	z_index = -1


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = TICK_SECONDS
	refresh()


func earshot() -> Array[PackedVector2Array]:
	return _earshot


func refresh() -> void:
	var wary: Array[Hostile] = []
	var outlines: Array[PackedVector2Array] = []
	var player := _field.player()
	if player != null and _field.in_combat_mode():
		wary = _field.next_to_hear()
	elif player != null and not _field.no_combat_zone():
		var listening: Array[Hostile] = []
		for hostile: Hostile in _field.hostiles():
			if hostile.is_listening() and hostile.visible:
				listening.append(hostile)
		for hostile: Hostile in listening:
			if wary.has(hostile) or player.global_position.distance_to(hostile.global_position) \
					> hostile.alert_radius + WARNING_MARGIN:
				continue
			var group := _who_joins(hostile, listening)
			for member: Hostile in group:
				if not wary.has(member):
					wary.append(member)
			# Alone there is nobody to hear it, so a line would say nothing.
			if group.size() > 1:
				outlines.append(_outline(group))
	for hostile: Variant in _wary:
		if is_instance_valid(hostile) and not wary.has(hostile):
			(hostile as Hostile).set_wary(false)
	for hostile: Hostile in wary:
		hostile.set_wary(true, player.global_position)
	_wary = wary
	if outlines != _earshot:
		_earshot = outlines
		queue_redraw()


## `first` and everyone its fight would reach, hop by hop.
func _who_joins(first: Hostile, listening: Array[Hostile]) -> Array[Hostile]:
	var group: Array[Hostile] = [first]
	var next := 0
	while next < group.size():
		for other: Hostile in listening:
			if not group.has(other) and group[next].can_be_heard_by(other):
				group.append(other)
		next += 1
	return group


## One line around the group's chain radii. Each member stands inside an earlier member's circle,
## so the circles always merge into a single outline.
func _outline(group: Array[Hostile]) -> PackedVector2Array:
	var outline := _circle(group[0])
	for index: int in range(1, group.size()):
		for polygon: PackedVector2Array in Geometry2D.merge_polygons(outline, _circle(group[index])):
			if not Geometry2D.is_polygon_clockwise(polygon):
				outline = polygon
				break
	return outline


func _circle(hostile: Hostile) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index: int in CIRCLE_POINTS:
		points.append(
			hostile.global_position + Vector2.from_angle(TAU * index / CIRCLE_POINTS) * hostile.chain_radius
		)
	return points


func _draw() -> void:
	var color := Color(DS.PARCHMENT, LINE_ALPHA)
	for outline: PackedVector2Array in _earshot:
		# Dashes run on across the short sides of the polygon; restarting at each corner would
		# close the gaps and draw a solid line.
		var travelled := 0.0
		for index: int in outline.size():
			var from := to_local(outline[index])
			var to := to_local(outline[(index + 1) % outline.size()])
			var length := from.distance_to(to)
			var at := 0.0
			while at < length:
				var into := fmod(travelled + at, DASH * 2.0)
				var step := minf((DASH if into < DASH else DASH * 2.0) - into, length - at)
				step = maxf(step, 0.01)
				if into < DASH:
					draw_line(from.lerp(to, at / length), from.lerp(to, (at + step) / length), color, LINE_WIDTH)
				at += step
			travelled += length
