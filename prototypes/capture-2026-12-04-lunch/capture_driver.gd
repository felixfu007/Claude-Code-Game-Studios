extends Node
## 12-04 午休截圖驅動(拋棄式)。真實 BattleScreen.tscn + vs02 四個真實資料檔(override)。
## 開窗存 PNG 到 out/;headless 印 HEADLESS: skip capture、不寫檔、自行 quit。

const _SCENE_PATH: String = "res://src/ui/battle/BattleScreen.tscn"
const _OUT_DIR: String = "res://prototypes/capture-2026-12-04-lunch/out"
const _TERRAIN: String = "res://assets/data/levels/vs02_terrain.txt"
const _ROSTER: String = "res://assets/data/units/vs02_roster.txt"
const _AFFINITY: String = "res://assets/data/affinity/vs02_affinity_links.txt"
const _CARDS: String = "res://assets/data/cards/vs02_cards.txt"
const _CARD_TEXT: String = "res://assets/data/cards/vs02_card_text.txt"
const _RESOLUTIONS: Array[Vector2i] = [Vector2i(960, 540), Vector2i(1920, 1080)]
const _SCENARIOS: Array[String] = [
	"1_collapsed_adjacent_square", "2_collapsed_dim_cross_dim_square",
	"3_expanded_with_dim_card", "4_heal_card14_target_select", "5_heal_card14_confirm_panel",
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
		for scn: String in _SCENARIOS:
			await _capture_one(scn, res)
	print("DONE (headless=", _headless, ")")
	get_tree().quit()


func _new_screen() -> BattleScreen:
	var inst: BattleScreen = load(_SCENE_PATH).instantiate()
	inst.terrain_path_override = _TERRAIN
	inst.roster_path_override = _ROSTER
	inst.affinity_path_override = _AFFINITY
	inst.cards_path_override = _CARDS
	inst.card_text_path_override = _CARD_TEXT
	get_tree().root.call_deferred("add_child", inst)
	await get_tree().process_frame
	await get_tree().process_frame
	return inst


func _capture_one(scn: String, res: Vector2i) -> void:
	var inst: BattleScreen = await _new_screen()
	var note: String = ""
	if inst._load_failed or inst._controller == null:
		note = "LOAD_FAILED"
	else:
		# 12-02:開場目標橫幅會蓋住畫面(11-23 態 2),先收掉。
		inst.hide_objective()
		match scn:
			"1_collapsed_adjacent_square":
				_install_cards(inst, [_stat_card("cap_a", 0, 0), _stat_card("cap_b", Card.CostType.HP, 2)])
				_wound_to(inst, 1, 2)
				inst._refresh_view()
				note = _hand_note(inst)
			"2_collapsed_dim_cross_dim_square":
				_install_cards(inst, [_heal_dim(), _stat_card("cap_b", Card.CostType.HP, 2), _card_by_id("card_14"), _stat_card("cap_a", 0, 0)])
				_wound_to(inst, 1, 2)
				_wound_to(inst, 2, 2)
				inst._refresh_view()
				note = _hand_note(inst)
			"3_expanded_with_dim_card":
				_install_cards(inst, [_heal_dim(), _stat_card("cap_b", Card.CostType.HP, 2), _card_by_id("card_14"), _stat_card("cap_a", 0, 0)])
				_wound_to(inst, 1, 2)
				_wound_to(inst, 2, 2)
				inst._handle_open_hand_pressed()
				inst._hand_bar._set_expand_progress(1.0)
				var hh: Array = inst._state.card_deck().hand()
				for i in hh.size():
					if (hh[i] as Card).id == "card_23":
						inst._hand_bar.move_cursor(i - inst._hand_bar.diagnostic_cursor_index())
				inst._refresh_view()
				note = _hand_note(inst)
			"4_heal_card14_target_select", "5_heal_card14_confirm_panel":
				_install_cards(inst, [_card_by_id("card_14"), _stat_card("cap_a", 0, 0)])
				_wound_to(inst, 1, 10)
				inst._handle_open_hand_pressed()
				inst._input(_pressed(&"battle_confirm"))
				var legal: Array[int] = inst._controller.legal_targets()
				inst._refresh_view()
				note = "after_confirm_key selecting_target=%s legal_targets=%s confirming=%s [heal card_14, 零代價, 徐培恩施放, range 1]" % [
					inst._card_selecting_target, legal, inst._card_confirming]
				if scn.begins_with("5") and not legal.is_empty():
					var ok2: bool = inst._controller.select_target(legal[0])
					inst._after_target_selection_advanced()
					note += " select_target(%d)=%s confirming=%s" % [legal[0], ok2, inst._card_confirming]
	for i in 3:
		await get_tree().process_frame
	# 2026-11-20 findings: HandBar 展開補間 0.15s 會把手動 1.0 蓋回 <1.0 -> Z3 隱藏;等補間跑完再讀/拍。
	await get_tree().create_timer(0.5).timeout
	for i in 3:
		await get_tree().process_frame
	var diag: String = "DIAG cursor_cell=%s active=%s valid=%s tile_panel_vis=%s label='%s' relrows=%d sel=%d" % [
		inst._cursor_cell, inst._cursor_active, inst._tile_info_cursor_valid,
		inst._tile_info_panel_bg.visible, inst._tile_info_panel_label.text.replace("\n", "|"),
		inst._tile_info_relation_row_count, inst._controller.selected_unit()]
	diag += " panel_h=%s" % (inst._tile_info_panel_bg.offset_bottom - inst._tile_info_panel_bg.offset_top)
	diag += " auth=%s" % CursorStateHost.get_device_authority()
	var tgt: CursorTarget = CursorStateHost.get_current_target()
	diag += " host_target=%s" % (str(tgt.id) if tgt != null else "null")
	diag += " hand_expanded=%s prog=%s z3_vis=%s z3_text='%s'" % [
		inst._hand_bar._expanded, inst._hand_bar._expand_progress,
		inst._hand_bar.diagnostic_detail_panel_visible(),
		inst._hand_bar.diagnostic_detail_panel_text().replace("\n", "|")]
	print(diag)
	var wvc: SubViewportContainer = inst.get_node("WorldViewportContainer")
	var wv: SubViewport = inst.get_node("WorldViewportContainer/WorldViewport")
	print("HOSTCHAIN scn=%s res=%s window=%s WVC.pos=%s WVC.size=%s stretch_shrink=%d WV.size=%s %s" % [
		scn, res, get_tree().root.size, wvc.position, wvc.size, wvc.stretch_shrink, wv.size, note])
	if _headless:
		print("HEADLESS: skip capture ", scn, " ", res)
	else:
		var img: Image = get_tree().root.get_texture().get_image()
		if img == null:
			push_error("get_image() null in windowed run: " + scn)
		else:
			var path: String = "%s/%s_%dx%d.png" % [_OUT_DIR, scn, res.x, res.y]
			img.save_png(path)
			print("SAVED ", path, " img=", img.get_size())
	inst.queue_free()
	await get_tree().process_frame
	var host: Node = get_tree().root.get_node_or_null("CursorStateHost")
	if host != null:
		var registry: CursorSurfaceRegistry = host.get(&"_registry")
		registry.unregister(CursorTypes.SurfaceType.BOARD_TILE)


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


func _hp_card(amount: int) -> Card:
	var card: Card = Card.new_temporary_stat_modifier("cap_hp", 1, 0, 1, Card.UNRESTRICTED_TARGET)
	card.cost_type = Card.CostType.HP
	card.cost_amount = amount
	return card


func _install_cards(instance: BattleScreen, cards: Array[Card]) -> void:
	var deck: CardDeck = CardDeck.new(cards)
	instance._state.attach_card_deck(deck)
	deck.deal_opening_hand()
	# 12-04:牌序固定為傳入順序(發牌是隨機的,相鄰關係要可重現)。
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


func _write(screen: BattleScreen, a: int, b: int, m: float) -> void:
	var pair: Variant = CardCostPlan.pair_of_units(a, b)
	screen._affinity_pool.append_record(int(pair) as AffinityTypes.Pair, m, AffinityTypes.Source.STORY_EVENT)


func _cursor_on(screen: BattleScreen, unit_id: int) -> void:
	screen._cursor_cell = screen._state.position_of(unit_id)
	# findings 2026-11-20: _update_cursor_visual() 每幀以 CursorStateHost 目標覆寫 _cursor_cell
	# (鍵盤權威),所以必須把【宿主目標】移到該格,而不只是改 _cursor_cell。
	var set_res: Variant = CursorStateHost.set_target(CursorTarget.make(
		CursorTypes.SurfaceType.BOARD_TILE,
		CursorTypes.encode_tile(screen._cursor_cell, BoardCoords.BOARD_COLS)))
	print("SET_TARGET result=", set_res, " cell=", screen._cursor_cell)
	screen._cursor_active = true
	screen._tile_info_cursor_valid = true
	screen._update_tile_info_panel()
	screen._refresh_view()


func _stat_card(cid: String, cost_type: int, amount: int) -> Card:
	var c: Card = Card.new_temporary_stat_modifier(cid, 1, 0, 1, 1)
	c.cost_type = cost_type
	c.cost_amount = amount
	return c


func _card_by_id(cid: String) -> Card:
	for c: Card in _vs02_cards():
		if c.id == cid:
			return c
	push_error("card not found " + cid)
	return null


func _wound_to(inst: BattleScreen, unit_id: int, hp: int) -> void:
	var u: Unit = inst._state.unit_by_id(unit_id) if inst._state.has_method("unit_by_id") else null
	if u == null:
		for x: Unit in inst._state.units_of(Unit.Faction.PLAYER):
			if x.id == unit_id:
				u = x
	var dmg: int = u.hp - hp
	if dmg > 0:
		inst._state.commit_authoritative_change(func() -> void: u.take_damage(dmg))


func _hand_note(inst: BattleScreen) -> String:
	var hb: HandBar = inst._hand_bar
	var parts: PackedStringArray = []
	var hand: Array = inst._state.card_deck().hand()
	for i in hand.size():
		parts.append("%d:%s:playable=%s:dim=%s:dashed=%s:iconA=%s:frameA=%s" % [
			i, (hand[i] as Card).id, hb.diagnostic_card_face_playable(i), hb.diagnostic_card_dim_factor(i),
			hb.diagnostic_card_has_dashed_frame(i), hb.diagnostic_card_icon_alpha(i), hb.diagnostic_card_frame_alpha(i)])
	return "expanded=%s bar_dim=%s [%s]" % [hb.diagnostic_is_expanded(), hb.diagnostic_dim_factor(), " ; ".join(parts)]


## card_23(緊急補血,徐培恩付款)改成付 HP 5 的版本:徐培恩血量壓到 2 → 不可打。形狀仍是十字(HEAL)。
## 這是驅動為了「暗化十字」造的變體,不是真實 card_23 的規則。
func _heal_dim() -> Card:
	var c: Card = _card_by_id("card_23").duplicate_card() if _card_by_id("card_23").has_method("duplicate_card") else _card_by_id("card_23")
	c.cost_type = Card.CostType.HP
	c.cost_amount = 5
	return c
