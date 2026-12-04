# coding-standards.md 瘦身對照表(2026-12-04)

位元組(`wc -c`):**原檔 66570 → 瘦身版 26740**(約 -60%);封存檔 63564(含各被搬節的**逐字原文**,故兩者相加大於原檔:
規則在瘦身版是縮寫版,封存檔保留完整原文供查閱)。原檔 871 行 → 瘦身版 296 行。
「§N」= 封存檔 `coding-standards-history.md` 的節號。

## 逐節對照

| # | 原檔節/條 | 處置 |
|---|---|---|
| 1 | `# Coding Standards` 開頭 3 條(doc comments、ADR 只為跨系統契約、data-driven) | 保留(原文);ADR 條的「Changed 2026-09-01」引言框 → 搬 §1,原處留一行 why |
| 2 | `.csv` 副檔名禁令(`assets/` 用 `.txt`) | 保留(縮寫,規則+唯一例外 `strings.csv`);實測敘述 → §2 |
| 3 | unit-testable / commit 引用 / Conventional Commits / Verification-driven | 保留(原文) |
| 4 | `assert()` 不得守衛 enum 回傳函式 | 保留(規則+重現探針+預期輸出);S-008 發現經過 → §3 |
| 5 | release 匯出剝除 `assert()` | 保留(規則+證據路徑);story-038 套用、重跑指引 → §4 |
| 6 | 註解內驗證指令會命中自己 | 保留(規則+三種免疫寫法);兩次修復經過、20/37 → §5 |
| 7 | `# Design Document Standards`(含 8 必要節) | 保留(原文) |
| 8 | `## Test Evidence by Story Type` 表 | 保留(原文) |
| 9 | `## Screenshot Evidence Rules` 緣起(boot splash、493 vs 247 表) | 保留原則+一行數字;表與經過 → §6 |
| 10 | `### Screenshot classification` 敘述(U-007/U-011 表、「臨場發明的指標」段) | 保留「無判斷力逃生口」結論;全文 → §7 |
| 11 | `#### Classification test` 三步 | 保留(原文,縮去括注);規則本體 |
| 12 | Category A checks 1~5 | 保留(縮寫);原文含舊 crop 法示範數字與三條 📌 交叉指標 → §8 |
| 13 | Category B checks 1~5 + Why | 保留(縮寫);原文 → §8 |
| 14 | Category C checks 1~5 + Why | 保留(縮寫);原文 → §8 |
| 15 | `### 已知陷阱(Check 4,A/B/C 三類共通)…(2026-09-22)` | **保留同標題**,內容縮成兩條陷阱規則;原文程式碼片段與 log → §9 |
| 16 | `### Check 4「僅量世界層」豁免的前提查證(2026-09-23)` | 搬 §10;瘦身版新增同名標題的**結論摘要**節(便於既有指向 grep 到) |
| 17 | `### …前提查證(續,2026-09-23)` | 搬 §11;結論併入上條摘要 |
| 18 | `### Check 4 世界層量法變更(2026-09-23 管理者裁決,…)` + 新判準一/二 + 三約束 + 無自動檢查 | **保留同標題**,規則全保留(縮寫);背景/意見書指向 → §12 |
| 19 | `### Why Check 5 is not replaced…` | 保留一段縮寫;原文 → §13 |
| 20 | `### Rules for capture tooling` 4 條 | 保留(幾乎原文) |
| 21 | `## Automated Test Rules` 的 Naming/Determinism/Isolation/No hardcoded/Independence | 保留(原文,小幅縮括注) |
| 22 | Independence 下的 2026-09-17 管理者裁決引言框 | 搬 §14,原處留一行 |
| 23 | `### 🔴 兩個會讓測試【靜默測錯東西】的陷阱` 一(`set_script()`)二(空字串) | 保留規則+正確順序+鑑別法(縮寫,省去程式碼區塊與逐字輸出);全文 → §15 |
| 24 | `## What NOT to Automate` 4 條 | 保留;`mouse_mode` 條縮寫,原文 → §16 |
| 25 | `## CI/CD Rules` 前三條 | 保留(原文) |
| 26 | CI:本機單一入口 `run_tests_with_import.sh` + 為什麼/被跳過選項/代價/已驗證三件事 | 保留指令+一行 why+驗證結論;敘述 → §17 |
| 27 | CI:逾時變數與 2026-11-19 三個坑 | 保留(縮寫,三個坑的對策全留) |
| 28 | CI:Godot(CI) 指令、runner 包裝、假綠燈(`GdUnitCmdTool.gd` token) | 保留;補回 "A test line that cannot fail…" 句(`test-setup` skill 有引用) |
| 29 | CI:`godot` 不在 PATH(靜默)+ 本機引擎路徑 | 保留(含路徑,標明機器專屬) |
| 30 | CI:失敗測試中止同 suite 其餘 + 敏感度證明上限 | 保留(縮寫) |
| 31 | CI:`-a file:test` 非法語法 exit 0 | 保留(縮寫) |
| 32 | CI:直接呼叫指令、`-a tests/unit` 不夠、`FORCED_ARGS`、`tests/perf/` 例外、`--ignoreHeadlessMode`/exit 103 | 保留(指令原文);Story 009 經過一行帶過 |
| 33 | CI:`failures` 計斷言非測試 | 保留(縮寫) |
| 34 | CI:exit 101 | 保留(縮寫) |
| 35 | CI:exit 105(兩個 grep 皆空)+ 可執行結論 | 保留規則與 log 尾巴關鍵字;逐字經過、與 execution-phase 錯誤之比較 → §17 |
| 36 | CI:`History, because "never executed"…` | 搬 §17,原處一行指向 |
| 37 | CI:fresh checkout 須 `--import` 一次 + 首個綠燈追查 | 保留規則+紅 CI 教訓一行;追查經過 → §17 |
| 38 | CI:Unity / Unreal 兩行 | 保留(原文) |

