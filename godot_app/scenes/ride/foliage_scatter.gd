extends Node3D
class_name FoliageScatter

# Deterministic, sector-seeded GPU-instanced Mediterranean foliage scatter (US-3.2, ADR-004).
# Uses MultiMeshInstance3D + vertex wind-sway shader with strict road-clearance masks
# so zero foliage spawns inside the asphalt corridor or clips through road walls.

const ROAD_CLEARANCE_M: float = 6.7
const WIND_SHADER_PATH: String = "res://shaders/foliage_wind.gdshader"


func build(route_id: String, total_length_m: float, sample_fn: Callable, terrain_fn: Callable) -> void:
	if total_length_m < 20.0:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(route_id.hash())) + 1337

	var olive_xf: Array[Transform3D] = []
	var olive_c: Array[Color] = []
	var pine_xf: Array[Transform3D] = []
	var pine_c: Array[Color] = []
	var palm_xf: Array[Transform3D] = []
	var palm_c: Array[Color] = []
	var grass_xf: Array[Transform3D] = []
	var grass_c: Array[Color] = []
	var poppy_xf: Array[Transform3D] = []
	var poppy_c: Array[Color] = []

	var d: float = 8.0
	while d < total_length_m:
		var s: Dictionary = sample_fn.call(d)
		var pos := Vector3(float(s.get("x", 0.0)), float(s.get("y", 0.0)), float(s.get("z", 0.0)))
		var fwd := Vector3(float(s.get("forward_x", 0.0)), 0.0, float(s.get("forward_z", -1.0)))
		if fwd.length_squared() < 1e-6:
			fwd = Vector3.FORWARD
		fwd = fwd.normalized()
		var right: Vector3 = fwd.cross(Vector3.UP).normalized()

		# Scatter olive trees, stone pines, palms, grass tufts & red poppies on both flanks.
		for attempt in range(4):
			var side: float = -1.0 if (attempt < 2) else 1.0
			var dist_out: float = rng.randf_range(ROAD_CLEARANCE_M, 42.0)
			var jitter_fwd: float = rng.randf_range(-6.0, 6.0)
			var wx: float = pos.x + right.x * (side * dist_out) + fwd.x * jitter_fwd
			var wz: float = pos.z + right.z * (side * dist_out) + fwd.z * jitter_fwd
			var wy: float = float(terrain_fn.call(wx, wz))
			if wy < 0.8 or wy < -9000.0:
				continue

			# Keep off sheer vertical cliff rock.
			var h_dx: float = float(terrain_fn.call(wx + 2.0, wz)) - wy
			var h_dz: float = float(terrain_fn.call(wx, wz + 2.0)) - wy
			var slope_mag: float = sqrt(h_dx * h_dx + h_dz * h_dz) * 0.5
			if slope_mag > 0.72:
				continue

			var yaw: float = rng.randf_range(0.0, TAU)
			var phase: float = rng.randf()
			var roll: float = rng.randf()

			if side > 0.0 and wy < 9.5 and roll < 0.20:
				var sc: float = rng.randf_range(0.85, 1.32)
				palm_xf.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(wx, wy - 0.15, wz)))
				palm_c.append(Color(phase, 0.0, 0.0, 1.0))
			elif side < 0.0 and roll < 0.28:
				var sc: float = rng.randf_range(0.90, 1.55)
				pine_xf.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(wx, wy - 0.2, wz)))
				pine_c.append(Color(phase, 0.0, 0.0, 1.0))
			elif roll < 0.52 and dist_out > ROAD_CLEARANCE_M + 1.5:
				var sc: float = rng.randf_range(0.82, 1.28)
				olive_xf.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(wx, wy - 0.15, wz)))
				olive_c.append(Color(phase, 0.0, 0.0, 1.0))
			elif roll < 0.84:
				var sc: float = rng.randf_range(0.75, 1.35)
				grass_xf.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(wx, wy - 0.05, wz)))
				grass_c.append(Color(phase, 0.0, 0.0, 1.0))
			elif dist_out < 16.0:
				var sc: float = rng.randf_range(0.8, 1.3)
				poppy_xf.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(wx, wy - 0.02, wz)))
				poppy_c.append(Color(phase, 0.0, 0.0, 1.0))

		d += 14.0

	var wind_shader: Shader = preload(WIND_SHADER_PATH)
	if not olive_xf.is_empty():
		var m := _build_tree_mesh(0.32, 2.3, Color("#735A43"), 1.65, 1.25, Color("#6E875E"), 2.55)
		add_child(_make_instanced("OliveTrees", m, _wind_mat(wind_shader, 0.06, 1.2), olive_xf, olive_c))
	if not pine_xf.is_empty():
		var m := _build_tree_mesh(0.28, 4.6, Color("#7D533C"), 2.45, 1.15, Color("#4E7246"), 4.95)
		add_child(_make_instanced("MediterraneanPines", m, _wind_mat(wind_shader, 0.09, 1.0), pine_xf, pine_c))
	if not palm_xf.is_empty():
		var m := _build_palm_mesh()
		add_child(_make_instanced("CoastalPalms", m, _wind_mat(wind_shader, 0.14, 1.55), palm_xf, palm_c))
	if not grass_xf.is_empty():
		var m := _build_tuft_mesh(Color("#B9AA6A"), 0.55, 0.58)
		add_child(_make_instanced("CoastalGrassTufts", m, _wind_mat(wind_shader, 0.12, 2.2), grass_xf, grass_c))
	if not poppy_xf.is_empty():
		var m := _build_poppy_patch_mesh()
		add_child(_make_instanced("MallorcaPoppies", m, _wind_mat(wind_shader, 0.14, 2.4), poppy_xf, poppy_c))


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


