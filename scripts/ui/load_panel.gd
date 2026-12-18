class_name LoadPanel
extends Control
## Lists save slots (autosaves, quicksave, manual slots).

var list: VBoxContainer
var focused_slot := ""
var _scroll: ScrollContainer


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
	# a long list scrolls (with the brass bar showing how many there are)
	var sc := ScrollContainer.new()
	sc.name = "SaveList"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	sc.custom_minimum_size = Vector2(880, 0)
	vb.add_child(sc)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	_scroll = sc
	var foot := UIKit.prompt_line("{ui_accept} load    {ui_alt} delete    {ui_cancel} back", 17)
	vb.add_child(foot)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.add_child(UIKit.button("Open save folder", SaveSystem.open_folder))
	row.add_child(UIKit.button("Back", _close, 240))
	vb.add_child(row)
	_fill()
	UIKit.trap_focus(self)


func _fill(focus_index := 0) -> void:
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
		b.set_meta("slot", slot)
		b.set_meta("label", txt)
		b.focus_entered.connect(func():
			focused_slot = slot
			_disarm())
		b.focus_exited.connect(func():
			if focused_slot == slot:
				focused_slot = ""
			_disarm())
		list.add_child(b)
	if not any:
		list.add_child(UIKit.label("No saves yet.", 20))
	# at most ~9 rows tall; more scroll
	var rows := 0
	for c in list.get_children():
		if not c.is_queued_for_deletion():
			rows += 1
	_scroll.custom_minimum_size.y = clampi(rows, 1, 9) * 56
	# focus the same place in the list (after a delete: the next save down)
	var live: Array = list.get_children().filter(func(c): return c is Button and not c.is_queued_for_deletion())
	if not live.is_empty():
		live[clampi(focus_index, 0, live.size() - 1)].grab_focus.call_deferred()
	else:
		UIKit.focus_first(self)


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
		var f := get_viewport().gui_get_focus_owner()
		var live: Array = list.get_children().filter(func(c): return c is Button and not c.is_queued_for_deletion())
		if f == null or not live.has(f):
			return
		get_viewport().set_input_as_handled()
		var slot: String = f.get_meta("slot", "")
		if _armed != slot:
			# first press asks, the second deletes
			_disarm()
			_armed = slot
			f.text = "Delete %s? Press %s again to delete it." % [SaveSystem.slot_label(slot), Settings.prompt("ui_alt").trim_prefix("[").trim_suffix("]")]
			Audio.ui("ui_move")
			return
		var at := live.find(f)
		SaveSystem.delete_slot(slot)
		focused_slot = ""
		_armed = ""
		_fill(at)


var _armed := ""


func _disarm() -> void:
	if _armed == "":
		return
	_armed = ""
	for c in list.get_children():
		if c is Button and c.has_meta("label"):
			c.text = c.get_meta("label")
