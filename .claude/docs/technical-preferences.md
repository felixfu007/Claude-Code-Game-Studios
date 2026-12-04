# Technical Preferences

<!-- Populated by /setup-engine. Updated as the user makes decisions throughout development. -->
<!-- All agents reference this file for project-specific standards and conventions. -->

> **本檔只留現行規則。** 事件經過、決策紀錄、更正鏈與逐字 log 在
> `docs/archive/technical-preferences-history.md`(下稱「封存檔」,各段以 §H 編號指向)。
> 封存檔是唯讀快照,**規則以本檔為準**。

## Engine & Language

- **Engine**: Godot 4.7.1
- **Language**: GDScript
- **Rendering**: Forward+ (Godot 4.7 default renderer)
- **Physics**: Jolt Physics (Godot 4.6+ default)

## Input & Platform

<!-- Written by /setup-engine. Read by /ux-design, /ux-review, /test-setup, /team-ui, and /dev-story -->
<!-- to scope interaction specs, test helpers, and implementation to the correct input methods. -->

- **Target Platforms**: PC, Console
- **Input Methods**: Keyboard/Mouse, Gamepad
- **Primary Input**: Keyboard/Mouse (full Gamepad support required for console parity)
- **Gamepad Support**: Full
- **Touch Support**: None
- **Platform Notes**: All UI must support both mouse hover/click and d-pad/analog-stick navigation equally — no hover-only interactions, since console has no cursor.

## Naming Conventions

- **Classes**: PascalCase (e.g., `PlayerController`)
- **Variables**: snake_case (e.g., `move_speed`)
- **Signals/Events**: snake_case, past tense (e.g., `health_changed`)
- **Files**: snake_case matching class (e.g., `player_controller.gd`)
- **Scenes/Prefabs**: PascalCase matching root node (e.g., `PlayerController.tscn`)
- **Constants**: UPPER_SNAKE_CASE (e.g., `MAX_HEALTH`)

## Performance Budgets

- **Target Framerate**: 60 fps
- **Frame Budget**: 16.6ms
- **Draw Calls**: < 1000 (turn-based tactics — modest scene complexity, generous budget)
- **Memory Ceiling**: [TO BE CONFIGURED — set once content volume and target hardware are known]

## Testing

- **Framework**: **GdUnit4**(2026-08-19 `/test-setup` 使用者裁決;不是 GUT,兩者不相容。基礎設施見 `tests/README.md`。為何曾寫 GUT:封存檔 §H1)
- **Minimum Coverage**: [TO BE CONFIGURED]
- **Required Tests**: Balance formulas, gameplay systems, networking (if applicable)

## Forbidden Patterns

<!-- Add patterns that should never appear in this project's codebase -->

**權威清單在 `docs/registry/architecture.yaml` 的 `forbidden_patterns` 節**(每項有 `pattern:` / `adr:` / `why:`)。
**本節不複述、不寫項數** —— 手抄複本與計數已兩度與登記表脫節(封存檔 §H2)。要逐 ADR 的分佈就當場數:

```bash
awk '/^forbidden_patterns:/{f=1} f&&/^    adr:/{print $2}' docs/registry/architecture.yaml \
  | sort | uniq -c | sort -rn
```

以下 4 項是專案級禁令,不來自任何 ADR,寫在這裡供實作時直接查閱:

- **`rng_in_combat_settlement`** — 戰鬥結算路徑絕不可使用 RNG(無骰子、無隨機事件、
  無機率決定的結算結果,亦無機率造成的 permadeath)。
  **唯一豁免**:好感度對話卡牌的**牌面**隨機,但**發牌節奏固定**(`game-concept.md`
  第三輪 creative-director 裁決)——隨機只出現在「提供什麼選項」,絕不出現在「結算如何解出」。
- **`networking_features`** — 無連線/多人/線上功能,單機遊戲。
  (與 `TR-save-030` 的 Steam Cloud 待決問題無關:雲端**存檔同步**是平台提供的檔案層服務,不是本作的連線功能。)
