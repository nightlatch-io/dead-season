class_name OptSelector
extends Button
## A couch-friendly option picker: "‹  High  ›". Left / right (d-pad, stick,
## arrows) change the value in place, A / Enter / click steps forward. No
## popup, so a controller can never get stuck inside a dropdown, and up / down
## always move to the next row.

signal value_changed(index: int)

var items: Array = []
var index := 0
var _hold_dir := 0
var _hold_t := 0.0


func setup(p_items: Array, p_index: int) -> OptSelector:
	items = p_items
	index = clampi(p_index, 0, maxi(0, items.size() - 1))
	focus_mode = Control.FOCUS_ALL
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	custom_minimum_size = Vector2(360, 48)
	_update_text()
	pressed.connect(func(): step(1))
	focus_entered.connect(func(): Audio.ui("ui_move"))
	mouse_entered.connect(func(): grab_focus())
	return self


func set_index_silent(i: int) -> void:
	index = clampi(i, 0, maxi(0, items.size() - 1))
	_update_text()


func step(dir: int) -> void:
	if items.is_empty():
		return
	index = posmod(index + dir, items.size())
	_update_text()
	Audio.ui("ui_move")
	value_changed.emit(index)


func _update_text() -> void:
	text = "‹    %s    ›" % (str(items[index]) if not items.is_empty() else "")


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left", true):
		step(-1)
		accept_event()
	elif event.is_action_pressed("ui_right", true):
		step(1)
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# click on the left third goes back, anywhere else goes forward
		step(-1 if event.position.x < size.x / 3.0 else 1)
		accept_event()
