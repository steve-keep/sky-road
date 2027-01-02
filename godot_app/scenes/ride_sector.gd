extends Node3D

# Stylized Mediterranean Mallorca Ride Sector orchestrator (Sprint 3 + Visual Polish Epics 1–4).
# Connects shared look-dev preset, triplanar coastal terrain, animated ocean, modular road-edge
# kit, GPU-instanced foliage scatter, hero landmarks, stylized cyclist rig, glassmorphic HUD,
# and a real staged loading screen that holds frame 0 until assets & shaders are ready.

const ROAD_WIDTH_M: float = 10.0
const ROAD_HALF_W: float = ROAD_WIDTH_M * 0.5
const SHOULDER_WIDTH_M: float = 1.5
# Global lateral clearance radius from centerline: tarmac half-width + shoulder buffer (matches terrain.rs 6.5 m).
const ROAD_CLEARANCE_M: float = ROAD_HALF_W + SHOULDER_WIDTH_M
const ROAD_EDGE_LINE_INSET_M: float = 0.50
# Midpoint between the dashed yellow centerline (0.0 m) and right white edge line (ROAD_HALF_W - 0.50 m).
const RIGHT_LANE_OFFSET_M: float = (ROAD_HALF_W - ROAD_EDGE_LINE_INSET_M) * 0.5
const RIBBON_HALF_W: float = ROAD_HALF_W + 0.55
const MITER_CLAMP: float = 1.65
const ROAD_GRID_CELL_M: float = 16.0
# Keep ocean surface & wave crests strictly below y=0.0 so shallow water never pokes into coastal berms.
const OCEAN_LEVEL_Y: float = -0.18
const DEFAULT_SPEED_KMH: float = 28.0
const MIN_SPEED_KMH: float = 10.0
const MAX_SPEED_KMH: float = 60.0
const SPEED_STEP_KMH: float = 4.0
const BASE_FOV_DEG: float = 65.0
const MAX_FOV_DEG: float = 70.0
const RIDER_YAW_DAMPING: float = 10.5
const CAM_YAW_DAMPING: float = 5.8
const CAM_POS_DAMPING: float = 7.5
const CAM_LOOK_DAMPING: float = 9.0
const CAM_FOLLOW_DISTANCE_M: float = 3.0
const CAM_FOLLOW_HEIGHT_M: float = 1.48
const CAM_LOOK_AHEAD_M: float = 5.5
const CAM_LOOK_HEIGHT_OFFSET_M: float = 0.05

const ENV_PRESET_PATH: String = "res://lookdev/mediterranean_coast_env.tres"
const SKY_PANORAMA_NAME: String = "mallorca_sunset_panorama.png"
const SKY_PANORAMA_PATH: String = "res://assets/sky/mallorca_sunset_panorama.png"
const TERRAIN_SHADER_PATH: String = "res://shaders/coastal_terrain.gdshader"
const OCEAN_SHADER_PATH: String = "res://shaders/mediterranean_ocean.gdshader"
const ROAD_SHADER_PATH: String = "res://shaders/road_surface.gdshader"
const LEGACY_ROAD_SHADER_PATH: String = "res://shaders/stylized_road.gdshader"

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
var _wp_seg_fwd_arr: PackedVector2Array = PackedVector2Array()
var _wp_seg_mid_dist_arr: PackedFloat32Array = PackedFloat32Array()
var _road_grid: Dictionary = {}
var _last_seg_hint: int = 0
var _total_length_m: float = 0.0
var _terrain_grid: Dictionary = {}
var _terrain_mask_img: Image = null
var _terrain_mask_tex: ImageTexture = null
var _terrain_bounds: Dictionary = {}
var _sector_world: Dictionary = {}
var _tunnel_spans: Array[Vector2] = []
var _mitered_road_frames: Array[Dictionary] = []
var _plugin_resolver: MallorcaPluginResolver = null
var _spline_status: String = "fallback"
var _srht_status: String = "fallback"
var _mask_status: String = "missing"
var _world_status: String = "missing"
var _meta_status: String = "missing"

