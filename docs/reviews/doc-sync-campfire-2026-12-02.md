# 營火文件同步(2026-12-02)—— 暫存區變更紀錄

> 狀態:**已完成**(15 份複本 + 1 份確認不改)。原檔一律未動;本資料夾內為改過的複本,路徑與原檔相對路徑相同。

## 1. `production/epics/campfire/story-004-collection-and-deck-runtime.md`

- **改了什麼**:檔頭 Status 那句「⚠️ 只存卡 id,營火卡 id → Card 解析未定」下方加一行加註:已由 story-005 `3711791` 解決(`CampaignDeck` 登記區 + `CampaignCardResolver`)。原句保留。
- **依據**:active.md 第一百零六批 16:10 裁決「照專家推薦，擴大 005 範圍（推薦）」;`git show --stat 3711791`(改了 `campaign_deck.gd`、新增 `campaign_card_resolver.gd`)。
- **拿不準**:無。

## 2. `production/epics/campfire/story-005-battle-draws-from-confirmed-deck.md`

- **改了什麼**:①Status 改為 `Done(2026-11-23 3711791;協調者全套 2712 綠)`,原 Ready 那行降為「派工時狀態」括號保留。②Affected Files 節末加註:範圍已依管理者裁決擴大,並逐檔列出 `3711791` 實際改動(改 `campaign_deck.gd`〔原範圍外,即擴大部分〕、`battle_screen.gd`、`scene_router.gd`;新 `campaign_card_resolver.gd` 與兩支測試;`card_deck.gd` 未改),另註明 `add_new_card()` 仍無正式呼叫端、接線已併入 007。
- **依據**:active.md 第一百零六批約 16:10「照專家推薦，擴大 005 範圍（推薦）」「牌面文字仍照當場的文字檔（推薦）」;005 提交行(`ENGINE EXIT = 0` / `2712 … 0 failures` / `(258/258)`);`git show --stat 3711791` 原始輸出。
- **拿不準**:AC 勾選框未打勾 —— 依本 EPIC 其他 Done 工單慣例(001~004 皆未勾,實測 `grep -c "^- \[x\]"` 全為 0),維持不勾。

## 3. `production/epics/campfire/story-007-campfire-screen.md`

- **改了什麼**:
  - 檔頭加兩則加註:①範圍擴大 —— 營火產出的卡要經 `CampaignDeck.add_new_card()` 入帳(目前無正式呼叫端,本單接上);②最小視窗 1280×720 只管營火與編牌組,全遊戲仍 960×540。
  - 規則摘要:1280×720 那條補一句適用範圍;新增「產卡入帳」一條(牌組取自 `CampaignProgress.deck()`;入組/入收藏由 `CampaignDeck` 決定;`add_new_card` 回 false 不得靜默吞掉)。
  - 驗收條件新增 AC11(入帳到牌組或收藏區、登記的是同一張卡,未滿/已滿兩側各一條)、AC12(下一場能被 005 的解析器讀到並進牌庫)、AC10 追加 mutant ④(拿掉入帳呼叫 → AC11 紅)。
  - Affected Files:寫明只**呼叫** `campaign_deck.gd` 既有入口、預期不改該檔;若必須改就停下回報。
- **依據**:active.md 第一百零六批「收工後追加裁決(約 16:55)」第①、②項逐字。
- **拿不準 / 與派工單不符處**:
  - ⚠️ **派工單寫「讀 `src/core/campaign/` 下的牌組檔確認真名」—— 不符**:`src/core/campaign/` 只有 `campaign_progress.gd`(提供 `static func deck() -> CampaignDeck`)與 `tutorial_progress.gd`;牌組類別本體在 **`src/gameplay/campaign/campaign_deck.gd`**,入口真名就是 `add_new_card(card_id: String, card: Card = null) -> bool`。工單裡兩個路徑都寫了。
  - **營火卡的 id 怎麼命名沒有人定過**:`CampfireCardGenerator.generate()` 把 `card_id` 當參數收進來,而 `add_new_card` 遇到「id 已擁有」會回 false 不入帳。同一輪不同組、或不同輪產出的卡若撞 id 就會漏卡。我沒有在工單裡替它決定規則(屬實作/設計範圍),只要求「回 false 不得靜默吞掉」並請實作者若需改 `campaign_deck.gd` 先回報。協調者派工時可能要先請 `lead-programmer` 定命名規則。
  - **估計天數未調整**(仍 1.5~2)。接線本身小,但多兩條整合 AC,我估約 +0.5 估計天(未驗證);是否改估計留給協調者。

