class_name AreaEditor
extends Control
## F3: edit the current area in place. Pick something from the palette,
## move the cursor (mouse, or right stick), place it (left click / A),
## delete the nearest thing (right click / X), rotate (Q/E or LB/RB), then
## Save to write the area into your mod folder. No rebuild needed.

const PALETTE := [
	["prop", {"type": "house", "size": [10, 8], "height": 5, "wall": "#6a5a48", "roof": "#3a2a22"}],
	["prop", {"type": "shop", "size": [12, 9], "height": 6, "wall": "#5a4a40", "roof": "#2a2420", "label": "SHOP"}],
	["prop", {"type": "house", "size": [8, 7], "height": 5, "wall": "#6a7070", "roof": "#3a2a22", "ruined": true}],
	["prop", {"type": "barn", "size": [10, 14]}],
	["prop", {"type": "car"}],
	["prop", {"type": "car", "wrecked": true}],
	["prop", {"type": "lamp"}],
	["prop", {"type": "fire_barrel"}],
	["prop", {"type": "graves", "count": 6}],
	["prop", {"type": "bodies", "count": 4}],
	["prop", {"type": "hay"}],
	["prop", {"type": "barricade"}],
	["prop", {"type": "sign", "text": "WRENFIELD"}],
	["prop", {"type": "tree"}],
	["prop", {"type": "pine"}],
	["prop", {"type": "rock"}],
	["fence", {"type": "fence", "length": 10}],
	["fence", {"type": "wall", "length": 10}],
	["interactable", {"type": "container", "kind": "crate", "loot_table": "garage", "respawn_days": 4}],
	["interactable", {"type": "container", "kind": "cabinet", "loot_table": "kitchen", "respawn_days": 4}],
	["interactable", {"type": "container", "kind": "safe", "loot_table": "gunsafe", "respawn_days": 0}],
	["interactable", {"type": "container", "kind": "woodpile", "loot_table": "woodpile", "respawn_days": 2}],
	["interactable", {"type": "nest", "hp": 400, "spawn": {"walker": 3}, "interval": 20}],
	["interactable", {"type": "note", "text": "Write something here in the content browser (F2)."}],
	["interactable", {"type": "travel", "label": "Road home"}],
	["spawn", {"enemy": "walker", "count": 5, "radius": 8}],
	["spawn", {"enemy": "runner", "count": 2, "radius": 6}],
	["spawn", {"enemy": "brute", "count": 1, "radius": 3}],
]

var game: Node
var list: ItemList
var info: RichTextLabel
var cursor: MeshInstance3D
var cursor_pos := Vector3.ZERO
var rot := 0.0
var def: Dictionary
var counter := 0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	mouse_filter = Control.MOUSE_FILTER_PASS


func _ready() -> void:
	game = get_tree().get_first_node_in_group("game_world")
	if game == null:
		queue_free()
		return
	def = Content.get_entry("areas", game.area_id).duplicate(true)
	def.erase("_source")
	var p := UIKit.panel(Vector2(380, 0))
	p.position = Vector2(20, 120)
	add_child(p)
	var vb := VBoxContainer.new()
	p.add_child(vb)
	vb.add_child(UIKit.heading("Area Editor", 28))
	vb.add_child(UIKit.label(def.get("name", game.area_id), 18, UIKit.MUTED))
	list = ItemList.new()
	list.custom_minimum_size = Vector2(340, 420)
	for e in PALETTE:
		var d: Dictionary = e[1]
		var txt: String = e[0] + ": " + str(d.get("type", d.get("enemy", "")))
		if d.has("kind"):
			txt += " (%s)" % d["kind"]
		if d.get("wrecked", false) or d.get("ruined", false):
			txt += " (damaged)"
		list.add_item(txt)
	list.select(0)
	vb.add_child(list)
	info = UIKit.rich("")
	vb.add_child(info)
	vb.add_child(UIKit.button("Save area to mod", _save, 340))
	vb.add_child(UIKit.button("Close editor", queue_free, 340))
	cursor = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.6
	cm.bottom_radius = 0.6
	cm.height = 0.1
	cursor.mesh = cm
	cursor.material_override = Mats.glow(Color(0.3, 1.0, 0.5), 2.0)
	game.add_child(cursor)
	cursor_pos = game.local_player.global_position
	_info()


