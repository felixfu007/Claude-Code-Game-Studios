# Story 012:開場/結尾頁面畫面 `StoryPagesScreen`(S-2)

> **Epic**: `production/epics/game-shell/EPIC.md`
> **Status**: Done-pending-visual(2026-12-04,協調者全套 2901 綠;合入 `e5dc816`/`c60b00c`;畫面待午休目視)
> (前一狀態,保留:**Status**: Ready(2026-12-04)—— 純新增檔,不碰既有程式碼檔。開工前提:story-011 已完成。🔴 「略過要不要確認面板」**待管理者裁決**,本單先照技術評估建議值(不要確認面板)做,見 AC4。)
> **Type**: UI + Integration
> **Estimate**: S~M(0.5~1 天,`lead-programmer` 粗估,未驗證)
> **建議擁有者**:`ui-programmer`(場景檔覆核歸 `godot-specialist`)
> **依據**:技術評估 `docs/reviews/opening-ending-tech-2026-12-04.md` 第 1.3、4、6 節(本單 = **S-2**);正文草稿 `design/narrative/opening-ending-draft-2026-12-04.md`(格式:黑底白字、每畫面 1~3 行)。

## Acceptance Criteria

- [ ] **AC1** 新增 `src/ui/shell/StoryPagesScreen.tscn` + `src/ui/shell/story_pages_screen.gd`。根節點 `Control`;黑底 `ColorRect`、置中自動換行正文 `Label`(白字)、說話者 `Label`(只有 `speaker = doll` 時顯示 `story.speaker.doll`,旁白頁隱藏)、右下「繼續」提示、「略過」按鈕。文字全部走 `Loc.localize()`,**場景檔與 `.gd` 不得有裸中文**(`i18n_source_discipline_test.gd` 會查)。
- [ ] **AC2** 注入:`sequence_id: String` 與 `pages_path_override: String`,比照既有 override 慣例 —— 只在 `instantiate()` 之後、`add_child()` 之前設定才生效(`technical-preferences.md` 第 5 點的實作坑)。頁面一律經 story-011 的 `StoryPagesScript` 取得,**不另寫解析**。
- [ ] **AC3** 推進:`battle_confirm` 動作(Enter / 數字鍵盤 Enter / Space / 手把 A)與**畫面任一處滑鼠左鍵**皆翻下一頁;最後一頁再推進 → 發 `story_finished`。**不得有只靠 hover 才能觸發的操作**(`technical-preferences.md` 平台要求)。
- [ ] **AC4** 略過:`battle_menu` 動作(M / 手把 Back)與可點的「略過」按鈕,皆直接發 `story_finished`。🔴 **待決(管理者)**:略過要不要確認面板。本單照技術評估建議**不做確認面板**;若裁決改為要,另開工單,不在本單擴充。
  ✅ **2026-12-04 已決(第 59 列):不要確認面板,直接略過。**
- [ ] **AC5** `story_finished` **只發一次**:正常翻完、略過、翻完後再按、略過後再按,任何組合都只發一次。各一條測試。
- [ ] **AC6** 🔴 **鍵盤 echo 必須自行過濾**(ADR-0005 硬性義務;引擎 `event_is_action()` 不過濾,已實測)。一條測試:送一個 `echo = true` 的 Enter 事件,頁碼不得前進。**思路比照** `support_conversation_screen.gd` 的 `_is_echo`,不複製其他行為差異。
- [ ] **AC7** 🔴 **「略過」按鈕必須向 `CursorStateHost` 註冊游標表面**,否則手把玩家到不了它;**並且**依本 epic 全域義務接 `tree_exited → unregister_surface`。表面類型用哪個 `CursorTypes.SurfaceType`(沿用 `DIALOGUE_CHOICE` 或其他)由實作者查 `src/ui/cursor/cursor_types.gd`(現有四值:`BOARD_TILE`、`RELATION_MINIMAP_NODE`、`CARD_SLOT`、`DIALOGUE_CHOICE`)與 `cursor_surface_registry.gd` 後寫明理由;**需要新增 enum 值即超出範圍,先問**。一條測試:畫面離樹後註冊表內不殘留本畫面。
- [ ] **AC8** 字級:呼叫既有 `SupportConversationScreen.dialogue_font_size()` 取得,**不複製算式**;字型沿用該畫面同一份(`LXGWWenKaiTC-Regular.ttf`)。⚠️ 該函式自身是「暫行規則,待目視」,本畫面繼承此狀態。
- [ ] **AC9** 整合測試直接 `instantiate()` 本畫面(不經路由),以 in-test 夾具或真實 `story_pages.txt` 驅動:翻完、略過、echo 不連翻、手把 A 推進、滑鼠左鍵推進。
- [ ] **AC10** 敏感度證明:至少 AC5(只發一次)、AC6(echo)各一個常駐 mutant,一次一個獨立執行、留原始輸出;交付前掃殘留注入標記。
- [ ] **AC11** 交付前全套走 `GODOT_BIN=<路徑> bash tools/build/run_tests_with_import.sh`,回報貼 `ENGINE EXIT` 與 `Overall Summary` 原始三行。

## 已查證的一件事(撰寫本單時讀原文)

新畫面不在 `MusicTrackTable` 裡時,`MusicPlayerHost.enter_scene(&"")` 的行為是**維持目前音樂、不報錯**(`src/ui/audio/music_player_host.gd` 的 `enter_scene`:`if scene_key == &"": # 未知場景:不改變目前音樂。 return`)。技術評估第 7 節 U-3/U-4 的音樂半邊因此已關閉。**開場/結尾要不要專屬配樂是設計題,不在本單。**

## 不在範圍

路由接線(story-013、014)、確認面板、逐字顯示、立繪/醫院定格圖、配樂、開窗目視(交管理者)。

## Affected Files

- 新檔:`src/ui/shell/StoryPagesScreen.tscn`、`src/ui/shell/story_pages_screen.gd`、`tests/integration/ui/shell/story_pages_screen_test.gd`

本單**不改任何既有檔**。超出此清單先問。

## 測試證據

`tests/integration/ui/shell/story_pages_screen_test.gd`(Integration,BLOCKING);畫面外觀:`production/qa/evidence/`(UI,ADVISORY,待管理者目視)。

## 依賴

story-011(S-1)。後續:story-013、story-014 依賴本單。
