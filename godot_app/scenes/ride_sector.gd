extends Node3D

# Playable grey-box Mallorca sector scene (Sprint 3: US-M18).
# Loads real `res://routes/<route_id>/road_spline.json` + carved `terrain_height.bin` when built by
# `moon run map-pipeline:build-sector`, or falls back honestly to the bundled route elevation
# profile served through `SolRideCore` so Start Ride is always rideable.

const ROAD_WIDTH_M := 7.0
const ROAD_HALF_W := ROAD_WIDTH_M * 0.5
const POST_INTERVAL_M := 50.0
const DEFAULT_SPEED_KMH := 28.0
const MIN_SPEED_KMH := 10.0
const MAX_SPEED_KMH := 60.0
const SPEED_STEP_KMH := 4.0

var _core: Object = null
var _route: Dictionary = {}
var _route_id: String = "coastal_intro"
var _is_demo: bool = true
var _trainer_label: String = "DEMO"
var _is_real_sector: bool = false

var _waypoints: Array[Dictionary] = []
var _total_length_m: float = 0.0
var _terrain_grid: Dictionary = {}

var _distance_m: float = 0.0
var _speed_kmh: float = DEFAULT_SPEED_KMH
var _finished: bool = false

var _rider_root: Node3D
var _camera: Camera3D
var _cam_initialized: bool = false
var _cam_smooth_pos: Vector3 = Vector3.ZERO
var _cam_smooth_look: Vector3 = Vector3.ZERO
var _cam_pitch_smooth: float = 0.0

var _speed_label: Label
var _dist_label: Label
var _grade_label: Label
var _elev_label: Label
var _finish_overlay: Control
var _restart_btn: Button
var _logs_btn: Button
var _end_btn: Button
var _log_modal: DebugLogModal


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#2C5F8A"))
	_route = ProjectSettings.get_meta("solride_active_route", {})
	_route_id = str(_route.get("id", "coastal_intro"))
	_is_demo = bool(ProjectSettings.get_meta("solride_active_is_demo", true))
	_trainer_label = str(ProjectSettings.get_meta("solride_active_trainer_label", "DEMO"))
	var profile_val: Variant = _route.get("elevation_profile", [])
	var profile_pts: int = (profile_val as Array).size() if profile_val is Array else 0
	_safe_log(
		"INFO",
		"RIDE",
		"RideSector._ready route=" + _route_id + " demo=" + str(_is_demo) + " trainer=" + _trainer_label + " profile_pts=" + str(profile_pts)
	)

	if ClassDB.class_exists(&"SolRideCore"):
		_core = ClassDB.instantiate(&"SolRideCore")
		_safe_log(
			"INFO",
			"RIDE",
			"SolRideCore instantiated=" + str(_core != null)
			+ " has_load_spline=" + str(_core != null and _core.has_method("load_road_spline"))
			+ " has_fallback=" + str(_core != null and _core.has_method("load_route_fallback_spline"))
			+ " has_sample=" + str(_core != null and _core.has_method("sample_road_spline"))
		)
		if _core is Node:
			add_child(_core as Node)
	else:
		_safe_log("WARN", "RIDE", "SolRideCore class not registered; using GDScript mirror")

	_load_sector_data()
	_safe_log(
		"INFO",
		"RIDE",
		"Loaded sector: real=" + str(_is_real_sector)
		+ " waypoints=" + str(_waypoints.size())
		+ " length_m=" + ("%.1f" % _total_length_m)
		+ " terrain_loaded=" + str(not _terrain_grid.is_empty())
	)
	_build_hud()
	_setup_environment()
	_build_terrain_mesh()
	_build_road_ribbon()
	_build_distance_markers()
	_build_rider_capsule()
	_build_chase_camera()
	_update_rider_and_camera(0.0, true)
	_safe_log(
		"INFO",
		"RIDE",
		"RideSector setup complete: rider=" + str(_rider_root.position) + " cam=" + str(_camera.global_position)
	)


