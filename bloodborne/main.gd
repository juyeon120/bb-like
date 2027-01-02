extends Node3D
## 회색 상자 결투. 룰이 재미있는지만 본다.
##
## 이동 WASD (톡 치면 반 발, 누르면 걷기, 같은 방향 두 번이면 그쪽으로 대시, S 두 번이면 물러서기) / 잽 J·왼클릭 / 베기 K·오른클릭 / 흘리기 Q / 물러서기 Space
## 이어 치면 칼길이 달라진다: 앞의 칼이 끝난 자리에서 다음 칼이 나온다.
## 마우스를 움직이면 둘 사이를 돌아가며 본다. 눈은 늘 상대에게 붙어 있다.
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
const HpBar = preload("res://hp_bar.gd")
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
var _mist: CPUParticles3D
var _spurt: CPUParticles3D
var _spurt_who = null
var _spurt_t := 0.0
var _sparks: CPUParticles3D
var _fov_kick := 0.0
var _impact: CPUParticles3D
var _slash_mesh: MeshInstance3D
var _slash_mat: StandardMaterial3D
var _slash_tween: Tween
var _rain_tween: Tween
const RAIN_DB := -9.0

# 카메라. 눈은 늘 상대에게 붙어 있지만, 몸 뒤에 못 박혀 있지는 않다.
var _cam_yaw := 0.0            # 카메라가 선 방향. 내가 돌면 한 박자 늦게 따라온다.
var _orbit := Vector2.ZERO     # 마우스로 돌린 만큼 (x: 옆으로, y: 높이)
var _orbit_idle := 99.0
var _kick := Vector3.ZERO      # 맞는 순간 칼이 지나간 쪽으로 밀렸다가 돌아온다
var _kick_v := Vector3.ZERO
var _roll := 0.0
var _roll_v := 0.0
var _real_dt := 0.016          # 느려진 시간과 상관없는 진짜 시간
var _last_usec := 0
var cam_override = null        # 개발용: 화면을 찍을 때 카메라를 여기에 둔다
var _dev := false              # 테스트로 띄웠다. 마우스를 잡지 않는다.
var _hurt_rect: ColorRect
var rain_sound: AudioStreamPlayer
var fall_sound: AudioStreamPlayer
var step_sound: AudioStreamPlayer
const SOUNDS := "res://audio/"
var _since_combat := 0.0       # 마지막으로 칼을 쓴 뒤 흐른 시간
var _player_lowered := false
var _peace_t := 0.0
var _treachery := false        # 칼을 내린 그에게 칼을 들었다
var _spare_watch := false
var _spare_ok := false
var _spared := 0.0

