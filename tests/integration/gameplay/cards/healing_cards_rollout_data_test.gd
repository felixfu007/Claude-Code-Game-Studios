# skill-card story-031 AC-1~4、7、8:補血卡上線的資料檢查(vs02~vs05 卡表/文字表、default_deck.txt)。
# production/epics/skill-card-system/story-031-healing-cards-rollout.md;規格 design/quick-specs/healing-cards-rollout.md
#
# 🔴 檔案讀取為已登記的甲類唯讀例外(.claude/rules/test-standards.md 例外 1:讀版控資料檔)。
# 不能用注入取代:要抓的就是「資料檔本身與規格不符」。⚠️ 自陳:不證明窮舉,只證明這幾個 id 的列。
#
# 敏感度證明(常駐):①把 card_14 effect 改 6 → AC-7 守線函式回 false(card_24=10 < 12)。
# 證明不了的:AC-1~4、8 為純資料比對(類 A′:無類別可注入錯誤版本),不蓋證明。
extends GdUnitTestSuite

const _DIR: String = "res://assets/data/cards/"
const _DECK_PATH: String = "res://assets/data/campfire/default_deck.txt"
const _LEVELS: Array[int] = [2, 3, 4, 5]
const _HEAL_IDS: Array[String] = ["card_23", "card_24", "card_25"]

## 規格第 1、3 節貼用列(原樣)。
const _ROWS: Dictionary = {
	"card_23": "card_23,HEAL,0,0,0,-1,-1,0,2,ONLY,PAIR,1,12,1,3,BASE",
	"card_24": "card_24,HEAL,0,0,0,-1,-1,0,4,ONLY,PAIR,1,10,3,2,BASE",
	"card_14": "card_14,HEAL,0,0,0,-1,-1,0,2,ONLY,NONE,0,5,-1,1,BASE",
	"card_25": "card_25,HEAL,0,0,0,-1,-1,0,2,ONLY,NONE,0,5,-1,1,BASE",
}


func _cards_path(n: int) -> String:
	return _DIR + "vs0%d_cards.txt" % n


func _text_path(n: int) -> String:
	return _DIR + "vs0%d_card_text.txt" % n


func _row_line(path: String, id: String) -> String:
	for raw: String in FileAccess.get_file_as_string(path).split("\n"):
		var line: String = raw.strip_edges()
		if line.begins_with(id + ","):
			return line
	return ""


func _by_id(n: int) -> Dictionary:
	var parsed: Variant = Card.cards_from_text(FileAccess.get_file_as_string(_cards_path(n)))
	assert_bool(parsed != null).append_failure_message("解析失敗 vs0%d" % n).is_true()
	var out: Dictionary = {}
	if parsed != null:
		for c: Card in (parsed as Array[Card]):
			out[c.id] = c
	return out


## AC-7 守線:兩張關係補血卡的回復量皆 >= 2 倍通用輸血。
func _guard_holds(c23_effect: int, c24_effect: int, c14_effect: int) -> bool:
	return c23_effect >= 2 * c14_effect and c24_effect >= 2 * c14_effect


# ---- AC-1 ----------------------------------------------------------------------

func test_heal_rollout_ac1_rows_match_spec_verbatim_in_every_level() -> void:
	for n: int in _LEVELS:
		for id: String in _ROWS:
			assert_str(_row_line(_cards_path(n), id)).append_failure_message(
				"vs0%d %s" % [n, id]).is_equal(_ROWS[id])
		var fields: PackedStringArray = _row_line(_cards_path(n), "card_25").split(",")
		assert_int(fields.size()).is_equal(16)


func test_heal_rollout_ac1_vs01_has_no_new_heal_cards() -> void:
	var parsed: Variant = Card.cards_from_text(FileAccess.get_file_as_string(_cards_path(1)))
	for c: Card in (parsed as Array[Card]):
		assert_bool(_HEAL_IDS.has(c.id)).is_false()


# ---- AC-2 ----------------------------------------------------------------------

