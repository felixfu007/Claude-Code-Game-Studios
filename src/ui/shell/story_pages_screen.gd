## 開場/結尾頁面畫面(game-shell story-012,S-2):黑底白字、每頁 1~3 行。
##
## 唯讀顯示:頁面順序一律來自 [StoryPagesScript](不另寫解析),文字一律走
## [method SupportConversationScreen.resolve_text](缺字有明確標記),本檔不含任何正文字面值。
## 注入窗:[member sequence_id] 與 [member pages_path_override] 須在 instantiate() 之後、
## add_child() 之前設定。
## 游標表面:[constant CursorTypes.SurfaceType.DIALOGUE_CHOICE] —— 沿用支援對話畫面同一個成員
## (兩個畫面不會同時存在於樹上,註冊表以 tag 為鍵不衝突);不需要新增 enum 值。
class_name StoryPagesScreen
extends Control

## 頁面全部看完或略過時發出,只發一次。
signal story_finished

const FONT_PATH: String = "res://assets/fonts/LXGWWenKaiTC-Regular.ttf"
const CONFIRM_ACTION: StringName = &"battle_confirm"
const SKIP_ACTION: StringName = &"battle_menu"
const TEXT_NEXT: String = "story.ui.next"
const TEXT_SKIP: String = "story.ui.skip"
const TEXT_DOLL: String = "story.speaker.doll"

## 游標目標 id。
const TARGET_ADVANCE: int = 0
const TARGET_SKIP: int = 1

var sequence_id: String = ""
var pages_path_override: String = ""

var _pages: Array[Dictionary] = []
var _page_index: int = 0
var _finished: bool = false
var _surface_registered: bool = false
var _font: Font = null

var _backdrop: ColorRect
var _speaker_label: Label
var _text_label: Label
var _next_label: Label
var _skip_button: Button


func _ready() -> void:
	_build_nodes()
	var path: String = StoryPagesScript.DEFAULT_PATH
	if not pages_path_override.is_empty():
		path = pages_path_override
	_pages = StoryPagesScript.pages_from_file(path, sequence_id)
	get_viewport().size_changed.connect(_apply_layout)
	_apply_layout()
	_register_cursor_surface()
	tree_exited.connect(_on_tree_exited_cursor_handoff)
	if _pages.is_empty():
		push_error("StoryPagesScreen: no pages for sequence '%s'" % sequence_id)
		_finish.call_deferred()
		return
	_show_page()


func _input(event: InputEvent) -> void:
	if handle_input_event(event):
		get_viewport().set_input_as_handled()


## 處理一個輸入事件;被本畫面消耗則回傳 true。
func handle_input_event(event: InputEvent) -> bool:
	if _is_echo(event):
		return false
	if event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			# 略過按鈕自己處理點擊;其餘畫面任一處皆推進。
			if _skip_button.get_global_rect().has_point(mouse.position):
				return false
			advance()
			return true
		return false
	# 刻意用 is_action()+is_pressed():is_action_pressed 預設自己擋 echo,會讓 _is_echo 不再承重。
	if _pressed(event, CONFIRM_ACTION):
		if _cursor_on_skip():
			skip()
		else:
			advance()
		return true
	if _pressed(event, SKIP_ACTION):
		skip()
		return true
	return false


## 翻下一頁;最後一頁再推進 -> story_finished。
func advance() -> void:
	if _finished:
		return
	if _page_index + 1 < _pages.size():
		_page_index += 1
		_show_page()
		return
	_finish()


## 直接結束(不做確認面板,裁決 59)。
func skip() -> void:
	_finish()


func _pressed(event: InputEvent, action: StringName) -> bool:
	return event.is_action(action) and event.is_pressed()


## ADR-0005 義務:引擎 is_action_pressed 不過濾 echo,必須自行過濾。
func _is_echo(event: InputEvent) -> bool:
	return event is InputEventKey and (event as InputEventKey).echo


func _finish() -> void:
	if _finished:
		return
	_finished = true
	story_finished.emit()


func _show_page() -> void:
	var page: Dictionary = _pages[_page_index]
	_text_label.text = SupportConversationScreen.resolve_text(String(page[StoryPagesScript.KEY_TEXT_KEY]))
	var is_doll: bool = page[StoryPagesScript.KEY_SPEAKER] == StoryPagesScript.SPEAKER_DOLL
	_speaker_label.visible = is_doll
	_speaker_label.text = SupportConversationScreen.resolve_text(TEXT_DOLL) if is_doll else ""


# ---- 游標義務 ---------------------------------------------------------------------

func _cursor_on_skip() -> bool:
	var current: CursorTarget = CursorStateHost.get_current_target()
	return current != null and current.is_valid \
		and current.surface == CursorTypes.SurfaceType.DIALOGUE_CHOICE and current.id == TARGET_SKIP


