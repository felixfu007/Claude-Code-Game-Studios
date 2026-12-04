# 午休截圖審查四問題分流(2026-12-04)

作者:lead-programmer。只查不改,未跑引擎、未開窗;所有結論來自讀程式、讀資料檔、讀驅動原始輸出與看圖。
來源:`production/qa/evidence/lunch-capture-review-2026-12-04.md`,圖 `prototypes/capture-2026-12-04-lunch/out/`,驅動 `prototypes/capture-2026-12-04-lunch/capture_driver.gd`,引擎輸出 `prototypes/capture-2026-12-04-lunch/run_output_windowed.txt`。

## 總表

| 問題 | 判定 | 要動程式嗎 | 要誰決定 |
|---|---|---|---|
| A 暗化卡看不到原因 | **驅動造成**(本次畫面);另有一個**設計空缺**(無文案的原因) | 不用(驅動);空缺另議 | 空缺要 UX 決定要不要補文案 |
| A' card_23 顯示「緊急補血」 | **設計如此**(不是缺陷、也不是驅動改壞名字) | 否 | 否 |
| B 輸血確認面板沒有「零代價」「施放者」 | **設計如此**(規格沒定義這兩列),但是個體驗缺口 | 視決定 | UX 決定 |
| C 面板大、無焦點樣式、蓋住標題 | **設計如此**(尺寸是佔位判斷;標題被蓋是模態面板的行為);焦點樣式是規格空缺 | 視決定 | UX 決定(焦點樣式、尺寸) |
| D 血量讀數與「關係圖 [R]」疊字 | **遊戲缺陷**(真實版面,非驅動造成) | 要 | 不需管理者;小修,建議交 ui-programmer |

---

## A 游標停在暗化卡時詳情看不到「為什麼打不出去」

**判定:驅動造成。** 另附一個真實存在、但與本次畫面無關的設計空缺。

### 證據

1. 詳情面板**有**畫原因的欄位,不是沒做:`src/ui/battle/hand_bar.gd` 的 `_update_detail_panel_content()` 有一行 `_detail_reason_label.text = String(face.get("unplayable_reason", ""))`,空字串時 `_layout_detail_labels()` 以 `label.visible = label.text != ""` 把它隱藏。
2. 原因文字來源:`src/ui/battle/battle_screen.gd` 的 `card_unplayable_reason_text()` 經 `unplayable_reason_key()` 翻成字串;該表**只有** `NO_LEGAL_TARGET` 回 `&""`(檔內註解逐字:「NO_LEGAL_TARGET 仍無文案(UX 表沒有對應列)」)。
3. 驅動把 card_23 改成這個形狀(`capture_driver.gd` 的 `_heal_dim()`):
   ```
   c.cost_type = Card.CostType.HP
   c.cost_amount = 5
   ```
   但 card_23 的真實資料列是 `assets/data/cards/vs02_cards.txt` 第 27 行 `card_23,HEAL,0,0,0,-1,-1,0,2,ONLY,PAIR,1,12,1,3,BASE`,代價類型是 **PAIR**、且 `partner_unit_id` 已有值(固定對象 藍亭萱)。
4. 引擎判定路徑(`src/gameplay/cards/card_play_session.gd`):`card_unplayable_reason()` 的 HEAL 分支是 `if not _is_fixed_target_card(card) and not _is_ranged_pick_card(card): return NO_LEGAL_TARGET`。
   - `_is_fixed_target_card()` 要求 `cost_type == PAIR` —— 被驅動改成 HP 後為 **false**。
   - `_is_ranged_pick_card()` 要求 `partner_unit_id < 1`(原始碼 `card.partner_unit_id >= 1` 即回 false)—— card_23 的 partner 仍是藍亭萱,為 **false**。
   - 兩者皆 false → 回 `NO_LEGAL_TARGET` → 無文案 → 原因列被隱藏。
   也就是驅動造出了一個**真實資料裡不存在的卡形狀**(HP 代價 + 固定夥伴),它落在「無合法目標」這個沒有文案的分支,而不是「血量不足」(那條有文案 `battle.card_reason.hp_insufficient_format`,`strings.csv` 第 285 行)。
5. 驅動自己的診斷**不足以證明原因欄位為空**:`run_output_windowed.txt` 的 `z3_text` 來自 `diagnostic_detail_panel_text()`,而該函式(`hand_bar.gd` 第 582 行起)只回 `_detail_text_label.text`,**不含 `_detail_reason_label`**。所以「引擎輸出 z3_text 也只有這兩行」這句話不能當作原因欄位為空的證據。畫面上看不到原因,是上面第 4 點的推論結果,不是診斷直接量到的。
6. 同一份輸出顯示 `0:card_23:playable=false:dim=0.55` 與 `1:cap_b:playable=false:dim=0.55`,即逐張暗化本身運作正常(story-032 AC-10~13 的範圍)。

