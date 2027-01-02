extends SceneTree
## 화면을 찍어 본다. 창을 띄워야 한다 (headless 아님).
## 쓰는 법: --script res://tests/shot.gd -- --no-save
## 한 번 돌리면 자세, 베는 순간, 맞는 순간, 쓰러진 뒤를 차례로 찍어 user://shots/ 에 둔다.

const F = preload("res://fighter.gd")

var main
var t := -0.2
var plan := []   # [때, 할 일]
const SIDE := Vector3(3.3, 1.45, 0.1)
const NEAR := Vector3(1.5, 1.5, 1.2)


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://shots"))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	plan = [
		[-0.05, _setup],
		[0.9, _cam.bind(SIDE, Vector3(0, 1.0, 0))],
		[1.0, _save.bind("1_guard_side")],
		[1.02, _cam.bind(NEAR, Vector3(-0.2, 1.1, -0.9))],
		[1.12, _save.bind("2_guard_near")],
		[1.14, _cam.bind(SIDE, Vector3(0, 1.0, 0))],
		[1.2, func(): main.player.act(F.Act.ATTACK)],
		[1.5, _save.bind("3_raise")],
		[1.66, _save.bind("4_contact_side")],
		[1.67, _game_cam],
		[1.72, _save.bind("5_contact_game")],
		[2.05, _save.bind("6_after_cut")],
		[2.9, _close],
		[3.0, _cam.bind(SIDE, Vector3(0, 1.0, 0))],
		[3.1, func(): main.player.act(F.Act.JAB)],
		[3.33, _save.bind("7_jab_side")],
		[3.45, _save.bind("7b_jab_after")],
		[3.9, _game_cam],
		[3.95, _close],
		[4.0, func(): main.enemy.act(F.Act.ATTACK)],
		[4.47, _save.bind("8_player_cut")],
		[4.7, _save.bind("8b_player_hurt")],
		[5.5, _close],
		[5.6, func(): main.player.act(F.Act.ATTACK)],
		[6.9, _close],
		[6.95, _cam.bind(SIDE, Vector3(0, 0.8, 0))],
		[7.0, func(): main.player.act(F.Act.ATTACK)],
		[7.47, _save.bind("9_kill_side")],
		[7.62, _save.bind("9a_fall_1")],
		[7.8, _save.bind("9b_fall_2")],
		[8.4, _save.bind("10_dead_side")],
		[8.45, _game_cam],
		[8.6, _save.bind("11_dead_game")],
		[8.7, func(): quit()],
	]
	if "walk" in OS.get_cmdline_user_args():
		# 걸음: 옆으로 돌 때, 물러날 때, 다가올 때 발이 어떻게 놓이는지.
		plan = [
			[-0.05, _setup],
			[0.1, func(): main.enemy.position = Vector3(-0.2, 0, -2.2)],
			[0.2, _cam.bind(SIDE, Vector3(0, 0.8, 0))],
			[0.3, func(): main.enemy.move_input = Vector2(1, 0)],
			[0.75, _save.bind("w1_strafe")],
			[0.9, _save.bind("w2_strafe")],
			[1.0, func(): main.enemy.move_input = Vector2(0, -1)],
			[1.45, _save.bind("w3_back")],
			[1.6, _save.bind("w4_back")],
			[1.7, func(): main.enemy.move_input = Vector2(0, 1)],
			[2.2, _save.bind("w5_forward")],
			[2.3, func(): main.enemy.move_input = Vector2.ZERO],
			[2.35, func(): main.enemy.act(F.Act.DASH, Vector2(1, 0))],
			[2.45, _save.bind("w6_dash")],
			[2.6, func(): quit()],
		]


func _setup() -> void:
	paused = false
	main._set_paused(false)
	main.ai.set_process(false)
	main.enemy.move_input = Vector2.ZERO
	main.player.reset_at(Vector3(0.2, 0, 1.0))
	main.enemy.reset_at(Vector3(-0.2, 0, -0.9))
	main._update_camera(0.0, true)


func _close() -> void:
	main.enemy.position = main.player.position + Vector3(-0.3, 0, -1.8)


func _cam(from: Vector3, at: Vector3) -> void:
	var mid: Vector3 = main.player.position.lerp(main.enemy.position, 0.5)
	main.cam_override = Transform3D(Basis(), mid + from).looking_at(mid + at, Vector3.UP)


func _game_cam() -> void:
	main.cam_override = null
	main._update_camera(0.0, true)


func _save(name: String) -> void:
	root.get_texture().get_image().save_png("user://shots/%s.png" % name)


func _process(delta: float) -> bool:
	# 한 프레임에 한 가지만. 버벅여도 순서가 겹치지 않는다.
	t = main._clock if t >= 0.0 else t + delta
	if not plan.is_empty() and t >= plan[0][0]:
		var step: Array = plan.pop_front()
		step[1].call()
	return false
