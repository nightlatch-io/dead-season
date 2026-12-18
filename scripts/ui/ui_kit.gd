class_name UIKit
## Shared look for every menu: dark lacquered wood and tarnished gold, serif
## type, focus highlights that are obvious from the couch with a gamepad.

const GOLD := Color(0.79, 0.64, 0.36)
const GOLD_DIM := Color(0.55, 0.44, 0.26)
const INK := Color(0.055, 0.065, 0.085, 0.94)
const PAPER := Color(0.92, 0.88, 0.8)
const BLOOD := Color(0.62, 0.12, 0.08)
const MUTED := Color(0.64, 0.66, 0.7)

static var _theme: Theme
static var title_font: FontFile
static var heading_font: FontFile
static var body_font: FontFile


static func theme() -> Theme:
	if _theme:
		return _theme
	title_font = load("res://assets/fonts/title.ttf")
	heading_font = load("res://assets/fonts/heading.ttf")
	body_font = load("res://assets/fonts/body.ttf")
	var t := Theme.new()
	t.default_font = body_font
	t.default_font_size = 22
	# framed art from tools/gen_ui_art.py: outlined slate plates with brass trim
	var panel := art("panel", 34, 30, 24)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	# buttons
	var normal := art("btn", 16, 20, 10)
	var hover := art("btn_hover", 16, 20, 10)
	var focus := art("btn_focus", 20, 20, 10)
	focus.expand_margin_left = 4
	focus.expand_margin_right = 4
	focus.expand_margin_top = 4
	focus.expand_margin_bottom = 4
	var pressed := art("btn_pressed", 16, 20, 10)
	var disabled := art("btn_disabled", 16, 20, 10)
	for cls in ["Button", "OptionButton", "CheckButton", "CheckBox", "MenuButton"]:
		t.set_stylebox("normal", cls, normal)
		t.set_stylebox("hover", cls, hover)
		t.set_stylebox("pressed", cls, pressed)
		t.set_stylebox("focus", cls, focus)
		t.set_stylebox("disabled", cls, disabled)
		t.set_stylebox("hover_pressed", cls, pressed)
		t.set_color("font_color", cls, PAPER)
		t.set_color("font_hover_color", cls, Color(1, 0.92, 0.75))
		t.set_color("font_focus_color", cls, Color(1, 0.92, 0.75))
		t.set_color("font_pressed_color", cls, Color(1, 0.9, 0.8))
		t.set_color("font_disabled_color", cls, Color(0.4, 0.37, 0.32))
		t.set_font("font", cls, heading_font)
		t.set_font_size("font_size", cls, 20)
	t.set_color("font_color", "Label", PAPER)
	t.set_color("default_color", "RichTextLabel", PAPER)
	t.set_font("normal_font", "RichTextLabel", body_font)
	t.set_font("bold_font", "RichTextLabel", load("res://assets/fonts/body_bold.ttf"))
	t.set_font_size("normal_font_size", "RichTextLabel", 22)
	t.set_font_size("bold_font_size", "RichTextLabel", 22)
	# sliders
	var groove := _box(Color(0.15, 0.12, 0.1), Color(0.3, 0.24, 0.16), 1, 3)
	groove.content_margin_top = 4
	groove.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", groove)
	var gfill := _box(GOLD_DIM, GOLD_DIM, 0, 3)
	gfill.content_margin_top = 4
	gfill.content_margin_bottom = 4
	t.set_stylebox("grabber_area", "HSlider", gfill)
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(GOLD, GOLD, 0, 3))
	var sfocus := _box(Color(0, 0, 0, 0), GOLD, 2, 3)
	sfocus.draw_center = false
	t.set_stylebox("focus", "HSlider", sfocus)
	# progress bars
	t.set_stylebox("background", "ProgressBar", _box(Color(0.08, 0.06, 0.05, 0.85), Color(0.25, 0.2, 0.14), 1, 2))
	t.set_stylebox("fill", "ProgressBar", _box(GOLD_DIM, GOLD_DIM, 0, 2))
	t.set_font_size("font_size", "ProgressBar", 14)
	# tabs
	t.set_stylebox("tab_selected", "TabContainer", art("tab_on", 16, 20, 8))
	t.set_stylebox("tab_unselected", "TabContainer", art("tab_off", 16, 20, 8))
	t.set_stylebox("tab_hovered", "TabContainer", art("btn_hover", 16, 20, 8))
	t.set_stylebox("tab_focus", "TabContainer", _box(Color(0, 0, 0, 0), Color(1, 0.8, 0.45), 2, 6))
	t.set_stylebox("panel", "TabContainer", art("row", 14, 16, 12))
	t.set_constant("side_margin", "TabContainer", 6)
	t.set_font("font", "TabContainer", heading_font)
	t.set_font_size("font_size", "TabContainer", 20)
	t.set_color("font_selected_color", "TabContainer", Color(1, 0.9, 0.7))
	t.set_color("font_unselected_color", "TabContainer", MUTED)
	# line edits / text edits
	var le := _box(Color(0.05, 0.04, 0.035, 0.95), Color(0.3, 0.24, 0.16), 1, 3)
	le.content_margin_left = 10
	le.content_margin_right = 10
	le.content_margin_top = 6
	le.content_margin_bottom = 6
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", _box(Color(0.05, 0.04, 0.035, 0.95), GOLD, 2, 3))
	t.set_stylebox("normal", "TextEdit", le)
	t.set_stylebox("focus", "TextEdit", _box(Color(0.05, 0.04, 0.035, 0.95), GOLD, 2, 3))
	t.set_font("font", "TextEdit", load("res://assets/fonts/body.ttf"))
	t.set_font_size("font_size", "TextEdit", 18)
	t.set_color("font_color", "LineEdit", PAPER)
	t.set_color("font_color", "TextEdit", PAPER)
	# item lists / popups
	t.set_stylebox("panel", "PopupMenu", _box(INK, GOLD_DIM, 1, 3))
	t.set_stylebox("hover", "PopupMenu", _box(Color(0.3, 0.18, 0.1), GOLD, 1, 2))
	t.set_font("font", "PopupMenu", body_font)
	t.set_font_size("font_size", "PopupMenu", 22)
	t.set_stylebox("panel", "ItemList", _box(Color(0.05, 0.04, 0.035, 0.9), Color(0.3, 0.24, 0.16), 1, 3))
	t.set_stylebox("focus", "ItemList", _box(Color(0, 0, 0, 0), GOLD, 2, 3))
	t.set_stylebox("selected", "ItemList", _box(Color(0.3, 0.18, 0.1), GOLD_DIM, 1, 2))
	t.set_stylebox("selected_focus", "ItemList", _box(Color(0.38, 0.2, 0.1), GOLD, 1, 2))
	t.set_stylebox("cursor", "ItemList", _box(Color(0, 0, 0, 0), GOLD, 1, 2))
	t.set_stylebox("cursor_unfocused", "ItemList", _box(Color(0, 0, 0, 0), GOLD_DIM, 1, 2))
	t.set_color("font_color", "ItemList", PAPER)
	t.set_color("font_selected_color", "ItemList", Color(1, 0.92, 0.75))
	t.set_stylebox("panel", "TooltipPanel", _box(INK, GOLD_DIM, 1, 3))
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 10)
	_scroll_bars(t)
	_theme = t
	return t


