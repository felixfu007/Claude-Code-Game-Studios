# story-032 逐張暗化:技術主管意見(2026-12-03,只查不改)

結論先講:三件事都能用既有入口做,不需要新 ADR、不需要碰 `modulate.a`。

## 1. `modulate.a` 單一寫入者治理 —— 推薦「繪製時乘色」

- 治理測試 `tests/unit/cursor/cursor_modulate_alpha_single_writer_test.gd:75` 的正規式 `modulate\.a\s*[+\-*/]?=(?!=)` 掃 `res://src/**/*.gd`,只准 `self_drawn_reclaim_cursor.gd` 一處(同檔 :70)。
- `hand_bar.gd:167-182` 已有現成做法:`LOCKED_DIM_FACTOR = 0.4` 乘在各部件自己的顏色 alpha 上,明文不碰 `modulate/self_modulate`(首版曾寫 `modulate.a` 被此測試擋下,2026-09-17)。
- 推薦:沿用這條路。`_current_dim_factor()`(:1260)目前是整條共用;改為「整條係數 × 該張卡係數」,在 `_rebuild_slots()`(:1181)畫圖示時算進 `icon_mark.color` 的 alpha(:1203 附近)。圖示透明度 0.55 做成 `hand_bar.gd` 常數(比照 `LOCKED_DIM_FACTOR`,仍屬資料常數,不寫死在邏輯裡)。
- 為什麼不用 `self_modulate`:同屬 CanvasItem 調變,雖然正規式抓不到 `modulate = Color(...)` 整體賦值(測試檔頭 :44-46 自陳的盲區),但那是繞過、不是合規;`HandBar` 檔頭已把「不用 modulate」寫成紀律。自繪 alpha 與乘色是同一件事,選乘色即可。
- 注意:Godot `StyleBoxFlat` 沒有虛線邊框。虛線框 2N/2N 需要自繪(仿 `HandKindIcon` 的 `_draw` 子控制項),這是本工單最大的新程式碼。卡框實線與數字維持現有 `FILLED_SLOT_BORDER_ALPHA`,不乘係數。
- 「整條鎖住時不疊加但保留虛框」:`_availability == LOCKED` 時逐張係數取 1.0(不再乘),虛框照畫 —— 在同一個乘色函式裡一行分支即可。

## 2. 「這張卡現在打不打得出去」—— 重用既有入口,不重算

- 唯一來源:`CardPlaySession.card_unplayable_reason(card)`(`src/gameplay/cards/card_play_session.gd:314`);`is_card_playable()`(:304)是它的 `== Reason.NONE` 包裝,註解明寫「UI 可用來把卡畫成不可用」。
- 畫面側現有轉接:`BattleScreen.card_unplayable_reason_text(card)`(`battle_screen.gd:6910`),已在 `_refresh_view()` 組 `card_faces` 時逐張呼叫(:5567),結果塞進 `"unplayable_reason"`(HandBar 讀取點 `hand_bar.gd:1019`)。
- 缺口:`NO_LEGAL_TARGET` 在 `unplayable_reason_key()`(:6885-6905)回 `&""`(無文案),所以 `unplayable_reason` 字串為空 ≠ 可打。裁決 19(沒有目標與付不起外觀相同)要求它也暗化 —— **不得用「文字非空」判斷**。做法:在 `card_faces` 另加布林欄位(例 `"playable": session.is_card_playable(card)`),HandBar 只讀這個欄位。HandBar 本身不算任何規則。
- 更新時機:不必新增。`_refresh_view()` 在 `_confirm_selected_card` 等 39 處呼叫(`grep -c "_refresh_view()"` = 39),選中角色改變、移動後、出牌後都會重走 :5567。
- 會不會因選中角色不同而閃動:`card_unplayable_reason` 的判斷只看牌、場上單位位置/血量與出牌流程狀態;`card_play_session.gd` 內查無 `selected_unit` 引用(grep 零命中)。所以**選中角色切換本身不會讓暗化改變**,只有移動/受傷/出牌這類真的改變答案的事才會變。未查證:`_card_play_session` 內部是否透過 BattleController 間接讀選中單位(只確認了該檔無直接引用)。
- 風險:`_refresh_view()` 每次對每張卡呼叫引擎判斷(含 `_legal_targets_for_stat_card`),頻率已存在(020b 起就是如此),本工單不新增成本;未量測。

## 3. 「不行」回饋

