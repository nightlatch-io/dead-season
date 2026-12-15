class_name CharModel
extends Node3D
## Skinned, animated character built from the Quaternius Universal Base
## Characters (CC0), the Modular Character Outfits (CC0) and the Universal
## Animation Library 1 + 2 (CC0). All share one 65-bone skeleton, so any outfit,
## hairstyle and animation fit any body.
##
## Animation is an AnimationTree built in code:
##   locomotion blend space (idle / walk / jog / sprint, or the zombie set)
##   -> aim blend (upper body holds a pistol pose)
##   -> upper-body one-shot (swings, shots, reloads, scratches, flinches)
##   -> full-body one-shot (dodge roll, heavy knockback)
##   -> alive / dead transition (death pose holds).
## Faces -Z like look_at(); the source models face +Z so the mesh is turned.

const BASE := "res://assets/models/chars/base/Superhero_%s_FullBody.gltf"
const OUTFIT := "res://assets/models/chars/outfits/%s_%s.gltf"
const OUTFIT_TEX := "res://assets/models/chars/outfits/T_%s%s_BaseColor.png"
const HAIR := "res://assets/models/chars/hair/%s.gltf"
const ANIM_LIBS := ["res://assets/models/anims/UAL1_Standard.glb", "res://assets/models/anims/UAL2_Standard.glb"]

const UPPER_BONES := ["spine_01", "spine_02", "spine_03", "neck_01", "Head", "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
	"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"]

static var _lib: AnimationLibrary
static var _scenes: Dictionary = {}
static var _mat_cache: Dictionary = {}

var root_scene: Node3D
var skeleton: Skeleton3D
var tree: AnimationTree
var hand_r: BoneAttachment3D
var weapon_socket: Node3D
var zombie := false
var _upper_anim: AnimationNodeAnimation
var _full_anim: AnimationNodeAnimation
var _death_anim: AnimationNodeAnimation
var _speed := 0.0


static func available() -> bool:
	return ResourceLoader.exists(ANIM_LIBS[0]) and ResourceLoader.exists(BASE % "Male")


static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path) if ResourceLoader.exists(path) else null
	return _scenes[path]


## One merged library with every UAL clip, loops set on the *_Loop clips.
static func library() -> AnimationLibrary:
	if _lib:
		return _lib
	_lib = AnimationLibrary.new()
	for p in ANIM_LIBS:
		var ps := _scene(p)
		if ps == null:
			continue
		var inst := ps.instantiate()
		var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
		if ap:
			for n in ap.get_animation_list():
				if n == "A_TPose" or _lib.has_animation(n):
					continue
				var a: Animation = ap.get_animation(n).duplicate()
				# the importer strips "_Loop" from names and already marks those clips looping
				_lib.add_animation(n, a)
		inst.free()
	return _lib


