extends SceneTree
## 휘두르기는 흘리기·물러서기로만 거둬진다. 이동이나 다른 공격 키로는 안 된다.

const F = preload("res://fighter.gd")

func _try(label: String, a: int, dir: Vector2) -> void:
	var f = F.new()
	var o = F.new()
	root.add_child(f)
	root.add_child(o)
	for x in [f, o]:
		x.set_process(false)
		if x._pivot == null:
			x._ready()
	f.opponent = o
	o.opponent = f
	f.reset_at(Vector3(0, 0, 3))
	o.reset_at(Vector3(0, 0, -3))
	f.act(F.Act.ATTACK)
	f._process(0.05)
	f.request(a, dir)
	var still: bool = f.state == F.State.WINDUP
	print("%s → %s" % [label, "끝까지 휘두름" if still else "거둬짐"])
	f.free()
	o.free()

func _initialize() -> void:
	_try("이동(W)", F.Act.STEP, Vector2(0, 1))
	_try("이동(A)", F.Act.STEP, Vector2(-1, 0))
	_try("잽(J)", F.Act.JAB, Vector2.ZERO)
	_try("베기(K) 한 번 더", F.Act.ATTACK, Vector2.ZERO)
	_try("대시(WW)", F.Act.DASH, Vector2.ZERO)
	_try("흘리기(Q)", F.Act.PARRY, Vector2.ZERO)
	_try("물러서기(Space)", F.Act.BACKSTEP, Vector2.ZERO)
	quit()
