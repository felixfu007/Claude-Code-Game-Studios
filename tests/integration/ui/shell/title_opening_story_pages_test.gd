# game-shell story-014:新遊戲/略過教學先播開場(AC1~AC6)。
#
# 載入真實 TitleScreen.tscn / StoryPagesScreen.tscn / BattleScreen.tscn,經真實 SceneRouter 換場。
# 按鈕以 pressed.emit() 驅動(headless 不送 InputEvent);開場以 StoryPagesScreen 自己的
# advance()/skip() 代替玩家輸入。
# 檔案存取:只有被測程式自己讀的、已進版控的 assets/data 資料檔(甲類例外);本檔不做 I/O。
#
# 「不經過開場」的斷言方式:before_test 連上 SceneTree.node_added,凡有 StoryPagesScreen 被加進樹
# 就計數 —— 比「換場後看 current_scene」強:中途閃過一幀也會被記到。
#
# 🔴 揭露:
#   - 戰鬥內容用夾具(duel 地形 + 勝利/注定戰敗名冊),不證明真實 vs0N 關卡;教學場用真實 tutNN 資料。
#   - AC6 敏感度(把開場改掛到 SceneRouter.enter_battle())對象是 static 函式,沒有繼承鏈可覆寫
#     (test-standards.md 類 A),無法做常駐變種;改以對 production 的一次實際注入證明,
#     原始輸出在交付回報,不在版本庫。
extends GdUnitTestSuite


const _TITLE_SCENE_PATH: String = "res://src/ui/shell/TitleScreen.tscn"
const _BATTLE_SCENE_PATH: String = "res://src/ui/battle/BattleScreen.tscn"
const _ROWS: String = "Panel/ContentMargin/Rows/"
const _TERRAIN_DUEL_PATH: String = "res://assets/data/levels/test_fixture_terrain_duel.txt"
const _ROSTER_VICTORY_ALLY_PATH: String = "res://assets/data/units/test_fixture_roster_victory_with_ally.txt"
const _ROSTER_DOOMED_PATH: String = "res://assets/data/units/test_fixture_roster_doomed.txt"

var _host_snap: CursorHostSnapshot = null
var _story_pages_added: int = 0


func before_test() -> void:
	_host_snap = CursorHostSnapshot.capture()
	CampaignProgress.reset_for_test()
	TutorialProgress.reset_for_test()
	_story_pages_added = 0
	get_tree().node_added.connect(_on_node_added)


func after_test() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	_host_snap.restore()
	CampaignProgress.reset_for_test()
	TutorialProgress.reset_for_test()


func _on_node_added(node: Node) -> void:
	if node is StoryPagesScreen:
		_story_pages_added += 1


func _wait_swap() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _mount_title() -> TitleScreen:
	var title: Node = load(_TITLE_SCENE_PATH).instantiate()
	get_tree().root.call_deferred("add_child", title)
	await _wait_swap()
	get_tree().current_scene = title
	return title as TitleScreen


func _scene_name() -> String:
	var cur: Node = get_tree().current_scene
	return cur.name if cur != null else "null"


func _release_current(original: Node) -> void:
	var cur: Node = get_tree().current_scene
	if cur != null and is_instance_valid(cur) and cur != original:
		cur.queue_free()
		await get_tree().process_frame
	get_tree().current_scene = original


func _make_progress() -> void:
	CampaignProgress.advance_on_victory(3)
	CampaignProgress.start_mission_affinity_ledger()


func _page_through(screen: StoryPagesScreen) -> void:
	var guard: int = 0
	while not screen._finished and guard < 200:
		screen.advance()
		guard += 1
	assert_bool(screen._finished).is_true()


func _enter_fixture_battle(roster_path: String) -> BattleScreen:
	var configure: Callable = func(node: Node) -> void:
		var battle: BattleScreen = node as BattleScreen
		battle.terrain_path_override = _TERRAIN_DUEL_PATH
		battle.roster_path_override = roster_path
		battle.campaign_ledger_override = CampaignProgress.start_mission_affinity_ledger()
	var created: Node = SceneRouter.switch_to(get_tree(), SceneRouter.BATTLE_SCENE_PATH, configure)
	await _wait_swap()
	return created as BattleScreen


