extends GameMenu
## What's inside a searched container. Nothing goes into your pack until you
## take it: {ui_accept} (or a click) takes one stack, {ui_alt} takes it all.
## Whatever you leave stays in the container for later.
## (No class_name: loaded with load("res://scripts/ui/loot_menu.gd").)

var cid := ""
var title := "Container"
var items: Dictionary = {}
var list: VBoxContainer
var _took := {}


func setup(container_id: String, found: Dictionary, label: String) -> Control:
	cid = container_id
	items = found.duplicate()
	title = label
	return self


func min_size() -> Vector2:
	return Vector2(720, 0)


func build() -> void:
	body.add_child(UIKit.heading(title.capitalize(), 34))
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	body.add_child(list)
	_fill()
	footer("{ui_accept} take    {ui_alt} take all    {ui_cancel} leave the rest")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(UIKit.button("Take all", take_all, 260))
	row.add_child(UIKit.button("Close", close, 200))
	body.add_child(row)


func _fill() -> void:
	UIKit.clear(list)
	if items.is_empty():
		list.add_child(UIKit.label("Empty.", 20, UIKit.MUTED))
		return
	var keys := items.keys()
	keys.sort()
	for it in keys:
		var d := Content.item(it)
		var b := UIKit.item_button(it, "%s  ×%d" % [d.get("name", it), int(items[it])], func(): take(it), 680)
		UIKit.speak_on_focus(b, d.get("desc", ""))
		b.set_meta("item", it)
		list.add_child(b)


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
	var idx := 0
	for i in list.get_child_count():
		if list.get_child(i).get_meta("item", "") == it:
			idx = i
	_fill()
	if items.is_empty():
		close()
	elif list.get_child_count() > 0:
		list.get_child(mini(idx, list.get_child_count() - 1)).grab_focus()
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
	super(event)
