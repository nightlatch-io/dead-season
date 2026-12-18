class_name Props
## Procedural prop builders. Every function returns a Node3D assembled from
## primitive meshes with painted materials. These are placeholders that read
## as the right objects; swapping in artist-made .glb scenes is planned (see
## ROADMAP.md) and a mod can already point a prop at a scene with "scene".

const LAYER_WORLD := 1


static func mi(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO, scl := Vector3.ONE, shadows := true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = pos
	m.rotation_degrees = rot
	m.scale = scl
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return mi(parent, b, pos, mat, rot)


static func cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, sides := 10) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return mi(parent, c, pos, mat, rot)


static func sphere(parent: Node3D, r: float, pos: Vector3, mat: Material, scl := Vector3.ONE, segs := 10) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2
	s.radial_segments = segs
	s.rings = maxi(4, segs / 2)
	return mi(parent, s, pos, mat, Vector3.ZERO, scl)


static func prism(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var p := PrismMesh.new()
	p.size = size
	return mi(parent, p, pos, mat, rot)


## A node's transform relative to an ancestor (works before either is in the tree).
static func xform_to(ancestor: Node, n: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var c: Node = n
	while c != null and c != ancestor:
		if c is Node3D:
			t = (c as Node3D).transform * t
		c = c.get_parent()
	return t


## Give a piece solid collision matching its visible size: one box around all
## of its meshes, footprint shrunk a touch so it doesn't feel bigger than it
## looks. For loot containers and other furniture-sized pieces.
static func solidify(n: Node3D, shrink := 0.05, max_h := 2.2) -> void:
	var box_a := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var a: AABB = xform_to(n, mi) * (mi as MeshInstance3D).get_aabb()
		box_a = a if first else box_a.merge(a)
		first = false
	if first or box_a.size.y < 0.25:
		return
	var h := minf(box_a.end.y, max_h) - maxf(box_a.position.y, 0.0)
	var sz := Vector3(maxf(0.2, box_a.size.x - shrink * 2), h, maxf(0.2, box_a.size.z - shrink * 2))
	col_box(body(n), sz, Vector3(box_a.get_center().x, maxf(box_a.position.y, 0.0) + h / 2, box_a.get_center().z))


static func body(parent: Node3D) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = LAYER_WORLD
	b.collision_mask = 0
	parent.add_child(b)
	return b


static func col_box(b: StaticBody3D, size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	c.position = pos
	c.rotation_degrees = rot
	b.add_child(c)
	return c


static func col_cyl(b: StaticBody3D, r: float, h: float, pos: Vector3) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = h
	c.shape = s
	c.position = pos
	b.add_child(c)
	return c


static func label3d(parent: Node3D, text: String, pos: Vector3, size := 48, color := Color(0.85, 0.78, 0.6)) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = load("res://assets/fonts/heading.ttf")
	l.font_size = size
	l.pixel_size = 0.006
	l.modulate = color
	l.outline_size = 6
	l.outline_modulate = Color(0.05, 0.04, 0.03, 0.9)
	l.position = pos
	l.shaded = true
	parent.add_child(l)
	return l


## A floating tag over a person (HELP, names): bold white on a thick black
## outline, unshaded, always facing the camera and drawn over the scene so it
## reads at any zoom, in daylight or at night.
static func tag_label(parent: Node3D, text: String, pos: Vector3, size := 44, color := Color(1, 1, 1)) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = load("res://assets/fonts/body_bold.ttf")
	l.font_size = size
	# fixed on-screen size: as readable zoomed out as zoomed in
	l.fixed_size = true
	l.pixel_size = 0.0009
	l.modulate = color
	l.outline_size = 16
	l.outline_modulate = Color(0, 0, 0, 1)
	l.position = pos
	l.shaded = false
	l.double_sided = true
	l.no_depth_test = true
	l.render_priority = 10
	l.outline_render_priority = 9
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	parent.add_child(l)
	return l


## A compact nameplate over a survivor: the name in clean white letters with a
## thin dark outline, and a small health bar under it (like an MMO nameplate).
## Fixed on-screen size, always facing the camera, drawn over the scene.
const PLATE_W := 64.0
const PLATE_H := 5.0
static var _px: ImageTexture


static func nameplate(parent: Node3D, text: String, pos: Vector3) -> Node3D:
	var plate := Node3D.new()
	plate.name = "Nameplate"
	plate.position = pos
	parent.add_child(plate)
	var l := tag_label(plate, text, Vector3.ZERO, 24)
	l.outline_size = 8
	l.name = "Name"
	if _px == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_px = ImageTexture.create_from_image(img)
	for part in [["Back", Color(0.03, 0.03, 0.03, 0.85), PLATE_W + 2, PLATE_H + 2, 8], ["Fill", Color(0.35, 0.8, 0.3), PLATE_W, PLATE_H, 9]]:
		var s := Sprite3D.new()
		s.name = part[0]
		s.texture = _px
		s.modulate = part[1]
		s.pixel_size = l.pixel_size
		s.fixed_size = true
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.no_depth_test = true
		s.shaded = false
		s.render_priority = part[4]
		s.scale = Vector3(part[2], part[3], 1)
		s.offset = Vector2(0, -16.0 / float(part[3]))
		plate.add_child(s)
	return plate


## Set a nameplate's health bar (0..1): shrinks from the right, green to red.
static func plate_hp(plate: Node3D, frac: float) -> void:
	if plate == null:
		return
	var f: Sprite3D = plate.get_node_or_null("Fill")
	if f == null:
		return
	frac = clampf(frac, 0.0, 1.0)
	var w := maxf(PLATE_W * frac, 0.01)
	f.visible = frac > 0.0
	f.scale.x = w
	f.offset.x = -(PLATE_W - w) / (2.0 * w)
	f.modulate = Color(0.35, 0.8, 0.3) if frac > 0.5 else (Color(0.9, 0.75, 0.2) if frac > 0.25 else Color(0.9, 0.25, 0.2))


static func rng_for(seed_v: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	return r


# ====================================================================== structures

## A house you can walk into: four walls with a door gap at the front (+Z),
## windows, a floor, and a roof that hides while someone is inside.
static func house(d: Dictionary) -> Node3D:
	var root := Node3D.new()
	var sz: Array = d.get("size", [10, 8])
	var w := float(sz[0])
	var dp := float(sz[1])
	var h := float(d.get("height", 5.0))
	var wall_c: Color = Content.color(d.get("wall", "#6a5a48"))
	var roof_c: Color = Content.color(d.get("roof", "#3a2a22"))
	var ruined: bool = d.get("ruined", false)
	var boarded: bool = d.get("boarded", false)
	var r := rng_for(int(w * 100 + dp * 7 + h))
	var wm := Mats.clapboard(wall_c) if r.randf() < 0.6 else Mats.plaster(wall_c)
	var trim := Mats.wood(wall_c.darkened(0.5))
	var b := body(root)
	var t := 0.3
	var door := 2.2
	var wall_h := h if not ruined else h * 0.55
	# brick-fronted town buildings: walls are only colliders here, the facade
	# comes from the Downtown City kit (CC0) further down
	var kit: bool = d.get("kit", false) and not ruined and ResourceLoader.exists(TOWN + "Brick_Plain_3.gltf")
	_kit_walls = kit
	# back + sides
	_wall(root, b, Vector3(0, 0, -dp / 2), w, wall_h, t, wm, ruined, r)
	_wall(root, b, Vector3(-w / 2, 0, 0), dp, wall_h, t, wm, ruined, r, 90)
	_wall(root, b, Vector3(w / 2, 0, 0), dp, wall_h, t, wm, ruined, r, 90)
	# front with door gap
	var seg := (w - door) / 2
	_wall(root, b, Vector3(-w / 2 + seg / 2, 0, dp / 2), seg, wall_h, t, wm, ruined, r)
	_wall(root, b, Vector3(w / 2 - seg / 2, 0, dp / 2), seg, wall_h, t, wm, ruined, r)
	if not ruined and not kit:
		box(root, Vector3(door + 0.4, h - 3.0, t), Vector3(0, 3.0 + (h - 3.0) / 2, dp / 2), wm)
		# door frame and a hanging broken door
		box(root, Vector3(0.18, 3.0, 0.4), Vector3(-door / 2, 1.5, dp / 2), trim)
		box(root, Vector3(0.18, 3.0, 0.4), Vector3(door / 2, 1.5, dp / 2), trim)
		box(root, Vector3(1.0, 2.6, 0.08), Vector3(-door / 2 + 0.2, 1.3, dp / 2 + 0.6), Mats.wood(wall_c.darkened(0.6)), Vector3(0, 70, 0))
	# floor boards
	box(root, Vector3(w - 0.1, 0.12, dp - 0.1), Vector3(0, 0.06, 0), Mats.wood(Color(0.3, 0.22, 0.15)))
	_kit_walls = false
	if kit:
		_kit_facade(root, w, dp, h, r, boarded)
	# windows: dark glass, frames, maybe boards
	var nwin := maxi(1, int(w / 3.5)) if not kit else 0
	for i in nwin:
		var x := -w / 2 + (i + 0.5) * w / nwin
		if absf(x) < door * 0.8:
			continue
		_window(root, Vector3(x, 1.9, dp / 2 + 0.16), boarded or r.randf() < 0.3, trim, r)
		_window(root, Vector3(x, 1.9, -dp / 2 - 0.16), boarded, trim, r, 180)
	for side in [-1, 1]:
		if not kit:
			_window(root, Vector3(side * (w / 2 + 0.16), 1.9, 0), boarded or r.randf() < 0.4, trim, r, 90 * side)
	# corner trim / foundation
	box(root, Vector3(w + 0.4, 0.5, dp + 0.4), Vector3(0, 0.25 - 0.2, 0), Mats.stone())
	for cx in [-1, 1]:
		for cz in [-1, 1]:
			if not kit:
				box(root, Vector3(0.25, wall_h, 0.25), Vector3(cx * w / 2, wall_h / 2, cz * dp / 2), trim)
	# roof
	if not ruined:
		var roof := Node3D.new()
		roof.name = "Roof"
		roof.add_to_group("roof")
		roof.set_meta("half", Vector2(w / 2, dp / 2))
		root.add_child(roof)
		var rm := Mats.roof(roof_c)
		var pitch := minf(w, dp) * 0.38
		if kit:
			# flat tar roof behind the cornice
			box(roof, Vector3(w + 0.3, 0.25, dp + 0.3), Vector3(0, h + 0.12, 0), painted("tar_roof", Color(0.16, 0.15, 0.14), Color(0.1, 0.1, 0.1), {"grime": 0.8}))
		elif w >= dp:
			prism(roof, Vector3(dp + 1.0, pitch, w + 1.0), Vector3(0, h + pitch / 2, 0), rm, Vector3(0, 90, 0))
		else:
			prism(roof, Vector3(w + 1.0, pitch, dp + 1.0), Vector3(0, h + pitch / 2, 0), rm)
		box(roof, Vector3(w + 0.2, 0.3, dp + 0.2), Vector3(0, h, 0), trim)
		# chimney
		if r.randf() < 0.7 and not kit:
			box(roof, Vector3(0.9, pitch + 1.6, 0.9), Vector3(w * 0.25, h + pitch / 2 + 0.6, -dp * 0.15), Mats.stone(Color(0.4, 0.28, 0.22)))
	else:
		# rubble and charred beams
		for i in 8:
			box(root, Vector3(r.randf_range(1, 3), 0.25, 0.3), Vector3(r.randf_range(-w / 2, w / 2), 0.3 + r.randf() * 0.4, r.randf_range(-dp / 2, dp / 2)),
				Mats.wood(Color(0.12, 0.1, 0.08)), Vector3(r.randf_range(-20, 20), r.randf() * 180, r.randf_range(-15, 15)))
		for i in 6:
			sphere(root, r.randf_range(0.3, 0.7), Vector3(r.randf_range(-w / 2, w / 2), 0.1, r.randf_range(-dp / 2, dp / 2)), Mats.stone(), Vector3(1.4, 0.5, 1.1), 6)
	# porch for homes
	if d.get("porch", r.randf() < 0.5) and not ruined and not kit:
		box(root, Vector3(w * 0.7, 0.2, 2.0), Vector3(0, 0.25, dp / 2 + 1.1), Mats.old_wood())
		for px in [-w * 0.33, w * 0.33]:
			box(root, Vector3(0.2, 2.8, 0.2), Vector3(px, 1.5, dp / 2 + 1.9), trim)
		var porch_roof := overhang(root, Vector2(w * 0.36, 1.2), Vector3(0, 0, dp / 2 + 1.1), "PorchRoof")
		box(porch_roof, Vector3(w * 0.72, 0.15, 2.2), Vector3(0, 2.95, dp / 2 + 1.1), Mats.roof(roof_c), Vector3(-8, 0, 0))
	if d.has("label"):
		label3d(root, d["label"], Vector3(0, minf(h - 0.6, 3.6), dp / 2 + 0.35), 64)
	var kind: String = d.get("interior", _interior_kind(d))
	if kind != "none":
		load("res://scripts/world/furnish.gd").furnish(root, kind, w, dp, r, ruined, interior_avoid, 0.4 if kit else 0.25)
	interior_avoid = []
	_cutaway(root)
	return root


## Walls hide the furniture from a top-down camera: list the building's
## standing geometry (not floor, roof, interior or signs) on the roof node, so
## the game fades the walls too, a little less than the roof, while the player
## is inside.
static func _cutaway(root: Node3D) -> void:
	var roof := root.get_node_or_null("Roof")
	if roof == null:
		return
	var inner := root.get_node_or_null("Interior")
	var walls: Array = []
	for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if g is Label3D or roof.is_ancestor_of(g) or (inner and inner.is_ancestor_of(g)):
			continue
		if g is VisualInstance3D and (g as VisualInstance3D).get_aabb().size.y * absf(g.scale.y) < 0.8:
			continue
		walls.append(g)
	roof.set_meta("walls", walls)


## Local-space spots (Vector2, x/z) inside the next building that furniture
## must keep clear: containers, survivors, notes. Set by AreaBuilder.
static var interior_avoid: Array = []


static func _interior_kind(d: Dictionary) -> String:
	var l: String = str(d.get("label", "")).to_upper()
	for k in [["PHARMACY", "pharmacy"], ["HARDWARE", "hardware"], ["PAWN", "pawn"], ["BANK", "bank"],
			["BAKERY", "bakery"], ["AUTO", "garage"], ["FUEL", "grocery"], ["STORE", "grocery"], ["RECTORY", "home"]]:
		if l.contains(k[0]):
			return k[1]
	return "home" if l == "" else "grocery"


static func _wall(root: Node3D, b: StaticBody3D, center: Vector3, length: float, h: float, t: float, mat: Material, ruined: bool, r: RandomNumberGenerator, rot := 0.0) -> void:
	var hh := h
	if ruined:
		# broken: several jagged pieces
		var pieces := 3
		for i in pieces:
			var pl := length / pieces
			var off := -length / 2 + (i + 0.5) * pl
			var ph := h * r.randf_range(0.35, 1.0)
			var p := Vector3(off, ph / 2, 0).rotated(Vector3.UP, deg_to_rad(rot)) + center
			box(root, Vector3(pl, ph, t), p, mat, Vector3(0, rot, 0))
			col_box(b, Vector3(pl, ph, t), p, Vector3(0, rot, 0))
		return
	var pos := center + Vector3(0, hh / 2, 0)
	if not _kit_walls:
		box(root, Vector3(length, hh, t), pos, mat, Vector3(0, rot, 0))
	else:
		# the inside face of the ground floor, so the room isn't see-through
		# from within (the upper storeys fade out while you're inside)
		var fh := hh / maxi(1, int(round(hh / 3.0)))
		box(root, Vector3(length, fh, 0.05), center + Vector3(0, fh / 2, 0), mat, Vector3(0, rot, 0))
	col_box(b, Vector3(length, hh, t + 0.1), pos, Vector3(0, rot, 0))


static func _window(root: Node3D, pos: Vector3, boarded: bool, trim: Material, r: RandomNumberGenerator, rot := 0.0) -> void:
	var w := Node3D.new()
	w.position = pos
	w.rotation_degrees.y = rot
	root.add_child(w)
	box(w, Vector3(1.3, 1.5, 0.05), Vector3.ZERO, Mats.painted("glass", Color(0.05, 0.06, 0.07), Color(0.12, 0.13, 0.12), {"roughness_base": 0.15, "grime": 0.6, "snow_cover": 0.0}))
	box(w, Vector3(1.5, 0.12, 0.14), Vector3(0, 0.78, 0), trim)
	box(w, Vector3(1.6, 0.14, 0.3), Vector3(0, -0.78, 0.05), trim)
	box(w, Vector3(0.08, 1.5, 0.1), Vector3(0, 0, 0.02), trim)
	if boarded:
		for i in 3:
			box(w, Vector3(1.7, 0.22, 0.06), Vector3(0, -0.5 + i * 0.5, 0.08), Mats.old_wood(), Vector3(0, 0, r.randf_range(-18, 18)))


## Something above the player's head (a roof, an upper storey, a porch roof,
## an awning, a canopy): it joins the "roof" group and fades out while a local
## player stands under it. half is the covered area's half size and centre its
## middle, both in the owner's local space (the owner is the node it's added to).
static func overhang(owner: Node3D, half: Vector2, centre := Vector3.ZERO, nm := "Overhang") -> Node3D:
	var o := Node3D.new()
	o.name = nm
	o.add_to_group("roof")
	o.set_meta("half", half)
	o.set_meta("centre", centre)
	owner.add_child(o)
	return o


const TOWN := "res://assets/models/town/"
static var _kit_walls := false


## Downtown City MegaKit (CC0) facade around a w x dp footprint, h tall:
## shop windows and a door on the street side, brick with windows above and
## round the sides, corner columns and a cornice on top. Pieces are 2 m wide,
## 3 m tall, face +Z; each wall is split into equal slots (stretched a little).
static func _kit_facade(root: Node3D, w: float, dp: float, h: float, r: RandomNumberGenerator, boarded: bool) -> void:
	var floors := maxi(1, int(round(h / 3.0)))
	var fy := h / (floors * 3.0)          # vertical stretch so floors fill h exactly
	# everything above the ground floor fades with the roof when you walk in
	var upper := overhang(root, Vector2(w / 2, dp / 2), Vector3.ZERO, "UpperFloors")
	# [length, centre, y rotation, is_front]
	var walls := [[w, Vector3(0, 0, dp / 2 + 0.16), 0.0, true], [w, Vector3(0, 0, -dp / 2 - 0.16), 180.0, false],
		[dp, Vector3(w / 2 + 0.16, 0, 0), 90.0, false], [dp, Vector3(-w / 2 - 0.16, 0, 0), -90.0, false]]
	for wl in walls:
		var length: float = wl[0]
		var n := maxi(1, int(round(length / 2.0)))
		if wl[3] and n % 2 == 0:
			n += 1                          # the door sits in the middle slot
		var sx := length / (n * 2.0)
		var basis := Basis(Vector3.UP, deg_to_rad(wl[2]))
		for f in floors:
			for i in n:
				var piece := "Brick_Plain_3"
				if f == 0 and wl[3]:
					piece = "DoorFrame_Wooden" if i == n / 2 else "Metal_FirstFloor_Window"
				elif f == 0:
					piece = "Brick_Window_Square_Single" if (i % 3 == 1 and not boarded) else "Brick_Plain_3"
				else:
					piece = ["Brick_Window_Trim_Single", "Brick_Window_Square_Single"][(i + f) % 2] if (wl[3] or i % 2 == 1) else "Brick_Plain_3"
				var m := model(TOWN + piece + ".gltf")
				if m == null:
					continue
				_dark_interiors(m)
				var x := -length / 2 + (i + 0.5) * length / n
				m.transform = Transform3D(basis.scaled(Vector3(sx, fy, 1.0)), basis * Vector3(x, f * 3.0 * fy, 0) + wl[1])
				if piece == "DoorFrame_Wooden":
					m.transform = Transform3D(basis.scaled(Vector3(sx * 2.0 / 2.3, fy, 1.0)), m.transform.origin)
				(root if f == 0 else upper).add_child(m)
		# cornice along the top
		for i in n:
			var c := model(TOWN + "Cornice_Brick_Center.gltf")
			if c:
				var x := -length / 2 + (i + 0.5) * length / n
				c.transform = Transform3D(basis.scaled(Vector3(sx, 1.0, 1.0)), basis * Vector3(x, h - 0.6, 0.02) + wl[1])
				upper.add_child(c)
	# corner columns
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			for f in floors:
				var col := model(TOWN + "Brick_CornerColumn_Bottom.gltf")
				if col:
					col.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(0.6, fy, 0.6)), Vector3(cx * (w / 2 + 0.1), f * 3.0 * fy, cz * (dp / 2 + 0.1)))
					(root if f == 0 else upper).add_child(col)


## The kit's windows look into a "fake interior" that needs Unreal's
## interior-cubemap shader; without it they glow flat grey. Make them a dim,
## empty room instead.
static func _dark_interiors(m: Node) -> void:
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.get_active_material(i)
			if src and src.resource_name.contains("FakeInterior"):
				mi.set_surface_override_material(i, painted("shop_interior", Color(0.09, 0.08, 0.07), Color(0.03, 0.03, 0.03), {"grime": 0.9, "roughness_base": 0.9}))


static func shop(d: Dictionary) -> Node3D:
	var dd := d.duplicate()
	if not dd.get("ruined", false):
		dd["kit"] = true
		dd["height"] = maxf(float(dd.get("height", 6.0)), 6.0)
	var root := house(dd)
	var sz: Array = d.get("size", [12, 9])
	var dp := float(sz[1])
	var w := float(sz[0])
	# striped awning
	var aw := overhang(root, Vector2(w * 0.43, 0.9), Vector3(0, 0, dp / 2 + 0.8), "Awning")
	var c := Content.color(d.get("wall", "#6a5040")).lightened(0.2)
	var awm := Mats.cloth(Color(0.45, 0.12, 0.1) if hash(d.get("label", "")) % 2 == 0 else Color(0.15, 0.25, 0.2))
	box(aw, Vector3(w * 0.85, 0.1, 1.6), Vector3(0, 3.2, dp / 2 + 0.8), awm, Vector3(-18, 0, 0))
	return root


static var _barn_cache := {}   # kit Mesh -> {roof, base, sides: [4]} split meshes


## The barn kit is one mesh. Split it so that while you're inside only the
## roof ("Roof", roof group) fades: the floor and anything low never fade,
## and each wall (with its doors and windows) is its own piece, listed in the
## roof's "walls_view", that the game fades only while it stands between you
## and the camera (Game._update_roofs).
static func _barn_split(kit: Node3D, root: Node3D, shell: AABB) -> void:
	var main: MeshInstance3D = null
	var most := 0
	for mi in kit.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		if m.mesh == null:
			continue
		var n := 0
		for s in m.mesh.get_surface_count():
			n += m.mesh.surface_get_array_len(s)
		if n > most:
			most = n
			main = m
	var roof := Node3D.new()
	roof.name = "Roof"
	roof.add_to_group("roof")
	roof.set_meta("centre", Vector3(shell.get_center().x, 0, shell.get_center().z))
	roof.set_meta("half", Vector2(shell.size.x / 2 - 0.2, shell.size.z / 2 - 0.2))
	root.add_child(roof)
	if main == null:
		return
	var xf := xform_to(root, main)
	if not _barn_cache.has(main.mesh):
		_barn_cache[main.mesh] = _barn_split_mesh(main, xf, shell)
	var parts: Dictionary = _barn_cache[main.mesh]
	var view: Array = []
	var add := func(parent: Node3D, mesh: ArrayMesh, nm: String) -> MeshInstance3D:
		if mesh == null or mesh.get_surface_count() == 0:
			return null
		var inst := MeshInstance3D.new()
		inst.name = nm
		inst.mesh = mesh
		inst.transform = xf
		parent.add_child(inst)
		return inst
	add.call(roof, parts["roof"], "RoofMesh")
	add.call(root, parts["base"], "BarnFloor")
	var sides: Array = []
	for i in 4:
		var w: MeshInstance3D = add.call(root, parts["sides"][i], "BarnWall%d" % i)
		sides.append(w)
		if w:
			view.append(w)
	# doors, windows and trim pieces go with the wall they sit on
	for mi in kit.find_children("*", "MeshInstance3D", true, false):
		if mi == main:
			continue
		view.append(mi)
	main.get_parent().remove_child(main)
	main.queue_free()
	roof.set_meta("walls_view", view)


## Sort the kit's triangles (in barn space) into roof, floor and four walls.
static func _barn_split_mesh(main: MeshInstance3D, xf: Transform3D, shell: AABB) -> Dictionary:
	var mesh: Mesh = main.mesh
	var roof_low := INF
	var roof_surf: Array[bool] = []
	for s in mesh.get_surface_count():
		var src := mesh.surface_get_material(s)
		var is_roof := src != null and src.resource_name.to_lower().contains("roof")
		roof_surf.append(is_roof)
		if is_roof:
			for v: Vector3 in mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				roof_low = minf(roof_low, (xf * v).y)
	if roof_low == INF:
		roof_low = shell.position.y + shell.size.y * 0.4
	var tools: Array = []   # 0 roof, 1 floor, 2..5 walls (back z0, front z1, left x0, right x1)
	for g in 6:
		tools.append({})
	for s in mesh.get_surface_count():
		var mdt := MeshDataTool.new()
		if mdt.create_from_surface(mesh as ArrayMesh, s) != OK:
			continue
		var mat: Material = main.get_active_material(s)
		var has_uv: bool = (mdt.get_format() & Mesh.ARRAY_FORMAT_TEX_UV) != 0
		for f in mdt.get_face_count():
			var a := xf * mdt.get_vertex(mdt.get_face_vertex(f, 0))
			var b := xf * mdt.get_vertex(mdt.get_face_vertex(f, 1))
			var c := xf * mdt.get_vertex(mdt.get_face_vertex(f, 2))
			var cen := (a + b + c) / 3.0
			var nrm := (b - a).cross(c - a)
			nrm = nrm.normalized() if nrm.length() > 0.000001 else Vector3.UP
			var g := 0
			if roof_surf[s] or (cen.y > roof_low - 0.05 and absf(nrm.y) > 0.35):
				g = 0
			elif cen.y < 0.6 and absf(nrm.y) > 0.6:
				g = 1
			else:
				var d := [absf(cen.z - shell.position.z), absf(cen.z - shell.end.z), absf(cen.x - shell.position.x), absf(cen.x - shell.end.x)]
				var best := 0
				for k in 4:
					if d[k] < d[best]:
						best = k
				g = 2 + best
			var tl: Dictionary = tools[g]
			if not tl.has(s):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				st.set_material(mat)
				tl[s] = st
			var st2: SurfaceTool = tl[s]
			for k in 3:
				var vi := mdt.get_face_vertex(f, k)
				st2.set_normal(mdt.get_vertex_normal(vi))
				if has_uv:
					st2.set_uv(mdt.get_vertex_uv(vi))
				st2.add_vertex(mdt.get_vertex(vi))
	var out := {"roof": null, "base": null, "sides": [null, null, null, null]}
	for g in 6:
		var am := ArrayMesh.new()
		for s in (tools[g] as Dictionary).keys():
			(tools[g][s] as SurfaceTool).commit(am)
		if g == 0:
			out["roof"] = am
		elif g == 1:
			out["base"] = am
		else:
			out["sides"][g - 2] = am
	return out


## The barn can be walked into: the gap between its two sliding doors at the
## front is open. Its walls are solid (four wall colliders, not one block),
## only its roof fades while you're inside (see _barn_split), and it has hay inside.
static func barn(d: Dictionary) -> Node3D:
	var sz: Array = d.get("size", [10, 14])
	var kit := farm_model("BigBarn" if float(sz[1]) > 12 else "Barn", maxf(float(sz[0]) / 7.7, float(sz[1]) / 8.2) * 0.95)
	if kit:
		var root := Node3D.new()
		root.add_child(kit)
		var shell := AABB()
		var doors: Array[AABB] = []
		for mi in kit.find_children("*", "MeshInstance3D", true, false):
			var a: AABB = xform_to(root, mi) * (mi as MeshInstance3D).get_aabb()
			var nm := String(mi.name)
			if nm.contains("Door"):
				doors.append(a)
			elif not nm.contains("Window"):
				shell = a
		var x0 := shell.position.x + 0.15
		var x1 := shell.end.x - 0.15
		var z0 := shell.position.z + 0.15
		var z1 := shell.end.z - 0.15
		# the doorway: between the two doors (fall back to a 2.4 m centre gap)
		var g0 := -1.2
		var g1 := 1.2
		if doors.size() == 2:
			var l: AABB = doors[0] if doors[0].position.x < doors[1].position.x else doors[1]
			var r: AABB = doors[1] if l == doors[0] else doors[0]
			g0 = l.end.x + 0.1
			g1 = r.position.x - 0.1
		var b := body(root)
		var wh := 5.0
		var t := 0.4
		col_box(b, Vector3(x1 - x0, wh, t), Vector3((x0 + x1) / 2, wh / 2, z0))            # back
		col_box(b, Vector3(t, wh, z1 - z0), Vector3(x0, wh / 2, (z0 + z1) / 2))            # left
		col_box(b, Vector3(t, wh, z1 - z0), Vector3(x1, wh / 2, (z0 + z1) / 2))            # right
		col_box(b, Vector3(g0 - x0, wh, t), Vector3((x0 + g0) / 2, wh / 2, z1))            # front, left of the door
		col_box(b, Vector3(x1 - g1, wh, t), Vector3((g1 + x1) / 2, wh / 2, z1))            # front, right of the door
		# while you're inside only the roof fades; the floor stays, and each
		# wall fades only while it stands between you and the camera
		_barn_split(kit, root, shell)
		# hay along the back and one side, clear of the doorway
		var r := rng_for(int(float(sz[0]) * 13 + float(sz[1])))
		for i in 3:
			var h := hay({})
			h.position = Vector3(lerpf(x0 + 1.2, x1 - 1.2, (i + 0.5) / 3.0), 0, z0 + 1.0)
			h.rotation.y = r.randf_range(-0.2, 0.2)
			root.add_child(h)
		var h2 := hay({})
		h2.position = Vector3(x0 + 1.0, 0, (z0 + z1) / 2)
		h2.rotation.y = PI / 2
		root.add_child(h2)
		return root
	var dd := d.duplicate()
	dd["wall"] = "#5a2418"
	dd["roof"] = "#2a2a2a"
	dd["height"] = 6.5
	dd["porch"] = false
	dd["interior"] = "none"
	var root := house(dd)
	return root


static func church(_d: Dictionary) -> Node3D:
	var root := Node3D.new()
	var nave := house({"size": [14, 20], "height": 8, "wall": "#5e5a54", "roof": "#22242a", "porch": false, "interior": "none"})
	root.add_child(nave)
	# stained glass glow
	for z in [-6, 0, 6]:
		for side in [-1, 1]:
			box(root, Vector3(0.1, 3.2, 1.2), Vector3(side * 7.2, 4.0, z), Mats.glow(Color(0.5, 0.15, 0.1), 0.6))
	# bell tower at the back
	var b := body(root)
	var tower_mat := Mats.stone(Color(0.4, 0.39, 0.37))
	box(root, Vector3(5, 16, 5), Vector3(0, 8, -12.5), tower_mat)
	col_box(b, Vector3(5, 16, 5), Vector3(0, 8, -12.5))
	box(root, Vector3(3, 3, 0.2), Vector3(0, 13.5, -9.9), Mats.dark())
	cyl(root, 0.0, 3.4, 7, Vector3(0, 19.5, -12.5), Mats.roof(Color(0.15, 0.16, 0.18)), Vector3.ZERO, 4)
	cyl(root, 0.06, 0.06, 2.2, Vector3(0, 23.8, -12.5), Mats.metal())
	box(root, Vector3(1.2, 0.12, 0.12), Vector3(0, 24.2, -12.5), Mats.metal())
	sphere(root, 0.8, Vector3(0, 12.8, -10.7), Mats.metal(Color(0.4, 0.3, 0.15)), Vector3(1, 1.1, 1))
	# altar inside
	box(root, Vector3(4, 1.1, 1.4), Vector3(0, 0.55, -7.5), Mats.stone(Color(0.6, 0.58, 0.55)))
	for i in 6:
		for side in [-1, 1]:
			box(root, Vector3(4.0, 0.9, 0.5), Vector3(side * 3.2, 0.45, -3.0 + i * 2.0), Mats.old_wood(), Vector3(0, randf_range(-6, 6), 0))
	return root


static func gas_station(_d: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.add_child(house({"size": [10, 7], "height": 4.0, "wall": "#7a7466", "roof": "#3a3a36", "label": "ROUTE 9 FUEL", "porch": false}))
	var b := body(root)
	var canopy := Mats.painted("canopy", Color(0.65, 0.62, 0.55), Color(0.45, 0.2, 0.12), {"grime": 0.6})
	var cnp := overhang(root, Vector2(4.5, 3.5), Vector3(0, 0, 8.5), "Canopy")
	box(cnp, Vector3(9, 0.6, 7), Vector3(0, 5.0, 8.5), canopy)
	label3d(cnp, "FUEL  $3.49", Vector3(0, 5.0, 12.05), 56, Color(0.8, 0.3, 0.2))
	for x in [-3.5, 3.5]:
		for z in [6.0, 11.0]:
			cyl(root, 0.25, 0.25, 5.0, Vector3(x, 2.5, z), Mats.metal())
			col_cyl(b, 0.3, 5.0, Vector3(x, 2.5, z))
	for x in [-1.5, 1.5]:
		box(root, Vector3(0.8, 1.7, 0.6), Vector3(x, 0.85, 8.5), Mats.painted("pump", Color(0.55, 0.12, 0.08), Color(0.3, 0.3, 0.3), {"grime": 0.5}))
		col_box(b, Vector3(0.8, 1.7, 0.6), Vector3(x, 0.85, 8.5))
	return root


static func bandstand(_d: Dictionary) -> Node3D:
	var root := Node3D.new()
	var b := body(root)
	cyl(root, 4.5, 4.7, 0.8, Vector3(0, 0.4, 0), Mats.stone(), Vector3.ZERO, 8)
	col_cyl(b, 4.7, 0.8, Vector3(0, 0.4, 0))
	for i in 8:
		var a := TAU * i / 8.0
		cyl(root, 0.12, 0.12, 3.4, Vector3(cos(a) * 4.0, 2.5, sin(a) * 4.0), Mats.painted("white", Color(0.7, 0.68, 0.62), null, {"grime": 0.6}))
	cyl(overhang(root, Vector2(4.4, 4.4), Vector3.ZERO, "Roof"), 0.0, 5.2, 2.0, Vector3(0, 5.2, 0), Mats.roof(Color(0.3, 0.12, 0.1)), Vector3.ZERO, 8)
	return root


const CAR_MODELS := ["NormalCar1", "NormalCar2", "SUV", "SportsCar", "NormalCar1", "SUV", "vehicle_pickup", "vehicle_truck"]
const CAR_PAINT := [Color(0.36, 0.13, 0.1), Color(0.16, 0.23, 0.31), Color(0.52, 0.5, 0.45), Color(0.2, 0.28, 0.2),
	Color(0.13, 0.13, 0.14), Color(0.55, 0.45, 0.25), Color(0.6, 0.6, 0.58)]


## An abandoned car: a Quaternius car model (CC0) repainted with the game's
## weathered materials. Wrecks sit tilted on flat tyres, rusted and dirtier.
static func car(d: Dictionary) -> Node3D:
	var root := Node3D.new()
	var r := rng_for(int(d.get("pos", [0, 0])[0] * 13 + d.get("pos", [0, 0])[1] * 7))
	var wrecked: bool = d.get("wrecked", false)
	var kind: String = d.get("model", CAR_MODELS[r.randi() % CAR_MODELS.size()])
	var kit_vehicle := kind.begins_with("vehicle_")
	var m := model(ZKIT + kind + ".glb") if kit_vehicle else model("res://assets/models/cars/%s.fbx" % kind)
	var b := body(root)
	if m == null:
		col_box(b, Vector3(1.9, 1.6, 4.4), Vector3(0, 0.8, 0))
		return root
	var paint: Color = CAR_PAINT[r.randi() % CAR_PAINT.size()]
	if wrecked:
		paint = paint.darkened(0.25).lerp(Color(0.35, 0.2, 0.12), 0.25)
	var shell := Node3D.new()
	root.add_child(shell)
	shell.add_child(m)
	m.rotation_degrees.y = 180.0   # models face +Z: turn them to the game's -Z forward
	if kit_vehicle:
		_weather(m, Color(0.5, 0.46, 0.42) if wrecked else Color(0.6, 0.56, 0.5))
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if wrecked:
			shell.rotation_degrees = Vector3(r.randf_range(-3, 3), 0, r.randf_range(-5, 5))
			shell.position.y = -0.1
			var bd := zkit("blood_1")
			if bd:
				bd.position = Vector3(1.4, 0.02, 0.5)
				root.add_child(bd)
		col_box(b, Vector3(2.4, 2.2, 5.3), Vector3(0, 1.1, 0))
		return root
	if wrecked:
		shell.rotation_degrees = Vector3(r.randf_range(-3, 3), 0, r.randf_range(-5, 5))
		shell.position.y = -0.12   # flat tyres
	var first := [true]   # lambdas capture by value: a list lets it change
	restyle(m, func(c: Color) -> Material:
		var lum := c.get_luminance()
		if first[0]:
			first[0] = false
			return painted("carpaint_%s_%s" % [paint.to_html(false), wrecked], paint, paint.darkened(0.35),
				{"roughness_base": 0.55 if not wrecked else 0.8, "grime": 0.55 if not wrecked else 0.9, "metallic": 0.35, "snow_cover": 1.0})
		if lum < 0.12:
			return Mats.dark()                      # tyres, trim
		if lum < 0.2:
			return painted("car_glass", Color(0.05, 0.06, 0.07), Color(0.12, 0.13, 0.12), {"roughness_base": 0.12, "grime": 0.7, "snow_cover": 0.2})
		if c.r > c.g * 1.4:
			return painted("tail_%s" % c.to_html(false), c.darkened(0.3), c.darkened(0.5), {"roughness_base": 0.3, "grime": 0.6})
		return Mats.metal(c.darkened(0.2)))
	if wrecked:
		sphere(root, 0.6, Vector3(0.9, 0.02, 0.8), Mats.blood(), Vector3(1.3, 0.03, 1.0), 16).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sphere(root, 0.25, Vector3(1.4, 0.02, 0.1), Mats.blood(), Vector3(1.0, 0.03, 1.6), 12).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	col_box(b, Vector3(1.9, 1.6, 4.3), Vector3(0, 0.8, 0))
	return root


## Painted-shader material, cached by key.
static func painted(key: String, c1: Color, c2: Color, opts := {}) -> Material:
	return Mats.painted(key, c1, c2, opts)


## Swaps every surface material of an imported model for what pick(colour)
## returns (null keeps the original), so CC0 kit models get the same
## weathered, seasonal look as everything else.
static func restyle(n: Node, pick: Callable) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var src: Material = mi.get_active_material(i)
			var c := Color(0.6, 0.6, 0.6)
			if src is StandardMaterial3D:
				c = (src as StandardMaterial3D).albedo_color
			var nm: Material = pick.call(c)
			if nm:
				mi.set_surface_override_material(i, nm)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Street furniture from Quaternius' Modular Street kit (CC0): lamp posts,
## road signs, traffic lights. Poles get worn painted metal, lamps glow.
static func street_model(kind: String, scl := 1.0) -> Node3D:
	var m := model("res://assets/models/street/%s.fbx" % kind)
	if m == null:
		return null
	var root := Node3D.new()
	m.scale = Vector3.ONE * scl
	root.add_child(m)
	restyle(m, func(c: Color) -> Material:
		if c.r > 0.75 and c.g > 0.6 and c.b < 0.3:
			return Mats.glow(Color(1.0, 0.75, 0.4), 2.5)           # bulb
		if c.r > c.g * 1.8:
			return painted("sign_red", c.darkened(0.15), c.darkened(0.4), {"grime": 0.6, "roughness_base": 0.5})
		if c.r > 0.7 and c.g > 0.7 and c.b < 0.35:
			return painted("sign_yellow", c.darkened(0.1), c.darkened(0.35), {"grime": 0.6, "roughness_base": 0.5})
		if c.get_luminance() > 0.7 and not kind.begins_with("Traffic"):
			return painted("sign_white", c.darkened(0.1), c.darkened(0.3), {"grime": 0.5, "roughness_base": 0.5})
		return Mats.metal(c.darkened(0.15)))
	return root


## Farm buildings and machinery from Quaternius' Farm Buildings kit (CC0).
## Red boards get the plank-siding texture, white trim painted wood, grey roofs
## corrugated iron.
static func farm_model(kind: String, scl := 1.0) -> Node3D:
	var m := model("res://assets/models/farm/%s.fbx" % kind)
	if m == null:
		return null
	var root := Node3D.new()
	m.scale = Vector3.ONE * scl
	root.add_child(m)
	restyle(m, func(c: Color) -> Material:
		var lum := c.get_luminance()
		if c.r > c.g * 1.6 and c.r > 0.35:
			return Mats.clapboard(c.darkened(0.15))     # barn red
		if lum > 0.7:
			return Mats.wood(Color(0.78, 0.75, 0.68))  # white trim
		if absf(c.r - c.g) < 0.05 and absf(c.g - c.b) < 0.05:
			return painted("corrugated", c.darkened(0.2), c.darkened(0.45), {"grime": 0.7}) if lum < 0.4 else Mats.metal(c.darkened(0.15))
		return Mats.wood(c.darkened(0.1)))
	return root


## A school bus run off the road: yellow body on a dark skirt, a row of
## windows (a few smashed), black bumpers, six wheels, hood at the front.
static func bus(_d: Dictionary) -> Node3D:
	var root := Node3D.new()
	var b := body(root)
	var shell := Node3D.new()
	shell.rotation_degrees = Vector3(0, 0, 6)
	root.add_child(shell)
	var paint := painted("bus_paint", Color(0.72, 0.52, 0.12), Color(0.45, 0.3, 0.08), {"grime": 0.85, "roughness_base": 0.7, "metallic": 0.2})
	var glass := painted("car_glass", Color(0.05, 0.06, 0.07), Color(0.12, 0.13, 0.12), {"roughness_base": 0.12, "grime": 0.7, "snow_cover": 0.2})
	var black := Mats.dark()
	# body: lower skirt, main box, rounded-ish roof
	box(shell, Vector3(2.5, 0.5, 9.6), Vector3(0, 0.75, -0.6), black)
	box(shell, Vector3(2.5, 1.9, 9.6), Vector3(0, 1.95, -0.6), paint)
	box(shell, Vector3(2.3, 0.22, 9.5), Vector3(0, 2.98, -0.6), paint)
	box(shell, Vector3(2.1, 0.12, 9.4), Vector3(0, 3.12, -0.6), paint)
	# hood and grille at the front (+Z)
	box(shell, Vector3(2.3, 1.1, 1.6), Vector3(0, 1.25, 5.0), paint)
	box(shell, Vector3(1.4, 0.7, 0.06), Vector3(0, 1.2, 5.82), black)
	box(shell, Vector3(2.6, 0.25, 0.25), Vector3(0, 0.7, 5.9), black)
	box(shell, Vector3(2.6, 0.25, 0.25), Vector3(0, 0.7, -5.45), black)
	# windscreen and side windows
	box(shell, Vector3(2.2, 0.9, 0.06), Vector3(0, 2.35, 4.21), glass)
	for side in [-1.0, 1.0]:
		for i in 8:
			box(shell, Vector3(0.06, 0.75, 0.95), Vector3(side * 1.26, 2.35, 3.4 - i * 1.15), glass)
		# black rub rails along the sides
		box(shell, Vector3(0.05, 0.08, 9.6), Vector3(side * 1.27, 1.55, -0.6), black)
		box(shell, Vector3(0.05, 0.08, 9.6), Vector3(side * 1.27, 1.25, -0.6), black)
	# wheels
	for z in [3.6, -3.4, -4.4]:
		for side in [-1.0, 1.0]:
			cyl(shell, 0.5, 0.5, 0.35, Vector3(side * 1.12, 0.5, z), black, Vector3(0, 0, 90), 16)
	col_box(b, Vector3(2.7, 3.1, 11.4), Vector3(0, 1.55, 0))
	label3d(shell, "WRENFIELD SCHOOL DIST.", Vector3(1.29, 1.75, -0.6), 40, Color(0.08, 0.08, 0.08)).rotation_degrees = Vector3(0, 90, 0)
	return root


static func barricade(_d: Dictionary) -> Node3D:
	var root := Node3D.new()
	var b := body(root)
	var r := rng_for(31)
	for i in 7:
		var x := -6.0 + i * 2.0
		box(root, Vector3(1.8, r.randf_range(1.0, 2.2), 0.6), Vector3(x, 0.8, r.randf_range(-0.4, 0.4)), Mats.old_wood(), Vector3(r.randf_range(-10, 10), r.randf_range(-20, 20), r.randf_range(-15, 15)))
	for i in 4:
		cyl(root, 0.45, 0.45, 1.1, Vector3(-5 + i * 3.3, 0.55, 1.0), Mats.metal(Color(0.3, 0.25, 0.18)), Vector3.ZERO, 10)
	col_box(b, Vector3(14, 2.0, 1.4), Vector3(0, 1.0, 0))
	return root


static func fence(from: Vector2, to: Vector2, stone_wall := false) -> Node3D:
	var root := Node3D.new()
	var b := body(root)
	var dir := to - from
	var length := dir.length()
	var ang := rad_to_deg(atan2(dir.x, dir.y))
	var mid := (from + to) / 2
	var n := maxi(2, int(length / 2.2))
	var r := rng_for(int(from.x * 31 + to.y * 17))
	if stone_wall:
		var sm := Mats.stone(Color(0.38, 0.37, 0.34))
		var seg := Node3D.new()
		seg.position = Vector3(mid.x, 0, mid.y)
		seg.rotation_degrees.y = ang
		root.add_child(seg)
		box(seg, Vector3(0.8, 1.3, length), Vector3(0, 0.65, 0), sm)
		box(seg, Vector3(0.95, 0.2, length), Vector3(0, 1.35, 0), Mats.stone(Color(0.32, 0.33, 0.3)))
		col_box(b, Vector3(0.8, 1.6, length), Vector3(mid.x, 0.8, mid.y), Vector3(0, ang, 0))
		return root
	var wm := Mats.old_wood()
	for i in n + 1:
		var p := from.lerp(to, float(i) / n)
		box(root, Vector3(0.18, 1.4, 0.18), Vector3(p.x, 0.7, p.y), wm, Vector3(r.randf_range(-6, 6), 0, r.randf_range(-6, 6)))
	var rail := Node3D.new()
	rail.position = Vector3(mid.x, 0, mid.y)
	rail.rotation_degrees.y = ang
	root.add_child(rail)
	box(rail, Vector3(0.08, 0.14, length), Vector3(0, 1.1, 0), wm)
	box(rail, Vector3(0.08, 0.14, length), Vector3(0, 0.6, 0), wm, Vector3(r.randf_range(-2, 2), 0, 0))
	col_box(b, Vector3(0.3, 1.4, length), Vector3(mid.x, 0.7, mid.y), Vector3(0, ang, 0))
	return root


static func road(from: Vector2, to: Vector2, width: float, style: String) -> Node3D:
	var root := Node3D.new()
	var dir := to - from
	var mid := (from + to) / 2
	var yaw := rad_to_deg(atan2(dir.x, dir.y))
	var kind := "dirt_road" if style == "dirt" else ("asphalt_town" if style == "town" else "asphalt")
	# crossing roads sit a few mm apart so their surfaces never z-fight
	var lift := 0.004 if absf(dir.x) > absf(dir.y) else 0.0
	var seg := box(root, Vector3(width, 0.04, dir.length()), Vector3(mid.x, 0.02 + lift, mid.y), Mats.surface(kind), Vector3(0, yaw, 0))
	seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# crumbling asphalt edges, dirt tracks fray into the verge
	var rag := 0.9 if style == "dirt" else 0.3
	Mats.edges(seg, Vector4(rag, rag, 0, 0))
	if style != "dirt" and width > 5:
		var n := int(dir.length() / 6)
		var paint := Mats.surface("paint_yellow")
		for i in n:
			var p := from.lerp(to, (i + 0.5) / n)
			var dash := box(root, Vector3(0.16, 0.045, 2.5), Vector3(p.x, 0.03 + lift, p.y), paint, Vector3(0, yaw, 0))
			dash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


## Curbs and sidewalks (town) or gravel shoulders and edge lines (country)
## along a road. Where another road crosses, the strip stops: at the other
## carriageway, and for earlier roads also at its sidewalks, so corners are
## paved once (no flicker from two slabs in one place). Sidewalks are jointed
## slabs with a concrete gutter at the curb and dirt and grass over their
## outer edge; shoulders are wider-than-drawn gravel cut ragged by the shader
## so the verge wanders and loose stones spill into the grass.
static func road_edges(from: Vector2, to: Vector2, width: float, sidewalk: float, shoulder: float, roads: Array, me: int) -> Node3D:
	var root := Node3D.new()
	var dir := (to - from).normalized()
	var side := Vector2(-dir.y, dir.x)
	var length := from.distance_to(to)
	var yaw := rad_to_deg(atan2(dir.x, dir.y))
	var lift := 0.004 if absf(dir.x) > absf(dir.y) else 0.0
	var walk := Mats.surface("sidewalk")
	var gutter := Mats.surface("concrete")
	var curb := Mats.painted("curb", Color(0.55, 0.53, 0.49), Color(0.36, 0.34, 0.31), {"grime": 0.6, "roughness_base": 0.9})
	var gravel := Mats.surface("gravel")
	var line := Mats.surface("paint_white")
	var edge := sidewalk if sidewalk > 0.0 else shoulder
	for sgn in [-1.0, 1.0]:
		var off := width / 2.0 + edge / 2.0
		# local +x of a strip points to -side, so the outer edge is +x on the
		# -1 side and -x on the +1 side
		var outer := Vector4(1, 0, 0, 0) if sgn < 0.0 else Vector4(0, 1, 0, 0)
		# walk along this strip in 0.5 m steps, cutting it where roads cross
		var runs: Array = []
		var start := -1.0
		var t := 0.0
		while t <= length + 0.001:
			var p: Vector2 = from + dir * t + side * sgn * off
			var free := true
			for j in roads.size():
				if j == me:
					continue
				var rj: Array = roads[j]
				var reach: float = rj[2] if (j < me and sidewalk > 0.0) else rj[3]
				if _seg_dist(p, rj[0], rj[1]) < reach:
					free = false
			if free and start < 0.0:
				start = t
			elif not free and start >= 0.0:
				runs.append([start, t])
				start = -1.0
			t += 0.5
		if start >= 0.0:
			runs.append([start, length])
		for rn in runs:
			var l: float = rn[1] - rn[0]
			if l < 0.6:
				continue
			var c: Vector2 = from + dir * ((rn[0] + rn[1]) / 2.0)
			if sidewalk > 0.0:
				var sc: Vector2 = c + side * sgn * (width / 2.0 + sidewalk / 2.0)
				var slab := box(root, Vector3(sidewalk, 0.1, l), Vector3(sc.x, 0.05, sc.y), walk, Vector3(0, yaw, 0))
				slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				Mats.edges(slab, outer * 0.18)
				var cc: Vector2 = c + side * sgn * (width / 2.0 + 0.12)
				box(root, Vector3(0.24, 0.16, l), Vector3(cc.x, 0.08, cc.y), curb, Vector3(0, yaw, 0))
				# concrete gutter pan along the curb hides the crumbling road edge
				var gp: Vector2 = c + side * sgn * (width / 2.0 - 0.22)
				var gm := box(root, Vector3(0.44, 0.012, l), Vector3(gp.x, 0.043, gp.y), gutter, Vector3(0, yaw, 0))
				gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				# drawn width plus 0.4 m under the road and 0.7 m into the verge;
				# the shader eats the outer part back to an irregular edge
				var gw := shoulder + 1.1
				var gc: Vector2 = c + side * sgn * (width / 2.0 - 0.4 + gw / 2.0)
				var g := box(root, Vector3(gw, 0.03, l), Vector3(gc.x, 0.012, gc.y), gravel, Vector3(0, yaw, 0))
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				Mats.edges(g, outer * (shoulder * 0.55 + 0.7))
				var lc: Vector2 = c + side * sgn * (width / 2.0 - 0.3)
				var ln := box(root, Vector3(0.14, 0.045, l), Vector3(lc.x, 0.03 + lift, lc.y), line, Vector3(0, yaw, 0))
				ln.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## A paved lot: a shop forecourt or a parking lot (size, "surface": asphalt or
## concrete, "stalls": painted bays along the far edge).
static func lot(d: Dictionary) -> Node3D:
	var root := Node3D.new()
	var sz: Array = d.get("size", [12, 8])
	var w := float(sz[0])
	var dp := float(sz[1])
	var conc: bool = d.get("surface", "asphalt") == "concrete"
	var m := Mats.surface("concrete" if conc else "asphalt_lot")
	# a little oversize: the ragged shader edge eats back to about the drawn size
	var rag := 0.3 if conc else 0.45
	var slab := box(root, Vector3(w + rag, 0.06, dp + rag), Vector3(0, 0.03, 0), m)
	slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Mats.edges(slab, Vector4(rag, rag, rag, rag))
	var n := int(d.get("stalls", 0))
	if n > 0:
		var line := Mats.surface("paint_white")
		var bay := w / n
		for i in n + 1:
			var x := -w / 2.0 + i * bay
			var ln := box(root, Vector3(0.12, 0.065, 4.8), Vector3(clampf(x, -w / 2 + 0.1, w / 2 - 0.1), 0.035, -dp / 2.0 + 2.6), line)
			ln.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


static func plaza(d: Dictionary) -> Node3D:
	var root := Node3D.new()
	var sz: Array = d.get("size", [20, 20])
	var p := box(root, Vector3(float(sz[0]) + 0.3, 0.05, float(sz[1]) + 0.3), Vector3(0, 0.025, 0), Mats.surface("pavers"))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Mats.edges(p, Vector4(0.35, 0.35, 0.35, 0.35))
	return root


# ====================================================================== small props

static func lamp(_d: Dictionary, shadows := true) -> Node3D:
	var root := Node3D.new()
	var b := body(root)
	var lx := 0.8
	var kit := street_model("Streetlight_Single", 4.0)
	if kit:
		root.add_child(kit)
		lx = 0.0
	else:
		cyl(root, 0.08, 0.12, 4.2, Vector3(0, 2.1, 0), Mats.metal(Color(0.15, 0.15, 0.14)))
		box(root, Vector3(0.9, 0.08, 0.08), Vector3(0.4, 4.1, 0), Mats.metal(Color(0.15, 0.15, 0.14)))
		box(root, Vector3(0.35, 0.4, 0.35), Vector3(0.8, 3.85, 0), Mats.glow(Color(1.0, 0.7, 0.35), 2.5))
	col_cyl(b, 0.15, 4.2, Vector3(0, 2.1, 0))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.68, 0.38)
	l.light_energy = 1.6
	l.omni_range = 9.0
	l.shadow_enabled = shadows
	l.position = Vector3(lx, 3.6, 0)
	l.add_to_group("night_light")
	l.add_to_group("flicker")
	root.add_child(l)
	return root


static func fire_barrel(_d: Dictionary, particles := 1.0) -> Node3D:
	var root := Node3D.new()
	var b := body(root)
	cyl(root, 0.42, 0.4, 1.0, Vector3(0, 0.5, 0), Mats.metal(Color(0.25, 0.15, 0.08)))
	col_cyl(b, 0.45, 1.0, Vector3(0, 0.5, 0))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.5, 0.2)
	l.light_energy = 2.2
	l.omni_range = 8.0
	l.shadow_enabled = true
	l.position = Vector3(0, 1.6, 0)
	l.add_to_group("flicker")
	root.add_child(l)
	root.add_child(fire_particles(Vector3(0, 1.0, 0), 0.35, particles))
	return root


static func fire_particles(pos: Vector3, radius: float, density := 1.0) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(8, int(40 * density))
	p.lifetime = 0.9
	p.position = pos
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = Vector3.UP
	pm.spread = 12
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 1.8
	pm.gravity = Vector3(0, 1.2, 0)
	pm.scale_min = 0.25
	pm.scale_max = 0.55
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.75, 0.3, 1.0))
	grad.add_point(0.5, Color(0.9, 0.3, 0.08, 0.8))
	grad.set_color(grad.get_point_count() - 1, Color(0.15, 0.1, 0.08, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.vertex_color_use_as_albedo = true
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.albedo_texture = _soft_dot()
	q.material = qm
	p.draw_pass_1 = q
	return p


static var _dot: Texture2D

static func _soft_dot() -> Texture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_dot = t
	return _dot


static func graves(d: Dictionary) -> Node3D:
	var root := Node3D.new()
	var n := int(d.get("count", 6))
	var spread: Array = d.get("spread", [8, 4])
	var r := rng_for(n * 77 + int(spread[0]))
	var cols := int(ceil(sqrt(n * float(spread[0]) / maxf(1.0, float(spread[1])))))
	var b := body(root)
	for i in n:
		var cx := i % cols
		var cz := i / cols
		var x := -float(spread[0]) / 2 + (cx + 0.5) * float(spread[0]) / cols + r.randf_range(-0.4, 0.4)
		var z := -float(spread[1]) / 2 + cz * 2.6 + r.randf_range(-0.3, 0.3)
		var kind := r.randi() % 3
		var sm := Mats.stone(Color(0.45, 0.45, 0.42).darkened(r.randf() * 0.3))
		var tilt := Vector3(r.randf_range(-12, 12), r.randf_range(-10, 10), r.randf_range(-10, 10))
		match kind:
			0:
				box(root, Vector3(0.9, 1.1, 0.2), Vector3(x, 0.5, z), sm, tilt)
				sphere(root, 0.45, Vector3(x, 1.05, z), sm, Vector3(1, 0.5, 0.25), 8)
			1:
				box(root, Vector3(0.18, 1.5, 0.18), Vector3(x, 0.7, z), sm, tilt)
				box(root, Vector3(0.8, 0.18, 0.18), Vector3(x, 1.1, z), sm, tilt)
			_:
				box(root, Vector3(0.7, 0.8, 0.25), Vector3(x, 0.35, z), sm, tilt)
		# disturbed earth
		var mound := box(root, Vector3(1.0, 0.15, 2.0), Vector3(x, 0.05, z + 1.2), Mats.painted("earth", Color(0.22, 0.16, 0.11), Color(0.12, 0.1, 0.08), {"grime": 0.2, "snow_cover": 1.0}))
		mound.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if r.randf() < 0.25:
			box(root, Vector3(1.0, 0.6, 2.0), Vector3(x, -0.1, z + 1.2), Mats.dark())  # open grave
		col_box(b, Vector3(0.9, 1.2, 0.3), Vector3(x, 0.6, z))
	return root


static func scarecrow(_d: Dictionary) -> Node3D:
	var root := Node3D.new()
	cyl(root, 0.07, 0.07, 2.8, Vector3(0, 1.4, 0), Mats.old_wood())
	box(root, Vector3(1.8, 0.1, 0.1), Vector3(0, 2.1, 0), Mats.old_wood())
	box(root, Vector3(0.7, 0.9, 0.35), Vector3(0, 1.75, 0), Mats.cloth(Color(0.35, 0.3, 0.22)))
	sphere(root, 0.28, Vector3(0, 2.55, 0), Mats.cloth(Color(0.55, 0.48, 0.32)))
	cyl(root, 0.15, 0.45, 0.35, Vector3(0, 2.85, 0), Mats.cloth(Color(0.25, 0.2, 0.12)))
	box(root, Vector3(0.6, 0.5, 0.25), Vector3(-0.75, 1.9, 0), Mats.cloth(Color(0.3, 0.26, 0.2)), Vector3(0, 0, 70))
	box(root, Vector3(0.6, 0.5, 0.25), Vector3(0.75, 1.9, 0), Mats.cloth(Color(0.3, 0.26, 0.2)), Vector3(0, 0, -70))
	return root


static func hay(_d: Dictionary) -> Node3D:
	var root := Node3D.new()
	var b := body(root)
	cyl(root, 0.75, 0.75, 1.3, Vector3(0, 0.75, 0), Mats.painted("hay", Color(0.6, 0.5, 0.25), Color(0.4, 0.33, 0.15), {"noise_scale": 2.5, "grime": 0.4}), Vector3(0, 0, 90), 12)
	col_cyl(b, 0.8, 1.4, Vector3(0, 0.75, 0))
	return root


static func crops(d: Dictionary, density := 1.0) -> Node3D:
	var root := Node3D.new()
	var sz: Array = d.get("size", [10, 8])
	var r := rng_for(int(sz[0]) * 11 + int(sz[1]))
	var rows := int(float(sz[1]) / 1.2)
	var em := Mats.painted("furrow", Color(0.2, 0.15, 0.1), Color(0.13, 0.1, 0.07), {"grime": 0.2})
	var fm := Mats.foliage(Color(0.34, 0.36, 0.14))
	var stalk := Mats.painted("stalk", Color(0.5, 0.42, 0.22), Color(0.3, 0.25, 0.14), {"foliage": 0.35})
	for i in rows:
		var z := -float(sz[1]) / 2 + (i + 0.5) * 1.2
		var row := box(root, Vector3(float(sz[0]), 0.25, 0.6), Vector3(0, 0.08, z), em)
		row.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var n := int(float(sz[0]) * 0.9 * density)
		for k in n:
			var x := -float(sz[0]) / 2 + (k + 0.5) * float(sz[0]) / maxi(n, 1)
			if r.randf() < 0.5:
				cyl(root, 0.03, 0.05, 1.4, Vector3(x, 0.7, z), stalk, Vector3(r.randf_range(-15, 15), 0, r.randf_range(-15, 15)), 4)
			else:
				sphere(root, 0.3, Vector3(x, 0.3, z), fm, Vector3(1, 0.7, 1), 6)
	return root


static func bodies(d: Dictionary) -> Node3D:
	var root := Node3D.new()
	var n := int(d.get("count", 4))
	var r := rng_for(n * 991 + int(d.get("pos", [0, 0])[0]))
	for i in n:
		var p := Vector3(r.randf_range(-4, 4), 0.15, r.randf_range(-4, 4))
		var c := Color(r.randf_range(0.15, 0.4), r.randf_range(0.12, 0.3), r.randf_range(0.1, 0.25))
		var holder := Node3D.new()
		holder.position = p
		holder.rotation_degrees.y = r.randf() * 360
		root.add_child(holder)
		# a real character body, played into its death pose once it's in the world
		var rig := HumanoidRig.new()
		rig.position.y = -0.15
		holder.add_child(rig)
		rig.build({"cloth": "#" + c.to_html(false), "skin": "#7a7466"}, r.randf() < 0.5, 1.0, r.randi())
		rig.tree_entered.connect(func(): rig.die.call_deferred(), CONNECT_ONE_SHOT)
		# a blood decal under the body (kit), else painted splats
		var decal := zkit("blood_%d" % r.randi_range(1, 3))
		if decal:
			decal.position = Vector3(0, -0.11, 0.2)
			decal.rotation_degrees.y = r.randf() * 360.0
			decal.scale = Vector3.ONE * r.randf_range(0.6, 0.9)
			holder.add_child(decal)
			continue
		for k in r.randi_range(2, 4):
			var rad := 0.55 if k == 0 else r.randf_range(0.15, 0.32)
			var off := Vector3(0, 0, 0.3) if k == 0 else Vector3(r.randf_range(-0.7, 0.7), 0, r.randf_range(-0.4, 1.1))
			var pool := sphere(holder, rad, off + Vector3(0, -0.13 + k * 0.002, 0), Mats.blood(), Vector3(r.randf_range(0.8, 1.3), 0.02, r.randf_range(0.8, 1.4)), 16)
			pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


static func sign_post(d: Dictionary) -> Node3D:
	var root := Node3D.new()
	cyl(root, 0.07, 0.08, 2.4, Vector3(0, 1.2, 0), Mats.old_wood())
	box(root, Vector3(2.4, 1.0, 0.08), Vector3(0, 2.0, 0), Mats.wood(Color(0.32, 0.26, 0.18)), Vector3(0, 0, randf_range(-4, 4)))
	label3d(root, str(d.get("text", "")), Vector3(0, 2.0, 0.06), 34, Color(0.88, 0.85, 0.75))
	# the post is solid (the board is overhead, so only the post blocks)
	col_cyl(body(root), 0.2, 2.4, Vector3(0, 1.2, 0))
	return root


# ====================================================================== nature

## CC0 Quaternius glTF models (assets/models/...), cached per path.
static var _scenes: Dictionary = {}
static var _leaf_mats: Dictionary = {}


static func model(path: String) -> Node3D:
	if not _scenes.has(path):
		_scenes[path] = load(path) if ResourceLoader.exists(path) else null
	var ps: PackedScene = _scenes[path]
	return ps.instantiate() if ps else null


static func nature(name: String, r: RandomNumberGenerator, scale_range := Vector2(0.9, 1.15)) -> Node3D:
	var m := model("res://assets/models/nature/%s.gltf" % name)
	if m == null:
		return null
	var root := Node3D.new()
	root.add_child(m)
	m.scale = Vector3.ONE * r.randf_range(scale_range.x, scale_range.y)
	_season_tint(m)
	return root


## Leaves follow the season's foliage colour (green, then rust, then bare), with
## each tree a little different: autumn mixes orange, red, gold and late green.
static func _season_tint(n: Node) -> void:
	var fol: Color = Content.color(GameState.season().get("foliage", "#5a7a2a")) if GameState.has_method("season") else Color(0.35, 0.48, 0.16)
	var sname: String = str(GameState.season().get("name", "")) if GameState.has_method("season") else ""
	var hue := fol.h
	if sname.begins_with("Autumn"):
		hue = [0.07, 0.03, 0.11, 0.0, 0.2][randi() % 5]
	else:
		hue = fposmod(hue + randf_range(-0.035, 0.035), 1.0)
	var variant := 0 if sname.begins_with("Autumn") else randi() % 3
	var tint := Color.from_hsv(hue, clampf(fol.s * 1.25 + 0.15, 0.35, 0.8), clampf(fol.v * 1.15 + randf_range(-0.06, 0.06), 0.3, 0.8))
	if sname.begins_with("Winter"):
		tint = Color.from_hsv(fol.h, 0.12, 0.45)
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = c
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat is BaseMaterial3D and ("Leaf" in mat.resource_name or "Leaves" in mat.resource_name or "Grass" in mat.resource_name):
				var col := tint
				if "Grass" in mat.resource_name:
					# grass stays grassy: green, straw-gold in autumn, grey-green in winter
					col = Color.from_hsv(0.13 if sname.begins_with("Autumn") else 0.24, 0.45 if not sname.begins_with("Winter") else 0.15, 0.55)
				var k := "%s|%s|%d" % [mat.resource_name, col.to_html(), variant]
				if not _leaf_mats.has(k):
					var d: BaseMaterial3D = mat.duplicate()
					d.albedo_color = Color(col.r, col.g, col.b, 1.0) * 1.35
					d.albedo_color.a = 1.0
					_leaf_mats[k] = d
				mi.set_surface_override_material(i, _leaf_mats[k])


static func tree(r: RandomNumberGenerator, leaf_density: float, kind := "tree") -> Node3D:
	var pick := ""
	if kind == "dead_tree" or leaf_density < 0.15 or r.randf() > leaf_density + 0.3:
		pick = ("DeadTree_%d" if r.randf() < 0.6 else "TwistedTree_%d") % r.randi_range(1, 5)
	elif kind == "orchard":
		pick = "TwistedTree_%d" % r.randi_range(1, 5)
	else:
		pick = ("CommonTree_%d" if r.randf() < 0.7 else "TwistedTree_%d") % r.randi_range(1, 5)
	var mt := nature(pick, r, Vector2(0.6, 0.8) if kind == "orchard" else Vector2(0.9, 1.3))
	if mt == null:
		mt = _tree_procedural(r, leaf_density, kind)
	mt.add_to_group("tree")   # the camera fade clears a canopy over the player
	return mt


static func _tree_procedural(r: RandomNumberGenerator, leaf_density: float, kind := "tree") -> Node3D:
	var root := Node3D.new()
	var h := r.randf_range(4.5, 8.0) if kind != "orchard" else r.randf_range(2.6, 3.6)
	var trunk_r := r.randf_range(0.18, 0.35) if kind != "orchard" else 0.14
	cyl(root, trunk_r * 0.6, trunk_r, h, Vector3(0, h / 2, 0), Mats.bark(), Vector3(r.randf_range(-4, 4), 0, r.randf_range(-4, 4)), 7)
	# branches
	for i in r.randi_range(3, 5):
		var a := r.randf() * 360
		var bl := r.randf_range(1.2, 2.4) * (0.6 if kind == "orchard" else 1.0)
		var by := h * r.randf_range(0.5, 0.85)
		var br := Node3D.new()
		br.position = Vector3(0, by, 0)
		br.rotation_degrees = Vector3(0, a, r.randf_range(40, 65))
		root.add_child(br)
		cyl(br, 0.04, trunk_r * 0.45, bl, Vector3(0, bl / 2, 0), Mats.bark(), Vector3.ZERO, 5)
	if leaf_density > 0.02 and kind != "dead_tree":
		var fm := Mats.foliage()
		var clumps := int(r.randi_range(4, 7) * clampf(leaf_density + 0.2, 0.3, 1.2))
		for i in clumps:
			var cr := r.randf_range(1.1, 2.0) * (0.6 if kind == "orchard" else 1.0)
			var cp := Vector3(r.randf_range(-1.5, 1.5), h * r.randf_range(0.7, 1.05), r.randf_range(-1.5, 1.5)) * Vector3(0.7 if kind == "orchard" else 1.0, 1, 0.7 if kind == "orchard" else 1.0)
			sphere(root, cr * clampf(leaf_density, 0.45, 1.0), cp, fm, Vector3(1, 0.8, 1), 8)
	return root


static func pine(r: RandomNumberGenerator) -> Node3D:
	var mt := nature("Pine_%d" % r.randi_range(1, 5), r, Vector2(0.9, 1.4))
	if mt:
		mt.add_to_group("tree")
		return mt
	var root := Node3D.new()
	root.add_to_group("tree")
	var h := r.randf_range(6.0, 11.0)
	cyl(root, 0.12, 0.3, h * 0.4, Vector3(0, h * 0.2, 0), Mats.bark(), Vector3.ZERO, 6)
	var pm := Mats.painted("pine", Color(0.12, 0.2, 0.13), Color(0.08, 0.13, 0.1), {"foliage": 0.15, "grime": 0.1, "noise_scale": 1.3, "snow_cover": 1.4})
	var tiers := r.randi_range(3, 5)
	for i in tiers:
		var t := float(i) / tiers
		var rad := lerpf(2.4, 0.7, t) * r.randf_range(0.85, 1.1)
		var th := h * 0.38
		cyl(root, 0.0, rad, th, Vector3(0, h * 0.25 + t * h * 0.6 + th / 2, 0), pm, Vector3(r.randf_range(-3, 3), r.randf() * 90, 0), 8)
	return root


static func rock(r: RandomNumberGenerator) -> Node3D:
	var s := r.randf_range(0.5, 1.8)
	var mt := nature("Rock_Medium_%d" % r.randi_range(1, 3), r, Vector2(s * 0.7, s * 0.9))
	if mt:
		if s > 1.0:
			col_cyl(body(mt), s * 0.9, s, Vector3(0, s * 0.3, 0))
		return mt
	var root := Node3D.new()
	var rm := Mats.stone(Color(0.36, 0.35, 0.33).lightened(r.randf() * 0.1))
	sphere(root, s, Vector3(0, s * 0.25, 0), rm, Vector3(r.randf_range(0.9, 1.6), r.randf_range(0.45, 0.8), r.randf_range(0.9, 1.4)), 7)
	if r.randf() < 0.5:
		sphere(root, s * 0.5, Vector3(s * 0.8, s * 0.1, s * 0.3), rm, Vector3(1.2, 0.6, 1.0), 6)
	if s > 1.0:
		var b := body(root)
		col_cyl(b, s * 1.1, s, Vector3(0, s * 0.3, 0))
	# moss
	sphere(root, s * 0.7, Vector3(0, s * 0.5, 0), Mats.painted("moss", Color(0.22, 0.28, 0.12), Color(0.15, 0.18, 0.08), {"foliage": 0.5}), Vector3(1.2, 0.2, 1.0), 6)
	return root


static func bush(r: RandomNumberGenerator, leaf_density: float) -> Node3D:
	if leaf_density > 0.05:
		var names := ["Bush_Common", "Bush_Common", "Fern_1", "Plant_1_Big", "Plant_7_Big"]
		var mt := nature(names[r.randi() % names.size()], r, Vector2(0.8, 1.3))
		if mt:
			return mt
	var root := Node3D.new()
	var fm := Mats.foliage(Color(0.24, 0.3, 0.13))
	var twig := Mats.bark()
	for i in r.randi_range(2, 4):
		var rad := r.randf_range(0.5, 1.0)
		if leaf_density > 0.05:
			sphere(root, rad, Vector3(r.randf_range(-0.6, 0.6), rad * 0.6, r.randf_range(-0.6, 0.6)), fm, Vector3(1, 0.8 * clampf(leaf_density + 0.3, 0.5, 1.0), 1), 7)
		else:
			for k in 4:
				cyl(root, 0.01, 0.03, 1.0, Vector3(r.randf_range(-0.5, 0.5), 0.5, r.randf_range(-0.5, 0.5)), twig, Vector3(r.randf_range(-35, 35), 0, r.randf_range(-35, 35)), 4)
	return root


const CLUTTER := ["Barrel", "Bucket_Wooden_1", "Bucket_Metal", "FarmCrate_Empty", "Crate_Wooden", "Bag", "Pot_1", "Vase_Rubble_Medium", "Stool", "Chair_1"]


## Street junk from Quaternius' Zombie Apocalypse kit (CC0, textured).
const ZKIT := "res://assets/models/zkit/"
const ZKIT_JUNK := ["trash_bag_1", "trash_bag_2", "trash_bag_1", "traffic_cone_1", "traffic_cone_2", "cinder_block",
	"pallet", "pallet_broken", "barrel", "wheel", "wheels_stack", "pipes", "plastic_barrier"]


## A Zombie Apocalypse kit model, slightly dulled to sit with the painted look.
static func zkit(name: String) -> Node3D:
	var m := model(ZKIT + name + ".glb")
	if m == null:
		return null
	var root := Node3D.new()
	root.add_child(m)
	_weather(m, Color(0.45, 0.32, 0.3) if name.begins_with("blood") else Color(0.74, 0.7, 0.64))
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if name.begins_with("blood"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


static var _weathered: Dictionary = {}


## The kit's bright, clean colours, dulled and roughened so they sit in a dead
## town: each textured material gets a darker, desaturating tint (cached).
static func _weather(m: Node, tint: Color) -> void:
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.get_active_material(i)
			if not (src is StandardMaterial3D):
				continue
			var key := "%d|%s" % [src.get_instance_id(), tint.to_html()]
			if not _weathered.has(key):
				var dm: StandardMaterial3D = src.duplicate()
				dm.albedo_color = dm.albedo_color * tint
				dm.roughness = maxf(dm.roughness, 0.85)
				dm.metallic_specular = 0.25
				_weathered[key] = dm
			mi.set_surface_override_material(i, _weathered[key])


static func debris(r: RandomNumberGenerator) -> Node3D:
	if r.randf() < 0.6:
		var zm := zkit(ZKIT_JUNK[r.randi() % ZKIT_JUNK.size()])
		if zm:
			zm.get_child(0).rotation_degrees.y = r.randf() * 360.0
			if r.randf() < 0.2:
				zm.get_child(0).rotation_degrees.x = 90.0   # knocked over
				zm.get_child(0).position.y = 0.2
			return zm
	if r.randf() < 0.45:
		var pm := prop_model(CLUTTER[r.randi() % CLUTTER.size()])
		if pm:
			if r.randf() < 0.3:
				pm.get_child(0).rotation_degrees = Vector3(r.randf_range(70, 90), 0, 0)  # knocked over
				pm.get_child(0).position.y = 0.25
			return pm
	var root := Node3D.new()
	match r.randi() % 6:
		0:
			box(root, Vector3(r.randf_range(1, 2.5), 0.08, 0.25), Vector3(0, 0.05, 0), Mats.old_wood(), Vector3(0, r.randf() * 180, 0))
		1:
			cyl(root, 0.4, 0.4, 0.25, Vector3(0, 0.12, 0), Mats.dark(), Vector3(90, r.randf() * 180, 0), 10)
		2:
			box(root, Vector3(0.6, 0.4, 0.4), Vector3(0, 0.2, 0), Mats.cloth(Color(0.3, 0.3, 0.32)), Vector3(0, r.randf() * 180, 0))
		3:
			sphere(root, 0.6, Vector3(0, -0.05, 0), Mats.painted("paper", Color(0.55, 0.52, 0.45), Color(0.3, 0.28, 0.24), {"grime": 0.7}), Vector3(1, 0.05, 1.3), 6)
		4:
			cyl(root, 0.3, 0.3, 0.9, Vector3(0, 0.3, 0), Mats.metal(Color(0.2, 0.25, 0.2)), Vector3(80, r.randf() * 180, 0), 8)
		_:
			sphere(root, 0.8, Vector3(0, -0.06, 0), Mats.blood(), Vector3(1.0, 0.03, 1.4), 8)
	return root


## Grass as a MultiMesh of small blade clusters.
static func grass_field(size: Vector2, density: float, avoid: Callable, seed_v: int) -> MultiMeshInstance3D:
	var r := rng_for(seed_v)
	var count := int(size.x * size.y * 0.5 * density)
	var mesh := _blade_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	var xforms := []
	for i in count:
		var p := Vector2(r.randf_range(-size.x / 2, size.x / 2), r.randf_range(-size.y / 2, size.y / 2))
		if avoid.call(p):
			continue
		var t := Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.6, 1.3)), Vector3(p.x, 0, p.y))
		xforms.append(t)
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = Mats.grass()
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst


