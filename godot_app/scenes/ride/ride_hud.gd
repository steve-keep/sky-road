extends CanvasLayer
class_name RideHud

# Glassmorphic Ride HUD & live elevation sparkline (US-4.1, US-4.2, ADR-001).
# Features translucent top-left route card + live spline sparkline, warm coral End Ride
# accent, dark-glass Logs button, jitter-free tabular telemetry pill, and clean
# non-overlapping helper hint row at 1080p and 4K.

signal logs_requested
signal end_ride_requested
signal restart_requested

var _speed_label: Label
var _dist_label: Label
var _grade_label: Label
var _elev_label: Label
var _sparkline: _ElevationSparkline
var _finish_overlay: Control
var _restart_btn: Button
var _logs_btn: Button
var _end_btn: Button
var _log_modal: DebugLogModal
var _total_length_m: float = 0.0


func setup(
	route_name: String,
	trainer_label: String,
	is_demo: bool,
	is_real_sector: bool,
	waypoints: Array[Dictionary],
	total_length_m: float
) -> void:
	_total_length_m = total_length_m

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = preload("res://themes/solride_tv_10ft.tres")
	add_child(root)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 36)
	root.add_child(margin)

	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 12)
	margin.add_child(layout)

	# --- Top Row: Glassmorphic Route Card + Sparkline (left) | Logs + Coral End Ride (right) ---
	var top_row := HBoxContainer.new()
	top_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	top_row.add_theme_constant_override("separation", DesignTokens.SPACE_MD)
	layout.add_child(top_row)

	var route_card := PanelContainer.new()
	route_card.custom_minimum_size = Vector2(360, 0)
	var card_style := DesignTokens.make_stylebox(
		Color("#13202ECC"),
		Color("#FFFFFF42"),
		1,
		DesignTokens.RADIUS_LG,
		20,
		14
	)
	card_style.shadow_color = Color(0.02, 0.08, 0.14, 0.28)
	card_style.shadow_size = 10
	route_card.add_theme_stylebox_override("panel", card_style)
	top_row.add_child(route_card)

	var card_col := VBoxContainer.new()
	card_col.add_theme_constant_override("separation", 6)
	route_card.add_child(card_col)

	var title := Label.new()
	title.text = route_name
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	card_col.add_child(title)

	var source_text: String = "REAL SECTOR" if is_real_sector else "PREVIEW SECTOR"
	var meta := Label.new()
	meta.text = "%s  ·  %s" % [("DEMO" if is_demo else trainer_label), source_text]
	meta.add_theme_font_size_override("font_size", 13)
	meta.add_theme_color_override("font_color", DesignTokens.BRAND_MINT if is_real_sector else DesignTokens.BRAND_AMBER)
	card_col.add_child(meta)

	_sparkline = _ElevationSparkline.new()
	_sparkline.custom_minimum_size = Vector2(316, 48)
	_sparkline.set_waypoints(waypoints, total_length_m)
	card_col.add_child(_sparkline)

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(top_spacer)

	var action_col := HBoxContainer.new()
	action_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	action_col.add_theme_constant_override("separation", 12)
	top_row.add_child(action_col)

	_logs_btn = Button.new()
	_logs_btn.text = "Logs"
	_logs_btn.custom_minimum_size = Vector2(104, 50)
	_apply_dark_glass_button(_logs_btn)
	_logs_btn.pressed.connect(func() -> void:
		open_logs()
		logs_requested.emit()
	)
	action_col.add_child(_logs_btn)

	_end_btn = Button.new()
	_end_btn.text = "End Ride"
	_end_btn.custom_minimum_size = Vector2(148, 50)
	_apply_coral_button(_end_btn)
	_end_btn.pressed.connect(func() -> void:
		end_ride_requested.emit()
	)
	action_col.add_child(_end_btn)

	# --- Flexible Viewport Center ---
	var mid_spacer := Control.new()
	mid_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(mid_spacer)

	# --- Bottom Stack: Telemetry Pill + Dedicated Non-Overlapping Helper Hint Row ---
	var bottom_col := VBoxContainer.new()
	bottom_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_col.alignment = BoxContainer.ALIGNMENT_END
	bottom_col.add_theme_constant_override("separation", 14)
	layout.add_child(bottom_col)

	var pill_center := CenterContainer.new()
	pill_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_col.add_child(pill_center)

	var bottom_pill := PanelContainer.new()
	var pill_style := DesignTokens.make_stylebox(
		Color("#13202ED6"),
		Color("#FFFFFF3D"),
		1,
		DesignTokens.RADIUS_PILL,
		32,
		14
	)
	pill_style.shadow_color = Color(0.02, 0.08, 0.14, 0.30)
	pill_style.shadow_size = 12
	bottom_pill.add_theme_stylebox_override("panel", pill_style)
	pill_center.add_child(bottom_pill)

	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 28)
	bottom_pill.add_child(stats)

	_speed_label = _add_stat(stats, "28.0 km/h", DesignTokens.TEXT_PRIMARY, 136.0)
	_add_divider(stats)
	_dist_label = _add_stat(stats, "0.00 / %.2f km" % (total_length_m / 1000.0), DesignTokens.TEXT_PRIMARY, 178.0)
	_add_divider(stats)
	_grade_label = _add_stat(stats, "— 0.0%", DesignTokens.BRAND_MINT, 108.0)
	_add_divider(stats)
	_elev_label = _add_stat(stats, "0 m", DesignTokens.TEXT_MUTED, 84.0)

	var hint_wrap := MarginContainer.new()
	hint_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_wrap.add_theme_constant_override("margin_top", 6)
	hint_wrap.add_theme_constant_override("margin_bottom", 4)
	bottom_col.add_child(hint_wrap)

	var hint := Label.new()
	hint.text = "Up/Down: Speed  ·  Back: Home Hub"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color("#F8FAFCDE"))
	hint.add_theme_color_override("font_shadow_color", Color(0.05, 0.10, 0.16, 0.65))
	hint.add_theme_constant_override("shadow_offset_y", 1)
	hint_wrap.add_child(hint)

	# --- Finish Overlay ---
	_finish_overlay = CenterContainer.new()
	_finish_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_finish_overlay.visible = false
	root.add_child(_finish_overlay)

	var fin_card := PanelContainer.new()
	fin_card.add_theme_stylebox_override(
		"panel",
		DesignTokens.make_stylebox(Color("#13202EE8"), DesignTokens.BRAND_MINT, 2, DesignTokens.RADIUS_LG, 36, 28)
	)
	_finish_overlay.add_child(fin_card)

	var fin_col := VBoxContainer.new()
	fin_col.add_theme_constant_override("separation", DesignTokens.SPACE_MD)
	fin_card.add_child(fin_col)

	var fin_title := Label.new()
	fin_title.text = "Sector Complete"
	fin_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fin_title.add_theme_font_size_override("font_size", 32)
	fin_title.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	fin_col.add_child(fin_title)

	var fin_btns := HBoxContainer.new()
	fin_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	fin_btns.add_theme_constant_override("separation", DesignTokens.SPACE_MD)
	fin_col.add_child(fin_btns)

	_restart_btn = Button.new()
	_restart_btn.text = "Ride Again"
	_restart_btn.custom_minimum_size = Vector2(180, 56)
	DesignTokens.apply_primary_button_style(_restart_btn)
	_restart_btn.pressed.connect(func() -> void:
		restart_requested.emit()
	)
	fin_btns.add_child(_restart_btn)

	var home_btn := Button.new()
	home_btn.text = "Back to Home Hub"
	home_btn.custom_minimum_size = Vector2(220, 56)
	_apply_coral_button(home_btn)
	home_btn.pressed.connect(func() -> void:
		end_ride_requested.emit()
	)
	fin_btns.add_child(home_btn)

	_log_modal = DebugLogModal.new()
	_log_modal.modal_closed.connect(func() -> void:
		if _logs_btn != null:
			_logs_btn.grab_focus()
	)
	root.add_child(_log_modal)