# ── AC4:正向 ────────────────────────────────────────────────────────────────
func test_new_game_plays_opening_then_tutorial_mission_1_after_paging() -> void:
	var original: Node = get_tree().current_scene
	var title: TitleScreen = await _mount_title()
	title.get_node(_ROWS + "StartBattleRow").pressed.emit()
	await _wait_swap()

	var screen: StoryPagesScreen = get_tree().current_scene as StoryPagesScreen
	assert_object(screen).append_failure_message("AC4:新遊戲應先進開場,實得 %s" % _scene_name()).is_not_null()
	if screen == null:
		await _release_current(original)
		return
	assert_str(screen.sequence_id).is_equal("opening")
	assert_bool(screen._pages.is_empty()).is_false()
	# 開場期間:教學尚未開始
	assert_bool(TutorialProgress.is_active()).is_false()
	_page_through(screen)
	await _wait_swap()
	assert_str(_scene_name()).is_equal("BattleScreen")
	assert_bool(TutorialProgress.is_active()).is_true()
	assert_int(TutorialProgress.current_index()).is_equal(1)
	await _release_current(original)


func test_new_game_skip_opening_also_enters_tutorial_mission_1() -> void:
	var original: Node = get_tree().current_scene
	var title: TitleScreen = await _mount_title()
	title.new_game()
	await _wait_swap()
	var screen: StoryPagesScreen = get_tree().current_scene as StoryPagesScreen
	assert_object(screen).append_failure_message("AC4:應進開場,實得 %s" % _scene_name()).is_not_null()
	if screen == null:
		await _release_current(original)
		return
	screen.skip()
	await _wait_swap()
	assert_str(_scene_name()).is_equal("BattleScreen")
	assert_bool(TutorialProgress.is_active()).is_true()
	assert_int(TutorialProgress.current_index()).is_equal(1)
	await _release_current(original)


# ── AC3/AC4:略過教學也播開場(裁決 58)────────────────────────────────────────
func test_skip_tutorial_plays_opening_then_campaign_mission_1_after_paging() -> void:
	var original: Node = get_tree().current_scene
	var title: TitleScreen = await _mount_title()
	TutorialProgress.begin()  # 前提:殘留教學狀態,略過教學必須清掉
	title.get_node(_ROWS + "SkipTutorialRow").pressed.emit()
	await _wait_swap()
	var screen: StoryPagesScreen = get_tree().current_scene as StoryPagesScreen
	assert_object(screen).append_failure_message("AC3:略過教學也應先進開場,實得 %s" % _scene_name()).is_not_null()
	if screen == null:
		await _release_current(original)
		return
	assert_str(screen.sequence_id).is_equal("opening")
	_page_through(screen)
	await _wait_swap()
	assert_str(_scene_name()).is_equal("BattleScreen")
	assert_bool(TutorialProgress.is_active()).is_false()
	assert_int(CampaignProgress.current_mission()).is_equal(1)
	await _release_current(original)


func test_skip_tutorial_skip_opening_also_enters_campaign_mission_1() -> void:
	var original: Node = get_tree().current_scene
	var title: TitleScreen = await _mount_title()
	title.skip_tutorial()
	await _wait_swap()
	var screen: StoryPagesScreen = get_tree().current_scene as StoryPagesScreen
	assert_object(screen).append_failure_message("AC3:應進開場,實得 %s" % _scene_name()).is_not_null()
	if screen == null:
		await _release_current(original)
		return
	screen.skip()
	await _wait_swap()
	assert_str(_scene_name()).is_equal("BattleScreen")
	assert_bool(TutorialProgress.is_active()).is_false()
	await _release_current(original)


# ── AC5:負向(每條都斷言整段過程沒有 StoryPagesScreen 被加進樹)──────────────────
func test_continue_does_not_play_opening() -> void:
	var original: Node = get_tree().current_scene
	_make_progress()
	var title: TitleScreen = await _mount_title()
	title.continue_game()
	await _wait_swap()
	assert_str(_scene_name()).is_equal("BattleScreen")
	assert_int(_story_pages_added).append_failure_message("AC5①:繼續不得經過開場").is_equal(0)
	await _release_current(original)


func test_campaign_defeat_retry_same_mission_does_not_play_opening() -> void:
	var original: Node = get_tree().current_scene
	var battle: BattleScreen = await _enter_fixture_battle(_ROSTER_DOOMED_PATH)
	# 前提:第 1 場(重打最容易誤觸「第一場才播」的分支)
	assert_int(CampaignProgress.current_mission()).is_equal(CampaignProgress.FIRST_MISSION_INDEX)
	await battle._end_faction_phase_pressed()
	assert_int(battle._controller.outcome()).is_equal(BattleState.Outcome.DEFEAT)
	battle._on_result_display_finished()
	await _wait_swap()
	assert_bool(get_tree().current_scene is BattleScreen).is_true()
	assert_object(get_tree().current_scene).is_not_same(battle)
	assert_int(_story_pages_added).append_failure_message("AC5②:戰役戰敗重打不得經過開場").is_equal(0)
	await _release_current(original)


