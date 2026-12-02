# 營火文案配對鍵名核對(2026-12-02)

狀態:**完成**(只讀程式與資料,未改任何既有檔)

目的:核對 `docs/reviews/campfire-text-draft-2026-11-23.md` 第 40 行的配對鍵名(`jia_yi` 等)與程式實況。

## 一、確定(有證據)

### 1. 角色識別:整數 id,甲乙丙丁戊是 code_name,草稿對照正確
- 名冊欄位 `id,code_name,faction,...`;`assets/data/units/vs01_roster.txt`(vs02~vs05 相同)原始行:
  `1,甲,PLAYER,...` `2,乙,...` `3,丙,...` `4,丁,...` `5,戊,PLAYER,30,16,8,6,1,1,0,5,1`。**單位 id 是整數 1~5,code_name 是中文甲乙丙丁戊,程式裡沒有 `jia`/`yi` 字串型識別。**
- 姓名在 `assets/data/locales/strings.csv`:`character.name.1,藍亭萱` / `.2,徐培恩` / `.3,董振豪` / `.4,秦亦柔` / `.5,麥子健`。
- 拼音代號只出現在美術:`src/ui/battle/board_view.gd` 的 `FINAL_PIECE_CODES: Array[String] = ["jia", "yi", "bing", "ding", "wu"]`,註解寫「same index semantics as ALLY_SPRITE_PATHS」;檔案 `assets/art/characters/pieces/char_{jia,yi,bing,ding,wu}_piece_idle_01.png` 存在。
- 好感度檔旁證 `assets/data/affinity/vs01_affinity_links.txt` 註解:「戊(麥子健)沒有任何配對」,甲=1…戊=5 與姓名表一致。
- 結論:草稿的 甲=藍亭萱、乙=徐培恩、丙=董振豪、丁=秦亦柔、戊=麥子健,**與 id 1~5 順序一致,正確**。
  ⚠️ 姓名↔甲乙丙丁戊這一環是靠「id 順序相同」串起來的(name.N 與 roster id N),沒有任何一個檔案把「藍亭萱」直接寫成「甲」;此為對照一致,非明文宣告。
- 另一個容易踩的坑:`AffinityTypes.Character` 列舉是 **0 起算**(CHARACTER_1 = 0),roster id 是 **1 起算**;換算常數 `AffinityPoolWritePort.ROSTER_ID_TO_CHARACTER_ORDINAL_OFFSET: int = 1`(`src/gameplay/cards/affinity_pool_write_port.gd`)。

### 2. 營火程式的「一組配對」表示
- `src/gameplay/affinity_pool/affinity_types.gd`:`enum Pair { C1_C2, C1_C3, C1_C4, C1_C5, C2_C3, C2_C4, C2_C5, C3_C4, C3_C5, C4_C5 }`(10 組,低編號在前);`pair_of(a, b)` **與順序無關**(`pair_of(a,b)` == `pair_of(b,a)`);`members_of(pair)` 回傳 `[較小, 較大]`(依 `_PAIR_MEMBERS` 定義順序)。
- `CampfireWritePort.confirm(a, b, action)` 取兩個 `Character`,內部 `pair_of` 正規化,**程式不記「誰先誰後」**;「本輪已選」以 `Pair` 為鍵(`_chosen_pairs[pair]`)。
- 但 `CampfireCardGenerator.generate(card_id, first, second, action, pool)` 的 `first`/`second` 是**付款人/夥伴順序**(註解「順序即付款人/夥伴順序」),卡上存 `payer_unit_id = int(first)+off`、`partner_unit_id = int(second)+off`。**所以「玩家先點誰」在卡片層有意義,在配對層沒有。**
- 對得上嗎:草稿 `jia_yi` 的「前者=甲」正好等於 `members_of(C1_C2)[0]`,草稿 10 組鍵(`jia_yi/jia_bing/jia_ding/jia_wu`…)全是「低編號在前」,**與 `Pair` 列舉的成員順序一致**。草稿 n=1 = 前者說、n=2 = 後者說,等於 `members_of()[0]`、`[1]` 說話。
- 對不上的地方:程式裡沒有「jia/yi」字串。要從 `Pair` 得到 `jia_yi`,007 必須另寫一張 `Pair → "jia_yi"`(或 `Character → "jia"`)對照表;而 `FINAL_PIECE_CODES` 在 `board_view.gd`(UI 私有常數),不該被營火畫面拿來當鍵名來源。

