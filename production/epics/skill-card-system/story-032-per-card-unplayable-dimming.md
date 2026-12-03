# Story 032:手牌中「打不出去」的卡逐張暗化

> **Status**: 程式完成,待 AC-10~14 午休人眼(2026-12-03 `09b37e0`,驗收紀錄 `d31a4ee`;裁決 `docs/reviews/rulings-2026-12-03.md` 第 25 列)(原狀態:Ready(2026-12-03))
> **Epic**: skill-card-system
> **Type**: UI(證據等級 ADVISORY;見 `.claude/docs/coding-standards.md` Testing Standards)
> **來源**:`docs/reviews/rulings-2026-12-03.md` 第 16 列(開新需求)、第 19~22 列(設計答案與開工)
> **設計依據**:`docs/reviews/per-card-dimming-ux-2026-12-03.md`(UX)、`per-card-dimming-art-2026-12-03.md`(美術)、`per-card-dimming-tech-lead-2026-12-03.md`(技術)
> **工時**:1.5 天(粗估,未實測;虛框自繪與測試占大宗)
> **建立/更新**:2026-12-03,producer

## 問題

付不起代價、或沒有合法目標的卡,外觀與可打的卡相同;玩家必須逐張選中才知道哪些能用。

## 設計問題(已決)

| # | 問題 | 答案 | 依據 |
|---|---|---|---|
| 1 | 與「整條鎖住」怎麼區分 | 逐張:只有該張**圖示透明度 0.55** + **卡框改虛線**;整條鎖住沿用現狀(整排 `LOCKED_DIM_FACTOR`)。**卡框與數字不變暗** | UX 問題 1;美術 §1 |
| 2 | 收合/展開怎麼顯示 | 同一套規則;收合以暗度為主、虛框為輔。**不加「可打 M/5」文字** | 裁決 20;美術 §2 |
| 3 | 「沒有合法目標」算不算 | **算,外觀與付不起相同**;原因交給詳情面板文字 | 裁決 19 |
| 4 | 整條鎖住時要不要疊加 | **不疊加**(該張逐張係數取 1.0),但**保留虛框** | UX 問題 4;美術「其他確認」 |
| 5 | 游標停在暗化卡上 | 可聚焦、可選中;選中框與抬起同可打卡,**圖示維持 0.55 不提亮**;詳情面板即顯原因。按確認 → 「不行」回饋:**既有 `cancel` 音效 + 該張卡框短暫閃(約 0.15 秒)**,**不做位移晃動**;**只在「卡不可打」時觸發**,其他原因的拒絕(例:非我方輸入階段)不觸發 | 裁決 21、22;技術 §3 |
| 6 | 只靠明暗夠不夠 | 不夠,第二線索為虛線框(展開卡角記號**不採用**) | UX 問題 6;美術 §5 |

**虛框畫法**(美術 §2):1 螢幕像素粗;每段 **2N 實 / 2N 空**(N=2 → 4/4,N=4 → 8/8);四邊各自從角落起算,**角點必為實段**;間隔不得小於 N。虛框不乘暗化係數,與現有卡框同透明度。

**技術手段**(技術 §1~2,technical-director/lead-programmer 網域):
- **繪製時乘色**,比照既有 `LOCKED_DIM_FACTOR` 做法;**不碰 `modulate` / `self_modulate`**。0.55 做成 `hand_bar.gd` 常數。
- `card_faces` 每張加布林 `"playable"`,取自 `CardPlaySession.is_card_playable(card)`;HandBar 只讀此欄位、不算任何規則。
- 🔴 **不得用 `unplayable_reason` 字串是否為空判斷可打** —— `NO_LEGAL_TARGET` 沒有文案,字串為空但卡不可打。
- 「不行」音效走訊號(技術 §3 推薦 (b)):畫面側以 `is_card_playable` 判定後發出拒絕訊號,`SfxPlayerHost` 訂閱並請求 `SfxCueTable.CUE_CANCEL`。**不新增素材、不新增 cue**。

## Affected Files(本工單明文範圍;超出者比照文件,須先問)

