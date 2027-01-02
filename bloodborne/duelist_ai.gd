extends Node
## 상대의 머리. 세 버릇을 오가고, 바뀌기 전에 몸으로 증표를 보인다.
## 나와 같은 몸, 같은 규칙을 쓴다. 보고 반응하기 때문에 속기도 한다.

const F = preload("res://fighter.gd")

## 그의 기분이 드러나는 순간. 말할지 말지는 듣는 쪽이 정한다.
signal mood(kind: String)

enum T { RUSH, WAIT, FEINT }
const NAMES := ["Rush", "Wait", "Feint"]
# 서두름: 달아오른 빨강 / 기다림: 꺼지지 않는 잉걸불의 주황 / 속임: 의뭉스러운 보라
# 버릇마다 칼이 변한다. 서두름: 가시가 돋는다 / 기다림: 길고 두꺼워진다 / 속임: 칼끝이 휜다
const WEAPONS := [F.Weapon.SPIKED, F.Weapon.LONG, F.Weapon.HOOKED]
const AURA := [Color(0.95, 0.12, 0.08), Color(1.0, 0.5, 0.1), Color(0.62, 0.25, 1.0)]

const TELL_LEAD := 1.6   # 증표가 보이고 실제로 바뀌기까지의 틈
const PHASE_MIN := 6.0
const PHASE_MAX := 11.0

var me = null
var foe = null
var temperament: int = T.WAIT
var pending: int = -1
var last_read := ""   # 디버그: 마지막 페인트에 속았는지
var last_feint_at := -10.0   # 마지막으로 칼을 거둔 때 (초)

# 관계. 1: 적  2: 낯익음  3: 놀이
var stage := 1
var foe_lowered := false     # 내가 칼을 내렸다
var lowered := false         # 그가 칼을 내렸다
var _lower_wait := 0.0
var _hold := 0.0             # 시작 전에 기다리는 시간

# 박자. 붙었다가, 떨어져서 잰다. 싸움의 대부분은 재는 시간이다.
var _calm := 0.0             # 거리를 재는 시간. 이 동안은 먼저 칼을 들지 않는다.
var _burst := 0              # 이번에 붙어서 몇 번 휘두를 것인가
var _circle := 1.0           # 도는 방향
var _ambush := false
var _probe_in := 0.0
var _seen_my_state := -1
var _surge := 0.0            # 갑자기 확 들어오는 시간. 버릇과 상관없이 몰아친다.
var _landed := false         # 이번에 붙어서 벤 적이 있다

# 발. 거리를 자로 잰 듯 맞추지 않는다. 서 있다가, 마음먹고 옮긴다.
enum Press { NONE, HOLD, GIVE, CIRCLE }
var _seen_d := 5.0           # 그가 보고 있는 거리. 실제보다 한 박자 늦다.
var _press: int = Press.NONE # 내가 밀고 들어올 때 그가 고른 대응
var _press_t := 0.0
var _closing := false        # 벌어진 거리를 좁히러 걸어 들어오는 중
var _pace := 0.4             # 도는 걸음의 빠르기. 0이면 서 있다.
var _pace_in := 0.0
var _retreat := false        # 붙었다 빠지는 중: 틈이 나면 크게 물러선다

var _switch_in := 0.0
var _tell_in := 0.0
var _cooldown := 0.0
var _seen_foe_state := -1
var _strafe := 0.0
var _strafe_in := 0.0

# 상대의 움직임을 보고 정한 반응. 보는 데도 시간이 걸린다.
var _reaction := -1.0
var _reaction_act: int = F.Act.NONE
var _reaction_dir := Vector2.ZERO
var _foe_cancelled := false

# 내 페인트: 휘두르다 거둘 시점.
var _own_cancel := -1.0
var _own_cancel_act: int = F.Act.NONE

# 발: 들어가는 척 빠지기.
var _footwork_in := 0.0
var _step_back_in := -1.0


