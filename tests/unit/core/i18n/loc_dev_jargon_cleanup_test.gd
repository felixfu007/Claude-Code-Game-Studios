# 玩家可見開發用語清理 —— localization-infrastructure story-004 A 節。
# (production/epics/localization-infrastructure/story-004-dev-jargon-cleanup.md)
#
# 🔴 甲類例外(.claude/rules/test-standards.md 2026-09-16 裁決):本檔以 FileAccess 唯讀
# assets/data/locales/strings.csv 與 assets/data/cards/vs0N_cards.txt / vs0N_card_text.txt
# (皆為已進版控的真實資料檔,不寫入、不讀 user:// 或暫存目錄)。不能用注入取代的理由:
# 斷言對象就是「這些真實資料檔有沒有殘留開發用語 / 漏列牌面文字」;寫死的假資料抓不到
# 資料檔被改回舊字或漏列。⚠️ 本檔不證明窮盡:用 Loc.localize 動態組字、或執行期才組出的
# 玩家可見字串,不在掃描視野內。
#
# 排除清單(殘留掃描):
#   - support.sc* 與 campfire.line.*:對話原稿,角色台詞可能合法含英文縮寫之外的字樣(實測目前零命中,
#     排除是依工作單規格保留空間,不是因為有命中)。
#   - 含 `_wip.` 的 key:殼畫面「製作中」字樣,工作單明載本單不碰。
# 按鍵提示列:目前實測零命中,故未另設排除。
#
# 敏感度證明:偵測邏輯拆成純函式 _find_jargon_hits / _find_halfwidth_hits,
# test_sensitivity_proof_* 餵 in-test 假列,證明植入 Φ / ATK / 半形逗號時會被抓到(不碰檔案系統)。
extends GdUnitTestSuite

const _STRINGS_PATH: String = "res://assets/data/locales/strings.csv"
const _Integrity := preload("res://tests/unit/core/i18n/locale_data_integrity_test.gd")
const _FORBIDDEN: PackedStringArray = ["UX-", "Φ", "Δ", "ATK", "DEF", "HP", "MP", "權威", "寫入"]
const _EXCLUDED_PREFIXES: PackedStringArray = ["support.sc", "campfire.line."]
const _HALF_PUNCT: String = ",?!():;"


static func _is_cjk(ch: String) -> bool:
	if ch.is_empty():
		return false
	var c: int = ch.unicode_at(0)
	return (c >= 0x4e00 and c <= 0x9fff) or (c >= 0x3000 and c <= 0x303f) or (c >= 0xff00 and c <= 0xffef)


static func _is_excluded(key: String) -> bool:
	if key.contains("_wip."):
		return true
	for p: String in _EXCLUDED_PREFIXES:
		if key.begins_with(p):
			return true
	return false


## 回傳 "key => 命中詞" 清單(空 = 乾淨)。
static func _find_jargon_hits(rows: Array[PackedStringArray]) -> PackedStringArray:
	var hits: PackedStringArray = []
	for row: PackedStringArray in rows:
		if row.size() < 2 or _is_excluded(row[0]):
			continue
		for word: String in _FORBIDDEN:
			if row[1].contains(word):
				hits.append("%s => %s" % [row[0], word])
	return hits


## 值欄中文字旁的半形 ,?!():; (不排除任何 key;對話與 UI 一律全形)。
static func _find_halfwidth_hits(rows: Array[PackedStringArray]) -> PackedStringArray:
	var hits: PackedStringArray = []
	for row: PackedStringArray in rows:
		if row.size() < 2:
			continue
		var v: String = row[1]
		for i: int in v.length():
			if _HALF_PUNCT.contains(v[i]):
				var before: bool = i > 0 and _is_cjk(v[i - 1])
				var after: bool = i + 1 < v.length() and _is_cjk(v[i + 1])
				if before or after:
					hits.append("%s => '%s'" % [row[0], v[i]])
					break
	return hits


static func _rows_of(text: String) -> Array[PackedStringArray]:
	return _Integrity._parse_csv_rows(text).slice(1)


