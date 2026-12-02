# production/epics/campfire/story-007-campfire-screen.md
# 整合測試 —— 真實 CampfireScreen.tscn(經 load/instantiate,於進樹前注入 ledger)。
#
# 檔案存取聲明:①甲類 —— 被測程式自己讀的、已進版控的 assets/data 資料檔(營火旋鈕/模板、tuning、strings);
# 測試本身只在「乙類」一處讀檔:test_source_has_no_literal_cjk_outside_comments 讀 src/ui/campfire/*.gd 文字
# 斷言「畫面內無字面中文」(UX AC-8)。⚠️ 該斷言範圍不等於窮盡:反射、.tscn 屬性、字串拼接不在掃描視野內。
#
# 🔴 揭露:
# - 不開窗,故 AC9(人眼截圖)未做;像素/版面/截斷一概未驗。
# - AC3「只用手把/鍵盤」:headless 不送 InputEvent,本檔以「焦點擁有者 = 預期 Button、對它 pressed.emit()」
#   代替真實 ui_accept 派送,並直接呼叫 _unhandled_input 餵 ui_cancel。證明的是焦點順序與可達性,不是裝置派送。
# - 本畫面不向 CursorStateHost 註冊表面,故無相關測試。
extends GdUnitTestSuite

const _SCENE_PATH: String = "res://src/ui/campfire/CampfireScreen.tscn"
const _SRC_DIR: String = "res://src/ui/campfire/"


## mutant ① 預覽讀寫入前的值。
class _MutantPreviewReadsBefore extends CampfireScreen:
	func _preview_pool_for(_a: int, _b: int, _action: int) -> AffinityDataPool:
		return CampaignAffinityPoolRebuilder.rebuild(ledger)


## mutant ② 騎牆提示條件反置。
class _MutantStraddleInverted extends CampfireScreen:
	func _straddle_will_lose(before_pool: AffinityDataPool, after_pool: AffinityDataPool) -> bool:
		return not super(before_pool, after_pool)


## mutant ③ 說明句每次都顯示。
class _MutantHintAlways extends CampfireScreen:
	func _should_show_no_change_hint() -> bool:
		return true


## mutant ④ 拿掉 add_new_card 呼叫。
class _MutantNoAddNewCard extends CampfireScreen:
	func _register_new_card(_card_id: String, _card: Card) -> bool:
		return true


func before_test() -> void:
	CampaignProgress.reset_for_test()
	CampfireHintState.reset()


func after_test() -> void:
	CampaignProgress.reset_for_test()
	CampfireHintState.reset()


# ---- 夾具 ----------------------------------------------------------------------

func _make(script: Script = null, seed_ledger: CampaignAffinityLedger = null) -> CampfireScreen:
	var screen: CampfireScreen = load(_SCENE_PATH).instantiate() as CampfireScreen
	if script != null:
		# 🔴 set_script 必須在賦值 ledger 之前(會清掉先前賦值)。
		screen.set_script(script)
	screen.ledger = seed_ledger if seed_ledger != null else CampaignAffinityLedger.new()
	add_child(screen)
	auto_free(screen)
	return screen


func _node(screen: CampfireScreen, node_name: String) -> Node:
	return screen.find_child(node_name, true, false)


func _btn(screen: CampfireScreen, node_name: String) -> Button:
	return _node(screen, node_name) as Button


func _text(screen: CampfireScreen, node_name: String) -> String:
	return (_node(screen, node_name) as Label).text


func _press(screen: CampfireScreen, node_name: String) -> void:
	_btn(screen, node_name).pressed.emit()


## 走到預覽(CONFIRM)步驟。[param a]/[param b] 為 0 起算角色序數。
func _to_confirm(screen: CampfireScreen, a: int, b: int, action: CampfireWritePort.Action) -> void:
	_press(screen, "CharButton%d" % a)
	_press(screen, "CharButton%d" % b)
	_press(screen, "CareButton" if action == CampfireWritePort.Action.CARE else "QuestionButton")


func _loc(key: StringName) -> String:
	return Loc.localize(key)


func _state_word(state: AffinityRelation.RelationState) -> String:
	match state:
		AffinityRelation.RelationState.POS:
			return _loc(&"battle.relation.state.pos")
		AffinityRelation.RelationState.NEG:
			return _loc(&"battle.relation.state.neg")
	return _loc(&"battle.relation.state.none")


