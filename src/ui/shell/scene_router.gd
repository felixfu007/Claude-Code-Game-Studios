class_name SceneRouter
extends RefCounted
## 單一的手動切場景入口。
##
## 為什麼不用 `SceneTree.change_scene_to_file()`:引擎自己做 instantiate() 加 add_child(),
## 中間不交棒,切場景方沒有機會在 `_ready()` 之前注入資料。本專案明文的唯一注入窗是
## 「instantiate() 之後、add_child() 之前」,所以改由這裡手動做。
##
## 延後機制:交換以 `Callable.call_deferred()` 執行(綁定 static 函式)。
## 理由:`TitleScreen._ready()` 在帶 --capture-battle 旗標時會直接呼叫切換;
## 在 `_ready()` 內同步 add_child 到 root 會被引擎拒絕("Parent node is busy setting up children")。
## 本檔的測試證明延後路徑可行(見 scene_router_test.gd)。

const TITLE_SCENE_PATH: String = "res://src/ui/shell/TitleScreen.tscn"
const BATTLE_SCENE_PATH: String = "res://src/ui/battle/BattleScreen.tscn"
const SETTINGS_SCENE_PATH: String = "res://src/ui/shell/SettingsScreen.tscn"
const SUPPORT_CONVERSATION_SCENE_PATH: String = "res://src/ui/shell/SupportConversationScreen.tscn"
## campfire story-007:正式營火畫面。
const CAMPFIRE_SCENE_PATH: String = "res://src/ui/campfire/CampfireScreen.tscn"
## campfire story-006 的最小殼層(story-007 起不再被路由載入,僅留作其文字測試)。
const CAMPFIRE_SHELL_SCENE_PATH: String = "res://src/ui/shell/CampfireShellScreen.tscn"
const DECK_EDIT_SCENE_PATH: String = "res://src/ui/deck/DeckEditScreen.tscn"
## game-shell story-012/013:開場/結尾頁面畫面。
const STORY_PAGES_SCENE_PATH: String = "res://src/ui/shell/StoryPagesScreen.tscn"


## 載入並切換到指定場景。
## `configure` 若有效,會在新實例【尚未進樹】時被呼叫一次(參數為新實例),供呼叫端注入資料。
## 實際的「移除舊場景、加入新場景、設為 current_scene」延後到空閒時執行。
## 載入失敗時 push_error 並回傳 null(不切換)。回傳新實例(此刻尚未進樹)。
static func switch_to(tree: SceneTree, scene_path: String, configure: Callable = Callable()) -> Node:
	var packed: PackedScene = load(scene_path) as PackedScene
	if packed == null:
		push_error("SceneRouter: cannot load scene '%s'" % scene_path)
		return null
	var instance: Node = packed.instantiate()
	if instance == null:
		push_error("SceneRouter: instantiate() returned null for '%s'" % scene_path)
		return null
	if configure.is_valid():
		configure.call(instance)
	# audio-foundation story-003:宿主在新實例進樹前就位,先於場景 _ready()(M1 按鈕走訪)。
	SfxPlayerHost.attach_to(instance)
	# audio-foundation story-004:音樂宿主掛 tree.root(跨場景存活),冪等;依目標場景通知換曲。
	MusicPlayerHost.ensure_on_root(tree).enter_scene(MusicTrackTable.scene_key_for_path(scene_path))
	_perform_swap.bind(tree, instance).call_deferred()
	return instance


## 進入戰鬥場景,並把戰役累積記錄交給新戰鬥畫面。
## `CampaignProgress.start_mission_affinity_ledger()` 自己會先呼叫 begin_mission(),
## 不要在這裡另外呼叫。
static func enter_battle(tree: SceneTree) -> Node:
	# game-shell story-008:進戰役 = 教學狀態結束(結構保證戰役戰鬥不會在教學模式下跑)。
	TutorialProgress.end()
	# campfire story-007:第 1 場進場之前本戰役不可能有營火 -> 「關係不變」說明句重新算第一次(新遊戲)。
	if CampaignProgress.current_mission() == CampaignProgress.FIRST_MISSION_INDEX:
		CampfireHintState.reset()
	return switch_to(tree, BATTLE_SCENE_PATH, _inject_campaign_ledger)


## game-shell story-008:進入【教學場】戰鬥。刻意不注入戰役累積記錄、不碰
## [CampaignProgress](AC5);教學第幾場由 [TutorialProgress] 決定(戰敗重打同一場也走這裡)。
static func enter_tutorial_battle(tree: SceneTree) -> Node:
	return switch_to(tree, BATTLE_SCENE_PATH)