| 檔案 | 改什麼 |
|---|---|
| `src/ui/battle/hand_bar.gd` | 逐張係數常數、乘色、虛框自繪子控制項、閃框 tween、讀 `"playable"`、`diagnostic_*` getter |
| `src/ui/battle/battle_screen.gd` | `card_faces` 加 `"playable"`;`_confirm_selected_card` 拒絕分支(判定 + 拒絕訊號 + 觸發閃框) |
| `src/ui/audio/sfx_player_host.gd` | 訂閱拒絕訊號 → `request_cue(CUE_CANCEL)` |
| `tests/unit/ui/hand_bar_test.gd` | 逐張係數、鎖住不疊加、虛框旗標 |
| `tests/unit/ui/battle_screen_hand_bar_wiring_test.gd` | `playable` 接線、靜默 false 路徑的既有行為 |
| `tests/integration/ui/battle/battle_screen_card_unplayable_reason_test.gd` | `playable` 與 `is_card_playable` 一致(含 `NO_LEGAL_TARGET`) |
| `tests/integration/ui/battle/battle_sfx_wiring_test.gd` | 拒絕 cue 只在卡不可打時請求 |

📌 若訊號需宣告在 `BattleController` 或其他檔案,屬範圍外,**先問**。
`tests/unit/cursor/cursor_modulate_alpha_single_writer_test.gd` 是守門測試,**不得修改**。

## 驗收條件

### 自動測試(headless;走 `diagnostic_*` getter,勿讀 `modulate`)

- AC-1:不可打的卡逐張係數為 0.55、可打為 1.0;卡框與數字的 alpha 不受係數影響。
- AC-2:整條 LOCKED 時,逐張係數一律 1.0,但不可打的卡虛框旗標仍為真。
- AC-3:`card_faces["playable"]` 與 `CardPlaySession.is_card_playable` 一致,**含 `NO_LEGAL_TARGET`、`unplayable_reason == ""` 的卡**。
- AC-4:只切換選中角色、局面不變時,各卡 `playable` 不變;移動/出牌/受傷後同一次 `_refresh_view()` 內正確重算,無殘留舊狀態。
- AC-5:暗化卡按確認 → 不打出、狀態不變、拒絕 cue 被請求一次、該張閃框被觸發;**非我方輸入階段的 false 不請求 cue**。
- AC-6:暗化卡可聚焦、可選中,聚焦時係數維持 0.55。
- AC-7:`cursor_modulate_alpha_single_writer_test.gd` 維持綠燈。
- AC-8(敏感度證明):以常駐 mutant 子類別證明 AC-1、AC-3、AC-5 的測試在程式改壞時會紅;**`set_script()` 須在設路徑屬性之前**;每條要證的斷言各跑一次(失敗會中止同套件後續測試);交付前掃除注入標記。
- AC-9(交付):依 CLAUDE.md 2026-10-12 裁決,**交付前跑全套**(`tools/build/run_tests_with_import.sh`),回報貼出 `ENGINE EXIT` 與 `Overall Summary` **原始三行**,不得只寫「測試通過」。協調者自行重跑複驗。

### 人眼項(🔴 須開窗,**只能午休 12:00~13:00**;headless 取不到像素)

- AC-10:0.55 「看得出但仍可辨識」;卡框與數字不變暗;聚焦不提亮。
- AC-11:960×540 收合列放「相鄰一張可打 + 一張暗化的同形」截圖,由 art-director 判讀;看不出 → 暗度先降到 0.45(美術 §3)。
- AC-12:**暗化十字 vs 暗化正方**(N=2 收合)專拍一對;分不開 → 先升 9×9(美術 §4)。
- AC-13:虛線 2N/2N 在 1080p / 2K / 4K 像素對齊、N=2 收合那一小截讀成虛線而非斷線;疊在綠色移動範圍上暗度差仍可見。
- AC-14:整條鎖住時虛框保留的觀感;「不行」音效與閃框的手感。
- 截圖依 Category C(裁切)規則,**人工開圖確認(Check 5)**。

## 風險

| 項目 | 說明 |
|---|---|
| 虛框自繪 | `StyleBoxFlat` 無虛線,需新寫 `_draw` 子控制項 —— 工時主要不確定處 |
| 0.55 在小圖不可辨 | 備案依序:0.45 → 「可打 M/5」文字(後者需新裁決,裁決 20 目前為不加) |
| 選中角色間接影響判定 | 技術主管僅確認 `card_play_session.gd` 無直接引用選中單位;間接路徑**未查證**,AC-4 負責攔 |

## 不在範圍內

- 改動詳情面板原因文字;位移晃動;「減少動態」設定;新音效素材;回頭修改 story-030。
