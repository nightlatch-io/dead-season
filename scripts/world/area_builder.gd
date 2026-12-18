class_name AreaBuilder
## Turns an area definition (data/areas/*.json or a mod) into a scene:
## ground, roads, structures, scattered nature, loot, nests, survivors to
## rescue, homestead plots and the palisade. Deterministic per area seed so
## every co-op peer builds the same world.

var area: Dictionary
var root: Node3D
var nav: NavigationRegion3D
var interactables: Dictionary = {}
var plots: Dictionary = {}
var palisade: Node3D
var _pal_line := PackedVector2Array()
var heat: Array = []          # [Vector3, radius]
var nests: Dictionary = {}
var avoid_points: Array = []  # [Vector2, radius]
var _interactables: Array = []
var roads: Array = []         # [from, to, half_width]
var footprints: Array = []    # minimap: [center Vector2, size Vector2, rot_deg, kind]
const FOOTPRINT := {"house": [8, 8], "shop": [10, 8], "barn": [10, 14], "church": [10, 18], "gas_station": [14, 10], "bus": [3, 11], "car": [2, 4.4], "bandstand": [8, 8]}
var leaf := 1.0
var foliage := 1.0


func build(def: Dictionary) -> Node3D:
	area = def
	root = Node3D.new()
	root.name = "Area"
	leaf = float(GameState.season().get("leaf_density", 1.0))
	foliage = float(Settings.get_val("foliage", 1.0))
	nav = NavigationRegion3D.new()
	nav.name = "Nav"
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.3
	nm.cell_height = 0.25
	nm.agent_radius = 0.6
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.25
	nm.region_min_size = 4.0
	nav.navigation_mesh = nm
	root.add_child(nav)
	var sz: Array = def.get("size", [100, 100])
	var size := Vector2(float(sz[0]), float(sz[1]))
	_ground(size, def.get("ground", "farmland"))
	for p in def.get("props", []):
		if p.get("type") == "road":
			# [from, to, half width incl. sidewalks/shoulders, half carriageway, edge width]
			var edge := float(p.get("sidewalk", p.get("shoulder", 0.0)))
			roads.append([_v2(p["from"]), _v2(p["to"]), float(p.get("width", 5)) / 2.0 + edge, float(p.get("width", 5)) / 2.0, edge])
	_interactables = def.get("interactables", [])
	for p in def.get("props", []):
		_prop(p)
	for it in def.get("interactables", []):
		avoid_points.append([_v2(it.get("pos", [0, 0])), 2.5])
		_interactable(it)
	for pl in def.get("plots", []):
		avoid_points.append([_v2(pl["pos"]), 7.0])
		_plot(pl)
	if def.has("palisade"):
		build_palisade()
	avoid_points.append([_v2(def.get("player_spawn", [0, 0])), 4.0])
	for s in def.get("scatter", []):
		_scatter(s, size)
	_ground_cover(size, def.get("ground", "farmland"))
	_bounds(size)
	return root


## Small plants, flowers, mushrooms and stones that give each district its own
## floor: wildflowers and clover round the farm, tall weeds and gravel on the
## highway, weeds and broken stone in town, ferns and fungi on the chapel hill.
const COVER := {
	"farmland": [["Flower_3_Group", 4], ["Flower_4_Group", 4], ["Clover_1", 5], ["Clover_2", 4], ["Grass_Common_Tall", 6],
		["Grass_Wispy_Tall", 5], ["Bush_Common_Flowers", 2], ["Plant_1", 2], ["Pebble_Round_2", 2]],
	"roadside": [["Grass_Wispy_Tall", 8], ["Grass_Common_Tall", 6], ["Plant_7", 3], ["Flower_4_Single", 3], ["Flower_3_Single", 2],
		["Pebble_Round_1", 3], ["Pebble_Round_3", 3], ["Pebble_Square_2", 2], ["Bush_Common", 2]],
	"town": [["Grass_Common_Short", 7], ["Grass_Wispy_Short", 5], ["Clover_1", 3], ["Plant_1", 3], ["Pebble_Square_1", 4],
		["Pebble_Square_3", 4], ["Pebble_Square_5", 3], ["Flower_4_Single", 1]],
	"hill": [["Fern_1", 8], ["Mushroom_Common", 4], ["Mushroom_Laetiporus", 2], ["Clover_2", 4], ["Plant_7_Big", 3],
		["Pebble_Round_4", 3], ["Pebble_Round_5", 3], ["Flower_3_Single", 2], ["Grass_Wispy_Short", 4]],
}


func _ground_cover(size: Vector2, palette: String) -> void:
	var table: Array = COVER.get(palette, COVER["farmland"])
	var season_id: String = GameState.season().get("id", "autumn")
	var total := 0
	for e in table:
		total += int(e[1])
	var count := int(size.x * size.y / 16.0 * foliage)
	if season_id == "winter":
		count = int(count * 0.25)
	var r := Props.rng_for(int(area.get("seed", 1)) * 77 + 5)
	var holder := Node3D.new()
	holder.name = "GroundCover"
	root.add_child(holder)
	var placed := 0
	var tries := 0
	while placed < count and tries < count * 6:
		tries += 1
		# clumps: most pieces land near the one before
		var p := Vector2(r.randf_range(-size.x / 2, size.x / 2), r.randf_range(-size.y / 2, size.y / 2))
		if _blocked(p, 0.0, true) or worn(p) > 0.3:
			continue
		var roll := r.randi() % total
		var pick: String = table[0][0]
		for e in table:
			roll -= int(e[1])
			if roll < 0:
				pick = e[0]
				break
		if season_id == "winter" and (pick.begins_with("Flower") or pick.begins_with("Mushroom")):
			continue
		if season_id == "autumn" and pick.begins_with("Flower") and r.randf() < 0.6:
			continue
		# the Quaternius plants are modelled large; keep flowers and stones ankle-high
		var sc := Vector2(0.75, 1.1) if pick.begins_with("Grass") else Vector2(0.35, 0.6)
		var n := Props.nature(pick, r, sc)
		if n == null:
			continue
		n.position = Vector3(p.x, 0, p.y)
		n.rotation.y = r.randf() * TAU
		holder.add_child(n)
		placed += 1


