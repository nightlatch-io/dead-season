class_name Game
extends Node3D
## The play session: owns the current area, the camera, actors, effects,
## night spawns and raids, and routes network traffic for the world.

const CAM_PITCH := 46.0
const CAM_YAW := 45.0

var builder: AreaBuilder
var area_def: Dictionary = {}
var area_id := ""
var area_node: Node3D
var actors: Node3D
var fx_root: Node3D
var env_ctl: WorldEnv
var cam_pivot: Node3D
var camera: Camera3D
var cam_dist := 18.0
var shake_amt := 0.0
var post: ColorRect
var hud: HUD
var menus: CanvasLayer
var open_menu: Control
var local_player: Player
var players: Dictionary = {}      # peer -> Player
var npcs: Dictionary = {}         # name -> Zombie/Follower
var noises: Array = []            # [pos, radius, time]
var nav_ready := false
var _npc_counter := 0
var _sync_t := 0.0
var _spawn_t := 0.0
var _nest_t: Dictionary = {}
var _dormant_nests: Dictionary = {}   # nest id -> Interactable, until the story introduces them
var _nest_label_t := 0.0
var _area_loaded_ms := 0
var raid_active := false
var raid_remaining := 0
var _raid_t := 0.0
var _raid_pressure := 1.0          # tonight's horde against the defenses (above 1: it can break the wall)
var _wall_poly := PackedVector2Array()
var _wall_poly_area := ""
var _guard_t := 0.0
var _damage_flash := 0.0
var _arrive_msg := ""


func _ready() -> void:
	add_to_group("game_world")
	name = "Game"
	env_ctl = WorldEnv.new()
	add_child(env_ctl)
	actors = Node3D.new()
	actors.name = "Actors"
	add_child(actors)
	fx_root = Node3D.new()
	fx_root.name = "FX"
	add_child(fx_root)
	cam_pivot = Node3D.new()
	add_child(cam_pivot)
	camera = Camera3D.new()
	camera.current = true
	camera.far = 260
	camera.near = 0.3
	cam_pivot.add_child(camera)
	_apply_camera()
	var post_layer := CanvasLayer.new()
	post_layer.layer = 1
	add_child(post_layer)
	post = ColorRect.new()
	post.set_anchors_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/painterly_post.gdshader")
	post.material = sm
	post_layer.add_child(post)
	hud = HUD.new()
	hud.game = self
	add_child(hud)
	menus = CanvasLayer.new()
	menus.layer = 20
	menus.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(menus)
	_apply_settings()
	Settings.changed.connect(_apply_settings)
	GameState.nightfall.connect(_on_nightfall)
	GameState.dawn.connect(_on_dawn)
	GameState.dusk_warning.connect(_on_dusk_warning)
	GameState.buildings_changed.connect(_on_buildings_changed)
	GameState.wall_changed.connect(_on_buildings_changed)
	GameState.victory.connect(func(): hud.banner("WRENFIELD STANDS", "Every district has been reclaimed. The town is ours again.", 10.0, true))
	GameState.quest_updated.connect(func(_id, _t): _wake_nests_if_due.call_deferred())
	GameState.season_changed.connect(func(s): hud.banner(s.get("name", "").to_upper(), s.get("desc", ""), 6.0, true))


func _apply_settings() -> void:
	Settings.apply_viewport(get_viewport())
	var sm: ShaderMaterial = post.material
	var mode := int(Settings.get_val("painterly", 1))
	sm.set_shader_parameter("radius", [0, 2, 4][clampi(mode, 0, 2)])
	sm.set_shader_parameter("grain", float(Settings.get_val("film_grain", 0.35)))
	sm.set_shader_parameter("ink", float(Settings.get_val("ink", 0.55)))
	sm.set_shader_parameter("saturation", float(Settings.get_val("post_saturation", 0.6)))
	sm.set_shader_parameter("vignette", float(Settings.get_val("vignette", 0.45)))
	camera.fov = float(Settings.get_val("fov", 34.0))


func _apply_camera() -> void:
	camera.position = Vector3(0, 0, cam_dist)
	cam_pivot.rotation_degrees = Vector3(-CAM_PITCH, CAM_YAW, 0)


func cam_yaw() -> float:
	return deg_to_rad(CAM_YAW)


# ====================================================================== session start

## Single player / host: start in the saved or current area.
func start_host() -> void:
	var pl: Dictionary = SaveSystem.pending_load
	var arrive := Vector2.INF
	if pl.has("pos"):
		arrive = Vector2(float(pl["pos"][0]), float(pl["pos"][1]))
	load_area(GameState.current_area, arrive)
	SaveSystem.pending_load = {}
	if GameState.day == 1 and GameState.hour() < 9.0 and not pl.has("pos") and not GameState.flags.get("tutorial_done", false) \
			and not Net.is_online() and DisplayServer.get_name() != "headless" and not Array(OS.get_cmdline_user_args()).any(func(a): return str(a).begins_with("--dev")):
		start_tutorial()
	elif GameState.day == 1 and GameState.hour() < 9.0 and not pl.has("pos"):
		# after the area title card has faded, so the two never overlap
		get_tree().create_timer(5.5).timeout.connect(func():
			if is_instance_valid(hud):
				hud.banner("DEAD SEASON", "Autumn, day 1. Raise the walls. Fill the larder. Bring everyone home before dark.", 7.0))


var tutorial: Node


func start_tutorial() -> void:
	if tutorial and is_instance_valid(tutorial):
		return
	tutorial = load("res://scripts/world/tutorial.gd").new()
	tutorial.game = self
	# after the area title card has faded
	get_tree().create_timer(4.0).timeout.connect(func():
		if is_instance_valid(self) and tutorial:
			add_child(tutorial))


## Client: GameState was received from the host already.
func start_client() -> void:
	var snap: Dictionary = SaveSystem.pending_load.get("net_snapshot", {})
	load_area(GameState.current_area, Vector2.INF)
	for z in snap.get("npcs", []):
		spawn_zombie_local(z[0], z[1], z[2])
	for cid in snap.get("looted", []):
		mark_container_visual(cid)
	SaveSystem.pending_load = {}


func net_snapshot() -> Dictionary:
	var list := []
	for n in npcs.keys():
		var a: Node3D = npcs[n]
		if is_instance_valid(a) and not a.is_dead():
			var kind: String = ("follower:" + a.survivor_id) if a is Follower else a.enemy_id
			list.append([n, kind, a.global_position])
	var looted := []
	for id in (builder.interactables.keys() if builder else []):
		if builder.interactables[id].used:
			looted.append(id)
	return {"npcs": list, "looted": looted}


func load_area(id: String, arrive: Vector2) -> void:
	_area_loaded_ms = Time.get_ticks_msec()
	var def := Content.get_entry("areas", id)
	if def.is_empty():
		push_error("Unknown area " + id)
		def = Content.get_entry("areas", "homestead")
		id = "homestead"
	hud.fade(1.0, 0.0)
	# clear old
	for a in actors.get_children():
		a.queue_free()
	players.clear()
	npcs.clear()
	local_player = null
	if area_node:
		area_node.queue_free()
	raid_active = false
	nav_ready = false
	area_def = def
	area_id = id
	if Net.is_host():
		GameState.visit_area(id)
		Net.change_area(id, arrive)
	GameState.current_area = id
	builder = AreaBuilder.new()
	area_node = builder.build(def)
	add_child(area_node)
	# looted containers / destroyed nests / rescued survivors
	var st := GameState.area_state(id)
	for iid in builder.interactables.keys():
		var it: Interactable = builder.interactables[iid]
		if it.kind == "container" and GameState.is_container_looted(id, iid, int(it.data.get("respawn_days", 3))):
			it.set_used(true)
			var left: Dictionary = st.get("left", {}).get(iid, {})
			if not left.is_empty():
				it.set_meta("left_items", left.duplicate())
				it.set_used(false)
		if it.kind == "rescue" and GameState.roster.has(it.data.get("survivor", "")):
			it.queue_free()
			builder.interactables.erase(iid)
	for nid in builder.nests.keys():
		if nid in st["nests"]:
			builder.nests[nid].queue_free()
	builder.nests = builder.nests.duplicate()
	for nid in st["nests"]:
		builder.nests.erase(nid)
	# nests the story hasn't introduced yet sleep: hidden, harmless, untargetable
	_dormant_nests.clear()
	if not GameState.nests_active(id):
		for nid in builder.nests.keys():
			_set_nest_awake(builder.nests[nid], false)
			_dormant_nests[nid] = builder.nests[nid]
		builder.nests.clear()
	else:
		for nid in builder.nests.keys():
			_set_nest_awake(builder.nests[nid], true)
	_update_nest_labels()
	_update_gate()
	# navigation bake (synchronous: happens behind the loading fade)
	var t0 := Time.get_ticks_msec()
	builder.nav.bake_navigation_mesh(false)
	nav_ready = true
	print("[Game] %s built, navmesh baked in %d ms" % [id, Time.get_ticks_msec() - t0])
	# players
	var spawn: Vector2 = arrive if arrive != Vector2.INF else AreaBuilder._v2(def.get("arrive_at", def.get("player_spawn", [0, 0])))
	var me := Net.my_id()
	var sid: String = GameState.players.get(me, "")
	if sid == "" or not GameState.roster.has(sid) or not GameState.roster[sid]["alive"]:
		sid = _first_free_survivor(me)
		GameState.req("claim_survivor", [me, sid])
		GameState.players[me] = sid
	local_player = _spawn_player(me, sid, true, spawn)
	local_player.died.connect(_on_local_died)
	env_ctl.follow = local_player
	for peer in Net.peers.keys():
		var psid: String = GameState.players.get(peer, "")
		if psid != "":
			_spawn_player(peer, psid, false, spawn + Vector2(2, 0))
	# host: enemies and followers
	if Net.is_host():
		_spawn_area_enemies()
		var slot := 0
		for fid in GameState.followers_for(1):
			_spawn_follower(fid, local_player, spawn + Vector2(-2 + slot * 4, 2), slot)
			slot += 1
		if GameState.is_night() and def.get("kind") == "homestead":
			_start_raid()
	# music
	_update_music(true)
	hud.area_title(def.get("name", id), def.get("desc", ""))
	hud.fade(0.0, 1.2)
	cam_pivot.global_position = local_player.global_position
	prewarm_fx()
	if Net.is_host():
		if def.get("kind") == "homestead":
			_auto_deposit()
			SaveSystem.autosave("arrived home")
		else:
			SaveSystem.autosave("entered " + id)


