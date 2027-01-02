extends Node3D
## 결투자의 몸. 받아 온 인물 모델(models/, Quaternius, CC0)의 뼈를 매 프레임 직접 놓는다.
## 녹화된 동작을 틀지 않는다: 골반과 등, 어깨에서 손까지, 골반에서 발까지를 규칙의 박자에 맞춰 푼다.
## 발은 바닥을 딛는다. 몸이 멀어지면 한 발씩 옮긴다. 미끄러지지 않는다.
## 칼의 자세는 다섯 숫자다: 베는 면의 기울기, 팔의 각, 손목의 각, 팔을 뻗은 길이, 두 손으로 쥐었는가.

signal stepped    # 발이 바닥을 디뎠다
signal fell       # 쓰러진 몸이 바닥에 닿았다

const Sword = preload("res://sword.gd")

## 인물. 생김새만 다르고 뼈대는 같다. 들고 온 무기는 쓰지 않는다: 칼은 이 게임의 것이다.
const LOOKS := {
	"rogue": {"scene": "res://models/Rogue.fbx", "tex": "res://models/Rogue_Texture.png", "hide": ["Rogue_Dagger"], "shade": 0.78, "colour": 0.4},
	"cleric": {"scene": "res://models/Cleric.fbx", "tex": "res://models/Cleric_Texture.png", "hide": ["Cleric_Staff"], "shade": 0.55, "colour": 0.3},
	"warrior": {"scene": "res://models/Warrior.fbx", "tex": "res://models/Warrior_Texture.png", "hide": ["Warrior_Sword"], "shade": 0.6, "colour": 0.4},
	"ranger": {"scene": "res://models/Ranger.fbx", "tex": "res://models/Ranger_Texture.png", "hide": ["Ranger_Bow", "Ranger_Arrow", "Arrow", "Bow", "Quiver"], "shade": 0.6, "colour": 0.4},
}
const HEIGHT := 1.8                        # 머리끝까지
const LEGS := 1.36                         # 받아 온 비율에서 얼마나 늘이고 줄이는가
const TRUNK := 1.12
const HEAD := 0.66
const ARMS := 1.14
const HANDS := 0.78                        # 뭉툭한 주먹과 굵은 팔다리를 줄인다
const ARM_GIRTH := 0.86
const LEG_GIRTH := 0.9
const SOLE := 0.1                          # 이 아래(발)는 늘이지 않는다
const SOFT_EDGE := 0.45                    # 면과 면 사이가 이보다 완만하면 둥글린다 (cos)
const FOOT_HOME := [Vector3(0.14, 0.0, -0.2), Vector3(-0.16, 0.0, 0.24)]  # 칼 든 쪽 발이 앞
const FOOT_TOE := [-0.12, 0.65]            # 뒷발은 바깥으로 돌아가 있다
const LEG_SLACK := 0.014                   # 다리는 다 펴지지 않는다
const REACT_K := 150.0
const REACT_C := 14.0
const SIDES := [".R", ".L"]                # 0이 오른쪽
const PELVIS := "Body"
const SPINE := ["Body", "Hips", "Abdomen", "Torso"]
const SPINE_SHARE := [0.3, 0.3, 0.6, 1.0]
const CHEST := "Torso"
const ORDER := [
	"Body", "Hips", "Abdomen", "Torso", "Neck", "Head",
	"Shoulder.R", "UpperArm.R", "LowerArm.R", "Fist.R", "Thumb1.R",
	"Shoulder.L", "UpperArm.L", "LowerArm.L", "Fist.L", "Thumb1.L",
	"UpperLeg.R", "LowerLeg.R", "Foot.R", "UpperLeg.L", "LowerLeg.L", "Foot.L",
]

# 밖(fighter)에서 매 프레임 정해 준다.
var lean := 0.0          # 앞뒤로 기울기 (+ 뒤로)
var twist := 0.0         # 몸통 돌리기
var roll := 0.0          # 옆으로 기울기
var dip := 0.0           # 무릎을 굽혀 낮춘다
var head_tilt := 0.0
var breath := 0.0        # -1..1
var pose := [-12.0, -38.0, 62.0, 0.4, 1.0]
var fall := 0.0          # 쓰러짐 0..1
var sword: Node3D

var pivot: Node3D
var _skel: Skeleton3D
var _skin: ShaderMaterial
var _idx := {}           # 뼈 이름 → 번호
var _up := {}            # 뼈 이름 → 부모 이름
var _rest := {}          # 뼈 이름 → 서 있는 기본자세 (결투자 기준)
var _g := {}             # 뼈 이름 → 지금 놓을 자리 (결투자 기준)
var _arm_len := [0.27, 0.27]   # 위팔, 아래팔
var _leg_len := [0.4, 0.43]    # 허벅지, 정강이
var _stand := 0.85             # 서 있을 때의 골반 높이. 무릎이 살짝 굽는다.
var _ankle := Vector3(0.0, 0.08, 0.045)   # 발바닥 가운데에서 발목까지
var _swing_c := Vector3(0.05, 0.41, -0.12)   # 칼이 그리는 원의 중심 (골반 기준)
var _left_rest := Vector3(-0.3, 0.02, -0.08)
var _grip := Vector3(-0.03, 0.088, 0.0)   # 손목에서 쥔 자리까지 (손의 틀: 손등, 손끝, 엄지)
var _deep := 1.0               # 낮추는 깊이를 다리 길이에 맞춘다

