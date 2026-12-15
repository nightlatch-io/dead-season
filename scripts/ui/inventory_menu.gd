class_name InventoryMenu
extends GameMenu
## Backpack, weapons and character sheet for the local survivor.

var pack_box: VBoxContainer
var weap_box: VBoxContainer
var focused_item := ""


func min_size() -> Vector2:
	return Vector2(900, 0)


func build() -> void:
	var p := me()
	body.add_child(UIKit.heading(p.sdef.get("name", "Survivor"), 34))
	make_tabs()
	pack_box = tab_page("Backpack")
	weap_box = tab_page("Weapons")
	var char_box := tab_page("Character")
	_fill_pack()
	_fill_weapons()
	_fill_char(char_box)
	footer("%s use / equip    %s drop    %s / %s switch tab    %s close" % [Settings.prompt("ui_accept"), Settings.prompt("ui_alt"),
		Settings.prompt("tab_prev"), Settings.prompt("tab_next"), Settings.prompt("ui_cancel")])


func _fill_pack() -> void:
	UIKit.clear(pack_box)
	var p := me()
	var pack: Dictionary = p.state().get("pack", {})
	pack_box.add_child(UIKit.label("Carrying %.1f / %.0f kg. Materials go to the stash when you get home." % [p.pack_weight(), p.pack_capacity()], 17, UIKit.MUTED))
	if pack.is_empty():
		pack_box.add_child(UIKit.label("Your pack is empty.", 20))
	var keys := pack.keys()
	keys.sort()
	for it in keys:
		var d := Content.item(it)
		var eff := []
		for k in ["hunger", "thirst", "fatigue", "health", "warmth"]:
			if d.has(k):
				eff.append("%s %+d" % [k, int(d[k])])
		var txt := "%s  x%d    %s" % [d.get("name", it), int(pack[it]), ", ".join(eff)]
		var b := UIKit.button(txt, func(): _use(it), 820)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.tooltip_text = d.get("desc", "")
		b.focus_entered.connect(func(): focused_item = it)
		pack_box.add_child(b)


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
	weap_box.add_child(UIKit.label("Carry up to 3 weapons. %s is best with: %s" % [p.sdef.get("name", ""), _best_classes(p.sdef)], 17, UIKit.MUTED))
	for i in ws.size():
		var w := Content.weapon(ws[i])
		var aff := float(p.sdef.get("affinity", {}).get(w.get("class", ""), 1.0))
		var line := "%s%s  [%s]  dmg %d  x%.2f affinity" % ["> " if i == int(s.get("equipped", 0)) else "   ", w.get("name", ws[i]), w.get("class", ""), int(w.get("damage", 0)), aff]
		if w.has("ammo"):
			line += "   %d in mag" % int(s.get("mags", {}).get(ws[i], 0))
		var equip := func():
			s["equipped"] = i
			p.refresh_weapon()
			_fill_weapons()
			UIKit.focus_first(weap_box)
		var b := UIKit.button(line, equip, 820)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_entered.connect(func(): focused_item = "weapon:" + ws[i])
		weap_box.add_child(b)


func _best_classes(sdef: Dictionary) -> String:
	var aff: Dictionary = sdef.get("affinity", {})
	var keys := aff.keys()
	keys.sort_custom(func(a, b): return float(aff[a]) > float(aff[b]))
	return ", ".join(keys.slice(0, 2))


func _fill_char(box: VBoxContainer) -> void:
	var p := me()
	var sd := p.sdef
	var s := p.state()
	box.add_child(UIKit.label(sd.get("bio", ""), 20))
	var t := sd.get("trait", {})
	box.add_child(UIKit.rich("[b][color=#c9a45c]%s[/color][/b] - %s" % [t.get("name", ""), t.get("desc", "")]))
	var sk := ""
	for k in sd.get("skills", {}).keys():
		sk += "%-12s %s\n" % [k.capitalize(), "◆".repeat(int(sd["skills"][k])) + "◇".repeat(5 - int(sd["skills"][k]))]
	box.add_child(UIKit.rich("[b]Skills[/b]\n" + sk))
	box.add_child(UIKit.rich("Speed x%.2f    Health %d    Stamina %d\nMorale %d" % [float(sd.get("speed", 1)), int(p.max_hp), int(p.max_stamina), int(s.get("morale", 70))]))
	var b := UIKit.button("Close", close)
	box.add_child(b)


func _unhandled_input(event: InputEvent) -> void:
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
