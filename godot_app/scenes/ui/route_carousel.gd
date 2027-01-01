extends HBoxContainer
class_name RouteCarousel

# 4-column horizontal D-pad/touch route selector implementing DLS v3 §5.3 (US-M11).
# Frosted glass cards with difficulty pills, top-right distance or white Selected chip,
# slope/difficulty-colored sparklines, and glowing teal-to-coral gradient focus ring.

signal route_focused(route: Dictionary, index: int)
signal route_confirmed(route: Dictionary, index: int)

var _routes: Array = []
var _cards: Array[Button] = []
var _selected_index: int = 0


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", DesignTokens.SPACE_MD)


func set_routes(routes: Array) -> void:
	_routes = routes
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_cards.clear()

	for i in range(routes.size()):
		var route: Dictionary = routes[i]
		var card := _build_card(route, i)
		add_child(card)
		_cards.append(card)

	if not _cards.is_empty():
		_selected_index = 0
		_refresh_card_styles()
		route_focused.emit(_routes[0], 0)


func get_card(index: int) -> Button:
	if index >= 0 and index < _cards.size():
		return _cards[index]
	return null


func get_cards() -> Array[Button]:
	return _cards


func get_selected_route() -> Dictionary:
	if _selected_index >= 0 and _selected_index < _routes.size():
		return _routes[_selected_index]
	return {}


