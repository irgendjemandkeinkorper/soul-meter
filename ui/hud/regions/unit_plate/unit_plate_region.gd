class_name UnitPlateRegion
extends PanelContainer

signal injury_selected(location: String)

const UnitArtScript := preload("res://globals/unit_art.gd")

@onready var portrait: TextureRect = %Portrait
@onready var name_label: Label = %UnitName
@onready var hp_label: Label = %HP
@onready var breath_label: Label = %Breath
@onready var aftertones_label: Label = %Aftertones
@onready var tempo_label: Label = %Tempo
@onready var element_label: Label = %Element
@onready var ct_label: Label = %CT
@onready var resource_label: Label = %Resource
@onready var injury_badges: HFlowContainer = %InjuryBadges
## One bar, both modes (owner 2026-11-01): the plate sits in the bar's left slot, so HP
## reads as a bar as well as a number, and AP shows as pips next to its count.
@onready var hp_bar: ProgressBar = %HPBar
## #730: Breath reads as a sunk channel under HP when the unit's own cap is known, and the
## banked charge as a number.
@onready var breath_bar: ProgressBar = %BreathBar
@onready var charge_label: Label = %Charge
@onready var ap_row: HBoxContainer = %APRow
@onready var ap_label: Label = %APLabel
@onready var ap_pips: EclipsePips = %APPips

var _unit: Dictionary = {}
var _follows_beats := false


## Owner playtest 2026-11-02 ("too busy without telling you much"): the plate shows what a
## turn spends or risks: HP, AP, Breath, the class resource and injuries. Tempo, CT and
## facing, Aftertones and attunement wait behind BREAKDOWN (B) with the rest of the
## tactical data.
func _ready() -> void:
	set_details_visible(false)


func set_details_visible(show: bool) -> void:
	for label: Label in [tempo_label, ct_label, aftertones_label, element_label]:
		label.visible = show
	# The CT line repeats the charge with speed and facing.
	charge_label.visible = not show


func details_visible() -> bool:
	return tempo_label.visible


func unit_snapshot() -> Dictionary:
	return _unit.duplicate(true)


## #473: read the plate from the battlefield's presented beats instead of the live event
## stream, so during a sequenced enemy phase it never shows an outcome the field has not
## presented yet. `beat_presented` carries each event once the field presents it.
func follow_presented_beats(beat_presented: Signal) -> void:
	_follows_beats = true
	if not beat_presented.is_connected(present_event):
		beat_presented.connect(present_event)


func consume_event(event: CombatEvent) -> void:
	if _follows_beats:
		return
	present_event(event)


func present_event(event: CombatEvent) -> void:
	var snapshot: Dictionary = event.data.get("snapshot", event.data)
	var unit: Dictionary = snapshot.get("active_unit", snapshot.get("actor", {}))
	if unit.is_empty():
		unit = _active_from_rosters(snapshot)
	if unit.is_empty():
		if snapshot.has("active_actor_id") or snapshot.has("active_unit") or event.type == &"battle_started":
			_unit = {}
			_update_injury_badges()
		return
	_unit = unit.duplicate(true)
	_update_injury_badges()
	name_label.text = str(unit.get("name", unit.get("display_name", unit.get("id", "ACTIVE UNIT"))))
	var hp := int(unit.get("hp", 0))
	var max_hp := int(unit.get("max_hp", unit.get("hp", 0)))
	hp_label.text = "HP %d / %d" % [hp, max_hp]
	hp_bar.max_value = maxi(1, max_hp)
	hp_bar.value = clampi(hp, 0, maxi(1, max_hp))
	# AP only when the payload carries it (the CT economy snapshots max_ap 0 or nothing).
	var max_ap := int(unit.get("max_ap", 0))
	ap_row.visible = max_ap > 0
	if max_ap > 0:
		var ap := clampi(int(unit.get("ap", unit.get("ap_remaining", 0))), 0, max_ap)
		ap_label.text = "AP %d / %d" % [ap, max_ap]
		ap_pips.set_ap(ap, max_ap)
	breath_label.text = "BREATH %d" % int(unit.get("breath", 0))
	var breath_max := _breath_max(unit)
	breath_bar.visible = breath_max > 0
	breath_bar.max_value = maxi(1, breath_max)
	breath_bar.value = clampi(int(unit.get("breath", 0)), 0, maxi(1, breath_max))
	charge_label.text = "CHARGE %d" % int(unit.get("ct", unit.get("charge", 0)))
	aftertones_label.text = "AFTERTONES %s" % _aftertone_pips(unit.get("aftertones", []))
	tempo_label.text = "TEMPO %d" % int(unit.get("tempo", 0))
	var element := str(unit.get("element_id", ""))
	element_label.text = "UNATTUNED" if element.is_empty() else element.to_upper()
	ct_label.text = _ct_line(unit)
	resource_label.text = _resource_line(unit.get("class_resource", {}))
	portrait.texture = _portrait_for(unit)
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


