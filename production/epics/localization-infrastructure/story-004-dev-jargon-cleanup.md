# Story 004: 玩家可見開發用語清理

> **Epic**: 本地化(i18n)基礎設施 —— `production/epics/localization-infrastructure/EPIC.md`
> **Status**: Ready(2026-12-03)
> **Layer**: Presentation
> **Type**: Logic(資料/紀律測試,BLOCKING)+ UI(截圖,ADVISORY)
> **Estimate**: 1~1.5 天(粗估;主要成本是同步改會斷言舊字面值的測試)
> **Manifest Version**: N/A —— 本 epic 無 GDD

## Context

**目的**:清掉陌生人試玩前畫面上的開發用語(管理者裁決 `docs/reviews/rulings-2026-12-03.md` 第 24 列)。
**依據**:盤點 `docs/reviews/dev-jargon-inventory-2026-12-03.md`、敘事措辭 `docs/reviews/dev-jargon-wording-narrative-2026-12-03.md`、
UX `docs/reviews/dev-jargon-ux-2026-12-03.md`;裁決第 26(CSV:31 改「—」)、27(改「默契耗損」,**推翻 2026-11-18 裁決**)、
28(數值用詞統一 + 其餘專家首選)列。
🔴 **協調者更正 UX 文件兩處(已驗證,以本檔為準)**:
- UX 第 6 項說 `deck_edit_screen.gd` 的 `TEXT_TOO_FEW/TEXT_TOO_MANY` 未被用到 —— **不成立**,第 371、373 行有用;
  寫死版本 `campaign_deck.gd:186/188` 另在 `deck_edit_screen.gd:505` 顯示。結論不變:只留語系表一套。
- UX 第 2 項建議刪營火/編牌組殼畫面 —— **本工單不刪**:`scene_router.gd:21` 仍有 `CAMPFIRE_SHELL_SCENE_PATH`,且有整合測試載入。

📌 下表 CSV 行號為撰寫當下(2026-12-03)以 `sed -n` 逐列核對過的值,**key 才是錨點**,行號會漂。

## 變更表(`assets/data/locales/strings.csv`,只改值、key 一律不動)

| key | 舊值 | 新值 |
|---|---|---|
| `battle.card_confirm.strength_unavailable` | （好感度數值尚未提供 — 見 UX-13） | （好感度強度：—）(裁決 26) |
| `battle.card_confirm.no_existing_modifiers` | （此對象目前無生效中修正） | （目前沒有增益或減益） |
| `battle.menu.rejection_authoritative_write` | （權威寫入進行中，暫時無法開啟選單） | （正在結算，暫時無法開啟選單） |
| `battle.card_confirm.delta_atk_format` / `delta_def_format` | ΔATK：%s / ΔDEF：%s | 攻擊變化：%s / 防禦變化：%s |
| `battle.card_confirm.duration_format` | 存續回合：%d | 持續 %d 回合 |
| `battle.card_confirm.existing_modifier_line_format` | %s：ATK %s／DEF %s，剩 %d 回合 | %s：攻擊 %s／防禦 %s，剩 %d 回合 |
| `battle.card_confirm.effective_format` | 合併後：ATK %d／DEF %d | 疊加後：攻擊 %d／防禦 %d |
| `battle.card_confirm.effective_pair_row_format` | %s　合併後：ATK %d／DEF %d | %s　疊加後：攻擊 %d／防禦 %d |
| `battle.attack_confirm.atk_format` / `def_format` | ATK：%d / DEF：%d | 攻擊：%d / 防禦：%d |
| `battle.attack_confirm.phi_format` | Φ：%s | 好感加成：%s |
| `battle.attack_confirm.phi_clamped_format` | （好感度原始值 %s，結算夾限為 %s） | （加成原為 %s，最多只算 %s） |
| `battle.hand_bar.temporary_effect_summary_format` | ATK%s · DEF%s · 剩%d回合 | 攻擊%s　防禦%s　剩%d回合 |
| `battle.tile_info.occupant_none` | （無佔位單位） | （這格沒有人） |
| `battle.tile_info.hp_line_format` | HP：%d/%d | 血量：%d/%d |
| `battle.tile_info.mp_line_format` | MP：%d | 移動力：%d ⚠️見下 |
| `battle.card_confirm.hp_change_format`、`cost_both_row_format`、`strike_single/first/second_format`、`heal_preview_format`、`heal_preview_capped_format` | 各含 `HP %d → %d` | `HP` → `血量`,其餘逐字不動(capped 那列的半形括號照標點規則改全形) |
| `battle.card_confirm.cost_fray_format` | 代價：配合折損 %d | 代價：默契耗損 %d(裁決 27) |
| `battle.card_confirm.fray_progress_format` | %s×%s　本場已折損 %d/%d | %s×%s　本場已耗損 %d/%d |
| `battle.card_reason.fray_full` | 配合折損已滿 | 默契耗損已滿 |
| `shell.settings.egm_toggle` / `battle.menu.egm_status_format` | 效果猜測標記 / 效果猜測標記：%s | 先猜後看 / 先猜後看：%s |
| `campfire.preview.after_format` | 寫入後：%s | 談完之後：%s |
| `campfire.result.relation_after_format` | 寫入後關係：%s | 談完之後的關係：%s |
| `campfire.result.card_failed` | 新卡入帳失敗，這張卡沒有加入牌組 | 新卡沒能加入牌組 |
| `campfire.write_failed` | 寫入失敗，沒有任何改變 | 這次沒能記下來，一切維持原樣 |
| `deck.badge.maybe_dead` | 可能廢牌 | 可能打不出 |
| `deck.detail.maybe_dead` | 本場可能成為廢牌 | 本場可能打不出這張牌（相關角色可能倒下或未出戰） |

