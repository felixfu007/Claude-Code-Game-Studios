# protocol2-computer-measure-v6(v5 + 加大局數 + 會打攻擊類卡)

狀態:concluded(工具完成 + 一次量測)。依管理者 2026-12-03 裁決第 39 列。v5 資料夾原封不動;只在本資料夾寫檔,`src/`、`assets/`、`tests/`、文件皆未動。

## 與 v5 的差異(`diff ../protocol2-computer-measure-v5/protocol2_runner.gd protocol2_runner.gd` 可查;`p2_decision.gd` 未動)
新增參數,**預設全部等於 v5 行為**:
| 參數 | 作用 | 預設 |
|---|---|---|
| `--deck=default` | 營火預設牌組 12 張(`CampaignDeck.from_text(default_deck.txt)` + `CampaignCardResolver.cards_for_battle(2, deck)`,與 heal-ab-check 同路徑;只 level>=2 生效) | 關 |
| `--atk-floor=N` | 開啟「打攻擊類卡」;N = 付血者付完血後血量須 >= N% 最大血量。0 = 關 | 0(關) |
| `--seeds=S` | 抽牌種子數:種子 = 1000 + 變體 + 100×種子序號(序號 0 即 v5 的種子) | 1 |
| `--perms=P` | 我方行動順序排列數:在 v5 的順序(k2 正/反)上再取第 n 個字典序排列(n=0 即 v5 順序) | 1 |
`--seeds` 或 `--perms` 有給時,`RESULT` 行尾多 ` seed=i perm=j`;`--atk-floor>0` 時多印 `ATKPLAY`(每次出牌)與 `ATKSUM` 行。其餘輸出與 v5 相同。

## 1. 局數與「實際有幾種不同的對局」
**差異來源(結算全程無 RNG,禁令 `rng_in_combat_settlement` 遵守)**:全部在決策端/開局端:
- v5 原有 8 個旋鈕變體(安全門檻 k1、我方行動順序正反 k2、第 1 回合禁移動 k3)。
- 抽牌序:`CardDeck` 的洗牌 RNG(「牌面隨機」,是專案准許的隨機;結算本身仍完全決定性)。**只在手牌內容會影響決策時才造成差異**。
- 我方行動順序的其他排列(5 人最多 120 種,本次取前 3 種:序號 0、1、2)。
- 攻擊卡出牌是否開啟。
**局數**:每場每臂 8 變體 × 4 種子 × 3 排列 = **96 局**(兩臂 192 局;v5 是每臂 8 局)。再多只是同樣三個旋鈕的更多取值,不增加新的差異種類。
**實際不同的對局**(用結果指紋計:勝負、回合數、瀕死數、phi_avg、各單位最終血量、守護計數、中止原因 皆相同才算同一種;**這是「終局」指紋,不是逐步軌跡**)。見下表 distinct 欄:
- 攻擊卡關閉:每臂每場 **26~30 種**(96 局裡約 3 分之 1 不同,其餘是重複——種子與排列在牌組不影響決策時不改變對局)。
- 攻擊卡開啟:每臂每場 **50~77 種**(vs01 沒有攻擊卡,24 種)。
結論:樣本確實比 v5 多得多,但**仍不是 96 個獨立樣本**——是同一決定性系統的 96 個旋鈕組合,其中許多重複;勝率是「在這些旋鈕組合上的比例」,不是機率估計。

## 2. 攻擊類卡的決策規則(本工具自己的規則,兩臂完全相同)
時機:每回合第一個我方單位行動前,先跑 v5 補血規則,再跑本規則;手牌中每張 `DIRECT_DAMAGE`/`COMBO_DAMAGE` 依手牌順序各試一次,同回合最多 10 次。
1. `session.is_card_playable(card)` 為否就略過(射程、視線、指定單位存活、付血能否負擔、折損上限 全由 `CardPlaySession` 判定,原型未重寫)。
2. 付血者:牌面已指定者用之;未指定者(card_13)從 `legal_targets()` 取「付完血後血量最高」者。付血者付完 HP 代價後須 `hp×100 >= atk-floor×hp_max`(本次 50)。雙人折損(PAIR,card_22)無 HP 代價,不受此限。
3. 敵人:`legal_targets()`(session 用的同一個 `can_attack` 判定)中,優先「能擊殺」者(直傷以 `min(effect_value, hp) >= hp`;合擊以 2×effect_value 估),否則傷害最大,再依較低血量、較小 id。
4. 直傷:只有「能擊殺」或「預期傷害 >= 付出的 HP」才打;合擊:有合法敵人就打。
5. 擊殺時掛上 `attach_kill_hook`(與 `BattleController` 同:`TurnOrder.remove_unit`),讓死亡單位在同一提交窗內離開行動序。
6. 棄牌政策(攻擊開啟時才改):先棄「既非補血也非攻擊」的牌,避免白白棄掉要打的牌。
7. 其他卡(屬性、好感度寫入)仍一律不打。
真值來源:`Card.Category`、`CardPlaySession` 各方法、`CardCostPlan`;距離、傷害數字、擊殺判定全由引擎類別算。**未重新實作任何戰鬥規則**;預估傷害 `min(effect_value, hp)` 用於挑目標,是我抄自 session 的 `_damage_for_hp` 公式(不影響結算,只影響挑誰)。
這條規則簡單、不求最優:沒有看威脅、沒有留牌待用、不考慮付血者下一回合會不會被集火。