## 規則條數
規則類條目(含各子規則/陷阱,逐「必須/不得/never/must」計):瘦身版保留 **約 60 條**,與原檔對應,**無刪除**;
只有「敘述性」文字被移走。逐條可由上表第 2~6、11~15、18、20~21、23~24、26~35、37 列對回原檔。

## 瘦身後會失效或變弱的指向(**未去改那些檔**)

| 引用處 | 引用內容 | 影響 |
|---|---|---|
| `.claude/docs/technical-preferences.md`(「同一失效模式已第三次發作」段) | 「已知陷阱(Check 4,A/B/C 三類共通)…(2026-09-22)」節 | ✅ **標題保留同名,指向仍有效**;但該節的程式碼片段與 log 已搬 §9,讀者要看逐字 log 需去封存檔。建議 technical-preferences 瘦身時順手補一句「全文見 coding-standards-history §9」 |
| `.claude/rules/test-standards.md` 第 60~61 行 | `coding-standards.md:142`、`:140` 行號 | ⚠️ 行號**原本就已漂移**(2026-09-17 改寫後),瘦身後更不對;且其所述「兩行矛盾」已由 2026-09-17 裁決解除、原文搬 §14。需該檔擁有者決定是否改寫 |
| `.claude/rules/test-standards.md` 第 105 行「仍未處理:coding-standards 兩行自我矛盾」 | 同上 | 已解除的矛盾,該段可能已過時(非本檔範圍,僅提示) |
| `production/epics/card-play-interface/story-u017-…md` | 「第 140/142 行那處自我矛盾」 | 行號失效(原已漂移) |
| `docs/reviews/cursor-surface-register-guard-contract-2026-10-15.md` 第 225 行 | 引「Check 4 世界層量法變更」的**新判準二逐字** | 標題保留;但瘦身版新判準二是**縮寫**,非逐字;逐字在 §12 |
| `docs/reviews/check4-*-2026-09-23.md`(3 份) | 「兩個『前提查證』小節」「已知陷阱」章節 | 前者搬 §10/§11(瘦身版有同名**摘要**標題,內容非逐字);後者保留同名標題 |
| `docs/reviews/autoload-stale-claims-proposal-2026-10-27.md` | 引 coding-standards 的「478 目前無人能解釋成因」、「WORKFLOW-GUIDE 的 minimum 3 ADR 仍未調和」、「CI 目前不用 filter」 | 「478…」瘦身版摘要節仍有此句;**後兩句已搬走**(§1、§17),按原文 grep 會零命中 |
| `docs/reviews/*`、`production/epics/*` 引用「截圖規則第 4 點/第 5 點」「the automated suite has never caught one」 | Category A 的 Check 4/5 | ✅ 仍在(`grep -n "the automated suite has never caught one"` 命中 1 處);編號不變 |
| `.claude/skills/test-setup/SKILL.md` | 引 "A test line that cannot fail…" | ✅ 已補回 |
| 其餘 ~140 處僅以檔名引用(`coding-standards.md` 的證據表、Independence、Determinism、What NOT to Automate、Test Evidence by Story Type 等) | | ✅ 節標題均保留 |
| `production/session-state/archive/*`、`production/session-logs/*` 內的舊行號/引文 | | 歷史快照,不處理 |

