extends Node
## 12-07 午休截圖驅動(拋棄式)。開場/結尾頁面 + 戰鬥三態。
## 一律 load() production 真實場景檔 -> instantiate() -> 設 override -> call_deferred("add_child") -> 等 2 幀
## (technical-preferences「(A) 的精確定義」第 5 點)。不改任何卡表/名冊資料:
## 戰鬥態只用真實 vs02 資料檔 + 真實 card_14/card_11 物件 + 真實 controller.click_tile 走位。
## 開窗存 PNG 到 out/;headless 印 HEADLESS: skip capture、不寫檔、自行 quit。

const _BATTLE_SCENE: String = "res://src/ui/battle/BattleScreen.tscn"
const _STORY_SCENE: String = "res://src/ui/shell/StoryPagesScreen.tscn"
const _OUT_DIR: String = "res://prototypes/capture-2026-12-07-lunch/out"
const _TERRAIN: String = "res://assets/data/levels/vs02_terrain.txt"
const _ROSTER: String = "res://assets/data/units/vs02_roster.txt"
const _AFFINITY: String = "res://assets/data/affinity/vs02_affinity_links.txt"
const _CARDS: String = "res://assets/data/cards/vs02_cards.txt"
const _CARD_TEXT: String = "res://assets/data/cards/vs02_card_text.txt"
const _RESOLUTIONS: Array[Vector2i] = [Vector2i(960, 540), Vector2i(1920, 1080)]

## [sequence_id, 0 起算頁索引(以真實 advance() 翻到), 標籤]
const _STORY_SHOTS: Array = [
	["opening", 0, "s1_opening_first"],
	["opening", 9, "s2_opening_doll_p10"],
	["opening", 12, "s3_opening_last_p13"],
	["ending", 4, "s4_ending_doll_p05"],
	["ending", 9, "s5_ending_last_p10"],
]
const _BATTLE_SHOTS: Array[String] = [
	"b1_battle_topleft_cursor_unit1",
	"b2_card14_zero_cost_confirm_panel",
	"b3_card14_no_legal_target_reason",
]

var _headless: bool = false


func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	_run.call_deferred()


func _run() -> void:
	if not _headless:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_OUT_DIR))
	for res: Vector2i in _RESOLUTIONS:
		get_tree().root.size = res
		get_tree().root.content_scale_size = Vector2i.ZERO
		for i in 3:
			await get_tree().process_frame
		for shot: Array in _STORY_SHOTS:
			await _capture_story(String(shot[0]), int(shot[1]), String(shot[2]), res)
		for scn: String in _BATTLE_SHOTS:
			await _capture_battle(scn, res)
	print("DONE (headless=", _headless, ")")
	get_tree().quit()


func _save(label: String, res: Vector2i) -> void:
	if _headless:
		print("HEADLESS: skip capture ", label, " ", res)
		return
	var img: Image = get_tree().root.get_texture().get_image()
	if img == null:
		push_error("get_image() null in windowed run: " + label)
		return
	var path: String = "%s/%s_%dx%d.png" % [_OUT_DIR, label, res.x, res.y]
	img.save_png(path)
	print("SAVED ", path, " img=", img.get_size())


# ---- 開場/結尾頁面 -----------------------------------------------------------------

func _capture_story(seq: String, page_index: int, label: String, res: Vector2i) -> void:
	var inst: StoryPagesScreen = load(_STORY_SCENE).instantiate()
	inst.sequence_id = seq
	get_tree().root.call_deferred("add_child", inst)
	await get_tree().process_frame
	await get_tree().process_frame
	for i in page_index:
		inst.advance()
	for i in 3:
		await get_tree().process_frame
	var tl: Label = inst._text_label
	var win: Rect2 = Rect2(Vector2.ZERO, Vector2(get_tree().root.size))
	var r: Rect2 = tl.get_global_rect()
	var text: String = inst.diagnostic_text()
	print("STORY label=%s seq=%s window=%s page=%d/%d speaker_visible=%s speaker='%s' lines=%d visible_lines=%d min_h=%.1f rect=%s rect_inside_window=%s text_head='%s' text_chars=%d" % [
		label, seq, get_tree().root.size, inst.diagnostic_page_index() + 1, inst.diagnostic_page_count(),
		inst.diagnostic_speaker_visible(), inst.diagnostic_speaker_text(),
		tl.get_line_count(), tl.get_visible_line_count(), tl.get_minimum_size().y, r,
		win.encloses(r), text.substr(0, 14).replace("\n", "|"), text.length()])
	print("STORY_OVERFLOW label=%s overflow=%s (lines>visible_lines or min_h>rect.h)" % [
		label, tl.get_line_count() > tl.get_visible_line_count() or tl.get_minimum_size().y > r.size.y + 0.5])
	_save(label, res)
	inst.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


