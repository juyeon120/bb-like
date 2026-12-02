extends SceneTree
## 이기는 장면과 지는 장면을 끝까지 돌려 본다.

var main: Node
var t := 0.0
var step := 0

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _process(delta: float) -> bool:
	t += delta
	if main.ai != null:
		main.get_tree().paused = false
		main.ai.set_process(false)  # 상대가 끼어들지 않게
	if step == 0 and t > 0.3:
		main.enemy.take_hit()
		main.enemy.take_hit()
		main.enemy.take_hit()
		step = 1
		print("상대 쓰러짐")
	elif step == 1 and t > 11.0:
		print("이긴 뒤 다시 시작됨: ", not main._round_over)
		main.player.die()
		step = 2
		print("내가 쓰러짐")
	elif step == 2 and t > 19.0:
		print("진 뒤 다시 시작됨: ", not main._round_over)
		return true
	return false