var _sky_panorama: Texture2D = null
var _sky_panorama_source: String = "none"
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
var _rider_initialized: bool = false
var _rider_yaw_smooth: float = 0.0
var _cam_initialized: bool = false
var _cam_yaw_smooth: float = 0.0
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
	_log_terrain_diagnostics()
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

	_set_loading_progress(66.0, "Laying asphalt, tunnels & dry-stone walls...")
	t0 = Time.get_ticks_usec()
	_build_road_ribbon()
	var t_road_ms: float = float(Time.get_ticks_usec() - t0) * 0.001
	t0 = Time.get_ticks_usec()
	_build_tunnels()
	_build_road_edge_kit()
	var t_edge_ms: float = float(Time.get_ticks_usec() - t0) * 0.001
	_safe_log("INFO", "PERF", "road_ribbon=" + ("%.1f" % t_road_ms) + "ms tunnels_and_edge_kit=" + ("%.1f" % t_edge_ms) + "ms")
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
	var bld_count: int = int(world_stats.get("buildings", 0))
	var bld_culled: int = int(world_stats.get("buildings_culled", 0))
	var bar_count: int = int(world_stats.get("barriers", 0))
	_safe_log(
		"INFO",
		"RIDE",
		"Buildings kept=" + str(bld_count)
		+ " culled=" + str(bld_culled)
		+ " (road=" + str(int(world_stats.get("cull_road", 0)))
		+ " size=" + str(int(world_stats.get("cull_size", 0)))
		+ " terrain=" + str(int(world_stats.get("cull_terrain", 0))) + ")"
	)
	_safe_log(
		"INFO",
		"RIDE",
		"Sector summary (" + _route_id + "): real=" + str(_is_real_sector)
		+ " spline=" + _spline_status
		+ " srht=" + _srht_status
		+ " mask=" + _mask_status
		+ " world=" + _world_status
		+ " meta=" + _meta_status
		+ " bld=" + str(bld_count)
		+ " bld_culled=" + str(bld_culled)
		+ " bar=" + str(bar_count)
		+ " tunnels=" + str(_tunnel_spans.size())
		+ " waypoints=" + str(_waypoints.size())
		+ " len_m=" + ("%.1f" % _total_length_m)
	)
	_safe_log(
		"INFO",
		"PERF",
		"foliage_scatter=" + ("%.1f" % t_foliage_ms)
		+ "ms hero_landmarks=" + ("%.1f" % t_landmarks_ms)
		+ "ms sector_world=" + ("%.1f" % t_world_ms)
		+ "ms bld=" + str(bld_count)
		+ " culled=" + str(bld_culled)
		+ " bar=" + str(bar_count)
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
	RenderingServer.set_default_clear_color(Color("#2A3B6E"))
	_scene_ready = true
	_fade_out_loading_screen()
	_safe_log("INFO", "PERF", "total_ready=" + ("%.1f" % (float(Time.get_ticks_usec() - t_start) * 0.001)) + "ms")
	_safe_log("INFO", "RIDE", "RideSector stylized coastal scene ready")


func _preload_shared_assets() -> void:
	var active_plugin: String = str(ProjectSettings.get_meta("solride_active_plugin", "mallorca_base"))
	_plugin_resolver = MallorcaPluginResolver.new(active_plugin)
	# Pre-baked equirectangular sunset panorama avoids compiling main.gdshader & cloud noise taps on PowerVR.
	var plugin_pano_path: String = _plugin_resolver.resolve_path("atmosphere", SKY_PANORAMA_NAME)
	_sky_panorama = _plugin_resolver.resolve_texture("atmosphere", SKY_PANORAMA_NAME, SKY_PANORAMA_PATH)
	if _sky_panorama != null:
		_sky_panorama_source = plugin_pano_path if not plugin_pano_path.is_empty() else SKY_PANORAMA_PATH
	else:
		_sky_panorama_source = "procedural_fallback"
	_terrain_shader = _plugin_resolver.resolve_shader("terrain", "coastal_terrain.gdshader", TERRAIN_SHADER_PATH)
	if _terrain_shader == null:
		_terrain_shader = preload(TERRAIN_SHADER_PATH)
	_road_shader = _plugin_resolver.resolve_shader("terrain", "road_surface.gdshader", ROAD_SHADER_PATH)
	if _road_shader == null and ResourceLoader.exists(LEGACY_ROAD_SHADER_PATH):
		_road_shader = ResourceLoader.load(LEGACY_ROAD_SHADER_PATH) as Shader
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
	_build_road_spatial_grid()


func _build_road_spatial_grid() -> void:
	_road_grid.clear()
	var n: int = _wp_pos_arr.size()
	var seg_count: int = maxi(0, n - 1)
	_wp_seg_fwd_arr.resize(seg_count)
	_wp_seg_mid_dist_arr.resize(seg_count)
	if seg_count == 0:
		return
	var inv_cell: float = 1.0 / ROAD_GRID_CELL_M
	var temp_buckets: Dictionary = {}
	for i in range(seg_count):
		var a: Vector3 = _wp_pos_arr[i]
		var b: Vector3 = _wp_pos_arr[i + 1]
		var dx: float = b.x - a.x
		var dz: float = b.z - a.z
		var seg_len: float = sqrt(dx * dx + dz * dz)
		if seg_len > 1e-4:
			_wp_seg_fwd_arr[i] = Vector2(dx / seg_len, dz / seg_len)
		else:
			_wp_seg_fwd_arr[i] = Vector2.ZERO
		_wp_seg_mid_dist_arr[i] = (_wp_dist_arr[i] + _wp_dist_arr[i + 1]) * 0.5
		var cx0: int = int(floor(minf(a.x, b.x) * inv_cell))
		var cx1: int = int(floor(maxf(a.x, b.x) * inv_cell))
		var cz0: int = int(floor(minf(a.z, b.z) * inv_cell))
		var cz1: int = int(floor(maxf(a.z, b.z) * inv_cell))
		for cx in range(cx0, cx1 + 1):
			for cz in range(cz0, cz1 + 1):
				var key := Vector2i(cx, cz)
				if not temp_buckets.has(key):
					temp_buckets[key] = [i]
				else:
					(temp_buckets[key] as Array).append(i)
	for key_var in temp_buckets.keys():
		var arr: Array = temp_buckets[key_var] as Array
		var packed := PackedInt32Array()
		packed.resize(arr.size())
		for j in range(arr.size()):
			packed[j] = int(arr[j])
		_road_grid[key_var] = packed


func _min_distance_to_road_xz(pos: Vector3, max_search_m: float = 48.0) -> float:
	if _road_grid.is_empty():
		return max_search_m + 1.0
	var inv_cell: float = 1.0 / ROAD_GRID_CELL_M
	var cx0: int = int(floor((pos.x - max_search_m) * inv_cell))
	var cx1: int = int(floor((pos.x + max_search_m) * inv_cell))
	var cz0: int = int(floor((pos.z - max_search_m) * inv_cell))
	var cz1: int = int(floor((pos.z + max_search_m) * inv_cell))
	var best_sq: float = max_search_m * max_search_m
	var found: bool = false
	for cx in range(cx0, cx1 + 1):
		for cz in range(cz0, cz1 + 1):
			var key := Vector2i(cx, cz)
			if not _road_grid.has(key):
				continue
			var bucket: PackedInt32Array = _road_grid[key]
			for bi in range(bucket.size()):
				var i: int = bucket[bi]
				var a: Vector3 = _wp_pos_arr[i]
				var b: Vector3 = _wp_pos_arr[i + 1]
				var ab_x: float = b.x - a.x
				var ab_z: float = b.z - a.z
				var len_sq: float = maxf(ab_x * ab_x + ab_z * ab_z, 1e-4)
				var t: float = clampf(((pos.x - a.x) * ab_x + (pos.z - a.z) * ab_z) / len_sq, 0.0, 1.0)
				var dx: float = pos.x - (a.x + ab_x * t)
				var dz: float = pos.z - (a.z + ab_z * t)
				var d_sq: float = dx * dx + dz * dz
				if d_sq <= best_sq:
					best_sq = d_sq
					found = true
	return sqrt(best_sq) if found else (max_search_m + 1.0)


func _min_distance_to_other_road_xz(
	wx: float,
	wz: float,
	ref_dist_m: float,
	ref_fwd_x: float,
	ref_fwd_z: float,
	max_search_m: float = 24.0,
	skip_arc_m: float = 10.0
) -> float:
	if _road_grid.is_empty():
		return max_search_m + 1.0
	var ref_len: float = sqrt(ref_fwd_x * ref_fwd_x + ref_fwd_z * ref_fwd_z)
	var rfx: float = (ref_fwd_x / ref_len) if ref_len > 1e-4 else 0.0
	var rfz: float = (ref_fwd_z / ref_len) if ref_len > 1e-4 else 0.0
	var inv_cell: float = 1.0 / ROAD_GRID_CELL_M
	var cx0: int = int(floor((wx - max_search_m) * inv_cell))
	var cx1: int = int(floor((wx + max_search_m) * inv_cell))
	var cz0: int = int(floor((wz - max_search_m) * inv_cell))
	var cz1: int = int(floor((wz + max_search_m) * inv_cell))
	var best_sq: float = max_search_m * max_search_m
	var found: bool = false
	for cx in range(cx0, cx1 + 1):
		for cz in range(cz0, cz1 + 1):
			var key := Vector2i(cx, cz)
			if not _road_grid.has(key):
				continue
			var bucket: PackedInt32Array = _road_grid[key]
			for bi in range(bucket.size()):
				var i: int = bucket[bi]
				var arc_diff: float = absf(_wp_seg_mid_dist_arr[i] - ref_dist_m)
				if arc_diff <= skip_arc_m:
					var sf: Vector2 = _wp_seg_fwd_arr[i]
					if ref_len <= 1e-4 or (sf.x * rfx + sf.y * rfz) > 0.0:
						continue
				var a: Vector3 = _wp_pos_arr[i]
				var b: Vector3 = _wp_pos_arr[i + 1]
				var ab_x: float = b.x - a.x
				var ab_z: float = b.z - a.z
				var len_sq: float = maxf(ab_x * ab_x + ab_z * ab_z, 1e-4)
				var t: float = clampf(((wx - a.x) * ab_x + (wz - a.z) * ab_z) / len_sq, 0.0, 1.0)
				var dx: float = wx - (a.x + ab_x * t)
				var dz: float = wz - (a.z + ab_z * t)
				var d_sq: float = dx * dx + dz * dz
				if d_sq <= best_sq:
					best_sq = d_sq
					found = true
	return sqrt(best_sq) if found else (max_search_m + 1.0)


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


func _sector_candidate_paths(filename: String) -> Array[String]:
	return [
		"res://routes/%s/%s" % [_route_id, filename],
		"user://routes/%s/%s" % [_route_id, filename],
	]


func _load_sector_data() -> void:
	_is_real_sector = false
	var spline_loaded: bool = false
	var srht_loaded: bool = false
	_spline_status = "fallback"
	_srht_status = "fallback"
	_mask_status = "missing"
	_world_status = "missing"
	_meta_status = "missing"

	# 1. road_spline.json (required for real=true)
	var spline_candidates: Array[String] = _sector_candidate_paths("road_spline.json")
	var spline_errors: PackedStringArray = PackedStringArray()
	for spline_path in spline_candidates:
		if not FileAccess.file_exists(spline_path):
			spline_errors.append(spline_path + " (missing)")
			continue
		var file := FileAccess.open(spline_path, FileAccess.READ)
		if file == null:
			spline_errors.append(spline_path + " (open_err=" + str(FileAccess.get_open_error()) + ")")
			continue
		var json_text: String = file.get_as_text()
		var parsed: Variant = JSON.parse_string(json_text)
		if not (parsed is Array) or (parsed as Array).size() < 2:
			spline_errors.append(spline_path + " (invalid_json_or_too_few_waypoints)")
			continue
		var core_ok: bool = false
		if _core != null and _core.has_method("load_road_spline"):
			core_ok = bool(_core.call("load_road_spline", json_text))
			if not core_ok:
				spline_errors.append(spline_path + " (core_load_road_spline_rejected)")
				continue
		_waypoints.clear()
		for item in parsed:
			if item is Dictionary:
				_waypoints.append(item)
		if _waypoints.size() < 2:
			spline_errors.append(spline_path + " (parsed_dict_count_lt_2)")
			continue
		_total_length_m = float(_waypoints[_waypoints.size() - 1].get("distance_m", 0.0))
		spline_loaded = true
		_spline_status = "real"
		_safe_log("INFO", "RIDE", "Loaded road_spline: " + spline_path + " (" + str(json_text.length()) + " bytes, waypoints=" + str(_waypoints.size()) + ")")
		break

	if not spline_loaded:
		_safe_log("WARN", "RIDE", "road_spline.json unavailable; checked: " + "; ".join(spline_errors))
		_load_fallback_profile()

	# 2. terrain_height.bin (required alongside road_spline.json for real=true)
	var srht_candidates: Array[String] = _sector_candidate_paths("terrain_height.bin")
	var srht_errors: PackedStringArray = PackedStringArray()
	for terrain_path in srht_candidates:
		if not FileAccess.file_exists(terrain_path):
			srht_errors.append(terrain_path + " (missing)")
			continue
		var parsed_srht: Dictionary = _parse_srht_binary(terrain_path)
		if parsed_srht.has("error"):
			srht_errors.append(terrain_path + " (" + str(parsed_srht["error"]) + ")")
			continue
		_terrain_grid = parsed_srht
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
		srht_loaded = true
		_srht_status = "loaded"
		_safe_log("INFO", "RIDE", "Loaded terrain_height: " + terrain_path + " (" + str(w) + "x" + str(h) + " cell=" + ("%.1f" % cell) + "m)")
		break

	if not srht_loaded:
		_safe_log("WARN", "RIDE", "terrain_height.bin unavailable; checked: " + "; ".join(srht_errors))

	# Keep real=true strictly when both spline and SRHT heightfield loaded cleanly.
	_is_real_sector = spline_loaded and srht_loaded

	# 3. terrain_mask.png (optional biome splat; raw bytes preferred, ResourceLoader fallback for .ctex APKs)
	var mask_candidates: Array[String] = _sector_candidate_paths("terrain_mask.png")
	var mask_errors: PackedStringArray = PackedStringArray()
	var mask_loaded: bool = false
	for mask_path in mask_candidates:
		if FileAccess.file_exists(mask_path):
			var png_bytes: PackedByteArray = FileAccess.get_file_as_bytes(mask_path)
			if png_bytes.size() > 8:
				var img := Image.new()
				var err: int = img.load_png_from_buffer(png_bytes)
				if err == OK:
					_terrain_mask_img = img
					_terrain_mask_tex = ImageTexture.create_from_image(img)
					mask_loaded = true
					_mask_status = "loaded"
					_safe_log("INFO", "RIDE", "Loaded terrain_mask (raw): " + mask_path + " (" + str(img.get_width()) + "x" + str(img.get_height()) + ", " + str(png_bytes.size()) + " bytes)")
					break
				mask_errors.append(mask_path + " (png_decode_err=" + str(err) + ")")
			else:
				mask_errors.append(mask_path + " (empty_or_short_bytes=" + str(png_bytes.size()) + ")")
		else:
			mask_errors.append(mask_path + " (raw_missing)")
		if mask_path.begins_with("res://") and ResourceLoader.exists(mask_path):
			var mask_res: Resource = ResourceLoader.load(mask_path)
			if mask_res is Texture2D:
				var tex_img: Image = (mask_res as Texture2D).get_image()
				if tex_img != null and not tex_img.is_empty():
					if tex_img.is_compressed():
						tex_img.decompress()
					_terrain_mask_img = tex_img
					_terrain_mask_tex = ImageTexture.create_from_image(tex_img)
					mask_loaded = true
					_mask_status = "loaded_res"
					_safe_log("INFO", "RIDE", "Loaded terrain_mask (resource): " + mask_path + " (" + str(tex_img.get_width()) + "x" + str(tex_img.get_height()) + ")")
					break
				mask_errors.append(mask_path + " (resource_image_empty)")
			else:
				mask_errors.append(mask_path + " (resource_not_texture2d)")

	if not mask_loaded:
		_safe_log("WARN", "RIDE", "terrain_mask.png unavailable; checked: " + "; ".join(mask_errors))

	# 4. sector_world.json (optional OSM buildings/landmarks/zones/barriers)
	var world_candidates: Array[String] = _sector_candidate_paths("sector_world.json")
	var world_errors: PackedStringArray = PackedStringArray()
	var world_loaded: bool = false
	for world_path in world_candidates:
		if not FileAccess.file_exists(world_path):
			world_errors.append(world_path + " (missing)")
			continue
		var wf := FileAccess.open(world_path, FileAccess.READ)
		if wf == null:
			world_errors.append(world_path + " (open_err=" + str(FileAccess.get_open_error()) + ")")
			continue
		var w_text: String = wf.get_as_text()
		var wp: Variant = JSON.parse_string(w_text)
		if not (wp is Dictionary):
			world_errors.append(world_path + " (invalid_json_or_not_object)")
			continue
		_sector_world = wp as Dictionary
		world_loaded = true
		_world_status = "loaded"
		_safe_log("INFO", "RIDE", "Loaded sector_world: " + world_path + " (" + str(w_text.length()) + " bytes)")
		break

	if not world_loaded:
		_safe_log("WARN", "RIDE", "sector_world.json unavailable; checked: " + "; ".join(world_errors))

	# 5. route_meta.json (optional route summary metadata; does not gate real=true)
	var meta_candidates: Array[String] = _sector_candidate_paths("route_meta.json")
	var meta_loaded: bool = false
	for meta_path in meta_candidates:
		if not FileAccess.file_exists(meta_path):
			continue
		var mf := FileAccess.open(meta_path, FileAccess.READ)
		if mf == null:
			continue
		var m_text: String = mf.get_as_text()
		var mp: Variant = JSON.parse_string(m_text)
		if mp is Dictionary:
			_meta_status = "loaded"
			meta_loaded = true
			_safe_log("INFO", "RIDE", "Loaded route_meta: " + meta_path + " (" + str(m_text.length()) + " bytes)")
			break
	if not meta_loaded:
		_safe_log("INFO", "RIDE", "route_meta.json absent for " + _route_id + " (optional)")

	_safe_log(
		"INFO",
		"RIDE",
		"Sector files (" + _route_id + "): spline=" + _spline_status
		+ " srht=" + _srht_status
		+ " mask=" + _mask_status
		+ " world=" + _world_status
		+ " meta=" + _meta_status
	)


func _log_terrain_diagnostics() -> void:
	if not _terrain_grid.is_empty():
		var w: int = int(_terrain_grid["width"])
		var h: int = int(_terrain_grid["height"])
		var cell: float = float(_terrain_grid["cell_size"])
		var heights: PackedFloat32Array = _terrain_grid["heights"]
		var min_y: float = INF
		var max_y: float = -INF
		var below_water: int = 0
		for v in heights:
			min_y = minf(min_y, v)
			max_y = maxf(max_y, v)
			if v <= 0.0:
				below_water += 1
		_safe_log(
			"INFO",
			"DIAG",
			"SRHT " + str(w) + "x" + str(h)
			+ " cell=" + ("%.1f" % cell) + "m"
			+ " y=[" + ("%.2f" % min_y) + ", " + ("%.2f" % max_y) + "]m"
			+ " verts_y<=0=" + str(below_water)
		)
	else:
		_safe_log("INFO", "DIAG", "SRHT absent; using terraced Mediterranean procedural coastal profile")

	if _waypoints.size() >= 2 and _total_length_m > 1.0:
		var fracs: Array[float] = [0.0, 0.25, 0.5, 0.75, 1.0]
		var parts: PackedStringArray = PackedStringArray()
		for f in fracs:
			var d: float = f * _total_length_m
			var s: Dictionary = _sample_pose(d)
			var pos := Vector3(float(s["x"]), float(s["y"]), float(s["z"]))
			var fwd := Vector3(float(s["forward_x"]), 0.0, float(s["forward_z"]))
			if fwd.length_squared() < 1e-6:
				fwd = Vector3.FORWARD
			fwd = fwd.normalized()
			var right: Vector3 = fwd.cross(Vector3.UP).normalized()
			var lh: float = _sample_terrain_height_near(pos.x - right.x * 12.0, pos.z - right.z * 12.0, d)
			var rh: float = _sample_terrain_height_near(pos.x + right.x * 12.0, pos.z + right.z * 12.0, d)
			parts.append(
				str(int(round(f * 100.0))) + "%(y=" + ("%.1f" % pos.y)
				+ " L=" + ("%+.1f" % (lh - pos.y))
				+ " R=" + ("%+.1f" % (rh - pos.y)) + ")"
			)
		_safe_log("INFO", "DIAG", "Corridor +/-12m deltas: " + " ".join(parts))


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
	if raw.size() < 28:
		return {"error": "srht_short_header=" + str(raw.size())}
	var magic: String = raw.slice(0, 4).get_string_from_ascii()
	if magic != "SRHT":
		return {"error": "srht_bad_magic=" + magic}
	var buf := StreamPeerBuffer.new()
	buf.data_array = raw
	buf.big_endian = false
	buf.seek(4)
	var ver: int = buf.get_u32()
	if ver != 1:
		return {"error": "srht_bad_version=" + str(ver)}
	var width: int = buf.get_u32()
	var height: int = buf.get_u32()
	var cell_size: float = buf.get_float()
	var origin_x: float = buf.get_float()
	var origin_z: float = buf.get_float()
	var count: int = width * height
	var expected: int = 28 + count * 4
	if width < 2 or height < 2 or raw.size() < expected:
		return {"error": "srht_truncated got=" + str(raw.size()) + " expected=" + str(expected)}
	var heights := PackedFloat32Array()
	heights.resize(count)
	for i in range(count):
		heights[i] = buf.get_float()
	return {"width": width, "height": height, "cell_size": cell_size, "origin_x": origin_x, "origin_z": origin_z, "heights": heights}


func _setup_environment() -> void:
	var base_env: Environment = preload(ENV_PRESET_PATH)
	var env: Environment = base_env.duplicate(false) as Environment
	if env == null:
		env = base_env

	# Golden-hour key light aligned with the pre-baked sunset panorama sun direction (basis.z = (0.877, 0.216, 0.428)).
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-12.5, 64.0, 0.0)
	sun.light_color = Color("#FFBE84")
	sun.light_energy = 1.18
	sun.light_indirect_energy = 0.58
	sun.shadow_enabled = true
	sun.shadow_bias = 0.10
	sun.shadow_normal_bias = 2.2
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.25
	sun.directional_shadow_max_distance = 120.0
	sun.directional_shadow_fade_start = 0.80
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_pancake_size = 20.0
	add_child(sun)

	# Gentle warm atmospheric haze keeps mid/far mountain slopes rich and silhouettes crisp.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color("#D89A72")
	env.fog_light_energy = 0.62
	env.fog_sun_scatter = 0.12
	env.fog_density = 0.42
	env.fog_sky_affect = 0.0
	env.fog_depth_begin = 220.0
	env.fog_depth_end = 1350.0
	env.fog_depth_curve = 1.45
	env.glow_intensity = 0.18
	env.glow_bloom = 0.04

	var sky_status: String = "procedural_fallback"
	if _sky_panorama != null:
		var pano_mat := PanoramaSkyMaterial.new()
		pano_mat.panorama = _sky_panorama
		pano_mat.energy_multiplier = 0.92
		pano_mat.filter = true

		var custom_sky := Sky.new()
		custom_sky.sky_material = pano_mat
		custom_sky.radiance_size = Sky.RADIANCE_SIZE_128
		env.sky = custom_sky
		sky_status = "panorama"
	elif env.sky == null:
		var fallback_mat := ProceduralSkyMaterial.new()
		fallback_mat.sky_top_color = Color("#2A3B6E")
		fallback_mat.sky_horizon_color = Color("#EB9D68")
		fallback_mat.ground_bottom_color = Color("#152B4C")
		fallback_mat.ground_horizon_color = Color("#EB9D68")
		fallback_mat.sky_energy_multiplier = 0.90
		var fallback_sky := Sky.new()
		fallback_sky.sky_material = fallback_mat
		fallback_sky.radiance_size = Sky.RADIANCE_SIZE_128
		env.sky = fallback_sky

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	_safe_log(
		"INFO",
		"LOOKDEV",
		"Env: sky=" + sky_status
		+ " pano_src=" + _sky_panorama_source
		+ " tonemap=" + str(env.tonemap_mode)
		+ " exp=" + ("%.2f" % env.tonemap_exposure)
		+ " glow=" + str(env.glow_enabled)
		+ " bloom=" + ("%.2f" % env.glow_bloom)
		+ " hdr_thr=" + ("%.2f" % env.glow_hdr_threshold)
		+ " fog_mode=" + str(env.fog_mode)
		+ " fog_begin=" + ("%.0f" % env.fog_depth_begin)
		+ " fog_end=" + ("%.0f" % env.fog_depth_end)
		+ " fog_dens=" + ("%.2f" % env.fog_density)
		+ " fog_sky=" + ("%.2f" % env.fog_sky_affect)
		+ " vol_fog=" + str(env.volumetric_fog_enabled)
		+ " sun_e=" + ("%.2f" % sun.light_energy)
		+ " sun_pitch=" + ("%.1f" % sun.rotation_degrees.x)
		+ " sun_yaw=" + ("%.1f" % sun.rotation_degrees.y)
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
	_ocean_mesh.position = Vector3(520.0, OCEAN_LEVEL_Y, -350.0)
	_ocean_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ocean_mesh)


