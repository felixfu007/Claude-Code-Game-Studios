# 營火騎牆判斷重複實作審查(2026-12-02)

狀態:完成(只讀程式,未改任何既有檔;未跑引擎或測試)

## 1. 兩份實作逐條比對

| 項目 | 戰鬥側 `AffinityPhiProvider.straddle_valid`(`src/gameplay/affinity/affinity_phi_provider.gd`) | 營火側 `CampfireScreen._straddle_valid`(`src/ui/campfire/campfire_screen.gd`) |
|---|---|---|
| 輸入 | `unit_id`;池與 k 來自自己持有的 `_pool`、`_state` | `pool: AffinityDataPool`;k 來自欄位 `_k` |
| 誰是騎牆者 | 任何能對映成角色的 `unit_id`(呼叫端決定) | 寫死 `_MAI = CHARACTER_5` |
| 比對對象 | `_state.units_of(PLAYER)` 中【還活著】的其餘我方 | `AffinityTypes.Character.values()` 全部,扣掉麥子 |
| 單組判定 | `AffinityRelation.state_of(_pool, pair, k) != NONE` 即無效 | 同一個 `state_of`,同一個 `!= NONE` |
| 結論 | 全 NONE 才有效 | 全 NONE 才有效 |
| 門檻 k | `_state.affinity_tuning.neutral_band()`(`BattleState` 組裝時 `from_text` 解析,失敗退回 `AffinityTuning.defaults()`,見 `battle_state.gd` 259~261 行) | `_load_data()` 自己 `AffinityTuning.from_text(讀 TUNING_PATH).neutral_band()`,失敗則整個畫面停用 |
| 非我方 id | 無法對映回 `true`(且對映函式會 `push_error`) | 不適用 |

結論:**單組判定與聚合條件在邏輯上等價,現在沒有發現會答案不同的情況。** 但有三處「今天碰巧一致」的差異:

1. **存活過濾**:戰鬥側排除死亡單位,營火側不排除。營火在戰鬥之間,沒有死亡概念,所以今天一致;但這是情境差異不是同一規則。
2. **k 的來源是兩條獨立路徑**:兩者都讀同一個資料檔、同一個 `AffinityTuning`,今天值相同。失敗行為不同(戰鬥退回預設值,營火停用)。
3. **騎牆者身分**:營火寫死第 5 人,戰鬥側由呼叫端傳入。若日後第二位角色也能騎牆,只有一邊會改。(未驗證:戰鬥側是否真有只限麥子的守門;`battle_state.gd` 818、845 行呼叫 `straddle_is_valid`,上游守門未讀。)

也未驗證:戰鬥側的 `_pool` 是否與營火的 `CampaignAffinityPoolRebuilder.rebuild(ledger)` 產出同一份結構(只讀了營火側)。

## 2. 最小重構方案

在 `src/gameplay/affinity/affinity_relation.gd`(已是 `state_of` 的唯一出處)新增一個純靜態函式,例如:

`static func straddle_valid_for(pool, own: Character, others: Array[Character], neutral_band: float) -> bool`

規則本體(逐組 `state_of`、任一非 NONE 即 false)只寫在這裡。兩邊各自負責「誰是其餘人」:

- 戰鬥側:`straddle_valid` 改為先對映 `own`、蒐集存活我方的角色,再呼叫新函式(保留簽章,`BattleState.attach_straddle_provider(Callable(p, "straddle_valid"))` 不用動)。
- 營火側:`_straddle_valid(pool)` 改為呼叫新函式,傳 `_MAI` 與其餘四人。

要動的檔:
- `src/gameplay/affinity/affinity_relation.gd`(+約 15 行)
- `src/gameplay/affinity/affinity_phi_provider.gd`(約 -8 +6 行)
- `src/ui/campfire/campfire_screen.gd`(約 -7 +4 行,另改檔頭第 16~18 行的「第二份實作」揭露)
- 新增純函式單元測試(約 40~60 行,例如 `tests/unit/affinity/`,位置未確認)

總計:正式碼淨增約 +5~10 行,測試 +40~60 行。

