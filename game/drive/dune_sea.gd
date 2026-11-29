class_name DuneSea
extends Node3D
## A vast dune sea for the run: ~1.2 km of procedural sand.
##   * broad transverse swells with a rounded crest and an asymmetric lee
##   * low, curved banks on the flanks and a short steeper driving challenge
##   * the sebkha: a flat salt basin to the east where the dunes die out
## Visual mesh + HeightMapShape3D collision (layer 1) from the same heights.

const SIZE := 1280.0          # metres
const RES := 320              # grid cells (4 m)
const SEBKHA_X := -40.0       # dunes fade out into the salt flat from here
const SEBKHA_Y := -0.25
const TRANSFER_STEP := 4     # one diffuse light-transfer probe per 16 m

var _ridge := FastNoiseLite.new()
var _big := FastNoiseLite.new()
var _warp := FastNoiseLite.new()


func _init() -> void:
	_ridge.seed = 7
	_ridge.frequency = 0.004
	_big.seed = 19
	_big.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_big.frequency = 0.0035
	_big.fractal_octaves = 3
	_warp.seed = 3
	_warp.frequency = 0.01


## Ground height at a world point (also used for placement).
func height(x: float, z: float) -> float:
	var along := 0.96 * x + 0.28 * z
	var across := 0.96 * z - 0.28 * x
	var bend := 18.0 * sin(across / 73.0) + 11.0 * sin(across / 128.0 + along / 180.0)
	var side := smoothstep(20.0, 125.0, absf(z - _corridor_z(x)))
	var spacing_warp := 9.0 * sin(along / 84.0)
	var swell := _swell((along + bend + spacing_warp) / 86.0, 0.64)
	var bank := _swell((across + 32.0 * sin(along / 110.0) + bend * 0.35) / 150.0, 0.67)
	var sand_supply := 0.80 + 0.26 * _big.get_noise_2d(x * 0.48, z * 0.55)
	var h := (swell * lerpf(3.6, 7.4, side) + bank * 11.5 * side) * sand_supply
	# The player can still choose a direct or diagonal ascent at the test face.
	var face_dist := Vector2((x + 136.0) / 24.0, (z + 25.0) / 19.0).length()
	if face_dist < 2.65:
		h = lerpf(h, _climb_face(x, z), 1.0 - smoothstep(1.0, 2.65, face_dist))
	var basin := smoothstep(SEBKHA_X, SEBKHA_X + 60.0, x) * (1.0 - smoothstep(80.0, 160.0, absf(z)))
	return lerpf(h, SEBKHA_Y, basin)


static func _swell(phase: float, crest: float) -> float:
	var u := fposmod(phase, 1.0)
	var t := u / crest if u < crest else (1.0 - u) / (1.0 - crest)
	return 0.5 - 0.5 * cos(PI * t)


func _climb_face(x: float, z: float) -> float:
	var ph := x / 48.0 + _warp.get_noise_2d(x, z) * 0.6 + _ridge.get_noise_2d(x, z) * 0.8
	var f := ph - floorf(ph)
	var prof := 0.0
	if f < 0.72:
		var u := f / 0.72
		prof = u * u * (3.0 - 2.0 * u)          # long windward slope
	else:
		var u := (f - 0.72) / 0.28
		prof = 1.0 - u * u * (3.0 - 2.0 * u)    # steep lee face
	var ridge_h := 6.5 + 2.5 * _ridge.get_noise_2d(x * 0.5, z * 0.5)
	return prof * ridge_h


## The driving corridor wanders a little so the shots aren't a straight line.
func _corridor_z(x: float) -> float:
	return sin(x * 0.006) * 18.0


func _ready() -> void:
	var n := RES + 1
	var step := SIZE / RES
	var half := SIZE * 0.5
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for j in n:
		for i in n:
			hs[j * n + i] = height(-half + i * step, -half + j * step)
	# visual mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	verts.resize(n * n)
	normals.resize(n * n)
	for j in n:
		for i in n:
			verts[j * n + i] = Vector3(-half + i * step, hs[j * n + i], -half + j * step)
	for j in n:
		for i in n:
			var c := verts[j * n + i]
			var l := verts[j * n + maxi(i - 1, 0)]
			var r := verts[j * n + mini(i + 1, n - 1)]
			var d := verts[maxi(j - 1, 0) * n + i]
			var u := verts[mini(j + 1, n - 1) * n + i]
			var nrm := (u - d).cross(r - l).normalized()
			if nrm.y < 0.0:
				nrm = -nrm
			normals[j * n + i] = nrm
			st.set_normal(nrm)
			st.set_uv(Vector2(c.x, c.z) / 8.0)
			st.add_vertex(c)
	for j in RES:
		for i in RES:
			var a := j * n + i
			var b := a + 1
			var c2 := a + n
			var d2 := c2 + 1
			# clockwise seen from above = front face in Godot
			st.add_index(a)
			st.add_index(b)
			st.add_index(c2)
			st.add_index(b)
			st.add_index(d2)
			st.add_index(c2)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.name = "DuneMesh"
	add_child(mi)
	var court := Courtyard.new()
	var m := (court._sand_mat(Courtyard.SAND) as ShaderMaterial).duplicate() as ShaderMaterial
	court.free()
	m.set_shader_parameter("terrain_span", SIZE)
	m.set_shader_parameter("terrain_transfer", _diffuse_transfer(verts, normals, n))
	mi.material_override = m
	# collision
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = n
	hm.map_depth = n
	hm.map_data = hs
	shape.shape = hm
	shape.scale = Vector3(step, 1.0, step)
	body.add_child(shape)
	add_child(body)


## Approximate one diffuse bounce from neighbouring sand. Store the donors'
## weighted normals so that their contribution follows the current sun.
func _diffuse_transfer(verts: PackedVector3Array, normals: PackedVector3Array, n: int) -> ImageTexture:
	var probe_count := RES / TRANSFER_STEP + 1
	var field := Image.create(probe_count, probe_count, false, Image.FORMAT_RGBAH)
	var directions := [Vector2i.RIGHT, Vector2i(1, 1), Vector2i.DOWN, Vector2i(-1, 1),
		Vector2i.LEFT, Vector2i(-1, -1), Vector2i.UP, Vector2i(1, -1)]
	for j in probe_count:
		for i in probe_count:
			var grid := Vector2i(i, j) * TRANSFER_STEP
			var receiver := grid.y * n + grid.x
			var transfer := Vector3.ZERO
			for direction: Vector2i in directions:
				var horizon := -INF
				for ring in [2, 5, 11, 20]:
					var sample_point := grid + direction * int(ring)
					if not Rect2i(0, 0, n, n).has_point(sample_point):
						break
					var donor := sample_point.y * n + sample_point.x
					var ray := (verts[donor] - verts[receiver]).normalized()
					if ray.y <= horizon:
						continue
					horizon = ray.y
					var receive := maxf(normals[receiver].dot(ray), 0.0)
					var emit := maxf(-normals[donor].dot(ray), 0.0)
					# Solid angle of an azimuth wedge in a logarithmic annulus.
					var weight := 0.21 * (1.0 - ray.y * ray.y) / maxf(normals[donor].y, 0.45)
					transfer += normals[donor] * (receive * emit * weight)
			field.set_pixel(i, j, Color(transfer.x, transfer.y, transfer.z))
	return ImageTexture.create_from_image(field)
