# production/epics/campfire/story-008-deck-edit-screen-move-and-confirm.md
# 整合測試 —— 牌組編輯畫面①(移入移出與確認)。載入【真實】DeckEditScreen.tscn,
# 資料用 CampaignDeck.from_text 的夾具文字注入(不碰 CampaignProgress 全域牌組)。
#
# 檔案存取:只有被測畫面自己讀的、已進版控的牌名表 assets/data/cards/vs02_card_text.txt(甲類例外);本檔不做 I/O。
#
# 🔴 揭露(輸入模擬的邊界):
#  - 方向/換頁/取消鍵:把 InputEventAction 直接送進焦點列的 gui_input 訊號或畫面的 _unhandled_input,
#    證明的是「畫面對這些動作的反應」,不證明引擎會把真實按鍵/手把事件翻成這些動作(那是 InputMap 的事)。
#  - 「確認鍵移動」以 Button.pressed 代替(Button 收到 ui_accept 的原生結果就是發出 pressed);
#    手動 emit gui_input 不會走 Button 的原生處理。
#  - 肩鍵以 InputEventJoypadButton 送進 _unhandled_input;滾輪以 InputEventMouseButton 送進列的 gui_input。
#  - 像素(AC5 截圖)不在本檔,見 production/qa/evidence/。
extends GdUnitTestSuite

const _SCENE_PATH: String = "res://src/ui/deck/DeckEditScreen.tscn"


## ① 敏感度證明:畫面自帶 8/14 自行比較,不問 CampaignDeck。
class _MutantOwnLimits extends DeckEditScreen:
	func _confirm_enabled() -> bool:
		var n: int = deck.working_deck_ids().size()
		return n >= 8 and n <= 14


## ② 敏感度證明:確認鈕永遠可按。
class _MutantAlwaysEnabled extends DeckEditScreen:
	func _confirm_enabled() -> bool:
		return true


func _deck_text(deck_min: int, deck_max: int, deck_n: int, coll_n: int) -> String:
	var lines: PackedStringArray = ["deck_min,%d" % deck_min, "deck_max,%d" % deck_max]
	for i: int in deck_n:
		lines.append("deck,card_d%02d" % i)
	for i: int in coll_n:
		lines.append("collection,card_c%02d" % i)
	return "\n".join(lines)


func _make_deck(deck_min: int, deck_max: int, deck_n: int, coll_n: int) -> CampaignDeck:
	var d: CampaignDeck = CampaignDeck.from_text(_deck_text(deck_min, deck_max, deck_n, coll_n))
	assert_object(d).is_not_null()
	return d


func _make_screen(deck: CampaignDeck, mutant: Script = null) -> DeckEditScreen:
	var instance: DeckEditScreen = load(_SCENE_PATH).instantiate()
	# 先換腳本、再注入屬性(set_script 會清掉先前賦值,見 coding-standards.md 陷阱一)。
	if mutant != null:
		instance.set_script(mutant)
	instance.deck = deck
	get_tree().root.call_deferred("add_child", instance)
	await get_tree().process_frame
	await get_tree().process_frame
	return auto_free(instance)


func _row_buttons(screen: DeckEditScreen, col: int) -> Array[Button]:
	var container: VBoxContainer = screen.get_node("%DeckRows" if col == 0 else "%CollectionRows")
	var out: Array[Button] = []
	for child: Node in container.get_children():
		if child is Button:
			out.append(child as Button)
	return out


func _row_ids(screen: DeckEditScreen, col: int) -> Array[String]:
	var out: Array[String] = []
	for b: Button in _row_buttons(screen, col):
		out.append(String(b.get_meta(&"card_id")))
	return out


func _confirm_button(screen: DeckEditScreen) -> Button:
	return screen.get_node("%ConfirmButton") as Button


func _reason(screen: DeckEditScreen) -> String:
	return (screen.get_node("%ReasonLabel") as Label).text