static func _v2(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


static func _v3(a, y := 0.0) -> Vector3:
	return Vector3(float(a[0]), y, float(a[1]))


func _ground(size: Vector2, palette: String) -> void:
	var pm := PlaneMesh.new()
	pm.size = size + Vector2(120, 120)
	pm.subdivide_width = 8
	pm.subdivide_depth = 8
	var g := MeshInstance3D.new()
	g.mesh = pm
	g.material_override = Mats.ground(palette)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_wear(size)
	if _wear_img != null:
		Mats.set_wear(g.material_override, ImageTexture.create_from_image(_wear_img), _wear_rect)
	root.add_child(g)
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var c := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(size.x + 4, 1.0, size.y + 4)
	c.shape = bs
	c.position.y = -0.5
	b.add_child(c)
	nav.add_child(b)


## Trodden earth: a small mask over the area (white = worn bare) that the
## ground shader turns into dirt paths and scuffed yards. Worn around the
## farm's buildings and work spots, with desire paths joining them (a minimum
## spanning tree, so it reads as paths people walked, not a star).
var _wear_img: Image
var _wear_rect := Rect2()
const WEAR_RES := 256


func _build_wear(size: Vector2) -> void:
	_wear_img = null
	if not (area.has("plots") or area.has("palisade") or str(area.get("ground", "")) == "farmland"):
		return
	_wear_rect = Rect2(-size / 2.0 - Vector2(6, 6), size + Vector2(12, 12))
	_wear_img = Image.create(WEAR_RES, WEAR_RES, false, Image.FORMAT_L8)
	_wear_img.fill(Color(0, 0, 0))
	var hubs: Array[Vector2] = []
	var spawn := _v2(area.get("player_spawn", [0, 0]))
	hubs.append(spawn)
	for pl in area.get("plots", []):
		var c := _v2(pl["pos"])
		_wear_disc(c, 3.5, 6.5, 0.45)
		hubs.append(c)
	for it in area.get("interactables", []):
		var c := _v2(it.get("pos", [0, 0]))
		_wear_disc(c, 1.2, 2.6, 0.85)
		if c.distance_to(spawn) < 32.0:
			hubs.append(c)
	for p in area.get("props", []):
		var t: String = p.get("type", "")
		if not p.has("pos"):
			continue
		var c := _v2(p["pos"])
		match t:
			"barn":
				_wear_disc(c, 6.0, 10.0, 0.6)
				hubs.append(c)
			"farm":
				var rad := float(p.get("radius", 1.0))
				_wear_disc(c, rad + 0.8, rad + 3.2, 0.7)
				if c.distance_to(spawn) < 40.0:
					hubs.append(c)
			"fire_barrel", "lamp", "hay", "scarecrow":
				_wear_disc(c, 0.8, 2.2, 0.6)
	if area.has("palisade"):
		var gate := _v2(area["palisade"].get("gate", [0, 30]))
		hubs.append(gate)
	# Prim's minimum spanning tree over the hubs
	var in_tree: Array[bool] = []
	in_tree.resize(hubs.size())
	in_tree.fill(false)
	if hubs.is_empty():
		return
	in_tree[0] = true
	for _n in hubs.size() - 1:
		var best := INF
		var bi := -1
		var bj := -1
		for i in hubs.size():
			if not in_tree[i]:
				continue
			for j in hubs.size():
				if in_tree[j]:
					continue
				var d := hubs[i].distance_to(hubs[j])
				if d < best:
					best = d
					bi = i
					bj = j
		if bj < 0:
			break
		in_tree[bj] = true
		_wear_line(hubs[bi], hubs[bj], 0.5, 1.4, 0.8)


func _wear_px(p: Vector2) -> Vector2:
	return (p - _wear_rect.position) / _wear_rect.size * float(WEAR_RES)


## Soft disc: full strength inside r0 metres, fading out by r1.
func _wear_disc(c: Vector2, r0: float, r1: float, k: float) -> void:
	_wear_shape(c - Vector2(r1, r1), c + Vector2(r1, r1), func(w: Vector2) -> float:
		return k * (1.0 - smoothstep(r0, r1, w.distance_to(c))))


## Soft path from a to b: full strength within w0 metres, gone by w1.
func _wear_line(a: Vector2, b: Vector2, w0: float, w1: float, k: float) -> void:
	_wear_shape(Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(w1, w1), Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(w1, w1),
		func(w: Vector2) -> float:
			return k * (1.0 - smoothstep(w0, w1, Geometry2D.get_closest_point_to_segment(w, a, b).distance_to(w))))


func _wear_shape(lo: Vector2, hi: Vector2, f: Callable) -> void:
	var p0 := _wear_px(lo).floor()
	var p1 := _wear_px(hi).ceil()
	var m2px := float(WEAR_RES) / _wear_rect.size.x
	for y in range(maxi(0, int(p0.y)), mini(WEAR_RES, int(p1.y) + 1)):
		for x in range(maxi(0, int(p0.x)), mini(WEAR_RES, int(p1.x) + 1)):
			var w := _wear_rect.position + Vector2(x + 0.5, y + 0.5) / m2px
			var v: float = f.call(w)
			if v > 0.0:
				var old := _wear_img.get_pixel(x, y).r
				_wear_img.set_pixel(x, y, Color(maxf(old, v), 0, 0))


## How worn the ground is at p (0 grass .. 1 bare path).
func worn(p: Vector2) -> float:
	if _wear_img == null:
		return 0.0
	var px := _wear_px(p)
	if px.x < 0 or px.y < 0 or px.x >= WEAR_RES or px.y >= WEAR_RES:
		return 0.0
	return _wear_img.get_pixel(int(px.x), int(px.y)).r


func _bounds(size: Vector2) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	root.add_child(b)  # not part of the nav bake
	for s in [[Vector3(0, 2, -size.y / 2 - 0.5), Vector3(size.x + 2, 4, 1)], [Vector3(0, 2, size.y / 2 + 0.5), Vector3(size.x + 2, 4, 1)],
			[Vector3(-size.x / 2 - 0.5, 2, 0), Vector3(1, 4, size.y + 2)], [Vector3(size.x / 2 + 0.5, 2, 0), Vector3(1, 4, size.y + 2)]]:
		Props.col_box(b, s[1], s[0])
	# dark forest wall beyond the edges
	var r := Props.rng_for(int(area.get("seed", 1)) + 99)
	var per := int((size.x + size.y) * 2 / 5.0)
	for i in per:
		var t := float(i) / per
		var p := _perimeter_point(size, t) * 1.0
		var outward := p.normalized()
		p += outward * r.randf_range(2, 14)
		var tr := Props.pine(r) if r.randf() < 0.6 else Props.tree(r, leaf)
		tr.position = Vector3(p.x, 0, p.y)
		tr.rotation.y = r.randf() * TAU
		root.add_child(tr)


static func _perimeter_point(size: Vector2, t: float) -> Vector2:
	var perim := 2 * (size.x + size.y)
	var d := t * perim
	var hx := size.x / 2
	var hz := size.y / 2
	if d < size.x:
		return Vector2(-hx + d, -hz)
	d -= size.x
	if d < size.y:
		return Vector2(hx, -hz + d)
	d -= size.y
	if d < size.x:
		return Vector2(hx - d, hz)
	d -= size.x
	return Vector2(-hx, hz - d)


## Tell Props which spots inside this building furniture must leave clear
## (containers, survivors, notes), in the building's own coordinates.
func _set_interior_avoid(p: Dictionary) -> void:
	var c := _v2(p.get("pos", [0, 0]))
	var yaw := deg_to_rad(float(p.get("rot", 0)))
	var pts: Array = []
	for it in _interactables:
		var d: Vector2 = _v2(it.get("pos", [0, 0])) - c
		if d.length() < 14.0:
			# world -> local: undo the building's yaw (Godot yaw turns +z toward +x)
			pts.append(Vector2(d.x * cos(yaw) - d.y * sin(yaw), d.x * sin(yaw) + d.y * cos(yaw)))
	Props.interior_avoid = pts


func _place(n: Node3D, p: Dictionary, parent: Node3D = null) -> void:
	n.position = _v3(p.get("pos", [0, 0]))
	n.rotation_degrees.y = float(p.get("rot", 0))
	(parent if parent else nav).add_child(n)


func _prop(p: Dictionary) -> void:
	var t: String = p.get("type", "")
	if p.has("scene") and ResourceLoader.exists(p["scene"]):
		var inst: Node3D = load(p["scene"]).instantiate()
		_place(inst, p)
		return
	var big := 0.0
	match t:
		"road":
			var rd := Props.road(_v2(p["from"]), _v2(p["to"]), float(p.get("width", 5)), p.get("style", "asphalt"))
			root.add_child(rd)
			if p.has("sidewalk") or p.has("shoulder"):
				var me := -1
				for i in roads.size():
					if roads[i][0] == _v2(p["from"]) and roads[i][1] == _v2(p["to"]):
						me = i
				root.add_child(Props.road_edges(_v2(p["from"]), _v2(p["to"]), float(p.get("width", 5)),
					float(p.get("sidewalk", 0.0)), float(p.get("shoulder", 0.0)), roads, me))
			return
		"lot":
			_place(Props.lot(p), p, root)
			return
		"plaza":
			var pz := Props.plaza(p)
			_place(pz, p, root)
			return
		"house":
			_set_interior_avoid(p)
			_place(Props.house(p), p); big = maxf(float(p.get("size", [8, 8])[0]), float(p.get("size", [8, 8])[1])) * 0.75
		"shop":
			_set_interior_avoid(p)
			_place(Props.shop(p), p); big = maxf(float(p.get("size", [8, 8])[0]), float(p.get("size", [8, 8])[1])) * 0.75
		"barn":
			_place(Props.barn(p), p); big = 10
		"zkit":
			# a placed Zombie Apocalypse kit model (CC0): containers, barriers, couches...
			var zm := Props.zkit(p.get("model", "barrel"))
			if zm == null:
				return
			var cs: Array = p.get("col", [])
			if cs.size() == 3:
				Props.col_box(Props.body(zm), Vector3(cs[0], cs[1], cs[2]), Vector3(0, float(cs[1]) / 2, 0))
			_place(zm, p); big = float(p.get("radius", 1.0))
		"street_sign":
			# stop / no parking / warning signs and traffic lights (Modular Street kit, CC0)
			var kind: String = p.get("model", "Sign_Stop")
			var sm := Props.street_model(kind, 4.0 if kind.begins_with("Traffic") else 5.0)
			if sm == null:
				return
			Props.col_cyl(Props.body(sm), 0.12, 3.0, Vector3(0, 1.5, 0))
			_place(sm, p); big = 0.8
		"farm":
			# silo, well, water tower, windmill... (Quaternius Farm Buildings, CC0)
			var fm := Props.farm_model(p.get("model", "Well"), float(p.get("scale", 1.0)))
			if fm == null:
				return
			Props.col_cyl(Props.body(fm), float(p.get("radius", 1.0)), 4.0, Vector3(0, 2.0, 0))
			_place(fm, p); big = float(p.get("radius", 1.0)) + 1.0
		"church":
			_place(Props.church(p), p); big = 16
		"gas_station":
			_place(Props.gas_station(p), p); big = 12
		"bandstand":
			_place(Props.bandstand(p), p); big = 6
		"car":
			_place(Props.car(p), p); big = 3.5
		"bus":
			_place(Props.bus(p), p); big = 7
		"barricade":
			_place(Props.barricade(p), p); big = 8
		"fence":
			nav.add_child(Props.fence(_v2(p["from"]), _v2(p["to"])))
			return
		"wall":
			nav.add_child(Props.fence(_v2(p["from"]), _v2(p["to"]), true))
			return
		"lamp":
			_place(Props.lamp(p, Settings.shadows_enabled() and int(Settings.get_val("shadows", 3)) >= 3), p); big = 1.5
		"fire_barrel":
			_place(Props.fire_barrel(p, float(Settings.get_val("particles", 1.0))), p); big = 2
			heat.append([_v3(p["pos"]), 4.5])
		"graves":
			_place(Props.graves(p), p); big = 6
		"scarecrow":
			_place(Props.scarecrow(p), p, root); big = 1.5
		"hay":
			_place(Props.hay(p), p); big = 1.5
		"crops":
			_place(Props.crops(p, foliage), p, root); big = maxf(float(p.get("size", [8, 8])[0]), float(p.get("size", [8, 8])[1])) * 0.6
		"bodies":
			_place(Props.bodies(p), p, root); big = 4
		"sign":
			_place(Props.sign_post(p), p, root); big = 1.5
		"tree", "pine", "rock", "bush", "dead_tree":
			var r := Props.rng_for(int(float(p.get("pos", [0, 0])[0]) * 97 + float(p.get("pos", [0, 0])[1]) * 13))
			var n: Node3D
			match t:
				"pine": n = Props.pine(r)
				"rock": n = Props.rock(r)
				"bush": n = Props.bush(r, leaf)
				_: n = Props.tree(r, 0.0 if t == "dead_tree" else leaf, t)
			if t != "bush" and t != "rock":
				if _felled(_v2(p.get("pos", [0, 0]))):
					return
				Props.col_cyl(Props.body(n), 0.35, 3.0, Vector3(0, 1.5, 0))
				_choppable(n, _v2(p.get("pos", [0, 0])))
			_place(n, p); big = 1.0
		_:
			push_warning("Unknown prop type: " + t)
			return
	if p.has("pos"):
		avoid_points.append([_v2(p["pos"]), big + 2.0])
		if FOOTPRINT.has(t):
			footprints.append([_v2(p["pos"]), _v2(p.get("size", FOOTPRINT[t])), float(p.get("rot", 0)), t])


func _interactable(d: Dictionary) -> void:
	var it := Interactable.new()
	it.setup(d)
	it.position = _v3(d.get("pos", [0, 0]))
	var t: String = d.get("type", "")
	match t:
		"container":
			if d.get("kind", "crate") != "car":
				var vis := Props.container(d.get("kind", "crate"))
				vis.rotation.y = hash(it.id) % 360
				it.add_child(vis)
				Props.solidify(vis)
			else:
				it.radius = 3.2
		"plan_table":
			Props.box(it, Vector3(1.6, 0.08, 1.0), Vector3(0, 0.95, 0), Mats.wood())
			for x in [-0.7, 0.7]:
				for z in [-0.4, 0.4]:
					Props.box(it, Vector3(0.08, 0.95, 0.08), Vector3(x, 0.47, z), Mats.wood())
			Props.col_box(Props.body(it), Vector3(1.6, 1.0, 1.0), Vector3(0, 0.5, 0))
			Props.box(it, Vector3(1.3, 0.01, 0.8), Vector3(0, 1.0, 0), Mats.painted("map", Color(0.7, 0.62, 0.45), Color(0.45, 0.35, 0.25), {"grime": 0.5, "noise_scale": 2.0}))
			var cl := OmniLight3D.new()
			cl.light_color = Color(1.0, 0.7, 0.4)
			cl.light_energy = 1.0
			cl.omni_range = 4
			cl.position = Vector3(0.5, 1.3, 0)
			cl.add_to_group("flicker")
			it.add_child(cl)
			Props.cyl(it, 0.05, 0.05, 0.2, Vector3(0.5, 1.1, 0.2), Mats.glow(Color(1, 0.8, 0.4), 2.0))
		"stash":
			Props.box(it, Vector3(1.4, 0.8, 0.8), Vector3(0, 0.4, 0), Mats.wood(Color(0.32, 0.22, 0.14)))
			Props.box(it, Vector3(1.45, 0.2, 0.85), Vector3(0, 0.88, 0), Mats.metal(Color(0.3, 0.25, 0.18)))
			for i in 3:
				Props.box(it, Vector3(0.6, 0.6, 0.6), Vector3(1.4 + i * 0.1, 0.3 + i * 0.6, 0.3 - i * 0.2), Mats.wood(Color(0.4, 0.3, 0.18)), Vector3(0, i * 20, 0))
			var sb := Props.body(it)
			Props.col_box(sb, Vector3(1.45, 1.0, 0.85), Vector3(0, 0.5, 0))
			Props.col_box(sb, Vector3(0.8, 1.9, 0.8), Vector3(1.5, 0.95, 0.1))
		"bed":
			Props.box(it, Vector3(1.0, 0.45, 2.1), Vector3(0, 0.22, 0), Mats.wood())
			Props.box(it, Vector3(0.95, 0.15, 2.0), Vector3(0, 0.5, 0), Mats.cloth(Color(0.45, 0.4, 0.32)))
			Props.box(it, Vector3(0.7, 0.12, 0.4), Vector3(0, 0.62, -0.75), Mats.cloth(Color(0.7, 0.66, 0.56)))
			Props.col_box(Props.body(it), Vector3(1.0, 0.65, 2.1), Vector3(0, 0.33, 0))
			it.radius = 2.0
		"travel":
			var sp := Props.sign_post({"text": d.get("label", "Road")})
			it.add_child(sp)
			Props.box(it, Vector3(1.2, 0.8, 2.0), Vector3(1.6, 0.6, 0), Mats.old_wood())
			Props.col_box(Props.body(it), Vector3(1.4, 1.2, 2.2), Vector3(1.6, 0.6, 0))
			Props.cyl(it, 0.45, 0.45, 0.1, Vector3(1.0, 0.45, 0.8), Mats.old_wood(), Vector3(0, 0, 90), 10)
			Props.cyl(it, 0.45, 0.45, 0.1, Vector3(1.0, 0.45, -0.8), Mats.old_wood(), Vector3(0, 0, 90), 10)
			var lamp := OmniLight3D.new()
			lamp.light_color = Color(1, 0.65, 0.35)
			lamp.light_energy = 1.5
			lamp.omni_range = 6
			lamp.position = Vector3(0, 2.6, 0)
			lamp.add_to_group("flicker")
			it.add_child(lamp)
			it.radius = 3.0
		"note":
			Props.cyl(it, 0.06, 0.07, 1.3, Vector3(0, 0.65, 0), Mats.old_wood())
			Props.col_cyl(Props.body(it), 0.12, 1.3, Vector3(0, 0.65, 0))
			Props.box(it, Vector3(0.45, 0.55, 0.02), Vector3(0, 1.2, 0.08), Mats.painted("paper", Color(0.8, 0.75, 0.62), Color(0.55, 0.48, 0.38), {"grime": 0.6, "snow_cover": 0.0}), Vector3(0, 0, 5))
		"rescue":
			it.radius = 2.8
			var rig := HumanoidRig.new()
			it.add_child(rig)
			var sd := Content.get_entry("survivors", d.get("survivor", ""))
			rig.build(sd.get("colors", {}), false, 1.0, hash(d.get("survivor", "")), sd.get("look", {}))
			it.set_meta("rig", rig)
			Props.tag_label(it, "HELP!", Vector3(0, 2.5, 0), 40)
		"nest":
			var n := Props.nest()
			it.add_child(n)
			Props.tag_label(it, "Nest: burn it", Vector3(0, 2.0, 0), 22, Color(1.0, 0.7, 0.45))
			it.remove_from_group("interactable")
			var body := StaticBody3D.new()
			body.name = "nest_" + str(d.get("id", "nest"))
			body.collision_layer = 4
			body.collision_mask = 0
			body.add_to_group("damageable")
			body.add_to_group("nests")
			body.set_meta("nest_id", d.get("id", "nest"))
			body.set_meta("hp", float(d.get("hp", 400)))
			body.set_meta("max_hp", float(d.get("hp", 400)))
			var cs := CollisionShape3D.new()
			var sh := CylinderShape3D.new()
			sh.radius = 2.0
			sh.height = 1.8
			cs.shape = sh
			cs.position.y = 0.9
			body.add_child(cs)
			it.add_child(body)
			nests[d.get("id", "nest")] = it
	# solid pieces go under the navmesh so paths (click-to-move, followers,
	# the dead) route around them instead of into them
	if t in ["container", "stash", "plan_table", "bed", "travel", "note"]:
		nav.add_child(it)
	else:
		root.add_child(it)
	interactables[it.id] = it


func _plot(pl: Dictionary) -> void:
	var holder := Node3D.new()
	holder.name = "Plot_" + pl["building"]
	holder.position = _v3(pl["pos"])
	holder.rotation_degrees.y = float(pl.get("rot", 0))
	nav.add_child(holder)
	plots[pl["building"]] = holder
	refresh_plot(pl["building"])


func refresh_plot(id: String) -> void:
	if not plots.has(id):
		return
	var holder: Node3D = plots[id]
	for c in holder.get_children():
		c.queue_free()
	var b: Dictionary = GameState.buildings.get(id, {"level": 0, "target": 0})
	var vis := Props.homestead_building(id, int(b["level"]), int(b["target"]) > int(b["level"]))
	holder.add_child(vis)
	if id == "farmhouse":
		heat.append([holder.position, 9.0])


## The wall's line on the ground, as (x, z) points. Data gives either a run of
## "points" (open ends butt against a building such as the barn, or "closed")
## or the older "center" + "radius" circle.
static func palisade_line(cfg: Dictionary) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if cfg.has("points"):
		for p in cfg["points"]:
			pts.append(_v2(p))
		if bool(cfg.get("closed", false)) and pts.size() > 2:
			pts.append(pts[0])
		return pts
	var c := _v2(cfg.get("center", [0, 0]))
	var rad := float(cfg.get("radius", 26))
	for i in 65:
		var a := TAU * i / 64.0
		pts.append(c + Vector2(cos(a), sin(a)) * rad)
	return pts


## Where the gate sits (it is snapped onto the wall line).
static func palisade_gate(cfg: Dictionary) -> Vector2:
	if cfg.has("gate"):
		return _v2(cfg["gate"])
	var a := deg_to_rad(float(cfg.get("gate_angle", 90)))
	return _v2(cfg.get("center", [0, 0])) + Vector2(cos(a), sin(a)) * float(cfg.get("radius", 26))


## Distance on the ground from p to the wall line.
static func palisade_dist(cfg: Dictionary, p: Vector2, line := PackedVector2Array()) -> float:
	if line.is_empty():
		line = palisade_line(cfg)
	var best := INF
	for i in line.size() - 1:
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1]).distance_to(p))
	return best


