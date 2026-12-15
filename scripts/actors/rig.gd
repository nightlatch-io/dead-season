class_name HumanoidRig
extends Node3D
## A survivor or zombie body. Uses the skinned, motion-captured CharModel
## (Quaternius CC0 characters + Universal Animation Library) when the assets
## are present, and falls back to the old primitive rig otherwise (that path
## is kept for headless tests and mods that strip the models).
## Faces -Z like look_at().

var hips: Node3D
var spine: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var hand_r: Node3D
var weapon_holder: Node3D
var weapon_node: Node3D
var zombie := false
var phase := 0.0
var swing_t := -1.0
var swing_len := 0.4
var flinch := 0.0
var aiming := false
var firearm := false
var dead := false
var lean := 0.0
var _seed := 0.0
var model: CharModel
var weapon_kind := "none"
var _swing_i := 0
var _was_aiming := false

const HAIRS_M := ["Hair_SimpleParted", "Hair_Buzzed", "", "Hair_SimpleParted", "Hair_Buzzed"]
const HAIRS_F := ["Hair_Long", "Hair_Buns", "Hair_BuzzedFemale", "Hair_Long"]


func build(colors: Dictionary, is_zombie := false, scale_f := 1.0, seed_v := 0, look := {}) -> void:
	zombie = is_zombie
	_seed = float(seed_v % 1000) * 0.37
	if not CharModel.available() or DisplayServer.get_name() == "headless":
		_build_procedural(colors, is_zombie, scale_f, seed_v)
		return
	scale = Vector3.ONE * scale_f
	var l := look.duplicate() if not look.is_empty() else HumanoidRig.random_look(seed_v, is_zombie)
	if colors.has("hair") and not l.has("hair_tint"):
		l["hair_tint"] = Content.color(colors["hair"]).lightened(0.15) * 1.6
	if not is_zombie and colors.has("skin") and not l.has("skin_tint"):
		# the base texture is a light skin tone: scale it toward this survivor's
		var sk := Content.color(colors["skin"])
		l["skin_tint"] = Color(clampf(sk.r / 0.84, 0.3, 1.15), clampf(sk.g / 0.66, 0.3, 1.15), clampf(sk.b / 0.54, 0.3, 1.15))
	if is_zombie:
		var r := RandomNumberGenerator.new()
		r.seed = seed_v
		var sk := Content.color(colors.get("skin", "#7c8a6a"))
		l["skin_tint"] = Color(sk.r * 1.15, sk.g * 1.15, sk.b * 1.15)
		var c := Content.color(colors.get("cloth", "#4a4038"))
		l["tint"] = Color(0.55, 0.52, 0.48).lerp(c * 1.6, 0.35) * r.randf_range(0.8, 1.0)
		l["hair_tint"] = Color(0.45, 0.43, 0.4)
	model = CharModel.new()
	add_child(model)
	model.build(l, is_zombie)
	weapon_holder = model.weapon_socket


## Deterministic look for anyone without one in their data.
static func random_look(seed_v: int, is_zombie := false) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var female := r.randf() < 0.45
	var look := {"body": "Female" if female else "Male", "outfit": "Peasant" if r.randf() < 0.65 else "Ranger",
		"variant": r.randi_range(1, 3)}
	var hairs: Array = HAIRS_F if female else HAIRS_M
	look["hair"] = hairs[r.randi() % hairs.size()]
	if not female and r.randf() < 0.4:
		look["beard"] = true
	return look


func set_weapon(model_id: String, is_firearm: bool) -> void:
	firearm = is_firearm
	weapon_kind = model_id
	if model == null:
		_set_weapon_procedural(model_id, is_firearm)
		return
	if weapon_node:
		weapon_node.queue_free()
		weapon_node = null
	weapon_node = WeaponModels.build(model_id)
	if weapon_node and weapon_holder:
		weapon_holder.add_child(weapon_node)


