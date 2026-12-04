## 出牌確認面板「默契耗損」說明句(裁決 47;UX 規格 docs/reviews/two-explanations-ux-2026-12-04.md 項目二,做法 A:每次顯示)。
##
## 直接建立真實 CardConfirmPanel(show_* 為正式公開入口),把根 Window 設為 960x540 / 1920x1080
## 後量測。檔案存取類別:不讀寫任何檔案。文字比對走 Loc.localize 的 key。
##
## 範圍聲明:headless 量到的是 Label 節點矩形(自動換行後高度),不證明字型渲染的視覺品質;
## 人眼確認需開窗(管理者在家簽核)。量三種面板類別(甲類含兩條既有修正的最高情境/丙類/合擊),
## 每種都套用 WEAR 代價區塊。
##
## 敏感度證明(常駐 mutant 子類別):
##   _MutantNoHint   WEAR 分支後把說明槽隱藏 → 文字偵測器必須判為「沒有說明」。
##   _MutantOverlong 說明句換成 200 字 → 版面偵測器必須判為「超出面板」。
extends GdUnitTestSuite

const _SIZES: Array[Vector2i] = [Vector2i(960, 540), Vector2i(1920, 1080)]
const _HINT: StringName = &"battle.card_confirm.fray_hint"


class _MutantNoHint extends CardConfirmPanel:
	func _apply_cost_block(block: CardConfirmPanel.CostBlock) -> void:
		super._apply_cost_block(block)
		_cost_note_label.visible = false


class _MutantOverlong extends CardConfirmPanel:
	func _apply_cost_block(block: CardConfirmPanel.CostBlock) -> void:
		super._apply_cost_block(block)
		if block != null and block.kind == CardConfirmPanel.CostBlock.Kind.WEAR:
			_cost_note_label.text = "字".repeat(200)


## 還原「攻擊/防禦兩列分開顯示」的舊版面 → 960x540、2 條修正必須被版面偵測器判為超出。
class _MutantSplitRows extends CardConfirmPanel:
	func _apply_cost_block(block: CardConfirmPanel.CostBlock) -> void:
		super._apply_cost_block(block)
		_delta_both_label.visible = false
		_delta_atk_label.visible = true
		_delta_def_label.visible = true


var _orig_size: Vector2i
## 甲類面板的「既有修正」條數(0~2)。
var _n_mods: int = 2
var _host_snap: CursorHostSnapshot = null


func before_test() -> void:
	_orig_size = get_window().size
	_host_snap = CursorHostSnapshot.capture()


func after_test() -> void:
	get_window().size = _orig_size
	_host_snap.restore()


func _wear() -> CardConfirmPanel.CostBlock:
	var b: CardConfirmPanel.CostBlock = CardConfirmPanel.CostBlock.new()
	b.kind = CardConfirmPanel.CostBlock.Kind.WEAR
	b.amount = 1
	b.show_relation = true
	b.relation = CardConfirmPanel.CostBlock.Relation.POS
	b.wear_names = ["甲", "乙"]
	b.wear_now = 2
	b.wear_cap = 6
	return b


func _hp(relation: CardConfirmPanel.CostBlock.Relation) -> CardConfirmPanel.CostBlock:
	var b: CardConfirmPanel.CostBlock = CardConfirmPanel.CostBlock.new()
	b.kind = CardConfirmPanel.CostBlock.Kind.HP
	b.amount = 2
	b.payer_names = ["甲"]
	b.hp_before = [10]
	b.hp_after = [8]
	b.show_relation = relation != CardConfirmPanel.CostBlock.Relation.POS
	b.relation = relation
	return b


func _kind_block(kind: CardConfirmPanel.CostBlock.Kind) -> CardConfirmPanel.CostBlock:
	var b: CardConfirmPanel.CostBlock = CardConfirmPanel.CostBlock.new()
	b.kind = kind
	b.unaffordable_names = ["甲"]
	return b


