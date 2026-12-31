extends Node3D

# Stylized Mediterranean Mallorca Ride Sector orchestrator (Sprint 3 + Visual Polish Epics 1–4).
# Connects shared look-dev preset, triplanar coastal terrain, animated ocean, modular road-edge
# kit, GPU-instanced foliage scatter, hero landmarks, stylized cyclist rig, glassmorphic HUD,
# and a real staged loading screen that holds frame 0 until assets & shaders are ready.

const ROAD_WIDTH_M: float = 7.0
const ROAD_HALF_W: float = ROAD_WIDTH_M * 0.5
const DEFAULT_SPEED_KMH: float = 28.0
const MIN_SPEED_KMH: float = 10.0
const MAX_SPEED_KMH: float = 60.0
const SPEED_STEP_KMH: float = 4.0
const BASE_FOV_DEG: float = 62.0
const MAX_FOV_DEG: float = 69.0

const ENV_PRESET_PATH: String = "res://lookdev/mediterranean_coast_env.tres"
const TERRAIN_SHADER_PATH: String = "res://shaders/coastal_terrain.gdshader"
const OCEAN_SHADER_PATH: String = "res://shaders/mediterranean_ocean.gdshader"
const ROAD_SHADER_PATH: String = "res://shaders/stylized_road.gdshader"

var _core: Object = null
var _route: Dictionary = {}
var _route_id: String = "coastal_intro"
var _is_demo: bool = true
var _trainer_label: String = "DEMO"
var _is_real_sector: bool = false

var _waypoints: Array[Dictionary] = []
var _wp_pos_arr: PackedVector3Array = PackedVector3Array()
var _wp_dist_arr: PackedFloat32Array = PackedFloat32Array()
var _wp_grade_arr: PackedFloat32Array = PackedFloat32Array()
var _last_seg_hint: int = 0
var _total_length_m: float = 0.0
var _terrain_grid: Dictionary = {}
var _terrain_mask_img: Image = null
var _terrain_mask_tex: ImageTexture = null
var _terrain_bounds: Dictionary = {}
var _sector_world: Dictionary = {}
var _plugin_resolver: MallorcaPluginResolver = null

var _terrain_shader: Shader = null
var _road_shader: Shader = null
var _ocean_shader: Shader = null
var _shoulder_mat: StandardMaterial3D = null

var _distance_m: float = 0.0
var _speed_kmh: float = DEFAULT_SPEED_KMH
var _finished: bool = false
var _scene_ready: bool = false

var _cyclist: StylizedCyclist
var _ocean_mesh: MeshInstance3D
var _ocean_mat: ShaderMaterial
var _camera: Camera3D
var _hud: RideHud
var _cam_initialized: bool = false
var _cam_smooth_pos: Vector3 = Vector3.ZERO
var _cam_smooth_look: Vector3 = Vector3.ZERO
var _cam_pitch_smooth: float = 0.0
var _cam_lat_smooth: float = 0.0

var _loading_layer: CanvasLayer
var _loading_root: Control
var _loading_bar: ProgressBar
var _loading_status: Label


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#13202E"))
	_route = ProjectSettings.get_meta("solride_active_route", {})
	_route_id = str(_route.get("id", "coastal_intro"))
	_is_demo = bool(ProjectSettings.get_meta("solride_active_is_demo", true))
	_trainer_label = str(ProjectSettings.get_meta("solride_active_trainer_label", "DEMO"))

	# Draw loading screen immediately on frame 0 so the user never sees a blank grey flash.
	_show_loading_screen()
	_call_deferred_load()


func _call_deferred_load() -> void:
	call_deferred("_run_staged_load")


func _run_staged_load() -> void:
	var t_start: int = Time.get_ticks_usec()
	await get_tree().process_frame
	_set_loading_progress(12.0, "Loading route spline & terrain...")

	var t0: int = Time.get_ticks_usec()
	_preload_shared_assets()
	if ClassDB.class_exists(&"SolRideCore"):
		_core = ClassDB.instantiate(&"SolRideCore")
		if _core is Node:
			add_child(_core as Node)
	else:
		_safe_log("WARN", "RIDE", "SolRideCore class not registered; using GDScript mirror")

	_load_sector_data()
	_rebuild_waypoint_cache()
	var t_spline_ms: float = float(Time.get_ticks_usec() - t0) * 0.001
	_safe_log("INFO", "RIDE", "Sector loaded: real=" + str(_is_real_sector) + " waypoints=" + str(_waypoints.size()) + " len_m=" + ("%.1f" % _total_length_m))
	_safe_log("INFO", "PERF", "spline_and_cache=" + ("%.1f" % t_spline_ms) + "ms")
	await get_tree().process_frame

	_set_loading_progress(28.0, "Preparing Mediterranean sky & sea...")
	t0 = Time.get_ticks_usec()
	_setup_environment()
	_build_ocean_plane()
	_safe_log("INFO", "PERF", "env_and_ocean=" + ("%.1f" % (float(Time.get_ticks_usec() - t0) * 0.001)) + "ms")
	await get_tree().process_frame

	_set_loading_progress(48.0, "Sculpting limestone cliffs & coastline...")
	t0 = Time.get_ticks_usec()
	_build_terrain_mesh()
	_safe_log("INFO", "PERF", "terrain_mesh=" + ("%.1f" % (float(Time.get_ticks_usec() - t0) * 0.001)) + "ms")
	await get_tree().process_frame

	_set_loading_progress(66.0, "Laying asphalt & dry-stone walls...")
	t0 = Time.get_ticks_usec()
	_build_road_ribbon()
	var t_road_ms: float = float(Time.get_ticks_usec() - t0) * 0.001
	t0 = Time.get_ticks_usec()
	_build_road_edge_kit()
	var t_edge_ms: float = float(Time.get_ticks_usec() - t0) * 0.001
	_safe_log("INFO", "PERF", "road_ribbon=" + ("%.1f" % t_road_ms) + "ms road_edge_kit=" + ("%.1f" % t_edge_ms) + "ms")
	await get_tree().process_frame

	_set_loading_progress(82.0, "Planting olive groves & landmarks...")
	t0 = Time.get_ticks_usec()
	_build_foliage_scatter()
	var t_foliage_ms: float = float(Time.get_ticks_usec() - t0) * 0.001
	t0 = Time.get_ticks_usec()
	_build_hero_landmarks()
	var t_landmarks_ms: float = float(Time.get_ticks_usec() - t0) * 0.001
	t0 = Time.get_ticks_usec()
	var world_stats: Dictionary = _build_sector_world_features()
	var t_world_ms: float = float(Time.get_ticks_usec() - t0) * 0.001
	_safe_log(
		"INFO",
		"PERF",
		"foliage_scatter=" + ("%.1f" % t_foliage_ms)
		+ "ms hero_landmarks=" + ("%.1f" % t_landmarks_ms)
		+ "ms sector_world=" + ("%.1f" % t_world_ms)
		+ "ms bld=" + str(world_stats.get("buildings", 0))
		+ " bar=" + str(world_stats.get("barriers", 0))
	)
	await get_tree().process_frame

	_set_loading_progress(94.0, "Warming up cyclist & HUD...")
	t0 = Time.get_ticks_usec()
	_build_cyclist()
	_build_chase_camera()
	_build_hud()
	_update_rider_and_camera(0.0, true)
	_safe_log("INFO", "PERF", "cyclist_cam_hud=" + ("%.1f" % (float(Time.get_ticks_usec() - t0) * 0.001)) + "ms")

	# Allow 2 frames for Vulkan Forward Mobile shader compilation behind the loading overlay.
	t0 = Time.get_ticks_usec()
	await get_tree().process_frame
	await get_tree().process_frame
	_safe_log("INFO", "PERF", "shader_warmup_2f=" + ("%.1f" % (float(Time.get_ticks_usec() - t0) * 0.001)) + "ms")

	_set_loading_progress(100.0, "Ready to ride!")
	RenderingServer.set_default_clear_color(Color("#1E65C4"))
	_scene_ready = true
	_fade_out_loading_screen()
	_safe_log("INFO", "PERF", "total_ready=" + ("%.1f" % (float(Time.get_ticks_usec() - t_start) * 0.001)) + "ms")
	_safe_log("INFO", "RIDE", "RideSector stylized coastal scene ready")


