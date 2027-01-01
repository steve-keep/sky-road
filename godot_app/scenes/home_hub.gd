extends Control

# Zero-login Game Hub / Start Screen (Sprint 2 & 2b: US-M01–US-M12, DLS v3 Sunset Glassmorphism).
# No login, signup, or network calls on boot. All routes and trainer state flow from solride_core.

var _shell: AppShell
var _header: HeaderBar
var _catalog: RouteCatalogService
var _trainer_service: TrainerLinkService
var _elevation_card: ElevationProfileCard
var _carousel: RouteCarousel
var _demo_toggle: Button
var _demo_glass_mat: ShaderMaterial
var _demo_label: Label
var _start_btn: Button
var _start_grad_mat: ShaderMaterial
var _start_label: Label
var _pairing_modal: TrainerPairingModal
var _log_modal: DebugLogModal
var _loading_overlay: RideLoadingOverlay


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = preload("res://themes/solride_tv_10ft.tres")

	_catalog = RouteCatalogService.new()
	add_child(_catalog)
	_trainer_service = TrainerLinkService.new()
	add_child(_trainer_service)

	_shell = preload("res://scenes/ui/app_shell.gd").new()
	add_child(_shell)
	_shell.content_root.add_theme_constant_override("separation", 20)

	# Branded DLS v3 Top Header Bar (US-M08)
	_header = HeaderBar.new()
	_header.pairing_requested.connect(_open_pairing_modal)
	_header.logs_requested.connect(_open_log_modal)
	_shell.content_root.add_child(_header)

	# Split Frosted-Glass Hero Card + Live Preview Pane (US-M09 & US-M10)
	_elevation_card = ElevationProfileCard.new()
	_elevation_card.preview_requested.connect(_begin_ride)
	_shell.content_root.add_child(_elevation_card)

	# 4-Column Glassmorphic Route Carousel with Sparklines (US-M11)
	_carousel = RouteCarousel.new()
	_carousel.route_focused.connect(_on_route_focused)
	_carousel.route_confirmed.connect(func(_route: Dictionary, _idx: int) -> void:
		_start_btn.grab_focus()
	)
	_shell.content_root.add_child(_carousel)

	# Bottom Action Bar: Glass Demo Mode Pill (left) + Coral-to-Teal Start Ride CTA (right) (US-M12)
	var cta_row := HBoxContainer.new()
	cta_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cta_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	cta_row.add_theme_constant_override("separation", DesignTokens.SPACE_MD)
	_shell.content_root.add_child(cta_row)

	_demo_toggle = _build_demo_pill()
	cta_row.add_child(_demo_toggle)

	var cta_spacer := Control.new()
	cta_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cta_row.add_child(cta_spacer)

	_start_btn = _build_start_cta()
	cta_row.add_child(_start_btn)

	# Modals & transition overlay
	_pairing_modal = TrainerPairingModal.new()
	_pairing_modal.bind_service(_trainer_service)
	_pairing_modal.modal_closed.connect(func() -> void:
		_header.bt_button.grab_focus()
	)
	_pairing_modal.demo_ride_requested.connect(func() -> void:
		_start_btn.grab_focus()
	)
	add_child(_pairing_modal)

	_log_modal = DebugLogModal.new()
	_log_modal.modal_closed.connect(func() -> void:
		_header.logs_button.grab_focus()
	)
	add_child(_log_modal)

	_loading_overlay = RideLoadingOverlay.new()
	_loading_overlay.loading_complete.connect(_enter_ride_placeholder)
	add_child(_loading_overlay)

	_trainer_service.state_changed.connect(func(state: Dictionary) -> void:
		_header.apply_trainer_state(state)
		_refresh_demo_button(state)
	)
	var initial_state := _trainer_service.get_state()
	_header.apply_trainer_state(initial_state)
	_refresh_demo_button(initial_state)

	var routes := _catalog.list_routes()
	_safe_log("INFO", "HOME", "HomeHub ready: routes=%d trainer=%s" % [routes.size(), str(initial_state.get("kind", "?"))])
	for r in routes:
		if r is Dictionary:
			var rd: Dictionary = r as Dictionary
			_safe_log(
				"INFO",
				"HOME",
				"Route catalog entry: id=%s source=%s km=%.2f elev_m=%d" % [
					str(rd.get("id", "?")),
					str(rd.get("data_source", "stub")),
					float(rd.get("distance_m", 0.0)) / 1000.0,
					int(round(float(rd.get("elevation_gain_m", 0.0)))),
				]
			)
	_carousel.set_routes(routes)
	if routes.is_empty():
		_elevation_card.set_route({})

	_wire_focus_graph()
	call_deferred("_set_initial_focus")


