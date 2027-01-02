extends Node3D
class_name SectorWorldBuilder

# Data-driven builder for OSM-derived sector_world.json features (buildings & dry-stone barriers).
# Keeps geometry batched into minimal Mobile-safe draw calls, sinks plinths below sloping DEM
# ground so nothing floats, and resolves optional overrides via MallorcaPluginResolver.

const STONE_SHADER_PATH: String = "res://shaders/dry_stone_wall.gdshader"
const BUILDING_SINK_M: float = 2.5
const MAX_BUILDING_SLOPE_RELIEF_M: float = 7.5
const MAX_FOUNDATION_DROP_M: float = 6.5
const MAX_BARRIER_SLOPE_RATIO: float = 1.4
const BARRIER_SINK_M: float = 1.4
const ROOF_OVERHANG_M: float = 0.28
const ROOF_PITCH_RATIO: float = 0.28
const MIN_ROAD_EXTRA_SETBACK_M: float = 4.5
const MIN_BUILDING_AREA_M2: float = 12.0
const MAX_BUILDING_AREA_M2: float = 950.0
const MAX_BUILDING_SPAN_M: float = 48.0
const MIN_BUILDING_HEIGHT_M: float = 3.2
const MAX_BUILDING_HEIGHT_M: float = 11.5
const NEAR_ROAD_HEIGHT_CAP_DIST_M: float = 22.0
const NEAR_ROAD_MAX_HEIGHT_M: float = 8.5


func build(
	sector_world: Dictionary,
	terrain_fn: Callable,
	plugin_resolver: MallorcaPluginResolver = null,
	road_dist_fn: Callable = Callable(),
	road_half_width_m: float = 5.0
) -> Dictionary:
	var stats: Dictionary = {
		"buildings": 0,
		"buildings_culled": 0,
		"cull_road": 0,
		"cull_size": 0,
		"cull_terrain": 0,
		"barriers": 0,
		"barriers_culled": 0,
	}
	if sector_world.is_empty():
		return stats

	var buildings_var: Variant = sector_world.get("buildings", [])
	if buildings_var is Array and not (buildings_var as Array).is_empty():
		var b_stats: Dictionary = _build_buildings(
			buildings_var as Array,
			terrain_fn,
			plugin_resolver,
			road_dist_fn,
			road_half_width_m + MIN_ROAD_EXTRA_SETBACK_M
		)
		stats["buildings"] = int(b_stats["kept"])
		stats["buildings_culled"] = int(b_stats["culled"])
		stats["cull_road"] = int(b_stats["cull_road"])
		stats["cull_size"] = int(b_stats["cull_size"])
		stats["cull_terrain"] = int(b_stats["cull_terrain"])

	var barriers_var: Variant = sector_world.get("barriers", [])
	if barriers_var is Array and not (barriers_var as Array).is_empty():
		var bar_stats: Dictionary = _build_barriers(
			barriers_var as Array,
			terrain_fn,
			plugin_resolver,
			road_dist_fn,
			road_half_width_m
		)
		stats["barriers"] = int(bar_stats["kept"])
		stats["barriers_culled"] = int(bar_stats["culled"])

	return stats


