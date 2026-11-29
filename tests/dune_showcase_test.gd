extends Node
## Checks the fast descent where world-vertical damping used to lift the
## chassis above the hubs. Run with the actual showcase steering and terrain.

func _ready() -> void:
	var world := preload("res://game/drive/dune_run.tscn").instantiate()
	add_child(world)
	if not world.sand_showcase:
		push_error("Run the descent regression with -- sand-showcase")
		get_tree().quit(1)
		return
	var car: DesertCar = world.car
	var samples := 0
	var max_clearance := 0.0
	var max_hub_gap := 0.0
	while world.t < 21.0:
		await get_tree().physics_frame
		if world.t < 18.0 or car.airborne or car.climb_angle > -12.0 or car.velocity.length() < 10.0:
			continue
		samples += 1
		max_clearance = maxf(max_clearance, car.global_position.y - car._ground_at(car.global_position))
		for wheel in car.imported_wheels:
			var at := wheel.global_position
			max_hub_gap = maxf(max_hub_gap, absf(at.y - car._ground_at(at) - car._tyre_radius))
	print("Downhill samples %d, peak chassis clearance %.3f m, peak tyre gap %.3f m"
		% [samples, max_clearance, max_hub_gap])
	var passed := samples > 24 and car.imported_wheels.size() == 4 and max_clearance < 0.40 and max_hub_gap < 0.075
	print("PASS downhill wheel contact" if passed else "FAIL downhill wheel contact")
	get_tree().quit(0 if passed else 1)
