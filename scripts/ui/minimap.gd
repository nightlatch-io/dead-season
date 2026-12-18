class_name Minimap
extends Control
## Round minimap, rotated so "up" is where the camera looks. Shows roads,
## buildings, the palisade (damaged stretches in red), exits, survivors to
## rescue, unsearched containers, nearby dead, friends and the current
## objective (pinned to the rim when far). Homestead buildings each get their
## own icon (assets/ui/map, drawn by tools/gen_map_icons.py); the big map in
## the journal (show_labels) also writes their names.

var game: Node
var objective_pos = null      # Vector3 or null
var meters := 34.0            # radius of the map in world meters
var show_labels := false      # the full map: name each building under its icon
var _t := 0.0
static var _icons := {}       # building id -> Texture2D

const BG := Color(0.06, 0.055, 0.05, 0.78)
const RIM := Color(0.79, 0.64, 0.36, 0.9)
const ROAD := Color(0.6, 0.63, 0.68, 0.85)
const BUILDING := Color(0.82, 0.68, 0.48, 0.95)
const WALL := Color(0.92, 0.62, 0.28, 0.95)
static var _disc: Texture2D
static var _ring: Texture2D
const ZOMBIE := Color(0.85, 0.22, 0.16)
const FRIEND := Color(0.55, 0.8, 0.45)
const LOOT := Color(0.85, 0.72, 0.4)
const GOAL := Color(1.0, 0.85, 0.35)
const WALL_HURT := Color(1.0, 0.55, 0.15)
const WALL_BROKEN := Color(0.95, 0.12, 0.08)
const MARK_NAMES := {"barn": "Barn", "plan_table": "Planning table", "stash": "Stash", "gate": "Gate"}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(230, 230)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _to_map(world: Vector3, center: Vector3, rot: float, r: float) -> Vector2:
	var d := Vector2(world.x - center.x, world.z - center.z).rotated(rot)
	return size / 2.0 + d * (r / meters)


