extends Node3D
class_name HeroLandmarks

# Sector hero landmarks (US-3.3, ADR-001, ADR-004).
# Supports optional res://routes/<route_id>/landmarks.json manifests, or places
# camera-visible stylized Mallorca landmarks (stone windmill, coastal watchtower,
# hillside villa, distant coastal village) anchored deeply into the terrain heightfield
# within the active fog sightline (<= 550 m from start on any route length).

var _windmill_sails: Array[Node3D] = []


const DEFAULT_ROAD_CLEARANCE_M: float = 6.5


func _landmark_radius(kind: String) -> float:
	match kind:
		"windmill":
			return 6.5
		"tower", "watchtower":
			return 5.5
		"village":
			return 12.0
		_:
			return 7.0


func _is_clear_of_road(wx: float, wz: float, kind: String, road_dist_fn: Callable, road_clearance_m: float) -> bool:
	if not road_dist_fn.is_valid():
		return true
	var d_road: float = float(road_dist_fn.call(Vector3(wx, 0.0, wz)))
	return d_road >= (road_clearance_m + _landmark_radius(kind))


func build(
	route_id: String,
	total_length_m: float,
	sample_fn: Callable,
	terrain_fn: Callable,
	world_landmarks: Array = [],
	plugin_resolver: MallorcaPluginResolver = null,
	road_dist_fn: Callable = Callable(),
	road_clearance_m: float = DEFAULT_ROAD_CLEARANCE_M
) -> void:
	if total_length_m < 40.0:
		return

	# Priority 1: data-driven OSM landmarks extracted into sector_world.json at DEM [x, y, z].
	if not world_landmarks.is_empty():
		for item in world_landmarks:
			if item is Dictionary:
				_place_world_landmark(item as Dictionary, sample_fn, terrain_fn, plugin_resolver, road_dist_fn, road_clearance_m)
		if get_child_count() > 0:
			return

	# Priority 2: optional legacy landmarks.json manifest.
	var manifest_path: String = "res://routes/%s/landmarks.json" % route_id
	if FileAccess.file_exists(manifest_path):
		var file := FileAccess.open(manifest_path, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if parsed is Array:
				for item in parsed:
					if item is Dictionary:
						_place_manifest_landmark(item, sample_fn, terrain_fn, road_dist_fn, road_clearance_m)
				if get_child_count() > 0:
					return

	# Fallback preview landmarks when no sector_world.json or landmarks.json is bundled.
	_try_place(92.0, total_length_m, -26.0, "windmill", sample_fn, terrain_fn, road_dist_fn, road_clearance_m)
	_try_place(190.0, total_length_m, 26.0, "watchtower", sample_fn, terrain_fn, road_dist_fn, road_clearance_m)
	_try_place(315.0, total_length_m, -28.0, "villa", sample_fn, terrain_fn, road_dist_fn, road_clearance_m)
	_try_place(510.0, total_length_m, 44.0, "village", sample_fn, terrain_fn, road_dist_fn, road_clearance_m)

	if total_length_m > 1100.0:
		_try_place(860.0, total_length_m, -30.0, "watchtower", sample_fn, terrain_fn, road_dist_fn, road_clearance_m)
	if total_length_m > 1700.0:
		_try_place(1320.0, total_length_m, -26.0, "windmill", sample_fn, terrain_fn, road_dist_fn, road_clearance_m)


func _place_world_landmark(
	entry: Dictionary,
	sample_fn: Callable,
	terrain_fn: Callable,
	plugin_resolver: MallorcaPluginResolver,
	road_dist_fn: Callable,
	road_clearance_m: float
) -> void:
	var pos_var: Variant = entry.get("position", [])
	if not (pos_var is Array) or (pos_var as Array).size() < 3:
		return
	var p: Array = pos_var as Array
	var wx: float = float(p[0])
	var wz: float = float(p[2])
	var kind: String = str(entry.get("kind", "tower"))
	if not _is_clear_of_road(wx, wz, kind, road_dist_fn, road_clearance_m):
		return
	var ground_y: float = float(p[1])
	var ty: float = float(terrain_fn.call(wx, wz))
	if ty > -9000.0:
		var t_l: float = float(terrain_fn.call(wx - 4.0, wz))
		var t_r: float = float(terrain_fn.call(wx + 4.0, wz))
		var t_u: float = float(terrain_fn.call(wx, wz - 4.0))
		var t_d: float = float(terrain_fn.call(wx, wz + 4.0))
		var lo_y: float = minf(ty, minf(minf(t_l, t_r), minf(t_u, t_d)))
		var hi_y: float = maxf(ty, maxf(maxf(t_l, t_r), maxf(t_u, t_d)))
		if lo_y > -9000.0 and (hi_y - lo_y) > 9.5:
			return
		ground_y = lo_y if lo_y > -9000.0 else ty
	var spawn_pos := Vector3(wx, ground_y - 2.6, wz)

	var node: Node3D = null
	if plugin_resolver != null:
		var packed: PackedScene = plugin_resolver.resolve_scene("props", "landmark_%s.tscn" % kind)
		if packed != null:
			var inst: Node = packed.instantiate()
			if inst is Node3D:
				node = inst as Node3D

	if node == null:
		match kind:
			"windmill":
				node = _build_windmill()
			"tower", "watchtower":
				node = _build_coastal_watchtower()
			"village":
				node = _build_coastal_village()
			_:
				node = _build_hillside_villa()

	var road_start: Dictionary = sample_fn.call(0.0)
	var look_target := Vector3(float(road_start.get("x", 0.0)), spawn_pos.y, float(road_start.get("z", 0.0)))
	if not spawn_pos.is_equal_approx(look_target):
		node.look_at_from_position(spawn_pos, look_target, Vector3.UP)
	else:
		node.position = spawn_pos
	add_child(node)


func _try_place(
	dist_m: float,
	total_length_m: float,
	offset_m: float,
	kind: String,
	sample_fn: Callable,
	terrain_fn: Callable,
	road_dist_fn: Callable,
	road_clearance_m: float
) -> void:
	if dist_m >= total_length_m - 18.0:
		return
	_place_by_distance(dist_m, offset_m, kind, sample_fn, terrain_fn, road_dist_fn, road_clearance_m)


func _process(delta: float) -> void:
	for sail in _windmill_sails:
		if sail != null:
			sail.rotation.z -= delta * 0.52


func _place_manifest_landmark(
	entry: Dictionary,
	sample_fn: Callable,
	terrain_fn: Callable,
	road_dist_fn: Callable,
	road_clearance_m: float
) -> void:
	var kind: String = str(entry.get("kind", "villa"))
	var dist_m: float = float(entry.get("distance_m", 100.0))
	var offset_m: float = float(entry.get("offset_m", -25.0))
	_place_by_distance(dist_m, offset_m, kind, sample_fn, terrain_fn, road_dist_fn, road_clearance_m)


func _place_by_distance(
	dist_m: float,
	offset_m: float,
	kind: String,
	sample_fn: Callable,
	terrain_fn: Callable,
	road_dist_fn: Callable,
	road_clearance_m: float
) -> void:
	var s: Dictionary = sample_fn.call(dist_m)
	var pos := Vector3(float(s.get("x", 0.0)), float(s.get("y", 0.0)), float(s.get("z", 0.0)))
	var fwd := Vector3(float(s.get("forward_x", 0.0)), 0.0, float(s.get("forward_z", -1.0)))
	if fwd.length_squared() < 1e-6:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()

	var wx: float = pos.x + right.x * offset_m
	var wz: float = pos.z + right.z * offset_m
	if not _is_clear_of_road(wx, wz, kind, road_dist_fn, road_clearance_m):
		return
	var wy: float = float(terrain_fn.call(wx, wz))
	if wy < -9000.0:
		wy = pos.y + (6.0 if offset_m < 0.0 else -1.0)

	var node: Node3D
	var sink_y: float = 2.4
	match kind:
		"windmill":
			node = _build_windmill()
		"watchtower":
			node = _build_coastal_watchtower()
			wy = maxf(wy, 1.2)
		"village":
			node = _build_coastal_village()
			wy = maxf(wy, 1.8)
			sink_y = 2.8
		_:
			node = _build_hillside_villa()

	var spawn_pos := Vector3(wx, wy - sink_y, wz)
	var look_target := Vector3(pos.x, spawn_pos.y, pos.z)
	if not spawn_pos.is_equal_approx(look_target):
		node.look_at_from_position(spawn_pos, look_target, Vector3.UP)
	else:
		node.position = spawn_pos
	add_child(node)


func _build_windmill() -> Node3D:
	var root := Node3D.new()
	root.name = "MallorcaWindmill"
	var stone := _mat(Color("#C2B59E"), 0.89)
	var trim := _mat(Color("#9A8D76"), 0.91)
	var roof := _mat(Color("#AE5037"), 0.76)
	var wood := _mat(Color("#543A26"), 0.87)
	var sail_mat := _mat(Color("#D8D0C0"), 0.80)

	# Deep masonry plinth + chunky tapered limestone tower.
	_add_cyl(root, Vector3(0.0, 2.2, 0.0), 4.8, 5.8, 4.4, trim)
	_add_cyl(root, Vector3(0.0, 8.8, 0.0), 3.3, 4.5, 11.4, stone)
	_add_cyl(root, Vector3(0.0, 16.3, 0.0), 0.25, 3.9, 4.0, roof)
	_add_box(root, Vector3(0.0, 4.2, -4.35), Vector3(1.6, 2.8, 0.5), wood)
	_add_box(root, Vector3(0.0, 10.8, -3.5), Vector3(1.1, 1.5, 0.45), wood)

	# Rotating 6-blade cloth sails facing the road.
	var hub := Node3D.new()
	hub.position = Vector3(0.0, 13.0, -4.05)
	root.add_child(hub)
	_windmill_sails.append(hub)

	_add_cyl(hub, Vector3(0.0, 0.0, -0.2), 0.45, 0.45, 1.2, wood, Vector3(90.0, 0.0, 0.0))
	for i in range(6):
		var angle: float = (float(i) / 6.0) * TAU
		var arm := Node3D.new()
		arm.rotation.z = angle
		hub.add_child(arm)
		_add_box(arm, Vector3(0.0, 3.7, -0.45), Vector3(0.24, 7.4, 0.16), wood)
		_add_box(arm, Vector3(0.55, 4.2, -0.50), Vector3(0.98, 5.5, 0.08), sail_mat)

	return root


func _build_coastal_watchtower() -> Node3D:
	# Iconic Mallorcan coastal stone watchtower ("talaya") for strong horizon silhouette.
	var root := Node3D.new()
	root.name = "CoastalWatchtower"
	var stone := _mat(Color("#B6A891"), 0.90)
	var base_stone := _mat(Color("#8E816C"), 0.92)
	var rim := _mat(Color("#7C6F5C"), 0.90)
	var dark := _mat(Color("#362E27"), 0.85)

	_add_cyl(root, Vector3(0.0, 2.5, 0.0), 4.2, 5.4, 5.0, base_stone)
	_add_cyl(root, Vector3(0.0, 9.6, 0.0), 3.3, 4.1, 10.2, stone)
	_add_cyl(root, Vector3(0.0, 15.1, 0.0), 3.85, 3.65, 1.3, rim)
	# Crenellated parapet silhouette ring.
	for i in range(8):
		var a: float = (float(i) / 8.0) * TAU
		_add_box(root, Vector3(cos(a) * 3.45, 16.25, sin(a) * 3.45), Vector3(1.15, 1.1, 0.85), rim)
	_add_box(root, Vector3(0.0, 10.6, -3.55), Vector3(0.85, 1.8, 0.45), dark)
	_add_box(root, Vector3(0.0, 6.2, -3.95), Vector3(1.2, 2.2, 0.45), dark)
	return root


func _build_hillside_villa() -> Node3D:
	var root := Node3D.new()
	root.name = "HillsideVilla"
	var plinth := _mat(Color("#8F826E"), 0.92)
	var stucco := _mat(Color("#C9BCA7"), 0.87)
	var roof := _mat(Color("#AE5037"), 0.76)
	var dark := _mat(Color("#392F28"), 0.82)

	_add_box(root, Vector3(2.2, 1.8, 0.0), Vector3(17.4, 3.6, 9.2), plinth)
	_add_box(root, Vector3(0.0, 6.6, 0.0), Vector3(11.4, 6.8, 7.2), stucco)
	_add_box(root, Vector3(0.0, 10.6, 0.0), Vector3(12.2, 1.3, 8.0), roof)
	_add_box(root, Vector3(5.8, 8.6, 0.0), Vector3(4.8, 10.8, 5.0), stucco)
	_add_box(root, Vector3(5.8, 14.6, 0.0), Vector3(5.4, 1.3, 5.6), roof)
	for x_off in [-3.2, 0.0, 3.0]:
		var xf: float = float(x_off)
		_add_box(root, Vector3(xf, 7.8, -3.65), Vector3(1.1, 1.8, 0.25), dark)
	_add_box(root, Vector3(5.8, 11.8, -2.55), Vector3(1.1, 1.8, 0.25), dark)
	return root


func _build_coastal_village() -> Node3D:
	var root := Node3D.new()
	root.name = "CoastalVillageSilhouette"
	var plinth := _mat(Color("#8B7E6B"), 0.92)
	var stucco_a := _mat(Color("#CDC0AA"), 0.87)
	var stucco_b := _mat(Color("#B8A78F"), 0.89)
	var roof := _mat(Color("#AE5037"), 0.78)

	_add_box(root, Vector3(1.0, 1.8, 1.2), Vector3(34.0, 3.6, 16.0), plinth)
	var houses: Array[Vector4] = [
		Vector4(-12.0, 3.2, -4.0, 6.2),
		Vector4(-5.5, 4.2, 1.5, 7.4),
		Vector4(1.0, 3.2, -2.0, 6.6),
		Vector4(8.0, 4.8, 3.0, 8.2),
		Vector4(14.5, 3.7, -1.5, 6.4),
		Vector4(-1.5, 6.2, 7.0, 7.2),
	]
	for i in range(houses.size()):
		var h: Vector4 = houses[i]
		var col_mat: StandardMaterial3D = stucco_a if i % 2 == 0 else stucco_b
		_add_box(root, Vector3(h.x, h.y + h.w * 0.5, h.z), Vector3(6.2, h.w, 5.4), col_mat)
		_add_box(root, Vector3(h.x, h.y + h.w + 0.6, h.z), Vector3(6.8, 1.2, 6.0), roof)

	_add_box(root, Vector3(2.2, 12.7, 4.2), Vector3(4.2, 19.0, 4.2), stucco_a)
	_add_cyl(root, Vector3(2.2, 23.8, 4.2), 0.35, 3.2, 3.4, roof)
	return root


func _add_cyl(
	parent: Node3D,
	pos: Vector3,
	top_r: float,
	bot_r: float,
	height: float,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO
) -> void:
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bot_r
	c.height = height
	c.radial_segments = 10
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)


func _add_box(parent: Node3D, pos: Vector3, size_vec: Vector3, mat: Material) -> void:
	var b := BoxMesh.new()
	b.size = size_vec
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)


func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m
