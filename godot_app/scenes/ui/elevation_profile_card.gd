extends Control
class_name ElevationProfileCard

# Split frosted-glass HeroRouteCard (DLS v3 §5.2, US-M09, US-M10).
# Left pane (58%): translucent frosted glass, route title + difficulty pill, tabular inline stats,
# and smooth slope-colored elevation chart with dotted gridlines & cyclist marker.
# Right pane (42%): crossfading aspect-cover Mallorca scenic photo with glass location/preview tags.

signal preview_requested

var _title_label: Label
var _difficulty_label: Label
var _difficulty_style: StyleBoxFlat
var _source_chip: PanelContainer
var _source_label: Label
var _source_style: StyleBoxFlat
var _distance_label: Label
var _elevation_label: Label
var _time_label: Label
var _grade_label: Label
var _chart: _ElevationCanvas

var _photo_current: TextureRect
var _photo_incoming: TextureRect
var _photo_mat_current: ShaderMaterial
var _photo_mat_incoming: ShaderMaterial
var _photo_tween: Tween = null
var _active_photo_path: String = ""
var _location_label: Label
var _route: Dictionary = {}


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(0, 420)

	var split := HBoxContainer.new()
	split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	split.add_theme_constant_override("separation", 0)
	add_child(split)

	# --- LEFT PANE (58%): Frosted glass metrics & elevation chart ---
	var left_pane := Control.new()
	left_pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_pane.size_flags_stretch_ratio = 58.0
	split.add_child(left_pane)

	var glass_bg := ColorRect.new()
	glass_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Round only top-left & bottom-left (top_right, bottom_right, top_left, bottom_left)
	DesignTokens.attach_glass_shader(
		glass_bg,
		DesignTokens.GLASS_HERO,
		Vector4(0.0, 0.0, 24.0, 24.0),
		0.0,
		DesignTokens.GLASS_BORDER,
		2.8,
		4.0
	)
	left_pane.add_child(glass_bg)

	var left_pad := MarginContainer.new()
	left_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	left_pad.add_theme_constant_override("margin_left", 36)
	left_pad.add_theme_constant_override("margin_right", 28)
	left_pad.add_theme_constant_override("margin_top", 28)
	left_pad.add_theme_constant_override("margin_bottom", 22)
	left_pane.add_child(left_pad)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 12)
	left_pad.add_child(col)

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	title_row.add_theme_constant_override("separation", 16)
	col.add_child(title_row)

	_title_label = Label.new()
	_title_label.text = "Select a Mallorca Route"
	_title_label.add_theme_font_size_override("font_size", DesignTokens.TYPE_DISPLAY)
	_title_label.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	title_row.add_child(_title_label)

	var chip := PanelContainer.new()
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_difficulty_style = DesignTokens.make_stylebox(
		DesignTokens.DIFF_EASY,
		Color.TRANSPARENT,
		0,
		DesignTokens.RADIUS_SM,
		14,
		5
	)
	chip.add_theme_stylebox_override("panel", _difficulty_style)
	title_row.add_child(chip)

	_difficulty_label = Label.new()
	_difficulty_label.text = "EASY"
	_difficulty_label.add_theme_font_size_override("font_size", 16)
	_difficulty_label.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	chip.add_child(_difficulty_label)

	_source_chip = PanelContainer.new()
	_source_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_source_style = DesignTokens.make_stylebox(
		Color(0.96, 0.62, 0.04, 0.20),
		DesignTokens.BRAND_AMBER,
		1,
		DesignTokens.RADIUS_SM,
		10,
		4
	)
	_source_chip.add_theme_stylebox_override("panel", _source_style)
	title_row.add_child(_source_chip)

	_source_label = Label.new()
	_source_label.text = "FALLBACK"
	_source_label.add_theme_font_size_override("font_size", 13)
	_source_label.add_theme_color_override("font_color", DesignTokens.BRAND_AMBER)
	_source_chip.add_child(_source_label)

	var stats_row := HBoxContainer.new()
	stats_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	stats_row.add_theme_constant_override("separation", 10)
	col.add_child(stats_row)

	_distance_label = _add_inline_stat(stats_row, VectorGlyph.Kind.ROUTE_LINK)
	_add_dot_sep(stats_row)
	_elevation_label = _add_inline_stat(stats_row, VectorGlyph.Kind.ELEVATION)
	_add_dot_sep(stats_row)
	_time_label = _add_inline_stat(stats_row, VectorGlyph.Kind.CLOCK)
	_add_dot_sep(stats_row)
	_grade_label = _add_inline_stat(stats_row, VectorGlyph.Kind.GRADE)

	_chart = _ElevationCanvas.new()
	_chart.custom_minimum_size = Vector2(0, 220)
	_chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_chart)

	# --- RIGHT PANE (42%): Full-bleed scenic photo preview ---
	var right_pane := Control.new()
	right_pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_pane.size_flags_stretch_ratio = 42.0
	split.add_child(right_pane)

	_photo_current = _make_rounded_photo()
	_photo_mat_current = _photo_current.material as ShaderMaterial
	right_pane.add_child(_photo_current)

	_photo_incoming = _make_rounded_photo()
	_photo_incoming.modulate.a = 0.0
	_photo_mat_incoming = _photo_incoming.material as ShaderMaterial
	right_pane.add_child(_photo_incoming)

	var tags_margin := MarginContainer.new()
	tags_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tags_margin.add_theme_constant_override("margin_left", 16)
	tags_margin.add_theme_constant_override("margin_right", 16)
	tags_margin.add_theme_constant_override("margin_bottom", 16)
	tags_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_pane.add_child(tags_margin)

	var tags_row := HBoxContainer.new()
	tags_row.size_flags_vertical = Control.SIZE_SHRINK_END
	tags_row.add_theme_constant_override("separation", 12)
	tags_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tags_margin.add_child(tags_row)

	var loc_pill := _build_tag_pill(VectorGlyph.Kind.PIN, "Scenic Coastline • Mallorca", false)
	_location_label = loc_pill.get_meta("label") as Label
	tags_row.add_child(loc_pill)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tags_row.add_child(spacer)

	var preview_pill := _build_tag_pill(VectorGlyph.Kind.PLAY_CIRCLE, "3D Route Preview", true)
	tags_row.add_child(preview_pill)

	# --- Subtle 1px divider between panes + outer glass rim ---
	var outer_rim := Panel.new()
	outer_rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_rim.add_theme_stylebox_override(
		"panel",
		DesignTokens.make_stylebox(Color.TRANSPARENT, DesignTokens.GLASS_BORDER, 1, DesignTokens.RADIUS_LG, 0, 0)
	)
	add_child(outer_rim)

	# Subtle crisp vertical seam
	var seam := ColorRect.new()
	seam.color = Color(1.0, 1.0, 1.0, 0.14)
	seam.anchor_left = 0.58
	seam.anchor_right = 0.58
	seam.anchor_top = 0.0
	seam.anchor_bottom = 1.0
	seam.offset_left = -0.5
	seam.offset_right = 0.5
	seam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(seam)