func _first_free_survivor(peer: int) -> String:
	for sid in GameState.living_survivors():
		var owner := GameState.survivor_controlled_by(sid)
		if owner == 0 or owner == peer:
			return sid
	var alive := GameState.living_survivors()
	return alive[0] if not alive.is_empty() else ""


func _spawn_player(peer: int, sid: String, local: bool, at: Vector2) -> Player:
	var p := Player.new()
	actors.add_child(p)
	p.setup(self, peer, sid, local)
	p.global_position = Vector3(at.x, 0.1, at.y)
	players[peer] = p
	return p


func _spawn_follower(sid: String, leader: Node3D, at: Vector2, slot: int) -> void:
	var n := "F_" + sid
	var f := Follower.new()
	f.name = n
	actors.add_child(f)
	f.setup(self, sid, leader, Net.is_host(), slot)
	f.global_position = Vector3(at.x, 0.1, at.y)
	npcs[n] = f
	if Net.is_host():
		Net.zombie_spawned(n, "follower:" + sid, f.global_position)


## GameState.rescue_survivor (host) calls this: the survivor stands up where
## they were found and, if there's room in the party, follows the leader
## from there on as a follower beside them.
func on_survivor_rescued(sid: String, joins: bool) -> void:
	if builder == null or not Net.is_host():
		return
	var at := Vector2.INF
	for iid in builder.interactables.keys():
		var it: Interactable = builder.interactables[iid]
		if is_instance_valid(it) and it.kind == "rescue" and it.data.get("survivor", "") == sid:
			at = Vector2(it.global_position.x, it.global_position.z)
			it.queue_free()
			builder.interactables.erase(iid)
			break
	var leader: Node3D = players.get(1, local_player)
	if not joins or leader == null or not is_instance_valid(leader) or npcs.has("F_" + sid):
		return
	if at == Vector2.INF:
		at = Vector2(leader.global_position.x, leader.global_position.z) + Vector2(1.5, 1.5)
	var slot := 0
	for k in npcs.keys():
		if str(k).begins_with("F_") and is_instance_valid(npcs[k]):
			slot += 1
	_spawn_follower(sid, leader, at, mini(slot, 1))


func _spawn_area_enemies() -> void:
	var st := GameState.area_state(area_id)
	var mult := 0.25 if st["reclaimed"] else 1.0
	var r := RandomNumberGenerator.new()
	r.randomize()
	for s in area_def.get("spawns", []):
		if s.get("night_only", false) and not GameState.is_night():
			continue
		var n := int(round(float(s.get("count", 1)) * mult * (1.0 + 0.05 * GameState.day)))
		for i in n:
			var a := r.randf() * TAU
			var rr := sqrt(r.randf()) * float(s.get("radius", 10))
			var p := AreaBuilder._v3(s.get("pos", [0, 0])) + Vector3(cos(a), 0, sin(a)) * rr
			if local_player and p.distance_to(local_player.global_position) < 14:
				continue
			spawn_zombie(s["enemy"], p)


func spawn_zombie(enemy_id: String, pos: Vector3, raid := false) -> Zombie:
	if Content.get_entry("enemies", enemy_id).is_empty():
		return null
	_npc_counter += 1
	var n := "Z%d" % _npc_counter
	var z := spawn_zombie_local(n, enemy_id, pos)
	if z:
		z.raid = raid
		Net.zombie_spawned(n, enemy_id, pos)
	return z


func spawn_zombie_local(n: String, kind: String, pos: Vector3) -> Node3D:
	if npcs.has(n):
		return npcs[n]
	if kind.begins_with("follower:"):
		var f := Follower.new()
		f.name = n
		actors.add_child(f)
		f.setup(self, kind.trim_prefix("follower:"), null, false, 0)
		f.global_position = pos
		f.net_pos = pos
		npcs[n] = f
		return f
	var z := Zombie.new()
	z.name = n
	actors.add_child(z)
	z.global_position = pos
	z.setup(self, kind, Net.is_host())
	z.home = pos
	z.net_pos = pos
	z.rotation.y = randf() * TAU
	npcs[n] = z
	return z


# ====================================================================== frame