- **`procedural_terrain_generation`** — 棋盤地形與其演變一律手工設計、劇情觸發,絕不程序化/隨機生成。
- **`abstract_func_with_body`** — 抽象方法宣告必須是裸簽章,不可帶 `pass` 主體(帶主體是**編譯期錯誤**,已實機驗證)。
  `adr: none`,根因在參考庫的錯誤範例;作為**前瞻性禁令**維持 `active`。

前三項來源為 `design/gdd/game-concept.md`,在任何 ADR `Accepted` 之前就已生效。
其餘各項由 ADR-0001~0005 各自推導,**一律查登記表**。

## 流程劑量上限(2026-08-25 管理者裁決,自即日生效)

**權威全文在 `production/milestones/one-year-plan.md` 第六節②**;本節是執行摘要(計畫檔不會自動載入)。

| | 規則 | 超過時怎麼辦 |
|---|---|---|
| 1 | 每個系統的設計文件 **≤ 400 行** | 拆系統,不是加行數 |
| 2 | 每份設計文件 `/design-review` **≤ 2 輪** | 第 2 輪殘留項降級為實作期處理,不開第 3 輪 |
| 3 | 架構文件(ADR)**只在跨系統契約時才寫** | 單一系統內部技術細節寫在該系統設計文件裡 |
| 4 | 同一份文件**不做第三次以上修訂** | 要改第 3 次表示該重寫或該擱置,不是該再修 |

- 🔴 **規則 4 的永久排除(2026-11-05 管理者裁決)**:只有 `production/milestones/one-year-plan.md` 這一份不受限
  (其第九節要求每階段退出都更新,結構性衝突)。**不得類推到其他文件。** 裁決逐字在該檔第六節②。
- **規則 1 的三項明文例外(不拆)**:`affinity-position-chain.md`、`tactical-combat-system.md`(2026-08-31 裁決)、
  `skill-card-system.md`(2026-09-08 裁決)。**例外的對象是這三份檔案本身,不是某個行數** —— 登記時的行數快照已全部漂移(封存檔 §H3)。
- 🔴 **三份例外之後,實務判準已是「個案裁決」而非 400 行 —— 管理者在知情下的選擇**(當時已被告知「上限實質上就不存在了」並有拆分替代案)。
  以「規則 1 是硬性上限」為由要求拆分前,先讀計畫檔第六節②。要恢復成真正的上限,需要一次明文重申加一個會執行的檢查。
  **是例外不是放寬,其餘文件仍為 400 行。**
- **行數上限沒有自動檢查。** 要現值就當場量:`wc -l design/gdd/*.md`
- **只往後生效,不追改已完成的 5 份 ADR。** 拿新規則回頭砍已寫好的東西是重工而非改善。問題是劑量,不是有無(裁決背景:封存檔 §H3)。
  預期剩下 6 個系統只會再產生 0~1 份新 ADR。

## 美術方向與像素風專案設定、畫面架構與 `project.godot` 引擎設定

**權威全文在 `design/art/art-direction.md`。** 2026-08-25 管理者裁決:像素風、開發者本人繪製、
**480×270 套裝**(立繪 128×128、棋盤單格 32×32、棋子 32×40、64 色、1px 描邊、
對話正文用一般繁體中文字型而非像素字型)。
> ⚠️ **2026-12-04 協調者更正(裁決 36 類別③,僅更正事實、不改規則)**:
> ①「開發者本人繪製」已不成立 —— `art-direction.md` 自 2026-09-29 標明此前提為假、美術改 AI 產圖(`grep -n "本人繪製" design/art/art-direction.md`)。
> ② 2026-11-12 管理者已定方向改「格 48×48、底圖 640×360」(`design/art/art-suite-48-640x360-2026-11-12.md`),但同日排程裁決將 48 格改造**後挪**,
> 目前程式與 `project.godot` 仍是 480×270 / 32 格(`grep -n "viewport_width" project.godot`、`grep -n "CELL_SIZE: int" src/ui/battle/board_coords.gd`)。
> **48 格改造落地時,本節倍率表與 HUD 字級前提要一起重訂。**

