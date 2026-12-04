# 兩句說明文字 UX 規格(2026-12-04)

> 作者:ux-designer。依據:`docs/reviews/rulings-2026-12-03.md` 第 47 列;`docs/reviews/dev-jargon-ux-2026-12-03.md`;`docs/reviews/dev-jargon-wording-narrative-2026-12-03.md`(措辭對齊其第四、二節)。
> 範圍:只寫文件,未改任何程式或 `strings.csv`。**未開窗核對畫面**(上班時段不開窗);版面判斷為讀碼推論,逐條標在文末。
> 平台前提:滑鼠與手把同等,不得有只靠游標懸停才看得到的資訊;文字不靠顏色單獨承載。

---

## 項目一:「先猜後看」設定畫面說明句

**出現在哪**:設定畫面(`src/ui/shell/SettingsScreen.tscn`),`Panel/ContentMargin/Rows` 這個 VBoxContainer 裡、`EgmToggleRow`(CheckButton,文字「先猜後看」)正下方、`HideAffinityRow` 之上,新增一個唯讀 `Label`(暫名 `EgmHintLabel`)。

**什麼時機**:**常駐**——畫面一開就看得到,不隨焦點、不靠懸停。
- 為什麼不用提示氣泡(tooltip):hover-only,手把到不了,違反平台前提。
- 為什麼不做「焦點移到該列才顯示」:要多寫一套焦點監聽,而這個畫面只有 7 列,常駐一行成本更低,滑鼠與手把看到的完全一樣。

**文字草稿**(沿用敘事總監首選句,標點全形):
> 移動前先標記你預期的效果，事後對照實際結果。

- key 建議:`shell.settings.egm_hint`(新增 1 列)。
- 刻意不加「預設關閉」:開關本身已顯示開/關狀態。

**版面放得下的依據**
- 現行 Panel 為寫死的 `offset ±160 × ±150`(320×300),見 `SettingsScreen.tscn` 第 24~27 行;`settings_screen.gd` 檔頭也自承 AC9(隨解析度縮放)**未落地**。故本畫面不走 HUD 字級規則(`design/art/screen-architecture.md` 的 HUD 字級節),本項**不得**自行引入縮放,維持與其餘列同一套字級。
- 最小視窗 960×540 下 Panel 只佔高 300 / 540,上下各剩約 120;預估新增 2 行小字(320 寬扣邊距約容納十八九個中文字,草稿 21 字,折成 2 行)後內容高仍在 300 以內。**此為估算,見文末未查證 1。**
- 必須:`autowrap_mode = AUTOWRAP_WORD_SMART`,並給 `custom_minimum_size.x`(例如 280),否則 VBox 內的自動換行 Label 會縮成一欄寬。
- 字型/字級:與同畫面其他 Label 相同(不縮小到比現有列更小);不得只靠變淡色表達「這是說明」——位置與縮排已足以辨識。顏色/對比由 art-director 定。

**程式要改的檔**
| 檔 | 改什麼 | 把握 |
|---|---|---|
| `src/ui/shell/SettingsScreen.tscn` | 在 `EgmToggleRow` 後插入 `EgmHintLabel`(Label,autowrap,不可聚焦) | 讀得到,確定 |
| `src/ui/shell/settings_screen.gd` | 加 `const TEXT_EGM_HINT`、`@onready` 取節點、`_ready()` 內 `.text = Loc.localize(...)`。**焦點鏈不動**(鏈是 `_ready()` 內用具名節點陣列建的,Label 不在其中;Label 預設 `focus_mode = NONE`) | 確定;是否有既有測試數 `Rows` 子節點數量:**待程式專家確認** |
| `assets/data/locales/strings.csv` | 新增 `shell.settings.egm_hint` 一列 | 確定 |

**CSV**:新增 1 列(`shell.settings.egm_hint,移動前先標記你預期的效果，事後對照實際結果。`)。注意值內有全形逗號,與欄位分隔逗號不同,不需引號;若程式專家以半形逗號撰寫則必須加引號。改後走 `tools/build/run_tests_with_import.sh`。

**驗收條件(QA)**
1. 設定畫面開啟時,「先猜後看」開關下方**無需任何操作**即可看到這句,滑鼠與手把皆然。(通過/不通過)
2. 這句文字走 `Loc.localize`;原始碼與 `.tscn` 內無該句中文字面值。
3. 960×540 與 1920×1080 各開一次:整句完整可見,沒有被裁切、沒有蓋到下一列、「返回」鈕仍在 Panel 內。
4. 鍵盤上下鍵與手把 d-pad 的焦點順序與改動前完全相同(先猜後看→隱藏好感度→主音量→音樂→音效→靜音→返回),說明 Label 從不取得焦點。
5. 開關開/關切換、返回後再進入,行為與改動前一致(此句不隨狀態改變)。

