extends Button
class_name TrainerStatusPill

# Compact frosted-glass trainer status chip anchored beneath the Bluetooth header button (DLS v3 §5.1).
# Always pairs color with explicit label text and status indicator dot.

var _glass_mat: ShaderMaterial
var _text_label: Label
var _dot_style: StyleBoxFlat
var _dot_panel: Panel


func _ready() -> void:
	custom_minimum_size = Vector2(0, 32)
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	text = ""
	var empty := DesignTokens.make_empty_stylebox(0, 0)
	add_theme_stylebox_override("normal", empty)
	add_theme_stylebox_override("hover", empty)
	add_theme_stylebox_override("focus", empty)
	add_theme_stylebox_override("pressed", empty)

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glass_mat = DesignTokens.attach_glass_shader(
		bg,
		DesignTokens.GLASS_PILL,
		Vector4(16.0, 16.0, 16.0, 16.0),
		1.0,
		DesignTokens.GLASS_BORDER,
		2.0,
		2.5
	)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	add_child(margin)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	_dot_panel = Panel.new()
	_dot_panel.custom_minimum_size = Vector2(9, 9)
	_dot_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dot_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dot_style = DesignTokens.make_stylebox(DesignTokens.TEXT_MUTED, Color.TRANSPARENT, 0, 999, 0, 0)
	_dot_panel.add_theme_stylebox_override("panel", _dot_style)
	row.add_child(_dot_panel)

	_text_label = Label.new()
	_text_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text_label.add_theme_font_size_override("font_size", DesignTokens.TYPE_CAPTION)
	_text_label.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_text_label)

	# Keep minimum width synced with label text cleanly.
	_text_label.minimum_size_changed.connect(_sync_min_width)
	apply_state({"kind": "disconnected", "label": "Connect Trainer", "signal_bars": 0})


func set_highlighted(active: bool) -> void:
	if _glass_mat == null:
		return
	_glass_mat.set_shader_parameter("border_width", 2.0 if active else 1.0)
	_glass_mat.set_shader_parameter(
		"border_color",
		DesignTokens.BRAND_MINT if active else DesignTokens.GLASS_BORDER
	)


func apply_state(state: Dictionary) -> void:
	if _text_label == null:
		return
	var kind := str(state.get("kind", "disconnected"))
	var raw_label := str(state.get("label", "Connect Trainer"))
	match kind:
		"connected":
			_dot_style.bg_color = DesignTokens.STATUS_CONNECTED
			_text_label.text = "Trainer Connected" if raw_label.is_empty() else raw_label
			_text_label.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
		"scanning", "connecting", "reconnecting":
			_dot_style.bg_color = DesignTokens.BRAND_AMBER
			_text_label.text = raw_label
			_text_label.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
		"demo":
			_dot_style.bg_color = DesignTokens.STATUS_DEMO
			_text_label.text = "DEMO Mode"
			_text_label.add_theme_color_override("font_color", DesignTokens.STATUS_DEMO)
		"permission_denied":
			_dot_style.bg_color = DesignTokens.STATUS_WARNING
			_text_label.text = "Bluetooth Off"
			_text_label.add_theme_color_override("font_color", DesignTokens.STATUS_WARNING)
		_:
			_dot_style.bg_color = DesignTokens.TEXT_MUTED
			_text_label.text = "Disconnected" if raw_label == "Connect Trainer" else raw_label
			_text_label.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	_sync_min_width()


func _sync_min_width() -> void:
	if _text_label == null:
		return
	var tw := _text_label.get_minimum_size().x
	custom_minimum_size = Vector2(maxf(tw + 46.0, 140.0), 32.0)
