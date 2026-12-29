extends RefCounted
class_name DesignTokens

# Centralized semantic tokens matching docs/design-system.md (DLS v2).
# Keeps scenes free of scattered hardcoded hex strings and doubles as the hud_theme contract.

const SAFE_MARGIN_X: int = 96
const SAFE_MARGIN_Y: int = 54

const SPACE_XS: int = 4
const SPACE_SM: int = 8
const SPACE_MD: int = 16
const SPACE_LG: int = 24
const SPACE_XL: int = 32
const SPACE_2XL: int = 48

const RADIUS_SM: int = 8
const RADIUS_MD: int = 16
const RADIUS_PILL: int = 999

const TYPE_DISPLAY: int = 56
const TYPE_HEADING: int = 36
const TYPE_METRIC_LG: int = 44
const TYPE_BODY: int = 24
const TYPE_CAPTION: int = 18

const SURFACE_CANVAS := Color("#0F1419")
const SURFACE_PILL := Color("#161E26E6")
const SURFACE_CARD := Color("#1E2933")
const SURFACE_CARD_FOCUS := Color("#273542")
const SURFACE_CARD_PRESSED := Color("#141C23")
const SCRIM_MODAL := Color("#0B0F14CC")
const BORDER_SUBTLE := Color("#2E3E4E")

const TEXT_PRIMARY := Color("#F4F7FA")
const TEXT_MUTED := Color("#A8B6C4")
const TEXT_ON_ACCENT := Color("#0B1418")

const ACCENT_FOCUS := Color("#FFD166")
const ACCENT_CTA := Color("#2EC4B6")
const ACCENT_CTA_FOCUS := Color("#4CE0D2")

const STATUS_CONNECTED := Color("#3DDC97")
const STATUS_DEMO := Color("#56CFE1")
const STATUS_WARNING := Color("#FF9F1C")
const STATUS_ERROR := Color("#FF5D5D")


static func make_stylebox(
	bg: Color,
	border: Color,
	border_width: int,
	radius: int,
	pad_x: int = SPACE_MD,
	pad_y: int = SPACE_MD,
	expand_px: int = 0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	if expand_px > 0:
		sb.expand_margin_left = expand_px
		sb.expand_margin_right = expand_px
		sb.expand_margin_top = expand_px
		sb.expand_margin_bottom = expand_px
	return sb


static func apply_primary_button_style(btn: Button) -> void:
	btn.add_theme_stylebox_override(
		"normal",
		make_stylebox(ACCENT_CTA, ACCENT_CTA, 0, RADIUS_PILL, SPACE_XL, SPACE_MD)
	)
	btn.add_theme_stylebox_override(
		"hover",
		make_stylebox(ACCENT_CTA_FOCUS, ACCENT_FOCUS, 3, RADIUS_PILL, SPACE_XL, SPACE_MD, 2)
	)
	btn.add_theme_stylebox_override(
		"focus",
		make_stylebox(ACCENT_CTA_FOCUS, ACCENT_FOCUS, 3, RADIUS_PILL, SPACE_XL, SPACE_MD, 2)
	)
	btn.add_theme_stylebox_override(
		"pressed",
		make_stylebox(SURFACE_CARD_PRESSED, ACCENT_FOCUS, 3, RADIUS_PILL, SPACE_XL, SPACE_MD)
	)
	btn.add_theme_color_override("font_color", TEXT_ON_ACCENT)
	btn.add_theme_color_override("font_focus_color", TEXT_ON_ACCENT)
	btn.add_theme_color_override("font_hover_color", TEXT_ON_ACCENT)
	btn.add_theme_color_override("font_pressed_color", TEXT_PRIMARY)
	btn.add_theme_font_size_override("font_size", TYPE_BODY)
	btn.custom_minimum_size = Vector2(260, 72)


static func apply_secondary_button_style(btn: Button, min_h: int = 60) -> void:
	btn.add_theme_stylebox_override(
		"normal",
		make_stylebox(SURFACE_CARD, BORDER_SUBTLE, 1, RADIUS_PILL, SPACE_LG, SPACE_SM)
	)
	btn.add_theme_stylebox_override(
		"hover",
		make_stylebox(SURFACE_CARD_FOCUS, ACCENT_FOCUS, 3, RADIUS_PILL, SPACE_LG, SPACE_SM, 2)
	)
	btn.add_theme_stylebox_override(
		"focus",
		make_stylebox(SURFACE_CARD_FOCUS, ACCENT_FOCUS, 3, RADIUS_PILL, SPACE_LG, SPACE_SM, 2)
	)
	btn.add_theme_stylebox_override(
		"pressed",
		make_stylebox(SURFACE_CARD_PRESSED, ACCENT_FOCUS, 3, RADIUS_PILL, SPACE_LG, SPACE_SM)
	)
	btn.add_theme_color_override("font_color", TEXT_PRIMARY)
	btn.add_theme_font_size_override("font_size", TYPE_BODY)
	btn.custom_minimum_size = Vector2(0, min_h)


static func apply_tabular_numerals(label: Label) -> void:
	var settings := label.label_settings
	if settings == null:
		settings = LabelSettings.new()
		settings.font_size = label.get_theme_font_size("font_size")
		settings.font_color = label.get_theme_color("font_color")
	var base_font: Font = settings.font
	if base_font == null:
		base_font = ThemeDB.fallback_font
	if base_font is FontFile:
		var variation := FontVariation.new()
		variation.base_font = base_font
		variation.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
		settings.font = variation
	label.label_settings = settings


static func attach_focus_motion(control: Control, focus_scale: float = 1.04) -> void:
	control.resized.connect(func() -> void:
		control.pivot_offset = control.size * 0.5
	)
	control.pivot_offset = control.size * 0.5
	control.focus_entered.connect(func() -> void:
		var tween := control.create_tween()
		tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.tween_property(control, "scale", Vector2.ONE * focus_scale, 0.12)
	)
	control.focus_exited.connect(func() -> void:
		var tween := control.create_tween()
		tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.tween_property(control, "scale", Vector2.ONE, 0.12)
	)
	if control is BaseButton:
		var btn := control as BaseButton
		btn.button_down.connect(func() -> void:
			var tween := control.create_tween()
			tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
			tween.tween_property(control, "scale", Vector2.ONE * 0.98, 0.06)
		)
		btn.button_up.connect(func() -> void:
			var target := focus_scale if control.has_focus() else 1.0
			var tween := control.create_tween()
			tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
			tween.tween_property(control, "scale", Vector2.ONE * target, 0.06)
		)
