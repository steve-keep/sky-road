extends Button
class_name TrainerStatusPill

# Top-right trainer connection pill matching docs/design-system.md section 5.2.
# Always pairs color with explicit text and icon/signal-bar glyphs.

var _dot: ColorRect
var _text_label: Label
var _trailing: Label


func _ready() -> void:
	custom_minimum_size = Vector2(280, 56)
	focus_mode = Control.FOCUS_ALL
	text = ""
	DesignTokens.apply_secondary_button_style(self, 56)
	DesignTokens.attach_focus_motion(self, 1.04)

	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", DesignTokens.SPACE_SM)
	add_child(row)

	var left_pad := Control.new()
	left_pad.custom_minimum_size = Vector2(DesignTokens.SPACE_SM, 0)
	left_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(left_pad)

	_dot = ColorRect.new()
	_dot.custom_minimum_size = Vector2(14, 14)
	_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_dot)

	_text_label = Label.new()
	_text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text_label.add_theme_font_size_override("font_size", DesignTokens.TYPE_BODY)
	_text_label.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_text_label)

	_trailing = Label.new()
	_trailing.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_trailing.add_theme_font_size_override("font_size", DesignTokens.TYPE_CAPTION)
	_trailing.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	_trailing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_trailing)

	var right_pad := Control.new()
	right_pad.custom_minimum_size = Vector2(DesignTokens.SPACE_SM, 0)
	right_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(right_pad)

	apply_state({"kind": "disconnected", "label": "Connect Trainer", "signal_bars": 0})


func apply_state(state: Dictionary) -> void:
	if _dot == null:
		return
	var kind := str(state.get("kind", "disconnected"))
	var label_text := str(state.get("label", "Connect Trainer"))
	var bars := int(state.get("signal_bars", 0))

	_text_label.text = label_text
	match kind:
		"connected":
			_dot.color = DesignTokens.STATUS_CONNECTED
			_trailing.text = _format_bars(bars)
			_trailing.add_theme_color_override("font_color", DesignTokens.STATUS_CONNECTED)
		"scanning", "connecting", "reconnecting":
			_dot.color = DesignTokens.ACCENT_FOCUS
			_trailing.text = "…"
			_trailing.add_theme_color_override("font_color", DesignTokens.ACCENT_FOCUS)
		"demo":
			_dot.color = DesignTokens.STATUS_DEMO
			_trailing.text = "DEMO"
			_trailing.add_theme_color_override("font_color", DesignTokens.STATUS_DEMO)
		"permission_denied":
			_dot.color = DesignTokens.STATUS_WARNING
			_trailing.text = "▲!"
			_trailing.add_theme_color_override("font_color", DesignTokens.STATUS_WARNING)
		_:
			_dot.color = DesignTokens.TEXT_MUTED
			_trailing.text = "›"
			_trailing.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)


func _format_bars(bars: int) -> String:
	var clamped := clampi(bars, 0, 3)
	var out := ""
	for i in range(3):
		out += "▮" if i < clamped else "▯"
	return out
