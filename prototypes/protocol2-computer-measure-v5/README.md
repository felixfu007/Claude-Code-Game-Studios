# protocol2-computer-measure-v5(v4 + 補血卡出牌)

狀態:concluded(工具完成 + 一次量測)。v4 資料夾原封不動;只在本資料夾寫檔,`src/`、`assets/`、`tests/`、文件皆未動。

## 問題
電腦對戰能否透過正式 `CardDeck` / `CardPlaySession` 打出補血卡,且不改變「不出牌時」的任何結果?現行卡表(僅輸血 card_14)、門檻 50% 下兩臂 x 五場勝率與實際出牌次數。

## 方法
複製 v4 的 `protocol2_runner.gd`、`p2_decision.gd`、`guard_check.gd`(`p2_decision.gd` 未動),runner 改動如下(`diff ../protocol2-computer-measure-v4/protocol2_runner.gd protocol2_runner.gd` 可查):
- 參數:`--cards=<res://卡表>`(預設取 `campaign_sequence.txt` 該場第 5 欄,即 `assets/data/cards/vs0N_cards.txt`;`--terrain=` 明給時預設無牌組)、`--heal-thr=<百分比>`(預設 0 = 永不出牌)。
- 真牌組:`Card.cards_from_text` + `CardDeck.new(cards, rng)`,`rng.seed = 1000 + 變體編號`(兩臂同種子,抽牌序列相同;抽牌用 RNG 是被允許的牌面隨機,但會讓 v5 的抽牌序列與「無牌」v4 不是同一條序列,只是 v4 無牌所以沒有比較對象)。傳入 `BattleLoop` 第 4 參數,抽牌/棄牌節奏全由 `BattleLoop` 處理。
- 真出牌入口:`CardPlaySession.new(deck, state, prov.links(), NullAffinityWritePort.new(), Callable())`,並 `attach_affinity_pool(pool)`(同一個好感度池)、`attach_cost_tuning(CardCostTuning.defaults())`。**未傳 `authoritative_write_in_progress_check`**(傳了的話 `open_hand()` 在 BattleLoop 的提交窗內會被拒絕;見探針)。
- **本工具自己的規則(逐條,兩臂完全相同)**:
  1. 出牌決策(唯一新增):每回合第一個我方單位行動前,手牌中每張 `category == HEAL` 的牌依序嘗試:`open_hand → select_card`;若 session 進入 `CONFIRMING`(牌面固定受益人,如 PAIR)受益人 = `selected_target_b()`,否則從 `legal_targets()` 中選 `hp<hp_max 且 hp*100 <= 門檻*hp_max` 者(血量比最低、同分取較小 id)→ `select_target` → `confirm()`;條件不符則 `cancel()`。同回合可連續打,最多 10 輪,每張牌每回合只試一次。真值:`Card.Category.HEAL`、`CardPlaySession` 各方法;距離、代價、折損、付血、受益人是否可打全由 session 判定,原型未重寫。
  2. 棄牌政策(只為避免 `forced_discard_unresolved` 中止):棄第一張非 HEAL 的牌,否則第一張。真值:`BattleLoop` 的 `discard_policy` 契約(`Callable(deck) -> Card`)。
  3. 其他卡一律不打(含好感度寫入、屬性、直傷卡)。
- 診斷計數(不影響決策):`HEALPLAY` 行(每次成功出牌,含受益人血量與全隊 HP 變動);`HEALSUM` 行(每局出牌數、持有補血卡的回合數、持有且有單位 ≤ 門檻的回合數)。`RESULT` 行格式與 v4 完全相同。

## 探針結果(步驟 3:BattleLoop 陣營階段內出牌 = 巢狀提交)
`probe_nested_commit.gd` → `probe_output.txt`(`ENGINE EXIT=0`)。只用真類別(`BattleState.create`、`CardDeck`、`CardPlaySession`、`BattleLoop`);探針自己唯一的直接寫入是把單位 1 血量設為 5(造出受傷單位)。逐字輸出:
```
PROBE window_open_in_decide=true version_before=0 hp1_before=5 hp2_before=26 hand=2
PROBE open_hand=true
PROBE playable=true reason=0
PROBE select_card=true step=2
PROBE legal_targets=[1]
PROBE select_target(1)=true
PROBE confirm=true
PROBE version_after=0 window_open_after=true hp1_after=15 hp2_after=20 hand=1 used=1
PROBE run result outcome=0 rounds=1 aborted=true reason=max_rounds_reached final_version=4 window_open_end=false
```
判讀:decide 內確實處在提交窗(`window_open_in_decide=true`);巢狀 `confirm()` 成功,受益人 5→15、付款人乙 26→20(付 6 血)、卡牌由手牌進入已用;**窗內版本號不變(0→0)**,符合 ADR-0001 深度計數器「只有 1→0 才遞增」;全程無 ERROR/SCRIPT 行,結束後窗口關閉。**限制**:`final_version=4` 我沒有逐項對帳每次遞增的來源(只確認巢狀那一步沒有多跳);未在窗內比對「出牌與未出牌」的最終版本差。