## 進入支援對話畫面(support-conversation-ui story-004)。
## 新實例進樹前注入 [param conversation_ids] 並接上 all_conversations_finished,
## 播畢後進下一場戰鬥([method enter_battle])。
##
## campfire story-013:好感度寫入改在「對話播完」才執行。[param pending_writes] 為
## conversation_id -> Array[SupportConversationBufferedWritePort.Entry](勝利當下由
## BattleScreen 暫存);每段對話發出 [signal SupportConversationScreen.conversation_completed]
## 時,才經 [SupportConversationLedgerWritePort] 寫進 [param ledger]。畫面本身維持唯讀。
##
## campfire story-006:[param then_deck_edit] 為 true(戰役營火流程)時,播畢後進【牌組編輯】而非直接下一場;
## 預設 false 維持原行為。
static func go_to_support_conversation(
	tree: SceneTree,
	conversation_ids: Array[String],
	pending_writes: Dictionary = {},
	ledger: CampaignAffinityLedger = null,
	then_deck_edit: bool = false
) -> Node:
	var configure: Callable = func(instance: Node) -> void:
		var screen: SupportConversationScreen = instance as SupportConversationScreen
		if screen == null:
			push_error("SceneRouter: go_to_support_conversation target is not a SupportConversationScreen")
			return
		screen.conversation_ids = conversation_ids.duplicate()
		screen.conversation_completed.connect(_write_pending_for_conversation.bind(pending_writes, ledger))
		if then_deck_edit:
			screen.all_conversations_finished.connect(_enter_deck_edit_after_conversations.bind(tree))
		else:
			screen.all_conversations_finished.connect(_enter_battle_after_conversations.bind(tree))
	return switch_to(tree, SUPPORT_CONVERSATION_SCENE_PATH, configure)


## 一段對話播完:把該段暫存的寫入依序寫進累積記錄。沒有暫存(中性 / 無寫入)就什麼都不做。
static func _write_pending_for_conversation(
	conversation_id: String, pending_writes: Dictionary, ledger: CampaignAffinityLedger
) -> void:
	if not pending_writes.has(conversation_id):
		return
	var port: SupportConversationLedgerWritePort = SupportConversationLedgerWritePort.new(ledger)
	for entry: SupportConversationBufferedWritePort.Entry in pending_writes[conversation_id]:
		port.append_record(entry.pair, entry.m, entry.source)


static func _enter_battle_after_conversations(tree: SceneTree) -> void:
	enter_battle(tree)


static func _enter_deck_edit_after_conversations(tree: SceneTree) -> void:
	go_to_deck_edit(tree)


## campfire story-006:進營火(結果顯示之後)。順序:營火 -> 支援對話(若有)-> 牌組編輯 -> 下一場。
## 玩家離開營火後:有 [param conversation_ids] 就進對話(播畢進牌組編輯,寫入沿用 story-013 的
## 「播完才寫」路徑),沒有就直接進牌組編輯。
static func go_to_campfire(
	tree: SceneTree,
	conversation_ids: Array[String],
	pending_writes: Dictionary = {},
	ledger: CampaignAffinityLedger = null
) -> Node:
	var ids: Array[String] = conversation_ids.duplicate()
	# story-015:進營火的唯一入口 = 唯一標記營火檢查點的地方(戰敗選「回營火」會截回這裡)。
	CampaignProgress.begin_campfire(ids, pending_writes)
	var configure: Callable = func(instance: Node) -> void:
		var screen: CampfireScreen = instance as CampfireScreen
		if screen == null:
			push_error("SceneRouter: go_to_campfire target is not a CampfireScreen")
			return
		screen.ledger = ledger
		screen.left_campfire.connect(_leave_campfire.bind(tree, ids, pending_writes, ledger), CONNECT_ONE_SHOT)
	return switch_to(tree, CAMPFIRE_SCENE_PATH, configure)


## campfire story-015:戰敗選「回營火」。先 [method CampaignProgress.rollback_to_campfire](累積記錄、牌組退回營火前),
## 成功才重走營火(對話 id 與待寫入表取自檢查點)。沒有檢查點回 null、不切場景(呼叫端須處理)。
static func return_to_campfire_after_defeat(tree: SceneTree, ledger: CampaignAffinityLedger = null) -> Node:
	if not CampaignProgress.rollback_to_campfire():
		push_error("SceneRouter.return_to_campfire_after_defeat: no campfire checkpoint, staying put")
		return null
	return go_to_campfire(
		tree, CampaignProgress.campfire_conversation_ids(), CampaignProgress.campfire_pending_writes(), ledger
	)


