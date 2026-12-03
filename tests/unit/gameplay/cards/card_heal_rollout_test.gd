# skill-card story-031 AC-5 / AC-6:通用輸血(零代價)與關係補血卡 card_23 的出牌行為。
# production/epics/skill-card-system/story-031-healing-cards-rollout.md
#
# 檔案存取:甲類例外(唯讀真實資料檔)—— 卡牌列取自 assets/data/cards/vs02_cards.txt(已進版控),
# 不用注入取代:要驗的就是「資料檔那一列放進真實出牌流程後的行為」(規格第 4 節前提 1:
# HEAL + cost NONE 是否被支援,靜態讀碼未實跑,本檔為實測)。
# 🔴 自陳:只證明 vs02 這一份;vs03~05 與 vs02 逐列相同由 healing_cards_rollout_data_test 另驗。
#
# 敏感度證明(常駐):AC-5 一條 —— 把輸血改回「付 6 血」(舊值)後,同一情境函式必須回 false。
# 證明不了的:AC-6 的 NONE/POS/NEG 分支由真池與真旋鈕驅動,三條各自斷言不同結果,
# 彼此互為對照,未另做 mutant。
extends GdUnitTestSuite

const _CARDS_PATH: String = "res://assets/data/cards/vs02_cards.txt"


func _load_card(id: String) -> Card:
	var parsed: Variant = Card.cards_from_text(FileAccess.get_file_as_string(_CARDS_PATH))
	assert_bool(parsed != null).is_true()
	for c: Card in (parsed as Array[Card]):
		if c.id == id:
			return c
	fail("card not found: " + id)
	return null


## 一列 y=0;1~4 號我方 hp 20;一名敵人。
func _build_state(xs: Dictionary) -> BattleState:
	var lines: Array[String] = []
	for id: int in [1, 2, 3, 4]:
		lines.append("%d,P%d,PLAYER,20,10,3,1,1,1,%d,0" % [id, id, int(xs.get(id, id))])
	lines.append("9,E1,ENEMY,20,5,3,1,1,1,0,3")
	return BattleState.create(PackedStringArray(), "\n".join(lines))


func _wound(state: BattleState, unit_id: int, hp: int) -> void:
	state.commit_authoritative_change(func() -> void:
		state.unit_by_id(unit_id).hp = hp
	)


func _session(state: BattleState, card: Card, pool: AffinityDataPool) -> CardPlaySession:
	var cards: Array[Card] = [card]
	var deck: CardDeck = CardDeck.new(cards, RandomNumberGenerator.new())
	deck.deal_opening_hand()
	var links: Array[AffinityLink] = []
	var session: CardPlaySession = CardPlaySession.new(deck, state, links, NullAffinityWritePort.new())
	session.attach_affinity_pool(pool)
	return session


func _pool(pair: int, value: float) -> AffinityDataPool:
	var pool: AffinityDataPool = AffinityDataPool.new()
	if value != 0.0:
		pool.append_record(pair as AffinityTypes.Pair, value, AffinityTypes.Source.STORY_EVENT)
	return pool


func _play_pick(session: CardPlaySession, card: Card, target: int) -> bool:
	if not session.open_hand() or not session.select_card(card):
		return false
	if not session.select_target(target):
		session.cancel()
		return false
	return session.confirm()


func _play_fixed(session: CardPlaySession, card: Card) -> bool:
	if not session.open_hand() or not session.select_card(card):
		return false
	return session.confirm()


## AC-5 正向情境:乙(2)在 x=2 對甲(1,x=1,缺 3 血)打輸血。true = 付款人 HP 不變、無折損、目標補滿(夾限 3)。
func _scn_transfusion_free(card: Card) -> bool:
	var state: BattleState = _build_state({})
	_wound(state, 1, 17)
	var session: CardPlaySession = _session(state, card, AffinityDataPool.new())
	var played: bool = _play_pick(session, card, 1)
	return played and state.unit_by_id(2).hp == 20 and state.unit_by_id(1).hp == 20 \
		and state.pair_wear(AffinityTypes.Pair.C1_C2) == 0


# ---- AC-5 輸血(card_14 / card_25)--------------------------------------------------

func test_heal_rollout_ac5_transfusion_costs_nothing_and_heals() -> void:
	for id: String in ["card_14", "card_25"]:
		assert_bool(_scn_transfusion_free(_load_card(id))).append_failure_message(id).is_true()


func test_heal_rollout_ac5_transfusion_heals_min_of_five_and_deficit() -> void:
	var state: BattleState = _build_state({})
	_wound(state, 1, 5) # 缺 15 -> 只補 5
	var card: Card = _load_card("card_14")
	var session: CardPlaySession = _session(state, card, AffinityDataPool.new())
	assert_bool(_play_pick(session, card, 1)).is_true()
	assert_int(state.unit_by_id(1).hp).is_equal(10)
	assert_int(state.unit_by_id(2).hp).is_equal(20)


