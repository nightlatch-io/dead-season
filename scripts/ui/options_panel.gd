class_name OptionsPanel
extends Control
## Graphics, audio, controls and gameplay options. Works from the title
## screen and the pause menu; fully navigable with a gamepad.
## Graphics and display changes are only tried out on Apply: browsing a
## preset or a setting changes nothing until then (X / Apply). Leaving those
## tabs, or the screen, with changes not applied asks Apply or Discard.
## Audio, controls and gameplay settings take effect at once.

var tabs: TabContainer
var apply_btn: Button
var undo_btn: Button
var pending_label: Label
## graphics / display values chosen but not applied yet: key -> value
var pending := {}
var _staging := false            # the page being built holds staged settings
var _staged_pages: Array[int] = []
var _prev_tab := 0
var _switching := false
var _prompt: Control = null

const DISPLAY_KEYS := ["window_mode", "resolution", "vsync", "max_fps", "ui_scale"]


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
	_staging = true
	_staged_pages = [0, 1]
	_graphics(_page("Graphics"))
	_display(_page("Display"))
	_staging = false
	_audio(_page("Audio"))
	_controls(_page("Controls"))
	_gameplay(_page("Gameplay"))
	var foot := UIKit.prompt_line("{tab_prev} {tab_next} switch tab    {ui_alt} apply graphics    {ui_cancel} back", 17)
	vb.add_child(foot)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	apply_btn = UIKit.button("Apply", apply_pending, 240)
	apply_btn.name = "Apply"
	undo_btn = UIKit.button("Undo changes", discard_pending, 240)
	undo_btn.name = "Undo"
	row.add_child(apply_btn)
	row.add_child(undo_btn)
	row.add_child(UIKit.button("Back", close, 240))
	vb.add_child(row)
	pending_label = UIKit.label("", 17, UIKit.GOLD)
	pending_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(pending_label)
	_update_pending_ui()
	tabs.tab_changed.connect(_on_tab_changed)
	UIKit.focus_first(tabs.get_current_tab_control())
	UIKit.trap_focus(self)
	Settings.changed.connect(_refresh_all, CONNECT_DEFERRED)


## Back / B / Esc: with graphics changes not applied yet, ask first.
func close() -> void:
	if not pending.is_empty():
		_ask_apply(func(): _close_now())
		return
	_close_now()


func _close_now() -> void:
	Settings.save_settings()
	Audio.ui("ui_back")
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if prompt_open():
		if event.is_action_pressed("tab_next") or event.is_action_pressed("tab_prev") or event.is_action_pressed("ui_alt"):
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_alt") and not pending.is_empty():
		apply_pending()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("tab_next") or event.is_action_pressed("tab_prev"):
		var step := 1 if event.is_action_pressed("tab_next") else -1
		Audio.ui("ui_move")
		tabs.current_tab = posmod(tabs.current_tab + step, tabs.get_tab_count())
		get_viewport().set_input_as_handled()


## Leaving Graphics / Display for another tab with changes not applied:
## stay put and ask; the switch happens after Apply or Discard.
func _on_tab_changed(t: int) -> void:
	if _switching:
		return
	var from := _prev_tab
	if not pending.is_empty() and from in _staged_pages and not (t in _staged_pages):
		_switching = true
		tabs.current_tab = from
		_switching = false
		_ask_apply(func(): _go_tab(t))
		return
	_prev_tab = t
	UIKit.focus_first(tabs.get_current_tab_control())


func _go_tab(t: int) -> void:
	_switching = true
	tabs.current_tab = t
	_switching = false
	_prev_tab = t
	UIKit.focus_first(tabs.get_current_tab_control())


