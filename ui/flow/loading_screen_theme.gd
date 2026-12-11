extends Control
## The loading screen is a CanvasLayer, whose children never inherit the root theme. Its own
## script is the addon's, so the theme is applied from the first Control under it.


func _enter_tree() -> void:
	theme = UIManager.ui_theme
