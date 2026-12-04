# Story 011:開場/結尾頁面順序表 —— 解析器 + 資料檔 + 字串(S-1)

> **Epic**: `production/epics/game-shell/EPIC.md`
> **Status**: Done-pending-visual(2026-12-04,協調者全套 2901 綠;合入 `e5dc816`/`c60b00c`;畫面待午休目視)
> (前一狀態,保留:**Status**: Ready(2026-12-04)—— 純新增檔(`strings.csv` 除外,見 Affected Files),不碰任何既有程式碼檔。🔴 **字串內容為「待定」**(見下方「文字內容」節),但待定項全部是資料改動,不擋本單開工。)
> **Type**: Logic
> **Estimate**: S(0.5 天,`lead-programmer` 粗估,未驗證)
> **建議擁有者**:`gameplay-programmer`(派工時由協調者確認)
> **依據**:
> - 技術評估 `docs/reviews/opening-ending-tech-2026-12-04.md`(`lead-programmer`)第 1.3、3、6 節(本單 = 該檔第 6 節的 **S-1**)
> - 正文草稿 `design/narrative/opening-ending-draft-2026-12-04.md`(writer,**Canon level: Provisional**)
> - 管理者裁決 `docs/reviews/rulings-2026-12-03.md` 第 46、48~51、54~56 列(當場查:`grep -nE "^\| *(46|48|49|50|51|54|55|56) *\|" docs/reviews/rulings-2026-12-03.md`)

## 為什麼

管理者 12-04 裁決下半天主線「先做開場與結尾」(第 46 列)。技術評估結論:**不沿用支援對話畫面**(說話者只收名冊 1~5、台詞必須先登記成配對對話、會牽動 7 支以上既有測試),改做一個最小的頁面畫面。本單只做它的**資料層**:讀一張「頁面順序表」,吐出「第幾頁、誰說、哪個字串鍵」。

## Acceptance Criteria

- [ ] **AC1** 新增純解析器 `src/gameplay/narrative/story_pages_script.gd`(`class_name StoryPagesScript`,`RefCounted`),比照 `SupportConversationScript` 的「解析與讀檔分離」:解析函式吃字串、回傳 `Array` of `{speaker: StringName, text_key: String}`,依 `seq` 排序;另一個薄函式負責讀檔。
- [ ] **AC2** 新增資料檔 `assets/data/narrative/story_pages.txt`,欄位 `sequence_id,seq,speaker,text_key`,`#` 開頭為註解,檔頭寫明欄位意義。`sequence_id` 至少有 `opening`、`ending` 兩組。`speaker` 合法值只有兩種:**空 = 旁白**、**`doll` = 人偶**。🔴 **副檔名必須是 `.txt`**(`coding-standards.md`:`assets/` 下資料檔用 `.csv` 會被 Godot 當翻譯檔匯入,而全套照樣綠)。
- [ ] **AC3** 解析器拒絕(`push_error` + 回傳空結果,**不得用 `assert()`** —— 見 `coding-standards.md`「release 匯出會整句移除 assert」)以下每一種,各有一條單元測試:欄位數不對、`seq` 非整數、同一 `sequence_id` 內 `seq` 重複、`speaker` 不是空也不是 `doll`、`text_key` 為空、要求的 `sequence_id` 不存在。
- [ ] **AC4** 一條測試讀**真實** `story_pages.txt`,斷言其中每個 `text_key` 都存在於 `strings.csv`(`Loc.localize()` 回傳值不等於鍵本身,或專案既有的等價判定;實作者寫明用哪個)。這是「讀真實版控資料」的登記例外,測試檔頭須依 `.claude/rules/test-standards.md` 宣告。
- [ ] **AC5** `strings.csv` 新增 `story.opening.p01`~`p13`、`story.ending.p01`~`p10`、`story.speaker.doll`(人偶)、`story.ui.next`(繼續)、`story.ui.skip`(略過)。正文照下方「文字內容」表填入。多行頁面的換行寫法**比照 `strings.csv` 既有慣例**,實作者查證並在回報寫明。
- [ ] **AC6** 敏感度證明:一個常駐 `test_sensitivity_proof_*` mutant(例:把 `speaker` 合法值判斷寫反),一次獨立執行看它變紅、留原始輸出。交付前掃殘留注入標記。
- [ ] **AC7** 交付前全套必須走 `GODOT_BIN=<路徑> bash tools/build/run_tests_with_import.sh`(**改了 `strings.csv`,不得用裸 runner** —— 2026-10-15 假綠燈事故),回報貼 `ENGINE EXIT` 與 `Overall Summary` 原始三行。若 `locale_data_integrity_test.gd` 因列數變紅,**只改列數常數**。