## Lengths along the line at each point.
static func _line_cum(line: PackedVector2Array) -> PackedFloat32Array:
	var cum := PackedFloat32Array([0.0])
	for i in range(1, line.size()):
		cum.append(cum[i - 1] + line[i].distance_to(line[i - 1]))
	return cum


## [position, direction] at distance s along the line.
static func _line_at(line: PackedVector2Array, cum: PackedFloat32Array, s: float) -> Array:
	for i in line.size() - 1:
		if s <= cum[i + 1] or i == line.size() - 2:
			var seg := cum[i + 1] - cum[i]
			var t := clampf((s - cum[i]) / maxf(seg, 0.001), 0.0, 1.0)
			return [line[i].lerp(line[i + 1], t), (line[i + 1] - line[i]).normalized()]
	return [line[0], Vector2.RIGHT]


## Distance along the line of the point on it closest to p.
static func _line_project(line: PackedVector2Array, cum: PackedFloat32Array, p: Vector2) -> float:
	var best := INF
	var bs := 0.0
	for i in line.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
		if q.distance_to(p) < best:
			best = q.distance_to(p)
			bs = cum[i] + q.distance_to(line[i])
	return bs


var palisade_body: StaticBody3D      # the wall's colliders (under Nav: paths go round it, through the gate)
var wall_repairs: Array = []         # "Repair wall" spots along the inside of the wall
var wall_gaps: Array = []            # [from, to] distances along the line with no wall (gate, breaches)
var gate_cuts: Array = []            # NavigationObstacle3D: where the open gate leaves stand, cut out of the paths
var gate_switch: Interactable        # "Open / Close the gate"
const WALL_THICK := 0.7
const WALL_H := 4.0
const GATE_OPEN_DEG := 80.0


