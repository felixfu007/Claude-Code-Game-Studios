# 開場/結尾畫面技術查核(2026-12-04)

> 只查不改程式。所有「已查」項附原始行或檔案符號;「推測」集中列在第 7 節。
> 擁有者:`lead-programmer`(查核)。實作交 `ui-programmer`/`gameplay-programmer`,不在本檔範圍。

## 結論先講

**不建議沿用 `SupportConversationScreen`。建議新做一個最小的 `StoryPagesScreen`(黑底、白字、點下去翻頁、一個略過鍵),
資料用「頁面清單 + 說話者標籤」的新純解析器,文字進 `strings.csv`。**
理由四條(第 1 節逐條附證據):說話者只能是名冊 1~5、台詞表必須先在 `support_conversations.txt`
登記成「配對 + 好感度價性」的支援對話、畫面有三件開場結尾不需要的東西(回看、跳過確認面板、對話寫入訊號)、
565 行檔案牽動 7 支以上既有整合測試。

插入點只有 **3 處改動**:標題「開始」、標題「略過教學」(是否播,待裁決)、戰役完成分支。
**重打不會重播**,因為插入點刻意放在標題的新遊戲路徑,不放在 `enter_battle()`(第 2 節)。

---

## 1. SupportConversationScreen 能否沿用

### 1.1 逐項對照

| 需要 | 現有畫面 | 判定 |
|---|---|---|
| 資料格式 | `conversation_id,seq,speaker_roster_id,text_key`,且 `conversation_id` 必須存在於 `support_conversations.txt` | 不合,見 1.2 |
| 說話者標示 | `Loc.character_name_key(int(roster_id))` -> `character.name.N`;解析器只收 1~5 | **不合**:「人偶」不在名冊 |
| 翻頁 | 確認鍵推進;逐字顯示(30 字/秒);點文字面板左鍵也推進 | 合(但「逐字」開場結尾要不要,待裁決) |
| 結束後去哪 | 發 `all_conversations_finished`;去向由 `SceneRouter` 接線決定 | 合(接線可自訂) |
| 黑底 | `_backdrop = ColorRect, Color.BLACK` | 合 |
| 多餘的東西 | 回看鈕、跳過整段 + 確認面板、`conversation_completed`(給好感度寫入用)、游標表面註冊 `DIALOGUE_CHOICE` | 開場結尾用不到,且都要測 |

### 1.2 最硬的三個不合,附原始行

說話者範圍(`src/gameplay/narrative/support_conversation_script.gd`):
```
const SPEAKER_MIN: int = 1
const SPEAKER_MAX: int = 5
```
```
if speaker < SPEAKER_MIN or speaker > SPEAKER_MAX:
    return _reject("speaker_roster_id %d outside %d..%d" ...
```
-> 「人偶」說的話(以及無說話者的旁白頁)**無法表達**;放寬這個範圍要動承重解析器與它的單元測試。

登記表耦合(同檔):
```
if not known_conversation_ids.has(conversation_id):
    return _reject("unknown conversation_id '%s'" % conversation_id, line_number, line)
```
-> 要塞進去就得先在 `support_conversations.txt` 登記(欄位 `conversation_id,trigger_after_mission,pair_a,pair_b,valence`)。
開場結尾不是任何「配對」的對話,硬填 `pair_a/pair_b/valence` 是造假資料;
**更糟(推測,未驗證)**:`BattleScreen._trigger_support_conversations_for_finished_mission()` 依 `trigger_after_mission`
撈對話,假記錄可能被它撈到而在營火後被播出來。第 7 節 U-2。

訊號語意:`conversation_completed(conversation_id)` 的用途是「播完才寫好感度」(campfire story-013)。
開場結尾沿用等於把一條寫入路徑接到不該有的地方;不沿用就得在畫面裡留一組永遠沒人聽的訊號。

### 1.3 最小新畫面長什麼樣

