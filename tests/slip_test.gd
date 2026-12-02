extends SceneTree
## 옆으로 한 발 빠지는 시점에 따라 칼이 빗나가는지 확인한다.

const F = preload("res://fighter.gd")

func _trial(step_at: float, dir: Vector2) -> String:
	var a = F.new()
	var b = F.new()
	root.add_child(a)
	root.add_child(b)
	a.set_process(false)
	b.set_process(false)
	for f in [a, b]:
		if f._pivot == null:
			f._ready()
	a.opponent = b
	b.opponent = a
	a.reset_at(Vector3(0, 0, 1.5))
	b.reset_at(Vector3(0, 0, -0.2))
	a.act(F.Act.ATTACK)
	var t := 0.0
	var dt := 1.0 / 120.0
	var stepped := false
	while t < 0.6:
		if not stepped and step_at >= 0.0 and t >= step_at:
			b.act(F.Act.STEP, dir)
			stepped = true
		a._process(dt)
		b._process(dt)
		t += dt
	var r := "맞음" if b.hp < F.MAX_HP or b.is_dead() else "빗나감"
	a.free()
	b.free()
	return r

func _initialize() -> void:
	var line := "안 피함: %s" % _trial(-1.0, Vector2.ZERO)
	print(line)
	for ms in [100, 150, 200, 220, 240, 260, 280, 300, 320, 340, 360]:
		print("옆 한 발 @%dms: %s   뒤 한 발: %s" % [ms, _trial(ms / 1000.0, Vector2(1, 0)), _trial(ms / 1000.0, Vector2(0, -1))])
	quit()