func _load_sector_data() -> void:
	var spline_path := "res://routes/%s/road_spline.json" % _route_id
	if FileAccess.file_exists(spline_path):
		var file := FileAccess.open(spline_path, FileAccess.READ)
		if file != null:
			var json_text := file.get_as_text()
			var parsed: Variant = JSON.parse_string(json_text)
			if parsed is Array and (parsed as Array).size() >= 2:
				var core_ok := false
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

	var terrain_path := "res://routes/%s/terrain_height.bin" % _route_id
	if FileAccess.file_exists(terrain_path):
		_terrain_grid = _parse_srht_binary(terrain_path)


func _load_fallback_profile() -> void:
	_is_real_sector = false
	if _core != null and _core.has_method("load_route_fallback_spline"):
		_core.call("load_route_fallback_spline", _route_id)
		var len_m := float(_core.call("get_spline_length_m"))
		if len_m > 10.0:
			_total_length_m = len_m
			_waypoints.clear()
			var step_m := 25.0
			var d := 0.0
			while d < len_m:
				var s: Dictionary = _core.call("sample_road_spline", d)
				_waypoints.append({
					"distance_m": float(s.get("distance_m", d)),
					"x": float(s.get("x", 0.0)),
					"y": float(s.get("y", 0.0)),
					"z": float(s.get("z", -d)),
					"grade_pct": float(s.get("grade_pct", 0.0)),
				})
				d += step_m
			var last_s: Dictionary = _core.call("sample_road_spline", len_m)
			_waypoints.append({
				"distance_m": float(last_s.get("distance_m", len_m)),
				"x": float(last_s.get("x", 0.0)),
				"y": float(last_s.get("y", 0.0)),
				"z": float(last_s.get("z", -len_m)),
				"grade_pct": float(last_s.get("grade_pct", 0.0)),
			})
			return

	# Pure GDScript mirror if running in an editor without the compiled GDExtension binary.
	var profile: Array = _route.get("elevation_profile", [])
	_waypoints.clear()
	if profile.size() >= 2:
		var x := 0.0
		var z := 0.0
		for i in range(profile.size()):
			var pt: Dictionary = profile[i]
			var dist := float(pt.get("dist_m", i * 50.0))
			if i > 0:
				var prev: Dictionary = profile[i - 1]
				var ds := maxf(dist - float(prev.get("dist_m", 0.0)), 1.0)
				var heading := sin(dist * 0.0011) * 0.42
				x += sin(heading) * ds
				z -= cos(heading) * ds
			_waypoints.append({
				"distance_m": dist,
				"x": x,
				"y": float(pt.get("elevation_m", 10.0)),
				"z": z,
				"grade_pct": float(pt.get("grade_pct", 0.0)),
			})
		_total_length_m = float(_waypoints[_waypoints.size() - 1]["distance_m"])
	else:
		# Last-resort flat 500 m grey-box test strip if no route metadata was passed.
		for i in range(21):
			var dist: float = float(i) * 25.0
			_waypoints.append({
				"distance_m": dist,
				"x": sin(dist * 0.008) * 14.0,
				"y": 10.0 + sin(dist * 0.012) * 3.0,
				"z": -dist,
				"grade_pct": cos(dist * 0.012) * 3.6,
			})
		_total_length_m = 500.0


func _parse_srht_binary(path: String) -> Dictionary:
	var raw := FileAccess.get_file_as_bytes(path)
	if raw.size() < 28:
		return {}
	if raw.slice(0, 4).get_string_from_ascii() != "SRHT":
		return {}
	var buf := StreamPeerBuffer.new()
	buf.data_array = raw
	buf.big_endian = false
	buf.seek(4)
	var version := buf.get_u32()
	if version != 1:
		return {}
	var width := buf.get_u32()
	var height := buf.get_u32()
	var cell_size := buf.get_float()
	var origin_x := buf.get_float()
	var origin_z := buf.get_float()
	var count := width * height
	if raw.size() < 28 + count * 4:
		return {}
	var heights := PackedFloat32Array()
	heights.resize(count)
	for i in range(count):
		heights[i] = buf.get_float()
	return {
		"width": width,
		"height": height,
		"cell_size": cell_size,
		"origin_x": origin_x,
		"origin_z": origin_z,
		"heights": heights,
	}


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#2C5F8A")
	sky_mat.sky_horizon_color = Color("#E8B99B")
	sky_mat.ground_horizon_color = Color("#C9A68B")
	sky_mat.ground_bottom_color = Color("#5E5A4C")
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.72
	env.fog_enabled = true
	env.fog_light_color = Color("#E4C1A8")
	env.fog_density = 0.0014

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34.0, 42.0, 0.0)
	sun.light_color = Color("#FFF0DA")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)


