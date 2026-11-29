extends "res://game/main.gd"
## "Dune run": the car across a vast dune sea, over the crests, flat out
## across a flooded sebkha, through crate stacks and a tin shed.
##   godot --path . res://game/drive/dune_run.tscn            (drive it)
##   ... -- teaser    scripted run + cinematic cameras (the video)

var car: DesertCar
var sea: DuneSea
var flat: Sebkha
var props: SmashProps
var cam := Camera3D.new()
var teaser := false
var climb_demo := false
var sand_showcase := false
var t := 0.0
var _cap := Label.new()
var _shake := 0.0
var _slowmo_until := -1.0
var _shed_hit_t := -1.0
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _shot := -1
var capture_dir := ""
var _captured := {}

const START_X := -330.0
const CRATE_X := 124.0
const SHED_X := 150.0


func _ready() -> void:
	teaser = OS.get_cmdline_user_args().has("teaser")
	climb_demo = OS.get_cmdline_user_args().has("climb-demo")
	sand_showcase = OS.get_cmdline_user_args().has("sand-showcase")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("output="):
			capture_dir = arg.trim_prefix("output=")
	if not capture_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_dir)
	Settings.quality = 2
	if OS.has_feature("pc"):
		get_viewport().msaa_3d = Viewport.MSAA_2X
	_build_environment()
	# a vast view: haze only far out
	env.fog_depth_begin = 70.0
	env.fog_depth_end = 1100.0
	env.fog_height_density = 0.004
	env.fog_density = 0.55
	env.fog_depth_curve = 1.25
	_golden_hour()
	if OS.get_cmdline_user_args().has("sunset"):
		_sunset()
	sea = DuneSea.new()
	add_child(sea)
	var sand := (sea.get_node("DuneMesh") as MeshInstance3D).material_override as ShaderMaterial
	sand.set_shader_parameter("sand_color", Color("D89D68"))
	sand.set_shader_parameter("shadow_color", Color("B98470"))
	flat = Sebkha.new()
	add_child(flat)
	add_child(SandInteraction.new())
	var flare := LensFlare.new()
	flare.sun = sun
	flare.strength = 0.13
	add_child(flare)
	props = SmashProps.new()
	add_child(props)
	if teaser:
		# Keep the old scripted teaser intact; normal driving and the climb
		# route have no destructible set dressing.
		var cz := _path_z(CRATE_X)
		for k in 3:
			props.crate_stack(Vector3(CRATE_X, DuneSea.SEBKHA_Y, cz + (k - 1) * 3.2), 0.0, 3)
		for k in 2:
			props.crate_stack(Vector3(CRATE_X + 3.0, DuneSea.SEBKHA_Y, cz + (k - 0.5) * 3.2), 0.0, 2)
		props.build_shed(Vector3(SHED_X, DuneSea.SEBKHA_Y, _path_z(SHED_X)), PI * 0.5)
	car = DesertCar.new()
	car.max_speed = 34.0
	car.engine = 12.0
	car.dust_scale = 1.5
	car.plume = true
	car.sun_light = sun
	car.water_fn = flat.is_water
	car.ground_fn = sea.height
	car.water_power = 0.9          # sheet water: a hiss of spray, little drag
	car.water_drag = 0.18
	add_child(car)
	var spawn_x := -150.0 if climb_demo else START_X
	if sand_showcase:
		spawn_x = -435.0
	var sz := _path_z(spawn_x)
	if sand_showcase:
		sz = _showcase_line(spawn_x)
	car.global_position = Vector3(spawn_x, sea.height(spawn_x, sz) + 0.1, sz)
	car.yaw = -PI * 0.5
	car.velocity = Vector3.ZERO if climb_demo else Vector3(18, 0, 0)
	if sand_showcase:
		car.autopilot = _showcase_input
	elif climb_demo:
		car.autopilot = _climb_autopilot
	elif teaser:
		car.autopilot = _autopilot
	else:
		car.autopilot = Callable()
	car.landed.connect(func(v: float) -> void: _shake = maxf(_shake, clampf(v * 0.02, 0.0, 0.35)))
	if OS.get_cmdline_user_args().has("sunset"):
		for sx in [-0.55, 0.55]:
			var hl := SpotLight3D.new()
			hl.light_color = Color(1.0, 0.9, 0.7)
			hl.light_energy = 6.0
			hl.spot_range = 40.0
			hl.spot_angle = 28.0
			hl.position = Vector3(sx, 0.6, -2.0)
			car.add_child(hl)
	add_child(cam)
	cam.fov = 55.0
	cam.far = 1600.0
	cam.current = true
	var layer := CanvasLayer.new()
	add_child(layer)
	_cap.add_theme_color_override("font_color", Color(1.0, 0.97, 0.92))
	_cap.add_theme_color_override("font_shadow_color", Color(0.2, 0.12, 0.08, 0.75))
	_cap.add_theme_constant_override("shadow_offset_x", 2)
	_cap.add_theme_constant_override("shadow_offset_y", 2)
	_cap.add_theme_font_size_override("font_size", 21)
	_cap.position = Vector2(36, 650)
	_cap.visible = not sand_showcase
	layer.add_child(_cap)


