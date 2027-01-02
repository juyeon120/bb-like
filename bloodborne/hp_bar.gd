extends Control
## 체력. 가는 선 하나. 숫자도 이름도 없다.
## 밝은 선: 지금의 숨. 흐린 선: 숨을 고르면 돌아올 만큼. 붉은 조각: 방금 깎인 자리. 빈 자리: 돌아오지 않는 상처.

const BONE := Color(0.87, 0.85, 0.79)
const BLOOD := Color(0.7, 0.05, 0.04)

var who = null
var width := 240.0
var centered := false    # 가운데에서 양쪽으로 뻗는다. 깎이면 양 끝에서 안으로 줄어든다.

var _seen := 1.0
var _chip := 1.0
var _chip_hold := 0.0
var _flare := 0.0
var _shake := 0.0
var _t := 0.0


func _process(delta: float) -> void:
	if who == null:
		return
	var f := clampf(who.hp / who.MAX_HP, 0.0, 1.0)
	if f < _seen - 0.002:
		# 깎였다: 선이 떨고, 끝이 번쩍이고, 깎인 자리가 붉게 남는다.
		_flare = 1.0
		_shake = clampf((_seen - f) * 5.0 + 0.3, 0.0, 1.0)
		_chip_hold = 0.55
	_seen = f
	if _chip < f:
		_chip = f
	elif _chip_hold > 0.0:
		_chip_hold -= delta
	else:
		_chip = move_toward(_chip, f, delta * 0.4)
	_flare = move_toward(_flare, 0.0, delta * 2.6)
	_shake = move_toward(_shake, 0.0, delta * 4.5)
	_t += delta
	queue_redraw()


## 처음 상태로.
func reset() -> void:
	_seen = 1.0
	_chip = 1.0
	_chip_hold = 0.0
	_flare = 0.0
	_shake = 0.0


func _draw() -> void:
	if who == null:
		return
	var off := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 5.0 * _shake
	draw_set_transform(off)
	var f := _seen
	var cap := clampf(who.cap / who.MAX_HP, 0.0, 1.0)
	# 바탕: 머리카락 같은 선.
	_seg(0.0, 1.0, 1.0, Color(BONE, 0.12))
	# 숨을 고르면 돌아올 만큼.
	_seg(0.0, cap, 1.0, Color(BONE, 0.34))
	# 방금 깎인 자리.
	if _chip > f:
		_seg(f, _chip, 3.0, Color(BLOOD, 0.95))
	# 지금의 숨. 한 번 더 베이면 끝일 때는 붉게 뛴다.
	var col := BONE
	if who.hp <= who.heavy_damage:
		col = BONE.lerp(BLOOD, 0.55 + 0.3 * sin(_t * 5.0))
	col = col.lerp(Color(1, 1, 1), 0.8 * _flare)
	_seg(0.0, f, 3.0, Color(col, 0.94))
	# 돌아오지 않는 상처가 시작되는 자리.
	if cap < 0.995:
		for x in _edges(cap):
			draw_line(Vector2(x, -3.0), Vector2(x, 3.0), Color(BONE, 0.4), 1.0)
	# 숨의 끝: 짧은 눈금. 맞는 순간 길게 번쩍인다.
	var tick := 5.0 + 9.0 * _flare
	for x in _edges(f):
		draw_line(Vector2(x, -tick), Vector2(x, tick), Color(1.0, 0.98, 0.94, 0.75 + 0.25 * _flare), 1.0 + _flare)
	# 양 끝의 작은 마름모.
	for x in [-11.0, width + 11.0]:
		var pts := PackedVector2Array([Vector2(x, -3.5), Vector2(x + 3.5, 0.0), Vector2(x, 3.5), Vector2(x - 3.5, 0.0)])
		draw_colored_polygon(pts, Color(BONE, 0.5))


func _edges(f: float) -> Array:
	if centered:
		return [width * 0.5 - width * 0.5 * f, width * 0.5 + width * 0.5 * f]
	return [width * f]


func _seg(a: float, b: float, thick: float, c: Color) -> void:
	if b <= a:
		return
	if centered:
		var mid := width * 0.5
		if a <= 0.0:
			draw_rect(Rect2(mid - mid * b, -thick * 0.5, width * b, thick), c)
		else:
			draw_rect(Rect2(mid - mid * b, -thick * 0.5, mid * (b - a), thick), c)
			draw_rect(Rect2(mid + mid * a, -thick * 0.5, mid * (b - a), thick), c)
	else:
		draw_rect(Rect2(width * a, -thick * 0.5, width * (b - a), thick), c)