func _exit_tree() -> void:
	if cursor and is_instance_valid(cursor):
		cursor.queue_free()


func _process(delta: float) -> void:
	if game == null:
		return
	var aim := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
	if aim.length() > 0.2:
		cursor_pos += Vector3(aim.x, 0, aim.y).rotated(Vector3.UP, game.cam_yaw()) * delta * 14.0
	elif not Settings.using_pad:
		var mp = game.mouse_ground_point()
		if mp != null:
			cursor_pos = mp
	cursor.global_position = Vector3(snappedf(cursor_pos.x, 0.5), 0.05, snappedf(cursor_pos.z, 0.5))


func _info() -> void:
	info.text = "Cursor %.1f, %.1f   rotation %d°\n[color=#8a8070]Place: LMB / A   Delete nearest: RMB / X\nRotate: Q E / LB RB   Pick: list or D-pad[/color]" % [cursor.global_position.x, cursor.global_position.z, int(rot)]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and get_viewport().gui_get_hovered_control() != null and get_viewport().gui_get_hovered_control() != self:
		return
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A):
		_place()
		get_viewport().set_input_as_handled()
	elif (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT) or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_X):
		_delete()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("tab_next"):
		rot = fmod(rot + 15.0, 360.0)
		_info()
	elif event.is_action_pressed("tab_prev"):
		rot = fmod(rot - 15.0 + 360.0, 360.0)
		_info()
	elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
		var s := list.get_selected_items()
		var i: int = (s[0] if s.size() > 0 else 0) + (1 if event.button_index == JOY_BUTTON_DPAD_DOWN else -1)
		list.select(posmod(i, list.item_count))
		list.ensure_current_is_visible()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		queue_free()
		get_viewport().set_input_as_handled()


func _place() -> void:
	var s := list.get_selected_items()
	if s.is_empty():
		return
	var entry: Array = PALETTE[s[0]]
	var d: Dictionary = entry[1].duplicate(true)
	var p := [snappedf(cursor.global_position.x, 0.5), snappedf(cursor.global_position.z, 0.5)]
	counter += 1
	match entry[0]:
		"prop":
			d["pos"] = p
			d["rot"] = rot
			def["props"] = def.get("props", []) + [d]
		"fence":
			var a := deg_to_rad(rot)
			var half := float(d.get("length", 10)) / 2.0
			d.erase("length")
			d["from"] = [p[0] - cos(a) * half, p[1] + sin(a) * half]
			d["to"] = [p[0] + cos(a) * half, p[1] - sin(a) * half]
			def["props"] = def.get("props", []) + [d]
		"interactable":
			d["pos"] = p
			d["id"] = "%s_%s_%d_%d" % [game.area_id, d["type"], Time.get_unix_time_from_system(), counter]
			def["interactables"] = def.get("interactables", []) + [d]
		"spawn":
			d["pos"] = p
			def["spawns"] = def.get("spawns", []) + [d]
	_apply()


func _delete() -> void:
	var c := Vector2(cursor.global_position.x, cursor.global_position.z)
	var best_list := ""
	var best_i := -1
	var best_d := 4.0
	for key in ["props", "interactables", "spawns"]:
		var arr: Array = def.get(key, [])
		for i in arr.size():
			var e: Dictionary = arr[i]
			var pos: Vector2
			if e.has("pos"):
				pos = Vector2(float(e["pos"][0]), float(e["pos"][1]))
			elif e.has("from"):
				pos = (Vector2(float(e["from"][0]), float(e["from"][1])) + Vector2(float(e["to"][0]), float(e["to"][1]))) / 2
			else:
				continue
			var d := pos.distance_to(c)
			if d < best_d:
				best_d = d
				best_list = key
				best_i = i
	if best_i >= 0:
		var arr: Array = def[best_list]
		arr.remove_at(best_i)
		_apply()


func _apply() -> void:
	Content.db["areas"][game.area_id] = def.duplicate(true)
	var p: Vector3 = game.local_player.global_position
	var keep := cursor_pos
	game.load_area(game.area_id, Vector2(p.x, p.z))
	cursor_pos = keep
	_info()


func _save() -> void:
	var path := Content.write_override("areas", def)
	GameState.notify.emit("Area saved to " + ProjectSettings.globalize_path(path), "save")