static var _blades: ArrayMesh

static func _blade_mesh() -> ArrayMesh:
	if _blades:
		return _blades
	# a loose tuft of thin, curved blades (3 segments each)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := rng_for(5)
	for i in 16:
		var a := r.randf() * TAU
		var off := Vector3(r.randf_range(-0.3, 0.3), 0, r.randf_range(-0.3, 0.3))
		var h := r.randf_range(0.28, 0.62)
		var w := r.randf_range(0.018, 0.03)
		var side := Vector3(cos(a), 0, sin(a))
		var bend := Vector3(-sin(a), 0, cos(a)) * r.randf_range(0.08, 0.22)
		var pts: Array[Vector3] = []
		for k in 4:
			var t := k / 3.0
			pts.append(off + Vector3(0, h * t, 0) + bend * t * t)
		for k in 3:
			var w0 := w * (1.0 - k / 3.0)
			var w1 := w * (1.0 - (k + 1) / 3.0)
			var p0 := pts[k] - side * w0
			var p1 := pts[k] + side * w0
			var p2 := pts[k + 1] - side * w1
			var p3 := pts[k + 1] + side * w1
			st.set_normal(Vector3.UP)
			for v in [p0, p1, p3, p0, p3, p2]:
				st.add_vertex(v)
	_blades = st.commit()
	return _blades


