# Coding Standards

> 📦 **本檔於 2026-12-04 瘦身(管理者裁決 2026-12-03 第 32、38 列)。** 事件經過、逐字 log、被推翻的舊推論、
> 「原文保留」的決策紀錄段已搬到 `docs/archive/coding-standards-history.md`(下稱「封存檔」)。
> **規則一條不少**;每條規則後的「歷史 §N」指向封存檔對應節(用節標題找,不用行號)。
> 🔴 本檔所有「無 lint / 無自動檢查」的告警仍然成立:**遵守與否目前不可觀測**,規則買到的是「下一個人有明文可查對」。

## 通用規則

- All game code must include doc comments on public APIs
- Write an architecture decision record in `docs/architecture/` **only for cross-system contracts**.
  A single system's internal technical detail belongs in that system's design document.
  Why: 2026-09-01 管理者裁決,舊句「每個系統都要 ADR」與流程劑量上限(`production/milestones/one-year-plan.md` §6②)互相矛盾,以新裁決為準。
  → 封存檔「§1 ADR 規則改動說明」
- Gameplay values must be data-driven (external config), never hardcoded
  - 🔴 **Data files under `assets/` must not use the `.csv` extension — use `.txt`.** Godot imports every `.csv` as a translation by default
    (bogus `.translation` files, **test suite stays green**; exported-build behaviour **not measured**). The only legitimate `.csv` is
    `assets/data/locales/strings.csv`. ⚠️ No lint checks this. → 封存檔「§2 `.csv` 實測」
- All public methods must be unit-testable (dependency injection over singletons)
- Commits must reference the relevant design document or task ID
- **Commit messages**: Use Conventional Commits format — `feat:`, `fix:`, `chore:`, `docs:`, `test:`, `refactor:`. Reference the story or task ID in the body (e.g., `Story: EPIC-001-S02`).
- **Verification-driven development**: Write tests first when adding gameplay systems.
  For UI changes, verify with screenshots. Compare expected output to actual output
  before marking work complete. Every implementation should have a way to prove it works.
- 🔴 **Never use `assert()` to guard an "unreachable" branch in a function that returns an enum.**
  A failed `assert()` aborts the function, which yields **ordinal 0 of the return type** — usually the success value
  (`enum R { NONE = 0, ... }`), so **a failed assertion silently returns "success"**. Use `push_error()` followed by an
  explicit `return` of a deliberately non-success value. Measured 2026-09-15 (Godot 4.7.1 headless). Reproduce:
  ```gdscript
  extends SceneTree
  enum R { NONE = 0, BAD_A = 1, BAD_B = 2 }
  func _fails_assert() -> R:
      assert(false, "deliberate probe failure")
      return R.BAD_B
  func _init() -> void:
      print("returned = ", _fails_assert(), "  is NONE? ", _fails_assert() == R.NONE)
      quit()
  ```
  `godot --headless --path . -s <that file>` → `returned = 0  is NONE? true`. Loud in a terminal, silent in a return value.
  → 封存檔「§3 enum 回傳函式裡的 assert」
- 🔴 **A release export strips `assert()` entirely — never use it to validate external input.** In a release export the
  `assert(...)` is removed whole (condition not even evaluated); integer division by zero ends the process silently (exit 127).
  **Rule: any check that validates external input (data files, save files, player input) must use `push_error()` followed by an
  explicit `return` of a deliberately non-success value; `assert()` is only for purely internal invariants.**
  Evidence: `prototypes/assert-release-probe-2026-11-11/README.md` (logs `run_release*.log` vs `run_debug*.log`).
  ⚠️ No lint checks this. → 封存檔「§4 release 匯出剝除 assert」
- 🔴 **A verification command written inside a comment counts itself as a match.** A comment claiming
  `grep -rn "X" src/` "has exactly one hit" is itself a hit (measured 2026-10-12; one sweep found 20 of 37 "matches" were comments).
  **Write it so it cannot structurally self-match**: scope the search path to exclude the file the comment lives in, anchor on
  `^func`/`^static func` so a `##` doc line can't match, or pipe through `| grep -v ":#"`. ⚠️ No lint checks this.
  → 封存檔「§5 註解內的驗證指令會命中自己」

# Design Document Standards

