extends PanelContainer
## The fixed bar along the bottom of the screen: the equipped weapon and
## mouse buttons for the pack, quick use, the light, the map, the journal and
## the game menu. Each slot shows its key or controller button underneath.
##
## It is for the mouse only: no slot ever takes keyboard or controller focus,
## so it can't pull focus away from a menu.

var game: Node
var _slots := {}          # id -> {"btn": Button, "key": RichTextLabel, "action": String}
var _refresh_t := 0.0
var _pad_shown := -1

# id, icon, label under the slot, tooltip, input action (for the key), callback
const SLOTS := [
	["pack", "pack", "Pack", "Your pack: items, weapons and your survivor", "inventory", "_pack"],
	["weapon", "", "Weapon", "Equipped weapon. Click to switch to the next one", "weapon_next", "_weapon"],
	["quick", "medkit", "Use", "Quick use: the item you picked in the pack (Y there); otherwise first aid when you're hurt", "quick_use", "_quick"],
	["light", "flashlight", "Light", "Flashlight on or off", "flashlight", "_light"],
	["map", "area_map", "Map", "Map of this area", "map", "_map"],
	["journal", "journal", "Journal", "Journal: tasks, seasons, the town and your people", "journal", "_journal"],
	["menu", "menu", "Menu", "Game menu: options, save and quit", "pause", "_menu"],
]
const SLOT := 68.0
# each slot gets its own colour so they read apart at a glance
const TINT := {"pack": Color(0.93, 0.76, 0.52), "weapon": Color(0.86, 0.9, 0.96), "quick": Color(1.0, 0.5, 0.47),
	"light": Color(1.0, 0.9, 0.5), "map": Color(0.9, 0.82, 0.62), "journal": Color(0.62, 0.8, 1.0), "menu": Color(0.84, 0.84, 0.86)}
const COL := 80.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var plate := StyleBoxTexture.new()
	plate.texture = load("res://assets/ui/bar/plate.png")
	plate.texture_margin_left = 24
	plate.texture_margin_right = 24
	plate.texture_margin_top = 24
	plate.texture_margin_bottom = 8
	plate.content_margin_left = 16
	plate.content_margin_right = 16
	plate.content_margin_top = 12
	plate.content_margin_bottom = 6
	add_theme_stylebox_override("panel", plate)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	add_child(row)
	var st := {}
	for state in ["normal", "hover", "pressed"]:
		var t := StyleBoxTexture.new()
		t.texture = load("res://assets/ui/bar/%s.png" % {"normal": "slot", "hover": "slot_hover", "pressed": "slot_down"}[state])
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			t.set_texture_margin(side, 14)
		st[state] = t
	for s in SLOTS:
		var col := VBoxContainer.new()
		col.custom_minimum_size = Vector2(COL, 0)
		col.add_theme_constant_override("separation", 0)
		row.add_child(col)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(SLOT, SLOT)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.tooltip_text = s[3]
		b.add_theme_stylebox_override("normal", st["normal"])
		b.add_theme_stylebox_override("hover", st["hover"])
		b.add_theme_stylebox_override("pressed", st["pressed"])
		b.add_theme_stylebox_override("hover_pressed", st["pressed"])
		b.pressed.connect(Callable(self, s[5]))
		b.mouse_entered.connect(func(): Audio.ui("ui_move"))
		col.add_child(b)
		var ic := TextureRect.new()
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic.offset_left = 11
		ic.offset_top = 11
		ic.offset_right = -11
		ic.offset_bottom = -11
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if s[1] != "":
			ic.texture = UIKit.icon(s[1])
		ic.self_modulate = TINT.get(s[0], Color.WHITE)
		b.add_child(ic)
		# key or controller button, in the top-right corner (as action bars do)
		var k := RichTextLabel.new()
		k.bbcode_enabled = true
		k.fit_content = true
		k.scroll_active = false
		k.autowrap_mode = TextServer.AUTOWRAP_OFF
		k.mouse_filter = Control.MOUSE_FILTER_IGNORE
		k.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		k.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		k.offset_left = -80
		k.offset_right = 9
		k.offset_top = -11
		k.add_theme_font_size_override("normal_font_size", 16)
		k.add_theme_color_override("default_color", UIKit.PAPER)
		k.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		k.add_theme_constant_override("outline_size", 4)
		b.add_child(k)
		# a count in the bottom-right corner (rounds loaded)
		var n := Label.new()
		n.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		n.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		n.grow_vertical = Control.GROW_DIRECTION_BEGIN
		n.offset_right = -10
		n.offset_bottom = -6
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.add_theme_font_size_override("font_size", 16)
		n.add_theme_color_override("font_color", UIKit.PAPER)
		n.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		n.add_theme_constant_override("outline_size", 5)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(n)
		var name_l := Label.new()
		name_l.text = s[2]
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.custom_minimum_size = Vector2(COL, 0)
		name_l.clip_text = true
		name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_l.add_theme_font_size_override("font_size", 16)
		name_l.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84))
		name_l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		name_l.add_theme_constant_override("outline_size", 5)
		name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(name_l)
		_slots[s[0]] = {"btn": b, "key": k, "icon": ic, "count": n, "name": name_l, "action": s[4], "tip": s[3]}
	_rings[0] = _ring(row, "hunger", 0)
	_rings[1] = _ring(row, "thirst", -1)
	_refresh()


