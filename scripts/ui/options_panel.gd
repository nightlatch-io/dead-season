class_name OptionsPanel
extends Control
## Graphics, audio, controls and gameplay options. Works from the title
## screen and the pause menu; fully navigable with a gamepad.

var tabs: TabContainer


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
	var p := UIKit.panel(Vector2(1100, 0))
	center.add_child(p)
	var vb := VBoxContainer.new()
	p.add_child(vb)
	vb.add_child(UIKit.heading("Options", 38))
	tabs = TabContainer.new()
	tabs.custom_minimum_size = Vector2(1060, 600)
	tabs.tab_focus_mode = Control.FOCUS_NONE
	vb.add_child(tabs)
	_graphics(_page("Graphics"))
	_display(_page("Display"))
	_audio(_page("Audio"))
	_controls(_page("Controls"))
	_gameplay(_page("Gameplay"))
	var foot := UIKit.label("%s / %s switch tab    %s back (settings are saved)" % [Settings.prompt("tab_prev"), Settings.prompt("tab_next"), Settings.prompt("ui_cancel")], 16, UIKit.MUTED)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(foot)
	vb.add_child(UIKit.button("Back", close))
	UIKit.focus_first(tabs.get_current_tab_control())


func close() -> void:
	Settings.save_settings()
	Audio.ui("ui_back")
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("tab_next") or event.is_action_pressed("tab_prev"):
		var step := 1 if event.is_action_pressed("tab_next") else -1
		tabs.current_tab = posmod(tabs.current_tab + step, tabs.get_tab_count())
		Audio.ui("ui_move")
		UIKit.focus_first(tabs.get_current_tab_control())
		get_viewport().set_input_as_handled()