# ====================================================================== homestead buildings

## Visual for a homestead plot at a given level. Level 0 is an empty or
## ruined plot. `building` toggles scaffolding.
static func homestead_building(id: String, level: int, constructing: bool) -> Node3D:
	var root := Node3D.new()
	var r := rng_for(hash(id))
	match id:
		"farmhouse":
			var walls := ["#6a5a48", "#5e5040", "#4e4a44"]
			root.add_child(house({"size": [12, 9], "height": 5.5, "wall": walls[clampi(level - 1, 0, 2)], "roof": "#3a2620", "porch": true, "boarded": level >= 2}))
			if level >= 3:
				for x in [-6.2, 6.2]:
					box(root, Vector3(0.2, 3, 9.4), Vector3(x, 1.5, 0), Mats.metal(Color(0.3, 0.28, 0.25)))
		"palisade":
			pass  # built separately as a ring
		"watchtower":
			if level <= 0:
				_empty_plot(root, r)
			else:
				var h := 4.0 + level * 2.0
				var wm := Mats.wood()
				var b := body(root)
				for x in [-1.2, 1.2]:
					for z in [-1.2, 1.2]:
						cyl(root, 0.15, 0.18, h, Vector3(x, h / 2, z), wm, Vector3.ZERO, 6)
						col_cyl(b, 0.2, h, Vector3(x, h / 2, z))
				for i in int(h / 2):
					box(root, Vector3(2.6, 0.12, 0.12), Vector3(0, 1 + i * 2, 1.2), wm, Vector3(0, 0, 35 if i % 2 == 0 else -35))
				box(root, Vector3(3.4, 0.2, 3.4), Vector3(0, h, 0), wm)
				for side in 4:
					var rr := Node3D.new()
					rr.rotation_degrees.y = side * 90
					root.add_child(rr)
					box(rr, Vector3(3.4, 1.0, 0.12), Vector3(0, h + 0.6, 1.65), wm)
				if level >= 2:
					prism(root, Vector3(4.0, 1.6, 4.0), Vector3(0, h + 2.6, 0), Mats.roof(Color(0.25, 0.2, 0.15)))
					for x in [-1.6, 1.6]:
						for z in [-1.6, 1.6]:
							cyl(root, 0.08, 0.08, 1.8, Vector3(x, h + 1.0, z), wm)
				if level >= 3:
					var sl := SpotLight3D.new()
					sl.light_color = Color(1.0, 0.9, 0.7)
					sl.light_energy = 6.0
					sl.spot_range = 40
					sl.spot_angle = 22
					sl.position = Vector3(0, h + 1.2, 0)
					sl.rotation_degrees = Vector3(-35, 0, 0)
					sl.add_to_group("night_light")
					sl.add_to_group("searchlight")
					root.add_child(sl)
					box(root, Vector3(0.5, 0.5, 0.7), Vector3(0, h + 1.2, 0), Mats.glow(Color(1, 0.9, 0.7), 1.5))
		"well":
			var b := body(root)
			cyl(root, 1.1, 1.2, 0.9, Vector3(0, 0.45, 0), Mats.stone(), Vector3.ZERO, 10)
			col_cyl(b, 1.2, 1.0, Vector3(0, 0.5, 0))
			cyl(root, 0.9, 0.9, 0.05, Vector3(0, 0.75, 0), Mats.painted("water", Color(0.05, 0.08, 0.1), Color(0.02, 0.03, 0.04), {"roughness_base": 0.05, "snow_cover": 0.3}))
			for x in [-1.0, 1.0]:
				box(root, Vector3(0.15, 2.2, 0.15), Vector3(x, 1.1, 0), Mats.wood())
			prism(root, Vector3(2.6, 0.9, 1.6), Vector3(0, 2.6, 0), Mats.roof(Color(0.3, 0.2, 0.14)))
			if level >= 1:
				box(root, Vector3(0.3, 1.2, 0.3), Vector3(1.6, 0.6, 0.3), Mats.metal(Color(0.2, 0.3, 0.25)))
				box(root, Vector3(0.9, 0.08, 0.08), Vector3(1.6, 1.25, 0.3), Mats.metal(), Vector3(0, 0, 15))
			if level >= 2:
				cyl(root, 1.0, 1.0, 2.2, Vector3(-2.6, 1.1, 0.5), Mats.metal(Color(0.35, 0.32, 0.25)), Vector3.ZERO, 12)
				col_cyl(b, 1.0, 2.2, Vector3(-2.6, 1.1, 0.5))
		"garden":
			if level <= 0:
				for i in 6:
					sphere(root, r.randf_range(0.5, 0.9), Vector3(r.randf_range(-4, 4), 0.2, r.randf_range(-3, 3)), Mats.foliage(Color(0.25, 0.28, 0.12)), Vector3(1, 0.5, 1), 6)
			else:
				var beds := 2 + level * 2
				for i in beds:
					var z := -3.0 + i * 6.0 / maxi(beds - 1, 1)
					root.add_child(_bed_row(Vector3(0, 0, z), 7.0, r))
				if level >= 2:
					root.add_child(fence(Vector2(-4.5, -4), Vector2(4.5, -4)))
					root.add_child(fence(Vector2(-4.5, 4), Vector2(4.5, 4)))
					root.add_child(fence(Vector2(-4.5, -4), Vector2(-4.5, 4)))
				if level >= 3:
					for z in [-2.0, 2.0]:
						box(root, Vector3(3.0, 1.0, 1.4), Vector3(5.5, 0.5, z), Mats.painted("glass", Color(0.3, 0.35, 0.35), Color(0.2, 0.25, 0.25), {"roughness_base": 0.1, "grime": 0.6}))
		"smokehouse", "woodshed", "workshop", "infirmary", "bunkhouse":
			if level <= 0:
				_empty_plot(root, r, id)
			else:
				var cfg: Dictionary = {
					"smokehouse": {"size": [5, 4], "height": 3.5, "wall": "#4a3a2a", "roof": "#2a2420"},
					"woodshed": {"size": [6, 4], "height": 3.0, "wall": "#5a4630", "roof": "#2a2a24"},
					"workshop": {"size": [8, 6], "height": 4.0, "wall": "#5a5048", "roof": "#3a3a3a", "label": "WORKSHOP"},
					"infirmary": {"size": [8, 6], "height": 4.0, "wall": "#8a8478", "roof": "#3a3030", "label": "+"},
					"bunkhouse": {"size": [10, 7], "height": 4.5, "wall": "#5a4a3a", "roof": "#2a2420"},
				}[id]
				var dd: Dictionary = cfg.duplicate(true)
				dd["size"] = [float(cfg["size"][0]) * (1.0 + 0.15 * (level - 1)), float(cfg["size"][1]) * (1.0 + 0.1 * (level - 1))]
				dd["porch"] = false
				root.add_child(house(dd))
				if id == "smokehouse":
					root.add_child(smoke_particles(Vector3(0, 4.5, 0)))
				if id == "woodshed":
					for i in 3 + level * 2:
						cyl(root, 0.18, 0.18, 1.2, Vector3(-2.5 + (i % 5) * 0.4, 0.2 + (i / 5) * 0.35, 3.0), Mats.bark(), Vector3(90, 0, 0), 6)
					box(root, Vector3(0.6, 0.5, 0.6), Vector3(2.5, 0.25, 3.0), Mats.bark())
				if id == "infirmary":
					box(root, Vector3(1.2, 0.3, 0.05), Vector3(0, 3.2, float(dd["size"][1]) / 2 + 0.2), Mats.glow(Color(0.6, 0.05, 0.05), 0.4))
					box(root, Vector3(0.3, 1.2, 0.05), Vector3(0, 3.2, float(dd["size"][1]) / 2 + 0.2), Mats.glow(Color(0.6, 0.05, 0.05), 0.4))
	if constructing:
		root.add_child(scaffold(r, id))
	return root