## Thin ornate brass scroll bars for every list (tools/gen_ui_art.py, "scroll"):
## a narrow slot with lozenge finials and a knurled brass thumb whose length
## shows how much of the list is on screen. 14 px wide, kept clear of the
## content by ScrollContainer's separation.
static func _scroll_bars(t: Theme) -> void:
	var track := _scroll_art("scroll_track", 7, 12)
	var thumb := _scroll_art("scroll_thumb", 7, 10)
	var thumb_hi := _scroll_art("scroll_thumb_hi", 7, 10)
	for cls in ["VScrollBar"]:
		t.set_stylebox("scroll", cls, track)
		t.set_stylebox("scroll_focus", cls, track)
		t.set_stylebox("grabber", cls, thumb)
		t.set_stylebox("grabber_highlight", cls, thumb_hi)
		t.set_stylebox("grabber_pressed", cls, thumb_hi)
		var none := ImageTexture.new()
		for ic in ["increment", "increment_highlight", "increment_pressed", "decrement", "decrement_highlight", "decrement_pressed"]:
			t.set_icon(ic, cls, none)
	# horizontal bars (rare): the same brass, plainly
	t.set_stylebox("scroll", "HScrollBar", _pad(_box(Color(0.055, 0.06, 0.08, 0.9), GOLD_DIM, 1, 3), 0, 4))
	t.set_stylebox("grabber", "HScrollBar", _pad(_box(GOLD_DIM, Color(0.03, 0.03, 0.04), 1, 3), 0, 4))
	t.set_stylebox("grabber_highlight", "HScrollBar", _pad(_box(GOLD, Color(0.03, 0.03, 0.04), 1, 3), 0, 4))
	t.set_stylebox("grabber_pressed", "HScrollBar", _pad(_box(GOLD, Color(0.03, 0.03, 0.04), 1, 3), 0, 4))
	# a little air between a list and its bar, so the bar never touches the rows
	t.set_constant("scrollbar_v_separation", "ScrollContainer", 8)
	t.set_constant("scrollbar_h_separation", "ScrollContainer", 8)