static func _leave_campfire(
	tree: SceneTree, ids: Array[String], pending_writes: Dictionary, ledger: CampaignAffinityLedger
) -> void:
	if ids.is_empty():
		go_to_deck_edit(tree)
	else:
		go_to_support_conversation(tree, ids, pending_writes, ledger, true)


## campfire story-006:進牌組編輯(強制)。確認牌組([signal DeckEditScreen.confirmed])是唯一出口,
## 確認後直接進下一場(不再追問)。[param pre_configure] 為測試注入點(進樹前、先於本方法接線)。
static func go_to_deck_edit(tree: SceneTree, pre_configure: Callable = Callable()) -> Node:
	var configure: Callable = func(instance: Node) -> void:
		if pre_configure.is_valid():
			pre_configure.call(instance)
		var screen: DeckEditScreen = instance as DeckEditScreen
		if screen == null:
			push_error("SceneRouter: go_to_deck_edit target is not a DeckEditScreen")
			return
		if screen.ledger == null:
			screen.ledger = CampaignProgress.affinity_snapshot()
		screen.confirmed.connect(_enter_battle_after_deck_confirmed.bind(tree), CONNECT_ONE_SHOT)
	return switch_to(tree, DECK_EDIT_SCENE_PATH, configure)


static func _enter_battle_after_deck_confirmed(tree: SceneTree) -> void:
	enter_battle(tree)


## game-shell story-013/014:進開場/結尾頁面畫面([StoryPagesScreen])。
## [param sequence_id] 為 `opening` / `ending`;翻完或略過([signal StoryPagesScreen.story_finished],
## 只發一次)後呼叫 [param next]。兩張工單共用本函式,只此一份。
## 🔴 呼叫端只能是「一次性事件」的入口(標題的新遊戲、戰役完成),不得掛進 [method enter_battle]。
static func go_to_story_pages(tree: SceneTree, sequence_id: String, next: Callable) -> Node:
	var configure: Callable = func(instance: Node) -> void:
		var screen: StoryPagesScreen = instance as StoryPagesScreen
		if screen == null:
			push_error("SceneRouter: go_to_story_pages target is not a StoryPagesScreen")
			return
		screen.sequence_id = sequence_id
		if next.is_valid():
			screen.story_finished.connect(next, CONNECT_ONE_SHOT)
	return switch_to(tree, STORY_PAGES_SCENE_PATH, configure)


## 回到標題畫面。
static func go_to_title(tree: SceneTree) -> Node:
	return switch_to(tree, TITLE_SCENE_PATH)


## 前往設定畫面。
static func go_to_settings(tree: SceneTree) -> Node:
	return switch_to(tree, SETTINGS_SCENE_PATH)


static func _inject_campaign_ledger(instance: Node) -> void:
	var battle: BattleScreen = instance as BattleScreen
	if battle == null:
		push_error("SceneRouter: enter_battle target is not a BattleScreen")
		return
	battle.campaign_ledger_override = CampaignProgress.start_mission_affinity_ledger()
	# campfire story-005:第 2 場起注入已解析的確認牌組(第 1 場回空陣列 = 不注入)。
	# 解析失敗(null,resolver 已 push_error)不注入,戰鬥退回固定牌表。
	var resolved: Variant = CampaignCardResolver.new().cards_for_battle(
		CampaignProgress.current_mission(), CampaignProgress.deck()
	)
	if resolved != null:
		var cards: Array[Card] = resolved
		battle.confirmed_deck_override = cards


## 交換順序刻意為「先同步移除舊、再加新」:BattleScreen 在 tree_exited 上註銷游標表面,
## 舊的先離樹,新戰鬥進樹時 BOARD_TILE 才是空的(scene_router_test.gd 的 (d) 釘住這個順序可行)。
## ⚠️ 未驗證:「反過來(新的先進樹)註冊會被拒」是依 story-001 測試行為推論,從未實測過
## —— (d) 只證明了本順序可行,沒有證明另一個順序會失敗。2026-10-27 協調者覆核標註。
static func _perform_swap(tree: SceneTree, instance: Node) -> void:
	if not is_instance_valid(instance):
		return
	var old: Node = tree.current_scene
	if is_instance_valid(old) and old.is_inside_tree():
		old.get_parent().remove_child(old)
		old.queue_free()
	tree.root.add_child(instance)
	tree.current_scene = instance
