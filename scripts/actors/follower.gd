class_name Follower
extends CharacterBody3D
## A homestead survivor who came along on a scavenging run. Follows the
## leader, fights what gets close using their own weapon affinities.

var plate: Node3D
var survivor_id := ""
var sdef: Dictionary = {}
var game: Node
var leader: Node3D
var rig: HumanoidRig
var is_host := true
var attack_cd := 0.0
var dead := false
var offset := Vector3(1.5, 0, 1.5)
var light_on := false
var crouching := false
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var knock := Vector3.ZERO


func setup(p_game: Node, sid: String, p_leader: Node3D, host: bool, slot: int) -> void:
	game = p_game
	survivor_id = sid
	leader = p_leader
	is_host = host
	sdef = Content.get_entry("survivors", sid)
	offset = Vector3(-1.8 if slot == 0 else 1.8, 0, 1.6)
	collision_layer = 2
	collision_mask = 1 | 4
	add_to_group("targets")
	add_to_group("followers")
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.33
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)
	rig = HumanoidRig.new()
	add_child(rig)
	rig.build(sdef.get("colors", {}), false, 1.0, hash(sid), sdef.get("look", {}))
	var w := weapon()
	rig.set_weapon(w.get("model", "none"), w.has("ammo"))
	plate = Props.nameplate(self, str(sdef.get("name", sid)).split(" ")[0], Vector3(0, 2.3, 0))
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.7, 0.4)
	lamp.omni_range = 5.0
	lamp.light_energy = 0.6
	lamp.position = Vector3(0, 1.5, 0)
	lamp.add_to_group("night_light")
	add_child(lamp)


func weapon() -> Dictionary:
	var ws: Array = GameState.roster.get(survivor_id, {}).get("weapons", [])
	# prefer the weapon class this survivor is best with
	var best := "fists"
	var best_a := 0.0
	for w in ws:
		var a := float(sdef.get("affinity", {}).get(Content.weapon(w).get("class", ""), 1.0))
		if a > best_a:
			best_a = a
			best = w
	return Content.weapon(best)


func is_dead() -> bool:
	return dead


func _physics_process(delta: float) -> void:
	if plate:
		var st: Dictionary = GameState.roster.get(survivor_id, {})
		Props.plate_hp(plate, float(st.get("hp", 100)) / maxf(1.0, float(Content.get_entry("survivors", survivor_id).get("health", 100))))
		plate.visible = not dead
	if dead:
		return
	if not is_host:
		global_position = global_position.lerp(net_pos, clampf(delta * 10, 0, 1))
		rotation.y = lerp_angle(rotation.y, net_yaw, clampf(delta * 10, 0, 1))
		rig.animate(delta, 0.5)
		return
	attack_cd -= delta
	var w := weapon()
	var target: Node3D = null
	var td := INF
	for z in get_tree().get_nodes_in_group("zombies"):
		var d := global_position.distance_to(z.global_position)
		var reach := 12.0 if w.has("ammo") else 7.0
		if d < reach and d < td:
			td = d
			target = z
	var dest := global_position
	var spd := 4.3 * float(sdef.get("speed", 1.0))
	if target:
		var rng := float(w.get("range", 1.8)) * (0.7 if w.has("ammo") else 1.0)
		if td > rng:
			dest = target.global_position
		_face(target.global_position)
		if td <= rng + 0.3 and attack_cd <= 0.0:
			_attack(target, w)
	elif leader and is_instance_valid(leader):
		var goal: Vector3 = leader.global_position + offset.rotated(Vector3.UP, leader.rotation.y)
		if global_position.distance_to(goal) > 1.0:
			dest = goal
		if global_position.distance_to(leader.global_position) > 30.0:
			global_position = goal  # catch up if left far behind
	var dir := _path_dir(dest, delta)
	if dir.length() > 0.5:
		var far := dir.length() > 6.0
		velocity.x = dir.normalized().x * spd * (1.4 if far else 1.0)
		velocity.z = dir.normalized().z * spd * (1.4 if far else 1.0)
		if target == null:
			_face(dest)
	else:
		velocity.x = 0
		velocity.z = 0
	velocity += knock
	knock = knock.move_toward(Vector3.ZERO, delta * 20)
	velocity.y = 0 if is_on_floor() else velocity.y - 20 * delta
	move_and_slide()
	rig.animate(delta, Vector2(velocity.x, velocity.z).length() / 4.3)