func test_heal_rollout_ac2_text_rows_exist_render_clean_without_hardcoded_digits() -> void:
	for n: int in _LEVELS:
		var cards: Dictionary = _by_id(n)
		var faces: Dictionary[String, PackedStringArray] = CardText.faces_from_text(
			FileAccess.get_file_as_string(_text_path(n)))
		for id: String in ["card_14", "card_23", "card_24", "card_25"]:
			var tag: String = "vs0%d %s" % [n, id]
			assert_bool(faces.has(id)).append_failure_message(tag + " 缺文字列").is_true()
			if not faces.has(id):
				continue
			var name_text: String = faces[id][CardText.FACE_NAME]
			var raw: String = faces[id][CardText.FACE_EFFECT]
			assert_str(name_text).append_failure_message(tag + " 牌名").is_not_empty()
			var rendered: String = CardText.render(cards[id] as Card, raw)
			assert_bool(rendered.contains("{") or rendered.contains("}")).append_failure_message(
				tag + " 殘留記號: " + rendered).is_false()
			for ch: String in "0123456789":
				assert_bool(raw.contains(ch)).append_failure_message(tag + " 牌面寫死數字").is_false()


func test_heal_rollout_ac2_card_14_and_25_share_name_and_face() -> void:
	for n: int in _LEVELS:
		var faces: Dictionary[String, PackedStringArray] = CardText.faces_from_text(
			FileAccess.get_file_as_string(_text_path(n)))
		assert_array(faces["card_14"]).is_equal(faces["card_25"])


# ---- AC-3 ----------------------------------------------------------------------

func test_heal_rollout_ac3_default_deck_and_collection() -> void:
	var d: CampaignDeck = CampaignDeckDefaultsLoader.load_defaults()
	assert_object(d).is_not_null()
	var deck: Array[String] = d.working_deck_ids()
	assert_int(deck.size()).is_equal(12)
	for id: String in ["card_14", "card_25", "card_23"]:
		assert_bool(deck.has(id)).is_true()
	for id: String in ["card_15", "card_18", "card_24"]:
		assert_bool(deck.has(id)).is_false()
	assert_array(d.collection_ids()).is_equal(
		["card_19", "card_21", "card_24", "card_15", "card_18"])


# ---- AC-4 / AC-8 -----------------------------------------------------------------

func test_heal_rollout_ac4_card_14_and_25_identical_except_id_and_free() -> void:
	for n: int in _LEVELS:
		var a: PackedStringArray = _row_line(_cards_path(n), "card_14").split(",")
		var b: PackedStringArray = _row_line(_cards_path(n), "card_25").split(",")
		assert_int(a.size()).is_equal(16)
		a[0] = ""
		b[0] = ""
		assert_array(a).is_equal(b)
		var c: Card = _by_id(n)["card_14"]
		assert_int(c.cost_type).is_equal(Card.CostType.NONE)
		assert_int(c.cost_amount).is_equal(0)
		assert_int(c.effect_value).is_equal(5)
		assert_int(c.target_range).is_equal(1)


func test_heal_rollout_ac8_card_14_and_25_effect_equal() -> void:
	for n: int in _LEVELS:
		var cards: Dictionary = _by_id(n)
		assert_int((cards["card_14"] as Card).effect_value).is_equal((cards["card_25"] as Card).effect_value)


# ---- AC-7 守線 ---------------------------------------------------------------------

func test_heal_rollout_ac7_relation_heals_at_least_double_the_free_transfusion() -> void:
	for n: int in _LEVELS:
		var cards: Dictionary = _by_id(n)
		assert_bool(_guard_holds(
			(cards["card_23"] as Card).effect_value,
			(cards["card_24"] as Card).effect_value,
			(cards["card_14"] as Card).effect_value)).append_failure_message("vs0%d 守線破" % n).is_true()


func test_sensitivity_proof_heal_rollout_card_14_effect_six_breaks_guard() -> void:
	var cards: Dictionary = _by_id(2)
	assert_bool(_guard_holds(
		(cards["card_23"] as Card).effect_value,
		(cards["card_24"] as Card).effect_value,
		6)).is_false()
