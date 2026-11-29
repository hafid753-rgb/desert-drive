class_name MetaballDust
extends Node3D
## A small tyre-sourced dust volume for the car. Lobes remain separate in
## motion, while their density fields add into larger connected forms.

const MAX_BUBBLES := 12
const SHADER := preload("res://game/drive/metaball_dust.gdshader")

var _mesh: MeshInstance3D
var _material: ShaderMaterial
var _lobes: Array[Dictionary] = []
var _emit_accum := 0.0
var _next_wheel := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 190
	_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(8.0, 7.0, 26.0)
	_mesh.mesh = box
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_mesh.material_override = _material
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	_mesh.visible = false


func advance(rear_left: Vector3, rear_right: Vector3, heading: float, speed: float,
		slip: float, active: bool, light: DirectionalLight3D, delta: float) -> void:
	var forward := Vector3(-sin(heading), 0.0, -cos(heading))
	var right := Vector3(cos(heading), 0.0, -sin(heading))
	var rear_centre := (rear_left + rear_right) * 0.5
	# The proxy follows the two tyre contacts; older lobes stay in world space.
	global_position = rear_centre - forward * 9.0 - Vector3.UP * 0.1
	global_rotation = Vector3(0.0, heading, 0.0)
	if active:
		_emit_accum += delta * (5.0 + slip * 2.0)
		while _emit_accum >= 1.0:
			_emit_accum -= 1.0
			var source_wheel := _next_wheel
			_next_wheel = 1 - _next_wheel
			var contact := rear_left if source_wheel == 0 else rear_right
			_lobes.push_front({
				"source_wheel": source_wheel,
				"position": contact - forward * _rng.randf_range(0.1, 0.35) + right * _rng.randf_range(-0.15, 0.15) + Vector3.UP * _rng.randf_range(0.12, 0.3),
				"velocity": -forward * _rng.randf_range(0.5, 1.2) + right * _rng.randf_range(-0.35, 0.35) + Vector3.UP * _rng.randf_range(0.2, 0.45),
				"age": 0.0,
				"life": _rng.randf_range(0.8, 1.15),
				"radius": _rng.randf_range(1.15, 1.6),
			})
			if _lobes.size() > MAX_BUBBLES:
				_lobes.pop_back()
	else:
		_emit_accum = 0.0
	for i in range(_lobes.size() - 1, -1, -1):
		var b := _lobes[i]
		b.age += delta
		b.position += b.velocity * delta
		if b.age >= b.life:
			_lobes.remove_at(i)
	var data: Array[Vector4] = []
	for b in _lobes:
		var age: float = b.age / b.life
		var radius: float = b.radius * lerpf(0.68, 1.4, age) * (1.0 - smoothstep(0.7, 1.0, age))
		var p: Vector3 = b.position
		data.append(Vector4(p.x, p.y, p.z, radius))
	while data.size() < MAX_BUBBLES:
		data.append(Vector4.ZERO)
	_material.set_shader_parameter("bubbles", data)
	_material.set_shader_parameter("bubble_count", _lobes.size())
	if light:
		_material.set_shader_parameter("toward_sun", light.global_basis.z.normalized())
	_mesh.visible = not _lobes.is_empty()
