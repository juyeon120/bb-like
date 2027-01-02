extends Node3D
## 결투자 하나. 지금은 회색 상자: 몸, 머리, 칼.

signal died
signal hurt
signal was_parried
signal cut              # 칼에 베였다 (죽든 살든)
signal swing_started    # 칼이 내려오기 시작했다
signal jab_started      # 잽을 뻗었다
signal flinched         # 잽에 맞았다 (멈추지는 않는다)
signal parry_whiffed    # 허공을 흘렸다 = 속았거나 헛짚었다

enum State { IDLE, WINDUP, ACTIVE, RECOVER, JAB_WINDUP, JAB_ACTIVE, JAB_RECOVER, PARRY, PARRY_RECOVER, BACKSTEP, STEP, DASH, CANCEL, STAGGER, HURT, DEAD }
enum Act { NONE, ATTACK, JAB, PARRY, BACKSTEP, STEP, DASH }

# 무기. 보이는 만큼 닿는다.
# 칼은 하나. 버릇에 따라 그 칼이 변한다. 바꿔 드는 게 아니다.
enum Weapon { PLAIN, SPIKED, LONG, HOOKED }
const FORM_LEN := [2.0, 2.0, 2.5, 2.05]       # 손잡이 끝에서 칼끝까지
const FORM_SPIKES := [0.0, 1.0, 0.0, 0.0]     # 서두름: 날을 따라 가시가 돋는다
const FORM_THICK := [1.0, 1.0, 1.45, 1.0]     # 기다림: 날이 길고 두꺼워진다
const FORM_HOOK := [0.0, 0.0, 0.0, 1.0]       # 속임: 칼끝이 갈고리처럼 휜다
const BLADE_START := 0.28                     # 날이 시작되는 곳 (손잡이+코등이)
const SPIKE_COUNT := 6
const MORPH_RATE := 5.0

const WINDUP_TIME := 0.42        # 휘두르기 시작해서 칼이 닿기까지.
const CANCEL_WINDOW := 0.2       # 이 안에서만 칼을 거둘 수 있다. 어깨 움찔. 그게 페인트다.
const CANCEL_RECOVER := 0.06     # 거둔 뒤 다시 움직이기까지.
const AIM_LOCK := 0.26           # 이때까지 칼이 상대를 따라가고, 이후로는 방향이 고정된다.
const HIT_HALF_WIDTH := 0.45     # 칼이 지나가는 선에서 옆으로 이만큼 벗어나면 빗나간다.
const STEP_TIME := 0.13          # 톡 치면 반 발.
const STEP_DIST := 0.6
const DASH_TIME := 0.2           # 같은 방향 두 번: 그쪽으로 대시. 옆이면 상대를 돌아 들어간다.
const DASH_DIST := 1.5
const ACTIVE_TIME := 0.18        # 닿은 뒤에도 칼은 끝까지 지나간다.
const RECOVER_TIME := 0.47       # 헛치면 (지나가는 시간과 합쳐) 이만큼 무방비.
const RAISE_END := 0.3           # 휘두르기: 여기까지 들어 올리고, 이후 내려친다.
const PARRY_TIME := 0.18
const PARRY_RECOVER_TIME := 0.45 # 헛흘리면 이만큼 무방비.
const BACKSTEP_TIME := 0.22
const BACKSTEP_DIST := 1.6
const STAGGER_TIME := 0.8        # 흘려진 쪽이 휘청이는 시간.

# 잽: 빠르고 짧은 찌르기. 조금 깎는다. 맞으면 들던 칼이 끊기고 잠깐 공격을 못 한다. 몸은 멈추지 않는다.
const JAB_WINDUP := 0.2
const JAB_AIM_LOCK := 0.1
const JAB_ACTIVE := 0.08
const JAB_RECOVER := 0.28
const JAB_SHORT := 0.3           # 잽은 칼끝까지 다 뻗지 않는다. 이만큼 짧다.
const JAB_DAMAGE := 10.0
const LUNGE := 0.5               # 베기는 몸이 실려 들어간다.
const JAB_LUNGE := 0.25
const HIT_LOCK := 0.3            # 맞는 동안은 칼을 못 든다. 움직이고 막는 건 된다.
const MAX_HP := 100.0
const JAB_STAGGER := 0.4         # 잽을 흘려당하면 짧게 휘청인다.
const MOVE_SPEED := 2.6
const REACH := 1.9               # 두 사람 중심 사이 거리가 이 안이면 칼이 닿는다.
const BODY_RADIUS := 0.4
const ARENA_RADIUS := 5.6
const BUFFER_TIME := 0.15
const HURT_TIME := 0.5           # 베였지만 살아남았을 때 밀려나는 시간.
const HURT_PUSH := 1.4

