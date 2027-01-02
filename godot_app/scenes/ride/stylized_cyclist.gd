extends Node3D
class_name StylizedCyclist

# Stylized rounded Mediterranean road cyclist & bike (US-2.1, US-2.2, ADR-001, ADR-006).
# Uses an optional res://assets/models/cyclist.glb when present, or builds a crisp,
# coral/teal articulated cyclist rig procedurally so mobile/TV budgets stay lean.
# Driven strictly by immutable telemetry snapshots emitted from RideSector/core-rs.

const WHEEL_RADIUS_M: float = 0.34
const WHEEL_BASE_HALF: float = 0.51
const CRANK_RADIUS_M: float = 0.165
const EXTERNAL_GLB_PATH: String = "res://assets/models/cyclist.glb"

var _tilt_pivot: Node3D
var _rider_body: Node3D
var _torso_pivot: Node3D
var _head_pivot: Node3D
var _front_wheel: Node3D
var _rear_wheel: Node3D
var _crank_pivot: Node3D
var _left_thigh: Node3D
var _right_thigh: Node3D
var _left_calf: Node3D
var _right_calf: Node3D
var _left_arm: Node3D
var _right_arm: Node3D
var _left_forearm: Node3D
var _right_forearm: Node3D
var _external_model: Node3D = null
var _external_anim_player: AnimationPlayer = null

var _wheel_angle: float = 0.0
var _crank_angle: float = 0.0
var _lean_rad: float = 0.0
var _climb_blend: float = 0.0


func _ready() -> void:
	_tilt_pivot = Node3D.new()
	_tilt_pivot.name = "BikeTiltPivot"
	add_child(_tilt_pivot)

	_build_contact_shadow()

	if ResourceLoader.exists(EXTERNAL_GLB_PATH):
		var packed: Resource = ResourceLoader.load(EXTERNAL_GLB_PATH)
		if packed is PackedScene:
			var inst: Node = (packed as PackedScene).instantiate()
			if inst is Node3D:
				_external_model = inst as Node3D
				_tilt_pivot.add_child(_external_model)
				_external_anim_player = _find_animation_player(_external_model)
				return

	_build_procedural_bike()
	_build_procedural_rider()