## The snapshot carries Breath but not its cap, which is fixed for the fight: read it from the
## party member behind the row. Creatures have none, so they show the number alone.
func _breath_max(unit: Dictionary) -> int:
	if unit.has("breath_max"):
		return int(unit["breath_max"])
	if Battle.controller == null:
		return 0
	var actor := Battle.controller.actor_by_id(StringName(str(unit.get("id", ""))))
	return actor.source_member.breath_max if actor != null and actor.source_member != null else 0


func _update_injury_badges() -> void:
	var injuries: Dictionary = _unit.get("injuries", {})
	# Keep surviving buttons in place so ordinary HP/CT snapshots do not steal focus.
	for child: Node in injury_badges.get_children():
		if not injuries.has(str(child.get_meta("location", ""))):
			injury_badges.remove_child(child)
			child.queue_free()
	var anatomy: Dictionary = _unit.get("anatomy", {})
	for location: String in injuries:
		var record: Dictionary = injuries[location]
		var button := injury_button(location)
		if button == null:
			button = Button.new()
			button.set_meta("location", location)
			button.pressed.connect(func() -> void: injury_selected.emit(location))
			injury_badges.add_child(button)
		var part: Dictionary = anatomy.get(location, {})
		var label := str(part.get("display_name", location.capitalize())).to_upper()
		var serious := str(record.get("severity", "minor")) == CombatInjury.PERSISTENT_SEVERITY
		button.text = tr("%s · %s") % [label, tr("SERIOUS") if serious else tr("MINOR")]
		button.theme_type_variation = "HudInjuryBadge"
		# The worst is what the plate shows without scrolling.
		if serious:
			injury_badges.move_child(button, 0)
		button.tooltip_text = tr("Click to inspect injury penalties and recovery.")
	injury_badges.visible = not injuries.is_empty()


func injury_button(location: String) -> Button:
	for child: Node in injury_badges.get_children():
		if str(child.get_meta("location", "")) == location:
			return child as Button
	return null


## Snapshots carry portrait resource paths; missing portraits use painterly unit
## art the stage renders, resolved from the roster keys the payload does carry.
func _portrait_for(unit: Dictionary) -> Texture2D:
	return portrait_for(unit)


## The same resolution for any roster row (the turn strip's small portraits use it too).
static func portrait_for(unit: Dictionary) -> Texture2D:
	var provided := unit.get("portrait", null) as Texture2D
	if provided != null:
		return provided
	var authored := NpcRoster.load_portrait_texture(str(unit.get("portrait_path", "")))
	if authored != null:
		return authored
	var unit_id := UnitArtScript.combat_unit_id(
		StringName(str(unit.get("side", "ally"))),
		str(unit.get("archetype_id", "")),
		str(unit.get("display_name", unit.get("name", "")))
	)
	return load(UnitArtScript.texture_path(UnitArtScript.resolve(unit_id))) as Texture2D


## CombatController snapshots carry the active unit as `active_actor_id` plus
## `allies`/`enemies` roster arrays (CT banked under "charge"), not as a prebuilt
## `active_unit` dictionary — resolve it from the rosters when needed.
func _active_from_rosters(snapshot: Dictionary) -> Dictionary:
	var active_id := StringName(str(snapshot.get("active_actor_id", "")))
	if active_id == &"":
		return {}
	for group_key in ["allies", "enemies"]:
		var group: Variant = snapshot.get(group_key, [])
		if group is not Array:
			continue
		for value: Variant in group as Array:
			if value is Dictionary and StringName(str((value as Dictionary).get("id", ""))) == active_id:
				return value as Dictionary
	return {}


## Only render the segments the payload actually carries — the production snapshot has
## no speed/height yet, and "SPD 0 · H0" would be fabricated data on the HUD.
func _ct_line(unit: Dictionary) -> String:
	var parts: Array[String] = ["CT %d" % int(unit.get("ct", unit.get("charge", 0)))]
	if unit.has("speed"):
		parts.append("SPD %d" % int(unit.get("speed", 0)))
	if unit.has("height") or unit.has("height_delta"):
		parts.append("H%d" % int(unit.get("height", unit.get("height_delta", 0))))
	var facing := str(unit.get("facing", ""))
	if not facing.is_empty():
		parts.append("FACING %s" % facing.to_upper())
	return " · ".join(parts)


func _resource_line(resource: Variant) -> String:
	if not resource is Dictionary or (resource as Dictionary).is_empty():
		return ""
	var data: Dictionary = resource as Dictionary
	if bool(data.get("hidden_on_plate", false)):
		return ""
	var label := str(data.get("label", ""))
	if label.is_empty():
		return ""
	if bool(data.get("hidden", false)):
		return "%s ??" % label.to_upper()
	if data.has("max"):
		return "%s %d / %d" % [label.to_upper(), int(data.get("value", 0)), int(data.get("max", 0))]
	return "%s %s" % [label.to_upper(), str(data.get("value", ""))]


func _aftertone_pips(value: Variant) -> String:
	if not value is Array or (value as Array).is_empty():
		return "—"
	var pips: Array[String] = []
	for entry: Variant in value as Array:
		if entry is Dictionary:
			var element := str((entry as Dictionary).get("element", "?")).to_upper()
			var rounds := int((entry as Dictionary).get("remaining_rounds", 0))
			pips.append("%s:%d" % [element, rounds])
	return " ".join(pips)