func _make_rounded_photo() -> TextureRect:
	var rect := TextureRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var mat := ShaderMaterial.new()
	mat.shader = preload(DesignTokens.SHADER_ROUNDED_IMAGE)
	# Round top-right & bottom-right corners only (top_right, bottom_right, top_left, bottom_left)
	mat.set_shader_parameter("corner_radii", Vector4(24.0, 24.0, 0.0, 0.0))
	mat.set_shader_parameter("bottom_scrim_alpha", 0.46)
	rect.material = mat
	rect.resized.connect(func() -> void:
		mat.set_shader_parameter("panel_size", rect.size)
	)
	mat.set_shader_parameter("panel_size", rect.size)
	return rect


func _add_inline_stat(parent: HBoxContainer, icon_kind: VectorGlyph.Kind) -> Label:
	parent.add_child(VectorGlyph.create(icon_kind, 20.0, DesignTokens.TEXT_MUTED))
	var val := Label.new()
	val.text = "—"
	val.add_theme_font_size_override("font_size", DesignTokens.TYPE_BODY)
	val.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	DesignTokens.apply_tabular_numerals(val)
	parent.add_child(val)
	return val


func _add_dot_sep(parent: HBoxContainer) -> void:
	var sep := Label.new()
	sep.text = "·"
	sep.add_theme_font_size_override("font_size", DesignTokens.TYPE_BODY)
	sep.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	parent.add_child(sep)


