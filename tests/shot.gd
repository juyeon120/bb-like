extends SceneTree
## 화면을 찍어 본다. 창을 띄워야 한다 (headless 아님).
## 쓰는 법: --script res://tests/shot.gd -- --no-save [stage=N] 이름

var main
var frames := 0
var out := "shot"
var plan := []   # [frame, callable]

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			out = a

func _process(_delta: float) -> bool:
	frames += 1
	if frames == 2:
		paused = false
		main._set_paused(false)
		main.ai.set_process(false)
	if frames == 3 and out != "idle":
		main.player.position = Vector3(0.3, 0, 1.2)
		main.enemy.position = Vector3(-0.2, 0, -1.3)
	if frames == 150 and out == "hit":
		main.enemy.take_hit()
	if frames == 158 and out == "hit" or frames == 170 and out != "hit":
		var img := root.get_texture().get_image()
		img.save_png("user://%s.png" % out)
		print("saved ", ProjectSettings.globalize_path("user://%s.png" % out))
		return true
	return false
