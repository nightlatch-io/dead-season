extends Node
## A short first-day tutorial: movement, running, dodging, one scripted walker
## to fight, the bag it drops, and the pack. Runs once per new game (host only),
## can be skipped from the pause menu, and never blocks anything: if a step
## can't happen (no player, odd map) it simply moves on.

const BAG_ITEMS := {"canned_beans": 1, "bandage": 1, "cloth": 2}

var game: Node
var step := 0
var _t := 0.0
var _acc := 0.0
var _last_pos := Vector3.INF
var _zombie: Node3D
var _zombie_pos := Vector3.ZERO
var _bag: Node3D
var _panel: PanelContainer
var _title: Label
var _text: RichTextLabel
var _dots: Label

# title, line (with {glyph} placeholders filled per input device)
const STEPS := [
	["Move", "Walk around with {move}."],
	["Run", "Run with {sprint}. Running costs stamina; walk to get it back."],
	["Dodge", "Press {dodge} to dodge. It gets you out of a grab."],
	["A walker", "One got through the fence. Aim with {aim_stick}, hold {aim} to steady, and attack with {attack}."],
	["Loot", "It dropped a bag. Walk up to it and press {interact} to take what's inside."],
	["Your pack", "Open your pack with {inventory} to see what you carry."],
	["Your pack", "Close it again with {ui_cancel}. Food and supplies go into the stash when you're home."],
	["Ready", "That's the basics. The gold marker at the top shows your next task."],
]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 15
	add_child(layer)
	_panel = UIKit.panel(Vector2(760, 0))
	_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_left = -380
	_panel.offset_right = 380
	_panel.offset_bottom = -215
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	_panel.add_child(vb)
	var top := HBoxContainer.new()
	vb.add_child(top)
	_title = UIKit.label("", 28, UIKit.GOLD, UIKit.heading_font)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_dots = UIKit.label("", 18, UIKit.MUTED)
	_dots.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(_dots)
	_text = UIKit.rich("")
	_text.add_theme_font_size_override("normal_font_size", 24)
	_text.add_theme_font_size_override("bold_font_size", 24)
	vb.add_child(_text)
	_panel.modulate.a = 0.0
	_show(0)


func _glyph(key: String) -> String:
	var pad := Settings.using_pad
	var t := ""
	match key:
		"move": t = "the left stick" if pad else "W A S D"
		"aim_stick": t = "the right stick" if pad else "the mouse"
		"sprint": t = "a click of the left stick" if pad else "Shift (hold) or Caps Lock"
		_: t = Settings.prompt(key).trim_prefix("[").trim_suffix("]")
	return "[b][color=#e8c66a]%s[/color][/b]" % t


func _fill(line: String) -> String:
	for k in ["move", "aim_stick", "sprint", "dodge", "aim", "attack", "interact", "inventory", "ui_cancel"]:
		line = line.replace("{%s}" % k, _glyph(k))
	return line


func _show(i: int) -> void:
	step = i
	_t = 0.0
	_acc = 0.0
	if i >= STEPS.size():
		finish()
		return
	_title.text = STEPS[i][0]
	_dots.text = "%d / %d" % [i + 1, STEPS.size()]
	_text.text = _fill(STEPS[i][1])
	var tw := _panel.create_tween()
	_panel.modulate.a = 0.4
	tw.tween_property(_panel, "modulate:a", 1.0, 0.35)
	Audio.ui("ui_accept")
	if i == 3:
		_spawn_walker()


func _process(delta: float) -> void:
	_t += delta
	if int(_t * 4.0) != int((_t - delta) * 4.0):
		_text.text = _fill(STEPS[mini(step, STEPS.size() - 1)][1])  # glyphs follow the device in use
	var p: Node3D = game.local_player if game else null
	if p == null or not is_instance_valid(p):
		return
	var paused := get_tree().paused
	match step:
		0:
			if _last_pos != Vector3.INF and not paused:
				_acc += p.global_position.distance_to(_last_pos)
			_last_pos = p.global_position
			if _acc > 6.0:
				_next()
		1:
			if not paused and (Input.is_action_pressed("sprint_hold") or p.get("run_toggled")) and Input.get_vector("move_left", "move_right", "move_up", "move_down").length() > 0.3:
				_acc += delta
			if _acc > 1.2:
				_next()
		2:
			if not paused and Input.is_action_just_pressed("dodge"):
				_next()
		3:
			if _zombie and is_instance_valid(_zombie) and game.npcs.has(_zombie.name):
				_zombie_pos = _zombie.global_position
			elif _t > 1.0:
				_drop_bag()
				_next()
		4:
			if _bag == null or not is_instance_valid(_bag) or bool(_bag.get("used")):
				_next()
		5:
			if game.open_menu is InventoryMenu:
				_next()
		6:
			if game.open_menu == null:
				_next()
		7:
			if _t > 6.0:
				_next()


func _next() -> void:
	_show(step + 1)


func _spawn_walker() -> void:
	var p: Node3D = game.local_player
	var away: Vector3 = p.global_position - game.homestead_center()
	away.y = 0
	away = away.normalized() if away.length() > 0.5 else Vector3.FORWARD
	var pos: Vector3 = p.global_position + away * 9.0
	var nav_map = game.builder.nav.get_navigation_map() if game.builder and game.builder.nav else null
	if nav_map:
		pos = NavigationServer3D.map_get_closest_point(nav_map, pos)
	pos.y = 0.1
	_zombie = game.spawn_zombie("walker", pos)
	if _zombie == null:
		return
	_zombie_pos = pos
	# its pockets are scripted: no random loot on top of the tutorial bag
	_zombie.def = _zombie.def.duplicate()
	_zombie.def["loot_chance"] = 0.0
	Narrator.say("One of them got through the fence. Deal with it.", true)


func _drop_bag() -> void:
	if _zombie_pos == Vector3.ZERO:
		_zombie_pos = game.local_player.global_position + Vector3(1.5, 0, 0)
	game._drop_bag(_zombie_pos, BAG_ITEMS.duplicate())
	var newest = null
	for id in game.builder.interactables.keys():
		if str(id).begins_with("drop_"):
			newest = game.builder.interactables[id]
	_bag = newest


func finish() -> void:
	GameState.flags["tutorial_done"] = true
	var tw := _panel.create_tween()
	tw.tween_property(_panel, "modulate:a", 0.0, 0.5)
	tw.tween_callback(queue_free)
	set_process(false)
