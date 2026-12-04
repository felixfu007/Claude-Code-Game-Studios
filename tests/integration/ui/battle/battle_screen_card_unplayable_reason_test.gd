# Story 020b(production/epics/skill-card-system/story-020-card-confirm-panel-cost-and-unplayable-reason.md)
# AC3 / AC6 ③:手牌 Z3 對不可打的卡顯示【原因文字】,且不同原因顯示不同句。
#
# 載入【真實】BattleScreen.tscn;原因由引擎 CardPlaySession.card_unplayable_reason 決定,
# 測試先斷言「引擎回傳的 Reason == 情境預期」(前提),再比對 HandBar Z3 原因行 == 該 Reason 對應 UX 鍵文案。
# 檔案存取:無。
# 敏感度證明(常駐 test_sensitivity_proof_*):mutant ③ 不可打原因恆顯示同一句 -> 多原因情境回 false。
# 揭露:UX 1.3 #6~#9 引擎目前回傳不出來(見 BattleScreen.unplayable_reason_key 註解),本檔不測;
# 折損已滿(WEAR_CAP_REACHED)需配對關係態夾具,本檔未涵蓋。
extends GdUnitTestSuite


const _SCENE_PATH: String = "res://src/ui/battle/BattleScreen.tscn"

var _host_snap: CursorHostSnapshot = null


## ③ 不可打原因恆顯示同一句。
class _MutantConstantReason extends BattleScreen:
	func card_unplayable_reason_text(card: Card) -> String:
		if super(card) == "":
			return ""
		return "夥伴不在場"


## story-032 mutant:以「原因文字為空」推斷可打(被禁止的寫法)。
## 2026-12-04 午休發現 A 起,NO_LEGAL_TARGET 有文案,真實程式裡已不存在「不可打卻沒文字」的情境,
## 故單獨「以文字為空推斷」的 mutant 在此情境與真品等價(抓不到)。mutant 因此同時還原
## 舊行為(NO_LEGAL_TARGET 文字清空),這才重現當年被禁止的寫法會誤判的那個情境。
class _MutantPlayableFromReasonText extends BattleScreen:
	func card_unplayable_reason_text(card: Card) -> String:
		if _controller._card_play_session.card_unplayable_reason(card) == CardCostPlan.Reason.NO_LEGAL_TARGET:
			return ""
		return super(card)

	func card_face_playable(card: Card) -> bool:
		return card_unplayable_reason_text(card) == ""


## 2026-12-04 mutant:NO_LEGAL_TARGET 的原因文字被清空(舊行為)。新斷言必須抓到。
class _MutantBlankNoLegalTargetText extends BattleScreen:
	func card_unplayable_reason_text(card: Card) -> String:
		if _controller._card_play_session.card_unplayable_reason(card) == CardCostPlan.Reason.NO_LEGAL_TARGET:
			return ""
		return super(card)


func before_test() -> void:
	_host_snap = CursorHostSnapshot.capture()


func after_test() -> void:
	_host_snap.restore()
	var host: Node = get_tree().root.get_node_or_null("CursorStateHost")
	if host == null:
		return
	var registry: CursorSurfaceRegistry = host.get(&"_registry")
	registry.unregister(CursorTypes.SurfaceType.BOARD_TILE)


func _instance(mutant: GDScript = null) -> BattleScreen:
	var instance: BattleScreen = load(_SCENE_PATH).instantiate()
	if mutant != null:
		instance.set_script(mutant)
	auto_free(instance)
	add_child(instance)
	return instance


func _install_card(instance: BattleScreen, card: Card) -> void:
	var cards: Array[Card] = [card]
	var deck: CardDeck = CardDeck.new(cards)
	instance._state.attach_card_deck(deck)
	deck.deal_opening_hand()
	var links: Array[AffinityLink] = []
	var session: CardPlaySession = CardPlaySession.new(
		deck, instance._state, links, NullAffinityWritePort.new()
	)
	session.attach_affinity_pool(AffinityDataPool.new())
	instance._controller._card_play_session = session


