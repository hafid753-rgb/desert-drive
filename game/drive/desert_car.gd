class_name DesertCar
extends Node3D
## Arcade car for the driving test. Four sampled terrain contacts support
## a spring/damper chassis over dunes, slopes and the pond bed,
## and its handling is a simple slip model tuned for loose sand:
##   * engine force along the heading, rolling drag
##   * lateral grip that lets the tail step out (handbrake = big drift)
##   * surfaces: sand, water (heavy drag, spray, ripples), soft sand (wheels
##     spin, the car digs in and stops: stuck)
## It joins the "player" group so the shared systems follow it: the sand
## interaction mask (tyre grooves), grass parting, the oasis splash/ripples.
## `velocity` is exposed for those systems.

signal stuck_changed(stuck: bool)
signal landed(impact: float)

var velocity := Vector3.ZERO
var yaw := 0.0
var yaw_rate := 0.0
var throttle := 0.0
var steer := 0.0
var handbrake := false
var autopilot: Callable          # returns [throttle, steer, handbrake] (teaser)
var oasis: Oasis
## Optional water test (e.g. a sebkha): Callable(Vector3) -> bool
var water_fn: Callable
## Optional authoritative height function when a long jump outlasts the
## wheel ray (DuneSea uses the same height function for mesh and collision).
var ground_fn: Callable
## Tuning per scene (the dune run is faster and dustier)
var max_speed := 22.0
var engine := 12.0
var dust_scale := 1.0
## A merged, sunlit density volume behind the car (the dune run).
var plume := false
var _plume: MetaballDust
var sun_light: DirectionalLight3D
## water: engine share kept and extra drag (deep pond vs sheet water)
var water_power := 0.45
var water_drag := 1.1
var airborne := false
var vy := 0.0
var pusher: AnimatableBody3D
## Soft-sand pits: [centre (Vector3), radius]
var soft_pits: Array = []
var stuck := false
var sink := 0.0
var in_water := false
var on_soft := false
## Instrumentation for the dune driving challenge. A diagonal approach
## reduces the grade measured along the wheelbase.
var climb_angle := 0.0
var traction := 1.0
var wheel_slip := 0.0

var body: MeshInstance3D
var wheels: Array[Node3D] = []
var imported_wheels: Array[Node3D] = []
var _imported_wheel_y: Array[float] = []
var _tyre_radius := 0.30
var _wheel_spin := 0.0
var _steer_vis := 0.0
var _pitch := 0.0
var _roll := 0.0
var _pitch_speed := 0.0
var _roll_speed := 0.0
var _suspension_initialized := false
var wheel_compression: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _ground_y := 0.0
var _prev_wheel_world: Array[Vector3] = []
var _dust: Array[CPUParticles3D] = []
var _sand_streaks: Array[CPUParticles3D] = []
var sand_spray_intensity := 0.0
var _spray: CPUParticles3D
var _roost: Array[CPUParticles3D] = []
var _ripple_cd := 0.0
var _stuck_t := 0.0

const REVERSE := 6.0
const DRAG := 0.28
const GRIP := 3.4
const GRIP_HANDBRAKE := 0.5
const TURN := 2.3
const MASS := 1300.0
const GRAVITY := 9.81
const SPRING_OMEGA := 11.0
const SPRING_DAMPING := 0.82
const SPRING_K := MASS * SPRING_OMEGA * SPRING_OMEGA / 4.0
const SPRING_C := MASS * SPRING_DAMPING * SPRING_OMEGA / 2.0
const STATIC_SAG := GRAVITY / (SPRING_OMEGA * SPRING_OMEGA)
const RIDE_HEIGHT := 0.28
const WHEEL_DROOP := 0.38
const PITCH_INERTIA := 920.0
const ROLL_INERTIA := 510.0


