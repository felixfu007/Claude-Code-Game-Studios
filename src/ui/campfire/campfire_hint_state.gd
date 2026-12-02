class_name CampfireHintState
extends RefCounted
## 營火畫面「本次遊玩」的一次性提示狀態(campfire story-007,AC6)。只存在記憶體。
##
## 「關係不變」的說明句在本次遊玩第一次出現時顯示一次;新遊戲後重新算第一次。
## 重設點:[method SceneRouter.enter_battle] 在第 1 場進場時呼叫 [method reset]
## (第 1 場進場之前,本戰役不可能已有營火)。
## ⚠️ 與 [CampaignProgress] 同形的 static 狀態(.claude/rules/gameplay-code.md 的已知張力,
## 見 campaign_progress.gd 檔頭);較乾淨的做法是把旗標放進 CampaignProgress.reset_campaign(),
## 但該檔不在 story-007 的 Affected Files,已於交回報告提出。

static var _no_change_hint_shown: bool = false
## 短句輪替計數(story-010):"pair|action" -> 本次遊玩已做次數。新遊戲同一個重設點歸零。
static var _line_counts: Dictionary = {}


## 說明句是否已顯示過。
static func no_change_hint_shown() -> bool:
	return _no_change_hint_shown


## 標記已顯示。
static func mark_no_change_hint_shown() -> void:
	_no_change_hint_shown = true


## 重設為「還沒顯示過」(新遊戲 / 測試收尾)。
static func reset() -> void:
	_no_change_hint_shown = false
	_line_counts.clear()


## 這一組這個動作本次遊玩已做過幾次(輪替依據)。
static func line_count(pair_token: String, action_token: String) -> int:
	return int(_line_counts.get(pair_token + "|" + action_token, 0))


## 記一次(確認寫入成功後呼叫)。
static func mark_line_done(pair_token: String, action_token: String) -> void:
	var k: String = pair_token + "|" + action_token
	_line_counts[k] = int(_line_counts.get(k, 0)) + 1