## Small Apply / Discard / Keep editing window over the options.
func _ask_apply(then: Callable) -> void:
	if _prompt != null and is_instance_valid(_prompt):
		return
	var ov := Control.new()
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.mouse_filter = Control.MOUSE_FILTER_STOP
	ov.name = "ApplyPrompt"
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.015, 0.01, 0.7)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.add_child(center)
	var p := UIKit.panel(Vector2(640, 0))
	center.add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	p.add_child(vb)
	vb.add_child(UIKit.heading("Apply your changes?", 32))
	vb.add_child(UIKit.label("You changed %s that %s not been applied yet." % [_count_text(), "has" if _changed_keys().size() == 1 else "have"], 20, UIKit.PAPER))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	var done := func(apply: bool) -> void:
		if apply:
			apply_pending()
		else:
			discard_pending()
		_close_prompt()
		then.call()
	var a := UIKit.button("Apply", func(): done.call(true), 180)
	a.name = "PromptApply"
	var d := UIKit.button("Discard", func(): done.call(false), 180)
	d.name = "PromptDiscard"
	var k := UIKit.button("Keep editing", _close_prompt, 200)
	k.name = "PromptKeep"
	row.add_child(a)
	row.add_child(d)
	row.add_child(k)
	vb.add_child(row)
	# left / right walk the three (wrapping); up / down stay put
	var bs: Array[Button] = [a, d, k]
	for i in bs.size():
		var b := bs[i]
		b.focus_neighbor_left = b.get_path_to(bs[posmod(i - 1, bs.size())])
		b.focus_neighbor_right = b.get_path_to(bs[(i + 1) % bs.size()])
		b.focus_neighbor_top = b.get_path_to(b)
		b.focus_neighbor_bottom = b.get_path_to(b)
	vb.add_child(UIKit.prompt_line("{ui_accept} choose    {ui_cancel} keep editing", 16))
	add_child(ov)
	_prompt = ov
	UIKit.trap_focus(ov)
	a.grab_focus.call_deferred()


func _close_prompt() -> void:
	if _prompt and is_instance_valid(_prompt):
		_prompt.queue_free()
	_prompt = null


func prompt_open() -> bool:
	return _prompt != null and is_instance_valid(_prompt)


func _input(event: InputEvent) -> void:
	# the prompt eats B (keep editing) before anything behind it sees it
	if prompt_open() and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		Audio.ui("ui_back")
		_close_prompt()
		get_viewport().set_input_as_handled()


func _changed_keys() -> Array:
	return pending.keys().filter(func(k): return k != "preset")


func _count_text() -> String:
	var n := _changed_keys().size()
	if n == 0 and pending.has("preset"):
		return "the quality preset"
	return "%d setting%s" % [n, "" if n == 1 else "s"]


# ------------------------------------------------------------------ staging

## The value shown for a setting: the one waiting to be applied, if any.
func val(key: String):
	return pending[key] if pending.has(key) else Settings.get_val(key)


func _stage(key: String, v) -> void:
	if v == Settings.get_val(key) or (typeof(v) in [TYPE_FLOAT, TYPE_INT] and typeof(Settings.get_val(key)) in [TYPE_FLOAT, TYPE_INT] and is_equal_approx(float(v), float(Settings.get_val(key)))):
		pending.erase(key)
	else:
		pending[key] = v
	# a hand-picked graphics value makes the preset "Custom"
	if key != "preset" and Settings.PRESETS["High"].has(key):
		var pr := "Custom"
		if Settings.PRESETS.has(str(Settings.get_val("preset"))):
			var same := true
			for k in Settings.PRESETS[str(Settings.get_val("preset"))]:
				if not _same(val(k), Settings.PRESETS[str(Settings.get_val("preset"))][k]):
					same = false
					break
			if same:
				pr = str(Settings.get_val("preset"))
		if pr == str(Settings.get_val("preset")):
			pending.erase("preset")
		else:
			pending["preset"] = pr
	_update_pending_ui()


func _same(a, b) -> bool:
	if typeof(a) in [TYPE_FLOAT, TYPE_INT] and typeof(b) in [TYPE_FLOAT, TYPE_INT]:
		return is_equal_approx(float(a), float(b))
	return a == b