## look: {"body": "Male"|"Female", "outfit": "Peasant"|"Ranger", "variant": 1..3,
##        "hair": "Hair_Beard"..., "beard": bool, "tint": Color (clothes), "skin_tint": Color}
func build(look: Dictionary, is_zombie := false) -> void:
	zombie = is_zombie
	var body: String = look.get("body", "Male")
	var base := _scene(BASE % body)
	if base == null:
		return
	root_scene = base.instantiate()
	root_scene.rotation.y = PI
	add_child(root_scene)
	skeleton = root_scene.find_child("Skeleton3D", true, false)
	# The outfits carry their own arms, legs and torso (with skin where it
	# shows), so only the head and neck of the base body are kept.
	for mi in skeleton.find_children("*", "MeshInstance3D", true, false):
		if mi.name.begins_with("SuperHero") or mi.name.begins_with("Superhero"):
			mi.mesh = _head_only(mi.mesh, skeleton, body)
	var outfit: String = look.get("outfit", "Peasant")
	var variant := int(look.get("variant", 1))
	var ops := _scene(OUTFIT % [body, outfit])
	if ops:
		_graft(ops, look, variant, outfit)
	for h in [look.get("hair", ""), "Hair_Beard" if look.get("beard", false) else ""]:
		if h != "":
			var hs := _scene(HAIR % h)
			if hs:
				_graft(hs, look, 1, "")
	_style_materials(look)
	# weapon socket: oriented from the rest pose so weapons (built along -Z
	# from the grip) come out of the fist on the thumb side.
	hand_r = BoneAttachment3D.new()
	hand_r.bone_name = "hand_r"
	skeleton.add_child(hand_r)
	weapon_socket = Node3D.new()
	hand_r.add_child(weapon_socket)
	var hb := skeleton.find_bone("hand_r")
	var mb := skeleton.find_bone("middle_01_r")
	var tb := skeleton.find_bone("thumb_02_r")
	if hb >= 0 and mb >= 0 and tb >= 0:
		var hx := skeleton.get_bone_global_rest(hb)
		var inv := hx.affine_inverse()
		var f := (inv * skeleton.get_bone_global_rest(mb).origin)
		var t := (inv * skeleton.get_bone_global_rest(tb).origin)
		var fd := f.normalized()
		var td := (t - fd * t.dot(fd)).normalized()
		var z := -td
		var x := fd
		var y := z.cross(x).normalized()
		x = y.cross(z).normalized()
		weapon_socket.transform = Transform3D(Basis(x, y, z), f * 0.85 + td * 0.01)
	_setup_anim()


static var _heads: Dictionary = {}


## Keeps the triangles of a skinned mesh that are mostly weighted to the head
## and neck bones. Cached per body type.
static func _head_only(src: Mesh, sk: Skeleton3D, key: String) -> Mesh:
	if _heads.has(key):
		return _heads[key]
	var keep_bones := {}
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n in ["Head", "neck_01"] or sk.get_bone_parent(i) == sk.find_bone("Head"):
			keep_bones[i] = true
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		var arr: Array = src.surface_get_arrays(si)
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var nverts: int = arr[Mesh.ARRAY_VERTEX].size()
		if bones.is_empty() or nverts == 0:
			continue
		var per := bones.size() / nverts
		var headish := PackedByteArray()
		headish.resize(nverts)
		for v in nverts:
			var w := 0.0
			for k in per:
				if keep_bones.has(bones[v * per + k]):
					w += weights[v * per + k]
			headish[v] = 1 if w > 0.5 else 0
		var nidx := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			if headish[idx[t]] and headish[idx[t + 1]] and headish[idx[t + 2]]:
				nidx.append(idx[t]); nidx.append(idx[t + 1]); nidx.append(idx[t + 2])
		if nidx.is_empty():
			continue
		arr[Mesh.ARRAY_INDEX] = nidx
		for c in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
			arr[c] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, (src.surface_get_format(si) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS))
		out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(si))
	_heads[key] = out
	return out


## Moves an outfit / hair scene's meshes onto our skeleton.
func _graft(ps: PackedScene, look: Dictionary, variant: int, outfit: String) -> void:
	var inst := ps.instantiate()
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var skin := m.skin
		m.get_parent().remove_child(m)
		m.owner = null
		skeleton.add_child(m)
		m.skin = skin
		m.skeleton = NodePath("..")
		if outfit != "" and variant > 1:
			var tex_path := OUTFIT_TEX % [outfit, "_%d" % variant]
			if ResourceLoader.exists(tex_path):
				for s in m.get_surface_override_material_count():
					var base_m := m.get_active_material(s)
					if base_m is StandardMaterial3D:
						var key := "%s|%s" % [base_m.resource_path if base_m.resource_path != "" else str(base_m.get_instance_id()), tex_path]
						if not _mat_cache.has(key):
							var nm: StandardMaterial3D = base_m.duplicate()
							nm.albedo_texture = load(tex_path)
							_mat_cache[key] = nm
						m.set_surface_override_material(s, _mat_cache[key])
	inst.free()