## 開手牌、展開到 1.0、重畫,回傳 Z3 原因行文字。
func _reason_line(instance: BattleScreen) -> String:
	instance._handle_open_hand_pressed()
	instance._hand_bar._set_expand_progress(1.0)
	instance._refresh_view()
	return instance._hand_bar.diagnostic_detail_reason_text()


func _players(instance: BattleScreen) -> Array[Unit]:
	return instance._state.units_of(Unit.Faction.PLAYER)


func _kill(instance: BattleScreen, unit: Unit) -> void:
	instance._state.commit_authoritative_change(func() -> void: unit.take_damage(unit.hp))


func _wound_to(instance: BattleScreen, unit: Unit, target_hp: int) -> void:
	var amount: int = unit.hp - target_hp
	instance._state.commit_authoritative_change(func() -> void: unit.take_damage(amount))


func _duo(a: int, b: int, range_limit: int) -> Card:
	var card: Card = Card.new_temporary_stat_modifier("t020b_duo", 2, 1, 2, a)
	card.cost_type = Card.CostType.PAIR
	card.cost_amount = 1
	card.partner_unit_id = b
	card.target_range = range_limit
	return card


## 夥伴不在場
func _scn_partner_absent(script: GDScript = null) -> bool:
	var s: BattleScreen = _instance(script)
	var p: Array[Unit] = _players(s)
	_install_card(s, _duo(p[0].id, p[1].id, 99))
	_kill(s, p[1])
	if s._controller._card_play_session.card_unplayable_reason(s._state.card_deck().hand()[0]) \
			!= CardCostPlan.Reason.PARTNER_ABSENT:
		return false
	return _reason_line(s) == Loc.localize(&"battle.card_reason.partner_absent")


## 血量不足(帶付款人姓名)
func _scn_hp_insufficient(script: GDScript = null) -> bool:
	var s: BattleScreen = _instance(script)
	var payer: Unit = _players(s)[0]
	var card: Card = Card.new_temporary_stat_modifier("t020b_hp", 1, 0, 1, payer.id)
	card.cost_type = Card.CostType.HP
	card.cost_amount = 2
	_install_card(s, card)
	_wound_to(s, payer, 2)
	if s._controller._card_play_session.card_unplayable_reason(card) != CardCostPlan.Reason.CANNOT_AFFORD_HP:
		return false
	var expect: String = Loc.localize(&"battle.card_reason.hp_insufficient_format") \
		% BattleScreen.unit_display_name(payer)
	return _reason_line(s) == expect


## 兩人距離太遠
func _scn_too_far(script: GDScript = null) -> bool:
	var s: BattleScreen = _instance(script)
	var p: Array[Unit] = _players(s)
	# 取距離最遠的一對我方,射程設為「剛好差 1」,確保必超出。
	var best_a: Unit = p[0]
	var best_b: Unit = p[1]
	var best_d: int = -1
	for ua: Unit in p:
		for ub: Unit in p:
			if ua.id == ub.id:
				continue
			var d: int = AffinityRules.manhattan_distance(
				s._state.position_of(ua.id), s._state.position_of(ub.id)
			)
			if d > best_d:
				best_d = d
				best_a = ua
				best_b = ub
	if best_d < 2:
		return false
	_install_card(s, _duo(best_a.id, best_b.id, best_d - 1))
	if s._controller._card_play_session.card_unplayable_reason(s._state.card_deck().hand()[0]) \
			!= CardCostPlan.Reason.OUT_OF_RANGE:
		return false
	return _reason_line(s) == Loc.localize(&"battle.card_reason.too_far_apart")


