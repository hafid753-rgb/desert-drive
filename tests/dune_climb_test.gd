extends Node
## Exercises the real car and dune scene, including both scripted approaches.

var failures := 0
var world: Node3D


func _ready() -> void:
	world = preload("res://game/drive/dune_run.tscn").instantiate()
	add_child(world)
	check("CC0 sedan and its four animated wheels load in gameplay",
		world.car.imported_wheels.size() == 4 and not world.car.body.visible)
	await _frames(60)
	check("car starts on the terrain without a suspension launch",
		world.car.global_position.y < 2.0 and not world.car.airborne)
	check("dust lobes emit into the shared volume",
		world.car._plume._lobes.size() > 0
		and world.car._plume._material.get_shader_parameter("bubble_count") > 0)
	var newest_lobe: Dictionary = world.car._plume._lobes[0]
	var emitter: int = newest_lobe["source_wheel"]
	var tyre: Vector3 = world.car.wheels[emitter + 2].global_position
	check("new dust originates at a rear tyre", emitter in [0, 1]
		and (newest_lobe["position"] as Vector3).distance_to(tyre) < 3.0)
	await _frames(180)
	var direct_speed := Vector2(world.car.velocity.x, world.car.velocity.z).length()
	check("straight climb loses speed and spins its wheels",
		direct_speed < 2.0 and world.car.climb_angle > 15.0 and world.car.wheel_slip > 0.65)
	var car: DesertCar = world.car
	var ground_at_chassis := car._ground_at(car.global_position)
	check("spring-supported chassis clears the dune",
		car.global_position.y - ground_at_chassis > 0.22
		and car.wheel_compression[2] > 0.0 and not car.airborne)
	check("heavy wheel slip throws sand streaks from both rear tyres",
		car.sand_spray_intensity > 0.65 and car._sand_streaks.size() == 2
		and car._sand_streaks[0].emitting and car._sand_streaks[1].emitting)
	var dust_wheels := {}
	for lobe in car._plume._lobes:
		dust_wheels[lobe["source_wheel"]] = true
	check("both rear tyres feed the smaller merged cloud", dust_wheels.has(0) and dust_wheels.has(1)
		and car._roost.size() == 2 and car._roost[0].emitting and car._roost[1].emitting)
	var wheel_puffs_at_tyres := true
	for j in 2:
		var puff: Vector3 = car._roost[j].global_position
		var wheel: Vector3 = car.wheels[j + 2].global_position
		wheel_puffs_at_tyres = wheel_puffs_at_tyres and Vector2(puff.x - wheel.x, puff.z - wheel.z).length() < 0.1
	check("wheel-spin puffs are placed at both rear contacts", wheel_puffs_at_tyres)
	await _frames(570)
	check("angled retry reaches the dune crest", world.car.global_position.x > -129.0
		and world.car.global_position.y > 5.0)
	await _frames(120)
	check("flat ground lets the car accelerate again",
		Vector2(world.car.velocity.x, world.car.velocity.z).length() > 15.0)
	print("DUNE CLIMB RESULT: %d failures" % failures)
	get_tree().quit(1 if failures else 0)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func check(label: String, passed: bool) -> void:
	print(("PASS " if passed else "FAIL ") + label)
	if not passed:
		failures += 1