func _style_materials(look: Dictionary) -> void:
	var cloth_tint: Color = look.get("tint", Color.WHITE)
	var skin_tint: Color = look.get("skin_tint", Color.WHITE)
	var hair_tint: Color = look.get("hair_tint", Color.WHITE)
	for mi in skeleton.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var is_skin := m.name.begins_with("SuperHero") or m.name.begins_with("Superhero")
		var is_hair := m.name.begins_with("Hair") or m.name.begins_with("Eyebrows")
		var is_eye := m.name == "Eyes"
		for s in m.get_surface_override_material_count():
			var base_m := m.get_active_material(s)
			if not (base_m is StandardMaterial3D):
				continue
			var tint := skin_tint if is_skin else (hair_tint if is_hair else cloth_tint)
			if is_eye and zombie:
				tint = Color(1.3, 1.25, 0.7)
			var key := "%s|%s|%s|%s" % [base_m.get_instance_id(), tint.to_html(), zombie, is_eye]
			if not _mat_cache.has(key):
				var nm: StandardMaterial3D = base_m.duplicate()
				nm.albedo_color = base_m.albedo_color * tint
				if zombie and not is_eye:
					# grime: rougher, no sheen
					nm.roughness = 1.0
					nm.metallic_specular = 0.2
				if zombie and is_eye:
					nm.emission_enabled = true
					nm.emission = Color(0.6, 0.7, 0.25)
					nm.emission_energy_multiplier = 0.8
				_mat_cache[key] = nm
			m.set_surface_override_material(s, _mat_cache[key])


## spine_01 and everything above it (arms, fingers, head).
func _upper_bones() -> Array:
	var out := []
	var sp := skeleton.find_bone("spine_01")
	for i in skeleton.get_bone_count():
		var b := i
		while b >= 0:
			if b == sp:
				out.append(skeleton.get_bone_name(i))
				break
			b = skeleton.get_bone_parent(b)
	return out