func swing(duration := 0.4) -> void:
	swing_t = 0.0
	swing_len = max(0.15, duration)
	if model == null:
		_swing_procedural(duration)
		return
	_swing_i += 1
	var clip := "Sword_Regular_A"
	if zombie:
		clip = "Zombie_Scratch"
		model.upper(clip, maxf(duration * 1.6, 0.6))
		return
	match weapon_kind:
		"none", "":
			clip = "Punch_Jab" if _swing_i % 2 == 0 else "Punch_Cross"
		"knife", "machete":
			clip = "Sword_Regular_A" if _swing_i % 2 == 0 else "Sword_Regular_B"
		"bat", "pipe":
			clip = "Melee_Hook" if _swing_i % 2 == 0 else "Sword_Regular_B"
		"axe", "pitchfork":
			clip = "Sword_Attack"
		_:
			if firearm or weapon_kind == "crossbow":
				clip = "Pistol_Shoot"
	model.upper(clip, maxf(duration, 0.25) if clip != "Sword_Attack" else maxf(duration * 1.4, 0.5))


func hit_react() -> void:
	if model == null:
		_hit_procedural()
		return
	flinch = 1.0
	model.upper("Hit_Chest" if randf() < 0.5 else "Hit_Head", 0.3)


func heavy_hit() -> void:
	if model:
		model.full("Hit_Knockback", 0.7)
	else:
		hit_react()


func dodge(duration := 0.45) -> void:
	if model:
		model.full("Roll", duration)


func reload(duration := 1.0) -> void:
	if model:
		model.upper("Pistol_Reload", duration)


func gesture(clip: String, duration := -1.0, full_body := false) -> void:
	if model:
		if full_body:
			model.full(clip, duration)
		else:
			model.upper(clip, duration)


func die(impulse := Vector3.ZERO) -> void:
	if model == null:
		_die_procedural()
		return
	dead = true
	if weapon_node and is_instance_valid(weapon_node):
		weapon_node.visible = false
	var use_ragdoll: bool = impulse != Vector3.ZERO and bool(Settings.get_val("ragdolls", true))
	if not (use_ragdoll and model.ragdoll(impulse)):
		model.die()


func sink() -> void:
	if model:
		model.ragdoll_sink()


func animate(delta: float, speed_ratio: float) -> void:
	if model == null:
		_animate_procedural(delta, speed_ratio)
		return
	if dead:
		return
	flinch = move_toward(flinch, 0.0, delta * 4.0)
	if swing_t >= 0.0:
		swing_t += delta
		if swing_t >= swing_len:
			swing_t = -1.0
	model.set_locomotion(speed_ratio, delta)
	var aim_now := aiming and firearm
	model.set_aim(1.0 if aim_now else 0.0)


