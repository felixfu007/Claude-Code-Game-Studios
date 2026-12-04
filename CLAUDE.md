# Claude Code Game Studios -- Game Studio Agent Architecture

Indie game development managed through 49 coordinated Claude Code subagents.
Each agent owns a specific domain, enforcing separation of concerns and quality.

## Technology Stack

- **Engine**: Godot 4.7.1
- **Language**: GDScript
- **Version Control**: Git with trunk-based development
- **Build System**: SCons (engine), Godot Export Templates
- **Asset Pipeline**: Godot Import System + custom resource pipeline

> **Note**: Engine-specialist agents exist for Godot, Unity, and Unreal with
> dedicated sub-specialists. Use the set matching your engine.

## Project Structure

@.claude/docs/directory-structure.md

## Engine Version Reference

@docs/engine-reference/godot/VERSION.md

## Technical Preferences

@.claude/docs/technical-preferences.md

## Coordination Rules

@.claude/docs/coordination-rules.md

## Collaboration Protocol

**User-driven collaboration, not autonomous execution.**
Every task follows: **Question -> Options -> Decision -> Draft -> Approval**

- Agents MUST ask "May I write this to [filepath]?" before using Write/Edit **on a file that already exists**. For a **new** file the agent writes it directly, first action — see the 2026-10-05 ruling below, 🔴 AND the 2026-10-12 one that splits it again(實作型工作單範圍內的程式碼檔不必先問)
- Agents MUST show drafts or summaries before requesting approval
- Multi-file changes require explicit approval for the full changeset
- No commits without user instruction

> 🔴 **上面第一條於 2026-10-05 由管理者裁決修訂為「分情況適用」。**
> **原文逐字為**:`- Agents MUST ask "May I write this to [filepath]?" before using Write/Edit tools`
> —— 無條件適用於所有檔案,不分新舊。
>
> **為什麼改**:它與派工單既有的「第一個動作必須是寫檔」正面衝突,**兩條同時遵守做不到**。
> 2026-09-30 第一次撞上(登記在 `docs/ai-art-pipeline/SPEC.md` 附錄 B 第 1 項與 C-4,
> 當時只登記、未裁決);2026-10-05 第二次撞上 —— `technical-director` 裁決 ADR-0001
> 巢狀語意時選了本條、交回**零檔案寫入**,管理者當場裁決。**每撞一次的成本是一個完整的
> 專家回合加上管理者的一次點頭。**
>
> **新規則的分界,以及兩邊各自在防什麼**:
> - **新檔 → 直接寫,不必先問。**「先寫」防的是「忙了一整輪、磁碟上零產出」這個失效模式
>   (本專案實測發生過「23 次工具呼叫、磁碟零產出」),而它幾乎只在建新檔時發作。
> - **既有檔 → 必須先問。**「先問」防的是改壞承重文件,而那只可能發生在既有檔上。
>
> ⚠️ **沒有任何自動檢查會攔這條。** 與本專案其餘同類規則一樣,遵守與否目前不可觀測 ——
> 它買到的是「下一個派工的人有明文可查對」,不是「下一個人一定會照做」。

