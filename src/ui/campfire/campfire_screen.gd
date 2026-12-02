class_name CampfireScreen
extends Control
## 營火畫面(campfire story-007):選兩人 -> 關心/質問 -> 寫入前預覽 -> 確認 -> 結果層(產卡入帳)。
##
## 依據:design/ux/campfire-screen.md(含 2026-12-02 裁決加註)、story-007。
## 取代 story-006 的殼層 [CampfireShellScreen]([SceneRouter.go_to_campfire] 改載本場景)。
##
## 規則來源(本畫面不自寫任何判斷):
## - 寫入與次數/同組限制:[CampfireWritePort](story-002)。
## - 預覽:在【累積記錄的複本】上跑同一個 [CampfireWritePort.confirm],再以
##   [CampaignAffinityPoolRebuilder] 重建池 —— 與真實寫入同一份程式碼,不重刻 ±m 與來源值。
## - 關係三態:[method AffinityRelation.state_of](k 取自 tuning_knobs 的 neutral_band_centi)。
## - 產卡:[CampfireCardGenerator](story-003);入帳:[method CampaignDeck.add_new_card](story-004)。
## - 字級:[method HudLayout.font_size](倍率唯一出自 WorldLayout.compute_scale,不自算)。
##
## 麥子健「騎牆有效」= 與其餘四人 4 組皆為冷淡;聚合規則只有一份:
## [method AffinityRelation.straddle_valid_for](戰鬥側 AffinityPhiProvider.straddle_valid 同樣呼叫它)。
## 本畫面只負責「誰是其餘人」(其餘四人、不過濾存活)與 k(自己從 tuning 檔讀)。
##
## 受保護的覆寫點(_preview_pool_for / _straddle_will_lose / _should_show_no_change_hint /
## _register_new_card)存在的唯一理由是讓敏感度證明以子類別注入 mutant。
##
## 最小視窗 1280x720 只適用本畫面與牌組編輯畫面(管理者 2026-12-02 裁決);960x540 下擠或裁切為已知。
## 本畫面不向 CursorStateHost 註冊任何表面(只有 Button 焦點導覽,無棋盤游標);故無 unregister 義務。

enum Step { PICK_FIRST, PICK_SECOND, PICK_ACTION, CONFIRM, RESULT }

## 玩家離開營火(去哪裡由 [SceneRouter] 決定)。
signal left_campfire

const TUNING_PATH: String = "res://assets/data/tuning/tuning_knobs.txt"
const CARD_ID_FORMAT: String = "camp_r%d_c%d_c%d_%s"
const BADGE_POS: String = "◆ "
const BADGE_NONE: String = "○ "
const BADGE_NEG: String = "▼ "
const _MAI: AffinityTypes.Character = AffinityTypes.Character.CHARACTER_5

## 注入點:戰役累積記錄(進樹前由 [SceneRouter.go_to_campfire] 設定)。null = 無法寫入。
var ledger: CampaignAffinityLedger = null

var _step: Step = Step.PICK_FIRST
var _first: int = -1
var _second: int = -1
var _action: int = -1
var _port: CampfireWritePort = null
var _generator: CampfireCardGenerator = null
var _k: float = 0.0
var _ready_ok: bool = false
var _actions_done: int = 0
var _preview_before: AffinityRelation.RelationState = AffinityRelation.RelationState.NONE
var _preview_after: AffinityRelation.RelationState = AffinityRelation.RelationState.NONE
var _preview_straddle_loss: bool = false
var _preview_unchanged: bool = false
var _result_relation: AffinityRelation.RelationState = AffinityRelation.RelationState.NONE
var _result_card: Card = null
var _result_card_id: String = ""
var _result_ok: bool = false
var _lines: CampfireLines = null
var _result_line_text: String = ""
var _result_straddle_lost: bool = false
var _hint_visible: bool = false
var _theme: Theme = Theme.new()
var _char_buttons: Array[Button] = []
var _pick_panel: Control = null
var _result_panel: Control = null
var _leave_panel: Control = null
var _title: Label = null
var _rounds: Label = null
var _step_label: Label = null
var _reason: Label = null
var _care: Button = null
var _question: Button = null
var _care_hint: Label = null
var _question_hint: Label = null
var _pair_label: Label = null
var _before_label: Label = null
var _after_label: Label = null
var _hint_label: Label = null
var _straddle_warn: Label = null
var _fail_label: Label = null
var _confirm: Button = null
var _back: Button = null
var _leave: Button = null
var _result_line_label: Label = null
var _result_card_label: Label = null
var _result_strength: Label = null
var _result_relation_label: Label = null
var _result_status: Label = null
var _result_straddle: Label = null
var _continue: Button = null
var _leave_warn: Label = null
var _stay: Button = null
var _leave_confirm: Button = null