- All design docs use Markdown
- Each mechanic has a dedicated document in `design/gdd/`
- Documents must include these 8 required sections:
  1. **Overview** -- one-paragraph summary
  2. **Player Fantasy** -- intended feeling and experience
  3. **Detailed Rules** -- unambiguous mechanics
  4. **Formulas** -- all math defined with variables
  5. **Edge Cases** -- unusual situations handled
  6. **Dependencies** -- other systems listed
  7. **Tuning Knobs** -- configurable values identified
  8. **Acceptance Criteria** -- testable success conditions
- Balance values must link to their source formula or rationale

# Testing Standards

## Test Evidence by Story Type

All stories must have appropriate test evidence before they can be marked Done:

| Story Type | Required Evidence | Location | Gate Level |
|---|---|---|---|
| **Logic** (formulas, AI, state machines) | Automated unit test — must pass | `tests/unit/[system]/` | BLOCKING |
| **Integration** (multi-system) | Integration test OR documented playtest | `tests/integration/[system]/` | BLOCKING |
| **Visual/Feel** (animation, VFX, feel) | Screenshot + lead sign-off | `production/qa/evidence/` | ADVISORY |
| **UI** (menus, HUD, screens) | Manual walkthrough doc OR interaction test | `production/qa/evidence/` | ADVISORY |
| **Config/Data** (balance tuning) | Smoke check pass | `production/qa/smoke-[date].md` | ADVISORY |

## Screenshot Evidence Rules

A screenshot must prove it is **the thing it claims to be** — not merely that it is not blank.
Why: 2026-08-31 a Godot boot splash was written into `production/qa/evidence/` as evidence of the exported build.
🔴 **"Count the distinct colours to prove it is not blank" does not work**: the splash had **493** colours vs **247** for the
real gameplay frame — more colours reads as more real, which points the wrong way. It only rules out a uniformly blank frame.
→ 封存檔「§6 截圖證據規則緣起」

### Screenshot classification — decide the category before applying any check

**No category gets a "use your judgement" escape hatch.** Every screenshot is classified into exactly one of three categories
by an objective test, each with its own fixed checks. When a check does not fit the screen, **a replacement invented on the spot
is not automatically safer** — the whole-image colour count is explicitly banned (see Category C). Why: U-007 (modal scrim hit
Check 3 at 91.6%/92.7%) and U-011 (thin-line crop hit Check 2). → 封存檔「§7 截圖分類緣起(U-007 / U-011)」

#### Classification test (apply in this order — first match wins)