# 상대의 한마디. 드물게, 짧게, 마른 말투로. 자막만 (목소리는 나중에 녹음으로).
# 버릇 순서: 서두름, 기다림, 속임. 빈 칸은 침묵.
const LINES := {
	"fooled": [[], [], ["하.", "속았네."]],                 # 내가 상대 페인트에 속았을 때
	"parried": [["다시."], ["천천히."], ["흠."]],            # 상대가 내 칼을 흘려냈을 때
	"backing": [["가만있어."], [], []],                     # 내가 자꾸 물러설 때
	"idle": [["와라."], [], ["안 와?"]],                    # 내가 한참 가만히 있을 때
	"wounded": [["하. 좋아."], ["...좋네."], ["오?"]],       # 상대가 베였지만 살아남았을 때
	"measure": [["안 와?", "흠."], ["흠...", "..."], ["글쎄...", "흠..."]],   # 거리를 재며 간을 볼 때
	"laugh": [["하!", "하하하."], ["허."], ["하하하.", "허허."]],            # 나를 베고 빠질 때
	"rushed": [["오.", "이런."], ["오...", "흠."], ["이런.", "오?"]],        # 재는 중에 내가 먼저 들어갈 때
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
var _hp_bars := []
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
	_dev = "--no-save" in OS.get_cmdline_user_args()
	_last_usec = Time.get_ticks_usec()
	randomize()
	_setup_input()
	_build_world()

	player = Fighter.new()
	player.color = Color(0.2, 0.2, 0.22)
	player.look = "rogue"
	add_child(player)
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	enemy = Fighter.new()
	enemy.color = Color(0.1, 0.1, 0.11)
	enemy.look = "cleric"
	add_child(enemy)
	enemy.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.opponent = enemy
	enemy.opponent = player
	for f in [player, enemy]:
		f._rig.stepped.connect(_on_step.bind(f))
		f._rig.fell.connect(_on_fell)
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

	ai = DuelistAI.new()
	ai.me = enemy
	ai.foe = player
	add_child(ai)
	ai.process_mode = Node.PROCESS_MODE_PAUSABLE
	ai.mood.connect(_say)

	cam = Camera3D.new()
	cam.fov = 60.0
	add_child(cam)

	# 종 말고는 전부 녹음된 소리다 (audio/CREDITS.md). 같은 소리가 두 번 똑같이 나지 않게 여러 벌을 돌려 쓴다.
	# 종만은 코드로 빚은 소리다. 녹음된 종보다 이쪽이 이 탑의 종이다.
	bell = AudioStreamPlayer.new()
	bell.stream = _tone(196.0, [[0.5, 0.6, 5.0], [1.0, 1.0, 4.0], [1.19, 0.5, 2.8], [1.5, 0.4, 2.0], [2.0, 0.35, 1.5], [2.74, 0.25, 0.9]], 7.5, 0.22)
	add_child(bell)
	clang = _sound(["clash_1", "clash_2", "clash_3", "clash_4"], 3.0, 1.06)
	clang.pitch_scale = 0.9
	clang.max_polyphony = 2
	cut_sound = _sound(["cut_heavy_1", "cut_heavy_2", "cut_heavy_3"], 2.0, 1.05)
	whoosh = _sound(["swing_light_2", "swing_light_3"], -5.0, 1.08)
	whoosh.pitch_scale = 0.85
	swing_sound = _sound(["swing_heavy_1", "swing_heavy_2", "swing_heavy_3", "swing_heavy_4"], -3.0, 1.06)
	swing_sound.max_polyphony = 2
	jab_sound = _sound(["swing_light_1", "swing_light_2", "swing_light_3"], -7.0, 1.1)
	jab_sound.max_polyphony = 2
	flinch_sound = _sound(["cut_light_1", "cut_light_2", "cut_light_3"], -2.0, 1.06)
	fall_sound = _sound(["body_fall_1", "body_fall_2"], -8.0, 1.04)
	step_sound = _sound(["step_1", "step_2", "step_3"], -19.0, 1.12)
	step_sound.max_polyphony = 4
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
	serif.font_names = PackedStringArray(["Noto Serif KR", "Nanum Myeongjo", "Batang", "Georgia", "serif"])
	_death_text.add_theme_font_override("font", serif)
	_death_text.add_theme_font_size_override("font_size", 34)
	_death_text.add_theme_color_override("font_color", Color(0.82, 0.8, 0.75))
	_death_text.modulate.a = 0.0
	layer.add_child(_death_text)

	# 내가 맞으면 화면이 어두운 붉은빛으로 한 번 죄어든다.
	_hurt_rect = ColorRect.new()
	_hurt_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hurt_rect.color = Color(0.32, 0.0, 0.0, 0.0)
	_hurt_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_hurt_rect)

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

	_hp_bars.append(_make_bar(layer, player, Vector2(52, 38), 250.0, false))
	_hp_bars.append(_make_bar(layer, enemy, Vector2(640 - 250, 688), 500.0, true))

	_pause_label = Label.new()
	_pause_label.text = "멈춤 · P"
	_pause_label.add_theme_font_override("font", serif)
	_pause_label.add_theme_font_size_override("font_size", 20)
	_pause_label.add_theme_color_override("font_color", Color(0.85, 0.83, 0.78))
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

	# 피: 칼이 지나간 면을 따라 부채처럼 뿌려진다. 그 뒤로 안개가 남고, 상처에서 한 번 더 솟는다.
	var blood := Color(0.34, 0.008, 0.01, 0.97)
	_blood = _make_burst(120, Vector2(0.036, 0.3), blood, false, 3.5, 11.5, 0.8)
	_blood.spread = 34.0
	_blood.flatness = 0.82
	_blood_small = _make_burst(44, Vector2(0.028, 0.2), blood, false, 2.5, 7.5, 0.6)
	_blood_small.spread = 28.0
	_blood_small.flatness = 0.85
	_spurt = _make_burst(34, Vector2(0.03, 0.18), blood, false, 1.5, 4.5, 0.6)
	_spurt.explosiveness = 0.15
	_spurt.spread = 22.0
	# 안개: 늘어지지 않는다. 둥글게 부풀었다 흩어진다.
	_mist = _make_burst(12, Vector2(0.03, 0.03), Color(0.2, 0.006, 0.008, 0.3), false, 0.4, 1.8, 0.5)
	var puff_mat := StandardMaterial3D.new()
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	puff_mat.billboard_keep_scale = true
	puff_mat.vertex_color_use_as_albedo = true
	puff_mat.albedo_color = Color(0.2, 0.006, 0.008, 0.3)
	puff_mat.albedo_texture = Stage.soft_dot()
	var puff := QuadMesh.new()
	puff.size = Vector2(0.6, 0.6)
	puff.material = puff_mat
	_mist.mesh = puff
	_mist.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, false)
	_mist.spread = 60.0
	_mist.gravity = Vector3(0.0, -1.0, 0.0)
	_mist.scale_amount_curve = _curve(0.5, 1.5)
	_impact = _make_burst(18, Vector2(0.02, 0.34), Color(1.0, 0.96, 0.9, 1.0), true, 4.0, 11.0, 0.14)
	_impact.spread = 55.0
	_impact.gravity = Vector3.ZERO
	_sparks = _make_burst(26, Vector2(0.012, 0.18), Color(1.0, 0.9, 0.7, 1.0), true, 2.5, 8.0, 0.28)
	_sparks.spread = 75.0

	# 베인 자리를 가로지르는 한 줄기 빛. 칼이 지나간 방향 그대로.
	_slash_mat = StandardMaterial3D.new()
	_slash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_slash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_slash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_slash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_slash_mat.no_depth_test = true
	_slash_mat.albedo_texture = Stage.soft_dot()
	_slash_mat.albedo_color = Color(2.4, 2.2, 1.9, 0.0)
	var slash_quad := QuadMesh.new()
	slash_quad.size = Vector2(1.0, 1.0)
	_slash_mesh = MeshInstance3D.new()
	_slash_mesh.mesh = slash_quad
	_slash_mesh.material_override = _slash_mat
	_slash_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_slash_mesh.visible = false
	add_child(_slash_mesh)

	rain_sound = AudioStreamPlayer.new()
	var rain_loop: AudioStreamOggVorbis = load(SOUNDS + "rain.ogg")
	rain_loop.loop = true
	rain_sound.stream = rain_loop
	rain_sound.volume_db = RAIN_DB
	add_child(rain_sound)
	rain_sound.play()


