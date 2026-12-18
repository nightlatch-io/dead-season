extends Control
## Sharing with other survivors, from the Backpack. Two small pop-outs that
## float over the menu: "Give to..." (choose who gets an item) and a
## survivor's gear (their weapons and pack: take things back, or pick the
## weapon they fight with). The d-pad stays inside the pop-out; B closes just
## the pop-out (the menu forwards input to handle()) and the menu puts the
## controller back where it was.
##
## Multiplayer: each player is in charge of their own pack, so the giver
## takes the item out of their pack here and the host hands it over
## (GameState.give_item); taking back works the other way round.

signal changed   # something moved: the menu behind should refresh its lists
signal closed

const NEAR := 15.0   # metres: who counts as "with you" out in the field

var menu: Control
var player   # the Player who is sharing
var mode := ""            # "give" or "gear"
var item := ""
var from_slot := false    # giving a weapon you carry ready (not one in your pack)
var sid := ""             # whose gear
var box: VBoxContainer
var _slider: HSlider
var _rows: Array = []     # focusable controls, row by row, for the d-pad
var _at := Vector2i.ZERO  # (column, row) the controller is on


# ------------------------------------------------------------------ who and what

## Survivors you can hand things to right now: at the homestead everyone who
## lives there; out in the field, companions and other players close by.
static func nearby(game: Node, p) -> Array:
	var out: Array = []
	if p == null or not is_instance_valid(p):
		return out
	var def = game.get("area_def") if game else null
	if def is Dictionary and def.get("kind", "") == "homestead":
		for s in GameState.living_survivors():
			if s != p.survivor_id:
				out.append(s)
		return out
	for f in p.get_tree().get_nodes_in_group("followers"):
		var n = f
		if is_instance_valid(n) and not n.get("dead") and n.global_position.distance_to(p.global_position) < NEAR:
			var fs: String = n.get("survivor_id")
			if fs != "" and fs != p.survivor_id and not out.has(fs) and GameState.roster.get(fs, {}).get("alive", false):
				out.append(fs)
	var ps = game.get("players") if game else null
	if ps is Dictionary:
		for peer in ps.keys():
			var o = ps[peer]
			if o == p or not is_instance_valid(o) or o.is_dead():
				continue
			if o.global_position.distance_to(p.global_position) < NEAR and not out.has(o.survivor_id):
				out.append(o.survivor_id)
	return out


static func who(s: String) -> String:
	return str(Content.get_entry("survivors", s).get("name", s))


static func status(s: String) -> String:
	var r: Dictionary = GameState.roster.get(s, {})
	var mx := float(Content.get_entry("survivors", s).get("health", 100))
	return "Health %d/%d    Food %d    Water %d" % [int(round(float(r.get("hp", mx)))), int(mx),
		int(round(float(r.get("hunger", 0)))), int(round(float(r.get("thirst", 0))))]


static func is_consumable(it: String) -> bool:
	return Content.item(it).get("category", "") in ["food", "drink", "medical"]


## Ask the host; on a client also show it here at once (the host's copy of
## the roster replaces ours soon after, with the same result).
static func _send(method: String, args: Array) -> void:
	GameState.req(method, args)
	if not Net.is_host():
		GameState.callv(method, args)


## Give `count` of an item from p's pack (or, with from_slot, a weapon p
## carries ready) to survivor s. Returns how many went.
static func give(p, s: String, it: String, count: int, slot := false) -> int:
	var st: Dictionary = p.state()
	if not GameState.roster.get(s, {}).get("alive", false) or s == p.survivor_id:
		return 0
	if slot:
		var ws: Array = st.get("weapons", [])
		var i := ws.find(it)
		if i < 0 or ws.size() <= 1:
			return 0
		# rounds still loaded stay with you, as ammo in your pack
		var w := Content.weapon(it)
		var mags: Dictionary = st.get("mags", {})
		var loaded := int(mags.get(it, 0))
		if w.has("ammo") and loaded > 0:
			var pk: Dictionary = st["pack"]
			pk[w["ammo"]] = int(pk.get(w["ammo"], 0)) + loaded
		mags.erase(it)
		var eq := int(st.get("equipped", 0))
		ws.remove_at(i)
		if i < eq:
			eq -= 1
		st["equipped"] = clampi(eq, 0, ws.size() - 1)
		p.refresh_weapon()
		count = 1
	else:
		var pack: Dictionary = st["pack"]
		count = mini(count, int(pack.get(it, 0)))
		if count <= 0:
			return 0
		pack[it] = int(pack[it]) - count
		if int(pack[it]) <= 0:
			pack.erase(it)
	_send("give_item", [s, it, count])
	return count