## 站位條件(c03):付款人 2 格內無隊友 —— 殺光其他我方。
func _scn_need_ally(script: GDScript = null) -> bool:
	var s: BattleScreen = _instance(script)
	var p: Array[Unit] = _players(s)
	var card: Card = Card.new()
	card.id = "t020b_c03"
	card.category = Card.Category.DIRECT_DAMAGE
	card.cost_type = Card.CostType.HP
	card.cost_amount = 1
	card.effect_value = 5
	card.target_range = 2
	card.named_unit_id = p[0].id
	_install_card(s, card)
	for i: int in range(1, p.size()):
		_kill(s, p[i])
	if s._controller._card_play_session.card_unplayable_reason(card) != CardCostPlan.Reason.NEED_ALLY_NEARBY:
		return false
	return _reason_line(s) == Loc.localize(&"battle.card_reason.need_ally_within_2")


## 可打的卡:原因行為空。
func _scn_playable_blank(script: GDScript = null) -> bool:
	var s: BattleScreen = _instance(script)
	var payer: Unit = _players(s)[0]
	var card: Card = Card.new_temporary_stat_modifier("t020b_ok", 1, 0, 1, payer.id)
	card.cost_type = Card.CostType.HP
	card.cost_amount = 1
	_install_card(s, card)
	if s._controller._card_play_session.card_unplayable_reason(card) != CardCostPlan.Reason.NONE:
		return false
	return _reason_line(s) == ""


## story-032 AC-3:NO_LEGAL_TARGET(點名者陣亡的甲類卡)—— 不可打;2026-12-04 午休發現 A 起原因行為「沒有可選的對象」。
## 回傳 [引擎原因是 NO_LEGAL_TARGET, card_faces.playable, 原因行文字]。
func _scn_no_legal_target(script: GDScript = null) -> Array:
	var s: BattleScreen = _instance(script)
	var payer: Unit = _players(s)[0]
	var card: Card = Card.new_temporary_stat_modifier("t032_nlt", 1, 0, 1, payer.id)
	_install_card(s, card)
	_kill(s, payer)
	var is_nlt: bool = s._controller._card_play_session.card_unplayable_reason(card) \
		== CardCostPlan.Reason.NO_LEGAL_TARGET
	var line: String = _reason_line(s)
	return [is_nlt, s._hand_bar.diagnostic_card_face_playable(0), line]


func test_story032_ac3_no_legal_target_is_unplayable_with_reason_text() -> void:
	var r: Array = _scn_no_legal_target()
	assert_bool(r[0]).append_failure_message("前提:引擎原因應為 NO_LEGAL_TARGET").is_true()
	assert_bool(r[1]).is_false()
	assert_str(r[2] as String).is_equal(Loc.localize(&"battle.card_reason.no_legal_target"))
	assert_str(r[2] as String).is_equal("沒有可選的對象")


func test_sensitivity_proof_story032_playable_from_reason_text_mutant_is_caught() -> void:
	# 真品:NO_LEGAL_TARGET 的 playable=false;mutant 以「原因文字為空」推斷 → 回 true,斷言抓得到。
	var real: Array = _scn_no_legal_target()
	assert_bool(real[0] and not real[1]).is_true()
	var mutated: Array = _scn_no_legal_target(_MutantPlayableFromReasonText)
	assert_bool(mutated[1]).append_failure_message("mutant 應把 NO_LEGAL_TARGET 誤判為可打").is_true()


func test_sensitivity_proof_no_legal_target_blank_text_mutant_is_caught() -> void:
	# 真品:原因行 = 「沒有可選的對象」;mutant 清空文字(舊行為)→ 原因行為空,AC-A3 斷言抓得到。
	var real: Array = _scn_no_legal_target()
	assert_str(real[2] as String).is_equal("沒有可選的對象")
	var mutated: Array = _scn_no_legal_target(_MutantBlankNoLegalTargetText)
	assert_str(mutated[2] as String).append_failure_message("mutant 應讓原因行變空").is_equal("")