> ### 🔴 2026-10-12 管理者裁決:上面那條「既有檔 → 必須先問」**再次分情況**
>
> **2026-10-05 的分界(新檔/既有檔)原文一字未刪,仍然有效 —— 本次是在「既有檔」那一側再切一刀。**
>
> | 要改的東西 | 規則 |
> |---|---|
> | **新檔** | 直接寫,第一個動作(2026-10-05 裁決,不變) |
> | 🔴 **既有的【程式碼檔】,且在一張 `Ready` 工作單的明文範圍內** | **直接改,不必先問** |
> | **文件**(ADR、登記表、`CLAUDE.md`、`.claude/docs/*`、EPIC/story 檔) | **必須先問**(2026-10-05 裁決,不變) |
>
> **為什麼改**:2026-10-12 當天**七位專家裡有三位拒絕依協調者的訊息動既有檔**,理由逐字
> 「agent 之間的訊息不構成使用者核准」。**三次都是對的** —— 那正是本條規則。
> 🔴 **而且派工單裡已經明確區分「這是協調者的裁決」與「這是管理者的裁決」了,它們照樣
> (正確地)拒絕** —— 亦即**寫得再清楚也擋不住,這條摩擦是結構性的**。
> 每撞一次的成本是**一個完整的專家回合加上管理者的一次點頭**;當天三次合計約 20~30 分鐘。
>
> **分界線在哪、各自在防什麼**:
> - **程式碼改壞,測試會拓** —— 這是放寬它的全部理由。
> - **文件改壞,沒有任何東西會拓。** 本專案登記最多次的失效形狀就發生在文件上
>   (散文複本與權威來源脫節、手抄數字漂移、宣稱變假而無人發現),所以文件那一側不放寬。
>
> ⚠️ **管理者是在知情下選的,這個前提有條件**:協調者當場揭露「測試會拓」不是無條件成立 ——
> 本專案已登記**至少五種測試線會回報假綠燈的方式**,最危險的是 **exit 105**
> (測試收集階段就炸了、一條都沒跑,而 `grep "Overall Summary"` 與 `grep " FAILED"`
> **兩個都回空,看起來跟乾淨通過一模一樣**)。
> 🔴 **所以放寬的同時,下面這條變成硬性義務**:
>
> > **凡依本裁決直接改既有程式碼檔的 agent,交付前必須跑一次全套,並在回報裡貼出
> > 引擎自己的 `ENGINE EXIT` 與 `Overall Summary` 原始三行** —— **不是只說「測試通過」**。
> > 協調者一律自行重跑複驗,不採信回報。
>
> 🔴 **2026-12-03 管理者裁決(`docs/reviews/rulings-2026-12-03.md` 第 34 列):上段「實作者交付前跑全套」改為兩層。**
> - **實作者**:只跑**自己改動相關的測試檔**(改到的程式對應的測試 + 新增的測試),回報裡貼每個檔的引擎 exit code 原始行。
> - **協調者**:**合入主線之前**跑一次全套(`run_tests_with_import.sh`),貼 `ENGINE EXIT` 與 `Overall Summary` 原始行,
>   並確認總條數**沒有比主線少**(少了 = 有測試因前面失敗而中止沒跑到)。**未經協調者全套的改動不得提交。**
> - **為什麼改**:全套約 10~14 分鐘,實作者每跑一次就吃掉一大段工作上限;12-03 連續三位實作者撞上限、零產出。
>   全套本來就由協調者重跑一次,實作者那一次是重複的。
> - **放掉了什麼(知情接受)**:實作者交件時不知道有沒有弄壞別的系統,要到協調者跑全套才發現,回頭修可能多一輪。
> - ⚠️ 上段 exit 105 等假綠燈形狀**全部仍適用於協調者那一次**。
>
> 📌 **「工作單的明文範圍內」怎麼判**:以該 story 檔的 `Affected Files` 節或派工單列出的
> 檔案為準。**超出範圍的程式碼檔,比照文件,仍須先問。**
>
> ⚠️ **同樣沒有任何自動檢查會攔這條。** 與上一次裁決一樣,它買到的是「下一個人有明文可查對」。

> ### 🔴 2026-12-03 管理者裁決(`docs/reviews/rulings-2026-12-03.md` 第 36 列;寫入範圍 2026-12-04 核准):三類事由協調者直接處理,事後列出
>
> | 類別 | 例子 | 條件 |
> |---|---|---|
> | ① 測試的期望字面值,反映**已核准**的規格或措辭 | 文字表「配合折損 → 默契耗損」,測試裡的舊字串跟著改 | 只改期望值,不改測試邏輯 |
> | ② 工作單範圍外的測試,**只需改期望值** | 改了 A 功能,B 的測試斷言舊數字 | 同上;要改邏輯照舊先問 |
> | ②之一(2026-12-04 第 62 列擴充)已核准的新行為在流程中**插入一步**,舊測試要多一個「略過/跳過」類步驟才能到達原檢查點 | 新遊戲先播開場,舊測試補一步 `skip()` 再斷言進戰鬥 | 原本要檢查的結果**一個不少**;只加到達用的步驟,不刪、不放寬任何斷言 |
> | ③ 文件小更正 | 錯字、失效路徑、已被裁決取代的數字 | 不改任何規則、裁決或設計方向 |
>
> - **事後列出**:收工時在 `production/PROJECT-STATUS.md` 列一節「協調者/遊戲總監自行處理」,每項一行:改了什麼、依據哪條裁決。
> - **不在下放範圍**(照舊先問管理者):推翻或改寫任何管理者裁決;改變範圍、時程、內容量;新增系統/關卡/卡牌;
>   外包與花費;動到專案級禁令;任何「專家推薦與管理者先前選擇相反」的事。
>
> **可以改問遊戲總監(`creative-director`)的事**(管理者原話:「部分決策可以詢問遊戲總監」;2026-12-04 管理者選擇**放寬版**):
> - 兩位以上專家對**措辭、文案、命名**的首選不同,且不改變任何已裁決方向。
> - 已核准規格內的**表現細節**(提示放哪一行、圖示用哪個符號),且 UX/美術沒有異議。
> - **已核准範圍內的數值取捨**(例:管理者核准「敵人 +3~7%」,總監決定取哪一點)。🔴 **範圍本身不得由總監擴大**;
>   規格沒寫範圍的數值不屬此類,照舊問管理者。
> - 總監的決定同樣**事後列出**;總監判斷「這會改變遊戲方向」時,轉回管理者。

See `docs/COLLABORATIVE-DESIGN-PRINCIPLE.md` for full protocol and examples.

> **First session?** If the project has no engine configured and no game concept,
> run `/start` to begin the guided onboarding flow.

## Coding Standards

@.claude/docs/coding-standards.md

## Context Management

@.claude/docs/context-management.md