func start() -> void:
	temperament = randi() % 3
	pending = -1
	_apply_tell(temperament)
	_switch_in = randf_range(PHASE_MIN, PHASE_MAX)
	_cooldown = randf_range(0.8, 1.4)
	_reaction = -1.0
	_own_cancel = -1.0
	_step_back_in = -1.0
	_footwork_in = randf_range(0.8, 2.0)
	_seen_foe_state = -1
	_strafe_in = 0.0
	lowered = false
	_lower_wait = 0.0
	me.lower = 0.0
	# 처음엔 서로 잰다.
	_seen_my_state = -1
	_surge = 0.0
	_landed = false
	_seen_d = me.flat_dist()
	_press = Press.NONE
	_press_t = 0.0
	_closing = false
	_retreat = false
	if randf() < 0.2:
		# 인사도 없이 들어온다.
		_settle(randf_range(0.3, 0.9))
		_ambush = true
	else:
		_settle(randf_range(2.5, 6.0))
		_ambush = false
	# 낯익으면, 내가 자세를 잡을 때까지 기다린다.
	var holds: Array[float] = [0.0, 0.0, 2.0, 3.5]
	_hold = holds[stage]


## 물러나서 다시 잰다. 붙어 있다가 빠지는 거라면, 걸어 나가지 않고 한 번에 물러선다.
func _settle(seconds: float, withdraw := false) -> void:
	_calm = seconds
	_retreat = withdraw
	if withdraw:
		_press = Press.GIVE
		_press_t = 1.4
	_surge = 0.0
	_circle = 1.0 if randf() < 0.5 else -1.0
	_probe_in = randf_range(1.0, 2.0)
	var bursts: Array[int] = [randi_range(2, 3), 1, randi_range(1, 2)]
	_burst = bursts[temperament]


## 내 몸을 본다: 휘두를 만큼 휘둘렀거나, 주고받았으면 물러난다.
func _watch_self() -> void:
	var s: int = me.state
	if s == _seen_my_state:
		return
	_seen_my_state = s
	var rest: Array[float] = [1.6, 3.2, 2.4]
	if s in [F.State.RECOVER, F.State.JAB_RECOVER]:
		_burst -= 1
		if _burst <= 0:
			# 빠진다. 벴으면 웃는다.
			_settle(rest[temperament] + randf_range(0.0, 2.5), true)
			if _landed:
				mood.emit("laugh")
			_landed = false
	elif s in [F.State.HURT, F.State.STAGGER]:
		_settle(rest[temperament] + randf_range(0.5, 1.5), true)