var state: int = State.IDLE
var state_time := 0.0
var opponent = null
var move_input := Vector2.ZERO   # x: 오른쪽으로 돌기, y: 상대 쪽으로
var _aim_dir := Vector3.FORWARD
var _step_dir := Vector2.ZERO
var _parry_caught := false
var color := Color(0.6, 0.6, 0.6)
var reach := REACH               # 지금 든 칼이 닿는 거리. 보이는 길이를 따른다.
var weapon: int = Weapon.PLAIN
var hp := MAX_HP
var heavy_damage := 34.0         # 베기 한 번. 실험 중.
var _jolt := 0.0                 # 잽에 맞은 몸의 흔들림
var _hit_lock := 0.0             # 맞은 직후: 공격할 수 없는 시간

# 증표. 밖(AI)에서 목표값을 주면 몸이 천천히 따라간다.
var tell_lean := 0.0         # 서두름: 앞으로 쏠림
var tell_tip_down := 0.0     # 기다림: 칼끝이 내려감
var tell_tilt := 0.0         # 속임: 고개가 비스듬히 기운다
var tell_breath_rate := 0.4  # 숨의 빠르기 (초당 몇 번)
var lower := 0.0             # 칼을 내린다 (0~1). 칼끝이 바닥으로, 빛이 잦아든다.
var _lower := 0.0

var _lean := 0.0
var _tip_down := 0.0
var _tilt := 0.0
var _breath_rate := 0.4
var _breath_phase := 0.0
var _fall := 0.0
var _buffered: int = Act.NONE
var _buffered_dir := Vector2.ZERO
var _buffer_time := 0.0

var _pivot: Node3D
var _body: MeshInstance3D
var _arm: Node3D
var _head: MeshInstance3D
var _stagger_time := STAGGER_TIME
var _blade_root: Node3D
var _blade: MeshInstance3D
var _spikes: Array[MeshInstance3D] = []
var _hook: Node3D
var _len := 2.0
var _spike_amt := 0.0
var _thick := 1.0
var _hook_amt := 0.0
var _swing_sounded := false

# 칼이 지나간 자리: 칼날 뿌리와 끝이 남긴 궤적.
const TRAIL_LEN := 14
var _trail: MeshInstance3D
var _trail_mesh: ImmediateMesh
var _trail_pts: Array = []   # [뿌리, 끝] 쌍
var _trail_fade := 0.0
var _mat: StandardMaterial3D

