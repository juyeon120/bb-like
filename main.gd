extends Node3D
## 회색 상자 결투. 룰이 재미있는지만 본다.
##
## 이동 WASD (톡 치면 반 발, 누르면 걷기, 같은 방향 두 번이면 그쪽으로 대시, S 두 번이면 물러서기) / 잽 J·왼클릭 / 베기 K·오른클릭 / 흘리기 Q / 물러서기 Space·L
## 페인트: 베기 누르고 곧바로 흘리기(칼만 거둔다) 또는 물러서기(거두며 물러선다)
## R 다시, F1 상대의 속(디버그), Esc 끝
## P 일시정지 (개발용). 켜자마자, 그리고 창에서 벗어나면 저절로 멈춘다.
## 1 / 2 / 3: 베기 몇 번에 쓰러지는지 (실험용). 잽은 조금씩 깎는다.
## 관계 (개발용): F5 처음부터, F6 몇 밤 건너뛰기, F7 오랜만에 온 척
## 가만히 있으면 칼끝이 내려간다. 둘 다 칼을 내린 채 시간이 흐르면, 아무도 죽지 않고 끝난다.

const Fighter = preload("res://fighter.gd")
const DuelistAI = preload("res://duelist_ai.gd")
const Bond = preload("res://bond.gd")
const Stage = preload("res://stage.gd")
const STEPS := [
	["move_forward", Vector2(0, 1)],
	["move_back", Vector2(0, -1)],
	["move_left", Vector2(-1, 0)],
	["move_right", Vector2(1, 0)],
]

var player = null
var enemy = null
var ai = null
var cam: Camera3D
var bell: AudioStreamPlayer
var clang: AudioStreamPlayer
var cut_sound: AudioStreamPlayer
var whoosh: AudioStreamPlayer
var swing_sound: AudioStreamPlayer
var jab_sound: AudioStreamPlayer
var flinch_sound: AudioStreamPlayer
var debug_label: Label
var _round_over := false
var _round_id := 0
var _pause_label: Label

var bond = null
var _dogs: Array[Node3D] = []
var stage = null
var _blood: CPUParticles3D
var _blood_small: CPUParticles3D
var _sparks: CPUParticles3D
var _fov_kick := 0.0
var rain_sound: AudioStreamPlayer
var _since_combat := 0.0       # 마지막으로 칼을 쓴 뒤 흐른 시간
var _player_lowered := false
var _peace_t := 0.0
var _treachery := false        # 칼을 내린 그에게 칼을 들었다
var _spare_watch := false
var _spare_ok := false
var _spared := 0.0

# 상대의 한마디. 드물게, 짧게, 영어로. 자막만 (목소리는 나중에 녹음으로).
# 버릇 순서: 서두름, 기다림, 속임. 빈 칸은 침묵.
const LINES := {
	"fooled": [[], [], ["Heh.", "Heh heh."]],          # 내가 상대 페인트에 속았을 때
	"parried": [["Again."], ["Patience."], ["Hm."]],  # 상대가 내 칼을 흘려냈을 때
	"backing": [["Stand still."], [], []],             # 내가 자꾸 물러설 때
	"idle": [["Come on."], [], ["Well?"]],             # 내가 한참 가만히 있을 때
	"wounded": [["Ha. Good."], ["...Good."], ["Oh?"]], # 상대가 베였지만 살아남았을 때
	"measure": [["Well?", "Hm."], ["Hm...", "..."], ["Well...", "Hm..."]],          # 거리를 재며 간을 볼 때
	"laugh": [["Ha!", "Hahaha."], ["Heh."], ["Hahaha.", "Heh heh."]],              # 나를 베고 빠질 때
	"rushed": [["Woah.", "Oh!"], ["Woah...", "Hm."], ["Woah.", "Oh?"]],            # 재는 중에 내가 먼저 들어갈 때
}
var _subtitle: Label
var _talkative := false        # 이번 판에 말을 할 상대인가
var _clock := 0.0              # 멈추지 않은 시간
var _last_line_at := -100.0
var _sub_tween: Tween
var _backsteps: Array[float] = []
var _idle_time := 0.0
var _last_tap := {}
var hits_to_kill := 3

# 체력: 가는 선 하나씩. 숫자도 이름도 없다. 나는 왼쪽 위, 그는 아래 가운데.
var _hp_bars := []    # [fighter, fill, chip, holder, width]
var _note: Label
var _note_id := 0

