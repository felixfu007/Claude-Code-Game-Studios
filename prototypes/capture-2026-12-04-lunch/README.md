# capture-2026-12-04-lunch 午休截圖驅動(拋棄式)

狀態:headless 已驗證(兩支驅動皆 `ENGINE EXIT=0`,見 `run_output_headless.txt`、`run_output_campfire_headless.txt`);開窗未執行。
範本:`prototypes/capture-2026-12-02-lunch/`(未動)。story-032(`UNPLAYABLE_DIM_FACTOR`)已在主目錄,故暗化診斷值有真讀數。

## 驅動① `capture_driver.tscn`(真實 BattleScreen + vs02 資料,960×540 / 1920×1080,各 5 態)
1. `1_collapsed_adjacent_square`:收合,相鄰兩張同形(正方),左可打、右不可打。
2. `2_collapsed_dim_cross_dim_square`:收合,序 = 暗化十字、暗化正方、可打十字(card_14)、可打正方。
3. `3_expanded_with_dim_card`:展開(游標在暗化十字),含暗化卡虛框。
4. `4_heal_card14_target_select`:card_14 輸血按確認後,選目標狀態(legal_targets=[1])。
5. `5_heal_card14_confirm_panel`:選目標後的確認面板(confirming=true)。
headless 每態印手牌 id / playable / dim / dashed / 圖示與卡框 alpha:暗化卡 playable=false、dim=0.55、dashed=true;可打卡 1.0/false。
牌序為驅動強制(發牌本是隨機,已重排 `deck._hand`),相鄰關係可重現。

驅動造的替身(非真實規則):`cap_a`/`cap_b` = 暫時加成卡(正方),cap_b 付 HP 2 且藍亭萱壓到 2 血 → 不可打;
暗化十字 = card_23 改成付 HP 5、徐培恩壓到 2 血(真 card_23 在 vs02 關係下仍可打,實測)。

## 驅動② `capture_campfire_deck.tscn`(1280×720 / 1920×1080,c1、c3 兩態)
headless 印 RoundsLabel:c1「本輪剩 3 次」、c3「本輪剩 2 次」;單行、`inside_window=true`,
rect 1280×720 = (1134,24,122×27)、1920×1080 = (1651,24,245×52)。

## 省略的態(已結案不需要)
舊驅動的確認面板/關係圖/資訊卡/四形手牌態、營火 c2 預覽、編牌組 d1。

## 未完成
- 「整條鎖住時保留虛框」(story-032 AC)沒做態,headless 也未量;僅單元測試涵蓋。
- 「不行」閃框(按下不可打卡的閃框)沒做態(需開窗看動畫)。
- 態 4 的 BOARD_TILE 游標目標高亮只印狀態,未驗畫面。

## 開窗指令(僅午休 12:00~13:00;不要跑 --import 若主目錄有測試在跑)
```
GODOT="C:/Users/felixfu007/Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64_console.exe"
"$GODOT" --path . res://prototypes/capture-2026-12-04-lunch/capture_driver.tscn --audio-driver Dummy > prototypes/capture-2026-12-04-lunch/run_output_windowed.txt 2>&1
"$GODOT" --path . res://prototypes/capture-2026-12-04-lunch/capture_campfire_deck.tscn --audio-driver Dummy > prototypes/capture-2026-12-04-lunch/run_output_campfire_windowed.txt 2>&1
```
每張檢查 HOSTCHAIN / CAPTURE 的 `window=` 等於目標尺寸,不等該張作廢。PNG 存 `out/`。

## 人眼要看
- 態 1:相鄰兩張同形,一亮一暗是否一眼分得出(960×540 特別注意)。
- 態 2:暗化十字 vs 暗化正方還分得出形狀嗎;暗化卡仍有虛框、可打卡無。
- 態 3:展開時暗化卡虛框;游標停在暗化卡時 Z3 理由文字。
- 態 4/5:輸血 card_14 選目標高亮、確認面板文字(零代價、補 5、徐培恩施放)。
- 營火 c1/c3:「本輪剩 N 次」橫排、不被切、不與標題擠成直排。