func _ready() -> void:
	add_to_group("player")
	var mat := CharacterArt.toon_material(Color(0.12, 0.08, 0.07), 0.0, "gloss")
	body = MeshInstance3D.new()
	body.mesh = VoxelCar.body_mesh()
	body.material_override = mat
	add_child(body)
	var wmat := CharacterArt.toon_material(Color(0.1, 0.08, 0.07), 0.0, "leather")
	var wm := VoxelCar.wheel_mesh()
	var i := 0
	for p in VoxelCar.wheel_positions():
		var pivot := Node3D.new()       # steering pivot
		pivot.position = p
		add_child(pivot)
		var w := MeshInstance3D.new()
		w.mesh = wm
		w.material_override = wmat
		if p.x > 0.0:
			w.scale = Vector3(-1, 1, 1)
		pivot.add_child(w)
		wheels.append(pivot)
		_prev_wheel_world.append(Vector3.ZERO)
		if i >= 2:
			var dd := _make_dust(Color(0.85, 0.65, 0.48), Color(0.67, 0.46, 0.32),
				int((10 if plume else 24) * dust_scale * dust_scale),
				(0.25 if plume else 0.38) * dust_scale)
			dd.lifetime = (0.9 if plume else 1.1) * dust_scale
			_dust.append(dd)
			_sand_streaks.append(_make_sand_streaks())
			var roost := _make_dust(Color(0.76, 0.53, 0.33), Color(0.55, 0.36, 0.24), 28, 0.20)
			roost.gravity = Vector3(0, -4.0, 0)
			roost.initial_velocity_min = 3.0
			roost.initial_velocity_max = 6.0
			roost.spread = 22.0
			roost.lifetime = 0.6
			_roost.append(roost)
		i += 1
	# CC0 body and four separate wheel meshes. Keep the original voxel model
	# as a fallback, while retaining its wheel locations for terrain sampling,
	# grooves, dust and collision. The imported car faces +Z; gameplay faces -Z.
	var sedan := load("res://game/art/vehicles/grab3d_1980s_sedan/1980s-sedan.glb") as PackedScene
	if sedan:
		var visual := sedan.instantiate() as Node3D
		visual.rotation.y = PI
		# The GLB origin is at ground level, the suspension origin at ride height.
		visual.position.y = -RIDE_HEIGHT
		add_child(visual)
		body.visible = false
		for wheel in wheels:
			(wheel.get_child(0) as MeshInstance3D).visible = false
		_finish_sedan(visual)
		for suffix in ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"]:
			var found := visual.find_child("*" + suffix, true, false) as MeshInstance3D
			if found:
				imported_wheels.append(found)
				_imported_wheel_y.append(found.position.y)
				_tyre_radius = found.get_aabb().size.y * 0.5
	_spray = _make_dust(Color(0.93, 0.95, 0.9), Color(0.55, 0.72, 0.72), int(90 * dust_scale), 0.22 * sqrt(dust_scale), true)
	_spray.gravity = Vector3(0, -6.0, 0)
	_spray.initial_velocity_min = 2.5
	_spray.initial_velocity_max = 5.0
	_spray.spread = 55.0
	_spray.lifetime = 0.9
	if plume:
		_plume = MetaballDust.new()
		_plume.top_level = true
		add_child(_plume)
	yaw = rotation.y
	# pushes crates and shed planks (rigid bodies on mask 4)
	pusher = AnimatableBody3D.new()
	pusher.sync_to_physics = true
	pusher.collision_layer = 4
	pusher.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.1, 4.4)
	cs.shape = box
	cs.position = Vector3(0, 0.75, 0)
	pusher.add_child(cs)
	add_child(pusher)


func _finish_sedan(visual: Node3D) -> void:
	var painted := visual.find_child("*_body", true, false) as MeshInstance3D
	var enamel := ShaderMaterial.new()
	enamel.shader = preload("res://game/drive/sedan_enamel.gdshader")
	enamel.set_shader_parameter("body_albedo", preload("res://game/art/vehicles/grab3d_1980s_sedan/1980s-sedan_1980s-sedan_body_basecolor.jpg"))
	enamel.set_shader_parameter("body_orm", preload("res://game/art/vehicles/grab3d_1980s_sedan/1980s-sedan_1980s-sedan_body_metallic-1980s-sedan_body_roughness.jpg"))
	enamel.set_shader_parameter("body_normal", preload("res://game/art/vehicles/grab3d_1980s_sedan/1980s-sedan_1980s-sedan_body_normal.jpg"))
	painted.set_surface_override_material(0, enamel)
	var windows := visual.find_child("*_windows", true, false) as MeshInstance3D
	var glass := windows.get_active_material(0).duplicate() as StandardMaterial3D
	glass.albedo_color = Color(0.23, 0.33, 0.37, 0.58)
	glass.roughness = 0.12
	windows.set_surface_override_material(0, glass)


