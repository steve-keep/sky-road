extends Control

# Minimal Sprint 2 placeholder ride scene showing selected route name, DEMO or trainer badge,
# and clean return to Home Hub. 3D terrain, physics, and live HUD arrive in Sprint 3.

var _route_title: Label
var _badge_label: Label
var _stats_label: Label
var _back_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = preload("res://themes/solride_tv_10ft.tres")

	var shell := preload("res://scenes/ui/app_shell.gd").new()
	add_child(shell)

	var center := VBoxContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", DesignTokens.SPACE_LG)
	shell.content_root.add_child(center)

	var badge_panel := PanelContainer.new()
	badge_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var is_demo := bool(ProjectSettings.get_meta("solride_active_is_demo", true))
	var trainer_label := str(ProjectSettings.get_meta("solride_active_trainer_label", "DEMO"))
	badge_panel.add_theme_stylebox_override(
		"panel",
		DesignTokens.make_stylebox(
			DesignTokens.STATUS_DEMO if is_demo else DesignTokens.STATUS_CONNECTED,
			Color.TRANSPARENT,
			0,
			DesignTokens.RADIUS_SM,
			DesignTokens.SPACE_MD,
			DesignTokens.SPACE_XS
		)
	)
	center.add_child(badge_panel)

	_badge_label = Label.new()
	_badge_label.text = "DEMO" if is_demo else trainer_label
	_badge_label.add_theme_font_size_override("font_size", DesignTokens.TYPE_CAPTION)
	_badge_label.add_theme_color_override("font_color", DesignTokens.TEXT_ON_ACCENT)
	badge_panel.add_child(_badge_label)

	var active_route: Dictionary = ProjectSettings.get_meta("solride_active_route", {})
	_route_title = Label.new()
	_route_title.text = str(active_route.get("name", "Mallorca Ride"))
	_route_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_route_title.add_theme_font_size_override("font_size", DesignTokens.TYPE_DISPLAY)
	_route_title.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	center.add_child(_route_title)

	var km := float(active_route.get("distance_m", 0.0)) / 1000.0
	var elev := int(round(float(active_route.get("elevation_gain_m", 0.0))))
	_stats_label = Label.new()
	_stats_label.text = "%.1f km  ·  %d m climb  ·  Sprint 3 will mount 3D terrain here" % [km, elev]
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_label.add_theme_font_size_override("font_size", DesignTokens.TYPE_BODY)
	_stats_label.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	DesignTokens.apply_tabular_numerals(_stats_label)
	center.add_child(_stats_label)

	_back_btn = Button.new()
	_back_btn.text = "Back to Home Hub"
	_back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	DesignTokens.apply_primary_button_style(_back_btn)
	DesignTokens.attach_focus_motion(_back_btn, 1.04)
	_back_btn.pressed.connect(_return_home)
	center.add_child(_back_btn)
	_back_btn.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_return_home()


func _return_home() -> void:
	get_tree().change_scene_to_file("res://scenes/home_hub.tscn")