func apply_telemetry(snapshot: Dictionary, delta: float) -> void:
	var speed_mps: float = maxf(0.0, float(snapshot.get("speed_mps", 0.0)))
	var cadence_rpm: float = maxf(0.0, float(snapshot.get("cadence_rpm", 0.0)))
	var grade_pct: float = float(snapshot.get("grade_pct", 0.0))
	var curvature: float = float(snapshot.get("curvature", 0.0))

	if cadence_rpm <= 0.1 and speed_mps > 0.2:
		cadence_rpm = clampf(speed_mps * 10.5, 45.0, 112.0)

	# Smooth bike lean into turns (flat_dir.cross(fwd_ahead).y > 0 is left turn, matching +rotation.z).
	var target_lean: float = clampf(curvature * 2.6 * (0.45 + minf(speed_mps / 14.0, 0.8)), -0.22, 0.22)
	var lean_alpha: float = clampf(delta * 5.0, 0.0, 1.0)
	_lean_rad = lerpf(_lean_rad, target_lean, lean_alpha)
	_tilt_pivot.rotation.z = _lean_rad

	# Blend out-of-the-saddle climbing posture when grade exceeds 10%.
	var target_climb: float = clampf((grade_pct - 9.5) / 2.5, 0.0, 1.0)
	_climb_blend = lerpf(_climb_blend, target_climb, clampf(delta * 4.0, 0.0, 1.0))

	var wheel_omega: float = speed_mps / WHEEL_RADIUS_M
	_wheel_angle -= wheel_omega * delta
	var crank_omega: float = (cadence_rpm / 60.0) * TAU
	_crank_angle += crank_omega * delta

	if _external_anim_player != null:
		_external_anim_player.speed_scale = clampf(cadence_rpm / 82.0, 0.25, 2.2)
		return

	if _front_wheel != null:
		_front_wheel.rotation.x = _wheel_angle
	if _rear_wheel != null:
		_rear_wheel.rotation.x = _wheel_angle
	if _crank_pivot != null:
		_crank_pivot.rotation.x = -_crank_angle

	if _rider_body != null:
		var pedal_sin: float = sin(_crank_angle)
		var rock_side: float = pedal_sin * lerpf(0.025, 0.115, _climb_blend)
		_tilt_pivot.rotation.z += rock_side

		# Out-of-the-saddle elevation & forward shift on steep climbs (>10% grade).
		_rider_body.position.y = lerpf(0.0, 0.13, _climb_blend) + absf(pedal_sin) * lerpf(0.008, 0.032, _climb_blend)
		_rider_body.position.z = lerpf(0.0, -0.11, _climb_blend)

		# Aggressive pro aero tuck (~50° forward lean from vertical) with subtle 2.5° hip/torso rhythm.
		_torso_pivot.rotation.x = lerpf(-0.88, -0.72, _climb_blend) + sin(_crank_angle * 2.0) * 0.016
		_torso_pivot.rotation.z = pedal_sin * lerpf(0.044, 0.088, _climb_blend)
		_torso_pivot.rotation.y = pedal_sin * lerpf(0.038, 0.072, _climb_blend)
		if _head_pivot != null:
			_head_pivot.rotation.x = lerpf(0.76, 0.62, _climb_blend) - sin(_crank_angle * 2.0) * 0.012
			_head_pivot.rotation.z = -_torso_pivot.rotation.z * 0.55

		# Rhythmic high-cadence pedaling linked to crank phase.
		var l_phase: float = _crank_angle
		var r_phase: float = _crank_angle + PI
		_left_thigh.rotation.x = 0.60 + sin(l_phase) * 0.36 - _climb_blend * 0.16
		_left_calf.rotation.x = -0.84 - cos(l_phase) * 0.38 + _climb_blend * 0.22
		_right_thigh.rotation.x = 0.60 + sin(r_phase) * 0.36 - _climb_blend * 0.16
		_right_calf.rotation.x = -0.84 - cos(r_phase) * 0.38 + _climb_blend * 0.22

		# Bent, tucked aero arms anchored to brake hoods/drops, flexing subtly to absorb cadence.
		var flex_l: float = pedal_sin * lerpf(0.028, 0.055, _climb_blend)
		var flex_r: float = -flex_l
		_left_arm.rotation.x = lerpf(1.44, 1.26, _climb_blend) - flex_l
		_left_arm.rotation.z = lerpf(0.06, 0.04, _climb_blend)
		_right_arm.rotation.x = lerpf(1.44, 1.26, _climb_blend) - flex_r
		_right_arm.rotation.z = lerpf(-0.06, -0.04, _climb_blend)
		if _left_forearm != null:
			_left_forearm.rotation.x = lerpf(0.42, 0.34, _climb_blend) + flex_l * 1.15
			_left_forearm.rotation.z = lerpf(-0.22, -0.14, _climb_blend)
		if _right_forearm != null:
			_right_forearm.rotation.x = lerpf(0.42, 0.34, _climb_blend) + flex_r * 1.15
			_right_forearm.rotation.z = lerpf(0.22, 0.14, _climb_blend)


func _build_contact_shadow() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 0.58
	disc.bottom_radius = 0.58
	disc.height = 0.02
	disc.radial_segments = 16
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.08, 0.15, 0.24, 0.36)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var shadow := MeshInstance3D.new()
	shadow.mesh = disc
	shadow.position = Vector3(0.0, 0.025, 0.0)
	shadow.scale = Vector3(0.75, 1.0, 1.55)
	shadow.material_override = mat
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)