🔴 **本節兩類內容的權威來源不同 —— 查 `project.godot` 設定的人不要因為標題寫「美術」而跳過。**

| 段落 | 權威來源 | 內容變更由誰發動 |
|---|---|---|
| 上方 480×270 套裝硬參數 | `design/art/art-direction.md` | `art-director` |
| 「🔴 畫面架構裁決」節 | `design/art/screen-architecture.md` | `art-director` |
| **其餘各段** —— `project.godot` 設定表、(A)/(B)/(C) 三級證據紀律、三項會反噬的實測事實、單一 Viewport 兩條件、`GameRoot.tscn` 缺陷 | **本檔自己** | `technical-director` |

⚠️ **第三類沒有上游可以比對** —— `art-direction.md` 第六節明文把細節反向指回本檔。不要去美術文件找它們的「正本」。

### `project.godot` 相關設定(2026-08-25 `godot-specialist` 實機驗證)

驗證方式:本機 headless 引擎於拋棄式空專案直接讀 `ProjectSettings`,並實際匯入測試 PNG 檢查 `.import`(細節:封存檔 §H5)。

| 設定鍵 | 建議值 | 來源等級 |
|---|---|---|
| `display/window/size/viewport_width` / `_height` | `480` / `270` | (A) 鍵名與預設值 1152×648 已實測 |
| `display/window/stretch/mode` | 🔴 **`"disabled"`(2026-09-01 管理者裁決)** | (A) enum 三值已實測;依據見下方「畫面架構裁決」 |
| `display/window/stretch/aspect` | `"keep"` | (A) enum 已實測,預設即 `keep`;選用理由屬 (C)。⚠️ `mode="disabled"` 下本鍵不再產生作用 |
| `display/window/stretch/scale_mode` | `"integer"` | (A) enum 僅 `fractional` / `integer` 兩值,已實測。⚠️ 同上,`disabled` 下不再產生作用 |
| `rendering/textures/canvas_textures/default_texture_filter` | `0`(Nearest) | (A) 預設實測為 `1`(Linear);已實測此設定**不寫入 `.import` 檔** |

**來源等級三分法**:(A) 實機驗證 / (B) 專案參考庫明文記載 / (C) 訓練資料推測、未經驗證。
**(C) 級不得當成既定事實引用** —— 本專案已實測抓到 18 處憑記憶寫錯的呼叫寫法。

#### 🔴 (A) 的精確定義:引擎必須執行過**專案自己的程式碼**

**判準**:這次量測是執行了專案的程式碼,還是重新實作了一份?
**凡腳本自行實作的每一條規則,該規則就不是 (A) 級**,不論腳本跑得多順。
為什麼:拋棄式分析腳本會長出第三份、第四份規則實作,假設錯了也會順利跑完、輸出漂亮數字、不留痕跡;
本專案已發作三次,**沒有一次是規則攔下來的**(2026-08-31 awk 棋盤、2026-09-22 U-013 兩次 —— 經過與表格:封存檔 §H6)。

**因此,凡量測結果要進入設計文件或架構決策**:

1. **優先讓引擎跑專案自己的類別**(headless GDScript 或拋棄式 GdUnit4 測試,直接呼叫
   `Board` / `CombatRules` / `AffinityRules`),而不是用 awk/bash/其他語言重寫一份規則。
   測試指令見 `coding-standards.md`。
2. **做不到時,腳本必須列出它重新實作的每一條規則,並逐條標明真值來源**
   (檔案 + 符號),讓下一個人不必相信作者就能逐條查證。