# 종탑 위에 매달린 종. 이기면 흔들리며 울리고, 지면 말없이 매달려 있다.
const BELL_POS := Vector3(0.0, 5.2, 0.0)
var _bell_node: Node3D
var _bell_swing_t := -1.0
var _look_up_t := -1.0   # 종을 올려다보는 중 (이겨도, 져도)
var _shake := 0.0
var _look_from := Vector3.ZERO
var _death_text: Label
var _fade: ColorRect
var _tweens: Array[Tween] = []


func _ready() -> void:
	# 멈춰 있어도 이 노드는 깨어 있어 P를 받는다. 결투자와 상대의 머리는 멈춘다.
	process_mode = Node.PROCESS_MODE_ALWAYS
	randomize()
	_setup_input()
	_build_world()

	player = Fighter.new()
	player.color = Color(0.2, 0.2, 0.22)
	add_child(player)
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	enemy = Fighter.new()
	enemy.color = Color(0.1, 0.1, 0.11)
	add_child(enemy)
	enemy.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.opponent = enemy
	enemy.opponent = player
	player.died.connect(_on_died.bind(player))
	enemy.died.connect(_on_died.bind(enemy))
	player.was_parried.connect(_on_parried)
	enemy.was_parried.connect(_on_parried)
	player.cut.connect(_on_cut.bind(player))
	enemy.cut.connect(_on_cut.bind(enemy))
	player.parry_whiffed.connect(_on_parry_whiffed)
	player.parry_whiffed.connect(_on_player_parry_whiffed)
	player.was_parried.connect(_say.bind("parried"))
	enemy.hurt.connect(_say.bind("wounded"))
	enemy.parry_whiffed.connect(_on_parry_whiffed)
	player.hurt.connect(_on_hurt)
	enemy.hurt.connect(_on_hurt)

	ai = DuelistAI.new()
	ai.me = enemy
	ai.foe = player
	add_child(ai)
	ai.process_mode = Node.PROCESS_MODE_PAUSABLE
	ai.mood.connect(_say)

	cam = Camera3D.new()
	cam.fov = 60.0
	add_child(cam)

	bell = AudioStreamPlayer.new()
	bell.stream = _tone(196.0, [[0.5, 0.6, 5.0], [1.0, 1.0, 4.0], [1.19, 0.5, 2.8], [1.5, 0.4, 2.0], [2.0, 0.35, 1.5], [2.74, 0.25, 0.9]], 7.5, 0.22)
	add_child(bell)
	clang = AudioStreamPlayer.new()
	clang.stream = _tone(1150.0, [[1.0, 1.0, 0.09], [1.47, 0.7, 0.07], [2.09, 0.5, 0.05], [2.76, 0.4, 0.04], [3.9, 0.3, 0.03]], 0.5, 0.3)
	add_child(clang)
	cut_sound = AudioStreamPlayer.new()
	cut_sound.stream = _cut_stream()
	add_child(cut_sound)
	whoosh = AudioStreamPlayer.new()
	whoosh.stream = _whoosh_stream()
	add_child(whoosh)
	swing_sound = AudioStreamPlayer.new()
	swing_sound.stream = _swing_stream()
	swing_sound.max_polyphony = 2
	add_child(swing_sound)
	jab_sound = AudioStreamPlayer.new()
	jab_sound.stream = swing_sound.stream
	jab_sound.pitch_scale = 1.9
	jab_sound.volume_db = -4.0
	add_child(jab_sound)
	flinch_sound = AudioStreamPlayer.new()
	flinch_sound.stream = cut_sound.stream
	flinch_sound.pitch_scale = 1.6
	flinch_sound.volume_db = -8.0
	add_child(flinch_sound)
	player.swing_started.connect(_on_swing.bind(player))
	player.jab_started.connect(_on_jab)
	enemy.jab_started.connect(_on_jab)
	player.flinched.connect(_on_flinched.bind(player))
	enemy.flinched.connect(_on_flinched.bind(enemy))
	enemy.swing_started.connect(_on_swing.bind(enemy))

	var layer := CanvasLayer.new()
	add_child(layer)
	debug_label = Label.new()
	debug_label.position = Vector2(16, 12)
	debug_label.visible = false
	layer.add_child(debug_label)

	_death_text = Label.new()
	_death_text.text = "종은 울리지 않았다."
	_death_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_death_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Batang", "BatangChe", "Gungsuh", "Noto Serif CJK KR", "serif"])
	_death_text.add_theme_font_override("font", serif)
	_death_text.add_theme_font_size_override("font_size", 34)
	_death_text.add_theme_color_override("font_color", Color(0.82, 0.8, 0.75))
	_death_text.modulate.a = 0.0
	layer.add_child(_death_text)

	_fade = ColorRect.new()
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	_note = Label.new()
	_note.position = Vector2(16, 680)
	layer.add_child(_note)
	_subtitle = Label.new()
	_subtitle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_subtitle.offset_top = 560.0
	_subtitle.offset_bottom = -44.0
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_override("font", serif)
	_subtitle.add_theme_font_size_override("font_size", 22)
	_subtitle.add_theme_color_override("font_color", Color(0.85, 0.83, 0.78))
	_subtitle.modulate.a = 0.0
	layer.add_child(_subtitle)

	_hp_bars.append(_make_bar(layer, player, Vector2(40, 34), 240.0))
	_hp_bars.append(_make_bar(layer, enemy, Vector2(640 - 260, 690), 520.0))

	_pause_label = Label.new()
	_pause_label.text = "멈춤 · P"
	_pause_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_pause_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pause_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	layer.add_child(_pause_label)

	bond = Bond.new()
	bond.load_from_disk()
	enemy.cut.connect(_check_betrayal)
	enemy.flinched.connect(_check_betrayal)

	_reset_round()
	_set_paused(true)