static func _scroll_art(name: String, side: float, ends: float) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = load("res://assets/ui/%s.png" % name)
	s.texture_margin_left = side
	s.texture_margin_right = side
	s.texture_margin_top = ends
	s.texture_margin_bottom = ends
	s.content_margin_left = side
	s.content_margin_right = side
	s.content_margin_top = ends
	s.content_margin_bottom = ends
	# the middle repeats, so the knurl keeps its pitch on a long thumb
	s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	return s


## Keeps the controller inside a panel that sits over other UI (a menu, a
## sub-panel over the pause menu, a title-screen window): focus that walks
## out is put back on the last control inside, and when the panel closes the
## control focused before it opened gets focus back. Call from _ready (the
## panel must be in the tree). The newest trapped panel wins.
static var _traps: Array = []


static func trap_focus(root: Control) -> void:
	var vp := root.get_viewport()
	if vp == null:
		return
	_traps.append(root)
	var before: Control = vp.gui_get_focus_owner()
	var last: Array = [null]
	var on_change := func(c: Control) -> void:
		# a panel inside something being freed (the pause menu while the game
		# world is torn down on Quit to Title) no longer holds focus
		_traps = _traps.filter(func(r): return is_instance_valid(r) and r.is_inside_tree() and not r.is_queued_for_deletion() and not _dying(r, null))
		if _traps.is_empty() or _traps[-1] != root or c == null:
			return
		if root.is_ancestor_of(c):
			last[0] = c
			return
		# escaped: back to where it was inside the panel
		var back: Control = last[0]
		if back == null or not is_instance_valid(back) or back.is_queued_for_deletion() or not root.is_ancestor_of(back) or not back.is_visible_in_tree():
			back = null
			for n in root.find_children("*", "Control", true, false):
				if n is Control and n.focus_mode == Control.FOCUS_ALL and n.is_visible_in_tree() and not n.is_queued_for_deletion() and not _dying(n, root):
					back = n
					break
		if back:
			back.grab_focus.call_deferred()
	vp.gui_focus_changed.connect(on_change)
	root.tree_exiting.connect(func():
		_traps.erase(root)
		if vp.gui_focus_changed.is_connected(on_change):
			vp.gui_focus_changed.disconnect(on_change)
		# hand focus back to what had it before this panel opened
		if before and is_instance_valid(before) and before.is_inside_tree() and not before.is_queued_for_deletion() \
				and not _dying(before, null) and before.focus_mode == Control.FOCUS_ALL and before.is_visible_in_tree():
			before.grab_focus.call_deferred())


## Vertical wrap for a simple column of buttons: down from the last goes to
## the first, up from the first to the last.
static func wrap_column(buttons: Array) -> void:
	var bs: Array = buttons.filter(func(b): return b is Control and (b as Control).focus_mode == Control.FOCUS_ALL)
	if bs.size() < 2:
		return
	var first: Control = bs[0]
	var last: Control = bs[-1]
	last.focus_neighbor_bottom = last.get_path_to(first)
	first.focus_neighbor_top = first.get_path_to(last)