1. **Category C — cropped / partial capture.** Test: **the image's dimensions do not equal the full target window size** for the
   resolution under test. (Reuses Check 1's dimension measurement.)
2. **Category B — full-window overlay/mask screen.** Test: dimensions **do** match the full window, **and** the screen's own real
   layout function — the one production code actually calls (e.g. `panel_rect()`), not a re-derivation — reports a content rect
   whose area is **less than 50% of the full window's area** at that resolution, with the remaining area an intentional
   single-colour scrim/mask. (Changing the threshold is a fresh decision, not a silent adjustment.)
   🔴 **A claim of "this is a modal" with no named rect-function call behind it does not qualify.** It stays Category A.
3. **Category A — full gameplay/world frame.** Everything not caught by 1 or 2.

### Category A checks — full gameplay/world frame

1. **Dimensions** match the expected window size exactly.
2. **Multi-point sampling** — at least 12 spread coordinates; **≥ 3 distinct colours** among them.
3. **Dominant colour share ≤ 80%** of all pixels.
4. **Pixel-art integer-scale grid integrity** — each source pixel must map to a clean N×N block of identical colour (no resampling).
   Measure the **world layer only** (whole-image measurement is inverted: antialiased UI text produces more violations in a real frame
   than a splash logo). **How "world layer only" is measured: see "Check 4 世界層量法(2026-09-23 管理者裁決)" below** (read `SubViewport`
   native buffer, not a crop). If the screen has no world layer, say so explicitly; do not silently omit the check. Also read
   "Check 4「僅量世界層」豁免的前提查證" in the archive before relying on the carve-out. The old crop-based demo numbers (0 of 66300 / 2265)
   were measured with the OLD method — **do not cite as current evidence**.
5. 🔴 **A human opens the image and confirms it shows what it claims.** The checks above are a filter, not a substitute.
   Every visual defect found on this project was found by a person opening the file; the automated suite has never caught one.

(各檢查的原文與數字:封存檔「§8 Category A/B/C 各檢查原文」)

### Category B checks — full-window overlay/mask screens

Check 3 as written points backwards here (a modal's design intent is one translucent colour over most of the frame; U-007 measured 91.6%/92.7%).

1. **Dimensions** — unchanged, still required.
2. **Sampling** — run the original blind grid **and keep its result on the record even if only 1 distinct colour**. **Add** sample points
   derived from the screen's real content-rect function (same one used for classification); require **≥ 3 distinct colours across the
   combined blind + targeted set**.
3. **Dominant colour share ≤ 80% does not apply.** Replace with an **edge/corner mask coverage check**: sample the 4 corners and 4 edge
   midpoints of the full window and confirm every one matches the intended overlay colour, no gap.
4. **Integer-scale grid** — world layer only, same as A (method: see "Check 4 世界層量法" below). No world layer → say so explicitly.
5. 🔴 **Human review — mandatory, unchanged.**

### Category C checks — cropped / partial UI captures

Check 2 as written points backwards here (a thin-line crop honestly has little spread-out content; U-011 first attempt: 1 distinct colour among 12 points).

1. **Dimensions** — must equal the crop rect as computed by the real layout function used to produce it (name it, e.g. `slot_bar_rect()`), not the full window.
2. **Blind sampling is replaced by directional/oriented sampling.** Coordinates derived by calling the same real layout function that produced
   the crop — at "should have a drawn edge here" positions and at "known interior, no edge" positions; never random/evenly-spaced.
   🔴 **Explicitly banned substitute: whole-image distinct-colour count** (tried and withdrawn; see `production/qa/evidence/story-u011-hand-bar-evidence.md`
   「第二次嘗試(已捨棄)」). A check that fails on a real screen does not get replaced by a metric this document has already named unreliable.
3. **Dominant colour share ≤ 80% does not universally apply** (isolated-widget crop measured 99.6% and was correct). Use whichever fits:
   - **(a) Structural-difference check** when comparing two crops: per-pixel luminance difference, require the **standard deviation** to clear a threshold.
   - **(b) Positive-presence check** when no second crop: a named region measurably brighter/darker than a named reference background point.
4. **Integer-scale grid** — world layer only (method: see below). Most UI crops have no world-layer content; state that explicitly rather than silently skipping.
5. 🔴 **Human review — mandatory, and carries more weight here** (checks 2 and 3 are the most structurally weakened).

### Check 4「僅量世界層」豁免的前提查證(2026-09-23,含「續」;全文在封存檔「§10」「§11」)

結論摘要(兩則登記原文在封存檔,不在此複述推導):
- 「反鋸齒中文字只在介面層、世界層沒有」這個豁免前提**為假**(世界層 `BoardView` 內有吃預設字型的 `Label`)。
- 但**前提為假不影響 Check 4 對真世界層內容的判定**:nearest 放大結構上把每個來源像素複製成 N×N 同色方塊,直接讀 `WorldViewport` 原生緩衝區放大回去量得 `0 / 129600`。
- 先前量到的 1071 / 1109 違規**不是世界層內容**,是滿版容器矩形把疊在上面的介面層(HUD、手牌列)一起算進去。
- 「血量 Label 造成殘留違規」假說對**該幀**已被否證(`_cursor_active=false`,血量文字未畫出);游標啟用時的其他幀**未測**,不得外推。
- 排除 4 個已知真實矩形後仍剩 `478 / 108134`,**目前無人能解釋成因**(濾波猜測已被 `texture_filter = 1` 否定);兩支探針 baseline 差 38,成因同樣不明。**不得把因果當既定事實寫。**

### Check 4 世界層量法變更(2026-09-23 管理者裁決,取代上兩則登記各自的「不修改 Check 4 判準」結論)

(推導、背景與三份意見書指向:封存檔「§12」)

**新判準一:世界層 = 直接讀 `SubViewport` 內部原生緩衝區**(`WorldViewport.get_texture().get_image()`,UI `CanvasLayer` 疊上去之前的 480×270),
**不再裁切合成後畫面裡容器矩形的區域**。Why:`WorldViewportContainer` 多數解析度下滿版,裁容器矩形 = 裁整張合成畫面,介面層內容被算進違規
(排除已知 HUD 後仍剩無法歸因的 `478 / 108134`)。三項實作約束:

1. 🔴 **`_scale` 絕不可預設為 1,也不可直接取世界層容器倍率(常見 4/5/8)。** 要取的是**被測內容自己應有的整數倍率**。
   `_scale=1` 結構上永遠回報 0 違規 —— 那是重言式不是通過。
2. 🔴 **方塊格線是從影像原點 `(0,0)` 起算的絕對格線。** 量測世界層內任一元素前,必須先確認其位置對齊到所選倍率的倍數,
   否則分不清「量法沒對齊」與「內容真的縮放錯誤」。
3. **headless 拿不到像素**(`sub_tex.get_image()` is null)。像素量測只能開窗執行。
   (證據:`prototypes/godot-specialist-check4-subviewport-readback-2026-09-23/run_output_windowed.txt`、
   `prototypes/godot-specialist-scene-load-feasibility-2026-09-23/run_output_headless.txt`)

**新判準二:「沒有東西可測」不得寫成「通過」。** 執行 Check 4 前先確認被測範圍內是否存在任何被縮放/重新取樣過的內容。
若無,證據必須寫 **「沒有可測對象(N/A)」**,**不得**寫「0 個違規 / 通過」。2026-09-23 當時世界層 142 個節點中 `.scale != (1,1)` 者為 0,
故當時正確答案即是 N/A(現值要就當場量)。

### 已知陷阱(Check 4,A/B/C 三類共通):分析/證據腳本繞過真實渲染管線,以及重複計數的方向性偏誤(2026-09-22)

(原文與 log:封存檔「§9」。兩者事後已在同一支腳本內修正;記載是因為這類錯誤會重演。)
- 🔴 **證據腳本繞過真實渲染管線 → 假性失敗**。世界層真實走 `SubViewportContainer` + `SubViewport`(內部固定 480×270 再 nearest 放大);
  把 `BoardView` 直接掛在根 `Window` 下手動套 transform 曾報 194/229440,走真實管線複驗是 0。**必須走真實管線。**
- ⚠️ **重複計數寫法只會高估不會低估**:`break` 只跳出內層迴圈會重複計入同一方塊(194 → 去重後 178)。此條方向與本節其餘陷阱相反(高估而非低估)。

⚠️ 兩條新判準與上述陷阱**皆無自動檢查**。

### Why Check 5 is not replaced by anything above

Check 5(人開圖確認)是本專案唯一實際抓到過缺陷的檢查;B/C 類之所以存在,正因機械檢查在其上失準 —— **機械覆蓋最弱的類別,人工覆蓋不得也最弱。**
⚠️ 本分類框架本身無自動檢查。→ 封存檔「§13」

### Rules for capture tooling

- **Validate before writing.** Capture, check, retry while the check fails, and on exhaustion **error out and write nothing**.
  A tool that can emit false evidence is worse than no tool.
- **Never capture the full screen**, even intending to crop afterwards (private desktop content). Crop in memory or capture the window directly.
- **Window existence ≠ content drawn.** The boot splash satisfies "window is visible" — this is a race, not a rare event
  (same script captured gameplay and splash nine minutes apart).
- Current tool: `tools/build/capture_window.ps1` (Godot exported builds on Windows). Its header records four traps; read it before writing another capture tool.

## Automated Test Rules

- **Naming**: `[system]_[feature]_test.[ext]` for files; `test_[scenario]_[expected]` for functions
- **Determinism**: Tests must produce the same result every run — no random seeds, no time-dependent assertions
- **Isolation**: Each test sets up and tears down its own state; tests must not depend on execution order
- **No hardcoded data**: Test fixtures use in-test constants, factory functions, or — **only via the two registered exceptions named in the next bullet** —
  read-only version-controlled data files. Never inline magic numbers. **Do not invent a third kind of file access to satisfy this bullet.**
  (exception: boundary value tests where the exact number IS the point)
- **Independence**: Unit tests do not call external APIs, databases, or **write to any filesystem location** — use dependency injection.
  **Two narrow, registered read-only exceptions exist**; exact scope and two attached obligations (declare the exception in the test file's header;
  disclose that it does not prove exhaustiveness) are in `.claude/rules/test-standards.md` — **not restated here**:
  1. reading real, version-controlled fixture data under `assets/data/`
  2. reading `src/**/*.gd` / `tests/**/*.gd` source text to assert a static code-discipline rule

  **All other file I/O remains prohibited.** ⚠️ No automated check stops a third kind. (2026-09-17 改寫的緣由:封存檔「§14」)

### 🔴 兩個會讓測試【靜默測錯東西】的陷阱(2026-10-16 story-018;全文與實測輸出在封存檔「§15」)

**一、`set_script()` 會把先前賦值的屬性清回宣告預設值。** 順序必須是 `instance.set_script(_MutantXxx)` **先**,
`terrain_path_override` / `roster_path_override` 等**後**。錯序下 `_ready()` 載入正式關卡資料而非夾具,
**測試不報錯、不變紅、安靜地測錯情境**。既有範本沒踩到純屬不需要 override,照抄範本不保護你。
鑑別:`set_script()` 後印出 override 屬性,空字串即中招。

**二、GdUnit4 實際值為【空字串】時,`Expecting` 與 `but was` 去色後兩行逐字相同**(缺字以背景色標示,去色後消失)。
**看到「兩個看起來相同的字串不相等」時,第一個假設是【實際值是空的】,不是編碼問題**;先印 `.length()` 或用 `cat -A` 看原始位元組。

⚠️ 兩條皆無 lint 或閘門。

## What NOT to Automate

- Visual fidelity (shader output, VFX appearance, animation curves)
- "Feel" qualities (input responsiveness, perceived weight, timing)
- Platform-specific rendering (test on target hardware, not headlessly)
- 🔴 **Anything whose engine-side write is a no-op headless.** Verified 2026-09-07 (Story 011): `Input.mouse_mode = MOUSE_MODE_HIDDEN`
  does nothing under `--headless` (reads back `0` VISIBLE forever). A test asserting HIDDEN always fails (loud); one asserting VISIBLE
  **always passes regardless of the production code** (silent). **Split the target**: assert the component's *decision* headless
  (a `diagnostic_*` read-only getter), and assert the engine *applied* it in a windowed run. Both, not either. → 封存檔「§16」
- Full gameplay sessions (covered by playtesting, not automation)

## CI/CD Rules

- Automated test suite runs on every push to main and every PR
- No merge if tests fail — tests are a blocking gate in CI
- Never disable or skip failing tests to make CI pass — fix the underlying issue
- Engine-specific CI commands:
  - **Godot(本機)**: 🔴 **`GODOT_BIN=<引擎路徑> ./tools/build/run_tests_with_import.sh`** —— 匯入與測試合併單一入口(2026-10-15 管理者裁決)。
    - Why:`strings.csv` 改動未重新匯入時,引擎服務舊快取,**該紅的測試沒紅、獨立重跑驗收照報 0 failures**(假綠燈,`git status` 看不出來)。
      「只加 mtime 健檢」「只加『記得先 import』紀律」兩案被跳過 —— 不該用同一種「靠人記得」的解法。
    - 代價(管理者知情接受):每次多付一次匯入,整支約 94 秒;**無快速路徑**,每次無條件匯入。
    - 已驗證:正常 → `ENGINE EXIT = 0` / 測試故意失敗 → `ENGINE EXIT = 100` 且 `WRAPPER EXIT = 100`(引擎 exit code 原封傳出,這是入口的全部價值)/
      匯入失敗 → `WRAPPER EXIT = 1` 並明文拒絕繼續。
    - **逾時**:`IMPORT_TIMEOUT_SEC`(預設 120)、`TEST_TIMEOUT_SEC`(預設 900),可用環境變數覆寫。逾時只防無限卡住,**不是效能門檻**;
      砍掉測試會回報 **exit 124**(新的假訊號)。
    - 🔴 **2026-11-19 三個坑**:①900 秒已不寬鬆(全套約 9~14 分鐘;與另一套同時跑時被砍成 exit 124)—— **平行跑或有負載時加 `TEST_TIMEOUT_SEC=2400`**。
      ②🔴 **匯入逾時是「繼續跑」不是拒絕**(log:`Asset import timed out (budget exceeded, but continuing anyway)`)—— 新 git worktree 第一次匯入超過 120 秒
      → 字型沒匯完 → `Could not preload resource file "res://assets/fonts/Cubic_11.ttf"` → **exit 105**。**新 worktree 一律加 `IMPORT_TIMEOUT_SEC=600`。**
      ③**新 worktree 缺 `addons/gdUnit4/bin/`**(`.gitignore` 的 `bin/` 擋掉),單檔指令會 `File not found`;單檔跑前從主目錄複製該目錄(不進版控);包裝腳本不受影響。
  - **Godot(CI)**: `godot --headless --path . -s tests/gdunit4_runner.gd`
    ✅ CI 用的 `godot-gdunit-labs/gdUnit4-action@v1` 自己會匯入,故「舊快取假綠燈」只發生在本機。
    - The runner wraps GdUnit4's CLI entry point and supplies the mandatory flags.
    - 🔴 **The failure mode to watch for is a false green light.** GdUnit4 discards every argument before the token containing `GdUnitCmdTool.gd`; omit it and it prints help and exits **0**
      with no tests run. A test line that cannot fail is worse than one that fails.
    - 🔴 **`godot` is not on PATH in the local Git Bash shell, and the failure is silent**: piped into `grep`/`sed`, `command not found` is consumed →
      empty result in ~1 second, indistinguishable from a clean pass. **An empty result is not a passing result — check the engine's own exit code, not the pipeline's.**
      Local engine path (this machine, not a project constant):
      `"C:/Users/felixfu007/Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64_console.exe" --headless --path . ...`
    - ⚠️ **A failing test aborts the remaining tests in its own suite** (suite of 5 reported 4 when the 4th failed). "1 failure" never means one thing is broken; re-run after fixing.
      🔴 Consequence for injected-fault proofs: the suite stops at the *first* test that catches it, so later assertions are **unproven, not proven**.
      One run per assertion you want to prove — rename earlier `test_` functions out of collection, then revert. (Story 010)
    - 🔴 **`-a <file>:<test_name>` is NOT valid filter syntax, and getting it wrong exits 0** (`No test cases found, abort test run!` then `Exit code: 0`).
      If filtering is ever needed, **assert on the executed-test count, not on the exit code alone.**
    - Direct invocation, if the runner is ever bypassed:
      `godot --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd --ignoreHeadlessMode -a tests/unit -a tests/integration`
      🔴 **`-a tests/unit` alone is not enough, and fails silently** (Story 009: new integration tests never ran, result identical to before). `-a` is repeatable (`append_array`).
      📌 **Any new test layer (e.g. `tests/smoke/`) must be added to `FORCED_ARGS` in `tests/gdunit4_runner.gd`.**
      ⚠️ **Sole exception: `tests/perf/` is deliberately not collected** (2026-11-18 manager-approved, story-062; load makes perf checks misreport in the full suite; run manually, see `tests/perf/README.md`). Do not "fix" it.
      `--ignoreHeadlessMode` is mandatory (without it: `Headless mode is not supported!`, exit 103) because the engine delivers no `InputEvent`s headless.
    - 🔴 **`Overall Summary`'s `failures` counts FAILED ASSERTIONS, not failed test cases** (Story 011: one looping test → `11 failures`, only 2 tests named `FAILED`).
      Never size the damage from the summary number; **grep the log for ` FAILED` and count the named tests.**
    - ⚠️ **Exit code 101 = PASSED WITH WARNINGS (orphan nodes), not failure.** GdUnit4 source: `errors + failures > 0` → 100; `orphan_count > 0` → **101**; else 0.
      Fix is to stop leaking nodes — never treat 101 as success, never stop checking the exit code.
    - 🔴 **Exit code 105 = test discovery itself aborted on a parse error — and BOTH recommended greps (`Overall Summary`, ` FAILED`) come back empty**
      (looks identical to a clean run). Verified 2026-09-24: a changed public signature left stale overrides in test spy subclasses. Log tail has
      `Script errors were detected during test discovery!` / `Parse Error:` / `Abnormal exit with 105`. Zero tests ran across **every** suite.
      A lower-than-expected total ⇒ look at one failing suite; a missing `Overall Summary` ⇒ **stop grepping, check the exit code and the log tail first.**
      **Actionable: check the engine's own exit code before grepping the log for anything. Any exit code outside {0, 100, 101, 103} means something upstream of test execution failed.**
    - 🔴 **A fresh checkout must run `godot --headless --path . --import` once before the runner** (else `Parse Error: Identifier "Board" not declared in the current scope`;
      `.godot/global_script_class_cache.cfg` missing). Idempotent, one-time per working copy; binds local copies only — the CI action imports itself.
    - 🔴 **A red CI is unread until its actual failing step is named. The failing step is not always the tests** (2026-08-26: every run red inside the action's own
      `dorny/test-reporter` step, which needed `checks: write`).
    - 歷史(原指令從未執行過、runner 重寫、首次綠燈的追查):封存檔「§17 CI 條目原文」
  - **Unity**: `game-ci/unity-test-runner@v4` (GitHub Actions)
  - **Unreal**: headless runner with `-nullrhi` flag