## The line the run follows: the dune corridor, then the wet lane of the
## sebkha (weaving through the water), then straight at the crates/shed.
func _path_z(x: float) -> float:
	var dunes := sin(x * 0.006) * 18.0
	var lane := sin(x * 0.05) * 5.0
	var k := smoothstep(-60.0, 0.0, x)
	var z := lerpf(dunes, lane, k)
	var k2 := smoothstep(100.0, 118.0, x)
	return lerpf(z, sin(CRATE_X * 0.05) * 5.0, k2)


func _showcase_line(x: float) -> float:
	var along := x + 435.0
	return 161.0 + 0.10 * along + 17.0 * sin(along / 72.0)


func _showcase_input() -> Array:
	var p := car.global_position
	var ahead := p.x + 12.0
	var target_yaw := atan2(p.x - ahead, p.z - _showcase_line(ahead))
	var turn := wrapf(target_yaw - car.yaw, -PI, PI)
	var speed := Vector2(car.velocity.x, car.velocity.z).length()
	return [clampf(0.50 + (12.0 - speed) * 0.16, 0.05, 1.0), clampf(-turn * 2.0, -1.0, 1.0), false]


func _autopilot() -> Array:
	var p := car.global_position
	var speed := Vector2(car.velocity.x, car.velocity.z).length()
	var ahead := p.x + clampf(10.0 + speed * 0.5, 10.0, 28.0)
	var target := Vector3(ahead, 0, _path_z(ahead))
	var to := Vector3(target.x - p.x, 0, target.z - p.z)
	var want := atan2(-to.x, -to.z)
	var err := wrapf(want - car.yaw, -PI, PI)
	var steer := clampf(-err * 2.4, -1.0, 1.0)
	var thr := 1.0 if p.x < SHED_X + 12.0 else -0.4
	return [thr, steer, false]


## First try the face directly at low speed, back onto flat ground, then
## approach the same crest at an angle so the wheelbase sees a lower grade.
func _climb_autopilot() -> Array:
	if t < 4.2:
		return [1.0, 0.0, false]
	if t < 7.2:
		return [-0.7, 0.0, false]
	var desired := -PI * 0.5 + 0.65
	var error := wrapf(desired - car.yaw, -PI, PI)
	return [1.0, clampf(-error * 2.0, -1.0, 1.0), false]


var _crate_hit_t := -1.0


func _physics_process(_delta: float) -> void:
	if not teaser:
		return
	if _crate_hit_t < 0.0 and car.global_position.x > CRATE_X - 3.0:
		_crate_hit_t = t
		if teaser:
			_slowmo_until = t + 0.8
			Engine.time_scale = 0.3
	if not props.shed_released and car.global_position.distance_to(props.shed_center) < 7.5:
		props.release_shed(car.global_position, car.velocity)
		_shed_hit_t = t
		if teaser:
			_slowmo_until = t + 0.9
			Engine.time_scale = 0.35


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.01)
	t += real
	if _slowmo_until > 0.0 and t > _slowmo_until:
		Engine.time_scale = lerpf(Engine.time_scale, 1.0, 1.0 - exp(-3.0 * real))
		if Engine.time_scale > 0.97:
			Engine.time_scale = 1.0
			_slowmo_until = -1.0
	if sand_showcase:
		_showcase_camera(real)
		if t >= 22.0:
			get_tree().quit()
	else:
		_camera(real)
	if teaser and _shed_hit_t > 0.0 and t - _shed_hit_t > 3.8:
		Engine.time_scale = 1.0
		get_tree().quit()
	if teaser and t > 60.0:
		get_tree().quit()
	if climb_demo and not capture_dir.is_empty():
		for marker in [[3.8, "straight-stall"], [10.1, "angled-climb"], [15.6, "flat-acceleration"]]:
			if t >= marker[0] and not _captured.has(marker[1]):
				_captured[marker[1]] = true
				_capture_frame.call_deferred(marker[1])
	if climb_demo and t > 16.5:
		get_tree().quit()
	if OS.get_cmdline_user_args().has("trace") and fmod(t, 0.5) < real:
		print("t %.1f pos %s spd %.1f grade %.1f grip %.2f slip %.2f air %s water %s shot %d shed %s ts %.2f" % [t, car.global_position.snapped(Vector3.ONE * 0.1), Vector2(car.velocity.x, car.velocity.z).length(), car.climb_angle, car.traction, car.wheel_slip, car.airborne, car.in_water, _shot, props.shed_released, Engine.time_scale])