func _build_procedural(colors: Dictionary, is_zombie := false, scale_f := 1.0, seed_v := 0) -> void:
	zombie = is_zombie
	_seed = float(seed_v % 1000) * 0.37
	scale = Vector3.ONE * scale_f
	var coat := Content.color(colors.get("coat", colors.get("cloth", "#4a4038")))
	var pants := Content.color(colors.get("pants", "#2a2620"))
	var skin_c := Content.color(colors.get("skin", "#c8a080"))
	var hair_c := Content.color(colors.get("hair", "#2a1a10"))
	if is_zombie:
		pants = coat.darkened(0.3)
	var m_coat := Mats.cloth(coat)
	var m_pants := Mats.cloth(pants)
	var m_skin := Mats.skin(skin_c)
	var m_boot := Mats.painted("boot", Color(0.14, 0.1, 0.07), Color(0.08, 0.06, 0.05), {"grime": 0.4, "snow_cover": 0.3})
	var r := RandomNumberGenerator.new()
	r.seed = seed_v

	hips = Node3D.new()
	hips.position = Vector3(0, 0.95, 0)
	add_child(hips)
	Props.box(hips, Vector3(0.42, 0.2, 0.24), Vector3(0, 0, 0), m_pants)
	Props.box(hips, Vector3(0.44, 0.06, 0.26), Vector3(0, 0.1, 0), Mats.painted("belt", Color(0.2, 0.14, 0.08), null, {"grime": 0.2}))

	leg_l = _limb(hips, Vector3(-0.12, -0.05, 0), 0.085, 0.88, m_pants, m_boot)
	leg_r = _limb(hips, Vector3(0.12, -0.05, 0), 0.085, 0.88, m_pants, m_boot)

	spine = Node3D.new()
	spine.position = Vector3(0, 0.1, 0)
	hips.add_child(spine)
	var torso := CapsuleMesh.new()
	torso.radius = 0.24
	torso.height = 0.72
	Props.mi(spine, torso, Vector3(0, 0.33, 0), m_coat, Vector3.ZERO, Vector3(1.0, 1.0, 0.68))
	# coat skirt + collar + pack for detail
	Props.box(spine, Vector3(0.5, 0.35, 0.3), Vector3(0, -0.12, 0), m_coat)
	Props.box(spine, Vector3(0.36, 0.08, 0.28), Vector3(0, 0.66, 0), Mats.cloth(coat.darkened(0.3)))
	if not is_zombie:
		Props.box(spine, Vector3(0.34, 0.42, 0.18), Vector3(0, 0.35, 0.22), Mats.cloth(Color(0.3, 0.26, 0.18)))
		Props.box(spine, Vector3(0.36, 0.05, 0.22), Vector3(0, 0.58, 0.22), Mats.painted("strap", Color(0.22, 0.15, 0.1), null, {"grime": 0.3}))
	else:
		# torn cloth and wounds
		for i in 3:
			Props.box(spine, Vector3(r.randf_range(0.1, 0.2), r.randf_range(0.2, 0.35), 0.04), Vector3(r.randf_range(-0.2, 0.2), r.randf_range(-0.2, 0.0), -0.16), m_coat, Vector3(0, 0, r.randf_range(-25, 25)))
		Props.sphere(spine, 0.1, Vector3(r.randf_range(-0.12, 0.12), 0.35, -0.16), Mats.blood(), Vector3(1.2, 1.5, 0.4), 6)

	head = Node3D.new()
	head.position = Vector3(0, 0.78, 0)
	spine.add_child(head)
	Props.cyl(head, 0.07, 0.08, 0.14, Vector3(0, -0.05, 0), m_skin)
	Props.sphere(head, 0.15, Vector3(0, 0.12, 0), m_skin, Vector3(0.92, 1.05, 1.0), 12)
	if not is_zombie or r.randf() < 0.6:
		Props.sphere(head, 0.155, Vector3(0, 0.17, 0.02), Mats.cloth(hair_c), Vector3(0.98, 0.8, 1.02), 10)
	# eyes
	var eye_m := Mats.glow(Color(0.75, 0.85, 0.4), 1.2) if is_zombie else Mats.dark()
	for x in [-0.05, 0.05]:
		Props.sphere(head, 0.022, Vector3(x, 0.14, -0.135), eye_m, Vector3.ONE, 6)
	if is_zombie:
		Props.box(head, Vector3(0.09, 0.03, 0.02), Vector3(0, 0.05, -0.14), Mats.blood())

	arm_l = _limb(spine, Vector3(-0.3, 0.6, 0), 0.07, 0.72, m_coat, m_skin, true)
	arm_r = _limb(spine, Vector3(0.3, 0.6, 0), 0.07, 0.72, m_coat, m_skin, true)
	hand_r = arm_r.get_node("End")
	weapon_holder = Node3D.new()
	hand_r.add_child(weapon_holder)


func _limb(parent: Node3D, at: Vector3, radius: float, length: float, m_upper: Material, m_end: Material, is_arm := false) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	parent.add_child(pivot)
	var cap := CapsuleMesh.new()
	cap.radius = radius
	cap.height = length
	cap.radial_segments = 8
	cap.rings = 2
	Props.mi(pivot, cap, Vector3(0, -length / 2, 0), m_upper)
	var end := Node3D.new()
	end.name = "End"
	end.position = Vector3(0, -length + 0.02, 0)
	pivot.add_child(end)
	if is_arm:
		Props.sphere(end, radius * 1.15, Vector3.ZERO, m_end, Vector3.ONE, 8)
	else:
		Props.box(end, Vector3(radius * 2.2, 0.12, radius * 3.4), Vector3(0, 0.02, -0.06), m_end)
	return pivot


func _set_weapon_procedural(model: String, is_firearm: bool) -> void:
	firearm = is_firearm
	if weapon_node:
		weapon_node.queue_free()
		weapon_node = null
	weapon_node = WeaponModels.build(model)
	if weapon_node:
		weapon_holder.add_child(weapon_node)


func _swing_procedural(duration := 0.4) -> void:
	swing_t = 0.0
	swing_len = max(0.15, duration)


func _hit_procedural() -> void:
	flinch = 1.0


