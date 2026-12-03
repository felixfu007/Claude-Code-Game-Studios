# 補血卡:程式現況查證(lead-programmer,2026-12-03)

範圍:只讀程式與資料檔,**沒有跑任何測試或引擎**。下列「已實作」皆指讀原始碼所見,
不是跑出來的結果(不是 (A) 級實測)。路徑相對專案根目錄。

## 1. PAIR+HEAL(雙人補血卡)支援度:程式已有,但「測試只釘住一半」

| 項目 | 結論 | 依據 |
|---|---|---|
| 打出(固定受益人) | 已實作。HEAL 且 cost_type=PAIR 視為「牌面固定對象」:受益人 = `partner_unit_id`,跳過選目標步驟 | `src/gameplay/cards/card_play_session.gd` 約 918~933、958~964、611~613 |
| 效果 | 已實作。回血量 = `min(effect_value, hp_max - hp)`,滿血者打不出(`TARGET_HP_FULL`) | 同檔 `_heal_amount`(約 1135)、`confirm()` 約 612~617 |
| 距離 | 已實作:`target_range>=1` 時檢查付款人與夥伴曼哈頓距離 | `_build_cost_plan`(約 809~835)對應 card_23=3 格、card_24=2 格 |
| 代價:折損 | 已實作。關係態 POS 或 NEG -> `Kind.WEAR`,折損量 = `cost_amount`,封頂 `card.pair_cost_cap`(目前 3) | `_build_cost_plan` 末段;`assets/data/tuning/tuning_knobs.txt` 第 39 行 |
| **「冷淡改由付款人付血」** | **已實作**,但「冷淡」的程式定義是關係態 `NONE`(中性帶內),**不含 NEG**。NONE -> 付 `card.hp_cost_none`(目前 3)點血,且只有**付款人(named)**付,夥伴不付 | `card_cost_plan.gd` 55~72 行(`payers_of`:HEAL 只回 named);`card_play_session.gd` 846~849 |
| 既有測試 | 只釘住「NONE 時 HEAL 只收 named、HP 3」與 `payers_of` 純函式 | `tests/integration/gameplay/cards/card_cost_pair_state_test.gd` 172~182;`tests/unit/gameplay/cards/card_cost_settlement_test.gd` 215~228 |
| 測試缺口 | **沒有任何測試是「HEAL + PAIR + 關係 POS/NEG -> 扣折損、不扣血」**(折損上限測試用的是非 HEAL 卡) | grep:折損類測試皆用 `_pair_card(...)` 預設類別;HEAL 只在上述 2 處以 PAIR 出現 |

要注意的兩點:
- **「冷淡」語意有歧義**。牌面寫「關係冷淡時改由付款人付血」,程式是 NONE 才付血、NEG(敵對)照樣付折損。
  要不要 NEG 也改付血,是設計裁決,不是程式缺陷,請設計師確認。
- 補血卡兩人互換方向由卡表的 `named_unit_id`(付款人)與 `partner_unit_id`(受益人)決定,
  card_23 應為 named=徐培恩(roster id 2)、partner=藍亭萱;card_24 為 named=秦亦柔、partner=董振豪。
  **roster id 對應我只讀了 `vs05_roster.txt` 的 id 2=乙,其他名字對照未逐一核**。

## 2. 每場戰鬥開始是否回滿血:是(戰役 HP 不延續)

- `src/gameplay/units/unit.gd` 226 行:`unit.hp = unit.hp_max`,在 `roster_from_text` 內;
  `BattleState.create()` 每場都由名冊重建(`battle_state.gd` 263 行)。
- grep `\.hp = ` 在 `src/` 全域只有 3 處:`unit.gd:226`、`card_play_session.gd:908`(付血)、`:1139`(補血)。
  `src/core/campaign/campaign_progress.gd` 沒有任何 hp 欄位。
- 結論:**HP 不跨場。補血卡只在「單場內」有價值**;營火回血(若有人提)在現行機制下沒有可回的東西。
  未查證:存檔/讀檔是否會存戰中 HP(與本題無關,沒讀)。

## 3. 改卡表會紅哪些測試(靜態讀取判斷,未實跑)

**card_14 數值(6 血 / 回 10 / 範圍 1)寫死處**
- `tests/integration/gameplay/cards/card_table_id_consistency_test.gd` 25 行:`"card_14": [HEAL,0,0,0,2,HP,6,10,-1,1,83]`
  -> 改 card_14 任一欄必紅(逐張鎖數值)。