func _make_dust(lit: Color, shade: Color, amount: int, size: float, water: bool = false) -> CPUParticles3D:
	var m := ShaderMaterial.new()
	if water:
		m.shader = preload("res://game/shaders/dust_dither.gdshader")
		m.set_shader_parameter("quad_size", size)
	else:
		m.shader = preload("res://game/drive/tyre_dust.gdshader")
	m.set_shader_parameter("lit", lit)
	m.set_shader_parameter("shade", shade)
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = m
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.6))
	grow.add_point(Vector2(1, 2.6))
	var p := CPUParticles3D.new()
	p.top_level = true
	p.mesh = q
	p.amount = amount
	p.lifetime = 1.6
	p.local_coords = false
	p.emitting = false
	p.spread = 30.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.4
	p.gravity = Vector3(0, -0.5, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.color_ramp = fade
	p.scale_amount_curve = grow
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.2
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _make_sand_streaks() -> CPUParticles3D:
	# Each streak follows the projected velocity of a ballistic grain cluster.
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/drive/sand_streak.gdshader")
	var q := QuadMesh.new()
	q.size = Vector2(0.038, 0.19)
	q.material = m
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.88))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	var p := CPUParticles3D.new()
	p.top_level = true
	p.mesh = q
	p.amount = 36
	p.lifetime = 0.55
	p.local_coords = false
	p.emitting = false
	p.spread = 21.0
	p.initial_velocity_min = 3.5
	p.initial_velocity_max = 6.5
	p.gravity = Vector3(0, -11.0, 0)
	p.particle_flag_align_y = true
	p.color_ramp = fade
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.08
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _read_input() -> void:
	if autopilot.is_valid():
		var a: Array = autopilot.call()
		throttle = a[0]
		steer = a[1]
		handbrake = a[2]
		return
	var mv: Vector2 = GameInput.touch_move
	throttle = clampf(Input.get_axis("ui_down", "ui_up") - mv.y, -1.0, 1.0)
	steer = clampf(Input.get_axis("ui_left", "ui_right") + mv.x, -1.0, 1.0)
	handbrake = Input.is_action_pressed("ui_accept")