## [look, colliders]: the wall as built shows section damage in steps
## (look) and leaves gaps where sections are broken through (colliders).
static func wall_keys() -> Array:
	var lvl := GameState.building_level("palisade")
	return ["%d/%s" % [lvl, GameState.wall_visual_key()], "%d/%s" % [lvl, GameState.wall_breach_key()]]


func build_palisade() -> void:
	for old in [palisade, palisade_body] + gate_cuts:
		if is_instance_valid(old):
			# out of the tree now, so a navmesh rebake this frame doesn't see it
			old.get_parent().remove_child(old)
			old.queue_free()
	palisade_body = null
	gate_cuts.clear()
	gate_switch = null
	wall_repairs.clear()
	wall_gaps.clear()
	palisade = Node3D.new()
	palisade.name = "Palisade"
	root.add_child(palisade)
	var keys := wall_keys()
	palisade.set_meta("vkey", keys[0])
	palisade.set_meta("bkey", keys[1])
	var cfg: Dictionary = area["palisade"]
	var lvl := GameState.building_level("palisade")
	if lvl <= 0:
		return
	var line := palisade_line(cfg)
	var cum := _line_cum(line)
	var total: float = cum[cum.size() - 1]
	var closed := line[0].distance_to(line[line.size() - 1]) < 0.01
	var c2 := _v2(cfg.get("center", [0, 0]))
	var gate_w := float(cfg.get("gate_width", 7))
	var gate_s := _line_project(line, cum, palisade_gate(cfg))
	var r := Props.rng_for(77)
	wall_gaps.append([gate_s - gate_w / 2.0, gate_s + gate_w / 2.0])
	# each section broken through by a horde leaves a gap in its middle; the
	# rest still stands
	var secs: Array = GameState.wall_sections() if area.get("kind") == "homestead" else []
	for i in secs.size():
		if GameState.wall_section_broken(i):
			var a: float = secs[i][0]
			var b: float = secs[i][1]
			var w := minf(4.0, (b - a) - 1.0)
			wall_gaps.append([(a + b) / 2.0 - w / 2.0, (a + b) / 2.0 + w / 2.0])
	# posts
	var post := CylinderMesh.new()
	post.top_radius = 0.24
	post.bottom_radius = 0.28
	post.height = 3.4 + lvl * 0.3
	post.radial_segments = 6
	post.rings = 1
	var tip := CylinderMesh.new()
	tip.top_radius = 0.0
	tip.bottom_radius = 0.24
	tip.height = 0.6
	tip.radial_segments = 6
	tip.rings = 1
	var xs: Array[Transform3D] = []
	var tips: Array[Transform3D] = []
	var n := maxi(2, roundi(total / 0.55))
	for i in n + (0 if closed else 1):
		var s := total * i / n
		if absf(s - gate_s) < gate_w / 2.0:
			continue
		var at := _line_at(line, cum, s)
		var p2: Vector2 = at[0]
		var d2: Vector2 = at[1]
		var p := Vector3(p2.x, 0, p2.y)
		var h := post.height * r.randf_range(0.9, 1.08)
		var basis := Basis(Vector3.UP, r.randf() * TAU)
		var fallen := _in_gap(s, 1) and r.randf() < 0.75
		if _in_gap(s, 1) and not fallen:
			continue   # torn out
		if fallen:
			basis = Basis(Vector3(d2.x, 0, d2.y), deg_to_rad(r.randf_range(50, 85) * (1 if r.randf() < 0.5 else -1))) * basis
		elif not secs.is_empty():
			# a damaged section: posts lean, split and sag, more the worse it is
			var f := GameState.wall_section_frac(GameState.wall_section_at(p2))
			var roll := float(hash(i * 7919 + 13) % 1000) / 1000.0
			if f > 0.02 and roll < 0.25 + f * 0.6:
				var lean := deg_to_rad((6.0 + 22.0 * f) * (0.5 + roll))
				basis = Basis(Vector3(d2.x, 0, d2.y), lean * (1.0 if hash(i) % 2 == 0 else -1.0)) * basis
				h *= 1.0 - 0.35 * f * roll
		xs.append(Transform3D(basis.scaled(Vector3(1, h / post.height, 1)), p + (basis * Vector3(0, h / 2, 0) if not fallen else Vector3(0, 0.5, 0))))
		if not fallen:
			tips.append(Transform3D(basis, p + basis * Vector3(0, h + 0.3, 0)))
	_multimesh(palisade, post, xs, Mats.wood(Color(0.34, 0.25, 0.16)))
	_multimesh(palisade, tip, tips, Mats.wood(Color(0.42, 0.32, 0.2)))
	# colliders: straight runs of at most 6 m along each stretch that stands
	palisade_body = Props.body(nav)
	palisade_body.name = "PalisadeWall"
	palisade_body.add_to_group("palisade")
	for run in _solid_runs(total):
		for i in line.size() - 1:
			var a := maxf(float(run[0]), cum[i])
			var b := minf(float(run[1]), cum[i + 1])
			if b - a < 0.05:
				continue
			var pieces := maxi(1, ceili((b - a) / 6.0))
			for k in pieces:
				var u := lerpf(a, b, float(k) / pieces)
				var v := lerpf(a, b, float(k + 1) / pieces)
				# overlap at corners and joints; stop flush at an open end
				var e0 := 0.0 if (u < 0.01 and not closed) else WALL_THICK / 2.0
				var e1 := 0.0 if (v > total - 0.01 and not closed) else WALL_THICK / 2.0
				var d := (line[i + 1] - line[i]).normalized()
				var pa := line[i] + d * (u - cum[i] - e0)
				var pb := line[i] + d * (v - cum[i] + e1)
				var mid := (pa + pb) / 2.0
				Props.col_box(palisade_body, Vector3(pa.distance_to(pb), WALL_H, WALL_THICK), Vector3(mid.x, WALL_H / 2.0, mid.y),
					Vector3(0, rad_to_deg(atan2(-d.y, d.x)), 0))
	# braces and iron plates on higher levels, on the outside face
	if lvl >= 2:
		var plate := BoxMesh.new()
		plate.size = Vector3(1.6, 1.2, 0.08) if lvl >= 3 else Vector3(2.0, 0.18, 0.12)
		var pxs: Array[Transform3D] = []
		var n2 := maxi(1, int(total / 2.2))
		for i in n2:
			var s := total * (i + 0.5) / n2
			if _in_gap(s, 0, 1.0):
				continue
			var at := _line_at(line, cum, s)
			var p2: Vector2 = at[0]
			var d2: Vector2 = at[1]
			var out := Vector2(d2.y, -d2.x)
			if (p2 - c2).dot(out) < 0.0:
				out = -out
			var p := Vector3(p2.x + out.x * 0.32, 0, p2.y + out.y * 0.32)
			var b := Basis(Vector3.UP, atan2(-d2.y, d2.x))
			if lvl < 3:
				b = b * Basis(Vector3(0, 0, 1), deg_to_rad(25 if i % 2 == 0 else -25))
			pxs.append(Transform3D(b, p + Vector3(0, 1.4 if lvl >= 3 else 1.6, 0)))
		_multimesh(palisade, plate, pxs, Mats.metal(Color(0.3, 0.28, 0.25)) if lvl >= 3 else Mats.wood(Color(0.4, 0.3, 0.2)))
	# gate: its doors are outside Nav, so paths always lead through it; at
	# night (closed) the dead pile up against it and batter the wall
	var g_at := _line_at(line, cum, gate_s)
	var g2: Vector2 = g_at[0]
	var gd: Vector2 = g_at[1]
	var gate := StaticBody3D.new()
	gate.name = "Gate"
	gate.collision_layer = 1
	gate.add_to_group("palisade")
	gate.add_to_group("gate")
	palisade.add_child(gate)
	gate.position = Vector3(g2.x, 0, g2.y)
	gate.rotation.y = atan2(-gd.y, gd.x)
	for side in [-1, 1]:
		var door := Node3D.new()
		door.name = "Door%d" % side
		door.position = Vector3(side * gate_w / 2, 0, 0)
		gate.add_child(door)
		Props.box(door, Vector3(gate_w / 2 - 0.1, 3.2, 0.25), Vector3(-side * (gate_w / 4), 1.6, 0), Mats.wood(Color(0.3, 0.22, 0.14)))
		Props.box(door, Vector3(gate_w / 2 - 0.1, 0.25, 0.3), Vector3(-side * (gate_w / 4), 2.4, 0.05), Mats.metal(Color(0.2, 0.18, 0.16)))
		Props.box(door, Vector3(gate_w / 2 - 0.1, 0.25, 0.3), Vector3(-side * (gate_w / 4), 0.8, 0.05), Mats.metal(Color(0.2, 0.18, 0.16)))
		# each door leaf is solid too, so an open door can't be walked through
		Props.col_box(Props.body(door), Vector3(gate_w / 2 - 0.3, 3.2, 0.25), Vector3(-side * (gate_w / 4 + 0.1), 1.6, 0))
		# the open leaf is cut out of the paths, so the dead walk round it
		# through the gateway instead of snagging on its back
		var open_xf := Transform3D(Basis(Vector3.UP, atan2(-gd.y, gd.x)), Vector3(g2.x, 0, g2.y)) \
			* Transform3D(Basis(Vector3.UP, deg_to_rad(GATE_OPEN_DEG * side)), Vector3(side * gate_w / 2, 0, 0))
		var cx: float = -side * (gate_w / 4 + 0.1)
		var hl := (gate_w / 2 - 0.3) / 2.0 + 0.5
		var ht := 0.125 + 0.6
		var ob := NavigationObstacle3D.new()
		ob.name = "GateLeafCut%d" % side
		ob.avoidance_enabled = false
		ob.affect_navigation_mesh = true
		ob.carve_navigation_mesh = true
		ob.height = 3.2
		var vs := PackedVector3Array()
		for c in [Vector3(cx - hl, 0, -ht), Vector3(cx + hl, 0, -ht), Vector3(cx + hl, 0, ht), Vector3(cx - hl, 0, ht)]:
			vs.append(open_xf * c)
		ob.vertices = vs
		nav.add_child(ob)
		gate_cuts.append(ob)
	var gc := CollisionShape3D.new()
	var gs := BoxShape3D.new()
	gs.size = Vector3(gate_w, 3.2, 0.5)
	gc.shape = gs
	gc.position.y = 1.6
	gc.name = "Shape"
	gate.add_child(gc)
	for side in [-1, 1]:
		var tower := Node3D.new()
		var tp: Vector2 = g2 + gd * float(side) * (gate_w / 2 + 0.6)
		tower.position = Vector3(tp.x, 0, tp.y)
		palisade.add_child(tower)
		Props.cyl(tower, 0.4, 0.45, 4.6, Vector3(0, 2.3, 0), Mats.wood(Color(0.3, 0.22, 0.14)))
		Props.col_cyl(palisade_body, 0.5, 4.6, Vector3(tp.x, 2.3, tp.y))
		var torch := OmniLight3D.new()
		torch.light_color = Color(1.0, 0.55, 0.25)
		torch.light_energy = 1.8
		torch.omni_range = 9
		torch.position = Vector3(0, 4.9, 0)
		torch.add_to_group("night_light")
		torch.add_to_group("flicker")
		tower.add_child(torch)
		tower.add_child(Props.fire_particles(Vector3(0, 4.7, 0), 0.15, 0.4))
	# repair spots every 4 m along the inside face (shown only while damaged)
	var spots := maxi(1, int(total / 4.0))
	for i in spots:
		var s := total * (i + 0.5) / spots
		if absf(s - gate_s) < gate_w / 2.0 + 1.0:
			continue
		var at := _line_at(line, cum, s)
		var p2: Vector2 = at[0]
		var d2: Vector2 = at[1]
		var inward := Vector2(-d2.y, d2.x)
		if (c2 - p2).dot(inward) < 0.0:
			inward = -inward
		var it := Interactable.new()
		var sec := GameState.wall_section_at(p2) if not secs.is_empty() else -1
		it.setup({"type": "wall_repair", "id": "wall_repair_%d" % i, "label": "Repair wall (uses wood)", "section": sec})
		it.position = Vector3(p2.x + inward.x * 0.9, 0, p2.y + inward.y * 0.9)
		it.radius = 2.6
		palisade.add_child(it)
		wall_repairs.append(it)
	# the gate can be opened or shut by hand, from either side
	gate_switch = Interactable.new()
	gate_switch.setup({"type": "gate", "id": "gate_switch", "label": "Open the gate"})
	gate_switch.position = Vector3(g2.x, 0, g2.y)
	gate_switch.radius = 3.6
	palisade.add_child(gate_switch)
	update_wall_repair()