**牌表列數 / 內容**
- 同檔 156 行:vs02~vs05 各**必須恰好 14 列**;161 行:**card_23 或 card_24 在表內即紅**
  (檔頭 11~12 行也寫明「刻意不入任何戰鬥牌表」,2026-11-19 管理者裁決)。
  -> 把 card_23/24 加進 vs0N_cards.txt,這支**必紅**,且要連同「文字表一致」檢查(47 行:`card_ids.size() != flavor.size()`)
  一起補 `vs0N_card_text.txt`,否則再紅一條。
- `tests/unit/campaign/campaign_deck_test.gd`:97 行 `working_deck_ids().size()==14`、121~124 行確認牌組 8 / 收藏 7、
  211/262/270 行張數 -> 取決於**預設牌組(`assets/data/campfire/default_deck.txt`)與牌庫**是否加入新卡;只改戰鬥牌表不動預設牌組則不紅。
- `tests/unit/campaign/campaign_card_resolver_test.gd` 12 行:固定 `_DECK_IDS`(含 card_14),`CATALOG_PATH` 指向 **vs02_cards.txt**
  (`src/gameplay/campaign/campaign_card_resolver.gd:15`)。新卡進牌組就要進 vs02 目錄;改 card_14 數值本身不會紅這支。
- 其他載入 `vs0N_cards.txt` 的整合測試(讀真實檔,可能受列數/內容影響,**未逐支讀斷言**):
  `battle_screen_card_play_wiring_test`、`battle_screen_confirmed_deck_test`、`battle_screen_story_030_hand_kinds_test`、
  `battle_screen_enemy_phase_playback_test`、`card_named_target_restriction_test`、`card_target_selection_test`、
  `battle_input_gaps_test`、`board_view_piece_label_backdrop_test`、`deck_edit_screen_details_test`(210 行用 card_14 組牌組)、
  `tutorial_sequence_test`、`card_from_csv_test`。建議改完直接跑全套,不要靠這份清單。
- `design/narrative/card-face-text-14-2026-11-18.md` 已有 card_23/24 牌面文字(第 45~46 行),但**不在任何 `vs0N_card_text.txt`**。

## 4. 電腦對戰工具要「至少會打補血卡」

**現況**(`prototypes/protocol2-computer-measure-v4/protocol2_runner.gd`):
- 第 82 行 `BattleState.create(...)` 不掛牌組;第 176 行 `BattleLoop.new(state, order, decide, null, Callable(), phi_cb)`,
  第 4 參數 `card_deck = null` -> **開局手牌、每回合抽牌、棄牌都是空操作**。決策只回 `{move_to, attack}`,`BattleLoop._process_unit`
  (`battle_loop.gd` 309~351)只執行移動與攻擊,**不會出牌**。
- 但 `BattleLoop` 本身已內建「開局 5 張 / 每回合抽 1 / 超過上限強制棄牌 / 戰後收回」的正式節奏
  (`battle_loop.gd` 90、145~160、183~188、242;`CardDeck` 常數 `OPENING_HAND_SIZE=5`、`HAND_SIZE_LIMIT=5`)。**抽牌節奏是免費的**,
  只要傳入 `CardDeck` 並給 `discard_policy`(沒給且手牌爆了,`BattleLoop` 會以 `forced_discard_unresolved` 中止整場,見 183~188)。

**建議做法:重用正式出牌入口 `CardPlaySession`,不要在原型裡重寫規則**
1. runner 建 `CardDeck`(`Card.cards_from_text(vs0N_cards.txt)` + 固定種子 `RandomNumberGenerator`,每個 variant 一個種子以保持可重現),
   傳進 `BattleLoop` 第 4 參數,並傳一個簡單的 `discard_policy`(例:棄掉第一張非補血卡)。
2. 建一個 `CardPlaySession.new(deck, state, links, NullAffinityWritePort.new(), Callable())`,照 `BattleController._init`
   (`battle_controller.gd` 202~210)的接法:`attach_affinity_pool(pool)`(runner 已有 `pool`)與 `attach_cost_tuning(CardCostTuning.from_knobs(...))`。
3. 在 `decide` callback 內(每個我方回合第一個單位時,用回合旗標防重複)呼叫:
   `open_hand()` -> 逐張找 `card.category == HEAL` 且 `is_card_playable(card)` ->
   `select_card` ->(card_14 這類範圍選擇卡)`legal_targets()` 取血量比最低者並過門檻 -> `select_target` -> `confirm()`。
   **規則(距離、代價、折損、付血、夠不夠血)全部由 session 判定**,原型只寫「門檻」這一條決策。這符合
   `technical-preferences.md`「(A) 的精確定義」第 1 點:跑專案自己的類別,不重新實作一份。