func _build_buildings(
	buildings: Array,
	terrain_fn: Callable,
	plugin_resolver: MallorcaPluginResolver,
	road_dist_fn: Callable,
	min_road_clearance_m: float
) -> Dictionary:
	var wall_st := SurfaceTool.new()
	wall_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var roof_st := SurfaceTool.new()
	roof_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var stucco_palette: Array[Color] = [
		Color("#DDD0BC"),
		Color("#D4C4AC"),
		Color("#CBBBA2"),
		Color("#E2D4C0"),
	]
	var roof_palette: Array[Color] = [
		Color("#BE5C3F"),
		Color("#B05338"),
		Color("#C96846"),
	]

	var has_road_check: bool = road_dist_fn.is_valid()
	var kept: int = 0
	var cull_road: int = 0
	var cull_size: int = 0
	var cull_terrain: int = 0

	for item in buildings:
		if not (item is Dictionary):
			continue
		var entry: Dictionary = item
		var poly_var: Variant = entry.get("polygon", [])
		if not (poly_var is Array):
			continue
		var pts_2d: PackedVector2Array = _clean_polygon(poly_var as Array)
		var n: int = pts_2d.size()
		if n < 3:
			cull_size += 1
			continue

		var area_m2: float = _polygon_area_abs(pts_2d)
		var bbox_span_m: float = _polygon_max_span(pts_2d)
		if area_m2 < MIN_BUILDING_AREA_M2 or area_m2 > MAX_BUILDING_AREA_M2 or bbox_span_m > MAX_BUILDING_SPAN_M:
			cull_size += 1
			continue

		var centroid := Vector2.ZERO
		for p in pts_2d:
			centroid += p
		centroid /= float(n)

		var nearest_road_d: float = 999.0
		if has_road_check:
			nearest_road_d = float(road_dist_fn.call(centroid.x, centroid.y))
			if nearest_road_d < min_road_clearance_m:
				cull_road += 1
				continue
			var crowds_road: bool = false
			for i in range(n):
				var p0: Vector2 = pts_2d[i]
				var dv: float = float(road_dist_fn.call(p0.x, p0.y))
				if dv < min_road_clearance_m:
					crowds_road = true
					break
				nearest_road_d = minf(nearest_road_d, dv)
				var p1: Vector2 = pts_2d[(i + 1) % n]
				if p0.distance_squared_to(p1) > 100.0:
					var mid: Vector2 = (p0 + p1) * 0.5
					var dm: float = float(road_dist_fn.call(mid.x, mid.y))
					if dm < min_road_clearance_m:
						crowds_road = true
						break
					nearest_road_d = minf(nearest_road_d, dm)
			if crowds_road:
				cull_road += 1
				continue

		var max_h: float = NEAR_ROAD_MAX_HEIGHT_M if nearest_road_d < NEAR_ROAD_HEIGHT_CAP_DIST_M else MAX_BUILDING_HEIGHT_M
		var height_m: float = clampf(float(entry.get("height_m", 6.5)), MIN_BUILDING_HEIGHT_M, max_h)
		var min_y: float = INF
		var max_y: float = -INF
		for p in pts_2d:
			var ty: float = float(terrain_fn.call(p.x, p.y))
			if ty > -9000.0:
				min_y = minf(min_y, ty)
				max_y = maxf(max_y, ty)
		if min_y == INF:
			cull_terrain += 1
			continue
		var cy: float = float(terrain_fn.call(centroid.x, centroid.y))
		if cy > -9000.0:
			min_y = minf(min_y, cy)
			max_y = maxf(max_y, cy)

		# Cull buildings perched on sheer cliff faces so they never stretch into vertical spikes.
		var slope_relief: float = max_y - min_y
		if slope_relief > MAX_BUILDING_SLOPE_RELIEF_M:
			cull_terrain += 1
			continue

		var ref_y: float = cy if cy > -9000.0 else ((min_y + max_y) * 0.5)
		var base_y: float = maxf(min_y - BUILDING_SINK_M, ref_y - MAX_FOUNDATION_DROP_M)
		var eave_y: float = minf(max_y, ref_y + 2.0) + height_m
		var seed_hash: int = _world_hash(centroid.x, centroid.y)
		var wall_col: Color = stucco_palette[posmod(seed_hash, stucco_palette.size())]
		var wall_dark: Color = wall_col.darkened(0.08)
		var roof_col: Color = roof_palette[posmod(seed_hash >> 3, roof_palette.size())]

		# Extrude perimeter walls with guaranteed outward-facing CW normals.
		for i in range(n):
			var p0: Vector2 = pts_2d[i]
			var p1: Vector2 = pts_2d[(i + 1) % n]
			var edge: Vector2 = p1 - p0
			if edge.length_squared() < 1e-4:
				continue
			var out_2d: Vector2 = (p0 + p1) * 0.5 - centroid
			var edge_n := Vector2(-edge.y, edge.x).normalized()
			if edge_n.dot(out_2d) < 0.0:
				edge_n = -edge_n
			var desired_n := Vector3(edge_n.x, 0.0, edge_n.y)

			var a0 := Vector3(p0.x, base_y, p0.y)
			var b0 := Vector3(p1.x, base_y, p1.y)
			var a1 := Vector3(p0.x, eave_y, p0.y)
			var b1 := Vector3(p1.x, eave_y, p1.y)
			_emit_quad_oriented(wall_st, a0, b0, a1, b1, desired_n, wall_col if (i % 2 == 0) else wall_dark)

		# Low-poly hipped/pyramidal terracotta roof fan with slight eave overhang.
		var avg_r: float = 0.0
		for p in pts_2d:
			avg_r += p.distance_to(centroid)
		avg_r = clampf(avg_r / float(n), 1.5, 11.0)
		var apex := Vector3(centroid.x, eave_y + clampf(avg_r * ROOF_PITCH_RATIO, 0.85, 3.0), centroid.y)

		for i in range(n):
			var p0: Vector2 = pts_2d[i]
			var p1: Vector2 = pts_2d[(i + 1) % n]
			var o0: Vector2 = p0 + (p0 - centroid).normalized() * ROOF_OVERHANG_M
			var o1: Vector2 = p1 + (p1 - centroid).normalized() * ROOF_OVERHANG_M
			var v0 := Vector3(o0.x, eave_y - 0.08, o0.y)
			var v1 := Vector3(o1.x, eave_y - 0.08, o1.y)
			var shade: Color = roof_col.darkened(0.08) if (i % 2 == 1) else roof_col
			_emit_tri_oriented(roof_st, v0, v1, apex, Vector3.UP, shade)

		kept += 1

	var result: Dictionary = {
		"kept": kept,
		"culled": cull_road + cull_size + cull_terrain,
		"cull_road": cull_road,
		"cull_size": cull_size,
		"cull_terrain": cull_terrain,
	}
	if kept == 0:
		return result

	var wall_mat: Material = null
	var roof_mat: Material = null
	if plugin_resolver != null:
		wall_mat = plugin_resolver.resolve_material("props", "building_stucco.tres")
		roof_mat = plugin_resolver.resolve_material("props", "building_roof.tres")

	if wall_mat == null:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.88
		m.cull_mode = BaseMaterial3D.CULL_BACK
		wall_mat = m

	if roof_mat == null:
		var r := StandardMaterial3D.new()
		r.vertex_color_use_as_albedo = true
		r.vertex_color_is_srgb = true
		r.roughness = 0.78
		r.cull_mode = BaseMaterial3D.CULL_BACK
		roof_mat = r

	wall_st.generate_normals()
	var walls_mi := MeshInstance3D.new()
	walls_mi.name = "SectorBuildingsWalls"
	walls_mi.mesh = wall_st.commit()
	walls_mi.material_override = wall_mat
	add_child(walls_mi)

	roof_st.generate_normals()
	var roofs_mi := MeshInstance3D.new()
	roofs_mi.name = "SectorBuildingsRoofs"
	roofs_mi.mesh = roof_st.commit()
	roofs_mi.material_override = roof_mat
	add_child(roofs_mi)

	return result


