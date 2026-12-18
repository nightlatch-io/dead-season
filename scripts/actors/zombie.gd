class_name Zombie
extends CharacterBody3D
## The dead. Runs AI on the host; on clients it is a puppet that follows
## synced positions. Behaviour comes from data (enemies.json + behaviors):
## wander, investigate noise, chase, attack, plus optional lunge / charge /
## ambush / burst-on-death. A mod can attach a GDScript ("script" in the
## behavior) with setup/tick/on_hit/on_death hooks.

enum S { IDLE, WANDER, INVESTIGATE, CHASE, ATTACK, SPECIAL, DEAD }

var enemy_id := ""
var def: Dictionary = {}
var bp: Dictionary = {}           # behavior params
var hp := 60.0
var max_hp := 60.0
var state := S.IDLE
var target: Node3D
var investigate_pos := Vector3.ZERO
var home := Vector3.ZERO
var wander_target := Vector3.ZERO
var state_t := 0.0
var attack_cd := 0.0
var special_cd := 0.0
var special_dir := Vector3.ZERO
var special_t := 0.0
var lost_t := 0.0
var stuck_t := 0.0
var groan_t := 0.0
var repath_t := 0.0
var rig: HumanoidRig
var last_hit_dir := Vector3.ZERO
var last_hit_force := 1.0
var agent: NavigationAgent3D
var game: Node
var is_host := true
var raid := false                # part of a night raid on the homestead
var raid_spot := Vector3.INF     # the stretch of wall this raider batters
var leave_to := Vector3.INF      # after the night: walking off into the woods
var blocked_t := 0.0             # how long the wall has stood between it and where it wants to go
var hook: Object = null
# puppet sync
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_anim := 0
var knock := Vector3.ZERO
const KNOCK_MAX := 4.0


func setup(p_game: Node, p_enemy: String, host: bool) -> void:
	game = p_game
	enemy_id = p_enemy
	is_host = host
	def = Content.enemy(enemy_id)
	bp = def.get("behavior_params", {})
	max_hp = float(def.get("hp", 60)) * (1.0 + 0.04 * maxi(0, GameState.day - 1))
	hp = max_hp
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	add_to_group("zombies")
	add_to_group("damageable")
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	var sc := float(def.get("scale", 1.0))
	cap.radius = 0.32 * sc
	cap.height = 1.8 * sc
	shape.shape = cap
	shape.position.y = 0.9 * sc
	add_child(shape)
	rig = HumanoidRig.new()
	add_child(rig)
	rig.build(def.get("colors", {}), true, sc, hash(name))
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 1.0
	agent.target_desired_distance = 1.0
	agent.radius = 0.4
	agent.avoidance_enabled = false
	add_child(agent)
	home = global_position if is_inside_tree() else Vector3.ZERO
	groan_t = randf_range(2, 10)
	if bp.has("script"):
		var s := Content.load_mod_script(bp["script"], bp.get("_source", ""))
		if s:
			hook = s.new()
			if hook.has_method("setup"):
				hook.setup(self)
	if bp.get("ambush_range", 0.0) > 0.0:
		state = S.IDLE


func speed() -> float:
	var s := float(def.get("speed", 1.7))
	if GameState.is_night():
		s *= float(def.get("night_speed_mult", 1.3))
	s *= float(GameState.season().get("move_mult", 1.0)) if GameState.season().get("id") == "winter" else 1.0
	return s


func _physics_process(delta: float) -> void:
	if state == S.DEAD:
		return
	if not is_host:
		_puppet(delta)
		return
	if hook and hook.has_method("tick") and hook.tick(self, delta):
		move_and_slide()
		return
	state_t += delta
	attack_cd -= delta
	special_cd -= delta
	groan_t -= delta
	if groan_t <= 0:
		groan_t = randf_range(5, 14)
		if game and game.near_local(global_position, 25):
			Audio.sfx_at(["groan1", "groan2", "groan3"].pick_random(), global_position, -6, game)
	_think(delta)
	knock.y = 0.0
	knock = knock.limit_length(KNOCK_MAX).move_toward(Vector3.ZERO, delta * 12.0)
	if not is_on_floor():
		velocity.y -= 20.0 * delta
	else:
		velocity.y = 0
	var before := global_position
	# knockback is added for this step only: some states keep velocity
	# between frames, and adding it in for good made zombies fly off
	var own := velocity
	velocity += knock
	# the ordinary dead never step inside the homestead wall
	if game and game.blocks_entry(global_position, global_position + velocity * delta * 3.0, raid):
		velocity.x = 0.0
		velocity.z = 0.0
		knock = Vector3.ZERO
	move_and_slide()
	velocity = Vector3(own.x, velocity.y, own.z)
	# a shove that meets a wall stops there instead of grinding into it
	if is_on_wall() and knock.length() > 0.1:
		knock = Vector3.ZERO
	var moved := (global_position - before).length() / maxf(delta, 0.0001)
	var want := Vector2(velocity.x, velocity.z).length()
	if want > 0.5 and moved < want * 0.2:
		stuck_t += delta
	else:
		stuck_t = max(0.0, stuck_t - delta * 2.0)
	rig.animate(delta, clampf(moved / 2.5, 0.0, 1.5))


