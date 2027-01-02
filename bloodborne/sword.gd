extends Node3D
## 칼 하나. 원점은 쥔 손이다. 칼끝은 -Z로 뻗고, 날은 위아래(Y)로 선다. 베는 날은 -Y.
## 버릇에 따라 변한다: 가시가 돋고(서두름), 길고 두꺼워지고(기다림), 끝이 낫처럼 휜다(속임).

const GUARD_Z := 0.1           # 손에서 코등이까지
const SPIKE_COUNT := 6
const STEEL := Color(0.74, 0.77, 0.82)
const BLOODED := Color(0.3, 0.012, 0.012)

var steel: StandardMaterial3D
var tip_len := 1.3             # 손에서 칼끝까지
var _blade: MeshInstance3D
var _spikes: Array[MeshInstance3D] = []
var _hook: MeshInstance3D
var _wet := 0.0


func build() -> void:
	steel = StandardMaterial3D.new()
	steel.albedo_color = STEEL
	steel.metallic = 0.75
	steel.roughness = 0.26
	steel.emission_enabled = true
	steel.emission = Color(0.05, 0.055, 0.065)   # 어둠 속에서도 칼은 사라지지 않는다
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.2, 0.2, 0.22)
	dark.metallic = 0.7
	dark.roughness = 0.45
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color(0.07, 0.05, 0.04)
	leather.roughness = 0.85

	# 날: 마름모 단면, 끝으로 갈수록 좁아진다. 길이 1로 만들고 늘려 쓴다.
	_blade = MeshInstance3D.new()
	_blade.mesh = strip(
		PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0, -0.07), Vector3(0, 0, -0.72), Vector3(0, 0, -0.93), Vector3(0, 0, -1.0)]),
		PackedFloat32Array([0.058, 0.074, 0.064, 0.042, 0.0]), 0.024)
	_blade.material_override = steel
	_blade.position.z = -GUARD_Z
	add_child(_blade)

	# 코등이: 가운데 뭉치와, 날 쪽으로 살짝 휜 두 팔.
	var block := BoxMesh.new()
	block.size = Vector3(0.05, 0.07, 0.035)
	_part(block, dark, Vector3(0, 0, -GUARD_Z + 0.012))
	var quillon := CylinderMesh.new()
	quillon.top_radius = 0.009
	quillon.bottom_radius = 0.019
	quillon.height = 0.15
	quillon.radial_segments = 6
	_part(quillon, dark, Vector3(0, 0.095, -GUARD_Z - 0.004), Vector3(-14, 0, 0))
	_part(quillon, dark, Vector3(0, -0.095, -GUARD_Z - 0.004), Vector3(194, 0, 0))

	# 자루: 두 손으로 쥘 만큼 길다. 가죽을 감았다.
	var grip := CylinderMesh.new()
	grip.top_radius = 0.016
	grip.bottom_radius = 0.019
	grip.height = 0.3
	grip.radial_segments = 8
	_part(grip, leather, Vector3(0, 0, 0.065), Vector3(-90, 0, 0))
	var band := CylinderMesh.new()
	band.top_radius = 0.022
	band.bottom_radius = 0.022
	band.height = 0.012
	band.radial_segments = 8
	for z in [-0.045, 0.065, 0.175]:
		_part(band, dark, Vector3(0, 0, z), Vector3(-90, 0, 0))
	var pommel := SphereMesh.new()
	pommel.radius = 0.033
	pommel.height = 0.066
	pommel.radial_segments = 8
	pommel.rings = 4
	_part(pommel, dark, Vector3(0, 0, 0.235)).scale = Vector3(0.8, 1.0, 1.1)

	# 가시: 베는 날을 따라 돋는다. 칼끝 쪽으로 누워 있다.
	var thorn := CylinderMesh.new()
	thorn.top_radius = 0.0
	thorn.bottom_radius = 0.021
	thorn.height = 0.13
	thorn.radial_segments = 4
	for i in SPIKE_COUNT:
		var sp := _part(thorn, steel, Vector3.ZERO, Vector3(-142, 0, 0))
		_spikes.append(sp)

	# 갈고리: 칼끝이 베는 쪽으로 낫처럼 휜다.
	var pts := PackedVector3Array()
	var widths := PackedFloat32Array()
	var radius := 0.2
	for i in 8:
		var a := deg_to_rad(18.0 * i)
		pts.append(Vector3(0.0, -radius * (1.0 - cos(a)), -radius * sin(a)))
		widths.append(0.05 * (1.0 - float(i) / 7.0))
	_hook = MeshInstance3D.new()
	_hook.mesh = strip(pts, widths, 0.02)
	_hook.material_override = steel
	add_child(_hook)
	set_form(1.3, 1.0, 0.0, 0.0)