func _process(delta: float) -> void:
	if local_player and is_instance_valid(local_player):
		var target := local_player.global_position + Vector3(0, 0.8, 0)
		cam_pivot.global_position = cam_pivot.global_position.lerp(target, clampf(delta * 6.0, 0, 1))
	if not ui_blocking():
		var z_in := Input.is_action_just_pressed("zoom_in")
		var z_out := Input.is_action_just_pressed("zoom_out")
		if Settings.get_val("invert_zoom", false):
			var tmp := z_in
			z_in = z_out
			z_out = tmp
		if z_in:
			cam_dist = clampf(cam_dist - 3.0, 9.0, 33.0)
		if z_out:
			cam_dist = clampf(cam_dist + 3.0, 9.0, 33.0)
	camera.position = camera.position.lerp(Vector3(0, 0, cam_dist), clampf(delta * 5.0, 0, 1))
	if shake_amt > 0.0 and Settings.get_val("camera_shake", true):
		camera.h_offset = randf_range(-1, 1) * shake_amt * 0.3
		camera.v_offset = randf_range(-1, 1) * shake_amt * 0.3
		shake_amt = move_toward(shake_amt, 0.0, delta * 2.5)
	else:
		camera.h_offset = 0
		camera.v_offset = 0
	_damage_flash = move_toward(_damage_flash, 0.0, delta * 2.0)
	var sm: ShaderMaterial = post.material
	sm.set_shader_parameter("damage_flash", _damage_flash)
	var cold := 0.0
	if local_player:
		cold = clampf(1.0 - float(local_player.state().get("warmth", 100)) / 50.0, 0, 1)
	sm.set_shader_parameter("cold", cold)
	_update_roofs(delta)
	_update_occluders(delta)
	_nest_label_t -= delta
	if _nest_label_t <= 0.0:
		_nest_label_t = 0.5
		_update_nest_labels()
		_update_gate()
	# noises fade
	var now := Time.get_ticks_msec() / 1000.0
	noises = noises.filter(func(n): return now - float(n[2]) < 1.5)
	if Net.is_host():
		_host_tick(delta)
	_menu_danger_check(delta)
	_update_music(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and open_menu == null:
		open_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("inventory") and open_menu == null and local_player and not local_player.dead:
		show_menu(InventoryMenu.new())
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("journal") and open_menu == null:
		show_menu(JournalMenu.new())
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("map") and open_menu == null:
		open_map()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("quicksave") and Net.is_host():
		SaveSystem.save_game("quicksave")
	elif event.is_action_pressed("quickload") and Net.is_host() and not Net.is_online():
		var main := get_tree().get_first_node_in_group("main")
		if main and SaveSystem.read_meta("quicksave").size() > 0:
			main.load_and_start("quicksave")


## Roofs, upper storeys, porch roofs, awnings and canopies ("roof" group)
## fade to a faint see-through ghost while this machine's player stands under them, and fade back in
## after; each co-op client does this for its own player.
const ROOF_GHOST := 0.85   # transparency of a roof you're under (1 = gone)
const WALL_GHOST := 0.95  # walls fade to this share of the roof fade


func _update_roofs(delta := 0.016) -> void:
	if local_player == null:
		return
	var p := local_player.global_position
	for r in get_tree().get_nodes_in_group("roof"):
		var parent: Node3D = r.get_parent()
		var lp := parent.to_local(p) - (r.get_meta("centre", Vector3.ZERO) as Vector3)
		var half: Vector2 = r.get_meta("half", Vector2(5, 5))
		var under := absf(lp.x) < half.x + 0.5 and absf(lp.z) < half.y + 0.5 and lp.y < 8.0
		var a: float = maxf(0.0, float(r.get_meta("fade", 0.0)))
		var force: bool = float(r.get_meta("fade", 0.0)) < 0.0
		# not gone: a faint ghost stays so you can still read the building
		var target := ROOF_GHOST if under else 0.0
		if r.has_meta("walls_view"):
			_fade_walls_in_view(r, under, delta)
		if is_equal_approx(a, target) and not force:
			continue
		a = move_toward(a, target, delta * 5.0)   # about 0.2 s
		r.set_meta("fade", a)
		if not r.has_meta("geo"):
			r.set_meta("geo", r.find_children("*", "GeometryInstance3D", true, false))
		for g in r.get_meta("geo"):
			if is_instance_valid(g):
				g.transparency = a
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if a > 0.4 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		# walls go see-through too (a bit less), so the rooms can be seen
		for g in r.get_meta("walls", []):
			if is_instance_valid(g):
				g.transparency = a * WALL_GHOST


## A building whose walls only fade when in the way (the barn): while you're
## inside, a wall fades only if it stands between you and the camera; the
## others and the floor stay solid.
func _fade_walls_in_view(r: Node, under: bool, delta: float) -> void:
	if not under and not r.get_meta("wv_on", false):
		return   # outside: the occluder fade looks after the whole building
	var settled := true
	r.set_meta("wv_on", true)
	var p := local_player.global_position + Vector3(0, 1.2, 0)
	var cam := camera.global_position
	var start := p + (cam - p).normalized() * 0.4
	for g in r.get_meta("walls_view"):
		if not is_instance_valid(g):
			continue
		var gi: GeometryInstance3D = g
		var want := 0.0
		if under and gi is VisualInstance3D:
			var box: AABB = gi.global_transform * (gi as VisualInstance3D).get_aabb()
			if box.grow(0.1).intersects_segment(start, cam):
				# the wall's real triangles, not just its box (the box of a
				# side wall reaches up into the gable and would fade too much)
				want = ROOF_GHOST * WALL_GHOST
				var mi := gi as MeshInstance3D
				if mi and mi.mesh:
					if not _tri_cache.has(mi.mesh):
						_tri_cache[mi.mesh] = mi.mesh.generate_triangle_mesh()
					var tm: TriangleMesh = _tri_cache[mi.mesh]
					var inv := mi.global_transform.affine_inverse()
					if tm and tm.intersect_segment(inv * start, inv * cam).is_empty():
						want = 0.0
		if not is_equal_approx(gi.transparency, want):
			gi.transparency = move_toward(gi.transparency, want, delta * 5.0)
			settled = false
	if not under and settled:
		r.set_meta("wv_on", false)


# ------------------------------------------------------------------ occluders
# Your character is never hidden behind something. Only what actually covers
# the character on screen fades, and only part-way, so it stays readable:
#  * the test uses each mesh's real triangles (not loose bounding boxes), on
#    lines from the character's chest and head to the camera;
#  * covering only the feet doesn't count;
#  * a building you're inside is left to the roof fade;
#  * ground, roads, grass and anything whose top is below 1.1 m never fade;
#  * fading is only visual: collision and interaction never change.
const OCC_GHOST := 0.6           # 0 = solid, 1 = invisible (trees, vehicles, walls...)
const OCC_GHOST_BUILDING := 0.88 # a whole building has layers (roof, walls, rooms)
const OCC_GHOST_TREE := 0.92     # a canopy is many layers of leaves: fade it almost clear
const OCC_HOLD := 0.35           # seconds a fade lingers, so it doesn't flicker
# Trees are calmer: one only fades after it has covered you for a while
# (walking past a trunk doesn't blink it), fades back in slowly, and never
# fades while you're chopping it or standing right beside it.
const OCC_TREE_DELAY := 1.5      # seconds a canopy must cover you before it fades
const OCC_TREE_NEAR := 2.6       # a trunk this close and not between you and the camera stays solid
const OCC_TREE_CHOP_MS := 4000   # a tree you swung at this recently stays solid
const OCC_FADE := 4.0            # transparency per second, out of the way and back
const OCC_FADE_TREE := 3.0       # a canopy clears a little slower...
const OCC_FADE_BACK_TREE := 1.5  # ...and grows back in gently
var _occ_cover := {}             # tree unit index -> seconds it has covered you
var _occ_t := 0.0
var _occ_units: Array = []       # {node, box, parts: [[MeshInstance3D, AABB, inverse xform, TriangleMesh]]}
var _occ_area := ""
var _occ_root: Node = null
var _occ_faded := {}             # unit index -> seconds left
static var _tri_cache := {}      # Mesh -> TriangleMesh


func _occluder_units() -> void:
	var _t0 := Time.get_ticks_usec()
	_occluder_units_build()
	print("[Game] occluders: %d units in %d ms" % [_occ_units.size(), (Time.get_ticks_usec() - _t0) / 1000])


func _occluder_units_build() -> void:
	_occ_units.clear()
	_occ_faded.clear()
	_occ_cover.clear()
	_occ_area = area_id
	_occ_root = area_node
	if builder == null:
		return
	for container in [builder.root, builder.nav]:
		if container == null or not is_instance_valid(container):
			continue
		for n in container.get_children():
			if n is Node3D and n != builder.nav:
				_add_occluder(n)


func _add_occluder(n: Node3D) -> void:
	var parts: Array = []
	var box := AABB()
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		if m.mesh == null or not m.visible:
			continue
		var a: AABB = m.global_transform * m.get_aabb()
		if a.end.y < 1.1:
			continue   # nothing this low can cover a standing character's chest
		if not _tri_cache.has(m.mesh):
			_tri_cache[m.mesh] = m.mesh.generate_triangle_mesh()
		var tm: TriangleMesh = _tri_cache[m.mesh]
		if tm == null:
			continue
		parts.append([m, a, m.global_transform.affine_inverse(), tm])
		box = a if parts.size() == 1 else box.merge(a)
	if parts.is_empty():
		return
	if box.size.x > 24.0 or box.size.z > 24.0:
		# a spread-out group: if it holds whole things (a block of houses),
		# each of those is its own unit; loose meshes (a fence run) are one
		# unit each, so one piece in the way doesn't fade the whole lot
		var subs := false
		for c in n.get_children():
			if c is Node3D and not (c is MeshInstance3D) and not c.find_children("*", "MeshInstance3D", true, false).is_empty():
				subs = true
				_add_occluder(c)
		for pt in parts:
			if pt[0].get_parent() == n or not subs:
				_occ_units.append({"node": n, "box": pt[1], "parts": [pt]})
	else:
		_occ_units.append({"node": n, "box": box, "parts": parts, "tree": n.is_in_group("tree")})


func _update_occluders(delta: float) -> void:
	if local_player == null or not is_instance_valid(local_player) or camera == null:
		return
	if _occ_area != area_id or _occ_root != area_node:
		_restore_all_occluders()
		_occluder_units()
	for k in _occ_faded.keys():
		_occ_faded[k] = float(_occ_faded[k]) - delta
	_occ_t -= delta
	if _occ_t <= 0.0:
		var step := 0.1 - _occ_t   # time since the last look
		_occ_t = 0.1
		var cam := camera.global_position
		var p := local_player.global_position
		var to_cam := Vector3(cam.x - p.x, 0, cam.z - p.z).normalized()
		for i in _occ_units.size():
			var u: Dictionary = _occ_units[i]
			if not is_instance_valid(u["node"]):
				continue
			var box: AABB = u["box"]
			if box.get_center().distance_to(p) > 45.0:
				continue
			if _inside_of(u["node"]):
				# the roof fade owns this building now: hand it over cleanly
				if _occ_faded.has(i):
					_occ_faded.erase(i)
					for pt in u["parts"]:
						if is_instance_valid(pt[0]):
							pt[0].transparency = 0.0
					for r in u["node"].get_meta("_roofs", []):
						if is_instance_valid(r):
							r.set_meta("fade", -1.0)
				continue
			var is_tree: bool = u.get("tree", false)
			if is_tree and _tree_stays_solid(u["node"], p, to_cam):
				_occ_cover.erase(i)
				if _occ_faded.has(i):
					_occ_faded[i] = 0.0   # let it grow back in now
				continue
			var hit := _covers(u, p + Vector3(0, 1.15, 0), cam) or _covers(u, p + Vector3(0, 1.75, 0), cam)
			if not hit and is_tree:
				# leaves come in loose clumps with gaps: also look just beside
				# and above the character, so a canopy over them always clears
				var side := camera.global_transform.basis.x * 0.7
				hit = _covers(u, p + Vector3(0, 1.15, 0) + side, cam) or _covers(u, p + Vector3(0, 1.15, 0) - side, cam) \
					or _covers(u, p + Vector3(0, 2.4, 0), cam)
			if is_tree:
				# only a canopy that keeps covering you fades: not one you pass
				if hit:
					_occ_cover[i] = float(_occ_cover.get(i, 0.0)) + step
					if float(_occ_cover[i]) >= OCC_TREE_DELAY or (_occ_faded.has(i) and float(_occ_faded[i]) > 0.0):
						_occ_faded[i] = OCC_HOLD
				else:
					_occ_cover.erase(i)
			elif hit:
				_occ_faded[i] = OCC_HOLD
	for k in _occ_faded.keys():
		var u: Dictionary = _occ_units[k] if k < _occ_units.size() else {}
		var on: bool = float(_occ_faded[k]) > 0.0
		if u.is_empty():
			_occ_faded.erase(k)
			continue
		var ghost := OCC_GHOST_BUILDING if not u["node"].get_meta("_roofs", []).is_empty() else (OCC_GHOST_TREE if u.get("tree", false) else OCC_GHOST)
		var a := ghost if on else 0.0
		var speed := OCC_FADE
		if u.get("tree", false):
			speed = OCC_FADE_TREE if on else OCC_FADE_BACK_TREE
		var done := true
		for pt in u["parts"]:
			var m: MeshInstance3D = pt[0]
			if is_instance_valid(m):
				m.transparency = move_toward(m.transparency, a, delta * speed)
				if not is_equal_approx(m.transparency, a):
					done = false
		if not on and done:
			_occ_faded.erase(k)


## A tree never fades while you're chopping it (swung at in the last few
## seconds, or falling) or when its trunk is right beside you rather than
## between you and the camera.
func _tree_stays_solid(n: Node3D, p: Vector3, to_cam: Vector3) -> bool:
	if n.get_meta("falling", false):
		return true
	if n.has_meta("chopped_ms") and Time.get_ticks_msec() - int(n.get_meta("chopped_ms")) < OCC_TREE_CHOP_MS:
		return true
	var d := Vector3(n.global_position.x - p.x, 0, n.global_position.z - p.z)
	if d.length() < OCC_TREE_NEAR:
		# beside or behind you: solid. Between you and the camera: may fade.
		return d.length() < 0.01 or d.normalized().dot(to_cam) < 0.5
	return false


## Does this unit's real geometry cross the line from a point on the
## character to the camera? The first 0.4 m next to the character doesn't
## count (a wall you're touching isn't "in front" of you).
func _covers(u: Dictionary, from: Vector3, cam: Vector3) -> bool:
	var start := from + (cam - from).normalized() * 0.4
	if not (u["box"] as AABB).intersects_segment(start, cam):
		return false
	for pt in u["parts"]:
		if not (pt[1] as AABB).intersects_segment(start, cam):
			continue
		var inv: Transform3D = pt[2]
		var tm: TriangleMesh = pt[3]
		if not tm.intersect_segment(inv * start, inv * cam).is_empty():
			return true
	return false


func _restore_all_occluders() -> void:
	for k in _occ_faded.keys():
		if k < _occ_units.size():
			for pt in _occ_units[k]["parts"]:
				if is_instance_valid(pt[0]):
					pt[0].transparency = 0.0
	_occ_faded.clear()


func _inside_of(n: Node3D) -> bool:
	if not n.has_meta("_roofs"):
		var rs := []
		if n.is_in_group("roof"):
			rs.append(n)
		for r in n.find_children("*", "", true, false):
			if r.is_in_group("roof"):
				rs.append(r)
		n.set_meta("_roofs", rs)
	for r in n.get_meta("_roofs"):
		if is_instance_valid(r) and float(r.get_meta("fade", 0.0)) > 0.01:
			return true
	return false


func _update_music(force: bool) -> void:
	if area_def.is_empty():
		return
	var track: String = area_def.get("music", "town")
	if raid_active:
		track = "raid"
	elif GameState.is_night() and area_def.get("kind") != "homestead":
		track = area_def.get("night_music", "night")
	elif GameState.is_night():
		track = "night"
	if force or Audio.current != track:
		Audio.play_music(track, 3.0)


func _host_tick(delta: float) -> void:
	# sync NPC positions
	_sync_t -= delta
	if _sync_t <= 0.0 and Net.is_online():
		_sync_t = 0.08
		var data := []
		for n in npcs.keys():
			var a: Node3D = npcs[n]
			if is_instance_valid(a) and not a.is_dead():
				data.append([n, a.global_position, a.rotation.y, a.sync_anim()])
		Net.zombies_sync(data)
	# night spawns in districts
	var night := GameState.is_night()
	if area_def.get("kind") == "district":
		var ns: Dictionary = area_def.get("night_spawns", {})
		if night and not ns.is_empty():
			_spawn_t -= delta
			if _spawn_t <= 0.0:
				var reclaimed: bool = GameState.area_state(area_id)["reclaimed"]
				_spawn_t = float(ns.get("interval", 8)) * (2.0 if reclaimed else 1.0)
				if get_tree().get_nodes_in_group("zombies").size() < int(ns.get("max_alive", 30)):
					var e := _weighted(ns.get("types", {"walker": 1}))
					var p := _offscreen_point(26, 36)
					if p != Vector3.INF:
						var z := spawn_zombie(e, p)
						if z and local_player:
							z.alert_to(local_player.global_position)
		# nests keep breeding while players are near
		_explain_nest_once()
		for nid in builder.nests.keys():
			var it: Interactable = builder.nests[nid]
			if not is_instance_valid(it):
				continue
			var d := _nearest_player_dist(it.global_position)
			if d < 35.0:
				_nest_t[nid] = float(_nest_t.get(nid, 5.0)) - delta
				if _nest_t[nid] <= 0.0:
					_nest_t[nid] = float(it.data.get("interval", 20)) * (0.6 if night else 1.0)
					if get_tree().get_nodes_in_group("zombies").size() < 40:
						var e := _weighted(it.data.get("spawn", {"walker": 1}))
						var z := spawn_zombie(e, it.global_position + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)))
						if z and local_player:
							z.alert_to(local_player.global_position)
	# raids on the homestead
	if raid_active:
		_raid_t -= delta
		if raid_remaining > 0 and _raid_t <= 0.0:
			_raid_t = 22.0
			var c := homestead_center()
			var wave := mini(raid_remaining, randi_range(3, 6))
			raid_remaining -= wave
			var nr: Dictionary = area_def.get("night_raid", {})
			var a0 := randf() * TAU
			for i in wave:
				var a := a0 + randf_range(-0.5, 0.5)
				var p := c + Vector3(cos(a), 0, sin(a)) * float(nr.get("radius", 44))
				var rz := spawn_zombie(_weighted(nr.get("types", {"walker": 1})), p, true)
				if rz:
					rz.raid_spot = raid_spot_for(p)
			hud.toast("The dead are at the walls!", "danger")
			Audio.sfx("bell", -8)
		_guard_t -= delta
		var guards := mini(GameState._count_job("guard") if GameState.bonus("guard_slots") > 0 else 0, int(GameState.bonus("guard_slots")))
		if guards > 0 and _guard_t <= 0.0:
			_guard_t = 4.0 / guards
			_guard_shot()
		if raid_remaining <= 0 and get_tree().get_nodes_in_group("zombies").filter(func(z): return z.raid).is_empty():
			raid_active = false
			GameState.raid_fought = true
			hud.banner("THE WALLS HELD", "The raid is broken. Rest while you can.", 5.0)
			_update_gate()
	_tick_leavers()