**`src/ui/shell/StoryPagesScreen.tscn` + `story_pages_screen.gd`**(新檔,節點結構比照 `SupportConversationScreen.tscn`:根為 `Control`,
**不可**用 `Node2D`/裸 Control 當容器父節點的坑與本畫面無關,因為不含 `SubViewportContainer`)

- 注入:`page_sequence_key: String`(或直接 `pages: Array`),另留 `pages_path_override`,比照既有 override 慣例(`instantiate()` 後、`add_child()` 前設定)。
- 節點:黑底 `ColorRect`、一個置中的 `Label`(白字,自動換行)、可選的說話者 `Label`、右下提示「繼續」、右上「略過」按鈕。
- 訊號:`story_finished`(正常翻完與略過走同一條,只發一次)。
- 純解析器 `StoryPagesScript : RefCounted`(放 `src/gameplay/narrative/`,比照 `SupportConversationScript` 的「解析與讀檔分離」):
  回傳 `Array[{speaker: StringName, text_key: String}]`,`speaker` 為空字串 = 旁白,`&"doll"` = 人偶。
- 字型:沿用 `dialogue_font_size()` 與 `LXGWWenKaiTC-Regular.ttf`(已存在、已有暫行規則)。**直接呼叫既有靜態函式,不複製算式**
  (複製會長出第二份公式,與技術偏好文件的既有警告同形)。
- 不含:回看、確認面板、逐字顯示(預設不做,見 4)、立繪。

---

## 2. 插入點

### 2.1 現況流程(已讀 `title_screen.gd`、`scene_router.gd`、`battle_screen.gd`)

```
標題「開始/新遊戲」 new_game() -> _request_restart(_start_fresh_campaign)
   -> _start_fresh_campaign(): CampaignProgress.reset_campaign(); start_tutorial()
   -> start_tutorial(): TutorialProgress.begin(); SceneRouter.enter_tutorial_battle()
教學 4 場 ... 第 4 場勝利 -> _tutorial_next = CAMPAIGN -> SceneRouter.enter_battle()  (戰役第 1 場)
標題「略過教學」 skip_tutorial() -> _start_fresh_campaign_skipping_tutorial() -> start_battle() -> enter_battle()
標題「繼續」 continue_game() -> enter_battle()
戰役戰敗 -> _retry_same_mission = true -> _on_result_display_finished() -> SceneRouter.enter_battle()
戰役勝利、非最後一場 -> 營火 -> (對話) -> 牌組編輯 -> enter_battle()
戰役勝利、最後一場 -> advance_on_victory == CAMPAIGN_COMPLETE
   -> _result_label.text = 「戰役完成」; CampaignProgress.reset_campaign()   (battle_screen.gd 約 6179~6181)
   -> 計時器 3 秒 -> _on_result_display_finished() -> _proceed_to_next_mission == false -> return_to_title_screen()
```

### 2.2 要改的地方(3 處,全是「新遊戲/戰役完成」這兩個一次性事件)

1. **開場**:`title_screen.gd` 的 `start_tutorial()`(「開始」路徑)改成先 `SceneRouter.go_to_story_pages(opening_key, then_tutorial)`,
   播畢再 `TutorialProgress.begin()` + `enter_tutorial_battle()`。**`TutorialProgress.begin()` 要不要提前不影響**,但建議維持在
   「播畢之後」,避免略過/中途關閉遊戲留下「教學已開始」的假狀態(推測,第 7 節 U-5)。
2. **開場(略過教學路徑)**:`_start_fresh_campaign_skipping_tutorial()` -> `start_battle()`。**需要裁決**:
   玩家選「略過教學」是否還要看開場?建議**要播**(開場是世界觀,不是教學),但這是設計決定,不是我能定的。