func _build_terrain_mesh() -> void:
	var final_mesh: Mesh = null
	var vert_count: int = 0
	var tri_count: int = 0
	var build_mode: String = "procedural"

	if not _terrain_grid.is_empty():
		# Fast indexed ArrayMesh with pre-sized packed arrays & analytic normals (~6x fewer verts
		# than unindexed SurfaceTool and zero per-vertex road-distance lookups when mask tex exists).
		var w: int = int(_terrain_grid["width"])
		var h: int = int(_terrain_grid["height"])
		var cell: float = float(_terrain_grid["cell_size"])
		var ox: float = float(_terrain_grid["origin_x"])
		var oz: float = float(_terrain_grid["origin_z"])
		var heights: PackedFloat32Array = _terrain_grid["heights"]
		var has_mask_tex: bool = (_terrain_mask_tex != null and not _terrain_bounds.is_empty())
		var v_count: int = w * h
		var q_count: int = (w - 1) * (h - 1)

		var verts := PackedVector3Array()
		verts.resize(v_count)
		var normals := PackedVector3Array()
		normals.resize(v_count)
		var attrs := PackedColorArray()
		if not has_mask_tex:
			attrs.resize(v_count)

		for r in range(h):
			var row_off: int = r * w
			var r_up: int = maxi(0, r - 1) * w
			var r_dn: int = mini(h - 1, r + 1) * w
			var inv_dz: float = 1.0 / (maxf(float(mini(h - 1, r + 1) - maxi(0, r - 1)), 1.0) * cell)
			var gz: float = oz + float(r) * cell
			for c in range(w):
				var idx: int = row_off + c
				var c_l: int = maxi(0, c - 1)
				var c_r: int = mini(w - 1, c + 1)
				var inv_dx: float = 1.0 / (maxf(float(c_r - c_l), 1.0) * cell)
				var gx: float = ox + float(c) * cell
				var vy: float = heights[idx]
				verts[idx] = Vector3(gx, vy, gz)

				var dhx: float = (heights[row_off + c_r] - heights[row_off + c_l]) * inv_dx
				var dhz: float = (heights[r_dn + c] - heights[r_up + c]) * inv_dz
				var inv_len: float = 1.0 / sqrt(dhx * dhx + 1.0 + dhz * dhz)
				normals[idx] = Vector3(-dhx * inv_len, inv_len, -dhz * inv_len)

				if not has_mask_tex:
					var dist_road: float = _approx_dist_to_road(gx, gz)
					var shoulder_m: float = 1.0 - _smoothstep01((dist_road - ROAD_HALF_W) / 8.5)
					var slope_m: float = _smoothstep01(((1.0 - inv_len) - 0.10) / 0.28)
					var coast_m: float = 1.0 - _smoothstep01((vy - 0.4) / 4.8)
					attrs[idx] = Color(shoulder_m, slope_m, coast_m, 1.0)

		var indices := PackedInt32Array()
		indices.resize(q_count * 6)
		var k: int = 0
		for r in range(h - 1):
			var row0: int = r * w
			var row1: int = (r + 1) * w
			for c in range(w - 1):
				var i00: int = row0 + c
				var i10: int = i00 + 1
				var i01: int = row1 + c
				var i11: int = i01 + 1
				# Clockwise winding yields +Y outward normals: (i01, i00, i10) and (i01, i10, i11).
				indices[k] = i01
				indices[k + 1] = i00
				indices[k + 2] = i10
				indices[k + 3] = i01
				indices[k + 4] = i10
				indices[k + 5] = i11
				k += 6

		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = indices
		if not has_mask_tex:
			arrays[Mesh.ARRAY_COLOR] = attrs

		var arr_mesh := ArrayMesh.new()
		arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		final_mesh = arr_mesh
		vert_count = v_count
		tri_count = q_count * 2
		build_mode = "indexed_mask" if has_mask_tex else "indexed_vcol"
	else:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var quads: int = 0
		# Inner terrain vertices sit strictly below the road deck and shoulder apron (y = -0.55 m)
		# out to ±5.95 m so zero terrain ever pokes through or z-fights along curves.
		var left_offsets: Array[float] = [
			-(ROAD_HALF_W - 1.5), -(ROAD_HALF_W + 0.95), -8.0, -11.0, -14.8, -19.5,
			-26.0, -34.5, -45.5, -59.5, -77.5, -97.5
		]
		var right_offsets: Array[float] = [
			ROAD_HALF_W - 1.5, ROAD_HALF_W + 0.95, 8.2, 11.0, 14.8, 19.5,
			26.0, 34.5, 45.5, 59.5, 83.5
		]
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
				var dy0a: float = _coastal_profile_dy(lo0, da)
				var dy1a: float = _coastal_profile_dy(lo1, da)
				var dy0b: float = _coastal_profile_dy(lo0, db)
				var dy1b: float = _coastal_profile_dy(lo1, db)
				var p00: Vector3 = a + right * lo1 + Vector3(0.0, dy1a, 0.0)
				var p10: Vector3 = a + right * lo0 + Vector3(0.0, dy0a, 0.0)
				var p01: Vector3 = b + right * lo1 + Vector3(0.0, dy1b, 0.0)
				var p11: Vector3 = b + right * lo0 + Vector3(0.0, dy0b, 0.0)
				var span: float = maxf(absf(lo1 - lo0), 0.1)
				var c00: Color = _fallback_attr(lo1, p00.y, absf(dy1a - dy0a) / span)
				var c10: Color = _fallback_attr(lo0, p10.y, absf(dy1a - dy0a) / span)
				var c01: Color = _fallback_attr(lo1, p01.y, absf(dy1b - dy0b) / span)
				var c11: Color = _fallback_attr(lo0, p11.y, absf(dy1b - dy0b) / span)
				_emit_terrain_quad_attr(st, p00, p10, p01, p11, c00, c10, c01, c11)
				quads += 1

			for s_idx in range(right_offsets.size() - 1):
				var ro0: float = right_offsets[s_idx]
				var ro1: float = right_offsets[s_idx + 1]
				var dy0a: float = _coastal_profile_dy(ro0, da)
				var dy1a: float = _coastal_profile_dy(ro1, da)
				var dy0b: float = _coastal_profile_dy(ro0, db)
				var dy1b: float = _coastal_profile_dy(ro1, db)
				var p00: Vector3 = a + right * ro0 + Vector3(0.0, dy0a, 0.0)
				var p10: Vector3 = a + right * ro1 + Vector3(0.0, dy1a, 0.0)
				var p01: Vector3 = b + right * ro0 + Vector3(0.0, dy0b, 0.0)
				var p11: Vector3 = b + right * ro1 + Vector3(0.0, dy1b, 0.0)
				var span: float = maxf(absf(ro1 - ro0), 0.1)
				var c00: Color = _fallback_attr(ro0, p00.y, absf(dy1a - dy0a) / span)
				var c10: Color = _fallback_attr(ro1, p10.y, absf(dy1a - dy0a) / span)
				var c01: Color = _fallback_attr(ro0, p01.y, absf(dy1b - dy0b) / span)
				var c11: Color = _fallback_attr(ro1, p11.y, absf(dy1b - dy0b) / span)
				_emit_terrain_quad_attr(st, p00, p10, p01, p11, c00, c10, c01, c11)
				quads += 1

		if quads == 0:
			return
		st.generate_normals()
		final_mesh = st.commit()
		vert_count = quads * 6
		tri_count = quads * 2

	if final_mesh == null:
		return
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
	mesh_inst.mesh = final_mesh
	mesh_inst.material_override = mat
	add_child(mesh_inst)
	_safe_log("INFO", "PERF", "terrain_geom mode=" + build_mode + " verts=" + str(vert_count) + " tris=" + str(tri_count))