func _build_procedural_bike() -> void:
	var frame_mat := _mat(Color("#1EB9B0"), 0.28, 0.35)
	var accent_mat := _mat(Color("#FF7366"), 0.32, 0.15)
	var dark_mat := _mat(Color("#242B34"), 0.58, 0.2)
	var alloy_mat := _mat(Color("#CFD8E3"), 0.25, 0.72)

	# Grounded front & rear wheels (tire bottom sits right at y = 0.0).
	_rear_wheel = _build_wheel(Vector3(0.0, WHEEL_RADIUS_M, WHEEL_BASE_HALF), dark_mat, alloy_mat)
	_front_wheel = _build_wheel(Vector3(0.0, WHEEL_RADIUS_M, -WHEEL_BASE_HALF), dark_mat, alloy_mat)
	_tilt_pivot.add_child(_rear_wheel)
	_tilt_pivot.add_child(_front_wheel)

	# Sleek rounded road bike tubes.
	_add_tube(_tilt_pivot, Vector3(0.0, 0.32, 0.08), Vector3(0.0, 0.78, -0.34), 0.028, frame_mat) # Down tube
	_add_tube(_tilt_pivot, Vector3(0.0, 0.80, -0.35), Vector3(0.0, 0.80, 0.24), 0.024, frame_mat) # Top tube
	_add_tube(_tilt_pivot, Vector3(0.0, 0.32, 0.08), Vector3(0.0, 0.90, 0.26), 0.025, frame_mat) # Seat tube
	_add_tube(_tilt_pivot, Vector3(0.0, 0.85, -0.36), Vector3(0.0, 0.34, -WHEEL_BASE_HALF), 0.020, accent_mat) # Fork
	_add_tube(_tilt_pivot, Vector3(0.0, 0.32, 0.08), Vector3(0.0, 0.34, WHEEL_BASE_HALF), 0.017, frame_mat) # Chainstay
	_add_tube(_tilt_pivot, Vector3(0.0, 0.78, 0.24), Vector3(0.0, 0.34, WHEEL_BASE_HALF), 0.014, frame_mat) # Seatstay

	# Saddle & post.
	_add_box(_tilt_pivot, Vector3(0.0, 0.94, 0.28), Vector3(0.11, 0.045, 0.26), dark_mat)

	# Stem, wide drop handlebars, and brake hoods.
	_add_tube(_tilt_pivot, Vector3(0.0, 0.84, -0.35), Vector3(0.0, 0.91, -0.45), 0.020, dark_mat)
	_add_tube(_tilt_pivot, Vector3(-0.21, 0.91, -0.45), Vector3(0.21, 0.91, -0.45), 0.018, dark_mat)
	_add_tube(_tilt_pivot, Vector3(-0.21, 0.91, -0.45), Vector3(-0.21, 0.81, -0.48), 0.017, accent_mat)
	_add_tube(_tilt_pivot, Vector3(0.21, 0.91, -0.45), Vector3(0.21, 0.81, -0.48), 0.017, accent_mat)
	_add_box(_tilt_pivot, Vector3(-0.205, 0.945, -0.485), Vector3(0.042, 0.075, 0.068), dark_mat)
	_add_box(_tilt_pivot, Vector3(0.205, 0.945, -0.485), Vector3(0.042, 0.075, 0.068), dark_mat)

	# Crankset & pedals.
	_crank_pivot = Node3D.new()
	_crank_pivot.position = Vector3(0.0, 0.32, 0.08)
	_tilt_pivot.add_child(_crank_pivot)

	_add_box(_crank_pivot, Vector3(-0.08, CRANK_RADIUS_M * 0.5, 0.0), Vector3(0.025, CRANK_RADIUS_M, 0.03), alloy_mat)
	_add_box(_crank_pivot, Vector3(-0.12, CRANK_RADIUS_M, 0.0), Vector3(0.09, 0.025, 0.08), dark_mat)
	_add_box(_crank_pivot, Vector3(0.08, -CRANK_RADIUS_M * 0.5, 0.0), Vector3(0.025, CRANK_RADIUS_M, 0.03), alloy_mat)
	_add_box(_crank_pivot, Vector3(0.12, -CRANK_RADIUS_M, 0.0), Vector3(0.09, 0.025, 0.08), dark_mat)


