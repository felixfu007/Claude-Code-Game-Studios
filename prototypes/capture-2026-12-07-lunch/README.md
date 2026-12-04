# capture-2026-12-07-lunch 午休截圖驅動(拋棄式)

狀態:headless 已驗證(`ENGINE EXIT = 0`,見 `run_output_headless.txt`);開窗未執行(待 2026-12-07 午休)。
範本:`prototypes/capture-2026-12-04-lunch/`(未動)。單支驅動 `capture_driver.tscn`,各態 960×540 與 1920×1080。

規矩(technical-preferences「(A) 的精確定義」第 5 點):全部 `load()` production 真實場景檔 ->
`instantiate()` -> 設 override -> `call_deferred("add_child")` -> 等 2 幀。**不改任何卡表/名冊資料**
(12-04 版改共用 card_23 的問題已避開)。戰鬥態只換手牌組成(發牌本就隨機),牌物件為 vs02 卡表真實 card_14 / card_11。

## 每張要驗什麼
| 標籤 | 畫面 | 要驗 |
|---|---|---|
| `s1_opening_first` | StoryPagesScreen,opening 第 1 頁 | 黑底白字置中、無說話者標示、右上略過鈕、右下提示 |
| `s2_opening_doll_p10` | opening 第 10 頁(O-10) | 說話者「人偶」標示在正文上方、不與正文重疊 |
| `s3_opening_last_p13` | opening 最後一頁 | 版面同上;最後一頁無特殊遺漏 |
| `s4_ending_doll_p05` | ending 第 5 頁(E-05) | 「人偶」標示 + 單行正文 |
| `s5_ending_last_p10` | ending 最後一頁(E-10 長段) | 換行位置自然、不溢出、不被右下提示壓住(headless 量:960×540 3 行、1920×1080 2 行,皆未溢出) |
| `b1_battle_topleft_cursor_unit1` | 戰鬥,游標在 (0,1) 第一位我方單位 | 「關係圖 [R]」按鈕在血量讀數下方、不重疊(c60b00c 修正);headless 量按鈕矩形與全棋盤 60 格血量帶 `intersect_any_band_cells=[]` |
| `b2_card14_zero_cost_confirm_panel` | 輸血 card_14 選目標後的確認面板 | 「施放者：徐培恩」「代價：無」兩列都在、版面不擠 |
| `b3_card14_no_legal_target_reason` | 手牌展開、游標在 card_14,暗化 | Z3 詳情有原因列「沒有可選的對象」、卡面暗化+虛框 |

b3 的局面**用真實資料自然到達**:真實 `controller.click_tile` 把徐培恩 (0,2) 走到 (1,0),
離所有我方 > 射程 1,引擎自己判 `card_unplayable_reason` = NO_LEGAL_TARGET。
驅動只用 |dx|+|dy| 挑目的地(僅決定點哪格,判定全由引擎)。headless 實測 reason=9=NO_LEGAL_TARGET,文案「沒有可選的對象」,
`z3_reason` 讀得到(用 `diagnostic_detail_reason_text()`,12-04 的 `z3_text` 不含原因列)。

## 開窗指令(僅午休 12:00~13:00;主目錄若有測試在跑不要加 --import)
```
GODOT="C:/Users/felixfu007/Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64_console.exe"
"$GODOT" --path . res://prototypes/capture-2026-12-07-lunch/capture_driver.tscn --audio-driver Dummy > prototypes/capture-2026-12-07-lunch/run_output_windowed.txt 2>&1
```
PNG 存 `out/`(`<標籤>_<寬>x<高>.png`,共 16 張)。每張檢查 `STORY` / `HOSTCHAIN` 行的 `window=` 等於目標尺寸,不等該張作廢;
log 要有 `SAVED` 行;不得出現 `SKIPPED`。人眼看圖仍是必要(Check 5)。

## headless 驗證原始行(`run_output_headless.txt`)
```
ENGINE EXIT = 0
DONE (headless=true)
```
(指令:同上但加 `--headless`;headless 取不到像素,只驗流程/狀態/log。結尾兩行 ObjectDB leaked / resources in use 為 quit 時的引擎警告,12-04 版同。)

## 未涵蓋 / 注意
- b1 只量按鈕與血量帶不相交(以 `HudLayout.hp_band_window_rect` 真實函式);畫面是否好看要人眼。
- b2 的牌序/手牌由驅動指定(card_14 在第 0 張)。
- 無跳過的態:五張故事頁與三個戰鬥態 headless 皆走通。
