extends Node
## The first-day tutorial. Teaches one thing at a time and waits for the player
## to actually do it: moving and looking, the camera, running, walking to a
## spot, searching a crate, the pack (use an item, the weapons tab, equipping),
## swapping weapons, swinging and dodging. Only then does a single walker show
## up, far out by the fence, with a warning first so there is time to react.
##
## The day clock is stopped while it runs; menus and pause still work. It runs
## once per new game (host, solo), can be skipped from the pause menu, and never
## blocks anything: if a step can't happen it simply moves on.

const CRATE_ITEMS := {"bottled_water": 1, "canned_beans": 1, "bandage": 2}
const GIFT_WEAPONS := ["baseball_bat", "lead_pipe", "kitchen_knife", "machete"]
const BAG_ITEMS := {"canned_beans": 1, "bandage": 1, "cloth": 2}
const READ_TIME := 3.5    # a step can't finish before there was time to read it
const DONE_TIME := 1.8    # the "done" tick stays up this long before the next step
const WARN_TIME := 5.0    # seconds between "something's moving" and the walker showing up

var game: Node
var step := 0
var _t := 0.0
var _acc := 0.0
var _last_pos := Vector3.INF
var _swings0 := -1
var _done := false
var _done_t := 0.0
var _mouse_moved := 0.0
var _panel: PanelContainer
var _skip: RichTextLabel
var _section: Label
var _title: Label
var _text: RichTextLabel
var _dots: Label
var _marker: Node3D
var _marker_pos := Vector3.INF
var _crate: Node3D
var _gift := ""
var _equipped_at_start := -1
var _pack_count := -1
var _zombie: Node3D
var _zombie_pos := Vector3.ZERO
var _bag: Node3D

# [section, title, text]. {action} becomes the controller button icon or key.
const STEPS := [
	["Getting around", "Move", "Walk around with {move}. Take your time.", "Walk around with {move}, or click the ground to walk there (hold the button to keep walking). Take your time."],
	["Getting around", "Look around", "Aim with {aim_stick}. Your survivor faces wherever you aim."],
	["Getting around", "The camera", "Zoom the camera in and out with {zoom_in} and {zoom_out}."],
	["Getting around", "Run", "Run with {sprint}. Running uses stamina (the teal bar); walk and it refills."],
	["Exploring", "Go and look", "See the light by the field? Walk over to it."],
	["Exploring", "Search", "There's an old crate here. Stand next to it and press {interact} to search it, then take what's inside with {ui_accept} ({ui_alt} takes everything)."],
	["Your pack", "Open your pack", "Everything you find goes into your pack. Open it with {inventory}."],
	["Your pack", "Use something", "Pick the water, food or a bandage and press {ui_accept} to use it. Watch your health and needs at the top left."],
	["Your pack", "Weapons", "Switch to the Weapons tab with {tab_next}."],
	["Your pack", "Equip", "The crate had a weapon. Pick it and press {ui_accept} to hold it."],
	["Your pack", "Close the pack", "Close your pack with {ui_cancel}. Back home, the stash takes what you carry."],
	["Fighting", "Swap weapons", "You can also swap weapons without the pack: {weapon_prev} and {weapon_next}."],
	["Fighting", "Swing", "Attack with {attack}. Swing a few times to get the feel.", "Hold Shift and click to swing where you stand. Swing a few times to get the feel. (Clicking a walker walks up to it and attacks.)"],
	["Fighting", "Dodge", "Dodge with {dodge}. It gets you out of a grab, too."],
	["Fighting", "Listen", "Something is moving out by the fence. Turn toward the marker and get ready."],
	["Fighting", "A walker", "Walkers are slow but hit hard. Let it come, aim with {aim_stick} and attack with {attack}. If it grabs you, {dodge}.", "Walkers are slow but hit hard. Let it come, then click it to attack (hold to keep swinging). If it grabs you, {dodge}."],
	["Fighting", "Loot", "It dropped a bag. Walk up to it and press {interact}."],
	["Ready", "That's the basics", "The gold marker at the top shows your next task. {journal} opens your journal, {pause} pauses. Press {interact} to start playing."],
]
const S_MOVE := 0
const S_LOOK := 1
const S_ZOOM := 2
const S_RUN := 3
const S_GOTO := 4
const S_SEARCH := 5
const S_PACK := 6
const S_USE := 7
const S_WTAB := 8
const S_EQUIP := 9
const S_CLOSE := 10
const S_SWAP := 11
const S_SWING := 12
const S_DODGE := 13
const S_LISTEN := 14
const S_WALKER := 15
const S_LOOT := 16
const S_END := 17


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 21   # above menus: the steps inside the pack must stay readable
	add_child(layer)
	# left side, under the portrait and bars: clear of the survivor in the
	# middle of the screen, the compass and the action bar
	_panel = UIKit.panel(Vector2(470, 0))
	_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_END
	_panel.grow_vertical = Control.GROW_DIRECTION_END
	_panel.offset_left = 20
	_panel.offset_right = 490
	_panel.offset_top = 150
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	_panel.add_child(vb)
	var top := HBoxContainer.new()
	vb.add_child(top)
	_section = UIKit.label("", 17, UIKit.MUTED)
	_section.autowrap_mode = TextServer.AUTOWRAP_OFF
	_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_section)
	_dots = UIKit.label("", 17, UIKit.MUTED)
	_dots.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(_dots)
	_title = UIKit.label("", 30, UIKit.GOLD, UIKit.heading_font)
	vb.add_child(_title)
	_text = UIKit.rich("")
	_text.fit_content = true
	_text.add_theme_font_size_override("normal_font_size", 24)
	_text.add_theme_font_size_override("bold_font_size", 24)
	vb.add_child(_text)
	# make skipping obvious (it lives in the game menu)
	_skip = UIKit.rich("")
	_skip.fit_content = true
	_skip.add_theme_font_size_override("normal_font_size", 17)
	_skip.add_theme_color_override("default_color", UIKit.MUTED)
	vb.add_child(_skip)
	_panel.modulate.a = 0.0
	# the day doesn't move on while you learn
	GameState.clock_frozen = true
	_show(0)