func _preload_shared_assets() -> void:
	var active_plugin: String = str(ProjectSettings.get_meta("solride_active_plugin", "mallorca_base"))
	_plugin_resolver = MallorcaPluginResolver.new(active_plugin)
	_terrain_shader = _plugin_resolver.resolve_shader("terrain", "coastal_terrain.gdshader", TERRAIN_SHADER_PATH)
	if _terrain_shader == null:
		_terrain_shader = preload(TERRAIN_SHADER_PATH)
	_road_shader = _plugin_resolver.resolve_shader("terrain", "stylized_road.gdshader", ROAD_SHADER_PATH)
	if _road_shader == null:
		_road_shader = preload(ROAD_SHADER_PATH)
	_ocean_shader = _plugin_resolver.resolve_shader("atmosphere", "mediterranean_ocean.gdshader", OCEAN_SHADER_PATH)
	if _ocean_shader == null:
		_ocean_shader = preload(OCEAN_SHADER_PATH)
	_shoulder_mat = StandardMaterial3D.new()
	_shoulder_mat.vertex_color_use_as_albedo = true
	_shoulder_mat.vertex_color_is_srgb = true
	_shoulder_mat.roughness = 0.94
	_shoulder_mat.cull_mode = BaseMaterial3D.CULL_BACK


func _rebuild_waypoint_cache() -> void:
	var n: int = _waypoints.size()
	_wp_pos_arr.resize(n)
	_wp_dist_arr.resize(n)
	_wp_grade_arr.resize(n)
	_last_seg_hint = 0
	for i in range(n):
		var wp: Dictionary = _waypoints[i]
		_wp_pos_arr[i] = Vector3(float(wp.get("x", 0.0)), float(wp.get("y", 0.0)), float(wp.get("z", 0.0)))
		_wp_dist_arr[i] = float(wp.get("distance_m", 0.0))
		_wp_grade_arr[i] = float(wp.get("grade_pct", 0.0))


