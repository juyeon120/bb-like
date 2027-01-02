extends Node3D
## 결투자 하나. 여기는 규칙과 박자다. 몸은 body.gd, 칼은 sword.gd가 그린다.

signal died
signal hurt
signal was_parried
signal cut              # 칼에 베였다 (죽든 살든)
signal swing_started    # 칼이 내려오기 시작했다
signal jab_started      # 잽을 그었다
signal flinched         # 잽에 맞았다 (멈추지는 않는다)
signal parry_whiffed    # 허공을 흘렸다 = 속았거나 헛짚었다

const Body = preload("res://body.gd")

enum State { IDLE, WINDUP, ACTIVE, RECOVER, JAB_WINDUP, JAB_ACTIVE, JAB_RECOVER, PARRY, PARRY_RECOVER, BACKSTEP, STEP, DASH, CANCEL, STAGGER, HURT, DEAD }
enum Act { NONE, ATTACK, JAB, PARRY, BACKSTEP, STEP, DASH }
enum Cut { FLAT, DOWN, RISE }   # 가로로 긋기, 비스듬히 내려베기, 올려베기

# 무기. 보이는 만큼 닿는다.
# 칼은 하나. 버릇에 따라 그 칼이 변한다. 바꿔 드는 게 아니다.
enum Weapon { PLAIN, SPIKED, LONG, HOOKED }
const FORM_LEN := [2.0, 2.0, 2.5, 2.05]       # 몸 가운데에서 칼끝까지 (팔을 뻗었을 때)
const FORM_SPIKES := [0.0, 1.0, 0.0, 0.0]     # 서두름: 날을 따라 가시가 돋는다
const FORM_THICK := [1.0, 1.0, 1.45, 1.0]     # 기다림: 날이 길고 두꺼워진다
const FORM_HOOK := [0.0, 0.0, 0.0, 1.0]       # 속임: 칼끝이 갈고리처럼 휜다
const HAND_OUT := 0.7                         # 벨 때 손이 몸에서 나가 있는 거리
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

# 잽: 빠르고 짧게 긋는다. 조금 깎는다. 맞으면 들던 칼이 끊기고 잠깐 공격을 못 한다. 몸은 멈추지 않는다.
const JAB_WINDUP := 0.2
const JAB_AIM_LOCK := 0.1
const JAB_BACK := 0.11           # 여기까지 젖히고, 이후 긋는다.
const JAB_ACTIVE := 0.08
const JAB_RECOVER := 0.28
const JAB_SHORT := 0.3           # 잽은 칼끝까지 다 뻗지 않는다. 이만큼 짧다.
const JAB_DAMAGE := 10.0
const LUNGE := 0.5               # 베기는 몸이 실려 들어간다.
const JAB_LUNGE := 0.25
const HIT_LOCK := 0.3            # 맞는 동안은 칼을 못 든다. 움직이고 막는 건 된다.
const MAX_HP := 100.0
const JAB_STAGGER := 0.4         # 잽을 흘려당하면 짧게 휘청인다.
const MOVE_SPEED := 2.6          # 앞으로 걷는 빠르기.
const SIDE_SPEED := 2.3
const BACK_SPEED := 1.75         # 뒤로는 느리다. 걸어서 물러나는 자는 따라잡힌다.
const WALK_ACCEL := 22.0         # 몸에는 무게가 있다. 걸음은 곧바로 서지도, 곧바로 나가지도 않는다.
const REACH := 1.9               # 두 사람 중심 사이 거리가 이 안이면 칼이 닿는다.
const BODY_RADIUS := 0.4
const ARENA_RADIUS := 5.6
const BUFFER_TIME := 0.15
const HURT_TIME := 0.5           # 베였지만 살아남았을 때 밀려나는 시간.
const HURT_PUSH := 1.4

# 이어 치기: 앞의 칼이 끝난 자리에서 다음 칼이 나온다. 그래서 같은 키를 눌러도 칼길이 다르다.
const COMBO_GAP := 0.55          # 이 안에 다시 치면 이어진다.

# 숨: 얕게 베인 건 숨을 고르면 돌아온다. 깊게 베인 건 돌아오지 않는다. 내가 베면 조금 되찾는다.
const REGEN_DELAY := 2.5
const REGEN_RATE := 5.0
const RALLY_JAB := 5.0
const RALLY_CUT := 12.0