## Take something back from companion s into p's own pack (a weapon into a
## free weapon slot). Returns how many came.
static func take(p, s: String, it: String, count: int, slot := false) -> int:
	var r: Dictionary = GameState.roster.get(s, {})
	if r.is_empty() or GameState.survivor_controlled_by(s) != 0:
		return 0
	if slot:
		if not r.get("weapons", []).has(it):
			return 0
		count = 1
	else:
		count = mini(count, int(r.get("pack", {}).get(it, 0)))
	if count <= 0:
		return 0
	var st: Dictionary = p.state()
	var ws: Array = st["weapons"]
	if not st.has("mags"):
		st["mags"] = {}
	if Content.item(it).get("category", "") == "weapon" and count == 1 and ws.size() < 3 and not ws.has(it):
		ws.append(it)
		st["mags"][it] = 0
	else:
		var unit := float(Content.item(it).get("weight", 0.5))
		var free: float = p.pack_capacity() - p.pack_weight()
		var fit := count if unit <= 0.0 else mini(count, int(floor(free / unit + 0.0001)))
		if fit <= 0:
			GameState.notify.emit("No room in your pack.", "warn")
			return 0
		count = fit
		var pk: Dictionary = st["pack"]
		pk[it] = int(pk.get(it, 0)) + count
	_send("take_from_survivor", [s, it, count, slot])
	return count


# ------------------------------------------------------------------ the pop-outs

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS


## "Give <item> to...": one button per survivor nearby.
func open_give(p_menu: Control, p, it: String, slot: bool) -> void:
	mode = "give"
	item = it
	from_slot = slot
	_open(p_menu, p)


## A companion's gear: their weapons and their pack.
func open_gear(p_menu: Control, p, s: String) -> void:
	mode = "gear"
	sid = s
	_open(p_menu, p)


func _open(p_menu: Control, p) -> void:
	menu = p_menu
	player = p
	theme = UIKit.theme()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			close())
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := UIKit.panel(Vector2(640, 0))
	center.add_child(panel)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	menu.add_child(self)
	get_viewport().gui_focus_changed.connect(_on_focus_changed)
	_build()


func _build() -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	_rows = []
	_slider = null
	if mode == "give":
		_build_give()
	else:
		_build_gear()
	_link_rows()
	var r := clampi(_at.y, 0, _rows.size() - 1)
	var row: Array = _rows[r]
	row[clampi(_at.x, 0, row.size() - 1)].call_deferred("grab_focus")


func _title(text: String) -> void:
	var t := UIKit.label(text, 26, UIKit.GOLD, UIKit.heading_font)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)


func _note(text: String) -> void:
	var l := UIKit.label(text, 18, UIKit.MUTED)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = 600
	box.add_child(l)


