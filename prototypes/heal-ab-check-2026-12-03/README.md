# 補血卡上線後重量(2026-12-03)

狀態:concluded(單次量測)。只新增本資料夾;`src/`、`assets/`、`tests/`、文件皆未動;**未跑 `--import`**,只跑 headless `-s` 腳本(無視窗)。

## 問題
補血卡正式上線(card_23/24 PAIR、card_14/25 零代價補 5,`fe05f68`)後,電腦對戰兩臂(ignore/use)x 五場 x 8 變體,門檻 50% 對門檻 0(無牌基準)勝率變化;對照規格 `design/quick-specs/healing-cards-rollout.md` 的 AC-10(「不用關係」側勝率上升幅度小於「用關係」側)。

## 方法
- 量測器:`heal_runner.gd` = `prototypes/protocol2-computer-measure-v5/protocol2_runner.gd` 複本,**只多兩項**:(1) `--deck=default` 參數;(2) `HEALPLAY` 行加印 `cost_kind / cost_amount / relation`(取自 `session.preview_cost`,同 `confirm` 結算所用的方案物件)。決策仍用 v5 的 `p2_decision.gd`(未複製,載入 v5 資料夾那份)。出牌規則、棄牌政策、門檻語意與 v5 README 相同(兩臂相同;唯一出牌決策是「受益人 hp*100 ≤ 門檻*hp_max 才打補血卡」,其餘全由 `CardPlaySession` 判定)。
- **牌組來源(要求 2,查清楚的差異)**:
  - `TABLE`(v5 原本做法):整張戰鬥卡表 `assets/data/cards/vs0N_cards.txt` 全部卡都進牌池(約 14~15 張,含 card_14/23/24/25 全部補血卡)。這**不是**正式遊戲第 2 場起用的牌組。
  - `DEFAULTDECK`(`--deck=default`,本次新增):用專案真類別 `CampaignDeck.from_text(assets/data/campfire/default_deck.txt)` + `CampaignCardResolver.cards_for_battle(2, deck)`(目錄固定 `vs02_cards.txt`,與正式遊戲同路徑)。log:`DECKSRC default_deck resolved cards=12`(`run_output.txt` 第 431 行起每局一行)。預設牌組 12 張含 card_14、card_25、card_23(card_24 在收藏區,**不在** 12 張內)。第 1 場正式遊戲用固定牌表,所以 DEFAULTDECK 只跑 vs02~05。
  - 兩者的抽牌種子都是 `1000+變體`(兩臂相同)。
- 矩陣(`run_all.sh`;全部 34 次引擎執行 `ENGINE EXIT = 0`,`grep -c "ENGINE EXIT.*: 0$" run_output.txt` = 34;無 FATAL/ERROR/SCRIPT/forced_discard;結尾 `ALLDONE` 第 1696 行):TABLE 原方向 vs01~05、DEFAULTDECK 原方向 vs02~05、TABLE 與 DEFAULTDECK 的上下翻轉 vs02~05(翻轉做法同 10/29:地形列倒序、名冊 y→5−y,`flip/`);每格各跑門檻 0 與 50。
- 統計腳本 `tally.awk`(awk 對 `RESULT`/`HEALPLAY`/`HEALSUM` 行計數;非規則實作)。
- 腳本自行實作的規則:同 v5(出牌門檻、棄牌政策),無新增。

## 結果

