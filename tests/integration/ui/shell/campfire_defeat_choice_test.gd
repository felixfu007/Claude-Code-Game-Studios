# production/epics/campfire/story-015-defeat-retry-or-return-to-campfire.md
# 整合測試 —— 戰役戰敗後玩家選「直接重打」或「回營火調整再打」。
#
# 載入真實 BattleScreen.tscn / CampfireShellScreen.tscn / SupportConversationScreen.tscn /
# DeckEditShellScreen.tscn,經真實 SceneRouter 換場。戰敗以真實訊號 BattleController.battle_ended 發出;
# 玩家選擇以 Button.pressed.emit() 驅動(滑鼠點擊與手把 ui_accept 都走同一個 pressed 訊號)。
# 檔案存取:只有被測程式自己讀的、已進版控的 assets/data 資料檔(甲類例外);本檔不做 I/O。
#
# 🔴 揭露:
#   - 營火寫入以測試手動 ledger.append 代替(營火真畫面是 story-007,尚未接 CampfireWritePort);
#     營火「次數重給」目前結構上成立(每次進營火是新實例、無持久次數),本檔不獨立證明它。
#   - 牌組變動以 CampaignDeck 公開 API 手動改,不是玩家在營火畫面操作。
#   - 手把:只證明焦點與上下鄰接,不模擬真實 InputEventJoypadButton。
#   - 戰敗那場用真實 vs 關卡資料 + 手動發戰敗訊號,不是真打輸。
extends GdUnitTestSuite

const _TITLE_SCENE_PATH: String = "res://src/ui/shell/TitleScreen.tscn"
const _SRC: AffinityTypes.Source = AffinityTypes.Source.SUPPORT_CONVERSATION
const _PAIR: AffinityTypes.Pair = AffinityTypes.Pair.C1_C2


## ① 回營火時只用現有 rollback_on_defeat()(不退回營火基準點)。
class _MutantRollbackOnlyMissionStart extends BattleScreen:
	func _return_to_campfire_after_defeat() -> void:
		CampaignProgress.rollback_on_defeat()
		SceneRouter.go_to_campfire(
			get_tree(),
			CampaignProgress.campfire_conversation_ids(),
			CampaignProgress.campfire_pending_writes(),
			campaign_ledger_override
		)


## ② 營火基準點沒標(檢查點被清掉)。
class _MutantNoCheckpoint extends BattleScreen:
	func _return_to_campfire_after_defeat() -> void:
		CampaignProgress._clear_campfire_checkpoint()
		super()


## ③ 第 1 場也顯示回營火。
class _MutantAlwaysCampfire extends BattleScreen:
	func _defeat_can_return_to_campfire() -> bool:
		return true


var _host_snap: CursorHostSnapshot = null


func before_test() -> void:
	_host_snap = CursorHostSnapshot.capture()
	CampaignProgress.reset_for_test()
	TutorialProgress.reset_for_test()


func after_test() -> void:
	_host_snap.restore()
	CampaignProgress.reset_for_test()
	TutorialProgress.reset_for_test()


func _wait_swap() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _install_stand_in() -> void:
	var stand_in: Node = load(_TITLE_SCENE_PATH).instantiate()
	get_tree().root.call_deferred("add_child", stand_in)
	await _wait_swap()
	get_tree().current_scene = stand_in


func _cleanup() -> void:
	var current: Node = get_tree().current_scene
	if current != null and is_instance_valid(current):
		current.queue_free()
		await get_tree().process_frame


func _open_battle(script: Script) -> BattleScreen:
	if script == null:
		SceneRouter.enter_battle(get_tree())
		await _wait_swap()
		return get_tree().current_scene as BattleScreen
	var configure: Callable = func(node: Node) -> void:
		# 🔴 set_script 必須在賦值 override 之前。
		node.set_script(script)
		(node as BattleScreen).campaign_ledger_override = CampaignProgress.start_mission_affinity_ledger()
	var created: Node = SceneRouter.switch_to(get_tree(), SceneRouter.BATTLE_SCENE_PATH, configure)
	await _wait_swap()
	return created as BattleScreen


func _ms(ledger: CampaignAffinityLedger) -> Array:
	var out: Array = []
	for e: CampaignAffinityLedger.Entry in ledger.records():
		out.append(e.m)
	return out


func _change_deck() -> void:
	var deck: CampaignDeck = CampaignProgress.deck()
	var before: Array[String] = deck.confirmed_deck_ids()
	var collection: Array[String] = deck.collection_ids()
	if not collection.is_empty():
		deck.move_to_deck(collection[0])
		if deck.confirm() == CampaignDeck.ConfirmResult.OK and deck.confirmed_deck_ids() != before:
			return
		deck.cancel_edit()
	deck.move_to_collection(deck.working_deck_ids()[0])
	deck.confirm()


