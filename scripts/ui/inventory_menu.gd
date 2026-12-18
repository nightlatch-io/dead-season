class_name InventoryMenu
extends GameMenu
## Backpack, weapons and character sheet for the local survivor.

var pack_box: VBoxContainer
var weap_box: VBoxContainer
var focused_item := ""
var people_box: VBoxContainer
var _pop = null                    # the "Give to..." / gear pop-out, while it's open
var _pop_item := ""                # what the controller was on when it opened
var _pop_back: Control = null
const GEAR := preload("res://scripts/ui/survivor_gear.gd")


func min_size() -> Vector2:
	return Vector2(900, 0)


func build() -> void:
	var p := me()
	body.add_child(UIKit.heading(p.sdef.get("name", "Survivor"), 34))
	make_tabs()
	pack_box = tab_page("Backpack")
	weap_box = tab_page("Weapons")
	var char_box := tab_page("Character")
	people_box = tab_page("Survivors")
	_fill_pack()
	_fill_weapons()
	_fill_char(char_box)
	_fill_people()
	footer("{ui_accept} use / equip    {ui_alt2} set quick use    {ui_alt} drop    right: give    {tab_prev} {tab_next} tabs    {ui_cancel} close")
	body.add_child(UIKit.button("Close", close))


func _fill_pack() -> void:
	UIKit.clear(pack_box)
	var p := me()
	var pack: Dictionary = p.state().get("pack", {})
	var wbar := UIKit.bar(Color(0.85, 0.7, 0.4), p.pack_capacity(), "weight")
	wbar.value = p.pack_weight()
	wbar.custom_minimum_size = Vector2(380, 24)
	wbar.notches = false
	var wrow := HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 16)
	var wl := UIKit.label("%s: %s" % [p.pack_name(), UIKit.weight_pair(p.pack_weight(), p.pack_capacity(), 0)], 20, UIKit.MUTED)
	wl.autowrap_mode = TextServer.AUTOWRAP_OFF
	wl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wbar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wrow.add_child(wbar)
	wrow.add_child(wl)
	pack_box.add_child(wrow)
	if pack.is_empty():
		pack_box.add_child(UIKit.label("Your pack is empty.", 20))
	var keys := pack.keys()
	keys.sort()
	for it in keys:
		var d := Content.item(it)
		var eff := []
		var names := {"hunger": "food", "thirst": "water", "fatigue": "rest", "health": "health", "warmth": "warmth"}
		for k in ["health", "hunger", "thirst", "warmth", "fatigue"]:
			if d.has(k):
				var v := int(d[k]) * (-1 if k == "fatigue" else 1)
				eff.append("%+d %s" % [v, names[k]])
		if d.has("capacity"):
			eff.append("+%s carry, choose to wear it" % GameState.weight_text(float(d["capacity"])))
		var txt := "%s  ×%d" % [d.get("name", it), int(pack[it])]
		if p.quick_item() == it:
			txt = "★ " + txt + "   (quick use)"
		if not eff.is_empty():
			txt += "      " + "  ".join(eff.slice(0, 2))
		var give := not _people().is_empty()
		var b := UIKit.item_button(it, txt, func(): _use(it), 630 if give else 820)
		UIKit.speak_on_focus(b, d.get("desc", ""))
		b.focus_entered.connect(func(): focused_item = it)
		b.mouse_entered.connect(func(): focused_item = it)
		b.set_meta("item", it)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.set_meta("item", it)
		row.add_child(b)
		if give:
			var g := UIKit.button("Give to...", func(): pass, 180)
			g.pressed.connect(func(): _open_give(it, false, g))
			g.set_meta("give", it)
			g.tooltip_text = "Give this to someone with you"
			g.focus_entered.connect(func(): focused_item = it)
			row.add_child(g)
		pack_box.add_child(row)


func _use(it: String) -> void:
	if me().use_item(it):
		_fill_pack()
		UIKit.focus_first(pack_box)
	else:
		GameState.notify.emit("%s can't be used here." % Content.item_name(it), "info")


