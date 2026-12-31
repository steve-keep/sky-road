extends Node3D
class_name RoadEdgeKit

# Spline-driven modular roadside kit (US-3.1, ADR-005).
# Positive inland slope (left) -> chunky dry-stone retaining walls.
# Negative coastal drop-off (right) -> low stone parapets & timber guardrails.
# Stylized chevron bollards replace plain orange sticks, tightening spacing on sharper curves.

const ROAD_HALF_W: float = 3.5
const BOLLARD_STRAIGHT_INTERVAL: float = 48.0
const BOLLARD_CORNER_INTERVAL: float = 18.0


func build(waypoints: Array[Dictionary], total_length_m: float, sample_fn: Callable, terrain_fn: Callable) -> void:
	if waypoints.size() < 2:
		return
	_build_walls_and_guardrails(waypoints, terrain_fn)
	_build_chevron_bollards(total_length_m, sample_fn)


func _build_walls_and_guardrails(waypoints: Array[Dictionary], terrain_fn: Callable) -> void:
	var stone_st := SurfaceTool.new()
	stone_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cap_st := SurfaceTool.new()
	cap_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rail_transforms: Array[Transform3D] = []
	var post_transforms: Array[Transform3D] = []
	var stone_quads: int = 0

	var wall_base := Color("#9E9482")
	var wall_shadow := Color("#786F60")
	var cap_col := Color("#BFB5A3")

	for i in range(waypoints.size() - 1):
		var a: Vector3 = _wp_pos(waypoints[i])
		var b: Vector3 = _wp_pos(waypoints[i + 1])
		var fwd: Vector3 = b - a
		fwd.y = 0.0
		if fwd.length_squared() < 1e-4:
			continue
		var seg_len: float = fwd.length()
		fwd = fwd / seg_len
		var right: Vector3 = fwd.cross(Vector3.UP).normalized()
		var mid: Vector3 = (a + b) * 0.5

		# Sample lateral slope to decide retaining wall vs coastal parapet/guardrail.
		var left_h: float = float(terrain_fn.call(mid.x - right.x * 9.0, mid.z - right.z * 9.0))
		var right_h: float = float(terrain_fn.call(mid.x + right.x * 9.0, mid.z + right.z * 9.0))
		var left_is_inland: bool = (left_h > mid.y - 0.5) or (left_h < -9000.0)
		var right_is_dropoff: bool = (right_h < mid.y - 0.25) or (right_h < -9000.0)

		# Left side: chunky dry-stone retaining wall with beveled limestone coping cap.
		var w_off: float = ROAD_HALF_W + 0.42
		var w_thick: float = 0.78
		var w_h: float = 1.18 if left_is_inland else 0.72
		var la0: Vector3 = a - right * w_off + Vector3(0.0, -0.55, 0.0)
		var lb0: Vector3 = b - right * w_off + Vector3(0.0, -0.55, 0.0)
		_emit_wall_segment(stone_st, cap_st, la0, lb0, -right, w_thick, w_h, wall_base, wall_shadow, cap_col)
		stone_quads += 1

		# Right side: low coastal stone parapet alternating with timber guardrail spans.
		if right_is_dropoff:
			var ra0: Vector3 = a + right * (ROAD_HALF_W + 0.36) + Vector3(0.0, -0.50, 0.0)
			var rb0: Vector3 = b + right * (ROAD_HALF_W + 0.36) + Vector3(0.0, -0.50, 0.0)
			if i % 3 == 0:
				_emit_wall_segment(stone_st, cap_st, ra0, rb0, right, 0.58, 0.70, wall_base, wall_shadow, cap_col)
				stone_quads += 1
			else:
				var rail_basis := Basis(right, Vector3.UP, -fwd)
				var rail_pos: Vector3 = mid + right * (ROAD_HALF_W + 0.52) + Vector3(0.0, 0.62, 0.0)
				var scaled_basis: Basis = rail_basis * Basis.from_scale(Vector3(0.14, 0.16, seg_len + 0.18))
				rail_transforms.append(Transform3D(scaled_basis, rail_pos))
				post_transforms.append(Transform3D(rail_basis, a + right * (ROAD_HALF_W + 0.52) + Vector3(0.0, 0.38, 0.0)))

	if stone_quads > 0:
		stone_st.generate_normals()
		var stone_mat := StandardMaterial3D.new()
		stone_mat.vertex_color_use_as_albedo = true
		stone_mat.vertex_color_is_srgb = true
		stone_mat.roughness = 0.90
		stone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var stone_mi := MeshInstance3D.new()
		stone_mi.name = "DryStoneWalls"
		stone_mi.mesh = stone_st.commit()
		stone_mi.material_override = stone_mat
		add_child(stone_mi)

		cap_st.generate_normals()
		var cap_mat := StandardMaterial3D.new()
		cap_mat.vertex_color_use_as_albedo = true
		cap_mat.vertex_color_is_srgb = true
		cap_mat.roughness = 0.80
		cap_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var cap_mi := MeshInstance3D.new()
		cap_mi.name = "WallCopingCaps"
		cap_mi.mesh = cap_st.commit()
		cap_mi.material_override = cap_mat
		add_child(cap_mi)

	if not rail_transforms.is_empty():
		var timber_mat := StandardMaterial3D.new()
		timber_mat.albedo_color = Color("#6C4A2F")
		timber_mat.roughness = 0.86
		var rail_box := BoxMesh.new()
		rail_box.size = Vector3.ONE
		add_child(_make_multimesh("TimberGuardrailBeams", rail_box, timber_mat, rail_transforms))

	if not post_transforms.is_empty():
		var post_mat := StandardMaterial3D.new()
		post_mat.albedo_color = Color("#4E3521")
		post_mat.roughness = 0.90
		var post_box := BoxMesh.new()
		post_box.size = Vector3(0.18, 0.96, 0.18)
		add_child(_make_multimesh("TimberGuardrailPosts", post_box, post_mat, post_transforms))


