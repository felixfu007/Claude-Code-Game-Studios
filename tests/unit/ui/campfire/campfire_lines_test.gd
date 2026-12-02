# production/epics/campfire/story-010-campfire-text-and-card-strings.md —— AC1 / AC2 / L3(資料層)
#
# 檔案存取聲明(.claude/rules/test-standards.md 兩項登記例外):
# ①甲類 —— 唯讀 assets/data/campfire/campfire_lines.txt 與 assets/data/locales/strings.csv(經 TranslationServer);
# ②乙類 —— 唯讀 src/ui/**/*.gd 原始碼文字,掃出營火/牌組編輯/標題/戰敗畫面用到的字串鍵。
# ⚠️ 不證明窮盡:乙類只抓字面 &"..." 鍵;動態組出來的鍵(例:依動作拼的短句鍵)不在掃描視野內,
# 短句鍵由甲類逐列驗證。
extends GdUnitTestSuite

const _PAIRS: Array[String] = [
	"c1_c2", "c1_c3", "c1_c4", "c1_c5", "c2_c3", "c2_c4", "c2_c5", "c3_c4", "c3_c5", "c4_c5",
]
const _ACTIONS: Array[String] = ["care", "question"]
const _KEY_PATTERN: String = "&\"((?:campfire|deck|shell\\.title|battle\\.result\\.defeat)\\.[a-z0-9_.]+)\""


## 缺哪些「配對 × 動作 × 句序」組合(AC2 的判定本體,mutant 也走這裡)。
func _missing_combinations(lines: CampfireLines) -> Array[String]:
	var missing: Array[String] = []
	for pair: String in _PAIRS:
		for action: String in _ACTIONS:
			for n: int in range(1, CampfireLines.LINES_PER_ACTION + 1):
				if lines.lookup(pair, action, n).is_empty():
					missing.append("%s/%s/%d" % [pair, action, n])
	return missing


func _pair_members(pair: String) -> Array[int]:
	var parts: PackedStringArray = pair.trim_prefix("c").split("_c")
	return [int(parts[0]), int(parts[1])]


func _scan_gd_files(dir_path: String, out: Array[String]) -> void:
	for sub: String in DirAccess.get_directories_at(dir_path):
		_scan_gd_files(dir_path.path_join(sub), out)
	for f: String in DirAccess.get_files_at(dir_path):
		if f.ends_with(".gd"):
			out.append(dir_path.path_join(f))


func test_campfire_lines_every_pair_and_action_has_both_lines() -> void:
	var lines: CampfireLines = CampfireLines.from_file()
	assert_object(lines).is_not_null()
	assert_array(_missing_combinations(lines)).is_empty()
	assert_int(lines.size()).is_equal(40)


func test_campfire_lines_speaker_is_one_of_the_pair_and_key_has_text() -> void:
	var lines: CampfireLines = CampfireLines.from_file()
	assert_object(lines).is_not_null()
	for row: Dictionary in lines.all_rows():
		var members: Array[int] = _pair_members(row["pair"])
		assert_bool(members.has(int(row["speaker"]))).append_failure_message(
			"說話者不屬於該配對:%s" % str(row)
		).is_true()
		var key: StringName = row["key"]
		assert_str(String(key)).is_equal("campfire.line.%s.%s.%d" % [row["pair"], row["action"], row["n"]])
		assert_bool(Loc.is_missing(key, String(TranslationServer.translate(key)))).append_failure_message(
			"strings.csv 缺鍵:%s" % String(key)
		).is_false()


## 說話者來自資料而非推導:草稿表中「n=1 不是低編號說」的列(2026-12-02 UX 稽核點名)。
func test_campfire_lines_speaker_comes_from_data_not_from_line_number() -> void:
	var lines: CampfireLines = CampfireLines.from_file()
	assert_object(lines).is_not_null()
	assert_int(lines.lookup("c3_c4", "care", 1)["speaker"]).is_equal(4)
	assert_int(lines.lookup("c3_c4", "care", 2)["speaker"]).is_equal(3)
	assert_int(lines.lookup("c3_c4", "question", 1)["speaker"]).is_equal(4)
	assert_int(lines.lookup("c3_c4", "question", 2)["speaker"]).is_equal(3)
	assert_int(lines.lookup("c3_c5", "care", 1)["speaker"]).is_equal(5)
	assert_int(lines.lookup("c1_c2", "care", 1)["speaker"]).is_equal(1)


func test_campfire_lines_rotation_number_alternates_one_two() -> void:
	assert_int(CampfireLines.line_number_for_count(0)).is_equal(1)
	assert_int(CampfireLines.line_number_for_count(1)).is_equal(2)
	assert_int(CampfireLines.line_number_for_count(2)).is_equal(1)
	assert_int(CampfireLines.line_number_for_count(3)).is_equal(2)


func test_campfire_lines_parser_rejects_bad_and_duplicate_rows() -> void:
	assert_object(CampfireLines.from_text("c1_c2,care,x,1,k")).is_null()
	assert_object(CampfireLines.from_text("c1_c2,care,1,1")).is_null()
	assert_object(CampfireLines.from_text("c1_c2,care,1,1,k\nc1_c2,care,1,2,k2")).is_null()
	assert_object(CampfireLines.from_text("# only comment\n\n")).is_not_null()


## AC1:營火/牌組編輯/標題/戰敗畫面原始碼用到的每個字面鍵都有值。
func test_every_campfire_deck_title_defeat_key_used_in_source_exists_in_strings() -> void:
	var files: Array[String] = []
	_scan_gd_files("res://src/ui", files)
	var re: RegEx = RegEx.create_from_string(_KEY_PATTERN)
	var seen: Dictionary = {}
	for path: String in files:
		for m: RegExMatch in re.search_all(FileAccess.get_file_as_string(path)):
			seen[m.get_string(1)] = path
	assert_int(seen.size()).append_failure_message("掃描沒找到任何鍵,正則或路徑壞了").is_greater(20)
	for key: String in seen.keys():
		var sn: StringName = StringName(key)
		assert_bool(Loc.is_missing(sn, String(TranslationServer.translate(sn)))).append_failure_message(
			"strings.csv 缺鍵:%s(用在 %s)" % [key, seen[key]]
		).is_false()


# ---- 敏感度證明(常駐)----------------------------------------------------------

func test_sensitivity_proof_missing_pair_is_caught_by_ac2() -> void:
	var text: String = FileAccess.get_file_as_string(CampfireLines.DATA_PATH)
	var kept: PackedStringArray = []
	for l: String in text.split("\n"):
		if not l.begins_with("c4_c5,question,"):
			kept.append(l)
	var lines: CampfireLines = CampfireLines.from_text("\n".join(kept))
	assert_object(lines).is_not_null()
	assert_array(_missing_combinations(lines)).contains_exactly(["c4_c5/question/1", "c4_c5/question/2"])
