# production/epics/campfire/story-010 + docs/reviews/campfire-lines-placement-ux-2026-12-02.md —— L1~L5
# 整合測試:真實 CampfireScreen.tscn(load/instantiate,進樹前注入 ledger)。
#
# 檔案存取聲明:甲類 —— 被測程式自己讀的、已進版控的 assets/data 資料檔(短句表、strings);測試本身不讀檔。
# 🔴 揭露:不開窗,L6(1280×720 / 1920×1080 截圖、不截斷)人眼項未做;像素/版面一概未驗。
extends GdUnitTestSuite

const _SCENE_PATH: String = "res://src/ui/campfire/CampfireScreen.tscn"


## mutant:輪替固定第 1 句(L2 應紅)。
class _MutantAlwaysFirstLine extends CampfireScreen:
	func _pick_result_line() -> String:
		var pair_tok: String = CampfireLines.pair_token(_first + 1, _second + 1)
		var action_tok: String = CampfireLines.action_token(_action == CampfireWritePort.Action.CARE)
		var entry: Dictionary = _lines.lookup(pair_tok, action_tok, 1)
		return Loc.localize(&"campfire.result.line_format") % [
			Loc.character_name(int(entry["speaker"])), Loc.localize(entry["key"])
		]


## 缺資料情境(L5):短句表是空的。
class _NoLinesData extends CampfireScreen:
	func _load_data() -> void:
		super()
		_lines = CampfireLines.from_text("")


func before_test() -> void:
	CampaignProgress.reset_for_test()
	CampfireHintState.reset()


func after_test() -> void:
	CampaignProgress.reset_for_test()
	CampfireHintState.reset()


func _make(script: Script = null) -> CampfireScreen:
	var screen: CampfireScreen = load(_SCENE_PATH).instantiate() as CampfireScreen
	if script != null:
		# 🔴 set_script 必須在賦值 ledger 之前(會清掉先前賦值)。
		screen.set_script(script)
	screen.ledger = CampaignAffinityLedger.new()
	add_child(screen)
	auto_free(screen)
	return screen


func _node(screen: CampfireScreen, node_name: String) -> Node:
	return screen.find_child(node_name, true, false)


func _press(screen: CampfireScreen, node_name: String) -> void:
	(_node(screen, node_name) as Button).pressed.emit()


func _to_confirm(screen: CampfireScreen, a: int, b: int, care: bool) -> void:
	_press(screen, "CharButton%d" % a)
	_press(screen, "CharButton%d" % b)
	_press(screen, "CareButton" if care else "QuestionButton")


## 做一次動作並回傳結果層短句文字。
func _do_action(script: Script, a: int, b: int, care: bool) -> String:
	var screen: CampfireScreen = _make(script)
	_to_confirm(screen, a, b, care)
	_press(screen, "ConfirmButton")
	return (_node(screen, "ResultLineLabel") as Label).text


func _expected(speaker: int, key: StringName) -> String:
	return Loc.localize(&"campfire.result.line_format") % [Loc.character_name(speaker), Loc.localize(key)]


func test_result_line_shows_after_confirm_not_before() -> void:
	var screen: CampfireScreen = _make()
	_to_confirm(screen, 0, 1, true)
	var line: Label = _node(screen, "ResultLineLabel") as Label
	assert_bool(line.is_visible_in_tree()).is_false()
	_press(screen, "ConfirmButton")
	assert_bool(line.is_visible_in_tree()).is_true()
	assert_str(line.text).is_equal(_expected(1, &"campfire.line.c1_c2.care.1"))


func test_result_line_rotates_by_times_done_per_pair_and_action_and_resets_on_new_game() -> void:
	assert_str(_do_action(null, 0, 1, true)).is_equal(_expected(1, &"campfire.line.c1_c2.care.1"))
	# 關心已做 1 次 -> 句 2;質問自己計數 -> 句 1
	assert_str(_do_action(null, 1, 0, true)).is_equal(_expected(2, &"campfire.line.c1_c2.care.2"))
	assert_str(_do_action(null, 0, 1, false)).is_equal(_expected(1, &"campfire.line.c1_c2.question.1"))
	assert_str(_do_action(null, 0, 1, true)).is_equal(_expected(1, &"campfire.line.c1_c2.care.1"))
	CampfireHintState.reset()
	assert_str(_do_action(null, 0, 1, true)).is_equal(_expected(1, &"campfire.line.c1_c2.care.1"))


## L3:說話者來自資料。c3_c4 care 第 1 句草稿標秦亦柔(roster 4)。
func test_result_line_speaker_comes_from_data_for_non_low_first_case() -> void:
	var text: String = _do_action(null, 2, 3, true)
	assert_str(text).is_equal(_expected(4, &"campfire.line.c3_c4.care.1"))
	assert_bool(text.begins_with(Loc.character_name(4))).is_true()


func test_result_line_is_first_child_of_result_panel() -> void:
	var screen: CampfireScreen = _make()
	var line: Node = _node(screen, "ResultLineLabel")
	var card: Node = _node(screen, "ResultCardLabel")
	assert_object(line.get_parent()).is_same(card.get_parent())
	assert_int(line.get_index()).is_less(card.get_index())
	assert_int(line.get_index()).is_equal(0)


func test_result_line_missing_data_shows_no_empty_prefix() -> void:
	var screen: CampfireScreen = _make(_NoLinesData)
	_to_confirm(screen, 0, 1, true)
	_press(screen, "ConfirmButton")
	var line: Label = _node(screen, "ResultLineLabel") as Label
	assert_str(line.text).is_empty()
	assert_bool(line.visible).is_false()
	assert_int(screen.step()).is_equal(CampfireScreen.Step.RESULT)


# ---- 敏感度證明(常駐)----------------------------------------------------------

func test_sensitivity_proof_mutant_always_first_line_is_caught_by_l2() -> void:
	_do_action(_MutantAlwaysFirstLine, 0, 1, true)
	var second: String = _do_action(_MutantAlwaysFirstLine, 0, 1, true)
	# L2 的斷言(第 2 次應為句 2)對 mutant 不成立 = 偵測器抓到了固定第 1 句。
	assert_str(second).is_not_equal(_expected(2, &"campfire.line.c1_c2.care.2"))
