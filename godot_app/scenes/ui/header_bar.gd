extends HBoxContainer
class_name HeaderBar

# Branded DLS v3 top header bar (US-M08):
# Left: SolRide logo + divider + "Rides › Route Selection" breadcrumb.
# Right: Rider avatar glass pill, Battery/Bluetooth/Wi-Fi icon pills, and TrainerStatusPill below BT.

signal pairing_requested
signal logs_requested

var bt_button: Button
var logs_button: Button
var status_pill: TrainerStatusPill
var _bt_glass_mat: ShaderMaterial
var _logs_glass_mat: ShaderMaterial


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", DesignTokens.SPACE_MD)

	# Left: Brand mark + divider + breadcrumb
	var left_row := HBoxContainer.new()
	left_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	left_row.custom_minimum_size = Vector2(0, 48)
	left_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	left_row.add_theme_constant_override("separation", 18)
	add_child(left_row)

	if ResourceLoader.exists(DesignTokens.ASSET_LOGO):
		var logo := TextureRect.new()
		logo.texture = load(DesignTokens.ASSET_LOGO) as Texture2D
		logo.custom_minimum_size = Vector2(154, 42)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		left_row.add_child(logo)
	else:
		var wordmark := Label.new()
		wordmark.text = "SolRide"
		wordmark.add_theme_font_size_override("font_size", DesignTokens.TYPE_HEADING)
		wordmark.add_theme_color_override("font_color", DesignTokens.BRAND_MINT)
		left_row.add_child(wordmark)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(1, 28)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	divider.color = DesignTokens.GLASS_BORDER
	left_row.add_child(divider)

	var crumb_row := HBoxContainer.new()
	crumb_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crumb_row.add_theme_constant_override("separation", 10)
	left_row.add_child(crumb_row)

	var crumb_root := Label.new()
	crumb_root.text = "Rides"
	crumb_root.add_theme_font_size_override("font_size", DesignTokens.TYPE_HEADING)
	crumb_root.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	crumb_row.add_child(crumb_root)

	var crumb_sep := Label.new()
	crumb_sep.text = "›"
	crumb_sep.add_theme_font_size_override("font_size", DesignTokens.TYPE_HEADING)
	crumb_sep.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	crumb_row.add_child(crumb_sep)

	var crumb_active := Label.new()
	crumb_active.text = "Route Selection"
	crumb_active.add_theme_font_size_override("font_size", DesignTokens.TYPE_HEADING)
	crumb_active.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	crumb_row.add_child(crumb_active)

	# Right: Pill cluster + TrainerStatusPill anchored beneath Bluetooth
	var right_col := VBoxContainer.new()
	right_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	right_col.add_theme_constant_override("separation", 8)
	add_child(right_col)

	var pills_row := HBoxContainer.new()
	pills_row.alignment = BoxContainer.ALIGNMENT_END
	pills_row.add_theme_constant_override("separation", 12)
	right_col.add_child(pills_row)

	pills_row.add_child(_build_profile_pill())
	pills_row.add_child(_build_icon_circle(VectorGlyph.Kind.BATTERY))

	bt_button = _build_bluetooth_button()
	pills_row.add_child(bt_button)

	pills_row.add_child(_build_icon_circle(VectorGlyph.Kind.WIFI))

	logs_button = _build_logs_button()
	pills_row.add_child(logs_button)

	var status_row := HBoxContainer.new()
	status_row.alignment = BoxContainer.ALIGNMENT_END
	right_col.add_child(status_row)

	status_pill = TrainerStatusPill.new()
	status_pill.pressed.connect(func() -> void:
		pairing_requested.emit()
	)
	status_row.add_child(status_pill)


func apply_trainer_state(state: Dictionary) -> void:
	if status_pill != null:
		status_pill.apply_state(state)


