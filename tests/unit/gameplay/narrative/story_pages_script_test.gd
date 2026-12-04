# StoryPagesScript(src/gameplay/narrative/story_pages_script.gd)的單元測試。
# Story:production/epics/game-shell/story-011-opening-sequence-data-and-player.md
#
# 🔴 甲類明文例外(.claude/rules/test-standards.md 2026-09-16 裁決):
# test_real_* 讀取已進版控的唯讀資料檔 assets/data/narrative/story_pages.txt,
# 並透過 Loc.localize() 讀取已匯入的 assets/data/locales/strings.csv 翻譯。
# AC4 判定方式:Loc.localize(key) 回傳值 != key 本身(is_missing 的反面,Loc 自己的缺字訊號)。
# ⚠️ 未包含窮盡性:本檔證明「資料檔每個 text_key 都查得到翻譯」,不證明正文與草稿逐字一致。
# 其餘測試一律用 in-test 字串夾具,不碰檔案系統。
#
# 敏感度證明:解析器是 static 純函式,沒有繼承鏈可覆寫、沒有類別可注入錯誤版本
# (test-standards.md A 類「證明不了」)。替代做法:
#  (1) AC3 每種壞格式各有一條測試,餵入「剛好壞一處」的輸入並斷言回空陣列;
#  (2) 交付時做過一次手動注入(把 speaker 合法判斷寫反 -> 指名測試變紅 -> 還原),
#      原始輸出記於交付回報。常駐測試無法重現手動注入。
extends GdUnitTestSuite

const REAL_PATH: String = "res://assets/data/narrative/story_pages.txt"
const GOOD: String = "opening,2,doll,k.b\nopening,1,,k.a\nending,1,,k.c\n"


func test_pages_sorted_by_seq_and_speaker_mapped() -> void:
	var pages: Array[Dictionary] = StoryPagesScript.pages_from_text(GOOD, "opening")
	assert_int(pages.size()).is_equal(2)
	assert_str(pages[0][StoryPagesScript.KEY_TEXT_KEY]).is_equal("k.a")
	assert_bool(pages[0][StoryPagesScript.KEY_SPEAKER] == StoryPagesScript.SPEAKER_NARRATOR).is_true()
	assert_str(pages[1][StoryPagesScript.KEY_TEXT_KEY]).is_equal("k.b")
	assert_bool(pages[1][StoryPagesScript.KEY_SPEAKER] == StoryPagesScript.SPEAKER_DOLL).is_true()


func test_comments_and_blank_lines_ignored() -> void:
	var pages: Array[Dictionary] = StoryPagesScript.pages_from_text("# c\n\nending,1,,k.c\n", "ending")
	assert_int(pages.size()).is_equal(1)


func test_reject_wrong_field_count() -> void:
	assert_int(StoryPagesScript.pages_from_text("opening,1,k.a\n", "opening").size()).is_equal(0)


func test_reject_non_integer_seq() -> void:
	assert_int(StoryPagesScript.pages_from_text("opening,x,,k.a\n", "opening").size()).is_equal(0)


func test_reject_duplicate_seq_within_sequence() -> void:
	assert_int(StoryPagesScript.pages_from_text("opening,1,,k.a\nopening,1,,k.b\n", "opening").size()).is_equal(0)


func test_same_seq_in_different_sequences_is_allowed() -> void:
	assert_int(StoryPagesScript.pages_from_text("opening,1,,k.a\nending,1,,k.b\n", "ending").size()).is_equal(1)


func test_reject_invalid_speaker() -> void:
	assert_int(StoryPagesScript.pages_from_text("opening,1,narrator,k.a\n", "opening").size()).is_equal(0)


func test_reject_empty_text_key() -> void:
	assert_int(StoryPagesScript.pages_from_text("opening,1,,\n", "opening").size()).is_equal(0)


func test_reject_unknown_sequence_id() -> void:
	assert_int(StoryPagesScript.pages_from_text(GOOD, "nope").size()).is_equal(0)


func test_real_file_has_opening_and_ending_and_all_keys_localized() -> void:
	for sequence_id: String in ["opening", "ending"]:
		var pages: Array[Dictionary] = StoryPagesScript.pages_from_file(REAL_PATH, sequence_id)
		assert_int(pages.size()).is_greater(0)
		for page: Dictionary in pages:
			var key: String = page[StoryPagesScript.KEY_TEXT_KEY]
			assert_bool(Loc.localize(StringName(key)) != key).append_failure_message(
				"text_key '%s' 在 strings.csv 查無翻譯" % key
			).is_true()


func test_real_file_page_counts_and_doll_pages() -> void:
	var opening: Array[Dictionary] = StoryPagesScript.pages_from_file(REAL_PATH, "opening")
	var ending: Array[Dictionary] = StoryPagesScript.pages_from_file(REAL_PATH, "ending")
	assert_int(opening.size()).is_equal(13)
	assert_int(ending.size()).is_equal(10)
	var dolls: int = 0
	for page: Dictionary in opening + ending:
		if page[StoryPagesScript.KEY_SPEAKER] == StoryPagesScript.SPEAKER_DOLL:
			dolls += 1
	# 裁決 57:人偶全作兩句(開場 O-10 + 結尾 E-05)。
	assert_int(dolls).is_equal(2)


func test_real_ui_and_speaker_strings_exist() -> void:
	for key: String in ["story.speaker.doll", "story.ui.next", "story.ui.skip"]:
		assert_bool(Loc.localize(StringName(key)) != key).is_true()