## 3. 回歸對照(新功能全關 = v5 逐局相同)
腳本 `run_equiv.sh`;原始輸出在 `equiv/`。方法同 v5:v5 與 v6 同機同 HEAD 各跑一次(v6 全用預設參數),濾掉 `HEADER`、`DECKSRC`、引擎橫幅後 `cmp`。
- 表內卡牌(v5 vs v6,`--heal-thr=0` 與 `50`,vs01~vs05,各 16 局 RESULT,含 HEALSUM/SIGSUM/GUARDSUM/DONE/ENGINE EXIT)。
- 預設牌組(heal-ab-check 的 `heal_runner.gd --deck=default` vs v6 `--deck=default`,vs02~05,`--heal-thr=50`;因 heal_runner 的 HEALPLAY 多印 cost 欄,只比 RESULT/SIGSUM/GUARDSUM/DONE/ENGINE EXIT)。
`equiv/cmp_results.txt` 原始內容:
```
TABLE L1 thr=0 IDENTICAL (16 RESULT)
TABLE L1 thr=50 IDENTICAL (16 RESULT)
TABLE L2 thr=0 IDENTICAL (16 RESULT)
TABLE L2 thr=50 IDENTICAL (16 RESULT)
TABLE L3 thr=0 IDENTICAL (16 RESULT)
TABLE L3 thr=50 IDENTICAL (16 RESULT)
TABLE L4 thr=0 IDENTICAL (16 RESULT)
TABLE L4 thr=50 IDENTICAL (16 RESULT)
TABLE L5 thr=0 IDENTICAL (16 RESULT)
TABLE L5 thr=50 IDENTICAL (16 RESULT)
DECK L2 thr=50 IDENTICAL (16 RESULT)
DECK L3 thr=50 IDENTICAL (16 RESULT)
DECK L4 thr=50 IDENTICAL (16 RESULT)
DECK L5 thr=50 IDENTICAL (16 RESULT)
ALLDONE
```
另一項對照:加大局數的大批次裡 `seed=0 perm=0` 那 16 局,與沒給 `--seeds/--perms` 的 v6 預設跑(`equiv/v6_L{2..5}_deck.txt`)逐局相同(去掉尾端 seed/perm 欄後排序 `cmp`):`slice L2 IDENTICAL 16`、`L3 16`、`L4 16`、`L5 16`(vs02~05,`--atk-floor=0`)。
**未證明的**:攻擊卡開啟時沒有「與 v5 相同」的對照物(v5 不會打);它的正確性靠 `ATKPLAY` 行(例:`ATKPLAY arm=use v=0 round=2 card=card_13 caster=3 enemy=8 enemy_hp=18->0 dmg=18 killed=true cost_kind=HP cost_amount=8`)與全部 18 次引擎 `ENGINE EXIT` 為 0、log 無 ERROR/SCRIPT/WARNING/FATAL 行(`grep -c "ERROR\|SCRIPT\|FATAL\|WARNING" run_output.txt` → 0)。我沒有逐次比對每個傷害數字與手算。

## 4. 量測:vs01~vs05 × 用/不用關係 × 原方向/翻轉
跑法(cwd = repo 根目錄,headless,未執行 `--import`):`bash prototypes/protocol2-computer-measure-v6/run_all.sh`(4 個工作並行,約 40~50 分鐘;每工作輸出 `out/<名>.txt`,合併為 `run_output.txt`)。統計:`awk -f tally.awk run_output.txt`(輸出存 `tally_output.txt`)。
設定:門檻 `--heal-thr=50`(補血規則同 v5);vs02~05 用預設牌組 12 張(翻轉版以 vs02 卡表為目錄,同 heal-ab-check);`--seeds=4 --perms=3`,8 變體 → 每臂 96 局。每場分「攻擊卡關(atk0)」與「攻擊卡開(atk50)」;vs01 卡表沒有任何攻擊/補血卡(vs01 只有 8 張屬性/好感度卡),攻擊開關無作用,只跑一次(標 atk_floor=50,實際 plays=0)。翻轉 = 地形上下反轉 + 名冊 y 座標 5−y;vs02~05 沿用 `prototypes/heal-ab-check-2026-12-03/flip/`,vs01 的翻轉檔是我新產生(`flip/vs01_*`:`tac` 反轉地形、awk 改名冊第 11 欄)。

