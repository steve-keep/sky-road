extends Node3D
class_name TunnelBuilder

# Generates enclosed Mallorca limestone arch tunnels, carved stone portal headwalls,
# and warm sodium ceiling lamps along OSM `tunnel=*` intervals from `sector_world.json`.
# Keeps draw calls minimal for Android Mobile/Vulkan (1 vault mesh + 1 portal mesh +
# 1 MultiMesh for fixtures + capped OmniLight3D pool).

const INNER_HALF_W: float = 6.0
const OUTER_HALF_W: float = 6.85
const WALL_BASE_Y: float = -1.2
const OUTER_BASE_Y: float = -4.0
const SPRINGLINE_Y: float = 2.1
const VAULT_RISE_M: float = 3.7
const OUTER_VAULT_RISE_M: float = 4.55
const ARC_SEGMENTS: int = 12
const SAMPLE_STEP_M: float = 5.0
const PORTAL_HALF_W: float = 8.4
const PORTAL_TOP_Y: float = 7.6
const PORTAL_BOT_Y: float = -3.2
const PORTAL_DEPTH_M: float = 1.5
const LAMP_INTERVAL_M: float = 18.0
const LIGHT_INTERVAL_M: float = 45.0
const MAX_TUNNEL_LIGHTS: int = 6


