class_name DeckEditScreen
extends Control
## 牌組編輯畫面(campfire story-008;UX 規格 design/ux/deck-edit-screen.md)。
##
## 兩欄列表:左 = 牌組、右 = 收藏區。移入/移出一律呼叫 [CampaignDeck](story-004),
## 畫面【不事先擋】任何一次移動(越界狀態可抵達),只有「確認牌組」會擋 ——
## 擋不擋由 [method CampaignDeck.confirm] 說了算;畫面讀 [method CampaignDeck.deck_min] /
## [method CampaignDeck.deck_max] 只用來【顯示】張數標示與停用鈕面,不自帶任何數字。
## 沒有回營火的訊號、按鈕或取消路徑(管理者 2026-11-20 第 8 題);確認成功即發出 [signal confirmed],不再追問。
##
## 輸入:滑鼠(點列 = 移動、滾輪/換頁鈕換頁)、鍵盤與手把(ui_up/down/left/right 移焦點、ui_accept 移動、
## ui_page_up/down 與肩鍵 LB/RB 換頁;焦點越過頁尾自動換頁)。焦點用 Godot 原生 Control 焦點,
## 不向 CursorStateHost 註冊任何表面(戰鬥棋盤才是它的使用者),故無註冊/註銷義務。
##
## 資料注入:進樹前設 [member deck] 與 [member names_path_override];預設用 [method CampaignProgress.deck]。

## 玩家確認牌組(唯一出口)。
signal confirmed

const ROWS_PER_PAGE: int = 7
const NAMES_PATH: String = "res://assets/data/cards/vs02_card_text.txt"

const TEXT_TITLE: StringName = &"deck.title"
const TEXT_COL_DECK: StringName = &"deck.col.deck"
const TEXT_COL_COLLECTION: StringName = &"deck.col.collection"
const TEXT_COUNT: StringName = &"deck.count_format"
const TEXT_COUNT_INVALID: StringName = &"deck.count_invalid_format"
const TEXT_PAGE: StringName = &"deck.page_format"
const TEXT_PAGE_PREV: StringName = &"deck.page.prev"
const TEXT_PAGE_NEXT: StringName = &"deck.page.next"
const TEXT_CONFIRM: StringName = &"deck.btn.confirm"
const TEXT_CONFIRM_DISABLED: StringName = &"deck.btn.confirm_disabled"
const TEXT_TOO_FEW: StringName = &"deck.reason.too_few_format"
const TEXT_TOO_MANY: StringName = &"deck.reason.too_many_format"
const TEXT_CANCEL_BLOCKED: StringName = &"deck.reason.cancel_blocked"
const TEXT_MOVED_IN: StringName = &"deck.status.moved_in_format"
const TEXT_MOVED_OUT: StringName = &"deck.status.moved_out_format"
const TEXT_BADGE_NEW: StringName = &"deck.badge.new"
const TEXT_EMPTY_DECK: StringName = &"deck.empty.deck"
const TEXT_EMPTY_COLLECTION: StringName = &"deck.empty.collection"

const CARDS_PATH: String = "res://assets/data/cards/vs02_cards.txt"
const SEQUENCE_PATH: String = "res://assets/data/levels/campaign_sequence.txt"
const TUNING_PATH: String = "res://assets/data/tuning/tuning_knobs.txt"
const TEXT_BADGE_MAYBE_DEAD: StringName = &"deck.badge.maybe_dead"
const TEXT_DETAIL_MAYBE_DEAD: StringName = &"deck.detail.maybe_dead"
const TEXT_RELATION_NOTE: StringName = &"deck.detail.relation_note"
const CAMP_ID_PREFIX: String = "camp_r"

const COL_DECK: int = 0
const COL_COLLECTION: int = 1

## 要編輯的牌組;null = 進樹時取 [method CampaignProgress.deck]。
var deck: CampaignDeck = null
## 牌名表路徑覆寫(測試注入);空 = [constant NAMES_PATH]。
var names_path_override: String = ""

