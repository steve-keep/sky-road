extends Node3D
class_name FoliageScatter

# Deterministic, sector-seeded GPU-instanced Mediterranean foliage & boulder scatter (US-3.2, ADR-004).
# Enforces strict road-wall clearance, slope clamping, and 4-corner footprint height verification
# so zero trees, shrubs, or limestone boulders float on steep cliff faces or clip through asphalt.

const ROAD_CLEARANCE_M: float = 6.5
const TREE_CLEARANCE_M: float = 8.5
const WIND_SHADER_PATH: String = "res://shaders/foliage_wind.gdshader"


func _is_clear_of_road(wx: float, wz: float, prop_radius_m: float, road_dist_fn: Callable, road_clearance_m: float) -> bool:
	if not road_dist_fn.is_valid():
		return true
	var d_road: float = float(road_dist_fn.call(Vector3(wx, 0.0, wz)))
	return d_road >= (road_clearance_m + prop_radius_m)


func build(
	route_id: String,
	total_length_m: float,
	sample_fn: Callable,
	terrain_fn: Callable,
	zones: Array = [],
	terrain_mask_img: Image = null,
	terrain_bounds: Dictionary = {},
	plugin_resolver: MallorcaPluginResolver = null,
	road_dist_fn: Callable = Callable(),
	road_clearance_m: float = ROAD_CLEARANCE_M
) -> void:
	if total_length_m < 20.0:
		return

	var route_seed: int = int(abs(route_id.hash())) + 1337
	var zone_cache: Array[Dictionary] = _build_zone_cache(zones)

	var olive_xf: Array[Transform3D] = []
	var olive_c: Array[Color] = []
	var pine_xf: Array[Transform3D] = []
	var pine_c: Array[Color] = []
	var cypress_xf: Array[Transform3D] = []
	var cypress_c: Array[Color] = []
	var palm_xf: Array[Transform3D] = []
	var palm_c: Array[Color] = []
	var scrub_xf: Array[Transform3D] = []
	var scrub_c: Array[Color] = []
	var boulder_xf: Array[Transform3D] = []
	var cliff_outcrop_xf: Array[Transform3D] = []
	var grass_xf: Array[Transform3D] = []
	var grass_c: Array[Color] = []
	var poppy_xf: Array[Transform3D] = []
	var poppy_c: Array[Color] = []

	var d: float = 10.0
	while d < total_length_m:
		var s: Dictionary = sample_fn.call(d)
		var pos := Vector3(float(s.get("x", 0.0)), float(s.get("y", 0.0)), float(s.get("z", 0.0)))
		var fwd := Vector3(float(s.get("forward_x", 0.0)), 0.0, float(s.get("forward_z", -1.0)))
		if fwd.length_squared() < 1e-6:
			fwd = Vector3.FORWARD
		fwd = fwd.normalized()
		var right: Vector3 = fwd.cross(Vector3.UP).normalized()

		for attempt in range(5):
			var base_h: int = _world_hash(pos.x + float(attempt) * 1.37, pos.z - float(attempt) * 1.91, route_seed)
			var side: float = -1.0 if (attempt < 2) else 1.0
			var dist_out: float = lerpf(road_clearance_m + 0.5, 40.0, _hash_01(base_h, 1))
			var jitter_fwd: float = lerpf(-5.5, 5.5, _hash_01(base_h, 2))
			var wx: float = pos.x + right.x * (side * dist_out) + fwd.x * jitter_fwd
			var wz: float = pos.z + right.z * (side * dist_out) + fwd.z * jitter_fwd
			if not _is_clear_of_road(wx, wz, 0.45, road_dist_fn, road_clearance_m):
				continue
			var wy: float = float(terrain_fn.call(wx, wz, d))
			if wy < 0.35 or wy < -9000.0:
				continue

			# Deterministic seed derived from world (x, z) coordinates.
			var cell_h: int = _world_hash(wx, wz, route_seed)
			var yaw: float = _hash_01(cell_h, 3) * TAU
			var phase: float = _hash_01(cell_h, 4)
			var roll: float = _hash_01(cell_h, 5)
			var scale_u: float = _hash_01(cell_h, 6)
			var tilt_u: float = _hash_01(cell_h, 7)
			var tilt_v: float = _hash_01(cell_h, 8)

			# Optional biome mask rejection (R=dist from road, G=slope steepness, B=water proximity).
			var mask_col: Color = _sample_mask(terrain_mask_img, terrain_bounds, wx, wz)
			var has_mask: bool = terrain_mask_img != null and not terrain_bounds.is_empty()
			if has_mask and mask_col.r < 0.25:
				continue
			var near_water: bool = (has_mask and mask_col.b > 0.82) or wy < 1.8
			var steep_cliff: bool = has_mask and mask_col.g > 0.55

			# Steep cliff faces get deeply anchored limestone outcrops instead of flat green walls.
			if (steep_cliff or (side < 0.0 and dist_out > 10.5 and dist_out < 36.0 and roll < 0.28)):
				if not _is_clear_of_road(wx, wz, 2.2, road_dist_fn, road_clearance_m):
					continue
				var cfp: Dictionary = _sample_footprint(terrain_fn, wx, wz, 1.35, d, wy)
				if bool(cfp["valid"]) and float(cfp["slope"]) > 0.26:
					var c_sc: Vector3 = Vector3(
						lerpf(1.25, 2.65, scale_u),
						lerpf(1.15, 2.55, tilt_u),
						lerpf(1.05, 2.15, tilt_v)
					)
					var cb: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, lerpf(-0.18, 0.18, tilt_u))
					cliff_outcrop_xf.append(Transform3D(cb.scaled(c_sc), Vector3(wx, float(cfp["min_y"]) - 1.35, wz)))
					continue
			if has_mask and mask_col.g > 0.78:
				continue
			if wy < 1.1 and roll >= 0.45:
				continue

			# Optional zone bias from sector_world.json polygons.
			var zone_kind: String = _find_zone_kind(zone_cache, wx, wz)
			if zone_kind == "residential" and roll < 0.78:
				continue

			var species: String = _pick_species(
				zone_kind,
				side,
				wy,
				dist_out,
				roll,
				near_water,
				steep_cliff
			)
			if species == "none":
				continue

			match species:
				"palm":
					if not _is_clear_of_road(wx, wz, 1.6, road_dist_fn, road_clearance_m):
						continue
					var fp: Dictionary = _sample_footprint(terrain_fn, wx, wz, 1.35, d, wy)
					if bool(fp["valid"]) and float(fp["slope"]) <= 0.34 and float(fp["drop"]) <= 0.85:
						var sc: float = lerpf(0.86, 1.28, scale_u)
						var seat_y: float = float(fp["min_y"]) - 0.34
						palm_xf.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(wx, seat_y, wz)))
						palm_c.append(Color(phase, 0.0, 0.0, 1.0))
				"pine":
					if not _is_clear_of_road(wx, wz, 2.0, road_dist_fn, road_clearance_m):
						continue
					var fp: Dictionary = _sample_footprint(terrain_fn, wx, wz, 1.65, d, wy)
					if bool(fp["valid"]) and float(fp["slope"]) <= 0.36 and float(fp["drop"]) <= 1.05:
						var sc: float = lerpf(0.88, 1.42, scale_u)
						var seat_y: float = float(fp["min_y"]) - 0.38
						pine_xf.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(wx, seat_y, wz)))
						pine_c.append(Color(phase, 0.0, 0.0, 1.0))
				"cypress":
					if not _is_clear_of_road(wx, wz, 1.1, road_dist_fn, road_clearance_m):
						continue
					var fp: Dictionary = _sample_footprint(terrain_fn, wx, wz, 0.95, d, wy)
					if bool(fp["valid"]) and float(fp["slope"]) <= 0.38 and float(fp["drop"]) <= 0.78:
						var sc: float = lerpf(0.86, 1.34, scale_u)
						var seat_y: float = float(fp["min_y"]) - 0.32
						cypress_xf.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(wx, seat_y, wz)))
						cypress_c.append(Color(phase, 0.0, 0.0, 1.0))
				"olive":
					if not _is_clear_of_road(wx, wz, 1.8, road_dist_fn, road_clearance_m):
						continue
					var fp: Dictionary = _sample_footprint(terrain_fn, wx, wz, 1.55, d, wy)
					if bool(fp["valid"]) and float(fp["slope"]) <= 0.36 and float(fp["drop"]) <= 0.95:
						var sc: float = lerpf(0.82, 1.24, scale_u)
						var seat_y: float = float(fp["min_y"]) - 0.34
						olive_xf.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(wx, seat_y, wz)))
						olive_c.append(Color(phase, 0.0, 0.0, 1.0))
				"boulder":
					if not _is_clear_of_road(wx, wz, 1.1, road_dist_fn, road_clearance_m):
						continue
					var fp: Dictionary = _sample_footprint(terrain_fn, wx, wz, 0.95, d, wy)
					if bool(fp["valid"]) and float(fp["slope"]) <= 0.44 and float(fp["drop"]) <= 0.72:
						var sc: float = lerpf(0.76, 1.38, scale_u)
						var seat_y: float = float(fp["min_y"]) - 0.32
						var tilt_x: float = lerpf(-0.14, 0.14, tilt_u)
						var tilt_z: float = lerpf(-0.14, 0.14, tilt_v)
						var b: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt_x) * Basis(Vector3.BACK, tilt_z)
						boulder_xf.append(Transform3D(b.scaled(Vector3.ONE * sc), Vector3(wx, seat_y, wz)))
				"scrub":
					if not _is_clear_of_road(wx, wz, 0.9, road_dist_fn, road_clearance_m):
						continue
					var fp: Dictionary = _sample_footprint(terrain_fn, wx, wz, 0.85, d, wy)
					if bool(fp["valid"]) and float(fp["slope"]) <= 0.48 and float(fp["drop"]) <= 0.70:
						var sc: float = lerpf(0.78, 1.32, scale_u)
						var seat_y: float = float(fp["min_y"]) - 0.12
						scrub_xf.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(wx, seat_y, wz)))
						scrub_c.append(Color(phase, 0.0, 0.0, 1.0))
				"grass":
					var fp: Dictionary = _sample_footprint(terrain_fn, wx, wz, 0.55, d, wy)
					if bool(fp["valid"]) and float(fp["slope"]) <= 0.50:
						var sc: float = lerpf(0.75, 1.30, scale_u)
						var seat_y: float = float(fp["min_y"]) - 0.08
						grass_xf.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(wx, seat_y, wz)))
						grass_c.append(Color(phase, 0.0, 0.0, 1.0))
				"poppy":
					var fp: Dictionary = _sample_footprint(terrain_fn, wx, wz, 0.45, d, wy)
					if bool(fp["valid"]) and float(fp["slope"]) <= 0.46:
						var sc: float = lerpf(0.80, 1.25, scale_u)
						var seat_y: float = float(fp["min_y"]) - 0.06
						poppy_xf.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(wx, seat_y, wz)))
						poppy_c.append(Color(phase, 0.0, 0.0, 1.0))

		# Budget-safe opening cliff-toe storytelling accents (0 extra draw calls): boulders,
		# maquis scrub, and red poppies hugging the lower left cliff toe and right verge.
		if d < 520.0:
			var toe_seed: int = _world_hash(pos.x, pos.z, route_seed + 91)
			var toe_side: float = -1.0 if (int(d) % 2 == 0) else 1.0
			var toe_off: float = lerpf(8.2, 11.4, _hash_01(toe_seed, 1)) if toe_side < 0.0 else lerpf(8.3, 11.7, _hash_01(toe_seed, 1))
			var tx: float = pos.x + right.x * (toe_side * toe_off) + fwd.x * lerpf(-4.0, 4.0, _hash_01(toe_seed, 2))
			var tz: float = pos.z + right.z * (toe_side * toe_off) + fwd.z * lerpf(-4.0, 4.0, _hash_01(toe_seed, 2))
			var ty: float = float(terrain_fn.call(tx, tz, d)) if _is_clear_of_road(tx, tz, 1.1, road_dist_fn, road_clearance_m) else -9999.0
			if ty >= 1.1 and ty > -9000.0:
				var th: int = _world_hash(tx, tz, route_seed + 193)
				var tyaw: float = _hash_01(th, 3) * TAU
				var tphase: float = _hash_01(th, 4)
				var troll: float = _hash_01(th, 5)
				var tsc: float = _hash_01(th, 6)
				var tfp: Dictionary = _sample_footprint(terrain_fn, tx, tz, 0.72, d, ty)
				if bool(tfp["valid"]) and float(tfp["slope"]) <= 0.56:
					if troll < 0.36:
						var bsc: float = lerpf(0.68, 1.18, tsc)
						var bb: Basis = Basis(Vector3.UP, tyaw) * Basis(Vector3.RIGHT, lerpf(-0.12, 0.12, _hash_01(th, 7)))
						boulder_xf.append(Transform3D(bb.scaled(Vector3.ONE * bsc), Vector3(tx, float(tfp["min_y"]) - 0.34, tz)))
					elif troll < 0.72:
						var ssc: float = lerpf(0.75, 1.24, tsc)
						scrub_xf.append(Transform3D(Basis(Vector3.UP, tyaw).scaled(Vector3.ONE * ssc), Vector3(tx, float(tfp["min_y"]) - 0.14, tz)))
						scrub_c.append(Color(tphase, 0.0, 0.0, 1.0))
					else:
						var psc: float = lerpf(0.85, 1.32, tsc)
						poppy_xf.append(Transform3D(Basis(Vector3.UP, tyaw).scaled(Vector3.ONE * psc), Vector3(tx, float(tfp["min_y"]) - 0.06, tz)))
						poppy_c.append(Color(tphase, 0.0, 0.0, 1.0))

		d += 12.5 if d < 700.0 else 24.0

	var wind_shader: Shader = null
	if plugin_resolver != null:
		wind_shader = plugin_resolver.resolve_shader("props", "foliage_wind.gdshader", WIND_SHADER_PATH)
	if wind_shader == null:
		wind_shader = preload(WIND_SHADER_PATH)
	if not olive_xf.is_empty():
		var m: ArrayMesh = _build_olive_mesh()
		add_child(_make_instanced("OliveTrees", m, _wind_mat(wind_shader, 0.05, 1.15), olive_xf, olive_c))
	if not pine_xf.is_empty():
		var m: ArrayMesh = _build_pine_mesh()
		add_child(_make_instanced("MediterraneanPines", m, _wind_mat(wind_shader, 0.07, 0.95), pine_xf, pine_c))
	if not cypress_xf.is_empty():
		var m: ArrayMesh = _build_cypress_mesh()
		add_child(_make_instanced("MallorcaCypress", m, _wind_mat(wind_shader, 0.06, 1.05), cypress_xf, cypress_c))
	if not palm_xf.is_empty():
		var m: ArrayMesh = _build_palm_mesh()
		add_child(_make_instanced("CoastalPalms", m, _wind_mat(wind_shader, 0.13, 1.45), palm_xf, palm_c))
	if not scrub_xf.is_empty():
		var m: ArrayMesh = _build_scrub_bush_mesh()
		add_child(_make_instanced("MaquisScrubBushes", m, _wind_mat(wind_shader, 0.05, 1.8), scrub_xf, scrub_c))
	if not boulder_xf.is_empty():
		var rock_mat := StandardMaterial3D.new()
		rock_mat.vertex_color_use_as_albedo = true
		rock_mat.vertex_color_is_srgb = true
		rock_mat.roughness = 0.88
		add_child(_make_static_instanced("CoastalBoulders", _build_boulder_mesh(), rock_mat, boulder_xf))
	if not cliff_outcrop_xf.is_empty():
		var outcrop_mesh: Mesh = null
		if plugin_resolver != null:
			outcrop_mesh = plugin_resolver.resolve_mesh("props", "cliff_outcrop.tres")
		if outcrop_mesh == null:
			outcrop_mesh = _build_cliff_outcrop_mesh()
		var cliff_mat := StandardMaterial3D.new()
		cliff_mat.vertex_color_use_as_albedo = true
		cliff_mat.vertex_color_is_srgb = true
		cliff_mat.roughness = 0.91
		add_child(_make_static_instanced("CliffOutcrops", outcrop_mesh, cliff_mat, cliff_outcrop_xf))
	if not grass_xf.is_empty():
		var m: ArrayMesh = _build_tuft_mesh(Color("#B2A15F"), 0.52, 0.56)
		add_child(_make_instanced("CoastalGrassTufts", m, _wind_mat(wind_shader, 0.10, 2.2), grass_xf, grass_c))
	if not poppy_xf.is_empty():
		var m: ArrayMesh = _build_poppy_patch_mesh()
		add_child(_make_instanced("MallorcaPoppies", m, _wind_mat(wind_shader, 0.12, 2.4), poppy_xf, poppy_c))


