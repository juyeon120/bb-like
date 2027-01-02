extends RefCounted
## 그와 나 사이. 화면에 수치는 없다. 판이 끝나도 남는다.

const PATH := "user://bond.cfg"

var nights := 0              # 함께 오른 밤 (지금은 한 판 = 한 밤)
var knowing := 0             # 앎: 그가 나를 아는 정도. 쌓이기만 한다.
var trust := 0.0             # 믿음: 쌓이고, 깨진다.
var betrayal_nights := 0     # 배신 뒤 남은 차가운 밤
var said_you_again := false
var last_played := 0         # 마지막으로 오른 때 (유닉스 초)
var late := false            # 오랜만에 왔다. 이번에 처음 만나면 그가 안다.

var _save := true


func load_from_disk() -> void:
	# 테스트는 실제 기록을 건드리지 않는다.
	if "--no-save" in OS.get_cmdline_user_args():
		_save = false
		return
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return
	nights = c.get_value("bond", "nights", 0)
	knowing = c.get_value("bond", "knowing", 0)
	trust = c.get_value("bond", "trust", 0.0)
	betrayal_nights = c.get_value("bond", "betrayal_nights", 0)
	said_you_again = c.get_value("bond", "said_you_again", false)
	last_played = c.get_value("bond", "last_played", 0)
	var now := int(Time.get_unix_time_from_system())
	late = last_played > 0 and now - last_played > 6 * 3600


func save() -> void:
	if not _save:
		return
	var c := ConfigFile.new()
	c.set_value("bond", "nights", nights)
	c.set_value("bond", "knowing", knowing)
	c.set_value("bond", "trust", trust)
	c.set_value("bond", "betrayal_nights", betrayal_nights)
	c.set_value("bond", "said_you_again", said_you_again)
	c.set_value("bond", "last_played", last_played)
	c.save(PATH)


## 1: 적  2: 낯익음  3: 놀이
func stage() -> int:
	if betrayal_nights > 0:
		return 1
	if nights >= 6 and trust >= 4.0:
		return 3
	if nights >= 3:
		return 2
	return 1


func dogs_gone() -> bool:
	return betrayal_nights > 0


## 개 한 마리가 내 쪽에 엎드린다.
func dog_by_me() -> bool:
	return stage() >= 3 and trust >= 6.0


func end_night() -> void:
	nights += 1
	knowing += 1
	if betrayal_nights > 0:
		betrayal_nights -= 1
	last_played = int(Time.get_unix_time_from_system())
	late = false
	save()


func add_trust(x: float) -> void:
	trust = clampf(trust + x, -5.0, 20.0)
	save()


## 칼을 내린 그를 벴다.
func betray() -> void:
	trust = -3.0
	betrayal_nights = 5
	save()


func reset() -> void:
	nights = 0
	knowing = 0
	trust = 0.0
	betrayal_nights = 0
	said_you_again = false
	last_played = 0
	late = false
	save()


func debug_text() -> String:
	var names := ["", "enemy", "familiar", "play"]
	return "night %d · trust %.1f · knowing %d · stage %s%s" % [nights, trust, knowing, names[stage()], " · betrayed %d" % betrayal_nights if betrayal_nights > 0 else ""]