func _build_profile_pill() -> Control:
	var pill := Control.new()
	pill.custom_minimum_size = Vector2(204, 48)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	DesignTokens.attach_glass_shader(
		bg,
		DesignTokens.GLASS_PILL,
		Vector4(24.0, 24.0, 24.0, 24.0),
		1.0,
		DesignTokens.GLASS_BORDER,
		2.0,
		2.5
	)
	pill.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	pill.add_child(margin)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	if ResourceLoader.exists(DesignTokens.ASSET_AVATAR):
		var avatar := TextureRect.new()
		avatar.texture = load(DesignTokens.ASSET_AVATAR) as Texture2D
		avatar.custom_minimum_size = Vector2(36, 36)
		avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(avatar)

	var greeting := Label.new()
	greeting.text = "Hi, Rider!"
	greeting.add_theme_font_size_override("font_size", DesignTokens.TYPE_BODY)
	greeting.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	greeting.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	greeting.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(greeting)

	row.add_child(VectorGlyph.create(VectorGlyph.Kind.SPARKLE, 16.0, DesignTokens.BRAND_AMBER))
	return pill


func _build_icon_circle(icon_kind: VectorGlyph.Kind) -> Control:
	var circle := Control.new()
	circle.custom_minimum_size = Vector2(48, 48)
	circle.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	DesignTokens.attach_glass_shader(
		bg,
		DesignTokens.GLASS_PILL,
		Vector4(24.0, 24.0, 24.0, 24.0),
		1.0,
		DesignTokens.GLASS_BORDER,
		2.0,
		2.5
	)
	circle.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(VectorGlyph.create(icon_kind, 22.0, DesignTokens.TEXT_PRIMARY))
	circle.add_child(center)
	return circle


func _build_bluetooth_button() -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(48, 48)
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.text = ""
	var empty := DesignTokens.make_empty_stylebox(0, 0)
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", empty)
	btn.add_theme_stylebox_override("focus", empty)
	btn.add_theme_stylebox_override("pressed", empty)
	DesignTokens.attach_focus_motion(btn, 1.06)

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bt_glass_mat = DesignTokens.attach_glass_shader(
		bg,
		DesignTokens.GLASS_PILL,
		Vector4(24.0, 24.0, 24.0, 24.0),
		1.0,
		DesignTokens.GLASS_BORDER,
		2.0,
		2.5
	)
	btn.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(VectorGlyph.create(VectorGlyph.Kind.BLUETOOTH, 22.0, DesignTokens.TEXT_PRIMARY))
	btn.add_child(center)

	btn.focus_entered.connect(func() -> void:
		_bt_glass_mat.set_shader_parameter("border_width", 3.0)
		_bt_glass_mat.set_shader_parameter("border_color", DesignTokens.BRAND_MINT)
		if status_pill != null:
			status_pill.set_highlighted(true)
	)
	btn.focus_exited.connect(func() -> void:
		_bt_glass_mat.set_shader_parameter("border_width", 1.0)
		_bt_glass_mat.set_shader_parameter("border_color", DesignTokens.GLASS_BORDER)
		if status_pill != null:
			status_pill.set_highlighted(false)
	)
	btn.pressed.connect(func() -> void:
		pairing_requested.emit()
	)
	return btn


func _build_logs_button() -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(92, 48)
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.text = ""
	var empty := DesignTokens.make_empty_stylebox(0, 0)
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", empty)
	btn.add_theme_stylebox_override("focus", empty)
	btn.add_theme_stylebox_override("pressed", empty)
	DesignTokens.attach_focus_motion(btn, 1.05)

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_logs_glass_mat = DesignTokens.attach_glass_shader(
		bg,
		DesignTokens.GLASS_PILL,
		Vector4(24.0, 24.0, 24.0, 24.0),
		1.0,
		DesignTokens.GLASS_BORDER,
		2.0,
		2.5
	)
	btn.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(center)

	var lbl := Label.new()
	lbl.text = "Logs"
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(lbl)

	btn.focus_entered.connect(func() -> void:
		_logs_glass_mat.set_shader_parameter("border_width", 3.0)
		_logs_glass_mat.set_shader_parameter("border_color", DesignTokens.BRAND_MINT)
	)
	btn.focus_exited.connect(func() -> void:
		_logs_glass_mat.set_shader_parameter("border_width", 1.0)
		_logs_glass_mat.set_shader_parameter("border_color", DesignTokens.GLASS_BORDER)
	)
	btn.pressed.connect(func() -> void:
		logs_requested.emit()
	)
	return btn