func _k() -> float:
	return AffinityTuning.from_text(FileAccess.get_file_as_string(CampfireScreen.TUNING_PATH)).neutral_band()


## 獨立預言:對一份 ledger 複本寫入一筆,回傳 [寫入前, 寫入後] 的關係三態。
func _oracle(seed_ledger: CampaignAffinityLedger, a: int, b: int, action: CampfireWritePort.Action) -> Array:
	var pair: AffinityTypes.Pair = AffinityTypes.pair_of(a as AffinityTypes.Character, b as AffinityTypes.Character)
	var copy: CampaignAffinityLedger = CampaignAffinityLedger.new()
	for e: CampaignAffinityLedger.Entry in seed_ledger.records():
		copy.append(e.pair, e.m, e.source)
	var before: AffinityRelation.RelationState = AffinityRelation.state_of(
		CampaignAffinityPoolRebuilder.rebuild(copy), pair, _k()
	)
	var m: float = CampfireKnobs.from_file().m()
	copy.append(pair, m if action == CampfireWritePort.Action.CARE else -m, AffinityTypes.Source.SUPPORT_CONVERSATION)
	var after: AffinityRelation.RelationState = AffinityRelation.state_of(
		CampaignAffinityPoolRebuilder.rebuild(copy), pair, _k()
	)
	return [before, after]


func _seeded(a: int, b: int, signed_m: float) -> CampaignAffinityLedger:
	var l: CampaignAffinityLedger = CampaignAffinityLedger.new()
	if signed_m != 0.0:
		l.append(
			AffinityTypes.pair_of(a as AffinityTypes.Character, b as AffinityTypes.Character),
			signed_m, AffinityTypes.Source.SUPPORT_CONVERSATION
		)
	return l


## 該組預覽「寫入後」那一行,是否符合預言(含「關係不變」格式)。
func _preview_matches_oracle(screen: CampfireScreen, oracle: Array) -> bool:
	var after_text: String = _text(screen, "AfterLabel")
	if oracle[0] == oracle[1]:
		return after_text == _loc(&"campfire.preview.unchanged")
	return after_text.contains(_state_word(oracle[1])) and after_text != _loc(&"campfire.preview.unchanged")


# ---- AC1 -----------------------------------------------------------------------

func test_campfire_preview_after_state_equals_real_state_of_for_10_pairs_2_actions_3_seeds() -> void:
	var checked: int = 0
	for pair_value: int in AffinityTypes.Pair.values():
		var members: Array = AffinityTypes.members_of(pair_value as AffinityTypes.Pair)
		var a: int = int(members[0])
		var b: int = int(members[1])
		for action: CampfireWritePort.Action in [CampfireWritePort.Action.CARE, CampfireWritePort.Action.QUESTION]:
			for seed_m: float in [0.0, 1.0, -1.0]:
				var seed_ledger: CampaignAffinityLedger = _seeded(a, b, seed_m)
				var oracle: Array = _oracle(seed_ledger, a, b, action)
				var screen: CampfireScreen = _make(null, seed_ledger)
				_to_confirm(screen, a, b, action)
				assert_bool(_preview_matches_oracle(screen, oracle)).append_failure_message(
					"AC1 預覽不符 pair=%d action=%d seed=%s 預覽='%s'" % [pair_value, action, seed_m, _text(screen, "AfterLabel")]
				).is_true()
				assert_str(_text(screen, "BeforeLabel")).contains(_state_word(oracle[0]))
				_press(screen, "ConfirmButton")
				assert_int(screen.step()).is_equal(CampfireScreen.Step.RESULT)
				assert_str(_text(screen, "ResultRelationLabel")).contains(_state_word(oracle[1]))
				checked += 1
	assert_int(checked).is_equal(60)


# ---- AC2 -----------------------------------------------------------------------

func test_campfire_straddle_warning_shows_when_write_makes_mai_lose_it() -> void:
	var screen: CampfireScreen = _make()
	_to_confirm(screen, 0, 4, CampfireWritePort.Action.CARE)
	assert_bool((_node(screen, "StraddleWarnLabel") as Label).visible).is_true()
	assert_str(_text(screen, "StraddleWarnLabel")).contains(Loc.character_name(5))


