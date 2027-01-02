extends Node3D
class_name RoadEdgeKit

# Spline-driven modular roadside kit (US-3.1, ADR-005).
# Conditional placement keeps flat open stretches clean with gravel shoulders and grass transitions:
#   - Dry-stone retaining wall: placed only when an OSM barrier (retaining_wall|wall) overlaps
#     the flank OR cross-road cut/fill |delta_y| >= 1.5 m at 6–12 m.
#   - Low stone curb + double-rail timber guardrail: placed only at coastal/steep drop-offs.

const ROAD_HALF_W: float = 5.0
const WALL_SHOULDER_BUFFER_M: float = 1.25
const GUARDRAIL_SHOULDER_BUFFER_M: float = 1.15
const BARRIER_CLEARANCE_MARGIN_M: float = 0.75
const BOLLARD_OUTER_OFFSET_M: float = 2.35
const MITER_CLAMP: float = 1.65
const BOLLARD_STRAIGHT_INTERVAL: float = 48.0
const BOLLARD_CORNER_INTERVAL: float = 18.0
const STONE_SHADER_PATH: String = "res://shaders/dry_stone_wall.gdshader"
const RETAINING_DELTA_Y_M: float = 1.5
const DROPOFF_DELTA_Y_M: float = 1.5
const COAST_DROP_HEIGHT_M: float = 1.1
const COAST_TERRAIN_MAX_Y: float = 1.2
const BARRIER_OVERLAP_DIST_M: float = 8.0


func build(
	waypoints: Array[Dictionary],
	total_length_m: float,
	sample_fn: Callable,
	terrain_fn: Callable,
	osm_barriers: Array = [],
	tunnel_spans: Array[Vector2] = [],
	mitered_frames: Array[Dictionary] = [],
	other_road_dist_fn: Callable = Callable()
) -> Dictionary:
	var stats: Dictionary = {
		"retaining_segs": 0,
		"guardrail_segs": 0,
		"open_segs": 0,
		"walls_clipped": 0,
		"bollards_clipped": 0,
	}
	var frames: Array[Dictionary] = mitered_frames
	if frames.size() < 2:
		if waypoints.size() < 2:
			return stats
		frames = _compute_fallback_miter_frames(waypoints)
	var barrier_segs: PackedVector2Array = _extract_wall_barrier_segments(osm_barriers)
	stats = _build_walls_and_guardrails(frames, terrain_fn, barrier_segs, tunnel_spans, other_road_dist_fn)
	stats["bollards_clipped"] = _build_chevron_bollards(total_length_m, sample_fn, tunnel_spans, other_road_dist_fn)
	return stats


func _compute_fallback_miter_frames(waypoints: Array[Dictionary]) -> Array[Dictionary]:
	var n: int = waypoints.size()
	var frames: Array[Dictionary] = []
	var seg_rights: Array[Vector3] = []
	var seg_fwds: Array[Vector3] = []
	for i in range(n - 1):
		var a: Vector3 = _wp_pos(waypoints[i])
		var b: Vector3 = _wp_pos(waypoints[i + 1])
		var d: Vector3 = b - a
		d.y = 0.0
		if d.length_squared() < 1e-6:
			d = seg_fwds[seg_fwds.size() - 1] if not seg_fwds.is_empty() else Vector3.FORWARD
		else:
			d = d.normalized()
		seg_fwds.append(d)
		seg_rights.append(d.cross(Vector3.UP).normalized())
	var dist_accum: float = 0.0
	for i in range(n):
		var p: Vector3 = _wp_pos(waypoints[i])
		if i > 0:
			dist_accum += p.distance_to(_wp_pos(waypoints[i - 1]))
		var r_prev: Vector3 = seg_rights[maxi(0, i - 1)]
		var r_next: Vector3 = seg_rights[mini(seg_rights.size() - 1, i)]
		var f_prev: Vector3 = seg_fwds[maxi(0, i - 1)]
		var f_next: Vector3 = seg_fwds[mini(seg_fwds.size() - 1, i)]
		var fwd_avg: Vector3 = f_prev + f_next
		fwd_avg.y = 0.0
		var fwd: Vector3 = fwd_avg.normalized() if fwd_avg.length_squared() > 1e-6 else f_next
		var miter: Vector3 = r_prev + r_next
		miter.y = 0.0
		var right_miter: Vector3 = miter.normalized() if miter.length_squared() > 1e-6 else r_next
		var denom: float = maxf(right_miter.dot(r_next), 1.0 / MITER_CLAMP)
		var miter_scale: float = clampf(1.0 / denom, 1.0, MITER_CLAMP)
		frames.append({
			"pos": p,
			"dist": dist_accum,
			"fwd": fwd,
			"right_miter": right_miter,
			"miter_scale": miter_scale,
		})
	return frames