func _fill_weapons() -> void:
	UIKit.clear(weap_box)
	var p := me()
	var s := p.state()
	var ws: Array = s.get("weapons", [])
	for i in ws.size():
		var w := Content.weapon(ws[i])
		var aff := float(p.sdef.get("affinity", {}).get(w.get("class", ""), 1.0))
		var fit := "good fit" if aff >= 1.15 else ("poor fit" if aff < 0.9 else "")
		var line := "%s%s" % ["▶ " if i == int(s.get("equipped", 0)) else "    ", w.get("name", ws[i])]
		if w.has("ammo"):
			line += "    %d loaded" % int(s.get("mags", {}).get(ws[i], 0))
		if fit != "":
			line += "    (%s)" % fit
		var equip := func():
			s["equipped"] = i
			p.refresh_weapon()
			_fill_weapons()
			UIKit.focus_first(weap_box)
		var give := ws.size() > 1 and not _people().is_empty()
		var b := UIKit.button(line, equip, 630 if give else 820)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_entered.connect(func(): focused_item = "weapon:" + ws[i])
		UIKit.speak_on_focus(b, w.get("desc", ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.set_meta("item", "weapon:" + ws[i])
		row.add_child(b)
		if give:
			var wid: String = ws[i]
			var g := UIKit.button("Give to...", func(): pass, 180)
			g.pressed.connect(func(): _open_give(wid, true, g))
			g.focus_entered.connect(func(): focused_item = "weapon:" + wid)
			row.add_child(g)
		weap_box.add_child(row)


func _best_classes(sdef: Dictionary) -> String:
	var aff: Dictionary = sdef.get("affinity", {})
	var keys := aff.keys()
	keys.sort_custom(func(a, b): return float(aff[a]) > float(aff[b]))
	return ", ".join(keys.slice(0, 2))


func _fill_char(box: VBoxContainer) -> void:
	var p := me()
	var sd := p.sdef
	var s := p.state()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	box.add_child(row)
	var tex := Portraits.get_tex(p.survivor_id, sd)
	if tex:
		var t := TextureRect.new()
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.custom_minimum_size = Vector2(200, 200)
		row.add_child(t)
	var col := VBoxContainer.new()
	row.add_child(col)
	var tr: Dictionary = sd.get("trait", {})
	col.add_child(UIKit.rich("[b][color=#c9a45c]%s[/color][/b]\n%s" % [tr.get("name", ""), tr.get("desc", "")]))
	col.add_child(UIKit.label("Best with %s" % _best_classes(sd), 20, UIKit.MUTED))
	for st in [["Health", p.max_hp, 150.0], ["Stamina", p.max_stamina, 150.0], ["Morale", float(s.get("morale", 70)), 100.0]]:
		var r := HBoxContainer.new()
		var l := UIKit.label(st[0], 20, UIKit.MUTED)
		l.custom_minimum_size.x = 110
		r.add_child(l)
		var bar := UIKit.bar(UIKit.GOLD, st[2])
		bar.value = st[1]
		bar.custom_minimum_size = Vector2(260, 10)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(bar)
		col.add_child(r)



func _unhandled_input(event: InputEvent) -> void:
	if _pop and is_instance_valid(_pop):
		_pop.handle(event)   # the pop-out has the controller, the menu doesn't
		return
	if event.is_action_pressed("ui_alt2") and focused_item != "" and not focused_item.begins_with("weapon:"):
		var p := me()
		if not p.usable(focused_item):
			GameState.notify.emit("%s isn't something you can quick use." % Content.item_name(focused_item), "info")
		else:
			var it := focused_item
			p.set_quick_item("" if p.quick_item() == it else it)
			Audio.ui("ui_accept")
			_fill_pack()
			for row in pack_box.get_children():
				if row.has_meta("item") and row.get_meta("item") == it and not row.is_queued_for_deletion():
					row.get_child(0).grab_focus()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_alt") and focused_item != "":
		_drop(focused_item)
		get_viewport().set_input_as_handled()
		return
	super(event)


func _drop(key: String) -> void:
	var p := me()
	var s := p.state()
	if key.begins_with("weapon:"):
		var wid := key.trim_prefix("weapon:")
		var ws: Array = s["weapons"]
		if ws.size() <= 1:
			return
		ws.erase(wid)
		s["equipped"] = 0
		p.refresh_weapon()
		_fill_weapons()
		UIKit.focus_first(weap_box)
	else:
		var pack: Dictionary = s["pack"]
		if pack.has(key):
			pack[key] = int(pack[key]) - 1
			if pack[key] <= 0:
				pack.erase(key)
		_fill_pack()
		UIKit.focus_first(pack_box)
	focused_item = ""
	Audio.ui("ui_back")


# ------------------------------------------------------------------ sharing with other survivors

## Who you can hand things to right now (companions with you, or everyone at
## the homestead when you're home).
func _people() -> Array:
	return GEAR.nearby(game, me())


func _fill_people() -> void:
	UIKit.clear(people_box)
	var people := _people()
	if people.is_empty():
		people_box.add_child(UIKit.label("No one is with you. Survivors who come along with you, or who are at the homestead when you're home, show up here.", 20, UIKit.MUTED))
		return
	people_box.add_child(UIKit.label("Give things from your backpack with \"Give to...\". Select someone to see their gear.", 18, UIKit.MUTED))
	for s in people:
		var line := "%s      %s" % [GEAR.who(s), GEAR.status(s)]
		var own := GameState.survivor_controlled_by(s) != 0
		if own:
			line += "      (another player)"
		var b := UIKit.button(line, func(): _open_gear(s), 820)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.set_meta("item", "sid:" + s)
		if own:
			b.disabled = true
			b.tooltip_text = "Another player looks after their own gear."
		people_box.add_child(b)


func _open_give(it: String, slot: bool, from: Control) -> void:
	_open_pop(it if not slot else "weapon:" + it, from)
	_pop.open_give(self, me(), it, slot)


func _open_gear(s: String) -> void:
	var from := get_viewport().gui_get_focus_owner()
	_open_pop("sid:" + s, from)
	_pop.open_gear(self, me(), s)


func _open_pop(key: String, from: Control) -> void:
	if _pop and is_instance_valid(_pop):
		_pop.close()
	_pop_item = key
	_pop_back = from
	_pop = GEAR.new()
	_pop.changed.connect(_refill)
	_pop.closed.connect(_pop_closed)


func _refill() -> void:
	_fill_pack()
	_fill_weapons()
	_fill_people()


## Back to where the controller was: the same button if it survived, else the
## same item's row, else the top of the tab.
func _pop_closed() -> void:
	_pop = null
	if _pop_back and is_instance_valid(_pop_back) and not _pop_back.is_queued_for_deletion() and _pop_back.is_visible_in_tree():
		_pop_back.call_deferred("grab_focus")
		return
	var box: Control = tabs.get_current_tab_control()
	for row in box.find_children("*", "Control", true, false):
		if row.has_meta("item") and row.get_meta("item") == _pop_item and not row.is_queued_for_deletion() and not UIKit._dying(row, box):
			var target: Control = row
			if row is HBoxContainer:
				target = row.get_child(row.get_child_count() - 1)
			target.call_deferred("grab_focus")
			return
	UIKit.focus_first(box)
	_ensure_focus.call_deferred()