⚠️ **MP 的含義協調者未核實**(`battle_screen.gd` 的 `format_tile_info_mp_line(occupant_mp)`,來源未追到)。
**實作者先確認它是移動力;不是就停下回報,不要自行換詞。**
**標點批次**:照敘事文件第七節規則 1~4(全形 `，。？！：；（）`;key、`%…`、`{…}`、按鍵名不動;不增刪字),範圍為
約 10 列 UI(盤點第 6 組)+ 57 列對話(`support.sc*`、`campfire.line.*`)。🔴 **實作者須抽查 5 列對話,逐列貼替換前後原文回報**
—— 敘事總監明言未逐列審過,可能有刻意的半形停頓。
**用詞例外(裁決 28)**:牌面動詞片語「付出 N 點血」等維持「血」,本單不碰 `assets/data/cards/`。

## 兩處程式

1. **確認面板標題退回內部編號**(`src/ui/battle/card_confirm_panel.gd` 的 `_format_title()`):牌面文字空時不再回傳 `card_id`,
   改回中性詞(新增 CSV key,值「這張牌」),並 `push_warning` 帶出 `card_id`。另新增**資料完整性測試**:每個正式牌 ID 都有牌面文字,缺列即紅。
2. **編牌組張數原因只留語系表一套**:`deck_edit_screen.gd:505` 改走既有 `TEXT_TOO_FEW/TEXT_TOO_MANY`(含「目前 %d」);
   `CampaignDeck.rejection_reason()` 不再回傳寫死中文(改回傳原因代碼或移除,由實作者選,**理由寫進回報**)。
   `tests/unit/campaign/campaign_deck_test.gd:210、222、223` 斷言它的回傳值,須同步改。

## 不在本單範圍(後續,寫明以免被當成漏做)

- 營火/編牌組**殼畫面**(`shell.campfire_wip.title`、`shell.deck_edit_wip.title`):本單**不刪也不改字** —— 理由見 Context 更正;
  正式流程是否到得了待程式面實跑確認,另開工單。
- 「擋視線：是／否」改字:UX 要求 game-designer 先核實規則,未裁決。
- 「先猜後看」設定畫面的說明句、默契耗損首次出現的說明列:需 UX 版面,未裁決。
- 按鍵名改圖示:UX 列為試玩後待辦。
- 對話原稿(`design/narrative/support-conversations-script.md` 等)與 CSV 的同步方式:敘事第七節未裁決。

## Affected Files

