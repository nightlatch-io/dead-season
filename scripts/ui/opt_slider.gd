class_name OptSlider
extends HSlider
## HSlider that also auto-repeats while a stick or d-pad is held (joypads send
## no key echo, which made sliders need one flick per step).

var _hold_dir := 0
var _hold_t := 0.0


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_entered.connect(func(): grab_focus())


func _process(delta: float) -> void:
	if not has_focus():
		_hold_dir = 0
		return
	var dir := int(Input.is_action_pressed("ui_right")) - int(Input.is_action_pressed("ui_left"))
	if dir == 0 or dir != _hold_dir:
		_hold_dir = dir
		_hold_t = 0.0
		return
	_hold_t += delta
	if _hold_t > 0.35:
		_hold_t -= 0.07
		value += step * dir
