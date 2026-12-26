extends SceneTree
## Every unit knows its army; the Chinese ratings change the fighting, the Japanese ones do not.

var bad := 0
var n := 0


func _check(ok: bool, what: String) -> void:
	n += 1
	if not ok:
		bad += 1
		print("没通过  ", what)


func _init() -> void:
	for b in ["shanghai_1937", "luodian_1937", "dachang_1937", "hangzhouwan_1937"]:
		var s := BattleState.load_battle("res://battles/" + b, 1)
		for u in s.units:
			_check(u.army != "" and u.army_name != "" and u.good != "", "%s %s 有所属的军队和擅长" % [b, u.id])
			if u.side == BattleState.ENEMY:
				_check(s.skill(u) == 1.0 and s.toughness(u) == 1.0 and s.move_bonus(u) == 0, "%s %s 日军不受评分影响" % [b, u.id])
	var d := BattleState.load_battle("res://battles/dachang_1937", 1)
	var chuan := d.unit("c134")
	var gui := d.unit("c517")
	_check(chuan.army == "sichuan" and d.toughness(chuan) < d.toughness(gui), "川军防守强：受到的伤害比桂军少")
	var day := d.skill(chuan)
	_check(day < 1.0, "川军装备差：白天火力弱")
	d.turn = 2
	_check(d.is_night() and d.skill(chuan) > day, "川军夜里打得比白天好")
	d.turn = 1
	_check(gui.army == "guangxi" and d.move_bonus(gui) == 0, "走得快慢只写在说明里，不改移动力")
	var s1 := BattleState.load_battle("res://battles/shanghai_1937", 1)
	_check(s1.unit("c528").army == "german" and s1.skill(s1.unit("c528")) > s1.skill(s1.unit("c98")), "德械师火力比别的部队强")
	print("军队评分测试：%d 项，%d 项没通过" % [n, bad])
	quit()
