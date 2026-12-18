extends Node
## Child of a ScrollContainer holding read-only text: scrolls it with the
## right stick, and with the d-pad / arrow keys when `dpad` is on (for panels
## where up / down have no buttons to move between). Added by UIKit.pad_scroll.
## (No class_name: loaded with load("res://scripts/ui/pad_scroll.gd").)

var dpad := false
const SPEED := 900.0   # pixels per second at full tilt


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	var sc := get_parent() as ScrollContainer
	if sc == null or not sc.is_visible_in_tree():
		return
	# only the panel the player is looking at: focus somewhere in the same window
	var f := sc.get_viewport().gui_get_focus_owner()
	var win := _window_of(sc)
	if f == null or win == null or not win.is_ancestor_of(f):
		return
	var v := Input.get_axis("aim_up", "aim_down")
	if absf(v) < 0.25:
		v = 0.0
	if dpad and v == 0.0:
		v = Input.get_axis("ui_up", "ui_down")
	if v != 0.0:
		sc.scroll_vertical = int(sc.scroll_vertical + v * SPEED * delta)


## The panel this list belongs to: its nearest scripted ancestor (the credits
## window, the update window, a game menu...), so text behind never scrolls.
func _window_of(n: Node) -> Control:
	var p := n.get_parent()
	while p:
		if p is Control and p.get_script() != null:
			return p
		p = p.get_parent()
	return null