func _die_procedural() -> void:
	dead = true
	var tw := create_tween()
	var side := 1.0 if randf() < 0.5 else -1.0
	tw.tween_property(self, "rotation:x", deg_to_rad(-85.0) * (1.0 if zombie else 1.0), 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "rotation:z", deg_to_rad(10.0) * side, 0.6)
	tw.parallel().tween_property(self, "position:y", 0.15, 0.6)


## speed_ratio 0..1+ (how fast we're moving relative to walk speed)
func _animate_procedural(delta: float, speed_ratio: float) -> void:
	if dead or hips == null:
		return
	var t := Time.get_ticks_msec() / 1000.0 + _seed
	phase += delta * (4.0 + 6.0 * speed_ratio) * (0.6 if zombie else 1.0)
	var stride := clampf(speed_ratio, 0.0, 1.4)
	var s := sin(phase)
	leg_l.rotation.x = s * 0.6 * stride
	leg_r.rotation.x = -s * 0.6 * stride
	hips.position.y = 0.95 + absf(cos(phase)) * 0.05 * stride
	flinch = move_toward(flinch, 0.0, delta * 4.0)
	if zombie:
		# arms reaching, lurching gait, lolling head
		arm_l.rotation.x = deg_to_rad(75 + sin(t * 2.0) * 8)
		arm_r.rotation.x = deg_to_rad(70 + cos(t * 1.7) * 10)
		arm_l.rotation.z = deg_to_rad(-8)
		arm_r.rotation.z = deg_to_rad(8)
		spine.rotation.x = deg_to_rad(-14 - flinch * 20)
		spine.rotation.z = sin(phase * 0.5) * 0.12
		head.rotation.z = sin(t * 0.9) * 0.3
		head.rotation.x = deg_to_rad(10)
		if swing_t >= 0.0:
			swing_t += delta
			var k := swing_t / swing_len
			arm_l.rotation.x = deg_to_rad(lerpf(120, 60, k))
			arm_r.rotation.x = deg_to_rad(lerpf(120, 60, k))
			spine.rotation.x = deg_to_rad(lerpf(-5, -30, sin(k * PI)))
			if k >= 1.0:
				swing_t = -1.0
		return
	spine.rotation.x = deg_to_rad(-4 - 8 * stride - flinch * 15) + lean
	head.rotation.x = 0.0
	if firearm and aiming:
		arm_r.rotation = Vector3(deg_to_rad(85), 0, deg_to_rad(-5))
		arm_l.rotation = Vector3(deg_to_rad(80), deg_to_rad(-25), deg_to_rad(20))
		weapon_holder.rotation = Vector3(deg_to_rad(-85), 0, 0)
		spine.rotation.y = 0.0
	elif swing_t >= 0.0:
		swing_t += delta
		var k := clampf(swing_t / swing_len, 0, 1)
		# wind up (0-0.3), strike (0.3-0.6), recover
		var ang: float
		if k < 0.3:
			ang = lerpf(20, 150, k / 0.3)
		elif k < 0.6:
			ang = lerpf(150, -10, (k - 0.3) / 0.3)
		else:
			ang = lerpf(-10, 20, (k - 0.6) / 0.4)
		arm_r.rotation = Vector3(deg_to_rad(ang), 0, deg_to_rad(-10))
		spine.rotation.y = deg_to_rad(lerpf(25, -30, smoothstep(0.2, 0.6, k)))
		arm_l.rotation = Vector3(-s * 0.3, 0, deg_to_rad(10))
		weapon_holder.rotation = Vector3(deg_to_rad(-70 if not firearm else -85), 0, 0)
		if k >= 1.0:
			swing_t = -1.0
	else:
		arm_l.rotation = Vector3(-s * 0.55 * stride, 0, deg_to_rad(6))
		arm_r.rotation = Vector3(s * 0.45 * stride + (deg_to_rad(20) if not firearm else deg_to_rad(10)), 0, deg_to_rad(-6))
		weapon_holder.rotation = Vector3(deg_to_rad(-70 if not firearm else -80), 0, 0)
		spine.rotation.y = lerpf(spine.rotation.y, 0.0, delta * 8.0)
		# idle breathing
		spine.position.y = 0.1 + sin(t * 1.6) * 0.008