func _action(screen: DeckEditScreen, action: StringName) -> void:
	var ev: InputEventAction = InputEventAction.new()
	ev.action = action
	ev.pressed = true
	var owner_control: Control = screen.get_viewport().gui_get_focus_owner()
	assert_object(owner_control).is_not_null()
	owner_control.gui_input.emit(ev)


## 把牌組調到恰好 [param target] 張(只用 004 的 API,不走畫面)。
func _set_working_size(deck: CampaignDeck, target: int) -> void:
	while deck.working_deck_ids().size() > target:
		deck.move_to_collection(deck.working_deck_ids()[0])
	while deck.working_deck_ids().size() < target:
		deck.move_to_deck(deck.collection_ids()[0])


# ---- AC1 ------------------------------------------------------------------

func test_ac1_move_out_then_in_keeps_total() -> void:
	var deck: CampaignDeck = _make_deck(8, 14, 10, 4)
	var screen: DeckEditScreen = await _make_screen(deck)
	var first_deck_id: String = _row_ids(screen, 0)[0]

	_row_buttons(screen, 0)[0].pressed.emit()

	assert_array(deck.collection_ids()).contains([first_deck_id])
	assert_array(_row_ids(screen, 1)).contains([first_deck_id])
	assert_array(_row_ids(screen, 0)).not_contains([first_deck_id])
	assert_int(deck.working_deck_ids().size() + deck.collection_ids().size()).is_equal(14)

	var first_coll_id: String = _row_ids(screen, 1)[0]
	_row_buttons(screen, 1)[0].pressed.emit()
	assert_array(deck.working_deck_ids()).contains([first_coll_id])
	assert_int(deck.working_deck_ids().size() + deck.collection_ids().size()).is_equal(14)


func test_ac1_focus_stays_at_same_position_after_move() -> void:
	var deck: CampaignDeck = _make_deck(8, 14, 10, 0)
	var screen: DeckEditScreen = await _make_screen(deck)
	var ids_before: Array[String] = _row_ids(screen, 0)

	_row_buttons(screen, 0)[2].pressed.emit()

	var focused: Control = screen.get_viewport().gui_get_focus_owner()
	assert_object(focused).is_not_null()
	assert_str(String((focused as Button).get_meta(&"card_id"))).is_equal(ids_before[3])


# ---- AC2 ------------------------------------------------------------------

func _check_boundary(screen: DeckEditScreen, deck: CampaignDeck, size: int, expect_enabled: bool) -> void:
	_set_working_size(deck, size)
	screen.call("_refresh", true)
	var btn: Button = _confirm_button(screen)
	assert_bool(btn.disabled).append_failure_message("size=%d" % size).is_equal(not expect_enabled)
	if expect_enabled:
		assert_str(_reason(screen)).is_empty()
	else:
		assert_str(_reason(screen)).append_failure_message("size=%d 原因需可見" % size).is_not_empty()
		assert_str(btn.text).is_equal(Loc.localize(&"deck.btn.confirm_disabled"))


func test_ac2_boundaries_7_8_14_15() -> void:
	var deck: CampaignDeck = _make_deck(8, 14, 8, 8)
	var screen: DeckEditScreen = await _make_screen(deck)
	_check_boundary(screen, deck, 7, false)
	_check_boundary(screen, deck, 8, true)
	_check_boundary(screen, deck, 14, true)
	_check_boundary(screen, deck, 15, false)


func test_ac2_moves_are_not_blocked_at_boundaries() -> void:
	var deck: CampaignDeck = _make_deck(8, 14, 14, 2)
	var screen: DeckEditScreen = await _make_screen(deck)
	_row_buttons(screen, 1)[0].pressed.emit()
	assert_int(deck.working_deck_ids().size()).is_equal(15)
	_set_working_size(deck, 8)
	screen.call("_refresh", true)
	_row_buttons(screen, 0)[0].pressed.emit()
	assert_int(deck.working_deck_ids().size()).is_equal(7)