func _fallback_attr(lat_offset: float, world_y: float, raw_slope: float) -> Color:
	var dist_edge: float = maxf(0.0, absf(lat_offset) - ROAD_HALF_W)
	var shoulder_m: float = 1.0 - _smoothstep01(dist_edge / 5.5)
	var slope_m: float = _smoothstep01((raw_slope - 0.18) / 0.42)
	var coast_m: float = 1.0 - _smoothstep01((world_y - 0.4) / 4.8)
	return Color(shoulder_m, slope_m, coast_m, 1.0)


func _smoothstep01(x: float) -> float:
	var t: float = clampf(x, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _approx_dist_to_road(wx: float, wz: float) -> float:
	if _wp_pos_arr.size() < 2:
		return 999.0
	return _min_distance_to_road_xz(Vector3(wx, 0.0, wz), 64.0)


func _coastal_profile_dy(lat_offset: float, dist_m: float) -> float:
	if absf(lat_offset) <= ROAD_HALF_W + 0.96:
		return -0.55
	if lat_offset < 0.0:
		# Terraced Mediterranean limestone crags with rocky ledges & natural relief along distance.
		var inland: float = maxf(0.0, -lat_offset - (ROAD_HALF_W + 0.96))
		var fade_in: float = clampf(inland / 10.0, 0.0, 1.0)
		var broad_drift: float = (sin(dist_m * 0.017) * 2.8 + cos(dist_m * 0.0085 + inland * 0.032) * 3.4) * fade_in
		var crag_shelf: float = (sin(inland * 0.23 + dist_m * 0.029) * 1.15 + cos(inland * 0.11 - dist_m * 0.015) * 1.65) * fade_in
		var base_rise: float = pow(inland * 0.118, 1.16) * 3.4
		return -0.42 + maxf(0.0, base_rise + broad_drift + crag_shelf)
	# Multi-tier coastal shelf (rocky verge -> limestone ledge -> cove beach -> seabed drop).
	var sea_out: float = maxf(0.0, lat_offset - (ROAD_HALF_W + 0.96))
	var verge_roll: float = (sin(dist_m * 0.014) * 0.34 + cos(dist_m * 0.031 + sea_out * 0.09) * 0.26) * clampf(sea_out / 10.0, 0.0, 1.0)
	var shelf_drop: float = 0.0
	if sea_out <= 8.0:
		shelf_drop = -sea_out * 0.11
	elif sea_out <= 20.0:
		shelf_drop = -0.88 - (sea_out - 8.0) * 0.22
	else:
		shelf_drop = -3.52 - (sea_out - 20.0) * 0.19
	return -0.58 + shelf_drop + verge_roll


func _emit_terrain_quad_attr(
	st: SurfaceTool,
	p00: Vector3,
	p10: Vector3,
	p01: Vector3,
	p11: Vector3,
	c00: Color,
	c10: Color,
	c01: Color,
	c11: Color
) -> void:
	# Clockwise front-face winding in Godot right-handed coords yields +Y outward normals
	# when p00=near-left, p10=near-right, p01=far-left, p11=far-right.
	var verts: Array[Vector3] = [p00, p01, p11, p00, p11, p10]
	var cols: Array[Color] = [c00, c01, c11, c00, c11, c10]
	for idx in range(verts.size()):
		st.set_color(cols[idx])
		st.add_vertex(verts[idx])


func _build_presentation_road_samples() -> Array[Dictionary]:
	# Presentation-only Curve3D pass smooths sharp hairpin kinks for the visual road mesh
	# without altering solride_core spline waypoints or rider physics.
	var samples: Array[Dictionary] = []
	var n: int = _waypoints.size()
	if n < 2:
		return samples

	var curve := Curve3D.new()
	for i in range(n):
		var p: Vector3 = _wp_pos(_waypoints[i])
		var p_prev: Vector3 = _wp_pos(_waypoints[maxi(0, i - 1)])
		var p_next: Vector3 = _wp_pos(_waypoints[mini(n - 1, i + 1)])
		var tangent: Vector3 = (p_next - p_prev) * 0.16
		var in_handle: Vector3 = -tangent if i > 0 else Vector3.ZERO
		var out_handle: Vector3 = tangent if i < n - 1 else Vector3.ZERO
		curve.add_point(p, in_handle, out_handle)

	var cum_dist: float = 0.0
	var last_pos: Vector3 = _wp_pos(_waypoints[0])
	samples.append({"pos": last_pos, "dist": 0.0})

	for i in range(n - 1):
		var p0: Vector3 = _wp_pos(_waypoints[i])
		var p1: Vector3 = _wp_pos(_waypoints[i + 1])
		var d_next: Vector3 = p1 - p0
		d_next.y = 0.0
		var sub_steps: int = 1
		if i > 0 and d_next.length_squared() > 1e-4:
			var p_prev: Vector3 = _wp_pos(_waypoints[i - 1])
			var d_prev: Vector3 = p0 - p_prev
			d_prev.y = 0.0
			if d_prev.length_squared() > 1e-4:
				var turn_dot: float = d_prev.normalized().dot(d_next.normalized())
				if turn_dot < 0.965:
					sub_steps = 4
				elif turn_dot < 0.985:
					sub_steps = 3
				elif turn_dot < 0.996:
					sub_steps = 2
		for s in range(1, sub_steps + 1):
			var t: float = float(s) / float(sub_steps)
			var sp: Vector3 = curve.sample(i, t) if sub_steps > 1 else p1
			cum_dist += sp.distance_to(last_pos)
			last_pos = sp
			samples.append({"pos": sp, "dist": cum_dist})
	return samples


func _build_mitered_road_frames(samples: Array[Dictionary]) -> Array[Dictionary]:
	var n: int = samples.size()
	var frames: Array[Dictionary] = []
	if n < 2:
		return frames

	var seg_fwds: Array[Vector3] = []
	var seg_rights: Array[Vector3] = []
	seg_fwds.resize(n - 1)
	seg_rights.resize(n - 1)
	var last_fwd: Vector3 = Vector3.FORWARD
	for i in range(n - 1):
		var a: Vector3 = samples[i]["pos"]
		var b: Vector3 = samples[i + 1]["pos"]
		var d: Vector3 = b - a
		d.y = 0.0
		var fwd: Vector3 = d.normalized() if d.length_squared() > 1e-6 else last_fwd
		last_fwd = fwd
		seg_fwds[i] = fwd
		seg_rights[i] = fwd.cross(Vector3.UP).normalized()

	for i in range(n):
		var p: Vector3 = samples[i]["pos"]
		var dist_m: float = float(samples[i]["dist"])
		var f_prev: Vector3 = seg_fwds[maxi(0, i - 1)]
		var f_next: Vector3 = seg_fwds[mini(n - 2, i)]
		var r_prev: Vector3 = seg_rights[maxi(0, i - 1)]
		var r_next: Vector3 = seg_rights[mini(n - 2, i)]
		var f_avg: Vector3 = f_prev + f_next
		f_avg.y = 0.0
		var fwd: Vector3 = f_avg.normalized() if f_avg.length_squared() > 1e-6 else f_next
		var r_avg: Vector3 = r_prev + r_next
		r_avg.y = 0.0
		var right_miter: Vector3 = r_avg.normalized() if r_avg.length_squared() > 1e-6 else r_next
		var denom: float = maxf(right_miter.dot(r_next), 1.0 / MITER_CLAMP)
		var miter_scale: float = clampf(1.0 / denom, 1.0, MITER_CLAMP)
		frames.append({
			"pos": p,
			"dist": dist_m,
			"fwd": fwd,
			"right_miter": right_miter,
			"miter_scale": miter_scale,
		})
	return frames


func _build_road_ribbon() -> void:
	var samples: Array[Dictionary] = _build_presentation_road_samples()
	_mitered_road_frames = _build_mitered_road_frames(samples)
	var n: int = _mitered_road_frames.size()
	if n < 2:
		return

	# Indexed ArrayMesh shares exact left/right mitered vertices between adjacent quads
	# for watertight corners, zero inside-pinch cracks, continuous UVs, and smooth normals.
	var road_verts := PackedVector3Array()
	road_verts.resize(n * 2)
	var road_uvs := PackedVector2Array()
	road_uvs.resize(n * 2)
	var road_normals := PackedVector3Array()
	road_normals.resize(n * 2)
	var road_indices := PackedInt32Array()
	road_indices.resize((n - 1) * 6)

	for i in range(n):
		var frame: Dictionary = _mitered_road_frames[i]
		var p: Vector3 = frame["pos"]
		var dist_m: float = float(frame["dist"])
		var miter_r: Vector3 = (frame["right_miter"] as Vector3) * float(frame["miter_scale"])
		var p_left: Vector3 = p - miter_r * RIBBON_HALF_W
		var p_right: Vector3 = p + miter_r * RIBBON_HALF_W
		road_verts[i * 2] = p_left
		road_verts[i * 2 + 1] = p_right
		road_uvs[i * 2] = Vector2(0.0, dist_m)
		road_uvs[i * 2 + 1] = Vector2(1.0, dist_m)

		var p_prev: Vector3 = _mitered_road_frames[maxi(0, i - 1)]["pos"]
		var p_next: Vector3 = _mitered_road_frames[mini(n - 1, i + 1)]["pos"]
		var t3: Vector3 = p_next - p_prev
		var r_dir: Vector3 = (frame["right_miter"] as Vector3)
		var smooth_n: Vector3 = r_dir.cross(t3)
		if smooth_n.length_squared() < 1e-6:
			smooth_n = Vector3.UP
		else:
			smooth_n = smooth_n.normalized()
			if smooth_n.y < 0.0:
				smooth_n = -smooth_n
		road_normals[i * 2] = smooth_n
		road_normals[i * 2 + 1] = smooth_n

	var k: int = 0
	for i in range(n - 1):
		var l0: int = i * 2
		var r0: int = l0 + 1
		var l1: int = l0 + 2
		var r1: int = l0 + 3
		# Clockwise front-face winding yields +Y outward normals matching road_normals.
		road_indices[k] = l0
		road_indices[k + 1] = l1
		road_indices[k + 2] = r1
		road_indices[k + 3] = l0
		road_indices[k + 4] = r1
		road_indices[k + 5] = r0
		k += 6

	var road_arrays: Array = []
	road_arrays.resize(Mesh.ARRAY_MAX)
	road_arrays[Mesh.ARRAY_VERTEX] = road_verts
	road_arrays[Mesh.ARRAY_NORMAL] = road_normals
	road_arrays[Mesh.ARRAY_TEX_UV] = road_uvs
	road_arrays[Mesh.ARRAY_INDEX] = road_indices
	var road_mesh := ArrayMesh.new()
	road_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, road_arrays)

	var mat := ShaderMaterial.new()
	mat.shader = _road_shader if _road_shader != null else preload(ROAD_SHADER_PATH)
	if mat.shader != null and mat.shader.resource_path.ends_with("road_surface.gdshader"):
		mat.set_shader_parameter("road_half_width_m", ROAD_HALF_W)
		mat.set_shader_parameter("ribbon_half_width_m", RIBBON_HALF_W)
	var road := MeshInstance3D.new()
	road.name = "RoadRibbon"
	road.mesh = road_mesh
	road.material_override = mat
	# Receive shadows from cyclist, walls, and trees without self-shadowing acne on flat tarmac.
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(road)

	# Shoulders & deep dynamic skirts share the exact same clamped mitered vertex frames.
	var shoulder_st := SurfaceTool.new()
	shoulder_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gravel_top := Color("#AB9C82")
	var gravel_outer := Color("#887C68")
	var skirt_dark := Color("#655B4C")
	var under_off: float = ROAD_HALF_W + 0.15
	var edge_off: float = RIBBON_HALF_W + 0.03
	var mid_off: float = ROAD_HALF_W + 1.65
	var out_off: float = ROAD_HALF_W + 3.60
	var y_under := Vector3(0.0, -0.045, 0.0)
	var y_edge := Vector3(0.0, -0.02, 0.0)
	var y_mid := Vector3(0.0, -0.10, 0.0)
	var y_out := Vector3(0.0, -0.68, 0.0)

	for i in range(n - 1):
		var fa: Dictionary = _mitered_road_frames[i]
		var fb: Dictionary = _mitered_road_frames[i + 1]
		var a: Vector3 = fa["pos"]
		var b: Vector3 = fb["pos"]
		var dist_a: float = float(fa["dist"])
		var dist_b: float = float(fb["dist"])
		var miter_ra: Vector3 = (fa["right_miter"] as Vector3) * float(fa["miter_scale"])
		var miter_rb: Vector3 = (fb["right_miter"] as Vector3) * float(fb["miter_scale"])
		var seg_fwd: Vector3 = b - a
		seg_fwd.y = 0.0
		if seg_fwd.length_squared() < 1e-6:
			continue
		var right: Vector3 = seg_fwd.normalized().cross(Vector3.UP).normalized()

		var la_out_pt: Vector3 = a - miter_ra * out_off
		var lb_out_pt: Vector3 = b - miter_rb * out_off
		var ra_out_pt: Vector3 = a + miter_ra * out_off
		var rb_out_pt: Vector3 = b + miter_rb * out_off
		var la_t: float = _sample_terrain_height_near(la_out_pt.x, la_out_pt.z, dist_a)
		var lb_t: float = _sample_terrain_height_near(lb_out_pt.x, lb_out_pt.z, dist_b)
		var ra_t: float = _sample_terrain_height_near(ra_out_pt.x, ra_out_pt.z, dist_a)
		var rb_t: float = _sample_terrain_height_near(rb_out_pt.x, rb_out_pt.z, dist_b)
		var la_drop_y: float = minf(a.y - 6.0, la_t - 2.0) if la_t > -9000.0 else (a.y - 6.0)
		var lb_drop_y: float = minf(b.y - 6.0, lb_t - 2.0) if lb_t > -9000.0 else (b.y - 6.0)
		var ra_drop_y: float = minf(a.y - 6.0, ra_t - 2.0) if ra_t > -9000.0 else (a.y - 6.0)
		var rb_drop_y: float = minf(b.y - 6.0, rb_t - 2.0) if rb_t > -9000.0 else (b.y - 6.0)

		var a_l_under: Vector3 = a - miter_ra * under_off + y_under
		var b_l_under: Vector3 = b - miter_rb * under_off + y_under
		var a_l_edge: Vector3 = a - miter_ra * edge_off + y_edge
		var b_l_edge: Vector3 = b - miter_rb * edge_off + y_edge
		var a_l_mid: Vector3 = a - miter_ra * mid_off + y_mid
		var b_l_mid: Vector3 = b - miter_rb * mid_off + y_mid
		var a_l_out: Vector3 = la_out_pt + y_out
		var b_l_out: Vector3 = lb_out_pt + y_out
		var a_l_edge_bot := Vector3(a_l_edge.x, la_drop_y, a_l_edge.z)
		var b_l_edge_bot := Vector3(b_l_edge.x, lb_drop_y, b_l_edge.z)
		var a_l_out_bot := Vector3(a_l_out.x, la_drop_y, a_l_out.z)
		var b_l_out_bot := Vector3(b_l_out.x, lb_drop_y, b_l_out.z)

		var a_r_under: Vector3 = a + miter_ra * under_off + y_under
		var b_r_under: Vector3 = b + miter_rb * under_off + y_under
		var a_r_edge: Vector3 = a + miter_ra * edge_off + y_edge
		var b_r_edge: Vector3 = b + miter_rb * edge_off + y_edge
		var a_r_mid: Vector3 = a + miter_ra * mid_off + y_mid
		var b_r_mid: Vector3 = b + miter_rb * mid_off + y_mid
		var a_r_out: Vector3 = ra_out_pt + y_out
		var b_r_out: Vector3 = rb_out_pt + y_out
		var a_r_edge_bot := Vector3(a_r_edge.x, ra_drop_y, a_r_edge.z)
		var b_r_edge_bot := Vector3(b_r_edge.x, rb_drop_y, b_r_edge.z)
		var a_r_out_bot := Vector3(a_r_out.x, ra_drop_y, a_r_out.z)
		var b_r_out_bot := Vector3(b_r_out.x, rb_drop_y, b_r_out.z)

		# Left inland apron + deep downward skirt (outward normal points -right)
		_emit_colored_quad(shoulder_st, a_l_edge, a_l_under, b_l_edge, b_l_under, gravel_top)
		_emit_colored_quad(shoulder_st, a_l_mid, a_l_edge, b_l_mid, b_l_edge, gravel_top)
		_emit_colored_quad(shoulder_st, a_l_out, a_l_mid, b_l_out, b_l_mid, gravel_outer)
		_emit_colored_quad_oriented(shoulder_st, a_l_edge_bot, b_l_edge_bot, a_l_edge, b_l_edge, -right, skirt_dark)
		_emit_colored_quad_oriented(shoulder_st, a_l_out_bot, b_l_out_bot, a_l_out, b_l_out, -right, skirt_dark)
		# Right coastal apron + deep downward skirt (outward normal points +right)
		_emit_colored_quad(shoulder_st, a_r_under, a_r_edge, b_r_under, b_r_edge, gravel_top)
		_emit_colored_quad(shoulder_st, a_r_edge, a_r_mid, b_r_edge, b_r_mid, gravel_top)
		_emit_colored_quad(shoulder_st, a_r_mid, a_r_out, b_r_mid, b_r_out, gravel_outer)
		_emit_colored_quad_oriented(shoulder_st, a_r_edge_bot, b_r_edge_bot, a_r_edge, b_r_edge, right, skirt_dark)
		_emit_colored_quad_oriented(shoulder_st, a_r_out_bot, b_r_out_bot, a_r_out, b_r_out, right, skirt_dark)

	shoulder_st.generate_normals()
	var shoulders := MeshInstance3D.new()
	shoulders.name = "RoadShoulders"
	shoulders.mesh = shoulder_st.commit()
	shoulders.material_override = _shoulder_mat
	# Disable self-shadow casting on the flush curb apron so it never casts sawtooth edges on tarmac.
	shoulders.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shoulders)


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


