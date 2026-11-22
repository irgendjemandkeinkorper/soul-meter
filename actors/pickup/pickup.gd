class_name Pickup
extends SMInteractable
## A one-item ground pickup that requires the normal interact action.

## PROVISIONAL — aligned with the project's small quest-scale reputation deltas.
const THEFT_REPUTATION_DELTA: float = -5.0

@export var item_id: String = ""
@export var amount: int = 1
@export var completion_flag: String = ""
## For an item the story can't go on without: until this flag is set, a taken pickup is back on
## the map's next load if the party holds none (DROP destroys an item).
@export var reissue_until_flag: String = ""
@export var owned_by_faction: String = ""


func _ready() -> void:
	var prototypes := GameState.inventory.get_prototree()
	var item_name := str(prototypes.get_prototype_property(item_id, "name", "Pickup"))
	display_name = ItemLocalization.text(item_id, "name", item_name)
	prompt_text = "Take"
	repeatable = true
	super._ready()
	if _is_spent():
		hide()
		queue_free()
		return
	var texture_path := str(prototypes.get_prototype_property(item_id, "image", ""))
	if not texture_path.is_empty() and ResourceLoader.exists(texture_path):
		var texture := load(texture_path) as Texture2D
		if texture != null:
			var sprite := $ItemSprite as Sprite2D
			sprite.texture = texture
			sprite.scale = Vector2.ONE * (40.0 / maxf(texture.get_width(), texture.get_height()))
			sprite.offset.y = -texture.get_height() * 0.5
			$Marker.hide()


func _apply_interaction() -> void:
	var item: InventoryItem = GameState.inventory.create_item(item_id)
	if item == null or not item.set_stack_size(maxi(amount, 1)):
		interaction_text = "That cannot be taken."
		return
	if not GameState.inventory.add_item(item):
		interaction_text = "No room. The item remains here."
		return
	if not owned_by_faction.strip_edges().is_empty():
		Reputation.record(
			"player",
			owned_by_faction.strip_edges(),
			THEFT_REPUTATION_DELTA,
			"Took goods from %s" % display_name,
			_current_scene_path(),
		)
		KarmaActs.record_theft("Took goods from %s" % display_name, _current_scene_path())
	if not completion_flag.is_empty():
		GameState.set_flag(completion_flag, true)
	queue_free()


func _is_spent() -> bool:
	if completion_flag.is_empty() or not GameState.flag_is_true(completion_flag):
		return false
	if reissue_until_flag.is_empty() or GameState.flag_is_true(reissue_until_flag):
		return true
	return GameState.item_count(item_id) > 0


func _current_scene_path() -> String:
	var current_scene: Node = get_tree().current_scene
	return current_scene.scene_file_path if current_scene != null else ""