## 等價證明(步驟 4)
門檻 0(永不出牌,但真牌組與 session 都已建立並由 BattleLoop 抽牌/棄牌)對 v4,五場全部逐局比對:
- 方法:同機、同 HEAD 各跑 v4 與 v5(`--level=N --r2=yes`;v5 加 `--heal-thr=0`),輸出存 `equiv/v4_L{1..5}.txt`、`equiv/v5_thr0_L{1..5}.txt`。過濾掉 `HEADER`(工具名、commit、v5 多出的 cards/heal_thr 欄)、`HEALSUM`(v5 新行)與引擎版本橫幅後,`cmp` 二進位比對(`equiv/f4_N` vs `equiv/f5_N`)。保留的行含全部 `RESULT`(勝負、回合、瀕死、phi_avg、最終 HP、守護計數)、`SIGSUM`、`GUARDSUM`、`DONE`、`ENGINE EXIT`。
- 結果:`L1 IDENTICAL … L5 IDENTICAL`(各 16 局 RESULT);v5 thr0 的 `HEALSUM` 全為 `plays=0`(`grep -c "plays=0" equiv/v5_thr0_L*.txt` 每場 16)。於診斷計數加入後又整批重跑一次,仍全 IDENTICAL。
- 未證明的:門檻 0 證明「加牌組本身不改變不出牌時的結果」,不證明出牌路徑本身正確(那靠探針與 `HEALPLAY` 行)。

## 結果(步驟 5:現行卡表、門檻 50%,各場 8 局;`run_output.txt`)
卡表:vs02~vs05 各有 card_14(輸血:付款人乙付 6 血、受益人回 10、範圍 1);**vs01 的卡表沒有 HEAL 卡**(`grep -c card_14 assets/data/cards/vs01_cards.txt` 為 0),故 vs01 結構上不會出牌。
| 場 | ignore 勝 | use 勝 | 補血卡出牌數 ignore / use | 持牌回合 ignore/use | 持牌且有單位≤50%回合 ignore/use | RESULT 區間(行) |
|---|---|---|---|---|---|---|
| vs01 | 6/8 | 8/8 | 0 / 0 | 0 / 0 | 0 / 0 | 6~36 |
| vs02 | 5/8 | 8/8 | 0 / 0 | 15 / 16 | 5 / 7 | 47~77 |
| vs03 | 3/8 | 6/8 | 1 / 2 | 13 / 15 | 5 / 8 | 88~121 |
| vs04 | 8/8 | 8/8 | 3 / 0 | 20 / 17 | 8 / 7 | 132~165 |
| vs05 | 5/8 | 8/8 | 1 / 0 | 16 / 17 | 7 / 7 | 176~207 |
共 7 次出牌,log 行(`grep -n "^HEALPLAY" run_output.txt`):vs03 第 91(ignore v=1)、102(use v=3)、115(use v=6)行;vs04 第 135、144、157 行(皆 ignore);vs05 第 199 行(ignore v=6)。範例:`HEALPLAY arm=use v=6 round=5 card=card_14 recipient=1 recipient_hp=2->12 hp_changes=1:2->12,2:10->4`(受益人 +10、付款人乙 −6)。五場全部 `ENGINE EXIT = 0`(第 41/82/126/170/212 行),無 forced_discard 中止、無 ERROR/SCRIPT。
與「無牌」(`prototypes/affinity-ab-check-2026-12-03`)比:vs01、vs02、vs05 兩臂勝數不變;vs03 ignore 2→3、vs04 ignore 7→8 各多 1 局。出牌極少(8 局共 0~3 次),這兩處 +1 是否由補血造成未逐局驗證。

## 限制
- **補血卡出牌很稀少**:持牌且有單位 ≤50% 的回合 5~8 次,實際出牌 0~3 次。落差的主因推測是 card_14 受益人須在付款人乙 1 格內(session 的 `legal_targets` 判定),我沒有逐回合驗證每一次跳過的原因。所以「補血卡對勝率的影響」在這份數據裡**幾乎量不到**(8 局、7 次出牌),不得據此說補血卡無用或有用。
- 門檻 50% 只是參數,其他門檻沒掃;補血卡最終數值未定(card_23/24 PAIR 卡尚不在卡表,PAIR 路徑只有探針之外**未實跑**——我的決策碼有「固定受益人」分支,但現行卡表沒有觸發它)。
- 兩臂是否「用關係」仍只差 p2_decision 步驟 3;出牌規則兩臂相同。但補血/輸血付血與折損會改變局面,兩臂受影響程度不同(這正是要量的),不是公平性缺陷。
- 抽牌 RNG(種子 1000+變體)讓兩臂手牌序列相同,但與哪一場、哪一變體綁定;換種子規則數字會變,未掃種子敏感度。
- 樣本小且不獨立(8 個旋鈕變體、決定性),單格差 1 局不可解讀。非完整宿主鏈(不含 BattleController/UI);起始好感度為各場起始關係;其他卡一律不打,因此牌組對戰力的其他貢獻(屬性卡、直傷)未計入。
- 規則 5:本工具屬原型,數字進設計文件需附檔案路徑與原始輸出。