func _physics_process(delta: float) -> void:
	_read_input()
	var pos := global_position
	in_water = (oasis != null and oasis.is_water(pos)) or (water_fn.is_valid() and water_fn.call(pos))
	on_soft = false
	for pit in soft_pits:
		if Vector2(pos.x - pit[0].x, pos.z - pit[0].z).length() < pit[1]:
			on_soft = true
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var vl := velocity.dot(fwd)
	var vt := velocity.dot(right)
	var road := _wheel_heights(pos, yaw)
	var wheelbase := absf(VoxelCar.wheel_positions()[0].z - VoxelCar.wheel_positions()[2].z)
	var track := absf(VoxelCar.wheel_positions()[0].x * 2.0)
	var road_pitch := atan2((road[0] + road[1] - road[2] - road[3]) * 0.5, wheelbase)
	var road_roll := atan2((road[1] + road[3] - road[0] - road[2]) * 0.5, track)
	climb_angle = rad_to_deg(road_pitch)
	var uphill := maxf(0.0, sin(road_pitch))
	# Loose sand gives up grip on a steep ascent. The same face is much
	# easier when crossed diagonally, since wheelbase grade becomes lower.
	traction = 1.0 - 0.86 * smoothstep(0.04, 0.41, uphill)
	wheel_slip = maxf(0.0, throttle) * (1.0 - traction)
	var power := engine
	var drag := DRAG
	var grip := GRIP_HANDBRAKE if handbrake else GRIP
	if airborne:
		traction = 1.0
		wheel_slip = 0.0
		road_pitch = 0.0
		road_roll = 0.0
		uphill = 0.0
		power = 0.0
		drag = 0.02
		grip = 0.04
	drag += uphill * 1.8
	grip *= lerpf(1.0, 0.65, clampf(uphill * 2.5, 0.0, 1.0))
	if in_water and not airborne:
		power *= water_power
		drag += water_drag
		grip = maxf(grip, 2.0)
	if on_soft and not airborne:
		# the wheels dig instead of driving: power goes into spin
		power *= 0.08
		drag += 2.6 + sink * 10.0
		grip = 6.0
	var push := throttle * (power * traction if throttle >= 0.0 else REVERSE)
	if airborne:
		push = 0.0
	if handbrake:
		push *= 0.4
		drag += 0.35
	# Gravity acts along the dune in both axes. Stored momentum can carry a
	# car over a crest; low-speed, straight-on climbs can stall and roll back.
	vl += (push - 9.81 * sin(road_pitch)) * delta
	vl -= vl * drag * delta
	vl = clampf(vl, -8.0, max_speed)
	vt = (vt - 9.81 * sin(road_roll) * delta) * exp(-grip * delta)
	# steering: needs speed, reverses in reverse; handbrake swings the tail
	var speed_k := clampf(absf(vl) / 6.0, 0.0, 1.0) * signf(vl if absf(vl) > 0.1 else 1.0)
	var target_rate := -steer * TURN * speed_k * (1.8 if handbrake else 1.0)
	if airborne:
		target_rate *= 0.15
	if on_soft:
		target_rate *= 0.2
	yaw_rate = lerpf(yaw_rate, target_rate, 1.0 - exp(-(5.0 if handbrake else 8.0) * delta))
	yaw += yaw_rate * delta
	velocity = fwd * vl + right * vt
	velocity.y = 0.0
	pos += velocity * delta
	# ride the ground: four wheel rays
	var hits := _wheel_heights(pos, yaw)
	var gy := (hits[0] + hits[1] + hits[2] + hits[3]) * 0.25
	var front := (hits[0] + hits[1]) * 0.5
	var rear := (hits[2] + hits[3]) * 0.5
	var left := (hits[0] + hits[2]) * 0.5
	var rgt := (hits[1] + hits[3]) * 0.5
	var wb := absf(VoxelCar.wheel_positions()[0].z - VoxelCar.wheel_positions()[2].z)
	var tr := absf(VoxelCar.wheel_positions()[0].x * 2.0)
	# The four contact points support the chassis through spring/damper forces.
	# Soft sand lowers the contact height and lets the body settle into it.
	if on_soft and absf(throttle) > 0.2:
		sink = minf(sink + delta * 0.09, 0.26)
	var slope_pitch := atan2(front - rear, wb)
	var slope_roll := atan2(rgt - left, tr)
	if not _suspension_initialized:
		pos.y = gy - sink + RIDE_HEIGHT
		_pitch = slope_pitch
		_roll = slope_roll
		_suspension_initialized = true
	pos = _integrate_suspension(pos, road, hits, gy, delta)
	global_position = pos
	rotation = Vector3(_pitch, yaw, _roll)
	velocity.y = vy
	if on_soft and absf(throttle) > 0.2 and Vector2(velocity.x, velocity.z).length() < 1.2:
		_stuck_t += delta
	else:
		_stuck_t = maxf(0.0, _stuck_t - delta)
	var now_stuck := _stuck_t > 0.6
	if now_stuck != stuck:
		stuck = now_stuck
		stuck_changed.emit(stuck)
	_wheels_and_fx(delta, vl, vt, hits)


func _integrate_suspension(at: Vector3, previous_ground: Array[float], hits: Array[float],
		mean_ground: float, delta: float) -> Vector3:
	# Four vertical springs act at the wheel contact points. Semi-implicit
	# Euler keeps the damped suspension stable at the fixed physics step.
	var force_sum := 0.0
	var pitch_torque := 0.0
	var roll_torque := 0.0
	var wheels_at: Array[Vector3] = VoxelCar.wheel_positions()
	for i in 4:
		var arm := wheels_at[i]
		var anchor_y := at.y - sin(_pitch) * arm.z + sin(_roll) * arm.x
		# A damper resists change in spring length. A steady descent moves the
		# wheel contact down along with the chassis.
		var road_speed := (hits[i] - previous_ground[i]) / delta
		var point_speed := vy - _pitch_speed * arm.z + _roll_speed * arm.x - road_speed
		var stretch := anchor_y - (hits[i] - sink + RIDE_HEIGHT)
		var force := 0.0
		if stretch < WHEEL_DROOP:
			force = clampf(SPRING_K * (STATIC_SAG - stretch) - SPRING_C * point_speed,
				0.0, MASS * GRAVITY * 0.8)
		wheel_compression[i] = clampf(STATIC_SAG - stretch, 0.0, WHEEL_DROOP)
		force_sum += force
		pitch_torque -= arm.z * force
		roll_torque += arm.x * force
	var was_airborne := airborne
	airborne = force_sum < 1.0
	vy += (force_sum / MASS - GRAVITY) * delta
	_pitch_speed += pitch_torque / PITCH_INERTIA * delta
	_roll_speed += roll_torque / ROLL_INERTIA * delta
	if airborne:
		_pitch_speed *= exp(-0.8 * delta)
		_roll_speed *= exp(-0.8 * delta)
	at.y += vy * delta
	_pitch = clampf(_pitch + _pitch_speed * delta, -0.65, 0.65)
	_roll = clampf(_roll + _roll_speed * delta, -0.48, 0.48)
	# Chassis clearance is a simple collision constraint independent of the
	# visual wheel travel. It prevents a concave/convex dune crossing from
	# pushing the floorpan through the heightfield between wheel contacts.
	var centre_ground := _ground_at(at)
	var floor_y := maxf(mean_ground - sink + 0.12, centre_ground - sink + RIDE_HEIGHT)
	if at.y < floor_y:
		if was_airborne and vy < -1.0:
			landed.emit(-vy)
		at.y = floor_y
		var road_speed := (mean_ground - (previous_ground[0] + previous_ground[1]
			+ previous_ground[2] + previous_ground[3]) * 0.25) / delta
		vy = maxf(road_speed, vy)
		airborne = false
	elif was_airborne and not airborne:
		landed.emit(maxf(0.0, -vy))
	return at