func _page(title: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = title
	sc.follow_focus = true
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(vb)
	return vb


func _row(box: VBoxContainer, label: String, ctrl: Control, note := "") -> void:
	var hb := HBoxContainer.new()
	var l := UIKit.label(label, 20)
	l.custom_minimum_size = Vector2(380, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	hb.add_child(l)
	ctrl.custom_minimum_size.x = max(ctrl.custom_minimum_size.x, 360)
	hb.add_child(ctrl)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ctrl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if note != "":
		var n := UIKit.label(note, 15, UIKit.MUTED)
		n.custom_minimum_size.x = 220
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(n)
	hb.add_theme_constant_override("separation", 16)
	box.add_child(hb)


func _choice(box: VBoxContainer, label: String, key: String, items: Array, note := "") -> OptionButton:
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_ALL
	for i in items.size():
		ob.add_item(str(items[i]), i)
	var cur = Settings.get_val(key)
	if cur is String:
		ob.select(maxi(0, items.find(cur)))
	else:
		ob.select(clampi(int(cur), 0, items.size() - 1))
	ob.item_selected.connect(func(i):
		Settings.set_val(key, items[i] if cur is String else i)
		Settings.data["preset"] = "Custom" if key != "preset" else Settings.data["preset"]
		Audio.ui("ui_accept"))
	ob.focus_entered.connect(func(): Audio.ui("ui_move"))
	_row(box, label, ob, note)
	return ob


func _toggle(box: VBoxContainer, label: String, key: String, note := "") -> void:
	var cb := CheckButton.new()
	cb.button_pressed = bool(Settings.get_val(key))
	cb.text = "On" if cb.button_pressed else "Off"
	cb.focus_mode = Control.FOCUS_ALL
	cb.toggled.connect(func(v):
		cb.text = "On" if v else "Off"
		Settings.set_val(key, v)
		Settings.data["preset"] = "Custom"
		Audio.ui("ui_accept"))
	cb.focus_entered.connect(func(): Audio.ui("ui_move"))
	_row(box, label, cb, note)


func _slider(box: VBoxContainer, label: String, key: String, lo: float, hi: float, step: float, fmt := "%.2f", note := "") -> void:
	var hb := HBoxContainer.new()
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(Settings.get_val(key))
	s.custom_minimum_size = Vector2(280, 28)
	s.focus_mode = Control.FOCUS_ALL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := UIKit.label(fmt % s.value, 18, UIKit.GOLD)
	v.custom_minimum_size.x = 70
	s.value_changed.connect(func(x):
		v.text = fmt % x
		Settings.set_val(key, x)
		if key.begins_with("vol_"):
			Audio.ui("ui_move"))
	hb.add_child(s)
	hb.add_child(v)
	_row(box, label, hb, note)


func _graphics(box: VBoxContainer) -> void:
	var presets := ["Low", "Medium", "High", "Ultra"]
	var pb := HBoxContainer.new()
	for p in presets:
		var apply := func():
			Settings.apply_preset(p)
			_rebuild(0)
		var b := UIKit.button(p, apply, 150)
		pb.add_child(b)
	_row(box, "Quality preset (now: %s)" % Settings.get_val("preset"), pb)
	_slider(box, "Render scale", "render_scale", 0.5, 2.0, 0.05, "%.2fx")
	_choice(box, "Upscaler", "upscaler", ["Bilinear", "AMD FSR 1.0", "AMD FSR 2.2"], "used when render scale < 1")
	_choice(box, "MSAA (3D)", "msaa", ["Off", "2x", "4x", "8x"])
	_choice(box, "Screen-space AA", "screen_aa", ["Off", "FXAA", "SMAA"])
	_toggle(box, "Temporal AA (TAA)", "taa")
	_choice(box, "Shadow quality", "shadows", ["Off", "Low", "Medium", "High", "Ultra"])
	_toggle(box, "Ambient occlusion (SSAO)", "ssao")
	_toggle(box, "Indirect light (SSIL)", "ssil")
	_toggle(box, "Reflections (SSR)", "ssr", "wet roads and puddles")
	_toggle(box, "Global illumination (SDFGI)", "sdfgi", "expensive")
	_toggle(box, "Volumetric fog", "volumetric_fog")
	_toggle(box, "Bloom / glow", "glow")
	_toggle(box, "Depth of field", "dof")
	_choice(box, "Painterly filter", "painterly", ["Off", "Subtle", "Oil paint"], "brush-stroke post effect")
	_slider(box, "Film grain", "film_grain", 0.0, 1.0, 0.05)
	_slider(box, "Vignette", "vignette", 0.0, 1.0, 0.05)
	_slider(box, "Foliage and clutter density", "foliage", 0.2, 1.5, 0.1, "%.1fx", "next area")
	_slider(box, "Detail LOD threshold", "lod", 0.25, 4.0, 0.25, "%.2f", "lower = more detail")
	_slider(box, "Particle density", "particles", 0.2, 1.0, 0.1, "%.1fx")
	_slider(box, "Brightness", "brightness", 0.6, 1.5, 0.05)
	_slider(box, "Contrast", "contrast", 0.7, 1.5, 0.05)
	_slider(box, "Saturation", "saturation", 0.3, 1.5, 0.05)
	_slider(box, "Exposure", "gamma", 0.6, 1.6, 0.05)
	_slider(box, "Camera field of view", "fov", 25, 60, 1, "%d°")
	_toggle(box, "Camera shake", "camera_shake")


func _rebuild(tab: int) -> void:
	var cur := tabs.current_tab
	for c in tabs.get_children():
		c.queue_free()
	await get_tree().process_frame
	_graphics(_page("Graphics"))
	_display(_page("Display"))
	_audio(_page("Audio"))
	_controls(_page("Controls"))
	_gameplay(_page("Gameplay"))
	tabs.current_tab = cur
	UIKit.focus_first(tabs.get_current_tab_control())


func _display(box: VBoxContainer) -> void:
	_choice(box, "Window mode", "window_mode", ["Windowed", "Borderless fullscreen", "Exclusive fullscreen"])
	_choice(box, "Resolution (windowed)", "resolution", Array(Settings.resolutions()))
	_choice(box, "V-Sync", "vsync", ["Off", "On", "Adaptive", "Mailbox"])
	_choice(box, "Frame rate cap", "max_fps", ["Unlimited", "30", "60", "120", "144", "165", "240"])
	_slider(box, "Interface scale", "ui_scale", 0.75, 1.5, 0.05, "%.2fx")


func _audio(box: VBoxContainer) -> void:
	_slider(box, "Master volume", "vol_master", 0, 1, 0.05, "%.2f")
	_slider(box, "Music", "vol_music", 0, 1, 0.05)
	_slider(box, "Effects", "vol_sfx", 0, 1, 0.05)
	_slider(box, "Interface", "vol_ui", 0, 1, 0.05)
	box.add_child(UIKit.label("Music: 'Overture of the Dead Season' (title), 'Hearth and Hollow' (homestead guitar), 'Empty Streets', 'The Long Dark'. Placeholder score, procedurally synthesized.", 16, UIKit.MUTED))


func _controls(box: VBoxContainer) -> void:
	_toggle(box, "Controller vibration", "vibration")
	_toggle(box, "Aim assist (controller)", "aim_assist")
	_slider(box, "Stick dead zone", "stick_deadzone", 0.05, 0.5, 0.05)
	_toggle(box, "Invert zoom", "invert_zoom")
	var t := "[b]Xbox controller[/b]\nLeft stick move  ·  Right stick aim  ·  RT attack  ·  LT aim down sights\nA interact  ·  B dodge  ·  X reload  ·  Y backpack\nLB / RB switch weapon  ·  L3 sprint  ·  D-pad up/down zoom  ·  D-pad left quick-use  ·  D-pad right flashlight\nMenu pause  ·  View journal\nIn menus: A select, B back, X / Y extra actions, LB / RB tabs\n\n"
	t += "[b]Keyboard and mouse[/b]\nWASD move  ·  Mouse aim  ·  LMB attack  ·  RMB aim\nE interact  ·  Space dodge  ·  R reload  ·  Tab backpack  ·  1 / 2 or wheel switch weapon\nShift sprint  ·  +/- zoom  ·  Q quick-use  ·  F flashlight  ·  J journal  ·  Esc pause\nF5 quicksave  ·  F9 quickload  ·  ` or F1 developer console  ·  F2 content browser  ·  F3 area editor"
	box.add_child(UIKit.rich(t))


func _gameplay(box: VBoxContainer) -> void:
	_toggle(box, "Autosave", "autosave", "dawn, arriving home, entering a district")
	_toggle(box, "Show control hints", "show_hints")
	var le := LineEdit.new()
	le.text = str(Settings.get_val("player_name", ""))
	le.max_length = 24
	le.custom_minimum_size = Vector2(360, 40)
	le.text_changed.connect(func(t): Settings.data["player_name"] = t)
	_row(box, "Name in co-op", le)
	var b := UIKit.button("Open save folder", SaveSystem.open_folder, 360)
	_row(box, "Saves (same files work on Linux and Windows)", b)
	var m := UIKit.button("Open mods folder", func(): OS.shell_open(ProjectSettings.globalize_path("user://mods")), 360)
	_row(box, "Mods (loaded at start, or 'reload' in the console)", m)
