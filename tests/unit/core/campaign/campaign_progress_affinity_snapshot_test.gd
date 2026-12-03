## campfire story-009 後續:[method CampaignProgress.affinity_snapshot] 唯讀入口。
extends GdUnitTestSuite


func before_test() -> void:
	CampaignProgress.reset_for_test()


func after_test() -> void:
	CampaignProgress.reset_for_test()


func test_snapshot_has_same_records_as_real_ledger() -> void:
	var real: CampaignAffinityLedger = CampaignProgress.start_mission_affinity_ledger()
	real.append(AffinityTypes.Pair.C1_C3, 2.0, AffinityTypes.Source.SUPPORT_CONVERSATION)
	var snap: CampaignAffinityLedger = CampaignProgress.affinity_snapshot()
	assert_int(snap.records().size()).is_equal(1)
	assert_int(snap.records()[0].pair).is_equal(AffinityTypes.Pair.C1_C3)
	assert_float(snap.records()[0].m).is_equal(2.0)


func test_mutating_snapshot_does_not_touch_real_ledger() -> void:
	var real: CampaignAffinityLedger = CampaignProgress.start_mission_affinity_ledger()
	real.append(AffinityTypes.Pair.C1_C3, 2.0, AffinityTypes.Source.SUPPORT_CONVERSATION)
	var snap: CampaignAffinityLedger = CampaignProgress.affinity_snapshot()
	snap.records()[0].m = 99.0
	snap.append(AffinityTypes.Pair.C2_C3, 1.0, AffinityTypes.Source.STORY_EVENT)
	snap.clear()
	assert_int(real.records().size()).is_equal(1)
	assert_float(real.records()[0].m).is_equal(2.0)
	snap = CampaignProgress.affinity_snapshot()
	snap.records()[0].m = 99.0
	assert_float(real.records()[0].m).append_failure_message("Entry 物件不得與內部共用").is_equal(2.0)


func test_snapshot_has_no_begin_mission_side_effect() -> void:
	var real: CampaignAffinityLedger = CampaignProgress.start_mission_affinity_ledger()
	real.append(AffinityTypes.Pair.C1_C3, 2.0, AffinityTypes.Source.SUPPORT_CONVERSATION)
	CampaignProgress.affinity_snapshot()
	# 若 snapshot 偷偷 begin_mission,基準點會移到 1,下面的回滾就截不掉那筆(剩 1)。
	real.rollback_current_mission()
	assert_int(real.records().size()).append_failure_message("snapshot 不得呼叫 begin_mission").is_equal(0)
