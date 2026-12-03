# 迴歸測試:營火右上角「本輪剩 N 次」被擠成直排(裁決 rulings-2026-12-03 第 15 列)。
# 成因(已由本測試量測):RoundsLabel 開著 autowrap,最小寬度≈0,與 TitleLabel(EXPAND_FILL)同列時被壓到一字寬。
# 檔案存取:僅經 load() 載入真實 CampfireScreen.tscn(甲類,唯讀版控資產)。
# 🔴 揭露:headless 不驗像素;只驗結構(最小寬度足以容納整串、矩形落在畫面內)。像素確認留待午休截圖。
extends GdUnitTestSuite

const _SCENE_PATH: String = "res://src/ui/campfire/CampfireScreen.tscn"


func before_test() -> void:
	CampaignProgress.reset_for_test()
	CampfireHintState.reset()


func after_test() -> void:
	CampaignProgress.reset_for_test()
	CampfireHintState.reset()


func _make_screen() -> CampfireScreen:
	var screen: CampfireScreen = load(_SCENE_PATH).instantiate() as CampfireScreen
	screen.ledger = CampaignAffinityLedger.new()
	add_child(screen)
	auto_free(screen)
	return screen


func test_campfire_rounds_label_min_width_fits_whole_text() -> void:
	var screen: CampfireScreen = _make_screen()
	await get_tree().process_frame
	var l: Label = screen.find_child("RoundsLabel", true, false) as Label
	var font: Font = l.get_theme_font(&"font")
	var fs: int = l.get_theme_font_size(&"font_size")
	var need: float = font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	assert_bool(l.text.length() > 1).is_true()
	assert_float(l.get_minimum_size().x).is_greater_equal(need)


func test_campfire_rounds_label_rect_is_inside_window_and_single_line() -> void:
	var screen: CampfireScreen = _make_screen()
	# headless 測試視窗極小,改把畫面撐到 960x540(最小支援視窗)再量。
	screen.size = Vector2(960, 540)
	await get_tree().process_frame
	await get_tree().process_frame
	var l: Label = screen.find_child("RoundsLabel", true, false) as Label
	var font: Font = l.get_theme_font(&"font")
	var fs: int = l.get_theme_font_size(&"font_size")
	var need: float = font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var win: Rect2 = Rect2(Vector2.ZERO, Vector2(960, 540))
	var r: Rect2 = l.get_global_rect()
	assert_float(l.size.x).is_greater_equal(need)
	assert_float(r.end.x).is_less_equal(win.end.x)
	assert_float(r.position.x).is_greater_equal(win.position.x)
