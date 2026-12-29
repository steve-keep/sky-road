extends RefCounted
class_name DesignTokens

# Centralized semantic tokens matching docs/design-system.md (DLS v3 — Sunset Glassmorphism).
# Keeps scenes free of scattered hardcoded hex strings and doubles as the hud_theme contract.

# 5% TV overscan safe-area inset at 1920x1080
const SAFE_MARGIN_X: int = 96
const SAFE_MARGIN_Y: int = 54

# 4px spacing scale
const SPACE_XS: int = 4
const SPACE_SM: int = 8
const SPACE_MD: int = 16
const SPACE_LG: int = 24
const SPACE_XL: int = 32
const SPACE_2XL: int = 48

# Corner radius tokens
const RADIUS_SM: int = 8
const RADIUS_MD: int = 16
const RADIUS_LG: int = 24
const RADIUS_PILL: int = 999

# Typography scale (1080p TV reference — no thin weights)
const TYPE_DISPLAY: int = 44
const TYPE_HEADING: int = 26
const TYPE_METRIC_LG: int = 28
const TYPE_BODY: int = 20
const TYPE_CAPTION: int = 15

# Surfaces & glass tokens
const GLASS_HERO := Color("#1A222BA8")
const GLASS_CARD := Color("#1A222BCC")
const GLASS_CARD_FOCUS := Color("#222E3AE6")
const GLASS_PILL := Color("#1F2833B3")
const GLASS_BORDER := Color("#FFFFFF2E")
const SCRIM_BACKDROP := Color("#0F141940")
const SCRIM_MODAL := Color("#0B0F14CC")

# Brand, accent & gradient tokens
const BRAND_CORAL := Color("#FF6B6B")
const BRAND_CORAL_LIGHT := Color("#FF7A7A")
const BRAND_CORAL_RING := Color("#FF8A8A")
const BRAND_AMBER := Color("#FFAD5B")
const BRAND_MINT := Color("#2EC4B6")
const BRAND_TEAL := Color("#1EB9B0")
const BRAND_PURPLE := Color("#7B61FF")

# Difficulty badge fills
const DIFF_EASY := Color("#2EC4B6")
const DIFF_MODERATE := Color("#F59E0B")
const DIFF_HARD := Color("#EF4444")
const DIFF_EPIC := Color("#7C3AED")

# Typography tokens
const TEXT_PRIMARY := Color("#F8FAFC")
const TEXT_MUTED := Color("#CBD5E1")
const TEXT_ON_LIGHT := Color("#0F172A")
const TEXT_ON_ACCENT := Color("#0F172A")

# Semantic status tokens
const STATUS_CONNECTED := Color("#3DDC97")
const STATUS_DEMO := Color("#56CFE1")
const STATUS_WARNING := Color("#FF9F1C")
const STATUS_ERROR := Color("#FF5D5D")

# Compatibility aliases used by shared modals/overlays/placeholder scenes
const SURFACE_CANVAS := Color("#0F1419")
const SURFACE_PILL := GLASS_PILL
const SURFACE_CARD := GLASS_CARD
const SURFACE_CARD_FOCUS := GLASS_CARD_FOCUS
const SURFACE_CARD_PRESSED := Color("#141C23E6")
const BORDER_SUBTLE := GLASS_BORDER
const ACCENT_FOCUS := BRAND_MINT
const ACCENT_CTA := BRAND_MINT
const ACCENT_CTA_FOCUS := Color("#4CE0D2")

# Shared shader resources
const SHADER_FROSTED_GLASS: String = "res://shaders/frosted_glass.gdshader"
const SHADER_ROUNDED_IMAGE: String = "res://shaders/rounded_image.gdshader"
const SHADER_GRADIENT_PILL: String = "res://shaders/gradient_pill.gdshader"

# Branded art asset paths
const ASSET_LOGO: String = "res://assets/branding/solride_logo.png"
const ASSET_AVATAR: String = "res://assets/branding/rider_avatar.png"


static func difficulty_color(difficulty: String) -> Color:
	match difficulty.to_upper():
		"EASY":
			return DIFF_EASY
		"MODERATE":
			return DIFF_MODERATE
		"HARD":
			return DIFF_HARD
		"EPIC":
			return DIFF_EPIC
		_:
			return BRAND_MINT


static func route_backdrop_path(route_id: String) -> String:
	match route_id:
		"coastal_intro":
			return "res://assets/backgrounds/coastal_intro_bg.jpg"
		"coll_de_soller":
			return "res://assets/routes/coll_de_soller.jpg"
		"cap_de_formentor":
			return "res://assets/routes/cap_de_formentor.jpg"
		"sa_calobra":
			return "res://assets/routes/sa_calobra.jpg"
		_:
			return "res://assets/backgrounds/coastal_intro_bg.jpg"


