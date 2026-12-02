## CampfireWritePort.pair_chosen / pair_chosen_pair 的單元測試
## (管理者 2026-12-02 裁決第 6 題:「本輪選過哪組」只有 port 一份資料)。
## 檔案存取:無。
extends GdUnitTestSuite

const _C := AffinityTypes.Character
const _KNOB_TEXT: String = "m,0.5\ncamp_actions_per_round,3\n"


func _port() -> CampfireWritePort:
	var knobs: CampfireKnobs = CampfireKnobs.from_text(_KNOB_TEXT)
	assert_object(knobs).is_not_null()
	var port: CampfireWritePort = CampfireWritePort.new(CampaignAffinityLedger.new(), knobs)
	port.begin_round()
	return port


func test_unchosen_pair_is_false() -> void:
	assert_bool(_port().pair_chosen(_C.CHARACTER_1, _C.CHARACTER_2)).is_false()


func test_chosen_pair_is_true_in_either_order() -> void:
	var port: CampfireWritePort = _port()
	port.confirm(_C.CHARACTER_1, _C.CHARACTER_2, CampfireWritePort.Action.CARE)
	assert_bool(port.pair_chosen(_C.CHARACTER_1, _C.CHARACTER_2)).is_true()
	assert_bool(port.pair_chosen(_C.CHARACTER_2, _C.CHARACTER_1)).is_true()
	assert_bool(port.pair_chosen_pair(AffinityTypes.pair_of(_C.CHARACTER_1, _C.CHARACTER_2))).is_true()
	assert_bool(port.pair_chosen(_C.CHARACTER_1, _C.CHARACTER_3)).is_false()


func test_rejected_confirm_does_not_mark_pair() -> void:
	var port: CampfireWritePort = _port()
	port.confirm(_C.CHARACTER_1, _C.CHARACTER_2, CampfireWritePort.Action.CARE)
	port.confirm(_C.CHARACTER_1, _C.CHARACTER_3, CampfireWritePort.Action.CARE)
	port.confirm(_C.CHARACTER_1, _C.CHARACTER_4, CampfireWritePort.Action.CARE)
	var r: CampfireWritePort.Rejection = port.confirm(_C.CHARACTER_1, _C.CHARACTER_5, CampfireWritePort.Action.CARE)
	assert_int(r).is_equal(CampfireWritePort.Rejection.NO_ACTIONS_LEFT)
	assert_bool(port.pair_chosen(_C.CHARACTER_1, _C.CHARACTER_5)).is_false()


func test_begin_round_clears() -> void:
	var port: CampfireWritePort = _port()
	port.confirm(_C.CHARACTER_1, _C.CHARACTER_2, CampfireWritePort.Action.CARE)
	port.begin_round()
	assert_bool(port.pair_chosen(_C.CHARACTER_1, _C.CHARACTER_2)).is_false()


func test_same_or_invalid_character_is_false() -> void:
	var port: CampfireWritePort = _port()
	assert_bool(port.pair_chosen(_C.CHARACTER_1, _C.CHARACTER_1)).is_false()
	assert_bool(port.pair_chosen(99 as AffinityTypes.Character, _C.CHARACTER_1)).is_false()