func _build_tunnels() -> void:
	_tunnel_spans.clear()
	var tunnels_var: Variant = _sector_world.get("tunnels", [])
	var raw_tunnels: Array = tunnels_var as Array if tunnels_var is Array else []
	if raw_tunnels.is_empty():
		return
	var builder := TunnelBuilder.new()
	builder.name = "TunnelVaultsRoot"
	add_child(builder)
	_tunnel_spans = builder.build(raw_tunnels, _total_length_m, Callable(self, "_sample_pose"))
	_safe_log("INFO", "RIDE", "Tunnels built: count=" + str(_tunnel_spans.size()))


func _is_in_tunnel(dist_m: float) -> bool:
	for span in _tunnel_spans:
		if dist_m >= span.x and dist_m <= span.y:
			return true
	return false


func _build_road_edge_kit() -> void:
	var kit := RoadEdgeKit.new()
	kit.name = "RoadEdgeKit"
	add_child(kit)
	var barriers_var: Variant = _sector_world.get("barriers", [])
	var osm_barriers: Array = barriers_var as Array if barriers_var is Array else []
	var edge_stats: Dictionary = kit.build(
		_waypoints,
		_total_length_m,
		Callable(self, "_sample_pose"),
		Callable(self, "_sample_terrain_height_near"),
		osm_barriers,
		_tunnel_spans,
		_mitered_road_frames,
		Callable(self, "_min_distance_to_other_road_xz")
	)
	_safe_log(
		"INFO",
		"RIDE",
		"RoadEdgeKit: retaining_segs=" + str(int(edge_stats.get("retaining_segs", 0)))
		+ " guardrail_segs=" + str(int(edge_stats.get("guardrail_segs", 0)))
		+ " open_segs=" + str(int(edge_stats.get("open_segs", 0)))
		+ " walls_clipped=" + str(int(edge_stats.get("walls_clipped", 0)))
		+ " bollards_clipped=" + str(int(edge_stats.get("bollards_clipped", 0)))
	)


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
		_plugin_resolver,
		Callable(self, "_min_distance_to_road_xz"),
		ROAD_CLEARANCE_M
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
		_plugin_resolver,
		Callable(self, "_min_distance_to_road_xz"),
		ROAD_CLEARANCE_M
	)