3. **一併揭露刻意未計入的因素**(例:視線、移動力、佔位)。未揭露的簡化與錯誤的假設,對讀者而言無法區分。
4. 🔴 **凡文件裡寫下「(A) 級」,必須同時附上它實際執行的那支檔案的路徑**
   (spike 腳本、拋棄式 GdUnit4 測試、或正式測試檔皆可)。**沒有附檔案路徑的「(A) 級」不成立,一律降為 (C)。**
   這是第 1~3 點唯一的執行手段:沒有任何 skill、lint 或閘門會查核「(A) 級」標籤;
   附路徑不等於自動檢查,它把「純自述」變成「自述加上第三方可自己打開核對的物證」(前例:封存檔 §H6)。
5. 見下一節。

##### 🔴 第 5 點:量測腳本必須 `load()` production 真正啟動的那份場景檔(2026-09-23 管理者裁決)

**條文** —— 凡量測結果要標 **(A) 級**並進入設計文件或架構決策:量測腳本**必須** `load()`
production 實際會啟動的那份 `.tscn`,`instantiate()` 後掛進 `get_tree().root`,
**不得自行組一條「型別與腳本都對」的替身節點鏈**。
第 1 點管**哪些程式碼跑了**,本點管**它跑在哪一條宿主鏈上**。
為什麼:2026-09-22 一支「真的類別 + 假的宿主」的驅動器報 194 格違規,走真實管線是 0,差一步就去改正確的程式碼;
它的檔頭自述每個字都是真的(封存檔 §H6、§H7)。
裁決是知情下的選擇 —— **本點買的不是偵測力,是自述之外多一份第三方可自行核對的物證**(裁決逐字錨點與被跳過的選項:封存檔 §H7)。

| 量測種類 | 執行環境 | 本點要求 |
|---|---|---|
| **像素**(整數格、支配色、取樣那類) | **只能開窗** —— headless 下兩條取像路徑皆 `get_image()` 為 null | 必須 `load()` 真實場景檔 |
| **結構/狀態**(場景樹形狀、屬性值、旗標) | headless 亦可 | **同樣**必須 `load()` 真實場景檔,不得自組替身 |

headless 取不到像素是 dummy rendering driver 的引擎限制,與載入哪個場景無關。
(A) 級來源:`prototypes/godot-specialist-scene-load-feasibility-2026-09-23/probe_load_real_scene.gd`,
當場查:`grep -n "get_image() is null" prototypes/godot-specialist-scene-load-feasibility-2026-09-23/run_output_headless.txt`

🔴 **物證怎麼算數**:腳本檔頭寫「我載入了真實場景」**不構成物證**。物證是**原始 log 裡留著真實宿主鏈自己算出來的量測值**
(例如 `WorldViewportContainer` 的 `position`/`size`/`stretch_shrink` 與 `WorldViewport.size` —— 自組替身時由腳本決定,
載入真實場景時由 `world_viewport_scaler.gd` 算出)。**留 log,不要只留結論;沒有 log 的「(A) 級」比照第 4 點降為 (C)。**

**兩個必踩的實作坑**:

1. **在 `_ready()` 裡直接 `add_child()` 會被引擎當場拒絕**(`Parent node is busy setting up children`)。
   改用 `get_tree().root.call_deferred("add_child", instance)` 並等 2 個 `process_frame`。
   逐字訊息:`grep -n "busy setting up" prototypes/godot-specialist-scene-load-feasibility-2026-09-23/run_output_*.txt`
2. **資料注入只有一個時機窗:`instantiate()` 之後、`add_child()` 之前**(`_ready()` 只讀一次)。
   唯一正確順序:**`instantiate()` → 設 override → `call_deferred("add_child")` → 等幀**。