func _ready() -> void:
	_load_data()
	_build_ui()
	_apply_font_size()
	get_viewport().size_changed.connect(_apply_font_size)
	_refresh()
	_focus_default()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()


## 目前步驟(測試/診斷用,唯讀)。
func step() -> Step:
	return _step


## 本輪已確認幾次(測試/診斷用)。
func actions_done() -> int:
	return _actions_done


# ---- 資料載入 ------------------------------------------------------------------

func _load_data() -> void:
	var knobs: CampfireKnobs = CampfireKnobs.from_file()
	var template: CampfireCardTemplate = CampfireCardTemplate.from_file()
	var parsed: Variant = AffinityTuning.from_text(FileAccess.get_file_as_string(TUNING_PATH))
	if knobs == null or template == null or parsed == null:
		push_error("CampfireScreen: data files failed to load; campfire actions disabled")
		return
	_k = (parsed as AffinityTuning).neutral_band()
	# 失敗只少短句,不影響營火其餘功能(from_file 已 push_error)。
	_lines = CampfireLines.from_file()
	if ledger == null:
		push_warning("CampfireScreen: no ledger injected; campfire actions disabled")
		return
	_port = CampfireWritePort.new(ledger, knobs)
	_port.begin_round()
	_generator = CampfireCardGenerator.new(template, _k)
	_ready_ok = true


# ---- UI 建構 -------------------------------------------------------------------

func _build_ui() -> void:
	theme = _theme
	_theme.default_font = HudLayoutScaler.HUD_FONT
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg: ColorRect = ColorRect.new()
	bg.name = "Background"
	bg.color = Color(0.08, 0.06, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var margin: MarginContainer = MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var root: VBoxContainer = VBoxContainer.new()
	root.name = "Root"
	margin.add_child(root)
	var top: HBoxContainer = HBoxContainer.new()
	root.add_child(top)
	_title = _label("TitleLabel", top)
	_title.text = Loc.localize(&"campfire.title")
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rounds = _label("RoundsLabel", top)
	_step_label = _label("StepLabel", root)

	_pick_panel = HBoxContainer.new()
	_pick_panel.name = "PickPanel"
	_pick_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_pick_panel)
	var left_col: VBoxContainer = VBoxContainer.new()
	left_col.name = "CharacterColumn"
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pick_panel.add_child(left_col)
	for character: AffinityTypes.Character in AffinityTypes.Character.values():
		var b: Button = _button("CharButton%d" % int(character), left_col)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_on_char_pressed.bind(int(character)))
		_char_buttons.append(b)
	var mid_col: VBoxContainer = VBoxContainer.new()
	mid_col.name = "ActionColumn"
	mid_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pick_panel.add_child(mid_col)
	_care = _button("CareButton", mid_col)
	_care.text = Loc.localize(&"campfire.action.care")
	_care.pressed.connect(_on_action_pressed.bind(CampfireWritePort.Action.CARE))
	_care_hint = _label("CareHintLabel", mid_col)
	_care_hint.text = Loc.localize(&"campfire.action.care_hint")
	_question = _button("QuestionButton", mid_col)
	_question.text = Loc.localize(&"campfire.action.question")
	_question.pressed.connect(_on_action_pressed.bind(CampfireWritePort.Action.QUESTION))
	_question_hint = _label("QuestionHintLabel", mid_col)
	_question_hint.text = Loc.localize(&"campfire.action.question_hint")
	_reason = _label("ReasonLabel", mid_col)
	var right_col: VBoxContainer = VBoxContainer.new()
	right_col.name = "PreviewColumn"
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pick_panel.add_child(right_col)
	_pair_label = _label("PairLabel", right_col)
	_before_label = _label("BeforeLabel", right_col)
	_after_label = _label("AfterLabel", right_col)
	_hint_label = _label("UnchangedHintLabel", right_col)
	_straddle_warn = _label("StraddleWarnLabel", right_col)
	_fail_label = _label("FailLabel", right_col)

	_result_panel = VBoxContainer.new()
	_result_panel.name = "ResultPanel"
	_result_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_result_panel)
	_result_line_label = _label("ResultLineLabel", _result_panel)
	_result_card_label = _label("ResultCardLabel", _result_panel)
	_result_strength = _label("ResultStrengthLabel", _result_panel)
	_result_status = _label("ResultStatusLabel", _result_panel)
	_result_relation_label = _label("ResultRelationLabel", _result_panel)
	_result_straddle = _label("ResultStraddleLabel", _result_panel)
	_continue = _button("ContinueButton", _result_panel)
	_continue.pressed.connect(_on_continue_pressed)

	var bottom: HBoxContainer = HBoxContainer.new()
	bottom.name = "BottomRow"
	root.add_child(bottom)
	_back = _button("BackButton", bottom)
	_back.text = Loc.localize(&"campfire.btn.back")
	_back.pressed.connect(_on_back_pressed)
	_confirm = _button("ConfirmButton", bottom)
	_confirm.pressed.connect(_on_confirm_pressed)
	_leave = _button("LeaveButton", bottom)
	_leave.text = Loc.localize(&"campfire.btn.leave")
	_leave.pressed.connect(_open_leave_panel)

	_leave_panel = VBoxContainer.new()
	_leave_panel.name = "LeavePanel"
	_leave_panel.visible = false
	root.add_child(_leave_panel)
	var leave_title: Label = _label("LeaveTitleLabel", _leave_panel)
	leave_title.text = Loc.localize(&"campfire.leave_confirm.title")
	_leave_warn = _label("LeaveWarnLabel", _leave_panel)
	_leave_warn.text = Loc.localize(&"campfire.warn.leave_without_action")
	_stay = _button("StayButton", _leave_panel)
	_stay.text = Loc.localize(&"campfire.leave_confirm.stay")
	_stay.pressed.connect(_close_leave_panel)
	_leave_confirm = _button("LeaveConfirmButton", _leave_panel)
	_leave_confirm.text = Loc.localize(&"campfire.leave_confirm.leave")
	_leave_confirm.pressed.connect(_on_leave_confirmed)