func _build_sector_world_features() -> Dictionary:
	if _sector_world.is_empty():
		return {"buildings": 0, "buildings_culled": 0, "cull_road": 0, "cull_size": 0, "cull_terrain": 0, "barriers": 0, "barriers_culled": 0}
	var builder := SectorWorldBuilder.new()
	builder.name = "SectorWorldFeatures"
	add_child(builder)
	return builder.build(
		_sector_world,
		Callable(self, "_sample_terrain_height"),
		_plugin_resolver,
		Callable(self, "_approx_dist_to_road"),
		ROAD_CLEARANCE_M
	)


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

	var raw_yaw: float = atan2(-flat_dir.x, -flat_dir.z)
	var rider_yaw_alpha: float = 1.0 if (snap or not _rider_initialized) else (1.0 - exp(-RIDER_YAW_DAMPING * delta))
	if snap or not _rider_initialized:
		_rider_yaw_smooth = raw_yaw
		_rider_initialized = true
	else:
		_rider_yaw_smooth = lerp_angle(_rider_yaw_smooth, raw_yaw, rider_yaw_alpha)

	var rider_dir := Vector3(-sin(_rider_yaw_smooth), 0.0, -cos(_rider_yaw_smooth))
	var rider_right: Vector3 = rider_dir.cross(Vector3.UP).normalized()
	var rider_pos: Vector3 = pos + rider_right * RIGHT_LANE_OFFSET_M
	_cyclist.look_at_from_position(rider_pos, rider_pos + rider_dir, Vector3.UP)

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
		_ocean_mesh.position = Vector3(pos.x + 560.0, OCEAN_LEVEL_Y, pos.z - 220.0)
	if _ocean_mat != null:
		_ocean_mat.set_shader_parameter("coast_x_ref", pos.x + 26.0)

	# Frame-rate-independent exponential damping decoupled for yaw, position, and look-at target.
	var cam_yaw_alpha: float = 1.0 if (snap or not _cam_initialized) else (1.0 - exp(-CAM_YAW_DAMPING * delta))
	var cam_pos_alpha: float = 1.0 if (snap or not _cam_initialized) else (1.0 - exp(-CAM_POS_DAMPING * delta))
	var cam_look_alpha: float = 1.0 if (snap or not _cam_initialized) else (1.0 - exp(-CAM_LOOK_DAMPING * delta))

	if snap or not _cam_initialized:
		_cam_yaw_smooth = raw_yaw
	else:
		_cam_yaw_smooth = lerp_angle(_cam_yaw_smooth, raw_yaw, cam_yaw_alpha)

	var cam_fwd := Vector3(-sin(_cam_yaw_smooth), 0.0, -cos(_cam_yaw_smooth))
	var cam_right: Vector3 = cam_fwd.cross(Vector3.UP).normalized()
	# Track the rider's right-hand lane smoothly with subtle inside-corner look bias.
	var desired_lat: float = clampf(curvature * 1.4, -0.32, 0.32)
	_cam_lat_smooth = desired_lat if (snap or not _cam_initialized) else lerpf(_cam_lat_smooth, desired_lat, cam_pos_alpha)
	var desired_pitch: float = clampf(grade * 0.02, -0.22, 0.28)
	_cam_pitch_smooth = desired_pitch if (snap or not _cam_initialized) else lerpf(_cam_pitch_smooth, desired_pitch, cam_pos_alpha)

	var in_tunnel: bool = _is_in_tunnel(_distance_m)
	var cam_lat_clamped: float = clampf(_cam_lat_smooth, -0.28, 0.28) if in_tunnel else _cam_lat_smooth
	var desired_pos: Vector3 = rider_pos - cam_fwd * CAM_FOLLOW_DISTANCE_M + cam_right * cam_lat_clamped + Vector3(0.0, CAM_FOLLOW_HEIGHT_M + _cam_pitch_smooth, 0.0)
	if in_tunnel:
		desired_pos.y = clampf(desired_pos.y, rider_pos.y + 1.15, rider_pos.y + 2.8)
	else:
		var min_ground: float = maxf(rider_pos.y + 1.10, _sample_terrain_height(desired_pos.x, desired_pos.z) + 0.85)
		if desired_pos.y < min_ground:
			desired_pos.y = min_ground

	var look_ahead_s: Dictionary = _sample_pose(minf(_distance_m + CAM_LOOK_AHEAD_M, _total_length_m))
	var look_ahead_pos := Vector3(float(look_ahead_s["x"]), float(look_ahead_s["y"]), float(look_ahead_s["z"]))
	var ahead_flat := Vector3(float(look_ahead_s["forward_x"]), 0.0, float(look_ahead_s["forward_z"]))
	var ahead_dir: Vector3 = ahead_flat.normalized() if ahead_flat.length_squared() > 1e-6 else cam_fwd
	var ahead_right: Vector3 = ahead_dir.cross(Vector3.UP).normalized()
	var look_ahead_lane_pos: Vector3 = look_ahead_pos + ahead_right * RIGHT_LANE_OFFSET_M
	var desired_look: Vector3 = look_ahead_lane_pos + Vector3(0.0, CAM_LOOK_HEIGHT_OFFSET_M - _cam_pitch_smooth * 0.25, 0.0)

	if snap or not _cam_initialized:
		_cam_smooth_pos = desired_pos
		_cam_smooth_look = desired_look
		_cam_initialized = true
	else:
		_cam_smooth_pos = _cam_smooth_pos.lerp(desired_pos, cam_pos_alpha)
		_cam_smooth_look = _cam_smooth_look.lerp(desired_look, cam_look_alpha)

	if not _cam_smooth_pos.is_equal_approx(_cam_smooth_look):
		_camera.look_at_from_position(_cam_smooth_pos, _cam_smooth_look, Vector3.UP)
	else:
		_camera.global_position = _cam_smooth_pos
	var speed_t: float = clampf((_speed_kmh - MIN_SPEED_KMH) / (MAX_SPEED_KMH - MIN_SPEED_KMH), 0.0, 1.0)
	_camera.fov = lerpf(_camera.fov, lerpf(BASE_FOV_DEG, MAX_FOV_DEG, speed_t), cam_pos_alpha)

	if _hud != null:
		_hud.update_telemetry(_speed_kmh, _distance_m, grade, pos.y)