既有測試影響:
- 保護舊入口的測試:`tests/integration/gameplay/combat/lone_guard_relation_state_test.gd`(含兩個 mutant 子類別覆寫 `straddle_valid`,簽章不變則不受影響)、`tests/integration/ui/battle/relation_state_display_test.gd`(216、220 行呼叫 `_phi.straddle_valid(5)`)、`tests/integration/gameplay/campfire/campfire_write_next_battle_test.gd`(58 行)。
- 營火側:`tests/integration/ui/campfire/campfire_screen_test.gd` 的 168~181 行警告顯示測試與 469 行的 inverted-straddle mutant 走 `_straddle_will_lose`,保留該函式即可不動。
- 風險點:lone_guard 的「三取三」mutant 是在測存活迴圈範圍,重構後迴圈仍留在戰鬥側,它仍有效。但「只看 4 組中的 3 組」類 mutant 對營火側目前沒有對應測試(未驗證,只 grep 了 `straddle`)。

登記表:不改簽章,不動 `docs/registry/architecture.yaml` 的 `affinity_relation_state_single_judgment`(第 884 行起)。該契約的 `consumers` 已列 `campfire-system`。新增函式是同檔的聚合輔助,技術上可只加程式碼。**建議**在 `notes` 補一句「騎牆聚合也在此,不得另寫」,這是改既有文件,需先獲核准。若採納,屬登記表小修,不需 ADR(契約註明 `adr: none`)。

## 3. 營火 `_used_pairs` 與 `CampfireWritePort`

事實(`src/gameplay/campfire/campfire_write_port.gd`):
- port 內部有 `_chosen_pairs`,`confirm()` 成功才寫入,`begin_round()` 清空,重複組回 `PAIR_ALREADY_CHOSEN`。
- 畫面 `_used_pairs` 只在 `_on_confirm_pressed` 成功後寫入(543 行),從不清空;畫面只呼叫過一次 `begin_round()`(134 行,`_load_data`)。
- 所以兩者目前生命週期相同、內容相同。真正的拒絕權威仍是 port,畫面的只用於灰掉按鈕與顯示文字。

風險:若日後加「多輪營火」並在畫面內再呼叫 `begin_round()`,port 清了、`_used_pairs` 不會清,按鈕會永久灰掉。今天不會發生。

建議:port 加一個唯讀 `pair_chosen(a, b) -> bool`(約 5 行),畫面改問它並刪 `_used_pairs`(約 -3 行),測試 +10~15 行。代價很小,且範圍窄(一個檔加一個函式)。屬「建議做但不急」。

## 4. 結論與建議

**騎牆重複:建議現在修。** 理由:
- 本專案已登記這種失效模式,且登記表契約明文把「第二套門檻」列為禁止形狀。
- 今天兩邊一致只是巧合(上方三項差異),黑箱測試分不出來,而改動小(正式碼淨增不到 10 行)。
- 營火畫面尚未提交,現在改不用動已提交的行為,成本最低。

**`_used_pairs`:之後修即可**,與騎牆一起做也行(同一批、改動極小),但沒有現行風險。

### 若需要管理者裁決

- **A. 現在一起修(推薦)**:把「騎牆是否有效」的規則放進一個共用函式,戰鬥與營火都用它,順手把「本輪選過哪組」改問系統。優點:日後改規則只改一處,不會出現營火預告與實戰不一致。缺點:多一輪改動與驗收(約半個工作日,未驗證)。
- **B. 只修騎牆**:`_used_pairs` 先留著。優點:範圍更小。缺點:兩個小洞留一個。
- **C. 不修,只保留現有的揭露註解**:優點:零成本。缺點:將來有人改騎牆規則(例如第二位角色也能騎牆),營火預告會悄悄與戰鬥結果不同,而且沒有測試會發現;正是本專案已登記過的失效形狀。

## 未驗證項目
- 戰鬥側 `_pool` 與營火重建池是否同結構。
- 戰鬥側呼叫 `straddle_is_valid` 的上游是否只限麥子。
- 營火測試是否有「三取三」類 mutant。
- 工時估計為經驗推估,非量測。