- `assets/data/locales/strings.csv`(改值 + 新增 1 列「這張牌」)
- `src/ui/battle/card_confirm_panel.gd`、`src/ui/deck/deck_edit_screen.gd`、`src/gameplay/campaign/campaign_deck.gd`
- 新測試:`tests/unit/core/i18n/` 下的用語殘留測試、牌面文字完整性測試(檔名由實作者依命名規則定)
- 列數測試:`tests/unit/core/i18n/locale_data_integrity_test.gd`(`test_strings_csv_parses_to_known_data_row_count_with_two_columns`)
- **可能斷言舊字面值的測試**,查法與原始輸出(協調者 2026-12-03 跑,**含註解行,實作者須逐條判讀**):
  ```
  grep -rcE 'ΔATK|ΔDEF|Φ：|ATK：|DEF：|HP：|MP：|HP %d|ATK %|DEF %|ATK%s|合併後|存續回合|無生效中修正|無佔位單位|權威寫入|效果猜測標記|配合折損|本場已折損|可能廢牌|成為廢牌|寫入後|寫入失敗|入帳失敗|UX-13|製作中|至少需要|最多只能有' tests --include=*.gd | grep -v ":0$"
  ```
  → 20 檔、合計 52 行:`campfire_write_next_battle_test`(2)、`card_play_session_test`(2)、`battle_screen_card_confirm_cost_panel_test`(2)、
  `battle_screen_card_strike_confirm_test`(1)、`battle_screen_egm_guess_selector_test`(1)、`battle_screen_hide_affinity_test`(4)、
  `battle_info_panel_attack_preview_test`(5)、`battle_screen_tile_info_test`(6)、`campfire_screen_test`(2)、`card_confirm_panel_test`(4)、
  `forced_discard_test`(3)、`hand_bar_expand_selection_test`(1)、`egm_setting_test`(1)、`i18n_migrated_strings_test`(9)、
  `locale_data_integrity_test`(2)、`affinity_data_pool_weighted_reads_test`(1)、`commit_authoritative_change_version_test`(2)、
  `movement_range_query_test`(1)、`query_result_test`(1)、`card_confirm_panel_preview_rows_test`(2)。
  ⚠️ 後三~四檔疑為「合併後/權威寫入」出現在註解或內部字串,**非註解、非玩家文字的命中不要改**。
  🔴 **此 grep 不證明窮盡**:用 `Loc.localize(key)` 動態比對的測試不會命中,以全套跑的結果為準。

## Acceptance Criteria

### A. 可測(headless,BLOCKING)

- [ ] 新增 grep 型資料測試:讀 `strings.csv`,**排除** `support.sc*`、`campfire.line.*`、`shell.*_wip.*` 與按鍵提示列後,
      值欄不得含 `UX-`、`Φ`、`Δ`、`ATK`、`DEF`、`HP`、`MP`、`權威`、`寫入`(排除清單須寫在測試檔頭並說明理由)。
- [ ] 對應敏感度:故意把一列改回含 `ATK`,該測試轉紅(一次即可,貼輸出)。
- [ ] 字數上限:`deck.badge.maybe_dead` ≤ 4 字;其餘新值不得比舊值長超過舊值 50%(超過的列逐列列出交協調者)。
- [ ] 全形標點:上述排除範圍以外與 57 列對話,值欄中文字旁不得有半形 `,?!()`(資料測試斷言,按鍵名與佔位符除外)。
- [ ] 牌面文字完整性測試:每個正式牌 ID 有牌面文字;`_format_title()` 空字串時不回傳 `card_id`(單元測試)。
- [ ] `rejection_reason` 路徑:編牌組被拒時顯示文字來自 CSV key(測試斷言走 `Loc.localize`,不寫死字面值)。
- [ ] 列數測試同步(新增 1 列 → 期望值 +1),並在回報寫出舊值→新值。
- [ ] 🔴 **必走 `GODOT_BIN=<引擎> ./tools/build/run_tests_with_import.sh`**(改 CSV 不重匯入會假綠燈),回報貼引擎原始三行:
      `ENGINE EXIT`、`Overall Summary`、`Executed test suites`。不接受「測試通過」一句話。協調者將自行重跑。

### B. 人眼(ADVISORY,**只在午休 12:00~13:00 開窗**)

- [ ] 截圖:出牌確認面板(單人牌 + 兩人牌)、攻擊確認面板、格位資訊、手牌列暫時效果、營火結果、編牌組被拒提示,各一張存
      `production/qa/evidence/story-loc-004/`;人開圖確認無代號殘留、無文字溢出或重疊(依 `coding-standards.md` 截圖分類規則)。
- [ ] 抽查 5 列對話標點,逐列貼前後原文。
