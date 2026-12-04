## Wires the presentation layer ([BoardView]) to the interaction layer
## ([BattleController]) — the only class in the project that is allowed to
## know about both. Per [code].claude/rules/ui-code.md[/code] ("UI must
## NEVER own or directly modify game state"): [BoardView] never sees a
## [BattleState] reference and [BattleController] never sees a node, so this
## screen is the translator in both directions — player input becomes
## [method BattleController.click_tile] calls, and [BattleController]'s
## signals become [BoardView] render calls.
##
## Owns [BattleState], [TurnOrder], and [BattleController] directly; the two
## nodes it drives ([BoardView] inside the world [SubViewport], and a
## status/result [Label] pair in [code]UILayer[/code]) are the entire node
## tree this script touches.
##
## [b]Input discipline (ADR-0005 forbidden patterns, binding per
## [code]docs/registry/architecture.yaml[/code] even while that ADR is
## [code]Proposed[/code]):[/b] every input decision happens in [method _input]
## — never [method Node._unhandled_input] — and [code]InputEvent.device[/code]
## is never read. Device authority is the single judgment point for "whose
## cursor is this", and (as of story-009, 2026-10-13) it is answered
## ENTIRELY by [method CursorStateHost.get_device_authority] — arbitrated by
## that Autoload's own [method Node._input] (which buffers every engine
## [InputEvent] independently of this screen) and [method
## CursorState.arbitrate_device_authority] at
## [code]process_priority = -100[/code]. [b]This screen used to own a SECOND,
## separate device-authority tracker[/b] (a class named
## [code]DeviceAuthority[/code], formerly
## [code]src/ui/battle/device_authority.gd[/code], fed by ~17 manually placed
## [code]note_pad_input()[/code]/[code]note_mouse_motion()[/code] calls) —
## that class has been fully retired (story-009; EPIC.md M6 收斂表 #2) and no
## longer exists anywhere in this project; do not reintroduce a second
## tracker if a future change seems to need one.
##
## [b]Mouse coordinate handling — measured, not assumed (2026-08-27,
## SUPERSEDED 2026-09-04, see below):[/b] a real windowed probe confirmed
## that under the then-current [code]window/stretch/mode = "canvas_items"[/code],
## [InputEventMouseMotion]/[InputEventMouseButton] positions arriving at
## [method _input] were [b]already[/b] in 480x270 base-canvas space — Godot
## applied the [code]canvas_items[/code] stretch transform before delivery.
## This screen therefore used to convert mouse positions with
## [method BoardCoords.local_to_grid] directly
## ([code]event.position - world_viewport_canvas_origin[/code]), never
## [method BoardCoords.window_to_grid], since the latter would have
## re-applied the same transform a second time.
##
## [b]2026-09-04 (Story 001, screen-scaling epic) — this premise is now
## false, and the code below was rewritten accordingly.[/b]
## [code]window/stretch/mode[/code] is [code]"disabled"[/code]: the engine no
## longer transforms [InputEvent] positions before delivery at all, so
## [InputEventMouseMotion]/[InputEventMouseButton] positions arriving at
## [method _input] are now raw OS window-physical pixels — exactly the case
## [method BoardCoords.window_to_grid] exists for. Every mouse-position call
## site in this file now goes through [method _window_pos_to_cell], the
## single place this screen constructs the [WorldLayout] transform and calls
## [method BoardCoords.window_to_grid] — per [WorldLayout]'s own doc comment,
## no call site may re-derive the scale/offset math itself, so this file
## does not either.
class_name BattleScreen
extends Node

## story-032:玩家對「不可打」的手牌按確認(我方輸入階段)時發出;[param card_index] 為手牌索引。
## [SfxPlayerHost] 訂閱後請求 [constant SfxCueTable.CUE_CANCEL];閃框由本畫面直接呼叫 HandBar。
signal card_play_rejected(card_index: int)

## Level terrain source, read once in [method _ready] via [method
## Board.from_ascii] (through [method BattleState.create]).
const TERRAIN_PATH: String = "res://assets/data/levels/vs01_terrain.txt"

## Roster source, read once in [method _ready] via [method Unit.roster_from_text]
## (through [method BattleState.create]).
const ROSTER_PATH: String = "res://assets/data/units/vs01_roster.txt"

## Affinity pairing table, read once in [method _ready] via
## [method AffinityLink.links_from_text] and wired into [member _phi]. Unlike
## [constant TERRAIN_PATH] / [constant ROSTER_PATH], a file that parses to
## zero links is a legal, expressible design state (see [method _ready]) —
## [constant LoadFailure.MISSING], [constant LoadFailure.UNREADABLE], and (as
## of the 2026-09-16 second manager ruling) [constant LoadFailure.PARSE_ERROR]
## block the load for this path; a legal empty result does not.
const AFFINITY_PATH: String = "res://assets/data/affinity/vs01_affinity_links.txt"

## Card mechanics table source (Story U-003), read once in [method _ready]
## via [method Card.cards_from_text] and used to build the [CardDeck] passed
## into [BattleController]. Same MISSING/UNREADABLE gating discipline as
## [constant TERRAIN_PATH] / [constant ROSTER_PATH] / [constant AFFINITY_PATH]
## (ships with the game; absence is a packaging defect) — but unlike terrain/
## roster, a file that parses CLEANLY to zero cards is a legal, expressible
## design state (GDD Edge Cases "卡池張數少於開局手牌數"; [CardDeck]'s own doc
## comment on empty-pool handling), never escalated to [method _fail_load].
## A CORRUPT row ([method Card.cards_from_text] returning [code]null[/code] —
## that method's own 2026-09-16 manager ruling for this table) IS a load
## failure, distinguished from the legal-empty case via
## [method classify_card_parse], mirroring [constant AFFINITY_PATH]'s
## [method classify_affinity_parse] null/array distinction.
const CARDS_PATH: String = "res://assets/data/cards/vs01_cards.txt"

## Card-face flavor text table (Story U-003), read once in [method _ready]
## via [method CardText.flavor_texts_from_text]. Only ever gated by
## [constant LoadFailure.MISSING] / [constant LoadFailure.UNREADABLE] — that
## parser has no [code]null[/code]/failure return path (see its own doc
## comment, "placeholder, deliberately undecided" for a malformed row), so
## there is no analogous parse-error classification for this path the way
## there is for [constant CARDS_PATH] / [constant AFFINITY_PATH].
const CARD_TEXT_PATH: String = "res://assets/data/cards/vs01_card_text.txt"

## 裁決①第三輪(production/epics/support-conversation/
## story-003-cross-mission-affinity-continuity.md「下一輪接線」)—— AC3(勝利
## 推進)用來判斷場次總數的戰役序列表,資料驅動(coding-standards.md:gameplay
## values 一律外部設定檔,不得寫死總場數)。比照 [constant AFFINITY_PATH] 等
## 既有靜態路徑常數的慣例;解析沿用既有的 [CampaignSequence]
## (src/gameplay/campaign/campaign_sequence.gd),本檔不重新實作一份。
const CAMPAIGN_SEQUENCE_PATH: String = "res://assets/data/levels/campaign_sequence.txt"

## game-shell story-008:教學序列表,解析沿用 [CampaignSequence](不另寫解析器)。
const TUTORIAL_SEQUENCE_PATH: String = "res://assets/data/levels/tutorial_sequence.txt"

## game-shell story-005 AC4:支援對話資料表(系統 #8),勝利時依場次編號觸發。
## 解析沿用 [SupportConversationRecord.records_from_text]。
const SUPPORT_CONVERSATIONS_PATH: String = "res://assets/data/narrative/support_conversations.txt"

## Classification of why loading terrain/roster/affinity data failed, checked
## independently per file in [method _ready]. Ordered from "never got to open
## the file" through "opened it but the content was useless" so a single
## failing file always maps to exactly one value — see [method
## classify_file_access], [method classify_content], and (affinity-only)
## [method classify_affinity_parse] for how each value is reached.
##
## [constant PARSE_ERROR] is appended at the tail rather than inserted among
## the content-related values above it, as a general convention for adding
## enum members — not, as of this correction, because label lookups depend on
## ordinal position. [method _fail_load] and the affinity zero-links
## diagnostic both used to look up a value's name via
## [code]LoadFailure.keys()[value][/code], which reads a value out of the
## KEY-ORDER array by treating it as if it were indexed by VALUE — exactly the
## registered project-forbidden pattern
## [code]enum_value_positional_string_conversion[/code]
## ([code]docs/registry/architecture.yaml[/code]) — a real hazard for any enum
## with explicit/non-sequential ordinals, and fragile even here where the
## ordinals happen to be sequential from 0. Both call sites now use
## [code]LoadFailure.find_key(value)[/code] instead, which does a reverse
## value→name lookup and is therefore correct regardless of where in the
## declaration a member sits.
enum LoadFailure {
	NONE,
	MISSING,
	UNREADABLE,
	EMPTY_CONTENT,
	PARSED_EMPTY,
	PARSE_ERROR,
}

# Developer-facing log line only (never shown to the player) — deliberately
# not one of the TEXT_* UI-string constants below, since push_error() output
# is not user-facing text under .claude/rules/ui-code.md's localization rule.
const _LOG_LOAD_FAILURE_FORMAT: String = "BattleScreen: failed to load %s (%s)"

# Developer-facing log line for the affinity table's zero-links case, which is
# a legal design state and therefore never blocks the load (see _ready()) —
# push_warning() rather than push_error(), and never routed through
# _fail_load(). The second slot is a LoadFailure name (EMPTY_CONTENT or
# PARSED_EMPTY) borrowed purely as a diagnostic label so a truly empty file is
# distinguishable in the log from a file containing only comments/blank lines.
const _LOG_AFFINITY_ZERO_LINKS_FORMAT: String = "BattleScreen: %s parsed to zero affinity links (%s) — proceeding with no pairings"

# Developer-facing log line for the card table's zero-cards case (Story
# U-003 Implementation Notes #2) — a legal design state (GDD Edge Cases "卡池
# 張數少於開局手牌數"), so this never blocks the load and is never routed
# through _fail_load(), mirroring _LOG_AFFINITY_ZERO_LINKS_FORMAT's own
# never-a-failure discipline.
const _LOG_CARDS_ZERO_PARSED_FORMAT: String = "BattleScreen: %s parsed to zero cards — proceeding with an empty CardDeck"

## UI-facing display string KEYS (not literal text) — Story-002 migration
## (`production/epics/localization-infrastructure/story-002-migrate-existing-hardcoded-strings.md`).
## This block used to hold the literal Traditional Chinese strings directly;
## per this comment's own prior wording ("when a localization system exists,
## each constant becomes a [method tr] call and this is the only block that
## has to change") — that system now exists ([Loc], Story-001) and this is
## that change. Every constant below is a [StringName] key into
## `assets/data/locales/strings.csv`, never a display string itself; every
## read site wraps the constant in [method Loc.localize] to get the actual
## text — matching [code].claude/rules/ui-code.md[/code]'s "all UI text must
## go through the localization system" rule, now enforced rather than
## deferred.
const TEXT_STATUS_FORMAT: StringName = &"battle.hud.status_format"
const TEXT_FACTION_PLAYER: StringName = &"battle.hud.faction_player"
const TEXT_FACTION_ENEMY: StringName = &"battle.hud.faction_enemy"
const TEXT_RESULT_VICTORY: StringName = &"battle.hud.result_victory"
const TEXT_RESULT_DEFEAT: StringName = &"battle.hud.result_defeat"
const TEXT_RESULT_DEFEAT_REASON_FORMAT: StringName = &"battle.hud.result_defeat_reason_format"
const TEXT_RESULT_DEFEAT_REASON_SEPARATOR: StringName = &"battle.hud.result_defeat_reason_separator"
const TEXT_RESULT_CAMPAIGN_COMPLETE: StringName = &"battle.hud.result_campaign_complete"
## story-046:開場目標與結果畫面「規則/下一步」行的在地化鍵。勝敗條件全遊戲一套
## (唯一條件出處是 BattleState.outcome()),文字出處是 strings.csv。
const TEXT_OBJECTIVE_LINE: StringName = &"battle.objective.line"
const TEXT_OBJECTIVE_TUTORIAL_FORMAT: String = "battle.objective.tut%02d_learn"
const TEXT_RULE_VICTORY: StringName = &"battle.result.rule_victory"
const TEXT_RULE_DEFEAT: StringName = &"battle.result.rule_defeat"
const TEXT_NEXT_MISSION: StringName = &"battle.result.next_mission"
const TEXT_NEXT_TITLE: StringName = &"battle.result.next_title"
const TEXT_NEXT_DEFEAT_CAMPAIGN: StringName = &"battle.result.next_defeat_campaign"
## campfire story-015:戰役戰敗選擇畫面。
const TEXT_DEFEAT_RETRY: StringName = &"battle.result.defeat_retry"
const TEXT_DEFEAT_RETRY_HINT: StringName = &"battle.result.defeat_retry_hint"
const TEXT_DEFEAT_RETRY_ONLY: StringName = &"battle.result.defeat_retry_only"
const TEXT_DEFEAT_CAMPFIRE: StringName = &"battle.result.defeat_campfire"
const TEXT_DEFEAT_CAMPFIRE_HINT: StringName = &"battle.result.defeat_campfire_hint"
const TEXT_NEXT_DEFEAT_TUTORIAL: StringName = &"battle.result.next_defeat_tutorial"
## story-046:開場目標自動淡出秒數(可被確認鍵/滑鼠點擊提前關閉,不吞輸入)。
const OBJECTIVE_AUTO_HIDE_SECONDS: float = 8.0

## story-049:換手標題色與回合橫幅配色(art-director 2026-11-17,皆為 design/art/color-palette.csv 既有色)。
const TITLE_COLOR_ENEMY: Color = Color("#FF5252")      # ui_state_negative_01
const TITLE_COLOR_PLAYER: Color = Color("#FFFFFF")     # ui_text_primary_01
const TITLE_OUTLINE_COLOR: Color = Color("#0E0F14")    # 同 BoardView.PIECE_LABEL_OUTLINE_COLOR 慣例
const BANNER_BG_ENEMY: Color = Color(0x5C / 255.0, 0x1F / 255.0, 0x22 / 255.0, 0.78)   # cloth_warm_shadow_01 α0.78
const BANNER_BG_PLAYER: Color = Color(0x3A / 255.0, 0x6B / 255.0, 0x9C / 255.0, 0.78)  # cloth_cool_base_01 α0.78
const BANNER_LINE_ENEMY: Color = Color("#FF5252")
const BANNER_LINE_PLAYER: Color = Color("#FFFFFF")
const BANNER_TEXT_COLOR: Color = Color("#FFFFFF")
## story-049:橫幅淡入/停留/淡出秒數(UX 決定)。只做透明度,不位移不縮放。
const PHASE_BANNER_FADE_IN_SECONDS: float = 0.15
const PHASE_BANNER_HOLD_SECONDS: float = 0.9
const PHASE_BANNER_FADE_OUT_SECONDS: float = 0.25

enum PhaseBanner { NONE, ENEMY, PLAYER }


## story-049:橫幅透明度乘數(純函式)。[param elapsed] 為自橫幅出現起的秒數。
## 日後「減少動態」設定可把淡入/淡出秒數歸零,此函式即為唯一接點。
static func banner_alpha(elapsed: float) -> float:
	if elapsed < 0.0:
		return 0.0
	if elapsed < PHASE_BANNER_FADE_IN_SECONDS:
		return elapsed / PHASE_BANNER_FADE_IN_SECONDS
	var hold_end: float = PHASE_BANNER_FADE_IN_SECONDS + PHASE_BANNER_HOLD_SECONDS
	if elapsed < hold_end:
		return 1.0
	if elapsed < hold_end + PHASE_BANNER_FADE_OUT_SECONDS:
		return 1.0 - (elapsed - hold_end) / PHASE_BANNER_FADE_OUT_SECONDS
	return 0.0


## story-049:橫幅總時長(秒)。
static func phase_banner_total_seconds() -> float:
	return PHASE_BANNER_FADE_IN_SECONDS + PHASE_BANNER_HOLD_SECONDS + PHASE_BANNER_FADE_OUT_SECONDS

## [member _info_label] text for the cursor preview (see [method _refresh_view]'s
## Mode A/B/C). [constant TEXT_AFFINITY_PREVIEW_FORMAT] is Mode A ("if I move
## here"); [constant TEXT_AFFINITY_CURRENT_FORMAT] is Mode B (cursor resting on
## a linked unit, no move in progress); [constant TEXT_DAMAGE_PREVIEW_FORMAT] is
## Mode C (cursor on an attackable enemy). Measured against [member _info_label]'s
## 288px width at font size 16 — see the task report for the longest formatted
## string's measured pixel width. 🔴 Story-002: these three are now
## [StringName] keys (see the TEXT_* block's own doc comment above) — [method
## format_affinity_preview] / [method format_affinity_current] / [method
## format_damage_preview] each resolve their own via [method Loc.localize]
## before applying [code]%[/code] formatting; the measured pixel width above
## was measured against the Traditional Chinese value these keys resolve to
## today (`assets/data/locales/strings.csv`), not re-measured against the key
## strings themselves.
const TEXT_AFFINITY_PREVIEW_FORMAT: StringName = &"battle.hud.affinity_preview_format"
const TEXT_AFFINITY_CURRENT_FORMAT: StringName = &"battle.hud.affinity_current_format"
const TEXT_DAMAGE_PREVIEW_FORMAT: StringName = &"battle.hud.damage_preview_format"

## Story 012 (格位資訊面板) — key block for the new always-on tile-info panel
## (distinct from the three-way affinity/damage preview above, per
## `design/ux/tactical-combat-screen.md` 5.3(b): that label never showed
## terrain/occupant data at all). See [method build_tile_info_text] for how
## these are composed and [method _update_tile_info_panel] for the one call
## site that writes them to screen.
const TEXT_TILE_INFO_UNRESOLVED: StringName = &"battle.tile_info.unresolved"
const TEXT_TILE_INFO_TERRAIN_LINE_FORMAT: StringName = &"battle.tile_info.terrain_line_format"
const TEXT_TILE_INFO_TERRAIN_OPEN: StringName = &"battle.tile_info.terrain_open"
const TEXT_TILE_INFO_TERRAIN_BRUSH: StringName = &"battle.tile_info.terrain_brush"
const TEXT_TILE_INFO_TERRAIN_FALLEN_LOG: StringName = &"battle.tile_info.terrain_fallen_log"
const TEXT_TILE_INFO_TERRAIN_UNKNOWN: StringName = &"battle.tile_info.terrain_unknown"
const TEXT_TILE_INFO_COST_LINE_FORMAT: StringName = &"battle.tile_info.cost_line_format"
const TEXT_TILE_INFO_COST_UNKNOWN: StringName = &"battle.tile_info.cost_unknown"
const TEXT_TILE_INFO_CONCEALMENT_YES: StringName = &"battle.tile_info.concealment_yes"
const TEXT_TILE_INFO_CONCEALMENT_NO: StringName = &"battle.tile_info.concealment_no"
const TEXT_TILE_INFO_OCCUPANT_NONE: StringName = &"battle.tile_info.occupant_none"
const TEXT_TILE_INFO_FACTION_PLAYER: StringName = &"battle.tile_info.faction_player"
const TEXT_TILE_INFO_FACTION_ENEMY: StringName = &"battle.tile_info.faction_enemy"
const TEXT_TILE_INFO_FACTION_LINE_FORMAT: StringName = &"battle.tile_info.faction_line_format"
const TEXT_TILE_INFO_IDENTITY_LINE_FORMAT: StringName = &"battle.tile_info.identity_line_format"
const TEXT_TILE_INFO_ENEMY_NAME_FORMAT: StringName = &"battle.tile_info.enemy_name_format"
const TEXT_ENEMY_KIND_UNKNOWN: StringName = &"battle.enemy_kind.unknown"
const TEXT_TILE_INFO_HP_LINE_FORMAT: StringName = &"battle.tile_info.hp_line_format"
const TEXT_TILE_INFO_STATE_NONE_USED: StringName = &"battle.tile_info.state_none_used"
const TEXT_TILE_INFO_STATE_ATTACK_ONLY: StringName = &"battle.tile_info.state_attack_only"
const TEXT_TILE_INFO_STATE_MOVE_ONLY: StringName = &"battle.tile_info.state_move_only"
const TEXT_TILE_INFO_STATE_DONE: StringName = &"battle.tile_info.state_done"
const TEXT_TILE_INFO_STATE_NOT_FOUND: StringName = &"battle.tile_info.state_not_found"
const TEXT_TILE_INFO_STATE_LINE_FORMAT: StringName = &"battle.tile_info.state_line_format"
const TEXT_TILE_INFO_WEAPON_RANGE_LINE_FORMAT: StringName = &"battle.tile_info.weapon_range_line_format"
const TEXT_TILE_INFO_MP_LINE_FORMAT: StringName = &"battle.tile_info.mp_line_format"
const TEXT_TILE_INFO_ATTACK_LINE_FORMAT: StringName = &"battle.tile_info.attack_line_format"
const TEXT_TILE_INFO_ATTACK_REASON_ACTION_SPENT: StringName = &"battle.tile_info.attack_reason_action_spent"
const TEXT_TILE_INFO_ATTACK_REASON_OUT_OF_RANGE: StringName = &"battle.tile_info.attack_reason_out_of_range"
const TEXT_TILE_INFO_ATTACK_REASON_TOO_CLOSE: StringName = &"battle.tile_info.attack_reason_too_close"
const TEXT_TILE_INFO_ATTACK_REASON_LOS_BLOCKED: StringName = &"battle.tile_info.attack_reason_los_blocked"

## Message template shown on [member _load_error_label] when terrain or
## roster data fails to load. Slot 1 is one of the TEXT_LOAD_REASON_*
## constants below; slot 2 is the failing file's [code]res://[/code] path.
## Kept to 6 lines including the two blank separators so the full formatted
## message (reason + path, each on their own line, plus this template's own
## 4 lines) fits within the capacity of [member _load_error_label].
##
## Measured 2026-08-28 against the control's current size, 464x254px
## ([code]offset_left/top/right/bottom[/code] 8/8/472/262 in
## [code]BattleScreen.tscn[/code]): line height is 26px at
## [code]ThemeDB.fallback_font[/code] size 16 (480x270 base resolution;
## measured from a 960x540 screenshot at ~52px line spacing, halved for the
## 2x scale), giving a capacity of 254 / 26 ≈ 9 lines. The formatted message
## actually renders as 8 lines (these 6 plus the path wrapping to 2) — a
## ~208px text block that, vertically centered, leaves ~23px of margin top
## and bottom. That 1 line of headroom exists because path length varies:
## the probe path
## [code]res://assets/data/levels/vs01_terrain_MISSING_PROBE.txt[/code]
## (55 chars) is what was measured, and it wraps to 2 lines cleanly; the
## longest real path in this file, [constant TERRAIN_PATH] (41 chars), is
## 14 chars shorter, so its worst case falls inside the verified range.
##
## The control was previously 456x192px, which was too small — a screenshot
## proved the 208px text block overflowed the 192px box and the last line
## ("回報問題時請附上這個畫面。", the one line this message can least afford to
## lose) ended up covered by ControlsHintBg. See [method _fail_load] for the
## rest of that fix — enlarging the control alone was not enough; hiding
## ControlsHintBg was the other half.
##
## 🔴 Story-002: this and the five TEXT_LOAD_REASON_* constants below are now
## [StringName] keys (see the TEXT_* block's own doc comment above), resolved
## via [method Loc.localize] in [method load_failure_message]. The pixel
## measurements above were taken against the literal Traditional Chinese text
## these keys resolve to today (`assets/data/locales/strings.csv`) — verified
## byte-for-byte identical post-migration (commas and embedded [code]\n[/code]
## line breaks survive the CSV round-trip; see this story's own CSV-import
## probe) — not re-measured against the key strings themselves.
const TEXT_LOAD_FAILURE_FORMAT: StringName = &"battle.load_error.failure_format"
## Reason text for [constant LoadFailure.MISSING].
const TEXT_LOAD_REASON_MISSING: StringName = &"battle.load_error.reason_missing"
## Reason text for [constant LoadFailure.UNREADABLE].
const TEXT_LOAD_REASON_UNREADABLE: StringName = &"battle.load_error.reason_unreadable"
## Reason text for [constant LoadFailure.EMPTY_CONTENT].
const TEXT_LOAD_REASON_EMPTY_CONTENT: StringName = &"battle.load_error.reason_empty_content"
## Reason text for [constant LoadFailure.PARSED_EMPTY].
const TEXT_LOAD_REASON_PARSED_EMPTY: StringName = &"battle.load_error.reason_parsed_empty"
## Reason text for [constant LoadFailure.PARSE_ERROR].
const TEXT_LOAD_REASON_PARSE_ERROR: StringName = &"battle.load_error.reason_parse_error"

## Always-on control hint, drawn in the bottom margin strip below the board
## (board occupies y=[39,231) per [member BoardCoords.BOARD_ORIGIN] and its
## 192px height — this strip starts at y=231, so it can never overlap a
## board tile no matter what the text says). Deliberately a panel covering
## all input devices rather than a togglable full panel: a toggle would need
## its own input action bound on both keyboard and gamepad, and a
## 2026-08-27 [InputMap] probe against this exact project found no built-in
## action with both bindings that isn't already claimed by
## [code]battle_confirm[/code] (the only keyboard+gamepad-bound candidate,
## [code]ui_select[/code], shares its Space keybinding with
## [code]battle_confirm[/code] — reusing it would fire both actions on the
## same keypress).
##
## 🔴 Story U-016 (2026-09-24) rewrote this from one line to two.
## `"結束回合 Esc/B"` is removed — ending the turn is no longer any single
## keypress (AC-U12/AC-M1: it is a menu row now, reached via
## [code]battle_menu[/code]) — and the epic's other four newly-bound actions
## (`battle_cancel`/`battle_open_hand`/`battle_next_target`+`battle_prev_target`/
## `battle_menu`) are added. EPIC.md 陷阱十 measured the OLD one-line string at
## 452px against a ~464px usable width (12px of margin) BEFORE any of these
## five actions existed — fitting five more captions on that one line was
## never going to work, and this story's own Implementation Note 4 names two
## rejected alternatives before landing on two lines:
## [br]
## - A paged/togglable hint panel — needs its own input action bound on both
##   devices, and (per the paragraph above) no such unclaimed built-in action
##   exists; inventing a new custom one adds a SIXTH action to memorize.
## [br]
## - Shrinking the font size — directly collides with this project's
##   accessibility commitment (`design/ux/accessibility-requirements.md`,
##   Standard tier: 字級可調 75%~150%); this HUD text already scales with
##   [method HudLayout.font_size], and shrinking it further at the SAME N
##   would be a second, uncoordinated scale factor layered on top of that one.
## [br]
## Two lines needs neither: no new input action, no font-size change. 🔴 This
## split (not a page system, not a smaller font) is this story's own call per
## its Implementation Note 4 ("未經覆核、可被實作者推翻") — not a design
## decision handed down by any spec. Both lines' actual rendered width are
## measured against the REAL engine font in
## [code]tests/integration/ui/end_phase_unbind_test.gd[/code]'s
## [code]test_controls_hint_bar_fits_within_available_width_with_all_new_actions[/code]
## (not eyeballed — this story's own text explicitly forbids that), which is
## also where a numeric width finding, if any, belongs — not duplicated here
## to avoid the exact "same number copied in two places, one goes stale"
## failure this project has hit before.
##
## 🔴 Story-002: now a [StringName] key (see the TEXT_* block's own doc
## comment above), resolved via [method Loc.localize] at its one read site
## ([method _ready]). The width measurement this comment references above was
## taken against the literal text this key resolves to today — verified
## byte-for-byte identical post-migration, including the embedded [code]\n[/code]
## line break, via this story's own CSV-import probe.
const TEXT_CONTROLS_HINT: StringName = &"battle.hud.controls_hint"

## Keyboard/gamepad directional actions this screen listens for, mapped to the
## grid delta they apply to the pad-tracked cursor cell. All four are Godot's
## built-in [code]ui_*[/code] actions — verified (2026-08-27, headless
## [InputMap] query against this exact project) to already carry both
## keyboard (arrow keys) and gamepad (D-pad + left-stick axis) bindings by
## default, so no [code]project.godot[/code] change was needed for movement.
const _DIRECTION_VECTORS: Dictionary = {
	&"ui_up": Vector2i.UP,
	&"ui_down": Vector2i.DOWN,
	&"ui_left": Vector2i.LEFT,
	&"ui_right": Vector2i.RIGHT,
}

## Story U-013 — S1's card-browsing actions (Interaction Map step 2:
## "← → ... 該卡上浮") mapped to [method HandBar.move_cursor]'s delta.
## Deliberately left/right only; up/down are not part of hand navigation.
const _HAND_DIRECTION_DELTAS: Dictionary = {
	&"ui_left": -1,
	&"ui_right": 1,
}

## story-018-enemy-phase-stepped-playback.md: how long to pause between two
## consecutive [method BattleController.step_enemy_phase] calls in [method
## _end_faction_phase_pressed] below — a PRESENTATION-layer timing value, not
## gameplay data, which is why it lives here and not in
## [code]battle_controller.gd[/code] (that story's Implementation Note #2
## draws this line explicitly). [code]0.3[/code] sits inside the story's
## suggested 0.25-0.4s band; proposed by this implementer, not separately
## playtested — a designer wanting a different pace only has to change this
## one constant, nothing in [BattleController].
const ENEMY_STEP_PAUSE_SECONDS: float = 0.3

## 2026-10-28 管理者試玩回饋(「敵方不可穿越我方腳色移動」,選項「兩個都做」之二):
## 敵方移動逐格播放時,每走一格停多久。純表現層時間,與 [constant ENEMY_STEP_PAUSE_SECONDS] 同性質。
const ENEMY_MOVE_CELL_SECONDS: float = 0.12

## 逐格播放期間,畫面上棋子暫時畫在哪一格(unit id -> 格子),覆蓋 BattleState 的真實位置。
## 只影響 [method _refresh_view] 畫棋子的位置;遊戲狀態在播放前就已經是終點。
var _display_cell_override: Dictionary = {}

## production/epics/game-shell/story-001-title-screen-and-scene-switching.md
## (AC5) —— 戰鬥結束後,結果文字(TEXT_RESULT_VICTORY/TEXT_RESULT_DEFEAT)顯示
## 這麼多秒,再切回標題畫面。見 [method _on_battle_ended] / [method
## return_to_title_screen] 的 doc comment:選固定秒數而非等玩家按鍵,是這個
## story 的工程判斷 —— 本畫面目前沒有任何「戰鬥已結束」狀態下的專屬輸入處理
## 路徑,加一條等玩家按鍵的新分支需要改動既有 [method _input] 的分派邏輯,
## 風險高於加一個不碰任何既有程式碼路徑的獨立計時器。
const RESULT_DISPLAY_SECONDS: float = 3.0

## 2026-09-04 (Story 001): [code]_world_viewport_container[/code] used to be
## kept as a member here for [code].global_position[/code] in the mouse
## coordinate math — removed because that math now goes entirely through
## [method _window_pos_to_cell] / [WorldLayout], which need no node
## reference at all (see class doc comment's correction note). Deliberately
## not re-added: a live reference to this node that ISN'T used for anything
## would be exactly the kind of stale, misleading state this project's own
## registered failure patterns warn about.
@onready var _board_view: BoardView = $WorldViewportContainer/WorldViewport/BoardView
@onready var _status_label: Label = $UILayer/StatusLabel
## Right-aligned readout for the affinity/damage cursor preview — see
## [method _refresh_view]'s Mode A/B/C. Narrowed [member _status_label] from
## its old x=8..472 span to x=8..180 to make room for this at x=184..472.
@onready var _info_label: Label = $UILayer/InfoLabel
## Story 012 (格位資訊面板) — backing translucent panel + label, newly added to
## [code]BattleScreen.tscn[/code] under [code]UILayer[/code] by this story.
## Deliberately NOT a reuse of [member _info_label] (see that member's doc
## comment and `design/ux/tactical-combat-screen.md` 5.3(b)): this is new
## always-on tile/occupant data, not the three-way affinity/damage preview.
## Positioned/sized at runtime by [method _apply_tile_info_panel_layout]
## rather than the [code].tscn[/code]'s baked numbers — same
## "unconditionally overwritten on [method Node._ready]" convention
## [code]hud_layout_scaler.gd[/code] already documents for its own five HUD
## nodes, kept here instead of there because this story's file lock does not
## include that file (coordinator dispatch, 2026-10-15).
@onready var _tile_info_panel_bg: ColorRect = $UILayer/TileInfoPanelBg
@onready var _tile_info_panel_label: Label = $UILayer/TileInfoPanelBg/TileInfoPanelLabel
@onready var _result_label: Label = $UILayer/ResultLabel
## Story 025:結果文字底下的滿版半透明遮罩(錨點 0~1,蓋住整個視窗含非 16:9 的四角)。
@onready var _result_mask: ColorRect = $UILayer/ResultMask
@onready var _controls_hint_label: Label = $UILayer/ControlsHintBg/ControlsHintLabel
## Backing bar for [member _controls_hint_label] — only referenced directly
## (rather than through the label) so [method _fail_load] can hide the whole
## bar, not just its text. See [method _fail_load] for why.
@onready var _controls_hint_bg: ColorRect = $UILayer/ControlsHintBg
## Failure-mode message box — hidden by default in the scene
## ([code]BattleScreen.tscn[/code]), shown only when [method _fail_load] runs.
@onready var _load_error_label: Label = $UILayer/LoadErrorLabel
## Z1 手牌縮圖帶(Story U-011,`hand_bar.gd`)— fed by [method _refresh_view]
## from [method BattleState.card_deck]/[method BattleController.phase] via
## [method hand_bar_slot_kinds]/[method availability_for] below. [HandBar]
## itself has zero [Card]/[CardDeck] dependency (see its own class doc
## comment) — this screen is the one class allowed to know both sides,
## exactly as it already is for [BoardView]/[method line_style_for].
@onready var _hand_bar: HandBar = $UILayer/HandBar

## Story U-016 — [BattleMenu] 實例,node path [code]$UILayer/BattleMenu[/code]
## (見 [code]BattleScreen.tscn[/code] 的 [code]BattleMenu[/code] 節點,
## instance 自 [code]res://src/ui/menu/BattleMenu.tscn[/code])。本畫面只負責
## 「讓它在場景樹裡存在,並在 battle_menu 動作觸發時呼叫它既有的 open()」——
## U-007~U-010 已交付選單自己的閘控/結束回合列/離開確認,本畫面不重寫選單
## 自己的行為。
## [br]
## 接線全在 [method _ready] 完成,只設定/連接一次:[member BattleMenu.controller]
## 與兩個 in_progress_check [Callable] 於此賦值;[signal
## BattleMenu.end_faction_phase_confirmed] 連到 [method
## _end_faction_phase_pressed],[signal BattleMenu.open_rejected] 連到 [method
## _on_battle_menu_open_rejected]。觸發路徑(何時呼叫 [method BattleMenu.open])
## 見 [method _handle_battle_menu_pressed] 自己的 doc comment。
@onready var _battle_menu: BattleMenu = $UILayer/BattleMenu

## S3 確認面板(Story U-014,`card_confirm_panel.gd`)— fed by [method
## _open_card_confirm_panel] from [method BattleController.selected_card]/
## [method BattleController.selected_target_a]/[method
## BattleController.selected_target_b] (2026-09-24 "消除重複" ruling — this
## screen no longer keeps its own copies of that data) and [member
## _card_flavor_texts]. [CardConfirmPanel]
## itself has zero [Card]/[Unit] dependency (see its own class doc comment) —
## this screen is the one class allowed to know both sides, exactly as it
## already is for [BoardView]/[HandBar].
@onready var _card_confirm_panel: CardConfirmPanel = $UILayer/CardConfirmPanel

## Story 013 的攻擊確認面板節點。🔴 2026-10-29 管理者裁決(story-023)取代二段確認:
## 戰鬥畫面不再開啟它,本欄位僅保留對場景節點的參照(BattleScreen.tscn 的節點刪除
## 不在 story-023 範圍,另案處理)。
@onready var _attack_confirm_panel: AttackConfirmPanel = $UILayer/AttackConfirmPanel

## Injectable override for [constant TERRAIN_PATH]. Empty string (the
## default) means "no override — defer to [method _ready]'s own resolution
## chain" (see the 🔴 paragraph immediately below) — this screen's
## [b]precedence[/b] for every existing caller (production, and any prior
## test/tool that never sets this) is unchanged: a non-empty override here
## always wins, unconditionally.
##
## 🔴 [b]story-003(`production/epics/game-shell/
## story-003-campaign-flow-and-transition-slots.md`「下一輪接線」)— what an
## EMPTY override now falls back to has changed.[/b] Resolution order is:
## (1) this override, if non-empty — unconditional top priority, every
## existing test keys off this; (2) the row in
## [constant CAMPAIGN_SEQUENCE_PATH] whose [member CampaignSequence.mission_index]
## matches [method CampaignProgress.current_mission] (see
## [method _campaign_sequence_entry_for]), if one exists; (3) [constant
## TERRAIN_PATH] otherwise. (2) and (3) resolve to the byte-for-byte SAME path
## for mission 1 today — `campaign_sequence.txt`'s only row is identical to
## the four existing path constants — so this is a zero production-behavior
## change on the only mission that currently ships. Falling back to (3) for
## any mission 2-5 is documented behavior, not a gap: those rows do not exist
## yet (`level-designer`'s work, out of this round's scope).
## Exists purely so a test can point this screen at a different terrain
## fixture without hand-rebuilding the node subtree [method _ready] already
## builds — see 2026-09-23 task note (Story evidence gap): a scene-load probe
## found no injection point here and had to reconstruct a partial [BoardView]
## subtree by hand instead, which is exactly the "measurement script silently
## re-implements behavior instead of exercising the real one" failure mode
## [code].claude/docs/technical-preferences.md[/code]'s "(A) 的精確定義"
## section names.
## [b]Timing contract:[/b] must be set after [method PackedScene.instantiate]
## and before [method Node.add_child] — [method _ready] reads this exactly
## once, and [method Node._ready] does not run until this node enters the
## tree via [method Node.add_child].
var terrain_path_override: String = ""

## Injectable override for [constant ROSTER_PATH]. Same contract as
## [member terrain_path_override] — see its doc comment.
var roster_path_override: String = ""

## Injectable override for [constant AFFINITY_PATH]. Same contract as
## [member terrain_path_override] — see its doc comment. 2026-09-23 manager
## ruling ("五個一次做完"): added alongside the other four data-path
## overrides in the same pass rather than deferred, after this implementer
## flagged that this table's MISSING/UNREADABLE/PARSE_ERROR gating is
## unaffected by which path string it runs against — the override only
## changes WHICH file is opened, never the classify_affinity_parse() /
## legal-empty-links judgment applied to what comes back.
var affinity_path_override: String = ""

## Injectable override for [constant CARDS_PATH]. Same contract as
## [member terrain_path_override] — see its doc comment.
var cards_path_override: String = ""

## Injectable override for [constant CARD_TEXT_PATH]. Same contract as
## [member terrain_path_override] — see its doc comment.
var card_text_path_override: String = ""

## tuning-data story-001:[TuningKnobs] 資料檔路徑的注入點。空字串 -> [constant TUNING_PATH]。
## 與 [member terrain_path_override] 同一契約(instantiate 之後、add_child 之前設定)。
## 壞檔 -> [method _fail_load](push_error + 明確失敗,絕不靜默回預設)。
var tuning_path_override: String = ""

## tuning-data story-001:調整旋鈕資料檔。
const TUNING_PATH: String = "res://assets/data/tuning/tuning_knobs.txt"

## tuning-data story-002:本場實際使用的 CardDeck 旋鈕。載入成功後由 [TuningKnobs] 建立並驗證;
## 載入失敗時畫面不會進入戰鬥,故此預設值只是讓成員永遠非 null。
var _deck_tuning: DeckTuning = DeckTuning.defaults()

## story-026: 出卡代價旋鈕(card.hp_cost_none / card.pair_cost_cap);載入失敗走 PARSE_ERROR,不靜默退回預設。
var _card_cost_tuning: CardCostTuning = CardCostTuning.defaults()

## 裁決①第二輪(production/epics/support-conversation/
## story-003-cross-mission-affinity-continuity.md)—— 讓戰役層累積記錄
## ([CampaignAffinityLedger])能透過與 [constant AFFINITY_PATH] 靜態灌入
## 相同的那條路徑([method _apply_opening_affinity_record])寫進
## [member _affinity_pool],而不是另開一輪。
##
## 🔴 預設 [code]null[/code]——[code]null[/code] 時 [method _ready] 完全
## 不執行這段迴圈,production 行為與本輪改動之前逐字相同。
##
## 🔴 第三輪更新:持有者已裁決——[method CampaignProgress.start_mission_affinity_ledger]
## 是取得要注入這裡的 ledger 的唯一入口(見該方法與 [CampaignProgress] 類別
## 文件註解「結構防線」段)。[method _on_battle_ended] 同一輪已接上 AC3(勝利
## 推進)/AC4(失敗回滾)。
##
## game-shell story-005:production 的注入由 [method SceneRouter.enter_battle]
## 負責(手動切場景,在 add_child 之前設定本欄位),不再停在預設 [code]null[/code]。
##
## [b]Timing contract:[/b] 與 [member terrain_path_override] 相同——必須在
## [method PackedScene.instantiate] 之後、[method Node.add_child] 之前設定,
## [method _ready] 只讀取一次。
var campaign_ledger_override: CampaignAffinityLedger = null

## campfire story-005:戰役第 2 場起由 [method SceneRouter.enter_battle] 注入的「確認牌組」
## (已解析的 [Card],依牌組順序)。【空陣列 = 未注入】,此時牌庫照舊讀序列表的固定牌表
## (教學場、第 1 場、非戰役路徑皆如此)。非空時取代固定牌表當作牌庫來源;
## 牌面文字仍讀當場關卡的 card_text 檔。
## Timing contract 同 [member terrain_path_override]:instantiate() 之後、add_child() 之前設定。
var confirmed_deck_override: Array[Card] = []

var _state: BattleState
## 開局時的我方單位 id(含之後倒下者),供戰敗文字枚舉(story-022)。
var _player_roster_ids: Array[int] = []
var _order: TurnOrder
var _controller: BattleController

## Owning instance of the affinity data pool for this battle (ADR-0002
## mechanism one — a general, non-Autoload object constructed once and
## injected by reference; the forbidden pattern
## `autoload_singleton_for_testable_data_layers` in
## [code]docs/registry/architecture.yaml[/code] is why this is a member here
## rather than a singleton). Story U-003 (合流自
## story-009-wiring.md) judged [BattleScreen] the appropriate holder in this
## vertical slice, since no campaign-level node exists above it yet — see
## that story's Implementation Notes #4 for the reasoning and its explicit
## caveat that this is a slice-level judgment call, not a permanent
## architectural home. Kept as a member (rather than a local in
## [method _ready]) purely so the ownership decision is visible at the class
## level; [member BattleController._card_play_session] holding an
## [AffinityPoolWritePort] that holds this instance would keep it alive even
## as a local; see [member _phi]'s doc comment for the one case in this file
## where a local WOULD be a bug (an unset [Callable]) — this is not that
## case, since a plain object reference (not a [Callable] bound to one) keeps
## its normal [RefCounted] refcount.
var _affinity_pool: AffinityDataPool

## Injected Φ provider for [member _controller]'s [code]phi_provider: Callable[/code]
## constructor argument. [b]MUST stay a member field — never a local variable
## in [method _ready].[/b] [method BattleController._compute_phi] re-checks
## [method Callable.is_valid] immediately before every single attack rather
## than caching the result, and a [Callable] bound to a [RefCounted] instance
## method does NOT keep that instance alive on its own (it does not increment
## the bound object's reference count) — see
## [code]docs/engine-reference/godot/modules/scripting-typing.md[/code]
## section 6 ("`Callable` 綁定 `RefCounted` 實例方法的生命週期") for the
## measured engine behavior. If this were a local, it would go out of scope
## the moment [method _ready] returns, [member _controller]'s bound
## [Callable] would silently go invalid, and Φ would silently degrade to a
## constant 0 forever — no error, no failing test, just wrong numbers on
## screen. Keeping the reference here is what keeps [AffinityPhiProvider]
## alive for [member _controller]'s entire lifetime.
var _phi: AffinityPhiProvider

## Last cell rendered into the preview by [method _refresh_view] — compared
## against [member _cursor_cell] in [method _update_cursor_visual] so a full
## [method _refresh_view] rebuild only happens on an actual cell change, not
## once per frame. See [method _update_cursor_visual] for the gating logic.
var _rendered_cursor_cell: Vector2i = Vector2i(-1, -1)

## Whether the cursor currently has a valid on-board position — false while
## mouse authority holds the pointer off the board (see
## [method _update_cursor_visual]). Distinct from [member _cursor_cell]
## staying at its last valid value: this flag is what lets the preview logic
## in [method _refresh_view] tell "cursor really is here" apart from "cursor
## is nowhere, this is just a stale coordinate".
var _cursor_active: bool = false

## Story 012 (格位資訊面板) — [method CursorStateHost.is_current_target_valid]
## captured ONCE per frame in [method _process] at [code]process_priority =
## 100[/code] (see that method's own comment block for why — ADR-0005 機制六
## ⑥'s "下游讀取方必須在 process_priority 100 讀" obligation applies to every
## reader of the arbitrated state, not only the pre-existing
## [member _pending_target_confirm_press] consumer). [method
## _update_tile_info_panel] reads ONLY this cached field, never
## [CursorStateHost] directly — that method also runs synchronously from
## several [method _input]-triggered [method _refresh_view] call sites, and
## the AC for this story is explicit that the validity read itself must never
## happen inside input handling.
var _tile_info_cursor_valid: bool = false

## Last [member _cursor_active] value rendered into the preview — the second
## half of the [member _rendered_cursor_cell] gating pair. See
## [method _update_cursor_visual].
var _rendered_cursor_active: bool = false

## Set once in [method _ready] if terrain or roster data failed to load.
## Checked at the top of [method _process] and [method _input] as a second
## guard even though both are also disabled there via [method
## Node.set_process] / [method Node.set_process_input] — see [method
## _fail_load].
var _load_failed: bool = false

## Pad-authority cursor cell — moved one tile per directional press, clamped
## to the board. Also doubles as the last-known cell under mouse authority
## (kept in sync by [method _update_cursor_visual]) so a device switch never
## has to guess a starting cell.
var _cursor_cell: Vector2i = Vector2i.ZERO

## Last mouse position seen in [method _input], in raw OS window-physical
## pixels — see the class doc comment (2026-09-04 correction) for why this is
## no longer base-canvas space. Converted to a board cell on demand via
## [method _window_pos_to_cell], never stored pre-converted, so there is
## exactly one call site for the [WorldLayout] transform. Starts at a value
## far outside any window's bounds so the cursor stays hidden under mouse
## authority until a real mouse-motion event has actually arrived — this
## stays true at every supported resolution because [method
## _window_pos_to_cell] maps it to a deeply negative board-local coordinate
## regardless of the current window's scale/offset (both bounded: scale >= 1,
## centering offset is at most a few hundred pixels — see [WorldLayout]).
var _last_mouse_window_pos: Vector2 = Vector2(-1000.0, -1000.0)

## Edge-detection state for [member _DIRECTION_VECTORS], keyed by action name.
## Needed because [method InputEvent.is_action_pressed] on a raw event does
## not by itself debounce a held gamepad stick — [InputEventJoypadMotion] is
## re-delivered every frame while the axis stays past the deadzone, and
## without this the cursor would race across the board instead of moving one
## tile per press. Tracked manually via [method Input.is_action_pressed]
## polling rather than [method Input.is_action_just_pressed] so the edge
## logic is self-contained and easy to verify by reading this file alone.
var _direction_was_pressed: Dictionary = {}

## Story U-013 — same edge-detection discipline as [member
## _direction_was_pressed] (see that field's own doc comment for why a raw
## event's [method InputEvent.is_action_pressed] is not enough by itself for
## a held gamepad stick), but a SEPARATE [Dictionary] for [method
## _handle_hand_navigation]'s S1 hand cursor. Kept distinct on purpose — the
## board cursor and the hand cursor are two independent debounce states, and
## sharing one tracker between them would let a held direction on one bleed
## into the other's edge detection.
var _hand_direction_was_pressed: Dictionary = {}

## U-020:鍵盤/手把剛移動過手牌焦點,滑鼠須累積位移過門檻才可奪回(見 [method _hover_hand_card])。
var _hand_kb_pad_locked: bool = false
## U-020:鎖定期間滑鼠累積位移(px)。
var _hand_mouse_accum_px: float = 0.0
## U-020:門檻來源(取 card_slot_threshold_px,不得另寫數字);測試可替換。
var _hand_reclaim_config: MouseReclaimThresholdConfig = MouseReclaimThresholdConfig.new()

## Story U-013 connective tissue — presentation-local mirror of "is [S1,
## [constant CardPlaySession.Step.SELECTING_CARD]] the step this screen most
## recently drove [BattleController]'s card-play session into", used ONLY to
## route [code]ui_left[/code]/[code]ui_right[/code]/[code]battle_confirm[/code]
## between [method HandBar.move_cursor]/[method _confirm_selected_card] and
## the pre-existing board move/attack path in [method _input].
##
## 🔴 [b]Deliberately NOT a full mirror of [enum CardPlaySession.Step][/b] —
## [BattleController] exposes [method BattleController.is_card_play_in_progress]
## (a bool) but no query for the session's EXACT step. Adding one (e.g.
## [code]card_play_step() -> CardPlaySession.Step[/code], mirroring [method
## BattleController.is_card_play_in_progress]'s own null-check-then-forward
## shape) would touch [code]src/gameplay/battle/battle_controller.gd[/code],
## which is outside this story's file lock ([code]battle_screen.gd[/code] +
## [code]board_view.gd[/code] only) — flagged to the coordinator, not added
## unilaterally.
##
## [b]Why this field tracks only ONE boundary, not the whole state
## machine[/b]: re-deriving [CardPlaySession]'s full SELECTING_TARGET /
## SELECTING_TARGET_B / CONFIRMING transition table here — in particular
## [method CardPlaySession.cancel]'s branch on the selected card's category —
## would be exactly this project's own registered failure pattern, the same
## formula implemented twice, agreeing only "today" (the same discipline
## [WorldLayout]/[HudLayout] already enforce elsewhere in this codebase:
## "呼叫端不得自行重刻"). This field is written ONLY from the return value of
## a call THIS screen itself just made ([method BattleController.open_hand] /
## [method BattleController.select_card] / [method BattleController.cancel]),
## never re-derived independently.
##
## ✅ [b]2026-09-22 (U-013 下半, CursorStateHost 整合) — 原本這裡登記的缺口已
## 關閉[/b]: cancelling out of target selection (S2 -> S1) now DOES flip this
## back to [code]true[/code] — see [method _handle_target_selection_cancel_transition],
## called from the [member _card_selecting_target] branch of [method _input]
## on every [code]battle_cancel[/code] press while target selection is
## active. The missing-accessor problem this paragraph used to describe is
## sidestepped, not solved: rather than adding
## [code]card_play_step() -> CardPlaySession.Step[/code] to
## [code]battle_controller.gd[/code] (still outside this story's file lock),
## [method _handle_target_selection_cancel_transition] infers the destination
## purely from [method BattleController.legal_targets]'s OWN return value
## immediately after the [method BattleController.cancel] call — empty means
## SELECTING_CARD (the only other place [method CardPlaySession.cancel] can
## land from SELECTING_TARGET), non-empty means SELECTING_TARGET (arrived from
## SELECTING_TARGET_B). This holds specifically because [method
## CardPlaySession.cancel]'s SELECTING_TARGET/SELECTING_TARGET_B branches never
## transition to CONFIRMING (only the reverse direction does) — read from that
## method's own code, not re-derived independently.
##
## 🔴 [b]A DIFFERENT, still-open gap this story's own scope does not close[/b]:
## cancelling OUT of CONFIRMING (S3) back into SELECTING_TARGET_B/
## SELECTING_TARGET does not re-register [constant CursorTypes.SurfaceType.BOARD_TILE]
## or restore [member _card_selecting_target] — see [method
## _after_target_selection_advanced]'s doc comment. S3 has no built UI yet
## (U-014), so this path is not reachable through anything this story wires
## end to end; recorded here so it is not silently inherited once S3 lands.
var _card_selecting_from_hand: bool = false

## Story U-013 — mirrors [member _card_selecting_from_hand]'s own "ONE
## boundary, written only from this screen's own return values" discipline
## (see that field's doc comment), applied to the SELECTING_TARGET /
## SELECTING_TARGET_B boundary instead of SELECTING_CARD. True from a
## successful [method BattleController.select_card] call (S1 -> S2/S2p) until
## either a successful [method BattleController.select_target] / [method
## BattleController.select_second_target] call moves the session past target
## selection into CONFIRMING ([method _after_target_selection_advanced]), or
## [method BattleController.cancel] returns it all the way to SELECTING_CARD
## ([method _handle_target_selection_cancel_transition]). Also gates whether
## [constant CursorTypes.SurfaceType.BOARD_TILE] is currently registered on
## [code]CursorStateHost[/code] — the two are set/cleared together at every
## call site, never independently.
var _card_selecting_target: bool = false

## Story U-014 (S3 確認面板) — presentation-local mirror of "is CONFIRMING
## (S3) the step this screen most recently drove [CardPlaySession] into".
## Gates the [method _input] branch that dispatches
## [code]battle_confirm[/code]/[code]battle_cancel[/code] to the S3 confirm
## panel instead of the S2/S2q target-selection branch.
##
## 🔴 2026-09-24 manager ruling ("消除重複") — this field is now the ONLY
## piece of S3 state this screen still keeps a local copy of. It could not be
## replaced by a direct [method BattleController.selected_card] read the way
## [member _card_confirm_card]/[member _card_confirm_target_a]/[member
## _card_confirm_target_b] were (see this file's own git history for those —
## removed in this same ruling): [code]selected_card() != null[/code] is true
## from [constant CardPlaySession.Step.SELECTING_TARGET] onward, not only at
## CONFIRMING, so it cannot distinguish "still picking a target" from "ready
## to confirm" the way this flag's OWN name requires. This flag is still
## written ONLY from this screen's own successful call return values (never
## re-derived from [CardPlaySession]'s transition table) — same discipline
## [member _card_selecting_from_hand]/[member _card_selecting_target] already
## establish for the other two S3-adjacent booleans.
var _card_confirming: bool = false

## Story U-014 (AC-U11) — deferred confirm-press flag, same shape as [member
## _pending_target_confirm_press] (see that field's own doc comment for the
## general pattern this mirrors): a [code]battle_confirm[/code] press while
## [member _card_confirming] is true is captured here, never acted on inside
## [method _input], so that N input events dispatched within the SAME frame
## (e.g. keyboard Enter AND gamepad A, AC-U11's literal scenario) collapse
## into exactly one [method BattleController.confirm] call in [method _process]
## — see [method _apply_pending_card_confirm]'s own doc comment for why acting
## synchronously inside [method _input] would misroute a same-frame second
## event once the first one already closes the session (is_card_play_in_progress()
## flips to false mid-frame, which would otherwise route straight into the
## board's own move/attack click path).
var _card_confirm_pending_press: bool = false

## Story U-014 — card-id -> flavor-text lookup, captured from the [CardText]
## table this screen's own [method _ready] already parses via [method
## CardText.flavor_texts_from_text] (see [constant CARD_TEXT_PATH]'s own doc
## comment: before this story, that parsed result was read once purely to
## prove the table loads cleanly, then discarded — "no screen in this slice
## consumes flavor text yet"). This story is the first consumer.
var _card_flavor_texts: Dictionary[String, String] = {}
## story-029:id -> 牌名(card_name 欄;可為空 = 不顯示標題列)。與 [member _card_flavor_texts] 同源同時載入。
var _card_names: Dictionary[String, String] = {}

## Story U-014 — injectable seam for the confirm panel's 丙類「好感度數值
## (現值 → 打完後)」欄位(`skill-card-play.md` UX-13:`combat_strength_read`
## 在 src/ 尚無實作)。Signature: [code]func(target_a_id: int, target_b_id: int)
## -> Dictionary[/code],預期回傳 [code]{"available": bool, "current": int,
## "projected": int}[/code]。🔴 [b]2026-09-24 管理者裁決「維持留白＋提示」
## ——本 story 刻意不注入任何真正的 Callable[/b],未設定(預設值)是唯一今天
## 存在的狀態,與本專案既有「未設 Callable = 安全預設」慣例相同(見
## [member _phi_provider]/[member _decide]/
## [member _authoritative_write_in_progress_check] 各自的 doc comment)——
## 這剛好也是今天唯一站得住腳的真實答案,因為沒有任何呼叫端能算出真值。
## 日後若要接上 S-007 的 `combat_strength_read`,只需要在這裡注入一個真正的
## Callable,本 story 的其餘程式碼不必變動。
var card_confirm_strength_provider: Callable = Callable()

## Story U-013 (ADR-0005 機制六②) — a pending "move CursorStateHost's target"
## request queued synchronously from [method _input] (jump keys) or this
## screen's own state-transition helpers (entering/re-entering target
## selection), consumed by [_TargetRetargetActor]'s own [method Node._process]
## at [code]process_priority = -60[/code] — the architecture-mandated open
## interval strictly between -100 and -25 (ADR-0005 R5-2; see
## [_TargetRetargetActor]'s own doc comment for why -60 specifically and why
## this cannot simply run inside THIS node's own [method _process]).
## [member _target_jump_forward] is only meaningful while this is
## [code]true[/code].
var _target_jump_requested: bool = false
var _target_jump_forward: bool = true

## Story U-013 (ADR-0005 機制六⑥) — a pending "read CursorStateHost's
## arbitrated state and, if valid, select the unit under the cursor" request,
## queued synchronously from a [code]battle_confirm[/code] press in
## [method _input] while [member _card_selecting_target] is true, consumed by
## [method _process] — see this story's Implementation Note #1 (quoted
## verbatim in that method's own comment) for why the actual read of
## [method CursorStateHost.get_current_target] /
## [method CursorStateHost.is_current_target_valid] must happen there and
## never in [method _input] itself.
var _pending_target_confirm_press: bool = false

## Story U-013 — dedicated child [Node] for ADR-0005 機制六② (see
## [_TargetRetargetActor]'s own doc comment for why this cannot be folded
## onto this screen's own [method _process]). Built once in [method _ready],
## never reassigned.
var _target_retarget_actor: Node

## story-018-enemy-phase-stepped-playback.md AC-E3 — QA/test-only diagnostic
## surface, mirroring this project's existing `diagnostic_*` convention (e.g.
## [method MouseReclaimPolicy.diagnostic_seed_position]); no gameplay code
## reads this. Counts [method _process] calls observed while [method
## BattleController.phase] is [constant BattleController.Phase.ENEMY_ACTING],
## reset to 0 at the start of every [method _end_faction_phase_pressed] call
## that actually proceeds past its phase guard. A real, engine-driven proxy
## for "did the enemy phase actually span more than one frame", since no
## other externally-observable signal answers that question directly.
var _diagnostic_enemy_acting_process_frame_count: int = 0

## See [member _diagnostic_enemy_acting_process_frame_count].
func diagnostic_enemy_acting_process_frame_count() -> int:
	return _diagnostic_enemy_acting_process_frame_count

## story-018-enemy-phase-stepped-playback.md AC-E4 — QA/test-only diagnostic
## surface, same convention as [member _diagnostic_enemy_acting_process_frame_count].
## Counts calls to [method BattleController.step_enemy_phase] made by [method
## _end_faction_phase_pressed], reset alongside the frame counter above.
## [b]Why this exists rather than reading [method
## TurnOrder.units_with_flags_remaining]'s size as a proxy[/b]: that count
## conflates "visited" with "done" — a unit that spends only one of its two
## flags in a single [method BattleController._process_enemy_unit] call stays
## in that list (it is not yet done), so the list's size does not shrink by
## one per call the way a naive reading would assume. This counter measures
## the thing AC-E4's re-entrancy tests actually need — how many times this
## screen invoked [method BattleController.step_enemy_phase] — without that
## ambiguity.
var _diagnostic_step_enemy_phase_call_count: int = 0

## See [member _diagnostic_step_enemy_phase_call_count].
func diagnostic_step_enemy_phase_call_count() -> int:
	return _diagnostic_step_enemy_phase_call_count


## story-u015-forced-discard.md, Implementation Note 2 ("拒絕須可觀測") —
## QA/test-only diagnostic surface, same convention as [member
## _diagnostic_enemy_acting_process_frame_count]. Counts every
## [code]battle_cancel[/code] press this screen has specifically intercepted
## and swallowed while [method BattleController.has_pending_discard] was
## true — distinct from [HandBar]'s persistent [constant
## HandBar.TEXT_FORCED_DISCARD] caption (which is visible the whole time S4 is
## active, regardless of whether cancel was ever pressed): this counter proves
## the REJECTION BRANCH specifically executed for a given press, not merely
## that "nothing happened because no other branch matched".
var _diagnostic_forced_discard_cancel_rejected_count: int = 0

## See [member _diagnostic_forced_discard_cancel_rejected_count].
func diagnostic_forced_discard_cancel_rejected_count() -> int:
	return _diagnostic_forced_discard_cancel_rejected_count

## story-u016-unbind-end-phase-and-hint-bar.md (AC-M16) — QA/test-only
## diagnostic surface, same convention as
## [member _diagnostic_forced_discard_cancel_rejected_count]. Records the
## most recent [signal BattleMenu.open_rejected] this screen observed (see
## [method _on_battle_menu_open_rejected]), proving the rejection path
## (forced discard / authoritative write) actually reaches this screen —
## 🔴 NOT a claim that the message is displayed anywhere on screen; see this
## story's task report for that disclosed gap.
var _diagnostic_last_menu_rejection_result: BattleMenu.OpenResult = BattleMenu.OpenResult.OPENED
var _diagnostic_last_menu_rejection_message: String = ""


## See [member _diagnostic_last_menu_rejection_result].
func diagnostic_last_menu_rejection_result() -> BattleMenu.OpenResult:
	return _diagnostic_last_menu_rejection_result

## See [member _diagnostic_last_menu_rejection_message].
func diagnostic_last_menu_rejection_message() -> String:
	return _diagnostic_last_menu_rejection_message

## story-003 下一輪接線(戰役序列表驅動開局路徑)—— QA/test-only diagnostic
## surface, same convention as [member _diagnostic_last_menu_rejection_result].
## Captures the FOUR resolved data paths [method _ready] actually used this
## battle, AFTER applying the override -> campaign-sequence-row -> constant
## fallback chain documented on [member terrain_path_override] — keyed
## [code]"terrain"[/code] / [code]"roster"[/code] / [code]"affinity"[/code] /
## [code]"cards"[/code] / [code]"card_text"[/code]. Lets a test assert exactly which path won the
## resolution without re-deriving the chain itself. No gameplay code reads
## this.
var _diagnostic_resolved_data_paths: Dictionary = {}

## See [member _diagnostic_resolved_data_paths].
func diagnostic_resolved_data_paths() -> Dictionary:
	return _diagnostic_resolved_data_paths

## Story-002(`production/epics/game-shell/story-002-minimal-settings-screen.md`
## AC2/AC3)— 效果猜測標記(Effect-Guess Marker,EGM)是否對本場戰鬥生效,在
## [method _ready] 讀取 [GameSettings] 恰好一次並快取於此,整場戰鬥不再重讀 ——
## 這就是 `design/quick-specs/battle-hud-prediction-marker.md`「不支援戰鬥中途
## 熱切換」的落地點:戰鬥開始後玩家即使在設定畫面改變開關,也不會影響這裡已經
## 快取的值(AC3)。
##
## 🔴 本欄位目前只是忠實快取開關值,供 [method is_egm_enabled_for_this_battle]
## 與 [BattleMenu] 的 AC8 唯讀顯示讀取;EGM 猜測選擇器本身(規格第 2 節步驟 1~7
## 的完整互動流程,包含 [EffectGuessTracker] 的實際接線)不在本 story 範圍內,
## 是尚待派工的未來故事 —— 本欄位是那個未來接線唯一需要的落地點,不預先假設
## 它會怎麼被消費。
var _egm_enabled_for_this_battle: bool = false

## story-009:本場戰鬥是否隱藏好感度顯示(棋盤連線、關係圖、傷害拆解 Φ 列)。
## 同 EGM,只在 _ready() 讀一次。🔴 只影響顯示;好感度照常計算,結算不變。
var _hide_affinity_display_for_this_battle: bool = false

## 本場戰鬥「隱藏好感度顯示」的快取值(唯讀診斷)。
func is_hide_affinity_display_for_this_battle() -> bool:
	return _hide_affinity_display_for_this_battle

## 本場戰鬥的 EGM 開關快取值。見 [member _egm_enabled_for_this_battle] 的 doc
## comment。
func is_egm_enabled_for_this_battle() -> bool:
	return _egm_enabled_for_this_battle


# ---- battle-hud story-002:效果猜測標記(EGM)選擇器 ---------------------------
# 規格:design/quick-specs/battle-hud-prediction-marker.md 第 2/4/6 節。
# EGM 開關【只】讀 [method is_egm_enabled_for_this_battle] 背後那份快取;本 story
# 沒有、也不得有任何暫代開關(2026-10-27 管理者核准的加註:AC13 由設定畫面滿足)。

const TEXT_GUESS_OPTION_POSITIVE: StringName = &"battle.hud.guess_option_positive"
const TEXT_GUESS_OPTION_NEGATIVE: StringName = &"battle.hud.guess_option_negative"
const TEXT_GUESS_OPTION_NEUTRAL: StringName = &"battle.hud.guess_option_neutral"
const TEXT_GUESS_OPTION_MARKED_FORMAT: StringName = &"battle.hud.guess_option_marked_format"
const TEXT_GUESS_DIRECTION_POSITIVE: StringName = &"battle.hud.guess_direction_positive"
const TEXT_GUESS_DIRECTION_NEGATIVE: StringName = &"battle.hud.guess_direction_negative"
const TEXT_GUESS_DIRECTION_NEUTRAL: StringName = &"battle.hud.guess_direction_neutral"
const TEXT_GUESS_MATCH: StringName = &"battle.hud.guess_match"
const TEXT_GUESS_MISMATCH: StringName = &"battle.hud.guess_mismatch"
const TEXT_GUESS_RESULT_FORMAT: StringName = &"battle.hud.guess_result_format"

## 游標所在格相對於 EGM 的三種狀態。刻意不含序數 0(見 coding-standards 對
## enum 回傳值的紀律)。
enum GuessCellState {
	OFF = 1,      ## EGM 關閉,或這格不適用(非候選格、棋子自己腳下、已跳過)
	PENDING = 2,  ## 尚未猜測:預覽文字隱藏,選擇器顯示
	LOCKED = 3,   ## 已鎖定:預覽 + 符合/不符合,選擇器唯讀(不顯示)
}

## 本場的猜測追蹤器。EGM 關閉時為 null —— 此時本檔所有 EGM 路徑一律短路,
## 行為與 EGM 不存在時逐字相同(AC1)。
var _guess_tracker: EffectGuessTracker = null

## 選擇器目前高亮的選項([enum EffectGuessTracker.EffectDirection] 的值,或
## [constant EffectGuessTracker.NO_GUESS] = 初始狀態/尚未動過)。每換一格就重置。
var _guess_choice: int = EffectGuessTracker.NO_GUESS
var _guess_choice_cell: Vector2i = Vector2i(-1, -1)

## 本次選取過程中「跳過」的格子(AC12):未猜測就送出移動確認。跳過的格子預覽
## 比照 EGM 關閉時立即顯示,不得因跳過而繼續隱藏。
var _guess_skipped: Dictionary[Vector2i, bool] = {}

## true 時 selection_cleared 不去取消追蹤器 —— [method _click_tile_with_egm] 在
## click_tile() 回傳【之後】才決定要 confirm_move() 還是 cancel,因為移動成功時
## 控制器可能已先發出 selection_cleared,若在那一刻取消,鎖定的猜測會在計分前被丟掉。
var _guess_suppress_cancel: bool = false

## 滑鼠用的三顆選擇按鈕(正/負/無),EGM 開啟時才建立。FOCUS_NONE:鍵盤/手把走
## battle_guess_cycle + battle_confirm,不走 Control 焦點導覽(避免與游標系統搶焦點)。
var _guess_buttons: Dictionary[int, Button] = {}

## 唯讀診斷:選擇器目前是否顯示(headless 測試用)。
func diagnostic_guess_selector_visible() -> bool:
	for btn: Button in _guess_buttons.values():
		if btn.visible:
			return true
	return false

## 唯讀診斷:選擇器目前高亮的選項,見 [member _guess_choice]。
func diagnostic_guess_choice() -> int:
	return _guess_choice

## 唯讀診斷:本場的追蹤器(EGM 關閉時為 null)。測試用於讀取鎖定/計分狀態。
func diagnostic_guess_tracker() -> EffectGuessTracker:
	return _guess_tracker

## 目前游標所在格的 EGM 狀態。純讀取,無副作用。
func _guess_cell_state(selected: int) -> GuessCellState:
	if _guess_tracker == null or selected == -1 or not _cursor_active:
		return GuessCellState.OFF
	if not _is_move_preview_cell(selected):
		return GuessCellState.OFF
	# 棋子自己腳下:delta 恆為 0,沒有可猜的東西。
	if _cursor_cell == _state.position_of(selected):
		return GuessCellState.OFF
	if _guess_tracker.has_locked_guess(_cursor_cell):
		return GuessCellState.LOCKED
	if _guess_skipped.has(_cursor_cell):
		return GuessCellState.OFF
	return GuessCellState.PENDING


## 好感度 delta = 預覽值 - 現值(規格第 3 節)。與 [method _refresh_view] 預覽文字
## 用同一組 AffinityRules 呼叫,不另行推導。
func _guess_delta_for_cell(unit_id: int, cell: Vector2i) -> int:
	var positions: Dictionary[int, Vector2i] = _phi.positions()
	var links: Array[AffinityLink] = _phi.links()
	var hypo: Dictionary[int, Vector2i] = _phi.positions_with(unit_id, cell)
	return AffinityRules.bonus_for_at(unit_id, cell, hypo, links, _state.affinity_tuning, _phi.wear_callable()) \
		- AffinityRules.bonus_for(unit_id, positions, links, _state.affinity_tuning, _phi.wear_callable())


static func _guess_direction_text_key(direction: int) -> StringName:
	match direction:
		EffectGuessTracker.EffectDirection.POSITIVE:
			return TEXT_GUESS_DIRECTION_POSITIVE
		EffectGuessTracker.EffectDirection.NEGATIVE:
			return TEXT_GUESS_DIRECTION_NEGATIVE
		_:
			return TEXT_GUESS_DIRECTION_NEUTRAL


static func _guess_option_text_key(direction: int) -> StringName:
	match direction:
		EffectGuessTracker.EffectDirection.POSITIVE:
			return TEXT_GUESS_OPTION_POSITIVE
		EffectGuessTracker.EffectDirection.NEGATIVE:
			return TEXT_GUESS_OPTION_NEGATIVE
		_:
			return TEXT_GUESS_OPTION_NEUTRAL


## 已鎖定格的唯讀文字:預覽 + 猜測 + 符合/不符合。AC10:不符合除顏色外另有
## 圖形(✕)與文字(「不符合」),本函式輸出的字串本身就帶差異,不依賴顏色。
static func format_guess_result(preview_text: String, guess: int, delta: int) -> String:
	var actual: int = EffectGuessTracker.classify_delta(delta)
	var verdict_key: StringName = TEXT_GUESS_MATCH if guess == actual else TEXT_GUESS_MISMATCH
	return Loc.localize(TEXT_GUESS_RESULT_FORMAT) % [
		preview_text,
		Loc.localize(_guess_direction_text_key(guess)),
		Loc.localize(verdict_key),
	]


func _build_guess_selector() -> void:
	var layer: Node = $UILayer
	var directions: Array[int] = [
		EffectGuessTracker.EffectDirection.POSITIVE,
		EffectGuessTracker.EffectDirection.NEGATIVE,
		EffectGuessTracker.EffectDirection.NEUTRAL,
	]
	for direction: int in directions:
		var btn: Button = Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.visible = false
		btn.pressed.connect(_on_guess_button_pressed.bind(direction))
		layer.add_child(btn)
		_guess_buttons[direction] = btn


## 依目前狀態更新選擇器按鈕。位置取 InfoLabel 目前(已被 HudLayoutScaler 縮放過)
## 的矩形、靠右排成一列,因此不新增任何 HudLayout 規格。
func _update_guess_selector_ui(pending: bool) -> void:
	for direction: int in _guess_buttons:
		var btn: Button = _guess_buttons[direction]
		btn.visible = pending
		if not pending:
			continue
		var text: String = Loc.localize(_guess_option_text_key(direction))
		if direction == _guess_choice:
			text = Loc.localize(TEXT_GUESS_OPTION_MARKED_FORMAT) % text
		btn.text = text
		btn.add_theme_font_override(&"font", _info_label.get_theme_font(&"font"))
		btn.add_theme_font_size_override(&"font_size", _info_label.get_theme_font_size(&"font_size"))
	if not pending:
		return
	var rect: Rect2 = _info_label.get_global_rect()
	var width: float = rect.size.x / 3.0
	var index: int = 0
	for direction: int in _guess_buttons:
		var btn: Button = _guess_buttons[direction]
		btn.position = Vector2(rect.position.x + width * index, rect.position.y)
		btn.size = Vector2(width, rect.size.y)
		index += 1


func _guess_mouse_over_selector(window_pos: Vector2) -> bool:
	for btn: Button in _guess_buttons.values():
		if btn.visible and btn.get_global_rect().has_point(window_pos):
			return true
	return false


## 鎖定一次猜測並同一瞬間揭曉(AC4):record_guess() 之後立刻重畫,
## [method _refresh_view] 看到該格已鎖定就顯示真實預覽值並讓選擇器轉為唯讀。
## 沒有任何其他路徑會在鎖定前顯示真實數值。
func _lock_guess(direction: int) -> void:
	if _guess_cell_state(_controller.selected_unit()) != GuessCellState.PENDING:
		return
	_guess_tracker.record_guess(_cursor_cell, direction as EffectGuessTracker.EffectDirection)
	_refresh_view()


func _on_guess_button_pressed(direction: int) -> void:
	_guess_choice = direction
	_lock_guess(direction)


## battle_guess_cycle:循環 正→負→無→正…(初始狀態無高亮,第一下到「正」)。
func _handle_guess_cycle() -> void:
	if _guess_cell_state(_controller.selected_unit()) != GuessCellState.PENDING:
		return
	match _guess_choice:
		EffectGuessTracker.EffectDirection.POSITIVE:
			_guess_choice = EffectGuessTracker.EffectDirection.NEGATIVE
		EffectGuessTracker.EffectDirection.NEGATIVE:
			_guess_choice = EffectGuessTracker.EffectDirection.NEUTRAL
		_:
			_guess_choice = EffectGuessTracker.EffectDirection.POSITIVE
	_refresh_view()


## battle_confirm 在選擇器上的語意。回傳 true = 這次按鍵被選擇器消耗(鎖定了
## 一次猜測),呼叫端不得再當成移動確認;false = 不適用或「跳過」,呼叫端照常
## 走移動確認。跳過:選擇器仍為初始狀態(沒高亮任何選項)就直接確認(AC12)。
func _handle_guess_confirm() -> bool:
	if _guess_cell_state(_controller.selected_unit()) != GuessCellState.PENDING:
		return false
	if _guess_choice != EffectGuessTracker.NO_GUESS:
		_lock_guess(_guess_choice)
		return true
	_guess_skipped[_cursor_cell] = true
	return false


## [method BattleController.click_tile] 的 EGM 包裝(滑鼠與 battle_confirm 共用)。
## EGM 關閉時直接轉呼叫,不做任何事。
func _click_tile_with_egm(cell: Vector2i) -> Dictionary:
	if _guess_tracker == null:
		return _controller.click_tile(cell)
	var selected: int = _controller.selected_unit()
	var delta: int = 0
	if selected != -1 and cell != _state.position_of(selected):
		delta = _guess_delta_for_cell(selected, cell)
		# 滑鼠點一個尚未猜測的格子 = 跳過(與 battle_confirm 的跳過同語意)。
		if not _guess_tracker.has_locked_guess(cell):
			_guess_skipped[cell] = true
	_guess_suppress_cancel = true
	var result: Dictionary = _controller.click_tile(cell)
	_guess_suppress_cancel = false
	if result.get("action", &"none") == &"moved":
		# 計分:該格有鎖定猜測才計入(AC7),否則 confirm_move 只清狀態。
		_guess_tracker.confirm_move(cell, delta)
		_update_consistency_counter()
		_guess_skipped.clear()
	elif _controller.selected_unit() == -1:
		_guess_tracker.cancel_move_selection()
		_guess_skipped.clear()
	return result


# ---- relation-minimap story-001:關係圖迷你地圖 ---------------------------------
const TEXT_RELATION_MAP_TOGGLE: StringName = &"battle.hud.relation_map_toggle"

## 關係圖面板與常駐開關按鈕(滑鼠用)。預設關閉。唯讀顯示,不持有好感度。
var _relation_minimap: RelationMinimap = null
var _relation_minimap_window_size: Vector2i = Vector2i.ZERO

func diagnostic_relation_detail_rows() -> Array[Dictionary]:
	if _relation_minimap == null:
		return []
	return _relation_minimap.diagnostic_detail_rows()

var _relation_toggle_button: Button = null

## 唯讀診斷:面板目前是否開著。
func diagnostic_relation_minimap_visible() -> bool:
	return _relation_minimap != null and _relation_minimap.visible

## 唯讀診斷:面板上畫出的線與其狀態(與棋盤連線同一份 line_statuses)。
func diagnostic_relation_minimap_lines() -> Array[Dictionary]:
	if _relation_minimap == null:
		return []
	return _relation_minimap.diagnostic_lines()

func _build_relation_minimap() -> void:
	_relation_minimap = RelationMinimap.new()
	_relation_minimap.name = "RelationMinimap"
	_relation_minimap.configure(HudLayoutScaler.HUD_FONT, HudLayout.GLYPH_PX)
	$UILayer.add_child(_relation_minimap)
	_relation_toggle_button = Button.new()
	_relation_toggle_button.name = "RelationMinimapToggle"
	_relation_toggle_button.focus_mode = Control.FOCUS_NONE
	_relation_toggle_button.text = Loc.localize(TEXT_RELATION_MAP_TOGGLE)
	_relation_toggle_button.add_theme_font_override(&"font", HudLayoutScaler.HUD_FONT)
	_relation_toggle_button.pressed.connect(_toggle_relation_minimap)
	# story-009:隱藏好感度顯示開啟時,開關按鈕隱藏、鍵盤/手把/按鈕的開啟一律無效。
	_relation_toggle_button.visible = not _hide_affinity_display_for_this_battle
	$UILayer.add_child(_relation_toggle_button)

## 可開條件 —— 管理者 2026-10-28 裁決,選項逐字:
## 「我方階段隨時可開,出牌時也不收起;敵方回合自動收(推薦)」。
## 被跳過的兩項:「維持規格(現在的做法)」、「任何時候都可開,包含敵方回合」。
## 🔴 與 design/ux/relation-minimap.md 第 2 節原文的差異:原文寫「敵方階段、戰鬥選單、
## 手牌開啟中、強制回應覆蓋層不可開啟」;本裁決只保留「敵方回合不可開」,
## 手牌/出牌/棄牌/攻擊確認/戰鬥選單期間 phase() 仍是 PLAYER_INPUT(Phase 只有
## PLAYER_INPUT / ENEMY_ACTING / FINISHED 三值),故一律可開、也不自動收起。
## 關閉永遠允許。
## 該鍵判斷已移到那兩個分支之前,故兩種情況鍵盤/手把皆可切換。
func _relation_minimap_can_open() -> bool:
	return _controller.phase() == BattleController.Phase.PLAYER_INPUT

func _toggle_relation_minimap() -> void:
	if _relation_minimap == null or _load_failed or _hide_affinity_display_for_this_battle:
		return
	if _relation_minimap.visible:
		_relation_minimap.set_open(false)
	elif _relation_minimap_can_open():
		_relation_minimap.set_open(true)

## 與棋盤連線同一個觸發點呼叫,吃同一份 [param line_statuses](單一來源)。
func _update_relation_minimap(line_statuses: Array[AffinityLineStatus], positions: Dictionary[int, Vector2i]) -> void:
	if _relation_minimap == null:
		return
	# 管理者 2026-10-28 裁決:敵方回合開始(或戰鬥結束)時自動收起,不留半開殘留。
	if _relation_minimap.visible and not _relation_minimap_can_open():
		_relation_minimap.set_open(false)
	var alive: Array[int] = []
	for id: int in positions.keys():
		alive.append(id)
	_relation_minimap.set_lines(line_statuses, alive)
	_relation_line_statuses = line_statuses
	_relation_minimap.set_detail_rows(_relation_detail_rows())
	_place_relation_minimap()

## 關係圖詳情列的「目前效果」方向詞鍵(UX 2026-11-19 第二節:方向,不是數字)。
const TEXT_EFFECT_POS: StringName = &"battle.relation.effect.pos"
const TEXT_EFFECT_NEG: StringName = &"battle.relation.effect.neg"
const TEXT_EFFECT_NONE: StringName = &"battle.relation.effect.none"

## 最近一次 [method _update_relation_minimap] 收到的連線狀態(與棋盤連線同一份,單一來源)。
var _relation_line_statuses: Array[AffinityLineStatus] = []

## 一組的「目前效果」詞:冷淡(三態 NONE)沒有效果概念 → "";否則取該組連線狀態
## ([enum AffinityLineStatus.State],與棋盤線/關係圖線同一份判定):POSITIVE=加成、NEGATIVE=懲罰,
## NEUTRAL 或沒有連線(站位不到/效果 0)=「無」。不在此另寫規則。
func _relation_effect_word(a_id: int, b_id: int, state: int) -> String:
	if state == AffinityRelation.RelationState.NONE:
		return ""
	for s: AffinityLineStatus in _relation_line_statuses:
		if (s.unit_id == a_id and s.partner_id == b_id) or (s.unit_id == b_id and s.partner_id == a_id):
			match s.state:
				AffinityLineStatus.State.POSITIVE:
					return Loc.localize(TEXT_EFFECT_POS)
				AffinityLineStatus.State.NEGATIVE:
					return Loc.localize(TEXT_EFFECT_NEG)
				_:
					return Loc.localize(TEXT_EFFECT_NONE)
	return Loc.localize(TEXT_EFFECT_NONE)


## story-021 UX AC-11/AC-13 —— 關係圖詳情區的每一列 {kind, text}:場上存活我方每一組(皆經
## [method relation_state_between] = state_of,冷淡也列)+ 騎牆者一列(有效與否讀 [method BattleState.straddle_is_valid],
## 失效時另列非冷淡的那幾位)。不快取、不自判。隱藏好感度的戰鬥一律空。
func _relation_detail_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if _state == null or _hide_affinity_display_for_this_battle:
		return rows
	var players: Array[Unit] = []
	for u: Unit in _state.units_of(Unit.Faction.PLAYER):
		if u.id >= 1 and u.id <= 5:
			players.append(u)
	for i: int in range(players.size()):
		for j: int in range(i + 1, players.size()):
			var state: int = relation_state_between(players[i].id, players[j].id)
			var word_key: StringName = RelationBadge.text_key_for_state(state)
			if word_key == &"":
				continue
			rows.append({
				"kind": RelationBadge.kind_for_state(state),
				"text": Loc.localize(&"battle.card_hand.pair_names_format") % [
					unit_display_name(players[i]), unit_display_name(players[j])
				] + " " + Loc.localize(word_key),
				"a": players[i].id, "b": players[j].id, "state": state,
				"effect": _relation_effect_word(players[i].id, players[j].id, state),
			})
	for u: Unit in players:
		if not u.lone_guard:
			continue
		var valid: bool = _state.straddle_is_valid(u)
		var text: String = Loc.localize(&"battle.relation.straddle.line_format") % Loc.localize(
			&"battle.relation.straddle.on" if valid else &"battle.relation.straddle.off"
		)
		if not valid:
			for other: Unit in players:
				if other.id != u.id and relation_state_between(u.id, other.id) != AffinityRelation.RelationState.NONE:
					text += " " + unit_display_name(other)
		rows.append({
			"kind": RelationBadge.Kind.STRADDLE_ON if valid else RelationBadge.Kind.STRADDLE_OFF,
			"text": text, "a": u.id, "b": -1, "state": -1,
		})
	return rows

func _apply_relation_minimap_layout(window_size: Vector2i) -> void:
	if _relation_minimap == null:
		return
	_relation_minimap_window_size = window_size
	var fpx: int = HudLayout.font_size(window_size)
	_relation_minimap.configure(HudLayoutScaler.HUD_FONT, fpx, WorldLayout.compute_scale(window_size))
	_relation_minimap.set_detail_font_size(HudLayout.small_font_size(window_size))
	# 詳情區額外高度由關係圖自己算(story-021);基準高度仍來自 HudLayout。
	_place_relation_minimap()
	var trect: Rect2 = HudLayout.relation_minimap_toggle_rect(window_size)
	# 先換字級再設尺寸(理由同 _apply_hud_action_buttons_layout)。
	_relation_toggle_button.add_theme_font_size_override(&"font_size", HudLayout.small_font_size(window_size))
	_relation_toggle_button.update_minimum_size()
	_relation_toggle_button.position = trect.position
	_relation_toggle_button.size = trect.size

func _mouse_over_relation_toggle(window_pos: Vector2) -> bool:
	return _relation_toggle_button != null and _relation_toggle_button.is_visible_in_tree() and _relation_toggle_button.get_global_rect().has_point(window_pos)


# ---- 2026-10-28 管理者試玩回饋第 4 點:全程只用滑鼠 -------------------------------
# 選項逐字:「全程應該要可以只用滑鼠完成遊玩,不需要用到鍵盤」。
# 做法:(1) 底部說明列右端加「手牌」「選單」兩顆按鈕,走與 C/M 鍵同一個處理函式;
# (2) 右鍵 = battle_cancel;(3) 出牌、棄牌、選目標、兩個確認框期間的左鍵,
# 換算成與鍵盤 battle_confirm 相同的動作,經 [method _dispatch_mouse_action] 送進
# [method _input] 的同一條分派路徑 —— 不另寫一套平行的狀態轉移。
const TEXT_HAND_BUTTON: StringName = &"battle.hud.hand_button"
const TEXT_MENU_BUTTON: StringName = &"battle.hud.menu_button"

var _hand_button: Button = null
var _menu_button: Button = null
## story-053:滑鼠「結束角色行動」按鈕(與 Q / Back 走同一個 [method _perform_end_unit_turn])。
var _end_action_button: Button = null

const TEXT_END_ACTION_BUTTON: StringName = &"battle.hud.end_action_button"
const TEXT_END_ACTION_NO_SELECTION: StringName = &"battle.hud.end_action_reason.no_selection"
const TEXT_REASON_NOT_PLAYER_TURN: StringName = &"battle.menu.reason_not_player_turn"
const TEXT_REASON_CARD_PLAY: StringName = &"battle.menu.reason_card_play_in_progress"
const TEXT_REASON_FORCED_DISCARD: StringName = &"battle.menu.rejection_forced_discard"
## 禁用態外框寬(啟用為 [constant HUD_BUTTON_BORDER_WIDTH] = 2)。
const HUD_BUTTON_DISABLED_BORDER_WIDTH: int = 1
## 禁用態(2026-11-16 管理者裁決:字變灰 + 底色拿掉變空心 + 框變細,不加叉叉)。
## 全為不透明/透明底的樣式色,不用 modulate;外框與字色是啟用色降明度(同色相,不另定色系)。
const HUD_BUTTON_DISABLED_BG_COLOR: Color = Color(0.0, 0.0, 0.0, 0.0)
const HUD_BUTTON_DISABLED_BORDER_COLOR: Color = Color(0.5, 0.54, 0.6, 1.0)
const HUD_BUTTON_DISABLED_FONT_COLOR: Color = Color(0.5, 0.54, 0.6, 1.0)


func _build_hud_action_buttons() -> void:
	_hand_button = _make_hud_action_button("HandButton", TEXT_HAND_BUTTON, _handle_open_hand_pressed)
	_menu_button = _make_hud_action_button("MenuButton", TEXT_MENU_BUTTON, _handle_battle_menu_pressed)
	_end_action_button = _make_hud_action_button("EndActionButton", TEXT_END_ACTION_BUTTON, _perform_end_unit_turn)
	# 禁用態:空心(底色透明)、外框寬 1 且降明度、字灰。
	var disabled_style: StyleBoxFlat = _make_hud_button_style(&"normal")
	disabled_style.bg_color = HUD_BUTTON_DISABLED_BG_COLOR
	disabled_style.border_color = HUD_BUTTON_DISABLED_BORDER_COLOR
	disabled_style.set_border_width_all(HUD_BUTTON_DISABLED_BORDER_WIDTH)
	_end_action_button.add_theme_stylebox_override(&"disabled", disabled_style)
	_end_action_button.add_theme_color_override(&"font_disabled_color", HUD_BUTTON_DISABLED_FONT_COLOR)
	_refresh_end_action_button()


## Q / Back / 滑鼠按鈕共用的唯一結束單位處理(不得另寫第二份)。
func _perform_end_unit_turn() -> void:
	_handle_end_unit_turn_result(_controller.end_unit_turn(_controller.selected_unit()))


## 按鈕可按 ⇔ 玩家回合、有選取、無出牌/待棄牌/確認面板/猜測選擇器。
func _end_action_available() -> bool:
	return _controller.phase() == BattleController.Phase.PLAYER_INPUT \
		and _controller.selected_unit() != -1 \
		and not _controller.is_card_play_in_progress() \
		and not _controller.has_pending_discard() \
		and not _attack_confirm_panel.visible \
		and not diagnostic_guess_selector_visible()


## 禁用時的原因句(tooltip);可按或勝敗(FINISHED)回空字串。
func _end_action_reason() -> String:
	if _end_action_available() or _controller.phase() == BattleController.Phase.FINISHED:
		return ""
	if _controller.phase() == BattleController.Phase.ENEMY_ACTING:
		return Loc.localize(TEXT_REASON_NOT_PLAYER_TURN)
	if _controller.has_pending_discard():
		return Loc.localize(TEXT_REASON_FORCED_DISCARD)
	if _controller.is_card_play_in_progress() or _attack_confirm_panel.visible or diagnostic_guess_selector_visible():
		return Loc.localize(TEXT_REASON_CARD_PLAY)
	return Loc.localize(TEXT_END_ACTION_NO_SELECTION)


func _refresh_end_action_button() -> void:
	if _end_action_button == null or _controller == null:
		return
	var available: bool = _end_action_available()
	_end_action_button.disabled = not available
	# 文字永遠是同一句(禁用不改寫文字、不加前綴)。
	_end_action_button.tooltip_text = _end_action_reason()


## Story 028 M:底部按鈕的常駐底色/外框(顏色具名;hover/pressed 只加亮底色,外框不變)。
const HUD_BUTTON_BG_COLOR: Color = Color(0.2, 0.28, 0.4, 1.0)
const HUD_BUTTON_BG_HOVER_COLOR: Color = Color(0.3, 0.4, 0.55, 1.0)
const HUD_BUTTON_BG_PRESSED_COLOR: Color = Color(0.12, 0.18, 0.28, 1.0)
const HUD_BUTTON_BORDER_COLOR: Color = Color(0.85, 0.9, 1.0, 1.0)
const HUD_BUTTON_BORDER_WIDTH: int = 2


func _make_hud_button_style(style_name: StringName) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	match style_name:
		&"hover":
			style.bg_color = HUD_BUTTON_BG_HOVER_COLOR
		&"pressed":
			style.bg_color = HUD_BUTTON_BG_PRESSED_COLOR
		_:
			style.bg_color = HUD_BUTTON_BG_COLOR
	style.set_border_width_all(HUD_BUTTON_BORDER_WIDTH)
	style.border_color = HUD_BUTTON_BORDER_COLOR
	return style


func _make_hud_action_button(node_name: String, text_key: StringName, on_pressed: Callable) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.focus_mode = Control.FOCUS_NONE
	button.text = Loc.localize(text_key)
	button.add_theme_font_override(&"font", HudLayoutScaler.HUD_FONT)
	# Story 028 M:平常就畫底色與外框(不必滑鼠移上去才看得出能按)。
	for style_name: StringName in [&"normal", &"hover", &"pressed", &"disabled"]:
		button.add_theme_stylebox_override(style_name, _make_hud_button_style(style_name))
	button.pressed.connect(func() -> void:
		if _controller.phase() == BattleController.Phase.PLAYER_INPUT:
			on_pressed.call()
	)
	$UILayer.add_child(button)
	return button


func _apply_hud_action_buttons_layout(window_size: Vector2i) -> void:
	# Story 028 G:小視窗單行說明列用精簡文字,其餘視窗還原完整兩行文字。
	# story-045:提示列內容改由 ControlsHintContent 依狀態/裝置產生(舊 TEXT_CONTROLS_HINT 不再用於顯示)。
	_hint_window_size = window_size
	_refresh_controls_hint(true)
	if _hand_button == null:
		return
	var fpx: int = HudLayout.font_size(window_size)
	for pair: Array in [[_menu_button, 0], [_hand_button, 1], [_end_action_button, HudLayout.END_ACTION_BUTTON_INDEX]]:
		var button: Button = pair[0]
		var rect: Rect2 = HudLayout.hud_action_button_rect(window_size, pair[1])
		# 先換字級再設尺寸:視窗縮小時若先設尺寸,舊的大字級會把按鈕撐寬且縮不回來,
		# 「手牌 4/5」被右邊的「選單」蓋掉一截(2026-10-29 試玩,960x540)。
		button.add_theme_font_size_override(&"font_size", fpx)
		button.update_minimum_size()
		button.position = rect.position
		button.size = rect.size


# ---- battle-hud story-004:介面蓋到棋盤 —— 指到才變淡(AC1)+ 一鍵隱藏(AC2)-------------
# 依據:docs/reviews/hud-board-overlap-options-2026-11-03.md A 案 + B 案(管理者 2026-11-03 裁決)。
# 🔴 變淡用整個 Color 賦值,不寫 modulate 的 alpha 分量單獨賦值:ADR-0005 R6-8 單一寫入者治理測試
# 保留該寫法給游標節點;這裡改的是 HUD 節點(與游標節點不同顆)。

## 一鍵隱藏全部戰鬥介面(UILayer)。棋盤游標與選取照常(游標在世界層與 Autoload 專屬圖層)。
var _hud_hidden: bool = false


func diagnostic_hud_hidden() -> bool:
	return _hud_hidden


func _set_hud_hidden(hidden: bool) -> void:
	_hud_hidden = hidden
	$UILayer.visible = not hidden


func _toggle_hud_hidden() -> void:
	_set_hud_hidden(not _hud_hidden)


## 會開新面板的狀態一出現就自動恢復介面(開手牌、開選單另在各自入口恢復,因為選單開啟時樹會暫停)。
func _restore_hud_if_new_panel_opened() -> void:
	if not _hud_hidden:
		return
	if _controller.is_card_play_in_progress() or _controller.has_pending_discard() \
			or _attack_confirm_panel.visible or diagnostic_guess_selector_visible() \
			or _controller.phase() == BattleController.Phase.FINISHED:
		_set_hud_hidden(false)


func _set_frame_alpha(node: CanvasItem, alpha: float) -> void:
	if node != null:
		node.modulate = Color(1.0, 1.0, 1.0, alpha)


## AC1:高亮格與某介面框重疊時,該框降到 [constant HudLayout.OVERLAP_FADE_ALPHA]。
## 框矩形一律取自 HudLayout / HandBar 的真實矩形函式;重疊判斷是 [method HudLayout.frame_alpha_for_cell]。
## 資訊框(右上)不在本 story 範圍。展開態手牌不變淡。
## 上一次算變淡時的輸入(高亮格、視窗大小、手牌是否展開);輸入沒變就不重算(此函式每個 _process 都呼叫)。
var _fade_key_cell: Vector2i = Vector2i(-2, -2)
var _fade_key_size: Vector2i = Vector2i.ZERO
var _fade_key_expanded: bool = false


func _update_hud_overlap_fade() -> void:
	var window_size: Vector2i = get_window().size
	var has_cell: bool = _cursor_active and BoardCoords.is_in_bounds(_cursor_cell)
	var key_cell: Vector2i = _cursor_cell if has_cell else Vector2i(-1, -1)
	var expanded: bool = _hand_bar.diagnostic_is_expanded()
	if key_cell == _fade_key_cell and window_size == _fade_key_size and expanded == _fade_key_expanded:
		return
	_fade_key_cell = key_cell
	_fade_key_size = window_size
	_fade_key_expanded = expanded
	var cell_rect: Rect2 = HudLayout.cell_window_rect(_cursor_cell, window_size) if has_cell else Rect2()
	var hint_alpha: float = HudLayout.frame_alpha_for_cell(has_cell, cell_rect, HudLayout.controls_hint_bg_rect(window_size))
	_set_frame_alpha(_controls_hint_bg, hint_alpha)
	_set_frame_alpha(_hand_button, hint_alpha)
	_set_frame_alpha(_menu_button, hint_alpha)
	_set_frame_alpha(_end_action_button, hint_alpha)
	_set_frame_alpha(_consistency_label, HudLayout.frame_alpha_for_cell(
		has_cell, cell_rect, HudLayout.consistency_counter_rect(window_size)))
	_set_frame_alpha(_relation_toggle_button, HudLayout.frame_alpha_for_cell(
		has_cell, cell_rect, HudLayout.relation_minimap_toggle_rect(window_size)))
	var hand_alpha: float = 1.0
	if not expanded:
		hand_alpha = HudLayout.frame_alpha_for_cell(has_cell, cell_rect,
			HandBar.collapsed_backing_window_rect(window_size, _deck_tuning.hand_size_limit()))
	_set_frame_alpha(_hand_bar, hand_alpha)


## 供測試讀:目前各框的不透明度。
func diagnostic_frame_alphas() -> Dictionary:
	return {
		"hint": _alpha_of(_controls_hint_bg),
		"counter": _alpha_of(_consistency_label),
		"toggle": _alpha_of(_relation_toggle_button),
		"hand": _alpha_of(_hand_bar),
	}


## 節點尚未建立(例如 EGM 關閉時沒有計數標籤)視為不透明。
func _alpha_of(node: CanvasItem) -> float:
	return 1.0 if node == null else node.modulate.a


func _mouse_over_hud_action_buttons(window_pos: Vector2) -> bool:
	for button: Button in [_hand_button, _menu_button, _end_action_button]:
		if button != null and button.is_visible_in_tree() and button.get_global_rect().has_point(window_pos):
			return true
	return false


## 選牌/棄牌時,滑鼠移到哪張卡上,手牌游標就跟到哪張 —— 說明框(Z3)跟著游標顯示
## 那張卡的效果,與方向鍵移動游標是同一個狀態。
## U-020(2026-11-11 管理者裁決「手牌加同款門檻」):鍵盤/手把最近一次移動手牌焦點之後,
## 滑鼠須累積位移 ≥ [code]card_slot_threshold_px[/code] 才可改變焦點(奪回後即時跟隨,
## 直到下一次鍵盤/手把移動)。純滑鼠操作者從未被鍵盤/手把鎖住,首次懸停即跟隨。
## 未共用 [CursorStateHost]:手牌不註冊 CARD_SLOT(本裁決為「手牌例外」),且開手牌時
## BOARD_TILE 已被註銷,該狀態源此刻沒有手牌可追蹤;只共用門檻設定資源。
func _hover_hand_card(window_pos: Vector2, relative: Vector2 = Vector2.ZERO) -> void:
	if not (_card_selecting_from_hand or _controller.has_pending_discard()):
		return
	if _hand_kb_pad_locked:
		_hand_mouse_accum_px += relative.length()
		if _hand_mouse_accum_px < _hand_reclaim_config.threshold_for_surface(CursorTypes.SurfaceType.CARD_SLOT):
			return
		_hand_kb_pad_locked = false
		_hand_mouse_accum_px = 0.0
	var index: int = _hand_bar.slot_index_at(window_pos)
	if index < 0 or index == _hand_bar.diagnostic_cursor_index():
		return
	_hand_bar.move_cursor(index - _hand_bar.diagnostic_cursor_index())
	_refresh_view()


## 把滑鼠點擊轉成與鍵盤相同的動作事件,直接交給本畫面的 [method _input]。
## 刻意不經 [method Input.parse_input_event]:那會讓 CursorStateHost 也收到一個
## 非滑鼠事件,把裝置權威切離滑鼠,游標就不再跟著指標走。
func _dispatch_mouse_action(action: StringName) -> void:
	var synthetic: InputEventAction = InputEventAction.new()
	synthetic.action = action
	synthetic.pressed = true
	_input(synthetic)


## 出牌/棄牌/選目標/確認框期間的左鍵。回傳 true 表示已處理(呼叫端不再當成點棋盤)。
## 2026-10-29 管理者裁決(強制棄牌防誤觸,不加確認框):棄牌畫面在回合開頭自動蓋住棋盤下半部,
## 而一次左鍵就會棄牌。滑鼠棄牌須同時滿足兩條才算數:
## ① 畫面出現後已過 [constant DISCARD_CLICK_GRACE_MSEC](擋「正要點棋盤、畫面剛好跳出來」那一下);
## ② 畫面出現後滑鼠曾移到某張卡片上(擋「沒看到畫面、原地連點」)。
## 鍵盤/手把棄牌不受影響(它們本來就要先移動選取再按確認)。
const DISCARD_CLICK_GRACE_MSEC: int = 500

## 目前是否處於強制棄牌(由 [method _track_forced_discard_arming] 維護)。
var _discard_armed: bool = false
## 本次強制棄牌開始的時間(毫秒),[member _discard_armed] 為 true 時才有意義。
var _discard_armed_since_msec: int = 0
## 本次強制棄牌開始後,滑鼠是否曾移到某張卡片上。
var _discard_card_hovered: bool = false


## 每幀與每次滑鼠事件前呼叫:偵測強制棄牌的開始/結束,重設上面兩個欄位。
func _track_forced_discard_arming() -> void:
	if not _controller.has_pending_discard():
		_discard_armed = false
		_discard_card_hovered = false
		return
	if not _discard_armed:
		_discard_armed = true
		_discard_armed_since_msec = Time.get_ticks_msec()
		_discard_card_hovered = false


func _forced_discard_click_allowed() -> bool:
	_track_forced_discard_arming()
	return _discard_card_hovered \
		and Time.get_ticks_msec() - _discard_armed_since_msec >= DISCARD_CLICK_GRACE_MSEC


## 唯讀診斷:滑鼠點擊目前能否棄牌(測試用)。
func diagnostic_forced_discard_click_allowed() -> bool:
	return _forced_discard_click_allowed()


func _handle_mouse_click_in_card_or_confirm_state(window_pos: Vector2) -> bool:
	if _controller.has_pending_discard() and not _forced_discard_click_allowed():
		return true
	if _controller.has_pending_discard() or _card_selecting_from_hand:
		var index: int = _hand_bar.slot_index_at(window_pos)
		if index >= 0:
			_hand_bar.move_cursor(index - _hand_bar.diagnostic_cursor_index())
			_dispatch_mouse_action(&"battle_confirm")
		return true
	if _card_selecting_target:
		var cell: Vector2i = _window_pos_to_cell(window_pos)
		if BoardCoords.is_in_bounds(cell):
			CursorStateHost.set_target(
				CursorTarget.make(CursorTypes.SurfaceType.BOARD_TILE, CursorTypes.encode_tile(cell, BoardCoords.BOARD_COLS))
			)
			_dispatch_mouse_action(&"battle_confirm")
		return true
	if _card_confirming:
		if CardConfirmPanel.panel_rect(get_window().size).has_point(window_pos):
			_dispatch_mouse_action(&"battle_confirm")
		return true
	return _controller.is_card_play_in_progress()


# ---- battle-hud story-003:一致率計數器 -----------------------------------------
const TEXT_CONSISTENCY_COUNTER_FORMAT: StringName = &"battle.hud.consistency_counter_format"

## 一致率計數器 Label。EGM 關閉時為 null(不存在)。數值一律讀追蹤器,不自行重算。
var _consistency_label: Label = null

## 唯讀診斷:計數器 Label(EGM 關閉時為 null)。
func diagnostic_consistency_label() -> Label:
	return _consistency_label

## 計數器文字:猜中 M/N。拆成可覆寫的單一出口,供敏感度證明的常駐變種植入缺陷。
func _consistency_counter_text() -> String:
	return Loc.localize(TEXT_CONSISTENCY_COUNTER_FORMAT) % [
		_guess_tracker.get_scored_correct(), _guess_tracker.get_scored_total()
	]

func _build_consistency_counter() -> void:
	_consistency_label = Label.new()
	_consistency_label.name = "ConsistencyCounterLabel"
	_consistency_label.add_theme_font_override(&"font", HudLayoutScaler.HUD_FONT)
	$UILayer.add_child(_consistency_label)
	_update_consistency_counter()

func _update_consistency_counter() -> void:
	if _consistency_label == null or _guess_tracker == null:
		return
	_consistency_label.text = _consistency_counter_text()

func _apply_consistency_counter_layout(window_size: Vector2i) -> void:
	if _consistency_label == null:
		return
	var rect: Rect2 = HudLayout.consistency_counter_rect(window_size)
	_consistency_label.position = rect.position
	_consistency_label.size = rect.size
	_consistency_label.add_theme_font_size_override(&"font_size", HudLayout.font_size(window_size))

## story-011-input-gaps.md (U-T7, M1 audit 2026-09-29) — QA/test-only
## diagnostic surface, same convention as
## [member _diagnostic_last_menu_rejection_result]. Records the
## [code]action[/code] field of the most recent [method
## BattleController.click_tile] call this screen made (from either the mouse
## or the keyboard/gamepad confirm path — see
## [method _handle_click_tile_result]), proving that dispatch actually ran
## instead of the return value being silently discarded (the M1 audit's own
## finding: 「`&"none"` 這個 action 值沒有任何一處消費它」).
## 🔴 NOT a claim that a rejection is displayed anywhere on screen — same
## disclosed gap as [member _diagnostic_last_menu_rejection_message] above;
## a visible rejection indicator is new UI surface this story's Out of Scope
## section does not ask for.
## ⚠️ [code]&"none"[/code] has THREE distinct internal causes inside [method
## BattleController.click_tile] (wrong phase / clicked somewhere irrelevant
## while nothing is selected / [method BattleController._apply_attack] or
## [method BattleController._apply_move]'s own internal re-check failing) —
## this diagnostic cannot and does not distinguish which of the three
## produced a given [code]&"none"[/code]; it only proves the branch ran.
var _diagnostic_last_click_tile_action: StringName = &""

## Counts every [method BattleController.click_tile] call whose returned
## [code]action[/code] came back [code]&"none"[/code] — distinct from
## [member _diagnostic_last_click_tile_action], which only remembers the
## single most recent action and would be overwritten by the very next
## legal click.
var _diagnostic_click_tile_rejected_count: int = 0

## See [member _diagnostic_last_click_tile_action].
func diagnostic_last_click_tile_action() -> StringName:
	return _diagnostic_last_click_tile_action

## See [member _diagnostic_click_tile_rejected_count].
func diagnostic_click_tile_rejected_count() -> int:
	return _diagnostic_click_tile_rejected_count

## story-011-input-gaps.md (U-T8) — QA/test-only diagnostic surface, same
## convention as [member _diagnostic_click_tile_rejected_count] above. Counts
## every [code]battle_end_unit_turn[/code] press this screen dispatched to
## [method BattleController.end_unit_turn] whose return value came back
## [code]false[/code] (no unit selected, wrong phase, unit already done, or a
## forced discard owed — see that method's own doc comment for the full list
## of rejection causes) — proving the return value is actually consumed
## rather than discarded, per this project's established "never drop a
## bool/Dictionary result" discipline (see [method _handle_click_tile_result]'s
## own doc comment for the U-T7 precedent this mirrors).
var _diagnostic_end_unit_turn_rejected_count: int = 0

## See [member _diagnostic_end_unit_turn_rejected_count].
func diagnostic_end_unit_turn_rejected_count() -> int:
	return _diagnostic_end_unit_turn_rejected_count


## Story U-013 (ADR-0005 機制六⑥, R4-7's own suggested split for a system
## that is simultaneously role ② and role ⑥ — see [_TargetRetargetActor]'s
## doc comment for role ②'s side of the split) — [b]this node's own
## [member Node.process_priority] is 100, not the engine default 0[/b].
##
## R4-1's table pins role ⑥ ("下游讀取方(含確認動作判讀)") at EXACTLY 100; this
## screen becomes role ⑥ the moment [method _apply_target_confirm_from_cursor_state]
## exists (called from THIS node's own [method _process], see that method's
## body). R4-7 explicitly names "戰棋系統同時是②...與⑥幾乎是必然" and forbids
## folding both roles onto one node at one priority (② needs a value strictly
## less than -25; ⑥ needs exactly 100 — no single [member Node.process_priority]
## value satisfies both), then gives its own suggested fix verbatim: "主節點
## 設 100 承擔⑥,另建一個極薄的子節點設 −60 承擔②" (ADR-0005, R4-7 section) —
## literally what this file does: [_TargetRetargetActor] (below) is that thin
## child node.
##
## [b]Side effect, disclosed rather than silent[/b]: this ALSO moves this
## screen's own pre-existing, CursorState-unrelated per-frame work ([method
## _update_cursor_visual], the enemy-phase diagnostic counter — neither reads
## or writes [code]CursorStateHost[/code] directly; [method _update_cursor_visual]
## only READS [method CursorStateHost.get_device_authority] /
## [method CursorStateHost.get_current_target], it does not write them) from
## the engine default priority (0) to 100. [b]Story 009 (2026-10-13)[/b] — a
## third item used to live in this list, [code]DeviceAuthority.resolve_frame()[/code]
## on this screen's own now-fully-retired [code]_device[/code] tracker; it is
## removed from this sentence because the method and the tracker it ran on no
## longer exist, not because the historical claim about U-013's own moment was
## ever wrong. Nothing else in this scene currently orders itself
## against this node's own [member Node.process_priority] (no sibling/child
## node in this slice declares one of its own, other than the cursor system's
## own Autoload children), so this is expected to be behavior-preserving for
## that unrelated work — confirmed by this story's full test-suite run, not
## merely reasoned about; see this story's task report if that run ever
## regresses.
func _init() -> void:
	process_priority = 100


## Story U-013 (ADR-0005 機制六②, R5-2's open interval, R4-7's suggested
## "thin child node" split — see [method _init]'s own doc comment for why
## this screen cannot just do role ② inside its own [method _process]).
## Mirrors [code]cursor_navigation_applier.gd[/code]'s [CursorNavigationApplier]
## shape exactly: bare owner reference, [member Node.process_priority] set in
## its OWN [method Node._init] before [method Node.add_child] (R6-12).
##
## [b]Story 009 (2026-10-13) — now forwards to TWO methods, not one[/b]: the
## mouse-path retirement of [code]battle_screen.gd[/code]'s own
## [code]DeviceAuthority[/code] tracker added [method
## BattleScreen._apply_mouse_target_if_authoritative] as a second per-frame
## call from [method Node._process] below, alongside the pre-existing [method
## BattleScreen._apply_pending_target_jump]. Both belong on this same node for
## the SAME reason (ADR-0005 R5-2's open interval — [method
## CursorStateHost.set_target] may only be called from strictly between -100
## and -25), so splitting them across two nodes would buy nothing; the
## "single responsibility" this comment used to claim was about forwarding
## rather than owning any logic itself, not about call count — the line has
## been corrected rather than left to describe a shape this class no longer
## has (this project's own registered failure mode: prose describing
## architecture drifting from the code once the code changes under it).
##
## [b]Deliberately an inner class, not a new file[/b] — this story's file
## lock is explicit: "本 story 修改兩個既有檔案(累加修改,不新建)"
## ([code]production/epics/card-play-interface/story-u013-target-selection-and-highlight.md[/code]
## 第 20-22 行, section "🔴 本 story 決定的原始碼目錄路徑"). A new top-level
## class would need its own [code].gd[/code] file, which that line forbids;
## an inner class stays inside [code]battle_screen.gd[/code] while still
## satisfying ADR-0005's own node-splitting requirement ("process_priority 是
## 逐節點屬性,同一節點不可能同時位於 −100 與 −25,故 GDD 四步序列的步驟一與
## 步驟三必須落在兩個節點上", R4-1 row for actor ③) — [b]U-013 is the FIRST
## caller of this exact pattern anywhere in this codebase[/b] (R4-1's table
## marks its own "零命中" for this mechanism); flagged here so the next
## caller of this pattern has a precedent to point at.
##
## [b]-60, not some other value in (-100, -25)[/b]: the ADR's own reference
## value for role ②, used verbatim rather than picking a different in-range
## number (R5-2, "修法兩點" 第一點: "② 的參考值由 −50 改為 −60...取 −60 而非
## −50,是為了與兩端都留出安全間距 —— 下游若因為別的理由微調這個值,±10 的
## 漂移不會撞到任何一端"). No reason was found to deviate from the
## architecture's own documented choice.
class _TargetRetargetActor extends Node:
	var _owner: BattleScreen

	func _init(owner: BattleScreen) -> void:
		process_priority = -60
		_owner = owner

	func _process(_delta: float) -> void:
		_owner._apply_pending_target_jump()
		_owner._apply_mouse_target_if_authoritative()


func _ready() -> void:
	# Story-002(AC2)— 讀取一次,整場戰鬥不再重讀。見
	# [member _egm_enabled_for_this_battle] 的 doc comment。
	_egm_enabled_for_this_battle = GameSettings.is_egm_enabled()
	_hide_affinity_display_for_this_battle = GameSettings.is_hide_affinity_display()
	# story-032 AC3②:卡牌確認面板的「好感度:」列同樣受隱藏設定管(預判模式不動)。
	_card_confirm_panel.hide_strength_row = _hide_affinity_display_for_this_battle
	# battle-hud story-002:EGM 關閉時 _guess_tracker 維持 null,本檔所有 EGM 路徑短路。
	if _egm_enabled_for_this_battle:
		_guess_tracker = EffectGuessTracker.new()
		_build_guess_selector()
		_build_consistency_counter()

	_refresh_controls_hint(true)
	_build_relation_minimap()
	_build_hud_action_buttons()

	# story-003 下一輪接線 —— 四個資料路徑共用同一次查表結果,不逐一重新讀檔/
	# 解析序列表。解析順序見 [member terrain_path_override] 文件註解。
	# game-shell story-008:教學進行中改查教學序列表(同一個 CampaignSequence 型別,
	# 含明確的空卡/空連線檔,見 tutorial_sequence.txt),不碰戰役場次編號。
	var campaign_sequence_entry: CampaignSequence = (
		_tutorial_sequence_entry_for(TutorialProgress.current_index())
		if TutorialProgress.is_active()
		else _campaign_sequence_entry_for(CampaignProgress.current_mission())
	)

	var terrain_text: String = ""
	var terrain_rows: PackedStringArray = PackedStringArray()
	var terrain_path: String = terrain_path_override
	if terrain_path.is_empty():
		terrain_path = (
			campaign_sequence_entry.terrain_path
			if campaign_sequence_entry != null
			else TERRAIN_PATH
		)
	var terrain_failure: LoadFailure = classify_file_access(terrain_path)
	if terrain_failure == LoadFailure.NONE:
		terrain_text = FileAccess.get_file_as_string(terrain_path)
		terrain_rows = _parse_terrain_rows(terrain_text)
		terrain_failure = classify_content(terrain_text, terrain_rows.size())

	var roster_text: String = ""
	var roster_units: Array[Unit] = []
	var roster_path: String = roster_path_override
	if roster_path.is_empty():
		roster_path = (
			campaign_sequence_entry.roster_path
			if campaign_sequence_entry != null
			else ROSTER_PATH
		)
	var roster_failure: LoadFailure = classify_file_access(roster_path)
	if roster_failure == LoadFailure.NONE:
		roster_text = FileAccess.get_file_as_string(roster_path)
		roster_units = Unit.roster_from_text(roster_text)
		roster_failure = classify_content(roster_text, roster_units.size())

	# Affinity table load — deliberately a DIFFERENT policy from terrain/roster
	# above. classify_file_access() still gates this file the same way
	# (MISSING / UNREADABLE): it ships with the game, so its absence is a
	# packaging defect, not a design choice — the same class of bug fixed
	# earlier when a data file was not packed into the .exe and the game
	# silently drew an empty board while 151 tests stayed green.
	#
	# 2026-09-16 (second manager ruling): a row that fails to parse now ALSO
	# gates this file, via classify_affinity_parse() — AffinityLink
	# .links_from_text() returns null (not []) on a parse failure specifically
	# so this branch can tell it apart from a legal empty table. Before this
	# change, both cases returned [], and this file could not distinguish
	# "a row is corrupt" from "nobody is paired by design" — see
	# links_from_text()'s doc comment for the full history.
	#
	# But a file that PARSES CLEANLY to zero links is still never escalated to
	# a load failure: it is a legal, expressible design state meaning "nobody
	# is paired" (unit 5, 戊, deliberately has no links, and a test pins that)
	# — blocking it would make "remove all pairings" impossible to express.
	# classify_content() still runs in that case, but purely to pick a
	# diagnostic label for the push_warning() below (EMPTY_CONTENT vs
	# PARSED_EMPTY, so a truncated file stays distinguishable from a
	# comments-only file in the log) — its result is never written back into
	# affinity_failure, so it can never reach _fail_load() on its own.
	# affinity_failure therefore carries MISSING / UNREADABLE / PARSE_ERROR /
	# NONE forward (never EMPTY_CONTENT / PARSED_EMPTY — those two remain
	# diagnostic-only for this path).
	var affinity_text: String = ""
	var links: Array[AffinityLink] = []
	var affinity_path: String = affinity_path_override
	if affinity_path.is_empty():
		affinity_path = (
			campaign_sequence_entry.affinity_path
			if campaign_sequence_entry != null
			else AFFINITY_PATH
		)
	var affinity_failure: LoadFailure = classify_file_access(affinity_path)
	if affinity_failure == LoadFailure.NONE:
		affinity_text = FileAccess.get_file_as_string(affinity_path)
		var parsed_links: Variant = AffinityLink.links_from_text(affinity_text)
		affinity_failure = classify_affinity_parse(parsed_links)
		if affinity_failure == LoadFailure.NONE:
			links = parsed_links
			if links.is_empty():
				var diagnostic: LoadFailure = classify_content(affinity_text, links.size())
				push_warning(
					_LOG_AFFINITY_ZERO_LINKS_FORMAT % [affinity_path, LoadFailure.find_key(diagnostic)]
				)

	# Card mechanics table load (Story U-003) — same MISSING/UNREADABLE
	# file-access gating as terrain/roster/affinity above. Unlike those, a
	# CORRUPT row (Card.cards_from_text() returning null) is ALSO a load
	# failure here, via classify_card_parse() — mirroring the affinity
	# table's null/legal-empty-array distinction. A file that parses CLEANLY
	# to zero cards is legal (Story U-003 Implementation Notes #2: "卡池張數
	# 少於開局手牌數" is an existing, documented CardDeck edge case) and only
	# ever produces a push_warning(), never reaching _fail_load().
	var cards: Array[Card] = []
	var cards_path: String = cards_path_override
	if cards_path.is_empty():
		cards_path = (
			campaign_sequence_entry.cards_path
			if campaign_sequence_entry != null
			else CARDS_PATH
		)
	var cards_failure: LoadFailure = classify_file_access(cards_path)
	if cards_failure == LoadFailure.NONE:
		var cards_text: String = FileAccess.get_file_as_string(cards_path)
		var parsed_cards: Variant = Card.cards_from_text(cards_text)
		cards_failure = classify_card_parse(parsed_cards)
		if cards_failure == LoadFailure.NONE:
			cards = parsed_cards
			if cards.is_empty():
				push_warning(_LOG_CARDS_ZERO_PARSED_FORMAT % cards_path)

	# Card flavor-text table load (Story U-003) — file-access gating only;
	# CardText.flavor_texts_from_text() has no null/failure return path (see
	# its own doc comment), so there is no analogous parse-error branch to
	# classify here. Parsed purely to prove the table loads cleanly — no
	# screen in this slice consumes flavor text yet (U-009+, out of scope for
	# this story), so the result is not retained past this call.
	# 解析順序與 terrain/roster 相同:override -> 序列表該列的 card_text_path -> CARD_TEXT_PATH。
	var card_text_path: String = card_text_path_override
	if card_text_path.is_empty():
		card_text_path = (
			campaign_sequence_entry.card_text_path
			if campaign_sequence_entry != null
			else CARD_TEXT_PATH
		)
	var card_text_failure: LoadFailure = classify_file_access(card_text_path)
	if card_text_failure == LoadFailure.NONE:
		var card_text_text: String = FileAccess.get_file_as_string(card_text_path)
		# Story U-014 — the first consumer of this parsed table (see
		# CARD_TEXT_PATH's own doc comment history: previously read once and
		# discarded). Kept in _card_flavor_texts so _open_card_confirm_panel()
		# can show the confirm panel's "卡名與牌面文字" field.
		_card_flavor_texts = CardText.flavor_texts_from_text(card_text_text)
		_card_names = CardText.card_names_from_text(card_text_text)

	# tuning-data story-001 —— 調整旋鈕:MISSING/UNREADABLE 與解析失敗(null)皆為載入失敗,
	# 不靜默回預設。空檔(零鍵)為合法狀態。
	var tuning_knobs: TuningKnobs = null
	var tuning_path: String = tuning_path_override
	if tuning_path.is_empty():
		tuning_path = TUNING_PATH
	var tuning_failure: LoadFailure = classify_file_access(tuning_path)
	if tuning_failure == LoadFailure.NONE:
		var parsed_tuning: Variant = TuningKnobs.from_text(FileAccess.get_file_as_string(tuning_path))
		if parsed_tuning == null:
			tuning_failure = LoadFailure.PARSE_ERROR
		else:
			tuning_knobs = parsed_tuning
			# story-002:deck 三項的跨鍵不變式驗證;失敗同樣是載入失敗(大聲報錯)。
			var parsed_deck: Variant = DeckTuning.from_knobs(tuning_knobs)
			if parsed_deck == null:
				tuning_failure = LoadFailure.PARSE_ERROR
			else:
				_deck_tuning = parsed_deck
			# story-003:card_modifier 四項夾限的 MIN<=MAX 驗證;失敗同樣是載入失敗(大聲報錯)。
			if tuning_failure == LoadFailure.NONE and CardModifierTuning.from_knobs(tuning_knobs) == null:
				tuning_failure = LoadFailure.PARSE_ERROR
			# story-004:combat 九項的不變式驗證;失敗同樣是載入失敗(大聲報錯)。
			if tuning_failure == LoadFailure.NONE and CombatTuning.from_knobs(tuning_knobs) == null:
				tuning_failure = LoadFailure.PARSE_ERROR
			# story-005:affinity 七項(phi_min<=phi_max)驗證;失敗同樣是載入失敗(大聲報錯)。
			if tuning_failure == LoadFailure.NONE and AffinityTuning.from_knobs(tuning_knobs) == null:
				tuning_failure = LoadFailure.PARSE_ERROR
			# story-026:card 兩項(值域 2~5)驗證;失敗同樣是載入失敗,不靜默退回預設。
			if tuning_failure == LoadFailure.NONE:
				var parsed_cost: Variant = CardCostTuning.from_knobs(tuning_knobs)
				if parsed_cost == null:
					tuning_failure = LoadFailure.PARSE_ERROR
				else:
					_card_cost_tuning = parsed_cost

	# story-003 下一輪接線 —— 不論載入成功或失敗都先記下這次實際解析出的四個
	# 路徑(見 [member _diagnostic_resolved_data_paths] 文件註解),失敗時這份
	# 快照正是診斷「解析到了哪個檔案」的第一手資料。
	_diagnostic_resolved_data_paths = {
		"terrain": terrain_path,
		"roster": roster_path,
		"affinity": affinity_path,
		"cards": cards_path,
		"card_text": card_text_path,
		"tuning": tuning_path,
	}

	if (
		terrain_failure != LoadFailure.NONE
		or roster_failure != LoadFailure.NONE
		or affinity_failure != LoadFailure.NONE
		or cards_failure != LoadFailure.NONE
		or card_text_failure != LoadFailure.NONE
		or tuning_failure != LoadFailure.NONE
	):
		_fail_load({
			terrain_path: terrain_failure,
			roster_path: roster_failure,
			affinity_path: affinity_failure,
			cards_path: cards_failure,
			card_text_path: card_text_failure,
			tuning_path: tuning_failure,
		})
		return

	_state = BattleState.create(terrain_rows, roster_text, tuning_knobs)

	var player_ids: Array[int] = []
	var enemy_ids: Array[int] = []
	for unit: Unit in _state.units_of(Unit.Faction.PLAYER):
		player_ids.append(unit.id)
	_player_roster_ids = player_ids.duplicate()
	for unit: Unit in _state.units_of(Unit.Faction.ENEMY):
		enemy_ids.append(unit.id)
	_order = TurnOrder.new(player_ids, enemy_ids)
	# story-005 (affinity-position-chain) — _affinity_pool must exist BEFORE
	# _phi is constructed: _phi now queries it fresh on every phi()/links()
	# call instead of reading a static pairing-table file once (see
	# AffinityPhiProvider's own header comment). This moves the
	# AffinityDataPool.new() call that used to sit right before the
	# BattleController.new() call (Story U-003) up to here — nothing else
	# about its construction changed, only its position in _ready().
	_affinity_pool = AffinityDataPool.new()

	# story-005 追加裁決(2026-10-15 管理者裁決,
	# production/epics/affinity-position-chain/story-005-seeding-ruling-2026-10-15.md)
	# —— 暫代灌入:開局依已解析完成的 `links`(來自 AFFINITY_PATH 的那份
	# Array[AffinityLink])逐條對 _affinity_pool 寫入一筆記錄。沒有這段,
	# AffinityDataPool._init() 預填的全部 10 對配對開局都是空記錄串列
	# (n_pair=0),Φ 會恆為 0、棋盤開局一條關係線都不畫,直到劇情卡牌寫入
	# 或存檔系統(ADR-0004,維持 Proposed)落地為止 —— 那兩者都還沒實作。
	#
	# 🔴 現況(production/epics/support-conversation/
	# story-004-single-source-affinity-seeding.md,管理者 2026-10-27 裁決
	# 「只有第 1 場灌,之後靠累積(推薦)」,取代上面 10/15 的「要被換掉」):
	#   - 未注入 [member campaign_ledger_override](非戰役路徑):照舊,
	#     links 直接灌進池子,逐字不變。
	#   - 已注入且為第 1 場:links 換算出的起始關係改為 append 進累積記錄,
	#     再由下方 ledger 重播迴圈灌進池子 —— 戰役模式下唯一的灌入路徑。
	#     第 1 場打輸時 rollback_on_defeat() 回滾到本場 begin 基準,這幾筆
	#     一起被丟掉,重打時才會再寫一次、不會重複。
	#   - 已注入且為第 2 場以後:不讀 links、不寫任何東西,池子只反映累積記錄。
	#
	# 數值大小的說明如下(沿用 10/15 裁決)。
	#
	# 數值大小刻意不具意義(裁決檔第二節第 2 點):AffinityPhiProvider
	# ._link_for_pair() 只取 combat_strength_read() 結果的 value 正負號
	# (OQ-3 裁決),amp 恆為 AffinityLink.AMP_EXPECTED,故任何同號數值都會
	# 得到完全相同的 Φ。這裡用 ±AMP_EXPECTED(= 1.0),與效能基準腳本
	# tests/perf/affinity_query_perf_benchmark.gd 既有的植入慣例一致
	# (該腳本為同一件事已選用 Source.STORY_EVENT + 同量級數值)。
	var seed_into_ledger: bool = false
	var links_to_seed: Array[AffinityLink] = links
	if campaign_ledger_override != null:
		if CampaignProgress.current_mission() == CampaignProgress.FIRST_MISSION_INDEX:
			seed_into_ledger = true
		else:
			links_to_seed = []
	for link: AffinityLink in links_to_seed:
		var character_a_variant: Variant = (
			AffinityRosterCharacterMapper.character_for_roster_id(link.unit_a)
		)
		var character_b_variant: Variant = (
			AffinityRosterCharacterMapper.character_for_roster_id(link.unit_b)
		)
		# 對映失敗(null)時跳過,不得當成合法配對寫入 —— 靜態檔理論上只會
		# 出現主角 id(1~5),但解析層本身不保證這一點
		# (AffinityRosterCharacterMapper.character_for_roster_id 的 null 回傳
		# 已經自行 push_error 記錄了失敗原因,這裡不重複記一次 error,只用
		# warning 標出「因此被跳過」這個後果)。
		if character_a_variant == null or character_b_variant == null:
			push_warning(
				(
					"BattleScreen._ready: skipping opening affinity seed for link "
					+ "%d-%d -- at least one roster id failed to map to a Character "
					+ "(see the error logged by "
					+ "AffinityRosterCharacterMapper.character_for_roster_id above)."
				) % [link.unit_a, link.unit_b]
			)
			continue
		var character_a: AffinityTypes.Character = character_a_variant
		var character_b: AffinityTypes.Character = character_b_variant
		var pair: AffinityTypes.Pair = AffinityTypes.pair_of(character_a, character_b)
		var seed_value: float = (
			float(AffinityLink.AMP_EXPECTED)
			if link.polarity == AffinityLink.Polarity.POSITIVE
			else -float(AffinityLink.AMP_EXPECTED)
		)
		# append_record() 的拒絕碼必須檢查、不得丟掉(本專案已登記「靜默吞掉
		# 失敗」是重複發作的失效形狀)。這裡選 push_error() 而非
		# push_warning() 的理由(靜態檔只有 2 條、正常路徑下這個呼叫不該被
		# 拒絕、刻意不用 assert())維持不變,現在寫在共用方法
		# [method _apply_opening_affinity_record] 裡,不在每個呼叫端各重複
		# 一份。
		if seed_into_ledger:
			campaign_ledger_override.append(pair, seed_value, AffinityTypes.Source.STORY_EVENT)
			continue
		_apply_opening_affinity_record(
			pair,
			seed_value,
			AffinityTypes.Source.STORY_EVENT,
			(
				"opening affinity seed for link %d-%d (pair ordinal %d)"
				% [link.unit_a, link.unit_b, pair]
			)
		)

	# 裁決①第二輪(production/epics/support-conversation/
	# story-003-cross-mission-affinity-continuity.md)—— 把戰役層累積記錄
	# ([member campaign_ledger_override])透過同一條灌入路徑(同一個
	# [method _apply_opening_affinity_record])寫進 [member _affinity_pool],
	# 不是在池子建好之後另開一輪獨立的寫入與錯誤處理邏輯。
	#
	# 🔴 誰在 production 持有/建立這個 ledger 實例、何時呼叫
	# [method CampaignAffinityLedger.begin_mission] /
	# [method CampaignAffinityLedger.rollback_current_mission] 尚未裁決 ——
	# 本輪只負責「餵進來之後怎麼灌」,接線本身是下一輪的事。
	# [member campaign_ledger_override] 預設 null;null 時這段整個不執行,
	# production 行為與本輪改動之前逐字相同。
	#
	# campfire story-001:重播改由共用純函式 CampaignAffinityPoolRebuilder 負責
	# (營火畫面也讀同一份)。戰役模式下上方 links 灌入已改走 ledger(第 1 場)或
	# 不寫(第 2 場以後),故此刻 _affinity_pool 仍是空池,整個換成重建的池
	# 與逐筆灌進同一個池等價。
	if campaign_ledger_override != null:
		_affinity_pool = CampaignAffinityPoolRebuilder.rebuild(campaign_ledger_override)

	# _phi is stored as a member (see its own doc comment on why a local here
	# would be a bug) so BattleController's bound Callable stays valid for the
	# controller's entire lifetime. The enemy attack path is untouched:
	# BattleState.resolve_attack() already forces phi to 0 for ENEMY
	# attackers by design, regardless of what this provider returns.
	#
	# story-005 — _phi no longer takes the static `links` pairing table read
	# from AFFINITY_PATH above; it now takes _affinity_pool and queries it
	# fresh per call (see AffinityPhiProvider.links()). `links` itself is
	# NOT retired by this change: BattleController still needs it below for
	# PermanentAffinityWriteRules' canon-relationship-line check (丙類 card
	# legality, GDD 界線 3/4) -- a completely separate concern from Φ's
	# numeric strength data, which now lives in _affinity_pool instead.
	_phi = AffinityPhiProvider.new(_state, _affinity_pool)
	# story-031: defender-side Φ for guard (spec §1.5). _phi is a member, so the
	# bound Callable stays valid for this screen's lifetime.
	_state.attach_defense_phi_provider(Callable(_phi, "phi_of"))
	# story-014: 騎牆有效與否只看關係三態(live)。
	_state.attach_straddle_provider(Callable(_phi, "straddle_valid"))

	# Story U-003 — the two halves this story's merge exists to wire: a real
	# CardDeck (rng=null here means production, time-seeded
	# shuffling — see _build_card_deck()'s own doc comment for why tests call
	# it directly with a fixed-seed RNG instead of going through this path),
	# and a real AffinityDataPool wrapped in AffinityPoolWritePort in place of
	# the NullAffinityWritePort BattleController._init() would otherwise
	# substitute. _affinity_pool is this battle's single instance (ADR-0002
	# mechanism one — see that member's own doc comment for why it is owned
	# here).
	# campfire story-005:戰役注入的確認牌組取代固定牌表(空 = 未注入,行為不變)。
	if not confirmed_deck_override.is_empty():
		cards = confirmed_deck_override.duplicate()
	var card_deck: CardDeck = _build_card_deck(cards, null, _deck_tuning)
	var write_port: AffinityPoolWritePort = AffinityPoolWritePort.new(_affinity_pool)

	_controller = BattleController.new(
		_state, _order, Callable(_phi, "phi"), Callable(), card_deck, links, write_port,
		Callable(), _affinity_pool, _card_cost_tuning
	)

	_controller.unit_selected.connect(func(_id: int) -> void:
		# 開啟一次新的「移動選取過程」(規格第 2 節步驟 1):所有格的猜測重置。
		if _guess_tracker != null:
			_guess_tracker.begin_move_selection()
			_guess_skipped.clear()
			_guess_choice = EffectGuessTracker.NO_GUESS
		_refresh_view()
	)
	_controller.selection_cleared.connect(func() -> void:
		if _guess_tracker != null and not _guess_suppress_cancel:
			_guess_tracker.cancel_move_selection()
			_guess_skipped.clear()
		_refresh_view()
	)
	_controller.unit_moved.connect(func(_id: int, _from: Vector2i, _to: Vector2i) -> void: _refresh_view())
	_controller.attack_resolved.connect(
		func(_attacker_id: int, _target_id: int, _damage: int, _target_died: bool) -> void:
			_refresh_view()
	)
	_controller.phase_changed.connect(func(new_phase: BattleController.Phase) -> void:
		_on_phase_changed_for_banner(new_phase)
		_update_status_label()
	)
	_controller.battle_ended.connect(_on_battle_ended)

	_board_view.render_terrain(terrain_rows)
	# Story 015 — terrain impassability is a static property of the board,
	# computed once here (not in _refresh_view()) because this project's own
	# forbidden-pattern registry bars procedural/runtime terrain generation:
	# the board this screen just built from terrain_rows never changes shape
	# mid-battle. Scans every in-bounds cell via Board.BOARD_WIDTH/HEIGHT
	# (same range _classify_move_targets() already iterates) rather than
	# terrain_rows' own dimensions, since _state.board is the thing
	# Board.passable() actually reads.
	var impassable_cells: Array[Vector2i] = []
	for y: int in range(Board.BOARD_HEIGHT):
		for x: int in range(Board.BOARD_WIDTH):
			var board_cell: Vector2i = Vector2i(x, y)
			if not _state.board.passable(board_cell):
				impassable_cells.append(board_cell)
	_board_view.set_impassable_terrain_highlights(impassable_cells)
	# Story 008 (cursor navigation convergence) — registers the normal
	# move/attack path's ownership of BOARD_TILE the moment this screen is
	# ready, mirroring the card-play path's existing register/unregister
	# discipline (_confirm_selected_card() etc. below). 🔴 Wiring only
	# (AC-1): _cursor_cell below is NOT yet converted to read from
	# CursorStateHost (that is a separate, later change) — until then,
	# CursorStateHost's own per-frame pipeline and this screen's
	# _handle_directional() independently move two separate state variables
	# from the same keypress (engine-verified,
	# tests/integration/ui/battle_cursor_navigation_convergence_test.gd's
	# finding #1). Handed off to card-play at _handle_open_hand_pressed()'s
	# open_hand() success branch, reclaimed at both
	# _handle_open_hand_pressed()'s cancel-success branch and
	# _apply_pending_card_confirm()'s confirm-success branch.
	var register_result: CursorSurfaceRegistry.RegisterResult = CursorStateHost.register_surface(CursorTypes.SurfaceType.BOARD_TILE, self)
	if register_result != CursorSurfaceRegistry.RegisterResult.REGISTERED:
		push_error(
			"BattleScreen: CursorStateHost.register_surface(BOARD_TILE) returned %s instead of REGISTERED at _ready() -- normal move/attack cursor navigation will not work this session."
			% register_result
		)
	# Story 008 — 🔴 SAFETY NET, found by running the full suite after adding
	# the registration above: Table 1 of CursorSurfaceRegistry (ADR-0005
	# 機制三) deliberately has NO automatic cleanup -- "lifecycle managed via
	# explicit unregister calls" (cursor_surface_registry.gd's own class doc
	# comment). Many EXISTING tests across this project instantiate
	# BattleScreen.tscn for reasons unrelated to the cursor system (card deck
	# wiring, hand bar wiring, mouse coords, etc.) and free it via
	# auto_free() with no reason, before this story, to ever call
	# CursorStateHost.unregister_surface(BOARD_TILE) themselves. Without this
	# connection, a freed BattleScreen instance is left dangling in the
	# registry, and CursorStateHost's own always-running
	# CursorNavigationApplier._process() (Autoload, never torn down between
	# tests) calls CursorSurfaceRegistry.get_surface() on it from a LATER,
	# wholly unrelated test -- engine-verified failure, repeatable:
	# "SCRIPT ERROR: Trying to return a previously freed instance" at
	# cursor_surface_registry.gd's get_surface(), observed breaking
	# tests/unit/ui/menu/battle_menu_layout_test.gd's own directional-input
	# tests purely from execution ORDER, zero relation to this story. Safe to
	# call unconditionally on exit regardless of which path (normal vs
	# card-play) currently owns the tag — both register the SAME `self`
	# reference, never a different node, so this either removes this
	# instance's own registration or no-ops as UNREGISTERED_NOT_FOUND if
	# something already released it (e.g. mid-handoff to card-play).
	tree_exited.connect(_on_tree_exited_cursor_handoff)
	# Story 008 unit 3b (point 1/4, AC-2) — seeds CursorStateHost's target
	# instead of writing _cursor_cell directly, then reads it back: the
	# registration above already landed on this same node, so set_target()
	# should not reject with SURFACE_NOT_REGISTERED. Calling set_target() here
	# (not _input()/_process()) is safe: this runs during _ready(), before
	# this node's own _process() (priority 100, see _init()) has ever ticked,
	# and the CursorStateHost Autoload's _ready() has already run (Autoloads
	# initialize before the main scene) — none of R5-2's per-frame ordering
	# concerns about _input()/_process() apply to a one-time construction-time
	# seed. _cursor_cell below is now a CACHE of the host's target, refreshed
	# from it, not an independently computed value.
	if not player_ids.is_empty():
		var initial_cell: Vector2i = _state.position_of(player_ids[0])
		var initial_tile_id: int = CursorTypes.encode_tile(initial_cell, BoardCoords.BOARD_COLS)
		# Story 015 AC3: new-battle seed goes through handoff_after_mount()
		# (ADR-0005 機制十一 2026-09-04 ruling), not set_target().
		var seed_result: CursorState.SetTargetResult = CursorStateHost.handoff_after_mount(
			CursorTarget.make(CursorTypes.SurfaceType.BOARD_TILE, initial_tile_id)
		)
		if seed_result != CursorState.SetTargetResult.APPLIED:
			push_error(
				"BattleScreen: CursorStateHost.handoff_after_mount() returned %s instead of APPLIED while seeding the initial cursor position at _ready()."
				% seed_result
			)
		var seeded_target: CursorTarget = CursorStateHost.get_current_target()
		if seeded_target != null and seeded_target.surface == CursorTypes.SurfaceType.BOARD_TILE:
			_cursor_cell = CursorTypes.decode_tile(seeded_target.id, BoardCoords.BOARD_COLS)
		else:
			_cursor_cell = initial_cell

	# Story U-013 (機制六②) — process_priority (-60) set in its own _init(),
	# before add_child() (R6-12), same convention this file's own
	# CursorStateHost dependency already establishes for
	# CursorNavigationApplier/SelfDrawnReclaimCursor/NativePointerVisibilityArbiter.
	_target_retarget_actor = _TargetRetargetActor.new(self)
	add_child(_target_retarget_actor)

	# Story U-016 — wires the standalone BattleMenu (delivered by U-007~U-010,
	# never previously instantiated into a live battle — EPIC.md's own gap
	# finding: `grep -rn "BattleMenu.tscn" src/` hit only the scene file
	# itself before this story) into this real battle. Both Callables use
	# this project's established "unset means never blocked" idiom (see
	# CardPlaySession._authoritative_write_in_progress_check's own doc
	# comment for the same shape) — here both are always valid, bound
	# straight to BattleController's own real queries, never a screen-local
	# mirror of either.
	# 🔴 A freshly-instantiated BattleMenu defaults to Control.visible == true
	# (BattleMenu.tscn's root Control never sets visible = false, and this
	# project's own battle_menu_gating_test.gd hit the identical gotcha —
	# "it was red until this line was added", fixed there with an explicit
	# close() before the first open()). Without this line, EVERY real battle
	# would start with the menu fully visible over the board from frame one.
	# Deliberately NOT calling BattleMenu.close() here — that method also
	# calls get_tree().paused = false and CursorStateHost.resume_arbitration(),
	# and this menu was never actually opened yet (no matching
	# suspend_arbitration() has ever run for it), so calling its resume half
	# unpaired would be exactly the kind of un-paired call ADR-0005's own
	# suspend/resume discipline exists to catch. A direct visibility write is
	# the minimal, correct fix for what is actually a node-default problem,
	# not a state-machine one.
	_battle_menu.visible = false
	_battle_menu.controller = _controller
	# Story-002(AC8)— BattleMenu 的唯讀 EGM 狀態顯示讀取同一份已快取的值,不會
	# 再向 GameSettings 問第二次(與本畫面自己的 AC2/AC3 使用同一個事實來源)。
	_battle_menu.egm_enabled = _egm_enabled_for_this_battle
	_battle_menu.authoritative_write_in_progress_check = Callable()
	_battle_menu.forced_discard_in_progress_check = Callable(_controller, "has_pending_discard")
	# BattleMenu._on_end_phase_row_pressed() already calls
	# BattleController.end_faction_phase() itself before emitting this signal
	# (see that method's own doc comment: "the ONE place that can correctly
	# pick 'call the SAME driver _end_faction_phase_pressed() already uses'"
	# — this connection IS that pick). _end_faction_phase_pressed()'s own
	# 2026-09-24 guard update tolerates being entered with phase() already
	# ENEMY_ACTING for exactly this caller.
	_battle_menu.end_faction_phase_confirmed.connect(_end_faction_phase_pressed)
	# Story U-016 — proves the rejection path this screen's dispatch relies on
	# (AC-M16: pressing battle_menu during forced discard must NOT silently
	# do nothing) actually reaches this screen. 🔴 Disclosed gap, not silently
	# covered: this connection only RECORDS the rejection (see
	# diagnostic_last_menu_rejection_message() below) — it does not display
	# REJECTION_MESSAGE_FORCED_DISCARD/REJECTION_MESSAGE_AUTHORITATIVE_WRITE
	# anywhere on screen. Building a visible rejection banner is new UI
	# surface this story's four concrete actions do not list; see this
	# story's task report for why that was left as an explicit open item
	# rather than self-expanded into scope.
	_battle_menu.open_rejected.connect(_on_battle_menu_open_rejected)
	_battle_menu.objective_requested.connect(show_objective)
	# story-045:選單開啟時整棵樹暫停、_process 不跑,故以可見性變化即時換提示列。
	_battle_menu.visibility_changed.connect(_refresh_controls_hint.bind(true))
	# story-060:選單開啟(樹暫停、目標 Timer 停走)時收起開場目標框,免得蓋住「回到遊戲」列。
	_battle_menu.visibility_changed.connect(_on_battle_menu_visibility_for_objective)
	# audio-foundation story-003:取得場景級音效宿主並接 M2~M9;取不到(測試直接載入)靜默不接。
	var sfx_host: SfxPlayerHost = get_tree().get_first_node_in_group(SfxPlayerHost.GROUP_NAME) as SfxPlayerHost
	if sfx_host != null:
		sfx_host.bind_battle(_controller, _affinity_pool, _battle_menu)
		card_play_rejected.connect(sfx_host._on_card_play_rejected)
	# 離開確認框的「回主選單」:選單是 UI,不得持有或改戰役狀態
	# (.claude/rules/ui-code.md 第一條),所以「回滾本場累積記錄」由戰鬥畫面做,
	# 選單只呼叫這個 Callable。見 abandon_mission_to_title()。
	_battle_menu.return_to_title_callable = abandon_mission_to_title

	# Story 012 (格位資訊面板) — same "apply once, then re-apply on every
	# resize" discipline hud_layout_scaler.gd's own _ready() already
	# establishes for the rest of UILayer; see _apply_tile_info_panel_layout()'s
	# own doc comment for why this screen owns it directly rather than that
	# file.
	_apply_tile_info_panel_layout()
	get_window().size_changed.connect(_apply_tile_info_panel_layout)
	# story-046:開場目標(一次性、不吞輸入;確認鍵/點擊或逾時關閉)。
	_build_objective_overlay()
	show_objective()
	_build_phase_banner()
	_build_legend_panel()
	_battle_menu.legend_requested.connect(open_legend)

	_refresh_view()


## 寫一筆開局好感度記錄進 [member _affinity_pool],並在被拒絕時大聲
## [method @GlobalScope.push_error] —— 本專案已登記「靜默吞掉失敗的寫入」
## 是重複發作的失效形狀,此方法是唯一的檢查點,兩個呼叫端(靜態
## [constant AFFINITY_PATH] 灌入、戰役層 [member campaign_ledger_override]
## 重播)共用同一份,不得各自複製一份錯誤處理。刻意不用
## [method @GlobalScope.assert] —— 依 [code].claude/docs/coding-standards.md[/code]
## 2026-09-15 條目,assert() 失敗會讓函式回傳列舉序數 0,而
## [enum AffinityDataPool.WriteRejection] 的序數 0 正是
## [constant AffinityDataPool.WriteRejection.NONE](成功),會讓失敗的寫入
## 被靜默當成成功。
##
## [param failure_context] 只用於被拒絕時的錯誤訊息,讓兩個呼叫端各自的
## log 仍能分辨是哪一筆記錄被拒 —— 不影響寫入本身的邏輯。
func _apply_opening_affinity_record(
	pair: AffinityTypes.Pair, m: float, source: AffinityTypes.Source, failure_context: String
) -> void:
	var rejection: AffinityDataPool.WriteRejection = _affinity_pool.append_record(pair, m, source)
	if rejection != AffinityDataPool.WriteRejection.NONE:
		push_error(
			(
				"BattleScreen._ready: %s was REJECTED with WriteRejection code "
				+ "%d -- the opening board state will NOT reflect this record."
			) % [failure_context, rejection]
		)


func _process(_delta: float) -> void:
	if _load_failed:
		return

	# Story 012 (格位資訊面板) — captured unconditionally, every frame,
	# regardless of phase: see [member _tile_info_cursor_valid]'s own doc
	# comment for why this read must happen here and nowhere else.
	_tile_info_cursor_valid = CursorStateHost.is_current_target_valid()
	_track_forced_discard_arming()
	_tick_phase_banner(_delta)

	if _controller.phase() == BattleController.Phase.ENEMY_ACTING:
		_diagnostic_enemy_acting_process_frame_count += 1
		# Story 011 (U-T6) -- M1 audit
		# (docs/reviews/tactical-combat-m1-current-state-audit-2026-09-29.md):
		# "BattleState 本身不會被敵方回合中的輸入改動,但游標仍會照常隨滑鼠/
		# 方向鍵移動". _update_cursor_visual() below is the ONE place in this
		# file that calls _board_view.set_cursor() (see that method's own
		# body) -- not calling it here, every _process() frame phase() reads
		# ENEMY_ACTING (not just once when the phase is entered), is what
		# makes "cursor position does not change" hold for the whole stepped
		# enemy playback rather than only its first frame.
		#
		# This is also the ONLY fix in this file that covers the
		# KEYBOARD/GAMEPAD case: _input()'s own ENEMY_ACTING guard below stops
		# this screen's OWN dispatch, but it cannot stop CursorStateHost's
		# target from moving, because CursorNavigationApplier is a separate
		# Autoload-owned node that receives the same raw InputEvent
		# independently (see _handle_directional()'s own doc comment --
		# "two separate nodes receiving the same raw InputEvent"). Skipping
		# the call below freezes the DRAWN cursor regardless of what
		# CursorStateHost's internal target does underneath, which is the
		# only thing this screen is positioned to guarantee without editing
		# that Autoload.
	else:
		_update_cursor_visual()

	# story-047:扳機放開後解除閂鎖;戰鬥結束時圖例自動關閉。
	if _legend_trigger_down and not Input.is_action_pressed(&"battle_open_legend"):
		_legend_trigger_down = false
	if _legend_panel != null and _legend_panel.is_open() \
			and _controller.phase() == BattleController.Phase.FINISHED:
		close_legend()

	# story-045:提示列即時更新(此處是本檔唯一允許讀裝置權威的地方之一,見下方 Story U-013 註解)。
	_refresh_controls_hint()
	_refresh_end_action_button()

	# battle-hud story-004:變淡依目前高亮格(鍵盤/手把/滑鼠共用的那一格);新面板出現則自動恢復隱藏的介面。
	_restore_hud_if_new_panel_opened()
	_update_hud_overlap_fade()

	# Story U-013 (ADR-0005 機制六⑥, Implementation Note #1 quoted verbatim
	# below) — this screen's own [member Node.process_priority] is 100 (see
	# [method _init]), so this is the ONLY place in this file allowed to read
	# CursorStateHost.get_current_target() / is_current_target_valid() /
	# get_device_authority(). The battle_confirm KEY PRESS itself is captured
	# in _input() (see the _card_selecting_target branch there) only as a
	# pending flag, never acted on there:
	#
	#   "打牌確認若要讀「游標系統裁定後的狀態」(當前選了哪張卡、哪個目標、哪個
	#   裝置持權威),該讀取不得放在按鍵處理(_input / _unhandled_input)裡,
	#   必須放在 _process(priority=100)。"
	#   (story-u013-target-selection-and-highlight.md, Implementation Note #1)
	if _pending_target_confirm_press:
		_pending_target_confirm_press = false
		_apply_target_confirm_from_cursor_state()

	# Story U-014 (AC-U11) — same deferred-to-_process discipline as the block
	# above, for the exact same reason: collapse every battle_confirm press
	# dispatched within this one frame into a single BattleController.confirm()
	# call. See _card_confirm_pending_press's own doc comment.
	if _card_confirm_pending_press:
		_card_confirm_pending_press = false
		_apply_pending_card_confirm()

	_auto_end_faction_phase_if_no_unit_can_act()


# ---- story-045:提示列依狀態與裝置顯示 -----------------------------------------------
# 裝置分辨 = 甲案(管理者 2026-11-12 裁決):提示列自己記「最後按的是什麼」。
# 這個旗標只供顯示,不寫入任何遊戲狀態,不動 CursorTypes.Authority / ADR-0005。
var _hint_device_seen: int = -1
var _hint_device: ControlsHintContent.HintDevice = ControlsHintContent.HintDevice.KEYBOARD
var _hint_window_size: Vector2i = Vector2i.ZERO
var _hint_applied_key: String = ""


func _note_hint_device(event: InputEvent) -> void:
	if event is InputEventKey:
		if (event as InputEventKey).pressed and not (event as InputEventKey).echo:
			_hint_device_seen = ControlsHintContent.HintDevice.KEYBOARD
	elif event is InputEventJoypadButton:
		if (event as InputEventJoypadButton).pressed:
			_hint_device_seen = ControlsHintContent.HintDevice.GAMEPAD
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > 0.5:
			_hint_device_seen = ControlsHintContent.HintDevice.GAMEPAD
	elif event is InputEventMouseButton:
		_hint_device_seen = ControlsHintContent.HintDevice.MOUSE
	elif event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).relative != Vector2.ZERO:
			_hint_device_seen = ControlsHintContent.HintDevice.MOUSE


## 狀態映射的唯一一處(優先序依定稿第 6 節)。UI 其餘地方不得自行判斷提示列狀態。
func _current_hint_state() -> ControlsHintContent.HintState:
	var phase: BattleController.Phase = _controller.phase()
	if phase == BattleController.Phase.FINISHED:
		return ControlsHintContent.HintState.FINISHED
	if phase == BattleController.Phase.ENEMY_ACTING:
		return ControlsHintContent.HintState.ENEMY_PHASE
	if _controller.has_pending_discard():
		return ControlsHintContent.HintState.FORCED_DISCARD
	if _battle_menu != null and _battle_menu.is_open():
		return ControlsHintContent.HintState.MENU_OPEN
	if _card_confirming:
		return ControlsHintContent.HintState.CARD_CONFIRM
	if _card_selecting_target:
		return ControlsHintContent.HintState.CARD_TARGET
	if _card_selecting_from_hand:
		return ControlsHintContent.HintState.HAND_OPEN
	if _controller.selected_unit() != -1:
		return ControlsHintContent.HintState.UNIT_SELECTED
	return ControlsHintContent.HintState.NO_SELECTION


## [param force] 為 true 時不比對快取(視窗尺寸變動、選單可見性變動時用)。
## 只有從 [method _process] 呼叫時才會讀裝置權威(後備:從未按過任何鍵時)。
func _refresh_controls_hint(force: bool = false) -> void:
	if _controls_hint_label == null or _controller == null:
		return
	if not force:
		if _hint_device_seen >= 0:
			_hint_device = _hint_device_seen as ControlsHintContent.HintDevice
		elif CursorStateHost.get_device_authority() == CursorTypes.Authority.MOUSE:
			_hint_device = ControlsHintContent.HintDevice.MOUSE
		else:
			_hint_device = ControlsHintContent.HintDevice.KEYBOARD
	elif _hint_device_seen >= 0:
		_hint_device = _hint_device_seen as ControlsHintContent.HintDevice
	var state: ControlsHintContent.HintState = _current_hint_state()
	var size: Vector2i = _hint_window_size if _hint_window_size != Vector2i.ZERO else get_window().size
	var key: String = "%d|%d|%d|%d" % [int(state), int(_hint_device), size.x, size.y]
	if key == _hint_applied_key and not force:
		return
	_hint_applied_key = key
	_controls_hint_label.text = ControlsHintContent.fit_text(
		ControlsHintContent.segments_for(state, _hint_device),
		HudLayout.compact_hint_available_width(size),
		HudLayoutScaler.HUD_FONT, HudLayout.font_size(size))


## 2026-10-28 管理者試玩回饋第 2 點:「當我方沒有可移動角色的時候,應該要自動結束回合,
## 輪到對手移動」。我方階段中,只要沒有任何我方單位還做得了有意義的事
## ([method BattleController.has_unit_with_available_action] —— 第二輪回饋「腳色都移動後,
## 還是沒有自動結束回合」後,從「全員旗標用完」放寬為「移動已用、射程內無敵人也算完」),
## 就走與選單「結束回合」同一個驅動 [method _end_faction_phase_pressed]。
## 出牌中、強制棄牌中、攻擊確認框開著時不觸發 —— 這三種狀態都還在等玩家輸入。
## 選單開著時樹是暫停的,本方法根本不會被呼叫。
func _auto_end_faction_phase_if_no_unit_can_act() -> void:
	if _controller.phase() != BattleController.Phase.PLAYER_INPUT:
		return
	if _controller.is_card_play_in_progress() or _controller.has_pending_discard():
		return
	if _controller.has_unit_with_available_action():
		return
	_end_faction_phase_pressed()


func _input(event: InputEvent) -> void:
	if _load_failed:
		return
	_note_hint_device(event)
	# story-046 AC1:目標顯示中,確認鍵或滑鼠點擊即關閉;不消耗事件(不阻擋輸入)。
	if _objective_panel != null and _objective_panel.visible:
		if event.is_action_pressed(&"battle_confirm") or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed):
			hide_objective()
	# story-049 AC2b:我方回合橫幅被第一個玩家輸入(按下)關閉;不消耗事件、不 return。
	if _phase_banner_kind == PhaseBanner.PLAYER and _banner_dismiss_on_input(event):
		_hide_phase_banner()
	# story-047:圖例開啟時是模態(唯讀疊層):吞掉全部輸入,只放行「關閉」。
	# 放在 FINISHED 判斷之前,結果畫面期間圖例若仍開著也不會漏輸入(_process 會把它關掉)。
	if _legend_panel != null and _legend_panel.is_open():
		_handle_legend_open_input(event)
		return
	if _controller.phase() == BattleController.Phase.FINISHED:
		return

	# Story 011 (U-T6) -- ENEMY_ACTING freezes mouse tracking too, not only the
	# keyboard/gamepad dispatch guarded below: _last_mouse_window_pos is what
	# _apply_mouse_target_if_authoritative() (_TargetRetargetActor, every
	# frame) and _update_cursor_visual()'s own MOUSE branch both read. Letting
	# it keep advancing during the enemy's turn would not move the drawn
	# cursor (that is frozen separately by _process()'s own ENEMY_ACTING
	# branch, see its doc comment), but it WOULD make the cursor jump the
	# instant PLAYER_INPUT resumes, to wherever the mouse happened to end up
	# mid-playback -- freezing the raw position here keeps both consistent.
	if event is InputEventMouseMotion:
		# battle-hud story-002:滑鼠在猜測選擇器上時不更新游標用的滑鼠位置,
		# 否則游標會被拖離候選格、選擇器在被點到之前就消失。
		if _controller.phase() != BattleController.Phase.ENEMY_ACTING \
				and not _guess_mouse_over_selector((event as InputEventMouseMotion).position):
			_last_mouse_window_pos = (event as InputEventMouseMotion).position
		# 須在 _hover_hand_card() 之前判斷:它會 _refresh_view() 重建卡格,重建當下卡格尺寸還沒排好。
		_track_forced_discard_arming()
		if _discard_armed and _hand_bar.slot_index_at((event as InputEventMouseMotion).position) >= 0:
			_discard_card_hovered = true
		_hover_hand_card((event as InputEventMouseMotion).position, (event as InputEventMouseMotion).relative)
		return

	if event is InputEventMouseButton:
		# Story 011 (U-T6) -- a click during the enemy's turn must not reach
		# _handle_mouse_button() at all. BattleController.click_tile()'s own
		# deeper phase guard already rejects the GAMEPLAY effect (M1 audit),
		# but _handle_mouse_button() ALSO writes _last_mouse_window_pos as its
		# first statement -- same freeze reasoning as the motion branch above.
		if _controller.phase() != BattleController.Phase.ENEMY_ACTING:
			# battle-hud story-002:點在猜測選擇器按鈕上的點擊歸按鈕自己處理
			# (Button.pressed),不得同時當成棋盤點擊。
			if not _guess_mouse_over_selector((event as InputEventMouseButton).position) \
					and not _mouse_over_relation_toggle((event as InputEventMouseButton).position) \
					and not _mouse_over_hud_action_buttons((event as InputEventMouseButton).position):
				_handle_mouse_button(event as InputEventMouseButton)
		return

	# InputEventAction:只會來自 [method _dispatch_mouse_action](滑鼠點擊換算的確認/取消)。
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion or event is InputEventAction:
		# relation-minimap story-001:開/關關係圖,管理者 2026-10-28 裁決「我方階段隨時可開」,
		# 故放在攻擊確認面板與強制棄牌這兩個吞鍵分支【之前】—— 否則那兩種情況按不到。
		# 切換後 return,R 不會再傳給那兩個分支。僅顯示,不暫停棋盤;開著時其餘輸入照常。
		# 鍵盤 echo 一律忽略;敵方回合只能關、不能開(見 _relation_minimap_can_open)。
		# battle-hud story-004 AC2:一鍵隱藏/恢復全部戰鬥介面(鍵盤 H / 手把左搖桿按下)。
		# 與關係圖鍵同理放在吞鍵分支之前;echo 忽略。
		# story-047:圖例專用鍵(L / 左扳機)。放在 H/R 檢查之前;敵方回合也可開。
		if event.is_action(&"battle_open_legend"):
			if _legend_toggle_edge(event):
				open_legend()
			return

		if event.is_action(&"battle_toggle_hud"):
			if event is InputEventKey and (event as InputEventKey).echo:
				return
			if event.is_pressed():
				_toggle_hud_hidden()
				return

		if event.is_action(&"battle_toggle_relation_map"):
			if event is InputEventKey and (event as InputEventKey).echo:
				return
			if event.is_pressed():
				_toggle_relation_minimap()
				return

		# Story U-016 — battle_menu is checked BEFORE even the S4 (forced
		# discard) branch below, deliberately: AC-M16 requires that pressing
		# battle_menu DURING forced discard still produce an OBSERVABLE
		# rejection ("請先完成棄牌", distinguishable from AC-M8's authoritative-
		# write rejection) — not silence. That rejection message is
		# BattleMenu.open()'s OWN responsibility (it checks
		# forced_discard_in_progress_check/authoritative_write_in_progress_check
		# internally and emits open_rejected with the right message — wired in
		# _ready()), so this screen must let the press REACH open() in every
		# state, rather than the S4 branch below silently swallowing it the
		# way it already silently swallows battle_open_hand during S4 (that
		# one IS meant to be a silent no-op — Z2 is already forced open, there
		# is nothing to reject; battle_menu is different, because opening the
		# menu is a real, distinct action S4 must explicitly refuse, not just
		# ignore).
		if event.is_action_pressed(&"battle_menu"):
			_handle_battle_menu_pressed()
			return

		# Story 011 (U-T6) -- M1 audit
		# (docs/reviews/tactical-combat-m1-current-state-audit-2026-09-29.md):
		# "_input(event) 頂部只擋 _load_failed 與 phase()==FINISHED,沒有對
		# ENEMY_ACTING 的頂層檢查". Deliberately placed AFTER the battle_menu
		# check immediately above, not before it: Story U-016 already
		# established (see that check's own doc comment) that opening the
		# menu is a real, distinct action that must reach BattleMenu.open()
		# and be explicitly accepted or rejected BY IT in every phase -- and
		# _end_faction_phase_pressed() already tolerates being re-entered
		# while phase() is ALREADY ENEMY_ACTING (its own 2026-09-24 comment),
		# so battle_menu reaching open() mid-enemy-playback is existing,
		# tested behavior this guard must not break.
		#
		# Everything below this line, by contrast -- forced discard,
		# battle_open_hand, the board move/attack path, hand/target
		# navigation, card confirm/cancel -- is board or card interaction
		# with no equivalent "let it through so it can reject itself" design.
		# Returning here before any of it runs is what keeps the visual
		# freeze _process()'s own ENEMY_ACTING branch enforces (see that
		# method) from being undone by a stray write the same frame a
		# keyboard/gamepad event arrives; it does not change gameplay
		# outcomes either way, since BattleController.click_tile()'s own
		# deeper phase guard already rejected them (M1 audit), but it closes
		# the "cursor moves anyway" visible gap that guard does not cover.
		if _controller.phase() == BattleController.Phase.ENEMY_ACTING:
			return

		# Story U-015 (強制棄牌 S4) — takes priority over EVERYTHING else in
		# this dispatch, including battle_open_hand (Z2 is already forced
		# open by _refresh_view()'s own HandBar.render() call — this key does
		# nothing) and the normal board move/attack path below (blocked
		# entirely, matching card-play's own AC-14 precedent: "永遠可以選擇
		# 不打" vs "強制棄牌是阻塞的" — the player can refuse to PLAY a card,
		# never to DISCARD one). Polls BattleController.has_pending_discard()
		# directly rather than a screen-local mirror — per this story's own
		# explicit instruction not to build a second flag alongside the
		# existing CardDeck._pending_discard -> BattleController chain.
		if _controller.has_pending_discard():
			_handle_forced_discard_input(event)
			return

		# Story U-013 — `battle_open_hand` (S0<->S1) is checked before anything
		# else regardless of card-play state, mirroring the Interaction Map's
		# own framing of it as a toggle rather than a step-scoped action.
		if event.is_action_pressed(&"battle_open_hand"):
			_handle_open_hand_pressed()
			return

		# AC-14 (`card_play_session.gd`'s own class doc comment, point 2: "打牌
		# 介面開啟中不得發起攻擊") — the pre-existing board move/attack path
		# below is reachable ONLY while no card-play session is open. This is
		# the first caller to actually close that documented gap; before this
		# story nothing in src/ gated BattleController.click_tile() on
		# is_card_play_in_progress() at all.
		if not _controller.is_card_play_in_progress():
			_handle_directional(event)
			# battle-hud story-002:猜測選擇器循環鍵(鍵盤 X / 手把 Y)。
			if event.is_action_pressed(&"battle_guess_cycle"):
				_handle_guess_cycle()
				return
			if event.is_action_pressed(&"battle_confirm"):
				# 選擇器上的確認 = 鎖定猜測並揭曉,消耗這次按鍵;跳過或不適用則照常。
				if _handle_guess_confirm():
					return
				_confirm_at_cursor()
				return
			# Story 011 (U-T8, M1 audit 2026-09-29) — "主動結束單一單位" had no
			# player-triggerable path at all (distinct from `battle_end_phase`'s
			# own dead-action history immediately below: that one ends the WHOLE
			# faction's turn and was deliberately moved to a menu row per
			# `design/ux/battle-menu.md`'s own stated reason, "免得太容易被玩家
			# 誤觸,白白浪費一回合" — ending a SINGLE unit's turn is lower-stakes
			# and, per `tactical-combat-screen.md` 7.1's Interaction Map, grouped
			# with the other direct-key per-unit actions (move/confirm/cancel/
			# jump-target), not with the menu-gated whole-phase action. Reusing
			# the already-dead, zero-bound `battle_end_phase` action for this
			# different meaning was deliberately NOT done — that action's fate
			# is `battle-menu.md`'s own BM-1, owned by 戰棋系統(#4)/
			# `lead-programmer`, not decided by this story). Gated inside this
			# `is_card_play_in_progress()`-guarded block for the same reason
			# `battle_confirm`'s board-attack path is: AC-14 already forbids
			# initiating a board action while a card-play interaction is open.
			# [method BattleController.end_unit_turn] is called with whatever
			# [method BattleController.selected_unit] returns right now
			# (`-1` when nothing is selected) rather than this screen caching a
			# separate `_selected_unit_id` field — [TurnOrder]'s own
			# `_is_actionable()` already treats `-1` as "not actionable" and
			# rejects cleanly (see [method _handle_end_unit_turn_result]'s doc
			# comment), so there is no separate "nothing selected" guard to
			# duplicate here.
			if event.is_action_pressed(&"battle_end_unit_turn"):
				_perform_end_unit_turn()
				return
			# 2026-10-28 管理者試玩回饋:「選了腳色後,按滑鼠右鍵,應該要能取消選取」。
			# 右鍵經 _dispatch_mouse_action 變成 battle_cancel,Esc/B 同一條路。
			if event.is_action_pressed(&"battle_cancel") and _controller.selected_unit() != -1:
				_controller.deselect()
				_refresh_view()
				return
			# Story U-016 — the battle_end_phase keypress dispatch that used to
			# live here is removed (project.godot's battle_end_phase action
			# keeps existing with zero bindings, per Implementation Note 1 —
			# see [method _handle_open_hand_pressed]'s neighboring [method
			# _handle_battle_menu_pressed] doc comment for the new path:
			# ending the turn is now exclusively a menu row, reached via
			# battle_menu -> BattleMenu.open() -> native row navigation/press
			# -> [signal BattleMenu.end_faction_phase_confirmed] ->
			# [method _end_faction_phase_pressed] (connected in [method _ready]).
			return

		if _card_selecting_from_hand:
			_handle_hand_navigation(event)
			if event.is_action_pressed(&"battle_confirm"):
				_confirm_selected_card()
				return
			# 2026-10-29 試玩實測:原本這裡自己呼叫 cancel(),漏了把 BOARD_TILE 登記回去,
			# Esc/右鍵收手牌後方向鍵整場移不動游標。改走 C 鍵那條已正確的收手牌路徑。
			if event.is_action_pressed(&"battle_cancel"):
				_handle_open_hand_pressed()
				return
			return

		# Story U-013 (ADR-0005 機制六) — S2/S2p/S2q target-selection input.
		# Directional ui_up/ui_down/ui_left/ui_right are DELIBERATELY not
		# matched anywhere in this branch: those are NAVIGATION-class ui_*
		# actions (CursorTypes.NAVIGATION_ACTIONS), so CursorStateHost's own
		# _input()/機制六①③ pipeline already buffers and applies them via
		# this screen's own cursor_navigate() (registered in
		# _confirm_selected_card() below) — battle_screen.gd must not also
		# consume them here, or the event would never reach CursorStateHost's
		# _input() at all (both are separate nodes receiving the same raw
		# InputEvent; nothing here calls accept_event()/set_input_as_handled(),
		# so simply not matching the event is enough to let it propagate).
		if _card_selecting_target:
			if event.is_action_pressed(&"battle_next_target"):
				_target_jump_requested = true
				_target_jump_forward = true
				return
			if event.is_action_pressed(&"battle_prev_target"):
				_target_jump_requested = true
				_target_jump_forward = false
				return
			if event.is_action_pressed(&"battle_confirm"):
				# Implementation Note #1 — captured as a pending flag ONLY;
				# see _process()'s own comment for where this is actually
				# read (never here).
				_pending_target_confirm_press = true
				return
			if event.is_action_pressed(&"battle_cancel"):
				_controller.cancel()
				_handle_target_selection_cancel_transition()
				_refresh_view()
				return
			return

		# Story U-014 — S3 (CONFIRMING). Confirm and cancel both dispatch
		# here; AC-U5 (全手把路徑): both battle_confirm/battle_cancel already
		# carry keyboard+gamepad bindings, and neither this branch nor
		# _handle_mouse_button() wires any mouse interaction for S3, so there
		# is no mouse-only path to close off.
		if _card_confirming:
			if event.is_action_pressed(&"battle_confirm"):
				# AC-U11 — captured as a pending flag ONLY; see
				# _apply_pending_card_confirm()'s own doc comment for why
				# this must not call _controller.confirm() synchronously here.
				_card_confirm_pending_press = true
				return
			if event.is_action_pressed(&"battle_cancel"):
				_controller.cancel()
				_handle_card_confirm_cancel_transition()
				_refresh_view()
				return
			return


## Pure, node-independent helper: clamps [param cell] moved by [param delta]
## to stay inside the board. Extracted as a [code]static[/code] function per
## the task brief ("若能把任何一段邏輯抽成不依賴節點的純函式,請抽出來並補測試")
## so directional-cursor clamping is testable headless without a live window
## or [InputEvent] — see [code]tests/unit/ui/battle_screen_cursor_test.gd[/code].
static func clamp_cursor_move(cell: Vector2i, delta: Vector2i) -> Vector2i:
	var moved: Vector2i = cell + delta
	return Vector2i(
		clampi(moved.x, 0, BoardCoords.BOARD_COLS - 1),
		clampi(moved.y, 0, BoardCoords.BOARD_ROWS - 1)
	)


## Story U-013, AC-U3 (`design/ux/skill-card-play.md` Interaction Map: 「跳到
## 上/下一個合法目標」)— orders [param unit_ids] by board position, ascending
## row ([code]y[/code]) first, then ascending column ([code]x[/code]) within a
## row ("先列後行"). Pure and node-independent: [param positions] is an
## already-resolved lookup (built by the caller from whatever source it has —
## a live [BattleState] in production, a hand-built [Dictionary] in a test),
## never a live [BattleState] reference itself, so this is testable without a
## scene or node.
##
## 🔴 [b]Determinism comes from the sort key, never from [param unit_ids]'s
## own incoming order[/b] — this project has a registered failure pattern for
## mistaking a container's traversal/hash order for a stable enumeration
## order ([code]relying_on_container_iteration_order[/code],
## [code]docs/registry/architecture.yaml[/code]). Two calls with the same ids
## in a DIFFERENT starting order produce the IDENTICAL result, because every
## id is re-keyed by its own board position before any comparison happens —
## see [code]tests/integration/ui/card_target_selection_test.gd[/code]'s
## [code]test_jump_order_identical_across_repeated_runs[/code] for the
## executed proof, not merely this comment's claim.
##
## [b]The sort key is (y, x, id) — [param unit_ids] itself as the tertiary
## tiebreaker — not just (y, x)[/b]. Two units can never legally share a board
## cell (occupancy is an enforced invariant elsewhere in this codebase), so a
## (y, x) collision cannot occur for a real [method
## BattleController.legal_targets] result today; adding [code]id[/code] as a
## third key costs nothing for that case (never consulted, since y/x alone
## already decide it) and removes the one input shape — a caller passing two
## entries at an identical position, e.g. malformed test data — where a
## (y, x)-only comparator would have to declare them "equal" and hand the
## outcome to [method Array.sort_custom]'s own internal tie-breaking, which
## this project does not treat as a documented, reasoned-about contract.
static func sort_targets_by_position(
	unit_ids: Array[int], positions: Dictionary[int, Vector2i]
) -> Array[int]:
	var sorted_ids: Array[int] = unit_ids.duplicate()
	sorted_ids.sort_custom(
		func(a: int, b: int) -> bool:
			var pos_a: Vector2i = positions[a]
			var pos_b: Vector2i = positions[b]
			if pos_a.y != pos_b.y:
				return pos_a.y < pos_b.y
			if pos_a.x != pos_b.x:
				return pos_a.x < pos_b.x
			return a < b
	)
	return sorted_ids


## Story U-013, AC-U3 — steps one entry forward ([param forward] true,
## [code]Tab[/code]/RB) or backward ([param forward] false,
## [code]Shift+Tab[/code]/LB) through [param sorted_ids] (already ordered by
## [method sort_targets_by_position]), wrapping around at either end so the
## 6th forward jump from a 5-target set returns to the 1st. Returns
## [code]-1[/code] if [param sorted_ids] is empty (nothing to jump to).
##
## [param current_id] not being found in [param sorted_ids] (e.g. the cursor
## has not landed on any target yet) is treated as "start from the first
## entry going forward, or the last entry going backward" rather than an
## error — this is a legitimate first-press case, not a caller mistake.
static func next_target_id(current_id: int, sorted_ids: Array[int], forward: bool) -> int:
	if sorted_ids.is_empty():
		return -1
	var index: int = sorted_ids.find(current_id)
	if index == -1:
		return sorted_ids[0] if forward else sorted_ids[sorted_ids.size() - 1]
	var step: int = 1 if forward else -1
	var next_index: int = posmod(index + step, sorted_ids.size())
	return sorted_ids[next_index]


## story-052:把控制器回傳的「被擋集合」(純幾何、含空格)篩成「有存活敵兵站著的格」,
## 保留原順序。只在顯示層做;存活判定取自 [method BattleState.units_of](已排除死者)。
func _filter_blocked_to_enemy_cells(blocked: Array[Vector2i]) -> Array[Vector2i]:
	var enemy_cells: Dictionary = {}
	for enemy: Unit in _state.units_of(Unit.Faction.ENEMY):
		enemy_cells[_state.position_of(enemy.id)] = true
	var result: Array[Vector2i] = []
	for cell: Vector2i in blocked:
		if enemy_cells.has(cell):
			result.append(cell)
	return result


## Returns every cell of [param source] that does not appear in
## [param excluded], preserving [param source]'s existing order. Static and
## public purely so it is unit-testable without standing up a whole screen.
##
## Used by [method _refresh_view] to keep the three highlight layers
## mutually exclusive — see the comment there for why the layers are made
## disjoint rather than stacked. This is a display-composition helper, not a
## rules query: it never asks what is legal, it only partitions arrays that
## [BattleController] already decided the contents of.
##
## [param excluded] is loaded into a [Dictionary] used as a set, so this is
## O(n+m) rather than O(n*m); [param source]'s order is taken from the
## caller and never re-sorted here, which is what makes the result stay in
## [BattleController]'s documented ascending (y, x) order.
static func cells_excluding(
	source: Array[Vector2i], excluded: Array[Vector2i]
) -> Array[Vector2i]:
	var excluded_set: Dictionary = {}
	for cell: Vector2i in excluded:
		excluded_set[cell] = true

	var result: Array[Vector2i] = []
	for cell: Vector2i in source:
		if not excluded_set.has(cell):
			result.append(cell)
	return result


## Story U-013 — partitions every unit's position (both factions) into the
## two arrays [method BoardView.set_card_target_highlights] expects: every id
## in [param legal_ids] becomes "legal" (outline only); every OTHER id present
## in [param unit_positions] becomes "illegal" (outline+X); an empty tile
## (no entry in [param unit_positions] at all) is the third, undrawn state,
## simply never emitted — matches that method's own "absence of any mark IS
## that state" convention. Presentation composition only, same contract as
## [method cells_excluding] immediately above: [param legal_ids] is decided
## by [method BattleController.legal_targets], never re-derived here.
static func card_target_highlight_cells(
	legal_ids: Array[int], unit_positions: Dictionary[int, Vector2i]
) -> Dictionary:
	var legal_set: Dictionary = {}
	for id: int in legal_ids:
		legal_set[id] = true

	var legal_cells: Array[Vector2i] = []
	var illegal_cells: Array[Vector2i] = []
	for id: int in unit_positions:
		if legal_set.has(id):
			legal_cells.append(unit_positions[id])
		else:
			illegal_cells.append(unit_positions[id])
	return {"legal": legal_cells, "illegal": illegal_cells}


## Maps an [enum AffinityLineStatus.State] to the display-only [enum
## BoardView.LineTone] vocabulary [method BoardView.set_affinity_lines]
## expects. [BoardView] deliberately does not know about
## [AffinityLineStatus] (see that class's own doc comment on why it keeps its
## own enum), so this screen — the one class allowed to know both sides — is
## where the mapping lives. A [code]match[/code] rather than an index cast:
## the two enums are not guaranteed to share ordinal order, and a cast would
## silently produce the wrong tone (or a range error) the moment either enum
## gains or reorders a value.
##
## 🔴 Story relation-minimap/002 (AC-P7): this is THE single place that turns an
## [AffinityLineStatus] into (shape, tone, symbol). Shape comes from the
## RELATION ([member AffinityLineStatus.polarity]: POSITIVE = solid, NEGATIVE
## = zigzag); tone and symbol come from the EFFECT ([member
## AffinityLineStatus.state]). Returns an EMPTY dictionary for a zero-effect
## ([constant AffinityLineStatus.State.NEUTRAL]) status — callers must skip it
## (R3: the board does not draw zero-effect lines at all). Keys:
## [code]"shape"[/code] ([enum BoardView.LineShape]), [code]"tone"[/code]
## ([enum BoardView.LineTone]), [code]"symbol"[/code] ([enum
## BoardView.LineSymbol]).
static func line_style_for(status: AffinityLineStatus) -> Dictionary:
	var tone: BoardView.LineTone
	var symbol: BoardView.LineSymbol
	match status.state:
		AffinityLineStatus.State.POSITIVE:
			tone = BoardView.LineTone.POSITIVE
			symbol = BoardView.LineSymbol.PLUS
		AffinityLineStatus.State.NEGATIVE:
			tone = BoardView.LineTone.NEGATIVE
			symbol = BoardView.LineSymbol.MINUS
		_:
			return {}
	return {"shape": line_shape_for(status), "tone": tone, "symbol": symbol}


## The single RELATION -> shape conversion (R1): POSITIVE polarity = solid,
## NEGATIVE = zigzag. Split out of [method line_style_for] because the relation
## minimap also draws zero-effect lines (R4), for which [method line_style_for]
## returns an empty dictionary — yet their shape must still come from this same
## function, not a second copy. [method line_style_for] calls it too.
static func line_shape_for(status: AffinityLineStatus) -> BoardView.LineShape:
	if status.polarity == AffinityLink.Polarity.POSITIVE:
		return BoardView.LineShape.SOLID
	return BoardView.LineShape.ZIGZAG


## Story U-011 — maps [param category] to the display-only
## [enum HandBar.SlotKind] Z1 needs. Mirrors [method line_style_for]'s existing
## mapping-function placement convention immediately above: this class is the
## one allowed to know both the gameplay enum ([enum Card.Category]) and the
## UI enum ([enum HandBar.SlotKind]); [HandBar] itself never references
## [Card] (see that file's own class doc comment).
##
## 🔴 [b]2026-09-17 coordinator review finding, addressed here[/b]: both of
## [enum Card.Category]'s CURRENT values are matched explicitly rather than
## letting a bare [code]_:[/code] wildcard cover the second one — [Card]'s own
## class doc comment explicitly anticipates a THIRD category (乙類) being
## added later ("Adding it later means adding a third [enum Category] value
## and its own fields"). The wildcard branch is unreachable today ([enum
## Card.Category] only has two members, so this is a forward-looking fix, not
## a fix to an active bug) but exists so that day does not silently draw an
## unrecognized category as 甲類 with zero signal — the same failure SHAPE
## (an unexpected input silently producing a plausible-looking output) as the
## `.claude/docs/coding-standards.md` 2026-09-15 `assert()` ruling, though not
## the same mechanism: unlike that ruling's enum (where ordinal 0 doubles as
## a real rejection code), [enum HandBar.SlotKind] has no "rejection" value to
## accidentally masquerade as — a display fallback to 甲類's shape is a
## reasonable degraded choice for a UI component that must never crash or
## block the game thread. What must not happen is for that fallback to stay
## SILENT once a third category exists, so [method push_error] fires before
## returning it — loud in logs, not loud enough to block rendering.
static func hand_bar_slot_kind_for(category: Card.Category) -> HandBar.SlotKind:
	match category:
		Card.Category.TEMPORARY_STAT_MODIFIER:
			return HandBar.SlotKind.TEMPORARY_MODIFIER
		Card.Category.PERMANENT_AFFINITY_WRITE:
			return HandBar.SlotKind.PERMANENT_WRITE
		# story-030:直傷與合擊同為「傷敵」(三角),補血為十字。
		Card.Category.DIRECT_DAMAGE, Card.Category.COMBO_DAMAGE:
			return HandBar.SlotKind.DAMAGE
		Card.Category.HEAL:
			return HandBar.SlotKind.HEAL
		_:
			push_error(
				"BattleScreen.hand_bar_slot_kind_for: unmapped Card.Category %s -- Z1 falls back to 甲類's shape, but this is now logged rather than silent"
				% category
			)
			return HandBar.SlotKind.TEMPORARY_MODIFIER


## Story U-011 — maps an entire hand (as returned by [method CardDeck.hand])
## to the [code]Array[HandBar.SlotKind][/code] [method HandBar.render]
## expects, preserving [param hand]'s order. [method CardDeck.hand]'s own doc
## comment guarantees the array it returns is already a fresh copy, never a
## live reference, so no further defensive copy is needed here.
static func hand_bar_slot_kinds(hand: Array[Card]) -> Array[HandBar.SlotKind]:
	var result: Array[HandBar.SlotKind] = []
	for card: Card in hand:
		result.append(hand_bar_slot_kind_for(card.category))
	return result


## Story U-011 — maps [param phase] to the display-only
## [enum HandBar.Availability] Z1's S5 channel needs.
## [constant BattleController.Phase.FINISHED] folding into
## [constant HandBar.Availability.LOCKED] — not just
## [constant BattleController.Phase.ENEMY_ACTING] — is a 2026-09-17
## [b]coordinator[/b] ruling (not a manager ruling — this project
## distinguishes the two explicitly), grounded in
## [code]design/ux/skill-card-play.md[/code]'s own S5 row wording: "不可用 ——
## 現在不是你的回合/結算中". "結算中" already covers more than
## [constant BattleController.Phase.ENEMY_ACTING] alone in the spec's own
## text, so folding FINISHED in here is not a widening of the literal S5
## definition — a FINISHED battle displaying its hand as usable would be a
## plain error regardless of how S5 is scoped.
static func availability_for(phase: BattleController.Phase) -> HandBar.Availability:
	if phase == BattleController.Phase.PLAYER_INPUT:
		return HandBar.Availability.NORMAL
	return HandBar.Availability.LOCKED


## Converts a list of [AffinityLineStatus] into the
## [code]{"from": Vector2i, "to": Vector2i, "tone": int, "shape": int, "symbol": int}[/code] dictionaries
## [method BoardView.set_affinity_lines] expects, reading both endpoints from
## [param positions] — deliberately NOT from any live [BattleState]. This is
## what lets a caller pass a hypothetical layout (e.g.
## [method AffinityPhiProvider.positions_with]) and get preview lines back
## that reflect a move that has not actually happened yet (see
## [method _refresh_view]'s Mode A). A status whose [member
## AffinityLineStatus.unit_id] or [member AffinityLineStatus.partner_id] is
## absent from [param positions] is silently skipped — matches
## [AffinityRules]'s own "absence means dead or off the board" convention,
## and a caller building [param positions] from a live snapshot can never
## produce such a status in the first place, so this only guards a
## caller-constructed [param positions] that omits an entry.
static func affinity_line_dicts(
	statuses: Array[AffinityLineStatus], positions: Dictionary[int, Vector2i]
) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for status: AffinityLineStatus in statuses:
		if not positions.has(status.unit_id) or not positions.has(status.partner_id):
			continue
		var style: Dictionary = line_style_for(status)
		if style.is_empty():
			continue  # zero effect: not drawn on the board (R3)
		result.append({
			"from": positions[status.unit_id],
			"to": positions[status.partner_id],
			"tone": style["tone"],
			"shape": style["shape"],
			"symbol": style["symbol"],
		})
	return result


## Projected HP after taking [param damage], floored at 0 — the same floor
## [method CombatRules.damage] itself already applies to the damage value, so
## this can never disagree with the number the settlement path will actually
## produce.
static func projected_hp(current_hp: int, damage: int) -> int:
	return maxi(0, current_hp - damage)


## Formats [constant TEXT_AFFINITY_PREVIEW_FORMAT] for Mode A of
## [method _refresh_view] — "if I move here, my bonus changes from X to Y".
static func format_affinity_preview(current_bonus: int, preview_bonus: int) -> String:
	return Loc.localize(TEXT_AFFINITY_PREVIEW_FORMAT) % [current_bonus, preview_bonus]


## Formats [constant TEXT_AFFINITY_CURRENT_FORMAT] for Mode B of
## [method _refresh_view] — cursor resting on a linked unit, no move in
## progress.
static func format_affinity_current(bonus: int) -> String:
	return Loc.localize(TEXT_AFFINITY_CURRENT_FORMAT) % bonus


## story-032 —— 畫面上實際顯示的減傷值。[param phi_def] 為該單位(或假設位置)的好感度 Φ,
## [param lone] 為戊獨行減傷;兩者組合一律走 [method CombatRules.guard] /
## [method CombatRules.guard_total](不在 UI 重寫公式)。隱藏好感度時只算獨行部分
## (管理者 2026-10-30 裁決:獨行不是好感度)。
static func displayed_guard(phi_def: int, lone: int, hide_affinity: bool, tuning: CombatTuning = null) -> int:
	if hide_affinity:
		return CombatRules.guard_total(0, lone, tuning)
	return CombatRules.guard_total(CombatRules.guard(phi_def), lone, tuning)


## story-032 AC1 —— 單一減傷值的文字;0 回傳空字串。沿用 story-031 AC6 的兩個字串鍵。
static func format_guard_value(shown: int) -> String:
	if shown > 0:
		return Loc.localize(&"battle.attack_confirm.guard_format") % shown
	if shown < 0:
		return Loc.localize(&"battle.attack_confirm.guard_penalty_format") % absi(shown)
	return ""


## story-032 AC2 —— 「減傷 x→y」;移動前後皆為 0 時回傳空字串。
static func format_guard_move(current: int, preview: int) -> String:
	if current == 0 and preview == 0:
		return ""
	return Loc.localize(&"battle.hud.guard_move_format") % [current, preview]


## story-040 AC3 —— 把攻擊受阻原因轉成資訊卡的整行「攻擊：原因」;NONE 回空字串(不顯示)。
## 文案走在地化,不寫死。
static func format_attack_reason_line(reason: CombatRules.AttackBlockReason) -> String:
	var key: StringName
	match reason:
		CombatRules.AttackBlockReason.ACTION_SPENT:
			key = TEXT_TILE_INFO_ATTACK_REASON_ACTION_SPENT
		CombatRules.AttackBlockReason.OUT_OF_RANGE:
			key = TEXT_TILE_INFO_ATTACK_REASON_OUT_OF_RANGE
		CombatRules.AttackBlockReason.TOO_CLOSE:
			key = TEXT_TILE_INFO_ATTACK_REASON_TOO_CLOSE
		CombatRules.AttackBlockReason.LOS_BLOCKED:
			key = TEXT_TILE_INFO_ATTACK_REASON_LOS_BLOCKED
		_:
			return ""
	return Loc.localize(TEXT_TILE_INFO_ATTACK_LINE_FORMAT) % Loc.localize(key)


## story-032 AC2/AC3 —— 左下資訊列:好感度文字(可能因隱藏而為空)與減傷文字(可能為空)以雙空白相接。
static func compose_info_line(affinity_text: String, guard_text: String) -> String:
	if affinity_text == "":
		return guard_text
	if guard_text == "":
		return affinity_text
	return affinity_text + "  " + guard_text


## story-032 —— 我方單位 [param unit_id] 站在 [param tile] 時的顯示減傷。
## [param hypo_positions] 為「該單位站在 tile 時」的位置表(現況就傳 [method AffinityPhiProvider.positions])。
## Φ 取 [method AffinityRules.bonus_for_at],獨行取 [method BattleState.lone_guard_if_at]。
func _displayed_guard_at(
		unit_id: int, tile: Vector2i, hypo_positions: Dictionary[int, Vector2i]
) -> int:
	var phi_def: int = AffinityRules.bonus_for_at(unit_id, tile, hypo_positions, _phi.links(), _state.affinity_tuning, _phi.wear_callable())
	var lone: int = _state.lone_guard_if_at(unit_id, tile)
	return displayed_guard(phi_def, lone, _hide_affinity_display_for_this_battle, _state.combat_tuning)


## Formats [constant TEXT_DAMAGE_PREVIEW_FORMAT] for Mode C of
## [method _refresh_view] — cursor on an attackable enemy.
static func format_damage_preview(damage: int, target_hp: int, target_hp_after: int) -> String:
	return Loc.localize(TEXT_DAMAGE_PREVIEW_FORMAT) % [damage, target_hp, target_hp_after]


## Story 012 (格位資訊面板) — terrain-character display name. Falls back to
## [constant TEXT_TILE_INFO_TERRAIN_UNKNOWN] for any character not in
## [constant Board.TERRAIN_TABLE] — [Board] itself already [method push_error]s
## for an unregistered character ([method Board.get_terrain] /
## [method Board.get_move_cost]'s own doc comments); this function still has
## to produce SOME localized text rather than crash the panel.
static func terrain_display_name(terrain_char: String) -> String:
	match terrain_char:
		Board.TERRAIN_OPEN:
			return Loc.localize(TEXT_TILE_INFO_TERRAIN_OPEN)
		Board.TERRAIN_BRUSH:
			return Loc.localize(TEXT_TILE_INFO_TERRAIN_BRUSH)
		Board.TERRAIN_FALLEN_LOG:
			return Loc.localize(TEXT_TILE_INFO_TERRAIN_FALLEN_LOG)
		_:
			return Loc.localize(TEXT_TILE_INFO_TERRAIN_UNKNOWN)


## Story 012 — maps [enum TurnOrder.ActionState] to its localized display
## label (story-004's four states plus the defensive [constant
## TurnOrder.ActionState.NOT_FOUND] fifth value — see that enum's own doc
## comment). [constant TurnOrder.ActionState.NOT_FOUND] should never actually
## reach this function for an occupant resolved via [method BattleState.unit_at]
## (same forward-looking-wildcard discipline as [method hand_bar_slot_kind_for]
## above), but is mapped explicitly rather than falling through silently.
static func action_state_display_name(state: TurnOrder.ActionState) -> String:
	match state:
		TurnOrder.ActionState.NONE_USED:
			return Loc.localize(TEXT_TILE_INFO_STATE_NONE_USED)
		TurnOrder.ActionState.ATTACK_ONLY:
			return Loc.localize(TEXT_TILE_INFO_STATE_ATTACK_ONLY)
		TurnOrder.ActionState.MOVE_ONLY:
			return Loc.localize(TEXT_TILE_INFO_STATE_MOVE_ONLY)
		TurnOrder.ActionState.DONE:
			return Loc.localize(TEXT_TILE_INFO_STATE_DONE)
		_:
			return Loc.localize(TEXT_TILE_INFO_STATE_NOT_FOUND)


## [constant Board.MOVE_COST_UNKNOWN_TERRAIN] (-1) is an explicit-failure
## sentinel, never a legitimate cost (coordinator dispatch, 2026-10-15) — this
## line must never print "-1" to the player as if it were a real cost.
static func format_tile_info_cost_line(cost: int) -> String:
	if cost == Board.MOVE_COST_UNKNOWN_TERRAIN:
		return Loc.localize(TEXT_TILE_INFO_COST_UNKNOWN)
	return Loc.localize(TEXT_TILE_INFO_COST_LINE_FORMAT) % cost


static func format_tile_info_terrain_line(terrain_char: String) -> String:
	return Loc.localize(TEXT_TILE_INFO_TERRAIN_LINE_FORMAT) % terrain_display_name(terrain_char)


## Visual/Audio §1.4 orthogonality — this is its own line, never merged with
## [method format_tile_info_cost_line] into one "special terrain" field. See
## [method Board.blocks_sight]'s own doc comment: sight-blocking and
## passability/cost are two independent terrain properties recorded in two
## independent tables, and this panel's layout mirrors that independence.
static func format_tile_info_concealment_line(blocks_sight: bool) -> String:
	if blocks_sight:
		return Loc.localize(TEXT_TILE_INFO_CONCEALMENT_YES)
	return Loc.localize(TEXT_TILE_INFO_CONCEALMENT_NO)


static func format_tile_info_faction_line(faction: Unit.Faction) -> String:
	var name: String = (
		Loc.localize(TEXT_TILE_INFO_FACTION_PLAYER) if faction == Unit.Faction.PLAYER
		else Loc.localize(TEXT_TILE_INFO_FACTION_ENEMY)
	)
	return Loc.localize(TEXT_TILE_INFO_FACTION_LINE_FORMAT) % name


## story-039 —— 敵兵固定編號 N,取自名冊 code_name 的 "E<N>"。格式不符回傳 -1
## (不 assert:release 匯出會把 assert 整句移除,見 coding-standards.md)。
static func enemy_number_from_code_name(code_name: String) -> int:
	if code_name.length() < 2 or code_name[0] != "E":
		return -1
	var digits: String = code_name.substr(1)
	if not digits.is_valid_int():
		return -1
	return digits.to_int()


## story-039 —— 我方單位正式姓名,一律經 Loc 取得(鍵與 relation_minimap 同格式)。
static func player_display_name(unit_id: int) -> String:
	return Loc.character_name(unit_id)


## story-051 —— 敵方顯示名稱的【唯一格式化出處】:「<型別名> <型別內序號>」(例「裂殼 1」)。
## 資訊卡、攻擊確認面板、卡牌確認面板皆經 [method unit_display_name] 走到這裡,不得各自拼字串。
## [param kind] 為空(名冊缺 enemy_kind)→ 退回「敵兵 <序號>」(序號由呼叫端給,見 [method display_name_of])。
static func enemy_display_name(kind: StringName, ordinal: int) -> String:
	var kind_key: StringName = (
		StringName("battle.enemy_kind.%s" % String(kind)) if kind != &""
		else TEXT_ENEMY_KIND_UNKNOWN
	)
	return Loc.localize(TEXT_TILE_INFO_ENEMY_NAME_FORMAT) % [Loc.localize(kind_key), ordinal]


## story-051 —— 單位顯示名稱的核心(純資料版,供 [method unit_display_name] 與資訊卡共用):
## 我方 = 正式姓名;敵方有 kind = 型別名+kind_ordinal;敵方缺 kind = 退回剖 code_name 的 E<N>
## → 「敵兵 N」;格式不符 → push_error + 回傳 ""。
static func display_name_of(
	faction: Unit.Faction, unit_id: int, code_name: String,
	enemy_kind: StringName = &"", kind_ordinal: int = 0
) -> String:
	if faction == Unit.Faction.PLAYER:
		return player_display_name(unit_id)
	if enemy_kind != &"":
		return enemy_display_name(enemy_kind, kind_ordinal)
	var n: int = enemy_number_from_code_name(code_name)
	if n < 0:
		push_error("display_name_of: enemy code_name '%s' is not E<number>" % code_name)
		return ""
	return enemy_display_name(&"", n)


## story-051 —— 單位顯示名稱的【單一出處】(AC3/AC8)。
static func unit_display_name(unit: Unit) -> String:
	return display_name_of(unit.faction, unit.id, unit.code_name, unit.enemy_kind, unit.kind_ordinal)


## story-039 —— 棋子上的標記字:我方 = 正式姓名第一個字;敵方 = 型別內序號(story-051,
## 取自 kind_ordinal);缺 enemy_kind 的敵方退回剖 E<N>。格式不符 → push_error + ""。
static func piece_label_text(
	faction: Unit.Faction, unit_id: int, code_name: String,
	enemy_kind: StringName = &"", kind_ordinal: int = 0
) -> String:
	if faction == Unit.Faction.PLAYER:
		return player_display_name(unit_id).substr(0, 1)
	if enemy_kind != &"":
		return str(kind_ordinal)
	var n: int = enemy_number_from_code_name(code_name)
	if n < 0:
		push_error("piece_label_text: enemy code_name '%s' is not E<number>" % code_name)
		return ""
	return str(n)


## story-039 —— 資訊卡單位第一行:我方「藍亭萱（我方）」、敵方「裂殼 1（敵方）」。
## 敵方 code_name 格式不符且無 enemy_kind → push_error + 退回原陣營行。
static func format_tile_info_identity_line(
	faction: Unit.Faction, unit_id: int, code_name: String,
	enemy_kind: StringName = &"", kind_ordinal: int = 0
) -> String:
	var faction_name: String = (
		Loc.localize(TEXT_TILE_INFO_FACTION_PLAYER) if faction == Unit.Faction.PLAYER
		else Loc.localize(TEXT_TILE_INFO_FACTION_ENEMY)
	)
	var who: String = display_name_of(faction, unit_id, code_name, enemy_kind, kind_ordinal)
	if who == "":
		return format_tile_info_faction_line(faction)
	return Loc.localize(TEXT_TILE_INFO_IDENTITY_LINE_FORMAT) % [who, faction_name]


static func format_tile_info_hp_line(hp: int, hp_max: int) -> String:
	return Loc.localize(TEXT_TILE_INFO_HP_LINE_FORMAT) % [hp, hp_max]


static func format_tile_info_state_line(state: TurnOrder.ActionState) -> String:
	return Loc.localize(TEXT_TILE_INFO_STATE_LINE_FORMAT) % action_state_display_name(state)


static func format_tile_info_weapon_range_line(min_range: int, max_range: int) -> String:
	return Loc.localize(TEXT_TILE_INFO_WEAPON_RANGE_LINE_FORMAT) % [min_range, max_range]


static func format_tile_info_mp_line(mp: int) -> String:
	return Loc.localize(TEXT_TILE_INFO_MP_LINE_FORMAT) % mp


## Story 012 — composes the full, multi-line tile-info panel text from
## already-resolved plain data. Deliberately takes no [BattleState]/[Board]/
## node reference — every value is extracted by the caller first (see
## [method _update_tile_info_panel]) — so this function is directly
## unit-testable headless, mirroring [method format_damage_preview] et al.'s
## existing "pure formatter" convention in this file.
##
## [param has_occupant] gates whether the five occupant-only lines (faction/
## HP/four-state/weapon-range/MP) are appended at all: GDD UI Requirements §1
## only requires those fields "若有" (if an occupant exists); an empty tile
## shows [constant TEXT_TILE_INFO_OCCUPANT_NONE] in their place instead of
## five lines of placeholder values.
static func build_tile_info_text(
	terrain_char: String,
	cost: int,
	blocks_sight: bool,
	has_occupant: bool,
	occupant_faction: Unit.Faction,
	occupant_hp: int,
	occupant_hp_max: int,
	occupant_state: TurnOrder.ActionState,
	occupant_min_range: int,
	occupant_max_range: int,
	occupant_mp: int,
	occupant_id: int = -1,
	occupant_code_name: String = "",
	occupant_enemy_kind: StringName = &"",
	occupant_kind_ordinal: int = 0
) -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append(format_tile_info_terrain_line(terrain_char))
	lines.append(format_tile_info_cost_line(cost))
	lines.append(format_tile_info_concealment_line(blocks_sight))
	if has_occupant:
		# story-039:呼叫端給了單位 id 就顯示姓名/敵兵編號行,否則維持舊「陣營」行。
		if occupant_id >= 0:
			lines.append(format_tile_info_identity_line(
				occupant_faction, occupant_id, occupant_code_name,
				occupant_enemy_kind, occupant_kind_ordinal
			))
		else:
			lines.append(format_tile_info_faction_line(occupant_faction))
		lines.append(format_tile_info_hp_line(occupant_hp, occupant_hp_max))
		lines.append(format_tile_info_state_line(occupant_state))
		lines.append(format_tile_info_weapon_range_line(occupant_min_range, occupant_max_range))
		lines.append(format_tile_info_mp_line(occupant_mp))
	else:
		lines.append(Loc.localize(TEXT_TILE_INFO_OCCUPANT_NONE))
	return "\n".join(lines)


## Classifies whether [param path] can even be opened, independent of its
## content: [constant LoadFailure.MISSING] if the file does not exist,
## [constant LoadFailure.UNREADABLE] if it exists but [method FileAccess.open]
## still fails (permissions, locked file, etc.), or [constant LoadFailure.NONE]
## if the file opened cleanly. Uses [method FileAccess.file_exists] rather
## than inferring absence from an empty read — [method
## FileAccess.get_file_as_string] silently returns [code]""[/code] for a
## missing file, which is indistinguishable from a genuinely empty one unless
## existence is checked separately first. Pure and node-independent so it can
## be unit tested without starting this scene — see
## [code]tests/unit/ui/battle_screen_load_guard_test.gd[/code].
static func classify_file_access(path: String) -> LoadFailure:
	if not FileAccess.file_exists(path):
		return LoadFailure.MISSING
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return LoadFailure.UNREADABLE
	file.close()
	return LoadFailure.NONE


## 裁決①第三輪(story-003-cross-mission-affinity-continuity.md)—— 讀取並解析
## [constant CAMPAIGN_SEQUENCE_PATH],回傳場次總數,供 [method _on_battle_ended]
## 的 AC3(勝利推進)呼叫 [method CampaignProgress.advance_on_victory] 時使用。
## 讀取或解析失敗時回傳 [code]0[/code](呼叫端以此判斷「無法得知總場數,不前進」)
## 並 [method @GlobalScope.push_error] ——不得默默假設任何場次數。Pure 且
## node-independent(比照 [method classify_file_access] 同一個理由),可脫離本
## 場景獨立單元測試。
static func campaign_total_missions() -> int:
	var failure: LoadFailure = classify_file_access(CAMPAIGN_SEQUENCE_PATH)
	if failure != LoadFailure.NONE:
		push_error(_LOG_LOAD_FAILURE_FORMAT % [CAMPAIGN_SEQUENCE_PATH, LoadFailure.find_key(failure)])
		return 0
	var text: String = FileAccess.get_file_as_string(CAMPAIGN_SEQUENCE_PATH)
	var parsed: Variant = CampaignSequence.sequence_from_text(text)
	if parsed == null:
		push_error(
			"BattleScreen.campaign_total_missions: CampaignSequence.sequence_from_text "
			+ "returned null for %s -- see its own push_error above for the offending line"
			% [CAMPAIGN_SEQUENCE_PATH]
		)
		return 0
	var sequence: Array[CampaignSequence] = parsed
	return sequence.size()


## 本輪(story-003「關卡序列與轉場流程」下一輪接線,與 [method
## campaign_total_missions] 同一批)—— 讀取並解析 [constant
## CAMPAIGN_SEQUENCE_PATH],回傳 [param mission_index] 對應的那一列。讀取/解析
## 失敗,或序列表裡沒有這個場次,回傳 [code]null[/code] —— [method _ready] 以此
## 判斷要不要回退到 [constant TERRAIN_PATH] 等四個既有常數
## (見 [member terrain_path_override] 文件註解的解析順序說明)。
##
## 🔴 刻意不把「讀取/解析失敗」與「序列表裡沒有這個場次」分成兩種回傳值 ——
## [method _ready] 對這兩種情況的反應完全相同(都回退到既有常數),目前沒有
## 呼叫端需要區分,比照 [method campaign_total_missions] 用單一哨兵值表達
## 「查不到」的既有慣例(那邊是 [code]0[/code],這裡是 [code]null[/code],理由
## 相同:[code]int[/code] 沒有天然的「查不到」值,[CampaignSequence] 作為物件
## 型別則有)。
##
## Pure 且 node-independent(比照 [method campaign_total_missions] 同一個理由)
## ,可脫離本場景獨立單元測試。
static func _campaign_sequence_entry_for(mission_index: int) -> CampaignSequence:
	var failure: LoadFailure = classify_file_access(CAMPAIGN_SEQUENCE_PATH)
	if failure != LoadFailure.NONE:
		return null
	var text: String = FileAccess.get_file_as_string(CAMPAIGN_SEQUENCE_PATH)
	var parsed: Variant = CampaignSequence.sequence_from_text(text)
	if parsed == null:
		return null
	var sequence: Array[CampaignSequence] = parsed
	for entry: CampaignSequence in sequence:
		if entry.mission_index == mission_index:
			return entry
	return null


## game-shell story-008:教學序列表的場次總數。與 [method campaign_total_missions]
## 同一個失敗語意(0 = 讀取/解析失敗,已 push_error)。解析走 [CampaignSequence]。
static func tutorial_total_missions() -> int:
	var failure: LoadFailure = classify_file_access(TUTORIAL_SEQUENCE_PATH)
	if failure != LoadFailure.NONE:
		push_error(_LOG_LOAD_FAILURE_FORMAT % [TUTORIAL_SEQUENCE_PATH, LoadFailure.find_key(failure)])
		return 0
	var parsed: Variant = CampaignSequence.sequence_from_text(
		FileAccess.get_file_as_string(TUTORIAL_SEQUENCE_PATH)
	)
	if parsed == null:
		push_error("BattleScreen.tutorial_total_missions: parse failed for %s" % TUTORIAL_SEQUENCE_PATH)
		return 0
	var sequence: Array[CampaignSequence] = parsed
	return sequence.size()


## game-shell story-008:教學序列表第 [param index] 列;查不到回 null(呼叫端退回既有常數)。
static func _tutorial_sequence_entry_for(index: int) -> CampaignSequence:
	if classify_file_access(TUTORIAL_SEQUENCE_PATH) != LoadFailure.NONE:
		return null
	var parsed: Variant = CampaignSequence.sequence_from_text(
		FileAccess.get_file_as_string(TUTORIAL_SEQUENCE_PATH)
	)
	if parsed == null:
		return null
	var sequence: Array[CampaignSequence] = parsed
	for entry: CampaignSequence in sequence:
		if entry.mission_index == index:
			return entry
	return null


## Classifies an already-read file's content: [constant
## LoadFailure.EMPTY_CONTENT] if [param text] is empty once [method
## String.strip_edges] removes surrounding whitespace, [constant
## LoadFailure.PARSED_EMPTY] if the text was non-empty but its parser
## ([method Board.from_ascii] / [method Unit.roster_from_text], counted by
## the caller into [param parsed_count]) still produced zero usable entries
## (e.g. a roster file containing only comment/blank lines), or [constant
## LoadFailure.NONE] otherwise.
static func classify_content(text: String, parsed_count: int) -> LoadFailure:
	if text.strip_edges().is_empty():
		return LoadFailure.EMPTY_CONTENT
	if parsed_count == 0:
		return LoadFailure.PARSED_EMPTY
	return LoadFailure.NONE


## Classifies [method AffinityLink.links_from_text]'s [code]Variant[/code]
## result: [constant LoadFailure.PARSE_ERROR] if [param parsed] is
## [code]null[/code] (a row failed to parse), [constant LoadFailure.NONE]
## otherwise — including when [param parsed] is a legally empty array,
## which is NOT a failure (see [constant AFFINITY_PATH]'s doc comment and
## [method links_from_text]'s own doc comment on why an empty result is not
## the same thing as a failed one). Deliberately separate from
## [method classify_content], which the affinity path also calls but only to
## pick a diagnostic label for the zero-links [method push_warning] in
## [method _ready] — that call's result is never allowed to reach
## [member _fail_load], whereas this function's result is what [method _ready]
## actually assigns into [code]affinity_failure[/code]. Pure and
## node-independent, mirroring [method classify_file_access] /
## [method classify_content], so the affinity table's null/array distinction
## is unit-testable without instantiating [code]BattleScreen.tscn[/code] — see
## [code]tests/unit/ui/battle_screen_load_guard_test.gd[/code].
static func classify_affinity_parse(parsed: Variant) -> LoadFailure:
	if parsed == null:
		return LoadFailure.PARSE_ERROR
	return LoadFailure.NONE


## Classifies [method Card.cards_from_text]'s [code]Variant[/code] result:
## [constant LoadFailure.PARSE_ERROR] if [param parsed] is [code]null[/code]
## (a row failed to parse — that method's own 2026-09-16 manager ruling for
## THIS table, transcribed in its doc comment: a partially-valid card table
## must abort loudly, naming the line, not be used as if fully valid),
## [constant LoadFailure.NONE] otherwise — including when [param parsed] is a
## legally empty array, which per Story U-003's Implementation Notes #2 is
## NOT a failure ("卡池張數少於開局手牌數" is an existing, documented
## [CardDeck] edge case, not a packaging defect). Structurally identical to
## [method classify_affinity_parse] — see that method's doc comment for the
## same null/legal-empty-array distinction, applied to the sibling table.
static func classify_card_parse(parsed: Variant) -> LoadFailure:
	if parsed == null:
		return LoadFailure.PARSE_ERROR
	return LoadFailure.NONE


## Builds a [CardDeck] from [param cards], forwarding [param rng] straight to
## [method CardDeck._init]. Extracted as a [code]static[/code], node-
## independent method (Story U-003 Implementation Notes #3) purely so a test
## can call it directly with a fixed-seed [RandomNumberGenerator] and get a
## reproducible opening hand for screenshot/greyscale-diff evidence — [method
## _ready] always calls this with [param rng] left at its default
## [code]null[/code] (production behavior unchanged: time-seeded, genuinely
## random shuffling, matching [CardDeck]'s own documented default). Card-face
## randomness itself is legal here — the project's `rng_in_combat_settlement`
## ban covers the settlement path, not which card comes up on a draw (GDD
## Core Rules 三, [CardDeck]'s own class doc comment).
static func _build_card_deck(
	cards: Array[Card], rng: RandomNumberGenerator = null, tuning: DeckTuning = null
) -> CardDeck:
	return CardDeck.new(cards, rng, tuning)


## Builds the on-screen message for [param failure] at [param path] from
## [constant TEXT_LOAD_FAILURE_FORMAT]. Never called with [constant
## LoadFailure.NONE] — callers check for [constant LoadFailure.NONE] before
## reaching the failure-display path (see [method _fail_load]).
static func load_failure_message(failure: LoadFailure, path: String) -> String:
	var reason: String = ""
	match failure:
		LoadFailure.MISSING:
			reason = Loc.localize(TEXT_LOAD_REASON_MISSING)
		LoadFailure.UNREADABLE:
			reason = Loc.localize(TEXT_LOAD_REASON_UNREADABLE)
		LoadFailure.EMPTY_CONTENT:
			reason = Loc.localize(TEXT_LOAD_REASON_EMPTY_CONTENT)
		LoadFailure.PARSED_EMPTY:
			reason = Loc.localize(TEXT_LOAD_REASON_PARSED_EMPTY)
		LoadFailure.PARSE_ERROR:
			reason = Loc.localize(TEXT_LOAD_REASON_PARSE_ERROR)
	return Loc.localize(TEXT_LOAD_FAILURE_FORMAT) % [reason, path]


# Parses already-read terrain text into the PackedStringArray Board.from_ascii()
# (via BattleState.create()) expects: one row per line, blank lines dropped.
# Strips \r defensively in case the file is ever saved with CRLF endings. Split
# from file-reading (previously _read_terrain_rows(path)) so _ready() can read
# the file once and reuse the same text for classify_content().
static func _parse_terrain_rows(text: String) -> PackedStringArray:
	var rows: PackedStringArray = PackedStringArray()
	for raw_line: String in text.split("\n"):
		var line: String = raw_line.replace("\r", "")
		if line.is_empty():
			continue
		rows.append(line)
	return rows


# Called from _ready() once at least one of terrain/roster/affinity failed.
# Logs every failing file (all three, if all three failed) but only ever
# shows one on screen — terrain checked before roster before affinity — since
# _load_error_label's fixed 464x254px area only fits a single message. Never
# constructs _state/_order/_controller/_phi: BattleState.create() is
# skipped entirely, so there is no half-built battle for anything downstream
# to touch. set_process(false) / set_process_input(false) are the primary
# guard; _load_failed is the second guard _process()/_input() check directly,
# in case processing is ever re-enabled from outside this script.
#
# affinity_failure arrives here as MISSING, UNREADABLE, or (2026-09-16 second
# manager ruling) PARSE_ERROR — never EMPTY_CONTENT or PARSED_EMPTY. See
# _ready()'s affinity-loading block for why a table that parses CLEANLY to
# zero links is never escalated to a failure and therefore never reaches this
# method, while a table with a corrupt row now does.
#
# Also hides _controls_hint_bg, for two reasons (measured 2026-08-28): (a)
# BattleScreen.tscn's LoadErrorLabel was enlarged to y=8..262 so the full
# failure message fits without clipping, and that bottom edge now overlaps
# ControlsHintBg's y=231 start — left visible, the hint bar would paint over
# the message's last line ("回報問題時請附上這個畫面。"), the one line this
# message exists to make sure the player can act on; (b) the battle hasn't
# started (BattleState was never built), so a hint about moving/confirming/
# ending a turn on an empty board would be actively misleading.
#
# Also hides _info_label: LoadErrorLabel spans y=8..262, which fully overlaps
# InfoLabel's y=8..32 — left visible, InfoLabel's stale/empty text would sit
# on top of the failure message.
#
# Story U-003: signature extended from three named LoadFailure parameters to
# a single Dictionary[String, LoadFailure] keyed by res:// path — the shape
# the story's own Implementation Notes #2 explicitly left to this
# implementer's judgment ("擴充方式由實作時判斷"), on the condition that
# existing enum semantics and existing call-site behavior stay unchanged.
# [param failures] is iterated in insertion order (GDScript Dictionary
# preserves it) for BOTH the push_error() loop below AND the "which one gets
# shown on screen" choice — this preserves the exact precedence the old
# positional signature had (terrain, then roster, then affinity all still
# come first in the caller's literal below) while extending cleanly to the
# two new paths this story adds (CARDS_PATH, CARD_TEXT_PATH) without a
# growing positional parameter list.
func _fail_load(failures: Dictionary[String, LoadFailure]) -> void:
	for path: String in failures:
		var failure: LoadFailure = failures[path]
		if failure != LoadFailure.NONE:
			push_error(_LOG_LOAD_FAILURE_FORMAT % [path, LoadFailure.find_key(failure)])

	var display_failure: LoadFailure = LoadFailure.NONE
	var display_path: String = ""
	for path: String in failures:
		var failure: LoadFailure = failures[path]
		if failure != LoadFailure.NONE:
			display_failure = failure
			display_path = path
			break
	_load_error_label.text = load_failure_message(display_failure, display_path)
	_load_error_label.visible = true
	_status_label.visible = false
	_info_label.visible = false
	_controls_hint_bg.visible = false
	for button: Button in [_hand_button, _menu_button, _end_action_button]:
		if button != null:
			button.visible = false

	_load_failed = true
	set_process(false)
	set_process_input(false)


# Left-click handling: computes the clicked cell directly from the event's
# own (raw window-pixel, per the class doc comment's 2026-09-04 correction)
# position rather than waiting for the next _process() cursor refresh, so the
# click always resolves against the exact tile the player saw the cursor on
# when they clicked.
func _handle_mouse_button(event: InputEventMouseButton) -> void:
	_last_mouse_window_pos = event.position
	# Story 009 — DeviceAuthority.note_mouse_motion() call removed along with
	# this screen's own retired _device tracker (see this file's story-009
	# implementation notes in
	# tests/integration/ui/battle_cursor_navigation_convergence_test.gd for
	# the full reasoning). CursorStateHost's own Autoload _input() already
	# buffers EVERY engine InputEvent (including this one) into its own
	# _frame_events independently of this screen, and mouse device-authority
	# arbitration there reads a LIVE position each frame rather than this
	# flag, so removing this call changes nothing the host observes.
	#
	# Story U-013, AC-14 — see the matching guard in _input()'s keyboard/
	# gamepad branch for why this must not act while card play is open. Mouse
	# is not wired for any card-play interaction (S1/S2+ are keyboard/gamepad
	# only, matching this Interaction Map's own table and U-011/U-012's
	# precedent — HandBar has zero mouse wiring), so while a session is open
	# the only correct behavior for a click is to do nothing.
	#
	# story-u015-forced-discard.md — same "do nothing" rule extends to S4:
	# mouse is not wired for discard either (S4 shares Z2's keyboard/gamepad-
	# only navigation, see _handle_forced_discard_input()), and the board
	# itself must not be clickable while a discard is owed (mirrors AC-14's
	# own reasoning exactly — the S4 branch in _input() already blocks every
	# keyboard/gamepad path into board interaction; this is the mouse side of
	# the same guarantee).
	# Story 013 — _attack_confirming added alongside the two pre-existing
	# guards: mouse is not wired for any interaction while the T2' attack
	# confirm panel is open (same "do nothing" rule this guard already applies
	# to card play / forced discard — see this method's own doc comment).
	#
	# 🔴 2026-10-28 管理者試玩回饋第 4 點(全程只用滑鼠)取代了上面幾段的「什麼都不做」:
	# 右鍵 = 取消;那幾種狀態下的左鍵改由
	# [method _handle_mouse_click_in_card_or_confirm_state] 換算成確認。上面原文保留作決策紀錄。
	if not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		_dispatch_mouse_action(&"battle_cancel")
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	if _handle_mouse_click_in_card_or_confirm_state(event.position):
		return
	var cell: Vector2i = _window_pos_to_cell(event.position)
	if not BoardCoords.is_in_bounds(cell):
		return
	# Story 009 — _cursor_cell / _board_view.set_cursor(cell) direct writes
	# removed. The cursor's VISUAL target write now happens exclusively
	# through _apply_mouse_target_if_authoritative() (_TargetRetargetActor,
	# process_priority -60), which reads the SAME _last_mouse_window_pos set
	# above (already current for this frame — _input() dispatch runs before
	# any _process() priority this frame) and writes
	# CursorStateHost.set_target(); _update_cursor_visual() (process_priority
	# 100, later this same frame) reads it back. This click's own GAME-LOGIC
	# effect (click_tile below) is unrelated to that visual pipeline and still
	# resolves synchronously against the exact `cell` computed above from the
	# raw event position, unaffected by this change.
	#
	# Story 011 (U-T7, M1 audit 2026-09-29) — the return value used to be
	# discarded here (click_tile()'s &"none" rejection had no consumer
	# anywhere in this file). Now routed through _handle_click_tile_result()
	# — see that method's own doc comment for the three-way dispatch.
	_handle_click_tile_result(_click_tile_with_egm(cell))


# Sole call site in this file for converting a raw OS window-pixel mouse
# position into a board cell (2026-09-04, Story 001 screen-scaling epic —
# see the class doc comment's correction note). Both _handle_mouse_button()
# and _update_cursor_visual() go through this one function rather than each
# constructing the WorldLayout transform themselves, per WorldLayout's own
# doc comment ("no call site may re-derive the scale/rect/transform math
# itself"). world_viewport_canvas_origin is Vector2.ZERO because
# WorldLayout's transform already folds the centering offset in — see
# BoardCoords.window_to_grid's doc comment.
func _window_pos_to_cell(window_pos: Vector2) -> Vector2i:
	var window_to_canvas: Transform2D = WorldLayout.window_to_canvas_transform(get_window().size)
	return BoardCoords.window_to_grid(window_pos, window_to_canvas, Vector2.ZERO)


## story-011-input-gaps.md (U-T7, M1 audit 2026-09-29) — sole call site for
## dispatching on [method BattleController.click_tile]'s return value. Both
## [method _handle_mouse_button] and [method _confirm_at_cursor] route
## through here rather than discarding the Dictionary, matching
## [method click_tile]'s own doc comment's three-way distinction:
##
## - [code]&"none"[/code] — REJECTED. Bumps
##   [member _diagnostic_click_tile_rejected_count] so the rejection is
##   observable. 🔴 Does NOT distinguish &"none"'s three internal causes —
##   see [member _diagnostic_last_click_tile_action]'s own doc comment.
## - [code]&"blocked_pending_discard"[/code] — the EXISTING deliberate
##   silence this screen already applies during S4 forced discard (mirrors
##   [code]battle_open_hand[/code]'s own silent swallow while a discard is
##   owed — nothing to reject because the player cannot act at all right
##   now). Handled as its OWN branch, not merged into the &"none" count
##   above — that mixing is exactly what this story's AC calls out by name.
##   🔴 Believed unreachable from either call site today:
##   [method _handle_mouse_button]'s own
##   [code]is_card_play_in_progress() or has_pending_discard()[/code] guard,
##   and [method _input]'s keyboard/gamepad branch (has_pending_discard()
##   checked FIRST, dispatching to [method _handle_forced_discard_input]
##   instead), both already return before [method click_tile] is ever
##   called while a discard is owed. Handled explicitly anyway, in case a
##   future guard-ordering change ever lets it through.
## - Every other value ([code]&"selected"[/code], [code]&"deselected"[/code],
##   [code]&"moved"[/code], [code]&"attacked"[/code]) is a legitimate action.
##   No work needed beyond recording it: [BattleController]'s own
##   [signal unit_selected]/[signal selection_cleared]/[signal unit_moved]/
##   [signal attack_resolved] (all connected in [method _ready]) already
##   drive [method _refresh_view] for these.
## - Any OTHER value is a programmer error, not a gap this screen should
##   swallow quietly — per coding-standards.md's rule against asserting on
##   believed-unreachable branches, this uses push_error() rather than
##   assert(), so it stays loud in both debug and release builds.
func _handle_click_tile_result(result: Dictionary) -> void:
	var action: StringName = result.get("action", &"none")
	_diagnostic_last_click_tile_action = action
	match action:
		&"none":
			_diagnostic_click_tile_rejected_count += 1
		&"blocked_pending_discard", &"selected", &"deselected", &"moved", &"attacked":
			pass
		_:
			push_error("BattleScreen: BattleController.click_tile() returned unrecognized action %s" % action)


## story-011-input-gaps.md (U-T8, M1 audit 2026-09-29: "`end_unit_turn(id)` 全專案
## 只有兩個呼叫端 ... `src/ui/` 底下零命中") — sole call site for dispatching on
## [method BattleController.end_unit_turn]'s return value, mirroring
## [method _handle_click_tile_result]'s own "never drop the result" discipline
## (U-T7, same story) rather than discarding the bool the way the M1 audit
## found every pre-existing [method BattleController.click_tile] call site
## doing.
##
## [param ended] is [code]false[/code] for any of [method
## BattleController.end_unit_turn]'s documented rejection causes — no unit
## selected ([method BattleController.selected_unit] returns [code]-1[/code],
## which [method TurnOrder.is_done]/[method TurnOrder._is_actionable] both
## treat as "not actionable", not a crash), wrong phase, the selected unit
## already done, or a forced discard owed. This screen does not need to
## distinguish which cause produced a given [code]false[/code] — same
## one-counter-for-every-cause shape [member _diagnostic_click_tile_rejected_count]
## already uses for [code]&"none"[/code]'s three internal causes, not a new
## convention invented here.
func _handle_end_unit_turn_result(ended: bool) -> void:
	if not ended:
		_diagnostic_end_unit_turn_rejected_count += 1


# Edge-triggered directional cursor movement — see _direction_was_pressed's
# doc comment for why this cannot just be event.is_action_pressed(). Shared
# debounce logic lives in _direction_just_pressed().
#
# 🔴 Story 008 unit 3b (point 3/4, AC-3) — this method no longer moves the
# board cursor itself. CursorStateHost's own per-frame pipeline
# (CursorNavigationApplier, process_priority -25) now does that automatically
# every frame BOARD_TILE is registered to this screen and device authority is
# KEYBOARD_GAMEPAD, via the SAME raw InputEvent this screen's own _input()
# also receives (two separate nodes, one event, per ADR-0005's "dispatch
# order is TREE order" note) — calling apply_buffered_navigation() again from
# here, as AC-3's literal wording suggested, would be a SECOND, redundant
# application on top of the host's own automatic one (confirmed by engine
# run, see tests/integration/ui/battle_cursor_navigation_convergence_test.gd's
# finding #1 — "一次走兩格"). The correct fix is for this method to stop
# writing _cursor_cell at all, not to call that method itself.
#
# 🔴 Story 009 (2026-10-13) — the paragraph above this one used to describe
# _device.note_pad_input() bookkeeping here; that call is retired, not left
# to drift (this project's own registered failure shape: prose describing
# architecture outliving the code it described). Unit 2 switched
# _update_cursor_visual()'s gate to CursorStateHost.get_device_authority();
# unit 3a then removed all ~17 note_*()/resolve_frame() call sites (this one
# included). The directional branch below therefore now does genuinely
# NOTHING on an edge-triggered press — see its own body comment for why that
# `pass` is deliberate rather than an oversight.
#
# ⚠️ As of unit 3a, _device ITSELF (the field, its construction call, and the
# DeviceAuthority class file) was still a fully dead, never-read,
# never-written object graph (constructed once, nothing called any method on
# it). Unit 3b (this change) deleted the field, its construction call, the
# test file, and the DeviceAuthority class file itself; see this story's
# implementation notes (檔尾 of
# tests/integration/ui/battle_cursor_navigation_convergence_test.gd).
#
# The debounce loop and gate (_direction_just_pressed(), _direction_was_pressed)
# are KEPT ANYWAY, inert, rather than deleted alongside _device — collapsing
# this shape is this story's own Out of Scope item, explicitly left to
# story-010 (方向鍵去抖收斂). This is NOT a mitigation for CursorStateHost's
# own gamepad-stick debounce gap (that gap lives entirely inside CursorState's
# pipeline, which this screen's debounce has no mechanism to influence at all
# — the Autoload receives the SAME raw engine event independently of whatever
# this function does with its own copy). That gap remains genuinely open and
# is tracked separately (see this file's own test suite header, finding #3) —
# not something this change claims to fix.
func _handle_directional(_event: InputEvent) -> void:
	for action: StringName in _DIRECTION_VECTORS:
		if _direction_just_pressed(action, _direction_was_pressed):
			# Story 009, unit 3 — the sole statement this branch used to run
			# (_device.note_pad_input(), DeviceAuthority bookkeeping) is
			# retired along with that class (see this function's own doc
			# comment above). Nothing replaces it: CursorStateHost's own
			# pipeline already moves the board cursor automatically (same doc
			# comment), and this edge-trigger result has no other consumer.
			# `pass` only, rather than deleting the loop/if entirely —
			# collapsing this debounce shape is this story's own Out of Scope
			# item, explicitly left to story-010 (方向鍵去抖收斂).
			pass


# Story U-013 — S1's card-browsing input (Interaction Map step 2). Shares
# _direction_just_pressed()'s edge-detection discipline with
# _handle_directional() (see that method's own doc comment for why a raw
# event's is_action_pressed() is not enough by itself for a held gamepad
# stick) but tracks its OWN pressed-state Dictionary
# (_hand_direction_was_pressed) so this cursor's debounce state never leaks
# into the board cursor's, or vice versa.
func _handle_hand_navigation(_event: InputEvent) -> void:
	for action: StringName in _HAND_DIRECTION_DELTAS:
		if _direction_just_pressed(action, _hand_direction_was_pressed):
			_hand_kb_pad_locked = true
			_hand_mouse_accum_px = 0.0
			_hand_bar.move_cursor(_HAND_DIRECTION_DELTAS[action])


# Shared by _handle_directional() (board cursor) and _handle_hand_navigation()
# (S1 hand cursor) — see _direction_was_pressed's doc comment for why a raw
# event's is_action_pressed() is not enough by itself for a held gamepad
# stick. `tracker` is the CALLER's own Dictionary (never shared between the
# two cursors) so one consumer's debounce state cannot leak into the other's.
func _direction_just_pressed(action: StringName, tracker: Dictionary) -> bool:
	var pressed_now: bool = Input.is_action_pressed(action)
	var was_pressed: bool = tracker.get(action, false)
	tracker[action] = pressed_now
	return pressed_now and not was_pressed


# Story U-013 connective tissue — `battle_open_hand` (S0<->S1 per
# design/ux/skill-card-play.md's Interaction Map row 1 and its "選擇不打" row:
# the SAME key both opens the hand from S0 and closes it back from S1,
# "不需要專屬按鍵,它就是收起"). Deeper steps (S2+) do not respond to this key
# at all — the Interaction Map only defines this toggle for S0<->S1; backing
# out of S2+ is battle_cancel's job (see _input()'s per-branch dispatch), not
# this key's. See _card_selecting_from_hand's own doc comment for why S2+
# cannot even reliably ask "am I still just one step past SELECTING_CARD"
# without the accessor this story flagged but did not add.
func _handle_open_hand_pressed() -> void:
	if not _controller.is_card_play_in_progress():
		if _controller.open_hand():
			_set_hud_hidden(false)  # story-004 AC2:開手牌自動恢復介面
			# Story 008 — hands BOARD_TILE off to the card-play path the
			# instant it opens (S0 -> S1), BEFORE _confirm_selected_card()
			# tries to register it again later (S1 -> S2):
			# CursorSurfaceRegistry.register() hard-fails
			# DUPLICATE_TAG_REJECTED even for the identical node
			# re-registering an occupied tag (cursor_surface_registry.gd),
			# so the two owners of BOARD_TILE can never both hold it at once.
			var unregister_result: CursorSurfaceRegistry.RegisterResult = CursorStateHost.unregister_surface(CursorTypes.SurfaceType.BOARD_TILE)
			if unregister_result != CursorSurfaceRegistry.RegisterResult.REGISTERED:
				push_error(
					"BattleScreen: CursorStateHost.unregister_surface(BOARD_TILE) returned %s instead of REGISTERED while opening the hand -- was it already unregistered by something else?"
					% unregister_result
				)
			_card_selecting_from_hand = true
			_hand_kb_pad_locked = false  # U-020:每次開手牌重新起算裝置權
			_hand_mouse_accum_px = 0.0
			_refresh_view()
		return
	if _card_selecting_from_hand:
		if _controller.cancel():
			_card_selecting_from_hand = false
			# Story 008 — CardPlaySession.cancel() only reaches Step.CLOSED
			# from Step.SELECTING_CARD, which is exactly this branch: card
			# play just fully closed back to S0 without playing a card.
			# Reclaim BOARD_TILE for the normal move/attack path.
			var register_result: CursorSurfaceRegistry.RegisterResult = CursorStateHost.register_surface(CursorTypes.SurfaceType.BOARD_TILE, self)
			if register_result != CursorSurfaceRegistry.RegisterResult.REGISTERED:
				push_error(
					"BattleScreen: CursorStateHost.register_surface(BOARD_TILE) returned %s instead of REGISTERED while cancelling the hand back to S0."
					% register_result
				)
			_refresh_view()


## Story U-016 — 呼叫既有 [method BattleMenu.open](U-007~U-010 已交付,本檔
## 不重寫其行為/其閘控/其結束回合列/其離開確認)。[member BattleMenu.controller]
## 與兩個 in_progress_check Callable 皆在 [method _ready] 注入一次,不在這裡
## 重複設定。Guard 防止對已開啟的選單重複呼叫 open()(該方法本身的雙開行為
## 未經本 story 驗證,保守起見不去試探它)。
func _handle_battle_menu_pressed() -> void:
	if _battle_menu.is_open():
		return
	_set_hud_hidden(false)  # story-004 AC2:開選單自動恢復介面(選單開啟時樹暫停,_process 不會跑)
	_battle_menu.open()


## story-u015-forced-discard.md — S4's entire input surface. Called ONLY from
## [method _input]'s top-priority [code]BattleController.has_pending_discard()[/code]
## branch (see that call site's own comment for why this pre-empts every
## other branch, including [code]battle_open_hand[/code]). Reuses [method
## _handle_hand_navigation] verbatim for browsing — S4 shares Z2's card
## navigation with ordinary S1 (Implementation Note 1: "與一般的 S1...共用 Z2
## 的展示邏輯"), the only differences are the entry trigger (system-detected,
## not a keypress) and what [code]battle_confirm[/code]/[code]battle_cancel[/code]
## do once inside it.
func _handle_forced_discard_input(event: InputEvent) -> void:
	_handle_hand_navigation(event)
	if event.is_action_pressed(&"battle_confirm"):
		_confirm_forced_discard()
		return
	if event.is_action_pressed(&"battle_cancel"):
		# Implementation Note 2 (`skill-card-play.md` quoted verbatim in the
		# story): "可以拒絕「打出」,不可以拒絕「棄掉」...而它必須讓玩家看得出
		# 來自己不是按錯(拒絕須可觀測,P-F2)". The press is swallowed here —
		# CardPlaySession.cancel()/BattleController.cancel() are never called,
		# there is nothing to step back out of — and its rejection is made
		# observable two ways: [HandBar]'s persistent [constant
		# HandBar.TEXT_FORCED_DISCARD] caption is already visible the whole
		# time S4 is active (not a transient flash a distracted player could
		# miss — the same "persistent trace beats transient flash" judgment
		# this project already applied to modifier-expiry feedback), and this
		# counter proves THIS press specifically hit the rejection branch.
		_diagnostic_forced_discard_cancel_rejected_count += 1
		return


## story-u015-forced-discard.md — the ONLY way S4 resolves: maps the hand
## bar's cursor index to a real [Card] (mirrors [method _confirm_selected_card]'s
## own index-lookup shape exactly) and calls [method
## BattleController.resolve_forced_discard] — the existing entry point this
## story reads rather than rewrites (`card_deck.gd`'s [method
## CardDeck.discard_card], not [method CardDeck.play_card]: GDD Edge Cases
## "不得由系統代選" — this method always names the exact card the player's
## cursor was on, never picks one itself). On success,
## [method BattleController.has_pending_discard] becomes false and the next
## [method _refresh_view] call renders [HandBar] back in its normal state.
func _confirm_forced_discard() -> void:
	var hand: Array[Card] = _state.card_deck().hand()
	var index: int = _hand_bar.diagnostic_cursor_index()
	if index < 0 or index >= hand.size():
		return
	if _controller.resolve_forced_discard(hand[index]):
		_refresh_view()


# Story U-013 connective tissue — the S1->S2 handoff the previous batch
# flagged as at risk of falling between U-012 and U-013:
# [HandBar]'s own cursor index (kept entirely inside that file, per its class
# doc comment) has no game-data meaning by itself; this screen is the one
# class allowed to know both [HandBar] and [Card]/[CardDeck] (mirrors the
# existing hand_bar_slot_kind_for() mapping convention), so the index -> Card
# lookup happens here, nowhere else. Bounds-checked defensively for S7 (empty
# hand): diagnostic_cursor_index() clamps to 0 even with zero slots, and
# hand.size() would then also be 0, so the out-of-range check below is what
# keeps an empty-hand confirm a safe no-op rather than an out-of-bounds read.
func _confirm_selected_card() -> void:
	var hand: Array[Card] = _state.card_deck().hand()
	var index: int = _hand_bar.diagnostic_cursor_index()
	if index < 0 or index >= hand.size():
		return
	# story-032(裁決 21、22):暗化卡按確認 → 「不行」回饋。只在【我方輸入階段】且
	# 【卡真的不可打】時觸發;其他原因的拒絕(例:非我方輸入階段)不觸發。
	# 判定取自 is_card_playable,不得以 unplayable_reason 字串是否為空推斷。
	if _controller.phase() == BattleController.Phase.PLAYER_INPUT \
			and not _controller._card_play_session.is_card_playable(hand[index]):
		_hand_bar.flash_card_frame(index)
		card_play_rejected.emit(index)
		return
	if _controller.select_card(hand[index]):
		_card_selecting_from_hand = false
		# story-017 (F9) — a card whose face fixes its targets (two-person buff,
		# fixed-recipient heal) makes CardPlaySession skip target selection and
		# land in CONFIRMING directly, with selected_target_a() already set (a normal
		# card leaves it at -1 here). BOARD_TILE is still unregistered from the hand
		# opening, exactly as after a normal advance into CONFIRMING, so we only open
		# the confirm panel -- no registration, no cursor seeding.
		# story-020c:具名直傷/合擊卡 target_a 一開始就已定,但仍在選敵(合法目標非空)——
		# 不得誤判為已到確認步驟;唯有合法目標為空才是 CONFIRMING。
		if _controller.selected_target_a() >= 1 and _controller.legal_targets().is_empty():
			_card_selecting_target = false
			_open_card_confirm_panel()
			_refresh_view()
			return
		# Story U-014 (2026-09-24 "消除重複" ruling) — no local mirror to
		# write here anymore; _open_card_confirm_panel() reads
		# BattleController.selected_card() directly once CONFIRMING is
		# reached.
		# Story U-013 (下半) — S1 -> S2/S2p. Registers this screen itself as
		# the BOARD_TILE CursorSurface (see cursor_navigate() below for the
		# Option E contract this satisfies) and queues an initial seed onto
		# the first legal target — see _apply_pending_target_jump()'s own
		# comment for why "queue a forward jump with no prior target" IS the
		# correct seeding mechanism (next_target_id()'s own documented
		# "not found" fallback already lands on the first entry).
		_card_selecting_target = true
		# Kept on ONE line deliberately (not wrapped the way the rest of this
		# file wraps long calls): the U-013 下半 register/unregister call
		# sites are what frame_buffer_ordering_test.gd's line-based scanner
		# greps for, and it checks for the "BOARD_TILE" substring on the SAME
		# line as the call — see that file's own
		# test_board_tile_registration_in_battle_screen_is_found_by_the_scanner
		# doc comment. A wrapped call would put the enum literal on a
		# different source line than the registration call and silently
		# defeat that scanner (found by actually running it, not reasoned
		# about — and this very sentence had to be reworded once already
		# because writing the literal method-name substring out here, even
		# inside a comment, tripped the SAME scanner it is describing).
		var register_result: CursorSurfaceRegistry.RegisterResult = CursorStateHost.register_surface(CursorTypes.SurfaceType.BOARD_TILE, self)
		if register_result != CursorSurfaceRegistry.RegisterResult.REGISTERED:
			push_error(
				"BattleScreen: CursorStateHost.register_surface(BOARD_TILE) returned %s instead of REGISTERED -- target-selection cursor navigation will not work this session."
				% register_result
			)
		_target_jump_requested = true
		_target_jump_forward = true
		_refresh_view()


## Story U-013 (ADR-0005 機制六③ Option E contract —
## [constant CursorState.NAVIGATE_METHOD_NAME]) — the duck-typed navigation
## entry [CursorNavigationApplier] calls (via [method Object.call] on the
## [Node] registered under [constant CursorTypes.SurfaceType.BOARD_TILE]).
## [param from_id] and the return value are board-tile ids
## ([method CursorTypes.encode_tile]/[method CursorTypes.decode_tile]), never
## unit ids — mirrors [code]tests/integration/cursor/frame_buffer_ordering_test.gd[/code]'s
## own [code]_BoardBackedSurface[/code] test fixture almost exactly (this IS
## the production adapter that fixture's own doc comment said did not exist
## yet in this project).
##
## Returns [code]null[/code] — "no legal target this direction" — only when
## [param direction] leaves the board ([method BoardCoords.is_in_bounds]
## rejects the destination). [b]Deliberately does NOT constrain the
## destination to [method BattleController.legal_targets][/b] — Implementation
## Note #3 requires every on-board tile to be reachable by directional
## navigation regardless of whether the unit standing there (if any) is a
## legal target; only confirm is gated on legality (see
## [method _apply_target_confirm_from_cursor_state]).
func cursor_navigate(from_id: int, direction: Vector2i) -> Variant:
	var from_cell: Vector2i = CursorTypes.decode_tile(from_id, BoardCoords.BOARD_COLS)
	var to_cell: Vector2i = from_cell + direction
	if not BoardCoords.is_in_bounds(to_cell):
		return null
	return CursorTypes.encode_tile(to_cell, BoardCoords.BOARD_COLS)


## Story U-013 (ADR-0005 機制六②) — consumed by [_TargetRetargetActor]'s own
## [method Node._process] at [code]process_priority = -60[/code]. No-op if no
## jump was queued, if target selection is no longer active (a stale request
## from before this screen left target selection — [member _card_selecting_target]
## became false in between the request and this call, e.g. a same-frame
## cancel), or if the current legal-target set is empty.
##
## [b]"Queue a forward jump with no prior target" IS the seeding
## mechanism[/b] — deliberately not a separate code path. [method next_target_id]'s
## own documented contract: a [param current_id] not found in [param sorted_ids]
## (which is exactly what happens here the FIRST time this runs after
## entering/re-entering target selection, since the cursor's current board
## tile generally has no unit standing on it, or a unit not in THIS step's
## legal set) is treated as "start from the first entry going forward" — so
## every call site that wants "land on the first legal target" (S1->S2 in
## [method _confirm_selected_card], the S2p->S2q / S2q->S2p transitions in
## [method _after_target_selection_advanced] / [method
## _handle_target_selection_cancel_transition]) simply queues
## [code]_target_jump_forward = true[/code] — the SAME request a real
## [code]battle_next_target[/code] press queues.
##
## [b]Reading [method CursorStateHost.get_current_target] from THIS priority
## (-60), not 100[/b] — a deliberate reading of ADR-0005's own text, flagged
## in this story's report as this implementer's own judgment call rather than
## something the ADR spells out for this exact case: the "must read at
## priority 100" obligation ([method CursorStateHost.get_current_target]'s
## own doc comment) is stated for "callers belonging to 機制六⑥(下游讀取方)"
## — readers that need the FULLY SETTLED per-frame value, after ③'s own
## write. Role ② is not such a reader: it runs BEFORE ③ by architecture
## design (that is the entire point of the (-100,-25) window), and here it
## reads the pre-③ value purely to establish ITS OWN basis for computing a
## new target, which becomes part of what ③/⑥ later observe as settled — not
## a claim about the settled value itself.
func _apply_pending_target_jump() -> void:
	if not _target_jump_requested:
		return
	_target_jump_requested = false
	if not _card_selecting_target:
		return

	var forward: bool = _target_jump_forward
	var legal_ids: Array[int] = _controller.legal_targets()
	if legal_ids.is_empty():
		return
	var positions: Dictionary[int, Vector2i] = {}
	for id: int in legal_ids:
		positions[id] = _state.position_of(id)
	var sorted_ids: Array[int] = sort_targets_by_position(legal_ids, positions)

	var current_unit_id: int = -1
	var current: CursorTarget = CursorStateHost.get_current_target()
	if current != null and current.surface == CursorTypes.SurfaceType.BOARD_TILE:
		var current_cell: Vector2i = CursorTypes.decode_tile(current.id, BoardCoords.BOARD_COLS)
		var current_unit: Unit = _state.unit_at(current_cell)
		if current_unit != null:
			current_unit_id = current_unit.id

	var next_id: int = next_target_id(current_unit_id, sorted_ids, forward)
	if next_id == -1:
		return
	var tile_id: int = CursorTypes.encode_tile(positions[next_id], BoardCoords.BOARD_COLS)
	CursorStateHost.set_target(CursorTarget.make(CursorTypes.SurfaceType.BOARD_TILE, tile_id))


## Story 009 (moved from story-008's scope by 2026-10-13 manager ruling; full
## five-option evaluation in
## [code]docs/architecture/cursor-device-authority-for-board-tile-2026-10-13.md[/code])
## — mouse-path counterpart to [method _apply_pending_target_jump] above,
## consumed by the SAME [_TargetRetargetActor]'s [method Node._process] at
## [code]process_priority = -60[/code] (ADR-0005 R5-2's open interval — [method
## CursorStateHost.set_target] may only be called from strictly between -100
## and -25).
##
## [b]Unconditional per frame, not request-flag-gated[/b] — unlike [method
## _apply_pending_target_jump] (a discrete "jump" queued from an edge-
## triggered key press), the mouse has no discrete-event concept here: it is
## continuous tracking, mirroring [method _update_cursor_visual]'s own MOUSE
## branch below (which independently recomputes the same cell from the same
## [member _last_mouse_window_pos] for ITS OWN purpose — see that method's
## doc comment). Both call sites go through the shared [method
## _window_pos_to_cell] helper (that helper's own doc comment: "no call site
## may re-derive the scale/rect/transform math itself"), so there is exactly
## ONE cell-computation rule, just two call sites — not the "two trackers"
## shape this story exists to retire.
##
## [b]Gate order, structured as early-return rejects first[/b]:
## 1. Card play / forced discard in progress — mouse is not wired for either
##    path (mirrors [method _handle_mouse_button]'s own identical guard; see
##    that method's own doc comment for why).
## 2. [method CursorStateHost.get_device_authority] is not
##    [constant CursorTypes.Authority.MOUSE] — device authority belongs to
##    keyboard/gamepad this frame, so a stale mouse position must not
##    overwrite [CursorStateHost]'s target (this read happens at [code]-60[/code],
##    strictly after [code]CursorStateHost[/code]'s own arbitration at
##    [code]-100[/code] — structurally zero staleness, per the architecture
##    opinion doc's 第零節 frame-ordering table).
## 3. [method _window_pos_to_cell] of [member _last_mouse_window_pos] lands
##    out of board bounds — an off-board mouse must not write a target
##    (mirrors [method _handle_mouse_button]'s own bounds check).
##
## [b][method CursorStateHost.set_target]'s return value is checked[/b] —
## [constant CursorState.SetTargetResult.REJECTED_REENTRANT] (another write
## mid-flight) is the only documented way this call can fail; per this
## project's own registered failure shape (an unchecked enum return silently
## degrading into "nothing happened" — [constant
## CursorSurfaceRegistry.RegisterResult.DUPLICATE_TAG_REJECTED] is the
## precedent), a failure is reported rather than swallowed, mirroring [method
## Node._ready]'s own identical check when it seeds the initial target.
##
## ⚠️ [b]Known, accepted behavior changes (2026-10-13 manager ruling, written
## into this story's Acceptance Criteria)[/b]: reclaiming board-cursor
## authority from keyboard/gamepad back to mouse now requires
## [member MouseReclaimThresholdConfig.board_tile_threshold_px] (currently a
## PROVISIONAL 75px) of accumulated net displacement rather than any motion at
## all; and E1 (holding a directional input can indefinitely veto mouse
## reclaim — a frozen, registered, 100% reproducible defect) becomes reachable
## from this, the main board path, for the first time. Neither is this
## method's bug to fix — see the architecture opinion doc cited above for the
## full analysis.
func _apply_mouse_target_if_authoritative() -> void:
	if _controller.is_card_play_in_progress() or _controller.has_pending_discard():
		return
	if CursorStateHost.get_device_authority() != CursorTypes.Authority.MOUSE:
		return
	var cell: Vector2i = _window_pos_to_cell(_last_mouse_window_pos)
	if not BoardCoords.is_in_bounds(cell):
		return
	var tile_id: int = CursorTypes.encode_tile(cell, BoardCoords.BOARD_COLS)
	var result: CursorState.SetTargetResult = CursorStateHost.set_target(
		CursorTarget.make(CursorTypes.SurfaceType.BOARD_TILE, tile_id)
	)
	if result != CursorState.SetTargetResult.APPLIED:
		push_error(
			"BattleScreen: CursorStateHost.set_target() returned %s instead of APPLIED while tracking mouse-authoritative cursor position."
			% result
		)


## Story U-013 (ADR-0005 機制六⑥) — called from [method _process] only (see
## that method's own comment), never from [method _input]. Reads
## CursorStateHost's per-frame-arbitrated state and, if the target is valid
## and a unit stands on its cell, tries [method BattleController.select_target]
## then (only if that was rejected) [method BattleController.select_second_target]
## — trying both rather than tracking which step the session is at avoids
## re-deriving [CardPlaySession]'s own step (both methods are safe, side-
## effect-free no-ops when their own leading step-gate does not match — see
## [method CardPlaySession.select_target] / [method
## CardPlaySession.select_second_target]'s own code), the same "never
## re-derive the transition table" discipline [member _card_selecting_from_hand]'s
## own doc comment already establishes for this file.
##
## 不合法的格子仍然走得到(見 [method cursor_navigate]),但這裡是唯一會真的
## 拒絕的地方 —— [param unit] 為 null(空格)或兩個 select_* 呼叫都回傳
## [code]false[/code](不合法目標)時直接不動作,游標留在原地,可以繼續移動
## 再按一次確認(Implementation Note #3)。
func _apply_target_confirm_from_cursor_state() -> void:
	if not _card_selecting_target:
		return
	if not CursorStateHost.is_current_target_valid():
		return
	var target: CursorTarget = CursorStateHost.get_current_target()
	if target == null or target.surface != CursorTypes.SurfaceType.BOARD_TILE:
		return
	var cell: Vector2i = CursorTypes.decode_tile(target.id, BoardCoords.BOARD_COLS)
	var unit: Unit = _state.unit_at(cell)
	if unit == null:
		return

	# Story U-014 (2026-09-24 "消除重複" ruling) — no local target mirrors to
	# write here anymore; _open_card_confirm_panel() reads
	# BattleController.selected_target_a()/selected_target_b() directly once
	# CONFIRMING is reached.
	var advanced: bool = _controller.select_target(unit.id)
	if not advanced:
		advanced = _controller.select_second_target(unit.id)
	if advanced:
		_after_target_selection_advanced()


## Story U-013 — shared tail for both successful [method
## _apply_target_confirm_from_cursor_state] branches. [method
## BattleController.legal_targets]'s OWN return value (not a re-derivation of
## [CardPlaySession]'s step table) decides which happened: empty means the
## session moved past target selection entirely into CONFIRMING (S3, for
## either 甲類's single pick or 丙類's second pick — [method
## CardPlaySession.legal_targets] only returns non-empty at SELECTING_TARGET/
## SELECTING_TARGET_B); non-empty means a 丙類 first pick just landed the
## session at SELECTING_TARGET_B (S2q), still target selection.
##
## 🔴 Known, disclosed gap — see [member _card_selecting_from_hand]'s own doc
## comment's "still-open gap" paragraph: reaching CONFIRMING here unregisters
## [constant CursorTypes.SurfaceType.BOARD_TILE], and cancelling back OUT of
## CONFIRMING does not currently re-register it. S3 has no built UI yet
## (U-014), so this is not reachable through anything this story wires end to
## end.
func _after_target_selection_advanced() -> void:
	var legal: Array[int] = _controller.legal_targets()
	if legal.is_empty():
		_card_selecting_target = false
		# Kept on ONE line — see _confirm_selected_card()'s matching comment
		# for why (frame_buffer_ordering_test.gd's scanner is line-based).
		var unregister_result: CursorSurfaceRegistry.RegisterResult = CursorStateHost.unregister_surface(CursorTypes.SurfaceType.BOARD_TILE)
		if unregister_result != CursorSurfaceRegistry.RegisterResult.REGISTERED:
			push_error(
				"BattleScreen: CursorStateHost.unregister_surface(BOARD_TILE) returned %s instead of REGISTERED -- was it already unregistered by something else?"
				% unregister_result
			)
		# Story U-014 — legal_targets() empty here means CONFIRMING (S3) was
		# just reached (see this method's own doc comment for why that
		# reading is unambiguous at this call site). This closes the
		# previously disclosed gap: S3 now has a real UI.
		_open_card_confirm_panel()
	else:
		_target_jump_requested = true
		_target_jump_forward = true
	_refresh_view()


## story-028:牌面文字的唯一取用入口 —— 查 [member _card_flavor_texts] 後經
## [method CardText.render] 帶入卡表數字。確認面板與手牌兩處都必須走這裡,不得各自替換。
func _card_face_text(card: Card) -> String:
	return CardText.render(card, _card_flavor_texts.get(card.id, ""))


## story-029:牌名(card_name 欄)的唯一取用入口。確認面板標題與手牌 Z3 標題行共用;
## 無此 id 或空牌名 -> ""(確認面板退回卡片編號,Z3 不顯示標題行)。牌名不含 {記號},不需 render。
func _card_face_name(card: Card) -> String:
	var n: String = _card_names.get(card.id, "")
	if n.is_empty() and CampfireCardNamer.is_camp_card(card):
		return CampfireCardNamer.name_of(card)
	return n


## Story U-014 — builds every value the S3 confirm panel needs, reading the
## selected card/targets straight from [method BattleController.selected_card]/
## [method BattleController.selected_target_a]/[method
## BattleController.selected_target_b] (2026-09-24 "消除重複" ruling — no
## screen-local copy of any of this exists anymore), plus [member _state] and
## [member _card_flavor_texts], and hands it to [CardConfirmPanel]'s
## display-only API. Called exactly once, from [method
## _after_target_selection_advanced] the moment [CardPlaySession] reaches
## CONFIRMING — see that method's own doc comment.
##
## 🔴 [member card_confirm_strength_provider] is left unset by every call site
## in this file today (2026-09-24 manager ruling — see that field's own doc
## comment: "維持留白＋提示", not wired to any real data source this story).
## [method CardConfirmPanel.show_permanent_write_confirmation] is called with
## [code]strength_available = false[/code] whenever the Callable is unset,
## which is unconditionally true today.
func _open_card_confirm_panel() -> void:
	# Story U-014 (2026-09-24 "消除重複" ruling) — reads directly from
	# BattleController's new read-only forwarders instead of a screen-local
	# mirror. Structurally, [method BattleController.selected_card] cannot be
	# null here: this method is only ever reached from
	# [method _after_target_selection_advanced], which is only ever reached
	# after a successful [method BattleController.select_target] / [method
	# BattleController.select_second_target] call — and neither of those can
	# return [code]true[/code] unless [CardPlaySession] already moved past
	# [constant CardPlaySession.Step.SELECTING_CARD] (which is the ONLY step
	# transition that sets [member CardPlaySession._selected_card]).
	#
	# 🔴 The null check below is kept anyway as defense in depth, not because
	# a reachable trigger is known — the trigger this project actually hit
	# (an existing test calling [method BattleController.select_card] directly,
	# bypassing this screen's own [method _confirm_selected_card]) no longer
	# applies: that direct call still sets [CardPlaySession]'s own real
	# [code]_selected_card[/code], which [method BattleController.selected_card]
	# now reads straight from — there is no more screen-local copy that call
	# path could leave out of sync. Verified unreachable through this project's
	# own state machine (every path to CONFIRMING/SELECTING_TARGET/
	# SELECTING_TARGET_B requires [CardPlaySession._selected_card] non-null —
	# see [code]tests/integration/ui/card_confirm_panel_test.gd[/code]'s own
	# derivation, same file). This guard's only remaining test coverage is a
	# deliberately adversarial spy [CardPlaySession] subclass that overrides
	# [method CardPlaySession.selected_card] to lie — see that test file's
	# [code]_MutantCardPlaySessionLiesAboutSelectedCard[/code] — not a
	# naturally-reachable production scenario.
	var card: Card = _controller.selected_card()
	if card == null:
		push_error(
			"BattleScreen: _open_card_confirm_panel() reached CONFIRMING with "
			+ "BattleController.selected_card() == null -- the confirm panel "
			+ "cannot be shown. This should be structurally unreachable; see "
			+ "this method's own doc comment."
		)
		return
	_card_confirming = true
	var card_title: String = _card_face_name(card)
	var target_a_id: int = _controller.selected_target_a()
	var target_b_id: int = _controller.selected_target_b()

	match card.category:
		Card.Category.TEMPORARY_STAT_MODIFIER, Card.Category.HEAL:
			# story-020a(取代 story-017 佔位):補血卡不再顯示 0/0 的 ΔATK/ΔDEF 列;固定雙人
			# 甲類(target_b 已定)的兩人都會吃到修正(CardPlaySession.confirm 的 recipient_ids),
			# 故「作用對象」顯示兩人、並隱藏只對單一對象成立的「既有修正/合併後」列。
			var is_heal: bool = card.category == Card.Category.HEAL
			var two_recipients: bool = (not is_heal) and target_b_id >= 1
			var cost_block: CardConfirmPanel.CostBlock = _build_cost_block(card, target_a_id)
			var target: Unit = _state.unit_by_id(
				target_b_id if (card.category == Card.Category.HEAL and target_b_id >= 1) else target_a_id
			)
			var existing: Array[Dictionary] = []
			for modifier: CardModifier in target.active_modifiers():
				existing.append({
					"source_name": modifier.source_name,
					"atk_delta": modifier.atk_delta,
					"def_delta": modifier.def_delta,
					"remaining_turns": modifier.remaining_turns,
				})
			# Preview of ATK_eff/DEF_eff AFTER this card applies — confirm() has
			# not run yet at S3, so target.effective_atk()/effective_def() still
			# reflect the CURRENT (pre-card) value. This calls the SAME real
			# CardModifierRules functions Unit.effective_atk()/effective_def()
			# themselves call (per that file's own doc comment: base + clamped
			# sum, then floored at 0) against a hypothetical modifier list, rather
			# than approximating with target.effective_atk() + card.delta_atk —
			# the clamp is non-linear near its bounds, so a plain addition could
			# silently disagree with what confirm() will actually produce.
			var hypothetical: Array[CardModifier] = target.active_modifiers()
			hypothetical.append(
				CardModifier.new(card.id, card.delta_atk, card.delta_def, card.duration_rounds)
			)
			var preview_atk: int = CardModifierRules.effective_atk(target.atk, hypothetical, _state.card_modifier_tuning)
			var preview_def: int = CardModifierRules.effective_def(target.def, hypothetical, _state.card_modifier_tuning)
			_card_confirm_panel.show_temporary_modifier_confirmation(
				card.id, card_title, unit_display_name(target),
				card.delta_atk, card.delta_def, card.duration_rounds,
				existing, preview_atk, preview_def,
				cost_block, not is_heal, not two_recipients
			)
			if two_recipients:
				_card_confirm_panel.show_pair_target(
					unit_display_name(_state.unit_by_id(target_a_id)),
					unit_display_name(_state.unit_by_id(target_b_id))
				)
				# story-020d:兩人各一行合併後數值,逐人呼叫同一個引擎合併函式(同單人卡),UI 不自算。
				var pair_rows: Array[Dictionary] = []
				for pair_id: int in [target_a_id, target_b_id]:
					var pair_unit: Unit = _state.unit_by_id(pair_id)
					var pair_mods: Array[CardModifier] = pair_unit.active_modifiers()
					pair_mods.append(CardModifier.new(card.id, card.delta_atk, card.delta_def, card.duration_rounds))
					pair_rows.append({
						"name": unit_display_name(pair_unit),
						"atk": CardModifierRules.effective_atk(pair_unit.atk, pair_mods, _state.card_modifier_tuning),
						"def": CardModifierRules.effective_def(pair_unit.def, pair_mods, _state.card_modifier_tuning),
					})
				_card_confirm_panel.show_pair_effective_rows(pair_rows)
			if is_heal:
				# story-020d:補血預覽值由引擎 preview_heal 提供(與結算同一個 _heal_amount)。
				var heal_preview: Dictionary = _controller._card_play_session.preview_heal(card, target.id)
				if not heal_preview.is_empty():
					_card_confirm_panel.show_heal_preview(
						int(heal_preview["before"]), int(heal_preview["after"]), bool(heal_preview["capped"])
					)
		Card.Category.PERMANENT_AFFINITY_WRITE:
			var target_a: Unit = _state.unit_by_id(target_a_id)
			var target_b: Unit = _state.unit_by_id(target_b_id)
			var strength_result: Dictionary = {"available": false, "current": 0, "projected": 0}
			if card_confirm_strength_provider.is_valid():
				strength_result = card_confirm_strength_provider.call(target_a_id, target_b_id)
			_card_confirm_panel.show_permanent_write_confirmation(
				card.id, card_title, unit_display_name(target_a), unit_display_name(target_b),
				bool(strength_result.get("available", false)),
				int(strength_result.get("current", 0)),
				int(strength_result.get("projected", 0)),
				_build_cost_block(card, target_a_id)
			)
		Card.Category.DIRECT_DAMAGE, Card.Category.COMBO_DAMAGE:
			# story-020c:逐擊預告全部來自 CardPlaySession.preview_strikes()(與結算同一個傷害公式),
			# 這裡只把 id 換成顯示名。
			var strike_rows: Array[Dictionary] = []
			for entry: Dictionary in _controller.preview_strikes():
				strike_rows.append({
					"caster_name": unit_display_name(_state.unit_by_id(int(entry["caster_id"]))),
					"enemy_name": unit_display_name(_state.unit_by_id(int(entry["enemy_id"]))),
					"damage": int(entry["damage"]),
					"hp_before": int(entry["hp_before"]),
					"hp_after": int(entry["hp_after"]),
					"skipped": bool(entry["skipped"]),
				})
			_card_confirm_panel.show_strike_confirmation(
				card.id, card_title, strike_rows,
				card.category == Card.Category.COMBO_DAMAGE,
				_build_cost_block(card, target_a_id)
			)
		_:
			push_error("BattleScreen: _open_card_confirm_panel() unhandled Card.Category %s -- no confirm panel for it yet" % card.category)
			_card_confirming = false
			return


## story-020c — 目前是否正在為直傷/合擊卡「選敵」(付款人已定、等玩家挑敵人)。
## 只在選牌目標選取中成立;確認面板開啟後(_card_selecting_target 已為 false)不成立。
func _is_selecting_enemy_for_damage_card() -> bool:
	if not _card_selecting_target:
		return false
	var card: Card = _controller.selected_card()
	if card == null:
		return false
	if card.category != Card.Category.DIRECT_DAMAGE and card.category != Card.Category.COMBO_DAMAGE:
		return false
	return _controller.selected_target_a() >= 1


## story-020a — 確認鈕是否可用(讀面板當下狀態)。獨立成函式,讓敏感度證明的 mutant 有可覆寫的接縫。
func _confirm_button_enabled() -> bool:
	return _card_confirm_panel.is_confirm_enabled()


## story-020a — 把 015 的 [CardCostPlan](唯一來源;與 [method CardPlaySession.confirm]
## 實際結算用同一個建構函式)逐欄搬進面板的純顯示資料。caster = 目前選定的 target A
## (與 confirm() 傳給建構函式的 [code]_selected_target_a[/code] 相同)。
## 揭露:①「HP 前 → 後」的後值 = 現值 − plan.amount(plan 不帶後值;與 [method CardPlaySession._pay_hp]
## 同一減法);②付不起時 plan 不帶付款人/數字,故只點名「付款人中血量最低者」
## (hp > cost 對 hp 單調,任一人付不起則血量最低者必付不起;並列則全列)。
func _build_cost_block(card: Card, caster_id: int) -> CardConfirmPanel.CostBlock:
	var plan: CardCostPlan = _controller._card_play_session.preview_cost(card, caster_id)
	var block: CardConfirmPanel.CostBlock = CardConfirmPanel.CostBlock.new()
	block.show_relation = card.cost_type == Card.CostType.PAIR
	if plan.reason == CardCostPlan.Reason.CANNOT_AFFORD_HP:
		block.show_relation = false
		block.kind = CardConfirmPanel.CostBlock.Kind.UNAFFORDABLE
		var payers: Array[int] = CardCostPlan.payers_of(card, caster_id)
		var lowest: int = 1 << 30
		for unit_id: int in payers:
			lowest = mini(lowest, _state.unit_by_id(unit_id).hp)
		for unit_id: int in payers:
			if _state.unit_by_id(unit_id).hp == lowest:
				block.unaffordable_names.append(unit_display_name(_state.unit_by_id(unit_id)))
		return block
	if not plan.is_payable():
		block.show_relation = false
		block.kind = CardConfirmPanel.CostBlock.Kind.BLOCKED
		return block
	block.amount = plan.amount
	match plan.relation:
		AffinityRelation.RelationState.POS:
			block.relation = CardConfirmPanel.CostBlock.Relation.POS
		AffinityRelation.RelationState.NEG:
			block.relation = CardConfirmPanel.CostBlock.Relation.NEG
		_:
			block.relation = CardConfirmPanel.CostBlock.Relation.NONE
	match plan.kind:
		CardCostPlan.Kind.HP:
			block.kind = CardConfirmPanel.CostBlock.Kind.HP
			for unit_id: int in plan.payer_ids:
				var payer: Unit = _state.unit_by_id(unit_id)
				block.payer_names.append(unit_display_name(payer))
				block.hp_before.append(payer.hp)
				block.hp_after.append(payer.hp - plan.amount)
		CardCostPlan.Kind.WEAR:
			block.kind = CardConfirmPanel.CostBlock.Kind.WEAR
			block.wear_names.append(unit_display_name(_state.unit_by_id(plan.payer_ids[0])))
			block.wear_names.append(unit_display_name(_state.unit_by_id(card.partner_unit_id)))
			block.wear_now = _state.pair_wear(plan.pair)
			block.wear_cap = _card_cost_tuning.pair_cost_cap()
		_:
			block.kind = CardConfirmPanel.CostBlock.Kind.NONE
			# 午休發現 B:零代價卡面板另列施放者(來源 = card.named_unit_id,UI 不自己猜);
			# 沒有點名者(< 1)就留空 = 不顯示該列。
			if card.named_unit_id >= 1:
				var caster: Unit = _state.unit_by_id(card.named_unit_id)
				if caster != null:
					block.caster_name = unit_display_name(caster)
	return block


## Story U-014 (AC-U11) — consumed once per frame from [method _process],
## never from [method _input] (see [member _card_confirm_pending_press]'s own
## doc comment). No-op if [member _card_confirming] is already false — e.g. a
## same-frame confirm-then-cancel race, or this screen having left CONFIRMING
## through some other path before this ran. [method CardPlaySession.confirm]'s
## own [constant CardPlaySession.Step.CLOSED] structural guard is what makes
## calling [method BattleController.confirm] here safe even if this were ever
## reached more than once for the same confirmation — this early-out is what
## keeps that from ever actually happening.
func _apply_pending_card_confirm() -> void:
	if not _card_confirming:
		return
	# story-020a AC2:付不起(確認鈕停用)時拒絕確認 —— 面板不關、零寫入(連 controller 都不呼叫)。
	if not _confirm_button_enabled():
		return
	if _controller.confirm():
		_card_confirming = false
		# Story U-014 (2026-09-24 "消除重複" ruling) — no local mirrors to
		# clear here anymore; CardPlaySession's own _reset_to_closed() (called
		# internally by a successful confirm()) already clears its real
		# _selected_card/_selected_target_a/_selected_target_b.
		_card_confirm_panel.hide_panel()
		# Story 008 — CardPlaySession.confirm() always closes back to S0 on
		# success: reclaim BOARD_TILE for the normal move/attack path.
		var register_result: CursorSurfaceRegistry.RegisterResult = CursorStateHost.register_surface(CursorTypes.SurfaceType.BOARD_TILE, self)
		if register_result != CursorSurfaceRegistry.RegisterResult.REGISTERED:
			push_error(
				"BattleScreen: CursorStateHost.register_surface(BOARD_TILE) returned %s instead of REGISTERED after confirming a card play."
				% register_result
			)
		# AC-U1 — Implementation Note 5: confirm() already mutated the
		# target's modifiers (甲類) or wrote to the affinity pool (丙類);
		# Unit.effective_atk()/effective_def() and BattleState.preview_damage()
		# are both live, uncached queries, so the next _refresh_view() call is
		# what makes the change observable. This story does not compute or
		# cache the new damage number itself.
		# 🔴 2026-10-12:preview_damage() 現在回傳 [PreviewDamageResult] —— 上面
		# 「live, uncached」描述的性質不變,只是傷害數字改讀回傳物件的 .damage 欄位。
		_refresh_view()


## Story U-014 — closes the gap [member _card_selecting_from_hand]'s own doc
## comment flagged as "still open" once S3 got a real UI: cancelling OUT of
## CONFIRMING must re-register [constant CursorTypes.SurfaceType.BOARD_TILE]
## and restore [member _card_selecting_target], mirroring [method
## _handle_target_selection_cancel_transition]'s own "S2q -> S2p" branch.
##
## 🔴 2026-09-24 "消除重複" ruling simplified this method considerably. Before
## this ruling, this screen kept its own copies of the selected targets
## ([code]_card_confirm_target_a[/code]/[code]_card_confirm_target_b[/code])
## and had to branch on the card's category here purely to decide WHICH of
## its two local copies [method CardPlaySession.cancel] would have cleared —
## mirroring that method's own CONFIRMING branch (丙類 clears its internal
## [code]_selected_target_b[/code]; 甲類 clears [code]_selected_target_a[/code]).
## Now that this screen holds no such copies at all (see [method
## _open_card_confirm_panel]'s own doc comment), there is nothing left to
## mirror — [CardPlaySession] already did the real clearing internally the
## instant [method BattleController.cancel] (below) returned, and the next
## [method _open_card_confirm_panel] call (if the player re-enters CONFIRMING)
## will read whatever is left over straight from
## [method BattleController.selected_target_a]/[method
## BattleController.selected_target_b]. The category branch, and the null
## guard an independent review previously required around it, are both gone
## because there is no longer a local field for either to protect.
func _handle_card_confirm_cancel_transition() -> void:
	_card_confirming = false
	_card_confirm_panel.hide_panel()
	if _controller.selected_card() == null:
		# story-017 (F9): a fixed-target card never had a target step; the session
		# stepped back to SELECTING_CARD (card cleared). Back to the hand (S1);
		# BOARD_TILE stays unregistered, as it is throughout S1.
		_card_selecting_target = false
		_card_selecting_from_hand = true
		return
	_card_selecting_target = true
	var register_result: CursorSurfaceRegistry.RegisterResult = CursorStateHost.register_surface(CursorTypes.SurfaceType.BOARD_TILE, self)
	if register_result != CursorSurfaceRegistry.RegisterResult.REGISTERED:
		push_error(
			"BattleScreen: CursorStateHost.register_surface(BOARD_TILE) returned %s instead of REGISTERED while cancelling out of the S3 confirm panel."
			% register_result
		)
	_target_jump_requested = true
	_target_jump_forward = true


## Story U-013 — called from the [member _card_selecting_target] branch of
## [method _input] immediately after a [code]battle_cancel[/code] press calls
## [method BattleController.cancel]. Distinguishes the two destinations
## [method CardPlaySession.cancel] can reach FROM SELECTING_TARGET/
## SELECTING_TARGET_B purely from [method BattleController.legal_targets]'s
## OWN post-call return value — see [member _card_selecting_from_hand]'s doc
## comment for why an empty result is unambiguous here specifically (never
## re-deriving [CardPlaySession]'s full transition table): [method
## CardPlaySession.cancel]'s SELECTING_TARGET branch only ever steps to
## SELECTING_CARD, and its SELECTING_TARGET_B branch only ever steps to
## SELECTING_TARGET — CONFIRMING is never a destination from either, only ever
## a source (see that method's own code) — so within this call site
## specifically, "legal_targets() is empty" unambiguously means SELECTING_CARD
## (S1), never CONFIRMING.
func _handle_target_selection_cancel_transition() -> void:
	var legal: Array[int] = _controller.legal_targets()
	if legal.is_empty():
		# S2/S2p -> S1 (SELECTING_CARD). 2026-09-24 "消除重複" ruling: no
		# local mirrors left to clear here — CardPlaySession.cancel()'s
		# SELECTING_TARGET branch already clears its own real _selected_card
		# AND _selected_target_a internally; the next _confirm_selected_card()
		# call (S1 -> S2 again) reads whatever is current straight from
		# BattleController.
		_card_selecting_target = false
		_card_selecting_from_hand = true
		# Kept on ONE line — see _confirm_selected_card()'s matching comment
		# for why (frame_buffer_ordering_test.gd's scanner is line-based).
		var unregister_result: CursorSurfaceRegistry.RegisterResult = CursorStateHost.unregister_surface(CursorTypes.SurfaceType.BOARD_TILE)
		if unregister_result != CursorSurfaceRegistry.RegisterResult.REGISTERED:
			push_error(
				"BattleScreen: CursorStateHost.unregister_surface(BOARD_TILE) returned %s instead of REGISTERED -- was it already unregistered by something else?"
				% unregister_result
			)
	else:
		# S2q -> S2p (SELECTING_TARGET) — stays registered, reseed onto the
		# (now S2p) legal set's first entry. No local mirror to clear (see
		# the "legal.is_empty()" branch's own comment above).
		_target_jump_requested = true
		_target_jump_forward = true


# Confirm action bound to the project-level "battle_confirm" input action
# (project.godot [input]: keyboard Enter/KP-Enter/Space, gamepad Bottom
# Action button — Xbox A / Sony Cross / Switch B). Added 2026-08-27 because
# no built-in ui_* action alone covers both devices for a confirm/select
# semantic: ui_accept has no default gamepad binding, and ui_select's only
# gamepad binding is the Top Action button (Y/Triangle/X), an unusual choice
# for "confirm" — see the class doc comment / task report for the full
# measured InputMap gap this closed.
func _confirm_at_cursor() -> void:
	if not BoardCoords.is_in_bounds(_cursor_cell):
		return
	# 2026-10-29 管理者裁決(story-023,取代 story-013 的二段確認):攻擊不再跳確認框。
	# 鍵盤/手把按確認 → 直接走與滑鼠點擊(_handle_mouse_button)同一條結算路徑
	# _handle_click_tile_result(_click_tile_with_egm(cell)),不得另寫第二份。
	# Story 011 (U-T7, M1 audit 2026-09-29) — same gap and same fix as the
	# matching call in _handle_mouse_button(): the return value used to be
	# discarded. See _handle_click_tile_result()'s own doc comment.
	_handle_click_tile_result(_click_tile_with_egm(_cursor_cell))


# "End my faction phase" — invoked via
# [signal BattleMenu.end_faction_phase_confirmed], connected in _ready() (see
# that connection, and _handle_battle_menu_pressed()'s neighboring doc
# comment for the full menu -> signal -> here path). This function is no
# longer reached by a direct keypress.
#
# History: originally (2026-08-27) bound directly to the project-level
# "battle_end_phase" input action (project.godot [input]: keyboard Escape,
# gamepad Right Action button — Xbox B / Sony Circle / Switch A), added
# alongside battle_confirm because the built-in ui_cancel this used to be
# bound to has no default gamepad binding, which would otherwise have left a
# gamepad-only player unable to ever hand the turn to the enemy. Story U-016
# (2026-09-24) removed that keypress dispatch in favor of the menu row above
# — the battle_end_phase action itself still exists in project.godot but now
# keeps zero bindings (see the "Story U-016" comment near
# _unhandled_input()'s battle_confirm handling, where the removed dispatch
# used to live).
#
# story-018-enemy-phase-stepped-playback.md: REWRITTEN from a single
# synchronous run_enemy_phase() call into a cross-frame loop over
# BattleController.step_enemy_phase() — see that method's own doc comment for
# why it, not run_enemy_phase(), is the entry point a presentation layer must
# drive (run_enemy_phase()'s signature and behavior are unchanged; the two
# are parallel drivers over the same shared per-unit rule, never calling each
# other). battle_controller.gd itself stays fully synchronous end to end (no
# await anywhere in step_enemy_phase()'s own call chain) — every await below
# is this function's own, never anything battle_controller.gd does.
#
# 🔴 PAUSE PLACEMENT (binds even though the flag itself is not implemented
# yet): ADR-0001 mechanism 二's deadlock detection requires
# authoritative_write_in_progress to never remain true across two consecutive
# _process frames. That flag has NO field anywhere in src/ today (see
# step_enemy_phase()'s own doc comment and this story's AC-E1 section) — but
# the pause point below must already sit on the correct side of that future
# check, not be retrofitted later. The await is placed STRICTLY BETWEEN two
# step_enemy_phase() calls, never inside one: each call commits and returns
# fully synchronously, so at the moment this function suspends, no
# authoritative write is or ever could be in progress. Whoever eventually
# builds the real flag does not need to re-derive this — the placement is
# already on the correct side of it.
#
# 🔴 CORRECTED 2026-10-13 — "That flag has NO field anywhere in src/
# today" (the PAUSE PLACEMENT paragraph above) is now FALSE. As of
# 2026-10-12 (stories 003b / 003c / 017) authoritative_write_in_progress is
# a real guarded read-only property on BattleState, internally a depth
# counter rather than a bool (ADR-0001, 2026-10-05 ruling on nested
# commits). Check it with a line-start anchor so this very comment cannot
# match itself:
#   grep -rn "^var authoritative_write_in_progress" src/ --include=*.gd
#
# This comment cited step_enemy_phase()'s doc comment in
# battle_controller.gd, which in turn cited CardPlaySession's. The ROOT was
# corrected first; these two citers were not, and stayed stale — found
# 2026-10-13 by the coordinator, both corrected under the same manager
# approval. Correcting a root claim does not propagate to the prose citing
# it; that is this project's most-registered failure shape.
#
# WHAT DOES NOT CHANGE: the pause placement reasoning above is unaffected
# and still correct — it was deliberately written to sit on the right side
# of a check that did not exist yet, and that check now exists. The await
# is still STRICTLY BETWEEN two step_enemy_phase() calls, so ADR-0001
# mechanism 二's requirement (the flag must never stay true across two
# consecutive _process frames) is satisfied by the real flag exactly as it
# would have been by the planned one. No code change is required here —
# only the premise sentence was stale.
#
# 🔴 Re-entrancy (AC-E4): the SAME phase-guard below is what keeps this
# function from double-driving the phase if it is invoked again while a
# stepped playback is already running. BattleController.phase() stays
# ENEMY_ACTING for the entire loop below (it only becomes PLAYER_INPUT on the
# call that finalizes the phase), so a second invocation arriving mid-playback
# sees ENEMY_ACTING (not PLAYER_INPUT) and falls straight through to the loop
# condition below, which is ALSO already false-for-a-second-caller in
# practice — see this function's 2026-09-24 doc update (Story U-016) for why
# the only real caller left after that story never fires twice concurrently.
# This is proven by a real test, not assumed by inspection — see
# tests/integration/ui/battle/battle_screen_enemy_phase_playback_test.gd
# (placed alongside this file's other integration tests under
# tests/integration/ui/battle/, mirroring src/ui/battle/ — this story's own
# text suggested tests/integration/gameplay/battle/, which does not match
# where this screen's existing integration tests already live) — because
# this function is now a coroutine: a second call starts running "at the
# same time" as the first from the caller's point of view, which is a
# meaningfully different situation from the old synchronous version this
# exact guard used to protect.
#
# 🔴 Host lifecycle (ADR-0001 line 262, cross-frame coroutine obligation):
# this coroutine's host is this BattleScreen node itself, whose lifetime
# spans the entire battle (it is this screen's own script, not a transient
# child panel) — not a temporary node that could be queue_free()'d out from
# under a suspended await. Every await below is followed by an
# is_instance_valid(self) guard before touching any member state, so a screen
# teardown mid-playback (e.g. returning to a menu) aborts the loop instead of
# resuming into a freed instance.
#
# 🔴 Story U-016 (2026-09-24) — this function's NAME and its PLAYER_INPUT-
# entry behavior are both kept byte-for-byte unchanged (existing spy
# subclasses in battle_screen_enemy_phase_playback_test.gd override this
# exact method name and existing call sites there always invoke it from
# PLAYER_INPUT — rewriting either would mean rewriting that whole test file,
# not a change this story's scope calls for). What changed is additive only:
# the top guard now also tolerates being invoked when phase() is ALREADY
# ENEMY_ACTING, skipping the (now redundant) end_faction_phase() call and
# going straight to the drain loop. This is what lets
# [signal BattleMenu.end_faction_phase_confirmed] connect DIRECTLY to this
# same method (see _ready()) without a second, duplicate copy of the loop
# below — BattleMenu._on_end_phase_row_pressed() already calls
# BattleController.end_faction_phase() itself before emitting that signal
# (see that method's own doc comment: "the ONE place that can correctly pick
# 'call the SAME driver _end_faction_phase_pressed() already uses'" — this IS
# that place). Calling this from any OTHER phase (FINISHED) still no-ops.
func _end_faction_phase_pressed() -> void:
	if _controller.phase() == BattleController.Phase.PLAYER_INPUT:
		_controller.end_faction_phase()
	elif _controller.phase() != BattleController.Phase.ENEMY_ACTING:
		return
	_diagnostic_enemy_acting_process_frame_count = 0
	_diagnostic_step_enemy_phase_call_count = 0

	while _controller.phase() == BattleController.Phase.ENEMY_ACTING:
		var positions_before: Dictionary = {}
		for enemy: Unit in _state.units_of(Unit.Faction.ENEMY):
			positions_before[enemy.id] = _state.position_of(enemy.id)
		_controller.step_enemy_phase()
		_diagnostic_step_enemy_phase_call_count += 1
		await _play_enemy_moves_cell_by_cell(positions_before)
		if not is_instance_valid(self):
			return
		# story-018: rebuild after EVERY step, not once at the end — otherwise
		# the cross-frame pause below has nothing new to show and the whole
		# point of stepping is lost. _refresh_view()'s own doc comment already
		# discloses the ~50-node rebuild cost per call; paying it once per
		# enemy step (not once per _process frame) is the same known,
		# deliberate trade-off this story's Implementation Note #4 calls for.
		_refresh_view()
		if _controller.phase() != BattleController.Phase.ENEMY_ACTING:
			return
		await get_tree().create_timer(ENEMY_STEP_PAUSE_SECONDS).timeout
		if not is_instance_valid(self):
			return


## 逐格播放這一步裡移動過的敵人:沿 [method BattleState.move_path](與移動規則同一次
## 搜尋,不會穿過我方)一格一格畫過去,最後清掉覆蓋、回到真實位置。
func _play_enemy_moves_cell_by_cell(positions_before: Dictionary) -> void:
	for id: int in positions_before:
		var unit: Unit = _state.unit_by_id(id)
		if unit == null or not unit.is_alive():
			continue
		var from: Vector2i = positions_before[id]
		if _state.position_of(id) == from:
			continue
		var path: Array[Vector2i] = _state.move_path(id, from)
		for cell: Vector2i in path.slice(0, path.size() - 1):
			_display_cell_override[id] = cell
			_refresh_view()
			await get_tree().create_timer(ENEMY_MOVE_CELL_SECONDS).timeout
			if not is_instance_valid(self):
				return
		_display_cell_override.erase(id)
	_refresh_view()


# Repositions/toggles the self-drawn cursor sprite based on current device
# authority — never native Control hover/focus, per the class doc comment.
#
# Also owns the preview's refresh gating. _refresh_view() rebuilds every
# piece, highlight and line node on the board, so calling it once per frame
# would free and re-create ~50 nodes every frame for no reason. Instead the
# resolved (cell, active) pair is compared against the pair _refresh_view()
# recorded the last time it ran, and a rebuild happens only when that pair
# actually changed.
#
# _cursor_active is the "cursor is nowhere" flag. Under mouse authority the
# pointer can sit off the board entirely, and that is a genuinely different
# state from "cursor is still on its last cell": the preview has to clear
# rather than keep showing a projection for a tile the player is no longer
# pointing at.
func _update_cursor_visual() -> void:
	# Story 028 O:敵方回合/戰鬥結束時不畫游標框(截圖 08、09 左側殘留空白方框)。
	if _controller.phase() != BattleController.Phase.PLAYER_INPUT:
		_cursor_active = false
		_board_view.clear_cursor()
		if _cursor_active != _rendered_cursor_active:
			_refresh_view()
		return
	# Story 009 — gate switched from this screen's own (now-retired)
	# DeviceAuthority tracker to CursorStateHost's equivalent query. Each
	# branch's BODY is unchanged: this one still independently recomputes the
	# cell from _last_mouse_window_pos (see _apply_mouse_target_if_authoritative()'s
	# own doc comment for why that duplication is the shared-helper pattern,
	# not the "two trackers" problem this story retires), and the else branch
	# already read CursorStateHost.get_current_target() before this change
	# (Story 008).
	if CursorStateHost.get_device_authority() == CursorTypes.Authority.MOUSE:
		var cell: Vector2i = _window_pos_to_cell(_last_mouse_window_pos)
		if BoardCoords.is_in_bounds(cell):
			_cursor_cell = cell
			_cursor_active = true
			_board_view.set_cursor(cell)
		else:
			_cursor_active = false
			_board_view.clear_cursor()
	else:
		# Story 008 unit 3b (point 4/4, AC-2) — _handle_directional() no
		# longer writes _cursor_cell (point 3/4, see that method's own doc
		# comment), so this branch can no longer assume _cursor_cell is
		# already current. Reads CursorStateHost's per-frame-arbitrated
		# target instead — safe here specifically because THIS screen's own
		# _process() runs at process_priority 100 (_init()'s own doc comment:
		# "the engine default priority (0) to 100"), which is exactly the
		# priority ADR-0005 mandates for 機制六⑥ "下游讀取方" callers of
		# get_current_target(). A null/non-BOARD_TILE target (e.g. transient
		# mid-handoff to card-play) leaves _cursor_cell at its last known
		# value rather than snapping to a decoded garbage cell.
		var target: CursorTarget = CursorStateHost.get_current_target()
		if target != null and target.surface == CursorTypes.SurfaceType.BOARD_TILE:
			_cursor_cell = CursorTypes.decode_tile(target.id, BoardCoords.BOARD_COLS)
		_cursor_active = true
		_board_view.set_cursor(_cursor_cell)

	if _cursor_cell != _rendered_cursor_cell or _cursor_active != _rendered_cursor_active:
		_refresh_view()


# Story 015 — maps TurnOrder.ActionState -> BoardView.ActionFlag so
# board_view.gd never gains a gameplay dependency (same "caller does the enum
# translation" contract this file's own tone -> LineTone mapping already
# establishes for set_affinity_lines()). NOT_FOUND cannot occur for any id
# this is ever called with — every id passed in comes from _state.units_of(),
# which only yields units TurnOrder has registered — but is mapped
# defensively to DONE (the "nothing left to show" state) rather than
# asserted away, matching coding-standards.md's standing rule against using
# assert() to guard an "unreachable" branch in a function returning an enum.
func _action_flag_for_state(state: TurnOrder.ActionState) -> BoardView.ActionFlag:
	match state:
		TurnOrder.ActionState.NONE_USED:
			return BoardView.ActionFlag.NONE_USED
		TurnOrder.ActionState.ATTACK_ONLY:
			return BoardView.ActionFlag.ATTACK_ONLY
		TurnOrder.ActionState.MOVE_ONLY:
			return BoardView.ActionFlag.MOVE_ONLY
		_:
			return BoardView.ActionFlag.DONE


# Full redraw from BattleState — the cursor preview first, then pieces, then
# highlights for whatever is currently selected. Simpler and safer than
# incremental patching for a 13x6 board with 10 units: every signal
# BattleController emits (select/deselect/move/attack) triggers this, as does
# a cursor cell change (see _update_cursor_visual), so there is exactly one
# code path that can ever go stale.
func _refresh_view() -> void:
	# 游標預覽必須先算,因為棋子的血量數字要吃 hp_preview。
	#
	# 三種模式互斥,依序判定:
	#   A 移動預覽 —— 選了單位、游標停在它走得到的格(或它自己腳下)。
	#     線的兩端改從假設座標取,所以游標一移動,線就當場跟著甩過去。
	#     管理者的原話是「我無法得知如何移動才能增加角色能力值」——
	#     線會跟著游標動就是這句話的答案,只畫現況等於沒做。
	#   C 傷害預覽 —— 選了單位、游標停在打得到的敵人身上。
	#   B 其餘 —— 畫現況;游標停在有關係線的單位上時,順帶報它目前的加成。
	var positions: Dictionary[int, Vector2i] = _phi.positions()
	var links: Array[AffinityLink] = _phi.links()
	var selected: int = _controller.selected_unit()

	var line_positions: Dictionary[int, Vector2i] = positions
	var line_statuses: Array[AffinityLineStatus] = AffinityRules.board_lines(positions, links, _state.affinity_tuning)
	var info_text: String = ""
	var preview_target_id: int = -1
	var preview_target_hp: int = -1

	var attack_target_id: int = -1
	if selected != -1 and _cursor_active:
		attack_target_id = _cursor_attack_target_id()

	# battle-hud story-002:EGM 狀態。EGM 關閉時恆為 OFF,下面的分支與改動前逐字相同(AC1)。
	if _cursor_cell != _guess_choice_cell:
		_guess_choice_cell = _cursor_cell
		_guess_choice = EffectGuessTracker.NO_GUESS
	var guess_state: GuessCellState = _guess_cell_state(selected)

	if guess_state == GuessCellState.PENDING:
		# 尚未猜測:預覽文字隱藏(info_text 維持空字串),且關係線也維持「現況」
		# 而非假設座標 —— 假設座標的線色會洩漏真實 delta,等於把答案畫在棋盤上
		# (AC4/AC8:真實數值不得早於標記完成就出現)。
		pass
	elif selected != -1 and _cursor_active and _is_move_preview_cell(selected):
		var hypo: Dictionary[int, Vector2i] = _phi.positions_with(selected, _cursor_cell)
		line_positions = hypo
		line_statuses = AffinityRules.board_lines(hypo, links, _state.affinity_tuning)
		var current_bonus: int = AffinityRules.bonus_for(selected, positions, links, _state.affinity_tuning, _phi.wear_callable())
		var preview_bonus: int = AffinityRules.bonus_for_at(selected, _cursor_cell, hypo, links, _state.affinity_tuning, _phi.wear_callable())
		var affinity_text: String = format_affinity_preview(current_bonus, preview_bonus)
		if guess_state == GuessCellState.LOCKED:
			# 預判模式不動(story-032):維持原本「未隱藏」的好感度文字。
			info_text = format_guess_result(
				affinity_text, _guess_tracker.get_locked_guess(_cursor_cell), preview_bonus - current_bonus
			)
		else:
			# story-032 AC2/AC3:隱藏設定開啟時好感度文字不顯示;旁邊加「減傷 x→y」(皆 0 不顯示)。
			var guard_now: int = _displayed_guard_at(selected, positions[selected], positions)
			var guard_after: int = _displayed_guard_at(selected, _cursor_cell, hypo)
			info_text = compose_info_line(
				"" if _hide_affinity_display_for_this_battle else affinity_text,
				format_guard_move(guard_now, guard_after)
			)
	elif attack_target_id != -1:
		# Φ 一律經由 _phi.phi() 取得,傷害本身一律經由 _state.preview_damage()
		# 取得 —— 兩者都是結算路徑(resolve_attack())內部呼叫的同一批函式,
		# 不是另外推導一次。呼叫點相同,是「畫面上的預覽數字不可能跟實際傷害
		# 對不上」的結構性保證 —— 這句話現在對 Φ、ATK、DEF 三個輸入都成立,
		# 不再只對 Φ 成立(2026-09-09 之前這裡曾直接呼叫 CombatRules.damage()
		# 重算一次,只有 Φ 走共用路徑,ATK/DEF 沒有)。
		var target: Unit = _state.unit_by_id(attack_target_id)
		var phi: int = _phi.phi(selected, attack_target_id)
		# 🔴 2026-10-12:preview_damage() 已遷移為回傳 [PreviewDamageResult]
		# (ADR-0001 契約型別,見 docs/architecture/query-result-scope-boundary-2026-10-12.md)。
		# 🔴 本筆【不】併入下方 move/attack/threat 那組 assert_same_version() 合併顯示核對。
		# 理由(實作者裁決,協調者核可):①assert_same_version() 的契約是「少於 2 筆恆成立」,
		# 而此處此刻只有這一筆 —— 三支疊圖查詢要等 selected != -1 分支才呼叫;②真要湊出
		# 可比對的 ≥2 筆,得把那三支的呼叫時機提前到這裡,等於為了一個檢查搬動既有控制流;
		# ③即使搬了,傷害預覽文字與三層高亮在語意上不是「同一次合併疊圖」—— 後三者疊在
		# 同一張棋盤上、彼此必須一致,而這筆是獨立產生的 info_text,沒有「彼此」可言。
		# 本分支內無 await / 權威寫入 / call_deferred,故它與下方三支「同屬這一次
		# _refresh_view() 執行」仍是結構保證。
		var damage_result: PreviewDamageResult = _state.preview_damage(selected, attack_target_id, phi)
		var damage: int = damage_result.damage
		preview_target_id = attack_target_id
		preview_target_hp = projected_hp(target.hp, damage)
		info_text = format_damage_preview(damage, target.hp, preview_target_hp)
	elif _cursor_active:
		var hovered: Unit = _state.unit_at(_cursor_cell)
		if hovered != null and not _hide_affinity_display_for_this_battle and _unit_has_link(hovered.id, links):
			info_text = format_affinity_current(
				AffinityRules.bonus_for(hovered.id, positions, links, _state.affinity_tuning, _phi.wear_callable())
			)

	_info_label.text = info_text
	if _guess_tracker != null:
		_update_guess_selector_ui(guess_state == GuessCellState.PENDING)
		_update_consistency_counter()
	# story-009:隱藏好感度顯示時棋盤不畫連線(線仍照常算,只是不畫)。
	var shown_line_dicts: Array[Dictionary] = []
	if not _hide_affinity_display_for_this_battle:
		shown_line_dicts = affinity_line_dicts(line_statuses, line_positions)
	_board_view.set_affinity_lines(shown_line_dicts)
	_update_relation_minimap(line_statuses, positions)

	# 只有「選取中的單位」與「游標指著的那一格」會顯示精確數字,其餘只有血條。
	# 理由是量出來的,不是偏好:五名我方單位開局全部直向並排在第 0 欄,
	# 每人都掛一組數字時,每個數字都壓在下一個人的頭上,整欄不可讀
	# (2026-08-28 截圖實測)。下棋要用的兩個數字反而是最讀不到的。
	# 綁在游標而非滑鼠 hover:游標由鍵盤/手把/滑鼠三種裝置共同驅動
	# (CursorStateHost),所以主機端沒有指標也一樣看得到。
	var focus_cell: Vector2i = _cursor_cell if _cursor_active else Vector2i(-1, -1)

	# HP 讀出對比度修復(design/art/hp-readout-contrast-fix.md 第二節,2026-09-23
	# 管理者裁決「讀法一:整條黑底一起變深」)。提前算出這個畫格的合法目標 id
	# 集合,讓下面 pieces 迴圈能一併帶出「是否為不合法目標」旗標交給
	# board_view.gd —— 這是複用 _controller.legal_targets() 同一份答案,不是
	# 另外重新判斷合法性。下方 Story U-013 既有的 card-play 高亮區塊改為直接
	# 重用這裡算好的 card_target_legal_ids,不再自己重複呼叫 legal_targets()
	# ——兩處必須讀同一份答案,不是各自問一次。
	# 2026-09-23 修正:原本的三元運算式 `x if cond else []` 讓 `else` 分支的
	# 裸 `[]` 把整個運算式的推論型別退化成未型別化 Array,賦值給
	# Array[int] 在 parse 期不會報錯、只在執行期炸(協調者實測 451 次
	# SCRIPT ERROR、35 支測試連帶變紅)。改成先宣告型別化空陣列、
	# 再用 if 覆寫,語意不變(_card_selecting_target 為真才取
	# legal_targets(),否則維持空陣列)。
	var card_target_legal_ids: Array[int] = []
	if _card_selecting_target:
		card_target_legal_ids = _controller.legal_targets()
	var card_target_legal_set: Dictionary = {}
	for legal_id: int in card_target_legal_ids:
		card_target_legal_set[legal_id] = true

	var pieces: Array[Dictionary] = []
	for unit: Unit in _state.units_of(Unit.Faction.PLAYER):
		pieces.append({
			"cell": _state.position_of(unit.id),
			"faction": "PLAYER",
			# Roster ids 1-5 are exactly the five player units in order, so
			# id-1 lines up with ALLY_SPRITE_PATHS' 0-4 index. Clamped
			# defensively in case the roster data ever changes shape.
			"sprite_index": clampi(unit.id - 1, 0, 4),
			"label": piece_label_text(Unit.Faction.PLAYER, unit.id, unit.code_name),
			"hp": unit.hp,
			"hp_max": unit.hp_max,
			"hp_preview": -1,
			"show_hp_text": unit.id == selected or _state.position_of(unit.id) == focus_cell,
			"card_target_illegal": (
				_card_selecting_target and not card_target_legal_set.has(unit.id)
			),
			# Story 015 — 持久角標,不受選取/游標門控,每個存活單位都查一次
			# (GDD:「常駐於棋盤上，不需要選取或開啟面板才看得到」)。
			"action_flag": _action_flag_for_state(_controller.unit_action_state(unit.id)),
			# Story 054 — 變暗/鞋劍圖示:被結束與兩旗標都用在 action_flag 上同為 DONE,
			# 故另傳三個唯讀事實。
			"done": _controller.unit_is_done(unit.id),
			"move_used": _controller.unit_move_used(unit.id),
			"attack_used": _controller.unit_attack_used(unit.id),
		})
	for unit: Unit in _state.units_of(Unit.Faction.ENEMY):
		pieces.append({
			"cell": _display_cell_override.get(unit.id, _state.position_of(unit.id)),
			"faction": "ENEMY",
			"sprite_index": 0,
			"label": piece_label_text(Unit.Faction.ENEMY, unit.id, unit.code_name, unit.enemy_kind, unit.kind_ordinal),
			"hp": unit.hp,
			"hp_max": unit.hp_max,
			"hp_preview": preview_target_hp if unit.id == preview_target_id else -1,
			"show_hp_text": _state.position_of(unit.id) == focus_cell,
			"card_target_illegal": (
				_card_selecting_target and not card_target_legal_set.has(unit.id)
			),
			"action_flag": _action_flag_for_state(_controller.unit_action_state(unit.id)),
		})
	_board_view.render_pieces(pieces)

	if selected != -1:
		var move_result: MoveTargetsResult = _controller.move_targets()
		var attack_result: AttackTargetsResult = _controller.attack_targets()
		var threat_result: ThreatTargetsResult = _controller.threat_targets()
		# Story 014 — move-range four-state breakdown (ADR-0001 QueryResult
		# contract, same merged-display version check as the three queries
		# above — all four execute inside this same synchronous
		# _refresh_view() call, so they must report the same
		# combat_state_version if the board truly held still).
		var move_breakdown_result: MoveTargetsBreakdownResult = (
			_controller.move_targets_breakdown()
		)

		# ADR-0001 merged-display 版本核對
		# (docs/architecture/query-result-scope-boundary-2026-10-12.md):下面幾層
		# 高亮是這些查詢結果的合併顯示,ADR-0001 要求合併顯示前核對版本號一致。
		# _refresh_view() 單次執行內沒有 await、沒有權威寫入、也沒有
		# call_deferred(本檔案體內可 grep 驗證),所以四者「同版本」今天是結構
		# 保證,下面這個檢查理論上恆為 true —— 它守的是日後有人往這個函式裡加
		# await 或提交呼叫,而那件事今天沒有任何東西擋著。
		# 🔴 故意不用 assert() 守衛這個分支 —— coding-standards.md 已記載
		# assert() 失敗會中止呼叫端;_refresh_view() 雖然不回傳 enum,但中止會
		# 連帶跳過下面與這些查詢無關的手牌列/狀態列重繪,所以改用
		# push_error() + 顯式 if/else,絕不中止函式。
		var versions_consistent: bool = QueryResult.assert_same_version(
			[move_result, attack_result, threat_result, move_breakdown_result]
		)
		var any_stale: bool = (
			move_result.is_stale() or attack_result.is_stale() or threat_result.is_stale()
			or move_breakdown_result.is_stale()
		)
		if not versions_consistent or any_stale:
			push_error(
				"merged-display 查詢結果版本不一致或已過期於 _refresh_view() 執行期間"
				+ " —— 本格跳過 move/attack/threat 高亮疊圖"
			)
			_board_view.set_move_highlights([])
			_board_view.set_threat_highlights([])
			_board_view.set_attack_highlights([])
			_board_view.set_move_unreachable_highlights([], [], [])
			_board_view.set_attack_los_blocked_highlights([])
		else:
			var move_cells: Array[Vector2i] = move_result.cells
			var attack_cells: Array[Vector2i] = attack_result.cells

			# Story 014 — attack-range third layer: "範圍內但視線被擋"。
			# 🔴 attack_targets_blocked_by_los() 未遷移為 QueryResult(其簽章
			# 仍回傳裸 Array[Vector2i],無 .version 可查)。它在這個分支內、
			# 緊接在上面的版本核對之後呼叫 —— 本函式全程無 await/call_deferred/
			# 權威寫入(同上段已引用的既有事實),故這第五支查詢結構上與上面四支
			# 共用同一份快照,即使它沒有自己的版本欄位可比對。
			var attack_los_blocked_cells: Array[Vector2i] = (
				_controller.attack_targets_blocked_by_los()
			)

			# 三層高亮刻意互斥,每一格最多只帶一種標記。這是純粹的呈現取捨
			# (哪一層畫哪些格),不是規則判斷 —— 查詢的答案都由
			# BattleController 決定,這裡只決定畫面怎麼排。
			#
			# 威脅範圍要扣掉四種格:
			#   1. move_cells —— 已經有藍色外框了,再疊黃斜線只會讓兩者都難認。
			#   2. attack_cells —— 已經有紅色角標了,那是更強的資訊(現在就打得到)。
			#   3. 我方單位所在格 —— threat_targets() 依設計回傳的是「射程涵蓋範圍」,
			#      包含友軍站的格;但畫面上在自己人身上標「打得到這裡」會被讀成
			#      「可以攻擊隊友」。這一格的排除只在呈現層做,查詢本身維持純幾何。
			#   4. Story 014 新增:attack_los_blocked_cells —— threat_targets()
			#      不知道 LOS 阻擋這件事,同一格可能同時落在兩者;兩者的畫面
			#      都是「中空外框」,疊在一起會讓玩家分不出是哪一種,故在此排除,
			#      讓視線阻擋的標記(現在、從目前位置就能判定的事實)優先顯示。
			var ally_cells: Array[Vector2i] = []
			for ally: Unit in _state.units_of(Unit.Faction.PLAYER):
				ally_cells.append(_state.position_of(ally.id))
			var threat_excluded: Array[Vector2i] = []
			threat_excluded.append_array(move_cells)
			threat_excluded.append_array(attack_cells)
			threat_excluded.append_array(ally_cells)
			# story-052(管理者 2026-11-13 裁決「空格完全不畫,只畫在敵兵格」):被擋章只畫在
			# 「被擋集合 ∩ 存活敵兵所在格」;威脅排除只套用在「真的畫了章的格」,被擋空格
			# 若屬威脅集合照常畫威脅,不留洞。篩選只在顯示層做,控制器查詢不變。
			var blocked_stamp_cells: Array[Vector2i] = _filter_blocked_to_enemy_cells(
				attack_los_blocked_cells
			)
			threat_excluded.append_array(blocked_stamp_cells)

			var threat_cells_final: Array[Vector2i] = cells_excluding(
				threat_result.cells, threat_excluded
			)

			# story-044(管理者 2026-11-12 裁決「選牌時隱藏攻擊標記」):選牌目標選取中,
			# 攻擊族三種標記(可攻擊環/被擋角標/威脅)一律不畫,讓琥珀括弧獨佔「可選為目標」語意。
			# 移動範圍與不可達標記不受影響;退出選牌後下一次 _refresh_view() 即恢復。
			var attack_family_visible: bool = not _card_selecting_target
			var threat_to_draw: Array[Vector2i] = []
			var attack_to_draw: Array[Vector2i] = []
			var blocked_to_draw: Array[Vector2i] = []
			if attack_family_visible:
				threat_to_draw = threat_cells_final
				attack_to_draw = attack_cells
				blocked_to_draw = blocked_stamp_cells
			# story-020c(UX 2.2 第 2 點 / AC-5):直傷/合擊選敵期間,移動範圍也一併隱藏。
			var hide_move_layer: bool = _is_selecting_enemy_for_damage_card()
			if hide_move_layer:
				move_cells = []
			_board_view.set_move_highlights(move_cells)
			_board_view.set_threat_highlights(threat_to_draw)
			_board_view.set_attack_highlights(attack_to_draw)
			_board_view.set_attack_los_blocked_highlights(blocked_to_draw)

			# Story 014 — 移動範圍不可達三態(B\A / C\B / Grid\C)。排除
			# attack_cells 與 threat_cells_final:已經帶攻擊/威脅標記的格改用
			# 那個標記,不疊加移動不可達的外框/點(同一個「一格一種標記」優先序,
			# 上面 threat 的排除邏輯已先用過一次)。blocked_by_occupancy 裡
			# 「我方單位擋路」的格刻意不在排除之列 —— 那正是 GDD Visual/Audio
			# §1.1 要凸顯的主要情境(「先移動擋路的隊友」),而我方單位從不會是
			# attack_cells 或 threat_cells_final 的成員,這條排除規則永遠不會
			# 誤傷到它。
			# story-044:排除集合必須用「閘門後」實際畫出的攻擊/威脅格;選牌時它們為空,
			# 原本屬於這些格的不可達標記才會補畫,不留空白洞(art-director 2026-11-13 判定 (a))。
			var move_breakdown_excluded: Array[Vector2i] = []
			move_breakdown_excluded.append_array(attack_to_draw)
			move_breakdown_excluded.append_array(threat_to_draw)

			var breakdown: Dictionary = move_breakdown_result.breakdown
			var blocked_occupancy_raw: Array[Vector2i] = breakdown["blocked_by_occupancy"]
			var blocked_terrain_raw: Array[Vector2i] = breakdown["blocked_by_terrain"]
			var out_of_range_raw: Array[Vector2i] = breakdown["out_of_range"]
			if hide_move_layer:
				_board_view.set_move_unreachable_highlights([], [], [])
			else:
				_board_view.set_move_unreachable_highlights(
					cells_excluding(blocked_occupancy_raw, move_breakdown_excluded),
					cells_excluding(blocked_terrain_raw, move_breakdown_excluded),
					cells_excluding(out_of_range_raw, move_breakdown_excluded)
				)
	else:
		_board_view.set_move_highlights([])
		_board_view.set_threat_highlights([])
		_board_view.set_attack_highlights([])
		_board_view.set_move_unreachable_highlights([], [], [])
		_board_view.set_attack_los_blocked_highlights([])

	# Story U-013 (下半) — card-play target-selection 3-state highlight
	# overlay (board_view.gd's set_card_target_highlights(), already built by
	# the first half of this story; this is that method's first production
	# call site). Legal = every unit in _controller.legal_targets(); illegal =
	# every OTHER unit on the board (either faction); an empty tile is the
	# third, undrawn state — see that method's own doc comment.
	# 🔴 HP 對比度修復批次(2026-09-23)起,合法目標 id 陣列已在上面 pieces
	# 迴圈前算好(card_target_legal_ids),這裡直接重用,不再另外呼叫一次
	# _controller.legal_targets() —— 兩處是同一份答案。
	if _card_selecting_target:
		var unit_positions: Dictionary[int, Vector2i] = {}
		for player_unit: Unit in _state.units_of(Unit.Faction.PLAYER):
			unit_positions[player_unit.id] = _state.position_of(player_unit.id)
		for enemy_unit: Unit in _state.units_of(Unit.Faction.ENEMY):
			unit_positions[enemy_unit.id] = _state.position_of(enemy_unit.id)
		var target_partition: Dictionary = card_target_highlight_cells(
			card_target_legal_ids, unit_positions
		)
		_board_view.set_card_target_highlights(target_partition["legal"], target_partition["illegal"])
	else:
		_board_view.set_card_target_highlights([], [])

	# Story U-011 — Z1 手牌縮圖帶。_state.card_deck() is never null in this
	# slice (_ready() always builds one via _build_card_deck(), even for a
	# cleanly-empty card table — see that method's doc comment), but the null
	# check mirrors every other card_deck-optional call site in this project
	# ([method BattleState.has_pending_discard] etc.) rather than assuming it.
	var hand: Array[Card] = _state.card_deck().hand() if _state.card_deck() != null else []
	# Story U-013 — `expanded` now reflects S1 (_card_selecting_from_hand, see
	# that field's own doc comment) OR'd with S4 (Story U-015 — see below).
	# `card_faces` is left at its [] default: Z2/Z3's flavor-text/effect-summary
	# content needs the parsed CardText table — U-014 now stores this in
	# _card_flavor_texts, but wiring it into HandBar's own card_faces shape is
	# still out of scope for whichever story picks it up next: Z2 will render
	# correctly-shaped, correctly-selectable slots with blank Z3 text until
	# that happens.
	#
	# Story U-015 — `forced_discard` (the new last param) polls
	# BattleController.has_pending_discard() directly, the same query
	# _input()'s top-priority S4 branch and _handle_mouse_button()'s guard
	# both use — one source of truth, not a fourth screen-local mirror of it.
	# OR'd into `expanded` too: HandBar.render() would already enforce this
	# internally (see that method's own "forced_discard structurally implies
	# expanded" comment), but passing it explicitly here keeps this call site
	# honest about what state it is actually asking for, rather than relying
	# on a callee-side correction the reader would have to go find.
	# 2026-10-28 管理者試玩回饋:「滑鼠移到卡片上時,說明框要顯示卡片效果」——
	# 補上一直留空的 card_faces(上方 U-013 註解寫的「out of scope for whichever story
	# picks it up next」就是這裡),Z3 說明框因此有卡面文字與效果摘要可顯示。
	var card_faces: Array[Dictionary] = []
	for card: Card in hand:
		card_faces.append({
			"card_name": _card_face_name(card),
			"flavor_text": _card_face_text(card),
			"delta_atk": card.delta_atk,
			"delta_def": card.delta_def,
			"duration_rounds": card.duration_rounds,
			"unplayable_reason": card_unplayable_reason_text(card),
			# story-032: 逐張暗化旗標。必須取自 is_card_playable,不得由
			# unplayable_reason 是否為空推斷(原因文案可能為空,例如某原因尚無 UX 文案)。
			"playable": card_face_playable(card),
			"relation_state": card_relation_state(card),
			"pair_names": card_pair_names_text(card),
		})
	_hand_bar.render(
		hand_bar_slot_kinds(hand),
		_deck_tuning.hand_size_limit(),
		availability_for(_controller.phase()),
		_card_selecting_from_hand or _controller.has_pending_discard(),
		card_faces,
		_controller.has_pending_discard()
	)
	# 2026-10-28 管理者試玩回饋第 5 點「手牌擋到地圖了」:張數同時顯示在底部「手牌」按鈕上。
	# (第一版曾把收合態整個隱藏;管理者第二輪回饋「縮小就好,不是要你隱藏」,
	# 改為 HandBar 收合時等比縮小,見 HandBar.COLLAPSED_SCALE。)
	if _hand_button != null:
		_hand_button.text = Loc.localize(TEXT_HAND_BUTTON) % [hand.size(), _deck_tuning.hand_size_limit()]

	_update_status_label()
	_update_tile_info_panel()

	# 記錄這次畫的是哪一格 —— _update_cursor_visual() 的閘門靠這一對值判斷
	# 「游標真的變了嗎」,少了這兩行就會變成每畫格重建一次整個棋盤。
	_rendered_cursor_cell = _cursor_cell
	_rendered_cursor_active = _cursor_active


# True when the cursor is resting on a tile the selected unit could legally
# move to this turn, or on its own current tile ("stay put" is a real option
# and its affinity consequence is worth previewing too). Drives Mode A of
# _refresh_view(). Not static: it asks BattleController and BattleState what
# is legal rather than deciding anything itself.
func _is_move_preview_cell(selected: int) -> bool:
	if _cursor_cell == _state.position_of(selected):
		return true
	return _controller.move_targets().cells.has(_cursor_cell)


# Id of the enemy under the cursor that the selected unit can attack right
# now, or -1. Drives Mode C of _refresh_view(). The faction re-check is
# defence in depth: attack_targets() already only returns enemies, but a
# damage projection painted onto an ally would be a serious misread and this
# costs one comparison.
func _cursor_attack_target_id() -> int:
	if not _controller.attack_targets().cells.has(_cursor_cell):
		return -1
	var target: Unit = _state.unit_at(_cursor_cell)
	if target == null or target.faction != Unit.Faction.ENEMY:
		return -1
	return target.id


# True when unit_id appears on at least one link in the pairing table. Used
# by Mode B to stay quiet about units that have no relationships at all —
# unit 5 (戊) is deliberately unpaired, so reporting "好感度 +0" on him would
# imply a line exists that never will.
static func _unit_has_link(unit_id: int, links: Array[AffinityLink]) -> bool:
	for link: AffinityLink in links:
		if link.involves(unit_id):
			return true
	return false


func _update_status_label() -> void:
	var faction_text: String = Loc.localize(TEXT_FACTION_PLAYER) if _order.current_faction() == TurnOrder.Side.PLAYER else Loc.localize(TEXT_FACTION_ENEMY)
	_status_label.text = Loc.localize(TEXT_STATUS_FORMAT) % [_order.round_number(), faction_text]
	# story-049:標題色隨階段(敵方回合紅、其餘還原為具名常數白)+ 深色描邊保證在地形上可讀。
	_status_label.add_theme_color_override(&"font_color", _title_color_for_phase(_controller.phase()))
	_status_label.add_theme_color_override(&"font_outline_color", TITLE_OUTLINE_COLOR)
	_status_label.add_theme_constant_override(
		&"outline_size", WorldLayout.compute_scale(get_window().size))


## story-049:階段 → 標題色(AC1)。獨立成函式供敏感度證明的 mutant 覆寫。
func _title_color_for_phase(phase: BattleController.Phase) -> Color:
	return TITLE_COLOR_ENEMY if phase == BattleController.Phase.ENEMY_ACTING else TITLE_COLOR_PLAYER


## Story 024 — 資訊框顯示與否的唯一判斷(純函式,可直接單測)。
## [param cursor_resolved] 游標在棋盤上且目標有效;[param has_occupant] 游標格有單位;
## [param enemy_acting] 敵方回合播放中。
static func tile_info_panel_should_show(
	cursor_resolved: bool, has_occupant: bool, enemy_acting: bool
) -> bool:
	return cursor_resolved and has_occupant and not enemy_acting


## Story 012 (格位資訊面板) — writes [member _tile_info_panel_label] every
## [method _refresh_view] call. Gates on BOTH [member _cursor_active] AND
## [member _tile_info_cursor_valid] before showing anything resolved:
## [member _tile_info_cursor_valid] alone is not enough, because [method
## _apply_mouse_target_if_authoritative] simply returns (leaving
## [CursorStateHost]'s target at its last on-board value) the instant the
## mouse goes out of bounds — so the host's target can stay "valid" while the
## cursor is genuinely nowhere. [member _cursor_active] is this screen's own
## existing flag for exactly that "cursor is nowhere right now" case (see its
## own doc comment). Either being false means an explicit, distinct
## unresolved state — never the previous tile's leftover content (Player
## Fantasy's named failure mode "狀態轉換造成的資訊斷裂").
##
## Story 024(2026-10-29 管理者裁決):框只在游標指到【單位】時顯示;空地、游標不在棋盤上、
## 敵方回合播放中一律隱藏(避免蓋住棋盤右上角,也避免殘留上一個單位的內容)。
## 手牌懸停的卡面說明是 [HandBar] 自己的 Z3 面板,不經過本框,不受此函式影響。
func _update_tile_info_panel() -> void:
	var resolved: bool = _cursor_active and _tile_info_cursor_valid
	var occupant: Unit = null
	if resolved:
		occupant = _state.unit_at(_cursor_cell)
	_tile_info_panel_bg.visible = tile_info_panel_should_show(
		resolved, occupant != null, _controller.phase() == BattleController.Phase.ENEMY_ACTING
	)

	if not resolved:
		_set_tile_info_relation_rows([])
		_set_tile_info_preview_mode(false)
		_tile_info_panel_label.text = Loc.localize(TEXT_TILE_INFO_UNRESOLVED)
		return

	var terrain_char: String = _state.board.get_terrain(_cursor_cell)
	var cost: int = _state.board.get_move_cost(_cursor_cell)
	var blocks_sight: bool = _state.board.blocks_sight(_cursor_cell)

	# Story 026(2026-10-29 管理者裁決):已選定單位、游標停在其攻擊範圍內的敵人上 →
	# 顯示傷害拆解(取代已刪除的攻擊確認框)。判定沿用 _cursor_attack_target_id()
	# (即 BattleController.attack_targets()),不自己重寫射程;非目標一律落回下面 story-024 的行為。
	var preview_target_id: int = -1
	var preview_attacker_id: int = _controller.selected_unit()
	if occupant != null and preview_attacker_id != -1:
		preview_target_id = _cursor_attack_target_id()
	_set_tile_info_preview_mode(preview_target_id != -1)
	if preview_target_id != -1:
		var preview_text: String = _build_attack_preview_text(preview_attacker_id, preview_target_id)
		if preview_text != "":
			_set_tile_info_relation_rows([])
			_tile_info_panel_label.text = preview_text
			return

	if occupant != null:
		var unit_text: String = build_tile_info_text(
			terrain_char, cost, blocks_sight,
			true, occupant.faction, occupant.hp, occupant.hp_max,
			_controller.unit_action_state(occupant.id),
			occupant.min_range, occupant.max_range, occupant.mp,
			occupant.id, occupant.code_name, occupant.enemy_kind, occupant.kind_ordinal
		)
		# story-032 AC1/AC3:指到我方單位 → 加一列「目前所在格」的減傷(0 不顯示)。
		var guard_text: String = ""
		if occupant.faction == Unit.Faction.PLAYER:
			var here: Vector2i = _state.position_of(occupant.id)
			guard_text = format_guard_value(_displayed_guard_at(
				occupant.id, here, _phi.positions()
			))
		# story-040:敵方單位 → 附「攻擊：原因」(查詢結果為唯一判斷來源);
		# 與我方減傷列互斥,共用同一個「多一行」旗標。
		var attack_line: String = ""
		if occupant.faction == Unit.Faction.ENEMY:
			attack_line = format_attack_reason_line(_controller.attack_block_reason_for(occupant.id))
		var extra_text: String = guard_text if guard_text != "" else attack_line
		_set_tile_info_extra_line(extra_text != "")
		if extra_text != "":
			unit_text += "\n" + extra_text
		_tile_info_panel_label.text = unit_text
		_set_tile_info_relation_rows(_tile_info_relation_rows_for(occupant))
	else:
		_set_tile_info_relation_rows([])
		_set_tile_info_extra_line(false)
		_tile_info_panel_label.text = build_tile_info_text(
			terrain_char, cost, blocks_sight,
			false, Unit.Faction.PLAYER, 0, 0, TurnOrder.ActionState.NOT_FOUND, 0, 0, 0
		)


## story-021 —— [param a_id]、[param b_id] 兩名我方角色當下的關係三態(RelationState 的 int 值);
## 無法對映(非法 id、同一人、池不存在)回 -1。三態【只】來自 [method AffinityRelation.state_of],
## 門檻 k 取 [member BattleState.affinity_tuning],本函式不判斷、不快取。
func relation_state_between(a_id: int, b_id: int) -> int:
	if _affinity_pool == null or _state == null:
		return -1
	var pair: Variant = CardCostPlan.pair_of_units(a_id, b_id)
	if pair == null:
		return -1
	return int(AffinityRelation.state_of(
		_affinity_pool, int(pair) as AffinityTypes.Pair, _state.affinity_tuning.neutral_band()
	))


## story-021 —— 雙人卡(cost_type 為 PAIR/AFFINITY 且付款人、夥伴皆已指定)的兩人關係三態;其他牌 -1。
func card_relation_state(card: Card) -> int:
	if not _is_two_person_card(card):
		return -1
	return relation_state_between(card.named_unit_id, card.partner_unit_id)


## story-021 Z3 —— 雙人卡的兩人姓名行(「A×B」,鍵 battle.card_hand.pair_names_format);其他牌 ""。
func card_pair_names_text(card: Card) -> String:
	if not _is_two_person_card(card):
		return ""
	return Loc.localize(&"battle.card_hand.pair_names_format") % [
		player_display_name(card.named_unit_id), player_display_name(card.partner_unit_id)
	]


func _is_two_person_card(card: Card) -> bool:
	return (
		(card.cost_type == Card.CostType.PAIR or card.cost_type == Card.CostType.AFFINITY)
		and card.named_unit_id >= 1 and card.partner_unit_id >= 1
	)


## story-021 —— 資訊卡底部的關係列內容。游標在我方單位:另有選取的我方單位 → 「與X：三態」;
## 該單位是騎牆者(lone_guard 旗標)→ 「騎牆：有效/失效」(有效與否讀 [method BattleState.straddle_is_valid],
## 不自算)。隱藏好感度的戰鬥一律無列。回傳每列 {kind: RelationBadge.Kind, text: String}。
func _tile_info_relation_rows_for(occupant: Unit) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if _hide_affinity_display_for_this_battle or occupant == null or occupant.faction != Unit.Faction.PLAYER:
		return rows
	var selected_id: int = _controller.selected_unit()
	if selected_id != -1 and selected_id != occupant.id:
		var selected: Unit = _state.unit_by_id(selected_id)
		if selected != null and selected.faction == Unit.Faction.PLAYER:
			var state: int = relation_state_between(selected_id, occupant.id)
			var word_key: StringName = RelationBadge.text_key_for_state(state)
			if word_key != &"":
				rows.append({
					"kind": RelationBadge.kind_for_state(state),
					"text": Loc.localize(&"battle.tile_info.relation_line_format") % [
						unit_display_name(selected), Loc.localize(word_key)
					],
				})
	if occupant.lone_guard:
		var valid: bool = _state.straddle_is_valid(occupant)
		rows.append({
			"kind": RelationBadge.Kind.STRADDLE_ON if valid else RelationBadge.Kind.STRADDLE_OFF,
			"text": Loc.localize(&"battle.relation.straddle.line_format") % Loc.localize(
				&"battle.relation.straddle.on" if valid else &"battle.relation.straddle.off"
			),
		})
	return rows


## story-021 —— 資訊卡底部關係列(徽記 + 文字),列數變動才重排版面,內容每次更新(不快取)。
var _tile_info_relation_row_nodes: Array[Control] = []
var _tile_info_relation_row_count: int = 0


func _set_tile_info_relation_rows(rows: Array[Dictionary]) -> void:
	while _tile_info_relation_row_nodes.size() < rows.size():
		var row: Control = Control.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.name = "RelationRow%d" % _tile_info_relation_row_nodes.size()
		var badge: RelationBadge = RelationBadge.new()
		badge.name = &"RelationBadge"
		row.add_child(badge)
		var label: Label = Label.new()
		label.name = &"RelationText"
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override(&"font", HudLayoutScaler.HUD_FONT)
		row.add_child(label)
		_tile_info_panel_bg.add_child(row)
		_tile_info_relation_row_nodes.append(row)
	for i: int in range(_tile_info_relation_row_nodes.size()):
		var node: Control = _tile_info_relation_row_nodes[i]
		node.visible = i < rows.size()
		if i < rows.size():
			(node.get_node("RelationBadge") as RelationBadge).kind = int(rows[i]["kind"]) as RelationBadge.Kind
			(node.get_node("RelationText") as Label).text = String(rows[i]["text"])
	if rows.size() != _tile_info_relation_row_count:
		_tile_info_relation_row_count = rows.size()
		_apply_tile_info_panel_layout()


## story-021 —— 關係列貼資訊框底部,徽記在左(整數倍放大)、文字在右。
func _layout_tile_info_relation_rows(
	height: float, fpx: float, u: int, pad_h: float, pad_v: float
) -> void:
	var line_h: float = _tile_info_line_height(fpx)
	var badge_unit: int = maxi(1, int(fpx) / HudLayout.GLYPH_PX)
	for i: int in range(_tile_info_relation_row_nodes.size()):
		var row: Control = _tile_info_relation_row_nodes[i]
		var badge: RelationBadge = row.get_node("RelationBadge") as RelationBadge
		var label: Label = row.get_node("RelationText") as Label
		badge.unit_px = badge_unit
		label.add_theme_font_size_override(&"font_size", int(fpx))
		var top: float = height - (float(u) + pad_v) - float(_tile_info_relation_row_count - i) * line_h
		row.position = Vector2(float(u) + pad_h, top)
		row.size = Vector2(0.0, line_h)
		badge.position = Vector2(0.0, maxf(0.0, (line_h - badge.size.y) / 2.0))
		label.position = Vector2(badge.size.x + float(badge_unit), 0.0)
		label.size = Vector2(maxf(0.0, _tile_info_panel_bg.offset_right - _tile_info_panel_bg.offset_left - badge.size.x - 2.0 * (float(u) + pad_h)), line_h)


## story-021 —— 測試用:目前顯示的關係列(僅可見者)。
func diagnostic_tile_info_relation_rows() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i: int in range(_tile_info_relation_row_count):
		var node: Control = _tile_info_relation_row_nodes[i]
		result.append({
			"kind": (node.get_node("RelationBadge") as RelationBadge).kind,
			"text": (node.get_node("RelationText") as Label).text,
		})
	return result


## 資訊卡每列高度 = max(規格倍率 x 字級, 字型實際行高 + Label 行距)。
## 2026-11-23 午休截圖缺陷:實際行高比 1.2x 大,9 行文字溢出,壓到底部關係列。
func _tile_info_line_height(fpx: float) -> float:
	var nominal: float = fpx * _TILE_INFO_PANEL_LINE_HEIGHT_MULTIPLIER
	if _tile_info_panel_label == null:
		return nominal
	var actual: float = HudLayoutScaler.HUD_FONT.get_height(int(fpx)) + float(_tile_info_panel_label.get_theme_constant(&"line_spacing"))
	return maxf(nominal, actual)


## story-032 —— 單位資訊多一列減傷時,資訊框高度多算一列(8 → 9)。
var _tile_info_extra_line: bool = false


func _set_tile_info_extra_line(active: bool) -> void:
	if _tile_info_extra_line == active:
		return
	_tile_info_extra_line = active
	_apply_tile_info_panel_layout()


## Story 026 — 資訊框目前是否為傷害預覽版面(比單位資訊寬,容納「目標血量：10 → 10」)。
var _tile_info_preview_mode: bool = false

## Story 026 — 預覽版面寬度(HUD 小字級的倍數);單位資訊版面仍用 [constant _TILE_INFO_PANEL_WIDTH_FPX_MULTIPLIER]。
const _TILE_INFO_PREVIEW_WIDTH_FPX_MULTIPLIER: float = 12.0


func _set_tile_info_preview_mode(active: bool) -> void:
	if _tile_info_preview_mode == active:
		return
	_tile_info_preview_mode = active
	if active:
		_tile_info_extra_line = false
	_apply_tile_info_panel_layout()


## Story 026 — 組傷害預覽文字。數字一律取自 [method BattleState.preview_damage_breakdown]
## (與實際結算同一批函式),Φ 取自 [member _phi](與 BattleController 結算用的是同一個提供者)。
## 欄位:標題、ATK、DEF、Φ(帶號,0 也顯示)、結果傷害、目標血量預估。
## 回傳空字串代表拆解無法取得(單位 id 無法解析),呼叫端落回單位資訊,不顯示假資料。
## 每次 [method _update_tile_info_panel] 都重新呼叫,不快取(AC5)。
## 🔴 揭露:Φ 欄顯示的是夾限後實際進入公式的值(breakdown["phi"]);原始值與夾限值不同時,
## 本版面【不】另列夾限說明列(舊確認框有),因為該列文字約 17 字,放不進這個框的寬度。
func _build_attack_preview_text(attacker_id: int, target_id: int) -> String:
	var attacker: Unit = _state.unit_by_id(attacker_id)
	var target: Unit = _state.unit_by_id(target_id)
	if attacker == null or target == null:
		return ""
	var phi: int = _phi.phi(attacker_id, target_id)
	var result: DamageBreakdownResult = _state.preview_damage_breakdown(attacker_id, target_id, phi)
	if result == null:
		return ""
	var bd: Dictionary = result.breakdown
	var lines: PackedStringArray = PackedStringArray([
		Loc.localize(&"battle.attack_confirm.header_format") % [unit_display_name(attacker), unit_display_name(target)],
		Loc.localize(&"battle.attack_confirm.atk_format") % int(bd["atk"]),
		Loc.localize(&"battle.attack_confirm.def_format") % int(bd["def"]),
		Loc.localize(&"battle.attack_confirm.damage_format") % int(bd["damage"]),
		Loc.localize(&"battle.attack_confirm.target_hp_format") % [target.hp, int(bd["target_hp_after"])],
	])
	# story-009:Φ 列只在未隱藏好感度時插入(第 4 列,ATK/DEF 之後);傷害數字照常。
	if not _hide_affinity_display_for_this_battle:
		lines.insert(3, Loc.localize(&"battle.attack_confirm.phi_format") % ("%+d" % int(bd["phi"])))
	# story-031 AC6: guard line, inserted before the target-HP and damage rows.
	var guard_line: String = _guard_line_text(bd, _hide_affinity_display_for_this_battle)
	if guard_line != "":
		lines.insert(lines.size() - 2, guard_line)
	# story-034 AC4 (amend2 §3): 留一手 row, only when the breakdown says hold_back != 0.
	var hold_back: int = int(bd.get("hold_back", 0))
	if hold_back != 0:
		lines.insert(lines.size() - 2, Loc.localize(&"battle.attack_confirm.hold_back_format") % hold_back)
	# 2026-10-29 試玩:這裡原本在字串裡直接寫換行字元,CRLF 取出的檔案會變成 CR+LF,
	# 標籤把兩個都當換行,行距變兩倍、文字跑出框外。一律用跳脫寫法。
	return "\n".join(lines)


## story-031 AC6 — 傷害拆解的「減傷」列文字;無需顯示時回傳空字串。
## 顯示的值 = 實際進入傷害公式的 guard(bd["guard"],已夾限);> 0 顯示「減傷：N」,
## < 0 顯示「額外受傷：N」(N 取絕對值,與實際多扣的血一致);== 0 不顯示。
## 隱藏好感度顯示時:好感度造成的部分(bd["guard_phi"])不顯示,只顯示戊獨行部分
## (bd["lone_guard"],單獨判斷正負/零;未經裁決的暫定,見 story-031 回報)。
## 兩者並存且未隱藏時合併為單一列(總 guard),不拆成兩列(框的行數上限 8)。
static func _guard_line_text(bd: Dictionary, hide_affinity: bool) -> String:
	var shown: int = int(bd.get("guard", 0))
	if hide_affinity:
		shown = int(bd.get("lone_guard", 0))
	if shown > 0:
		return Loc.localize(&"battle.attack_confirm.guard_format") % shown
	if shown < 0:
		return Loc.localize(&"battle.attack_confirm.guard_penalty_format") % absi(shown)
	return ""


## Story 012 — positions/sizes [member _tile_info_panel_bg] (and, via its
## [code]anchors_preset = 15[/code] fill in [code]BattleScreen.tscn[/code],
## [member _tile_info_panel_label] along with it) every time the window size
## changes. Calls the SAME [HudLayout] static functions
## [code]hud_layout_scaler.gd[/code] uses for the rest of [code]UILayer[/code]
## ([method HudLayout.safe_rect] / [method HudLayout.font_size] /
## [method HudLayout.status_label_rect]) rather than re-deriving any of that
## math — this project's registered "same formula, two implementations"
## failure mode — but is NOT added to [code]hud_layout_scaler.gd[/code]
## itself: this story's file lock (coordinator dispatch, 2026-10-15) is
## [code]battle_screen.gd[/code] + its own [code].tscn[/code] only. Flagged in
## the task report as a seam a follow-up pass may want to fold into that file.
##
## [b]The width fraction / line count constants below are this implementer's
## own placeholder judgment call, not a pixel-measured spike result[/b] like
## [constant HudLayout.STATUS_LABEL_WIDTH_FRACTION]'s own spike-backed
## constant — disclosed rather than presented as measured.
## 最長一列約 7 個全形字(如「武器射程:1–1」)加左右留白。
const _TILE_INFO_PANEL_WIDTH_FPX_MULTIPLIER: float = 8.0
const _TILE_INFO_PANEL_LINE_COUNT: int = 8
const _TILE_INFO_PANEL_LINE_HEIGHT_MULTIPLIER: float = 1.2
const _TILE_INFO_PANEL_PADDING_MULTIPLIER: float = 0.8

## story-048 AC1 -- 資訊卡不透明底與框。色值全取自色盤既有列(design/art/color-palette.csv):
## 底 ui_panel_bg_01、內框 cloth_neutral_highlight_01、外側隔線 nature_void_shadow_01。
## 規格:docs/reviews/highlight-and-info-panel-art-spec-2026-11-12.md 第三節 3.1。
const TILE_INFO_PANEL_BG_COLOR: Color = Color("1A1A1F")
const TILE_INFO_PANEL_FRAME_COLOR: Color = Color("B0A897")
const TILE_INFO_PANEL_OUTER_LINE_COLOR: Color = Color("0E0F14", 0.8)
## 內距(文字到內框):水平 0.5 x 字級 px、垂直 0.4 x 字級 px。
const _TILE_INFO_PANEL_PAD_H_MULTIPLIER: float = 0.5
const _TILE_INFO_PANEL_PAD_V_MULTIPLIER: float = 0.4

## 內框(1u,貼面板內緣)與外側隔線(面板外緣外側再 1u)。u = small_font_size / GLYPH_PX。
var _tile_info_frame_inner: Panel = null
var _tile_info_frame_outer: Panel = null


func _make_tile_info_frame(border_color: Color) -> Panel:
	var panel: Panel = Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = border_color
	box.anti_aliasing = false
	panel.add_theme_stylebox_override(&"panel", box)
	_tile_info_panel_bg.add_child(panel)
	_tile_info_panel_bg.move_child(panel, 0)
	return panel


func _set_tile_info_frame_width(panel: Panel, u: int) -> void:
	var box: StyleBoxFlat = panel.get_theme_stylebox(&"panel") as StyleBoxFlat
	box.set_border_width_all(u)


func _apply_tile_info_panel_layout() -> void:
	var window_size: Vector2i = get_window().size
	var safe: Rect2 = HudLayout.safe_rect(window_size)
	var status: Rect2 = HudLayout.status_label_rect(window_size)
	var hud_fpx: float = float(HudLayout.font_size(window_size))
	var gap: float = hud_fpx
	# 2026-10-28 管理者試玩回饋:「右上角的說明框太大了」。字級改為比 HUD 小一級
	# (少一個像素字型基準 GLYPH_PX,仍為其整數倍,像素字不糊),寬度改跟字級走,
	# 不再佔安全區 40% 寬。
	var fpx: float = float(HudLayout.small_font_size(window_size))
	var width: float = fpx * (
		_TILE_INFO_PREVIEW_WIDTH_FPX_MULTIPLIER if _tile_info_preview_mode
		else _TILE_INFO_PANEL_WIDTH_FPX_MULTIPLIER
	)
	var u: int = maxi(1, int(fpx) / HudLayout.GLYPH_PX)
	var pad_h: float = fpx * _TILE_INFO_PANEL_PAD_H_MULTIPLIER
	var pad_v: float = fpx * _TILE_INFO_PANEL_PAD_V_MULTIPLIER
	if _tile_info_relation_row_count > 0 and not _tile_info_preview_mode:
		width += fpx * 1.5
	width += 2.0 * (pad_h + float(u))
	var line_h: float = _tile_info_line_height(fpx)
	var height: float = (
		line_h * float(_TILE_INFO_PANEL_LINE_COUNT + (1 if _tile_info_extra_line else 0))
		+ fpx * _TILE_INFO_PANEL_PADDING_MULTIPLIER
	) + 2.0 * float(u) + line_h * float(_tile_info_relation_row_count)
	var left: float = safe.position.x + safe.size.x - width
	var top: float = status.position.y + status.size.y + gap

	_tile_info_panel_bg.offset_left = left
	_tile_info_panel_bg.offset_top = top
	_tile_info_panel_bg.offset_right = left + width
	_tile_info_panel_bg.offset_bottom = top + height

	_tile_info_panel_bg.color = TILE_INFO_PANEL_BG_COLOR
	if _tile_info_frame_inner == null:
		_tile_info_frame_outer = _make_tile_info_frame(TILE_INFO_PANEL_OUTER_LINE_COLOR)
		_tile_info_frame_inner = _make_tile_info_frame(TILE_INFO_PANEL_FRAME_COLOR)
	_tile_info_frame_inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_set_tile_info_frame_width(_tile_info_frame_inner, u)
	_tile_info_frame_outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tile_info_frame_outer.offset_left = -float(u)
	_tile_info_frame_outer.offset_top = -float(u)
	_tile_info_frame_outer.offset_right = float(u)
	_tile_info_frame_outer.offset_bottom = float(u)
	_set_tile_info_frame_width(_tile_info_frame_outer, u)
	_tile_info_panel_label.offset_left = float(u) + pad_h
	_tile_info_panel_label.offset_right = -(float(u) + pad_h)
	_tile_info_panel_label.offset_top = float(u) + pad_v
	_tile_info_panel_label.offset_bottom = -(float(u) + pad_v + line_h * float(_tile_info_relation_row_count))
	_layout_tile_info_relation_rows(height, fpx, u, pad_h, pad_v)

	_tile_info_panel_label.add_theme_font_override(&"font", HudLayoutScaler.HUD_FONT)
	_tile_info_panel_label.add_theme_font_size_override(&"font_size", int(fpx))
	_apply_consistency_counter_layout(window_size)
	_apply_relation_minimap_layout(window_size)
	_apply_hud_action_buttons_layout(window_size)


## Story 015 -- tree_exited handler: cursor handoff, then unregister.
## GDD Core Rules #7 「表面卸載前的目標交接義務」/ AC-51: if the current cursor
## target belongs to BOARD_TILE (this screen), mark it pending-re-resolve
## BEFORE the surface goes away, so the target does not linger as "valid" for a
## surface that no longer exists. The guard looks at the TARGET's surface type
## only (not who registered), so it is equally correct mid-card-play.
## Return values are checked, never swallowed.
func _on_tree_exited_cursor_handoff() -> void:
	var current: CursorTarget = CursorStateHost.get_current_target()
	if current != null and current.surface == CursorTypes.SurfaceType.BOARD_TILE:
		var mark_result: CursorState.MarkResult = CursorStateHost.mark_pending_reresolve(current)
		if mark_result != CursorState.MarkResult.APPLIED and mark_result != CursorState.MarkResult.NO_CURRENT_TARGET:
			push_error(
				"BattleScreen: CursorStateHost.mark_pending_reresolve() returned %s instead of APPLIED/NO_CURRENT_TARGET while leaving the battle screen (GDD Core Rules #7 / AC-51)."
				% mark_result
			)
	CursorStateHost.unregister_surface(CursorTypes.SurfaceType.BOARD_TILE)


## story-022:戰敗文字 =「戰敗」+ 倒下的我方角色名。倒下者讀
## [BattleState] 既有的存活資料([method Unit.is_alive]),不另記一份;
## 開局我方 id 清單([member _player_roster_ids])只用來枚舉「誰曾在場」。
## 名稱走 Loc.character_name;查無倒下者時退回原本的純「戰敗」文字。
func _defeat_result_text() -> String:
	var names: Array[String] = []
	for id: int in _player_roster_ids:
		var unit: Unit = _state.unit_by_id(id)
		if unit != null and not unit.is_alive():
			names.append(Loc.character_name(id))
	if names.is_empty():
		return Loc.localize(TEXT_RESULT_DEFEAT)
	return Loc.localize(TEXT_RESULT_DEFEAT_REASON_FORMAT) % Loc.localize(TEXT_RESULT_DEFEAT_REASON_SEPARATOR).join(names)


func _on_battle_ended(outcome: BattleState.Outcome) -> void:
	# Story 025:遮罩 + 中央大字;狀態列(「第 N 回合・我方行動」)隱藏,因為戰鬥已結束。
	_result_mask.visible = true
	# story-053:結果畫面沒有任何可按的鍵,空底條隱藏(下一場是新實例,底條預設可見)。
	_controls_hint_bg.visible = false
	_refresh_end_action_button()
	_status_label.visible = false
	_result_label.visible = true
	_result_label.text = Loc.localize(TEXT_RESULT_VICTORY) if outcome == BattleState.Outcome.VICTORY else _defeat_result_text()
	hide_objective()

	# 裁決①第三輪(production/epics/support-conversation/
	# story-003-cross-mission-affinity-continuity.md「下一輪接線」)—— AC3(勝利
	# 併入)/AC4(失敗回滾)接線。
	#
	# 🔴 整段掛在既有的 [member campaign_ledger_override] != null 這個守衛之後,
	# 刻意比照該欄位自己的 opt-in 慣例:沒有被注入戰役層 ledger 的 BattleScreen
	# 實例(本專案目前絕大多數既有測試)完全不受影響,不需要因此改動既有測試去
	# 呼叫 CampaignProgress.reset_for_test()。
	#
	# production 的接線:src/ui/shell/scene_router.gd 的 enter_battle() 在新實例進樹
	# 之前注入 ledger(game-shell story-005),所以這段在真正遊玩時會執行。
	if TutorialProgress.is_active():
		# game-shell story-008 AC3/AC4/AC5:教學場的結果分流。🔴 與戰役區塊是 if/elif
		# 互斥 —— 教學場結構上不會碰 CampaignProgress / 戰役累積記錄 / 支援對話。
		_resolve_tutorial_outcome(outcome)
	elif campaign_ledger_override != null:
		if outcome == BattleState.Outcome.VICTORY:
			# game-shell story-005 AC4 —— 勝利時觸發支援對話。
			# 🔴 必須在 advance_on_victory() 之【前】:場次編號推進後,
			# current_mission() 就已是下一場,取到的 slot 會錯一格(觸發到
			# 「下一場之後」的對話)。推進前的 slot 才是「剛打完的那一場」。
			# 🔴 寫進戰役累積記錄(ledger),不寫本場的好感度池:本場池子在下一場
			# 開局之前就隨場景被丟掉了,寫進去等於沒寫;ledger 則會在下一場開局時
			# 由 _ready() 逐筆灌回新池子(見 campaign_ledger_override 迴圈)。
			# 讀檔失敗不得擋住場次推進,所以這一步自己吞下失敗(已 push_error)。
			_trigger_support_conversations_for_finished_mission()
			var total_missions: int = campaign_total_missions()
			if total_missions > 0:
				var advance_result: CampaignProgress.AdvanceResult = (
					CampaignProgress.advance_on_victory(total_missions)
				)
				# support-conversation-ui story-004(管理者 2026-10-28 裁決):
				# 勝利且非最後一場 -> 結果顯示後不回標題,改接下一步
				# (有對話 -> 對話畫面 -> 下一場;無對話 -> 直接下一場)。
				_proceed_to_next_mission = (
					advance_result != CampaignProgress.AdvanceResult.CAMPAIGN_COMPLETE
				)
				# game-shell story-006:打贏最後一場 -> 顯示「戰役完成」並歸零。
				# 順序刻意是:支援對話(上面)-> advance -> 判斷 -> 歸零。歸零會清掉
				# 剛寫入的支援對話記錄,這是對的——戰役結束了,沒有「下一場」會讀它。
				if advance_result == CampaignProgress.AdvanceResult.CAMPAIGN_COMPLETE:
					_result_label.text = Loc.localize(TEXT_RESULT_CAMPAIGN_COMPLETE)
					CampaignProgress.reset_campaign()
					_campaign_just_completed = true
			# total_missions == 0 代表讀取/解析失敗,campaign_total_missions() 自己
			# 已經 push_error() 記錄原因——這裡不前進,不得默默假設任何場次數。
		else:
			CampaignProgress.rollback_on_defeat()
			# story-056(管理者 2026-11-13 裁決「直接重打同一場,不回標題」):戰役戰敗 -> 結果顯示後
			# 重打同一場。旗標與 _proceed_to_next_mission 並列、不得併入它(語意是「勝利且非最後一場」)。
			_retry_same_mission = true

	# production/epics/game-shell/story-001 (AC5) — 接在既有勝敗文字顯示之後,
	# 不覆蓋它(story-018 的端對端測試已釘住上面兩行會執行)。真人玩家靠這個
	# 計時器在 RESULT_DISPLAY_SECONDS 秒後自動回到標題畫面;測試不需要等待
	# 真實時間流逝,直接呼叫 return_to_title_screen() 本身即可驅動同一條切換
	# 路徑(與 AC4「測試直接呼叫公開方法,不模擬 InputEvent/計時器」的既有慣例
	# 一致)。
	#
	# 🔴 2026-10-19 協調者覆核更正:原本這裡用的是
	# get_tree().create_timer(...).timeout.connect(...) —— SceneTree 層級的
	# 計時器,與這個 BattleScreen 實例的生命週期完全脫鉤。問題是 story-018 的
	# 既有測試會真的走到 battle_ended(例如 test_victory_when_all_enemies_defeated),
	# 於是全套測試執行期間會有一顆「3 秒後自動切場景」的計時器被裝上去 ——
	# 而全套跑完約 75~80 秒,3 秒內會經過哪些測試不確定。訊號連線只在接收者
	# 被真正 free() 時才會失效,queue_free()/auto_free() 到真正釋放之間存在
	# 延遲;若延遲夠長,計時器就可能在另一條完全無關的測試執行中觸發
	# change_scene_to_file(),正是 coding-standards.md「Determinism: no
	# time-dependent assertions」「Isolation: tests must not depend on
	# execution order」要防的形狀,而且只會偶爾出現,不會每次都炸。
	# 改用 BattleScreen 自己的子 Timer 節點:生命週期直接綁在這個實例上,
	# 本節點被 queue_free()(含 auto_free())時,子 Timer 跟著一起被釋放,
	# 倒數當場停止,結構上不可能在本實例已經不存在之後還觸發 —— 比只加
	# is_inside_tree() 守衛更釜底抽薪(守衛仍然另外加了,見 return_to_title_screen()
	# 開頭,當作最後一道防線)。
	# story-046 AC3:結果文字之後加「規則」「下一步」兩行(此時 _tutorial_next 與 _proceed_to_next_mission 已定)。
	_show_result_detail(outcome)
	# campfire story-015:戰役戰敗改由玩家選(兩鈕 / 第 1 場一鈕),不倒數自動重打(UX 2026-11-23)。
	# 教學場戰敗(_retry_same_mission 為 false)仍走下面的倒數。
	if _retry_same_mission:
		_show_defeat_choice()
		return
	var return_timer: Timer = Timer.new()
	return_timer.one_shot = true
	return_timer.wait_time = RESULT_DISPLAY_SECONDS
	# story-004:計時器只在「戰敗 / 戰役完成 / 無戰役」路徑回標題;
	# 勝利且非最後一場改由 _on_result_display_finished() 分流。
	return_timer.timeout.connect(_on_result_display_finished)
	add_child(return_timer)
	return_timer.start()


## support-conversation-ui story-004:結果顯示時間到。勝利且非最後一場(
## [member _proceed_to_next_mission])-> 有實際觸發的對話就進支援對話畫面
## (播畢由 [SceneRouter] 接進下一場),沒有就直接進下一場;其餘情況回標題。
## 測試可直接呼叫,不必等計時器。
func _on_result_display_finished() -> void:
	if not is_inside_tree():
		return
	# game-shell story-008:教學場的去向(下一場教學 / 重打同一場 / 進戰役第 1 場)。
	match _tutorial_next:
		TutorialNext.TUTORIAL_BATTLE:
			SceneRouter.enter_tutorial_battle(get_tree())
			return
		TutorialNext.CAMPAIGN:
			SceneRouter.enter_battle(get_tree())
			return
		_:
			pass
	# story-056:戰役戰敗 -> 重打同一場。唯一重開途徑是 enter_battle()(經 start_mission_affinity_ledger()
	# -> begin_mission()),不得就地重置。須在 _proceed_to_next_mission 判斷之前處理。
	if _retry_same_mission:
		SceneRouter.enter_battle(get_tree())
		return
	# game-shell story-013:剛打完最後一場 -> 先播結尾,翻完/略過後回標題。
	if _campaign_just_completed:
		SceneRouter.go_to_story_pages(get_tree(), "ending", SceneRouter.go_to_title.bind(get_tree()))
		return
	if not _proceed_to_next_mission:
		return_to_title_screen()
		return
	_proceed_after_victory()


## campfire story-006:勝利且非最後一場、結果顯示完畢後的去向 —— 一律先進營火,
## 之後由 [SceneRouter] 依序接支援對話(若有)-> 牌組編輯 -> 下一場。
## 對話的好感度寫入仍由 story-013 的待寫入表在「播完才寫」(營火不碰它)。
func _proceed_after_victory() -> void:
	SceneRouter.go_to_campfire(
		get_tree(), _completed_support_conversation_ids, _pending_support_writes, campaign_ledger_override
	)


## campfire story-015:戰役戰敗結果畫面上是否提供「回營火」。唯一依據是 [method CampaignProgress.has_campfire_checkpoint]
## (第 1 場 / 重開戰役後 / 檢查點屬於別場 -> false,不顯示灰掉的鈕)。測試的 mutant 覆寫此函式。
func _defeat_can_return_to_campfire() -> bool:
	return CampaignProgress.has_campfire_checkpoint()


## campfire story-015:戰役戰敗的選擇畫面 —— 「直接重打這一場」(預設焦點)與(有營火可回時)「回營火調整再打」,
## 各附一行常駐小字說明後果,不加確認框。按鈕為真 [Button](滑鼠點、手把 ui_accept 皆可,焦點上下相連)。
func _show_defeat_choice() -> void:
	var can_campfire: bool = _defeat_can_return_to_campfire()
	_result_detail_label.visible = false
	_defeat_rule_label = Label.new()
	_defeat_rule_label.name = "DefeatRuleLabel"
	_defeat_rule_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_defeat_rule_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_defeat_rule_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_defeat_rule_label.add_theme_font_override(&"font", HudLayoutScaler.HUD_FONT)
	_defeat_rule_label.text = Loc.localize(TEXT_RULE_DEFEAT)
	$UILayer.add_child(_defeat_rule_label)
	_defeat_retry_button = _make_defeat_choice_button(
		"DefeatRetryButton", TEXT_DEFEAT_RETRY if can_campfire else TEXT_DEFEAT_RETRY_ONLY, _on_defeat_retry_pressed
	)
	_defeat_retry_hint = _make_defeat_hint("DefeatRetryHint", TEXT_DEFEAT_RETRY_HINT) if can_campfire else null
	if can_campfire:
		_defeat_campfire_button = _make_defeat_choice_button(
			"DefeatCampfireButton", TEXT_DEFEAT_CAMPFIRE, _on_defeat_campfire_pressed
		)
		_defeat_campfire_hint = _make_defeat_hint("DefeatCampfireHint", TEXT_DEFEAT_CAMPFIRE_HINT)
		_defeat_retry_button.focus_neighbor_bottom = _defeat_campfire_button.get_path()
		_defeat_retry_button.focus_neighbor_top = _defeat_campfire_button.get_path()
		_defeat_campfire_button.focus_neighbor_top = _defeat_retry_button.get_path()
		_defeat_campfire_button.focus_neighbor_bottom = _defeat_retry_button.get_path()
	_apply_defeat_choice_layout()
	get_window().size_changed.connect(_apply_defeat_choice_layout)
	_defeat_retry_button.grab_focus()


func _make_defeat_choice_button(node_name: String, text_key: StringName, on_pressed: Callable) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.focus_mode = Control.FOCUS_ALL
	button.text = Loc.localize(text_key)
	button.add_theme_font_override(&"font", HudLayoutScaler.HUD_FONT)
	for style_name: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
		button.add_theme_stylebox_override(
			style_name, _make_hud_button_style(&"hover" if style_name == &"focus" else style_name)
		)
	button.pressed.connect(on_pressed)
	$UILayer.add_child(button)
	return button


func _make_defeat_hint(node_name: String, text_key: StringName) -> Label:
	var label: Label = Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	label.add_theme_font_override(&"font", HudLayoutScaler.HUD_FONT)
	label.text = Loc.localize(text_key)
	$UILayer.add_child(label)
	return label


## 版面:結果大字框正下方,依序「規則行 / 按鈕 / 小字」往下排,寬 = 安全區 80%、置中。
func _apply_defeat_choice_layout() -> void:
	if _defeat_rule_label == null or _defeat_retry_button == null:
		return
	var window_size: Vector2i = get_window().size
	var safe: Rect2 = HudLayout.safe_rect(window_size)
	var fpx: float = float(HudLayout.font_size(window_size))
	var width: float = safe.size.x * 0.8
	var left: float = safe.position.x + (safe.size.x - width) / 2.0
	var result_rect: Rect2 = HudLayout.result_label_offset_rect(window_size)
	var y: float = float(window_size.y) / 2.0 + result_rect.size.y / 2.0
	_defeat_rule_label.position = Vector2(left, y)
	_defeat_rule_label.size = Vector2(width, fpx * 1.6)
	_defeat_rule_label.add_theme_font_size_override(&"font_size", int(fpx))
	y += fpx * 1.8
	var rows: Array = [[_defeat_retry_button, _defeat_retry_hint], [_defeat_campfire_button, _defeat_campfire_hint]]
	for row: Array in rows:
		var button: Button = row[0]
		if button == null:
			continue
		button.add_theme_font_size_override(&"font_size", int(fpx))
		button.position = Vector2(left, y)
		button.size = Vector2(width, fpx * 1.8)
		y += fpx * 1.9
		var hint: Label = row[1]
		if hint != null:
			hint.add_theme_font_size_override(&"font_size", int(fpx))
			hint.position = Vector2(left, y)
			hint.size = Vector2(width, fpx * 1.6)
			y += fpx * 1.7


## 選擇只能做一次(連點、手把與滑鼠同時按都不會重複換場)。
func _lock_defeat_choice() -> bool:
	if _defeat_choice_made or not is_inside_tree():
		return false
	_defeat_choice_made = true
	for button: Button in [_defeat_retry_button, _defeat_campfire_button]:
		if button != null:
			button.disabled = true
	return true


func _on_defeat_retry_pressed() -> void:
	if _lock_defeat_choice():
		_on_result_display_finished()


func _on_defeat_campfire_pressed() -> void:
	if _lock_defeat_choice():
		_return_to_campfire_after_defeat()


## 戰敗回營火:累積記錄與牌組退回營火前,再重走營火。失敗(沒有檢查點)時響亮(router 已 push_error)
## 並退回「直接重打」,不留一個卡死的結果畫面。測試的 mutant 覆寫此函式。
func _return_to_campfire_after_defeat() -> void:
	if SceneRouter.return_to_campfire_after_defeat(get_tree(), campaign_ledger_override) == null:
		SceneRouter.enter_battle(get_tree())


var _defeat_rule_label: Label = null
var _defeat_retry_button: Button = null
var _defeat_campfire_button: Button = null
var _defeat_retry_hint: Label = null
var _defeat_campfire_hint: Label = null
var _defeat_choice_made: bool = false


## AC5 的切換入口 —— 測試直接呼叫本方法即可驅動「回到標題畫面」,不必等待
## RESULT_DISPLAY_SECONDS 的真實時間流逝。
##
## EPIC 全域硬性實作義務的落地點:本方法經 [method SceneRouter.go_to_title]
## 切場景,舊的 BattleScreen 實例會被移出場景樹,
## 觸發 [signal Node.tree_exited] —— 而這個訊號在本檔 [method _ready] 已經接了
## [code]CursorStateHost.unregister_surface(BOARD_TILE)[/code](見該行自己的
## doc comment,Story 008 安全網),不需要在這裡重複呼叫;重複呼叫只會得到
## [constant CursorSurfaceRegistry.RegisterResult.UNREGISTERED_NOT_FOUND],
## 安全但多餘。這條釋放路徑已由
## [code]prototypes/shell-layer-scene-switch-probe-2026-10-19/[/code] 的引擎
## 探針量測確認可行(`Q2-AFTER-SWITCH` -> `REGISTERED`),本 story 的
## AC6 迴歸測試把同一條路徑釘成自動化測試。
func return_to_title_screen() -> void:
	# 防呆守衛(最後一道防線,見 _on_battle_ended() 的計時器改用子 Timer 節點的
	# 說明):本節點已離樹時不做任何事,避免對一個不在樹上的場景要求切換。
	if not is_inside_tree():
		return
	SceneRouter.go_to_title(get_tree())


## 戰鬥中途放棄(離開確認框的「回主選單」)。與 [method return_to_title_screen]
## 的差別:本方法先回滾這一場寫進戰役累積記錄的內容
## ([method CampaignProgress.rollback_on_defeat],場次編號不變),
## 因為 UX 文案寫明「離開後這場戰鬥的進度會消失」。勝利後計時器自動回標題走的是
## [method return_to_title_screen],那條【不得】回滾。
## 只在 [member campaign_ledger_override] 非 null 時回滾(與勝利寫入同一個守衛)。
func abandon_mission_to_title() -> void:
	if not is_inside_tree():
		return
	if TutorialProgress.is_active():
		TutorialProgress.end()
	if campaign_ledger_override != null:
		CampaignProgress.rollback_on_defeat()
	SceneRouter.go_to_title(get_tree())


## game-shell story-005 AC4 —— 讀取支援對話資料表,對「剛打完的這一場」觸發對話,
## 寫入戰役累積記錄。只在勝利且 [member campaign_ledger_override] 非 null 時由
## [method _on_battle_ended] 呼叫。名冊 id 與單位 id 為同一套(1=甲…5=戊,
## 見 [code]assets/data/narrative/support_conversations.txt[/code] 檔頭與
## [code]vs01_roster.txt[/code]);存活判斷用 [method Unit.is_alive];找不到該單位
## (本場沒有這個角色)視為不存活,對話被略過。
func _trigger_support_conversations_for_finished_mission() -> void:
	var failure: LoadFailure = classify_file_access(SUPPORT_CONVERSATIONS_PATH)
	if failure != LoadFailure.NONE:
		push_error(_LOG_LOAD_FAILURE_FORMAT % [SUPPORT_CONVERSATIONS_PATH, LoadFailure.find_key(failure)])
		return
	var text: String = FileAccess.get_file_as_string(SUPPORT_CONVERSATIONS_PATH)
	var parsed: Variant = SupportConversationRecord.records_from_text(text)
	if parsed == null:
		push_error(
			"BattleScreen: support conversation table %s failed to parse; "
			% [SUPPORT_CONVERSATIONS_PATH]
			+ "skipping support conversation trigger (campaign still advances)"
		)
		return
	var records: Array[SupportConversationRecord] = parsed
	var state: BattleState = _state
	var is_alive: Callable = func(roster_id: int) -> bool:
		var unit: Unit = state.unit_by_id(roster_id)
		return unit != null and unit.is_alive()
	# campfire story-013:挑段與存活判斷仍在勝利當下(上面的 state),但好感度寫入量只暫存,
	# 帶到對話畫面、該段播完才寫進累積記錄(管理者 2026-11-23 裁決)。
	# 逐筆記錄各呼叫一次 trigger_for_mission_transition,才能把暫存量歸給正確的對話 id。
	var buffer: SupportConversationBufferedWritePort = SupportConversationBufferedWritePort.new()
	var slot: int = CampaignProgress.current_mission()
	for record: SupportConversationRecord in records:
		var single: Array[SupportConversationRecord] = [record]
		var triggered: Array[SupportConversationRecord] = (
			SupportConversationTransition.trigger_for_mission_transition(slot, single, is_alive, buffer)
		)
		var buffered: Array[SupportConversationBufferedWritePort.Entry] = buffer.drain()
		# story-004:回傳陣列含 SKIPPED(參與者陣亡),只有 COMPLETED 才播。
		if triggered.is_empty() or record.state != SupportConversationRecord.TriggerState.COMPLETED:
			continue
		_completed_support_conversation_ids.append(record.conversation_id)
		if not buffered.is_empty():
			_pending_support_writes[record.conversation_id] = buffered


## story-004:本場勝利後實際觸發(COMPLETED)的支援對話 id,供結果顯示後分流。
var _completed_support_conversation_ids: Array[String] = []
## campfire story-013:各段對話待寫入的好感度變化(conversation_id -> Array[Entry]),對話播完才寫入。
var _pending_support_writes: Dictionary = {}
## story-004:勝利且非最後一場時為 true(結果顯示後接下一場而非回標題)。
var _proceed_to_next_mission: bool = false
## story-056:戰役戰敗時為 true(結果顯示後重打同一場而非回標題)。與 [member _proceed_to_next_mission] 並列、互斥。
var _retry_same_mission: bool = false
## game-shell story-013:剛打完最後一場(CAMPAIGN_COMPLETE)時為 true(結果顯示後播結尾再回標題)。
## 與 [member _proceed_to_next_mission]、[member _retry_same_mission] 並列、互斥,不得併入前者。
var _campaign_just_completed: bool = false

## game-shell story-008:教學場結果後的去向。NONE = 非教學(或教學資料讀取失敗 -> 回標題)。
enum TutorialNext { NONE, TUTORIAL_BATTLE, CAMPAIGN }
var _tutorial_next: TutorialNext = TutorialNext.NONE


## game-shell story-008 AC3/AC4:教學場勝利 -> 下一場教學;第 4 場勝利 -> 戰役第 1 場
## (由 [method SceneRouter.enter_battle] 結束教學狀態);戰敗 -> 重載同一場。
## 讀不到教學序列表(總數 0)時不前進、結束教學、回標題(響亮:已 push_error)。
func _resolve_tutorial_outcome(outcome: BattleState.Outcome) -> void:
	if outcome != BattleState.Outcome.VICTORY:
		_tutorial_next = TutorialNext.TUTORIAL_BATTLE
		return
	var total: int = tutorial_total_missions()
	if total <= 0:
		TutorialProgress.end()
		_tutorial_next = TutorialNext.NONE
		return
	if TutorialProgress.advance_on_victory(total) == TutorialProgress.AdvanceResult.ADVANCED:
		_tutorial_next = TutorialNext.TUTORIAL_BATTLE
	else:
		_tutorial_next = TutorialNext.CAMPAIGN


## story-u016-unbind-end-phase-and-hint-bar.md (AC-M16) — see
## [member _diagnostic_last_menu_rejection_result]'s own doc comment for what
## this does and does not prove.
func _on_battle_menu_open_rejected(result: BattleMenu.OpenResult, message: String) -> void:
	_diagnostic_last_menu_rejection_result = result
	_diagnostic_last_menu_rejection_message = message


# ---- story-046:開場目標、結果「規則/下一步」行 ----------------------------------

var _objective_panel: ColorRect = null
var _objective_label: Label = null
var _result_detail_label: Label = null


# ---- story-047:圖例 -------------------------------------------------------------

var _legend_panel: LegendPanel = null
## 左扳機是類比軸:按住期間每個軸事件都會讓 is_action_pressed 為真,故用閂鎖只在
## 「放開 → 按下」那一次觸發(放開由 _process 以 Input.is_action_pressed 偵測)。
var _legend_trigger_down: bool = false


func _build_legend_panel() -> void:
	_legend_panel = LegendPanel.new()
	$UILayer.add_child(_legend_panel)
	_legend_panel.closed.connect(_on_legend_closed)
	get_window().size_changed.connect(_on_legend_window_resized)


## 圖例可由選單「圖例」列或專用鍵叫出。戰鬥結束後、選單開著時不開(不疊兩層)。
## 開啟期間游標仲裁暫停(比照選單,[method CursorStateHost.suspend_arbitration]),但不暫停樹:
## 敵方回合播放照常。
func open_legend() -> void:
	if _legend_panel == null or _legend_panel.is_open():
		return
	if _controller.phase() == BattleController.Phase.FINISHED:
		return
	if _battle_menu != null and _battle_menu.is_open():
		return
	CursorStateHost.suspend_arbitration()
	_legend_panel.open(get_window().size)
	_refresh_controls_hint(true)


func close_legend() -> void:
	if _legend_panel != null:
		_legend_panel.close()


func is_legend_open() -> bool:
	return _legend_panel != null and _legend_panel.is_open()


func legend_panel() -> LegendPanel:
	return _legend_panel


func _on_legend_closed() -> void:
	CursorStateHost.resume_arbitration()
	_refresh_controls_hint(true)


func _on_legend_window_resized() -> void:
	if _legend_panel != null and _legend_panel.is_open():
		_legend_panel.apply_layout(get_window().size)


## 專用鍵的「單次觸發」判定。鍵盤:按下且非 echo;手把按鈕:按下;左扳機(軸):只在放開→按下的那一次。
func _legend_toggle_edge(event: InputEvent) -> bool:
	if event is InputEventKey and (event as InputEventKey).echo:
		return false
	if event is InputEventJoypadMotion:
		var down: bool = event.is_action_pressed(&"battle_open_legend")
		var edge: bool = down and not _legend_trigger_down
		_legend_trigger_down = down or _legend_trigger_down
		return edge
	return event.is_pressed()


func _handle_legend_open_input(event: InputEvent) -> void:
	var vp: Viewport = get_viewport()
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			var inside: bool = _legend_panel.content_rect().has_point(mb.position)
			var on_close: bool = Rect2(
				_legend_panel.close_button().global_position, _legend_panel.close_button().size
			).has_point(mb.position)
			if mb.button_index == MOUSE_BUTTON_RIGHT or not inside or on_close:
				close_legend()
		vp.set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		vp.set_input_as_handled()
		return
	if event is InputEventKey or event is InputEventJoypadButton \
			or event is InputEventJoypadMotion or event is InputEventAction:
		var closing: bool = false
		if event.is_action(&"battle_open_legend"):
			closing = _legend_toggle_edge(event)
		elif not (event is InputEventKey and (event as InputEventKey).echo):
			closing = event.is_action_pressed(&"battle_cancel") \
				or event.is_action_pressed(&"battle_confirm")
		if closing:
			close_legend()
		vp.set_input_as_handled()


## 目標文字(唯一出處 strings.csv;教學場多一行「這關學什麼」)。測試與選單「目標」項共用。
func objective_text() -> String:
	var text: String = Loc.localize(TEXT_OBJECTIVE_LINE)
	if TutorialProgress.is_active():
		var key: StringName = StringName(TEXT_OBJECTIVE_TUTORIAL_FORMAT % TutorialProgress.current_index())
		var learn: String = Loc.localize(key)
		# 未定義的教學場次 Loc 會回傳鍵本身;此時不顯示那一行。
		if learn != String(key):
			text += "\n" + learn
	return text


## 顯示目標(開場自動呼叫一次;選單「目標」項重看時也呼叫)。
func show_objective() -> void:
	if _objective_panel == null:
		return
	_objective_label.text = objective_text()
	_apply_objective_layout()
	_objective_panel.visible = true
	var timer: Timer = get_node_or_null("ObjectiveTimer") as Timer
	if timer == null:
		timer = Timer.new()
		timer.name = "ObjectiveTimer"
		timer.one_shot = true
		timer.timeout.connect(hide_objective)
		add_child(timer)
	timer.start(OBJECTIVE_AUTO_HIDE_SECONDS)


func hide_objective() -> void:
	if _objective_panel != null:
		_objective_panel.visible = false
	# story-060:同時停掉 Timer,免得重看目標後被舊倒數提早關掉。
	var timer: Timer = get_node_or_null("ObjectiveTimer") as Timer
	if timer != null:
		timer.stop()


## story-060:只在選單【變可見】時收起目標框;關閉時不動(「目標」列是先 close 再 show_objective)。
func _on_battle_menu_visibility_for_objective() -> void:
	if _battle_menu != null and _battle_menu.visible:
		hide_objective()


func is_objective_visible() -> bool:
	return _objective_panel != null and _objective_panel.visible


func _build_objective_overlay() -> void:
	_objective_panel = ColorRect.new()
	_objective_panel.name = "ObjectivePanel"
	_objective_panel.color = Color(0.0, 0.0, 0.0, 0.7)
	_objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_panel.visible = false
	$UILayer.add_child(_objective_panel)
	_objective_label = Label.new()
	_objective_label.name = "ObjectiveLabel"
	_objective_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_objective_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_objective_label.add_theme_font_override(&"font", HudLayoutScaler.HUD_FONT)
	_objective_panel.add_child(_objective_label)
	_result_detail_label = Label.new()
	_result_detail_label.name = "ResultDetailLabel"
	_result_detail_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_detail_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_result_detail_label.add_theme_font_override(&"font", HudLayoutScaler.HUD_FONT)
	_result_detail_label.visible = false
	$UILayer.add_child(_result_detail_label)
	_apply_objective_layout()
	get_window().size_changed.connect(_apply_objective_layout)


func _apply_objective_layout() -> void:
	if _objective_panel == null:
		return
	var window_size: Vector2i = get_window().size
	var safe: Rect2 = HudLayout.safe_rect(window_size)
	var fpx: float = float(HudLayout.font_size(window_size))
	var width: float = safe.size.x * 0.5
	var height: float = fpx * 4.0
	var left: float = safe.position.x + (safe.size.x - width) / 2.0
	var top: float = safe.position.y + safe.size.y * 0.18
	_objective_panel.position = Vector2(left, top)
	_objective_panel.size = Vector2(width, height)
	_objective_label.position = Vector2.ZERO
	_objective_label.size = Vector2(width, height)
	_objective_label.add_theme_font_size_override(&"font_size", int(fpx))
	# 結果「規則/下一步」兩行:置於結果大字框正下方、安全區全寬。
	var result_rect: Rect2 = HudLayout.result_label_offset_rect(window_size)
	var center: Vector2 = Vector2(window_size) / 2.0
	var detail_top: float = center.y + result_rect.size.y / 2.0
	_result_detail_label.position = Vector2(safe.position.x, detail_top)
	_result_detail_label.size = Vector2(safe.size.x, fpx * 3.2)
	_result_detail_label.add_theme_font_size_override(&"font_size", int(fpx))


## 「規則」+「下一步」兩行,依實際會發生的事(見 [method _on_result_display_finished])。
func result_detail_text(outcome: BattleState.Outcome) -> String:
	var victory: bool = outcome == BattleState.Outcome.VICTORY
	var rule: StringName = TEXT_RULE_VICTORY if victory else TEXT_RULE_DEFEAT
	var next: StringName = TEXT_NEXT_TITLE
	match _tutorial_next:
		TutorialNext.TUTORIAL_BATTLE:
			next = TEXT_NEXT_MISSION if victory else TEXT_NEXT_DEFEAT_TUTORIAL
		TutorialNext.CAMPAIGN:
			next = TEXT_NEXT_MISSION
		_:
			if campaign_ledger_override != null and not TutorialProgress.is_active():
				if victory:
					next = TEXT_NEXT_MISSION if _proceed_to_next_mission else TEXT_NEXT_TITLE
				else:
					# story-056:戰役戰敗現在會重打同一場,字句與之一致(取代 story-046 當時的「回標題」字句)。
					next = TEXT_NEXT_DEFEAT_CAMPAIGN
	return Loc.localize(rule) + "\n" + Loc.localize(next)


func _show_result_detail(outcome: BattleState.Outcome) -> void:
	if _result_detail_label == null:
		return
	_result_detail_label.text = result_detail_text(outcome)
	_result_detail_label.visible = true


# ---------------------------------------------------------------------------
# story-049:敵方/我方回合橫幅
# ---------------------------------------------------------------------------

var _phase_banner_kind: PhaseBanner = PhaseBanner.NONE
var _phase_banner_elapsed: float = 0.0
var _banner_prev_phase: BattleController.Phase = BattleController.Phase.PLAYER_INPUT
var _phase_banner_bg: Color = BANNER_BG_ENEMY
var _phase_banner_line: Color = BANNER_LINE_ENEMY
var _phase_banner_root: ColorRect = null
var _phase_banner_label: Label = null
var _phase_banner_top_line: ColorRect = null
var _phase_banner_bottom_line: ColorRect = null


## 離散的「應顯示」旗標(測試一律斷言它,不斷言透明度)。
func phase_banner_should_show() -> bool:
	return _phase_banner_kind != PhaseBanner.NONE


func phase_banner_kind() -> PhaseBanner:
	return _phase_banner_kind


## 橫幅節點(測試讀矩形/mouse_filter 用)。
func phase_banner_node() -> Control:
	return _phase_banner_root


## 階段轉換 → 該出哪一種橫幅。我方橫幅只在「敵方→我方」出(開場第一個玩家回合、FINISHED 都不出)。
func _banner_kind_for_transition(prev: BattleController.Phase, new_phase: BattleController.Phase) -> PhaseBanner:
	if new_phase == BattleController.Phase.ENEMY_ACTING:
		return PhaseBanner.ENEMY
	if new_phase == BattleController.Phase.PLAYER_INPUT and prev == BattleController.Phase.ENEMY_ACTING:
		return PhaseBanner.PLAYER
	return PhaseBanner.NONE


func _on_phase_changed_for_banner(new_phase: BattleController.Phase) -> void:
	var kind: PhaseBanner = _banner_kind_for_transition(_banner_prev_phase, new_phase)
	_banner_prev_phase = new_phase
	if kind == PhaseBanner.NONE:
		_hide_phase_banner()
	else:
		_show_phase_banner(kind)


## 第一個玩家輸入「按下」(按鍵/手把按鈕/滑鼠按鍵,不含滑鼠移動、搖桿漂移、按鍵 echo)。
func _banner_dismiss_on_input(event: InputEvent) -> bool:
	if event is InputEventKey:
		return (event as InputEventKey).pressed and not (event as InputEventKey).echo
	if event is InputEventJoypadButton:
		return (event as InputEventJoypadButton).pressed
	if event is InputEventMouseButton:
		return (event as InputEventMouseButton).pressed
	return false


## 橫幅矩形的唯一取得點(視窗座標);測試的 mutant 覆寫此函式以驗證「不得蓋到棋盤」斷言。
func _phase_banner_rect_for(window_size: Vector2i) -> Rect2:
	return HudLayout.phase_banner_rect(window_size)


func _build_phase_banner() -> void:
	_phase_banner_root = ColorRect.new()
	_phase_banner_root.name = "PhaseBanner"
	_phase_banner_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_banner_root.visible = false
	$UILayer.add_child(_phase_banner_root)
	# z 序:在 InfoLabel 之下(同層先加入者先畫)。
	$UILayer.move_child(_phase_banner_root, _info_label.get_index())
	_phase_banner_label = Label.new()
	_phase_banner_label.name = "PhaseBannerLabel"
	_phase_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_phase_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_phase_banner_label.add_theme_font_override(&"font", HudLayoutScaler.HUD_FONT)
	_phase_banner_label.add_theme_color_override(&"font_color", BANNER_TEXT_COLOR)
	_phase_banner_root.add_child(_phase_banner_label)
	_phase_banner_top_line = ColorRect.new()
	_phase_banner_top_line.name = "PhaseBannerTopLine"
	_phase_banner_top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_banner_root.add_child(_phase_banner_top_line)
	_phase_banner_bottom_line = ColorRect.new()
	_phase_banner_bottom_line.name = "PhaseBannerBottomLine"
	_phase_banner_bottom_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_banner_root.add_child(_phase_banner_bottom_line)
	_banner_prev_phase = _controller.phase()
	_apply_phase_banner_layout()
	get_window().size_changed.connect(_apply_phase_banner_layout)


func _apply_phase_banner_layout() -> void:
	if _phase_banner_root == null:
		return
	var window_size: Vector2i = get_window().size
	var rect: Rect2 = _phase_banner_rect_for(window_size)
	var line_px: float = float(WorldLayout.compute_scale(window_size))
	_phase_banner_root.position = rect.position
	_phase_banner_root.size = rect.size
	_phase_banner_label.position = Vector2.ZERO
	_phase_banner_label.size = rect.size
	_phase_banner_label.add_theme_font_size_override(&"font_size", HudLayout.font_size(window_size))
	_phase_banner_top_line.position = Vector2.ZERO
	_phase_banner_top_line.size = Vector2(rect.size.x, line_px)
	_phase_banner_bottom_line.position = Vector2(0.0, rect.size.y - line_px)
	_phase_banner_bottom_line.size = Vector2(rect.size.x, line_px)


func _show_phase_banner(kind: PhaseBanner) -> void:
	if _phase_banner_root == null:
		return
	_phase_banner_kind = kind
	_phase_banner_elapsed = 0.0
	var enemy: bool = kind == PhaseBanner.ENEMY
	_phase_banner_bg = BANNER_BG_ENEMY if enemy else BANNER_BG_PLAYER
	_phase_banner_line = BANNER_LINE_ENEMY if enemy else BANNER_LINE_PLAYER
	_phase_banner_label.text = Loc.localize(TEXT_FACTION_ENEMY if enemy else TEXT_FACTION_PLAYER)
	_apply_phase_banner_layout()
	_apply_phase_banner_alpha(banner_alpha(0.0))
	_phase_banner_root.visible = true


## 透明度乘數套到各部件顏色的 alpha(不用 CanvasItem.modulate:ADR-0005 的
## cursor_modulate_alpha_single_writer 測試規定 modulate.a 只有游標節點可寫)。
func _apply_phase_banner_alpha(multiplier: float) -> void:
	_phase_banner_root.color = Color(_phase_banner_bg, _phase_banner_bg.a * multiplier)
	_phase_banner_top_line.color = Color(_phase_banner_line, multiplier)
	_phase_banner_bottom_line.color = Color(_phase_banner_line, multiplier)
	_phase_banner_label.add_theme_color_override(&"font_color", Color(BANNER_TEXT_COLOR, multiplier))


func _hide_phase_banner() -> void:
	_phase_banner_kind = PhaseBanner.NONE
	_phase_banner_elapsed = 0.0
	if _phase_banner_root != null:
		_phase_banner_root.visible = false


func _tick_phase_banner(delta: float) -> void:
	if _phase_banner_kind == PhaseBanner.NONE or _phase_banner_root == null:
		return
	_phase_banner_elapsed += delta
	if _phase_banner_elapsed >= phase_banner_total_seconds():
		_hide_phase_banner()
		return
	_apply_phase_banner_alpha(banner_alpha(_phase_banner_elapsed))


## story-020b —— 手牌不可打原因的 UX 字串鍵(UX 1.3 表)。原因【只】來自引擎
## [method CardPlaySession.card_unplayable_reason];本表只把引擎回傳的 [enum CardCostPlan.Reason]
## 翻成 UX 指定的鍵,不自行判斷任何原因。優先序(UX 1.3「多原因顯示最高者」)由引擎單一回傳值
## 的檢查順序決定,UI 不重排。回 &"" = 該原因沒有 UX 文案(不顯示任何行)。
## story-020d:UX 1.3 #6~#9 已由引擎各回獨立 Reason,本表補齊。
## 2026-12-04 午休發現 A:NO_LEGAL_TARGET 補文案「沒有可選的對象」(UX 規格 lunch-findings-ux 第二節)。
static func unplayable_reason_key(reason: CardCostPlan.Reason) -> StringName:
	match reason:
		CardCostPlan.Reason.PARTNER_ABSENT:
			return &"battle.card_reason.partner_absent"
		CardCostPlan.Reason.WEAR_CAP_REACHED:
			return &"battle.card_reason.fray_full"
		CardCostPlan.Reason.NEED_ALLY_NEARBY:
			return &"battle.card_reason.need_ally_within_2"
		CardCostPlan.Reason.CANNOT_AFFORD_HP:
			return &"battle.card_reason.hp_insufficient_format"
		CardCostPlan.Reason.OUT_OF_RANGE:
			return &"battle.card_reason.too_far_apart"
		CardCostPlan.Reason.NO_ENEMY_IN_RANGE:
			return &"battle.card_reason.no_enemy_in_range"
		CardCostPlan.Reason.LOS_BLOCKED:
			return &"battle.tile_info.attack_reason_los_blocked"
		CardCostPlan.Reason.COMBO_CANNOT_REACH:
			return &"battle.card_reason.cannot_reach_format"
		CardCostPlan.Reason.TARGET_HP_FULL:
			return &"battle.card_reason.target_hp_full"
		CardCostPlan.Reason.NO_LEGAL_TARGET:
			return &"battle.card_reason.no_legal_target"
	return &""


## story-020b —— 手牌 Z3 的不可打原因整行文字;可打或無文案原因 = ""。
## 血量不足帶付款人姓名:沿用 [method _build_cost_block] 的付不起者(同一份答案,不另算)。
func card_unplayable_reason_text(card: Card) -> String:
	if _controller == null or _controller._card_play_session == null:
		return ""
	var reason: CardCostPlan.Reason = _controller._card_play_session.card_unplayable_reason(card)
	var key: StringName = unplayable_reason_key(reason)
	if key == &"":
		return ""
	if reason == CardCostPlan.Reason.CANNOT_AFFORD_HP:
		var names: Array[String] = _build_cost_block(card, -1).unaffordable_names
		return Loc.localize(key) % ("、".join(PackedStringArray(names)))
	if reason == CardCostPlan.Reason.COMBO_CANNOT_REACH:
		var unreachable_id: int = _controller._card_play_session.combo_unreachable_unit_id(card)
		return Loc.localize(key) % unit_display_name(_state.unit_by_id(unreachable_id))
	return Loc.localize(key)


## story-032:手牌 [param card] 是否可打(逐張暗化旗標)。唯一來源是
## [method CardPlaySession.is_card_playable];不得以原因文字是否為空推斷
## (原因文字可能為空,不代表可打;結論不變:以引擎旗標為準)。
func card_face_playable(card: Card) -> bool:
	if _controller == null or _controller._card_play_session == null:
		return true
	return _controller._card_play_session.is_card_playable(card)


## 關係圖面板位置/尺寸(封頂於開關按鈕與手牌列之間)+ 右側詳情浮出卡位置(詳情列數變動時重算)。矩形一律來自 HudLayout。
func _place_relation_minimap() -> void:
	if _relation_minimap == null or _relation_minimap_window_size == Vector2i.ZERO:
		return
	var rect: Rect2 = HudLayout.relation_minimap_rect(_relation_minimap_window_size)
	_relation_minimap.position = rect.position
	_relation_minimap.size = rect.size
	var card: Rect2 = HudLayout.relation_detail_rect(_relation_minimap_window_size, _relation_minimap.detail_height_px())
	_relation_minimap.set_detail_rect(Rect2(card.position - rect.position, card.size))
