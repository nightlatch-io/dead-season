class_name Player
extends CharacterBody3D
## A survivor controlled by a person. The local player reads input and is
## authoritative for its own movement, needs and backpack; remote players
## are interpolated puppets fed by Net.

signal died

const BASE_SPEED := 4.3
const SPRINT_MULT := 1.6
const PACK_BASE := 22.0

var run_toggled := false
var _still_t := 0.0
var peer_id := 1
var survivor_id := ""
var is_local := true
var sdef: Dictionary = {}
var game: Node
var rig: HumanoidRig
var max_hp := 100.0
var stamina := 100.0
var max_stamina := 100.0
var attack_cd := 0.0
var reload_t := 0.0
var dodge_t := 0.0
var dodge_dir := Vector3.ZERO
var invuln := 0.0
var dead := false
var light_on := false
var crouching := false
var aim_dir := Vector3.FORWARD
var last_mouse_move := 0.0
var knock := Vector3.ZERO
var step_t := 0.0
var needs_t := 0.0
var sync_t := 0.0
var lantern: OmniLight3D
var flashlight: SpotLight3D
var name_label: Node3D
var interact_target: Interactable
var searching_t := -1.0
var searching: Interactable
var near_fire := false
var swings := 0                 # attacks made (the tutorial counts them)
var click_mover: Node           # mouse click-to-move (local player only)
# remote puppet
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_state: Dictionary = {}


func setup(p_game: Node, p_peer: int, p_survivor: String, local: bool) -> void:
	game = p_game
	peer_id = p_peer
	survivor_id = p_survivor
	is_local = local
	name = "P%d" % peer_id
	sdef = Content.get_entry("survivors", survivor_id)
	max_hp = float(sdef.get("health", 100))
	max_stamina = float(sdef.get("stamina", 100))
	stamina = max_stamina
	collision_layer = 2
	collision_mask = 1 | 4
	add_to_group("players")
	add_to_group("targets")
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.33
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)
	rig = HumanoidRig.new()
	add_child(rig)
	rig.build(sdef.get("colors", {}), false, 1.0, hash(survivor_id), sdef.get("look", {}))
	lantern = OmniLight3D.new()
	lantern.light_color = Color(1.0, 0.72, 0.42)
	lantern.light_energy = 0.0
	lantern.omni_range = 7.0
	lantern.shadow_enabled = Settings.shadows_enabled()
	lantern.position = Vector3(0, 1.6, 0.25)
	add_child(lantern)
	flashlight = SpotLight3D.new()
	flashlight.light_color = Color(1.0, 0.95, 0.85)
	# a wide, strong beam: it has to read from the top-down camera
	flashlight.light_energy = 16.0
	flashlight.spot_range = 36.0
	flashlight.spot_angle = 38.0
	flashlight.spot_angle_attenuation = 0.6
	flashlight.spot_attenuation = 0.55
	flashlight.shadow_enabled = Settings.shadows_enabled()
	flashlight.position = Vector3(0.2, 1.4, -0.3)
	flashlight.rotation_degrees = Vector3(-16, 0, 0)
	flashlight.visible = false
	add_child(flashlight)
	name_label = Props.nameplate(self, Net.player_name(peer_id), Vector3(0, 2.3, 0))
	name_label.visible = not is_local
	refresh_weapon()


func state() -> Dictionary:
	return GameState.roster.get(survivor_id, {})


func hp() -> float:
	return float(state().get("hp", max_hp))


func is_dead() -> bool:
	return dead


func current_weapon_id() -> String:
	var s := state()
	var ws: Array = s.get("weapons", [])
	if ws.is_empty():
		return "fists"
	return ws[clampi(int(s.get("equipped", 0)), 0, ws.size() - 1)]


func weapon() -> Dictionary:
	return Content.weapon(current_weapon_id())


func is_firearm() -> bool:
	return weapon().has("ammo")


func refresh_weapon() -> void:
	var w := weapon()
	rig.set_weapon(w.get("model", "none"), w.has("ammo"))