3. **結尾**:`battle_screen.gd` 的 `_on_result_display_finished()` 在 `if not _proceed_to_next_mission:` 之前,
   加一個「剛打完最後一場」旗標分支(新旗標,比照既有 `_retry_same_mission` 與 `_proceed_to_next_mission` 並列、互斥,
   **不得併入 `_proceed_to_next_mission`**,該檔註解已明文說它語意是「勝利且非最後一場」)。
   分支內:`SceneRouter.go_to_story_pages(ending_key, then_title)`。
   旗標在 `advance_result == CAMPAIGN_COMPLETE` 的同一個 `if` 內設(約 6179 行)。

   **注意 `reset_campaign()` 已在結果顯示時執行**(6181 行),所以結尾畫面播放時戰役進度已歸零。
   好處:中途關遊戲不會卡在「第五場剛打完」;壞處:結尾若被略過/關掉,玩家下次看到的是新戰役,結尾不會補播。可接受(推測),第 7 節 U-6。

**`SceneRouter` 要新增**:`STORY_PAGES_SCENE_PATH` 常數、`go_to_story_pages(tree, sequence_key, next: Callable)`
(比照 `go_to_support_conversation` 的 `configure` + `connect`),以及 `go_to_story_pages` 的 `story_finished` 接線用 static 函式。
**`MusicTrackTable.scene_key_for_path()`** 目前對未知路徑回傳空 `StringName`(= 沒有曲目,已查檔頭註解)。
新畫面要不要有曲:是設計題;不處理則進入新畫面時的行為是 `MusicPlayerHost.enter_scene(&"")`,**該函式對空 key 的行為本次未讀完**(第 7 節 U-4)。
`tests/unit/core/audio/music_policy_test.gd:201` 只釘 `SUPPORT_CONVERSATION_SCENE_PATH -> "dialogue"`,不會因新增路徑而紅。

### 2.3 重打失敗那場會不會重播開場:**不會**

戰役戰敗路徑是 `_retry_same_mission = true` -> `SceneRouter.enter_battle()`;`enter_battle()` 本身不碰開場。
**只要開場掛在標題的「開始 / 略過教學」兩個新遊戲入口,而不掛在 `enter_battle()` / `enter_tutorial_battle()`,結構上重打、
「繼續」、營火後下一場、教學戰敗重打都不會經過它。**
這是設計約束:實作者**不得**為了圖方便把開場放進 `enter_battle()` 的 `FIRST_MISSION_INDEX` 分支
(該分支已有一個 `CampfireHintState.reset()` 的先例,很容易照抄,但第 1 場重打也會走到它 -> 重播)。

---

## 3. 文字放哪裡

**`assets/data/locales/strings.csv`**(唯一允許的 `.csv`;已查 `.claude/docs/coding-standards.md`:`assets/` 其他資料檔一律 `.txt`)。
頁面順序表另放 **`assets/data/narrative/story_pages.txt`**(`.txt`,與 `support_conversation_lines.txt` 同目錄同風格)。

建議鍵名(比照既有 `support.sc01.line01`、`support.ui.*`、`character.name.N`):

```
story.opening.p01 ... story.opening.pNN      頁面正文
story.ending.p01  ... story.ending.pNN
story.speaker.doll                          說話者「人偶」(顯示用名稱)
story.ui.next / story.ui.skip               繼續 / 略過 按鈕文字
```

順序表格式(新、純文字,逗號分隔,**文字本身不進這張表**,只放鍵):

```
# sequence_id,seq,speaker,text_key       speaker: 空 = 旁白;doll = 人偶
opening,1,,story.opening.p01
opening,5,doll,story.opening.p05
ending,1,,story.ending.p01
```

**不要**把正文直接寫進 `.txt`:`tests/unit/core/i18n/i18n_source_discipline_test.gd` 守的是 `src/**/*.gd` 裸中文常數,
資料檔不受它管,但本專案在地化的單一出處是 `strings.csv`,放別處等於開第二個文字來源。

