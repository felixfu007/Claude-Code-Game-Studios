## 戰役進度持有者 —— production/epics/game-shell/
## story-003-campaign-flow-and-transition-slots.md「開工前查核三」甲案。
##
## [b]形狀直接比照 [code]src/core/settings/game_settings.gd[/code][/b]
## (static var + reset_for_test(),同一天稍早由 story-002 落地並通過驗收)——
## 本檔不重新推導「為什麼不是 Autoload」,理由與該檔完全相同:
## 1. 新增 Autoload 需同步修改既有文件
##    [code].claude/docs/technical-preferences.md[/code] 的 Autoload 表,
##    依 2026-10-12 管理者裁決,改動既有文件須先問管理者。
## 2. 存檔系統(第三條路)已明確不在 12 個月範圍內(ADR-0004 仍 Proposed)。
## 3. 本類別只有一個整數欄位,沒有初始化順序或跨單例依賴需求。
##
## [b]已知代價(與 GameSettings 相同的兩項,裁決接受,寫成 doc comment 不是
## 讓下一個人以為它壞了)[/b]:
## 1. 跨啟動不持久化 —— 重啟遊戲回到 [constant FIRST_MISSION_INDEX]。
## 2. 跨測試共用狀態 —— 任何呼叫 [method advance_on_victory] 的測試都必須在收尾
##    呼叫 [method reset_for_test],否則會污染同一次 headless 執行期間依賴預設值
##    的其他測試。
##
## [b]本輪範圍縮減(協調者 2026-10-19 裁決)[/b]:本檔只做「目前第幾場」的純狀態
## 追蹤,[b]不接 [code]src/ui/battle/battle_screen.gd[/code][/b] —— AC7(戰鬥結束
## 後真的切到下一場)、AC8(來回切換迴歸鎖)本輪不做,誠實登記於任務報告,不是
## 遺漏。
##
## 🔴 [b]第三輪接線(2026-10-19,production/epics/support-conversation/
## story-003-cross-mission-affinity-continuity.md「下一輪接線」)[/b]:本檔掛載
## [CampaignAffinityLedger] 靜態持有 —— 持有者選「甲」:既有的戰役層靜態持有者
## 多帶一份資料,不是開第三個靜態狀態持有者(2026-10-19 裁決④的例外名單維持
## [code]GameSettings[/code]/[code]CampaignProgress[/code] 兩項不變,「再要第三個,
## 請重新裁決」)。
##
## 🔴 [b]結構防線(上一輪實作者主動揭露的陷阱的答案)[/b]:上一輪的
## [code]campaign_affinity_ledger.gd[/code] 文件註解明文警告「[method
## CampaignAffinityLedger.begin_mission] 忘了呼叫,本類別結構上偵測不到」。
## [method start_mission_affinity_ledger] 是本類別對外公開、唯一能取得
## [CampaignAffinityLedger] 參照的入口,且內部必定先呼叫
## [method CampaignAffinityLedger.begin_mission] 才回傳——呼叫端沒有任何管道能
## 拿到一個「沒 begin 過」的 ledger,這個陷阱因此在本層被結構性排除,不依賴
## 呼叫端自律。[method rollback_on_defeat] 同理直接操作
## [member _affinity_ledger],不對外暴露另一條能繞過 [method start_mission_affinity_ledger]
## 的存取路徑。
##
## ⚠️ [b]已知規則張力,誠實登記[/b]:[code].claude/rules/gameplay-code.md[/code]
## 明文「No static singletons for game state — use dependency injection」。本檔
## 與 [code]game_settings.gd[/code] 一樣是 static var,嚴格而言與該條文字相牴觸——
## 但本次做法由協調者直接裁決指定(逐字「這個選擇由我負責,不必再評估」),
## 且與今天稍早已驗收的 story-002 同一形狀。本處只誠實記錄這個張力存在,供
## [code]lead-programmer[/code] 日後評估是否需要修訂該條規則或登記專案級例外,
## 不在本檔自行裁決。
class_name CampaignProgress
extends RefCounted

## 全新戰役的起始場次。
const FIRST_MISSION_INDEX: int = 1