func _setup_input() -> void:
	_bind("move_forward", [KEY_W, KEY_UP])
	_bind("move_back", [KEY_S, KEY_DOWN])
	_bind("move_left", [KEY_A, KEY_LEFT])
	_bind("move_right", [KEY_D, KEY_RIGHT])
	_bind("jab", [KEY_J], MOUSE_BUTTON_LEFT)
	_bind("attack", [KEY_K], MOUSE_BUTTON_RIGHT)
	_bind("parry", [KEY_Q])
	_bind("backstep", [KEY_SPACE])
	_bind("restart", [KEY_R])
	_bind("debug", [KEY_F1])
	_bind("quit", [KEY_ESCAPE])
	_bind("pause", [KEY_P])
	_bind("lives_1", [KEY_1])
	_bind("lives_2", [KEY_2])
	_bind("lives_3", [KEY_3])
	_bind("bond_reset", [KEY_F5])
	_bind("bond_skip", [KEY_F6])
	_bind("bond_late", [KEY_F7])


func _bind(action: String, keys: Array, mouse_button: int = -1) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	if mouse_button != -1:
		var m := InputEventMouseButton.new()
		m.button_index = mouse_button
		InputMap.action_add_event(action, m)


func _build_world() -> void:
	stage = Stage.new()
	add_child(stage)
	stage.process_mode = Node.PROCESS_MODE_PAUSABLE
	_bell_node = stage.bell_pivot
	_dogs = stage.dogs

	_blood = _make_burst(54, Vector2(0.022, 0.2), Color(0.27, 0.01, 0.01, 0.95), false, 2.5, 8.0, 0.55)
	_blood_small = _make_burst(12, Vector2(0.018, 0.12), Color(0.27, 0.01, 0.01, 0.9), false, 1.5, 4.5, 0.4)
	_sparks = _make_burst(20, Vector2(0.012, 0.16), Color(1.0, 0.93, 0.8, 1.0), true, 2.5, 7.0, 0.22)

	rain_sound = AudioStreamPlayer.new()
	rain_sound.stream = _rain_stream()
	rain_sound.volume_db = -23.0
	add_child(rain_sound)
	rain_sound.play()


## 한 번에 터져 나오는 알갱이들: 피, 불꽃.
func _make_burst(amount: int, size: Vector2, color: Color, additive: bool, v_min: float, v_max: float, life: float) -> CPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	# 날아가는 쪽으로 길게 늘어진 방울.
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.albedo_texture = Stage.soft_dot()
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = mat
	var p := CPUParticles3D.new()
	p.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	p.mesh = quad
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = false
	p.spread = 28.0
	p.gravity = Vector3(0.0, -13.0, 0.0)
	p.initial_velocity_min = v_min
	p.initial_velocity_max = v_max
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.6
	add_child(p)
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	return p


