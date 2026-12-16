extends Node
## Diablo-style mouse control for the local player, alongside WASD and the pad:
##   click the ground        walk there (hold the button and the survivor follows the cursor)
##   click a walker          walk up to it and attack (hold to keep attacking)
##   click a crate, door...  walk up to it and use it
##   Shift + click           attack where you stand, toward the cursor
## Any WASD or stick movement takes over at once. Turned off in Options
## ("Left click moves"), in which case left click attacks as before.

const REPATH := 0.35
const PICK_ZOMBIE := 1.4    # metres around the cursor that count as "on" a walker
const PICK_THING := 1.6

var player: Node3D
var game: Node
var goal = null               # Vector3 or null
var target: Node3D = null     # a Zombie or Interactable being walked to
var holding := false          # left button held since a click on the world
var attack_now := false       # read by the player this frame
var face := Vector3.ZERO      # direction to face this frame (zero: leave aiming alone)
var _one_swing := false
var _path: PackedVector3Array = []
var _path_i := 0
var _repath_t := 0.0
var _marker: MeshInstance3D
var _cursor := -1


static func enabled() -> bool:
	return bool(Settings.get_val("click_move", true)) and not Settings.using_pad


func cancel() -> void:
	goal = null
	target = null
	_path = PackedVector3Array()
	_one_swing = false


func _unhandled_input(event: InputEvent) -> void:
	if not enabled() or game == null or game.ui_blocking() or player.dead:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			holding = false
			return
		holding = true
		if event.shift_pressed:
			cancel()  # stand and swing: the player attacks toward the cursor
			return
		var p: Variant = game.mouse_ground_point()
		if p == null:
			return
		_click(p)


func _click(p: Vector3) -> void:
	cancel()
	var z := _zombie_at(p)
	if z:
		target = z
		_one_swing = true
		return
	var it := _thing_at(p)
	if it:
		target = it
		return
	goal = p
	_show_marker(p)


func _zombie_at(p: Vector3) -> Node3D:
	var best: Node3D = null
	var bd := PICK_ZOMBIE
	for n in game.npcs.values():
		if n is Zombie and is_instance_valid(n):
			var d := Vector2(n.global_position.x - p.x, n.global_position.z - p.z).length()
			if d < bd:
				best = n
				bd = d
	return best


func _thing_at(p: Vector3) -> Node3D:
	var best: Node3D = null
	var bd := PICK_THING
	for n in get_tree().get_nodes_in_group("interactable"):
		var it := n as Interactable
		if it == null or not it.is_visible_in_tree():
			continue
		var d := Vector2(it.global_position.x - p.x, it.global_position.z - p.z).length()
		if d < bd:
			best = it
			bd = d
	return best


func _alive(t: Node3D) -> bool:
	if t == null or not is_instance_valid(t) or not t.is_inside_tree():
		return false
	if t is Zombie:
		return game.npcs.has(t.name)
	return true


## Called by the player every physics frame when no WASD/stick input: returns
## the direction to walk this frame (zero to stand still).
func steer(delta: float) -> Vector3:
	attack_now = false
	face = Vector3.ZERO
	if not enabled():
		cancel()
		return Vector3.ZERO
	var lmb := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if not lmb:
		holding = false
	var me: Vector3 = player.global_position
	# Shift + left button: attack in place toward the cursor
	if lmb and holding and Input.is_key_pressed(KEY_SHIFT):
		attack_now = true
		return Vector3.ZERO
	# holding on open ground: keep walking toward the cursor
	if holding and target == null:
		var mp: Variant = game.mouse_ground_point()
		if mp != null and Vector2(mp.x - me.x, mp.z - me.z).length() > 0.6:
			if goal == null or (goal as Vector3).distance_to(mp) > 0.5:
				goal = mp
				_repath_t = 0.0
	if target != null and not _alive(target):
		cancel()
	var dest: Variant = goal
	var stop_at := 0.35
	if target:
		dest = target.global_position
		if target is Zombie:
			stop_at = maxf(1.2, float(player.weapon().get("range", 2.0)) * 0.9)
		else:
			stop_at = maxf(0.8, float((target as Interactable).radius) * 0.8)
	if dest == null:
		return Vector3.ZERO
	var to: Vector3 = dest - me
	to.y = 0
	if to.length() <= stop_at:
		return _arrive(to)
	# follow a navmesh path so walls and buildings don't stop us
	_repath_t -= delta
	if _repath_t <= 0.0 or _path.is_empty():
		_repath_t = REPATH
		_path = _nav_path(me, dest)
		_path_i = 0
	while _path_i < _path.size() and Vector2(_path[_path_i].x - me.x, _path[_path_i].z - me.z).length() < 0.5:
		_path_i += 1
	var next: Vector3 = _path[_path_i] if _path_i < _path.size() else dest
	var d := next - me
	d.y = 0
	if d.length() < 0.05:
		return Vector3.ZERO
	return d.normalized()


func _arrive(to: Vector3) -> Vector3:
	if target is Zombie:
		face = to.normalized() if to.length() > 0.05 else Vector3.ZERO
		if holding or _one_swing:
			attack_now = true
		return Vector3.ZERO
	if target is Interactable:
		var it := target as Interactable
		face = to.normalized() if to.length() > 0.05 else Vector3.ZERO
		cancel()
		if player.global_position.distance_to(it.global_position) < it.radius + 0.3:
			game.on_interact(it, player)
		return Vector3.ZERO
	cancel()
	return Vector3.ZERO


## The player swung: a single click gives a single swing.
func swung() -> void:
	if not holding:
		_one_swing = false
		if target is Zombie:
			target = null


func _nav_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var b = game.builder
	if b and b.nav and game.nav_ready:
		var m: RID = b.nav.get_navigation_map()
		var path := NavigationServer3D.map_get_path(m, from, to, true)
		if path.size() > 1:
			return path
	return PackedVector3Array([to])


func _process(_delta: float) -> void:
	if game == null or player == null:
		return
	# the cursor shows what a click would do
	var shape := Input.CURSOR_ARROW
	if enabled() and not game.ui_blocking() and get_viewport().gui_get_hovered_control() == null:
		var mp: Variant = game.mouse_ground_point()
		if mp != null:
			if _zombie_at(mp):
				shape = Input.CURSOR_CROSS
			elif _thing_at(mp):
				shape = Input.CURSOR_POINTING_HAND
	if shape != _cursor:
		_cursor = shape
		Input.set_default_cursor_shape(shape)
	if _marker and is_instance_valid(_marker):
		var mat := _marker.material_override as StandardMaterial3D
		mat.albedo_color.a -= _delta * 1.6
		_marker.scale *= 1.0 - _delta * 0.8
		if mat.albedo_color.a <= 0.0:
			_marker.queue_free()
			_marker = null


func _show_marker(p: Vector3) -> void:
	if _marker and is_instance_valid(_marker):
		_marker.queue_free()
	_marker = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.32
	tm.outer_radius = 0.42
	tm.rings = 24
	tm.ring_segments = 6
	_marker.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.84, 0.45, 0.9)
	_marker.material_override = mat
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(_marker)
	_marker.global_position = Vector3(p.x, 0.06, p.z)


func _exit_tree() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if _marker and is_instance_valid(_marker):
		_marker.queue_free()
