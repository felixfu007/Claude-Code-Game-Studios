# production/epics/campfire/story-009-deck-edit-screen-card-details.md
# 整合測試 -- 牌組編輯畫面②(卡片詳情與提示)。載入【真實】DeckEditScreen.tscn。
#
# 檔案存取(甲類例外,唯讀、已進版控):assets/data/cards/vs02_cards.txt、vs02_card_text.txt、
# assets/data/units/test_fixture_roster_duel.txt(AC3 觸發用的【合成名冊夾具】)。本檔不寫任何檔。
#
# 🔴 揭露:
#  - AC3「觸發」那一條只能用合成名冊夾具(test_fixture_roster_duel.txt 只有我方 1 號):
#    現行真實戰役資料 5 場皆五人全員,永不觸發。故觸發條證明的是「條件判斷會動」,
#    不是「真實玩法中會出現」(管理者 2026-12-02 裁決保留提示,照原規格做)。
#    「不觸發」那一條走真實戰役序列(CampaignSequence)取當前場次名冊。
#  - AC1 的戰鬥側取字:BattleScreen.new()(不進樹)後呼叫它真正的 _card_face_text / _card_face_name /
#    card_pair_names_text,不重寫;卡面數字樣板展開走 CardText.render 同一入口。
#    營火卡在戰鬥中沒有牌名欄(牌名表無 camp_r 列),所以營火卡的牌名只能與營火結果畫面的模板鍵比對,
#    不是與戰鬥比對。
#  - 像素(AC4)不在本檔,留協調者午休人眼。
extends GdUnitTestSuite

const _SCENE_PATH: String = "res://src/ui/deck/DeckEditScreen.tscn"
const _CARDS_PATH: String = "res://assets/data/cards/vs02_cards.txt"
const _TEXT_PATH: String = "res://assets/data/cards/vs02_card_text.txt"
const _DUEL_ROSTER: String = "res://assets/data/units/test_fixture_roster_duel.txt"


## 敏感度證明 ①:編輯頁自行組卡面字串(不走 CardText.render)。
class _MutantOwnFace extends DeckEditScreen:
	func _face_text(card: Card) -> String:
		return String(_effect_lines.get(card.id, "")).replace("{delta_def}", str(card.delta_def)).replace(
			"{delta_atk}", str(card.delta_atk)).replace("{duration_rounds}", str(card.duration_rounds)).replace(
			"{effect_value}", str(card.effect_value)).replace("{target_range}", str(card.target_range))


## 敏感度證明 ②:確認後不清「新」標記。
class _MutantDeckKeepsNew extends CampaignDeck:
	func confirm() -> ConfirmResult:
		var keep: Dictionary = _new_marks.duplicate()
		var r: ConfirmResult = super.confirm()
		_new_marks = keep
		return r


func _cards() -> Dictionary:
	var parsed: Variant = Card.cards_from_text(FileAccess.get_file_as_string(_CARDS_PATH))
	assert_object(parsed).is_not_null()
	var out: Dictionary = {}
	for c: Card in (parsed as Array[Card]):
		out[c.id] = c
	return out


func _deck(ids: Array[String], collection: Array[String] = []) -> CampaignDeck:
	return _deck_of(CampaignDeck.new(), ids, collection)


func _deck_of(d: CampaignDeck, ids: Array[String], collection: Array[String]) -> CampaignDeck:
	var lines: PackedStringArray = ["deck_min,1", "deck_max,14"]
	for id: String in ids:
		lines.append("deck,%s" % id)
	for id: String in collection:
		lines.append("collection,%s" % id)
	assert_bool(d.apply_text("\n".join(lines))).is_true()
	return d


func _make_screen(
	deck: CampaignDeck, mutant: Script = null, roster: String = "", ledger: CampaignAffinityLedger = null
) -> DeckEditScreen:
	var instance: DeckEditScreen = load(_SCENE_PATH).instantiate()
	# 先換腳本、再注入屬性(set_script 會清掉先前賦值,見 coding-standards.md 陷阱一)。
	if mutant != null:
		instance.set_script(mutant)
	instance.deck = deck
	instance.roster_path_override = roster
	instance.ledger = ledger
	get_tree().root.call_deferred("add_child", instance)
	await get_tree().process_frame
	await get_tree().process_frame
	return auto_free(instance)