func update_telemetry(speed_kmh: float, distance_m: float, grade_pct: float, elev_m: float) -> void:
	if _speed_label == null:
		return
	_speed_label.text = "%.1f km/h" % speed_kmh
	_dist_label.text = "%.2f / %.2f km" % [distance_m / 1000.0, _total_length_m / 1000.0]
	var arrow: String = "▲ " if grade_pct > 0.4 else ("▼ " if grade_pct < -0.4 else "— ")
	_grade_label.text = "%s%.1f%%" % [arrow, grade_pct]
	var grade_col: Color = (
		Color("#F07B68")
		if grade_pct > 4.0
		else (DesignTokens.BRAND_MINT if grade_pct >= -1.0 else DesignTokens.BRAND_AMBER)
	)
	if _grade_label.label_settings != null:
		_grade_label.label_settings.font_color = grade_col
	else:
		_grade_label.add_theme_color_override("font_color", grade_col)
	_elev_label.text = "%d m" % int(round(elev_m))
	if _sparkline != null:
		_sparkline.set_progress(distance_m)


func set_finished(show_finish: bool) -> void:
	if _finish_overlay == null:
		return
	_finish_overlay.visible = show_finish
	if show_finish and _restart_btn != null:
		_restart_btn.grab_focus()


func is_logs_open() -> bool:
	return _log_modal != null and _log_modal.visible