func _segment_crowds_road(
	a2: Vector2,
	b2: Vector2,
	road_dist_fn: Callable,
	min_clearance_m: float
) -> bool:
	if not road_dist_fn.is_valid():
		return false
	var seg_len: float = a2.distance_to(b2)
	var steps: int = maxi(2, int(ceil(seg_len / 4.0)))
	for s in range(steps + 1):
		var t: float = float(s) / float(steps)
		var p: Vector2 = a2.lerp(b2, t)
		if float(road_dist_fn.call(p.x, p.y)) < min_clearance_m:
			return true
	return false


func _build_barriers(
	barriers: Array,
	terrain_fn: Callable,
	plugin_resolver: MallorcaPluginResolver,
	road_dist_fn: Callable,
	road_clearance_m: float
) -> Dictionary:
	var stone_st := SurfaceTool.new()
	stone_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var col_face := Color("#A29682")
	var col_dark := Color("#786D5C")
	var col_cap := Color("#C2B7A2")
	var segs: int = 0
	var culled: int = 0

	for item in barriers:
		if not (item is Dictionary):
			continue
		var entry: Dictionary = item
		var kind: String = str(entry.get("kind", "wall"))
		var pts_var: Variant = entry.get("points", [])
		if not (pts_var is Array) or (pts_var as Array).size() < 2:
			continue
		var pts: Array = pts_var as Array
		var half_t: float = 0.42 if kind == "retaining_wall" else 0.30
		var wall_h: float = 1.65 if kind == "retaining_wall" else 1.18
		var min_bar_clearance: float = road_clearance_m + half_t + 0.50

		for i in range(pts.size() - 1):
			var a2: Vector2 = _to_vec2(pts[i])
			var b2: Vector2 = _to_vec2(pts[i + 1])
			var dir2: Vector2 = b2 - a2
			if dir2.length_squared() < 0.04:
				continue
			if _segment_crowds_road(a2, b2, road_dist_fn, min_bar_clearance):
				culled += 1
				continue
			var n2: Vector2 = Vector2(-dir2.y, dir2.x).normalized()
			var side_vec := Vector3(n2.x * half_t, 0.0, n2.y * half_t)

			var ya: float = float(terrain_fn.call(a2.x, a2.y))
			var yb: float = float(terrain_fn.call(b2.x, b2.y))
			if ya < -9000.0 or yb < -9000.0:
				continue
			if absf(yb - ya) > dir2.length() * MAX_BARRIER_SLOPE_RATIO:
				continue

			var a_bot := Vector3(a2.x, ya - BARRIER_SINK_M, a2.y)
			var b_bot := Vector3(b2.x, yb - BARRIER_SINK_M, b2.y)
			var a_top := Vector3(a2.x, ya + wall_h, a2.y)
			var b_top := Vector3(b2.x, yb + wall_h, b2.y)

			var n_pos := Vector3(n2.x, 0.0, n2.y)
			var n_neg := -n_pos
			_emit_quad_oriented(stone_st, a_bot + side_vec, b_bot + side_vec, a_top + side_vec, b_top + side_vec, n_pos, col_face)
			_emit_quad_oriented(stone_st, b_bot - side_vec, a_bot - side_vec, b_top - side_vec, a_top - side_vec, n_neg, col_dark)
			_emit_quad_oriented(stone_st, a_top + side_vec, b_top + side_vec, a_top - side_vec, b_top - side_vec, Vector3.UP, col_cap)
			segs += 1

	if segs == 0:
		return {"kept": 0, "culled": culled}

	var stone_mat: Material = null
	if plugin_resolver != null:
		stone_mat = plugin_resolver.resolve_material("props", "dry_stone_wall.tres")
	if stone_mat == null:
		var shader: Shader = plugin_resolver.resolve_shader("props", "dry_stone_wall.gdshader", STONE_SHADER_PATH) if plugin_resolver != null else null
		if shader == null:
			shader = preload(STONE_SHADER_PATH)
		var sm := ShaderMaterial.new()
		sm.shader = shader
		stone_mat = sm

	stone_st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "SectorOsmBarriers"
	mi.mesh = stone_st.commit()
	mi.material_override = stone_mat
	add_child(mi)
	return {"kept": segs, "culled": culled}