# 빛 증표: 버릇이 바뀔 때 몸에서 빛이 번져 나오고, 그 뒤로는 은은하게 남는다.
const AURA_REST := 0.25
var _aura_color := Color(0, 0, 0)
var _aura_on := false
var _aura_burst := 0.0
var _aura_level := 0.0
var _aura_light: OmniLight3D
var _motes: CPUParticles3D
var _mote_mat: StandardMaterial3D


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mat.emission_enabled = true
	mat.emission = Color(0, 0, 0)
	_mat = mat

	_pivot = Node3D.new()
	add_child(_pivot)

	# 바닥까지 내려오는 망토. 다리는 보이지 않는다.
	_body = MeshInstance3D.new()
	var cloak := CylinderMesh.new()
	cloak.top_radius = 0.2
	cloak.bottom_radius = 0.4
	cloak.height = 1.36
	cloak.radial_segments = 12
	_body.mesh = cloak
	_body.material_override = mat
	_body.position.y = 0.68
	_pivot.add_child(_body)

	var mantle := MeshInstance3D.new()
	var mantle_mesh := SphereMesh.new()
	mantle_mesh.radius = 0.3
	mantle_mesh.height = 0.5
	mantle_mesh.radial_segments = 14
	mantle_mesh.rings = 6
	mantle.mesh = mantle_mesh
	mantle.material_override = mat
	mantle.position.y = 1.22
	mantle.scale = Vector3(1.22, 0.9, 0.78)
	_pivot.add_child(mantle)

	# 후드. 얼굴은 보이지 않는다.
	var head := MeshInstance3D.new()
	var hood := SphereMesh.new()
	hood.radius = 0.2
	hood.height = 0.44
	hood.radial_segments = 14
	hood.rings = 7
	head.mesh = hood
	head.material_override = mat
	head.position = Vector3(0.0, 1.6, 0.02)
	head.scale = Vector3(0.92, 1.0, 1.12)
	_head = head
	_pivot.add_child(head)
	var peak := MeshInstance3D.new()
	var peak_mesh := CylinderMesh.new()
	peak_mesh.top_radius = 0.13
	peak_mesh.bottom_radius = 0.0
	peak_mesh.height = 0.36
	peak_mesh.radial_segments = 10
	peak.mesh = peak_mesh
	peak.material_override = mat
	# 후드 끝은 등 뒤로 늘어진다.
	peak.position = Vector3(0.0, -0.13, 0.15)
	peak.rotation_degrees.x = -18.0
	head.add_child(peak)
	var void_mat := StandardMaterial3D.new()
	void_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	void_mat.albedo_color = Color(0.008, 0.008, 0.01)
	var face := MeshInstance3D.new()
	var face_mesh := SphereMesh.new()
	face_mesh.radius = 0.135
	face_mesh.height = 0.3
	face.mesh = face_mesh
	face.material_override = void_mat
	face.position = Vector3(0.0, -0.03, -0.1)
	head.add_child(face)

	_arm = Node3D.new()
	_arm.position = Vector3(0.38, 1.15, -0.1)
	_pivot.add_child(_arm)

	var hand := MeshInstance3D.new()
	var hand_mesh := SphereMesh.new()
	hand_mesh.radius = 0.07
	hand_mesh.height = 0.14
	hand.mesh = hand_mesh
	hand.material_override = mat
	_arm.add_child(hand)

	_build_weapons()

	_trail_mesh = ImmediateMesh.new()
	_trail = MeshInstance3D.new()
	_trail.mesh = _trail_mesh
	_trail.top_level = true
	var trail_mat := StandardMaterial3D.new()
	trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	trail_mat.vertex_color_use_as_albedo = true
	_trail.material_override = trail_mat
	add_child(_trail)

	_aura_light = OmniLight3D.new()
	_aura_light.position = Vector3(0.0, 1.0, 0.0)
	_aura_light.omni_range = 2.6
	_aura_light.light_energy = 0.0
	_pivot.add_child(_aura_light)

	_mote_mat = StandardMaterial3D.new()
	_mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mote_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mote_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mote_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var mote_mesh := QuadMesh.new()
	mote_mesh.size = Vector2(0.07, 0.07)
	_mote_mat.albedo_texture = preload("res://stage.gd").soft_dot()
	mote_mesh.material = _mote_mat
	_motes = CPUParticles3D.new()
	_motes.mesh = mote_mesh
	_motes.amount = 40
	_motes.lifetime = 1.4
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_motes.emission_box_extents = Vector3(0.3, 0.7, 0.18)
	_motes.position = Vector3(0.0, 0.8, 0.0)
	_motes.direction = Vector3.UP
	_motes.spread = 25.0
	_motes.gravity = Vector3(0.0, 0.5, 0.0)
	_motes.initial_velocity_min = 0.2
	_motes.initial_velocity_max = 0.6
	_motes.scale_amount_min = 0.5
	_motes.scale_amount_max = 1.3
	_motes.emitting = false
	_pivot.add_child(_motes)


## 버릇이 바뀔 때: 그 색의 빛이 몸에서 번져 나온다.
func show_aura(c: Color) -> void:
	_aura_color = c
	_aura_on = true
	_aura_burst = 1.0


func reset_at(p: Vector3) -> void:
	position = p
	_enter(State.IDLE)
	move_input = Vector2.ZERO
	_buffer_time = 0.0
	_fall = 0.0
	hp = MAX_HP
	_jolt = 0.0
	_hit_lock = 0.0
	_pivot.rotation = Vector3.ZERO
	_lean = tell_lean
	_tip_down = tell_tip_down
	_tilt = tell_tilt
	_breath_rate = tell_breath_rate
	snap_weapon()
	lower = 0.0
	_lower = 0.0


