extends PanelContainer
class_name ElevationProfileCard

# Non-interactive Track View detail panel matching docs/design-system.md section 5.5.
# Renders selected route title, difficulty chip, OSM attribution, tabular-nums stats,
# and a downsampled elevation curve with named Climb Segment pins.

var _title_label: Label
var _difficulty_label: Label
var _attribution_label: Label
var _distance_value: Label
var _elevation_value: Label
var _avg_grade_value: Label
var _max_grade_value: Label
var _chart: _ElevationCanvas
var _route: Dictionary = {}


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override(
		"panel",
		DesignTokens.make_stylebox(
			DesignTokens.SURFACE_PILL,
			DesignTokens.BORDER_SUBTLE,
			1,
			DesignTokens.RADIUS_MD,
			DesignTokens.SPACE_LG,
			DesignTokens.SPACE_LG
		)
	)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", DesignTokens.SPACE_MD)
	add_child(col)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", DesignTokens.SPACE_MD)
	col.add_child(header)

	_title_label = Label.new()
	_title_label.text = "Select a Mallorca Route"
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.add_theme_font_size_override("font_size", DesignTokens.TYPE_DISPLAY)
	_title_label.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	header.add_child(_title_label)

	var chip := PanelContainer.new()
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_theme_stylebox_override(
		"panel",
		DesignTokens.make_stylebox(
			DesignTokens.SURFACE_CARD,
			DesignTokens.BORDER_SUBTLE,
			1,
			DesignTokens.RADIUS_SM,
			DesignTokens.SPACE_MD,
			DesignTokens.SPACE_XS
		)
	)
	header.add_child(chip)

	_difficulty_label = Label.new()
	_difficulty_label.text = "—"
	_difficulty_label.add_theme_font_size_override("font_size", DesignTokens.TYPE_CAPTION)
	_difficulty_label.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	chip.add_child(_difficulty_label)

	_attribution_label = Label.new()
	_attribution_label.text = ""
	_attribution_label.add_theme_font_size_override("font_size", DesignTokens.TYPE_CAPTION)
	_attribution_label.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	col.add_child(_attribution_label)

	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", DesignTokens.SPACE_XL)
	col.add_child(stats)

	_distance_value = _add_stat(stats, "DISTANCE")
	_elevation_value = _add_stat(stats, "ELEVATION GAIN")
	_avg_grade_value = _add_stat(stats, "AVG GRADE")
	_max_grade_value = _add_stat(stats, "MAX GRADE")

	_chart = _ElevationCanvas.new()
	_chart.custom_minimum_size = Vector2(0, 170)
	_chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_chart)


func _add_stat(parent: HBoxContainer, caption_text: String) -> Label:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	parent.add_child(box)

	var cap := Label.new()
	cap.text = caption_text
	cap.add_theme_font_size_override("font_size", DesignTokens.TYPE_CAPTION)
	cap.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	box.add_child(cap)

	var val := Label.new()
	val.text = "—"
	val.add_theme_font_size_override("font_size", DesignTokens.TYPE_METRIC_LG)
	val.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	DesignTokens.apply_tabular_numerals(val)
	box.add_child(val)
	return val


func set_route(route: Dictionary) -> void:
	_route = route
	if _title_label == null:
		return
	if route.is_empty():
		_title_label.text = "Route catalog unavailable"
		_difficulty_label.text = "OFFLINE"
		_attribution_label.text = "Build solride_core gdext library to load Mallorca routes."
		_distance_value.text = "—"
		_elevation_value.text = "—"
		_avg_grade_value.text = "—"
		_max_grade_value.text = "—"
		_chart.set_data(0.0, [], [])
		return

	var dist_km := float(route.get("distance_m", 0.0)) / 1000.0
	var elev_m := int(round(float(route.get("elevation_gain_m", 0.0))))
	var avg_g := float(route.get("avg_grade_pct", 0.0))
	var max_g := float(route.get("max_grade_pct", 0.0))

	_title_label.text = str(route.get("name", ""))
	_difficulty_label.text = str(route.get("difficulty", "")).to_upper()
	_attribution_label.text = str(route.get("osm_attribution", ""))
	_distance_value.text = "%.1f km" % dist_km
	_elevation_value.text = "%d m" % elev_m
	_avg_grade_value.text = "▲ %.1f%%" % avg_g
	_max_grade_value.text = "▲ %.1f%%" % max_g
	_chart.set_data(
		float(route.get("distance_m", 0.0)),
		route.get("elevation_profile", []),
		route.get("segments", [])
	)


class _ElevationCanvas extends Control:
	var _distance_m: float = 0.0
	var _profile: Array = []
	var _segments: Array = []

	func set_data(distance_m: float, profile: Array, segments: Array) -> void:
		_distance_m = distance_m
		_profile = profile
		_segments = segments
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 10.0 or h <= 10.0:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.08, 0.1, 0.55), true)
		if _profile.size() < 2 or _distance_m <= 0.0:
			return

		var min_e := INF
		var max_e := -INF
		for pt in _profile:
			var e := float(pt.get("elevation_m", 0.0))
			min_e = minf(min_e, e)
			max_e = maxf(max_e, e)
		var span_e := maxf(max_e - min_e, 10.0)
		var pad_top := 34.0
		var pad_bottom := 14.0
		var draw_h := maxf(h - pad_top - pad_bottom, 20.0)

		var line_pts := PackedVector2Array()
		var fill_pts := PackedVector2Array()
		for pt in _profile:
			var x := clampf(float(pt.get("dist_m", 0.0)) / _distance_m, 0.0, 1.0) * w
			var norm_y := (float(pt.get("elevation_m", 0.0)) - min_e) / span_e
			var y := h - pad_bottom - norm_y * draw_h
			line_pts.append(Vector2(x, y))
			fill_pts.append(Vector2(x, y))

		fill_pts.append(Vector2(w, h - pad_bottom))
		fill_pts.append(Vector2(0.0, h - pad_bottom))
		var fill_color := DesignTokens.ACCENT_CTA
		fill_color.a = 0.22
		draw_colored_polygon(fill_pts, fill_color)
		draw_polyline(line_pts, DesignTokens.ACCENT_CTA, 2.5, true)

		var font := ThemeDB.fallback_font
		for seg in _segments:
			var sx := clampf(float(seg.get("start_dist_m", 0.0)) / _distance_m, 0.0, 1.0) * w
			draw_line(
				Vector2(sx, pad_top - 8.0),
				Vector2(sx, h - pad_bottom),
				DesignTokens.ACCENT_FOCUS,
				2.0
			)
			draw_circle(Vector2(sx, pad_top - 8.0), 4.0, DesignTokens.ACCENT_FOCUS)
			var label_x := clampf(sx + 6.0, 6.0, maxf(w - 220.0, 6.0))
			draw_string(
				font,
				Vector2(label_x, pad_top - 14.0),
				str(seg.get("name", "Segment")),
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				15,
				DesignTokens.TEXT_PRIMARY
			)
