## campfire story-009 後續:正式流程 [method SceneRouter.go_to_deck_edit] 必須把關係資料接進編牌組畫面。
extends GdUnitTestSuite


func before_test() -> void:
	CampaignProgress.reset_for_test()


func after_test() -> void:
	CampaignProgress.reset_for_test()


func test_router_injects_ledger_copy_into_deck_edit_screen() -> void:
	var original: Node = get_tree().current_scene
	var real: CampaignAffinityLedger = CampaignProgress.start_mission_affinity_ledger()
	real.append(AffinityTypes.Pair.C1_C3, 2.0, AffinityTypes.Source.SUPPORT_CONVERSATION)
	SceneRouter.go_to_deck_edit(get_tree())
	await get_tree().process_frame
	await get_tree().process_frame
	var screen: DeckEditScreen = get_tree().current_scene as DeckEditScreen
	assert_object(screen).is_not_null()
	assert_object(screen.ledger).append_failure_message("正式流程必須傳關係資料").is_not_null()
	assert_int(screen.ledger.records().size()).is_equal(1)
	assert_bool(screen.ledger == real).append_failure_message("傳進去的必須是複本").is_false()
	screen.queue_free()
	await get_tree().process_frame
	get_tree().current_scene = original