## 플레이어용: 지금 못 하면 잠깐 기억해 뒀다가 한다.
func request(a: int, dir: Vector2 = Vector2.ZERO) -> void:
	if cancel_into(a):
		return
	if not act(a, dir):
		_buffered = a
		_buffered_dir = dir
		_buffer_time = BUFFER_TIME


func act(a: int, dir: Vector2 = Vector2.ZERO) -> bool:
	if state != State.IDLE:
		# 휘두른 뒤끝은 발로 끊고 빠질 수 있다. 칼로는 못 끊는다.
		var late: bool = (state == State.RECOVER and state_time >= RECOVER_TIME * 0.55) \
			or (state == State.JAB_RECOVER and state_time >= JAB_RECOVER * 0.5)
		if not (late and (a == Act.STEP or a == Act.DASH or a == Act.BACKSTEP)):
			return false
	if _hit_lock > 0.0 and (a == Act.ATTACK or a == Act.JAB):
		return false
	if a == Act.ATTACK:
		_aim_dir = _fwd()
		_swing_sounded = false
		_enter(State.WINDUP)
	elif a == Act.JAB:
		_aim_dir = _fwd()
		_enter(State.JAB_WINDUP)
	elif a == Act.PARRY:
		_parry_caught = false
		_enter(State.PARRY)
	elif a == Act.BACKSTEP:
		_enter(State.BACKSTEP)
	elif a == Act.DASH:
		_step_dir = dir.normalized() if dir != Vector2.ZERO else Vector2(0, 1)
		_enter(State.DASH)
	elif a == Act.STEP and dir != Vector2.ZERO:
		_step_dir = dir.normalized()
		_enter(State.STEP)
	else:
		return false
	return true


## 휘두르기 앞부분에서 칼을 거둔다.
## 흘리기 키: 칼만 거둔다. 곧바로 다시 벨 수 있다.
## 물러서기 키: 거두면서 물러선다.
func cancel_into(a: int) -> bool:
	# 거두는 건 흘리기와 물러서기뿐. 이동이나 다른 공격 키로는 거둬지지 않는다.
	if a != Act.NONE and a != Act.PARRY and a != Act.BACKSTEP:
		return false
	if not cancel():
		return false
	if a == Act.BACKSTEP:
		state = State.IDLE
		act(Act.BACKSTEP)
	return true


func cancel() -> bool:
	if state != State.WINDUP or state_time >= CANCEL_WINDOW:
		return false
	_enter(State.CANCEL)
	return true


func in_cancel_window() -> bool:
	return state == State.WINDUP and state_time < CANCEL_WINDOW


func can_act() -> bool:
	return state == State.IDLE


func is_dead() -> bool:
	return state == State.DEAD


func die() -> void:
	_enter(State.DEAD)
	died.emit()


func take_hit() -> void:
	hp -= heavy_damage
	if hp <= 0.0:
		die()
	else:
		_enter(State.HURT)
		hurt.emit()
	cut.emit()


func flat_dist() -> float:
	var d: Vector3 = opponent.position - position
	return Vector2(d.x, d.z).length()


func _enter(s: int) -> void:
	state = s
	state_time = 0.0