## 走到「第 2 場」並經真實營火 -> 對話,停在牌組編輯畫面。
## 帳:第 1 場基準筆 m=1(營火前)、營火寫入 m=[param campfire_m]、對話寫入 m=3(播完才寫)。
func _walk_to_deck_edit_mission2(campfire_m: float, out: Dictionary) -> DeckEditShellScreen:
	var ledger: CampaignAffinityLedger = CampaignProgress.start_mission_affinity_ledger()
	ledger.append(_PAIR, 1.0, _SRC)
	CampaignProgress.advance_on_victory(BattleScreen.campaign_total_missions())
	out["deck_before_campfire"] = CampaignProgress.deck().confirmed_deck_ids()
	var entries: Array[SupportConversationBufferedWritePort.Entry] = [
		SupportConversationBufferedWritePort.Entry.new(_PAIR, 3.0, _SRC)
	]
	var pending: Dictionary = {"SC-01": entries}
	var ids: Array[String] = ["SC-01"]
	SceneRouter.go_to_campfire(get_tree(), ids, pending, ledger)
	await _wait_swap()
	var campfire: CampfireShellScreen = get_tree().current_scene as CampfireShellScreen
	assert_object(campfire).append_failure_message("應在營火,實得 %s" % get_tree().current_scene).is_not_null()
	ledger.append(_PAIR, campfire_m, _SRC)
	if campfire_m == 2.0:
		_change_deck()
	campfire.left_campfire.emit()
	await _wait_swap()
	var conv: SupportConversationScreen = get_tree().current_scene as SupportConversationScreen
	assert_object(conv).append_failure_message("營火後應進對話").is_not_null()
	assert_array(conv.conversation_ids).is_equal(["SC-01"])
	conv.conversation_completed.emit("SC-01")
	conv.all_conversations_finished.emit()
	await _wait_swap()
	var deck_edit: DeckEditShellScreen = get_tree().current_scene as DeckEditShellScreen
	assert_object(deck_edit).append_failure_message("對話後應進牌組編輯").is_not_null()
	return deck_edit


func _defeat(battle: BattleScreen) -> void:
	battle.campaign_ledger_override.append(_PAIR, 4.0, _SRC)
	battle._controller.battle_ended.emit(BattleState.Outcome.DEFEAT)


## 走到第 2 場(帳 [1,2,3])並戰敗,回傳戰敗畫面。
func _mission2_defeated(script: Script, out: Dictionary) -> BattleScreen:
	await _install_stand_in()
	var deck_edit: DeckEditShellScreen = await _walk_to_deck_edit_mission2(2.0, out)
	deck_edit.confirmed.emit()
	await _wait_swap()
	var battle: BattleScreen = null
	if script == null:
		battle = get_tree().current_scene as BattleScreen
	else:
		await _cleanup()
		battle = await _open_battle(script)
	assert_object(battle).is_not_null()
	out["deck_after_campfire"] = CampaignProgress.deck().confirmed_deck_ids()
	assert_array(out["deck_after_campfire"]).is_not_equal(out["deck_before_campfire"])
	assert_array(_ms(battle.campaign_ledger_override)).is_equal([1.0, 2.0, 3.0])
	_defeat(battle)
	return battle


# AC1:直接重打 -> 累積記錄 = 該場開打前(營火與對話寫入保留)、牌組保留。
func test_retry_keeps_campfire_writes_and_deck() -> void:
	var r: Dictionary = {}
	var battle: BattleScreen = await _mission2_defeated(null, r)
	assert_object(battle._defeat_campfire_button).is_not_null()
	var old_id: int = battle.get_instance_id()
	battle._defeat_retry_button.pressed.emit()
	await _wait_swap()
	var fresh: BattleScreen = get_tree().current_scene as BattleScreen
	assert_object(fresh).append_failure_message("重打後應是新戰鬥,實得 %s" % get_tree().current_scene).is_not_null()
	assert_int(fresh.get_instance_id()).is_not_equal(old_id)
	assert_array(_ms(fresh.campaign_ledger_override)).is_equal([1.0, 2.0, 3.0])
	assert_array(CampaignProgress.deck().confirmed_deck_ids()).is_equal(r["deck_after_campfire"])
	await _cleanup()


# AC2 + AC4:回營火 -> 累積記錄 = 營火開始前、牌組退回、對話重播且只寫一次;重選後下一場只含新選擇。
func test_return_to_campfire_rolls_back_and_replays() -> void:
	var r: Dictionary = {}
	var battle: BattleScreen = await _mission2_defeated(null, r)
	battle._defeat_campfire_button.pressed.emit()
	await _wait_swap()
	var campfire: CampfireShellScreen = get_tree().current_scene as CampfireShellScreen
	assert_object(campfire).append_failure_message("應回到營火,實得 %s" % get_tree().current_scene).is_not_null()
	# 營火開始前:只剩第 1 場基準筆。
	assert_array(_ms(CampaignProgress.start_mission_affinity_ledger())).is_equal([1.0])
	assert_array(CampaignProgress.deck().confirmed_deck_ids()).is_equal(r["deck_before_campfire"])
	# 重選(m=5)、重走:對話再播、寫一次。
	var ledger: CampaignAffinityLedger = CampaignProgress.start_mission_affinity_ledger()
	ledger.append(_PAIR, 5.0, _SRC)
	campfire.left_campfire.emit()
	await _wait_swap()
	var conv: SupportConversationScreen = get_tree().current_scene as SupportConversationScreen
	assert_object(conv).append_failure_message("AC4:回營火後對話應重播").is_not_null()
	assert_array(conv.conversation_ids).is_equal(["SC-01"])
	conv.conversation_completed.emit("SC-01")
	conv.all_conversations_finished.emit()
	await _wait_swap()
	var deck_edit: DeckEditShellScreen = get_tree().current_scene as DeckEditShellScreen
	assert_object(deck_edit).is_not_null()
	deck_edit.confirmed.emit()
	await _wait_swap()
	var fresh: BattleScreen = get_tree().current_scene as BattleScreen
	assert_object(fresh).is_not_null()
	assert_array(_ms(fresh.campaign_ledger_override)).is_equal([1.0, 5.0, 3.0])
	await _cleanup()


