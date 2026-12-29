extends Control
class_name TrainerPairingModal

# Full-screen scrim modal trapping D-pad focus per docs/design-system.md section 5.6.
# Supports Scanning, Device List, 10s Empty State, and Permission Denied recovery.

signal modal_closed
signal demo_ride_requested

var _service: TrainerLinkService
var _body_col: VBoxContainer
var _status_label: Label
var _device_list: VBoxContainer
var _close_btn: Button
var _demo_btn: Button
var _scan_again_btn: Button
var _sim_perm_btn: Button
var _sim_empty_btn: Button


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var scrim := ColorRect.new()
	scrim.color = DesignTokens.SCRIM_MODAL
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(760, 420)
	card.add_theme_stylebox_override(
		"panel",
		DesignTokens.make_stylebox(
			DesignTokens.SURFACE_CARD,
			DesignTokens.BORDER_SUBTLE,
			1,
			DesignTokens.RADIUS_MD,
			DesignTokens.SPACE_XL,
			DesignTokens.SPACE_XL
		)
	)
	center.add_child(card)

	_body_col = VBoxContainer.new()
	_body_col.add_theme_constant_override("separation", DesignTokens.SPACE_MD)
	card.add_child(_body_col)

	var header := HBoxContainer.new()
	_body_col.add_child(header)

	var title := Label.new()
	title.text = "Pair Smart Trainer"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", DesignTokens.TYPE_HEADING)
	title.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	header.add_child(title)

	_close_btn = Button.new()
	_close_btn.text = "Close"
	DesignTokens.apply_secondary_button_style(_close_btn, 48)
	DesignTokens.attach_focus_motion(_close_btn, 1.04)
	_close_btn.pressed.connect(close_modal)
	header.add_child(_close_btn)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", DesignTokens.TYPE_BODY)
	_status_label.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	_body_col.add_child(_status_label)

	_device_list = VBoxContainer.new()
	_device_list.add_theme_constant_override("separation", DesignTokens.SPACE_SM)
	_body_col.add_child(_device_list)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", DesignTokens.SPACE_MD)
	_body_col.add_child(actions)

	_demo_btn = Button.new()
	_demo_btn.text = "Continue in Demo Mode"
	DesignTokens.apply_primary_button_style(_demo_btn)
	DesignTokens.attach_focus_motion(_demo_btn, 1.04)
	_demo_btn.pressed.connect(func() -> void:
		if _service != null:
			_service.enable_demo_mode()
		close_modal()
		demo_ride_requested.emit()
	)
	actions.add_child(_demo_btn)

	_scan_again_btn = Button.new()
	_scan_again_btn.text = "Scan Again"
	DesignTokens.apply_secondary_button_style(_scan_again_btn, 60)
	DesignTokens.attach_focus_motion(_scan_again_btn, 1.04)
	_scan_again_btn.pressed.connect(_run_mock_discovery)
	actions.add_child(_scan_again_btn)

	var dev_row := HBoxContainer.new()
	dev_row.add_theme_constant_override("separation", DesignTokens.SPACE_SM)
	_body_col.add_child(dev_row)

	var dev_hint := Label.new()
	dev_hint.text = "DEV SIM:"
	dev_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dev_hint.add_theme_font_size_override("font_size", DesignTokens.TYPE_CAPTION)
	dev_hint.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	dev_row.add_child(dev_hint)

	_sim_perm_btn = Button.new()
	_sim_perm_btn.text = "Simulate Permission Denied"
	DesignTokens.apply_secondary_button_style(_sim_perm_btn, 48)
	DesignTokens.attach_focus_motion(_sim_perm_btn, 1.03)
	_sim_perm_btn.pressed.connect(func() -> void:
		if _service != null:
			render_state(_service.simulate_permission_denied())
	)
	dev_row.add_child(_sim_perm_btn)

	_sim_empty_btn = Button.new()
	_sim_empty_btn.text = "Simulate 10s Timeout"
	DesignTokens.apply_secondary_button_style(_sim_empty_btn, 48)
	DesignTokens.attach_focus_motion(_sim_empty_btn, 1.03)
	_sim_empty_btn.pressed.connect(func() -> void:
		if _service != null:
			render_state(_service.simulate_scan_timeout())
	)
	dev_row.add_child(_sim_empty_btn)


func bind_service(service: TrainerLinkService) -> void:
	_service = service


func open_modal() -> void:
	visible = true
	_run_mock_discovery()


func close_modal() -> void:
	visible = false
	modal_closed.emit()


func _run_mock_discovery() -> void:
	if _service == null:
		return
	var state := _service.start_scan()
	render_state(state)
	var devices := _service.simulate_discover_devices()
	state = _service.get_state()
	state["devices"] = devices
	render_state(state)