func _pick_species(
	zone_kind: String,
	side: float,
	wy: float,
	dist_out: float,
	roll: float,
	near_water: bool,
	steep_cliff: bool
) -> String:
	if steep_cliff:
		return "boulder" if roll < 0.45 else "none"
	if near_water:
		if dist_out >= TREE_CLEARANCE_M and roll < 0.35:
			return "palm"
		if roll < 0.65:
			return "grass"
		return "none"

	match zone_kind:
		"wood":
			if dist_out >= TREE_CLEARANCE_M:
				if roll < 0.42:
					return "pine"
				if roll < 0.70:
					return "olive"
				if roll < 0.85:
					return "cypress"
			return "scrub"
		"scrub":
			if roll < 0.46:
				return "scrub"
			if roll < 0.74:
				return "boulder"
			if roll < 0.92:
				return "grass"
			return "poppy" if dist_out < 18.0 else "none"
		"farmland", "vineyard":
			if dist_out >= TREE_CLEARANCE_M + 0.8 and roll < 0.45:
				return "olive"
			if roll < 0.78:
				return "grass"
			if roll < 0.92 and dist_out < 20.0:
				return "poppy"
			return "none"
		"beach":
			if dist_out >= TREE_CLEARANCE_M and roll < 0.40:
				return "palm"
			if roll < 0.78:
				return "grass"
			return "none"
		"cliff":
			return "boulder" if roll < 0.65 else "none"
		"residential":
			if dist_out >= TREE_CLEARANCE_M and roll < 0.55:
				return "cypress"
			return "olive" if dist_out >= TREE_CLEARANCE_M else "none"
		_:
			if side > 0.0 and wy < 8.5 and dist_out >= TREE_CLEARANCE_M and roll < 0.16:
				return "palm"
			if side < 0.0 and dist_out >= TREE_CLEARANCE_M and roll < 0.20:
				return "pine"
			if dist_out >= TREE_CLEARANCE_M and roll < 0.30:
				return "cypress"
			if dist_out >= TREE_CLEARANCE_M + 0.8 and roll < 0.48:
				return "olive"
			if roll < 0.62:
				return "boulder"
			if roll < 0.78:
				return "scrub"
			if roll < 0.92:
				return "grass"
			if dist_out < 16.0:
				return "poppy"
			return "none"