func _label(node_name: String, parent: Node) -> Label:
	var l: Label = Label.new()
	l.name = node_name
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func _button(node_name: String, parent: Node) -> Button:
	var b: Button = Button.new()
	b.name = node_name
	parent.add_child(b)
	return b


func _apply_font_size() -> void:
	if not is_inside_tree():
		return
	var window_size: Vector2i = Vector2i(get_viewport().get_visible_rect().size)
	_theme.default_font_size = HudLayout.font_size(window_size)


# ---- 狀態顯示 ------------------------------------------------------------------

func _refresh() -> void:
	_pick_panel.visible = _step != Step.RESULT and not _leave_panel.visible
	_result_panel.visible = _step == Step.RESULT
	_rounds.text = Loc.localize(&"campfire.rounds_left_format") % _actions_left()
	_step_label.text = Loc.localize(_step_key())
	_refresh_characters()
	_refresh_actions()
	_refresh_preview()
	_refresh_result()
	var in_pick: bool = _step != Step.RESULT
	_back.visible = in_pick and not _leave_panel.visible
	_confirm.visible = in_pick and not _leave_panel.visible
	_leave.visible = in_pick and not _leave_panel.visible
	_back.disabled = _step == Step.PICK_FIRST
	var can_confirm: bool = _step == Step.CONFIRM
	_confirm.disabled = not can_confirm
	_confirm.text = Loc.localize(&"campfire.btn.confirm" if can_confirm else &"campfire.btn.confirm_disabled")


func _step_key() -> StringName:
	match _step:
		Step.PICK_FIRST:
			return &"campfire.step.pick_first"
		Step.PICK_SECOND:
			return &"campfire.step.pick_second"
		Step.PICK_ACTION:
			return &"campfire.step.pick_action"
		Step.CONFIRM:
			return &"campfire.step.confirm"
	return &"campfire.step.result"


func _actions_left() -> int:
	return _port.actions_left() if _port != null else 0


func _refresh_characters() -> void:
	var pool: AffinityDataPool = _current_pool()
	for i: int in _char_buttons.size():
		var b: Button = _char_buttons[i]
		var text: String = Loc.character_name(i + 1)
		if _step != Step.PICK_FIRST and i == _first:
			text += "　" + Loc.localize(&"campfire.pair_picked")
		elif _step == Step.PICK_SECOND and _first >= 0:
			var pair: AffinityTypes.Pair = AffinityTypes.pair_of(
				_first as AffinityTypes.Character, i as AffinityTypes.Character
			)
			text += "　" + _relation_text(AffinityRelation.state_of(pool, pair, _k))
			if _pair_used(pair):
				text += "　" + Loc.localize(&"campfire.disabled.pair_used")
		if i == int(_MAI):
			var valid: bool = _straddle_valid(pool)
			text += "　" + Loc.localize(&"battle.relation.straddle.line_format") % Loc.localize(
				&"battle.relation.straddle.on" if valid else &"battle.relation.straddle.off"
			)
		b.text = text
		b.disabled = not _is_char_selectable(i)


