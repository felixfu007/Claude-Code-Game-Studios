# 工單文件同步(2026-12-02 下午批)—— 暫存區變更紀錄

> 狀態:**已完成**(8 份複本,全部已改;無「未處理」)。原檔一律未動;本資料夾內為改過的複本,路徑與原檔相對路徑相同。
> 寫法同上午那次(`docs/reviews/doc-sync-campfire-2026-12-02.md`):舊說法保留並加註「已被 2026-12-02 取代」,不刪;不寫行號自我引用。
> 每份的實際差異可自行重跑:`git diff --no-index <原檔> production/session-state/doc-sync-2026-12-02b/<原檔>`。

## 1. `production/epics/campfire/story-015-defeat-retry-or-return-to-campfire.md`

- **改了什麼**:①Status 改為 `Done(2026-12-02 b02ec7f;協調者全套 ENGINE EXIT = 0 / 2721 … 0 failures / (259/259))`,原 Ready 那行降為「派工時狀態……已被 2026-12-02 取代」保留。②交付紀錄:實作者撞上限兩次、協調者接手(列數 314 → 319 手算、mutant「回營火不退回牌組」紅已還原)、新測試檔名。③已知小邊角登記:牌組快照還原失敗時退路直接 `enter_battle`、未先撤銷本場寫入。④Affected Files 加一行「實際改動」:四個既有檔都有改,牌組快照**沒有**動 `campaign_deck.gd`。
- **依據**:`git log 723b799..HEAD` 中 `b02ec7f` 訊息原文;`git show --stat b02ec7f`(改 `campaign_affinity_ledger.gd`、`campaign_progress.gd`、`battle_screen.gd`、`scene_router.gd`、`locale_data_integrity_test.gd`、新 `campfire_defeat_choice_test.gd`;無 `campaign_deck.gd`);active.md 第一百零七批 015 各行。
- **拿不準**:AC 勾選框未打勾(比照上午紀錄所述本 EPIC 慣例)。小邊角是交接文件的登記,我沒讀程式驗證。

## 2. `production/epics/campfire/story-008-deck-edit-screen-move-and-confirm.md`

- **改了什麼**:①Status 比照 skill-card story-030 格式改為「程式完成,待 AC5 人眼(2026-12-02 `b0abaea`;後續 `bb88c49` 接進流程 + 張數規則只留一份)(原狀態:Ready……—— 已被 2026-12-02 取代。)」。②交付紀錄:兩次提交的協調者全套三數字(2735/260、2764/261);AC5 人眼順延 12-03 午休、截圖驅動路徑。③Affected Files 加註:管理者 12-02 准改範圍外兩檔 —— `scene_router.gd`(編牌組改載正式畫面,連帶 5 支既有測試純型別名替換)與 `campaign_deck.gd`(新增唯讀 `working_size_result()` / `can_confirm_working()`,`confirm` 共用);新畫面實際落在 `src/ui/deck/`。
- **依據**:裁決紀錄 `docs/reviews/campfire-rulings-2026-12-02.md` 第 3、4 列逐字;`b0abaea`、`bb88c49` 提交訊息;`git show --stat b0abaea`(`src/ui/deck/DeckEditScreen.tscn`、`deck_edit_screen.gd`);`git show bb88c49 -- campaign_deck.gd`(兩個新函式,`confirm` 改呼叫 `working_size_result()`)。
- **拿不準**:無。

## 3. `production/epics/campfire/story-007-campfire-screen.md`