func _build_wheel(center: Vector3, tire_mat: StandardMaterial3D, rim_mat: StandardMaterial3D) -> Node3D:
	var wheel := Node3D.new()
	wheel.position = center

	var torus := TorusMesh.new()
	torus.inner_radius = WHEEL_RADIUS_M - 0.048
	torus.outer_radius = WHEEL_RADIUS_M
	torus.rings = 20
	torus.ring_segments = 10
	var tire := MeshInstance3D.new()
	tire.mesh = torus
	tire.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	tire.material_override = tire_mat
	wheel.add_child(tire)

	# Clean stylized rim cross-spokes so wheel rotation reads clearly on camera.
	_add_box(wheel, Vector3.ZERO, Vector3(0.015, WHEEL_RADIUS_M * 1.75, 0.025), rim_mat)
	_add_box(wheel, Vector3.ZERO, Vector3(0.015, 0.025, WHEEL_RADIUS_M * 1.75), rim_mat)
	return wheel


func _build_procedural_rider() -> void:
	var jersey_mat := _mat(Color("#FF7366"), 0.58, 0.05) # Coral hero jersey
	var bib_mat := _mat(Color("#1A3547"), 0.62, 0.05) # Deep coastal navy bibs
	var trim_mat := _mat(Color("#2EC4B6"), 0.50, 0.08) # Teal trim
	var skin_mat := _mat(Color("#E8B490"), 0.68, 0.02)
	var helmet_mat := _mat(Color("#F6F9FC"), 0.24, 0.12)
	var visor_mat := _mat(Color("#1B2838"), 0.12, 0.65)
	var shoe_mat := _mat(Color("#FFFFFF"), 0.42, 0.05)

	_rider_body = Node3D.new()
	_rider_body.name = "RiderBody"
	_tilt_pivot.add_child(_rider_body)

	# Pelvis / hips seated on saddle.
	_add_capsule(_rider_body, Vector3(0.0, 1.00, 0.24), 0.12, 0.28, bib_mat, Vector3(0.0, 0.0, 90.0))

	# Legs (articulated thighs + calves + cycling shoes).
	_left_thigh = _build_limb(_rider_body, Vector3(-0.11, 0.99, 0.22), 0.068, 0.38, bib_mat)
	_left_calf = _build_limb(_left_thigh, Vector3(0.0, -0.34, 0.0), 0.048, 0.36, skin_mat)
	_add_box(_left_calf, Vector3(0.0, -0.35, -0.05), Vector3(0.09, 0.075, 0.18), shoe_mat)

	_right_thigh = _build_limb(_rider_body, Vector3(0.11, 0.99, 0.22), 0.068, 0.38, bib_mat)
	_right_calf = _build_limb(_right_thigh, Vector3(0.0, -0.34, 0.0), 0.048, 0.36, skin_mat)
	_add_box(_right_calf, Vector3(0.0, -0.35, -0.05), Vector3(0.09, 0.075, 0.18), shoe_mat)

	# Torso leaning forward into aggressive ~50° pro Tour de France aero tuck.
	_torso_pivot = Node3D.new()
	_torso_pivot.position = Vector3(0.0, 1.03, 0.21)
	_torso_pivot.rotation.x = -0.88
	_rider_body.add_child(_torso_pivot)

	_add_capsule(_torso_pivot, Vector3(0.0, 0.26, 0.0), 0.142, 0.56, jersey_mat, Vector3.ZERO)
	# Teal racing band across back/shoulders for clear silhouette from the close chase cam.
	_add_box(_torso_pivot, Vector3(0.0, 0.34, 0.125), Vector3(0.25, 0.075, 0.036), trim_mat)
	# Back jersey pocket trio & subtle reflective race-strip detail.
	_add_box(_torso_pivot, Vector3(-0.075, 0.12, 0.132), Vector3(0.068, 0.085, 0.028), trim_mat)
	_add_box(_torso_pivot, Vector3(0.0, 0.12, 0.136), Vector3(0.068, 0.085, 0.028), helmet_mat)
	_add_box(_torso_pivot, Vector3(0.075, 0.12, 0.132), Vector3(0.068, 0.085, 0.028), trim_mat)

	# Shoulders & articulated two-segment arms (elbows bent & tucked inward toward drop hoods).
	_left_arm = _build_limb(_torso_pivot, Vector3(-0.17, 0.44, -0.01), 0.046, 0.29, jersey_mat)
	_left_arm.rotation = Vector3(1.44, 0.0, 0.06)
	_left_forearm = _build_limb(_left_arm, Vector3(0.0, -0.25, 0.0), 0.036, 0.25, skin_mat)
	_left_forearm.rotation = Vector3(0.42, 0.0, -0.22)
	_add_box(_left_forearm, Vector3(0.0, -0.24, 0.0), Vector3(0.055, 0.072, 0.062), bib_mat) # Glove/hand

	_right_arm = _build_limb(_torso_pivot, Vector3(0.17, 0.44, -0.01), 0.046, 0.29, jersey_mat)
	_right_arm.rotation = Vector3(1.44, 0.0, -0.06)
	_right_forearm = _build_limb(_right_arm, Vector3(0.0, -0.25, 0.0), 0.036, 0.25, skin_mat)
	_right_forearm.rotation = Vector3(0.42, 0.0, 0.22)
	_add_box(_right_forearm, Vector3(0.0, -0.24, 0.0), Vector3(0.055, 0.072, 0.062), bib_mat) # Glove/hand

	# Head slightly tucked forward, eyes up looking ahead down the road.
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 0.50, -0.04)
	_head_pivot.rotation.x = 0.76
	_torso_pivot.add_child(_head_pivot)

	_add_sphere(_head_pivot, Vector3(0.0, 0.05, 0.0), 0.112, skin_mat)
	_add_sphere(_head_pivot, Vector3(0.0, 0.10, 0.01), 0.132, helmet_mat, Vector3(0.98, 0.84, 1.26))
	_add_box(_head_pivot, Vector3(0.0, 0.105, 0.13), Vector3(0.068, 0.042, 0.13), trim_mat) # Aero helmet tail
	_add_box(_head_pivot, Vector3(0.0, 0.04, -0.10), Vector3(0.18, 0.05, 0.05), visor_mat)