func _build_tag_pill(icon_kind: VectorGlyph.Kind, label_text: String, clickable: bool) -> Control:
	var container: Control
	if clickable:
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty := DesignTokens.make_empty_stylebox(0, 0)
		btn.add_theme_stylebox_override("normal", empty)
		btn.add_theme_stylebox_override("hover", empty)
		btn.add_theme_stylebox_override("focus", empty)
		btn.add_theme_stylebox_override("pressed", empty)
		btn.pressed.connect(func() -> void:
			preview_requested.emit()
		)
		container = btn
	else:
		container = Control.new()
		container.mouse_filter = Control.MOUSE_FILTER_IGNORE

	container.custom_minimum_size = Vector2(0, 38)

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	DesignTokens.attach_glass_shader(
		bg,
		DesignTokens.GLASS_PILL,
		Vector4(19.0, 19.0, 19.0, 19.0),
		1.0,
		DesignTokens.GLASS_BORDER,
		2.0,
		2.5
	)
	container.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	container.add_child(margin)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	row.add_child(VectorGlyph.create(icon_kind, 18.0, DesignTokens.TEXT_PRIMARY))

	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", DesignTokens.TYPE_CAPTION)
	lbl.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lbl)

	container.set_meta("label", lbl)
	lbl.minimum_size_changed.connect(func() -> void:
		container.custom_minimum_size = Vector2(lbl.get_minimum_size().x + 62.0, 38.0)
	)
	container.custom_minimum_size = Vector2(lbl.get_minimum_size().x + 62.0, 38.0)
	return container


func set_route(route: Dictionary) -> void:
	_route = route
	if _title_label == null:
		return
	if route.is_empty():
		_title_label.text = "Route catalog unavailable"
		_difficulty_label.text = "OFFLINE"
		_difficulty_style.bg_color = DesignTokens.SURFACE_CARD_FOCUS
		_source_chip.visible = false
		_distance_label.text = "—"
		_elevation_label.text = "—"
		_time_label.text = "—"
		_grade_label.text = "Build solride_core gdext"
		_location_label.text = "Mallorca • Spain"
		_chart.set_data(0.0, [], [], "Easy")
		return

	var route_id := str(route.get("id", "coastal_intro"))
	var diff_str := str(route.get("difficulty", "Easy")).to_upper()
	var is_real := str(route.get("data_source", "stub")) == "real"
	var dist_m := float(route.get("distance_m", 0.0))
	var dist_km := dist_m / 1000.0
	var elev_m := int(round(float(route.get("elevation_gain_m", 0.0))))
	var avg_g := float(route.get("avg_grade_pct", 0.0))
	var est_min := DesignTokens.estimate_ride_minutes(route)

	_title_label.text = str(route.get("name", ""))
	_difficulty_label.text = diff_str
	_difficulty_style.bg_color = DesignTokens.difficulty_color(diff_str)
	_difficulty_label.add_theme_color_override(
		"font_color",
		DesignTokens.TEXT_ON_LIGHT if diff_str == "EASY" or diff_str == "MODERATE" else DesignTokens.TEXT_PRIMARY
	)
	_source_chip.visible = true
	if is_real:
		_source_label.text = "REAL"
		_source_label.add_theme_color_override("font_color", DesignTokens.BRAND_MINT)
		_source_style.bg_color = Color(0.18, 0.77, 0.71, 0.22)
		_source_style.border_color = DesignTokens.BRAND_MINT
	else:
		_source_label.text = "FALLBACK"
		_source_label.add_theme_color_override("font_color", DesignTokens.BRAND_AMBER)
		_source_style.bg_color = Color(0.96, 0.62, 0.04, 0.20)
		_source_style.border_color = DesignTokens.BRAND_AMBER
	_distance_label.text = "%.1f km" % dist_km
	_elevation_label.text = "%d m" % elev_m
	_time_label.text = "~%d min" % est_min
	_grade_label.text = "%.1f%% Avg Grade" % avg_g
	_location_label.text = DesignTokens.route_location_tag(route_id)
	_chart.set_data(
		dist_m,
		route.get("elevation_profile", []),
		route.get("segments", []),
		diff_str
	)
	_set_preview_photo(DesignTokens.route_preview_path(route_id))