func _show_loading_screen() -> void:
	_loading_layer = CanvasLayer.new()
	_loading_layer.layer = 20
	add_child(_loading_layer)

	_loading_root = Control.new()
	_loading_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_loading_root.theme = preload("res://themes/solride_tv_10ft.tres")
	_loading_layer.add_child(_loading_root)

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#0F1A26")
	_loading_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_root.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(560, 0)
	card.add_theme_stylebox_override(
		"panel",
		DesignTokens.make_stylebox(Color("#13202EE8"), Color("#FFFFFF38"), 1, DesignTokens.RADIUS_LG, 40, 34)
	)
	center.add_child(card)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 16)
	card.add_child(col)

	var badge := Label.new()
	badge.text = "DEMO MODE" if _is_demo else _trainer_label
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 14)
	badge.add_theme_color_override("font_color", DesignTokens.BRAND_MINT if not _is_demo else DesignTokens.STATUS_DEMO)
	col.add_child(badge)

	var title := Label.new()
	title.text = str(_route.get("name", "Coastal Intro Loop"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	col.add_child(title)

	_loading_bar = ProgressBar.new()
	_loading_bar.custom_minimum_size = Vector2(460, 14)
	_loading_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_loading_bar.show_percentage = false
	_loading_bar.min_value = 0.0
	_loading_bar.max_value = 100.0
	_loading_bar.value = 4.0
	_loading_bar.add_theme_stylebox_override(
		"background",
		DesignTokens.make_stylebox(Color("#1F2F40"), Color("#FFFFFF22"), 0, DesignTokens.RADIUS_PILL, 0, 0)
	)
	_loading_bar.add_theme_stylebox_override(
		"fill",
		DesignTokens.make_stylebox(DesignTokens.BRAND_MINT, DesignTokens.BRAND_MINT, 0, DesignTokens.RADIUS_PILL, 0, 0)
	)
	col.add_child(_loading_bar)

	_loading_status = Label.new()
	_loading_status.text = "Preparing ride..."
	_loading_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_status.add_theme_font_size_override("font_size", 15)
	_loading_status.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	col.add_child(_loading_status)


func _set_loading_progress(pct: float, msg: String) -> void:
	if _loading_bar != null:
		_loading_bar.value = pct
	if _loading_status != null:
		_loading_status.text = msg


func _fade_out_loading_screen() -> void:
	if _loading_root == null:
		return
	var tween := create_tween()
	tween.tween_property(_loading_root, "modulate:a", 0.0, 0.32)
	tween.finished.connect(func() -> void:
		if _loading_layer != null:
			_loading_layer.queue_free()
			_loading_layer = null
			_loading_root = null
	)


func _load_sector_data() -> void:
	var spline_path: String = "res://routes/%s/road_spline.json" % _route_id
	if FileAccess.file_exists(spline_path):
		var file := FileAccess.open(spline_path, FileAccess.READ)
		if file != null:
			var json_text: String = file.get_as_text()
			var parsed: Variant = JSON.parse_string(json_text)
			if parsed is Array and (parsed as Array).size() >= 2:
				var core_ok: bool = false
				if _core != null and _core.has_method("load_road_spline"):
					core_ok = bool(_core.call("load_road_spline", json_text))
				if core_ok or _core == null:
					_waypoints.clear()
					for item in parsed:
						if item is Dictionary:
							_waypoints.append(item)
					_total_length_m = float(_waypoints[_waypoints.size() - 1].get("distance_m", 0.0))
					_is_real_sector = true

	if _waypoints.size() < 2:
		_load_fallback_profile()

	var terrain_path: String = "res://routes/%s/terrain_height.bin" % _route_id
	if FileAccess.file_exists(terrain_path):
		_terrain_grid = _parse_srht_binary(terrain_path)
		if not _terrain_grid.is_empty():
			var w: int = int(_terrain_grid["width"])
			var h: int = int(_terrain_grid["height"])
			var cell: float = float(_terrain_grid["cell_size"])
			_terrain_bounds = {
				"origin_x": float(_terrain_grid["origin_x"]),
				"origin_z": float(_terrain_grid["origin_z"]),
				"span_x": maxf(float(w - 1) * cell, 1.0),
				"span_z": maxf(float(h - 1) * cell, 1.0),
				"width": w,
				"height": h,
			}

	var mask_path: String = "res://routes/%s/terrain_mask.png" % _route_id
	if FileAccess.file_exists(mask_path):
		var png_bytes: PackedByteArray = FileAccess.get_file_as_bytes(mask_path)
		if png_bytes.size() > 8:
			var img := Image.new()
			if img.load_png_from_buffer(png_bytes) == OK:
				_terrain_mask_img = img
				_terrain_mask_tex = ImageTexture.create_from_image(img)

	var world_path: String = "res://routes/%s/sector_world.json" % _route_id
	if FileAccess.file_exists(world_path):
		var wf := FileAccess.open(world_path, FileAccess.READ)
		if wf != null:
			var wp: Variant = JSON.parse_string(wf.get_as_text())
			if wp is Dictionary:
				_sector_world = wp as Dictionary


func _load_fallback_profile() -> void:
	_is_real_sector = false
	if _core != null and _core.has_method("load_route_fallback_spline"):
		_core.call("load_route_fallback_spline", _route_id)
		var len_m: float = float(_core.call("get_spline_length_m"))
		if len_m > 10.0:
			_total_length_m = len_m
			_waypoints.clear()
			var d: float = 0.0
			while d < len_m:
				_append_core_sample(d)
				d += 20.0
			_append_core_sample(len_m)
			return

	var profile: Array = _route.get("elevation_profile", [])
	_waypoints.clear()
	if profile.size() >= 2:
		var x: float = 0.0
		var z: float = 0.0
		for i in range(profile.size()):
			var pt: Dictionary = profile[i]
			var dist: float = float(pt.get("dist_m", float(i) * 50.0))
			if i > 0:
				var prev: Dictionary = profile[i - 1]
				var ds: float = maxf(dist - float(prev.get("dist_m", 0.0)), 1.0)
				var heading: float = sin(dist * 0.0014) * 0.45
				x += sin(heading) * ds
				z -= cos(heading) * ds
			_waypoints.append({
				"distance_m": dist,
				"x": x,
				"y": maxf(float(pt.get("elevation_m", 10.0)), 4.5),
				"z": z,
				"grade_pct": float(pt.get("grade_pct", 0.0)),
			})
		_total_length_m = float(_waypoints[_waypoints.size() - 1]["distance_m"])
	else:
		for i in range(36):
			var dist: float = float(i) * 20.0
			_waypoints.append({
				"distance_m": dist,
				"x": sin(dist * 0.008) * 18.0,
				"y": 9.5 + sin(dist * 0.011) * 4.0,
				"z": -dist,
				"grade_pct": cos(dist * 0.011) * 4.4,
			})
		_total_length_m = 700.0


func _append_core_sample(dist_m: float) -> void:
	var s: Dictionary = _core.call("sample_road_spline", dist_m)
	_waypoints.append({
		"distance_m": float(s.get("distance_m", dist_m)),
		"x": float(s.get("x", 0.0)),
		"y": maxf(float(s.get("y", 6.0)), 4.5),
		"z": float(s.get("z", -dist_m)),
		"grade_pct": float(s.get("grade_pct", 0.0)),
	})


func _parse_srht_binary(path: String) -> Dictionary:
	var raw: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if raw.size() < 28 or raw.slice(0, 4).get_string_from_ascii() != "SRHT":
		return {}
	var buf := StreamPeerBuffer.new()
	buf.data_array = raw
	buf.big_endian = false
	buf.seek(4)
	if buf.get_u32() != 1:
		return {}
	var width: int = buf.get_u32()
	var height: int = buf.get_u32()
	var cell_size: float = buf.get_float()
	var origin_x: float = buf.get_float()
	var origin_z: float = buf.get_float()
	var count: int = width * height
	if raw.size() < 28 + count * 4:
		return {}
	var heights := PackedFloat32Array()
	heights.resize(count)
	for i in range(count):
		heights[i] = buf.get_float()
	return {"width": width, "height": height, "cell_size": cell_size, "origin_x": origin_x, "origin_z": origin_z, "heights": heights}


func _setup_environment() -> void:
	var env: Environment = preload(ENV_PRESET_PATH)
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Calibrated warm coastal key light casting cool sky-tinted soft shadows without clipping limestone.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30.0, 52.0, 0.0)
	sun.light_color = Color("#FFEBD0")
	sun.light_energy = 0.92
	sun.light_indirect_energy = 0.50
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.0
	sun.shadow_blur = 1.85
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 125.0
	sun.directional_shadow_fade_start = 0.80
	sun.directional_shadow_blend_splits = true
	add_child(sun)

	_safe_log(
		"INFO",
		"LOOKDEV",
		"Env: tonemap=" + str(env.tonemap_mode)
		+ " exp=" + ("%.2f" % env.tonemap_exposure)
		+ " glow=" + str(env.glow_enabled)
		+ " bloom=" + ("%.2f" % env.glow_bloom)
		+ " hdr_thr=" + ("%.2f" % env.glow_hdr_threshold)
		+ " fog_mode=" + str(env.fog_mode)
		+ " fog_begin=" + ("%.0f" % env.fog_depth_begin)
		+ " fog_end=" + ("%.0f" % env.fog_depth_end)
		+ " vol_fog=" + str(env.volumetric_fog_enabled)
		+ " sun_e=" + ("%.2f" % sun.light_energy)
	)


func _build_ocean_plane() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2400.0, 2400.0)
	plane.subdivide_width = 48
	plane.subdivide_depth = 48
	_ocean_mat = ShaderMaterial.new()
	_ocean_mat.shader = _ocean_shader if _ocean_shader != null else preload(OCEAN_SHADER_PATH)
	_ocean_mesh = MeshInstance3D.new()
	_ocean_mesh.name = "MediterraneanOcean"
	_ocean_mesh.mesh = plane
	_ocean_mesh.material_override = _ocean_mat
	_ocean_mesh.position = Vector3(520.0, 0.0, -350.0)
	_ocean_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ocean_mesh)