func affinity() -> float:
	return float(sdef.get("affinity", {}).get(weapon().get("class", "blunt"), 1.0))


# ================================================================== loop

func _physics_process(delta: float) -> void:
	if not is_local:
		Props.plate_hp(name_label, hp() / maxf(1.0, max_hp))
		_puppet(delta)
		return
	if dead:
		return
	var paused_ui: bool = game.ui_blocking()
	attack_cd -= delta
	invuln -= delta
	var w := weapon()
	# --- reload
	if reload_t > 0.0:
		reload_t -= delta
		if reload_t <= 0.0:
			_finish_reload()
	# --- movement
	var input := Vector2.ZERO
	if not paused_ui:
		input = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var dir := Vector3(input.x, 0, input.y).rotated(Vector3.UP, game.cam_yaw())
	if click_mover == null:
		click_mover = load("res://scripts/actors/click_move.gd").new()
		click_mover.player = self
		click_mover.game = game
		add_child(click_mover)
	if input.length() > 0.2 or paused_ui or searching_t >= 0.0:
		click_mover.cancel()
		click_mover.attack_now = false
		click_mover.face = Vector3.ZERO
	else:
		var cdir: Vector3 = click_mover.steer(delta)
		if cdir != Vector3.ZERO:
			dir = cdir
			input = Vector2(cdir.x, cdir.z)
	var spd := BASE_SPEED * float(sdef.get("speed", 1.0))
	spd *= float(GameState.season().get("move_mult", 1.0))
	var s := state()
	if float(s.get("fatigue", 0)) > 80:
		spd *= 0.82
	if float(s.get("warmth", 100)) < 20:
		spd *= 0.85
	if hp() < max_hp * 0.25:
		spd *= 0.85
	var sprinting := false
	# Click the left stick to toggle running (couch-friendly); Shift is hold-to-run.
	if not paused_ui and Input.is_action_just_pressed("sprint"):
		run_toggled = not run_toggled
		Settings.rumble(0.15, 0.0, 0.06)
	if input.length() <= 0.2:
		_still_t += delta
		if _still_t > 0.6:
			run_toggled = false
	else:
		_still_t = 0.0
	if stamina <= 5:
		run_toggled = false
	var want_run := run_toggled or Input.is_action_pressed("sprint_hold")
	if not paused_ui and want_run and input.length() > 0.2 and stamina > 5:
		sprinting = true
		spd *= SPRINT_MULT
		stamina -= delta * 14.0 * float(sdef.get("trait", {}).get("sprint_cost_mult", 1.0))
	else:
		var regen := 18.0 if float(s.get("fatigue", 0)) < 80 else 8.0
		stamina = min(max_stamina, stamina + delta * regen)
	if searching_t >= 0.0:
		spd *= 0.0
		_tick_search(delta)
	if Input.is_action_pressed("aim") and is_firearm():
		spd *= 0.55
	# --- dodge
	if dodge_t > 0.0:
		dodge_t -= delta
		velocity.x = dodge_dir.x * 10.0
		velocity.z = dodge_dir.z * 10.0
	else:
		velocity.x = dir.x * spd
		velocity.z = dir.z * spd
		if not paused_ui and Input.is_action_just_pressed("dodge") and stamina >= 20:
			stamina -= 20
			dodge_t = 0.22
			invuln = 0.3
			dodge_dir = dir.normalized() if dir.length() > 0.1 else -transform.basis.z
			Audio.sfx("swing", -10)
			if dir.length() > 0.1:
				look_at(global_position + dodge_dir, Vector3.UP)
			rig.dodge(0.5)
	velocity += knock
	knock = knock.move_toward(Vector3.ZERO, delta * 25.0)
	if not is_on_floor():
		velocity.y -= 20.0 * delta
	else:
		velocity.y = 0
	move_and_slide()
	# --- facing / aiming
	var aim_in := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down") if not paused_ui else Vector2.ZERO
	if aim_in.length() > 0.3:
		aim_dir = Vector3(aim_in.x, 0, aim_in.y).rotated(Vector3.UP, game.cam_yaw()).normalized()
	elif not Settings.using_pad and not paused_ui:
		var mp: Variant = game.mouse_ground_point()
		if mp != null:
			var d: Vector3 = mp - global_position
			d.y = 0
			if d.length() > 0.3:
				aim_dir = d.normalized()
	elif dir.length() > 0.2:
		aim_dir = dir.normalized()
	if click_mover and click_mover.face != Vector3.ZERO:
		aim_dir = click_mover.face
	if Settings.using_pad and Settings.get_val("aim_assist", true) and (Input.is_action_pressed("attack") or Input.is_action_pressed("aim")):
		var assist := _aim_assist(aim_dir, 14.0 if is_firearm() else 30.0, float(w.get("range", 2)) + 1.0)
		if assist != Vector3.ZERO:
			aim_dir = aim_dir.slerp(assist, 0.6).normalized()
	var yaw := atan2(-aim_dir.x, -aim_dir.z)
	rotation.y = lerp_angle(rotation.y, yaw, clampf(delta * 16.0, 0, 1))
	rig.aiming = Input.is_action_pressed("aim") and not paused_ui
	# --- actions
	if not paused_ui:
		if _wants_attack() and attack_cd <= 0.0 and reload_t <= 0.0 and searching_t < 0.0 and not game.editor_active():
			_attack()
		if Input.is_action_just_pressed("reload"):
			start_reload()
		if Input.is_action_just_pressed("weapon_next"):
			cycle_weapon(1)
		if Input.is_action_just_pressed("weapon_prev"):
			cycle_weapon(-1)
		if Input.is_action_just_pressed("flashlight"):
			light_on = not light_on
			Audio.ui("ui_move")
		if Input.is_action_just_pressed("quick_use"):
			quick_use()
		if Input.is_action_just_pressed("interact"):
			if searching_t >= 0.0:
				_cancel_search()
			elif interact_target:
				game.on_interact(interact_target, self)
	_update_lights()
	_find_interactable()
	# --- footsteps make a little noise
	var moving := Vector2(velocity.x, velocity.z).length()
	if moving > 0.5:
		step_t -= delta * moving
		if step_t <= 0.0:
			step_t = 1.6
			Audio.sfx("step", -6 if not sprinting else -3, 0.12)
			game.make_noise(global_position, 5.0 if sprinting else 2.0)
	rig.animate(delta, moving / BASE_SPEED)
	# --- needs
	_tick_needs(delta)
	# --- sync
	sync_t -= delta
	if sync_t <= 0.0:
		sync_t = 0.05
		Net.send_player_state({"p": global_position, "y": rotation.y, "m": moving / BASE_SPEED, "sw": rig.swing_t >= 0.0,
			"ai": rig.aiming, "w": current_weapon_id(), "l": light_on, "sid": survivor_id, "d": dead})