勝率(勝/96 局,96 = 8 變體 × 4 種子 × 3 排列;「不同」= 終局指紋種類數):
| 場 | 方向 | 攻擊卡 | 不用關係 勝 | 用關係 勝 | 不同 不用/用 | 攻擊卡出牌數 不用/用 | 擊殺 不用/用 |
|---|---|---|---|---|---|---|---|
| vs01 | 原 | 無此卡 | 84 (87.5%) | 92 (95.8%) | 24/24 | 0/0 | 0/0 |
| vs01 | 翻 | 無此卡 | 88 (91.7%) | 88 (91.7%) | 24/24 | 0/0 | 0/0 |
| vs02 | 原 | 關 | 68 (70.8%) | 96 (100%) | 26/30 | 0/0 | 0/0 |
| vs02 | 原 | 開 | 69 (71.9%) | 94 (97.9%) | 57/76 | 94/155 | 18/36 |
| vs02 | 翻 | 關 | 88 (91.7%) | 76 (79.2%) | 26/23 | 0/0 | 0/0 |
| vs02 | 翻 | 開 | 90 (93.8%) | 85 (88.5%) | 50/77 | 70/147 | 20/49 |
| vs03 | 原 | 關 | 51 (53.1%) | 84 (87.5%) | 30/29 | 0/0 | 0/0 |
| vs03 | 原 | 開 | 60 (62.5%) | 84 (87.5%) | 70/54 | 127/107 | 48/52 |
| vs03 | 翻 | 關 | 76 (79.2%) | 76 (79.2%) | 26/27 | 0/0 | 0/0 |
| vs03 | 翻 | 開 | 74 (77.1%) | 92 (95.8%) | 73/66 | 140/146 | 47/54 |
| vs04 | 原 | 關 | 77 (80.2%) | 92 (95.8%) | 28/27 | 0/0 | 0/0 |
| vs04 | 原 | 開 | 73 (76.0%) | 90 (93.8%) | 59/68 | 81/127 | 28/51 |
| vs04 | 翻 | 關 | 72 (75.0%) | 96 (100%) | 27/27 | 0/0 | 0/0 |
| vs04 | 翻 | 開 | 74 (77.1%) | 94 (97.9%) | 58/74 | 113/145 | 44/62 |
| vs05 | 原 | 關 | 26 (27.1%) | 74 (77.1%) | 30/26 | 0/0 | 0/0 |
| vs05 | 原 | 開 | 29 (30.2%) | 87 (90.6%) | 60/55 | 91/108 | 31/49 |
| vs05 | 翻 | 關 | 76 (79.2%) | 88 (91.7%) | 30/26 | 0/0 | 0/0 |
| vs05 | 翻 | 開 | 88 (91.7%) | 87 (90.6%) | 68/59 | 148/120 | 39/50 |
原始:`run_output.txt`(每場 `=== 名 ===` 區塊,192 條 RESULT;`ENGINE EXIT` 18 個皆 0),表格由 `tally_output.txt` 逐列抄來。
(「用關係 − 不用關係」在原方向 atk 關:vs02 +28、vs03 +33、vs04 +15、vs05 +48 局;atk 開:vs02 +25、vs03 +24、vs04 +17、vs05 +58。**這些差是否有意義我沒有做統計檢定;因樣本不獨立,請勿當機率讀。**)

## 限制(誠實清單)
- 96 局不是獨立樣本;見第 1 節,實際不同的終局只有約 24~77 種。「攻擊卡關」時種子與排列對結果影響很小(26~30 種),所以關閉時多出的局數大多是重複。
- 兩個我自己的規則(補血門檻 50%、攻擊付血下限 50% 與「傷害 >= 付血」)都只掃了一個值,沒有掃參數;攻擊卡開啟後的勝率會隨這些值變。
- 攻擊卡出牌規則兩臂相同,但付血會讓我方血量下降、擊殺會改變局面,兩臂受影響不同,這是要量的東西,不是公平性缺陷。
- vs01 沒有攻擊卡,vs01 的「攻擊關/開」不存在;vs01 翻轉檔是新產生的,未與別處核對過。
- 翻轉版用 vs02 卡表當牌組目錄(沿用 heal-ab-check 做法);牌組內卡的 id 與數值對 vs02~05 相同。
- 終局指紋不等於逐步軌跡;兩局可能終局相同但過程不同(反之不會)。
- `vs02_orig` atk 開 比關 use 少 2 勝(94 vs 96)等小差異:單格差幾局不可解讀。
- 抽牌 RNG 只用在抽牌(牌面隨機),結算無 RNG;但「抽牌種子」本身是我選的 1000+…規則,換規則數字會變。
- 非完整宿主鏈(不含 BattleController/UI);起始好感度為各場起始關係;屬性卡與好感度寫入卡仍不打。
- 規則 5:本工具屬原型,數字進設計文件需附檔案路徑與原始輸出。
- 沒有需要改正式程式碼才能做的項目。
