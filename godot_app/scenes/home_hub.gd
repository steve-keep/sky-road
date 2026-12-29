extends Control

# Zero-login Game Hub / Start Screen (Sprint 2: US-M01, US-M02, US-M04, US-M05, US-M06).
# No login, signup, or network calls on boot. All routes and trainer state flow from solride_core.

var _catalog: RouteCatalogService
var _trainer_service: TrainerLinkService
var _status_pill: TrainerStatusPill
var _elevation_card: ElevationProfileCard
var _carousel: RouteCarousel
var _start_btn: Button
var _demo_toggle: Button
var _pairing_modal: TrainerPairingModal
var _loading_overlay: RideLoadingOverlay


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = preload("res://themes/solride_tv_10ft.tres")

	_catalog = RouteCatalogService.new()
	add_child(_catalog)
	_trainer_service = TrainerLinkService.new()
	add_child(_trainer_service)

	var shell := preload("res://scenes/ui/app_shell.gd").new()
	add_child(shell)

	# Top bar: Title + quiet Sprint 1 core greeting on left, TrainerStatusPill on right
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", DesignTokens.SPACE_MD)
	shell.content_root.add_child(top_bar)

	var brand_col := VBoxContainer.new()
	brand_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brand_col.add_theme_constant_override("separation", 2)
	top_bar.add_child(brand_col)

	var brand := Label.new()
	brand.text = "SolRide Mallorca"
	brand.add_theme_font_size_override("font_size", DesignTokens.TYPE_HEADING)
	brand.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	brand_col.add_child(brand)

	var core_greeting := _catalog.hello_greeting()
	var subtitle := Label.new()
	subtitle.text = core_greeting if not core_greeting.is_empty() else "Offline-ready Mallorca cycling"
	subtitle.add_theme_font_size_override("font_size", DesignTokens.TYPE_CAPTION)
	subtitle.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	brand_col.add_child(subtitle)

	_status_pill = TrainerStatusPill.new()
	_status_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status_pill.pressed.connect(_open_pairing_modal)
	top_bar.add_child(_status_pill)

	# Center showcase: ElevationProfileCard
	_elevation_card = ElevationProfileCard.new()
	shell.content_root.add_child(_elevation_card)

	# Route carousel (4 Mallorca routes from solride_core)
	_carousel = RouteCarousel.new()
	_carousel.route_focused.connect(func(route: Dictionary, _idx: int) -> void:
		_elevation_card.set_route(route)
		_update_start_cta(route)
	)
	_carousel.route_confirmed.connect(func(_route: Dictionary, _idx: int) -> void:
		_start_btn.grab_focus()
	)
	shell.content_root.add_child(_carousel)

	# Primary CTA row
	var cta_row := HBoxContainer.new()
	cta_row.alignment = BoxContainer.ALIGNMENT_END
	cta_row.add_theme_constant_override("separation", DesignTokens.SPACE_MD)
	shell.content_root.add_child(cta_row)

	_demo_toggle = Button.new()
	_demo_toggle.text = "Demo Mode"
	DesignTokens.apply_secondary_button_style(_demo_toggle, 72)
	DesignTokens.attach_focus_motion(_demo_toggle, 1.04)
	_demo_toggle.pressed.connect(_toggle_demo_mode)
	cta_row.add_child(_demo_toggle)

	_start_btn = Button.new()
	_start_btn.text = "Start Ride"
	DesignTokens.apply_primary_button_style(_start_btn)
	DesignTokens.attach_focus_motion(_start_btn, 1.04)
	_start_btn.pressed.connect(_begin_ride)
	cta_row.add_child(_start_btn)

	# Modals & transition overlay
	_pairing_modal = TrainerPairingModal.new()
	_pairing_modal.bind_service(_trainer_service)
	_pairing_modal.modal_closed.connect(func() -> void:
		_status_pill.grab_focus()
	)
	_pairing_modal.demo_ride_requested.connect(func() -> void:
		_start_btn.grab_focus()
	)
	add_child(_pairing_modal)

	_loading_overlay = RideLoadingOverlay.new()
	_loading_overlay.loading_complete.connect(_enter_ride_placeholder)
	add_child(_loading_overlay)

	_trainer_service.state_changed.connect(func(state: Dictionary) -> void:
		_status_pill.apply_state(state)
		_refresh_demo_button(state)
	)
	var initial_state := _trainer_service.get_state()
	_status_pill.apply_state(initial_state)
	_refresh_demo_button(initial_state)

	var routes := _catalog.list_routes()
	_carousel.set_routes(routes)
	if routes.is_empty():
		_elevation_card.set_route({})

	_wire_focus_graph()
	call_deferred("_set_initial_focus")


