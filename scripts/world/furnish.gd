extends RefCounted
## Furniture and fittings inside houses and shops: kitchens, living rooms,
## bedrooms, shop shelving, counters and workshop gear, built procedurally
## from boxes and cylinders. Every piece's parts are merged into one mesh per
## material, so a furnished building costs a few hundred draw calls at most.
## Loaded with load() from Props.house; no class_name on purpose.
##
## Building local space: floor top at FLOOR, footprint centred on the origin,
## front wall (door gap) at +z. Pieces are built facing +z and rotated in.

const FLOOR := 0.12

const CAB := [Color(0.6, 0.57, 0.5), Color(0.4, 0.44, 0.37), Color(0.38, 0.41, 0.44), Color(0.44, 0.32, 0.21), Color(0.56, 0.5, 0.39)]
const TOPS := [Color(0.5, 0.48, 0.44), Color(0.28, 0.27, 0.26), Color(0.52, 0.4, 0.27), Color(0.6, 0.58, 0.52)]
const WOODS := [Color(0.38, 0.26, 0.16), Color(0.3, 0.2, 0.13), Color(0.46, 0.34, 0.22), Color(0.26, 0.19, 0.14)]
const FABRIC := [Color(0.42, 0.3, 0.22), Color(0.3, 0.34, 0.29), Color(0.45, 0.4, 0.32), Color(0.4, 0.23, 0.19), Color(0.28, 0.3, 0.37), Color(0.5, 0.45, 0.38)]
const BEDDING := [Color(0.6, 0.55, 0.46), Color(0.36, 0.4, 0.48), Color(0.5, 0.32, 0.3), Color(0.44, 0.49, 0.4), Color(0.62, 0.6, 0.56)]
const BOOKS := [Color(0.45, 0.15, 0.12), Color(0.2, 0.27, 0.38), Color(0.25, 0.34, 0.24), Color(0.55, 0.47, 0.32), Color(0.3, 0.24, 0.2), Color(0.6, 0.55, 0.45)]
const GROCERY := [Color(0.62, 0.2, 0.14), Color(0.7, 0.56, 0.24), Color(0.24, 0.34, 0.52), Color(0.3, 0.46, 0.28), Color(0.74, 0.7, 0.6), Color(0.55, 0.34, 0.18), Color(0.62, 0.42, 0.36), Color(0.36, 0.3, 0.46), Color(0.8, 0.62, 0.3)]
const DRINKS := [Color(0.55, 0.15, 0.12), Color(0.2, 0.35, 0.22), Color(0.75, 0.72, 0.65), Color(0.25, 0.3, 0.5), Color(0.6, 0.45, 0.15)]
const PHARMA := [Color(0.78, 0.76, 0.7), Color(0.58, 0.68, 0.72), Color(0.74, 0.58, 0.58), Color(0.54, 0.64, 0.5), Color(0.8, 0.7, 0.48), Color(0.66, 0.62, 0.74)]
const HARDWARE := [Color(0.6, 0.2, 0.12), Color(0.75, 0.55, 0.15), Color(0.24, 0.34, 0.5), Color(0.42, 0.42, 0.4), Color(0.3, 0.44, 0.25), Color(0.55, 0.42, 0.28)]
const PAWN := [Color(0.12, 0.12, 0.12), Color(0.3, 0.3, 0.32), Color(0.45, 0.32, 0.2), Color(0.55, 0.5, 0.45), Color(0.2, 0.22, 0.28), Color(0.5, 0.15, 0.12)]

static var _root: Node3D
static var _r: RandomNumberGenerator
static var _occ: Array[Rect2] = []
static var _avoid: Array[Vector2] = []
static var _wins: Array[Rect2] = []
static var _in := Rect2()
static var _door := Rect2()
static var _burnt := false
static var _batches: Dictionary = {}
static var _glass_m: StandardMaterial3D


static func furnish(root: Node3D, kind: String, w: float, dp: float, rng: RandomNumberGenerator, ruined: bool, avoid: Array, margin: float) -> void:
	_root = Node3D.new()
	_root.name = "Interior"
	root.add_child(_root)
	# same-sized buildings share the house seed: mix in what is around them
	_r = RandomNumberGenerator.new()
	_r.seed = rng.randi() ^ hash(str(avoid))
	_burnt = ruined
	_occ.clear()
	_avoid.clear()
	_batches.clear()
	for a in avoid:
		if a is Vector2:
			_avoid.append(a)
	_in = Rect2(-w / 2 + margin, -dp / 2 + margin, w - margin * 2, dp - margin * 2)
	_door = Rect2(-1.4, dp / 2 - 2.6, 2.8, 3.0)
	var kit := margin > 0.3
	_windows(w, dp, kit, ruined)
	if ruined:
		_ruins(kind)
	else:
		match kind:
			"grocery": _grocery()
			"pharmacy": _pharmacy()
			"hardware": _hardware()
			"pawn": _pawn()
			"bank": _bank()
			"bakery": _bakery()
			"garage": _garage()
			_: _home(kit)
	if OS.has_environment("DS_FURN_DEBUG"):
		var names: Array = []
		for c in _root.get_children():
			names.append("%s(%.1f,%.1f)" % [c.name, c.position.x, c.position.z])
		print("[Furnish] ", kind, " ", w, "x", dp, " avoid=", _avoid, " n=", names.size(), " ", names)
	_flush()
	_root = null


# ====================================================================== layout

## Floor strips in front of windows, where nothing taller than a counter goes.
static func _windows(w: float, dp: float, kit: bool, ruined: bool) -> void:
	_wins.clear()
	if ruined:
		return
	if kit:
		_wins.append(Rect2(_in.position.x, _in.end.y - 1.0, _in.size.x, 1.0))
		return
	var nwin := maxi(1, int(w / 3.5))
	for i in nwin:
		var x := -w / 2 + (i + 0.5) * w / nwin
		if absf(x) < 2.2 * 0.8:
			continue
		_wins.append(Rect2(x - 0.85, _in.position.y, 1.7, 1.0))
		_wins.append(Rect2(x - 0.85, _in.end.y - 1.0, 1.7, 1.0))
	_wins.append(Rect2(_in.position.x, -0.85, 1.0, 1.7))
	_wins.append(Rect2(_in.end.x - 1.0, -0.85, 1.0, 1.7))


static func _foot(x: float, z: float, yaw: float, size: Vector2) -> Rect2:
	var quarter := absf(fmod(absf(yaw), 180.0) - 90.0) < 1.0
	var e := Vector2(size.y, size.x) if quarter else size
	return Rect2(x - e.x / 2, z - e.y / 2, e.x, e.y)


static func _fdir(yaw: float) -> Vector2:
	var a := deg_to_rad(yaw)
	return Vector2(sin(a), cos(a)).round()


static func _free(rc: Rect2, tall: bool) -> bool:
	if not _in.grow(0.01).encloses(rc):
		return false
	if rc.intersects(_door):
		return false
	for v in _avoid:
		var cl := Vector2(clampf(v.x, rc.position.x, rc.end.x), clampf(v.y, rc.position.y, rc.end.y))
		if cl.distance_to(v) < 1.0:
			return false
	for o in _occ:
		if o.intersects(rc):
			return false
	if tall:
		for wr in _wins:
			if wr.intersects(rc):
				return false
	return true


## Reserve a footprint and return a node there (or null if it does not fit).
## front: walking space kept clear in front of the piece; pad: space all round.
static func _place(x: float, z: float, yaw: float, size: Vector2, front := 0.0, tall := false, pad := 0.0) -> Node3D:
	var rc := _foot(x, z, yaw, size).grow(-0.02)
	if not _free(rc, tall):
		return null
	var keep := rc.grow(pad)
	if front > 0.0:
		var d := _fdir(yaw)
		var ahead := Rect2(rc.position + d * front, rc.size)
		ahead = rc.merge(ahead)
		for o in _occ:
			if o.intersects(ahead):
				return null
		keep = keep.merge(ahead)
	for o in _occ:
		if o.intersects(keep):
			return null
	_occ.append(keep)
	var n := Node3D.new()
	n.position = Vector3(x, FLOOR, z)
	n.rotation_degrees.y = yaw
	_root.add_child(n)
	return n


## A piece against a wall, facing into the room. side: 0 back, 1 right (+x),
## 2 front, 3 left (-x); along is x for back/front walls and z for the sides.
static func _wall(side: int, along: float, size: Vector2, front := 0.0, tall := false, pad := 0.0) -> Node3D:
	match side:
		0:
			return _place(along, _in.position.y + size.y / 2, 0.0, size, front, tall, pad)
		1:
			return _place(_in.end.x - size.y / 2, along, -90.0, size, front, tall, pad)
		2:
			return _place(along, _in.end.y - size.y / 2, 180.0, size, front, tall, pad)
	return _place(_in.position.x + size.y / 2, along, 90.0, size, front, tall, pad)


static func _wall_scan(side: int, a0: float, a1: float, size: Vector2, front := 0.0, tall := false, pad := 0.0) -> Node3D:
	var steps := maxi(1, int(absf(a1 - a0) / 0.25))
	for i in steps + 1:
		var n := _wall(side, lerpf(a0, a1, float(i) / steps), size, front, tall, pad)
		if n:
			return n
	return null


## Fill a wall with modules of up to mlen metres; the builder gets (node, length).
static func _wall_run(side: int, a0: float, a1: float, mlen: float, depth: float, tall: bool, build: Callable, front := 0.0) -> void:
	var dir := signf(a1 - a0)
	var a := a0
	while absf(a1 - a) >= 0.9:
		var ml := minf(mlen, absf(a1 - a))
		var n := _wall(side, a + dir * ml / 2, Vector2(ml, depth), front, tall)
		if n:
			build.call(n, ml)
			a += dir * ml
		else:
			a += dir * 0.25


static func _side_of(sign_x: float) -> int:
	return 1 if sign_x > 0 else 3


static func _flip() -> float:
	return 1.0 if _r.randf() < 0.5 else -1.0


static func _pick(a: Array) -> Variant:
	return a[_r.randi() % a.size()]


static func _rand_spot(size: Vector2, tries := 12, yaw := 0.0) -> Node3D:
	for t in tries:
		var x := _r.randf_range(_in.position.x + size.x / 2, _in.end.x - size.x / 2)
		var z := _r.randf_range(_in.position.y + size.y / 2, _in.end.y - size.y / 2)
		var n := _place(x, z, yaw, size)
		if n:
			return n
	return null


# ====================================================================== mesh batching

static func _add(n: Node3D, mesh: Mesh, xf: Transform3D, mat: Material) -> void:
	if not _batches.has(n):
		_batches[n] = {}
	var per: Dictionary = _batches[n]
	if not per.has(mat):
		var nst := SurfaceTool.new()
		nst.begin(Mesh.PRIMITIVE_TRIANGLES)
		per[mat] = nst
	var st: SurfaceTool = per[mat]
	st.append_from(mesh, 0, xf)


static func _xf(pos: Vector3, rot: Vector3, scl := Vector3.ONE) -> Transform3D:
	var b := Basis.from_euler(rot * (PI / 180.0)) * Basis.from_scale(scl)
	return Transform3D(b, pos)