func _draw() -> void:
	if game == null or game.local_player == null or not is_instance_valid(game.local_player):
		return
	if _disc == null:
		_disc = load("res://assets/ui/minimap_disc.png")
		_ring = load("res://assets/ui/minimap_ring.png")
	# the map sits inside the brass ring's opening (84% of the texture)
	var r := minf(size.x, size.y) / 2.0 * 0.83
	var c := size / 2.0
	var me: Vector3 = game.local_player.global_position
	# rotate so camera-forward points up: camera forward on XZ is (-sin(yaw), -cos(yaw))
	var rot: float = game.cam_yaw()
	draw_texture_rect(_disc, Rect2(c - Vector2(r, r) * 1.04, Vector2(r, r) * 2.08), false)
	var b: AreaBuilder = game.builder
	if b:
		for rd in b.roads:
			var a := _to_map(Vector3(rd[0].x, 0, rd[0].y), me, rot, r)
			var z := _to_map(Vector3(rd[1].x, 0, rd[1].y), me, rot, r)
			_clip_line(a, z, ROAD, maxf(2.0, float(rd[2]) * 2.0 * r / meters), c, r)
		for f in b.footprints:
			var center3 := Vector3(f[0].x, 0, f[0].y)
			var hs: Vector2 = f[1] / 2.0
			var pts := PackedVector2Array()
			for corner in [Vector2(-hs.x, -hs.y), Vector2(hs.x, -hs.y), Vector2(hs.x, hs.y), Vector2(-hs.x, hs.y)]:
				var w: Vector2 = corner.rotated(-deg_to_rad(float(f[2])))
				pts.append(_to_map(center3 + Vector3(w.x, 0, w.y), me, rot, r))
			if _inside_any(pts, c, r):
				draw_colored_polygon(_clip_poly(pts, c, r), BUILDING if f[3] != "car" and f[3] != "bus" else BUILDING.darkened(0.35))
		if b.area.has("palisade") and GameState.max_wall_hp() > 0:
			_draw_wall(AreaBuilder.palisade_line(b.area["palisade"]), me, rot, r, c)
		for id in b.interactables:
			var it = b.interactables[id]
			if not is_instance_valid(it):
				continue
			var p := _to_map(it.global_position, me, rot, r)
			match it.kind:
				"travel":
					_edge_icon(p, c, r, Color(0.9, 0.88, 0.8), "exit")
				"rescue":
					if not it.used:
						_edge_icon(p, c, r, FRIEND, "dot")
				"container":
					if not it.used and p.distance_to(c) < r - 3:
						draw_rect(Rect2(p - Vector2(2.5, 2.5), Vector2(5, 5)), LOOT)
				"bed":
					if p.distance_to(c) < r - 3:
						draw_circle(p, 3.0, Color(0.75, 0.7, 0.6))
		# homestead buildings: one icon each, named on the big map
		var marks := building_marks()
		var isz := 30.0 if show_labels else 19.0
		for m in marks:
			var p := _to_map(m["pos"], me, rot, r)
			if p.distance_to(c) > r - isz * 0.4:
				continue
			var tex := _icon(m["id"])
			if tex:
				draw_texture_rect(tex, Rect2(p - Vector2(isz, isz) / 2.0, Vector2(isz, isz)), false, Color(1, 1, 1, m["alpha"]))
			else:
				draw_circle(p, isz * 0.3, Color(0.75, 0.7, 0.6, m["alpha"]))
		if show_labels:
			# names under (or over) each icon; one that would overlap another
			# name is left off rather than piled on top
			var lf: Font = UIKit.body_font if UIKit.body_font else ThemeDB.fallback_font
			var taken: Array[Rect2] = []
			for m in marks:
				var p := _to_map(m["pos"], me, rot, r)
				if p.distance_to(c) <= r - isz * 0.4:
					taken.append(Rect2(p - Vector2(isz, isz) / 2.0, Vector2(isz, isz)))
			for m in marks:
				var p := _to_map(m["pos"], me, rot, r)
				if p.distance_to(c) > r - isz * 0.4:
					continue
				var txt: String = m["name"] + ("" if m["alpha"] >= 1.0 else " (building)")
				var fs := 15
				var w := lf.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				for at in [p + Vector2(-w / 2.0, isz / 2.0 + 13.0), p + Vector2(-w / 2.0, -isz / 2.0 - 5.0)]:
					var box := Rect2(at + Vector2(-2, -13), Vector2(w + 4, 17))
					if box.position.distance_to(c) > r or (box.end).distance_to(c) > r:
						continue
					var clash := false
					for t in taken:
						if t.intersects(box) and not t.has_point(p):
							clash = true
							break
					if clash:
						continue
					taken.append(box)
					draw_string_outline(lf, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0.03, 0.03, 0.04, 0.95))
					draw_string(lf, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.97, 0.9, 0.74))
					break
	# the dead: always nearby, farther in daylight
	var sight := 26.0 if not GameState.is_night() else 16.0
	for z in get_tree().get_nodes_in_group("zombies"):
		if not is_instance_valid(z) or z.get("dead"):
			continue
		var dist: float = z.global_position.distance_to(me)
		if dist > sight:
			continue
		var p := _to_map(z.global_position, me, rot, r)
		if p.distance_to(c) < r - 2:
			draw_circle(p, 3.2, Color(ZOMBIE, clampf(1.4 - dist / sight, 0.35, 1.0)))
	for f in get_tree().get_nodes_in_group("followers"):
		if is_instance_valid(f) and not f.get("dead"):
			var p := _to_map(f.global_position, me, rot, r)
			if p.distance_to(c) < r - 2:
				draw_circle(p, 3.5, FRIEND)
	for pl in get_tree().get_nodes_in_group("players"):
		if is_instance_valid(pl) and pl != game.local_player:
			var p := _to_map(pl.global_position, me, rot, r)
			if p.distance_to(c) < r - 2:
				draw_circle(p, 4.0, Color(0.5, 0.7, 0.95))
	# objective
	if objective_pos is Vector3:
		var p := _to_map(objective_pos, me, rot, r)
		var pulse := 1.0 + 0.2 * sin(_t * 5.0)
		if p.distance_to(c) > r - 8:
			p = c + (p - c).normalized() * (r - 8)
		_diamond(p, 6.5 * pulse, GOAL)
	# player arrow
	var ad: Vector3 = game.local_player.aim_dir
	var ang := Vector2(ad.x, ad.z).rotated(rot).angle()
	var tip := c + Vector2.from_angle(ang) * 9.0
	var l := c + Vector2.from_angle(ang + 2.5) * 6.5
	var rr := c + Vector2.from_angle(ang - 2.5) * 6.5
	draw_colored_polygon(PackedVector2Array([tip, l, c + Vector2.from_angle(ang) * -2.0, rr]), Color(1, 0.97, 0.9))
	var full := minf(size.x, size.y)
	draw_texture_rect(_ring, Rect2(c - Vector2(full, full) / 2.0, Vector2(full, full)), false)
	# "N" riding on the ring where north is
	var n := c + Vector2(0, -1).rotated(rot) * (full / 2.0 * 0.915)
	draw_circle(n, 11.0, Color(0.06, 0.07, 0.09))
	draw_arc(n, 11.0, 0, TAU, 24, Color(0.95, 0.8, 0.5), 2.0, true)
	var f: Font = UIKit.heading_font if UIKit.heading_font else ThemeDB.fallback_font
	draw_string(f, n + Vector2(-6, 6), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.88, 0.6))