func open_logs() -> void:
	if _log_modal != null:
		_log_modal.open_modal()


func close_logs() -> void:
	if _log_modal != null:
		_log_modal.close_modal()


func _add_stat(parent: HBoxContainer, initial: String, color: Color, min_w: float) -> Label:
	var lbl := Label.new()
	lbl.text = initial
	lbl.custom_minimum_size = Vector2(min_w, 0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 22)
	lbl.add_theme_color_override("font_color", color)
	DesignTokens.apply_tabular_numerals(lbl)
	parent.add_child(lbl)
	return lbl


func _add_divider(parent: HBoxContainer) -> void:
	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(1, 22)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.color = Color("#FFFFFF2B")
	parent.add_child(bar)


func _apply_coral_button(btn: Button) -> void:
	var coral := Color("#F07B68")
	var coral_focus := Color("#FF9380")
	var coral_press := Color("#DA6552")
	btn.add_theme_stylebox_override("normal", DesignTokens.make_stylebox(coral, Color("#FFFFFF38"), 1, DesignTokens.RADIUS_PILL, 24, 10))
	btn.add_theme_stylebox_override("hover", DesignTokens.make_stylebox(coral_focus, Color.WHITE, 2, DesignTokens.RADIUS_PILL, 24, 10, 2))
	btn.add_theme_stylebox_override("focus", DesignTokens.make_stylebox(coral_focus, Color.WHITE, 2, DesignTokens.RADIUS_PILL, 24, 10, 2))
	btn.add_theme_stylebox_override("pressed", DesignTokens.make_stylebox(coral_press, Color.WHITE, 2, DesignTokens.RADIUS_PILL, 24, 10))
	btn.add_theme_color_override("font_color", Color("#0F172A"))
	btn.add_theme_color_override("font_hover_color", Color("#0F172A"))
	btn.add_theme_color_override("font_focus_color", Color("#0F172A"))
	btn.add_theme_color_override("font_pressed_color", Color("#0F172A"))
	btn.add_theme_font_size_override("font_size", 18)