func _sample_pose(dist_m: float) -> Dictionary:
	if _core != null and _core.has_method("sample_road_spline"):
		var core_sample: Dictionary = _core.call("sample_road_spline", dist_m)
		if bool(core_sample.get("loaded", false)):
			var y_safe: float = maxf(float(core_sample.get("y", 4.5)), 4.5) if not _is_real_sector else float(core_sample.get("y", 0.0))
			core_sample["y"] = y_safe
			return core_sample
	var n: int = _waypoints.size()
	if n < 2:
		return {"x": 0.0, "y": 4.5, "z": 0.0, "forward_x": 0.0, "forward_y": 0.0, "forward_z": -1.0, "grade_pct": 0.0}
	var clamped: float = clampf(dist_m, 0.0, _total_length_m)
	var idx: int = _find_seg_for_distance(clamped)
	var a: Dictionary = _waypoints[idx]
	var b: Dictionary = _waypoints[idx + 1]
	var d1: float = float(a["distance_m"])
	var d2: float = float(b["distance_m"])
	var h: float = maxf(d2 - d1, 1e-6)
	var u: float = clampf((clamped - d1) / h, 0.0, 1.0)
	var u2: float = u * u
	var u3: float = u2 * u

	var p1: Vector3 = _wp_pos(a)
	var p2: Vector3 = _wp_pos(b)
	var m1: Vector3 = _wp_tangent_at(idx) * h
	var m2: Vector3 = _wp_tangent_at(idx + 1) * h

	var h00: float = 2.0 * u3 - 3.0 * u2 + 1.0
	var h10: float = u3 - 2.0 * u2 + u
	var h01: float = -2.0 * u3 + 3.0 * u2
	var h11: float = u3 - u2
	var pos: Vector3 = p1 * h00 + m1 * h10 + p2 * h01 + m2 * h11

	var dh00: float = 6.0 * u2 - 6.0 * u
	var dh10: float = 3.0 * u2 - 4.0 * u + 1.0
	var dh01: float = -6.0 * u2 + 6.0 * u
	var dh11: float = 3.0 * u2 - 2.0 * u
	var deriv: Vector3 = p1 * dh00 + m1 * dh10 + p2 * dh01 + m2 * dh11
	var fwd: Vector3 = deriv.normalized() if deriv.length_squared() > 1e-8 else (p2 - p1).normalized()
	if fwd.length_squared() < 1e-6:
		fwd = Vector3.FORWARD
	return {
		"x": pos.x,
		"y": pos.y,
		"z": pos.z,
		"forward_x": fwd.x,
		"forward_y": fwd.y,
		"forward_z": fwd.z,
		"grade_pct": lerpf(float(a.get("grade_pct", 0.0)), float(b.get("grade_pct", 0.0)), u),
	}