func _in_tunnel(dist_m: float, tunnel_spans: Array[Vector2], pad_m: float = 1.5) -> bool:
	for span in tunnel_spans:
		if dist_m >= span.x - pad_m and dist_m <= span.y + pad_m:
			return true
	return false


func _extract_wall_barrier_segments(osm_barriers: Array) -> PackedVector2Array:
	var segs := PackedVector2Array()
	for item in osm_barriers:
		if not (item is Dictionary):
			continue
		var entry: Dictionary = item
		var kind: String = str(entry.get("kind", "wall"))
		if kind != "retaining_wall" and kind != "wall":
			continue
		var pts_var: Variant = entry.get("points", [])
		if not (pts_var is Array) or (pts_var as Array).size() < 2:
			continue
		var pts: Array = pts_var as Array
		for i in range(pts.size() - 1):
			var a_raw: Variant = pts[i]
			var b_raw: Variant = pts[i + 1]
			if a_raw is Array and b_raw is Array and (a_raw as Array).size() >= 2 and (b_raw as Array).size() >= 2:
				var a2 := Vector2(float(a_raw[0]), float(a_raw[1]))
				var b2 := Vector2(float(b_raw[0]), float(b_raw[1]))
				if a2.distance_squared_to(b2) > 0.04:
					segs.append(a2)
					segs.append(b2)
	return segs


func _has_nearby_barrier(px: float, pz: float, barrier_segs: PackedVector2Array, max_dist_m: float) -> bool:
	var n: int = barrier_segs.size()
	if n < 2:
		return false
	var max_sq: float = max_dist_m * max_dist_m
	var p := Vector2(px, pz)
	var i: int = 0
	while i < n - 1:
		var a: Vector2 = barrier_segs[i]
		var b: Vector2 = barrier_segs[i + 1]
		var ab: Vector2 = b - a
		var len_sq: float = maxf(ab.length_squared(), 1e-4)
		var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
		var closest: Vector2 = a + ab * t
		if p.distance_squared_to(closest) <= max_sq:
			return true
		i += 2
	return false


func _point_encroaches_other_road(
	px: float,
	pz: float,
	ref_dist_m: float,
	ref_fwd: Vector3,
	other_road_dist_fn: Callable,
	min_clearance_m: float
) -> bool:
	if not other_road_dist_fn.is_valid():
		return false
	var d_other: float = float(other_road_dist_fn.call(px, pz, ref_dist_m, ref_fwd.x, ref_fwd.z))
	return d_other < min_clearance_m


func _barrier_span_encroaches_other_road(
	a_in: Vector3,
	b_in: Vector3,
	a_out: Vector3,
	b_out: Vector3,
	ref_dist_m: float,
	ref_fwd: Vector3,
	other_road_dist_fn: Callable,
	min_clearance_m: float
) -> bool:
	if not other_road_dist_fn.is_valid():
		return false
	var mid_in: Vector3 = (a_in + b_in) * 0.5
	var mid_out: Vector3 = (a_out + b_out) * 0.5
	var samples: Array[Vector3] = [a_in, b_in, mid_in, a_out, b_out, mid_out]
	for p in samples:
		if _point_encroaches_other_road(p.x, p.z, ref_dist_m, ref_fwd, other_road_dist_fn, min_clearance_m):
			return true
	return false