func test_campfire_straddle_warning_hidden_when_write_does_not_touch_mai() -> void:
	var screen: CampfireScreen = _make()
	_to_confirm(screen, 0, 1, CampfireWritePort.Action.CARE)
	assert_bool((_node(screen, "StraddleWarnLabel") as Label).visible).is_false()


func test_campfire_straddle_warning_hidden_when_mai_already_lost_it() -> void:
	var seed_ledger: CampaignAffinityLedger = _seeded(1, 4, 1.0)
	var screen: CampfireScreen = _make(null, seed_ledger)
	_to_confirm(screen, 0, 4, CampfireWritePort.Action.CARE)
	assert_bool((_node(screen, "StraddleWarnLabel") as Label).visible).is_false()


# ---- AC3 -----------------------------------------------------------------------

func test_campfire_full_flow_mouse_only_completes_and_leaves() -> void:
	var screen: CampfireScreen = _make()
	var emitted: Array[bool] = [false]
	screen.left_campfire.connect(func() -> void: emitted[0] = true)
	for round_index: int in 3:
		_to_confirm(screen, round_index, round_index + 1, CampfireWritePort.Action.CARE)
		_press(screen, "ConfirmButton")
		_press(screen, "ContinueButton")
	assert_bool(emitted[0]).is_true()


func _focused(screen: CampfireScreen) -> Control:
	return screen.get_viewport().gui_get_focus_owner()


func _accept_focused(screen: CampfireScreen) -> void:
	var f: Button = _focused(screen) as Button
	assert_object(f).append_failure_message("AC3 焦點不在任何 Button 上").is_not_null()
	f.pressed.emit()


func test_campfire_full_flow_focus_only_every_step_has_focused_button() -> void:
	var screen: CampfireScreen = _make()
	assert_str(String(_focused(screen).name)).is_equal("CharButton0")
	_accept_focused(screen)
	assert_int(screen.step()).is_equal(CampfireScreen.Step.PICK_SECOND)
	assert_str(String(_focused(screen).name)).is_equal("CharButton1")
	_accept_focused(screen)
	assert_int(screen.step()).is_equal(CampfireScreen.Step.PICK_ACTION)
	assert_str(String(_focused(screen).name)).is_equal("CareButton")
	_accept_focused(screen)
	assert_int(screen.step()).is_equal(CampfireScreen.Step.CONFIRM)
	assert_str(String(_focused(screen).name)).is_equal("ConfirmButton")
	_accept_focused(screen)
	assert_int(screen.step()).is_equal(CampfireScreen.Step.RESULT)
	assert_str(String(_focused(screen).name)).is_equal("ContinueButton")
	_accept_focused(screen)
	assert_int(screen.step()).is_equal(CampfireScreen.Step.PICK_FIRST)


func test_campfire_cancel_action_steps_back_one_step_at_a_time() -> void:
	var screen: CampfireScreen = _make()
	_to_confirm(screen, 0, 1, CampfireWritePort.Action.CARE)
	var cancel: InputEventAction = InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	screen._unhandled_input(cancel)
	assert_int(screen.step()).is_equal(CampfireScreen.Step.PICK_ACTION)
	screen._unhandled_input(cancel)
	assert_int(screen.step()).is_equal(CampfireScreen.Step.PICK_SECOND)
	screen._unhandled_input(cancel)
	assert_int(screen.step()).is_equal(CampfireScreen.Step.PICK_FIRST)
	assert_int(screen.ledger.records().size()).is_equal(0)


# ---- AC4 -----------------------------------------------------------------------

func test_campfire_relation_states_have_distinct_word_and_shape_badge() -> void:
	var screen: CampfireScreen = _make()
	var texts: Array[String] = []
	for state: AffinityRelation.RelationState in [
		AffinityRelation.RelationState.POS, AffinityRelation.RelationState.NONE, AffinityRelation.RelationState.NEG
	]:
		var t: String = screen._relation_text(state)
		assert_str(t).contains(_state_word(state))
		texts.append(t)
	var badges: Array[String] = [texts[0].substr(0, 2), texts[1].substr(0, 2), texts[2].substr(0, 2)]
	assert_array(badges).has_size(3)
	assert_bool(badges[0] != badges[1] and badges[1] != badges[2] and badges[0] != badges[2]).is_true()
	# 預覽畫面上實際出現(關心 -> 好感)。
	_to_confirm(screen, 0, 1, CampfireWritePort.Action.CARE)
	assert_str(_text(screen, "AfterLabel")).contains(CampfireScreen.BADGE_POS + _state_word(AffinityRelation.RelationState.POS))