**「需要合成場景」不是跳過真實場景檔的理由**:`battle_screen.gd` 的資料路徑全部可注入,要合成佈局就寫合成資料檔餵進去。
現有注入點當場查:`grep -n "_path_override" src/ui/battle/battle_screen.gd`
整組合成夾具已走通過一次(2026-09-23),原本的「停下來問」閘門已於 2026-09-24 移除(經過:封存檔 §H7);
當場查:`cat assets/data/levels/test_fixture_terrain.txt; grep "^2," assets/data/units/test_fixture_roster.txt`
🔴 **閘門拿掉的是「先問」,不是「可以組替身」** —— 不得自組替身節點鏈的禁令不變。
⚠️ **寫第二組合成夾具時,先驗兩份對得上再開始量** —— 互不相容的夾具不會報錯,只會量出一個不存在的棋盤的答案。
⚠️ 載入真實場景只在真實資料檔剛好能表達你要驗的場景時近乎零成本;需要合成資料時,成本仍是「寫夾具 + 注入 + 驗相容」。

🔴 **本點只涵蓋「真的類別 + 假的宿主」。** 下一節兩項仍為暫不立法、碰到時停下來問。
⚠️ 沒有任何 skill、lint 或閘門會檢查本點 —— 遵守與否不可觀測。

##### 兩項刻意未定義的邊界(2026-08-31 第二輪查核提出,管理者裁定暫不立法)

以下兩種情況目前**沒有規定**,而且是刻意的(都還沒真的害過人)。**碰到時停下來問,不要自行類推:**

- **輸入資料的真偽不在判準內** —— 拿手打的假 ASCII 地形呼叫真的 `Board.from_ascii()`,字面上符合 (A) 級,卻在回答一個不存在的棋盤的問題。
- **混合情況沒有等級可標** —— 4 個數字裡 3 個來自真實類別、1 個來自自製 helper,三分法沒有對應標籤。本節從未被真正的混合案例測試過。
(原始舉例:封存檔 §H8)

### ⚠️ 三項會反噬的實測事實

1. **`stretch/mode` 絕不可設 `"viewport"`。** `CanvasLayer` 的繼承鏈為 `CanvasLayer → Node → Object`,
   **不繼承 `Viewport`**,該模式下介面無法逃脫低解析度緩衝區,對話文字會模糊(專家第一輪建議、第二輪撤回:封存檔 §H9)。
2. **貼圖濾波是最可逆的設定,不是不可逆的。** 它不是逐檔案的匯入期設定;改該單一設定即可,**無須重新匯入任何檔案**。
   唯一副作用:若有節點的 `texture_filter` 被手動從 `Inherit` 蓋掉,需人工挑出改回。**真正不可逆的只有基礎解析度。**
3. **世界層/介面層分層要用 `SubViewport` + `SubViewportContainer`**,並以
   `SubViewportContainer.stretch_shrink` 讓引擎自動反推內部緩衝區尺寸 —— **不可手動設定 `SubViewport.size`**。
   機制是**引擎當場拒絕這個賦值**(值一路維持容器反推出的尺寸),不是「賦值後下一格被覆寫」—— 除錯時別循後者找。
   引擎會印出 `WARNING: Can't change the size of a ...` 警告(逐字全文:封存檔 §H9)。
   🔴 `SubViewportContainer.texture_filter` 預設 `Inherit`,**須手動覆寫為 Nearest**,否則世界層貼回外層畫面那一步仍會被 Linear 模糊一次。此項極易漏掉。

**單一 Viewport 兩條件**(ADR-0005「單一根 Viewport 假設」在分層後仍成立的前提;
實測:`prototypes/board-render-input-spike-2026-08-27/`,經過見封存檔 §H9):

- **條件一**:世界層容器以滿版錨點貼齊基準畫布,起點恆為 `(0,0)`。
- **條件二**:換算一律呼叫引擎的 `Window.get_final_transform()`,**不自己重刻** `stretch`/`keep`/`integer` 公式。
  **這是紀律要求,不是自動保證** —— 手刻公式在非 16:9 視窗會悄悄算錯而不報錯。