func _world_hash(wx: float, wz: float, seed_val: int) -> int:
	var ix: int = int(round(wx * 2.0)) & 0xFFFFF
	var iz: int = int(round(wz * 2.0)) & 0xFFFFF
	var h: int = (ix * 374761393 + iz * 668265263 + (seed_val & 0xFFFFF) * 1442695041) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	return (h ^ (h >> 16)) & 0x7FFFFFFF


func _hash_01(base_h: int, salt: int) -> float:
	var h: int = ((base_h ^ (salt * 2246822519)) & 0x7FFFFFFF)
	h = (h * 3266489917) & 0x7FFFFFFF
	h = (h ^ (h >> 15)) & 0x7FFFFFFF
	return float(h & 0x7FFFFF) / float(0x800000)


func _sample_mask(img: Image, bounds: Dictionary, wx: float, wz: float) -> Color:
	if img == null or bounds.is_empty():
		return Color(1.0, 0.0, 0.0, 1.0)
	var ox: float = float(bounds.get("origin_x", 0.0))
	var oz: float = float(bounds.get("origin_z", 0.0))
	var span_x: float = maxf(float(bounds.get("span_x", 1.0)), 1.0)
	var span_z: float = maxf(float(bounds.get("span_z", 1.0)), 1.0)
	var u: float = clampf((wx - ox) / span_x, 0.0, 1.0)
	var v: float = clampf((wz - oz) / span_z, 0.0, 1.0)
	var px: int = clampi(int(round(u * float(img.get_width() - 1))), 0, img.get_width() - 1)
	var py: int = clampi(int(round(v * float(img.get_height() - 1))), 0, img.get_height() - 1)
	return img.get_pixel(px, py)