func _build_terrain_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quads := 0

	if not _terrain_grid.is_empty():
		var w := int(_terrain_grid["width"])
		var h := int(_terrain_grid["height"])
		var cell := float(_terrain_grid["cell_size"])
		var ox := float(_terrain_grid["origin_x"])
		var oz := float(_terrain_grid["origin_z"])
		var heights: PackedFloat32Array = _terrain_grid["heights"]

		for r in range(h - 1):
			for c in range(w - 1):
				var p00 := Vector3(ox + c * cell, heights[r * w + c], oz + r * cell)
				var p10 := Vector3(ox + (c + 1) * cell, heights[r * w + c + 1], oz + r * cell)
				var p01 := Vector3(ox + c * cell, heights[(r + 1) * w + c], oz + (r + 1) * cell)
				var p11 := Vector3(ox + (c + 1) * cell, heights[(r + 1) * w + c + 1], oz + (r + 1) * cell)
				_emit_terrain_quad(st, p00, p10, p01, p11)
				quads += 1
	else:
		# Clean grey-box valley skirt flanking the road when terrain_height.bin is absent.
		var skirt_w := 68.0
		for i in range(_waypoints.size() - 1):
			var a := _wp_pos(_waypoints[i])
			var b := _wp_pos(_waypoints[i + 1])
			var fwd := (b - a)
			fwd.y = 0.0
			if fwd.length_squared() < 1e-6:
				continue
			fwd = fwd.normalized()
			var right := fwd.cross(Vector3.UP).normalized()
			var drop := Vector3(0.0, -0.15, 0.0)
			var bank := Vector3(0.0, -3.5, 0.0)
			var al := a - right * (ROAD_HALF_W + 0.5) + drop
			var ar := a + right * (ROAD_HALF_W + 0.5) + drop
			var bl := b - right * (ROAD_HALF_W + 0.5) + drop
			var br := b + right * (ROAD_HALF_W + 0.5) + drop
			_emit_terrain_quad(st, bl - right * skirt_w + bank, bl, al - right * skirt_w + bank, al)
			_emit_terrain_quad(st, br, br + right * skirt_w + bank, ar, ar + right * skirt_w + bank)
			quads += 2

	if quads == 0:
		_safe_log("WARN", "RIDE", "Terrain mesh skipped: 0 quads generated")
		return

	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "TerrainGreyBox"
	mesh_inst.mesh = st.commit()
	mesh_inst.material_override = mat
	add_child(mesh_inst)
	_safe_log("INFO", "RIDE", "Terrain mesh built: quads=%d" % quads)


func _emit_terrain_quad(
	st: SurfaceTool,
	p00: Vector3,
	p10: Vector3,
	p01: Vector3,
	p11: Vector3
) -> void:
	var verts: Array[Vector3] = [p00, p10, p11, p00, p11, p01]
	for p in verts:
		var t: float = clampf((p.y - 5.0) / 80.0, 0.0, 1.0)
		var col: Color = Color("#7F8C65").lerp(Color("#C2B59B"), t)
		st.set_color(col)
		st.add_vertex(p)