func _build_limb(parent: Node3D, offset: Vector3, radius: float, height: float, mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = offset
	parent.add_child(pivot)
	_add_capsule(pivot, Vector3(0.0, -height * 0.42, 0.0), radius, height, mat, Vector3.ZERO)
	return pivot


func _add_tube(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> void:
	var diff: Vector3 = b - a
	var length: float = diff.length()
	if length < 0.001:
		return
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = length
	cyl.radial_segments = 8
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.position = (a + b) * 0.5
	var up_dir: Vector3 = diff.normalized()
	var basis := Basis()
	var helper: Vector3 = Vector3.RIGHT if absf(up_dir.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var x_axis: Vector3 = up_dir.cross(helper).normalized()
	var z_axis: Vector3 = x_axis.cross(up_dir).normalized()
	basis = Basis(x_axis, up_dir, z_axis)
	mi.transform = Transform3D(basis, (a + b) * 0.5)
	mi.material_override = mat
	parent.add_child(mi)


func _add_capsule(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material, rot_deg: Vector3) -> void:
	var cap := CapsuleMesh.new()
	cap.radius = radius
	cap.height = height
	cap.radial_segments = 10
	cap.rings = 4
	var mi := MeshInstance3D.new()
	mi.mesh = cap
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)


func _add_sphere(parent: Node3D, pos: Vector3, radius: float, mat: Material, scale_vec: Vector3 = Vector3.ONE) -> void:
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	sph.radial_segments = 12
	sph.rings = 6
	var mi := MeshInstance3D.new()
	mi.mesh = sph
	mi.position = pos
	mi.scale = scale_vec
	mi.material_override = mat
	parent.add_child(mi)


func _add_box(parent: Node3D, pos: Vector3, size_vec: Vector3, mat: Material) -> void:
	var box := BoxMesh.new()
	box.size = size_vec
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)


func _mat(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found: AnimationPlayer = _find_animation_player(child)
		if found != null:
			return found
	return null