func _build_zone_cache(zones: Array) -> Array[Dictionary]:
	var cache: Array[Dictionary] = []
	for item in zones:
		if not (item is Dictionary):
			continue
		var entry: Dictionary = item
		var poly_var: Variant = entry.get("polygon", [])
		if not (poly_var is Array):
			continue
		var pts := PackedVector2Array()
		var min_x: float = INF
		var min_z: float = INF
		var max_x: float = -INF
		var max_z: float = -INF
		for raw_pt in poly_var:
			if raw_pt is Array and (raw_pt as Array).size() >= 2:
				var a: Array = raw_pt as Array
				var px: float = float(a[0])
				var pz: float = float(a[1])
				pts.append(Vector2(px, pz))
				min_x = minf(min_x, px)
				min_z = minf(min_z, pz)
				max_x = maxf(max_x, px)
				max_z = maxf(max_z, pz)
		if pts.size() >= 3:
			cache.append({
				"kind": str(entry.get("kind", "")),
				"poly": pts,
				"min_x": min_x,
				"min_z": min_z,
				"max_x": max_x,
				"max_z": max_z,
			})
	return cache


func _find_zone_kind(zone_cache: Array[Dictionary], wx: float, wz: float) -> String:
	if zone_cache.is_empty():
		return ""
	var pt := Vector2(wx, wz)
	for z in zone_cache:
		if wx < float(z["min_x"]) or wx > float(z["max_x"]) or wz < float(z["min_z"]) or wz > float(z["max_z"]):
			continue
		var poly: PackedVector2Array = z["poly"]
		if Geometry2D.is_point_in_polygon(pt, poly):
			return str(z["kind"])
	return ""