func _set_preview_photo(path: String) -> void:
	if path.is_empty() or path == _active_photo_path or not ResourceLoader.exists(path):
		return
	var tex := load(path) as Texture2D
	if tex == null:
		return
	_active_photo_path = path

	if _photo_tween != null and _photo_tween.is_valid():
		_photo_tween.kill()
		if _photo_incoming.texture != null and _photo_incoming.modulate.a > 0.5:
			_photo_current.texture = _photo_incoming.texture
		_photo_incoming.modulate.a = 0.0

	if _photo_current.texture == null:
		_photo_current.texture = tex
		_photo_incoming.modulate.a = 0.0
		return

	_photo_incoming.texture = tex
	_photo_incoming.modulate.a = 0.0
	_photo_tween = create_tween()
	_photo_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_photo_tween.tween_property(_photo_incoming, "modulate:a", 1.0, 0.26)
	_photo_tween.finished.connect(func() -> void:
		_photo_current.texture = tex
		_photo_incoming.modulate.a = 0.0
	)


class _ElevationCanvas extends Control:
	var _distance_m: float = 0.0
	var _profile: Array = []
	var _segments: Array = []
	var _difficulty: String = "EASY"

	func set_data(distance_m: float, profile: Array, segments: Array, difficulty: String) -> void:
		_distance_m = distance_m
		_profile = profile
		_segments = segments
		_difficulty = difficulty.to_upper()
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 80.0 or h <= 60.0 or _profile.size() < 2 or _distance_m <= 0.0:
			return

		var pad_left := 66.0
		var pad_right := 30.0
		var pad_top := 28.0
		var pad_bottom := 30.0
		var plot_w := maxf(w - pad_left - pad_right, 40.0)
		var plot_h := maxf(h - pad_top - pad_bottom, 40.0)
		var base_y := pad_top + plot_h

		# Compute rounded axis ranges.
		var raw_max_e := 0.0
		for pt in _profile:
			raw_max_e = maxf(raw_max_e, float(pt.get("elevation_m", 0.0)))
		var y_step := _nice_elevation_step(raw_max_e)
		var y_max := ceilf(maxf(raw_max_e * 1.15, y_step) / y_step) * y_step

		var total_km := _distance_m / 1000.0
		var x_step_km := _nice_km_step(total_km)
		var grid_col := Color(1.0, 1.0, 1.0, 0.10)
		var font := ThemeDB.fallback_font

		# Horizontal dotted gridlines + Y-axis labels
		var y_val := 0.0
		while y_val <= y_max + 0.01:
			var t := y_val / y_max
			var yy := base_y - t * plot_h
			_draw_dotted_line(Vector2(pad_left, yy), Vector2(pad_left + plot_w, yy), grid_col, 1.0, 4.0, 6.0)
			var y_lbl := "%d m" % int(round(y_val))
			draw_string(
				font,
				Vector2(0.0, yy + 5.0),
				y_lbl,
				HORIZONTAL_ALIGNMENT_RIGHT,
				pad_left - 12.0,
				DesignTokens.TYPE_CAPTION,
				DesignTokens.TEXT_MUTED
			)
			y_val += y_step

		# Vertical dotted gridlines + X-axis labels
		var x_km := 0.0
		while x_km <= total_km + 0.01:
			var tx := clampf(x_km / total_km, 0.0, 1.0)
			var xx := pad_left + tx * plot_w
			_draw_dotted_line(Vector2(xx, pad_top), Vector2(xx, base_y), grid_col, 1.0, 4.0, 6.0)
			var x_lbl := "%d km" % int(round(x_km))
			draw_string(
				font,
				Vector2(xx - 28.0, base_y + 22.0),
				x_lbl,
				HORIZONTAL_ALIGNMENT_CENTER,
				56.0,
				DesignTokens.TYPE_CAPTION,
				DesignTokens.TEXT_MUTED
			)
			x_km += x_step_km

		# Build smooth Catmull-Rom sampled points in screen coordinates.
		var raw_pts: Array[Vector2] = []
		var raw_grades: Array[float] = []
		var max_abs_grade := 0.5
		for pt in _profile:
			var dist_ratio := clampf(float(pt.get("dist_m", 0.0)) / _distance_m, 0.0, 1.0)
			var elev := float(pt.get("elevation_m", 0.0))
			var g := float(pt.get("grade_pct", 0.0))
			max_abs_grade = maxf(max_abs_grade, absf(g))
			raw_pts.append(Vector2(pad_left + dist_ratio * plot_w, base_y - (elev / y_max) * plot_h))
			raw_grades.append(g)

		var smooth_pts := PackedVector2Array()
		var smooth_colors: Array[Color] = []
		var subdivs := 6
		var n := raw_pts.size()
		for i in range(n - 1):
			var p0 := raw_pts[maxi(i - 1, 0)]
			var p1 := raw_pts[i]
			var p2 := raw_pts[i + 1]
			var p3 := raw_pts[mini(i + 2, n - 1)]
			var g1 := raw_grades[i]
			var g2 := raw_grades[i + 1]
			for s in range(subdivs):
				var u := float(s) / float(subdivs)
				var pt_s := _catmull_rom(p0, p1, p2, p3, u)
				pt_s.y = clampf(pt_s.y, pad_top, base_y)
				var g_interp := lerpf(g1, g2, u)
				var t_dist := clampf((pt_s.x - pad_left) / plot_w, 0.0, 1.0)
				smooth_pts.append(pt_s)
				smooth_colors.append(_slope_color(g_interp, t_dist, max_abs_grade))

		smooth_pts.append(raw_pts[n - 1])
		smooth_colors.append(_slope_color(raw_grades[n - 1], 1.0, max_abs_grade))

		# Draw translucent vertical gradient area fill underneath the curve.
		for i in range(smooth_pts.size() - 1):
			var a := smooth_pts[i]
			var b := smooth_pts[i + 1]
			if b.x <= a.x + 0.05:
				continue
			var ca := smooth_colors[i]
			var cb := smooth_colors[i + 1]
			var top_a := Color(ca.r, ca.g, ca.b, 0.34)
			var top_b := Color(cb.r, cb.g, cb.b, 0.34)
			var bot_a := Color(ca.r, ca.g, ca.b, 0.02)
			var bot_b := Color(cb.r, cb.g, cb.b, 0.02)
			draw_polygon(
				PackedVector2Array([a, b, Vector2(b.x, base_y), Vector2(a.x, base_y)]),
				PackedColorArray([top_a, top_b, bot_b, bot_a])
			)

		# Subtle glow pass behind the slope-colored stroke + crisp main line.
		for i in range(smooth_pts.size() - 1):
			var seg_col := smooth_colors[i].lerp(smooth_colors[i + 1], 0.5)
			var glow_col := Color(seg_col.r, seg_col.g, seg_col.b, 0.28)
			draw_line(smooth_pts[i], smooth_pts[i + 1], glow_col, 9.0, true)
		for i in range(smooth_pts.size() - 1):
			var seg_col := smooth_colors[i].lerp(smooth_colors[i + 1], 0.5)
			draw_line(smooth_pts[i], smooth_pts[i + 1], seg_col, 3.6, true)

		# Highlighted cyclist marker positioned at ~28% along the route curve.
		if smooth_pts.size() >= 4:
			var idx := clampi(int(round(float(smooth_pts.size() - 1) * 0.28)), 1, smooth_pts.size() - 2)
			var mp := smooth_pts[idx]
			var prev_p := smooth_pts[idx - 1]
			var next_p := smooth_pts[idx + 1]
			var angle := clampf((next_p - prev_p).angle(), deg_to_rad(-28.0), deg_to_rad(28.0))
			var marker_col := smooth_colors[idx]

			draw_circle(mp, 12.0, Color(marker_col.r, marker_col.g, marker_col.b, 0.28))
			draw_circle(mp, 6.5, marker_col)
			draw_circle(mp, 3.2, Color.WHITE)

			var normal := Vector2(sin(angle), -cos(angle))
			var bike_anchor := mp + normal * 8.0
			VectorGlyph.draw_cyclist_bike(
				self,
				bike_anchor,
				40.0,
				angle,
				DesignTokens.BRAND_CORAL_LIGHT,
				DesignTokens.TEXT_PRIMARY,
				2.3
			)

	func _slope_color(grade_pct: float, t_dist: float, max_abs_grade: float) -> Color:
		if _difficulty == "EASY":
			# Match DLS v3 grad_chart_easy (#2EC4B6 -> #FF7A7A -> #2EC4B6) on gentle routes
			# while reacting to actual climbing pitch too.
			var wave := clampf(1.0 - absf(t_dist - 0.52) * 2.3, 0.0, 1.0)
			var pitch := clampf(maxf(grade_pct, 0.0) / maxf(max_abs_grade, 1.5), 0.0, 1.0)
			var blend := clampf(wave * 0.65 + pitch * 0.35, 0.0, 1.0)
			if blend < 0.45:
				return DesignTokens.BRAND_MINT.lerp(DesignTokens.BRAND_AMBER, blend / 0.45)
			return DesignTokens.BRAND_AMBER.lerp(DesignTokens.BRAND_CORAL_LIGHT, (blend - 0.45) / 0.55)
		if _difficulty == "EPIC":
			var steep_e := clampf(maxf(grade_pct, 0.0) / maxf(max_abs_grade, 6.0), 0.0, 1.0)
			if steep_e < 0.5:
				return DesignTokens.BRAND_PURPLE.lerp(DesignTokens.BRAND_CORAL_LIGHT, steep_e * 2.0)
			return DesignTokens.BRAND_CORAL_LIGHT.lerp(DesignTokens.BRAND_AMBER, (steep_e - 0.5) * 0.6)
		# Moderate / Hard: mint (flat/down) -> amber (moderate) -> coral (steep)
		var norm := clampf((grade_pct + 1.0) / maxf(max_abs_grade + 1.0, 6.0), 0.0, 1.0)
		if norm < 0.5:
			return DesignTokens.BRAND_MINT.lerp(DesignTokens.BRAND_AMBER, norm * 2.0)
		return DesignTokens.BRAND_AMBER.lerp(DesignTokens.BRAND_CORAL_LIGHT, (norm - 0.5) * 2.0)

	func _catmull_rom(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
		var t2 := t * t
		var t3 := t2 * t
		return 0.5 * (
			(2.0 * p1)
			+ (-p0 + p2) * t
			+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
			+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
		)

	func _draw_dotted_line(
		from_pt: Vector2,
		to_pt: Vector2,
		col: Color,
		width: float,
		dash_len: float,
		gap_len: float
	) -> void:
		var total := from_pt.distance_to(to_pt)
		if total <= 1.0:
			return
		var dir := (to_pt - from_pt) / total
		var d := 0.0
		while d < total:
			var end_d := minf(d + dash_len, total)
			draw_line(from_pt + dir * d, from_pt + dir * end_d, col, width)
			d += dash_len + gap_len

	func _nice_elevation_step(max_e: float) -> float:
		if max_e <= 120.0:
			return 50.0
		if max_e <= 300.0:
			return 100.0
		if max_e <= 600.0:
			return 150.0
		return 200.0

	func _nice_km_step(total_km: float) -> float:
		if total_km <= 16.0:
			return 2.0
		if total_km <= 25.0:
			return 4.0
		return 6.0