🔴 **游標圖層**:決定安不安全的是**游標圖層有沒有自己獨佔一顆節點**(`CursorStateHost` 持專屬 `CanvasLayer`,
實測:`prototypes/ui-canvas-scale-spike-2026-09-01/`)。誤把游標圖層與介面圖層混成同一顆節點,
實測誤差 1080p 1440px / 4K 3304px,游標系統實質失效。
**必須把「游標圖層 transform 恆等」寫成一條會執行的自動化測試,不得只靠紀律。**

### 🔴 畫面架構裁決(2026-09-01 管理者裁決,連帶改動上表)

**權威全文在 `design/art/screen-architecture.md`,逐項數字與 log 在
`prototypes/ui-canvas-scale-spike-2026-09-01/README.md`。本節只記會影響寫程式的事:**

1. **`window/stretch/mode` = `"disabled"`** —— `canvas_items` 下 `keep`+`integer` 剩下的留白是引擎渲染目標沒有涵蓋的範圍,
   任何 transform 都畫不進去(實測 2560×1440 視窗截圖為 2400×1350)。
2. **介面設計基準畫布 = 當下螢幕實際解析度**,不設固定基準、不做二次縮放(固定 1920×1080 基準在 2K 上讓 Cubic 11 點陣字鋸齒)。
3. **世界層縮放與定位手動管理 —— 整數對齊要自己保證。** 規則:**取該螢幕塞得下的最大整數倍,永遠置中**。

   | 螢幕 | 倍率 | 棋盤尺寸 | 剩餘邊區 |
   |---|---|---|---|
   | 1920×1080 | 4× | 1920×1080 | **零** |
   | 2560×1440 | 5× | 2400×1350 | 四周 80 / 45 px |
   | 3840×2160 | 8× | 3840×2160 | **零** |
   | 3440×1440 | 5× | 2400×1350 | 左右各 520 px |

🔴 **介面硬性約束(排任何介面前必讀)**:**介面不得依賴「棋盤旁邊有空位」** —— 1080p、4K 邊區為零。
對話框、HUD、好感度關係圖**必須設計成疊在棋盤上方**(半透明 / 可收合 / 遷入遷出),**不得佔用側邊固定欄位。** 黑邊裝飾邊框已取消。

🔴 **HUD 字級的硬性實作義務**:HUD 字級所需的倍率 `N` **必須呼叫 `src/ui/battle/world_layout.gd` 的 `compute_scale()` 取得,
不得自行計算,不得複製公式**(現行 `src/ui/battle/hud_layout.gd` 即是如此)。
為什麼:黑箱比對輸出永遠無法區分「共用同一份」與「兩份碰巧一致」。
字級規則本身在 `screen-architecture.md`「一之二、HUD 字級規則」節 —— **本檔刻意不複述公式**。

⚠️ **已知代價是裁決接受的,不是缺陷**:螢幕尺寸不是 480×270 整數倍時字會「掉檔」(例:1366×768 只拿到 `N=2`)。
**不要當成 bug 去修** —— 要改是一次新的裁決(會失去「單一出處」)。

🔴 **仍未決、且會擋路**:**對話正文字型只定了類別**(一般繁體中文字型、非像素字型),**具體字型尚未選定**。
**排對話畫面之前必須先選定,並為向量字型另訂字級規則** —— HUD 字級規則是點陣字專用。
(來源:`screen-architecture.md`「⚠️ 尚未涵蓋:對話正文字型」節。)

⚠️ **`GameRoot.tscn` 缺陷(已修)**:`SubViewportContainer` 掛在 `Node2D` 或裸 `Control` 底下**錨點永遠不生效**
(容器恆 `(0,0)`、內部畫布恆 `2×2px`)。`Node` 與 `CanvasLayer` 兩種父節點正常;`src/ui/GameRoot.tscn` 根節點現為 `Node`。

## Autoloads(已註冊清單)

**新增 Autoload 時必須同時更新此表,否則後來的人找不到它存在。**