## "{zoom} {aim_stick} scroll" for prompt_line, worded for the device in use.
static func scroll_hint(dpad := true) -> String:
	if Settings.show_pad():
		return ("{zoom} or {aim_stick} scroll" if dpad else "{aim_stick} scroll")
	return "Wheel or arrow keys: scroll" if dpad else "Mouse wheel: scroll"


## Lets a controller scroll a read-only text box (credits, notes, changelog):
## the right stick always, and the d-pad / arrows too when `dpad` (use that
## only where up / down have nothing else to do).
static func pad_scroll(sc: ScrollContainer, dpad := false) -> void:
	var n: Node = load("res://scripts/ui/pad_scroll.gd").new()
	n.set("dpad", dpad)
	sc.add_child(n)


## A 9-slice StyleBoxTexture from assets/ui/<name>.png.
static func art(name: String, margin: float, pad_h := 16.0, pad_v := 10.0) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = load("res://assets/ui/%s.png" % name)
	s.texture_margin_left = margin
	s.texture_margin_right = margin
	s.texture_margin_top = margin
	s.texture_margin_bottom = margin
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	return s


static func _box(bg: Color, border: Color, bw: int, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	return s


static func _pad(s: StyleBoxFlat, h: float, v: float) -> StyleBoxFlat:
	s.content_margin_left = h
	s.content_margin_right = h
	s.content_margin_top = v
	s.content_margin_bottom = v
	return s


## Weights and distances in the player's units (Options > Gameplay > Units).
## The game works in kg and metres; US is the default.
static func metric() -> bool:
	return int(Settings.get_val("units", 0)) == 1


static func weight_pair(have: float, cap: float, decimals := 1) -> String:
	var k := 1.0 if metric() else 2.20462
	var f := "%%.%df / %%.0f %%s" % decimals
	return f % [have * k, cap * k, "kg" if metric() else "lb"]


static func dist(m: float) -> String:
	if metric():
		return "%d m" % int(m)
	return "%d ft" % int(round(m * 3.28084))


static func label(text: String, size := 22, color := PAPER, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font:
		l.add_theme_font_override("font", font)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func heading(text: String, size := 34) -> Label:
	theme()
	var l := label(text, size, GOLD, heading_font)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


static func button(text: String, cb: Callable, min_w := 320) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 48)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func():
		Audio.ui("ui_accept")
		cb.call())
	b.focus_entered.connect(func(): Audio.ui("ui_move"))
	b.mouse_entered.connect(func(): if not b.disabled: b.grab_focus())
	return b


static func panel(min_size := Vector2.ZERO) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme = theme()
	p.custom_minimum_size = min_size
	return p


## A centred line of control prompts, e.g. "{ui_accept} use   {ui_cancel} close":
## every {action} becomes its controller icon or keycap.
static func prompt_line(template: String, size := 18) -> RichTextLabel:
	var r := rich("[center]%s[/center]" % prompts(template, size + 10))
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_color_override("default_color", MUTED)
	r.autowrap_mode = TextServer.AUTOWRAP_OFF
	r.fit_content = true
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func prompts(template: String, px := 28) -> String:
	var re := RegEx.create_from_string("\\{([a-z_0-9]+)\\}")
	var out := template
	for m in re.search_all(template):
		out = out.replace(m.get_string(), Settings.prompt_bb(m.get_string(1), px))
	return out


static func rich(bbcode: String) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = bbcode
	r.custom_minimum_size = Vector2(200, 0)
	return r


static func bar(color: Color, max_v := 100.0, icon_name := "") -> FramedBar:
	var p := FramedBar.new()
	p.max_value = max_v
	p.color = color
	p.custom_minimum_size = Vector2(160, 18)
	if icon_name != "":
		p.icon = icon(icon_name)
	return p


## Large white icon for a resource, item or status (assets/icons/<name>.png).
static func icon(name: String) -> Texture2D:
	var p := "res://assets/icons/%s.png" % name
	return load(p) if ResourceLoader.exists(p) else null