### 勝率(勝/8;`run_output.txt` 區塊的 RESULT 行號)
| 牌組 | 方向 | 場 | thr0 ignore/use | thr50 ignore/use | thr50 出牌數 ignore/use | RESULT 行(thr0;thr50) |
|---|---|---|---|---|---|---|
| TABLE | 原 | vs01 | 6 / 8 | 6 / 8 | 0 / 0 | 1~36;42~77 |
| TABLE | 原 | vs02 | 5 / 8 | 5 / 8 | 0 / 0 | 83~118;124~159 |
| TABLE | 原 | vs03 | 2 / 6 | 3 / 7 | 2 / 6 | 165~200;206~249 |
| TABLE | 原 | vs04 | 7 / 8 | 8 / 8 | 3 / 0 | 255~290;296~334 |
| TABLE | 原 | vs05 | 5 / 8 | 6 / 8 | 5 / 0 | 340~375;381~421 |
| DEFAULT | 原 | vs02 | 5 / 8 | 5 / 8 | 0 / 0 | 427~478;484~535 |
| DEFAULT | 原 | vs03 | 2 / 6 | 3 / 7 | 3 / 6 | 541~592;598~658 |
| DEFAULT | 原 | vs04 | 7 / 8 | 7 / 8 | 1 / 0 | 664~715;721~773 |
| DEFAULT | 原 | vs05 | 5 / 8 | 6 / 8 | 1 / 0 | 779~830;836~888 |
| TABLE | 翻 | vs02 | 8 / 6 | 8 / 6 | 0 / 1 | 894~929;992~1028 |
| TABLE | 翻 | vs03 | 6 / 7 | 6 / 7 | 0 / 2 | 1091~1126;1189~1226 |
| TABLE | 翻 | vs04 | 6 / 8 | 6 / 8 | 1 / 1 | 1291~1326;1389~1426 |
| TABLE | 翻 | vs05 | 7 / 7 | 7 / 7 | 1 / 3 | 1491~1526;1589~1628 |
| DEFAULT | 翻 | vs02 | 8 / 6 | 8 / 6 | 0 / 0 | 935~986;1034~1085 |
| DEFAULT | 翻 | vs03 | 6 / 7 | 6 / 7 | 1 / 1 | 1132~1183;1232~1285 |
| DEFAULT | 翻 | vs04 | 6 / 8 | 6 / 8 | 1 / 1 | 1332~1383;1432~1485 |
| DEFAULT | 翻 | vs05 | 7 / 7 | 7 / 7 | 3 / 2 | 1532~1583;1634~1690 |
(RESULT 區間內夾有 `HEALSUM`、`DECKSRC` 行,故區間比 16 行寬。thr0 的「出牌數」全為 0,`HEALSUM plays=0`。)

### 彙總:門檻 50 比門檻 0 的勝場變化(AC-10 要的比較)
| 組 | 場數 | ignore thr0→thr50 | use thr0→thr50 | ignore 增加 | use 增加 |
|---|---|---|---|---|---|
| TABLE 原 vs01~05 | 5 | 25 → 28 /40 | 38 → 39 /40 | **+3** | **+1** |
| DEFAULT 原 vs02~05 | 4 | 19 → 21 /32 | 30 → 31 /32 | +2 | +1 |
| TABLE 翻 vs02~05 | 4 | 27 → 27 /32 | 28 → 28 /32 | 0 | 0 |
| DEFAULT 翻 vs02~05 | 4 | 27 → 27 /32 | 28 → 28 /32 | 0 | 0 |

### 出牌次數與 PAIR 實際代價(`grep -n "^HEALPLAY" run_output.txt`,共 45 次)
- 分卡(門檻 50 的全部格,依組):
  - TABLE 原:ignore card_14 3 / card_23 3 / card_25 4;use card_14 2 / card_23 2 / card_25 2。
  - DEFAULT 原:ignore card_23 4 / card_25 1;use card_14 1 / card_23 4 / card_25 1。
  - TABLE 翻:ignore card_23 1 / card_25 1;use card_14 2 / card_23 1 / card_24 1 / card_25 3。
  - DEFAULT 翻:ignore card_14 1 / card_23 2 / card_25 2;use card_23 2 / card_25 2。
- PAIR 補血卡(card_23/24)共 20 次,**全部是折損(WEAR),沒有一次付血**:`cost_kind=WEAR cost_amount=1`,關係態 POS 19 次、NEG 1 次(`grep -o "relation=[0-9]" run_output.txt | sort | uniq -c` → `relation=1` 19、`relation=2` 1、`relation=0` 25)。例:第 221 行 `card=card_23 recipient=1 recipient_hp=11->23 hp_changes=1:11->23 cost_kind=WEAR cost_amount=1 relation=1`(補 12、只有受益人 HP 變動、付款人沒掉血)。每次折損量都是 1,**未觀察到折損累積到上限(3)**,也**沒有觀察到「冷淡(NONE)改付血」的 PAIR 出牌**(此狀態沒出現)。
- card_14/25(零代價、補 5)25 次:`cost_kind=NONE cost_amount=0 relation=0`,例第 214 行 `card_25 recipient=1 recipient_hp=11->16`,付款人 HP 未動。
- **同一回合連打兩張補血**(`HEALPLAY` 同 arm/變體/回合出現第 2 次),共 **7 個回合**:
  第 236(TABLE 原 vs03 use v=5 R4)、243(vs03 use v=6 R5)、326(TABLE 原 vs04 ignore v=6 R6)、413(TABLE 原 vs05 ignore v=6 R5)、640(DEFAULT 原 vs03 use v=5 R4)、1220(TABLE 翻 vs03 use v=6 R6)、1640(DEFAULT 翻 vs05 ignore v=0 R6)。佔 45 次出牌中的 14 次。45 次出牌分散在 17 格 x 16 局裡;「是否常見」見判讀。

