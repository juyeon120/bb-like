extends Node3D
## 종탑 꼭대기. 밤, 비, 안개, 젖은 돌.
## 색이 있는 빛은 등불 하나뿐이다. (다른 하나는 상대의 증표.)
## 무대는 전부 코드로 짓는다. (인물과 소리는 받아 온 것이다.)

const BELL_POS := Vector3(0.0, 5.2, 0.0)
const FOG := Color(0.065, 0.075, 0.095)
const WIND := Vector3(0.14, -1.0, 0.05)

var bell_pivot: Node3D
var dogs: Array[Node3D] = []

var _sun: DirectionalLight3D
var _lantern: OmniLight3D
var _lantern_core: StandardMaterial3D
var _flicker := 0.0
var _lightning_in := 0.0
var _lightning_t := -1.0
var _stains: Array[Node3D] = []
var _stain_mat: StandardMaterial3D
var _rain: CPUParticles3D
var _rain_near: CPUParticles3D
var _rain_shader: Shader
var _gust := 0.0


func _ready() -> void:
	_lightning_in = randf_range(18.0, 40.0)
	_build_sky()
	_build_tower()
	_build_bell()
	_build_lantern()
	_build_city()
	_build_rain()
	_build_dogs()
	_stain_mat = StandardMaterial3D.new()
	_stain_mat.albedo_color = Color(0.09, 0.012, 0.012, 0.82)
	_stain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_stain_mat.roughness = 0.12


func _process(delta: float) -> void:
	# 등불은 가만히 있지 않는다. 아주 조금 흔들린다.
	_flicker += delta
	var f := 1.0 + 0.06 * sin(_flicker * 7.3) + 0.04 * sin(_flicker * 13.1 + 1.7) + 0.03 * sin(_flicker * 23.7)
	_lantern.light_energy = 2.4 * f
	_lantern_core.emission_energy_multiplier = 3.0 * f

	# 바람이 비를 민다. 천천히 세졌다 잦아든다.
	_gust += delta
	var push := Vector3(0.1 * sin(_gust * 0.31) + 0.05 * sin(_gust * 0.83 + 1.0), 0.0, 0.07 * sin(_gust * 0.23 + 2.0))
	_rain.direction = WIND + push
	_rain_near.direction = WIND + push

	# 번개가 칠 때만 모든 것이 선명해진다.
	_lightning_in -= delta
	if _lightning_in <= 0.0:
		_lightning_in = randf_range(25.0, 60.0)
		_lightning_t = 0.0
	var flash := 0.0
	if _lightning_t >= 0.0:
		_lightning_t += delta
		var t := _lightning_t
		# 번쩍, 잠깐 꺼졌다가, 한 번 더, 그리고 스러진다.
		if t < 0.06:
			flash = 1.0
		elif t < 0.14:
			flash = 0.1
		elif t < 0.22:
			flash = 0.8
		else:
			flash = 0.8 * exp(-(t - 0.22) * 7.0)
		if t > 1.2:
			_lightning_t = -1.0
	_sun.light_energy = 0.5 + 7.0 * flash


func _build_sky() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = FOG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.2, 0.23, 0.3)
	env.ambient_light_energy = 0.45
	env.fog_enabled = true
	env.fog_light_color = FOG
	env.fog_density = 0.022
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.95
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# 구름 뒤의 달빛. 차갑고 약하다. 그림자로 거리를 읽는다.
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-58.0, 35.0, 0.0)
	_sun.light_color = Color(0.62, 0.7, 0.88)
	_sun.light_energy = 0.5
	_sun.shadow_enabled = true
	add_child(_sun)


func _noise(type: int, freq: float, seed_value: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = type
	n.frequency = freq
	n.seed = seed_value
	return n


## 젖은 돌. 판석의 줄눈은 파이고, 군데군데 물이 고여 빛을 받는다.
func _stone(wet: float, scale: float) -> StandardMaterial3D:
	var cells := _noise(FastNoiseLite.TYPE_CELLULAR, 0.02, 7)
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	cells.cellular_jitter = 0.75

	var joints := Gradient.new()
	joints.set_color(0, Color(0.3, 0.3, 0.3))
	joints.set_color(1, Color(1, 1, 1))
	joints.add_point(0.12, Color(0.85, 0.85, 0.85))

	var albedo := NoiseTexture2D.new()
	albedo.noise = cells
	albedo.seamless = true
	albedo.color_ramp = joints
	albedo.width = 512
	albedo.height = 512

	var bump := NoiseTexture2D.new()
	bump.noise = cells
	bump.seamless = true
	bump.as_normal_map = true
	bump.bump_strength = 5.0
	bump.width = 512
	bump.height = 512

	# 고인 물: 거칠기가 낮은 얼룩.
	var puddles := Gradient.new()
	puddles.set_color(0, Color(0.1, 0.1, 0.1))
	puddles.set_color(1, Color(0.75, 0.75, 0.75))
	var rough := NoiseTexture2D.new()
	rough.noise = _noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.008, 3)
	rough.seamless = true
	rough.color_ramp = puddles
	rough.width = 256
	rough.height = 256

	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.17, 0.175, 0.19)
	m.albedo_texture = albedo
	m.normal_enabled = true
	m.normal_texture = bump
	m.normal_scale = 1.0
	m.roughness = lerpf(1.0, 0.55, wet)
	m.roughness_texture = rough
	m.metallic_specular = lerpf(0.4, 0.9, wet)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	return m