func _build_road_ribbon() -> void:
	if _waypoints.size() < 2:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var stripe_w := 0.16
	var shoulder_w := 0.45

	var quads := 0
	for i in range(_waypoints.size() - 1):
		var a := _wp_pos(_waypoints[i])
		var b := _wp_pos(_waypoints[i + 1])
		var fwd := b - a
		fwd.y = 0.0
		if fwd.length_squared() < 1e-6:
			continue
		fwd = fwd.normalized()
		var right := fwd.cross(Vector3.UP).normalized()

		# Main grey-box asphalt surface
		var asphalt := Color("#3E434D")
		var edge := Color("#D8DDE6")
		_emit_quad(st, a - right * ROAD_HALF_W, a + right * ROAD_HALF_W, b - right * ROAD_HALF_W, b + right * ROAD_HALF_W, asphalt)
		quads += 1
		# Shoulder white edge stripes slightly raised to avoid z-fighting
		var lift := Vector3(0.0, 0.02, 0.0)
		_emit_quad(
			st,
			a - right * (ROAD_HALF_W - shoulder_w) + lift,
			a - right * (ROAD_HALF_W - shoulder_w - stripe_w) + lift,
			b - right * (ROAD_HALF_W - shoulder_w) + lift,
			b - right * (ROAD_HALF_W - shoulder_w - stripe_w) + lift,
			edge
		)
		_emit_quad(
			st,
			a + right * (ROAD_HALF_W - shoulder_w - stripe_w) + lift,
			a + right * (ROAD_HALF_W - shoulder_w) + lift,
			b + right * (ROAD_HALF_W - shoulder_w - stripe_w) + lift,
			b + right * (ROAD_HALF_W - shoulder_w) + lift,
			edge
		)
		# Center dashed line every 25 m for strong speed cue
		var dist_a := float(_waypoints[i].get("distance_m", 0.0))
		if int(floor(dist_a / 12.0)) % 2 == 0:
			_emit_quad(
				st,
				a - right * (stripe_w * 0.6) + lift,
				a + right * (stripe_w * 0.6) + lift,
				b - right * (stripe_w * 0.6) + lift,
				b + right * (stripe_w * 0.6) + lift,
				Color("#F0C975")
			)

	if quads == 0:
		_safe_log("WARN", "RIDE", "Road ribbon skipped: 0 quads generated")
		return

	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var road := MeshInstance3D.new()
	road.name = "RoadRibbon"
	road.mesh = st.commit()
	road.material_override = mat
	add_child(road)
	_safe_log("INFO", "RIDE", "Road ribbon built: segments=%d" % quads)


func _emit_quad(
	st: SurfaceTool,
	a0: Vector3,
	a1: Vector3,
	b0: Vector3,
	b1: Vector3,
	col: Color
) -> void:
	var verts: Array[Vector3] = [a0, b1, a1, a0, b0, b1]
	for v in verts:
		st.set_color(col)
		st.add_vertex(v)


func _build_distance_markers() -> void:
	if _total_length_m < POST_INTERVAL_M:
		return
	var transforms: Array[Transform3D] = []
	var d := POST_INTERVAL_M
	while d < _total_length_m:
		var s := _sample_pose(d)
		var pos := Vector3(float(s["x"]), float(s["y"]), float(s["z"]))
		var fwd := Vector3(float(s["forward_x"]), 0.0, float(s["forward_z"]))
		if fwd.length_squared() < 1e-6:
			fwd = Vector3.FORWARD
		fwd = fwd.normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var sides: Array[float] = [-1.0, 1.0]
		for side in sides:
			var p: Vector3 = pos + right * (side * (ROAD_HALF_W + 0.9)) + Vector3(0.0, 0.75, 0.0)
			transforms.append(Transform3D(Basis.IDENTITY, p))
		d += POST_INTERVAL_M

	if transforms.is_empty():
		return

	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.22, 1.5, 0.22)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#FF7E6B")
	mat.roughness = 0.55

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = post_mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "ShoulderPosts50m"
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)


func _build_rider_capsule() -> void:
	_rider_root = Node3D.new()
	_rider_root.name = "RiderCapsule"
	add_child(_rider_root)

	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.34
	cap.height = 1.65
	body.mesh = cap
	body.position = Vector3(0.0, 1.05, 0.0)
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = DesignTokens.BRAND_CORAL_LIGHT
	body_mat.roughness = 0.38
	body.material_override = body_mat
	_rider_root.add_child(body)

	# Forward nose bar so rider heading reads clearly in the chase view.
	var nose := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.26, 0.16, 0.75)
	nose.mesh = box
	nose.position = Vector3(0.0, 1.48, -0.45)
	var nose_mat := StandardMaterial3D.new()
	nose_mat.albedo_color = DesignTokens.BRAND_MINT
	nose_mat.roughness = 0.3
	nose.material_override = nose_mat
	_rider_root.add_child(nose)