func _ground_at(p: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 10.0, p - Vector3.UP * 65.0, 1)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		return (hit["position"] as Vector3).y
	return ground_fn.call(p.x, p.z) if ground_fn.is_valid() else 0.0


func _wheel_heights(at: Vector3, heading: float) -> Array[float]:
	var heights: Array[float] = []
	var car_basis := Basis(Vector3.UP, heading)
	for wheel in VoxelCar.wheel_positions():
		heights.append(_ground_at(at + car_basis * Vector3(wheel.x, 0, wheel.z)))
	return heights


func _wheels_and_fx(delta: float, vl: float, vt: float, support_heights: Array[float]) -> void:
	var r := VoxelCar.WHEEL_R * VoxelCar.VOX
	var speed := Vector2(velocity.x, velocity.z).length()
	var spin_rate := vl / (_tyre_radius if not imported_wheels.is_empty() else r)
	var spinning := (on_soft and absf(throttle) > 0.2) or (handbrake == false and throttle > 0.8 and absf(vl) < 4.0) or (wheel_slip > 0.38 and speed * speed < 90.0)
	if spinning:
		spin_rate = 28.0 * signf(throttle)
	_wheel_spin += spin_rate * delta
	_steer_vis = lerpf(_steer_vis, -steer * 0.5, 1.0 - exp(-10.0 * delta))
	var contacts: Array[Vector3] = []
	var anchors := VoxelCar.wheel_positions()
	var unyaw := Basis(Vector3.UP, -yaw)
	for i in wheels.size():
		var piv := wheels[i]
		# The body follows the average of four supports. Near a curved crest
		# the individual wheels need a small suspension offset or the rear tyre
		# disappears into the dune while the front hangs in the air.
		var wp: Vector3 = anchors[i]
		var projected := to_global(wp)
		var travel := clampf(support_heights[i] + r - projected.y, -0.42, 0.42)
		piv.position.y = wp.y + travel
		piv.rotation.y = _steer_vis if i < 2 else 0.0
		(piv.get_child(0) as Node3D).rotation.x = -_wheel_spin
		var ground: float = support_heights[i]
		if imported_wheels.size() == 4:
			var wheel := imported_wheels[i]
			var axle := wheel.get_parent_node_3d()
			var rest := axle.to_global(Vector3(wheel.position.x, _imported_wheel_y[i], wheel.position.z))
			# The GLB has a narrower track than the handling probes. Interpolate
			# their ground plane at the model hub and project travel along its strut.
			var local := unyaw * (rest - global_position)
			var u := inverse_lerp(anchors[0].x, anchors[1].x, local.x)
			var v := inverse_lerp(anchors[0].z, anchors[2].z, local.z)
			ground = lerpf(lerpf(support_heights[0], support_heights[1], u),
				lerpf(support_heights[2], support_heights[3], u), v)
			var stroke := (ground + _tyre_radius - rest.y) / maxf(axle.global_basis.y.y, 0.5)
			wheel.position.y = _imported_wheel_y[i] + clampf(stroke, -0.16, 0.16)
			wheel.rotation.y = _steer_vis if i < 2 else 0.0
			wheel.rotation.x = _wheel_spin  # The imported car faces the opposite way.
			piv.global_position = wheel.global_position
		contacts.append(Vector3(piv.global_position.x, ground, piv.global_position.z))
	var slip := absf(vt)
	# tyre grooves in the sand (not in the water)
	var sfx := get_tree().get_first_node_in_group("sand_fx")
	for i in wheels.size():
		var wp := contacts[i]
		if sfx and not in_water and not airborne and _prev_wheel_world[i] != Vector3.ZERO and _prev_wheel_world[i].distance_to(wp) > 0.05:
			var depth := 0.50 + 0.40 * wheel_slip if i >= 2 else 0.42
			sfx.groove(_prev_wheel_world[i], wp, 0.24, depth)
		_prev_wheel_world[i] = wp
	# dust behind the rear wheels: speed + slide
	for j in _dust.size():
		var d := _dust[j]
		d.global_position = contacts[2 + j] + Vector3.UP * 0.12
		d.emitting = not in_water and not airborne and (speed > 3.0 or slip > 1.5 or spinning)
		d.speed_scale = clampf(0.6 + (speed + slip * 2.0) / 16.0, 0.6, 1.6)
		var back := -Vector3(-sin(yaw), 0, -cos(yaw))
		d.direction = (back + Vector3(0, 0.7, 0) + Vector3(cos(yaw), 0, -sin(yaw)) * signf(vt) * 0.6).normalized()
	# A hard launch or steep slipping climb throws narrow ballistic grain
	# streaks from each driven rear tyre. Flat cruising stays quiet.
	sand_spray_intensity = maxf(wheel_slip,
		clampf((8.0 - speed) / 8.0, 0.0, 1.0) * 0.45 if throttle > 0.9 else 0.0)
	sand_spray_intensity = maxf(sand_spray_intensity,
		clampf((absf(vt) - 2.0) / 6.0, 0.0, 1.0))
	for j in _sand_streaks.size():
		var streak := _sand_streaks[j]
		streak.global_position = contacts[j + 2] + Vector3.UP * 0.05
		streak.emitting = not airborne and not in_water and sand_spray_intensity > 0.35
		var back := Vector3(sin(yaw), 0, cos(yaw))
		var fan := Vector3(cos(yaw), 0, -sin(yaw)) * (-0.35 if j == 0 else 0.35)
		streak.direction = (back + Vector3.UP * 0.8 + fan).normalized()
		streak.speed_scale = 0.75 + sand_spray_intensity * 0.85
	if _plume:
		_plume.advance(contacts[2], contacts[3], yaw, speed, wheel_slip,
			not in_water and not airborne and (speed > 5.0 or wheel_slip > 0.28),
			sun_light, delta)
	# water: spray from the wheels + rings on the pond
	_spray.emitting = in_water and speed > 1.0
	_spray.global_position = global_position + Vector3(0, 0.15, 0)
	_spray.direction = (-Vector3(-sin(yaw), 0, -cos(yaw)) * 0.6 + Vector3(0, 1.0, 0)).normalized()
	_spray.initial_velocity_max = 5.0 + speed * 0.35
	_spray.spread = 70.0
	_spray.speed_scale = clampf(speed / 8.0, 0.5, 1.6)
	if in_water and oasis:
		_ripple_cd -= delta
		if _ripple_cd <= 0.0:
			oasis.ripple(global_position, clampf(speed / 8.0, 0.4, 1.0))
			_ripple_cd = 0.12
	# stuck: rooster tails of sand thrown back by the spinning rear wheels
	for j in _roost.size():
		var roost := _roost[j]
		roost.emitting = spinning and (on_soft or wheel_slip > 0.38) and not in_water and not airborne
		if roost.emitting:
			var back := -Vector3(-sin(yaw), 0, -cos(yaw)) * signf(throttle)
			roost.global_position = contacts[j + 2] + Vector3.UP * 0.08
			roost.direction = (back + Vector3(0, 0.9, 0)).normalized()
			if sfx and speed < 1.2 and Engine.get_physics_frames() % 10 == 0:
				sfx.crater(roost.global_position, 0.23, 0.70, 0.35)