func _build_terrain_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quads: int = 0

	if not _terrain_grid.is_empty():
		var w: int = int(_terrain_grid["width"])
		var h: int = int(_terrain_grid["height"])
		var cell: float = float(_terrain_grid["cell_size"])
		var ox: float = float(_terrain_grid["origin_x"])
		var oz: float = float(_terrain_grid["origin_z"])
		var heights: PackedFloat32Array = _terrain_grid["heights"]
		for r in range(h - 1):
			for c in range(w - 1):
				var p00 := Vector3(ox + float(c) * cell, heights[r * w + c], oz + float(r) * cell)
				var p10 := Vector3(ox + float(c + 1) * cell, heights[r * w + c + 1], oz + float(r) * cell)
				var p01 := Vector3(ox + float(c) * cell, heights[(r + 1) * w + c], oz + float(r + 1) * cell)
				var p11 := Vector3(ox + float(c + 1) * cell, heights[(r + 1) * w + c + 1], oz + float(r + 1) * cell)
				_emit_terrain_quad(st, p01, p11, p00, p10, 0.0, 0.0)
				quads += 1
	else:
		# Inner terrain vertices sit strictly below the road deck and shoulder apron (y = -0.45 m)
		# out to ±4.4 m so zero terrain ever pokes through or z-fights along curves.
		var left_offsets: Array[float] = [-(ROAD_HALF_W - 1.3), -(ROAD_HALF_W + 0.9), -6.2, -9.2, -13.5, -19.5, -28.0, -42.0, -64.0, -90.0]
		var right_offsets: Array[float] = [ROAD_HALF_W - 1.3, ROAD_HALF_W + 0.9, 6.2, 9.5, 14.8, 23.0, 34.5, 50.0, 72.0]
		for i in range(_waypoints.size() - 1):
			var a: Vector3 = _wp_pos(_waypoints[i])
			var b: Vector3 = _wp_pos(_waypoints[i + 1])
			var fwd: Vector3 = b - a
			fwd.y = 0.0
			if fwd.length_squared() < 1e-6:
				continue
			fwd = fwd.normalized()
			var right: Vector3 = fwd.cross(Vector3.UP).normalized()
			var da: float = float(_waypoints[i].get("distance_m", 0.0))
			var db: float = float(_waypoints[i + 1].get("distance_m", 0.0))

			for s_idx in range(left_offsets.size() - 1):
				var lo0: float = left_offsets[s_idx]
				var lo1: float = left_offsets[s_idx + 1]
				var m_outer: float = 0.85 if s_idx == 1 else (1.0 if s_idx == 0 else 0.0)
				var m_inner: float = 0.0 if s_idx >= 2 else (0.28 if s_idx == 1 else 1.0)
				_emit_terrain_quad(
					st,
					a + right * lo1 + Vector3(0.0, _coastal_profile_dy(lo1, da), 0.0),
					a + right * lo0 + Vector3(0.0, _coastal_profile_dy(lo0, da), 0.0),
					b + right * lo1 + Vector3(0.0, _coastal_profile_dy(lo1, db), 0.0),
					b + right * lo0 + Vector3(0.0, _coastal_profile_dy(lo0, db), 0.0),
					m_inner,
					m_outer
				)
				quads += 1

			for s_idx in range(right_offsets.size() - 1):
				var ro0: float = right_offsets[s_idx]
				var ro1: float = right_offsets[s_idx + 1]
				var m_inner: float = 0.85 if s_idx == 1 else (1.0 if s_idx == 0 else 0.0)
				var m_outer: float = 0.0 if s_idx >= 2 else (0.28 if s_idx == 1 else 1.0)
				_emit_terrain_quad(
					st,
					a + right * ro0 + Vector3(0.0, _coastal_profile_dy(ro0, da), 0.0),
					a + right * ro1 + Vector3(0.0, _coastal_profile_dy(ro1, da), 0.0),
					b + right * ro0 + Vector3(0.0, _coastal_profile_dy(ro0, db), 0.0),
					b + right * ro1 + Vector3(0.0, _coastal_profile_dy(ro1, db), 0.0),
					m_inner,
					m_outer
				)
				quads += 1

	if quads == 0:
		return
	st.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader = _terrain_shader if _terrain_shader != null else preload(TERRAIN_SHADER_PATH)
	if _terrain_mask_tex != null and not _terrain_bounds.is_empty():
		var mw: float = maxf(float(_terrain_bounds.get("width", 1)), 1.0)
		var mh: float = maxf(float(_terrain_bounds.get("height", 1)), 1.0)
		mat.set_shader_parameter("use_mask_tex", true)
		mat.set_shader_parameter("terrain_mask_tex", _terrain_mask_tex)
		mat.set_shader_parameter(
			"terrain_origin_xz",
			Vector2(float(_terrain_bounds["origin_x"]), float(_terrain_bounds["origin_z"]))
		)
		mat.set_shader_parameter(
			"terrain_span_xz",
			Vector2(float(_terrain_bounds["span_x"]), float(_terrain_bounds["span_z"]))
		)
		mat.set_shader_parameter("terrain_texel_size", Vector2(1.0 / mw, 1.0 / mh))
	else:
		mat.set_shader_parameter("use_mask_tex", false)
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "CoastalTerrain"
	mesh_inst.mesh = st.commit()
	mesh_inst.material_override = mat
	add_child(mesh_inst)


