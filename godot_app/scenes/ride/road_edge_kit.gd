extends Node3D
class_name RoadEdgeKit

# Spline-driven modular roadside kit (US-3.1, ADR-005).
# Inland left flank -> continuous two-course dry-stone retaining wall with pilasters & beveled coping.
# Coastal right drop-off -> continuous low stone curb/plinth bridged by stone parapet piers and
# double-rail timber guardrails. Outward-oriented quads prevent inverted shading and gaps.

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
	var lower_rail_transforms: Array[Transform3D] = []
	var post_transforms: Array[Transform3D] = []
	var pilaster_transforms: Array[Transform3D] = []
	var pier_transforms: Array[Transform3D] = []
	var stone_quads: int = 0

	var wall_course_a := Color("#9A8E7A")
	var wall_course_b := Color("#857966")
	var wall_shadow := Color("#675D4E")
	var mortar_dark := Color("#4F473B")
	var cap_col := Color("#BFB49F")

	var dist_accum: float = 0.0
	var next_pilaster_d: float = 22.0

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
		var rail_basis := Basis(right, Vector3.UP, -fwd)

		var seg_mid_dist: float = dist_accum + seg_len * 0.5
		var left_h: float = float(terrain_fn.call(mid.x - right.x * 9.0, mid.z - right.z * 9.0, seg_mid_dist))
		var right_h: float = float(terrain_fn.call(mid.x + right.x * 9.0, mid.z + right.z * 9.0, seg_mid_dist))
		var left_is_inland: bool = (left_h > mid.y - 0.5) or (left_h < -9000.0)
		var right_is_dropoff: bool = (right_h < mid.y - 0.25) or (right_h < -9000.0)

		# Left flank: continuous coursed dry-stone retaining wall seated into the gravel apron.
		var w_off: float = ROAD_HALF_W + 0.58
		var w_thick: float = 0.86
		var w_h: float = 1.48 if left_is_inland else 0.96
		var la0: Vector3 = a - right * w_off + Vector3(0.0, -0.58, 0.0)
		var lb0: Vector3 = b - right * w_off + Vector3(0.0, -0.58, 0.0)
		var tone_flip: bool = (i % 2 == 0)
		var low_c: Color = wall_course_b if tone_flip else wall_course_a
		var high_c: Color = wall_course_a if tone_flip else wall_course_b
		_emit_coursed_wall_segment(
			stone_st,
			cap_st,
			la0,
			lb0,
			-right,
			right,
			w_thick,
			w_h,
			low_c,
			high_c,
			wall_shadow,
			mortar_dark,
			cap_col
		)
		stone_quads += 1

		# Buttress pilasters spaced rhythmically along the retaining wall for architectural silhouette.
		if dist_accum + seg_len >= next_pilaster_d:
			var pil_pos: Vector3 = mid - right * (ROAD_HALF_W + 0.52) + Vector3(0.0, w_h * 0.5 - 0.52, 0.0)
			var pil_basis: Basis = rail_basis * Basis.from_scale(Vector3(0.46, w_h + 0.24, 0.72))
			pilaster_transforms.append(Transform3D(pil_basis, pil_pos))
			next_pilaster_d = dist_accum + seg_len + 24.0

		# Right coastal flank: continuous low stone curb plinth + rhythmic stone parapet piers +
		# double-rail warm timber guardrails (eliminates floating disconnected parapet slabs).
		if right_is_dropoff:
			var curb_off: float = ROAD_HALF_W + 0.34
			var ra0: Vector3 = a + right * curb_off + Vector3(0.0, -0.54, 0.0)
			var rb0: Vector3 = b + right * curb_off + Vector3(0.0, -0.54, 0.0)
			_emit_coursed_wall_segment(
				stone_st,
				cap_st,
				ra0,
				rb0,
				right,
				-right,
				0.58,
				0.78,
				wall_course_b,
				wall_course_a,
				wall_shadow,
				mortar_dark,
				cap_col
			)
			stone_quads += 1

			# Upper and lower timber guardrail beams running continuously over the low curb.
			var rail_center_off: float = curb_off + 0.28
			var rail_pos_hi: Vector3 = mid + right * rail_center_off + Vector3(0.0, 0.76, 0.0)
			var rail_pos_lo: Vector3 = mid + right * rail_center_off + Vector3(0.0, 0.48, 0.0)
			var beam_scale := Vector3(0.14, 0.14, seg_len + 0.16)
			rail_transforms.append(Transform3D(rail_basis * Basis.from_scale(beam_scale), rail_pos_hi))
			lower_rail_transforms.append(Transform3D(rail_basis * Basis.from_scale(Vector3(0.11, 0.10, seg_len + 0.16)), rail_pos_lo))
			post_transforms.append(Transform3D(rail_basis, a + right * rail_center_off + Vector3(0.0, 0.48, 0.0)))

			# Chunky stone pier every 4 segments anchoring the coastal guardrail rhythm.
			if i % 4 == 0:
				var pier_pos: Vector3 = a + right * rail_center_off + Vector3(0.0, 0.56, 0.0)
				var pier_basis: Basis = rail_basis * Basis.from_scale(Vector3(0.56, 1.06, 0.62))
				pier_transforms.append(Transform3D(pier_basis, pier_pos))

		dist_accum += seg_len

	if stone_quads > 0:
		stone_st.generate_normals()
		var stone_mat := StandardMaterial3D.new()
		stone_mat.vertex_color_use_as_albedo = true
		stone_mat.vertex_color_is_srgb = true
		stone_mat.roughness = 0.91
		stone_mat.cull_mode = BaseMaterial3D.CULL_BACK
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
		cap_mat.cull_mode = BaseMaterial3D.CULL_BACK
		var cap_mi := MeshInstance3D.new()
		cap_mi.name = "WallCopingCaps"
		cap_mi.mesh = cap_st.commit()
		cap_mi.material_override = cap_mat
		add_child(cap_mi)

	if not pilaster_transforms.is_empty():
		var pil_mat := StandardMaterial3D.new()
		pil_mat.albedo_color = Color("#9B8F7C")
		pil_mat.roughness = 0.88
		var pil_box := BoxMesh.new()
		pil_box.size = Vector3.ONE
		add_child(_make_multimesh("WallButtressPilasters", pil_box, pil_mat, pilaster_transforms))

	if not pier_transforms.is_empty():
		var pier_mat := StandardMaterial3D.new()
		pier_mat.albedo_color = Color("#ABA08D")
		pier_mat.roughness = 0.84
		var pier_box := BoxMesh.new()
		pier_box.size = Vector3.ONE
		add_child(_make_multimesh("CoastalParapetPiers", pier_box, pier_mat, pier_transforms))

	if not rail_transforms.is_empty():
		var timber_mat := StandardMaterial3D.new()
		timber_mat.albedo_color = Color("#6C492E")
		timber_mat.roughness = 0.86
		var rail_box := BoxMesh.new()
		rail_box.size = Vector3.ONE
		add_child(_make_multimesh("TimberGuardrailBeams", rail_box, timber_mat, rail_transforms))
		add_child(_make_multimesh("TimberGuardrailLowerBeams", rail_box, timber_mat, lower_rail_transforms))

	if not post_transforms.is_empty():
		var post_mat := StandardMaterial3D.new()
		post_mat.albedo_color = Color("#4B321F")
		post_mat.roughness = 0.90
		var post_box := BoxMesh.new()
		post_box.size = Vector3(0.18, 0.92, 0.18)
		add_child(_make_multimesh("TimberGuardrailPosts", post_box, post_mat, post_transforms))