func _build_tree_mesh(
	trunk_r: float,
	trunk_h: float,
	trunk_col: Color,
	crown_r: float,
	crown_squash_y: float,
	crown_col: Color,
	crown_y: float
) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var trunk := CylinderMesh.new()
	trunk.top_radius = trunk_r * 0.65
	trunk.bottom_radius = trunk_r
	trunk.height = trunk_h
	trunk.radial_segments = 6
	_append_mesh(st, trunk, Transform3D(Basis.IDENTITY, Vector3(0.0, trunk_h * 0.5, 0.0)), trunk_col)

	# Stylized rounded canopy trio for soft Fortnite-adjacent silhouette.
	var puff := SphereMesh.new()
	puff.radius = crown_r
	puff.height = crown_r * 2.0
	puff.radial_segments = 10
	puff.rings = 5
	var squash := Vector3(1.0, crown_squash_y / crown_r, 1.0)
	_append_mesh(st, puff, Transform3D(Basis.IDENTITY.scaled(squash), Vector3(0.0, crown_y, 0.0)), crown_col)
	_append_mesh(st, puff, Transform3D(Basis.IDENTITY.scaled(squash * 0.72), Vector3(crown_r * 0.55, crown_y - 0.25, 0.25)), crown_col.lightened(0.08))
	_append_mesh(st, puff, Transform3D(Basis.IDENTITY.scaled(squash * 0.68), Vector3(-crown_r * 0.48, crown_y - 0.18, -0.32)), crown_col.darkened(0.06))

	st.generate_normals()
	return st.commit()


func _build_palm_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color("#8B6D52")
	var frond_col := Color("#5B8A4A")

	var seg := CylinderMesh.new()
	seg.top_radius = 0.20
	seg.bottom_radius = 0.28
	seg.height = 5.4
	seg.radial_segments = 7
	_append_mesh(st, seg, Transform3D(Basis.IDENTITY.rotated(Vector3.BACK, 0.10), Vector3(0.22, 2.7, 0.0)), bark)

	var frond := BoxMesh.new()
	frond.size = Vector3(0.55, 0.12, 2.55)
	for k in range(6):
		var angle: float = (float(k) / 6.0) * TAU
		var b: Basis = Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, 0.36)
		var off: Vector3 = Vector3(0.45, 5.25, 0.0) + b * Vector3(0.0, 0.0, 1.15)
		_append_mesh(st, frond, Transform3D(b, off), frond_col.lightened(0.05 if k % 2 == 0 else -0.04))

	st.generate_normals()
	return st.commit()


func _build_tuft_mesh(color: Color, radius: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blade := BoxMesh.new()
	blade.size = Vector3(0.16, height, 0.06)
	for k in range(4):
		var yaw: float = float(k) * 0.8
		var tilt: float = 0.22 if k % 2 == 0 else -0.22
		var b: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
		_append_mesh(st, blade, Transform3D(b, Vector3(cos(yaw) * radius * 0.25, height * 0.45, sin(yaw) * radius * 0.25)), color)
	st.generate_normals()
	return st.commit()


func _build_poppy_patch_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem := CylinderMesh.new()
	stem.top_radius = 0.025
	stem.bottom_radius = 0.03
	stem.height = 0.46
	stem.radial_segments = 4
	var bloom := SphereMesh.new()
	bloom.radius = 0.14
	bloom.height = 0.16
	bloom.radial_segments = 6
	bloom.rings = 3
	var red := Color("#E44A3C")
	var leaf := Color("#5A7A42")
	for k in range(3):
		var a: float = float(k) * 2.1
		var px: float = cos(a) * 0.34
		var pz: float = sin(a) * 0.34
		_append_mesh(st, stem, Transform3D(Basis.IDENTITY, Vector3(px, 0.22, pz)), leaf)
		_append_mesh(st, bloom, Transform3D(Basis.IDENTITY, Vector3(px, 0.46, pz)), red)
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