func _sample_footprint(terrain_fn: Callable, wx: float, wz: float, radius: float, dist_hint_m: float, hc: float) -> Dictionary:
	var hpx: float = float(terrain_fn.call(wx + radius, wz, dist_hint_m))
	var hnx: float = float(terrain_fn.call(wx - radius, wz, dist_hint_m))
	var hpz: float = float(terrain_fn.call(wx, wz + radius, dist_hint_m))
	var hnz: float = float(terrain_fn.call(wx, wz - radius, dist_hint_m))
	if hpx < -9000.0 or hnx < -9000.0 or hpz < -9000.0 or hnz < -9000.0:
		return {"valid": false, "min_y": hc, "max_y": hc, "drop": 99.0, "slope": 99.0}
	var min_y: float = minf(hc, minf(minf(hpx, hnx), minf(hpz, hnz)))
	var max_y: float = maxf(hc, maxf(maxf(hpx, hnx), maxf(hpz, hnz)))
	var inv_span: float = 0.5 / maxf(radius, 0.1)
	var dx: float = (hpx - hnx) * inv_span
	var dz: float = (hpz - hnz) * inv_span
	return {
		"valid": min_y >= 0.65,
		"min_y": min_y,
		"max_y": max_y,
		"drop": max_y - min_y,
		"slope": sqrt(dx * dx + dz * dz),
	}