# 맞는 순간 둘 다 멈춘다. 벤 칼은 몸에 걸리고, 맞은 몸은 떤다.
const STOP_JAB := 0.075
const STOP_CUT := 0.14
const STOP_KILL := 0.24
const STOP_CLASH := 0.085

# 칼의 자세: [베는 면의 기울기°, 팔의 각°, 손목의 각°, 팔을 뻗은 길이, 두 손]
const GUARD := [-12.0, -38.0, 62.0, 0.4, 1.0]
const LOW_GUARD := [-12.0, -46.0, 8.0, 0.42, 1.0]
const LOWERED := [-55.0, -72.0, 6.0, 0.46, 0.0]
const P_PARRY := [55.0, 25.0, 58.0, 0.42, 1.0]
const P_PARRY_END := [35.0, 5.0, 60.0, 0.4, 1.0]
const P_STAGGER := [-70.0, 55.0, 35.0, 0.5, 0.0]
const P_HURT := [-45.0, -45.0, -25.0, 0.45, 0.0]
const P_DEAD := [-75.0, -75.0, -5.0, 0.5, 0.0]

var state: int = State.IDLE
var state_time := 0.0
var opponent = null
var move_input := Vector2.ZERO   # x: 오른쪽으로 돌기, y: 상대 쪽으로
var _aim_dir := Vector3.FORWARD
var _step_dir := Vector2.ZERO
var _parry_caught := false
var color := Color(0.6, 0.6, 0.6)
var look := "warrior"         # 생김새 (body.gd의 LOOKS)
var reach := REACH               # 지금 든 칼이 닿는 거리. 보이는 길이를 따른다.
var weapon: int = Weapon.PLAIN
var hp := MAX_HP
var cap := MAX_HP                # 깊은 상처가 남긴 한계. 숨을 골라도 여기까지만 돌아온다.
var heavy_damage := 34.0         # 베기 한 번. 실험 중.
var freeze := 0.0                # 맞는 순간의 멈춤
var _shiver := 0.0               # 멈춘 동안 몸이 떠는 크기
var _since_hurt := 99.0
var _jolt := 0.0                 # 잽에 맞아 밀리는 힘
var _hit_lock := 0.0             # 맞은 직후: 공격할 수 없는 시간
var _flash := 0.0                # 맞는 순간 몸이 희게 번쩍인다. 어둠 속에서도 맞았다는 걸 안다.
var _walk := Vector2.ZERO        # 지금 걷는 속도 (x: 옆, y: 앞)
var _prev_pos := Vector3.ZERO
var _vel := Vector3.ZERO

# 지금 휘두르는 칼.
var cut_kind: int = Cut.DOWN
var cut_side := 1.0              # 칼이 출발하는 쪽: +1 오른쪽, -1 왼쪽
var _cut_tilt := 35.0
var _side := 0                   # 앞의 칼이 끝난 쪽. 0이면 자세로 돌아와 있다.
var _chain := 0                  # 이어 친 횟수
var _since_swing := 99.0
var _from: Array = GUARD.duplicate()
var _cur: Array = GUARD.duplicate()
# 마지막으로 나를 벤 칼이 지나간 방향과, 그 칼이 그린 면.
var cut_dir := Vector3.DOWN
var cut_normal := Vector3.RIGHT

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

var _rig = null              # 몸
var _pivot: Node3D
var _stagger_time := STAGGER_TIME
var _len := 2.0
var _spike_amt := 0.0
var _thick := 1.0
var _hook_amt := 0.0
var _swing_sounded := false
var _pose_lean := 0.0
var _pose_twist := 0.0
var _pose_dip := 0.0

# 칼이 지나간 자리: 칼날 뿌리와 끝이 남긴 궤적.
const TRAIL_LEN := 9
var _trail: MeshInstance3D
var _trail_mesh: ImmediateMesh
var _trail_pts: Array = []   # [뿌리, 끝] 쌍
var _trail_fade := 0.0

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
	_rig = Body.new()
	add_child(_rig)
	_rig.build(look)
	_pivot = _rig.pivot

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
	add_child(_aura_light)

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
	add_child(_motes)
	_apply_form()


## 버릇이 바뀔 때: 그 색의 빛이 몸에서 번져 나온다.
func show_aura(c: Color) -> void:
	_aura_color = c
	_aura_on = true
	_aura_burst = 1.0