⚠️ **strings.csv 改動要重新匯入才生效**(`coding-standards.md` 的 2026-10-15 假綠燈)。
提交前必須走 `tools/build/run_tests_with_import.sh`,不得用裸 `godot ... gdunit4_runner.gd`。

⚠️ **列數測試**:git log 顯示 `d55e447` 已改為「列數測試不鎖總數」,故新增列理論上不會紅;
但 `i18n_migrated_strings_test.gd` 檔頭仍寫「目前全部 45 筆 key」,**本次沒有逐條確認它是否鎖總數**(第 7 節 U-7)。

---

## 4. 輸入

**現有畫面已有的對應(已讀 `support_conversation_screen.gd` 與 `project.godot`)**:

| 動作 | 鍵盤 | 手把 | 滑鼠 |
|---|---|---|---|
| 推進(`battle_confirm`) | Enter(4194309)、Keypad Enter(4194310)、Space(32) | 按鈕 0(A) | 無對應,**靠單獨判斷**左鍵點在文字面板內 |
| 略過整段(`battle_menu`) | M(77) | 按鈕 6(Back/Select) | 靠畫面上的「跳過整段」按鈕 |

**新畫面的建議**:
- **推進**:沿用 `battle_confirm`。滑鼠:**整個畫面任一處左鍵**皆推進(黑底全版,不要像現有畫面限制在文字面板內;
  開場結尾沒有選項要避開)。**不得**只有 hover 可觸發。
- **略過**:**要有**,理由:玩家二周目、重新開始時不該被迫逐頁點。沿用 `battle_menu` 當略過鍵,**並**畫一個可點按鈕(滑鼠與手把游標導覽都要到得了)。
  **略過是否要確認面板**:建議**不要**(開場結尾可重看性低、頁數少、確認面板是現有畫面最重的一塊),
  但這是 UX 決定,改成要確認就等於回頭複製一份面板 -> 這是不沿用的取捨成本之一。
- **echo 過濾**:ADR-0005 義務,`event is InputEventKey and echo` 必須自行過濾(現有畫面 `_is_echo` 即是;**複用思路,不複製行為差異**)。
  長按 Enter 否則會連翻整段。
- **游標表面**:現有畫面註冊 `CursorTypes.SurfaceType.DIALOGUE_CHOICE`、並有 `cursor_navigate()` 手把焦點移動,是手把能點到按鈕的基礎。
  新畫面若有「略過」按鈕,**同樣必須註冊游標表面**,否則手把玩家到不了它(推測此為必要,未實測 `CursorStateHost` 對沒註冊畫面的行為,第 7 節 U-3)。
  最省的作法:**只有一個可聚焦目標**(略過),推進由全域確認鍵處理,游標導覽就只有一個點。

---

## 5. 會受影響、可能斷言流程的既有測試

(grep 原始行;`tests/integration/ui/shell/` 為主)

直接斷言「第 N 場勝利後的去向」或「標題 -> 教學/戰役」的:

```
tests/integration/ui/shell/campaign_complete_test.gd:105:	var expected: String = Loc.localize(&"battle.hud.result_campaign_complete")
tests/integration/ui/shell/campaign_complete_test.gd:96:	var battle: BattleScreen = await _enter_battle_via_router()
tests/integration/ui/shell/title_screen_continue_new_game_test.gd:20:	func _start_fresh_campaign() -> void:
tests/integration/ui/shell/title_screen_continue_new_game_test.gd:22:		start_tutorial()
tests/integration/ui/shell/title_screen_continue_new_game_test.gd:227:	var battle: Node = SceneRouter.enter_tutorial_battle(get_tree())
tests/integration/ui/shell/tutorial_sequence_test.gd:76:	battle._on_result_display_finished()
tests/integration/ui/shell/tutorial_sequence_test.gd:204:			assert_str(result_text).is_not_equal(Loc.localize(BattleScreen.TEXT_RESULT_CAMPAIGN_COMPLETE))
tests/integration/ui/shell/title_screen_scene_switch_test.gd:94:func test_return_to_title_screen_switches_current_scene_to_title_screen() -> void:
tests/integration/ui/shell/title_screen_scene_switch_test.gd:112:		"AC5: return_to_title_screen() 之後 current_scene 應為 TitleScreen ..."
tests/integration/ui/shell/battle_abandon_rollback_test.gd:134:	battle.return_to_title_screen()
```