func _real_rows() -> Array[PackedStringArray]:
	var f: FileAccess = FileAccess.open(_STRINGS_PATH, FileAccess.READ)
	if f == null:
		push_error("loc_dev_jargon_cleanup_test: 開不起來 %s" % _STRINGS_PATH)
		return [] as Array[PackedStringArray]
	var text: String = f.get_as_text()
	f.close()
	return _rows_of(text)


func test_strings_csv_no_dev_jargon_residue_outside_exclusions() -> void:
	var rows: Array[PackedStringArray] = _real_rows()
	assert_int(rows.size()).is_greater(100)
	var hits: PackedStringArray = _find_jargon_hits(rows)
	assert_array(Array(hits)).append_failure_message("開發用語殘留:%s" % ", ".join(hits)).is_empty()


func test_strings_csv_no_halfwidth_punctuation_beside_cjk() -> void:
	var rows: Array[PackedStringArray] = _real_rows()
	assert_int(rows.size()).is_greater(100)
	var hits: PackedStringArray = _find_halfwidth_hits(rows)
	assert_array(Array(hits)).append_failure_message("半形標點殘留:%s" % ", ".join(hits)).is_empty()


func test_strings_csv_maybe_dead_badge_at_most_four_characters() -> void:
	var badge: String = ""
	for row: PackedStringArray in _real_rows():
		if row[0] == "deck.badge.maybe_dead":
			badge = row[1]
	assert_int(badge.length()).is_between(1, 4)


func test_sensitivity_proof_jargon_detector_catches_planted_phi_and_atk() -> void:
	var rows: Array[PackedStringArray] = _rows_of("keys,zh_TW\nx.a,Φ：%s\nx.b,攻擊 ATK\nx.c,乾淨\nsupport.sc01.line01,排除 HP\n")
	var hits: PackedStringArray = _find_jargon_hits(rows)
	assert_int(hits.size()).is_equal(2)
	assert_bool(hits.has("x.a => Φ")).is_true()
	assert_bool(hits.has("x.b => ATK")).is_true()


func test_sensitivity_proof_halfwidth_detector_catches_planted_comma() -> void:
	var rows: Array[PackedStringArray] = _rows_of("keys,zh_TW\nx.a,\"你好,世界\"\nx.b,\"你好，世界\"\nx.c,數字 1,000\n")
	var hits: PackedStringArray = _find_halfwidth_hits(rows)
	assert_int(hits.size()).is_equal(1)
	assert_bool(hits[0].begins_with("x.a")).is_true()


# --- 牌面文字完整性 ---

func _read_text(path: String) -> String:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("loc_dev_jargon_cleanup_test: 開不起來 %s" % path)
		return ""
	var t: String = f.get_as_text()
	f.close()
	return t


static func _card_ids_of(text: String) -> PackedStringArray:
	var ids: PackedStringArray = []
	for line: String in text.split("\n"):
		var l: String = line.strip_edges()
		if l.is_empty() or l.begins_with("#"):
			continue
		ids.append(l.split(",")[0])
	return ids


func test_every_production_card_id_has_face_text() -> void:
	var checked: int = 0
	for n: int in range(1, 6):
		var cards: PackedStringArray = _card_ids_of(_read_text("res://assets/data/cards/vs0%d_cards.txt" % n))
		var faces: Dictionary[String, String] = CardText.flavor_texts_from_text(
			_read_text("res://assets/data/cards/vs0%d_card_text.txt" % n))
		assert_int(cards.size()).is_greater(0)
		for id: String in cards:
			checked += 1
			assert_bool(faces.has(id) and not String(faces[id]).is_empty()) \
				.append_failure_message("vs0%d 的牌 %s 沒有牌面文字" % [n, id]).is_true()
	assert_int(checked).is_greater(0)


func test_format_title_empty_face_text_never_returns_card_id() -> void:
	var title: String = CardConfirmPanel._format_title("card_06", "")
	assert_str(title).is_equal(Loc.localize(&"battle.card_confirm.title_fallback"))
	assert_str(title).is_not_equal("card_06")
	assert_bool(title.contains("card_")).is_false()


func test_format_title_with_face_text_returns_face_text() -> void:
	assert_str(CardConfirmPanel._format_title("card_06", "付出 2 點血")).is_equal("付出 2 點血")