func reset_at(p: Vector3) -> void:
	position = p
	_prev_pos = p
	_vel = Vector3.ZERO
	_walk = Vector2.ZERO
	_enter(State.IDLE)
	move_input = Vector2.ZERO
	_buffer_time = 0.0
	_fall = 0.0
	hp = MAX_HP
	cap = MAX_HP
	freeze = 0.0
	_since_hurt = 99.0
	_jolt = 0.0
	_hit_lock = 0.0
	_flash = 0.0
	_side = 0
	_chain = 0
	_since_swing = 99.0
	_lean = tell_lean
	_tip_down = tell_tip_down
	_tilt = tell_tilt
	_breath_rate = tell_breath_rate
	snap_weapon()
	lower = 0.0
	_lower = 0.0
	_cur = _guard()
	_from = _cur.duplicate()
	if opponent != null:
		_face()
	_rig.fall = 0.0
	_rig.sword.clean()
	_rig.snap(_xf())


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
		_begin_cut(true)
		_enter(State.WINDUP)
	elif a == Act.JAB:
		_aim_dir = _fwd()
		_begin_cut(false)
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


## 다음 칼길을 정한다. 앞의 칼이 왼쪽에서 끝났으면 왼쪽에서 나온다.
## 잽: 가로로, 되받아 가로로, 세 번째는 올려벤다. 베기: 어깨에서 비스듬히 내려벤다.
func _begin_cut(heavy: bool) -> void:
	if _since_swing > COMBO_GAP:
		_chain = 0
		_side = 0
	cut_side = float(_side) if _side != 0 else 1.0
	if heavy:
		cut_kind = Cut.DOWN
		var tilts: Array[float] = [35.0, 44.0, 27.0]
		_cut_tilt = tilts[mini(_chain, 2)]
	elif _chain % 3 == 2:
		cut_kind = Cut.RISE
		_cut_tilt = 42.0
	else:
		cut_kind = Cut.FLAT
		_cut_tilt = 80.0 if _chain == 0 else 72.0
	_side = int(-cut_side)
	_chain += 1
	_since_swing = 0.0
	_from = _cur.duplicate()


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
	_side = 0
	_chain = 0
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


## 지금 내 칼이 지나가는 방향 (세계 좌표).
func blade_travel() -> Vector3:
	var local := Basis(Vector3.BACK, deg_to_rad(_plane_tilt())) * Vector3(0.0, 1.0 if cut_kind == Cut.RISE else -1.0, 0.0)
	return Basis(Vector3.UP, rotation.y) * local


## 지금 내 칼이 그리는 면의 법선 (세계 좌표).
func blade_plane() -> Vector3:
	return Basis(Vector3.UP, rotation.y) * (Basis(Vector3.BACK, deg_to_rad(_plane_tilt())) * Vector3.RIGHT)


func _plane_tilt() -> float:
	return (_cut_tilt if cut_kind == Cut.RISE else -_cut_tilt) * cut_side


## 베였다. 누가 벴는지 알면 그 칼이 지나간 쪽으로 몸이 꺾인다.
func take_hit(from = null) -> void:
	if state == State.DEAD:
		return
	hp -= heavy_damage
	cap = maxf(cap - heavy_damage, 0.0)
	_since_hurt = 0.0
	_flash = 1.0
	_chain = 0
	_side = 0
	_note_cut(from, 1.5)
	var stop := STOP_CUT
	if hp <= 0.0:
		stop = STOP_KILL
		die()
	else:
		_enter(State.HURT)
		hurt.emit()
	_stop(stop, 1.0)
	if from != null:
		from._stop(stop, 0.0)
		from._rally(RALLY_CUT)
		from._rig.sword.bloody(0.45)
	cut.emit()


## 잽에 맞았다: 몸이 꺾이고 조금 깎인다. 들던 칼은 끊긴다.
## 굳지는 않는다. 곧바로 움직이고 막을 수 있다. 공격만 잠깐 못 한다.
func take_jab(from = null) -> void:
	if state == State.DEAD:
		return
	hp -= JAB_DAMAGE
	_since_hurt = 0.0
	_jolt = 1.0
	_flash = 0.75
	_hit_lock = HIT_LOCK
	_chain = 0
	_side = 0
	_note_cut(from, 1.0)
	if state == State.WINDUP or state == State.JAB_WINDUP:
		_enter(State.IDLE)
	var stop := STOP_JAB
	if hp <= 0.0:
		stop = STOP_KILL
	_stop(stop, 0.7)
	if from != null:
		from._stop(stop, 0.0)
		from._rally(RALLY_JAB)
		from._rig.sword.bloody(0.2)
	flinched.emit()
	if hp <= 0.0:
		die()
		cut.emit()


