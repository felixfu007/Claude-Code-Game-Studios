# Story 007:營火畫面 —— 選兩人、關心/質問、寫入前看見後果

> **Epic**: `production/epics/campfire/EPIC.md`
> **Status**: 程式完成,待 AC9 人眼(2026-12-02 `bb88c49`;後續 `95fb334` 騎牆判斷與「本輪已選組」改共用)(原狀態:Ready(2026-11-23 依賴 001/002/003 已提交)—— 已被 2026-12-02 取代。)
> 📌 **2026-12-02 交付紀錄**:`bb88c49` 協調者全套 `ENGINE EXIT = 0` / `2764 test cases | 0 failures` / `(261/261)`(協調者 mutant「不記錄本輪已做組」→ `test_campfire_used_pair_is_disabled_with_reason_and_cannot_be_picked` 紅,已還原);`95fb334` 協調者全套 `ENGINE EXIT = 0` / `2777 test cases | 0 failures` / `(263/263)`。**AC9 人眼未做**,順延 2026-12-03 午休。文案為占位(+38 列),正式文案由 story-010 替換。
> 📌 **2026-12-02 加註 —— 營火卡 id 規則**(實作定案,`src/ui/campfire/campfire_screen.gd` 的 `CARD_ID_FORMAT`):`camp_r{場次}_c{低}_c{高}_{care|question}`。`{場次}` 取 `CampaignProgress.current_mission()`;同場同組不重複 → id 唯一;回營火退回後可重用。
> 📌 **2026-12-02 加註 —— 騎牆與「本輪已選組」只留一份**(裁決紀錄 `docs/reviews/campfire-rulings-2026-12-02.md` 第 6 列,逐字「騎牆與「本輪做過哪組」都改成共用（推薦）」;`95fb334`):騎牆判斷呼叫 `AffinityRelation.straddle_valid_for()`(戰鬥側 `AffinityPhiProvider.straddle_valid` 同樣呼叫它);「本輪做過哪組」改問 `CampfireWritePort.pair_chosen()` / `pair_chosen_pair()`,畫面不再自記。登記表見 `docs/registry/architecture.yaml` 的 `affinity_relation_state_single_judgment`。
> ⚠️ **已知登記(未修)**:①「關係不變」說明句的重設掛在 `SceneRouter.enter_battle`「進第 1 場」時,而非「新遊戲」的重置入口(實作者未動範圍外 `campaign_progress.gd`)。副作用未驗證:第 1 場「直接重打」是否也會重設,本次未查。②徽記 `◆○▼` 在 Cubic_11 字型有無字形未驗(併 AC9 人眼)。
> (2026-11-23 收工前狀態:Blocked —— 依賴 **story-001、002、003**(皆未 Done)。UX 規格已交(`design/ux/campfire-screen.md`,草稿),其第 7 節七題已全部由管理者裁決解除;**但規格本文尚未依裁決改**(最小視窗、同組重複),見 EPIC「須另請示的文件改動」—— 本單以裁決為準。)
> (原狀態:Blocked —— 卡在 `ux-designer`:**營火畫面規格不存在**(2026-11-20 `ls design/ux/` 實查無此檔)。)
> **Type**: UI
> **Estimate**: M(1.5~2 估計天,粗估未驗證;排程 F2 1.5~2 + N6 0.5~1 合併後應有重疊)
> **依據**:`design/ux/campfire-screen.md`(2026-11-20 `ux-designer`,草稿未核准);v1.0 規格 6.3 第 (1)、(4) 項、6.1;三態玩家用詞「好感/冷淡/敵意」;`technical-preferences.md` 平台規則;管理者 2026-11-20 裁決第 3、6、7、8 題(`docs/reviews/campfire-rulings-2026-11-20.md`)。
> 🔴 **2026-12-02 加註 —— 範圍擴大(管理者 2026-11-23 收工後約 16:55 裁決,逐字「併進「真正的營火畫面」工單（推薦）」)**:營火產出的卡要經 `CampaignDeck.add_new_card()` 放進牌組/收藏區並登記執行期 `Card`。此接線在 story-005 `3711791` 之後**仍無正式呼叫端**,本單負責接上。見下方「規則摘要」末條、AC11~AC12、Affected Files。
> 📌 **2026-12-02 加註 —— 最小視窗 1280×720 的適用範圍**(同批裁決逐字「只管營火與編牌組（推薦）」):1280×720 **只適用本畫面與牌組編輯畫面**;全遊戲最小視窗仍為 960×540(`design/art/screen-architecture.md` 不改)。