# ---- 戰鬥 -------------------------------------------------------------------------

func _new_screen() -> BattleScreen:
	var inst: BattleScreen = load(_BATTLE_SCENE).instantiate()
	inst.terrain_path_override = _TERRAIN
	inst.roster_path_override = _ROSTER
	inst.affinity_path_override = _AFFINITY
	inst.cards_path_override = _CARDS
	inst.card_text_path_override = _CARD_TEXT
	get_tree().root.call_deferred("add_child", inst)
	await get_tree().process_frame
	await get_tree().process_frame
	return inst


func _capture_battle(scn: String, res: Vector2i) -> void:
	var inst: BattleScreen = await _new_screen()
	var note: String = ""
	var skip_capture: bool = false
	if inst._load_failed or inst._controller == null:
		note = "LOAD_FAILED"
		skip_capture = true
	else:
		inst.hide_objective()
		match scn:
			"b1_battle_topleft_cursor_unit1":
				_cursor_on(inst, 1)
				note = _b1_note(inst, res)
			"b2_card14_zero_cost_confirm_panel":
				_install_cards(inst, [_card_by_id("card_14"), _card_by_id("card_11")])
				_wound_to(inst, 1, 10)
				inst._handle_open_hand_pressed()
				inst._input(_pressed(&"battle_confirm"))
				var legal: Array[int] = inst._controller.legal_targets()
				note = "after_confirm_key selecting_target=%s legal_targets=%s" % [inst._card_selecting_target, legal]
				if not legal.is_empty():
					var ok2: bool = inst._controller.select_target(legal[0])
					inst._after_target_selection_advanced()
					note += " select_target(%d)=%s confirming=%s" % [legal[0], ok2, inst._card_confirming]
				else:
					skip_capture = true
				var p: CardConfirmPanel = inst._card_confirm_panel
				note += " PANEL caster='%s' cost='%s' cost_detail='%s' cost_note='%s' button='%s'" % [
					p.diagnostic_caster_text(), p.diagnostic_cost_text(), p.diagnostic_cost_detail_text(),
					p.diagnostic_cost_note_text(), p.diagnostic_button_text()]
			"b3_card14_no_legal_target_reason":
				note = _b3_setup(inst)
				if note.begins_with("UNREACHABLE"):
					skip_capture = true
	for i in 3:
		await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout
	for i in 3:
		await get_tree().process_frame
	if scn.begins_with("b3") and not skip_capture:
		var hb: HandBar = inst._hand_bar
		note += " | AFTER_TWEEN expanded=%s prog=%s z3_vis=%s z3_text='%s' z3_reason='%s'" % [
			hb._expanded, hb._expand_progress, hb.diagnostic_detail_panel_visible(),
			hb.diagnostic_detail_panel_text().replace("\n", "|"), hb.diagnostic_detail_reason_text()]
	var wvc: SubViewportContainer = inst.get_node("WorldViewportContainer")
	var wv: SubViewport = inst.get_node("WorldViewportContainer/WorldViewport")
	print("HOSTCHAIN scn=%s res=%s window=%s WVC.pos=%s WVC.size=%s stretch_shrink=%d WV.size=%s %s" % [
		scn, res, get_tree().root.size, wvc.position, wvc.size, wvc.stretch_shrink, wv.size, note])
	if skip_capture:
		print("SKIPPED scn=%s res=%s reason=%s" % [scn, res, note.substr(0, 60)])
	else:
		_save(scn, res)
	inst.queue_free()
	await get_tree().process_frame
	var host: Node = get_tree().root.get_node_or_null("CursorStateHost")
	if host != null:
		var registry: CursorSurfaceRegistry = host.get(&"_registry")
		registry.unregister(CursorTypes.SurfaceType.BOARD_TILE)


func _b1_note(inst: BattleScreen, res: Vector2i) -> String:
	var btn: Button = inst._relation_toggle_button
	var brect: Rect2 = btn.get_global_rect()
	var hit_cells: Array[Vector2i] = []
	for row in BoardCoords.BOARD_ROWS:
		for col in BoardCoords.BOARD_COLS:
			if brect.intersects(HudLayout.hp_band_window_rect(Vector2i(col, row), res)):
				hit_cells.append(Vector2i(col, row))
	var cursor_band: Rect2 = HudLayout.hp_band_window_rect(inst._cursor_cell, res)
	var occupant: Unit = inst._state.unit_at(inst._cursor_cell)
	return "cursor_cell=%s unit_at=%d relation_btn_text='%s' btn_visible=%s btn_rect=%s cursor_hp_band=%s intersect_any_band_cells=%s" % [
		inst._cursor_cell, occupant.id if occupant != null else -1,
		btn.text, btn.is_visible_in_tree(), brect, cursor_band, hit_cells]