## 4. `production/epics/campfire/story-008-deck-edit-screen-move-and-confirm.md`

- **改了什麼**:規則摘要「最小視窗 1280×720」下加一行加註:只適用本畫面與營火畫面,全遊戲仍 960×540。
- **依據**:同上,收工後追加裁決第②項。
- **拿不準**:無。

## 5. `production/epics/game-shell/story-001-title-screen-and-scene-switching.md`

- **改了什麼**:AC3(標題三項「開始戰鬥 / 設定 / 離開遊戲」)段末加一行加註:「開始」已被 2026-11-20 裁決取代為「繼續」「新遊戲」,指向 campfire story-014。AC 原文不動。
- **依據**:11-20 裁決第 5 題;協調者派工單指示「要加註」;campfire story-014 檔頭 Done。
- **拿不準 / 與派工單不符處**:⚠️ 派工單寫標題改動「見 story-014 `fbf38c4`」。實測 `git show --stat fbf38c4` **只改了 `tests/unit/core/i18n/locale_data_integrity_test.gd` 一檔**;`git log -- src/ui/shell/title_screen.gd` 的最近提交是 **`50906f4`**(story-013 的提交)。亦即 014 的標題程式碼實際混在 013 的提交裡。加註兩個 hash 都寫了。程式本身已在:`strings.csv` 有 `shell.title.continue` / `new_game` 等鍵,`title_screen.gd` 有 `continue_game()` / `new_game()`。

## 6. `production/epics/game-shell/story-008-tutorial-sequence.md`

- **改了什麼**:AC1(「開始」→ 教學第 1 場;另有「略過教學」)下加一行加註:「開始」已改為「繼續」「新遊戲」;「略過教學」在有進度時改走新遊戲邏輯(確認 → 重置 → 第 1 場)。
- **依據**:11-20 第 5 題;active.md 第一百零六批約 13:30「維持實作者的改法（推薦）」。
- **拿不準**:EPIC 表只點名「story-001 等」;我判斷 008 的 AC1 同樣描述標題「開始」按鈕,屬「等」的範圍。`game-shell/story-010-title-game-name.md` 只管遊戲名稱、不涉及按鈕,**未改**。`game-shell/EPIC.md` 本身未改(其表格只有工單標題,不寫按鈕行為)。

## 7. `production/epics/skill-card-system/story-023-card-effect-value-external-override-seam.md`

- **改了什麼**:檔頭既有 2026-11-23 加註(營火卡建構入口由 003 在 `card.gd` 新增)下方再加一行:營火部分已併入 campfire story-003(已 Done `2635b74`),恢復本單時不得再做營火卡覆寫。Status 仍 Deferred。
- **依據**:11-20 裁決第 0 題「併進營火產卡工單(推薦)」。
- **拿不準**:原檔 11-23 那行已經講了大半;本次只補「已併入」與 003 的完成狀態,內容有輕度重疊,但照 EPIC 表要求的字面做。

## 8. `design/gdd/vertical-slice-level-01.md`(已完成,只加一行)