func _build_walls_and_guardrails(
	frames: Array[Dictionary],
	terrain_fn: Callable,
	barrier_segs: PackedVector2Array,
	tunnel_spans: Array[Vector2],
	other_road_dist_fn: Callable
) -> Dictionary:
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
	var retaining_segs: int = 0
	var guardrail_segs: int = 0
	var open_segs: int = 0
	var walls_clipped: int = 0
	var min_non_adj_clearance_m: float = ROAD_HALF_W + BARRIER_CLEARANCE_MARGIN_M

	var wall_course_a := Color("#9A8E7A")
	var wall_course_b := Color("#857966")
	var wall_shadow := Color("#675D4E")
	var mortar_dark := Color("#4F473B")
	var cap_col := Color("#BFB49F")

	var next_pilaster_d_l: float = 18.0
	var next_pilaster_d_r: float = 24.0
	var next_post_d_l: float = 0.0
	var next_post_d_r: float = 0.0
	var next_pier_d_l: float = 0.0
	var next_pier_d_r: float = 0.0

	var sample_near_off: float = ROAD_HALF_W + 2.5
	var sample_far_off: float = ROAD_HALF_W + 8.5
	var barrier_check_off: float = ROAD_HALF_W + 1.5

	for i in range(frames.size() - 1):
		var fa: Dictionary = frames[i]
		var fb: Dictionary = frames[i + 1]
		var a: Vector3 = fa["pos"]
		var b: Vector3 = fb["pos"]
		var dist_a: float = float(fa["dist"])
		var dist_b: float = float(fb["dist"])
		var miter_ra: Vector3 = (fa["right_miter"] as Vector3) * float(fa["miter_scale"])
		var miter_rb: Vector3 = (fb["right_miter"] as Vector3) * float(fb["miter_scale"])

		var fwd: Vector3 = b - a
		fwd.y = 0.0
		if fwd.length_squared() < 1e-4:
			continue
		var seg_len: float = fwd.length()
		fwd = fwd / seg_len
		var right: Vector3 = fwd.cross(Vector3.UP).normalized()
		var mid: Vector3 = (a + b) * 0.5
		var rail_basis := Basis(right, Vector3.UP, -fwd)
		var seg_mid_dist: float = (dist_a + dist_b) * 0.5
		if _in_tunnel(seg_mid_dist, tunnel_spans):
			continue

		# Sample cross-road terrain beyond the widened 5.0 m road half-width to detect cuts/drop-offs.
		var l6: float = float(terrain_fn.call(mid.x - right.x * sample_near_off, mid.z - right.z * sample_near_off, seg_mid_dist))
		var l12: float = float(terrain_fn.call(mid.x - right.x * sample_far_off, mid.z - right.z * sample_far_off, seg_mid_dist))
		var r6: float = float(terrain_fn.call(mid.x + right.x * sample_near_off, mid.z + right.z * sample_near_off, seg_mid_dist))
		var r12: float = float(terrain_fn.call(mid.x + right.x * sample_far_off, mid.z + right.z * sample_far_off, seg_mid_dist))

		var dl6: float = (l6 - mid.y) if l6 > -9000.0 else 0.0
		var dl12: float = (l12 - mid.y) if l12 > -9000.0 else 0.0
		var dr6: float = (r6 - mid.y) if r6 > -9000.0 else 0.0
		var dr12: float = (r12 - mid.y) if r12 > -9000.0 else 0.0

		var left_barrier: bool = _has_nearby_barrier(mid.x - right.x * barrier_check_off, mid.z - right.z * barrier_check_off, barrier_segs, BARRIER_OVERLAP_DIST_M)
		var right_barrier: bool = _has_nearby_barrier(mid.x + right.x * barrier_check_off, mid.z + right.z * barrier_check_off, barrier_segs, BARRIER_OVERLAP_DIST_M)

		var left_cut_wall: bool = left_barrier or maxf(dl6, dl12) >= RETAINING_DELTA_Y_M
		var right_cut_wall: bool = right_barrier or maxf(dr6, dr12) >= RETAINING_DELTA_Y_M

		var left_coast_drop: bool = (l12 > -9000.0 and l12 <= COAST_TERRAIN_MAX_Y and -dl12 >= COAST_DROP_HEIGHT_M)
		var right_coast_drop: bool = (r12 > -9000.0 and r12 <= COAST_TERRAIN_MAX_Y and -dr12 >= COAST_DROP_HEIGHT_M)
		var left_guardrail: bool = (not left_cut_wall) and (minf(dl6, dl12) <= -DROPOFF_DELTA_Y_M or left_coast_drop)
		var right_guardrail: bool = (not right_cut_wall) and (minf(dr6, dr12) <= -DROPOFF_DELTA_Y_M or right_coast_drop)

		var seg_has_any: bool = false
		var tone_flip: bool = (int(floor(seg_mid_dist / 5.0)) % 2 == 0)
		var low_c: Color = wall_course_b if tone_flip else wall_course_a
		var high_c: Color = wall_course_a if tone_flip else wall_course_b

		# Left flank: continuous mitered retaining wall or curb + timber guardrail.
		if left_cut_wall:
			var w_off: float = ROAD_HALF_W + WALL_SHOULDER_BUFFER_M
			var w_thick: float = 0.84
			var w_sink: float = clampf(maxf(2.2, maxf(-dl6, -dl12) + 1.2), 2.2, 10.0)
			var w_vis_h: float = 0.92 if maxf(dl6, dl12) >= RETAINING_DELTA_Y_M else 0.72
			var w_h: float = w_vis_h + w_sink
			var la0: Vector3 = a - miter_ra * w_off + Vector3(0.0, -w_sink, 0.0)
			var lb0: Vector3 = b - miter_rb * w_off + Vector3(0.0, -w_sink, 0.0)
			var la1: Vector3 = a - miter_ra * (w_off + w_thick) + Vector3(0.0, -w_sink, 0.0)
			var lb1: Vector3 = b - miter_rb * (w_off + w_thick) + Vector3(0.0, -w_sink, 0.0)
			if _barrier_span_encroaches_other_road(la0, lb0, la1, lb1, seg_mid_dist, fwd, other_road_dist_fn, min_non_adj_clearance_m):
				walls_clipped += 1
			else:
				var ca0: Vector3 = a - miter_ra * (w_off - 0.07) + Vector3(0.0, -w_sink, 0.0)
				var cb0: Vector3 = b - miter_rb * (w_off - 0.07) + Vector3(0.0, -w_sink, 0.0)
				var ca1: Vector3 = a - miter_ra * (w_off + w_thick + 0.07) + Vector3(0.0, -w_sink, 0.0)
				var cb1: Vector3 = b - miter_rb * (w_off + w_thick + 0.07) + Vector3(0.0, -w_sink, 0.0)
				_emit_coursed_wall_segment(stone_st, cap_st, la0, lb0, la1, lb1, ca0, cb0, ca1, cb1, -right, right, w_h, low_c, high_c, wall_shadow, mortar_dark, cap_col)
				stone_quads += 1
				retaining_segs += 1
				seg_has_any = true
				if dist_b >= next_pilaster_d_l:
					var pil_pos: Vector3 = (la0 + lb0) * 0.5 + right * 0.06 + Vector3(0.0, w_sink + w_vis_h * 0.5 - 0.58, 0.0)
					var pil_basis: Basis = rail_basis * Basis.from_scale(Vector3(0.46, w_vis_h + 1.44, 0.72))
					pilaster_transforms.append(Transform3D(pil_basis, pil_pos))
					next_pilaster_d_l = dist_b + 24.0
		elif left_guardrail:
			var g_off_l: float = ROAD_HALF_W + GUARDRAIL_SHOULDER_BUFFER_M
			var gl_a0: Vector3 = a - miter_ra * g_off_l
			var gl_b0: Vector3 = b - miter_rb * g_off_l
			var gl_a1: Vector3 = a - miter_ra * (g_off_l + 0.56)
			var gl_b1: Vector3 = b - miter_rb * (g_off_l + 0.56)
			if _barrier_span_encroaches_other_road(gl_a0, gl_b0, gl_a1, gl_b1, seg_mid_dist, fwd, other_road_dist_fn, min_non_adj_clearance_m):
				walls_clipped += 1
			else:
				var emit_post: bool = dist_a >= next_post_d_l
				var emit_pier: bool = dist_a >= next_pier_d_l
				_emit_guardrail_side(
					a, b, miter_ra, miter_rb, right, -1.0,
					stone_st, cap_st, rail_transforms, lower_rail_transforms, post_transforms, pier_transforms,
					emit_post, emit_pier,
					wall_course_b, wall_course_a, wall_shadow, mortar_dark, cap_col
				)
				if emit_post:
					next_post_d_l = dist_a + 5.0
				if emit_pier:
					next_pier_d_l = dist_a + 20.0
				stone_quads += 1
				guardrail_segs += 1
				seg_has_any = true

		# Right flank: continuous mitered retaining wall or curb + timber guardrail.
		if right_cut_wall:
			var rw_off: float = ROAD_HALF_W + WALL_SHOULDER_BUFFER_M
			var rw_thick: float = 0.84
			var rw_sink: float = clampf(maxf(2.2, maxf(-dr6, -dr12) + 1.2), 2.2, 10.0)
			var rw_vis_h: float = 0.92 if maxf(dr6, dr12) >= RETAINING_DELTA_Y_M else 0.72
			var rw_h: float = rw_vis_h + rw_sink
			var ra_w0: Vector3 = a + miter_ra * rw_off + Vector3(0.0, -rw_sink, 0.0)
			var rb_w0: Vector3 = b + miter_rb * rw_off + Vector3(0.0, -rw_sink, 0.0)
			var ra_w1: Vector3 = a + miter_ra * (rw_off + rw_thick) + Vector3(0.0, -rw_sink, 0.0)
			var rb_w1: Vector3 = b + miter_rb * (rw_off + rw_thick) + Vector3(0.0, -rw_sink, 0.0)
			if _barrier_span_encroaches_other_road(ra_w0, rb_w0, ra_w1, rb_w1, seg_mid_dist, fwd, other_road_dist_fn, min_non_adj_clearance_m):
				walls_clipped += 1
			else:
				var rca0: Vector3 = a + miter_ra * (rw_off - 0.07) + Vector3(0.0, -rw_sink, 0.0)
				var rcb0: Vector3 = b + miter_rb * (rw_off - 0.07) + Vector3(0.0, -rw_sink, 0.0)
				var rca1: Vector3 = a + miter_ra * (rw_off + rw_thick + 0.07) + Vector3(0.0, -rw_sink, 0.0)
				var rcb1: Vector3 = b + miter_rb * (rw_off + rw_thick + 0.07) + Vector3(0.0, -rw_sink, 0.0)
				_emit_coursed_wall_segment(stone_st, cap_st, ra_w0, rb_w0, ra_w1, rb_w1, rca0, rcb0, rca1, rcb1, right, -right, rw_h, low_c, high_c, wall_shadow, mortar_dark, cap_col)
				stone_quads += 1
				retaining_segs += 1
				seg_has_any = true
				if dist_b >= next_pilaster_d_r:
					var rpil_pos: Vector3 = (ra_w0 + rb_w0) * 0.5 - right * 0.06 + Vector3(0.0, rw_sink + rw_vis_h * 0.5 - 0.58, 0.0)
					var rpil_basis: Basis = rail_basis * Basis.from_scale(Vector3(0.46, rw_vis_h + 1.44, 0.72))
					pilaster_transforms.append(Transform3D(rpil_basis, rpil_pos))
					next_pilaster_d_r = dist_b + 24.0
		elif right_guardrail:
			var g_off_r: float = ROAD_HALF_W + GUARDRAIL_SHOULDER_BUFFER_M
			var gr_a0: Vector3 = a + miter_ra * g_off_r
			var gr_b0: Vector3 = b + miter_rb * g_off_r
			var gr_a1: Vector3 = a + miter_ra * (g_off_r + 0.56)
			var gr_b1: Vector3 = b + miter_rb * (g_off_r + 0.56)
			if _barrier_span_encroaches_other_road(gr_a0, gr_b0, gr_a1, gr_b1, seg_mid_dist, fwd, other_road_dist_fn, min_non_adj_clearance_m):
				walls_clipped += 1
			else:
				var emit_rpost: bool = dist_a >= next_post_d_r
				var emit_rpier: bool = dist_a >= next_pier_d_r
				_emit_guardrail_side(
					a, b, miter_ra, miter_rb, right, 1.0,
					stone_st, cap_st, rail_transforms, lower_rail_transforms, post_transforms, pier_transforms,
					emit_rpost, emit_rpier,
					wall_course_b, wall_course_a, wall_shadow, mortar_dark, cap_col
				)
				if emit_rpost:
					next_post_d_r = dist_a + 5.0
				if emit_rpier:
					next_pier_d_r = dist_a + 20.0
				stone_quads += 1
				guardrail_segs += 1
				seg_has_any = true

		if not seg_has_any:
			open_segs += 1

	var stone_mat := ShaderMaterial.new()
	stone_mat.shader = preload(STONE_SHADER_PATH)

	if stone_quads > 0:
		stone_st.generate_normals()
		var stone_mi := MeshInstance3D.new()
		stone_mi.name = "DryStoneWalls"
		stone_mi.mesh = stone_st.commit()
		stone_mi.material_override = stone_mat
		add_child(stone_mi)

		cap_st.generate_normals()
		var cap_mi := MeshInstance3D.new()
		cap_mi.name = "WallCopingCaps"
		cap_mi.mesh = cap_st.commit()
		cap_mi.material_override = stone_mat
		add_child(cap_mi)

	if not pilaster_transforms.is_empty():
		var pil_box := BoxMesh.new()
		pil_box.size = Vector3.ONE
		add_child(_make_multimesh("WallButtressPilasters", pil_box, stone_mat, pilaster_transforms))

	if not pier_transforms.is_empty():
		var pier_box := BoxMesh.new()
		pier_box.size = Vector3.ONE
		add_child(_make_multimesh("CoastalParapetPiers", pier_box, stone_mat, pier_transforms))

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

	return {
		"retaining_segs": retaining_segs,
		"guardrail_segs": guardrail_segs,
		"open_segs": open_segs,
		"walls_clipped": walls_clipped,
		"bollards_clipped": 0,
	}