### 若要在畫面上驗「原因即顯」
換一張真實會產生有文案原因的卡(例如真實的 HP 代價卡 + 付款人血量不足,story-020a 的 `3_unaffordable` 取景就是這種),詳情應顯示「某某血量不足」。**這條路徑我只讀了程式,沒有跑,標為未驗證。**

### 設計空缺(真實存在,與驅動無關)
`NO_LEGAL_TARGET` 的卡會暗化(story-032 設計問題 3「沒有合法目標算」),但**詳情面板沒有任何原因**。story-032 設計問題 3 寫的是「原因交給詳情面板文字」,而 `design/ux/card-rework-ui-2026-11-17.md` 1.3 的原因表**沒有對應列**(story-020d 註解亦承認),story-032「不在範圍內」又寫「改動詳情面板原因文字」。三處合起來:該情況目前**沒有人負責寫文案**。
- 真實資料中會不會出現:甲類(`TEMPORARY_STAT_MODIFIER`)非固定對象且射程內沒有合法目標時走這條 —— 會,但我**沒有逐張清點真實卡表**,頻率未查證。
- 建議:交 UX 決定要不要補一列文案(例如「附近沒有可選的對象」),需新字串鍵與 `unplayable_reason_key()` 一個分支。粗估 0.5 天(含測試)。**不是本次截圖的缺陷,不阻擋 story-032 驗收。**

### A' card_23 被驅動改過卻顯示「緊急補血」
**設計如此,不是缺陷。** 牌名來自 `assets/data/cards/vs02_card_text.txt` 第 37 行 `card_23,緊急補血,...`,以卡的 id 查文案;驅動只改了代價欄位,沒改 id,所以名字照舊。輸血才是 card_14(同檔第 28 行)。審查把「被改過」與「顯示的名字」連在一起是誤會。
另一件值得知道的事:驅動以 `has_method("duplicate_card")` 決定是否複製,而 `src/` 內 **grep 不到 `duplicate_card`**,所以實際走的是 else 分支 —— **直接修改了共用的 card_23 物件本身**(不是複本)。對一次性驅動無害,但驅動的註解「造的變體」與實際行為不符。

---

## B 輸血(card_14)確認面板沒顯示「零代價」與施放者

**判定:設計如此(規格沒有這兩列),但是個值得決定的體驗缺口。**

### 證據
1. 規格 `design/ux/card-rework-ui-2026-11-17.md` 1.1 只定義三種代價版面(付血、折損、各付血);**沒有「零代價」那一種**。1.1 另寫「雙人卡另加一行目前關係」—— **也沒有任何一列寫施放者**。
2. 程式依規格:`battle_screen.gd` 的 `_build_cost_block()` 在代價種類不是 HP/WEAR 時落到 `block.kind = CardConfirmPanel.CostBlock.Kind.NONE`;`card_confirm_panel.gd` 的 `_apply_cost_block()` 對 `NONE` 走 `_:  pass`,所有代價列保持隱藏。
3. 面板顯示的四列正是:標題(牌名)、作用對象、`回復:血量 10 → 15`(`show_heal_preview()`)、確認 —— 與截圖逐項吻合。
4. 「零代價」「徐培恩施放」的說法來自**牌面文字**(`vs02_card_text.txt` 第 28 行「…不需付出代價」)與驅動 README 的預期,**不是規格要求**。牌面文字在手牌詳情面板看得到,但按確認後的面板不重複。
5. 施放者在整個確認面板**所有類別都不顯示**(甲類、丙類、直傷皆無),不是輸血獨有。對補血卡尤其明顯,因為「作用對象」只列受者。

### 若要補
- 建議交 UX 決定:(1) 要不要在 `NONE` 時顯示一行「代價:無」(2) 要不要加「施放:徐培恩」一列(或併進標題)。
- 程式面:`CostBlock.Kind.NONE` 在 `card_confirm_panel.gd` 補一個分支 + 新字串鍵 + 對應測試;施放者需要 `battle_screen.gd` 傳一個欄位進面板。粗估 0.5~1 天(含 `strings.csv` 與測試,不含 UX 定稿)。
- 受影響檔:`src/ui/battle/card_confirm_panel.gd`、`src/ui/battle/battle_screen.gd`、`assets/data/locales/strings.csv`、`design/ux/card-rework-ui-2026-11-17.md`(先改規格)。
- **需要 UX 決定,不需要管理者**,除非 UX 認為「零代價」屬文案裁決。