func _refresh_actions() -> void:
	var ready_for_action: bool = _step == Step.PICK_ACTION or _step == Step.CONFIRM
	_care.disabled = not ready_for_action
	_question.disabled = not ready_for_action
	_care_hint.visible = true
	_question_hint.visible = true
	_reason.text = ""
	if _actions_left() <= 0 and _step != Step.RESULT:
		_reason.text = Loc.localize(&"campfire.action.disabled.no_rounds_left")
	elif not ready_for_action:
		_reason.text = Loc.localize(&"campfire.action.disabled.need_pair")


func _refresh_preview() -> void:
	var show: bool = _step == Step.CONFIRM
	for l: Label in [_pair_label, _before_label, _after_label]:
		l.visible = show
	_hint_label.visible = show and _hint_visible
	_straddle_warn.visible = show and _preview_straddle_loss
	if not show:
		_fail_label.text = _fail_label.text if _fail_label.visible else ""
		return
	_pair_label.text = "%s × %s" % [Loc.character_name(_first + 1), Loc.character_name(_second + 1)]
	_before_label.text = Loc.localize(&"campfire.preview.before_format") % _relation_text(_preview_before)
	if _preview_unchanged:
		_after_label.text = Loc.localize(&"campfire.preview.unchanged")
	else:
		_after_label.text = Loc.localize(&"campfire.preview.after_format") % _relation_text(_preview_after)
	_hint_label.text = Loc.localize(&"campfire.hint.first_no_change")
	_straddle_warn.text = Loc.localize(&"battle.relation.straddle.will_lose_format") % Loc.character_name(int(_MAI) + 1)


func _refresh_result() -> void:
	if _step != Step.RESULT:
		return
	_result_line_label.text = _result_line_text
	_result_line_label.visible = not _result_line_text.is_empty()
	var deck: CampaignDeck = CampaignProgress.deck()
	if _result_ok and _result_card != null:
		_result_card_label.text = Loc.localize(&"campfire.result.card_made") + "　" + _card_name()
		_result_strength.text = Loc.localize(&"campfire.result.card_strength_format") % _result_card.effect_value
		_result_strength.visible = true
		var in_deck: bool = deck.confirmed_deck_ids().has(_result_card_id)
		_result_status.text = Loc.localize(
			&"campfire.result.card_in_deck_new" if in_deck else &"campfire.result.card_in_collection"
		)
	else:
		_result_card_label.text = ""
		_result_strength.text = ""
		_result_strength.visible = false
		_result_status.text = Loc.localize(&"campfire.result.card_failed")
	_result_relation_label.text = Loc.localize(&"campfire.result.relation_after_format") % _relation_text(_result_relation)
	_result_straddle.visible = _result_straddle_lost
	_result_straddle.text = Loc.localize(&"battle.relation.straddle.line_format") % Loc.localize(&"battle.relation.straddle.off")
	_continue.text = Loc.localize(&"campfire.btn.continue" if _actions_left() > 0 else &"campfire.btn.to_deck_edit")


## 取本次結果的短句(依「本次遊玩這組這動作已做幾次」輪替,無隨機),並記一次。
## 缺資料/缺鍵回空字串並 push_error,不顯示空前綴。
func _pick_result_line() -> String:
	var pair_tok: String = CampfireLines.pair_token(_first + 1, _second + 1)
	var action_tok: String = CampfireLines.action_token(_action == CampfireWritePort.Action.CARE)
	var n: int = CampfireLines.line_number_for_count(CampfireHintState.line_count(pair_tok, action_tok))
	CampfireHintState.mark_line_done(pair_tok, action_tok)
	if _lines == null:
		return ""
	var entry: Dictionary = _lines.lookup(pair_tok, action_tok, n)
	if entry.is_empty():
		push_error("CampfireScreen: no line for %s/%s/%d" % [pair_tok, action_tok, n])
		return ""
	var key: StringName = entry["key"]
	if Loc.is_missing(key, String(TranslationServer.translate(key))):
		push_error("CampfireScreen: line key missing in strings: %s" % String(key))
		return ""
	return Loc.localize(&"campfire.result.line_format") % [Loc.character_name(int(entry["speaker"])), Loc.localize(key)]