func _wp_tangent_at(idx: int) -> Vector3:
	var last: int = _waypoints.size() - 1
	var i0: int = 0 if idx == 0 else (last - 1 if idx >= last else idx - 1)
	var i1: int = 1 if idx == 0 else (last if idx >= last else idx + 1)
	var p0: Vector3 = _wp_pos(_waypoints[i0])
	var p1: Vector3 = _wp_pos(_waypoints[i1])
	var span: float = maxf(float(_waypoints[i1]["distance_m"]) - float(_waypoints[i0]["distance_m"]), 1e-6)
	return (p1 - p0) / span


func _sample_terrain_height(x: float, z: float) -> float:
	return _sample_terrain_height_near(x, z, -1.0)


func _sample_terrain_height_near(x: float, z: float, dist_hint_m: float) -> float:
	if not _terrain_grid.is_empty():
		var w: int = int(_terrain_grid["width"])
		var h: int = int(_terrain_grid["height"])
		var cell: float = maxf(float(_terrain_grid["cell_size"]), 1e-4)
		var ox: float = float(_terrain_grid["origin_x"])
		var oz: float = float(_terrain_grid["origin_z"])
		var heights: PackedFloat32Array = _terrain_grid["heights"]
		var fx: float = clampf((x - ox) / cell, 0.0, float(w - 1))
		var fz: float = clampf((z - oz) / cell, 0.0, float(h - 1))
		var c0: int = mini(int(floor(fx)), maxi(0, w - 2))
		var r0: int = mini(int(floor(fz)), maxi(0, h - 2))
		var tx: float = fx - float(c0)
		var tz: float = fz - float(r0)
		var h00: float = heights[r0 * w + c0]
		var h10: float = heights[r0 * w + c0 + 1]
		var h01: float = heights[(r0 + 1) * w + c0]
		var h11: float = heights[(r0 + 1) * w + c0 + 1]
		return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)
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
	_rider_initialized = false
	_cam_initialized = false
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