static func route_preview_path(route_id: String) -> String:
	match route_id:
		"coastal_intro":
			return "res://assets/routes/coastal_intro.jpg"
		"coll_de_soller":
			return "res://assets/routes/coll_de_soller.jpg"
		"cap_de_formentor":
			return "res://assets/routes/cap_de_formentor.jpg"
		"sa_calobra":
			return "res://assets/routes/sa_calobra.jpg"
		_:
			return "res://assets/routes/coastal_intro.jpg"


static func route_location_tag(route_id: String) -> String:
	match route_id:
		"coastal_intro":
			return "Scenic Coastline • Mallorca"
		"coll_de_soller":
			return "Olive-Grove Switchbacks • Mallorca"
		"cap_de_formentor":
			return "Coastal Cliff Lighthouse • Mallorca"
		"sa_calobra":
			return "Gorge Hairpin Ascent • Mallorca"
		_:
			return "Mallorca • Spain"


static func estimate_ride_minutes(route: Dictionary) -> int:
	var dist_km := float(route.get("distance_m", 0.0)) / 1000.0
	var elev_m := float(route.get("elevation_gain_m", 0.0))
	if dist_km <= 0.0:
		return 0
	return maxi(1, int(round(dist_km * 2.38 + elev_m * 0.01)))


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


static func make_empty_stylebox(pad_x: int = 0, pad_y: int = 0) -> StyleBoxEmpty:
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


static func attach_glass_shader(
	target: ColorRect,
	tint: Color,
	radii: Vector4,
	border_w: float = 1.0,
	border_col: Color = GLASS_BORDER,
	blur_lod: float = 2.4,
	spread_px: float = 3.5
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload(SHADER_FROSTED_GLASS)
	mat.set_shader_parameter("tint_color", tint)
	mat.set_shader_parameter("corner_radii", radii)
	mat.set_shader_parameter("border_width", border_w)
	mat.set_shader_parameter("border_color", border_col)
	mat.set_shader_parameter("border_color_end", border_col)
	mat.set_shader_parameter("use_gradient_border", false)
	mat.set_shader_parameter("blur_lod", blur_lod)
	mat.set_shader_parameter("blur_spread_px", spread_px)
	target.color = Color.WHITE
	target.material = mat
	target.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target.resized.connect(func() -> void:
		mat.set_shader_parameter("panel_size", target.size)
	)
	mat.set_shader_parameter("panel_size", target.size)
	return mat


static func apply_primary_button_style(btn: Button) -> void:
	btn.add_theme_stylebox_override(
		"normal",
		make_stylebox(BRAND_MINT, Color.TRANSPARENT, 0, RADIUS_PILL, SPACE_XL, SPACE_MD)
	)
	btn.add_theme_stylebox_override(
		"hover",
		make_stylebox(ACCENT_CTA_FOCUS, Color.WHITE, 3, RADIUS_PILL, SPACE_XL, SPACE_MD, 2)
	)
	btn.add_theme_stylebox_override(
		"focus",
		make_stylebox(ACCENT_CTA_FOCUS, Color.WHITE, 3, RADIUS_PILL, SPACE_XL, SPACE_MD, 2)
	)
	btn.add_theme_stylebox_override(
		"pressed",
		make_stylebox(BRAND_TEAL, BRAND_CORAL_LIGHT, 3, RADIUS_PILL, SPACE_XL, SPACE_MD)
	)
	btn.add_theme_color_override("font_color", TEXT_ON_LIGHT)
	btn.add_theme_color_override("font_focus_color", TEXT_ON_LIGHT)
	btn.add_theme_color_override("font_hover_color", TEXT_ON_LIGHT)
	btn.add_theme_color_override("font_pressed_color", TEXT_ON_LIGHT)
	btn.add_theme_font_size_override("font_size", TYPE_BODY)
	btn.custom_minimum_size = Vector2(240, 64)


static func apply_secondary_button_style(btn: Button, min_h: int = 56) -> void:
	btn.add_theme_stylebox_override(
		"normal",
		make_stylebox(GLASS_PILL, GLASS_BORDER, 1, RADIUS_PILL, SPACE_LG, SPACE_SM)
	)
	btn.add_theme_stylebox_override(
		"hover",
		make_stylebox(GLASS_CARD_FOCUS, BRAND_MINT, 3, RADIUS_PILL, SPACE_LG, SPACE_SM, 2)
	)
	btn.add_theme_stylebox_override(
		"focus",
		make_stylebox(GLASS_CARD_FOCUS, BRAND_MINT, 3, RADIUS_PILL, SPACE_LG, SPACE_SM, 2)
	)
	btn.add_theme_stylebox_override(
		"pressed",
		make_stylebox(SURFACE_CARD_PRESSED, BRAND_MINT, 3, RADIUS_PILL, SPACE_LG, SPACE_SM)
	)
	btn.add_theme_color_override("font_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_focus_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_pressed_color", TEXT_PRIMARY)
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