static func _empty_plot(root: Node3D, r: RandomNumberGenerator, id := "") -> void:
	for x in [-2.5, 2.5]:
		for z in [-2.0, 2.0]:
			box(root, Vector3(0.12, 0.8, 0.12), Vector3(x, 0.4, z), Mats.old_wood(), Vector3(r.randf_range(-8, 8), 0, 0))
	var rope := Mats.painted("rope", Color(0.55, 0.45, 0.3), null, {"grime": 0.3})
	box(root, Vector3(5.0, 0.04, 0.04), Vector3(0, 0.7, -2.0), rope)
	box(root, Vector3(5.0, 0.04, 0.04), Vector3(0, 0.7, 2.0), rope)
	box(root, Vector3(0.04, 0.04, 4.0), Vector3(-2.5, 0.7, 0), rope)
	box(root, Vector3(0.04, 0.04, 4.0), Vector3(2.5, 0.7, 0), rope)
	for i in 4:
		box(root, Vector3(r.randf_range(1, 2), 0.1, 0.25), Vector3(r.randf_range(-2, 2), 0.06, r.randf_range(-1.5, 1.5)), Mats.old_wood(), Vector3(0, r.randf() * 180, 0))


static func _bed_row(pos: Vector3, length: float, r: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	box(root, Vector3(length, 0.35, 1.2), Vector3(0, 0.17, 0), Mats.wood(Color(0.3, 0.22, 0.14)))
	box(root, Vector3(length - 0.2, 0.36, 1.0), Vector3(0, 0.2, 0), Mats.painted("soil", Color(0.16, 0.12, 0.08), Color(0.1, 0.08, 0.06), {"grime": 0.1}))
	var fm := Mats.foliage(Color(0.3, 0.4, 0.14))
	for i in int(length / 0.8):
		sphere(root, r.randf_range(0.22, 0.35), Vector3(-length / 2 + 0.5 + i * 0.8, 0.5, r.randf_range(-0.15, 0.15)), fm, Vector3(1, 0.8, 1), 6)
	return root


static func scaffold(r: RandomNumberGenerator, id := "") -> Node3D:
	var root := Node3D.new()
	root.name = "Scaffold"
	var wm := Mats.wood(Color(0.55, 0.45, 0.3))
	for x in [-3.0, 3.0]:
		for z in [-2.5, 2.5]:
			cyl(root, 0.06, 0.06, 4.5, Vector3(x, 2.25, z), wm, Vector3.ZERO, 5)
	for y in [1.5, 3.0]:
		box(root, Vector3(6.2, 0.08, 0.3), Vector3(0, y, 2.5), wm)
		box(root, Vector3(6.2, 0.08, 0.3), Vector3(0, y, -2.5), wm)
	box(root, Vector3(1.2, 0.6, 0.8), Vector3(3.5, 0.3, 3.0), Mats.wood())
	# small warm "Under construction 40%" with a green progress bar under it
	var tag: Node3D = load("res://scripts/world/build_tag.gd").new().setup(id)
	tag.position = Vector3(0, 4.8, 0)
	root.add_child(tag)
	return root


static func smoke_particles(pos: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 24
	p.lifetime = 4.0
	p.position = pos
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 15
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 0.8
	pm.gravity = Vector3(0.3, 0.2, 0)
	pm.scale_min = 0.8
	pm.scale_max = 2.0
	var grad := Gradient.new()
	grad.set_color(0, Color(0.3, 0.28, 0.26, 0.5))
	grad.set_color(1, Color(0.3, 0.28, 0.26, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var qm := StandardMaterial3D.new()
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.vertex_color_use_as_albedo = true
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.albedo_texture = _soft_dot()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = qm
	p.draw_pass_1 = q
	return p


## Container visuals for loot spots.
static func prop_model(name: String, scl := 1.0) -> Node3D:
	var m := model("res://assets/models/props/%s.gltf" % name)
	if m == null:
		return null
	var root := Node3D.new()
	m.scale = Vector3.ONE * scl
	root.add_child(m)
	return root


const CONTAINER_MODELS := {"crate": "Crate_Wooden", "cabinet": "Cabinet", "locker": "Crate_Metal", "safe": "Chest_Wood"}


static func container(kind: String) -> Node3D:
	if kind == "bag":
		# a dropped duffel/sack, lying a little askew so it reads as dropped
		var bag := prop_model("Bag", 1.15)
		if bag:
			bag.get_child(0).rotation_degrees = Vector3(0, randf() * 360.0, randf_range(-8, 8))
			return bag
	if CONTAINER_MODELS.has(kind):
		var pm := prop_model(CONTAINER_MODELS[kind])
		if pm:
			return pm
	var root := Node3D.new()
	match kind:
		"crate":
			box(root, Vector3(1.0, 0.8, 0.8), Vector3(0, 0.4, 0), Mats.wood(Color(0.4, 0.3, 0.18)))
			box(root, Vector3(1.05, 0.1, 0.85), Vector3(0, 0.82, 0), Mats.wood(Color(0.3, 0.22, 0.14)))
		"cabinet":
			box(root, Vector3(1.4, 1.8, 0.6), Vector3(0, 0.9, 0), Mats.wood(Color(0.3, 0.2, 0.14)))
			box(root, Vector3(0.05, 1.6, 0.05), Vector3(0, 0.9, 0.31), Mats.dark())
		"fridge":
			box(root, Vector3(0.9, 1.9, 0.8), Vector3(0, 0.95, 0), Mats.painted("enamel", Color(0.65, 0.63, 0.55), Color(0.4, 0.35, 0.25), {"grime": 0.7, "roughness_base": 0.4}))
		"locker":
			box(root, Vector3(0.9, 2.0, 0.6), Vector3(0, 1.0, 0), Mats.metal(Color(0.25, 0.3, 0.32)))
		"safe":
			box(root, Vector3(0.9, 1.1, 0.8), Vector3(0, 0.55, 0), Mats.metal(Color(0.15, 0.17, 0.16)))
			cyl(root, 0.15, 0.15, 0.08, Vector3(0, 0.65, 0.42), Mats.metal(Color(0.6, 0.55, 0.3)), Vector3(90, 0, 0), 10)
		"woodpile":
			for i in 9:
				cyl(root, 0.2, 0.2, 1.3, Vector3(-0.6 + (i % 4) * 0.42, 0.2 + (i / 4) * 0.36, 0), Mats.bark(), Vector3(90, 0, 0), 6)
		"car":
			pass  # the car prop itself is the container
		_:
			box(root, Vector3(0.8, 0.6, 0.6), Vector3(0, 0.3, 0), Mats.cloth(Color(0.3, 0.25, 0.2)))
	return root


static func nest() -> Node3D:
	var root := Node3D.new()
	var r := rng_for(666)
	# a heap where the dead gather: wrapped bodies dragged together, broken
	# planks and a barrel round it, a dark stain soaked into the ground and a
	# few smouldering embers from someone who tried to burn it and failed
	var stain := Mats.painted("nest_stain", Color(0.09, 0.06, 0.05), Color(0.14, 0.1, 0.07), {"grime": 0.8, "roughness_base": 0.25, "noise_scale": 2.0})
	var shroud := Mats.painted("shroud", Color(0.42, 0.38, 0.32), Color(0.26, 0.2, 0.16), {"grime": 0.85, "noise_scale": 3.0, "snow_cover": 0.15})
	var shroud2 := Mats.painted("shroud_dark", Color(0.3, 0.27, 0.24), Color(0.2, 0.14, 0.12), {"grime": 0.9, "noise_scale": 3.0, "snow_cover": 0.15})
	var plank := Mats.painted("nest_plank", Color(0.33, 0.25, 0.18), Color(0.2, 0.15, 0.1), {"grime": 0.6, "noise_scale": 4.0})
	var rust := Mats.painted("nest_barrel", Color(0.36, 0.2, 0.12), Color(0.22, 0.15, 0.1), {"grime": 0.7})
	var ember := StandardMaterial3D.new()
	ember.albedo_color = Color(0.2, 0.06, 0.02)
	ember.emission_enabled = true
	ember.emission = Color(1.0, 0.35, 0.08)
	ember.emission_energy_multiplier = 1.6
	cyl(root, 2.7, 2.9, 0.03, Vector3(0, 0.015, 0), stain, Vector3.ZERO, 18)
	# bodies: long wrapped bundles, the lower ones flat, the upper ones slumped across
	for i in 9:
		var layer := 0 if i < 5 else (1 if i < 8 else 2)
		var a := r.randf_range(0, TAU)
		var off := Vector3(cos(a), 0, sin(a)) * r.randf_range(0.0, 1.3 - layer * 0.45)
		var blen := r.randf_range(1.6, 1.9)
		var b := sphere(root, 0.5, off + Vector3(0, 0.22 + layer * 0.34, 0), shroud if i % 3 else shroud2, Vector3(blen, 0.42, 0.55), 10)
		b.rotation = Vector3(r.randf_range(-0.12, 0.12), r.randf_range(0, TAU), r.randf_range(-0.15, 0.15))
	# planks and a toppled barrel around the edge
	for i in 7:
		var a := float(i) / 7.0 * TAU + r.randf_range(-0.3, 0.3)
		var p := Vector3(cos(a), 0, sin(a)) * r.randf_range(1.8, 2.4)
		box(root, Vector3(r.randf_range(1.1, 1.8), 0.05, 0.2), p + Vector3(0, r.randf_range(0.05, 0.35), 0), plank,
			Vector3(r.randf_range(-25, 25), rad_to_deg(-a) + r.randf_range(-40, 40), r.randf_range(-20, 20)))
	cyl(root, 0.3, 0.3, 0.85, Vector3(2.1, 0.3, -1.0), rust, Vector3(90, 30, 0), 12)
	# embers in the heap
	for i in 5:
		var a := r.randf_range(0, TAU)
		sphere(root, 0.07, Vector3(cos(a), 0, sin(a)) * r.randf_range(0.3, 1.1) + Vector3(0, 0.3, 0), ember, Vector3.ONE, 6)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.45, 0.15)
	l.light_energy = 0.7
	l.omni_range = 4.5
	l.position = Vector3(0, 1.0, 0)
	root.add_child(l)
	return root