## Left mouse moves when click-to-move is on: then attacks come from clicking
## a walker or Shift + click. The pad trigger and the attack key always attack.
func _wants_attack() -> bool:
	if click_mover and click_mover.enabled():
		if click_mover.attack_now:
			return true
		for e in InputMap.action_get_events("attack"):
			if e is InputEventKey and Input.is_physical_key_pressed(e.physical_keycode if e.physical_keycode else e.keycode):
				return true
		return false
	# a click on the action bar (or any on-screen button) isn't a swing
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and get_viewport().gui_get_hovered_control() != null:
		return false
	return Input.is_action_pressed("attack")


func _update_lights() -> void:
	var dark := 1.0 - GameState.daylight()
	lantern.light_energy = lerpf(lantern.light_energy, dark * 1.2, 0.05)
	flashlight.visible = light_on


func _find_interactable() -> void:
	var best: Interactable = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group("interactable"):
		var it := n as Interactable
		if it == null or not it.is_visible_in_tree():
			continue
		var d := global_position.distance_to(it.global_position)
		if d < it.radius and d < best_d:
			best = it
			best_d = d
	interact_target = best


func _aim_assist(dir: Vector3, cone_deg: float, max_range: float) -> Vector3:
	var best := Vector3.ZERO
	var best_score := INF
	for z in get_tree().get_nodes_in_group("damageable"):
		var to: Vector3 = z.global_position - global_position
		to.y = 0
		var d := to.length()
		if d > max_range or d < 0.1:
			continue
		var ang := rad_to_deg(dir.angle_to(to))
		if ang < cone_deg and ang + d * 0.5 < best_score:
			best_score = ang + d * 0.5
			best = to.normalized()
	return best


