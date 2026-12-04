# Story 013:戰役完成後播結尾,再回標題(S-3)

> **Epic**: `production/epics/game-shell/EPIC.md`
> **Status**: Done-pending-visual(2026-12-04,協調者全套 2901 綠;合入 `e5dc816`/`c60b00c`;畫面待午休目視)
> (前一狀態,保留:**Status**: Not Started(2026-12-04)—— 依賴 story-011、story-012 完成。**本單沒有待管理者裁決的設計項**(結尾文字的待定項全在資料檔,不擋接線)。兩張前置完成後即可轉 Ready。)
> **Type**: Integration
> **Estimate**: S(0.5 天,`lead-programmer` 粗估,未驗證)
> **建議擁有者**:`ui-programmer`
> **依據**:技術評估 `docs/reviews/opening-ending-tech-2026-12-04.md` 第 2.1、2.2(第 3 點)、5、6 節(本單 = **S-3**);管理者裁決第 51 列(結尾完整沿用定稿)、第 54 列。

## 現況(撰寫本單時讀原文)

`src/ui/battle/battle_screen.gd` 的 `_on_result_display_finished()`:教學去向 → `if _retry_same_mission:` 重打 → `if not _proceed_to_next_mission: return_to_title_screen()` → `_proceed_after_victory()`。戰役完成時,`advance_result == CampaignProgress.AdvanceResult.CAMPAIGN_COMPLETE` 那個 `if` 內顯示「戰役完成」並 `CampaignProgress.reset_campaign()`。**目前沒有任何測試覆蓋「戰役完成 → 結果顯示完 → 回標題」這條路徑**(技術評估第 5 節)。

## Acceptance Criteria

- [ ] **AC1** `src/ui/shell/scene_router.gd` 新增 `STORY_PAGES_SCENE_PATH` 常數與 `go_to_story_pages(tree, sequence_id, next: Callable)`,比照既有 `go_to_support_conversation` 的 `configure` + `connect` 寫法;`story_finished` 接到 `next`。
- [ ] **AC2** 🔴 `battle_screen.gd` 新增一個「剛打完最後一場」旗標,在 `CAMPAIGN_COMPLETE` 的同一個 `if` 內設為真。**與 `_retry_same_mission`、`_proceed_to_next_mission` 並列、互斥,不得併入 `_proceed_to_next_mission`**(該檔註解明文:後者語意是「勝利且非最後一場」)。
- [ ] **AC3** `_on_result_display_finished()` 在 `if not _proceed_to_next_mission:` **之前**加一個分支:旗標為真 → `SceneRouter.go_to_story_pages(tree, "ending", <回標題>)`。結尾翻完或略過 → 標題畫面。
- [ ] **AC4** 🔴 **改動限定為「一個旗標 + 一個分支」**。`battle_screen.gd` 是全專案最大的檔案,**不順手整理、不改其他分支**。回報附該檔 diff。
- [ ] **AC5** 新增測試覆蓋完整路徑:戰役最後一場勝利 → 結果顯示完 → 進 `StoryPagesScreen`(sequence = `ending`)→ 翻完 → `current_scene` 為 `TitleScreen`。另一條:略過 → 同樣回標題。
- [ ] **AC6** 負向測試:**非最後一場勝利**(→ 營火)與**戰役戰敗**(→ 重打同一場 / 戰敗回營火,campfire story-015 的兩條路)**都不進結尾**。
- [ ] **AC7** 敏感度證明:拿掉 AC3 的分支 → AC5 測試變紅;把旗標改成在非最後一場也設 → AC6 測試變紅。各一次獨立執行、留原始輸出;交付前掃殘留注入標記。
- [ ] **AC8** 既有 `_on_result_display_finished()` 呼叫者的測試(`campfire_in_campaign_flow_test`、`support_conversation_transition_flow_test`、`support_conversation_write_after_playback_test`、`campaign_defeat_retry_same_mission_test`、`campaign_support_conversation_carryover_test`、`tutorial_sequence_test`)**全部不改仍綠**。若有任一需要改,停下來回報,不自行改斷言。
- [ ] **AC9** 交付前全套走 `GODOT_BIN=<路徑> bash tools/build/run_tests_with_import.sh`,回報貼 `ENGINE EXIT` 與 `Overall Summary` 原始三行(2026-10-12 裁決:直接改既有程式碼檔的硬性義務;協調者自行重跑複驗)。

## 已知、接受的行為(不是缺陷)

`reset_campaign()` 在結果顯示時就已執行。所以結尾若被略過或中途關掉遊戲,**結尾不會補播**,下次看到的是新戰役。技術評估判為可接受(第 7 節 U-6,屬設計判斷);**若管理者日後要補播,是新的裁決**。

## 不在範圍

開場(story-014)、其他結局分支(草稿第五節第 8 條:結尾只寫了全員存活這一條)、醫院定格圖。

## Affected Files(可直接改,2026-10-12 裁決範圍)

- 既有:`src/ui/shell/scene_router.gd`(只加 AC1)、`src/ui/battle/battle_screen.gd`(只加 AC2、AC3)
- 新檔:`tests/integration/ui/shell/campaign_ending_story_pages_test.gd`

超出此清單先問。

## 測試證據

`tests/integration/ui/shell/campaign_ending_story_pages_test.gd`(Integration,BLOCKING)

## 依賴

story-011、story-012。與 story-014 彼此獨立,可平行。