## 재는 동안: 사거리 밖에 선다. 발을 붙이고 있다가, 필요할 때만 옮긴다.
## 내가 밀고 들어가면 미끄러지듯 물러나지 않는다: 버티거나, 한 발 빼거나, 옆으로 돌아 나간다.
func _measure(delta: float) -> void:
	var d: float = me.flat_dist()
	var want: float = foe.reach + 0.8
	if _retreat and me.can_act():
		_retreat = false
		if d < foe.reach + 0.3:
			me.act(F.Act.BACKSTEP)
			return
	# 보는 데에도 시간이 걸린다.
	_seen_d = lerpf(_seen_d, d, 1.0 - exp(-5.0 * delta))
	var err := _seen_d - want

	# 도는 걸음: 걷다가, 서다가.
	_pace_in -= delta
	if _pace_in <= 0.0:
		_pace_in = randf_range(1.2, 3.2)
		var paces: Array[float] = [0.0, 0.0, 0.3, 0.45, 0.55]
		_pace = paces[randi() % paces.size()]
	var side := _circle * _pace
	var forward := 0.0

	_press_t -= delta
	if err > 0.55:
		_closing = true
	if _closing:
		# 멀어졌다. 걸어 들어간다. 다 왔으면 선다.
		forward = 0.6
		if err < 0.1:
			_closing = false
	elif err < -0.45:
		if _press == Press.NONE or _press_t <= 0.0:
			# 밀고 들어온다. 어떻게 받을지 한 번 정하고, 한동안 그대로 간다.
			var hold_p: Array[float] = [0.35, 0.5, 0.15]
			var give_p: Array[float] = [0.2, 0.25, 0.3]
			var r := randf()
			if r < hold_p[temperament]:
				_press = Press.HOLD
			elif r < hold_p[temperament] + give_p[temperament]:
				_press = Press.GIVE
				_step_back_in = randf_range(0.05, 0.2)
			else:
				_press = Press.CIRCLE
				if randf() < 0.5:
					_circle = -_circle
			_press_t = randf_range(0.9, 1.6)
		match _press:
			Press.HOLD:
				# 버틴다. 칼이 닿는 데까지 들어오면 받아친다.
				side = 0.0
				if d < me.reach - 0.15 and me.can_act():
					if randf() < 0.5:
						_press = Press.NONE
						_charge()
						return
					# 받아치지 않을 거면 한 발 빼고 다시 잰다.
					_press = Press.GIVE
					_press_t = randf_range(0.8, 1.4)
					_step_back_in = 0.0
			Press.GIVE:
				# 한 발 뺀다. 걸음은 느리다.
				forward = -0.5
			Press.CIRCLE:
				# 옆으로 돌아 나간다.
				side = _circle * 0.95
				forward = -0.25
	else:
		_press = Press.NONE
	me.move_input = Vector2(side, forward)

	if _step_back_in >= 0.0:
		_step_back_in -= delta
		if _step_back_in < 0.0:
			me.act(F.Act.STEP, Vector2(0.0, -1.0))
		return
	_probe_in -= delta
	if _probe_in > 0.0 or not me.can_act():
		return
	_probe_in = randf_range(1.2, 2.6)
	# 간을 보다가, 예고 없이 확 들어온다.
	var surge_p: Array[float] = [0.2, 0.07, 0.14]
	if randf() < surge_p[temperament]:
		_charge()
		return
	if randf() < 0.3:
		mood.emit("measure")
	var r2 := randf()
	if r2 < 0.35:
		# 들어오는 척, 나간다.
		if me.act(F.Act.STEP, Vector2(0.0, 1.0)):
			_step_back_in = randf_range(0.15, 0.3)
	elif r2 < 0.55:
		me.act(F.Act.STEP, Vector2(_circle, 0.0))
	elif r2 < 0.7:
		_circle = -_circle
	elif r2 < 0.85 and temperament == T.FEINT and d < me.reach + 0.6:
		# 속임: 멀리서 칼을 들었다 거둔다. 내가 움찔하는지 본다.
		if me.act(F.Act.ATTACK):
			_own_cancel = randf_range(0.08, F.CANCEL_WINDOW - 0.03)
			_own_cancel_act = F.Act.NONE


## 확 들어온다. 두세 번 휘두르고 빠진다.
func _charge() -> void:
	_calm = 0.0
	_surge = 3.0
	_burst = randi_range(2, 3)
	_cooldown = 0.0
	_footwork_in = 0.0


## 배신당했다: 곧바로, 차갑게.
func enrage() -> void:
	stage = 1
	_calm = 0.0
	_burst = 3
	_raise()
	_hold = 0.0
	temperament = T.RUSH
	pending = -1
	_apply_tell(T.RUSH)
	_cooldown = 0.0


func _raise() -> void:
	lowered = false
	_lower_wait = 0.0
	me.lower = 0.0


## 내가 칼을 내리면, 그도 한참 보다가 내린다. 낯익을 땐 반쯤만.
func _lowering(delta: float) -> bool:
	if stage >= 2 and foe_lowered:
		_lower_wait += delta
		if not lowered and _lower_wait > 1.2:
			lowered = true
			me.lower = 0.5 if stage == 2 else 1.0
	elif lowered:
		_raise()
	if not lowered:
		return false
	# 내가 칼을 들면, 그도 곧바로 든다.
	if foe.state in [F.State.WINDUP, F.State.JAB_WINDUP]:
		_raise()
		return false
	var d: float = me.flat_dist()
	var strafe := 0.35 if stage >= 3 else 0.0   # 놀이: 둘이 원을 그리며 걷는다
	# 칼을 내린 사이: 다가와도 굳이 물러서지 않는다. 너무 멀어지면 몇 걸음 따라온다.
	var gap := d - 3.2
	var forward := 0.0
	if gap > 0.8:
		forward = clampf(gap * 0.6, 0.0, 0.7)
	elif d < 1.6:
		forward = -0.4
	me.move_input = Vector2(strafe, forward)
	return true