func _row_buttons(screen: DeckEditScreen, col: int = 0) -> Array[Button]:
	var container: VBoxContainer = screen.get_node("%DeckRows" if col == 0 else "%CollectionRows")
	var out: Array[Button] = []
	for child: Node in container.get_children():
		if child is Button:
			out.append(child as Button)
	return out


func _focus_row(screen: DeckEditScreen, index: int, col: int = 0) -> void:
	_row_buttons(screen, col)[index].focus_entered.emit()


## 戰鬥側取字:真正的 BattleScreen 方法(不進樹)。
func _battle_expected(card: Card) -> String:
	var battle: BattleScreen = auto_free(BattleScreen.new())
	var text: String = FileAccess.get_file_as_string(_TEXT_PATH)
	battle._card_flavor_texts = CardText.flavor_texts_from_text(text)
	battle._card_names = CardText.card_names_from_text(text)
	var lines: PackedStringArray = []
	var pair: String = battle.card_pair_names_text(card)
	if pair != "":
		lines.append(pair)
	var title: String = battle._card_face_name(card)
	if title != "":
		lines.append(title)
	var face: String = battle._card_face_text(card)
	if face != "":
		lines.append(face)
	if card.category == Card.Category.TEMPORARY_STAT_MODIFIER:
		lines.append(HandBar._format_temporary_effect_summary(card.delta_atk, card.delta_def, card.duration_rounds))
	return "\n".join(lines)


func _detail_matches_battle(screen: DeckEditScreen, card_ids: Array[String]) -> bool:
	var cards: Dictionary = _cards()
	for i: int in card_ids.size():
		_focus_row(screen, i)
		if screen.diagnostic_detail_text() != _battle_expected(cards[card_ids[i]]):
			return false
	return true


func test_ac1_detail_matches_battle_face_for_single_and_pair_cards() -> void:
	var ids: Array[String] = ["card_16", "card_11", "card_19"]
	var screen: DeckEditScreen = await _make_screen(_deck(ids))
	assert_bool(_detail_matches_battle(screen, ids)).is_true()
	# 非空洞:card_16 的詳情真的含展開後的負號數字。
	_focus_row(screen, 0)
	assert_str(screen.diagnostic_detail_text()).contains("防禦 −2")


func test_sensitivity_proof_own_face_text_breaks_ac1() -> void:
	var ids: Array[String] = ["card_16"]
	var screen: DeckEditScreen = await _make_screen(_deck(ids), _MutantOwnFace)
	assert_bool(_detail_matches_battle(screen, ids)).is_false()


func test_ac1_camp_card_name_uses_template_and_pair_lines_follow_relation() -> void:
	var card: Card = Card.new_camp_pair_card("camp_r2_c1_c2_care", 0, 3, 2, 1, 2, 1, 2, 3)
	var d: CampaignDeck = _deck(["card_11"] as Array[String])
	assert_bool(d.add_new_card("camp_r2_c1_c2_care", card)).is_true()
	var ledger: CampaignAffinityLedger = CampaignAffinityLedger.new()
	var screen: DeckEditScreen = await _make_screen(d, null, "", ledger)
	_focus_row(screen, 1)
	var text: String = screen.diagnostic_detail_text()
	var name_line: String = Loc.localize(&"campfire.card.coop.name_format") % [Loc.character_name(1), Loc.character_name(2)]
	assert_str(text).contains(name_line)
	assert_str(text).contains(Loc.localize(&"battle.card_hand.pair_names_format") % [Loc.character_name(1), Loc.character_name(2)])
	# 空池 = 關係冷淡 -> 兩人各付血(沿用確認面板的句子鍵)。
	assert_str(text).contains(Loc.localize(&"battle.card_confirm.relation_current_format") % Loc.localize(&"battle.relation.state.none"))
	assert_str(text).contains(Loc.localize(&"battle.card_confirm.cost_both_format") % CardCostTuning.defaults().hp_cost_none())
	assert_str(text).contains(Loc.localize(&"deck.detail.relation_note"))