func _fill(line: String) -> String:
	return UIKit.prompts(line, 34)


## Steps can have a fourth text for mouse players with click-to-move on.
func _line(i: int) -> String:
	var st: Array = STEPS[i]
	if st.size() > 3 and not Settings.show_pad() and bool(Settings.get_val("click_move", true)):
		return st[3]
	return st[2]


func _show(i: int) -> void:
	step = i
	_t = 0.0
	_acc = 0.0
	_done = false
	_done_t = 0.0
	_mouse_moved = 0.0
	_swings0 = -1
	if i >= STEPS.size():
		finish()
		return
	_section.text = STEPS[i][0].to_upper()
	_title.text = STEPS[i][1]
	_dots.text = "%d / %d" % [i + 1, STEPS.size()]
	_text.text = _fill(_line(i))
	_skip.text = UIKit.prompts("Already know how to play? {pause} then Skip Tutorial.", 26)
	var tw := _panel.create_tween()
	_panel.modulate.a = 0.3
	tw.tween_property(_panel, "modulate:a", 1.0, 0.4)
	match i:
		S_GOTO:
			_place_marker()
		S_SEARCH:
			_spawn_crate()
		S_EQUIP:
			if _gift == "":
				_complete()  # nothing new to equip
		S_SWAP:
			if _weapons().size() < 2:
				_complete()
		S_LISTEN:
			_place_marker(WALKER_SPOT)
			Narrator.say("Something's out there. By the fence.", true)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_moved += event.relative.length()


func _player() -> Node3D:
	var p: Node3D = game.local_player if game else null
	return p if p and is_instance_valid(p) else null


func _weapons() -> Array:
	var p := _player()
	return p.state().get("weapons", []) if p else []


func _pack_total() -> int:
	var p := _player()
	var n := 0
	if p:
		for v in p.state().get("pack", {}).values():
			n += int(v)
	return n