> 範圍說明:`grep` 只掃 `*.md`(依派工單指令),排除 worktrees;`.claude/`、`tools/`、`tests/`、`src/` 底下的非 md 檔
> 是否引用本檔**本次未能完整掃完**(掃描逾時被截斷),不得當作「無引用」。

## 待管理者決定(發現但未自行處理)

1. **`technical-preferences.md` 的 `GUT` vs `GdUnit4` 說明、`coding-standards` 的 CI 節** 已一致(GdUnit4),無矛盾;但 `CCGS Skill Testing Framework/agents/operations/devops-engineer.md` 寫的指令是 `godot --headless --script tests/gdunit4_runner.gd`,與本檔 CI 節現行 `-s tests/gdunit4_runner.gd` **形式不同**(`--script` 是原檔「History」段記載、早已不能用的舊寫法)。屬可能過時的測試框架描述。
2. **「CI 目前不用 filter」「`tests.yml` 的 `paths:` 同列兩者」** 等**狀態類宣稱**(原檔在 `-a <file>:<test_name>` 與 `tests/integration` 兩條裡)可能已過時 —— `autoload-stale-claims-proposal-2026-10-27.md` 已登記為待查證。本次瘦身**保留了「CI 不使用 filtering」之外的規則**,該狀態句已不在瘦身版(僅在 §17),不影響規則。
3. **`docs/WORKFLOW-GUIDE.md` 的「minimum 3 Foundation ADRs」仍未調和**(原檔 ADR 引言框的尾巴,已搬 §1):是否仍成立未查證,請決定是否仍保留該待辦。
4. **瘦身比率**:60% 偏保守。若要再壓,下一個可動的是「Category A/B/C 縮寫版」與「CI exit 105 / `-a tests/unit`」兩段 —— 它們仍是本檔最長的條目,但每一句都是會讓人做錯事的規則。要不要壓、壓多少,請裁示。
5. **封存檔含完整原文,與瘦身版內容重疊**(約 60 KB):這是刻意的(逐字可驗、可 diff),但若管理者要「封存檔只含被刪的部分」,需改為去重版 —— 請裁示。
6. 本檔發現的**內部小瑕疵**(未處理):原檔 CI 節引言說「`godot --headless --path . -s tests/gdunit4_runner.gd`」為 CI 指令,而 `technical-preferences.md` 另有指向「CI 指令列(含 exit code 101 的完整說明)」—— 瘦身版 exit 101 說明仍在,指向有效。