func _apply_dark_glass_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", DesignTokens.make_stylebox(Color("#13202EC8"), Color("#FFFFFF3D"), 1, DesignTokens.RADIUS_PILL, 20, 10))
	btn.add_theme_stylebox_override("hover", DesignTokens.make_stylebox(Color("#1D3044E0"), DesignTokens.BRAND_MINT, 2, DesignTokens.RADIUS_PILL, 20, 10, 2))
	btn.add_theme_stylebox_override("focus", DesignTokens.make_stylebox(Color("#1D3044E0"), DesignTokens.BRAND_MINT, 2, DesignTokens.RADIUS_PILL, 20, 10, 2))
	btn.add_theme_stylebox_override("pressed", DesignTokens.make_stylebox(Color("#0F1A26E8"), DesignTokens.BRAND_MINT, 2, DesignTokens.RADIUS_PILL, 20, 10))
	btn.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", DesignTokens.TEXT_PRIMARY)
	btn.add_theme_color_override("font_focus_color", DesignTokens.TEXT_PRIMARY)
	btn.add_theme_color_override("font_pressed_color", DesignTokens.TEXT_PRIMARY)
	btn.add_theme_font_size_override("font_size", 18)


class _ElevationSparkline extends Control:
	var _points: Array[Vector2] = []
	var _grades: Array[float] = []
	var _total_m: float = 1.0
	var _current_m: float = 0.0

	func set_waypoints(waypoints: Array[Dictionary], total_m: float) -> void:
		_points.clear()
		_grades.clear()
		_total_m = maxf(total_m, 1.0)
		if waypoints.size() < 2:
			queue_redraw()
			return
		var min_e: float = INF
		var max_e: float = -INF
		for wp in waypoints:
			var e: float = float(wp.get("y", 0.0))
			min_e = minf(min_e, e)
			max_e = maxf(max_e, e)
		var span: float = maxf(max_e - min_e, 8.0)
		for wp in waypoints:
			var nx: float = clampf(float(wp.get("distance_m", 0.0)) / _total_m, 0.0, 1.0)
			var ny: float = clampf((float(wp.get("y", 0.0)) - min_e) / span, 0.0, 1.0)
			_points.append(Vector2(nx, ny))
			_grades.append(float(wp.get("grade_pct", 0.0)))
		queue_redraw()

	func set_progress(dist_m: float) -> void:
		_current_m = clampf(dist_m, 0.0, _total_m)
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if _points.size() < 2 or w < 4.0 or h < 4.0:
			draw_line(Vector2(0.0, h * 0.65), Vector2(w, h * 0.35), DesignTokens.BRAND_MINT, 2.5, true)
			return
		var pad_y: float = 6.0
		var usable_h: float = maxf(h - pad_y * 2.0, 4.0)
		var prog_t: float = clampf(_current_m / _total_m, 0.0, 1.0)

		var screen_pts: PackedVector2Array = PackedVector2Array()
		for p in _points:
			screen_pts.append(Vector2(p.x * w, h - pad_y - p.y * usable_h))

		# Soft translucent area fill beneath profile.
		var poly: PackedVector2Array = PackedVector2Array()
		poly.append(Vector2(0.0, h))
		for sp in screen_pts:
			poly.append(sp)
		poly.append(Vector2(w, h))
		draw_colored_polygon(poly, Color(0.18, 0.77, 0.71, 0.16))

		# Slope-colored profile segments.
		for i in range(screen_pts.size() - 1):
			var g: float = _grades[i]
			var seg_col: Color = Color("#F07B68") if g > 4.5 else (DesignTokens.BRAND_AMBER if g > 2.0 else DesignTokens.BRAND_MINT)
			if _points[i].x > prog_t:
				seg_col.a = 0.42
			draw_line(screen_pts[i], screen_pts[i + 1], seg_col, 2.8, true)

		# Live rider progress marker on sparkline.
		var marker_pos: Vector2 = screen_pts[screen_pts.size() - 1]
		for i in range(_points.size() - 1):
			if _points[i + 1].x >= prog_t:
				var span_x: float = maxf(_points[i + 1].x - _points[i].x, 1e-5)
				var lt: float = clampf((prog_t - _points[i].x) / span_x, 0.0, 1.0)
				marker_pos = screen_pts[i].lerp(screen_pts[i + 1], lt)
				break
		draw_circle(marker_pos, 6.2, Color(0.08, 0.13, 0.18, 0.90))
		draw_circle(marker_pos, 4.2, Color("#F07B68"))