func _burst(p: CPUParticles3D, at: Vector3, dir: Vector3) -> void:
	p.position = at
	p.direction = dir
	p.restart()
	p.emitting = true



func _process(delta: float) -> void:
	if Input.is_action_just_pressed("pause"):
		_set_paused(not get_tree().paused)
	if get_tree().paused:
		if Input.is_action_just_pressed("quit"):
			get_tree().quit()
		return
	_clock += delta
	player.move_input = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	if not _round_over:
		for step in STEPS:
			if Input.is_action_just_pressed(step[0]):
				var now := Time.get_ticks_msec() / 1000.0
				if now - float(_last_tap.get(step[0], -10.0)) < 0.25:
					_last_tap[step[0]] = -10.0
					if step[0] == "move_back":
						player.request(Fighter.Act.BACKSTEP)
					else:
						player.request(Fighter.Act.DASH, step[1])
					_since_combat = 0.0
				else:
					player.request(Fighter.Act.STEP, step[1])
					_last_tap[step[0]] = now
		for act in ["jab", "attack", "parry", "backstep"]:
			if Input.is_action_just_pressed(act):
				_since_combat = 0.0
		if Input.is_action_just_pressed("jab"):
			player.request(Fighter.Act.JAB)
		if Input.is_action_just_pressed("attack"):
			player.request(Fighter.Act.ATTACK)
		if Input.is_action_just_pressed("parry"):
			player.request(Fighter.Act.PARRY)
		if Input.is_action_just_pressed("backstep"):
			player.request(Fighter.Act.BACKSTEP)
			_note_backstep()
		if player.move_input.length() > 0.1 or not player.can_act():
			_idle_time = 0.0
		else:
			_idle_time += delta
			if _idle_time > 6.0:
				_idle_time = -1000.0
				if not ai.lowered:
					_say("idle")
		_update_bond(delta)
	_update_bars(delta)
	if Input.is_action_just_pressed("restart"):
		_reset_round()
	if Input.is_action_just_pressed("debug"):
		debug_label.visible = not debug_label.visible
	if Input.is_action_just_pressed("quit"):
		get_tree().quit()
	for n in [1, 2, 3]:
		if Input.is_action_just_pressed("lives_%d" % n):
			hits_to_kill = n
			_announce_lives()
	if Input.is_action_just_pressed("bond_reset"):
		bond.reset()
		_reset_round()
		_show_note("관계: 처음부터")
	if Input.is_action_just_pressed("bond_skip"):
		bond.nights += 3
		bond.add_trust(3.0)
		_reset_round()
		_show_note("관계: " + bond.debug_text())
	if Input.is_action_just_pressed("bond_late"):
		bond.late = true
		_reset_round()
		_show_note("오랜만에 온 척")
	if _look_up_t >= 0.0:
		_look_up_t += delta
	_shake = move_toward(_shake, 0.0, delta * 0.25)
	_fov_kick = move_toward(_fov_kick, 0.0, delta * 4.5)
	cam.fov = 60.0 - 2.6 * _fov_kick
	if _bell_swing_t >= 0.0:
		_bell_swing_t += delta
		_bell_node.rotation.z = 0.22 * sin(_bell_swing_t * 2.6) * exp(-_bell_swing_t * 0.5)
		if _bell_swing_t > 10.0:
			_bell_swing_t = -1.0
			_bell_node.rotation.z = 0.0
	if debug_label.visible:
		debug_label.text = "상대: %s\n거리: %.2f / 닿는 거리 나 %.2f · 상대 %.2f\n체력: 나 %d · 상대 %d (베기 %d번)\n페인트: %s\n%s\n칼을 내림: 나 %s · 상대 %s" % [ai.debug_text(), player.flat_dist(), player.reach, enemy.reach, int(player.hp), int(enemy.hp), hits_to_kill, ai.last_read, bond.debug_text(), _player_lowered, ai.lowered]
	_update_camera(delta, false)