## 증표는 몸과 숨에만 있다.
func _apply_tell(t: int) -> void:
	me.tell_lean = 1.0 if t == T.RUSH else 0.0
	me.tell_tip_down = 1.0 if t == T.WAIT else 0.0
	me.tell_tilt = 1.0 if t == T.FEINT else 0.0   # 속임: 고개를 갸웃
	var rates: Array[float] = [0.9, 0.22, 0.45]
	me.tell_breath_rate = rates[t]
	me.show_aura(AURA[t])
	me.set_weapon(WEAPONS[t])


func _process(delta: float) -> void:
	if me == null or foe == null:
		return
	if me.is_dead() or foe.is_dead():
		me.move_input = Vector2.ZERO
		return
	# 맞는 순간의 멈춤. 머리도 멈춘다.
	if me.freeze > 0.0:
		return
	if _hold > 0.0:
		_hold -= delta
		me.move_input = Vector2.ZERO
		if foe.move_input.length() > 0.1 or not foe.can_act():
			_hold = 0.0
		return
	if _lowering(delta):
		return
	_update_phase(delta)
	_cooldown -= delta
	_watch_foe(delta)
	_watch_self()
	_own_feint(delta)
	# 적일 때 칼을 내리는 자는 재지 않고 벤다.
	if _calm > 0.0 and not (stage == 1 and foe_lowered):
		_calm -= delta
		_measure(delta)
		if _calm <= 0.0 and _ambush:
			_ambush = false
			_charge()
		return
	_surge -= delta
	_footwork(delta)
	_steer(delta)
	_maybe_attack()


func _update_phase(delta: float) -> void:
	if pending == -1:
		_switch_in -= delta
		if _switch_in <= 0.0:
			pending = (temperament + 1 + randi() % 2) % 3
			_tell_in = TELL_LEAD
			_apply_tell(pending)
	else:
		_tell_in -= delta
		if _tell_in <= 0.0:
			temperament = pending
			pending = -1
			_switch_in = randf_range(PHASE_MIN, PHASE_MAX)


func _watch_foe(delta: float) -> void:
	var s: int = foe.state
	if s != _seen_foe_state:
		if _seen_foe_state == F.State.WINDUP and s != F.State.ACTIVE:
			_foe_cancelled = true
		_seen_foe_state = s
		_on_foe_state(s)
	if _reaction >= 0.0:
		_reaction -= delta
		if _reaction < 0.0:
			_do_reaction()


func _schedule(a: int, delay: float, dir: Vector2 = Vector2.ZERO) -> void:
	_reaction_act = a
	_reaction = delay
	_reaction_dir = dir


func _on_foe_state(s: int) -> void:
	var d: float = me.flat_dist()
	if _calm > 0.0 and s in [F.State.WINDUP, F.State.JAB_WINDUP] and d <= foe.reach + 0.8:
		mood.emit("rushed")
		if randf() < 0.65:
			_charge()
	if s == F.State.JAB_WINDUP:
		var jab_parry: Array[float] = [0.05, 0.25, 0.15]
		if d <= foe.reach and randf() < jab_parry[temperament]:
			_schedule(F.Act.PARRY, randf_range(0.06, 0.14))
		return
	if s == F.State.WINDUP:
		_foe_cancelled = false
		# 칼이 올라가는 걸 보고 잽으로 끊는다. 기다림이 제일 잘한다.
		var interrupt_p: Array[float] = [0.1, 0.3, 0.15]
		if d <= me.reach - F.JAB_SHORT and randf() < interrupt_p[temperament]:
			_schedule(F.Act.JAB, randf_range(0.08, 0.16))
			return
		if d > foe.reach + 0.6:
			return
		# 칼이 올라가는 걸 보고 무엇을 할지 정한다. 흘리기, 물러서기, 옆으로 한 발.
		# 서두름: 막지 않고 맞받아친다 / 기다림: 벽처럼 흘린다 / 속임: 몸으로 피한다
		var parry_p: Array[float] = [0.2, 0.75, 0.3]
		var back_p: Array[float] = [0.05, 0.15, 0.25]
		var slip_p: Array[float] = [0.05, 0.05, 0.35]
		var r := randf()
		var t := temperament
		if r < parry_p[t]:
			_schedule(F.Act.PARRY, randf_range(0.2, 0.4))
		elif r < parry_p[t] + back_p[t]:
			_schedule(F.Act.BACKSTEP, randf_range(0.12, 0.3))
		elif r < parry_p[t] + back_p[t] + slip_p[t]:
			var side := 1.0 if randf() < 0.5 else -1.0
			if randf() < 0.5:
				_schedule(F.Act.STEP, randf_range(0.22, 0.32), Vector2(side, 0.0))
			else:
				# 옆으로 크게 빠진다. 칼끝이 그를 놓친다.
				_schedule(F.Act.DASH, randf_range(0.2, 0.32), Vector2(side, 0.0))
	elif s == F.State.HURT:
		# 벴다. 대개는 물러나서 일어서길 기다린다. 가끔은 놓아주지 않는다.
		_landed = true
		if randf() < 0.75:
			_settle(randf_range(2.0, 4.0), true)
			mood.emit("laugh")
			_landed = false
	elif s in [F.State.RECOVER, F.State.PARRY_RECOVER, F.State.STAGGER]:
		var punish_p: Array[float] = [0.8, 0.95, 0.85]
		if randf() < punish_p[temperament]:
			_schedule(F.Act.ATTACK, randf_range(0.1, 0.22))