func _process(delta: float) -> void:
	if opponent == null:
		return
	if state == State.DEAD:
		_pose(delta)
		return

	state_time += delta
	_hit_lock = maxf(_hit_lock - delta, 0.0)
	match state:
		State.WINDUP:
			if state_time < AIM_LOCK:
				_aim_dir = _fwd()
			if state_time >= WINDUP_TIME:
				_enter(State.ACTIVE)
				_strike()
		State.ACTIVE:
			if state_time >= ACTIVE_TIME:
				_enter(State.RECOVER)
		State.RECOVER:
			if state_time >= RECOVER_TIME:
				_enter(State.IDLE)
		State.PARRY:
			if state_time >= PARRY_TIME:
				_enter(State.PARRY_RECOVER)
				if not _parry_caught:
					parry_whiffed.emit()
		State.PARRY_RECOVER:
			if state_time >= PARRY_RECOVER_TIME:
				_enter(State.IDLE)
		State.BACKSTEP:
			if state_time >= BACKSTEP_TIME:
				_enter(State.IDLE)
		State.STEP:
			if state_time >= STEP_TIME:
				_enter(State.IDLE)
		State.CANCEL:
			if state_time >= CANCEL_RECOVER:
				_enter(State.IDLE)
		State.DASH:
			if state_time >= DASH_TIME:
				_enter(State.IDLE)
		State.STAGGER:
			if state_time >= _stagger_time:
				_enter(State.IDLE)
		State.JAB_WINDUP:
			if state_time < JAB_AIM_LOCK:
				_aim_dir = _fwd()
			if state_time >= JAB_WINDUP:
				_enter(State.JAB_ACTIVE)
				jab_started.emit()
				_strike_jab()
		State.JAB_ACTIVE:
			if state_time >= JAB_ACTIVE:
				_enter(State.JAB_RECOVER)
		State.JAB_RECOVER:
			if state_time >= JAB_RECOVER:
				_enter(State.IDLE)
		State.HURT:
			if state_time >= HURT_TIME:
				_enter(State.IDLE)

	if _buffer_time > 0.0:
		_buffer_time -= delta
		if state == State.IDLE and act(_buffered, _buffered_dir):
			_buffer_time = 0.0

	_move(delta)
	_face()
	_pose(delta)


func _strike() -> void:
	if opponent.is_dead():
		return
	# 칼은 고정된 방향으로 내려온다. 그 선에서 벗어나 있으면 빗나간다.
	var rel: Vector3 = opponent.position - position
	rel.y = 0.0
	var along := rel.dot(_aim_dir)
	var side := absf(rel.dot(_aim_dir.cross(Vector3.UP)))
	if along <= 0.0 or along > reach or side > HIT_HALF_WIDTH:
		return
	if opponent.state == State.PARRY:
		opponent._parry_caught = true
		_stagger_time = STAGGER_TIME
		_enter(State.STAGGER)
		was_parried.emit()
		return
	opponent.take_hit()


func _in_line(max_along: float) -> bool:
	var rel: Vector3 = opponent.position - position
	rel.y = 0.0
	var along := rel.dot(_aim_dir)
	var side := absf(rel.dot(_aim_dir.cross(Vector3.UP)))
	return along > 0.0 and along <= max_along and side <= HIT_HALF_WIDTH


func _strike_jab() -> void:
	if opponent.is_dead() or not _in_line(reach - JAB_SHORT):
		return
	if opponent.state == State.PARRY:
		opponent._parry_caught = true
		_stagger_time = JAB_STAGGER
		_enter(State.STAGGER)
		was_parried.emit()
		return
	opponent.take_jab()


## 잽에 맞았다: 몸이 흔들리고 조금 깎인다. 들던 칼은 끊긴다.
## 굳지는 않는다. 곧바로 움직이고 막을 수 있다. 공격만 잠깐 못 한다.
func take_jab() -> void:
	if state == State.DEAD:
		return
	hp -= JAB_DAMAGE
	_jolt = 1.0
	_hit_lock = HIT_LOCK
	if state == State.WINDUP or state == State.JAB_WINDUP:
		_enter(State.IDLE)
	flinched.emit()
	if hp <= 0.0:
		die()
		cut.emit()


func wounded() -> float:
	return clampf(1.0 - hp / MAX_HP, 0.0, 1.0)


func _fwd() -> Vector3:
	var d: Vector3 = opponent.position - position
	d.y = 0.0
	if d.length() < 0.001:
		return Vector3.FORWARD
	return d.normalized()