## Picking a preset fills in its values (still waiting for Apply).
func stage_preset(name: String) -> void:
	if name == "Custom":
		if str(Settings.get_val("preset")) == "Custom":
			pending.erase("preset")
		else:
			pending["preset"] = "Custom"
	elif Settings.PRESETS.has(name):
		for k in Settings.PRESETS[name]:
			var v = Settings.PRESETS[name][k]
			if _same(v, Settings.get_val(k)):
				pending.erase(k)
			else:
				pending[k] = v
		if name == str(Settings.get_val("preset")):
			pending.erase("preset")
		else:
			pending["preset"] = name
	_refresh_all()
	_update_pending_ui()


func apply_pending() -> void:
	if pending.is_empty():
		return
	var disp := false
	for k in pending:
		Settings.data[k] = pending[k]
		if k in DISPLAY_KEYS:
			disp = true
	pending.clear()
	if disp:
		Settings.apply_display()
	Settings.changed.emit()
	Settings.save_settings()
	Audio.ui("ui_accept")
	_refresh_all()
	_update_pending_ui()


func discard_pending() -> void:
	pending.clear()
	_refresh_all()
	_update_pending_ui()


func _update_pending_ui() -> void:
	if apply_btn == null:
		return
	var any := not pending.is_empty()
	apply_btn.disabled = not any
	undo_btn.disabled = not any
	pending_label.text = ("Not applied yet: %s changed. Press Apply to use %s." % [_count_text(), "it" if _changed_keys().size() <= 1 else "them"]) if any else ""


# ------------------------------------------------------------------ rows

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


var _refreshers: Array[Callable] = []


## Sets a value: staged on the Graphics and Display pages, at once elsewhere.
func _put(staged: bool, key: String, v) -> void:
	if staged:
		_stage(key, v)
		_refresh_all()
	else:
		Settings.set_val(key, v)


func _choice(box: VBoxContainer, label: String, key: String, items: Array, note := "") -> OptSelector:
	var staged := _staging
	var cur = Settings.get_val(key)
	var as_string: bool = cur is String
	var idx_of := func() -> int:
		var v = val(key)
		return maxi(0, items.find(v)) if as_string else clampi(int(v), 0, items.size() - 1)
	var sel := OptSelector.new().setup(items, idx_of.call())
	sel.name = "Opt_" + key
	sel.value_changed.connect(func(i): _put(staged, key, items[i] if as_string else i))
	_refreshers.append(func(): if is_instance_valid(sel): sel.set_index_silent(idx_of.call()))
	_row(box, label, sel, note)
	return sel


func _toggle(box: VBoxContainer, label: String, key: String, note := "") -> void:
	var staged := _staging
	var sel := OptSelector.new().setup(["Off", "On"], 1 if bool(val(key)) else 0)
	sel.name = "Opt_" + key
	sel.value_changed.connect(func(i): _put(staged, key, i == 1))
	_refreshers.append(func(): if is_instance_valid(sel): sel.set_index_silent(1 if bool(val(key)) else 0))
	_row(box, label, sel, note)


func _slider(box: VBoxContainer, label: String, key: String, lo: float, hi: float, step: float, fmt := "%.2f", note := "") -> void:
	var staged := _staging
	var hb := HBoxContainer.new()
	var s := OptSlider.new()
	s.name = "Opt_" + key
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(val(key))
	s.custom_minimum_size = Vector2(280, 28)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := UIKit.label(fmt % s.value, 18, UIKit.GOLD)
	v.custom_minimum_size.x = 70
	v.autowrap_mode = TextServer.AUTOWRAP_OFF
	s.focus_entered.connect(func(): Audio.ui("ui_move"))
	s.value_changed.connect(func(x):
		v.text = fmt % x
		_put(staged, key, x)
		Audio.ui("ui_move"))
	_refreshers.append(func():
		if is_instance_valid(s):
			s.set_value_no_signal(float(val(key)))
			v.text = fmt % s.value)
	hb.add_child(s)
	hb.add_child(v)
	_row(box, label, hb, note)


func _refresh_all() -> void:
	for r in _refreshers:
		r.call()