func _weighted(table: Dictionary) -> String:
	var total := 0.0
	for k in table.keys():
		total += float(table[k])
	var r := randf() * total
	for k in table.keys():
		r -= float(table[k])
		if r <= 0.0:
			return k
	return table.keys()[0]


func _offscreen_point(min_d: float, max_d: float) -> Vector3:
	if local_player == null:
		return Vector3.INF
	var half: Array = area_def.get("size", [100, 100])
	for i in 12:
		var a := randf() * TAU
		var p := local_player.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(min_d, max_d)
		if absf(p.x) < float(half[0]) / 2 - 2 and absf(p.z) < float(half[1]) / 2 - 2:
			p.y = 0.1
			return p
	return Vector3.INF


func _nearest_player_dist(p: Vector3) -> float:
	var best := INF
	for pl in players.values():
		if is_instance_valid(pl):
			best = minf(best, p.distance_to(pl.global_position))
	return best


func _guard_shot() -> void:
	if not builder.plots.has("watchtower"):
		return
	var tower: Vector3 = builder.plots["watchtower"].global_position + Vector3(0, 6, 0)
	var best: Zombie = null
	var bd := 40.0
	for z in get_tree().get_nodes_in_group("zombies"):
		var d := tower.distance_to(z.global_position)
		if d < bd:
			bd = d
			best = z
	if best:
		play_fx("tracer", tower, best.global_position + Vector3(0, 1.2, 0) - tower, true)
		Audio.sfx_at("gunshot", tower, -2, self)
		damage_zombie_host(best.name, 45.0, best.global_position - tower, 1.5, 0)


# ====================================================================== night & day

func _on_dusk_warning() -> void:
	Audio.sfx("bell", -2, 0.0)
	# early game: say clearly when the wall isn't built yet and how long is left
	var wall_warn := GameState.wall_warning_text()
	if wall_warn != "":
		GameState.notify.emit(wall_warn, "danger")
	if area_def.get("kind") != "homestead":
		hud.banner("DUSK APPROACHES", "The bell tolls. Get everyone home before dark.", 6.0, true)
		if wall_warn != "":
			Narrator.say(wall_warn)
	elif GameState.raid_tonight():
		hud.banner("A HORDE IS COMING", "%s Repair the wall and man it before dark." % GameState.raid_reason(), 8.0, true)
	elif wall_warn != "":
		hud.banner("DUSK APPROACHES", wall_warn, 7.0, true)
	else:
		hud.banner("DUSK APPROACHES", "The gate shuts at dark. The wall keeps the dead out.", 5.0)
	if area_def.get("kind") != "homestead" and GameState.raid_tonight():
		GameState.notify.emit("A horde is coming to the homestead tonight. %s" % GameState.raid_reason(), "danger")


func _on_nightfall() -> void:
	if Net.is_host():
		GameState.flags.erase("gate_manual")
	_update_gate()
	_update_music(true)
	if area_def.get("kind") == "homestead":
		if Net.is_host():
			_start_raid()
		if not GameState.raid_tonight():
			hud.toast("Night. The gate is shut and the homestead is safe.", "info")
	else:
		hud.banner("NIGHT HAS FALLEN", "You are far from home. They are faster in the dark.", 6.0, true)
		if Net.is_host():
			_spawn_area_enemies_night_only()


func _spawn_area_enemies_night_only() -> void:
	for s in area_def.get("spawns", []):
		if s.get("night_only", false):
			for i in int(s.get("count", 1)):
				var a := randf() * TAU
				spawn_zombie(s["enemy"], AreaBuilder._v3(s.get("pos", [0, 0])) + Vector3(cos(a), 0, sin(a)) * randf() * float(s.get("radius", 5)))


## Only an announced horde night brings a raid; ordinary nights are quiet.
func _start_raid() -> void:
	if raid_active or area_def.get("kind") != "homestead" or not GameState.raid_tonight() or GameState.raid_fought:
		return
	raid_active = true
	raid_remaining = maxi(3, int(round(GameState.raid_threat())))
	_raid_pressure = GameState.raid_pressure()
	_raid_t = 8.0
	_guard_t = 3.0
	hud.banner("THE HORDE IS HERE", "Hold the wall until they break.", 6.0, true)
	_update_gate()


