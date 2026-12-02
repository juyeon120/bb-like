extends SceneTree
## 둘이 싸우게 두고 박자를 잰다: 첫 칼까지 걸리는 시간, 한 판의 길이, 칼을 든 시간의 비율.
## 그리고 관계: 낯익은 상대는 내가 칼을 내리면 따라 내리는가.

const F = preload("res://fighter.gd")
const AI = preload("res://duelist_ai.gd")

func _fighter(at: Vector3):
	var f = F.new()
	root.add_child(f)
	f.set_process(false)
	if f._pivot == null:
		f._ready()
	return f

func _brain(me, foe):
	var b = AI.new()
	root.add_child(b)
	b.set_process(false)
	b.me = me
	b.foe = foe
	return b

func _initialize() -> void:
	var dt := 1.0 / 60.0
	var firsts: Array[float] = []
	var lengths: Array[float] = []
	var busy := 0.0
	var total := 0.0
	for round in 12:
		var a = _fighter(Vector3.ZERO)
		var b = _fighter(Vector3.ZERO)
		a.opponent = b
		b.opponent = a
		a.reset_at(Vector3(0, 0, 3.6))
		b.reset_at(Vector3(0, 0, -3.6))
		var ba = _brain(a, b)
		var bb = _brain(b, a)
		ba.start()
		bb.start()
		var t := 0.0
		var first := -1.0
		while t < 180.0 and not a.is_dead() and not b.is_dead():
			ba._process(dt)
			bb._process(dt)
			a._process(dt)
			b._process(dt)
			t += dt
			var swinging: bool = a.state in [F.State.WINDUP, F.State.ACTIVE, F.State.JAB_WINDUP, F.State.JAB_ACTIVE] or b.state in [F.State.WINDUP, F.State.ACTIVE, F.State.JAB_WINDUP, F.State.JAB_ACTIVE]
			if swinging:
				busy += dt
				if first < 0.0:
					first = t
		firsts.append(first)
		lengths.append(t)
		total += t
		for n in [ba, bb, a, b]:
			n.free()
	firsts.sort()
	lengths.sort()
	print("첫 칼까지: 중간값 %.1f초 (%.1f ~ %.1f)" % [firsts[6], firsts[0], firsts[11]])
	print("한 판: 중간값 %.0f초 (%.0f ~ %.0f)" % [lengths[6], lengths[0], lengths[11]])
	print("칼이 움직이는 시간: %d%%" % int(100.0 * busy / total))

	# 낯익은 상대: 내가 칼을 내리면 따라 내린다.
	for stage in [1, 2, 3]:
		var a = _fighter(Vector3.ZERO)
		var b = _fighter(Vector3.ZERO)
		a.opponent = b
		b.opponent = a
		a.reset_at(Vector3(0, 0, 3.6))
		b.reset_at(Vector3(0, 0, -3.6))
		var bb = _brain(b, a)
		bb.stage = stage
		bb.start()
		bb.foe_lowered = true
		var t := 0.0
		while t < 8.0 and not a.is_dead():
			bb._process(dt)
			a._process(dt)
			b._process(dt)
			t += dt
		print("단계 %d, 내가 칼을 내림 → 그는 %s, 나는 %s" % [stage, "칼을 내림 (%.1f)" % b.lower if bb.lowered else "칼을 든 채", "쓰러짐" if a.is_dead() else "체력 %d" % a.hp])
		for n in [bb, a, b]:
			n.free()
	quit()