func _clean_polygon(raw: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for pt in raw:
		var v: Vector2 = _to_vec2(pt)
		if out.size() > 0 and out[out.size() - 1].distance_squared_to(v) < 0.01:
			continue
		out.append(v)
	if out.size() >= 2 and out[0].distance_squared_to(out[out.size() - 1]) < 0.01:
		out.remove_at(out.size() - 1)
	return out


func _polygon_area_abs(pts: PackedVector2Array) -> float:
	var n: int = pts.size()
	if n < 3:
		return 0.0
	var acc: float = 0.0
	for i in range(n):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		acc += a.x * b.y - b.x * a.y
	return absf(acc) * 0.5


func _polygon_max_span(pts: PackedVector2Array) -> float:
	var min_x: float = INF
	var max_x: float = -INF
	var min_y: float = INF
	var max_y: float = -INF
	for p in pts:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	return maxf(max_x - min_x, max_y - min_y)


func _to_vec2(raw: Variant) -> Vector2:
	if raw is Array and (raw as Array).size() >= 2:
		var a: Array = raw as Array
		return Vector2(float(a[0]), float(a[1]))
	return Vector2.ZERO


func _world_hash(wx: float, wz: float) -> int:
	var ix: int = int(round(wx * 2.0))
	var iz: int = int(round(wz * 2.0))
	var h: int = ix * 374761393 + iz * 668265263
	h = (h ^ (h >> 13)) * 1274126177
	return h ^ (h >> 16)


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


func _emit_tri_oriented(
	st: SurfaceTool,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	desired_normal: Vector3,
	col: Color
) -> void:
	var n: Vector3 = (v2 - v0).cross(v1 - v0)
	var verts: Array[Vector3]
	if n.dot(desired_normal) >= 0.0:
		verts = [v0, v1, v2]
	else:
		verts = [v0, v2, v1]
	for v in verts:
		st.set_color(col)
		st.add_vertex(v)
