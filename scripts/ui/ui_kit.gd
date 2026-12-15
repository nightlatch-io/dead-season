class_name UIKit
## Shared look for every menu: dark lacquered wood and tarnished gold, serif
## type, focus highlights that are obvious from the couch with a gamepad.

const GOLD := Color(0.79, 0.64, 0.36)
const GOLD_DIM := Color(0.55, 0.44, 0.26)
const INK := Color(0.07, 0.055, 0.045, 0.94)
const PAPER := Color(0.86, 0.8, 0.68)
const BLOOD := Color(0.62, 0.12, 0.08)
const MUTED := Color(0.62, 0.58, 0.5)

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
	var panel := _box(INK, GOLD_DIM, 2, 6)
	panel.content_margin_left = 18
	panel.content_margin_right = 18
	panel.content_margin_top = 14
	panel.content_margin_bottom = 14
	panel.shadow_color = Color(0, 0, 0, 0.6)
	panel.shadow_size = 14
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	# buttons
	var normal := _box(Color(0.12, 0.09, 0.07, 0.9), Color(0.3, 0.24, 0.16), 1, 3)
	var hover := _box(Color(0.22, 0.15, 0.09, 0.95), GOLD, 2, 3)
	var focus := _box(Color(0.28, 0.18, 0.1, 0.95), GOLD, 3, 3)
	focus.draw_center = false
	var pressed := _box(Color(0.35, 0.12, 0.08, 0.95), GOLD, 2, 3)
	var disabled := _box(Color(0.08, 0.07, 0.06, 0.7), Color(0.2, 0.18, 0.15), 1, 3)
	for k in [normal, hover, pressed, disabled]:
		k.content_margin_left = 16
		k.content_margin_right = 16
		k.content_margin_top = 8
		k.content_margin_bottom = 8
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
	t.set_stylebox("tab_selected", "TabContainer", _pad(_box(Color(0.25, 0.16, 0.09, 0.95), GOLD, 2, 3), 16, 6))
	t.set_stylebox("tab_unselected", "TabContainer", _pad(_box(Color(0.1, 0.08, 0.06, 0.9), Color(0.25, 0.2, 0.14), 1, 3), 16, 6))
	t.set_stylebox("tab_hovered", "TabContainer", _pad(_box(Color(0.18, 0.12, 0.08, 0.95), GOLD_DIM, 1, 3), 16, 6))
	t.set_stylebox("tab_focus", "TabContainer", _box(Color(0, 0, 0, 0), GOLD, 2, 3))
	t.set_stylebox("panel", "TabContainer", _pad(_box(Color(0.06, 0.05, 0.04, 0.9), GOLD_DIM, 1, 4), 14, 10))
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
	var sc := _box(Color(0.1, 0.08, 0.06, 0.6), Color(0, 0, 0, 0), 0, 2)
	t.set_stylebox("scroll", "VScrollBar", sc)
	t.set_stylebox("grabber", "VScrollBar", _box(GOLD_DIM, GOLD_DIM, 0, 2))
	t.set_stylebox("grabber_highlight", "VScrollBar", _box(GOLD, GOLD, 0, 2))
	_theme = t
	return t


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


static func rich(bbcode: String) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = bbcode
	r.custom_minimum_size = Vector2(200, 0)
	return r


static func bar(color: Color, max_v := 100.0) -> ProgressBar:
	var p := ProgressBar.new()
	p.max_value = max_v
	p.show_percentage = false
	p.custom_minimum_size = Vector2(160, 14)
	var fill := _box(color, color.lightened(0.2), 0, 2)
	p.add_theme_stylebox_override("fill", fill)
	return p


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
		if c is Control and c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() and not (c is Button and c.disabled):
			c.call_deferred("grab_focus")
			return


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
