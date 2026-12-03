## campfire story-009 後續:營火卡取名的唯一出處 [CampfireCardNamer]。
## 🔴 本檔要證明的假設:合作/競爭由卡片 id 尾碼決定,【不是】由 delta_atk 推論 ——
## base_value = 0 時質問卡 delta_atk 也是 0,舊推論會把它叫成「默契」。
extends GdUnitTestSuite


func _card(id: String, atk: int, def: int) -> Card:
	return Card.new_camp_pair_card(id, atk, def, 2, 1, 3, 1, 1, 0)


func test_care_suffix_gives_coop_name() -> void:
	var name: String = CampfireCardNamer.name_of(_card("camp_r1_c1_c3_care", 0, 2))
	assert_str(name).is_equal(CampfireCardNamer.name_for(true, 1, 3))
	assert_str(name).contains("默契")


func test_question_suffix_gives_rival_name_even_when_delta_atk_is_zero() -> void:
	var name: String = CampfireCardNamer.name_of(_card("camp_r1_c1_c3_question", 0, 0))
	assert_str(name).is_equal(CampfireCardNamer.name_for(false, 1, 3))
	assert_str(name).contains("較勁")


func test_unit_order_is_low_first() -> void:
	assert_str(CampfireCardNamer.name_for(true, 3, 1)).is_equal(CampfireCardNamer.name_for(true, 1, 3))


func test_unknown_suffix_falls_back_to_delta_atk() -> void:
	assert_str(CampfireCardNamer.name_of(_card("camp_r1_x", 2, 0))).contains("較勁")
	assert_str(CampfireCardNamer.name_of(_card("camp_r1_x", 0, 2))).contains("默契")


func test_non_camp_card_and_null_give_empty() -> void:
	assert_str(CampfireCardNamer.name_of(_card("vs02_001", 0, 2))).is_empty()
	assert_str(CampfireCardNamer.name_of(null)).is_empty()


func test_battle_hand_face_name_uses_namer_for_camp_card_and_table_for_others() -> void:
	var battle: BattleScreen = auto_free(BattleScreen.new())
	var camp: Card = _card("camp_r1_c1_c3_question", 0, 0)
	assert_str(battle._card_face_name(camp)).is_equal(CampfireCardNamer.name_of(camp))
	assert_str(battle._card_face_name(camp)).is_not_empty()
	assert_str(battle._card_face_name(_card("vs02_unknown", 0, 2))).is_empty()
