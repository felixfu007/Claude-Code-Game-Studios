# Story 014:新遊戲先播開場,再進教學(S-4)

> **Epic**: `production/epics/game-shell/EPIC.md`
> **Status**: Done-pending-visual(2026-12-04,協調者全套 2901 綠;合入 `e5dc816`/`c60b00c`;畫面待午休目視)
> (前一狀態,保留:**Status**: Ready(2026-12-04,待 011、012 完成)—— 「略過教學要不要看開場」已決:要播(`rulings-2026-12-03.md` 第 58 列)。)
> (原狀態,保留:**Status**: Blocked(2026-12-04)—— ①依賴 story-011、story-012 完成;②🔴 **待管理者裁決**:玩家按「略過教學」時還要不要看開場(見 AC3)。「新遊戲」路徑本身不受該題影響,但兩條路徑同屬本單、同改一個檔,拆開會讓 `title_screen.gd` 被改兩次,故整張等裁決。)
> **Type**: Integration
> **Estimate**: S(0.5 天,`lead-programmer` 粗估,未驗證)
> **建議擁有者**:`ui-programmer`
> **依據**:技術評估 `docs/reviews/opening-ending-tech-2026-12-04.md` 第 2.1、2.2(第 1、2 點)、2.3、5、6 節(本單 = **S-4**)。

## 現況(撰寫本單時讀原文 `src/ui/shell/title_screen.gd`)

- 「新遊戲」`new_game()` → `_request_restart(_start_fresh_campaign)` → `_start_fresh_campaign()`:`CampaignProgress.reset_campaign()` + `start_tutorial()` → `TutorialProgress.begin()` + `SceneRouter.enter_tutorial_battle()`
- 「略過教學」`skip_tutorial()` → `_start_fresh_campaign_skipping_tutorial()`:`reset_campaign()` + `start_battle()` → `SceneRouter.enter_battle()`
- 「繼續」`continue_game()` → `SceneRouter.enter_battle()`

## Acceptance Criteria

- [ ] **AC1** 🔴 **開場掛在標題的新遊戲入口,不得掛在 `SceneRouter.enter_battle()` / `enter_tutorial_battle()`**。理由:重打、繼續、營火後下一場、教學戰敗重打全部經過 `enter_battle()` / `enter_tutorial_battle()`,掛在那裡就會**每次重打都重播開場**(技術評估第 2.3 節)。特別**不得**放進 `enter_battle()` 的第一場分支 —— 那裡已有 `CampfireHintState.reset()` 的先例很容易照抄,但第 1 場重打也會走到它。
- [ ] **AC2** 「新遊戲」路徑:在 `_start_fresh_campaign()`(或由它呼叫的新函式)改為 `reset_campaign()` → `SceneRouter.go_to_story_pages(tree, "opening", <進教學>)`;播畢/略過後才 `TutorialProgress.begin()` + `enter_tutorial_battle()`。🔴 **不改 `start_tutorial()` 本身的行為** —— `title_screen_continue_new_game_test.gd` 以 mutant 直接呼叫它,改它會讓既有測試改進開場畫面(技術評估第 5 節)。
- [ ] **AC3** 🔴 **待決(管理者)**:「略過教學」路徑要不要播開場。技術評估建議**要播**(開場是世界觀,不是教學)。裁決前本單不開工;裁決後依結果:要 → 同 AC2 寫法,播畢 `start_battle()`;不要 → 本路徑不動,並加一條測試釘住「略過教學不經開場」。
  ✅ **2026-12-04 已決(第 58 列):要播。**
- [ ] **AC4** 正向測試:新遊戲 → `current_scene` 為 `StoryPagesScreen`(sequence = `opening`)→ 翻完 → 教學第 1 場;略過開場 → 同樣進教學第 1 場。
- [ ] **AC5** 🔴 **負向測試(必備)**,以下每條都斷言**不經過** `StoryPagesScreen`:①「繼續」;②戰役戰敗重打同一場(`_retry_same_mission`);③戰敗回營火再進下一場(campfire story-015);④營火 → 牌組編輯 → 下一場;⑤教學戰敗重打;⑥教學第 4 場勝利 → 戰役第 1 場。
- [ ] **AC6** 敏感度證明:把開場改掛到 `SceneRouter.enter_battle()` → AC5 的②必須變紅(這正是 AC1 要防的錯)。一次獨立執行、留原始輸出;交付前掃殘留注入標記。
- [ ] **AC7** 既有標題相關測試(`title_screen_continue_new_game_test`、`title_screen_scene_switch_test`、`tutorial_sequence_test`、`title_screen_game_name_test`)全部不改仍綠;若有任一需要改,逐一列在回報並說明原因,**不得只改斷言讓它變綠**。
- [ ] **AC8** 交付前全套走 `GODOT_BIN=<路徑> bash tools/build/run_tests_with_import.sh`,回報貼 `ENGINE EXIT` 與 `Overall Summary` 原始三行(2026-10-12 裁決;協調者自行重跑複驗)。

## 未查證(交給實作者)

`TutorialProgress.begin()` 延到開場播畢之後,是為了「中途關遊戲不留下『教學已開始』的假狀態」—— 這是技術評估的推論(第 7 節 U-5),`TutorialProgress` 是否跨啟動持久化**未讀**。實作者查證並寫明。

## 不在範圍

結尾(story-013)、「已看過開場」的記憶(無存檔系統)、開場頁內容(story-011 的資料)。

## Affected Files(可直接改,2026-10-12 裁決範圍)

- 既有:`src/ui/shell/title_screen.gd`(只動 `_start_fresh_campaign()`、`_start_fresh_campaign_skipping_tutorial()` 兩條新遊戲路徑;可新增私有函式)
- 新檔:`tests/integration/ui/shell/title_opening_story_pages_test.gd`

`scene_router.gd` 的 `go_to_story_pages()` 由 story-013 新增;**若本單先於 013 開工**,本單可新增同一函式,但兩單不得各寫一份 —— 派工時由協調者指定誰寫。超出此清單先問。

## 測試證據

`tests/integration/ui/shell/title_opening_story_pages_test.gd`(Integration,BLOCKING)

## 依賴

story-011、story-012、管理者裁決(AC3)。與 story-013 彼此獨立,可平行。
