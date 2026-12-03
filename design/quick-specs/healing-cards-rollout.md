# 補血卡推出規格(card_23 / card_24 放入 + 通用輸血改零代價)

> 狀態:**已核准**(管理者 2026-12-03「核准寫入(推薦)」,第二張輸血「同名「輸血」(推薦)」;逐字見 `docs/reviews/rulings-2026-12-03.md` 第 12、13 列)。依第 7~11 列改版。
> 依據:`healing-necessity-creative-director-2026-12-03.md`(方案乙+丙)、`healing-costless-eval-creative-director-2026-12-03.md`(方案甲)、
> `healing-cards-code-facts-lead-2026-12-03.md`(程式現況,靜態讀取、未實跑)。
> 第 2、3 節列的是實作時要動的變更清單。
> 角色對照(`vs02_roster.txt`):1 甲=藍亭萱 HP30 DEF8、2 乙=徐培恩 HP26 DEF6、3 丙=董振豪 HP22 DEF7、4 丁=秦亦柔 HP26 DEF6、5 戊 HP30 DEF8。

## 1. 關係補血卡 card_23 / card_24(裁決第 9、10 列)

欄位順序照 `vs01_cards.txt` 第 81 行(16 欄),可直接貼用:

    card_23,HEAL,0,0,0,-1,-1,0,2,ONLY,PAIR,1,12,1,3,BASE
    card_24,HEAL,0,0,0,-1,-1,0,4,ONLY,PAIR,1,10,3,2,BASE

| 欄位 | card_23 緊急補血 | card_24 順手包紮 | 出處 |
|---|---|---|---|
| 付款人 named | 2 徐培恩 | 4 秦亦柔 | `card-face-text-14-2026-11-18.md` 第 45~46 行 |
| 代價 | PAIR,配合折損 1 | PAIR,配合折損 1 | `card-rework-cost-and-pool-2026-11-12.md` 第 96~97 行 |
| effect_value | 12 | 10 | 同上,沿用不改 |
| partner(承受者) | 1 藍亭萱 | 3 董振豪 | 同上 |
| target_range | 3 | 2 | 同上 |

**代價規則(裁決第 10 列,等於程式現狀,不需改程式)**:關係態 POS 或 NEG → 付折損 1,不付血;
**只有 NONE(平淡)→ 由付款人付血 `card.hp_cost_none`(現為 3,`tuning_knobs.txt` 第 38 行),夥伴不付**
(`card_cost_plan.gd` / `card_play_session.gd`,依 lead 報告第 1 節)。NEG 不改付血,是管理者明確選的。
牌面文字:`card_23,緊急補血,…` / `card_24,順手包紮,…` 兩列,措辭照 `card-face-text-14` 第 45~46 行,
數字走 `{target_range}` `{effect_value}` `{cost_amount}` 記號;牌面寫「關係冷淡時改由付款人付血」與程式的「僅 NONE」
是否措辭一致,待 narrative-director 確認(程式不含 NEG)。

## 2. 放入場次與開局牌組(裁決第 9 列)

- **場次**:vs02~vs05 四份 `vsNN_cards.txt` 與 `vsNN_card_text.txt`;vs01 教學場不放。
- **開局牌組(`default_deck.txt`)**:緊急補血 card_23 進牌組;順手包紮 card_24 進收藏區。
- **「同一張卡放兩份」不可行**:`CampaignDeck.apply_text` 對重複 id 直接解析失敗(`campaign_deck.gd` 的
  `empty or duplicate card id`,且 id 檢查橫跨牌組與收藏區)。故第二張通用輸血用**新卡號 card_25**
  (全專案 grep `card_25` 零命中)。
- **牌組維持 12 張**:移出 card_15(豁出去)與 card_18(破釜沉舟),兩者皆為與關係無關的「付血換攻擊」,
  移入收藏區;新牌組 = card_11, 12, 13, 14, 25, 16, 17, 20, 22, 23, 07, 08。
  收藏區 = card_19, 21, 24, 15, 18。`deck_min/max` 8/14 不動。補血類 3/12。
- 擁有牌總數 14 → 17。

## 3. 通用輸血(裁決第 11 列:方案甲)

**新列(card_14 改值;card_25 為同內容新卡號)**:

    card_14,HEAL,0,0,0,-1,-1,0,2,ONLY,NONE,0,5,-1,1,BASE
    card_25,HEAL,0,0,0,-1,-1,0,2,ONLY,NONE,0,5,-1,1,BASE

即:cost_type NONE、cost_amount 0、effect_value 5、target_range 1、named 2(徐培恩)、partner -1(打牌時選相鄰隊友)。
card_25 牌名與牌面與 card_14 相同(同名「輸血」,管理者裁決第 13 列)。

**「5」是否約等於抵一次攻擊**(傷害 = `max(0, ATK − DEF + Φ − guard_total − hold_back)`,以下 Φ、guard、hold_back 取 0):