## 限制必須來自 004:換一組上下限(3..5),4 張要可按、6 張不可按。
func _observe_custom_limits(mutant: Script) -> Dictionary:
	var deck: CampaignDeck = _make_deck(3, 5, 4, 4)
	var screen: DeckEditScreen = await _make_screen(deck, mutant)
	var at_four: bool = not _confirm_button(screen).disabled
	_set_working_size(deck, 6)
	screen.call("_refresh", true)
	var at_six: bool = not _confirm_button(screen).disabled
	return {"four_enabled": at_four, "six_enabled": at_six}


func test_ac2_limits_come_from_deck_not_screen() -> void:
	var seen: Dictionary = await _observe_custom_limits(null)
	assert_bool(seen["four_enabled"]).is_true()
	assert_bool(seen["six_enabled"]).is_false()


func test_ac2_confirm_rejection_comes_from_deck_and_stays_put() -> void:
	var deck: CampaignDeck = _make_deck(8, 14, 8, 2)
	var screen: DeckEditScreen = await _make_screen(deck)
	_set_working_size(deck, 7)
	screen.call("_refresh", true)
	monitor_signals(screen)
	screen.call("_on_confirm_pressed")
	await assert_signal(screen).wait_until(50).is_not_emitted("confirmed")
	assert_str(_reason(screen)).is_not_empty()
	assert_int(deck.confirmed_deck_ids().size()).is_equal(8)


# ---- AC3 ------------------------------------------------------------------

func test_ac3_gamepad_actions_only_reach_last_card_and_move_it() -> void:
	var deck: CampaignDeck = _make_deck(8, 14, 8, 12)
	var screen: DeckEditScreen = await _make_screen(deck)
	var last_id: String = deck.collection_ids()[11]
	_action(screen, &"ui_right")
	for i: int in 11:
		_action(screen, &"ui_down")
	var page_label: Label = screen.get_node("%CollectionPageLabel") as Label
	assert_str(page_label.text).is_equal(Loc.localize(&"deck.page_format") % [8, 12, 12])
	assert_array(_row_ids(screen, 1)).contains([last_id])
	var focused: Button = screen.get_viewport().gui_get_focus_owner() as Button
	assert_str(String(focused.get_meta(&"card_id"))).is_equal(last_id)
	focused.pressed.emit()
	assert_array(deck.working_deck_ids()).contains([last_id])


func test_ac3_shoulder_buttons_and_dpad_reach_confirm() -> void:
	var deck: CampaignDeck = _make_deck(8, 14, 8, 12)
	var screen: DeckEditScreen = await _make_screen(deck)
	_action(screen, &"ui_right")
	var rb: InputEventJoypadButton = InputEventJoypadButton.new()
	rb.button_index = JOY_BUTTON_RIGHT_SHOULDER
	rb.pressed = true
	screen._unhandled_input(rb)
	var page_label: Label = screen.get_node("%CollectionPageLabel") as Label
	assert_str(page_label.text).is_equal(Loc.localize(&"deck.page_format") % [8, 12, 12])
	var lb: InputEventJoypadButton = InputEventJoypadButton.new()
	lb.button_index = JOY_BUTTON_LEFT_SHOULDER
	lb.pressed = true
	screen._unhandled_input(lb)
	assert_str(page_label.text).is_equal(Loc.localize(&"deck.page_format") % [1, 7, 12])
	# 牌組欄(8 張)按到最後一張,再按下 → 確認鈕取得焦點。
	_action(screen, &"ui_left")
	for i: int in 8:
		_action(screen, &"ui_down")
	assert_object(screen.get_viewport().gui_get_focus_owner()).is_same(_confirm_button(screen))


