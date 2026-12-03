# 路線 C:後期壓力調整(vs04 / vs05)快速規格

> 狀態:草案,供程式人員在 `prototypes/` 複製名冊套用。**不改任何正式檔。**
> 依據:`docs/reviews/rulings-2026-12-03.md` 第 5、6 列;前置驗證 `prototypes/affinity-ab-check-2026-12-03/README.md`
> (五場電腦對戰 ignore 25/40、use 38/40;vs04 7/8→8/8,vs03、vs05 差距大)。
> 標記:「未查證」= 我沒讀到證據,不可當事實引用。
>
> 🔴 **2026-12-03 採用結果(加註,原文保留)**:本檔推薦的候選 C(vs04 +10%、vs05 +20% 加首領)**未採用**。
> 管理者裁決 `docs/reviews/rulings-2026-12-03.md` 第 17 列逐字:「第 5 場敵人 +5%,第 4 場不動、不加首領(設計師推薦)」。
> 實際做法:**只改 vs05 敵方五列為 +5%**(E1 25/15/7、E2 21/14/6、E3 19/15/4、E4 24/14/6、E5 26/15/7;取自
> `prototypes/route-c-sweep-2026-12-03/rosters/vs05_p5.txt`,提交 `b62759d`);**vs04 不動、無首領、無第 11 列、`strings.csv` 不動**。
> 量測依據 `prototypes/route-c-with-heal-2026-12-03/README.md`(含補血卡、預設牌組,原向+翻轉合併 16 局:ignore 6、use 12)。
> 第 1 節「每臂 8 局」門檻**未被當作判準**;實際採用的是設計師提案的 16 局合併判準(「use − ignore ≥ 6/16 且 use ≥ 10/16」),
> 該判準是看到數據後才訂的,管理者知情選擇(裁決紀錄第 17 列下方揭露)。第 2~4 節的候選表與首領草稿保留作紀錄,**不得當成現行數值引用**。

## 0. 先釐清:要改的是哪一種(查證結果)

- `tactical-combat-system.md` 公式二:`enemy_stat = ceil(player_baseline_stat × (1 + enemy_advantage_pct))`,起始值 0.20。
- 但該檔第 249 行寫基準值「來自尚未設計的單位數值表」,第 207 行寫 `CombatRules.enemy_stat()` 無呼叫端、
  「roster 是否已預先套用縮放,未查證」。**我方哪個單位對應哪個敵人的基準規則,文件沒寫。**
- 結論:本規格採**直接改名冊數值**(不動程式)。下列數字是「現行敵人值 × (1+p),ceil」的**近似**,
  不是公式二的嚴格套用(基準取我方單位才是);要不要嚴格化是日後裁決。**傷害公式的細節(減傷、好感度加成)我未重讀,候選強度為手算估計,未查證。**

## 1. 量測目標(設計提案,待管理者確認)

量測工具:`prototypes/protocol2-computer-measure-v4/protocol2_runner.gd`(`--arms=ignore,use`,每臂 8 局)。

| 關卡 | 現況 | 目標:ignore(忽視關係) | 目標:use(運用關係) | 差距 |
|---|---|---|---|---|
| vs04 | ignore 7/8、use 8/8 | **≤ 4/8** | **≥ 6/8** | ≥ 3 局 |
| vs05 | 未取得逐臂數字(只知差距大) | **≤ 3/8** | **≥ 5/8** | ≥ 3 局 |

理由:
1. 8 局的抽樣誤差約 ±2 局,差距 < 3 局無法與雜訊區分;故以「差距 ≥ 3」為硬條件。
2. use 不得低於 5/8,否則是「單純更難」(路線 A 最大風險:兩臂一起輸),不是「關係變必需」。
3. ignore 不要求 0/8:電腦忽視關係仍會偶然贏,0 反而代表牆;要的是「明顯吃虧」。
4. vs05 允許 use 比 vs04 低一檔,對應難度鋸齒(vs05 為弧線頂點)。
5. 限制:電腦打法不等於玩家行為;每臂 8 局只能看方向,不能宣稱顯著。

## 2. 數值候選(名冊欄位:`id,code_name,faction,hp_max,atk,def,mp,min_range,max_range,start_x,start_y,,kind`)

我方列(1~5)與座標、mp、射程一律不動。只列 ENEMY 列的 hp/atk/def。mp、射程、座標沿用現行。

### 候選 A:vs04、vs05 皆 +10%(ceil)
| 單位 | 現行 hp/atk/def | 候選 A |
|---|---|---|
| E1 | 23/14/6 | 26/16/7 |
| E2 | 20/13/5 | 22/15/6 |
| E3 | 18/14/3 | 20/16/4 |
| E4 | 22/13/5 | 25/15/6 |
| E5 | 24/14/6 | 27/16/7 |
首領(vs05,A):`11,首領,ENEMY,36,18,8,4,1,1,10,3,,melee`

### 候選 B:vs04、vs05 皆 +20%(ceil,文件起點)
| 單位 | 現行 | 候選 B |
|---|---|---|
| E1 | 23/14/6 | 28/17/8 |
| E2 | 20/13/5 | 24/16/6 |
| E3 | 18/14/3 | 22/17/4 |
| E4 | 22/13/5 | 27/16/6 |
| E5 | 24/14/6 | 29/17/8 |
首領(vs05,B):`11,首領,ENEMY,42,20,9,4,1,1,10,3,,melee`