| 受擊者 | 被 ATK14(E1/E3/E5)打 | 被 ATK13(E2/E4)打 | 五名敵人各一擊平均 |
|---|---|---|---|
| 甲、戊(DEF8) | 6 | 5 | 5.6 |
| 丙(DEF7) | 7 | 6 | 6.6 |
| 乙、丁(DEF6) | 8 | 7 | 7.6 |

全隊平均一擊 6.6;最輕一擊 5。5 點 = 最輕一擊的 1.0 倍、平均一擊的約 0.76 倍,**未超過一次攻擊**。
未計敵方 Φ、`guard_total`、`hold_back`、卡牌修正(待 systems-designer 確認)。
出牌張數不限:兩張同回合 = 10 點,約 1.5 次平均攻擊(風險已由總監列為轉向方案丙的觸發條件)。

**與關係補血卡比較**:

| | 輸血(card_14/25) | card_23 緊急補血 | card_24 順手包紮 |
|---|---|---|---|
| 付款人 | 乙 | 乙 | 丁 |
| 付出 | 無 | POS/NEG:折損 1;NONE:付 3 血 | 同左(付款人為丁) |
| 回復 | 最多 5 | 最多 12 | 最多 10 |
| 回復量倍數(對通用) | 1.0 | **2.4** | **2.0** |
| 距離 | 1 格 | 3 格 | 2 格 |
| 承受者 | 任一相鄰隊友(不含自己,待確認) | 限藍亭萱 | 限董振豪 |

🔴 **守線(總監要求「至少 2 倍」)**:card_24 為 **2.0,剛好壓線、零餘裕**;通用輸血只要加到 6,card_24 即破線。
之後要加通用補血,必須先調高關係卡,不是反過來。此守線須變成資料測試(AC-7)。

## 4. 前提(待程式人員 / 敘事確認)

1. `HEAL` + `cost_type=NONE` 是否被出牌流程支援(lead 報告只驗過 HEAL+PAIR、HEAL+HP)。
2. 付款人(乙)陣亡或距離受傷者超過 1 格時,輸血是否不可打;補血是否排除施放者自己(`card-face-text-14` 第 3 行寫 c04 不能補自己)。
3. 營火執行期產生的卡的 id 命名規則是否可能撞 card_25(營火卡 id 為 `camp_r…`,見 `src/gameplay/campfire/campfire_card_namer.gd` 的 `ID_PREFIX`;協調者判斷不會撞,實作時確認)。
4. 兩張同名同效果的卡在手牌、牌組編輯畫面是否顯示正常。
5. 會紅的測試(靜態判斷,未實跑),需同批更新:
   - `card_table_id_consistency_test.gd`:第 25 行 card_14 的 `_SPEC`、第 156 行「14 列」(改 17)、第 161 行「card_23/24 不得入表」、檔頭 11~12 行(2026-11-19 裁決為「補血卡待營火/牌組編輯批」,本案為兌現該延後);`_SPEC` 補 card_23/24/25。
   - 四份 `vsNN_card_text.txt` 同步補三列(id 集合一致檢查)。
   - `campaign_deck_test.gd`:第 17~19 行預期牌組、第 138 行收藏區。
   - `campaign_card_resolver_test.gd`(目錄指向 vs02)與 `deck_edit_screen_test.gd` 112/117 行的「總數 14」。改完跑全套。
6. 電腦對戰須會打補血卡才能重量勝率(已裁決順序第 2 步;工具 `prototypes/protocol2-computer-measure-v5/`)。

## 5. 驗收條件(可測)

資料/載入:
- AC-1 vs02~vs05 的 cards 表各含 card_23/24/25(各 16 欄),欄位與第 1、3 節貼用列逐欄相同;vs01 不含。
- AC-2 四份文字表各有三卡牌名與牌面;`CardText.render` 後無殘留 `{}`,牌面無寫死數字。
- AC-3 `default_deck.txt` 載入成功(無重複 id);deck 為 12 張,含 card_14、25、23,不含 15、18、24;collection = 19, 21, 24, 15, 18。
- AC-4 card_14 與 card_25 的欄位除 id 外逐欄相同,且 cost_type=NONE、cost_amount=0、effect=5、range=1。

行為:
- AC-5 打輸血:付款人 HP 不變、無折損;目標回復 min(5, 缺血量);距離 2 格拒絕;目標滿血拒絕。
- AC-6 打 card_23:關係態 POS 或 NEG 時付款人折損 1、HP 不變;NONE 時付款人扣 `hp_cost_none` 血、夥伴不扣。補 min(12, 缺血量),距離 4 格拒絕。(補上 lead 報告指出的 HEAL+PAIR+POS/NEG 測試缺口。)
- AC-7 守線資料測試:`card_23.effect_value >= 2 * card_14.effect_value` 且 `card_24.effect_value >= 2 * card_14.effect_value`。
- AC-8 `card_14` 與 `card_25` 的 effect_value 相等(防兩張漂移)。

體驗(試玩):
- AC-9 玩家會為了補血改變走位(例:「我讓徐培恩退一格去補」)。
- AC-10 電腦對戰補上打補血卡後,「不用關係」側勝率上升幅度小於「用關係」側;否則依總監改用方案丙(補 6、施放者當回合不能攻擊)。