## 判讀(不給推薦)
1. **AC-10(ignore 增幅 < use 增幅)在原方向數據上不成立**:TABLE 原 ignore +3 > use +1,DEFAULT 原 ignore +2 > use +1;翻轉兩組兩臂都 0,既不成立也不能判定。**但這個比較被天花板壓住**:use 在原方向 vs01/02/04/05 已是 8/8(thr0),不可能再升;唯一能升的是 vs03(6→7),所以「use 增幅」最多只有 1~2。這份數據因此**不能**回答 AC-10 想問的「補血是否偏袒不用關係的一側」,只能說在可觀察範圍內,ignore 側的受益不比 use 側小,且集中在原方向的 vs03/vs04/vs05。
2. **勝率整體幾乎沒動**:34 格中只有 vs03(兩組牌 ignore +1、use +1)、vs04(TABLE ignore +1)、vs05(兩組牌 ignore +1)的原方向有變化,每次只差 1 局(8 局粒度,不可解讀為效果)。翻轉方向全部 0 變化。
3. **補血卡出牌少、且不平均**:45 次出牌 / 17 格 x 16 局;ignore 側在 vs04/05 原方向出了 8 次而 use 側 0 次(use 臂在那兩場一直贏、很少有人 ≤50%,所以沒需要),反映的是「誰受傷」而非「誰更會用牌」。
4. **同回合連打兩張**:7 個回合、涉及 14 次出牌,約佔出牌的 31%;但絕對頻率低(7 回合 / 17 格 x 16 局 x 約 4~6 回合)。是否算「常見」取決於標準,我不下結論。
5. **牌組來源差異**:DEFAULTDECK(12 張,無 card_24)與 TABLE(整表)結果在原方向趨勢相同(vs03 兩臂各 +1;vs05 ignore +1),vs04 的 ignore +1 只出現在 TABLE。出牌次數兩者相近。**差異不大,但 card_24 只在 TABLE 組出現過(1 次)**,所以 card_24 的真實表現在正式牌組路徑下未量到。

## 限制
- **樣本極小且不獨立**:每格 8 局是 8 個旋鈕變體(決定性),勝率差 1 局即全部「效果」;勝率變化是否由補血造成未逐局驗證。
- **只量了門檻 50%** 與單一種子規則(1000+變體);未掃門檻、未掃種子。
- **天花板效應**:use 側多數場已 8/8,AC-10 的「use 增幅」被結構性壓住(判讀 1)。
- **PAIR 補血只觀察到折損 1 點**:沒觀察到折損累積、NONE 狀態付血、受益人滿血被拒等情境;折損後對 Φ 的連鎖效果(`pair_wear` 影響後續站位加成)未單獨量測。
- **關係態與出牌是否由關係側決定未分離**:兩臂都用同一個出牌規則,但「用關係」臂的站位本來就會影響誰在 PAIR 距離(3 或 2)內,這是被量到的一部分,沒有拆開。
- **其他卡一律不打**(屬性、直傷、好感度寫入卡),正式遊戲玩家會打;牌組真實戰力偏低估。
- **非完整宿主鏈**(不含 BattleController/UI/營火流程/累積好感度記錄,起始關係為各場起始值);DEFAULTDECK 是用真類別解析預設牌組,但營火「編牌組」玩家調整後的牌組不在內。
- 執行期間 HEAD 為 `45bff21`(`run_output.txt` HEADER 行 `build_commit=`);34 個 HEADER 的 commit 全相同(已 grep 核對)。
- AC-10 及設計目標未經管理者確認以外的判定,本檔不給推薦。