func _part(mesh: Mesh, mat: Material, pos: Vector3, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation_degrees = rot_deg
	add_child(m)
	return m


## 손에서 칼끝까지의 길이, 두께, 가시, 갈고리.
func set_form(length: float, thick: float, spike: float, hook: float) -> void:
	tip_len = length
	var blade_len := length - GUARD_Z
	_blade.scale = Vector3(thick, thick, blade_len)
	for i in SPIKE_COUNT:
		var f := (float(i) + 1.2) / float(SPIKE_COUNT + 1)
		var sp := _spikes[i]
		sp.position = Vector3(0.0, -0.028 * thick - 0.04 * spike, -GUARD_Z - blade_len * f)
		sp.scale = Vector3(1.0, maxf(spike, 0.001), 1.0)
		sp.visible = spike > 0.02
	_hook.position = Vector3(0.0, 0.0, -length + 0.07)
	_hook.scale = Vector3.ONE * maxf(hook, 0.001)
	_hook.visible = hook > 0.02


## 벤 칼에는 피가 남는다. 밤이 끝날 때까지.
func bloody(amount: float) -> void:
	_wet = clampf(_wet + amount, 0.0, 1.0)
	steel.albedo_color = STEEL.lerp(BLOODED, 0.8 * _wet)
	steel.metallic = lerpf(0.75, 0.35, _wet)
	steel.roughness = lerpf(0.26, 0.16, _wet)


func clean() -> void:
	_wet = 0.0
	bloody(0.0)


## 가운데 선을 따라 마름모 단면을 이어 붙인다. 선은 YZ 평면 위에 있다. 면마다 각이 선다.
static func strip(points: PackedVector3Array, widths: PackedFloat32Array, thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	var n := points.size()
	for i in n:
		var a: Vector3 = points[maxi(i - 1, 0)]
		var b: Vector3 = points[mini(i + 1, n - 1)]
		var t := (b - a).normalized()
		var side := Vector3(0.0, -t.z, t.y)   # 평면 안에서 선에 수직
		var w: float = widths[i] * 0.5
		var th: float = thick * 0.5 * clampf(widths[i] / widths[0], 0.0, 1.0)
		var p: Vector3 = points[i]
		rings.append([p + side * w, p + Vector3.RIGHT * th, p - side * w, p - Vector3.RIGHT * th])
	for i in n - 1:
		var mid: Vector3 = (points[i] + points[i + 1]) * 0.5
		for k in 4:
			var a: Vector3 = rings[i][k]
			var b: Vector3 = rings[i][(k + 1) % 4]
			var c: Vector3 = rings[i + 1][(k + 1) % 4]
			var d: Vector3 = rings[i + 1][k]
			var out: Vector3 = (a + b + c + d) * 0.25 - mid
			_tri(st, a, b, c, out)
			_tri(st, a, c, d, out)
	return st.commit()


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
	var nrm := (c - a).cross(b - a)
	if nrm.length_squared() < 1e-14:
		return
	nrm = nrm.normalized()
	if nrm.dot(out) < 0.0:
		var tmp := b
		b = c
		c = tmp
		nrm = -nrm
	for v in [a, b, c]:
		st.set_normal(nrm)
		st.add_vertex(v)
