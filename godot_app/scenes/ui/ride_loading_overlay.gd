extends Control
class_name RideLoadingOverlay

# Full-screen transition overlay matching docs/design-system.md section 5.7.

signal loading_complete(route: Dictionary, trainer_state: Dictionary)

var _title_label: Label
var _badge_label: Label
var _progress_bar: ProgressBar
var _silhouette: _LoadingSilhouette
var _active_route: Dictionary = {}
var _active_trainer: Dictionary = {}


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := ColorRect.new()
	bg.color = DesignTokens.SURFACE_CANVAS
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", DesignTokens.SAFE_MARGIN_X)
	margin.add_theme_constant_override("margin_right", DesignTokens.SAFE_MARGIN_X)
	margin.add_theme_constant_override("margin_top", DesignTokens.SAFE_MARGIN_Y)
	margin.add_theme_constant_override("margin_bottom", DesignTokens.SAFE_MARGIN_Y)
	add_child(margin)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", DesignTokens.SPACE_LG)
	margin.add_child(col)

	_badge_label = Label.new()
	_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_label.add_theme_font_size_override("font_size", DesignTokens.TYPE_CAPTION)
	_badge_label.add_theme_color_override("font_color", DesignTokens.STATUS_DEMO)
	col.add_child(_badge_label)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", DesignTokens.TYPE_DISPLAY)
	_title_label.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	col.add_child(_title_label)

	_silhouette = _LoadingSilhouette.new()
	_silhouette.custom_minimum_size = Vector2(760, 180)
	_silhouette.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_silhouette)

	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(640, 16)
	_progress_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_progress_bar.show_percentage = false
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.add_theme_stylebox_override(
		"background",
		DesignTokens.make_stylebox(DesignTokens.SURFACE_CARD, DesignTokens.BORDER_SUBTLE, 0, DesignTokens.RADIUS_PILL, 0, 0)
	)
	_progress_bar.add_theme_stylebox_override(
		"fill",
		DesignTokens.make_stylebox(DesignTokens.ACCENT_CTA, DesignTokens.ACCENT_CTA, 0, DesignTokens.RADIUS_PILL, 0, 0)
	)
	col.add_child(_progress_bar)


func begin_transition(route: Dictionary, trainer_state: Dictionary) -> void:
	_active_route = route
	_active_trainer = trainer_state
	_title_label.text = str(route.get("name", "Mallorca Ride"))
	var is_demo := bool(trainer_state.get("is_demo", false)) or str(trainer_state.get("kind", "")) != "connected"
	_badge_label.text = "DEMO MODE" if is_demo else str(trainer_state.get("label", "Connected Trainer"))
	_badge_label.add_theme_color_override(
		"font_color",
		DesignTokens.STATUS_DEMO if is_demo else DesignTokens.STATUS_CONNECTED
	)
	_silhouette.set_profile(route.get("elevation_profile", []))
	_progress_bar.value = 0.0
	visible = true

	var tween := create_tween()
	tween.tween_property(_progress_bar, "value", 100.0, 0.18)
	tween.finished.connect(func() -> void:
		loading_complete.emit(_active_route, _active_trainer)
	)


class _LoadingSilhouette extends Control:
	var _profile: Array = []

	func set_profile(profile: Array) -> void:
		_profile = profile
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if _profile.size() < 2:
			draw_line(Vector2(0, h * 0.7), Vector2(w, h * 0.3), DesignTokens.ACCENT_CTA, 3.0)
			return
		var min_e := INF
		var max_e := -INF
		for pt in _profile:
			var e := float(pt.get("elevation_m", 0.0))
			min_e = minf(min_e, e)
			max_e = maxf(max_e, e)
		var span := maxf(max_e - min_e, 10.0)
		var pts := PackedVector2Array()
		for i in range(_profile.size()):
			var x := (float(i) / float(_profile.size() - 1)) * w
			var norm := (float(_profile[i].get("elevation_m", 0.0)) - min_e) / span
			var y := h - 12.0 - norm * (h - 24.0)
			pts.append(Vector2(x, y))
		draw_polyline(pts, DesignTokens.ACCENT_CTA, 3.5, true)
