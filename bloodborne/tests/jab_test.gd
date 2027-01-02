extends SceneTree
## 잽이 상대의 베기를 끊는지, 잽만으로는 베이지 않는지 확인한다.

const F = preload("res://fighter.gd")

func _pair():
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
	a.reset_at(Vector3(0, 0, 1.6))
	b.reset_at(Vector3(0, 0, 0))
	return [a, b]

func _run(a, b, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		a._process(1.0 / 120.0)
		b._process(1.0 / 120.0)
		t += 1.0 / 120.0

func _initialize() -> void:
	var p = _pair()
	var a = p[0]
	var b = p[1]
	b.act(F.Act.ATTACK)       # b가 크게 휘두르기 시작
	_run(a, b, 0.1)
	a.act(F.Act.JAB)          # a가 잽을 꽂는다
	_run(a, b, 0.8)
	print("베려던 상대에게 잽: 상대 체력 %d, 상대의 베기는 %s (내 체력 %d)" % [b.hp, "끊김" if a.hp == F.MAX_HP else "안 끊김", a.hp])
	# 맞은 직후엔 공격이 안 나간다. 움직임과 흘리기는 된다.
	b.hp = F.MAX_HP
	b.state = F.State.IDLE
	a.state = F.State.IDLE
	a.act(F.Act.JAB)
	_run(a, b, 0.21)
	var atk: bool = b.act(F.Act.ATTACK)
	var jab: bool = b.act(F.Act.JAB)
	var parry: bool = b.act(F.Act.PARRY)
	print("맞은 직후: 베기 %s, 잽 %s, 흘리기 %s" % ["나감" if atk else "안 나감", "나감" if jab else "안 나감", "됨" if parry else "안 됨"])
	_run(a, b, 1.0)
	print("1초 뒤: 베기 %s" % ("나감" if b.act(F.Act.ATTACK) else "안 나감"))
	a.free()
	b.free()
	for side in [1.0, -1.0]:
		p = _pair()
		a = p[0]
		b = p[1]
		b.act(F.Act.ATTACK)
		_run(a, b, 0.3)
		a.act(F.Act.DASH, Vector2(side, 0))
		_run(a, b, 0.8)
		print("옆 대시로 피하기 (%s): %s" % ["오른쪽" if side > 0 else "왼쪽", "피함" if a.hp == F.MAX_HP else "맞음"])
		a.free()
		b.free()
	quit()