func build(
	raw_tunnels: Array,
	total_length_m: float,
	sample_fn: Callable
) -> Array[Vector2]:
	var spans: Array[Vector2] = _parse_spans(raw_tunnels, total_length_m)
	if spans.is_empty():
		return spans

	var vault_st := SurfaceTool.new()
	vault_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var portal_st := SurfaceTool.new()
	portal_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lamp_transforms: Array[Transform3D] = []
	var light_positions: Array[Vector3] = []

	var inner_low := Color("#544E45")
	var inner_mid := Color("#46413A")
	var inner_crown := Color("#302C27")
	var inner_rib := Color("#3A352F")
	var outer_rock_a := Color("#8D806C")
	var outer_rock_b := Color("#786C5A")
	var portal_face := Color("#B8AA93")
	var portal_trim := Color("#CFC2AB")
	var portal_side := Color("#887C69")

	for span in spans:
		var start_d: float = span.x
		var end_d: float = span.y
		var seg_count: int = maxi(2, int(ceil((end_d - start_d) / SAMPLE_STEP_M)))
		var stations: Array[Dictionary] = []
		for k in range(seg_count + 1):
			var d: float = lerpf(start_d, end_d, float(k) / float(seg_count))
			stations.append(_sample_frame(sample_fn, d))

		# Continuous inner lined vault + outer rock shell along the tunnel spline.
		for k in range(stations.size() - 1):
			var sa: Dictionary = stations[k]
			var sb: Dictionary = stations[k + 1]
			var rib_flip: bool = (k % 2 == 1)
			var inner_pts_a: Array[Vector3] = _profile_points(sa, INNER_HALF_W, WALL_BASE_Y, VAULT_RISE_M)
			var inner_pts_b: Array[Vector3] = _profile_points(sb, INNER_HALF_W, WALL_BASE_Y, VAULT_RISE_M)
			var outer_pts_a: Array[Vector3] = _profile_points(sa, OUTER_HALF_W, OUTER_BASE_Y, OUTER_VAULT_RISE_M)
			var outer_pts_b: Array[Vector3] = _profile_points(sb, OUTER_HALF_W, OUTER_BASE_Y, OUTER_VAULT_RISE_M)
			var n_pts: int = inner_pts_a.size()
			var ra: Vector3 = sa["right"]
			var rb: Vector3 = sb["right"]
			var pa: Vector3 = sa["pos"]
			var pb: Vector3 = sb["pos"]

			for p in range(n_pts - 1):
				var frac: float = absf((float(p) + 0.5) / float(n_pts - 1) - 0.5) * 2.0
				var base_in: Color = inner_crown.lerp(inner_mid, clampf(frac * 1.4, 0.0, 1.0))
				if p == 0 or p == n_pts - 2:
					base_in = inner_low
				if rib_flip and p > 0 and p < n_pts - 2:
					base_in = base_in.lerp(inner_rib, 0.45)

				var mid_in: Vector3 = (inner_pts_a[p] + inner_pts_a[p + 1] + inner_pts_b[p] + inner_pts_b[p + 1]) * 0.25
				var axis_in: Vector3 = ((pa + pb) * 0.5) + Vector3(0.0, SPRINGLINE_Y * 0.8, 0.0)
				var inward_n: Vector3 = (axis_in - mid_in).normalized()
				if inward_n.length_squared() < 1e-4:
					inward_n = Vector3.DOWN
				_emit_quad_oriented(vault_st, inner_pts_a[p], inner_pts_b[p], inner_pts_a[p + 1], inner_pts_b[p + 1], inward_n, base_in)

				var out_col: Color = outer_rock_b if rib_flip else outer_rock_a
				_emit_quad_oriented(vault_st, outer_pts_a[p], outer_pts_b[p], outer_pts_a[p + 1], outer_pts_b[p + 1], -inward_n, out_col)

			# Anchor base edges connecting inner lower wall to outer rock skirt.
			_emit_quad_oriented(vault_st, outer_pts_a[0], outer_pts_b[0], inner_pts_a[0], inner_pts_b[0], Vector3.DOWN, inner_low)
			var last_i: int = n_pts - 1
			_emit_quad_oriented(vault_st, inner_pts_a[last_i], inner_pts_b[last_i], outer_pts_a[last_i], outer_pts_b[last_i], Vector3.DOWN, inner_low)

			# Suppress unused warnings for frame vectors referenced via profile helper.
			if ra.length_squared() < 0.0 or rb.length_squared() < 0.0:
				continue

		# Thick stone entry and exit portal headwalls framing the arch opening.
		_emit_portal(portal_st, stations[0], -1.0, portal_face, portal_trim, portal_side)
		_emit_portal(portal_st, stations[stations.size() - 1], 1.0, portal_face, portal_trim, portal_side)

		# Warm sodium ceiling fixture strips along both upper haunches.
		var lamp_d: float = start_d + 8.0
		while lamp_d < end_d - 4.0:
			var lf: Dictionary = _sample_frame(sample_fn, lamp_d)
			var lp: Vector3 = lf["pos"]
			var lfwd: Vector3 = lf["fwd"]
			var lr: Vector3 = lf["right"]
			var basis := Basis(lr, Vector3.UP, -lfwd)
			lamp_transforms.append(Transform3D(basis, lp - lr * 4.75 + Vector3(0.0, 4.05, 0.0)))
			lamp_transforms.append(Transform3D(basis, lp + lr * 4.75 + Vector3(0.0, 4.05, 0.0)))
			lamp_d += LAMP_INTERVAL_M

		# Pooled interior lights (capped globally so Mobile/Vulkan stays fast).
		var light_d: float = start_d + 16.0
		while light_d < end_d - 8.0 and light_positions.size() < MAX_TUNNEL_LIGHTS:
			var rf: Dictionary = _sample_frame(sample_fn, light_d)
			light_positions.append((rf["pos"] as Vector3) + Vector3(0.0, 4.6, 0.0))
			light_d += LIGHT_INTERVAL_M

	var vault_mat := StandardMaterial3D.new()
	vault_mat.vertex_color_use_as_albedo = true
	vault_mat.vertex_color_is_srgb = true
	vault_mat.roughness = 0.92
	vault_mat.cull_mode = BaseMaterial3D.CULL_BACK

	vault_st.generate_normals()
	var vault_mi := MeshInstance3D.new()
	vault_mi.name = "TunnelVaults"
	vault_mi.mesh = vault_st.commit()
	vault_mi.material_override = vault_mat
	add_child(vault_mi)

	portal_st.generate_normals()
	var portal_mi := MeshInstance3D.new()
	portal_mi.name = "TunnelPortals"
	portal_mi.mesh = portal_st.commit()
	portal_mi.material_override = vault_mat
	add_child(portal_mi)

	if not lamp_transforms.is_empty():
		var lamp_mesh := BoxMesh.new()
		lamp_mesh.size = Vector3(0.28, 0.14, 1.45)
		var lamp_mat := StandardMaterial3D.new()
		lamp_mat.albedo_color = Color("#FFD499")
		lamp_mat.emission_enabled = true
		lamp_mat.emission = Color("#FFB86B")
		lamp_mat.emission_energy_multiplier = 2.4
		lamp_mat.roughness = 0.25
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = lamp_mesh
		mm.instance_count = lamp_transforms.size()
		for i in range(lamp_transforms.size()):
			mm.set_instance_transform(i, lamp_transforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "TunnelLamps"
		mmi.multimesh = mm
		mmi.material_override = lamp_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

	for i in range(light_positions.size()):
		var light := OmniLight3D.new()
		light.name = "TunnelLight_" + str(i)
		light.position = light_positions[i]
		light.light_color = Color("#FFC47E")
		light.light_energy = 1.65
		light.omni_range = 24.0
		light.shadow_enabled = false
		add_child(light)

	return spans


func _parse_spans(raw_tunnels: Array, total_length_m: float) -> Array[Vector2]:
	var spans: Array[Vector2] = []
	for item in raw_tunnels:
		if not (item is Dictionary):
			continue
		var entry: Dictionary = item
		var start_m: float = clampf(float(entry.get("start_m", 0.0)), 0.0, total_length_m)
		var end_m: float = clampf(float(entry.get("end_m", 0.0)), 0.0, total_length_m)
		if end_m - start_m >= 5.0:
			spans.append(Vector2(start_m, end_m))
	spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	return spans


func _sample_frame(sample_fn: Callable, dist_m: float) -> Dictionary:
	var s: Dictionary = sample_fn.call(dist_m)
	var pos := Vector3(float(s.get("x", 0.0)), float(s.get("y", 0.0)), float(s.get("z", 0.0)))
	var fwd := Vector3(float(s.get("forward_x", 0.0)), 0.0, float(s.get("forward_z", -1.0)))
	if fwd.length_squared() < 1e-6:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	return {"pos": pos, "fwd": fwd, "right": right}


func _profile_points(frame: Dictionary, half_w: float, base_y: float, rise_m: float) -> Array[Vector3]:
	var pos: Vector3 = frame["pos"]
	var right: Vector3 = frame["right"]
	var pts: Array[Vector3] = []
	pts.append(pos - right * half_w + Vector3(0.0, base_y, 0.0))
	for i in range(ARC_SEGMENTS + 1):
		var angle: float = PI - (PI * float(i) / float(ARC_SEGMENTS))
		var lat: float = cos(angle) * half_w
		var up: float = SPRINGLINE_Y + sin(angle) * rise_m
		pts.append(pos + right * lat + Vector3(0.0, up, 0.0))
	pts.append(pos + right * half_w + Vector3(0.0, base_y, 0.0))
	return pts


func _emit_portal(
	st: SurfaceTool,
	frame: Dictionary,
	dir_sign: float,
	face_col: Color,
	trim_col: Color,
	side_col: Color
) -> void:
	var pos: Vector3 = frame["pos"]
	var fwd: Vector3 = frame["fwd"]
	var right: Vector3 = frame["right"]
	var outward: Vector3 = fwd * dir_sign
	var front_pos: Vector3 = pos + outward * PORTAL_DEPTH_M
	var front_frame: Dictionary = {
		"pos": front_pos,
		"fwd": fwd,
		"right": right,
	}
	var back_offset: Vector3 = -outward * PORTAL_DEPTH_M
	var center_axis: Vector3 = front_pos + Vector3(0.0, SPRINGLINE_Y * 0.5, 0.0)

	var inner_front: Array[Vector3] = _profile_points(front_frame, INNER_HALF_W, PORTAL_BOT_Y, VAULT_RISE_M)
	var outer_front: Array[Vector3] = _profile_outer_portal(front_pos, right)
	var trim_front: Array[Vector3] = _profile_points(front_frame, INNER_HALF_W + 0.55, PORTAL_BOT_Y, VAULT_RISE_M + 0.55)

	for i in range(inner_front.size() - 1):
		var in_mid: Vector3 = (inner_front[i] + inner_front[i + 1]) * 0.5
		var soffit_n: Vector3 = (center_axis - in_mid).normalized()
		if soffit_n.length_squared() < 1e-4:
			soffit_n = Vector3.DOWN
		var out_mid: Vector3 = (outer_front[i] + outer_front[i + 1]) * 0.5
		var side_n: Vector3 = (out_mid - center_axis).normalized()
		if side_n.length_squared() < 1e-4:
			side_n = Vector3.UP

		# Recessed stone voussoir ring around the opening.
		_emit_quad_oriented(st, inner_front[i], trim_front[i], inner_front[i + 1], trim_front[i + 1], outward, trim_col)
		# Main sandstone facade stretching from the voussoir ring to the rectangular headwall frame.
		_emit_quad_oriented(st, trim_front[i], outer_front[i], trim_front[i + 1], outer_front[i + 1], outward, face_col)
		# Inner soffit reveal spanning portal depth.
		_emit_quad_oriented(st, inner_front[i], inner_front[i] + back_offset, inner_front[i + 1], inner_front[i + 1] + back_offset, soffit_n, side_col)
		# Outer stone headwall top & side thickness.
		_emit_quad_oriented(st, outer_front[i], outer_front[i] + back_offset, outer_front[i + 1], outer_front[i + 1] + back_offset, side_n, side_col)


func _profile_outer_portal(pos: Vector3, right: Vector3) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	pts.append(pos - right * PORTAL_HALF_W + Vector3(0.0, PORTAL_BOT_Y, 0.0))
	for i in range(ARC_SEGMENTS + 1):
		var angle: float = PI - (PI * float(i) / float(ARC_SEGMENTS))
		var rx: float = cos(angle)
		var ry: float = sin(angle)
		var top_blend: float = clampf(ry * 1.15, 0.0, 1.0)
		var lat: float = clampf(rx * 1.35, -1.0, 1.0) * PORTAL_HALF_W
		var up: float = lerpf(SPRINGLINE_Y, PORTAL_TOP_Y, top_blend)
		if i == 0:
			lat = -PORTAL_HALF_W
			up = SPRINGLINE_Y
		elif i == ARC_SEGMENTS:
			lat = PORTAL_HALF_W
			up = SPRINGLINE_Y
		pts.append(pos + right * lat + Vector3(0.0, up, 0.0))
	pts.append(pos + right * PORTAL_HALF_W + Vector3(0.0, PORTAL_BOT_Y, 0.0))
	return pts


func _emit_quad_oriented(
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
	for v in verts:
		st.set_color(col)
		st.add_vertex(v)