func _update_camera(delta: float, snap: bool) -> void:
	var p: Vector3 = player.position
	var e: Vector3 = enemy.position
	var dir := e - p
	dir.y = 0.0
	if dir.length() < 0.01:
		dir = Vector3.FORWARD
	dir = dir.normalized()
	var right := dir.cross(Vector3.UP)
	# 왼쪽 어깨 너머, 조금 높이: 상대의 오른손 칼이 내 몸에 가리지 않는다.
	var want := p - dir * 3.6 - right * 1.3 + Vector3.UP * 2.8
	var look := _duel_look()
	if _look_up_t >= 0.0:
		# 고개를 들어, 울리는 종을 본다.
		var t := ease(clampf(_look_up_t / 1.8, 0.0, 1.0), -2.2)
		look = _look_from.lerp(BELL_POS + Vector3(0.0, -0.7, 0.0), t)
		want += (Vector3.UP * 0.3 - dir * 0.6) * t
	var k := 1.0 if snap else 1.0 - exp(-6.0 * delta)
	cam.position = cam.position.lerp(want, k)
	if _shake > 0.0:
		cam.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake
	cam.look_at(look, Vector3.UP)


func _duel_look() -> Vector3:
	var p: Vector3 = player.position
	var e: Vector3 = enemy.position
	return p.lerp(e, 0.78) + Vector3.UP * 0.9


func _hit_stop(scale: float, seconds: float) -> void:
	Engine.time_scale = scale
	await get_tree().create_timer(seconds, true, false, true).timeout
	Engine.time_scale = 1.0


## 베이는 소리. 죽든 살든 난다. 죽으면 이 소리 뒤로 정적.
func _on_cut(who) -> void:
	cut_sound.play()
	var dir: Vector3 = who.position - who.opponent.position
	dir.y = 0.0
	dir = dir.normalized()
	# 칼이 지나간 쪽으로 튄다. 바닥에 남는다.
	_burst(_blood, who.position + Vector3.UP * 1.15, (dir + Vector3.UP * 0.45).normalized())
	stage.stain(who.position, dir, 5)
	_shake = maxf(_shake, 0.05)
	_fov_kick = 1.0


## 칼이 내려온다: 무거운 바람 소리. 긴 무기일수록 낮다.
func _on_swing(who) -> void:
	var pitch: Array[float] = [1.0, 1.1, 0.8, 0.95]
	swing_sound.pitch_scale = pitch[who.weapon]
	swing_sound.play()


## 상대가 말한다. 짧게, 띄엄띄엄. 거의 말이 없는 밤도 있다.
func _say(trigger: String) -> void:
	if _round_over or _clock - _last_line_at < 7.0:
		return
	var pool: Array = LINES[trigger][ai.temperament]
	# 말이 많은 밤이 있고, 거의 없는 밤이 있다.
	if pool.is_empty() or randf() > (0.6 if _talkative else 0.15):
		return
	_show_line(pool[randi() % pool.size()])


## 관계에서 나오는 말. 우연이 아니다. 그래도 한 판에 한 번.
func _say_line(text: String) -> void:
	if _round_over:
		return
	_show_line(text)


func _show_line(text: String) -> void:
	_last_line_at = _clock
	_subtitle.text = text
	if _sub_tween != null and _sub_tween.is_valid():
		_sub_tween.kill()
	_subtitle.modulate.a = 0.0
	var t := _tween()
	_sub_tween = t
	t.tween_property(_subtitle, "modulate:a", 1.0, 0.5)
	t.tween_interval(3.5)
	t.tween_property(_subtitle, "modulate:a", 0.0, 1.0)


## 칼을 내렸는가, 그가 따라 내렸는가, 휘청이는 그를 살려 뒀는가.
func _update_bond(delta: float) -> void:
	if not player.can_act() and player.state != Fighter.State.STEP:
		_since_combat = 0.0
	_since_combat += delta
	_player_lowered = _since_combat > 2.5
	player.lower = 1.0 if _player_lowered else 0.0
	ai.foe_lowered = _player_lowered

	# 칼을 내린 그에게 칼을 들었다.
	if player.state in [Fighter.State.WINDUP, Fighter.State.JAB_WINDUP] and ai.lowered:
		_treachery = true
	elif player.state in [Fighter.State.IDLE, Fighter.State.STEP]:
		_treachery = false

	# 흘려내서 휘청이는 그를, 베지 않았다.
	if enemy.state == Fighter.State.STAGGER:
		if not _spare_watch:
			_spare_watch = true
			_spare_ok = true
		if player.state in [Fighter.State.WINDUP, Fighter.State.JAB_WINDUP]:
			_spare_ok = false
	elif _spare_watch:
		_spare_watch = false
		if _spare_ok and not enemy.is_dead() and _spared < 1.0:
			_spared += 0.5
			bond.add_trust(0.5)

	# 둘 다 칼을 내린 채로.
	if _player_lowered and ai.lowered:
		_peace_t += delta
		if _peace_t > 4.0:
			_peaceful_end()
	else:
		_peace_t = 0.0