func _register_cursor_surface() -> void:
	var result: CursorSurfaceRegistry.RegisterResult = CursorStateHost.register_surface(
		CursorTypes.SurfaceType.DIALOGUE_CHOICE, self
	)
	if result != CursorSurfaceRegistry.RegisterResult.REGISTERED:
		push_error("StoryPagesScreen: register_surface(DIALOGUE_CHOICE) returned %s instead of REGISTERED" % result)
		return
	_surface_registered = true
	var seeded: CursorState.SetTargetResult = CursorStateHost.handoff_after_mount(
		CursorTarget.make(CursorTypes.SurfaceType.DIALOGUE_CHOICE, TARGET_ADVANCE)
	)
	if seeded != CursorState.SetTargetResult.APPLIED:
		push_error("StoryPagesScreen: handoff_after_mount returned %s instead of APPLIED" % seeded)


## ADR-0005 duck-typed 導覽入口:推進 <-> 略過。null = 該方向無合法目標。
func cursor_navigate(from_id: int, direction: Vector2i) -> Variant:
	var step: int = direction.y if direction.y != 0 else direction.x
	if step == 0:
		return null
	if from_id == TARGET_ADVANCE and step > 0:
		return TARGET_SKIP
	if from_id == TARGET_SKIP and step < 0:
		return TARGET_ADVANCE
	return null


## 卸載前交接:目標若屬本表面,先標記待重新解析,再註銷表面。子類別測試覆寫為空做敏感度證明。
func _on_tree_exited_cursor_handoff() -> void:
	var current: CursorTarget = CursorStateHost.get_current_target()
	if current != null and current.surface == CursorTypes.SurfaceType.DIALOGUE_CHOICE:
		var mark_result: CursorState.MarkResult = CursorStateHost.mark_pending_reresolve(current)
		if mark_result != CursorState.MarkResult.APPLIED and mark_result != CursorState.MarkResult.NO_CURRENT_TARGET:
			push_error("StoryPagesScreen: mark_pending_reresolve returned %s while unloading" % mark_result)
	if _surface_registered:
		CursorStateHost.unregister_surface(CursorTypes.SurfaceType.DIALOGUE_CHOICE)
		_surface_registered = false


# ---- 診斷 -------------------------------------------------------------------------

func diagnostic_page_index() -> int:
	return _page_index


func diagnostic_page_count() -> int:
	return _pages.size()


func diagnostic_is_finished() -> bool:
	return _finished


func diagnostic_text() -> String:
	return _text_label.text


func diagnostic_speaker_visible() -> bool:
	return _speaker_label.visible


func diagnostic_speaker_text() -> String:
	return _speaker_label.text


func diagnostic_skip_button_text() -> String:
	return _skip_button.text


func diagnostic_next_hint_text() -> String:
	return _next_label.text


## 略過按鈕的全域中心點,測試用來造「點略過」的滑鼠事件。
func diagnostic_skip_button_center() -> Vector2:
	return _skip_button.get_global_rect().get_center()


func diagnostic_skip_button() -> Button:
	return _skip_button


# ---- 內部 -------------------------------------------------------------------------

func _build_nodes() -> void:
	_font = load(FONT_PATH) as Font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop = ColorRect.new()
	_backdrop.color = Color.BLACK
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	_speaker_label = Label.new()
	_speaker_label.anchor_left = 0.1
	_speaker_label.anchor_right = 0.9
	_speaker_label.anchor_top = 0.22
	_speaker_label.anchor_bottom = 0.30
	_speaker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speaker_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_speaker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speaker_label.visible = false
	add_child(_speaker_label)
	_text_label = Label.new()
	_text_label.anchor_left = 0.1
	_text_label.anchor_right = 0.9
	_text_label.anchor_top = 0.30
	_text_label.anchor_bottom = 0.75
	_text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_text_label)
	_next_label = Label.new()
	_next_label.text = SupportConversationScreen.resolve_text(TEXT_NEXT)
	_next_label.anchor_left = 0.75
	_next_label.anchor_right = 0.96
	_next_label.anchor_top = 0.90
	_next_label.anchor_bottom = 0.97
	_next_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_next_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_next_label)
	_skip_button = Button.new()
	_skip_button.text = SupportConversationScreen.resolve_text(TEXT_SKIP)
	_skip_button.anchor_left = 0.82
	_skip_button.anchor_right = 0.96
	_skip_button.anchor_top = 0.04
	_skip_button.anchor_bottom = 0.11
	# 不要讓引擎 UI 焦點與游標系統/確認動作搶同一個 Enter。
	_skip_button.focus_mode = Control.FOCUS_NONE
	_skip_button.pressed.connect(skip)
	add_child(_skip_button)


func _apply_layout() -> void:
	# 換場後下一個場景觸發 size_changed 時本畫面已離樹,get_viewport() 為 null(比照 TitleScreen 的守衛)。
	if not is_inside_tree():
		return
	var win: Vector2 = get_viewport().get_visible_rect().size
	var font_size: int = SupportConversationScreen.dialogue_font_size(Vector2i(int(win.x), int(win.y)))
	var themed: Array[Control] = [_speaker_label, _text_label, _next_label, _skip_button]
	for control: Control in themed:
		if _font != null:
			control.add_theme_font_override(&"font", _font)
		control.add_theme_font_size_override(&"font_size", font_size)
	for label: Label in [_speaker_label, _text_label, _next_label] as Array[Label]:
		label.add_theme_color_override(&"font_color", Color.WHITE)