func render_state(state: Dictionary) -> void:
	for child in _device_list.get_children():
		_device_list.remove_child(child)
		child.queue_free()

	var kind := str(state.get("kind", "disconnected"))
	var err := str(state.get("error", ""))
	var devices: Array = state.get("devices", [])

	if kind == "permission_denied":
		_status_label.text = "▲! " + (
			err if not err.is_empty()
			else "Allow Bluetooth permissions in System Settings to scan for trainers."
		)
		_status_label.add_theme_color_override("font_color", DesignTokens.STATUS_WARNING)
		_demo_btn.text = "Continue in Demo Mode"
		_demo_btn.grab_focus()
	elif not err.is_empty() and devices.is_empty():
		_status_label.text = err
		_status_label.add_theme_color_override("font_color", DesignTokens.STATUS_WARNING)
		_demo_btn.text = "Start Demo Ride"
		_demo_btn.grab_focus()
	elif kind == "scanning" and devices.is_empty():
		_status_label.text = "Looking for FTMS trainers..."
		_status_label.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
		_demo_btn.text = "Continue in Demo Mode"
		_demo_btn.grab_focus()
	else:
		_status_label.text = "Select a smart trainer below or ride in Demo Mode:"
		_status_label.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
		_demo_btn.text = "Continue in Demo Mode"

	var first_row: Button = null
	for dev in devices:
		var row_btn := _build_device_row(dev)
		_device_list.add_child(row_btn)
		if first_row == null:
			first_row = row_btn

	if first_row != null:
		first_row.grab_focus()
	_wire_modal_focus()


func _build_device_row(dev: Dictionary) -> Button:
	var btn := Button.new()
	var bars := int(dev.get("signal_bars", 0))
	var bar_str := ""
	for i in range(3):
		bar_str += "▮" if i < bars else "▯"
	btn.text = "%s   %s   Connect" % [str(dev.get("name", "Trainer")), bar_str]
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	DesignTokens.apply_secondary_button_style(btn, 72)
	DesignTokens.attach_focus_motion(btn, 1.03)
	var device_id := str(dev.get("id", ""))
	btn.pressed.connect(func() -> void:
		if _service != null:
			_service.select_trainer(device_id)
		close_modal()
	)
	return btn


func _wire_modal_focus() -> void:
	var rows: Array[Control] = []
	for child in _device_list.get_children():
		if child is Control:
			rows.append(child as Control)

	_close_btn.focus_neighbor_bottom = rows[0].get_path() if not rows.is_empty() else _demo_btn.get_path()
	_close_btn.focus_neighbor_top = _sim_perm_btn.get_path()
	_close_btn.focus_neighbor_left = _close_btn.get_path()
	_close_btn.focus_neighbor_right = _close_btn.get_path()

	for i in range(rows.size()):
		var prev := _close_btn.get_path() if i == 0 else rows[i - 1].get_path()
		var nxt := _demo_btn.get_path() if i == rows.size() - 1 else rows[i + 1].get_path()
		rows[i].focus_neighbor_top = prev
		rows[i].focus_neighbor_bottom = nxt
		rows[i].focus_neighbor_left = rows[i].get_path()
		rows[i].focus_neighbor_right = rows[i].get_path()

	var above_actions := rows[rows.size() - 1].get_path() if not rows.is_empty() else _close_btn.get_path()
	_demo_btn.focus_neighbor_top = above_actions
	_demo_btn.focus_neighbor_bottom = _sim_perm_btn.get_path()
	_demo_btn.focus_neighbor_right = _scan_again_btn.get_path()
	_demo_btn.focus_neighbor_left = _scan_again_btn.get_path()

	_scan_again_btn.focus_neighbor_top = above_actions
	_scan_again_btn.focus_neighbor_bottom = _sim_empty_btn.get_path()
	_scan_again_btn.focus_neighbor_left = _demo_btn.get_path()
	_scan_again_btn.focus_neighbor_right = _demo_btn.get_path()

	_sim_perm_btn.focus_neighbor_top = _demo_btn.get_path()
	_sim_perm_btn.focus_neighbor_bottom = _close_btn.get_path()
	_sim_perm_btn.focus_neighbor_right = _sim_empty_btn.get_path()
	_sim_perm_btn.focus_neighbor_left = _sim_empty_btn.get_path()

	_sim_empty_btn.focus_neighbor_top = _scan_again_btn.get_path()
	_sim_empty_btn.focus_neighbor_bottom = _close_btn.get_path()
	_sim_empty_btn.focus_neighbor_left = _sim_perm_btn.get_path()
	_sim_empty_btn.focus_neighbor_right = _sim_perm_btn.get_path()