func _build_card(route: Dictionary, index: int) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(0, 136)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.focus_mode = Control.FOCUS_ALL
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.text = ""
	var empty := DesignTokens.make_empty_stylebox(0, 0)
	card.add_theme_stylebox_override("normal", empty)
	card.add_theme_stylebox_override("hover", empty)
	card.add_theme_stylebox_override("focus", empty)
	card.add_theme_stylebox_override("pressed", empty)
	DesignTokens.attach_focus_motion(card, 1.03)

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var glass_mat := DesignTokens.attach_glass_shader(
		bg,
		DesignTokens.GLASS_CARD,
		Vector4(16.0, 16.0, 16.0, 16.0),
		1.0,
		DesignTokens.GLASS_BORDER,
		2.4,
		3.0
	)
	card.add_child(bg)

	var spark_holder := MarginContainer.new()
	spark_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	spark_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spark_holder.add_theme_constant_override("margin_left", 16)
	spark_holder.add_theme_constant_override("margin_right", 16)
	spark_holder.add_theme_constant_override("margin_bottom", 8)
	card.add_child(spark_holder)

	var diff_str := str(route.get("difficulty", "Easy")).to_upper()
	var spark := _MiniSparkline.new()
	spark.custom_minimum_size = Vector2(0, 48)
	spark.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spark.size_flags_vertical = Control.SIZE_SHRINK_END
	spark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spark.set_data(route.get("elevation_profile", []), diff_str)
	spark_holder.add_child(spark)

	var content_margin := MarginContainer.new()
	content_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content_margin.add_theme_constant_override("margin_left", 20)
	content_margin.add_theme_constant_override("margin_right", 18)
	content_margin.add_theme_constant_override("margin_top", 16)
	content_margin.add_theme_constant_override("margin_bottom", 12)
	card.add_child(content_margin)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 8)
	content_margin.add_child(col)

	# Top row: Route name + Distance / white "Selected" chip
	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 8)
	col.add_child(top_row)

	var title := Label.new()
	title.text = str(route.get("name", ""))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_font_size_override("font_size", 23)
	title.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(title)

	var km := float(route.get("distance_m", 0.0)) / 1000.0
	var elev := int(round(float(route.get("elevation_gain_m", 0.0))))

	var dist_label := Label.new()
	dist_label.text = "%.1f km" % km
	dist_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dist_label.add_theme_font_size_override("font_size", DesignTokens.TYPE_CAPTION)
	dist_label.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	dist_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	DesignTokens.apply_tabular_numerals(dist_label)
	top_row.add_child(dist_label)

	var selected_chip := PanelContainer.new()
	selected_chip.visible = false
	selected_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	selected_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	selected_chip.add_theme_stylebox_override(
		"panel",
		DesignTokens.make_stylebox(Color("#F8FAFC"), Color.TRANSPARENT, 0, DesignTokens.RADIUS_SM, 12, 3)
	)
	top_row.add_child(selected_chip)

	var selected_lbl := Label.new()
	selected_lbl.text = "Selected"
	selected_lbl.add_theme_font_size_override("font_size", 14)
	selected_lbl.add_theme_color_override("font_color", DesignTokens.TEXT_ON_LIGHT)
	selected_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	selected_chip.add_child(selected_lbl)

	# Meta row: Difficulty badge + "14.2 km · 145 m"
	var meta_row := HBoxContainer.new()
	meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_theme_constant_override("separation", 10)
	col.add_child(meta_row)

	var diff_chip := PanelContainer.new()
	diff_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	diff_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	diff_chip.add_theme_stylebox_override(
		"panel",
		DesignTokens.make_stylebox(
			DesignTokens.difficulty_color(diff_str),
			Color.TRANSPARENT,
			0,
			DesignTokens.RADIUS_SM,
			10,
			2
		)
	)
	meta_row.add_child(diff_chip)

	var diff_lbl := Label.new()
	diff_lbl.text = diff_str
	diff_lbl.add_theme_font_size_override("font_size", 13)
	diff_lbl.add_theme_color_override(
		"font_color",
		DesignTokens.TEXT_ON_LIGHT if diff_str == "EASY" or diff_str == "MODERATE" else DesignTokens.TEXT_PRIMARY
	)
	diff_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	diff_chip.add_child(diff_lbl)

	var metrics := Label.new()
	metrics.text = "·  %.1f km · %d m" % [km, elev]
	metrics.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	metrics.add_theme_font_size_override("font_size", 16)
	metrics.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	metrics.mouse_filter = Control.MOUSE_FILTER_IGNORE
	DesignTokens.apply_tabular_numerals(metrics)
	meta_row.add_child(metrics)

	var is_real := str(route.get("data_source", "stub")) == "real"
	var src_color := DesignTokens.BRAND_MINT if is_real else DesignTokens.BRAND_AMBER
	var src_bg := Color(0.18, 0.77, 0.71, 0.20) if is_real else Color(0.96, 0.62, 0.04, 0.18)
	var src_chip := PanelContainer.new()
	src_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	src_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	src_chip.add_theme_stylebox_override(
		"panel",
		DesignTokens.make_stylebox(src_bg, src_color, 1, DesignTokens.RADIUS_SM, 6, 1)
	)
	meta_row.add_child(src_chip)

	var src_lbl := Label.new()
	src_lbl.text = "REAL" if is_real else "FALLBACK"
	src_lbl.add_theme_font_size_override("font_size", 11)
	src_lbl.add_theme_color_override("font_color", src_color)
	src_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	src_chip.add_child(src_lbl)

	card.set_meta("glass_mat", glass_mat)
	card.set_meta("dist_label", dist_label)
	card.set_meta("selected_chip", selected_chip)

	card.focus_entered.connect(func() -> void:
		_selected_index = index
		_refresh_card_styles()
		route_focused.emit(_routes[index], index)
	)
	card.button_down.connect(func() -> void:
		glass_mat.set_shader_parameter("use_gradient_border", false)
		glass_mat.set_shader_parameter("border_color", DesignTokens.BRAND_CORAL)
		glass_mat.set_shader_parameter("border_width", 3.0)
	)
	card.button_up.connect(func() -> void:
		_refresh_card_styles()
	)
	card.pressed.connect(func() -> void:
		_selected_index = index
		_refresh_card_styles()
		route_confirmed.emit(_routes[index], index)
	)
	return card


func _refresh_card_styles() -> void:
	for i in range(_cards.size()):
		var card := _cards[i]
		var is_selected := (i == _selected_index)
		var glass_mat := card.get_meta("glass_mat") as ShaderMaterial
		var dist_label := card.get_meta("dist_label") as Label
		var selected_chip := card.get_meta("selected_chip") as PanelContainer

		if dist_label != null:
			dist_label.visible = not is_selected
		if selected_chip != null:
			selected_chip.visible = is_selected

		if glass_mat == null:
			continue
		if is_selected:
			glass_mat.set_shader_parameter("tint_color", DesignTokens.GLASS_CARD_FOCUS)
			glass_mat.set_shader_parameter("border_width", 3.0)
			glass_mat.set_shader_parameter("use_gradient_border", true)
			glass_mat.set_shader_parameter("border_color", DesignTokens.BRAND_MINT)
			glass_mat.set_shader_parameter("border_color_end", DesignTokens.BRAND_CORAL_RING)
			glass_mat.set_shader_parameter("glow_strength", 0.90)
		else:
			glass_mat.set_shader_parameter("tint_color", DesignTokens.GLASS_CARD)
			glass_mat.set_shader_parameter("border_width", 1.0)
			glass_mat.set_shader_parameter("use_gradient_border", false)
			glass_mat.set_shader_parameter("border_color", DesignTokens.GLASS_BORDER)
			glass_mat.set_shader_parameter("border_color_end", DesignTokens.GLASS_BORDER)
			glass_mat.set_shader_parameter("glow_strength", 0.0)