func _coastal_profile_dy(lat_offset: float, dist_m: float) -> float:
	if absf(lat_offset) <= ROAD_HALF_W + 0.92:
		return -0.45
	if lat_offset < 0.0:
		# Smooth organic inland hillside rising into Mediterranean limestone crags without periodic sin(inland) stripes.
		var inland: float = maxf(0.0, -lat_offset - (ROAD_HALF_W + 0.92))
		var broad_drift: float = (sin(dist_m * 0.017) * 2.1 + cos(dist_m * 0.0085 + inland * 0.032) * 2.8) * clampf(inland / 18.0, 0.0, 1.0)
		var base_rise: float = pow(inland * 0.142, 1.21) * 3.85
		return -0.34 + maxf(0.0, base_rise + broad_drift)
	# Gentle coastal verge transitioning down into sandy beach & seabed.
	var sea_out: float = maxf(0.0, lat_offset - (ROAD_HALF_W + 0.92))
	var verge: float = sin(dist_m * 0.014) * 0.24 * clampf(sea_out / 14.0, 0.0, 1.0)
	return -0.34 - sea_out * 0.18 - maxf(0.0, (sea_out - 24.0) * 0.13) + verge


func _emit_terrain_quad(
	st: SurfaceTool,
	p00: Vector3,
	p10: Vector3,
	p01: Vector3,
	p11: Vector3,
	mask_left: float,
	mask_right: float
) -> void:
	# Clockwise front-face winding in Godot right-handed coords yields +Y outward normals
	# when p00=near-left, p10=near-right, p01=far-left, p11=far-right.
	var verts: Array[Vector3] = [p00, p01, p11, p00, p11, p10]
	var masks: Array[float] = [mask_left, mask_left, mask_right, mask_left, mask_right, mask_right]
	for idx in range(verts.size()):
		st.set_color(Color(masks[idx], 0.0, 0.0, 1.0))
		st.add_vertex(verts[idx])


func _build_road_ribbon() -> void:
	if _waypoints.size() < 2:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shoulder_st := SurfaceTool.new()
	shoulder_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var stripe_w: float = 0.16
	var shoulder_w: float = 0.44
	var asphalt := Color("#383A40")
	var edge := Color("#D8DFE7")
	var dash := Color("#E5B454")
	var gravel_top := Color("#9A8E7A")
	var gravel_outer := Color("#786D5B")
	var skirt_dark := Color("#5B5346")
	var skirt_drop := Vector3(0.0, -2.0, 0.0)

	for i in range(_waypoints.size() - 1):
		var a: Vector3 = _wp_pos(_waypoints[i])
		var b: Vector3 = _wp_pos(_waypoints[i + 1])
		var fwd: Vector3 = b - a
		fwd.y = 0.0
		if fwd.length_squared() < 1e-6:
			continue
		fwd = fwd.normalized()
		var right: Vector3 = fwd.cross(Vector3.UP).normalized()
		var lift := Vector3(0.0, 0.03, 0.0)
		var road_w: float = ROAD_HALF_W + 0.06
		_emit_road_quad(st, a - right * road_w, a + right * road_w, b - right * road_w, b + right * road_w, 0.0, 1.0, asphalt)
		_emit_road_quad(st, a - right * (ROAD_HALF_W - shoulder_w) + lift, a - right * (ROAD_HALF_W - shoulder_w - stripe_w) + lift, b - right * (ROAD_HALF_W - shoulder_w) + lift, b - right * (ROAD_HALF_W - shoulder_w - stripe_w) + lift, 0.5, 0.5, edge)
		_emit_road_quad(st, a + right * (ROAD_HALF_W - shoulder_w - stripe_w) + lift, a + right * (ROAD_HALF_W - shoulder_w) + lift, b + right * (ROAD_HALF_W - shoulder_w - stripe_w) + lift, b + right * (ROAD_HALF_W - shoulder_w) + lift, 0.5, 0.5, edge)
		var dist_a: float = float(_waypoints[i].get("distance_m", 0.0))
		if int(floor(dist_a / 12.0)) % 2 == 0:
			_emit_road_quad(st, a - right * (stripe_w * 0.65) + lift, a + right * (stripe_w * 0.65) + lift, b - right * (stripe_w * 0.65) + lift, b + right * (stripe_w * 0.65) + lift, 0.5, 0.5, dash)

		# Continuous shoulder apron starts tucked under the asphalt edge (-0.04m) and slopes
		# past both walls/guardrails (-0.58m), anchored by a vertical -2.0m downward skirt ribbon
		# along both outer edges so terrain seams or blue ocean triangles never peek through.
		var under_off: float = ROAD_HALF_W - 0.14
		var edge_off: float = ROAD_HALF_W + 0.08
		var mid_off: float = ROAD_HALF_W + 1.12
		var out_off: float = ROAD_HALF_W + 2.65
		var y_under := Vector3(0.0, -0.04, 0.0)
		var y_edge := Vector3(0.0, -0.012, 0.0)
		var y_mid := Vector3(0.0, -0.07, 0.0)
		var y_out := Vector3(0.0, -0.58, 0.0)
		# Left inland apron + downward skirt (outward normal points -right)
		_emit_colored_quad(shoulder_st, a - right * edge_off + y_edge, a - right * under_off + y_under, b - right * edge_off + y_edge, b - right * under_off + y_under, gravel_top)
		_emit_colored_quad(shoulder_st, a - right * mid_off + y_mid, a - right * edge_off + y_edge, b - right * mid_off + y_mid, b - right * edge_off + y_edge, gravel_top)
		_emit_colored_quad(shoulder_st, a - right * out_off + y_out, a - right * mid_off + y_mid, b - right * out_off + y_out, b - right * mid_off + y_mid, gravel_outer)
		_emit_colored_quad_oriented(shoulder_st, a - right * edge_off + skirt_drop, b - right * edge_off + skirt_drop, a - right * edge_off + y_edge, b - right * edge_off + y_edge, -right, skirt_dark)
		_emit_colored_quad_oriented(shoulder_st, a - right * out_off + skirt_drop, b - right * out_off + skirt_drop, a - right * out_off + y_out, b - right * out_off + y_out, -right, skirt_dark)
		# Right coastal apron + downward skirt (outward normal points +right)
		_emit_colored_quad(shoulder_st, a + right * under_off + y_under, a + right * edge_off + y_edge, b + right * under_off + y_under, b + right * edge_off + y_edge, gravel_top)
		_emit_colored_quad(shoulder_st, a + right * edge_off + y_edge, a + right * mid_off + y_mid, b + right * edge_off + y_edge, b + right * mid_off + y_mid, gravel_top)
		_emit_colored_quad(shoulder_st, a + right * mid_off + y_mid, a + right * out_off + y_out, b + right * mid_off + y_mid, b + right * out_off + y_out, gravel_outer)
		_emit_colored_quad_oriented(shoulder_st, a + right * edge_off + skirt_drop, b + right * edge_off + skirt_drop, a + right * edge_off + y_edge, b + right * edge_off + y_edge, right, skirt_dark)
		_emit_colored_quad_oriented(shoulder_st, a + right * out_off + skirt_drop, b + right * out_off + skirt_drop, a + right * out_off + y_out, b + right * out_off + y_out, right, skirt_dark)

	st.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader = _road_shader if _road_shader != null else preload(ROAD_SHADER_PATH)
	var road := MeshInstance3D.new()
	road.name = "RoadRibbon"
	road.mesh = st.commit()
	road.material_override = mat
	add_child(road)

	shoulder_st.generate_normals()
	var shoulders := MeshInstance3D.new()
	shoulders.name = "RoadShoulders"
	shoulders.mesh = shoulder_st.commit()
	shoulders.material_override = _shoulder_mat
	# Disable self-shadow casting on the flush curb apron so it never casts sawtooth edges on tarmac.
	shoulders.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shoulders)


