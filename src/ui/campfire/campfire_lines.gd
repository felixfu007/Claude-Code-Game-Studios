class_name CampfireLines
extends RefCounted
## 營火短句資料表(campfire story-010)。把「配對 + 動作 + 句序」對到「說話者 roster id + 字串鍵」。
##
## 說話者逐句存在資料檔,**不由句序 n 推導**(草稿表的說話者欄有不符「n=1 低編號說」的列)。
## 句子文字在 strings.csv,本類只存鍵。資料檔副檔名為 .txt(不可 .csv,否則被當翻譯匯入)。
## 檔案欄位:pair,action,n,speaker_roster_id,string_key;`#` 開頭為註解。

const DATA_PATH: String = "res://assets/data/campfire/campfire_lines.txt"
## 每組每動作的句數(輪替的模數)。
const LINES_PER_ACTION: int = 2

## 「pair|action|n」 -> {speaker: int, key: StringName}
var _entries: Dictionary = {}


## 讀檔;失敗(開不起來或格式錯)回 null 並 push_error。
static func from_file(path: String = DATA_PATH) -> CampfireLines:
	if not FileAccess.file_exists(path):
		push_error("CampfireLines: data file missing: %s" % path)
		return null
	return from_text(FileAccess.get_file_as_string(path))


## 解析文字;任何一列格式錯誤整份回 null(不靜默吞列)。
static func from_text(text: String) -> CampfireLines:
	var result: CampfireLines = CampfireLines.new()
	for raw: String in text.split("\n"):
		var line: String = raw.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		var cols: PackedStringArray = line.split(",")
		if cols.size() != 5 or not cols[2].is_valid_int() or not cols[3].is_valid_int():
			push_error("CampfireLines: bad row: %s" % line)
			return null
		var entry_key: String = _entry_key(cols[0], cols[1], int(cols[2]))
		if result._entries.has(entry_key):
			push_error("CampfireLines: duplicate row: %s" % line)
			return null
		result._entries[entry_key] = {"speaker": int(cols[3]), "key": StringName(cols[4])}
	return result


## 配對代號:c{低編號}_c{高編號},編號為 roster id(1~5),與 [enum AffinityTypes.Pair] 列舉名小寫一致。
static func pair_token(roster_a: int, roster_b: int) -> String:
	return "c%d_c%d" % [mini(roster_a, roster_b), maxi(roster_a, roster_b)]


## 動作代號。
static func action_token(is_care: bool) -> String:
	return "care" if is_care else "question"


## 輪替用句序(1 起算):已做次數 0 -> 1,1 -> 2,2 -> 1 ……
static func line_number_for_count(done_count: int) -> int:
	return done_count % LINES_PER_ACTION + 1


## 查一句;沒有回空 Dictionary。
func lookup(pair: String, action: String, n: int) -> Dictionary:
	return _entries.get(_entry_key(pair, action, n), {})


## 全部列數(測試用)。
func size() -> int:
	return _entries.size()


## 全部列(測試用):Array of {pair, action, n, speaker, key}。
func all_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for entry_key: String in _entries.keys():
		var parts: PackedStringArray = entry_key.split("|")
		var e: Dictionary = _entries[entry_key]
		rows.append({"pair": parts[0], "action": parts[1], "n": int(parts[2]), "speaker": e["speaker"], "key": e["key"]})
	return rows


static func _entry_key(pair: String, action: String, n: int) -> String:
	return "%s|%s|%d" % [pair, action, n]