# ================================================================== combat

func _attack() -> void:
	swings += 1
	if click_mover:
		click_mover.swung()
	var w := weapon()
	var s := state()
	var fatigue_mult := 1.0 if float(s.get("fatigue", 0)) < 80 else 0.75
	if w.has("ammo"):
		var mags: Dictionary = s.get("mags", {})
		var in_mag := int(mags.get(current_weapon_id(), 0))
		if in_mag <= 0:
			attack_cd = 0.4
			Audio.sfx("ui_move", -4)
			start_reload()
			return
		mags[current_weapon_id()] = in_mag - 1
		attack_cd = 1.0 / float(w.get("rate", 1.0))
		_fire(w)
		return
	var cost := float(w.get("stamina", 8))
	if stamina < cost * 0.5:
		attack_cd = 0.3
		return
	stamina -= cost
	var rate := float(w.get("rate", 1.5)) * fatigue_mult * (0.85 + 0.05 * float(sdef.get("skills", {}).get("melee", 2)))
	attack_cd = 1.0 / rate
	rig.swing(min(0.55, 0.9 / rate))
	Audio.sfx("swing", -6)
	game.make_noise(global_position, float(w.get("noise", 2)) * 2.0)
	# resolve the hit slightly into the swing
	var tw := create_tween()
	tw.tween_interval(min(0.18, 0.4 / rate))
	tw.tween_callback(_melee_hit.bind(w))


func _melee_hit(w: Dictionary) -> void:
	if dead:
		return
	var dmg := float(w.get("damage", 10)) * affinity() * (1.0 + 0.08 * float(sdef.get("skills", {}).get("melee", 2)))
	var rng := float(w.get("range", 1.8))
	var arc := float(w.get("arc", 90))
	var fwd := -global_transform.basis.z
	var hit_any := false
	for z in get_tree().get_nodes_in_group("damageable"):
		var to: Vector3 = z.global_position - global_position
		to.y = 0
		if to.length() > rng + 0.4:
			continue
		if rad_to_deg(fwd.angle_to(to)) > arc / 2.0:
			continue
		var crit := 1.0 if randf() > 0.1 else 1.8
		Net.damage_zombie(z.name, dmg * crit, to, float(w.get("knockback", 1.0)))
		game.play_fx("blood", z.global_position + Vector3(0, 1.2, 0), to, true)
		hit_any = true
	if hit_any:
		Audio.sfx("hit", -2)
		game.shake(0.15)
		Settings.rumble(0.3, 0.2, 0.1)
		_wear_weapon()
	else:
		_chop(w, rng, arc, fwd)


## A swing that hits no zombie can bite into a tree in front: axes fell one
## in three swings, other blades and clubs take longer, bare hands can't.
func _chop(w: Dictionary, rng: float, arc: float, fwd: Vector3) -> void:
	var power: float = {"heavy": 1.0, "blade": 0.5, "blunt": 0.34}.get(w.get("class", ""), 0.0)
	if w.get("id", "") == "fists" or power <= 0.0:
		return
	var best: Node3D = null
	var bd := INF
	for t in get_tree().get_nodes_in_group("choppable"):
		var to: Vector3 = t.global_position - global_position
		to.y = 0
		var d := to.length()
		if d > rng + 0.9 or d >= bd:
			continue
		if d > 0.6 and rad_to_deg(fwd.angle_to(to)) > maxf(arc, 120.0) / 2.0:
			continue
		bd = d
		best = t
	if best:
		game.chop_tree(best, power, self)
		_wear_weapon()