func _think(delta: float) -> void:
	var targets: Array = game.get_targets() if game else []
	var sight := float(def.get("sight", 12))
	if GameState.is_night():
		sight *= 0.75
	# perception
	var best: Node3D = null
	var best_d := INF
	if leave_to != Vector3.INF:
		targets = []   # walking off: leaves people be unless they pick a fight
	for t in targets:
		var d := global_position.distance_to(t.global_position)
		var s := sight * (1.4 if t.get("light_on") else 1.0) * (0.6 if t.get("crouching") else 1.0)
		if bp.get("ambush_range", 0.0) > 0.0 and state == S.IDLE:
			s = float(bp["ambush_range"])
		if d < s and d < best_d and game.route_point(global_position, t.global_position, raid) != Vector3.INF:
			# someone on the far side of the wall is out of reach: no point pressing against it
			best = t
			best_d = d
	if best:
		if target != best and state != S.CHASE:
			if game.near_local(global_position, 22):
				Audio.sfx_at(["groan1", "groan3"].pick_random(), global_position, -2, game)
		target = best
		lost_t = 0.0
		if state not in [S.ATTACK, S.SPECIAL]:
			state = S.CHASE
	elif state == S.CHASE:
		lost_t += delta
		var gone := target == null or not is_instance_valid(target)
		if not gone and game.route_point(global_position, target.global_position, raid) == Vector3.INF:
			gone = true   # they went behind the wall
		if lost_t > float(bp.get("give_up_time", 8)) or gone:
			state = S.WANDER
			target = null
	# hearing
	if state in [S.IDLE, S.WANDER] and bp.get("investigate", true):
		var n: Variant = game.loudest_noise_near(global_position, float(def.get("hearing", 1.0)))
		if n != null:
			investigate_pos = n
			state = S.INVESTIGATE
			state_t = 0.0
	if leave_to != Vector3.INF and state in [S.IDLE, S.WANDER, S.INVESTIGATE]:
		state = S.WANDER
		wander_target = leave_to
		state_t = 0.0
	if raid and state in [S.IDLE, S.WANDER]:
		state = S.INVESTIGATE
		investigate_pos = _raid_goal()
	match state:
		S.IDLE:
			velocity = Vector3.ZERO
			if state_t > randf_range(2, 6) and float(bp.get("wander_radius", 8)) > 0:
				state = S.WANDER
				state_t = 0
				var a := randf() * TAU
				wander_target = home + Vector3(cos(a), 0, sin(a)) * randf() * float(bp.get("wander_radius", 8))
		S.WANDER:
			_move_to(wander_target, speed() * (0.6 if leave_to != Vector3.INF else 0.45))
			if leave_to != Vector3.INF:
				pass
			elif global_position.distance_to(wander_target) < 1.2 or state_t > 10:
				state = S.IDLE
				state_t = 0
		S.INVESTIGATE:
			_move_to(investigate_pos, speed() * 0.8)
			if raid:
				investigate_pos = _raid_goal()
			elif global_position.distance_to(investigate_pos) < 2.0 or state_t > 20:
				state = S.WANDER
				state_t = 0
				home = global_position
				wander_target = home
			_try_wall_attack()
		S.CHASE:
			if target == null or not is_instance_valid(target) or (target.has_method("is_dead") and target.is_dead()):
				state = S.WANDER
				return
			var d := global_position.distance_to(target.global_position)
			var rng := float(def.get("attack_range", 1.3))
			var reach := d <= rng + 0.2 and can_reach(target)
			if reach and attack_cd <= 0.0:
				state = S.ATTACK
				state_t = 0.0
				rig.swing(0.6 / max(0.4, float(def.get("attack_rate", 0.8))))
				velocity = Vector3.ZERO
				return
			if bp.get("lunge", false) and special_cd <= 0.0 and d < float(bp.get("lunge_range", 4)) and d > 1.5 and can_reach(target):
				_start_special(float(bp.get("lunge_speed", 9)), 0.35, float(bp.get("lunge_cooldown", 3)))
				return
			if bp.get("charge", false) and special_cd <= 0.0 and d < float(bp.get("charge_range", 7)) and d > 3.0 and can_reach(target):
				_start_special(float(bp.get("charge_speed", 8)), 0.8, float(bp.get("charge_cooldown", 5)))
				return
			_move_to(target.global_position, speed())
			_try_wall_attack()
		S.ATTACK:
			velocity = velocity.move_toward(Vector3.ZERO, delta * 20)
			_face(target.global_position if target and is_instance_valid(target) else global_position - transform.basis.z)
			var windup := 0.35
			if state_t >= windup and attack_cd <= 0.0:
				attack_cd = 1.0 / max(0.2, float(def.get("attack_rate", 0.8)))
				if target and is_instance_valid(target):
					var d := global_position.distance_to(target.global_position)
					if d <= float(def.get("attack_range", 1.3)) + 0.6 and can_reach(target):
						game.zombie_hits(self, target, float(def.get("damage", 10)))
			if state_t > windup + 0.35:
				state = S.CHASE
		S.SPECIAL:
			special_t -= delta
			velocity = special_dir
			if special_t <= 0.0:
				state = S.CHASE
			elif target and is_instance_valid(target) and global_position.distance_to(target.global_position) < 1.4 and attack_cd <= 0 and can_reach(target):
				attack_cd = 1.2
				game.zombie_hits(self, target, float(def.get("damage", 10)) * (1.5 if bp.get("charge", false) else 1.0))
				if bp.get("charge", false) and target.has_method("knockback"):
					target.knockback(special_dir.normalized() * 8.0)