func _do_reaction() -> void:
	if _reaction_act == F.Act.ATTACK:
		if me.flat_dist() <= me.reach + 0.2:
			me.act(F.Act.ATTACK)
		return
	# 칼은 이미 지나갔다. 막을 것이 없다.
	if foe.state in [F.State.ACTIVE, F.State.RECOVER]:
		return
	# 상대가 칼을 거뒀다. 알아채면 멈추고, 못 알아채면 속는다.
	if _foe_cancelled:
		var see_through: Array[float] = [0.05, 0.7, 0.4]
		if randf() < see_through[temperament]:
			last_read = "saw through it"
			return
		last_read = "fooled"
	me.act(_reaction_act, _reaction_dir)


## 속이는 버릇: 휘두르다 앞부분에서 거둔다.
func _own_feint(delta: float) -> void:
	if _own_cancel < 0.0:
		return
	_own_cancel -= delta
	if _own_cancel < 0.0:
		me.cancel_into(_own_cancel_act)
		last_feint_at = Time.get_ticks_msec() / 1000.0
		if _own_cancel_act == F.Act.PARRY:
			# 거두고 곧바로 흘리기: 반격하러 들어오는 칼을 받는다.
			_schedule(F.Act.PARRY, F.CANCEL_RECOVER + 0.02)


func _footwork(delta: float) -> void:
	if _step_back_in >= 0.0:
		_step_back_in -= delta
		if _step_back_in < 0.0:
			me.act(F.Act.STEP, Vector2(0.0, -1.0))
		return
	_footwork_in -= delta
	if _footwork_in > 0.0:
		return
	if not me.can_act():
		_footwork_in = 0.1
		return
	var d: float = me.flat_dist()
	if _surge > 0.0:
		_footwork_in = randf_range(0.25, 0.5)
		if d > me.reach + 0.8:
			var side := 0.0 if randf() < 0.5 else (0.75 if randf() < 0.5 else -0.75)
			me.act(F.Act.DASH, Vector2(side, 1.0))
		elif d > me.reach - 0.4:
			me.act(F.Act.STEP, Vector2(0.0, 1.0))
		return
	match temperament:
		T.RUSH:
			# 쉬지 않고 파고든다.
			_footwork_in = randf_range(0.3, 0.7)
			if d > me.reach + 1.0:
				# 곧장, 또는 비스듬히 돌아 들어온다.
				var side := 0.0 if randf() < 0.55 else (0.75 if randf() < 0.5 else -0.75)
				me.act(F.Act.DASH, Vector2(side, 1.0))
			elif d > me.reach - 0.4:
				me.act(F.Act.STEP, Vector2(0.0, 1.0))
		T.WAIT:
			# 발을 거의 떼지 않는다. 가끔 옆으로 반 발, 각을 고친다.
			_footwork_in = randf_range(1.5, 3.5)
			if randf() < 0.4:
				me.act(F.Act.STEP, Vector2(1.0 if randf() < 0.5 else -1.0, 0.0))
		T.FEINT:
			# 쉴 새 없이 들락날락, 좌우로.
			_footwork_in = randf_range(0.35, 0.9)
			var r := randf()
			if r < 0.5 and d > me.reach - 0.3:
				if me.act(F.Act.STEP, Vector2(0.0, 1.0)):
					_step_back_in = randf_range(0.1, 0.22)
			elif r < 0.7:
				me.act(F.Act.STEP, Vector2(1.0 if randf() < 0.5 else -1.0, 0.0))
			elif r < 0.85:
				me.act(F.Act.DASH, Vector2(1.0 if randf() < 0.5 else -1.0, 0.0))