func _move(delta: float) -> void:
	var fwd := _fwd()
	var right := fwd.cross(Vector3.UP)
	var v := Vector3.ZERO
	if state == State.IDLE:
		var m := move_input.limit_length(1.0)
		v = (fwd * m.y + right * m.x) * MOVE_SPEED
	elif state == State.BACKSTEP:
		v = -fwd * (BACKSTEP_DIST / BACKSTEP_TIME)
	elif state == State.STEP:
		v = (fwd * _step_dir.y + right * _step_dir.x) * (STEP_DIST / STEP_TIME)
	elif state == State.DASH:
		v = (fwd * _step_dir.y + right * _step_dir.x) * (DASH_DIST / DASH_TIME)
	elif state == State.WINDUP and state_time >= RAISE_END:
		v = _aim_dir * (LUNGE / (WINDUP_TIME - RAISE_END))
	elif state == State.JAB_WINDUP and state_time >= JAB_AIM_LOCK:
		v = _aim_dir * (JAB_LUNGE / (JAB_WINDUP - JAB_AIM_LOCK))
	elif state == State.HURT:
		v = -fwd * (HURT_PUSH / HURT_TIME) * (1.0 - state_time / HURT_TIME) * 2.0
	position += v * delta

	# 겹치지 않는다.
	var away: Vector3 = position - opponent.position
	away.y = 0.0
	var min_d := BODY_RADIUS * 2.0 + 0.2
	if away.length() < min_d and away.length() > 0.001:
		var o: Vector3 = opponent.position
		position = Vector3(o.x, 0.0, o.z) + away.normalized() * min_d

	# 종탑 밖으로 나가지 않는다.
	var flat := Vector2(position.x, position.z)
	if flat.length() > ARENA_RADIUS:
		flat = flat.normalized() * ARENA_RADIUS
	position = Vector3(flat.x, 0.0, flat.y)


func _aim_locked() -> bool:
	return (state == State.WINDUP and state_time >= AIM_LOCK) or state == State.ACTIVE or state == State.RECOVER \
		or (state == State.JAB_WINDUP and state_time >= JAB_AIM_LOCK) or state == State.JAB_ACTIVE


func _face() -> void:
	var f := _aim_dir if _aim_locked() else _fwd()
	rotation.y = atan2(-f.x, -f.z)


func _pose(delta: float) -> void:
	var k := 1.0 - exp(-4.0 * delta)
	_lean = lerpf(_lean, tell_lean, k)
	_tip_down = lerpf(_tip_down, tell_tip_down, k)
	_tilt = lerpf(_tilt, tell_tilt, k)
	_breath_rate = lerpf(_breath_rate, tell_breath_rate, k)

	# 상처는 숨에 남는다.
	var rate := _breath_rate * (1.0 + 1.6 * wounded())
	_breath_phase += delta * rate * TAU
	var b := sin(_breath_phase)
	_body.scale = Vector3(1.2 * (1.0 + 0.008 * b), 1.0 + 0.006 * b, 0.74 * (1.0 + 0.025 * b))

	_lower = lerpf(_lower, lower, 1.0 - exp(-2.5 * delta))
	var guard := deg_to_rad(lerpf(lerpf(15.0, -60.0, _tip_down), -88.0, _lower))
	var pitch := guard
	var roll := 0.0
	var lean_extra := 0.0
	var twist := 0.0
	var thrust := 0.0
	var swing_pose := false
	match state:
		State.WINDUP:
			if state_time < RAISE_END:
				var t := ease(clampf(state_time / RAISE_END, 0.0, 1.0), 0.45)
				pitch = lerpf(guard, deg_to_rad(130.0), t)
				twist = -0.45 * t
				lean_extra = 0.12 * t
			else:
				var t := ease(clampf((state_time - RAISE_END) / (WINDUP_TIME - RAISE_END), 0.0, 1.0), 2.2)
				pitch = lerpf(deg_to_rad(130.0), deg_to_rad(0.0), t)
				twist = lerpf(-0.45, 0.15, t)
				lean_extra = lerpf(0.12, -0.18, t)
			swing_pose = true
		State.ACTIVE:
			var t := ease(clampf(state_time / ACTIVE_TIME, 0.0, 1.0), 0.5)
			pitch = lerpf(0.0, deg_to_rad(-65.0), t)
			twist = lerpf(0.15, 0.4, t)
			lean_extra = lerpf(-0.18, -0.3, t)
			swing_pose = true
		State.RECOVER:
			var t := ease(clampf(state_time / RECOVER_TIME, 0.0, 1.0), -2.0)
			pitch = lerpf(deg_to_rad(-65.0), guard, t)
			twist = lerpf(0.4, 0.0, t)
			lean_extra = lerpf(-0.3, 0.0, t)
			swing_pose = true
		State.PARRY:
			pitch = deg_to_rad(40.0)
			roll = deg_to_rad(75.0)
		State.PARRY_RECOVER:
			pitch = deg_to_rad(20.0)
			roll = deg_to_rad(40.0)
		State.STAGGER:
			pitch = deg_to_rad(70.0)
			roll = deg_to_rad(-30.0)
			lean_extra = 0.25
		State.JAB_WINDUP:
			var t := ease(clampf(state_time / JAB_WINDUP, 0.0, 1.0), 0.5)
			pitch = lerpf(guard, deg_to_rad(8.0), t)
			thrust = lerpf(0.0, 0.25, t)
			twist = -0.2 * t
			swing_pose = true
		State.JAB_ACTIVE:
			pitch = deg_to_rad(2.0)
			thrust = -0.45
			twist = 0.15
			lean_extra = -0.15
			swing_pose = true
		State.JAB_RECOVER:
			var t := ease(clampf(state_time / JAB_RECOVER, 0.0, 1.0), -2.0)
			pitch = lerpf(deg_to_rad(2.0), guard, t)
			thrust = lerpf(-0.45, 0.0, t)
			twist = lerpf(0.15, 0.0, t)
			swing_pose = true
		State.HURT:
			pitch = deg_to_rad(-50.0)
			lean_extra = 0.35
		State.DASH:
			lean_extra = -0.35 * maxf(_step_dir.y, 0.3)

	var sk := 1.0 - exp(-30.0 * delta)
	if swing_pose:
		# 휘두르는 동안은 곡선 그대로. 늦춰 따라가지 않는다.
		_arm.rotation.x = pitch
	else:
		_arm.rotation.x = lerp_angle(_arm.rotation.x, pitch, sk)
	_arm.rotation.z = lerp_angle(_arm.rotation.z, roll, sk)
	_arm.position.z = lerpf(_arm.position.z, -0.1 + thrust, 1.0 if swing_pose else sk)
	_head.rotation.z = 0.35 * _tilt

	_jolt = move_toward(_jolt, 0.0, delta * 6.0)
	var lean := -0.5 * _lean + lean_extra + 0.25 * _jolt
	_update_aura(delta)
	if state == State.DEAD:
		_fall = move_toward(_fall, 1.0, delta * 2.5)
		_pivot.rotation.x = lerpf(lean, 1.45, ease(_fall, 2.0))
	else:
		_pivot.rotation.x = lerpf(_pivot.rotation.x, lean, sk)
	# 상처는 자세에도 남는다: 한쪽으로 기운다.
	_pivot.rotation.z = lerpf(_pivot.rotation.z, 0.3 * wounded(), sk)
	_pivot.rotation.y = twist if swing_pose else lerpf(_pivot.rotation.y, 0.0, sk)
	if state == State.WINDUP and state_time >= RAISE_END and not _swing_sounded:
		_swing_sounded = true
		swing_started.emit()
	_update_trail(delta, state == State.ACTIVE or state == State.JAB_ACTIVE or (state == State.WINDUP and state_time >= RAISE_END))


