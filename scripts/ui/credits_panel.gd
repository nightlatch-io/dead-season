class_name CreditsPanel
extends Control
## Shows CREDITS.md: every third-party asset and its license, with attribution.


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.03, 0.88)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var p := UIKit.panel(Vector2(1100, 760))
	center.add_child(p)
	var vb := VBoxContainer.new()
	p.add_child(vb)
	vb.add_child(UIKit.heading("Credits", 36))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(1040, 600)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	var txt := ""
	var f := FileAccess.open("res://CREDITS.md", FileAccess.READ)
	if f:
		for line in f.get_as_text().split("\n"):
			if line.begins_with("## "):
				txt += "\n[color=#e8c07a][b]%s[/b][/color]\n" % line.substr(3)
			elif line.begins_with("# "):
				continue
			else:
				txt += line.replace("`", "") + "\n"
	var r := UIKit.rich(txt)
	r.custom_minimum_size = Vector2(1000, 0)
	r.add_theme_font_size_override("normal_font_size", 19)
	r.add_theme_font_size_override("bold_font_size", 22)
	r.mouse_filter = Control.MOUSE_FILTER_PASS   # the wheel scrolls the box under it
	sc.add_child(r)
	# the controller scrolls with the d-pad or right stick: Back is the only button
	UIKit.pad_scroll(sc, true)
	vb.add_child(UIKit.prompt_line(UIKit.scroll_hint() + "    {ui_cancel} back", 17))
	var close := UIKit.button("Back", _close, 300)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(close)
	close.grab_focus.call_deferred()
	UIKit.trap_focus(self)


func _close() -> void:
	Audio.ui("ui_back")
	queue_free()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()