func _note_cut(from, power: float) -> void:
	if from != null:
		cut_dir = from.blade_travel()
		cut_normal = from.blade_plane()
	else:
		var away := -_fwd() if opponent != null else Vector3.BACK
		cut_dir = (away * 0.4 + Vector3.DOWN).normalized()
		cut_normal = away.cross(Vector3.UP).normalized()
	var right := Basis(Vector3.UP, rotation.y).x
	var side := signf(cut_dir.dot(right))
	if side == 0.0:
		side = 1.0
	_rig.hit(side, power, clampf(-cut_dir.y, -1.0, 1.0))


func _stop(seconds: float, shiver: float) -> void:
	freeze = maxf(freeze, seconds)
	_shiver = shiver


## 내가 베면, 얕게 베였던 만큼은 조금 되찾는다.
func _rally(amount: float) -> void:
	if state != State.DEAD:
		hp = minf(hp + amount, cap)


func flat_dist() -> float:
	var d: Vector3 = opponent.position - position
	return Vector2(d.x, d.z).length()


func _enter(s: int) -> void:
	state = s
	state_time = 0.0


func _xf() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rotation.y), position)


func _process(delta: float) -> void:
	if opponent == null:
		return
	if freeze > 0.0:
		# 멈춘 순간. 맞은 몸만 떤다.
		freeze -= delta
		if _shiver > 0.0:
			_rig.shudder(0.028 * _shiver)
		_light(delta)
		return
	if state == State.DEAD:
		_vel = Vector3.ZERO
		_pose(delta)
		return

	state_time += delta
	_hit_lock = maxf(_hit_lock - delta, 0.0)
	_since_hurt += delta
	if _since_hurt > REGEN_DELAY and hp < cap:
		hp = minf(hp + REGEN_RATE * delta, cap)
	if state in [State.WINDUP, State.ACTIVE, State.RECOVER, State.JAB_WINDUP, State.JAB_ACTIVE, State.JAB_RECOVER]:
		_since_swing = 0.0
	else:
		_since_swing += delta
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
	if delta > 0.0:
		_vel = (position - _prev_pos) / delta
	_prev_pos = position
	_pose(delta)


func _strike() -> void:
	if opponent.is_dead():
		return
	# 칼은 고정된 방향으로 내려온다. 그 선에서 벗어나 있으면 빗나간다.
	if not _in_line(reach):
		return
	if opponent.state == State.PARRY:
		_clash(STAGGER_TIME)
		return
	opponent.take_hit(self)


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
		_clash(JAB_STAGGER)
		return
	opponent.take_jab(self)


## 흘려졌다: 칼과 칼이 걸린 채 둘 다 잠깐 멈추고, 나는 휘청인다.
func _clash(stagger: float) -> void:
	opponent._parry_caught = true
	_stagger_time = stagger
	_side = 0
	_chain = 0
	_enter(State.STAGGER)
	_stop(STOP_CLASH, 0.35)
	opponent._stop(STOP_CLASH, 0.0)
	was_parried.emit()


func wounded() -> float:
	return clampf(1.0 - cap / MAX_HP, 0.0, 1.0)


func _fwd() -> Vector3:
	var d: Vector3 = opponent.position - position
	d.y = 0.0
	if d.length() < 0.001:
		return Vector3.FORWARD
	return d.normalized()


func _move(delta: float) -> void:
	var fwd := _fwd()
	var right := fwd.cross(Vector3.UP)
	# 걷기: 앞으로는 빠르고 뒤로는 느리다. 멈추는 데에도 한 걸음이 든다.
	var want := Vector2.ZERO
	if state == State.IDLE:
		var m := move_input.limit_length(1.0)
		want = Vector2(m.x * SIDE_SPEED, m.y * (MOVE_SPEED if m.y >= 0.0 else BACK_SPEED))
	_walk = _walk.move_toward(want, WALK_ACCEL * (1.0 if state == State.IDLE else 2.5) * delta)
	var v := fwd * _walk.y + right * _walk.x
	if state == State.BACKSTEP:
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
	v -= fwd * _jolt * 3.0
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


static func _mix(a: Array, b: Array, t: float) -> Array:
	var out := []
	for i in 5:
		out.append(lerpf(a[i], b[i], t))
	return out