## UX 規格第 7 節七題的裁決(2026-11-23 producer 對照)

| UX 7 # | 題目 | 裁決 | 出處 |
|---|---|---|---|
| 1 | 最小視窗 | **1280×720**;960×540 擠/裁切標為已知 | 11-20 第 7 題 |
| 2 | 一輪幾次、可否一次都不做就離開 | 每輪 3 次;**可以一次都不做就離開,離開時提醒一句** | 11-20 第 3、8 題 |
| 3 | 「關係不變」的困惑 | **丙**:只顯示三態,**第一次出現「關係不變」時加一句說明** | 11-20 第 6 題 |
| 4 | 確認前預告卡強度 | **不預告**,結果層揭曉 | 11-20 第 8 題 |
| 5 | 騎牆恢復要不要預告 | **只預告「失去」** | 11-20 第 8 題 |
| 6 | 麥子健預告加強阻擋 | 維持一行字,不加二次確認 | 11-20 第 8 題(照專家推薦) |
| 7 | 同一組本輪能否重複 | **不能**(同一輪同一組不重複)—— UX 規格第 3 節的暫行「允許、顯示已做 N 次」**作廢** | 11-20 第 3 題 |

## 規則摘要

- 選兩名角色(10 組任一)→ 選關心/質問 → **寫入前**顯示當前關係與寫入後預期關係(呼叫 `AffinityRelation.state_of()` 對預覽池算,**不得另寫判斷**)→ 確認 → 呼叫 002 寫入、003 產卡 → 結果層顯示產出的卡(強度此時才顯示)。
- 本輪已選過的組:在選人清單中停用並寫明原因(不只靠顏色);次數用完 → 只剩「前往編輯牌組」(下一步實際是支援對話或編牌組,由 006 的路由決定)。
- 麥子健四組全冷淡、且本次寫入會讓其中一組跨出冷淡區 → 確認前顯示「麥子健將失去騎牆」;恢復不預告。
- 本次遊玩**第一次**出現「關係不變」→ 附一句說明(文案在 010);之後只顯示「關係不變」。
- 離開時若本輪一次都沒做 → 確認框多一句提醒(UX 2.5)。
- 字級一律呼叫 `HudLayout`/`WorldLayout`;**最小視窗 1280×720**,960×540 下擠或裁切屬已知、不當 bug。(此 1280×720 只管本畫面與編牌組,不是全遊戲,見檔頭 2026-12-02 加註。)
- 🆕(2026-12-02 依 11-23 收工後裁決加入)**產卡入帳**:003 產出的 `Card` 必須立刻以 `CampaignDeck.add_new_card(card_id, card)` 入帳 —— 牌組取自 `CampaignProgress.deck()`(`src/core/campaign/campaign_progress.gd`),類別本體在 `src/gameplay/campaign/campaign_deck.gd`。入帳規則由 `CampaignDeck` 決定、畫面不自行判斷:已確認牌組未滿上限 → 自動入組並標「新」;已滿 → 留收藏區。`add_new_card` 回 `false`(id 已擁有)時**不得靜默吞掉**,須 `push_error` 並在結果層顯示失敗,不得假裝產卡成功。

## Acceptance Criteria