# ---- AC5 -----------------------------------------------------------------------

func test_campfire_used_pair_is_disabled_with_reason_and_cannot_be_picked() -> void:
	var screen: CampfireScreen = _make()
	_to_confirm(screen, 0, 1, CampfireWritePort.Action.CARE)
	_press(screen, "ConfirmButton")
	_press(screen, "ContinueButton")
	_press(screen, "CharButton0")
	var used: Button = _btn(screen, "CharButton1")
	assert_bool(used.disabled).is_true()
	assert_str(used.text).contains(_loc(&"campfire.disabled.pair_used"))
	used.pressed.emit()
	assert_int(screen.step()).is_equal(CampfireScreen.Step.PICK_SECOND)
	assert_bool(_btn(screen, "CharButton2").disabled).is_false()


# ---- AC6 -----------------------------------------------------------------------

func _unchanged_hint_visible_on_new_screen(script: Script = null) -> bool:
	var screen: CampfireScreen = _make(script, _seeded(0, 1, 1.0))
	_to_confirm(screen, 0, 1, CampfireWritePort.Action.CARE)
	assert_str(_text(screen, "AfterLabel")).is_equal(_loc(&"campfire.preview.unchanged"))
	return (_node(screen, "UnchangedHintLabel") as Label).visible


func test_campfire_no_change_hint_shows_first_time_only_then_again_after_new_game() -> void:
	assert_bool(_unchanged_hint_visible_on_new_screen()).is_true()
	assert_bool(_unchanged_hint_visible_on_new_screen()).is_false()
	CampfireHintState.reset()
	assert_bool(_unchanged_hint_visible_on_new_screen()).is_true()


func test_campfire_changed_preview_never_shows_no_change_hint() -> void:
	var screen: CampfireScreen = _make()
	_to_confirm(screen, 0, 1, CampfireWritePort.Action.CARE)
	assert_bool((_node(screen, "UnchangedHintLabel") as Label).visible).is_false()
	assert_bool(CampfireHintState.no_change_hint_shown()).is_false()


# ---- AC7 -----------------------------------------------------------------------

func test_campfire_strength_hidden_before_confirm_and_shown_in_result() -> void:
	var screen: CampfireScreen = _make()
	_to_confirm(screen, 0, 1, CampfireWritePort.Action.CARE)
	var prefix: String = _loc(&"campfire.result.card_strength_format").split("%")[0]
	for node: Node in screen.find_children("*", "Label", true, false):
		var label: Label = node as Label
		if label.is_visible_in_tree():
			assert_str(label.text).append_failure_message("AC7 確認前出現強度:%s" % label.name).not_contains(prefix)
	_press(screen, "ConfirmButton")
	var card: Card = CampaignProgress.deck().registered_card("camp_r1_c1_c2_care")
	assert_object(card).is_not_null()
	assert_str(_text(screen, "ResultStrengthLabel")).is_equal(
		_loc(&"campfire.result.card_strength_format") % card.effect_value
	)


# ---- AC8 -----------------------------------------------------------------------

func test_campfire_leave_without_action_shows_warning_and_leaves_after_confirm() -> void:
	var screen: CampfireScreen = _make()
	var emitted: Array[bool] = [false]
	screen.left_campfire.connect(func() -> void: emitted[0] = true)
	_press(screen, "LeaveButton")
	assert_bool((_node(screen, "LeaveWarnLabel") as Label).visible).is_true()
	assert_str(String(_focused(screen).name)).is_equal("StayButton")
	_press(screen, "StayButton")
	assert_bool(emitted[0]).is_false()
	_press(screen, "LeaveButton")
	_press(screen, "LeaveConfirmButton")
	assert_bool(emitted[0]).is_true()
	assert_int(screen.ledger.records().size()).is_equal(0)