---

## 項目二:「默契耗損」第一次出現時的說明

**出現在哪**:戰鬥中出雙人搭檔牌時的出牌確認面板(`src/ui/battle/card_confirm_panel.gd`)。程式 `_apply_cost_block()` 中 `CostBlock.Kind.WEAR` 分支顯示兩列:
- `_cost_label`:「代價：默契耗損 %d」(CSV:276)
- `_cost_detail_label`:「%s×%s　本場已耗損 %d/%d」(CSV:277)

**說明放哪**:用既有的 `_cost_note_label`(目前只在「關係冷淡，改付血」的 HP 分支使用,**WEAR 分支從不使用它**,因此是一個已建好、已在版面內、此刻空著的槽位)。不新增節點。

**什麼時機——兩種做法**
- **做法 A(推薦):每次顯示 WEAR 確認面板都顯示。** 理由:槽位空著,多放不增加列數;不需要任何「看過沒」狀態(UI 不得持有遊戲狀態,`ui-code.md`);手把玩家若第一次快速連按確認,漏看的話之後還有機會。缺點:多次出牌後同一句反覆出現,略吵。
- **做法 B(管理者原話「第一次出現時一次」):每個遊戲階段只顯示第一次。** 需要一個階段內旗標,可仿 `src/ui/campfire/campfire_hint_state.gd`(`static var _no_change_hint_shown` + `mark_*()` + 重設函式)。優點:不吵;缺點:漏看就沒了、要寫旗標與重設、試玩的陌生人若在這一刻分心就永遠沒看到。旗標跨戰鬥是否重設屬規格選擇——我建議「整場遊戲只一次、重新開始遊戲才重設」,與營火那個先例一致,但**我沒讀 `campfire_hint_state.gd` 的重設時機,需程式專家確認**。
- **需要管理者裁決:A 或 B。** 我推薦 A,因為本專案的試玩目的是觀察陌生人,而最大風險是「說明只出現一次、剛好沒看到」。

**文字草稿**(敘事總監備案句改寫;與「好感」是兩套數值,故明講):
> 兩人搭檔出牌會耗損默契，本場耗損滿了就不能再搭檔。

- key 建議:`battle.card_confirm.fray_hint`(新增 1 列)。
- 敘事總監報告第二節曾指出玩家可能把「默契」與「好感度」當成同一套。若要在句中澄清,可加第二句「默契只計這一場。」——**但「默契耗損是否只在本場、與好感度無關」是規則事實,我沒查規則文件,須 game-designer 核實才能寫**(「本場已耗損」字樣暗示是本場計數,屬推測)。未核實前採上面單句。
- 不用「折損」「Fray」等舊詞。

**版面放得下的依據**
- 面板尺寸由 `card_confirm_panel.gd` 第 51~52 行 `PANEL_WIDTH_FPX_MULTIPLIER = 24.0`、`PANEL_HEIGHT_FPX_MULTIPLIER = 22.0` 乘 `HudLayout.font_size(window_size)` 決定,再被 `panel_rect()`(第 826 行起)以可用高度夾限。字級倍率走既有 HUD 字級規則(`design/art/screen-architecture.md` 的「一之二、HUD 字級規則」,倍率來自 `WorldLayout.compute_scale()`),**本項不得自行算字級**。
- 面板寬為 24 個字級單位,草稿 22 字,**約剛好一行或折兩行**;`_build_label()` 已設 `AUTOWRAP_WORD_SMART`(第 797 行),所以不會溢出寬度。
- **風險在高度**:面板高是固定的 22 個字級單位並被可用高度夾限;WEAR 分支新增顯示的 note 列(1~2 行)是新的高度需求。最小視窗 960×540 最吃緊。**我無法只讀碼判斷放不放得下,見文末未查證 2。**若放不下,退路(依序):①草稿縮短成「搭檔出牌會耗損默契，滿了本場不能再搭檔。」②改放進 `_cost_detail_label` 下方同一槽位但只顯示一行 ③向 art-director/程式專家請示是否調 `PANEL_HEIGHT_FPX_MULTIPLIER`(屬版面決定,不是我單獨決定)。

