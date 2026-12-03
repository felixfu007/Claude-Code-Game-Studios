# Story 031:補血卡上線(card_23 / card_24 放入 + 通用輸血改零代價 + card_25)

> **Epic**: `production/epics/skill-card-system/EPIC.md`
> **Status**: 程式完成,待 AC-9/AC-10 真人試玩(2026-12-03 `fe05f68`;裁決 `docs/reviews/rulings-2026-12-03.md` 第 25 列)(原狀態:Ready(2026-12-03 管理者核准規格寫入;裁決逐字 `docs/reviews/rulings-2026-12-03.md` 第 7~13 列))
> **Type**: Logic + Config/Data
> **Estimate**: M —— 預期 1.5 天(樂觀 1 / 悲觀 3;悲觀情境 = 第 4 節前提 1 或 2 不成立、須改 `src/gameplay/cards/`)。粗估,未驗證
> **規格(權威)**: `design/quick-specs/healing-cards-rollout.md`(有出入以該檔為準,本單不複述欄位值)
> **測試證據**: `tests/integration/gameplay/cards/healing_cards_rollout_data_test.gd`(AC-1~4、7、8)、
> `tests/unit/gameplay/cards/card_heal_rollout_test.gd`(AC-5、6)

## 要做什麼

1. vs02~vs05 四份卡表各加 card_23 / card_24 / card_25,card_14 改值 —— **逐列照抄規格第 1 節與第 3 節的貼用列**,不要手打。vs01 不動。
2. 四份 `vsNN_card_text.txt` 各補 card_23 / 24 / 25 三列,card_14 改牌面(措辭見下節)。
3. `assets/data/campfire/default_deck.txt` 依規格第 2 節改牌組(12 張)與收藏區(5 張);檔頭第 5~6 行「card_23/24 不放」的占位註解同步改寫為本案依據。
4. 確認規格第 4 節前提 1~4;同批更新第 4 節第 5 項列出的會紅測試。
5. 新增 AC 測試(見上方測試證據路徑)。

## 牌面文字

| 卡 | 牌名 | 牌面 | 狀態 |
|---|---|---|---|
| card_23 | 緊急補血 | 徐培恩讓 {target_range} 格內缺血的藍亭萱最多回復 {effect_value} 點血<br>代價:配合折損 {cost_amount};關係冷淡時改由徐培恩付血 | 定稿措辭,來源 `design/narrative/card-face-text-14-2026-11-18.md` 第 45 行,數字改記號 |
| card_24 | 順手包紮 | 秦亦柔讓 {target_range} 格內缺血的董振豪最多回復 {effect_value} 點血<br>代價:配合折損 {cost_amount};關係冷淡時改由秦亦柔付血 | 同上,第 46 行 |
| card_14 / card_25 | 輸血(兩張同名) | 徐培恩讓 {target_range} 格內缺血的一名隊友(不含自己)最多回復 {effect_value} 點血,不需付出代價 | 🔴 **草稿,待 narrative-director 確認** |

- 現行 card_14 牌面(`vs02_card_text.txt` 第 28 行)逐字:`徐培恩讓 {target_range} 格內缺血的隊友最多回復 {effect_value} 點血` —— 未寫「不付代價」,也未寫「不含自己」。
- 草稿的「不含自己」依賴前提 2 成立;若實測補得到自己,刪去這四字並回報,**不要為了配合牌面改程式**。
- ⚠️ 規格第 1 節已登記:card_23/24 的「關係冷淡時改由…付血」與程式「僅 NONE(平淡)付血、NEG 付折損」是否一致,待 narrative-director 確認。本單照定稿措辭先上,不自行改字。
- 牌面一律用 `{}` 記號,**不得寫死數字**(AC-2)。實作前先查 `CardText` 支援的記號清單,確認 `{cost_amount}` 存在;不存在就回報,不要自創。

## Acceptance Criteria(引自規格第 5 節)

- [ ] **AC-1** vs02~vs05 的 cards 表各含 card_23/24/25(各 16 欄),欄位與規格第 1、3 節貼用列逐欄相同;vs01 不含。
- [ ] **AC-2** 四份文字表各有三卡牌名與牌面;`CardText.render` 後無殘留 `{}`,牌面無寫死數字。
- [ ] **AC-3** `default_deck.txt` 載入成功(無重複 id);deck 為 12 張,含 card_14、25、23,不含 15、18、24;collection = 19, 21, 24, 15, 18。
- [ ] **AC-4** card_14 與 card_25 的欄位除 id 外逐欄相同,且 cost_type=NONE、cost_amount=0、effect=5、range=1。
- [ ] **AC-5** 打輸血:付款人 HP 不變、無折損;目標回復 min(5, 缺血量);距離 2 格拒絕;目標滿血拒絕。
- [ ] **AC-6** 打 card_23:關係態 POS 或 NEG 時付款人折損 1、HP 不變;NONE 時付款人扣 `hp_cost_none` 血、夥伴不扣。補 min(12, 缺血量),距離 4 格拒絕。
- [ ] **AC-7** 守線資料測試:`card_23.effect_value >= 2 * card_14.effect_value` 且 `card_24.effect_value >= 2 * card_14.effect_value`(四份卡表各驗)。
- [ ] **AC-8** card_14 與 card_25 的 effect_value 相等(防兩張漂移)。
- [ ] **敏感度證明**(常駐 `test_sensitivity_proof_*`):①把 card_14 effect 改 6 → AC-7 紅(card_24 剛好壓線,這是本單最該抓的回歸) ②把輸血改回付血 → AC-5 紅。
- [ ] **交付前全套**(`TEST_TIMEOUT_SEC=2400`),回報貼引擎自己的 `ENGINE EXIT` 與 `Overall Summary` 原始三行;不得只說「測試通過」。