func _fire(w: Dictionary) -> void:
	var pellets := int(w.get("pellets", 1))
	var spread := float(w.get("spread", 2)) / maxf(0.5, affinity()) * (0.6 if Input.is_action_pressed("aim") else 1.0)
	spread *= 1.0 - 0.06 * float(sdef.get("skills", {}).get("shooting", 2))
	var dmg := float(w.get("damage", 30)) * affinity() * (1.0 + 0.06 * float(sdef.get("skills", {}).get("shooting", 2)))
	var origin := global_position + Vector3(0, 1.35, 0) - global_transform.basis.z * 0.5
	var fwd := -global_transform.basis.z
	var space := get_world_3d().direct_space_state
	for i in pellets:
		var dir := fwd.rotated(Vector3.UP, deg_to_rad(randf_range(-spread, spread)))
		var to := origin + dir * float(w.get("range", 20))
		var pierce := int(w.get("pierce", 1))
		var exclude: Array[RID] = [get_rid()]
		var end_point := to
		while pierce > 0:
			var q := PhysicsRayQueryParameters3D.create(origin, to, 1 | 4)
			q.exclude = exclude
			var res := space.intersect_ray(q)
			if res.is_empty():
				break
			end_point = res["position"]
			var col: Object = res["collider"]
			if col and col.is_in_group("damageable"):
				Net.damage_zombie(col.name, dmg, dir, float(w.get("knockback", 1.0)))
				game.play_fx("blood", end_point, dir, true)
				exclude.append(col.get_rid())
				pierce -= 1
			else:
				game.play_fx("spark", end_point, dir, true)
				break
		game.play_fx("tracer", origin, end_point - origin, true)
	var snd := "gunshot"
	match w.get("model", ""):
		"shotgun": snd = "shotgun"
		"crossbow": snd = "bow"
	Audio.sfx(snd, -3 if snd != "bow" else -6)
	if snd != "bow":
		game.play_fx("muzzle", origin, fwd, true)
		game.shake(0.3 if snd == "shotgun" else 0.2)
		Settings.rumble(0.5, 0.6, 0.15)
	game.make_noise(global_position, float(w.get("noise", 25)))


func start_reload() -> void:
	var w := weapon()
	if not w.has("ammo") or reload_t > 0.0:
		return
	var s := state()
	var mags: Dictionary = s.get("mags", {})
	var have := int(s.get("pack", {}).get(w["ammo"], 0))
	if have <= 0 or int(mags.get(current_weapon_id(), 0)) >= int(w.get("mag", 1)):
		if have <= 0:
			GameState.notify.emit("No %s." % Content.item_name(w["ammo"]), "warn")
		return
	reload_t = float(w.get("reload", 2.0)) * float(sdef.get("trait", {}).get("reload_mult", 1.0))
	Audio.sfx("hammer", -10)
	rig.reload(reload_t)


func _finish_reload() -> void:
	var w := weapon()
	if not w.has("ammo"):
		return
	var s := state()
	var pack: Dictionary = s["pack"]
	var mags: Dictionary = s["mags"]
	var need := int(w.get("mag", 1)) - int(mags.get(current_weapon_id(), 0))
	var take := mini(need, int(pack.get(w["ammo"], 0)))
	pack[w["ammo"]] = int(pack.get(w["ammo"], 0)) - take
	if pack[w["ammo"]] <= 0:
		pack.erase(w["ammo"])
	mags[current_weapon_id()] = int(mags.get(current_weapon_id(), 0)) + take
	Audio.sfx("hammer", -6)