const ICON_TINT := {
	"wood": Color(0.93, 0.7, 0.42), "firewood": Color(0.95, 0.55, 0.3), "scrap": Color(0.68, 0.78, 0.9),
	"cloth": Color(0.92, 0.88, 0.78), "parts": Color(0.78, 0.8, 0.84), "fuel": Color(0.95, 0.4, 0.32),
	"seeds": Color(0.55, 0.85, 0.45), "food": Color(0.98, 0.72, 0.35), "drink": Color(0.45, 0.75, 1.0),
	"medical": Color(1.0, 0.45, 0.45), "ammo": Color(0.95, 0.82, 0.45), "misc": Color(0.85, 0.85, 0.85),
}


static func item_tint(id: String) -> Color:
	if ICON_TINT.has(id):
		return ICON_TINT[id]
	var cat: String = Content.item(id).get("category", "misc")
	if cat == "material":
		cat = "misc"
	return ICON_TINT.get(cat, Color(0.9, 0.9, 0.9))


## An item shown as a big tinted icon with its count under or beside it.
## need > 0 shows "have/need", red when short.
static func item_chip(id: String, count: int, need := -1, icon_px := 44) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tr := TextureRect.new()
	tr.texture = icon(id)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(icon_px, icon_px)
	tr.modulate = item_tint(id)
	tr.tooltip_text = Content.item(id).get("name", id)
	box.add_child(tr)
	var txt := str(count) if need < 0 else "%d/%d" % [count, need]
	var col := PAPER if need < 0 or count >= need else Color(1.0, 0.45, 0.38)
	var l := label(txt, int(icon_px * 0.5), col, heading_font)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(l)
	return box


## A menu button led by the item's big tinted icon.
static func item_button(id: String, text: String, cb: Callable, min_w := 500) -> Button:
	var b := button(text, cb, min_w)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.icon = icon(id)
	b.add_theme_constant_override("icon_max_width", 40)
	b.add_theme_constant_override("h_separation", 14)
	var t := item_tint(id)
	for k in ["icon_normal_color", "icon_hover_color", "icon_focus_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(k, t)
	b.add_theme_color_override("icon_disabled_color", t * Color(1, 1, 1, 0.4))
	b.custom_minimum_size.y = 56
	return b


## A grid of item chips, e.g. everything in the stash.
static func item_grid(items: Dictionary, columns := 6, icon_px := 44) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 10)
	for id in items:
		g.add_child(item_chip(id, int(items[id]), -1, icon_px))
	return g


## A row of item chips for a cost: {"wood": 20, "scrap": 10} against what's in the stash.
static func cost_row(cost: Dictionary, icon_px := 40) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id in cost:
		row.add_child(item_chip(id, GameState.stash_count(id), int(cost[id]), icon_px))
	return row


static func centered_overlay(parent: Node, dim := 0.6) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.theme = theme()
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.015, 0.01, dim)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(bg)
	parent.add_child(c)
	return c


## Wires up a list of focusable controls in a column and focuses the first.
static func focus_first(container: Node) -> void:
	for c in container.find_children("*", "Control", true, false):
		# skip controls that are about to be freed (a list just rebuilt), or focus is lost
		if c is Control and c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() and not (c is Button and c.disabled) \
				and not c.is_queued_for_deletion() and not _dying(c, container):
			c.call_deferred("grab_focus")
			return


static func _dying(c: Node, stop: Node) -> bool:
	var n := c.get_parent()
	while n and n != stop:
		if n.is_queued_for_deletion():
			return true
		n = n.get_parent()
	return false


static func clear(n: Node) -> void:
	for c in n.get_children():
		c.queue_free()


static func item_line(id: String, count: int) -> String:
	var it := Content.item(id)
	var col: String = it.get("color", "#c0b090")
	return "[color=%s]■[/color]  %s  [color=#c9a45c]×%d[/color]" % [col, it.get("name", id), count]


## Read `text` aloud when the control is focused (or hovered) for a moment.
static func speak_on_focus(c: Control, text: String) -> void:
	if text == "":
		return
	c.focus_entered.connect(func(): Narrator.focus_text(text))
	c.mouse_entered.connect(func(): Narrator.focus_text(text))
