# 管理者裁決 rulings-2026-12-03 #17:第 5 場敵人 +5%,第 4 場不動。
# 鎖住「vs05 每隻 E1~E5 的 hp/atk/def 皆 >= vs04 同 code_name,且整體嚴格較強」。
# 🔴 資料檔讀取例外:讀版控唯讀固定資料 assets/data/units/*(test-standards.md 登記例外①)。
# 屬甲類(真實資料檔);敏感度證明屬 A′ 類(無類別可注入錯誤版本),改以手動改回舊值驗紅(見提交說明),不留常駐間諜。
# ⚠️ 不證明窮盡:只比對 hp_max/atk/def 三欄與 E1~E5 五個 code_name,不涵蓋 mp/射程/座標。
extends GdUnitTestSuite

const _CODES: Array[String] = ["E1", "E2", "E3", "E4", "E5"]


func _enemy_by_code(name: String) -> Dictionary:
	var path: String = "res://assets/data/units/%s_roster.txt" % name
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	assert_object(f).is_not_null()
	var out: Dictionary = {}
	for u: Unit in Unit.roster_from_text(f.get_as_text()):
		if u.faction == Unit.Faction.ENEMY:
			out[u.code_name] = u
	return out


func test_vs05_every_enemy_at_least_vs04_and_total_strictly_stronger() -> void:
	var vs04: Dictionary = _enemy_by_code("vs04")
	var vs05: Dictionary = _enemy_by_code("vs05")
	var total_diff: int = 0
	for code: String in _CODES:
		assert_bool(vs04.has(code) and vs05.has(code)).append_failure_message(
			"缺 %s" % code
		).is_true()
		var a: Unit = vs04[code]
		var b: Unit = vs05[code]
		assert_bool(b.hp_max >= a.hp_max and b.atk >= a.atk and b.def >= a.def).append_failure_message(
			"%s vs05(%d/%d/%d) 弱於 vs04(%d/%d/%d)" % [code, b.hp_max, b.atk, b.def, a.hp_max, a.atk, a.def]
		).is_true()
		total_diff += (b.hp_max - a.hp_max) + (b.atk - a.atk) + (b.def - a.def)
	assert_int(total_diff).is_greater(0)