func test_ac3_mouse_only_wheel_and_page_buttons_reach_last_card() -> void:
	var deck: CampaignDeck = _make_deck(8, 14, 8, 12)
	var screen: DeckEditScreen = await _make_screen(deck)
	var last_id: String = deck.collection_ids()[11]
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	_row_buttons(screen, 1)[0].gui_input.emit(wheel)
	assert_array(_row_ids(screen, 1)).contains([last_id])
	# 換頁鈕:回上一頁再用「下一頁」鈕回到最後一頁。
	(screen.get_node("%CollectionPrev") as Button).pressed.emit()
	assert_array(_row_ids(screen, 1)).not_contains([last_id])
	(screen.get_node("%CollectionNext") as Button).pressed.emit()
	assert_array(_row_ids(screen, 1)).contains([last_id])


func test_ac3_mouse_only_full_flow_out_in_confirm() -> void:
	var deck: CampaignDeck = _make_deck(8, 14, 10, 2)
	var screen: DeckEditScreen = await _make_screen(deck)
	monitor_signals(screen)
	_row_buttons(screen, 0)[0].pressed.emit()
	_row_buttons(screen, 1)[0].pressed.emit()
	_confirm_button(screen).pressed.emit()
	await assert_signal(screen).is_emitted("confirmed")
	assert_int(deck.confirmed_deck_ids().size()).is_equal(10)


# ---- AC4 ------------------------------------------------------------------

func test_ac4_no_way_back_signal_and_cancel_is_refused() -> void:
	var deck: CampaignDeck = _make_deck(8, 14, 10, 2)
	var screen: DeckEditScreen = await _make_screen(deck)
	var own_signals: Array[String] = []
	for s: Dictionary in screen.get_signal_list():
		if String(s["name"]) == "confirmed":
			own_signals.append("confirmed")
	assert_array(own_signals).is_equal(["confirmed"])
	# 沒有任何標示「取消 / 返回 / 營火」的按鈕。
	for b: Node in screen.find_children("*", "Button", true, false):
		assert_str((b as Button).text).is_not_equal("取消")
		assert_str((b as Button).text).is_not_equal("返回")
	monitor_signals(screen)
	var cancel: InputEventAction = InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	screen._unhandled_input(cancel)
	assert_str((screen.get_node("%StatusLabel") as Label).text).is_equal(Loc.localize(&"deck.reason.cancel_blocked"))
	assert_bool(screen.is_inside_tree()).is_true()
	await assert_signal(screen).wait_until(50).is_not_emitted("confirmed")


func test_ac4_confirm_emits_once_without_second_prompt() -> void:
	var deck: CampaignDeck = _make_deck(8, 14, 10, 0)
	var screen: DeckEditScreen = await _make_screen(deck)
	var children_before: int = screen.find_children("*", "", true, false).size()
	monitor_signals(screen)
	_confirm_button(screen).pressed.emit()
	await assert_signal(screen).is_emitted("confirmed")
	assert_int(screen.find_children("*", "", true, false).size()).is_equal(children_before)


# ---- AC6 敏感度證明(常駐;一個 mutant 一次獨立執行)-------------------------

func test_sensitivity_proof_own_limits_mutant_fails_ac2() -> void:
	var seen: Dictionary = await _observe_custom_limits(_MutantOwnLimits)
	# 真實畫面應是 true(見 test_ac2_limits_come_from_deck_not_screen);mutant 必須不同才算證明有牙。
	assert_bool(seen["four_enabled"]).is_false()


func test_sensitivity_proof_always_enabled_mutant_fails_ac2() -> void:
	var deck: CampaignDeck = _make_deck(8, 14, 8, 8)
	var screen: DeckEditScreen = await _make_screen(deck, _MutantAlwaysEnabled)
	_set_working_size(deck, 7)
	screen.call("_refresh", true)
	# 真實畫面 7 張時 disabled == true;mutant 讓它可按,AC2 的斷言會紅。
	assert_bool(_confirm_button(screen).disabled).is_false()