func _start_special(spd: float, dur: float, cd: float) -> void:
	state = S.SPECIAL
	special_t = dur
	special_cd = cd
	var dir := (target.global_position - global_position)
	dir.y = 0
	special_dir = dir.normalized() * spd
	_face(target.global_position)
	if game.near_local(global_position, 25):
		Audio.sfx_at("groan2", global_position, 2, game)


## Where a raider heads: in through a gate left open or a stretch already
## broken, otherwise to its own stretch of wall to batter.
func _raid_goal() -> Vector3:
	var c: Vector3 = game.homestead_center()
	var via: Vector3 = game.route_point(global_position, c, true)
	if via != Vector3.INF or raid_spot == Vector3.INF:
		return c
	return raid_spot


## Only the dead of an announced horde beat on the wall, and only while it
## lasts: when they reach their stretch or are held up against it.
func _try_wall_attack() -> void:
	if not raid or not game.raid_active or attack_cd > 0.0 or not game.wall_up():
		return
	if game.inside_wall(global_position) or not game.near_palisade(global_position, 2.6):
		return
	var at_spot := raid_spot != Vector3.INF and Vector2(global_position.x - raid_spot.x, global_position.z - raid_spot.z).length() < 1.6
	if stuck_t < 0.8 and not at_spot:
		return
	attack_cd = 1.0 / max(0.2, float(def.get("attack_rate", 0.8)))
	rig.swing(0.5)
	game.damage_wall_near(global_position, float(def.get("damage", 10)) * 0.8)
	if game.near_local(global_position, 30):
		Audio.sfx_at("hit", global_position, -8, game)


## Can a blow land? Not through the wall, a building or anything solid.
func can_reach(t: Node3D) -> bool:
	if t == null or not is_instance_valid(t) or not is_inside_tree():
		return false
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.1, 0), t.global_position + Vector3(0, 1.1, 0), 1)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## After a horde night: walk off into the woods, away from the homestead.
func leave_home(center: Vector3) -> void:
	var away := global_position - center
	away.y = 0.0
	if away.length() < 0.5:
		away = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
	leave_to = center + away.normalized() * 52.0
	raid = false
	target = null
	state = S.WANDER
	wander_target = leave_to
	state_t = 0.0


