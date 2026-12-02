# capture-2026-12-02-lunch 午休截圖驅動(拋棄式)

狀態:headless 已驗證(16 態,`ENGINE EXIT=0`,見 `run_output_headless.txt`);開窗未執行。
範本:`prototypes/capture-2026-11-23-lunch/`(範本檔未動)。本份與範本的差異只有兩處:

1. 每態載入後先 `inst.hide_objective()` —— 11-23 態 2 被開場目標橫幅蓋住。
2. 態 7/8 加一張**付不起的血量卡**(`cap_hp`,付款人血量壓到 2,做法同態 5)= story-030 AC4 要的「一張暗化」。
   手牌上限 5,所以去掉一張重複三角:態 7 去 `card_22`,態 8 去 `card_11`(保留 Z3 長牌面)。
   headless 逐張印出:兩種解析度下態 7、8 手牌皆含菱形/十字/三角/正方 + 暗化 `cap_hp`。

## 開窗指令(僅午休 12:00~13:00)
先 `--headless --import` 一次(有新 class_name 進來時驅動會載不進),再:
```
"C:/Users/felixfu007/Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64_console.exe" --path . res://prototypes/capture-2026-12-02-lunch/capture_driver.tscn --audio-driver Dummy > prototypes/capture-2026-12-02-lunch/run_output_windowed.txt 2>&1
```
每張檢查 HOSTCHAIN 的 `window=` 等於目標尺寸,不等該張作廢。

## 人眼要看
- 態 7/8:四形逐一指認;960×540 十字與正方是否分得開;暗化那張看得出來。
- 態 8:Z3 面板往上長是否蓋住敵兵(靜態矩形測試抓不到)。
- 態 3/4:資訊卡變高後關係行不再被壓。
- 態 6:card_22 長牌面不疊字、傷害卡無攻防加成行。

## 驅動②:營火與編牌組正式畫面(`capture_campfire_deck.tscn`)
真實 `CampfireScreen.tscn`(story-007)/ `DeckEditScreen.tscn`(story-008),1280×720 與 1920×1080 各 4 態:
c1 營火起始、c2 藍亭萱×麥子健「關心」預覽(第一次關係不變說明句)、c3 結果層(產卡)、d1 編牌組(預設 12 張)。
headless 已驗(`run_output_campfire_deck_headless.txt`,EXIT 0,三步驟 step 鍵皆走到)。開窗指令同上,場景換成 `capture_campfire_deck.tscn`,輸出存 `run_output_campfire_deck_windowed.txt`。
人眼要看:版面在 1280×720 是否截斷、三態徽記 `◆○▼` 在點陣字型有無字形、文字是否疊字、編牌組 7 列一頁放得下。

⚠️ 暗化是否真的畫出來,headless 沒有讀數(HandBar 無逐格暗化診斷),只能靠人眼。
