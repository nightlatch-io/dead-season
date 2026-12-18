class_name ModsPanel
extends Control
## Shows loaded mods, content problems and how to use the developer tools.


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.015, 0.01, 0.85)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var p := UIKit.panel(Vector2(1000, 0))
	center.add_child(p)
	var vb := VBoxContainer.new()
	p.add_child(vb)
	vb.add_child(UIKit.heading("Mods & Developer Tools", 36))
	var t := "[b]Mod folders[/b] (each sub-folder is a mod, loaded alphabetically):\n"
	for d in Content.mod_dirs():
		t += "  %s\n" % ProjectSettings.globalize_path(d)
	t += "\n[b]Loaded mods:[/b] %s\n" % (", ".join(Content.loaded_mods) if not Content.loaded_mods.is_empty() else "none")
	t += "[b]Content:[/b] %s\n\n" % Content._summary()
	if Content.errors.is_empty():
		t += "[color=#90c070]No content errors.[/color]\n"
	else:
		t += "[color=#e06040][b]Content errors[/b][/color]\n"
		for e in Content.errors:
			t += "[color=#e0a080]• %s[/color]\n" % e
	for w in Content.warnings:
		t += "[color=#c0b080]• %s[/color]\n" % w
	t += "\n[b]In game[/b]\n  ` or F1  developer console (type 'help')\n  F2  content browser: view, edit and save any item, weapon, survivor, building, enemy, quest or area\n  F3  area editor: place props, loot, spawns and exits, then save the area to your mod folder\n\nSee MODDING.md next to the game for the full data format."
	var r := UIKit.rich(t)
	r.custom_minimum_size = Vector2(960, 0)
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(960, 480)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.add_child(r)
	UIKit.pad_scroll(sc)   # right stick: up / down move between the buttons
	vb.add_child(sc)
	vb.add_child(UIKit.prompt_line(UIKit.scroll_hint(false) + "    {ui_cancel} back", 17))
	vb.add_child(UIKit.button("Open mods folder", func(): OS.shell_open(ProjectSettings.globalize_path("user://mods"))))
	vb.add_child(UIKit.button("Copy base content into mods/_base_copy (for reference)", func():
		var path := Content.export_base_copy()
		OS.shell_open(path)))
	vb.add_child(UIKit.button("Reload content now", func():
		Content.load_all()
		queue_free()))
	vb.add_child(UIKit.button("Back", _close))
	UIKit.wrap_column(vb.get_children().filter(func(c): return c is Button))
	UIKit.focus_first(vb)
	UIKit.trap_focus(self)


func _close() -> void:
	Audio.ui("ui_back")
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()
