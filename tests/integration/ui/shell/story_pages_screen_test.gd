# StoryPagesScreen(src/ui/shell/story_pages_screen.gd)整合測試。
# Story:production/epics/game-shell/story-012-story-pages-screen.md
#
# 🔴 甲類明文例外(.claude/rules/test-standards.md 2026-09-16 裁決):本檔直接 instantiate 真實
# 場景,頁面來自已進版控的唯讀 assets/data/narrative/story_pages.txt(opening 13 頁、ending 10 頁)
# 與 strings.csv 翻譯。不能用注入取代:AC9 要驗的是「會被提交的那份資料」驅動得動畫面。
# ⚠️ 未包含窮盡性:不證明正文與草稿逐字一致,也不證明畫面外觀(待管理者目視)。
#
# 敏感度證明(常駐 mutant,set_script 在進樹前、在設任何屬性之前 —— Case A):
#  - _MutantNoEchoFilter(AC6)、_MutantEmitEveryTime(AC5)、_MutantNoHandoff(AC7)。
#
# 測試清單與可證性:
#  1 test_advance_through_all_pages_emits_once ........ 可證 -> #5 (AC5 mutant)
#  2 test_skip_via_menu_action_emits_once
#  3 test_skip_button_click_emits_once
#  4 test_confirm_after_finished_does_not_emit_again ... 可證 -> #5
#  5 test_sensitivity_proof_double_emit_is_detected .... 本身即證明
#  6 test_key_echo_does_not_advance
#  7 test_sensitivity_proof_echo_filter_removed ........ 本身即證明
#  8 test_gamepad_a_advances
#  9 test_mouse_left_click_anywhere_advances
# 10 test_doll_page_shows_speaker_and_narration_hides_it
# 11 test_ui_texts_come_from_localization ............. A′(斷言 CSV 內容)。⚠️ 未證明
# 12 test_unload_unregisters_surface ................... 可證 -> #13
# 13 test_sensitivity_proof_no_unregister_leaves_surface  本身即證明
# 14 test_confirm_on_skip_cursor_target_skips
extends GdUnitTestSuite

const SCENE_PATH: String = "res://src/ui/shell/StoryPagesScreen.tscn"

var _snap: CursorHostSnapshot
var _screens: Array[StoryPagesScreen] = []


class _MutantNoEchoFilter extends StoryPagesScreen:
	func _is_echo(_event: InputEvent) -> bool:
		return false


class _MutantEmitEveryTime extends StoryPagesScreen:
	func _finish() -> void:
		_finished = true
		story_finished.emit()


class _MutantNoHandoff extends StoryPagesScreen:
	func _on_tree_exited_cursor_handoff() -> void:
		pass


func before_test() -> void:
	_snap = CursorHostSnapshot.capture()


func after_test() -> void:
	for s: StoryPagesScreen in _screens:
		if is_instance_valid(s):
			if s.is_inside_tree():
				remove_child(s)
			s.free()
	_screens.clear()
	_snap.restore()


func _make(id: String, mutant: GDScript = null) -> StoryPagesScreen:
	var instance: StoryPagesScreen = load(SCENE_PATH).instantiate()
	if mutant != null:
		instance.set_script(mutant)  # 必須在設任何屬性之前
	instance.sequence_id = id
	add_child(instance)
	_screens.append(instance)
	return instance


func _key(code: Key, echo: bool = false) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	ev.echo = echo
	return ev


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var pad: InputEventJoypadButton = InputEventJoypadButton.new()
	pad.button_index = button
	pad.pressed = true
	return pad


func _click_at(pos: Vector2) -> InputEventMouseButton:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	return ev


func _count(screen: StoryPagesScreen) -> Array:
	var counter: Array = [0]
	screen.story_finished.connect(func() -> void: counter[0] += 1)
	return counter


func _registered_surface() -> Object:
	var registry: CursorSurfaceRegistry = CursorStateHost.get(&"_registry") as CursorSurfaceRegistry
	return registry.get_surface(CursorTypes.SurfaceType.DIALOGUE_CHOICE)


func test_advance_through_all_pages_emits_once() -> void:
	var screen: StoryPagesScreen = _make("ending")
	var counter: Array = _count(screen)
	var total: int = screen.diagnostic_page_count()
	assert_int(total).is_equal(10)
	for i: int in range(total - 1):
		assert_bool(screen.handle_input_event(_key(KEY_ENTER))).is_true()
		assert_int(screen.diagnostic_page_index()).is_equal(i + 1)
		assert_int(counter[0]).is_equal(0)
	screen.handle_input_event(_key(KEY_ENTER))
	assert_int(counter[0]).is_equal(1)
	assert_bool(screen.diagnostic_is_finished()).is_true()


func test_skip_via_menu_action_emits_once() -> void:
	var screen: StoryPagesScreen = _make("opening")
	var counter: Array = _count(screen)
	assert_bool(screen.handle_input_event(_key(KEY_M))).is_true()
	screen.handle_input_event(_key(KEY_M))
	assert_int(counter[0]).is_equal(1)