func _wear_weapon() -> void:
	var w := weapon()
	var dmax := int(w.get("durability", -1))
	if dmax <= 0:
		return
	var s := state()
	var dur: Dictionary = s.get("durability", {})
	var wid := current_weapon_id()
	dur[wid] = int(dur.get(wid, dmax)) - 1
	if dur[wid] <= 0:
		var ws: Array = s["weapons"]
		ws.erase(wid)
		dur.erase(wid)
		s["equipped"] = 0
		GameState.notify.emit("Your %s broke!" % w.get("name", wid), "danger")
		refresh_weapon()
	elif dur[wid] == 10:
		GameState.notify.emit("Your %s is about to break." % w.get("name", wid), "warn")


func cycle_weapon(step: int) -> void:
	var s := state()
	var ws: Array = s.get("weapons", [])
	if ws.size() <= 1:
		return
	s["equipped"] = posmod(int(s.get("equipped", 0)) + step, ws.size())
	reload_t = 0.0
	refresh_weapon()
	Audio.ui("ui_move")


func local_hit(amount: float, from: Vector3) -> void:
	if dead or invuln > 0.0 or DevConsole.god:
		return
	var s := state()
	s["hp"] = float(s.get("hp", max_hp)) - amount
	rig.hit_react()
	var away := global_position - from
	away.y = 0
	knock = away.normalized() * 4.0
	game.shake(0.35)
	game.damage_flash()
	Settings.rumble(0.6, 0.9, 0.25)
	Audio.sfx("hit", 0)
	_cancel_search()
	if float(s["hp"]) <= 0.0:
		_die()


func knockback(v: Vector3) -> void:
	knock = v


func explosion_hit(amount: float, from: Vector3) -> void:
	local_hit(amount, from)


func _die() -> void:
	dead = true
	rig.die()
	state()["hp"] = 0.0
	Net.send_player_state({"p": global_position, "y": rotation.y, "m": 0.0, "d": true, "sid": survivor_id})
	died.emit()


# ================================================================== needs & items

func _tick_needs(delta: float) -> void:
	needs_t += delta
	if needs_t < 1.0:
		return
	var game_minutes := needs_t * float(Content.calendar()["minutes_per_real_second"])
	needs_t = 0.0
	var hours := game_minutes / 60.0
	var s := state()
	var sea := GameState.season()
	var mods: Dictionary = sdef.get("trait", {})
	s["hunger"] = clampf(float(s.get("hunger", 80)) - hours * 2.2 * float(sea.get("hunger_mult", 1.0)) * float(mods.get("hunger_rate", 1.0)), 0, 100)
	s["thirst"] = clampf(float(s.get("thirst", 80)) - hours * 3.0 * float(sea.get("thirst_mult", 1.0)), 0, 100)
	s["fatigue"] = clampf(float(s.get("fatigue", 10)) + hours * 2.4 * float(sea.get("fatigue_mult", 1.0)), 0, 100)
	var cold := float(sea.get("cold_per_hour", 0.0))
	if GameState.is_night():
		cold *= 1.6
	if GameState.weather in ["snow", "rain"]:
		cold *= 1.3
	elif GameState.weather == "blizzard":
		cold *= 2.2
	near_fire = game.near_heat(global_position)
	if near_fire:
		s["warmth"] = clampf(float(s.get("warmth", 100)) + hours * 40.0, 0, 100)
	else:
		s["warmth"] = clampf(float(s.get("warmth", 100)) - hours * cold + (hours * 3.0 if cold <= 0.5 else 0.0), 0, 100)
	var hurt := 0.0
	if s["hunger"] <= 0:
		hurt += 3.0 * hours
	if s["thirst"] <= 0:
		hurt += 5.0 * hours
	if s["warmth"] <= 0:
		hurt += 6.0 * hours
	if s["fatigue"] >= 100:
		hurt += 1.0 * hours
	if hurt > 0.0:
		s["hp"] = float(s.get("hp", max_hp)) - hurt
		if float(s["hp"]) <= 0:
			_die()
	else:
		# well fed and watered heals you, faster the fuller you are, and the
		# body burns food (and some water) to do it
		var fed := minf(float(s["hunger"]), float(s["thirst"]))
		var hp_now := float(s.get("hp", max_hp))
		if hp_now < max_hp and fed > 30.0:
			var rate := 1.0 if fed < 60.0 else lerpf(3.0, 16.0, (fed - 60.0) / 40.0)
			var healed := minf(max_hp - hp_now, rate * hours)
			s["hp"] = hp_now + healed
			if fed >= 60.0:
				s["hunger"] = maxf(0.0, float(s["hunger"]) - healed * 0.12)
				s["thirst"] = maxf(0.0, float(s["thirst"]) - healed * 0.05)
	if not Net.is_host():
		GameState.req("push_survivor", [survivor_id, s])