---

## C 確認面板很大、字擠左上、確認無焦點樣式、蓋住標題

**判定:設計如此(三項各自不同的原因);其中「確認無焦點樣式」是規格空缺。**

### C1 面板很大
- `src/ui/battle/card_confirm_panel.gd`:`PANEL_WIDTH_FPX_MULTIPLIER = 24.0`、`PANEL_HEIGHT_FPX_MULTIPLIER = 22.0`,倍率單位是 `HudLayout.font_size()`。
- 來歷:檔頭註解逐字說明這是**佔位判斷、不是規格寫死的數字**(「版面尺寸是本檔自己的判斷…規格只定了要顯示哪些欄位,沒有定尺寸」),原為「容得下丙類五列或甲類六列、在 960×540 最小視窗」。`git log -S` 顯示高度由 **18 → 22** 發生在 `77b674f`(story-020a,加代價區塊,diff 內註解「tall enough for…」不變)。
- 實際高度還受 `panel_rect()` 限制:`min(22×fpx, 底部說明列頂緣 − 間隙 − 安全區頂)`(story-020c 加的上限)。1920×1080 時 `fpx = 11×4 = 44`,`22×44 = 968`,可用高度約 `938 − 22 − 54 = 862`(我用常數與截圖推算,**未跑引擎量**),所以截圖看到面板被這個上限截住、從安全區頂緣一路拉到說明列上方,與圖吻合。
- 結論:面板固定高度是為了**最長的版面**(甲類六列 + 代價區塊)預留,輸血只有四列,所以下方留白。這是佔位尺寸的已知後果,不是計算錯誤。

### C2 「確認」看不出焦點樣式
- `_button_label` 是 `Label`(`_ensure_nodes()` → `_build_label()`),`mouse_filter = IGNORE`,**不是 Button、不可聚焦**。檔頭註解明說確認/取消輸入由 `battle_screen.gd` 分派、本檔不處理輸入。實際確認鍵是 Enter(底部說明列顯示「確認 Enter 取消 Esc」,圖上可見)。
- 規格面:我在 `design/ux/skill-card-play.md` grep「確認鈕/焦點/確認按鈕/focus」**沒有找到任何對確認面板按鈕焦點樣式的規定**(只命中兩行與手牌列例外有關的加註)。`card-rework-ui-2026-11-17.md` 1.2 只規定付不起時「鈕面寫 無法出牌」。
- 所以:沒有規格要求它長得像按鈕。但 `.claude/rules/ui-code.md` 要求「鍵盤/滑鼠與手把皆支援」—— 目前面板上**沒有可點的確認鈕**(滑鼠玩家要靠底部說明列的按鈕還是只能按 Enter,我**沒有查證**滑鼠路徑,標未驗證)。

### C3 面板切掉上方標題一半
- 圖上被蓋住的是 HUD 的回合狀態列「第 1 回合・我方行動」(`HudLayout.status_label_rect()` 在安全區左上角)。面板(模態)置中於 `safe_rect` 頂緣以下,寬 24×fpx,置中後左緣約 432px,蓋住狀態列右半。
- 這是模態面板疊在 HUD 上的行為;`design/art/screen-architecture.md` 規定「介面疊在棋盤上方」,沒禁止模態蓋住 HUD。因此**不是裁切缺陷**,是遮罩加面板的疊放。審查說「切掉上方標題一半」指的是這個。

### 若要改
- 面板高度改為「貼內容」(依顯示列數)是合理方向,但這會動 `panel_rect()` 的契約(`tests` 與 `controls_hint_bg_rect` 上限邏輯),不是一行改動。粗估 1 天(含測試與三解析度驗證)。
- 焦點樣式要先有 UX 規格(是否做成可點按鈕、焦點框長相)。
- **需要 UX 決定;尺寸屬佔位判斷,UX 或美術定稿前不建議動。** 不阻擋 story-032 驗收。

---

## D 左上藍亭萱血量讀數與「關係圖 [R]」疊在同一位置

**判定:遊戲缺陷(真實版面,非驅動造成)。**