func _set_initial_focus() -> void:
	var first_card := _carousel.get_card(0)
	if first_card != null:
		first_card.grab_focus()
	else:
		_start_btn.grab_focus()


func _wire_focus_graph() -> void:
	var cards := _carousel.get_cards()
	var pill_path := _status_pill.get_path()
	var demo_path := _demo_toggle.get_path()
	var start_path := _start_btn.get_path()

	# Top bar TrainerStatusPill loops smoothly to carousel / CTAs
	_status_pill.focus_neighbor_left = pill_path
	_status_pill.focus_neighbor_right = pill_path
	_status_pill.focus_neighbor_top = start_path
	_status_pill.focus_neighbor_bottom = cards[cards.size() - 1].get_path() if not cards.is_empty() else start_path

	for i in range(cards.size()):
		var card := cards[i]
		var left_target := cards[i - 1].get_path() if i > 0 else cards[cards.size() - 1].get_path()
		var right_target := cards[i + 1].get_path() if i < cards.size() - 1 else cards[0].get_path()
		var down_target := demo_path if i < cards.size() / 2 else start_path
		card.focus_neighbor_left = left_target
		card.focus_neighbor_right = right_target
		card.focus_neighbor_top = pill_path
		card.focus_neighbor_bottom = down_target

	var up_from_demo := cards[0].get_path() if not cards.is_empty() else pill_path
	var up_from_start := cards[cards.size() - 1].get_path() if not cards.is_empty() else pill_path

	_demo_toggle.focus_neighbor_top = up_from_demo
	_demo_toggle.focus_neighbor_bottom = pill_path
	_demo_toggle.focus_neighbor_left = start_path
	_demo_toggle.focus_neighbor_right = start_path

	_start_btn.focus_neighbor_top = up_from_start
	_start_btn.focus_neighbor_bottom = pill_path
	_start_btn.focus_neighbor_left = demo_path
	_start_btn.focus_neighbor_right = demo_path


func _update_start_cta(route: Dictionary) -> void:
	if route.is_empty():
		_start_btn.text = "Start Ride"
	else:
		_start_btn.text = "Start Ride · %s" % str(route.get("name", ""))


func _refresh_demo_button(state: Dictionary) -> void:
	var is_demo := bool(state.get("is_demo", false))
	_demo_toggle.text = "DEMO Active" if is_demo else "Demo Mode"


func _open_pairing_modal() -> void:
	_pairing_modal.open_modal()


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
	_loading_overlay.begin_transition(route, state)


func _enter_ride_placeholder(route: Dictionary, trainer_state: Dictionary) -> void:
	var is_demo := bool(trainer_state.get("is_demo", false)) or str(trainer_state.get("kind", "")) != "connected"
	ProjectSettings.set_meta("solride_active_route", route)
	ProjectSettings.set_meta("solride_active_is_demo", is_demo)
	ProjectSettings.set_meta("solride_active_trainer_label", str(trainer_state.get("label", "DEMO")))
	get_tree().change_scene_to_file("res://scenes/ride_placeholder.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _pairing_modal.visible:
		get_viewport().set_input_as_handled()
		_pairing_modal.close_modal()