func pack_weight() -> float:
	var w := 0.0
	for it in state().get("pack", {}).keys():
		w += float(Content.item(it).get("weight", 0.5)) * int(state()["pack"][it])
	return w


## How much you can carry: your own knack for packing plus the backpack you
## wear (GameState.carry_capacity).
func pack_capacity() -> float:
	return GameState.carry_capacity(survivor_id)


## The backpack you wear, by name ("Old Bag" before you've made one).
func pack_name() -> String:
	var b := GameState.backpack_of(survivor_id)
	return Content.item_name(b) if b != "" else "Old Bag"


func add_to_pack(item: String, count: int) -> int:
	## returns how many fit
	var def := Content.item(item)
	var s := state()
	if def.get("category") == "weapon":
		var ws: Array = s.get("weapons", [])
		if ws.has(item):
			s["pack"]["scrap"] = int(s["pack"].get("scrap", 0)) + 1
			return 1
		if ws.size() < 3:
			ws.append(item)
			s["mags"][item] = int(Content.weapon(item).get("mag", 0))
			refresh_weapon()
			return 1
		s["pack"][item] = int(s["pack"].get(item, 0)) + 1  # stored as an item, deposit at home
		return 1
	var unit := float(def.get("weight", 0.5))
	var free := pack_capacity() - pack_weight()
	var fit := count if unit <= 0.0 else mini(count, int(floor(free / unit)))
	if fit > 0:
		s["pack"][item] = int(s["pack"].get(item, 0)) + fit
	return fit


func use_item(item: String) -> bool:
	var s := state()
	var pack: Dictionary = s.get("pack", {})
	if int(pack.get(item, 0)) <= 0:
		return false
	var def := Content.item(item)
	if def.has("capacity"):
		# a backpack: put it on (the one you wore goes into the pack)
		if GameState.wear_backpack(survivor_id, item):
			GameState.notify.emit("Wearing the %s: you can carry %s." % [def.get("name", item), GameState.weight_text(pack_capacity())], "item")
			if not Net.is_host():
				GameState.req("push_survivor", [survivor_id, s])
			return true
		return false
	if not def.get("category") in ["food", "drink", "medical"]:
		return false
	pack[item] = int(pack[item]) - 1
	if pack[item] <= 0:
		pack.erase(item)
	GameState.apply_consumable(survivor_id, item)
	Audio.sfx("drink" if def.get("category") == "drink" else "eat", -4)
	GameState.notify.emit("Used %s" % def.get("name", item), "item")
	return true


## The item quick use ({quick_use}, D-pad left) reaches for: the one you
## picked in the pack (state "quick"), while you still carry it.
func quick_item() -> String:
	var q: String = state().get("quick", "")
	return q if q != "" and int(state().get("pack", {}).get(q, 0)) > 0 else ""


func set_quick_item(item: String) -> void:
	state()["quick"] = item


## Can this be eaten, drunk or used on yourself?
static func usable(item: String) -> bool:
	var d := Content.item(item)
	for k in ["health", "hunger", "thirst", "warmth", "fatigue"]:
		if d.has(k):
			return true
	return false