func _move_to(goal: Vector3, spd: float) -> void:
	var p := goal
	if game:
		p = game.route_point(global_position, goal, raid)
		if p == Vector3.INF:
			# the wall is in the way: stand off, and the ordinary dead give up
			velocity.x = 0
			velocity.z = 0
			blocked_t += get_physics_process_delta_time()
			if not raid and blocked_t > 1.2:
				_wander_off()
			elif raid and raid_spot != Vector3.INF:
				p = raid_spot
			if p == Vector3.INF or not raid:
				return
		else:
			blocked_t = maxf(0.0, blocked_t - get_physics_process_delta_time())
	var next := p
	if game and game.nav_ready and agent:
		repath_t -= get_physics_process_delta_time()
		if repath_t <= 0.0:
			repath_t = 0.4
			agent.target_position = p
		if not agent.is_navigation_finished():
			next = agent.get_next_path_position()
	var dir := next - global_position
	dir.y = 0
	if stuck_t > 0.6 and not raid:
		dir = dir.rotated(Vector3.UP, 1.1 if hash(name) % 2 == 0 else -1.1)
	if dir.length() > 0.1:
		dir = dir.normalized()
		velocity.x = dir.x * spd
		velocity.z = dir.z * spd
		_face(global_position + dir)
	else:
		velocity.x = 0
		velocity.z = 0


## Turn away from the homestead and amble off somewhere outside it.
func _wander_off() -> void:
	blocked_t = 0.0
	target = null
	state = S.WANDER
	state_t = 0.0
	var c: Vector3 = game.homestead_center()
	var away := global_position - c
	away.y = 0.0
	if away.length() < 0.5:
		away = Vector3.RIGHT
	var a := randf_range(-0.8, 0.8)
	wander_target = global_position + away.normalized().rotated(Vector3.UP, a) * randf_range(8.0, 14.0)
	home = wander_target


func _face(p: Vector3) -> void:
	var d := p - global_position
	d.y = 0
	if d.length() > 0.05:
		var yaw := atan2(-d.x, -d.z)
		rotation.y = lerp_angle(rotation.y, yaw, 0.25)


func alert_to(pos: Vector3) -> void:
	if state in [S.IDLE, S.WANDER, S.INVESTIGATE]:
		investigate_pos = pos
		state = S.INVESTIGATE
		state_t = 0


func take_hit(amount: float, dir: Vector3, knock_force: float) -> bool:
	## host only; returns true when this hit killed it
	if state == S.DEAD:
		return false
	hp -= amount
	var push := dir
	push.y = 0.0
	knock = (knock + push.normalized() * knock_force * 1.1 / float(def.get("scale", 1.0))).limit_length(KNOCK_MAX)
	last_hit_dir = dir.normalized()
	last_hit_force = knock_force
	if knock_force >= 3.5 and float(def.get("scale", 1.0)) < 1.4 and randf() < 0.5:
		rig.heavy_hit()
	else:
		rig.hit_react()
	if hook and hook.has_method("on_hit"):
		hook.on_hit(self, amount)
	leave_to = Vector3.INF   # hit it, and it stays to fight
	if state in [S.IDLE, S.WANDER, S.INVESTIGATE]:
		investigate_pos = global_position - dir * 4.0
		state = S.INVESTIGATE
	if hp <= 0.0:
		return true
	return false


func die() -> void:
	if state == S.DEAD:
		return
	state = S.DEAD
	remove_from_group("zombies")
	remove_from_group("damageable")
	collision_layer = 0
	collision_mask = 1
	rig.die(last_hit_dir * (2.0 + last_hit_force * 2.5))
	if hook and hook.has_method("on_death"):
		hook.on_death(self)
	if is_host and bp.get("explode_on_death", false):
		game.explode(global_position, float(bp.get("explode_radius", 3.5)), float(bp.get("explode_damage", 30)))
	var tw := create_tween()
	tw.tween_interval(12.0)
	tw.tween_callback(rig.sink)
	tw.tween_property(self, "position:y", -1.2, 3.0)
	tw.tween_callback(queue_free)


func is_dead() -> bool:
	return state == S.DEAD


# ---------------------------------------------------------- client puppet

func apply_sync(p: Vector3, yaw: float, anim: int) -> void:
	net_pos = p
	net_yaw = yaw
	if anim == 1 and net_anim != 1:
		rig.swing(0.5)
	net_anim = anim


func sync_anim() -> int:
	return 1 if state in [S.ATTACK, S.SPECIAL] else 0


func _puppet(delta: float) -> void:
	var before := global_position
	global_position = global_position.lerp(net_pos, clampf(delta * 10.0, 0, 1))
	rotation.y = lerp_angle(rotation.y, net_yaw, clampf(delta * 10.0, 0, 1))
	var spd := (global_position - before).length() / maxf(delta, 0.0001)
	rig.animate(delta, clampf(spd / 2.5, 0, 1.5))