**程式要改的檔**
| 檔 | 改什麼 | 把握 |
|---|---|---|
| `src/ui/battle/card_confirm_panel.gd` | 加 `const TEXT_FRAY_HINT`;`WEAR` 分支內設 `_cost_note_label.text` 並 `visible = true`(做法 A 即到此為止;做法 B 另加旗標判斷) | 讀得到,確定 |
| `assets/data/locales/strings.csv` | 新增 `battle.card_confirm.fray_hint` 一列 | 確定 |
| (做法 B 才需要)新檔如 `src/ui/battle/…_hint_state.gd` | 仿 `campfire_hint_state.gd` 的靜態旗標 | **待程式專家確認**放哪、何時重設 |
| `src/ui/deck/deck_edit_screen.gd:274` | 同樣使用 `cost_fray_format` 顯示在編牌組畫面 | **我沒讀此處上下文**,是否也需說明(玩家可能在編牌組先看到這個詞)待程式專家與管理者確認;本規格預設**不改**,只涵蓋出牌確認面板 |
| 既有測試 | 有無斷言 WEAR 面板 `_cost_note_label` 不可見/diagnostic 回傳空字串(`card_confirm_panel.gd` 第 713 行附近有診斷函式 `diagnostic_cost_note_text` 之類) | **待程式專家確認**,可能需調整 |

**CSV**:新增 1 列。與項目一合計共 **2 列**。

**驗收條件(QA)**
1. 出一張雙人搭檔牌開啟確認面板:代價列「代價：默契耗損 N」、進度列、以及上述說明句**同時可見**。(通過/不通過)
2. (做法 A)換另一張搭檔牌再開,說明句**依然出現**。(做法 B)第二次開**不出現**;重新開始遊戲後再次出現。
3. 出一般扣血牌(HP 分支)時,**不出現**此句;「關係冷淡，改付血」那句行為不變。
4. 付不起(UNAFFORDABLE)、被擋(BLOCKED)面板不出現此句。
5. 960×540 與 1920×1080 各開一次:說明句完整可見,不蓋住確認鈕、不超出面板底緣。
6. 全程無硬編中文字面值;文字走 `Loc.localize`。
7. 手把開啟面板與滑鼠開啟看到相同內容;說明不依賴懸停或顏色。
8. 全套測試以 `tools/build/run_tests_with_import.sh` 重跑,回報貼 `ENGINE EXIT`、`Overall Summary` 原始行(見 `CLAUDE.md` 2026-10-12 裁決硬性義務)。

---

## 未查證、靠推測的部分(逐條)

1. **設定畫面高度**:估算新增兩行後內容仍小於 320×300 的 Panel,依據只是「7 列 + 2 行小字」的粗估,**沒有開窗、沒有查 Godot 預設主題列高**。PanelContainer 內容超過寫死 offset 時會被撐大,生長方向由 `grow_vertical` 決定(未查),可能造成 Panel 不再置中。
2. **確認面板高度**:`HudLayout.font_size()` 在 960×540 的實際數值我沒查(依 Cubic 11 放大 2 倍推測為 22px,則面板高約 484px,已接近 540),因此多一列是否被 `avail_height` 夾壞**完全未驗證**,是本規格最大風險。**驗證須開窗,由管理者在家簽核**(上班時段不開窗)。
3. 「默契耗損只計本場、與好感度無關」——**規則事實,未查**;句中因此沒有寫。
4. `_cost_note_label` 在 WEAR 分支是否真的從不被別處設定:只讀了 `_apply_cost_block()` 與 `_format_hp_cost()`,**沒有全檔搜尋其他寫入點**。
5. 營火 `campfire_hint_state.gd` 的重設時機:只看到 grep 命中的前幾行,**沒讀完整檔**。
6. 設定畫面其餘 Label 的字型/字級是引擎預設主題還是 Cubic 11:**未查**;項目一要求「與同畫面其他 Label 一致」,實作者須自行核對。
7. 有無測試檢查設定畫面 `Rows` 子節點數、焦點鏈長度、或 `diagnostic_cost_note_text` 在 WEAR 分支為空:**未查**。
8. 「隱藏好感度顯示」那個開關同樣沒有說明句;不在本單範圍,但若陌生人試玩後仍卡住,建議同法處理。
9. 未檢查 `deck_edit_screen.gd:274` 的上下文(見上表)。
10. 「陌生人是否看得懂」這句話本身,**只能靠試玩驗證**;草稿只是依敘事總監用語推出。

## 需要管理者裁決
僅一項:**項目二做法 A(每次都顯示,推薦)或做法 B(只顯示第一次,需新增旗標)**。項目一無待裁決事項。