func quick_use() -> void:
	## Use the picked quick item; with none picked (or none left), whatever
	## is most needed from the backpack.
	var s := state()
	var pack: Dictionary = s.get("pack", {})
	var picked := quick_item()
	if picked != "":
		use_item(picked)
		if int(pack.get(picked, 0)) <= 0:
			GameState.notify.emit("That was your last %s." % Content.item_name(picked), "warn")
		return
	# nothing picked: the slot is first aid, so it only ever heals (food and
	# water have their own rings beside the bar)
	if hp() >= max_hp - 0.5:
		GameState.notify.emit("You're not hurt. To use something else here, pick it in your pack (%s)." % Settings.prompt("ui_alt2"), "warn")
		return
	if not consume_best("health"):
		GameState.notify.emit("No bandages or medicine in your pack.", "warn")


## Eat, drink or treat yourself with the one item in the pack that gives the
## most of this need ("health", "hunger" or "thirst"); medicine for health,
## food for hunger, drinks for thirst. Returns whether something was used.
func consume_best(need: String) -> bool:
	var pack: Dictionary = state().get("pack", {})
	var cat: String = {"health": "medical", "hunger": "food", "thirst": "drink"}.get(need, "")
	var best := ""
	var best_v := 0.0
	for it in pack.keys():
		var d := Content.item(it)
		if d.get("category", "") != cat or int(pack[it]) <= 0:
			continue
		var v := float(d.get(need, 0))
		if v > best_v:
			best_v = v
			best = it
	return best != "" and use_item(best)


# ================================================================== searching containers

func begin_search(it: Interactable, seconds: float, hold := false) -> void:
	searching = it
	searching_t = 0.0
	set_meta("search_len", seconds)
	set_meta("search_hold", hold)
	set_meta("search_fx", 0.0)
	rig.gesture("Interact" if hold or seconds <= 1.2 else "Chest_Open", seconds, true)
	game.make_noise(global_position, 3.0)


func _tick_search(delta: float) -> void:
	var hold: bool = get_meta("search_hold", false)
	if hold:
		# burning a nest: keep holding interact and stay put
		var mv := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if not Input.is_action_pressed("interact") or mv.length() > 0.5 or searching == null or not is_instance_valid(searching) \
				or global_position.distance_to(searching.global_position) > searching.radius + 0.5:
			_cancel_search()
			return
		var fx := float(get_meta("search_fx", 0.0)) - delta
		if fx <= 0.0:
			fx = 0.45
			game.play_fx("spark", searching.global_position + Vector3(randf_range(-0.8, 0.8), 0.5, randf_range(-0.8, 0.8)), Vector3.UP, true)
		set_meta("search_fx", fx)
	searching_t += delta
	var length := float(get_meta("search_len", 2.0))
	game.hud_progress(searching_t / length, "Burning the nest... keep holding" if hold else "Searching...")
	if searching_t >= length:
		var it := searching
		_cancel_search()
		if it and is_instance_valid(it):
			if hold:
				game.finish_burn_nest(it)
			else:
				Net.request_loot(it.id)


func _cancel_search() -> void:
	searching_t = -1.0
	searching = null
	set_meta("search_hold", false)
	game.hud_progress(-1.0, "")


# ================================================================== puppet

func apply_net(st: Dictionary) -> void:
	net_state = st
	net_pos = st.get("p", net_pos)
	net_yaw = float(st.get("y", net_yaw))
	if st.get("sw", false) and rig.swing_t < 0.0:
		rig.swing(0.4)
	rig.aiming = st.get("ai", false)
	light_on = st.get("l", false)
	if st.has("w") and st["w"] != get_meta("w", ""):
		set_meta("w", st["w"])
		var w := Content.weapon(st["w"])
		rig.set_weapon(w.get("model", "none"), w.has("ammo"))
	if st.get("d", false) and not dead:
		dead = true
		rig.die()


func _puppet(delta: float) -> void:
	if net_pos == Vector3.ZERO:
		return
	global_position = global_position.lerp(net_pos, clampf(delta * 12.0, 0, 1))
	rotation.y = lerp_angle(rotation.y, net_yaw, clampf(delta * 12.0, 0, 1))
	rig.animate(delta, float(net_state.get("m", 0.0)))
	flashlight.visible = light_on
	lantern.light_energy = (1.0 - GameState.daylight()) * 1.0