func _emit_road_quad(
	st: SurfaceTool,
	a0: Vector3,
	a1: Vector3,
	b0: Vector3,
	b1: Vector3,
	u0: float,
	u1: float,
	col: Color
) -> void:
	# Clockwise front-face winding yields +Y outward normals.
	var verts: Array[Vector3] = [a0, b0, b1, a0, b1, a1]
	var uvs: Array[Vector2] = [
		Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0),
		Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u1, 0.0),
	]
	for idx in range(verts.size()):
		st.set_color(col)
		st.set_uv(uvs[idx])
		st.add_vertex(verts[idx])


func _emit_colored_quad(
	st: SurfaceTool,
	a0: Vector3,
	a1: Vector3,
	b0: Vector3,
	b1: Vector3,
	col: Color
) -> void:
	var verts: Array[Vector3] = [a0, b0, b1, a0, b1, a1]
	for idx in range(verts.size()):
		st.set_color(col)
		st.add_vertex(verts[idx])


func _emit_colored_quad_oriented(
	st: SurfaceTool,
	a0: Vector3,
	b0: Vector3,
	a1: Vector3,
	b1: Vector3,
	desired_normal: Vector3,
	col: Color
) -> void:
	var n: Vector3 = (b1 - a0).cross(b0 - a0)
	var verts: Array[Vector3]
	if n.dot(desired_normal) >= 0.0:
		verts = [a0, b0, b1, a0, b1, a1]
	else:
		verts = [a0, b1, b0, a0, a1, b1]
	for idx in range(verts.size()):
		st.set_color(col)
		st.add_vertex(verts[idx])


func _build_road_edge_kit() -> void:
	var kit := RoadEdgeKit.new()
	kit.name = "RoadEdgeKit"
	add_child(kit)
	kit.build(_waypoints, _total_length_m, Callable(self, "_sample_pose"), Callable(self, "_sample_terrain_height_near"))


func _build_foliage_scatter() -> void:
	var scatter := FoliageScatter.new()
	scatter.name = "FoliageScatter"
	add_child(scatter)
	var zones_var: Variant = _sector_world.get("zones", [])
	var zones: Array = zones_var as Array if zones_var is Array else []
	scatter.build(
		_route_id,
		_total_length_m,
		Callable(self, "_sample_pose"),
		Callable(self, "_sample_terrain_height_near"),
		zones,
		_terrain_mask_img,
		_terrain_bounds,
		_plugin_resolver
	)


func _build_hero_landmarks() -> void:
	var landmarks := HeroLandmarks.new()
	landmarks.name = "HeroLandmarks"
	add_child(landmarks)
	var lm_var: Variant = _sector_world.get("landmarks", [])
	var world_landmarks: Array = lm_var as Array if lm_var is Array else []
	landmarks.build(
		_route_id,
		_total_length_m,
		Callable(self, "_sample_pose"),
		Callable(self, "_sample_terrain_height"),
		world_landmarks,
		_plugin_resolver
	)


func _build_sector_world_features() -> Dictionary:
	if _sector_world.is_empty():
		return {"buildings": 0, "barriers": 0}
	var builder := SectorWorldBuilder.new()
	builder.name = "SectorWorldFeatures"
	add_child(builder)
	return builder.build(_sector_world, Callable(self, "_sample_terrain_height"), _plugin_resolver)