func _build_demo_pill() -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(180, 64)
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.text = ""
	var empty := DesignTokens.make_empty_stylebox(0, 0)
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", empty)
	btn.add_theme_stylebox_override("focus", empty)
	btn.add_theme_stylebox_override("pressed", empty)
	DesignTokens.attach_focus_motion(btn, 1.04)

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_demo_glass_mat = DesignTokens.attach_glass_shader(
		bg,
		DesignTokens.GLASS_PILL,
		Vector4(32.0, 32.0, 32.0, 32.0),
		1.0,
		DesignTokens.GLASS_BORDER,
		2.2,
		3.0
	)
	btn.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", DesignTokens.SPACE_LG)
	margin.add_theme_constant_override("margin_right", DesignTokens.SPACE_LG)
	btn.add_child(margin)

	_demo_label = Label.new()
	_demo_label.text = "Demo Mode"
	_demo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_demo_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_demo_label.add_theme_font_size_override("font_size", 22)
	_demo_label.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	_demo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(_demo_label)

	btn.focus_entered.connect(func() -> void:
		_demo_glass_mat.set_shader_parameter("border_width", 3.0)
		_demo_glass_mat.set_shader_parameter("border_color", DesignTokens.BRAND_MINT)
	)
	btn.focus_exited.connect(func() -> void:
		_demo_glass_mat.set_shader_parameter("border_width", 1.0)
		_demo_glass_mat.set_shader_parameter("border_color", DesignTokens.GLASS_BORDER)
	)
	btn.pressed.connect(_toggle_demo_mode)
	return btn


func _build_start_cta() -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(360, 64)
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.text = ""
	var empty := DesignTokens.make_empty_stylebox(0, 0)
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", empty)
	btn.add_theme_stylebox_override("focus", empty)
	btn.add_theme_stylebox_override("pressed", empty)
	DesignTokens.attach_focus_motion(btn, 1.04)

	var grad_bg := ColorRect.new()
	grad_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grad_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_start_grad_mat = ShaderMaterial.new()
	_start_grad_mat.shader = preload(DesignTokens.SHADER_GRADIENT_PILL)
	_start_grad_mat.set_shader_parameter("color_start", DesignTokens.BRAND_CORAL_LIGHT)
	_start_grad_mat.set_shader_parameter("color_end", DesignTokens.BRAND_MINT)
	_start_grad_mat.set_shader_parameter("brightness", 1.0)
	_start_grad_mat.set_shader_parameter("border_width", 0.0)
	grad_bg.material = _start_grad_mat
	grad_bg.resized.connect(func() -> void:
		_start_grad_mat.set_shader_parameter("panel_size", grad_bg.size)
	)
	_start_grad_mat.set_shader_parameter("panel_size", grad_bg.size)
	btn.add_child(grad_bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", DesignTokens.SPACE_XL)
	margin.add_theme_constant_override("margin_right", DesignTokens.SPACE_XL)
	btn.add_child(margin)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	margin.add_child(row)

	_start_label = Label.new()
	_start_label.text = "Start Ride"
	_start_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_start_label.add_theme_font_size_override("font_size", 22)
	_start_label.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	_start_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_start_label)

	row.add_child(VectorGlyph.create(VectorGlyph.Kind.CYCLIST, 28.0, DesignTokens.TEXT_ON_LIGHT))
	row.add_child(VectorGlyph.create(VectorGlyph.Kind.SPARKLE, 16.0, DesignTokens.BRAND_AMBER))

	_start_label.minimum_size_changed.connect(_sync_start_cta_width)
	_sync_start_cta_width()

	btn.focus_entered.connect(func() -> void:
		_start_grad_mat.set_shader_parameter("border_width", 3.0)
	)
	btn.focus_exited.connect(func() -> void:
		_start_grad_mat.set_shader_parameter("border_width", 0.0)
	)
	btn.button_down.connect(func() -> void:
		_start_grad_mat.set_shader_parameter("brightness", 0.90)
	)
	btn.button_up.connect(func() -> void:
		_start_grad_mat.set_shader_parameter("brightness", 1.0)
	)
	btn.pressed.connect(_begin_ride)
	return btn


func _sync_start_cta_width() -> void:
	if _start_btn == null or _start_label == null:
		return
	var text_w := _start_label.get_minimum_size().x
	_start_btn.custom_minimum_size = Vector2(maxf(text_w + 136.0, 280.0), 64.0)


func _on_route_focused(route: Dictionary, _idx: int) -> void:
	_elevation_card.set_route(route)
	_update_start_cta(route)
	var route_id := str(route.get("id", "coastal_intro"))
	_shell.set_backdrop_path(DesignTokens.route_backdrop_path(route_id), 0.26)


func _set_initial_focus() -> void:
	var first_card := _carousel.get_card(0)
	if first_card != null:
		first_card.grab_focus()
	else:
		_start_btn.grab_focus()