- 現況:暗化卡按確認 → `_confirm_selected_card()`(`battle_screen.gd:4264`)呼叫 `_controller.select_card(card)`;引擎回 `false` 時整段 `if` 不進,**什麼都不發生**(靜默、無音效、無動態)。
- 音效:`assets/data/audio/sfx_cues.txt` 有 `cancel` cue(`sfx_battle_cancel_01.ogg`,80ms 節流,SFX bus,素材檔存在)。`SfxPlayerHost.request_cue(SfxCueTable.CUE_CANCEL)`(`sfx_player_host.gd:94`)已用在 `open_rejected`(:190)—— 語意同為「被拒絕」。**可重用 `cancel`,不必新增素材**;若美術/音效要獨立的「不行」聲才需新 cue(查表加一列即可,素材缺席時安靜略過)。
- 觸發路徑:`SfxPlayerHost` 目前靠 BattleController/BattleMenu 訊號驅動(`bind_battle`,:80)。`select_card` 回 false 目前不發訊號。最小做法二選一:(a) BattleScreen 在 false 分支直接呼叫 sfx_host 的 `request_cue`(需 `get_first_node_in_group(SfxPlayerHost.GROUP_NAME)`,:2499 已有此取法);(b) 新增一個「card_select_rejected」訊號讓 SfxPlayerHost 訂閱,較合 `ui-code.md`「UI 音效走音訊事件系統」。**推薦 (b)**,但要注意 `select_card` 會因 phase 非 PLAYER_INPUT 也回 false —— 只有「卡不可打」才該響,需在畫面側用第 2 點的 `is_card_playable` 區分,不要把所有 false 都當拒絕。
- 動態:專案內只找到 HandBar 展開/收合的 `create_tween`(`hand_bar.gd:460`)。**沒有現成的晃動做法**;`rg reduce_motion|reduced_motion` 在 `src` 零命中,即**沒有「減少動態」設定可查**,而 `ui-code.md` 要求動畫可略過。最小可行:只做音效 + 該張卡虛框短暫閃一下(0.15 秒 tween,或乾脆不做),不做位移晃動;晃動需先決定如何尊重動態偏好(新決策,未做)。
- 不得破壞既有測試:靜默的 false 路徑可能已有測試鎖定(未查證),改動前先跑 `tests/unit/ui/battle_screen_hand_bar_wiring_test.gd`。

## 4. 影響檔案與工作量(粗估,未實測)

| 檔案 | 改什麼 |
|---|---|
| `src/ui/battle/hand_bar.gd` | 逐張係數、虛框自繪、`card_faces["playable"]`、診斷 getter |
| `src/ui/battle/battle_screen.gd` | `card_faces` 加 `playable`;`_confirm_selected_card` 的拒絕分支 |
| `src/ui/audio/sfx_player_host.gd`(選 b 時)+ 控制器/畫面訊號 | 拒絕音效 |
| `assets/data/audio/sfx_cues.txt` | 僅在要獨立 cue 時加一列(.txt 不是 .csv) |
| `tests/unit/ui/hand_bar_test.gd` 與 wiring 測試 | 新測試 |

粗估:約 1~1.5 個工作日(虛框自繪 + 測試占大宗);音效單獨 0.25 日;晃動動態若要做,加 0.5 日並需先有動態偏好決策。

## 5. AC 分類

可自動測試(headless 可行,走診斷 getter,勿用 `modulate`):
- 不可打的卡 `diagnostic_*` 回報係數 0.55、可打為 1.0;整條 LOCKED 時為 1.0 但虛框旗標仍為真。
- `card_faces["playable"]` 與 `CardPlaySession.is_card_playable` 一致(含 `NO_LEGAL_TARGET`、`unplayable_reason == ""` 的情況)。
- 選中角色切換、不改變局面時,各卡 playable 不變;移動/出牌後正確重算。
- 暗化卡按確認:`select_card` 回 false、狀態不變、拒絕 cue 被請求(`diagnostic_play_requests`)。
- `modulate.a` 單一寫入者治理測試仍綠;敏感度證明用常駐 mutant 子類別(`set_script()` 須在設路徑屬性之前)。
- 全套須貼 `ENGINE EXIT` 與 `Overall Summary` 原始三行。

只能人眼(開窗、非上班時段;headless 取不到像素):
- 0.55 透明度視覺是否「看得出但仍可辨識」;卡框與數字不變暗;聚焦不提亮。
- 虛線框 2N/2N 在 1080p/2K/4K 的像素對齊(Category C 截圖,人須開檔確認)。
- 整條鎖住時虛框保留的觀感;「不行」音效與閃動的手感。
