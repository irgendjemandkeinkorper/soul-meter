class_name AlertMark
extends Node2D
## The mark over a hostile that has noticed the party, or is on its way to a fight (#609). It reads
## by shape, a diamond with a stroke and a dot cut into it, so it never depends on colour.

## Clear space between the head and the mark's centre, and the diamond's half height.
const GAP := 18.0
const HALF := 13.0


func _init() -> void:
	z_index = 2


func _draw() -> void:
	draw_colored_polygon(_diamond(HALF + 3.0), DS.VOID_0)
	draw_colored_polygon(_diamond(HALF), DS.PARCHMENT)
	draw_line(Vector2(0, -7), Vector2(0, 2), DS.VOID_0, 3.0)
	draw_circle(Vector2(0, 6), 1.8, DS.VOID_0)


func _diamond(half: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(0, -half), Vector2(half * 0.8, 0), Vector2(0, half), Vector2(-half * 0.8, 0),
	])