func test_campfire_leave_after_an_action_has_no_warning() -> void:
	var screen: CampfireScreen = _make()
	_to_confirm(screen, 0, 1, CampfireWritePort.Action.CARE)
	_press(screen, "ConfirmButton")
	_press(screen, "ContinueButton")
	_press(screen, "LeaveButton")
	assert_bool((_node(screen, "LeaveWarnLabel") as Label).visible).is_false()


# ---- AC11 / AC12 ---------------------------------------------------------------

func test_campfire_confirm_adds_same_card_instance_to_deck_marked_new() -> void:
	var screen: CampfireScreen = _make()
	_to_confirm(screen, 0, 2, CampfireWritePort.Action.QUESTION)
	_press(screen, "ConfirmButton")
	var deck: CampaignDeck = CampaignProgress.deck()
	var id: String = "camp_r1_c1_c3_question"
	assert_array(deck.confirmed_deck_ids()).contains([id])
	assert_bool(deck.is_new(id)).is_true()
	assert_object(deck.registered_card(id)).is_same(screen._result_card)
	assert_int(screen._result_card.delta_atk).is_greater(0)


func test_campfire_confirm_goes_to_collection_when_deck_is_full() -> void:
	var deck: CampaignDeck = CampaignProgress.deck()
	var filler: int = 0
	while deck.confirmed_deck_ids().size() < deck.deck_max():
		deck.add_new_card("filler_%d" % filler)
		filler += 1
	var screen: CampfireScreen = _make()
	_to_confirm(screen, 0, 1, CampfireWritePort.Action.CARE)
	_press(screen, "ConfirmButton")
	var id: String = "camp_r1_c1_c2_care"
	assert_array(deck.confirmed_deck_ids()).not_contains([id])
	assert_array(deck.collection_ids()).contains([id])
	assert_object(deck.registered_card(id)).is_same(screen._result_card)
	assert_str(_text(screen, "ResultStatusLabel")).is_equal(_loc(&"campfire.result.card_in_collection"))


func test_campfire_add_new_card_false_is_not_silent_and_card_not_claimed() -> void:
	var deck: CampaignDeck = CampaignProgress.deck()
	assert_bool(deck.add_new_card("camp_r1_c1_c2_care")).is_true()
	var screen: CampfireScreen = _make()
	_to_confirm(screen, 0, 1, CampfireWritePort.Action.CARE)
	_press(screen, "ConfirmButton")
	assert_str(_text(screen, "ResultStatusLabel")).is_equal(_loc(&"campfire.result.card_failed"))
	assert_str(_text(screen, "ResultCardLabel")).is_empty()
	assert_object(deck.registered_card("camp_r1_c1_c2_care")).is_null()


func test_campfire_card_resolves_in_next_mission_battle_deck() -> void:
	var screen: CampfireScreen = _make()
	_to_confirm(screen, 0, 1, CampfireWritePort.Action.CARE)
	_press(screen, "ConfirmButton")
	var resolved: Variant = CampaignCardResolver.new().cards_for_battle(2, CampaignProgress.deck())
	assert_object(resolved).append_failure_message("AC12 解析回 null").is_not_null()
	var ids: Array[String] = []
	for c: Card in (resolved as Array):
		ids.append(c.id)
	assert_array(ids).contains(["camp_r1_c1_c2_care"])


# ---- 其他 ----------------------------------------------------------------------

func test_campfire_rounds_run_out_after_three_actions_and_continue_leaves() -> void:
	var screen: CampfireScreen = _make()
	var emitted: Array[bool] = [false]
	screen.left_campfire.connect(func() -> void: emitted[0] = true)
	_to_confirm(screen, 0, 1, CampfireWritePort.Action.CARE)
	_press(screen, "ConfirmButton")
	_press(screen, "ContinueButton")
	_to_confirm(screen, 0, 2, CampfireWritePort.Action.CARE)
	_press(screen, "ConfirmButton")
	_press(screen, "ContinueButton")
	_to_confirm(screen, 1, 2, CampfireWritePort.Action.QUESTION)
	_press(screen, "ConfirmButton")
	assert_str(_text(screen, "ResultStatusLabel")).is_not_empty()
	assert_str(_btn(screen, "ContinueButton").text).is_equal(_loc(&"campfire.btn.to_deck_edit"))
	assert_bool(emitted[0]).is_false()
	_press(screen, "ContinueButton")
	assert_bool(emitted[0]).is_true()
	assert_int(screen.ledger.records().size()).is_equal(3)