func _check_betrayal() -> void:
	if not _treachery:
		return
	_treachery = false
	bond.betray()
	if not enemy.is_dead():
		ai.enrage()


## 아무도 죽지 않고 끝난다. 종은 울리지 않는다. 빗소리만.
func _peaceful_end() -> void:
	if bond.stage() >= 3 and bond.trust >= 8.0 and randf() < 0.5:
		_say_line("Same time tomorrow.")
	_round_over = true
	bond.add_trust(1.5)
	bond.end_night()
	var id := _round_id
	await get_tree().create_timer(3.5, false).timeout
	if id != _round_id:
		return
	var fade := _tween()
	fade.tween_property(_fade, "color:a", 1.0, 1.5)
	await fade.finished
	if id == _round_id:
		_reset_round()


## 내가 허공을 흘렸다. 방금 상대가 칼을 거뒀다면, 속은 것이다.
func _on_player_parry_whiffed() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - ai.last_feint_at < 0.7:
		_say("fooled")


func _note_backstep() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_backsteps.append(now)
	while not _backsteps.is_empty() and now - _backsteps[0] > 4.0:
		_backsteps.pop_front()
	if _backsteps.size() >= 3:
		_say("backing")


func _on_jab() -> void:
	jab_sound.play()


## 잽에 맞았다: 짧고 둔한 소리, 아주 짧은 멈춤.
func _on_flinched(who) -> void:
	flinch_sound.play()
	var dir: Vector3 = who.position - who.opponent.position
	dir.y = 0.0
	dir = dir.normalized()
	_burst(_blood_small, who.position + Vector3.UP * 1.2, (dir + Vector3.UP * 0.3).normalized())
	_shake = maxf(_shake, 0.015)
	_fov_kick = maxf(_fov_kick, 0.35)
	_hit_stop(0.1, 0.045)


## 허공을 흘렸을 때: 칼이 바람만 가르는 소리.
func _on_parry_whiffed() -> void:
	whoosh.play()


func _on_parried() -> void:
	clang.play()
	# 칼과 칼이 만난 자리에서 불꽃이 튄다.
	var mid: Vector3 = player.position.lerp(enemy.position, 0.5) + Vector3.UP * 1.25
	_burst(_sparks, mid, Vector3.UP)
	_shake = maxf(_shake, 0.03)
	_fov_kick = maxf(_fov_kick, 0.6)
	_hit_stop(0.05, 0.09)


func _on_hurt() -> void:
	_hit_stop(0.03, 0.11)


func _announce_lives() -> void:
	_reset_round()
	_show_note("베기 %d번에 쓰러진다" % hits_to_kill)


func _show_note(text: String) -> void:
	_note_id += 1
	var id := _note_id
	_note.text = text
	await get_tree().create_timer(1.5, false).timeout
	if id == _note_id:
		_note.text = ""


func _on_died(who) -> void:
	if _round_over:
		return
	_round_over = true
	bond.end_night()
	if who == player:
		_subtitle.modulate.a = 0.0
	var id := _round_id
	await _hit_stop(0.05, 0.15)
	if who == enemy:
		_player_victory(id)
	else:
		_player_death(id)


func _set_paused(on: bool) -> void:
	get_tree().paused = on
	_pause_label.visible = on


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _pause_label != null:
		_set_paused(true)


func _tween() -> Tween:
	var t := create_tween()
	t.set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_tweens.append(t)
	return t


## 상대가 쓰러졌을 때: 잠깐의 정적, 고개를 들면 종이 흔들리며 울린다.
func _player_victory(id: int) -> void:
	await get_tree().create_timer(0.6, false).timeout
	if id != _round_id:
		return
	_look_from = _duel_look()
	_look_up_t = 0.0
	await get_tree().create_timer(1.1, false).timeout
	if id != _round_id:
		return
	bell.play()
	_bell_swing_t = 0.0
	_shake = 0.06
	await get_tree().create_timer(6.0, false).timeout
	if id != _round_id:
		return
	var fade := _tween()
	fade.tween_property(_fade, "color:a", 1.0, 0.9)
	await fade.finished
	if id == _round_id:
		_reset_round()