func _setup_anim() -> void:
	# AnimationTree is itself an AnimationMixer: give it the clips directly.
	tree = AnimationTree.new()
	root_scene.add_child(tree)
	tree.root_node = NodePath("..")
	tree.add_animation_library("", library())
	var bt := AnimationNodeBlendTree.new()
	# locomotion
	var loco := AnimationNodeBlendSpace1D.new()
	var pts: Array
	if zombie:
		pts = [["Zombie_Idle", 0.0], ["Zombie_Walk_Fwd", 0.5], ["Jog_Fwd", 1.2]]
	else:
		pts = [["Idle", 0.0], ["Walk", 0.38], ["Jog_Fwd", 1.0], ["Sprint", 1.5]]
	for p in pts:
		var a := AnimationNodeAnimation.new()
		a.animation = p[0]
		loco.add_blend_point(a, p[1], -1, p[0])
	loco.min_space = 0.0
	loco.max_space = 1.6
	bt.add_node("loco", loco, Vector2(0, 0))
	var ts := AnimationNodeTimeScale.new()
	bt.add_node("loco_speed", ts, Vector2(200, 0))
	bt.connect_node("loco_speed", 0, "loco")
	# aim pose on the upper body
	var aim_a := AnimationNodeAnimation.new()
	aim_a.animation = "Pistol_Aim_Neutral" if _lib.has_animation("Pistol_Aim_Neutral") else "Idle"
	bt.add_node("aim_pose", aim_a, Vector2(200, 150))
	var aim := AnimationNodeBlend2.new()
	aim.filter_enabled = true
	for b in _upper_bones():
		aim.set_filter_path(NodePath("Armature/Skeleton3D:" + b), true)
	bt.add_node("aim", aim, Vector2(400, 0))
	bt.connect_node("aim", 0, "loco_speed")
	bt.connect_node("aim", 1, "aim_pose")
	# upper-body actions
	_upper_anim = AnimationNodeAnimation.new()
	_upper_anim.animation = "Sword_Attack"
	bt.add_node("upper_clip", _upper_anim, Vector2(400, 150))
	var upper_speed := AnimationNodeTimeScale.new()
	bt.add_node("upper_speed", upper_speed, Vector2(550, 150))
	bt.connect_node("upper_speed", 0, "upper_clip")
	var upper := AnimationNodeOneShot.new()
	upper.filter_enabled = true
	for b in _upper_bones():
		upper.set_filter_path(NodePath("Armature/Skeleton3D:" + b), true)
	upper.fadein_time = 0.08
	upper.fadeout_time = 0.18
	bt.add_node("upper", upper, Vector2(700, 0))
	bt.connect_node("upper", 0, "aim")
	bt.connect_node("upper", 1, "upper_speed")
	# full-body actions
	_full_anim = AnimationNodeAnimation.new()
	_full_anim.animation = "Roll"
	bt.add_node("full_clip", _full_anim, Vector2(700, 150))
	var full_speed := AnimationNodeTimeScale.new()
	bt.add_node("full_speed", full_speed, Vector2(850, 150))
	bt.connect_node("full_speed", 0, "full_clip")
	var full := AnimationNodeOneShot.new()
	full.fadein_time = 0.06
	full.fadeout_time = 0.2
	bt.add_node("full", full, Vector2(1000, 0))
	bt.connect_node("full", 0, "upper")
	bt.connect_node("full", 1, "full_speed")
	# alive / dead
	_death_anim = AnimationNodeAnimation.new()
	_death_anim.animation = "Death01"
	bt.add_node("death_clip", _death_anim, Vector2(1000, 150))
	var life := AnimationNodeTransition.new()
	life.add_input("alive")
	life.add_input("dead")
	life.xfade_time = 0.15
	bt.add_node("life", life, Vector2(1200, 0))
	bt.connect_node("life", 0, "full")
	bt.connect_node("life", 1, "death_clip")
	bt.connect_node("output", 0, "life")
	tree.tree_root = bt
	tree.active = true
	tree.set("parameters/life/transition_request", "alive")
	tree.set("parameters/aim/blend_amount", 0.0)
	tree.set("parameters/loco_speed/scale", 1.0)
	tree.set("parameters/upper_speed/scale", 1.0)
	tree.set("parameters/full_speed/scale", 1.0)
	# desync crowds
	tree.advance(randf() * 2.0)


func set_locomotion(speed_ratio: float, delta: float) -> void:
	if tree == null:
		return
	_speed = lerpf(_speed, speed_ratio, clampf(delta * 8.0, 0.0, 1.0))
	tree.set("parameters/loco/blend_position", clampf(_speed, 0.0, 1.6))
	# keep feet honest between the authored speeds
	var sc := 1.0
	if zombie:
		sc = clampf(0.8 + _speed * 0.5, 0.8, 1.4)
	elif _speed > 0.05:
		sc = clampf(0.85 + _speed * 0.15, 0.85, 1.15)
	tree.set("parameters/loco_speed/scale", sc)


func set_aim(amount: float) -> void:
	if tree:
		tree.set("parameters/aim/blend_amount", amount)


