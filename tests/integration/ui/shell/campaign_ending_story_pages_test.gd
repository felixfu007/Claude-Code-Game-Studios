# game-shell story-013:戰役完成 -> 結果顯示完 -> 播結尾 -> 回標題(AC1~AC7)。
#
# 載入真實 BattleScreen.tscn / StoryPagesScreen.tscn,經真實 SceneRouter 換場;測試直接呼叫
# BattleScreen._on_result_display_finished()(計時器 timeout 處理函式,不等真實秒數),
# 以 StoryPagesScreen 自己的 advance()/skip() 代替玩家輸入。
# 檔案存取:只有被測程式自己讀的、已進版控的 assets/data 資料檔(甲類例外);本檔不做 I/O。
#
# 🔴 揭露:戰鬥內容用夾具(duel 地形 + 勝利名冊),不證明在真實 vs0N 關卡上能打贏;
# 結尾頁面內容用真實 story_pages.txt(正文屬 Provisional,本檔只釘「ending 序列有頁、翻完會發訊號」)。
# 敏感度證明 ①(拿掉分支)與 ②(旗標在非最後一場也設)為常駐變種;另有一次對 production 的實際注入,
# 原始輸出見交付回報。
extends GdUnitTestSuite


const _TITLE_SCENE_PATH: String = "res://src/ui/shell/TitleScreen.tscn"
const _TERRAIN_DUEL_PATH: String = "res://assets/data/levels/test_fixture_terrain_duel.txt"
const _ROSTER_VICTORY_ALLY_PATH: String = "res://assets/data/units/test_fixture_roster_victory_with_ally.txt"
const _ROSTER_DOOMED_PATH: String = "res://assets/data/units/test_fixture_roster_doomed.txt"


## ① 最後一場時分支被拿掉(旗標被清掉 -> 舊行為:直接回標題)。
class _MutantNoEndingBranch extends BattleScreen:
	func _on_result_display_finished() -> void:
		# SENSITIVITY-MUTANT:清掉旗標 = 拿掉分支
		_campaign_just_completed = false
		super._on_result_display_finished()


## ② 旗標在非最後一場也設。
class _MutantFlagAlwaysSet extends BattleScreen:
	func _on_result_display_finished() -> void:
		# SENSITIVITY-MUTANT:旗標永遠為真
		_campaign_just_completed = true
		super._on_result_display_finished()


var _host_snap: CursorHostSnapshot = null
var _finished_count: int = 0


func before_test() -> void:
	_host_snap = CursorHostSnapshot.capture()
	CampaignProgress.reset_for_test()
	TutorialProgress.end()
	_finished_count = 0


func after_test() -> void:
	_host_snap.restore()
	CampaignProgress.reset_for_test()
	TutorialProgress.end()


func _wait_swap() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _enter_fixture_battle(roster_path: String, script: Script = null) -> BattleScreen:
	var stand_in: Node = load(_TITLE_SCENE_PATH).instantiate()
	get_tree().root.call_deferred("add_child", stand_in)
	await _wait_swap()
	get_tree().current_scene = stand_in
	var configure: Callable = func(node: Node) -> void:
		# 🔴 set_script 必須在賦值 override 之前。
		if script != null:
			node.set_script(script)
		var battle: BattleScreen = node as BattleScreen
		battle.terrain_path_override = _TERRAIN_DUEL_PATH
		battle.roster_path_override = roster_path
		battle.campaign_ledger_override = CampaignProgress.start_mission_affinity_ledger()
	var created: Node = SceneRouter.switch_to(get_tree(), SceneRouter.BATTLE_SCENE_PATH, configure)
	await _wait_swap()
	return created as BattleScreen


func _win(battle: BattleScreen) -> void:
	battle._controller.click_tile(Vector2i(0, 0))
	battle._controller.click_tile(Vector2i(1, 0))
	assert_int(battle._controller.outcome()).is_equal(BattleState.Outcome.VICTORY)


func _advance_to_last_mission() -> void:
	var total: int = BattleScreen.campaign_total_missions()
	for i: int in total - 1:
		CampaignProgress.advance_on_victory(total)
	assert_int(CampaignProgress.current_mission()).is_equal(total)


func _scene_name() -> String:
	var cur: Node = get_tree().current_scene
	return cur.name if cur != null else "null"


func _release_current(original: Node) -> void:
	var cur: Node = get_tree().current_scene
	if cur != null and is_instance_valid(cur) and cur != original:
		cur.queue_free()
		await get_tree().process_frame
	get_tree().current_scene = original


## 打贏最後一場並走到「結果顯示結束」,回傳之後的 current_scene。
func _finish_last_mission(script: Script = null) -> Node:
	_advance_to_last_mission()
	var battle: BattleScreen = await _enter_fixture_battle(_ROSTER_VICTORY_ALLY_PATH, script)
	_win(battle)
	battle._on_result_display_finished()
	await _wait_swap()
	return get_tree().current_scene


# ── AC1:路由器 ──────────────────────────────────────────────────────────────
func test_router_go_to_story_pages_injects_sequence_and_connects_next() -> void:
	var original: Node = get_tree().current_scene
	var calls: Array[int] = []
	var next: Callable = func() -> void: calls.append(1)
	SceneRouter.go_to_story_pages(get_tree(), "ending", next)
	await _wait_swap()
	var screen: StoryPagesScreen = get_tree().current_scene as StoryPagesScreen
	assert_object(screen).append_failure_message("AC1:應進 StoryPagesScreen,實得 %s" % _scene_name()).is_not_null()
	if screen == null:
		await _release_current(original)
		return
	assert_str(screen.sequence_id).is_equal("ending")
	assert_int(calls.size()).is_equal(0)
	screen.skip()
	assert_int(calls.size()).is_equal(1)
	await _release_current(original)