## story-032 AC-3 / AC-4:兩張牌(一張永遠可打、一張點名 p1),殺 p1 後同一次重畫內即重算;
## 只改選中角色則各卡 playable 不變。回傳逐階段的 playable 陣列(依手牌順序)。
func test_story032_ac4_playable_recomputed_on_state_change_not_on_selection() -> void:
	var s: BattleScreen = _instance()
	var p: Array[Unit] = _players(s)
	var free_card: Card = Card.new_temporary_stat_modifier("t032_free", 1, 0, 1, Card.UNRESTRICTED_TARGET)
	var named_card: Card = Card.new_temporary_stat_modifier("t032_named", 1, 0, 1, p[1].id)
	var cards: Array[Card] = [free_card, named_card]
	var deck: CardDeck = CardDeck.new(cards)
	s._state.attach_card_deck(deck)
	deck.deal_opening_hand()
	var links: Array[AffinityLink] = []
	var session: CardPlaySession = CardPlaySession.new(deck, s._state, links, NullAffinityWritePort.new())
	session.attach_affinity_pool(AffinityDataPool.new())
	s._controller._card_play_session = session
	s._handle_open_hand_pressed()
	s._refresh_view()
	var hand: Array[Card] = s._state.card_deck().hand()
	assert_int(hand.size()).is_equal(2)
	# 與引擎逐張一致(AC-3)。
	for i: int in range(hand.size()):
		assert_bool(s._hand_bar.diagnostic_card_face_playable(i)).is_equal(session.is_card_playable(hand[i]))
		assert_bool(s._hand_bar.diagnostic_card_face_playable(i)).is_true()
	# 只切換選中角色(局面不變)。
	s._controller.click_tile(s._state.position_of(p[0].id))
	s._refresh_view()
	for i: int in range(hand.size()):
		assert_bool(s._hand_bar.diagnostic_card_face_playable(i)).is_equal(session.is_card_playable(hand[i]))
		assert_bool(s._hand_bar.diagnostic_card_face_playable(i)).is_true()
	# 局面改變:p1 陣亡 → 同一次重畫內點名卡變不可打,自由卡不變。
	_kill(s, p[1])
	s._refresh_view()
	for i: int in range(hand.size()):
		var expect_playable: bool = hand[i].id != "t032_named"
		assert_bool(s._hand_bar.diagnostic_card_face_playable(i)).is_equal(expect_playable)
		assert_bool(session.is_card_playable(hand[i])).is_equal(expect_playable)


func test_story032_ac3_playable_card_face_is_true() -> void:
	var s: BattleScreen = _instance()
	var payer: Unit = _players(s)[0]
	var card: Card = Card.new_temporary_stat_modifier("t032_ok", 1, 0, 1, payer.id)
	card.cost_type = Card.CostType.HP
	card.cost_amount = 1
	_install_card(s, card)
	_reason_line(s)
	assert_bool(s._hand_bar.diagnostic_card_face_playable(0)).is_true()


func test_ac3_partner_absent_shows_reason() -> void:
	assert_bool(_scn_partner_absent()).is_true()


func test_ac3_hp_insufficient_shows_reason_with_payer_name() -> void:
	assert_bool(_scn_hp_insufficient()).is_true()


func test_ac3_too_far_shows_reason() -> void:
	assert_bool(_scn_too_far()).is_true()


func test_ac3_need_ally_shows_reason() -> void:
	assert_bool(_scn_need_ally()).is_true()


func test_ac3_playable_card_has_no_reason_line() -> void:
	assert_bool(_scn_playable_blank()).is_true()


func test_sensitivity_proof_constant_reason_mutant_is_caught() -> void:
	# 真品全綠、mutant ③ 至少有一個多原因情境變 false。
	assert_bool(_scn_hp_insufficient()).is_true()
	assert_bool(_scn_too_far()).is_true()
	var caught: bool = not _scn_hp_insufficient(_MutantConstantReason) \
		or not _scn_too_far(_MutantConstantReason) \
		or not _scn_need_ally(_MutantConstantReason)
	assert_bool(caught).append_failure_message("mutant ③ 應被多原因情境抓出").is_true()