# ------------------------------------------------------------- need rings
# Small hunger (left) and thirst (right) rings at the ends of the bar: they
# fill and change colour with the need; click one to eat or drink the best
# food or drink in your pack.
var _rings := [null, null]
const RING_COL := {"hunger": Color(0.9, 0.62, 0.3), "thirst": Color(0.4, 0.7, 0.95)}


func _ring(row: HBoxContainer, need: String, at: int) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(60, SLOT + 18)
	b.set_meta("need", need)
	b.set_meta("v", 100.0)
	b.tooltip_text = "Hunger: click to eat the best food in your pack" if need == "hunger" else "Thirst: click to drink the best drink in your pack"
	b.pressed.connect(func():
		var p := _player()
		if p == null:
			return
		if not p.consume_best(need):
			GameState.notify.emit("No food in your pack." if need == "hunger" else "Nothing to drink in your pack.", "warn")
		_refresh())
	b.mouse_entered.connect(func(): Audio.ui("ui_move"))
	var ic := TextureRect.new()
	ic.name = "Icon"
	ic.texture = UIKit.icon("food" if need == "hunger" else "water")
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size = Vector2(26, 26)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	b.draw.connect(func(): _draw_ring(b))
	row.add_child(b)
	if at == 0:
		row.move_child(b, 0)
	return b


func _draw_ring(b: Button) -> void:
	var need: String = b.get_meta("need")
	var v: float = clampf(float(b.get_meta("v")) / 100.0, 0.0, 1.0)
	var c := Vector2(b.size.x / 2, SLOT / 2 + 2)
	var r := 21.0
	var col: Color = RING_COL[need] if v > 0.3 else Color(0.95, 0.3, 0.25)
	b.draw_circle(c, r + 5, Color(0.04, 0.04, 0.04, 0.8))
	b.draw_arc(c, r, 0, TAU, 40, Color(1, 1, 1, 0.12), 6.0, true)
	if v > 0.0:
		b.draw_arc(c, r, -PI / 2, -PI / 2 + TAU * v, 40, col, 6.0, true)
	var ic: TextureRect = b.get_node_or_null("Icon")
	if ic:
		ic.position = c - Vector2(13, 13)
		ic.self_modulate = col.lightened(0.35)
	var f := get_theme_default_font()
	var label := "%d%%" % roundi(v * 100.0)
	var tw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, 15).x
	b.draw_string_outline(f, Vector2(c.x - tw / 2, SLOT + 14), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, 0.9))
	b.draw_string(f, Vector2(c.x - tw / 2, SLOT + 14), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.96, 0.92, 0.84))


func _process(delta: float) -> void:
	_refresh_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = 0.25
		_refresh()


func _refresh() -> void:
	var pad := 1 if Settings.show_pad() else 0
	if pad != _pad_shown:
		_pad_shown = pad
		for id in _slots:
			var sl: Dictionary = _slots[id]
			sl["key"].text = "[right]%s[/right]" % Settings.prompt_bb(sl["action"], 30)
			sl["btn"].tooltip_text = "%s  (%s)" % [sl["tip"], Settings.prompt(sl["action"]).trim_prefix("[").trim_suffix("]")]
	var p: Node = game.local_player if game else null
	if p == null or not is_instance_valid(p):
		return
	var wid: String = p.current_weapon_id()
	var w: Dictionary = p.weapon()
	var ws: Dictionary = _slots["weapon"]
	ws["icon"].texture = UIKit.icon(wid)
	ws["name"].text = str(w.get("name", wid)).get_slice(" ", str(w.get("name", wid)).get_slice_count(" ") - 1)
	ws["btn"].tooltip_text = "%s. Click to switch to the next weapon  (%s)" % [w.get("name", wid), Settings.prompt("weapon_next").trim_prefix("[").trim_suffix("]")]
	ws["count"].text = str(int(p.state().get("mags", {}).get(wid, 0))) if w.has("ammo") else ""
	var qs: Dictionary = _slots["quick"]
	var q: String = p.quick_item()
	qs["icon"].texture = UIKit.icon(q) if q != "" and UIKit.icon(q) else UIKit.icon("medkit")
	qs["count"].text = str(int(p.state().get("pack", {}).get(q, 0))) if q != "" else ""
	qs["name"].text = str(Content.item_name(q)).get_slice(" ", 0) if q != "" else "Use"
	_slots["light"]["icon"].self_modulate = TINT["light"] if p.light_on else Color(0.62, 0.6, 0.56)
	for rb in _rings:
		if rb:
			var nv := float(p.state().get(rb.get_meta("need"), 100))
			if absf(nv - float(rb.get_meta("v"))) > 0.2:
				rb.set_meta("v", nv)
				rb.queue_redraw()


func _player() -> Node:
	var p: Node = game.local_player if game else null
	return p if p and is_instance_valid(p) and not p.dead else null


func _free() -> bool:
	return game != null and not game.ui_blocking()


func _pack() -> void:
	if _free() and _player():
		Audio.ui("ui_accept")
		game.show_menu(InventoryMenu.new())


func _weapon() -> void:
	var p := _player()
	if p:
		p.cycle_weapon(1)
		_refresh()


func _quick() -> void:
	var p := _player()
	if p:
		p.quick_use()


func _light() -> void:
	var p := _player()
	if p:
		p.light_on = not p.light_on
		Audio.ui("ui_move")
		_refresh()


func _map() -> void:
	if _free():
		Audio.ui("ui_accept")
		game.open_map()


func _journal() -> void:
	if _free():
		Audio.ui("ui_accept")
		game.show_menu(JournalMenu.new())


func _menu() -> void:
	if _free():
		game.open_pause()