- **最可能紅(推測)**:`title_screen_continue_new_game_test.gd`——它在 20~22 行用 mutant 子類別覆寫 `_start_fresh_campaign()` 並直接呼叫
  `start_tutorial()`;**若開場改掛在 `start_tutorial()`,這支測試的「新遊戲後進入教學場」類斷言會改進入 StoryPagesScreen**。
  建議掛在 `_start_fresh_campaign()` / 新增的 `_begin_with_opening()`,**不要改 `start_tutorial()` 的行為**,可把紅燈範圍縮到 0~1 支(推測,待實跑)。
- **結尾分支**:`campaign_complete_test.gd` 只斷言**結果文字與歸零**(`_on_battle_ended` 之後),不呼叫 `_on_result_display_finished()`,
  故理論上**不受影響**;但**沒有任何現有測試覆蓋「戰役完成 -> 3 秒後 -> 回標題」**,這條路徑目前是**無測試保護**,
  新增分支必須自帶測試(第 6 節 S-3)。
- 其他 `_on_result_display_finished()` 呼叫者(`campfire_in_campaign_flow_test`、`support_conversation_transition_flow_test`、
  `support_conversation_write_after_playback_test`、`campaign_defeat_retry_same_mission_test`、`campaign_support_conversation_carryover_test`)
  都走「非最後一場」或戰敗,**只要新分支不影響 `_proceed_to_next_mission` 與 `_retry_same_mission` 的既有判斷,不會變動**。

**驗收義務**(`CLAUDE.md` 2026-10-12 裁決):任何直接改既有程式碼檔的工單交付前必須跑全套,貼 `ENGINE EXIT` 與 `Overall Summary` 原始三行,
並走 `run_tests_with_import.sh`(含 strings.csv 改動)。

---

## 6. 工作量與工單切法

粗估:**約 4 張工單、總計 1.5~2.5 個工作日**(含測試與全套驗收;不含文字撰寫與美術)。每張都可單獨編譯、單獨測試。

| # | 工單 | 範圍 | 估 | 獨立可測 |
|---|---|---|---|---|
| S-1 | **頁面順序表解析器 + 資料檔** | 新 `StoryPagesScript`(純 RefCounted)、`assets/data/narrative/story_pages.txt`、`strings.csv` 加 `story.*` 鍵(佔位文字亦可);單元測試:格式錯誤、seq 跳號、speaker 非法、text_key 空、鍵必須在 strings.csv 存在 | 0.5 天 | 是(純邏輯) |
| S-2 | **StoryPagesScreen 畫面** | 新 `.tscn` + `.gd`:黑底白字、推進(確認鍵/左鍵任意處)、略過鈕、echo 過濾、游標表面註冊、`story_finished` 只發一次;整合測試:翻完、略過、長按 echo 不連翻、手把 A 推進 | 0.5~1 天 | 是(直接 instantiate,不需路由) |
| S-3 | **SceneRouter + 結尾接線** | `go_to_story_pages()`;`battle_screen.gd` 加「戰役完成」旗標分支;**補上目前無測試的「戰役完成 -> 結尾 -> 回標題」測試**;敏感度:拿掉旗標分支測試要紅 | 0.5 天 | 是(沿用 `campaign_complete_test` 夾具) |
| S-4 | **開場接線** | `title_screen.gd`:`_start_fresh_campaign()` 與略過教學路徑接開場(依裁決);測試:新遊戲 -> 開場 -> 教學場;**重打/繼續不經過開場**(負向測試,對應第 2.3 節) | 0.5 天 | 是 |