func _steer(delta: float) -> void:
	var d: float = me.flat_dist()
	# 서두름: 코앞 / 기다림: 사거리 밖에서 버틴다 / 속임: 사거리 끝
	var desired: Array[float] = [me.reach - 0.6, foe.reach + 0.6, me.reach - 0.05]
	var want: float = desired[temperament]
	# 적일 때 칼을 내리는 건 죽는 법이다.
	if (stage == 1 and foe_lowered) or _surge > 0.0:
		want = me.reach - 0.5
	# 붙어서 싸울 때도 자로 잰 듯 맞추지 않는다. 조금 가깝거나 먼 건 그냥 둔다.
	var err := d - want
	var forward := 0.0
	if err > 0.2:
		forward = clampf(err * 2.0, 0.0, 1.0)
	elif err < -0.35:
		forward = clampf(err * 1.2, -0.6, 0.0)
	_strafe_in -= delta
	if _strafe_in <= 0.0:
		var amount: Array[float] = [0.15, 0.0, 0.6]
		_strafe = (1.0 if randf() < 0.5 else -1.0) * amount[temperament]
		_strafe_in = randf_range(1.0, 2.5)
	me.move_input = Vector2(_strafe, forward)


func _maybe_attack() -> void:
	if _cooldown > 0.0 or not me.can_act():
		return
	if me.flat_dist() > me.reach:
		return
	if stage == 1 and foe_lowered:
		me.act(F.Act.ATTACK)
		_cooldown = 0.4
		return
	if _surge > 0.0 and temperament != T.RUSH:
		me.act(F.Act.JAB if randf() < 0.35 else F.Act.ATTACK)
		_cooldown = randf_range(0.3, 0.6)
		return
	match temperament:
		T.RUSH:
			# 몰아친다. 잽과 베기를 섞어서, 헛쳐도 곧바로 또.
			me.act(F.Act.JAB if randf() < 0.4 else F.Act.ATTACK)
			_cooldown = randf_range(0.3, 0.6)
		T.WAIT:
			# 먼저 들어오는 자를 벤다. 그 외에는 칼을 들지 않는다.
			if foe.can_act() and randf() < 0.6:
				me.act(F.Act.ATTACK)
			_cooldown = 0.25
		T.FEINT:
			if randf() < 0.25:
				me.act(F.Act.JAB)
				_cooldown = randf_range(0.3, 0.6)
			elif me.act(F.Act.ATTACK) and randf() < 0.8:
				_own_cancel = randf_range(0.05, F.CANCEL_WINDOW - 0.03)
				# 칼만 거두기(그 틈을 노린다) / 거두고 흘리기 / 거두고 물러서기
				var r := randf()
				if r < 0.5:
					_own_cancel_act = F.Act.NONE
				elif r < 0.8:
					_own_cancel_act = F.Act.PARRY
				else:
					_own_cancel_act = F.Act.BACKSTEP
				_cooldown = randf_range(0.3, 0.6)
			else:
				_cooldown = randf_range(0.6, 1.2)


func debug_text() -> String:
	var s: String = NAMES[temperament]
	if pending != -1:
		s += " → " + NAMES[pending] + " (%.1f)" % _tell_in
	if _calm > 0.0:
		s += " · measuring %.1f" % _calm
	elif _surge > 0.0:
		s += " · charging"
	return s