# AC3:第 1 場戰敗沒有回營火;只有「重打這一場」。
func test_first_mission_defeat_has_no_campfire_button() -> void:
	await _install_stand_in()
	var battle: BattleScreen = await _open_battle(null)
	battle._controller.battle_ended.emit(BattleState.Outcome.DEFEAT)
	assert_object(battle._defeat_campfire_button).is_null()
	assert_object(battle._defeat_retry_button).is_not_null()
	assert_str(battle._defeat_retry_button.text).is_equal(Loc.localize(&"battle.result.defeat_retry_only"))
	await _cleanup()


# AC3:教學場戰敗不出選擇、仍有倒數計時器。
func test_tutorial_defeat_keeps_countdown_and_no_choice() -> void:
	await _install_stand_in()
	TutorialProgress.begin()
	SceneRouter.enter_tutorial_battle(get_tree())
	await _wait_swap()
	var battle: BattleScreen = get_tree().current_scene as BattleScreen
	battle._controller.battle_ended.emit(BattleState.Outcome.DEFEAT)
	assert_object(battle._defeat_retry_button).is_null()
	var timers: int = 0
	for child: Node in battle.get_children():
		if child is Timer:
			timers += 1
	assert_int(timers).is_greater(0)
	await _cleanup()


# AC5:預設焦點在「直接重打」、兩鈕焦點上下相連(手把可達);兩鈕皆為可按的 Button(滑鼠)。
func test_both_buttons_reachable_by_focus_and_pointer() -> void:
	var r: Dictionary = {}
	var battle: BattleScreen = await _mission2_defeated(null, r)
	var retry: Button = battle._defeat_retry_button
	var camp: Button = battle._defeat_campfire_button
	assert_bool(retry.has_focus()).is_true()
	assert_int(retry.focus_mode).is_equal(Control.FOCUS_ALL)
	assert_int(camp.focus_mode).is_equal(Control.FOCUS_ALL)
	assert_bool(retry.focus_neighbor_bottom == camp.get_path()).is_true()
	assert_bool(camp.focus_neighbor_top == retry.get_path()).is_true()
	assert_int(retry.mouse_filter).is_not_equal(Control.MOUSE_FILTER_IGNORE)
	assert_int(camp.mouse_filter).is_not_equal(Control.MOUSE_FILTER_IGNORE)
	await _cleanup()


# 只能選一次:連點不會重複換場。
func test_choice_is_locked_after_first_press() -> void:
	var r: Dictionary = {}
	var battle: BattleScreen = await _mission2_defeated(null, r)
	battle._defeat_retry_button.pressed.emit()
	assert_bool(battle._defeat_retry_button.disabled).is_true()
	assert_bool(battle._defeat_campfire_button.disabled).is_true()
	battle._defeat_campfire_button.pressed.emit()
	await _wait_swap()
	assert_bool(get_tree().current_scene is BattleScreen).is_true()
	await _cleanup()


func test_sensitivity_proof_rollback_only_mission_start_leaves_campfire_residue() -> void:
	var r: Dictionary = {}
	var battle: BattleScreen = await _mission2_defeated(_MutantRollbackOnlyMissionStart, r)
	battle._defeat_campfire_button.pressed.emit()
	await _wait_swap()
	# 變種:帳仍是 [1,2,3] 而非 [1](AC2 的斷言會抓到)。
	assert_array(_ms(CampaignProgress.start_mission_affinity_ledger())).is_not_equal([1.0])
	await _cleanup()


func test_sensitivity_proof_unmarked_checkpoint_does_not_reach_campfire() -> void:
	var r: Dictionary = {}
	var battle: BattleScreen = await _mission2_defeated(_MutantNoCheckpoint, r)
	battle._defeat_campfire_button.pressed.emit()
	await _wait_swap()
	assert_bool(get_tree().current_scene is CampfireShellScreen).is_false()
	await _cleanup()


func test_sensitivity_proof_first_mission_campfire_button_shown() -> void:
	await _install_stand_in()
	var battle: BattleScreen = await _open_battle(_MutantAlwaysCampfire)
	battle._controller.battle_ended.emit(BattleState.Outcome.DEFEAT)
	assert_object(battle._defeat_campfire_button).is_not_null()
	await _cleanup()