| 名稱 | 掛載腳本 | 用途 | 備註 |
|---|---|---|---|
| `CursorStateHost` | `src/ui/cursor/cursor_state_host.gd` | 游標/高亮狀態系統的生命週期宿主(ADR-0005 機制一)。**薄殼,不持有狀態、不含裁定邏輯** —— 狀態與邏輯全在可 `new()` 的 `CursorState`(`RefCounted`)裡 | 2026-09-02 註冊(Story 002) |

- 🔴 **載入順序由 `project.godot` 的 `[autoload]` 節內宣告順序決定(由上而下)。** 新增第二個時,若彼此有初始化順序要求,必須在此明文記錄。
- ⚠️ **註冊 Autoload 會讓它在每一個場景啟動,包含全部測試場景** —— 新增時必須實跑全套測試確認沒有新失敗。要現值就當場跑,不要抄數字(歷史數字:封存檔 §H11)。
- ⚠️ **`class_name` 不可與 Autoload 名稱同名**(parse-time 衝突);`cursor_state_host.gd` 因此刻意不宣告 `class_name`。
- 📌 **Autoload 實例被全部測試共用。** 已有多支測試會改寫 `CursorStateHost` 全域狀態,需要顯式 setup/teardown 紀律
  (當場查:`grep -rl "CursorStateHost\.\(set_target\|register_surface\)(" tests`)。
  ⚠️ 這些測試的 teardown 是否完整、GdUnit4 隔離行為是否確認過,**未查證**。

## Allowed Libraries / Addons

- **GdUnit4 v6.2.1** — 單元測試框架,本專案第一個相依套件(2026-08-26 安裝,來源 `godot-gdunit-labs/gdUnit4`)。
  🔴 **`addons/gdUnit4/` 進版控** —— 版本釘死在提交裡,CI 不需要抓取步驟,不會出現「不同人跑的是不同版本」。
  要檔數就當場數:`git ls-files addons/gdUnit4 | wc -l`(手抄數字曾三種算法都對不上:封存檔 §H12)。
  ⚠️ **測試報告 `reports/` 不進版控**(已加入 `.gitignore`)。
  ⚠️ **GdUnit4 預設拒絕 headless 模式**,CI 指令必須帶 `--ignoreHeadlessMode`,見 `coding-standards.md` 的 CI 指令列。

## Architecture Decisions Log

**修訂歷史全文在 `docs/architecture/adr-revision-history.md`;本節只記現況**(本節過去的累積敘述:封存檔 §H13)。

- **核准門檻**:`docs/architecture/adr-acceptance-criteria.md`。
- **立場登記表(權威來源)**:`docs/registry/architecture.yaml`。**本行刻意不寫項數**(檔頭與四份複本曾並存三個值)。要數字就當場數:

```bash
awk '/^state_ownership:/{s="state"} /^interfaces:/{s="interface"} /^api_decisions:/{s="api"} \
     /^forbidden_patterns:/{s="forbidden"} /^  - /{c[s]++} END{for(k in c) print k, c[k]}' \
    docs/registry/architecture.yaml
```

| ADR | 主題 | 狀態 | 現況 |
|---|---|---|---|
| 0001 | 戰棋查詢介面原子性契約 | ✅ `Accepted`(2026-09-01);2026-10-12 整份重寫,零決策變更 | 可開始寫正式程式碼。修訂計數已因重寫歸零,不是「已修訂兩次」。未涵蓋項見該檔 `## Status` |
| 0002 | 好感度數值池資料結構與並發契約 | ✅ `Accepted`(2026-08-25) | 可開始寫正式程式碼;剩餘項皆不阻擋 |
| 0003 | 存檔系統序列化格式與型別安全 | ✅ `Accepted`(2026-08-25) | 可開始寫正式程式碼;延後項見 `adr-0003-deferred-to-implementation.md` |
| 0004 | 存檔系統原子寫入與遷移執行模型 | `Proposed` | 依一年計畫第七節**不在 12 個月範圍內**,維持 `Proposed`、不再投入。已知缺口:雲端存檔同步無人擁有 |
| 0005 | 單一游標/高亮狀態系統:裝置權威輸入架構 | ✅ `Accepted`(2026-09-01) | 可開始寫正式程式碼 |

