extends Control
class_name AppShell

# Enforces Google TV 5% overscan safe-area margins (96px L/R, 54px T/B at 1920x1080)
# over a full-bleed crossfading Mallorca scenic backdrop with soft contrast scrim (DLS v3 / US-M08).

var safe_area: MarginContainer
var content_root: VBoxContainer

var _bg_current: TextureRect
var _bg_incoming: TextureRect
var _active_path: String = ""
var _bg_tween: Tween = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = preload("res://themes/solride_tv_10ft.tres")

	var fallback := ColorRect.new()
	fallback.color = DesignTokens.SURFACE_CANVAS
	fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fallback)

	_bg_current = _make_backdrop_rect()
	add_child(_bg_current)

	_bg_incoming = _make_backdrop_rect()
	_bg_incoming.modulate.a = 0.0
	add_child(_bg_incoming)

	var scrim := ColorRect.new()
	scrim.name = "BackdropScrim"
	scrim.color = DesignTokens.SCRIM_BACKDROP
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)

	# Default scenic backdrop so even non-route screens feel warm and coastal.
	var default_bg := DesignTokens.route_backdrop_path("coastal_intro")
	if ResourceLoader.exists(default_bg):
		_bg_current.texture = load(default_bg) as Texture2D
		_active_path = default_bg

	safe_area = MarginContainer.new()
	safe_area.name = "SafeArea"
	safe_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe_area.add_theme_constant_override("margin_left", DesignTokens.SAFE_MARGIN_X)
	safe_area.add_theme_constant_override("margin_right", DesignTokens.SAFE_MARGIN_X)
	safe_area.add_theme_constant_override("margin_top", DesignTokens.SAFE_MARGIN_Y)
	safe_area.add_theme_constant_override("margin_bottom", DesignTokens.SAFE_MARGIN_Y)
	add_child(safe_area)

	content_root = VBoxContainer.new()
	content_root.name = "ContentRoot"
	content_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_root.add_theme_constant_override("separation", DesignTokens.SPACE_LG)
	safe_area.add_child(content_root)


func _make_backdrop_rect() -> TextureRect:
	var rect := TextureRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func set_backdrop_path(path: String, duration_s: float = 0.26) -> void:
	if _bg_current == null or path.is_empty() or path == _active_path:
		return
	if not ResourceLoader.exists(path):
		return
	var tex := load(path) as Texture2D
	if tex == null:
		return
	_active_path = path

	if _bg_tween != null and _bg_tween.is_valid():
		_bg_tween.kill()
		if _bg_incoming.texture != null and _bg_incoming.modulate.a > 0.5:
			_bg_current.texture = _bg_incoming.texture
		_bg_incoming.modulate.a = 0.0

	if duration_s <= 0.0 or _bg_current.texture == null:
		_bg_current.texture = tex
		_bg_incoming.modulate.a = 0.0
		return

	_bg_incoming.texture = tex
	_bg_incoming.modulate.a = 0.0
	_bg_tween = create_tween()
	_bg_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_bg_tween.tween_property(_bg_incoming, "modulate:a", 1.0, minf(duration_s, 0.30))
	_bg_tween.finished.connect(func() -> void:
		_bg_current.texture = tex
		_bg_incoming.modulate.a = 0.0
	)