func test_defeat_back_to_campfire_then_next_mission_does_not_play_opening() -> void:
	var original: Node = get_tree().current_scene
	_make_progress()
	SceneRouter.go_to_campfire(get_tree(), [] as Array[String])  # 建立營火檢查點
	await _wait_swap()
	SceneRouter.return_to_campfire_after_defeat(get_tree())
	await _wait_swap()
	var campfire: CampfireScreen = get_tree().current_scene as CampfireScreen
	assert_object(campfire).append_failure_message("前提:戰敗回營火,實得 %s" % _scene_name()).is_not_null()
	if campfire == null:
		await _release_current(original)
		return
	campfire.left_campfire.emit()
	await _wait_swap()
	var deck: DeckEditScreen = get_tree().current_scene as DeckEditScreen
	assert_object(deck).is_not_null()
	if deck != null:
		deck.confirmed.emit()
		await _wait_swap()
	assert_bool(get_tree().current_scene is BattleScreen).is_true()
	assert_int(_story_pages_added).append_failure_message("AC5③:戰敗回營火再進下一場不得經過開場").is_equal(0)
	await _release_current(original)


func test_campfire_deck_edit_then_next_mission_does_not_play_opening() -> void:
	var original: Node = get_tree().current_scene
	_make_progress()
	SceneRouter.go_to_campfire(get_tree(), [] as Array[String])
	await _wait_swap()
	var campfire: CampfireScreen = get_tree().current_scene as CampfireScreen
	assert_object(campfire).is_not_null()
	if campfire == null:
		await _release_current(original)
		return
	campfire.left_campfire.emit()
	await _wait_swap()
	var deck: DeckEditScreen = get_tree().current_scene as DeckEditScreen
	assert_object(deck).is_not_null()
	if deck != null:
		deck.confirmed.emit()
		await _wait_swap()
	assert_bool(get_tree().current_scene is BattleScreen).is_true()
	assert_int(_story_pages_added).append_failure_message("AC5④:營火->牌組編輯->下一場不得經過開場").is_equal(0)
	await _release_current(original)


func test_tutorial_defeat_retry_does_not_play_opening() -> void:
	var original: Node = get_tree().current_scene
	TutorialProgress.begin()
	var configure: Callable = func(node: Node) -> void:
		var tb: BattleScreen = node as BattleScreen
		tb.terrain_path_override = _TERRAIN_DUEL_PATH
		tb.roster_path_override = _ROSTER_DOOMED_PATH
	var created: Node = SceneRouter.switch_to(get_tree(), SceneRouter.BATTLE_SCENE_PATH, configure)
	await _wait_swap()
	var battle: BattleScreen = created as BattleScreen
	await battle._end_faction_phase_pressed()
	assert_int(battle._controller.outcome()).is_equal(BattleState.Outcome.DEFEAT)
	battle._on_result_display_finished()
	await _wait_swap()
	assert_bool(get_tree().current_scene is BattleScreen).is_true()
	assert_object(get_tree().current_scene).is_not_same(battle)
	assert_bool(TutorialProgress.is_active()).is_true()
	assert_int(_story_pages_added).append_failure_message("AC5⑤:教學戰敗重打不得經過開場").is_equal(0)
	await _release_current(original)


func test_tutorial_mission_4_victory_to_campaign_does_not_play_opening() -> void:
	var original: Node = get_tree().current_scene
	TutorialProgress.begin()
	for i: int in 3:
		TutorialProgress.advance_on_victory(4)
	assert_int(TutorialProgress.current_index()).is_equal(4)
	var battle: BattleScreen = load(_BATTLE_SCENE_PATH).instantiate() as BattleScreen
	get_tree().root.call_deferred("add_child", battle)
	await _wait_swap()
	get_tree().current_scene = battle
	battle._on_battle_ended(BattleState.Outcome.VICTORY)
	battle._on_result_display_finished()
	await _wait_swap()
	assert_str(_scene_name()).is_equal("BattleScreen")
	assert_bool(TutorialProgress.is_active()).is_false()
	assert_int(_story_pages_added).append_failure_message("AC5⑥:教學第 4 場勝利進戰役第 1 場不得經過開場").is_equal(0)
	await _release_current(original)