func _emit_coursed_wall_segment(
	stone_st: SurfaceTool,
	cap_st: SurfaceTool,
	a_in: Vector3,
	b_in: Vector3,
	out_dir: Vector3,
	in_dir: Vector3,
	thickness: float,
	height: float,
	c_low: Color,
	c_high: Color,
	c_dark: Color,
	c_mortar: Color,
	c_cap: Color
) -> void:
	var h_low := Vector3(0.0, height * 0.48, 0.0)
	var h_seam := Vector3(0.0, height * 0.54, 0.0)
	var h_vec := Vector3(0.0, height, 0.0)
	var out_vec: Vector3 = out_dir * thickness
	var a_out: Vector3 = a_in + out_vec
	var b_out: Vector3 = b_in + out_vec

	# Road-facing wall face split into 2 stone courses + recessed dark mortar shadow line.
	_emit_quad_oriented(stone_st, a_in, b_in, a_in + h_low, b_in + h_low, in_dir, c_low)
	_emit_quad_oriented(stone_st, a_in + h_low, b_in + h_low, a_in + h_seam, b_in + h_seam, in_dir, c_mortar)
	_emit_quad_oriented(stone_st, a_in + h_seam, b_in + h_seam, a_in + h_vec, b_in + h_vec, in_dir, c_high)

	# Outer face facing terrain/sea.
	_emit_quad_oriented(stone_st, b_out, a_out, b_out + h_vec, a_out + h_vec, out_dir, c_dark)

	# Beveled limestone coping cap overhanging both sides of the wall.
	var cap_pad: Vector3 = out_dir * 0.07
	var cap_h := Vector3(0.0, 0.14, 0.0)
	var ca0: Vector3 = a_in - cap_pad + h_vec
	var cb0: Vector3 = b_in - cap_pad + h_vec
	var ca1: Vector3 = a_out + cap_pad + h_vec
	var cb1: Vector3 = b_out + cap_pad + h_vec
	_emit_quad_oriented(cap_st, ca0 + cap_h, cb0 + cap_h, ca1 + cap_h, cb1 + cap_h, Vector3.UP, c_cap)
	_emit_quad_oriented(cap_st, ca0, cb0, ca0 + cap_h, cb0 + cap_h, in_dir, c_cap.darkened(0.10))
	_emit_quad_oriented(cap_st, ca1, cb1, ca1 + cap_h, cb1 + cap_h, out_dir, c_cap.darkened(0.22))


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
			var base: Vector3 = pos + right * (side * (ROAD_HALF_W + 1.15))
			pillar_xf.append(Transform3D(b, base + Vector3(0.0, 0.44, 0.0)))
			band_xf.append(Transform3D(b, base + Vector3(0.0, 0.72, 0.0)))
			cap_xf.append(Transform3D(b, base + Vector3(0.0, 0.97, 0.0)))

		d += BOLLARD_CORNER_INTERVAL if is_corner else BOLLARD_STRAIGHT_INTERVAL

	if pillar_xf.is_empty():
		return

	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.20, 1.06, 0.14)
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color("#ECEFF3")
	body_mat.roughness = 0.44
	add_child(_make_multimesh("BollardPillars", body_mesh, body_mat, pillar_xf))

	var band_mesh := BoxMesh.new()
	band_mesh.size = Vector3(0.23, 0.24, 0.17)
	var band_mat := StandardMaterial3D.new()
	band_mat.albedo_color = Color("#E86E5C")
	band_mat.emission_enabled = true
	band_mat.emission = Color("#E86E5C")
	band_mat.emission_energy_multiplier = 0.22
	band_mat.roughness = 0.34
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


func _emit_quad_oriented(
	st: SurfaceTool,
	a0: Vector3,
	b0: Vector3,
	a1: Vector3,
	b1: Vector3,
	desired_normal: Vector3,
	col: Color
) -> void:
	# Godot SurfaceTool.generate_normals computes (v2 - v0).cross(v1 - v0) for CW front faces.
	var n: Vector3 = (b1 - a0).cross(b0 - a0)
	var verts: Array[Vector3]
	if n.dot(desired_normal) >= 0.0:
		verts = [a0, b0, b1, a0, b1, a1]
	else:
		verts = [a0, b1, b0, a0, a1, b1]
	for v in verts:
		st.set_color(col)
		st.add_vertex(v)


func _wp_pos(wp: Dictionary) -> Vector3:
	return Vector3(float(wp.get("x", 0.0)), float(wp.get("y", 0.0)), float(wp.get("z", 0.0)))