## 지금의 기본 자세: 칼끝을 상대에게, 기다릴 땐 낮게, 칼을 내리면 바닥으로.
func _guard() -> Array:
	return _mix(_mix(GUARD, LOW_GUARD, _tip_down), LOWERED, _lower)


## 지금 휘두르는 칼의 세 자리: 젖힌 곳, 닿는 곳, 지나간 끝.
func _cut_poses() -> Array:
	var tilt := _plane_tilt()
	match cut_kind:
		Cut.DOWN:
			return [[tilt, 118.0, 30.0, 0.34, 1.0], [tilt, 4.0, -4.0, 0.58, 1.0], [tilt, -58.0, -18.0, 0.5, 1.0]]
		Cut.RISE:
			return [[tilt, -72.0, -12.0, 0.42, 1.0], [tilt, -6.0, 6.0, 0.6, 1.0], [tilt, 82.0, 22.0, 0.48, 1.0]]
	return [[tilt, 78.0, 14.0, 0.4, 0.25], [tilt, 6.0, -4.0, 0.6, 0.0], [tilt, -62.0, -12.0, 0.5, 0.0]]


func _pose(delta: float) -> void:
	var k := 1.0 - exp(-4.0 * delta)
	_lean = lerpf(_lean, tell_lean, k)
	_tip_down = lerpf(_tip_down, tell_tip_down, k)
	_tilt = lerpf(_tilt, tell_tilt, k)
	_breath_rate = lerpf(_breath_rate, tell_breath_rate, k)

	# 상처는 숨에 남는다.
	var rate := _breath_rate * (1.0 + 1.6 * wounded())
	_breath_phase += delta * rate * TAU
	_lower = lerpf(_lower, lower, 1.0 - exp(-2.5 * delta))

	var guard := _guard()
	var target := guard
	var swinging := false
	var lean_extra := 0.0
	var twist := 0.0
	var dip := 0.0
	var s := cut_side
	# 몸통: 젖힐 때 칼 쪽으로 감기고, 벨 때 풀리며 실린다. 잽은 작게.
	var body_amt := 1.0 if cut_kind != Cut.FLAT else 0.7
	var rise := cut_kind == Cut.RISE
	match state:
		State.WINDUP, State.JAB_WINDUP:
			var cp := _cut_poses()
			var split := RAISE_END if state == State.WINDUP else JAB_BACK
			var total := WINDUP_TIME if state == State.WINDUP else JAB_WINDUP
			if state_time < split:
				var t := ease(clampf(state_time / split, 0.0, 1.0), 0.45)
				target = _mix(_from, cp[0], t)
				twist = -0.45 * s * t
				lean_extra = (-0.14 if rise else 0.12) * t
				dip = (0.1 if rise else 0.0) * t
			else:
				var t := ease(clampf((state_time - split) / (total - split), 0.0, 1.0), 2.2)
				target = _mix(cp[0], cp[1], t)
				# 손목은 늦게 풀린다. 칼이 팔을 뒤따라오다 닿는 순간 따라잡는다.
				target[2] = lerpf(cp[0][2], cp[1][2], ease(t, 1.7))
				twist = lerpf(-0.45, 0.15, t) * s
				lean_extra = lerpf(-0.14 if rise else 0.12, -0.18, t)
				dip = lerpf(0.1 if rise else 0.0, 0.07, t)
			swinging = true
		State.ACTIVE, State.JAB_ACTIVE:
			var cp := _cut_poses()
			var total := ACTIVE_TIME if state == State.ACTIVE else JAB_ACTIVE
			var t := ease(clampf(state_time / total, 0.0, 1.0), 0.5)
			target = _mix(cp[1], cp[2], t)
			twist = lerpf(0.15, 0.42, t) * s
			lean_extra = lerpf(-0.18, 0.05 if rise else -0.3, t)
			dip = lerpf(0.07, 0.0 if rise else 0.12, t)
			swinging = true
		State.RECOVER, State.JAB_RECOVER:
			var cp := _cut_poses()
			var total := RECOVER_TIME if state == State.RECOVER else JAB_RECOVER
			var t := ease(clampf(state_time / total, 0.0, 1.0), -2.0)
			target = _mix(cp[2], guard, t)
			twist = lerpf(0.42, 0.0, t) * s
			lean_extra = lerpf(0.05 if rise else -0.3, 0.0, t)
			dip = lerpf(0.0 if rise else 0.12, 0.0, t)
			swinging = true
		State.PARRY:
			target = P_PARRY
			dip = 0.05
		State.PARRY_RECOVER:
			target = P_PARRY_END
		State.STAGGER:
			target = P_STAGGER
			lean_extra = 0.25
			twist = -0.3
		State.HURT:
			# 칼 든 팔이 풀리고 몸이 젖혀진다. 그리고 천천히 돌아온다.
			var t := clampf(state_time / HURT_TIME, 0.0, 1.0)
			target = _mix(P_HURT, guard, ease(t, 3.0))
			lean_extra = lerpf(0.38, 0.1, ease(t, 0.4))
			dip = 0.1 * (1.0 - t)
		State.DASH:
			lean_extra = -0.32 * maxf(_step_dir.y, 0.3)
			dip = 0.08
		State.STEP:
			dip = 0.04
		State.BACKSTEP:
			lean_extra = -0.1
			dip = 0.08
		State.DEAD:
			target = P_DEAD
	if swinging:
		twist *= body_amt
		lean_extra *= body_amt

	var sk := 1.0 - exp(-30.0 * delta)
	if swinging:
		# 휘두르는 동안은 곡선 그대로. 늦춰 따라가지 않는다.
		_cur = target.duplicate()
		_pose_lean = lean_extra
		_pose_twist = twist
		_pose_dip = dip
	else:
		_cur = _mix(_cur, target, sk)
		_pose_lean = lerpf(_pose_lean, lean_extra, sk)
		_pose_twist = lerpf(_pose_twist, twist, sk)
		_pose_dip = lerpf(_pose_dip, dip, sk)

	_jolt = move_toward(_jolt, 0.0, delta * 6.0)
	if state == State.DEAD:
		_fall = move_toward(_fall, 1.0, delta * 1.25)
	_rig.pose = _cur
	# 서두르면 앞으로 쏠린다. 상처는 자세에도 남는다: 한쪽으로 기운다.
	_rig.lean = -0.3 * _lean + _pose_lean
	_rig.twist = _pose_twist
	_rig.dip = _pose_dip + 0.05 * _lean
	_rig.roll = 0.22 * wounded()
	_rig.head_tilt = _tilt
	_rig.breath = sin(_breath_phase)
	_rig.fall = _fall
	_rig.update(delta, _xf(), _vel, state == State.DEAD)
	_light(delta)

	if state == State.WINDUP and state_time >= RAISE_END and not _swing_sounded:
		_swing_sounded = true
		swing_started.emit()
	var cutting: bool = state == State.ACTIVE or state == State.JAB_ACTIVE \
		or (state == State.WINDUP and state_time >= RAISE_END) or (state == State.JAB_WINDUP and state_time >= JAB_BACK)
	_update_trail(delta, cutting)


