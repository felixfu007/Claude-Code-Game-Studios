## 開場/結尾「頁面順序表」(assets/data/narrative/story_pages.txt)的解析器。
##
## 純 RefCounted/靜態函式。解析函式吃字串、不碰檔案、不碰 Loc;讀檔由另一個薄函式負責
## (比照 [SupportConversationScript] 的「解析與讀檔分離」慣例)。
## 回答的問題只有一個:給 sequence_id -> 依 seq 排序的 (speaker, text_key)。
##
## 設計來源:production/epics/game-shell/story-011-opening-sequence-data-and-player.md
## 設計意圖:改說話者、增刪一頁只動資料檔,不動任何 .gd。
class_name StoryPagesScript
extends RefCounted

## 每列固定欄位數:sequence_id,seq,speaker,text_key
const FIELD_COUNT: int = 4

## speaker 合法值:空 = 旁白、doll = 人偶。
const SPEAKER_NARRATOR: StringName = &""
const SPEAKER_DOLL: StringName = &"doll"

## 單頁結果的鍵名。
const KEY_SPEAKER: String = "speaker"
const KEY_TEXT_KEY: String = "text_key"

const DEFAULT_PATH: String = "res://assets/data/narrative/story_pages.txt"


## 讀檔並解析,回傳 [param sequence_id] 的頁面。檔案打不開 -> push_error + 空陣列。
static func pages_from_file(path: String, sequence_id: String) -> Array[Dictionary]:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("StoryPagesScript.pages_from_file: cannot open '%s'" % path)
		return []
	var text: String = file.get_as_text()
	file.close()
	return pages_from_text(text, sequence_id)


## 解析整張表並回傳 [param sequence_id] 的頁面,依 seq 由小到大。
## 元素為 [code]{speaker: StringName, text_key: String}[/code]。
##
## 任一列有問題(欄位數不是 4、seq 非整數、同一 sequence_id 內 seq 重複、speaker 不是空也不是
## doll、text_key 為空)或要求的 sequence_id 不存在 -> push_error 並回傳空陣列。
## 🔴 用 push_error + 明確 return,不用 assert()(release 匯出會整句移除 assert,
## 而本函式的輸入是外部資料檔)。
static func pages_from_text(text: String, sequence_id: String) -> Array[Dictionary]:
	var by_id: Dictionary = {}  # String -> Array of {seq:int, speaker, text_key}
	var seen: Dictionary = {}  # "id|seq" -> true
	var line_number: int = 0
	for raw_line: String in text.split("\n"):
		line_number += 1
		var line: String = raw_line.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		var fields: PackedStringArray = line.split(",")
		if fields.size() != FIELD_COUNT:
			return _reject("expected %d fields, got %d" % [FIELD_COUNT, fields.size()], line_number, line)
		var row_id: String = fields[0].strip_edges()
		if row_id.is_empty():
			return _reject("empty sequence_id", line_number, line)
		var seq_text: String = fields[1].strip_edges()
		if not seq_text.is_valid_int():
			return _reject("seq '%s' is not an integer" % seq_text, line_number, line)
		var seq: int = seq_text.to_int()
		var speaker_text: String = fields[2].strip_edges()
		if speaker_text != String(SPEAKER_NARRATOR) and speaker_text != String(SPEAKER_DOLL):
			return _reject("speaker '%s' is neither empty nor 'doll'" % speaker_text, line_number, line)
		var text_key: String = fields[3].strip_edges()
		if text_key.is_empty():
			return _reject("empty text_key", line_number, line)
		var seen_key: String = "%s|%d" % [row_id, seq]
		if seen.has(seen_key):
			return _reject("duplicate seq %d in sequence '%s'" % [seq, row_id], line_number, line)
		seen[seen_key] = true
		if not by_id.has(row_id):
			by_id[row_id] = []
		(by_id[row_id] as Array).append({"seq": seq, KEY_SPEAKER: StringName(speaker_text), KEY_TEXT_KEY: text_key})
	if not by_id.has(sequence_id):
		push_error("StoryPagesScript.pages_from_text: unknown sequence_id '%s'" % sequence_id)
		return []
	var rows: Array = by_id[sequence_id]
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["seq"]) < int(b["seq"]))
	var pages: Array[Dictionary] = []
	for row: Dictionary in rows:
		pages.append({KEY_SPEAKER: row[KEY_SPEAKER], KEY_TEXT_KEY: row[KEY_TEXT_KEY]})
	return pages


static func _reject(reason: String, line_number: int, line: String) -> Array[Dictionary]:
	push_error("StoryPagesScript.pages_from_text: aborting -- %s at line %d: %s" % [reason, line_number, line])
	return []