## 文字內容(🔴 以草稿為準,全部標「待定」)

草稿 `design/narrative/opening-ending-draft-2026-12-04.md` 的畫面編號對應字串鍵:O-01~O-13 → `story.opening.p01`~`p13`;E-01~E-10 → `story.ending.p01`~`p10`。正文**逐字照抄草稿**,不改字。草稿中「〔畫面指示,非文字〕醫院定格」**不建字串**(無文字;美術不在本單)。

角色對白頁(O-04、O-06、O-07)的角色名照草稿**寫在正文裡**,`speaker` 欄留空。只有人偶頁用 `speaker = doll`。

| 頁 | 草稿現況 | 狀態 |
|---|---|---|
| O-10(`story.opening.p10`) | 草稿為人偶台詞「別怕,受傷了我會幫忙。這裡很安靜,你們會聽見很多平常聽不見的聲音。」 | 🔴 **待決:該句由誰說、放哪一頁。** 裁決 55 =「全作只留結尾一句,開場改旁白」;裁決 56 =「保留『受傷了我會幫忙』,將來加人偶幫忙的機制」。**兩者如何同時落實尚未向管理者確認。** 本單先照草稿填(`speaker = doll`),**實作者不得自行改寫或改說話者**。定案後只改 `story_pages.txt` 的 `speaker` 欄與 `strings.csv` 該列,不動程式碼。 |
| ✅ 2026-12-04 已決(`rulings-2026-12-03.md` 第 57 列) | **O-10 仍由人偶在開場說「別怕,受傷了我會幫忙。…」(人偶全作共兩句:開場 O-10 + 結尾 E-05)**;將來加人偶幫忙機制(第 56 列)。 |
| E-05(`story.ending.p05`) | 草稿為人偶「到這裡就好。給你們留一樣東西,別嫌吵。」 | 🔴 **待定**:裁決 54 =「照定稿:殘留,不帶意圖」,而「給你們留一樣東西」是帶意圖的寫法,**這句要改,但改成哪一句尚未定稿**(草稿第三節提過一個例句,未經確認)。先照草稿填。 |
| E-06 第二行 | 草稿標〔可刪〕 | 待定:先**照填**,刪不刪是文字定稿的事。 |
| E-10 | 原文有「」引號 | 待定:草稿預設上屏**不顯示**引號,未確認。先照草稿不加引號。 |
| 其餘各頁 | 草稿 Provisional | 待定:整份草稿尚待管理者與 `narrative-director` 覆核。 |

📌 **設計意圖**:所有待定項都只是 `story_pages.txt` / `strings.csv` 的資料改動。本單的程式碼必須讓「改說話者、增刪一頁」**不需要改任何 `.gd`** —— AC3 的測試就是這件事的保護。

## 不在範圍

畫面(S-2,story-012)、接線(S-3/S-4)、醫院定格畫面的美術、角色名改由 `character.name.N` 查表(目前照草稿寫在正文內 —— 這等於名字有兩個文字來源,**登記為已知、不在本單處理**)、逐字顯示、配樂。

## Affected Files

- 新檔:`src/gameplay/narrative/story_pages_script.gd`、`assets/data/narrative/story_pages.txt`、`tests/unit/gameplay/narrative/story_pages_script_test.gd`
- 既有檔(本單明文範圍內):`assets/data/locales/strings.csv`(只**新增** `story.*` 列)、`tests/unit/core/i18n/locale_data_integrity_test.gd`(**只**在變紅時改列數常數)

超出此清單先問。

## 測試證據

`tests/unit/gameplay/narrative/story_pages_script_test.gd`(Logic,BLOCKING)

## 依賴

無。可立即開工。後續:story-012(S-2)依賴本單。