func _build_chase_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "ChaseCamera"
	_camera.fov = 62.0
	_camera.near = 0.25
	_camera.far = 1600.0
	_camera.current = true
	add_child(_camera)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = preload("res://themes/solride_tv_10ft.tres")
	layer.add_child(root)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 32)
	root.add_child(margin)

	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(layout)

	# Top bar
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", DesignTokens.SPACE_MD)
	layout.add_child(top_row)

	var top_pill := PanelContainer.new()
	top_pill.add_theme_stylebox_override(
		"panel",
		DesignTokens.make_stylebox(DesignTokens.GLASS_CARD, DesignTokens.GLASS_BORDER, 1, DesignTokens.RADIUS_MD, 18, 10)
	)
	top_row.add_child(top_pill)

	var top_info := VBoxContainer.new()
	top_info.add_theme_constant_override("separation", 2)
	top_pill.add_child(top_info)

	var title := Label.new()
	title.text = str(_route.get("name", "Coastal Intro Loop"))
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	top_info.add_child(title)

	var source_text: String = "REAL SECTOR" if _is_real_sector else "PREVIEW · run map-pipeline:build-sector"
	var meta := Label.new()
	meta.text = "%s  ·  %s" % [("DEMO" if _is_demo else _trainer_label), source_text]
	meta.add_theme_font_size_override("font_size", 14)
	meta.add_theme_color_override("font_color", DesignTokens.BRAND_MINT if _is_real_sector else DesignTokens.BRAND_AMBER)
	top_info.add_child(meta)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(spacer)

	_logs_btn = Button.new()
	_logs_btn.text = "Logs"
	_logs_btn.custom_minimum_size = Vector2(104, 48)
	DesignTokens.apply_secondary_button_style(_logs_btn, 48)
	_logs_btn.pressed.connect(func() -> void:
		_log_modal.open_modal()
	)
	top_row.add_child(_logs_btn)

	_end_btn = Button.new()
	_end_btn.text = "End Ride"
	_end_btn.custom_minimum_size = Vector2(140, 48)
	DesignTokens.apply_secondary_button_style(_end_btn, 48)
	_end_btn.pressed.connect(_return_home)
	top_row.add_child(_end_btn)

	var mid_spacer := Control.new()
	mid_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(mid_spacer)

	# Bottom telemetry bar
	var bottom_pill := PanelContainer.new()
	bottom_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bottom_pill.add_theme_stylebox_override(
		"panel",
		DesignTokens.make_stylebox(DesignTokens.GLASS_CARD, DesignTokens.GLASS_BORDER, 1, DesignTokens.RADIUS_PILL, 28, 14)
	)
	layout.add_child(bottom_pill)

	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 28)
	bottom_pill.add_child(stats)

	_speed_label = _add_stat(stats, "28.0 km/h", DesignTokens.TEXT_PRIMARY)
	_dist_label = _add_stat(stats, "0.00 / %.2f km" % (_total_length_m / 1000.0), DesignTokens.TEXT_PRIMARY)
	_grade_label = _add_stat(stats, "0.0%", DesignTokens.BRAND_MINT)
	_elev_label = _add_stat(stats, "0 m", DesignTokens.TEXT_MUTED)

	var hint := Label.new()
	hint.text = "Up/Down: Speed  ·  Back: Home Hub"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", DesignTokens.TEXT_MUTED)
	layout.add_child(hint)

	# Finish banner (hidden until rider reaches end of sector)
	_finish_overlay = CenterContainer.new()
	_finish_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_finish_overlay.visible = false
	root.add_child(_finish_overlay)

	var fin_card := PanelContainer.new()
	fin_card.add_theme_stylebox_override(
		"panel",
		DesignTokens.make_stylebox(DesignTokens.GLASS_CARD, DesignTokens.BRAND_MINT, 2, DesignTokens.RADIUS_LG, 36, 28)
	)
	_finish_overlay.add_child(fin_card)

	var fin_col := VBoxContainer.new()
	fin_col.add_theme_constant_override("separation", DesignTokens.SPACE_MD)
	fin_card.add_child(fin_col)

	var fin_title := Label.new()
	fin_title.text = "Sector Complete"
	fin_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fin_title.add_theme_font_size_override("font_size", 32)
	fin_title.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	fin_col.add_child(fin_title)

	var fin_btns := HBoxContainer.new()
	fin_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	fin_btns.add_theme_constant_override("separation", DesignTokens.SPACE_MD)
	fin_col.add_child(fin_btns)

	_restart_btn = Button.new()
	_restart_btn.text = "Ride Again"
	_restart_btn.custom_minimum_size = Vector2(180, 56)
	DesignTokens.apply_primary_button_style(_restart_btn)
	_restart_btn.pressed.connect(_restart_ride)
	fin_btns.add_child(_restart_btn)

	var home_btn := Button.new()
	home_btn.text = "Back to Home Hub"
	home_btn.custom_minimum_size = Vector2(220, 56)
	DesignTokens.apply_secondary_button_style(home_btn)
	home_btn.pressed.connect(_return_home)
	fin_btns.add_child(home_btn)

	_log_modal = DebugLogModal.new()
	_log_modal.modal_closed.connect(func() -> void:
		if _logs_btn != null:
			_logs_btn.grab_focus()
	)
	root.add_child(_log_modal)