## Every homestead building that stands (or is going up) and the fixed spots
## the player uses there: [{id, name, pos: Vector3, alpha}]. Only at home.
func building_marks() -> Array:
	var out: Array = []
	if game == null or game.builder == null or game.get("area_def") == null or game.area_def.get("kind") != "homestead":
		return out
	var b: AreaBuilder = game.builder
	for id in b.plots.keys():
		var holder: Node3D = b.plots[id]
		if not is_instance_valid(holder) or not holder.is_inside_tree():
			continue
		var st: Dictionary = GameState.buildings.get(id, {})
		var lvl := int(st.get("level", 0))
		var building := int(st.get("target", 0)) > lvl
		if lvl <= 0 and not building:
			continue
		out.append({"id": id, "name": str(Content.get_entry("buildings", id).get("name", str(id).capitalize())),
			"pos": holder.global_position, "alpha": 1.0 if lvl > 0 else 0.55})
	for f in b.footprints:
		if f[3] == "barn":
			out.append({"id": "barn", "name": MARK_NAMES["barn"], "pos": Vector3(f[0].x, 0, f[0].y), "alpha": 1.0})
	for iid in b.interactables:
		var it = b.interactables[iid]
		if is_instance_valid(it) and it.kind in ["plan_table", "stash"]:
			out.append({"id": it.kind, "name": MARK_NAMES[it.kind], "pos": it.global_position, "alpha": 1.0})
	var pal: Dictionary = b.area.get("palisade", {})
	if pal.has("gate") and GameState.building_level("palisade") > 0:
		var g := AreaBuilder._v2(pal["gate"])
		out.append({"id": "gate", "name": MARK_NAMES["gate"], "pos": Vector3(g.x, 0, g.y), "alpha": 1.0})
	return out


static func _icon(id: String) -> Texture2D:
	if not _icons.has(id):
		var path := "res://assets/ui/map/%s.png" % id
		_icons[id] = load(path) if ResourceLoader.exists(path) else null
	return _icons[id]


## The wall: brass where it's sound, orange to red where it's hurt (from
## GameState.wall_segments_damage when there is one: per-stretch damage;
## else the whole wall shows its overall state).
func _draw_wall(line: PackedVector2Array, me: Vector3, rot: float, r: float, c: Vector2) -> void:
	var w := 4.0 if show_labels else 3.0
	var prev := Vector2.ZERO
	var whole := 1.0 - clampf(GameState.wall_hp / maxf(1.0, GameState.max_wall_hp()), 0.0, 1.0)
	var per_stretch := GameState.has_method("wall_segments_damage")
	var col := WALL if whole < 0.02 or per_stretch else _hurt_color(whole)
	for i in line.size():
		var p := _to_map(Vector3(line[i].x, 0, line[i].y), me, rot, r)
		if i > 0:
			_clip_line(prev, p, col, w, c, r)
		prev = p
	if not per_stretch:
		return
	var segs: Array = GameState.call("wall_segments_damage")
	for sg in segs:
		var frac := float(sg.get("frac", 0.0))
		if frac < 0.02:
			continue
		var a2: Vector2 = sg.get("a", Vector2.ZERO)
		var b2: Vector2 = sg.get("b", Vector2.ZERO)
		var pa := _to_map(Vector3(a2.x, 0, a2.y), me, rot, r)
		var pb := _to_map(Vector3(b2.x, 0, b2.y), me, rot, r)
		var pulse := 0.75 + 0.25 * sin(_t * 4.0)
		_clip_line(pa, pb, Color(0, 0, 0, 0.8), w + 3.0, c, r)
		_clip_line(pa, pb, Color(_hurt_color(frac), pulse), w + 1.0, c, r)


static func _hurt_color(frac: float) -> Color:
	return WALL_HURT.lerp(WALL_BROKEN, clampf(frac, 0.0, 1.0))


func _diamond(p: Vector2, s: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)]), col)
	draw_polyline(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0), p + Vector2(0, -s)]), Color(0, 0, 0, 0.7), 1.5)


func _edge_icon(p: Vector2, c: Vector2, r: float, col: Color, kind: String) -> void:
	var pinned := p.distance_to(c) > r - 7
	if pinned:
		p = c + (p - c).normalized() * (r - 7)
	if kind == "exit":
		var d := (p - c).normalized() if p != c else Vector2.UP
		draw_colored_polygon(PackedVector2Array([p + d * 6, p + d.rotated(2.3) * 5, p + d.rotated(-2.3) * 5]), col)
	else:
		draw_circle(p, 4.5, col)
		draw_arc(p, 4.5, 0, TAU, 16, Color(0, 0, 0, 0.6), 1.2)


func _clip_line(a: Vector2, b: Vector2, col: Color, w: float, c: Vector2, r: float) -> void:
	# clip a segment to the map circle
	var d := b - a
	var f := a - c
	var A := d.dot(d)
	if A < 0.0001:
		return
	var B := 2.0 * f.dot(d)
	var C := f.dot(f) - r * r
	var disc := B * B - 4.0 * A * C
	if disc < 0.0:
		return
	var sq := sqrt(disc)
	var t0 := clampf((-B - sq) / (2.0 * A), 0.0, 1.0)
	var t1 := clampf((-B + sq) / (2.0 * A), 0.0, 1.0)
	if t1 <= t0:
		return
	draw_line(a + d * t0, a + d * t1, col, w, true)


func _inside_any(pts: PackedVector2Array, c: Vector2, r: float) -> bool:
	for p in pts:
		if p.distance_to(c) < r:
			return true
	return false


func _clip_poly(pts: PackedVector2Array, c: Vector2, r: float) -> PackedVector2Array:
	# pull outside corners onto the rim: good enough for small footprints
	var out := PackedVector2Array()
	for p in pts:
		out.append(p if p.distance_to(c) <= r else c + (p - c).normalized() * r)
	return out