func test_skip_button_click_emits_once() -> void:
	var screen: StoryPagesScreen = _make("opening")
	var counter: Array = _count(screen)
	screen.diagnostic_skip_button().pressed.emit()
	screen.diagnostic_skip_button().pressed.emit()
	assert_int(counter[0]).is_equal(1)
	# 點在略過按鈕上不得同時被當成「推進」。
	var screen2: StoryPagesScreen = _make("opening")
	assert_bool(screen2.handle_input_event(_click_at(screen2.diagnostic_skip_button_center()))).is_false()
	assert_int(screen2.diagnostic_page_index()).is_equal(0)


func test_confirm_after_finished_does_not_emit_again() -> void:
	var screen: StoryPagesScreen = _make("ending")
	var counter: Array = _count(screen)
	for i: int in range(screen.diagnostic_page_count()):
		screen.handle_input_event(_key(KEY_ENTER))
	screen.handle_input_event(_key(KEY_ENTER))
	screen.handle_input_event(_key(KEY_M))
	assert_int(counter[0]).is_equal(1)
	var screen2: StoryPagesScreen = _make("ending")
	var counter2: Array = _count(screen2)
	screen2.handle_input_event(_key(KEY_M))
	screen2.handle_input_event(_key(KEY_ENTER))
	assert_int(counter2[0]).is_equal(1)


func test_sensitivity_proof_double_emit_is_detected() -> void:
	var screen: StoryPagesScreen = _make("ending", _MutantEmitEveryTime)
	var counter: Array = _count(screen)
	screen.handle_input_event(_key(KEY_M))
	screen.handle_input_event(_key(KEY_M))
	# 突變版:沒有只發一次的守衛,發了兩次 —— 證明上面的測試抓得到。
	assert_int(counter[0]).is_equal(2)


func test_key_echo_does_not_advance() -> void:
	var screen: StoryPagesScreen = _make("opening")
	assert_bool(screen.handle_input_event(_key(KEY_ENTER, true))).is_false()
	assert_int(screen.diagnostic_page_index()).is_equal(0)


func test_sensitivity_proof_echo_filter_removed() -> void:
	var screen: StoryPagesScreen = _make("opening", _MutantNoEchoFilter)
	screen.handle_input_event(_key(KEY_ENTER, true))
	assert_int(screen.diagnostic_page_index()).is_equal(1)


func test_gamepad_a_advances() -> void:
	var screen: StoryPagesScreen = _make("opening")
	assert_bool(screen.handle_input_event(_pad(JOY_BUTTON_A))).is_true()
	assert_int(screen.diagnostic_page_index()).is_equal(1)


func test_mouse_left_click_anywhere_advances() -> void:
	var screen: StoryPagesScreen = _make("opening")
	assert_bool(screen.handle_input_event(_click_at(Vector2(5, 5)))).is_true()
	assert_int(screen.diagnostic_page_index()).is_equal(1)
	var right: InputEventMouseButton = _click_at(Vector2(5, 5))
	right.button_index = MOUSE_BUTTON_RIGHT
	assert_bool(screen.handle_input_event(right)).is_false()
	assert_int(screen.diagnostic_page_index()).is_equal(1)


func test_doll_page_shows_speaker_and_narration_hides_it() -> void:
	var screen: StoryPagesScreen = _make("opening")
	assert_bool(screen.diagnostic_speaker_visible()).is_false()
	for i: int in range(9):  # 到 seq 10(索引 9)= O-10 人偶
		screen.advance()
	assert_bool(screen.diagnostic_speaker_visible()).is_true()
	assert_str(screen.diagnostic_speaker_text()).is_equal(Loc.localize(StoryPagesScreen.TEXT_DOLL))
	screen.advance()
	assert_bool(screen.diagnostic_speaker_visible()).is_false()


func test_ui_texts_come_from_localization() -> void:
	var screen: StoryPagesScreen = _make("opening")
	assert_str(screen.diagnostic_skip_button_text()).is_equal(Loc.localize(StoryPagesScreen.TEXT_SKIP))
	assert_str(screen.diagnostic_next_hint_text()).is_equal(Loc.localize(StoryPagesScreen.TEXT_NEXT))
	assert_str(screen.diagnostic_text()).is_equal(Loc.localize(&"story.opening.p01"))


func test_unload_unregisters_surface() -> void:
	var screen: StoryPagesScreen = _make("opening")
	assert_bool(_registered_surface() == screen).is_true()
	remove_child(screen)
	assert_object(_registered_surface()).is_null()
	assert_bool(CursorStateHost.is_current_target_valid()).is_false()


func test_sensitivity_proof_no_unregister_leaves_surface() -> void:
	var screen: StoryPagesScreen = _make("opening", _MutantNoHandoff)
	remove_child(screen)
	# 突變版:離樹後註冊表仍殘留本畫面。
	assert_bool(_registered_surface() == screen).is_true()


func test_confirm_on_skip_cursor_target_skips() -> void:
	var screen: StoryPagesScreen = _make("opening")
	var counter: Array = _count(screen)
	CursorStateHost.set_target(CursorTarget.make(CursorTypes.SurfaceType.DIALOGUE_CHOICE, StoryPagesScreen.TARGET_SKIP))
	screen.handle_input_event(_key(KEY_ENTER))
	assert_int(counter[0]).is_equal(1)
	assert_int(screen.diagnostic_page_index()).is_equal(0)