func _emit_guardrail_side(
	a: Vector3,
	b: Vector3,
	miter_ra: Vector3,
	miter_rb: Vector3,
	right: Vector3,
	side_sign: float,
	stone_st: SurfaceTool,
	cap_st: SurfaceTool,
	rail_transforms: Array[Transform3D],
	lower_rail_transforms: Array[Transform3D],
	post_transforms: Array[Transform3D],
	pier_transforms: Array[Transform3D],
	emit_post: bool,
	emit_pier: bool,
	c_low: Color,
	c_high: Color,
	c_shadow: Color,
	c_mortar: Color,
	c_cap: Color
) -> void:
	var out_dir: Vector3 = right * side_sign
	var in_dir: Vector3 = -out_dir
	var ma: Vector3 = miter_ra * side_sign
	var mb: Vector3 = miter_rb * side_sign
	var curb_off: float = ROAD_HALF_W + GUARDRAIL_SHOULDER_BUFFER_M
	var curb_thick: float = 0.56
	var curb_sink: float = 1.80
	var ra0: Vector3 = a + ma * curb_off + Vector3(0.0, -curb_sink, 0.0)
	var rb0: Vector3 = b + mb * curb_off + Vector3(0.0, -curb_sink, 0.0)
	var ra1: Vector3 = a + ma * (curb_off + curb_thick) + Vector3(0.0, -curb_sink, 0.0)
	var rb1: Vector3 = b + mb * (curb_off + curb_thick) + Vector3(0.0, -curb_sink, 0.0)
	var ca0: Vector3 = a + ma * (curb_off - 0.07) + Vector3(0.0, -curb_sink, 0.0)
	var cb0: Vector3 = b + mb * (curb_off - 0.07) + Vector3(0.0, -curb_sink, 0.0)
	var ca1: Vector3 = a + ma * (curb_off + curb_thick + 0.07) + Vector3(0.0, -curb_sink, 0.0)
	var cb1: Vector3 = b + mb * (curb_off + curb_thick + 0.07) + Vector3(0.0, -curb_sink, 0.0)
	_emit_coursed_wall_segment(stone_st, cap_st, ra0, rb0, ra1, rb1, ca0, cb0, ca1, cb1, out_dir, in_dir, 0.24 + curb_sink, c_low, c_high, c_shadow, c_mortar, c_cap)

	var rail_center_off: float = curb_off + 0.28
	var rail_a: Vector3 = a + ma * rail_center_off
	var rail_b: Vector3 = b + mb * rail_center_off
	var rail_vec: Vector3 = rail_b - rail_a
	var rail_horiz := Vector3(rail_vec.x, 0.0, rail_vec.z)
	var rail_len: float = maxf(rail_horiz.length(), 0.05)
	var rail_fwd: Vector3 = rail_horiz / rail_len
	var rail_right: Vector3 = rail_fwd.cross(Vector3.UP).normalized()
	var rail_basis := Basis(rail_right, Vector3.UP, -rail_fwd)
	var rail_mid: Vector3 = (rail_a + rail_b) * 0.5
	var rail_pos_hi: Vector3 = rail_mid + Vector3(0.0, 0.76, 0.0)
	var rail_pos_lo: Vector3 = rail_mid + Vector3(0.0, 0.48, 0.0)
	var beam_scale := Vector3(0.14, 0.14, rail_len + 0.22)
	rail_transforms.append(Transform3D(rail_basis * Basis.from_scale(beam_scale), rail_pos_hi))
	lower_rail_transforms.append(Transform3D(rail_basis * Basis.from_scale(Vector3(0.11, 0.10, rail_len + 0.22)), rail_pos_lo))
	if emit_post:
		post_transforms.append(Transform3D(rail_basis, rail_a + Vector3(0.0, 0.48, 0.0)))
	if emit_pier:
		var pier_pos: Vector3 = rail_a + Vector3(0.0, 0.56, 0.0)
		var pier_basis: Basis = rail_basis * Basis.from_scale(Vector3(0.56, 1.06, 0.62))
		pier_transforms.append(Transform3D(pier_basis, pier_pos))


