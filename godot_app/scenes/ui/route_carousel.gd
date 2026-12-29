extends HBoxContainer
class_name RouteCarousel

# Horizontal D-pad/touch route selector implementing DLS v2 section 5.4 (RouteCard).

signal route_focused(route: Dictionary, index: int)
signal route_confirmed(route: Dictionary, index: int)

var _routes: Array = []
var _cards: Array[Button] = []
var _selected_index: int = 0


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", DesignTokens.SPACE_LG)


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
	card.custom_minimum_size = Vector2(380, 224)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.focus_mode = Control.FOCUS_ALL
	card.text = ""
	DesignTokens.attach_focus_motion(card, 1.05)

	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", DesignTokens.SPACE_SM)
	card.add_child(col)

	var preview := _MiniSilhouette.new()
	preview.custom_minimum_size = Vector2(0, 108)
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.set_profile(route.get("elevation_profile", []))
	col.add_child(preview)

	var info := MarginContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_theme_constant_override("margin_left", DesignTokens.SPACE_MD)
	info.add_theme_constant_override("margin_right", DesignTokens.SPACE_MD)
	info.add_theme_constant_override("margin_bottom", DesignTokens.SPACE_SM)
	col.add_child(info)

	var info_col := VBoxContainer.new()
	info_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_col.add_theme_constant_override("separation", 4)
	info.add_child(info_col)

	var title := Label.new()
	title.text = str(route.get("name", ""))
	title.add_theme_font_size_override("font_size", DesignTokens.TYPE_BODY)
	title.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_col.add_child(title)

	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override("separation", DesignTokens.SPACE_SM)
	info_col.add_child(bottom)

	var diff := Label.new()
	diff.text = str(route.get("difficulty", "")).to_upper()
	diff.add_theme_font_size_override("font_size", DesignTokens.TYPE_CAPTION)
	diff.add_theme_color_override("font_color", DesignTokens.ACCENT_FOCUS)
	diff.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(diff)

	var metrics := Label.new()
	var km := float(route.get("distance_m", 0.0)) / 1000.0
	var elev := int(round(float(route.get("elevation_gain_m", 0.0))))
	metrics.text = "%.1f km · %d m" % [km, elev]
	metrics.add_theme_font_size_override("font_size", DesignTokens.TYPE_CAPTION)
	metrics.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	metrics.mouse_filter = Control.MOUSE_FILTER_IGNORE
	DesignTokens.apply_tabular_numerals(metrics)
	bottom.add_child(metrics)

	card.focus_entered.connect(func() -> void:
		_selected_index = index
		_refresh_card_styles()
		route_focused.emit(_routes[index], index)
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
		var normal_bg := DesignTokens.SURFACE_CARD_FOCUS if is_selected else DesignTokens.SURFACE_CARD
		var normal_border := DesignTokens.ACCENT_CTA if is_selected else DesignTokens.BORDER_SUBTLE
		var normal_bw := 2 if is_selected else 1
		card.add_theme_stylebox_override(
			"normal",
			DesignTokens.make_stylebox(normal_bg, normal_border, normal_bw, DesignTokens.RADIUS_MD, 0, 0)
		)
		card.add_theme_stylebox_override(
			"focus",
			DesignTokens.make_stylebox(
				DesignTokens.SURFACE_CARD_FOCUS,
				DesignTokens.ACCENT_FOCUS,
				3,
				DesignTokens.RADIUS_MD,
				0,
				0,
				2
			)
		)
		card.add_theme_stylebox_override(
			"hover",
			DesignTokens.make_stylebox(
				DesignTokens.SURFACE_CARD_FOCUS,
				DesignTokens.ACCENT_FOCUS,
				3,
				DesignTokens.RADIUS_MD,
				0,
				0,
				2
			)
		)
		card.add_theme_stylebox_override(
			"pressed",
			DesignTokens.make_stylebox(
				DesignTokens.SURFACE_CARD_PRESSED,
				DesignTokens.ACCENT_FOCUS,
				3,
				DesignTokens.RADIUS_MD,
				0,
				0
			)
		)


class _MiniSilhouette extends Control:
	var _profile: Array = []

	func set_profile(profile: Array) -> void:
		_profile = profile
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.12, 0.16, 1.0), true)
		if _profile.size() < 2:
			return
		var min_e := INF
		var max_e := -INF
		for pt in _profile:
			var e := float(pt.get("elevation_m", 0.0))
			min_e = minf(min_e, e)
			max_e = maxf(max_e, e)
		var span := maxf(max_e - min_e, 10.0)
		var line := PackedVector2Array()
		var fill := PackedVector2Array()
		var count := _profile.size()
		for i in range(count):
			var x := (float(i) / float(count - 1)) * w
			var norm := (float(_profile[i].get("elevation_m", 0.0)) - min_e) / span
			var y := h - 10.0 - norm * (h - 26.0)
			line.append(Vector2(x, y))
			fill.append(Vector2(x, y))
		fill.append(Vector2(w, h))
		fill.append(Vector2(0.0, h))
		var shade := DesignTokens.ACCENT_CTA
		shade.a = 0.25
		draw_colored_polygon(fill, shade)
		draw_polyline(line, DesignTokens.ACCENT_CTA, 2.0, true)