func _add_stat(parent: HBoxContainer, initial: String, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = initial
	lbl.add_theme_font_size_override("font_size", 24)
	lbl.add_theme_color_override("font_color", color)
	DesignTokens.apply_tabular_numerals(lbl)
	parent.add_child(lbl)
	return lbl


func _process(delta: float) -> void:
	if _finished:
		return
	var speed_mps := _speed_kmh / 3.6
	_distance_m = minf(_distance_m + speed_mps * delta, _total_length_m)
	_update_rider_and_camera(delta, false)
	if _total_length_m > 0.0 and _distance_m >= _total_length_m:
		_finished = true
		_finish_overlay.visible = true
		_restart_btn.grab_focus()


func _update_rider_and_camera(delta: float, snap: bool) -> void:
	var s := _sample_pose(_distance_m)
	var pos := Vector3(float(s["x"]), float(s["y"]), float(s["z"]))
	var fwd := Vector3(float(s["forward_x"]), float(s["forward_y"]), float(s["forward_z"]))
	if fwd.length_squared() < 1e-6:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var grade := float(s["grade_pct"])

	_rider_root.position = pos
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	if flat_fwd.length_squared() > 1e-6:
		var rider_target := pos + flat_fwd.normalized()
		if not pos.is_equal_approx(rider_target):
			_rider_root.look_at(rider_target, Vector3.UP)

	var flat_dir := flat_fwd.normalized() if flat_fwd.length_squared() > 1e-6 else Vector3.FORWARD
	var desired_pitch_offset := clampf(grade * 0.09, -0.9, 1.1)
	var alpha := 1.0 if (snap or not _cam_initialized) else clampf(delta * 4.5, 0.0, 1.0)
	_cam_pitch_smooth = lerpf(_cam_pitch_smooth, desired_pitch_offset, alpha)

	var desired_pos := pos - flat_dir * 9.0 + Vector3(0.0, 3.8 + _cam_pitch_smooth, 0.0)
	var min_ground := maxf(pos.y, _sample_terrain_height(desired_pos.x, desired_pos.z)) + 1.8
	if desired_pos.y < min_ground:
		desired_pos.y = min_ground

	var desired_look := pos + flat_dir * 6.5 + Vector3(0.0, 1.5 - _cam_pitch_smooth * 0.4, 0.0)
	if snap or not _cam_initialized:
		_cam_smooth_pos = desired_pos
		_cam_smooth_look = desired_look
		_cam_initialized = true
	else:
		_cam_smooth_pos = _cam_smooth_pos.lerp(desired_pos, alpha)
		_cam_smooth_look = _cam_smooth_look.lerp(desired_look, alpha)

	_camera.global_position = _cam_smooth_pos
	if not _cam_smooth_pos.is_equal_approx(_cam_smooth_look):
		_camera.look_at(_cam_smooth_look, Vector3.UP)

	if _speed_label != null:
		_speed_label.text = "%.1f km/h" % _speed_kmh
		_dist_label.text = "%.2f / %.2f km" % [_distance_m / 1000.0, _total_length_m / 1000.0]
		var arrow: String = "▲ " if grade > 0.4 else ("▼ " if grade < -0.4 else "— ")
		_grade_label.text = "%s%.1f%%" % [arrow, grade]
		var grade_col: Color = (
			DesignTokens.BRAND_CORAL_LIGHT
			if grade > 4.0
			else (DesignTokens.BRAND_MINT if grade >= -1.0 else DesignTokens.BRAND_AMBER)
		)
		if _grade_label.label_settings != null:
			_grade_label.label_settings.font_color = grade_col
		else:
			_grade_label.add_theme_color_override("font_color", grade_col)
		_elev_label.text = "%d m" % int(round(pos.y))


func _sample_pose(dist_m: float) -> Dictionary:
	if _core != null and _core.has_method("sample_road_spline"):
		var core_sample: Dictionary = _core.call("sample_road_spline", dist_m)
		if bool(core_sample.get("loaded", false)):
			return core_sample

	if _waypoints.size() < 2:
		return {
			"x": 0.0, "y": 0.0, "z": 0.0,
			"forward_x": 0.0, "forward_y": 0.0, "forward_z": -1.0,
			"grade_pct": 0.0,
		}
	var clamped := clampf(dist_m, 0.0, _total_length_m)
	var idx := 0
	for i in range(_waypoints.size() - 1):
		if float(_waypoints[i + 1]["distance_m"]) >= clamped:
			idx = i
			break
		idx = i
	var a: Dictionary = _waypoints[idx]
	var b: Dictionary = _waypoints[idx + 1]
	var span := maxf(float(b["distance_m"]) - float(a["distance_m"]), 1e-6)
	var t := clampf((clamped - float(a["distance_m"])) / span, 0.0, 1.0)
	var pa := _wp_pos(a)
	var pb := _wp_pos(b)
	var d := pb - pa
	var fwd := d.normalized() if d.length_squared() > 1e-6 else Vector3.FORWARD
	var pos := pa.lerp(pb, t)
	return {
		"x": pos.x,
		"y": pos.y,
		"z": pos.z,
		"forward_x": fwd.x,
		"forward_y": fwd.y,
		"forward_z": fwd.z,
		"grade_pct": lerpf(float(a.get("grade_pct", 0.0)), float(b.get("grade_pct", 0.0)), t),
	}


func _sample_terrain_height(x: float, z: float) -> float:
	if _terrain_grid.is_empty():
		return -9999.0
	var w := int(_terrain_grid["width"])
	var h := int(_terrain_grid["height"])
	var cell := float(_terrain_grid["cell_size"])
	var ox := float(_terrain_grid["origin_x"])
	var oz := float(_terrain_grid["origin_z"])
	var heights: PackedFloat32Array = _terrain_grid["heights"]
	var col := clampi(int(round((x - ox) / cell)), 0, w - 1)
	var row := clampi(int(round((z - oz) / cell)), 0, h - 1)
	return heights[row * w + col]


func _wp_pos(wp: Dictionary) -> Vector3:
	return Vector3(float(wp.get("x", 0.0)), float(wp.get("y", 0.0)), float(wp.get("z", 0.0)))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _log_modal != null and _log_modal.visible:
			_log_modal.close_modal()
		else:
			_return_home()
	elif event.is_action_pressed("ui_up") and (_log_modal == null or not _log_modal.visible):
		get_viewport().set_input_as_handled()
		_speed_kmh = minf(_speed_kmh + SPEED_STEP_KMH, MAX_SPEED_KMH)
	elif event.is_action_pressed("ui_down") and (_log_modal == null or not _log_modal.visible):
		get_viewport().set_input_as_handled()
		_speed_kmh = maxf(_speed_kmh - SPEED_STEP_KMH, MIN_SPEED_KMH)


func _restart_ride() -> void:
	_distance_m = 0.0
	_finished = false
	_finish_overlay.visible = false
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
