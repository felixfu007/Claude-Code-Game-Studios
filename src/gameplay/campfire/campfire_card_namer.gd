## 營火卡牌名的【唯一】出處(campfire story-009 後續)。營火結果畫面、編牌組畫面、戰鬥手牌三處共用。
##
## 營火卡沒有牌名欄(不在卡表文字檔裡),牌名由「合作/競爭」模板鍵 + 兩位角色姓名組成。
## 「合作/競爭」從卡片 id 尾碼判讀(id 由營火畫面以 [code]camp_r%d_c%d_c%d_{care|question}[/code] 產生);
## 不加 Card 欄位 —— 營火卡只存在記憶體([CampaignDeck] 註冊表),不碰存檔格式。
## 無法判讀尾碼時才退回舊推論 delta_atk > 0 = 競爭。
class_name CampfireCardNamer
extends RefCounted

const ID_PREFIX: String = "camp_r"
const SUFFIX_CARE: String = "_care"
const SUFFIX_QUESTION: String = "_question"
const KEY_COOP: StringName = &"campfire.card.coop.name_format"
const KEY_RIVAL: StringName = &"campfire.card.rival.name_format"


static func is_camp_card(card: Card) -> bool:
	return card != null and card.id.begins_with(ID_PREFIX)


## 依動作組牌名;兩個角色編號低者在前。
static func name_for(is_care: bool, unit_a: int, unit_b: int) -> String:
	var lo: int = mini(unit_a, unit_b)
	var hi: int = maxi(unit_a, unit_b)
	var key: StringName = KEY_COOP if is_care else KEY_RIVAL
	return Loc.localize(key) % [Loc.character_name(lo), Loc.character_name(hi)]


## 營火卡的牌名;非營火卡(或 null)回 ""。
static func name_of(card: Card) -> String:
	if not is_camp_card(card):
		return ""
	var is_care: bool
	if card.id.ends_with(SUFFIX_CARE):
		is_care = true
	elif card.id.ends_with(SUFFIX_QUESTION):
		is_care = false
	else:
		is_care = card.delta_atk <= 0
	return name_for(is_care, card.named_unit_id, card.partner_unit_id)