## 營火結算的累積記錄(算「兩人目前關係」用);null = 不顯示關係/代價行。
var ledger: CampaignAffinityLedger = null
## 卡表路徑覆寫(測試注入);空 = [constant CARDS_PATH]。
var cards_path_override: String = ""
## 下一場名冊路徑覆寫(測試注入合成名冊);空 = 走 [CampaignSequence] 取當前場次那列的名冊。
var roster_path_override: String = ""

var _names: Dictionary[String, String] = {}
var _effect_lines: Dictionary[String, String] = {}
var _file_cards: Dictionary[String, Card] = {}
var _next_roster_known: bool = false
var _next_roster_ids: Array[int] = []
var _neutral_band: float = 0.0
var _detail_label: Label = null
var _col: int = COL_DECK
var _cursors: Array[int] = [0, 0]

@onready var _title_label: Label = %TitleLabel
@onready var _count_label: Label = %CountLabel
@onready var _reason_label: Label = %ReasonLabel
@onready var _status_label: Label = %StatusLabel
@onready var _confirm_button: Button = %ConfirmButton
@onready var _deck_header: Label = %DeckHeader
@onready var _collection_header: Label = %CollectionHeader
@onready var _deck_rows: VBoxContainer = %DeckRows
@onready var _collection_rows: VBoxContainer = %CollectionRows
@onready var _deck_page_label: Label = %DeckPageLabel
@onready var _collection_page_label: Label = %CollectionPageLabel
@onready var _deck_prev: Button = %DeckPrev
@onready var _collection_prev: Button = %CollectionPrev
@onready var _deck_next: Button = %DeckNext
@onready var _collection_next: Button = %CollectionNext
@onready var _deck_column: VBoxContainer = %DeckColumn
@onready var _collection_column: VBoxContainer = %CollectionColumn

## 以欄位序號(COL_DECK / COL_COLLECTION)索引的節點陣列,_ready 時組出。
var _headers: Array[Label] = []
var _rows: Array[VBoxContainer] = []
var _page_labels: Array[Label] = []
var _prev_buttons: Array[Button] = []
var _next_buttons: Array[Button] = []
var _columns: Array[VBoxContainer] = []


