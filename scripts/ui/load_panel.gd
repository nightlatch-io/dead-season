class_name LoadPanel
extends Control
## Lists save slots (autosaves, quicksave, manual slots).

var list: VBoxContainer
var focused_slot := ""


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.015, 0.01, 0.85)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var p := UIKit.panel(Vector2(900, 0))
	center.add_child(p)
	var vb := VBoxContainer.new()
	p.add_child(vb)
	vb.add_child(UIKit.heading("Load Game", 38))
	list = VBoxContainer.new()
	vb.add_child(list)
	var foot := UIKit.label("%s load    %s delete    %s back" % [Settings.prompt("ui_accept"), Settings.prompt("ui_alt"), Settings.prompt("ui_cancel")], 16, UIKit.MUTED)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(foot)
	vb.add_child(UIKit.button("Open save folder", SaveSystem.open_folder))
	vb.add_child(UIKit.button("Back", _close))
	_fill()


func _fill() -> void:
	UIKit.clear(list)
	var any := false
	for slot in SaveSystem.all_slots():
		var m := SaveSystem.read_meta(slot)
		if m.is_empty():
			continue
		any = true
		var pt := int(float(m.get("play_time", 0)) / 60.0)
		var txt := "%s  -  Day %s, %s %s  -  %s at %s  -  %d survivors  -  %dh %02dm played  -  %s" % [SaveSystem.slot_label(slot), m.get("day", "?"), m.get("season", ""),
			m.get("clock", ""), m.get("survivor", ""), m.get("area", ""), int(m.get("survivors", 0)), pt / 60, pt % 60, str(m.get("date", "")).replace("T", " ")]
		var b := UIKit.button(txt, func(): _load(slot), 860)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 16)
		b.focus_entered.connect(func(): focused_slot = slot)
		list.add_child(b)
	if not any:
		list.add_child(UIKit.label("No saves yet.", 20))
	UIKit.focus_first(list)


func _load(slot: String) -> void:
	get_tree().paused = false
	get_tree().get_first_node_in_group("main").load_and_start(slot)


func _close() -> void:
	Audio.ui("ui_back")
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_alt") and focused_slot != "":
		SaveSystem.delete_slot(focused_slot)
		focused_slot = ""
		_fill()
		get_viewport().set_input_as_handled()