依賴:S-1 -> S-2 -> S-3、S-4(S-3 與 S-4 彼此獨立,可平行)。

**S-3、S-4 修改既有程式碼檔**(`battle_screen.gd` 約 6400+ 行的巨檔、`title_screen.gd`),屬「既有檔 + 工單明文範圍」,
工單須列 `Affected Files`。`battle_screen.gd` 是全專案最大的檔案,**改動應限定為「一個旗標 + 一個分支」**,不順手整理。

「零改動也合格」:S-1~S-2 純新增檔,可在不碰任何既有檔的情況下完成並全綠;可先交付這兩張再決定接線。

---

## 7. 推測 / 未查證(逐條)

| 編號 | 內容 | 狀態 |
|---|---|---|
| U-1 | 5 場戰役總場數;結尾是「第五場」依管理者原話。`campaign_total_missions()` 讀序列表檔,**本次沒讀該檔確認是 5** | 未查 |
| U-2 | `support_conversations.txt` 若塞入假記錄會被 `_trigger_support_conversations_for_finished_mission()` 撈到(及是否會被其他測試計數) | 推測,未讀該函式內容 |
| U-3 | `CursorStateHost` 對「沒註冊游標表面的畫面」手把導覽的行為;`MusicPlayerHost.enter_scene(&"")` 對空曲目 key 的行為 | 推測,未實測 |
| U-4 | 新場景路徑會走 `MusicTrackTable.scene_key_for_path()` 的 fallthrough 回 `&""`;該值被 `enter_scene` 如何處理未讀完(只確認函式存在於 `src/ui/audio/music_player_host.gd:89`) | 部分已查 |
| U-5 | `TutorialProgress.begin()` 晚於開場播畢的建議理由(避免中途關閉留假狀態)屬推論;靜態狀態不跨啟動持久化,這點已由 `campaign_progress.gd` 檔頭確認適用 `CampaignProgress`,**`TutorialProgress` 同樣不持久化是類推,未讀** | 推測 |
| U-6 | 「結尾若被略過玩家不會被補播」判斷為可接受 | 設計判斷,非技術事實 |
| U-7 | `i18n_migrated_strings_test.gd` 是否鎖 strings.csv 總列數:檔頭字面「45 筆」是舊文字,`d55e447` 提交訊息稱「列數測試不鎖總數」,**兩者我都沒逐行對應** | 未查 |
| U-8 | 黑底白字:現有畫面 `_backdrop` 為 `Color.BLACK` 已查;**Label 預設字色在專案 theme 下是否為白**未查(很可能是預設 theme 淺色字,但專案可能有自訂 theme) | 未查 |
| U-9 | 「全套會因 S-3/S-4 變紅的測試數」為估計,未實跑 | 推測 |
| U-10 | `dialogue_font_size()` 目前是「暫行規則,管理者尚未核准,待目視」(該函式 doc 逐字),新畫面沿用等於繼承該狀態 | 已查,屬風險非疑點 |
| U-11 | 開場/結尾文字草稿 `design/narrative/opening-ending-draft-2026-12-04.md` 目前只有骨架(已讀),頁數與「人偶」句數未知,工單 S-1 的鍵數量以此為準 | 已查 |
| U-12 | 逐字顯示(typewriter)是否要:本檔預設**不做**以縮小範圍;若要,須複用現有 `CHARS_PER_SECOND` 的邏輯思路,`advance_typewriter()` 另有「暫停條件」的測試負擔 | 設計題 |

## 需要管理者先裁決的兩個問題(不影響 S-1、S-2 開工)

1. 玩家按「略過教學」進戰役時,**還要不要看開場?**(建議要)
2. 略過鍵**要不要確認面板?**(建議不要,理由見第 4 節)