func _wind_mat(shader: Shader, sway: float, speed: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("sway_strength", sway)
	mat.set_shader_parameter("sway_speed", speed)
	return mat


func _make_instanced(
	node_name: String,
	mesh: ArrayMesh,
	mat: Material,
	transforms: Array[Transform3D],
	customs: Array[Color]
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_custom_data(i, customs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	return mmi


func _make_static_instanced(
	node_name: String,
	mesh: Mesh,
	mat: Material,
	transforms: Array[Transform3D]
) -> MultiMeshInstance3D:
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


func _build_olive_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color("#6D5540")
	var leaf_mid := Color("#5D764F")
	var leaf_lit := Color("#748E63")
	var leaf_dark := Color("#465D3B")

	# Slightly leaning gnarled trunk + 2 forked limbs.
	var base_trunk := CylinderMesh.new()
	base_trunk.top_radius = 0.20
	base_trunk.bottom_radius = 0.34
	base_trunk.height = 1.9
	base_trunk.radial_segments = 6
	_append_mesh(st, base_trunk, Transform3D(Basis(Vector3.BACK, 0.08), Vector3(0.08, 0.90, 0.0)), bark)

	var limb := CylinderMesh.new()
	limb.top_radius = 0.11
	limb.bottom_radius = 0.17
	limb.height = 1.25
	limb.radial_segments = 5
	_append_mesh(st, limb, Transform3D(Basis(Vector3.BACK, -0.46), Vector3(-0.34, 2.05, 0.12)), bark)
	_append_mesh(st, limb, Transform3D(Basis(Vector3.RIGHT, 0.42) * Basis(Vector3.BACK, 0.32), Vector3(0.32, 2.00, -0.22)), bark)

	# Asymmetric multi-part olive canopy clusters (no centered mushroom cap).
	var puff := SphereMesh.new()
	puff.radius = 1.0
	puff.height = 1.65
	puff.radial_segments = 8
	puff.rings = 4
	_append_mesh(st, puff, Transform3D(Basis(Vector3.UP, 0.4).scaled(Vector3(1.15, 0.72, 1.05)), Vector3(-0.62, 2.75, 0.28)), leaf_mid)
	_append_mesh(st, puff, Transform3D(Basis(Vector3.UP, 1.2).scaled(Vector3(1.05, 0.68, 0.95)), Vector3(0.68, 2.55, -0.35)), leaf_lit)
	_append_mesh(st, puff, Transform3D(Basis(Vector3.UP, 2.1).scaled(Vector3(0.88, 0.64, 0.92)), Vector3(0.08, 3.12, 0.15)), leaf_lit)
	_append_mesh(st, puff, Transform3D(Basis(Vector3.UP, 0.9).scaled(Vector3(0.78, 0.54, 0.72)), Vector3(0.18, 2.38, 0.72)), leaf_dark)
	_append_mesh(st, puff, Transform3D(Basis(Vector3.UP, 1.9).scaled(Vector3(0.74, 0.52, 0.68)), Vector3(-0.38, 2.42, -0.68)), leaf_dark)

	st.generate_normals()
	return st.commit()


func _build_pine_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color("#784E37")
	var leaf_mid := Color("#3F6339")
	var leaf_lit := Color("#547B49")
	var leaf_dark := Color("#2F4C2B")

	# Taller tapered Mediterranean stone pine trunk + spreading fork limbs.
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.22
	trunk.bottom_radius = 0.36
	trunk.height = 4.6
	trunk.radial_segments = 7
	_append_mesh(st, trunk, Transform3D(Basis(Vector3.BACK, -0.06), Vector3(-0.10, 2.25, 0.0)), bark)

	var fork := CylinderMesh.new()
	fork.top_radius = 0.12
	fork.bottom_radius = 0.18
	fork.height = 1.6
	fork.radial_segments = 5
	_append_mesh(st, fork, Transform3D(Basis(Vector3.BACK, 0.45), Vector3(0.32, 4.35, 0.08)), bark)
	_append_mesh(st, fork, Transform3D(Basis(Vector3.BACK, -0.52) * Basis(Vector3.RIGHT, 0.24), Vector3(-0.56, 4.30, -0.22)), bark)

	# Broad layered umbrella-pine canopy silhouette.
	var slab := SphereMesh.new()
	slab.radius = 1.35
	slab.height = 1.55
	slab.radial_segments = 9
	slab.rings = 4
	_append_mesh(st, slab, Transform3D(Basis.IDENTITY.scaled(Vector3(1.25, 0.54, 1.15)), Vector3(0.0, 5.25, 0.0)), leaf_mid)
	_append_mesh(st, slab, Transform3D(Basis(Vector3.UP, 0.7).scaled(Vector3(1.05, 0.48, 0.90)), Vector3(0.95, 4.92, 0.32)), leaf_lit)
	_append_mesh(st, slab, Transform3D(Basis(Vector3.UP, 1.9).scaled(Vector3(0.98, 0.46, 0.88)), Vector3(-1.02, 4.88, -0.26)), leaf_dark)
	_append_mesh(st, slab, Transform3D(Basis(Vector3.UP, 2.6).scaled(Vector3(0.84, 0.50, 0.80)), Vector3(0.18, 5.72, -0.18)), leaf_lit)
	_append_mesh(st, slab, Transform3D(Basis(Vector3.UP, 0.3).scaled(Vector3(0.76, 0.42, 0.72)), Vector3(-0.28, 4.76, 0.82)), leaf_dark)

	st.generate_normals()
	return st.commit()


func _build_cypress_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color("#5F4733")
	var dark := Color("#2C472B")
	var mid := Color("#3B5D38")

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.14
	trunk.bottom_radius = 0.22
	trunk.height = 1.2
	trunk.radial_segments = 6
	_append_mesh(st, trunk, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.55, 0.0)), bark)

	var tier := CylinderMesh.new()
	tier.top_radius = 0.48
	tier.bottom_radius = 0.88
	tier.height = 2.6
	tier.radial_segments = 8
	_append_mesh(st, tier, Transform3D(Basis.IDENTITY, Vector3(0.0, 2.1, 0.0)), dark)
	_append_mesh(st, tier, Transform3D(Basis.IDENTITY.scaled(Vector3(0.80, 1.05, 0.80)), Vector3(0.05, 4.2, 0.03)), mid)
	var spire := CylinderMesh.new()
	spire.top_radius = 0.08
	spire.bottom_radius = 0.44
	spire.height = 2.3
	spire.radial_segments = 7
	_append_mesh(st, spire, Transform3D(Basis.IDENTITY, Vector3(-0.02, 6.2, -0.02)), mid.lightened(0.05))

	st.generate_normals()
	return st.commit()


func _build_palm_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color("#85664B")
	var bark_dark := Color("#6B5038")
	var frond_mid := Color("#4D7B3E")
	var frond_lit := Color("#62924E")

	# 3-segment gracefully curving coastal palm trunk.
	var seg_a := CylinderMesh.new()
	seg_a.top_radius = 0.25
	seg_a.bottom_radius = 0.34
	seg_a.height = 2.0
	seg_a.radial_segments = 7
	_append_mesh(st, seg_a, Transform3D(Basis(Vector3.BACK, -0.07), Vector3(0.06, 0.95, 0.0)), bark_dark)

	var seg_b := CylinderMesh.new()
	seg_b.top_radius = 0.21
	seg_b.bottom_radius = 0.26
	seg_b.height = 2.0
	seg_b.radial_segments = 7
	_append_mesh(st, seg_b, Transform3D(Basis(Vector3.BACK, -0.14), Vector3(0.28, 2.75, 0.02)), bark)

	var seg_c := CylinderMesh.new()
	seg_c.top_radius = 0.17
	seg_c.bottom_radius = 0.22
	seg_c.height = 1.9
	seg_c.radial_segments = 7
	_append_mesh(st, seg_c, Transform3D(Basis(Vector3.BACK, -0.19), Vector3(0.60, 4.45, 0.04)), bark_dark)

	# 8 two-segment arching palm fronds for lively coastal silhouette.
	var crown_origin := Vector3(0.76, 5.25, 0.04)
	var inner_blade := BoxMesh.new()
	inner_blade.size = Vector3(0.56, 0.10, 1.45)
	var outer_blade := BoxMesh.new()
	outer_blade.size = Vector3(0.42, 0.08, 1.35)
	for k in range(8):
		var angle: float = (float(k) / 8.0) * TAU
		var pitch_up: float = -0.22 if k % 2 == 0 else 0.08
		var b_in: Basis = Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, pitch_up)
		var mid_pt: Vector3 = crown_origin + b_in * Vector3(0.0, 0.0, 0.72)
		var end_pt: Vector3 = crown_origin + b_in * Vector3(0.0, 0.0, 1.42)
		var b_out: Basis = Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, pitch_up + 0.56)
		var tip_pt: Vector3 = end_pt + b_out * Vector3(0.0, 0.0, 0.65)
		var c: Color = frond_lit if k % 2 == 0 else frond_mid
		_append_mesh(st, inner_blade, Transform3D(b_in, mid_pt), c)
		_append_mesh(st, outer_blade, Transform3D(b_out, tip_pt), c.darkened(0.08))

	st.generate_normals()
	return st.commit()


