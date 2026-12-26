class_name IronFrameStyleBox
extends StyleBox
## The "Iron Post" frame (#730, docs/design/ui-frame-iron-post-2026-12-21.md), drawn from DS
## tokens with no texture: a raised iron bevel with 45° notched corners, a sunk plate inside it
## and a square rivet at each plate corner. The same box with no bevel is a well, and with no
## plate an iron button. Only ThemeBuilder makes these; nodes pick them by type variation.

## Where the bevel's lit upper edge has settled into its middle iron, as a share of the height.
const LIT_SHARE := 0.18

## Width of the raised iron around the plate.
var bevel := 0.0
## 45° corner cuts, top pair and bottom pair (the bottom bar keeps square feet).
var notch_top := 0.0
var notch_bottom := 0.0
## The iron, top to bottom.
var iron_lit := DS.IRON_3
var iron_mid := DS.IRON_1
var iron_low := DS.IRON_0
## The sunk plate; `has_plate` off leaves plain iron (a button).
var has_plate := true
var plate := DS.STONE_0
## Depth of the shadow the frame throws onto the plate.
var shadow := 0.0
## A 1 px line just inside the plate's edge; transparent for none.
var inner_rule := Color.TRANSPARENT
## Square rivets: side and distance from the plate's corner; 0 for none.
var rivet := 0.0
var rivet_inset := 0.0
## A rule across the very top (the HUD bar's bronze); the frame starts under it.
var top_rule := Color.TRANSPARENT
var top_rule_width := 0.0
## Outline following the notches (hover, selection); transparent for none.
var edge := Color.TRANSPARENT
var edge_width := 1.0


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var iron := rect
	if top_rule_width > 0.0:
		RenderingServer.canvas_item_add_rect(
			to_canvas_item,
			Rect2(rect.position + Vector2(notch_top, 0), Vector2(rect.size.x - notch_top * 2.0, top_rule_width)),
			top_rule
		)
		iron = rect.grow_side(SIDE_TOP, -top_rule_width)
	if bevel > 0.0 or not has_plate:
		_draw_iron(to_canvas_item, iron)
	if has_plate:
		_draw_plate(to_canvas_item, iron.grow(-bevel))
	if edge.a > 0.0:
		var outline := _outline(iron.grow(-edge_width * 0.5))
		outline.append(outline[0])
		RenderingServer.canvas_item_add_polyline(
			to_canvas_item, outline, PackedColorArray([edge]), edge_width
		)


## Horizontal bands, so the notches and the vertical shading share one set of quads.
func _draw_iron(item: RID, rect: Rect2) -> void:
	var height := rect.size.y
	var stops: Array[float] = [0.0, notch_top, height * LIT_SHARE, height - notch_bottom, height]
	stops.sort()
	for index: int in stops.size() - 1:
		var from := clampf(stops[index], 0.0, height)
		var to := clampf(stops[index + 1], 0.0, height)
		if to - from < 0.01:
			continue
		var a := _inset_at(from, height)
		var b := _inset_at(to, height)
		var top := rect.position.y + from
		var bottom := rect.position.y + to
		var upper := _iron_at(from / height)
		var lower := _iron_at(to / height)
		RenderingServer.canvas_item_add_triangle_array(
			item, PackedInt32Array([0, 1, 2, 0, 2, 3]),
			PackedVector2Array([
				Vector2(rect.position.x + a, top), Vector2(rect.end.x - a, top),
				Vector2(rect.end.x - b, bottom), Vector2(rect.position.x + b, bottom),
			]),
			PackedColorArray([upper, upper, lower, lower])
		)


func _draw_plate(item: RID, rect: Rect2) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	if bevel > 0.0:
		# The bevel's inner lip: dark where the plate drops away.
		RenderingServer.canvas_item_add_rect(item, rect.grow(1.0), DS.VOID_0)
	RenderingServer.canvas_item_add_rect(item, rect, plate)
	for step: int in int(shadow):
		var fade := 1.0 - float(step) / shadow
		var ring := rect.grow(-float(step))
		if ring.size.x <= 2.0 or ring.size.y <= 2.0:
			break
		var deep := Color(DS.VOID_0, 0.85 * fade * fade)
		var soft := Color(DS.VOID_0, 0.45 * fade * fade)
		RenderingServer.canvas_item_add_rect(item, Rect2(ring.position, Vector2(ring.size.x, 1)), deep)
		RenderingServer.canvas_item_add_rect(item, Rect2(ring.position, Vector2(1, ring.size.y)), soft)
		RenderingServer.canvas_item_add_rect(
			item, Rect2(ring.end.x - 1.0, ring.position.y, 1, ring.size.y), soft
		)
	if inner_rule.a > 0.0:
		_draw_rule(item, rect)
	if rivet > 0.0:
		var far := rect.end - Vector2.ONE * (rivet_inset + rivet)
		var near := rect.position + Vector2.ONE * rivet_inset
		for at: Vector2 in [near, Vector2(far.x, near.y), Vector2(near.x, far.y), far]:
			_draw_rivet(item, Rect2(at, Vector2.ONE * rivet))


func _draw_rule(item: RID, rect: Rect2) -> void:
	for side: Rect2 in [
		Rect2(rect.position, Vector2(rect.size.x, 1)),
		Rect2(rect.position.x, rect.end.y - 1.0, rect.size.x, 1),
		Rect2(rect.position, Vector2(1, rect.size.y)),
		Rect2(rect.end.x - 1.0, rect.position.y, 1, rect.size.y),
	]:
		RenderingServer.canvas_item_add_rect(item, side, inner_rule)


func _draw_rivet(item: RID, rect: Rect2) -> void:
	RenderingServer.canvas_item_add_rect(item, rect.grow(1.0), DS.VOID_1)
	RenderingServer.canvas_item_add_rect(item, rect, DS.IRON_2)
	RenderingServer.canvas_item_add_rect(item, Rect2(rect.position, Vector2(rect.size.x, 1)), DS.IRON_3)
	RenderingServer.canvas_item_add_rect(
		item, Rect2(rect.position.x, rect.end.y - 2.0, rect.size.x, 2), DS.IRON_0
	)


func _inset_at(y: float, height: float) -> float:
	return maxf(maxf(notch_top - y, notch_bottom - (height - y)), 0.0)


func _iron_at(share: float) -> Color:
	if share <= LIT_SHARE:
		return iron_lit.lerp(iron_mid, share / LIT_SHARE)
	return iron_mid.lerp(iron_low, (share - LIT_SHARE) / (1.0 - LIT_SHARE))


func _outline(rect: Rect2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for corner: Array in [
		[rect.position, Vector2(0, notch_top), Vector2(notch_top, 0)],
		[Vector2(rect.end.x, rect.position.y), Vector2(-notch_top, 0), Vector2(0, notch_top)],
		[rect.end, Vector2(0, -notch_bottom), Vector2(-notch_bottom, 0)],
		[Vector2(rect.position.x, rect.end.y), Vector2(notch_bottom, 0), Vector2(0, -notch_bottom)],
	]:
		points.append(corner[0] + corner[1])
		if corner[1] != Vector2.ZERO:
			points.append(corner[0] + corner[2])
	return points
