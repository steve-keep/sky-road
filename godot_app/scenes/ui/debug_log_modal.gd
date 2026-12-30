extends Control
class_name DebugLogModal

# In-app diagnostic log viewer modal (Home Hub + Ride HUD).
# Shows combined AppLogger session entries and Godot's native user://godot.log tail,
# with one-tap Copy to Clipboard and Save Log File actions.

signal modal_closed

var _log_view: TextEdit
var _status_label: Label
var _copy_btn: Button
var _save_btn: Button
var _refresh_btn: Button
var _clear_btn: Button
var _close_btn: Button


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = preload("res://themes/solride_tv_10ft.tres")

	var scrim := ColorRect.new()
	scrim.color = DesignTokens.SCRIM_MODAL
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(scrim)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 64)
	margin.add_theme_constant_override("margin_right", 64)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_bottom", 44)
	add_child(margin)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override(
		"panel",
		DesignTokens.make_stylebox(DesignTokens.GLASS_CARD, DesignTokens.GLASS_BORDER, 2, DesignTokens.RADIUS_LG, 28, 24)
	)
	margin.add_child(card)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", DesignTokens.SPACE_MD)
	card.add_child(col)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", DesignTokens.SPACE_MD)
	col.add_child(header)

	var title := Label.new()
	title.text = "Diagnostic Logs"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.add_theme_font_size_override("font_size", 15)
	_status_label.add_theme_color_override("font_color", DesignTokens.BRAND_MINT)
	header.add_child(_status_label)

	_log_view = TextEdit.new()
	_log_view.editable = false
	_log_view.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_log_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_view.add_theme_font_size_override("font_size", 15)
	_log_view.add_theme_color_override("font_readonly_color", DesignTokens.TEXT_PRIMARY)
	_log_view.add_theme_stylebox_override(
		"normal",
		DesignTokens.make_stylebox(Color("#0E141AEF"), DesignTokens.GLASS_BORDER, 1, DesignTokens.RADIUS_SM, 14, 12)
	)
	_log_view.add_theme_stylebox_override(
		"read_only",
		DesignTokens.make_stylebox(Color("#0E141AEF"), DesignTokens.GLASS_BORDER, 1, DesignTokens.RADIUS_SM, 14, 12)
	)
	col.add_child(_log_view)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 12)
	col.add_child(btn_row)

	_copy_btn = Button.new()
	_copy_btn.text = "Copy Logs"
	_copy_btn.custom_minimum_size = Vector2(160, 52)
	DesignTokens.apply_primary_button_style(_copy_btn)
	_copy_btn.pressed.connect(_on_copy)
	btn_row.add_child(_copy_btn)

	_save_btn = Button.new()
	_save_btn.text = "Save Log File"
	_save_btn.custom_minimum_size = Vector2(170, 52)
	DesignTokens.apply_secondary_button_style(_save_btn, 52)
	_save_btn.pressed.connect(_on_save)
	btn_row.add_child(_save_btn)

	_refresh_btn = Button.new()
	_refresh_btn.text = "Refresh"
	_refresh_btn.custom_minimum_size = Vector2(120, 52)
	DesignTokens.apply_secondary_button_style(_refresh_btn, 52)
	_refresh_btn.pressed.connect(refresh)
	btn_row.add_child(_refresh_btn)

	_clear_btn = Button.new()
	_clear_btn.text = "Clear"
	_clear_btn.custom_minimum_size = Vector2(110, 52)
	DesignTokens.apply_secondary_button_style(_clear_btn, 52)
	_clear_btn.pressed.connect(_on_clear)
	btn_row.add_child(_clear_btn)

	_close_btn = Button.new()
	_close_btn.text = "Close"
	_close_btn.custom_minimum_size = Vector2(120, 52)
	DesignTokens.apply_secondary_button_style(_close_btn, 52)
	_close_btn.pressed.connect(close_modal)
	btn_row.add_child(_close_btn)


func open_modal(initial_status: String = "") -> void:
	visible = true
	refresh()
	if not initial_status.is_empty():
		_status_label.text = initial_status
	_copy_btn.grab_focus()


func close_modal() -> void:
	visible = false
	modal_closed.emit()


func refresh() -> void:
	if _log_view == null:
		return
	var report := AppLogger.get_combined_report()
	_log_view.text = report
	_log_view.set_caret_line(maxi(0, _log_view.get_line_count() - 1))
	_log_view.center_viewport_to_caret()
	_status_label.text = "%d chars" % report.length()


func _on_copy() -> void:
	var report := AppLogger.get_combined_report()
	DisplayServer.clipboard_set(report)
	_status_label.text = "Copied %d chars to clipboard" % report.length()


func _on_save() -> void:
	var result: Dictionary = AppLogger.export_report()
	if bool(result.get("ok", false)):
		var saved_to := str(result.get("path", "")).split("\n")[0]
		_status_label.text = "Saved: %s" % saved_to.get_file()
		AppLogger.log_info("LOGS", "Exported log file to: %s" % str(result.get("path", "")))
		refresh()
		_status_label.text = "Saved: %s" % saved_to
	else:
		_status_label.text = "Save failed: %s" % str(result.get("error", "unknown"))


func _on_clear() -> void:
	AppLogger.clear_logs()
	refresh()
	_status_label.text = "Cleared"


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_modal()