### 兩者各自的位置算法
- **「關係圖 [R]」**:`src/ui/battle/hud_layout.gd` 的 `relation_minimap_toggle_rect()`,位置 = 一致率計數器正下方一個間隙,左緣同安全區左緣;大小 = `small_font_size × (6.5, 1.6)`。常數:`LABEL_HEIGHT_MULTIPLIER 1.5`、`LABEL_GAP_MULTIPLIER 1.0`、`TITLE_SAFE_INSET_FRACTION 0.05`。
  1920×1080(`fpx=44`,`small=33`)我手算:狀態列 y 54~120、計數器 y 164~230、按鈕 **y 274~327、x 96~310**(未跑引擎,數字與截圖上按鈕位置吻合)。
- **血量讀數**:`src/ui/battle/board_view.gd` 的 `hp_text_rect_in_cell()` = 格內 `(0, HP_TEXT_TOP_MARGIN=0)`、高 `HP_TEXT_HEIGHT=8`(原生像素),即**每個格子的最上緣**,隨棋盤倍率放大。棋盤在 1920×1080 為 4×,格寬 128px,棋盤左上約 (128,156):格 (0,1) 的血量文字約 **x 128~256、y 284~316**。
- 兩個矩形相交(284~316 落在 274~327 內),所以疊字。沒有任何一方讓位。

### 現有緩解為何不夠
`battle_screen.gd` 的框淡化(`HudLayout.frame_alpha_for_cell` + `OVERLAP_FADE_ALPHA = 0.35`)有把 `_relation_toggle_button` 納入(第 1635 行附近),截圖上按鈕確實變淡。但淡化只降透明度,**世界層文字仍在下面**,兩段字疊在一起就成亂碼(圖上「關2/30[R]」)。

### 只在游標停在最上方單位時才撞嗎?真實遊戲多常發生?
- 撞的條件:游標在**棋盤第 2 列(y=1)、第 1~2 欄(x=0~1)附近的格子**,且該格單位有顯示血量文字(血量文字只在游標啟用時畫,`show_hp_text`)。
- **驅動不是特例**:驅動載入的是真實的 `vs02_terrain.txt`,而名冊檔 `assets/data/units/vs02~vs05_roster.txt` 的 unit 1(第一位我方單位,藍亭萱)起始位置都是 `(0,1)`(欄位 `…,1,1,0,1` 末兩欄 start_x=0、start_y=1);只有 `vs01_roster.txt` 是 `(0,2)`。也就是 **5 關中有 4 關**,第一位我方單位開局就站在撞格上,而游標開局預設落在它身上(驅動診斷 `cursor_cell=(0,1) active=true`)。
- 其他列(y=0、y≥2)在 1920 時不撞;(1,1) 格因按鈕寬到 x=310 而部分撞。**960×540 的精確座標我沒有算**,只引用審查「態 1~5 兩尺寸都出現」的說法。
- 頻率:關卡一開始、以及玩家把游標回到那位單位時都會撞,屬**高頻**,不是邊角案例。單位移走後該格不撞,但回合開始時選第一位單位會再撞。

### 建議修法
- 方案一(最小):血量文字在與任何 HUD 框重疊時讓位(例如該單位血量文字改畫在格底,或框重疊時隱藏血量文字)。
- 方案二:關係圖按鈕移出棋盤左上第 2 列(位置是 `hud_layout.gd` 單一函式,`relation_minimap_rect` 與 `relation_detail_rect` 都由它推導,改一處連動)。但這會動既有版面承諾(2026-11-20 UX 方案 1),需 UX 確認。
- 方案三:按鈕淡化時一併給它不透明底色(蓋住底下文字),不動位置。最省,但可能與像素風底色規定牴觸。
- 我傾向方案三或一,避免動版面。
- 影響檔案:`src/ui/battle/hud_layout.gd`(方案二)或 `src/ui/battle/board_view.gd` / `src/ui/battle/battle_screen.gd`(方案一、三),加一條斷言「血量文字矩形與各 HUD 框不相交」的測試(用真實矩形函式,不抄座標)。
- 粗估:方案三 0.5 天;方案一 1 天;方案二 1~1.5 天(含重驗關係圖面板與手牌列不重疊的既有測試)。
- 需要決定:**不需要管理者**;方案二才需 UX。**屬 Check 5 人眼項,需開窗復拍(午休)確認。**

---

## 未驗證項(誠實登記)

- A:真實「血量不足」路徑在詳情面板的顯示,只讀程式未跑。
- A:`NO_LEGAL_TARGET` 在真實卡表的出現頻率未清點。
- C:滑鼠玩家是否有可點的確認入口未查。
- C、D:1920×1080 以外的座標為推算或引用審查,非引擎量測。
- 全部:未跑任何測試,未動任何程式。