func test_heal_rollout_ac5_transfusion_target_two_cells_away_rejected() -> void:
	var state: BattleState = _build_state({}) # 乙 x=2,丁 x=4:距離 2 > range 1
	_wound(state, 4, 10)
	var card: Card = _load_card("card_14")
	var session: CardPlaySession = _session(state, card, AffinityDataPool.new())
	assert_bool(_play_pick(session, card, 4)).is_false()
	assert_int(state.unit_by_id(4).hp).is_equal(10)


func test_heal_rollout_ac5_transfusion_unplayable_when_nobody_wounded() -> void:
	var state: BattleState = _build_state({})
	var card: Card = _load_card("card_14")
	var session: CardPlaySession = _session(state, card, AffinityDataPool.new())
	assert_int(session.card_unplayable_reason(card)).is_equal(CardCostPlan.Reason.TARGET_HP_FULL)


func test_heal_rollout_ac5_payer_never_heals_self() -> void:
	var state: BattleState = _build_state({1: 0, 3: 9, 4: 9}) # 只有乙自己缺血,甲距離 2
	_wound(state, 2, 10)
	var card: Card = _load_card("card_14")
	var session: CardPlaySession = _session(state, card, AffinityDataPool.new())
	session.open_hand()
	session.select_card(card)
	assert_bool(session.legal_targets().has(2)).is_false()


func test_sensitivity_proof_heal_rollout_old_hp_cost_transfusion_fails_ac5() -> void:
	var old_style: Card = _load_card("card_14")
	old_style.cost_type = Card.CostType.HP
	old_style.cost_amount = 6
	assert_bool(_scn_transfusion_free(old_style)).is_false()


# ---- AC-6 緊急補血(card_23:付款 2、承受 1、補 12、距離 3)-----------------------------

func test_heal_rollout_ac6_pos_relation_pays_wear_not_hp() -> void:
	var state: BattleState = _build_state({1: 0, 2: 3})
	_wound(state, 1, 2)
	var card: Card = _load_card("card_23")
	var session: CardPlaySession = _session(state, card, _pool(AffinityTypes.Pair.C1_C2, 1.0))
	assert_bool(_play_fixed(session, card)).is_true()
	assert_int(state.unit_by_id(2).hp).is_equal(20)
	assert_int(state.pair_wear(AffinityTypes.Pair.C1_C2)).is_equal(1)
	assert_int(state.unit_by_id(1).hp).is_equal(14) # 缺 18,補 12


func test_heal_rollout_ac6_neg_relation_pays_wear_not_hp() -> void:
	var state: BattleState = _build_state({1: 0, 2: 3})
	_wound(state, 1, 2)
	var card: Card = _load_card("card_23")
	var session: CardPlaySession = _session(state, card, _pool(AffinityTypes.Pair.C1_C2, -1.0))
	assert_bool(_play_fixed(session, card)).is_true()
	assert_int(state.unit_by_id(2).hp).is_equal(20)
	assert_int(state.pair_wear(AffinityTypes.Pair.C1_C2)).is_equal(1)


func test_heal_rollout_ac6_none_relation_payer_pays_hp_cost_none_partner_pays_nothing() -> void:
	var state: BattleState = _build_state({1: 0, 2: 3})
	_wound(state, 1, 2)
	var card: Card = _load_card("card_23")
	var session: CardPlaySession = _session(state, card, AffinityDataPool.new())
	assert_bool(_play_fixed(session, card)).is_true()
	assert_int(state.unit_by_id(2).hp).is_equal(20 - CardCostTuning.defaults().hp_cost_none())
	assert_int(state.unit_by_id(1).hp).is_equal(14) # 夥伴只承受補血,不付血
	assert_int(state.pair_wear(AffinityTypes.Pair.C1_C2)).is_equal(0)


func test_heal_rollout_ac6_heals_min_of_twelve_and_deficit() -> void:
	var state: BattleState = _build_state({1: 0, 2: 3})
	_wound(state, 1, 14) # 缺 6 -> 只補 6
	var card: Card = _load_card("card_23")
	var session: CardPlaySession = _session(state, card, _pool(AffinityTypes.Pair.C1_C2, 1.0))
	assert_bool(_play_fixed(session, card)).is_true()
	assert_int(state.unit_by_id(1).hp).is_equal(20)


func test_heal_rollout_ac6_four_cells_away_rejected() -> void:
	var state: BattleState = _build_state({1: 0, 2: 4})
	_wound(state, 1, 2)
	var card: Card = _load_card("card_23")
	var session: CardPlaySession = _session(state, card, _pool(AffinityTypes.Pair.C1_C2, 1.0))
	assert_bool(session.is_card_playable(card)).is_false()
	assert_bool(_play_fixed(session, card)).is_false()
	assert_int(state.unit_by_id(1).hp).is_equal(2)