## AC3「終態必須是明確的狀態,不是靜默停住」—— [method advance_on_victory] 的
## 回傳型別,讓呼叫端用型別分辨「前進到下一場」與「已到達戰役完成終態」,
## 不必自行比較內部計數器與場次總數。
enum AdvanceResult { ADVANCED, CAMPAIGN_COMPLETE }

static var _current_mission: int = FIRST_MISSION_INDEX

## campfire story-014:本次遊玩是否進過任一戰役場次(標題「繼續」的判斷依據)。
## 只存在記憶體;教學場不算(教學不經 [method start_mission_affinity_ledger])。
static var _has_entered_campaign_mission: bool = false

## 戰役層「到目前為止累積的好感度變化」——見本類別文件註解「第三輪接線」段。
## 腳本載入時就建構好一個空的 [CampaignAffinityLedger] 實例,終生只有這一個,
## 不會被重新指派([method reset_for_test] 呼叫的是它的
## [method CampaignAffinityLedger.clear],不是把這個變數換一個新實例)。
static var _affinity_ledger: CampaignAffinityLedger = CampaignAffinityLedger.new()

## campfire story-004:牌組與收藏區,比照 [member _affinity_ledger] 先例由本類別
## 掛成第二份靜態資料(管理者 2026-11-20 第 8 題:不算第三個靜態持有者)。
## 終生一個實例,[method reset_campaign] 呼叫它的 clear()。
static var _deck: CampaignDeck = CampaignDeckDefaultsLoader.load_defaults()


## campfire story-015:營火檢查點(戰敗選「回營火」用)。標記於 [method begin_campfire]。
## [member _campfire_mission] = 標記當下的場次;與 [method current_mission] 不同代表檢查點屬於別場(過期),
## [method has_campfire_checkpoint] 回 false —— 結構上不會把舊營火當成這一場的。
const NO_CAMPFIRE_MISSION: int = -1
static var _campfire_mission: int = NO_CAMPFIRE_MISSION
static var _campfire_deck_snapshot: Dictionary = {}
static var _campfire_conversation_ids: Array[String] = []
static var _campfire_pending_writes: Dictionary = {}


## 戰役層牌組(營火編牌、新卡入帳、戰鬥取已確認牌組都走這個實例)。
static func deck() -> CampaignDeck:
	return _deck


## 本次遊玩是否已進入過任一戰役場次([method reset_campaign] 後為 false)。
static func has_progress() -> bool:
	return _has_entered_campaign_mission


## 目前第幾場(1 起算)。
static func current_mission() -> int:
	return _current_mission


## 取得「這一場要注入 [member BattleScreen.campaign_ledger_override] 的累積記錄
## ledger」的唯一入口。🔴 內部必定先呼叫
## [method CampaignAffinityLedger.begin_mission] 才回傳——見本類別文件註解
## 「結構防線」段。呼叫端(未來的戰役流程控制器,或測試)每次要開始/重新開始
## 一場戰鬥時都呼叫本方法取得要注入的 ledger,不得自行持有另一條取得
## [CampaignAffinityLedger] 參照的管道。
static func start_mission_affinity_ledger() -> CampaignAffinityLedger:
	_has_entered_campaign_mission = true
	_affinity_ledger.begin_mission()
	return _affinity_ledger


## 唯讀快照:營火結算後的累積記錄【複本】,供編牌組畫面算「兩人目前關係」。
## 🔴 與 [method start_mission_affinity_ledger] 不同,本方法【不】呼叫 begin_mission(無副作用)。
## 回傳新建的 ledger(逐筆建新 Entry 重附加),呼叫端對它做 append/clear 或改 Entry 都碰不到內部記錄。
static func affinity_snapshot() -> CampaignAffinityLedger:
	var copy: CampaignAffinityLedger = CampaignAffinityLedger.new()
	for e: CampaignAffinityLedger.Entry in _affinity_ledger.records():
		copy.append(e.pair, e.m, e.source)
	return copy