## 내가 쓰러졌을 때의 장면.
func _player_death(id: int) -> void:
	await get_tree().create_timer(0.9, false).timeout
	if id != _round_id:
		return
	# 천천히 떠올라, 아주 조금씩 다가오며, 오래 머문다.
	_death_text.pivot_offset = _death_text.size / 2.0
	_death_text.scale = Vector2.ONE
	_tween().tween_property(_death_text, "modulate:a", 1.0, 1.6)
	_tween().tween_property(_death_text, "scale", Vector2(1.06, 1.06), 5.2)
	await get_tree().create_timer(4.0, false).timeout
	if id != _round_id:
		return
	var fade := _tween()
	fade.tween_property(_fade, "color:a", 1.0, 1.2)
	await fade.finished
	if id == _round_id:
		_reset_round()


func _reset_round() -> void:
	_round_id += 1
	_round_over = false
	Engine.time_scale = 1.0
	for f in [player, enemy]:
		f.heavy_damage = ceilf(Fighter.MAX_HP / hits_to_kill)
	ai.stage = bond.stage()
	ai.start()
	player.reset_at(Vector3(0.0, 0.0, 3.6))
	enemy.reset_at(Vector3(0.0, 0.0, -3.6))
	for t in _tweens:
		if t.is_valid():
			t.kill()
	_tweens.clear()
	_look_up_t = -1.0
	_shake = 0.0
	_death_text.modulate.a = 0.0
	_death_text.scale = Vector2.ONE
	_subtitle.modulate.a = 0.0
	_talkative = randf() < 0.6
	_last_line_at = _clock - 4.0
	_backsteps.clear()
	_idle_time = 0.0
	_since_combat = 0.0
	_player_lowered = false
	_peace_t = 0.0
	_treachery = false
	_spare_watch = false
	_spared = 0.0
	_place_dogs()
	stage.clear_stains()
	_fov_kick = 0.0
	_bond_greeting(_round_id)
	if _fade.color.a > 0.0:
		_tween().tween_property(_fade, "color:a", 0.0, 0.4)
	_update_camera(0.0, true)


func _pcm(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


## 베이는 소리. 세 겹이다: 날카롭게 가르는 소리, 몸에 박히는 낮은 울림, 젖은 끝.
func _cut_stream() -> AudioStreamWAV:
	var rate := 44100
	var n := int(rate * 0.5)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var wet := 0.0
	var phase := 0.0
	for i in n:
		var t := float(i) / rate
		var white := randf_range(-1.0, 1.0)
		# 가르는 소리: 높은 잡음이 아주 짧게.
		lp = lerpf(lp, white, 0.55)
		lp2 = lerpf(lp2, lp, 0.12)
		var slash := (lp - lp2) * exp(-t / 0.022) * 1.5
		# 박히는 소리: 낮게 떨어지는 울림.
		phase += TAU * lerpf(125.0, 42.0, minf(t / 0.12, 1.0)) / rate
		var thud := sin(phase) * exp(-t / 0.1) * 1.1
		# 젖은 끝: 낮은 잡음이 조금 늦게 부풀었다 빠진다.
		wet = lerpf(wet, white, 0.06)
		var tail := wet * 2.2 * minf(t / 0.03, 1.0) * exp(-t / 0.09)
		var s := slash + thud + tail
		out[i] = tanh(s * 1.3) * 0.85 * minf(1.0, t * 2000.0)
	return _pcm(out, rate)


## 빗소리: 높은 쉿 소리와 낮은 웅성임. 끝과 처음이 이어지게 섞는다.
func _rain_stream() -> AudioStreamWAV:
	var rate := 22050
	var n := rate * 4
	var fade := rate / 2
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var lp := 0.0
	var low := 0.0
	var swell := 0.0
	for i in n + fade:
		var white := randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.45)
		low = lerpf(low, white, 0.04)
		swell = lerpf(swell, randf_range(0.0, 1.0), 0.0004)
		raw[i] = ((white - lp) * 0.5 + low * 1.4) * (0.75 + 0.5 * swell)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var s := raw[i]
		if i < fade:
			var k := float(i) / fade
			s = s * k + raw[n + i] * (1.0 - k)
		out[i] = s
	var w := _pcm(out, rate)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w