func _add_row(ctrls: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var i := _rows.size()
	for j in ctrls.size():
		var c: Control = ctrls[j]
		row.add_child(c)
		c.focus_entered.connect(func(): _at = Vector2i(j, i))
	_rows.append(ctrls)


func _have() -> int:
	if from_slot:
		return 1
	return int(player.state().get("pack", {}).get(item, 0))


func _build_give() -> void:
	var nm := Content.item_name(item)
	var have := _have()
	_title("Give %s to..." % nm)
	var cat: String = Content.item(item).get("category", "")
	match cat:
		"food":
			_note("They eat it right away.")
		"drink":
			_note("They drink it right away.")
		"medical":
			_note("It's used on them right away.")
		"weapon":
			_note("If it's better than what they fight with now, they use it.")
		_:
			_note("It goes into their pack.")
	if not is_consumable(item) and cat != "weapon" and have > 1:
		var amt := UIKit.label("", 22)
		amt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(amt)
		var sl := HSlider.new()
		sl.min_value = 1
		sl.max_value = have
		sl.step = 1
		sl.value = have
		sl.custom_minimum_size = Vector2(520, 32)
		sl.focus_mode = Control.FOCUS_ALL
		var upd := func(_v := 0.0): amt.text = "How many: %d of %d    (left / right)" % [int(sl.value), have]
		sl.value_changed.connect(upd)
		upd.call()
		_slider = sl
		_add_row([sl])
	var people := nearby(menu.get("game"), player)
	if people.is_empty():
		_note("No one is close enough to give things to.")
	for s in people:
		var b := UIKit.button("%s      %s" % [who(s), status(s)], func(): _give_to(s), 600)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_add_row([b])
	_add_row([UIKit.button("Cancel", close, 600)])


func _give_to(s: String) -> void:
	var n := give(player, s, item, int(_slider.value) if _slider else 1, from_slot)
	if n <= 0:
		close()
		return
	var nm := Content.item_name(item)
	var first := who(s).split(" ")[0]
	if is_consumable(item):
		GameState.notify.emit("%s used the %s." % [first, nm], "item")
	elif Content.item(item).get("category", "") == "weapon":
		if GameState.held_weapon(s) == item and GameState.survivor_controlled_by(s) == 0:
			GameState.notify.emit("%s now fights with the %s." % [first, nm], "item")
		elif GameState.roster.get(s, {}).get("weapons", []).has(item):
			GameState.notify.emit("%s carries the %s." % [first, nm], "item")
		else:
			GameState.notify.emit("The %s went into %s's pack." % [nm, first], "item")
	else:
		GameState.notify.emit("Gave %s ×%d to %s." % [nm, n, first], "item")
	changed.emit()
	close()


func _build_gear() -> void:
	var r: Dictionary = GameState.roster.get(sid, {})
	_title("%s's gear" % who(sid))
	_note(status(sid))
	var head := UIKit.label("Weapons", 20, UIKit.GOLD)
	box.add_child(head)
	var ws: Array = r.get("weapons", [])
	var held := GameState.held_weapon(sid)
	if ws.is_empty():
		_note("No weapons: fights bare-handed.")
	for w in ws:
		var wname := Content.item_name(w)
		var txt := ("▶ %s    (fights with this)" % wname) if w == held else ("    %s    (select to use)" % wname)
		var eb := UIKit.button(txt, func(): _equip(w), 440)
		eb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var tb := UIKit.button("Take", func(): _take(w, 1, true), 150)
		_add_row([eb, tb])
	box.add_child(UIKit.label("Pack", 20, UIKit.GOLD))
	var pack: Dictionary = r.get("pack", {})
	var keys := pack.keys()
	keys.sort()
	if keys.is_empty():
		_note("Their pack is empty.")
	else:
		_note("Select an item to take one back.")
	for it in keys:
		var n := int(pack[it])
		var ib := UIKit.item_button(it, "%s  ×%d" % [Content.item_name(it), n], func(): _take(it, 1, false), 440)
		var ab := UIKit.button("Take all", func(): _take(it, n, false), 150)
		_add_row([ib, ab])
	_add_row([UIKit.button("Close", close, 600)])


func _equip(w: String) -> void:
	_send("set_survivor_weapon", [sid, w])
	changed.emit()
	_build()


func _take(it: String, n: int, slot: bool) -> void:
	if take(player, sid, it, n, slot) > 0:
		Audio.ui("ui_accept")
		changed.emit()
	_build()


## Pin every control's d-pad neighbours inside the pop-out: up/down move
## between rows (same column where there is one), left/right within a row.
func _link_rows() -> void:
	for i in _rows.size():
		var row: Array = _rows[i]
		for j in row.size():
			var c: Control = row[j]
			var up: Control = c
			var down: Control = c
			if i > 0:
				up = _rows[i - 1][mini(j, _rows[i - 1].size() - 1)]
			if i < _rows.size() - 1:
				down = _rows[i + 1][mini(j, _rows[i + 1].size() - 1)]
			var l: Control = row[j - 1] if j > 0 else c
			var rr: Control = row[j + 1] if j < row.size() - 1 else c
			c.focus_neighbor_top = c.get_path_to(up)
			c.focus_neighbor_bottom = c.get_path_to(down)
			c.focus_neighbor_left = c.get_path_to(l)
			c.focus_neighbor_right = c.get_path_to(rr)
			c.focus_next = c.get_path_to(down)
			c.focus_previous = c.get_path_to(up)


## Focus must never wander onto the menu behind while the pop-out is open.
func _on_focus_changed(c: Control) -> void:
	if is_queued_for_deletion() or not is_inside_tree() or c == null or is_ancestor_of(c) or _rows.is_empty():
		return
	var r := clampi(_at.y, 0, _rows.size() - 1)
	var row: Array = _rows[r]
	var t: Control = row[clampi(_at.x, 0, row.size() - 1)]
	if is_instance_valid(t) and not t.is_queued_for_deletion():
		t.call_deferred("grab_focus")


## The menu behind forwards its input here while the pop-out is open.
## B (or pause) closes just the pop-out; nothing else reaches the menu.
func handle(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		close()
	if event.is_pressed():
		get_viewport().set_input_as_handled()


func close() -> void:
	if is_queued_for_deletion():
		return
	if get_viewport() and get_viewport().gui_focus_changed.is_connected(_on_focus_changed):
		get_viewport().gui_focus_changed.disconnect(_on_focus_changed)
	Audio.ui("ui_back")
	queue_free()
	closed.emit()