func _graphics(box: VBoxContainer) -> void:
	var presets := ["Low", "Balanced", "Medium", "High", "Ultra", "Custom"]
	var cur_p := maxi(0, presets.find(str(Settings.get_val("preset"))))
	var psel := OptSelector.new().setup(presets, cur_p)
	psel.name = "Opt_preset"
	psel.value_changed.connect(func(i): stage_preset(presets[i]))
	_refreshers.append(func():
		if is_instance_valid(psel):
			psel.set_index_silent(maxi(0, presets.find(str(val("preset"))))))
	_row(box, "Quality preset", psel)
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
	_slider(box, "Ink outlines", "ink", 0.0, 1.0, 0.05)
	_slider(box, "Colour", "post_saturation", 0.2, 1.2, 0.05, "%.2f", "low = war-diary grey")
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
	_slider(box, "Narrator voice", "vol_voice", 0, 1, 0.05)
	_toggle(box, "Narration", "narration", "reads story, notes and goals aloud")
	_toggle(box, "Read menu descriptions", "narrate_menus")
	_toggle(box, "System voice for unrecorded lines", "voice_fallback")
	_toggle(box, "Subtitles", "subtitles")


func _controls(box: VBoxContainer) -> void:
	_toggle(box, "Controller vibration", "vibration")
	_toggle(box, "Aim assist (controller)", "aim_assist")
	_toggle(box, "Action bar along the bottom of the screen", "action_bar")
	_toggle(box, "Left click moves (click the ground to walk, a walker to attack, Shift + click to swing)", "click_move")
	_slider(box, "Stick dead zone", "stick_deadzone", 0.05, 0.5, 0.05)
	_toggle(box, "Invert zoom", "invert_zoom")
	var t := "[b]Xbox controller[/b]\nLeft stick move  ·  Right stick aim  ·  RT attack  ·  LT aim down sights\nA interact  ·  B dodge  ·  X reload  ·  Y backpack\nLB / RB switch weapon  ·  L3 run (toggle)  ·  R3 skip / replay narration  ·  D-pad up/down zoom  ·  D-pad left quick-use  ·  D-pad right flashlight\nMenu pause  ·  View journal\nIn menus: A select, B back, X / Y extra actions, LB / RB tabs\n\n"
	t += "[b]Keyboard and mouse[/b]\nWASD move  ·  Mouse aim  ·  LMB attack  ·  RMB aim\nE interact  ·  Space dodge  ·  R reload  ·  Tab backpack  ·  1 / 2 or wheel switch weapon\nShift run (hold) or Caps Lock (toggle)  ·  +/- zoom  ·  Q quick-use  ·  F flashlight  ·  N skip / replay narration  ·  J journal  ·  Esc pause\nF5 quicksave  ·  F9 quickload  ·  ` or F1 developer console  ·  F2 content browser  ·  F3 area editor"
	box.add_child(UIKit.rich(t))


func _gameplay(box: VBoxContainer) -> void:
	_choice(box, "Units", "units", ["US (lb, ft)", "Metric (kg, m)"], "weights and distances")
	_toggle(box, "Autosave", "autosave", "dawn, arriving home, entering a district")
	_toggle(box, "Show control hints", "show_hints")
	_toggle(box, "Photo textures", "photo_textures", "next area")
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
	# library artwork for a non-Steam shortcut (Big Picture, library grid)
	var st_note := UIKit.label("", 16, Color(0.8, 0.78, 0.7))
	st_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var st := UIKit.button("Add artwork to Steam", func(): pass, 360)
	st.pressed.connect(func():
		var msg: String = load("res://scripts/util/steam_art.gd").new().install(Input.is_key_pressed(KEY_SHIFT))
		st_note.text = msg)
	st.tooltip_text = "After adding Dead Season to Steam as a non-Steam game, this puts its cover, banner, hero image, logo and icon in your Steam library. Shift+click replaces artwork you set yourself (the old files are backed up)."
	_row(box, "Steam library artwork (non-Steam game)", st)
	box.add_child(st_note)