- **改了什麼**:①Status 改為「程式完成,待 AC9 人眼(2026-12-02 `bb88c49`;後續 `95fb334` 騎牆判斷與「本輪已選組」改共用)」,原 Ready 保留加註取代。②交付紀錄:兩次全套三數字(2764/261、2777/263)、協調者 mutant;文案目前是 38 列占位,010 換正式。③卡 id 規則 `camp_r{場次}_c{低}_c{高}_{care|question}`(`{場次}` = `CampaignProgress.current_mission()`)。④騎牆/已選組只留一份:`AffinityRelation.straddle_valid_for()`、`CampfireWritePort.pair_chosen()` / `pair_chosen_pair()`,指向登記表條目。⑤已知登記:「關係不變」說明句重設掛在 `SceneRouter.enter_battle` 進第 1 場;徽記 `◆○▼` 字形未驗。⑥Affected Files:本單部分未改 `campaign_deck.gd`(同提交裡那 13 行屬 008 後續);範圍外改 `scene_router.gd`(第 3 列准)、共用重構改 3 個好感度/營火檔(第 6 列)。
- **依據**:`bb88c49`、`95fb334` 提交訊息;`src/ui/campfire/campfire_screen.gd` 的 `CARD_ID_FORMAT` 實查為 `"camp_r%d_c%d_c%d_%s"`、以 `current_mission()` 代入;`src/ui/shell/scene_router.gd` 的 `enter_battle` 實查「`current_mission() == FIRST_MISSION_INDEX` 時 `CampfireHintState.reset()`」;`git show --stat 95fb334`;裁決第 3、6 列;active.md 007 登記①~⑤。
- **拿不準**:
  - ⚠️ **說明句重設的副作用我沒查**:重設條件是「進第 1 場」,所以第 1 場戰敗「直接重打」也會再進一次 `enter_battle` —— 但第 1 場前本來就沒有營火,我推測無害,**未驗證**,已在檔內寫「本次未查」。
  - AC11/AC12 新增的兩條是否已全部被測試涵蓋,我沒逐條核;Status 照協調者指示寫「程式完成」。

## 4. `production/epics/campfire/story-009-deck-edit-screen-card-details.md`

- **改了什麼**:①Status 改為 In Progress(2026-12-02 實作中),原 Blocked 保留加註取代。②檔頭加註:依賴 008 已滿足(程式已提交,只剩其 AC5 人眼,不擋本單)。③「派工前須先決定」第 2 題下加註:game-designer 已答(推薦拿掉);管理者裁決「保留,照原規格做」(**非推薦項**);觸發測試只能用合成名冊夾具、須於測試檔頭宣告、不得宣稱以真實資料驗證。表內「⏳ 未答」保留。④AC3 下加一行:已裁定保留,「若裁定拿掉」分支不適用。AC 原文不動。
- **依據**:裁決紀錄第 5 列逐字;`docs/reviews/campfire-009-q2-gd-2026-12-02.md` 結論「推薦:拿掉提示」;active.md「009 撞上限一次 → 已續派」(實作中)。
- **拿不準**:「依賴 008 已滿足」是協調者派工單的說法;008 Status 本身是「程式完成,待人眼」不是 Done —— 我寫成「人眼不擋本單」,若協調者認為依賴應等 008 全 Done,這句要改。

## 5. `production/epics/campfire/story-010-campfire-text-and-card-strings.md`

- **改了什麼**:①Status 改為 In Progress(範圍已擴大),原 Blocked「尚未寫」保留並加註:草稿 11-23 已交、12-02 裁決先入庫。②新增一節「2026-12-02 加註 —— 範圍擴大與已定事項」:短句顯示在營火結果層(第 7 列,依 UX 報告,不複述內容,本單因此會改 `campfire_screen.gd`);審稿時點(第 8 列);說話者逐句存資料(UX 報告第 0 節:不可由句序推導,資料檔用 `.txt`);鍵名規則(lead 報告:`c1_c2`、`%s` + `_format`、卡名由顯示端用模板組);「對方會記得」維持(第 2 列,非推薦,附設計師揭露的代價);007 已有 38 列占位。③「派工前須先決定」表上方加一行:三題皆已有結論,表格原文保留。④規則摘要加一行指向 UX 報告。⑤Affected Files 加 `campfire_screen.gd` 與說話者資料檔。
- **依據**:裁決紀錄第 2、7、8 列與「協調者自行採用」節;`docs/reviews/campfire-lines-placement-ux-2026-12-02.md` 第 0~2 節;`docs/reviews/campfire-text-pair-keys-check-2026-12-02.md` 第一節 2~4;active.md 第一百零七批 010 各行。
- **拿不準**:
  - ⚠️ **AC 區沒改**:UX 報告附了驗收 L1~L6,但要不要併入本單 AC、怎麼改寫,屬協調者/實作派工決定;我只在 Affected Files 標「待協調者決定」。目前 AC1~AC4 完全沒涵蓋「結果層顯示短句」—— **照現有 AC 驗收會漏掉擴大的那一半**。
  - **估計天數未調整**(仍 0.5~1 / Type 仍 Config/Data)。範圍加上 UI 顯示,Type 實際已是 Config/Data + UI,估計應上調,我沒有改。
  - 「第 1 題 = 40 句」是依草稿與 UX 報告(n=1、n=2)推得,我沒有讀草稿全文核數。