### 3. 卡名鍵 `campfire.card.coop.name` / `rival.name`(含 `{a}` `{b}`)接不上現況
- `Card`(`src/gameplay/cards/card.gd`)只有 `var id: String`,**沒有名稱欄位**;`new_camp_pair_card(p_id, delta_atk, delta_def, duration, payer_id, partner_id, cost_amount, target_range, effect_value)` **沒有名字參數**;`CampfireCardGenerator.generate` 只收一個 `card_id` 字串。**目前營火卡根本沒有名字**,名字要由顯示端(story-007/008/009)自行組。
- 佔位符格式不一致:`strings.csv` 全檔 `grep -c "{[a-z]*}"` = **0**;既有帶參數字串一律用 printf 風格(`battle.card_hand.pair_names_format,%s×%s`、`battle.hud.status_format,第 %d 回合．%s`),呼叫端 `Loc.localize(...) % [...]`。草稿的 `{a}` `{b}` 在現行本地化機制下**不會被代入**。
- 另外:卡片上是否帶得出「合作 vs 競爭」(即該用 coop 還是 rival 鍵)——`new_camp_pair_card` 沒有存 action,只有 `delta_atk/delta_def`/`effect_value`。(見推論 A)

### 4. strings.csv 命名慣例
抽樣原始行:`battle.hud.faction_player,我方行動`、`battle.card_confirm.delta_atk_format,ΔATK：%s`、`battle.hud.hint.confirm.keyboard,確認 Enter`、`shell.campfire_wip.title,營火（製作中）`、`character.name.1,藍亭萱`、`support.sc01.line06,"不會。妳往前,我就有地方可以補。"`、`support.sc02.line01,...`。
- 慣例:全小寫、點分層級、**序號用阿拉伯數字**(`character.name.1`、`line01`)、參數字串以 `_format` 結尾並用 `%s/%d`。
- 草稿鍵 `campfire.line.jia_yi.care.1`、`campfire.hint.*`、`campfire.warn.*` 的層級與小寫點分風格一致;**不一致的是**:①`{a}{b}`(見上)、②用拼音代號 `jia_yi`(現有鍵沒有拼音、角色一律用數字 id)、③卡名鍵沒有 `_format` 結尾。
- 現有 csv 沒有任何 `campfire.` 開頭的鍵(`grep campfire` 只有 `shell.campfire_wip.*` 與 `battle.result.defeat_campfire*`),無撞名。

## 二、推論(未驗證)
- A. 007 若要知道卡是合作還是競爭,多半得靠 `card_id` 命名規則或另存資料;`Card` 目前沒存。**未讀 story-003/007 的明文要求,也沒跑任何程式驗證**,屬推論。
- B. `board_view.gd` 的 `FINAL_PIECE_CODES` 索引 = roster id − 1,依註解推得,未實際載入驗證。
- C. 建議使用 `c1_c2` 型鍵,因 `Pair` 列舉名 `C1_C2` 的小寫即得,理論上免對照表;**未實作也未跑測試驗證**,且 `Pair` 列舉名在 GDScript 以 `AffinityTypes.Pair.keys()` 取得是常見做法但本次未實測。
- D. 草稿 n=2「後者對前者」的語氣(例如 `jia_yi.care.2` 是徐培恩對藍亭萱說話)只要說話者永遠是 `members_of()[1]`,就與玩家點選順序無關;這是**好事**,但 narrative-director 是否同意改鍵名未確認。

## 三、給 story-010 實作者的鍵名規則
1. 配對鍵不用 `jia_yi`,改用 **`c1_c2` 形式**:`c{低編號}_c{高編號}`,編號 = roster id(1~5),低在前;等於 `AffinityTypes.Pair` 列舉名小寫(`C1_C2`→`c1_c2`)。這樣 007 組鍵時只需 `members_of(pair)` 取兩個 id,不必另寫對照表。例:`campfire.line.c1_c2.care.1`。
2. 動作段維持 `care` / `question`(對應 `CampfireWritePort.Action`),句序 n=1 由 `members_of()[0]` 說、n=2 由 `members_of()[1]` 說,與玩家點選順序無關。
3. 草稿的 10 組對照:jia_yi→c1_c2、jia_bing→c1_c3、jia_ding→c1_c4、jia_wu→c1_c5,其餘同理(請 narrative-director 確認並照改鍵名,內容不動)。
4. 帶參數字串一律 `%s`,鍵以 `_format` 結尾:卡名用 `campfire.card.coop.name_format` / `campfire.card.rival.name_format`(內容 `%s與%s・默契` / `%s與%s・較勁`),人名用 `character.name.N` 查。**不要用 `{a}{b}`**。
5. `Card` 沒有名稱欄位:卡名由顯示端用 `payer_unit_id` / `partner_unit_id`(roster id)組字串,不要把名字寫進 `card_id`。