func _on_dawn(report: Dictionary) -> void:
	if Net.is_host():
		GameState.flags.erase("gate_manual")
	if raid_active:
		raid_active = false
		GameState.raid_fought = true
	_update_gate()
	_update_music(true)
	if Net.is_host() and area_def.get("kind") == "homestead":
		for z in get_tree().get_nodes_in_group("zombies"):
			# the dead left over from the night shamble back into the woods
			z.raid = false
			z.leave_home(homestead_center())
	hud.dawn_report(report)
	if area_def.get("kind") == "homestead" and Net.is_host():
		SaveSystem.autosave("dawn")


## The gate shuts by itself at night and while a horde is at the wall, and
## opens in the morning. A player can open or shut it by hand in between.
func gate_should_close() -> bool:
	if raid_active:
		return true
	var manual := int(GameState.flags.get("gate_manual", -1))
	if manual >= 0:
		return manual == 0
	return GameState.is_night()


func _update_gate() -> void:
	if builder == null or builder.palisade == null or not is_instance_valid(builder.palisade):
		return
	var gate := builder.palisade.get_node_or_null("Gate")
	if gate == null:
		return
	var closed := gate_should_close()
	if is_instance_valid(builder.gate_switch):
		builder.gate_switch.data["label"] = "Open the gate" if closed else "Close the gate"
	var first := not gate.has_meta("closed")
	if not first and bool(gate.get_meta("closed")) == closed:
		return
	gate.set_meta("closed", closed)
	var shape: CollisionShape3D = gate.get_node("Shape")
	shape.set_deferred("disabled", not closed)
	for side in [-1, 1]:
		var door: Node3D = gate.get_node("Door%d" % side)
		var want := 0.0 if closed else deg_to_rad(AreaBuilder.GATE_OPEN_DEG * side)
		if first:
			door.rotation.y = want
		else:
			create_tween().tween_property(door, "rotation:y", want, 1.2)
	if not first and near_local(gate.global_position, 30.0):
		Audio.sfx_at("hammer", gate.global_position, -8, self)


func _on_buildings_changed() -> void:
	if builder == null or area_def.get("kind") != "homestead":
		return
	for id in builder.plots.keys():
		var b: Dictionary = GameState.buildings.get(id, {})
		var key := "%d/%d" % [b.get("level", 0), b.get("target", 0)]
		if builder.plots[id].get_meta("key", "") != key:
			builder.plots[id].set_meta("key", key)
			builder.refresh_plot(id)
	# the wall is rebuilt when a section's damage changes step; paths are
	# rebaked only when a section is broken through or mended (or a new level)
	var keys := AreaBuilder.wall_keys()
	var pal: Node3D = builder.palisade
	if not is_instance_valid(pal) or str(pal.get_meta("vkey", "")) != keys[0]:
		var old_b := str(pal.get_meta("bkey", "")) if is_instance_valid(pal) else ""
		builder.build_palisade()
		_update_gate()
		if old_b != keys[1]:
			var nav := builder.nav
			if nav.is_baking():
				nav.bake_finished.connect(func(): nav.bake_navigation_mesh(true), CONNECT_ONE_SHOT)
			else:
				nav.bake_navigation_mesh(true)
	builder.update_wall_repair()


# ====================================================================== interaction

func on_interact(it: Interactable, player: Player) -> void:
	match it.kind:
		"container":
			if it.has_meta("left_items"):
				# searched before, things left inside: open it straight away
				_open_loot(it.id, it.get_meta("left_items"))
				return
			if it.used:
				hud.toast("Already searched.", "info")
				return
			var secs := 2.2 * float(player.sdef.get("trait", {}).get("search_mult", 1.0)) * (1.0 - 0.06 * float(player.sdef.get("skills", {}).get("scavenging", 2)))
			player.begin_search(it, secs)
		"note":
			show_menu(NoteView.new(it.data.get("text", "")))
		"plan_table":
			show_menu(HomesteadMenu.new())
		"wall_repair":
			_repair_wall_at(it, player)
		"gate":
			if raid_active:
				hud.toast("The dead are at the wall. The gate stays shut.", "warn")
				return
			var open_it := gate_should_close()
			GameState.flags["gate_manual"] = 1 if open_it else 0
			GameState.req("set_gate", [open_it])
			_update_gate()
		"stash":
			show_menu(StashMenu.new())
		"nest":
			begin_burn_nest(it, player)
		"bed":
			_try_sleep()
		"travel":
			if not Net.is_host():
				hud.toast("The host leads the way on the road.", "info")
				return
			if area_def.get("kind") == "homestead":
				show_menu(TravelMenu.new())
			else:
				travel_to("homestead")
		"rescue":
			var sid: String = it.data.get("survivor", "")
			var joins := GameState.followers_for(1).size() < GameState.MAX_EXPEDITION and area_id != "homestead"
			GameState.req("rescue_survivor", [sid, area_id])
			Audio.sfx("pickup", 0)
			var sd := Content.get_entry("survivors", sid)
			var tr: Dictionary = sd.get("trait", {})
			var party := "[color=#a8d888]Joins your party and follows you. Give them a job at the planning table.[/color]" if joins \
				else "[color=#f0c070]Your party is full (%d with you): heads home to the homestead.[/color]" % GameState.MAX_EXPEDITION
			var said := Narrator.line("I thought nobody was left. I'll stick with you.") if joins else Narrator.line("I thought nobody was left. I'll make for your homestead.")
			show_menu(NoteView.new("[b]%s[/b]\n%s\n\n[color=#c9a45c]%s[/color]  %s\n\n%s" % [sd.get("name", sid), sd.get("bio", ""), tr.get("name", ""), tr.get("desc", ""), party],
				[sd.get("bio", ""), said], sid, sd))
			it.queue_free()
			builder.interactables.erase(it.id)


func travel_to(dest: String) -> void:
	var def := Content.get_entry("areas", dest)
	var minutes := float(def.get("travel_minutes", 40)) if dest != "homestead" else float(area_def.get("travel_minutes", 40))
	hud.fade(1.0, 0.8)
	await get_tree().create_timer(0.9).timeout
	GameState.advance_minutes(minutes)
	load_area(dest, Vector2.INF)
	var h := int(minutes / 60)
	var m := int(minutes) % 60
	hud.toast("The road took %s." % ("%dh %02dm" % [h, m] if h > 0 else "%d minutes" % m), "info")


func _try_sleep() -> void:
	var s := local_player.state()
	var h := GameState.hour()
	var night := GameState.is_night() or h >= 20.0
	if not night and float(s.get("fatigue", 0)) < 60.0:
		hud.toast("You're not tired enough to sleep. (Sleep at night, or when exhausted.)", "info")
		return
	if not Net.is_host():
		hud.toast("The host decides when the homestead sleeps.", "info")
		return
	if raid_active and get_tree().get_nodes_in_group("zombies").size() > 0:
		hud.toast("You can't sleep with the dead at the walls!", "warn")
		return
	hud.fade(1.0, 1.2)
	await get_tree().create_timer(1.3).timeout
	var minutes: float
	if night:
		var dawn_h := float(GameState.season().get("dawn", 6.0))
		var target := dawn_h * 60.0 + 5.0
		minutes = (target - GameState.minute) if GameState.minute < target else (1440.0 - GameState.minute + target)
	else:
		minutes = 240.0
	# clear any raid remnants; the night resolves off-screen with you at the walls
	for z in get_tree().get_nodes_in_group("zombies"):
		npcs.erase(z.name)
		Net.zombie_died(z.name, z.global_position)
		z.queue_free()
	raid_active = false
	GameState.sleep_defenders = players.size()
	for pl in players.values():
		var st: Dictionary = pl.state()
		st["fatigue"] = max(0.0, float(st.get("fatigue", 0)) - minutes / 60.0 * 12.0)
		st["hunger"] = max(0.0, float(st.get("hunger", 80)) - minutes / 60.0 * 1.2)
		st["thirst"] = max(0.0, float(st.get("thirst", 80)) - minutes / 60.0 * 1.6)
		st["warmth"] = 100.0
	GameState.advance_minutes(minutes)
	GameState.sleep_defenders = 0
	hud.fade(0.0, 1.5)
	Net.broadcast_state(GameState.to_dict())


func _auto_deposit() -> void:
	if local_player == null:
		return
	var pack: Dictionary = local_player.state().get("pack", {})
	var dep := {}
	for it in pack.keys():
		var cat: String = Content.item(it).get("category", "")
		if cat in ["material", "fuel", "misc", "weapon"] or (cat == "food" and int(pack[it]) > 3):
			var keep := 2 if cat == "food" else 0
			dep[it] = int(pack[it]) - keep
	for it in dep.keys():
		pack[it] = int(pack[it]) - int(dep[it])
		if pack[it] <= 0:
			pack.erase(it)
	if not dep.is_empty():
		GameState.req("deposit_pack", [local_player.survivor_id, dep])


# ====================================================================== loot

func host_open_container(cid: String, peer: int) -> void:
	var it: Interactable = builder.interactables.get(cid)
	if it == null or it.used:
		Net.send_loot(peer, cid, {})
		return
	var items: Dictionary = it.get_meta("items") if it.has_meta("items") else roll_loot(it.data.get("loot_table", ""))
	it.set_used(true)
	GameState.mark_container_looted(area_id, cid)
	Net.container_looted(cid)
	Net.send_loot(peer, cid, items)