- **改了什麼**:「失敗」那一條(回到整備點、一併回滾)下方加一行加註:已被 11-20 第 1 題取代 —— 戰役戰敗兩者皆可:①直接重打同一場(營火與牌組保留);②回上一次營火,營火整段重走(關係退回、牌組退回、次數重給、支援對話再播一次);第 1 場只有直接重打。原句保留。
- **依據**:11-20 第 1 題逐字;11-23 約 09:45「完整重走，對話再播一次（推薦）」「牌組退回、次數重給（推薦）」(campfire story-015 檔頭有逐字)。
- **拿不準**:①**腐蝕**的回滾裁決沒提到,加註明寫「本裁決未涉及」。②同檔驗收條件第 5 條「回到整備點、依 D7/D8 回滾」**未改**(EPIC 表只點名「失敗」那一行);它與新裁決不一致,建議協調者決定是否一併加註。

## 9. `production/epics/campfire/EPIC.md`

- **改了什麼**:
  - **工單一覽表 Status 欄**:依各工單檔頭 `> **Status**` 行同步(2026-12-02 逐檔 grep):001/002/003/004/005/006/013/014 → Done(附 hash);007/008/015 → Ready;009/010/011/012 → Blocked(012 補「依賴已全 Done,仍待量測規格與管理者」)。表頭註明 12-02 同步。合計估計天未改。
  - **「須另請示的文件改動」表**:表前加一則「✅ 2026-12-02 已處理,見暫存區 CHANGES.md」;screen-architecture 那列標「確認不改」。表格原文保留。
  - **風險表**:015 三題、013/015 互相影響、battle_screen 並行衝突、001 弄壞戰鬥、005 測試大改五列加註「已不成立/已 Done」;規格落後一列加註「暫存版複製回去後解除」。列本身不刪。
  - **依賴表**:Card 公開欄位、跳過算播完、回營火三題、戰敗兩鈕 UX、014 三小題五列加註「已答/已裁決」。**現況表** story-001(In Progress)加註已 Done。
- **依據**:各工單檔頭;active.md 第一百零六批(09:45、14:10、16:10、16:55 各裁決);11-20、11-23 裁決檔。
- **拿不準**:
  - ⚠️ **story-010 的檔頭與實況不一致**:檔頭仍寫「營火短句與營火卡名尚未寫」,但 active.md 記 11-23 narrative 草稿已交、管理者裁決 40 句。EPIC 表我照檔頭寫 Blocked 並加註此落差;**010 工單本身未改**(不在派工清單)。
  - 014 的 hash:檔頭寫 `fbf38c4`,但該提交只改一支測試檔,標題程式在 `50906f4`;表中兩個都寫。
  - EPIC 檔頭 Status「Draft…EPIC 本身尚未經管理者核准」未動。

## 10. `design/quick-specs/card-campfire-rework-v1-2026-11-12.md`(v1.0 規格,EPIC 表佔 4 列)

- **改了什麼**(全部用加註,原文不刪):
  - **4.3 營火寫池**末:加一段 12-02 加註 —— 不需新許可;來源值 `SUPPORT_CONVERSATION`、寫入先後依確認順序;寫入落在戰役累積記錄、下一場重播;每輪 3 次/同輪同組不重複/輪數 = 場數 − 1;勝利後順序「營火 → 對話 → 編牌組」;支援對話改播完才寫入。(涵蓋 EPIC 表「4.3 來源值」與「流程相關節」兩列。)
  - **4.6 牌組編輯**「一輪邊界」條下:回標題不再結束一輪(繼續/新遊戲);戰敗兩條路與回營火的回滾範圍;預設 12 張。
  - **6.1 表**「最多四輪、每輪 2~3 次」下加一列加註;**第 8 節旋鈕表**「每輪次數 未定」下加一列:`camp_actions_per_round` = 3。
