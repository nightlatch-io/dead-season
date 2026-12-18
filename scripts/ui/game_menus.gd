class_name GameMenu
extends Control
## Base for every in-game overlay menu: dims the world, centers a panel,
## closes on B / Esc, switches tabs with LB / RB.

var game: Node
var panel: PanelContainer
var body: VBoxContainer
var tabs: TabContainer
var _built := false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.015, 0.01, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	panel = UIKit.panel(min_size())
	center.add_child(panel)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	panel.add_child(body)
	build()
	_built = true
	UIKit.focus_first(body)
	UIKit.trap_focus(self)
	_ensure_focus.call_deferred()


## A controller player must always have something focused inside the menu on
## top (an empty tab must not leave focus nowhere, or on what's behind).
func _ensure_focus() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var f := get_viewport().gui_get_focus_owner()
	if f == null or not is_ancestor_of(f):
		for c in body.find_children("*", "Control", true, false):
			if c is Control and c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() and not (c is Button and c.disabled):
				c.grab_focus()
				return
		# only disabled buttons: still land on one, so its text can be read
		# and the d-pad has somewhere to start
		for c in body.find_children("*", "Control", true, false):
			if c is Control and c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree():
				c.grab_focus()
				return


func min_size() -> Vector2:
	return Vector2(760, 0)


func build() -> void:
	pass


func close() -> void:
	Audio.ui("ui_back")
	Narrator.stop()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause") and not (self is PauseMenu):
		close()
		get_viewport().set_input_as_handled()
	elif tabs and event.is_action_pressed("tab_next"):
		tabs.current_tab = (tabs.current_tab + 1) % tabs.get_tab_count()
		Audio.ui("ui_move")
		_after_tab()
		get_viewport().set_input_as_handled()
	elif tabs and event.is_action_pressed("tab_prev"):
		tabs.current_tab = posmod(tabs.current_tab - 1, tabs.get_tab_count())
		Audio.ui("ui_move")
		_after_tab()
		get_viewport().set_input_as_handled()


func _after_tab() -> void:
	UIKit.focus_first(tabs.get_current_tab_control())
	_ensure_focus.call_deferred()


func make_tabs() -> TabContainer:
	tabs = TabContainer.new()
	tabs.custom_minimum_size = Vector2(0, 520)
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.tab_focus_mode = Control.FOCUS_NONE
	body.add_child(tabs)
	return tabs


func tab_page(title: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = title
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	tabs.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(vb)
	return vb


## text uses {action} placeholders, shown as controller icons or keycaps.
func footer(text: String) -> void:
	body.add_child(UIKit.prompt_line(text, 17))


func me() -> Player:
	return game.local_player if game else null