## 버릇의 빛과, 맞는 순간의 번쩍임.
func _light(delta: float) -> void:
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
	if freeze <= 0.0:
		_flash = move_toward(_flash, 0.0, delta * 6.0)
	_rig.glow(_aura_color * 0.45 * e, Color(1.0, 0.95, 0.9) * (0.3 * _flash * _flash))
	_mote_mat.albedo_color = Color(_aura_color.r, _aura_color.g, _aura_color.b, clampf(e * 1.4, 0.0, 1.0))
	if is_inside_tree():
		_motes.emitting = e > 0.05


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
	_rig.sword.set_form(_len - HAND_OUT, _thick, _spike_amt, _hook_amt)
	# 보이는 만큼 닿는다.
	reach = _len * 0.87 + 0.35 + 0.15 * _hook_amt


func _update_trail(delta: float, cutting: bool) -> void:
	if not is_inside_tree():
		return
	var sword_xf: Transform3D = _xf() * _rig.sword.transform
	var tip_len: float = _rig.sword.tip_len
	var root_pt: Vector3 = sword_xf * Vector3(0.0, 0.0, -0.78 * tip_len)
	var tip_pt: Vector3 = sword_xf * Vector3(0.0, 0.0, -tip_len)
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
		var c := Color(0.8, 0.84, 0.95, 0.16 * a * a * _trail_fade)
		_trail_mesh.surface_set_color(Color(c.r, c.g, c.b, 0.0))
		_trail_mesh.surface_add_vertex(_trail_pts[i][0])
		_trail_mesh.surface_set_color(c)
		_trail_mesh.surface_add_vertex(_trail_pts[i][1])
	_trail_mesh.surface_end()