func _emit_coursed_wall_segment(
	stone_st: SurfaceTool,
	cap_st: SurfaceTool,
	a_in: Vector3,
	b_in: Vector3,
	a_out: Vector3,
	b_out: Vector3,
	cap_a_in: Vector3,
	cap_b_in: Vector3,
	cap_a_out: Vector3,
	cap_b_out: Vector3,
	out_dir: Vector3,
	in_dir: Vector3,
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

	# Road-facing wall face split into 2 stone courses + recessed dark mortar shadow line.
	_emit_quad_oriented(stone_st, a_in, b_in, a_in + h_low, b_in + h_low, in_dir, c_low)
	_emit_quad_oriented(stone_st, a_in + h_low, b_in + h_low, a_in + h_seam, b_in + h_seam, in_dir, c_mortar)
	_emit_quad_oriented(stone_st, a_in + h_seam, b_in + h_seam, a_in + h_vec, b_in + h_vec, in_dir, c_high)

	# Outer face facing terrain/sea.
	_emit_quad_oriented(stone_st, b_out, a_out, b_out + h_vec, a_out + h_vec, out_dir, c_dark)

	# Continuous mitered limestone coping cap overhanging both sides of the wall.
	var cap_h := Vector3(0.0, 0.14, 0.0)
	var ca0: Vector3 = cap_a_in + h_vec
	var cb0: Vector3 = cap_b_in + h_vec
	var ca1: Vector3 = cap_a_out + h_vec
	var cb1: Vector3 = cap_b_out + h_vec
	_emit_quad_oriented(cap_st, ca0 + cap_h, cb0 + cap_h, ca1 + cap_h, cb1 + cap_h, Vector3.UP, c_cap)
	_emit_quad_oriented(cap_st, ca0, cb0, ca0 + cap_h, cb0 + cap_h, in_dir, c_cap.darkened(0.10))
	_emit_quad_oriented(cap_st, ca1, cb1, ca1 + cap_h, cb1 + cap_h, out_dir, c_cap.darkened(0.22))


func _build_chevron_bollards(
	total_length_m: float,
	sample_fn: Callable,
	tunnel_spans: Array[Vector2],
	other_road_dist_fn: Callable
) -> int:
	if total_length_m < 20.0:
		return 0
	var pillar_xf: Array[Transform3D] = []
	var band_xf: Array[Transform3D] = []
	var cap_xf: Array[Transform3D] = []
	var clipped: int = 0
	var min_bollard_clearance_m: float = ROAD_HALF_W + 1.0

	var d: float = 16.0
	while d < total_length_m - 6.0:
		if _in_tunnel(d, tunnel_spans):
			d += BOLLARD_STRAIGHT_INTERVAL * 0.5
			continue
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
			var base: Vector3 = pos + right * (side * (ROAD_HALF_W + BOLLARD_OUTER_OFFSET_M))
			if _point_encroaches_other_road(base.x, base.z, d, fwd, other_road_dist_fn, min_bollard_clearance_m):
				clipped += 1
				continue
			pillar_xf.append(Transform3D(b, base + Vector3(0.0, 0.44, 0.0)))
			band_xf.append(Transform3D(b, base + Vector3(0.0, 0.72, 0.0)))
			cap_xf.append(Transform3D(b, base + Vector3(0.0, 0.97, 0.0)))

		d += BOLLARD_CORNER_INTERVAL if is_corner else BOLLARD_STRAIGHT_INTERVAL

	if pillar_xf.is_empty():
		return clipped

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
	return clipped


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