func _process(delta: float) -> void:
	_t += delta
	# drawn above menus so pack steps stay readable, but out of the way of
	# the big ones (game menu, options, map...) the tutorial doesn't talk about
	var om = game.get("open_menu") if game else null
	var menu_up: bool = om != null and is_instance_valid(om)
	_panel.visible = not menu_up or om is InventoryMenu or str(om.get_script().resource_path).ends_with("loot_menu.gd")
	# slimmer beside a pack or loot window so the two never overlap
	var w := 370.0 if menu_up else 470.0
	if _panel.custom_minimum_size.x != w:
		_panel.custom_minimum_size.x = w
		_panel.offset_right = 20.0 + w
		_panel.reset_size()
	if _marker and is_instance_valid(_marker):
		_marker.rotate_y(delta * 1.5)
	if _done:
		_done_t += delta
		if _done_t >= DONE_TIME and _t >= READ_TIME:
			_show(step + 1)
		return
	if int(_t * 4.0) != int((_t - delta) * 4.0):
		_text.text = _fill(_line(mini(step, STEPS.size() - 1)))  # icons follow the device in use
	var p := _player()
	if p == null:
		return
	var paused := get_tree().paused or menu_up   # menus no longer pause the world: ignore input meant for them
	match step:
		S_MOVE:
			if _last_pos != Vector3.INF and not paused:
				_acc += p.global_position.distance_to(_last_pos)
			_last_pos = p.global_position
			if _acc > 10.0:
				_complete()
		S_LOOK:
			if not paused and Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down").length() > 0.5:
				_acc += delta
			if _acc > 1.0 or _mouse_moved > 1200.0:
				_complete()
		S_ZOOM:
			if not paused and (Input.is_action_just_pressed("zoom_in") or Input.is_action_just_pressed("zoom_out")):
				_acc += 1.0
			if _acc >= 2.0:
				_complete()
		S_RUN:
			if not paused and (Input.is_action_pressed("sprint_hold") or p.get("run_toggled")) and Input.get_vector("move_left", "move_right", "move_up", "move_down").length() > 0.3:
				_acc += delta
			if _acc > 2.0:
				_complete()
		S_GOTO:
			if _marker_pos == Vector3.INF or Vector2(p.global_position.x - _marker_pos.x, p.global_position.z - _marker_pos.z).length() < 3.0:
				_clear_marker()
				_complete()
		S_SEARCH:
			# searched, and the loot window closed again
			var looted: bool = _crate == null or not is_instance_valid(_crate) or bool(_crate.get("used")) or _crate.has_meta("left_items")
			if looted and game.open_menu == null:
				_complete()
		S_PACK:
			if game.open_menu is InventoryMenu:
				_pack_count = _pack_total()
				_complete()
		S_USE:
			if _pack_total() < _pack_count or _pack_count <= 0:
				_complete()
			elif not (game.open_menu is InventoryMenu):
				_pack_count = -1  # reopened later: count again
				if game.open_menu is InventoryMenu:
					pass
		S_WTAB:
			var m = game.open_menu
			if m is InventoryMenu and m.tabs and m.tabs.current_tab == 1:
				_equipped_at_start = int(p.state().get("equipped", 0))
				_complete()
		S_EQUIP:
			var ws := _weapons()
			var eq := int(p.state().get("equipped", 0))
			if eq < ws.size() and ws[eq] == _gift:
				_complete()
		S_CLOSE:
			if game.open_menu == null:
				_equipped_at_start = int(p.state().get("equipped", 0))
				_complete()
		S_SWAP:
			# any swap counts, even one that ends where it started (LB then RB)
			var eq := int(p.state().get("equipped", 0))
			if eq != _equipped_at_start or (not paused and (Input.is_action_just_pressed("weapon_next") or Input.is_action_just_pressed("weapon_prev"))):
				_complete()
			_equipped_at_start = eq
		S_SWING:
			if _swings0 < 0:
				_swings0 = p.swings
			_acc = p.swings - _swings0
			if _acc >= 3.0:
				_complete()
		S_DODGE:
			if not paused and Input.is_action_just_pressed("dodge"):
				_acc += 1.0
			if _acc >= 2.0:
				_complete()
		S_LISTEN:
			if _t >= WARN_TIME:
				_complete()
		S_WALKER:
			if _zombie == null and _t > 0.5:
				_spawn_walker()
			if _zombie and is_instance_valid(_zombie) and game.npcs.has(_zombie.name):
				_zombie_pos = _zombie.global_position
				# it shuffles toward you from the fence rather than wandering off
				if int(_t) != int(_t - delta) and _zombie.has_method("alert_to"):
					_zombie.alert_to(p.global_position)
			elif _t > 2.0:
				_clear_marker()
				_drop_bag()
				_complete()
		S_LOOT:
			if _bag == null or not is_instance_valid(_bag) or bool(_bag.get("used")):
				_complete()
		S_END:
			if not paused and _t > READ_TIME and (Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("ui_accept")):
				finish()
	# the pack menu may be opened early (or closed and reopened): keep the counts sane
	if step == S_USE and game.open_menu is InventoryMenu and _pack_count < 0:
		_pack_count = _pack_total()


## The action is done: a tick, a sound, then the next step once there was time to read.
func _complete() -> void:
	_done = true
	_done_t = 0.0
	_title.text = STEPS[step][1] + "   ✔"
	Audio.ui("ui_accept")