# 발. 세계 좌표에 박혀 있다.
var _foot := [Vector3.ZERO, Vector3.ZERO]
var _foot_from := [Vector3.ZERO, Vector3.ZERO]
var _foot_t := [-1.0, -1.0]
var _foot_dur := [0.2, 0.2]
var _foot_lift := [0.08, 0.08]
var _foot_yaw := [0.0, 0.0]
var _foot_yaw_from := [0.0, 0.0]
var _pelvis := 0.85
var _sway := Vector2.ZERO
# 맞았을 때의 반동: 젖혀짐, 돌아감, 기울어짐, 주저앉음. 용수철처럼 돌아온다.
var _rx := Vector4.ZERO
var _rv := Vector4.ZERO
var _shudder_flip := 1.0
var _fall_seen := 0.0
static var _shader: Shader
static var _reshaped := {}     # 생김새 → 다시 잰 살
var _w_hip := 0.0
var _w_neck := 0.0
var _w_neck_z := 0.0
var _w_shoulder := 0.0
var _w_arm := Vector3.ZERO
var _w_wrist := Vector3.ZERO
var _w_leg_z := 0.0


func build(look: String) -> void:
	var spec: Dictionary = LOOKS[look] if LOOKS.has(look) else LOOKS["warrior"]
	pivot = Node3D.new()
	add_child(pivot)

	# 모델은 +Z를 본다. 결투자는 -Z를 본다. 키는 모두 같게 맞춘다.
	var model: Node3D = load(spec["scene"]).instantiate()
	model.rotation.y = PI
	pivot.add_child(model)
	_skel = model.find_children("*", "Skeleton3D", true, false)[0]
	for player in model.find_children("*", "AnimationPlayer", true, false):
		player.free()
	var top := _skel.find_bone("Head_end")
	var tall: float = (_to_pivot(_skel) * _skel.get_bone_global_rest(top)).origin.y
	model.scale = Vector3.ONE * (HEIGHT / tall)
	# 받아 온 인물은 머리가 크고 다리가 짧다. 어른의 비율로 다시 잰 뒤 키를 맞춘다.
	_reshape(model, look)
	tall = (_to_pivot(_skel) * _skel.get_bone_global_rest(top)).origin.y
	model.scale *= HEIGHT / tall

	# 빛깔은 받아 온 그림 그대로, 밤에 맞게 조금 가라앉힌다.
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D paint : source_color, filter_linear_mipmap;
uniform float colour = 0.4;
uniform float shade = 0.6;
uniform vec3 aura = vec3(0.0);
uniform vec3 flash = vec3(0.0);
void fragment() {
	vec3 c = texture(paint, UV).rgb;
	float grey = dot(c, vec3(0.299, 0.587, 0.114));
	// 밝은 데는 남기고 나머지는 어둠에 묻는다. 비에 젖어 빛을 조금 받아 낸다.
	ALBEDO = pow(mix(vec3(grey), c, colour), vec3(1.5)) * shade;
	ROUGHNESS = 0.58;
	SPECULAR = 0.35;
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	EMISSION = flash + aura * (0.02 + 0.3 * rim);
}
"""
	_skin = ShaderMaterial.new()
	_skin.shader = _shader
	_skin.set_shader_parameter("paint", load(spec["tex"]))
	_skin.set_shader_parameter("shade", spec["shade"])
	_skin.set_shader_parameter("colour", spec["colour"])
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		var hidden: bool = false
		for word in spec["hide"]:
			if String(mesh.name).contains(word):
				hidden = true
		mesh.visible = not hidden
		mesh.material_override = _skin

	var to_me := _to_pivot(_skel)
	for b in _skel.get_bone_count():
		var bone := _skel.get_bone_name(b)
		_idx[bone] = b
		_rest[bone] = to_me * _skel.get_bone_global_rest(b)
		var parent := _skel.get_bone_parent(b)
		_up[bone] = _skel.get_bone_name(parent) if parent >= 0 else ""
	_arm_len = [_span("UpperArm.R", "LowerArm.R"), _span("LowerArm.R", "Fist.R")]
	_leg_len = [_span("UpperLeg.R", "LowerLeg.R"), _span("LowerLeg.R", "LowerLeg.R_end")]
	var pelvis_y: float = _rest[PELVIS].origin.y
	var shoulder: Vector3 = _rest["UpperArm.R"].origin
	_stand = pelvis_y - 0.045
	_pelvis = _stand
	_ankle = Vector3(0.0, _rest["LowerLeg.R_end"].origin.y, 0.045)
	_swing_c = Vector3(0.05, shoulder.y - pelvis_y - 0.1, -0.12)
	_left_rest = Vector3(-absf(shoulder.x) - 0.1, 0.02, -0.08)
	_deep = (_leg_len[0] + _leg_len[1]) / 0.92
	# 쥐는 자리: 모델이 무기를 들던 바로 그 자리.
	var hand_frame := _hand_frame(".R")
	var held: Vector3 = _rest["Weapon.R"].origin - _rest["Fist.R"].origin
	_grip = hand_frame.inverse() * held
	# 주먹을 쥔다.
	for side in SIDES:
		for joint in [["Fist1", 0.9], ["Fist2", 1.0]]:
			_curl(joint[0] + side, joint[1])

	sword = Sword.new()
	pivot.add_child(sword)
	sword.build()


## 서 있는 기본자세를 다시 잰다: 다리는 길게, 몸통은 조금 길게, 머리는 작게, 팔은 조금 길게.
## 뼈와 살을 같은 자로 옮긴다. 한 번 잰 것은 같은 생김새끼리 나눠 쓴다.
func _reshape(model: Node3D, look: String) -> void:
	var to_me := _to_pivot(_skel)
	var back := to_me.affine_inverse()
	var count := _skel.get_bone_count()
	var was: Array[Transform3D] = []
	var now: Array[Transform3D] = []
	_w_hip = (to_me * _skel.get_bone_global_rest(_skel.find_bone("UpperLeg.R"))).origin.y
	var neck: Vector3 = (to_me * _skel.get_bone_global_rest(_skel.find_bone("Neck"))).origin
	_w_neck = neck.y
	_w_neck_z = neck.z
	var arm: Vector3 = (to_me * _skel.get_bone_global_rest(_skel.find_bone("UpperArm.R"))).origin
	_w_shoulder = absf(arm.x)
	_w_arm = arm
	_w_wrist = (to_me * _skel.get_bone_global_rest(_skel.find_bone("Fist.R"))).origin
	_w_wrist.x = absf(_w_wrist.x)
	_w_leg_z = (to_me * _skel.get_bone_global_rest(_skel.find_bone("UpperLeg.R"))).origin.z
	for b in count:
		var g := _skel.get_bone_global_rest(b)
		was.append(g)
		now.append(Transform3D(g.basis, back * _warp(to_me * g.origin)))
	for b in count:
		var parent := _skel.get_bone_parent(b)
		_skel.set_bone_rest(b, now[parent].affine_inverse() * now[b] if parent >= 0 else now[b])
	_skel.reset_bone_poses()

	if not _reshaped.has(look):
		var made := {}
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var from: Transform3D      # 살의 자리 → 뼈대 (옛 기본자세)
			var to: Transform3D        # 살의 자리 → 뼈대 (새 기본자세)
			var skin: Skin = null
			if mesh.skin != null:
				var first := _bind_bone(mesh.skin, 0)
				from = was[first] * mesh.skin.get_bind_pose(0)
				to = from
				skin = mesh.skin.duplicate()
				for i in skin.get_bind_count():
					var bone := _bind_bone(skin, i)
					skin.set_bind_pose(i, now[bone].affine_inverse() * was[bone] * skin.get_bind_pose(i))
			elif mesh.get_parent() is BoneAttachment3D:
				var bone := _skel.find_bone((mesh.get_parent() as BoneAttachment3D).bone_name)
				from = was[bone] * mesh.transform
				to = now[bone] * mesh.transform
			else:
				continue
			var out := ArrayMesh.new()
			for surface in mesh.mesh.get_surface_count():
				var arrays: Array = mesh.mesh.surface_get_arrays(surface)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var put := (to_me * to).affine_inverse()
				var take := to_me * from
				for i in verts.size():
					verts[i] = put * _warp(take * verts[i])
				arrays[Mesh.ARRAY_VERTEX] = verts
				arrays[Mesh.ARRAY_NORMAL] = _soften(verts, arrays[Mesh.ARRAY_INDEX], arrays[Mesh.ARRAY_NORMAL])
				var flags: int = mesh.mesh.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
			made[String(model.get_path_to(mesh))] = [out, skin]
		_reshaped[look] = made
	for path: String in _reshaped[look]:
		var mesh: MeshInstance3D = model.get_node(path)
		mesh.mesh = _reshaped[look][path][0]
		if _reshaped[look][path][1] != null:
			mesh.skin = _reshaped[look][path][1]


func _bind_bone(skin: Skin, i: int) -> int:
	var named := String(skin.get_bind_name(i))
	return _skel.find_bone(named) if named != "" else skin.get_bind_bone(i)


## 기본자세의 한 점을 새 비율로 옮긴다 (결투자 기준). 팔은 옆으로 펴져 있다.
func _warp(p: Vector3) -> Vector3:
	var q := p
	var side := signf(p.x)
	var ax := absf(p.x)
	# 팔: 가늘게. 주먹은 손목을 중심으로 작게.
	if p.y > _w_arm.y - 0.17 and p.y < _w_neck + 0.05 and ax > _w_shoulder:
		var along := clampf((ax - _w_shoulder) / maxf(_w_wrist.x - _w_shoulder, 0.01), 0.0, 1.0)
		var core := _w_arm.lerp(_w_wrist, along)
		var slim := lerpf(1.0, ARM_GIRTH, smoothstep(_w_shoulder, _w_shoulder + 0.07, ax))
		q.y = core.y + (q.y - core.y) * slim
		q.z = core.z + (q.z - core.z) * slim
		var fist := lerpf(1.0, HANDS / ARM_GIRTH, smoothstep(_w_wrist.x - 0.03, _w_wrist.x + 0.02, ax))
		q.y = _w_wrist.y + (q.y - _w_wrist.y) * fist
		q.z = _w_wrist.z + (q.z - _w_wrist.z) * fist
		if ax > _w_wrist.x:
			ax = _w_wrist.x + (ax - _w_wrist.x) * HANDS
		# 그리고 길게.
		ax = _w_shoulder + (ax - _w_shoulder) * ARMS
		q.x = side * ax
	# 다리: 가늘게. 옷자락이 갈라지지 않게 몸 한가운데를 중심으로 좁힌다.
	if p.y < _w_hip:
		var thin := lerpf(1.0, LEG_GIRTH, smoothstep(_w_hip, _w_hip - 0.12, p.y))
		q.x *= thin
		q.z = _w_leg_z + (q.z - _w_leg_z) * thin
	# 키: 다리는 길게, 몸통은 조금 길게, 머리는 작게. 발은 그대로.
	var legs := (_w_hip * LEGS - SOLE) / (_w_hip - SOLE)
	var y := p.y
	if y < SOLE:
		q.y = y
	elif y < _w_hip:
		q.y = SOLE + (y - SOLE) * legs
	elif y < _w_neck:
		q.y = _w_hip * LEGS + (y - _w_hip) * TRUNK
	else:
		q.y = _w_hip * LEGS + (_w_neck - _w_hip) * TRUNK + (y - _w_neck) * HEAD
	# 머리는 목을 중심으로 줄어든다. 목 언저리에서 부드럽게 이어진다.
	var k := lerpf(1.0, HEAD, smoothstep(_w_neck - 0.03, _w_neck + 0.07, y))
	q.x *= k
	q.z = _w_neck_z + (q.z - _w_neck_z) * k
	return q


## 각진 면을 둥글린다. 한 자리에 모인 면들 가운데 서로 완만하게 만나는 것끼리만 섞는다. 날 선 모서리는 남는다.
func _soften(verts: PackedVector3Array, index: PackedInt32Array, given: PackedVector3Array) -> PackedVector3Array:
	var count := verts.size()
	var flat := PackedVector3Array()
	flat.resize(count)
	var corners := index.size() if not index.is_empty() else count
	for i in range(0, corners, 3):
		var a := index[i] if not index.is_empty() else i
		var b := index[i + 1] if not index.is_empty() else i + 1
		var c := index[i + 2] if not index.is_empty() else i + 2
		var n := (verts[b] - verts[a]).cross(verts[c] - verts[a])
		# 어느 쪽이 겉인지는 원래 것을 따른다.
		if not given.is_empty() and n.dot(given[a] + given[b] + given[c]) < 0.0:
			n = -n
		flat[a] += n
		flat[b] += n
		flat[c] += n
	var spots := {}
	for v in count:
		var key := Vector3i((verts[v] * 20000.0).round())
		if spots.has(key):
			spots[key].append(v)
		else:
			spots[key] = [v]
	var out := PackedVector3Array()
	out.resize(count)
	for key in spots:
		var here: Array = spots[key]
		for v: int in here:
			var mine := flat[v].normalized()
			var sum := Vector3.ZERO
			for u: int in here:
				if flat[u].normalized().dot(mine) > SOFT_EDGE:
					sum += flat[u]
			out[v] = sum.normalized() if sum.length_squared() > 0.0 else mine
	return out


## 그 마디에서 결투자까지.
func _to_pivot(n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var at: Node = n
	while at != pivot:
		t = (at as Node3D).transform * t
		at = at.get_parent()
	return t


func _span(a: String, b: String) -> float:
	var from: Vector3 = _rest[a].origin
	var to: Vector3 = _rest[b].origin
	return (to - from).length()


## 기본자세에서 손의 틀: 손등 쪽, 손끝 쪽, 엄지 쪽. 팔을 옆으로 펴고 손바닥을 내린 채 서 있다.
func _hand_frame(side: String) -> Basis:
	var wrist: Vector3 = _rest["Fist" + side].origin
	var elbow: Vector3 = _rest["LowerArm" + side].origin
	var fingers := (wrist - elbow).normalized()
	var thumb := (Vector3.FORWARD - fingers * Vector3.FORWARD.dot(fingers)).normalized()
	return Basis(fingers.cross(thumb), fingers, thumb)


## 손가락 마디를 손바닥 쪽으로 만다.
func _curl(bone: String, angle: float) -> void:
	if not _idx.has(bone):
		return
	var b: int = _idx[bone]
	var kids := _skel.get_bone_children(b)
	if kids.is_empty():
		return
	var here: Transform3D = _rest[bone]
	var there: Vector3 = _rest[_skel.get_bone_name(kids[0])].origin
	var along := (there - here.origin).normalized()
	var axis := along.cross(Vector3.DOWN)
	if axis.length() < 0.01:
		return
	var frame := here.basis.orthonormalized().get_rotation_quaternion()
	var turn := frame.inverse() * Quaternion(axis.normalized(), angle) * frame
	_skel.set_bone_pose_rotation(b, _skel.get_bone_rest(b).basis.get_rotation_quaternion() * turn)


## 발을 지금 선 자리에 다시 놓는다.
func snap(xf: Transform3D) -> void:
	for i in 2:
		_foot[i] = xf * FOOT_HOME[i]
		_foot[i].y = 0.0
		_foot_t[i] = -1.0
		_foot_yaw[i] = xf.basis.get_euler().y + FOOT_TOE[i]
	_pelvis = _stand - 0.02
	_rx = Vector4.ZERO
	_rv = Vector4.ZERO
	_sway = Vector2.ZERO
	pivot.position = Vector3.ZERO


## 맞았다. side: 내 오른쪽으로 밀리면 +1. down: 위에서 내려찍혔으면 +1, 올려 베였으면 -1.
func hit(side: float, power: float, down: float) -> void:
	var kick := Vector4(4.6, 6.5 * side, -3.2 * side, 2.2 + 2.2 * down) * power
	_rv += kick
	# 맞는 순간 곧바로 그 자세가 된다. 멈춘 화면에 맞은 몸이 보인다.
	_rx += kick * 0.03


## 멈춘 순간: 맞은 몸이 제자리에서 떤다.
func shudder(amount: float) -> void:
	_shudder_flip = -_shudder_flip
	pivot.position = Vector3(_shudder_flip * amount, 0.0, _shudder_flip * amount * 0.4)


static func _turn(yaw: float, pitch: float, side_roll: float) -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, side_roll)


## 부모가 움직인 만큼 따라간 자리.
func _carried(bone: String) -> Vector3:
	var parent: String = _up[bone]
	var parent_now: Transform3D = _g[parent]
	var parent_rest: Transform3D = _rest[parent]
	var at: Vector3 = _rest[bone].origin
	return parent_now * (parent_rest.affine_inverse() * at)


## 다른 뼈에 굳게 붙어 따라간다.
func _rigid(bone: String, to: String) -> void:
	var to_now: Transform3D = _g[to]
	var to_rest: Transform3D = _rest[to]
	var own: Transform3D = _rest[bone]
	_g[bone] = to_now * (to_rest.affine_inverse() * own)


func update(delta: float, xf: Transform3D, vel: Vector3, dead: bool) -> void:
	pivot.position = Vector3.ZERO
	var inv := xf.affine_inverse()
	var facing := xf.basis.get_euler().y

	# 반동.
	_rv += (-REACT_K * _rx - REACT_C * _rv) * delta
	_rx += _rv * delta

	if not dead:
		_step_feet(delta, xf, vel)

	if fall >= 0.74 and _fall_seen < 0.74:
		fell.emit()
	_fall_seen = fall
	# 쓰러진다: 무릎이 꺾이며 주저앉고, 뒤로 넘어간다.
	var f1 := clampf(fall / 0.45, 0.0, 1.0)
	var f2 := ease(clampf((fall - 0.3) / 0.7, 0.0, 1.0), 1.8)
	var lean_now := lean + _rx.x
	lean_now = lerpf(lean_now, -0.28, f1 * (1.0 - f2))
	lean_now = lerpf(lean_now, 1.42, f2)
	var yaw_now := twist + _rx.y
	var roll_now := roll + _rx.z + 0.5 * f2
	var want_dip := (dip + maxf(_rx.w, -0.05) + 0.34 * f1) * _deep

	# 골반 높이: 발이 벌어지면 낮아진다.
	var pelvis_rest: Transform3D = _rest[PELVIS]
	var leg_max: float = _leg_len[0] + _leg_len[1] - LEG_SLACK
	var socket_up: float = _rest["UpperLeg.R"].origin.y - pelvis_rest.origin.y
	var h := _stand
	for i in 2:
		var socket_x: float = _rest["UpperLeg" + SIDES[i]].origin.x
		var socket: Vector3 = Basis(Vector3.UP, yaw_now * 0.3) * Vector3(socket_x, 0.0, 0.0)
		var foot_at: Vector3 = inv * _foot[i] + Basis(Vector3.UP, _foot_yaw[i] - facing) * Vector3(0.0, 0.0, _ankle.z)
		var flat := Vector2(socket.x - foot_at.x, socket.z - foot_at.z).length()
		h = minf(h, sqrt(maxf(leg_max * leg_max - flat * flat, 0.04)) + _ankle.y + _foot[i].y * 0.4 - socket_up)
	h = maxf(h - want_dip, 0.25)
	h = lerpf(h, 0.16, f2)
	_pelvis = lerpf(_pelvis, h, 1.0 - exp(-16.0 * delta))

	# 골반에서 가슴까지: 기울기와 돌림을 등뼈 마디마다 나눠 싣는다. 판자처럼 꺾이지 않는다.
	# 넘어지면 온몸이 함께 눕는다.
	_g.clear()
	_g["Root"] = _rest["Root"]
	for i in SPINE.size():
		var bone: String = SPINE[i]
		var k := lerpf(SPINE_SHARE[i], 1.0, f2)
		var at := Vector3(pelvis_rest.origin.x, _pelvis, pelvis_rest.origin.z + 0.32 * f2) if i == 0 else _carried(bone)
		var rest_basis: Basis = _rest[bone].basis
		_g[bone] = Transform3D(_turn(yaw_now * k, lean_now * k, roll_now * k) * rest_basis, at)
	var chest := _turn(yaw_now, lean_now, roll_now)
	var pelvis_at: Vector3 = _g[PELVIS].origin
	var t := Transform3D(chest, pelvis_at - chest * Vector3(0.0, 0.0, pelvis_rest.origin.z))   # 골반에 선 가슴의 틀

	# 고개는 상대를 본다. 몸이 돌아가도, 숙여도. 맞으면 뒤늦게 꺾인다.
	var look := Basis.from_euler(Vector3(-0.65 * lean * (1.0 - f2) + 0.7 * _rx.x, -0.8 * twist - 0.5 * _rx.y, 0.35 * head_tilt - 0.6 * _rx.z))
	var head_turn := chest * look
	var neck_rest: Basis = _rest["Neck"].basis
	var head_rest: Basis = _rest["Head"].basis
	_g["Neck"] = Transform3D(chest.slerp(head_turn, 0.5) * neck_rest, _carried("Neck"))
	_g["Head"] = Transform3D(head_turn * head_rest, _carried("Head"))

	# 칼과 두 손.
	for side in SIDES:
		_rigid("Shoulder" + side, CHEST)
	var sh_r := _carried("UpperArm.R")
	var sh_l := _carried("UpperArm.L")
	var tilt := deg_to_rad(pose[0])
	var plane := Basis(Vector3.BACK, tilt)
	var arm := plane * (Basis(Vector3.RIGHT, deg_to_rad(pose[1])) * Vector3(0.0, 0.0, -pose[3]))
	var blade := plane * Basis(Vector3.RIGHT, deg_to_rad(pose[1] + pose[2]))
	var reach: float = _arm_len[0] + _arm_len[1] + _grip.y - 0.012
	var grip_r: Vector3 = t * (_swing_c + arm)
	if (grip_r - sh_r).length() > reach:
		grip_r = sh_r + (grip_r - sh_r).normalized() * reach
	grip_r.y = maxf(grip_r.y, 0.07)
	var b := (t.basis * blade).orthonormalized()
	# 칼끝은 바닥을 뚫지 않는다. 바닥에 닿으면 거기서 멈춘다.
	var dir := -b.z
	var tip_y: float = grip_r.y + dir.y * sword.tip_len
	if tip_y < 0.035:
		var y := clampf((0.035 - grip_r.y) / sword.tip_len, -1.0, 1.0)
		var flat_dir := Vector3(dir.x, 0.0, dir.z)
		if flat_dir.length() < 0.01:
			flat_dir = Vector3.FORWARD
		dir = flat_dir.normalized() * sqrt(1.0 - y * y) + Vector3.UP * y
		var bx := (b.x - dir * b.x.dot(dir)).normalized()
		b = Basis(bx, (-dir).cross(bx), -dir)
	sword.transform = Transform3D(b, grip_r)
	var sag := t.basis * Vector3.DOWN
	_arm(".R", sh_r, grip_r, dir, 1.0, t.basis * Vector3(0.45, -0.8, 0.5), sag)

	# 왼손: 자루를 쥐거나, 늘어뜨린다.
	var hold: float = pose[4]
	var grip_l: Vector3 = sword.transform * Vector3(0.0, 0.0, 0.15)
	var free_l: Vector3 = t * (_left_rest + Vector3(0.0, 0.0, -0.1 * sin(deg_to_rad(pose[1]))))
	var at_l: Vector3 = free_l.lerp(grip_l, hold)
	if (at_l - sh_l).length() > reach:
		at_l = sh_l + (at_l - sh_l).normalized() * reach
	at_l.y = maxf(at_l.y, 0.06)
	_arm(".L", sh_l, at_l, dir, hold, t.basis * Vector3(-0.45, -0.8, 0.5), sag)

	# 다리.
	for i in 2:
		var side: String = SIDES[i]
		var hip := _carried("UpperLeg" + side)
		var turn := Basis(Vector3.UP, _foot_yaw[i] - facing)
		var ankle: Vector3 = inv * _foot[i] + turn * _ankle
		var most: float = _leg_len[0] + _leg_len[1] - 0.004
		if (ankle - hip).length() > most:
			ankle = hip + (ankle - hip).normalized() * most
		var out := 1.0 if i == 0 else -1.0
		var knee_pole := Vector3(0.3 * out, 0.2, -1.0).lerp(Vector3(0.5 * out, 1.0, -0.3), f2)
		_limb("UpperLeg" + side, "LowerLeg" + side, "LowerLeg" + side + "_end", hip, ankle, _leg_len, knee_pole, Vector3.FORWARD)
		# 발: 디딘 방향 그대로. 들린 발은 발끝이 처진다.
		var foot_rest: Transform3D = _rest["Foot" + side]
		var from_ankle: Vector3 = foot_rest.origin - _rest["LowerLeg" + side + "_end"].origin
		var droop: float = -2.2 * _foot[i].y
		var tip := turn * Basis(Vector3.RIGHT, droop)
		_g["Foot" + side] = Transform3D(tip * foot_rest.basis, ankle + tip * from_ankle)

	# 뼈에 싣는다.
	for bone in ORDER:
		var parent_now: Transform3D = _g[_up[bone]]
		var now: Transform3D = _g[bone]
		var local := parent_now.affine_inverse() * now
		var n: int = _idx[bone]
		_skel.set_bone_pose_position(n, local.origin)
		_skel.set_bone_pose_rotation(n, local.basis.orthonormalized().get_rotation_quaternion())


## 팔 하나: 어깨에서 쥔 자리까지. hold가 1이면 손이 자루를 감싸 쥔다. 0이면 팔 끝에 그대로 달려 있다.
## 칼날은 엄지 쪽으로 나간다.
func _arm(side: String, shoulder: Vector3, grip: Vector3, blade_dir: Vector3, hold: float, pole: Vector3, sag: Vector3) -> void:
	var hand := "Fist" + side
	var fore := "LowerArm" + side
	# 손끝 쪽: 자루에 수직이면서, 팔이 뻗은 쪽에 가장 가깝게. 칼이 팔과 한 줄이 되면 아래로 처진다.
	var aim := (grip - shoulder).normalized() + sag * 0.25
	var fingers := aim - blade_dir * aim.dot(blade_dir)
	if fingers.length() < 0.01:
		fingers = sag - blade_dir * sag.dot(blade_dir)
	fingers = fingers.normalized()
	var held := Basis(fingers.cross(blade_dir), fingers, blade_dir).orthonormalized()
	# 자루는 손바닥 안에 있다. 오른손은 손등이, 왼손은 손바닥이 틀의 첫 축 쪽이다.
	var in_hand := _grip if side == ".R" else Vector3(-_grip.x, _grip.y, _grip.z)
	var wrist := grip.lerp(grip - held * in_hand, hold)
	_limb("UpperArm" + side, fore, hand, shoulder, wrist, _arm_len, pole, Vector3.BACK)
	var fore_now: Basis = _g[fore].basis
	var fore_rest: Basis = _rest[fore].basis
	var hand_rest: Basis = _rest[hand].basis
	var loose := (fore_now * fore_rest.inverse()).orthonormalized().get_rotation_quaternion()
	var tight := (held * _hand_frame(side).inverse()).orthonormalized().get_rotation_quaternion()
	_g[hand] = Transform3D(Basis(loose.slerp(tight, hold)) * hand_rest, wrist)
	# 엄지는 손을 따라간다.
	if _idx.has("Thumb1" + side):
		_rigid("Thumb1" + side, hand)


## 두 마디 팔다리: 가운데 마디(팔꿈치, 무릎)가 pole 쪽으로 나오게 놓는다.
## 기본자세에서 그 마디가 향하던 쪽(rest_pole)을 기준으로 돌린다. 뼈의 축이 어떻게 생겼든 상관없다.
func _limb(upper: String, lower: String, tail: String, from: Vector3, to: Vector3, lengths: Array, pole: Vector3, rest_pole: Vector3) -> void:
	var l1: float = lengths[0]
	var l2: float = lengths[1]
	var d := to - from
	var dist := clampf(d.length(), 0.001, l1 + l2 - 0.002)
	var dir := d.normalized() if d.length() > 0.0005 else Vector3.DOWN
	var along := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var out := sqrt(maxf(l1 * l1 - along * along, 0.0))
	var p := pole - dir * pole.dot(dir)
	if p.length_squared() < 1e-6:
		p = Vector3.FORWARD - dir * Vector3.FORWARD.dot(dir)
	p = p.normalized()
	var mid := from + dir * along + p * out
	var end := from + dir * dist
	var hinge := p.cross(dir).normalized()
	var upper_rest: Transform3D = _rest[upper]
	var lower_rest: Transform3D = _rest[lower]
	var tail_rest: Vector3 = _rest[tail].origin
	_g[upper] = Transform3D(_aim(hinge, mid - from, lower_rest.origin - upper_rest.origin, rest_pole) * upper_rest.basis, from)
	_g[lower] = Transform3D(_aim(hinge, end - mid, tail_rest - lower_rest.origin, rest_pole) * lower_rest.basis, mid)


## 기본자세의 뼈(rest_dir로 뻗고 rest_pole 쪽으로 꺾이는)를 지금의 방향과 경첩에 맞추는 회전.
func _aim(hinge: Vector3, dir: Vector3, rest_dir: Vector3, rest_pole: Vector3) -> Basis:
	var a := dir.normalized()
	var r := rest_dir.normalized()
	var rp := (rest_pole - r * rest_pole.dot(r)).normalized()
	var rest_hinge := rp.cross(r).normalized()
	var now := Basis(hinge, a, hinge.cross(a)).orthonormalized()
	var was := Basis(rest_hinge, r, rest_hinge.cross(r)).orthonormalized()
	return now * was.inverse()


## 발 옮기기. 몸이 발에서 멀어지면 더 먼 발부터, 한 번에 한 발씩.
func _step_feet(delta: float, xf: Transform3D, vel: Vector3) -> void:
	var flat_vel := Vector3(vel.x, 0.0, vel.z)
	var speed := flat_vel.length()
	var yaw := xf.basis.get_euler().y
	var want := [Vector3.ZERO, Vector3.ZERO]
	var err := [0.0, 0.0]
	for i in 2:
		var w: Vector3 = xf * FOOT_HOME[i] + flat_vel * 0.09
		w.y = 0.0
		want[i] = w
		if _foot_t[i] >= 0.0:
			_foot_t[i] += delta / _foot_dur[i]
			var t := minf(_foot_t[i], 1.0)
			var s := t * t * (3.0 - 2.0 * t)
			var target: Vector3 = w + flat_vel * _foot_dur[i] * 0.6 * (1.0 - t)
			_foot[i] = _foot_from[i].lerp(target, s)
			_foot[i].y = sin(PI * t) * _foot_lift[i]
			_foot_yaw[i] = lerp_angle(_foot_yaw_from[i], yaw + FOOT_TOE[i], s)
			if t >= 1.0:
				_foot_t[i] = -1.0
				_foot[i].y = 0.0
				stepped.emit()
		err[i] = Vector2(_foot[i].x - w.x, _foot[i].z - w.z).length()
	var a := 0 if err[0] >= err[1] else 1
	var other := 1 - a
	var turned := absf(angle_difference(_foot_yaw[a], yaw + FOOT_TOE[a])) > 0.7
	if _foot_t[a] < 0.0 and (err[a] > 0.2 or turned) and (_foot_t[other] < 0.0 or _foot_t[other] > 0.65 or err[a] > 0.7):
		_foot_t[a] = 0.0
		_foot_from[a] = _foot[a]
		_foot_yaw_from[a] = _foot_yaw[a]
		_foot_dur[a] = clampf(0.26 - 0.024 * speed, 0.085, 0.26)
		_foot_lift[a] = minf(0.06 + 0.014 * speed, 0.17)
	# 아무리 급해도 발이 몸에서 떨어져 나가지는 않는다.
	for k in 2:
		var off := Vector3(_foot[k].x - want[k].x, 0.0, _foot[k].z - want[k].z)
		if off.length() > 0.75:
			var pulled: Vector3 = want[k] + off.normalized() * 0.75
			_foot[k] = Vector3(pulled.x, _foot[k].y, pulled.z)
			_foot_from[k] = _foot[k]


## 버릇의 빛은 몸의 윤곽에 스민다. 맞는 순간에는 온몸이 번쩍인다.
func glow(aura: Color, flash: Color) -> void:
	_skin.set_shader_parameter("aura", Vector3(aura.r, aura.g, aura.b))
	_skin.set_shader_parameter("flash", Vector3(flash.r, flash.g, flash.b))