## AC3(勝利推進)—— 前進到下一場。[param total_missions] 由呼叫端提供
## (資料驅動,AC2;本類別不內嵌任何寫死的關卡總數),若目前已是最後一場
## ([member _current_mission] >= [param total_missions]),不前進,回傳
## [constant AdvanceResult.CAMPAIGN_COMPLETE];否則前進一場並回傳
## [constant AdvanceResult.ADVANCED]。
static func advance_on_victory(total_missions: int) -> AdvanceResult:
	if _current_mission >= total_missions:
		return AdvanceResult.CAMPAIGN_COMPLETE
	_current_mission += 1
	return AdvanceResult.ADVANCED


## AC4(失敗回滾)—— 場次編號不前進,且本場透過 [method start_mission_affinity_ledger]
## 取得並寫入的戰役層累積記錄一併丟棄([method CampaignAffinityLedger.rollback_current_mission])。
##
## 🔴 第三輪前本函式只有 [code]pass[/code](場次編號本來就靠「不呼叫
## [method advance_on_victory]」維持不前進,不需要額外動作);語意對稱的理由
## 不變——讀程式碼的人看得出「場次編號部分是故意什麼都不做」,而不是漏寫了
## 應有的回滾邏輯。第三輪多做的是把累積記錄的回滾也收進同一個呼叫點,
## 因為兩者是「失敗時不留下這一場的痕跡」同一個語意的兩個部分。
static func rollback_on_defeat() -> void:
	_affinity_ledger.rollback_current_mission()



## campfire story-015 —— 進營火時標記檢查點:累積記錄基準點 + 牌組快照 + 該次營火要接的支援對話。
## 🔴 唯一呼叫點是 [method SceneRouter.go_to_campfire](進營火的唯一入口),所以「忘了標」不可能發生。
static func begin_campfire(conversation_ids: Array[String], pending_writes: Dictionary) -> void:
	_affinity_ledger.mark_campfire()
	_campfire_deck_snapshot = _deck.snapshot()
	_campfire_mission = _current_mission
	_campfire_conversation_ids = conversation_ids.duplicate()
	_campfire_pending_writes = pending_writes.duplicate()


## 這一場之前是否有營火可回(第 1 場、教學場、重開戰役後皆為 false)。
static func has_campfire_checkpoint() -> bool:
	return _campfire_mission == _current_mission and _affinity_ledger.has_campfire_mark()


## 戰敗選「回營火」:累積記錄截回營火開始前、牌組退回營火前。沒有檢查點時回 false、不動任何狀態。
static func rollback_to_campfire() -> bool:
	if not has_campfire_checkpoint():
		return false
	if not _deck.restore(_campfire_deck_snapshot):
		return false
	return _affinity_ledger.rollback_to_campfire_mark()


## 該次營火要接的支援對話 id(回營火重走時重播)。
static func campfire_conversation_ids() -> Array[String]:
	return _campfire_conversation_ids.duplicate()


## 該次營火的待寫入表(回營火重走時,對話播完才再寫一次)。
static func campfire_pending_writes() -> Dictionary:
	return _campfire_pending_writes.duplicate()


## 清除營火檢查點(僅 [method reset_campaign] 使用)。
static func _clear_campfire_checkpoint() -> void:
	_campfire_mission = NO_CAMPFIRE_MISSION
	_campfire_deck_snapshot = {}
	_campfire_conversation_ids = []
	_campfire_pending_writes = {}


## 測試專用:將本類別的靜態狀態重置回預設值,[member _affinity_ledger] 也一併
## 清空(含它自己的 mission 基準點)。任何呼叫 [method advance_on_victory] /
## [method start_mission_affinity_ledger] / [method rollback_on_defeat] 的測試
## 都必須在收尾呼叫本方法,比照 [code]GameSettings.reset_for_test[/code] 的
## 既有紀律。
static func reset_for_test() -> void:
	reset_campaign()


## 戰役完成後歸零(game-shell story-006,AC2/AC4)——場次回到第 1 場、
## 戰役層累積記錄清空(含 mission 基準點),下次從標題按「開始」從頭打。
## 這是正式公開方法;[method reset_for_test] 呼叫它,單一出處。
static func reset_campaign() -> void:
	_current_mission = FIRST_MISSION_INDEX
	_has_entered_campaign_mission = false
	_affinity_ledger.clear()
	_deck.clear()
	_clear_campfire_checkpoint()
