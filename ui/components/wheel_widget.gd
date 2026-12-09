class_name WheelWidget
extends Control
## FR-604's Wheel widget (#100): draws the ten-element Wheel as a ring in the DS
## visual language and marks a member's major/minor element affinities. Pure
## presentation over `ElementWheel.ORDER` — no element logic lives here.

const RING_COLOR := DS.IRON_2
const SPOKE_COLOR := DS.IRON_1
const NODE_COLOR := DS.IRON_3
const MAJOR_COLOR := DS.BRONZE_3
const MINOR_COLOR := DS.VIOLET_3
const NODE_RADIUS := 7.0
const MARK_RADIUS := 12.0

var _major: StringName = &""
var _minor: StringName = &""


func _init() -> void:
	custom_minimum_size = Vector2(260, 260)


func set_elements(major: Variant, minor: Variant) -> void:
	_major = ElementWheel.normalize(major)
	_minor = ElementWheel.normalize(minor)
	queue_redraw()


func major_element() -> StringName:
	return _major


func minor_element() -> StringName:
	return _minor


## The largest ring that leaves room for every name beyond its node.
func ring_radius() -> float:
	var radius := minf(size.x, size.y) / 2.0 - MARK_RADIUS
	for index in ElementWheel.ORDER.size():
		var direction := _direction(index)
		var extent := _name_size(index)
		var room := (size - extent) / 2.0
		var reach := minf(
			room.x / maxf(absf(direction.x), 0.001), room.y / maxf(absf(direction.y), 0.001)
		)
		radius = minf(radius, reach - _name_distance(direction, extent))
	return radius


## Where each element's name is drawn, in `ElementWheel.ORDER`.
func label_boxes() -> Array[Rect2]:
	var radius := ring_radius()
	var boxes: Array[Rect2] = []
	for index in ElementWheel.ORDER.size():
		var direction := _direction(index)
		var extent := _name_size(index)
		var middle := size / 2.0 + direction * (radius + _name_distance(direction, extent))
		boxes.append(Rect2(middle - extent / 2.0, extent))
	return boxes


func _direction(index: int) -> Vector2:
	return Vector2.from_angle(TAU * float(index) / float(ElementWheel.ORDER.size()) - PI / 2.0)


func _name_size(index: int) -> Vector2:
	return get_theme_default_font().get_string_size(
		String(ElementWheel.ORDER[index]).capitalize(), HORIZONTAL_ALIGNMENT_CENTER,
		-1, get_theme_default_font_size() - 2
	)


## From a node to the middle of its name, just far enough that the box misses the widest mark.
func _name_distance(direction: Vector2, extent: Vector2) -> float:
	var clearance := extent / 2.0 + Vector2.ONE * MARK_RADIUS
	return minf(
		clearance.x / maxf(absf(direction.x), 0.001), clearance.y / maxf(absf(direction.y), 0.001)
	)


func _draw() -> void:
	var center := size / 2.0
	var radius := ring_radius()
	if radius <= 0.0:
		return
	draw_arc(center, radius, 0.0, TAU, 64, RING_COLOR, 2.0, true)
	var font := get_theme_default_font()
	var font_size := get_theme_default_font_size() - 2
	var boxes := label_boxes()
	var count := ElementWheel.ORDER.size()
	for index in count:
		var angle := TAU * float(index) / float(count) - PI / 2.0
		var point := center + Vector2(cos(angle), sin(angle)) * radius
		draw_line(center, point, SPOKE_COLOR, 1.0, true)
		var element: StringName = ElementWheel.ORDER[index]
		if element == _major:
			draw_circle(point, MARK_RADIUS, MAJOR_COLOR)
		elif element == _minor:
			draw_circle(point, MARK_RADIUS, MINOR_COLOR)
		draw_circle(point, NODE_RADIUS, NODE_COLOR)
		var label := String(element).capitalize()
		var box := boxes[index]
		var label_point := Vector2(
			box.position.x,
			box.position.y + (box.size.y + font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0,
		)
		draw_string(
			font, label_point, label, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size, DS.BRONZE_4
		)