func test_campfire_write_order_follows_confirm_order() -> void:
	var screen: CampfireScreen = _make()
	_to_confirm(screen, 2, 3, CampfireWritePort.Action.CARE)
	_press(screen, "ConfirmButton")
	_press(screen, "ContinueButton")
	_to_confirm(screen, 0, 1, CampfireWritePort.Action.QUESTION)
	_press(screen, "ConfirmButton")
	var records: Array[CampaignAffinityLedger.Entry] = screen.ledger.records()
	assert_int(records[0].pair).is_equal(AffinityTypes.Pair.C3_C4)
	assert_int(records[1].pair).is_equal(AffinityTypes.Pair.C1_C2)
	assert_float(records[1].m).is_less(0.0)


func test_campfire_without_ledger_disables_picking() -> void:
	var screen: CampfireScreen = load(_SCENE_PATH).instantiate() as CampfireScreen
	add_child(screen)
	auto_free(screen)
	_press(screen, "CharButton0")
	assert_int(screen.step()).is_equal(CampfireScreen.Step.PICK_FIRST)


func test_source_has_no_literal_cjk_outside_comments() -> void:
	var cjk: RegEx = RegEx.create_from_string("[\\x{4e00}-\\x{9fff}]")
	for file_name: String in DirAccess.get_files_at(_SRC_DIR):
		if not file_name.ends_with(".gd"):
			continue
		var lines: PackedStringArray = FileAccess.get_file_as_string(_SRC_DIR + file_name).split("\n")
		for i: int in lines.size():
			var line: String = lines[i].strip_edges()
			if line.begins_with("#"):
				continue
			assert_object(cjk.search(line)).append_failure_message(
				"%s:%d 出現字面中文:%s" % [file_name, i + 1, line]
			).is_null()


# ---- 敏感度證明(常駐;一個 mutant 一次獨立執行)--------------------------------

func test_sensitivity_proof_mutant_preview_reads_before_value_is_caught_by_ac1() -> void:
	var seed_ledger: CampaignAffinityLedger = _seeded(0, 1, 0.0)
	var oracle: Array = _oracle(seed_ledger, 0, 1, CampfireWritePort.Action.CARE)
	var screen: CampfireScreen = _make(_MutantPreviewReadsBefore, seed_ledger)
	_to_confirm(screen, 0, 1, CampfireWritePort.Action.CARE)
	assert_bool(oracle[0] != oracle[1]).is_true()
	assert_bool(_preview_matches_oracle(screen, oracle)).is_false()


func test_sensitivity_proof_mutant_inverted_straddle_is_caught_by_ac2() -> void:
	var lose: CampfireScreen = _make(_MutantStraddleInverted)
	_to_confirm(lose, 0, 4, CampfireWritePort.Action.CARE)
	assert_bool((_node(lose, "StraddleWarnLabel") as Label).visible).is_false()
	var keep: CampfireScreen = _make(_MutantStraddleInverted)
	_to_confirm(keep, 0, 1, CampfireWritePort.Action.CARE)
	assert_bool((_node(keep, "StraddleWarnLabel") as Label).visible).is_true()


func test_sensitivity_proof_mutant_hint_always_is_caught_by_ac6() -> void:
	assert_bool(_unchanged_hint_visible_on_new_screen(_MutantHintAlways)).is_true()
	assert_bool(_unchanged_hint_visible_on_new_screen(_MutantHintAlways)).is_true()


func test_sensitivity_proof_mutant_no_add_new_card_is_caught_by_ac11() -> void:
	var screen: CampfireScreen = _make(_MutantNoAddNewCard)
	_to_confirm(screen, 0, 1, CampfireWritePort.Action.CARE)
	_press(screen, "ConfirmButton")
	assert_array(CampaignProgress.deck().confirmed_deck_ids()).not_contains(["camp_r1_c1_c2_care"])
	assert_object(CampaignProgress.deck().registered_card("camp_r1_c1_c2_care")).is_null()