## A repair prompt shows only along a damaged section, and mends that section.
func update_wall_repair() -> void:
	var up := GameState.building_level("palisade") > 0
	for it in wall_repairs:
		if not is_instance_valid(it):
			continue
		var sec := int(it.data.get("section", -1))
		var need := GameState.wall_section_wood(sec) if up and sec >= 0 else 0
		it.visible = need > 0
		if need > 0:
			it.data["label"] = "Repair wall (uses %d wood)" % need


## Is distance s along the line inside the gate or a breach? (from index `first`)
func _in_gap(s: float, first := 0, pad := 0.0) -> bool:
	for i in range(first, wall_gaps.size()):
		if s > float(wall_gaps[i][0]) - pad and s < float(wall_gaps[i][1]) + pad:
			return true
	return false


## The stretches of the line where the wall stands: [from, to] distances.
func _solid_runs(total: float) -> Array:
	var gaps := wall_gaps.duplicate()
	gaps.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var runs: Array = []
	var s := 0.0
	for g in gaps:
		if float(g[0]) > s:
			runs.append([s, minf(float(g[0]), total)])
		s = maxf(s, float(g[1]))
	if s < total:
		runs.append([s, total])
	return runs


static func _multimesh(parent: Node3D, mesh: Mesh, xs: Array[Transform3D], mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	parent.add_child(inst)


func _blocked(p: Vector2, extra := 0.0, check_road := true) -> bool:
	for a in avoid_points:
		if p.distance_to(a[0]) < float(a[1]) + extra:
			return true
	if check_road:
		for r in roads:
			if Geometry2D.get_closest_point_to_segment(p, r[0], r[1]).distance_to(p) < float(r[2]) + 1.5 + extra:
				return true
	if area.has("palisade"):
		if _pal_line.is_empty():
			_pal_line = palisade_line(area["palisade"])
		if palisade_dist(area["palisade"], p, _pal_line) < 3.0 + extra:
			return true
	return false


## Trees can be cut down for wood (see Game.chop_tree). Each one is keyed by
## its spot, and felled ones are remembered per area so they stay down.
static func tree_key(p: Vector2) -> String:
	return "%d_%d" % [roundi(p.x * 2.0), roundi(p.y * 2.0)]


func _felled(p: Vector2) -> bool:
	var id := str(area.get("id", ""))
	return id != "" and GameState.area_state(id).get("felled", {}).has(tree_key(p))


func _choppable(n: Node3D, p: Vector2) -> void:
	n.add_to_group("choppable")
	n.set_meta("tree_key", tree_key(p))


func _scatter(s: Dictionary, size: Vector2) -> void:
	var t: String = s.get("type", "tree")
	var r := Props.rng_for(int(area.get("seed", 1)) * 31 + hash(t))
	if t == "grass":
		var avoid := func(p: Vector2) -> bool:
			for rd in roads:
				if Geometry2D.get_closest_point_to_segment(p, rd[0], rd[1]).distance_to(p) < float(rd[2]) + 0.3:
					return true
			for a in avoid_points:
				if float(a[1]) > 4.0 and p.distance_to(a[0]) < float(a[1]) * 0.7:
					return true
			return worn(p) > 0.35
		var g := Props.grass_field(size, float(s.get("density", 1.0)) * foliage * 0.8, avoid, int(area.get("seed", 1)))
		root.add_child(g)
		return
	var count := int(s.get("count", 10))
	if t in ["bush", "debris"]:
		count = int(count * foliage)
	var placed := 0
	var tries := 0
	while placed < count and tries < count * 12:
		tries += 1
		var p: Vector2
		if s.has("rect"):
			var rc: Array = s["rect"]
			p = Vector2(r.randf_range(float(rc[0]), float(rc[2])), r.randf_range(float(rc[1]), float(rc[3])))
		else:
			var a := r.randf() * TAU
			var rr := sqrt(r.randf_range(pow(float(s.get("min_r", 0)), 2), pow(float(s.get("max_r", 50)), 2)))
			p = Vector2(cos(a), sin(a)) * rr
		var check_road: bool = s.get("avoid_road", true) or t in ["tree", "pine", "orchard", "rock", "dead_tree"]
		if _blocked(p, 0.0, check_road and t != "debris"):
			continue
		var inside_a: bool = absf(p.x) < size.x / 2 and absf(p.y) < size.y / 2
		if inside_a and t in ["tree", "orchard", "dead_tree", "pine"] and _felled(p):
			placed += 1
			continue
		var n: Node3D
		var col_r := 0.0
		match t:
			"tree", "orchard", "dead_tree":
				n = Props.tree(r, 0.0 if t == "dead_tree" else leaf, t)
				col_r = 0.35
			"pine":
				n = Props.pine(r)
				col_r = 0.4
			"rock":
				n = Props.rock(r)
			"bush":
				n = Props.bush(r, leaf)
			"debris":
				n = Props.debris(r)
			_:
				continue
		n.position = Vector3(p.x, 0, p.y)
		n.rotation.y = r.randf() * TAU
		var inside: bool = absf(p.x) < size.x / 2 and absf(p.y) < size.y / 2
		if col_r > 0.0 and inside:
			var b := Props.body(n)
			Props.col_cyl(b, col_r, 3.0, Vector3(0, 1.5, 0))
			nav.add_child(n)
			_choppable(n, p)
		else:
			root.add_child(n)
		if t in ["tree", "pine", "rock", "orchard"]:
			avoid_points.append([p, 1.5])
		placed += 1