static func roll_loot(table_id: String) -> Dictionary:
	var t := Content.get_entry("loot_tables", table_id)
	var out := {}
	if t.is_empty() or randf() < float(t.get("empty_chance", 0.0)):
		return out
	var rolls: Array = t.get("rolls", [1, 2])
	var entries: Array = t.get("entries", [])
	var total := 0.0
	for e in entries:
		total += float(e.get("weight", 1))
	for i in randi_range(int(rolls[0]), int(rolls[1])):
		var r := randf() * total
		for e in entries:
			r -= float(e.get("weight", 1))
			if r <= 0.0:
				var n := randi_range(int(e.get("min", 1)), int(e.get("max", e.get("min", 1))))
				out[e["item"]] = int(out.get(e["item"], 0)) + n
				break
	return out


func receive_loot(cid: String, items: Dictionary) -> void:
	if local_player == null:
		return
	if items.is_empty():
		hud.toast("Nothing useful.", "info")
		mark_container_visual(cid)
		return
	mark_container_visual(cid)
	Audio.sfx("pickup", -6)
	_open_loot(cid, items)


## The container's contents in a window: you take things into the pack
## yourself (loot_menu.gd); what you leave stays inside.
func _open_loot(cid: String, items: Dictionary) -> void:
	var label := "Container"
	if builder and builder.interactables.has(cid):
		label = str(builder.interactables[cid].data.get("kind", "container"))
	show_menu(load("res://scripts/ui/loot_menu.gd").new().setup(cid, items, label))


## Called when the loot window closes: leftovers stay in the container (and
## in the save), an emptied one is done.
func container_closed(cid: String, left: Dictionary, took: Dictionary) -> void:
	var st := GameState.area_state(area_id)
	if not st.has("left"):
		st["left"] = {}
	var it: Interactable = builder.interactables.get(cid) if builder else null
	if left.is_empty():
		st["left"].erase(cid)
		if it:
			it.remove_meta("left_items") if it.has_meta("left_items") else null
			it.set_used(true)
			if str(it.data.get("kind", "")) == "bag":
				# an emptied bag is just gone
				builder.interactables.erase(cid)
				var tw := it.create_tween()
				tw.tween_property(it, "scale", Vector3(0.05, 0.05, 0.05), 0.35)
				tw.tween_callback(it.queue_free)
	else:
		st["left"][cid] = left.duplicate()
		if it:
			it.set_meta("left_items", left.duplicate())
			it.set_used(false)
	GameState.mark_dirty()
	if not took.is_empty():
		hud.loot_popup(took, {})


func mark_container_visual(cid: String) -> void:
	if builder and builder.interactables.has(cid):
		builder.interactables[cid].set_used(true)


# ====================================================================== combat routing

func get_targets() -> Array:
	var out := []
	for p in players.values():
		if is_instance_valid(p) and not p.dead:
			out.append(p)
	for n in npcs.values():
		if n is Follower and is_instance_valid(n) and not n.dead:
			out.append(n)
	return out


func zombie_hits(z: Node3D, target: Node3D, dmg: float) -> void:
	var mult := 1.0 + 0.03 * GameState.day
	if target is Player:
		Net.hit_player(target.peer_id, dmg * mult, z.global_position)
	elif target is Follower:
		target.take_damage(dmg * mult, z.global_position)
	if near_local(z.global_position, 25):
		Audio.sfx_at("hit", target.global_position, -4, self)


func local_player_hit(amount: float, from: Vector3) -> void:
	if local_player:
		local_player.local_hit(amount, from)


func damage_zombie_host(n: String, amount: float, dir: Vector3, knock: float, from_peer: int) -> void:
	if n.begins_with("nest_"):
		_damage_nest(n, amount)
		return
	var z: Node = npcs.get(n)
	if z == null or not is_instance_valid(z) or not (z is Zombie):
		return
	if z.take_hit(amount, dir, knock):
		_kill(z)


## Show or hide a nest and everything that makes it a target.
func _set_nest_awake(it: Node3D, awake: bool) -> void:
	if not is_instance_valid(it):
		return
	it.visible = awake
	# awake nests are burned by holding interact next to them
	if awake:
		it.add_to_group("interactable")
		(it as Interactable).radius = NEST_REACH
	else:
		it.remove_from_group("interactable")
	for c in it.get_children():
		if c is StaticBody3D:
			c.collision_layer = 4 if awake else 0
			if awake:
				c.add_to_group("nests")
				c.add_to_group("damageable")
			else:
				c.remove_from_group("nests")
				c.remove_from_group("damageable")


## A reclaim task just began here: the sleeping nests wake up.
func _wake_nests_if_due() -> void:
	if _dormant_nests.is_empty() or builder == null or not GameState.nests_active(area_id):
		return
	for nid in _dormant_nests.keys():
		var it: Node3D = _dormant_nests[nid]
		if is_instance_valid(it):
			_set_nest_awake(it, true)
			builder.nests[nid] = it
	_dormant_nests.clear()
	_update_nest_labels()


## The first time a nest is close, say what it is and what burning it does.
func _explain_nest_once() -> void:
	if GameState.flags.get("nest_explained", false) or local_player == null:
		return
	if Time.get_ticks_msec() - _area_loaded_ms < 7000:
		return   # let the district's name banner finish first
	for nid in builder.nests.keys():
		var it: Node3D = builder.nests[nid]
		if is_instance_valid(it) and it.global_position.distance_to(local_player.global_position) < 18.0:
			GameState.flags["nest_explained"] = true
			var dname: String = Content.get_entry("areas", area_id).get("name", "this district")
			hud.banner("A NEST", "The dead gather here and more of them rise from it. Stand next to it and hold %s to burn it. With every nest gone, %s is reclaimed: far fewer of the dead, and supplies sent home each dawn." % [Settings.prompt("interact"), dname], 9.0)
			return


const NEST_REACH := 3.6      # how close you stand to burn a nest
const NEST_BURN_SECS := 5.0  # how long you hold interact to burn one


## Start burning a nest: the player holds interact for NEST_BURN_SECS
## (Player._tick_search cancels it if they let go, move or get hit).
func begin_burn_nest(it: Interactable, player: Player) -> void:
	player.begin_search(it, NEST_BURN_SECS, true)
	play_fx("spark", it.global_position + Vector3(0, 0.6, 0), Vector3.UP, false)


## The hold finished: the nest goes up in flames. The host owns nests, so
## this goes through the same path as a hit (Net.damage_zombie).
func finish_burn_nest(it: Interactable) -> void:
	if not is_instance_valid(it):
		return
	var body_name := ""
	for c in it.get_children():
		if c is StaticBody3D:
			body_name = c.name
	if body_name == "":
		return
	Net.damage_zombie(body_name, 1.0e9, Vector3.UP, 0.0)
	Settings.rumble(0.5, 0.5, 0.3)
	if not Net.is_host():
		# guests don't wait for the host to clear it from their own world
		play_fx("burn", it.global_position, Vector3.UP, false)
		for nid in builder.nests.keys():
			if builder.nests[nid] == it:
				builder.nests.erase(nid)
		it.queue_free()


## Nest labels name the button to hold on the device in use.
func _update_nest_labels() -> void:
	if builder == null:
		return
	var txt := "Nest: hold %s to burn" % Settings.prompt("interact")
	for nid in builder.nests.keys():
		var it: Node3D = builder.nests[nid]
		if not is_instance_valid(it):
			continue
		for c in it.get_children():
			if c is Label3D and (c as Label3D).text != txt:
				(c as Label3D).text = txt


func _damage_nest(body_name: String, amount: float) -> void:
	for nid in builder.nests.keys():
		var it: Interactable = builder.nests[nid]
		if not is_instance_valid(it):
			continue
		var body := it.get_node_or_null(body_name)
		if body == null:
			continue
		var hp := float(body.get_meta("hp")) - amount
		body.set_meta("hp", hp)
		if hp > 0:
			hud.toast("Nest: %d%%. Hold %s next to it to burn it." % [int(hp / float(body.get_meta("max_hp")) * 100), Settings.prompt("interact")], "info")
		else:
			play_fx("burn", it.global_position, Vector3.UP, true)
			GameState.destroy_nest(area_id, nid)
			builder.nests.erase(nid)
			it.queue_free()
		return


func _kill(z: Zombie) -> void:
	var pos := z.global_position
	GameState.register_kill(z.enemy_id)
	Net.zombie_died(z.name, pos)
	kill_zombie_local(z.name, pos)
	# pockets
	if randf() < float(z.def.get("loot_chance", 0.0)) and z.def.has("loot_table"):
		var items := roll_loot(z.def["loot_table"])
		if not items.is_empty():
			_drop_bag(pos, items)


func kill_zombie_local(n: String, pos: Vector3) -> void:
	var z: Node = npcs.get(n)
	npcs.erase(n)
	if z and is_instance_valid(z) and z.has_method("die"):
		z.die()
	if near_local(pos, 30):
		Audio.sfx_at("zombie_die", pos, -4, self)


func npc_died(n: String) -> void:
	npcs.erase(n)


## One chop at a tree (Player._chop): three full-strength chops fell it.
## It topples away from the chopper, leaves the area for good and gives
## wood (and some firewood) straight into the pack, or a bag if it's full.
const TREE_CHOPS := 3.0


