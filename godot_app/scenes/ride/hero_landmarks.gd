extends Node3D
class_name HeroLandmarks

# Sector hero landmarks (US-3.3, ADR-001, ADR-004).
# Supports optional res://routes/<route_id>/landmarks.json manifests, or places
# 3 stylized Mallorca landmarks (stone windmill, hillside villa/ruin, distant coastal village)
# anchored cleanly to the road spline and terrain heightfield.

var _windmill_sails: Array[Node3D] = []


func build(route_id: String, total_length_m: float, sample_fn: Callable, terrain_fn: Callable) -> void:
	if total_length_m < 40.0:
		return

	var manifest_path: String = "res://routes/%s/landmarks.json" % route_id
	if FileAccess.file_exists(manifest_path):
		var file := FileAccess.open(manifest_path, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if parsed is Array:
				for item in parsed:
					if item is Dictionary:
						_place_manifest_landmark(item, sample_fn, terrain_fn)
				if get_child_count() > 0:
					return

	# Default stylized hero landmarks visible at cruise FOV along the coastal loop.
	_place_by_distance(total_length_m * 0.22, -26.0, "windmill", sample_fn, terrain_fn)
	_place_by_distance(total_length_m * 0.56, -24.0, "villa", sample_fn, terrain_fn)
	_place_by_distance(total_length_m * 0.90, 48.0, "village", sample_fn, terrain_fn)


func _process(delta: float) -> void:
	for sail in _windmill_sails:
		if sail != null:
			sail.rotation.z -= delta * 0.52


func _place_manifest_landmark(entry: Dictionary, sample_fn: Callable, terrain_fn: Callable) -> void:
	var kind: String = str(entry.get("kind", "villa"))
	var dist_m: float = float(entry.get("distance_m", 100.0))
	var offset_m: float = float(entry.get("offset_m", -25.0))
	_place_by_distance(dist_m, offset_m, kind, sample_fn, terrain_fn)


func _place_by_distance(dist_m: float, offset_m: float, kind: String, sample_fn: Callable, terrain_fn: Callable) -> void:
	var s: Dictionary = sample_fn.call(dist_m)
	var pos := Vector3(float(s.get("x", 0.0)), float(s.get("y", 0.0)), float(s.get("z", 0.0)))
	var fwd := Vector3(float(s.get("forward_x", 0.0)), 0.0, float(s.get("forward_z", -1.0)))
	if fwd.length_squared() < 1e-6:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()

	var wx: float = pos.x + right.x * offset_m
	var wz: float = pos.z + right.z * offset_m
	var wy: float = float(terrain_fn.call(wx, wz))
	if wy < -9000.0:
		wy = pos.y + (6.0 if offset_m < 0.0 else -2.0)

	var node: Node3D
	match kind:
		"windmill":
			node = _build_windmill()
		"village":
			node = _build_coastal_village()
			wy = maxf(wy, 2.5)
		_:
			node = _build_hillside_villa()

	node.position = Vector3(wx, wy - 0.8, wz)
	var look_target := Vector3(pos.x, node.position.y, pos.z)
	if not node.position.is_equal_approx(look_target):
		node.look_at(look_target, Vector3.UP)
	add_child(node)


func _build_windmill() -> Node3D:
	var root := Node3D.new()
	root.name = "MallorcaWindmill"
	var stone := _mat(Color("#E3DAC8"), 0.84)
	var trim := _mat(Color("#C9BDA7"), 0.88)
	var roof := _mat(Color("#C86A4B"), 0.68)
	var wood := _mat(Color("#6F4E35"), 0.82)
	var sail_mat := _mat(Color("#FAF5EA"), 0.72)

	# Chunky tapered limestone tower + stone plinth.
	_add_cyl(root, Vector3(0.0, 1.2, 0.0), 4.6, 5.2, 2.4, trim)
	_add_cyl(root, Vector3(0.0, 7.2, 0.0), 3.3, 4.4, 10.6, stone)
	# Conical terracotta cap.
	_add_cyl(root, Vector3(0.0, 14.3, 0.0), 0.25, 3.85, 3.8, roof)
	# Wooden doorway & upper window.
	_add_box(root, Vector3(0.0, 2.5, -4.3), Vector3(1.6, 2.8, 0.4), wood)
	_add_box(root, Vector3(0.0, 9.2, -3.5), Vector3(1.1, 1.5, 0.4), wood)

	# Rotating 6-blade cloth sails facing the road.
	var hub := Node3D.new()
	hub.position = Vector3(0.0, 11.4, -4.0)
	root.add_child(hub)
	_windmill_sails.append(hub)

	_add_cyl(hub, Vector3(0.0, 0.0, -0.2), 0.45, 0.45, 1.2, wood, Vector3(90.0, 0.0, 0.0))
	for i in range(6):
		var angle: float = (float(i) / 6.0) * TAU
		var arm := Node3D.new()
		arm.rotation.z = angle
		hub.add_child(arm)
		_add_box(arm, Vector3(0.0, 3.6, -0.45), Vector3(0.24, 7.2, 0.16), wood)
		_add_box(arm, Vector3(0.55, 4.1, -0.50), Vector3(0.95, 5.4, 0.08), sail_mat)

	return root


func _build_hillside_villa() -> Node3D:
	var root := Node3D.new()
	root.name = "HillsideVilla"
	var stucco := _mat(Color("#ECE2CF"), 0.82)
	var roof := _mat(Color("#C86A4B"), 0.70)
	var dark := _mat(Color("#4A3E36"), 0.75)

	# Main limestone house block + side watchtower.
	_add_box(root, Vector3(0.0, 3.4, 0.0), Vector3(11.0, 6.8, 7.2), stucco)
	_add_box(root, Vector3(0.0, 7.3, 0.0), Vector3(11.8, 1.3, 7.9), roof)
	_add_box(root, Vector3(5.6, 5.4, 0.0), Vector3(4.6, 10.8, 4.8), stucco)
	_add_box(root, Vector3(5.6, 11.4, 0.0), Vector3(5.2, 1.3, 5.4), roof)
	# Recessed arched window cues.
	for x_off in [-3.2, 0.0, 3.0]:
		var xf: float = float(x_off)
		_add_box(root, Vector3(xf, 4.6, -3.65), Vector3(1.1, 1.8, 0.25), dark)
	_add_box(root, Vector3(5.6, 8.6, -2.45), Vector3(1.1, 1.8, 0.25), dark)
	return root


func _build_coastal_village() -> Node3D:
	var root := Node3D.new()
	root.name = "CoastalVillageSilhouette"
	var stucco_a := _mat(Color("#F0E6D4"), 0.84)
	var stucco_b := _mat(Color("#E3D2BC"), 0.84)
	var roof := _mat(Color("#C86A4B"), 0.72)

	# Cluster of sunlit Mediterranean houses + church bell tower on headland.
	var houses: Array[Vector4] = [
		Vector4(-12.0, 0.0, -4.0, 6.0),
		Vector4(-5.5, 1.0, 1.5, 7.2),
		Vector4(1.0, 0.0, -2.0, 6.5),
		Vector4(8.0, 1.6, 3.0, 8.0),
		Vector4(14.5, 0.5, -1.5, 6.2),
		Vector4(-1.5, 3.0, 7.0, 7.0),
	]
	for i in range(houses.size()):
		var h: Vector4 = houses[i]
		var col_mat: StandardMaterial3D = stucco_a if i % 2 == 0 else stucco_b
		_add_box(root, Vector3(h.x, h.y + h.w * 0.5, h.z), Vector3(6.2, h.w, 5.4), col_mat)
		_add_box(root, Vector3(h.x, h.y + h.w + 0.6, h.z), Vector3(6.8, 1.2, 6.0), roof)

	# Iconic village bell tower rising above the rooftops.
	_add_box(root, Vector3(2.2, 9.5, 4.2), Vector3(4.2, 19.0, 4.2), stucco_a)
	_add_cyl(root, Vector3(2.2, 20.6, 4.2), 0.35, 3.2, 3.4, roof)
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