func _card_name() -> String:
	var lo: int = mini(_first, _second) + 1
	var hi: int = maxi(_first, _second) + 1
	var key: StringName = &"campfire.card.coop.name_format" if _action == CampfireWritePort.Action.CARE else &"campfire.card.rival.name_format"
	return Loc.localize(key) % [Loc.character_name(lo), Loc.character_name(hi)]


func _relation_text(state: AffinityRelation.RelationState) -> String:
	match state:
		AffinityRelation.RelationState.POS:
			return BADGE_POS + Loc.localize(&"battle.relation.state.pos")
		AffinityRelation.RelationState.NEG:
			return BADGE_NEG + Loc.localize(&"battle.relation.state.neg")
	return BADGE_NONE + Loc.localize(&"battle.relation.state.none")


func _focus_default() -> void:
	match _step:
		Step.PICK_FIRST:
			for b: Button in _char_buttons:
				if not b.disabled:
					b.grab_focus()
					return
			_leave.grab_focus()
		Step.PICK_SECOND:
			for b: Button in _char_buttons:
				if not b.disabled:
					b.grab_focus()
					return
			_back.grab_focus()
		Step.PICK_ACTION:
			_care.grab_focus()
		Step.CONFIRM:
			_confirm.grab_focus()
		Step.RESULT:
			_continue.grab_focus()


# ---- 判定(全部委託既有規則)----------------------------------------------------

func _pair_used(pair: AffinityTypes.Pair) -> bool:
	if _port == null:
		return false
	return _port.pair_chosen_pair(pair)


func _is_char_selectable(i: int) -> bool:
	if not _ready_ok or _actions_left() <= 0 or _leave_panel.visible:
		return false
	match _step:
		Step.PICK_FIRST:
			return true
		Step.PICK_SECOND:
			if i == _first:
				return false
			var pair: AffinityTypes.Pair = AffinityTypes.pair_of(
				_first as AffinityTypes.Character, i as AffinityTypes.Character
			)
			return not _pair_used(pair)
	return false


func _current_pool() -> AffinityDataPool:
	return CampaignAffinityPoolRebuilder.rebuild(ledger)


## 預覽池:在累積記錄的複本上跑真正的 [method CampfireWritePort.confirm],再重建。
func _preview_pool_for(a: int, b: int, action: int) -> AffinityDataPool:
	var scratch: CampaignAffinityLedger = CampaignAffinityLedger.new()
	if ledger != null:
		for e: CampaignAffinityLedger.Entry in ledger.records():
			scratch.append(e.pair, e.m, e.source)
	var knobs: CampfireKnobs = CampfireKnobs.from_file()
	var port: CampfireWritePort = CampfireWritePort.new(scratch, knobs)
	var rejection: CampfireWritePort.Rejection = port.confirm(
		a as AffinityTypes.Character, b as AffinityTypes.Character, action as CampfireWritePort.Action
	)
	if rejection != CampfireWritePort.Rejection.NONE:
		push_error("CampfireScreen: preview write rejected: %s" % CampfireWritePort.rejection_text(rejection))
	return port.rebuild_pool()


func _straddle_valid(pool: AffinityDataPool) -> bool:
	var others: Array[AffinityTypes.Character] = []
	for other: AffinityTypes.Character in AffinityTypes.Character.values():
		if other != _MAI:
			others.append(other)
	return AffinityRelation.straddle_valid_for(pool, _MAI, others, _k)


## 這次寫入是否讓麥子健失去騎牆(只預告「失去」,恢復不預告)。
func _straddle_will_lose(before_pool: AffinityDataPool, after_pool: AffinityDataPool) -> bool:
	return _straddle_valid(before_pool) and not _straddle_valid(after_pool)


## 「關係不變」說明句是否該顯示(本次遊玩第一次)。
func _should_show_no_change_hint() -> bool:
	return not CampfireHintState.no_change_hint_shown()


## 新卡入帳。回 false = 入帳失敗。
func _register_new_card(card_id: String, card: Card) -> bool:
	return CampaignProgress.deck().add_new_card(card_id, card)


# ---- 事件 ----------------------------------------------------------------------