- **依據**:11-20 第 1、2、3、4、5 題;11-23 第 1~4 題與來源值節;11-23 約 09:45 回營火裁決。
- **拿不準 / 不符處**:
  - ⚠️ **11-20 裁決檔第 3 題寫「…輪數 = 戰役場數 −1、**不設旋鈕**」,但 EPIC 表寫「每輪 3 次(`camp_actions_per_round`,範圍 2~4)」,而程式實際已有該旋鈕**(`assets/data/campfire/campfire_knobs.txt` 一行 `camp_actions_per_round,3`,檔頭註明 ruling Q3 = 3)。我在規格裡照**現況**寫成旋鈕、值 3。「不設旋鈕」可能是指 game-designer 建議不另設「輪數」旋鈕,也可能是裁決與實作不一致 —— **請協調者確認**。
  - 「一輪」新邊界(「新遊戲」重開或關閉程式)是我依 11-20 第 5 題 + 11-23 第 3 題推出的文字,裁決檔沒有逐字定義「一輪」。
  - 第 7 節相依表「`state_of(pair)` 尚不存在」等過時字句**未改**(不在 EPIC 表範圍)。

## 11. `design/quick-specs/card-rework-cost-and-pool-2026-11-12.md`(v0.3,第 6B 節)

- **改了什麼**:6B 節「名詞」段後、規則表前加一則加註,列三處被取代:①預設牌組 14 → 12(拿掉 card_19、card_21,放收藏區,上限仍 14);②「營火最多四輪」→ 每輪 3 次/同輪同組不重複/輪數 = 場數 − 1;③「vs01 教學場」用語釐清:第 1 場與獨立教學序列是兩件事,第 1 場 8 張不動。順帶註明持久化已由 v1.0 取代、編輯頁位置改在支援對話之後。表格原文不動。
- **依據**:11-20 第 2、3、4 題;11-23 第 1 題;現行 `assets/data/campfire/default_deck.txt` 原始內容(`deck` 12 列 + `collection,card_19`、`collection,card_21`)。
- **拿不準**:原表「c01~c12」的代號與資料檔實際卡 id(card_11~18、20、22、07、08)對不起來;我沒有改寫成卡 id 對照,只指向資料檔為準。

## 12. `design/ux/campfire-screen.md`

- **改了什麼**(加註,原文不刪):
  - 第 1 節標題下:版面基準改最小 1280×720,960×540 擠/裁切屬已知;**只管營火與編牌組**,全遊戲仍 960×540;人眼驗收改 1280×720 + 1920×1080。
  - 2.2:第一次「關係不變」加說明句(本次遊玩第一次;新遊戲重算),鍵名 `campfire.hint.first_no_change`。
  - 第 3 節「同一組本輪已做過」列:暫行「允許、顯示已做 N 次」作廢 → 停用並寫原因,鍵 `campfire.disabled.pair_used`。
  - 2.5 離開:可一次都不做(提醒句鍵 `campfire.warn.leave_without_action`);離開後先接支援對話再編牌組。
  - 第 7 節:七題逐題標已裁決。
- **依據**:11-20 第 2、3、6、7、8 題;11-23 收工後裁決第②項。
- **拿不準**:①三個鍵名取自 narrative 草稿 `docs/reviews/campfire-text-draft-2026-11-23.md`,**尚未入庫**(story-010),入庫時可能改名。②第 4 節鍵名草案表裡的 `campfire.pair_done_format`(`已做 %d 次`)與 AC-10 的「960×540」**未逐行改**,由第 1 節與第 3 節加註涵蓋。③「離開後先接支援對話」是 EPIC 表沒列、但同檔 2.5 原文「一律接牌組編輯」已與 11-20 第 2 題矛盾,我順手加註。

## 13. `design/ux/deck-edit-screen.md`

- **改了什麼**(加註):第 1 節標題下 → 最小 1280×720(只管營火與編牌組,全遊戲仍 960×540),人眼驗收改 1280×720 + 1920×1080;2.3「預設 14 = 上限 14 矛盾」下 → 已解,預設 12(拿掉 card_19/21)、上限 14;第 7 節 → 第 1、2、4、5、6 題標已裁決,#3 不擋、#7 仍待 game-designer。
- **依據**:11-20 第 4、7、8 題;11-23 第 1 題;11-23 收工後裁決第②項。
- **拿不準**:EPIC 表寫「第 1 節『基礎 14 + 營火卡』→ 12」,但**第 1 節裡沒有這段字**(實測第 1 節只有 Z1「`牌組 %d / 14`」,那是**上限**,仍正確)。「預設 14」的字句實際在 **2.3**,我改在 2.3,並在第 1 節加註說明 `/ 14` 是上限不受影響。