🔴 **隨核准生效的實作硬性義務**:
1. **游標圖層必須獨佔一顆 `CanvasLayer`,不得與介面圖層共用**(ADR-0005)。
2. **機制四之二必須自行過濾 `InputEventKey.echo`**(引擎 `event_is_action()` **不過濾**,已實測;ADR-0005)。
3. **ADR-0001:`authoritative_write_in_progress` 的內部表示是「深度計數器」,不是布林。**
   進入 `commit_authoritative_change()` 深度 +1、離開 −1,**只有深度由 1 歸 0 時才遞增 `combat_state_version`**,巢狀內層提交不遞增。
   對外形狀不變:`write_window_is_open() -> bool` 與唯讀屬性 `authoritative_write_in_progress: bool` 回傳「深度 > 0」。
   為什麼不能是布林(會違反 ADR 自己的驗收條件、某種放法造成部分寫入):見 ADR 機制二「為什麼不能是布林」段。
4. **ADR-0001:守衛必須選擇性掛載**(未掛載時預設放行);`BattleState.create()` 的初始站位**不走提交入口、版本號維持 0**,做法是守衛在放置迴圈完成之後才掛載。

- **引用 `Proposed` ADR 的 story 會被自動阻擋**(`docs/CLAUDE.md`)—— 擋 `src/`,**不擋 `prototypes/`**。
  `/story-readiness` 會遞迴追 `Depends On` 鏈並偵測循環。
- **戰棋系統的 OQ-2 已關閉、epic 已 `Ready`**。當場查:
  `grep -n "目前本節無待清償的阻擋項" design/gdd/tactical-combat-system.md`、`grep -n "Status" production/epics/tactical-combat/EPIC.md`
- **涵蓋數字唯一來源**:`docs/architecture/traceability-index.md`(本檔不抄)。當場查:
  `grep -n "| Foundation |" docs/architecture/traceability-index.md`(已知缺口:`TR-save-030`)。
- **「待第八輪」**:第八輪 `/architecture-review` 從未執行。
- **跨文件銜接缺口 C1~C7 全部已關閉**(見 `docs/consistency-failures.md` 模式 G 節)。
- **重複失誤紀錄**:`docs/consistency-failures.md`。**撰寫或修訂 ADR 前請先讀該檔。** 本行不宣告任何次數 —— 要次數就讀該模式的表。

## Engine Specialists

- **Primary**: godot-specialist
- **Language/Code Specialist**: godot-gdscript-specialist (all .gd files)
- **Shader Specialist**: godot-shader-specialist (.gdshader files, VisualShader resources)
- **UI Specialist**: godot-specialist (no dedicated UI specialist — primary covers all UI)
- **Additional Specialists**: godot-gdextension-specialist (GDExtension / native C++ bindings only)
- **Routing Notes**: Invoke primary for architecture decisions, ADR validation, and cross-cutting code review. Invoke GDScript specialist for code quality, signal architecture, static typing enforcement, and GDScript idioms. Invoke shader specialist for material design and shader code. Invoke GDExtension specialist only when native extensions are involved.

### File Extension Routing

| File Extension / Type | Specialist to Spawn |
|-----------------------|---------------------|
| Game code (.gd files) | godot-gdscript-specialist |
| Shader / material files (.gdshader, VisualShader) | godot-shader-specialist |
| UI / screen files (Control nodes, CanvasLayer) | godot-specialist |
| Scene / prefab / level files (.tscn, .tres) | godot-specialist |
| Native extension / plugin files (.gdextension, C++) | godot-gdextension-specialist |
| General architecture review | godot-specialist |