## 한 번에 터져 나오는 알갱이들: 피, 불꽃. 날아가는 쪽으로 길게 늘어지고, 작아지며 사라진다.
func _make_burst(amount: int, size: Vector2, color: Color, additive: bool, v_min: float, v_max: float, life: float) -> CPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = Stage.soft_dot()
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var p := CPUParticles3D.new()
	# 방울의 긴 쪽이 날아가는 방향을 따른다. 어느 쪽에서 봐도 보이게 십자로 겹친 두 장.
	p.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	p.mesh = _streak(size, mat)
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = false
	p.spread = 28.0
	p.gravity = Vector3(0.0, -13.0, 0.0)
	p.initial_velocity_min = v_min
	p.initial_velocity_max = v_max
	p.scale_amount_min = 0.45
	p.scale_amount_max = 1.7
	p.scale_amount_curve = _curve(1.0, 0.35)
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.6, Color(1, 1, 1, 1))
	p.color_ramp = fade
	add_child(p)
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	return p


func _streak(size: Vector2, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for across in [Vector3.RIGHT, Vector3.BACK]:
		var hx: Vector3 = across * size.x * 0.5
		var hy := Vector3.UP * size.y * 0.5
		var corners := [[-hx - hy, Vector2(0, 1)], [hx - hy, Vector2(1, 1)], [hx + hy, Vector2(1, 0)], [-hx + hy, Vector2(0, 0)]]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(corners[i][1])
			st.add_vertex(corners[i][0])
	st.set_material(mat)
	return st.commit()


func _curve(from: float, to: float) -> Curve:
	var c := Curve.new()
	c.max_value = 2.0
	c.add_point(Vector2(0.0, from))
	c.add_point(Vector2(1.0, to))
	return c


func _burst(p: CPUParticles3D, at: Vector3, dir: Vector3) -> void:
	p.global_transform = Transform3D(Basis(), at)
	p.direction = dir
	p.restart()
	p.emitting = true


## 피가 칼이 그린 면을 따라 부채꼴로 뿌려진다. 칼이 가던 쪽으로, 맞은 사람 너머로.
func _bleed(p: CPUParticles3D, at: Vector3, travel: Vector3, normal: Vector3, away: Vector3) -> void:
	var d := (travel * 0.7 + away * 0.6 + Vector3.UP * 0.4).normalized()
	var n := normal - d * normal.dot(d)
	if n.length() < 0.01:
		n = d.cross(Vector3.UP)
	n = n.normalized()
	p.global_transform = Transform3D(Basis(n.cross(d), n, d), at)
	p.direction = Vector3(0.0, 0.0, 1.0)
	p.restart()
	p.emitting = true


## 조금 늦게, 상처에서 한 번 더 솟는다.
func _spurt_from(who) -> void:
	var id := _round_id
	await get_tree().create_timer(0.16, false).timeout
	if id != _round_id:
		return
	_spurt_who = who
	_spurt_t = 0.5
	var away: Vector3 = who.position - who.opponent.position
	away.y = 0.0
	_burst(_spurt, who.position + Vector3.UP * 1.15, (away.normalized() * 0.5 + who.cut_dir * 0.4 + Vector3.UP).normalized())


## 날아간 피가 바닥에 떨어진다. 칼이 가던 쪽으로 길게.
func _stain_later(at: Vector3, travel: Vector3, away: Vector3, amount: int) -> void:
	var id := _round_id
	var dir := travel * 0.7 + away * 0.6
	dir.y = 0.0
	if dir.length() < 0.05:
		dir = away
	dir = dir.normalized()
	await get_tree().create_timer(0.3, false).timeout
	if id == _round_id:
		stage.stain(at, dir, amount)


## 베인 자리에 한 줄기 빛이 그어졌다 사라진다.
func _slash(at: Vector3, travel: Vector3, length: float) -> void:
	var to_cam: Vector3 = (cam.global_position - at).normalized()
	var x := travel - to_cam * travel.dot(to_cam)
	if x.length() < 0.05:
		x = cam.global_transform.basis.x
	x = x.normalized()
	_slash_mesh.global_transform = Transform3D(Basis(x, to_cam.cross(x), to_cam), at + to_cam * 0.4)
	_slash_mesh.scale = Vector3(length * 0.3, 0.14, 1.0)
	_slash_mesh.visible = true
	_slash_mat.albedo_color.a = 1.0
	if _slash_tween != null and _slash_tween.is_valid():
		_slash_tween.kill()
	_slash_tween = _tween()
	_slash_tween.set_parallel(true)
	_slash_tween.tween_property(_slash_mesh, "scale", Vector3(length, 0.035, 1.0), 0.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_slash_tween.tween_property(_slash_mat, "albedo_color:a", 0.0, 0.24).set_ease(Tween.EASE_IN)


## 큰 소리 앞뒤로 비가 잠깐 멎는다. 그래서 그 소리가 들린다.
func _duck_rain(seconds: float) -> void:
	if _rain_tween != null and _rain_tween.is_valid():
		_rain_tween.kill()
	rain_sound.volume_db = -44.0
	_rain_tween = create_tween()
	_rain_tween.tween_property(rain_sound, "volume_db", RAIN_DB, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


func _process(delta: float) -> void:
	var usec := Time.get_ticks_usec()
	_real_dt = clampf(float(usec - _last_usec) / 1000000.0, 0.0, 0.05)
	_last_usec = usec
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
	_shake = move_toward(_shake, 0.0, _real_dt * 0.22)
	_fov_kick = move_toward(_fov_kick, 0.0, _real_dt * 4.5)
	cam.fov = 60.0 - 4.5 * _fov_kick
	if _spurt_t > 0.0 and _spurt_who != null:
		_spurt_t -= delta
		_spurt.position = _spurt_who.position + Vector3.UP * (0.3 if _spurt_who.is_dead() else 1.15)
	if _bell_swing_t >= 0.0:
		_bell_swing_t += delta
		_bell_node.rotation.z = 0.22 * sin(_bell_swing_t * 2.6) * exp(-_bell_swing_t * 0.5)
		if _bell_swing_t > 10.0:
			_bell_swing_t = -1.0
			_bell_node.rotation.z = 0.0
	if debug_label.visible:
		debug_label.text = "그: %s\n거리: %.2f / 닿는 거리 나 %.2f · 그 %.2f\n체력: 나 %d/%d · 그 %d/%d (베기 %d번에 쓰러진다)\n페인트: %s\n%s\n칼을 내림: 나 %s · 그 %s" % [ai.debug_text(), player.flat_dist(), player.reach, enemy.reach, int(player.hp), int(player.cap), int(enemy.hp), int(enemy.cap), hits_to_kill, ai.last_read, bond.debug_text(), _player_lowered, ai.lowered]
	_update_camera(_real_dt, false)


## 마우스: 둘 사이를 돌아가며 본다. 눈은 여전히 상대에게 붙어 있다.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not get_tree().paused and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_orbit.x = clampf(_orbit.x - event.relative.x * 0.0035, -1.3, 1.3)
		_orbit.y = clampf(_orbit.y + event.relative.y * 0.005, -1.6, 1.0)
		_orbit_idle = 0.0


func _update_camera(delta: float, snap: bool) -> void:
	var p: Vector3 = player.position
	var e: Vector3 = enemy.position
	var dir := e - p
	dir.y = 0.0
	var apart := dir.length()
	if apart < 0.01:
		dir = Vector3.FORWARD
	dir = dir.normalized()
	# 내가 돌면 카메라는 한 박자 늦게 따라 돈다. 그래서 도는 것이 보인다.
	var ideal := atan2(dir.x, dir.z)
	if snap:
		_cam_yaw = ideal
		_kick = Vector3.ZERO
		_kick_v = Vector3.ZERO
		_roll = 0.0
		_roll_v = 0.0
	else:
		_cam_yaw = lerp_angle(_cam_yaw, ideal, 1.0 - exp(-2.6 * delta))
		var lag := angle_difference(ideal, _cam_yaw)
		if absf(lag) > 0.8:
			_cam_yaw = ideal + signf(lag) * 0.8
		# 마우스에서 손을 떼면 천천히 등 뒤로 돌아온다. 높이는 둔 그대로.
		_orbit_idle += delta
		if _orbit_idle > 2.5:
			_orbit.x = lerpf(_orbit.x, 0.0, 1.0 - exp(-1.4 * delta))
	var yaw := _cam_yaw + _orbit.x
	var back_dir := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := back_dir.cross(Vector3.UP)
	# 왼쪽 어깨 너머, 조금 높이: 상대의 오른손 칼이 내 몸에 가리지 않는다. 멀어지면 물러나 둘을 다 담는다.
	var back := 3.0 + 0.24 * clampf(apart, 1.5, 7.5)
	var want := p - back_dir * back - right * 1.25 + Vector3.UP * (2.75 + _orbit.y)
	var look := _duel_look()
	if _look_up_t >= 0.0:
		# 고개를 들어, 울리는 종을 본다.
		var t := ease(clampf(_look_up_t / 1.8, 0.0, 1.0), -2.2)
		look = _look_from.lerp(BELL_POS + Vector3(0.0, -0.7, 0.0), t)
		want += (Vector3.UP * 0.3 - back_dir * 0.6) * t
	var k := 1.0 if snap else 1.0 - exp(-6.0 * delta)
	cam.position = (cam.position - _kick).lerp(want, k)
	# 맞는 순간: 칼이 지나간 쪽으로 밀렸다가 용수철처럼 돌아온다.
	_kick_v += (-150.0 * _kick - 17.0 * _kick_v) * delta
	_kick += _kick_v * delta
	_roll_v += (-170.0 * _roll - 16.0 * _roll_v) * delta
	_roll += _roll_v * delta
	cam.position += _kick
	var jitter := Vector3.ZERO
	if _shake > 0.0:
		jitter = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake
	cam.look_at_from_position(cam.position + jitter, look, Vector3.UP)
	cam.position -= jitter
	cam.rotate_object_local(Vector3.FORWARD, _roll)
	if cam_override != null:
		cam.global_transform = cam_override


func _duel_look() -> Vector3:
	var p: Vector3 = player.position
	var e: Vector3 = enemy.position
	return p.lerp(e, 0.78) + Vector3.UP * 0.9


## 마지막 칼: 맞는 순간 멈췄다가, 쓰러지는 첫머리만 느리게 흐른다.
func _slow_fall() -> void:
	await get_tree().create_timer(Fighter.STOP_KILL, true, false, true).timeout
	Engine.time_scale = 0.3
	await get_tree().create_timer(0.6, true, false, true).timeout
	Engine.time_scale = 1.0


## 베였다. 죽든 살든. 죽으면 이 소리 뒤로 정적.
func _on_cut(who) -> void:
	cut_sound.play()
	var travel: Vector3 = who.cut_dir
	var away: Vector3 = who.position - who.opponent.position
	away.y = 0.0
	away = away.normalized()
	var at: Vector3 = who.position + Vector3.UP * 1.2
	# 칼이 지나간 쪽으로 튄다. 바닥에 남는다.
	_bleed(_blood, at, travel, who.cut_normal, away)
	_burst(_mist, at, (away + Vector3.UP * 0.5).normalized())
	_burst(_impact, at, (travel + away * 0.5).normalized())
	_spurt_from(who)
	_slash(at, travel, 2.3 if who.is_dead() else 1.9)
	_stain_later(who.position, travel, away, 10)
	_shake = maxf(_shake, 0.045)
	_kick_v += (travel * 0.9 + away * 0.5) * (2.8 if who == player else 2.0)
	_roll_v += signf(travel.dot(cam.global_transform.basis.x)) * (0.7 if who == player else 0.45)
	_fov_kick = 1.0
	_duck_rain(0.6)
	if who == player:
		_hurt_pulse(0.34)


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
		_say_line("내일, 같은 시간.")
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


## 젖은 돌을 딛는 소리. 작게. 귀로 거리를 안다.
func _on_step(who) -> void:
	if _round_over and who.is_dead():
		return
	step_sound.volume_db = -19.0 if who == player else -16.0
	step_sound.play()


## 쓰러진 몸이 바닥에 닿는다.
func _on_fell() -> void:
	fall_sound.play()


func _on_jab() -> void:
	jab_sound.play()


## 잽에 맞았다: 얕게 베인다. 그래도 피는 튀고, 몸은 꺾인다.
func _on_flinched(who) -> void:
	flinch_sound.play()
	var travel: Vector3 = who.cut_dir
	var away: Vector3 = who.position - who.opponent.position
	away.y = 0.0
	away = away.normalized()
	var at: Vector3 = who.position + Vector3.UP * 1.25
	_bleed(_blood_small, at, travel, who.cut_normal, away)
	_burst(_impact, at, (travel + away * 0.5).normalized())
	_slash(at, travel, 1.5)
	_stain_later(who.position, travel, away, 3)
	_shake = maxf(_shake, 0.02)
	_kick_v += (travel * 0.9 + away * 0.5) * (1.4 if who == player else 0.95)
	_roll_v += signf(travel.dot(cam.global_transform.basis.x)) * 0.2
	_fov_kick = maxf(_fov_kick, 0.5)
	_duck_rain(0.3)
	if who == player:
		_hurt_pulse(0.16)


func _hurt_pulse(strength: float) -> void:
	_hurt_rect.color.a = strength
	_tween().tween_property(_hurt_rect, "color:a", 0.0, 0.45)


## 허공을 흘렸을 때: 칼이 바람만 가르는 소리.
func _on_parry_whiffed() -> void:
	whoosh.play()


func _on_parried() -> void:
	clang.play()
	# 칼과 칼이 만난 자리에서 불꽃이 튄다.
	var mid: Vector3 = player.position.lerp(enemy.position, 0.5) + Vector3.UP * 1.25
	_burst(_sparks, mid, Vector3.UP)
	_shake = maxf(_shake, 0.025)
	_kick_v += Vector3(randf_range(-1, 1), randf_range(0.2, 1), 0.0) * 0.8
	_fov_kick = maxf(_fov_kick, 0.6)
	_duck_rain(0.35)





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
	_duck_rain(1.8)
	await _slow_fall()
	if who == enemy:
		_player_victory(id)
	else:
		_player_death(id)


func _set_paused(on: bool) -> void:
	get_tree().paused = on
	_pause_label.visible = on
	if not _dev:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _pause_label != null and not _dev:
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
	for b in _hp_bars:
		b.reset()
	_spurt_who = null
	_orbit.x = 0.0
	_fov_kick = 0.0
	_hurt_rect.color.a = 0.0
	_bond_greeting(_round_id)
	if _fade.color.a > 0.0:
		_tween().tween_property(_fade, "color:a", 0.0, 0.4)
	_update_camera(0.0, true)


## 녹음된 소리 한 묶음. 틀 때마다 그중 하나를, 높이를 조금씩 달리해서 낸다.
func _sound(files: Array, db: float, pitch_spread: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	if files.size() == 1 and pitch_spread <= 1.0:
		p.stream = load(SOUNDS + files[0] + ".wav")
	else:
		var pick := AudioStreamRandomizer.new()
		pick.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
		pick.random_pitch = pitch_spread
		for f in files:
			pick.add_stream(-1, load(SOUNDS + f + ".wav"))
		p.stream = pick
	p.volume_db = db
	add_child(p)
	return p


## 종소리: 여러 배음이 저마다의 길이로 스러진다.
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
		line = "늦었네."
		bond.late = false
	elif not bond.said_you_again:
		line = "또 왔네."
		bond.said_you_again = true
		bond.save()
	if line == "":
		return
	await get_tree().create_timer(1.4, false).timeout
	if id == _round_id:
		_say_line(line)


func _make_bar(layer: CanvasLayer, who, at: Vector2, width: float, centered: bool) -> Control:
	var bar := HpBar.new()
	bar.who = who
	bar.width = width
	bar.centered = centered
	bar.position = at
	bar.modulate.a = 0.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(bar)
	bar.process_mode = Node.PROCESS_MODE_PAUSABLE
	return bar


## 결투 중에만 보인다. 칼을 내리거나 판이 끝나면 사라진다.
func _update_bars(delta: float) -> void:
	var on: bool = not _round_over and not (ai.lowered and _player_lowered)
	for b in _hp_bars:
		b.modulate.a = move_toward(b.modulate.a, 1.0 if on else 0.0, delta * (2.0 if on else 1.2))
