## 設定畫面「先猜後看」常駐說明句(裁決 47;UX 規格 docs/reviews/two-explanations-ux-2026-12-04.md 項目一)。
##
## 真實場景載入(load() SettingsScreen.tscn,不自組替身節點鏈);宿主為指定大小的 Control,
## SettingsScreen 根節點滿版錨點,故版面等同於該解析度的視窗。
## 檔案存取類別:本檔不讀寫任何檔案。文字比對走 Loc.localize 的 key,不寫中文字面值。
##
## 範圍聲明:headless 量到的是節點矩形(Label 自動換行後的實際高度),不證明字型渲染後
## 的視覺品質;960x540 與 1920x1080 的人眼確認需開窗,由管理者在家簽核。
##
## 敏感度證明(常駐 mutant,進樹前 set_script):
##   _MutantOverlongHint 把說明句換成 300 字 → 版面偵測器必須判為「超出面板/視窗」。
##   _MutantEmptyHint 把說明句清空 → 文字偵測器必須判為「無說明」。
extends GdUnitTestSuite

const _SCENE_PATH: String = "res://src/ui/shell/SettingsScreen.tscn"
const _ROWS: String = "Panel/ContentMargin/Rows/"
const _SIZES: Array[Vector2i] = [Vector2i(960, 540), Vector2i(1920, 1080)]


class _MutantOverlongHint extends SettingsScreen:
	func _ready() -> void:
		super._ready()
		(get_node("Panel/ContentMargin/Rows/EgmHintLabel") as Label).text = "字".repeat(300)


class _MutantEmptyHint extends SettingsScreen:
	func _ready() -> void:
		super._ready()
		(get_node("Panel/ContentMargin/Rows/EgmHintLabel") as Label).text = ""


var _host_snap: CursorHostSnapshot = null


func before_test() -> void:
	_host_snap = CursorHostSnapshot.capture()


func after_test() -> void:
	_host_snap.restore()
	GameSettings.reset_for_test()


func _make(size: Vector2i, script: Script = null) -> SettingsScreen:
	var host: Control = Control.new()
	host.size = Vector2(size)
	auto_free(host)
	add_child(host)
	var inst: SettingsScreen = load(_SCENE_PATH).instantiate()
	if script != null:
		inst.set_script(script)
	host.add_child(inst)
	await get_tree().process_frame
	await get_tree().process_frame
	return inst


## 回傳違規描述陣列(空 = 版面 OK)。同時印出量到的矩形供回報。
func _layout_violations(s: SettingsScreen, size: Vector2i) -> Array[String]:
	var out: Array[String] = []
	var host_rect: Rect2 = Rect2(Vector2.ZERO, Vector2(size))
	var panel: Rect2 = (s.get_node("Panel") as Control).get_global_rect()
	var hint: Label = s.get_node(_ROWS + "EgmHintLabel")
	var hint_r: Rect2 = hint.get_global_rect()
	var egm_r: Rect2 = (s.get_node(_ROWS + "EgmToggleRow") as Control).get_global_rect()
	var hide_r: Rect2 = (s.get_node(_ROWS + "HideAffinityRow") as Control).get_global_rect()
	var back_r: Rect2 = (s.get_node(_ROWS + "BackRow") as Control).get_global_rect()
	print("MEASURE @%s panel=%s hint=%s egm=%s hide=%s back=%s lines=%d" % [
		size, panel, hint_r, egm_r, hide_r, back_r, hint.get_line_count()])
	if not host_rect.encloses(panel):
		out.append("panel outside window")
	if not panel.encloses(hint_r):
		out.append("hint outside panel")
	if hint_r.intersects(egm_r) or hint_r.intersects(hide_r):
		out.append("hint overlaps neighbour row")
	if hint_r.position.y < egm_r.end.y - 0.01 or hide_r.position.y < hint_r.end.y - 0.01:
		out.append("hint not between egm row and hide row")
	if not panel.encloses(back_r):
		out.append("back row outside panel")
	for child: Node in s.get_node("Panel/ContentMargin/Rows").get_children():
		if not panel.encloses((child as Control).get_global_rect()):
			out.append("row %s outside panel" % child.name)
	return out


func test_hint_text_is_localized_and_visible() -> void:
	for size: Vector2i in _SIZES:
		var s: SettingsScreen = await _make(size)
		var hint: Label = s.get_node(_ROWS + "EgmHintLabel")
		assert_str(hint.text).is_equal(Loc.localize(SettingsScreen.TEXT_EGM_HINT))
		assert_str(hint.text).is_not_empty()
		assert_bool(hint.is_visible_in_tree()).is_true()
		assert_int(hint.focus_mode).is_equal(Control.FOCUS_NONE)
		assert_bool(hint.get_global_rect().size.y > 0.0).is_true()


func test_hint_fits_panel_without_overlap_at_960_and_1920() -> void:
	for size: Vector2i in _SIZES:
		var s: SettingsScreen = await _make(size)
		var v: Array[String] = _layout_violations(s, size)
		assert_array(v).override_failure_message("layout @%s: %s" % [size, v]).is_empty()


func test_sensitivity_overlong_hint_is_detected_by_layout_check() -> void:
	var size: Vector2i = Vector2i(960, 540)
	var s: SettingsScreen = await _make(size, _MutantOverlongHint)
	assert_bool(_layout_violations(s, size).is_empty()).is_false()


func test_sensitivity_empty_hint_is_detected_by_text_check() -> void:
	var s: SettingsScreen = await _make(Vector2i(960, 540), _MutantEmptyHint)
	var hint: Label = s.get_node(_ROWS + "EgmHintLabel")
	assert_bool(hint.text == Loc.localize(SettingsScreen.TEXT_EGM_HINT)).is_false()