## 14. `design/ux/support-conversation-screen.md`

- **改了什麼**:第 1 節「離開後 → 進入下一場戰鬥」下加註:已被 11-20 第 2 題取代,離開後進入牌組編輯;播完才寫入與 11-23 第 2 題一致。原文保留。
- **依據**:11-20 第 2 題(逐字理由已引);11-23 第 2 題。
- **拿不準**:①同檔 AC-2、AC-3、AC-14、AC-15 也寫「進入下一場」,**未改**(EPIC 表只點名第 1 節)。②加註中「第 1 場後的路由以 story-006 為準」是我刻意不替它下結論 —— 我沒讀 006 的程式確認第 1 場後是否也走營火/編牌組(依 v0.3 編輯頁應在每次營火後出現,第 1 場勝利後就有第一次營火)。

## 15. `design/gdd/gameplay-flow-decisions.md`

- **改了什麼**:C1 節「7 輪 × 每輪 5 次 = 35 次」段後加一則加註:已被 11-20 第 3 題取代(每輪 3 次、同輪同組不重複、輪數 = 場數 − 1,現行 5 場 → 4 輪 12 次),自本加註起作廢;Q4 問題下加一行指向該加註,是否關閉交 game-designer。原文不動。
- **依據**:11-20 第 3 題;`game-designer` 11-20 指出 C1 從未宣告作廢(EPIC 表)。
- **拿不準**:①同檔第 41 行附近表格與「35 次營火」等其他引用處(例:Q11「35 次對話機會」推出約 80 段)**未逐處加註**,只改 C1 本體與 Q4。Q11 的內容量後來已由 11-12「10 組中版 30 段」另案裁決,不屬本次範圍。②「現行 5 場」依 `assets/data/levels/campaign_sequence.txt` 實測 5 列資料。

## 16. `design/art/screen-architecture.md` —— **確認不改**

- **結論**:不改,無複本。
- **依據**:active.md 第一百零六批「收工後追加裁決(約 16:55)」第②項逐字「最小視窗 1280×720「**只管營火與編牌組（推薦）**」(全遊戲仍 960×540,screen-architecture 不改)」;11-20 第 7 題原文本就只講營火、編牌組兩個畫面。1280×720 的適用範圍已改寫在 campfire story-007/008 與兩份 UX 規格的加註裡。
- **拿不準**:無。

## 原檔未動的確認

`git status --short design production/epics docs` 原始輸出(2026-12-02 收尾時):

```
?? docs/reviews/campfire-text-gd-check-2026-12-02.md
?? docs/reviews/campfire-text-pair-keys-check-2026-12-02.md
```

`design`、`production/epics` 零變動;`docs` 只有兩支**未追蹤的新檔,不是本次寫的**(應是同日其他專家的產出)。本次只寫了 `production/session-state/doc-sync-2026-12-02/` 底下的檔案。

## 給協調者的待確認清單(彙總)

1. 「不設旋鈕」vs 程式已有 `camp_actions_per_round`(第 10 節)。
2. 營火卡 id 命名規則無人定,007 接 `add_new_card` 時可能撞 id(第 3 節)。
3. 派工單寫的 `src/core/campaign/` 牌組檔不存在,真檔 `src/gameplay/campaign/campaign_deck.gd`(第 3 節)。
4. story-014 hash:`fbf38c4` 只改測試,程式在 `50906f4`(第 5 節)。
5. story-010 檔頭仍寫「尚未寫」,與 11-23 草稿已交不符;未改該工單(第 9 節)。
6. 各文件裡 EPIC 表沒點名、但同樣過時的句子未改:vertical-slice 驗收第 5 條、support-conversation AC-2/3/14/15、gameplay-flow Q11 等。