func _build_cyclist() -> void:
	_cyclist = StylizedCyclist.new()
	_cyclist.name = "StylizedCyclist"
	add_child(_cyclist)


func _build_chase_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "ChaseCamera"
	_camera.fov = BASE_FOV_DEG
	_camera.near = 0.25
	_camera.far = 2000.0
	_camera.current = true
	add_child(_camera)


func _build_hud() -> void:
	_hud = RideHud.new()
	_hud.logs_requested.connect(func() -> void: pass)
	_hud.end_ride_requested.connect(_return_home)
	_hud.restart_requested.connect(_restart_ride)
	add_child(_hud)
	_hud.setup(
		str(_route.get("name", "Coastal Intro Loop")),
		_trainer_label,
		_is_demo,
		_is_real_sector,
		_waypoints,
		_total_length_m
	)


func _process(delta: float) -> void:
	if not _scene_ready or _finished:
		return
	var speed_mps: float = _speed_kmh / 3.6
	_distance_m = minf(_distance_m + speed_mps * delta, _total_length_m)
	_update_rider_and_camera(delta, false)
	if _total_length_m > 0.0 and _distance_m >= _total_length_m:
		_finished = true
		_hud.set_finished(true)


func _update_rider_and_camera(delta: float, snap: bool) -> void:
	var s: Dictionary = _sample_pose(_distance_m)
	var pos := Vector3(float(s["x"]), float(s["y"]), float(s["z"]))
	var fwd := Vector3(float(s["forward_x"]), float(s["forward_y"]), float(s["forward_z"]))
	if fwd.length_squared() < 1e-6:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var grade: float = float(s["grade_pct"])

	var ahead_s: Dictionary = _sample_pose(minf(_distance_m + 14.0, _total_length_m))
	var fwd_ahead := Vector3(float(ahead_s["forward_x"]), 0.0, float(ahead_s["forward_z"]))
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	var flat_dir: Vector3 = flat_fwd.normalized() if flat_fwd.length_squared() > 1e-6 else Vector3.FORWARD
	if fwd_ahead.length_squared() > 1e-6:
		fwd_ahead = fwd_ahead.normalized()
	else:
		fwd_ahead = flat_dir
	var curvature: float = flat_dir.cross(fwd_ahead).y

	if flat_dir.length_squared() > 1e-6:
		_cyclist.look_at_from_position(pos, pos + flat_dir, Vector3.UP)
	else:
		_cyclist.position = pos

	var speed_mps: float = _speed_kmh / 3.6
	var snapshot: Dictionary = {
		"speed_mps": speed_mps,
		"cadence_rpm": clampf(speed_mps * 10.6, 48.0, 112.0),
		"grade_pct": grade,
		"curvature": curvature,
		"distance_m": _distance_m,
	}
	_cyclist.apply_telemetry(snapshot, delta)

	if _ocean_mesh != null:
		_ocean_mesh.position = Vector3(pos.x + 560.0, 0.0, pos.z - 220.0)
	if _ocean_mat != null:
		_ocean_mat.set_shader_parameter("coast_x_ref", pos.x + 26.0)

	var alpha: float = 1.0 if (snap or not _cam_initialized) else clampf(delta * 4.8, 0.0, 1.0)
	var right: Vector3 = flat_dir.cross(Vector3.UP).normalized()
	var desired_lat: float = clampf(-curvature * 8.5, -1.6, 1.6)
	_cam_lat_smooth = lerpf(_cam_lat_smooth, desired_lat, alpha)
	var desired_pitch: float = clampf(grade * 0.08, -0.8, 1.0)
	_cam_pitch_smooth = lerpf(_cam_pitch_smooth, desired_pitch, alpha)

	var desired_pos: Vector3 = pos - flat_dir * 7.8 + right * _cam_lat_smooth + Vector3(0.0, 3.1 + _cam_pitch_smooth, 0.0)
	var min_ground: float = maxf(pos.y, _sample_terrain_height(desired_pos.x, desired_pos.z)) + 1.5
	if desired_pos.y < min_ground:
		desired_pos.y = min_ground
	var desired_look: Vector3 = pos + flat_dir * 9.0 + Vector3(0.0, 1.45 - _cam_pitch_smooth * 0.35, 0.0)

	if snap or not _cam_initialized:
		_cam_smooth_pos = desired_pos
		_cam_smooth_look = desired_look
		_cam_initialized = true
	else:
		_cam_smooth_pos = _cam_smooth_pos.lerp(desired_pos, alpha)
		_cam_smooth_look = _cam_smooth_look.lerp(desired_look, alpha)

	if not _cam_smooth_pos.is_equal_approx(_cam_smooth_look):
		_camera.look_at_from_position(_cam_smooth_pos, _cam_smooth_look, Vector3.UP)
	else:
		_camera.global_position = _cam_smooth_pos
	var speed_t: float = clampf((_speed_kmh - MIN_SPEED_KMH) / (MAX_SPEED_KMH - MIN_SPEED_KMH), 0.0, 1.0)
	_camera.fov = lerpf(_camera.fov, lerpf(BASE_FOV_DEG, MAX_FOV_DEG, speed_t), alpha)

	if _hud != null:
		_hud.update_telemetry(_speed_kmh, _distance_m, grade, pos.y)


func _sample_pose(dist_m: float) -> Dictionary:
	if _core != null and _core.has_method("sample_road_spline"):
		var core_sample: Dictionary = _core.call("sample_road_spline", dist_m)
		if bool(core_sample.get("loaded", false)):
			var y_safe: float = maxf(float(core_sample.get("y", 4.5)), 4.5) if not _is_real_sector else float(core_sample.get("y", 0.0))
			core_sample["y"] = y_safe
			return core_sample
	if _waypoints.size() < 2:
		return {"x": 0.0, "y": 4.5, "z": 0.0, "forward_x": 0.0, "forward_y": 0.0, "forward_z": -1.0, "grade_pct": 0.0}
	var clamped: float = clampf(dist_m, 0.0, _total_length_m)
	var idx: int = 0
	for i in range(_waypoints.size() - 1):
		idx = i
		if float(_waypoints[i + 1]["distance_m"]) >= clamped:
			break
	var a: Dictionary = _waypoints[idx]
	var b: Dictionary = _waypoints[idx + 1]
	var span: float = maxf(float(b["distance_m"]) - float(a["distance_m"]), 1e-6)
	var t: float = clampf((clamped - float(a["distance_m"])) / span, 0.0, 1.0)
	var pa: Vector3 = _wp_pos(a)
	var pb: Vector3 = _wp_pos(b)
	var d: Vector3 = pb - pa
	var fwd: Vector3 = d.normalized() if d.length_squared() > 1e-6 else Vector3.FORWARD
	var pos: Vector3 = pa.lerp(pb, t)
	return {"x": pos.x, "y": pos.y, "z": pos.z, "forward_x": fwd.x, "forward_y": fwd.y, "forward_z": fwd.z, "grade_pct": lerpf(float(a.get("grade_pct", 0.0)), float(b.get("grade_pct", 0.0)), t)}