func _wire_focus_graph() -> void:
	var cards := _carousel.get_cards()
	var bt_path := _header.bt_button.get_path()
	var logs_path := _header.logs_button.get_path()
	var demo_path := _demo_toggle.get_path()
	var start_path := _start_btn.get_path()

	# Top bar Bluetooth & Logs buttons wrap cleanly into the carousel / CTAs
	_header.bt_button.focus_neighbor_left = logs_path
	_header.bt_button.focus_neighbor_right = logs_path
	_header.bt_button.focus_neighbor_top = start_path
	_header.bt_button.focus_neighbor_bottom = cards[cards.size() - 1].get_path() if not cards.is_empty() else start_path

	_header.logs_button.focus_neighbor_left = bt_path
	_header.logs_button.focus_neighbor_right = bt_path
	_header.logs_button.focus_neighbor_top = start_path
	_header.logs_button.focus_neighbor_bottom = cards[cards.size() - 1].get_path() if not cards.is_empty() else start_path

	for i in range(cards.size()):
		var card := cards[i]
		var left_target := cards[i - 1].get_path() if i > 0 else cards[cards.size() - 1].get_path()
		var right_target := cards[i + 1].get_path() if i < cards.size() - 1 else cards[0].get_path()
		var down_target := demo_path if i < cards.size() / 2 else start_path
		card.focus_neighbor_left = left_target
		card.focus_neighbor_right = right_target
		card.focus_neighbor_top = bt_path
		card.focus_neighbor_bottom = down_target

	var up_from_demo := cards[0].get_path() if not cards.is_empty() else bt_path
	var up_from_start := cards[cards.size() - 1].get_path() if not cards.is_empty() else bt_path

	_demo_toggle.focus_neighbor_top = up_from_demo
	_demo_toggle.focus_neighbor_bottom = bt_path
	_demo_toggle.focus_neighbor_left = start_path
	_demo_toggle.focus_neighbor_right = start_path

	_start_btn.focus_neighbor_top = up_from_start
	_start_btn.focus_neighbor_bottom = bt_path
	_start_btn.focus_neighbor_left = demo_path
	_start_btn.focus_neighbor_right = demo_path


func _update_start_cta(route: Dictionary) -> void:
	if _start_label == null:
		return
	if route.is_empty():
		_start_label.text = "Start Ride"
	else:
		_start_label.text = "Start Ride · %s" % str(route.get("name", ""))
	_sync_start_cta_width()


func _refresh_demo_button(state: Dictionary) -> void:
	if _demo_label == null:
		return
	var is_demo := bool(state.get("is_demo", false))
	_demo_label.text = "DEMO Active" if is_demo else "Demo Mode"
	_demo_label.add_theme_color_override(
		"font_color",
		DesignTokens.STATUS_DEMO if is_demo else DesignTokens.TEXT_PRIMARY
	)


func _open_pairing_modal() -> void:
	_pairing_modal.open_modal()


func _open_log_modal() -> void:
	_log_modal.open_modal()


func _toggle_demo_mode() -> void:
	var state := _trainer_service.get_state()
	if bool(state.get("is_demo", false)):
		_trainer_service.disconnect_trainer()
	else:
		_trainer_service.enable_demo_mode()


func _begin_ride() -> void:
	var state := _trainer_service.get_state()
	if str(state.get("kind", "disconnected")) != "connected":
		state = _trainer_service.enable_demo_mode()
	var route := _carousel.get_selected_route()
	_safe_log("INFO", "HOME", "Start Ride pressed: route=%s trainer=%s" % [str(route.get("id", "?")), str(state.get("kind", "?"))])
	_loading_overlay.begin_transition(route, state)


func _enter_ride_placeholder(route: Dictionary, trainer_state: Dictionary) -> void:
	var is_demo := bool(trainer_state.get("is_demo", false)) or str(trainer_state.get("kind", "")) != "connected"
	ProjectSettings.set_meta("solride_active_route", route)
	ProjectSettings.set_meta("solride_active_is_demo", is_demo)
	ProjectSettings.set_meta("solride_active_trainer_label", str(trainer_state.get("label", "DEMO")))
	var target := "res://scenes/ride_sector.tscn"
	_safe_log("INFO", "SCENE", "Transitioning to %s (route=%s, demo=%s)" % [target, str(route.get("id", "?")), str(is_demo)])
	var err := get_tree().change_scene_to_file(target)
	if err != OK:
		_safe_log("ERROR", "SCENE", "change_scene_to_file(%s) failed with error %d" % [target, err])
		_loading_overlay.visible = false
		_log_modal.open_modal("Scene load failed (err %d)" % err)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _log_modal.visible:
			get_viewport().set_input_as_handled()
			_log_modal.close_modal()
		elif _pairing_modal.visible:
			get_viewport().set_input_as_handled()
			_pairing_modal.close_modal()


func _safe_log(level: String, tag: String, message: String) -> void:
	var logger: Node = get_node_or_null("/root/AppLogger")
	if logger != null and logger.has_method("record_entry"):
		logger.call("record_entry", level, tag, message)
	else:
		print("[" + level + "] [" + tag + "] " + message)
