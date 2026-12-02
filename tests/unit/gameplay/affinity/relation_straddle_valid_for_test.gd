## AffinityRelation.straddle_valid_for(pool, own, others, k) 的單元測試
## (管理者 2026-12-02 裁決第 6 題:騎牆聚合規則戰鬥側與營火側共用一份)。
## 檔案存取:無(記憶體內 AffinityDataPool)。
## 另見:兩個消費者各自的既有測試(戰鬥側 lone_guard / relation_state_display,營火側 campfire_screen_test)。
extends GdUnitTestSuite

const _C := AffinityTypes.Character
const _BAND: float = 0.3


func _pool_with(pairs: Array, m: float) -> AffinityDataPool:
	var pool: AffinityDataPool = AffinityDataPool.new()
	for p: Array in pairs:
		var pair: AffinityTypes.Pair = AffinityTypes.pair_of(p[0], p[1])
		var rejection: AffinityDataPool.WriteRejection = pool.append_record(pair, m, AffinityTypes.Source.STORY_EVENT)
		if rejection != AffinityDataPool.WriteRejection.NONE:
			fail("fixture append_record rejected: %d" % rejection)
	return pool


func _others(list: Array) -> Array[AffinityTypes.Character]:
	var result: Array[AffinityTypes.Character] = []
	for c: int in list:
		result.append(c as AffinityTypes.Character)
	return result


func _four() -> Array[AffinityTypes.Character]:
	return _others([_C.CHARACTER_1, _C.CHARACTER_2, _C.CHARACTER_3, _C.CHARACTER_4])


func test_empty_pool_is_valid() -> void:
	var pool: AffinityDataPool = AffinityDataPool.new()
	assert_bool(AffinityRelation.straddle_valid_for(pool, _C.CHARACTER_5, _four(), _BAND)).is_true()


func test_empty_others_is_valid_even_with_relations() -> void:
	var pool: AffinityDataPool = _pool_with([[_C.CHARACTER_5, _C.CHARACTER_1]], 5.0)
	assert_bool(AffinityRelation.straddle_valid_for(pool, _C.CHARACTER_5, _others([]), _BAND)).is_true()


func test_one_positive_pair_invalidates() -> void:
	var pool: AffinityDataPool = _pool_with([[_C.CHARACTER_5, _C.CHARACTER_3]], 5.0)
	assert_bool(AffinityRelation.straddle_valid_for(pool, _C.CHARACTER_5, _four(), _BAND)).is_false()


func test_one_negative_pair_invalidates() -> void:
	var pool: AffinityDataPool = _pool_with([[_C.CHARACTER_5, _C.CHARACTER_2]], -5.0)
	assert_bool(AffinityRelation.straddle_valid_for(pool, _C.CHARACTER_5, _four(), _BAND)).is_false()


func test_relation_with_someone_not_in_others_is_ignored() -> void:
	var pool: AffinityDataPool = _pool_with([[_C.CHARACTER_5, _C.CHARACTER_4]], 5.0)
	var without_four: Array[AffinityTypes.Character] = _others([_C.CHARACTER_1, _C.CHARACTER_2, _C.CHARACTER_3])
	assert_bool(AffinityRelation.straddle_valid_for(pool, _C.CHARACTER_5, without_four, _BAND)).is_true()


func test_relation_between_other_two_is_ignored() -> void:
	var pool: AffinityDataPool = _pool_with([[_C.CHARACTER_1, _C.CHARACTER_2]], 5.0)
	assert_bool(AffinityRelation.straddle_valid_for(pool, _C.CHARACTER_5, _four(), _BAND)).is_true()


func test_value_inside_wide_neutral_band_is_valid() -> void:
	var pool: AffinityDataPool = _pool_with([[_C.CHARACTER_5, _C.CHARACTER_1]], 1.0)
	assert_bool(AffinityRelation.straddle_valid_for(pool, _C.CHARACTER_5, _four(), 1000.0)).is_true()


func test_agrees_with_state_of_for_every_single_pair() -> void:
	for c: int in [_C.CHARACTER_1, _C.CHARACTER_2, _C.CHARACTER_3, _C.CHARACTER_4]:
		for m: float in [5.0, -5.0, 0.0]:
			var pool: AffinityDataPool = _pool_with([[_C.CHARACTER_5, c]], m) if m != 0.0 else AffinityDataPool.new()
			var expected: bool = AffinityRelation.state_of(
				pool, AffinityTypes.pair_of(_C.CHARACTER_5, c), _BAND
			) == AffinityRelation.RelationState.NONE
			assert_bool(AffinityRelation.straddle_valid_for(pool, _C.CHARACTER_5, _four(), _BAND)).is_equal(expected)