## Plays a clip on the upper body, stretched to last `duration` seconds.
func upper(clip: String, duration := -1.0) -> void:
	if tree == null or not _lib.has_animation(clip):
		return
	_upper_anim.animation = clip
	var length := _lib.get_animation(clip).length
	tree.set("parameters/upper_speed/scale", length / duration if duration > 0.0 else 1.0)
	tree.set("parameters/upper/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func full(clip: String, duration := -1.0) -> void:
	if tree == null or not _lib.has_animation(clip):
		return
	_full_anim.animation = clip
	var length := _lib.get_animation(clip).length
	tree.set("parameters/full_speed/scale", length / duration if duration > 0.0 else 1.0)
	tree.set("parameters/full/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func die() -> void:
	if tree:
		tree.set("parameters/upper/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
		tree.set("parameters/full/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
		tree.set("parameters/life/transition_request", "dead")


func revive() -> void:
	if tree:
		tree.set("parameters/life/transition_request", "alive")


# ------------------------------------------------------------------ ragdoll

const RAGDOLL := [
	# bone, radius, child bone used for length/direction, joint ("cone" / "hinge")
	["pelvis", 0.13, "spine_02", "none"],
	["spine_02", 0.14, "neck_01", "cone"],
	["Head", 0.1, "", "cone"],
	["upperarm_l", 0.05, "lowerarm_l", "cone"], ["lowerarm_l", 0.045, "hand_l", "hinge"],
	["upperarm_r", 0.05, "lowerarm_r", "cone"], ["lowerarm_r", 0.045, "hand_r", "hinge"],
	["thigh_l", 0.075, "calf_l", "cone"], ["calf_l", 0.06, "foot_l", "hinge"],
	["thigh_r", 0.075, "calf_r", "cone"], ["calf_r", 0.06, "foot_r", "hinge"],
]

var _sim: PhysicalBoneSimulator3D
var _pbones: Array = []


## Hands the body to physics from its current pose and shoves it with
## `impulse`. Returns false if it couldn't (then the death clip plays).
func ragdoll(impulse: Vector3) -> bool:
	if skeleton == null or not is_inside_tree():
		return false
	if tree:
		tree.active = false
	_sim = PhysicalBoneSimulator3D.new()
	skeleton.add_child(_sim)
	for d in RAGDOLL:
		var bi := skeleton.find_bone(d[0])
		if bi < 0:
			continue
		var pose := skeleton.get_bone_global_pose(bi)
		var tip: Vector3
		if d[2] != "" and skeleton.find_bone(d[2]) >= 0:
			tip = pose.affine_inverse() * skeleton.get_bone_global_pose(skeleton.find_bone(d[2])).origin
		else:
			tip = Vector3(0, 0.2, 0)
		var length := maxf(tip.length(), 0.1)
		var pb := PhysicalBone3D.new()
		pb.bone_name = d[0]
		pb.mass = 4.0 if d[0] in ["pelvis", "spine_02"] else 1.5
		pb.friction = 0.9
		pb.linear_damp = 0.4
		pb.angular_damp = 2.0
		pb.collision_layer = 0
		pb.collision_mask = 1
		var col := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = d[1]
		cap.height = maxf(length, d[1] * 2.0 + 0.01)
		col.shape = cap
		# capsule along +Y, so aim Y at the child bone
		var y := tip.normalized()
		var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
		var z := x.cross(y).normalized()
		col.transform = Transform3D(Basis(x, y, z), tip * 0.5)
		pb.add_child(col)
		match d[3]:
			"cone":
				pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
				pb.set("joint_constraints/swing_span", 50.0)
				pb.set("joint_constraints/twist_span", 25.0)
			"hinge":
				pb.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
				pb.set("joint_constraints/angular_limit_enabled", true)
				pb.set("joint_constraints/angular_limit_upper", 5.0)
				pb.set("joint_constraints/angular_limit_lower", -120.0)
			_:
				pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
		_sim.add_child(pb)
		_pbones.append(pb)
	_sim.physical_bones_start_simulation()
	for pb in _pbones:
		var w := 1.0 if pb.bone_name in ["pelvis", "spine_02", "Head"] else 0.35
		pb.apply_central_impulse(impulse * w * pb.mass + Vector3.UP * 1.2 * pb.mass)
	return true


## Lets the ragdoll drop through the ground (used to clear old corpses).
func ragdoll_sink() -> void:
	for pb in _pbones:
		if is_instance_valid(pb):
			pb.collision_mask = 0
			pb.linear_damp = 6.0