static func _b(n: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> void:
	var m := BoxMesh.new()
	m.size = size
	_add(n, m, _xf(pos, rot), mat)


static func _cy(n: Node3D, rt: float, rb: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, sides := 10) -> void:
	var m := CylinderMesh.new()
	m.top_radius = rt
	m.bottom_radius = rb
	m.height = h
	m.radial_segments = sides
	m.rings = 1
	_add(n, m, _xf(pos, rot), mat)


static func _sp(n: Node3D, r: float, pos: Vector3, mat: Material, scl := Vector3.ONE, rot := Vector3.ZERO) -> void:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2
	m.radial_segments = 8
	m.rings = 4
	_add(n, m, _xf(pos, rot, scl), mat)


static func _flush() -> void:
	for k in _batches:
		var node: Node3D = k
		var per: Dictionary = _batches[k]
		for mat in per:
			var st: SurfaceTool = per[mat]
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = mat
			if mat == _glass_m:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(mi)
	_batches.clear()


static func _col(n: Node3D, size: Vector3, pos: Vector3) -> void:
	var b := Props.body(n)
	Props.col_box(b, size, pos)


# ====================================================================== materials

static func _pm(key: String, c: Color, opts := {}) -> Material:
	var o := {"snow_cover": 0.0, "grime": 0.35}
	o.merge(opts, true)
	if _burnt:
		c = c.darkened(0.8).lerp(Color(0.07, 0.06, 0.05), 0.5)
		o["grime"] = 0.8
		o["metallic"] = 0.0
	return Mats.painted(key, c, null, o)


static func _wd(c: Color) -> Material:
	return _pm("wood", c, {"stripes": 3.2, "grime": 0.4, "noise_scale": 0.5})

static func _vn(c: Color) -> Material:
	return _pm("veneer", c, {"stripes": 6.0, "grime": 0.3, "noise_scale": 0.6, "roughness_base": 0.6})

static func _pt(c: Color) -> Material:
	return _pm("furn", c, {"grime": 0.3, "noise_scale": 0.8, "roughness_base": 0.7})

static func _fb(c: Color) -> Material:
	return _pm("cloth", c, {"grime": 0.4, "noise_scale": 1.2})

static func _st(c := Color(0.5, 0.5, 0.48)) -> Material:
	return _pm("steel", c * Color(0.8, 0.8, 0.8), {"metallic": 0.4, "roughness_base": 0.5, "grime": 0.2, "noise_scale": 2.0})

static func _rust(c := Color(0.35, 0.33, 0.3)) -> Material:
	return _pm("metal", c, {"metallic": 0.5, "roughness_base": 0.6, "grime": 0.5, "noise_scale": 0.6})

static func _en(c := Color(0.72, 0.7, 0.64)) -> Material:
	return _pm("enamel", c * Color(0.9, 0.9, 0.9), {"roughness_base": 0.35, "grime": 0.25, "noise_scale": 2.0})

static func _bk() -> Material:
	return _pm("blk", Color(0.05, 0.05, 0.055), {"grime": 0.1, "roughness_base": 0.3})

static func _cd() -> Material:
	return _pm("card", Color(0.55, 0.42, 0.28), {"grime": 0.4, "noise_scale": 1.5})

static func _pp() -> Material:
	return _pm("paper", Color(0.76, 0.74, 0.67), {"grime": 0.3})

static func _gd(c: Color) -> Material:
	c = c.lerp(Color(0.46, 0.43, 0.39), 0.3)
	return _pm("goods", c, {"grime": 0.25, "noise_scale": 2.5, "roughness_base": 0.6})

static func _gl() -> Material:
	if _burnt:
		return _bk()
	if _glass_m == null:
		_glass_m = StandardMaterial3D.new()
		_glass_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass_m.albedo_color = Color(0.6, 0.7, 0.72, 0.16)
		_glass_m.roughness = 0.08
		_glass_m.metallic = 0.3
	return _glass_m


# ====================================================================== generic parts

## Products along a shelf from x0 to x1, standing on y, centred on z.
static func _goods(n: Node3D, x0: float, x1: float, y: float, z: float, depth: float, hmax: float, loot: float, pal: Array, wmin := 0.1, wmax := 0.32) -> void:
	var x := x0
	while x1 - x > 0.12:
		var cw := minf(_r.randf_range(wmin, wmax), x1 - x)
		if _r.randf() > loot:
			var ch := hmax * _r.randf_range(0.45, 0.85)
			var c: Color = pal[_r.randi() % pal.size()]
			var d := depth * _r.randf_range(0.7, 1.0)
			_b(n, Vector3(cw - 0.025, ch, d), Vector3(x + cw / 2, y + ch / 2, z), _gd(c))
		x += cw


static func _books(n: Node3D, x0: float, x1: float, y: float, z: float, hmax := 0.26, fill := 0.75) -> void:
	var x := x0
	while x1 - x > 0.06:
		var cw := minf(_r.randf_range(0.06, 0.22), x1 - x)
		if _r.randf() < fill:
			var ch := hmax * _r.randf_range(0.7, 1.0)
			var c: Color = _pick(BOOKS)
			_b(n, Vector3(cw - 0.008, ch, 0.18), Vector3(x + cw / 2, y + ch / 2, z), _gd(c))
		elif _r.randf() < 0.3:
			var c2: Color = _pick(BOOKS)
			_b(n, Vector3(0.2, 0.04, 0.15), Vector3(x + 0.1, y + 0.02, z), _gd(c2), Vector3(0, _r.randf_range(-20, 20), 0))
		x += cw


static func _chair(n: Node3D, pos: Vector3, yaw: float, c: Color, tipped := false) -> void:
	var ch := Node3D.new()
	ch.position = pos
	ch.rotation_degrees = Vector3(0, yaw, 0)
	if tipped:
		ch.position.y += 0.22
		ch.rotation_degrees = Vector3(90, yaw, _r.randf_range(-15, 15))
	n.add_child(ch)
	var m := _vn(c)
	_b(ch, Vector3(0.44, 0.05, 0.42), Vector3(0, 0.45, 0), m)
	for lx: float in [-0.19, 0.19]:
		for lz: float in [-0.18, 0.18]:
			_b(ch, Vector3(0.04, 0.43, 0.04), Vector3(lx, 0.215, lz), m)
	for lx: float in [-0.19, 0.19]:
		_b(ch, Vector3(0.04, 0.5, 0.04), Vector3(lx, 0.72, -0.19), m)
	_b(ch, Vector3(0.42, 0.16, 0.03), Vector3(0, 0.86, -0.19), m)
	_b(ch, Vector3(0.42, 0.05, 0.03), Vector3(0, 0.64, -0.19), m)


static func _table(n: Node3D, l: float, d: float, h: float, m: Material, pos := Vector3.ZERO) -> void:
	_b(n, Vector3(l, 0.05, d), pos + Vector3(0, h - 0.025, 0), m)
	_b(n, Vector3(l - 0.12, 0.08, d - 0.12), pos + Vector3(0, h - 0.09, 0), m)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_b(n, Vector3(0.06, h - 0.05, 0.06), pos + Vector3(sx * (l / 2 - 0.08), (h - 0.05) / 2, sz * (d / 2 - 0.08)), m)


## A cabinet front: doors (or drawers) with seams and handles on the +z face at fz.
static func _doors(n: Node3D, w: float, y0: float, h: float, fz: float, count: int, m: Material, drawers := false) -> void:
	var dw := w / count
	var hm := _st(Color(0.6, 0.58, 0.52))
	for i in count:
		var cx := -w / 2 + dw * (i + 0.5)
		if drawers:
			_b(n, Vector3(w - 0.04, h / count - 0.03, 0.02), Vector3(0, y0 + h / count * (i + 0.5), fz + 0.01), m)
			_b(n, Vector3(0.14, 0.02, 0.025), Vector3(0, y0 + h / count * (i + 0.5) + h / count * 0.25, fz + 0.03), hm)
			continue
		_b(n, Vector3(dw - 0.03, h - 0.03, 0.02), Vector3(cx, y0 + h / 2, fz + 0.01), m)
		var hx := cx + (dw / 2 - 0.06) * (1.0 if i % 2 == 0 else -1.0)
		if count == 1:
			hx = cx + dw / 2 - 0.06
		_b(n, Vector3(0.02, 0.12, 0.025), Vector3(hx, y0 + h - 0.12, fz + 0.03), hm)


static func _counter(n: Node3D, l: float, d: float, h: float, body_c: Color, top_c: Color, doors := true) -> void:
	var bm := _pt(body_c)
	_b(n, Vector3(l, 0.1, d - 0.08), Vector3(0, 0.05, -0.04), _bk())
	_b(n, Vector3(l, h - 0.14, d - 0.02), Vector3(0, 0.1 + (h - 0.14) / 2, -0.01), bm)
	_b(n, Vector3(l + 0.03, 0.04, d + 0.03), Vector3(0, h - 0.02, 0.0), _pt(top_c))
	if doors:
		var seg := maxi(1, int(round(l / 0.9)))
		for i in seg:
			var cx := -l / 2 + l / seg * (i + 0.5)
			_b(n, Vector3(l / seg - 0.05, h - 0.3, 0.02), Vector3(cx, 0.1 + (h - 0.3) / 2 + 0.03, d / 2 + 0.005), bm)
	_col(n, Vector3(l, h, d), Vector3(0, h / 2, 0))


static func _wall_shelf(n: Node3D, l: float, pal: Array, loot: float, h := 1.9, depth := 0.45, levels := 4) -> void:
	var fm := _st(Color(0.55, 0.54, 0.5))
	_b(n, Vector3(l, h, 0.03), Vector3(0, h / 2, -depth / 2 + 0.015), _pt(Color(0.5, 0.48, 0.44)))
	for ex: float in [-1.0, 1.0]:
		_b(n, Vector3(0.04, h, depth), Vector3(ex * (l / 2 - 0.02), h / 2, 0), fm)
	_b(n, Vector3(l, 0.1, depth), Vector3(0, 0.05, 0), _bk())
	var step := (h - 0.15) / levels
	for i in levels:
		var y := 0.1 + i * step
		_b(n, Vector3(l - 0.06, 0.025, depth - 0.02), Vector3(0, y, 0), fm)
		_goods(n, -l / 2 + 0.05, l / 2 - 0.05, y + 0.012, 0.02, depth - 0.1, minf(0.34, step - 0.08), loot, pal)
	_b(n, Vector3(l, 0.025, depth), Vector3(0, h, 0), fm)
	_col(n, Vector3(l, h, depth), Vector3(0, h / 2, 0))


static func _gondola(n: Node3D, l: float, pal: Array, loot: float, h := 1.4) -> void:
	var fm := _st(Color(0.62, 0.6, 0.55))
	_b(n, Vector3(l, 0.12, 0.96), Vector3(0, 0.06, 0), _pt(Color(0.28, 0.28, 0.28)))
	_b(n, Vector3(l, h, 0.04), Vector3(0, h / 2, 0), fm)
	for ex: float in [-1.0, 1.0]:
		_b(n, Vector3(0.04, h, 0.96), Vector3(ex * (l / 2 - 0.02), h / 2, 0), fm)
	var levels: Array[float] = [0.12, 0.56, 1.0]
	for sd: float in [-1.0, 1.0]:
		for i in levels.size():
			var y := levels[i]
			if i > 0:
				_b(n, Vector3(l - 0.06, 0.025, 0.44), Vector3(0, y, sd * 0.25), fm)
			_goods(n, -l / 2 + 0.05, l / 2 - 0.05, y + 0.012, sd * 0.25, 0.36, 0.34, loot, pal)
	_b(n, Vector3(l, 0.03, 0.2), Vector3(0, h, 0), fm)
	_col(n, Vector3(l, h, 0.96), Vector3(0, h / 2, 0))


static func _open_box(n: Node3D) -> void:
	var cm := _cd()
	var sx := _r.randf_range(0.4, 0.55)
	var sz := _r.randf_range(0.32, 0.42)
	var sy := _r.randf_range(0.28, 0.4)
	var yaw := _r.randf_range(0, 360)
	var bx := Node3D.new()
	bx.rotation_degrees.y = yaw
	n.add_child(bx)
	_b(bx, Vector3(sx, sy, sz), Vector3(0, sy / 2, 0), cm)
	_b(bx, Vector3(sx - 0.02, 0.01, sz / 2), Vector3(0, sy + 0.07, sz / 2 + 0.07), cm, Vector3(55, 0, 0))
	_b(bx, Vector3(sx - 0.02, 0.01, sz / 2), Vector3(0, sy + 0.05, -sz / 2 - 0.09), cm, Vector3(-70, 0, 0))
	_b(bx, Vector3(sx * 0.7, 0.06, sz * 0.6), Vector3(0, sy + 0.01, 0), _fb(_pick(BEDDING)), Vector3(0, 0, 8))


static func _papers(cx: float, cz: float, count: int, spread := 0.6) -> void:
	for i in count:
		_b(_root, Vector3(0.21, 0.004, 0.29), Vector3(cx + _r.randf_range(-spread, spread), FLOOR + 0.003 + i * 0.0015, cz + _r.randf_range(-spread, spread)), _pp(), Vector3(0, _r.randf_range(0, 360), 0))


## Disorder: open boxes, scattered papers, fallen things.
static func _mess(boxes: int, papers: int) -> void:
	for i in boxes:
		var n := _rand_spot(Vector2(0.65, 0.65))
		if n:
			_open_box(n)
	for i in papers:
		var x := _r.randf_range(_in.position.x + 0.5, _in.end.x - 0.5)
		var z := _r.randf_range(_in.position.y + 0.5, _in.end.y - 0.5)
		_papers(x, z, _r.randi_range(2, 5))


## Spilled products on the floor in front of shop shelving.
static func _spill(count: int, pal: Array) -> void:
	for i in count:
		var x := _r.randf_range(_in.position.x + 0.3, _in.end.x - 0.3)
		var z := _r.randf_range(_in.position.y + 0.3, _in.end.y - 0.3)
		var c: Color = _pick(pal)
		var s := Vector3(_r.randf_range(0.12, 0.3), _r.randf_range(0.08, 0.2), _r.randf_range(0.1, 0.2))
		_b(_root, s, Vector3(x, FLOOR + s.y / 2, z), _gd(c), Vector3(0, _r.randf_range(0, 360), 0))


static func _frames(_w_hint: float) -> void:
	# pictures on the walls, kept clear of windows
	var hx := _in.size.x / 2 + 0.13
	var hz := _in.size.y / 2 + 0.13
	var spots: Array[Vector4] = []
	for i in 4:
		var side := _r.randi() % 3
		var a := _r.randf_range(-0.8, 0.8)
		match side:
			0:
				spots.append(Vector4(a * (hx - 0.6), -hz, 0.0, 0))
			1:
				spots.append(Vector4(hx, a * (hz - 0.6), -90.0, 1))
			_:
				spots.append(Vector4(-hx, a * (hz - 0.6), 90.0, 3))
	for sp in spots:
		var probe := Rect2(sp.x - 0.4, sp.y - 0.4, 0.8, 0.8)
		var bad := false
		for wr in _wins:
			if wr.intersects(probe):
				bad = true
		if bad:
			continue
		var fw := _r.randf_range(0.35, 0.7)
		var fh := _r.randf_range(0.3, 0.55)
		var y := FLOOR + _r.randf_range(1.45, 1.75)
		var c: Color = _pick(BEDDING)
		var f := Node3D.new()
		f.position = Vector3(sp.x, y, sp.y)
		f.rotation_degrees.y = sp.z
		_root.add_child(f)
		_b(f, Vector3(fw, fh, 0.03), Vector3(0, 0, 0.015), _wd(Color(0.25, 0.18, 0.12)))
		_b(f, Vector3(fw - 0.08, fh - 0.08, 0.01), Vector3(0, 0, 0.032), _pt(c.darkened(0.2)))
		if _r.randf() < 0.3:
			_b(f, Vector3(fw, fh, 0.03), Vector3(0, -y + FLOOR + 0.02, 0.4), _wd(Color(0.25, 0.18, 0.12)), Vector3(-88, 0, 12))


# ====================================================================== homes

static func _home(_kit: bool) -> void:
	var s := _flip()
	var hx := _in.size.x / 2
	var zb := _in.position.y
	var zf := _in.end.y
	var cab: Color = _pick(CAB)
	var top: Color = _pick(TOPS)
	var wood: Color = _pick(WOODS)
	var fab: Color = _pick(FABRIC)
	var bedc: Color = _pick(BEDDING)
	_kitchen(s, cab, top)
	# bed against the back wall on the other side
	var bw := 1.5 if _r.randf() < 0.75 else 1.0
	for off: float in [0.55, 0.1, 1.0, 1.6]:
		var bed := _wall(0, -s * (hx - off - bw / 2), Vector2(bw, 2.05), 0.6)
		if bed:
			_bed(bed, bw, wood, bedc)
			for sd: float in [-1.0, 1.0]:
				var ns := _place(bed.position.x + sd * (bw / 2 + 0.26), zb + 0.21, 0.0, Vector2(0.46, 0.42))
				if ns:
					_nightstand(ns, wood)
			break
	# dining table near the kitchen
	for c: Vector2 in [Vector2(s * (hx - 1.3), zb + 2.55), Vector2(s * (hx - 1.1), zb + 3.0), Vector2(s * 2.3, 0.6), Vector2(s * (hx - 1.0), zb + 3.5)]:
		var n := _place(c.x, c.y, 0.0, Vector2(1.5, 2.0), 0.0, false, 0.2)
		if n:
			_dining(n, wood)
			break
	_living(-s, fab, wood)
	# closet, dresser, shelving
	var wsd := _side_of(-s)
	var osd := _side_of(s)
	var wr := _wall_scan(wsd, zb + 2.7, zf - 0.8, Vector2(1.2, 0.62), 0.7, true)
	if wr == null:
		wr = _wall_scan(osd, zf - 0.8, zb + 1.0, Vector2(1.2, 0.62), 0.7, true)
	if wr:
		_wardrobe(wr, wood if _r.randf() < 0.6 else cab)
	var dr := _wall_scan(wsd, zb + 2.3, zf - 0.8, Vector2(1.1, 0.5), 0.6)
	if dr == null:
		dr = _wall_scan(0, 0.0, -s * (hx - 0.6), Vector2(1.1, 0.5), 0.6)
	if dr:
		_dresser(dr, wood)
	var bk := _wall_scan(osd, zf - 0.6, zb + 1.2, Vector2(0.9, 0.34), 0.6, true)
	if bk:
		_bookcase(bk, wood)
	var sb := _wall_scan(osd, zf - 0.8, zb + 1.2, Vector2(1.4, 0.45), 0.6)
	if sb:
		_sideboard(sb, wood if _r.randf() < 0.5 else cab)
	# radiators under the side windows
	for sd: int in [1, 3]:
		var rd := _wall(sd, 0.0, Vector2(0.9, 0.16))
		if rd:
			_radiator(rd)
	# coat rack and a floor lamp
	var cr := _place(s * 1.75, zf - 0.25, 0.0, Vector2(0.4, 0.4))
	if cr:
		_coat_rack(cr)
	var lp := _rand_spot(Vector2(0.4, 0.4))
	if lp:
		_floor_lamp(lp, _r.randf() < 0.35)
	_frames(hx)
	_mess(_r.randi_range(1, 3), _r.randi_range(2, 4))


static func _kitchen(s: float, cab: Color, top: Color) -> void:
	var hx := _in.size.x / 2
	var mods: Array[String] = ["fridge", "base", "stove", "base", "sink", "drawers"]
	if _r.randf() < 0.5:
		mods = ["fridge", "sink", "base", "drawers", "stove", "base"]
	if _r.randf() < 0.4:
		mods.insert(3, "dish")
	var widths := {"fridge": 0.82, "stove": 0.76, "sink": 0.9, "drawers": 0.5, "dish": 0.6, "base": 0.6}
	var acc := 0.0
	var fridge_later := false
	for m in mods:
		var mw: float = widths[m]
		var d := 0.72 if m == "fridge" else 0.62
		var n := _wall(0, s * (hx - acc - mw / 2), Vector2(mw, d), 0.9, m == "fridge")
		if n == null:
			if m == "fridge":
				fridge_later = true
				continue
			break
		acc += mw
		var rc := _foot(n.position.x, n.position.z, 0.0, Vector2(mw, d))
		var uppers := true
		for wr in _wins:
			if wr.intersects(rc):
				uppers = false
		_kmod(n, m, mw, cab, top, uppers)
	if fridge_later:
		var f := _wall(0, s * (hx - acc - 0.41), Vector2(0.82, 0.72), 0.9, true)
		if f == null:
			f = _wall_scan(_side_of(s), _in.position.y + 1.2, 0.0, Vector2(0.82, 0.72), 0.9, true)
		if f:
			_kmod(f, "fridge", 0.82, cab, top, false)


static func _kmod(n: Node3D, m: String, mw: float, cab: Color, top: Color, uppers: bool) -> void:
	var cm := _pt(cab)
	if m == "fridge":
		var em := _en(Color(0.72, 0.7, 0.63) if _r.randf() < 0.7 else Color(0.55, 0.56, 0.54))
		_b(n, Vector3(mw - 0.02, 1.8, 0.68), Vector3(0, 0.9, -0.02), em)
		_b(n, Vector3(mw - 0.04, 0.015, 0.02), Vector3(0, 1.22, 0.33), _bk())
		var hm := _st(Color(0.6, 0.6, 0.58))
		_b(n, Vector3(0.03, 0.3, 0.04), Vector3(mw / 2 - 0.08, 1.42, 0.35), hm)
		_b(n, Vector3(0.03, 0.5, 0.04), Vector3(mw / 2 - 0.08, 0.85, 0.35), hm)
		for i in _r.randi_range(1, 4):
			var c: Color = _pick(BEDDING)
			_b(n, Vector3(0.1, 0.14, 0.005), Vector3(_r.randf_range(-0.25, 0.15), _r.randf_range(1.3, 1.7), 0.343), _pt(c), Vector3(0, 0, _r.randf_range(-12, 12)))
		_col(n, Vector3(mw, 1.8, 0.7), Vector3(0, 0.9, 0))
		return
	if m == "stove":
		var em2 := _en(Color(0.7, 0.68, 0.62))
		_b(n, Vector3(mw - 0.02, 0.9, 0.62), Vector3(0, 0.45, 0), em2)
		_b(n, Vector3(mw - 0.2, 0.32, 0.01), Vector3(0, 0.42, 0.31), _bk())
		_b(n, Vector3(mw - 0.2, 0.03, 0.04), Vector3(0, 0.66, 0.33), _st())
		_b(n, Vector3(mw - 0.04, 0.012, 0.58), Vector3(0, 0.906, 0), _bk())
		for bx: float in [-0.18, 0.18]:
			for bz: float in [-0.13, 0.13]:
				_cy(n, 0.085, 0.085, 0.02, Vector3(bx, 0.92, bz), _st(Color(0.25, 0.25, 0.25)))
		_b(n, Vector3(mw - 0.02, 0.14, 0.06), Vector3(0, 0.98, -0.28), em2)
		if _r.randf() < 0.5:
			_cy(n, 0.13, 0.12, 0.16, Vector3(0.18, 1.01, 0.13), _st(Color(0.4, 0.4, 0.4)))
		if uppers:
			_b(n, Vector3(mw, 0.35, 0.5), Vector3(0, 1.75, -0.06), _st(Color(0.55, 0.55, 0.52)))
		_col(n, Vector3(mw, 0.9, 0.62), Vector3(0, 0.45, 0))
		return
	# base cabinet run
	_counter(n, mw, 0.62, 0.9, cab, top, false)
	match m:
		"drawers":
			_doors(n, mw - 0.02, 0.12, 0.74, 0.3, 3, cm, true)
		"dish":
			_b(n, Vector3(mw - 0.03, 0.72, 0.02), Vector3(0, 0.48, 0.31), _en(Color(0.62, 0.62, 0.6)))
			_b(n, Vector3(mw - 0.12, 0.03, 0.04), Vector3(0, 0.78, 0.33), _st())
		_:
			_b(n, Vector3(mw - 0.04, 0.14, 0.02), Vector3(0, 0.77, 0.31), cm)
			_doors(n, mw - 0.02, 0.12, 0.6, 0.3, 2 if mw > 0.55 else 1, cm)
	if m == "sink":
		var sm := _st(Color(0.62, 0.62, 0.6))
		_b(n, Vector3(0.62, 0.01, 0.42), Vector3(0, 0.905, 0.02), sm)
		_b(n, Vector3(0.54, 0.012, 0.34), Vector3(0, 0.908, 0.02), _st(Color(0.32, 0.32, 0.32)))
		_cy(n, 0.02, 0.025, 0.28, Vector3(0, 1.04, -0.24), sm)
		_b(n, Vector3(0.03, 0.03, 0.2), Vector3(0, 1.17, -0.15), sm)
		if _r.randf() < 0.6:
			for i in _r.randi_range(2, 4):
				_cy(n, 0.11, 0.11, 0.015, Vector3(_r.randf_range(-0.15, 0.15), 0.92 + i * 0.016, _r.randf_range(-0.05, 0.1)), _en(Color(0.8, 0.78, 0.72)))
	elif _r.randf() < 0.55:
		var it := _r.randi() % 4
		match it:
			0:
				_b(n, Vector3(0.28, 0.18, 0.16), Vector3(_r.randf_range(-0.1, 0.1), 0.99, -0.1), _en(Color(0.6, 0.6, 0.58)))
			1:
				_cy(n, 0.08, 0.09, 0.22, Vector3(_r.randf_range(-0.15, 0.15), 1.01, -0.12), _st(Color(0.55, 0.55, 0.52)))
			2:
				_b(n, Vector3(0.4, 0.02, 0.28), Vector3(0, 0.91, 0.02), _wd(Color(0.5, 0.38, 0.24)), Vector3(0, _r.randf_range(-15, 15), 0))
			_:
				for j in 3:
					_cy(n, 0.05, 0.05, 0.18 - j * 0.03, Vector3(-0.15 + j * 0.13, 0.99 - j * 0.015, -0.2), _gd(_pick(GROCERY)))
	if uppers:
		_b(n, Vector3(mw - 0.01, 0.7, 0.34), Vector3(0, 1.8, -0.14), cm)
		_doors(n, mw - 0.01, 1.45, 0.7, 0.03, 2 if mw > 0.55 else 1, cm)


static func _bed(n: Node3D, bw: float, wood: Color, bedc: Color) -> void:
	var wm := _vn(wood)
	_b(n, Vector3(bw, 0.26, 1.98), Vector3(0, 0.19, 0.03), wm)
	for sx: float in [-1.0, 1.0]:
		_b(n, Vector3(0.06, 0.06, 0.06), Vector3(sx * (bw / 2 - 0.05), 0.03, 0.95), wm)
	_b(n, Vector3(bw + 0.08, 1.0, 0.07), Vector3(0, 0.5, -0.99), wm)
	_b(n, Vector3(bw + 0.08, 0.5, 0.06), Vector3(0, 0.25, 1.0), wm)
	_b(n, Vector3(bw - 0.06, 0.2, 1.9), Vector3(0, 0.42, 0.02), _fb(Color(0.68, 0.66, 0.6)))
	var bm := _fb(bedc)
	var tw := _r.randf_range(-6, 6)
	var bl := Node3D.new()
	bl.position = Vector3(_r.randf_range(-0.08, 0.08), 0, 0.28)
	bl.rotation_degrees.y = tw
	n.add_child(bl)
	_b(bl, Vector3(bw + 0.04, 0.06, 1.35), Vector3(0, 0.54, 0), bm)
	for sx: float in [-1.0, 1.0]:
		_b(bl, Vector3(0.03, 0.26, 1.35), Vector3(sx * (bw / 2 + 0.03), 0.42, 0), bm)
	if _r.randf() < 0.4:
		# blanket half dragged onto the floor
		_b(n, Vector3(bw * 0.7, 0.04, 0.7), Vector3(bw * 0.55, 0.02, 0.6), bm, Vector3(0, _r.randf_range(-30, 30), 0))
	var pc := _fb(Color(0.72, 0.7, 0.64))
	var np := 2 if bw > 1.2 else 1
	for i in np:
		var px := 0.0 if np == 1 else (-0.35 + i * 0.7)
		_b(n, Vector3(0.6, 0.12, 0.36), Vector3(px, 0.58, -0.72), pc, Vector3(_r.randf_range(-6, 6), _r.randf_range(-10, 10), 0))
	_col(n, Vector3(bw, 0.55, 2.0), Vector3(0, 0.275, 0))


static func _nightstand(n: Node3D, wood: Color) -> void:
	var wm := _vn(wood)
	_b(n, Vector3(0.44, 0.52, 0.4), Vector3(0, 0.26, 0), wm)
	_col(n, Vector3(0.44, 0.52, 0.4), Vector3(0, 0.26, 0))
	_b(n, Vector3(0.38, 0.16, 0.02), Vector3(0, 0.4, 0.205), wm)
	_b(n, Vector3(0.08, 0.02, 0.025), Vector3(0, 0.42, 0.22), _st())
	if _r.randf() < 0.75:
		_cy(n, 0.07, 0.08, 0.04, Vector3(0.06, 0.54, -0.04), _en(Color(0.55, 0.5, 0.42)))
		_cy(n, 0.012, 0.012, 0.28, Vector3(0.06, 0.7, -0.04), _st())
		_cy(n, 0.09, 0.15, 0.18, Vector3(0.06, 0.88, -0.04), _fb(Color(0.7, 0.64, 0.5)))
	else:
		_cy(n, 0.07, 0.08, 0.04, Vector3(0.1, 0.18, 0.4), _en(Color(0.55, 0.5, 0.42)), Vector3(90, 0, 30))
	if _r.randf() < 0.5:
		var c: Color = _pick(BOOKS)
		_b(n, Vector3(0.15, 0.03, 0.22), Vector3(-0.1, 0.535, 0.05), _gd(c), Vector3(0, _r.randf_range(-30, 30), 0))


static func _wardrobe(n: Node3D, c: Color) -> void:
	var m := _vn(c) if c in WOODS else _pt(c)
	var w := 1.2
	var d := 0.6
	var h := 2.05
	_b(n, Vector3(w, 0.08, d - 0.04), Vector3(0, 0.04, -0.02), _bk())
	_b(n, Vector3(w, 0.03, d), Vector3(0, 0.095, 0), m)
	_b(n, Vector3(w, 0.03, d), Vector3(0, h, 0), m)
	_b(n, Vector3(w + 0.06, 0.05, d + 0.04), Vector3(0, h + 0.04, 0.01), m)
	_b(n, Vector3(w, h, 0.02), Vector3(0, h / 2, -d / 2 + 0.01), _pt(c.darkened(0.45)))
	for sx: float in [-1.0, 1.0]:
		_b(n, Vector3(0.03, h, d), Vector3(sx * (w / 2 - 0.015), h / 2, 0), m)
	var open := _r.randf() < 0.5
	_b(n, Vector3(w / 2 - 0.02, h - 0.12, 0.025), Vector3(-w / 4, h / 2 + 0.02, d / 2 - 0.01), m)
	_b(n, Vector3(0.02, 0.2, 0.03), Vector3(-0.05, 1.05, d / 2 + 0.01), _st())
	if open:
		var dn := Node3D.new()
		dn.position = Vector3(w / 2, 0, d / 2)
		dn.rotation_degrees.y = -_r.randf_range(70, 110)
		n.add_child(dn)
		_b(dn, Vector3(w / 2 - 0.02, h - 0.12, 0.025), Vector3(-w / 4, h / 2 + 0.02, 0), m)
		_cy(n, 0.012, 0.012, w - 0.06, Vector3(0, 1.8, -0.02), _st(), Vector3(0, 0, 90))
		var x := 0.05
		while x < w / 2 - 0.08:
			var gc: Color = _pick(FABRIC)
			var gl := _r.randf_range(0.6, 1.1)
			_b(n, Vector3(0.05, gl, 0.42), Vector3(x, 1.78 - gl / 2, -0.02), _fb(gc), Vector3(0, _r.randf_range(-8, 8), 0))
			x += _r.randf_range(0.06, 0.12)
		if _r.randf() < 0.6:
			var fc: Color = _pick(FABRIC)
			_sp(n, 0.25, Vector3(0.3, 0.06, d / 2 + 0.35), _fb(fc), Vector3(1.4, 0.3, 1.0))
	else:
		_b(n, Vector3(w / 2 - 0.02, h - 0.12, 0.025), Vector3(w / 4, h / 2 + 0.02, d / 2 - 0.01), m)
		_b(n, Vector3(0.02, 0.2, 0.03), Vector3(0.05, 1.05, d / 2 + 0.01), _st())
	_col(n, Vector3(w, h, d), Vector3(0, h / 2, 0))


static func _dresser(n: Node3D, wood: Color) -> void:
	var m := _vn(wood)
	_b(n, Vector3(1.08, 0.78, 0.46), Vector3(0, 0.43, -0.01), m)
	_b(n, Vector3(1.12, 0.03, 0.5), Vector3(0, 0.835, 0), m)
	_b(n, Vector3(1.0, 0.04, 0.42), Vector3(0, 0.02, -0.01), _bk())
	var pulled := _r.randi() % 4
	for i in 3:
		var y := 0.18 + i * 0.22
		var out := 0.18 if i == pulled else 0.0
		_b(n, Vector3(1.0, 0.19, 0.02), Vector3(0, y, 0.23 + out), m)
		if out > 0.0:
			_b(n, Vector3(0.96, 0.15, out), Vector3(0, y - 0.01, 0.22 + out / 2), m)
			var cc: Color = _pick(FABRIC)
			_b(n, Vector3(0.5, 0.05, 0.2), Vector3(0.1, y + 0.08, 0.3), _fb(cc), Vector3(0, 0, 10))
		for hx: float in [-0.28, 0.28]:
			_b(n, Vector3(0.08, 0.02, 0.025), Vector3(hx, y + 0.03, 0.25 + out), _st())
	_b(n, Vector3(0.5, 0.6, 0.03), Vector3(0, 1.15, -0.2), _wd(Color(0.25, 0.18, 0.12)))
	_b(n, Vector3(0.42, 0.52, 0.01), Vector3(0, 1.15, -0.18), _st(Color(0.55, 0.6, 0.62)))
	if _r.randf() < 0.6:
		_b(n, Vector3(0.2, 0.08, 0.12), Vector3(-0.35, 0.89, 0.05), _vn(wood.darkened(0.3)))
	_col(n, Vector3(1.1, 0.85, 0.48), Vector3(0, 0.425, 0))


static func _bookcase(n: Node3D, wood: Color) -> void:
	var m := _vn(wood)
	var h := 1.9
	_b(n, Vector3(0.88, h, 0.02), Vector3(0, h / 2, -0.15), m)
	for sx: float in [-1.0, 1.0]:
		_b(n, Vector3(0.03, h, 0.32), Vector3(sx * 0.425, h / 2, 0), m)
	for i in 5:
		var y := 0.05 + i * 0.44
		_b(n, Vector3(0.82, 0.025, 0.3), Vector3(0, y, 0), m)
		if i < 4:
			_books(n, -0.4, 0.4, y + 0.013, 0.0, 0.28, 0.7 if i > 0 else 0.5)
	if _r.randf() < 0.6:
		# books fallen on the floor
		for i in _r.randi_range(2, 4):
			var c: Color = _pick(BOOKS)
			_b(n, Vector3(0.16, 0.035, 0.23), Vector3(_r.randf_range(-0.4, 0.4), 0.02 + i * 0.03, _r.randf_range(0.35, 0.6)), _gd(c), Vector3(0, _r.randf_range(0, 360), 0))
	_col(n, Vector3(0.9, h, 0.34), Vector3(0, h / 2, 0))


static func _sideboard(n: Node3D, c: Color) -> void:
	var m := _vn(c) if c in WOODS else _pt(c)
	_b(n, Vector3(1.38, 0.72, 0.43), Vector3(0, 0.44, 0), m)
	_b(n, Vector3(1.42, 0.03, 0.46), Vector3(0, 0.815, 0), m)
	for sx: float in [-0.6, 0.6]:
		_b(n, Vector3(0.05, 0.08, 0.05), Vector3(sx, 0.04, 0.12), m)
	_doors(n, 1.36, 0.1, 0.68, 0.21, 3, m)
	for i in _r.randi_range(1, 3):
		_cy(n, 0.05, 0.06, 0.2, Vector3(_r.randf_range(-0.55, 0.55), 0.93, _r.randf_range(-0.1, 0.1)), _en(Color(0.62, 0.6, 0.55)))
	if _r.randf() < 0.5:
		_cy(n, 0.12, 0.12, 0.02, Vector3(0.2, 0.84, 0.0), _en(Color(0.75, 0.73, 0.68)))
	_col(n, Vector3(1.4, 0.83, 0.45), Vector3(0, 0.415, 0))


static func _dining(n: Node3D, wood: Color) -> void:
	var wm := _vn(wood)
	_table(n, 1.4, 0.85, 0.75, wm)
	_col(n, Vector3(1.4, 0.75, 0.85), Vector3(0, 0.375, 0))
	var tipped := _r.randi() % 6
	var k := 0
	for sz: float in [-1.0, 1.0]:
		for sx: float in [-0.33, 0.33]:
			var yaw := 0.0 if sz < 0 else 180.0
			if k == tipped:
				_chair(n, Vector3(sx + _r.randf_range(-0.2, 0.2), 0, sz * 0.95), yaw + _r.randf_range(-30, 30), wood, true)
			else:
				_chair(n, Vector3(sx + _r.randf_range(-0.04, 0.04), 0, sz * (0.62 + _r.randf_range(0.0, 0.12))), yaw + _r.randf_range(-8, 8), wood)
			k += 1
	# things left on the table
	if _r.randf() < 0.7:
		_cy(n, 0.12, 0.12, 0.02, Vector3(-0.3, 0.76, 0.15), _en(Color(0.78, 0.76, 0.7)))
		_cy(n, 0.04, 0.035, 0.1, Vector3(0.1, 0.8, -0.1), _en(Color(0.6, 0.62, 0.6)))
	if _r.randf() < 0.5:
		_b(n, Vector3(0.6, 0.004, 0.4), Vector3(0.2, 0.752, 0.0), _fb(Color(0.65, 0.6, 0.5)), Vector3(0, _r.randf_range(-20, 20), 0))


static func _living(ws: float, fab: Color, wood: Color) -> void:
	var hx := _in.size.x / 2
	var zf := _in.end.y
	var wall := _side_of(ws)
	var to_wall := 90.0 * ws
	var a_first := _r.randf() < 0.5
	for attempt in 2:
		var use_a := (attempt == 0) == a_first
		if use_a:
			# TV on the side wall, couch facing it across a coffee table
			for zc: float in [zf - 2.0, zf - 2.5, zf - 3.0, 0.0, -0.5]:
				var cx := ws * (hx - 2.4)
				if not _free(_foot(cx, zc, to_wall, Vector2(2.0, 0.92)), false):
					continue
				var tv_w := 2.2
				var tv := _wall(wall, zc, Vector2(tv_w, 0.45), 0.0, true)
				if tv:
					_wall_unit(tv, wood)
				else:
					tv = _wall(wall, zc, Vector2(1.4, 0.45))
					if tv == null:
						continue
					_tv_stand(tv, wood)
				var couch := _place(cx, zc, to_wall, Vector2(2.0, 0.92))
				if couch:
					_couch(couch, 2.0, fab)
				_rug(Vector3(ws * (hx - 1.4), 0, zc), to_wall)
				var ct := _place(ws * (hx - 1.35), zc, to_wall, Vector2(1.0, 0.5))
				if ct:
					_coffee_table(ct, wood)
				for dz: float in [1.5, -1.5]:
					var ac := _place(ws * (hx - 1.6), zc + dz, 180.0 if dz > 0 else 0.0, Vector2(0.95, 0.9))
					if ac:
						var acc_c: Color = _pick(FABRIC)
						_couch(ac, 0.95, fab if _r.randf() < 0.5 else acc_c)
						break
				return
		else:
			# couch along the front wall facing back into the room, TV opposite
			for off: float in [1.15, 1.6, 2.1]:
				var cx2 := ws * (hx - off)
				var couch2 := _place(cx2, zf - 0.46, 180.0, Vector2(2.0, 0.92))
				if couch2 == null:
					continue
				_couch(couch2, 2.0, fab)
				_rug(Vector3(cx2, 0, zf - 1.4), 0.0)
				var ct2 := _place(cx2, zf - 1.35, 0.0, Vector2(1.0, 0.5))
				if ct2:
					_coffee_table(ct2, wood)
				var tv2 := _place(cx2, zf - 2.35, 0.0, Vector2(1.4, 0.45))
				if tv2:
					_tv_stand(tv2, wood)
				var ac2 := _place(ws * (hx - 0.5), zf - 1.5, -to_wall, Vector2(0.95, 0.9))
				if ac2:
					var afc: Color = _pick(FABRIC)
					_couch(ac2, 0.95, afc)
				return
	# fallback: couch against the side wall
	var c3 := _wall_scan(wall, zf - 1.3, _in.position.y + 2.8, Vector2(2.0, 0.92), 1.0)
	if c3:
		_couch(c3, 2.0, fab)


static func _rug(pos: Vector3, yaw: float) -> void:
	var c: Color = _pick(FABRIC)
	var rg := Node3D.new()
	rg.position = Vector3(pos.x, FLOOR, pos.z)
	rg.rotation_degrees.y = yaw + _r.randf_range(-6, 6)
	_root.add_child(rg)
	_b(rg, Vector3(2.4, 0.012, 1.7), Vector3(0, 0.006, 0), _fb(c.lightened(0.1)))
	_b(rg, Vector3(2.0, 0.004, 1.3), Vector3(0, 0.013, 0), _fb(c.darkened(0.25)))


static func _couch(n: Node3D, l: float, c: Color) -> void:
	var m := _fb(c)
	var dk := _fb(c.darkened(0.2))
	_b(n, Vector3(l, 0.28, 0.86), Vector3(0, 0.2, 0), dk)
	for sx: float in [-1.0, 1.0]:
		_b(n, Vector3(0.05, 0.06, 0.05), Vector3(sx * (l / 2 - 0.08), 0.03, 0.35), _wd(Color(0.2, 0.14, 0.1)))
	var nc := maxi(1, int(round((l - 0.4) / 0.6)))
	var cw := (l - 0.4) / nc
	for i in nc:
		var x := -l / 2 + 0.2 + cw * (i + 0.5)
		_b(n, Vector3(cw - 0.02, 0.13, 0.62), Vector3(x, 0.405, 0.1), m, Vector3(_r.randf_range(-2, 2), 0, 0))
		_b(n, Vector3(cw - 0.03, 0.38, 0.14), Vector3(x, 0.66, -0.22), m, Vector3(-10, _r.randf_range(-3, 3), 0))
	_b(n, Vector3(l, 0.5, 0.2), Vector3(0, 0.58, -0.33), dk)
	for sx: float in [-1.0, 1.0]:
		_b(n, Vector3(0.2, 0.32, 0.86), Vector3(sx * (l / 2 - 0.1), 0.5, 0), m)
	if l > 1.2 and _r.randf() < 0.7:
		var pc: Color = _pick(BEDDING)
		_b(n, Vector3(0.38, 0.32, 0.12), Vector3(-l / 2 + 0.42, 0.6, -0.1), _fb(pc), Vector3(-15, 25, 8))
	_col(n, Vector3(l, 0.8, 0.86), Vector3(0, 0.4, 0))


static func _coffee_table(n: Node3D, wood: Color) -> void:
	var m := _vn(wood)
	_table(n, 1.0, 0.5, 0.42, m)
	_col(n, Vector3(1.0, 0.42, 0.5), Vector3(0, 0.21, 0))
	_b(n, Vector3(0.9, 0.02, 0.4), Vector3(0, 0.1, 0), m)
	if _r.randf() < 0.7:
		var c: Color = _pick(BOOKS)
		_b(n, Vector3(0.22, 0.01, 0.3), Vector3(0.2, 0.43, 0), _gd(c), Vector3(0, _r.randf_range(-30, 30), 0))
		_cy(n, 0.04, 0.035, 0.09, Vector3(-0.25, 0.465, 0.08), _en(Color(0.65, 0.6, 0.5)))


static func _tv(n: Node3D, pos: Vector3) -> void:
	if _r.randf() < 0.55:
		# flat screen
		_b(n, Vector3(0.3, 0.02, 0.2), pos + Vector3(0, 0.01, 0), _bk())
		_b(n, Vector3(0.05, 0.12, 0.04), pos + Vector3(0, 0.07, -0.02), _bk())
		_b(n, Vector3(1.0, 0.6, 0.05), pos + Vector3(0, 0.43, -0.02), _bk())
		_b(n, Vector3(0.94, 0.54, 0.005), pos + Vector3(0, 0.43, 0.006), _pm("screen", Color(0.09, 0.1, 0.11), {"roughness_base": 0.15, "grime": 0.5}))
	else:
		# old tube set
		_b(n, Vector3(0.62, 0.5, 0.45), pos + Vector3(0, 0.25, -0.02), _pt(Color(0.25, 0.23, 0.21)))
		_b(n, Vector3(0.48, 0.36, 0.01), pos + Vector3(0, 0.27, 0.21), _pm("screen", Color(0.09, 0.1, 0.11), {"roughness_base": 0.15, "grime": 0.5}))


static func _tv_stand(n: Node3D, wood: Color) -> void:
	var m := _vn(wood)
	_b(n, Vector3(1.38, 0.48, 0.43), Vector3(0, 0.26, 0), m)
	_b(n, Vector3(1.4, 0.03, 0.45), Vector3(0, 0.5, 0), m)
	_b(n, Vector3(0.5, 0.16, 0.02), Vector3(0, 0.3, 0.216), _bk())
	_b(n, Vector3(0.42, 0.08, 0.3), Vector3(0, 0.3, 0.0), _bk())
	_tv(n, Vector3(0, 0.515, -0.03))
	_col(n, Vector3(1.4, 0.5, 0.45), Vector3(0, 0.25, 0))


static func _wall_unit(n: Node3D, wood: Color) -> void:
	var m := _vn(wood)
	var w := 2.2
	_b(n, Vector3(w, 0.52, 0.45), Vector3(0, 0.27, 0), m)
	_b(n, Vector3(w, 0.03, 0.45), Vector3(0, 0.53, 0), m)
	_doors(n, w - 0.02, 0.06, 0.44, 0.225, 4, m)
	for sx: float in [-1.0, 1.0]:
		var tx := sx * (w / 2 - 0.27)
		_b(n, Vector3(0.54, 1.38, 0.02), Vector3(tx, 1.23, -0.19), m)
		_b(n, Vector3(0.03, 1.38, 0.38), Vector3(tx - 0.255, 1.23, -0.02), m)
		_b(n, Vector3(0.03, 1.38, 0.38), Vector3(tx + 0.255, 1.23, -0.02), m)
		for i in 3:
			var y := 0.55 + 0.45 * (i + 1)
			_b(n, Vector3(0.5, 0.025, 0.36), Vector3(tx, y, -0.02), m)
		for i in 3:
			var y2 := 0.545 + 0.45 * i
			if _r.randf() < 0.7:
				_books(n, tx - 0.24, tx + 0.24, y2 + 0.013, -0.04, 0.3, 0.7)
			elif _r.randf() < 0.5:
				_cy(n, 0.07, 0.05, 0.22, Vector3(tx, y2 + 0.12, -0.04), _en(Color(0.5, 0.45, 0.38)))
	_b(n, Vector3(w, 0.2, 0.4), Vector3(0, 2.0, -0.025), m)
	_tv(n, Vector3(0, 0.545, -0.05))
	_col(n, Vector3(w, 2.1, 0.45), Vector3(0, 1.05, 0))


static func _radiator(n: Node3D) -> void:
	var m := _en(Color(0.66, 0.64, 0.58))
	for i in 9:
		_b(n, Vector3(0.06, 0.55, 0.1), Vector3(-0.38 + i * 0.095, 0.38, 0), m)
	_b(n, Vector3(0.86, 0.04, 0.06), Vector3(0, 0.12, 0), m)
	_cy(n, 0.015, 0.015, 0.12, Vector3(0.42, 0.06, 0), _st())


static func _coat_rack(n: Node3D) -> void:
	var m := _wd(Color(0.28, 0.2, 0.13))
	_cy(n, 0.025, 0.03, 1.75, Vector3(0, 0.875, 0), m)
	_cy(n, 0.18, 0.2, 0.04, Vector3(0, 0.02, 0), m)
	for i in 3:
		var a := i * 120.0
		_b(n, Vector3(0.2, 0.025, 0.025), Vector3(cos(deg_to_rad(a)) * 0.09, 1.68, sin(deg_to_rad(a)) * 0.09), m, Vector3(0, -a, 25))
	if _r.randf() < 0.7:
		var c: Color = _pick(FABRIC)
		_b(n, Vector3(0.4, 0.8, 0.12), Vector3(0.12, 1.25, 0.05), _fb(c), Vector3(0, 30, -8))


static func _floor_lamp(n: Node3D, fallen: bool) -> void:
	var holder := Node3D.new()
	if fallen:
		holder.position.y = 0.08
		holder.rotation_degrees = Vector3(0, _r.randf_range(0, 360), 85)
	n.add_child(holder)
	_cy(holder, 0.15, 0.16, 0.03, Vector3(0, 0.015, 0), _st(Color(0.3, 0.28, 0.25)))
	_cy(holder, 0.014, 0.014, 1.45, Vector3(0, 0.75, 0), _st(Color(0.3, 0.28, 0.25)))
	_cy(holder, 0.12, 0.2, 0.26, Vector3(0, 1.55, 0), _fb(Color(0.72, 0.66, 0.52)))


# ====================================================================== shops

static func _shop_rows(z0: float, z1: float, pal: Array, loot: float, side_clear := 1.6, h := 1.4) -> void:
	var hx := _in.size.x / 2
	var l := z1 - z0
	if l < 1.2:
		return
	var x := 2.2
	while x + 0.5 <= hx - side_clear:
		for sx: float in [-1.0, 1.0]:
			if l > 4.6:
				var l1 := (l - 1.2) / 2
				for k in 2:
					var zc := z0 + l1 / 2 + k * (l1 + 1.2)
					var n := _place(sx * x, zc, 90.0, Vector2(l1, 0.96))
					if n:
						_gondola(n, l1, pal, loot, h)
			else:
				var n2 := _place(sx * x, (z0 + z1) / 2, 90.0, Vector2(l, 0.96))
				if n2:
					_gondola(n2, l, pal, loot, h)
		x += 2.4


static func _register(n: Node3D, pos: Vector3) -> void:
	_b(n, Vector3(0.36, 0.12, 0.34), pos + Vector3(0, 0.06, 0), _pt(Color(0.3, 0.3, 0.3)))
	_b(n, Vector3(0.3, 0.04, 0.14), pos + Vector3(0, 0.13, 0.06), _pt(Color(0.5, 0.48, 0.44)), Vector3(15, 0, 0))
	_b(n, Vector3(0.26, 0.16, 0.04), pos + Vector3(0, 0.22, -0.12), _bk(), Vector3(-15, 0, 0))
	if _r.randf() < 0.5:
		# the drawer hangs open
		_b(n, Vector3(0.32, 0.06, 0.2), pos + Vector3(0, 0.0, 0.26), _pt(Color(0.3, 0.3, 0.3)))


static func _checkout(n: Node3D, l: float) -> void:
	_counter(n, l, 0.7, 0.92, Color(0.5, 0.45, 0.36), Color(0.3, 0.29, 0.28), true)
	_b(n, Vector3(l * 0.55, 0.02, 0.42), Vector3(-l * 0.18, 0.93, 0.05), _bk())
	_register(n, Vector3(l / 2 - 0.3, 0.92, -0.05))
	_wall_shelf_small(n, Vector3(-l / 2 - 0.0, 0, 0.0))


static func _wall_shelf_small(n: Node3D, pos: Vector3) -> void:
	# a little impulse rack at the end of a counter
	var fm := _st(Color(0.55, 0.54, 0.5))
	_b(n, Vector3(0.05, 1.3, 0.05), pos + Vector3(-0.04, 0.65, 0.3), fm)
	for i in 3:
		_b(n, Vector3(0.05, 0.02, 0.3), pos + Vector3(-0.04, 0.5 + i * 0.3, 0.15), fm)
		_goods(n, pos.x - 0.07, pos.x - 0.01, pos.y + 0.51 + i * 0.3, pos.z + 0.15, 0.25, 0.14, 0.3, GROCERY, 0.06, 0.06)


static func _cooler(n: Node3D, l: float, label: String) -> void:
	var em := _en(Color(0.68, 0.68, 0.64))
	var h := 2.0
	_b(n, Vector3(l, h, 0.05), Vector3(0, h / 2, -0.37), _en(Color(0.8, 0.8, 0.78)))
	_b(n, Vector3(l, 0.3, 0.8), Vector3(0, 0.15, 0), em)
	_b(n, Vector3(l, 0.26, 0.8), Vector3(0, h - 0.13, 0), em)
	for sx: float in [-1.0, 1.0]:
		_b(n, Vector3(0.05, h, 0.8), Vector3(sx * (l / 2 - 0.025), h / 2, 0), em)
	var levels: Array[float] = [0.3, 0.66, 1.02, 1.38]
	for i in levels.size():
		var y := levels[i]
		if i > 0:
			_b(n, Vector3(l - 0.1, 0.02, 0.62), Vector3(0, y, -0.04), _st(Color(0.6, 0.6, 0.58)))
		_goods(n, -l / 2 + 0.06, l / 2 - 0.06, y + 0.01, -0.06, 0.5, 0.3, 0.45, DRINKS, 0.12, 0.35)
	_b(n, Vector3(l - 0.1, 1.44, 0.015), Vector3(0, 1.02, 0.39), _gl())
	var nd := maxi(1, int(round(l / 0.8)))
	for i in nd + 1:
		_b(n, Vector3(0.05, 1.44, 0.05), Vector3(-l / 2 + 0.05 + (l - 0.1) * i / nd, 1.02, 0.39), _st(Color(0.5, 0.5, 0.48)))
	_b(n, Vector3(l - 0.1, 0.12, 0.02), Vector3(0, h - 0.13, 0.41), _pm("sign", Color(0.55, 0.15, 0.12), {"grime": 0.5}))
	if label != "":
		var lb := Props.label3d(n, label, Vector3(0, h - 0.13, 0.43), 28, Color(0.85, 0.82, 0.72))
		lb.outline_size = 0
	_col(n, Vector3(l, h, 0.8), Vector3(0, h / 2, 0))


static func _grocery() -> void:
	var s := _flip()
	var hx := _in.size.x / 2
	var zb := _in.position.y
	var zf := _in.end.y
	var labels: Array[String] = ["DAIRY", "DRINKS", "FROZEN", "DELI", "BEER"]
	var li := [0]
	_wall_run(0, -hx, hx, 2.4, 0.8, true, func(n: Node3D, l: float) -> void:
		_cooler(n, l, labels[li[0] % labels.size()])
		li[0] += 1, 0.9)
	for sd: int in [1, 3]:
		_wall_run(sd, zb + 0.85, zf - 0.6, 2.0, 0.45, true, func(n: Node3D, l: float) -> void:
			_wall_shelf(n, l, GROCERY, 0.35), 0.0)
	_shop_rows(zb + 0.8 + 1.3, zf - 2.8, GROCERY, 0.3, 1.45)
	var cc := _place(s * 3.0, zf - 1.5, 90.0, Vector2(1.9, 0.7))
	if cc:
		_checkout(cc, 1.9)
	if _in.size.x >= 12.0:
		var cc2 := _place(-s * 3.0, zf - 1.5, 90.0, Vector2(1.9, 0.7))
		if cc2:
			_checkout(cc2, 1.9)
	# hand baskets by the door
	var hb := _place(-s * 1.7, zf - 0.3, 0.0, Vector2(0.5, 0.4))
	if hb:
		for i in 3:
			_b(hb, Vector3(0.45, 0.22, 0.32), Vector3(0, 0.11 + i * 0.05, 0), _pt(Color(0.5, 0.16, 0.12)), Vector3(0, i * 9.0, 0))
	_spill(10, GROCERY)
	_mess(2, 3)


static func _pharmacy() -> void:
	var s := _flip()
	var hx := _in.size.x / 2
	var zb := _in.position.y
	var zf := _in.end.y
	_wall_run(0, -hx, hx, 2.0, 0.45, true, func(n: Node3D, l: float) -> void:
		_wall_shelf(n, l, PHARMA, 0.4, 1.9, 0.45, 5))
	var cz := zb + 0.45 + 1.0 + 0.35
	var cl := _in.size.x - 1.4
	var cn := _place(s * 0.7, cz, 0.0, Vector2(cl, 0.7))
	if cn:
		_counter(cn, cl, 0.7, 1.0, Color(0.62, 0.6, 0.55), Color(0.42, 0.44, 0.42))
		_register(cn, Vector3(s * (cl / 2 - 0.6) * -1.0, 1.0, 0.0))
		for i in 4:
			var c: Color = _pick(PHARMA)
			_b(cn, Vector3(0.16, 0.12, 0.1), Vector3(_r.randf_range(-cl / 2 + 0.3, cl / 2 - 0.3), 1.06, _r.randf_range(-0.2, 0.2)), _gd(c), Vector3(0, _r.randf_range(0, 90), 0))
		_papers(cn.position.x, cn.position.z - 0.6, 4, 0.8)
	var lb := Props.label3d(_root, "PRESCRIPTIONS", Vector3(0, FLOOR + 2.18, zb + 0.02), 40, Color(0.75, 0.8, 0.72))
	lb.outline_size = 2
	for sd: int in [1, 3]:
		_wall_run(sd, cz + 0.6, zf - 0.6, 2.0, 0.45, true, func(n: Node3D, l: float) -> void:
			_wall_shelf(n, l, PHARMA, 0.45), 0.0)
	_shop_rows(cz + 0.35 + 1.3, zf - 2.8, PHARMA, 0.4, 1.6, 1.3)
	var ck := _place(-s * 3.0, zf - 1.4, 90.0, Vector2(1.5, 0.7))
	if ck:
		_checkout(ck, 1.5)
	# waiting chairs along the front wall
	for i in 3:
		var wc := _place(s * (hx - 0.4 - i * 0.55), zf - 0.3, 180.0, Vector2(0.5, 0.5))
		if wc:
			_chair(wc, Vector3.ZERO, 0.0, Color(0.3, 0.32, 0.36), i == 1 and _r.randf() < 0.5)
	_spill(12, PHARMA)
	_mess(1, 4)


static func _lumber_rack(n: Node3D, l: float) -> void:
	var fm := _rust(Color(0.32, 0.36, 0.42))
	var np := maxi(2, int(l / 1.2) + 1)
	for i in np:
		var x := -l / 2 + 0.05 + (l - 0.1) * i / (np - 1)
		_b(n, Vector3(0.08, 2.2, 0.08), Vector3(x, 1.1, -0.28), fm)
		for k in 4:
			_b(n, Vector3(0.05, 0.05, 0.6), Vector3(x, 0.3 + k * 0.5, 0.0), fm)
	var wm := _wd(Color(0.62, 0.5, 0.34))
	for k in 4:
		for j in _r.randi_range(2, 5):
			_b(n, Vector3(l - 0.1, 0.05, 0.14), Vector3(_r.randf_range(-0.05, 0.05), 0.355 + k * 0.5 + j * 0.05, -0.18 + (j % 3) * 0.15), wm)
	# a few boards leaning on the rack
	for j in 2:
		_b(n, Vector3(0.14, 2.2, 0.05), Vector3(-l / 2 + 0.6 + j * 0.25, 1.05, 0.5), wm, Vector3(-12, 0, 0))
	_col(n, Vector3(l, 2.2, 0.7), Vector3(0, 1.1, 0))


static func _pallet_stack(n: Node3D, pal: Array) -> void:
	var wm := _wd(Color(0.55, 0.44, 0.3))
	_b(n, Vector3(1.2, 0.14, 1.0), Vector3(0, 0.07, 0), wm)
	var layers := _r.randi_range(2, 4)
	for k in layers:
		for i in 2:
			for j in 2:
				if k == layers - 1 and _r.randf() < 0.35:
					continue
				var c: Color = _pick(pal)
				if _r.randf() < 0.7:
					c = Color(0.55, 0.42, 0.28)
				_b(n, Vector3(0.56, 0.34, 0.46), Vector3(-0.29 + i * 0.58, 0.31 + k * 0.35, -0.24 + j * 0.48), _gd(c), Vector3(0, _r.randf_range(-4, 4), 0))
	_col(n, Vector3(1.2, 0.14 + layers * 0.35, 1.0), Vector3(0, (0.14 + layers * 0.35) / 2, 0))


static func _ladder(n: Node3D) -> void:
	var m := _st(Color(0.6, 0.55, 0.4))
	var hold := Node3D.new()
	hold.rotation_degrees.x = -14
	hold.position.z = 0.25
	n.add_child(hold)
	for sx: float in [-0.22, 0.22]:
		_b(hold, Vector3(0.05, 2.2, 0.08), Vector3(sx, 1.1, 0), m)
	for i in 7:
		_b(hold, Vector3(0.44, 0.03, 0.06), Vector3(0, 0.25 + i * 0.3, 0), m)


static func _hardware() -> void:
	var s := _flip()
	var hx := _in.size.x / 2
	var zb := _in.position.y
	var zf := _in.end.y
	var lr := _wall(0, s * (hx - 1.6), Vector2(3.2, 0.7), 0.0, true)
	if lr:
		_lumber_rack(lr, 3.2)
	_wall_run(0, -s * hx, s * (hx - 3.2), 2.0, 0.5, true, func(n: Node3D, l: float) -> void:
		_wall_shelf(n, l, HARDWARE, 0.35, 1.9, 0.5, 4))
	for sd: int in [1, 3]:
		_wall_run(sd, zb + 0.9, zf - 0.6, 2.0, 0.5, true, func(n: Node3D, l: float) -> void:
			_wall_shelf(n, l, HARDWARE, 0.4, 1.9, 0.5, 4), 0.0)
	_shop_rows(zb + 0.75 + 1.3, zf - 2.9, HARDWARE, 0.35, 1.7)
	for sx: float in [-1.0, 1.0]:
		var p := _place(sx * 2.5, zf - 1.4, 0.0, Vector2(1.2, 1.0))
		if p:
			_pallet_stack(p, HARDWARE)
	var ck := _place(-s * (hx - 1.9), zf - 1.3, 0.0, Vector2(1.8, 0.7))
	if ck:
		_counter(ck, 1.8, 0.7, 0.95, Color(0.45, 0.35, 0.24), Color(0.36, 0.3, 0.24))
		_register(ck, Vector3(0.4, 0.95, -0.05))
	var ld := _wall_scan(_side_of(-s), zf - 0.8, zb + 2.0, Vector2(0.6, 0.5))
	if ld:
		_ladder(ld)
	# paint cans and a toppled pile
	for i in 6:
		var x := _r.randf_range(-hx + 0.5, hx - 0.5)
		var z := _r.randf_range(zb + 1.0, zf - 0.5)
		var c: Color = _pick(HARDWARE)
		_cy(_root, 0.09, 0.09, 0.2, Vector3(x, FLOOR + 0.09, z), _gd(c), Vector3(90 if _r.randf() < 0.5 else 0, 0, _r.randf_range(0, 360)))
	_spill(8, HARDWARE)
	_mess(2, 3)


static func _glass_counter(n: Node3D, l: float, wood: Color, pal: Array) -> void:
	var m := _vn(wood)
	_b(n, Vector3(l, 0.62, 0.6), Vector3(0, 0.31, 0), m)
	_b(n, Vector3(l, 0.02, 0.6), Vector3(0, 0.63, 0), _fb(Color(0.25, 0.12, 0.12)))
	_b(n, Vector3(l - 0.02, 0.3, 0.58), Vector3(0, 0.79, 0), _gl())
	_b(n, Vector3(l, 0.025, 0.62), Vector3(0, 0.955, 0), _gl())
	var fm := _st(Color(0.6, 0.58, 0.52))
	for sx: float in [-1.0, 1.0]:
		_b(n, Vector3(0.03, 0.33, 0.6), Vector3(sx * (l / 2 - 0.015), 0.79, 0), fm)
	_b(n, Vector3(l, 0.02, 0.02), Vector3(0, 0.95, 0.3), fm)
	var x := -l / 2 + 0.15
	while x < l / 2 - 0.15:
		if _r.randf() < 0.7:
			var c: Color = _pick(pal)
			_b(n, Vector3(0.1, 0.03, 0.08), Vector3(x, 0.655, _r.randf_range(-0.15, 0.15)), _gd(c), Vector3(0, _r.randf_range(0, 90), 0))
		x += _r.randf_range(0.15, 0.35)
	if _r.randf() < 0.4:
		# smashed: shards on the floor in front
		for i in 4:
			_b(n, Vector3(0.12, 0.005, 0.08), Vector3(_r.randf_range(-l / 2, l / 2), 0.01, _r.randf_range(0.4, 0.8)), _st(Color(0.6, 0.66, 0.66)), Vector3(0, _r.randf_range(0, 360), 0))
	_col(n, Vector3(l, 0.97, 0.6), Vector3(0, 0.485, 0))


static func _guitar(n: Node3D, pos: Vector3, c: Color) -> void:
	_sp(n, 0.17, pos + Vector3(0, 0.2, 0), _vn(c), Vector3(1.0, 1.25, 0.3))
	_sp(n, 0.13, pos + Vector3(0, 0.48, 0), _vn(c), Vector3(1.0, 1.0, 0.3))
	_b(n, Vector3(0.05, 0.5, 0.03), pos + Vector3(0, 0.83, 0.01), _wd(Color(0.3, 0.2, 0.12)))
	_b(n, Vector3(0.08, 0.14, 0.03), pos + Vector3(0, 1.13, 0.01), _bk())


static func _pawn() -> void:
	var s := _flip()
	var hx := _in.size.x / 2
	var zb := _in.position.y
	var zf := _in.end.y
	var wood: Color = _pick(WOODS)
	_wall_run(0, -hx, hx, 2.0, 0.45, true, func(n: Node3D, l: float) -> void:
		_wall_shelf(n, l, PAWN, 0.3, 1.9, 0.45, 4))
	var cz := zb + 0.45 + 1.0 + 0.3
	var cl := _in.size.x - 1.6
	var cn := _place(s * 0.8, cz, 0.0, Vector2(cl, 0.6))
	if cn:
		_glass_counter(cn, cl, wood, PAWN + [Color(0.75, 0.62, 0.3), Color(0.7, 0.7, 0.72)])
		_register(cn, Vector3(-s * (cl / 2 - 0.5), 0.97, -0.05))
	var sc := _wall_scan(_side_of(s), cz + 0.9, zf - 1.0, Vector2(2.4, 0.6), 0.0, false)
	if sc:
		_glass_counter(sc, 2.4, wood, PAWN + [Color(0.75, 0.62, 0.3)])
	# guitars and TVs along the other wall
	var gw := _wall_scan(_side_of(-s), cz, zf - 1.0, Vector2(2.4, 0.35), 0.6, true)
	if gw:
		_b(gw, Vector3(2.4, 1.4, 0.03), Vector3(0, 1.3, -0.16), _pt(Color(0.42, 0.38, 0.32)))
		for i in 4:
			var gc: Color = _pick(WOODS + [Color(0.5, 0.12, 0.1), Color(0.15, 0.15, 0.15)])
			if _r.randf() < 0.8:
				_guitar(gw, Vector3(-0.9 + i * 0.6, 0.6, -0.08), gc)
	var tw := _wall_scan(_side_of(-s), zf - 0.8, cz, Vector2(1.4, 0.45))
	if tw:
		_tv_stand(tw, wood)
	for i in 2:
		var sf := _rand_spot(Vector2(0.6, 0.6))
		if sf:
			_b(sf, Vector3(0.55, 0.7, 0.55), Vector3(0, 0.35, 0), _rust(Color(0.22, 0.24, 0.22)))
			_cy(sf, 0.08, 0.08, 0.03, Vector3(0.05, 0.42, 0.28), _st(), Vector3(90, 0, 0))
			_col(sf, Vector3(0.55, 0.7, 0.55), Vector3(0, 0.35, 0))
	_spill(6, PAWN)
	_mess(2, 3)


static func _desk(n: Node3D, wood: Color, chair_c: Color, visitor := false) -> void:
	var m := _vn(wood)
	_b(n, Vector3(1.4, 0.04, 0.7), Vector3(0, 0.73, 0), m)
	_b(n, Vector3(0.42, 0.71, 0.64), Vector3(0.47, 0.355, 0), m)
	_b(n, Vector3(0.03, 0.71, 0.64), Vector3(-0.68, 0.355, 0), m)
	_b(n, Vector3(0.9, 0.4, 0.02), Vector3(-0.2, 0.5, -0.3), m)
	_doors(n, 0.4, 0.04, 0.66, 0.32, 3, m, true)
	# monitor, keyboard, papers (the desk faces +z: the worker sits at -z)
	var mon := _r.randf() < 0.5
	if mon:
		_b(n, Vector3(0.42, 0.36, 0.4), Vector3(-0.15, 0.93, 0.08), _pt(Color(0.6, 0.57, 0.5)))
		_b(n, Vector3(0.34, 0.27, 0.01), Vector3(-0.15, 0.94, -0.125), _pm("screen", Color(0.09, 0.1, 0.11), {"roughness_base": 0.15, "grime": 0.5}))
	else:
		_b(n, Vector3(0.52, 0.32, 0.03), Vector3(-0.15, 0.98, 0.12), _bk())
		_b(n, Vector3(0.06, 0.14, 0.04), Vector3(-0.15, 0.8, 0.15), _bk())
	_b(n, Vector3(0.44, 0.02, 0.15), Vector3(-0.15, 0.76, -0.18), _pt(Color(0.55, 0.53, 0.48)))
	for i in _r.randi_range(1, 4):
		_b(n, Vector3(0.21, 0.004, 0.29), Vector3(_r.randf_range(0.1, 0.5), 0.753 + i * 0.002, _r.randf_range(-0.2, 0.2)), _pp(), Vector3(0, _r.randf_range(-40, 40), 0))
	_office_chair(n, Vector3(-0.1, 0, -0.65), 0.0 + _r.randf_range(-25, 25), chair_c)
	if visitor:
		_chair(n, Vector3(-0.2, 0, 0.7), 180.0 + _r.randf_range(-15, 15), Color(0.3, 0.3, 0.32))
	_col(n, Vector3(1.4, 0.75, 0.7), Vector3(0, 0.375, 0))


static func _office_chair(n: Node3D, pos: Vector3, yaw: float, c: Color) -> void:
	var ch := Node3D.new()
	ch.position = pos
	ch.rotation_degrees.y = yaw
	n.add_child(ch)
	var bm := _bk()
	for i in 5:
		var a := deg_to_rad(i * 72.0)
		_b(ch, Vector3(0.3, 0.03, 0.04), Vector3(cos(a) * 0.15, 0.06, sin(a) * 0.15), bm, Vector3(0, -i * 72.0, 0))
	_cy(ch, 0.025, 0.025, 0.38, Vector3(0, 0.26, 0), _st())
	_b(ch, Vector3(0.48, 0.08, 0.46), Vector3(0, 0.47, 0), _fb(c))
	_b(ch, Vector3(0.44, 0.5, 0.07), Vector3(0, 0.8, 0.24), _fb(c), Vector3(-8, 0, 0))


static func _plant(n: Node3D) -> void:
	_cy(n, 0.22, 0.16, 0.42, Vector3(0, 0.21, 0), _pt(Color(0.42, 0.28, 0.2)))
	_cy(n, 0.2, 0.2, 0.02, Vector3(0, 0.41, 0), _pt(Color(0.18, 0.13, 0.1)))
	var lm := _pm("leafy", Color(0.24, 0.27, 0.15), {"grime": 0.4, "noise_scale": 1.5})
	_cy(n, 0.02, 0.03, 0.5, Vector3(0, 0.65, 0), _wd(Color(0.3, 0.22, 0.14)))
	for i in 5:
		_sp(n, _r.randf_range(0.18, 0.28), Vector3(_r.randf_range(-0.2, 0.2), _r.randf_range(0.8, 1.3), _r.randf_range(-0.2, 0.2)), lm, Vector3(1, 0.8, 1))


static func _filing(n: Node3D) -> void:
	var m := _pt(Color(0.45, 0.46, 0.44))
	_b(n, Vector3(0.48, 1.3, 0.6), Vector3(0, 0.65, 0), m)
	var open := _r.randi() % 5
	for i in 4:
		var out := 0.3 if i == open else 0.0
		_b(n, Vector3(0.42, 0.28, 0.02), Vector3(0, 0.18 + i * 0.32, 0.31 + out), m)
		_b(n, Vector3(0.12, 0.025, 0.03), Vector3(0, 0.25 + i * 0.32, 0.33 + out), _st())
		if out > 0.0:
			_b(n, Vector3(0.4, 0.24, 0.3), Vector3(0, 0.17 + i * 0.32, 0.3 + 0.15 - 0.15), m)
	_col(n, Vector3(0.48, 1.3, 0.6), Vector3(0, 0.65, 0))


static func _bank() -> void:
	var s := _flip()
	var hx := _in.size.x / 2
	var zb := _in.position.y
	var zf := _in.end.y
	var wood: Color = _pick(WOODS)
	# vault door in the back wall
	var vd := _wall(0, 0.0, Vector2(2.0, 0.35), 1.0, true)
	if vd:
		var vm := _st(Color(0.45, 0.45, 0.43))
		_b(vd, Vector3(2.0, 2.2, 0.12), Vector3(0, 1.1, -0.12), _pt(Color(0.3, 0.3, 0.29)))
		_cy(vd, 0.85, 0.85, 0.22, Vector3(0, 1.1, 0.0), vm, Vector3(90, 0, 0), 20)
		_cy(vd, 0.25, 0.25, 0.06, Vector3(0, 1.1, 0.14), _st(Color(0.6, 0.58, 0.52)), Vector3(90, 0, 0), 12)
		for i in 3:
			_b(vd, Vector3(0.7, 0.04, 0.04), Vector3(0, 1.1, 0.18), _st(Color(0.6, 0.58, 0.52)), Vector3(0, 0, i * 60.0))
		_col(vd, Vector3(2.0, 2.2, 0.35), Vector3(0, 1.1, 0))
	for sd: int in [1, 3]:
		for i in 2:
			var fc := _wall_scan(sd, zb + 0.4 + i * 0.5, zb + 1.8, Vector2(0.48, 0.6), 0.6, false)
			if fc:
				_filing(fc)
	# staff desks behind the counter
	for sx: float in [-1.0, 1.0]:
		var dk := _place(sx * (hx * 0.5), zb + 1.35, 0.0, Vector2(1.4, 0.7))
		if dk:
			_desk(dk, wood, Color(0.2, 0.22, 0.26))
	# teller counter with glass partitions
	var cz := zb + 2.6
	var cl := _in.size.x - 1.3
	var cn := _place(s * 0.65, cz, 0.0, Vector2(cl, 0.75))
	if cn:
		_counter(cn, cl, 0.75, 1.1, wood.darkened(0.1), Color(0.55, 0.52, 0.48))
		var nst := maxi(2, int(cl / 1.6))
		var fm := _st(Color(0.55, 0.5, 0.38))
		for i in nst + 1:
			var px := -cl / 2 + cl * i / nst
			_b(cn, Vector3(0.05, 1.0, 0.06), Vector3(px, 1.6, 0.0), fm)
		_b(cn, Vector3(cl, 0.8, 0.015), Vector3(0, 1.62, 0.0), _gl())
		_b(cn, Vector3(cl, 0.05, 0.08), Vector3(0, 2.1, 0.0), fm)
		for i in nst:
			var px2 := -cl / 2 + cl * (i + 0.5) / nst
			_b(cn, Vector3(0.3, 0.02, 0.2), Vector3(px2, 1.11, 0.25), _st(Color(0.55, 0.5, 0.38)))
			if _r.randf() < 0.6:
				_b(cn, Vector3(0.34, 0.28, 0.32), Vector3(px2 + 0.3, 1.26, -0.2), _pt(Color(0.6, 0.57, 0.5)))
		_papers(cn.position.x, cz + 0.8, 5, 1.2)
	# lobby: loan desks, plants, rope line
	for sx: float in [-1.0, 1.0]:
		var ld := _place(sx * (hx - 1.0), cz + 2.4, -90.0 * sx, Vector2(1.4, 2.2))
		if ld:
			var d := Node3D.new()
			ld.add_child(d)
			_desk(d, wood, Color(0.35, 0.2, 0.18), true)
	for sx: float in [-1.0, 1.0]:
		var pl := _place(sx * (hx - 0.35), zf - 0.35, 0.0, Vector2(0.5, 0.5))
		if pl:
			_plant(pl)
	var rp := _place(-s * 0.2, cz + 1.4, 0.0, Vector2(2.4, 0.2))
	if rp:
		for i in 4:
			var px := -1.1 + i * 0.73
			if i == 2 and _r.randf() < 0.6:
				_cy(rp, 0.03, 0.03, 0.95, Vector3(px, 0.08, 0.3), _st(Color(0.6, 0.52, 0.3)), Vector3(90, 30, 0))
				continue
			_cy(rp, 0.13, 0.15, 0.03, Vector3(px, 0.015, 0), _st(Color(0.6, 0.52, 0.3)))
			_cy(rp, 0.025, 0.025, 0.95, Vector3(px, 0.49, 0), _st(Color(0.6, 0.52, 0.3)))
		_b(rp, Vector3(0.73, 0.04, 0.04), Vector3(-0.735, 0.88, 0), _fb(Color(0.45, 0.12, 0.12)))
	var bn := _wall_scan(2, -s * (hx - 1.0), -s * 2.0, Vector2(1.6, 0.45))
	if bn:
		_b(bn, Vector3(1.6, 0.06, 0.42), Vector3(0, 0.45, 0), _vn(wood))
		for sx: float in [-0.7, 0.7]:
			_b(bn, Vector3(0.06, 0.42, 0.4), Vector3(sx, 0.21, 0), _vn(wood))
		_col(bn, Vector3(1.6, 0.48, 0.45), Vector3(0, 0.24, 0))
	_frames(hx)
	_mess(1, 4)


static func _bread_rack(n: Node3D) -> void:
	var fm := _st(Color(0.55, 0.53, 0.5))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_b(n, Vector3(0.03, 1.8, 0.03), Vector3(sx * 0.45, 0.9, sz * 0.22), fm)
	for i in 6:
		var y := 0.2 + i * 0.3
		_b(n, Vector3(0.9, 0.02, 0.46), Vector3(0, y, 0), fm)
		if _r.randf() < 0.5:
			for k in _r.randi_range(1, 4):
				_sp(n, 0.08, Vector3(-0.35 + k * 0.18, y + 0.05, _r.randf_range(-0.1, 0.1)), _pt(Color(0.55, 0.38, 0.2)), Vector3(1.6, 0.7, 1.0))
	_col(n, Vector3(0.95, 1.8, 0.5), Vector3(0, 0.9, 0))


static func _oven(n: Node3D) -> void:
	var m := _st(Color(0.45, 0.44, 0.42))
	_b(n, Vector3(1.4, 1.6, 0.9), Vector3(0, 0.8, 0), m)
	for i in 2:
		_b(n, Vector3(1.2, 0.5, 0.03), Vector3(0, 0.55 + i * 0.6, 0.46), _st(Color(0.35, 0.34, 0.33)))
		_b(n, Vector3(0.8, 0.04, 0.05), Vector3(0, 0.75 + i * 0.6, 0.5), _st(Color(0.6, 0.6, 0.58)))
	_col(n, Vector3(1.4, 1.6, 0.9), Vector3(0, 0.8, 0))


static func _bakery() -> void:
	var s := _flip()
	var hx := _in.size.x / 2
	var zb := _in.position.y
	var zf := _in.end.y
	var ov := _wall(0, s * (hx - 1.0), Vector2(1.4, 0.9), 0.8, true)
	if ov:
		_oven(ov)
	_wall_run(0, -s * hx, s * (hx - 2.2), 1.0, 0.5, true, func(n: Node3D, _l: float) -> void:
		_bread_rack(n))
	var cn := _place(0.0, zb + 2.7, 0.0, Vector2(_in.size.x - 2.0, 0.6))
	if cn:
		_glass_counter(cn, _in.size.x - 2.0, Color(0.45, 0.33, 0.22), [Color(0.55, 0.38, 0.2), Color(0.6, 0.45, 0.25)])
	for sx: float in [-1.0, 1.0]:
		var t := _place(sx * (hx - 1.3), zf - 1.6, 0.0, Vector2(1.6, 1.6))
		if t:
			_cy(t, 0.4, 0.4, 0.04, Vector3(0, 0.74, 0), _vn(Color(0.4, 0.3, 0.2)), Vector3.ZERO, 16)
			_cy(t, 0.04, 0.05, 0.72, Vector3(0, 0.36, 0), _st())
			_chair(t, Vector3(0, 0, -0.62), 0.0, Color(0.4, 0.3, 0.2))
			_chair(t, Vector3(0, 0, 0.62), 180.0, Color(0.4, 0.3, 0.2), _r.randf() < 0.5)
			_col(t, Vector3(0.8, 0.76, 0.8), Vector3(0, 0.38, 0))
	_mess(1, 3)


static func _ruins(kind: String) -> void:
	# burnt out: a few charred, knocked-over pieces among the rubble
	var hx := _in.size.x / 2
	var zb := _in.position.y
	var zf := _in.end.y
	var c := Color(0.3, 0.22, 0.15)
	match kind:
		"home":
			var bd := _wall(0, _flip() * (hx - 1.5), Vector2(1.5, 2.05))
			if bd:
				_b(bd, Vector3(1.5, 0.26, 1.98), Vector3(0, 0.13, 0), _vn(c), Vector3(0, 0, 3))
				_b(bd, Vector3(1.4, 0.15, 1.6), Vector3(0.05, 0.33, 0.1), _fb(c), Vector3(4, 8, 0))
				_col(bd, Vector3(1.5, 0.4, 2.0), Vector3(0, 0.2, 0))
			var ch := _rand_spot(Vector2(1.6, 1.6))
			if ch:
				var tb := Node3D.new()
				tb.position.y = 0.43
				tb.rotation_degrees = Vector3(0, _r.randf_range(0, 360), 88)
				ch.add_child(tb)
				_table(tb, 1.4, 0.85, 0.75, _vn(c), Vector3(0, -0.375, 0))
				_chair(ch, Vector3(0.6, 0, 0.5), _r.randf_range(0, 360), c, true)
				_col(ch, Vector3(0.9, 0.9, 1.4), Vector3(0, 0.45, 0))
		_:
			var bake := kind == "bakery"
			var cn := _place(_flip() * 1.0, zb + 2.6, 0.0, Vector2(_in.size.x * 0.5, 0.65))
			if cn:
				_counter(cn, _in.size.x * 0.5, 0.65, 0.95, c, c)
			var ov := _wall(0, _flip() * (hx - 1.0), Vector2(1.4, 0.9))
			if ov and bake:
				_oven(ov)
			elif ov:
				_wall_shelf(ov, 1.4, [Color(0.2, 0.18, 0.15)], 0.7, 1.6, 0.6, 3)
			var rk := _wall_scan(_side_of(_flip()), zb + 1.0, zf - 1.0, Vector2(0.95, 0.5))
			if rk:
				_bread_rack(rk)
			var tp := _rand_spot(Vector2(1.8, 1.0))
			if tp:
				var hold := Node3D.new()
				hold.position.y = 0.25
				hold.rotation_degrees = Vector3(90, 0, 0)
				hold.position.z = -0.9
				tp.add_child(hold)
				if bake:
					_bread_rack(hold)
				else:
					_wall_shelf(hold, 1.6, [Color(0.2, 0.18, 0.15)], 0.8, 1.6, 0.45, 3)
			for i in 8:
				var x := _r.randf_range(-hx + 0.5, hx - 0.5)
				var z := _r.randf_range(zb + 0.5, zf - 0.5)
				_b(_root, Vector3(0.45, 0.02, 0.3), Vector3(x, FLOOR + 0.01, z), _st(Color(0.3, 0.28, 0.26)), Vector3(_r.randf_range(-8, 8), _r.randf_range(0, 360), 0))
			for i in 3:
				var sk := _rand_spot(Vector2(0.6, 0.5))
				if sk:
					_sp(sk, 0.3, Vector3(0, 0.15, 0), _fb(Color(0.4, 0.36, 0.3)), Vector3(1.0, 0.5, 0.7), Vector3(0, _r.randf_range(0, 180), 0))
	_papers(_r.randf_range(-hx, hx) * 0.5, 0.0, 6, 1.5)


# ====================================================================== garage

static func _tyres(n: Node3D, count: int) -> void:
	var rm := _pm("rubber", Color(0.08, 0.08, 0.08), {"grime": 0.3, "roughness_base": 0.9})
	for i in count:
		var y := 0.11 + i * 0.22
		_cy(n, 0.33, 0.33, 0.21, Vector3(_r.randf_range(-0.03, 0.03), y, _r.randf_range(-0.03, 0.03)), rm, Vector3.ZERO, 14)
		_cy(n, 0.19, 0.19, 0.215, Vector3(0, y, 0), _st(Color(0.45, 0.45, 0.43)), Vector3.ZERO, 10)
	_col(n, Vector3(0.66, count * 0.22, 0.66), Vector3(0, count * 0.11, 0))


static func _drum(n: Node3D, c: Color, tipped := false) -> void:
	var dm := _rust(c)
	if tipped:
		_cy(n, 0.29, 0.29, 0.88, Vector3(0, 0.29, 0), dm, Vector3(90, 0, 0), 14)
		_cy(n, 0.6, 0.6, 0.004, Vector3(0.0, 0.003, 0.7), _pm("oil", Color(0.04, 0.04, 0.04), {"roughness_base": 0.1, "grime": 0.0}), Vector3.ZERO, 14)
	else:
		_cy(n, 0.29, 0.29, 0.88, Vector3(0, 0.44, 0), dm, Vector3.ZERO, 14)
		for y: float in [0.3, 0.6]:
			_cy(n, 0.3, 0.3, 0.03, Vector3(0, y, 0), dm, Vector3.ZERO, 14)
	_col(n, Vector3(0.58, 0.88 if not tipped else 0.58, 0.58 if not tipped else 0.88), Vector3(0, 0.44 if not tipped else 0.29, 0))


static func _workbench(n: Node3D, l: float, pegboard: bool) -> void:
	var fm := _rust(Color(0.3, 0.32, 0.34))
	var wm := _wd(Color(0.45, 0.35, 0.24))
	_b(n, Vector3(l, 0.06, 0.7), Vector3(0, 0.87, 0), wm)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_b(n, Vector3(0.06, 0.84, 0.06), Vector3(sx * (l / 2 - 0.05), 0.42, sz * 0.3), fm)
	_b(n, Vector3(l - 0.1, 0.03, 0.62), Vector3(0, 0.2, 0), wm)
	# vise and tools
	_b(n, Vector3(0.18, 0.12, 0.22), Vector3(l / 2 - 0.25, 0.96, 0.25), _rust(Color(0.25, 0.35, 0.45)))
	for i in 4:
		_b(n, Vector3(_r.randf_range(0.15, 0.3), 0.03, 0.05), Vector3(_r.randf_range(-l / 2 + 0.2, 0.2), 0.915, _r.randf_range(-0.2, 0.2)), _st(Color(0.4, 0.4, 0.4)), Vector3(0, _r.randf_range(0, 180), 0))
	for i in 3:
		var c: Color = _pick(HARDWARE)
		_b(n, Vector3(0.4, 0.22, 0.3), Vector3(-l / 2 + 0.3 + i * 0.5, 0.32, 0.0), _gd(c))
	if pegboard:
		_b(n, Vector3(l, 1.0, 0.03), Vector3(0, 1.6, -0.33), _pt(Color(0.55, 0.45, 0.32)))
		for i in 10:
			var px := -l / 2 + 0.15 + (l - 0.3) * i / 9.0
			_b(n, Vector3(0.04, _r.randf_range(0.15, 0.35), 0.02), Vector3(px, _r.randf_range(1.4, 1.85), -0.3), _st(Color(0.32, 0.32, 0.32)), Vector3(0, 0, _r.randf_range(-20, 20)))
	_col(n, Vector3(l, 0.9, 0.7), Vector3(0, 0.45, 0))


static func _tool_chest(n: Node3D) -> void:
	var m := _pt(Color(0.5, 0.14, 0.1))
	_b(n, Vector3(0.9, 1.0, 0.5), Vector3(0, 0.6, 0), m)
	for sx: float in [-0.38, 0.38]:
		_cy(n, 0.05, 0.05, 0.04, Vector3(sx, 0.05, 0.18), _bk(), Vector3(90, 0, 0))
	for i in 6:
		_b(n, Vector3(0.84, 0.13, 0.02), Vector3(0, 0.2 + i * 0.155, 0.26), m)
		_b(n, Vector3(0.6, 0.015, 0.025), Vector3(0, 0.24 + i * 0.155, 0.275), _st())
	_col(n, Vector3(0.9, 1.1, 0.5), Vector3(0, 0.55, 0))


static func _lift_post(n: Node3D, inward: float) -> void:
	var m := _rust(Color(0.25, 0.3, 0.4))
	_b(n, Vector3(0.5, 0.02, 0.5), Vector3(0, 0.01, 0), m)
	_b(n, Vector3(0.3, 2.3, 0.3), Vector3(0, 1.15, 0), m)
	for dz: float in [-0.25, 0.25]:
		_b(n, Vector3(1.1, 0.08, 0.12), Vector3(inward * 0.6, 0.28, dz), _st(Color(0.4, 0.4, 0.38)), Vector3(0, inward * dz * 60, 0))
		_cy(n, 0.08, 0.08, 0.05, Vector3(inward * 1.1, 0.35, dz * 1.4), _bk())
	_col(n, Vector3(0.4, 2.3, 0.4), Vector3(0, 1.15, 0))


static func _engine_stand(n: Node3D) -> void:
	var fm := _rust(Color(0.5, 0.15, 0.1))
	_b(n, Vector3(0.08, 0.06, 0.9), Vector3(0, 0.03, 0), fm)
	_b(n, Vector3(0.6, 0.06, 0.08), Vector3(0, 0.03, -0.4), fm)
	_b(n, Vector3(0.08, 0.8, 0.08), Vector3(0, 0.43, -0.3), fm)
	var em := _rust(Color(0.3, 0.3, 0.3))
	_b(n, Vector3(0.6, 0.45, 0.5), Vector3(0, 0.85, 0.05), em)
	_b(n, Vector3(0.65, 0.15, 0.4), Vector3(0, 1.15, 0.05), _rust(Color(0.35, 0.15, 0.1)))
	_cy(n, 0.12, 0.12, 0.05, Vector3(0, 0.8, 0.33), em, Vector3(90, 0, 0))
	_col(n, Vector3(0.7, 1.2, 0.9), Vector3(0, 0.6, 0))


static func _garage() -> void:
	var s := _flip()
	var hx := _in.size.x / 2
	var zb := _in.position.y
	var zf := _in.end.y
	var wb := _wall(0, s * (hx - 1.3), Vector2(2.4, 0.7), 0.8)
	if wb:
		var peg := true
		var rc := _foot(wb.position.x, wb.position.z, 0.0, Vector2(2.4, 0.7))
		for wr in _wins:
			if wr.intersects(rc):
				peg = false
		_workbench(wb, 2.4, peg)
	var tc := _wall_scan(0, s * (hx - 3.0), 0.0, Vector2(0.9, 0.5), 0.7)
	if tc:
		_tool_chest(tc)
	for sd: int in [1, 3]:
		var sh := _wall_scan(sd, zb + 1.0, zf - 1.0, Vector2(2.0, 0.5), 0.0, true)
		if sh:
			_wall_shelf(sh, 2.0, HARDWARE, 0.3, 1.9, 0.5, 4)
	# two-post lift in the middle with oil on the floor
	var lz := zb + 3.0
	for sx: float in [-1.0, 1.0]:
		var lp := _place(sx * 1.7, lz, 0.0, Vector2(0.5, 0.5))
		if lp:
			_lift_post(lp, -sx)
	_cy(_root, 0.7, 0.7, 0.004, Vector3(0.2, FLOOR + 0.003, lz + 0.2), _pm("oil", Color(0.04, 0.04, 0.04), {"roughness_base": 0.1, "grime": 0.0}), Vector3.ZERO, 14)
	var es := _place(-s * (hx - 1.0), lz + 0.2, 0.0, Vector2(0.8, 1.0))
	if es:
		_engine_stand(es)
	for i in 3:
		var ty := _wall_scan(_side_of(-s), zf - 0.6 - i * 0.75, zb + 1.0, Vector2(0.7, 0.7))
		if ty:
			_tyres(ty, _r.randi_range(2, 5))
	var drum_c: Array = [Color(0.3, 0.35, 0.45), Color(0.5, 0.2, 0.12), Color(0.35, 0.4, 0.25)]
	for i in 3:
		var dr := _wall_scan(_side_of(s), zf - 0.5 - i * 0.65, zb + 1.0, Vector2(0.62, 0.62))
		if dr:
			var dc: Color = _pick(drum_c)
			_drum(dr, dc)
	var td := _rand_spot(Vector2(1.0, 1.0))
	if td:
		var dc2: Color = _pick(drum_c)
		_drum(td, dc2, true)
	_mess(1, 3)
	_spill(6, HARDWARE)