func chop_tree(t: Node3D, power: float, who: Node3D) -> void:
	if not is_instance_valid(t) or t.get_meta("falling", false):
		return
	var left := float(t.get_meta("chop_hp", TREE_CHOPS)) - power
	t.set_meta("chop_hp", left)
	t.set_meta("chopped_ms", Time.get_ticks_msec())   # the camera fade leaves it be
	Audio.sfx_at("hit", t.global_position, -2, self)
	play_fx("spark", t.global_position + Vector3(0, 1.0, 0), who.global_position - t.global_position, true)
	make_noise(t.global_position, 12.0)
	shake(0.12)
	# a little shiver so the hit reads
	var base_rot := t.rotation
	var tw := t.create_tween()
	tw.tween_property(t, "rotation:z", base_rot.z + 0.04, 0.05)
	tw.tween_property(t, "rotation:z", base_rot.z, 0.12)
	if left > 0.01:
		if not GameState.flags.get("chop_hint", false):
			GameState.flags["chop_hint"] = true
			hud.toast("Keep swinging to fell the tree", "info")
		return
	t.set_meta("falling", true)
	t.remove_from_group("choppable")
	var st := GameState.area_state(area_id)
	if not st.has("felled"):
		st["felled"] = {}
	st["felled"][str(t.get_meta("tree_key", ""))] = true
	GameState.mark_dirty()
	for c in t.find_children("*", "CollisionShape3D", true, false):
		c.set_deferred("disabled", true)
	# fall away from the chopper
	var away := t.global_position - who.global_position
	away.y = 0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	var axis := Vector3.UP.cross(away).normalized()
	var start := t.global_transform.basis
	var fall := t.create_tween()
	fall.tween_method(func(a: float):
		if is_instance_valid(t):
			t.global_transform.basis = Basis(axis, a) * start, 0.0, PI / 2.0 * 0.95, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_callback(func(): Audio.sfx_at("hit", t.global_position, 0, self); shake(0.25))
	fall.tween_interval(1.2)
	fall.tween_property(t, "scale", Vector3(0.01, 0.01, 0.01), 0.6)
	fall.tween_callback(t.queue_free)
	var gives := {"wood": 3, "firewood": 1}
	var took := {}
	var rest := {}
	for it in gives:
		var n := 0
		if who.has_method("add_to_pack"):
			n = who.add_to_pack(it, gives[it])
		if n > 0:
			took[it] = n
		if gives[it] - n > 0:
			rest[it] = gives[it] - n
	if not took.is_empty():
		hud.loot_popup(took, {})
		Audio.sfx("pickup", -4)
	if not rest.is_empty():
		_drop_bag(t.global_position + away * 2.0, rest)
		hud.toast("Pack full: the rest of the wood is in a bag by the stump", "warn")


func _drop_bag(pos: Vector3, items: Dictionary) -> void:
	# a dropped bag is a one-off container
	_npc_counter += 1
	var d := {"type": "container", "id": "drop_%d" % _npc_counter, "kind": "bag", "pos": [pos.x, pos.z], "loot_table": ""}
	var it := Interactable.new()
	it.setup(d)
	it.set_meta("items", items)
	it.add_child(Props.container("bag"))
	area_node.add_child(it)
	it.global_position = pos
	builder.interactables[it.id] = it


func explode(pos: Vector3, radius: float, dmg: float) -> void:
	play_fx("rot", pos, Vector3.UP, true)
	for p in players.values():
		if is_instance_valid(p) and p.global_position.distance_to(pos) < radius:
			Net.hit_player(p.peer_id, dmg, pos)
	for n in npcs.values():
		if is_instance_valid(n) and n.global_position.distance_to(pos) < radius:
			if n is Follower:
				n.take_damage(dmg, pos)
			elif n is Zombie and not n.is_dead():
				damage_zombie_host(n.name, dmg * 0.5, n.global_position - pos, 3.0, 0)


func _on_local_died() -> void:
	GameState.req("push_survivor", [local_player.survivor_id, local_player.state()])
	if Net.is_host():
		GameState.survivor_died(local_player.survivor_id)
	else:
		GameState.req("push_survivor", [local_player.survivor_id, {"alive": false, "hp": 0.0, "job": "dead"}])
	await get_tree().create_timer(2.5).timeout
	show_menu(DeathScreen.new())


func respawn_as(sid: String) -> void:
	GameState.req("claim_survivor", [Net.my_id(), sid])
	GameState.players[Net.my_id()] = sid
	if Net.is_host() and not Net.is_online():
		GameState.advance_minutes(180)
		load_area("homestead", Vector2.INF)
	else:
		var pos := local_player.global_position if local_player else Vector3.ZERO
		if local_player:
			local_player.queue_free()
		players.erase(Net.my_id())
		local_player = _spawn_player(Net.my_id(), sid, true, AreaBuilder._v2(area_def.get("arrive_at", [0, 0])))
		local_player.died.connect(_on_local_died)
		env_ctl.follow = local_player


# ====================================================================== network glue

func apply_remote_player(peer: int, st: Dictionary) -> void:
	var p: Player = players.get(peer)
	var sid: String = st.get("sid", "")
	if p == null or not is_instance_valid(p) or (sid != "" and p.survivor_id != sid):
		if p and is_instance_valid(p):
			p.queue_free()
		if sid == "":
			return
		var pos: Vector3 = st.get("p", Vector3.ZERO)
		p = _spawn_player(peer, sid, false, Vector2(pos.x, pos.z))
	p.apply_net(st)


func apply_zombie_sync(data: Array) -> void:
	for e in data:
		var z: Node = npcs.get(e[0])
		if z and is_instance_valid(z):
			z.apply_sync(e[1], e[2], e[3])


func on_net_event(kind: String, data: Dictionary) -> void:
	match kind:
		"nightfall":
			_on_nightfall()
		"reclaimed":
			hud.banner("DISTRICT RECLAIMED", Content.get_entry("areas", data.get("area", "")).get("name", ""), 6.0)
		"breach":
			hud.banner("BREACH!", "The wall is down. Hold the farmhouse.", 4.0)


func on_local_survivor_updated() -> void:
	if local_player:
		local_player.refresh_weapon()


func local_player_state() -> Dictionary:
	if local_player == null:
		return {}
	return {"pos": [local_player.global_position.x, local_player.global_position.z], "area": area_id}


# ====================================================================== helpers for actors

func make_noise(pos: Vector3, radius: float) -> void:
	noises.append([pos, radius, Time.get_ticks_msec() / 1000.0])


func loudest_noise_near(pos: Vector3, hearing: float) -> Variant:
	var best: Variant = null
	var best_score := 0.0
	for n in noises:
		var d: float = pos.distance_to(n[0])
		var reach: float = float(n[1]) * hearing
		if d < reach and reach - d > best_score:
			best_score = reach - d
			best = n[0]
	return best


func near_local(pos: Vector3, dist: float) -> bool:
	return local_player != null and is_instance_valid(local_player) and local_player.global_position.distance_to(pos) < dist


func near_palisade(pos: Vector3, dist: float) -> bool:
	if not area_def.has("palisade") or GameState.building_level("palisade") <= 0:
		return false
	return AreaBuilder.palisade_dist(area_def["palisade"], Vector2(pos.x, pos.z)) < dist


## Is the homestead wall standing in this area?
func wall_up() -> bool:
	return area_def.get("kind") == "homestead" and area_def.has("palisade") and GameState.building_level("palisade") > 0


## Is this spot inside the wall's ring (the barn closes the open ends)?
func inside_wall(pos: Vector3) -> bool:
	if not area_def.has("palisade"):
		return false
	if _wall_poly_area != area_id:
		_wall_poly_area = area_id
		var line := AreaBuilder.palisade_line(area_def["palisade"])
		if line.size() > 1 and line[0].distance_to(line[line.size() - 1]) < 0.01:
			line.remove_at(line.size() - 1)
		_wall_poly = line
	return _wall_poly.size() >= 3 and Geometry2D.is_point_in_polygon(Vector2(pos.x, pos.z), _wall_poly)


## Where one of the dead heading from `from` to `to` should walk now. The
## ordinary dead never cross into the homestead; a horde gets in only through
## an open gate or a stretch it broke through. INF: there is no way in.
func route_point(from: Vector3, to: Vector3, raider: bool) -> Vector3:
	if not wall_up():
		return to
	var fi := inside_wall(from)
	if fi == inside_wall(to) or fi:
		return to
	if not raider:
		return Vector3.INF
	if not gate_should_close():
		return to
	var best := -1
	var bd := INF
	var f2 := Vector2(from.x, from.z)
	for i in GameState.wall_section_count():
		if GameState.wall_section_broken(i):
			var d := f2.distance_to(GameState.wall_section_point(i)[0])
			if d < bd:
				bd = d
				best = i
	if best < 0:
		return Vector3.INF
	var p2: Vector2 = GameState.wall_section_point(best)[0]
	var out := GameState.wall_section_outward(best)
	if bd > 2.6:
		return Vector3(p2.x + out.x * 2.0, from.y, p2.y + out.y * 2.0)   # to the mouth of the breach
	return Vector3(p2.x - out.x * 3.0, from.y, p2.y - out.y * 3.0)       # and through it


## Would this step carry one of the ordinary dead into the homestead?
func blocks_entry(from: Vector3, to: Vector3, raider: bool) -> bool:
	return not raider and wall_up() and not inside_wall(from) and inside_wall(to)


## A spot just outside the wall for a raider to batter: one of the sections
## nearest to where it came from.
func raid_spot_for(p: Vector3) -> Vector3:
	var n := GameState.wall_section_count()
	if not wall_up() or n == 0:
		return Vector3.INF
	var cands: Array = []
	for i in n:
		cands.append([Vector2(p.x, p.z).distance_to(GameState.wall_section_point(i)[0]), i])
	cands.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var sec: int = cands[randi() % mini(3, n)][1]
	var at := GameState.wall_section_point(sec, randf_range(0.25, 0.75))
	var p2: Vector2 = at[0]
	var d2: Vector2 = at[1]
	var out := Vector2(d2.y, -d2.x)
	if (p2 - Vector2(homestead_center().x, homestead_center().z)).dot(out) < 0.0:
		out = -out
	return Vector3(p2.x + out.x * 1.3, 0.1, p2.y + out.y * 1.3)


## A raider's blow on the wall wears the section it stands at. Only a horde
## stronger than the defenses can break a section through.
func damage_wall_near(pos: Vector3, dmg: float) -> void:
	if not wall_up():
		return
	var pr := _raid_pressure if raid_active else 0.5
	GameState.damage_wall_section(GameState.wall_section_at(Vector2(pos.x, pos.z)),
		dmg / maxf(1.0, GameState.max_wall_hp() * 6.0) * pr, raid_active and pr > 1.0)


## Mend the section this repair spot is on: wood from the player's backpack
## first, then from the stash.
func _repair_wall_at(it: Interactable, player: Player) -> void:
	var sec := int(it.data.get("section", -1))
	var need := GameState.wall_section_wood(sec)
	if sec < 0 or need <= 0:
		return
	var pack: Dictionary = player.state().get("pack", {})
	var carried := mini(need, int(pack.get("wood", 0)))
	if carried + GameState.stash_count("wood") <= 0:
		hud.toast("You need wood to repair the wall. Carry some, or keep some in the stash.", "warn")
		return
	if carried > 0:
		pack["wood"] = int(pack["wood"]) - carried
		if int(pack["wood"]) <= 0:
			pack.erase("wood")
		GameState.roster_changed.emit()
	GameState.req("repair_wall_section", [sec, carried])
	Audio.sfx("hammer", -4)


## The dead left over from a horde walk off into the woods and are gone once
## nobody can see them.
func _tick_leavers() -> void:
	for z in get_tree().get_nodes_in_group("zombies"):
		if z.leave_to == Vector3.INF:
			continue
		var far := _nearest_player_dist(z.global_position) > 40.0 and not inside_wall(z.global_position)
		if far or z.global_position.distance_to(z.leave_to) < 3.0:
			npcs.erase(z.name)
			Net.zombie_died(z.name, z.global_position)
			z.remove_from_group("zombies")
			z.queue_free()


func homestead_center() -> Vector3:
	if area_def.has("palisade"):
		return AreaBuilder._v3(area_def["palisade"].get("center", [0, 0]))
	return Vector3.ZERO


func near_heat(pos: Vector3) -> bool:
	if builder == null:
		return false
	for h in builder.heat:
		if pos.distance_to(h[0]) < float(h[1]):
			if area_def.get("kind") == "homestead" and GameState.stash_count("firewood") <= 0 and float(h[1]) > 8.0:
				continue
			return true
	return false


func mouse_ground_point() -> Variant:
	var mp := get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(mp)
	var dir := camera.project_ray_normal(mp)
	return Plane(Vector3.UP, 0.0).intersects_ray(from, dir)


func shake(amount: float) -> void:
	shake_amt = maxf(shake_amt, amount)


func damage_flash() -> void:
	_damage_flash = 1.0
	_menu_hit = true


func hud_progress(frac: float, text: String) -> void:
	hud.progress(frac, text)


func play_fx(kind: String, pos: Vector3, dir: Vector3, broadcast: bool) -> void:
	if broadcast:
		Net.fx(kind, pos, dir)
	match kind:
		"tracer":
			var m := MeshInstance3D.new()
			var b := BoxMesh.new()
			var length := dir.length()
			b.size = Vector3(0.04, 0.04, length)
			m.mesh = b
			m.material_override = Mats.glow(Color(1.0, 0.8, 0.45), 4.0)
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fx_root.add_child(m)
			m.global_position = pos + dir / 2.0
			if length > 0.01:
				m.look_at(pos + dir, Vector3.UP if absf(dir.normalized().y) < 0.99 else Vector3.RIGHT)
			var tw := m.create_tween()
			tw.tween_interval(0.05)
			tw.tween_callback(m.queue_free)
		"muzzle":
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.75, 0.4)
			l.light_energy = 5.0
			l.omni_range = 7.0
			fx_root.add_child(l)
			l.global_position = pos
			var tw := l.create_tween()
			tw.tween_property(l, "light_energy", 0.0, 0.08)
			tw.tween_callback(l.queue_free)
		"blood", "spark", "rot", "burn":
			_burst(kind, pos, dir)