func _build_scrub_bush_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c_a := Color("#4A5F36")
	var c_b := Color("#617344")
	var c_c := Color("#3D4D2C")
	var lobe := SphereMesh.new()
	lobe.radius = 0.62
	lobe.height = 0.90
	lobe.radial_segments = 7
	lobe.rings = 3
	_append_mesh(st, lobe, Transform3D(Basis.IDENTITY.scaled(Vector3(1.15, 0.72, 1.0)), Vector3(0.0, 0.36, 0.0)), c_a)
	_append_mesh(st, lobe, Transform3D(Basis.IDENTITY.scaled(Vector3(0.86, 0.64, 0.80)), Vector3(0.45, 0.28, 0.22)), c_b)
	_append_mesh(st, lobe, Transform3D(Basis.IDENTITY.scaled(Vector3(0.78, 0.58, 0.74)), Vector3(-0.38, 0.26, -0.24)), c_c)
	st.generate_normals()
	return st.commit()


func _build_boulder_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone_lit := Color("#A89C89")
	var stone_mid := Color("#8B7F6D")
	var stone_moss := Color("#6D7058")
	var rock := SphereMesh.new()
	rock.radius = 0.88
	rock.height = 1.25
	rock.radial_segments = 6
	rock.rings = 3
	_append_mesh(st, rock, Transform3D(Basis(Vector3.UP, 0.5).scaled(Vector3(1.22, 0.76, 0.96)), Vector3(0.0, 0.36, 0.0)), stone_lit)
	_append_mesh(st, rock, Transform3D(Basis(Vector3.UP, 1.8).scaled(Vector3(0.76, 0.62, 0.70)), Vector3(0.68, 0.24, 0.22)), stone_mid)
	_append_mesh(st, rock, Transform3D(Basis(Vector3.UP, 2.7).scaled(Vector3(0.64, 0.44, 0.58)), Vector3(-0.46, 0.18, -0.32)), stone_moss)
	st.generate_normals()
	return st.commit()