- [ ] **AC1** 寫入前預覽的「寫入後關係」與實際寫入後 `state_of` 一致(對 10 組 × 2 動作逐一斷言,以真實營火場景檔載入)。
- [ ] **AC2** 騎牆提示:會使麥子健失去騎牆時顯示,不會時不顯示(兩側各一條)。
- [ ] **AC3** 全流程可只用手把完成、可只用滑鼠完成(互動測試)。
- [ ] **AC4** 關係三態除顏色外另有文字或形狀區分(依 UX 規格)。
- [ ] **AC5** 本輪做過的組在清單中停用;嘗試選它不會進到確認。
- [ ] **AC6** 「關係不變」說明句:本次遊玩第一次出現時顯示,第二次不顯示;「新遊戲」後再次第一次時重新顯示(若「本次遊玩」的範圍需要釐清,停下問 `ux-designer`)。
- [ ] **AC7** 確認前畫面上不出現產出卡的強度數字;結果層出現。
- [ ] **AC8** 一次都沒做就離開:確認框含提醒句;做過至少一次則無。
- [ ] **AC9** 人眼:截圖依 coding-standards 截圖分類執行,**1280×720 與 1920×1080** 各一組,管理者或 `art-director` 確認。
- [ ] **AC10** 敏感度證明(常駐 `test_sensitivity_proof_*`,一個 mutant 一次獨立執行):①預覽讀寫入前的值 → AC1 紅 ②騎牆提示條件反置 → AC2 紅 ③說明句每次都顯示 → AC6 紅。交付前掃殘留注入標記。
- [ ] **AC11**(2026-12-02 新增)確認一次營火動作後:產出卡的 id 出現在 `CampaignProgress.deck()` 的牌組或收藏區,且 `registered_card(id)` 回傳的就是結果層顯示的那張 `Card`(同一實例);牌組未滿 → 在牌組且標「新」,已滿 → 在收藏區(兩側各一條,以真實營火場景檔載入)。
- [ ] **AC12**(2026-12-02 新增)接續 AC11,同一戰役進下一場時,該營火卡經 story-005 的 `CampaignCardResolver` 解析成功、出現在牌庫(整合測試;可與 011 共用夾具,但本單必須至少有一條)。
- [ ] **AC10 追加 mutant ④**(2026-12-02):拿掉 `add_new_card` 呼叫 → AC11 紅。
- [ ] 交付前全套 `GODOT_BIN=<路徑> bash tools/build/run_tests_with_import.sh`,回報貼 `ENGINE EXIT` 與 `Overall Summary` 原始三行。

## Affected Files

- 新檔:`src/ui/campfire/`(場景 `.tscn` + 腳本)、新測試;`assets/data/locales/strings.csv` 新增鍵(既有檔,**只追加列**,依派工單範圍)。
- 向 `CursorStateHost` 註冊的表面必須接 `tree_exited → unregister_surface`(UX 規格第 3 節)。
- 🆕(2026-12-02)產卡入帳只需**呼叫** `src/gameplay/campaign/campaign_deck.gd` 既有的 `add_new_card()`,預期**不改**該檔;若實作者發現必須改它(例:營火卡 id 的命名規則需要它配合),**停下回報**,屬範圍外。
  ✅ **2026-12-02 實測**:本單部分未改 `campaign_deck.gd`;卡 id 規則由畫面端決定(見檔頭加註),未需它配合。(同一提交 `bb88c49` 裡 `campaign_deck.gd` 的改動是 story-008 後續的「能否確認」查詢,不屬本單。)
- 📌 **2026-12-02 加註 —— 範圍外檔已獲管理者准改**:`src/ui/shell/scene_router.gd`(營火步驟改載正式 `CampfireScreen`;裁決紀錄第 3 列逐字「兩張都准改場景切換（推薦）」);共用重構 `95fb334` 另改 `src/gameplay/affinity/affinity_relation.gd`、`affinity_phi_provider.gd`、`src/gameplay/campfire/campfire_write_port.gd`(第 6 列)。
- 超出先問。

## 與其他工單的順序

- 依賴 001、002、003。006 先用殼層接線,本單替換成正式畫面。