## category: 0=甲類(兩條既有修正)、1=丙類、2=合擊
func _open(size: Vector2i, category: int, block: CardConfirmPanel.CostBlock, script: Script = null) -> CardConfirmPanel:
	get_window().size = size
	var panel: CardConfirmPanel = CardConfirmPanel.new()
	if script != null:
		panel.set_script(script)
	auto_free(panel)
	add_child(panel)
	var all_mods: Array[Dictionary] = [
		{"source_name": "甲", "atk_delta": 1, "def_delta": -1, "remaining_turns": 2},
		{"source_name": "乙", "atk_delta": 2, "def_delta": 0, "remaining_turns": 1},
		{"source_name": "丙", "atk_delta": 1, "def_delta": 1, "remaining_turns": 1},
		{"source_name": "丁", "atk_delta": 1, "def_delta": 1, "remaining_turns": 1},
	]
	var mods: Array[Dictionary] = all_mods.slice(0, _n_mods)
	var strikes: Array[Dictionary] = [
		{"caster_name": "甲", "enemy_name": "敵", "damage": 3, "hp_before": 9, "hp_after": 6},
		{"caster_name": "乙", "enemy_name": "敵", "damage": 3, "hp_before": 6, "hp_after": 3},
	]
	match category:
		0:
			panel.show_temporary_modifier_confirmation("card_x", "牌面文字", "甲", 1, -1, 2, mods, 3, 1, block)
		1:
			panel.show_permanent_write_confirmation("card_x", "牌面文字", "甲", "乙", true, 1, 2, block)
		_:
			panel.show_strike_confirmation("card_x", "牌面文字", strikes, true, block)
	return panel


func _measure(panel: CardConfirmPanel, size: Vector2i) -> Array[String]:
	for i: int in range(5):
		await get_tree().process_frame
	var out: Array[String] = []
	var content: VBoxContainer = panel._content
	var bg: Rect2 = panel._background.get_global_rect()
	var note: Label = panel._cost_note_label
	var note_r: Rect2 = note.get_global_rect()
	var last_bottom: float = 0.0
	for c: Node in content.get_children():
		if (c as Control).visible:
			last_bottom = maxf(last_bottom, (c as Control).get_global_rect().end.y)
	var cont_r: Rect2 = content.get_global_rect()
	print("MEASURE @%s win=%s bg=%s content=%s note=%s lines=%d last_visible_bottom=%.1f" % [
		size, get_window().size, bg, cont_r, note_r, note.get_line_count(), last_bottom])
	if get_window().size != size:
		out.append("window size not applied: %s" % get_window().size)
	if not bg.encloses(note_r):
		out.append("note outside panel background")
	if last_bottom > cont_r.end.y + 0.01:
		out.append("last row %.1f below content bottom %.1f" % [last_bottom, cont_r.end.y])
	if last_bottom > bg.end.y + 0.01:
		out.append("last row below panel bottom")
	# 規格驗收 2:最後列底緣含底部邊距不得超出背景底緣。邊距取真實節點間距,不重刻公式。
	var margin_px: float = cont_r.position.y - bg.position.y
	if last_bottom + margin_px > bg.end.y + 0.01:
		out.append("last row %.1f + margin %.1f exceeds panel bottom %.1f (over by %.1f)" % [
			last_bottom, margin_px, bg.end.y, last_bottom + margin_px - bg.end.y])
	return out


func test_wear_shows_hint_every_time() -> void:
	for cat: int in range(3):
		for i: int in range(2):  # 做法 A:第二次開仍顯示
			var p: CardConfirmPanel = _open(Vector2i(960, 540), cat, _wear())
			assert_str(p.diagnostic_cost_note_text()).is_equal(Loc.localize(_HINT))
			assert_str(p.diagnostic_cost_note_text()).is_not_empty()


