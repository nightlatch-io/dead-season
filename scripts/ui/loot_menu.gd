extends GameMenu
## What's inside a searched container. Nothing goes into your pack until you
## take it: {ui_accept} (or a click) takes one stack, {ui_alt} takes it all.
## Food, drink and medicine can be used right there (Eat / Drink / Use beside
## the item, or {ui_alt2}): one is used on you and the rest stays.
## Whatever you leave stays in the container for later.
## (No class_name: loaded with load("res://scripts/ui/loot_menu.gd").)

var cid := ""
var title := "Container"
var items: Dictionary = {}
var list: VBoxContainer
var _took := {}
var _scroll: ScrollContainer


func setup(container_id: String, found: Dictionary, label: String) -> Control:
	cid = container_id
	items = found.duplicate()
	title = label
	return self


func min_size() -> Vector2:
	return Vector2(720, 0)


func build() -> void:
	body.add_child(UIKit.heading(title.capitalize(), 34))
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	body.add_child(_scroll)
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(list)
	_fill()
	footer("{ui_accept} take    {ui_alt} take all    {ui_alt2} eat / drink / use    {ui_cancel} leave the rest")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(UIKit.button("Take all", take_all, 260))
	row.add_child(UIKit.button("Close", close, 200))
	body.add_child(row)


func _fill() -> void:
	UIKit.clear(list)
	if items.is_empty():
		list.add_child(UIKit.label("Empty.", 20, UIKit.MUTED))
		_scroll.custom_minimum_size.y = 40
		return
	var keys := items.keys()
	keys.sort()
	for it in keys:
		var d := Content.item(it)
		var verb := use_verb(it)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.set_meta("item", it)
		var b := UIKit.item_button(it, "%s  ×%d" % [d.get("name", it), int(items[it])], func(): take(it), 680 if verb == "" else 520)
		UIKit.speak_on_focus(b, d.get("desc", ""))
		b.set_meta("item", it)
		b.set_meta("fkey", "take:" + it)
		row.add_child(b)
		if verb != "":
			var u := UIKit.button(verb, func(): use_here(it), 152)
			u.custom_minimum_size.y = 56
			u.set_meta("item", it)
			u.set_meta("fkey", "use:" + it)
			u.tooltip_text = "%s one now. The rest stays here." % verb
			row.add_child(u)
		list.add_child(row)
	# up to 7 rows show at once; a bigger haul scrolls
	_scroll.custom_minimum_size.y = mini(keys.size(), 7) * 62


## "Eat", "Drink" or "Use" for things you can consume on the spot, else "".
static func use_verb(it: String) -> String:
	var cat: String = Content.item(it).get("category", "")
	match cat:
		"food":
			return "Eat"
		"drink":
			return "Drink"
		"medical":
			return "Use"
	return ""


## Eats, drinks or uses one straight from the container, as if from the
## pack. Returns true if one was used.
func use_here(it: String) -> bool:
	var p := me()
	if p == null or not items.has(it) or use_verb(it) == "":
		return false
	var d := Content.item(it)
	GameState.apply_consumable(p.survivor_id, it)
	Audio.sfx("drink" if d.get("category") == "drink" else "eat", -4)
	GameState.notify.emit("Used %s" % d.get("name", it), "item")
	var left := int(items[it]) - 1
	if left <= 0:
		items.erase(it)
	else:
		items[it] = left
	_refill("use:" + it, it)
	return true


## Rebuilds the list and puts focus back where it was (same button, else the
## row that took its place).
func _refill(fkey: String, it: String) -> void:
	var idx := 0
	for i in list.get_child_count():
		if list.get_child(i).get_meta("item", "") == it:
			idx = i
	_fill()
	if items.is_empty():
		close()
		return
	var rows: Array = list.get_children().filter(func(c): return not c.is_queued_for_deletion())
	if rows.is_empty():
		return
	var target: Control = null
	for r in rows:
		for c in r.get_children():
			if c is Button and c.get_meta("fkey", "") == fkey:
				target = c
	if target == null:
		var r: Node = rows[mini(idx, rows.size() - 1)]
		for c in r.get_children():
			if c is Button:
				target = c
				break
	if target:
		target.grab_focus.call_deferred()


## Puts one stack into the pack (as much as fits). Returns true if any did.
func take(it: String) -> bool:
	var p := me()
	if p == null or not items.has(it):
		return false
	var want := int(items[it])
	var got := p.add_to_pack(it, want)
	if got <= 0:
		GameState.notify.emit("No room in your pack for %s." % Content.item_name(it), "warn")
		return false
	GameState.stats["items_found"] = int(GameState.stats.get("items_found", 0)) + got
	_took[it] = int(_took.get(it, 0)) + got
	if got >= want:
		items.erase(it)
	else:
		items[it] = want - got
		GameState.notify.emit("Your pack is full: left %d %s." % [want - got, Content.item_name(it)], "warn")
	Audio.sfx("pickup", -2)
	_refill("take:" + it, it)
	return true


func take_all() -> void:
	for it in items.keys().duplicate():
		if is_inside_tree():
			take(it)


func close() -> void:
	if game and game.has_method("container_closed"):
		game.container_closed(cid, items, _took)
	super()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_alt"):
		take_all()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_alt2"):
		var f := get_viewport().gui_get_focus_owner()
		var it: String = f.get_meta("item", "") if f and list.is_ancestor_of(f) else ""
		if it != "" and use_verb(it) != "":
			use_here(it)
		get_viewport().set_input_as_handled()
		return
	super(event)