func _on_char_pressed(i: int) -> void:
	if not _is_char_selectable(i):
		return
	if _step == Step.PICK_FIRST:
		_first = i
		_step = Step.PICK_SECOND
	elif _step == Step.PICK_SECOND:
		_second = i
		_step = Step.PICK_ACTION
	_fail_label.text = ""
	_refresh()
	_focus_default()


func _on_action_pressed(action: int) -> void:
	if _step != Step.PICK_ACTION and _step != Step.CONFIRM:
		return
	_action = action
	_enter_confirm()
	_refresh()
	_focus_default()


func _enter_confirm() -> void:
	_step = Step.CONFIRM
	var before_pool: AffinityDataPool = _current_pool()
	var after_pool: AffinityDataPool = _preview_pool_for(_first, _second, _action)
	var pair: AffinityTypes.Pair = AffinityTypes.pair_of(_first as AffinityTypes.Character, _second as AffinityTypes.Character)
	_preview_before = AffinityRelation.state_of(before_pool, pair, _k)
	_preview_after = AffinityRelation.state_of(after_pool, pair, _k)
	_preview_unchanged = _preview_before == _preview_after
	_preview_straddle_loss = _straddle_will_lose(before_pool, after_pool)
	_hint_visible = false
	if _preview_unchanged and _should_show_no_change_hint():
		_hint_visible = true
		CampfireHintState.mark_no_change_hint_shown()


func _on_confirm_pressed() -> void:
	if _step != Step.CONFIRM or not _ready_ok:
		return
	var before_pool: AffinityDataPool = _current_pool()
	var rejection: CampfireWritePort.Rejection = _port.confirm(
		_first as AffinityTypes.Character, _second as AffinityTypes.Character, _action as CampfireWritePort.Action
	)
	if rejection != CampfireWritePort.Rejection.NONE:
		_fail_label.text = Loc.localize(&"campfire.write_failed")
		_fail_label.visible = true
		return
	_actions_done += 1
	var pool: AffinityDataPool = _port.rebuild_pool()
	var pair: AffinityTypes.Pair = AffinityTypes.pair_of(_first as AffinityTypes.Character, _second as AffinityTypes.Character)
	_result_relation = AffinityRelation.state_of(pool, pair, _k)
	_result_straddle_lost = _straddle_will_lose(before_pool, pool)
	_result_line_text = _pick_result_line()
	_result_ok = false
	_result_card = _generator.generate(
		_card_id(), _first as AffinityTypes.Character, _second as AffinityTypes.Character,
		_action as CampfireWritePort.Action, pool
	)
	_result_card_id = _card_id()
	if _result_card == null:
		push_error("CampfireScreen: card generation failed for %s" % _result_card_id)
	elif not _register_new_card(_result_card_id, _result_card):
		push_error("CampfireScreen: add_new_card returned false for '%s' (id already owned); card NOT added" % _result_card_id)
	else:
		_result_ok = true
	_step = Step.RESULT
	_refresh()
	_focus_default()


func _card_id() -> String:
	var lo: int = mini(_first, _second) + 1
	var hi: int = maxi(_first, _second) + 1
	var kind: String = "care" if _action == CampfireWritePort.Action.CARE else "question"
	return CARD_ID_FORMAT % [CampaignProgress.current_mission(), lo, hi, kind]


func _on_continue_pressed() -> void:
	if _step != Step.RESULT:
		return
	if _actions_left() <= 0:
		left_campfire.emit()
		return
	_first = -1
	_second = -1
	_action = -1
	_step = Step.PICK_FIRST
	_refresh()
	_focus_default()


func _on_back_pressed() -> void:
	if _leave_panel.visible:
		_close_leave_panel()
		return
	match _step:
		Step.PICK_FIRST:
			_open_leave_panel()
			return
		Step.PICK_SECOND:
			_first = -1
			_step = Step.PICK_FIRST
		Step.PICK_ACTION:
			_second = -1
			_step = Step.PICK_SECOND
		Step.CONFIRM:
			_action = -1
			_step = Step.PICK_ACTION
		_:
			return
	_fail_label.text = ""
	_refresh()
	_focus_default()


func _open_leave_panel() -> void:
	if _step == Step.RESULT:
		return
	_leave_panel.visible = true
	_leave_warn.visible = _actions_done == 0
	_refresh()
	_stay.grab_focus()


func _close_leave_panel() -> void:
	_leave_panel.visible = false
	_refresh()
	_focus_default()


func _on_leave_confirmed() -> void:
	left_campfire.emit()