func _build_cliff_outcrop_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lime_hi := Color("#ACA08D")
	var lime_mid := Color("#8D806E")
	var lime_dark := Color("#665C4E")
	var slab := BoxMesh.new()
	slab.size = Vector3(1.8, 1.5, 1.4)
	_append_mesh(st, slab, Transform3D(Basis(Vector3.UP, 0.25) * Basis(Vector3.RIGHT, 0.14), Vector3(0.0, 0.72, 0.0)), lime_hi)
	_append_mesh(st, slab, Transform3D(Basis(Vector3.UP, 1.05).scaled(Vector3(0.85, 1.35, 0.78)), Vector3(0.92, 0.96, 0.26)), lime_mid)
	_append_mesh(st, slab, Transform3D(Basis(Vector3.UP, -0.65).scaled(Vector3(0.75, 0.88, 0.90)), Vector3(-0.88, 0.46, -0.34)), lime_dark)
	st.generate_normals()
	return st.commit()


func _build_tuft_mesh(color: Color, radius: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blade := BoxMesh.new()
	blade.size = Vector3(0.15, height, 0.06)
	for k in range(5):
		var yaw: float = float(k) * 1.25
		var tilt: float = 0.24 if k % 2 == 0 else -0.20
		var b: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
		_append_mesh(st, blade, Transform3D(b, Vector3(cos(yaw) * radius * 0.24, height * 0.42, sin(yaw) * radius * 0.24)), color)
	st.generate_normals()
	return st.commit()


func _build_poppy_patch_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem := CylinderMesh.new()
	stem.top_radius = 0.025
	stem.bottom_radius = 0.03
	stem.height = 0.44
	stem.radial_segments = 4
	var bloom := SphereMesh.new()
	bloom.radius = 0.13
	bloom.height = 0.15
	bloom.radial_segments = 6
	bloom.rings = 3
	var red := Color("#DC4638")
	var leaf := Color("#4D6E38")
	for k in range(3):
		var a: float = float(k) * 2.1
		var px: float = cos(a) * 0.34
		var pz: float = sin(a) * 0.34
		_append_mesh(st, stem, Transform3D(Basis.IDENTITY, Vector3(px, 0.20, pz)), leaf)
		_append_mesh(st, bloom, Transform3D(Basis.IDENTITY, Vector3(px, 0.44, pz)), red)
	st.generate_normals()
	return st.commit()


func _append_mesh(st: SurfaceTool, mesh: Mesh, xform: Transform3D, col: Color) -> void:
	var arr: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idxs: Variant = arr[Mesh.ARRAY_INDEX]
	if idxs is PackedInt32Array and (idxs as PackedInt32Array).size() > 0:
		var idx_arr: PackedInt32Array = idxs
		for i in range(idx_arr.size()):
			var v: Vector3 = xform * verts[idx_arr[i]]
			st.set_color(col)
			st.add_vertex(v)
	else:
		for i in range(verts.size()):
			var v: Vector3 = xform * verts[i]
			st.set_color(col)
			st.add_vertex(v)