class _MiniSparkline extends Control:
	var _profile: Array = []
	var _difficulty: String = "EASY"

	func set_data(profile: Array, difficulty: String) -> void:
		_profile = profile
		_difficulty = difficulty.to_upper()
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if _profile.size() < 2 or w <= 10.0 or h <= 10.0:
			return

		var min_e := INF
		var max_e := -INF
		for pt in _profile:
			var e := float(pt.get("elevation_m", 0.0))
			min_e = minf(min_e, e)
			max_e = maxf(max_e, e)
		var span := maxf(max_e - min_e, 10.0)

		var raw_pts: Array[Vector2] = []
		var count := _profile.size()
		for i in range(count):
			var x := (float(i) / float(count - 1)) * w
			var norm := (float(_profile[i].get("elevation_m", 0.0)) - min_e) / span
			var y := h - 6.0 - norm * (h - 14.0)
			raw_pts.append(Vector2(x, y))

		var smooth_pts := PackedVector2Array()
		var colors: Array[Color] = []
		var subdivs := 3
		for i in range(count - 1):
			var p0 := raw_pts[maxi(i - 1, 0)]
			var p1 := raw_pts[i]
			var p2 := raw_pts[i + 1]
			var p3 := raw_pts[mini(i + 2, count - 1)]
			for s in range(subdivs):
				var u := float(s) / float(subdivs)
				var pt_s := _catmull_rom(p0, p1, p2, p3, u)
				pt_s.y = clampf(pt_s.y, 4.0, h - 2.0)
				var t := clampf(pt_s.x / w, 0.0, 1.0)
				smooth_pts.append(pt_s)
				colors.append(_spark_color(t))
		smooth_pts.append(raw_pts[count - 1])
		colors.append(_spark_color(1.0))

		for i in range(smooth_pts.size() - 1):
			var a := smooth_pts[i]
			var b := smooth_pts[i + 1]
			if b.x <= a.x + 0.05:
				continue
			var ca := colors[i]
			var cb := colors[i + 1]
			draw_polygon(
				PackedVector2Array([a, b, Vector2(b.x, h), Vector2(a.x, h)]),
				PackedColorArray([
					Color(ca.r, ca.g, ca.b, 0.30),
					Color(cb.r, cb.g, cb.b, 0.30),
					Color(cb.r, cb.g, cb.b, 0.02),
					Color(ca.r, ca.g, ca.b, 0.02),
				])
			)
		for i in range(smooth_pts.size() - 1):
			var seg_col := colors[i].lerp(colors[i + 1], 0.5)
			draw_line(smooth_pts[i], smooth_pts[i + 1], seg_col, 2.2, true)

	func _spark_color(t: float) -> Color:
		match _difficulty:
			"EASY":
				var wave := clampf(1.0 - absf(t - 0.52) * 2.2, 0.0, 1.0)
				return DesignTokens.BRAND_MINT.lerp(DesignTokens.BRAND_CORAL_LIGHT, wave)
			"MODERATE":
				return DesignTokens.BRAND_AMBER.lerp(DesignTokens.DIFF_MODERATE, t)
			"HARD":
				return DesignTokens.BRAND_CORAL_LIGHT.lerp(DesignTokens.DIFF_HARD, t)
			"EPIC":
				return DesignTokens.BRAND_PURPLE.lerp(Color("#A78BFA"), t)
			_:
				return DesignTokens.BRAND_MINT

	func _catmull_rom(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
		var t2 := t * t
		var t3 := t2 * t
		return 0.5 * (
			(2.0 * p1)
			+ (-p0 + p2) * t
			+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
			+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
		)