### 候選 C(推薦先試;🔴 2026-12-03 未採用,見檔頭加註):階梯式 —— vs04 取 +10%(= 候選 A 的表),vs05 取 +20%(= 候選 B 的表)
- vs04:E1~E5 用候選 A 表,**不加首領**。
- vs05:E1~E5 用候選 B 表,加首領 `11,首領,ENEMY,40,19,8,4,1,1,10,3,,melee`。
- 理由:vs04 現況 use 8/8,小幅即可;vs05 是頂點,需要較大幅度。這也符合鋸齒難度曲線。

### 首領列共通說明
- 沿用既有 `melee`,不新增種類,避開新 AI 與新棋子圖(路線 C 的前提)。
- 座標 (10,3):查 `assets/data/levels/vs05_terrain.txt`,第 4 列第 11 欄為 `.`(成本 1 空地),
  且現行無單位占用(E4 在 (9,3)、E3 在 (10,2))。地形檔寬 13、高 6,已讀。
- mp=4(小於 E1/E5 的 6):首領守後方,不主動衝出缺口。是否過弱/過強,待量測。
- 敵人由 5 增為 6 只影響 vs05;AI 對 6 隻是否有行動順序/上限問題:**未查證**。
- 首領是第六名敵人:vs05 檔頭原寫「新數值設計須先有 unit-stats 校準」——本規格即該設計,**須管理者確認**後才進正式名冊。

### 量測順序建議
先 C(兩關各一次),再依結果決定是否回頭跑 A/B。判讀以第 1 節表為準,先鎖門檻再看數字。

## 3. 首領的玩家可見文字(草稿,不寫入 `strings.csv`)

查到的現況:`strings.csv` 只有 `battle.enemy_kind.melee,裂殼`、`.mid,垂鉤`、`.ranged,聽環`、`.unknown,敵兵`;
`design/narrative/enemy-monsters-concept-2026-11-13.md` 第 19 行寫「沒有 boss、沒有第六種」。
**`code_name`(如「首領」)是否顯示給玩家:未查證**(我只在戰鬥日誌的 `battle_controller.gd` 看到它被用於日誌字串)。

若首領沿用 `melee`,畫面上會顯示為「裂殼」,玩家看不出差異。要讓玩家知道這是首領,需新增文字,但**文案與設定歸 narrative-director**:

| 字串鍵(草擬) | 文案草稿 | 用途 |
|---|---|---|
| `battle.enemy_boss.name` | 裂殼首領 | 首領的顯示名(草稿,與敘事設定衝突時以敘事為準) |
| `battle.enemy_boss.hint` | 比一般敵兵更硬,守在據點深處。 | 選取提示 |

另:是否需要「依 code_name 或 id 判斷首領」的顯示邏輯,屬程式改動,**本規格不假設**;可先用零文字版本量測,文案待管理者確認要不要有首領。

## 4. 會碰到的檔案與測試

改動檔(若採用):
- `assets/data/units/vs04_roster.txt`(ENEMY 列 6~10 數值)
- `assets/data/units/vs05_roster.txt`(ENEMY 列 6~10 數值 + 新增第 11 列)
  —— 🔴 2026-12-03 實際只改了 ENEMY 列 6~10(+5%),**vs04 未改、未新增第 11 列**(提交 `b62759d`);另新增資料測試
  `vs05_enemy_stronger_than_vs04_test.gd`(vs05 E1~E5 各項不低於 vs04 同 id)。
- (可選)`assets/data/locales/strings.csv`(第 3 節兩列;改了要重匯入)
- 設計文件:`design/gdd/game-concept.md` 第 68 行的校準義務(兌現)、核心句改為後期成立 —— **本規格不改**。

引用 vs04/vs05 名冊的測試(原始 grep,不含數字假設):

```
$ Grep "vs0[45]" tests/  (count)
tests\unit\campaign\campaign_card_resolver_test.gd:7
tests\integration\gameplay\cards\card_table_id_consistency_test.gd:3
tests\integration\ui\battle\battle_screen_confirmed_deck_test.gd:2
tests\unit\gameplay\units\roster_enemy_kind_integrity_test.gd:1
tests\integration\ui\shell\campaign_all_missions_load_test.gd:1
tests\unit\gameplay\cards\card_text_template_test.gd:3
tests\unit\gameplay\cards\card_text_test.gd:3
tests\integration\ui\shell\support_conversation_transition_flow_test.gd:1
$ Grep "vs0[45]" src/  (count)
src\gameplay\campaign\campaign_card_resolver.gd:1
```

斷言敵人數值字面值的檢查(`hp_max|\.atk\b|\.def\b|E[1-5]`,掃上述 6 個檔,另單獨掃 `campaign_card_resolver_test.gd`):
`card_text_test.gd` 命中 2 行,內容是 `String.chr(0x7532)…`(甲乙丙字元),**不是敵人數值**;其餘零命中。
結論:**目前查不到斷言 vs04/vs05 敵人數值字面值的測試。**
未查證:`campaign_card_resolver_test.gd` 的 7 處引用我只查了數值欄位零命中,沒逐行讀;
「敵人數 = 5」之類的隱含斷言(例如 `roster_enemy_kind_integrity_test.gd` 迴圈驗 kind 欄)新增第 11 列是否通過,**未查證** —— 該測試驗 12 欄 kind,首領列照現行格式(含 `,,melee`)應可通過。
`prototypes/` 內其他引用這兩份名冊的原型是否受影響:未掃。

驗收提醒:正式採用前須跑全套並貼 `ENGINE EXIT` 與 `Overall Summary`(CLAUDE.md 硬性義務);名冊是資料檔,不涉及 `.csv` 副檔名規則。