func _update_aura(delta: float) -> void:
	_morph(delta)
	_aura_burst = move_toward(_aura_burst, 0.0, delta / 1.8)
	var target := 0.0
	if _aura_on and state != State.DEAD:
		target = maxf(AURA_REST, _aura_burst)
	_aura_level = lerpf(_aura_level, target, 1.0 - exp(-8.0 * delta))
	# 숨에 맞춰 일렁인다.
	var e := _aura_level * (0.75 + 0.25 * sin(_breath_phase)) * (1.0 - 0.85 * _lower)
	_aura_light.light_color = _aura_color
	_aura_light.light_energy = 3.0 * e
	_mat.emission = _aura_color * 0.8 * e
	_mote_mat.albedo_color = Color(_aura_color.r, _aura_color.g, _aura_color.b, clampf(e * 1.4, 0.0, 1.0))
	if is_inside_tree():
		_motes.emitting = e > 0.05


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg := Vector3.ZERO) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.position = pos
	m.rotation_degrees = rot_deg
	parent.add_child(m)


## 칼 하나: 손잡이, 코등이, 날. 그리고 변형될 때만 드러나는 가시와 갈고리.
func _build_weapons() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.85, 0.85, 0.85)
	steel.metallic = 0.6
	steel.roughness = 0.3
	var grip := StandardMaterial3D.new()
	grip.albedo_color = Color(0.15, 0.14, 0.13)
	grip.roughness = 0.9

	_blade_root = Node3D.new()
	_arm.add_child(_blade_root)
	_box(_blade_root, Vector3(0.05, 0.05, 0.25), Vector3(0, 0, -0.125), grip)
	_box(_blade_root, Vector3(0.24, 0.04, 0.04), Vector3(0, 0, -0.26), steel)

	_blade = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.04, 0.07, 1.0)
	_blade.mesh = bm
	_blade.material_override = steel
	_blade_root.add_child(_blade)

	var sm := BoxMesh.new()
	sm.size = Vector3(0.025, 0.14, 0.05)
	for i in SPIKE_COUNT:
		var sp := MeshInstance3D.new()
		sp.mesh = sm
		sp.material_override = steel
		sp.rotation_degrees = Vector3(-35, 0, 0)
		_blade_root.add_child(sp)
		_spikes.append(sp)

	_hook = Node3D.new()
	_blade_root.add_child(_hook)
	_box(_hook, Vector3(0.03, 0.07, 0.4), Vector3(0.12, 0, 0.12), steel, Vector3(0, -55, 0))
	_box(_hook, Vector3(0.03, 0.06, 0.28), Vector3(0.3, 0, 0.32), steel, Vector3(0, -15, 0))
	_apply_form()