# ------------------------------------------------------------------ world props

func _nav_point(pos: Vector3) -> Vector3:
	var nav_map = game.builder.nav.get_navigation_map() if game.builder and game.builder.nav else null
	if nav_map:
		var q := NavigationServer3D.map_get_closest_point(nav_map, pos)
		if q != Vector3.ZERO or pos.length() < 1.0:
			pos = q
	pos.y = 0.05
	return pos


## Hand-picked open ground on the farm (the trees start about 30 m out):
## the spot to walk to is grass beside the lane, and the walker comes up the
## road through the gap in the fence, about 30 m from that spot.
const GOTO_SPOT := Vector3(7, 0, 15)
const WALKER_SPOT := Vector3(0, 0, 44)


func _spot(where: Vector3) -> Vector3:
	return _nav_point(game.homestead_center() + where)


func _place_marker(where := GOTO_SPOT) -> void:
	_clear_marker()
	_marker_pos = _spot(where)
	_marker = Node3D.new()
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.6
	cyl.height = 6.0
	beam.mesh = cyl
	beam.position.y = 3.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.82, 0.4, 0.28)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.add_child(beam)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.8, 0.45)
	l.light_energy = 2.5
	l.omni_range = 6.0
	l.position.y = 1.5
	_marker.add_child(l)
	game.area_node.add_child(_marker)
	_marker.global_position = _marker_pos


func _clear_marker() -> void:
	if _marker and is_instance_valid(_marker):
		_marker.queue_free()
	_marker = null


func _spawn_crate() -> void:
	var pos := _nav_point(_spot(GOTO_SPOT) + Vector3(1.6, 0, 1.2))
	var items: Dictionary = CRATE_ITEMS.duplicate()
	for w in GIFT_WEAPONS:
		if not _weapons().has(w) and not Content.weapon(w).is_empty():
			_gift = w
			items[w] = 1
			break
	var d := {"type": "container", "id": "tutorial_crate", "kind": "crate", "pos": [pos.x, pos.z], "loot_table": ""}
	var it := Interactable.new()
	it.setup(d)
	it.set_meta("items", items)
	it.add_child(Props.container("crate"))
	game.area_node.add_child(it)
	it.global_position = pos
	game.builder.interactables[it.id] = it
	_crate = it


func _spawn_walker() -> void:
	var pos := _spot(WALKER_SPOT)
	_zombie = game.spawn_zombie("walker", pos)
	if _zombie == null:
		_zombie = Node3D.new()  # nothing to fight: let the step finish
		return
	_zombie_pos = pos
	# a gentler first walker: scripted pockets, softer hits
	_zombie.def = _zombie.def.duplicate()
	_zombie.def["loot_chance"] = 0.0
	_zombie.def["damage"] = float(_zombie.def.get("damage", 10)) * 0.5


func _drop_bag() -> void:
	if _zombie_pos == Vector3.ZERO:
		_zombie_pos = _player().global_position + Vector3(1.5, 0, 0)
	game._drop_bag(_zombie_pos, BAG_ITEMS.duplicate())
	var newest = null
	for id in game.builder.interactables.keys():
		if str(id).begins_with("drop_"):
			newest = game.builder.interactables[id]
	_bag = newest


## What the compass and the objective line at the top point at while the
## tutorial runs: [text, Vector3 target or null].
func objective() -> Array:
	if step >= STEPS.size():
		return ["", null]
	var title: String = STEPS[step][1]
	match step:
		S_GOTO:
			if _marker_pos != Vector3.INF:
				return ["Walk to the light", _marker_pos]
		S_SEARCH:
			if _crate and is_instance_valid(_crate):
				return ["Search the old crate", _crate.global_position]
		S_LISTEN, S_WALKER:
			if _zombie and is_instance_valid(_zombie) and _zombie.is_inside_tree():
				return ["Deal with the walker", _zombie.global_position]
			return ["Deal with the walker", _spot(WALKER_SPOT)]
		S_LOOT:
			if _bag and is_instance_valid(_bag):
				return ["Pick up the bag", _bag.global_position]
	return ["Tutorial: " + title, null]


func finish() -> void:
	GameState.flags["tutorial_done"] = true
	GameState.clock_frozen = false
	_clear_marker()
	var tw := _panel.create_tween()
	tw.tween_property(_panel, "modulate:a", 0.0, 0.5)
	tw.tween_callback(queue_free)
	set_process(false)


func _exit_tree() -> void:
	GameState.clock_frozen = false