var _agent: NavigationAgent3D
var _repath_t := 0.0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO


## Walk around walls instead of into them: steer toward the next point of a
## navmesh path to dest. Returns the full remaining offset (for its length)
## pointed along the path. If a follower makes no progress for a while it
## steps back beside its leader instead of staying stuck in a building.
func _path_dir(dest: Vector3, delta: float) -> Vector3:
	var flat := dest - global_position
	flat.y = 0
	if flat.length() <= 0.5:
		_stuck_t = 0.0
		return flat
	var next := dest
	if game and game.get("nav_ready"):
		if _agent == null:
			_agent = NavigationAgent3D.new()
			_agent.path_desired_distance = 0.8
			_agent.target_desired_distance = 0.6
			_agent.radius = 0.4
			_agent.avoidance_enabled = false
			add_child(_agent)
		_repath_t -= delta
		if _repath_t <= 0.0:
			_repath_t = 0.35
			_agent.target_position = dest
		if not _agent.is_navigation_finished():
			next = _agent.get_next_path_position()
	# stuck: far from where it wants to be and hardly moving
	var moved := Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length()
	_last_pos = global_position
	if flat.length() > 3.0 and moved < 0.6 * delta:
		_stuck_t += delta
	else:
		_stuck_t = maxf(0.0, _stuck_t - delta * 2.0)
	if _stuck_t > 2.5 and leader and is_instance_valid(leader):
		_stuck_t = 0.0
		var spot: Vector3 = leader.global_position - leader.global_transform.basis.z * 1.5
		if game and game.get("nav_ready") and _agent:
			spot = NavigationServer3D.map_get_closest_point(_agent.get_navigation_map(), spot)
		global_position = spot
		return Vector3.ZERO
	var dir := next - global_position
	dir.y = 0
	if dir.length() < 0.05:
		return flat
	return dir.normalized() * flat.length()


func _attack(target: Node3D, w: Dictionary) -> void:
	var aff := float(sdef.get("affinity", {}).get(w.get("class", "blunt"), 1.0))
	if w.has("ammo"):
		attack_cd = 1.6 / float(w.get("rate", 1.0))
		var dmg := float(w.get("damage", 30)) * aff * 0.8
		game.damage_zombie_host(target.name, dmg, target.global_position - global_position, 1.0, 0)
		game.play_fx("tracer", global_position + Vector3(0, 1.35, 0), target.global_position + Vector3(0, 1.2, 0) - global_position - Vector3(0, 1.35, 0), true)
		Audio.sfx_at("gunshot", global_position, -4, game)
		game.make_noise(global_position, float(w.get("noise", 25)))
	else:
		attack_cd = 1.1 / float(w.get("rate", 1.4))
		rig.swing(0.45)
		var dmg := float(w.get("damage", 10)) * aff * (1.0 + 0.08 * float(sdef.get("skills", {}).get("melee", 2)))
		var tw := create_tween()
		tw.tween_interval(0.18)
		tw.tween_callback(func():
			if is_instance_valid(target) and global_position.distance_to(target.global_position) < float(w.get("range", 1.8)) + 0.6:
				game.damage_zombie_host(target.name, dmg, target.global_position - global_position, float(w.get("knockback", 1.0)), 0)
				Audio.sfx_at("hit", target.global_position, -6, game))


func _face(p: Vector3) -> void:
	var d := p - global_position
	d.y = 0
	if d.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), 0.2)


func take_damage(amount: float, from: Vector3) -> void:
	if dead:
		return
	var st: Dictionary = GameState.roster.get(survivor_id, {})
	st["hp"] = float(st.get("hp", 100)) - amount
	rig.hit_react()
	var away := global_position - from
	away.y = 0
	knock = away.normalized() * 3.0
	if float(st["hp"]) <= 0:
		dead = true
		rig.die()
		GameState.survivor_died(survivor_id)
		game.npc_died(name)


func knockback(v: Vector3) -> void:
	knock = v


func apply_sync(p: Vector3, yaw: float, _anim: int) -> void:
	net_pos = p
	net_yaw = yaw


func sync_anim() -> int:
	return 0