func _emit_wall_segment(
	stone_st: SurfaceTool,
	cap_st: SurfaceTool,
	a_in: Vector3,
	b_in: Vector3,
	out_dir: Vector3,
	thickness: float,
	height: float,
	c_light: Color,
	c_dark: Color,
	c_cap: Color
) -> void:
	var h_vec := Vector3(0.0, height, 0.0)
	var out_vec: Vector3 = out_dir * thickness
	var a_out: Vector3 = a_in + out_vec
	var b_out: Vector3 = b_in + out_vec

	# Road-facing wall face.
	_emit_quad(stone_st, a_in, b_in, a_in + h_vec, b_in + h_vec, c_light)
	# Outer slope face.
	_emit_quad(stone_st, b_out, a_out, b_out + h_vec, a_out + h_vec, c_dark)
	# Beveled limestone coping cap slightly wider than wall.
	var cap_pad: Vector3 = out_dir * 0.06
	var cap_h := Vector3(0.0, 0.14, 0.0)
	var ca0: Vector3 = a_in - cap_pad + h_vec
	var cb0: Vector3 = b_in - cap_pad + h_vec
	var ca1: Vector3 = a_out + cap_pad + h_vec
	var cb1: Vector3 = b_out + cap_pad + h_vec
	_emit_quad(cap_st, ca0 + cap_h, cb0 + cap_h, ca1 + cap_h, cb1 + cap_h, c_cap)
	_emit_quad(cap_st, ca0, cb0, ca0 + cap_h, cb0 + cap_h, c_cap)


func _build_chevron_bollards(total_length_m: float, sample_fn: Callable) -> void:
	if total_length_m < 20.0:
		return
	var pillar_xf: Array[Transform3D] = []
	var band_xf: Array[Transform3D] = []
	var cap_xf: Array[Transform3D] = []

	var d: float = 16.0
	while d < total_length_m - 6.0:
		var s: Dictionary = sample_fn.call(d)
		var pos := Vector3(float(s.get("x", 0.0)), float(s.get("y", 0.0)), float(s.get("z", 0.0)))
		var fwd := Vector3(float(s.get("forward_x", 0.0)), 0.0, float(s.get("forward_z", -1.0)))
		if fwd.length_squared() < 1e-6:
			fwd = Vector3.FORWARD
		fwd = fwd.normalized()
		var right: Vector3 = fwd.cross(Vector3.UP).normalized()

		# Estimate local curvature to tighten bollard rhythm on sharp turns.
		var ahead: Dictionary = sample_fn.call(minf(d + 10.0, total_length_m))
		var fwd_ahead := Vector3(float(ahead.get("forward_x", fwd.x)), 0.0, float(ahead.get("forward_z", fwd.z)))
		if fwd_ahead.length_squared() > 1e-6:
			fwd_ahead = fwd_ahead.normalized()
		var turn_mag: float = 1.0 - clampf(fwd.dot(fwd_ahead), -1.0, 1.0)
		var is_corner: bool = turn_mag > 0.004

		var sides: Array[float] = [1.0]
		if is_corner or int(round(d)) % 2 == 0:
			sides.append(-1.0)

		var b := Basis(right, Vector3.UP, -fwd)
		for side in sides:
			var base: Vector3 = pos + right * (side * (ROAD_HALF_W + 1.05))
			pillar_xf.append(Transform3D(b, base + Vector3(0.0, 0.52, 0.0)))
			band_xf.append(Transform3D(b, base + Vector3(0.0, 0.80, 0.0)))
			cap_xf.append(Transform3D(b, base + Vector3(0.0, 1.05, 0.0)))

		d += BOLLARD_CORNER_INTERVAL if is_corner else BOLLARD_STRAIGHT_INTERVAL

	if pillar_xf.is_empty():
		return

	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.20, 1.02, 0.14)
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color("#F5F7FA")
	body_mat.roughness = 0.42
	add_child(_make_multimesh("BollardPillars", body_mesh, body_mat, pillar_xf))

	var band_mesh := BoxMesh.new()
	band_mesh.size = Vector3(0.23, 0.24, 0.17)
	var band_mat := StandardMaterial3D.new()
	band_mat.albedo_color = Color("#F07B68")
	band_mat.emission_enabled = true
	band_mat.emission = Color("#F07B68")
	band_mat.emission_energy_multiplier = 0.28
	band_mat.roughness = 0.32
	add_child(_make_multimesh("BollardChevronBands", band_mesh, band_mat, band_xf))

	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = 0.10
	cap_mesh.bottom_radius = 0.12
	cap_mesh.height = 0.10
	cap_mesh.radial_segments = 8
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color("#24303C")
	cap_mat.roughness = 0.48
	add_child(_make_multimesh("BollardCaps", cap_mesh, cap_mat, cap_xf))


func _make_multimesh(node_name: String, mesh: Mesh, mat: Material, transforms: Array[Transform3D]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	return mmi


func _emit_quad(st: SurfaceTool, a0: Vector3, b0: Vector3, a1: Vector3, b1: Vector3, col: Color) -> void:
	var verts: Array[Vector3] = [a0, b0, b1, a0, b1, a1]
	for v in verts:
		st.set_color(col)
		st.add_vertex(v)


func _wp_pos(wp: Dictionary) -> Vector3:
	return Vector3(float(wp.get("x", 0.0)), float(wp.get("y", 0.0)), float(wp.get("z", 0.0)))