## 휘두르는 소리: 낮게 깔려 부풀었다가 길게 빠진다. 수우욱.
func _swing_stream() -> AudioStreamWAV:
	var rate := 22050
	var seconds := 0.42
	var n := int(rate * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / rate
		var x := t / seconds
		var cut := lerpf(0.06, 0.22, sin(PI * minf(x * 1.3, 1.0)))
		lp = lerpf(lp, randf_range(-1.0, 1.0), cut)
		lp2 = lerpf(lp2, lp, 0.12)
		var env := pow(sin(PI * pow(x, 0.6)), 2.0)
		out[i] = (lp - lp2) * 2.6 * env
	return _pcm(out, rate)


## 바람 가르는 소리: 부풀었다 사그라드는 걸러진 잡음.
func _whoosh_stream() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.3)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / rate
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.25)
		lp2 = lerpf(lp2, lp, 0.25)
		var env := sin(PI * minf(t / 0.3, 1.0))
		out[i] = (lp - lp2) * 2.2 * env * env
	return _pcm(out, rate)


## 종소리와 칼 부딪는 소리를 코드로 만든다. 녹음 파일 없이.
func _tone(base: float, partials: Array, seconds: float, gain: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * seconds)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var s := 0.0
		for p in partials:
			s += float(p[1]) * sin(TAU * base * float(p[0]) * t) * exp(-t / float(p[2]))
		s *= gain * minf(1.0, t * 400.0)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


## 개들은 그의 양옆에. 배신한 뒤로는 없다. 정이 들면, 한 마리는 내 쪽에 엎드린다.
func _place_dogs() -> void:
	var gone: bool = bond.dogs_gone()
	for dog in _dogs:
		dog.visible = not gone
	_dogs[0].position = Vector3(-2.3, 0.0, -4.8)
	_dogs[0].rotation.y = PI * 0.9
	if bond.dog_by_me():
		_dogs[1].position = Vector3(1.3, 0.0, 4.2)
		_dogs[1].rotation.y = PI * 0.6
	else:
		_dogs[1].position = Vector3(2.1, 0.0, -4.9)
		_dogs[1].rotation.y = PI * 1.12


## 밤이 시작될 때, 그가 알아본다.
func _bond_greeting(id: int) -> void:
	if bond.stage() < 2:
		return
	var line := ""
	if bond.late:
		line = "You're late."
		bond.late = false
	elif not bond.said_you_again:
		line = "You again."
		bond.said_you_again = true
		bond.save()
	if line == "":
		return
	await get_tree().create_timer(1.4, false).timeout
	if id == _round_id:
		_say_line(line)


func _make_bar(layer: CanvasLayer, who, at: Vector2, width: float) -> Array:
	var holder := Control.new()
	holder.position = at
	holder.modulate.a = 0.0
	layer.add_child(holder)
	var track := ColorRect.new()
	track.size = Vector2(width, 2.0)
	track.color = Color(0.85, 0.83, 0.78, 0.12)
	holder.add_child(track)
	var chip := ColorRect.new()     # 깎인 자리: 잠깐 남았다가 따라 줄어든다
	chip.size = Vector2(width, 2.0)
	chip.color = Color(0.85, 0.83, 0.78, 0.35)
	holder.add_child(chip)
	var fill := ColorRect.new()
	fill.size = Vector2(width, 2.0)
	fill.color = Color(0.85, 0.83, 0.78, 0.85)
	holder.add_child(fill)
	return [who, fill, chip, holder, width]


## 결투 중에만 보인다. 칼을 내리거나 판이 끝나면 사라진다.
func _update_bars(delta: float) -> void:
	var on: bool = not _round_over and not (ai.lowered and _player_lowered)
	for b in _hp_bars:
		var who = b[0]
		var w: float = b[4]
		var target: float = w * clampf(who.hp / Fighter.MAX_HP, 0.0, 1.0)
		b[1].size.x = target
		var chip: ColorRect = b[2]
		if chip.size.x < target:
			chip.size.x = target
		else:
			chip.size.x = move_toward(chip.size.x, target, delta * w * 0.5)
		var holder: Control = b[3]
		holder.modulate.a = move_toward(holder.modulate.a, 1.0 if on else 0.0, delta * (2.0 if on else 1.2))