## 真實走位把施放者(card_14 的 named_unit_id)移到離所有我方 > 射程的格子 -> 自然的 NO_LEGAL_TARGET。
## 只用 controller.click_tile(與玩家點擊同一入口);驅動只負責挑目的地。目的地挑選用簡單的
## |dx|+|dy| 排除「射程內有隊友」的格,僅決定點哪格;可不可打的判定全部來自引擎
## (card_unplayable_reason / unplayable_reason_key),驅動不重算。
func _b3_setup(inst: BattleScreen) -> String:
	var card: Card = _card_by_id("card_14")
	_install_cards(inst, [card, _card_by_id("card_11")])
	var caster_id: int = card.named_unit_id
	var caster: Unit = inst._state.unit_by_id(caster_id)
	var start: Vector2i = inst._state.position_of(caster_id)
	var sel: Dictionary = inst._controller.click_tile(start)
	var cells: Array[Vector2i] = inst._controller.move_targets().cells
	var dest: Vector2i = Vector2i(-1, -1)
	for c: Vector2i in cells:
		var far: bool = true
		for ally: Unit in inst._state.units_of(Unit.Faction.PLAYER):
			if ally.id == caster_id:
				continue
			var ap: Vector2i = inst._state.position_of(ally.id)
			if absi(ap.x - c.x) + absi(ap.y - c.y) <= card.target_range:
				far = false
		if far:
			dest = c
			break
	if dest == Vector2i(-1, -1):
		return "UNREACHABLE: no move target leaves caster %d out of range %d of every ally (select=%s targets=%d)" % [
			caster_id, card.target_range, sel, cells.size()]
	var mv: Dictionary = inst._controller.click_tile(dest)
	inst._refresh_view()
	var reason: int = inst._controller._card_play_session.card_unplayable_reason(card)
	var text: String = inst.card_unplayable_reason_text(card)
	var note: String = "caster=%d(%s) %s->%s move_result=%s reason=%d NO_LEGAL_TARGET=%d reason_text='%s'" % [
		caster_id, inst.unit_display_name(caster), start, dest, mv, reason,
		CardCostPlan.Reason.NO_LEGAL_TARGET, text]
	# 手牌展開,游標停在 card_14(第 0 張)讓 Z3 顯示原因。
	if not inst._controller.is_card_play_in_progress():
		inst._handle_open_hand_pressed()
	inst._hand_bar._set_expand_progress(1.0)
	inst._refresh_view()
	return note


func _pressed(action: StringName) -> InputEventKey:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			var d: InputEventKey = (event as InputEventKey).duplicate()
			d.pressed = true
			return d
	return null


func _vs02_cards() -> Array[Card]:
	var parsed: Variant = Card.cards_from_text(FileAccess.get_file_as_string(_CARDS))
	var out: Array[Card] = []
	if parsed != null:
		out = parsed
	return out


func _card_by_id(cid: String) -> Card:
	for c: Card in _vs02_cards():
		if c.id == cid:
			return c
	push_error("card not found " + cid)
	return null


## 只換手牌組成(發牌本來就隨機),牌物件與卡表資料皆為真實、未修改。
func _install_cards(instance: BattleScreen, cards: Array[Card]) -> void:
	var deck: CardDeck = CardDeck.new(cards)
	instance._state.attach_card_deck(deck)
	deck.deal_opening_hand()
	var ordered: Array[Card] = []
	for want: Card in cards:
		for h: Card in deck._hand:
			if h == want:
				ordered.append(h)
	if ordered.size() == deck._hand.size():
		deck._hand.assign(ordered)
	var links: Array[AffinityLink] = []
	var session: CardPlaySession = CardPlaySession.new(
		deck, instance._state, links, NullAffinityWritePort.new())
	session.attach_affinity_pool(instance._affinity_pool)
	instance._controller._card_play_session = session


func _cursor_on(screen: BattleScreen, unit_id: int) -> void:
	screen._cursor_cell = screen._state.position_of(unit_id)
	var set_res: Variant = CursorStateHost.set_target(CursorTarget.make(
		CursorTypes.SurfaceType.BOARD_TILE,
		CursorTypes.encode_tile(screen._cursor_cell, BoardCoords.BOARD_COLS)))
	print("SET_TARGET result=", set_res, " cell=", screen._cursor_cell)
	screen._cursor_active = true
	screen._tile_info_cursor_valid = true
	screen._update_tile_info_panel()
	screen._refresh_view()


func _wound_to(inst: BattleScreen, unit_id: int, hp: int) -> void:
	var u: Unit = inst._state.unit_by_id(unit_id)
	var dmg: int = u.hp - hp
	if dmg > 0:
		inst._state.commit_authoritative_change(func() -> void: u.take_damage(dmg))