4. 另開 `protocol2-computer-measure-v5/`,不要改 v4(v4 的 `run_v4_before/after.txt`、`equivalence_filter.txt` 是既有前後對照證據)。

**工作量**(協調者請當估計看待,未實作驗證):約半天到 1 天 — runner 增約 40~60 行、決策增約 20~30 行,
另需 1 次「不出牌時與 v4 逐字等價」的對照(把補血門檻設為 0%,輸出應與 v4 一致),再 1 次正式量測。

**風險**
- **巢狀提交窗**:`BattleLoop.run` 把整個陣營階段包成一個外層 commit(`battle_loop.gd` 約 200 行以後);在 `decide` 內呼叫
  `session.confirm()` 會是巢狀提交。ADR-0001 的深度計數器設計允許巢狀,但**目前沒有任何測試在 `BattleLoop` 裡出牌**
  (出牌測試走 `BattleController`)。未查證會不會觸發 `authoritative_write_in_progress_check` 或版本號多跳 — 要先寫一支小探針。
- **選 `BattleController` 還是 `BattleLoop`**:`BattleController` 才是正式出牌+移動的宿主,但它綁人機互動階段;原型現用 `BattleLoop`。
  換成 `BattleController` 工作量翻倍。我建議先試 `BattleLoop`+`CardPlaySession`,探針失敗再換。
- **兩臂公平性**:runner 對「用/不用」兩臂都種同一份關係池;補血卡扣折損會改變 `pair_wear`,進而改變 Φ(`AffinityPhiProvider` 讀 `pair_wear`),
  **兩臂都受影響但程度不同**。「補血門檻」必須兩臂**完全相同**,否則量到的是決策差異不是關係差異;且「用關係」那臂
  是否「優先打對的補血卡」是一個新的自由度,需先登記規則。
- **牌組內容決定能不能打到**:電腦手牌來自 `vs02_cards.txt` 目錄;新卡不入表就摸不到(見第 3 節)。種子只有 8 個 variant,
  每場摸到補血卡的機率約 5/14 起算的粗估,**樣本太小時結論容易被抽牌運氣淹沒**(未計算)。
- **舊量測不可比**:25/40 與 38/40 是「無牌」量的,v5 加牌後必須兩臂重量,不得與舊數字並列。
- 同一抽牌種子下,加上 `CardDeck` 本身就會改變 RNG 序列;`CardDeck` 抽牌用 RNG 是被允許的(牌面隨機、非結算),但要在 README 註明。
- 規則 5:本工具屬原型,數字進設計文件需附檔案路徑與原始輸出。

## 5. 與總監/協調者陳述不符之處

查核 `healing-necessity-creative-director-2026-12-03.md` 與 `rulings-2026-12-03.md`:
1. 總監「未查證」節的三項程式問題皆可關閉:冷淡改付血**已實作**(第 1 節);每場是否回滿血**是**(第 2 節);
   **差別**:總監暗示「營火回血」可能有意義,實際上 HP 不跨場,營火回血沒有對象。
2. 總監 §方案丙「若沒有就要補程式」-> **不需補**;但**補測試**要補(POS/NEG + HEAL + PAIR 折損、NEG 是否也付血)。
3. 總監「card_14 付 6 血、回最多 10、1 格內」與「乙血量上限 26」:**相符**(`vs02~05_cards.txt` 同一行;`vs05_roster.txt` id 2)。
4. 總監估計「一場最多看到一張輸血」未實測,我也沒驗證。
5. **協調者/裁決第 7 列「card_14 改成淨回血」**:現在 card_14 付 6 回 10 **已是淨 +4**(未計受益人滿血上限),
   但付款人乙損 6 血、受益人只回最多 10,**「淨」要看是指雙方合計還是受益人**。這個語意要設計師在數值規格裡寫清楚,
   否則程式測試(`card_table_id_consistency_test.gd` 25 行)與規格會再度脫節。
6. 檔頭註解:`card_table_id_consistency_test.gd` 11~12 行記載 c13/c14 不入表是 **2026-11-19 管理者裁決**;
   本次 12-03 的裁決是推翻該裁決的新決定,**改表時請同批更新該測試的 156/161 行與檔頭註解**,不要只把測試改綠。

## 未查證清單
- 每個我方回合可出牌張數上限(是否有每回合一張規則):沒讀。
- `default_deck.txt` 與營火「牌組編輯」流程如何納入新卡:沒讀(`src/ui/deck/deck_edit_screen.gd` 269 行對 HEAL 有特殊處理,內容未讀)。
- 工作區目前有未提交的 `campfire_card_namer.gd`、`deck_edit_screen.gd` 等變更,可能與本次無關但同在牌組路徑上。
