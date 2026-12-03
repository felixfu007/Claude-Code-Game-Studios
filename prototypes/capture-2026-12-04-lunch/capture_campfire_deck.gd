extends Node
## 午休截圖驅動②(拋棄式):正式營火畫面(story-007)與編牌組畫面(story-008)。
## 真實 CampfireScreen.tscn / DeckEditScreen.tscn;資料走 CampaignProgress 預設(預設 12 張牌組、空累積記錄)。
## 開窗存 PNG 到 out/;headless 印 HEADLESS: skip capture、不寫檔、自行 quit。

const _CAMPFIRE: String = "res://src/ui/campfire/CampfireScreen.tscn"
const _DECK: String = "res://src/ui/deck/DeckEditScreen.tscn"
const _OUT_DIR: String = "res://prototypes/capture-2026-12-04-lunch/out"
const _RESOLUTIONS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]
const _SCENARIOS: Array[String] = ["c1_campfire_start", "c3_campfire_result"]

var _headless: bool = false


func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	_run.call_deferred()


func _run() -> void:
	if not _headless:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_OUT_DIR))
	for res: Vector2i in _RESOLUTIONS:
		get_tree().root.size = res
		get_tree().root.content_scale_size = Vector2i.ZERO
		for i in 3:
			await get_tree().process_frame
		for scn: String in _SCENARIOS:
			await _capture_one(scn, res)
	print("DONE (headless=", _headless, ")")
	get_tree().quit()


func _capture_one(scn: String, res: Vector2i) -> void:
	CampaignProgress.reset_for_test()
	CampfireHintState.reset()
	var path: String = _DECK if scn.begins_with("d") else _CAMPFIRE
	var inst: Node = load(path).instantiate()
	if inst is CampfireScreen:
		(inst as CampfireScreen).ledger = CampaignAffinityLedger.new()
	get_tree().root.call_deferred("add_child", inst)
	await get_tree().process_frame
	await get_tree().process_frame
	var note: String = ""
	if inst is CampfireScreen:
		var cs: CampfireScreen = inst
		if scn != "c1_campfire_start":
			# 藍亭萱 × 麥子健、關心(index 0 = 關心,依 _on_action_pressed 參數)
			cs._on_char_pressed(0)
			cs._on_char_pressed(4)
			cs._on_action_pressed(0)
		if scn == "c3_campfire_result":
			cs._on_confirm_pressed()
		note = "step=%s" % cs._step_key()
		await get_tree().process_frame
		await get_tree().process_frame
		var rl: Label = cs._rounds
		var gr: Rect2 = rl.get_global_rect()
		var win_r: Rect2 = Rect2(Vector2.ZERO, Vector2(get_tree().root.size))
		note += " ROUNDS text='%s' rect=%s lines=%d autowrap=%s inside_window=%s" % [
			rl.text.replace("\n", "|"), gr, rl.get_line_count(), rl.autowrap_mode, win_r.encloses(gr)]
	for i in 3:
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	print("CAPTURE scn=%s res=%s window=%s %s" % [scn, res, get_tree().root.size, note])
	if _headless:
		print("HEADLESS: skip capture ", scn, " ", res)
	else:
		var img: Image = get_tree().root.get_texture().get_image()
		if img == null:
			push_error("get_image() null in windowed run: " + scn)
		else:
			var out: String = "%s/%s_%dx%d.png" % [_OUT_DIR, scn, res.x, res.y]
			img.save_png(out)
			print("SAVED ", out, " img=", img.get_size())
	inst.queue_free()
	await get_tree().process_frame