## 버릇이 바뀌면 칼이 변한다. 빛과 함께, 천천히 자라나고 돋아난다.
func set_weapon(kind: int) -> void:
	weapon = kind


## 라운드 시작: 변형 과정 없이 지금 모습으로.
func snap_weapon() -> void:
	_len = FORM_LEN[weapon]
	_spike_amt = FORM_SPIKES[weapon]
	_thick = FORM_THICK[weapon]
	_hook_amt = FORM_HOOK[weapon]
	_apply_form()


func _morph(delta: float) -> void:
	var k := 1.0 - exp(-MORPH_RATE * delta)
	_len = lerpf(_len, FORM_LEN[weapon], k)
	_spike_amt = lerpf(_spike_amt, FORM_SPIKES[weapon], k)
	_thick = lerpf(_thick, FORM_THICK[weapon], k)
	_hook_amt = lerpf(_hook_amt, FORM_HOOK[weapon], k)
	_apply_form()


func _apply_form() -> void:
	var blade_len := _len - BLADE_START
	_blade.scale = Vector3(_thick, _thick, blade_len)
	_blade.position = Vector3(0, 0, -BLADE_START - blade_len / 2.0)
	for i in SPIKE_COUNT:
		var f := (float(i) + 0.8) / float(SPIKE_COUNT)
		var sp := _spikes[i]
		sp.position = Vector3(0, 0.05 * _thick, -BLADE_START - blade_len * f)
		sp.scale = Vector3(1.0, maxf(_spike_amt, 0.001), 1.0)
		sp.visible = _spike_amt > 0.02
	_hook.position = Vector3(0, 0, -_len)
	_hook.scale = Vector3.ONE * maxf(_hook_amt, 0.001)
	_hook.visible = _hook_amt > 0.02
	# 보이는 만큼 닿는다.
	reach = _len * 0.87 + 0.35 + 0.15 * _hook_amt


func _update_trail(delta: float, cutting: bool) -> void:
	if not is_inside_tree():
		return
	var root_pt: Vector3 = _blade_root.global_transform * Vector3(0.0, 0.0, -0.35)
	var tip_pt: Vector3 = _blade_root.global_transform * Vector3(0.0, 0.0, -_len)
	if cutting:
		_trail_fade = 1.0
		_trail_pts.append([root_pt, tip_pt])
		if _trail_pts.size() > TRAIL_LEN:
			_trail_pts.pop_front()
	else:
		_trail_fade = move_toward(_trail_fade, 0.0, delta / 0.2)
		if _trail_fade <= 0.0:
			_trail_pts.clear()
	_trail_mesh.clear_surfaces()
	if _trail_pts.size() < 2:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := _trail_pts.size()
	for i in n:
		var a := float(i) / float(n - 1)   # 오래된 쪽 0 → 최근 1
		var c := Color(0.9, 0.9, 0.95, 0.35 * a * a * _trail_fade)
		_trail_mesh.surface_set_color(Color(c.r, c.g, c.b, 0.0))
		_trail_mesh.surface_add_vertex(_trail_pts[i][0])
		_trail_mesh.surface_set_color(c)
		_trail_mesh.surface_add_vertex(_trail_pts[i][1])
	_trail_mesh.surface_end()