## 6. `production/epics/campfire/EPIC.md`

- **改了什麼**:工單一覽表 007、008、009、010、015 五列 Status 同步(舊值以「(原:……)」保留在同格);表標題加「007~010、015 於 2026-12-02 下午再同步」。依賴表兩列加註:「廢牌提示會不會觸發」→ 已答 + 管理者保留(非推薦);「營火短句、卡名」→ 草稿已交、卡名用模板、先入庫。
- **依據**:同上各工單。
- **拿不準**:「合計 約 16~23.5 估計天」未動 —— 010 範圍擴大理應加估,沒有數字可依,未改。12-11 檢查點那列也沒動。

## 7. `docs/registry/architecture.yaml`(條目 `affinity_relation_state_single_judgment`)

- **改了什麼**:`notes` 末段(「No lint, hook or gate…」之前)補一段:騎牆聚合也屬本契約(2026-12-02 `95fb334`,裁決第 6 列);定義為 `AffinityRelation.straddle_valid_for(pool, own, others, neutral_band)`,own 與 others 每一位的 `state_of()` 皆為 NONE 才為真;戰鬥側 `AffinityPhiProvider.straddle_valid` 與營火畫面都呼叫它,不得自寫迴圈;「誰是 others」與傳入 k 留在呼叫端(函式不過濾),k 仍只能取自 `AffinityTuning`(兩個呼叫端在 `95fb334` 時皆如此)。末尾附中文一句「騎牆聚合亦屬本契約,不得另寫。」
- **依據**:`src/gameplay/affinity/affinity_relation.gd` 中 `straddle_valid_for` 的定義與文件註解;`affinity_phi_provider.gd` 呼叫處(k 取 `_state.affinity_tuning.neutral_band()`);`campfire_screen.gd` 的 `_k` 由 `AffinityTuning.from_text(...).neutral_band()` 取得(實查)。
- **拿不準**:
  - 條目 `notes` 原文全英文,所以主體用英文寫,只附一句中文(協調者給的措辭);若要全中文請說。
  - `consumers` 的 `campfire-system` 那行(「系統尚未建檔…暫填」)與 `referenced_by` **未動** —— 不在本次指示內;`referenced_by` 是否該加 story-007 / 裁決紀錄,留給協調者。
  - `signal_signature` 欄只列 `state_of`,沒加 `straddle_valid_for` 的簽章(避免改欄位語意)。

## 8. `design/ux/campfire-screen.md`

- **改了什麼**:2.4「確認後與結果層」節末加一行加註:結果層新增「營火短句」一列(裁決第 7 列逐字),位置/說話者/輪替/上下順序一律以 UX 報告為準、本檔不複述;實作工單 010;並註明同節「結果層顯示:……」那句列舉因此不再完整。
- **依據**:裁決第 7 列;`docs/reviews/campfire-lines-placement-ux-2026-12-02.md`。
- **拿不準**:第 4 節「文案鍵名草案」與第 5 節驗收表都沒加短句相關鍵/驗收(依指示「不複述內容」);讀規格的人若只看第 4、5 節會看不到 `campfire.result.line_format`。

## 未處理

無(8 份全部已改)。

## 給協調者的三件需決定事項(白話)

1. **story-010 的驗收條件還沒涵蓋「在結果畫面顯示短句」**,照現在的 AC 驗收會漏掉擴大的一半。要不要把 UX 報告的 L1~L6 併進 010 的 AC?(這會是改 AC,屬文件改動,要請示。)
2. **story-010 估計與類型**未隨範圍擴大調整。
3. **登記表 `referenced_by`** 要不要補 story-007 / 裁決紀錄。
- 2026-12-02 協調者補:story-010 加 AC5(結果畫面顯示短句,指向 UX 報告 L1~L6)。管理者「可以，全部提交（推薦）」。