func _capture_frame(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(capture_dir.path_join(name + ".png"))


## One moving car, viewed from the dune field, the rear wheel and the chase camera.
func _showcase_camera(delta: float) -> void:
	var p := car.global_position
	var forward := Vector3(-sin(car.yaw), 0, -cos(car.yaw))
	var right := Vector3(cos(car.yaw), 0, -sin(car.yaw))
	var pos: Vector3
	var look: Vector3
	var shot: int
	if t < 6.0:
		shot = 10
		var u := smoothstep(0.0, 6.0, t)
		pos = p - forward * lerpf(33.0, 16.0, u) + right * lerpf(25.0, 13.0, u) + Vector3.UP * lerpf(10.2, 4.2, u)
		look = p + forward * 9.0 + Vector3.UP * 1.2
		cam.fov = 46.0
	elif t < 10.2:
		shot = 11
		var u := smoothstep(6.0, 10.2, t)
		pos = p + forward * lerpf(3.0, -4.0, u) + right * lerpf(6.3, 5.4, u) + Vector3.UP * lerpf(1.5, 1.16, u)
		look = p + forward * lerpf(0.15, -0.3, u) + Vector3.UP * 0.56
		cam.fov = 45.0
	elif t < 13.8:
		shot = 14
		var u := smoothstep(10.2, 13.8, t)
		pos = p - forward * lerpf(3.8, 4.9, u) + right * lerpf(2.5, 2.0, u) + Vector3.UP * 0.66
		look = p + forward * 2.8 + right * 0.28 + Vector3.UP * 0.28
		cam.fov = 56.0
	elif t < 18.0:
		shot = 12
		pos = p - forward * 8.8 + right * 2.4 + Vector3.UP * 2.7
		look = p + forward * 7.0 + Vector3.UP * 0.85
		cam.fov = 54.0
	else:
		shot = 13
		var u := smoothstep(18.0, 22.0, t)
		pos = p - forward * lerpf(10.0, 29.0, u) - right * lerpf(5.0, 19.0, u) + Vector3.UP * lerpf(3.2, 8.0, u)
		look = p + forward * 7.0 + Vector3.UP * 0.65
		cam.fov = 47.0
	if shot != _shot:
		_cam_pos = pos
		_cam_look = look
		_shot = shot
	var k := 1.0 - exp(-13.0 * delta)
	_cam_pos = _cam_pos.lerp(pos, k)
	_cam_look = _cam_look.lerp(look, k)
	cam.global_position = Vector3(_cam_pos.x, maxf(_cam_pos.y, sea.height(_cam_pos.x, _cam_pos.z) + 0.55), _cam_pos.z)
	cam.look_at(_cam_look, Vector3.UP)


func _camera(delta: float) -> void:
	var p := car.global_position
	var fwd := Vector3(-sin(car.yaw), 0, -cos(car.yaw))
	var right := Vector3(cos(car.yaw), 0, -sin(car.yaw))
	var pos: Vector3
	var look: Vector3
	var smooth := 6.0
	var shot := 0
	if not teaser:
		shot = 1
		var speed_kmh := int(round(Vector2(car.velocity.x, car.velocity.z).length() * 3.6))
		_cap.text = "%d km/h  ·  slope %d°  ·  grip %d%%" % [speed_kmh, int(round(car.climb_angle)), int(round(car.traction * 100.0))]
		if climb_demo:
			_cap.text = ("STRAIGHT CLIMB — wheels spin" if t < 4.2 else ("BACK TO FLAT SAND" if t < 7.2 else "ANGLED APPROACH — carry momentum")) + "   |   " + _cap.text
		else:
			_cap.text += "   |   arrows: drive / steer   space: handbrake"
	elif t < 6.0:
		shot = 0
	elif p.x < -20.0:
		shot = 1
	elif p.x < CRATE_X - 26.0:
		shot = 2
	elif p.x < SHED_X - 10.0:
		shot = 3
	else:
		shot = 4
	match shot:
		0:
			# the reveal: high over the dune sea looking out at the horizon,
			# then swinging round and diving toward the speeding car
			var e := clampf(t / 6.0, 0.0, 1.0)
			e = e * e * e * (e * (e * 6.0 - 15.0) + 10.0)
			var start := Vector3(START_X + 260.0, 95.0, -210.0)
			var chase := p - fwd * 11.0 + Vector3(0, 4.0, 0) + right * 3.0
			pos = start.lerp(chase, e)
			var horizon := Vector3(START_X - 400.0, 10.0, 260.0)
			look = horizon.lerp(p + fwd * 6.0, clampf(e * 1.6, 0.0, 1.0))
			smooth = 60.0
			_cap.text = "DESERT DRIVE  —  the dune sea"
		1:
			# low chase over the crests
			pos = p - fwd * (6.0 if climb_demo else 9.5) + Vector3(0, 6.0 if climb_demo else 3.0, 0) + right * (9.0 if climb_demo else 1.5)
			look = p + fwd * (5.0 if climb_demo else 10.0) + Vector3(0, 0.5, 0)
			smooth = 7.0
			if teaser:
				_cap.text = "OVER THE CRESTS  —  airtime · dust trail"
		2:
			# racing alongside across the sebkha water
			pos = p + right * 9.0 - fwd * 3.0 + Vector3(0, 1.6, 0)
			look = p + fwd * 5.0 + Vector3(0, 0.4, 0)
			smooth = 8.0
			_cap.text = "THE SEBKHA  —  flat out through the salt water"
		3:
			# planted ahead of the crates, the car charging in
			pos = Vector3(CRATE_X + 7.0, 2.0, _path_z(CRATE_X) - 10.0)
			look = p.lerp(Vector3(CRATE_X + 1.5, 0.8, _path_z(CRATE_X)), 0.55)
			smooth = 10.0
			_cap.text = "CRATES"
		_:
			# side-on at the shed for the hit, slow motion
			pos = props.shed_center + Vector3(-5.0, 3.2, -13.0)
			look = props.shed_center.lerp(p, 0.4) + Vector3(0, 1.2, 0)
			smooth = 6.0
			_cap.text = "THE SHED" if _shed_hit_t < 0.0 or t - _shed_hit_t < 3.5 else ""
	if shot != _shot:
		_shot = shot
		_cam_pos = pos
		_cam_look = look
	var k := 1.0 - exp(-smooth * delta)
	_cam_pos = _cam_pos.lerp(pos, k)
	_cam_look = _cam_look.lerp(look, k)
	var jitter := Vector3.ZERO
	if _shake > 0.001:
		jitter = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake
		_shake = maxf(0.0, _shake - delta * 1.2)
	# keep the camera above the sand
	var floor_y := sea.height(_cam_pos.x, _cam_pos.z) + 0.8
	cam.global_position = Vector3(_cam_pos.x, maxf(_cam_pos.y, floor_y), _cam_pos.z) + jitter
	cam.look_at(_cam_look, Vector3.UP)


## Golden-hour variant: the sun just above the dunes ahead of the run,
## long blue shadows, an orange haze, headlights on.
func _sunset() -> void:
	sun.rotation = Vector3(deg_to_rad(-9.0), deg_to_rad(95.0), 0.0)
	sun.light_color = Color(1.0, 0.62, 0.36)
	sun.light_energy = 0.42
	var sky := env.sky.sky_material as ProceduralSkyMaterial
	sky.sky_top_color = Color(0.36, 0.42, 0.62)
	sky.sky_horizon_color = Color(1.0, 0.6, 0.38)
	sky.ground_horizon_color = Color(0.96, 0.56, 0.36)
	sky.sun_angle_max = 40.0
	env.ambient_light_color = Color(0.55, 0.45, 0.62)
	env.ambient_light_energy = 0.45
	env.fog_light_color = Color(0.78, 0.46, 0.4)
	env.fog_sun_scatter = 0.05
	env.fog_density = 0.35


func _golden_hour() -> void:
	# A low but still readable sun models the dune crests while cooler sky
	# fill keeps the shaded faces and silver-blue car distinct from the sand.
	sun.rotation = Vector3(deg_to_rad(-17.5), deg_to_rad(68.0), 0.0)
	sun.light_color = Color("FFDCB3")
	sun.light_energy = 1.10
	# Tight near cascades keep the low sun from striping sand and body panels.
	sun.directional_shadow_max_distance = 72.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.shadow_normal_bias = 2.5
	sun.shadow_bias = 0.18
	sun.shadow_blur = 1.1
	sun.light_angular_distance = 0.7
	var sky := env.sky.sky_material as ProceduralSkyMaterial
	sky.sky_top_color = Color("587FA6")
	sky.sky_horizon_color = Color("F2C399")
	sky.ground_horizon_color = sky.sky_horizon_color
	sky.ground_bottom_color = Color("875E4E")
	sky.sky_curve = 0.32
	sky.sun_angle_max = 7.0
	env.ambient_light_color = Color("B5BED5")
	env.ambient_light_energy = 0.46
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_light_color = Color("E4B796")
	env.fog_sun_scatter = 0.10
	env.fog_density = 0.72
	env.fog_depth_begin = 70.0
	env.fog_depth_end = 680.0
	env.fog_sky_affect = 0.20
