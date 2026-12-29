extends Control
class_name AppShell

# Enforces Google TV 5% overscan safe-area margins (96px L/R, 54px T/B at 1920x1080)
# over the OLED-safe surface_canvas background.

var safe_area: MarginContainer
var content_root: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = preload("res://themes/solride_tv_10ft.tres")

	var bg := ColorRect.new()
	bg.color = DesignTokens.SURFACE_CANVAS
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	safe_area = MarginContainer.new()
	safe_area.name = "SafeArea"
	safe_area.set_anchors_preset(Control.PRESET_FULL_RECT)
	safe_area.add_theme_constant_override("margin_left", DesignTokens.SAFE_MARGIN_X)
	safe_area.add_theme_constant_override("margin_right", DesignTokens.SAFE_MARGIN_X)
	safe_area.add_theme_constant_override("margin_top", DesignTokens.SAFE_MARGIN_Y)
	safe_area.add_theme_constant_override("margin_bottom", DesignTokens.SAFE_MARGIN_Y)
	add_child(safe_area)

	content_root = VBoxContainer.new()
	content_root.name = "ContentRoot"
	content_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_root.add_theme_constant_override("separation", DesignTokens.SPACE_LG)
	safe_area.add_child(content_root)