func _ready() -> void:
	_headers = [_deck_header, _collection_header]
	_rows = [_deck_rows, _collection_rows]
	_page_labels = [_deck_page_label, _collection_page_label]
	_prev_buttons = [_deck_prev, _collection_prev]
	_next_buttons = [_deck_next, _collection_next]
	_columns = [_deck_column, _collection_column]
	if deck == null:
		deck = CampaignProgress.deck()
	var path: String = names_path_override if not names_path_override.is_empty() else NAMES_PATH
	var names_text: String = FileAccess.get_file_as_string(path)
	_names = CardText.card_names_from_text(names_text)
	_effect_lines = CardText.flavor_texts_from_text(names_text)
	_load_file_cards()
	_load_next_roster()
	var tuning: Variant = AffinityTuning.from_text(FileAccess.get_file_as_string(TUNING_PATH))
	if tuning != null:
		_neutral_band = (tuning as AffinityTuning).neutral_band()
	_detail_label = Label.new()
	_detail_label.name = "DetailLabel"
	_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.get_parent().add_child(_detail_label)
	_title_label.text = Loc.localize(TEXT_TITLE)
	_headers[COL_DECK].text = Loc.localize(TEXT_COL_DECK)
	_headers[COL_COLLECTION].text = Loc.localize(TEXT_COL_COLLECTION)
	for col: int in [COL_DECK, COL_COLLECTION]:
		_prev_buttons[col].text = Loc.localize(TEXT_PAGE_PREV)
		_next_buttons[col].text = Loc.localize(TEXT_PAGE_NEXT)
		_prev_buttons[col].pressed.connect(_on_page_button.bind(col, -1))
		_next_buttons[col].pressed.connect(_on_page_button.bind(col, 1))
		_columns[col].gui_input.connect(_on_wheel_input.bind(col))
	_confirm_button.pressed.connect(_on_confirm_pressed)
	_confirm_button.gui_input.connect(_on_confirm_gui_input)
	get_viewport().size_changed.connect(_apply_font_size)
	_col = COL_DECK if not deck.working_deck_ids().is_empty() else COL_COLLECTION
	_refresh(true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		# 本畫面是強制步驟:取消鍵不離開,只給原因。
		_status_label.text = Loc.localize(TEXT_CANCEL_BLOCKED)
		get_viewport().set_input_as_handled()
	elif _is_page_key(event, -1):
		_step_page(_col, -1)
		get_viewport().set_input_as_handled()
	elif _is_page_key(event, 1):
		_step_page(_col, 1)
		get_viewport().set_input_as_handled()


## 確認鈕可不可按 —— 問 [CampaignDeck.can_confirm_working](規則只有一份,畫面不自己比較);
## 獨立成方法讓敏感度證明的 mutant 能覆寫成「永遠可按」。
func _confirm_enabled() -> bool:
	return deck.can_confirm_working()


func _ids(col: int) -> Array[String]:
	return deck.working_deck_ids() if col == COL_DECK else deck.collection_ids()


func _display_name(card_id: String) -> String:
	if card_id.begins_with(CAMP_ID_PREFIX):
		var camp: Card = deck.registered_card(card_id)
		if camp != null:
			return _camp_card_name(camp)
	var n: String = _names.get(card_id, "")
	return n if not n.is_empty() else card_id


## 營火卡沒有名稱欄位:用模板鍵 + 角色姓名組(與營火結果畫面同一組鍵;低編號在前)。
func _camp_card_name(card: Card) -> String:
	var lo: int = mini(card.named_unit_id, card.partner_unit_id)
	var hi: int = maxi(card.named_unit_id, card.partner_unit_id)
	var key: StringName = &"campfire.card.rival.name_format" if card.delta_atk > 0 else &"campfire.card.coop.name_format"
	return Loc.localize(key) % [Loc.character_name(lo), Loc.character_name(hi)]


func _card_of(card_id: String) -> Card:
	var reg: Card = deck.registered_card(card_id)
	return reg if reg != null else _file_cards.get(card_id, null)


func _load_file_cards() -> void:
	var path: String = cards_path_override if not cards_path_override.is_empty() else CARDS_PATH
	var parsed: Variant = Card.cards_from_text(FileAccess.get_file_as_string(path))
	if parsed == null:
		return
	for c: Card in (parsed as Array[Card]):
		_file_cards[c.id] = c


func _load_next_roster() -> void:
	var path: String = roster_path_override
	if path.is_empty():
		var seq: Variant = CampaignSequence.sequence_from_text(FileAccess.get_file_as_string(SEQUENCE_PATH))
		if seq == null:
			return
		for entry: CampaignSequence in (seq as Array[CampaignSequence]):
			if entry.mission_index == CampaignProgress.current_mission():
				path = entry.roster_path
	if path.is_empty():
		return
	var roster: Array[Unit] = Unit.roster_from_text(FileAccess.get_file_as_string(path))
	if roster.is_empty():
		return
	_next_roster_known = true
	for u: Unit in roster:
		if u.faction == Unit.Faction.PLAYER:
			_next_roster_ids.append(u.id)


## 「本場可能成為廢牌」:點名者或夥伴不在下一場名冊(名冊走真實戰役序列取得;只是資訊,不擋移動與確認)。
func _maybe_dead(card: Card) -> bool:
	if card == null or not _next_roster_known:
		return false
	for uid: int in [card.named_unit_id, card.partner_unit_id]:
		if uid >= 1 and not _next_roster_ids.has(uid):
			return true
	return false


## 牌面效果行 —— 只走 [method CardText.render](戰鬥 _card_face_text 同一入口),不自己組字。
## 獨立成方法讓敏感度證明的 mutant 能覆寫成「自己組字」。
func _face_text(card: Card) -> String:
	return CardText.render(card, _effect_lines.get(card.id, ""))


func _is_two_person(card: Card) -> bool:
	return (
		(card.cost_type == Card.CostType.PAIR or card.cost_type == Card.CostType.AFFINITY)
		and card.named_unit_id >= 1 and card.partner_unit_id >= 1
	)


func _detail_text(card: Card) -> String:
	var lines: PackedStringArray = []
	if _is_two_person(card):
		lines.append(Loc.localize(&"battle.card_hand.pair_names_format") % [
			Loc.character_name(card.named_unit_id), Loc.character_name(card.partner_unit_id)])
	var title: String = _names.get(card.id, "")
	if card.id.begins_with(CAMP_ID_PREFIX):
		title = _camp_card_name(card)
	if not title.is_empty():
		lines.append(title)
	var face: String = _face_text(card)
	if not face.is_empty():
		lines.append(face)
	if card.category == Card.Category.TEMPORARY_STAT_MODIFIER:
		lines.append(HandBar._format_temporary_effect_summary(card.delta_atk, card.delta_def, card.duration_rounds))
	if card.cost_type == Card.CostType.PAIR and _is_two_person(card):
		lines.append_array(_pair_cost_lines(card))
	if _maybe_dead(card):
		lines.append(Loc.localize(TEXT_DETAIL_MAYBE_DEAD))
	return "\n".join(lines)


func _pair_cost_lines(card: Card) -> PackedStringArray:
	var out: PackedStringArray = []
	if ledger == null:
		return out
	var pair: Variant = CardCostPlan.pair_of_units(card.named_unit_id, card.partner_unit_id)
	if pair == null:
		return out
	var state: AffinityRelation.RelationState = AffinityRelation.state_of(
		CampaignAffinityPoolRebuilder.rebuild(ledger), int(pair) as AffinityTypes.Pair, _neutral_band)
	var word_key: StringName = RelationBadge.text_key_for_state(int(state))
	out.append(Loc.localize(&"battle.card_confirm.relation_current_format") % Loc.localize(word_key))
	if state == AffinityRelation.RelationState.NONE:
		var amount: int = CardCostTuning.defaults().hp_cost_none()
		if card.category == Card.Category.HEAL:
			out.append(Loc.localize(&"battle.card_confirm.cost_hp_format") % [Loc.character_name(card.named_unit_id), amount])
		else:
			out.append(Loc.localize(&"battle.card_confirm.cost_both_format") % amount)
	else:
		out.append(Loc.localize(&"battle.card_confirm.cost_fray_format") % card.cost_amount)
	out.append(Loc.localize(TEXT_RELATION_NOTE))
	return out


func _update_detail() -> void:
	if _detail_label == null:
		return
	var ids: Array[String] = _ids(_col)
	var card: Card = null
	if not ids.is_empty():
		card = _card_of(ids[clampi(_cursors[_col], 0, ids.size() - 1)])
	_detail_label.text = _detail_text(card) if card != null else ""


## 測試/診斷用:目前詳情條文字(唯讀)。
func diagnostic_detail_text() -> String:
	return _detail_label.text if _detail_label != null else ""


func _on_row_focused(col: int, index: int) -> void:
	_cursors[col] = index
	_col = col
	_update_detail()


func _is_page_key(event: InputEvent, dir: int) -> bool:
	var action: StringName = &"ui_page_up" if dir < 0 else &"ui_page_down"
	if event.is_action_pressed(action):
		return true
	var joy: InputEventJoypadButton = event as InputEventJoypadButton
	if joy == null or not joy.pressed:
		return false
	var button: JoyButton = JOY_BUTTON_LEFT_SHOULDER if dir < 0 else JOY_BUTTON_RIGHT_SHOULDER
	return joy.button_index == button


## 重畫兩欄、標示與確認鈕。[param regrab] 為 true 時把焦點放回目前游標的列。
func _refresh(regrab: bool) -> void:
	for col: int in [COL_DECK, COL_COLLECTION]:
		_cursors[col] = clampi(_cursors[col], 0, maxi(_ids(col).size() - 1, 0))
		_rebuild_column(col)
	_update_header_state()
	_update_detail()
	_apply_font_size()
	if regrab:
		_focus_current()


func _rebuild_column(col: int) -> void:
	var container: VBoxContainer = _rows[col]
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()
	var ids: Array[String] = _ids(col)
	if ids.is_empty():
		var empty: Label = Label.new()
		empty.text = Loc.localize(TEXT_EMPTY_DECK if col == COL_DECK else TEXT_EMPTY_COLLECTION)
		container.add_child(empty)
		_page_labels[col].text = ""
		_prev_buttons[col].disabled = true
		_next_buttons[col].disabled = true
		return
	var page: int = _cursors[col] / ROWS_PER_PAGE
	var first: int = page * ROWS_PER_PAGE
	var last: int = mini(first + ROWS_PER_PAGE, ids.size()) - 1
	for i: int in range(first, last + 1):
		var button: Button = Button.new()
		var label: String = _display_name(ids[i])
		if deck.is_new(ids[i]):
			label = "%s %s" % [Loc.localize(TEXT_BADGE_NEW), label]
		if _maybe_dead(_card_of(ids[i])):
			label = "%s %s" % [label, Loc.localize(TEXT_BADGE_MAYBE_DEAD)]
		button.text = label
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.set_meta(&"card_id", ids[i])
		button.set_meta(&"index", i)
		button.pressed.connect(_on_row_pressed.bind(col, i))
		button.focus_entered.connect(_on_row_focused.bind(col, i))
		button.gui_input.connect(_on_row_gui_input.bind(col, i))
		container.add_child(button)
	_page_labels[col].text = Loc.localize(TEXT_PAGE) % [first + 1, last + 1, ids.size()]
	_prev_buttons[col].disabled = page == 0
	_next_buttons[col].disabled = last >= ids.size() - 1


func _update_header_state() -> void:
	var count: int = deck.working_deck_ids().size()
	var result: CampaignDeck.ConfirmResult = deck.working_size_result()
	var enabled: bool = _confirm_enabled()
	var count_key: StringName = TEXT_COUNT if enabled else TEXT_COUNT_INVALID
	_count_label.text = Loc.localize(count_key) % [count, deck.deck_max()]
	_confirm_button.disabled = not enabled
	_confirm_button.text = Loc.localize(TEXT_CONFIRM if enabled else TEXT_CONFIRM_DISABLED)
	if enabled:
		_reason_label.text = ""
	elif result == CampaignDeck.ConfirmResult.TOO_FEW:
		_reason_label.text = Loc.localize(TEXT_TOO_FEW) % [deck.deck_min(), count]
	else:
		_reason_label.text = Loc.localize(TEXT_TOO_MANY) % [deck.deck_max(), count]


func _apply_font_size() -> void:
	if not is_inside_tree():
		return
	var window_size: Vector2i = Vector2i(get_viewport().get_visible_rect().size)
	var px: int = HudLayout.font_size(window_size)
	var controls: Array[Control] = [_detail_label, _title_label, _count_label, _reason_label, _status_label, _confirm_button]
	for col: int in [COL_DECK, COL_COLLECTION]:
		controls.append_array([_headers[col], _page_labels[col], _prev_buttons[col], _next_buttons[col]])
		for row: Node in _rows[col].get_children():
			controls.append(row as Control)
	for control: Control in controls:
		control.add_theme_font_override(&"font", HudLayoutScaler.HUD_FONT)
		control.add_theme_font_size_override(&"font_size", px)


func _focus_current() -> void:
	var container: VBoxContainer = _rows[_col]
	var ids: Array[String] = _ids(_col)
	if ids.is_empty():
		return
	var slot: int = _cursors[_col] - (_cursors[_col] / ROWS_PER_PAGE) * ROWS_PER_PAGE
	if slot < container.get_child_count():
		(container.get_child(slot) as Control).grab_focus()


## 移動一張卡到另一邊,焦點留在原位置的下一張。
func _move_card(col: int, index: int) -> void:
	var ids: Array[String] = _ids(col)
	if index < 0 or index >= ids.size():
		return
	var card_id: String = ids[index]
	var moved: bool = deck.move_to_collection(card_id) if col == COL_DECK else deck.move_to_deck(card_id)
	if not moved:
		return
	var text_key: StringName = TEXT_MOVED_OUT if col == COL_DECK else TEXT_MOVED_IN
	_status_label.text = Loc.localize(text_key) % _display_name(card_id)
	_col = col
	_cursors[col] = index
	if _ids(col).is_empty():
		_col = COL_COLLECTION if col == COL_DECK else COL_DECK
	_refresh(true)


func _step_page(col: int, dir: int) -> void:
	var ids: Array[String] = _ids(col)
	if ids.is_empty():
		return
	var page: int = _cursors[col] / ROWS_PER_PAGE
	var target: int = page + dir
	if target < 0 or target * ROWS_PER_PAGE >= ids.size():
		return
	_cursors[col] = target * ROWS_PER_PAGE
	_col = col
	_refresh(true)


func _switch_column(to_col: int) -> void:
	if _ids(to_col).is_empty():
		return
	_cursors[to_col] = mini(_cursors[_col], _ids(to_col).size() - 1)
	_col = to_col
	_refresh(true)


func _on_row_pressed(col: int, index: int) -> void:
	_move_card(col, index)


func _on_row_gui_input(event: InputEvent, col: int, index: int) -> void:
	var wheel: InputEventMouseButton = event as InputEventMouseButton
	if wheel != null and wheel.pressed:
		_handle_wheel(wheel, col)
		return
	if event.is_action_pressed(&"ui_down"):
		if index >= _ids(col).size() - 1:
			if not _confirm_button.disabled:
				_confirm_button.grab_focus()
		else:
			_cursors[col] = index + 1
			_col = col
			_refresh(true)
		accept_event()
	elif event.is_action_pressed(&"ui_up"):
		if index > 0:
			_cursors[col] = index - 1
			_col = col
			_refresh(true)
		accept_event()
	elif event.is_action_pressed(&"ui_left"):
		_cursors[col] = index
		_col = col
		_switch_column(COL_DECK)
		accept_event()
	elif event.is_action_pressed(&"ui_right"):
		_cursors[col] = index
		_col = col
		_switch_column(COL_COLLECTION)
		accept_event()


func _on_confirm_gui_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_up"):
		_focus_current()
		accept_event()


func _on_wheel_input(event: InputEvent, col: int) -> void:
	var wheel: InputEventMouseButton = event as InputEventMouseButton
	if wheel != null and wheel.pressed:
		_handle_wheel(wheel, col)


func _handle_wheel(wheel: InputEventMouseButton, col: int) -> void:
	if wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
		_step_page(col, -1)
	elif wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_step_page(col, 1)


func _on_page_button(col: int, dir: int) -> void:
	_step_page(col, dir)


func _on_confirm_pressed() -> void:
	var result: CampaignDeck.ConfirmResult = deck.confirm()
	if result == CampaignDeck.ConfirmResult.OK:
		confirmed.emit()
		return
	# 理論上鈕已停用而按不到;防守:按到了就以 004 的回報為準顯示原因,不離開。
	_reason_label.text = deck.rejection_reason(result)