func _sample_terrain_height(x: float, z: float) -> float:
	return _sample_terrain_height_near(x, z, -1.0)


func _sample_terrain_height_near(x: float, z: float, dist_hint_m: float) -> float:
	if not _terrain_grid.is_empty():
		var w: int = int(_terrain_grid["width"])
		var h: int = int(_terrain_grid["height"])
		var cell: float = float(_terrain_grid["cell_size"])
		var ox: float = float(_terrain_grid["origin_x"])
		var oz: float = float(_terrain_grid["origin_z"])
		var heights: PackedFloat32Array = _terrain_grid["heights"]
		var col: int = clampi(int(round((x - ox) / cell)), 0, w - 1)
		var row: int = clampi(int(round((z - oz) / cell)), 0, h - 1)
		return heights[row * w + col]
	var n: int = _wp_pos_arr.size()
	if n < 2:
		return -9999.0

	var seg_count: int = n - 1
	var lo: int = 0
	var hi: int = seg_count - 1
	if dist_hint_m >= 0.0:
		var center: int = _find_seg_for_distance(dist_hint_m)
		lo = maxi(0, center - 5)
		hi = mini(seg_count - 1, center + 5)
	elif seg_count > 36:
		# Coarse stride search cuts arbitrary (x, z) lookups from O(N) to ~O(N/12 + 24).
		var best_coarse_sq: float = INF
		var best_coarse_i: int = _last_seg_hint
		var stride: int = 12
		var ci: int = 0
		while ci <= seg_count:
			var cp: Vector3 = _wp_pos_arr[ci]
			var dx_c: float = x - cp.x
			var dz_c: float = z - cp.z
			var d_sq_c: float = dx_c * dx_c + dz_c * dz_c
			if d_sq_c < best_coarse_sq:
				best_coarse_sq = d_sq_c
				best_coarse_i = mini(ci, seg_count - 1)
			ci += stride
		lo = maxi(0, best_coarse_i - stride)
		hi = mini(seg_count - 1, best_coarse_i + stride)

	var best_sq: float = INF
	var best_y: float = 4.5
	var best_lat: float = 0.0
	var best_dist: float = 0.0
	for i in range(lo, hi + 1):
		var a: Vector3 = _wp_pos_arr[i]
		var b: Vector3 = _wp_pos_arr[i + 1]
		var ab_x: float = b.x - a.x
		var ab_z: float = b.z - a.z
		var len_sq: float = maxf(ab_x * ab_x + ab_z * ab_z, 1e-4)
		var t: float = clampf(((x - a.x) * ab_x + (z - a.z) * ab_z) / len_sq, 0.0, 1.0)
		var cx: float = a.x + ab_x * t
		var cz: float = a.z + ab_z * t
		var dx: float = x - cx
		var dz: float = z - cz
		var d_sq: float = dx * dx + dz * dz
		if d_sq < best_sq:
			best_sq = d_sq
			var inv_l: float = 1.0 / sqrt(len_sq)
			var rx: float = -ab_z * inv_l
			var rz: float = ab_x * inv_l
			best_lat = dx * rx + dz * rz
			best_y = lerpf(a.y, b.y, t)
			best_dist = lerpf(_wp_dist_arr[i], _wp_dist_arr[i + 1], t)
			_last_seg_hint = i
	return best_y + _coastal_profile_dy(best_lat, best_dist)


func _find_seg_for_distance(dist_m: float) -> int:
	var lo: int = 0
	var hi: int = _wp_dist_arr.size() - 2
	if hi <= 0:
		return 0
	var clamped: float = clampf(dist_m, _wp_dist_arr[0], _wp_dist_arr[hi + 1])
	while lo < hi:
		var mid: int = (lo + hi) >> 1
		if _wp_dist_arr[mid + 1] < clamped:
			lo = mid + 1
		else:
			hi = mid
	return lo


func _wp_pos(wp: Dictionary) -> Vector3:
	return Vector3(float(wp.get("x", 0.0)), float(wp.get("y", 0.0)), float(wp.get("z", 0.0)))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _hud != null and _hud.is_logs_open():
			_hud.close_logs()
		else:
			_return_home()
	elif _scene_ready and event.is_action_pressed("ui_up") and (_hud == null or not _hud.is_logs_open()):
		get_viewport().set_input_as_handled()
		_speed_kmh = minf(_speed_kmh + SPEED_STEP_KMH, MAX_SPEED_KMH)
	elif _scene_ready and event.is_action_pressed("ui_down") and (_hud == null or not _hud.is_logs_open()):
		get_viewport().set_input_as_handled()
		_speed_kmh = maxf(_speed_kmh - SPEED_STEP_KMH, MIN_SPEED_KMH)


func _restart_ride() -> void:
	_distance_m = 0.0
	_finished = false
	if _hud != null:
		_hud.set_finished(false)
	_update_rider_and_camera(0.0, true)


func _return_home() -> void:
	_safe_log("INFO", "SCENE", "Returning to home_hub.tscn")
	get_tree().change_scene_to_file("res://scenes/home_hub.tscn")


func _safe_log(level: String, tag: String, message: String) -> void:
	var logger: Node = get_node_or_null("/root/AppLogger")
	if logger != null and logger.has_method("record_entry"):
		logger.call("record_entry", level, tag, message)
	else:
		print("[" + level + "] [" + tag + "] " + message)