## The first blood spray used to stall the game while its shaders compiled.
## Fire each effect once, under the ground in front of the camera, when an
## area loads, so that happens behind the loading fade instead of mid-fight.
func prewarm_fx() -> void:
	if local_player == null or not is_instance_valid(local_player):
		return
	var at := local_player.global_position + Vector3(0, -2.5, 0)
	for k in ["blood", "spark", "rot", "burn"]:
		_burst(k, at, Vector3.UP, false)
	play_fx("tracer", at, Vector3(0, 0, 2), false)
	play_fx("muzzle", at, Vector3.UP, false)
	var splat := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.4
	sm.height = 0.04
	splat.mesh = sm
	splat.material_override = Mats.blood()
	fx_root.add_child(splat)
	splat.global_position = at
	get_tree().create_timer(1.5).timeout.connect(splat.queue_free)


func _burst(kind: String, pos: Vector3, dir: Vector3, with_decal := true) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	var cfg: Array = {
		"blood": [24, 0.6, Color(0.35, 0.02, 0.01), 3.0, 0.12],
		"spark": [10, 0.25, Color(1.0, 0.8, 0.4), 5.0, 0.05],
		"rot": [60, 1.6, Color(0.4, 0.5, 0.15, 0.7), 3.0, 0.6],
		"burn": [80, 2.0, Color(1.0, 0.45, 0.1), 4.0, 0.5],
	}[kind]
	p.amount = int(cfg[0] * float(Settings.get_val("particles", 1.0))) + 2
	p.lifetime = cfg[1]
	var pm := ParticleProcessMaterial.new()
	pm.direction = dir.normalized() if dir.length() > 0.01 else Vector3.UP
	pm.spread = 50 if kind != "rot" else 180
	pm.initial_velocity_min = cfg[3] * 0.5
	pm.initial_velocity_max = cfg[3]
	pm.gravity = Vector3(0, -9.8, 0) if kind in ["blood", "spark"] else Vector3(0, 1.0, 0)
	pm.scale_min = cfg[4] * 0.6
	pm.scale_max = cfg[4] * 1.4
	pm.color = cfg[2]
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if kind in ["spark", "burn"] else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = Props._soft_dot()
	if kind in ["spark", "burn"]:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = mat
	p.draw_pass_1 = q
	fx_root.add_child(p)
	p.global_position = pos
	p.emitting = true
	var tw := p.create_tween()
	tw.tween_interval(cfg[1] + 0.5)
	tw.tween_callback(p.queue_free)
	if kind == "blood" and area_node and with_decal:
		var decal := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = randf_range(0.3, 0.6)
		s.height = 0.04
		decal.mesh = s
		decal.material_override = Mats.blood()
		decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		area_node.add_child(decal)
		decal.global_position = Vector3(pos.x, 0.02, pos.z) + dir.normalized() * randf_range(0.3, 1.0) * Vector3(1, 0, 1)


# ====================================================================== menus

func editor_active() -> bool:
	for c in DevConsole.get_children():
		if c is AreaEditor:
			return true
	return false


func ui_blocking() -> bool:
	return open_menu != null and is_instance_valid(open_menu)


## The world keeps going behind in-game menus (clock, needs, raids), the same
## in single player as in co-op. Only the pause menu and the death screen stop
## time, and only in single player. A walker coming close, or getting hurt,
## closes the menu so nobody is eaten while reading the backpack.
func show_menu(m: Control) -> void:
	if ui_blocking():
		open_menu.queue_free()
	open_menu = m
	m.set("game", self)
	menus.add_child(m)
	get_tree().paused = not Net.is_online() and menu_pauses(m)
	_menu_hit = false
	_menu_danger_t = 0.0
	m.tree_exited.connect(_on_menu_closed.bind(m))


## Menus that stop the world in single player.
func menu_pauses(m: Node) -> bool:
	return m is PauseMenu or m is DeathScreen


var _menu_hit := false   # the local player was hit (set by damage_flash)
var _menu_danger_t := 0.0
const MENU_DANGER_RANGE := 7.0


## Called every frame while a menu is open and the world runs behind it.
func _menu_danger_check(delta: float) -> void:
	if not ui_blocking() or get_tree().paused or menu_pauses(open_menu):
		return
	var p := local_player
	if p == null or not is_instance_valid(p) or p.dead:
		return
	_menu_danger_t -= delta
	var hurt := _menu_hit
	_menu_hit = false
	if not hurt and _menu_danger_t > 0.0:
		return
	_menu_danger_t = 0.25
	var near := false
	if not hurt:
		for z in get_tree().get_nodes_in_group("zombies"):
			if is_instance_valid(z) and float(z.get("hp")) > 0.0 and z.global_position.distance_to(p.global_position) < MENU_DANGER_RANGE:
				near = true
				break
	if hurt or near:
		var m := open_menu
		if m.has_method("close"):
			m.close()
		else:
			m.queue_free()
		GameState.notify.emit("You're under attack!" if hurt else "Something's coming!", "danger")


func _on_menu_closed(m: Control) -> void:
	if open_menu == m:
		open_menu = null
	if is_inside_tree():
		get_tree().paused = ui_blocking() and not Net.is_online() and menu_pauses(open_menu)


func close_menus_for_test() -> void:
	if ui_blocking():
		open_menu.queue_free()
		open_menu = null
	get_tree().paused = false


func open_map() -> void:
	var j := JournalMenu.new()
	j.start_tab = JournalMenu.MAP_TAB
	show_menu(j)


func open_pause() -> void:
	show_menu(PauseMenu.new())