func _mesh(mesh: Mesh, mat: Material, pos: Vector3, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation_degrees = rot_deg
	add_child(m)
	return m


func _build_tower() -> void:
	var floor_mat := _stone(1.0, 0.22)
	var wall_mat := _stone(0.5, 0.3)

	var top := CylinderMesh.new()
	top.top_radius = 6.2
	top.bottom_radius = 6.2
	top.height = 0.4
	top.radial_segments = 48
	_mesh(top, floor_mat, Vector3(0.0, -0.2, 0.0))

	# 탑의 몸. 아래로 길게 안개 속으로 사라진다.
	var shaft := CylinderMesh.new()
	shaft.top_radius = 6.0
	shaft.bottom_radius = 6.6
	shaft.height = 60.0
	shaft.radial_segments = 32
	_mesh(shaft, wall_mat, Vector3(0.0, -30.4, 0.0))

	# 난간: 낮은 돌과 높은 돌이 번갈아 선다.
	var count := 30
	for i in count:
		var a := TAU * float(i) / count
		var tall := i % 2 == 0
		var block := BoxMesh.new()
		block.size = Vector3(1.22, 1.05 if tall else 0.6, 0.5)
		var p := Vector3(sin(a), 0.0, cos(a)) * 6.0
		p.y = block.size.y / 2.0
		_mesh(block, wall_mat, p, Vector3(0.0, rad_to_deg(a), 0.0))

	# 종을 매단 두 기둥과 들보. 기둥은 탑 바깥에서 올라온다.
	var pier := BoxMesh.new()
	pier.size = Vector3(1.0, 9.0, 1.3)
	for side in [-1.0, 1.0]:
		_mesh(pier, wall_mat, Vector3(side * 6.75, 1.5, 0.0))
		var cap := BoxMesh.new()
		cap.size = Vector3(1.3, 0.3, 1.6)
		_mesh(cap, wall_mat, Vector3(side * 6.75, 6.15, 0.0))

	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.085, 0.075, 0.068)
	wood.roughness = 0.8
	var beam := BoxMesh.new()
	beam.size = Vector3(13.2, 0.38, 0.42)
	# 들보의 그림자는 바닥에 선을 그어 단처럼 보인다. 종의 그림자만 남긴다.
	_mesh(beam, wood, BELL_POS + Vector3(0.0, 0.3, 0.0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var brace := BoxMesh.new()
	brace.size = Vector3(2.2, 0.2, 0.24)
	for side in [-1.0, 1.0]:
		_mesh(brace, wood, BELL_POS + Vector3(side * 5.5, -0.5, 0.0), Vector3(0.0, 0.0, side * 45.0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 옆모습 곡선을 돌려 종을 빚는다.
func _lathe(profile: PackedVector2Array, segments: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segments:
		var a0 := TAU * float(i) / segments
		var a1 := TAU * float(i + 1) / segments
		for j in profile.size() - 1:
			var p0 := profile[j]
			var p1 := profile[j + 1]
			var v00 := Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x)
			var v01 := Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x)
			var v10 := Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)
			var v11 := Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x)
			for v in [v00, v01, v11, v00, v11, v10]:
				st.set_smooth_group(0)
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	return st.commit()


func _build_bell() -> void:
	bell_pivot = Node3D.new()
	bell_pivot.position = BELL_POS
	add_child(bell_pivot)

	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color(0.2, 0.185, 0.16)
	bronze.metallic = 0.85
	bronze.roughness = 0.42
	bronze.cull_mode = BaseMaterial3D.CULL_DISABLED

	var profile := PackedVector2Array([
		Vector2(0.0, -0.18), Vector2(0.16, -0.18), Vector2(0.27, -0.22), Vector2(0.34, -0.32),
		Vector2(0.38, -0.5), Vector2(0.41, -0.75), Vector2(0.46, -0.98), Vector2(0.55, -1.18),
		Vector2(0.68, -1.33), Vector2(0.8, -1.42), Vector2(0.83, -1.47), Vector2(0.76, -1.47),
	])
	var body := MeshInstance3D.new()
	body.mesh = _lathe(profile, 28)
	body.material_override = bronze
	bell_pivot.add_child(body)

	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.06, 0.06, 0.065)
	iron.metallic = 0.6
	iron.roughness = 0.6
	var yoke := MeshInstance3D.new()
	var ym := BoxMesh.new()
	ym.size = Vector3(0.5, 0.2, 0.16)
	yoke.mesh = ym
	yoke.material_override = iron
	yoke.position.y = -0.08
	bell_pivot.add_child(yoke)
	var clapper := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.11
	cm.height = 0.22
	clapper.mesh = cm
	clapper.material_override = iron
	clapper.position.y = -1.3
	bell_pivot.add_child(clapper)