func test_other_cost_kinds_do_not_show_fray_hint() -> void:
	var hint: String = Loc.localize(_HINT)
	var blocks: Array[CardConfirmPanel.CostBlock] = [
		_hp(CardConfirmPanel.CostBlock.Relation.POS),
		_kind_block(CardConfirmPanel.CostBlock.Kind.UNAFFORDABLE),
		_kind_block(CardConfirmPanel.CostBlock.Kind.BLOCKED),
		_kind_block(CardConfirmPanel.CostBlock.Kind.NONE),
	]
	for b: CardConfirmPanel.CostBlock in blocks:
		var p: CardConfirmPanel = _open(Vector2i(960, 540), 0, b)
		assert_str(p.diagnostic_cost_note_text()).is_not_equal(hint)
		assert_str(p.diagnostic_cost_note_text()).is_empty()
	# HP + 關係冷淡:既有那句不變
	var p2: CardConfirmPanel = _open(Vector2i(960, 540), 0, _hp(CardConfirmPanel.CostBlock.Relation.NONE))
	assert_str(p2.diagnostic_cost_note_text()).is_equal(Loc.localize(&"battle.card_confirm.relation_none_pays_hp"))


func test_hint_fits_panel_for_all_categories_at_960_and_1920() -> void:
	# 丙類、合擊(兩解析度);甲類 x 修正 0/1/2 條 x 兩解析度共 6 組合(UX 規格 fray-hint-overflow 驗收 2)。
	for size: Vector2i in _SIZES:
		for cat: int in range(3):
			var counts: Array = [0, 1, 2] if cat == 0 else [1]
			for n: int in counts:
				_n_mods = n
				var p: CardConfirmPanel = _open(size, cat, _wear())
				var v: Array[String] = await _measure(p, size)
				assert_array(v).override_failure_message("cat %d mods %d @%s: %s" % [cat, n, size, v]).is_empty()
				p.queue_free()


## 說明句在兩解析度都恰為 1 行(UX 規格驗收 1)。
func test_hint_is_single_line_at_both_sizes() -> void:
	for size: Vector2i in _SIZES:
		var p: CardConfirmPanel = _open(size, 0, _wear())
		for i: int in range(5):
			await get_tree().process_frame
		assert_int(p._cost_note_label.get_line_count()).override_failure_message("lines @%s" % size).is_equal(1)
		p.queue_free()


func test_sensitivity_split_rows_overflow_is_detected_by_layout_check() -> void:
	_n_mods = 2
	var size: Vector2i = Vector2i(960, 540)
	var p: CardConfirmPanel = _open(size, 0, _wear(), _MutantSplitRows)
	var v: Array[String] = await _measure(p, size)
	assert_bool(v.is_empty()).is_false()


func test_sensitivity_no_hint_is_detected() -> void:
	var p: CardConfirmPanel = _open(Vector2i(960, 540), 0, _wear(), _MutantNoHint)
	assert_bool(p.diagnostic_cost_note_text() == Loc.localize(_HINT)).is_false()


func test_sensitivity_overlong_hint_is_detected_by_layout_check() -> void:
	var size: Vector2i = Vector2i(960, 540)
	var p: CardConfirmPanel = _open(size, 0, _wear(), _MutantOverlong)
	var v: Array[String] = await _measure(p, size)
	assert_bool(v.is_empty()).is_false()


## 只回報、不斷言:甲類 2 條既有修正 + 默契耗損(最高情境)的實測數字(含有/無說明句)。
func test_report_modifier_count_numbers() -> void:
	for n: int in range(1, 5):
		_n_mods = n
		for size: Vector2i in _SIZES:
			var with_hint: CardConfirmPanel = _open(size, 0, _wear())
			var v1: Array[String] = await _measure(with_hint, size)
			print("REPORT mods=%d WITH hint @%s violations=%s" % [n, size, v1])
			with_hint.queue_free()
			var without: CardConfirmPanel = _open(size, 0, _wear(), _MutantNoHint)
			var v2: Array[String] = await _measure(without, size)
			print("REPORT mods=%d WITHOUT hint @%s violations=%s" % [n, size, v2])
			without.queue_free()