func _new_cleared_after_confirm(d: CampaignDeck) -> bool:
	var card: Card = Card.new_camp_pair_card("camp_r2_c1_c2_care", 0, 3, 2, 1, 2, 1, 2, 3)
	d.add_new_card("camp_r2_c1_c2_care", card)
	if not d.is_new("camp_r2_c1_c2_care"):
		return false
	if d.confirm() != CampaignDeck.ConfirmResult.OK:
		return false
	return not d.is_new("camp_r2_c1_c2_care")


func test_ac2_new_badge_only_on_unconfirmed_camp_card_and_cleared_on_confirm() -> void:
	var d: CampaignDeck = _deck(["card_11"] as Array[String])
	var card: Card = Card.new_camp_pair_card("camp_r2_c1_c2_care", 0, 3, 2, 1, 2, 1, 2, 3)
	d.add_new_card("camp_r2_c1_c2_care", card)
	var screen: DeckEditScreen = await _make_screen(d)
	var badge: String = Loc.localize(&"deck.badge.new")
	var rows: Array[Button] = _row_buttons(screen)
	assert_int(rows.size()).is_equal(2)
	var with_badge: int = 0
	for b: Button in rows:
		if b.text.begins_with(badge):
			with_badge += 1
			assert_str(String(b.get_meta(&"card_id"))).is_equal("camp_r2_c1_c2_care")
	assert_int(with_badge).is_equal(1)
	assert_bool(d.confirm() == CampaignDeck.ConfirmResult.OK).is_true()
	var fresh: DeckEditScreen = await _make_screen(d)
	for b: Button in _row_buttons(fresh):
		assert_bool(b.text.begins_with(badge)).is_false()


func test_sensitivity_proof_confirm_keeping_new_marks_breaks_ac2() -> void:
	assert_bool(_new_cleared_after_confirm(_deck_of(CampaignDeck.new(), ["card_11"] as Array[String], [] as Array[String]))).is_true()
	var mutant: CampaignDeck = _deck_of(_MutantDeckKeepsNew.new(), ["card_11"] as Array[String], [] as Array[String])
	assert_bool(_new_cleared_after_confirm(mutant)).is_false()


func test_ac3_maybe_dead_hint_triggers_with_synthetic_roster_and_does_not_block() -> void:
	# card_12 點名 3 號;合成名冊只有我方 1 號 -> 觸發。card_11 點名 1 號 -> 不觸發。
	var d: CampaignDeck = _deck(["card_12", "card_11"] as Array[String])
	var screen: DeckEditScreen = await _make_screen(d, null, _DUEL_ROSTER)
	var rows: Array[Button] = _row_buttons(screen)
	var tag: String = Loc.localize(&"deck.badge.maybe_dead")
	assert_bool(rows[0].text.contains(tag)).is_true()
	assert_bool(rows[1].text.contains(tag)).is_false()
	_focus_row(screen, 0)
	assert_str(screen.diagnostic_detail_text()).contains(Loc.localize(&"deck.detail.maybe_dead"))
	# 不阻擋移動與確認。
	rows[0].pressed.emit()
	assert_int(d.working_deck_ids().size()).is_equal(1)
	assert_bool(d.can_confirm_working()).is_true()


func test_ac3_maybe_dead_hint_absent_on_real_campaign_roster() -> void:
	CampaignProgress.reset_for_test()
	var d: CampaignDeck = _deck(["card_11", "card_12", "card_14", "card_17", "card_19"] as Array[String])
	var screen: DeckEditScreen = await _make_screen(d)
	assert_bool(screen._next_roster_known).is_true()
	var tag: String = Loc.localize(&"deck.badge.maybe_dead")
	for b: Button in _row_buttons(screen):
		assert_bool(b.text.contains(tag)).is_false()
	for i: int in _row_buttons(screen).size():
		_focus_row(screen, i)
		assert_str(screen.diagnostic_detail_text()).not_contains(Loc.localize(&"deck.detail.maybe_dead"))