**不屬本工單**:AC-9(玩家會為補血改走位)、AC-10(電腦對戰勝率比較)為試玩/量測,由後續工作處理;規格第 4 節第 6 項(電腦對戰會打補血卡)已於 `f01c3b2` 處理,本單不動 `prototypes/`。

## Affected Files(實作者可直接改的範圍 —— CLAUDE.md 2026-10-12 裁決)

**資料檔**(本單核心):
- `assets/data/cards/vs02_cards.txt`、`vs03_cards.txt`、`vs04_cards.txt`、`vs05_cards.txt`
- `assets/data/cards/vs02_card_text.txt`、`vs03_card_text.txt`、`vs04_card_text.txt`、`vs05_card_text.txt`
- `assets/data/campfire/default_deck.txt`

**既有測試(規格第 4 節第 5 項,路徑已 Glob 實查)**:
- `tests/integration/gameplay/cards/card_table_id_consistency_test.gd` —— `_SPEC` 改 card_14、補 card_23/24/25;「14 列」改 17;刪「card_23/24 不得入表」斷言;🔴 **檔頭第 11~12 行**(2026-11-19 裁決「補血卡待營火/牌組編輯批」)改寫為「本案兌現該延後,依 2026-12-03 裁決第 9 列」,保留原裁決日期作紀錄
- `tests/unit/campaign/campaign_deck_test.gd` —— 預期牌組、收藏區
- `tests/unit/campaign/campaign_card_resolver_test.gd` —— 總數 14 → 17
- `tests/integration/ui/deck/deck_edit_screen_test.gd` —— 總數 14 → 17
- 規格行號為靜態判斷、未實跑;**以實際跑出的紅燈為準**,紅在上列以外的測試檔先回報。

**新測試檔**:
- `tests/integration/gameplay/cards/healing_cards_rollout_data_test.gd`
- `tests/unit/gameplay/cards/card_heal_rollout_test.gd`(若既有 `card_heal_and_buff_test.gd` 已有可沿用的夾具,可併入該檔,於回報說明)

**程式檔 —— 🔴 僅在規格第 4 節前提 1(HEAL + cost NONE 出牌支援)或前提 2(付款人陣亡/超距不可打、不能補自己)不成立時**:
- `src/gameplay/cards/card_cost_plan.gd`、`src/gameplay/cards/card_play_session.gd`、`src/gameplay/cards/card.gd`
- 補血目標挑選若在畫面層:`src/ui/battle/battle_screen.gd`(只限補血目標篩選)
- 動到程式前先在回報寫明「哪個前提不成立、證據是哪條測試或哪行程式」。上列以外的程式檔,比照文件須先問。

## 注意事項

- **strings 不在本工單**:牌名與牌面在 `vsNN_card_text.txt`,不在 `assets/data/locales/strings.csv`;本單不應動 strings。若發現手牌/牌組編輯畫面需要新字串,停下回報。
- **改卡表後必跑全套**:卡表被多處以資料驅動讀取(戰鬥、營火、牌組編輯、id 一致檢查),單檔測試看不出連鎖紅燈。
- **id 碰撞**(前提 3):確認 `src/gameplay/campfire/campfire_card_namer.gd` 的 `ID_PREFIX` 不可能產生 `card_25`;寫進回報即可,不必加測試。
- **同名雙卡顯示**(前提 4):手牌與牌組編輯畫面各看一次兩張「輸血」並存是否正常;屬 UI 觀察,截圖放 `production/qa/evidence/story-031/`(上班時段不開窗,依管理者規定排在午休或下班)。
- 資料檔一律 `.txt`,不得用 `.csv`。
- `prototypes/protocol2-computer-measure-v5/` 不屬本單範圍。

## 連帶文件(擁有者處理,本單不改)

- `production/epics/skill-card-system/EPIC.md` 加列 —— 由協調者請示後處理。
- card_14/25 牌面草稿、card_23/24「關係冷淡」措辭 —— narrative-director 確認。