# ── AC5:最後一場勝利 -> 結尾 -> 翻完 -> 標題 ─────────────────────────────────
func test_last_mission_victory_plays_ending_then_title_after_paging_through() -> void:
	var original: Node = get_tree().current_scene
	var scene: Node = await _finish_last_mission()
	var screen: StoryPagesScreen = scene as StoryPagesScreen
	assert_object(screen).append_failure_message("AC5:應進結尾,實得 %s" % _scene_name()).is_not_null()
	if screen == null:
		await _release_current(original)
		return
	assert_str(screen.sequence_id).is_equal("ending")
	# 防空洞:結尾序列確實有頁(不是空序列自動結束的假路徑)
	assert_bool(screen._pages.is_empty()).is_false()
	# 翻完才回標題:中途不得離開
	var guard: int = 0
	while not screen._finished and guard < 200:
		assert_bool(get_tree().current_scene is StoryPagesScreen).is_true()
		screen.advance()
		guard += 1
	assert_bool(screen._finished).is_true()
	await _wait_swap()
	assert_str(_scene_name()).append_failure_message("AC5:翻完應回標題").is_equal("TitleScreen")
	await _release_current(original)


func test_last_mission_victory_plays_ending_then_title_after_skip() -> void:
	var original: Node = get_tree().current_scene
	var scene: Node = await _finish_last_mission()
	var screen: StoryPagesScreen = scene as StoryPagesScreen
	assert_object(screen).append_failure_message("AC5:應進結尾,實得 %s" % _scene_name()).is_not_null()
	if screen == null:
		await _release_current(original)
		return
	screen.skip()
	await _wait_swap()
	assert_str(_scene_name()).append_failure_message("AC5:略過應回標題").is_equal("TitleScreen")
	await _release_current(original)


# ── AC6:負向 —— 不進結尾 ────────────────────────────────────────────────────
func test_non_last_mission_victory_goes_to_campfire_not_ending() -> void:
	var original: Node = get_tree().current_scene
	var battle: BattleScreen = await _enter_fixture_battle(_ROSTER_VICTORY_ALLY_PATH)
	assert_int(CampaignProgress.current_mission()).is_less(BattleScreen.campaign_total_missions())
	_win(battle)
	battle._on_result_display_finished()
	await _wait_swap()
	assert_bool(get_tree().current_scene is StoryPagesScreen).append_failure_message(
		"AC6:非最後一場勝利不得進結尾"
	).is_false()
	assert_bool(get_tree().current_scene is CampfireScreen).is_true()
	await _release_current(original)


func test_campaign_defeat_retries_same_mission_not_ending() -> void:
	var original: Node = get_tree().current_scene
	var battle: BattleScreen = await _enter_fixture_battle(_ROSTER_DOOMED_PATH)
	await battle._end_faction_phase_pressed()
	assert_int(battle._controller.outcome()).is_equal(BattleState.Outcome.DEFEAT)
	battle._on_result_display_finished()
	await _wait_swap()
	assert_bool(get_tree().current_scene is StoryPagesScreen).append_failure_message(
		"AC6:戰敗不得進結尾"
	).is_false()
	assert_bool(get_tree().current_scene is BattleScreen).is_true()
	await _release_current(original)


func test_last_mission_defeat_does_not_play_ending() -> void:
	var original: Node = get_tree().current_scene
	_advance_to_last_mission()
	var battle: BattleScreen = await _enter_fixture_battle(_ROSTER_DOOMED_PATH)
	await battle._end_faction_phase_pressed()
	assert_int(battle._controller.outcome()).is_equal(BattleState.Outcome.DEFEAT)
	battle._on_result_display_finished()
	await _wait_swap()
	assert_bool(get_tree().current_scene is StoryPagesScreen).append_failure_message(
		"AC6:最後一場戰敗不得進結尾"
	).is_false()
	await _release_current(original)


# ── AC7 敏感度證明(常駐變種)────────────────────────────────────────────────
func test_sensitivity_proof_no_ending_branch_goes_straight_to_title() -> void:
	var original: Node = get_tree().current_scene
	var scene: Node = await _finish_last_mission(_MutantNoEndingBranch)
	# AC5 要求 StoryPagesScreen;變種直接回標題 -> AC5 斷言會紅
	assert_bool(scene is StoryPagesScreen).is_false()
	assert_str(_scene_name()).is_equal("TitleScreen")
	await _release_current(original)


func test_sensitivity_proof_flag_set_on_non_last_mission_enters_ending() -> void:
	var original: Node = get_tree().current_scene
	var battle: BattleScreen = await _enter_fixture_battle(_ROSTER_VICTORY_ALLY_PATH, _MutantFlagAlwaysSet)
	_win(battle)
	battle._on_result_display_finished()
	await _wait_swap()
	# AC6 要求非最後一場不進結尾;變種進了 -> AC6 斷言會紅
	assert_bool(get_tree().current_scene is StoryPagesScreen).is_true()
	await _release_current(original)