## 등불: 난간 위에 하나. 그의 등 뒤에서 비춘다.
func _build_lantern() -> void:
	var at := Vector3(-4.35, 1.05, -4.15)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.04, 0.04, 0.045)
	iron.roughness = 0.7
	var base := BoxMesh.new()
	base.size = Vector3(0.22, 0.04, 0.22)
	_mesh(base, iron, at + Vector3(0.0, 0.02, 0.0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh(base, iron, at + Vector3(0.0, 0.36, 0.0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var post := BoxMesh.new()
	post.size = Vector3(0.025, 0.32, 0.025)
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_mesh(post, iron, at + Vector3(c.x * 0.09, 0.19, c.y * 0.09)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_lantern_core = StandardMaterial3D.new()
	_lantern_core.albedo_color = Color(1.0, 0.7, 0.35)
	_lantern_core.emission_enabled = true
	_lantern_core.emission = Color(1.0, 0.58, 0.2)
	_lantern_core.emission_energy_multiplier = 3.0
	var flame := SphereMesh.new()
	flame.radius = 0.05
	flame.height = 0.14
	_mesh(flame, _lantern_core, at + Vector3(0.0, 0.17, 0.0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_lantern = OmniLight3D.new()
	_lantern.position = at + Vector3(0.0, 0.2, 0.0)
	_lantern.light_color = Color(1.0, 0.6, 0.26)
	_lantern.light_energy = 2.4
	_lantern.omni_range = 11.0
	_lantern.omni_attenuation = 1.3
	_lantern.shadow_enabled = true
	add_child(_lantern)


## 난간 너머의 도시. 안개 속의 윤곽뿐이다.
func _build_city() -> void:
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.022, 0.026, 0.034)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1907
	for i in 26:
		var a := rng.randf() * TAU
		var dist := rng.randf_range(26.0, 85.0)
		var top_y := rng.randf_range(-14.0, 5.0)
		var w := rng.randf_range(2.5, 6.5)
		var body := BoxMesh.new()
		body.size = Vector3(w, 60.0, w)
		var p := Vector3(sin(a) * dist, top_y - 30.0, cos(a) * dist)
		_mesh(body, dark, p, Vector3(0.0, rng.randf_range(0.0, 90.0), 0.0))
		# 뾰족한 지붕.
		var spire := CylinderMesh.new()
		spire.top_radius = 0.0
		spire.bottom_radius = w * 0.7
		spire.height = rng.randf_range(4.0, 11.0)
		spire.radial_segments = 4
		_mesh(spire, dark, Vector3(p.x, top_y + spire.height / 2.0, p.z), Vector3(0.0, rng.randf_range(0.0, 90.0), 0.0))


func _build_rain() -> void:
	# 비는 스스로 빛나지 않는다. 받은 빛만큼만 보인다: 등불 곁에서는 주황빛, 번개가 치면 온 하늘이 드러난다.
	var streak_tex := _streak_texture()
	# 멀리까지 촘촘히 내리는 가는 비.
	_rain = _rain_layer(1700, Vector2(0.012, 0.8), streak_tex, Color(0.72, 0.78, 0.9, 0.42), 16.0, 20.0, Vector2(0.55, 1.35))
	# 눈앞을 스치는 굵은 줄기. 드물고, 빠르고, 길다.
	_rain_near = _rain_layer(110, Vector2(0.022, 1.5), streak_tex, Color(0.72, 0.78, 0.9, 0.2), 24.0, 28.0, Vector2(0.8, 1.2))

	# 젖은 바닥에 번지는 동그라미.
	var ring := PlaneMesh.new()
	ring.size = Vector2(1.0, 1.0)
	ring.material = _rain_material(_ring_texture(), Color(0.8, 0.86, 0.96, 0.3), 0.0)
	var ripples := CPUParticles3D.new()
	ripples.mesh = ring
	ripples.amount = 340
	ripples.lifetime = 0.42
	ripples.preprocess = 0.5
	ripples.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	ripples.emission_ring_axis = Vector3.UP
	ripples.emission_ring_radius = 6.1
	ripples.emission_ring_inner_radius = 0.0
	ripples.emission_ring_height = 0.0
	ripples.position = Vector3(0.0, 0.012, 0.0)
	ripples.gravity = Vector3.ZERO
	ripples.initial_velocity_min = 0.0
	ripples.initial_velocity_max = 0.0
	ripples.scale_amount_min = 0.09
	ripples.scale_amount_max = 0.21
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.12))
	grow.add_point(Vector2(0.35, 0.7))
	grow.add_point(Vector2(1.0, 1.0))
	ripples.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	ripples.color_ramp = fade
	add_child(ripples)

	# 튀어 오르는 물방울.
	var drop_mat := StandardMaterial3D.new()
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.albedo_color = Color(0.6, 0.66, 0.76, 0.22)
	drop_mat.albedo_texture = soft_dot()
	drop_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	drop_mat.billboard_keep_scale = true
	var drop := QuadMesh.new()
	drop.size = Vector2(0.026, 0.026)
	drop.material = drop_mat
	var splash := CPUParticles3D.new()
	splash.mesh = drop
	splash.amount = 220
	splash.lifetime = 0.2
	splash.preprocess = 0.5
	splash.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	splash.emission_ring_axis = Vector3.UP
	splash.emission_ring_radius = 6.1
	splash.emission_ring_inner_radius = 0.0
	splash.emission_ring_height = 0.0
	splash.position = Vector3(0.0, 0.03, 0.0)
	splash.direction = Vector3.UP
	splash.spread = 55.0
	splash.gravity = Vector3(0.0, -9.0, 0.0)
	splash.initial_velocity_min = 0.5
	splash.initial_velocity_max = 1.3
	add_child(splash)


## 빗줄기 한 겹. 줄기는 떨어지는 쪽으로 눕는다.
func _rain_layer(amount: int, size: Vector2, tex: Texture2D, tint: Color, slow: float, fast: float, sizes: Vector2) -> CPUParticles3D:
	var mat := _rain_material(tex, tint, 1.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 어느 쪽에서 봐도 보이게 두 장을 엇갈려 세운다.
	for across in [Vector3.RIGHT, Vector3.BACK]:
		var hx: Vector3 = across * size.x * 0.5
		var hy := Vector3.UP * size.y * 0.5
		var corners := [[-hx - hy, Vector2(0, 1)], [hx - hy, Vector2(1, 1)], [hx + hy, Vector2(1, 0)], [-hx + hy, Vector2(0, 0)]]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(corners[i][1])
			st.add_vertex(corners[i][0])
	st.set_material(mat)
	var rain := CPUParticles3D.new()
	rain.mesh = st.commit()
	rain.amount = amount
	rain.lifetime = 11.0 / slow
	rain.preprocess = 1.0
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(12.0, 0.3, 12.0)
	rain.position = Vector3(0.0, 9.5, 0.0)
	rain.direction = WIND
	rain.spread = 1.5
	rain.gravity = Vector3.ZERO
	rain.initial_velocity_min = slow
	rain.initial_velocity_max = fast
	rain.scale_amount_min = sizes.x
	rain.scale_amount_max = sizes.y
	rain.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rain)
	return rain


## 비와 물의 재질. 면이 어디를 보든 받은 빛을 그대로 돌려준다. 눈앞에서는 흐려진다.
func _rain_material(tex: Texture2D, tint: Color, near_fade: float) -> ShaderMaterial:
	if _rain_shader == null:
		_rain_shader = Shader.new()
		_rain_shader.code = """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_disabled, shadows_disabled;
uniform sampler2D mask : repeat_disable, filter_linear;
uniform vec4 tint : source_color = vec4(1.0);
uniform float near_fade = 0.0;
varying float fade;
void vertex() {
	fade = COLOR.a;
}
void fragment() {
	float a = texture(mask, UV).a * tint.a * fade;
	float depth = -VERTEX.z;
	a *= mix(1.0, smoothstep(1.2, 4.5, depth), near_fade);
	ALBEDO = tint.rgb;
	ALPHA = a;
}
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.17;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _rain_shader
	mat.set_shader_parameter("mask", tex)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("near_fade", near_fade)
	return mat


## 빗줄기 한 가닥: 머리가 밝고 꼬리로 갈수록 스러진다. 가장자리는 흐리다.
func _streak_texture() -> ImageTexture:
	var img := Image.create(8, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		var v := (y + 0.5) / 64.0          # 0이 머리(아래)
		var along := smoothstep(0.0, 0.04, v) * pow(1.0 - v, 1.7)
		for x in 8:
			var u := absf((x + 0.5) / 8.0 - 0.5) * 2.0
			var across := pow(maxf(1.0 - u, 0.0), 1.3)
			img.set_pixel(x, y, Color(1, 1, 1, along * across))
	return ImageTexture.create_from_image(img)


## 번지는 물 동그라미: 가는 테 하나.
func _ring_texture() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var r := Vector2(x + 0.5 - 32.0, y + 0.5 - 32.0).length() / 32.0
			var a := smoothstep(0.62, 0.84, r) * (1.0 - smoothstep(0.86, 0.98, r))
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## 둥글고 가장자리가 흐린 점. 알갱이는 네모가 아니다.
static func soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.9))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	return t


## 사냥개 두 마리. 엎드려 있다. 아무 기능도 없다.
func _build_dogs() -> void:
	var fur := StandardMaterial3D.new()
	fur.albedo_color = Color(0.2, 0.13, 0.08)
	fur.roughness = 0.95
	for i in 2:
		var dog := Node3D.new()
		add_child(dog)
		var parts := [
			[Vector3(0.3, 0.26, 0.8), Vector3(0.0, 0.14, 0.0), Vector3.ZERO],           # 몸
			[Vector3(0.24, 0.3, 0.3), Vector3(0.0, 0.2, -0.36), Vector3.ZERO],          # 어깨
			[Vector3(0.17, 0.17, 0.24), Vector3(0.0, 0.3, -0.58), Vector3(-12, 0, 0)],  # 머리
			[Vector3(0.1, 0.09, 0.2), Vector3(0.0, 0.26, -0.77), Vector3(-6, 0, 0)],    # 주둥이
			[Vector3(0.03, 0.12, 0.07), Vector3(-0.07, 0.4, -0.52), Vector3(-20, 0, -12)],  # 귀
			[Vector3(0.03, 0.12, 0.07), Vector3(0.07, 0.4, -0.52), Vector3(-20, 0, 12)],
			[Vector3(0.08, 0.07, 0.42), Vector3(-0.12, 0.04, -0.6), Vector3.ZERO],      # 앞발
			[Vector3(0.08, 0.07, 0.42), Vector3(0.12, 0.04, -0.6), Vector3.ZERO],
			[Vector3(0.04, 0.04, 0.4), Vector3(0.1, 0.06, 0.55), Vector3(0, 35, 0)],    # 꼬리
		]
		for part in parts:
			var m := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = part[0]
			m.mesh = b
			m.material_override = fur
			m.position = part[1]
			m.rotation_degrees = part[2]
			dog.add_child(m)
		dogs.append(dog)


## 피는 바닥에 남는다. 밤이 끝날 때까지. 가까이엔 고이고, 멀리는 잘게 흩뿌려진다.
func stain(at: Vector3, dir: Vector3, amount: int) -> void:
	var side := dir.cross(Vector3.UP)
	for i in amount * 3:
		var big := i < amount
		var m := MeshInstance3D.new()
		var q := CylinderMesh.new()
		var r := randf_range(0.06, 0.2) if big else randf_range(0.012, 0.05)
		q.top_radius = r
		q.bottom_radius = r
		q.height = 0.004
		q.radial_segments = 9 if big else 6
		m.mesh = q
		m.material_override = _stain_mat
		var far := randf_range(0.2, 1.5) if big else randf_range(0.6, 3.2)
		var wide := randf_range(-0.35, 0.35) * (1.0 + far * 0.35)
		var spot := at + dir * far + side * wide
		m.position = Vector3(spot.x, 0.006 + 0.0004 * (_stains.size() % 40), spot.z)
		# 날아온 쪽으로 길게 늘어진다.
		m.scale = Vector3(1.0, 1.0, randf_range(1.0, 2.0) if big else randf_range(1.6, 4.0))
		m.rotation.y = atan2(dir.x, dir.z)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_stains.append(m)


func clear_stains() -> void:
	for s in _stains:
		s.queue_free()
	_stains.clear()
